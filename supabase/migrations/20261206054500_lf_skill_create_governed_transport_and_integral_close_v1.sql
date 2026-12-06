-- SC10-B: route/transport installation stays inactive. Correct positive acceptance and close gate.
DO $pre$ DECLARE n integer;train_id text; BEGIN
 SELECT count(*),min(e.execution_id) INTO n,train_id FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_skill_create_governed_transport_and_integral_close_v1$'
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
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$';
 IF n<>1 THEN RAISE EXCEPTION 'SC10B_TRAIN_RECEIPT_REQUIRED'; END IF;

 IF EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE operation_code='CREACION_SKILL_LF' AND status='IN_PROGRESS') THEN RAISE EXCEPTION 'SC10B_ACTIVE_CREATION_RUN';END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_skill_catalog_v1 c JOIN public.lf_skill_selector_policy_v1 p USING(skill_code) WHERE c.skill_code='SKILL_CREATE_APPLY' AND c.status='DRAFT' AND c.opener_fn IS NULL AND c.child_caller IS NULL AND p.profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND p.enabled=false) OR EXISTS(SELECT 1 FROM public.lf_router_governed_callers WHERE caller_code='CALLER-GHA-NATIVE-SKILL-CREATE-V1' OR caller_method='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_SKILL_CREATE_V1') THEN RAISE EXCEPTION 'SC10B_INACTIVE_PREIMAGE';END IF;
 IF md5(pg_get_functiondef('public.lf_router_governed_caller_route_v1(jsonb,text,text)'::regprocedure)) IS DISTINCT FROM '8b27efbb2ccdcf3aaa776bc55a4ab97d' THEN RAISE EXCEPTION 'SC10B_FUNCTION_PREIMAGE lf_router_governed_caller_route_v1';END IF;
 IF md5(pg_get_functiondef('public.lf_skill_o_skill_create_v1(text,jsonb,text,text,text)'::regprocedure)) IS DISTINCT FROM '66fee41db6c5bcff9b7b3ed4542734c7' THEN RAISE EXCEPTION 'SC10B_FUNCTION_PREIMAGE lf_skill_o_skill_create_v1';END IF;
 IF md5(pg_get_functiondef('public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '27305b47b6d5d67226e21731f2a036bb' THEN RAISE EXCEPTION 'SC10B_FUNCTION_PREIMAGE lf_skill_invoke_v1';END IF;
 IF md5(pg_get_functiondef('public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM '5518b63ac3a1707ffeda5989a9f1d5c4' THEN RAISE EXCEPTION 'SC10B_FUNCTION_PREIMAGE lf_profile_skill_invoke_selected_v1';END IF;
 IF md5(pg_get_functiondef('public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM '393e593fdbaf1cd37031ebd3ca429aaf' THEN RAISE EXCEPTION 'SC10B_FUNCTION_PREIMAGE lf_profile_skill_selection_prepare_context_v1';END IF;
 IF md5(pg_get_functiondef('public.fn_lf_operation_provenance_guard_v1()'::regprocedure)) IS DISTINCT FROM '1837873ff152a31db399327dec0f6c11' THEN RAISE EXCEPTION 'SC10B_FUNCTION_PREIMAGE fn_lf_operation_provenance_guard_v1';END IF;
END $pre$;
CREATE OR REPLACE FUNCTION public.lf_router_governed_caller_route_v1(p_caller jsonb, p_target_code text, p_target_path text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  v_c public.lf_router_governed_callers%rowtype;
  v_reg_op text;
  v_reg_count integer;
  v_asset public.lf_activos%rowtype;
  v_lit text;
  v_sha text;
  v_cur text;
  v_receipt_src text;
  v_receipt text;
  v_req jsonb;
  v_res jsonb;
  v_rt jsonb;
  v_target text := upper(btrim(coalesce(p_target_code,'')));
  v_path text := btrim(coalesce(p_target_path,''));
BEGIN
  IF jsonb_typeof(coalesce(p_caller,'null'::jsonb)) <> 'object'
     OR coalesce(p_caller->>'method','') = '' OR coalesce(p_caller->>'repository','') = ''
     OR coalesce(p_caller->>'workflow_ref','') = '' OR coalesce(p_caller->>'run_id','') = ''
     OR coalesce(p_caller->>'workflow_sha','') !~ '^[0-9a-f]{40}$' THEN
    RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
      'blocking_code','BLOCK_GOVERNED_CALLER_IDENTITY_INCOMPLETE','downstream_execution_allowed',false);
  END IF;

  SELECT * INTO v_c FROM public.lf_router_governed_callers g
   WHERE g.status = 'ACTIVE' AND g.caller_method = p_caller->>'method'
     AND g.repository = p_caller->>'repository' AND g.workflow_ref = p_caller->>'workflow_ref';
  IF NOT FOUND THEN
    RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
      'blocking_code','BLOCK_GOVERNED_CALLER_NOT_REGISTERED','downstream_execution_allowed',false);
  END IF;

  -- El registro no puede desviarse de la accion registrada en el Router.
  SELECT count(*), min(operation_code) INTO v_reg_count, v_reg_op
    FROM public.lf_router_action_registry
   WHERE asset_type = v_c.asset_type AND action_code = v_c.action_code AND status = 'ACTIVE';
  IF v_reg_count <> 1 OR v_reg_op IS DISTINCT FROM v_c.operation_code THEN
    RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
      'blocking_code','BLOCK_GOVERNED_CALLER_ACTION_REGISTRY_DRIFT','caller_code',v_c.caller_code,'downstream_execution_allowed',false);
  END IF;

  IF v_c.action_code = 'PROFILE_CREATE' THEN
    -- Only an authorized registry row can supply the documentary create lane.
    IF v_c.caller_code IS DISTINCT FROM 'CALLER-GHA-PROCESS-ARCHITECT-CREATE-V1'
       OR v_c.caller_method IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_EXACT_PROFILE_CREATOR_DOCUMENTARY_V1'
       OR v_c.repository IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch'
       OR v_c.workflow_ref IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-customer-profile-creator-governance-caller.yml@refs/heads/main'
       OR v_c.asset_type IS DISTINCT FROM 'PERFIL'
       OR v_c.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF'
       OR v_c.literal_template IS DISTINCT FROM 'Crear perfil {target}'
       OR v_target IS DISTINCT FROM 'PERFIL-PROCESS-ARCHITECT-LF'
       OR v_path IS DISTINCT FROM 'profiles/process_architect'
       OR p_caller->>'candidate_source_tree_sha' IS DISTINCT FROM '79982fbf829bd5bb92b08f0fa14cd095369f1eae'
       OR coalesce(p_caller->>'profile_source_phase','') NOT IN ('BASELINE_PREPARATION','PUBLISHED_READBACK')
       OR ((p_caller->>'profile_source_phase'='BASELINE_PREPARATION'
            AND p_caller->>'profile_source_tree_sha'='4dc4f9014895a5a29c61a9d1f44ceb65bc156767')
        OR (p_caller->>'profile_source_phase'='PUBLISHED_READBACK'
            AND p_caller->>'profile_source_tree_sha'='79982fbf829bd5bb92b08f0fa14cd095369f1eae')) IS NOT TRUE
       OR p_caller->'production_authorized' IS DISTINCT FROM 'false'::jsonb
       OR p_caller->'runtime_enabled' IS DISTINCT FROM 'false'::jsonb
       OR p_caller->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
    THEN
      RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
        'blocking_code','BLOCK_PROFILE_CREATION_DOCUMENTARY_SCOPE','caller_code',v_c.caller_code,'downstream_execution_allowed',false);
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.lf_router_action_registry
       WHERE status = 'ACTIVE' AND asset_type = 'PERFIL' AND action_code = 'PROFILE_CREATE'
         AND operation_code = 'CREACION_PERFIL_LF' AND write_allowed IS TRUE
         AND requires_missing_target IS TRUE AND requires_existing_target IS FALSE
    ) THEN
      RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
        'blocking_code','BLOCK_PROFILE_CREATION_ACTION_DRIFT','caller_code',v_c.caller_code,'downstream_execution_allowed',false);
    END IF;
    IF EXISTS (SELECT 1 FROM public.lf_activos a WHERE a.codigo_activo = v_target) THEN
      RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
        'blocking_code','BLOCK_TARGET_ALREADY_EXISTS','caller_code',v_c.caller_code,'downstream_execution_allowed',false);
    END IF;
    -- Supply the authorized proposal as a subject for semantic re-derivation.
    -- This row variable is used to build the request and is never persisted.
    v_asset.codigo_activo := v_target;
    v_asset.tipo_activo := v_c.asset_type;
  ELSIF v_c.action_code = 'SKILL_CREATE' THEN
    IF v_c.caller_code IS DISTINCT FROM 'CALLER-GHA-NATIVE-SKILL-CREATE-V1'
       OR v_c.caller_method IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_SKILL_CREATE_V1'
       OR v_c.repository IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch'
       OR v_c.workflow_ref IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main'
       OR v_c.asset_type IS DISTINCT FROM 'SKILL'
       OR v_c.operation_code IS DISTINCT FROM 'CREACION_SKILL_LF'
       OR v_c.literal_template IS DISTINCT FROM 'Crear skill {target}'
       OR v_target !~ '^[A-Z][A-Z0-9_-]{3,159}$' OR v_path !~ '^skills/[a-z0-9][a-z0-9_-]*$'
       OR p_caller->>'native_method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
       OR p_caller#>>'{new_skill_target,target_code}' IS DISTINCT FROM v_target
       OR p_caller#>>'{new_skill_target,root_path}' IS DISTINCT FROM v_path
       OR coalesce(p_caller#>>'{new_skill_target,main_sha}','') !~ '^[0-9a-f]{40}$'
       OR coalesce(p_caller#>>'{new_skill_target,root_tree_sha}','') !~ '^[0-9a-f]{40}$'
       OR coalesce(p_caller#>>'{new_skill_target,skills_tree_sha}','') !~ '^[0-9a-f]{40}$'
       OR p_caller#>'{new_skill_target,target_absent}' IS DISTINCT FROM 'true'::jsonb
       OR p_caller#>'{new_skill_target,tree_truncated}' IS DISTINCT FROM 'false'::jsonb
       OR p_caller->'production_authorized' IS DISTINCT FROM 'false'::jsonb
       OR p_caller->'runtime_enabled' IS DISTINCT FROM 'false'::jsonb
       OR p_caller->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
    THEN RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED','blocking_code','BLOCK_SKILL_CREATION_DESTINATION_SCOPE','caller_code',v_c.caller_code,'downstream_execution_allowed',false); END IF;
    IF NOT EXISTS(SELECT 1 FROM public.lf_router_action_registry WHERE status='ACTIVE' AND asset_type='SKILL' AND action_code='SKILL_CREATE' AND operation_code='CREACION_SKILL_LF' AND write_allowed=true AND requires_missing_target=true AND requires_existing_target=false)
    THEN RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED','blocking_code','BLOCK_SKILL_CREATION_ACTION_DRIFT','caller_code',v_c.caller_code,'downstream_execution_allowed',false); END IF;
    IF EXISTS(SELECT 1 FROM public.lf_activos WHERE codigo_activo=v_target)
       OR EXISTS(SELECT 1 FROM public.lf_skill_catalog_v1 WHERE skill_code=v_target)
    THEN RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED','blocking_code','BLOCK_TARGET_ALREADY_EXISTS','caller_code',v_c.caller_code,'downstream_execution_allowed',false); END IF;
    v_asset.codigo_activo:=v_target;
    v_asset.tipo_activo:=v_c.asset_type;
  ELSE
    SELECT * INTO v_asset FROM public.lf_activos a WHERE a.codigo_activo = v_target AND a.archived_at IS NULL LIMIT 1;
    IF NOT FOUND OR v_asset.tipo_activo IS DISTINCT FROM v_c.asset_type OR v_path = '' THEN
      RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
        'blocking_code','BLOCK_GOVERNED_CALLER_TARGET_NOT_ALLOWED','caller_code',v_c.caller_code,'downstream_execution_allowed',false);
    END IF;
  END IF;

  v_lit := replace(v_c.literal_template,'{target}',v_asset.codigo_activo);
  v_sha := encode(extensions.digest(convert_to(v_lit,'UTF8'),'sha256'),'hex');
  v_cur := md5(pg_get_functiondef('public.lf_router_resolve_v1(text,text,text,text,text)'::regprocedure));
  v_receipt_src := jsonb_build_object(
    'attestation','CALLER_REGISTRY_DISPATCH_V1','caller_code',v_c.caller_code,'caller_method',v_c.caller_method,
    'caller_workflow_ref',v_c.workflow_ref,'caller_workflow_sha',p_caller->>'workflow_sha','caller_run_id',p_caller->>'run_id',
    'literal_request',v_lit,'request_sha256',v_sha,'target_code',v_asset.codigo_activo,'target_path',v_path)::text;
  IF v_c.action_code = 'PROFILE_CREATE' THEN
    v_receipt_src := (v_receipt_src::jsonb || jsonb_build_object(
      'profile_source_tree_sha',p_caller->>'profile_source_tree_sha',
      'profile_source_phase',p_caller->>'profile_source_phase',
      'candidate_source_tree_sha',p_caller->>'candidate_source_tree_sha',
      'production_authorized',false,'runtime_enabled',false,'promotion_authorized',false
    ))::text;
  ELSIF v_c.action_code='SKILL_CREATE' THEN
    v_receipt_src:=(v_receipt_src::jsonb||jsonb_build_object('new_skill_target',p_caller->'new_skill_target','native_method',p_caller->>'native_method','production_authorized',false,'runtime_enabled',false,'promotion_authorized',false))::text;
  END IF;
  v_receipt := encode(extensions.digest(convert_to(v_receipt_src,'UTF8'),'sha256'),'hex');

  v_req := jsonb_build_object('schema_version','LF_ROUTER_SEMANTIC_REQUEST_V1','router','ACT-0001',
    'literal_request',v_lit,'request_sha256',v_sha,'reference_kind','EXPLICIT_CODE',
    'candidate_subjects',jsonb_build_array(jsonb_build_object('asset_code',v_asset.codigo_activo,'asset_type',v_asset.tipo_activo)),
    'excluded_target_refs','[]'::jsonb,'positive_target_refs',jsonb_build_array(v_asset.codigo_activo),
    'allowed_scope',jsonb_build_array(v_c.action_code),'forbidden_scope','[]'::jsonb,'conditions','[]'::jsonb,
    'source_currentness',jsonb_build_object('status','CURRENT','router_source_md5',v_cur));
  v_res := jsonb_build_object('schema_version','LF_ROUTER_SEMANTIC_RESULT_V1','request_sha256',v_sha,'decision','RESOLVED',
    'positive_target_refs',jsonb_build_array(v_asset.codigo_activo),'excluded_target_refs','[]'::jsonb,
    'allowed_scope',jsonb_build_array(v_c.action_code),'forbidden_scope','[]'::jsonb,'conditions','[]'::jsonb,
    'material_ambiguities','[]'::jsonb,'clarification_question',null,'semantic_receipt_sha256',v_receipt);

  v_rt := public.lf_router_semantic_resume_route_v1(v_req, v_res);

  RETURN jsonb_build_object(
    'schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001',
    'status', v_rt->>'status',
    'blocking_code', v_rt->>'blocking_code',
    'caller_code', v_c.caller_code,
    'semantic_receipt_sha256', v_receipt,
    'semantic_request', v_req,
    'router_result', v_rt->'router_result',
    'resume_route', v_rt,
    'semantic_result_route_authority', false,
    'semantic_result_effect_authority', false,
    'downstream_execution_allowed', false);
END
$function$;
DO $acl$ BEGIN IF (SELECT proacl::text FROM pg_proc WHERE oid='public.lf_router_governed_caller_route_v1(jsonb,text,text)'::regprocedure) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres,supabase_read_only_user=X/postgres}' THEN RAISE EXCEPTION 'SC10B_ROUTER_ACL_DRIFT';END IF;END $acl$;
INSERT INTO public.lf_router_governed_callers(caller_code,caller_method,repository,workflow_ref,asset_type,action_code,operation_code,literal_template,status,notes)
VALUES('CALLER-GHA-NATIVE-SKILL-CREATE-V1','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_SKILL_CREATE_V1','cristhianlujan/claude-persona-lf-patch','cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main','SKILL','SKILL_CREATE','CREACION_SKILL_LF','Crear skill {target}','DISABLED','SC10-B staged; activate only after exact OIDC deployment and qualification readback');
CREATE FUNCTION public.lf_skill_creation_integral_acceptance_v1(p_execution_id text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO pg_catalog,public,extensions
AS $accept$
DECLARE e public.lf_operation_execution%ROWTYPE; c public.lf_skill_catalog_v1%ROWTYPE; d public.lf_skill_selection_registry_v1%ROWTYPE;
 rb jsonb; cl jsonb; source_blob text; b text; businesses jsonb; proof jsonb:='[]'::jsonb; inv record; match_count int;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id AND operation_code='CREACION_SKILL_LF' AND target_type='SKILL';
 IF NOT FOUND OR e.target_path !~ '^skills/[a-z0-9][a-z0-9_-]*/?$' THEN RETURN jsonb_build_object('valid',false,'code','A10_CANONICAL_PACKAGE_REQUIRED'); END IF;
 SELECT s.evidence_payload INTO rb FROM public.lf_operation_execution_steps s JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=e.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value WHERE s.execution_id=p_execution_id AND s.step_id='github_readback';
 IF jsonb_typeof(rb->'readback_files') IS DISTINCT FROM 'array' OR rb->>'sha_match_status' IS DISTINCT FROM 'PASS' THEN RETURN jsonb_build_object('valid',false,'code','A10_PUBLISHED_READBACK_REQUIRED'); END IF;
 SELECT count(*),min(x->>'file_sha') INTO match_count,source_blob FROM jsonb_array_elements(rb->'readback_files') x WHERE x->>'path'=rtrim(e.target_path,'/')||'/SKILL.md';
 IF match_count<>1 OR coalesce(source_blob,'') !~ '^[0-9a-f]{40}$' THEN RETURN jsonb_build_object('valid',false,'code','A10_EXACT_SKILL_SOURCE_REQUIRED'); END IF;
 SELECT * INTO c FROM public.lf_skill_catalog_v1 WHERE skill_code=e.target_code AND status='READY';
 IF NOT FOUND OR c.handler_fn IS NULL OR to_regprocedure('public.'||c.handler_fn||'(jsonb)') IS NULL THEN RETURN jsonb_build_object('valid',false,'code','A10_READY_CATALOG_HANDLER_REQUIRED'); END IF;
 SELECT * INTO d FROM public.lf_skill_selection_registry_v1 WHERE skill_code=e.target_code AND descriptor_status='CURRENT' AND descriptor->>'schema_version'='LF_SKILL_SELECTION_DESCRIPTOR_V1' AND source_revision='gitblob:'||source_blob AND source_ref='github://' || e.target_repo || '/' || rtrim(e.target_path,'/') || '/SKILL.md';
 IF NOT FOUND THEN RETURN jsonb_build_object('valid',false,'code','A10_CURRENT_EXACT_DESCRIPTOR_REQUIRED'); END IF;
 SELECT s.evidence_payload INTO cl FROM public.lf_operation_execution_steps s JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=e.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value WHERE s.execution_id=p_execution_id AND s.step_id='classification';
 businesses:=cl->'authorized_businesses';
 IF businesses IS NULL OR businesses NOT IN ('["LF"]'::jsonb,'["SALY"]'::jsonb,'["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb) THEN RETURN jsonb_build_object('valid',false,'code','A05_BUSINESS_SCOPE_REQUIRED'); END IF;
 FOR b IN SELECT jsonb_array_elements_text(businesses) LOOP
  IF NOT EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 p JOIN public.lf_profile_selection_registry_v1 pr USING(profile_code) JOIN public.lf_profile_selector_policy_v1 pp USING(profile_code)
     WHERE p.skill_code=e.target_code AND p.enabled AND p.owner_decision_required=false AND p.required_operation=c.required_operation AND c.effect=ANY(p.allowed_effects) AND pr.descriptor_status='CURRENT' AND p.channels&&pp.channels
     AND ((p.applicability_contract->>'selection_business'=b AND NOT (p.applicability_contract?'selection_businesses')) OR (NOT(p.applicability_contract?'selection_business') AND p.applicability_contract->'selection_businesses' IN ('["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb)))
     AND (c.effect<>'WRITE_GOVERNED' OR EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a WHERE a.profile_code=p.profile_code AND a.operation_code=c.required_operation AND a.status='ACTIVE')))
  THEN RETURN jsonb_build_object('valid',false,'code','A05_ENABLED_AUTHORIZED_CONSUMER_REQUIRED','business',b); END IF;
  SELECT i.skill_run_id,i.parent_execution_id,i.profile_code,i.child_execution_id INTO inv
   FROM public.lf_skill_invocation_v1 i
   JOIN public.lf_operation_execution par ON par.execution_id=i.parent_execution_id AND par.operation_code='EJECUCION_PERFIL_LF' AND par.target_code=i.profile_code
   JOIN public.lf_skill_selector_policy_v1 p ON p.skill_code=i.skill_code AND p.profile_code=i.profile_code AND p.enabled AND p.owner_decision_required=false AND p.required_operation=c.required_operation AND c.effect=ANY(p.allowed_effects) AND par.manifest#>>'{router_profile_handoff,channel}'=ANY(p.channels)
   JOIN public.lf_profile_selection_registry_v1 pr ON pr.profile_code=i.profile_code AND pr.descriptor_status='CURRENT'
   JOIN public.lf_profile_selector_policy_v1 pp ON pp.profile_code=i.profile_code AND par.manifest#>>'{router_profile_handoff,channel}'=ANY(pp.channels)
   WHERE i.skill_code=e.target_code AND i.status='COMPLETED' AND i.created_at>=d.synced_at AND i.created_at>=e.created_at
     AND par.manifest#>>'{router_profile_handoff,business}'=b AND jsonb_typeof(i.output)='object' AND i.output<>'{}'::jsonb AND coalesce(i.output->>'status','') NOT IN ('BLOCKED','FAILED','RUNTIME_REQUIRED','HUMAN_DECISION_REQUIRED')
     AND i.evidence_ref='SKILLRUN:'||i.skill_run_id||':'||encode(extensions.digest(convert_to(i.output::text,'UTF8'),'sha256'),'hex')
     AND ((p.applicability_contract->>'selection_business'=b AND NOT(p.applicability_contract?'selection_businesses')) OR (NOT(p.applicability_contract?'selection_business') AND p.applicability_contract->'selection_businesses' IN ('["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb)))
     AND (
       (c.effect='READ_ONLY' AND i.child_execution_id IS NULL AND EXISTS(SELECT 1 FROM public.lf_profile_skill_selection_receipt_v1 sr WHERE sr.skill_run_id=i.skill_run_id AND sr.parent_execution_id=i.parent_execution_id AND sr.profile_code=i.profile_code AND sr.skill_code=i.skill_code AND sr.channel=par.manifest#>>'{router_profile_handoff,channel}' AND coalesce(sr.selection_evidence#>>'{selection_evidence,descriptor_revision}',sr.selection_evidence#>>'{selection_evidence,source_revision}')=d.source_revision AND sr.selection_sha256=encode(extensions.digest(convert_to(sr.selection_evidence::text,'UTF8'),'sha256'),'hex')))
       OR (c.effect='WRITE_GOVERNED' AND EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a WHERE a.profile_code=i.profile_code AND a.operation_code=c.required_operation AND a.status='ACTIVE')
         AND EXISTS(SELECT 1 FROM public.lf_operation_execution ch WHERE ch.execution_id=i.child_execution_id AND ch.operation_code=c.required_operation AND ch.created_by_execution_id=i.parent_execution_id AND ch.status='COMPLETED' AND ch.manifest#>>'{profile_handoff,skill_run_id}'=i.skill_run_id AND ch.manifest#>>'{profile_handoff,source_execution_id}'=i.parent_execution_id
           AND EXISTS(SELECT 1 FROM public.lf_operation_steps st WHERE st.operation_code=ch.operation_code AND st.active AND st.required)
           AND NOT EXISTS(SELECT 1 FROM public.lf_operation_steps st LEFT JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=st.operation_code AND j.step_id=st.step_id AND j.step_order=st.step_order AND j.status='ACTIVE_ENFORCEMENT' LEFT JOIN public.lf_operation_execution_steps es ON es.execution_id=ch.execution_id AND es.step_id=st.step_id AND es.step_order=st.step_order WHERE st.operation_code=ch.operation_code AND st.active AND st.required AND (j.clean_result_value IS NULL OR es.status IS DISTINCT FROM j.clean_result_value)))))
     )
   ORDER BY i.created_at DESC,i.skill_run_id LIMIT 1;
   IF NOT FOUND THEN RETURN jsonb_build_object('valid',false,'code','A08_REAL_REVISION_BOUND_INVOCATION_REQUIRED','business',b);END IF;
   proof:=proof||jsonb_build_array(jsonb_build_object('business',b,'profile_code',inv.profile_code,'skill_run_id',inv.skill_run_id,'parent_execution_id',inv.parent_execution_id,'child_execution_id',inv.child_execution_id));
 END LOOP;
 RETURN jsonb_build_object('valid',true,'A05','PASS','A08','PASS','A10','PASS','source_revision',d.source_revision,'receipts',proof,'scope','THREE_POSITIVE_ACCEPTANCE_CRITERIA_ONLY');
END
$accept$;
REVOKE ALL ON FUNCTION public.lf_skill_creation_integral_acceptance_v1(text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_skill_creation_integral_acceptance_v1(text) TO service_role;
-- A clean close step cannot be inserted with only self-attested flags.
CREATE FUNCTION public.lf_skill_creation_integral_close_step_guard_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path TO pg_catalog,public AS $step$
DECLARE v jsonb;
BEGIN
 IF NEW.step_id='close' AND EXISTS(SELECT 1 FROM public.lf_operation_execution e JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=e.operation_code AND b.step_id=NEW.step_id AND b.step_order=NEW.step_order AND b.status='ACTIVE_ENFORCEMENT' WHERE e.execution_id=NEW.execution_id AND e.operation_code='CREACION_SKILL_LF' AND NEW.status=b.clean_result_value) THEN
  v:=public.lf_skill_creation_integral_acceptance_v1(NEW.execution_id);
  IF v->>'valid' IS DISTINCT FROM 'true' OR NEW.evidence_payload->>'integral_delivery_status' IS DISTINCT FROM 'INTEGRAL_DELIVERY_VERIFIED' OR NEW.evidence_payload->'pending_receipts' IS DISTINCT FROM '[]'::jsonb THEN RAISE EXCEPTION 'SKILL_INTEGRAL_CLOSE_BLOCKED:%',coalesce(v->>'code','PENDING_RECEIPTS_OR_STATUS'); END IF;
  NEW.evidence_payload:=NEW.evidence_payload||jsonb_build_object('server_positive_acceptance',v);
 END IF;
 RETURN NEW;
END $step$;
REVOKE ALL ON FUNCTION public.lf_skill_creation_integral_close_step_guard_v1() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER trg_lf_skill_creation_integral_close_step_v1 BEFORE INSERT OR UPDATE ON public.lf_operation_execution_steps FOR EACH ROW EXECUTE FUNCTION public.lf_skill_creation_integral_close_step_guard_v1();
CREATE FUNCTION public.lf_skill_creation_integral_close_execution_guard_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path TO pg_catalog,public AS $exec$
DECLARE v jsonb;
BEGIN
 IF NEW.operation_code='CREACION_SKILL_LF' AND NEW.target_type='SKILL' AND (NEW.status IN ('COMPLETED','CONTROLLED_READ_ONLY_PASS') OR NEW.manifest->>'operation_closed'='true') AND (TG_OP='INSERT' OR OLD.status IS DISTINCT FROM NEW.status OR OLD.manifest->>'operation_closed' IS DISTINCT FROM NEW.manifest->>'operation_closed') THEN
  -- Exact administrative registration lane; not a created skill or closure of its package.
  IF NEW.target_code='SKILL_CREATOR_SC10_CONTRACT_REGISTRATION' AND NEW.target_path='gobernanza/contratos/contrato_skill_lf.yaml' AND NEW.manifest->>'governance_scope'='SKILL_CREATOR_SC10_CONTRACT_REGISTRATION' AND NEW.manifest->>'no_asset_creation'='true' AND NEW.manifest->>'activation_authorized'='false' AND EXISTS(SELECT 1 FROM public.lf_operation_execution tr WHERE tr.execution_id=NEW.manifest->>'governance_transport_execution_id' AND tr.operation_code='ACTUALIZACION_DB_LF' AND tr.status='IN_PROGRESS' AND tr.target_code~'^[0-9]{14}_lf_skill_create_governed_transport_and_integral_close_v1$' AND tr.manifest->>'producer'='lf-migration-merge-train') THEN RETURN NEW;END IF;
  v:=public.lf_skill_creation_integral_acceptance_v1(NEW.execution_id);
  IF v->>'valid' IS DISTINCT FROM 'true' OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps st JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=NEW.operation_code AND b.step_id=st.step_id AND b.step_order=st.step_order AND b.status='ACTIVE_ENFORCEMENT' AND st.status=b.clean_result_value WHERE st.execution_id=NEW.execution_id AND st.step_id='close' AND st.evidence_payload->>'integral_delivery_status'='INTEGRAL_DELIVERY_VERIFIED' AND st.evidence_payload->'pending_receipts'='[]'::jsonb AND st.evidence_payload#>>'{server_positive_acceptance,valid}'='true') THEN RAISE EXCEPTION 'SKILL_INTEGRAL_EXECUTION_CLOSE_BLOCKED:%',coalesce(v->>'code','CLEAN_CLOSE_RECEIPT_REQUIRED');END IF;
 END IF;
 RETURN NEW;
END $exec$;
REVOKE ALL ON FUNCTION public.lf_skill_creation_integral_close_execution_guard_v1() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER trg_lf_skill_creation_integral_close_execution_v1 BEFORE INSERT OR UPDATE ON public.lf_operation_execution FOR EACH ROW EXECUTE FUNCTION public.lf_skill_creation_integral_close_execution_guard_v1();

DO $register$ DECLARE n integer;train_id text;exec_id text;parent_run public.lf_operation_execution%ROWTYPE;request_packet jsonb;reserved jsonb;parity jsonb; BEGIN
 SELECT count(*),min(e.execution_id) INTO n,train_id FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_skill_create_governed_transport_and_integral_close_v1$'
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
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$';
 IF n<>1 THEN RAISE EXCEPTION 'SC10B_TRAIN_RECEIPT_REQUIRED'; END IF;

 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_contracts WHERE operation_code='CREACION_SKILL_LF' AND contract_code='CONTRATO_SKILL_LF' AND contract_sha='82ac476c854cdd9af4de056cac4e751f1b7b0d4a') THEN RAISE EXCEPTION 'SC10B_CONTRACT_PREIMAGE'; END IF;
 SELECT * INTO STRICT parent_run FROM public.lf_operation_execution WHERE execution_id=train_id AND operation_code='ACTUALIZACION_DB_LF' AND status='IN_PROGRESS' FOR UPDATE;
 IF md5(pg_get_functiondef('public.fn_lf_operation_provenance_guard_v1()'::regprocedure))<>'1837873ff152a31db399327dec0f6c11'
 OR md5(pg_get_functiondef('public.fn_lf_operation_reserve_execution_v1(text,text,text,text,text,text,text,text,text,jsonb)'::regprocedure))<>'311a0377c43c0698ec12826c1a7f6a78' THEN RAISE EXCEPTION 'SC10B_PROVENANCE_PREIMAGE_DRIFT'; END IF;
 exec_id:='EXEC-SKILL-SC10-REG-TRAIN-'||(parent_run.manifest->>'train_run_id');
 request_packet:=jsonb_build_object(
   'governance_scope','SKILL_CREATOR_SC10_CONTRACT_REGISTRATION',
   'governance_target','CREACION_SKILL_LF',
   'governance_repair_only',true,'no_asset_creation',true,'runtime_enabled',false,'activation_authorized',false,
   'governance_transport_operation','ACTUALIZACION_DB_LF',
   'governance_transport_execution_id',train_id,
   'governance_transport_run_id',parent_run.manifest->>'train_run_id',
   'governance_registration_pr',parent_run.manifest->>'pr',
   'governance_transport_head_sha',parent_run.manifest->>'head_sha',
   'governance_transport_target_path',parent_run.target_path,
   'governance_transport_router_fingerprint',parent_run.manifest#>>'{router_authority_receipt,fingerprint_sha256}',
   'source_contract_sha','ef1191574cb7b25ed9d9da702ed4bd76669131ab');
 SELECT public.fn_lf_operation_reserve_execution_v1(
   exec_id,'CREACION_SKILL_LF','SKILL','SKILL_CREATOR_SC10_CONTRACT_REGISTRATION',
   'SKILL_CREATOR_SC10_REGISTRATION_TRAIN_'||(parent_run.manifest->>'train_run_id'),
   encode(extensions.digest(convert_to(request_packet::text,'UTF8'),'sha256'),'hex'),
   exec_id,parent_run.target_repo,'gobernanza/contratos/contrato_skill_lf.yaml',request_packet) INTO reserved;
 IF reserved->>'result' IS DISTINCT FROM 'RESERVED_NEW_EXECUTION'
 OR reserved->>'execution_id' IS DISTINCT FROM exec_id
 OR reserved->>'status' IS DISTINCT FROM 'IN_PROGRESS'
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=exec_id AND e.operation_code='CREACION_SKILL_LF' AND e.status='IN_PROGRESS' AND e.manifest->>'governance_transport_execution_id'=train_id AND e.manifest->>'governance_scope'='SKILL_CREATOR_SC10_CONTRACT_REGISTRATION')
 THEN RAISE EXCEPTION 'SC10B_CANONICAL_RESERVATION_FAILED'; END IF;

 UPDATE public.lf_operation_contracts SET contract_sha='ef1191574cb7b25ed9d9da702ed4bd76669131ab',updated_by_execution_id=exec_id,updated_at=now() WHERE operation_code='CREACION_SKILL_LF' AND contract_code='CONTRATO_SKILL_LF' AND contract_sha='82ac476c854cdd9af4de056cac4e751f1b7b0d4a';
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC10B_CONTRACT_UPDATE_COUNT'; END IF;
 UPDATE public.lf_test_suites SET metadata=jsonb_set(metadata,'{pilot_acceptance}','{"A05":"PASS only with actual enabled, authorized consumer association; absence is BLOCKED","A08":"PASS only with actual revision-bound invocation receipt and validated output; absence is BLOCKED","A10":"PASS only with operational delivery, published source, READY catalog, CURRENT descriptor, enabled association and real invocation; documentary-only is BLOCKED","lot":"08","status":"PENDING_REAL_PILOT_EVIDENCE","semantics":"POSITIVE_ACCEPTANCE_REQUIRED"}'::jsonb),updated_by_execution_id=train_id,updated_at=now() WHERE suite_code='TS-SKILL-OP-CREATE-V1' AND metadata#>>'{pilot_acceptance,status}'='PENDING_REAL_PILOT_EVIDENCE' AND metadata#>>'{pilot_acceptance,A05}'='sin consumidor: selector sin skill; cierre integral BLOCKED';
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC10B_SUITE_PREIMAGE'; END IF;
 parity:=public.lf_creation_factory_parity_guard_v1('CREACION_SKILL_LF');
 IF parity->>'verdict' IS DISTINCT FROM 'PASS' OR (parity->>'active_steps')::integer<>39 OR (SELECT count(*) FROM public.lf_test_suite_cases WHERE suite_code='TS-SKILL-OP-CREATE-V1')<>20 THEN RAISE EXCEPTION 'SC10B_PARITY';END IF;
 UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=now(),updated_by_execution_id=exec_id,manifest=manifest||jsonb_build_object('registration_result','CONTRACT_METADATA_REGISTERED','factory_parity_result',parity,'no_asset_creation',true,'activation_authorized',false) WHERE execution_id=exec_id AND status='IN_PROGRESS' AND manifest->>'governance_transport_execution_id'=train_id;
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC10B_REGISTRATION_CLOSE'; END IF;
END $register$;
