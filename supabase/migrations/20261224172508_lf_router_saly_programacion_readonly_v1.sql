-- Autorizado por el dueño el 24/12/2026, 12:24 (Lima): "Sí, abrir solo para análisis".
-- Abre el canal PROGRAMACION a SALY, solo para que un perfil analice en lectura (el Analista solo trabaja en ese canal).
-- Sigue a 20261221153732, que abrió OPERACIONES. LF, los demás canales, permisos y frenos de efectos quedan iguales.
-- La reparación con escritura sigue cerrada para SALY en este canal. Vuelta atrás: quitar PROGRAMACION de las cinco listas.
BEGIN;

DO $saly_programacion$
DECLARE
  d text; r record; acl_before aclitem[]; owner_before oid;
  stage jsonb; route jsonb; before_routes jsonb; after_routes jsonb;
  ctx jsonb; draft jsonb; result jsonb; handoff jsonb; checked jsonb;
  selected constant text := 'PERFIL-PROGRAMMING-ANALYSIS-LF';
  phrase constant text := 'Prueba estructural SALY: preparar lo que debe cumplirse para programar un cambio del ingreso de empresas, solo lectura, sin efectos.';
BEGIN
  IF (SELECT count(*) FROM public.lf_router_business_catalog_v1
      WHERE business_code IN ('LF','SALY') AND status='ENABLED') <> 2 THEN
    RAISE EXCEPTION 'SALY_PROG_CATALOG_DRIFT';
  END IF;
  stage:=jsonb_build_object(
    'schema_version','LF_ROUTER_STAGE1_V2','texto_original',phrase,
    'es_operacion',true,'ambiguo',false,'respuesta_directa',false,
    'sujeto','LOGIN_B2B','accion','Analizar un cambio antes de programarlo, sin efectos',
    'alcance',jsonb_build_object('target_type','MODULE','target_hint','LOGIN_B2B','resolution_status','UNRESOLVED'),
    'canal_candidato','PROGRAMACION','razon_seleccion','Preparar un cambio antes de programarlo, sin efecto técnico.',
    'formas_busqueda',jsonb_build_array('ingreso','LOGIN_B2B'),
    'alternativas','[]'::jsonb,'correcciones','[]'::jsonb,'negocios_afectados','[]'::jsonb,
    'negocio_codigo','SALY','downstream_execution_allowed',false);
  route:=public.lf_router_route_v1(stage,'{}'::jsonb,false);
  IF route->>'paso' IS DISTINCT FROM 'NEGOCIO_NO_HABILITADO' THEN
    RAISE EXCEPTION 'SALY_PROG_ROUTE_PREIMAGE_DRIFT:%',route->>'paso';
  END IF;
  SELECT jsonb_agg(jsonb_build_object('business',biz,'channel',channel,'paso',x->>'paso',
     'downstream',x->>'downstream_execution_allowed','candidates',x->'profile_selection_candidate_count') ORDER BY biz,channel)
    INTO before_routes FROM (VALUES ('SALY','PRODUCTO'),('SALY','OPERACIONES'),('LF','PRODUCTO'),('LF','PROGRAMACION'),('LF','OPERACIONES')) AS cases(biz,channel)
    CROSS JOIN LATERAL (SELECT public.lf_router_route_v1(stage||jsonb_build_object('negocio_codigo',biz,'canal_candidato',channel),'{}'::jsonb,false) x) z;

  -- Fuente exacta viva: cada cambio es un reemplazo único; dueño y permisos quedan iguales. Si algo no coincide, se revierte todo.
  FOR r IN SELECT * FROM (VALUES (1,1,$a$public.lf_router_route_v1(jsonb,jsonb,boolean)$a$,$a$fa8663b46c9cc1c03951f086d5d1ca5a5bb897214359a664651415b5a837b918$a$,$a$v_channel NOT IN ('PRODUCTO','OPERACIONES')$a$,$a$v_channel NOT IN ('PRODUCTO','OPERACIONES','PROGRAMACION')$a$),
   (2,1,$a$public.lf_router_profile_after_selection_raw_v1(jsonb,text)$a$,$a$5f1e7cb3db2bbf4d25e70746309b7aef1dcd1d9ad795c607ee7f094227d1e932$a$,$a$='SALY' AND v_channel IN ('PRODUCTO','OPERACIONES')$a$,$a$='SALY' AND v_channel IN ('PRODUCTO','OPERACIONES','PROGRAMACION')$a$),
   (3,1,$a$public.lf_router_profile_after_selection_v1(jsonb,jsonb)$a$,$a$1b3cf6db8f61acea21bb2bcad83c670237768c04dc20c8042d578462099ef2a6$a$,$a$='SALY' AND v_channel IN ('PRODUCTO','OPERACIONES')$a$,$a$='SALY' AND v_channel IN ('PRODUCTO','OPERACIONES','PROGRAMACION')$a$),
   (4,1,$a$public.lf_router_profile_execution_handoff_v1(jsonb,jsonb,text,text,jsonb)$a$,$a$9ae9c662bdf4560db039b0cc710c37fac088d50311ee2ea9eace469feaf8ced9$a$,$a$upper(coalesce(p_channel,'')) IN ('PRODUCTO','OPERACIONES')$a$,$a$upper(coalesce(p_channel,'')) IN ('PRODUCTO','OPERACIONES','PROGRAMACION')$a$),
   (4,2,$a$public.lf_router_profile_execution_handoff_v1(jsonb,jsonb,text,text,jsonb)$a$,$a$9ae9c662bdf4560db039b0cc710c37fac088d50311ee2ea9eace469feaf8ced9$a$,$a$='SALY' AND upper(coalesce(p_channel,''))='OPERACIONES')$a$,$a$='SALY' AND upper(coalesce(p_channel,'')) IN ('OPERACIONES','PROGRAMACION'))$a$),
   (5,1,$a$public.lf_router_profile_execution_handoff_validate_v1(jsonb,text,text)$a$,$a$649599dc93118c852bc4c036b15ec02e3715d411e1535bf68c65e5ef45336415$a$,$a$p_handoff->>'channel' IN ('PRODUCTO','OPERACIONES')$a$,$a$p_handoff->>'channel' IN ('PRODUCTO','OPERACIONES','PROGRAMACION')$a$),
   (5,2,$a$public.lf_router_profile_execution_handoff_validate_v1(jsonb,text,text)$a$,$a$649599dc93118c852bc4c036b15ec02e3715d411e1535bf68c65e5ef45336415$a$,$a$='SALY' AND p_handoff->>'channel'='OPERACIONES')$a$,$a$='SALY' AND p_handoff->>'channel' IN ('OPERACIONES','PROGRAMACION'))$a$)) x(i,j,f,h,a,b) ORDER BY i,j LOOP
    IF r.j=1 THEN
      IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid=to_regprocedure(r.f)) IS DISTINCT FROM r.h THEN RAISE EXCEPTION 'SALY_PROG_PREDECESSOR_DRIFT:%',r.f; END IF;
      SELECT proacl,proowner INTO acl_before,owner_before FROM pg_proc WHERE oid=r.f::regprocedure;
    END IF;
    d:=pg_get_functiondef(r.f::regprocedure);
    IF length(d)-length(replace(d,r.a,'')) IS DISTINCT FROM length(r.a) THEN RAISE EXCEPTION 'SALY_PROG_ANCHOR_DRIFT:%:%',r.f,r.j; END IF;
    d:=replace(d,r.a,r.b); EXECUTE d;
    IF pg_get_functiondef(r.f::regprocedure) IS DISTINCT FROM d OR (SELECT proacl FROM pg_proc WHERE oid=r.f::regprocedure) IS DISTINCT FROM acl_before
      OR (SELECT proowner FROM pg_proc WHERE oid=r.f::regprocedure) IS DISTINCT FROM owner_before THEN RAISE EXCEPTION 'SALY_PROG_FUNCTION_READBACK_DRIFT:%',r.f; END IF;
  END LOOP;

  SELECT jsonb_agg(jsonb_build_object('business',biz,'channel',channel,'paso',x->>'paso',
     'downstream',x->>'downstream_execution_allowed','candidates',x->'profile_selection_candidate_count') ORDER BY biz,channel)
    INTO after_routes FROM (VALUES ('SALY','PRODUCTO'),('SALY','OPERACIONES'),('LF','PRODUCTO'),('LF','PROGRAMACION'),('LF','OPERACIONES')) AS cases(biz,channel)
    CROSS JOIN LATERAL (SELECT public.lf_router_route_v1(stage||jsonb_build_object('negocio_codigo',biz,'canal_candidato',channel),'{}'::jsonb,false) x) z;
  IF after_routes IS DISTINCT FROM before_routes THEN
    RAISE EXCEPTION 'SALY_PROG_OTHER_ROUTE_REGRESSION:%',after_routes;
  END IF;
  route:=public.lf_router_route_v1(stage,'{}'::jsonb,false);
  IF route->>'paso' IS DISTINCT FROM 'PROGRAMACION_PROFILE_SELECTION_REQUIRED'
     OR route->>'downstream_execution_allowed' IS DISTINCT FROM 'false'
     OR route#>>'{channel_precondition,required_before_channel_effect}' IS DISTINCT FROM 'true'
     OR route#>>'{channel_precondition,code}' IS DISTINCT FROM 'PROGRAMACION_PRECHECK_DEFINICION'
     OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(route#>'{profile_selection_request,candidate_profiles}') p
         WHERE p->>'profile_code'=selected AND p->>'descriptor_status'='CURRENT') THEN
    RAISE EXCEPTION 'SALY_PROG_READONLY_ROUTE_FAILED:%',route->>'paso';
  END IF;
  -- Structural fixture only. A fixed fixture selection tests the real contracts;
  -- never registers a profile run, model output, judge verdict, or business effect.
  SELECT jsonb_build_object('decision','SELECTED','selected_profile_code',selected,
      'reason','Fixture estructural: preparar lo que debe cumplirse antes de programar.',
      'evidence_refs',jsonb_agg(jsonb_build_object('profile_code',p->>'profile_code',
        'kind',p#>>'{descriptor,selection_evidence,0,kind}',
        'source_section',p#>>'{descriptor,selection_evidence,0,source_section}')),
      'ambiguous_profile_codes','[]'::jsonb,'material_ambiguities','[]'::jsonb,
      'recommended_channel','PROGRAMACION','channel_reason','Fixture de análisis de programación sin efectos.',
      'candidate_evaluations',jsonb_agg(jsonb_build_object('profile_code',p->>'profile_code','fit',
        CASE WHEN p->>'profile_code'=selected THEN 'MATCH' ELSE 'NO_MATCH' END,
        'reason','Fixture estructural para verificar transporte y guardas, no juicio cognitivo.')))
    INTO draft FROM jsonb_array_elements(route#>'{profile_selection_request,candidate_profiles}') p;
  result:=public.lf_router_profile_after_selection_raw_v1(stage,draft::text);
  IF result->>'status' IS DISTINCT FROM 'READY_FOR_GATE2' THEN
    RAISE EXCEPTION 'SALY_PROG_RAW_GATE2_FAILED:%',result->>'blocking_code';
  END IF;
  ctx:=public.lf_router_pipeline_context_stage1_submit_v2(public.lf_router_pipeline_context_begin_v2(phrase)->>'context_token',stage);
  IF ctx->>'status' IS DISTINCT FROM 'NEXT_TRANSITION_READY' OR ctx->>'next_step' IS DISTINCT FROM 'profile_semantic_selection' THEN
    RAISE EXCEPTION 'SALY_PROG_CONTEXT_STAGE1_FAILED:%',ctx->>'status'; END IF;
  result:=public.lf_router_pipeline_context_profile_semantic_submit_v2(ctx->>'context_token',draft::text);
  IF result->>'status' IS DISTINCT FROM 'GATE2_DERIVED_PENDING_GOVERNED_ADMISSION'
     OR result->>'effect_authority' IS DISTINCT FROM 'false' THEN
    RAISE EXCEPTION 'SALY_PROG_CONTEXT_GATE2_FAILED:%:%',result->>'status',result->>'blocking_code';
  END IF;
  handoff:=public.lf_router_profile_execution_handoff_v1(result#>'{after_selection_result,gate2_request}',
    result#>'{gate2_derivation,gate2_result}','PROGRAMACION','SALY',stage->'alcance');
  IF handoff->>'status' IS DISTINCT FROM 'READY' OR handoff#>>'{handoff,effect_authority}' IS DISTINCT FROM 'false'
     OR handoff->>'governed_repair_write_allowed' IS DISTINCT FROM 'false' OR handoff#>'{handoff,repair_execution_authority}' IS DISTINCT FROM 'null'::jsonb THEN
    RAISE EXCEPTION 'SALY_PROG_HANDOFF_FAILED:%',handoff->>'blocking_code';
  END IF;
  checked:=public.lf_router_profile_execution_handoff_validate_v1(handoff->'handoff',phrase,selected);
  IF checked->>'valid' IS DISTINCT FROM 'true' OR checked->>'governed_repair_write_allowed' IS DISTINCT FROM 'false'
     OR checked->>'promotion_allowed' IS DISTINCT FROM 'false' THEN
    RAISE EXCEPTION 'SALY_PROG_HANDOFF_VALIDATE_FAILED:%',checked->>'code';
  END IF;
  checked:=public.lf_router_profile_execution_handoff_validate_v1((handoff->'handoff')||'{"effect_authority":true}'::jsonb,phrase,selected);
  IF checked->>'valid' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'SALY_PROG_EFFECT_FORGERY_NOT_DENIED'; END IF;
  route:=public.lf_router_route_v1(stage||'{"negocio_codigo":null,"negocios_afectados":["LF","SALY"]}'::jsonb,'{}'::jsonb,false);
  IF route->>'paso' IS DISTINCT FROM 'MULTINEGOCIO_PENDIENTE' OR route->>'downstream_execution_allowed' IS DISTINCT FROM 'false' THEN
    RAISE EXCEPTION 'SALY_PROG_MULTI_BUSINESS_NOT_DENIED'; END IF;
  RAISE NOTICE 'SALY_PROG_ROUTE_GUARDS_PASS: positive read-only Gate2, 5 unaffected routes, denied effect/multibusiness, exact source and ACL';
END $saly_programacion$;

COMMENT ON FUNCTION public.lf_router_route_v1(jsonb,jsonb,boolean) IS
'ACT-0001 V2: LF derivation preserved; SALY PRODUCTO, OPERACIONES and PROGRAMACION permitted for read-only profile selection. Router does not start profile RUN or grant effect authority; the PROGRAMACION precheck still applies before any technical effect.';
COMMIT;
