BEGIN;
DO $guard$
DECLARE failures text[];
BEGIN
 SELECT array_agg('Rebase against production '||sig) INTO failures FROM (VALUES
 ('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)','aeb3d90efd04f7069e2ec486e59ddf297ef2749b07adce5d8abd3821c60bc4c8'),
 ('public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)','7b985771c6e6483fd919a8b6b1df7eadcfbd5bc9e1109d05a8d917790843e1b9'),
 ('public.lf_profile_native_bridge_prepare_v1(text,text,text,text)','4c7bd453af9e1900f07120bea7120f508282bf2f3e2cd877db81876f8ef7fe7d'),
 ('public.lf_record_profile_execution_step_v1(text,text,text,jsonb,text)','99cd8917b3aa5a6554b0c19430f505cca44518e4d484c98145aa94601b291c23'),
 ('public.lf_d07_recorded_step_recovery_v1(text,text,text,text,text)','3afb6d25238857220d5966368e94de7102fed0f95e632bf1caa67a04a1a110fd')
 ) AS refs(sig,sha) WHERE (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
 WHERE oid=to_regprocedure(sig)) IS DISTINCT FROM sha;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION '%',failures; END IF;
END
$guard$;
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
 recorder_enforced boolean; recorder_stack text; recorder_shadow boolean; edge_headers jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1',
  'decision','BLOCK','codes',jsonb_build_array('EXECUTION_NOT_FOUND'),'effect_authority',false); END IF;
 -- The caller payload has no occurrence authority. Only this exact envelope
 -- can request an observation; it cannot supply transport, evidence refs or CI assertions.
 recorder_enforced:=coalesce(p_occurrence='{"mode":"ENFORCED"}'::jsonb,false);
 IF recorder_enforced THEN
   GET DIAGNOSTICS recorder_stack = PG_CONTEXT;
   IF split_part(recorder_stack,chr(10),2) !~ '^PL/pgSQL function (public[.])?lf_record_operation_step_core_v1[(]'
      OR e.operation_code IS DISTINCT FROM 'EJECUCION_PERFIL_LF'
      OR e.manifest->'gate2_auto_materialized' IS DISTINCT FROM 'true'::jsonb
      OR e.manifest->>'governed_caller_method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
      OR p_event NOT IN ('ENTER','RETRY') THEN
     RAISE EXCEPTION 'Use the governed profile recorder for D06 enforcement';
   END IF;
 END IF;
 IF p_facts ? 'recorder_failure' THEN
   GET DIAGNOSTICS recorder_stack = PG_CONTEXT;
   IF split_part(recorder_stack,chr(10),2) !~ '^PL/pgSQL function (public[.])?lf_record_operation_step_core_v1[(]' THEN
     RAISE EXCEPTION 'Use the operation recorder to submit a failed attempt';
   END IF;
 END IF;
 recorder_shadow:=coalesce((recorder_enforced OR p_occurrence='{"mode":"SHADOW"}'::jsonb)
  AND coalesce(p_evidence_refs,'{}'::jsonb)='{}'::jsonb
  AND jsonb_typeof(p_facts)='object' AND p_facts ? 'evidence_payload'
  AND (p_facts - ARRAY['evidence_payload','recorder_failure'])='{}'::jsonb,false);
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
      AND (edge_headers->>'x-lf-oidc-run') ~ '^[1-9][0-9]{4,19}$'
      AND (edge_headers->>'x-lf-rpc-sha256') ~ '^[0-9a-f]{64}$' THEN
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
 -- BEGIN RECORDER FAILURE
 IF recorder_shadow AND p_facts ? 'recorder_failure' THEN
   codes:=codes||jsonb_build_array(p_facts->>'recorder_failure');
   decision:='BLOCK';
 END IF;
 -- END RECORDER FAILURE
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
  core:=core||jsonb_build_object('recorder_observation',jsonb_build_object('mode',CASE WHEN recorder_enforced THEN 'ENFORCED' ELSE 'SHADOW' END,
   'applied',recorder_enforced,'payload_sha256',private.lf_sha256_jsonb_v1(p_facts->'evidence_payload'),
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
CREATE OR REPLACE FUNCTION public.lf_record_operation_step_core_v1(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text, p_expected_operation_code text, p_expected_target_type text, p_contract_status text, p_binding_status text, p_judge_status text, p_trust_validation jsonb, p_close_on_report_output boolean, p_recorder_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_execution public.lf_operation_execution%rowtype;
  v_registry public.lf_operation_registry%rowtype;
  v_step public.lf_operation_steps%rowtype;
  v_contract public.lf_operation_step_contracts%rowtype;
  v_binding public.lf_operation_step_judge_bindings%rowtype;
  v_judge public.lf_operation_judges%rowtype;
  v_existing public.lf_operation_execution_steps%rowtype;
  v_contract_count integer := 0;
  v_binding_count integer := 0;
  v_judge_count integer := 0;
  v_prior_missing integer := 0;
  v_prior_bad integer := 0;
  v_required_not_clean integer := 0;
  v_key text;
  v_missing_keys text[] := array[]::text[];
  v_blocking_codes jsonb := '[]'::jsonb;
  v_assertions jsonb := '[]'::jsonb;
  v_hard_fails jsonb := '[]'::jsonb;
  v_pass_if_norm jsonb := '[]'::jsonb;
  v_fail_if_norm jsonb := '[]'::jsonb;
  v_result_values_norm jsonb := '[]'::jsonb;
  v_missing_pass_items text[] := array[]::text[];
  v_triggered_fail_items text[] := array[]::text[];
  v_pass_item text;
  v_fail_item text;
  v_derived_result text;
  v_block_code text;
  v_block_details jsonb := '{}'::jsonb;
  v_payload jsonb;
  v_attempt_history jsonb := '[]'::jsonb;
  v_existing_retryable boolean := false;
  v_snapshot_steps jsonb;
  v_snapshot_applies boolean := false;
  v_snapshot_invalid boolean := false;
  v_route_guard jsonb;
  v_enforce boolean:=false; v_policy jsonb; v_order jsonb; v_shadow_receipt jsonb; v_d07_recorded jsonb;
begin
  if p_execution_id is null or btrim(p_execution_id)='' or p_step_id is null or btrim(p_step_id)='' or p_actor_execution_id is null or btrim(p_actor_execution_id)='' then
    return jsonb_build_object('outcome','BLOCKED','code','STEP_IDENTITY_OR_ACTOR_MISSING','durable',false);
  end if;
  if p_step_id='init_execution' then return jsonb_build_object('outcome','BLOCKED','code','INIT_STEP_IMMUTABLE','durable',false); end if;
  if p_evidence_payload is null or jsonb_typeof(p_evidence_payload)<>'object' then return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_PAYLOAD_INVALID','durable',false); end if;
  if p_trust_validation is null
     or jsonb_typeof(p_trust_validation) is distinct from 'object'
     or not (p_trust_validation ? 'valid')
     or jsonb_typeof(p_trust_validation->'valid') is distinct from 'boolean' then
    return jsonb_build_object('outcome','BLOCKED','code','TRUST_VALIDATION_INVALID','durable',false);
  end if;

  select * into v_execution from public.lf_operation_execution where execution_id=p_execution_id for update;
  if not found or v_execution.operation_code<>p_expected_operation_code or v_execution.target_type<>p_expected_target_type then
    return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_IDENTITY_INVALID','durable',false);
  end if;
  if v_execution.status<>'IN_PROGRESS' and not (
    v_execution.operation_code='CREACION_PERFIL_LF' and p_expected_operation_code='CREACION_PERFIL_LF'
    and p_recorder_name='lf_record_creacion_perfil_step_v1' and p_step_id='report_output'
    and p_close_on_report_output is false and v_execution.status='CONTROLLED_READ_ONLY_PASS'
    and exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
      and e.step_id='close' and e.status='STEP_CLEAN_PASS')
  ) then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;

  if v_execution.operation_code='EJECUCION_ROUTER_LF' then
    p_trust_validation:=public.lf_router_execution_trust_validation_v1(
      p_execution_id,p_step_id,p_evidence_payload
    );
  end if;

  -- Frozen execution contract is authoritative when present. No silent fallback
  -- when a snapshot is malformed; legacy executions without a snapshot retain
  -- the original current-catalog behavior.
  v_snapshot_steps:=v_execution.manifest#>'{operation_policy_snapshots,PASS_POLICY,policy_payload,required_steps}';
  if v_snapshot_steps is not null then
    if jsonb_typeof(v_snapshot_steps)<>'array' or jsonb_array_length(v_snapshot_steps)=0 then
      return jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID','durable',false);
    end if;
    if exists (
      select 1 from jsonb_array_elements(v_snapshot_steps) a(value)
      where jsonb_typeof(a.value)<>'string' or nullif(btrim(a.value #>> '{}'),'') is null
    ) or (
      select count(*) from jsonb_array_elements_text(v_snapshot_steps)
    ) <> (
      select count(distinct value) from jsonb_array_elements_text(v_snapshot_steps) s(value)
    ) or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) s(value)
      where not exists (
        select 1 from public.lf_operation_steps os
        where os.operation_code=v_execution.operation_code and os.step_id=s.value
          and os.active and os.required
      )
    ) then
      return jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID','durable',false);
    end if;
    v_snapshot_applies:=true;
  end if;


  select * into v_registry from public.lf_operation_registry where operation_code=v_execution.operation_code;
  if not found or v_registry.applies_to_asset_type<>v_execution.target_type then return jsonb_build_object('outcome','BLOCKED','code','OPERATION_REGISTRY_TARGET_MISMATCH','durable',false); end if;

  select * into v_step from public.lf_operation_steps where operation_code=v_execution.operation_code and step_id=p_step_id and active is true;
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_NOT_ACTIVE','durable',false); end if;

  select count(*) into v_contract_count from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_contract_status;
  if v_contract_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_CONTRACT_NOT_EXACT','count',v_contract_count,'durable',false); end if;
  select * into v_contract from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_contract_status limit 1;

  select count(*) into v_binding_count from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_binding_status;
  if v_binding_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_BINDING_NOT_EXACT','count',v_binding_count,'durable',false); end if;
  select * into v_binding from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_binding_status limit 1;

  if v_execution.operation_code='CREACION_PERFIL_LF' then
  select count(*) into v_judge_count from public.lf_creator_pinned_judges_v1(p_execution_id) where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  else
  select count(*) into v_judge_count from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  end if;
  if v_judge_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_NOT_EXACT','count',v_judge_count,'durable',false); end if;
  if v_execution.operation_code='CREACION_PERFIL_LF' then
  select * into v_judge from public.lf_creator_pinned_judges_v1(p_execution_id) where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;
  else
  select * into v_judge from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;
  end if;

  select * into v_existing from public.lf_operation_execution_steps where execution_id=p_execution_id and step_order=v_step.step_order;
  if found and v_existing.step_id<>p_step_id then return jsonb_build_object('outcome','BLOCKED','code','STEP_ORDER_ALREADY_BOUND_TO_OTHER_STEP','durable',true); end if;
  if found then
    if v_existing.status=v_binding.clean_result_value
       and v_existing.evidence_ref is not distinct from p_evidence_ref
       and (
         (v_existing.evidence_payload - array[
           'step_result','derived_result','derived_by_judge','mini_judge_code','mini_judge_result',
           'missing_pass_items','triggered_fail_items','attempt_history','recorded_by_rpc','core_recorder',
           'trust_validation','assertions_checked','hard_fails_checked','caller_assertions_ignored',
           'blocking_findings','blocking_codes','return_to_worker_reasons','canonical_route_guard_receipt'
         ]::text[])
         is not distinct from
         (p_evidence_payload - array['assertions_checked','hard_fails_checked','caller_assertions_ignored','blocking_codes','canonical_route_guard_receipt']::text[])
       )
       and coalesce(v_existing.evidence_payload->'blocking_codes','[]'::jsonb)
           is not distinct from coalesce(p_evidence_payload->'blocking_codes','[]'::jsonb)
       and (v_existing.evidence_payload->'trust_validation') is not distinct from p_trust_validation
       and (p_trust_validation->'valid') is not distinct from 'true'::jsonb then
      return jsonb_build_object('outcome','STEP_RECORDED','replay',true,'step_id',p_step_id,'status',v_existing.status,'execution_status',v_execution.status);
    end if;
    if v_existing.status in (v_binding.blocked_result_value,v_binding.return_result_value) then
      v_existing_retryable:=true;
      if jsonb_typeof(v_existing.evidence_payload->'attempt_history')='array' then v_attempt_history:=v_existing.evidence_payload->'attempt_history'; end if;
    else
      return jsonb_build_object('outcome','BLOCKED','code','STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE','status',v_existing.status,'durable',true);
    end if;
  end if;

  -- Scope is fixed at admission. Retries before the cut retain the preceding policy.
  if v_execution.operation_code='EJECUCION_PERFIL_LF'
     and v_execution.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
     and v_execution.manifest->'gate2_auto_materialized'='true'::jsonb then
    select allowed#>'{lifecycle,recorder}' into strict v_policy from public.lf_operation_contracts
     where operation_code=v_execution.operation_code and status in ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
       and jsonb_typeof(allowed->'lifecycle')='object' and contract_sha ~ '^[0-9a-f]{64}$';
    if (v_policy @> '{"mode":"ENFORCED","scope":"GATE2_OIDC"}'::jsonb
        and isfinite((v_policy->>'from')::timestamptz) and v_execution.created_at is not null) is not true then
      raise exception 'Restore the qualified GATE2/OIDC recorder policy and admission timestamp';
    end if;
    v_enforce:=v_execution.created_at>=(v_policy->>'from')::timestamptz
      or coalesce(v_policy#>>'{previous,target}'=v_execution.target_code
        and v_execution.created_at>=(v_policy#>>'{previous,from}')::timestamptz,false);
    if v_enforce and (private.lf_d07_recorded_step_scope_v1(p_execution_id) is null
      or (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256
        is distinct from public.lf_operation_revision_sha256_v1(v_execution.operation_code)) then
      raise exception 'Recover the same pinned D07 carrier and revision before recording this step';
    end if;
  end if;
  select count(*) into v_prior_missing
  from public.lf_operation_steps s
  where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    ))
    and coalesce(s.execution_order,s.step_order)<coalesce(v_step.execution_order,v_step.step_order)
    and not exists(select 1 from public.lf_operation_execution_steps es where es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id);

  select count(*) into v_prior_bad
  from public.lf_operation_steps s
  join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id
  left join public.lf_operation_step_judge_bindings pb on pb.operation_code=s.operation_code and pb.step_order=s.step_order and pb.step_id=s.step_id and pb.status=p_binding_status
  where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    ))
    and coalesce(s.execution_order,s.step_order)<coalesce(v_step.execution_order,v_step.step_order)
    and (pb.clean_result_value is null or es.status<>pb.clean_result_value);

  if v_prior_missing>0 or v_prior_bad>0 then
    v_block_code:='PRIOR_REQUIRED_STEP_NOT_CLEAN';
    v_block_details:=jsonb_build_object('prior_missing',v_prior_missing,'prior_bad',v_prior_bad);
  end if;

  if v_block_code is null and (p_trust_validation->'valid') is distinct from 'true'::jsonb then
    v_block_code:=coalesce(nullif(p_trust_validation->>'code',''),'TRUST_VALIDATION_FAILED');
    v_block_details:=coalesce(p_trust_validation->'details','{}'::jsonb);
  end if;

  if v_block_code is null then
    for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop
      if not (p_evidence_payload ? v_key) or p_evidence_payload->v_key is null or p_evidence_payload->v_key='null'::jsonb or (jsonb_typeof(p_evidence_payload->v_key)='string' and btrim(p_evidence_payload->>v_key)='') then
        v_missing_keys:=array_append(v_missing_keys,v_key);
      end if;
    end loop;
    if cardinality(v_missing_keys)>0 then
      v_block_code:='REQUIRED_EVIDENCE_MISSING';
      v_block_details:=jsonb_build_object('missing_keys',to_jsonb(v_missing_keys));
    end if;
  end if;

  if v_block_code is null
     and v_execution.operation_code='EJECUCION_ESTRATEGIA_LF'
     and p_step_id='pre_write_execution_binding_gate' then
    v_route_guard:=public.lf_strategy_canonical_route_guard_v1(
      p_execution_id,v_execution.operation_code,false
    );
    if coalesce((v_route_guard->>'valid')::boolean,false) is not true then
      v_block_code:=coalesce(nullif(v_route_guard->>'blocking_code',''),'CANONICAL_ROUTE_GUARD_FAILED');
      v_block_details:=jsonb_build_object(
        'route_guard',v_route_guard,
        'execution_id',p_execution_id,
        'step_id',p_step_id
      );
    end if;
  end if;

  if v_block_code is null and p_evidence_payload ? 'blocking_codes' then
    if jsonb_typeof(p_evidence_payload->'blocking_codes')<>'array' then v_block_code:='BLOCKING_CODES_INVALID';
    else v_blocking_codes:=p_evidence_payload->'blocking_codes'; if jsonb_array_length(v_blocking_codes)>0 then v_block_code:=coalesce(v_contract.blocking_code,'STEP_BLOCKED'); v_block_details:=jsonb_build_object('caller_blocking_codes',v_blocking_codes); end if; end if;
  end if;

  if jsonb_typeof(v_judge.result_values)='array' then v_result_values_norm:=v_judge.result_values;
  elsif jsonb_typeof(v_judge.result_values)='object' then select coalesce(jsonb_agg(value order by key),'[]'::jsonb) into v_result_values_norm from jsonb_each_text(v_judge.result_values) where value is not null and btrim(value)<>'';
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_RESULT_VALUES_SHAPE_INVALID','durable',false); end if;

  if jsonb_typeof(v_judge.pass_if)='array' then v_pass_if_norm:=v_judge.pass_if;
  elsif jsonb_typeof(v_judge.pass_if)='object' and jsonb_typeof(v_judge.pass_if->'pass_if')='array' then v_pass_if_norm:=v_judge.pass_if->'pass_if';
  elsif jsonb_typeof(v_judge.pass_if)='object' then select coalesce(jsonb_agg(key order by key),'[]'::jsonb) into v_pass_if_norm from jsonb_each(v_judge.pass_if) where value='true'::jsonb;
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_PASS_IF_SHAPE_INVALID','durable',false); end if;

  if jsonb_typeof(v_judge.fail_if)='array' then v_fail_if_norm:=v_judge.fail_if;
  elsif jsonb_typeof(v_judge.fail_if)='object' and jsonb_typeof(v_judge.fail_if->'fail_if')='array' then v_fail_if_norm:=v_judge.fail_if->'fail_if';
  elsif jsonb_typeof(v_judge.fail_if)='object' then select coalesce(jsonb_agg(key order by key),'[]'::jsonb) into v_fail_if_norm from jsonb_each(v_judge.fail_if) where value='true'::jsonb;
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_FAIL_IF_SHAPE_INVALID','durable',false); end if;

  if (p_trust_validation->'valid') is not distinct from 'true'::jsonb
     and not (p_trust_validation ? 'server_assertions') then
    return jsonb_build_object('outcome','BLOCKED','code','SERVER_ASSERTIONS_REQUIRED_FOR_VALID_TRUST','durable',false);
  end if;
  v_assertions:=coalesce(p_trust_validation->'server_assertions','[]'::jsonb);
  v_hard_fails:=coalesce(p_trust_validation->'server_hard_fails','[]'::jsonb);
  if jsonb_typeof(v_assertions)<>'array' or jsonb_typeof(v_hard_fails)<>'array' then
    if v_block_code is null then v_block_code:='JUDGE_EVIDENCE_ARRAYS_INVALID'; v_block_details:='{}'::jsonb; end if;
  end if;

  if v_block_code is null then
    for v_fail_item in select jsonb_array_elements_text(v_fail_if_norm) loop
      if exists(select 1 from jsonb_array_elements_text(v_hard_fails) hf where hf=v_fail_item) then v_triggered_fail_items:=array_append(v_triggered_fail_items,v_fail_item); end if;
    end loop;
    if cardinality(v_triggered_fail_items)>0 then
      v_block_code:='JUDGE_FAIL_CONDITION_TRIGGERED';
      v_block_details:=jsonb_build_object('triggered_fail_items',to_jsonb(v_triggered_fail_items));
    else
      for v_pass_item in select jsonb_array_elements_text(v_pass_if_norm) loop
        if not exists(select 1 from jsonb_array_elements_text(v_assertions) pa where pa=v_pass_item) then v_missing_pass_items:=array_append(v_missing_pass_items,v_pass_item); end if;
      end loop;
      if cardinality(v_missing_pass_items)>0 then v_derived_result:=v_binding.return_result_value; else v_derived_result:=v_binding.clean_result_value; end if;
    end if;
  end if;

  begin
    v_shadow_receipt:=public.lf_execution_transition_decide_v1(p_execution_id,p_step_id,
      case when v_existing_retryable then 'RETRY' else 'ENTER' end,
      jsonb_build_object('mode',case when v_enforce then 'ENFORCED' else 'SHADOW' end),jsonb_build_object('evidence_payload',p_evidence_payload) ||
      case when v_block_code is not null or cardinality(v_missing_pass_items)>0 then
        jsonb_build_object('recorder_failure',coalesce(v_block_code,'JUDGE_PASS_CONDITIONS_INCOMPLETE'))
      else '{}'::jsonb end,'{}'::jsonb);
  exception when others then
    if v_enforce then raise; end if; -- Observation cannot become a new execution gate. Do not present a missing
    -- receipt as PASS. Preserve a bounded diagnostic without payload or secrets.
    raise warning 'D06_A1_SHADOW_RECEIPT_UNAVAILABLE execution=% step=% sqlstate=%; action=RECONCILE_TRANSITION_RECEIPT_AND_REVALIDATE',p_execution_id,p_step_id,SQLSTATE;
  end;

  if v_enforce then
    if (v_shadow_receipt->>'receipt_sha256'=private.lf_sha256_jsonb_v1(v_shadow_receipt-'receipt_sha256')
       and v_shadow_receipt->>'execution_id'=p_execution_id and v_shadow_receipt->>'step_id'=p_step_id
       and v_shadow_receipt->>'event'=case when v_existing_retryable then 'RETRY' else 'ENTER' end
       and v_shadow_receipt @> '{"recorder_observation":{"mode":"ENFORCED","applied":true},"effect_authority":false}'::jsonb
       and v_shadow_receipt#>>'{recorder_observation,payload_sha256}'=private.lf_sha256_jsonb_v1(p_evidence_payload)
       and v_shadow_receipt#>>'{stage_context,harness,producer_binding,state}'='DECLARATION_VERIFIED'
       and v_shadow_receipt#>>'{stage_context,harness,step_contract_pin_match}'='true'
       and v_shadow_receipt#>>'{occurrence,execution_id}'=p_execution_id
       and v_shadow_receipt#>>'{occurrence,step_id}'=p_step_id
       and v_shadow_receipt#>>'{occurrence,authority_receipt_ref}' like 'github-oidc://'||v_execution.target_repo||'/actions/runs/%'
       and v_shadow_receipt#>>'{occurrence,request_sha256}' ~ '^[0-9a-f]{64}$'
       and v_shadow_receipt->>'decision' in ('ALLOW','ALLOW_WITH_UNDETERMINED','BLOCK','REPAIR')) is not true then
      raise exception 'Reconcile D06 identity, envelope, pins and OIDC on the same step';
    end if;
    if v_shadow_receipt->>'decision' in ('BLOCK','REPAIR') then
      v_block_code:=coalesce(v_block_code,v_shadow_receipt#>>'{codes,0}',v_contract.blocking_code,'STEP_BLOCKED');
      v_block_details:=coalesce(v_block_details,'{}'::jsonb)||jsonb_build_object(
        'd06_receipt',v_shadow_receipt->>'receipt_sha256','d06_codes',v_shadow_receipt->'codes',
        'd06_decision',v_shadow_receipt->>'decision');
    end if;
  end if;
  if v_block_code is not null then v_derived_result:=v_binding.blocked_result_value; end if;
  if not exists(select 1 from jsonb_array_elements_text(v_result_values_norm) rv where rv=v_derived_result) then return jsonb_build_object('outcome','BLOCKED','code','DERIVED_RESULT_NOT_ALLOWED_BY_JUDGE','derived_result',v_derived_result,'durable',false); end if;

  v_payload:=(p_evidence_payload - array['assertions_checked','hard_fails_checked','caller_assertions_ignored']::text[])
    || jsonb_build_object(
      'assertions_checked',v_assertions,
      'hard_fails_checked',v_hard_fails,
      'caller_assertions_ignored',true
    );
  if v_route_guard is not null then
    v_payload:=v_payload||jsonb_build_object('canonical_route_guard_receipt',v_route_guard);
  end if;
  for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop if not (v_payload ? v_key) then v_payload:=v_payload||jsonb_build_object(v_key,null); end if; end loop;

  if v_derived_result=v_binding.blocked_result_value then
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','BLOCKED','code',v_block_code,'evidence_ref',p_evidence_ref,'details',v_block_details));
    v_payload:=v_payload||jsonb_build_object('blocking_findings',jsonb_build_array(v_block_code),'blocking_codes',jsonb_build_array(v_block_code),'return_to_worker_reasons','[]'::jsonb);
  elsif v_derived_result=v_binding.return_result_value then
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','RETURN','code','JUDGE_PASS_CONDITIONS_INCOMPLETE','evidence_ref',p_evidence_ref,'details',jsonb_build_object('missing_pass_items',to_jsonb(v_missing_pass_items))));
    v_payload:=v_payload||jsonb_build_object('blocking_findings','[]'::jsonb,'blocking_codes','[]'::jsonb,'return_to_worker_reasons',to_jsonb(v_missing_pass_items));
  else
    v_payload:=v_payload||jsonb_build_object('blocking_findings','[]'::jsonb,'blocking_codes','[]'::jsonb,'return_to_worker_reasons','[]'::jsonb);
  end if;

  v_payload:=v_payload||jsonb_build_object('step_result',v_derived_result,'derived_result',v_derived_result,'derived_by_judge',v_binding.judge_code,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_derived_result,'missing_pass_items',to_jsonb(v_missing_pass_items),'triggered_fail_items',to_jsonb(v_triggered_fail_items),'attempt_history',v_attempt_history,'recorded_by_rpc',p_recorder_name,'core_recorder','lf_record_operation_step_core_v1','trust_validation',p_trust_validation);

  if v_existing_retryable then
    update public.lf_operation_execution_steps set status=v_derived_result,evidence_ref=p_evidence_ref,evidence_payload=v_payload,notes='Retry persisted transactionally by operation-neutral recorder core.' where execution_id=p_execution_id and step_order=v_step.step_order and step_id=p_step_id;
  else
    insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
    values(p_execution_id,v_step.step_order,p_step_id,v_derived_result,p_evidence_ref,v_payload,'Recorded transactionally by operation-neutral recorder core.',p_actor_execution_id);
  end if;

  -- A3: observe the durable outcome, not a shadow denial on a clean step.
  begin
    if v_shadow_receipt->>'receipt_sha256' is not null then
      v_d07_recorded:=public.lf_d07_recorded_step_recovery_v1(p_execution_id,p_step_id,v_shadow_receipt->>'receipt_sha256');
    end if;
  exception when others then
    if v_enforce then raise; end if; raise warning 'D07_RECORDED_STEP_ORDER_UNAVAILABLE execution=% step=% sqlstate=%; action=RECONCILE_D06_AND_DURABLE_STEP',p_execution_id,p_step_id,SQLSTATE;
  end;

  if v_enforce and v_shadow_receipt->>'decision' in ('BLOCK','REPAIR') then
    v_order:=v_d07_recorded->'order';
    if (v_order->>'execution_id'=p_execution_id and v_order->>'step_id'=p_step_id
      and v_order->>'source_d06_receipt_sha256'=v_shadow_receipt->>'receipt_sha256'
      and v_order->>'state' in ('OFFERED','BLOCKED') and nullif(btrim(v_order->>'action'),'') is not null
      and v_order->>'deadline' is not null and isfinite((v_order->>'deadline')::timestamptz)
      and (v_order->>'state'='BLOCKED' or (v_order->>'deadline')::timestamptz>clock_timestamp())
      and v_order->'budget' ?& array['max_attempts','attempts_used','remaining']
      and v_order->'carrier'=private.lf_d07_recorded_step_scope_v1(p_execution_id)) is not true then
      raise exception 'Recover the same D07 order with its original deadline, carrier and budget';
    end if;
  end if;
  if v_derived_result=v_binding.clean_result_value and p_close_on_report_output and p_step_id='report_output' then
    select count(*) into v_required_not_clean
    from public.lf_operation_steps s
    left join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id
    left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_order=s.step_order and b.step_id=s.step_id and b.status=p_binding_status
    where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    )) and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);
    if v_required_not_clean>0 then raise exception 'OPERATION_COMPLETION_NOT_CLEAN execution=% required_not_clean=%',p_execution_id,v_required_not_clean; end if;
    update public.lf_operation_execution set status='COMPLETED',completed_at=coalesce(completed_at,now()),manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('operation_closed',true,'next_gate',coalesce(p_evidence_payload->'next_gate',manifest->'next_gate')),updated_by_execution_id=p_actor_execution_id,updated_at=now() where execution_id=p_execution_id and status='IN_PROGRESS';
  end if;

  return jsonb_build_object('outcome',case when v_derived_result=v_binding.clean_result_value then 'STEP_RECORDED' when v_derived_result=v_binding.return_result_value then 'RETURN_TO_ROUTER' else 'BLOCKED' end,'replay',false,'execution_id',p_execution_id,'operation_code',v_execution.operation_code,'step_id',p_step_id,'step_order',v_step.step_order,'execution_order',v_step.execution_order,'status',v_derived_result,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_derived_result,'next_gate',v_contract.next_if_pass,'resumed_from_blocked',v_existing_retryable,'prior_attempt_count',jsonb_array_length(v_attempt_history),'code',v_block_code)||case when v_d07_recorded is not null then jsonb_build_object('d07_step_recovery',v_d07_recorded) else '{}'::jsonb end;
end;
$function$
;
-- Negative evidence only. No caller assertions, raw exception, credential or product data.
CREATE FUNCTION private.lf_record_loader_failure_v1(p_id text,p_step text,p_actor text,p_failure jsonb)
RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog,public AS $loader$
DECLARE
 e public.lf_operation_execution%ROWTYPE;
 reason text:=coalesce(nullif(p_failure->>'blocking_code',''),'STEP_LOADER_EXCEPTION');
 material jsonb; recorded jsonb; pending jsonb;
BEGIN
 SELECT * INTO STRICT e FROM public.lf_operation_execution WHERE execution_id=p_id FOR UPDATE;
 IF p_actor IS DISTINCT FROM p_id OR e.status IS DISTINCT FROM 'IN_PROGRESS' THEN
   RAISE EXCEPTION 'Recover the original active execution and actor before recording failure';
 END IF;
 pending:=private.lf_d07_recorded_step_latest_v1(p_id,p_step);
 IF pending#>>'{order,state}' IN ('OFFERED','BLOCKED') THEN
   RETURN jsonb_build_object('status','BLOCKED','execution_id',p_id,'step_id',p_step,
     'blocking_code',reason,'d07_step_recovery',pending,'router_reentry_required',false);
 END IF;
 material:=jsonb_build_object('execution_id',p_id,'step_id',p_step,
   'blocking_codes',jsonb_build_array(reason),'failure_sha256',private.lf_sha256_jsonb_v1(coalesce(p_failure,'{}'::jsonb)));
 recorded:=public.lf_record_operation_step_core_v1(p_id,p_step,
   'lf-harness://failure/'||private.lf_sha256_jsonb_v1(material),material,p_actor,
   e.operation_code,e.target_type,'ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT',
   jsonb_build_object('valid',false,'code',reason,'details',material),false,'lf_record_loader_failure_v1');
 IF (recorded->>'outcome'='BLOCKED' AND recorded#>>'{d07_step_recovery,order,execution_id}'=p_id
   AND recorded#>>'{d07_step_recovery,order,step_id}'=p_step) IS NOT TRUE THEN
   RAISE EXCEPTION 'Recover the authenticated recorder and exact D07 order before retrying this step';
 END IF;
 RETURN recorded||jsonb_build_object('status','BLOCKED','blocking_code',reason,'router_reentry_required',false);
END
$loader$;
REVOKE ALL ON FUNCTION private.lf_record_loader_failure_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.lf_profile_native_bridge_prepare_v1(p_execution_id text, p_source_revision text, p_source_digest text, p_actor_execution_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  e public.lf_operation_execution%rowtype;
  v_handoff jsonb;
  v_valid jsonb;
  v_actor text;
  v_slug text;
  v_source_ref text;
  v_existing text;
  v_step jsonb;
  v_input jsonb;
  v_base_context jsonb;
  v_context jsonb;
  v_baseline jsonb;
  v_clean integer;
  v_policy_selection jsonb;
  v_ig_ticket jsonb;
  v_skill_plan jsonb;
  v_skill_item jsonb;
  v_skill_result jsonb;
  v_skill_findings jsonb:='[]'::jsonb;
  v_skill_receipts jsonb:='[]'::jsonb;
  v_skill_selection_findings jsonb:='[]'::jsonb;
  v_input_governance_findings jsonb:='[]'::jsonb;
  v_skill_input jsonb;
  v_skill_code text;
  v_skill_ig jsonb;
  v_selector_finding jsonb;
  v_late jsonb;
BEGIN
  IF nullif(btrim(coalesce(p_execution_id,'')),'') IS NULL
     OR coalesce(p_source_revision,'') !~ '^[0-9a-f]{40}$'
     OR coalesce(p_source_digest,'') !~ '^sha256:[0-9a-f]{64}$' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_SOURCE_BINDING_INVALID'
    );
  END IF;

  SELECT * INTO e
  FROM public.lf_operation_execution
  WHERE execution_id=p_execution_id FOR UPDATE;

  IF NOT FOUND
     OR e.operation_code<>'EJECUCION_PERFIL_LF'
     OR e.target_type<>'PERFIL'
     OR e.status<>'IN_PROGRESS'
     OR NOT COALESCE(
       (e.manifest->>'executor_mode'='GPT_NATIVE'
        AND e.manifest->>'executor_provider'='OPENAI_CHATGPT_NATIVE')
       OR (e.manifest->>'executor_mode'='CLAUDE_NATIVE'
        AND e.manifest->>'executor_provider'='ANTHROPIC_CLAUDE_NATIVE'),
       false) THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_EXECUTION_INVALID'
    );
  END IF;

  v_handoff:=e.manifest->'router_profile_handoff';
  v_valid:=public.lf_router_profile_execution_handoff_validate_v1(
    v_handoff,
    v_handoff->>'literal_request',
    e.target_code
  );
  IF coalesce((v_valid->>'valid')::boolean,false) IS NOT TRUE THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_HANDOFF_INVALID',
      'handoff_validation',v_valid
    );
  END IF;

  SELECT metadata->>'profile_slug' INTO v_slug
  FROM public.lf_activos
  WHERE codigo_activo=e.target_code
    AND tipo_activo='PERFIL'
    AND archived_at IS NULL;

  IF nullif(v_slug,'') IS NULL
     OR nullif(e.target_repo,'') IS NULL
     OR nullif(e.target_path,'') IS NULL THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_PROFILE_SOURCE_UNRESOLVED'
    );
  END IF;

  v_actor:=coalesce(nullif(btrim(p_actor_execution_id),''),p_execution_id);
  v_source_ref:='github://'||e.target_repo||'@'||p_source_revision||'/'||e.target_path;

  SELECT status INTO v_existing
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id AND step_id='profile_resolve';

  IF v_existing IS NULL THEN
    v_step:=public.lf_record_profile_execution_step_v1(
      p_execution_id,
      'profile_resolve',
      'supabase://public.lf_activos/'||e.target_code,
      jsonb_build_object(
        'exact_profile_resolved',true,
        'codigo_activo',e.target_code,
        'profile_slug',v_slug
      ),
      v_actor
    );
    IF v_step->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' THEN
      RETURN v_step||jsonb_build_object('status','BLOCKED','blocking_code',
        coalesce(v_step->>'code','STEP_RECORDER_NOT_CLEAN'),'router_reentry_required',false);
    END IF;
  ELSIF v_existing<>'STEP_PASS_WITH_EVIDENCE' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_PROFILE_RESOLVE_NOT_CLEAN',
      'step_status',v_existing
    );
  END IF;

  SELECT status INTO v_existing
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id AND step_id='profile_source_read';

  IF v_existing IS NULL THEN
    v_step:=public.lf_record_profile_execution_step_v1(
      p_execution_id,
      'profile_source_read',
      v_source_ref,
      jsonb_build_object(
        'profile_source_ref',v_source_ref,
        'source_revision',p_source_revision,
        'profile_source_digest',p_source_digest,
        'profile_source_path',e.target_path
      ),
      v_actor
    );
    IF v_step->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' THEN
      RETURN v_step||jsonb_build_object('status','BLOCKED','blocking_code',
        coalesce(v_step->>'code','STEP_RECORDER_NOT_CLEAN'),'router_reentry_required',false);
    END IF;
  ELSIF v_existing<>'STEP_PASS_WITH_EVIDENCE' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_PROFILE_SOURCE_NOT_CLEAN',
      'step_status',v_existing
    );
  END IF;

  SELECT evidence_payload INTO v_input
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='input_validate'
    AND status='STEP_PASS_WITH_EVIDENCE';

  IF v_input IS NULL THEN
    BEGIN
      v_input:=public.lf_profile_execution_input_validate_v1(
      p_execution_id,
      v_handoff->>'literal_request',
      v_source_ref,
      v_handoff
    );
    EXCEPTION
      WHEN query_canceled OR lock_not_available THEN
        v_input:=jsonb_build_object('status','BLOCKED','blocking_code','STEP_LOADER_TIMEOUT');
      WHEN serialization_failure OR deadlock_detected THEN RAISE;
      WHEN OTHERS THEN
        v_input:=jsonb_build_object('status','BLOCKED','blocking_code','STEP_LOADER_EXCEPTION','sqlstate',SQLSTATE);
    END;

    IF coalesce(v_input->>'status','BLOCKED') IN ('BLOCKED','FAILED','ERROR','TIMEOUT')
       AND e.manifest->'gate2_auto_materialized'='true'::jsonb
       AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
       AND EXISTS (SELECT 1 FROM public.lf_operation_contracts oc
        WHERE oc.operation_code=e.operation_code AND oc.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
        AND (oc.allowed#>'{lifecycle,recorder}') @> '{"mode":"ENFORCED","scope":"GATE2_OIDC"}'::jsonb
        AND e.created_at >= (oc.allowed#>>'{lifecycle,recorder,from}')::timestamptz) THEN
      RETURN private.lf_record_loader_failure_v1(p_execution_id,'input_validate',v_actor,v_input);
    END IF;
    IF v_input->>'status' IS DISTINCT FROM 'READY' THEN
      IF v_input->>'status'='SCREEN_SELECTION_REQUIRED'
         AND v_input->>'next_action'='RUN_SCREEN_SEMANTIC_SELECTION_AND_SUBMIT'
         AND jsonb_typeof(v_input->'screen_selection_request')='object'
      THEN
        RETURN jsonb_build_object(
          'status','SCREEN_SELECTION_REQUIRED',
          'blocking_code',null,
          'execution_id',p_execution_id,
          'screen_selection_request',v_input->'screen_selection_request',
          'selection_mode','DETERMINISTIC_SHORTLIST_THEN_SEMANTIC',
          'semantic_selection_required',true,
          'submit_entrypoint','public.lf_profile_screen_selector_semantic_submit_v1',
          'submit_raw_entrypoint','public.lf_profile_screen_selector_semantic_submit_raw_v1',
          'next_action','SUBMIT_SCREEN_SELECTION_AND_RETRY_SAME_NATIVE_BRIDGE_PREPARE',
          'resume_via','EJECUCION_PERFIL_LF/input_validate',
          'router_reentry_required',false
        );
      END IF;


      RETURN jsonb_build_object(
        'status',coalesce(v_input->>'status','BLOCKED'),
        'blocking_code',coalesce(
          v_input->>'blocking_code',
          'BLOCK_PROFILE_NATIVE_BRIDGE_INPUT_VALIDATE_NOT_READY'
        ),
        'execution_id',p_execution_id,
        'input_validate',v_input,
        'router_reentry_required',false
      );
    END IF;


    -- Step40 executes all policy-selected READ_ONLY skills; never Router-owned.

    v_skill_plan:=public.lf_profile_execution_plan_for_run_v1(p_execution_id,NULL::jsonb);
    IF e.manifest->'skill_selection_decision' IS NULL
       AND v_skill_plan->>'skill_selection_status'='SKILL_SELECTION_PENDING_FINDING' THEN
      RETURN jsonb_build_object('status','SKILL_SELECTION_REQUIRED',
        'execution_id',p_execution_id,'operation_plan',v_skill_plan,
        'next_action','SUBMIT_SKILL_SELECTION','router_reentry_required',false);
    END IF;
    -- Content findings from the selector are part of Step40's evidence even
    -- when the plan is READY with zero skills. They are not a blocking gate.
    IF jsonb_typeof(v_skill_plan->'content_findings')='array' THEN
      FOR v_selector_finding IN
        SELECT value FROM jsonb_array_elements(v_skill_plan->'content_findings') LOOP
        v_skill_findings:=v_skill_findings||jsonb_build_array(
          v_selector_finding||jsonb_build_object(
            'skill_code','SKILL_SELECTION','status','SKILL_CONTENT_FINDING',
            'continuation_allowed',true,'production_authorized',false));
      END LOOP;
    END IF;
    -- Selected skills are optional to profile continuation. A missing/invalid
    -- skill plan produces an auditable READ_ONLY finding, never implicit skill
    -- execution or permission to write. Router/scope validation is unchanged.
    IF v_skill_plan->>'status'='SKILL_SELECTION_PENDING_FINDING'
       AND jsonb_typeof(v_skill_plan#>'{selection_receipt,required_skills}')='array' THEN
      -- Optional semantic choice is NOT automatically selected. Execute
      -- deterministic mandatory skills from verified DB policy while leaving
      -- optional selection as an auditable finding. No skill scope expansion.
      v_skill_findings:=v_skill_findings||jsonb_build_array(jsonb_build_object(
        'skill_code','OPTIONAL_SKILL_SELECTION',
        'status','SKILL_FAILED_AS_FINDING',
        'blocking_code','SKILL_OPTIONAL_SEMANTIC_DECISION_DEFERRED',
        'remediation_action','NATIVE_SEMANTIC_REVIEW_IN_GOVERNED_FOLLOWUP',
        'continuation_allowed',true,'production_authorized',false,
        'policy_receipt',v_skill_plan->'selection_receipt'));
      v_skill_plan:=v_skill_plan||jsonb_build_object(
        'status','READY',
        'skills',v_skill_plan#>'{selection_receipt,required_skills}',
        'selection_mode','REQUIRED_POLICY_WITH_OPTIONAL_DEFERRED');
    ELSIF v_skill_plan->>'status'<>'READY' THEN
      v_skill_findings:=v_skill_findings||jsonb_build_array(jsonb_build_object(
        'skill_code','SKILL_POLICY_SELECTION',
        'status','SKILL_FAILED_AS_FINDING',
        'blocking_code',coalesce(v_skill_plan->>'blocking_code','SKILL_POLICY_NOT_READY'),
        'remediation_action','REPAIR_PROFILE_SKILL_POLICY_AND_RERUN_SKILL',
        'continuation_allowed',true,'production_authorized',false,
        'policy_receipt',v_skill_plan));
      v_skill_plan:=jsonb_build_object('status','READY','skills','[]'::jsonb);
    END IF;
    FOR v_skill_item IN SELECT x FROM jsonb_array_elements(v_skill_plan->'skills') x LOOP
      v_skill_code:=v_skill_item->>'skill_code';
      IF v_skill_item->>'effect'<>'READ_ONLY' THEN
        v_skill_receipts:=v_skill_receipts||jsonb_build_array(
          jsonb_build_object('skill_code',v_skill_code,'status','DEFERRED_NOT_STEP40',
             'effect_authorized',false));
        CONTINUE;
      END IF;
      IF public.lf_profile_native_spec_contract_v1(e.target_code,v_skill_code,v_handoff->>'channel') IS NOT NULL THEN
        v_skill_receipts:=v_skill_receipts||jsonb_build_array(jsonb_build_object('skill_code',v_skill_code,'status','DEFERRED_NATIVE_SPEC_REQUIRED','effect_authorized',false));
        CONTINUE;
      END IF;
      v_skill_input:=jsonb_build_object(
        'execution_id',p_execution_id,
        'request_text',v_handoff->>'literal_request',
        'profile_code',e.target_code,
        'scope',v_input->'resolved_scope',
        'consumer','CONTEXT_PACK',
        'pantalla_codigo',v_input#>>'{resolved_scope,resolved_screen_code}'
      );
      v_skill_result:=public.lf_profile_skill_invoke_selected_v1(
        p_execution_id,v_handoff->>'channel',v_skill_code,v_skill_input,e.manifest->'skill_selection_decision'
      );
      IF v_skill_result->>'status'='RUNTIME_REQUIRED' THEN
        v_ig_ticket:=public.lf_profile_skill_runtime_ticket_issue_v1(
          p_execution_id,v_skill_code,v_skill_input);
        IF v_ig_ticket->>'status'='AUTHORIZED' THEN
          RETURN jsonb_build_object(
            'status','SKILL_RUNTIME_REQUIRED','skill_code',v_skill_code,
            'execution_id',p_execution_id,'input_validate',v_input,
            'input_governance_runtime_request',jsonb_build_object(
              'transport','DIRECT_EDGE_INVOCATION',
              'runtime_orchestrator','SUPABASE_EDGE_FUNCTION:lf-profiles-governance-caller-v1',
              'runtime_slug',v_ig_ticket->>'runtime_slug',
              'request_headers',jsonb_build_object(
                'X-LF-Profile-Runtime-Ticket',v_ig_ticket->>'ticket'),
              'request_body',jsonb_build_object(
                'action','profile_skill_runtime_v1','execution_id',p_execution_id,
                'skill_code',v_skill_code) ||
                CASE WHEN v_skill_code='INPUT_GOVERNANCE_CONTEXT_PACK'
                     THEN jsonb_build_object('pantalla_id',v_ig_ticket->'pantalla_id')
                     ELSE '{}'::jsonb END,
              'terminal_statuses',jsonb_build_array('READY','BLOCKED','HUMAN_DECISION_REQUIRED','FAILED'),
              'continuation_statuses',jsonb_build_array('VALIDATOR_RESUME_REQUIRED'),
              'ticket_expires_at',v_ig_ticket->'expires_at',
              'queue_required',false,'polling_required',false),
            'next_action','INVOKE_SELECTED_SKILL_RUNTIME_AND_RETRY_SAME_BRIDGE',
            'router_reentry_required',false);
        END IF;
        v_skill_result:=jsonb_build_object('status','SKILL_FAILED_AS_FINDING',
          'blocking_code',coalesce(v_ig_ticket->>'code','SKILL_RUNTIME_TICKET_NOT_AUTHORIZED'),
          'ticket_status',v_ig_ticket->>'status','skill_code',v_skill_code,
          'attempt_count',v_ig_ticket->'attempt_count',
          'remediation_action','INVESTIGATE_SKILL_RUNTIME_AND_RECURATE_SOURCES_GOVERNED',
          'continuation_allowed',true,'production_authorized',false);
      END IF;
      v_skill_receipts:=v_skill_receipts||jsonb_build_array(jsonb_build_object(
        'skill_code',v_skill_code,'result',v_skill_result));
      IF v_skill_code='INPUT_GOVERNANCE_CONTEXT_PACK' THEN
        v_skill_ig:=coalesce(v_skill_result#>'{output,input_governance}',
          v_skill_result->'input_governance','{}'::jsonb);
        IF v_skill_result->>'status' NOT IN ('READY','COMPLETED','SKIPPED','PASS') THEN
          -- IG is only a policy-selected READ_ONLY skill; its failure is a
          -- finding, not a success claim or a gate for Step45/50/70/80.
          v_skill_ig:=v_skill_ig||jsonb_build_object(
            'status','BLOCKED',
            'blocking_code',coalesce(v_skill_result->>'blocking_code',
                                     v_skill_result->>'status','IG_SKILL_NOT_READY'),
            'continuation_allowed',true,
            'remediation_action',coalesce(v_skill_result->>'remediation_action',
              'RECURATE_IG_FROM_CURRENT_CANONICAL_SOURCES'),
            'production_authorized',false,'promotion_authorized',false);
        END IF;
      END IF;
      IF v_skill_result->>'status' NOT IN ('READY','COMPLETED','SKIPPED','PASS') THEN
        v_skill_findings:=v_skill_findings||jsonb_build_array(jsonb_build_object(
           'skill_code',v_skill_code,'status','SKILL_FAILED_AS_FINDING',
           'blocking_code',coalesce(v_skill_result->>'blocking_code',
                                     v_skill_result->>'status','SKILL_FAILED'),
           'continuation_allowed',true,
           'remediation_action',coalesce(v_skill_result->>'remediation_action',
             'REVIEW_SKILL_SOURCE_POLICY_AND_RETRY_GOVERNED'),
           'evidence_ref',v_skill_result->>'evidence_ref',
           'receipt',v_skill_result));
      END IF;
    END LOOP;

    SELECT coalesce(jsonb_agg(f.value),'[]'::jsonb)
      INTO v_skill_selection_findings
      FROM jsonb_array_elements(v_skill_findings) f
      WHERE f.value->>'skill_code' IN
        ('SKILL_SELECTION','OPTIONAL_SKILL_SELECTION','SKILL_POLICY_SELECTION');
    IF EXISTS (SELECT 1 FROM jsonb_array_elements(v_skill_receipts) r
               WHERE r.value->>'skill_code'='INPUT_GOVERNANCE_CONTEXT_PACK'
                 AND jsonb_typeof(r.value->'result')='object') THEN
      SELECT coalesce(jsonb_agg(f.value),'[]'::jsonb)
        INTO v_input_governance_findings
        FROM jsonb_array_elements(v_skill_findings) f
        WHERE f.value->>'skill_code'='INPUT_GOVERNANCE_CONTEXT_PACK';
      IF jsonb_typeof(v_skill_ig->'findings')='array' THEN
        v_input_governance_findings:=v_input_governance_findings||
          (v_skill_ig->'findings');
      END IF;
    END IF;
    v_input:=v_input||jsonb_build_object(
      'skill_selection_closed',true,
      'skill_selection_status',v_skill_plan->>'skill_selection_status',
      'skill_selection_plan_sha256',encode(extensions.digest(convert_to(v_skill_plan::text,'UTF8'),'sha256'),'hex'),
      'skill_selection_findings',v_skill_selection_findings,
      'input_governance_findings',v_input_governance_findings,
      'skill_execution_receipts',v_skill_receipts,
      'skill_findings',v_skill_findings,
      'analysis_scope',case when coalesce((e.manifest->>'governed_repair_write')::boolean,false) then 'GOVERNED_REPAIR' when jsonb_array_length(v_input_governance_findings)>0 then 'READ_ONLY_WITH_IG_FINDINGS' else 'READ_ONLY_PROFILE_VALIDATION' end,
      'input_governance',coalesce(v_skill_ig,'{}'::jsonb)
          ||jsonb_build_object('analysis_scope',
              case when coalesce((e.manifest->>'governed_repair_write')::boolean,false) then 'GOVERNED_REPAIR' when jsonb_array_length(v_input_governance_findings)>0 then 'READ_ONLY_WITH_IG_FINDINGS' else 'READ_ONLY_PROFILE_VALIDATION' end,
              'production_authorized',false,'promotion_authorized',false),
      'production_authorized',false,'promotion_authorized',false,
      'ig_security_clearance',false,
      'mutation_authorized',coalesce((e.manifest->>'governed_repair_write')::boolean,false),
      'allowed_actions',jsonb_build_array('ANALYZE','PROPOSE','VALIDATE','REPORT')
    );
    v_step:=public.lf_record_profile_execution_step_v1(
      p_execution_id,
      'input_validate',
      'supabase://public.lf_profile_execution_input_validate_v1/'||p_execution_id,
      v_input,
      v_actor
    );
    IF v_step->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' THEN
      RETURN v_step||jsonb_build_object('status','BLOCKED','blocking_code',
        coalesce(v_step->>'code','STEP_RECORDER_NOT_CLEAN'),'router_reentry_required',false);
    END IF;

  END IF;

  -- Reconcile a semantic choice made after Step40 was persisted, before Step50.
  -- The old Step40 PASS is never rewritten. The new receipt is append-only.
  v_late:=public.lf_profile_skill_reconcile_late_v1(p_execution_id);
  IF v_late->>'status'='SKILL_RUNTIME_REQUIRED' THEN RETURN v_late; END IF;
  IF v_late->>'status'<>'READY' THEN
    RETURN jsonb_build_object('status','BLOCKED',
      'blocking_code',coalesce(v_late->>'blocking_code','SKILL_LATE_RECONCILIATION_INVALID'),
      'late_skill_reconciliation',v_late);
  END IF;

  SELECT evidence_payload INTO v_context
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='context_admission'
    AND status='STEP_PASS_WITH_EVIDENCE';

  IF v_context IS NULL THEN
    BEGIN
      v_base_context:=public.lf_profile_execution_context_admission_v1(p_execution_id);
    EXCEPTION
      WHEN query_canceled OR lock_not_available THEN
        v_base_context:=jsonb_build_object('status','BLOCKED','blocking_code','STEP_LOADER_TIMEOUT');
      WHEN serialization_failure OR deadlock_detected THEN RAISE;
      WHEN OTHERS THEN
        v_base_context:=jsonb_build_object('status','BLOCKED','blocking_code','STEP_LOADER_EXCEPTION','sqlstate',SQLSTATE);
    END;
    IF coalesce(v_base_context->>'status','BLOCKED') IN ('BLOCKED','FAILED','ERROR','TIMEOUT')
       AND e.manifest->'gate2_auto_materialized'='true'::jsonb
       AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
       AND EXISTS (SELECT 1 FROM public.lf_operation_contracts oc
        WHERE oc.operation_code=e.operation_code AND oc.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
        AND (oc.allowed#>'{lifecycle,recorder}') @> '{"mode":"ENFORCED","scope":"GATE2_OIDC"}'::jsonb
        AND e.created_at >= (oc.allowed#>>'{lifecycle,recorder,from}')::timestamptz) THEN
      RETURN private.lf_record_loader_failure_v1(p_execution_id,'context_admission',v_actor,v_base_context);
    END IF;
    IF v_base_context->>'status' IS DISTINCT FROM 'READY' THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code',coalesce(
          v_base_context->>'blocking_code',
          'BLOCK_PROFILE_NATIVE_BRIDGE_BASE_CONTEXT_NOT_READY'
        ),
        'base_context',v_base_context
      );
    END IF;

    BEGIN
      v_context:=public.lf_profile_execution_channel_context_v1(
      p_execution_id,
      v_base_context,
      v_handoff
    );
    EXCEPTION
      WHEN query_canceled OR lock_not_available THEN
        v_context:=jsonb_build_object('status','BLOCKED','blocking_code','STEP_LOADER_TIMEOUT');
      WHEN serialization_failure OR deadlock_detected THEN RAISE;
      WHEN OTHERS THEN
        v_context:=jsonb_build_object('status','BLOCKED','blocking_code','STEP_LOADER_EXCEPTION','sqlstate',SQLSTATE);
    END;
    IF coalesce(v_context->>'status','BLOCKED') IN ('BLOCKED','FAILED','ERROR','TIMEOUT')
       AND e.manifest->'gate2_auto_materialized'='true'::jsonb
       AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
       AND EXISTS (SELECT 1 FROM public.lf_operation_contracts oc
        WHERE oc.operation_code=e.operation_code AND oc.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
        AND (oc.allowed#>'{lifecycle,recorder}') @> '{"mode":"ENFORCED","scope":"GATE2_OIDC"}'::jsonb
        AND e.created_at >= (oc.allowed#>>'{lifecycle,recorder,from}')::timestamptz) THEN
      RETURN private.lf_record_loader_failure_v1(p_execution_id,'context_admission',v_actor,v_context);
    END IF;
    IF v_context->>'status' IS DISTINCT FROM 'READY' THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code',coalesce(
          v_context->>'blocking_code',
          'BLOCK_PROFILE_NATIVE_BRIDGE_CHANNEL_CONTEXT_NOT_READY'
        ),
        'channel_context',v_context
      );
    END IF;

    v_step:=public.lf_record_profile_execution_step_v1(
      p_execution_id,
      'context_admission',
      v_context->>'context_receipt_ref',
      v_context,
      v_actor
    );
    IF v_step->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' THEN
      RETURN v_step||jsonb_build_object('status','BLOCKED','blocking_code',
        coalesce(v_step->>'code','STEP_RECORDER_NOT_CLEAN'),'router_reentry_required',false);
    END IF;
  END IF;

  SELECT evidence_payload INTO v_baseline
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='research_baseline_freeze'
    AND status='STEP_PASS_WITH_EVIDENCE';

  IF v_baseline IS NULL THEN
    v_baseline:=public.lf_profile_execution_research_baseline_v1(
      p_execution_id,
      NULL,
      v_actor
    );
    IF coalesce(v_baseline->>'outcome','') NOT IN (
         'STEP_RECORDED',
         'STEP_ALREADY_RECORDED'
       )
       AND NOT EXISTS(
         SELECT 1
         FROM public.lf_operation_execution_steps
         WHERE execution_id=p_execution_id
           AND step_id='research_baseline_freeze'
           AND status='STEP_PASS_WITH_EVIDENCE'
       ) THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_BASELINE_NOT_READY',
        'baseline_result',v_baseline
      );
    END IF;

    SELECT evidence_payload INTO v_baseline
    FROM public.lf_operation_execution_steps
    WHERE execution_id=p_execution_id
      AND step_id='research_baseline_freeze'
      AND status='STEP_PASS_WITH_EVIDENCE';
  END IF;

  SELECT count(*) INTO v_clean
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND status='STEP_PASS_WITH_EVIDENCE';

  IF v_clean<>7 THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_PRE_MODEL_STEP_COUNT',
      'clean_step_count',v_clean,
      'expected_clean_step_count',7
    );
  END IF;

  v_policy_selection:=public.lf_profile_policy_selection_prepare_v1(p_execution_id);

  IF v_policy_selection->>'status'<>'READY' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code',coalesce(v_policy_selection->>'blocking_code','BLOCK_PROFILE_POLICY_SELECTION_PREPARE_FAILED'),
      'policy_selection',v_policy_selection
    );
  END IF;

  RETURN jsonb_build_object(
    'status','NATIVE_MODEL_INPUT_READY',
    'execution_id',p_execution_id,
    'operation_code','EJECUCION_PERFIL_LF',
    'profile_code',e.target_code,
    'profile_slug',v_slug,
    'profile_source_ref',v_source_ref,
    'profile_source_digest',p_source_digest,
    'literal_request',v_handoff->>'literal_request',
    'input_governance',v_input->'input_governance',
    'late_skill_findings',v_late->'findings',
    'late_skill_execution_receipts',v_late->'receipts',
    'ig_open_work',public.lf_profile_ig_open_work_v1(p_execution_id),
    'ig_open_work_count',jsonb_array_length(public.lf_profile_ig_open_work_v1(p_execution_id)),
    'ig_open_work_response_contract',jsonb_build_object(
      'required',jsonb_array_length(public.lf_profile_ig_open_work_v1(p_execution_id))>0,
      'output_field',public.lf_profile_ig_open_work_output_field_v2(e.target_code,NULL::jsonb),
      'coverage','EXACT_ONE_RESPONSE_PER_FAMILY',
      'allowed_statuses',jsonb_build_array(
        'RESUELTA','NO_CORRESPONDE','DEPENDENCIA','DECISIÓN_REQUERIDA'
      ),
      'resolved_requires_evidence',true,
      'dependency_or_decision_requires_next_action',true
    ),
    'context_receipt_ref',v_context->>'context_receipt_ref',
    'context_receipt_digest',v_context->>'context_receipt_digest',
    'context_capsule',v_context->'context_capsule',
    'research_baseline',v_baseline,
    'policy_resolution_mode','DETERMINISTIC_SHORTLIST_THEN_SEMANTIC',
    'policy_selection_request',v_policy_selection,
    'repair_execution_authority',
      e.manifest->'repair_execution_authority',
    'execution_write_mode',
      case
        when coalesce((e.manifest->>'governed_repair_write')::boolean,false)
          then 'GOVERNED_REPAIR_WRITE'
        else 'READ_ONLY'
      end,
    'clean_step_count',v_clean,
    'next_step','execute_profile',
    'next_action',CASE WHEN EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(v_late->'findings','[]'::jsonb)) x WHERE x->>'finding_code'='SKILL_NATIVE_SPEC_REQUIRED') THEN 'PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT' WHEN e.manifest->>'executor_mode'='CLAUDE_NATIVE' THEN 'EXECUTE_PROFILE_IN_CURRENT_CLAUDE_NATIVE_CONTEXT' ELSE 'EXECUTE_PROFILE_IN_CURRENT_GPT_NATIVE_CONTEXT' END,
    'semantic_judge_after_output','INDEPENDENT_CONTEXT_REQUIRED',
    'router_reentry_required',false
  );
END
$function$
;
COMMIT;
