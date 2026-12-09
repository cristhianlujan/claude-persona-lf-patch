-- LF Adaptive Harness, capability 7: adaptive context for the Creator (CREACION_PERFIL_LF), on existing LF pieces.
-- * Index first: lf_harness_context_index_v1 returns a compact map of what this execution already built (clean steps,
--   their artifact hash as in the attempts ledger, and each top-level key with its JSON type and size), plus the
--   step's declared inputs as suggested reads. Suggestions are hints, never a limit: any earlier clean step can be read.
-- * On demand: lf_harness_context_read_v1 returns the evidence of earlier clean steps of the same execution (whole, or
--   only the requested top-level keys), without the recorder/judge envelope, and logs every read in the same call.
-- * Read log: private.lf_harness_context_reads_v1 is append-only; it records which builds a step actually read
--   (with their artifact hash), so declared consumed_refs can be compared with observed reads.
-- No contract, judge, recorder or identity rule changes; nothing is granted; reads are restricted to the same execution.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_adaptive_context_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_CONTEXT_TRAIN_AUTHORITY_REQUIRED'; END IF;
END $authority$;

DO $preflight$
BEGIN
 IF to_regprocedure('private.lf_harness_artifact_v1(jsonb,text,integer)') IS NULL
  OR to_regprocedure('private.lf_canonical_sha256_v1(jsonb)') IS NULL
  OR to_regclass('private.lf_harness_step_edges_v1') IS NULL
  OR to_regclass('private.lf_harness_normalization_keys_v1') IS NULL
  OR to_regclass('private.lf_harness_shadow_scope_v1') IS NULL THEN
  RAISE EXCEPTION 'HARNESS_CONTEXT_PREFLIGHT_DEPENDENCY_MISSING'; END IF;
 IF to_regclass('private.lf_harness_context_reads_v1') IS NOT NULL
  OR to_regprocedure('public.lf_harness_context_index_v1(text,text)') IS NOT NULL THEN
  RAISE EXCEPTION 'HARNESS_CONTEXT_ALREADY_PRESENT'; END IF;
END $preflight$;

-- 1. Append-only read log.
CREATE TABLE private.lf_harness_context_reads_v1 (
 read_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 execution_id text NOT NULL,
 for_step_id text NOT NULL,
 source_step_id text NOT NULL,
 keys text[],
 artifact_sha256 text NOT NULL CHECK (artifact_sha256 ~ '^[0-9a-f]{64}$'),
 bytes integer NOT NULL CHECK (bytes >= 0),
 read_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX lf_harness_context_reads_v1_exec_step ON private.lf_harness_context_reads_v1 (execution_id, for_step_id);
CREATE FUNCTION private.fn_lf_harness_context_reads_append_only_v1() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
BEGIN RAISE EXCEPTION 'LF_HARNESS_CONTEXT_READS_APPEND_ONLY'; END $fn$;
CREATE TRIGGER trg_lf_harness_context_reads_append_only_v1 BEFORE UPDATE OR DELETE ON private.lf_harness_context_reads_v1
 FOR EACH ROW EXECUTE FUNCTION private.fn_lf_harness_context_reads_append_only_v1();
CREATE TRIGGER trg_lf_harness_context_reads_no_truncate_v1 BEFORE TRUNCATE ON private.lf_harness_context_reads_v1
 FOR EACH STATEMENT EXECUTE FUNCTION private.fn_lf_harness_context_reads_append_only_v1();
REVOKE ALL ON private.lf_harness_context_reads_v1 FROM PUBLIC, anon, authenticated, service_role;

-- Shared resolution: execution, scope and the requested step, which must be an active Creator step not yet clean.
CREATE FUNCTION private.lf_harness_context_target_v1(p_execution_id text, p_for_step_id text)
RETURNS TABLE (ok boolean, code text, normalization_version integer, dependency_version integer, for_order integer)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE v_exec public.lf_operation_execution%ROWTYPE; v_scope private.lf_harness_shadow_scope_v1%ROWTYPE; v_order integer; v_clean text;
BEGIN
 SELECT * INTO v_exec FROM public.lf_operation_execution WHERE execution_id = p_execution_id;
 IF NOT FOUND THEN RETURN QUERY SELECT false, 'EXECUTION_NOT_FOUND', NULL::integer, NULL::integer, NULL::integer; RETURN; END IF;
 IF v_exec.operation_code <> 'CREACION_PERFIL_LF' THEN RETURN QUERY SELECT false, 'OPERATION_NOT_SUPPORTED', NULL::integer, NULL::integer, NULL::integer; RETURN; END IF;
 IF v_exec.status <> 'IN_PROGRESS' THEN RETURN QUERY SELECT false, 'EXECUTION_NOT_IN_PROGRESS', NULL::integer, NULL::integer, NULL::integer; RETURN; END IF;
 SELECT * INTO v_scope FROM private.lf_harness_shadow_scope_v1 WHERE operation_code = v_exec.operation_code;
 IF NOT FOUND THEN RETURN QUERY SELECT false, 'HARNESS_SCOPE_MISSING', NULL::integer, NULL::integer, NULL::integer; RETURN; END IF;
 SELECT s.execution_order INTO v_order FROM public.lf_operation_steps s
  WHERE s.operation_code = v_exec.operation_code AND s.step_id = p_for_step_id AND s.active IS TRUE AND s.execution_order IS NOT NULL;
 IF v_order IS NULL THEN RETURN QUERY SELECT false, 'STEP_NOT_ACTIVE', NULL::integer, NULL::integer, NULL::integer; RETURN; END IF;
 SELECT b.clean_result_value INTO v_clean FROM public.lf_operation_step_judge_bindings b
  WHERE b.operation_code = v_exec.operation_code AND b.step_id = p_for_step_id AND b.status = 'ACTIVE_ENFORCEMENT';
 IF EXISTS (SELECT 1 FROM public.lf_operation_execution_steps r WHERE r.execution_id = p_execution_id AND r.step_id = p_for_step_id AND r.status = v_clean) THEN
  RETURN QUERY SELECT false, 'STEP_ALREADY_CLEAN', NULL::integer, NULL::integer, NULL::integer; RETURN; END IF;
 RETURN QUERY SELECT true, 'OK', v_scope.normalization_version, v_scope.dependency_version, v_order;
END $fn$;

-- Earlier clean steps of the same execution, with their evidence without envelope and identity hash.
CREATE FUNCTION private.lf_harness_context_sources_v1(p_execution_id text, p_for_order integer, p_norm integer)
RETURNS TABLE (step_id text, execution_order integer, content jsonb, artifact_sha256 text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
 SELECT st.step_id, st.execution_order,
  r.evidence_payload - coalesce((SELECT array_agg(k.key_name) FROM private.lf_harness_normalization_keys_v1 k
    WHERE k.normalization_version = p_norm AND k.reason IN ('JUDGE_ENVELOPE','RECORDER_ENVELOPE')), ARRAY[]::text[]),
  private.lf_canonical_sha256_v1(private.lf_harness_artifact_v1(r.evidence_payload, p_execution_id, p_norm))
 FROM public.lf_operation_steps st
 JOIN public.lf_operation_execution e ON e.execution_id = p_execution_id AND e.operation_code = st.operation_code
 JOIN public.lf_operation_step_judge_bindings b ON b.operation_code = st.operation_code AND b.step_id = st.step_id AND b.status = 'ACTIVE_ENFORCEMENT'
 JOIN LATERAL (SELECT x.* FROM public.lf_operation_execution_steps x WHERE x.execution_id = p_execution_id AND x.step_id = st.step_id
   ORDER BY x.observed_at DESC NULLS LAST LIMIT 1) r ON r.status = b.clean_result_value
 WHERE st.active IS TRUE AND st.execution_order IS NOT NULL AND st.execution_order < p_for_order
$fn$;

-- 2. Index first.
CREATE FUNCTION public.lf_harness_context_index_v1(p_execution_id text, p_for_step_id text) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE t record;
BEGIN
 SELECT * INTO t FROM private.lf_harness_context_target_v1(p_execution_id, p_for_step_id);
 IF NOT t.ok THEN RETURN jsonb_build_object('schema_version','LF_HARNESS_CONTEXT_INDEX_V1','status','BLOCKED','code',t.code); END IF;
 RETURN jsonb_build_object('schema_version','LF_HARNESS_CONTEXT_INDEX_V1','status','OK','execution_id',p_execution_id,'for_step_id',p_for_step_id,
  'entries',coalesce((SELECT jsonb_agg(jsonb_build_object('step_id',s.step_id,'execution_order',s.execution_order,
     'artifact_sha256',s.artifact_sha256,'bytes',octet_length(s.content::text),
     'keys',(SELECT coalesce(jsonb_agg(jsonb_build_object('key',k.key,'type',jsonb_typeof(k.value),'bytes',octet_length(k.value::text)) ORDER BY k.key),'[]'::jsonb)
             FROM jsonb_each(s.content) k)) ORDER BY s.execution_order)
    FROM private.lf_harness_context_sources_v1(p_execution_id, t.for_order, t.normalization_version) s),'[]'::jsonb),
  -- Declared inputs of this step (dependency table): a starting point, never a limit on what may be read.
  'suggested_reads',coalesce((SELECT jsonb_agg(DISTINCT e.depends_on_step_id) FROM private.lf_harness_step_edges_v1 e
    WHERE e.operation_code = 'CREACION_PERFIL_LF' AND e.dependency_version = t.dependency_version AND e.step_id = p_for_step_id
      AND e.input_kind = 'STEP'),'[]'::jsonb),
  'all_prior_declared',EXISTS (SELECT 1 FROM private.lf_harness_step_edges_v1 e WHERE e.operation_code = 'CREACION_PERFIL_LF'
      AND e.dependency_version = t.dependency_version AND e.step_id = p_for_step_id AND e.input_kind = 'ALL_PRIOR'),
  'reads_logged',(SELECT coalesce(jsonb_agg(DISTINCT r.source_step_id),'[]'::jsonb) FROM private.lf_harness_context_reads_v1 r
    WHERE r.execution_id = p_execution_id AND r.for_step_id = p_for_step_id));
END $fn$;

-- 3. On-demand read, logged in the same call.
CREATE FUNCTION public.lf_harness_context_read_v1(p_execution_id text, p_for_step_id text, p_source_step_ids text[], p_keys text[] DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE t record; v_out jsonb := '[]'::jsonb; s record; v_content jsonb; v_missing text[];
BEGIN
 SELECT * INTO t FROM private.lf_harness_context_target_v1(p_execution_id, p_for_step_id);
 IF NOT t.ok THEN RETURN jsonb_build_object('schema_version','LF_HARNESS_CONTEXT_READ_V1','status','BLOCKED','code',t.code); END IF;
 IF p_source_step_ids IS NULL OR cardinality(p_source_step_ids) = 0 THEN
  RETURN jsonb_build_object('schema_version','LF_HARNESS_CONTEXT_READ_V1','status','BLOCKED','code','SOURCE_STEPS_REQUIRED'); END IF;
 SELECT array_agg(x) INTO v_missing FROM unnest(p_source_step_ids) x
  WHERE NOT EXISTS (SELECT 1 FROM private.lf_harness_context_sources_v1(p_execution_id, t.for_order, t.normalization_version) src WHERE src.step_id = x);
 IF v_missing IS NOT NULL THEN
  -- Only earlier clean builds of this same execution can be read.
  RETURN jsonb_build_object('schema_version','LF_HARNESS_CONTEXT_READ_V1','status','BLOCKED','code','SOURCE_NOT_READABLE','steps',to_jsonb(v_missing)); END IF;
 FOR s IN SELECT * FROM private.lf_harness_context_sources_v1(p_execution_id, t.for_order, t.normalization_version) x
   WHERE x.step_id = ANY (p_source_step_ids) ORDER BY x.execution_order LOOP
  v_content := CASE WHEN p_keys IS NULL THEN s.content
   ELSE (SELECT coalesce(jsonb_object_agg(k.key, k.value), '{}'::jsonb) FROM jsonb_each(s.content) k WHERE k.key = ANY (p_keys)) END;
  INSERT INTO private.lf_harness_context_reads_v1(execution_id, for_step_id, source_step_id, keys, artifact_sha256, bytes)
  VALUES (p_execution_id, p_for_step_id, s.step_id, p_keys, s.artifact_sha256, octet_length(v_content::text));
  v_out := v_out || jsonb_build_object('step_id', s.step_id, 'artifact_sha256', s.artifact_sha256, 'content', v_content);
 END LOOP;
 RETURN jsonb_build_object('schema_version','LF_HARNESS_CONTEXT_READ_V1','status','OK','execution_id',p_execution_id,
  'for_step_id',p_for_step_id,'reads',v_out);
END $fn$;

REVOKE ALL ON FUNCTION private.lf_harness_context_target_v1(text,text), private.lf_harness_context_sources_v1(text,integer,integer),
 private.fn_lf_harness_context_reads_append_only_v1() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.lf_harness_context_index_v1(text,text), public.lf_harness_context_read_v1(text,text,text[],text[]) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_harness_context_index_v1(text,text), public.lf_harness_context_read_v1(text,text,text[],text[]) TO service_role;
COMMENT ON FUNCTION public.lf_harness_context_index_v1(text,text) IS 'LF Adaptive Harness capability 7: index-first context map for a Creator step (same execution).';
COMMENT ON FUNCTION public.lf_harness_context_read_v1(text,text,text[],text[]) IS 'LF Adaptive Harness capability 7: on-demand read of earlier clean builds, logged append-only.';

DO $postflight$
BEGIN
 IF has_function_privilege('anon','public.lf_harness_context_read_v1(text,text,text[],text[])','EXECUTE')
  OR has_function_privilege('authenticated','public.lf_harness_context_index_v1(text,text)','EXECUTE')
  OR NOT has_function_privilege('service_role','public.lf_harness_context_read_v1(text,text,text[],text[])','EXECUTE')
  OR has_table_privilege('service_role','private.lf_harness_context_reads_v1','INSERT') THEN
  RAISE EXCEPTION 'HARNESS_CONTEXT_POSTFLIGHT_FAILED'; END IF;
END $postflight$;
COMMIT;
