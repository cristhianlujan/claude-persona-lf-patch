-- Read-only preflight in the existing Supabase project.
-- These tuples identify probe cases. Only the registered contract can authorize a target.
WITH probe(case_code, operation_code, contract_code, target_schema, target_table) AS (
  VALUES
    ('LF_CONTENT_RISK', 'ANALISIS_RIESGO_CONTENIDO_LF', 'CONTRACT-PRE-EKB-GATE-LF-v0.1',
     'public', 'lf_sandbox_runs'),
    ('SALY_SALES_DISCOVERY', 'INGESTA_EMPRESARIAL_SALY', 'SALY_BUSINESS_INGESTION_V1',
     'saly', 'ventas_discovery_runs')
), requested_capability AS (
  SELECT v.capability_code, v.version, v.manifest_sha256
  FROM public.lf_capability_version_registry v
  WHERE v.capability_code = 'SANDBOX_CONSTRUCTION' AND v.version = '1.0.0'
    AND v.release_state = 'RELEASED'
), current_capability AS (
  SELECT c.version, c.manifest_sha256
  FROM public.lf_capability_current c
  WHERE c.capability_code = 'SANDBOX_CONSTRUCTION'
), facts AS (
  SELECT p.*, r.lifecycle_state_code, o.status AS contract_status, o.contract_sha,
         o.allowed->'sandbox_construction' AS registered_sandbox_scope,
         o.allowed->>'runtime_effect_enabled' AS runtime_effect_enabled,
         t.oid AS target_oid, t.relrowsecurity AS row_security,
         t.relforcerowsecurity AS force_row_security
  FROM probe p
  LEFT JOIN public.lf_operation_registry r USING (operation_code)
  LEFT JOIN public.lf_operation_contracts o USING (operation_code, contract_code)
  LEFT JOIN pg_namespace n ON n.nspname = p.target_schema
  LEFT JOIN pg_class t ON t.relnamespace = n.oid AND t.relname = p.target_table AND t.relkind IN ('r','p')
), checks AS (
  SELECT f.*, c.version AS current_version,
         EXISTS (
           SELECT 1 FROM pg_roles role
           WHERE role.rolname IN ('anon','authenticated')
             AND (role.rolbypassrls OR has_table_privilege(role.oid, f.target_oid, 'INSERT, UPDATE, DELETE'))
         ) AS public_client_can_write
  FROM facts f LEFT JOIN current_capability c ON true
)
SELECT case_code, operation_code, format('%I.%I', target_schema, target_table) AS inspected_target,
       target_oid IS NOT NULL AS target_present, row_security, force_row_security, public_client_can_write,
       lifecycle_state_code, contract_status, contract_sha,
       registered_sandbox_scope IS NOT NULL AS sandbox_scope_registered,
       runtime_effect_enabled, current_version,
       CASE
         WHEN target_oid IS NULL THEN 'BLOCK_DESTINATION_UNKNOWN'
         WHEN row_security IS DISTINCT FROM true OR public_client_can_write THEN 'BLOCK_ISOLATION_PRECONDITION'
         WHEN registered_sandbox_scope IS NULL OR coalesce(contract_sha, '') !~ '^[0-9a-f]{64}$'
           THEN 'BLOCK_NO_ATTESTED_SANDBOX_CONTRACT'
         WHEN lifecycle_state_code IS DISTINCT FROM 'OP_OPERATIONAL'
           OR runtime_effect_enabled = 'false' THEN 'BLOCK_OPERATION_NOT_AUTHORIZED'
         WHEN current_version IS NULL THEN 'BLOCK_CAPABILITY_NOT_CURRENT'
         ELSE 'REQUIRES_NATIVE_ADMISSION'
       END AS admission_preflight,
       a.result->>'state' AS native_admission_state,
       a.result->>'code' AS native_admission_code
FROM checks f
LEFT JOIN requested_capability v ON true
LEFT JOIN LATERAL (
  SELECT public.lf_consumer_admission_evaluate_v1(jsonb_build_object(
    'consumer_ref', 'OPERATION/' || f.operation_code,
    'applicability', 'APPLICABLE',
    'requiredness', 'REQUIRED',
    'capability', jsonb_build_object('code', v.capability_code, 'version', v.version, 'manifest_sha256', v.manifest_sha256)
  )) AS result
  WHERE v.capability_code IS NOT NULL
) a ON true
ORDER BY case_code;
