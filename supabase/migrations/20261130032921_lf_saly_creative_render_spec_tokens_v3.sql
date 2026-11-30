-- Spec de render v3:
--  1) lleva todos los tokens de color ACTIVOS del negocio del pedido (saly.v_identity_current,
--     alias {..} resueltos) para que el renderer no use colores escritos a mano;
--  2) control de estructura del pedido: todo texto que se dibuja debe ser literal del pedido
--     (scope_json.literal_request). Si no, SALY_RENDER_ORDER_MALFORMED:<componentes>.
BEGIN;

CREATE OR REPLACE FUNCTION saly.creative_render_tokens_v1(p_project_code text)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'saly', 'pg_temp'
AS $function$
  WITH raw AS (
    SELECT regexp_replace(element_code,
             '^(candidate\.saly_ds_v1\.|candidate\.saly_home_v3\.|lf\.source\.colors\.)','') AS k,
           coalesce(value_json->'value'->>'hex_value', value_json->>'value') AS v
    FROM saly.v_identity_current
    WHERE project_code = p_project_code AND family = 'COLOR'),
  r1 AS (SELECT a.k, coalesce(b.v, a.v) AS v FROM raw a
         LEFT JOIN raw b ON a.v ~ '^\{.*\}$' AND b.k = btrim(a.v, '{}')),
  r2 AS (SELECT a.k, coalesce(b.v, a.v) AS v FROM r1 a
         LEFT JOIN r1 b ON a.v ~ '^\{.*\}$' AND b.k = btrim(a.v, '{}'))
  SELECT jsonb_object_agg(k, upper(v)) FROM r2 WHERE v ~* '^#[0-9a-f]{6}$';
$function$;
REVOKE ALL ON FUNCTION saly.creative_render_tokens_v1(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION saly.creative_render_tokens_v1(text) TO service_role;

CREATE OR REPLACE FUNCTION saly.creative_render_spec_v1(p_order_id bigint)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'saly', 'pg_temp'
AS $function$
DECLARE
  a saly.creative_render_authorizations_v1%ROWTYPE;
  k saly.creative_render_copy_v1%ROWTYPE;
  s jsonb;
  v_literal text;
  v_project text;
  v_copy jsonb;
  v_tokens jsonb;
  v_bad text;
  v_w integer; v_h integer;
  v_cta_bg text; v_cta_fg text; v_brand text; v_logo_sha text; v_logo_id bigint;
  v_spec jsonb;
BEGIN
  SELECT * INTO a FROM saly.creative_render_authorizations_v1 WHERE order_id=p_order_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'SALY_RENDER_ORDER_NOT_AUTHORIZED:%', p_order_id; END IF;

  SELECT r.input_snapshot INTO s
  FROM saly.creative_runs r
  WHERE r.id=a.source_run_id AND r.order_id=a.order_id AND r.item_id=a.item_id;
  IF s IS NULL THEN RAISE EXCEPTION 'SALY_RENDER_SOURCE_SNAPSHOT_MISSING'; END IF;

  SELECT o.scope_json->>'literal_request', p.codigo INTO v_literal, v_project
  FROM saly.creative_orders o JOIN saly.proyecto p ON p.id=o.project_id
  WHERE o.id=p_order_id;
  IF v_literal IS NULL OR v_project IS NULL THEN RAISE EXCEPTION 'SALY_RENDER_ORDER_MALFORMED:LITERAL_REQUEST_MISSING'; END IF;

  SELECT * INTO k FROM saly.creative_render_copy_v1 WHERE order_id=p_order_id;

  IF k.order_id IS NOT NULL THEN
    v_copy := k.copy;
    v_cta_bg := k.cta_bg; v_cta_fg := k.cta_fg; v_brand := k.cta_bg;
    v_logo_sha := k.logo_sha256; v_logo_id := k.logo_id;
    v_w := coalesce((s#>>'{screen_spec,width}')::integer,
                    (s#>>'{screen_spec,visual_blueprint,output,dimensions,0}')::integer);
    v_h := coalesce((s#>>'{screen_spec,height}')::integer,
                    (s#>>'{screen_spec,visual_blueprint,output,dimensions,1}')::integer);
  ELSE
    SELECT jsonb_object_agg(e->>'component', e->>'value') INTO v_copy
    FROM jsonb_array_elements(s#>'{screen_spec,visual_blueprint,copy_locked,overrides}') e;
    v_cta_bg := s#>>'{visual_contract,official_cta,background}';
    v_cta_fg := s#>>'{visual_contract,official_cta,foreground}';
    v_brand := s#>>'{visual_contract,brand_color,value}';
    v_logo_id := 9;
    v_logo_sha := (SELECT b.sha256 FROM saly.brand_assets b WHERE b.id=9);
    v_w := (s#>>'{screen_spec,visual_blueprint,output,dimensions,0}')::integer;
    v_h := (s#>>'{screen_spec,visual_blueprint,output,dimensions,1}')::integer;
  END IF;

  -- Estructura: cada texto (o cada parte unida con " · ") debe estar escrito en el pedido.
  SELECT string_agg(DISTINCT e.key, ',' ORDER BY e.key) INTO v_bad
  FROM jsonb_each_text(coalesce(v_copy,'{}'::jsonb)) e,
       LATERAL unnest(string_to_array(e.value, ' · ')) part
  WHERE strpos(v_literal, part)=0;
  IF v_bad IS NOT NULL THEN RAISE EXCEPTION 'SALY_RENDER_ORDER_MALFORMED:%', v_bad; END IF;

  v_tokens := saly.creative_render_tokens_v1(v_project);

  IF v_copy IS NULL OR v_cta_bg !~ '^#[0-9A-F]{6}$' OR v_cta_fg !~ '^#[0-9A-F]{6}$'
     OR v_w IS NULL OR v_h IS NULL OR v_logo_sha !~ '^[0-9a-f]{64}$'
     OR v_tokens IS NULL OR jsonb_typeof(v_tokens)<>'object'
  THEN RAISE EXCEPTION 'SALY_RENDER_SOURCE_SNAPSHOT_INCOMPLETE'; END IF;

  v_spec := jsonb_build_object(
    'schema_version','SALY_RENDER_SPEC_V3',
    'order_id',a.order_id,
    'item_id',a.item_id,
    'source_run_id',a.source_run_id,
    'layout',a.layout,
    'business',v_project,
    'width',v_w,
    'height',v_h,
    'copy',v_copy,
    'cta_bg',v_cta_bg,
    'cta_fg',v_cta_fg,
    'brand',v_brand,
    'tokens',v_tokens,
    'tokens_source','saly.v_identity_current',
    'order_structure','ORDER_STRUCTURE_V1_ALL_TEXT_LITERAL',
    'logo_asset_id',v_logo_id,
    'logo_sha256',v_logo_sha,
    'restrictions',s#>'{screen_spec,visual_blueprint,restrictions}'
  );
  RETURN v_spec || jsonb_build_object(
    'spec_sha256', encode(sha256(convert_to(v_spec::text,'UTF8')),'hex'));
END
$function$;
REVOKE ALL ON FUNCTION saly.creative_render_spec_v1(bigint) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION saly.creative_render_spec_v1(bigint) TO service_role;

DO $readback$
DECLARE v jsonb; v_err text := NULL;
BEGIN
  v := saly.creative_render_spec_v1(11);
  IF v->>'schema_version'<>'SALY_RENDER_SPEC_V3' OR v->>'business'<>'SALY-001'
     OR v#>>'{tokens,semantic.color.text.primary}'<>'#081631'
     OR v#>>'{tokens,semantic.color.action.primary.bg}'<>v->>'cta_bg'
  THEN RAISE EXCEPTION 'SPEC_V3_READBACK_11'; END IF;

  v := saly.creative_render_spec_v1(23);
  IF v->>'business'<>'LF' OR v#>>'{tokens,green_action}'<>v->>'cta_bg'
     OR v#>>'{tokens,navy_core}'<>'#0F172A'
  THEN RAISE EXCEPTION 'SPEC_V3_READBACK_23'; END IF;

  -- Pedido 22: su monto "S/ 575.00" no está en el pedido (el dueño pidió S/ [DISPONIBLE]).
  BEGIN
    PERFORM saly.creative_render_spec_v1(22);
  EXCEPTION WHEN OTHERS THEN v_err := SQLERRM;
  END;
  IF v_err IS DISTINCT FROM 'SALY_RENDER_ORDER_MALFORMED:Monto'
  THEN RAISE EXCEPTION 'SPEC_V3_READBACK_22:%', coalesce(v_err,'NO_ERROR'); END IF;

  -- La skill pasó a v1.4 (#4898): revisión vinculada en el registro del Router.
  UPDATE public.lf_skill_selection_registry_v1
  SET source_revision='gitblob:197ad6fa81072ae4a8e105b92c150790c47c47ca'
  WHERE skill_code='SALY_CREATIVE_FACTORY'
    AND source_revision='gitblob:cdb225f69a75a42aa812f13d2bf0fb2aed721790';
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1
      WHERE skill_code='SALY_CREATIVE_FACTORY'
        AND source_revision='gitblob:197ad6fa81072ae4a8e105b92c150790c47c47ca')
  THEN RAISE EXCEPTION 'SPEC_V3_SKILL_REVISION_DRIFT'; END IF;

  RAISE NOTICE 'SALY_RENDER_SPEC_V3|PASS|11=OK|23=OK|22=MALFORMED:Monto';
END
$readback$;

COMMIT;
