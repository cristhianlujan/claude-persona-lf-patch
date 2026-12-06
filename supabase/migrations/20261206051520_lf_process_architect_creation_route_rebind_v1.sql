-- Documentary rebind only; never confers write/effect authority.
-- Rebased on d5191bc907d1d7f87df25a9d8b5dd3964906fb66; Issue #5082.
BEGIN;
DO $train$
BEGIN
 IF (SELECT count(*) FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_process_architect_creation_route_rebind_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID') <> 1
 THEN RAISE EXCEPTION 'PROCESS_ARCHITECT_REBIND_TRAIN_REQUIRED'; END IF;
 IF EXISTS (SELECT 1 FROM public.lf_activos WHERE codigo_activo IN ('PERFIL-PROCESS-ARCHITECT','PERFIL-PROCESS-ARCHITECT-LF'))
 THEN RAISE EXCEPTION 'PROCESS_ARCHITECT_TARGET_ALREADY_EXISTS'; END IF;
END
$train$;
DO $patch$
DECLARE
 o regprocedure := 'public.lf_router_governed_caller_route_v1(jsonb,text,text)'::regprocedure;
 d text := pg_get_functiondef(o);
 a text[] := ARRAY[
 $a$OR v_target IS DISTINCT FROM 'PERFIL-PROCESS-ARCHITECT'$a$,
 $a$OR p_caller->>'profile_source_tree_sha' IS DISTINCT FROM '4dc4f9014895a5a29c61a9d1f44ceb65bc156767'$a$,
 $a$'profile_source_tree_sha',p_caller->>'profile_source_tree_sha',$a$];
 b text[] := ARRAY[
 $b$OR v_target IS DISTINCT FROM 'PERFIL-PROCESS-ARCHITECT-LF'$b$,
 $b$OR p_caller->>'candidate_source_tree_sha' IS DISTINCT FROM '79982fbf829bd5bb92b08f0fa14cd095369f1eae'
       OR coalesce(p_caller->>'profile_source_phase','') NOT IN ('BASELINE_PREPARATION','PUBLISHED_READBACK')
       OR ((p_caller->>'profile_source_phase'='BASELINE_PREPARATION'
            AND p_caller->>'profile_source_tree_sha'='4dc4f9014895a5a29c61a9d1f44ceb65bc156767')
        OR (p_caller->>'profile_source_phase'='PUBLISHED_READBACK'
            AND p_caller->>'profile_source_tree_sha'='79982fbf829bd5bb92b08f0fa14cd095369f1eae')) IS NOT TRUE$b$,
 $b$'profile_source_tree_sha',p_caller->>'profile_source_tree_sha',
      'profile_source_phase',p_caller->>'profile_source_phase',
      'candidate_source_tree_sha',p_caller->>'candidate_source_tree_sha',$b$];
 n integer;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=o) IS DISTINCT FROM 'fd367758c315eb58952c9d076841a226'
 THEN RAISE EXCEPTION 'PROCESS_ARCHITECT_ROUTER_PREIMAGE_DRIFT'; END IF;
 FOR i IN 1..array_length(a,1) LOOP
   IF length(d)-length(replace(d,a[i],'')) <> length(a[i])
   THEN RAISE EXCEPTION 'PROCESS_ARCHITECT_REBIND_ANCHOR_DRIFT:%',i; END IF;
   d:=replace(d,a[i],b[i]);
 END LOOP;
 EXECUTE d;
 UPDATE public.lf_router_governed_callers
 SET notes='Read-only preflight for PERFIL-PROCESS-ARCHITECT-LF, profiles/process_architect; baseline 4dc4f9014895a5a29c61a9d1f44ceb65bc156767; candidate 79982fbf829bd5bb92b08f0fa14cd095369f1eae; phase bound; no write, execution, runtime or promotion authority.'
 WHERE caller_code='CALLER-GHA-PROCESS-ARCHITECT-CREATE-V1'
 AND caller_method='GITHUB_ACTIONS_OIDC_EXACT_PROFILE_CREATOR_DOCUMENTARY_V1'
 AND repository='cristhianlujan/claude-persona-lf-patch'
 AND workflow_ref='cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-customer-profile-creator-governance-caller.yml@refs/heads/main'
 AND asset_type='PERFIL' AND action_code='PROFILE_CREATE' AND operation_code='CREACION_PERFIL_LF'
 AND literal_template='Crear perfil {target}' AND status='ACTIVE';
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 THEN RAISE EXCEPTION 'PROCESS_ARCHITECT_CALLER_DRIFT'; END IF;
END
$patch$;
COMMIT;
