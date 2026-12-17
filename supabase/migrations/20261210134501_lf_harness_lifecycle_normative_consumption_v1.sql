-- Macrolote 3a: real operation/stage/event context and direct normative consumption at Harness transitions.
-- The context is read only through the published stage reader (LF_OPERATION_STAGE_CONTEXT_V1); the operation
-- contract that declares `lifecycle` is the only source of domain and event contracts. The Núcleo stays the only
-- normative calculator: when the direct consumer exists it is called with an occurrence bound by the Harness,
-- otherwise the transition reports NORMATIVE_CONSUMER_UNAVAILABLE. Effect stages fail closed unless the
-- consumer calculates CALCULATED_COMPLIANT. Every decision leaves an append-only receipt.
-- No rule registry, no projection, no new permission: service_role (Edge) only.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_lifecycle_normative_consumption_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_NORMATIVE_CONSUMPTION_TRAIN_AUTHORITY_REQUIRED'; END IF;
END $authority$;

DO $preflight$
BEGIN
 IF to_regprocedure('public.lf_execution_step_transition_check_v1(text,text,text,jsonb)') IS NULL
  OR to_regclass('private.lf_harness_dispatch_v1') IS NULL OR to_regclass('private.lf_lifecycle_stages_v1') IS NULL
 THEN RAISE EXCEPTION 'HARNESS_NORMATIVE_CONSUMPTION_PREFLIGHT_DEPENDENCY_MISSING'; END IF;
END $preflight$;

-- 1. Harness lifecycle events -> registered event types (data, not code). Existing generic types only.
CREATE TABLE private.lf_harness_event_map_v1(
 harness_event text PRIMARY KEY CHECK (harness_event IN ('ADMIT','ENTER','PRODUCE','RESUME','RETRY','COMPLETE')),
 event_code text NOT NULL CHECK (event_code ~ '^[A-Z][A-Z0-9_]{2,80}$'));
INSERT INTO private.lf_harness_event_map_v1 VALUES
 ('ADMIT','EXECUTION_REGISTERED'),('ENTER','STEP_EVIDENCE'),('PRODUCE','STEP_EVIDENCE'),
 ('RESUME','STEP_EVIDENCE'),('RETRY','STEP_EVIDENCE'),('COMPLETE','STEP_EVIDENCE');

-- 2. Append-only transition receipts.
CREATE TABLE private.lf_execution_transition_receipts_v1(
 seq bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 execution_id text NOT NULL REFERENCES public.lf_operation_execution(execution_id),
 step_id text NOT NULL, stage text, event text NOT NULL,
 decision text NOT NULL, codes jsonb NOT NULL,
 stage_context_state text, stage_context_sha256 text NOT NULL,
 structural_receipt_sha256 text,
 normative_status text NOT NULL, normative_reason text, normative_calculation_digest text,
 occurrence jsonb, receipt_sha256 text NOT NULL CHECK (receipt_sha256 ~ '^[0-9a-f]{64}$'),
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp());
CREATE INDEX lf_execution_transition_receipts_v1_exec ON private.lf_execution_transition_receipts_v1(execution_id,seq DESC);
CREATE FUNCTION private.lf_execution_transition_receipts_append_only_v1() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
BEGIN RAISE EXCEPTION 'LF_EXECUTION_TRANSITION_RECEIPT_APPEND_ONLY'; END $fn$;
CREATE TRIGGER trg_lf_execution_transition_receipts_append_only_v1 BEFORE UPDATE OR DELETE ON private.lf_execution_transition_receipts_v1
 FOR EACH ROW EXECUTE FUNCTION private.lf_execution_transition_receipts_append_only_v1();

-- 3. Real context of (execution, step, event) through the published reader.
CREATE FUNCTION public.lf_execution_stage_context_v1(p_execution_id text,p_step_id text,p_event text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; contracts text[]; ev text; ctx jsonb; codes jsonb:='[]'::jsonb;
 pinned text; lc_state text;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR nullif(btrim(p_step_id),'') IS NULL THEN
  RETURN jsonb_build_object('schema_version','LF_OPERATION_STAGE_CONTEXT_V1','state','BLOCKED',
   'code',CASE WHEN NOT FOUND THEN 'EXECUTION_NOT_FOUND' ELSE 'STEP_ID_REQUIRED' END); END IF;
 IF p_event IS NOT NULL THEN
  SELECT event_code INTO ev FROM private.lf_harness_event_map_v1 WHERE harness_event=p_event;
  IF ev IS NULL THEN codes:=codes||'"LIFECYCLE_EVENT_UNMAPPED"'; END IF;
 END IF;
 SELECT coalesce(array_agg(c.contract_code ORDER BY c.contract_code),'{}') INTO contracts
 FROM public.lf_operation_contracts c
 WHERE c.operation_code=e.operation_code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
  AND jsonb_typeof(c.allowed->'lifecycle')='object' AND c.contract_sha ~ '^[0-9a-f]{64}$';
 lc_state := CASE cardinality(contracts) WHEN 0 THEN 'UNDECLARED' WHEN 1 THEN 'DECLARED' ELSE 'AMBIGUOUS' END;
 IF lc_state<>'DECLARED' THEN codes:=codes||to_jsonb('OPERATION_LIFECYCLE_CONTRACT_'||lc_state); END IF;
 ctx := private.lf_operation_stage_contract_readback_v1(jsonb_strip_nulls(jsonb_build_object(
  'schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT','operation_code',e.operation_code,
  'execution_id',p_execution_id,'step_id',p_step_id,
  'operation_contract_code',CASE WHEN lc_state='DECLARED' THEN contracts[1] END,'event_code',ev)));
 -- Same execution: the step contract read now must be the one pinned at admission.
 pinned := (private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).pin_payload->'steps'->>p_step_id;
 IF pinned IS NOT NULL AND ctx#>>'{stage,contract_sha256}' IS DISTINCT FROM pinned THEN
  codes:=codes||'"STEP_CONTRACT_DRIFT_FROM_PIN"'; END IF;
 RETURN ctx||jsonb_build_object('harness',jsonb_build_object('lifecycle_contract_state',lc_state,
  'lifecycle_contract_code',CASE WHEN lc_state='DECLARED' THEN contracts[1] END,
  'harness_event',p_event,'event_code',ev,'pinned_step_contract_sha256',pinned,
  'step_contract_pin_match',CASE WHEN pinned IS NULL THEN NULL ELSE ctx#>>'{stage,contract_sha256}'=pinned END,
  'codes',codes));
END $fn$;

-- 4. Transition decision: structural check + direct normative consumption + receipt.
CREATE FUNCTION public.lf_execution_transition_decide_v1(p_execution_id text,p_step_id text,p_event text,
 p_occurrence jsonb DEFAULT '{}'::jsonb,p_facts jsonb DEFAULT '{}'::jsonb,p_evidence_refs jsonb DEFAULT '{}'::jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; st private.lf_lifecycle_stages_v1%ROWTYPE; structural jsonb; ctx jsonb;
 mapped jsonb; pkg jsonb; occ jsonb; obs jsonb:='[]'::jsonb; item jsonb; g jsonb; f text; gfacts jsonb; grefs jsonb;
 resolved jsonb; caller_facts jsonb; merged jsonb; consumer jsonb; nstatus text; nreason text; codes jsonb; decision text;
 core jsonb; rsha text; at timestamptz:=transaction_timestamp(); node_declared boolean;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1','decision','BLOCK','codes',jsonb_build_array('EXECUTION_NOT_FOUND')); END IF;
 IF jsonb_typeof(coalesce(p_occurrence,'{}'::jsonb))<>'object' OR jsonb_typeof(coalesce(p_evidence_refs,'{}'::jsonb))<>'object'
  OR octet_length(coalesce(p_occurrence,'{}'::jsonb)::text)>4096 OR octet_length(coalesce(p_evidence_refs,'{}'::jsonb)::text)>16000 THEN
  RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1','decision','BLOCK','codes',jsonb_build_array('LIFECYCLE_DECISION_INPUT_INVALID')); END IF;
 structural := public.lf_execution_step_transition_check_v1(p_execution_id,p_step_id,p_event,coalesce(p_facts,'{}'::jsonb));
 SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=private.lf_step_stage_v1(e.operation_code,p_step_id);
 ctx := public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 codes := coalesce(structural->'codes','[]'::jsonb);
 -- The Harness binds the occurrence; the caller only supplies its authenticated request identity.
 occ := jsonb_build_object('execution_id',p_execution_id,
  'event_id',coalesce(nullif(btrim(p_occurrence->>'event_id'),''),'lf-harness://transition/'||gen_random_uuid()::text),
  'authority_receipt_ref',nullif(btrim(p_occurrence->>'authority_receipt_ref'),''),
  'request_sha256',p_occurrence->>'request_sha256',
  'effect_scope',coalesce(nullif(btrim(p_occurrence->>'effect_scope'),''),CASE WHEN st.effect_stage THEN 'EFFECT' ELSE 'NO_EFFECT' END),
  'operation_revision_sha256',ctx->>'operation_revision_sha256','event_contract_ref',ctx#>>'{event,contract_ref}');
 node_declared := st.stage IS NOT NULL AND EXISTS (SELECT 1 FROM plataforma.nucleo_nodos WHERE codigo=st.nucleo_nodo);
 IF to_regprocedure('private.lf_normative_consume_current_v1(jsonb,jsonb,jsonb)') IS NULL THEN
  nstatus:='NOT_EVALUATED'; nreason:='NORMATIVE_CONSUMER_UNAVAILABLE';
 ELSIF ctx->>'state' IS DISTINCT FROM 'PRESENT' OR ctx->>'domain' IS NULL OR ctx#>>'{event,state}' IS DISTINCT FROM 'PRESENT' THEN
  nstatus:='NOT_EVALUATED'; nreason:=coalesce(ctx->'harness'->'codes'->>0,ctx->>'code','STAGE_CONTEXT_UNATTESTED');
 ELSIF occ->>'authority_receipt_ref' IS NULL OR coalesce(occ->>'request_sha256','') !~ '^[0-9a-f]{64}$' THEN
  nstatus:='NOT_EVALUATED'; nreason:='NORMATIVE_OCCURRENCE_AUTHORITY_MISSING';
 ELSE
  -- Observations for every due group: Harness facts carry Harness evidence refs; caller facts need their own refs.
  IF node_declared THEN
   mapped := plataforma.nucleo_contexto_consumo_v1(ctx,occ->>'effect_scope');
   IF mapped->>'status'='CONTEXT_MAPPED' THEN
    pkg := plataforma.nucleo_consumo_paquete_v1(st.nucleo_nodo,at,mapped->'context');
    resolved := jsonb_strip_nulls(coalesce(public.lf_execution_facts_v1(p_execution_id,st.stage)->'resolved','{}'::jsonb));
    caller_facts := coalesce(CASE WHEN jsonb_typeof(p_facts)='object' THEN p_facts END,'{}'::jsonb)
      - ARRAY(SELECT jsonb_object_keys(resolved));
    merged := caller_facts||resolved;
    FOR item IN SELECT value FROM jsonb_array_elements(coalesce(pkg#>'{manifest,rules}','[]'::jsonb)) LOOP
     FOR g IN SELECT value FROM jsonb_array_elements(coalesce(item#>'{disposition,groups}','[]'::jsonb)) WHERE value->>'disposition'='APPLICABLE_DUE' LOOP
      gfacts:='{}'::jsonb; grefs:='{}'::jsonb;
      FOR f IN SELECT jsonb_array_elements_text(coalesce(g->'required_facts','[]'::jsonb)) LOOP
       IF resolved ? f THEN
        gfacts:=gfacts||jsonb_build_object(f,resolved->f);
        grefs:=grefs||jsonb_build_object(f,'lf-harness://facts/'||p_execution_id||'/'||st.stage||'/'||f);
       ELSIF caller_facts ? f AND nullif(btrim(p_evidence_refs->>f),'') IS NOT NULL THEN
        gfacts:=gfacts||jsonb_build_object(f,merged->f); grefs:=grefs||jsonb_build_object(f,p_evidence_refs->>f);
       END IF;
      END LOOP;
      obs:=obs||jsonb_build_array(jsonb_build_object('rule_code',item->>'rule_code','revision',item->'revision',
       'digest',item->>'digest','condition_path',g->'condition_path','occurrence',occ,'facts',gfacts,'evidence_refs',grefs));
     END LOOP;
    END LOOP;
   END IF;
  END IF;
  consumer := private.lf_normative_consume_current_v1(
   jsonb_strip_nulls(jsonb_build_object('schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT',
    'operation_code',e.operation_code,'execution_id',p_execution_id,'step_id',p_step_id,
    'operation_contract_code',ctx#>>'{harness,lifecycle_contract_code}','event_code',ctx#>>'{harness,event_code}')),occ,obs);
  nstatus := coalesce(consumer->>'status','UNDETERMINED'); nreason := consumer->>'reason';
 END IF;
 IF nstatus='VIOLATION' THEN codes:=codes||'"LIFECYCLE_NORMATIVE_VIOLATION_DIRECT"'; END IF;
 IF st.effect_stage AND nstatus IS DISTINCT FROM 'CALCULATED_COMPLIANT' THEN
  codes:=codes||to_jsonb('LIFECYCLE_NORMATIVE_NOT_COMPLIANT_AT_EFFECT:'||coalesce(nreason,nstatus)); END IF;
 decision := CASE WHEN jsonb_array_length(codes)>0 OR structural->>'decision'='BLOCK' THEN 'BLOCK'
  WHEN nstatus='CALCULATED_COMPLIANT' THEN 'ALLOW' ELSE coalesce(structural->>'decision','BLOCK') END;
 core := jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1','execution_id',p_execution_id,
  'operation_code',e.operation_code,'step_id',p_step_id,'stage',st.stage,'event',p_event,'decision',decision,'codes',codes,
  'structural',jsonb_build_object('decision',structural->>'decision','receipt_sha256',structural->>'receipt_sha256'),
  'stage_context',jsonb_build_object('state',ctx->>'state','code',ctx->>'code','domain',ctx->>'domain',
    'operation_revision_sha256',ctx->>'operation_revision_sha256','event',ctx->'event','harness',ctx->'harness',
    'sha256',private.lf_sha256_jsonb_v1(ctx)),
  'normative_direct',jsonb_build_object('status',nstatus,'reason',nreason,'observations',jsonb_array_length(obs),
    'calculation_digest',consumer#>>'{calculation,calculation_digest}','package_digest',consumer#>>'{calculation,package_digest}'),
  'occurrence',occ,'effect_authority',false);
 rsha := private.lf_sha256_jsonb_v1(core);
 INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,stage,event,decision,codes,stage_context_state,
  stage_context_sha256,structural_receipt_sha256,normative_status,normative_reason,normative_calculation_digest,occurrence,receipt_sha256)
 VALUES (p_execution_id,p_step_id,st.stage,coalesce(p_event,''),decision,codes,ctx->>'state',private.lf_sha256_jsonb_v1(ctx),
  structural->>'receipt_sha256',nstatus,nreason,consumer#>>'{calculation,calculation_digest}',occ,rsha);
 RETURN core||jsonb_build_object('receipt_sha256',rsha);
END $fn$;

-- 5. Claim returns what the owner needs to resume the same execution: cursor context and the recovery plan.
CREATE OR REPLACE FUNCTION public.lf_harness_dispatch_claim_v1(p_lane text,p_owner text) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE d private.lf_harness_dispatch_v1; plan jsonb;
BEGIN
 IF p_owner IS NULL OR p_owner !~ '^[A-Za-z0-9:._#-]{3,160}$' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','DISPATCH_OWNER_INVALID'); END IF;
 SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE status='QUEUED' AND (p_lane IS NULL OR lane=p_lane)
 ORDER BY dispatch_id LIMIT 1 FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN jsonb_build_object('outcome','EMPTY'); END IF;
 UPDATE private.lf_harness_dispatch_v1 SET status='CLAIMED',claimed_by=p_owner,claimed_at=clock_timestamp() WHERE dispatch_id=d.dispatch_id;
 IF to_regprocedure('public.lf_harness_recovery_plan_v1(text)') IS NOT NULL THEN
  BEGIN plan := public.lf_harness_recovery_plan_v1(d.execution_id); EXCEPTION WHEN OTHERS THEN plan := jsonb_build_object('status','UNAVAILABLE'); END;
 END IF;
 RETURN jsonb_build_object('outcome','CLAIMED','dispatch_id',d.dispatch_id,'execution_id',d.execution_id,'operation_code',d.operation_code,
  'cursor_step',d.cursor_step,'lane',d.lane,'continuation',public.lf_execution_continuation_decide_v1(d.execution_id),
  'stage_context',CASE WHEN d.cursor_step IS NOT NULL THEN public.lf_execution_stage_context_v1(d.execution_id,d.cursor_step,'RESUME') END,
  'recovery_plan',plan,
  'resume',jsonb_build_object('execution_id',d.execution_id,'step_id',d.cursor_step,'event','RESUME','same_execution',true,
   'decide_with','lf_execution_transition_decide_v1','approvals_transferred',false));
END $fn$;

REVOKE ALL ON private.lf_harness_event_map_v1, private.lf_execution_transition_receipts_v1 FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.lf_execution_transition_receipts_append_only_v1() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.lf_execution_stage_context_v1(text,text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_execution_stage_context_v1(text,text,text) TO service_role;
REVOKE ALL ON FUNCTION public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb) TO service_role;
REVOKE ALL ON FUNCTION public.lf_harness_dispatch_claim_v1(text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_harness_dispatch_claim_v1(text,text) TO service_role;
COMMIT;
