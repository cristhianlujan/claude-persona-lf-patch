-- LF #5082 / DEC-LF-5082-CREATOR-OPERABILITY-001. Register the native
-- PROGRAMACION/LF opener for the existing CREACION_PERFIL_LF operation.
-- The opener only reserves a candidate execution. Promotion remains separate.
DO $preflight$
DECLARE
  train_id text;
BEGIN
  SELECT min(e.execution_id) INTO train_id
  FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
    AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
    AND e.target_code ~ '^[0-9]{14}_lf_reparador_profile_create_governed_transport_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
  HAVING count(*)=1;
  IF train_id IS NULL OR public.lf_router_downstream_authority_validate_v1(train_id)->>'code'
       IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
  THEN RAISE EXCEPTION 'PROFILE_CREATE_TRANSPORT_TRAIN_AUTHORITY_REQUIRED'; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.lf_decisiones_gov
    WHERE id_decision='DEC-LF-5082-CREATOR-OPERABILITY-001' AND estado_normalizado='VIGENTE'
      AND raw_payload#>>'{creator_operability_contract,asset_routes,PERFIL,repair_create_skill}'='PROFILE_CREATE_APPLY'
      AND raw_payload#>'{creator_operability_contract,operational_authority}'='false'::jsonb
  ) OR NOT EXISTS (
    SELECT 1 FROM public.lf_profile_write_authority_v1
    WHERE profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF'
      AND operation_code='CREACION_PERFIL_LF' AND status='ACTIVE' AND self_update_allowed=false
  ) THEN RAISE EXCEPTION 'PROFILE_CREATE_TRANSPORT_SCOPE_NOT_CURRENT'; END IF;

  IF md5(pg_get_functiondef('public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)'::regprocedure))
       IS DISTINCT FROM 'b9da477274b4d9e3062af8cd901686f3'
     OR md5(pg_get_functiondef('public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure))
       IS DISTINCT FROM '27305b47b6d5d67226e21731f2a036bb'
     OR md5(pg_get_functiondef('public.lf_skill_h_profile_create_propose_v1(jsonb)'::regprocedure))
       IS DISTINCT FROM '9e4180e576998b12cb1db5a2747e95f3'
  THEN RAISE EXCEPTION 'PROFILE_CREATE_TRANSPORT_SOURCE_DRIFT'; END IF;

  PERFORM public.lf_operation_execution_qualification_guard_v1('CREACION_PERFIL_LF',clock_timestamp());
END
$preflight$;

DO $caller_route$
DECLARE
  fn constant regprocedure := 'public.lf_router_governed_caller_route_v1(jsonb,text,text)'::regprocedure;
  baseline text;
  patched text;
  acl aclitem[];
  documentary_route constant text := $old$
  IF v_c.action_code = 'PROFILE_CREATE' THEN
    -- Only an authorized registry row can supply the documentary create lane.$old$;
  native_route constant text := $new$
  IF v_c.action_code='PROFILE_CREATE' AND v_c.caller_code='CALLER-GHA-NATIVE-PROFILE-CREATE-V1' THEN
    IF v_c.caller_method IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1'
       OR v_c.repository IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch'
       OR v_c.workflow_ref IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main'
       OR v_c.asset_type IS DISTINCT FROM 'PERFIL' OR v_c.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF'
       OR v_c.literal_template IS DISTINCT FROM 'Crear perfil {target}'
       OR v_target !~ '^PERFIL-[A-Z0-9-]{1,140}-LF$' OR v_path !~ '^profiles/[a-z0-9][a-z0-9_-]*$'
       OR p_caller->>'native_method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
       OR p_caller->>'run_id' !~ '^[1-9][0-9]{4,19}$'
       OR p_caller#>>'{new_profile_target,target_code}' IS DISTINCT FROM v_target
       OR p_caller#>>'{new_profile_target,root_path}' IS DISTINCT FROM v_path
       OR coalesce(p_caller#>>'{new_profile_target,main_sha}','') !~ '^[0-9a-f]{40}$'
       OR coalesce(p_caller#>>'{new_profile_target,root_tree_sha}','') !~ '^[0-9a-f]{40}$'
       OR coalesce(p_caller#>>'{new_profile_target,profiles_tree_sha}','') !~ '^[0-9a-f]{40}$'
       OR p_caller#>'{new_profile_target,target_absent}' IS DISTINCT FROM 'true'::jsonb
       OR p_caller#>'{new_profile_target,tree_truncated}' IS DISTINCT FROM 'false'::jsonb
       OR p_caller->'production_authorized' IS DISTINCT FROM 'false'::jsonb
       OR p_caller->'runtime_enabled' IS DISTINCT FROM 'false'::jsonb
       OR p_caller->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
    THEN
      RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001',
        'status','BLOCKED','blocking_code','BLOCK_PROFILE_CREATION_NATIVE_DESTINATION_SCOPE',
        'caller_code',v_c.caller_code,'downstream_execution_allowed',false);
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.lf_router_action_registry
      WHERE status='ACTIVE' AND asset_type='PERFIL' AND action_code='PROFILE_CREATE'
        AND operation_code='CREACION_PERFIL_LF' AND write_allowed=true
        AND requires_missing_target=true AND requires_existing_target=false
    ) OR EXISTS (SELECT 1 FROM public.lf_activos WHERE codigo_activo=v_target) THEN
      RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001',
        'status','BLOCKED','blocking_code','BLOCK_PROFILE_CREATION_NATIVE_TARGET_OR_ACTION',
        'caller_code',v_c.caller_code,'downstream_execution_allowed',false);
    END IF;
    v_asset.codigo_activo:=v_target;
    v_asset.tipo_activo:=v_c.asset_type;
  ELSIF v_c.action_code = 'PROFILE_CREATE' THEN
    -- Only an authorized registry row can supply the documentary create lane.$new$;
  documentary_receipt constant text := $old$
  IF v_c.action_code = 'PROFILE_CREATE' THEN
    v_receipt_src := (v_receipt_src::jsonb || jsonb_build_object($old$;
  native_receipt constant text := $new$
  IF v_c.action_code='PROFILE_CREATE' AND v_c.caller_code='CALLER-GHA-NATIVE-PROFILE-CREATE-V1' THEN
    v_receipt_src := (v_receipt_src::jsonb || jsonb_build_object(
      'new_profile_target',p_caller->'new_profile_target','native_method',p_caller->>'native_method',
      'production_authorized',false,'runtime_enabled',false,'promotion_authorized',false))::text;
  ELSIF v_c.action_code = 'PROFILE_CREATE' THEN
    v_receipt_src := (v_receipt_src::jsonb || jsonb_build_object($new$;
BEGIN
  SELECT pg_get_functiondef(fn),proacl INTO STRICT baseline,acl FROM pg_proc WHERE oid=fn;
  IF md5(baseline) IS DISTINCT FROM '7bb0431fa045d82f9afa05622a642012'
     OR length(baseline)-length(replace(baseline,documentary_route,''))<>length(documentary_route)
     OR length(baseline)-length(replace(baseline,documentary_receipt,''))<>length(documentary_receipt)
  THEN RAISE EXCEPTION 'PROFILE_CREATE_TRANSPORT_CALLER_ROUTE_DRIFT'; END IF;
  patched:=replace(replace(baseline,documentary_route,native_route),documentary_receipt,native_receipt);
  EXECUTE patched;
  IF pg_get_functiondef(fn) IS DISTINCT FROM patched
     OR (SELECT proacl FROM pg_proc WHERE oid=fn) IS DISTINCT FROM acl
  THEN RAISE EXCEPTION 'PROFILE_CREATE_TRANSPORT_CALLER_ROUTE_READBACK_FAILED'; END IF;
END
$caller_route$;

CREATE FUNCTION public.lf_skill_o_profile_create_v1(
  p_child text,p_input jsonb,p_parent text,p_run text,p_request_sha text
) RETURNS jsonb
LANGUAGE plpgsql
SET search_path TO 'pg_catalog','public','extensions'
AS $opener$
DECLARE
  parent public.lf_operation_execution%rowtype;
  target text:=p_input->>'target_code';
  root_path text:=p_input->>'target_path';
  trusted jsonb:=p_input->'_trusted';
  proof jsonb:=trusted->'github_target_absence';
  caller jsonb:=trusted->'caller';
  route jsonb;
  reserved jsonb;
  lock_key bigint;
  repairer constant text:='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF';
  repo constant text:='cristhianlujan/claude-persona-lf-patch';
  op constant text:='CREACION_PERFIL_LF';
  caller_method constant text:='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1';
  caller_code constant text:='CALLER-GHA-NATIVE-PROFILE-CREATE-V1';
  workflow constant text:='cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main';
BEGIN
  PERFORM public.lf_skill_h_profile_create_propose_v1(p_input);
  IF EXISTS (
    SELECT 1 FROM jsonb_each(p_input) AS flag(key,value)
    WHERE flag.key IN ('promotion_allowed','promotion_authorized','runtime_enabled','production_authorized')
      AND flag.value IS DISTINCT FROM 'false'::jsonb
  ) THEN RAISE EXCEPTION 'PROFILE_CREATE_CHILD_EFFECT_SCOPE_INVALID'; END IF;
  IF target !~ '^PERFIL-[A-Z0-9-]{1,140}-LF$' OR root_path !~ '^profiles/[a-z0-9][a-z0-9_-]*$'
     OR jsonb_typeof(trusted) IS DISTINCT FROM 'object'
     OR coalesce(trusted->>'main_sha','') !~ '^[0-9a-f]{40}$'
     OR caller->>'method' IS DISTINCT FROM caller_method
     OR caller->>'native_method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
     OR caller->>'repository' IS DISTINCT FROM repo OR caller->>'workflow_ref' IS DISTINCT FROM workflow
     OR coalesce(caller->>'workflow_sha','') !~ '^[0-9a-f]{40}$'
     OR coalesce(caller->>'run_id','') !~ '^[1-9][0-9]{4,19}$'
     OR jsonb_typeof(proof) IS DISTINCT FROM 'object'
     OR proof->>'target_code' IS DISTINCT FROM target OR proof->>'root_path' IS DISTINCT FROM root_path
     OR proof->>'main_sha' IS DISTINCT FROM trusted->>'main_sha'
     OR coalesce(proof->>'root_tree_sha','') !~ '^[0-9a-f]{40}$'
     OR coalesce(proof->>'profiles_tree_sha','') !~ '^[0-9a-f]{40}$'
     OR proof->'target_absent' IS DISTINCT FROM 'true'::jsonb
     OR proof->'tree_truncated' IS DISTINCT FROM 'false'::jsonb
  THEN RAISE EXCEPTION 'PROFILE_CREATE_CHILD_DESTINATION_PROOF_INVALID'; END IF;

  SELECT * INTO parent FROM public.lf_operation_execution
  WHERE execution_id=p_parent AND operation_code='EJECUCION_PERFIL_LF'
    AND target_type='PERFIL' AND target_code=repairer AND status='IN_PROGRESS' FOR UPDATE;
  IF NOT FOUND OR parent.manifest->'read_only' IS DISTINCT FROM 'true'::jsonb
     OR parent.manifest->'no_write' IS DISTINCT FROM 'true'::jsonb
     OR parent.manifest->'governed_repair_write' IS DISTINCT FROM 'false'::jsonb
     OR parent.manifest->'promotion_allowed' IS DISTINCT FROM 'false'::jsonb
     OR parent.manifest#>>'{router_profile_handoff,profile_code}' IS DISTINCT FROM repairer
     OR parent.manifest#>>'{router_profile_handoff,channel}' IS DISTINCT FROM 'PROGRAMACION'
     OR parent.manifest#>>'{router_profile_handoff,business}' IS DISTINCT FROM 'LF'
     OR parent.manifest#>'{router_profile_handoff,router_authorization_receipt,profile_execution_allowed}' IS DISTINCT FROM 'true'::jsonb
     OR parent.manifest#>'{router_profile_handoff,router_authorization_receipt,effect_authority}' IS DISTINCT FROM 'false'::jsonb
  THEN RAISE EXCEPTION 'PROFILE_CREATE_CHILD_PARENT_NOT_AUTHORIZED'; END IF;

  IF parent.request_sha256 IS DISTINCT FROM p_request_sha
     OR coalesce(p_run,'') !~ '^RUN-[A-Z0-9]{16,24}$'
     OR p_child IS DISTINCT FROM 'EXEC-SKILL-'||substr(p_run,5,16)
     OR NOT EXISTS (SELECT 1 FROM public.lf_skill_invocation_v1
       WHERE skill_run_id=p_run AND skill_code='PROFILE_CREATE_APPLY'
         AND parent_execution_id=p_parent AND child_execution_id=p_child
         AND profile_code=repairer AND status='COMPLETED'
         AND input_sha256=encode(extensions.digest(convert_to(p_input::text,'UTF8'),'sha256'),'hex'))
  THEN RAISE EXCEPTION 'PROFILE_CREATE_CHILD_INVOCATION_UNBOUND'; END IF;

  IF NOT EXISTS (SELECT 1 FROM public.lf_profile_write_authority_v1
      WHERE profile_code=repairer AND operation_code=op AND status='ACTIVE' AND self_update_allowed=false)
     OR NOT EXISTS (
       SELECT 1 FROM public.lf_skill_catalog_v1 c JOIN public.lf_skill_selector_policy_v1 p USING(skill_code)
       JOIN public.lf_skill_selection_registry_v1 d USING(skill_code)
       WHERE c.skill_code='PROFILE_CREATE_APPLY' AND c.status='READY' AND c.required_operation=op
         AND c.effect='WRITE_GOVERNED' AND c.handler_fn='lf_skill_h_profile_create_propose_v1'
         AND c.opener_fn='lf_skill_o_profile_create_v1'
         AND c.child_caller=jsonb_build_object('method',caller_method,'repository',repo,'workflow_ref',workflow)
         AND p.profile_code=repairer AND p.required_operation=op AND p.enabled
         AND p.channels=ARRAY['PROGRAMACION'] AND p.allowed_effects=ARRAY['WRITE_GOVERNED']
         AND p.owner_decision_required=false AND p.applicability_contract->>'selection_business'='LF'
         AND d.descriptor_status='CURRENT'
         AND d.source_revision='sha256:'||encode(extensions.digest(convert_to(
           pg_get_functiondef('public.lf_skill_h_profile_create_propose_v1(jsonb)'::regprocedure),'UTF8'),'sha256'),'hex')
     )
  THEN RAISE EXCEPTION 'PROFILE_CREATE_CHILD_CATALOG_AUTHORITY_INVALID'; END IF;

  -- A fresh OIDC run cannot create a second record for the same target.
  FOR lock_key IN SELECT DISTINCT key FROM unnest(ARRAY[
    hashtextextended('LF_PROFILE_CREATE_CODE:'||target,0),
    hashtextextended('LF_PROFILE_CREATE_PATH:'||repo||':'||root_path,0)
  ]) AS keys(key) ORDER BY key
  LOOP PERFORM pg_advisory_xact_lock(lock_key); END LOOP;
  IF EXISTS (SELECT 1 FROM public.lf_activos a
      WHERE upper(a.codigo_activo)=target OR
        (a.archived_at IS NULL AND lower(rtrim(coalesce(a.ruta_esperada,''),'/'))=root_path))
     OR EXISTS (SELECT 1 FROM public.lf_operation_execution e
      WHERE e.operation_code=op AND e.target_type='PERFIL'
        AND (upper(e.target_code)=target OR (e.target_repo=repo AND lower(rtrim(e.target_path,'/'))=root_path))
        AND e.status NOT IN ('ABANDONED','CANCELLED','SUPERSEDED'))
  THEN RAISE EXCEPTION 'PROFILE_CREATE_CHILD_TARGET_RESERVED'; END IF;

  route:=public.lf_router_governed_caller_route_v1(caller||jsonb_build_object(
    'new_profile_target',proof,'production_authorized',false,'runtime_enabled',false,'promotion_authorized',false
  ),target,root_path);
  IF route->>'status' IS DISTINCT FROM 'ROUTER_REDERIVED'
     OR route->>'caller_code' IS DISTINCT FROM caller_code
     OR route#>>'{router_result,status}' IS DISTINCT FROM 'READY_TO_EXECUTE'
     OR route#>>'{router_result,operation_code}' IS DISTINCT FROM op
     OR route#>>'{router_result,action_code}' IS DISTINCT FROM 'PROFILE_CREATE'
     OR route#>>'{semantic_request,positive_target_refs,0}' IS DISTINCT FROM target
     OR coalesce(route->>'semantic_receipt_sha256','') !~ '^[0-9a-f]{64}$'
     OR route->'downstream_execution_allowed' IS DISTINCT FROM 'false'::jsonb
  THEN RAISE EXCEPTION 'PROFILE_CREATE_CHILD_ROUTER_REDERIVATION_DENIED:%',
    coalesce(route->>'blocking_code',route#>>'{router_result,status}','UNKNOWN'); END IF;

  reserved:=public.lf_profile_creation_begin_v1(
    p_child,target,repo,root_path,p_request_sha,'profile-child-v1:'||p_run,p_parent,
    jsonb_build_object(
      'creator_asset','ACT-0045','router','ACT-0001',
      'router_governed_caller_code',caller_code,'router_semantic_receipt_sha256',route->>'semantic_receipt_sha256',
      'profile_handoff',jsonb_build_object('source_execution_id',p_parent,'skill_run_id',p_run,'via','SKILL_INVOKER'),
      'initial_main_revision',trusted->>'main_sha','target_root_path',root_path,'github_target_absence',proof,
      'caller_run_id',caller->>'run_id','caller_workflow_sha',caller->>'workflow_sha',
      'github_write_executed',false,'runtime_write_executed',false,'runtime_enabled',false,
      'production_authorized',false,'promotion_allowed',false,'promotion_authorized',false,'automatic_impact_authorized',false
    )||public.lf_skill_child_caller_manifest_v1('PROFILE_CREATE_APPLY')
  );
  IF reserved->>'execution_id' IS DISTINCT FROM p_child
     OR reserved->>'result' IS DISTINCT FROM 'RESERVED_NEW_EXECUTION'
     OR reserved->>'status' IS DISTINCT FROM 'IN_PROGRESS'
     OR reserved->>'init_step' IS DISTINCT FROM 'RECORDED'
     OR reserved->>'next_step' IS DISTINCT FROM 'router'
     OR NOT EXISTS (SELECT 1 FROM public.lf_operation_execution
       WHERE execution_id=p_child AND operation_code=op AND target_type='PERFIL' AND target_code=target
         AND target_repo=repo AND target_path=root_path AND created_by_execution_id=p_parent
         AND status='IN_PROGRESS' AND manifest->'promotion_authorized'='false'::jsonb)
     OR NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps s
       JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=op AND b.step_id=s.step_id
         AND b.step_order=s.step_order AND b.status='ACTIVE_ENFORCEMENT'
       WHERE s.execution_id=p_child AND s.step_id='init_execution' AND s.status=b.clean_result_value)
  THEN RAISE EXCEPTION 'PROFILE_CREATE_CHILD_RESERVATION_READBACK_FAILED'; END IF;
  RETURN reserved;
END
$opener$;

REVOKE ALL ON FUNCTION public.lf_skill_o_profile_create_v1(text,jsonb,text,text,text)
FROM PUBLIC,anon,authenticated,service_role;

DO $register$
DECLARE
  changed integer;
  repairer constant text:='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF';
  repo constant text:='cristhianlujan/claude-persona-lf-patch';
  native_caller_method constant text:='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1';
  workflow constant text:='cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main';
BEGIN
  IF EXISTS (SELECT 1 FROM public.lf_router_governed_callers g
     WHERE g.caller_code='CALLER-GHA-NATIVE-PROFILE-CREATE-V1' OR g.caller_method=native_caller_method)
  THEN RAISE EXCEPTION 'PROFILE_CREATE_TRANSPORT_CALLER_ALREADY_REGISTERED'; END IF;

  INSERT INTO public.lf_router_governed_callers (
    caller_code,caller_method,repository,workflow_ref,asset_type,action_code,operation_code,literal_template,status,notes
  ) VALUES (
    'CALLER-GHA-NATIVE-PROFILE-CREATE-V1',native_caller_method,repo,workflow,
    'PERFIL','PROFILE_CREATE','CREACION_PERFIL_LF','Crear perfil {target}','ACTIVE',
    'LF #5082: PROGRAMACION/LF, new exact destination, governed child only.'
  );

  UPDATE public.lf_skill_catalog_v1 SET status='READY',opener_fn='lf_skill_o_profile_create_v1',
    description='Abre una creación gobernada de perfil LF para un destino nuevo con fuente verificada.',
    child_caller=jsonb_build_object('method',native_caller_method,'repository',repo,'workflow_ref',workflow)
  WHERE skill_code='PROFILE_CREATE_APPLY' AND status='DRAFT' AND opener_fn IS NULL AND child_caller IS NULL
    AND handler_fn='lf_skill_h_profile_create_propose_v1' AND effect='WRITE_GOVERNED'
    AND required_operation='CREACION_PERFIL_LF';
  GET DIAGNOSTICS changed=ROW_COUNT;
  IF changed<>1 THEN RAISE EXCEPTION 'PROFILE_CREATE_TRANSPORT_CATALOG_PREIMAGE_DRIFT'; END IF;

  UPDATE public.lf_skill_selector_policy_v1 SET channels=ARRAY['PROGRAMACION'],enabled=true,
    applicability_contract=applicability_contract||jsonb_build_object('selection_business','LF')
  WHERE profile_code=repairer AND skill_code='PROFILE_CREATE_APPLY' AND required_operation='CREACION_PERFIL_LF'
    AND enabled=false AND owner_decision_required=false AND allowed_effects=ARRAY['WRITE_GOVERNED']
    AND NOT (applicability_contract ?| ARRAY['selection_business','selection_businesses']);
  GET DIAGNOSTICS changed=ROW_COUNT;
  IF changed<>1 THEN RAISE EXCEPTION 'PROFILE_CREATE_TRANSPORT_POLICY_PREIMAGE_DRIFT'; END IF;

  UPDATE public.lf_skill_selection_registry_v1 SET descriptor=jsonb_build_object(
    'schema_version','LF_SKILL_SELECTION_DESCRIPTOR_V1',
    'description','Abre CREACION_PERFIL_LF para un destino nuevo del Reparador en PROGRAMACION/LF.',
    'selection_evidence',jsonb_build_array(
      jsonb_build_object('kind','SOURCE_CONTRACT','value','CREACION_PERFIL_LF',
        'source_section','gobernanza/contratos/contrato_perfil_lf.yaml'),
      jsonb_build_object('kind','BOUNDARY','value','WRITE_GOVERNED; abre un hijo con vínculo a origen y autoridad; no concede publicación, ejecución de runtime ni promoción',
        'source_section','public.lf_skill_o_profile_create_v1')
    )
  ) WHERE skill_code='PROFILE_CREATE_APPLY' AND descriptor_status='CURRENT'
    AND source_revision='sha256:'||encode(extensions.digest(convert_to(
      pg_get_functiondef('public.lf_skill_h_profile_create_propose_v1(jsonb)'::regprocedure),'UTF8'),'sha256'),'hex');
  GET DIAGNOSTICS changed=ROW_COUNT;
  IF changed<>1 THEN RAISE EXCEPTION 'PROFILE_CREATE_TRANSPORT_DESCRIPTOR_PREIMAGE_DRIFT'; END IF;
END
$register$;
