-- Existing SALY dispatcher. Preserve order, LF and recorder contracts.
BEGIN;
SET LOCAL search_path TO public,pg_catalog;
DO $guard$
BEGIN
 IF encode(sha256(convert_to(pg_get_functiondef('public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb)'::regprocedure),'UTF8')),'hex')
 IS DISTINCT FROM 'e2ed328bd049e73e698c08ba5c0e3ca93010f74e07af34c040c29791de5f617d' THEN RAISE EXCEPTION 'Review current channel dispatcher and rebase before applying'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION public.lf_profile_execution_channel_context_v1(p_execution_id text, p_base_context jsonb, p_handoff jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions', 'saly'
AS $function$
DECLARE
  v_valid jsonb;
  v_module boolean:=upper(p_handoff#>>'{scope,target_type}')='MODULE';
  v_parts text[];
  v_missing text[];
  v_sources jsonb;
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
     OR upper(coalesce(p_handoff#>>'{scope,target_type}','')) NOT IN ('PEDIDO_GRAFICO','MODULE') THEN
    RETURN public.lf_profile_execution_channel_context_lf_v1(p_execution_id,p_base_context,p_handoff);
  END IF;

  v_valid:=public.lf_router_profile_execution_handoff_validate_v1(
    p_handoff,p_handoff->>'literal_request',p_handoff->>'profile_code');
  IF (coalesce((v_valid->>'valid')::boolean,false) IS NOT TRUE
      AND NOT private.lf_existing_profile_read_v1(p_execution_id,p_handoff,v_valid)) THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_CHANNEL_CONTEXT_HANDOFF_INVALID',
      'handoff_validation',v_valid,'server_validated',false);
  END IF;

  IF v_module THEN
    -- Read the sealed source set, never infer an LF screen from a SALY module.
    v_parts:=regexp_match(p_handoff#>>'{scope,target_hint}',
      '^([^,]+),[[:space:]]*fuentes[[:space:]]+([A-Z0-9_]+(/[A-Z0-9_]+)*)$');
    IF v_parts IS NULL OR nullif(btrim(v_parts[1]),'') IS NULL
       OR p_handoff->'effect_authority' IS DISTINCT FROM 'false'::jsonb
       OR p_handoff#>'{semantic_request,router_action_binding,channel_effect_authority}' IS DISTINCT FROM 'false'::jsonb
       OR NOT EXISTS(SELECT FROM public.lf_operation_execution e
         WHERE e.execution_id=p_execution_id AND e.operation_code='EJECUCION_PERFIL_LF'
          AND e.status='IN_PROGRESS' AND e.manifest->'router_profile_handoff'=p_handoff
          AND e.manifest @> '{"no_write":true,"read_only":true,"governed_repair_write":false}'::jsonb) THEN
      RETURN jsonb_build_object('status','BLOCKED','server_validated',false,
        'blocking_code','BLOCK_SALY_MODULE_SCOPE','action','Recover the sealed read-only module scope with explicit source families.');
    END IF;
    WITH requested AS (
      SELECT unnest(string_to_array(v_parts[2],'/')) AS family
    ), inventory AS (
      SELECT f.family,r.codigo,r.estado,v.version,v.hash
      FROM requested f
      LEFT JOIN saly.nucleo_reglas r ON split_part(r.codigo,'-',1)='SALY'
        AND split_part(r.codigo,'-',2)=f.family AND r.estado='CANDIDATA'
      LEFT JOIN saly.nucleo_regla_versiones v ON v.regla=r.codigo AND v.estado=r.estado
        AND v.vigente_hasta IS NULL
    ), grouped AS (
      SELECT family,count(*) n,
        count(*)=count(DISTINCT codigo) AND count(*)=count(version)
          AND count(*)=count(hash) AND bool_and(hash ~ '^[a-f0-9]{64}$') complete,
        encode(sha256(convert_to(jsonb_agg(jsonb_build_array(codigo,estado,version,hash)
          ORDER BY codigo)::text,'UTF8')),'hex') fingerprint
      FROM inventory GROUP BY family
    )
    SELECT jsonb_agg(jsonb_build_object('family',family,'count',n,'snapshot_sha256',fingerprint)
      ORDER BY family),array_agg(family ORDER BY family) FILTER (WHERE complete IS NOT TRUE)
    INTO v_sources,v_missing FROM grouped;
    IF v_sources IS NULL OR v_missing IS NOT NULL THEN
      RETURN jsonb_build_object('status','BLOCKED','server_validated',false,
        'blocking_code','BLOCK_SALY_MODULE_SOURCE_SET','families',v_missing,
        'action','Reconcile missing or duplicate candidate versions and hashes before retrying the same step.');
    END IF;
    v_pc:=jsonb_build_object('schema_version','SALY_MODULE_SOURCE_CONTEXT_V1',
      'status','RESOLVED','business','SALY','subject_ref',v_parts[1],
      'source','saly.nucleo_reglas + saly.nucleo_regla_versiones',
      'resolution_method','SEALED_MODULE_SOURCE_FAMILIES','source_sets',v_sources,
      'source_status','CANDIDATA','canonical_read_only',true,'effect_authority',false);
  ELSE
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
  END IF;
  v_capsule:=coalesce(p_base_context->'context_capsule','{}'::jsonb)
    ||jsonb_build_object('channel_context',jsonb_build_object(
      'channel','PRODUCTO','screen_selection_receipt_sha256',null,
      'source',v_pc->>'source','product_context',v_pc));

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
COMMIT;
