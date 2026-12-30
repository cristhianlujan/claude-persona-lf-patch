-- PG05: optimize canonical post-cutover hash normalization without changing
-- the snapshot signature, permissions, hash preimage or historical attestations.
-- The whole-text expression removes the exact same comment-only lines as
-- the original per-line filter. In newline-sensitive mode, the negative
-- lookahead excludes newline from whitespace and preserves surrounding blank
-- lines. The final trim remains identical. No cache, skipped read or new API.
CREATE OR REPLACE FUNCTION public.lf_ci_migration_parity_snapshot_v1(
  p_context_versions text[],
  p_managed_versions text[],
  p_cutover text,
  p_baseline_end text,
  p_legacy_start text,
  p_legacy_end text
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $fn$
DECLARE
  v_post jsonb;
  v_counts jsonb;
  v_grand jsonb;
  v_legacy jsonb;
  v_owners jsonb;
BEGIN
  IF p_context_versions IS NULL OR p_managed_versions IS NULL
     OR cardinality(p_context_versions) > 200 OR cardinality(p_managed_versions) > 200 THEN
    RAISE EXCEPTION 'LF_PARITY_SNAPSHOT_VERSIONS_INVALID';
  END IF;
  IF EXISTS (SELECT 1 FROM unnest(p_context_versions || p_managed_versions) v WHERE v IS NULL OR v !~ '^[0-9]{14}$') THEN
    RAISE EXCEPTION 'LF_PARITY_SNAPSHOT_VERSION_LITERAL';
  END IF;
  IF coalesce(p_cutover, '') !~ '^[0-9]{14}$' OR coalesce(p_baseline_end, '') !~ '^[0-9]{14}$'
     OR coalesce(p_legacy_start, '') !~ '^[0-9]{14}$' OR coalesce(p_legacy_end, '') !~ '^[0-9]{14}$' THEN
    RAISE EXCEPTION 'LF_PARITY_SNAPSHOT_RANGE_LITERAL';
  END IF;

  SELECT coalesce(jsonb_agg(jsonb_build_array(r.version, r.name, r.hash) ORDER BY r.version), '[]'::jsonb)
    INTO v_post
  FROM (
    SELECT sm.version,
           coalesce(sm.name, '') AS name,
           'sha256:' || encode(extensions.digest(convert_to(
             regexp_replace(
               regexp_replace(
                 replace(replace(coalesce(array_to_string(sm.statements, E'\n'), ''), E'\r\n', E'\n'), E'\r', E'\n'),
                 E'^(?:(?!\\n)[[:space:]])*--[^\\n]*(\\n|$)', '', 'gn'
               ), E'\n+$', ''
             ), 'UTF8'), 'sha256'), 'hex') AS hash
    FROM supabase_migrations.schema_migrations sm
    WHERE sm.version = ANY (p_context_versions)
  ) r;

  SELECT coalesce(jsonb_agg(jsonb_build_array(sm.version, coalesce(cardinality(sm.statements), 0)::text) ORDER BY sm.version), '[]'::jsonb)
    INTO v_counts
  FROM supabase_migrations.schema_migrations sm
  WHERE sm.version = ANY (p_managed_versions);

  WITH x AS (
    SELECT sm.version, coalesce(sm.name, '') AS name, array_to_string(sm.statements, E'\n') AS sql_text
    FROM supabase_migrations.schema_migrations sm
    WHERE sm.version > p_cutover AND sm.version <= p_baseline_end
  )
  SELECT jsonb_build_array(
           count(*)::text,
           encode(extensions.digest(convert_to(coalesce(string_agg(version || E'\n' || name || E'\n' || sql_text, E'\n--MIGRATION--\n' ORDER BY version), ''), 'UTF8'), 'sha256'), 'hex'))
    INTO v_grand
  FROM x;

  SELECT jsonb_build_array(
           count(*)::text,
           encode(extensions.digest(convert_to(string_agg(sm.version || E'\n' || coalesce(sm.name, '') || E'\n' || array_to_string(sm.statements, E'\n--STATEMENT--\n'), E'\n--MIGRATION--\n' ORDER BY sm.version), 'UTF8'), 'sha256'), 'hex'))
    INTO v_legacy
  FROM supabase_migrations.schema_migrations sm
  WHERE sm.version BETWEEN p_legacy_start AND p_legacy_end;

  SELECT coalesce(jsonb_agg(row_json ORDER BY ord), '[]'::jsonb)
    INTO v_owners
  FROM (
    SELECT jsonb_build_array(
             g.execution_id, e.status, e.operation_code,
             coalesce(g.receipt->>'repository', ''), coalesce(g.receipt->>'target_path', ''),
             coalesce(g.receipt->>'migration_version', ''), coalesce(g.receipt->>'migration_name', ''),
             coalesce(g.receipt->>'pr_number', ''), coalesce(g.receipt->>'pr_head_sha', ''),
             coalesce(g.receipt->>'source_blob', ''), coalesce(g.receipt->>'write_readback', ''),
             coalesce(g.receipt->>'currentness_result', ''), coalesce(g.receipt->>'ddl_replayed', ''),
             encode(convert_to(coalesce(array_to_string(m.statements, chr(10)), ''), 'UTF8'), 'hex'),
             coalesce(cardinality(m.statements), 0)::text
           ) AS row_json,
           row_number() OVER (ORDER BY g.resolved_at DESC NULLS LAST, g.execution_id) AS ord
    FROM public.lf_operation_effect_guard g
    JOIN public.lf_operation_execution e USING (execution_id)
    JOIN supabase_migrations.schema_migrations m
      ON m.version = g.receipt->>'migration_version' AND m.name = g.receipt->>'migration_name'
    WHERE g.effect_scope LIKE 'MIGRATION_OWNER_CURRENTNESS:%'
      AND g.state = 'SUCCEEDED'
      AND g.receipt->>'schema_version' = 'lf-migration-owner-currentness/v1'
      AND g.receipt->>'migration_version' = ANY (p_context_versions)
  ) o;

  RETURN jsonb_build_object(
    'schema_version', 'lf-ci-migration-parity-snapshot/v1',
    'post_cutover', v_post,
    'statement_counts', v_counts,
    'grandfathered', v_grand,
    'legacy', v_legacy,
    'owners', v_owners
  );
END
$fn$;
