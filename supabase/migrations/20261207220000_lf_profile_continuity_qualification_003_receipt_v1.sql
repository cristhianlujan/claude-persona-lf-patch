-- LF #5082: align SQL qualification receipt recognition with the exact deployed Edge fix #5356.
-- One function only; existing qualification, historical receipt branch, ACL and scope preserved.
-- Train owns the migration version and ACTUALIZACION_DB_LF reservation; no profile data writes.
DO $precheck$
DECLARE
  f regprocedure := 'public.lf_profile_continuity_qualification_read_v1(text,text)'::regprocedure;
  rev text := public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF');
BEGIN
  IF md5(pg_get_functiondef(f)) IS DISTINCT FROM '8c7fa8f0b3def88c29f150249ed3becf'
     OR NOT EXISTS (SELECT 1 FROM pg_proc WHERE oid=f AND prosecdef AND provolatile='s'
        AND pg_get_userbyid(proowner)='postgres'
        AND proacl::text='{postgres=X/postgres,service_role=X/postgres}')
  THEN RAISE EXCEPTION 'LF_5082_CONTINUITY_SQL_PREIMAGE_DRIFT'; END IF;
  IF rev IS DISTINCT FROM 'a7d0c2060933df7e5f13467ae846923e04d87842ce2f85a2a55620a06f6e0300'
     OR public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',rev) IS NOT TRUE
     OR public.lf_profile_continuity_qualification_read_v1('EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261207-003',rev) IS NOT FALSE
  THEN RAISE EXCEPTION 'LF_5082_CONTINUITY_SQL_REPRODUCTION_DRIFT'; END IF;
END
$precheck$;

CREATE OR REPLACE FUNCTION public.lf_profile_continuity_qualification_read_v1(p_execution_id text, p_revision_sha256 text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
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
 OR NOT (
   coalesce(a.target_code,'') ~ '^[0-9]{14}_lf_profile_creation_continuity_binding_v1
 OR a.target_path IS DISTINCT FROM 'supabase/migrations/'||a.target_code||'.sql'
 OR a.manifest->>'producer' IS DISTINCT FROM 'lf-migration-merge-train'
 OR a.execution_id IS DISTINCT FROM concat('EXEC-DB-TRAIN-PR',a.manifest->>'pr','-',left(a.target_code,14),'-R',a.manifest->>'train_run_id')
 OR a.manifest#>>'{router_authority_receipt,execution_id}' IS DISTINCT FROM a.execution_id
 OR a.manifest#>>'{router_authority_receipt,target_code}' IS DISTINCT FROM a.target_code
 OR coalesce(a.manifest#>>'{router_authority_receipt,fingerprint_sha256}','') !~ '^[0-9a-f]{64}$' THEN RETURN false; END IF;
 IF public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') IS DISTINCT FROM p_revision_sha256 THEN RETURN false; END IF;
 RETURN public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',p_revision_sha256) IS TRUE;
END $function$

   OR (
     a.target_code IS NOT DISTINCT FROM '20261207185300_lf_profile_creation_continuity_binding_003_v1'
     AND a.execution_id IS NOT DISTINCT FROM e.created_by_execution_id
     AND jsonb_typeof(b->'predecessor_execution_id') IS NOT DISTINCT FROM 'string'
     AND b->>'predecessor_execution_id' IS NOT DISTINCT FROM e.manifest->>'supersedes_execution'
     AND b->'historical_step_approvals_transfer' IS NOT DISTINCT FROM 'false'::jsonb
     AND coalesce(b->>'predecessor_ledger_sha256','') ~ '^[0-9a-f]{64}
 OR a.target_path IS DISTINCT FROM 'supabase/migrations/'||a.target_code||'.sql'
 OR a.manifest->>'producer' IS DISTINCT FROM 'lf-migration-merge-train'
 OR a.execution_id IS DISTINCT FROM concat('EXEC-DB-TRAIN-PR',a.manifest->>'pr','-',left(a.target_code,14),'-R',a.manifest->>'train_run_id')
 OR a.manifest#>>'{router_authority_receipt,execution_id}' IS DISTINCT FROM a.execution_id
 OR a.manifest#>>'{router_authority_receipt,target_code}' IS DISTINCT FROM a.target_code
 OR coalesce(a.manifest#>>'{router_authority_receipt,fingerprint_sha256}','') !~ '^[0-9a-f]{64}$' THEN RETURN false; END IF;
 IF public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') IS DISTINCT FROM p_revision_sha256 THEN RETURN false; END IF;
 RETURN public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',p_revision_sha256) IS TRUE;
END $function$

     AND b->>'predecessor_ledger_sha256' IS NOT DISTINCT FROM e.manifest->>'predecessor_ledger_sha256'
   )
 )
 OR a.target_path IS DISTINCT FROM 'supabase/migrations/'||a.target_code||'.sql'
 OR a.manifest->>'producer' IS DISTINCT FROM 'lf-migration-merge-train'
 OR a.execution_id IS DISTINCT FROM concat('EXEC-DB-TRAIN-PR',a.manifest->>'pr','-',left(a.target_code,14),'-R',a.manifest->>'train_run_id')
 OR a.manifest#>>'{router_authority_receipt,execution_id}' IS DISTINCT FROM a.execution_id
 OR a.manifest#>>'{router_authority_receipt,target_code}' IS DISTINCT FROM a.target_code
 OR coalesce(a.manifest#>>'{router_authority_receipt,fingerprint_sha256}','') !~ '^[0-9a-f]{64}$' THEN RETURN false; END IF;
 IF public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') IS DISTINCT FROM p_revision_sha256 THEN RETURN false; END IF;
 RETURN public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',p_revision_sha256) IS TRUE;
END $function$;

DO $verify$
DECLARE
  f regprocedure := 'public.lf_profile_continuity_qualification_read_v1(text,text)'::regprocedure;
  rev text := public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF');
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_proc WHERE oid=f AND prosecdef AND provolatile='s'
        AND pg_get_userbyid(proowner)='postgres'
        AND proacl::text='{postgres=X/postgres,service_role=X/postgres}')
  THEN RAISE EXCEPTION 'LF_5082_CONTINUITY_SQL_ACL_DRIFT'; END IF;
  IF rev IS DISTINCT FROM 'a7d0c2060933df7e5f13467ae846923e04d87842ce2f85a2a55620a06f6e0300'
     OR public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',rev) IS NOT TRUE
     OR public.lf_profile_continuity_qualification_read_v1('EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261207-003',rev) IS NOT TRUE
  THEN RAISE EXCEPTION 'LF_5082_CONTINUITY_SQL_POSITIVE_FAILED'; END IF;
  IF public.lf_profile_continuity_qualification_read_v1('EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261207-003',repeat('0',64)) IS NOT FALSE
     OR public.lf_profile_continuity_qualification_read_v1('EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261207-003',NULL) IS NOT FALSE
     OR public.lf_profile_continuity_qualification_read_v1('EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261207-002',rev) IS NOT FALSE
     OR public.lf_profile_continuity_qualification_read_v1('EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001',rev) IS NOT FALSE
     OR public.lf_profile_continuity_qualification_read_v1('EXEC-LF-5082-INVALID',rev) IS NOT FALSE
  THEN RAISE EXCEPTION 'LF_5082_CONTINUITY_SQL_NEGATIVE_FAILED'; END IF;
  IF (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261207-003')<>1
     OR NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261207-003' AND step_id='init_execution' AND status='STEP_CLEAN_PASS')
  THEN RAISE EXCEPTION 'LF_5082_CONTINUITY_SQL_LEDGER_DRIFT'; END IF;
END
$verify$;
