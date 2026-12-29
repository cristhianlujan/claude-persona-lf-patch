-- Only replace the reviewed live bridge. The recorder owns D06 and D07.
DO $before$
BEGIN
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
      WHERE oid=to_regprocedure('public.lf_profile_native_bridge_record_semantic_v1(text,jsonb,text,text)'))
     IS DISTINCT FROM 'c6ae04fd3a292c1609c57a80e69e835d11bb091edb26405c8fd95473ebd13c34' THEN
    RAISE EXCEPTION 'Recover the reviewed semantic bridge definition before applying the retry change';
  END IF;
END $before$;

CREATE OR REPLACE FUNCTION public.lf_profile_native_bridge_record_semantic_v1(p_execution_id text, p_semantic_judge_result jsonb, p_evidence_ref text, p_actor_execution_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  e public.lf_operation_execution%rowtype;
  v_actor text;
  v_existing text;
  v_family_judge jsonb;
  v_step jsonb;
  v_clean integer;
  v_verified_native jsonb;
  v_prior public.lf_operation_execution_steps%ROWTYPE;
  v_order jsonb;
  v_claim jsonb;
  v_candidate text:=p_semantic_judge_result->>'candidate_sha256';
  v_returned integer;
  v_replay boolean;
  v_return constant jsonb:=jsonb_build_object(
        'return_to_worker_reasons',jsonb_build_array('PROFILE_NATIVE_SEMANTIC_FAILURE_RECORDED'),
        'step_result','RETURN_TO_ROUTER','mini_judge_result','RETURN_TO_ROUTER','derived_result','RETURN_TO_ROUTER');
BEGIN
  IF nullif(btrim(coalesce(p_execution_id,'')),'') IS NULL
     OR jsonb_typeof(p_semantic_judge_result)<>'object'
     OR nullif(btrim(coalesce(p_evidence_ref,'')),'') IS NULL THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_SEMANTIC_INPUT_INVALID'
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
       OR
       (e.manifest->>'executor_mode'='CLAUDE_NATIVE'
        AND e.manifest->>'executor_provider'='ANTHROPIC_CLAUDE_NATIVE'),
       false
     )
     OR e.manifest ? 'queue_request_id'
     OR nullif(e.manifest->>'runtime_target','') IS NOT NULL THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_SEMANTIC_EXECUTION_INVALID'
    );
  END IF;

  -- Serialize the verdict and its upstream evidence on the same RUN.
  SELECT * INTO v_prior FROM public.lf_operation_execution_steps
   WHERE execution_id=p_execution_id AND step_id='semantic_judge';
  IF v_prior.evidence_payload#>>'{semantic_judge_result,status}'='FAIL' THEN
    v_replay:=v_candidate IS NOT DISTINCT FROM v_prior.evidence_payload#>>'{semantic_judge_result,candidate_sha256}'
      OR EXISTS (SELECT FROM public.lf_operation_execution_steps s,
        LATERAL jsonb_array_elements(s.evidence_payload->'attempt_history') h
        WHERE s.execution_id=p_execution_id AND s.step_id='execute_profile'
          AND h->>'code'='PROFILE_NATIVE_SEMANTIC_FAILURE_RECORDED' AND h->>'candidate_sha256'=v_candidate);
    IF v_replay OR p_evidence_ref=v_prior.evidence_ref OR EXISTS (
      SELECT FROM jsonb_array_elements(v_prior.evidence_payload->'attempt_history') h
      WHERE h->>'evidence_ref'=p_evidence_ref)
    THEN
      -- A full replay can have revalidated the old bytes at 50 and 60.
      -- Restore the existing return without appending or claiming twice.
      IF v_replay AND private.lf_d07_recorded_step_latest_v1(p_execution_id,'semantic_judge')#>>'{order,state}'='DISPATCHED' THEN
        UPDATE public.lf_operation_execution_steps s SET status='RETURN_TO_ROUTER',evidence_payload=s.evidence_payload||v_return
        WHERE s.execution_id=p_execution_id AND s.step_id IN ('execute_profile','output_validate')
          AND s.status='STEP_PASS_WITH_EVIDENCE' AND s.evidence_payload->>'raw_output_sha256'=v_candidate;
      END IF;
      RETURN jsonb_build_object('status','BLOCKED','blocking_code','PROFILE_NATIVE_SEMANTIC_FAILURE_ALREADY_RECORDED',
        'step_recorded',false,'failed_checks',v_prior.evidence_payload#>'{semantic_judge_result,failed_checks}',
        'next_step',private.lf_execution_cursor_v1(p_execution_id)->>'next_step');
    END IF;
    IF p_semantic_judge_result->>'review_mode' IS DISTINCT FROM 'CURRENT_CONTEXT_REVIEW'
      OR NOT EXISTS(SELECT FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id
        AND step_id='output_validate' AND status='STEP_PASS_WITH_EVIDENCE'
        AND evidence_payload->>'raw_output_sha256'=v_candidate
        AND evidence_payload#>>'{deterministic_validation,candidate_digest}'='sha256:'||v_candidate)
    THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','LF_STEP70_CLEAN_CONTEXT_SOURCE_SHA_DRIFT','step_recorded',false); END IF;
  END IF;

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
    IF v_prior.step_id IS NOT NULL AND (v_prior.status<>'BLOCKED_STEP_NOT_CLEAN'
      OR v_prior.evidence_payload#>>'{semantic_judge_result,status}' IS DISTINCT FROM 'FAIL') THEN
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
    -- D07 applies D07_REPAIR_MAX_ATTEMPTS across the RUN. Claim its sealed
    -- offer while 70 is still current. Never move the cursor on a denied claim.
    v_order:=v_step#>'{d07_step_recovery,order}';
    IF v_order->>'state'='OFFERED' THEN
      v_claim:=public.lf_d07_recorded_step_recovery_v1(p_execution_id,'semantic_judge',
        v_order->>'source_d06_receipt_sha256',v_order#>>'{carrier,repository}',v_order#>>'{carrier,workflow_ref}');
    END IF;
    IF v_claim->>'outcome'='CLAIMED' THEN
      UPDATE public.lf_operation_execution_steps s
      SET status='RETURN_TO_ROUTER',evidence_payload=s.evidence_payload||v_return||jsonb_build_object(
        'attempt_history',coalesce(s.evidence_payload->'attempt_history','[]'::jsonb)||jsonb_build_array(
          jsonb_build_object('at',clock_timestamp(),'outcome','RETURN','code','PROFILE_NATIVE_SEMANTIC_FAILURE_RECORDED',
            'candidate_sha256',v_candidate,'evidence_ref',s.evidence_ref,'semantic_review_receipt_ref',p_evidence_ref)))
      WHERE s.execution_id=p_execution_id AND s.step_id IN ('execute_profile','output_validate')
        AND s.status='STEP_PASS_WITH_EVIDENCE' AND s.evidence_payload->>'raw_output_sha256'=v_candidate;
      GET DIAGNOSTICS v_returned=ROW_COUNT;
      IF v_returned<>2 THEN RAISE EXCEPTION 'Recover both candidate steps before retrying the same RUN'; END IF;
    END IF;
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','PROFILE_NATIVE_SEMANTIC_FAILURE_RECORDED',
      'step_recorded',true,'execution_id',p_execution_id,'failed_checks',p_semantic_judge_result->'failed_checks',
      'next_step',private.lf_execution_cursor_v1(p_execution_id)->>'next_step',
      'next_action',CASE WHEN v_returned=2 THEN 'RESUME_SAME_RUN_VIA_D07' ELSE coalesce(v_claim->>'action',v_order->>'action') END);
  END IF;

  IF p_semantic_judge_result->>'review_mode'='CURRENT_CONTEXT_REVIEW' THEN
    v_verified_native:=public.lf_profile_step70_clean_eval_context_verify_v1(p_execution_id,p_semantic_judge_result);
    IF v_verified_native->>'status' IS DISTINCT FROM 'CLEAN_CONTEXT_EVAL_VERIFIED' THEN
      RETURN v_verified_native||jsonb_build_object('action','Recover steps 40/50/60 and the bound V3 procedure receipt for this run.');
    END IF;
  END IF;
  IF p_semantic_judge_result->>'status' IS DISTINCT FROM 'PASS'
     OR p_semantic_judge_result->>'validator_status' IS DISTINCT FROM 'PASS'
     OR (
       (p_semantic_judge_result->>'review_mode'='CURRENT_CONTEXT_REVIEW'
        AND v_verified_native->>'status'='CLEAN_CONTEXT_EVAL_VERIFIED') OR (
         p_semantic_judge_result->>'verdict'='PASS_TRAIN_EVIDENCE_AUTOMATICO'
         AND p_semantic_judge_result->>'review_mode'='TRAIN_EVIDENCE_AUTOMATICO'
         AND e.target_code='PERFIL-PRODUCT-DIRECTOR-LF'
         AND e.manifest->>'read_only'='true'
         AND e.manifest->>'no_write'='true'
         AND p_semantic_judge_result IS NOT DISTINCT FROM
              public.lf_ig_step70_functional_train_auto_v1(p_execution_id)
       )
     ) IS NOT TRUE
     OR jsonb_typeof(p_semantic_judge_result#>'{result,unsupported_claims}')<>'array'
     OR jsonb_array_length(p_semantic_judge_result#>'{result,unsupported_claims}')<>0
     OR jsonb_typeof(p_semantic_judge_result#>'{result,blocking_codes}')<>'array'
     OR jsonb_array_length(p_semantic_judge_result#>'{result,blocking_codes}')<>0 THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_SEMANTIC_JUDGE_NOT_PASS'
    );
  END IF;


  -- V3 remains the authority for provenance; this specialist
  -- validates each claimed family/source equivalence and transferability.
  v_family_judge:=public.lf_input_family_semantic_transfer_eval_for_run_v1(
    p_execution_id,p_semantic_judge_result#>'{result,family_reuse_evaluation}');
  IF v_family_judge->>'status'='RETURN_TO_WORKER' THEN
    RETURN jsonb_build_object('status','RETURN_TO_WORKER',
      'code','FAMILY_REUSE_SEMANTIC_REVIEW_REQUIRED',
      'continuation_allowed',true,'family_reuse_evaluation',v_family_judge,
      'next_action','REVIEW_TRANSFERABILITY_AND_RESUME_SAME_RUN');
  END IF;
  v_existing:=v_prior.status;

  IF v_existing IS NULL OR v_existing IN ('BLOCKED_STEP_NOT_CLEAN', 'RETURN_TO_ROUTER') THEN
    -- Reuse the canonical recorder retry path, retaining attempt_history on the same RUN.
    v_actor:=coalesce(nullif(btrim(p_actor_execution_id),''),p_execution_id);

    v_step:=public.lf_record_profile_execution_step_v1(
      p_execution_id,
      'semantic_judge',
      p_evidence_ref,
      jsonb_build_object(
        'semantic_judge_result',p_semantic_judge_result,
        'family_reuse_evaluation',v_family_judge,
        'unsupported_claims','[]'::jsonb,
        'semantic_review_receipt_ref',p_evidence_ref,
        'judge_mode',case when p_semantic_judge_result->>'review_mode'='CURRENT_CONTEXT_REVIEW'
          then 'SAME_CONTEXT_NON_INDEPENDENT' else 'TRAIN_EVIDENCE_AUTOMATICO' end,
        'effect_authority',true,'content_findings','[]'::jsonb
      ),
      v_actor
    );

    IF coalesce(v_step->>'status',v_step->>'step_status')
       IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE' THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_PROFILE_NATIVE_SEMANTIC_RECORD_REJECTED',
        'recorder_result',v_step
      );
    END IF;

  ELSIF v_existing<>'STEP_PASS_WITH_EVIDENCE' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_SEMANTIC_EXISTING_NOT_CLEAN',
      'step_status',v_existing
    );
  END IF;

  SELECT count(*) INTO v_clean
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND status='STEP_PASS_WITH_EVIDENCE';

  IF v_clean<>10 THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_SEMANTIC_POST_STEP_COUNT',
      'clean_step_count',v_clean,
      'expected_clean_step_count',10
    );
  END IF;

  RETURN jsonb_build_object(
    'status','SEMANTIC_JUDGE_RECORDED',
    'execution_id',p_execution_id,
    'profile_code',e.target_code,
    'clean_step_count',v_clean,
    'last_completed_step','semantic_judge',
    'next_step','report_output',
    'next_action','RECORD_EXISTING_REPORT_OUTPUT'
  );
END
$function$;
