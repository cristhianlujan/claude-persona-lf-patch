-- SC10-A candidate: install only an inactive opener. No catalog/selector/Router activation.
-- Requires later governed exact destination proof, explicit selection and Router lane.
DO $sc10$ BEGIN
 IF (SELECT count(*) FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_skill_create_owned_child_opener_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND e.manifest#>>'{router_authority_receipt,schema_version}'='LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1'
 AND e.manifest#>>'{router_authority_receipt,producer_ref}'='public.lf_router_operation_catalog_match_v1'
 AND e.manifest#>>'{router_authority_receipt,router}'='ACT-0001'
 AND e.manifest#>>'{router_authority_receipt,operation_code}'=e.operation_code
 AND e.manifest#>>'{router_authority_receipt,action_code}'='UPDATE'
 AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
 AND e.manifest#>>'{router_authority_receipt,target_repo}'=e.target_repo
 AND e.manifest#>>'{router_authority_receipt,target_code}'=e.target_code
 AND e.manifest#>>'{router_authority_receipt,target_type}'=e.target_type
 AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
 AND e.manifest#>>'{router_authority_receipt,route_eligibility_only}'='true'
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$')<>1 THEN RAISE EXCEPTION 'SC10_TRAIN_RECEIPT_REQUIRED'; END IF;
 IF to_regprocedure('public.lf_skill_o_skill_create_v1(text,jsonb,text,text,text)') IS NOT NULL THEN RAISE EXCEPTION 'SC10_OPENER_ALREADY_EXISTS'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_skill_catalog_v1 c JOIN public.lf_skill_selector_policy_v1 p USING(skill_code)
    WHERE c.skill_code='SKILL_CREATE_APPLY' AND c.status='DRAFT' AND c.opener_fn IS NULL AND c.child_caller IS NULL
      AND c.required_operation='CREACION_SKILL_LF' AND c.effect='WRITE_GOVERNED'
      AND p.profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND p.enabled=false)
 THEN RAISE EXCEPTION 'SC10_DRAFT_PREIMAGE_DRIFT'; END IF;
 IF md5(pg_get_functiondef('public.fn_lf_operation_provenance_guard_v1()'::regprocedure)) IS DISTINCT FROM '1837873ff152a31db399327dec0f6c11' THEN RAISE EXCEPTION 'SC10_FUNCTION_PREIMAGE_DRIFT fn_lf_operation_provenance_guard_v1'; END IF;
 IF md5(pg_get_functiondef('public.lf_creation_factory_reconcile_v1(text)'::regprocedure)) IS DISTINCT FROM 'bf3670759aa91c3f08bf18fff9cfdd93' THEN RAISE EXCEPTION 'SC10_FUNCTION_PREIMAGE_DRIFT lf_creation_factory_reconcile_v1'; END IF;
 IF md5(pg_get_functiondef('public.lf_operation_execution_qualification_guard_v1(text,timestamp with time zone)'::regprocedure)) IS DISTINCT FROM 'd95f96f4c0fba29786ee2bcdf4e61d52' THEN RAISE EXCEPTION 'SC10_FUNCTION_PREIMAGE_DRIFT lf_operation_execution_qualification_guard_v1'; END IF;
 IF md5(pg_get_functiondef('public.lf_reserve_creation_factory_execution_v1(text,text,text,text,text,text,text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '52b5b34babb632fd551cc313c04b3f62' THEN RAISE EXCEPTION 'SC10_FUNCTION_PREIMAGE_DRIFT lf_reserve_creation_factory_execution_v1'; END IF;
 IF md5(pg_get_functiondef('public.lf_skill_child_caller_manifest_v1(text)'::regprocedure)) IS DISTINCT FROM '7d2953a9d783bfd4045822ff8f7a5487' THEN RAISE EXCEPTION 'SC10_FUNCTION_PREIMAGE_DRIFT lf_skill_child_caller_manifest_v1'; END IF;
 IF md5(pg_get_functiondef('public.lf_skill_h_skill_create_propose_v1(jsonb)'::regprocedure)) IS DISTINCT FROM 'f10ad5bc9fc8706c8d9ba51a7ae35f43' THEN RAISE EXCEPTION 'SC10_FUNCTION_PREIMAGE_DRIFT lf_skill_h_skill_create_propose_v1'; END IF;
 IF md5(pg_get_functiondef('public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '27305b47b6d5d67226e21731f2a036bb' THEN RAISE EXCEPTION 'SC10_FUNCTION_PREIMAGE_DRIFT lf_skill_invoke_v1'; END IF;
END $sc10$;
CREATE FUNCTION public.lf_skill_o_skill_create_v1(p_child text,p_input jsonb,p_parent text,p_run text,p_request_sha text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER
SET search_path TO pg_catalog, public, extensions
AS $opener$
DECLARE
  v_par public.lf_operation_execution%ROWTYPE;
  v_inv public.lf_skill_invocation_v1%ROWTYPE;
  v_target text:=p_input->>'target_code';
  v_root text:=p_input->>'target_path';
  v_t jsonb:=p_input->'_trusted';
  v_c jsonb; v_g jsonb; v_r jsonb; v_result jsonb; v_abs jsonb;
  v_profile constant text:='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF';
  v_repo constant text:='cristhianlujan/claude-persona-lf-patch';
  v_op constant text:='CREACION_SKILL_LF';
BEGIN
  PERFORM public.lf_skill_h_skill_create_propose_v1(p_input);
  IF jsonb_typeof(v_t) IS DISTINCT FROM 'object'
    OR coalesce(v_t->>'main_sha','') !~ '^[0-9a-f]{40}$'
    OR v_t#>>'{caller,method}' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_SKILL_CREATE_V1'
    OR v_t#>>'{caller,native_method}' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
    OR v_t#>>'{caller,repository}' IS DISTINCT FROM v_repo
    OR v_t#>>'{caller,workflow_ref}' IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main'
    OR coalesce(v_t#>>'{caller,workflow_sha}','') !~ '^[0-9a-f]{40}$'
    OR coalesce(v_t#>>'{caller,run_id}','') !~ '^[1-9][0-9]{4,19}$'
  THEN RAISE EXCEPTION 'SKILL_CREATE_CHILD_SERVER_TRUST_MISSING'; END IF;
  v_abs:=v_t->'github_target_absence';
  IF jsonb_typeof(v_abs) IS DISTINCT FROM 'object'
    OR v_abs->>'target_code' IS DISTINCT FROM v_target
    OR v_abs->>'root_path' IS DISTINCT FROM v_root
    OR v_abs->>'main_sha' IS DISTINCT FROM v_t->>'main_sha'
    OR coalesce(v_abs->>'root_tree_sha','') !~ '^[0-9a-f]{40}$'
    OR coalesce(v_abs->>'skills_tree_sha','') !~ '^[0-9a-f]{40}$'
    OR v_abs->'target_absent' IS DISTINCT FROM 'true'::jsonb
    OR v_abs->'tree_truncated' IS DISTINCT FROM 'false'::jsonb
  THEN RAISE EXCEPTION 'SKILL_CREATE_CHILD_DESTINATION_PROOF_INVALID'; END IF;
  SELECT * INTO v_par FROM public.lf_operation_execution
    WHERE execution_id=p_parent AND operation_code='EJECUCION_PERFIL_LF'
      AND target_type='PERFIL' AND target_code=v_profile AND status='IN_PROGRESS' FOR UPDATE;
  IF NOT FOUND OR v_par.manifest->>'read_only' IS DISTINCT FROM 'true'
    OR v_par.manifest->>'no_write' IS DISTINCT FROM 'true'
    OR v_par.manifest->>'no_promotion' IS DISTINCT FROM 'true'
    OR v_par.manifest#>>'{router_profile_handoff,channel}' IS DISTINCT FROM 'PROGRAMACION'
    OR coalesce(v_par.manifest#>>'{router_profile_handoff,business}','') NOT IN ('LF','SALY')
    OR v_par.manifest#>>'{router_profile_handoff,router_authorization_receipt,profile_execution_allowed}' IS DISTINCT FROM 'true'
    OR v_par.manifest#>>'{router_profile_handoff,router_authorization_receipt,effect_authority}' IS DISTINCT FROM 'false'
  THEN RAISE EXCEPTION 'SKILL_CREATE_CHILD_PARENT_NOT_AUTHORIZED'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1
    WHERE profile_code=v_profile AND operation_code=v_op AND status='ACTIVE' AND self_update_allowed=false)
  THEN RAISE EXCEPTION 'SKILL_CREATE_CHILD_PROFILE_OPERATION_NOT_AUTHORIZED'; END IF;
  IF p_request_sha IS DISTINCT FROM v_par.request_sha256
     OR coalesce(p_run,'') !~ '^RUN-[A-Z0-9]{16,24}$'
     OR p_child IS DISTINCT FROM 'EXEC-SKILL-'||substr(p_run,5,16)
  THEN RAISE EXCEPTION 'SKILL_CREATE_CHILD_REQUEST_OR_RUN_MISMATCH'; END IF;
  SELECT * INTO v_inv FROM public.lf_skill_invocation_v1 WHERE skill_run_id=p_run
    AND skill_code='SKILL_CREATE_APPLY' AND parent_execution_id=p_parent
    AND child_execution_id=p_child AND profile_code=v_profile AND status='COMPLETED'
    AND input_sha256=encode(extensions.digest(convert_to(p_input::text,'UTF8'),'sha256'),'hex') FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SKILL_CREATE_CHILD_INVOCATION_UNBOUND'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.lf_skill_catalog_v1 c
      JOIN public.lf_skill_selector_policy_v1 p USING(skill_code)
      JOIN public.lf_skill_selection_registry_v1 d USING(skill_code)
    WHERE c.skill_code='SKILL_CREATE_APPLY' AND c.status='READY'
      AND c.required_operation=v_op AND c.effect='WRITE_GOVERNED'
      AND c.opener_fn='lf_skill_o_skill_create_v1' AND p.profile_code=v_profile
      AND p.required_operation=v_op AND p.channels=ARRAY['PROGRAMACION']
      AND p.allowed_effects=ARRAY['WRITE_GOVERNED'] AND p.enabled
      AND p.owner_decision_required=false AND p.applicability_contract->'selection_businesses'='["LF","SALY"]'::jsonb
      AND NOT (p.applicability_contract ? 'selection_business')
      AND d.descriptor_status='CURRENT'
      AND d.source_revision='sha256:'||encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_skill_h_skill_create_propose_v1(jsonb)'::regprocedure),'UTF8'),'sha256'),'hex'))
  THEN RAISE EXCEPTION 'SKILL_CREATE_CHILD_CATALOG_POLICY_DRIFT'; END IF;
  -- Do not accept a caller-supplied code or path that collides with a current
  -- or historical registered asset, a catalog entry, or an active reservation.
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('LF-SKILL-CREATE-CODE:'||v_target,0));
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('LF-SKILL-CREATE-PATH:'||v_root,0));
  IF EXISTS(SELECT 1 FROM public.lf_activos WHERE codigo_activo=v_target)
     OR EXISTS(SELECT 1 FROM public.lf_skill_catalog_v1 WHERE skill_code=v_target)
     OR EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE operation_code=v_op AND status='IN_PROGRESS'
         AND (target_code=v_target OR target_path=v_root))
  THEN RAISE EXCEPTION 'SKILL_CREATE_CHILD_TARGET_ALREADY_EXISTS_OR_RESERVED'; END IF;
  v_c:=public.lf_skill_child_caller_manifest_v1('SKILL_CREATE_APPLY');
  IF v_c->>'governed_caller_method' IS DISTINCT FROM v_t#>>'{caller,method}'
     OR v_c->>'caller_repository' IS DISTINCT FROM v_repo
     OR v_c->>'caller_workflow_ref' IS DISTINCT FROM v_t#>>'{caller,workflow_ref}'
  THEN RAISE EXCEPTION 'SKILL_CREATE_CHILD_CALLER_BINDING_MISMATCH'; END IF;
  -- The existing Router must explicitly recognize the exact new-destination
  -- caller. Until that governed lane is installed, this returns BLOCKED.
  v_g:=public.lf_router_governed_caller_route_v1(
     (v_t->'caller')||jsonb_build_object('new_skill_target',v_abs,
       'production_authorized',false,'runtime_enabled',false,'promotion_authorized',false),
     v_target,v_root);
  v_r:=v_g->'router_result';
  IF v_g->>'status' IS DISTINCT FROM 'ROUTER_REDERIVED'
     OR v_g->>'caller_code' IS DISTINCT FROM 'CALLER-GHA-NATIVE-SKILL-CREATE-V1'
     OR v_r->>'status' IS DISTINCT FROM 'READY_TO_EXECUTE'
     OR v_r->>'operation_code' IS DISTINCT FROM v_op
     OR v_r->>'action_code' IS DISTINCT FROM 'SKILL_CREATE'
     OR coalesce(v_g->>'semantic_receipt_sha256','') !~ '^[0-9a-f]{64}$'
     OR v_g->>'downstream_execution_allowed' IS DISTINCT FROM 'false'
  THEN RAISE EXCEPTION 'SKILL_CREATE_CHILD_ROUTER_REDERIVATION_DENIED:%',coalesce(v_g->>'blocking_code',v_r->>'status','UNKNOWN'); END IF;
  IF NOT EXISTS(SELECT 1 FROM public.lf_operation_registry WHERE operation_code=v_op AND version='v0.8')
  THEN RAISE EXCEPTION 'SKILL_CREATE_CHILD_VERSION_DRIFT'; END IF;
  PERFORM public.lf_operation_execution_qualification_guard_v1(v_op,clock_timestamp());
  v_result:=public.lf_reserve_creation_factory_execution_v1(
    p_child,v_op,v_target,'skill-child-v1:'||p_run,p_request_sha,p_parent,v_repo,v_root,
    jsonb_build_object('profile_handoff',jsonb_build_object('source_execution_id',p_parent,'skill_run_id',p_run,'via','SKILL_INVOKER'),
      'router','ACT-0001','router_semantic_receipt_sha256',v_g->>'semantic_receipt_sha256',
      'router_governed_caller_code',v_g->>'caller_code','initial_main_revision',v_t->>'main_sha',
      'target_root_path',v_root,'github_target_absence',v_abs,
      'github_write_executed',false,'runtime_write_executed',false,
      'production_authorized',false,'automatic_runtime_promotion',false) || v_c);
  IF v_result->>'execution_id' IS DISTINCT FROM p_child OR v_result->>'result' IS DISTINCT FROM 'RESERVED_NEW_EXECUTION'
     OR v_result->>'status' IS DISTINCT FROM 'IN_PROGRESS' OR v_result->>'dispatch_permitted' IS DISTINCT FROM 'true'
     OR v_result#>>'{factory_parity,valid}' IS DISTINCT FROM 'true'
     OR v_result#>>'{factory_parity,registry_version}' IS DISTINCT FROM 'v0.8'
     OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=p_child
          AND operation_code=v_op AND target_type='SKILL' AND target_code=v_target AND target_path=v_root
          AND created_by_execution_id=p_parent AND status='IN_PROGRESS')
     OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id=p_child)<>1
     OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps s
        JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=v_op AND b.step_id=s.step_id AND b.step_order=s.step_order
        WHERE s.execution_id=p_child AND s.step_id='init_execution' AND s.status=b.clean_result_value AND b.status='ACTIVE_ENFORCEMENT')
  THEN RAISE EXCEPTION 'SKILL_CREATE_CHILD_RESERVE_RECONCILE_READBACK_FAILED'; END IF;
  RETURN v_result||jsonb_build_object('init_step','RECORDED','next_step','router','no_write_performed',true);
END
$opener$;
REVOKE ALL ON FUNCTION public.lf_skill_o_skill_create_v1(text,jsonb,text,text,text) FROM PUBLIC,anon,authenticated,service_role;

