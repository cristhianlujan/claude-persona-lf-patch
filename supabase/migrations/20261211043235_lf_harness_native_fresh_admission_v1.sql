-- Connect fresh authenticated, read-only native profile reservations to the existing
-- structural admission. This is a transport adapter, not a normative declaration,
-- lifecycle revision change, historical adoption, or effect grant.
BEGIN;
DO $patch$
DECLARE f constant regprocedure:='public.lf_profile_execution_begin_from_handoff_v1(jsonb,text,text,text,text,text,text,jsonb)'::regprocedure;
 body text; anchor text; replacement text;
BEGIN
 body:=pg_get_functiondef(f);
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM '8f38526dd04adbdbc892b772c7b2a248' THEN
  RAISE EXCEPTION 'NATIVE_FRESH_ADMISSION_PRODUCER_PREIMAGE_DRIFT';
 END IF;
 anchor:=$old$  v_step jsonb;$old$;
 replacement:=$new$  v_step jsonb;
  v_harness_pin jsonb;
  v_identity_sha text;$new$;
 IF (length(body)-length(replace(body,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'NATIVE_FRESH_ADMISSION_DECLARATION_DRIFT'; END IF;
 body:=replace(body,anchor,replacement);
 anchor:=$old$  SELECT status INTO v_existing
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='router';$old$;
 replacement:=$new$  -- The trusted native Edge caller supplies its verified OIDC run identity.
  -- Bind only the NEW reservation, before any step beyond canonical init.
  -- Older callers, replay, and governed repair lanes keep their existing path.
  IF v_begin->>'result'='RESERVED_NEW_EXECUTION'
     AND NOT v_repair_write
     AND p_manifest->>'profile_native_execution_identity'='GITHUB_OIDC_RUN_ID_V1' THEN
    IF coalesce(p_manifest->>'caller_run_id','') !~ '^[1-9][0-9]{0,19}$'
       OR p_manifest->>'profile_native_workflow_run_id' IS DISTINCT FROM p_manifest->>'caller_run_id'
       OR p_manifest->>'governed_caller_method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
       OR p_manifest->>'caller_repository' IS DISTINCT FROM p_target_repo
       OR p_manifest->>'caller_workflow_ref' IS DISTINCT FROM p_target_repo||'/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main'
       OR coalesce(p_manifest->>'caller_workflow_sha','') !~ '^[0-9a-f]{40}$'
       OR coalesce(v_mode,'') NOT IN ('GPT_NATIVE','CLAUDE_NATIVE')
       OR coalesce(p_handoff->>'request_sha256','') !~ '^[0-9a-f]{64}$'
       OR p_actor_execution_id IS DISTINCT FROM p_execution_id
       OR v_begin->>'execution_id' IS DISTINCT FROM p_execution_id
       OR v_begin->'init_materialized' IS DISTINCT FROM 'true'::jsonb
       OR NOT EXISTS(SELECT FROM public.lf_operation_execution_steps x
         WHERE x.execution_id=p_execution_id AND x.step_id='init_execution'
          AND x.evidence_payload->>'recorded_by_rpc'='lf_profile_execution_begin_v1'
          AND x.evidence_payload->'execution_id_created'='true'::jsonb
          AND x.evidence_ref='supabase://public/lf_operation_execution/'||p_execution_id)
       OR EXISTS(SELECT FROM public.lf_operation_execution_steps x WHERE x.execution_id=p_execution_id AND x.step_id<>'init_execution')
    THEN RAISE EXCEPTION 'NATIVE_FRESH_ADMISSION_IDENTITY_UNATTESTED'; END IF;
    -- Exact compact JSON frame already used by the trusted Edge producer.
    v_identity_sha:=encode(sha256(convert_to(
      '['||to_json('LF_PROFILE_NATIVE_WORKFLOW_RUN_ID_V1'::text)::text||','||
      to_json(p_target_repo)::text||','||to_json(p_manifest->>'caller_run_id')::text||','||
      to_json(v_profile)::text||','||to_json(p_handoff->>'request_sha256')::text||']','UTF8')),'hex');
    IF p_execution_id IS DISTINCT FROM 'EXEC-PROFILE-GATE2-'||upper(left(v_identity_sha,24))
       OR p_idempotency_key IS DISTINCT FROM 'router-profile-gate2-run-v1:'||v_identity_sha
    THEN RAISE EXCEPTION 'NATIVE_FRESH_ADMISSION_RUN_BINDING_INVALID'; END IF;
    v_harness_pin:=public.lf_execution_admit_v1(p_execution_id,'{}'::jsonb);
    IF v_harness_pin->>'outcome' IS DISTINCT FROM 'ADMITTED'
       OR v_harness_pin->'idempotent' IS DISTINCT FROM 'false'::jsonb
       OR v_harness_pin->'adopted' IS DISTINCT FROM 'false'::jsonb
       OR (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NULL
       OR (private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).seq IS NULL
       OR (private.lf_execution_pin_current_v1(p_execution_id,'EFFECT_SCOPE')).seq IS NULL
       OR (private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL')).seq IS NULL
    THEN RAISE EXCEPTION 'NATIVE_FRESH_STRUCTURAL_ADMISSION_BLOCKED:%',coalesce(v_harness_pin->>'code','PIN_READBACK_MISSING'); END IF;
    v_begin:=v_begin||jsonb_build_object('harness_structural_admission',jsonb_build_object(
      'status','PINNED','operation_revision_sha256',(private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256,
      'normative_authority_verified',false,'effect_authority',false));
  END IF;

  SELECT status INTO v_existing
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='router';$new$;
 IF (length(body)-length(replace(body,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'NATIVE_FRESH_ADMISSION_CALLSITE_DRIFT'; END IF;
 EXECUTE replace(body,anchor,replacement);
END $patch$;
COMMIT;
