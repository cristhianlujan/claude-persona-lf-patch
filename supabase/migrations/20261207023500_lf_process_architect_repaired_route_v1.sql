-- #5082: exact preflight route for the structurally repaired candidate (PR 5162).
-- Old execution and its 18 step records remain unchanged. No new execution,
-- profile publication, promotion or runtime authority is conferred here.
BEGIN;
DO $rebind$
DECLARE
  o regprocedure := 'public.lf_router_governed_caller_route_v1(jsonb,text,text)'::regprocedure;
  d text := pg_get_functiondef(o);
  old_tree constant text := '79982fbf829bd5bb92b08f0fa14cd095369f1eae';
  new_tree constant text := '4c10360078797b9a546b8345ab063d540f6d418a';
  old_exec constant text := 'EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001';
  repo constant text := 'cristhianlujan/claude-persona-lf-patch';
  actor text;
  n integer;
  ledger text;
  pilot public.lf_operation_execution%rowtype;
BEGIN
  SELECT count(*),min(e.execution_id) INTO n,actor
  FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
    AND e.status='IN_PROGRESS' AND e.target_repo=repo
    AND e.target_code ~ '^[0-9]{14}_lf_process_architect_repaired_route_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
  IF n<>1 OR public.lf_router_downstream_authority_validate_v1(actor)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
    RAISE EXCEPTION 'PROFILE_REPAIR_ROUTE_TRAIN_REQUIRED';
  END IF;
  IF md5(d) IS DISTINCT FROM '7bb0431fa045d82f9afa05622a642012' THEN
    RAISE EXCEPTION 'PROFILE_REPAIR_ROUTE_PREIMAGE_DRIFT';
  END IF;
  SELECT * INTO STRICT pilot FROM public.lf_operation_execution WHERE execution_id=old_exec FOR UPDATE;
  IF pilot.status IS DISTINCT FROM 'IN_PROGRESS'
    OR pilot.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF'
    OR pilot.target_type IS DISTINCT FROM 'PERFIL'
    OR pilot.target_code IS DISTINCT FROM 'PERFIL-PROCESS-ARCHITECT-LF'
    OR pilot.target_repo IS DISTINCT FROM repo OR pilot.target_path IS DISTINCT FROM 'profiles/process_architect'
    OR pilot.manifest#>>'{documentary_preflight,candidate_source_tree_sha}' IS DISTINCT FROM old_tree
    OR pilot.manifest#>>'{creator_continuity_binding,candidate_tree}' IS DISTINCT FROM old_tree
    OR pilot.manifest->'production_authorized' IS DISTINCT FROM 'false'::jsonb
    OR pilot.manifest->'runtime_enabled' IS DISTINCT FROM 'false'::jsonb
    OR pilot.manifest->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
    OR pilot.manifest->'github_write_executed' IS DISTINCT FROM 'false'::jsonb
    OR pilot.manifest->'runtime_write_executed' IS DISTINCT FROM 'false'::jsonb
    OR EXISTS(SELECT 1 FROM public.lf_activos WHERE codigo_activo IN ('PERFIL-PROCESS-ARCHITECT','PERFIL-PROCESS-ARCHITECT-LF'))
    THEN RAISE EXCEPTION 'PROFILE_REPAIR_ROUTE_ORIGINAL_SCOPE_DRIFT'; END IF;
  SELECT count(*),encode(extensions.digest(convert_to(jsonb_agg(jsonb_build_object(
      'step_id',step_id,'step_order',step_order,'status',status,'evidence_ref',evidence_ref,
      'evidence_payload',evidence_payload,'created_by_execution_id',created_by_execution_id) ORDER BY step_order)::text,'UTF8'),'sha256'),'hex')
    INTO n,ledger FROM public.lf_operation_execution_steps WHERE execution_id=old_exec;
  IF n<>18 OR ledger IS DISTINCT FROM 'e3e65ac726547a9b5f4e233204cddbe3ee024438c78d5894492a04b2e92cfe3a' THEN
    RAISE EXCEPTION 'PROFILE_REPAIR_ROUTE_LEDGER_DRIFT'; END IF;
  IF (SELECT count(*) FROM public.lf_decisiones_gov WHERE estado_normalizado='VIGENTE'
      AND ((decision_number=139 AND id_decision='DEC-LF-5082-PROFILE-LIFECYCLE-001')
        OR (decision_number=140 AND id_decision='DEC-LF-5082-CREATOR-OPERABILITY-001')))<>2 THEN
    RAISE EXCEPTION 'PROFILE_REPAIR_ROUTE_GOVERNANCE_DRIFT'; END IF;
  -- The two literal occurrences are the existing exact documentary candidate
  -- check and published-readback phase. No other action branch is changed.
  IF length(d)-length(replace(d,old_tree,'')) <> 2*length(old_tree) THEN
    RAISE EXCEPTION 'PROFILE_REPAIR_ROUTE_ANCHOR_DRIFT'; END IF;
  EXECUTE replace(d,old_tree,new_tree);
  UPDATE public.lf_router_governed_callers SET notes=
    'Read-only preflight for PERFIL-PROCESS-ARCHITECT-LF, profiles/process_architect; baseline 4dc4f9014895a5a29c61a9d1f44ceb65bc156767; candidate '||new_tree||
    '; supersedes documentary candidate '||old_tree||
    '; repair proof PR5162 run 47733335741 job 146347534872; old execution and ledger preserved; fresh preflight and successor required; no write, execution, runtime or promotion authority.'
  WHERE caller_code='CALLER-GHA-PROCESS-ARCHITECT-CREATE-V1'
    AND caller_method='GITHUB_ACTIONS_OIDC_EXACT_PROFILE_CREATOR_DOCUMENTARY_V1'
    AND repository=repo AND workflow_ref=repo||'/.github/workflows/lf-customer-profile-creator-governance-caller.yml@refs/heads/main'
    AND asset_type='PERFIL' AND action_code='PROFILE_CREATE' AND operation_code='CREACION_PERFIL_LF'
    AND literal_template='Crear perfil {target}' AND status='ACTIVE'
    AND notes LIKE '%candidate '||old_tree||';%';
  GET DIAGNOSTICS n=ROW_COUNT;
  IF n<>1 THEN RAISE EXCEPTION 'PROFILE_REPAIR_ROUTE_CALLER_DRIFT'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=old_exec AND manifest=pilot.manifest AND status=pilot.status)
    OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id=old_exec)<>18 THEN
    RAISE EXCEPTION 'PROFILE_REPAIR_ROUTE_HISTORY_CHANGED'; END IF;
  RAISE NOTICE 'PROFILE_REPAIR_ROUTE_BOUND_READ_ONLY new=% previous=% history_sha256=%',new_tree,old_tree,ledger;
END
$rebind$;
COMMIT;
