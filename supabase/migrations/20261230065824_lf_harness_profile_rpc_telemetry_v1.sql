-- PG08, block M/T03: reuse the existing all-operation measurement capture.
-- Additive optional carrier metadata; no new ledger, route, RPC signature, or
-- evidence mutation. Existing native callers and Creator/Train telemetry remain
-- unchanged. Times are pre-dispatch Edge elapsed, not SQL timing; reads count
-- only successful authenticated REST GET responses observed in that interval.
DO $preimage$
DECLARE v_md5 text;
BEGIN
 SELECT md5(p.prosrc) INTO v_md5 FROM pg_catalog.pg_proc p
 WHERE p.oid=to_regprocedure('private.lf_step_telemetry_capture_v1(text,text,integer,text,text,timestamptz,jsonb,text,text,timestamptz)');
 IF v_md5 IS NULL OR v_md5 NOT IN ('8cbf7213e97f5935d2a2accc4bc7d6a4','e6a3673fb0cfb6c956c04ed906765365') THEN
  RAISE EXCEPTION 'LF_PG08_CAPTURE_PREIMAGE_DRIFT';
 END IF;
END $preimage$;
CREATE OR REPLACE FUNCTION private.lf_step_telemetry_capture_v1(p_execution_id text, p_step_id text, p_step_order integer,
 p_tg_op text, p_status text, p_observed_at timestamptz, p_evidence jsonb, p_operation_code text, p_target_code text, p_t0 timestamptz)
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' AS $function$
DECLARE
 v_tel jsonb; v_parts jsonb := '{}'::jsonb; v_invalid jsonb := '[]'::jsonb; v_m record; v_ok boolean;
 v_w jsonb; v_j jsonb; v_t jsonb; v_reported boolean; v_clean text; v_ret text; v_outcome text; v_prev timestamptz; v_attempt integer;
 v_findings jsonb := '[]'::jsonb;
 v_headers jsonb; v_transport jsonb; v_receipt text; v_rpc text; v_expected_repo text;
 v_edge_ms numeric; v_edge_reads numeric;
BEGIN
 v_tel := CASE WHEN jsonb_typeof(p_evidence->'harness_telemetry')='object' THEN p_evidence->'harness_telemetry' END;
 -- The existing verified Edge service RPC supplies measurement-only metadata in
 -- transport headers. Never mutate p_evidence or any judged artifact. One exact
 -- target checkpoint per RPC prevents multiple step writes counting the same
 -- observation. Unknown, foreign or invalid metadata is deliberately ignored.
 IF p_operation_code = 'EJECUCION_PERFIL_LF' AND p_step_id IN
     ('context_admission','execute_profile','semantic_judge','report_output') THEN
  BEGIN
   v_headers := nullif(current_setting('request.headers',true),'')::jsonb;
   IF (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'role')='service_role'
      AND (v_headers->>'x-lf-oidc-run') ~ '^[1-9][0-9]{4,19}$'
      AND (v_headers->>'x-lf-rpc-sha256') ~ '^[0-9a-f]{64}$'
      AND octet_length(v_headers->>'x-lf-harness-telemetry') <= 1024 THEN
    v_transport := (v_headers->>'x-lf-harness-telemetry')::jsonb;
    v_rpc := CASE p_step_id
      WHEN 'context_admission' THEN 'lf_profile_native_bridge_prepare_v1'
      WHEN 'execute_profile' THEN 'lf_profile_native_bridge_record_output_v1'
      WHEN 'semantic_judge' THEN 'lf_profile_native_bridge_record_semantic_v1'
      WHEN 'report_output' THEN 'lf_profile_native_bridge_record_report_v1' END;
    IF jsonb_typeof(v_transport)='object'
       AND v_transport - ARRAY['execution_id','step_id','rpc','edge_reads','edge_ms'] = '{}'::jsonb
       AND v_transport->>'execution_id'=p_execution_id
       AND v_transport->>'step_id'=p_step_id
       AND v_transport->>'rpc'=v_rpc
       AND jsonb_typeof(v_transport->'edge_reads')='number'
       AND jsonb_typeof(v_transport->'edge_ms')='number' THEN
     v_edge_ms := (v_transport->>'edge_ms')::numeric;
     v_edge_reads := (v_transport->>'edge_reads')::numeric;
     IF v_edge_ms BETWEEN 0 AND 2147483647 AND trunc(v_edge_ms)=v_edge_ms
        AND v_edge_reads BETWEEN 0 AND 2147483647 AND trunc(v_edge_reads)=v_edge_reads THEN
      SELECT e.target_repo INTO v_expected_repo FROM public.lf_operation_execution e
       WHERE e.execution_id=p_execution_id;
      v_receipt := p_execution_id||'|'||p_step_id||'|'||
        (v_headers->>'x-lf-oidc-run')||'|'||(v_headers->>'x-lf-rpc-sha256');
      IF (v_headers->>'x-lf-oidc-repository')=v_expected_repo
         AND current_setting('lf.harness_profile_rpc_telemetry_seen',true) IS DISTINCT FROM v_receipt THEN
       v_tel := coalesce(v_tel,'{}'::jsonb)||jsonb_build_object('transport',
          (CASE WHEN jsonb_typeof(v_tel->'transport')='object' THEN v_tel->'transport' ELSE '{}'::jsonb END)
          ||jsonb_build_object('edge_reads',v_edge_reads::integer,'edge_ms',v_edge_ms::integer));
       -- Transaction-local duplicate suppression; the append-only step ledger
       -- still records real retries, and identical/no-op updates remain ignored.
       PERFORM set_config('lf.harness_profile_rpc_telemetry_seen',v_receipt,true);
      END IF;
     END IF;
    END IF;
   END IF;
  EXCEPTION WHEN OTHERS THEN NULL; -- measurement never prevents canonical recording
  END;
 END IF;

 FOR v_m IN
  SELECT 'worker' AS part, key, value FROM jsonb_each(CASE WHEN jsonb_typeof(v_tel->'worker')='object' THEN v_tel->'worker' ELSE '{}'::jsonb END)
   WHERE key IN ('tokens_in','tokens_out','model_calls','ms')
  UNION ALL
  SELECT 'judge', key, value FROM jsonb_each(CASE WHEN jsonb_typeof(v_tel->'judge')='object' THEN v_tel->'judge' ELSE '{}'::jsonb END)
   WHERE key IN ('tokens_in','tokens_out','model_calls','ms')
  UNION ALL
  SELECT 'transport', key, value FROM jsonb_each(CASE WHEN jsonb_typeof(v_tel->'transport')='object' THEN v_tel->'transport' ELSE '{}'::jsonb END)
   WHERE key IN ('request_body_bytes','edge_ms','edge_reads')
 LOOP
  IF v_m.value = 'null'::jsonb THEN CONTINUE; END IF;
  v_ok := jsonb_typeof(v_m.value)='number' AND (v_m.value #>> '{}')::numeric BETWEEN 0 AND 2147483647
   AND trunc((v_m.value #>> '{}')::numeric)=(v_m.value #>> '{}')::numeric;
  IF v_ok THEN
   v_parts := jsonb_set(v_parts, ARRAY[v_m.part], coalesce(v_parts->v_m.part,'{}'::jsonb)
     || jsonb_build_object(v_m.key,(v_m.value #>> '{}')::numeric::integer));
  ELSE v_invalid := v_invalid || to_jsonb(v_m.part||'.'||v_m.key); END IF;
 END LOOP;
 v_w := coalesce(v_parts->'worker','{}'::jsonb); v_j := coalesce(v_parts->'judge','{}'::jsonb); v_t := coalesce(v_parts->'transport','{}'::jsonb);
 v_reported := v_w ?| ARRAY['tokens_in','tokens_out'] OR v_j ?| ARRAY['tokens_in','tokens_out'];
 IF jsonb_array_length(v_invalid) > 0 THEN
  v_findings := jsonb_build_array(jsonb_build_object('code','HARNESS_TELEMETRY_INVALID_FIELDS','fields',v_invalid,
   'how','Send whole numbers from 0 to 2147483647 (or null when unknown) in harness_telemetry.worker, .judge and .transport; the attempt was recorded and those fields were left NULL.'));
 END IF;
 SELECT b.clean_result_value, b.return_result_value INTO v_clean, v_ret FROM public.lf_operation_step_judge_bindings b
  WHERE b.operation_code = p_operation_code AND b.step_id = p_step_id AND b.status = 'ACTIVE_ENFORCEMENT';
 v_outcome := CASE WHEN p_status = v_clean THEN 'CLEAN'
  WHEN p_status = v_ret OR upper(p_status) LIKE 'RETURN%' THEN 'RETURN'
  WHEN upper(p_status) LIKE 'BLOCK%' THEN 'BLOCKED' WHEN upper(p_status) LIKE 'FAIL%' THEN 'FAIL' ELSE 'OTHER' END;
 SELECT count(*) + 1 INTO v_attempt
  FROM private.lf_operation_step_telemetry_v1 t WHERE t.execution_id = p_execution_id AND t.step_id = p_step_id;
 SELECT max(t.step_observed_at) INTO v_prev FROM private.lf_operation_step_telemetry_v1 t WHERE t.execution_id = p_execution_id;
 INSERT INTO private.lf_operation_step_telemetry_v1 (execution_id, step_id, step_order, attempt_no, tg_op, step_status, step_observed_at,
  operation_code, target_code, outcome, evidence_bytes, context_bytes_in, context_reads, edge_ms,
  tokens_in, tokens_out, model_calls, worker_ms, judge_tokens_in, judge_tokens_out, judge_model_calls, judge_ms,
  tokens_source, telemetry_source, wall_ms_since_previous_attempt, harness_overhead_ms, telemetry_findings)
 VALUES (p_execution_id, p_step_id, p_step_order, v_attempt, p_tg_op, p_status, p_observed_at,
  p_operation_code, p_target_code, v_outcome, octet_length(coalesce(p_evidence,'{}'::jsonb)::text),
  (v_t->>'request_body_bytes')::integer, (v_t->>'edge_reads')::integer, (v_t->>'edge_ms')::integer,
  (v_w->>'tokens_in')::integer, (v_w->>'tokens_out')::integer, (v_w->>'model_calls')::integer, (v_w->>'ms')::integer,
  (v_j->>'tokens_in')::integer, (v_j->>'tokens_out')::integer, (v_j->>'model_calls')::integer, (v_j->>'ms')::integer,
  CASE WHEN v_reported THEN 'AGENT_REPORTED' END,
  CASE WHEN v_reported THEN 'HARNESS_OBSERVED_AND_AGENT_REPORTED' ELSE 'HARNESS_OBSERVED' END,
  CASE WHEN v_prev IS NOT NULL THEN round((extract(epoch FROM p_observed_at - v_prev) * 1000)::numeric, 3) END,
  round((extract(epoch FROM clock_timestamp() - p_t0) * 1000)::numeric, 3), v_findings);
END $function$;
REVOKE ALL ON FUNCTION private.lf_step_telemetry_capture_v1(text,text,integer,text,text,timestamptz,jsonb,text,text,timestamptz) FROM PUBLIC, anon, authenticated;
