-- Habilita en el canal directo los pedidos 12 a 21 del flujo de adelanto (antes congelados).
-- El dueño respondió "continua" (30/11/2026 02:08 Lima) a la propuesta de descongelarlos y registrarlos.
--  * creative_render_authorizations_v1.source_run_id admite NULL: un pedido sin corrida previa se dibuja
--    solo desde creative_render_copy_v1 (que debe traer copy y tamaño).
--  * creative_render_copy_v1.width/height: tamaño de la pantalla cuando no hay corrida.
--  * Copy y visual de 12 a 21: textos literales de cada pedido (verificados 88/88 contra literal_request);
--    18 y 19 son estados de error de 11 y 12 (base_order_id); 21 es una hoja con sus propios textos.
-- No modifica creative_orders ni creative_order_items.
BEGIN;

ALTER TABLE saly.creative_render_authorizations_v1 ALTER COLUMN source_run_id DROP NOT NULL;
ALTER TABLE saly.creative_render_copy_v1
  ADD COLUMN width integer,
  ADD COLUMN height integer,
  ADD CONSTRAINT creative_render_copy_size_v1 CHECK (
    (width IS NULL AND height IS NULL) OR (width BETWEEN 200 AND 4000 AND height BETWEEN 200 AND 4000));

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

  IF a.source_run_id IS NULL THEN
    s := '{}'::jsonb;  -- pedido sin corrida previa: todo sale de creative_render_copy_v1
  ELSE
    SELECT r.input_snapshot INTO s
    FROM saly.creative_runs r
    WHERE r.id=a.source_run_id AND r.order_id=a.order_id AND r.item_id=a.item_id;
    IF s IS NULL THEN RAISE EXCEPTION 'SALY_RENDER_SOURCE_SNAPSHOT_MISSING'; END IF;
  END IF;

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
    v_w := coalesce(k.width, (s#>>'{screen_spec,width}')::integer,
                    (s#>>'{screen_spec,visual_blueprint,output,dimensions,0}')::integer);
    v_h := coalesce(k.height, (s#>>'{screen_spec,height}')::integer,
                    (s#>>'{screen_spec,visual_blueprint,output,dimensions,1}')::integer);
  ELSIF a.source_run_id IS NULL THEN
    RAISE EXCEPTION 'SALY_RENDER_ORDER_MALFORMED:COPY_MISSING';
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
  (order_id, copy, visual, base_order_id, cta_bg, cta_fg, logo_source, logo_id, logo_sha256, source_note, width, height)
SELECT v.order_id, v.copy, v.visual, v.base_order_id, '#008200', '#FFFFFF', 'saly.brand_assets', 9, b.sha256,
       'Textos literales del pedido (y de su pedido base si es un estado de error). Claude, 30/11/2026.', 390, 844
FROM (VALUES
  (12, $j${"Titulo": "Verifica tu solicitud", "Subtitulo": "Confirma los detalles y valida tu identidad.", "Fila1": "Vas a recibir  S/ 299.00", "Fila2": "Comisión + IGV  S/ 9.90", "Fila3": "Descuento en planilla  S/ 308.90", "Fila4": "Fecha de descuento  28 nov", "OtpLabel": "Código de verificación", "OtpTexto": "Enviamos un código de 6 dígitos a tu correo:", "OtpDestino": "c•••••n@tuempresa.com", "Reenvio": "¿No lo recibiste?", "ReenvioAccion": "Reenviar (60 s)", "CTA": "Confirmar adelanto"}$j$::jsonb, $j${}$j$::jsonb, NULL),
  (13, $j${"Titulo": "Solicitud recibida", "Mensaje": "Tu adelanto ingresó a la cola de abonos.", "Mensaje2": "Tu abono se procesará en los próximos 5 minutos", "Mensaje3": "Te avisaremos cuando se complete o si hay alguna novedad.", "CTA": "Ver seguimiento", "Enlace": "Volver al inicio"}$j$::jsonb, $j${"icon": "processing"}$j$::jsonb, NULL),
  (14, $j${"Titulo": "Seguimiento del adelanto", "Subtitulo": "Revisa el estado de tu abono en tiempo real.", "Fila1": "Recibes S/ 299.00", "Fila2": "Descuento en planilla S/ 308.90", "Fila3": "Fecha: 28 nov", "Paso1T": "Solicitud confirmada", "Paso1D": "Hoy, 9:41 a. m.", "Paso2T": "En proceso", "Paso2D": "Tu abono se está generando.", "Paso3T": "Abono en tu cuenta", "Paso3D": "Te avisaremos cuando se complete.", "NotaT": "Tiempo estimado:", "NotaV": "próximos 5 minutos"}$j$::jsonb, $j${"steps": ["done", "active", "pending"]}$j$::jsonb, NULL),
  (15, $j${"Titulo": "¡Abono exitoso!", "Mensaje": "Tu dinero ya está en tu cuenta.", "Fila1": "Recibiste  S/ 299.00", "Fila2": "Descuento en planilla  S/ 308.90", "Fila3": "Fecha de descuento  28 nov", "FilaAccion": "Ver comprobante"}$j$::jsonb, $j${"icon": "success"}$j$::jsonb, NULL),
  (16, $j${"Titulo": "Abono reprogramado", "Subtitulo": "No pudimos completar tu abono.", "Paso1T": "Solicitud confirmada", "Paso1D": "Hoy, 9:41 a. m.", "Paso2T": "Intento de abono no completado", "Paso2D": "Tu banco rechazó la operación.", "Paso3T": "Próximo intento de abono", "Paso3D": "Hoy, 11:30 a. m."}$j$::jsonb, $j${"steps": ["done", "error", "warn"]}$j$::jsonb, NULL),
  (17, $j${"Titulo": "Aún en proceso", "Subtitulo": "Tu abono sigue en cola.", "Paso1T": "Solicitud confirmada", "Paso1D": "Hoy, 9:41 a. m.", "Paso2T": "En proceso", "Paso2D": "Estamos generando tu abono.", "Paso3T": "Abono en tu cuenta", "Paso3D": "Te avisaremos cuando se complete.", "NotaT": "Próximo abono estimado", "NotaV": "Hoy, 12:00 p. m.", "Nota2": "El tiempo puede variar según la validación de tu banco."}$j$::jsonb, $j${"steps": ["done", "active", "pending"]}$j$::jsonb, NULL),
  (18, $j${"CTA": "Corregir monto", "Title": "Solicitar adelanto", "Maximo": "S/ 555.10 Máximo", "Tarifa": "Hasta S/ 300 pagas S/ 9.90 de comisión + IGV", "Comision": "Comisión + IGV  S/ 9.90", "Pregunta": "¿Cuánto necesitas?", "Restante": "Disponible restante  S/ 266.10", "OtroMonto": "Ingresa otro monto · S/ 299", "Tarifario": "Ver tarifario", "Disponible": "Disponible: S/ 575.00", "Emergencia": "S/ 20 Emergencia", "Recomendado": "S/ 299 Recomendado", "Error": "Monto no disponible", "ErrorDetalle": "Ingresa un monto menor o igual a tu disponible de S/ 575.00."}$j$::jsonb, $j${"field_error": true}$j$::jsonb, 11),
  (19, $j${"Titulo": "Verifica tu solicitud", "Subtitulo": "Confirma los detalles y valida tu identidad.", "Fila1": "Vas a recibir  S/ 299.00", "Fila2": "Comisión + IGV  S/ 9.90", "Fila3": "Descuento en planilla  S/ 308.90", "Fila4": "Fecha de descuento  28 nov", "OtpLabel": "Código de verificación", "OtpTexto": "Enviamos un código de 6 dígitos a tu correo:", "OtpDestino": "c•••••n@tuempresa.com", "Reenvio": "¿No lo recibiste?", "ReenvioAccion": "Reenviar (60 s)", "CTA": "Confirmar adelanto", "Error": "Código incorrecto", "ErrorDetalle": "Revisa los 6 dígitos e inténtalo de nuevo."}$j$::jsonb, $j${"otp_error": true}$j$::jsonb, 12),
  (20, $j${"Titulo": "No pudimos procesar tu solicitud", "Mensaje": "Revisa tu conexión e inténtalo nuevamente.", "CTA": "Reintentar"}$j$::jsonb, $j${"icon": "error"}$j$::jsonb, NULL),
  (21, $j${"Titulo": "Seguimiento del adelanto", "Paso1T": "Intento de abono no completado", "Paso1D": "Tu tarjeta está bloqueada por tu banco.", "HojaTitulo": "Tu tarjeta está bloqueada", "HojaTexto": "El banco rechazó el intento de abono por este motivo.", "HojaPregunta": "¿Qué puedes hacer?", "Hoja1": "Revisa el estado de tu tarjeta en la aplicación de tu banco.", "Hoja2": "Contacta a tu banco para desbloquearla.", "Hoja3": "Tu solicitud sigue activa y se procesará en el próximo horario programado.", "HojaAviso": "No necesitas solicitar otro adelanto ni volver a pagar una comisión por este intento.", "CTA": "Entendido"}$j$::jsonb, $j${"steps": ["error"], "sheet": true}$j$::jsonb, NULL)
) AS v(order_id, copy, visual, base_order_id)
CROSS JOIN saly.brand_assets b WHERE b.id = 9;

INSERT INTO saly.creative_render_authorizations_v1
  (order_id, item_id, source_run_id, layout, authorized_by, reason)
VALUES
  (12, 16, NULL, 'FLOW_VERIFY_OTP_V1', 'OWNER_20261130_0208', 'Habilitar en vivo por /generar (dueño: "continua" tras proponer descongelar 12 a 21).'),
  (13, 17, NULL, 'FLOW_RESULT_V1', 'OWNER_20261130_0208', 'Habilitar en vivo por /generar (dueño: "continua" tras proponer descongelar 12 a 21).'),
  (14, 18, NULL, 'FLOW_TIMELINE_V1', 'OWNER_20261130_0208', 'Habilitar en vivo por /generar (dueño: "continua" tras proponer descongelar 12 a 21).'),
  (15, 19, NULL, 'FLOW_RESULT_V1', 'OWNER_20261130_0208', 'Habilitar en vivo por /generar (dueño: "continua" tras proponer descongelar 12 a 21).'),
  (16, 20, NULL, 'FLOW_TIMELINE_V1', 'OWNER_20261130_0208', 'Habilitar en vivo por /generar (dueño: "continua" tras proponer descongelar 12 a 21).'),
  (17, 21, NULL, 'FLOW_TIMELINE_V1', 'OWNER_20261130_0208', 'Habilitar en vivo por /generar (dueño: "continua" tras proponer descongelar 12 a 21).'),
  (18, 22, NULL, 'SOLICITAR_ADELANTO_V1', 'OWNER_20261130_0208', 'Habilitar en vivo por /generar (dueño: "continua" tras proponer descongelar 12 a 21).'),
  (19, 23, NULL, 'FLOW_VERIFY_OTP_V1', 'OWNER_20261130_0208', 'Habilitar en vivo por /generar (dueño: "continua" tras proponer descongelar 12 a 21).'),
  (20, 24, NULL, 'FLOW_RESULT_V1', 'OWNER_20261130_0208', 'Habilitar en vivo por /generar (dueño: "continua" tras proponer descongelar 12 a 21).'),
  (21, 25, NULL, 'FLOW_TIMELINE_V1', 'OWNER_20261130_0208', 'Habilitar en vivo por /generar (dueño: "continua" tras proponer descongelar 12 a 21).');

DO $readback$
DECLARE v jsonb; n int;
BEGIN
  FOR n IN 12..21 LOOP
    v := saly.creative_render_spec_v1(n);
    IF (v->>'width')::int <> 390 OR (v->>'height')::int <> 844 OR v->>'business' <> 'SALY-001'
       OR v->>'cta_bg' <> '#008200' OR v->'tokens' IS NULL
    THEN RAISE EXCEPTION 'ORDERS_12_21_READBACK:%', n; END IF;
  END LOOP;
  IF saly.creative_render_spec_v1(19)->'visual' <> '{"otp_error": true}'::jsonb
     OR saly.creative_render_spec_v1(14)#>>'{visual,steps,1}' <> 'active'
     OR saly.creative_render_spec_v1(18)#>>'{copy,CTA}' <> 'Corregir monto'
  THEN RAISE EXCEPTION 'ORDERS_12_21_READBACK_VISUAL'; END IF;
  IF saly.creative_render_spec_v1(22)#>>'{copy,Monto}' <> 'S/ 590.00'
     OR saly.creative_render_spec_v1(23)->>'business' <> 'LF'
     OR saly.creative_render_spec_v1(11)->>'layout' <> 'SOLICITAR_ADELANTO_V1'
  THEN RAISE EXCEPTION 'ORDERS_12_21_READBACK_PRIOR'; END IF;
  RAISE NOTICE 'SALY_RENDER_ORDERS_12_21|PASS|10 specs OK|11,22,23 OK';
END
$readback$;

COMMIT;
