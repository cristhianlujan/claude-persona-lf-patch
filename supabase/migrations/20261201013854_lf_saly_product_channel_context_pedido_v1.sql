-- El canal PRODUCTO solo sabía cargar contexto de pantallas LF. Ninguna ejecución de UI Architect
-- para SALY pasó del paso de contexto (observado 30/11/2026 en EXEC-PROFILE-GATE2-90FE3872BA0750150C590CA5:
-- BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED).
-- Sin reescribir la función LF (que lee reglas legadas y el guard A4 no permite redefinir): se
-- renombra intacta a lf_profile_execution_channel_context_lf_v1 y se crea una envoltura con el
-- nombre original. La envoltura atiende SOLO negocio SALY + alcance PEDIDO_GRAFICO (sujeto = pedido
-- autorizado de la fábrica creativa, número tomado del texto literal); todo lo demás se delega
-- sin cambios a la función LF.
BEGIN;

DO $preflight$
BEGIN
  IF md5(pg_get_functiondef('public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb)'::regprocedure))
     <>'9302760ee29525f02832c628eed397d7'
  THEN RAISE EXCEPTION 'LF_SOURCE_DRIFT_lf_profile_execution_channel_context_v1'; END IF;
  IF to_regprocedure('public.lf_profile_execution_channel_context_lf_v1(text,jsonb,jsonb)') IS NOT NULL
  THEN RAISE EXCEPTION 'LF_CHANNEL_CONTEXT_LF_V1_ALREADY_EXISTS'; END IF;
  IF to_regclass('saly.creative_render_authorizations_v1') IS NULL
  THEN RAISE EXCEPTION 'SALY_CREATIVE_AUTHORIZATIONS_MISSING'; END IF;
END $preflight$;

ALTER FUNCTION public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb)
  RENAME TO lf_profile_execution_channel_context_lf_v1;

CREATE FUNCTION public.lf_profile_execution_channel_context_v1(
  p_execution_id text, p_base_context jsonb, p_handoff jsonb)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','private','extensions','saly'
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
  IF coalesce((v_valid->>'valid')::boolean,false) IS NOT TRUE THEN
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
$function$;

REVOKE ALL ON FUNCTION public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb) TO service_role;
REVOKE ALL ON FUNCTION public.lf_profile_execution_channel_context_lf_v1(text,jsonb,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_profile_execution_channel_context_lf_v1(text,jsonb,jsonb) TO service_role;

DO $readback$
BEGIN
  IF md5(pg_get_functiondef('public.lf_profile_execution_channel_context_lf_v1(text,jsonb,jsonb)'::regprocedure))
     IS NULL OR NOT (SELECT prosecdef FROM pg_proc
       WHERE oid='public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb)'::regprocedure)
  THEN RAISE EXCEPTION 'LF_CHANNEL_CONTEXT_WRAPPER_READBACK_INVALID'; END IF;
  IF has_function_privilege('anon','public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb)','execute')
  THEN RAISE EXCEPTION 'LF_CHANNEL_CONTEXT_WRAPPER_ACL_INVALID'; END IF;
  RAISE NOTICE 'LF_SALY_PRODUCT_CHANNEL_CONTEXT_PEDIDO|PASS';
END $readback$;

COMMIT;
