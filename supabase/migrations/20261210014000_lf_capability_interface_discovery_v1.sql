-- Private discovery adapter for the existing Capability Selector and Readback.
-- The registered contract and the existing pointer or binding own every fact.
CREATE FUNCTION private.lf_capability_interface_discovery_v1(p_query jsonb) RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER
SET search_path = pg_catalog, public, private
AS $discovery$
WITH request AS MATERIALIZED (
  SELECT p_query AS query,
     p_query->>'mode' AS mode,
     p_query->>'execution_id' AS execution_id,
     p_query->>'interface_id' AS interface_id,
     p_query->>'contract_sha256' AS contract_sha256,
     (jsonb_typeof(p_query)='object'
      AND p_query->>'schema_version'='LF_CAPABILITY_INTERFACE_QUERY_V1'
      AND p_query->>'mode' IN ('CURRENT','PINNED')
      AND jsonb_typeof(p_query->'interface_id')='string'
      AND length(p_query->>'interface_id') BETWEEN 1 AND 256
      AND btrim(p_query->>'interface_id')=p_query->>'interface_id'
      AND jsonb_typeof(p_query->'contract_sha256')='string'
      AND p_query->>'contract_sha256' ~ '^[0-9a-f]{64}$'
      AND (p_query->>'mode'='CURRENT'
        OR (jsonb_typeof(p_query->'execution_id')='string' AND nullif(btrim(p_query->>'execution_id'),'') IS NOT NULL))
      AND octet_length(p_query::text)<=4096) IS TRUE AS valid
), source_revisions AS (
  SELECT c.capability_code,c.version,c.manifest_sha256
  FROM request q
  JOIN public.lf_capability_current c ON q.valid AND q.mode='CURRENT'
  JOIN public.lf_capability_registry r ON r.capability_code=c.capability_code AND r.status='ACTIVE'
  UNION ALL
  SELECT b.capability_code,b.bound_version,b.bound_manifest_sha256
  FROM request q
  JOIN public.lf_capability_binding b ON q.valid AND q.mode='PINNED'
    AND b.execution_id=q.execution_id
    AND b.binding_state IN ('BOUND','PINNED')
), offers AS MATERIALIZED (
  SELECT v.capability_code,v.version,v.manifest_sha256,v.release_state,
         private.lf_component_digest_v1(v.manifest->'contract') AS contract_sha256
  FROM source_revisions s
  JOIN public.lf_capability_version_registry v USING (capability_code,version,manifest_sha256)
  CROSS JOIN request q
  WHERE v.manifest#>>'{contract,schema_version}'=q.interface_id
    AND jsonb_typeof(v.manifest->'contract')='object'
    AND (q.mode='PINNED' OR v.release_state='RELEASED')
), exact_matches AS MATERIALIZED (
  SELECT o.* FROM offers o CROSS JOIN request q WHERE o.contract_sha256=q.contract_sha256
  ORDER BY o.capability_code LIMIT 21
), result AS (
  SELECT q.*,
    CASE WHEN NOT q.valid THEN 'BLOCKED'
         WHEN (SELECT count(*) FROM exact_matches)>20 THEN 'UNDETERMINED'
         WHEN EXISTS (SELECT 1 FROM exact_matches) THEN 'PRESENT'
         WHEN EXISTS (SELECT 1 FROM offers) THEN 'ABSENT'
         ELSE 'UNDETERMINED' END AS state,
    CASE WHEN NOT q.valid THEN 'DISCOVERY_QUERY_INVALID'
         WHEN (SELECT count(*) FROM exact_matches)>20 THEN 'DISCOVERY_CANDIDATE_LIMIT'
         WHEN EXISTS (SELECT 1 FROM exact_matches) THEN 'EXACT_CONTRACT_MATCH'
         WHEN EXISTS (SELECT 1 FROM offers) THEN 'INTERFACE_CONTRACT_INCOMPATIBLE'
         ELSE 'INTERFACE_EVIDENCE_MISSING' END AS code
  FROM request q
)
SELECT jsonb_build_object(
  'schema_version','LF_CAPABILITY_INTERFACE_DISCOVERY_V1','mode',r.mode,
  'state',r.state,'code',r.code,'interface_id',r.interface_id,
  'contract_sha256',r.contract_sha256,
  'candidates',CASE WHEN r.state='PRESENT' THEN
    (SELECT jsonb_agg(to_jsonb(m) ORDER BY m.capability_code) FROM exact_matches m) ELSE '[]'::jsonb END,
  'selector_input',CASE WHEN r.state='PRESENT' AND r.mode='CURRENT' THEN jsonb_build_object(
    'signals',jsonb_build_array(jsonb_build_object('type','CAPABILITY_INTERFACE','value',r.interface_id)),
    'catalog',(SELECT jsonb_agg(jsonb_build_object('capability_code',m.capability_code,
      'signal_type','CAPABILITY_INTERFACE','accepted_values',jsonb_build_array(r.interface_id))
      ORDER BY m.capability_code) FROM exact_matches m),
    'policy','{"fallback_capabilities":[]}'::jsonb) END
) FROM result r;
$discovery$;

REVOKE ALL ON FUNCTION private.lf_capability_interface_discovery_v1(jsonb)
  FROM PUBLIC, anon, authenticated, service_role, supabase_read_only_user;
