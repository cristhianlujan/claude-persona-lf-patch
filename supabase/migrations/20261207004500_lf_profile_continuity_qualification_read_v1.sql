-- LF #5082: owner-approved narrowly scoped qualification read; no table grants.
DO $guard$
DECLARE actor text; n integer;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,actor FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_profile_continuity_qualification_read_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(actor)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN RAISE EXCEPTION 'PROFILE_QUALIFICATION_READ_TRAIN_REQUIRED'; END IF;
 IF md5(pg_get_functiondef('public.lf_qualification_current_v1(text,text,text)'::regprocedure)) IS DISTINCT FROM 'f37955624830424a6cdc5328c8d032ce'
 OR md5(pg_get_functiondef('public.lf_lifecycle_action_target_state_v1(text,text)'::regprocedure)) IS DISTINCT FROM '45ef60c800813f288e5ea743d0ccf53e'
 OR md5(pg_get_functiondef('public.lf_operation_revision_sha256_v1(text)'::regprocedure)) IS DISTINCT FROM '266e0950fa99ed6518da2d3b1cf5e349'
 OR to_regprocedure('public.lf_profile_continuity_qualification_read_v1(text,text)') IS NOT NULL
 THEN RAISE EXCEPTION 'PROFILE_QUALIFICATION_READ_PREIMAGE_DRIFT'; END IF;
END $guard$;
CREATE FUNCTION public.lf_profile_continuity_qualification_read_v1(p_execution_id text,p_revision_sha256 text)
 RETURNS boolean
 LANGUAGE plpgsql STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE e public.lf_operation_execution%rowtype; a public.lf_operation_execution%rowtype; b jsonb;
BEGIN
 IF coalesce(p_revision_sha256,'') !~ '^[0-9a-f]{64}$' THEN RETURN false; END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.status IS DISTINCT FROM 'IN_PROGRESS' OR e.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF'
 OR e.target_type IS DISTINCT FROM 'PERFIL' OR e.target_repo IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch'
 OR coalesce(e.target_path,'') !~ '^profiles/[a-z0-9][a-z0-9_-]*$'
 OR e.manifest->'production_authorized' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'runtime_enabled' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'github_write_executed' IS DISTINCT FROM 'false'::jsonb THEN RETURN false; END IF;
 b:=e.manifest->'creator_continuity_binding';
 IF b->>'schema_version' IS DISTINCT FROM 'LF_CREATOR_CONTINUITY_BINDING_V1'
 OR b->>'execution_id' IS DISTINCT FROM e.execution_id OR b->>'operation_code' IS DISTINCT FROM e.operation_code
 OR b->>'target_code' IS DISTINCT FROM e.target_code OR b->>'target_path' IS DISTINCT FROM e.target_path
 OR b->>'repository' IS DISTINCT FROM e.target_repo OR b->>'historical_parent_execution_id' IS DISTINCT FROM e.created_by_execution_id
 OR b->>'scope' IS DISTINCT FROM 'PREWRITE_EVIDENCE_ONLY'
 OR b->>'caller_method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
 OR b->>'workflow_ref' IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main'
 OR b->'github_write_allowed' IS DISTINCT FROM 'false'::jsonb OR b->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
 OR b->'production_authorized' IS DISTINCT FROM 'false'::jsonb
 OR coalesce(b->>'candidate_tree','') !~ '^[0-9a-f]{40}$'
 OR b->>'candidate_tree' IS DISTINCT FROM e.manifest#>>'{documentary_preflight,candidate_source_tree_sha}'
 OR b->>'operation_revision_sha256' IS DISTINCT FROM p_revision_sha256 THEN RETURN false; END IF;
 SELECT * INTO a FROM public.lf_operation_execution WHERE execution_id=b->>'bound_by_execution_id';
 IF NOT FOUND OR a.status IS DISTINCT FROM 'COMPLETED' OR a.operation_code IS DISTINCT FROM 'ACTUALIZACION_DB_LF'
 OR a.target_type IS DISTINCT FROM 'MIGRATION' OR a.target_repo IS DISTINCT FROM e.target_repo
 OR coalesce(a.target_code,'') !~ '^[0-9]{14}_lf_profile_creation_continuity_binding_v1$'
 OR a.target_path IS DISTINCT FROM 'supabase/migrations/'||a.target_code||'.sql'
 OR a.manifest->>'producer' IS DISTINCT FROM 'lf-migration-merge-train'
 OR a.execution_id IS DISTINCT FROM concat('EXEC-DB-TRAIN-PR',a.manifest->>'pr','-',left(a.target_code,14),'-R',a.manifest->>'train_run_id')
 OR a.manifest#>>'{router_authority_receipt,execution_id}' IS DISTINCT FROM a.execution_id
 OR a.manifest#>>'{router_authority_receipt,target_code}' IS DISTINCT FROM a.target_code
 OR coalesce(a.manifest#>>'{router_authority_receipt,fingerprint_sha256}','') !~ '^[0-9a-f]{64}$' THEN RETURN false; END IF;
 IF public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') IS DISTINCT FROM p_revision_sha256 THEN RETURN false; END IF;
 RETURN public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',p_revision_sha256) IS TRUE;
END $function$;
REVOKE ALL ON FUNCTION public.lf_profile_continuity_qualification_read_v1(text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_profile_continuity_qualification_read_v1(text,text) TO service_role;
