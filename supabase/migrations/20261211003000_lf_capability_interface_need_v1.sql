-- Extend the existing authenticated readback and register an immutable metadata revision.
BEGIN;
DO $guard$
DECLARE train text; n integer;
BEGIN
  SELECT count(*),min(e.execution_id) INTO n,train FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
    AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_capability_interface_need_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
  IF n<>1 OR public.lf_router_downstream_authority_validate_v1(train)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
  THEN RAISE EXCEPTION 'INTERFACE_NEED_TRAIN_AUTHORITY_REQUIRED'; END IF;
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.lf_capability_interface_discovery_v1(jsonb)'::regprocedure)
        IS DISTINCT FROM '093f3abd58c41d14ea34f8b517506ee2'
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_component_readback_v1(text,jsonb,jsonb)'::regprocedure)
        IS DISTINCT FROM 'b21cb7937844876334acda1573f6ade0'
  THEN RAISE EXCEPTION 'INTERFACE_NEED_SOURCE_DRIFT'; END IF;
END $guard$;

CREATE FUNCTION private.lf_capability_interface_need_valid_v1(p_need jsonb)
RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog'
AS $function$
  SELECT CASE WHEN jsonb_typeof(p_need)='object' AND jsonb_typeof(p_need->'compatibility')='object'
  THEN (p_need-ARRAY['purpose_code','material_type','compatibility'])='{}'::jsonb
    AND p_need->>'purpose_code' ~ '^[A-Z][A-Z0-9_]{1,63}$'
    AND p_need->>'material_type' ~ '^[A-Z][A-Z0-9_]{1,63}$'
    AND ((p_need->'compatibility')-ARRAY['schema_code','schema_sha256','payload_member'])='{}'::jsonb
    AND p_need#>>'{compatibility,schema_code}' ~ '^[A-Z][A-Z0-9_]{1,63}$'
    AND p_need#>>'{compatibility,schema_sha256}' ~ '^[a-f0-9]{64}$'
    AND p_need#>>'{compatibility,payload_member}' IN ('criteria','payload')
  ELSE false END IS TRUE
$function$;
REVOKE ALL ON FUNCTION private.lf_capability_interface_need_valid_v1(jsonb)
  FROM PUBLIC, anon, authenticated, service_role, supabase_read_only_user;

CREATE OR REPLACE FUNCTION private.lf_capability_interface_discovery_v1(p_query jsonb)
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
    || CASE WHEN o.raw_material->>'schema_version'='LF_EVALUATION_CRITERIA_MATERIAL_V1'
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
FROM input i LEFT JOIN context q ON true;
$function$;

CREATE OR REPLACE FUNCTION public.lf_component_readback_v1(p_authority_execution_id text, p_caller jsonb, p_query jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
  WITH valid_input AS MATERIALIZED (
    SELECT CASE WHEN jsonb_typeof(p_query)='object' AND jsonb_typeof(p_caller)='object'
      AND p_query->>'mode' IN ('CURRENT','PINNED')
      AND jsonb_typeof(p_query->'keys')='array'
      AND jsonb_typeof(p_query->'checks')='array'
      AND jsonb_typeof(p_query->'comparisons')='array'
      AND jsonb_typeof(p_query->'include')='array'
      AND jsonb_typeof(p_query#>'{page,after}')='array'
      AND p_query#>>'{page,size}' ~ '^([1-9]|1[0-9]|20)$'
      THEN jsonb_array_length(p_query->'keys')<=48
        AND jsonb_array_length(p_query->'checks')<=32
        AND jsonb_array_length(p_query->'comparisons')<=8
        AND jsonb_array_length(p_query->'include')<=5
        AND jsonb_array_length(p_query#>'{page,after}')<=41
        AND octet_length(p_query::text)<=131072
        AND CASE
          WHEN NOT (p_query ? 'modular_context') THEN true
          WHEN jsonb_typeof(p_query->'modular_context')='object' THEN
            ((p_query->'modular_context') - ARRAY['stage','interface'])='{}'::jsonb
            AND ((p_query->'modular_context') ?| ARRAY['stage','interface'])
            AND CASE
              WHEN NOT (p_query->'modular_context' ? 'stage') THEN true
              WHEN jsonb_typeof(p_query#>'{modular_context,stage}')='object' THEN
                ((p_query#>'{modular_context,stage}') - ARRAY['step_id','operation_contract_code','event_code'])='{}'::jsonb
                AND jsonb_typeof(p_query#>'{modular_context,stage,step_id}')='string'
                AND p_query#>>'{modular_context,stage,step_id}' ~ '^[a-z][a-z0-9_]{0,95}$'
                AND (
                  NOT ((p_query#>'{modular_context,stage}') ?| ARRAY['operation_contract_code','event_code'])
                  OR (
                    jsonb_typeof(p_query#>'{modular_context,stage,operation_contract_code}')='string'
                    AND length(btrim(p_query#>>'{modular_context,stage,operation_contract_code}')) BETWEEN 1 AND 256
                    AND jsonb_typeof(p_query#>'{modular_context,stage,event_code}')='string'
                    AND length(btrim(p_query#>>'{modular_context,stage,event_code}')) BETWEEN 1 AND 256
                  ) IS TRUE
                )
              ELSE false END
            AND CASE
              WHEN NOT (p_query->'modular_context' ? 'interface') THEN true
              WHEN jsonb_typeof(p_query#>'{modular_context,interface}')='object'
                AND (p_query#>'{modular_context,interface}') ? 'need' THEN
                ((p_query#>'{modular_context,interface}') - 'need')='{}'::jsonb
                AND private.lf_capability_interface_need_valid_v1(p_query#>'{modular_context,interface,need}')
              WHEN jsonb_typeof(p_query#>'{modular_context,interface}')='object' THEN
                ((p_query#>'{modular_context,interface}') - ARRAY['interface_code','contract_sha256'])='{}'::jsonb
                AND jsonb_typeof(p_query#>'{modular_context,interface,interface_code}')='string'
                AND length(p_query#>>'{modular_context,interface,interface_code}') BETWEEN 1 AND 256
                AND p_query#>>'{modular_context,interface,interface_code}'=btrim(p_query#>>'{modular_context,interface,interface_code}')
                AND jsonb_typeof(p_query#>'{modular_context,interface,contract_sha256}')='string'
                AND p_query#>>'{modular_context,interface,contract_sha256}' ~ '^[0-9a-f]{64}$'
              ELSE false END
          ELSE false END
        AND (p_query->>'execution_id' IS NULL OR p_query->>'execution_id'=p_authority_execution_id)
        AND (p_query->>'mode'<>'PINNED' AND NOT (p_query->'include' ? 'CHECKPOINT')
          OR p_query->>'execution_id'=p_authority_execution_id)
      ELSE false END IS TRUE AS valid
  ), creator_keys AS MATERIALIZED (
    SELECT key
    FROM valid_input v
    CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN v.valid THEN p_query->'keys' END) AS k(key)
    UNION ALL
    SELECT comparison->'component'
    FROM valid_input v
    CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN v.valid THEN p_query->'comparisons' END) AS c(comparison)
  ), scoped AS MATERIALIZED (
    SELECT e.execution_id, e.operation_code, e.target_repo, e.manifest->'creator_continuity_binding' AS binding, e.manifest
    FROM valid_input v
    JOIN public.lf_operation_execution e ON e.execution_id=p_authority_execution_id
    WHERE v.valid
      AND e.target_repo=p_caller->>'repository'
      AND p_caller->>'run_id' ~ '^[1-9][0-9]{4,19}$'
      AND p_caller->>'workflow_sha' ~ '^[0-9a-f]{40}$'
      AND NOT EXISTS (
        SELECT FROM creator_keys k WHERE (
          (k.key->>'type'='OPERATION' AND k.key->>'code'='CREACION_PERFIL_LF')
          OR (k.key->>'type'='EVALUATOR' AND k.key->>'code' ~ '^CREACION_PERFIL_LF/[^/]+$')
        ) IS NOT TRUE
      )
      AND NOT EXISTS (
        SELECT FROM jsonb_array_elements(CASE WHEN v.valid THEN p_query->'checks' END) c WHERE (
          c#>>'{to,type}'='OPERATION_STEP' AND c#>>'{to,code}' ~ '^CREACION_PERFIL_LF/[^/]+$'
        ) IS NOT TRUE
      )
  ), bound AS MATERIALIZED (
    SELECT s.binding->>'operation_revision_sha256' AS revision, false AS generic, s.operation_code
    FROM scoped s
    WHERE s.binding->>'caller_method'=p_caller->>'method'
      AND s.binding->>'workflow_ref'=p_caller->>'workflow_ref'
      AND s.binding->>'scope'='PREWRITE_EVIDENCE_ONLY'
      AND NOT (p_query ? 'modular_context')
    UNION ALL
    SELECT (private.lf_execution_pin_current_v1(s.execution_id,'OPERATION_REVISION')).pin_sha256, true, s.operation_code
    FROM scoped s
    WHERE s.binding IS NULL
      AND s.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1'
      AND s.manifest->>'caller_workflow_ref'=p_caller->>'workflow_ref'
      AND p_caller->>'method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
  ), verified AS MATERIALIZED (
    SELECT revision, operation_code, CASE WHEN generic
      THEN private.lf_lifecycle_creator_generic_qualified_v1(p_authority_execution_id,revision,p_caller)
      ELSE public.lf_profile_continuity_qualification_read_v1(p_authority_execution_id,revision) END IS TRUE AS qualified
    FROM bound WHERE revision IS NOT NULL
  )
  SELECT CASE
    WHEN NOT v.valid THEN jsonb_build_object('outcome','BLOCKED','code','READBACK_QUERY_INVALID')
    WHEN q.revision IS NULL THEN jsonb_build_object('outcome','BLOCKED','code','READBACK_SCOPE_REQUIRED')
    WHEN NOT q.qualified THEN jsonb_build_object('outcome','COMPONENT_READBACK_PROOF',
      'revision_sha256',q.revision,'qualification_valid',false)
    ELSE jsonb_build_object('outcome','COMPONENT_READBACK_READY',
      'revision_sha256',q.revision,'qualification_valid',true,
      'projection',private.lf_component_readback_projection_v1(p_query))
      || CASE WHEN p_query ? 'modular_context' THEN jsonb_build_object(
        'modular_context',jsonb_build_object(
          'stage',CASE WHEN p_query->'modular_context' ? 'stage' THEN
            private.lf_operation_stage_contract_readback_v1(
              (p_query#>'{modular_context,stage}') || jsonb_build_object(
                'schema_version','LF_OPERATION_STAGE_QUERY_V1','mode',p_query->>'mode',
                'execution_id',p_authority_execution_id,'operation_code',q.operation_code))
          END,
          'discovery',CASE WHEN p_query->'modular_context' ? 'interface' THEN
            private.lf_capability_interface_discovery_v1(
              (p_query#>'{modular_context,interface}') || jsonb_build_object(
                'schema_version','LF_CAPABILITY_INTERFACE_QUERY_V1','mode',p_query->>'mode',
                'execution_id',p_authority_execution_id))
          END
        )) ELSE '{}'::jsonb END
  END
  FROM valid_input v LEFT JOIN verified q ON true;
$function$
;

DO $seed$
DECLARE
  component constant text := 'SANDBOX_CONSTRUCTION';
  predecessor constant text := 'fda62accf79c1a507fd8d8034b1523cb09a453ca38048a7ac6e184f6d5c81c4d';
  baseline public.lf_capability_version_registry%ROWTYPE;
  metadata constant jsonb := $metadata${"interface_code":"EVALUATION_CRITERIA_MATERIAL_V1","contract_sha256":"2bc60418f84c93e151cefd510d237abf361f6583a93ab6a1199fdac85ca5e6cb","purpose_codes":["ASSESS_REQUIREMENTS"],"material_type":"CRITERIA","compatibility":{"schema_code":"LF_EVALUATION_CRITERIA_MATERIAL_V1","schema_sha256":"2bc60418f84c93e151cefd510d237abf361f6583a93ab6a1199fdac85ca5e6cb","payload_member":"criteria"},"material_key":"evaluation_material"}$metadata$::jsonb;
  candidate jsonb; revision text; train text;
BEGIN
  SELECT execution_id INTO STRICT train FROM public.lf_operation_execution WHERE operation_code='ACTUALIZACION_DB_LF'
    AND status='IN_PROGRESS' AND target_type='MIGRATION' AND target_code ~ '^[0-9]{14}_lf_capability_interface_need_v1$'
    AND target_repo='cristhianlujan/claude-persona-lf-patch' AND manifest->>'producer'='lf-migration-merge-train';
  PERFORM pg_advisory_xact_lock(hashtextextended(component,0));
  SELECT v.* INTO STRICT baseline FROM public.lf_capability_version_registry v
    JOIN public.lf_capability_current c USING (capability_code,version,manifest_sha256)
    WHERE v.capability_code=component AND v.version='2.1.0' AND v.manifest_sha256=predecessor AND v.release_state='RELEASED';
  IF private.lf_component_digest_v1(baseline.manifest) IS DISTINCT FROM predecessor
    OR public.lf_qualification_current_v1('CAPABILITY',component,predecessor) IS NOT TRUE
    OR baseline.manifest#>>'{delivery,pre_reservation,state}' IS DISTINCT FROM 'INSTALLATION_HOLD'
    OR EXISTS (SELECT FROM public.lf_capability_version_registry WHERE capability_code=component AND version='2.2.0')
  THEN RAISE EXCEPTION 'INTERFACE_NEED_SEED_BASELINE_DRIFT'; END IF;
  candidate:=baseline.manifest||jsonb_build_object('version','2.2.0','compatibility',
    (baseline.manifest->'compatibility')||jsonb_build_object('supersedes','2.1.0','interface_discovery',jsonb_build_array(metadata)));
  revision:=private.lf_component_digest_v1(candidate);
  INSERT INTO public.lf_capability_version_registry(capability_code,version,version_major,version_minor,version_patch,
    release_state,supersedes_version,manifest,manifest_sha256,source_ref,docs_ref,validator_ref,created_by_execution_id)
  VALUES(component,'2.2.0',2,2,0,'RELEASED','2.1.0',candidate,revision,baseline.source_ref,baseline.docs_ref,
    'supabase/tests/lf_capability_interface_need_pg17.mjs',train);
END $seed$;
COMMIT;
