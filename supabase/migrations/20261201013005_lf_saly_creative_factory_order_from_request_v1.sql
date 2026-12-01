-- La skill SALY_CREATIVE_FACTORY no era seleccionable dentro de un RUN real de UI Architect:
-- exigía 'order_id' como input, pero el contexto de selección del RUN solo trae execution_id,
-- request_text, profile_code y consumer (observado 30/11/2026 en EXEC-PROFILE-GATE2-B6AEBC9D09D064F287CBB4AD:
-- SKILL_SELECTION_NOT_IN_ELIGIBLE_INPUT_CANDIDATES). Corrección: el handler toma el número de pedido
-- del texto literal del RUN padre (fuente del dueño, ligada por request_sha256); si el llamador lo envía,
-- debe coincidir. El input requerido queda solo en execution_id. Sigue siendo READ_ONLY.
BEGIN;

DO $preflight$
BEGIN
  IF md5(pg_get_functiondef('public.lf_skill_h_saly_creative_factory_v1(jsonb)'::regprocedure))
     <>'aaf3411ddc0c660135926ca3fa9741ff'
  THEN RAISE EXCEPTION 'SALY_CREATIVE_FACTORY_HANDLER_DRIFT'; END IF;
  IF (SELECT input_required FROM public.lf_skill_catalog_v1 WHERE skill_code='SALY_CREATIVE_FACTORY')
     IS DISTINCT FROM ARRAY['execution_id','order_id']::text[]
  THEN RAISE EXCEPTION 'SALY_CREATIVE_FACTORY_CATALOG_DRIFT'; END IF;
END $preflight$;

CREATE OR REPLACE FUNCTION public.lf_skill_h_saly_creative_factory_v1(p_input jsonb)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'pg_catalog','public','extensions','saly'
AS $handler$
DECLARE
  e public.lf_operation_execution%ROWTYPE;
  h jsonb;
  bound_skills jsonb;
  v_order bigint;
  a saly.creative_render_authorizations_v1%ROWTYPE;
  v_last jsonb;
  v_req_order text;
BEGIN
  IF jsonb_typeof(p_input)<>'object'
     OR nullif(btrim(coalesce(p_input->>'execution_id','')),'') IS NULL
  THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','SALY_CREATIVE_PARENT_EXECUTION_REQUIRED'); END IF;
  IF (p_input ? 'business_code') OR (p_input ? 'project_code') OR (p_input ? 'source_override')
     OR (p_input ? 'png_sha256') OR (p_input ? 'artifact_ref')
  THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','SALY_CREATIVE_CALLER_AUTHORITY_FORBIDDEN'); END IF;
  IF (p_input ? 'order_id') AND coalesce(p_input->>'order_id','') !~ '^[1-9][0-9]{0,8}$'
  THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','SALY_CREATIVE_ORDER_ID_INVALID'); END IF;

  SELECT * INTO e FROM public.lf_operation_execution
  WHERE execution_id=p_input->>'execution_id'
    AND operation_code='EJECUCION_PERFIL_LF'
    AND target_type='PERFIL'
    AND target_code='PERFIL-UI-ARCHITECT'
    AND status='IN_PROGRESS';
  IF NOT FOUND THEN RETURN jsonb_build_object('status','BLOCKED',
    'blocking_code','SALY_CREATIVE_PARENT_RUN_NOT_ACTIVE_OR_WRONG_PROFILE'); END IF;

  h:=e.manifest->'router_profile_handoff';
  bound_skills:=e.manifest#>'{skill_selection_readback,selected_skill_codes}';
  IF jsonb_typeof(h)<>'object'
     OR h->>'business' IS DISTINCT FROM 'SALY'
     OR h->>'channel' IS DISTINCT FROM 'PRODUCTO'
     OR h->>'profile_code' IS DISTINCT FROM 'PERFIL-UI-ARCHITECT'
     OR h->>'operation_code' IS DISTINCT FROM 'EJECUCION_PERFIL_LF'
     OR nullif(h->>'literal_request','') IS NULL
     OR e.request_sha256 IS DISTINCT FROM
        encode(extensions.digest(convert_to(h->>'literal_request','UTF8'),'sha256'),'hex')
  THEN RETURN jsonb_build_object('status','BLOCKED',
    'blocking_code','SALY_CREATIVE_HANDOFF_SOURCE_INVALID'); END IF;

  -- El pedido sale del texto literal del RUN padre (fuente del dueño), no del llamador.
  -- Si el llamador también lo envía, debe coincidir.
  v_req_order:=(regexp_match(h->>'literal_request',
     'pedido(?:\s+gr[aá]fico)?\s+(?:n[°ºo.]*\s*)?([0-9]{1,9})','i'))[1];
  IF v_req_order IS NULL OR v_req_order !~ '^[1-9][0-9]{0,8}$'
  THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','SALY_CREATIVE_ORDER_ID_NOT_IN_REQUEST'); END IF;
  IF (p_input ? 'order_id') AND p_input->>'order_id' IS DISTINCT FROM v_req_order
  THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','SALY_CREATIVE_ORDER_ID_MISMATCH_REQUEST'); END IF;
  v_order:=v_req_order::bigint;

  IF jsonb_typeof(bound_skills)<>'array'
     OR NOT (bound_skills @> '["SALY_CREATIVE_FACTORY"]'::jsonb)
     OR e.manifest#>>'{skill_selection_readback,source}' IS DISTINCT FROM
        'OFFICIAL_SKILL_POLICY_CURRENT_RUN'
  THEN RETURN jsonb_build_object('status','BLOCKED',
    'blocking_code','SALY_CREATIVE_SKILL_NOT_SELECTED_BY_PARENT'); END IF;

  SELECT * INTO a FROM saly.creative_render_authorizations_v1 WHERE order_id=v_order;
  IF NOT FOUND THEN RETURN jsonb_build_object('status','BLOCKED',
    'blocking_code','SALY_RENDER_ORDER_NOT_AUTHORIZED','order_id',v_order); END IF;

  SELECT jsonb_build_object('render_id',r.id,'png_sha256',r.png_sha256,
           'width',r.width,'height',r.height,'created_at',r.created_at)
  INTO v_last
  FROM saly.creative_renders_v1 r WHERE r.order_id=v_order ORDER BY r.id DESC LIMIT 1;

  RETURN jsonb_build_object(
    'status','READY',
    'schema_version','SALY_CREATIVE_FACTORY_SKILL_RESULT_V1',
    'execution_id',e.execution_id,
    'order_id',v_order,
    'item_id',a.item_id,
    'layout',a.layout,
    'effect','READ_ONLY',
    'next_action',jsonb_build_object(
      'kind','GITHUB_ISSUE_COMMENT',
      'repository','cristhianlujan/claude-persona-lf-patch',
      'issue_number',4886,
      'body',format('/generar %s',v_order)),
    'evidence_rule','EDGE_COMPUTED_FROM_BYTES',
    'last_render',v_last
  );
END
$handler$;

REVOKE ALL ON FUNCTION public.lf_skill_h_saly_creative_factory_v1(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_skill_h_saly_creative_factory_v1(jsonb) TO service_role;

UPDATE public.lf_skill_catalog_v1 SET input_required=ARRAY['execution_id']::text[]
WHERE skill_code='SALY_CREATIVE_FACTORY';

DO $readback$
DECLARE r jsonb;
BEGIN
  IF (SELECT input_required FROM public.lf_skill_catalog_v1 WHERE skill_code='SALY_CREATIVE_FACTORY')
     IS DISTINCT FROM ARRAY['execution_id']::text[]
  THEN RAISE EXCEPTION 'SALY_CREATIVE_FACTORY_CATALOG_READBACK_INVALID'; END IF;
  r:=public.lf_skill_h_saly_creative_factory_v1(jsonb_build_object('execution_id','DOES-NOT-EXIST'));
  IF r->>'blocking_code' IS DISTINCT FROM 'SALY_CREATIVE_PARENT_RUN_NOT_ACTIVE_OR_WRONG_PROFILE'
  THEN RAISE EXCEPTION 'SALY_CREATIVE_FACTORY_BAD_RUN_NOT_BLOCKED'; END IF;
  r:=public.lf_skill_h_saly_creative_factory_v1(jsonb_build_object('execution_id','X','order_id','0'));
  IF r->>'blocking_code' IS DISTINCT FROM 'SALY_CREATIVE_ORDER_ID_INVALID'
  THEN RAISE EXCEPTION 'SALY_CREATIVE_FACTORY_BAD_ORDER_NOT_BLOCKED'; END IF;
  RAISE NOTICE 'SALY_CREATIVE_FACTORY_ORDER_FROM_REQUEST|PASS';
END $readback$;

COMMIT;
