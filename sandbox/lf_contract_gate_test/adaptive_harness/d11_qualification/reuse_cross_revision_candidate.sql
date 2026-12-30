-- Inert candidate, loaded only in the disposable governed-reuse PG17 transaction.
-- No migration, history mutation, new registry, effect authority, or production install.
DO $scope$ BEGIN
 IF current_database()<>'lf_step_attempts_shadow_sandbox'
 OR current_setting('server_version_num')::integer NOT BETWEEN 170000 AND 179999
 THEN RAISE EXCEPTION 'CROSS_REVISION_REJUDGE_SANDBOX_REQUIRED'; END IF;
END $scope$;
CREATE FUNCTION private.lf_harness_classification_semantic_sha_v1(p_class private.lf_harness_step_class_v1)
RETURNS text LANGUAGE sql STABLE SET search_path=pg_catalog AS $sem$
 SELECT private.lf_canonical_sha256_v1(to_jsonb(p_class)-ARRAY['classification_version','classified_for_revision_sha256','created_at'])
$sem$;
REVOKE ALL ON FUNCTION private.lf_harness_classification_semantic_sha_v1(private.lf_harness_step_class_v1) FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION private.lf_harness_cross_revision_rejudge_allowed_v1(p_exec public.lf_operation_execution,p_scope private.lf_harness_shadow_scope_v1)
RETURNS boolean LANGUAGE sql STABLE SET search_path=pg_catalog AS $allow$
 SELECT p_scope.mode='REUSE_GOVERNED' AND private.lf_harness_reuse_scope_allowed_v1(p_exec,p_scope)
  AND (SELECT count(*)=1 FROM public.lf_operation_contracts c
      WHERE c.operation_code=p_exec.operation_code AND c.status='ACTIVE_ENFORCEMENT'
      AND c.contract_sha ~ '^[0-9a-f]{64}$'
      AND c.allowed->>'harness_reuse_scope_sha256'=private.lf_sha256_jsonb_v1(to_jsonb(p_scope)-'updated_at')
      AND c.allowed->>'harness_cross_revision_rejudge'='CLASSIFICATION_SEMANTICS_V1')
$allow$;
REVOKE ALL ON FUNCTION private.lf_harness_cross_revision_rejudge_allowed_v1(public.lf_operation_execution,private.lf_harness_shadow_scope_v1) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.lf_harness_build_identity_v1(p_exec lf_operation_execution, p_scope private.lf_harness_shadow_scope_v1, p_step_id text, p_evidence jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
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

 IF p_scope.mode='REUSE_GOVERNED' THEN
  -- Canonical admitted identity, not the Creator's historical resolver.
  -- Current contract read is safe only if its exact step hash matches the pin.
  v_rev:=(private.lf_execution_pin_current_v1(p_exec.execution_id,'OPERATION_REVISION')).pin_sha256;
  v_verifiable:=coalesce(v_rev ~ '^[0-9a-f]{64}$'
   AND v_rev=public.lf_operation_revision_sha256_v1(p_exec.operation_code)
   AND v_class.classified_for_revision_sha256=v_rev
   AND (private.lf_execution_pin_current_v1(p_exec.execution_id,'STEP_CONTRACT_SET')).pin_payload->'steps'->>p_step_id
      =private.lf_step_contract_set_v1(p_exec.operation_code)->>p_step_id
   AND private.lf_harness_reuse_scope_allowed_v1(p_exec,p_scope),false);
  v_source:=CASE WHEN v_verifiable THEN 'PINNED_REVISION' ELSE 'UNVERIFIABLE_REVISION' END;
 ELSE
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
 IF p_scope.mode='REUSE_GOVERNED' THEN
  -- Separate canonical builds from historical pilot identities. Exact
  -- artifact target and classification/dependency identities travel in the hash.
  v_inputs:=v_inputs||jsonb_build_object('identity_basis','CANONICAL_EXECUTION_PINS',
   'operation_code',p_exec.operation_code,'target_type',p_exec.target_type,
   'target_code',p_exec.target_code,'target_repo',p_exec.target_repo,'target_path',p_exec.target_path,
   'classification_version',p_scope.classification_version,'dependency_version',p_scope.dependency_version,
   'normalization_version',p_scope.normalization_version);
  -- Only exact, explicitly governed scopes opt in. Classification versions
  -- remain immutable provenance; compatible semantics identify the worker build.
  IF private.lf_harness_cross_revision_rejudge_allowed_v1(p_exec,p_scope) THEN
   v_inputs := (v_inputs-'classification_version') || jsonb_build_object(
    'identity_basis','CANONICAL_COMPATIBLE_BUILD_V1',
    'classification_semantic_sha256',private.lf_harness_classification_semantic_sha_v1(v_class));
  END IF;
 END IF;
 RETURN jsonb_build_object('build_sha256', private.lf_canonical_sha256_v1(v_inputs), 'build_inputs', v_inputs,
  'complete', jsonb_array_length(v_missing) = 0, 'missing', v_missing, 'dependency_source', v_dep_source,
  'contract_source', v_source, 'identity_verifiable', v_verifiable, 'operation_revision_sha256', v_rev,
  'contract', v_contract, 'judge', v_judge,
  'effect_class', v_class.effect_class, 'never_reuse', v_class.never_reuse, 'facets', v_class.facets);
END $function$;

CREATE OR REPLACE FUNCTION private.lf_harness_reuse_candidate_core_v1(p_execution_id text, p_step_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_exec public.lf_operation_execution%ROWTYPE; v_scope private.lf_harness_shadow_scope_v1%ROWTYPE;
 v_id jsonb; v_src private.lf_operation_step_attempts_v1%ROWTYPE; v_row jsonb; v_art jsonb; v_norm integer;
 v_status text; v_clean text; v_up record; v_up_row public.lf_operation_execution_steps%ROWTYPE;
BEGIN
 SELECT * INTO v_exec FROM public.lf_operation_execution WHERE execution_id = p_execution_id;
 SELECT * INTO v_scope FROM private.lf_harness_shadow_scope_v1
  WHERE operation_code = v_exec.operation_code AND enabled;
 IF NOT FOUND OR private.lf_harness_reuse_scope_allowed_v1(v_exec,v_scope) IS NOT TRUE THEN
  RETURN jsonb_build_object('status','NO_CANDIDATE','reason',CASE WHEN v_scope.mode='REUSE_GOVERNED'
    THEN 'GOVERNED_REUSE_SCOPE_UNATTESTED' ELSE 'NOT_IN_PILOT_SCOPE' END); END IF;
 IF v_scope.mode='REUSE_GOVERNED' AND v_exec.status<>'IN_PROGRESS' THEN
  RETURN jsonb_build_object('status','NO_CANDIDATE','reason','EXECUTION_NOT_IN_PROGRESS'); END IF;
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
    AND (v_scope.mode<>'REUSE_GOVERNED' OR (
      a.contract_source='PINNED_REVISION'
      AND ((v_id#>>'{build_inputs,identity_basis}'='CANONICAL_EXECUTION_PINS'
         AND a.classification_version=v_scope.classification_version)
        OR (v_id#>>'{build_inputs,identity_basis}'='CANONICAL_COMPATIBLE_BUILD_V1'
         AND a.build_inputs->>'identity_basis'='CANONICAL_COMPATIBLE_BUILD_V1'
         AND EXISTS (SELECT 1 FROM private.lf_harness_step_class_v1 historic
           WHERE historic.operation_code=a.operation_code AND historic.step_id=a.step_id
             AND historic.classification_version=a.classification_version
             AND historic.classified_for_revision_sha256=a.operation_revision_sha256
             AND historic.effect_class='COGNITIVE_RESULT' AND historic.never_reuse IS FALSE
             AND private.lf_harness_classification_semantic_sha_v1(historic)
               =v_id#>>'{build_inputs,classification_semantic_sha256}')))
      AND a.dependency_version=v_scope.dependency_version AND a.effect_class='COGNITIVE_RESULT'
      AND EXISTS (SELECT 1 FROM public.lf_operation_execution s WHERE s.execution_id=a.execution_id
        AND s.target_type=v_exec.target_type AND s.target_repo IS NOT DISTINCT FROM v_exec.target_repo
        AND s.target_path IS NOT DISTINCT FROM v_exec.target_path
        AND a.operation_revision_sha256=(private.lf_execution_pin_current_v1(s.execution_id,'OPERATION_REVISION')).pin_sha256
        AND (private.lf_execution_pin_current_v1(s.execution_id,'STEP_CONTRACT_SET')).pin_payload->'steps'->>p_step_id
            =(private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).pin_payload->'steps'->>p_step_id)))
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
END $function$;

