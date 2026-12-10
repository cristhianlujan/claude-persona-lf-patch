-- One contract-driven planner for the existing sandbox invoker.
-- Registry, canonical receipt and binding stay in the existing LF authorities.
CREATE FUNCTION private.lf_sandbox_construction_plan_v2(
  p_execution_id text,
  p_dispatch_receipt_id uuid,
  p_request jsonb
) RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER
SET search_path = pg_catalog, public, private
AS $engine$
WITH input AS (
  SELECT p_request AS request
), authority AS (
  SELECT e.execution_id, e.operation_code, d.receipt_id, b.bound_version,
         r.status AS operation_status,r.lifecycle_state_code,c.allowed->'runtime_effect_enabled' AS runtime_effect_enabled,
         d.dispatch_scope->'sandbox_construction' AS pin,
         c.allowed->'sandbox_construction' AS policy
  FROM private.lf_orchestrator_dispatch_receipts_v1 d
  JOIN public.lf_operation_execution e ON e.execution_id=d.consumer_execution_id
  JOIN public.lf_operation_execution o ON o.execution_id=d.orchestrator_execution_id
  JOIN public.lf_operation_registry r ON r.operation_code=e.operation_code
  JOIN public.lf_capability_binding b
    ON b.execution_id=e.execution_id AND b.capability_code=d.capability_code
  JOIN public.lf_capability_version_registry v
    ON v.capability_code=b.capability_code AND v.version=b.bound_version AND v.manifest_sha256=b.bound_manifest_sha256
  JOIN public.lf_operation_contracts c
    ON c.operation_code=e.operation_code
   AND c.contract_code=d.dispatch_scope#>>'{sandbox_construction,contract_code}'
   AND c.contract_sha=d.dispatch_scope#>>'{sandbox_construction,contract_sha256}'
  WHERE d.receipt_id=p_dispatch_receipt_id AND e.execution_id=p_execution_id
    AND d.capability_code='SANDBOX_CONSTRUCTION'
    AND d.guard_code='ORCHESTRATOR_EXECUTION_GUARD_V1'
    AND e.status='IN_PROGRESS' AND o.status='IN_PROGRESS'
    AND e.manifest->>'orchestrator_execution_id'=d.orchestrator_execution_id
    AND e.manifest->>'plan_digest'=d.plan_digest
    AND e.manifest->>'capability_code'=d.capability_code
    AND e.manifest->'sandbox_construction'=d.dispatch_scope->'sandbox_construction'
    AND b.binding_state IN ('BOUND','PINNED')
    AND v.release_state='RELEASED'
    AND v.manifest#>>'{contract,schema_version}'='LF_SANDBOX_CONSTRUCTION_V2'
    AND v.manifest_sha256=d.dispatch_scope#>>'{sandbox_construction,manifest_sha256}'
    AND c.status='ACTIVE_ENFORCEMENT'
    AND c.contract_sha ~ '^[0-9a-f]{64}$'
    AND private.lf_component_digest_v1(c.allowed->'sandbox_construction')
      =d.dispatch_scope#>>'{sandbox_construction,policy_sha256}'
),
-- Begin shared resolver
targets AS MATERIALIZED (
  SELECT a.*, t.target
  FROM authority a CROSS JOIN input i
  CROSS JOIN LATERAL jsonb_array_elements(
    CASE WHEN jsonb_typeof(a.policy->'targets')='array' THEN a.policy->'targets' ELSE '[]'::jsonb END
  ) t(target)
  WHERE a.policy->>'domain_code'=a.pin->>'domain_code'
    AND t.target->>'code'=i.request->>'target_code'
    AND t.target->>'code'=a.pin->>'target_code'
), descriptors AS (
  SELECT t.*, i.request, t.target->'actions'->(i.request->>'action') AS action,
         c.oid AS relation_oid, c.relrowsecurity AS row_security
  FROM targets t CROSS JOIN input i
  LEFT JOIN pg_namespace n ON n.nspname=t.target->>'schema'
  LEFT JOIN pg_class c ON c.relnamespace=n.oid AND c.relname=t.target->>'relation' AND c.relkind IN ('r','p')
), limits AS (
  SELECT d.*,
    CASE WHEN jsonb_typeof(request->'limit')='number' AND request->>'limit' ~ '^[1-9][0-9]{0,9}$'
      THEN (request->>'limit')::bigint END AS requested_rows,
    CASE WHEN jsonb_typeof(action->'max_rows')='number' AND action->>'max_rows' ~ '^[1-9][0-9]{0,9}$'
      THEN (action->>'max_rows')::bigint END AS maximum_rows
  FROM descriptors d
), verified AS (
  SELECT l.*,
    CASE
      WHEN pin->>'scope' IS DISTINCT FROM 'SANDBOX_ONLY'
        OR pin->>'cost_policy' IS DISTINCT FROM 'ZERO_COST_ONLY'
        OR coalesce(pin->>'executor_mode','') NOT IN ('GPT_NATIVE','CLAUDE_NATIVE')
        THEN 'SANDBOX_EXECUTION_SCOPE_DENIED'
      WHEN (lifecycle_state_code='OP_OPERATIONAL'
          OR (lifecycle_state_code='OP_CANDIDATE' AND operation_status='SANDBOX_ACTIVE')) IS NOT TRUE
        THEN 'SANDBOX_OPERATION_LIFECYCLE_DENIED'
      WHEN relation_oid IS NULL OR row_security IS NOT TRUE THEN 'SANDBOX_DESTINATION_UNVERIFIED'
      WHEN nullif(btrim(target->>'invoker_ref'),'') IS NULL
        OR target->>'invoker_ref' IS DISTINCT FROM pin->>'invoker_ref'
        OR request->>'action' IS DISTINCT FROM pin->>'action'
        OR jsonb_typeof(action) IS DISTINCT FROM 'object'
        THEN 'SANDBOX_ACTION_OR_INVOKER_DENIED'
      WHEN coalesce(action->>'effect','') NOT IN ('READ_ONLY','MUTATION')
        THEN 'SANDBOX_EFFECT_UNDETERMINED'
      WHEN action->>'effect'='MUTATION' AND runtime_effect_enabled IS DISTINCT FROM 'true'::jsonb
        THEN 'SANDBOX_CONTRACT_EFFECT_DISABLED'
      WHEN requested_rows IS NULL OR maximum_rows IS NULL OR requested_rows>maximum_rows
        THEN 'SANDBOX_ROW_LIMIT_DENIED'
      WHEN jsonb_typeof(action->'row_constraint') IS DISTINCT FROM 'object'
        OR jsonb_typeof(action#>'{row_constraint,fixed_equals}') IS DISTINCT FROM 'object'
        OR jsonb_typeof(pin->'row_ref') IS NULL
        OR jsonb_typeof(pin->'row_ref') NOT IN ('string','number')
        OR nullif(btrim(pin->>'row_ref'),'') IS NULL
        OR NOT EXISTS (
          SELECT 1 FROM pg_attribute p
          WHERE p.attrelid=l.relation_oid AND p.attnum>0 AND NOT p.attisdropped
            AND p.attname=action#>>'{row_constraint,key}'
        )
        OR EXISTS (
          SELECT 1 FROM jsonb_each(
            CASE WHEN jsonb_typeof(action#>'{row_constraint,fixed_equals}')='object'
              THEN action#>'{row_constraint,fixed_equals}' ELSE '{}'::jsonb END
          ) predicate(column_name,value)
          WHERE predicate.column_name=action#>>'{row_constraint,key}'
            OR jsonb_typeof(predicate.value) NOT IN ('string','number','boolean')
            OR NOT EXISTS (
              SELECT 1 FROM pg_attribute p WHERE p.attrelid=l.relation_oid AND p.attnum>0
                AND NOT p.attisdropped AND p.attname=predicate.column_name
            )
        ) THEN 'SANDBOX_ROW_SCOPE_UNVERIFIED'
      WHEN jsonb_typeof(action->'columns') IS DISTINCT FROM 'array'
        OR jsonb_typeof(request->'columns') IS DISTINCT FROM 'array'
        OR (CASE WHEN jsonb_typeof(request->'columns')='array' THEN jsonb_array_length(request->'columns') ELSE 0 END)=0
        OR EXISTS (
          SELECT 1 FROM jsonb_array_elements(
            CASE WHEN jsonb_typeof(request->'columns')='array' THEN request->'columns' ELSE '[]'::jsonb END
          ) x(value)
          WHERE jsonb_typeof(x.value) IS DISTINCT FROM 'string'
            OR NOT coalesce((action->'columns') @> jsonb_build_array(x.value),false)
            OR NOT EXISTS (
              SELECT 1 FROM pg_attribute p WHERE p.attrelid=l.relation_oid
                AND p.attnum>0 AND NOT p.attisdropped AND p.attname=x.value#>>'{}'
            )
        ) THEN 'SANDBOX_COLUMNS_DENIED'
    END AS rejection
  FROM limits l
), result AS (
  SELECT CASE
    WHEN jsonb_typeof(i.request) IS DISTINCT FROM 'object'
      OR CASE WHEN jsonb_typeof(i.request)='object' THEN
        (i.request - ARRAY['target_code','action','columns','limit']) <> '{}'::jsonb ELSE true END
      OR jsonb_typeof(i.request->'target_code') IS DISTINCT FROM 'string'
      OR jsonb_typeof(i.request->'action') IS DISTINCT FROM 'string'
      THEN jsonb_build_object('state','BLOCK','code','SANDBOX_REQUEST_INVALID')
    WHEN (SELECT count(*) FROM authority)<>1
      THEN jsonb_build_object('state','UNDETERMINED','code','SANDBOX_AUTHORITY_UNRESOLVED')
    WHEN (SELECT count(*) FROM targets)<>1
      THEN jsonb_build_object('state','BLOCK','code','SANDBOX_TARGET_UNRESOLVED')
    ELSE (
      SELECT CASE WHEN rejection IS NOT NULL THEN jsonb_build_object('state','BLOCK','code',rejection)
        ELSE jsonb_build_object(
          'state','READY_FOR_NATIVE_INVOKER','execution_id',execution_id,'dispatch_receipt_id',receipt_id,
          'operation_code',operation_code,'domain_code',policy->>'domain_code','version',bound_version,
          'target_code',target->>'code','target_schema',target->>'schema','target_relation',target->>'relation',
          'invoker_ref',target->>'invoker_ref','action',request->>'action','effect',action->>'effect',
          'columns',request->'columns',
          'row_equals',(action#>'{row_constraint,fixed_equals}')
            || jsonb_build_object(action#>>'{row_constraint,key}',pin->'row_ref'),'limit',requested_rows,
          'scope',pin->>'scope','cost_policy',pin->>'cost_policy',
          'contract_sha256',pin->>'contract_sha256','policy_sha256',pin->>'policy_sha256',
          'manifest_sha256',pin->>'manifest_sha256'
        ) END FROM verified
    )
  END AS plan FROM input i
)
SELECT plan FROM result;
-- End shared resolver
$engine$;

REVOKE ALL ON FUNCTION private.lf_sandbox_construction_plan_v2(text,uuid,jsonb)
  FROM PUBLIC, anon, authenticated, service_role;
