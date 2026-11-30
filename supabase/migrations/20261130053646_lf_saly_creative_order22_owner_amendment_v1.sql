-- Pedido 22 (Home compacto): enmienda del dueño para que quede bien armado.
-- El pedido original pedía el marcador S/ [DISPONIBLE] y no traía el texto del botón; se dibujaba con
-- S/ 575.00 y "Solicitar adelanto", que no estaban en el pedido (SALY_RENDER_ORDER_MALFORMED:Monto).
-- El dueño aprobó (30/11/2026 00:30 Lima) el texto ordenado propuesto con un único cambio: monto 590.
--  * creative_render_copy_v1.owner_amendment: texto literal aprobado por el dueño; cuenta como fuente literal.
--  * copy del pedido 22 registrado desde ese texto. No modifica creative_orders ni toca los pedidos 12 a 21.
BEGIN;

ALTER TABLE saly.creative_render_copy_v1 ADD COLUMN owner_amendment text
  CHECK (owner_amendment IS NULL OR length(btrim(owner_amendment)) > 20);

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
  v_base_literal text;
  v_amend text;
  v_visual jsonb := '{}'::jsonb;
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
    v_visual := k.visual;
    v_amend := k.owner_amendment;
    -- Pantalla en otro estado (p. ej. error) de un pedido base: sus textos pueden venir del pedido base.
    IF k.base_order_id IS NOT NULL THEN
      SELECT o.scope_json->>'literal_request' INTO v_base_literal
      FROM saly.creative_orders o WHERE o.id=k.base_order_id;
      IF v_base_literal IS NULL THEN RAISE EXCEPTION 'SALY_RENDER_ORDER_MALFORMED:BASE_ORDER_LITERAL_MISSING'; END IF;
    END IF;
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
  WHERE strpos(v_literal, part)=0
    AND (v_base_literal IS NULL OR strpos(v_base_literal, part)=0)
    AND (v_amend IS NULL OR strpos(v_amend, part)=0);
  IF v_bad IS NOT NULL THEN RAISE EXCEPTION 'SALY_RENDER_ORDER_MALFORMED:%', v_bad; END IF;

  v_tokens := saly.creative_render_tokens_v1(v_project);

  IF v_copy IS NULL OR v_cta_bg !~ '^#[0-9A-F]{6}$' OR v_cta_fg !~ '^#[0-9A-F]{6}$'
     OR v_w IS NULL OR v_h IS NULL OR v_logo_sha !~ '^[0-9a-f]{64}$'
     OR v_tokens IS NULL OR jsonb_typeof(v_tokens)<>'object'
  THEN RAISE EXCEPTION 'SALY_RENDER_SOURCE_SNAPSHOT_INCOMPLETE'; END IF;

  v_spec := jsonb_build_object(
    'schema_version','SALY_RENDER_SPEC_V3',
    'visual',v_visual,
    'owner_amendment',v_amend IS NOT NULL,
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

INSERT INTO saly.creative_render_copy_v1
  (order_id, copy, cta_bg, cta_fg, logo_source, logo_id, logo_sha256, source_note, owner_amendment)
SELECT 22,
  jsonb_build_object(
    'Saludo','Hola, Cristhian',
    'Disponible','Disponible para adelantar',
    'Monto','S/ 590.00',
    'Descuento','Próximo descuento 28 de noviembre',
    'CTA','Solicitar adelanto',
    'Ayuda','¿Necesitas ayuda? Contáctanos por chat'),
  '#008200', '#FFFFFF', 'saly.brand_assets', 9, b.sha256,
  'Dueño en chat 30/11/2026 00:30 Lima: aprueba el texto ordenado propuesto; único cambio, monto 590.',
  $am$"Hola, Cristhian" / "Disponible para adelantar" / "S/ 590.00" / "Próximo descuento 28 de noviembre" / botón "Solicitar adelanto" / accesos (solo íconos, sin texto): mi disponible · cuándo me descuentan · Saly Rewards · Más opciones / "¿Necesitas ayuda? Contáctanos por chat". Estado Uso habitual, sin banner. Barra inferior Inicio/Historial/Explorar/Perfil.$am$
FROM saly.brand_assets b WHERE b.id = 9;

DO $readback$
DECLARE v jsonb;
BEGIN
  v := saly.creative_render_spec_v1(22);
  IF v#>>'{copy,Monto}' <> 'S/ 590.00' OR v#>>'{copy,CTA}' <> 'Solicitar adelanto'
     OR v->>'owner_amendment' <> 'true' OR v->>'business' <> 'SALY-001' OR v->>'cta_bg' <> '#008200'
  THEN RAISE EXCEPTION 'ORDER22_AMENDMENT_READBACK'; END IF;
  v := saly.creative_render_spec_v1(11);
  IF v->>'owner_amendment' <> 'false' THEN RAISE EXCEPTION 'ORDER22_AMENDMENT_READBACK_11'; END IF;
  v := saly.creative_render_spec_v1(23);
  IF v->>'business' <> 'LF' THEN RAISE EXCEPTION 'ORDER22_AMENDMENT_READBACK_23'; END IF;
  IF EXISTS (SELECT 1 FROM saly.creative_render_authorizations_v1 WHERE order_id BETWEEN 12 AND 21)
  THEN RAISE EXCEPTION 'ORDER22_AMENDMENT_FROZEN_ORDERS_TOUCHED'; END IF;
  RAISE NOTICE 'SALY_ORDER22_AMENDMENT|PASS|22=S/ 590.00|11=OK|23=OK';
END
$readback$;

COMMIT;
