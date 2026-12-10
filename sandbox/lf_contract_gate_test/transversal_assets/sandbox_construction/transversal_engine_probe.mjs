import assert from 'node:assert/strict';
import { readFile, readdir } from 'node:fs/promises';

const migrations = new URL('../../../../supabase/migrations/', import.meta.url);
const found = (await readdir(migrations)).filter((name) => /^\d{14}_lf_sandbox_construction_plan_v2\.sql$/.test(name));
assert.equal(found.length, 1, 'one native sandbox planner migration');
const migration = (await readFile(new URL(found[0], migrations), 'utf8')).replaceAll('\r\n', '\n');

// Run the exact planner body as read-only SQL before deploying any function.
const parts = migration.match(/AS \$engine\$\nWITH ([\s\S]+),\n-- Begin shared resolver\n([\s\S]+);\n-- End shared resolver/);
assert.ok(parts, 'native planner sources');
const [, liveAuthority, engine] = parts;
const request = {target_code:'RUN',action:'READBACK',columns:['execution_mode','production_blocked'],limit:1};
const query = process.argv[2] === 'live'
  ? `WITH ${liveAuthority
    .replaceAll('p_execution_id', "NULL::text")
    .replaceAll('p_dispatch_receipt_id', "NULL::uuid")
    .replaceAll('p_request', `'${JSON.stringify(request).replaceAll("'", "''")}'::jsonb`)},
${engine};`
  : String.raw`WITH examples AS (
  SELECT 'LF' AS domain_code, 'ANALISIS_RIESGO_CONTENIDO_LF' AS operation_code,
    'public' AS schema_name, 'lf_sandbox_runs' AS relation_name, 'run_id' AS row_key,
    (SELECT run_id::text FROM public.lf_sandbox_runs WHERE operation_code='ANALISIS_RIESGO_CONTENIDO_LF'
      ORDER BY started_at DESC, run_id LIMIT 1) AS row_ref,
    '["execution_mode","production_blocked"]'::jsonb AS columns, 1 AS max_rows,
    '{"execution_mode":"DRY_RUN","production_blocked":true}'::jsonb AS fixed_equals
  UNION ALL
  SELECT 'SALY','INGESTA_EMPRESARIAL_SALY','saly','ventas_discovery_runs','run_ref',
    (SELECT run_ref FROM saly.ventas_discovery_runs ORDER BY created_at DESC,id LIMIT 1),
    '["estado","plan_hash"]'::jsonb,2,'{"estado":"CERRADO"}'::jsonb
), scenarios AS (
  SELECT * FROM (VALUES
    ('LF_RESOLVES','LF','same','READY_FOR_NATIVE_INVOKER'),
    ('SALY_RESOLVES','SALY','same','READY_FOR_NATIVE_INVOKER'),
    ('CROSSED_DOMAIN','LF','crossed','SANDBOX_TARGET_UNRESOLVED'),
    ('CROSSED_DOMAIN_FROM_SALY','SALY','crossed','SANDBOX_TARGET_UNRESOLVED'),
    ('EXCESS_LIMIT','LF','oversized','SANDBOX_ROW_LIMIT_DENIED'),
    ('COLUMN_OUTSIDE_CONTRACT','SALY','columns','SANDBOX_COLUMNS_DENIED'),
    ('CROSSED_ACTION','SALY','action','SANDBOX_ACTION_OR_INVOKER_DENIED'),
    ('CROSSED_INVOKER','LF','invoker','SANDBOX_ACTION_OR_INVOKER_DENIED'),
    ('UNKNOWN_SCOPE_COLUMN','SALY','predicate','SANDBOX_ROW_SCOPE_UNVERIFIED'),
    ('PUBLICATION_SCOPE','SALY','scope','SANDBOX_EXECUTION_SCOPE_DENIED'),
    ('CANDIDATE_WITHOUT_SANDBOX','SALY','inactive','SANDBOX_OPERATION_LIFECYCLE_DENIED'),
    ('RETIRED_SANDBOX','SALY','retired','SANDBOX_OPERATION_LIFECYCLE_DENIED'),
    ('WRITE_EFFECT_DISABLED','SALY','write_disabled','SANDBOX_CONTRACT_EFFECT_DISABLED'),
    ('NO_AUTHORITY','LF','absent','SANDBOX_AUTHORITY_UNRESOLVED')
  ) s(case_code, domain_code, variant, expected)
), candidate AS (
  SELECT s.*, e.operation_code, 'test:'||s.case_code AS execution_id,
    CASE WHEN s.variant='inactive' THEN 'CANDIDATO_READ_ONLY' ELSE r.status END AS operation_status,
    CASE WHEN s.variant='retired' THEN 'OP_RETIRED' ELSE r.lifecycle_state_code END AS lifecycle_state_code,
    c.allowed->'runtime_effect_enabled' AS runtime_effect_enabled,
    jsonb_build_object('domain_code',CASE WHEN s.variant='crossed' THEN
        (SELECT other.domain_code FROM examples other WHERE other.domain_code<>e.domain_code)
      ELSE e.domain_code END,
      'target_code','RUN','action',CASE WHEN s.variant='write_disabled' THEN 'WRITE' ELSE 'READBACK' END,'invoker_ref',
      CASE WHEN s.variant='invoker' THEN 'fixture:other' ELSE 'fixture:native-readback' END,
      'scope',CASE WHEN s.variant='scope' THEN 'PRODUCTION' ELSE 'SANDBOX_ONLY' END,
      'cost_policy','ZERO_COST_ONLY','executor_mode','GPT_NATIVE','row_ref',e.row_ref) AS pin,
    jsonb_build_object('domain_code',e.domain_code,'targets',jsonb_build_array(
      jsonb_build_object('code','RUN','schema',e.schema_name,'relation',e.relation_name,
      'invoker_ref','fixture:native-readback','actions',jsonb_build_object(
        CASE WHEN s.variant='write_disabled' THEN 'WRITE' ELSE 'READBACK' END,
        jsonb_build_object('columns',e.columns,'max_rows',e.max_rows,
          'effect',CASE WHEN s.variant='write_disabled' THEN 'MUTATION' ELSE 'READ_ONLY' END,
          'row_constraint',jsonb_build_object('key',e.row_key,'fixed_equals',
            CASE WHEN s.variant='predicate' THEN '{"unknown_column":true}'::jsonb ELSE e.fixed_equals END)))))) AS policy,
    jsonb_build_object('target_code','RUN','action',
      CASE WHEN s.variant IN ('action','write_disabled') THEN 'WRITE' ELSE 'READBACK' END,
      'columns',CASE WHEN s.variant='columns' THEN '["unknown_column"]'::jsonb ELSE e.columns END,
      'limit',CASE WHEN s.variant='oversized' THEN e.max_rows+1 ELSE e.max_rows END) AS request,
    e.row_key,e.fixed_equals
  FROM scenarios s JOIN examples e USING (domain_code)
  JOIN public.lf_operation_registry r USING (operation_code)
  LEFT JOIN public.lf_operation_contracts c
    ON c.operation_code=r.operation_code AND c.contract_code='SALY_BUSINESS_INGESTION_V1'
    AND c.status='ACTIVE_ENFORCEMENT'
)
SELECT c.case_code,c.expected,coalesce(p.plan->>'code',p.plan->>'state') AS actual,
       coalesce(p.plan->>'code',p.plan->>'state')=c.expected AS passed,
       p.plan->>'target_schema' AS target_schema,p.plan->>'target_relation' AS target_relation,
       (p.plan->>'limit')::bigint AS row_limit,
       (p.plan->'row_equals') ? c.row_key AS anchored_in_real_row,
       (p.plan->'row_equals') @> c.fixed_equals AS contract_predicates_bound,
       c.operation_status,c.lifecycle_state_code,false AS production_authority
FROM candidate c
CROSS JOIN LATERAL (
  WITH input AS (SELECT c.request),
    authority AS (
      SELECT c.execution_id,c.operation_code,NULL::uuid AS receipt_id,'candidate'::text AS bound_version,
        c.operation_status,c.lifecycle_state_code,c.runtime_effect_enabled,c.pin,c.policy
      WHERE c.variant<>'absent'
    ),
` + engine + '\n) p ORDER BY c.case_code;';
console.log(query);
