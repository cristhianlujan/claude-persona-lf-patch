-- Medición honesta para todas las operaciones del Harness (bloque M, tramo T03).
-- Operations outside private.lf_harness_shadow_scope_v1 get measurement only, in a separate
-- append-only table. The scope table, the reuse ledger, recovery plans and failure guidance
-- are untouched: adding scope rows would have changed recovery plans for executions without
-- pins, so measurement is decoupled from reuse instead. Capture never blocks a step write.

CREATE TABLE IF NOT EXISTS private.lf_operation_step_telemetry_v1 (
 telemetry_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 execution_id text NOT NULL,
 step_id text NOT NULL,
 step_order integer,
 attempt_no integer NOT NULL,
 tg_op text NOT NULL CHECK (tg_op IN ('INSERT','UPDATE')),
 step_status text NOT NULL,
 step_observed_at timestamptz,
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 operation_code text NOT NULL,
 target_code text,
 outcome text NOT NULL CHECK (outcome IN ('CLEAN','RETURN','BLOCKED','FAIL','OTHER')),
 evidence_bytes integer CHECK (evidence_bytes >= 0),
 context_bytes_in integer CHECK (context_bytes_in >= 0),
 context_reads integer CHECK (context_reads >= 0),
 edge_ms integer CHECK (edge_ms >= 0),
 tokens_in integer, tokens_out integer, model_calls integer, worker_ms integer,
 judge_tokens_in integer, judge_tokens_out integer, judge_model_calls integer, judge_ms integer,
 tokens_source text CHECK (tokens_source IN ('AGENT_REPORTED','PROVIDER_USAGE')),
 telemetry_source text NOT NULL CHECK (telemetry_source IN ('HARNESS_OBSERVED','HARNESS_OBSERVED_AND_AGENT_REPORTED','MEASURED')),
 wall_ms_since_previous_attempt numeric,
 harness_overhead_ms numeric NOT NULL,
 telemetry_findings jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(telemetry_findings)='array')
);
CREATE INDEX IF NOT EXISTS lf_operation_step_telemetry_v1_exec_idx ON private.lf_operation_step_telemetry_v1 (execution_id, step_id);
CREATE INDEX IF NOT EXISTS lf_operation_step_telemetry_v1_op_idx ON private.lf_operation_step_telemetry_v1 (operation_code, recorded_at);
ALTER TABLE private.lf_operation_step_telemetry_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.lf_operation_step_telemetry_v1 FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_lf_operation_step_telemetry_v1_append_only ON private.lf_operation_step_telemetry_v1;
CREATE TRIGGER trg_lf_operation_step_telemetry_v1_append_only BEFORE DELETE OR UPDATE ON private.lf_operation_step_telemetry_v1
 FOR EACH ROW EXECUTE FUNCTION private.fn_lf_harness_append_only_guard_v1();
DROP TRIGGER IF EXISTS trg_lf_operation_step_telemetry_v1_no_truncate ON private.lf_operation_step_telemetry_v1;
CREATE TRIGGER trg_lf_operation_step_telemetry_v1_no_truncate BEFORE TRUNCATE ON private.lf_operation_step_telemetry_v1
 FOR EACH STATEMENT EXECUTE FUNCTION private.fn_lf_harness_append_only_guard_v1();
COMMENT ON TABLE private.lf_operation_step_telemetry_v1 IS
 'Measurement-only attempts for operations outside the reuse scope. Same honest vocabulary as lf_operation_step_attempts_v1: Harness-observed bytes, reads and times; tokens only when reported (AGENT_REPORTED), never estimated.';

CREATE OR REPLACE FUNCTION private.lf_step_telemetry_capture_v1(p_execution_id text, p_step_id text, p_step_order integer,
 p_tg_op text, p_status text, p_observed_at timestamptz, p_evidence jsonb, p_operation_code text, p_target_code text, p_t0 timestamptz)
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' AS $function$
DECLARE
 v_tel jsonb; v_parts jsonb := '{}'::jsonb; v_invalid jsonb := '[]'::jsonb; v_m record; v_ok boolean;
 v_w jsonb; v_j jsonb; v_t jsonb; v_reported boolean; v_clean text; v_ret text; v_outcome text; v_prev timestamptz; v_attempt integer;
 v_findings jsonb := '[]'::jsonb;
BEGIN
 v_tel := CASE WHEN jsonb_typeof(p_evidence->'harness_telemetry')='object' THEN p_evidence->'harness_telemetry' END;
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

CREATE OR REPLACE FUNCTION private.fn_lf_step_attempt_shadow_capture_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 t0 timestamptz := clock_timestamp();
 v_exec public.lf_operation_execution%ROWTYPE;
 v_scope private.lf_harness_shadow_scope_v1%ROWTYPE;
 v_id jsonb; v_attempt_no integer; v_binding jsonb;
 v_artifact_jcs text; v_artifact_sha text; v_eval_sha text; v_build_sha text; v_complete boolean; v_verifiable boolean;
 v_outcome text; v_decision text; v_reason text; v_from bigint; v_from_artifact text; v_effect_key text; v_effect_repeat bigint;
 v_claim jsonb; v_tel jsonb; v_wtel jsonb; v_jtel jsonb; v_source text; v_prev timestamptz; v_findings jsonb; v_tokens_out integer; v_model_calls integer;
 v_metric record; v_worker_clean jsonb := '{}'::jsonb; v_judge_clean jsonb := '{}'::jsonb;
 v_invalid_metrics jsonb := '[]'::jsonb; v_legacy_judge_ms integer; v_metric_valid boolean;
 v_transport_clean jsonb := '{}'::jsonb; v_tokens_reported boolean;
BEGIN
 IF TG_OP = 'UPDATE' AND NEW.status IS NOT DISTINCT FROM OLD.status
    AND NEW.evidence_payload IS NOT DISTINCT FROM OLD.evidence_payload THEN
  RETURN NULL;
 END IF;
 BEGIN
  SELECT * INTO v_exec FROM public.lf_operation_execution WHERE execution_id = NEW.execution_id;
  SELECT * INTO v_scope FROM private.lf_harness_shadow_scope_v1 WHERE operation_code = v_exec.operation_code AND enabled;
  IF NOT FOUND THEN
   -- Outside the reuse scope: measurement only, in its own table. Reuse, recovery
   -- and failure guidance keep reading the ledger and the scope exactly as before.
   PERFORM private.lf_step_telemetry_capture_v1(NEW.execution_id, NEW.step_id, NEW.step_order, TG_OP, NEW.status,
     NEW.observed_at, NEW.evidence_payload, v_exec.operation_code, v_exec.target_code, t0);
   RETURN NULL;
  END IF;

  SELECT count(*) + 1 INTO v_attempt_no FROM private.lf_operation_step_attempts_v1 a
   WHERE a.execution_id = NEW.execution_id AND a.step_id = NEW.step_id;
  v_id := private.lf_harness_build_identity_v1(v_exec, v_scope, NEW.step_id, NEW.evidence_payload);
  v_build_sha := v_id->>'build_sha256'; v_complete := (v_id->>'complete')::boolean; v_verifiable := (v_id->>'identity_verifiable')::boolean;
  SELECT to_jsonb(b) INTO v_binding FROM public.lf_operation_step_judge_bindings b
   WHERE b.operation_code = v_exec.operation_code AND b.step_id = NEW.step_id AND b.status = 'ACTIVE_ENFORCEMENT';

  v_artifact_jcs := private.lf_canonical_json_jcs_v1(
   private.lf_harness_artifact_v1(NEW.evidence_payload, NEW.execution_id, v_scope.normalization_version));
  v_artifact_sha := encode(extensions.digest(convert_to(v_artifact_jcs,'UTF8'),'sha256'),'hex');

  v_eval_sha := private.lf_canonical_sha256_v1(jsonb_build_object(
   'artifact_sha256', v_artifact_sha,
   'judge', jsonb_build_object('judge_code', v_id #> '{judge,judge_code}', 'judge_sha', v_id #> '{judge,judge_sha}',
     'pass_if', v_id #> '{judge,pass_if}', 'fail_if', v_id #> '{judge,fail_if}', 'result_values', v_id #> '{judge,result_values}'),
   'binding', jsonb_build_object('clean', v_binding->'clean_result_value', 'blocked', v_binding->'blocked_result_value',
     'return', v_binding->'return_result_value', 'required_evidence_keys', v_binding->'required_evidence_keys'),
   'rubric', jsonb_build_object('pass_condition', v_id #> '{contract,pass_condition}', 'block_condition', v_id #> '{contract,block_condition}',
     'fail_condition', v_id #> '{contract,fail_condition}'),
   'normalization_version', v_scope.normalization_version));

  v_outcome := CASE WHEN NEW.status = v_binding->>'clean_result_value' THEN 'CLEAN'
   WHEN NEW.status = v_binding->>'return_result_value' OR upper(NEW.status) LIKE 'RETURN%' THEN 'RETURN'
   WHEN upper(NEW.status) LIKE 'BLOCK%' THEN 'BLOCKED' WHEN upper(NEW.status) LIKE 'FAIL%' THEN 'FAIL' ELSE 'OTHER' END;

  v_claim := NEW.evidence_payload->'harness_reuse';
  v_decision := 'FULL_BUILD_AND_JUDGE';
  IF v_id->>'effect_class' = 'EFFECT' THEN
   v_reason := 'EFFECT_NEVER_TRANSFERRED';
   v_effect_key := private.lf_canonical_sha256_v1(jsonb_build_object('operation_code', v_exec.operation_code,
     'target_code', v_exec.target_code, 'step_id', NEW.step_id, 'build_sha256', v_build_sha));
   SELECT a.attempt_id INTO v_effect_repeat FROM private.lf_operation_step_attempts_v1 a
    WHERE a.effect_idempotency_key = v_effect_key AND a.outcome = 'CLEAN' ORDER BY a.attempt_id DESC LIMIT 1;
  ELSIF v_id->>'effect_class' = 'AUTHORIZATION' THEN v_reason := 'AUTHORIZATION_NEVER_TRANSFERRED';
  ELSIF v_id->>'effect_class' = 'DETERMINISTIC_READ' THEN v_reason := 'DETERMINISTIC_READ_ALWAYS_RERUN';
  ELSIF (v_id->>'never_reuse')::boolean THEN v_reason := 'STEP_NEVER_REUSED';
  ELSIF NOT v_verifiable THEN v_reason := 'REVISION_IDENTITY_UNVERIFIABLE';
  ELSIF NOT v_complete THEN v_reason := 'BUILD_INPUTS_UNRESOLVED';
  ELSIF EXISTS (SELECT 1 FROM jsonb_array_elements(v_id->'facets') f WHERE (f->>'always_rerun')::boolean) THEN v_reason := 'FACET_RERUN_REQUIRED';
  ELSE
   SELECT a.attempt_id, a.artifact_sha256 INTO v_from, v_from_artifact FROM private.lf_operation_step_attempts_v1 a
    WHERE a.operation_code = v_exec.operation_code AND a.target_code = v_exec.target_code AND a.step_id = NEW.step_id
      AND a.build_sha256 = v_build_sha AND a.build_inputs_complete AND a.identity_verifiable AND a.outcome = 'CLEAN'
      AND a.execution_id <> NEW.execution_id
      AND NOT EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 l
        WHERE l.execution_id = a.execution_id AND l.step_id = a.step_id AND l.attempt_id > a.attempt_id)
    ORDER BY a.attempt_id DESC LIMIT 1;
   IF v_scope.mode='REUSE_GOVERNED' THEN
    -- Use the same authorized source selection for accounting; do not infer
    -- a reuse from another target or from an incompatible historical attempt.
    v_from:=NULL; v_from_artifact:=NULL;
    SELECT (c#>>'{claim,source_attempt_id}')::bigint,c#>>'{claim,artifact_sha256}' INTO v_from,v_from_artifact
    FROM (SELECT private.lf_harness_reuse_candidate_core_v1(NEW.execution_id,NEW.step_id) c) r
    WHERE c->>'status'='CANDIDATE';
   END IF;
   IF v_claim IS NOT NULL AND v_from IS NOT NULL AND (v_claim->>'source_attempt_id')::bigint = v_from AND v_from_artifact = v_artifact_sha THEN
    v_decision := 'REUSE_ARTIFACT_REJUDGE'; v_reason := 'ARTIFACT_REUSED_JUDGE_RERUN';
   ELSIF v_from IS NOT NULL THEN v_decision := 'WOULD_REUSE_SHADOW'; v_reason := 'SAME_BUILD_IDENTITY_JUDGE_STILL_REQUIRED';
   ELSE v_reason := 'NO_PRIOR_CLEAN_BUILD_WITH_SAME_IDENTITY'; END IF;
  END IF;

  -- Worker (build) and judge (evaluation) consumption are kept apart. Flat legacy keys count as worker.
  v_tel := CASE WHEN jsonb_typeof(NEW.evidence_payload->'harness_telemetry') = 'object' THEN NEW.evidence_payload->'harness_telemetry' END;
  v_wtel := CASE WHEN jsonb_typeof(v_tel->'worker') = 'object' THEN v_tel->'worker' ELSE v_tel END;
  v_jtel := CASE WHEN jsonb_typeof(v_tel->'judge') = 'object' THEN v_tel->'judge' END;
  -- Telemetry must never erase the attempt. Only finite, non-negative integer
  -- counters in the actual ledger column range may be cast. Null means unknown.
  -- Honest provenance: the Harness measures bytes, reads and times it observes itself;
  -- tokens exist only when someone reports them and are labeled AGENT_REPORTED.
  -- MEASURED is reserved for provider usage, which the native route does not expose.
  FOR v_metric IN
    SELECT 'worker' AS part, key, value FROM jsonb_each(coalesce(v_wtel,'{}'::jsonb))
      WHERE key IN ('tokens_in','tokens_out','model_calls','ms','worker_ms')
    UNION ALL
    SELECT 'judge', key, value FROM jsonb_each(coalesce(v_jtel,'{}'::jsonb))
      WHERE key IN ('tokens_in','tokens_out','model_calls','ms')
    UNION ALL
    SELECT 'legacy','judge_ms',v_tel->'judge_ms' WHERE v_tel ? 'judge_ms'
    UNION ALL
    SELECT 'transport', key, value FROM jsonb_each(CASE WHEN jsonb_typeof(v_tel->'transport')='object' THEN v_tel->'transport' ELSE '{}'::jsonb END)
      WHERE key IN ('request_body_bytes','edge_ms','edge_reads')
  LOOP
    IF v_metric.value = 'null'::jsonb THEN CONTINUE; END IF;
    v_metric_valid := CASE WHEN jsonb_typeof(v_metric.value)='number' THEN
      (v_metric.value #>> '{}')::numeric BETWEEN 0 AND 2147483647
      AND trunc((v_metric.value #>> '{}')::numeric)=(v_metric.value #>> '{}')::numeric
      ELSE false END;
    IF NOT v_metric_valid THEN
      v_invalid_metrics := v_invalid_metrics || to_jsonb(v_metric.part||'.'||v_metric.key);
    ELSIF v_metric.part='worker' THEN
      v_worker_clean := v_worker_clean || jsonb_build_object(v_metric.key,(v_metric.value #>> '{}')::numeric::integer);
    ELSIF v_metric.part='transport' THEN
      v_transport_clean := v_transport_clean || jsonb_build_object(v_metric.key,(v_metric.value #>> '{}')::numeric::integer);
    ELSIF v_metric.part='judge' THEN
      v_judge_clean := v_judge_clean || jsonb_build_object(v_metric.key,(v_metric.value #>> '{}')::numeric::integer);
    ELSE
      v_legacy_judge_ms := (v_metric.value #>> '{}')::numeric::integer;
    END IF;
  END LOOP;
  v_wtel := v_worker_clean; v_jtel := v_judge_clean;
  v_tokens_reported := v_wtel ?| ARRAY['tokens_in','tokens_out'] OR v_jtel ?| ARRAY['tokens_in','tokens_out'];
  v_source := CASE WHEN v_tokens_reported THEN 'HARNESS_OBSERVED_AND_AGENT_REPORTED' ELSE 'HARNESS_OBSERVED' END;
  -- A reused build made no worker call (observed by the Harness); otherwise unknown tokens stay NULL, never estimated.
  v_tokens_out := CASE WHEN v_decision = 'REUSE_ARTIFACT_REJUDGE' AND NOT coalesce(v_wtel ? 'tokens_out', false) THEN 0
   ELSE (v_wtel->>'tokens_out')::integer END;
  v_model_calls := CASE WHEN v_decision = 'REUSE_ARTIFACT_REJUDGE' AND NOT coalesce(v_wtel ? 'model_calls', false) THEN 0
   ELSE (v_wtel->>'model_calls')::integer END;
  SELECT max(a.step_observed_at) INTO v_prev FROM private.lf_operation_step_attempts_v1 a WHERE a.execution_id = NEW.execution_id;
  SELECT coalesce(jsonb_agg(jsonb_build_object('code', p.code, 'occurrences', n.c)) FILTER (WHERE n.c > 0), '[]'::jsonb) INTO v_findings
   FROM private.lf_harness_evidence_integrity_patterns_v1 p
   CROSS JOIN LATERAL (SELECT regexp_count(NEW.evidence_payload::text, p.pattern_regex) AS c) n
   WHERE p.active;
  IF jsonb_array_length(v_invalid_metrics)>0 THEN
    v_findings := v_findings || jsonb_build_array(jsonb_build_object(
      'code','HARNESS_TELEMETRY_INVALID_FIELDS','fields',v_invalid_metrics,
      'how','Send whole numbers from 0 to 2147483647 (or null when unknown) in harness_telemetry.worker, .judge and .transport; the attempt was recorded and those fields were left NULL.'));
  END IF;

  INSERT INTO private.lf_operation_step_attempts_v1 (execution_id, step_id, step_order, attempt_no, tg_op, step_status, step_observed_at,
   operation_code, target_code, operation_revision_sha256, contract_source, identity_verifiable, execution_mode, model_id,
   classification_version, dependency_version, normalization_version, effect_class, outcome,
   build_sha256, artifact_sha256, evaluation_sha256, build_inputs, build_inputs_complete, missing_inputs, dependency_source,
   reuse_decision, reuse_reason, would_reuse_from_attempt_id, artifact_equal_to_reuse_source,
   effect_idempotency_key, effect_repeat_of_attempt_id, rerun_required_facets, artifact_bytes,
   tokens_in, tokens_out, model_calls, worker_ms, judge_ms, telemetry_source, wall_ms_since_previous_attempt,
   harness_overhead_ms, evidence_integrity_findings, judge_tokens_in, judge_tokens_out, judge_model_calls,
   context_bytes_in, context_reads, edge_ms, tokens_source)
  VALUES (NEW.execution_id, NEW.step_id, NEW.step_order, v_attempt_no, TG_OP, NEW.status, NEW.observed_at,
   v_exec.operation_code, v_exec.target_code, v_id->>'operation_revision_sha256', v_id->>'contract_source', v_verifiable,
   v_id #>> '{build_inputs,execution_mode}', v_id #>> '{build_inputs,model_id}',
   v_scope.classification_version, v_scope.dependency_version, v_scope.normalization_version, v_id->>'effect_class', v_outcome,
   v_build_sha, v_artifact_sha, v_eval_sha, v_id->'build_inputs', v_complete, v_id->'missing', v_id->>'dependency_source',
   v_decision, v_reason, v_from, CASE WHEN v_from IS NOT NULL THEN v_from_artifact = v_artifact_sha END,
   v_effect_key, v_effect_repeat,
   (SELECT jsonb_agg(f->'facet') FROM jsonb_array_elements(v_id->'facets') f WHERE (f->>'always_rerun')::boolean),
   octet_length(v_artifact_jcs),
   (v_wtel->>'tokens_in')::integer, v_tokens_out,
   v_model_calls, coalesce((v_wtel->>'ms')::integer, (v_wtel->>'worker_ms')::integer),
   coalesce((v_jtel->>'ms')::integer, v_legacy_judge_ms), v_source,
   CASE WHEN v_prev IS NOT NULL THEN round((extract(epoch FROM NEW.observed_at - v_prev) * 1000)::numeric, 3) END,
   round((extract(epoch FROM clock_timestamp() - t0) * 1000)::numeric, 3), v_findings,
   (v_jtel->>'tokens_in')::integer, (v_jtel->>'tokens_out')::integer, (v_jtel->>'model_calls')::integer,
   (v_transport_clean->>'request_body_bytes')::integer, (v_transport_clean->>'edge_reads')::integer,
   (v_transport_clean->>'edge_ms')::integer, CASE WHEN v_tokens_reported THEN 'AGENT_REPORTED' END);
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'LF_STEP_ATTEMPT_SHADOW_CAPTURE_FAILED %', jsonb_build_object('execution_id', NEW.execution_id,
   'step_id', NEW.step_id, 'status', NEW.status, 'tg_op', TG_OP, 'sqlstate', SQLSTATE, 'error', left(SQLERRM, 300),
   'overhead_ms', round((extract(epoch FROM clock_timestamp() - t0) * 1000)::numeric, 3));
 END;
 RETURN NULL;
END $function$;

