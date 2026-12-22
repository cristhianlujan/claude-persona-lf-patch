-- Owner authorized 2026-12-21: SALY OPERACIONES profile investigation only.
-- Successor of 20261119221000_lf_router_saly_producto_readonly_v1.
-- Preserve LF, SALY PRODUCTO, SALY PROGRAMACION denial, grants and effect gates.
-- No business DML, no new dispatch, no web. Apply exclusively through Merge Train.
BEGIN;

DO $saly_operations$
DECLARE
  d text; acl_before aclitem[]; owner_before oid;
  stage jsonb; route jsonb; before_routes jsonb; after_routes jsonb;
  ctx jsonb; draft jsonb; result jsonb; handoff jsonb; checked jsonb;
  selected constant text := 'PERFIL-PROCESS-ARCHITECT-LF';
  phrase constant text := 'Prueba estructural SALY de consolidación de flujos y reglas de carga masiva, solo lectura, sin efectos.';
BEGIN
  IF (SELECT count(*) FROM public.lf_router_business_catalog_v1
      WHERE business_code IN ('LF','SALY') AND status='ENABLED') <> 2 THEN
    RAISE EXCEPTION 'SALY_OPS_CATALOG_DRIFT';
  END IF;
  stage:=jsonb_build_object(
    'schema_version','LF_ROUTER_STAGE1_V2','texto_original',phrase,
    'es_operacion',true,'ambiguo',false,'respuesta_directa',false,
    'sujeto','Carga masiva B2B SALY','accion','Consolidar flujos funcionales y comprobar reglas sin efectos',
    'alcance',jsonb_build_object('target_type','MODULE','target_hint','Carga masiva B2B SALY','resolution_status','UNRESOLVED'),
    'canal_candidato','OPERACIONES','razon_seleccion','Revisión funcional del proceso, sin efecto operativo.',
    'formas_busqueda',jsonb_build_array('carga masiva','autorizaciones','procesamiento'),
    'alternativas','[]'::jsonb,'correcciones','[]'::jsonb,'negocios_afectados','[]'::jsonb,
    'negocio_codigo','SALY','downstream_execution_allowed',false);
  route:=public.lf_router_route_v1(stage,'{}'::jsonb,false);
  IF route->>'paso' IS DISTINCT FROM 'NEGOCIO_NO_HABILITADO' THEN
    RAISE EXCEPTION 'SALY_OPS_ROUTE_PREIMAGE_DRIFT:%',route->>'paso';
  END IF;
  SELECT jsonb_agg(jsonb_build_object('business',biz,'channel',channel,'paso',x->>'paso',
     'downstream',x->>'downstream_execution_allowed','candidates',x->'profile_selection_candidate_count') ORDER BY biz,channel)
    INTO before_routes FROM (VALUES ('SALY','PRODUCTO'),('SALY','PROGRAMACION'),('LF','PRODUCTO'),('LF','PROGRAMACION'),('LF','OPERACIONES')) AS cases(biz,channel)
    CROSS JOIN LATERAL (SELECT public.lf_router_route_v1(stage||jsonb_build_object('negocio_codigo',biz,'canal_candidato',channel),'{}'::jsonb,false) x) z;

  -- Exact live source guards; every change is a unique replacement. All other branches,
  -- signature, owner and ACL remain identical; a failed assertion rolls back everything.
  -- public.lf_router_route_v1(jsonb,jsonb,boolean)
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid=to_regprocedure('public.lf_router_route_v1(jsonb,jsonb,boolean)')) IS DISTINCT FROM '76f31b723ceafce4ffcae57018b69b205076696677c6cfad390e7dbc70ea8fc6' THEN
    RAISE EXCEPTION 'SALY_OPS_PREDECESSOR_DRIFT:public.lf_router_route_v1(jsonb,jsonb,boolean)';
  END IF;
  SELECT proacl,proowner INTO acl_before,owner_before FROM pg_proc WHERE oid='public.lf_router_route_v1(jsonb,jsonb,boolean)'::regprocedure;
  d:=pg_get_functiondef('public.lf_router_route_v1(jsonb,jsonb,boolean)'::regprocedure);
  IF (length(d)-length(replace(d,$old_0_0$v_business='SALY' AND v_channel<>'PRODUCTO'$old_0_0$,''))) IS DISTINCT FROM length($old_0_0$v_business='SALY' AND v_channel<>'PRODUCTO'$old_0_0$) THEN
    RAISE EXCEPTION 'SALY_OPS_ANCHOR_DRIFT:1:1'; END IF;
  d:=replace(d,$old_0_0$v_business='SALY' AND v_channel<>'PRODUCTO'$old_0_0$,$new_0_0$v_business='SALY' AND v_channel NOT IN ('PRODUCTO','OPERACIONES')$new_0_0$);
  EXECUTE d;
  IF pg_get_functiondef('public.lf_router_route_v1(jsonb,jsonb,boolean)'::regprocedure) IS DISTINCT FROM d
     OR (SELECT proacl FROM pg_proc WHERE oid='public.lf_router_route_v1(jsonb,jsonb,boolean)'::regprocedure) IS DISTINCT FROM acl_before
     OR (SELECT proowner FROM pg_proc WHERE oid='public.lf_router_route_v1(jsonb,jsonb,boolean)'::regprocedure) IS DISTINCT FROM owner_before THEN
    RAISE EXCEPTION 'SALY_OPS_FUNCTION_READBACK_DRIFT:1'; END IF;

  -- public.lf_router_profile_after_selection_raw_v1(jsonb,text)
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid=to_regprocedure('public.lf_router_profile_after_selection_raw_v1(jsonb,text)')) IS DISTINCT FROM '1701bb07b8788eb71043c1cbb757bd37bfabae4a36625d34aa191890d5eb23ae' THEN
    RAISE EXCEPTION 'SALY_OPS_PREDECESSOR_DRIFT:public.lf_router_profile_after_selection_raw_v1(jsonb,text)';
  END IF;
  SELECT proacl,proowner INTO acl_before,owner_before FROM pg_proc WHERE oid='public.lf_router_profile_after_selection_raw_v1(jsonb,text)'::regprocedure;
  d:=pg_get_functiondef('public.lf_router_profile_after_selection_raw_v1(jsonb,text)'::regprocedure);
  IF (length(d)-length(replace(d,$old_1_0$p_stage1->>'negocio_codigo'='SALY' AND v_channel='PRODUCTO'$old_1_0$,''))) IS DISTINCT FROM length($old_1_0$p_stage1->>'negocio_codigo'='SALY' AND v_channel='PRODUCTO'$old_1_0$) THEN
    RAISE EXCEPTION 'SALY_OPS_ANCHOR_DRIFT:2:1'; END IF;
  d:=replace(d,$old_1_0$p_stage1->>'negocio_codigo'='SALY' AND v_channel='PRODUCTO'$old_1_0$,$new_1_0$p_stage1->>'negocio_codigo'='SALY' AND v_channel IN ('PRODUCTO','OPERACIONES')$new_1_0$);
  EXECUTE d;
  IF pg_get_functiondef('public.lf_router_profile_after_selection_raw_v1(jsonb,text)'::regprocedure) IS DISTINCT FROM d
     OR (SELECT proacl FROM pg_proc WHERE oid='public.lf_router_profile_after_selection_raw_v1(jsonb,text)'::regprocedure) IS DISTINCT FROM acl_before
     OR (SELECT proowner FROM pg_proc WHERE oid='public.lf_router_profile_after_selection_raw_v1(jsonb,text)'::regprocedure) IS DISTINCT FROM owner_before THEN
    RAISE EXCEPTION 'SALY_OPS_FUNCTION_READBACK_DRIFT:2'; END IF;

  -- public.lf_router_profile_after_selection_v1(jsonb,jsonb)
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid=to_regprocedure('public.lf_router_profile_after_selection_v1(jsonb,jsonb)')) IS DISTINCT FROM '7f191d5c6a19cb6ea37ccf616e2f14c6a1154931aeb170caf8ead0d24ff72f4b' THEN
    RAISE EXCEPTION 'SALY_OPS_PREDECESSOR_DRIFT:public.lf_router_profile_after_selection_v1(jsonb,jsonb)';
  END IF;
  SELECT proacl,proowner INTO acl_before,owner_before FROM pg_proc WHERE oid='public.lf_router_profile_after_selection_v1(jsonb,jsonb)'::regprocedure;
  d:=pg_get_functiondef('public.lf_router_profile_after_selection_v1(jsonb,jsonb)'::regprocedure);
  IF (length(d)-length(replace(d,$old_2_0$p_stage1->>'negocio_codigo'='SALY' AND v_channel='PRODUCTO'$old_2_0$,''))) IS DISTINCT FROM length($old_2_0$p_stage1->>'negocio_codigo'='SALY' AND v_channel='PRODUCTO'$old_2_0$) THEN
    RAISE EXCEPTION 'SALY_OPS_ANCHOR_DRIFT:3:1'; END IF;
  d:=replace(d,$old_2_0$p_stage1->>'negocio_codigo'='SALY' AND v_channel='PRODUCTO'$old_2_0$,$new_2_0$p_stage1->>'negocio_codigo'='SALY' AND v_channel IN ('PRODUCTO','OPERACIONES')$new_2_0$);
  EXECUTE d;
  IF pg_get_functiondef('public.lf_router_profile_after_selection_v1(jsonb,jsonb)'::regprocedure) IS DISTINCT FROM d
     OR (SELECT proacl FROM pg_proc WHERE oid='public.lf_router_profile_after_selection_v1(jsonb,jsonb)'::regprocedure) IS DISTINCT FROM acl_before
     OR (SELECT proowner FROM pg_proc WHERE oid='public.lf_router_profile_after_selection_v1(jsonb,jsonb)'::regprocedure) IS DISTINCT FROM owner_before THEN
    RAISE EXCEPTION 'SALY_OPS_FUNCTION_READBACK_DRIFT:3'; END IF;

  -- public.lf_router_profile_execution_handoff_v1(jsonb,jsonb,text,text,jsonb)
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid=to_regprocedure('public.lf_router_profile_execution_handoff_v1(jsonb,jsonb,text,text,jsonb)')) IS DISTINCT FROM 'c1fda9f67d34a84b4d9902b7cb0e97912711c6e87a29b2bd130a1a74fad973e0' THEN
    RAISE EXCEPTION 'SALY_OPS_PREDECESSOR_DRIFT:public.lf_router_profile_execution_handoff_v1(jsonb,jsonb,text,text,jsonb)';
  END IF;
  SELECT proacl,proowner INTO acl_before,owner_before FROM pg_proc WHERE oid='public.lf_router_profile_execution_handoff_v1(jsonb,jsonb,text,text,jsonb)'::regprocedure;
  d:=pg_get_functiondef('public.lf_router_profile_execution_handoff_v1(jsonb,jsonb,text,text,jsonb)'::regprocedure);
  IF (length(d)-length(replace(d,$old_3_0$upper(coalesce(p_channel,''))='PRODUCTO'$old_3_0$,''))) IS DISTINCT FROM length($old_3_0$upper(coalesce(p_channel,''))='PRODUCTO'$old_3_0$) THEN
    RAISE EXCEPTION 'SALY_OPS_ANCHOR_DRIFT:4:1'; END IF;
  d:=replace(d,$old_3_0$upper(coalesce(p_channel,''))='PRODUCTO'$old_3_0$,$new_3_0$upper(coalesce(p_channel,'')) IN ('PRODUCTO','OPERACIONES')$new_3_0$);
  IF (length(d)-length(replace(d,$old_3_1$AND v_task_intent='REPAIR_MISSING_PRODUCT_STRUCTURE';$old_3_1$,''))) IS DISTINCT FROM length($old_3_1$AND v_task_intent='REPAIR_MISSING_PRODUCT_STRUCTURE';$old_3_1$) THEN
    RAISE EXCEPTION 'SALY_OPS_ANCHOR_DRIFT:4:2'; END IF;
  d:=replace(d,$old_3_1$AND v_task_intent='REPAIR_MISSING_PRODUCT_STRUCTURE';$old_3_1$,$new_3_1$AND v_task_intent='REPAIR_MISSING_PRODUCT_STRUCTURE'
    AND NOT (upper(coalesce(p_business,''))='SALY' AND upper(coalesce(p_channel,''))='OPERACIONES');$new_3_1$);
  EXECUTE d;
  IF pg_get_functiondef('public.lf_router_profile_execution_handoff_v1(jsonb,jsonb,text,text,jsonb)'::regprocedure) IS DISTINCT FROM d
     OR (SELECT proacl FROM pg_proc WHERE oid='public.lf_router_profile_execution_handoff_v1(jsonb,jsonb,text,text,jsonb)'::regprocedure) IS DISTINCT FROM acl_before
     OR (SELECT proowner FROM pg_proc WHERE oid='public.lf_router_profile_execution_handoff_v1(jsonb,jsonb,text,text,jsonb)'::regprocedure) IS DISTINCT FROM owner_before THEN
    RAISE EXCEPTION 'SALY_OPS_FUNCTION_READBACK_DRIFT:4'; END IF;

  -- public.lf_router_profile_execution_handoff_validate_v1(jsonb,text,text)
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid=to_regprocedure('public.lf_router_profile_execution_handoff_validate_v1(jsonb,text,text)')) IS DISTINCT FROM '9858b15887dc491924730a81ad3788e7c2e8100138657bb5efc45ba5f2f7dfa2' THEN
    RAISE EXCEPTION 'SALY_OPS_PREDECESSOR_DRIFT:public.lf_router_profile_execution_handoff_validate_v1(jsonb,text,text)';
  END IF;
  SELECT proacl,proowner INTO acl_before,owner_before FROM pg_proc WHERE oid='public.lf_router_profile_execution_handoff_validate_v1(jsonb,text,text)'::regprocedure;
  d:=pg_get_functiondef('public.lf_router_profile_execution_handoff_validate_v1(jsonb,text,text)'::regprocedure);
  IF (length(d)-length(replace(d,$old_4_0$p_handoff->>'channel'='PRODUCTO'$old_4_0$,''))) IS DISTINCT FROM length($old_4_0$p_handoff->>'channel'='PRODUCTO'$old_4_0$) THEN
    RAISE EXCEPTION 'SALY_OPS_ANCHOR_DRIFT:5:1'; END IF;
  d:=replace(d,$old_4_0$p_handoff->>'channel'='PRODUCTO'$old_4_0$,$new_4_0$p_handoff->>'channel' IN ('PRODUCTO','OPERACIONES')$new_4_0$);
  IF (length(d)-length(replace(d,$old_4_1$AND v_task_intent='REPAIR_MISSING_PRODUCT_STRUCTURE';$old_4_1$,''))) IS DISTINCT FROM length($old_4_1$AND v_task_intent='REPAIR_MISSING_PRODUCT_STRUCTURE';$old_4_1$) THEN
    RAISE EXCEPTION 'SALY_OPS_ANCHOR_DRIFT:5:2'; END IF;
  d:=replace(d,$old_4_1$AND v_task_intent='REPAIR_MISSING_PRODUCT_STRUCTURE';$old_4_1$,$new_4_1$AND v_task_intent='REPAIR_MISSING_PRODUCT_STRUCTURE'
    AND NOT (p_handoff->>'business'='SALY' AND p_handoff->>'channel'='OPERACIONES');$new_4_1$);
  EXECUTE d;
  IF pg_get_functiondef('public.lf_router_profile_execution_handoff_validate_v1(jsonb,text,text)'::regprocedure) IS DISTINCT FROM d
     OR (SELECT proacl FROM pg_proc WHERE oid='public.lf_router_profile_execution_handoff_validate_v1(jsonb,text,text)'::regprocedure) IS DISTINCT FROM acl_before
     OR (SELECT proowner FROM pg_proc WHERE oid='public.lf_router_profile_execution_handoff_validate_v1(jsonb,text,text)'::regprocedure) IS DISTINCT FROM owner_before THEN
    RAISE EXCEPTION 'SALY_OPS_FUNCTION_READBACK_DRIFT:5'; END IF;

  SELECT jsonb_agg(jsonb_build_object('business',biz,'channel',channel,'paso',x->>'paso',
     'downstream',x->>'downstream_execution_allowed','candidates',x->'profile_selection_candidate_count') ORDER BY biz,channel)
    INTO after_routes FROM (VALUES ('SALY','PRODUCTO'),('SALY','PROGRAMACION'),('LF','PRODUCTO'),('LF','PROGRAMACION'),('LF','OPERACIONES')) AS cases(biz,channel)
    CROSS JOIN LATERAL (SELECT public.lf_router_route_v1(stage||jsonb_build_object('negocio_codigo',biz,'canal_candidato',channel),'{}'::jsonb,false) x) z;
  IF after_routes IS DISTINCT FROM before_routes THEN
    RAISE EXCEPTION 'SALY_OPS_OTHER_ROUTE_REGRESSION:%',after_routes;
  END IF;
  route:=public.lf_router_route_v1(stage,'{}'::jsonb,false);
  IF route->>'paso' IS DISTINCT FROM 'OPERACIONES_PROFILE_SELECTION_REQUIRED'
     OR route->>'downstream_execution_allowed' IS DISTINCT FROM 'false'
     OR route#>>'{channel_precondition,required_before_channel_effect}' IS DISTINCT FROM 'true'
     OR route#>>'{channel_precondition,actor_scope_authorization_required}' IS DISTINCT FROM 'true'
     OR route#>>'{channel_precondition,capability_status_required}' IS DISTINCT FROM 'ACTIVE'
     OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(route#>'{profile_selection_request,candidate_profiles}') p
         WHERE p->>'profile_code'=selected AND p->>'descriptor_status'='CURRENT') THEN
    RAISE EXCEPTION 'SALY_OPS_READONLY_ROUTE_FAILED:%',route->>'paso';
  END IF;
  -- Structural fixture only. A fixed fixture selection tests the real contracts;
  -- never registers a profile run, model output, judge verdict, or business effect.
  SELECT jsonb_build_object('decision','SELECTED','selected_profile_code',selected,
      'reason','Fixture estructural: modelar flujos, decisiones y excepciones del proceso.',
      'evidence_refs',jsonb_agg(jsonb_build_object('profile_code',p->>'profile_code',
        'kind',p#>>'{descriptor,selection_evidence,0,kind}',
        'source_section',p#>>'{descriptor,selection_evidence,0,source_section}')),
      'ambiguous_profile_codes','[]'::jsonb,'material_ambiguities','[]'::jsonb,
      'recommended_channel','OPERACIONES','channel_reason','Fixture de evaluación funcional sin efectos.',
      'candidate_evaluations',jsonb_agg(jsonb_build_object('profile_code',p->>'profile_code','fit',
        CASE WHEN p->>'profile_code'=selected THEN 'MATCH' ELSE 'NO_MATCH' END,
        'reason','Fixture estructural para verificar transporte y guardas, no juicio cognitivo.')))
    INTO draft FROM jsonb_array_elements(route#>'{profile_selection_request,candidate_profiles}') p;
  result:=public.lf_router_profile_after_selection_raw_v1(stage,draft::text);
  IF result->>'status' IS DISTINCT FROM 'READY_FOR_GATE2' THEN
    RAISE EXCEPTION 'SALY_OPS_RAW_GATE2_FAILED:%',result->>'blocking_code';
  END IF;
  ctx:=public.lf_router_pipeline_context_stage1_submit_v2(public.lf_router_pipeline_context_begin_v2(phrase)->>'context_token',stage);
  IF ctx->>'status' IS DISTINCT FROM 'NEXT_TRANSITION_READY' OR ctx->>'next_step' IS DISTINCT FROM 'profile_semantic_selection' THEN
    RAISE EXCEPTION 'SALY_OPS_CONTEXT_STAGE1_FAILED:%',ctx->>'status'; END IF;
  result:=public.lf_router_pipeline_context_profile_semantic_submit_v2(ctx->>'context_token',draft::text);
  IF result->>'status' IS DISTINCT FROM 'GATE2_DERIVED_PENDING_GOVERNED_ADMISSION'
     OR result->>'effect_authority' IS DISTINCT FROM 'false' THEN
    RAISE EXCEPTION 'SALY_OPS_CONTEXT_GATE2_FAILED:%:%',result->>'status',result->>'blocking_code';
  END IF;
  handoff:=public.lf_router_profile_execution_handoff_v1(result#>'{after_selection_result,gate2_request}',
    result#>'{gate2_derivation,gate2_result}','OPERACIONES','SALY',stage->'alcance');
  IF handoff->>'status' IS DISTINCT FROM 'READY' OR handoff#>>'{handoff,effect_authority}' IS DISTINCT FROM 'false'
     OR handoff->>'governed_repair_write_allowed' IS DISTINCT FROM 'false' OR handoff#>'{handoff,repair_execution_authority}' IS DISTINCT FROM 'null'::jsonb THEN
    RAISE EXCEPTION 'SALY_OPS_HANDOFF_FAILED:%',handoff->>'blocking_code';
  END IF;
  checked:=public.lf_router_profile_execution_handoff_validate_v1(handoff->'handoff',phrase,selected);
  IF checked->>'valid' IS DISTINCT FROM 'true' OR checked->>'governed_repair_write_allowed' IS DISTINCT FROM 'false'
     OR checked->>'promotion_allowed' IS DISTINCT FROM 'false' THEN
    RAISE EXCEPTION 'SALY_OPS_HANDOFF_VALIDATE_FAILED:%',checked->>'code';
  END IF;
  checked:=public.lf_router_profile_execution_handoff_validate_v1((handoff->'handoff')||'{"effect_authority":true}'::jsonb,phrase,selected);
  IF checked->>'valid' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'SALY_OPS_EFFECT_FORGERY_NOT_DENIED'; END IF;
  checked:=public.lf_router_profile_execution_handoff_v1(result#>'{after_selection_result,gate2_request}',
    result#>'{gate2_derivation,gate2_result}','PROGRAMACION','SALY',stage->'alcance');
  IF checked->>'blocking_code' IS DISTINCT FROM 'BLOCK_PROFILE_HANDOFF_CHANNEL_OR_BUSINESS_INVALID' THEN
    RAISE EXCEPTION 'SALY_OPS_PROGRAMMING_HANDOFF_NOT_DENIED'; END IF;
  route:=public.lf_router_route_v1(stage||'{"negocio_codigo":null,"negocios_afectados":["LF","SALY"]}'::jsonb,'{}'::jsonb,false);
  IF route->>'paso' IS DISTINCT FROM 'MULTINEGOCIO_PENDIENTE' OR route->>'downstream_execution_allowed' IS DISTINCT FROM 'false' THEN
    RAISE EXCEPTION 'SALY_OPS_MULTI_BUSINESS_NOT_DENIED'; END IF;
  RAISE NOTICE 'SALY_OPS_ROUTE_GUARDS_PASS: positive read-only Gate2, 5 unaffected routes, denied program/effect/multibusiness, exact source and ACL';
END $saly_operations$;

COMMENT ON FUNCTION public.lf_router_route_v1(jsonb,jsonb,boolean) IS
'ACT-0001 V2: LF derivation preserved; SALY PRODUCTO and OPERACIONES permitted for read-only profile selection. SALY PROGRAMACION remains blocked. Router does not start profile RUN or grant effect authority.';
COMMIT;
