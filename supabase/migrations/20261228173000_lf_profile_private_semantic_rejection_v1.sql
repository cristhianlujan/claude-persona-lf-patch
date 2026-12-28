-- Preserve the existing service_role-only bridge and its PASS path.
-- Exact preimage anchor; a changed predecessor must be reconciled, never overwritten.
DO $patch$
DECLARE src text; anchor text := $anchor$  IF p_semantic_judge_result->>'review_mode'='CURRENT_CONTEXT_REVIEW' THEN$anchor$;
BEGIN
  SELECT pg_get_functiondef('public.lf_profile_native_bridge_record_semantic_v1(text,jsonb,text,text)'::regprocedure) INTO STRICT src;
  IF md5((SELECT prosrc FROM pg_proc WHERE oid='public.lf_profile_native_bridge_record_semantic_v1(text,jsonb,text,text)'::regprocedure)) <> '74ffa7b6b0f3ddf29cffc7bc76990731'
     OR length(src)-length(replace(src,anchor,''))<>length(anchor) THEN
    RAISE EXCEPTION 'Reconcile exact semantic bridge predecessor before applying failure continuity';
  END IF;
  EXECUTE replace(src,anchor,$insert$  -- A verified private non-PASS review is recorded as a failed step by the
  -- existing recorder. Lock the RUN before comparing the immutable 40/50/60
  -- inputs or inspecting prior attempts. No new judge or transition authority.
  IF p_semantic_judge_result->>'status'='FAIL' THEN
    IF e.manifest->>'read_only' IS DISTINCT FROM 'true'
      OR e.manifest->>'no_write' IS DISTINCT FROM 'true'
      OR e.manifest->>'governed_repair_write' IS DISTINCT FROM 'false'
      OR p_semantic_judge_result->>'review_mode' IS DISTINCT FROM 'CURRENT_CONTEXT_REVIEW'
      OR coalesce(p_semantic_judge_result->>'verdict','') !~ '^(FAIL|BLOCKED)_[A-Z0-9_]{1,100}$'
      OR coalesce(p_semantic_judge_result->>'candidate_sha256','') !~ '^[0-9a-f]{64}$'
      OR coalesce(p_semantic_judge_result->>'scope_packet_sha256','') !~ '^[0-9a-f]{64}$'
      OR jsonb_typeof(p_semantic_judge_result->'failed_checks') IS DISTINCT FROM 'array'
      OR jsonb_array_length(p_semantic_judge_result->'failed_checks')=0
      OR p_evidence_ref !~ '^github-private://[^/]+/[^@]+@[0-9a-f]{40}/native-evidence/[^/]+/profile-semantic-judge\.json#sha256=[0-9a-f]{64}$'
      OR strpos(p_evidence_ref,'/native-evidence/'||p_execution_id||'/profile-semantic-judge.json#sha256=')=0
    THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','PRIVATE_NATIVE_SEMANTIC_FAILURE_INVALID','step_recorded',false); END IF;
    SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
    IF e.status IS DISTINCT FROM 'IN_PROGRESS' THEN
      RETURN jsonb_build_object('status','BLOCKED','blocking_code','PROFILE_NATIVE_SEMANTIC_EXECUTION_NOT_ACTIVE','step_recorded',false);
    END IF;
    IF NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id AND step_id='input_validate'
        AND status='STEP_PASS_WITH_EVIDENCE' AND evidence_payload->>'scope_authority_packet_sha256'='sha256:'||(p_semantic_judge_result->>'scope_packet_sha256'))
      OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id AND step_id='execute_profile'
        AND status='STEP_PASS_WITH_EVIDENCE' AND evidence_payload->>'raw_output_sha256'=p_semantic_judge_result->>'candidate_sha256')
      OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id AND step_id='output_validate'
        AND status='STEP_PASS_WITH_EVIDENCE' AND evidence_payload#>>'{deterministic_validation,status}'='PASS'
        AND evidence_payload->>'raw_output_sha256'=p_semantic_judge_result->>'candidate_sha256'
        AND evidence_payload#>>'{deterministic_validation,candidate_digest}'='sha256:'||(p_semantic_judge_result->>'candidate_sha256'))
      OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id AND status='STEP_PASS_WITH_EVIDENCE')<>9
    THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','LF_STEP70_CLEAN_CONTEXT_SOURCE_SHA_DRIFT','step_recorded',false); END IF;
    IF EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id AND step_id='semantic_judge') THEN
      -- Replays cannot consume a repair budget or replace an existing result.
      RETURN jsonb_build_object('status','BLOCKED','blocking_code','PROFILE_NATIVE_SEMANTIC_FAILURE_ALREADY_RECORDED','step_recorded',false);
    END IF;
    v_step:=public.lf_record_profile_execution_step_v1(p_execution_id,'semantic_judge',p_evidence_ref,
      jsonb_build_object('semantic_judge_result',p_semantic_judge_result,
        'semantic_review_receipt_ref',p_evidence_ref,'unsupported_claims','[]'::jsonb,
        'judge_mode','SAME_CONTEXT_NON_INDEPENDENT','effect_authority',false),
      p_execution_id);
    IF v_step->>'status'='STEP_PASS_WITH_EVIDENCE' THEN
      RAISE EXCEPTION 'A rejected semantic review must never become a clean step';
    END IF;
    IF v_step->>'status' IS DISTINCT FROM 'BLOCKED_STEP_NOT_CLEAN'
      OR v_step#>>'{d07_step_recovery,order,execution_id}' IS DISTINCT FROM p_execution_id
      OR v_step#>>'{d07_step_recovery,order,step_id}' IS DISTINCT FROM 'semantic_judge'
      OR coalesce(v_step#>>'{d07_step_recovery,order,source_d06_receipt_sha256}','') !~ '^[0-9a-f]{64}$'
    THEN RAISE EXCEPTION 'Recover canonical D06/D07 on the same rejected semantic step'; END IF;
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','PROFILE_NATIVE_SEMANTIC_FAILURE_RECORDED',
      'step_recorded',true,'execution_id',p_execution_id,'next_action','RESUME_SAME_RUN_VIA_D07');
  END IF;

$insert$||anchor);
END
$patch$;
