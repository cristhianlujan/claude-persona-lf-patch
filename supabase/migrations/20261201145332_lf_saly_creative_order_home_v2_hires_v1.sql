-- Pedido nuevo: mismo inicio SALY v2 con aviso del pedido 24 (textos de la imagen de referencia del dueño), en alta
-- resolución 1170x2532 (tamaño real de iPhone) a pedido del dueño 01/12/2026 09:44 Lima. El pedido 24 (390x844) es
-- inmutable, por eso es un pedido nuevo.
BEGIN;

DO $create$
DECLARE v_order bigint; v_item bigint; v_logo text;
  v_literal text := $lit$Inicio SALY con aviso de adelanto en proceso (referencia del dueño 01/12/2026). Textos: "Hola, Cristhian" / aviso "Tu adelanto está en proceso" "Estamos procesando tu abono de S/ 299.00." enlace "Ver estado" / "Disponible para adelantar" "S/ 575.00" / botón "Solicitar adelanto" / "Próximo descuento" "28 de nov." / accesos con nombre: "Mi disponible" "Mis adelantos" "Saly Plus" "Saly Rewards" / barra inferior "Inicio" "Historial" "Explorar" "Perfil".$lit$;
BEGIN
  SELECT order_id, item_id INTO v_order, v_item FROM saly.creative_order_create_v1(
    2, 5, 'SALY_HOME_V2_AVISO_HIRES_20261201', 'SALY_HOME_V2_AVISO_HIRES_20261201', 'Inicio SALY v2 con aviso (alta resolución 1170x2532)',
    'CHAT_USER',
    jsonb_build_object('module','Home','queue_mode','SERIAL_V1','state_code','ADELANTO_EN_PROCESO','review_only',false,
                       'literal_origin','OWNER_REFERENCE_IMAGE','literal_request',v_literal),
    'SALY_HOME_V2_AVISO_HIRES_SCREEN_01', 'Inicio SALY v2 con aviso (alta resolución 1170x2532)',
    '{}'::jsonb, '{}'::jsonb);

  INSERT INTO saly.creative_render_authorizations_v1 (order_id, item_id, source_run_id, layout, authorized_by, reason)
  VALUES (v_order, v_item, NULL, 'HOME_SALY_V2', 'OWNER_20261201_0944',
          'Mismo inicio del pedido 24 en alta resolución 1170x2532; dueño: «prueba(lo) para ver qué tal queda».');

  SELECT sha256 INTO v_logo FROM saly.brand_assets WHERE id=9;
  INSERT INTO saly.creative_render_copy_v1
    (order_id, copy, visual, base_order_id, cta_bg, cta_fg, logo_source, logo_id, logo_sha256, source_note, width, height)
  VALUES (v_order,
    $j${"Saludo": "Hola, Cristhian", "Aviso": "Tu adelanto está en proceso", "AvisoDetalle": "Estamos procesando tu abono de S/ 299.00.", "AvisoAccion": "Ver estado", "Disponible": "Disponible para adelantar", "Monto": "S/ 575.00", "CTA": "Solicitar adelanto", "Descuento": "Próximo descuento", "DescuentoFecha": "28 de nov.", "Acceso1": "Mi disponible", "Acceso2": "Mis adelantos", "Acceso3": "Saly Plus", "Acceso4": "Saly Rewards", "Nav1": "Inicio", "Nav2": "Historial", "Nav3": "Explorar", "Nav4": "Perfil"}$j$::jsonb,
    '{}'::jsonb, NULL, '#008200', '#FFFFFF', 'saly.brand_assets', 9, v_logo,
    'Textos de la imagen de referencia del dueño (01/12/2026 09:02 Lima). Claude. Alta resolución por pedido del dueño 09:44 Lima.', 1170, 2532);
END
$create$;

DO $readback$
DECLARE v_id bigint; v jsonb;
BEGIN
  SELECT id INTO v_id FROM saly.creative_orders WHERE code='SALY_HOME_V2_AVISO_HIRES_20261201';
  v := saly.creative_render_spec_v1(v_id);
  IF v->>'layout' <> 'HOME_SALY_V2' OR v#>>'{copy,Aviso}' <> 'Tu adelanto está en proceso'
     OR v#>>'{copy,Monto}' <> 'S/ 575.00' OR (v->>'width')::int <> 1170 OR (v->>'height')::int <> 2532 OR v->>'business' <> 'SALY-001'
  THEN RAISE EXCEPTION 'SALY_ORDER_HOME_V2_HIRES_READBACK'; END IF;
  RAISE NOTICE 'SALY_ORDER_HOME_V2_HIRES|PASS|order=%', v_id;
END
$readback$;

COMMIT;
