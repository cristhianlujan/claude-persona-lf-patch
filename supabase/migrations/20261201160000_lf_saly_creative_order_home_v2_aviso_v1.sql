-- Pedido nuevo: inicio SALY v2 con aviso de adelanto en proceso, según la imagen de referencia que envió el
-- dueño el 01/12/2026 09:02 Lima («Yo lo veo mejor con este diseño»). El pedido 22 es inmutable (TERMINADO y
-- copy append-only), por eso es un pedido nuevo. Todos los textos salen de la imagen del dueño.
BEGIN;

DO $create$
DECLARE v_order bigint; v_item bigint; v_logo text;
  v_literal text := $lit$Inicio SALY con aviso de adelanto en proceso (referencia del dueño 01/12/2026). Textos: "Hola, Cristhian" / aviso "Tu adelanto está en proceso" "Estamos procesando tu abono de S/ 299.00." enlace "Ver estado" / "Disponible para adelantar" "S/ 575.00" / botón "Solicitar adelanto" / "Próximo descuento" "28 de nov." / accesos con nombre: "Mi disponible" "Mis adelantos" "Saly Plus" "Saly Rewards" / barra inferior "Inicio" "Historial" "Explorar" "Perfil".$lit$;
BEGIN
  SELECT order_id, item_id INTO v_order, v_item FROM saly.creative_order_create_v1(
    2, 5, 'SALY_HOME_V2_AVISO_20261201', 'SALY_HOME_V2_AVISO_20261201', 'Inicio SALY v2 con aviso de adelanto en proceso',
    'CHAT_USER',
    jsonb_build_object('module','Home','queue_mode','SERIAL_V1','state_code','ADELANTO_EN_PROCESO','review_only',false,
                       'literal_origin','OWNER_REFERENCE_IMAGE','literal_request',v_literal),
    'SALY_HOME_V2_AVISO_SCREEN_01', 'Inicio SALY v2 con aviso de adelanto en proceso',
    '{}'::jsonb, '{}'::jsonb);

  INSERT INTO saly.creative_render_authorizations_v1 (order_id, item_id, source_run_id, layout, authorized_by, reason)
  VALUES (v_order, v_item, NULL, 'HOME_SALY_V2', 'OWNER_REF_20261201_0902',
          'Dueño envió la imagen de referencia del inicio con aviso de adelanto en proceso: «Yo lo veo mejor con este diseño».');

  SELECT sha256 INTO v_logo FROM saly.brand_assets WHERE id=9;
  INSERT INTO saly.creative_render_copy_v1
    (order_id, copy, visual, base_order_id, cta_bg, cta_fg, logo_source, logo_id, logo_sha256, source_note, width, height)
  VALUES (v_order,
    $j${"Saludo": "Hola, Cristhian", "Aviso": "Tu adelanto está en proceso", "AvisoDetalle": "Estamos procesando tu abono de S/ 299.00.", "AvisoAccion": "Ver estado", "Disponible": "Disponible para adelantar", "Monto": "S/ 575.00", "CTA": "Solicitar adelanto", "Descuento": "Próximo descuento", "DescuentoFecha": "28 de nov.", "Acceso1": "Mi disponible", "Acceso2": "Mis adelantos", "Acceso3": "Saly Plus", "Acceso4": "Saly Rewards", "Nav1": "Inicio", "Nav2": "Historial", "Nav3": "Explorar", "Nav4": "Perfil"}$j$::jsonb,
    '{}'::jsonb, NULL, '#008200', '#FFFFFF', 'saly.brand_assets', 9, v_logo,
    'Textos de la imagen de referencia del dueño (01/12/2026 09:02 Lima). Claude.', 390, 844);
END
$create$;

DO $readback$
DECLARE v_id bigint; v jsonb;
BEGIN
  SELECT id INTO v_id FROM saly.creative_orders WHERE code='SALY_HOME_V2_AVISO_20261201';
  v := saly.creative_render_spec_v1(v_id);
  IF v->>'layout' <> 'HOME_SALY_V2' OR v#>>'{copy,Aviso}' <> 'Tu adelanto está en proceso'
     OR v#>>'{copy,Monto}' <> 'S/ 575.00' OR (v->>'width')::int <> 390 OR v->>'business' <> 'SALY-001'
  THEN RAISE EXCEPTION 'SALY_ORDER_HOME_V2_READBACK'; END IF;
  RAISE NOTICE 'SALY_ORDER_HOME_V2_AVISO|PASS|order=%', v_id;
END
$readback$;

COMMIT;
