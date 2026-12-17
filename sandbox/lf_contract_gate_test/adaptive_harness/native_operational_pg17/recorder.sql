-- Exact existing common recorder, canonical identity and normative evaluator.
-- Local PG17 sandbox only. Unrelated operation-specific branches are not installed.
SET check_function_bodies=off;
CREATE OR REPLACE FUNCTION private.lf_canonical_json_jcs_v1(p jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE PARALLEL SAFE STRICT
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE t text := jsonb_typeof(p);
BEGIN
 IF t = 'object' THEN
  -- UTF-16 code-unit order. For objects whose keys are all in the BMP, UTF-8 byte order is identical.
  IF EXISTS (SELECT 1 FROM jsonb_object_keys(p) k WHERE k ~ '[\U00010000-\U0010FFFF]') THEN
   RETURN '{' || coalesce((SELECT string_agg(to_json(e.key)::text || ':' || private.lf_canonical_json_jcs_v1(e.value), ','
     ORDER BY private.lf_jcs_utf16_key_v1(e.key)) FROM jsonb_each(p) e), '') || '}';
  END IF;
  RETURN '{' || coalesce((SELECT string_agg(to_json(e.key)::text || ':' || private.lf_canonical_json_jcs_v1(e.value), ','
    ORDER BY convert_to(e.key,'UTF8')) FROM jsonb_each(p) e), '') || '}';
 ELSIF t = 'array' THEN
  RETURN '[' || coalesce((SELECT string_agg(private.lf_canonical_json_jcs_v1(a.v), ',' ORDER BY a.o)
    FROM jsonb_array_elements(p) WITH ORDINALITY AS a(v,o)), '') || ']';
 ELSIF t = 'number' THEN
  RETURN private.lf_jcs_number_v1(p);
 ELSIF t = 'string' THEN
  RETURN to_json(p #>> '{}')::text;
 END IF;
 RETURN p::text;  -- true, false, null
END $function$;

CREATE OR REPLACE FUNCTION private.lf_canonical_sha256_v1(p jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE PARALLEL SAFE STRICT
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT encode(extensions.digest(convert_to(private.lf_canonical_json_jcs_v1(p),'UTF8'),'sha256'),'hex')
$function$;

CREATE OR REPLACE FUNCTION private.lf_jcs_number_v1(p_number jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE PARALLEL SAFE STRICT
 SET search_path TO 'pg_catalog'
 SET extra_float_digits TO '1'
AS $function$
DECLARE x float8; s text; mant text; ip text; fp text; digits text; stripped text; e integer; pt integer; k integer;
BEGIN
 IF jsonb_typeof(p_number) IS DISTINCT FROM 'number' THEN RAISE EXCEPTION 'LF_JCS_NOT_A_NUMBER'; END IF;
 x := (p_number #>> '{}')::float8;  -- correctly rounded; out-of-range raises
 IF x = 0 THEN RETURN '0'; END IF;
 IF x < 0 THEN RETURN '-' || private.lf_jcs_number_v1(to_jsonb(-x)); END IF;
 s := x::text;  -- shortest round-trip digits (extra_float_digits > 0)
 mant := split_part(s,'e',1);
 e := CASE WHEN position('e' IN s) > 0 THEN split_part(s,'e',2)::integer ELSE 0 END;
 ip := split_part(mant,'.',1); fp := split_part(mant,'.',2);
 digits := ip || fp; pt := length(ip) + e;
 stripped := ltrim(digits,'0'); pt := pt - (length(digits) - length(stripped));
 stripped := rtrim(stripped,'0'); k := length(stripped);
 IF k <= pt AND pt <= 21 THEN RETURN stripped || repeat('0', pt - k); END IF;
 IF 0 < pt AND pt <= 21 THEN RETURN left(stripped, pt) || '.' || substr(stripped, pt + 1); END IF;
 IF -6 < pt AND pt <= 0 THEN RETURN '0.' || repeat('0', -pt) || stripped; END IF;
 RETURN left(stripped,1) || CASE WHEN k > 1 THEN '.' || substr(stripped,2) ELSE '' END
  || 'e' || CASE WHEN pt - 1 >= 0 THEN '+' ELSE '-' END || abs(pt - 1)::text;
END $function$;

CREATE OR REPLACE FUNCTION private.lf_jcs_utf16_key_v1(p_key text)
 RETURNS bytea
 LANGUAGE sql
 IMMUTABLE PARALLEL SAFE STRICT
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce(string_agg(CASE WHEN cp < 65536 THEN decode(lpad(to_hex(cp),4,'0'),'hex')
   ELSE decode(lpad(to_hex(55296 + ((cp - 65536) >> 10)),4,'0') || lpad(to_hex(56320 + ((cp - 65536) & 1023)),4,'0'),'hex') END,
   ''::bytea ORDER BY o), ''::bytea)
 FROM (SELECT ascii(c) AS cp, o FROM regexp_split_to_table(p_key,'') WITH ORDINALITY AS t(c,o)) z
$function$;

CREATE OR REPLACE FUNCTION private.lf_harness_artifact_bind_v1(p_artifact jsonb, p_execution_id text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT replace(p_artifact::text, '{{LF_HARNESS_SELF_EXECUTION_ID}}', p_execution_id)::jsonb
$function$;

CREATE OR REPLACE FUNCTION private.lf_harness_artifact_v1(p_evidence jsonb, p_execution_id text, p_normalization_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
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
END $function$;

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
 END IF;
 RETURN jsonb_build_object('build_sha256', private.lf_canonical_sha256_v1(v_inputs), 'build_inputs', v_inputs,
  'complete', jsonb_array_length(v_missing) = 0, 'missing', v_missing, 'dependency_source', v_dep_source,
  'contract_source', v_source, 'identity_verifiable', v_verifiable, 'operation_revision_sha256', v_rev,
  'contract', v_contract, 'judge', v_judge,
  'effect_class', v_class.effect_class, 'never_reuse', v_class.never_reuse, 'facets', v_class.facets);
END $function$;

CREATE OR REPLACE FUNCTION private.lf_harness_manifest_locate_v1(p_manifest jsonb, p_locators jsonb, p_kind text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE PARALLEL SAFE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT p_manifest #>> ARRAY(SELECT jsonb_array_elements_text(l.path))
 FROM jsonb_array_elements(coalesce(p_locators -> p_kind, '[]'::jsonb)) WITH ORDINALITY AS l(path, o)
 WHERE p_manifest #>> ARRAY(SELECT jsonb_array_elements_text(l.path)) IS NOT NULL
 ORDER BY l.o LIMIT 1
$function$;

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
      a.contract_source='PINNED_REVISION' AND a.classification_version=v_scope.classification_version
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

CREATE OR REPLACE FUNCTION private.lf_harness_reuse_scope_allowed_v1(p_exec lf_operation_execution, p_scope private.lf_harness_shadow_scope_v1)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE n bigint; h text;
BEGIN
 IF p_scope.enabled IS NOT TRUE OR p_scope.operation_code IS DISTINCT FROM p_exec.operation_code
  OR (p_exec.target_code=ANY(p_scope.reuse_targets)) IS NOT TRUE THEN RETURN false; END IF;
 IF p_scope.mode='REUSE_PILOT' THEN RETURN true; END IF;
 IF p_scope.mode IS DISTINCT FROM 'REUSE_GOVERNED' THEN RETURN false; END IF;
 -- No additional registry or caller-provided authority. The operation
 -- contract attests the complete scope, including versions and locators.
 h:=private.lf_sha256_jsonb_v1(to_jsonb(p_scope)-'updated_at');
 SELECT count(*) INTO n FROM public.lf_operation_contracts c
 WHERE c.operation_code=p_exec.operation_code AND c.status='ACTIVE_ENFORCEMENT'
   AND c.allowed->>'harness_reuse_scope_sha256'=h AND c.contract_sha ~ '^[0-9a-f]{64}$';
 RETURN n=1;
END $function$;

CREATE OR REPLACE FUNCTION private.lf_harness_step_contract_sha256_v1(p_exec lf_operation_execution, p_step_id text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
 SELECT private.lf_canonical_sha256_v1(e - 'source') FROM private.lf_harness_effective_step_contract_v1(p_exec, p_step_id) e $function$;

CREATE OR REPLACE FUNCTION private.lf_harness_typed_check_v1(p_contract jsonb, p_evidence jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e jsonb := '[]'::jsonb; k text; v jsonb; t text; i integer; x jsonb;
BEGIN
 IF jsonb_typeof(p_evidence) IS DISTINCT FROM 'object' THEN
  RETURN jsonb_build_array(jsonb_build_object('code','EVIDENCE_NOT_OBJECT','path','$','expected','object','observed',coalesce(jsonb_typeof(p_evidence),'absent'))); END IF;
 k := CASE WHEN jsonb_typeof(p_contract #> '{pass_condition,must_have_evidence}') = 'string' THEN p_contract #>> '{pass_condition,must_have_evidence}' END;
 IF k IS NOT NULL AND p_evidence ? k AND jsonb_typeof(p_evidence->k) <> 'null' THEN
  v := p_evidence->k; t := jsonb_typeof(v);
  IF t NOT IN ('object','array') THEN
   e := e || jsonb_build_object('code','PRIMARY_EVIDENCE_NOT_STRUCTURED','path','$.'||k,'expected','object|array','observed',t);
  ELSIF (t = 'object' AND v = '{}'::jsonb) OR (t = 'array' AND jsonb_array_length(v) = 0) THEN
   e := e || jsonb_build_object('code','PRIMARY_EVIDENCE_EMPTY','path','$.'||k,'expected','non-empty','observed',t); END IF;
 END IF;
 IF p_evidence ? 'step_result' AND jsonb_typeof(p_evidence->'step_result') <> 'string' THEN
  e := e || jsonb_build_object('code','ENVELOPE_TYPE','path','$.step_result','expected','string','observed',jsonb_typeof(p_evidence->'step_result')); END IF;
 IF p_evidence ? 'blocking_codes' THEN
  IF jsonb_typeof(p_evidence->'blocking_codes') <> 'array' THEN
   e := e || jsonb_build_object('code','ENVELOPE_TYPE','path','$.blocking_codes','expected','array<string>','observed',jsonb_typeof(p_evidence->'blocking_codes'));
  ELSE
   FOR x, i IN SELECT a.value, a.ordinality - 1 FROM jsonb_array_elements(p_evidence->'blocking_codes') WITH ORDINALITY a LOOP
    IF jsonb_typeof(x) <> 'string' THEN e := e || jsonb_build_object('code','ENVELOPE_TYPE','path','$.blocking_codes['||i||']','expected','string','observed',jsonb_typeof(x)); END IF;
   END LOOP;
  END IF;
 END IF;
 IF p_evidence ? 'consumed_refs' THEN
  IF jsonb_typeof(p_evidence->'consumed_refs') <> 'array' THEN
   e := e || jsonb_build_object('code','CONSUMED_REFS_TYPE','path','$.consumed_refs','expected','array','observed',jsonb_typeof(p_evidence->'consumed_refs'));
  ELSE
   FOR x, i IN SELECT a.value, a.ordinality - 1 FROM jsonb_array_elements(p_evidence->'consumed_refs') WITH ORDINALITY a LOOP
    IF NOT ((jsonb_typeof(x) = 'string' AND x #>> '{}' <> '') OR (jsonb_typeof(x) = 'object' AND jsonb_typeof(x->'step_id') = 'string' AND x->>'step_id' <> '')) THEN
     e := e || jsonb_build_object('code','CONSUMED_REFS_TYPE','path','$.consumed_refs['||i||']','expected','step_id string|{step_id}','observed',jsonb_typeof(x)); END IF;
   END LOOP;
  END IF;
 END IF;
 IF p_evidence ? 'harness_telemetry' THEN
  IF jsonb_typeof(p_evidence->'harness_telemetry') <> 'object' THEN
   e := e || jsonb_build_object('code','TELEMETRY_TYPE','path','$.harness_telemetry','expected','object','observed',jsonb_typeof(p_evidence->'harness_telemetry'));
  ELSE
   FOR k IN SELECT unnest(ARRAY['worker','judge']) LOOP
    v := p_evidence #> ARRAY['harness_telemetry',k];
    CONTINUE WHEN v IS NULL;
    IF jsonb_typeof(v) <> 'object' THEN e := e || jsonb_build_object('code','TELEMETRY_TYPE','path','$.harness_telemetry.'||k,'expected','object','observed',jsonb_typeof(v)); CONTINUE; END IF;
    FOR t IN SELECT unnest(ARRAY['tokens_in','tokens_out','model_calls','ms']) LOOP
     IF v ? t AND NOT (jsonb_typeof(v->t) = 'number' AND (v->>t)::numeric >= 0) THEN
      e := e || jsonb_build_object('code','TELEMETRY_TYPE','path','$.harness_telemetry.'||k||'.'||t,'expected','number>=0','observed',jsonb_typeof(v->t)); END IF;
    END LOOP;
   END LOOP;
  END IF;
 END IF;
 RETURN e;
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_eval_v1(c jsonb, e jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
DECLARE a jsonb; b jsonb; v jsonb; x numeric; y numeric; d numeric; it jsonb;
BEGIN
  IF c IS NULL OR jsonb_typeof(c) <> 'object' THEN RAISE EXCEPTION 'NUCLEO_EVAL_NODO_INVALIDO: %', c; END IF;
  IF c ? 'lit' THEN RETURN c->'lit'; END IF;
  IF c ? 'param' THEN
    v := to_jsonb(plataforma.nucleo_param_valor_v1(c->>'param'));
    IF v IS NULL OR v = 'null'::jsonb THEN RAISE EXCEPTION 'NUCLEO_EVAL_PARAM_INEXISTENTE: %', c->>'param'; END IF;
    RETURN CASE WHEN (v #>> '{}') ~ '^-?[0-9]+(\.[0-9]+)?$' THEN to_jsonb((v #>> '{}')::numeric) ELSE v END;
  END IF;
  IF c ? 'hecho' THEN
    v := e->(c->>'hecho');
    IF v IS NULL THEN RAISE EXCEPTION 'NUCLEO_EVAL_HECHO_SIN_VALOR: %', c->>'hecho'; END IF;
    IF jsonb_typeof(v) = 'object' AND v ? 'param' THEN
      RETURN to_jsonb(plataforma.nucleo_param_valor_v1(v->>'param')::numeric + COALESCE((v->>'mas')::numeric, 0));
    END IF;
    RETURN v;
  END IF;
  IF c->>'op' IS NULL OR c->>'op' NOT IN ('y','o','no','=','!=','>','>=','<','<=','+','-','*','/','max','min','suma','redondeo') THEN
    RAISE EXCEPTION 'NUCLEO_EVAL_OPERADOR_INVALIDO: %', c->>'op';
  END IF;
  IF c->>'op' = 'no' THEN RETURN to_jsonb(NOT (plataforma.nucleo_eval_v1(c->'izq', e))::text::boolean); END IF;
  -- Cálculo: suma de una lista (opcionalmente de un campo de cada elemento)
  IF c->>'op' = 'suma' THEN
    a := plataforma.nucleo_eval_v1(c->'lista', e);
    IF jsonb_typeof(a) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'NUCLEO_EVAL_LISTA_INVALIDA: %', a; END IF;
    x := 0;
    FOR it IN SELECT value FROM jsonb_array_elements(a) LOOP
      v := CASE WHEN c ? 'campo' THEN it->(c->>'campo') ELSE it END;
      IF jsonb_typeof(v) IS DISTINCT FROM 'number' THEN RAISE EXCEPTION 'NUCLEO_EVAL_NO_NUMERICO: % en la lista', coalesce(v::text, 'ausente'); END IF;
      x := x + (v #>> '{}')::numeric;
    END LOOP;
    RETURN to_jsonb(x);
  END IF;
  a := plataforma.nucleo_eval_v1(c->'izq', e);
  -- Cálculo: redondeo a los decimales indicados por un parámetro
  IF c->>'op' = 'redondeo' THEN
    b := plataforma.nucleo_eval_v1(c->'decimales', e);
    IF jsonb_typeof(a) IS DISTINCT FROM 'number' THEN RAISE EXCEPTION 'NUCLEO_EVAL_NO_NUMERICO: %', a; END IF;
    IF jsonb_typeof(b) IS DISTINCT FROM 'number' OR (b #>> '{}')::numeric NOT BETWEEN 0 AND 10
       OR (b #>> '{}')::numeric <> trunc((b #>> '{}')::numeric) THEN
      RAISE EXCEPTION 'NUCLEO_EVAL_DECIMALES_INVALIDOS: %', b;
    END IF;
    x := (a #>> '{}')::numeric; d := power(10::numeric, (b #>> '{}')::int);
    RETURN to_jsonb(round(CASE c->>'modo' WHEN 'piso' THEN floor(x * d) / d WHEN 'techo' THEN ceil(x * d) / d ELSE round(x, (b #>> '{}')::int) END, (b #>> '{}')::int));
  END IF;
  b := plataforma.nucleo_eval_v1(c->'der', e);
  IF c->>'op' IN ('+','-','*','/','max','min') THEN
    IF jsonb_typeof(a) IS DISTINCT FROM 'number' OR jsonb_typeof(b) IS DISTINCT FROM 'number' THEN
      RAISE EXCEPTION 'NUCLEO_EVAL_NO_NUMERICO: % % %', a, c->>'op', b;
    END IF;
    x := (a #>> '{}')::numeric; y := (b #>> '{}')::numeric;
    IF c->>'op' = '/' AND y = 0 THEN RAISE EXCEPTION 'NUCLEO_EVAL_DIVISION_CERO: % / 0', x; END IF;
    RETURN to_jsonb(CASE c->>'op' WHEN '+' THEN x + y WHEN '-' THEN x - y WHEN '*' THEN x * y WHEN '/' THEN x / y
                                  WHEN 'max' THEN greatest(x, y) ELSE least(x, y) END);
  END IF;
  RETURN to_jsonb(CASE c->>'op'
    WHEN 'y'  THEN a::text::boolean AND b::text::boolean
    WHEN 'o'  THEN a::text::boolean OR b::text::boolean
    WHEN '='  THEN a = b
    WHEN '!=' THEN a <> b
    WHEN '>'  THEN (a #>> '{}')::numeric >  (b #>> '{}')::numeric
    WHEN '>=' THEN (a #>> '{}')::numeric >= (b #>> '{}')::numeric
    WHEN '<'  THEN (a #>> '{}')::numeric <  (b #>> '{}')::numeric
    WHEN '<=' THEN (a #>> '{}')::numeric <= (b #>> '{}')::numeric
    END);
END $function$;

CREATE OR REPLACE FUNCTION private.fn_lf_harness_step_refusals_append_only_v1()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN RAISE EXCEPTION 'LF_HARNESS_REFUSALS_APPEND_ONLY'; END $function$;

CREATE OR REPLACE FUNCTION private.lf_harness_durable_refusal_v1(p_execution_id text, p_step_id text, p_lease_owner text, p_lease_fence bigint, p_admit jsonb, p_result jsonb)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
 INSERT INTO private.lf_harness_step_refusals_v1 (execution_id, step_id, lease_owner, lease_fence, refused_by, code, output_sha256, block_sha256, step_contract_sha256, result)
 VALUES (p_execution_id, p_step_id, p_lease_owner, p_lease_fence, 'RECORDER', coalesce(p_result->>'code', p_result->>'status', p_result->>'outcome'),
  p_admit->>'output_sha256',
  private.lf_canonical_sha256_v1(jsonb_strip_nulls(jsonb_build_object('outcome',p_result->'outcome','status',p_result->'status','code',p_result->'code',
   'blocking_codes',p_result->'blocking_codes','return_to_worker_reasons',p_result->'return_to_worker_reasons',
   'missing_pass_items',p_result->'missing_pass_items','triggered_fail_items',p_result->'triggered_fail_items','missing',p_result->'missing'))),
  p_admit->>'step_contract_sha256', p_result) $function$;

CREATE OR REPLACE FUNCTION public.lf_record_operation_step_core_v1(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text, p_expected_operation_code text, p_expected_target_type text, p_contract_status text, p_binding_status text, p_judge_status text, p_trust_validation jsonb, p_close_on_report_output boolean, p_recorder_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_execution public.lf_operation_execution%rowtype;
  v_registry public.lf_operation_registry%rowtype;
  v_step public.lf_operation_steps%rowtype;
  v_contract public.lf_operation_step_contracts%rowtype;
  v_binding public.lf_operation_step_judge_bindings%rowtype;
  v_judge public.lf_operation_judges%rowtype;
  v_existing public.lf_operation_execution_steps%rowtype;
  v_contract_count integer := 0;
  v_binding_count integer := 0;
  v_judge_count integer := 0;
  v_prior_missing integer := 0;
  v_prior_bad integer := 0;
  v_required_not_clean integer := 0;
  v_key text;
  v_missing_keys text[] := array[]::text[];
  v_blocking_codes jsonb := '[]'::jsonb;
  v_assertions jsonb := '[]'::jsonb;
  v_hard_fails jsonb := '[]'::jsonb;
  v_pass_if_norm jsonb := '[]'::jsonb;
  v_fail_if_norm jsonb := '[]'::jsonb;
  v_result_values_norm jsonb := '[]'::jsonb;
  v_missing_pass_items text[] := array[]::text[];
  v_triggered_fail_items text[] := array[]::text[];
  v_pass_item text;
  v_fail_item text;
  v_derived_result text;
  v_block_code text;
  v_block_details jsonb := '{}'::jsonb;
  v_payload jsonb;
  v_attempt_history jsonb := '[]'::jsonb;
  v_existing_retryable boolean := false;
  v_snapshot_steps jsonb;
  v_snapshot_applies boolean := false;
  v_snapshot_invalid boolean := false;
  v_route_guard jsonb;
begin
  if p_execution_id is null or btrim(p_execution_id)='' or p_step_id is null or btrim(p_step_id)='' or p_actor_execution_id is null or btrim(p_actor_execution_id)='' then
    return jsonb_build_object('outcome','BLOCKED','code','STEP_IDENTITY_OR_ACTOR_MISSING','durable',false);
  end if;
  if p_step_id='init_execution' then return jsonb_build_object('outcome','BLOCKED','code','INIT_STEP_IMMUTABLE','durable',false); end if;
  if p_evidence_payload is null or jsonb_typeof(p_evidence_payload)<>'object' then return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_PAYLOAD_INVALID','durable',false); end if;
  if p_trust_validation is null
     or jsonb_typeof(p_trust_validation) is distinct from 'object'
     or not (p_trust_validation ? 'valid')
     or jsonb_typeof(p_trust_validation->'valid') is distinct from 'boolean' then
    return jsonb_build_object('outcome','BLOCKED','code','TRUST_VALIDATION_INVALID','durable',false);
  end if;

  select * into v_execution from public.lf_operation_execution where execution_id=p_execution_id for update;
  if not found or v_execution.operation_code<>p_expected_operation_code or v_execution.target_type<>p_expected_target_type then
    return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_IDENTITY_INVALID','durable',false);
  end if;
  if v_execution.status<>'IN_PROGRESS' and not (
    v_execution.operation_code='CREACION_PERFIL_LF' and p_expected_operation_code='CREACION_PERFIL_LF'
    and p_recorder_name='lf_record_creacion_perfil_step_v1' and p_step_id='report_output'
    and p_close_on_report_output is false and v_execution.status='CONTROLLED_READ_ONLY_PASS'
    and exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
      and e.step_id='close' and e.status='STEP_CLEAN_PASS')
  ) then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;

  if v_execution.operation_code='EJECUCION_ROUTER_LF' then
    p_trust_validation:=public.lf_router_execution_trust_validation_v1(
      p_execution_id,p_step_id,p_evidence_payload
    );
  end if;

  -- Frozen execution contract is authoritative when present. No silent fallback
  -- when a snapshot is malformed; legacy executions without a snapshot retain
  -- the original current-catalog behavior.
  v_snapshot_steps:=v_execution.manifest#>'{operation_policy_snapshots,PASS_POLICY,policy_payload,required_steps}';
  if v_snapshot_steps is not null then
    if jsonb_typeof(v_snapshot_steps)<>'array' or jsonb_array_length(v_snapshot_steps)=0 then
      return jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID','durable',false);
    end if;
    if exists (
      select 1 from jsonb_array_elements(v_snapshot_steps) a(value)
      where jsonb_typeof(a.value)<>'string' or nullif(btrim(a.value #>> '{}'),'') is null
    ) or (
      select count(*) from jsonb_array_elements_text(v_snapshot_steps)
    ) <> (
      select count(distinct value) from jsonb_array_elements_text(v_snapshot_steps) s(value)
    ) or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) s(value)
      where not exists (
        select 1 from public.lf_operation_steps os
        where os.operation_code=v_execution.operation_code and os.step_id=s.value
          and os.active and os.required
      )
    ) then
      return jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID','durable',false);
    end if;
    v_snapshot_applies:=true;
  end if;


  select * into v_registry from public.lf_operation_registry where operation_code=v_execution.operation_code;
  if not found or v_registry.applies_to_asset_type<>v_execution.target_type then return jsonb_build_object('outcome','BLOCKED','code','OPERATION_REGISTRY_TARGET_MISMATCH','durable',false); end if;

  select * into v_step from public.lf_operation_steps where operation_code=v_execution.operation_code and step_id=p_step_id and active is true;
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_NOT_ACTIVE','durable',false); end if;

  select count(*) into v_contract_count from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_contract_status;
  if v_contract_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_CONTRACT_NOT_EXACT','count',v_contract_count,'durable',false); end if;
  select * into v_contract from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_contract_status limit 1;

  select count(*) into v_binding_count from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_binding_status;
  if v_binding_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_BINDING_NOT_EXACT','count',v_binding_count,'durable',false); end if;
  select * into v_binding from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_binding_status limit 1;

  if v_execution.operation_code='CREACION_PERFIL_LF' then
  select count(*) into v_judge_count from public.lf_creator_pinned_judges_v1(p_execution_id) where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  else
  select count(*) into v_judge_count from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  end if;
  if v_judge_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_NOT_EXACT','count',v_judge_count,'durable',false); end if;
  if v_execution.operation_code='CREACION_PERFIL_LF' then
  select * into v_judge from public.lf_creator_pinned_judges_v1(p_execution_id) where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;
  else
  select * into v_judge from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;
  end if;

  select * into v_existing from public.lf_operation_execution_steps where execution_id=p_execution_id and step_order=v_step.step_order;
  if found and v_existing.step_id<>p_step_id then return jsonb_build_object('outcome','BLOCKED','code','STEP_ORDER_ALREADY_BOUND_TO_OTHER_STEP','durable',true); end if;
  if found then
    if v_existing.status=v_binding.clean_result_value
       and v_existing.evidence_ref is not distinct from p_evidence_ref
       and (
         (v_existing.evidence_payload - array[
           'step_result','derived_result','derived_by_judge','mini_judge_code','mini_judge_result',
           'missing_pass_items','triggered_fail_items','attempt_history','recorded_by_rpc','core_recorder',
           'trust_validation','assertions_checked','hard_fails_checked','caller_assertions_ignored',
           'blocking_findings','blocking_codes','return_to_worker_reasons','canonical_route_guard_receipt'
         ]::text[])
         is not distinct from
         (p_evidence_payload - array['assertions_checked','hard_fails_checked','caller_assertions_ignored','blocking_codes','canonical_route_guard_receipt']::text[])
       )
       and coalesce(v_existing.evidence_payload->'blocking_codes','[]'::jsonb)
           is not distinct from coalesce(p_evidence_payload->'blocking_codes','[]'::jsonb)
       and (v_existing.evidence_payload->'trust_validation') is not distinct from p_trust_validation
       and (p_trust_validation->'valid') is not distinct from 'true'::jsonb then
      return jsonb_build_object('outcome','STEP_RECORDED','replay',true,'step_id',p_step_id,'status',v_existing.status,'execution_status',v_execution.status);
    end if;
    if v_existing.status in (v_binding.blocked_result_value,v_binding.return_result_value) then
      v_existing_retryable:=true;
      if jsonb_typeof(v_existing.evidence_payload->'attempt_history')='array' then v_attempt_history:=v_existing.evidence_payload->'attempt_history'; end if;
    else
      return jsonb_build_object('outcome','BLOCKED','code','STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE','status',v_existing.status,'durable',true);
    end if;
  end if;

  select count(*) into v_prior_missing
  from public.lf_operation_steps s
  where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    ))
    and coalesce(s.execution_order,s.step_order)<coalesce(v_step.execution_order,v_step.step_order)
    and not exists(select 1 from public.lf_operation_execution_steps es where es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id);

  select count(*) into v_prior_bad
  from public.lf_operation_steps s
  join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id
  left join public.lf_operation_step_judge_bindings pb on pb.operation_code=s.operation_code and pb.step_order=s.step_order and pb.step_id=s.step_id and pb.status=p_binding_status
  where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    ))
    and coalesce(s.execution_order,s.step_order)<coalesce(v_step.execution_order,v_step.step_order)
    and (pb.clean_result_value is null or es.status<>pb.clean_result_value);

  if v_prior_missing>0 or v_prior_bad>0 then
    v_block_code:='PRIOR_REQUIRED_STEP_NOT_CLEAN';
    v_block_details:=jsonb_build_object('prior_missing',v_prior_missing,'prior_bad',v_prior_bad);
  end if;

  if v_block_code is null and (p_trust_validation->'valid') is distinct from 'true'::jsonb then
    v_block_code:=coalesce(nullif(p_trust_validation->>'code',''),'TRUST_VALIDATION_FAILED');
    v_block_details:=coalesce(p_trust_validation->'details','{}'::jsonb);
  end if;

  if v_block_code is null then
    for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop
      if not (p_evidence_payload ? v_key) or p_evidence_payload->v_key is null or p_evidence_payload->v_key='null'::jsonb or (jsonb_typeof(p_evidence_payload->v_key)='string' and btrim(p_evidence_payload->>v_key)='') then
        v_missing_keys:=array_append(v_missing_keys,v_key);
      end if;
    end loop;
    if cardinality(v_missing_keys)>0 then
      v_block_code:='REQUIRED_EVIDENCE_MISSING';
      v_block_details:=jsonb_build_object('missing_keys',to_jsonb(v_missing_keys));
    end if;
  end if;

  if v_block_code is null
     and v_execution.operation_code='EJECUCION_ESTRATEGIA_LF'
     and p_step_id='pre_write_execution_binding_gate' then
    v_route_guard:=public.lf_strategy_canonical_route_guard_v1(
      p_execution_id,v_execution.operation_code,false
    );
    if coalesce((v_route_guard->>'valid')::boolean,false) is not true then
      v_block_code:=coalesce(nullif(v_route_guard->>'blocking_code',''),'CANONICAL_ROUTE_GUARD_FAILED');
      v_block_details:=jsonb_build_object(
        'route_guard',v_route_guard,
        'execution_id',p_execution_id,
        'step_id',p_step_id
      );
    end if;
  end if;

  if v_block_code is null and p_evidence_payload ? 'blocking_codes' then
    if jsonb_typeof(p_evidence_payload->'blocking_codes')<>'array' then v_block_code:='BLOCKING_CODES_INVALID';
    else v_blocking_codes:=p_evidence_payload->'blocking_codes'; if jsonb_array_length(v_blocking_codes)>0 then v_block_code:=coalesce(v_contract.blocking_code,'STEP_BLOCKED'); v_block_details:=jsonb_build_object('caller_blocking_codes',v_blocking_codes); end if; end if;
  end if;

  if jsonb_typeof(v_judge.result_values)='array' then v_result_values_norm:=v_judge.result_values;
  elsif jsonb_typeof(v_judge.result_values)='object' then select coalesce(jsonb_agg(value order by key),'[]'::jsonb) into v_result_values_norm from jsonb_each_text(v_judge.result_values) where value is not null and btrim(value)<>'';
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_RESULT_VALUES_SHAPE_INVALID','durable',false); end if;

  if jsonb_typeof(v_judge.pass_if)='array' then v_pass_if_norm:=v_judge.pass_if;
  elsif jsonb_typeof(v_judge.pass_if)='object' and jsonb_typeof(v_judge.pass_if->'pass_if')='array' then v_pass_if_norm:=v_judge.pass_if->'pass_if';
  elsif jsonb_typeof(v_judge.pass_if)='object' then select coalesce(jsonb_agg(key order by key),'[]'::jsonb) into v_pass_if_norm from jsonb_each(v_judge.pass_if) where value='true'::jsonb;
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_PASS_IF_SHAPE_INVALID','durable',false); end if;

  if jsonb_typeof(v_judge.fail_if)='array' then v_fail_if_norm:=v_judge.fail_if;
  elsif jsonb_typeof(v_judge.fail_if)='object' and jsonb_typeof(v_judge.fail_if->'fail_if')='array' then v_fail_if_norm:=v_judge.fail_if->'fail_if';
  elsif jsonb_typeof(v_judge.fail_if)='object' then select coalesce(jsonb_agg(key order by key),'[]'::jsonb) into v_fail_if_norm from jsonb_each(v_judge.fail_if) where value='true'::jsonb;
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_FAIL_IF_SHAPE_INVALID','durable',false); end if;

  if (p_trust_validation->'valid') is not distinct from 'true'::jsonb
     and not (p_trust_validation ? 'server_assertions') then
    return jsonb_build_object('outcome','BLOCKED','code','SERVER_ASSERTIONS_REQUIRED_FOR_VALID_TRUST','durable',false);
  end if;
  v_assertions:=coalesce(p_trust_validation->'server_assertions','[]'::jsonb);
  v_hard_fails:=coalesce(p_trust_validation->'server_hard_fails','[]'::jsonb);
  if jsonb_typeof(v_assertions)<>'array' or jsonb_typeof(v_hard_fails)<>'array' then
    if v_block_code is null then v_block_code:='JUDGE_EVIDENCE_ARRAYS_INVALID'; v_block_details:='{}'::jsonb; end if;
  end if;

  if v_block_code is null then
    for v_fail_item in select jsonb_array_elements_text(v_fail_if_norm) loop
      if exists(select 1 from jsonb_array_elements_text(v_hard_fails) hf where hf=v_fail_item) then v_triggered_fail_items:=array_append(v_triggered_fail_items,v_fail_item); end if;
    end loop;
    if cardinality(v_triggered_fail_items)>0 then
      v_block_code:='JUDGE_FAIL_CONDITION_TRIGGERED';
      v_block_details:=jsonb_build_object('triggered_fail_items',to_jsonb(v_triggered_fail_items));
    else
      for v_pass_item in select jsonb_array_elements_text(v_pass_if_norm) loop
        if not exists(select 1 from jsonb_array_elements_text(v_assertions) pa where pa=v_pass_item) then v_missing_pass_items:=array_append(v_missing_pass_items,v_pass_item); end if;
      end loop;
      if cardinality(v_missing_pass_items)>0 then v_derived_result:=v_binding.return_result_value; else v_derived_result:=v_binding.clean_result_value; end if;
    end if;
  end if;

  if v_block_code is not null then v_derived_result:=v_binding.blocked_result_value; end if;
  if not exists(select 1 from jsonb_array_elements_text(v_result_values_norm) rv where rv=v_derived_result) then return jsonb_build_object('outcome','BLOCKED','code','DERIVED_RESULT_NOT_ALLOWED_BY_JUDGE','derived_result',v_derived_result,'durable',false); end if;

  v_payload:=(p_evidence_payload - array['assertions_checked','hard_fails_checked','caller_assertions_ignored']::text[])
    || jsonb_build_object(
      'assertions_checked',v_assertions,
      'hard_fails_checked',v_hard_fails,
      'caller_assertions_ignored',true
    );
  if v_route_guard is not null then
    v_payload:=v_payload||jsonb_build_object('canonical_route_guard_receipt',v_route_guard);
  end if;
  for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop if not (v_payload ? v_key) then v_payload:=v_payload||jsonb_build_object(v_key,null); end if; end loop;

  if v_derived_result=v_binding.blocked_result_value then
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','BLOCKED','code',v_block_code,'evidence_ref',p_evidence_ref,'details',v_block_details));
    v_payload:=v_payload||jsonb_build_object('blocking_findings',jsonb_build_array(v_block_code),'blocking_codes',jsonb_build_array(v_block_code),'return_to_worker_reasons','[]'::jsonb);
  elsif v_derived_result=v_binding.return_result_value then
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','RETURN','code','JUDGE_PASS_CONDITIONS_INCOMPLETE','evidence_ref',p_evidence_ref,'details',jsonb_build_object('missing_pass_items',to_jsonb(v_missing_pass_items))));
    v_payload:=v_payload||jsonb_build_object('blocking_findings','[]'::jsonb,'blocking_codes','[]'::jsonb,'return_to_worker_reasons',to_jsonb(v_missing_pass_items));
  else
    v_payload:=v_payload||jsonb_build_object('blocking_findings','[]'::jsonb,'blocking_codes','[]'::jsonb,'return_to_worker_reasons','[]'::jsonb);
  end if;

  v_payload:=v_payload||jsonb_build_object('step_result',v_derived_result,'derived_result',v_derived_result,'derived_by_judge',v_binding.judge_code,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_derived_result,'missing_pass_items',to_jsonb(v_missing_pass_items),'triggered_fail_items',to_jsonb(v_triggered_fail_items),'attempt_history',v_attempt_history,'recorded_by_rpc',p_recorder_name,'core_recorder','lf_record_operation_step_core_v1','trust_validation',p_trust_validation);

  if v_existing_retryable then
    update public.lf_operation_execution_steps set status=v_derived_result,evidence_ref=p_evidence_ref,evidence_payload=v_payload,notes='Retry persisted transactionally by operation-neutral recorder core.' where execution_id=p_execution_id and step_order=v_step.step_order and step_id=p_step_id;
  else
    insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
    values(p_execution_id,v_step.step_order,p_step_id,v_derived_result,p_evidence_ref,v_payload,'Recorded transactionally by operation-neutral recorder core.',p_actor_execution_id);
  end if;

  if v_derived_result=v_binding.clean_result_value and p_close_on_report_output and p_step_id='report_output' then
    select count(*) into v_required_not_clean
    from public.lf_operation_steps s
    left join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id
    left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_order=s.step_order and b.step_id=s.step_id and b.status=p_binding_status
    where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    )) and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);
    if v_required_not_clean>0 then raise exception 'OPERATION_COMPLETION_NOT_CLEAN execution=% required_not_clean=%',p_execution_id,v_required_not_clean; end if;
    update public.lf_operation_execution set status='COMPLETED',completed_at=coalesce(completed_at,now()),manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('operation_closed',true,'next_gate',coalesce(p_evidence_payload->'next_gate',manifest->'next_gate')),updated_by_execution_id=p_actor_execution_id,updated_at=now() where execution_id=p_execution_id and status='IN_PROGRESS';
  end if;

  return jsonb_build_object('outcome',case when v_derived_result=v_binding.clean_result_value then 'STEP_RECORDED' when v_derived_result=v_binding.return_result_value then 'RETURN_TO_ROUTER' else 'BLOCKED' end,'replay',false,'execution_id',p_execution_id,'operation_code',v_execution.operation_code,'step_id',p_step_id,'step_order',v_step.step_order,'execution_order',v_step.execution_order,'status',v_derived_result,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_derived_result,'next_gate',v_contract.next_if_pass,'resumed_from_blocked',v_existing_retryable,'prior_attempt_count',jsonb_array_length(v_attempt_history),'code',v_block_code);
end;
$function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_hash_paquete_v1(p_regla text, p_version integer)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
WITH base AS (
 SELECT v.ficha,v.plazo_dias,encode(sha256(convert_to(v.hash||'|'||COALESCE((SELECT string_agg(t.n||':'||COALESCE(t.casuistica,'')||':'||t.entrada::text||':'||t.esperado::text,'|' ORDER BY t.n) FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=v.regla AND t.version=v.version),''),'UTF8')),'hex') legacy_digest
 FROM plataforma.nucleo_regla_versiones v WHERE v.regla=p_regla AND v.version=p_version)
SELECT CASE WHEN ficha ? 'aplicabilidad' THEN encode(sha256(convert_to(jsonb_build_object('hash_contract','NUCLEO_PACKAGE_APPLICABILITY_V1','domain','plataforma','legacy_digest',legacy_digest,'ficha',ficha,'plazo_dias',plazo_dias)::text,'UTF8')),'hex') ELSE legacy_digest END FROM base
$function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_param_valor_v1(p_ref text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  SELECT g.config_value FROM plataforma.config_global g
   WHERE g.scope = split_part(p_ref, '.', 1)
     AND g.config_key = substr(p_ref, length(split_part(p_ref, '.', 1)) + 2)
     AND g.valid_from <= now()
   ORDER BY g.valid_from DESC LIMIT 1
$function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_reglas_efectivas_v1(p_nodo text, p_fecha timestamp with time zone DEFAULT now())
 RETURNS TABLE(regla text, clave text, version integer, nodo_origen text, modo text, distancia integer, conflicto text)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM plataforma.nucleo_nodos WHERE codigo = p_nodo) THEN
    RAISE EXCEPTION 'NUCLEO_NODO_INEXISTENTE: %', p_nodo;
  END IF;
  RETURN QUERY
  WITH RECURSIVE anc(nodo, d) AS (
    SELECT p_nodo, 0
    UNION ALL
    SELECT n.padre, anc.d + 1 FROM plataforma.nucleo_nodos n JOIN anc ON n.codigo = anc.nodo WHERE n.padre IS NOT NULL),
  cand AS (
    SELECT r.codigo AS regla, r.clave, v.version, a.nodo, a.modo, anc.d
      FROM plataforma.nucleo_aplicaciones a
      JOIN anc ON anc.nodo = a.nodo
      JOIN plataforma.nucleo_reglas r ON r.codigo = a.regla AND r.estado = 'VIGENTE'
      JOIN plataforma.nucleo_regla_versiones v ON v.regla = r.codigo
       AND v.publicada_desde <= p_fecha AND (v.vigente_hasta IS NULL OR v.vigente_hasta > p_fecha)
     WHERE a.modo <> 'SOLO_AQUI' OR anc.d = 0),
  fija AS (SELECT c.clave, max(c.d) AS d FROM cand c WHERE c.modo = 'FIJA' GROUP BY c.clave),
  elegido AS (
    SELECT c.clave, COALESCE(f.d, min(c.d)) AS d
      FROM cand c LEFT JOIN fija f ON f.clave = c.clave
     GROUP BY c.clave, f.d)
  SELECT c.regla, c.clave, c.version, c.nodo, c.modo, c.d,
         CASE
           WHEN (SELECT count(*) FROM cand x WHERE x.clave = c.clave AND x.d = c.d) > 1 THEN 'MISMO_NIVEL'
           WHEN c.modo = 'FIJA' AND EXISTS (SELECT 1 FROM cand x WHERE x.clave = c.clave AND x.d < c.d) THEN 'FIJA_IGNORA_ESPECIALIZACION'
         END
    FROM cand c JOIN elegido e ON e.clave = c.clave AND e.d = c.d
   WHERE NOT EXISTS (SELECT 1 FROM fija f WHERE f.clave = c.clave) OR c.modo = 'FIJA';
END $function$;
SET check_function_bodies=on;
CREATE TRIGGER trg_lf_harness_step_refusals_v1_append_only BEFORE UPDATE OR DELETE ON private.lf_harness_step_refusals_v1 FOR EACH ROW EXECUTE FUNCTION private.fn_lf_harness_step_refusals_append_only_v1();
