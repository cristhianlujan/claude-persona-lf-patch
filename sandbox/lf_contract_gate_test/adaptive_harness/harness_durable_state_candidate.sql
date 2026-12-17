-- Sandbox-only replacement of the existing read-only state projection. No new writer or grants.
CREATE OR REPLACE FUNCTION public.lf_harness_execution_state_v1(p_execution_id text) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public, private AS $fn$
DECLARE ex public.lf_operation_execution%ROWTYPE; v_closed text; v_cursor text; v_state text; v_last private.lf_harness_step_refusals_v1%ROWTYPE; v_prev private.lf_harness_step_refusals_v1%ROWTYPE; v_contract text;
 v_attempts integer; v_last_attempt bigint; v_head text; v_leased boolean; v_clean integer; v_total integer; v_stall jsonb;
 v_pin private.lf_execution_pins_v1; v_decision jsonb; v_canonical_cursor jsonb; v_basis text := 'LEGACY_STATE_MAP';
BEGIN
 SELECT * INTO ex FROM public.lf_operation_execution WHERE execution_id = p_execution_id;
 IF ex.execution_id IS NULL THEN RETURN jsonb_build_object('schema_version','LF_HARNESS_EXECUTION_STATE_V1','execution_id',p_execution_id,'state','NOT_FOUND','resumable',false); END IF;
 SELECT m.closed_state INTO v_closed FROM private.lf_harness_execution_status_map_v1 m WHERE m.operation_code = ex.operation_code AND m.status = ex.status;
 v_pin := private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION');
 -- The registered legacy status map remains authoritative for legacy rows.
 -- A canonical execution, or an operation without a legacy map, uses the
 -- existing generic continuity decision. This projection never grants writes.
 IF v_pin.seq IS NOT NULL OR v_closed IS NULL THEN
  v_basis := 'CANONICAL_EXECUTION_PINS';
  v_decision := public.lf_execution_continuation_decide_v1(p_execution_id);
  v_closed := coalesce(v_closed,CASE WHEN v_decision->>'decision' IN ('SAME_EXECUTION','ADMIT_REQUIRED','SUCCESSOR_REQUIRED') THEN 'ACTIVE' ELSE 'UNMAPPED' END);
 END IF;
 v_closed := coalesce(v_closed, 'UNMAPPED');
 v_leased := ex.lease_owner IS NOT NULL AND ex.lease_expires_at > clock_timestamp();
 SELECT count(*), max(attempt_id),
   encode(sha256(convert_to(coalesce(string_agg(concat_ws(':', attempt_id, step_id, step_status, build_sha256, artifact_sha256, evaluation_sha256), '|' ORDER BY attempt_id), ''), 'UTF8')), 'hex')
   INTO v_attempts, v_last_attempt, v_head FROM private.lf_operation_step_attempts_v1 WHERE execution_id = p_execution_id;
 IF v_basis='CANONICAL_EXECUTION_PINS' THEN
  v_canonical_cursor:=private.lf_execution_cursor_v1(p_execution_id);
  v_total:=(v_canonical_cursor->>'required')::int;
  v_clean:=v_total-(v_canonical_cursor->>'pending')::int;
  v_cursor:=v_canonical_cursor->>'next_step';
 ELSE
 SELECT count(*) FILTER (WHERE s.status = 'STEP_CLEAN_PASS'), count(*) INTO v_clean, v_total
   FROM public.lf_operation_step_contracts c LEFT JOIN public.lf_operation_execution_steps s ON s.execution_id = p_execution_id AND s.step_id = c.step_id
   WHERE c.operation_code = ex.operation_code AND c.status = 'ACTIVE' AND c.execution_order IS NOT NULL;
 SELECT c.step_id INTO v_cursor FROM public.lf_operation_step_contracts c
   WHERE c.operation_code = ex.operation_code AND c.status = 'ACTIVE' AND c.execution_order IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps s WHERE s.execution_id = p_execution_id AND s.step_id = c.step_id AND s.status = 'STEP_CLEAN_PASS')
   ORDER BY c.execution_order, c.step_order LIMIT 1;
 END IF;
 IF v_closed <> 'ACTIVE' THEN v_state := v_closed;
 ELSIF v_basis='CANONICAL_EXECUTION_PINS' AND v_decision->>'decision' IS DISTINCT FROM 'SAME_EXECUTION' THEN
  v_state:=CASE v_decision->>'decision' WHEN 'ADMIT_REQUIRED' THEN 'ADMIT_REQUIRED'
   WHEN 'SUCCESSOR_REQUIRED' THEN 'SUCCESSOR_REQUIRED' ELSE 'CONTINUATION_UNAVAILABLE' END;
 ELSIF v_total = 0 THEN v_state := 'CURSOR_UNRESOLVED';
 ELSIF v_cursor IS NULL THEN v_state := 'ALL_STEPS_CLEAN';
 ELSE
  -- Refusals still use the existing durable recorder's effective contract hash.
  -- A projection does not declare a new recorder or grant access to one.
  v_contract := private.lf_harness_step_contract_sha256_v1(ex, v_cursor);
  -- Stall (informational): the recorder refused the cursor step twice in a row with the same block under the same
  -- effective contract and judge. It never closes the step: a materially different output, a corrected judgement or
  -- a contract/judge change is still admitted; only the exact repetition of a refused submission is stopped.
  SELECT * INTO v_last FROM private.lf_harness_step_refusals_v1 r WHERE r.execution_id = p_execution_id AND r.step_id = v_cursor AND r.refused_by = 'RECORDER' ORDER BY refusal_id DESC LIMIT 1;
  SELECT * INTO v_prev FROM private.lf_harness_step_refusals_v1 r WHERE r.execution_id = p_execution_id AND r.step_id = v_cursor AND r.refused_by = 'RECORDER' AND r.refusal_id < v_last.refusal_id ORDER BY refusal_id DESC LIMIT 1;
  IF v_last.refusal_id IS NOT NULL AND v_prev.refusal_id IS NOT NULL
     AND v_last.block_sha256 = v_prev.block_sha256 AND v_last.step_contract_sha256 = v_contract AND v_prev.step_contract_sha256 = v_contract THEN
   v_state := 'STALLED_NO_PROGRESS';
   v_stall := jsonb_build_object('repeated_block_code', v_last.code, 'admits', '["MATERIALLY_DIFFERENT_OUTPUT","JUDGMENT_CORRECTION","CONTRACT_OR_JUDGE_CHANGE"]'::jsonb,
    'stops', '["EXACT_REPEAT_OF_REFUSED_SUBMISSION"]'::jsonb);
  ELSIF EXISTS (SELECT 1 FROM private.lf_harness_step_refusals_v1 r WHERE r.execution_id = p_execution_id AND r.step_id = v_cursor) OR EXISTS (SELECT 1 FROM public.lf_operation_execution_steps s WHERE s.execution_id = p_execution_id AND s.step_id = v_cursor) THEN
   v_state := 'AWAITING_SELF_REPAIR';
  ELSE v_state := 'READY'; END IF;
 END IF;
 RETURN jsonb_strip_nulls(jsonb_build_object('schema_version','LF_HARNESS_EXECUTION_STATE_V1','execution_id',p_execution_id,'operation_code',ex.operation_code,
  'status',ex.status,'closed_state',v_closed,'state',v_state,'cursor_step',v_cursor,'steps_clean',v_clean,'steps_total',v_total,
  'resumable', v_state IN ('READY','AWAITING_SELF_REPAIR','STALLED_NO_PROGRESS') AND NOT v_leased,
  'stall', v_stall, 'state_basis',v_basis,'continuation',v_decision,'effect_authority',false,
  'lease', jsonb_build_object('held',v_leased,'owner',CASE WHEN v_leased THEN ex.lease_owner END,'fence',ex.lease_fence,'expires_at',CASE WHEN v_leased THEN ex.lease_expires_at END),
  'ledger', jsonb_build_object('attempts',v_attempts,'last_attempt_id',v_last_attempt,'head_sha256',v_head),
  'last_refusal', (SELECT jsonb_build_object('refusal_id',r.refusal_id,'step_id',r.step_id,'refused_by',r.refused_by,'code',r.code,'refused_at',r.refused_at)
     FROM private.lf_harness_step_refusals_v1 r WHERE r.execution_id = p_execution_id ORDER BY r.refusal_id DESC LIMIT 1)));
END $fn$;
