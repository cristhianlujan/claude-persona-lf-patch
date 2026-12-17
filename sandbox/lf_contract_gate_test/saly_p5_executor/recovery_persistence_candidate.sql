-- Disposable PG17 proof only. Not a migration; never apply to a live database.
-- Preserves V1 RPC signatures and grants; candidate recovery is explicit, no effect authority.
DO $guard$ BEGIN
  IF current_database() NOT LIKE 'saly_p5_executor_%' THEN
    RAISE EXCEPTION 'SALY_P5_RECOVERY_DISPOSABLE_DB_REQUIRED';
  END IF;
END $guard$;
CREATE OR REPLACE FUNCTION public.lf_saly_p5_begin_v1(p_request jsonb, p_caller jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','public' AS $fn$
DECLARE
  op constant text := 'EJECUCION_P5_SALY';
  v_text text := p_request->>'request_text';
  v_state jsonb := p_request->'state';
  v_next jsonb := p_request->'next';
  v_sha text;
  v_key text;
  v_id text;
  v_snap jsonb;
  v_row public.lf_operation_execution%ROWTYPE;
BEGIN
  IF NOT private.lf_saly_p5_caller_ok_v1(p_caller) THEN
    RAISE EXCEPTION 'SALY_P5_CALLER_INVALID' USING errcode='22023';
  END IF;
  IF jsonb_typeof(p_request) IS DISTINCT FROM 'object'
     OR (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(p_request) k) IS DISTINCT FROM ARRAY['next','request_text','state'] THEN
    RAISE EXCEPTION 'SALY_P5_BEGIN_ENVELOPE_INVALID' USING errcode='22023';
  END IF;
  IF jsonb_typeof(p_request->'request_text') IS DISTINCT FROM 'string'
     OR v_text IS DISTINCT FROM btrim(v_text) OR length(v_text) NOT BETWEEN 1 AND 180 THEN
    RAISE EXCEPTION 'SALY_P5_REQUEST_TEXT_INVALID' USING errcode='22023';
  END IF;
  IF jsonb_typeof(v_state) IS DISTINCT FROM 'object'
     OR NOT coalesce(
       (v_state->>'schema'='SALY_P5_RUN_STATE_V1' AND
        (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(v_state) k)=ARRAY['answers','attempts','request','schema','sources'])
       OR (v_state->>'schema'='SALY_P5_RUN_STATE_V2_CANDIDATE' AND
        (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(v_state) k)=ARRAY['answers','attempts','copy_correction','copy_history','request','schema','sources']
        AND v_state->'copy_history'='[]'::jsonb AND v_state->'copy_correction'='null'::jsonb),false)
     OR v_state->>'request' IS DISTINCT FROM v_text
     OR v_state->'answers' IS DISTINCT FROM '{}'::jsonb
     OR v_state->'attempts' IS DISTINCT FROM '[]'::jsonb
     OR coalesce(v_state#>>'{sources,order_sha256}','') !~ '^[0-9a-f]{64}$'
     OR coalesce(v_state#>>'{sources,identity_sha256}','') !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'SALY_P5_BEGIN_STATE_INVALID' USING errcode='22023';
  END IF;
  IF jsonb_typeof(v_next) IS DISTINCT FROM 'object' OR v_next->>'stage' IS DISTINCT FROM 'COPY'
     OR jsonb_typeof(v_next->'request') IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'SALY_P5_BEGIN_NEXT_INVALID' USING errcode='22023';
  END IF;

  v_sha := encode(sha256(convert_to(p_request::text,'UTF8')),'hex');
  v_key := 'saly-p5-begin:'||(p_caller->>'run_id');
  v_id := 'EXEC-SALY-P5-'||(p_caller->>'run_id')||'-'||left(v_sha,12);
  -- Same as the SUNAT candidate: the policy view expects no policy for this candidate,
  -- so the empty set is written explicitly (the insert trigger adds any that apply).
  SELECT coalesce(jsonb_object_agg(s.policy_role, jsonb_build_object('policy_code',s.policy_code,
           'policy_version',s.policy_version,'policy_sha',s.policy_sha,'effective_at',s.effective_at)),'{}'::jsonb)
    INTO v_snap FROM public.v_lf_operation_policy_snapshot s WHERE s.operation_code=op AND s.policy_sha IS NOT NULL;

  INSERT INTO public.lf_operation_execution
    (execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,
     created_by_execution_id,idempotency_key,request_sha256,checkpoint_seq,checkpoint_payload)
  VALUES (v_id,op,'CREATIVE_PIECE','SALY_P5',p_caller->>'repository','scripts/saly_p5_chain_v1.py','IN_PROGRESS',
    jsonb_build_object('schema','LF_SALY_P5_RUN_V1','request_text',v_text,
      'request_text_sha256',encode(sha256(convert_to(v_text,'UTF8')),'hex'),
      'sources',v_state->'sources','executor_mode','GPT_NATIVE','begin_caller',p_caller,
      'render_executed',false,'effect_authority',false,
      'operation_policy_snapshots',v_snap,
      'operation_policy_snapshot_reconciliation',jsonb_build_object(
        'mode',CASE WHEN v_snap='{}'::jsonb THEN 'EXPLICIT_ZERO_EXPECTED_POLICY_SET' ELSE 'VIEW_SNAPSHOT' END,
        'source','public.v_lf_operation_policy_snapshot','expected_count',(SELECT count(*) FROM jsonb_object_keys(v_snap)))),
    v_id,v_key,v_sha,1,
    jsonb_build_object('state',v_state,'next_stage','COPY','next_attempt',NULL,
      'next_request',v_next->'request','last_error',NULL,'image_prompt',NULL))
  ON CONFLICT (operation_code,idempotency_key) WHERE idempotency_key IS NOT NULL DO NOTHING
  RETURNING * INTO v_row;

  IF v_row.execution_id IS NULL THEN
    SELECT * INTO v_row FROM public.lf_operation_execution WHERE operation_code=op AND idempotency_key=v_key;
    IF v_row.request_sha256 IS DISTINCT FROM v_sha THEN
      RAISE EXCEPTION 'SALY_P5_BEGIN_REPLAY_MISMATCH' USING errcode='23505';
    END IF;
    RETURN jsonb_build_object('outcome','OK','result','REPLAY_EXISTING_EXECUTION','execution_id',v_row.execution_id,
      'status',v_row.status,'checkpoint_seq',v_row.checkpoint_seq,'next_stage',v_row.checkpoint_payload->>'next_stage');
  END IF;

  INSERT INTO public.lf_operation_execution_steps
    (execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
  VALUES (v_id,0,'init','STEP_ACCEPTED','github-actions-run:'||(p_caller->>'run_id'),
    jsonb_build_object('stage','INIT','request_text_sha256',v_row.manifest->>'request_text_sha256',
      'sources',v_state->'sources','caller',p_caller),
    'Corrida P5 abierta desde un pedido en texto.',v_id);

  RETURN jsonb_build_object('outcome','OK','result','RESERVED_NEW_EXECUTION','execution_id',v_id,
    'status','IN_PROGRESS','checkpoint_seq',1,'next_stage','COPY');
END
$fn$;

CREATE OR REPLACE FUNCTION public.lf_saly_p5_state_v1(p_execution_id text, p_caller jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog','public' AS $fn$
DECLARE
  v_row public.lf_operation_execution%ROWTYPE;
BEGIN
  IF NOT private.lf_saly_p5_caller_ok_v1(p_caller) THEN
    RAISE EXCEPTION 'SALY_P5_CALLER_INVALID' USING errcode='22023';
  END IF;
  SELECT * INTO v_row FROM public.lf_operation_execution
  WHERE execution_id=p_execution_id AND operation_code='EJECUCION_P5_SALY';
  IF NOT FOUND THEN
    RETURN jsonb_build_object('outcome','BLOCKED','code','SALY_P5_EXECUTION_NOT_FOUND');
  END IF;
  RETURN jsonb_build_object('outcome','OK','execution_id',v_row.execution_id,'status',v_row.status,
    'checkpoint_seq',v_row.checkpoint_seq,'checkpoint_payload',v_row.checkpoint_payload);
END
$fn$;

CREATE OR REPLACE FUNCTION public.lf_saly_p5_step_record_v1(p_request jsonb, p_caller jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','public' AS $fn$
DECLARE
  v_row public.lf_operation_execution%ROWTYPE;
  v_cp jsonb;
  v_state jsonb;
  v_new_state jsonb;
  v_stage text := p_request->>'stage';
  v_map jsonb;
  v_outcome text := p_request->>'outcome';
  v_resp jsonb := p_request->'response';
  v_next jsonb := p_request->'next';
  v_err text := p_request->>'error_code';
  v_n int;
  v_entry jsonb;
  v_new_cp jsonb;
  v_status text;
  v_next_map jsonb;
  v_recovery boolean;
  v_return boolean;
  v_handoff jsonb;
  v_qa_request jsonb;
  v_qa_receipt jsonb;
  v_qa jsonb;
  v_pending text;
BEGIN
  IF NOT private.lf_saly_p5_caller_ok_v1(p_caller) THEN
    RAISE EXCEPTION 'SALY_P5_CALLER_INVALID' USING errcode='22023';
  END IF;
  IF jsonb_typeof(p_request) IS DISTINCT FROM 'object'
     OR (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(p_request) k)
        IS DISTINCT FROM ARRAY['attempt','error_code','execution_id','expected_checkpoint_seq','next','outcome','response','stage'] THEN
    RAISE EXCEPTION 'SALY_P5_STEP_ENVELOPE_INVALID' USING errcode='22023';
  END IF;
  -- Candidate only: store actual-byte QA evidence in the same checkpoint.
  -- No canonical new step is declared or claimed, and no closure is possible.
  IF v_stage='IMAGE_GENERATION' THEN
    SELECT * INTO v_row FROM public.lf_operation_execution
    WHERE execution_id=p_request->>'execution_id' AND operation_code='EJECUCION_P5_SALY'
    FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'SALY_P5_EXECUTION_NOT_FOUND' USING errcode='P0002'; END IF;
    v_cp := v_row.checkpoint_payload;
    IF v_row.status IS DISTINCT FROM 'IN_PROGRESS'
       OR v_cp#>>'{state,schema}' IS DISTINCT FROM 'SALY_P5_RUN_STATE_V2_CANDIDATE'
       OR v_cp->>'next_stage' IS DISTINCT FROM 'IMAGE_GENERATION'
       OR v_cp ? 'image_qa'
       OR jsonb_typeof(p_request->'expected_checkpoint_seq') IS DISTINCT FROM 'number'
       OR v_row.checkpoint_seq IS DISTINCT FROM (p_request->>'expected_checkpoint_seq')::bigint
       OR p_request->'attempt' IS DISTINCT FROM 'null'::jsonb
       OR v_outcome IS DISTINCT FROM 'ACCEPTED'
       OR p_request->'error_code' IS DISTINCT FROM 'null'::jsonb THEN
      RAISE EXCEPTION 'SALY_P5_NATIVE_QA_CHECKPOINT_INVALID' USING errcode='22023';
    END IF;
    v_handoff := v_resp->'handoff';
    v_qa_request := v_resp->'qa_request';
    v_qa_receipt := v_resp->'qa_receipt';
    v_qa := v_qa_receipt->'payload';
    IF jsonb_typeof(v_resp) IS DISTINCT FROM 'object'
       OR (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(v_resp) k)
          IS DISTINCT FROM ARRAY['handoff','qa_receipt','qa_request']
       OR v_handoff#>>'{payload,schema}' IS DISTINCT FROM 'SALY_P5_NATIVE_IMAGE_HANDOFF_V1'
       OR v_handoff#>>'{payload,execution_id}' IS DISTINCT FROM v_row.execution_id
       OR v_handoff#>'{payload,checkpoint_seq}' IS DISTINCT FROM to_jsonb(v_row.checkpoint_seq)
       OR v_handoff#>'{payload,image_prompt}' IS DISTINCT FROM v_cp->'image_prompt'
       OR v_handoff#>'{payload,logo_attachment}' IS DISTINCT FROM v_cp#>'{image_prompt,payload,logo_attachment}'
       OR v_handoff#>'{payload,dispatch_attested}' IS DISTINCT FROM 'false'::jsonb
       OR v_handoff#>'{payload,effect_authority}' IS DISTINCT FROM 'false'::jsonb
       OR v_qa_request#>>'{payload,schema}' IS DISTINCT FROM 'SALY_P5_NATIVE_IMAGE_QA_REQUEST_V1'
       OR v_qa_request#>>'{payload,handoff_sha256}' IS DISTINCT FROM v_handoff->>'sha256'
       OR v_qa_request#>'{payload,image_prompt}' IS DISTINCT FROM v_cp->'image_prompt'
       OR v_qa_request#>>'{payload,execution_id}' IS DISTINCT FROM v_row.execution_id
       OR v_qa_request#>'{payload,checkpoint_seq}' IS DISTINCT FROM to_jsonb(v_row.checkpoint_seq)
       OR v_qa->>'schema' IS DISTINCT FROM 'SALY_P5_NATIVE_IMAGE_QA_RECEIPT_V1'
       OR v_qa->>'execution_id' IS DISTINCT FROM v_row.execution_id
       OR v_qa->'checkpoint_seq' IS DISTINCT FROM to_jsonb(v_row.checkpoint_seq)
       OR v_qa->>'handoff_sha256' IS DISTINCT FROM v_handoff->>'sha256'
       OR v_qa->>'request_sha256' IS DISTINCT FROM v_qa_request->>'sha256'
       OR v_qa->>'image_sha256' IS DISTINCT FROM v_qa_request#>>'{payload,image_sha256}'
       OR v_qa->'technical' IS DISTINCT FROM v_qa_request#>'{payload,technical}'
       OR v_qa#>>'{technical,payload,image_sha256}' IS DISTINCT FROM v_qa->>'image_sha256'
       OR v_qa#>>'{review,image_sha256}' IS DISTINCT FROM v_qa->>'image_sha256'
       OR v_qa#>>'{review,request_sha256}' IS DISTINCT FROM v_qa_request->>'sha256'
       OR coalesce(v_qa->>'image_sha256','') !~ '^[0-9a-f]{64}
  IF v_map IS NULL OR v_stage='IMAGE_PROMPT' THEN
    RAISE EXCEPTION 'SALY_P5_STAGE_INVALID' USING errcode='22023';
  END IF;
  IF jsonb_typeof(v_resp) IS DISTINCT FROM 'object' OR jsonb_typeof(p_request->'expected_checkpoint_seq') IS DISTINCT FROM 'number' THEN
    RAISE EXCEPTION 'SALY_P5_STEP_FIELDS_INVALID' USING errcode='22023';
  END IF;
  IF v_outcome='ACCEPTED' THEN
    v_next_map := private.lf_saly_p5_stage_v1(v_next->>'stage');
    IF jsonb_typeof(p_request->'error_code') IS DISTINCT FROM 'null'
       OR (v_next_map IS NULL AND v_next->>'stage' IS DISTINCT FROM 'BLOCKED')
       OR (v_next->>'stage' IN ('IMAGE_PROMPT','BLOCKED') AND jsonb_typeof(v_next->'result') IS DISTINCT FROM 'object')
       OR (v_next->>'stage' NOT IN ('IMAGE_PROMPT','BLOCKED') AND jsonb_typeof(v_next->'request') IS DISTINCT FROM 'object') THEN
      RAISE EXCEPTION 'SALY_P5_ACCEPTED_NEXT_INVALID' USING errcode='22023';
    END IF;
  ELSIF v_outcome='REJECTED' THEN
    IF jsonb_typeof(v_next) IS DISTINCT FROM 'null' OR jsonb_typeof(p_request->'error_code') IS DISTINCT FROM 'string'
       OR length(v_err) NOT BETWEEN 1 AND 500 THEN
      RAISE EXCEPTION 'SALY_P5_REJECTED_FIELDS_INVALID' USING errcode='22023';
    END IF;
  ELSE
    RAISE EXCEPTION 'SALY_P5_OUTCOME_INVALID' USING errcode='22023';
  END IF;

  SELECT * INTO v_row FROM public.lf_operation_execution
  WHERE execution_id=p_request->>'execution_id' AND operation_code='EJECUCION_P5_SALY'
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SALY_P5_EXECUTION_NOT_FOUND' USING errcode='P0002'; END IF;
  IF v_row.status IS DISTINCT FROM 'IN_PROGRESS' THEN
    RAISE EXCEPTION 'SALY_P5_RUN_NOT_IN_PROGRESS:%',v_row.status USING errcode='55000';
  END IF;
  IF v_row.checkpoint_seq IS DISTINCT FROM (p_request->>'expected_checkpoint_seq')::bigint THEN
    RAISE EXCEPTION 'SALY_P5_CHECKPOINT_STALE:%',v_row.checkpoint_seq USING errcode='40001';
  END IF;
  v_cp := v_row.checkpoint_payload;
  v_state := v_cp->'state';
  IF v_cp->>'next_stage' IS DISTINCT FROM v_stage THEN
    RAISE EXCEPTION 'SALY_P5_STAGE_MISMATCH:%',v_cp->>'next_stage' USING errcode='22023';
  END IF;
  IF (v_cp->'next_attempt') IS DISTINCT FROM (p_request->'attempt') THEN
    RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
  END IF;

  v_recovery := v_state->>'schema'='SALY_P5_RUN_STATE_V2_CANDIDATE';
  v_return := v_recovery AND v_stage='LANGUAGE_REVIEW' AND coalesce(v_resp->>'verdict'='RETURN_TO_COPY',false);
  v_n := jsonb_array_length(v_state->'attempts');
  -- Preserve V1 semantics; recovery is a candidate state, never an implicit upgrade.
  IF v_outcome='ACCEPTED' AND v_next->>'stage'='BLOCKED' AND NOT
     (v_recovery AND ((v_return AND jsonb_array_length(v_state->'copy_history')=2
       AND v_next#>>'{result,payload,reason}'='COPY_REVIEW_EXHAUSTED')
       OR (v_stage='SPECIALIZED_REVIEW' AND v_n=3
       AND v_next#>>'{result,payload,reason}'='BLUEPRINT_REVIEW_EXHAUSTED'))) THEN
    RAISE EXCEPTION 'SALY_P5_TERMINAL_TRANSITION_INVALID' USING errcode='22023';
  END IF;
  IF v_outcome='ACCEPTED' AND v_return THEN
    IF v_state->'answers' IS NULL OR (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(v_state->'answers') k) IS DISTINCT FROM ARRAY['copy_response']
       OR v_n<>0 OR jsonb_array_length(v_state->'copy_history')>=3
       OR v_next->>'stage' IS DISTINCT FROM
          (CASE WHEN jsonb_array_length(v_state->'copy_history')=2 THEN 'BLOCKED' ELSE 'COPY' END) THEN
      RAISE EXCEPTION 'SALY_P5_COPY_RETURN_INVALID' USING errcode='22023';
    END IF;
    v_new_state := v_state || jsonb_build_object('copy_history', (v_state->'copy_history')||
      jsonb_build_array(jsonb_build_object('copy_response',v_state#>'{answers,copy_response}',
        'language_review_response',v_resp,'correction',v_state->'copy_correction')),
      'answers','{}'::jsonb,'copy_correction','null'::jsonb);
  ELSIF v_outcome='ACCEPTED' AND v_recovery AND v_stage='COPY' AND jsonb_array_length(v_state->'copy_history')>0 THEN
    IF v_state->'answers' IS DISTINCT FROM '{}'::jsonb OR v_n<>0
       OR jsonb_array_length(v_state->'copy_history')>=3
       OR v_resp->>'schema' IS DISTINCT FROM 'SALY_P5_COPY_CORRECTION_RESPONSE_V1'
       OR v_resp->>'request_sha256' IS DISTINCT FROM v_cp#>>'{next_request,sha256}'
       OR jsonb_typeof(v_resp->'copy_response') IS DISTINCT FROM 'object'
       OR v_next->>'stage' IS DISTINCT FROM 'LANGUAGE_REVIEW' THEN
      RAISE EXCEPTION 'SALY_P5_COPY_CORRECTION_INVALID' USING errcode='22023';
    END IF;
    v_new_state := v_state || jsonb_build_object('answers',jsonb_build_object('copy_response',v_resp->'copy_response'),
      'copy_correction',v_resp);
  ELSIF v_stage='ART_BLUEPRINT' THEN
    IF (p_request->>'attempt')::int IS DISTINCT FROM v_n+1 THEN
      RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
    END IF;
    v_new_state := jsonb_set(v_state,'{attempts}',(v_state->'attempts')||jsonb_build_array(jsonb_build_object('art_response',v_resp)));
  ELSIF v_stage='SPECIALIZED_REVIEW' THEN
    IF (p_request->>'attempt')::int IS DISTINCT FROM v_n OR v_n=0 OR (v_state->'attempts'->(v_n-1)) ? 'review_response' THEN
      RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
    END IF;
    v_new_state := jsonb_set(v_state,ARRAY['attempts',(v_n-1)::text,'review_response'],v_resp);
  ELSE
    IF jsonb_typeof(p_request->'attempt') IS DISTINCT FROM 'null' OR (v_state->'answers') ? (v_map->>'answer_key') THEN
      RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
    END IF;
    v_new_state := jsonb_set(v_state,ARRAY['answers',v_map->>'answer_key'],v_resp);
  END IF;

  v_entry := jsonb_build_object('attempt',p_request->'attempt','outcome',v_outcome,
    'response_sha256',encode(sha256(convert_to(v_resp::text,'UTF8')),'hex'),
    'error_code',p_request->'error_code','checkpoint_seq',v_row.checkpoint_seq,
    'workflow_run_id',p_caller->>'run_id','workflow_sha',p_caller->>'workflow_sha','recorded_at',now());
  IF v_outcome='REJECTED' THEN
    -- Keep the rejected answer itself, so its cause can be read later.
    v_entry := v_entry || jsonb_build_object('rejected_response',v_resp);
  END IF;

  INSERT INTO public.lf_operation_execution_steps AS s
    (execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
  VALUES (v_row.execution_id,(v_map->>'order')::int,v_map->>'step',
    CASE v_outcome WHEN 'ACCEPTED' THEN 'STEP_ACCEPTED' ELSE 'STEP_REJECTED' END,
    'github-actions-run:'||(p_caller->>'run_id'),
    jsonb_build_object('stage',v_stage,'attempts',jsonb_build_array(v_entry)),
    'Respuesta de GPT validada en GitHub Actions por el control de la etapa.',v_row.execution_id)
  ON CONFLICT (execution_id,step_order) DO UPDATE
    SET status=excluded.status, evidence_ref=excluded.evidence_ref, observed_at=now(),
        evidence_payload=jsonb_set(s.evidence_payload,'{attempts}',coalesce(s.evidence_payload->'attempts','[]'::jsonb)||jsonb_build_array(v_entry)),
        updated_by_execution_id=v_row.execution_id;

  v_status := 'IN_PROGRESS';
  IF v_outcome='REJECTED' THEN
    v_new_cp := v_cp || jsonb_build_object('last_error',jsonb_build_object('stage',v_stage,
      'attempt',p_request->'attempt','code',v_err,'checkpoint_seq',v_row.checkpoint_seq,'recorded_at',now()));
  ELSIF v_next->>'stage'='BLOCKED' THEN
    v_new_cp := jsonb_build_object('state',v_new_state,'next_stage',NULL,'next_attempt',NULL,
      'next_request',NULL,'last_error',NULL,'image_prompt',NULL,'terminal_result',v_next->'result');
    v_status := 'BLOCKED';
  ELSIF v_next->>'stage'='IMAGE_PROMPT' THEN
    INSERT INTO public.lf_operation_execution_steps
      (execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
    VALUES (v_row.execution_id,80,'image_prompt','STEP_ACCEPTED','github-actions-run:'||(p_caller->>'run_id'),
      jsonb_build_object('stage','IMAGE_PROMPT','result',v_next->'result'),
      'Prompt final verificado; el render lo hace GPT con su generador nativo.',v_row.execution_id);
    v_new_cp := jsonb_build_object('state',v_new_state,'next_stage',NULL,'next_attempt',NULL,
      'next_request',NULL,'last_error',NULL,'image_prompt',v_next->'result');
    IF v_recovery THEN
      -- R03/R04 remain unimplemented: an approved prompt is NOT an image.
      v_new_cp := v_new_cp || jsonb_build_object('next_stage','IMAGE_GENERATION','next_request',v_next->'result');
      v_status := 'IN_PROGRESS';
    ELSE
      v_status := 'COMPLETED';
    END IF;
  ELSE
    v_new_cp := jsonb_build_object('state',v_new_state,'next_stage',v_next->>'stage',
      'next_attempt',coalesce(v_next->'attempt','null'::jsonb),'next_request',v_next->'request',
      'last_error',NULL,'image_prompt',NULL);
  END IF;

  UPDATE public.lf_operation_execution
  SET checkpoint_seq=v_row.checkpoint_seq+1, checkpoint_payload=v_new_cp, status=v_status,
      completed_at=CASE WHEN v_status IN ('COMPLETED','BLOCKED') THEN now() ELSE completed_at END,
      updated_by_execution_id=v_row.execution_id
  WHERE execution_id=v_row.execution_id;

  RETURN jsonb_build_object('outcome','OK','execution_id',v_row.execution_id,'recorded',v_outcome,
    'stage',v_stage,'status',v_status,'checkpoint_seq',v_row.checkpoint_seq+1,
    'next_stage',v_new_cp->>'next_stage','last_error',v_new_cp->'last_error');
END
$fn$;

REVOKE ALL ON FUNCTION public.lf_saly_p5_begin_v1(jsonb,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.lf_saly_p5_state_v1(text,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.lf_saly_p5_step_record_v1(jsonb,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_begin_v1(jsonb,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_state_v1(text,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_step_record_v1(jsonb,jsonb) TO service_role;

       OR coalesce(v_handoff->>'sha256','') !~ '^[0-9a-f]{64}
  IF v_map IS NULL OR v_stage='IMAGE_PROMPT' THEN
    RAISE EXCEPTION 'SALY_P5_STAGE_INVALID' USING errcode='22023';
  END IF;
  IF jsonb_typeof(v_resp) IS DISTINCT FROM 'object' OR jsonb_typeof(p_request->'expected_checkpoint_seq') IS DISTINCT FROM 'number' THEN
    RAISE EXCEPTION 'SALY_P5_STEP_FIELDS_INVALID' USING errcode='22023';
  END IF;
  IF v_outcome='ACCEPTED' THEN
    v_next_map := private.lf_saly_p5_stage_v1(v_next->>'stage');
    IF jsonb_typeof(p_request->'error_code') IS DISTINCT FROM 'null'
       OR (v_next_map IS NULL AND v_next->>'stage' IS DISTINCT FROM 'BLOCKED')
       OR (v_next->>'stage' IN ('IMAGE_PROMPT','BLOCKED') AND jsonb_typeof(v_next->'result') IS DISTINCT FROM 'object')
       OR (v_next->>'stage' NOT IN ('IMAGE_PROMPT','BLOCKED') AND jsonb_typeof(v_next->'request') IS DISTINCT FROM 'object') THEN
      RAISE EXCEPTION 'SALY_P5_ACCEPTED_NEXT_INVALID' USING errcode='22023';
    END IF;
  ELSIF v_outcome='REJECTED' THEN
    IF jsonb_typeof(v_next) IS DISTINCT FROM 'null' OR jsonb_typeof(p_request->'error_code') IS DISTINCT FROM 'string'
       OR length(v_err) NOT BETWEEN 1 AND 500 THEN
      RAISE EXCEPTION 'SALY_P5_REJECTED_FIELDS_INVALID' USING errcode='22023';
    END IF;
  ELSE
    RAISE EXCEPTION 'SALY_P5_OUTCOME_INVALID' USING errcode='22023';
  END IF;

  SELECT * INTO v_row FROM public.lf_operation_execution
  WHERE execution_id=p_request->>'execution_id' AND operation_code='EJECUCION_P5_SALY'
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SALY_P5_EXECUTION_NOT_FOUND' USING errcode='P0002'; END IF;
  IF v_row.status IS DISTINCT FROM 'IN_PROGRESS' THEN
    RAISE EXCEPTION 'SALY_P5_RUN_NOT_IN_PROGRESS:%',v_row.status USING errcode='55000';
  END IF;
  IF v_row.checkpoint_seq IS DISTINCT FROM (p_request->>'expected_checkpoint_seq')::bigint THEN
    RAISE EXCEPTION 'SALY_P5_CHECKPOINT_STALE:%',v_row.checkpoint_seq USING errcode='40001';
  END IF;
  v_cp := v_row.checkpoint_payload;
  v_state := v_cp->'state';
  IF v_cp->>'next_stage' IS DISTINCT FROM v_stage THEN
    RAISE EXCEPTION 'SALY_P5_STAGE_MISMATCH:%',v_cp->>'next_stage' USING errcode='22023';
  END IF;
  IF (v_cp->'next_attempt') IS DISTINCT FROM (p_request->'attempt') THEN
    RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
  END IF;

  v_recovery := v_state->>'schema'='SALY_P5_RUN_STATE_V2_CANDIDATE';
  v_return := v_recovery AND v_stage='LANGUAGE_REVIEW' AND coalesce(v_resp->>'verdict'='RETURN_TO_COPY',false);
  v_n := jsonb_array_length(v_state->'attempts');
  -- Preserve V1 semantics; recovery is a candidate state, never an implicit upgrade.
  IF v_outcome='ACCEPTED' AND v_next->>'stage'='BLOCKED' AND NOT
     (v_recovery AND ((v_return AND jsonb_array_length(v_state->'copy_history')=2
       AND v_next#>>'{result,payload,reason}'='COPY_REVIEW_EXHAUSTED')
       OR (v_stage='SPECIALIZED_REVIEW' AND v_n=3
       AND v_next#>>'{result,payload,reason}'='BLUEPRINT_REVIEW_EXHAUSTED'))) THEN
    RAISE EXCEPTION 'SALY_P5_TERMINAL_TRANSITION_INVALID' USING errcode='22023';
  END IF;
  IF v_outcome='ACCEPTED' AND v_return THEN
    IF v_state->'answers' IS NULL OR (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(v_state->'answers') k) IS DISTINCT FROM ARRAY['copy_response']
       OR v_n<>0 OR jsonb_array_length(v_state->'copy_history')>=3
       OR v_next->>'stage' IS DISTINCT FROM
          (CASE WHEN jsonb_array_length(v_state->'copy_history')=2 THEN 'BLOCKED' ELSE 'COPY' END) THEN
      RAISE EXCEPTION 'SALY_P5_COPY_RETURN_INVALID' USING errcode='22023';
    END IF;
    v_new_state := v_state || jsonb_build_object('copy_history', (v_state->'copy_history')||
      jsonb_build_array(jsonb_build_object('copy_response',v_state#>'{answers,copy_response}',
        'language_review_response',v_resp,'correction',v_state->'copy_correction')),
      'answers','{}'::jsonb,'copy_correction','null'::jsonb);
  ELSIF v_outcome='ACCEPTED' AND v_recovery AND v_stage='COPY' AND jsonb_array_length(v_state->'copy_history')>0 THEN
    IF v_state->'answers' IS DISTINCT FROM '{}'::jsonb OR v_n<>0
       OR jsonb_array_length(v_state->'copy_history')>=3
       OR v_resp->>'schema' IS DISTINCT FROM 'SALY_P5_COPY_CORRECTION_RESPONSE_V1'
       OR v_resp->>'request_sha256' IS DISTINCT FROM v_cp#>>'{next_request,sha256}'
       OR jsonb_typeof(v_resp->'copy_response') IS DISTINCT FROM 'object'
       OR v_next->>'stage' IS DISTINCT FROM 'LANGUAGE_REVIEW' THEN
      RAISE EXCEPTION 'SALY_P5_COPY_CORRECTION_INVALID' USING errcode='22023';
    END IF;
    v_new_state := v_state || jsonb_build_object('answers',jsonb_build_object('copy_response',v_resp->'copy_response'),
      'copy_correction',v_resp);
  ELSIF v_stage='ART_BLUEPRINT' THEN
    IF (p_request->>'attempt')::int IS DISTINCT FROM v_n+1 THEN
      RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
    END IF;
    v_new_state := jsonb_set(v_state,'{attempts}',(v_state->'attempts')||jsonb_build_array(jsonb_build_object('art_response',v_resp)));
  ELSIF v_stage='SPECIALIZED_REVIEW' THEN
    IF (p_request->>'attempt')::int IS DISTINCT FROM v_n OR v_n=0 OR (v_state->'attempts'->(v_n-1)) ? 'review_response' THEN
      RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
    END IF;
    v_new_state := jsonb_set(v_state,ARRAY['attempts',(v_n-1)::text,'review_response'],v_resp);
  ELSE
    IF jsonb_typeof(p_request->'attempt') IS DISTINCT FROM 'null' OR (v_state->'answers') ? (v_map->>'answer_key') THEN
      RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
    END IF;
    v_new_state := jsonb_set(v_state,ARRAY['answers',v_map->>'answer_key'],v_resp);
  END IF;

  v_entry := jsonb_build_object('attempt',p_request->'attempt','outcome',v_outcome,
    'response_sha256',encode(sha256(convert_to(v_resp::text,'UTF8')),'hex'),
    'error_code',p_request->'error_code','checkpoint_seq',v_row.checkpoint_seq,
    'workflow_run_id',p_caller->>'run_id','workflow_sha',p_caller->>'workflow_sha','recorded_at',now());
  IF v_outcome='REJECTED' THEN
    -- Keep the rejected answer itself, so its cause can be read later.
    v_entry := v_entry || jsonb_build_object('rejected_response',v_resp);
  END IF;

  INSERT INTO public.lf_operation_execution_steps AS s
    (execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
  VALUES (v_row.execution_id,(v_map->>'order')::int,v_map->>'step',
    CASE v_outcome WHEN 'ACCEPTED' THEN 'STEP_ACCEPTED' ELSE 'STEP_REJECTED' END,
    'github-actions-run:'||(p_caller->>'run_id'),
    jsonb_build_object('stage',v_stage,'attempts',jsonb_build_array(v_entry)),
    'Respuesta de GPT validada en GitHub Actions por el control de la etapa.',v_row.execution_id)
  ON CONFLICT (execution_id,step_order) DO UPDATE
    SET status=excluded.status, evidence_ref=excluded.evidence_ref, observed_at=now(),
        evidence_payload=jsonb_set(s.evidence_payload,'{attempts}',coalesce(s.evidence_payload->'attempts','[]'::jsonb)||jsonb_build_array(v_entry)),
        updated_by_execution_id=v_row.execution_id;

  v_status := 'IN_PROGRESS';
  IF v_outcome='REJECTED' THEN
    v_new_cp := v_cp || jsonb_build_object('last_error',jsonb_build_object('stage',v_stage,
      'attempt',p_request->'attempt','code',v_err,'checkpoint_seq',v_row.checkpoint_seq,'recorded_at',now()));
  ELSIF v_next->>'stage'='BLOCKED' THEN
    v_new_cp := jsonb_build_object('state',v_new_state,'next_stage',NULL,'next_attempt',NULL,
      'next_request',NULL,'last_error',NULL,'image_prompt',NULL,'terminal_result',v_next->'result');
    v_status := 'BLOCKED';
  ELSIF v_next->>'stage'='IMAGE_PROMPT' THEN
    INSERT INTO public.lf_operation_execution_steps
      (execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
    VALUES (v_row.execution_id,80,'image_prompt','STEP_ACCEPTED','github-actions-run:'||(p_caller->>'run_id'),
      jsonb_build_object('stage','IMAGE_PROMPT','result',v_next->'result'),
      'Prompt final verificado; el render lo hace GPT con su generador nativo.',v_row.execution_id);
    v_new_cp := jsonb_build_object('state',v_new_state,'next_stage',NULL,'next_attempt',NULL,
      'next_request',NULL,'last_error',NULL,'image_prompt',v_next->'result');
    IF v_recovery THEN
      -- R03/R04 remain unimplemented: an approved prompt is NOT an image.
      v_new_cp := v_new_cp || jsonb_build_object('next_stage','IMAGE_GENERATION','next_request',v_next->'result');
      v_status := 'IN_PROGRESS';
    ELSE
      v_status := 'COMPLETED';
    END IF;
  ELSE
    v_new_cp := jsonb_build_object('state',v_new_state,'next_stage',v_next->>'stage',
      'next_attempt',coalesce(v_next->'attempt','null'::jsonb),'next_request',v_next->'request',
      'last_error',NULL,'image_prompt',NULL);
  END IF;

  UPDATE public.lf_operation_execution
  SET checkpoint_seq=v_row.checkpoint_seq+1, checkpoint_payload=v_new_cp, status=v_status,
      completed_at=CASE WHEN v_status IN ('COMPLETED','BLOCKED') THEN now() ELSE completed_at END,
      updated_by_execution_id=v_row.execution_id
  WHERE execution_id=v_row.execution_id;

  RETURN jsonb_build_object('outcome','OK','execution_id',v_row.execution_id,'recorded',v_outcome,
    'stage',v_stage,'status',v_status,'checkpoint_seq',v_row.checkpoint_seq+1,
    'next_stage',v_new_cp->>'next_stage','last_error',v_new_cp->'last_error');
END
$fn$;

REVOKE ALL ON FUNCTION public.lf_saly_p5_begin_v1(jsonb,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.lf_saly_p5_state_v1(text,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.lf_saly_p5_step_record_v1(jsonb,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_begin_v1(jsonb,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_state_v1(text,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_step_record_v1(jsonb,jsonb) TO service_role;

       OR coalesce(v_qa_request->>'sha256','') !~ '^[0-9a-f]{64}
  IF v_map IS NULL OR v_stage='IMAGE_PROMPT' THEN
    RAISE EXCEPTION 'SALY_P5_STAGE_INVALID' USING errcode='22023';
  END IF;
  IF jsonb_typeof(v_resp) IS DISTINCT FROM 'object' OR jsonb_typeof(p_request->'expected_checkpoint_seq') IS DISTINCT FROM 'number' THEN
    RAISE EXCEPTION 'SALY_P5_STEP_FIELDS_INVALID' USING errcode='22023';
  END IF;
  IF v_outcome='ACCEPTED' THEN
    v_next_map := private.lf_saly_p5_stage_v1(v_next->>'stage');
    IF jsonb_typeof(p_request->'error_code') IS DISTINCT FROM 'null'
       OR (v_next_map IS NULL AND v_next->>'stage' IS DISTINCT FROM 'BLOCKED')
       OR (v_next->>'stage' IN ('IMAGE_PROMPT','BLOCKED') AND jsonb_typeof(v_next->'result') IS DISTINCT FROM 'object')
       OR (v_next->>'stage' NOT IN ('IMAGE_PROMPT','BLOCKED') AND jsonb_typeof(v_next->'request') IS DISTINCT FROM 'object') THEN
      RAISE EXCEPTION 'SALY_P5_ACCEPTED_NEXT_INVALID' USING errcode='22023';
    END IF;
  ELSIF v_outcome='REJECTED' THEN
    IF jsonb_typeof(v_next) IS DISTINCT FROM 'null' OR jsonb_typeof(p_request->'error_code') IS DISTINCT FROM 'string'
       OR length(v_err) NOT BETWEEN 1 AND 500 THEN
      RAISE EXCEPTION 'SALY_P5_REJECTED_FIELDS_INVALID' USING errcode='22023';
    END IF;
  ELSE
    RAISE EXCEPTION 'SALY_P5_OUTCOME_INVALID' USING errcode='22023';
  END IF;

  SELECT * INTO v_row FROM public.lf_operation_execution
  WHERE execution_id=p_request->>'execution_id' AND operation_code='EJECUCION_P5_SALY'
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SALY_P5_EXECUTION_NOT_FOUND' USING errcode='P0002'; END IF;
  IF v_row.status IS DISTINCT FROM 'IN_PROGRESS' THEN
    RAISE EXCEPTION 'SALY_P5_RUN_NOT_IN_PROGRESS:%',v_row.status USING errcode='55000';
  END IF;
  IF v_row.checkpoint_seq IS DISTINCT FROM (p_request->>'expected_checkpoint_seq')::bigint THEN
    RAISE EXCEPTION 'SALY_P5_CHECKPOINT_STALE:%',v_row.checkpoint_seq USING errcode='40001';
  END IF;
  v_cp := v_row.checkpoint_payload;
  v_state := v_cp->'state';
  IF v_cp->>'next_stage' IS DISTINCT FROM v_stage THEN
    RAISE EXCEPTION 'SALY_P5_STAGE_MISMATCH:%',v_cp->>'next_stage' USING errcode='22023';
  END IF;
  IF (v_cp->'next_attempt') IS DISTINCT FROM (p_request->'attempt') THEN
    RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
  END IF;

  v_recovery := v_state->>'schema'='SALY_P5_RUN_STATE_V2_CANDIDATE';
  v_return := v_recovery AND v_stage='LANGUAGE_REVIEW' AND coalesce(v_resp->>'verdict'='RETURN_TO_COPY',false);
  v_n := jsonb_array_length(v_state->'attempts');
  -- Preserve V1 semantics; recovery is a candidate state, never an implicit upgrade.
  IF v_outcome='ACCEPTED' AND v_next->>'stage'='BLOCKED' AND NOT
     (v_recovery AND ((v_return AND jsonb_array_length(v_state->'copy_history')=2
       AND v_next#>>'{result,payload,reason}'='COPY_REVIEW_EXHAUSTED')
       OR (v_stage='SPECIALIZED_REVIEW' AND v_n=3
       AND v_next#>>'{result,payload,reason}'='BLUEPRINT_REVIEW_EXHAUSTED'))) THEN
    RAISE EXCEPTION 'SALY_P5_TERMINAL_TRANSITION_INVALID' USING errcode='22023';
  END IF;
  IF v_outcome='ACCEPTED' AND v_return THEN
    IF v_state->'answers' IS NULL OR (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(v_state->'answers') k) IS DISTINCT FROM ARRAY['copy_response']
       OR v_n<>0 OR jsonb_array_length(v_state->'copy_history')>=3
       OR v_next->>'stage' IS DISTINCT FROM
          (CASE WHEN jsonb_array_length(v_state->'copy_history')=2 THEN 'BLOCKED' ELSE 'COPY' END) THEN
      RAISE EXCEPTION 'SALY_P5_COPY_RETURN_INVALID' USING errcode='22023';
    END IF;
    v_new_state := v_state || jsonb_build_object('copy_history', (v_state->'copy_history')||
      jsonb_build_array(jsonb_build_object('copy_response',v_state#>'{answers,copy_response}',
        'language_review_response',v_resp,'correction',v_state->'copy_correction')),
      'answers','{}'::jsonb,'copy_correction','null'::jsonb);
  ELSIF v_outcome='ACCEPTED' AND v_recovery AND v_stage='COPY' AND jsonb_array_length(v_state->'copy_history')>0 THEN
    IF v_state->'answers' IS DISTINCT FROM '{}'::jsonb OR v_n<>0
       OR jsonb_array_length(v_state->'copy_history')>=3
       OR v_resp->>'schema' IS DISTINCT FROM 'SALY_P5_COPY_CORRECTION_RESPONSE_V1'
       OR v_resp->>'request_sha256' IS DISTINCT FROM v_cp#>>'{next_request,sha256}'
       OR jsonb_typeof(v_resp->'copy_response') IS DISTINCT FROM 'object'
       OR v_next->>'stage' IS DISTINCT FROM 'LANGUAGE_REVIEW' THEN
      RAISE EXCEPTION 'SALY_P5_COPY_CORRECTION_INVALID' USING errcode='22023';
    END IF;
    v_new_state := v_state || jsonb_build_object('answers',jsonb_build_object('copy_response',v_resp->'copy_response'),
      'copy_correction',v_resp);
  ELSIF v_stage='ART_BLUEPRINT' THEN
    IF (p_request->>'attempt')::int IS DISTINCT FROM v_n+1 THEN
      RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
    END IF;
    v_new_state := jsonb_set(v_state,'{attempts}',(v_state->'attempts')||jsonb_build_array(jsonb_build_object('art_response',v_resp)));
  ELSIF v_stage='SPECIALIZED_REVIEW' THEN
    IF (p_request->>'attempt')::int IS DISTINCT FROM v_n OR v_n=0 OR (v_state->'attempts'->(v_n-1)) ? 'review_response' THEN
      RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
    END IF;
    v_new_state := jsonb_set(v_state,ARRAY['attempts',(v_n-1)::text,'review_response'],v_resp);
  ELSE
    IF jsonb_typeof(p_request->'attempt') IS DISTINCT FROM 'null' OR (v_state->'answers') ? (v_map->>'answer_key') THEN
      RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
    END IF;
    v_new_state := jsonb_set(v_state,ARRAY['answers',v_map->>'answer_key'],v_resp);
  END IF;

  v_entry := jsonb_build_object('attempt',p_request->'attempt','outcome',v_outcome,
    'response_sha256',encode(sha256(convert_to(v_resp::text,'UTF8')),'hex'),
    'error_code',p_request->'error_code','checkpoint_seq',v_row.checkpoint_seq,
    'workflow_run_id',p_caller->>'run_id','workflow_sha',p_caller->>'workflow_sha','recorded_at',now());
  IF v_outcome='REJECTED' THEN
    -- Keep the rejected answer itself, so its cause can be read later.
    v_entry := v_entry || jsonb_build_object('rejected_response',v_resp);
  END IF;

  INSERT INTO public.lf_operation_execution_steps AS s
    (execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
  VALUES (v_row.execution_id,(v_map->>'order')::int,v_map->>'step',
    CASE v_outcome WHEN 'ACCEPTED' THEN 'STEP_ACCEPTED' ELSE 'STEP_REJECTED' END,
    'github-actions-run:'||(p_caller->>'run_id'),
    jsonb_build_object('stage',v_stage,'attempts',jsonb_build_array(v_entry)),
    'Respuesta de GPT validada en GitHub Actions por el control de la etapa.',v_row.execution_id)
  ON CONFLICT (execution_id,step_order) DO UPDATE
    SET status=excluded.status, evidence_ref=excluded.evidence_ref, observed_at=now(),
        evidence_payload=jsonb_set(s.evidence_payload,'{attempts}',coalesce(s.evidence_payload->'attempts','[]'::jsonb)||jsonb_build_array(v_entry)),
        updated_by_execution_id=v_row.execution_id;

  v_status := 'IN_PROGRESS';
  IF v_outcome='REJECTED' THEN
    v_new_cp := v_cp || jsonb_build_object('last_error',jsonb_build_object('stage',v_stage,
      'attempt',p_request->'attempt','code',v_err,'checkpoint_seq',v_row.checkpoint_seq,'recorded_at',now()));
  ELSIF v_next->>'stage'='BLOCKED' THEN
    v_new_cp := jsonb_build_object('state',v_new_state,'next_stage',NULL,'next_attempt',NULL,
      'next_request',NULL,'last_error',NULL,'image_prompt',NULL,'terminal_result',v_next->'result');
    v_status := 'BLOCKED';
  ELSIF v_next->>'stage'='IMAGE_PROMPT' THEN
    INSERT INTO public.lf_operation_execution_steps
      (execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
    VALUES (v_row.execution_id,80,'image_prompt','STEP_ACCEPTED','github-actions-run:'||(p_caller->>'run_id'),
      jsonb_build_object('stage','IMAGE_PROMPT','result',v_next->'result'),
      'Prompt final verificado; el render lo hace GPT con su generador nativo.',v_row.execution_id);
    v_new_cp := jsonb_build_object('state',v_new_state,'next_stage',NULL,'next_attempt',NULL,
      'next_request',NULL,'last_error',NULL,'image_prompt',v_next->'result');
    IF v_recovery THEN
      -- R03/R04 remain unimplemented: an approved prompt is NOT an image.
      v_new_cp := v_new_cp || jsonb_build_object('next_stage','IMAGE_GENERATION','next_request',v_next->'result');
      v_status := 'IN_PROGRESS';
    ELSE
      v_status := 'COMPLETED';
    END IF;
  ELSE
    v_new_cp := jsonb_build_object('state',v_new_state,'next_stage',v_next->>'stage',
      'next_attempt',coalesce(v_next->'attempt','null'::jsonb),'next_request',v_next->'request',
      'last_error',NULL,'image_prompt',NULL);
  END IF;

  UPDATE public.lf_operation_execution
  SET checkpoint_seq=v_row.checkpoint_seq+1, checkpoint_payload=v_new_cp, status=v_status,
      completed_at=CASE WHEN v_status IN ('COMPLETED','BLOCKED') THEN now() ELSE completed_at END,
      updated_by_execution_id=v_row.execution_id
  WHERE execution_id=v_row.execution_id;

  RETURN jsonb_build_object('outcome','OK','execution_id',v_row.execution_id,'recorded',v_outcome,
    'stage',v_stage,'status',v_status,'checkpoint_seq',v_row.checkpoint_seq+1,
    'next_stage',v_new_cp->>'next_stage','last_error',v_new_cp->'last_error');
END
$fn$;

REVOKE ALL ON FUNCTION public.lf_saly_p5_begin_v1(jsonb,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.lf_saly_p5_state_v1(text,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.lf_saly_p5_step_record_v1(jsonb,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_begin_v1(jsonb,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_state_v1(text,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_step_record_v1(jsonb,jsonb) TO service_role;

       OR coalesce(v_qa_receipt->>'sha256','') !~ '^[0-9a-f]{64}
  IF v_map IS NULL OR v_stage='IMAGE_PROMPT' THEN
    RAISE EXCEPTION 'SALY_P5_STAGE_INVALID' USING errcode='22023';
  END IF;
  IF jsonb_typeof(v_resp) IS DISTINCT FROM 'object' OR jsonb_typeof(p_request->'expected_checkpoint_seq') IS DISTINCT FROM 'number' THEN
    RAISE EXCEPTION 'SALY_P5_STEP_FIELDS_INVALID' USING errcode='22023';
  END IF;
  IF v_outcome='ACCEPTED' THEN
    v_next_map := private.lf_saly_p5_stage_v1(v_next->>'stage');
    IF jsonb_typeof(p_request->'error_code') IS DISTINCT FROM 'null'
       OR (v_next_map IS NULL AND v_next->>'stage' IS DISTINCT FROM 'BLOCKED')
       OR (v_next->>'stage' IN ('IMAGE_PROMPT','BLOCKED') AND jsonb_typeof(v_next->'result') IS DISTINCT FROM 'object')
       OR (v_next->>'stage' NOT IN ('IMAGE_PROMPT','BLOCKED') AND jsonb_typeof(v_next->'request') IS DISTINCT FROM 'object') THEN
      RAISE EXCEPTION 'SALY_P5_ACCEPTED_NEXT_INVALID' USING errcode='22023';
    END IF;
  ELSIF v_outcome='REJECTED' THEN
    IF jsonb_typeof(v_next) IS DISTINCT FROM 'null' OR jsonb_typeof(p_request->'error_code') IS DISTINCT FROM 'string'
       OR length(v_err) NOT BETWEEN 1 AND 500 THEN
      RAISE EXCEPTION 'SALY_P5_REJECTED_FIELDS_INVALID' USING errcode='22023';
    END IF;
  ELSE
    RAISE EXCEPTION 'SALY_P5_OUTCOME_INVALID' USING errcode='22023';
  END IF;

  SELECT * INTO v_row FROM public.lf_operation_execution
  WHERE execution_id=p_request->>'execution_id' AND operation_code='EJECUCION_P5_SALY'
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SALY_P5_EXECUTION_NOT_FOUND' USING errcode='P0002'; END IF;
  IF v_row.status IS DISTINCT FROM 'IN_PROGRESS' THEN
    RAISE EXCEPTION 'SALY_P5_RUN_NOT_IN_PROGRESS:%',v_row.status USING errcode='55000';
  END IF;
  IF v_row.checkpoint_seq IS DISTINCT FROM (p_request->>'expected_checkpoint_seq')::bigint THEN
    RAISE EXCEPTION 'SALY_P5_CHECKPOINT_STALE:%',v_row.checkpoint_seq USING errcode='40001';
  END IF;
  v_cp := v_row.checkpoint_payload;
  v_state := v_cp->'state';
  IF v_cp->>'next_stage' IS DISTINCT FROM v_stage THEN
    RAISE EXCEPTION 'SALY_P5_STAGE_MISMATCH:%',v_cp->>'next_stage' USING errcode='22023';
  END IF;
  IF (v_cp->'next_attempt') IS DISTINCT FROM (p_request->'attempt') THEN
    RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
  END IF;

  v_recovery := v_state->>'schema'='SALY_P5_RUN_STATE_V2_CANDIDATE';
  v_return := v_recovery AND v_stage='LANGUAGE_REVIEW' AND coalesce(v_resp->>'verdict'='RETURN_TO_COPY',false);
  v_n := jsonb_array_length(v_state->'attempts');
  -- Preserve V1 semantics; recovery is a candidate state, never an implicit upgrade.
  IF v_outcome='ACCEPTED' AND v_next->>'stage'='BLOCKED' AND NOT
     (v_recovery AND ((v_return AND jsonb_array_length(v_state->'copy_history')=2
       AND v_next#>>'{result,payload,reason}'='COPY_REVIEW_EXHAUSTED')
       OR (v_stage='SPECIALIZED_REVIEW' AND v_n=3
       AND v_next#>>'{result,payload,reason}'='BLUEPRINT_REVIEW_EXHAUSTED'))) THEN
    RAISE EXCEPTION 'SALY_P5_TERMINAL_TRANSITION_INVALID' USING errcode='22023';
  END IF;
  IF v_outcome='ACCEPTED' AND v_return THEN
    IF v_state->'answers' IS NULL OR (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(v_state->'answers') k) IS DISTINCT FROM ARRAY['copy_response']
       OR v_n<>0 OR jsonb_array_length(v_state->'copy_history')>=3
       OR v_next->>'stage' IS DISTINCT FROM
          (CASE WHEN jsonb_array_length(v_state->'copy_history')=2 THEN 'BLOCKED' ELSE 'COPY' END) THEN
      RAISE EXCEPTION 'SALY_P5_COPY_RETURN_INVALID' USING errcode='22023';
    END IF;
    v_new_state := v_state || jsonb_build_object('copy_history', (v_state->'copy_history')||
      jsonb_build_array(jsonb_build_object('copy_response',v_state#>'{answers,copy_response}',
        'language_review_response',v_resp,'correction',v_state->'copy_correction')),
      'answers','{}'::jsonb,'copy_correction','null'::jsonb);
  ELSIF v_outcome='ACCEPTED' AND v_recovery AND v_stage='COPY' AND jsonb_array_length(v_state->'copy_history')>0 THEN
    IF v_state->'answers' IS DISTINCT FROM '{}'::jsonb OR v_n<>0
       OR jsonb_array_length(v_state->'copy_history')>=3
       OR v_resp->>'schema' IS DISTINCT FROM 'SALY_P5_COPY_CORRECTION_RESPONSE_V1'
       OR v_resp->>'request_sha256' IS DISTINCT FROM v_cp#>>'{next_request,sha256}'
       OR jsonb_typeof(v_resp->'copy_response') IS DISTINCT FROM 'object'
       OR v_next->>'stage' IS DISTINCT FROM 'LANGUAGE_REVIEW' THEN
      RAISE EXCEPTION 'SALY_P5_COPY_CORRECTION_INVALID' USING errcode='22023';
    END IF;
    v_new_state := v_state || jsonb_build_object('answers',jsonb_build_object('copy_response',v_resp->'copy_response'),
      'copy_correction',v_resp);
  ELSIF v_stage='ART_BLUEPRINT' THEN
    IF (p_request->>'attempt')::int IS DISTINCT FROM v_n+1 THEN
      RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
    END IF;
    v_new_state := jsonb_set(v_state,'{attempts}',(v_state->'attempts')||jsonb_build_array(jsonb_build_object('art_response',v_resp)));
  ELSIF v_stage='SPECIALIZED_REVIEW' THEN
    IF (p_request->>'attempt')::int IS DISTINCT FROM v_n OR v_n=0 OR (v_state->'attempts'->(v_n-1)) ? 'review_response' THEN
      RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
    END IF;
    v_new_state := jsonb_set(v_state,ARRAY['attempts',(v_n-1)::text,'review_response'],v_resp);
  ELSE
    IF jsonb_typeof(p_request->'attempt') IS DISTINCT FROM 'null' OR (v_state->'answers') ? (v_map->>'answer_key') THEN
      RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
    END IF;
    v_new_state := jsonb_set(v_state,ARRAY['answers',v_map->>'answer_key'],v_resp);
  END IF;

  v_entry := jsonb_build_object('attempt',p_request->'attempt','outcome',v_outcome,
    'response_sha256',encode(sha256(convert_to(v_resp::text,'UTF8')),'hex'),
    'error_code',p_request->'error_code','checkpoint_seq',v_row.checkpoint_seq,
    'workflow_run_id',p_caller->>'run_id','workflow_sha',p_caller->>'workflow_sha','recorded_at',now());
  IF v_outcome='REJECTED' THEN
    -- Keep the rejected answer itself, so its cause can be read later.
    v_entry := v_entry || jsonb_build_object('rejected_response',v_resp);
  END IF;

  INSERT INTO public.lf_operation_execution_steps AS s
    (execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
  VALUES (v_row.execution_id,(v_map->>'order')::int,v_map->>'step',
    CASE v_outcome WHEN 'ACCEPTED' THEN 'STEP_ACCEPTED' ELSE 'STEP_REJECTED' END,
    'github-actions-run:'||(p_caller->>'run_id'),
    jsonb_build_object('stage',v_stage,'attempts',jsonb_build_array(v_entry)),
    'Respuesta de GPT validada en GitHub Actions por el control de la etapa.',v_row.execution_id)
  ON CONFLICT (execution_id,step_order) DO UPDATE
    SET status=excluded.status, evidence_ref=excluded.evidence_ref, observed_at=now(),
        evidence_payload=jsonb_set(s.evidence_payload,'{attempts}',coalesce(s.evidence_payload->'attempts','[]'::jsonb)||jsonb_build_array(v_entry)),
        updated_by_execution_id=v_row.execution_id;

  v_status := 'IN_PROGRESS';
  IF v_outcome='REJECTED' THEN
    v_new_cp := v_cp || jsonb_build_object('last_error',jsonb_build_object('stage',v_stage,
      'attempt',p_request->'attempt','code',v_err,'checkpoint_seq',v_row.checkpoint_seq,'recorded_at',now()));
  ELSIF v_next->>'stage'='BLOCKED' THEN
    v_new_cp := jsonb_build_object('state',v_new_state,'next_stage',NULL,'next_attempt',NULL,
      'next_request',NULL,'last_error',NULL,'image_prompt',NULL,'terminal_result',v_next->'result');
    v_status := 'BLOCKED';
  ELSIF v_next->>'stage'='IMAGE_PROMPT' THEN
    INSERT INTO public.lf_operation_execution_steps
      (execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
    VALUES (v_row.execution_id,80,'image_prompt','STEP_ACCEPTED','github-actions-run:'||(p_caller->>'run_id'),
      jsonb_build_object('stage','IMAGE_PROMPT','result',v_next->'result'),
      'Prompt final verificado; el render lo hace GPT con su generador nativo.',v_row.execution_id);
    v_new_cp := jsonb_build_object('state',v_new_state,'next_stage',NULL,'next_attempt',NULL,
      'next_request',NULL,'last_error',NULL,'image_prompt',v_next->'result');
    IF v_recovery THEN
      -- R03/R04 remain unimplemented: an approved prompt is NOT an image.
      v_new_cp := v_new_cp || jsonb_build_object('next_stage','IMAGE_GENERATION','next_request',v_next->'result');
      v_status := 'IN_PROGRESS';
    ELSE
      v_status := 'COMPLETED';
    END IF;
  ELSE
    v_new_cp := jsonb_build_object('state',v_new_state,'next_stage',v_next->>'stage',
      'next_attempt',coalesce(v_next->'attempt','null'::jsonb),'next_request',v_next->'request',
      'last_error',NULL,'image_prompt',NULL);
  END IF;

  UPDATE public.lf_operation_execution
  SET checkpoint_seq=v_row.checkpoint_seq+1, checkpoint_payload=v_new_cp, status=v_status,
      completed_at=CASE WHEN v_status IN ('COMPLETED','BLOCKED') THEN now() ELSE completed_at END,
      updated_by_execution_id=v_row.execution_id
  WHERE execution_id=v_row.execution_id;

  RETURN jsonb_build_object('outcome','OK','execution_id',v_row.execution_id,'recorded',v_outcome,
    'stage',v_stage,'status',v_status,'checkpoint_seq',v_row.checkpoint_seq+1,
    'next_stage',v_new_cp->>'next_stage','last_error',v_new_cp->'last_error');
END
$fn$;

REVOKE ALL ON FUNCTION public.lf_saly_p5_begin_v1(jsonb,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.lf_saly_p5_state_v1(text,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.lf_saly_p5_step_record_v1(jsonb,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_begin_v1(jsonb,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_state_v1(text,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_step_record_v1(jsonb,jsonb) TO service_role;

       OR v_qa->'dispatch_attested' IS DISTINCT FROM 'false'::jsonb
       OR v_qa->'independent_judge_attested' IS DISTINCT FROM 'false'::jsonb
       OR v_qa->'operation_closed' IS DISTINCT FROM 'false'::jsonb
       OR v_qa->'effect_authority' IS DISTINCT FROM 'false'::jsonb
       OR jsonb_typeof(v_qa->'unresolved') IS DISTINCT FROM 'array' THEN
      RAISE EXCEPTION 'SALY_P5_NATIVE_QA_EVIDENCE_INVALID' USING errcode='22023';
    END IF;
    IF v_qa->>'state'='REVIEW_ACCEPTED_CANDIDATE'
       AND v_qa->'unresolved'='[]'::jsonb
       AND v_qa#>'{technical,payload,dimensions_match}'='true'::jsonb THEN
      v_pending := 'EVIDENCE_READBACK';
    ELSIF v_qa->>'state'='CORRECT' AND jsonb_array_length(v_qa->'unresolved')>0 THEN
      v_pending := 'IMAGE_CORRECTION_REQUIRED';
    ELSE
      RAISE EXCEPTION 'SALY_P5_NATIVE_QA_VERDICT_INVALID' USING errcode='22023';
    END IF;
    IF v_next->>'stage' IS DISTINCT FROM v_pending OR v_next->'request' IS DISTINCT FROM v_qa_receipt THEN
      RAISE EXCEPTION 'SALY_P5_NATIVE_QA_NEXT_INVALID' USING errcode='22023';
    END IF;
    v_new_cp := v_cp || jsonb_build_object('image_qa',v_resp,'next_stage',v_pending,
      'next_request',v_qa_receipt,'last_error',NULL);
    UPDATE public.lf_operation_execution SET checkpoint_seq=v_row.checkpoint_seq+1,
      checkpoint_payload=v_new_cp, updated_by_execution_id=v_row.execution_id
    WHERE execution_id=v_row.execution_id;
    RETURN jsonb_build_object('outcome','OK','execution_id',v_row.execution_id,
      'recorded','ACCEPTED','stage',v_stage,'status','IN_PROGRESS',
      'checkpoint_seq',v_row.checkpoint_seq+1,'next_stage',v_pending,'last_error',NULL);
  END IF;
  v_map := private.lf_saly_p5_stage_v1(v_stage);
  IF v_map IS NULL OR v_stage='IMAGE_PROMPT' THEN
    RAISE EXCEPTION 'SALY_P5_STAGE_INVALID' USING errcode='22023';
  END IF;
  IF jsonb_typeof(v_resp) IS DISTINCT FROM 'object' OR jsonb_typeof(p_request->'expected_checkpoint_seq') IS DISTINCT FROM 'number' THEN
    RAISE EXCEPTION 'SALY_P5_STEP_FIELDS_INVALID' USING errcode='22023';
  END IF;
  IF v_outcome='ACCEPTED' THEN
    v_next_map := private.lf_saly_p5_stage_v1(v_next->>'stage');
    IF jsonb_typeof(p_request->'error_code') IS DISTINCT FROM 'null'
       OR (v_next_map IS NULL AND v_next->>'stage' IS DISTINCT FROM 'BLOCKED')
       OR (v_next->>'stage' IN ('IMAGE_PROMPT','BLOCKED') AND jsonb_typeof(v_next->'result') IS DISTINCT FROM 'object')
       OR (v_next->>'stage' NOT IN ('IMAGE_PROMPT','BLOCKED') AND jsonb_typeof(v_next->'request') IS DISTINCT FROM 'object') THEN
      RAISE EXCEPTION 'SALY_P5_ACCEPTED_NEXT_INVALID' USING errcode='22023';
    END IF;
  ELSIF v_outcome='REJECTED' THEN
    IF jsonb_typeof(v_next) IS DISTINCT FROM 'null' OR jsonb_typeof(p_request->'error_code') IS DISTINCT FROM 'string'
       OR length(v_err) NOT BETWEEN 1 AND 500 THEN
      RAISE EXCEPTION 'SALY_P5_REJECTED_FIELDS_INVALID' USING errcode='22023';
    END IF;
  ELSE
    RAISE EXCEPTION 'SALY_P5_OUTCOME_INVALID' USING errcode='22023';
  END IF;

  SELECT * INTO v_row FROM public.lf_operation_execution
  WHERE execution_id=p_request->>'execution_id' AND operation_code='EJECUCION_P5_SALY'
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SALY_P5_EXECUTION_NOT_FOUND' USING errcode='P0002'; END IF;
  IF v_row.status IS DISTINCT FROM 'IN_PROGRESS' THEN
    RAISE EXCEPTION 'SALY_P5_RUN_NOT_IN_PROGRESS:%',v_row.status USING errcode='55000';
  END IF;
  IF v_row.checkpoint_seq IS DISTINCT FROM (p_request->>'expected_checkpoint_seq')::bigint THEN
    RAISE EXCEPTION 'SALY_P5_CHECKPOINT_STALE:%',v_row.checkpoint_seq USING errcode='40001';
  END IF;
  v_cp := v_row.checkpoint_payload;
  v_state := v_cp->'state';
  IF v_cp->>'next_stage' IS DISTINCT FROM v_stage THEN
    RAISE EXCEPTION 'SALY_P5_STAGE_MISMATCH:%',v_cp->>'next_stage' USING errcode='22023';
  END IF;
  IF (v_cp->'next_attempt') IS DISTINCT FROM (p_request->'attempt') THEN
    RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
  END IF;

  v_recovery := v_state->>'schema'='SALY_P5_RUN_STATE_V2_CANDIDATE';
  v_return := v_recovery AND v_stage='LANGUAGE_REVIEW' AND coalesce(v_resp->>'verdict'='RETURN_TO_COPY',false);
  v_n := jsonb_array_length(v_state->'attempts');
  -- Preserve V1 semantics; recovery is a candidate state, never an implicit upgrade.
  IF v_outcome='ACCEPTED' AND v_next->>'stage'='BLOCKED' AND NOT
     (v_recovery AND ((v_return AND jsonb_array_length(v_state->'copy_history')=2
       AND v_next#>>'{result,payload,reason}'='COPY_REVIEW_EXHAUSTED')
       OR (v_stage='SPECIALIZED_REVIEW' AND v_n=3
       AND v_next#>>'{result,payload,reason}'='BLUEPRINT_REVIEW_EXHAUSTED'))) THEN
    RAISE EXCEPTION 'SALY_P5_TERMINAL_TRANSITION_INVALID' USING errcode='22023';
  END IF;
  IF v_outcome='ACCEPTED' AND v_return THEN
    IF v_state->'answers' IS NULL OR (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(v_state->'answers') k) IS DISTINCT FROM ARRAY['copy_response']
       OR v_n<>0 OR jsonb_array_length(v_state->'copy_history')>=3
       OR v_next->>'stage' IS DISTINCT FROM
          (CASE WHEN jsonb_array_length(v_state->'copy_history')=2 THEN 'BLOCKED' ELSE 'COPY' END) THEN
      RAISE EXCEPTION 'SALY_P5_COPY_RETURN_INVALID' USING errcode='22023';
    END IF;
    v_new_state := v_state || jsonb_build_object('copy_history', (v_state->'copy_history')||
      jsonb_build_array(jsonb_build_object('copy_response',v_state#>'{answers,copy_response}',
        'language_review_response',v_resp,'correction',v_state->'copy_correction')),
      'answers','{}'::jsonb,'copy_correction','null'::jsonb);
  ELSIF v_outcome='ACCEPTED' AND v_recovery AND v_stage='COPY' AND jsonb_array_length(v_state->'copy_history')>0 THEN
    IF v_state->'answers' IS DISTINCT FROM '{}'::jsonb OR v_n<>0
       OR jsonb_array_length(v_state->'copy_history')>=3
       OR v_resp->>'schema' IS DISTINCT FROM 'SALY_P5_COPY_CORRECTION_RESPONSE_V1'
       OR v_resp->>'request_sha256' IS DISTINCT FROM v_cp#>>'{next_request,sha256}'
       OR jsonb_typeof(v_resp->'copy_response') IS DISTINCT FROM 'object'
       OR v_next->>'stage' IS DISTINCT FROM 'LANGUAGE_REVIEW' THEN
      RAISE EXCEPTION 'SALY_P5_COPY_CORRECTION_INVALID' USING errcode='22023';
    END IF;
    v_new_state := v_state || jsonb_build_object('answers',jsonb_build_object('copy_response',v_resp->'copy_response'),
      'copy_correction',v_resp);
  ELSIF v_stage='ART_BLUEPRINT' THEN
    IF (p_request->>'attempt')::int IS DISTINCT FROM v_n+1 THEN
      RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
    END IF;
    v_new_state := jsonb_set(v_state,'{attempts}',(v_state->'attempts')||jsonb_build_array(jsonb_build_object('art_response',v_resp)));
  ELSIF v_stage='SPECIALIZED_REVIEW' THEN
    IF (p_request->>'attempt')::int IS DISTINCT FROM v_n OR v_n=0 OR (v_state->'attempts'->(v_n-1)) ? 'review_response' THEN
      RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
    END IF;
    v_new_state := jsonb_set(v_state,ARRAY['attempts',(v_n-1)::text,'review_response'],v_resp);
  ELSE
    IF jsonb_typeof(p_request->'attempt') IS DISTINCT FROM 'null' OR (v_state->'answers') ? (v_map->>'answer_key') THEN
      RAISE EXCEPTION 'SALY_P5_ATTEMPT_MISMATCH' USING errcode='22023';
    END IF;
    v_new_state := jsonb_set(v_state,ARRAY['answers',v_map->>'answer_key'],v_resp);
  END IF;

  v_entry := jsonb_build_object('attempt',p_request->'attempt','outcome',v_outcome,
    'response_sha256',encode(sha256(convert_to(v_resp::text,'UTF8')),'hex'),
    'error_code',p_request->'error_code','checkpoint_seq',v_row.checkpoint_seq,
    'workflow_run_id',p_caller->>'run_id','workflow_sha',p_caller->>'workflow_sha','recorded_at',now());
  IF v_outcome='REJECTED' THEN
    -- Keep the rejected answer itself, so its cause can be read later.
    v_entry := v_entry || jsonb_build_object('rejected_response',v_resp);
  END IF;

  INSERT INTO public.lf_operation_execution_steps AS s
    (execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
  VALUES (v_row.execution_id,(v_map->>'order')::int,v_map->>'step',
    CASE v_outcome WHEN 'ACCEPTED' THEN 'STEP_ACCEPTED' ELSE 'STEP_REJECTED' END,
    'github-actions-run:'||(p_caller->>'run_id'),
    jsonb_build_object('stage',v_stage,'attempts',jsonb_build_array(v_entry)),
    'Respuesta de GPT validada en GitHub Actions por el control de la etapa.',v_row.execution_id)
  ON CONFLICT (execution_id,step_order) DO UPDATE
    SET status=excluded.status, evidence_ref=excluded.evidence_ref, observed_at=now(),
        evidence_payload=jsonb_set(s.evidence_payload,'{attempts}',coalesce(s.evidence_payload->'attempts','[]'::jsonb)||jsonb_build_array(v_entry)),
        updated_by_execution_id=v_row.execution_id;

  v_status := 'IN_PROGRESS';
  IF v_outcome='REJECTED' THEN
    v_new_cp := v_cp || jsonb_build_object('last_error',jsonb_build_object('stage',v_stage,
      'attempt',p_request->'attempt','code',v_err,'checkpoint_seq',v_row.checkpoint_seq,'recorded_at',now()));
  ELSIF v_next->>'stage'='BLOCKED' THEN
    v_new_cp := jsonb_build_object('state',v_new_state,'next_stage',NULL,'next_attempt',NULL,
      'next_request',NULL,'last_error',NULL,'image_prompt',NULL,'terminal_result',v_next->'result');
    v_status := 'BLOCKED';
  ELSIF v_next->>'stage'='IMAGE_PROMPT' THEN
    INSERT INTO public.lf_operation_execution_steps
      (execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
    VALUES (v_row.execution_id,80,'image_prompt','STEP_ACCEPTED','github-actions-run:'||(p_caller->>'run_id'),
      jsonb_build_object('stage','IMAGE_PROMPT','result',v_next->'result'),
      'Prompt final verificado; el render lo hace GPT con su generador nativo.',v_row.execution_id);
    v_new_cp := jsonb_build_object('state',v_new_state,'next_stage',NULL,'next_attempt',NULL,
      'next_request',NULL,'last_error',NULL,'image_prompt',v_next->'result');
    IF v_recovery THEN
      -- R03/R04 remain unimplemented: an approved prompt is NOT an image.
      v_new_cp := v_new_cp || jsonb_build_object('next_stage','IMAGE_GENERATION','next_request',v_next->'result');
      v_status := 'IN_PROGRESS';
    ELSE
      v_status := 'COMPLETED';
    END IF;
  ELSE
    v_new_cp := jsonb_build_object('state',v_new_state,'next_stage',v_next->>'stage',
      'next_attempt',coalesce(v_next->'attempt','null'::jsonb),'next_request',v_next->'request',
      'last_error',NULL,'image_prompt',NULL);
  END IF;

  UPDATE public.lf_operation_execution
  SET checkpoint_seq=v_row.checkpoint_seq+1, checkpoint_payload=v_new_cp, status=v_status,
      completed_at=CASE WHEN v_status IN ('COMPLETED','BLOCKED') THEN now() ELSE completed_at END,
      updated_by_execution_id=v_row.execution_id
  WHERE execution_id=v_row.execution_id;

  RETURN jsonb_build_object('outcome','OK','execution_id',v_row.execution_id,'recorded',v_outcome,
    'stage',v_stage,'status',v_status,'checkpoint_seq',v_row.checkpoint_seq+1,
    'next_stage',v_new_cp->>'next_stage','last_error',v_new_cp->'last_error');
END
$fn$;

REVOKE ALL ON FUNCTION public.lf_saly_p5_begin_v1(jsonb,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.lf_saly_p5_state_v1(text,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.lf_saly_p5_step_record_v1(jsonb,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_begin_v1(jsonb,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_state_v1(text,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.lf_saly_p5_step_record_v1(jsonb,jsonb) TO service_role;
