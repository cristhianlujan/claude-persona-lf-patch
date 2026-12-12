-- D03 residual: distinguish lifecycle stage from current step's registered effect class.
-- Advisory only; preserve existing checks, exact cursor, ACL and writer authority.
BEGIN;
DO $guard$
DECLARE train text; n integer;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,train FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_harness_current_step_authority_guidance_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(train)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_CURRENT_STEP_AUTHORITY_TRAIN_REQUIRED'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_execution_step_transition_check_v1(text,text,text,jsonb)'::regprocedure) IS DISTINCT FROM '2d1863ec3a11623da1151a66cbe72802'
 THEN RAISE EXCEPTION 'HARNESS_CURRENT_STEP_AUTHORITY_SOURCE_DRIFT'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION public.lf_execution_step_transition_check_v1(p_execution_id text, p_step_id text, p_event text, p_facts jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; st public.lf_operation_steps%ROWTYPE;
 cur jsonb; next0 text; pins jsonb; requested_sha text; next_sha text;
 reason0 text; core jsonb; base0 jsonb; earlier_pending boolean;
 stage0 private.lf_lifecycle_stages_v1%ROWTYPE; ctx0 jsonb; route0 jsonb; guide0 jsonb;
 scope0 private.lf_execution_pins_v1; action0 text;
 class0 text; class_rev0 text; class_version0 integer; class_state0 text;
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
 -- Timing is derived from the enforced cursor and the registered lifecycle
 -- stage. Never turn an informational transition into an authorization grant.
 IF reason0 IS NOT NULL THEN
  action0:='CONTINUE_OR_CORRECT_REQUIRED_STEP';
 ELSIF p_event='ADMIT' THEN
  action0:=CASE WHEN base0->>'decision'='BLOCK' THEN 'RESOLVE_CURRENT_TRANSITION_BLOCK' ELSE 'CONTINUE_ADMISSION' END;
 ELSE
  SELECT * INTO stage0 FROM private.lf_lifecycle_stages_v1
   WHERE stage=private.lf_step_stage_v1(e.operation_code,p_step_id);
  IF stage0.stage IS NULL THEN action0:='RESOLVE_STAGE_CONTRACT';
  ELSIF NOT stage0.effect_stage THEN
   -- Lifecycle effect_stage is not the step's writer authorization class.
   -- Only the registered scope's exact revision can qualify a class. Never
   -- reinterpret historical classification or ask for future grants.
   SELECT c.effect_class,c.classified_for_revision_sha256,c.classification_version INTO class0,class_rev0,class_version0
   FROM private.lf_harness_shadow_scope_v1 sc
   JOIN private.lf_harness_step_class_v1 c ON c.operation_code=sc.operation_code AND c.classification_version=sc.classification_version
   WHERE sc.operation_code=e.operation_code AND sc.enabled AND c.step_id=p_step_id;
   IF FOUND THEN
    class_state0:=CASE WHEN class_rev0=(private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256
     AND class_rev0=public.lf_operation_revision_sha256_v1(e.operation_code)
     AND requested_sha=private.lf_step_contract_set_v1(e.operation_code)->>p_step_id
     THEN 'CURRENT' ELSE 'REVISION_UNATTESTED' END;
   ELSE class_state0:='UNREGISTERED'; END IF;
   action0:=CASE WHEN base0->>'decision'='BLOCK' THEN 'RESOLVE_CURRENT_TRANSITION_BLOCK'
    WHEN class_state0='CURRENT' AND class0 IN ('AUTHORIZATION','EFFECT') THEN 'RESOLVE_CURRENT_STEP_AUTHORITY_CONTRACT'
    WHEN class_state0='REVISION_UNATTESTED' AND class0 IN ('AUTHORIZATION','EFFECT') THEN 'REVALIDATE_CURRENT_STEP_EFFECT_CLASSIFICATION'
    ELSE 'CONTINUE_WITHOUT_FUTURE_EFFECT_AUTHORIZATION' END;
  ELSIF base0->>'decision'='BLOCK' THEN action0:='COMPLETE_EFFECT_PRECONDITIONS';
  ELSE
   scope0:=private.lf_execution_pin_current_v1(p_execution_id,'EFFECT_SCOPE');
   IF scope0.seq IS NULL OR scope0.pin_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(private.lf_effect_scope_v1(e))
    THEN action0:='REVALIDATE_EFFECT_SCOPE';
   ELSE
    ctx0:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
    IF ctx0->>'state' IS DISTINCT FROM 'PRESENT' OR ctx0#>>'{event,state}' IS DISTINCT FROM 'PRESENT'
      OR ctx0#>>'{harness,lifecycle_contract_state}' IS DISTINCT FROM 'DECLARED'
      OR ctx0#>>'{harness,step_contract_pin_match}' IS DISTINCT FROM 'true'
      THEN action0:='RESOLVE_EFFECT_EVENT_CONTRACT';
    ELSE
     -- Existing Router validation is route eligibility, not a writer grant.
     route0:=public.lf_router_downstream_authority_validate_v1(p_execution_id);
     IF route0->'applicable'='true'::jsonb AND route0->'valid' IS DISTINCT FROM 'true'::jsonb
      THEN action0:='REQUEST_OR_REVALIDATE_ROUTE_AUTHORITY';
     ELSE action0:='RESOLVE_AND_VERIFY_COMPETENT_EFFECT_WRITER'; END IF;
    END IF;
   END IF;
  END IF;
 END IF;
 guide0:=jsonb_build_object('schema_version','LF_HARNESS_PROGRESSIVE_AUTHORITY_GUIDANCE_V1',
  'next_action',action0,'required_next_step',next0,'step_id',p_step_id,
  'effect_stage',stage0.effect_stage,'event_contract_ref',ctx0#>>'{event,contract_ref}',
  'step_classification_state',class_state0,'step_effect_class',CASE WHEN class_state0='CURRENT' THEN class0 END,
  'historical_effect_class',CASE WHEN class_state0='REVISION_UNATTESTED' THEN class0 END,
  'classification_revision_sha256',class_rev0,'classification_version',class_version0,
  'current_step_writer_permission_verified',false,
  'event_contract_sha256',ctx0#>>'{event,contract_sha256}','effect_scope_sha256',scope0.pin_sha256,
  'route_validation_code',route0->>'code','route_valid',route0->'valid','route_applicable',route0->'applicable',
  'effect_authority',false,'authority_granted',false,'new_block',false);
 core:=core||jsonb_build_object('authorization_guidance',guide0);
 RETURN core||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(core));
END $function$;

DO $verify$
BEGIN
 IF has_function_privilege('anon','public.lf_execution_step_transition_check_v1(text,text,text,jsonb)','EXECUTE')
 OR has_function_privilege('authenticated','public.lf_execution_step_transition_check_v1(text,text,text,jsonb)','EXECUTE')
 OR NOT has_function_privilege('service_role','public.lf_execution_step_transition_check_v1(text,text,text,jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'HARNESS_CURRENT_STEP_AUTHORITY_ACL_DRIFT'; END IF;
END $verify$;
COMMIT;
