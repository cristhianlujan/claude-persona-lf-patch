-- LF Adaptive Harness, capability 5: automatic recovery for the Creator (CREACION_PERFIL_LF), on existing LF pieces.
-- A read-only recovery plan (LF_HARNESS_RECOVERY_PLAN_V1) for one execution. It tells the continuation which steps are
-- done, which prior build can be offered again (always re-judged), and which must be rebuilt and why: the step contract
-- changed, an input changed, or a step it depends on is rebuilt (dirty propagation over the build identity's own
-- upstream keys). Only dirty nodes are rebuilt; nothing else is decided here. Each REUSE_READY step carries the exact
-- claim the existing continuation accepts, so the plan is executed step by step with the existing capabilities.
-- It reuses the build identity, the reuse candidate and the pinned-revision context; it writes nothing, grants nothing,
-- never transfers approvals or effects, and every offered build still goes through the judge and the claim guard.
-- When the pinned revision no longer resolves, the existing successor route (LF_SKILL_OPEN_SUCCESSOR_EXECUTION) is the
-- recovery action; this plan does not open executions.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_recovery_plan_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_RECOVERY_TRAIN_AUTHORITY_REQUIRED'; END IF;
END $authority$;

DO $preflight$
BEGIN
 IF to_regprocedure('private.lf_harness_build_identity_v1(public.lf_operation_execution,private.lf_harness_shadow_scope_v1,text,jsonb)') IS NULL
  OR to_regprocedure('private.lf_harness_reuse_candidate_core_v1(text,text)') IS NULL
  OR to_regprocedure('private.lf_harness_manifest_locate_v1(jsonb,jsonb,text)') IS NULL
  OR to_regprocedure('public.lf_creator_pinned_context_v1(text)') IS NULL
  OR to_regclass('private.lf_operation_step_attempts_v1') IS NULL THEN
  RAISE EXCEPTION 'HARNESS_RECOVERY_PREFLIGHT_DEPENDENCY_MISSING'; END IF;
 IF to_regprocedure('public.lf_harness_recovery_plan_v1(text)') IS NOT NULL THEN
  RAISE EXCEPTION 'HARNESS_RECOVERY_ALREADY_PRESENT'; END IF;
END $preflight$;

CREATE FUNCTION public.lf_harness_recovery_plan_v1(p_execution_id text) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE
 v_exec public.lf_operation_execution%ROWTYPE; v_scope private.lf_harness_shadow_scope_v1%ROWTYPE; v_in_scope boolean;
 v_rev_state text := 'NOT_PINNED'; v_ctx jsonb; v_action text; v_steps jsonb := '[]'::jsonb; v_dirty text[] := '{}';
 v_st record; v_row public.lf_operation_execution_steps%ROWTYPE; v_clean text; v_id jsonb; v_cand jsonb;
 v_src private.lf_operation_step_attempts_v1%ROWTYPE; v_cur jsonb; v_old jsonb; v_k record; v_reasons jsonb;
 v_decision text; v_cursor text; v_err text;
BEGIN
 SELECT * INTO v_exec FROM public.lf_operation_execution WHERE execution_id = p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_HARNESS_RECOVERY_PLAN_V1','execution_id',p_execution_id,'status','NOT_FOUND'); END IF;
 IF v_exec.operation_code <> 'CREACION_PERFIL_LF' THEN
  RETURN jsonb_build_object('schema_version','LF_HARNESS_RECOVERY_PLAN_V1','execution_id',p_execution_id,'status','OPERATION_NOT_SUPPORTED'); END IF;
 SELECT * INTO v_scope FROM private.lf_harness_shadow_scope_v1 WHERE operation_code = v_exec.operation_code AND enabled;
 v_in_scope := FOUND AND v_scope.mode = 'REUSE_PILOT' AND v_exec.target_code = ANY (v_scope.reuse_targets);

 -- Pinned revision: an execution bound to a revision that no longer resolves is recovered by its successor.
 IF FOUND AND v_scope.input_locators ? 'OPERATION_REVISION'
  AND private.lf_harness_manifest_locate_v1(v_exec.manifest, v_scope.input_locators, 'OPERATION_REVISION') IS NOT NULL THEN
  BEGIN v_ctx := public.lf_creator_pinned_context_v1(p_execution_id); EXCEPTION WHEN OTHERS THEN v_ctx := NULL; END;
  v_rev_state := CASE WHEN v_ctx IS NULL THEN 'STALE' ELSE 'CURRENT' END;
 END IF;
 v_action := CASE WHEN v_exec.status <> 'IN_PROGRESS' THEN 'NONE_EXECUTION_NOT_IN_PROGRESS'
  WHEN v_rev_state = 'STALE' THEN 'OPEN_SUCCESSOR_EXECUTION' ELSE 'CONTINUE_SAME_EXECUTION' END;

 FOR v_st IN SELECT s.step_id, s.execution_order FROM public.lf_operation_steps s
   WHERE s.operation_code = v_exec.operation_code AND s.active IS TRUE AND s.execution_order IS NOT NULL ORDER BY s.execution_order LOOP
  v_reasons := '[]'::jsonb; v_cand := NULL; v_id := NULL; v_src := NULL;
  SELECT b.clean_result_value INTO v_clean FROM public.lf_operation_step_judge_bindings b
   WHERE b.operation_code = v_exec.operation_code AND b.step_id = v_st.step_id AND b.status = 'ACTIVE_ENFORCEMENT';
  SELECT s.* INTO v_row FROM public.lf_operation_execution_steps s
   WHERE s.execution_id = p_execution_id AND s.step_id = v_st.step_id ORDER BY s.observed_at DESC NULLS LAST LIMIT 1;
  IF FOUND AND v_clean IS NOT NULL AND v_row.status = v_clean THEN
   v_steps := v_steps || jsonb_build_object('step_id',v_st.step_id,'execution_order',v_st.execution_order,'decision','DONE');
   CONTINUE;
  END IF;
  IF NOT v_in_scope THEN
   v_decision := 'BUILD'; v_reasons := '["NOT_IN_PILOT_SCOPE"]';
  ELSE
   BEGIN
    v_id := private.lf_harness_build_identity_v1(v_exec, v_scope, v_st.step_id, '{}'::jsonb);
   EXCEPTION WHEN OTHERS THEN v_err := split_part(SQLERRM, ':', 1); v_id := NULL; END;
   IF v_id IS NULL THEN
    v_decision := 'BUILD'; v_reasons := jsonb_build_array(coalesce(v_err,'BUILD_IDENTITY_UNAVAILABLE'));
   ELSIF v_id->>'effect_class' <> 'COGNITIVE_RESULT' OR (v_id->>'never_reuse')::boolean
    OR EXISTS (SELECT 1 FROM jsonb_array_elements(v_id->'facets') f WHERE (f->>'always_rerun')::boolean) THEN
    -- Effects, authorizations and deterministic reads always run again; their unchanged output keeps dependents clean.
    v_decision := 'RERUN_ALWAYS'; v_reasons := jsonb_build_array(CASE WHEN v_id->>'effect_class' <> 'COGNITIVE_RESULT'
      THEN 'EFFECT_CLASS:' || (v_id->>'effect_class') WHEN (v_id->>'never_reuse')::boolean THEN 'NEVER_REUSE' ELSE 'FACET_RERUN_REQUIRED' END);
   ELSIF NOT (v_id->>'identity_verifiable')::boolean THEN
    v_decision := 'BUILD'; v_reasons := '["REVISION_IDENTITY_UNVERIFIABLE"]';
   ELSE
    v_cand := private.lf_harness_reuse_candidate_core_v1(p_execution_id, v_st.step_id);
    IF v_cand->>'status' = 'CANDIDATE' THEN
     v_decision := 'REUSE_READY';
    ELSE
     v_cur := v_id->'build_inputs';
     -- Closest prior clean build of this target: same contract, mode and non-step inputs first; then the latest one.
     SELECT a.* INTO v_src FROM private.lf_operation_step_attempts_v1 a
      WHERE a.operation_code = v_exec.operation_code AND a.target_code = v_exec.target_code AND a.step_id = v_st.step_id
        AND a.execution_id <> p_execution_id AND a.outcome = 'CLEAN' AND a.build_inputs_complete AND a.identity_verifiable
        AND a.normalization_version = v_scope.normalization_version
      ORDER BY (a.build_inputs->>'worker_contract_sha256' IS NOT DISTINCT FROM v_cur->>'worker_contract_sha256'
                AND a.build_inputs->>'execution_mode' IS NOT DISTINCT FROM v_cur->>'execution_mode'
                AND a.build_inputs->>'model_id' IS NOT DISTINCT FROM v_cur->>'model_id'
                AND NOT EXISTS (SELECT 1 FROM jsonb_each(a.build_inputs->'upstream') u
                  WHERE u.key NOT LIKE 'step:%' AND u.value IS DISTINCT FROM v_cur #> ARRAY['upstream',u.key])) DESC,
               a.attempt_id DESC LIMIT 1;
     IF v_src.attempt_id IS NULL THEN
      v_decision := 'BUILD'; v_reasons := '["NO_SOURCE"]';
     ELSE
      v_old := v_src.build_inputs;
      IF v_old->>'worker_contract_sha256' IS DISTINCT FROM v_cur->>'worker_contract_sha256' THEN v_reasons := v_reasons || '"DIRTY_CONTRACT"'; END IF;
      IF v_old->>'execution_mode' IS DISTINCT FROM v_cur->>'execution_mode' OR v_old->>'model_id' IS DISTINCT FROM v_cur->>'model_id' THEN
       v_reasons := v_reasons || '"DIRTY_MODE"'; END IF;
      FOR v_k IN SELECT u.key, u.value FROM jsonb_each(v_old->'upstream') u ORDER BY u.key LOOP
       IF v_k.key LIKE 'step:%' THEN
        IF substr(v_k.key, 6) = ANY (v_dirty) THEN v_reasons := v_reasons || to_jsonb('DIRTY_UPSTREAM:' || substr(v_k.key, 6));
        ELSIF v_cur->'upstream' ? v_k.key AND v_cur #> ARRAY['upstream',v_k.key] IS DISTINCT FROM v_k.value THEN
         v_reasons := v_reasons || to_jsonb('DIRTY_UPSTREAM:' || substr(v_k.key, 6)); END IF;
       ELSIF v_cur #> ARRAY['upstream',v_k.key] IS DISTINCT FROM v_k.value THEN
        v_reasons := v_reasons || to_jsonb('DIRTY_INPUT:' || v_k.key); END IF;
      END LOOP;
      IF jsonb_array_length(v_reasons) > 0 THEN v_decision := 'BUILD';
      ELSIF (v_id->>'complete')::boolean THEN
       -- Same identity but the candidate was withdrawn (source or upstream row no longer verifiable): rebuild.
       v_decision := 'BUILD'; v_reasons := jsonb_build_array(coalesce(v_cand->>'reason','CANDIDATE_WITHDRAWN'));
      ELSE
       -- Upstream not built yet in this execution but unchanged so far: the prior build is expected to be offered.
       v_decision := 'REUSE_EXPECTED';
      END IF;
     END IF;
    END IF;
   END IF;
  END IF;
  IF v_decision = 'BUILD' THEN v_dirty := v_dirty || v_st.step_id; END IF;
  IF v_cursor IS NULL THEN v_cursor := v_st.step_id; END IF;
  v_steps := v_steps || jsonb_strip_nulls(jsonb_build_object('step_id',v_st.step_id,'execution_order',v_st.execution_order,
   'decision',v_decision,'reasons',CASE WHEN jsonb_array_length(v_reasons) > 0 THEN v_reasons END,
   'judge_required',true,'current_status',v_row.status,
   'source_attempt_id',coalesce((v_cand #>> '{claim,source_attempt_id}')::bigint, v_src.attempt_id),
   -- Executable through the existing reuse path: the claim the continuation submits (the guard re-verifies it at write
   -- time and the judge evaluates the artifact for this execution).
   'reuse_claim',CASE WHEN v_decision = 'REUSE_READY' THEN v_cand->'claim' END,
   'source_execution_id',coalesce(v_cand->>'source_execution_id', v_src.execution_id)));
  v_row := NULL;
 END LOOP;

 RETURN jsonb_build_object('schema_version','LF_HARNESS_RECOVERY_PLAN_V1','execution_id',p_execution_id,'status','PLANNED',
  'execution_status',v_exec.status,'target_code',v_exec.target_code,'in_reuse_scope',v_in_scope,
  'revision_state',v_rev_state,'recovery_action',v_action,
  'recovery_route',CASE WHEN v_action = 'OPEN_SUCCESSOR_EXECUTION' THEN 'LF_SKILL_OPEN_SUCCESSOR_EXECUTION' END,
  'cursor',v_cursor,
  'summary',(SELECT jsonb_object_agg(d, n) FROM (SELECT x->>'decision' d, count(*) n FROM jsonb_array_elements(v_steps) x GROUP BY 1) q),
  'rebuild_steps',to_jsonb(v_dirty),
  'steps',v_steps,
  'guarantees',jsonb_build_object('read_only',true,'judge_required_for_every_build',true,
   'approvals_transferred',false,'effects_transferred',false));
END $fn$;

REVOKE ALL ON FUNCTION public.lf_harness_recovery_plan_v1(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_harness_recovery_plan_v1(text) TO service_role;
COMMENT ON FUNCTION public.lf_harness_recovery_plan_v1(text) IS
 'LF Adaptive Harness capability 5: read-only recovery plan for a Creator execution (dirty-node rebuild, re-judge always, successor route on stale revision).';

DO $postflight$
BEGIN
 IF has_function_privilege('anon','public.lf_harness_recovery_plan_v1(text)','EXECUTE')
  OR has_function_privilege('authenticated','public.lf_harness_recovery_plan_v1(text)','EXECUTE')
  OR NOT has_function_privilege('service_role','public.lf_harness_recovery_plan_v1(text)','EXECUTE')
  OR (SELECT provolatile FROM pg_proc WHERE oid='public.lf_harness_recovery_plan_v1(text)'::regprocedure) <> 's' THEN
  RAISE EXCEPTION 'HARNESS_RECOVERY_POSTFLIGHT_FAILED'; END IF;
END $postflight$;
COMMIT;
