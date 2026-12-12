-- Candidate only: existing authority and grants unchanged; no installation or promotion.
CREATE OR REPLACE FUNCTION private.lf_lifecycle_creator_generic_qualified_v1(p_execution_id text, p_revision_sha256 text, p_caller jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; d jsonb; pinned_context jsonb;
BEGIN
 IF coalesce(p_revision_sha256,'') !~ '^[0-9a-f]{64}$' THEN RETURN false; END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.status IS DISTINCT FROM 'IN_PROGRESS'
  OR e.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF'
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
 -- Resolve execution identity from the existing authenticated Creator pin, not a renamed literal.
 pinned_context:=public.lf_creator_pinned_context_v1(p_execution_id);
 IF pinned_context->>'revision_sha256' IS DISTINCT FROM p_revision_sha256
 OR pinned_context#>>'{revision_payload,registry,applies_to_asset_type}' IS NULL
 OR e.target_type IS DISTINCT FROM pinned_context#>>'{revision_payload,registry,applies_to_asset_type}'
 THEN RETURN false; END IF;
 IF (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256 IS DISTINCT FROM p_revision_sha256
 THEN RETURN false; END IF;
 d := public.lf_execution_continuation_decide_v1(p_execution_id);
 IF d->>'decision' IS DISTINCT FROM 'SAME_EXECUTION' THEN RETURN false; END IF;
 RETURN public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',p_revision_sha256) IS TRUE;
END $function$;
