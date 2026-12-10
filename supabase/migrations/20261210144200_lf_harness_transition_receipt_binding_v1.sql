-- Candidate: use the existing append-only transition receipt to prepare a transport-bound
-- occurrence before evidence exists, then recover that exact occurrence for receipt readback.
-- An occurrence proposal is not an attestation that the event happened. No effect grant,
-- producer certification, rule binding, new ledger, or change of any published RPC signature.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_transition_receipt_binding_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_TRANSITION_RECEIPT_BINDING_TRAIN_AUTHORITY_REQUIRED'; END IF;
END $authority$;


DO $preflight$
BEGIN
 IF to_regprocedure('private.lf_normative_consume_receipts_current_v1(jsonb,jsonb,jsonb)') IS NULL
 OR to_regclass('private.lf_evidence_ledger_v1') IS NULL
 OR to_regclass('private.lf_execution_transition_receipts_v1') IS NULL
 THEN RAISE EXCEPTION 'HARNESS_RECEIPT_BINDING_DEPENDENCY_MISSING'; END IF;
END $preflight$;

ALTER TABLE private.lf_execution_transition_receipts_v1 ADD COLUMN decision_material jsonb
 CHECK (decision_material IS NULL OR jsonb_typeof(decision_material)='object');

CREATE OR REPLACE FUNCTION public.lf_execution_transition_decide_v1(p_execution_id text,p_step_id text,p_event text,
 p_occurrence jsonb DEFAULT '{}'::jsonb,p_facts jsonb DEFAULT '{}'::jsonb,p_evidence_refs jsonb DEFAULT '{}'::jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; st private.lf_lifecycle_stages_v1%ROWTYPE;
 src private.lf_execution_transition_receipts_v1%ROWTYPE; structural jsonb; ctx jsonb; ctx_sha text;
 occ jsonb; transport jsonb; phase text:='REJECTED'; reason0 text; event0 text; scope0 text;
 ref0 jsonb; ref_text text; parts text[]; ids jsonb:='[]'::jsonb; consumer jsonb; material jsonb;
 nstatus text:='NOT_EVALUATED'; nreason text; codes jsonb; decision text; core jsonb; rsha text;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1',
  'decision','BLOCK','codes',jsonb_build_array('EXECUTION_NOT_FOUND'),'effect_authority',false); END IF;
 IF jsonb_typeof(coalesce(p_occurrence,'{}'::jsonb))<>'object'
 OR jsonb_typeof(coalesce(p_facts,'{}'::jsonb))<>'object'
 OR jsonb_typeof(coalesce(p_evidence_refs,'{}'::jsonb))<>'object'
 OR octet_length(coalesce(p_occurrence,'{}'::jsonb)::text)>4096
 OR octet_length(coalesce(p_facts,'{}'::jsonb)::text)>16000
 OR octet_length(coalesce(p_evidence_refs,'{}'::jsonb)::text)>16000 THEN
  RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1',
   'decision','BLOCK','codes',jsonb_build_array('LIFECYCLE_DECISION_INPUT_INVALID'),'effect_authority',false); END IF;

 -- The legacy structural gate retains its own database facts. A caller fact, even if
 -- accompanied by a URI, is not admitted to the normative path.
 structural:=public.lf_execution_step_transition_check_v1(p_execution_id,p_step_id,p_event,'{}'::jsonb);
 SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=private.lf_step_stage_v1(e.operation_code,p_step_id);
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 ctx_sha:=private.lf_sha256_jsonb_v1(ctx);
 codes:=coalesce(structural->'codes','[]'::jsonb);
 scope0:=CASE WHEN st.effect_stage THEN 'EFFECT' ELSE 'NO_EFFECT' END;
 transport:=jsonb_build_object('authority_receipt_ref',p_occurrence->>'authority_receipt_ref',
  'request_sha256',p_occurrence->>'request_sha256');
 event0:=nullif(btrim(p_occurrence->>'event_id'),'');
 IF coalesce(transport->>'authority_receipt_ref','') !~ '^github-oidc://[^/]+/[^/]+/actions/runs/[0-9]+$'
 OR coalesce(transport->>'request_sha256','') !~ '^[0-9a-f]{64}$' THEN
  reason0:='NORMATIVE_OCCURRENCE_AUTHORITY_MISSING';
 ELSIF st.stage IS NULL OR ctx->>'state' IS DISTINCT FROM 'PRESENT'
 OR nullif(btrim(ctx->>'domain'),'') IS NULL
 OR ctx#>>'{event,state}' IS DISTINCT FROM 'PRESENT'
 OR ctx#>>'{harness,step_contract_pin_match}'='false'
 OR ctx#>>'{harness,lifecycle_contract_state}' IS DISTINCT FROM 'DECLARED'
 OR coalesce(ctx#>>'{stage,contract_sha256}','') !~ '^[0-9a-f]{64}$'
 OR coalesce(ctx#>>'{event,contract_sha256}','') !~ '^[0-9a-f]{64}$' THEN
  phase:='UNRESOLVED';
  reason0:=coalesce(ctx->'harness'->'codes'->>0,'STAGE_CONTEXT_UNATTESTED');
 ELSIF event0 IS NULL THEN
  IF coalesce(p_evidence_refs,'{}'::jsonb)<>'{}'::jsonb THEN
   reason0:='NORMATIVE_OCCURRENCE_PREPARE_REQUIRED';
  ELSE
   occ:=jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1','execution_id',p_execution_id,
    'event_id','lf-harness://transition/'||gen_random_uuid()::text,
    'authority_receipt_ref',transport->>'authority_receipt_ref','request_sha256',transport->>'request_sha256',
    'effect_scope',scope0,'operation_revision_sha256',ctx->>'operation_revision_sha256',
    'event_contract_ref',ctx#>>'{event,contract_ref}','event_contract_sha256',ctx#>>'{event,contract_sha256}',
    'event_contract_version',ctx#>'{event,contract_version}','step_id',p_step_id,
    'step_contract_sha256',ctx#>>'{stage,contract_sha256}','harness_action',p_event,'domain',ctx->>'domain');
   phase:='PREPARED'; reason0:='NORMATIVE_EVIDENCE_AWAITED';
  END IF;
 ELSE
  -- Never use a caller-supplied URI as the occurrence authority. Recover only a
  -- proposal sealed by this same append-only decision path, not historical v1 rows.
  SELECT * INTO src FROM private.lf_execution_transition_receipts_v1
   WHERE execution_id=p_execution_id AND step_id=p_step_id AND event=p_event
    AND occurrence->>'event_id'=event0 AND decision_material#>>'{occurrence_binding,phase}'='PREPARED'
   ORDER BY seq LIMIT 1;
  IF NOT FOUND THEN reason0:='NORMATIVE_OCCURRENCE_NOT_PREPARED';
  ELSIF src.receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(src.decision_material)
   OR src.decision_material->'occurrence' IS DISTINCT FROM src.occurrence
   OR src.stage_context_sha256 IS DISTINCT FROM ctx_sha
   OR src.stage IS DISTINCT FROM st.stage
   OR src.occurrence->>'effect_scope' IS DISTINCT FROM scope0
   OR src.occurrence->>'operation_revision_sha256' IS DISTINCT FROM ctx->>'operation_revision_sha256'
   OR src.occurrence->>'event_contract_ref' IS DISTINCT FROM ctx#>>'{event,contract_ref}'
   OR src.occurrence->>'harness_action' IS DISTINCT FROM p_event
   THEN reason0:='NORMATIVE_OCCURRENCE_CONTEXT_CHANGED';
  ELSE
   occ:=src.occurrence; phase:='REUSED';
   FOR ref0 IN SELECT value FROM jsonb_each(coalesce(p_evidence_refs,'{}'::jsonb)) LOOP
    IF jsonb_typeof(ref0) IS DISTINCT FROM 'string' THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    ref_text:=ref0#>>'{}';
    parts:=regexp_match(ref_text,'^supabase://private/lf_evidence_ledger_v1/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})#([0-9a-f]{64})$');
    IF parts IS NULL THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    IF NOT EXISTS(SELECT 1 FROM private.lf_evidence_ledger_v1 l WHERE l.receipt_id=parts[1]::uuid
     AND l.execution_id=p_execution_id AND l.receipt_sha256=parts[2]) THEN
     reason0:='NORMATIVE_LEDGER_REF_UNRESOLVED'; EXIT; END IF;
    IF NOT ids ? parts[1] THEN ids:=ids||jsonb_build_array(parts[1]); END IF;
   END LOOP;
   IF reason0 IS NOT NULL THEN phase:='REJECTED';
   ELSIF st.normative_basis IS DISTINCT FROM 'CURRENT' THEN reason0:='NORMATIVE_PINNED_CONSUMER_UNAVAILABLE';
   ELSE
    consumer:=private.lf_normative_consume_receipts_current_v1(
      jsonb_strip_nulls(jsonb_build_object('schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT',
       'operation_code',e.operation_code,'execution_id',p_execution_id,'step_id',p_step_id,
       'operation_contract_code',ctx#>>'{harness,lifecycle_contract_code}','event_code',ctx#>>'{harness,event_code}')),occ,ids);
    nstatus:=coalesce(consumer->>'status','UNDETERMINED'); reason0:=consumer->>'reason';
    IF consumer ? 'evidence_material' THEN
     IF consumer->>'evidence_material_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(consumer->'evidence_material') THEN
      nstatus:='UNDETERMINED'; reason0:='NORMATIVE_EVIDENCE_MATERIAL_DIGEST_MISMATCH';
     ELSE material:=consumer->'evidence_material'; END IF;
    END IF;
   END IF;
  END IF;
 END IF;
 nreason:=reason0;
 IF phase='REJECTED' THEN codes:=codes||to_jsonb(coalesce(reason0,'NORMATIVE_OCCURRENCE_REJECTED')); END IF;
 IF nstatus='VIOLATION' THEN codes:=codes||'"LIFECYCLE_NORMATIVE_VIOLATION_DIRECT"'; END IF;
 IF st.effect_stage THEN
  IF nstatus IS DISTINCT FROM 'CALCULATED_COMPLIANT' THEN
   codes:=codes||to_jsonb('LIFECYCLE_NORMATIVE_NOT_COMPLIANT_AT_EFFECT:'||coalesce(nreason,nstatus)); END IF;
  -- A sealed proposal and a calculation are not the event/producer/PEP authority.
  -- Do not enable the effect before the existing authorized producer and writer are linked.
  codes:=codes||'"LIFECYCLE_EFFECT_AUTHORITY_UNATTESTED"';
 END IF;
 decision:=CASE WHEN jsonb_array_length(codes)>0 OR structural->>'decision'='BLOCK' THEN 'BLOCK'
  ELSE coalesce(structural->>'decision','BLOCK') END;
 core:=jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1','execution_id',p_execution_id,
  'operation_code',e.operation_code,'step_id',p_step_id,'stage',st.stage,'event',p_event,'decision',decision,'codes',codes,
  'structural',jsonb_build_object('decision',structural->>'decision','receipt_sha256',structural->>'receipt_sha256'),
  'stage_context',jsonb_build_object('state',ctx->>'state','code',ctx->>'code','domain',ctx->>'domain',
    'operation_revision_sha256',ctx->>'operation_revision_sha256','event',ctx->'event','harness',ctx->'harness','sha256',ctx_sha),
  'occurrence',occ,'transport',transport,
  'occurrence_binding',jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
    'phase',phase,'source_receipt_sha256',CASE WHEN phase='REUSED' THEN src.receipt_sha256 END,
    'occurrence_authority_verified',false,'fact_authority_verified',false),
  'normative_direct',jsonb_build_object('status',nstatus,'reason',nreason,
    'observations',jsonb_array_length(coalesce(consumer#>'{observation_readback,observations}','[]'::jsonb)),
    'calculation_digest',consumer#>>'{calculation,calculation_digest}','package_digest',consumer#>>'{calculation,package_digest}',
    'receipt_ids',ids,'evidence_material_sha256',CASE WHEN material IS NOT NULL THEN consumer->>'evidence_material_sha256' END,
    'evidence_registered',false,'caller_facts_used',false),
  'normative_evidence_material',material,'effect_authority',false);
 rsha:=private.lf_sha256_jsonb_v1(core);
 INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,stage,event,decision,codes,stage_context_state,
  stage_context_sha256,structural_receipt_sha256,normative_status,normative_reason,normative_calculation_digest,
  occurrence,receipt_sha256,decision_material)
 VALUES(p_execution_id,p_step_id,st.stage,coalesce(p_event,''),decision,codes,ctx->>'state',ctx_sha,
  structural->>'receipt_sha256',nstatus,nreason,consumer#>>'{calculation,calculation_digest}',occ,rsha,core);
 RETURN core||jsonb_build_object('receipt_sha256',rsha);
END $fn$;
COMMIT;
