-- PASE_HARNESS_MAP / HM04 prerequisite (P3): read-only G05 schema lookup for CI.
--
-- HM04 must check that every schema a PR declares in harness-map.receipt_schema
-- exists in private.lf_typed_evidence_schema_registry_v3 (G05). The CI read-only
-- role lf_ci_readonly (environment lf-ci-readonly, secret
-- LF_SUPABASE_DB_READONLY_PASSWORD) has no USAGE on schema private and no SELECT
-- on the registry, so it cannot read it.
--
-- Same pattern as 20261020173627_lf_pase_merge_gate_ci_readonly_readback_v1.sql:
-- one SECURITY DEFINER read-only wrapper, EXECUTE only for lf_ci_readonly and
-- service_role. No table or schema grant is added; the registry is not modified.
-- The wrapper answers only for the schema names it is asked about (registered,
-- active, registry_sha256); it does not list the registry.
DO $pre$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'lf_ci_readonly') THEN
    RAISE EXCEPTION 'LF_G05_CI_RO_PRECONDITION_ROLE_MISSING:lf_ci_readonly';
  END IF;
  IF to_regclass('private.lf_typed_evidence_schema_registry_v3') IS NULL THEN
    RAISE EXCEPTION 'LF_G05_CI_RO_PRECONDITION_REGISTRY_MISSING';
  END IF;
  IF (SELECT count(*) FROM information_schema.columns
       WHERE table_schema = 'private'
         AND table_name = 'lf_typed_evidence_schema_registry_v3'
         AND (column_name, data_type) IN (('schema_version', 'text'),
                                          ('active', 'boolean'),
                                          ('registry_sha256', 'text'))) <> 3 THEN
    RAISE EXCEPTION 'LF_G05_CI_RO_PRECONDITION_REGISTRY_COLUMNS';
  END IF;
END
$pre$;

CREATE OR REPLACE FUNCTION public.lf_ci_typed_evidence_schema_registry_readback_v1(
  p_schema_versions text[]
)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $fn$
  SELECT jsonb_build_object(
    'schema_version', 'lf-ci-typed-evidence-schema-readback/v1',
    'registry', 'private.lf_typed_evidence_schema_registry_v3',
    'schemas', coalesce(jsonb_object_agg(q.name, jsonb_build_object(
      'registered', r.schema_version IS NOT NULL,
      'active', coalesce(r.active, false),
      'registry_sha256', r.registry_sha256
    )), '{}'::jsonb)
  )
  FROM (
    SELECT DISTINCT n.name
      FROM unnest(coalesce(p_schema_versions, ARRAY[]::text[])) AS n(name)
     WHERE n.name IS NOT NULL
  ) AS q
  LEFT JOIN private.lf_typed_evidence_schema_registry_v3 AS r
    ON r.schema_version = q.name;
$fn$;

COMMENT ON FUNCTION public.lf_ci_typed_evidence_schema_registry_readback_v1(text[]) IS
  'CI read-only G05 lookup for PASE_HARNESS_MAP HM04 (lf_ci_readonly). '
  'Answers registered/active/registry_sha256 for the requested schema names only; '
  'read-only; no table or schema grants.';

REVOKE ALL ON FUNCTION public.lf_ci_typed_evidence_schema_registry_readback_v1(text[])
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_ci_typed_evidence_schema_registry_readback_v1(text[])
  TO lf_ci_readonly, service_role;

DO $post$
DECLARE
  c_sig constant text := 'public.lf_ci_typed_evidence_schema_registry_readback_v1(text[])';
  v_fn regprocedure := to_regprocedure(c_sig);
BEGIN
  IF v_fn IS NULL THEN
    RAISE EXCEPTION 'LF_G05_CI_RO_POSTCHECK_WRAPPER_MISSING';
  END IF;
  IF NOT (SELECT p.prosecdef FROM pg_proc p WHERE p.oid = v_fn) THEN
    RAISE EXCEPTION 'LF_G05_CI_RO_POSTCHECK_NOT_DEFINER';
  END IF;
  IF (SELECT p.provolatile FROM pg_proc p WHERE p.oid = v_fn) <> 's' THEN
    RAISE EXCEPTION 'LF_G05_CI_RO_POSTCHECK_NOT_STABLE';
  END IF;
  IF NOT coalesce((SELECT 'search_path=""' = ANY (p.proconfig) FROM pg_proc p WHERE p.oid = v_fn), false) THEN
    RAISE EXCEPTION 'LF_G05_CI_RO_POSTCHECK_SEARCH_PATH';
  END IF;
  IF NOT has_function_privilege('lf_ci_readonly', v_fn, 'EXECUTE') THEN
    RAISE EXCEPTION 'LF_G05_CI_RO_POSTCHECK_CI_EXECUTE_MISSING';
  END IF;
  IF NOT has_function_privilege('service_role', v_fn, 'EXECUTE') THEN
    RAISE EXCEPTION 'LF_G05_CI_RO_POSTCHECK_SERVICE_EXECUTE_MISSING';
  END IF;
  IF has_function_privilege('anon', v_fn, 'EXECUTE')
     OR has_function_privilege('authenticated', v_fn, 'EXECUTE') THEN
    RAISE EXCEPTION 'LF_G05_CI_RO_POSTCHECK_PUBLIC_EXECUTE';
  END IF;
  -- Negative boundary: the wrapper must not come with schema or table access.
  IF has_schema_privilege('lf_ci_readonly', 'private', 'USAGE')
     OR has_table_privilege('lf_ci_readonly', 'private.lf_typed_evidence_schema_registry_v3', 'SELECT') THEN
    RAISE EXCEPTION 'LF_G05_CI_RO_POSTCHECK_TABLE_ACCESS_WIDENED';
  END IF;
END
$post$;
