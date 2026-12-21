CREATE SCHEMA saly;
CREATE SCHEMA private;
CREATE SCHEMA extensions;
CREATE FUNCTION extensions.digest(bytea,text) RETURNS bytea LANGUAGE sql AS $$SELECT sha256($1)$$;
CREATE TABLE public.lf_operation_execution(execution_id text,operation_code text,status text,manifest jsonb);
CREATE TABLE public.lf_eventos(id bigserial,evento_tipo text,entidad_tipo text,entidad_codigo text,descripcion text,severidad text,payload jsonb,origen text,created_by_execution_id text);
CREATE TABLE private.lf_context_budget_events_v2(id bigserial,execution_id text,estimated_tokens bigint,context_status text,source text,recommendation text,evidence_event_id bigint);
CREATE TABLE saly.creative_render_authorizations_v1(order_id bigint,item_id bigint,layout text);
CREATE TABLE saly.nucleo_reglas(codigo text,estado text);
CREATE TABLE saly.nucleo_regla_versiones(regla text,estado text,version int,hash text,vigente_hasta timestamptz);
CREATE FUNCTION public.lf_router_profile_execution_handoff_validate_v1(jsonb,text,text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"valid":true}'::jsonb$$;
CREATE FUNCTION private.lf_existing_profile_read_v1(text,jsonb,jsonb) RETURNS boolean LANGUAGE sql AS $$SELECT false$$;
CREATE FUNCTION public.lf_profile_execution_channel_context_lf_v1(text,jsonb,jsonb) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"status":"LF"}'::jsonb$$;
CREATE OR REPLACE FUNCTION public.lf_profile_execution_channel_context_v1(p_execution_id text, p_base_context jsonb, p_handoff jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions', 'saly'
AS $function$
DECLARE
  v_valid jsonb;
  v_order text;
  a record;
  v_pc jsonb;
  v_capsule jsonb;
  v_bytes bigint;
  v_tokens bigint;
  v_soft bigint;
  v_hard bigint;
  v_status text;
  v_event_id bigint;
  v_budget_event_id bigint;
  v_digest text;
BEGIN
  IF p_handoff->>'channel' IS DISTINCT FROM 'PRODUCTO'
     OR p_handoff->>'business' IS DISTINCT FROM 'SALY'
     OR upper(coalesce(p_handoff#>>'{scope,target_type}','')) IS DISTINCT FROM 'PEDIDO_GRAFICO' THEN
    RETURN public.lf_profile_execution_channel_context_lf_v1(p_execution_id,p_base_context,p_handoff);
  END IF;

  v_valid:=public.lf_router_profile_execution_handoff_validate_v1(
    p_handoff,p_handoff->>'literal_request',p_handoff->>'profile_code');
  IF (coalesce((v_valid->>'valid')::boolean,false) IS NOT TRUE
      AND NOT private.lf_existing_profile_read_v1(p_execution_id,p_handoff,v_valid)) THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_CHANNEL_CONTEXT_HANDOFF_INVALID',
      'handoff_validation',v_valid,'server_validated',false);
  END IF;

  v_order:=(regexp_match(p_handoff->>'literal_request',
     'pedido(?:\s+gr[aá]fico)?\s+(?:n[°ºo.]*\s*)?([0-9]{1,9})','i'))[1];
  SELECT x.order_id,x.item_id,x.layout INTO a
  FROM saly.creative_render_authorizations_v1 x
  WHERE v_order IS NOT NULL AND x.order_id=v_order::bigint;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_SALY_ORDER_CONTEXT_NOT_RESOLVED',
      'order_ref',v_order,'server_validated',false);
  END IF;

  v_pc:=jsonb_build_object(
    'schema_version','SALY_CREATIVE_ORDER_CONTEXT_V1','status','RESOLVED','business','SALY',
    'subject_ref','SALY-PEDIDO-'||a.order_id,'order_id',a.order_id,'item_id',a.item_id,
    'layout',a.layout,'source','saly.creative_render_authorizations_v1',
    'resolution_method','ORDER_NUMBER_IN_LITERAL_REQUEST','canonical_read_only',true);
  v_capsule:=coalesce(p_base_context->'context_capsule','{}'::jsonb)
    ||jsonb_build_object('channel_context',jsonb_build_object(
      'channel','PRODUCTO','screen_selection_receipt_sha256',null,
      'source','saly.creative_render_authorizations_v1','product_context',v_pc));

  v_bytes:=octet_length(v_capsule::text);
  v_tokens:=ceil(v_bytes/4.0)::bigint;
  v_soft:=coalesce((p_base_context->>'soft_limit_tokens')::bigint,1500);
  v_hard:=coalesce((p_base_context->>'hard_limit_tokens')::bigint,3000);
  v_status:=case when v_tokens>v_hard then 'RED' when v_tokens>v_soft then 'YELLOW' else 'GREEN' end;
  IF v_status='RED' THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_BUDGET_RED',
      'context_projection_schema',v_pc->>'schema_version','estimated_tokens',v_tokens,
      'hard_limit_tokens',v_hard,'server_validated',false);
  END IF;
  v_capsule:=jsonb_set(v_capsule,'{context_budget}',jsonb_build_object('estimated_tokens',v_tokens,
    'soft_limit_tokens',v_soft,'hard_limit_tokens',v_hard,'status',v_status),true);

  INSERT INTO public.lf_eventos(evento_tipo,entidad_tipo,entidad_codigo,descripcion,severidad,payload,origen,
    created_by_execution_id)
  VALUES ('SESION_INICIO','ACTIVO','ACT-0001',
    'Channel-specific context hydration for governed profile execution.','INFO',
    jsonb_build_object('evidence_schema_version','operational-event/v2',
      'producer','lf_profile_execution_channel_context_v1',
      'purpose','Hydrate bounded channel-specific Product context for governed profile execution.',
      'occurred_at',clock_timestamp(),'execution_id',p_execution_id,'acceptance_declared',false,
      'channel','PRODUCTO','base_context_receipt_ref',p_base_context->>'context_receipt_ref',
      'context_receipt',v_capsule),
    'DB_FUNCTION',p_execution_id)
  RETURNING id INTO v_event_id;

  INSERT INTO private.lf_context_budget_events_v2(execution_id,estimated_tokens,context_status,source,
    recommendation,evidence_event_id)
  VALUES (p_execution_id,v_tokens,v_status,'lf_profile_execution_channel_context_v1',
    case when v_status='YELLOW' then 'Prefer lazy reads for any additional Product detail.' else null end,
    v_event_id)
  RETURNING id INTO v_budget_event_id;

  v_digest:='sha256:'||encode(extensions.digest(convert_to(v_capsule::text,'UTF8'),'sha256'),'hex');
  RETURN p_base_context||jsonb_build_object(
    'status','READY','blocking_code',null,'server_validated',true,'channel','PRODUCTO',
    'channel_context_mode','HYDRATED_BY_EXECUTION','context_event_id',v_event_id,
    'context_budget_event_id',v_budget_event_id,
    'context_receipt_ref','supabase://public.lf_eventos/'||v_event_id::text||'#context_receipt',
    'context_receipt_digest',v_digest,'context_budget_status',v_status,
    'context_capsule_estimated_tokens',v_tokens,'context_capsule_bytes',v_bytes,
    'context_capsule',v_capsule);
END
$function$
;
-- CANDIDATE
DO $test$
DECLARE h jsonb:='{"channel":"PRODUCTO","business":"SALY","scope":{"target_type":"MODULE","target_hint":"Carga masiva B2B SALY, fuentes ONB/RGL"},"effect_authority":false,"semantic_request":{"router_action_binding":{"channel_effect_authority":false}}}';
 out0 jsonb; errors text[]:='{}';
BEGIN
 INSERT INTO public.lf_operation_execution VALUES('probe','EJECUCION_PERFIL_LF','IN_PROGRESS',jsonb_build_object('router_profile_handoff',h,'no_write',true,'read_only',true,'governed_repair_write',false));
 INSERT INTO saly.nucleo_reglas VALUES('SALY-ONB-001','CANDIDATA'),('SALY-RGL-001','CANDIDATA');
 INSERT INTO saly.nucleo_regla_versiones VALUES('SALY-ONB-001','DESCARTADA',1,repeat('a',64),null),('SALY-ONB-001','CANDIDATA',2,repeat('b',64),null);
 IF public.lf_profile_execution_channel_context_v1('probe','{}',h)->>'blocking_code' IS DISTINCT FROM 'BLOCK_SALY_MODULE_SOURCE_SET' THEN errors:=array_append(errors,'partial'); END IF;
 INSERT INTO saly.nucleo_regla_versiones VALUES('SALY-RGL-001','CANDIDATA',1,repeat('c',64),null);
 out0:=public.lf_profile_execution_channel_context_v1('probe','{}',h);
 IF out0->>'status' IS DISTINCT FROM 'READY' OR jsonb_array_length(out0#>'{context_capsule,channel_context,product_context,source_sets}') IS DISTINCT FROM 2 THEN errors:=array_append(errors,'inventory'); END IF;
 IF public.lf_profile_execution_channel_context_v1('probe','{"hard_limit_tokens":1}',h)->>'blocking_code' IS DISTINCT FROM 'BLOCK_PRODUCT_CHANNEL_CONTEXT_BUDGET_RED' THEN errors:=array_append(errors,'budget'); END IF;
 IF public.lf_profile_execution_channel_context_v1('probe','{}',h||'{"effect_authority":true}')->>'status' IS DISTINCT FROM 'BLOCKED' THEN errors:=array_append(errors,'effect'); END IF;
 IF public.lf_profile_execution_channel_context_v1('probe','{}',h||'{"business":"LF"}')->>'status' IS DISTINCT FROM 'LF' THEN errors:=array_append(errors,'LF'); END IF;
 INSERT INTO saly.creative_render_authorizations_v1 VALUES(87,1,'demo');
 IF public.lf_profile_execution_channel_context_v1('probe','{}',h||'{"literal_request":"pedido 87","scope":{"target_type":"PEDIDO_GRAFICO"}}')->>'status' IS DISTINCT FROM 'READY' THEN errors:=array_append(errors,'order'); END IF;
 INSERT INTO saly.nucleo_regla_versiones VALUES('SALY-RGL-001','CANDIDATA',2,repeat('d',64),null);
 IF public.lf_profile_execution_channel_context_v1('probe','{}',h)->>'status' IS DISTINCT FROM 'BLOCKED' OR (SELECT count(*) FROM public.lf_eventos)<>2 THEN errors:=array_append(errors,'duplicate'); END IF;
 IF cardinality(errors)>0 THEN RAISE EXCEPTION 'Review SALY source context %',errors; END IF;
END $test$;
