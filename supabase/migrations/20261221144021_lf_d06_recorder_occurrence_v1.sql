-- C1: verified Edge transport for recorder observations. No activation.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_d06_recorder_occurrence_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'D06_C1_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the exact authorized Train execution.'; END IF;
END $authority$;
DO $preflight$
DECLARE failures text[];
BEGIN
 SELECT array_agg(signature ORDER BY signature) INTO failures FROM (VALUES
  ('public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)','62d5873dc6e1f69f76524dc12cf0a8dc0ca453730813d9ff9baa76d178057cfe')
 ) v(signature,expected)
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(signature)
 WHERE encode(sha256(convert_to(p.prosrc,'UTF8')),'hex') IS DISTINCT FROM expected;
 IF failures IS NOT NULL THEN
  RAISE EXCEPTION 'D06_C1_PREDECESSOR_DRIFT:%',failures USING HINT='Reconcile each exact production function and rerun PG17 before publication.';
 END IF;
END $preflight$;

CREATE OR REPLACE FUNCTION public.lf_execution_transition_decide_v1(p_execution_id text, p_step_id text, p_event text, p_occurrence jsonb DEFAULT '{}'::jsonb, p_facts jsonb DEFAULT '{}'::jsonb, p_evidence_refs jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE live0 jsonb; e public.lf_operation_execution%ROWTYPE; st private.lf_lifecycle_stages_v1%ROWTYPE;
 src private.lf_execution_transition_receipts_v1%ROWTYPE; structural jsonb; ctx jsonb; ctx_sha text;
 occ jsonb; transport jsonb; phase text:='REJECTED'; reason0 text; event0 text; scope0 text;
 ref0 jsonb; ref_text text; parts text[]; ids jsonb:='[]'::jsonb; consumer jsonb; material jsonb;
 nstatus text:='NOT_EVALUATED'; nreason text; codes jsonb; decision text; core jsonb; rsha text;
 producer_proof jsonb; producer_receipts jsonb:='[]'::jsonb;
 ci0 jsonb; ci_context jsonb; ci_at timestamptz; ci_until timestamptz; ci_source jsonb; d07 jsonb; f07 jsonb;
 recorder_shadow boolean; edge_headers jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1',
  'decision','BLOCK','codes',jsonb_build_array('EXECUTION_NOT_FOUND'),'effect_authority',false); END IF;
 -- The caller payload has no occurrence authority. Only this exact envelope
 -- can request an observation; it cannot supply transport, evidence refs or CI assertions.
 recorder_shadow:=coalesce(p_occurrence='{"mode":"SHADOW"}'::jsonb
  AND coalesce(p_evidence_refs,'{}'::jsonb)='{}'::jsonb
  AND jsonb_typeof(p_facts)='object' AND p_facts ? 'evidence_payload'
  AND (p_facts-'evidence_payload')='{}'::jsonb,false);
 IF jsonb_typeof(coalesce(p_occurrence,'{}'::jsonb))<>'object'
 OR jsonb_typeof(coalesce(p_facts,'{}'::jsonb))<>'object'
 OR jsonb_typeof(coalesce(p_evidence_refs,'{}'::jsonb))<>'object'
 OR octet_length(coalesce(p_occurrence,'{}'::jsonb)::text)>4096
 OR (NOT recorder_shadow AND octet_length(coalesce(p_facts,'{}'::jsonb)::text)>16000)
 OR octet_length(coalesce(p_evidence_refs,'{}'::jsonb)::text)>16000 THEN
  RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1',
   'decision','BLOCK','codes',jsonb_build_array('LIFECYCLE_DECISION_INPUT_INVALID'),'effect_authority',false); END IF;

 -- The legacy structural gate retains its own database facts. A caller fact, even if
 -- accompanied by a URI, is not admitted to the normative path.
 BEGIN
  structural:=public.lf_execution_step_transition_check_v1(p_execution_id,p_step_id,p_event,'{}'::jsonb);
  SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=private.lf_step_stage_v1(e.operation_code,p_step_id);
  ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
  ctx_sha:=private.lf_sha256_jsonb_v1(ctx);
  -- P4. Only shape is taken from the incoming payload. No caller-supplied
  -- selector, result or assertion is accepted as a normative fact.
  -- Check the same actual payload under the existing P4 limits. An oversized
  -- recorder observation remains a diagnostic receipt, not a fabricated validation.
  IF recorder_shadow AND octet_length(p_facts::text)>16000 THEN
   live0:=jsonb_build_object('state','SKIPPED','reason','LIFECYCLE_DECISION_INPUT_INVALID',
    'input_sha256',private.lf_sha256_jsonb_v1(p_facts->'evidence_payload'),'effect_authority',false);
  ELSE
   live0:=private.lf_d06_validation_run_v1(p_execution_id,p_step_id,p_event,p_facts->'evidence_payload',structural);
  END IF;
 EXCEPTION WHEN OTHERS THEN
  IF NOT recorder_shadow THEN RAISE; END IF;
  -- Neither a missing context nor an unavailable validator can be treated as a
  -- successful observation. The canonical receipt carries the registered error.
  structural:=coalesce(structural,jsonb_build_object('decision','BLOCK','codes',
   jsonb_build_array('TESTING_OBLIGATIONS_LIVE_ERROR'),'effect_authority',false));
  ctx:=coalesce(ctx,jsonb_build_object('state','UNDETERMINED','code','TESTING_OBLIGATIONS_LIVE_ERROR'));
  ctx_sha:=private.lf_sha256_jsonb_v1(ctx);
  live0:=jsonb_build_object('state','UNVERIFIED','decision','BLOQUEAR','effect_authority',false,
   'sqlstate',SQLSTATE,'validation_report',jsonb_build_object('verdict','FAIL','failure_count',1,
   'failures',jsonb_build_array(jsonb_build_object('domain','d06_observation',
   'code','TESTING_OBLIGATIONS_LIVE_ERROR','action',(SELECT accion FROM plataforma.nucleo_errores
    WHERE codigo='TESTING_OBLIGATIONS_LIVE_ERROR')))));
 END;
 codes:=coalesce(structural->'codes','[]'::jsonb);
 scope0:=CASE WHEN st.effect_stage THEN 'EFFECT' ELSE 'NO_EFFECT' END;
 transport:=jsonb_build_object('authority_receipt_ref',p_occurrence->>'authority_receipt_ref',
  'request_sha256',p_occurrence->>'request_sha256');
 -- The profile Edge verifies GitHub OIDC. PostgREST authenticates that
 -- service request. Neither the evidence payload nor a historical opener
 -- supplies the identity of this specific RPC.
 IF recorder_shadow AND e.status='IN_PROGRESS'
    AND (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'role')='service_role' THEN
   edge_headers:=nullif(current_setting('request.headers',true),'')::jsonb;
   IF (edge_headers->>'x-lf-oidc-repository')=e.target_repo
      AND (edge_headers->>'x-lf-oidc-run') ~ '^[1-9][0-9]{4,19}(btrim(p_occurrence->>'event_id'),'');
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
   phase:=CASE WHEN recorder_shadow THEN 'OBSERVED' ELSE 'PREPARED' END; reason0:='NORMATIVE_EVIDENCE_AWAITED';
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
   -- Effect paths may not silently fall back to unbound caller ledger material.
   -- A declaration with no normative outputs may still be evaluated by the
   -- existing calculator with no evidence; it does not gain effect authority.
   IF st.effect_stage AND ctx#>>'{harness,producer_binding,state}' IS DISTINCT FROM 'DECLARATION_VERIFIED' THEN
    reason0:='FACT_PRODUCER_UNDECLARED';
   ELSIF st.effect_stage AND coalesce(p_evidence_refs,'{}'::jsonb)<>'{}'::jsonb
     AND jsonb_typeof(ctx#>'{harness,producer_binding,normative_outputs}') IS DISTINCT FROM 'array' THEN
    reason0:='FACT_OUTPUT_UNDECLARED';
   ELSIF (CASE WHEN jsonb_typeof(ctx#>'{harness,producer_binding,normative_outputs}')='array'
        THEN jsonb_array_length(ctx#>'{harness,producer_binding,normative_outputs}')>0 ELSE false END)
     AND coalesce(p_evidence_refs,'{}'::jsonb)='{}'::jsonb THEN
    reason0:='FACT_OUTPUT_EVIDENCE_MISSING';
   END IF;
   FOR ref0 IN SELECT value FROM jsonb_each(coalesce(p_evidence_refs,'{}'::jsonb)) LOOP
    EXIT WHEN reason0 IS NOT NULL;
    IF jsonb_typeof(ref0) IS DISTINCT FROM 'string' THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    ref_text:=ref0#>>'{}';
    parts:=regexp_match(ref_text,'^supabase://private/lf_evidence_ledger_v1/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})#([0-9a-f]{64})$');
    IF parts IS NULL THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    IF NOT EXISTS(SELECT 1 FROM private.lf_evidence_ledger_v1 l WHERE l.receipt_id=parts[1]::uuid
     AND l.execution_id=p_execution_id AND l.receipt_sha256=parts[2]) THEN
     reason0:='NORMATIVE_LEDGER_REF_UNRESOLVED'; EXIT; END IF;
    IF NOT ids ? parts[1] THEN
     -- New declared producer outputs require exact material readback, before
     -- their ledger subjects can participate in the existing normative calculator.
     -- No declaration/receipt can remove the effect hold below.
     IF ctx#>'{harness,producer_binding,normative_outputs}' IS NOT NULL
       AND ctx#>'{harness,producer_binding,normative_outputs}' IS DISTINCT FROM 'null'::jsonb THEN
      producer_proof:=private.lf_harness_fact_receipt_binding_v1(
        p_execution_id,p_step_id,p_event,src.receipt_sha256,ref_text);
      producer_receipts:=producer_receipts||jsonb_build_array(producer_proof);
      IF producer_proof->>'state' IS DISTINCT FROM 'PRODUCER_MATERIAL_BOUND' THEN
       reason0:=coalesce(producer_proof->>'reason','FACT_PRODUCER_MATERIAL_UNVERIFIED');EXIT;
      END IF;
     END IF;
     ids:=ids||jsonb_build_array(parts[1]);
    END IF;
   END LOOP;
   IF reason0 IS NOT NULL THEN phase:='REJECTED';
   ELSIF live0#>>'{validation_report,verdict}'='FAIL' THEN
    reason0:='DETERMINISTIC_LAYER_FAILED';
   ELSIF st.normative_basis IS DISTINCT FROM 'CURRENT' AND
    (st.normative_basis IS DISTINCT FROM 'PINNED' OR st.effect_stage IS DISTINCT FROM false
     OR occ->>'effect_scope' IS DISTINCT FROM 'NO_EFFECT'
     OR to_regprocedure('private.lf_harness_normative_calculate_pinned_v1(text,text,jsonb,jsonb,jsonb)') IS NULL)
   THEN reason0:='NORMATIVE_PINNED_CONSUMER_UNAVAILABLE';
   ELSE
    IF st.normative_basis='PINNED' THEN
     consumer:=private.lf_harness_normative_calculate_pinned_v1(p_execution_id,st.stage,
      jsonb_build_object('operation_code',e.operation_code,'operation_revision_sha256',occ->'operation_revision_sha256',
       'lifecycle_stage',st.stage,'event_contract_ref',occ->'event_contract_ref',
       'event_contract_sha256',occ->'event_contract_sha256','event_contract_version',occ->'event_contract_version',
       'effect_scope',occ->'effect_scope','domain',occ->'domain','harness_action',p_event,
       'occurrence_schema_version',occ->'schema_version'),occ,ids);
    ELSE
    consumer:=private.lf_normative_consume_receipts_current_v1(
      jsonb_strip_nulls(jsonb_build_object('schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT',
       'operation_code',e.operation_code,'execution_id',p_execution_id,'step_id',p_step_id,
       'operation_contract_code',ctx#>>'{harness,lifecycle_contract_code}','event_code',ctx#>>'{harness,event_code}')),occ,ids);
    END IF;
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
 -- P3b: the existing server re-reads the same run at each dispatch tick.
 -- A previous receipt pins the run and budget; omission is not a bypass.
 IF occ IS NOT NULL AND phase IN ('PREPARED','REUSED') THEN
   ci_source:=private.lf_d06_ci_observation_readback_v1(p_execution_id,p_step_id,p_facts->'d06_ci_server');
   IF ci_source->>'state'<>'NOT_APPLICABLE' THEN
    ci_at:=clock_timestamp();ci_until:=coalesce((ci_source->>'deadline')::timestamptz,ci_at);
    ci_context:=jsonb_build_object('operation_code',e.operation_code,'operation_revision_sha256',occ->'operation_revision_sha256',
      'lifecycle_stage',st.stage,'event_contract_ref',occ->'event_contract_ref',
      'event_contract_sha256',occ->'event_contract_sha256','event_contract_version',occ->'event_contract_version',
      'effect_scope',occ->'effect_scope','domain',occ->'domain','harness_action',p_event,
      'occurrence_schema_version',occ->'schema_version');
    ci0:=private.lf_d06_transition_ci_v1(ci_context,ci_source,ci_at,ci_until,decision);
    IF ci_source ? 'successor' THEN
      ci0:=(ci0-'receipt_sha256')||jsonb_build_object('successor',ci_source->'successor');
      ci0:=ci0||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(ci0));
    END IF;
    decision:=ci0->>'transition_decision';
    -- The existing recorder owns the owner-order and terminal disposition.
    -- No caller fact can choose a lane, allocate an attempt or attest a BLOCK.
    IF decision<>'BLOCK' AND occ->>'effect_scope'='NO_EFFECT' THEN
      d07:=private.lf_d07_ci_owner_order_v1(p_execution_id,p_step_id,occ,ci0,ci_at);
      IF d07->>'state'='BLOCKED' THEN
        f07:=coalesce(ci0#>'{validation_report,failures}','[]'::jsonb)||
          jsonb_build_array(jsonb_build_object('domain','d07_recovery','code',d07->>'code','action',d07->>'action'));
        ci0:=(ci0-'receipt_sha256')||jsonb_build_object('decision','BLOQUEAR','transition_decision','BLOCK',
          'wait',NULL,'repair',NULL,'validation_report',jsonb_build_object('verdict','FAIL','failures',f07,'failure_count',jsonb_array_length(f07)));
        ci0:=ci0||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(ci0));
        decision:='BLOCK'; codes:=codes||to_jsonb(d07->>'code');
      END IF;
    END IF;
   END IF;
 END IF;
 -- Preserve D07's canonical terminal BLOCK and all CI material. P4
 -- never creates a CI repair order or a second wait/retry schedule.
 IF live0#>>'{validation_report,verdict}'='FAIL' THEN
   codes:=codes||(SELECT jsonb_agg(f->'code' ORDER BY n)
     FROM jsonb_array_elements(live0#>'{validation_report,failures}') WITH ORDINALITY x(f,n));
   decision:=CASE WHEN decision='BLOCK' OR live0->>'decision'='BLOQUEAR' THEN 'BLOCK' ELSE 'REPAIR' END;
 END IF;
 core:=jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1','execution_id',p_execution_id,
  'operation_code',e.operation_code,'step_id',p_step_id,'stage',st.stage,'event',p_event,'decision',decision,'codes',codes,
  'structural',jsonb_build_object('decision',structural->>'decision','receipt_sha256',structural->>'receipt_sha256'),
  'authorization_guidance',structural->'authorization_guidance',
  'stage_context',jsonb_build_object('state',ctx->>'state','code',ctx->>'code','domain',ctx->>'domain',
    'operation_revision_sha256',ctx->>'operation_revision_sha256','event',ctx->'event','harness',ctx->'harness','sha256',ctx_sha),
  'occurrence',occ,'transport',transport,
  'occurrence_binding',jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
    'phase',phase,'source_receipt_sha256',CASE WHEN phase='REUSED' THEN src.receipt_sha256 END,
    'occurrence_authority_verified',false,'fact_authority_verified',false),
  'normative_direct',jsonb_build_object('status',nstatus,'reason',nreason,
    'producer_binding_receipts',producer_receipts,
    'observations',jsonb_array_length(coalesce(consumer#>'{observation_readback,observations}','[]'::jsonb)),
    'calculation_digest',consumer#>>'{calculation,calculation_digest}','package_digest',consumer#>>'{calculation,package_digest}',
    'receipt_ids',ids,'evidence_material_sha256',CASE WHEN material IS NOT NULL THEN consumer->>'evidence_material_sha256' END,
    'evidence_registered',false,'caller_facts_used',false),
  'normative_evidence_material',material,'effect_authority',false);
 IF live0 IS NOT NULL AND (recorder_shadow OR live0->>'state' IS DISTINCT FROM 'SKIPPED') THEN core:=core||jsonb_build_object('live_validation',live0); END IF;
 IF recorder_shadow THEN
  core:=core||jsonb_build_object('recorder_observation',jsonb_build_object('mode','SHADOW',
   'applied',false,'payload_sha256',private.lf_sha256_jsonb_v1(p_facts->'evidence_payload'),
   'action',CASE WHEN live0->>'reason'='LIFECYCLE_DECISION_INPUT_INVALID'
    THEN 'RECONCILE_PAYLOAD_WITH_DECLARED_VALIDATION_LIMIT'
    ELSE 'RECONCILE_CURRENT_STEP_AUTHORITY_AND_CONTEXT' END));
 END IF;
 IF ci0 IS NOT NULL THEN core:=core||jsonb_build_object('d06_ci',ci0); END IF;
 IF d07 IS NOT NULL THEN core:=core||jsonb_build_object('d07_recovery',d07); END IF;
 rsha:=private.lf_sha256_jsonb_v1(core);
 INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,stage,event,decision,codes,stage_context_state,
  stage_context_sha256,structural_receipt_sha256,normative_status,normative_reason,normative_calculation_digest,
  occurrence,receipt_sha256,decision_material)
 VALUES(p_execution_id,p_step_id,st.stage,coalesce(p_event,''),decision,codes,ctx->>'state',ctx_sha,
  structural->>'receipt_sha256',nstatus,nreason,consumer#>>'{calculation,calculation_digest}',occ,rsha,core);
 RETURN core||jsonb_build_object('receipt_sha256',rsha);
END $function$

      AND (edge_headers->>'x-lf-rpc-sha256') ~ '^[0-9a-f]{64}(btrim(p_occurrence->>'event_id'),'');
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
   -- Effect paths may not silently fall back to unbound caller ledger material.
   -- A declaration with no normative outputs may still be evaluated by the
   -- existing calculator with no evidence; it does not gain effect authority.
   IF st.effect_stage AND ctx#>>'{harness,producer_binding,state}' IS DISTINCT FROM 'DECLARATION_VERIFIED' THEN
    reason0:='FACT_PRODUCER_UNDECLARED';
   ELSIF st.effect_stage AND coalesce(p_evidence_refs,'{}'::jsonb)<>'{}'::jsonb
     AND jsonb_typeof(ctx#>'{harness,producer_binding,normative_outputs}') IS DISTINCT FROM 'array' THEN
    reason0:='FACT_OUTPUT_UNDECLARED';
   ELSIF (CASE WHEN jsonb_typeof(ctx#>'{harness,producer_binding,normative_outputs}')='array'
        THEN jsonb_array_length(ctx#>'{harness,producer_binding,normative_outputs}')>0 ELSE false END)
     AND coalesce(p_evidence_refs,'{}'::jsonb)='{}'::jsonb THEN
    reason0:='FACT_OUTPUT_EVIDENCE_MISSING';
   END IF;
   FOR ref0 IN SELECT value FROM jsonb_each(coalesce(p_evidence_refs,'{}'::jsonb)) LOOP
    EXIT WHEN reason0 IS NOT NULL;
    IF jsonb_typeof(ref0) IS DISTINCT FROM 'string' THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    ref_text:=ref0#>>'{}';
    parts:=regexp_match(ref_text,'^supabase://private/lf_evidence_ledger_v1/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})#([0-9a-f]{64})$');
    IF parts IS NULL THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    IF NOT EXISTS(SELECT 1 FROM private.lf_evidence_ledger_v1 l WHERE l.receipt_id=parts[1]::uuid
     AND l.execution_id=p_execution_id AND l.receipt_sha256=parts[2]) THEN
     reason0:='NORMATIVE_LEDGER_REF_UNRESOLVED'; EXIT; END IF;
    IF NOT ids ? parts[1] THEN
     -- New declared producer outputs require exact material readback, before
     -- their ledger subjects can participate in the existing normative calculator.
     -- No declaration/receipt can remove the effect hold below.
     IF ctx#>'{harness,producer_binding,normative_outputs}' IS NOT NULL
       AND ctx#>'{harness,producer_binding,normative_outputs}' IS DISTINCT FROM 'null'::jsonb THEN
      producer_proof:=private.lf_harness_fact_receipt_binding_v1(
        p_execution_id,p_step_id,p_event,src.receipt_sha256,ref_text);
      producer_receipts:=producer_receipts||jsonb_build_array(producer_proof);
      IF producer_proof->>'state' IS DISTINCT FROM 'PRODUCER_MATERIAL_BOUND' THEN
       reason0:=coalesce(producer_proof->>'reason','FACT_PRODUCER_MATERIAL_UNVERIFIED');EXIT;
      END IF;
     END IF;
     ids:=ids||jsonb_build_array(parts[1]);
    END IF;
   END LOOP;
   IF reason0 IS NOT NULL THEN phase:='REJECTED';
   ELSIF live0#>>'{validation_report,verdict}'='FAIL' THEN
    reason0:='DETERMINISTIC_LAYER_FAILED';
   ELSIF st.normative_basis IS DISTINCT FROM 'CURRENT' AND
    (st.normative_basis IS DISTINCT FROM 'PINNED' OR st.effect_stage IS DISTINCT FROM false
     OR occ->>'effect_scope' IS DISTINCT FROM 'NO_EFFECT'
     OR to_regprocedure('private.lf_harness_normative_calculate_pinned_v1(text,text,jsonb,jsonb,jsonb)') IS NULL)
   THEN reason0:='NORMATIVE_PINNED_CONSUMER_UNAVAILABLE';
   ELSE
    IF st.normative_basis='PINNED' THEN
     consumer:=private.lf_harness_normative_calculate_pinned_v1(p_execution_id,st.stage,
      jsonb_build_object('operation_code',e.operation_code,'operation_revision_sha256',occ->'operation_revision_sha256',
       'lifecycle_stage',st.stage,'event_contract_ref',occ->'event_contract_ref',
       'event_contract_sha256',occ->'event_contract_sha256','event_contract_version',occ->'event_contract_version',
       'effect_scope',occ->'effect_scope','domain',occ->'domain','harness_action',p_event,
       'occurrence_schema_version',occ->'schema_version'),occ,ids);
    ELSE
    consumer:=private.lf_normative_consume_receipts_current_v1(
      jsonb_strip_nulls(jsonb_build_object('schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT',
       'operation_code',e.operation_code,'execution_id',p_execution_id,'step_id',p_step_id,
       'operation_contract_code',ctx#>>'{harness,lifecycle_contract_code}','event_code',ctx#>>'{harness,event_code}')),occ,ids);
    END IF;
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
 -- P3b: the existing server re-reads the same run at each dispatch tick.
 -- A previous receipt pins the run and budget; omission is not a bypass.
 IF occ IS NOT NULL AND phase IN ('PREPARED','REUSED') THEN
   ci_source:=private.lf_d06_ci_observation_readback_v1(p_execution_id,p_step_id,p_facts->'d06_ci_server');
   IF ci_source->>'state'<>'NOT_APPLICABLE' THEN
    ci_at:=clock_timestamp();ci_until:=coalesce((ci_source->>'deadline')::timestamptz,ci_at);
    ci_context:=jsonb_build_object('operation_code',e.operation_code,'operation_revision_sha256',occ->'operation_revision_sha256',
      'lifecycle_stage',st.stage,'event_contract_ref',occ->'event_contract_ref',
      'event_contract_sha256',occ->'event_contract_sha256','event_contract_version',occ->'event_contract_version',
      'effect_scope',occ->'effect_scope','domain',occ->'domain','harness_action',p_event,
      'occurrence_schema_version',occ->'schema_version');
    ci0:=private.lf_d06_transition_ci_v1(ci_context,ci_source,ci_at,ci_until,decision);
    IF ci_source ? 'successor' THEN
      ci0:=(ci0-'receipt_sha256')||jsonb_build_object('successor',ci_source->'successor');
      ci0:=ci0||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(ci0));
    END IF;
    decision:=ci0->>'transition_decision';
    -- The existing recorder owns the owner-order and terminal disposition.
    -- No caller fact can choose a lane, allocate an attempt or attest a BLOCK.
    IF decision<>'BLOCK' AND occ->>'effect_scope'='NO_EFFECT' THEN
      d07:=private.lf_d07_ci_owner_order_v1(p_execution_id,p_step_id,occ,ci0,ci_at);
      IF d07->>'state'='BLOCKED' THEN
        f07:=coalesce(ci0#>'{validation_report,failures}','[]'::jsonb)||
          jsonb_build_array(jsonb_build_object('domain','d07_recovery','code',d07->>'code','action',d07->>'action'));
        ci0:=(ci0-'receipt_sha256')||jsonb_build_object('decision','BLOQUEAR','transition_decision','BLOCK',
          'wait',NULL,'repair',NULL,'validation_report',jsonb_build_object('verdict','FAIL','failures',f07,'failure_count',jsonb_array_length(f07)));
        ci0:=ci0||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(ci0));
        decision:='BLOCK'; codes:=codes||to_jsonb(d07->>'code');
      END IF;
    END IF;
   END IF;
 END IF;
 -- Preserve D07's canonical terminal BLOCK and all CI material. P4
 -- never creates a CI repair order or a second wait/retry schedule.
 IF live0#>>'{validation_report,verdict}'='FAIL' THEN
   codes:=codes||(SELECT jsonb_agg(f->'code' ORDER BY n)
     FROM jsonb_array_elements(live0#>'{validation_report,failures}') WITH ORDINALITY x(f,n));
   decision:=CASE WHEN decision='BLOCK' OR live0->>'decision'='BLOQUEAR' THEN 'BLOCK' ELSE 'REPAIR' END;
 END IF;
 core:=jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1','execution_id',p_execution_id,
  'operation_code',e.operation_code,'step_id',p_step_id,'stage',st.stage,'event',p_event,'decision',decision,'codes',codes,
  'structural',jsonb_build_object('decision',structural->>'decision','receipt_sha256',structural->>'receipt_sha256'),
  'authorization_guidance',structural->'authorization_guidance',
  'stage_context',jsonb_build_object('state',ctx->>'state','code',ctx->>'code','domain',ctx->>'domain',
    'operation_revision_sha256',ctx->>'operation_revision_sha256','event',ctx->'event','harness',ctx->'harness','sha256',ctx_sha),
  'occurrence',occ,'transport',transport,
  'occurrence_binding',jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
    'phase',phase,'source_receipt_sha256',CASE WHEN phase='REUSED' THEN src.receipt_sha256 END,
    'occurrence_authority_verified',false,'fact_authority_verified',false),
  'normative_direct',jsonb_build_object('status',nstatus,'reason',nreason,
    'producer_binding_receipts',producer_receipts,
    'observations',jsonb_array_length(coalesce(consumer#>'{observation_readback,observations}','[]'::jsonb)),
    'calculation_digest',consumer#>>'{calculation,calculation_digest}','package_digest',consumer#>>'{calculation,package_digest}',
    'receipt_ids',ids,'evidence_material_sha256',CASE WHEN material IS NOT NULL THEN consumer->>'evidence_material_sha256' END,
    'evidence_registered',false,'caller_facts_used',false),
  'normative_evidence_material',material,'effect_authority',false);
 IF live0 IS NOT NULL AND (recorder_shadow OR live0->>'state' IS DISTINCT FROM 'SKIPPED') THEN core:=core||jsonb_build_object('live_validation',live0); END IF;
 IF recorder_shadow THEN
  core:=core||jsonb_build_object('recorder_observation',jsonb_build_object('mode','SHADOW',
   'applied',false,'payload_sha256',private.lf_sha256_jsonb_v1(p_facts->'evidence_payload'),
   'action',CASE WHEN live0->>'reason'='LIFECYCLE_DECISION_INPUT_INVALID'
    THEN 'RECONCILE_PAYLOAD_WITH_DECLARED_VALIDATION_LIMIT'
    ELSE 'RECONCILE_CURRENT_STEP_AUTHORITY_AND_CONTEXT' END));
 END IF;
 IF ci0 IS NOT NULL THEN core:=core||jsonb_build_object('d06_ci',ci0); END IF;
 IF d07 IS NOT NULL THEN core:=core||jsonb_build_object('d07_recovery',d07); END IF;
 rsha:=private.lf_sha256_jsonb_v1(core);
 INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,stage,event,decision,codes,stage_context_state,
  stage_context_sha256,structural_receipt_sha256,normative_status,normative_reason,normative_calculation_digest,
  occurrence,receipt_sha256,decision_material)
 VALUES(p_execution_id,p_step_id,st.stage,coalesce(p_event,''),decision,codes,ctx->>'state',ctx_sha,
  structural->>'receipt_sha256',nstatus,nreason,consumer#>>'{calculation,calculation_digest}',occ,rsha,core);
 RETURN core||jsonb_build_object('receipt_sha256',rsha);
END $function$
 THEN
     transport:=jsonb_build_object('authority_receipt_ref',
       'github-oidc://'||e.target_repo||'/actions/runs/'||(edge_headers->>'x-lf-oidc-run'),
       'request_sha256',edge_headers->>'x-lf-rpc-sha256');
   END IF;
 END IF;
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
   -- Effect paths may not silently fall back to unbound caller ledger material.
   -- A declaration with no normative outputs may still be evaluated by the
   -- existing calculator with no evidence; it does not gain effect authority.
   IF st.effect_stage AND ctx#>>'{harness,producer_binding,state}' IS DISTINCT FROM 'DECLARATION_VERIFIED' THEN
    reason0:='FACT_PRODUCER_UNDECLARED';
   ELSIF st.effect_stage AND coalesce(p_evidence_refs,'{}'::jsonb)<>'{}'::jsonb
     AND jsonb_typeof(ctx#>'{harness,producer_binding,normative_outputs}') IS DISTINCT FROM 'array' THEN
    reason0:='FACT_OUTPUT_UNDECLARED';
   ELSIF (CASE WHEN jsonb_typeof(ctx#>'{harness,producer_binding,normative_outputs}')='array'
        THEN jsonb_array_length(ctx#>'{harness,producer_binding,normative_outputs}')>0 ELSE false END)
     AND coalesce(p_evidence_refs,'{}'::jsonb)='{}'::jsonb THEN
    reason0:='FACT_OUTPUT_EVIDENCE_MISSING';
   END IF;
   FOR ref0 IN SELECT value FROM jsonb_each(coalesce(p_evidence_refs,'{}'::jsonb)) LOOP
    EXIT WHEN reason0 IS NOT NULL;
    IF jsonb_typeof(ref0) IS DISTINCT FROM 'string' THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    ref_text:=ref0#>>'{}';
    parts:=regexp_match(ref_text,'^supabase://private/lf_evidence_ledger_v1/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})#([0-9a-f]{64})$');
    IF parts IS NULL THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    IF NOT EXISTS(SELECT 1 FROM private.lf_evidence_ledger_v1 l WHERE l.receipt_id=parts[1]::uuid
     AND l.execution_id=p_execution_id AND l.receipt_sha256=parts[2]) THEN
     reason0:='NORMATIVE_LEDGER_REF_UNRESOLVED'; EXIT; END IF;
    IF NOT ids ? parts[1] THEN
     -- New declared producer outputs require exact material readback, before
     -- their ledger subjects can participate in the existing normative calculator.
     -- No declaration/receipt can remove the effect hold below.
     IF ctx#>'{harness,producer_binding,normative_outputs}' IS NOT NULL
       AND ctx#>'{harness,producer_binding,normative_outputs}' IS DISTINCT FROM 'null'::jsonb THEN
      producer_proof:=private.lf_harness_fact_receipt_binding_v1(
        p_execution_id,p_step_id,p_event,src.receipt_sha256,ref_text);
      producer_receipts:=producer_receipts||jsonb_build_array(producer_proof);
      IF producer_proof->>'state' IS DISTINCT FROM 'PRODUCER_MATERIAL_BOUND' THEN
       reason0:=coalesce(producer_proof->>'reason','FACT_PRODUCER_MATERIAL_UNVERIFIED');EXIT;
      END IF;
     END IF;
     ids:=ids||jsonb_build_array(parts[1]);
    END IF;
   END LOOP;
   IF reason0 IS NOT NULL THEN phase:='REJECTED';
   ELSIF live0#>>'{validation_report,verdict}'='FAIL' THEN
    reason0:='DETERMINISTIC_LAYER_FAILED';
   ELSIF st.normative_basis IS DISTINCT FROM 'CURRENT' AND
    (st.normative_basis IS DISTINCT FROM 'PINNED' OR st.effect_stage IS DISTINCT FROM false
     OR occ->>'effect_scope' IS DISTINCT FROM 'NO_EFFECT'
     OR to_regprocedure('private.lf_harness_normative_calculate_pinned_v1(text,text,jsonb,jsonb,jsonb)') IS NULL)
   THEN reason0:='NORMATIVE_PINNED_CONSUMER_UNAVAILABLE';
   ELSE
    IF st.normative_basis='PINNED' THEN
     consumer:=private.lf_harness_normative_calculate_pinned_v1(p_execution_id,st.stage,
      jsonb_build_object('operation_code',e.operation_code,'operation_revision_sha256',occ->'operation_revision_sha256',
       'lifecycle_stage',st.stage,'event_contract_ref',occ->'event_contract_ref',
       'event_contract_sha256',occ->'event_contract_sha256','event_contract_version',occ->'event_contract_version',
       'effect_scope',occ->'effect_scope','domain',occ->'domain','harness_action',p_event,
       'occurrence_schema_version',occ->'schema_version'),occ,ids);
    ELSE
    consumer:=private.lf_normative_consume_receipts_current_v1(
      jsonb_strip_nulls(jsonb_build_object('schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT',
       'operation_code',e.operation_code,'execution_id',p_execution_id,'step_id',p_step_id,
       'operation_contract_code',ctx#>>'{harness,lifecycle_contract_code}','event_code',ctx#>>'{harness,event_code}')),occ,ids);
    END IF;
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
 -- P3b: the existing server re-reads the same run at each dispatch tick.
 -- A previous receipt pins the run and budget; omission is not a bypass.
 IF occ IS NOT NULL AND phase IN ('PREPARED','REUSED') THEN
   ci_source:=private.lf_d06_ci_observation_readback_v1(p_execution_id,p_step_id,p_facts->'d06_ci_server');
   IF ci_source->>'state'<>'NOT_APPLICABLE' THEN
    ci_at:=clock_timestamp();ci_until:=coalesce((ci_source->>'deadline')::timestamptz,ci_at);
    ci_context:=jsonb_build_object('operation_code',e.operation_code,'operation_revision_sha256',occ->'operation_revision_sha256',
      'lifecycle_stage',st.stage,'event_contract_ref',occ->'event_contract_ref',
      'event_contract_sha256',occ->'event_contract_sha256','event_contract_version',occ->'event_contract_version',
      'effect_scope',occ->'effect_scope','domain',occ->'domain','harness_action',p_event,
      'occurrence_schema_version',occ->'schema_version');
    ci0:=private.lf_d06_transition_ci_v1(ci_context,ci_source,ci_at,ci_until,decision);
    IF ci_source ? 'successor' THEN
      ci0:=(ci0-'receipt_sha256')||jsonb_build_object('successor',ci_source->'successor');
      ci0:=ci0||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(ci0));
    END IF;
    decision:=ci0->>'transition_decision';
    -- The existing recorder owns the owner-order and terminal disposition.
    -- No caller fact can choose a lane, allocate an attempt or attest a BLOCK.
    IF decision<>'BLOCK' AND occ->>'effect_scope'='NO_EFFECT' THEN
      d07:=private.lf_d07_ci_owner_order_v1(p_execution_id,p_step_id,occ,ci0,ci_at);
      IF d07->>'state'='BLOCKED' THEN
        f07:=coalesce(ci0#>'{validation_report,failures}','[]'::jsonb)||
          jsonb_build_array(jsonb_build_object('domain','d07_recovery','code',d07->>'code','action',d07->>'action'));
        ci0:=(ci0-'receipt_sha256')||jsonb_build_object('decision','BLOQUEAR','transition_decision','BLOCK',
          'wait',NULL,'repair',NULL,'validation_report',jsonb_build_object('verdict','FAIL','failures',f07,'failure_count',jsonb_array_length(f07)));
        ci0:=ci0||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(ci0));
        decision:='BLOCK'; codes:=codes||to_jsonb(d07->>'code');
      END IF;
    END IF;
   END IF;
 END IF;
 -- Preserve D07's canonical terminal BLOCK and all CI material. P4
 -- never creates a CI repair order or a second wait/retry schedule.
 IF live0#>>'{validation_report,verdict}'='FAIL' THEN
   codes:=codes||(SELECT jsonb_agg(f->'code' ORDER BY n)
     FROM jsonb_array_elements(live0#>'{validation_report,failures}') WITH ORDINALITY x(f,n));
   decision:=CASE WHEN decision='BLOCK' OR live0->>'decision'='BLOQUEAR' THEN 'BLOCK' ELSE 'REPAIR' END;
 END IF;
 core:=jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1','execution_id',p_execution_id,
  'operation_code',e.operation_code,'step_id',p_step_id,'stage',st.stage,'event',p_event,'decision',decision,'codes',codes,
  'structural',jsonb_build_object('decision',structural->>'decision','receipt_sha256',structural->>'receipt_sha256'),
  'authorization_guidance',structural->'authorization_guidance',
  'stage_context',jsonb_build_object('state',ctx->>'state','code',ctx->>'code','domain',ctx->>'domain',
    'operation_revision_sha256',ctx->>'operation_revision_sha256','event',ctx->'event','harness',ctx->'harness','sha256',ctx_sha),
  'occurrence',occ,'transport',transport,
  'occurrence_binding',jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
    'phase',phase,'source_receipt_sha256',CASE WHEN phase='REUSED' THEN src.receipt_sha256 END,
    'occurrence_authority_verified',false,'fact_authority_verified',false),
  'normative_direct',jsonb_build_object('status',nstatus,'reason',nreason,
    'producer_binding_receipts',producer_receipts,
    'observations',jsonb_array_length(coalesce(consumer#>'{observation_readback,observations}','[]'::jsonb)),
    'calculation_digest',consumer#>>'{calculation,calculation_digest}','package_digest',consumer#>>'{calculation,package_digest}',
    'receipt_ids',ids,'evidence_material_sha256',CASE WHEN material IS NOT NULL THEN consumer->>'evidence_material_sha256' END,
    'evidence_registered',false,'caller_facts_used',false),
  'normative_evidence_material',material,'effect_authority',false);
 IF live0 IS NOT NULL AND (recorder_shadow OR live0->>'state' IS DISTINCT FROM 'SKIPPED') THEN core:=core||jsonb_build_object('live_validation',live0); END IF;
 IF recorder_shadow THEN
  core:=core||jsonb_build_object('recorder_observation',jsonb_build_object('mode','SHADOW',
   'applied',false,'payload_sha256',private.lf_sha256_jsonb_v1(p_facts->'evidence_payload'),
   'action',CASE WHEN live0->>'reason'='LIFECYCLE_DECISION_INPUT_INVALID'
    THEN 'RECONCILE_PAYLOAD_WITH_DECLARED_VALIDATION_LIMIT'
    ELSE 'RECONCILE_CURRENT_STEP_AUTHORITY_AND_CONTEXT' END));
 END IF;
 IF ci0 IS NOT NULL THEN core:=core||jsonb_build_object('d06_ci',ci0); END IF;
 IF d07 IS NOT NULL THEN core:=core||jsonb_build_object('d07_recovery',d07); END IF;
 rsha:=private.lf_sha256_jsonb_v1(core);
 INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,stage,event,decision,codes,stage_context_state,
  stage_context_sha256,structural_receipt_sha256,normative_status,normative_reason,normative_calculation_digest,
  occurrence,receipt_sha256,decision_material)
 VALUES(p_execution_id,p_step_id,st.stage,coalesce(p_event,''),decision,codes,ctx->>'state',ctx_sha,
  structural->>'receipt_sha256',nstatus,nreason,consumer#>>'{calculation,calculation_digest}',occ,rsha,core);
 RETURN core||jsonb_build_object('receipt_sha256',rsha);
END $function$
;
COMMIT;
