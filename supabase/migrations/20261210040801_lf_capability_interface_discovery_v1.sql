-- Authoritative feed for the existing interface adapter and capability selector.
CREATE FUNCTION private.lf_capability_interface_discovery_v1(p_query jsonb) RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER
SET search_path = pg_catalog, public, private
AS $discovery$
WITH input AS MATERIALIZED (
  SELECT p_query->>'mode' AS mode,p_query->>'execution_id' AS execution_id,
    p_query->>'interface_code' AS interface_code,p_query->>'contract_sha256' AS contract_sha256,
    (jsonb_typeof(p_query)='object'
      AND p_query->>'schema_version'='LF_CAPABILITY_INTERFACE_QUERY_V1'
      AND p_query->>'mode' IN ('CURRENT','PINNED')
      AND jsonb_typeof(p_query->'execution_id')='string'
      AND nullif(btrim(p_query->>'execution_id'),'') IS NOT NULL
      AND jsonb_typeof(p_query->'interface_code')='string'
      AND length(p_query->>'interface_code') BETWEEN 1 AND 256
      AND btrim(p_query->>'interface_code')=p_query->>'interface_code'
      AND jsonb_typeof(p_query->'contract_sha256')='string'
      AND p_query->>'contract_sha256' ~ '^[0-9a-f]{64}$'
      AND octet_length(p_query::text)<=4096) IS TRUE AS valid
), context AS MATERIALIZED (
  SELECT i.mode,i.execution_id,i.interface_code,i.contract_sha256,'OPERATION/'||e.operation_code AS consumer_scope
  FROM input i JOIN public.lf_operation_execution e USING (execution_id)
  WHERE i.valid AND (i.mode='PINNED' OR e.status='IN_PROGRESS')
), source_revisions AS (
  SELECT c.capability_code,c.version,c.manifest_sha256
  FROM context q JOIN public.lf_capability_current c ON q.mode='CURRENT'
  JOIN public.lf_capability_registry r ON r.capability_code=c.capability_code AND r.status='ACTIVE'
  UNION ALL
  SELECT b.capability_code,b.bound_version,b.bound_manifest_sha256
  FROM context q JOIN public.lf_capability_binding b ON q.mode='PINNED'
    AND b.execution_id=q.execution_id AND b.binding_state IN ('BOUND','PINNED')
), offers AS MATERIALIZED (
  SELECT v.capability_code,v.version,v.manifest_sha256,v.release_state,
    v.manifest#>'{compatibility,provided_interfaces}' AS interfaces
  FROM source_revisions s JOIN public.lf_capability_version_registry v USING (capability_code,version,manifest_sha256)
  CROSS JOIN context q
  WHERE (q.mode='PINNED' OR v.release_state='RELEASED')
    AND EXISTS (
      SELECT 1 FROM jsonb_array_elements(
        CASE WHEN jsonb_typeof(v.manifest#>'{compatibility,provided_interfaces}')='array'
          THEN v.manifest#>'{compatibility,provided_interfaces}' ELSE '[]'::jsonb END
      ) offer(value)
      WHERE offer.value->>'interface_code'=q.interface_code
        AND offer.value->>'contract_sha256'=q.contract_sha256
        AND jsonb_typeof(offer.value->'consumer_scopes')='array'
        AND offer.value->'consumer_scopes' @> jsonb_build_array(q.consumer_scope)
    )
  ORDER BY v.capability_code LIMIT 21
), selectable AS MATERIALIZED (
  SELECT * FROM offers WHERE release_state='RELEASED'
), readback AS MATERIALIZED (
  SELECT private.lf_component_readback_projection_v1(jsonb_build_object(
    'mode',q.mode,'execution_id',q.execution_id,
    'keys',(SELECT jsonb_agg(jsonb_build_object('type','CAPABILITY','code',o.capability_code,'detail',true)) FROM selectable o),
    'checks','[]'::jsonb,'comparisons','[]'::jsonb,'include','[]'::jsonb,
    'page','{"size":20,"after":[]}'::jsonb
  ))->'components' AS components
  FROM context q WHERE (SELECT count(*) FROM offers) BETWEEN 1 AND 20
    AND EXISTS (SELECT 1 FROM selectable)
), records AS MATERIALIZED (
  SELECT o.capability_code,jsonb_build_object(
    'capability_code',o.capability_code,'version',o.version,'manifest_sha256',o.manifest_sha256,
    'release_state',o.release_state,'mode',q.mode,'execution_id',q.execution_id,
    'manifest',jsonb_build_object('capability_code',o.capability_code,'version',o.version,
       'compatibility',jsonb_build_object('provided_interfaces',o.interfaces)),
    'readback',c.value
  ) AS item
  FROM selectable o CROSS JOIN context q CROSS JOIN readback r
  JOIN LATERAL jsonb_array_elements(r.components) c(value)
    ON c.value#>>'{key,type}'='CAPABILITY'
    AND c.value#>>'{key,code}'=o.capability_code
    AND c.value#>>'{revision,version}'=o.version
    AND c.value#>>'{revision,manifest_sha256}'=o.manifest_sha256
)
SELECT jsonb_build_object(
  'schema_version','LF_CAPABILITY_INTERFACE_SOURCE_V1',
  'state',CASE WHEN NOT i.valid THEN 'BLOCKED'
               WHEN (SELECT count(*) FROM offers) BETWEEN 1 AND 20
                 AND (SELECT count(*) FROM records)=(SELECT count(*) FROM selectable)
               THEN CASE WHEN EXISTS (SELECT 1 FROM records) THEN 'PRESENT' ELSE 'HISTORICAL_ONLY' END
               ELSE 'UNDETERMINED' END,
  'code',CASE WHEN NOT i.valid THEN 'DISCOVERY_QUERY_INVALID'
              WHEN q.execution_id IS NULL THEN 'DISCOVERY_CONTEXT_UNATTESTED'
              WHEN (SELECT count(*) FROM offers)>20 THEN 'DISCOVERY_CANDIDATE_LIMIT'
              WHEN NOT EXISTS (SELECT 1 FROM offers) THEN 'INTERFACE_EVIDENCE_MISSING'
              WHEN (SELECT count(*) FROM records)<>(SELECT count(*) FROM selectable) THEN 'DISCOVERY_READBACK_UNATTESTED'
              WHEN NOT EXISTS (SELECT 1 FROM records) THEN 'DISCOVERY_HISTORY_ONLY'
              ELSE 'DISCOVERY_READBACK_READY' END,
  'context',CASE WHEN q.execution_id IS NOT NULL THEN jsonb_build_object(
    'mode',q.mode,'execution_id',q.execution_id,'consumer_scope',q.consumer_scope) END,
  'records',COALESCE((SELECT jsonb_agg(item ORDER BY capability_code) FROM records),'[]'::jsonb),
  'historical_references',COALESCE((
    SELECT jsonb_agg(to_jsonb(o)-'interfaces' ORDER BY o.capability_code)
    FROM offers o WHERE o.release_state<>'RELEASED' AND (SELECT count(*) FROM offers)<=20
  ),'[]'::jsonb)
) FROM input i LEFT JOIN context q ON true;
$discovery$;

REVOKE ALL ON FUNCTION private.lf_capability_interface_discovery_v1(jsonb)
  FROM PUBLIC, anon, authenticated, service_role, supabase_read_only_user;
