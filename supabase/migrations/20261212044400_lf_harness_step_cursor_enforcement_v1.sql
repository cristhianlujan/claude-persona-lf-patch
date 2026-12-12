-- D06/D08: enforce the existing mandatory cursor at the existing step transition boundary.
-- No new grants, policies, registries, execution records, or effect authority.
BEGIN;
DO $guard$
DECLARE train text; n integer;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,train FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code='20261212044400_lf_harness_step_cursor_enforcement_v1'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(train)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_CURSOR_TRAIN_AUTHORITY_REQUIRED'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_execution_step_transition_check_v1(text,text,text,jsonb)'::regprocedure) IS DISTINCT FROM 'f97e747a1b7d4ed3aeb5240310e7fcf5'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.lf_execution_cursor_v1(text)'::regprocedure) IS DISTINCT FROM '345f56bbc4f766756975e93bea00925d'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_execution_transition_check_v1(text,text,text,jsonb)'::regprocedure) IS DISTINCT FROM '2934baa11490b8cfff853899a2397da2'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.lf_step_stage_v1(text,text)'::regprocedure) IS DISTINCT FROM '410aee72194b84b3497a1118d0856884'
 THEN RAISE EXCEPTION 'HARNESS_CURSOR_SOURCE_DRIFT'; END IF;
END $guard$;

CREATE OR REPLACE FUNCTION public.lf_execution_step_transition_check_v1(
 p_execution_id text,p_step_id text,p_event text,p_facts jsonb DEFAULT '{}'::jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; st public.lf_operation_steps%ROWTYPE;
 cur jsonb; next0 text; pins jsonb; requested_sha text; next_sha text;
 reason0 text; core jsonb; base0 jsonb; earlier_pending boolean;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN
  core:=jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_CHECK_V1','execution_id',p_execution_id,
   'step_id',p_step_id,'event',p_event,'decision','BLOCK','codes',jsonb_build_array('EXECUTION_NOT_FOUND'),'effect_authority',false);
  RETURN core||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(core));
 END IF;
 cur:=private.lf_execution_cursor_v1(p_execution_id); next0:=cur->>'next_step';
 pins:=(private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).pin_payload->'steps';
 next_sha:=pins->>next0; requested_sha:=pins->>p_step_id;
 SELECT * INTO st FROM public.lf_operation_steps WHERE operation_code=e.operation_code AND step_id=p_step_id AND active;
 IF NOT FOUND THEN reason0:='HARNESS_STEP_NOT_REGISTERED';
 ELSIF p_event IS NULL OR p_event NOT IN ('ADMIT','ENTER','PRODUCE','RESUME','RETRY','COMPLETE') THEN reason0:='LIFECYCLE_EVENT_INVALID';
 ELSIF p_event='ADMIT' AND p_step_id='init_execution' AND private.lf_step_stage_v1(e.operation_code,p_step_id)='E1' THEN
  -- Preserve the existing initialization admission/receipt replay path only.
  NULL;
 ELSIF p_event='ADMIT' THEN reason0:='HARNESS_ADMISSION_STEP_MISMATCH';
 ELSIF coalesce(requested_sha,'') !~ '^[0-9a-f]{64}$' THEN reason0:='HARNESS_STEP_PIN_UNAVAILABLE';
 ELSIF st.required THEN
  IF next0 IS DISTINCT FROM p_step_id THEN reason0:='HARNESS_REQUIRED_STEP_MISMATCH'; END IF;
 ELSE
  -- Optional work never advances the mandatory cursor. Do not allow optional
  -- work after a still-pending required predecessor (same canonical ordering).
  WITH ordered AS (
   SELECT s.step_id,s.required,row_number() OVER (ORDER BY s.execution_order NULLS LAST,s.step_order) AS pos
   FROM public.lf_operation_steps s WHERE s.operation_code=e.operation_code AND s.active
  )
  SELECT EXISTS(SELECT 1 FROM ordered q,ordered req WHERE req.step_id=p_step_id
    AND q.required AND q.pos<req.pos AND cur->'pending_steps' ? q.step_id) INTO earlier_pending;
  IF earlier_pending THEN reason0:='HARNESS_OPTIONAL_PREDECESSOR_PENDING'; END IF;
 END IF;
 IF reason0 IS NOT NULL THEN
  core:=jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_CHECK_V1','execution_id',p_execution_id,
   'operation_code',e.operation_code,'step_id',p_step_id,'event',p_event,'decision','BLOCK','codes',jsonb_build_array(reason0));
 ELSE
  base0:=public.lf_execution_transition_check_v1(p_execution_id,private.lf_step_stage_v1(e.operation_code,p_step_id),p_event,p_facts);
  core:=(base0-'receipt_sha256')||jsonb_build_object('step_id',p_step_id,'base_receipt_sha256',base0->>'receipt_sha256');
 END IF;
 core:=core||jsonb_build_object('required_next_step',next0,'required_next_step_contract_sha256',next_sha,
  'requested_step_contract_sha256',requested_sha,'effect_authority',false);
 RETURN core||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(core));
END $fn$;

DO $verify$
BEGIN
 IF has_function_privilege('anon','public.lf_execution_step_transition_check_v1(text,text,text,jsonb)','EXECUTE')
 OR has_function_privilege('authenticated','public.lf_execution_step_transition_check_v1(text,text,text,jsonb)','EXECUTE')
 OR NOT has_function_privilege('service_role','public.lf_execution_step_transition_check_v1(text,text,text,jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'HARNESS_CURSOR_ACL_DRIFT'; END IF;
END $verify$;
COMMIT;
