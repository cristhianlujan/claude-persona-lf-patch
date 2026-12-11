-- Separate prospective evaluation subject from CURRENT/PINNED authority.
BEGIN;
DO $guard$
BEGIN
 IF NOT EXISTS (SELECT FROM public.lf_operation_execution e
   WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
     AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
     AND e.target_code ~ '^[0-9]{14}_lf_operation_candidate_readback_v1$'
     AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
     AND e.manifest->>'producer'='lf-migration-merge-train'
     AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
     AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID')
 THEN RAISE EXCEPTION 'OPERATION_CANDIDATE_READBACK_TRAIN_REQUIRED'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.lf_operation_revision_material_ref_v1(text,text,text,text)'::regprocedure)
    IS DISTINCT FROM 'd5f6312c7683a48506eafb8b278c90ce'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_component_readback_v1(text,jsonb,jsonb)'::regprocedure)
    IS DISTINCT FROM '5d18d7af643a717a8413fd3448146c85'
 THEN RAISE EXCEPTION 'OPERATION_CANDIDATE_READBACK_PREIMAGE_DRIFT'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION private.lf_operation_revision_material_ref_v1(p_operation_code text,p_revision text,p_mode text,p_pin_source text)
RETURNS jsonb LANGUAGE sql STABLE SET search_path TO 'pg_catalog','public','private'
AS $function$
  WITH candidate AS MATERIALIZED (
    SELECT r.revision_sha256 AS record_sha256,r.implementation AS descriptor
    FROM private.lf_component_revisions_v1 r
    WHERE p_mode='CANDIDATE' AND p_pin_source IS NULL
      AND r.component_type='OPERATION' AND r.component_code=p_operation_code
      AND r.contract_sha256=p_revision
      AND private.lf_component_digest_v1(r.contract)=p_revision
      AND r.implementation->>'schema_version'='LF_OPERATION_CANDIDATE_REVISION_MATERIAL_V1'
  ), source AS MATERIALIZED (
    SELECT CASE
      WHEN p_revision IS NULL OR p_revision !~ '^[a-f0-9]{64}$' THEN NULL
      WHEN p_mode='CANDIDATE' THEN CASE WHEN (SELECT count(*) FROM candidate)=1 THEN 'CANDIDATE_EXACT' END
      WHEN p_mode IS NULL OR p_mode NOT IN ('CURRENT','PINNED') THEN NULL
      WHEN p_mode='PINNED' AND p_pin_source IS DISTINCT FROM 'OPERATION_REVISION_AT_ADMISSION' THEN NULL
      WHEN p_mode='CURRENT' AND NOT EXISTS (SELECT FROM public.lf_operation_registry r
        WHERE r.operation_code=p_operation_code AND public.lf_operation_revision_sha256_v1(r.operation_code)=p_revision) THEN NULL
      WHEN EXISTS (SELECT FROM private.lf_component_revisions_v1 r
                   WHERE r.component_type='OPERATION' AND r.component_code=p_operation_code
                     AND r.contract_sha256=p_revision
                     AND r.implementation='{"schema_version":"LF_OPERATION_REVISION_MATERIAL_V1"}'::jsonb) THEN 'ARCHIVED_EXACT'
      WHEN EXISTS (SELECT FROM public.lf_operation_registry r WHERE r.operation_code=p_operation_code
        AND public.lf_operation_revision_sha256_v1(p_operation_code)=p_revision) THEN 'LIVE_EXACT'
      END AS source_kind
  )
  SELECT jsonb_build_object(
    'schema_version','LF_OPERATION_REVISION_MATERIAL_REF_V1',
    'state',CASE WHEN source_kind IS NOT NULL THEN 'PRESENT' ELSE 'UNDETERMINED' END,
    'code',CASE WHEN p_revision IS NULL OR p_revision !~ '^[a-f0-9]{64}$' THEN 'OPERATION_REVISION_UNATTESTED'
                WHEN p_mode='PINNED' AND p_pin_source IS DISTINCT FROM 'OPERATION_REVISION_AT_ADMISSION'
                  THEN 'OPERATION_REVISION_MATERIAL_SOURCE_UNATTESTED'
                WHEN p_mode='CANDIDATE' AND source_kind IS NULL THEN 'OPERATION_CANDIDATE_MATERIAL_UNATTESTED'
                WHEN source_kind IS NULL THEN 'OPERATION_REVISION_MATERIAL_UNATTESTED'
                ELSE 'OPERATION_REVISION_MATERIAL_RESOLVED' END,
    'operation_code',p_operation_code,'revision_sha256',p_revision,'source_kind',source_kind,
    'material_ref',CASE source_kind
      WHEN 'CANDIDATE_EXACT' THEN 'supabase://private/lf_component_revisions_v1/OPERATION/'||p_operation_code||'/'||(SELECT record_sha256 FROM candidate)
      WHEN 'ARCHIVED_EXACT' THEN 'supabase://private/lf_component_revisions_v1/OPERATION/'||p_operation_code||'/'||p_revision
      WHEN 'LIVE_EXACT' THEN 'supabase://public/lf_operation_registry/'||p_operation_code END
  ) || CASE WHEN p_mode='CANDIDATE' THEN jsonb_build_object(
    'component_revision_sha256',CASE WHEN source_kind='CANDIDATE_EXACT' THEN (SELECT record_sha256 FROM candidate) END,
    'candidate_descriptor',CASE WHEN source_kind='CANDIDATE_EXACT' THEN (SELECT descriptor FROM candidate) END,
    'evaluation_only',true,'execution_authority',false,'qualification_authority',false,'effect_authority',false
  ) ELSE '{}'::jsonb END
  FROM source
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
                ((p_query#>'{modular_context,stage}') - ARRAY['step_id','operation_contract_code','event_code','include_revision_material','candidate_revision_sha256'])='{}'::jsonb
                AND (NOT ((p_query#>'{modular_context,stage}') ? 'include_revision_material')
                  OR jsonb_typeof(p_query#>'{modular_context,stage,include_revision_material}')='boolean')
                AND (NOT ((p_query#>'{modular_context,stage}') ? 'candidate_revision_sha256')
                  OR (p_query->>'mode'='CURRENT'
                    AND jsonb_typeof(p_query#>'{modular_context,stage,candidate_revision_sha256}')='string'
                    AND p_query#>>'{modular_context,stage,candidate_revision_sha256}' ~ '^[0-9a-f]{64}$') IS TRUE)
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
            || CASE WHEN (p_query#>'{modular_context,stage}') ? 'candidate_revision_sha256' THEN jsonb_build_object(
              'candidate_revision_material',private.lf_operation_revision_material_ref_v1(q.operation_code,
                 p_query#>>'{modular_context,stage,candidate_revision_sha256}','CANDIDATE',NULL)) ELSE '{}'::jsonb END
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
DO $verify$
DECLARE op constant text:='CREACION_PERFIL_LF';
 base constant text:='0f0261180b84a1e3fcafcdcac7e3f6ed6219cc9480c88a8394299571f4a773f3';
 rev constant text:='b1755b86b46ced081e798fcd57564b8290853bc3a332db991d6f4302a07c3fb4';
 ref jsonb;
BEGIN
 ref:=private.lf_operation_revision_material_ref_v1(op,rev,'CANDIDATE',NULL);
 IF ref->>'source_kind' IS DISTINCT FROM 'CANDIDATE_EXACT'
 OR ref->>'component_revision_sha256' IS DISTINCT FROM '992174964a40066f077761cb07edab0ae4f58c51beb1c9fc1da31c54d87bf0dc'
 OR ref->'execution_authority' IS DISTINCT FROM 'false'::jsonb
 OR ref->'qualification_authority' IS DISTINCT FROM 'false'::jsonb
 OR ref->'effect_authority' IS DISTINCT FROM 'false'::jsonb
 OR private.lf_operation_revision_material_ref_v1(op,rev,'CURRENT',NULL)->>'state' IS DISTINCT FROM 'UNDETERMINED'
 OR private.lf_operation_revision_material_ref_v1(op,rev,'PINNED','OPERATION_REVISION_AT_ADMISSION')->>'state' IS DISTINCT FROM 'UNDETERMINED'
 OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM base
 OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT FALSE
 THEN RAISE EXCEPTION 'OPERATION_CANDIDATE_READBACK_VERIFICATION_FAILED'; END IF;
END $verify$;
COMMIT;
