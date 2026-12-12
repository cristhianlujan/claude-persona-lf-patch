-- Candidate only: existing authority and grants unchanged; no installation or promotion.
CREATE OR REPLACE FUNCTION public.lf_profile_continuity_qualification_read_v1(p_execution_id text, p_revision_sha256 text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE e public.lf_operation_execution%rowtype; a public.lf_operation_execution%rowtype; b jsonb; pinned_context jsonb;
BEGIN
 IF coalesce(p_revision_sha256,'') !~ '^[0-9a-f]{64}$' THEN RETURN false; END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.status IS DISTINCT FROM 'IN_PROGRESS'
 OR e.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF'
 OR e.target_repo IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch'
 OR coalesce(e.target_path,'') !~ '^profiles/[a-z0-9][a-z0-9_-]*$'
 OR e.manifest->'production_authorized' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'runtime_enabled' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'github_write_executed' IS DISTINCT FROM 'false'::jsonb THEN RETURN false; END IF;
 pinned_context:=public.lf_creator_pinned_context_v1(p_execution_id);
 IF pinned_context->>'revision_sha256' IS DISTINCT FROM p_revision_sha256
 OR pinned_context#>>'{revision_payload,registry,applies_to_asset_type}' IS NULL
 OR e.target_type IS DISTINCT FROM pinned_context#>>'{revision_payload,registry,applies_to_asset_type}'
 THEN RETURN false; END IF;
 b:=e.manifest->'creator_continuity_binding';
 IF b->>'schema_version' IS DISTINCT FROM 'LF_CREATOR_CONTINUITY_BINDING_V1'
 OR b->>'execution_id' IS DISTINCT FROM e.execution_id OR b->>'operation_code' IS DISTINCT FROM e.operation_code
 OR b->>'target_code' IS DISTINCT FROM e.target_code OR b->>'target_path' IS DISTINCT FROM e.target_path
 OR b->>'repository' IS DISTINCT FROM e.target_repo
 OR b->>'historical_parent_execution_id' IS DISTINCT FROM e.created_by_execution_id
 OR b->>'scope' IS DISTINCT FROM 'PREWRITE_EVIDENCE_ONLY'
 OR b->>'caller_method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
 OR b->>'workflow_ref' IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main'
 OR b->'github_write_allowed' IS DISTINCT FROM 'false'::jsonb
 OR b->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
 OR b->'production_authorized' IS DISTINCT FROM 'false'::jsonb
 OR coalesce(b->>'candidate_tree','') !~ '^[0-9a-f]{40}$'
 OR b->>'candidate_tree' IS DISTINCT FROM e.manifest#>>'{documentary_preflight,candidate_source_tree_sha}'
 OR b->>'operation_revision_sha256' IS DISTINCT FROM p_revision_sha256 THEN RETURN false; END IF;
 IF b->>'source_kind'='GOVERNED_SUCCESSOR_SKILL' THEN
  RETURN public.lf_open_successor_binding_valid_v1(p_execution_id,p_revision_sha256)
   AND public.lf_creator_pinned_revision_read_v1(p_execution_id)=p_revision_sha256
   AND public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',p_revision_sha256) IS TRUE;
 END IF;
 -- Historical migration-based grants remain confined to their original entity.
 IF e.target_type IS DISTINCT FROM 'PERFIL' THEN RETURN false; END IF;
 SELECT * INTO a FROM public.lf_operation_execution WHERE execution_id=b->>'bound_by_execution_id';
 IF NOT FOUND OR a.status IS DISTINCT FROM 'COMPLETED'
 OR a.operation_code IS DISTINCT FROM 'ACTUALIZACION_DB_LF' OR a.target_type IS DISTINCT FROM 'MIGRATION'
 OR a.target_repo IS DISTINCT FROM e.target_repo
 OR NOT (
   coalesce(a.target_code,'') ~ '^[0-9]{14}_lf_profile_creation_continuity_binding_v1$'
   OR (
    (a.target_code IS NOT DISTINCT FROM '20261207185300_lf_profile_creation_continuity_binding_003_v1'
     OR (coalesce(a.target_code,'') ~ '^[0-9]{14}_lf_profile_creation_phase4_judges_v1$'
       AND a.manifest->>'pr' IS NOT DISTINCT FROM '5396'
       AND e.execution_id='EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-004'
       AND b->>'predecessor_execution_id' IS NOT DISTINCT FROM 'EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261207-003'
       AND e.manifest->'historical_step_approvals_transfer' IS NOT DISTINCT FROM 'false'::jsonb))
    AND a.execution_id IS NOT DISTINCT FROM e.created_by_execution_id
    AND jsonb_typeof(b->'predecessor_execution_id') IS NOT DISTINCT FROM 'string'
    AND b->>'predecessor_execution_id' IS NOT DISTINCT FROM e.manifest->>'supersedes_execution'
    AND b->'historical_step_approvals_transfer' IS NOT DISTINCT FROM 'false'::jsonb
    AND coalesce(b->>'predecessor_ledger_sha256','') ~ '^[0-9a-f]{64}$'
    AND b->>'predecessor_ledger_sha256' IS NOT DISTINCT FROM e.manifest->>'predecessor_ledger_sha256'
   )
 )
 OR a.target_path IS DISTINCT FROM 'supabase/migrations/'||a.target_code||'.sql'
 OR a.manifest->>'producer' IS DISTINCT FROM 'lf-migration-merge-train'
 OR a.execution_id IS DISTINCT FROM concat('EXEC-DB-TRAIN-PR',a.manifest->>'pr','-',left(a.target_code,14),'-R',a.manifest->>'train_run_id')
 OR a.manifest#>>'{router_authority_receipt,execution_id}' IS DISTINCT FROM a.execution_id
 OR a.manifest#>>'{router_authority_receipt,target_code}' IS DISTINCT FROM a.target_code
 OR coalesce(a.manifest#>>'{router_authority_receipt,fingerprint_sha256}','') !~ '^[0-9a-f]{64}$'
 THEN RETURN false; END IF;
 IF public.lf_creator_pinned_revision_read_v1(p_execution_id) IS DISTINCT FROM p_revision_sha256
 THEN RETURN false; END IF;
 RETURN public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',p_revision_sha256) IS TRUE;
END
$function$;
