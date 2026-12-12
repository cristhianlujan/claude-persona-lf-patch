-- Candidate adaptation of existing Router, create lane only; other routes unchanged.
DO $guard$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_router_governed_caller_route_v1(jsonb,text,text)'::regprocedure) IS DISTINCT FROM '653cbcbd9720453c2d051a8014fd91e1' THEN RAISE EXCEPTION 'CREATOR_HOMOLOGATION_PREIMAGE_DRIFT:lf_router_governed_caller_route_v1'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_router_resolve_core_v1(text,text,text,text,text)'::regprocedure) IS DISTINCT FROM 'fdce1871fe7c74fc54297a2b119bef22' THEN RAISE EXCEPTION 'CREATOR_HOMOLOGATION_PREIMAGE_DRIFT:lf_router_resolve_core_v1'; END IF;
END $guard$;
SET check_function_bodies=off;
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

  IF v_c.action_code='PROFILE_CREATE' AND v_c.caller_code='CALLER-GHA-NATIVE-PROFILE-CREATE-V1' THEN
    IF v_c.caller_method IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1'
       OR v_c.repository IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch'
       OR v_c.workflow_ref IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main'
       OR v_c.asset_type IS DISTINCT FROM (SELECT r.applies_to_asset_type FROM public.lf_operation_registry r WHERE r.operation_code=v_c.operation_code) OR v_c.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF'
       OR v_c.literal_template IS DISTINCT FROM 'Crear perfil {target}'
       OR v_target !~ '^PERFIL-[A-Z0-9-]{1,140}-LF$' OR v_path !~ '^profiles/[a-z0-9][a-z0-9_-]*$'
       OR p_caller->>'native_method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
       OR p_caller->>'run_id' !~ '^[1-9][0-9]{4,19}$'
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
      WHERE status='ACTIVE' AND asset_type=v_c.asset_type AND action_code='PROFILE_CREATE'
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
    -- Only an authorized registry row can supply the documentary create lane.
    IF v_c.caller_code IS DISTINCT FROM 'CALLER-GHA-PROCESS-ARCHITECT-CREATE-V1'
       OR v_c.caller_method IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_EXACT_PROFILE_CREATOR_DOCUMENTARY_V1'
       OR v_c.repository IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch'
       OR v_c.workflow_ref IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-customer-profile-creator-governance-caller.yml@refs/heads/main'
       OR v_c.asset_type IS DISTINCT FROM (SELECT r.applies_to_asset_type FROM public.lf_operation_registry r WHERE r.operation_code=v_c.operation_code)
       OR v_c.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF'
       OR v_c.literal_template IS DISTINCT FROM 'Crear perfil {target}'
       OR v_target IS DISTINCT FROM 'PERFIL-PROCESS-ARCHITECT-LF'
       OR v_path IS DISTINCT FROM 'profiles/process_architect'
       OR p_caller->'production_authorized' IS DISTINCT FROM 'false'::jsonb
       OR p_caller->'runtime_enabled' IS DISTINCT FROM 'false'::jsonb
       OR p_caller->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
    THEN
      RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
        'blocking_code','BLOCK_PROFILE_CREATION_DOCUMENTARY_SCOPE','caller_code',v_c.caller_code,'downstream_execution_allowed',false);
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.lf_router_action_registry
       WHERE status = 'ACTIVE' AND asset_type = v_c.asset_type AND action_code = 'PROFILE_CREATE'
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
  IF v_c.action_code='PROFILE_CREATE' AND v_c.caller_code='CALLER-GHA-NATIVE-PROFILE-CREATE-V1' THEN
    v_receipt_src := (v_receipt_src::jsonb || jsonb_build_object(
      'native_method',p_caller->>'native_method',
      'production_authorized',false,'runtime_enabled',false,'promotion_authorized',false))::text;
  ELSIF v_c.action_code = 'PROFILE_CREATE' THEN
    v_receipt_src := (v_receipt_src::jsonb || jsonb_build_object(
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

CREATE OR REPLACE FUNCTION public.lf_router_resolve_core_v1(p_request_text text, p_target_hint text DEFAULT NULL::text, p_action_hint text DEFAULT NULL::text, p_asset_type_hint text DEFAULT NULL::text, p_distribution_mode text DEFAULT 'ROUTER'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  v_req text;
  v_executor_candidates jsonb := '[]'::jsonb;
  v_screen_subjects jsonb := '[]'::jsonb;
  v_screen_subject_count integer := 0;
  v_target_norm text;
  v_action text;
  v_type_hint text;
  v_profile_create_type text;
  v_candidate_code text;
  v_asset public.lf_activos%rowtype;
  v_asset_found boolean := false;
  v_rule public.lf_router_action_registry%rowtype;
  v_operation public.lf_operation_registry%rowtype;
  v_target_operation public.lf_operation_registry%rowtype;
  v_contract_refs jsonb := '[]'::jsonb;
  v_next_step jsonb := null;
  v_policy_refs jsonb := '[]'::jsonb;
  v_adapters jsonb := '[]'::jsonb;
  v_required_policy_count integer := 0;
  v_resolved_policy_count integer := 0;
  v_contract_count integer := 0;
  v_step_count integer := 0;
  v_exact_asset_candidates jsonb := '[]'::jsonb;
  v_exact_asset_count integer := 0;
  v_artifact_discovery jsonb := null;
  v_discovery_count integer := 0;
  v_semantic_resume_internal boolean := false;
begin
  v_semantic_resume_internal := (
    current_user = 'postgres'
    and current_setting('lf.router_semantic_resume_request_sha',true) = encode(extensions.digest(convert_to(coalesce(p_request_text,''),'UTF8'),'sha256'),'hex')
    and lower(coalesce(current_setting('lf.router_semantic_resume_target',true),'')) = lower(btrim(coalesce(p_target_hint,'')))
    and upper(coalesce(current_setting('lf.router_semantic_resume_action',true),'')) = upper(btrim(coalesce(p_action_hint,'')))
    and upper(coalesce(current_setting('lf.router_semantic_resume_asset_type',true),'')) = upper(btrim(coalesce(p_asset_type_hint,'')))
  );
  if btrim(coalesce(p_request_text,''))='' then
    return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_EMPTY_REQUEST','router','ACT-0001');
  end if;

  v_req := regexp_replace(translate(lower(coalesce(p_request_text,'')),'áéíóúüñ','aeiouun'),'[^a-z0-9_\- ]+',' ','g');
  v_req := regexp_replace(v_req,'\s+',' ','g');
  v_target_norm := regexp_replace(translate(lower(coalesce(p_target_hint,'')),'áéíóúüñ','aeiouun'),'[^a-z0-9_\- ]+',' ','g');

  SELECT CASE WHEN count(*)=1 THEN min(a.asset_type) END INTO v_profile_create_type
  FROM public.lf_router_action_registry a JOIN public.lf_operation_registry o
    ON o.operation_code=a.operation_code AND o.applies_to_asset_type=a.asset_type
  WHERE a.action_code='PROFILE_CREATE' AND a.status='ACTIVE' AND a.requires_missing_target
    AND a.requires_existing_target IS FALSE;
  v_type_hint := upper(nullif(btrim(coalesce(p_asset_type_hint,'')),''));
  if v_type_hint is null then
    if v_req ~ '(^| )(perfil|profile)( |$)' and v_req ~ '(^| )(crea|crear|creame|nuevo|nueva)( |$)'
      then v_type_hint:=v_profile_create_type;
    elsif v_req ~ '(^| )(perfil|profile)( |$)' or v_req ~ '(^| )pidele (al|a|el) ' then v_type_hint := 'PERFIL';
    elsif v_req ~ '(^| )skill( |$)' then v_type_hint := 'SKILL';
    elsif v_req ~ '(^| )adapter( |$)' then v_type_hint := 'ADAPTER';
    elsif v_req ~ '(^| )(vincula|vincular|enlaza|enlazar|asocia|asociar|relaciona|relacionar|relacion|link)( |$)' and v_req ~ '(^| )(regla|policy)( |$)' and v_req ~ '(^| )(pantalla|screen)( |$)' then v_type_hint := 'REGLA_PANTALLA_RELATION';
    elsif v_req ~ '(^| )(policy|politica|regla)( |$)' then v_type_hint := 'REGLA';
    elsif v_req ~ '(^| )(estrategia|strategy)( |$)' then v_type_hint := 'STRATEGY';
    elsif v_req ~ '(^| )(doc|documento)( |$)' then v_type_hint := 'DOC';
    end if;
  end if;

  if v_target_norm<>'' then
    if v_type_hint='OPERATION_CODE' then
      select r.* into v_target_operation
      from public.lf_operation_registry r
      where lower(r.operation_code)=lower(btrim(coalesce(p_target_hint,'')))
      order by r.operation_code
      limit 1;
      v_asset_found := found;
      if v_asset_found then v_candidate_code := v_target_operation.operation_code; end if;
    else
      select b.codigo_activo into v_candidate_code
    from public.v_lf_fuente_operativa_busqueda b
    where (v_type_hint is null or b.tipo_activo=v_type_hint)
      and (
        regexp_replace(translate(lower(b.codigo_activo),'áéíóúüñ','aeiouun'),'[^a-z0-9_\- ]+',' ','g')=v_target_norm
        or regexp_replace(translate(lower(b.nombre_canonico),'áéíóúüñ','aeiouun'),'[^a-z0-9_\- ]+',' ','g')=v_target_norm
        or exists (
          select 1 from jsonb_array_elements_text(coalesce(b.aliases,'[]'::jsonb)) al
          where regexp_replace(translate(lower(al),'áéíóúüñ','aeiouun'),'[^a-z0-9_\- ]+',' ','g')=v_target_norm
        )
      )
      order by b.codigo_activo limit 1;
      v_asset_found := found;
    end if;
  else
    -- Match complete registry identities only; never promote token similarity
    -- or keyword scores into a canonical asset identity.
    select coalesce(jsonb_agg(jsonb_build_object(
             'asset_code',x.codigo_activo,'asset_type',x.tipo_activo
           ) order by x.codigo_activo),'[]'::jsonb), count(*)::integer
      into v_exact_asset_candidates,v_exact_asset_count
    from (
      select distinct b.codigo_activo,b.tipo_activo
      from public.v_lf_fuente_operativa_busqueda b
      where (
          (length(btrim(b.codigo_activo))>=6
            and position(
              ' '||btrim(regexp_replace(translate(lower(b.codigo_activo),
                  'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' '
              in ' '||v_req||' ')>0)
          or ((v_type_hint is null or b.tipo_activo=v_type_hint)
              and (length(btrim(b.nombre_canonico))>=8
            and position(
              ' '||btrim(regexp_replace(translate(lower(b.nombre_canonico),
                  'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' '
              in ' '||v_req||' ')>0))
          or ((v_type_hint is null or b.tipo_activo=v_type_hint)
              and exists (
            select 1 from jsonb_array_elements_text(coalesce(b.aliases,'[]'::jsonb)) al
            where length(btrim(al))>=8
              and position(
                ' '||btrim(regexp_replace(translate(lower(al),
                    'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' '
                in ' '||v_req||' ')>0
          ))
        )
    ) x;

    if v_exact_asset_count>1 then
      return jsonb_build_object(
        'router','ACT-0001','source','SUPABASE','status','BLOCKED',
        'asset_type',null,'action_code',null,'operation_code',null,
        'blocking_code','BLOCK_MULTIPLE_EXACT_TARGETS_NEED_SCOPE',
        'subject_binding_state','AMBIGUOUS',
        'subject_candidates',v_exact_asset_candidates,
        'semantic_handoff',public.lf_router_intent_handoff_v1(
          p_request_text,v_exact_asset_candidates,'CANONICAL_ASSET'),
        'semantic_handoff_v2',public.lf_router_intent_handoff_v2(
          p_request_text,v_exact_asset_candidates,'CANONICAL_ASSET'),
        'semantic_gap_code','POSITIVE_NEGATIVE_TARGET_ROLES_UNATTESTED',
        'semantic_resolution_required',true,
        'request_sha256',encode(extensions.digest(
          convert_to(p_request_text,'UTF8'),'sha256'),'hex'),
        'downstream_execution_allowed',false
      );
    elsif v_exact_asset_count=1 then
      v_candidate_code:=v_exact_asset_candidates->0->>'asset_code';
      v_asset_found:=true;
    end if;
  end if;

  if v_asset_found then
    if v_type_hint='OPERATION_CODE' then
      v_asset.codigo_activo := v_target_operation.operation_code;
      v_asset.nombre_canonico := v_target_operation.operation_code;
      v_asset.tipo_activo := 'OPERATION_CODE';
      v_asset.subtipo_activo := v_target_operation.operation_type;
      v_asset.estado_documental := v_target_operation.lifecycle_state_code;
      v_asset.estado_operativo := v_target_operation.status;
      v_asset.version := v_target_operation.version;
    else
      select a.* into v_asset from public.lf_activos a
      where a.codigo_activo=v_candidate_code and a.archived_at is null limit 1;
      if not found then
        return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_MASTER_ASSET_HYDRATION_FAILED','router','ACT-0001','asset_code',v_candidate_code);
      end if;
      v_type_hint := v_asset.tipo_activo;
    end if;
  end if;

  v_action := upper(nullif(btrim(coalesce(p_action_hint,'')),''));
  if v_action is null then
    if v_req ~ '(^| )(consulta|consultar|estado|metadata|existe)( |$)' then v_action:='ASSET_INSPECTION';
    elsif v_type_hint='REGLA_PANTALLA_RELATION' and v_req ~ '(^| )(vincula|vincular|enlaza|enlazar|asocia|asociar|relaciona|relacionar|relacion|link)( |$)' then v_action:='REGLA_PANTALLA_LINK';
    elsif v_type_hint='CAPABILITY'
      and v_asset_found
      and v_asset.codigo_activo='EDGE_FN_INPUT_GOVERNANCE_AGENT_V1'
      and v_req ~ '(^| )(ejecuta|ejecutar|corre|correr|realiza|realizar)( |$)'
      then v_action:='INPUT_GOVERNANCE_EXECUTION';
    elsif v_type_hint='STRATEGY' and v_req ~ '(^| )(ejecuta|ejecutar|corre|correr|continua|continuar|retoma|retomar)( |$)' then v_action:='STRATEGY_EXECUTION';
    elsif v_type_hint='STRATEGY' and v_req ~ '(^| )(cierra|cerrar|cierre|finaliza|finalizar)( |$)' then v_action:='STRATEGY_CLOSE';
    elsif v_type_hint='STRATEGY' and v_req ~ '(^| )(crea|crear|creame|nuevo|nueva)( |$)' then v_action:='STRATEGY_CREATE';
    elsif v_type_hint='STRATEGY' and v_req ~ '(^| )(corrige|corregir|mejora|mejorar|actualiza|actualizar|remedia|remediar|repara|reparar|modifica|modificar)( |$)' then v_action:='STRATEGY_UPDATE';
    elsif v_type_hint=v_profile_create_type and v_req ~ '(^| )(crea|crear|creame|nuevo|nueva)( |$)' and v_req ~ '(^| )(perfil|profile)( |$)' then v_action:='PROFILE_CREATE';
    elsif v_type_hint='PERFIL' and v_req ~ '(^| )(corrige|corregir|mejora|mejorar|actualiza|actualizar|remedia|remediar|repara|reparar|modifica|modificar)( |$)' and v_req ~ '(^| )(perfil|profile)( |$)' then v_action:='PROFILE_UPDATE';
    elsif v_type_hint='PERFIL' and v_asset_found then v_action:='PROFILE_EXECUTION';
    elsif v_req ~ '(^| )(crea|crear|creame|nuevo|nueva)( |$)' then
      if v_type_hint=v_profile_create_type then v_action:='PROFILE_CREATE'; elsif v_type_hint='SKILL' then v_action:='SKILL_CREATE'; elsif v_type_hint='ADAPTER' then v_action:='ADAPTER_CREATE'; elsif v_type_hint='REGLA' then v_action:='REGLA_CREATE'; else v_action:='CREATE'; end if;
    elsif v_req ~ '(^| )(corrige|corregir|mejora|mejorar|actualiza|actualizar|remedia|remediar|repara|reparar|modifica|modificar)( |$)' then
      if v_type_hint='PERFIL' then v_action:='PROFILE_UPDATE'; elsif v_type_hint='SKILL' then v_action:='SKILL_UPDATE'; elsif v_type_hint='ADAPTER' then v_action:='ADAPTER_UPDATE'; elsif v_type_hint='REGLA' then v_action:='REGLA_UPDATE'; else v_action:='UPDATE'; end if;
    else v_action:='ASSET_INSPECTION'; end if;
  end if;

  -- Repository paths are working subjects, never profile/skill executors.
  -- Read only the exact governed checkpoint artifact declarations.
  if nullif(btrim(coalesce(p_target_hint,'')),'') is null
     and p_request_text ~ '[[:alnum:]_.-]+(/[[:alnum:]_.-]+)+[.][[:alnum:]_-]+'
  then
    v_artifact_discovery:=public.lf_router_declared_artifact_candidates_v1(
      p_request_text
    );
    v_discovery_count:=coalesce((v_artifact_discovery->>'match_count')::integer,0);
    return jsonb_build_object(
      'router','ACT-0001','source','SUPABASE','status','BLOCKED',
      'blocking_code',case
        when v_discovery_count=1 then 'BLOCK_ARTIFACT_CONSUMER_UNATTESTED'
        when v_discovery_count>1 then 'BLOCK_MULTIPLE_ARTIFACT_TARGETS'
        else 'BLOCK_EXACT_ARTIFACT_BINDING_UNRESOLVED' end,
      'asset_type',null,'subject_type','REPOSITORY_ARTIFACT',
      'action_code',v_action,'operation_code',null,
      'subject_binding_state',case when v_discovery_count=1 then 'RESOLVED'
        when v_discovery_count>1 then 'AMBIGUOUS' else 'UNRESOLVED' end,
      'subject_candidates',v_artifact_discovery->'matches',
      'semantic_handoff',public.lf_router_intent_handoff_v1(
        p_request_text,v_artifact_discovery->'matches','REPOSITORY_ARTIFACT'),
      'semantic_handoff_v2',public.lf_router_intent_handoff_v2(
        p_request_text,v_artifact_discovery->'matches','REPOSITORY_ARTIFACT'),
      'subject_resolution_source','programacion.engineering_plan_units.action_specs_v1',
      'next_governance_entrypoint',case when v_discovery_count=1 then
        'programacion.fn_engineering_unit_bootstrap_v3' else null end,
      'executor_selection_state','NOT_SELECTED',
      'semantic_gap_code','EXECUTOR_AND_REQUEST_SCOPE_UNATTESTED',
      'semantic_resolution_required',true,
      'request_sha256',encode(extensions.digest(
        convert_to(p_request_text,'UTF8'),'sha256'),'hex'),
      'downstream_execution_allowed',false
    );
  end if;

  -- ACT-0001 target identity is NOT user intent/authorization. The only
  -- reliable path for an explicit mutation target is an independently governed
  -- operation binding. Caller-supplied target/action/type/mode are NOT evidence.
  -- No keyword-based semantic inference or alternate ROUTER mode can bypass.
  if not v_semantic_resume_internal
     and nullif(btrim(coalesce(p_target_hint,'')),'') is not null
     and v_action not in ('ASSET_INSPECTION')
     and v_action in (
       select distinct ar.action_code
       from public.lf_router_action_registry ar
       where ar.requires_existing_target or ar.requires_missing_target
     )
  then
    return jsonb_build_object(
      'router','ACT-0001','source','SUPABASE','status','BLOCKED',
      'blocking_code','BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED',
      'asset_type',null,'action_code',null,'operation_code',null,
      'candidate_asset_type',v_type_hint,
      'candidate_action_code',v_action,
      'subject_binding_state',case when v_asset_found then 'CANDIDATE'
                                   else 'UNRESOLVED' end,
      'subject_candidates',case when v_asset_found then
        jsonb_build_array(jsonb_build_object(
          'asset_code',v_asset.codigo_activo,
          'asset_type',v_asset.tipo_activo))
        else '[]'::jsonb end,
      'semantic_handoff',public.lf_router_intent_handoff_v1(
        p_request_text,case when v_asset_found then
          jsonb_build_array(jsonb_build_object(
            'asset_code',v_asset.codigo_activo,
            'asset_type',v_asset.tipo_activo))
          else '[]'::jsonb end,'CANONICAL_ASSET'),
      'semantic_handoff_v2',public.lf_router_intent_handoff_v2(
        p_request_text,case when v_asset_found then
          jsonb_build_array(jsonb_build_object(
            'asset_code',v_asset.codigo_activo,
            'asset_type',v_asset.tipo_activo))
          else '[]'::jsonb end,'CANONICAL_ASSET')
        || jsonb_build_object(
          'router_action_binding',
          public.lf_router_action_binding_snapshot_v1(p_request_text,v_type_hint,v_action)
        ),
      'semantic_resolution_required',true,
      'semantic_gap_code','EXPLICIT_TARGET_IS_NOT_SCOPE_AUTHORITY',
      'siguiente_paso',jsonb_build_object(
        'tipo','REPETIR_SOLO_CON_TEXTO_LITERAL',
        'llamada_correcta','lf_router_resolve_v1(<texto literal del usuario>)',
        'input_literal',p_request_text,
        'instruccion_es','No envies target, accion ni tipo de activo: el Router no los usa como evidencia. Repite la llamada con SOLO el texto literal del usuario; el Router resuelve la pantalla/activo y el perfil por si mismo y te devuelve el siguiente paso.'),
      'executor_selection_state','NOT_SELECTED',
      'request_sha256',encode(extensions.digest(
        convert_to(p_request_text,'UTF8'),'sha256'),'hex'),
      'downstream_execution_allowed',false
    );
  end if;

  -- Actor-role guard after canonical discovery, before operation resolution.
  -- A screen / subject change does not update a profile, skill or adapter.
  -- Lexical matches are evidence candidates, never execution authority.
  IF nullif(btrim(coalesce(p_target_hint,'')),'') IS NULL
     AND nullif(btrim(coalesce(p_asset_type_hint,'')),'') IS NULL
     AND nullif(btrim(coalesce(p_action_hint,'')),'') IS NULL
     AND (
       v_type_hint IN ('PERFIL','SKILL','ADAPTER')
       OR (
         v_type_hint is null
         and v_req ~ '(^| )(pantalla|screen)( |$)'
       )
     )
     AND v_req ~ '^(por favor )?(cambiar|cambia|modificar|modifica|actualizar|actualiza|corregir|corrige|ajustar|ajusta|editar|edita|reemplazar|reemplaza|renombrar|renombra)( |$)'
     AND NOT v_req ~ '(^| )(perfil|profile|skill|adapter)( |$)'
     AND NOT EXISTS (
       SELECT 1 FROM public.v_lf_fuente_operativa_busqueda b
       WHERE b.codigo_activo=v_asset.codigo_activo
         AND (
           position(' '||btrim(regexp_replace(translate(lower(b.codigo_activo),'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' ' IN ' '||v_req||' ')>0
           OR position(' '||btrim(regexp_replace(translate(lower(b.nombre_canonico),'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' ' IN ' '||v_req||' ')>0
           OR EXISTS (SELECT 1 FROM jsonb_array_elements_text(coalesce(b.aliases,'[]'::jsonb)) al
               WHERE length(btrim(al))>=8
                 AND position(' '||btrim(regexp_replace(translate(lower(al),'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' ' IN ' '||v_req||' ')>0)
         )
     )
  THEN
    SELECT coalesce(jsonb_agg(to_jsonb(c) ORDER BY c.keyword_match_count DESC,c.asset_code),'[]'::jsonb)
      INTO v_executor_candidates
    FROM (
      SELECT b.codigo_activo AS asset_code, b.tipo_activo AS asset_type,
             b.estado_operativo AS operational_status,
             count(DISTINCT kw.keyword) AS keyword_match_count,
             jsonb_agg(DISTINCT kw.keyword) AS matching_keywords
      FROM public.v_lf_fuente_operativa_busqueda b
      CROSS JOIN LATERAL jsonb_array_elements_text(coalesce(b.keywords,'[]'::jsonb)) kw(keyword)
      WHERE b.tipo_activo IN ('PERFIL','SKILL')
        AND length(btrim(kw.keyword))>=3
        AND position(' '||btrim(regexp_replace(translate(lower(kw.keyword),'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' ' IN ' '||v_req||' ')>0
      GROUP BY b.codigo_activo,b.tipo_activo,b.estado_operativo
      ORDER BY count(DISTINCT kw.keyword) DESC,b.codigo_activo
      LIMIT 5
    ) c;
    -- Subject discovery is not executor selection. Match canonical screen
    -- names as complete normalized phrases, not individual lexical keywords.
    SELECT count(*),
           coalesce(jsonb_agg(jsonb_build_object(
             'screen_code',p.codigo,
             'pantalla_id',p.id,
             'screen_name',p.nombre,
             'screen_state',p.estado,
             'module_code',p.module_code
           ) ORDER BY p.codigo),'[]'::jsonb)
      INTO v_screen_subject_count,v_screen_subjects
    FROM lf_ops.pantallas p
    WHERE p.activa
      AND length(btrim(p.nombre))>=8
      AND position(
        ' '||btrim(regexp_replace(
          translate(lower(p.nombre),'áéíóúüñ','aeiouun'),
          '[^a-z0-9_]+',' ','g'
        ))||' '
        IN ' '||v_req||' '
      )>0;

    RETURN jsonb_build_object(
      'router','ACT-0001','source','SUPABASE','status','BLOCKED',
      'blocking_code','BLOCK_EXECUTOR_CAPABILITY_UNATTESTED',
      'asset_type',NULL,'action_code','UPDATE','operation_code',NULL,
      'subject_binding_state',case
        when v_screen_subject_count=1 then 'RESOLVED'
        when v_screen_subject_count>1 then 'AMBIGUOUS'
        else 'UNRESOLVED'
      end,
      'subject_candidates',v_screen_subjects,
      'semantic_handoff',public.lf_router_intent_handoff_v1(
        p_request_text,v_screen_subjects,'CANONICAL_SCREEN'),
      'semantic_handoff_v2',public.lf_router_intent_handoff_v2(
        p_request_text,v_screen_subjects,'CANONICAL_SCREEN'),
      'executor_selection_state','CANDIDATES_ONLY_NOT_AUTHORIZED',
      'executor_candidates',v_executor_candidates,
      'request_sha256',encode(extensions.digest(convert_to(p_request_text,'UTF8'),'sha256'),'hex'),
      'semantic_resolution_required',true,
      'semantic_gap_code','TARGET_VS_EXECUTOR_ROLE_UNATTESTED',
      'siguiente_paso',case
        when v_screen_subject_count=1 and jsonb_array_length(v_executor_candidates)>0 then jsonb_build_object(
          'operation_code','EJECUCION_PERFIL_LF',
          'entrypoint','ROUTER_ONLY',
          'flujo',jsonb_build_array('ACT-0001','EJECUCION_PERFIL_LF',v_executor_candidates->0->>'asset_code'),
          'executor_mode','GPT_NATIVE',
          'read_only',true,
          'no_write',true,
          'profile_source_mode','JIT_BY_REF',
          'input_literal',p_request_text,
          'alcance_permitido',(SELECT coalesce(jsonb_agg(s->>'screen_code'),'[]'::jsonb) FROM jsonb_array_elements(v_screen_subjects) s),
          'nota_es','BLOQUEADO significa que el Router no autoriza efectos; no impide que el perfil trabaje en solo lectura. Abrir esta operacion con la frase literal: el perfil devuelve una propuesta y no escribe. Aplicar el cambio es otra operacion que autoriza el usuario.')
        else null end,
      'downstream_execution_allowed',false
    );
  END IF;

  -- Negative/exclusion expressions are a trigger for independent semantic
  -- resolution, NEVER a classifier or authority to accept/reject a target.
  -- This also applies when callers give explicit typed hints: hints cannot
  -- override the literal user's forbidden scope.
  if not v_semantic_resume_internal
     and v_action <> 'ASSET_INSPECTION'
     and v_req ~ '(^| )(sin|no|excepto|excluye|excluir|excluyendo|excluido|excluida)( |$)'
  then
    return jsonb_build_object(
      'router','ACT-0001','source','SUPABASE','status','BLOCKED',
      'blocking_code','BLOCK_SCOPE_SEMANTICS_UNATTESTED',
      'action_code',v_action,'asset_type',v_type_hint,
      'operation_code',null,
      'subject_binding_state',case when v_asset_found then 'CANDIDATE'
                                   else 'UNRESOLVED' end,
      'subject_candidates',case when v_asset_found then
        jsonb_build_array(jsonb_build_object(
          'asset_code',v_asset.codigo_activo,
          'asset_type',v_asset.tipo_activo))
        else '[]'::jsonb end,
      'semantic_handoff',public.lf_router_intent_handoff_v1(
        p_request_text,case when v_asset_found then
          jsonb_build_array(jsonb_build_object(
            'asset_code',v_asset.codigo_activo,
            'asset_type',v_asset.tipo_activo))
          else '[]'::jsonb end,'CANONICAL_ASSET'),
      'semantic_handoff_v2',public.lf_router_intent_handoff_v2(
        p_request_text,case when v_asset_found then
          jsonb_build_array(jsonb_build_object(
            'asset_code',v_asset.codigo_activo,
            'asset_type',v_asset.tipo_activo))
          else '[]'::jsonb end,'CANONICAL_ASSET'),
      'semantic_resolution_required',true,
      'semantic_gap_code','POSITIVE_NEGATIVE_SCOPE_NOT_BOUND',
      'request_sha256',encode(extensions.digest(
        convert_to(p_request_text,'UTF8'),'sha256'),'hex'),
      'executor_selection_state','NOT_SELECTED',
      'downstream_execution_allowed',false
    );
  end if;

  -- Guard EVERY unstructured mutation before any operation can become READY.
  -- The inferred verb/type is ONLY a candidate; not independent intent or
  -- scope authority. Fully typed callers retain existing downstream gates.
  if v_action <> 'ASSET_INSPECTION'
     and (
       nullif(btrim(coalesce(p_target_hint,'')),'') is null
       or nullif(btrim(coalesce(p_action_hint,'')),'') is null
       or nullif(btrim(coalesce(p_asset_type_hint,'')),'') is null
     )
  then
    return jsonb_build_object(
      'router','ACT-0001','source','SUPABASE','status','BLOCKED',
      'blocking_code','BLOCK_UNSTRUCTURED_MUTATION_INTENT_UNATTESTED',
      'asset_type',null,'action_code',null,'operation_code',null,
      'candidate_asset_type',v_type_hint,
      'candidate_action_code',v_action,
      'subject_binding_state',case when v_asset_found then 'CANDIDATE'
                                   else 'UNRESOLVED' end,
      'subject_candidates',case when v_asset_found then
        jsonb_build_array(jsonb_build_object(
          'asset_code',v_asset.codigo_activo,
          'asset_type',v_asset.tipo_activo))
        else '[]'::jsonb end,
      'semantic_handoff',public.lf_router_intent_handoff_v1(
        p_request_text,
        case when v_asset_found then jsonb_build_array(jsonb_build_object(
          'asset_code',v_asset.codigo_activo,'asset_type',v_asset.tipo_activo))
        else '[]'::jsonb end,
        'CANONICAL_ASSET'),
      'semantic_handoff_v2',public.lf_router_intent_handoff_v2(
        p_request_text,
        case when v_asset_found then jsonb_build_array(jsonb_build_object(
          'asset_code',v_asset.codigo_activo,'asset_type',v_asset.tipo_activo))
        else '[]'::jsonb end,
        'CANONICAL_ASSET'),
      'semantic_gap_code','NATURAL_LANGUAGE_ACTION_SCOPE_NOT_ATTESTED',
      'route_proposal',public.lf_router_route_proposal_v1(p_request_text,v_type_hint,v_action),
      'semantic_resolution_required',true,
      'next_governance_entrypoint','GOVERNED_SEMANTIC_CONSUMER_REQUIRED',
      'request_sha256',encode(extensions.digest(
        convert_to(p_request_text,'UTF8'),'sha256'),'hex'),
      'downstream_execution_allowed',false
    );
  end if;

  if v_action in ('PROFILE_CREATE','SKILL_CREATE','ADAPTER_CREATE','REGLA_CREATE') and v_asset_found and v_target_norm='' then
    if not exists (
      select 1 from public.v_lf_fuente_operativa_busqueda b
      where b.codigo_activo=v_asset.codigo_activo
        and (
          position(regexp_replace(translate(lower(b.codigo_activo),'áéíóúüñ','aeiouun'),'[^a-z0-9_\- ]+',' ','g') in v_req)>0
          or position(regexp_replace(translate(lower(b.nombre_canonico),'áéíóúüñ','aeiouun'),'[^a-z0-9_\- ]+',' ','g') in v_req)>0
          or exists (select 1 from jsonb_array_elements_text(coalesce(b.aliases,'[]'::jsonb)) al where position(regexp_replace(translate(lower(al),'áéíóúüñ','aeiouun'),'[^a-z0-9_\- ]+',' ','g') in v_req)>0)
        )
    ) then v_asset_found := false; end if;
  end if;

  -- ACT-0001 R5: lexical candidate discovery is not identity evidence.
  -- Fail closed for inferred updates and existing-target operations lacking identity
  -- mention. A governed semantic consumer may resolve a gap and resubmit
  -- explicit typed inputs; this SQL never manufactures semantic authority.
  if v_target_norm=''
     and nullif(btrim(coalesce(p_asset_type_hint,'')),'') is null
     and (
       v_action in ('UPDATE','PROFILE_UPDATE','SKILL_UPDATE','ADAPTER_UPDATE',
                    'REGLA_UPDATE','STRATEGY_UPDATE','APP_SHELL_UPDATE',
                    'RUNTIME_UPDATE')
       or (
         v_asset_found and exists (
           select 1 from public.lf_router_action_registry action_route
           where action_route.asset_type=v_type_hint
             and action_route.action_code=v_action
             and action_route.status='ACTIVE'
             and action_route.requires_existing_target
         )
       )
     )
  then
    if not v_asset_found or not exists (
      select 1
      from public.v_lf_fuente_operativa_busqueda b
      where b.codigo_activo=v_asset.codigo_activo
        and (
          position(
            ' '||btrim(regexp_replace(translate(lower(b.codigo_activo),'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' '
            in ' '||v_req||' '
          )>0
          or position(
            ' '||btrim(regexp_replace(translate(lower(b.nombre_canonico),'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' '
            in ' '||v_req||' '
          )>0
          or exists (
            select 1
            from jsonb_array_elements_text(coalesce(b.aliases,'[]'::jsonb)) al
            where length(btrim(regexp_replace(translate(lower(al),'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g')))>=8
              and btrim(regexp_replace(translate(lower(al),'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g')) <> lower(b.tipo_activo)
              and position(
                ' '||btrim(regexp_replace(translate(lower(al),'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' '
                in ' '||v_req||' '
              )>0
          )
        )
    ) then
      return jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_ROUTER_WRITE_TARGET_IDENTITY_UNVERIFIED',
        'router','ACT-0001',
        'asset_type',v_type_hint,
        'action_code',v_action,
        'candidate_asset_code',case when v_asset_found then v_asset.codigo_activo else null end,
        'semantic_gap_code','NON_DERIVABLE_TARGET_IDENTITY',
        'semantic_resolution_required',true,
        'downstream_execution_allowed',false
      );
    end if;
  end if;
  if v_type_hint is null then
    return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_ASSET_TYPE_UNRESOLVED','router','ACT-0001','action_code',v_action,
      'subject_binding_state','UNRESOLVED','subject_candidates',public.lf_router_lexical_candidates_v1(p_request_text),
      'candidate_basis','LEXICAL_TOKEN_OVERLAP_NOT_IDENTITY_NOT_AUTHORITY',
      'semantic_handoff',public.lf_router_intent_handoff_v1(p_request_text,public.lf_router_lexical_candidates_v1(p_request_text),'CANONICAL_ASSET'),
      'semantic_handoff_v2',public.lf_router_intent_handoff_v2(p_request_text,public.lf_router_lexical_candidates_v1(p_request_text),'CANONICAL_ASSET'),
      'semantic_resolution_required',true,
      'semantic_gap_code','ASSET_TYPE_UNRESOLVED_NEEDS_SEMANTIC_RESOLUTION',
      'clarification_policy','AT_MOST_ONE_MATERIAL_QUESTION_ONLY_IF_SEMANTIC_LAYER_CANNOT_INFER',
      'executor_selection_state','NOT_SELECTED',
      'request_sha256',encode(extensions.digest(convert_to(p_request_text,'UTF8'),'sha256'),'hex'),
      'downstream_execution_allowed',false);
  end if;

  select * into v_rule from public.lf_router_action_registry where asset_type=v_type_hint and action_code=v_action and status='ACTIVE';
  if not found then
    return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_OPERATION_NOT_REGISTERED','router','ACT-0001','asset_type',v_type_hint,'action_code',v_action,'asset_code',case when v_asset_found then v_asset.codigo_activo else null end);
  end if;
  if v_rule.requires_existing_target and not v_asset_found then return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_ASSET_NOT_FOUND','router','ACT-0001','asset_type',v_type_hint,'action_code',v_action,
      'subject_binding_state','UNRESOLVED','subject_candidates',public.lf_router_lexical_candidates_v1(p_request_text),
      'candidate_basis','LEXICAL_TOKEN_OVERLAP_NOT_IDENTITY_NOT_AUTHORITY',
      'semantic_handoff',public.lf_router_intent_handoff_v1(p_request_text,public.lf_router_lexical_candidates_v1(p_request_text),'CANONICAL_ASSET'),
      'semantic_handoff_v2',public.lf_router_intent_handoff_v2(p_request_text,public.lf_router_lexical_candidates_v1(p_request_text),'CANONICAL_ASSET'),
      'semantic_resolution_required',true,
      'semantic_gap_code','ASSET_NOT_FOUND_NEEDS_SEMANTIC_RESOLUTION',
      'clarification_policy','AT_MOST_ONE_MATERIAL_QUESTION_ONLY_IF_SEMANTIC_LAYER_CANNOT_INFER',
      'executor_selection_state','NOT_SELECTED',
      'request_sha256',encode(extensions.digest(convert_to(p_request_text,'UTF8'),'sha256'),'hex'),
      'downstream_execution_allowed',false); end if;
  if v_rule.requires_missing_target and v_action='PROFILE_CREATE' AND EXISTS (SELECT FROM public.lf_activos a WHERE upper(a.codigo_activo)=upper(btrim(coalesce(p_target_hint,'')))) THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_TARGET_ALREADY_EXISTS','router','ACT-0001','asset_type',v_type_hint,'action_code',v_action,'downstream_execution_allowed',false);
  end if;
  if v_rule.requires_missing_target and v_asset_found then return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_TARGET_ALREADY_EXISTS','router','ACT-0001','asset_type',v_type_hint,'action_code',v_action,'asset_code',v_asset.codigo_activo); end if;

  if v_rule.operation_resolution='NONE' then
    if v_asset_found then select coalesce(jsonb_agg(to_jsonb(x) order by x.adapter_code),'[]'::jsonb) into v_adapters from public.v_lf_router_adapter_bindings x where x.target_asset_code=v_asset.codigo_activo; end if;
    return jsonb_build_object('status','READY_INSPECTION','router','ACT-0001','source','SUPABASE','discovery_source',case when v_type_hint='OPERATION_CODE' then 'public.lf_operation_registry' else 'public.v_lf_fuente_operativa_busqueda' end,'asset',case when v_asset_found then jsonb_build_object('codigo_activo',v_asset.codigo_activo,'nombre_canonico',v_asset.nombre_canonico,'tipo_activo',v_asset.tipo_activo,'subtipo_activo',v_asset.subtipo_activo,'estado_documental',v_asset.estado_documental,'estado_operativo',v_asset.estado_operativo,'version',v_asset.version) else null end,'asset_type',v_type_hint,'action_code',v_action,'operation_code',null,'adapters',v_adapters,'precedence',jsonb_build_array('OPERATION_CONTRACT','POLICY','ADAPTER','PROFILE','SHELL'));
  end if;

  select * into v_operation from public.lf_operation_registry where operation_code=v_rule.operation_code;
  if not found then return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_OPERATION_REGISTRY_MISSING','router','ACT-0001','operation_code',v_rule.operation_code); end if;
  if v_operation.applies_to_asset_type is not null and v_operation.applies_to_asset_type<>v_type_hint then return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_OPERATION_ASSET_TYPE_MISMATCH','router','ACT-0001','asset_type',v_type_hint,'operation_code',v_operation.operation_code,'applies_to_asset_type',v_operation.applies_to_asset_type); end if;

  if exists (
    select 1 from public.lf_test_requirement_bindings b
    where b.subject_type='OPERATION' and b.subject_code=v_operation.operation_code
      and b.status='ACTIVE' and b.required and b.effective_from<=clock_timestamp()
  ) then
    if v_operation.lifecycle_state_code is distinct from public.lf_lifecycle_action_target_state_v1('OPERATION_LIFECYCLE','PROMOTE_OPERATION') then
      return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_OPERATION_NOT_OPERATIONAL','router','ACT-0001','operation_code',v_operation.operation_code,'operation_lifecycle_state',v_operation.lifecycle_state_code);
    end if;
    if v_operation.operation_code<>'EJECUCION_ESTRATEGIA_LF'
       and not public.lf_qualification_current_v1('OPERATION',v_operation.operation_code,public.lf_operation_revision_sha256_v1(v_operation.operation_code)) then
      return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_OPERATION_QUALIFICATION_REQUIRED','router','ACT-0001','operation_code',v_operation.operation_code,'operation_revision_sha256',public.lf_operation_revision_sha256_v1(v_operation.operation_code));
    end if;
  end if;

  -- Strategy26 G-A: the profile asset itself must be runtime-authorized before
  -- EJECUCION_PERFIL_LF can proceed. Runtime capability is not authority.
  if v_operation.operation_code = 'EJECUCION_PERFIL_LF' and v_asset_found then
    if nullif(btrim(coalesce(v_asset.runtime_estado, '')), '') is null
       or nullif(btrim(coalesce(v_asset.estado_operativo, '')), '') is null
       or nullif(btrim(coalesce(v_asset.estado_documental, '')), '') is null then
      return jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_PROFILE_STATE_INCOMPLETE',
        'router','ACT-0001',
        'source','SUPABASE',
        'asset_type',v_type_hint,
        'action_code',v_action,
        'operation_code',v_operation.operation_code,
        'asset_code',v_asset.codigo_activo,
        'downstream_execution_allowed',false
      );
    end if;

    -- runtime_estado is executor-mode compatibility, not lifecycle authority.
    -- Mode-specific admission is enforced by lf_profile_execution_begin_v1.
    if upper(v_asset.estado_operativo) in ('BLOQUEADO','ELIMINADO')
       or upper(v_asset.estado_documental) = 'ELIMINADO' then
      return jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_PROFILE_RUNTIME_STATE_NOT_AUTHORIZED',
        'router','ACT-0001',
        'source','SUPABASE',
        'asset_type',v_type_hint,
        'action_code',v_action,
        'operation_code',v_operation.operation_code,
        'asset_code',v_asset.codigo_activo,
        'profile_state',jsonb_build_object(
          'estado_documental',v_asset.estado_documental,
          'estado_operativo',v_asset.estado_operativo,
          'runtime_estado',v_asset.runtime_estado,
          'impacto_automatico',v_asset.impacto_automatico
        ),
        'downstream_execution_allowed',false
      );
    end if;
  end if;

  select count(*), coalesce(jsonb_agg(jsonb_build_array(c.contract_code,c.contract_sha) order by c.contract_code),'[]'::jsonb)
    into v_contract_count,v_contract_refs
  from public.lf_operation_contracts c
  where c.operation_code=v_operation.operation_code and c.status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO');
  if v_contract_count=0 then return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_ACTIVE_CONTRACT_MISSING','router','ACT-0001','operation_code',v_operation.operation_code); end if;

  select count(*) into v_step_count from public.lf_operation_step_contracts s
  where s.operation_code=v_operation.operation_code and s.status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO');
  if v_step_count=0 then return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_ACTIVE_STEPS_MISSING','router','ACT-0001','operation_code',v_operation.operation_code); end if;

  select jsonb_build_object(
      'step_id',s.step_id,'execution_order',s.execution_order,'contract_code',s.contract_code,
      'blocking_code',s.blocking_code,'status',s.status,'resolver_ref',s.resolver_ref,
      'required_evidence_keys',s.required_evidence_keys,'next_if_pass',s.next_if_pass,'next_if_blocked',s.next_if_blocked
    ) into v_next_step
  from public.lf_operation_step_contracts s
  where s.operation_code=v_operation.operation_code and s.status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')
  order by coalesce(s.execution_order,s.step_order),s.step_id limit 1;

  select count(*) filter (where p.required) into v_required_policy_count
  from public.v_lf_operation_policy_snapshot p
  where p.operation_code=v_operation.operation_code
    and (p_distribution_mode is null or p_distribution_mode=any(p.distribution_modes));

  select count(*) filter (where p.required and p.policy_sha is not null) into v_resolved_policy_count
  from public.v_lf_operation_policy_snapshot p
  where p.operation_code=v_operation.operation_code
    and (p_distribution_mode is null or p_distribution_mode=any(p.distribution_modes));
  if v_required_policy_count>v_resolved_policy_count then
    return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_REQUIRED_POLICY_MISSING','router','ACT-0001','operation_code',v_operation.operation_code,'required_policy_count',v_required_policy_count,'resolved_policy_count',v_resolved_policy_count);
  end if;

  select coalesce(jsonb_agg(jsonb_build_array(p.policy_code,p.policy_version,p.policy_sha) order by p.policy_role,p.policy_code),'[]'::jsonb) into v_policy_refs
  from public.v_lf_operation_policy_snapshot p
  where p.operation_code=v_operation.operation_code and (p_distribution_mode is null or p_distribution_mode=any(p.distribution_modes));

  if v_asset_found then select coalesce(jsonb_agg(to_jsonb(x) order by x.adapter_code),'[]'::jsonb) into v_adapters from public.v_lf_router_adapter_bindings x where x.target_asset_code=v_asset.codigo_activo; end if;

  if exists (select 1 from jsonb_array_elements(v_adapters) e(value) left join public.v_lf_fuente_operativa f on f.codigo_activo=e.value->>'adapter_code' where lower(coalesce(e.value#>>'{adapter_metadata,router_discoverable}','false'))='true' and (lower(coalesce(e.value#>>'{adapter_metadata,runtime_enabled}','false'))<>'true' or f.codigo_activo is null or upper(coalesce(f.runtime_estado,''))='NO_HABILITADO')) then
    return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_ADAPTER_RUNTIME_NOT_AUTHORIZED','router','ACT-0001','source','SUPABASE','asset_type',v_type_hint,'action_code',v_action,'operation_code',v_operation.operation_code,'adapters',v_adapters,'adapter_runtime_authority_source','public.v_lf_fuente_operativa','downstream_execution_allowed',false);
  end if;

  -- IG is a selected READ_ONLY skill of the profile, never a Router branch.

  return jsonb_build_object(
    'status','READY_TO_EXECUTE','router','ACT-0001','source','SUPABASE','discovery_source',case when v_type_hint='OPERATION_CODE' then 'public.lf_operation_registry' else 'public.v_lf_fuente_operativa_busqueda' end,
    'asset',case when v_asset_found then jsonb_build_object('codigo_activo',v_asset.codigo_activo,'nombre_canonico',v_asset.nombre_canonico,'tipo_activo',v_asset.tipo_activo,'subtipo_activo',v_asset.subtipo_activo,'estado_documental',v_asset.estado_documental,'estado_operativo',v_asset.estado_operativo,'version',v_asset.version) else null end,
    'asset_type',v_type_hint,'action_code',v_action,'operation_code',v_operation.operation_code,
    'operation_status',v_operation.status,'operation_lifecycle_state',v_operation.lifecycle_state_code,'operation_applies_to_asset_type',v_operation.applies_to_asset_type,
    'contract_count',v_contract_count,'contract_refs',v_contract_refs,
    'step_count',v_step_count,'next_step',v_next_step,'next_step_ref',v_operation.operation_code||'/'||(v_next_step->>'step_id'),
    'required_policy_count',v_required_policy_count,'resolved_policy_count',v_resolved_policy_count,'policy_refs',v_policy_refs,
    'policy_stale_guard','public.lf_operation_policy_snapshot_guard_v1','adapters',v_adapters,
    'precedence',jsonb_build_array('OPERATION_CONTRACT','POLICY','ADAPTER','PROFILE','SHELL'),
    'composition_order',jsonb_build_array('SHELL','PROFILE','ADAPTER','POLICY_AND_CONTRACT_GATES'),
    'downstream_execution_allowed',true
  );
end;
$function$;

RESET check_function_bodies;
