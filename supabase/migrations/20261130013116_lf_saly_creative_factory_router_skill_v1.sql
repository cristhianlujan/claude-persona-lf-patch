-- Fase 3 del plan aprobado por el dueño (29/11/2026): amarrar
-- Router ACT-0001 -> PERFIL-UI-ARCHITECT -> skill creative_factory (v1.0).
--
-- La skill queda seleccionable solo dentro de un RUN auténtico de UI Architect para
-- SALY/PRODUCTO. Su handler es READ_ONLY: valida RUN padre, selección y autorización
-- del pedido, y devuelve el comando gobernado del canal directo (/generar N en #4886).
-- La escritura real (render + registro) ocurre solo por ese canal, con evidencia
-- calculada desde los bytes. No toca skills, perfiles ni Router existentes.
BEGIN;

DO $preflight$
BEGIN
  IF EXISTS(SELECT 1 FROM public.lf_skill_catalog_v1 WHERE skill_code='SALY_CREATIVE_FACTORY')
    OR EXISTS(SELECT 1 FROM public.lf_skill_selection_registry_v1 WHERE skill_code='SALY_CREATIVE_FACTORY')
    OR EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 WHERE skill_code='SALY_CREATIVE_FACTORY')
    OR to_regprocedure('public.lf_skill_h_saly_creative_factory_v1(jsonb)') IS NOT NULL
  THEN RAISE EXCEPTION 'SALY_CREATIVE_FACTORY_SKILL_ALREADY_REGISTERED'; END IF;

  IF NOT EXISTS(
     SELECT 1 FROM public.lf_skill_selector_policy_v1
     WHERE skill_code='SALY_VISUAL_CONTEXT_INVENTORY'
       AND profile_code='PERFIL-UI-ARCHITECT'
       AND applicability_contract->>'selection_business'='SALY'
       AND enabled AND selection_mode='SEMANTIC_OPTIONAL')
    OR (SELECT count(*) FROM public.lf_profile_selection_registry_v1
        WHERE profile_code='PERFIL-UI-ARCHITECT' AND descriptor_status='CURRENT')<>1
  THEN RAISE EXCEPTION 'SALY_CREATIVE_FACTORY_UI_BASELINE_DRIFT'; END IF;

  IF to_regclass('saly.creative_render_authorizations_v1') IS NULL
     OR to_regprocedure('saly.creative_render_spec_v1(bigint)') IS NULL
  THEN RAISE EXCEPTION 'SALY_CREATIVE_FACTORY_RENDER_CHANNEL_MISSING'; END IF;
END $preflight$;

CREATE FUNCTION public.lf_skill_h_saly_creative_factory_v1(p_input jsonb)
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
BEGIN
  IF jsonb_typeof(p_input)<>'object'
     OR nullif(btrim(coalesce(p_input->>'execution_id','')),'') IS NULL
  THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','SALY_CREATIVE_PARENT_EXECUTION_REQUIRED'); END IF;
  IF (p_input ? 'business_code') OR (p_input ? 'project_code') OR (p_input ? 'source_override')
     OR (p_input ? 'png_sha256') OR (p_input ? 'artifact_ref')
  THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','SALY_CREATIVE_CALLER_AUTHORITY_FORBIDDEN'); END IF;
  IF coalesce(p_input->>'order_id','') !~ '^[1-9][0-9]{0,8}$'
  THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','SALY_CREATIVE_ORDER_ID_REQUIRED'); END IF;
  v_order:=(p_input->>'order_id')::bigint;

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

INSERT INTO public.lf_skill_catalog_v1
(skill_code,description,required_operation,handler_fn,effect,input_required,status)
VALUES (
  'SALY_CREATIVE_FACTORY',
  'Genera la imagen PNG de un pedido gráfico SALY autorizado por el canal directo de render (0 PR, evidencia desde bytes).',
  'EJECUCION_PERFIL_LF',
  'lf_skill_h_saly_creative_factory_v1',
  'READ_ONLY',ARRAY['execution_id','order_id']::text[],'READY'
);

INSERT INTO public.lf_skill_selection_registry_v1
(skill_code,descriptor,source_kind,source_ref,source_revision,descriptor_status)
VALUES (
 'SALY_CREATIVE_FACTORY',
 jsonb_build_object(
   'schema_version','LF_SKILL_SELECTION_DESCRIPTOR_V1',
   'description','Genera la imagen (PNG) de un pedido gráfico SALY autorizado, por el canal directo de render, en menos de 2 minutos y sin PR.',
   'selection_evidence',jsonb_build_array(
     jsonb_build_object('kind','PURPOSE',
       'value','Producir la imagen real de un pedido de la Fábrica Digital SALY contra su spec sellado.',
       'source_section','Entrada'),
     jsonb_build_object('kind','ACTIVATION',
       'value','Elegir con RUN UI Architect SALY PRODUCTO cuando el pedido pide generar o regenerar la imagen de un pedido autorizado.',
       'source_section','Pasos'),
     jsonb_build_object('kind','BOUNDARY',
       'value','Solo pedidos de saly.creative_render_authorizations_v1; prohibida evidencia declarada a mano, PR por imagen y generador del chat.',
       'source_section','Prohibido')
   )
 ),
 'GITHUB_SKILL',
 'github://cristhianlujan/claude-persona-lf-patch/skills/creative_factory/SKILL.md',
 'gitblob:8a0b36b007a4c6148eca4fc6d7fd37b52f507215',
 'CURRENT'
);

INSERT INTO public.lf_skill_selector_policy_v1
(profile_code,skill_code,channels,required_operation,allowed_effects,
 selection_mode,enabled,applicability_contract,policy_evidence_ref,owner_decision_required)
VALUES (
 'PERFIL-UI-ARCHITECT','SALY_CREATIVE_FACTORY',
 ARRAY['PRODUCTO']::text[],'EJECUCION_PERFIL_LF',
 ARRAY['READ_ONLY']::text[],'SEMANTIC_OPTIONAL',true,
 jsonb_build_object(
   'evaluation','PARENT_RUN_BUSINESS_EXACT',
   'selection_business','SALY',
   'only_if_applicable',false,
   'scope_evidence','RUN_MANIFEST_ROUTER_PROFILE_HANDOFF',
   'effect_authority',false
 ),
 'owner://saly/2026-11-29/plan-arreglo-fabrica-fase3-router-skill-approved',
 false
);

DO $postflight$
DECLARE r jsonb;
BEGIN
  IF (SELECT count(*) FROM public.lf_skill_catalog_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND status='READY' AND effect='READ_ONLY')<>1
     OR (SELECT count(*) FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND descriptor_status='CURRENT'
        AND source_revision='gitblob:8a0b36b007a4c6148eca4fc6d7fd37b52f507215')<>1
     OR (SELECT count(*) FROM public.lf_skill_selector_policy_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY' AND profile_code='PERFIL-UI-ARCHITECT'
        AND enabled AND applicability_contract->>'selection_business'='SALY')<>1
  THEN RAISE EXCEPTION 'SALY_CREATIVE_FACTORY_REGISTRY_READBACK_INVALID'; END IF;

  -- Sin RUN autenticado no hay fuga a UI/PRODUCTO genérico.
  r:=public.lf_profile_skill_selection_prepare_v1('PERFIL-UI-ARCHITECT','PRODUCTO',NULL);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(r->'skill_candidates','[]'::jsonb)) x
    WHERE x->>'skill_code'='SALY_CREATIVE_FACTORY')
  THEN RAISE EXCEPTION 'SALY_CREATIVE_FACTORY_LEAKED_TO_UNSCOPED_PRODUCTO'; END IF;

  r:=public.lf_skill_h_saly_creative_factory_v1('{"execution_id":"DOES-NOT-EXIST","order_id":11}'::jsonb);
  IF r->>'blocking_code' IS DISTINCT FROM 'SALY_CREATIVE_PARENT_RUN_NOT_ACTIVE_OR_WRONG_PROFILE'
  THEN RAISE EXCEPTION 'SALY_CREATIVE_FACTORY_BAD_RUN_NOT_BLOCKED'; END IF;

  r:=public.lf_skill_h_saly_creative_factory_v1('{"execution_id":"X","order_id":11,"png_sha256":"x"}'::jsonb);
  IF r->>'blocking_code' IS DISTINCT FROM 'SALY_CREATIVE_CALLER_AUTHORITY_FORBIDDEN'
  THEN RAISE EXCEPTION 'SALY_CREATIVE_FACTORY_DECLARED_EVIDENCE_NOT_BLOCKED'; END IF;

  r:=public.lf_skill_h_saly_creative_factory_v1('{"execution_id":"X"}'::jsonb);
  IF r->>'blocking_code' IS DISTINCT FROM 'SALY_CREATIVE_ORDER_ID_REQUIRED'
  THEN RAISE EXCEPTION 'SALY_CREATIVE_FACTORY_MISSING_ORDER_NOT_BLOCKED'; END IF;

  RAISE NOTICE 'SALY_PHASE3|PASS|skill=SALY_CREATIVE_FACTORY|profile=PERFIL-UI-ARCHITECT';
END $postflight$;

COMMIT;
