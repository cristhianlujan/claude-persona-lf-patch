-- Candidate only; retain all existing caller authority and discovery guards.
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
          'discovery',CASE
            -- A combined CURRENT stage+semantic need is an execution-time
            -- dependency request. Defer it until its required cursor is due.
            -- Unscoped information reads and pinned historical reads retain
            -- their existing semantics. This does not grant any effect.
            WHEN p_query->>'mode'='CURRENT'
              AND p_query#>'{modular_context,interface}' ? 'need'
              AND p_query->'modular_context' ? 'stage'
              AND p_query#>>'{modular_context,stage,step_id}' IS DISTINCT FROM
                private.lf_execution_cursor_v1(p_authority_execution_id)->>'next_step'
            THEN jsonb_build_object('schema_version','LF_CAPABILITY_INTERFACE_SOURCE_V1',
              'state','UNDETERMINED','code','STAGE_NEED_NOT_DUE',
              'context',jsonb_build_object('mode','CURRENT','execution_id',p_authority_execution_id,
                'consumer_scope','OPERATION/'||q.operation_code,
                'need',p_query#>'{modular_context,interface,need}',
                'requested_step',p_query#>>'{modular_context,stage,step_id}',
                'required_next_step',private.lf_execution_cursor_v1(p_authority_execution_id)->>'next_step'),
              'records','[]'::jsonb,'historical_references','[]'::jsonb,
              'requirements','[]'::jsonb,'effect_authority',false)
            WHEN p_query->'modular_context' ? 'interface' THEN
            private.lf_capability_interface_discovery_v1(
              (p_query#>'{modular_context,interface}') || jsonb_build_object(
                'schema_version','LF_CAPABILITY_INTERFACE_QUERY_V1','mode',p_query->>'mode',
                'execution_id',p_authority_execution_id))
          END
        )) ELSE '{}'::jsonb END
  END
  FROM valid_input v LEFT JOIN verified q ON true;
$function$;
