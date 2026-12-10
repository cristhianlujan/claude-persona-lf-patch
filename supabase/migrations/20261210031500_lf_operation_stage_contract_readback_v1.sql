-- Read existing step and event contracts without deciding admission or applicability.
CREATE FUNCTION private.lf_operation_stage_contract_readback_v1(p_query jsonb) RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER
SET search_path = pg_catalog, public, private
AS $stage$
WITH input AS MATERIALIZED (
  SELECT p_query->>'mode' AS mode,p_query->>'operation_code' AS operation_code,
    p_query->>'execution_id' AS execution_id,
    p_query->>'request_ref' AS request_ref,p_query->>'step_id' AS step_id,
    p_query->>'operation_contract_code' AS operation_contract_code,p_query->>'event_code' AS event_code,
    (jsonb_typeof(p_query)='object' AND p_query->>'schema_version'='LF_OPERATION_STAGE_QUERY_V1'
      AND p_query->>'mode' IN ('CURRENT','PINNED')
      AND nullif(btrim(p_query->>'operation_code'),'') IS NOT NULL
      AND ((nullif(btrim(p_query->>'execution_id'),'') IS NOT NULL
          AND nullif(btrim(p_query->>'step_id'),'') IS NOT NULL)
        OR (p_query->>'mode'='CURRENT' AND p_query->>'execution_id' IS NULL
          AND nullif(btrim(p_query->>'request_ref'),'') IS NOT NULL))
      AND octet_length(p_query::text)<=4096) IS TRUE AS valid
), operation AS MATERIALIZED (
  SELECT i.*,r.version,
    CASE WHEN i.mode='PINNED' THEN
      (private.lf_execution_pin_current_v1(i.execution_id,'OPERATION_REVISION')).pin_sha256
    ELSE public.lf_operation_revision_sha256_v1(r.operation_code) END AS revision_sha256,
    private.lf_step_contract_set_v1(r.operation_code) AS current_step_contracts,
    CASE WHEN i.mode='PINNED' THEN
      (private.lf_execution_pin_current_v1(i.execution_id,'STEP_CONTRACT_SET')).pin_payload->'steps' END AS pinned_step_contracts
  FROM input i JOIN public.lf_operation_registry r USING (operation_code)
  WHERE i.valid AND (
    i.execution_id IS NULL OR EXISTS (
      SELECT 1 FROM public.lf_operation_execution e
      WHERE e.execution_id=i.execution_id AND e.operation_code=i.operation_code
    )
  )
), steps AS MATERIALIZED (
  SELECT s.step_id,s.contract_code,s.step_order,s.execution_order,
    o.current_step_contracts->>s.step_id AS current_step_sha256,
    dense_rank() OVER (ORDER BY coalesce(s.execution_order,s.step_order)) AS position
  FROM operation o JOIN public.lf_operation_step_contracts s USING (operation_code)
  WHERE s.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
    AND (o.step_id IS NULL OR s.step_id=o.step_id)
), selected AS MATERIALIZED (
  SELECT * FROM steps WHERE position=1
), proven_step AS MATERIALIZED (
  SELECT s.* FROM selected s CROSS JOIN operation o
  WHERE s.current_step_sha256 ~ '^[0-9a-f]{64}$'
    AND (o.mode='CURRENT' OR o.pinned_step_contracts->>s.step_id=s.current_step_sha256)
), binding_contract AS MATERIALIZED (
  SELECT c.contract_code,c.contract_sha,c.allowed->'lifecycle' AS lifecycle
  FROM operation o JOIN public.lf_operation_contracts c USING (operation_code)
  WHERE c.contract_code=o.operation_contract_code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
    AND c.contract_sha ~ '^[0-9a-f]{64}$' AND o.mode='CURRENT'
), event_ref AS MATERIALIZED (
  SELECT e.event_type,e.contract_version,e.contract_sha256
  FROM operation o CROSS JOIN proven_step s CROSS JOIN binding_contract c
  CROSS JOIN LATERAL jsonb_array_elements(
    CASE WHEN jsonb_typeof(c.lifecycle->'events')='array' THEN c.lifecycle->'events' ELSE '[]'::jsonb END
  ) item(value)
  JOIN private.lf_event_type_contracts_v2 e
    ON e.event_type=item.value->>'event_code' AND e.active
    AND e.contract_sha256=item.value->>'event_contract_sha256'
  WHERE item.value->>'step_id'=s.step_id AND e.event_type=o.event_code
)
SELECT jsonb_build_object(
  'schema_version','LF_OPERATION_STAGE_CONTEXT_V1',
  'state',CASE WHEN NOT i.valid THEN 'BLOCKED'
    WHEN (SELECT count(*) FROM proven_step)<>1 OR coalesce(o.revision_sha256,'') !~ '^[0-9a-f]{64}$'
      THEN 'UNDETERMINED' ELSE 'PRESENT' END,
  'code',CASE WHEN NOT i.valid THEN 'STAGE_QUERY_INVALID'
    WHEN o.operation_code IS NULL THEN 'OPERATION_CONTEXT_UNATTESTED'
    WHEN coalesce(o.revision_sha256,'') !~ '^[0-9a-f]{64}$' THEN 'OPERATION_REVISION_UNATTESTED'
    WHEN (SELECT count(*) FROM proven_step)<>1 THEN 'STEP_CONTRACT_UNRESOLVED'
    ELSE 'STEP_CONTRACT_RESOLVED' END,
  'mode',i.mode,'operation_code',o.operation_code,
  'operation_version',CASE WHEN i.mode='CURRENT' THEN o.version END,
  'execution_id',o.execution_id,'request_ref',o.request_ref,
  'operation_revision_sha256',o.revision_sha256,
  'pinned_step_contract_sha256',o.pinned_step_contracts->>o.step_id,
  'stage',CASE WHEN (SELECT count(*) FROM proven_step)=1 THEN (
    SELECT jsonb_build_object('step_id',s.step_id,'contract_code',s.contract_code,
       'contract_sha256',s.current_step_sha256,
       'lifecycle_stage',CASE WHEN o.mode='CURRENT' THEN private.lf_step_stage_v1(o.operation_code,s.step_id) END,
       'execution_order',coalesce(s.execution_order,s.step_order),
       'contract_ref','supabase://public/lf_operation_step_contracts/'||o.operation_code||'/'||s.step_id)
    FROM proven_step s) END,
  'domain',(SELECT CASE WHEN count(*)=1 THEN min(lifecycle->>'domain') END FROM binding_contract),
  'event',CASE WHEN o.event_code IS NOT NULL THEN CASE WHEN (SELECT count(*) FROM event_ref)=1 THEN (
    SELECT jsonb_build_object('state','PRESENT','event_code',e.event_type,
      'contract_version',e.contract_version,'contract_sha256',e.contract_sha256,
      'contract_ref','supabase://private/lf_event_type_contracts_v2/'||e.event_type) FROM event_ref e
    ) ELSE jsonb_build_object('state','UNDETERMINED','code','EVENT_CONTRACT_UNATTESTED') END END
) FROM input i LEFT JOIN operation o ON true;
$stage$;

REVOKE ALL ON FUNCTION private.lf_operation_stage_contract_readback_v1(jsonb)
  FROM PUBLIC, anon, authenticated, service_role, supabase_read_only_user;
