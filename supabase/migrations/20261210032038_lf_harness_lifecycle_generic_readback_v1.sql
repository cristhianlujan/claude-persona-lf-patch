-- LF Adaptive Harness, Macrolote 1b: component readback for a creation admitted by the generic lifecycle.
-- lf_component_readback_v1 only accepted executions carrying a successor continuity binding, so a creation from scratch
-- (admitted by lf_execution_admit_v1, no binding) got READBACK_SCOPE_REQUIRED. This adds a second, mutually exclusive
-- scope: no binding + the generic opener + the caller's workflow + the execution's own OPERATION_REVISION pin, qualified
-- by the same operation qualification and by the generic continuity decision (SAME_EXECUTION). The binding route is
-- unchanged. No execution ids, PR numbers, candidates or Git trees are referenced.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_lifecycle_generic_readback_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_GENERIC_READBACK_TRAIN_AUTHORITY_REQUIRED'; END IF;
END $authority$;

DO $preflight$
DECLARE src text;
BEGIN
 IF to_regprocedure('public.lf_execution_continuation_decide_v1(text)') IS NULL
  OR to_regprocedure('private.lf_execution_pin_current_v1(text,text,text)') IS NULL
  OR to_regprocedure('public.lf_qualification_current_v1(text,text,text)') IS NULL
  OR to_regprocedure('public.lf_profile_continuity_qualification_read_v1(text,text)') IS NULL
  OR to_regprocedure('private.lf_component_readback_projection_v1(jsonb)') IS NULL
  OR to_regprocedure('public.lf_component_readback_v1(text,jsonb,jsonb)') IS NULL THEN
  RAISE EXCEPTION 'HARNESS_GENERIC_READBACK_PREFLIGHT_DEPENDENCY_MISSING'; END IF;
 SELECT prosrc INTO src FROM pg_proc WHERE oid='public.lf_component_readback_v1(text,jsonb,jsonb)'::regprocedure;
 IF position('creator_continuity_binding' IN src)=0 OR position('lf_profile_continuity_qualification_read_v1' IN src)=0
  OR position('lf_execution_pin_current_v1' IN src)>0 THEN
  RAISE EXCEPTION 'HARNESS_GENERIC_READBACK_PREIMAGE_UNEXPECTED'; END IF;
END $preflight$;

-- Generic creation qualification: same effect-free envelope as the binding route, authority = the execution's own pins.
CREATE FUNCTION private.lf_lifecycle_creator_generic_qualified_v1(p_execution_id text,p_revision_sha256 text,p_caller jsonb)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,private AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; d jsonb;
BEGIN
 IF coalesce(p_revision_sha256,'') !~ '^[0-9a-f]{64}$' THEN RETURN false; END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.status IS DISTINCT FROM 'IN_PROGRESS'
  OR e.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF' OR e.target_type IS DISTINCT FROM 'PERFIL'
  OR e.target_repo IS DISTINCT FROM p_caller->>'repository'
  OR coalesce(e.target_path,'') !~ '^profiles/[a-z0-9][a-z0-9_-]*$'
  OR e.manifest ? 'creator_continuity_binding'
  OR e.manifest->>'governed_caller_method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1'
  OR e.manifest->>'caller_repository' IS DISTINCT FROM e.target_repo
  OR e.manifest->>'caller_workflow_ref' IS DISTINCT FROM p_caller->>'workflow_ref'
  OR p_caller->>'method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
  OR e.manifest->'production_authorized' IS DISTINCT FROM 'false'::jsonb
  OR e.manifest->'runtime_enabled' IS DISTINCT FROM 'false'::jsonb
  OR e.manifest->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
  OR e.manifest->'github_write_executed' IS DISTINCT FROM 'false'::jsonb THEN RETURN false; END IF;
 IF (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256 IS DISTINCT FROM p_revision_sha256
 THEN RETURN false; END IF;
 d := public.lf_execution_continuation_decide_v1(p_execution_id);
 IF d->>'decision' IS DISTINCT FROM 'SAME_EXECUTION' THEN RETURN false; END IF;
 RETURN public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',p_revision_sha256) IS TRUE;
END $fn$;
REVOKE ALL ON FUNCTION private.lf_lifecycle_creator_generic_qualified_v1(text,text,jsonb) FROM PUBLIC,anon,authenticated;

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
    SELECT e.execution_id, e.target_repo, e.manifest->'creator_continuity_binding' AS binding, e.manifest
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
    SELECT s.binding->>'operation_revision_sha256' AS revision, false AS generic
    FROM scoped s
    WHERE s.binding->>'caller_method'=p_caller->>'method'
      AND s.binding->>'workflow_ref'=p_caller->>'workflow_ref'
      AND s.binding->>'scope'='PREWRITE_EVIDENCE_ONLY'
    UNION ALL
    SELECT (private.lf_execution_pin_current_v1(s.execution_id,'OPERATION_REVISION')).pin_sha256, true
    FROM scoped s
    WHERE s.binding IS NULL
      AND s.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1'
      AND s.manifest->>'caller_workflow_ref'=p_caller->>'workflow_ref'
      AND p_caller->>'method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
  ), verified AS MATERIALIZED (
    SELECT revision, CASE WHEN generic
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
  END
  FROM valid_input v LEFT JOIN verified q ON true;
$function$;
REVOKE ALL ON FUNCTION public.lf_component_readback_v1(text,jsonb,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_component_readback_v1(text,jsonb,jsonb) TO service_role;
COMMIT;
