-- LF Adaptive Harness, Lote 3b: artifact identity independent of the execution's own id.
-- Worker outputs cite their own execution (e.g. intake successor_execution_id, duplicate_check inventory_receipt,
-- decision_matrix comparison_receipt: supabase://.../<own execution>/<step>). With normalization v3 the artifact
-- identity replaces exact self-references to the recording execution by a fixed token, generically (no step or
-- path lists). A reused build is re-bound to the receiving execution, so it never carries the source's ids.
-- References to any other execution (predecessors, history) stay in the identity. Nothing else changes: the judge
-- always runs, the source and upstream rows are re-read, effects and deterministic reads are never reused.
-- Ledger rows keep the normalization version they were captured with; a candidate must match the current one.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_self_reference_normalization_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_SELF_REFERENCE_TRAIN_AUTHORITY_REQUIRED'; END IF;
END $authority$;

DO $preflight$
BEGIN
 IF to_regprocedure('private.lf_harness_reuse_candidate_core_v1(text,text)') IS NULL
  OR to_regprocedure('private.fn_lf_harness_reuse_claim_guard_v1()') IS NULL THEN
  RAISE EXCEPTION 'HARNESS_SELF_REFERENCE_PREFLIGHT_LOTE3_MISSING'; END IF;
 IF to_regprocedure('private.lf_harness_artifact_v1(jsonb,text,integer)') IS NOT NULL THEN
  RAISE EXCEPTION 'HARNESS_SELF_REFERENCE_ALREADY_PRESENT'; END IF;
 IF (SELECT mode || ':' || normalization_version FROM private.lf_harness_shadow_scope_v1 WHERE operation_code='CREACION_PERFIL_LF') IS DISTINCT FROM 'REUSE_PILOT:2'
  OR (SELECT count(*) FROM private.lf_harness_normalization_keys_v1 WHERE normalization_version=2) <> 26
  OR EXISTS (SELECT 1 FROM private.lf_harness_normalization_keys_v1 WHERE normalization_version=3) THEN
  RAISE EXCEPTION 'HARNESS_SELF_REFERENCE_PREFLIGHT_SCOPE_CHANGED'; END IF;
END $preflight$;

-- 1. Normalization v3: same dropped keys as v2; the self-reference rule below applies from v3 on.
INSERT INTO private.lf_harness_normalization_keys_v1 (normalization_version,key_name,reason)
SELECT 3,key_name,reason FROM private.lf_harness_normalization_keys_v1 WHERE normalization_version=2;

-- 2. One artifact computation for the ledger, the candidate query and the claim guard.
CREATE FUNCTION private.lf_harness_artifact_v1(p_evidence jsonb, p_execution_id text, p_normalization_version integer)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE v_drop text[]; v_art jsonb;
BEGIN
 SELECT array_agg(k.key_name) INTO v_drop FROM private.lf_harness_normalization_keys_v1 k
  WHERE k.normalization_version = p_normalization_version;
 v_art := p_evidence - coalesce(v_drop, ARRAY[]::text[]);
 IF p_normalization_version >= 3 AND p_execution_id IS NOT NULL AND p_execution_id <> '' THEN
  -- Exact id only: not part of a longer identifier (EXEC-...-005 never matches inside EXEC-...-0051), and only
  -- where a JSON string or a path segment ends.
  v_art := regexp_replace(v_art::text,
   '(^|[^A-Za-z0-9_-])' || regexp_replace(p_execution_id, '([^A-Za-z0-9])', '\\\1', 'g') || '(?=["/])',
   '\1{{LF_HARNESS_SELF_EXECUTION_ID}}', 'g')::jsonb;
 END IF;
 RETURN v_art;
END $fn$;

CREATE FUNCTION private.lf_harness_artifact_bind_v1(p_artifact jsonb, p_execution_id text)
RETURNS jsonb LANGUAGE sql IMMUTABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
 SELECT replace(p_artifact::text, '{{LF_HARNESS_SELF_EXECUTION_ID}}', p_execution_id)::jsonb
$fn$;

-- 3. Candidate query (same checks; artifact via the shared computation; same normalization version only).
CREATE OR REPLACE FUNCTION private.lf_harness_reuse_candidate_core_v1(p_execution_id text, p_step_id text) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE
 v_exec public.lf_operation_execution%ROWTYPE; v_scope private.lf_harness_shadow_scope_v1%ROWTYPE;
 v_id jsonb; v_src private.lf_operation_step_attempts_v1%ROWTYPE; v_row jsonb; v_art jsonb; v_norm integer;
 v_status text; v_clean text; v_up record; v_up_row public.lf_operation_execution_steps%ROWTYPE;
BEGIN
 SELECT * INTO v_exec FROM public.lf_operation_execution WHERE execution_id = p_execution_id;
 SELECT * INTO v_scope FROM private.lf_harness_shadow_scope_v1
  WHERE operation_code = v_exec.operation_code AND enabled AND mode = 'REUSE_PILOT' AND v_exec.target_code = ANY (reuse_targets);
 IF NOT FOUND THEN RETURN jsonb_build_object('status','NO_CANDIDATE','reason','NOT_IN_PILOT_SCOPE'); END IF;
 v_id := private.lf_harness_build_identity_v1(v_exec, v_scope, p_step_id, '{}'::jsonb);
 IF v_id->>'effect_class' <> 'COGNITIVE_RESULT' OR (v_id->>'never_reuse')::boolean THEN
  RETURN jsonb_build_object('status','NO_CANDIDATE','reason','STEP_NOT_REUSABLE','effect_class',v_id->'effect_class'); END IF;
 -- A step with an always-rerun deterministic facet (e.g. duplicate_check's lookup) is rebuilt so that read runs again.
 IF EXISTS (SELECT 1 FROM jsonb_array_elements(v_id->'facets') f WHERE (f->>'always_rerun')::boolean) THEN
  RETURN jsonb_build_object('status','NO_CANDIDATE','reason','FACET_RERUN_REQUIRED',
   'facets',(SELECT jsonb_agg(f->'facet') FROM jsonb_array_elements(v_id->'facets') f WHERE (f->>'always_rerun')::boolean)); END IF;
 IF NOT (v_id->>'identity_verifiable')::boolean THEN
  RETURN jsonb_build_object('status','NO_CANDIDATE','reason','REVISION_IDENTITY_UNVERIFIABLE'); END IF;
 IF NOT (v_id->>'complete')::boolean THEN
  RETURN jsonb_build_object('status','NO_CANDIDATE','reason','BUILD_INPUTS_UNRESOLVED','missing',v_id->'missing'); END IF;
 SELECT a.* INTO v_src FROM private.lf_operation_step_attempts_v1 a
  WHERE a.operation_code = v_exec.operation_code AND a.target_code = v_exec.target_code AND a.step_id = p_step_id
    AND a.execution_id <> p_execution_id AND a.build_sha256 = v_id->>'build_sha256'
    AND a.build_inputs_complete AND a.identity_verifiable AND a.outcome = 'CLEAN'
    AND a.normalization_version = v_scope.normalization_version
    AND NOT EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 l
      WHERE l.execution_id = a.execution_id AND l.step_id = a.step_id AND l.attempt_id > a.attempt_id)
  ORDER BY a.attempt_id DESC LIMIT 1;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','NO_CANDIDATE','reason','NO_PRIOR_CLEAN_BUILD_WITH_SAME_IDENTITY'); END IF;
 v_norm := v_scope.normalization_version;
 -- The ledger is not trusted alone (a capture can fail): the source row itself must still be CLEAN and hold exactly
 -- the recorded artifact, read now.
 SELECT s.evidence_payload, s.status INTO v_row, v_status FROM public.lf_operation_execution_steps s
  WHERE s.execution_id = v_src.execution_id AND s.step_order = v_src.step_order AND s.step_id = p_step_id;
 SELECT b.clean_result_value INTO v_clean FROM public.lf_operation_step_judge_bindings b
  WHERE b.operation_code = v_exec.operation_code AND b.step_id = p_step_id AND b.status = 'ACTIVE_ENFORCEMENT';
 v_art := private.lf_harness_artifact_v1(v_row, v_src.execution_id, v_norm);
 IF v_row IS NULL OR v_clean IS NULL OR v_status IS DISTINCT FROM v_clean
  OR private.lf_canonical_sha256_v1(v_art) IS DISTINCT FROM v_src.artifact_sha256 THEN
  RETURN jsonb_build_object('status','NO_CANDIDATE','reason','SOURCE_ARTIFACT_NOT_VERIFIABLE'); END IF;
 -- The same holds for every upstream step of the current execution that entered the build identity.
 FOR v_up IN SELECT substr(u.key, 6) AS step_id, u.value #>> '{}' AS sha FROM jsonb_each(v_id #> '{build_inputs,upstream}') u WHERE u.key LIKE 'step:%' LOOP
  SELECT s.* INTO v_up_row FROM public.lf_operation_execution_steps s
   WHERE s.execution_id = p_execution_id AND s.step_id = v_up.step_id ORDER BY s.observed_at DESC LIMIT 1;
  IF NOT FOUND OR v_up_row.status IS DISTINCT FROM (SELECT b.clean_result_value FROM public.lf_operation_step_judge_bindings b
      WHERE b.operation_code = v_exec.operation_code AND b.step_id = v_up.step_id AND b.status = 'ACTIVE_ENFORCEMENT')
   OR private.lf_canonical_sha256_v1(private.lf_harness_artifact_v1(v_up_row.evidence_payload, p_execution_id, v_norm)) IS DISTINCT FROM v_up.sha THEN
   RETURN jsonb_build_object('status','NO_CANDIDATE','reason','UPSTREAM_ROW_NOT_VERIFIABLE','step',v_up.step_id); END IF;
 END LOOP;
 RETURN jsonb_build_object('status','CANDIDATE','judge_required',true,
  'claim', jsonb_build_object('source_attempt_id', v_src.attempt_id, 'build_sha256', v_src.build_sha256, 'artifact_sha256', v_src.artifact_sha256),
  'source_execution_id', v_src.execution_id,
  -- Self-references are re-bound to the execution that receives the build: it never carries the source's ids.
  'evidence_payload', private.lf_harness_artifact_bind_v1(v_art, p_execution_id));
END $fn$;

-- 4. Claim guard (same checks; artifact via the shared computation).
CREATE OR REPLACE FUNCTION private.fn_lf_harness_reuse_claim_guard_v1() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE v_c jsonb; v_claim jsonb := NEW.evidence_payload->'harness_reuse'; v_norm integer;
BEGIN
 IF v_claim IS NULL THEN RETURN NEW; END IF;
 v_c := private.lf_harness_reuse_candidate_core_v1(NEW.execution_id, NEW.step_id);
 SELECT s.normalization_version INTO v_norm FROM private.lf_harness_shadow_scope_v1 s
  JOIN public.lf_operation_execution e ON e.operation_code = s.operation_code WHERE e.execution_id = NEW.execution_id;
 IF v_c->>'status' IS DISTINCT FROM 'CANDIDATE'
  OR v_claim->'source_attempt_id' IS DISTINCT FROM v_c #> '{claim,source_attempt_id}'
  OR v_claim->>'build_sha256' IS DISTINCT FROM v_c #>> '{claim,build_sha256}'
  OR v_claim->>'artifact_sha256' IS DISTINCT FROM v_c #>> '{claim,artifact_sha256}'
  OR private.lf_canonical_sha256_v1(private.lf_harness_artifact_v1(NEW.evidence_payload, NEW.execution_id, v_norm)) IS DISTINCT FROM v_c #>> '{claim,artifact_sha256}' THEN
  RAISE EXCEPTION 'LF_HARNESS_REUSE_CLAIM_INVALID:%:%', NEW.step_id, coalesce(v_c->>'reason', 'CLAIM_MISMATCH');
 END IF;
 RETURN NEW;
END $fn$;

-- 5. Ledger trigger (unchanged except the artifact computation).
CREATE OR REPLACE FUNCTION private.fn_lf_step_attempt_shadow_capture_v1() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE
 t0 timestamptz := clock_timestamp();
 v_exec public.lf_operation_execution%ROWTYPE;
 v_scope private.lf_harness_shadow_scope_v1%ROWTYPE;
 v_id jsonb; v_attempt_no integer; v_binding jsonb;
 v_artifact_jcs text; v_artifact_sha text; v_eval_sha text; v_build_sha text; v_complete boolean; v_verifiable boolean;
 v_outcome text; v_decision text; v_reason text; v_from bigint; v_from_artifact text; v_effect_key text; v_effect_repeat bigint;
 v_claim jsonb; v_tel jsonb; v_wtel jsonb; v_jtel jsonb; v_source text; v_prev timestamptz; v_findings jsonb; v_tokens_out integer; v_model_calls integer;
BEGIN
 IF TG_OP = 'UPDATE' AND NEW.status IS NOT DISTINCT FROM OLD.status
    AND NEW.evidence_payload IS NOT DISTINCT FROM OLD.evidence_payload THEN
  RETURN NULL;
 END IF;
 BEGIN
  SELECT * INTO v_exec FROM public.lf_operation_execution WHERE execution_id = NEW.execution_id;
  SELECT * INTO v_scope FROM private.lf_harness_shadow_scope_v1 WHERE operation_code = v_exec.operation_code AND enabled;
  IF NOT FOUND THEN RETURN NULL; END IF;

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
   IF v_claim IS NOT NULL AND v_from IS NOT NULL AND (v_claim->>'source_attempt_id')::bigint = v_from AND v_from_artifact = v_artifact_sha THEN
    v_decision := 'REUSE_ARTIFACT_REJUDGE'; v_reason := 'ARTIFACT_REUSED_JUDGE_RERUN';
   ELSIF v_from IS NOT NULL THEN v_decision := 'WOULD_REUSE_SHADOW'; v_reason := 'SAME_BUILD_IDENTITY_JUDGE_STILL_REQUIRED';
   ELSE v_reason := 'NO_PRIOR_CLEAN_BUILD_WITH_SAME_IDENTITY'; END IF;
  END IF;

  -- Worker (build) and judge (evaluation) consumption are kept apart. Flat legacy keys count as worker.
  v_tel := CASE WHEN jsonb_typeof(NEW.evidence_payload->'harness_telemetry') = 'object' THEN NEW.evidence_payload->'harness_telemetry' END;
  v_wtel := CASE WHEN jsonb_typeof(v_tel->'worker') = 'object' THEN v_tel->'worker' ELSE v_tel END;
  v_jtel := CASE WHEN jsonb_typeof(v_tel->'judge') = 'object' THEN v_tel->'judge' END;
  v_source := CASE WHEN coalesce(v_wtel ? 'tokens_out', false) THEN 'MEASURED' ELSE 'ESTIMATED' END;
  -- A reused build made no worker call; the judge's consumption is never inferred.
  v_tokens_out := CASE WHEN v_decision = 'REUSE_ARTIFACT_REJUDGE' AND NOT coalesce(v_wtel ? 'tokens_out', false) THEN 0
   ELSE coalesce((v_wtel->>'tokens_out')::integer, ceil(octet_length(v_artifact_jcs) / 4.0)::integer) END;
  v_model_calls := CASE WHEN v_decision = 'REUSE_ARTIFACT_REJUDGE' AND NOT coalesce(v_wtel ? 'model_calls', false) THEN 0
   ELSE (v_wtel->>'model_calls')::integer END;
  SELECT max(a.step_observed_at) INTO v_prev FROM private.lf_operation_step_attempts_v1 a WHERE a.execution_id = NEW.execution_id;
  SELECT coalesce(jsonb_agg(jsonb_build_object('code', p.code, 'occurrences', n.c)) FILTER (WHERE n.c > 0), '[]'::jsonb) INTO v_findings
   FROM private.lf_harness_evidence_integrity_patterns_v1 p
   CROSS JOIN LATERAL (SELECT regexp_count(NEW.evidence_payload::text, p.pattern_regex) AS c) n
   WHERE p.active;

  INSERT INTO private.lf_operation_step_attempts_v1 (execution_id, step_id, step_order, attempt_no, tg_op, step_status, step_observed_at,
   operation_code, target_code, operation_revision_sha256, contract_source, identity_verifiable, execution_mode, model_id,
   classification_version, dependency_version, normalization_version, effect_class, outcome,
   build_sha256, artifact_sha256, evaluation_sha256, build_inputs, build_inputs_complete, missing_inputs, dependency_source,
   reuse_decision, reuse_reason, would_reuse_from_attempt_id, artifact_equal_to_reuse_source,
   effect_idempotency_key, effect_repeat_of_attempt_id, rerun_required_facets, artifact_bytes,
   tokens_in, tokens_out, model_calls, worker_ms, judge_ms, telemetry_source, wall_ms_since_previous_attempt,
   harness_overhead_ms, evidence_integrity_findings, judge_tokens_in, judge_tokens_out, judge_model_calls)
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
   coalesce((v_jtel->>'ms')::integer, (v_tel->>'judge_ms')::integer), v_source,
   CASE WHEN v_prev IS NOT NULL THEN round((extract(epoch FROM NEW.observed_at - v_prev) * 1000)::numeric, 3) END,
   round((extract(epoch FROM clock_timestamp() - t0) * 1000)::numeric, 3), v_findings,
   (v_jtel->>'tokens_in')::integer, (v_jtel->>'tokens_out')::integer, (v_jtel->>'model_calls')::integer);
 EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'LF_STEP_ATTEMPT_SHADOW_CAPTURE_FAILED %', jsonb_build_object('execution_id', NEW.execution_id,
   'step_id', NEW.step_id, 'status', NEW.status, 'tg_op', TG_OP, 'sqlstate', SQLSTATE, 'error', left(SQLERRM, 300),
   'overhead_ms', round((extract(epoch FROM clock_timestamp() - t0) * 1000)::numeric, 3));
 END;
 RETURN NULL;
END $fn$;

REVOKE ALL ON FUNCTION private.lf_harness_artifact_v1(jsonb,text,integer), private.lf_harness_artifact_bind_v1(jsonb,text)
 FROM PUBLIC, anon, authenticated, service_role;

-- 6. Activate v3 for the pilot.
UPDATE private.lf_harness_shadow_scope_v1 SET normalization_version = 3, updated_at = now() WHERE operation_code = 'CREACION_PERFIL_LF';

DO $postflight$
DECLARE a jsonb;
BEGIN
 IF (SELECT count(*) FROM private.lf_harness_normalization_keys_v1 WHERE normalization_version = 3) <> 26 THEN
  RAISE EXCEPTION 'HARNESS_SELF_REFERENCE_POSTFLIGHT_NORM'; END IF;
 IF (SELECT mode || ':' || array_to_string(reuse_targets, ',') || ':' || normalization_version FROM private.lf_harness_shadow_scope_v1
   WHERE operation_code = 'CREACION_PERFIL_LF') IS DISTINCT FROM 'REUSE_PILOT:PERFIL-PROCESS-ARCHITECT-LF:3' THEN
  RAISE EXCEPTION 'HARNESS_SELF_REFERENCE_POSTFLIGHT_SCOPE'; END IF;
 a := private.lf_harness_artifact_v1(
  '{"k":{"own":"supabase://t/EXEC-A-005/x","exact":"EXEC-A-005","longer":"EXEC-A-0051","other":"EXEC-A-004"},"step_result":"X"}', 'EXEC-A-005', 3);
 IF a IS DISTINCT FROM '{"k":{"own":"supabase://t/{{LF_HARNESS_SELF_EXECUTION_ID}}/x","exact":"{{LF_HARNESS_SELF_EXECUTION_ID}}","longer":"EXEC-A-0051","other":"EXEC-A-004"}}'::jsonb
  OR private.lf_harness_artifact_bind_v1(a, 'EXEC-B-006') IS DISTINCT FROM '{"k":{"own":"supabase://t/EXEC-B-006/x","exact":"EXEC-B-006","longer":"EXEC-A-0051","other":"EXEC-A-004"}}'::jsonb
  OR private.lf_harness_artifact_v1('{"k":"EXEC-A-005"}', 'EXEC-A-005', 2) IS DISTINCT FROM '{"k":"EXEC-A-005"}'::jsonb THEN
  RAISE EXCEPTION 'HARNESS_SELF_REFERENCE_POSTFLIGHT_FUNCTION:%', a; END IF;
 IF has_function_privilege('service_role','private.lf_harness_artifact_v1(jsonb,text,integer)','EXECUTE')
  OR NOT has_function_privilege('service_role','public.lf_harness_reuse_candidate_v1(text,text)','EXECUTE') THEN
  RAISE EXCEPTION 'HARNESS_SELF_REFERENCE_POSTFLIGHT_GRANTS'; END IF;
END $postflight$;
COMMIT;
