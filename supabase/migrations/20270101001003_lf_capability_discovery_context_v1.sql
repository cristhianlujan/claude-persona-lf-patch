-- Read-only discovery diagnostics. References cannot be used as offers.
DO $migration$
DECLARE
  fn constant regprocedure := 'private.lf_capability_interface_discovery_v1(jsonb)'::regprocedure;
  prior text := encode(sha256(convert_to(pg_get_functiondef(fn),'UTF8')),'hex');
BEGIN
  IF prior = 'a39d4516f98510363ec5034409d06707b0c2551892b17ff5d7e875b4248743ed' THEN RETURN; END IF;
  IF prior IS DISTINCT FROM '9105c6c8fdc202c256170154382b9a40c97c2dd20ce38dc045dbe0a81f50fb3f' THEN
    RAISE EXCEPTION 'DISCOVERY_REVISION_DRIFT';
  END IF;
  EXECUTE $ddl$CREATE OR REPLACE FUNCTION private.lf_capability_interface_discovery_v1(p_query jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
WITH input AS MATERIALIZED (
  SELECT p_query->>'mode' AS mode,p_query->>'execution_id' AS execution_id,
    p_query->>'interface_code' AS interface_code,p_query->>'contract_sha256' AS contract_sha256,p_query->'need' AS need,
    (jsonb_typeof(p_query)='object'
      AND p_query->>'schema_version'='LF_CAPABILITY_INTERFACE_QUERY_V1'
      AND p_query->>'mode' IN ('CURRENT','PINNED')
      AND jsonb_typeof(p_query->'execution_id')='string'
      AND nullif(btrim(p_query->>'execution_id'),'') IS NOT NULL
      AND CASE WHEN p_query ? 'need' THEN NOT (p_query ?| ARRAY['interface_code','contract_sha256'])
        AND private.lf_capability_interface_need_valid_v1(p_query->'need')
        ELSE jsonb_typeof(p_query->'interface_code')='string'
          AND length(p_query->>'interface_code') BETWEEN 1 AND 256
          AND btrim(p_query->>'interface_code')=p_query->>'interface_code'
          AND jsonb_typeof(p_query->'contract_sha256')='string'
          AND p_query->>'contract_sha256' ~ '^[0-9a-f]{64}$'
        END
      AND octet_length(p_query::text)<=4096) IS TRUE AS valid
), context AS MATERIALIZED (
  SELECT i.mode,i.execution_id,i.interface_code,i.contract_sha256,i.need,'OPERATION/'||e.operation_code AS consumer_scope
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
  SELECT DISTINCT v.capability_code,v.version,v.manifest_sha256,v.release_state,
    v.manifest#>'{compatibility,provided_interfaces}' AS interfaces,
    jsonb_build_object('interface_code',offer.value->>'interface_code',
      'contract_sha256',offer.value->>'contract_sha256') AS requirement,
    d.metadata, d.metadata_count,v.manifest,
    CASE WHEN d.metadata_count>0 THEN v.manifest->'contract'->(d.metadata->>'material_key')
      WHEN offer.value->>'interface_code'='EVALUATION_CRITERIA_MATERIAL_V1'
        THEN v.manifest#>'{contract,evaluation_material}' END AS raw_material,
    (d.metadata_count>0 OR offer.value->>'interface_code'='EVALUATION_CRITERIA_MATERIAL_V1') AS requires_material
  FROM source_revisions s JOIN public.lf_capability_version_registry v USING (capability_code,version,manifest_sha256)
  CROSS JOIN context q
  CROSS JOIN LATERAL jsonb_array_elements(
    CASE WHEN jsonb_typeof(v.manifest#>'{compatibility,provided_interfaces}')='array'
      THEN v.manifest#>'{compatibility,provided_interfaces}' ELSE '[]'::jsonb END
  ) offer(value)
  CROSS JOIN LATERAL (
    SELECT count(*) AS metadata_count,(jsonb_agg(m.value)->0) AS metadata,
      bool_or(m.value->'compatibility'=q.need->'compatibility' AND m.value->>'material_type'=q.need->>'material_type'
        AND m.value->'purpose_codes' @> jsonb_build_array(q.need->>'purpose_code')) AS matches_need
    FROM jsonb_array_elements(CASE WHEN jsonb_typeof(v.manifest#>'{compatibility,interface_discovery}')='array'
      THEN v.manifest#>'{compatibility,interface_discovery}' ELSE '[]'::jsonb END) m(value)
    WHERE m.value->>'interface_code'=offer.value->>'interface_code'
      AND m.value->>'contract_sha256'=offer.value->>'contract_sha256'
  ) d
  WHERE (q.mode='PINNED' OR v.release_state='RELEASED')
    AND offer.value->>'contract_sha256' ~ '^[a-f0-9]{64}$'
    AND length(offer.value->>'interface_code') BETWEEN 1 AND 256
    AND btrim(offer.value->>'interface_code')=offer.value->>'interface_code'
    AND jsonb_typeof(offer.value->'consumer_scopes')='array'
    AND offer.value->'consumer_scopes' @> jsonb_build_array(q.consumer_scope)
    AND CASE WHEN q.need IS NULL THEN offer.value->>'interface_code'=q.interface_code
      AND offer.value->>'contract_sha256'=q.contract_sha256 ELSE d.matches_need END
  ORDER BY v.capability_code,requirement LIMIT 21
), selectable AS MATERIALIZED (
  SELECT o.*, CASE o.raw_material->>'schema_version'
    WHEN 'LF_EVALUATION_CRITERIA_MATERIAL_V1' THEN o.raw_material->'criteria'
    WHEN 'LF_CAPABILITY_INTERFACE_MATERIAL_V1' THEN o.raw_material->'payload'
    END AS payload
  FROM offers o WHERE o.release_state='RELEASED'
), readback AS MATERIALIZED (
  SELECT private.lf_component_readback_projection_v1(jsonb_build_object(
    'mode',q.mode,'execution_id',q.execution_id,
    'keys',(SELECT jsonb_agg(jsonb_build_object('type','CAPABILITY','code',o.capability_code,'detail',true))
      FROM (SELECT DISTINCT capability_code FROM selectable) o),
    'checks','[]'::jsonb,'comparisons','[]'::jsonb,'include','[]'::jsonb,
    'page','{"size":20,"after":[]}'::jsonb
  ))->'components' AS components
  FROM context q WHERE (SELECT count(*) FROM offers) BETWEEN 1 AND 20
    AND EXISTS (SELECT 1 FROM selectable)
), records AS MATERIALIZED (
  SELECT o.capability_code,o.requirement,jsonb_build_object(
    'capability_code',o.capability_code,'version',o.version,'manifest_sha256',o.manifest_sha256,
    'release_state',o.release_state,'mode',q.mode,'execution_id',q.execution_id,
    'manifest',jsonb_build_object('capability_code',o.capability_code,'version',o.version,
       'compatibility',jsonb_build_object('provided_interfaces',o.interfaces)),
    'readback',c.value
  ) || CASE WHEN q.need IS NOT NULL THEN jsonb_build_object('matched_requirement',o.requirement)
      ELSE '{}'::jsonb END
    || CASE WHEN o.metadata_count=1 THEN jsonb_build_object('material_projection',jsonb_build_object(
      'payload',o.payload,'material_type',o.metadata->>'material_type','compatibility',o.metadata->'compatibility',
      'payload_member',CASE o.raw_material->>'schema_version'
        WHEN 'LF_EVALUATION_CRITERIA_MATERIAL_V1' THEN 'criteria'
        ELSE coalesce(o.raw_material->>'payload_member','payload') END,
      'material_sha256',o.raw_material->>'material_sha256',
      'material_jsonb_sha256',o.raw_material->>'material_jsonb_sha256',
      'material_digest_basis',o.raw_material->>'material_digest_basis','source',o.raw_material->'source'))
      ELSE '{}'::jsonb END
    || CASE WHEN q.need IS NULL AND o.raw_material->>'schema_version'='LF_EVALUATION_CRITERIA_MATERIAL_V1'
      THEN jsonb_build_object('evaluation_material',o.raw_material) ELSE '{}'::jsonb END AS item
  FROM selectable o CROSS JOIN context q CROSS JOIN readback r
  JOIN LATERAL jsonb_array_elements(r.components) c(value)
    ON c.value#>>'{key,type}'='CAPABILITY'
    AND c.value#>>'{key,code}'=o.capability_code
    AND c.value#>>'{revision,version}'=o.version
    AND c.value#>>'{revision,manifest_sha256}'=o.manifest_sha256
  WHERE NOT o.requires_material OR (
    o.metadata_count<=1
    AND (o.metadata_count=0 OR (
      o.metadata->>'material_key' ~ '^[a-z][a-z0-9_]{0,63}$'
      AND private.lf_component_digest_v1(o.manifest)=o.manifest_sha256
      AND o.metadata#>>'{compatibility,payload_member}'=CASE o.raw_material->>'schema_version'
        WHEN 'LF_EVALUATION_CRITERIA_MATERIAL_V1' THEN 'criteria'
        ELSE coalesce(o.raw_material->>'payload_member','payload') END
      AND private.lf_capability_interface_need_valid_v1(jsonb_build_object(
        'purpose_code',o.metadata#>>'{purpose_codes,0}','material_type',o.metadata->'material_type',
        'compatibility',o.metadata->'compatibility'))
      AND CASE WHEN jsonb_typeof(o.metadata->'purpose_codes')='array'
        THEN jsonb_array_length(o.metadata->'purpose_codes') BETWEEN 1 AND 16
        ELSE false END
    ))
    AND CASE o.raw_material->>'schema_version'
      WHEN 'LF_EVALUATION_CRITERIA_MATERIAL_V1' THEN CASE WHEN jsonb_typeof(o.payload)='array'
        THEN jsonb_array_length(o.payload) BETWEEN 1 AND 64 ELSE false END
      WHEN 'LF_CAPABILITY_INTERFACE_MATERIAL_V1' THEN CASE
        WHEN o.raw_material->>'payload_member'='criteria' THEN CASE WHEN jsonb_typeof(o.payload)='array'
          THEN jsonb_array_length(o.payload) BETWEEN 1 AND 64 ELSE false END
        ELSE coalesce(o.raw_material->>'payload_member','payload')='payload'
          AND jsonb_typeof(o.payload) IN ('array','object') END
      ELSE false END
    AND o.raw_material->>'interface_code'=o.requirement->>'interface_code'
    AND o.raw_material->>'contract_sha256'=o.requirement->>'contract_sha256'
    AND o.raw_material->>'material_digest_basis'='SORTED_COMPACT_UTF8_JSON_V1'
    AND o.raw_material->>'material_sha256' ~ '^[0-9a-f]{64}$'
    AND o.raw_material#>>'{source,git_blob_sha}' ~ '^[0-9a-f]{40}$'
    AND o.raw_material#>>'{source,source_sha256}' ~ '^[0-9a-f]{64}$'
    AND nullif(btrim(o.raw_material#>>'{source,ref}'),'') IS NOT NULL
    AND o.raw_material->>'material_jsonb_sha256'=private.lf_component_digest_v1(o.payload)
    AND octet_length(o.raw_material::text)<=49152
    AND public.lf_qualification_current_v1('CAPABILITY',o.capability_code,o.manifest_sha256)
  ) IS TRUE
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
    'mode',q.mode,'execution_id',q.execution_id,'consumer_scope',q.consumer_scope)
    || CASE WHEN q.need IS NOT NULL THEN jsonb_build_object('need',q.need) ELSE '{}'::jsonb END END,
  'records',COALESCE((SELECT jsonb_agg(item ORDER BY capability_code,requirement) FROM records),'[]'::jsonb),
  'historical_references',COALESCE((
    SELECT jsonb_agg(jsonb_build_object('capability_code',o.capability_code,'version',o.version,
      'manifest_sha256',o.manifest_sha256,'release_state',o.release_state)
      || CASE WHEN q.need IS NOT NULL THEN jsonb_build_object('matched_requirement',o.requirement) ELSE '{}'::jsonb END
      ORDER BY o.capability_code,o.requirement)
    FROM offers o WHERE o.release_state<>'RELEASED' AND (SELECT count(*) FROM offers)<=20
  ),'[]'::jsonb)
) || CASE WHEN q.need IS NOT NULL THEN jsonb_build_object('requirements',COALESCE((
  SELECT jsonb_agg(o.requirement ORDER BY o.requirement) FROM (SELECT DISTINCT requirement FROM offers) o
  WHERE (SELECT count(*) FROM offers)<=20
),'[]'::jsonb)) ELSE '{}'::jsonb END
|| CASE WHEN q.execution_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM offers)
 THEN jsonb_build_object('discovery_context',jsonb_build_object(
   'effect_authority',false,
   'request',CASE WHEN q.need IS NOT NULL THEN jsonb_build_object('need',q.need)
                  ELSE jsonb_build_object('interface_code',q.interface_code,'contract_sha256',q.contract_sha256) END,
   'references',COALESCE((
     SELECT jsonb_agg(jsonb_build_object(
       'capability_code',ref.capability_code,'version',ref.version,
       'manifest_sha256',ref.manifest_sha256,'owner_scope',ref.owner_scope,
       'consumer_scope',q.consumer_scope,'effect_authority',false) ORDER BY ref.capability_code)
     FROM (
       SELECT v.capability_code,v.version,v.manifest_sha256,r.owner_scope
       FROM source_revisions s JOIN public.lf_capability_version_registry v
         USING(capability_code,version,manifest_sha256)
       JOIN public.lf_capability_registry r ON r.capability_code=v.capability_code
       WHERE r.status='ACTIVE' AND v.release_state='RELEASED'
         AND (('OPERATION/'||(v.manifest#>>'{usage,consumer_operation}'))=q.consumer_scope
              OR (q.need IS NULL AND v.manifest#>'{compatibility,provided_interfaces}' @>
                  jsonb_build_array(jsonb_build_object('interface_code',q.interface_code,
                    'consumer_scopes',jsonb_build_array(q.consumer_scope)))))
         AND v.manifest->>'capability_code'=v.capability_code
         AND v.manifest->>'version'=v.version
         AND length(v.capability_code) BETWEEN 1 AND 128
         AND length(r.owner_scope) BETWEEN 1 AND 128 AND length(v.version) BETWEEN 1 AND 64
       ORDER BY v.capability_code LIMIT 21
     ) ref HAVING count(*) BETWEEN 1 AND 20
   ),'[]'::jsonb)))
 ELSE '{}'::jsonb END
FROM input i LEFT JOIN context q ON true;
$function$;
$ddl$;
  IF encode(sha256(convert_to(pg_get_functiondef(fn),'UTF8')),'hex') IS DISTINCT FROM 'a39d4516f98510363ec5034409d06707b0c2551892b17ff5d7e875b4248743ed' THEN
    RAISE EXCEPTION 'DISCOVERY_READBACK_DRIFT';
  END IF;
END $migration$;
