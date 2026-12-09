-- LF Adaptive Harness, Lote 3: real incremental construction, pilot on one Creator target.
-- A step may reuse a prior artifact only when its build identity is verifiable, complete and equal to a
-- CLEAN, verifiable, still-latest prior attempt of the same operation/target/step. The judge always runs
-- (the recorder is unchanged). Effects, authorizations and deterministic reads are never reused.
-- A declared reuse that cannot be verified is rejected before the step is written.
-- Only the build is reused: judge evidence (assertions, findings, derived result) is normalized out of the artifact
-- and must be produced again for the new execution. Steps with an always-rerun deterministic facet are rebuilt.
-- The source row and the current execution's upstream rows are re-read and must still be CLEAN with the recorded
-- artifact; the ledger alone is never trusted. Worker and judge consumption are recorded separately.
-- Generic: configuration rows only, no per-step or per-operation functions. Historical rows untouched.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_reuse_pilot_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_REUSE_PILOT_TRAIN_AUTHORITY_REQUIRED'; END IF;
END $authority$;

DO $preflight$
BEGIN
 IF to_regclass('private.lf_operation_step_attempts_v1') IS NULL
  OR to_regprocedure('private.fn_lf_step_attempt_shadow_capture_v1()') IS NULL
  OR to_regprocedure('public.lf_creator_pinned_context_v1(text)') IS NULL THEN
  RAISE EXCEPTION 'HARNESS_REUSE_PILOT_PREFLIGHT_LOTE2_MISSING'; END IF;
 IF to_regprocedure('private.lf_harness_build_identity_v1(public.lf_operation_execution,private.lf_harness_shadow_scope_v1,text,jsonb)') IS NOT NULL THEN
  RAISE EXCEPTION 'HARNESS_REUSE_PILOT_ALREADY_PRESENT'; END IF;
 IF (SELECT mode FROM private.lf_harness_shadow_scope_v1 WHERE operation_code='CREACION_PERFIL_LF') IS DISTINCT FROM 'SHADOW'
  OR (SELECT count(*) FROM private.lf_harness_normalization_keys_v1 WHERE normalization_version=1) <> 23 THEN
  RAISE EXCEPTION 'HARNESS_REUSE_PILOT_PREFLIGHT_SCOPE_CHANGED'; END IF;
END $preflight$;

-- 1. Pilot scope: one target, configuration only.
ALTER TABLE private.lf_harness_shadow_scope_v1 DROP CONSTRAINT lf_harness_shadow_scope_v1_mode_check;
ALTER TABLE private.lf_harness_shadow_scope_v1 ADD CONSTRAINT lf_harness_shadow_scope_v1_mode_check CHECK (mode IN ('SHADOW','REUSE_PILOT'));
ALTER TABLE private.lf_harness_shadow_scope_v1 ADD COLUMN reuse_targets text[] NOT NULL DEFAULT '{}';
ALTER TABLE private.lf_harness_shadow_scope_v1 ADD CONSTRAINT lf_harness_shadow_scope_v1_pilot_targets_check
 CHECK (mode = 'SHADOW' OR cardinality(reuse_targets) BETWEEN 1 AND 1);

-- 1b. Judge consumption separate from worker consumption (ledger columns; tokens_in/tokens_out/model_calls stay worker).
ALTER TABLE private.lf_operation_step_attempts_v1
 ADD COLUMN judge_tokens_in integer, ADD COLUMN judge_tokens_out integer, ADD COLUMN judge_model_calls integer;

-- 2. Normalization v2 = v1 + the reuse claim envelope (so a reused artifact hashes like its source).
INSERT INTO private.lf_harness_normalization_keys_v1 (normalization_version,key_name,reason)
SELECT 2,key_name,reason FROM private.lf_harness_normalization_keys_v1 WHERE normalization_version=1
UNION ALL SELECT 2,'harness_reuse','RECORDER_ENVELOPE'
-- Per-execution envelopes injected by the live Creator recorder (they embed execution_id); their source identity
-- (commit, candidate tree, blobs) stays in the build identity through the worker's own fields and upstream artifacts.
UNION ALL SELECT 2,'baseline_source','RECORDER_ENVELOPE'
UNION ALL SELECT 2,'snapshot_source','RECORDER_ENVELOPE';

-- 3. Single build-identity computation, shared by the ledger trigger, the candidate query and the claim guard.
CREATE FUNCTION private.lf_harness_build_identity_v1(p_exec public.lf_operation_execution, p_scope private.lf_harness_shadow_scope_v1,
 p_step_id text, p_evidence jsonb) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE
 v_loc jsonb := p_scope.input_locators;
 v_class private.lf_harness_step_class_v1%ROWTYPE;
 v_contract jsonb; v_judge jsonb; v_ctx jsonb; v_rev text; v_source text := 'LIVE_CONTRACT'; v_verifiable boolean := true;
 v_worker_view jsonb; v_upstream jsonb := '{}'::jsonb; v_missing jsonb := '[]'::jsonb;
 v_dep_source text := 'DECLARED'; v_edge record; v_sha text; v_consumed jsonb; v_order integer; v_inputs jsonb;
BEGIN
 SELECT * INTO v_class FROM private.lf_harness_step_class_v1 c
  WHERE c.operation_code = p_exec.operation_code AND c.classification_version = p_scope.classification_version AND c.step_id = p_step_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'LF_HARNESS_STEP_UNCLASSIFIED:%', p_step_id; END IF;

 v_rev := private.lf_harness_manifest_locate_v1(p_exec.manifest, v_loc, 'OPERATION_REVISION');
 IF v_loc ? 'OPERATION_REVISION' THEN
  BEGIN
   v_ctx := public.lf_creator_pinned_context_v1(p_exec.execution_id);
  EXCEPTION WHEN OTHERS THEN v_ctx := NULL;
  END;
  IF v_ctx IS NOT NULL AND (v_rev IS NULL OR v_rev = v_ctx->>'revision_sha256') THEN
   v_rev := v_ctx->>'revision_sha256';
   SELECT st INTO v_contract FROM jsonb_array_elements(v_ctx #> '{revision_payload,steps}') st WHERE st->>'step_id' = p_step_id LIMIT 1;
   SELECT jd INTO v_judge FROM jsonb_array_elements(coalesce(v_ctx->'effective_judges', v_ctx #> '{revision_payload,judges}')) jd
    WHERE jd->>'judge_code' = v_contract->>'mini_judge_code' LIMIT 1;
   v_source := 'PINNED_REVISION';
  END IF;
  IF v_contract IS NULL THEN v_source := 'UNVERIFIABLE_REVISION'; v_verifiable := false; END IF;
 END IF;
 IF v_contract IS NULL THEN
  SELECT to_jsonb(c) INTO v_contract FROM public.lf_operation_step_contracts c
   WHERE c.operation_code = p_exec.operation_code AND c.step_id = p_step_id;
  SELECT to_jsonb(j) INTO v_judge FROM public.lf_operation_judges j
   WHERE j.operation_code = p_exec.operation_code AND j.judge_code = v_contract->>'mini_judge_code';
 END IF;
 IF v_contract IS NULL THEN RAISE EXCEPTION 'LF_HARNESS_CONTRACT_NOT_FOUND:%', p_step_id; END IF;

 v_worker_view := jsonb_build_object('step_id', p_step_id, 'purpose', v_contract->'purpose',
  'input_required', v_contract->'input_required', 'output_payload', v_contract->'output_payload',
  'pass_condition', v_contract->'pass_condition', 'block_condition', v_contract->'block_condition',
  'fail_condition', v_contract->'fail_condition', 'required_evidence_keys', v_contract->'required_evidence_keys',
  'resolver_ref', v_contract->'resolver_ref', 'execution_sql', v_contract->'execution_sql', 'blocking_code', v_contract->'blocking_code');

 SELECT coalesce(s.execution_order, -1) INTO v_order FROM public.lf_operation_steps s
  WHERE s.operation_code = p_exec.operation_code AND s.step_id = p_step_id;
 IF v_class.dependency_mode = 'OBSERVED_CONSUMPTION' THEN
  v_dep_source := 'OBSERVED_CONSUMPTION';
  v_consumed := CASE WHEN jsonb_typeof(p_evidence->'consumed_refs') = 'array' THEN p_evidence->'consumed_refs' ELSE '[]'::jsonb END;
  IF jsonb_array_length(v_consumed) = 0 OR EXISTS (
    SELECT 1 FROM jsonb_array_elements(v_consumed) r
    WHERE NOT EXISTS (SELECT 1 FROM private.lf_harness_step_class_v1 c JOIN public.lf_operation_steps s
       ON s.operation_code = c.operation_code AND s.step_id = c.step_id AND s.active IS TRUE
      WHERE c.operation_code = p_exec.operation_code AND c.classification_version = p_scope.classification_version
        AND c.step_id = CASE jsonb_typeof(r.value) WHEN 'string' THEN r.value #>> '{}' WHEN 'object' THEN r.value->>'step_id' END
        AND coalesce(s.execution_order, -1) < v_order)) THEN
   v_dep_source := 'CONSUMPTION_UNVERIFIABLE';
   v_missing := v_missing || '"consumed_refs:UNVERIFIABLE"'::jsonb;
  END IF;
 END IF;

 FOR v_edge IN
  SELECT e.input_kind, e.depends_on_step_id FROM private.lf_harness_step_edges_v1 e
   WHERE e.operation_code = p_exec.operation_code AND e.dependency_version = p_scope.dependency_version AND e.step_id = p_step_id
     AND v_class.dependency_mode <> 'OBSERVED_CONSUMPTION'
  UNION ALL
  SELECT 'STEP', CASE jsonb_typeof(r.value) WHEN 'string' THEN r.value #>> '{}' ELSE r.value->>'step_id' END
   FROM jsonb_array_elements(coalesce(v_consumed,'[]'::jsonb)) r
   WHERE v_dep_source = 'OBSERVED_CONSUMPTION'
 LOOP
  v_sha := NULL;
  IF v_edge.input_kind = 'STEP' THEN
   SELECT CASE WHEN a.outcome = 'CLEAN' THEN a.artifact_sha256 END INTO v_sha FROM private.lf_operation_step_attempts_v1 a
    WHERE a.execution_id = p_exec.execution_id AND a.step_id = v_edge.depends_on_step_id
    ORDER BY a.attempt_id DESC LIMIT 1;
   IF v_sha IS NULL THEN v_missing := v_missing || to_jsonb('step:' || v_edge.depends_on_step_id);
   ELSE v_upstream := v_upstream || jsonb_build_object('step:' || v_edge.depends_on_step_id, v_sha); END IF;
  ELSIF v_edge.input_kind = 'REQUEST' THEN
   IF p_exec.request_sha256 IS NULL THEN v_missing := v_missing || '"request"'::jsonb;
   ELSE v_upstream := v_upstream || jsonb_build_object('request', p_exec.request_sha256); END IF;
  ELSIF v_edge.input_kind IN ('CANDIDATE_TREE','SOURCE_REVISION') THEN
   v_sha := private.lf_harness_manifest_locate_v1(p_exec.manifest, v_loc, v_edge.input_kind);
   IF v_sha IS NULL THEN v_missing := v_missing || to_jsonb(lower(v_edge.input_kind));
   ELSE v_upstream := v_upstream || jsonb_build_object(lower(v_edge.input_kind), v_sha); END IF;
  ELSIF v_edge.input_kind = 'ALL_PRIOR' THEN
   IF v_dep_source = 'DECLARED' THEN v_dep_source := 'ALL_PRIOR'; END IF;
   SELECT v_upstream || coalesce(jsonb_object_agg('step:' || s.step_id, la.artifact_sha256) FILTER (WHERE la.artifact_sha256 IS NOT NULL), '{}'::jsonb),
          v_missing || coalesce(jsonb_agg(to_jsonb('step:' || s.step_id)) FILTER (WHERE la.artifact_sha256 IS NULL), '[]'::jsonb)
     INTO v_upstream, v_missing
     FROM public.lf_operation_steps s
     LEFT JOIN LATERAL (SELECT CASE WHEN a.outcome = 'CLEAN' THEN a.artifact_sha256 END AS artifact_sha256
       FROM private.lf_operation_step_attempts_v1 a
       WHERE a.execution_id = p_exec.execution_id AND a.step_id = s.step_id
       ORDER BY a.attempt_id DESC LIMIT 1) la ON true
    WHERE s.operation_code = p_exec.operation_code AND s.active IS TRUE AND coalesce(s.execution_order, -1) < v_order;
  END IF;
 END LOOP;

 v_inputs := jsonb_build_object('worker_contract_sha256', private.lf_canonical_sha256_v1(v_worker_view),
  'upstream', v_upstream,
  'execution_mode', private.lf_harness_manifest_locate_v1(p_exec.manifest, v_loc, 'EXECUTION_MODE'),
  'model_id', private.lf_harness_manifest_locate_v1(p_exec.manifest, v_loc, 'MODEL_ID'));
 RETURN jsonb_build_object('build_sha256', private.lf_canonical_sha256_v1(v_inputs), 'build_inputs', v_inputs,
  'complete', jsonb_array_length(v_missing) = 0, 'missing', v_missing, 'dependency_source', v_dep_source,
  'contract_source', v_source, 'identity_verifiable', v_verifiable, 'operation_revision_sha256', v_rev,
  'contract', v_contract, 'judge', v_judge,
  'effect_class', v_class.effect_class, 'never_reuse', v_class.never_reuse, 'facets', v_class.facets);
END $fn$;

-- 4. Reuse candidate (read-only). Pilot scope only; cognitive, verifiable, complete identities only.
CREATE FUNCTION private.lf_harness_reuse_candidate_core_v1(p_execution_id text, p_step_id text) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE
 v_exec public.lf_operation_execution%ROWTYPE; v_scope private.lf_harness_shadow_scope_v1%ROWTYPE;
 v_id jsonb; v_src private.lf_operation_step_attempts_v1%ROWTYPE; v_row jsonb; v_drop text[]; v_art jsonb;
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
    AND NOT EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 l
      WHERE l.execution_id = a.execution_id AND l.step_id = a.step_id AND l.attempt_id > a.attempt_id)
  ORDER BY a.attempt_id DESC LIMIT 1;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','NO_CANDIDATE','reason','NO_PRIOR_CLEAN_BUILD_WITH_SAME_IDENTITY'); END IF;
 SELECT array_agg(k.key_name) INTO v_drop FROM private.lf_harness_normalization_keys_v1 k WHERE k.normalization_version = v_scope.normalization_version;
 -- The ledger is not trusted alone (a capture can fail): the source row itself must still be CLEAN and hold exactly
 -- the recorded artifact, read now.
 SELECT s.evidence_payload, s.status INTO v_row, v_status FROM public.lf_operation_execution_steps s
  WHERE s.execution_id = v_src.execution_id AND s.step_order = v_src.step_order AND s.step_id = p_step_id;
 SELECT b.clean_result_value INTO v_clean FROM public.lf_operation_step_judge_bindings b
  WHERE b.operation_code = v_exec.operation_code AND b.step_id = p_step_id AND b.status = 'ACTIVE_ENFORCEMENT';
 v_art := v_row - coalesce(v_drop, ARRAY[]::text[]);
 IF v_row IS NULL OR v_clean IS NULL OR v_status IS DISTINCT FROM v_clean
  OR private.lf_canonical_sha256_v1(v_art) IS DISTINCT FROM v_src.artifact_sha256 THEN
  RETURN jsonb_build_object('status','NO_CANDIDATE','reason','SOURCE_ARTIFACT_NOT_VERIFIABLE'); END IF;
 -- The same holds for every upstream step of the current execution that entered the build identity.
 FOR v_up IN SELECT substr(u.key, 6) AS step_id, u.value #>> '{}' AS sha FROM jsonb_each(v_id #> '{build_inputs,upstream}') u WHERE u.key LIKE 'step:%' LOOP
  SELECT s.* INTO v_up_row FROM public.lf_operation_execution_steps s
   WHERE s.execution_id = p_execution_id AND s.step_id = v_up.step_id ORDER BY s.observed_at DESC LIMIT 1;
  IF NOT FOUND OR v_up_row.status IS DISTINCT FROM (SELECT b.clean_result_value FROM public.lf_operation_step_judge_bindings b
      WHERE b.operation_code = v_exec.operation_code AND b.step_id = v_up.step_id AND b.status = 'ACTIVE_ENFORCEMENT')
   OR private.lf_canonical_sha256_v1(v_up_row.evidence_payload - coalesce(v_drop, ARRAY[]::text[])) IS DISTINCT FROM v_up.sha THEN
   RETURN jsonb_build_object('status','NO_CANDIDATE','reason','UPSTREAM_ROW_NOT_VERIFIABLE','step',v_up.step_id); END IF;
 END LOOP;
 RETURN jsonb_build_object('status','CANDIDATE','judge_required',true,
  'claim', jsonb_build_object('source_attempt_id', v_src.attempt_id, 'build_sha256', v_src.build_sha256, 'artifact_sha256', v_src.artifact_sha256),
  'source_execution_id', v_src.execution_id, 'evidence_payload', v_art);
END $fn$;

CREATE FUNCTION public.lf_harness_reuse_candidate_v1(p_execution_id text, p_step_id text) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
 SELECT private.lf_harness_reuse_candidate_core_v1(p_execution_id, p_step_id)
$fn$;

-- 5. Claim guard: a step that declares harness_reuse is written only if the claim verifies now.
CREATE FUNCTION private.fn_lf_harness_reuse_claim_guard_v1() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE v_c jsonb; v_claim jsonb := NEW.evidence_payload->'harness_reuse'; v_drop text[]; v_norm integer;
BEGIN
 IF v_claim IS NULL THEN RETURN NEW; END IF;
 v_c := private.lf_harness_reuse_candidate_core_v1(NEW.execution_id, NEW.step_id);
 SELECT s.normalization_version INTO v_norm FROM private.lf_harness_shadow_scope_v1 s
  JOIN public.lf_operation_execution e ON e.operation_code = s.operation_code WHERE e.execution_id = NEW.execution_id;
 SELECT array_agg(k.key_name) INTO v_drop FROM private.lf_harness_normalization_keys_v1 k WHERE k.normalization_version = v_norm;
 IF v_c->>'status' IS DISTINCT FROM 'CANDIDATE'
  OR v_claim->'source_attempt_id' IS DISTINCT FROM v_c #> '{claim,source_attempt_id}'
  OR v_claim->>'build_sha256' IS DISTINCT FROM v_c #>> '{claim,build_sha256}'
  OR v_claim->>'artifact_sha256' IS DISTINCT FROM v_c #>> '{claim,artifact_sha256}'
  OR private.lf_canonical_sha256_v1(NEW.evidence_payload - coalesce(v_drop, ARRAY[]::text[])) IS DISTINCT FROM v_c #>> '{claim,artifact_sha256}' THEN
  RAISE EXCEPTION 'LF_HARNESS_REUSE_CLAIM_INVALID:%:%', NEW.step_id, coalesce(v_c->>'reason', 'CLAIM_MISMATCH');
 END IF;
 RETURN NEW;
END $fn$;

CREATE TRIGGER trg_lf_harness_reuse_claim_guard_v1
 BEFORE INSERT OR UPDATE OF evidence_payload ON public.lf_operation_execution_steps
 FOR EACH ROW WHEN (NEW.evidence_payload ? 'harness_reuse') EXECUTE FUNCTION private.fn_lf_harness_reuse_claim_guard_v1();

-- 6. Ledger trigger uses the shared identity and records verified reuse as REUSE_ARTIFACT_REJUDGE.
CREATE OR REPLACE FUNCTION private.fn_lf_step_attempt_shadow_capture_v1() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE
 t0 timestamptz := clock_timestamp();
 v_exec public.lf_operation_execution%ROWTYPE;
 v_scope private.lf_harness_shadow_scope_v1%ROWTYPE;
 v_id jsonb; v_attempt_no integer; v_binding jsonb; v_drop text[];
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

  SELECT array_agg(k.key_name) INTO v_drop FROM private.lf_harness_normalization_keys_v1 k
   WHERE k.normalization_version = v_scope.normalization_version;
  v_artifact_jcs := private.lf_canonical_json_jcs_v1(NEW.evidence_payload - coalesce(v_drop, ARRAY[]::text[]));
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

REVOKE ALL ON FUNCTION private.lf_harness_build_identity_v1(public.lf_operation_execution,private.lf_harness_shadow_scope_v1,text,jsonb),
 private.lf_harness_reuse_candidate_core_v1(text,text), private.fn_lf_harness_reuse_claim_guard_v1(),
 public.lf_harness_reuse_candidate_v1(text,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.lf_harness_build_identity_v1(public.lf_operation_execution,private.lf_harness_shadow_scope_v1,text,jsonb),
 private.lf_harness_reuse_candidate_core_v1(text,text), private.fn_lf_harness_reuse_claim_guard_v1() FROM service_role;
GRANT EXECUTE ON FUNCTION public.lf_harness_reuse_candidate_v1(text,text) TO service_role;

-- 7. Activate the pilot on one target.
UPDATE private.lf_harness_shadow_scope_v1
 SET mode = 'REUSE_PILOT', reuse_targets = ARRAY['PERFIL-PROCESS-ARCHITECT-LF'], normalization_version = 2, updated_at = now()
 WHERE operation_code = 'CREACION_PERFIL_LF';

DO $post$
BEGIN
 IF (SELECT count(*) FROM private.lf_harness_normalization_keys_v1 WHERE normalization_version = 2) <> 26 THEN RAISE EXCEPTION 'HARNESS_REUSE_PILOT_POSTFLIGHT_NORM'; END IF;
 IF (SELECT mode || ':' || array_to_string(reuse_targets, ',') || ':' || normalization_version FROM private.lf_harness_shadow_scope_v1
     WHERE operation_code = 'CREACION_PERFIL_LF') <> 'REUSE_PILOT:PERFIL-PROCESS-ARCHITECT-LF:2' THEN RAISE EXCEPTION 'HARNESS_REUSE_PILOT_POSTFLIGHT_SCOPE'; END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_lf_harness_reuse_claim_guard_v1' AND tgenabled = 'O')
  OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_lf_step_attempt_shadow_capture_v1' AND tgenabled = 'O') THEN
  RAISE EXCEPTION 'HARNESS_REUSE_PILOT_POSTFLIGHT_TRIGGERS'; END IF;
 IF NOT has_function_privilege('service_role', 'public.lf_harness_reuse_candidate_v1(text,text)', 'EXECUTE')
  OR has_function_privilege('anon', 'public.lf_harness_reuse_candidate_v1(text,text)', 'EXECUTE') THEN
  RAISE EXCEPTION 'HARNESS_REUSE_PILOT_POSTFLIGHT_GRANTS'; END IF;
END $post$;
COMMIT;
