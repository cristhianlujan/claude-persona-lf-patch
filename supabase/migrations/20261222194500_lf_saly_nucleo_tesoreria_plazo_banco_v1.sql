-- SALY Tesorería: plazo configurable para consultar al banco ante un abono incierto.
-- Decisiones del dueño 22/12/2026 Lima: plazo variable y configurable, 5 días de inicio (14:26); días hábiles (14:50).
-- Registra el parámetro y su dato. Sin DDL, sin publicar reglas y sin efecto en ejecución.
BEGIN;
DO $pre$
BEGIN
  IF EXISTS (SELECT 1 FROM saly.config_global WHERE scope = 'TESORERIA' AND config_key = 'CONSULTA_BANCO_PLAZO_DIAS_HABILES')
     OR EXISTS (SELECT 1 FROM saly.nucleo_parametros WHERE scope = 'TESORERIA' AND config_key = 'CONSULTA_BANCO_PLAZO_DIAS_HABILES')
     OR EXISTS (SELECT 1 FROM saly.nucleo_hechos WHERE codigo = 'tes_103_dias_desde_incierto') THEN
    RAISE EXCEPTION 'TES_PLAZO_BANCO_PREEXISTS_RECONCILE';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM saly.nucleo_familias WHERE codigo = 'TESORERIA_ABONOS' AND estado = 'ACTIVA') THEN
    RAISE EXCEPTION 'TES_PLAZO_BANCO_FAMILY_MISSING';
  END IF;
END $pre$;

INSERT INTO saly.config_global (scope, config_key, config_value, value_type, value_status, description, valid_from) VALUES
  ('TESORERIA', 'CONSULTA_BANCO_PLAZO_DIAS_HABILES', '5', 'INTEGER', 'REAL',
   'Días hábiles para obtener la respuesta del banco sobre un abono incierto. Valor inicial del dueño (22/12/2026), por ajustar cuando exista un indicador.', now());

INSERT INTO saly.nucleo_hechos (codigo, tipo_dato, unidad, descripcion) VALUES
  ('tes_103_dias_desde_incierto', 'integer', 'dias',
   'Días hábiles transcurridos desde que el abono quedó sin resultado confirmado.');

INSERT INTO saly.nucleo_familia_vocabulario (familia, hecho, origen) VALUES
  ('TESORERIA_ABONOS', 'tes_103_dias_desde_incierto', 'CURADO');

INSERT INTO saly.nucleo_parametros (scope, config_key, hecho, minimo, maximo, dueno) VALUES
  ('TESORERIA', 'CONSULTA_BANCO_PLAZO_DIAS_HABILES', 'tes_103_dias_desde_incierto', 1, NULL, 'PRODUCTO');

DO $post$
BEGIN
  IF saly.nucleo_param_valor_v1('TESORERIA.CONSULTA_BANCO_PLAZO_DIAS_HABILES') IS DISTINCT FROM '5'
     OR NOT EXISTS (SELECT 1 FROM saly.nucleo_parametros p
                      JOIN saly.nucleo_familia_vocabulario v ON v.hecho = p.hecho AND v.familia = 'TESORERIA_ABONOS'
                     WHERE p.scope = 'TESORERIA' AND p.config_key = 'CONSULTA_BANCO_PLAZO_DIAS_HABILES') THEN
    RAISE EXCEPTION 'TES_PLAZO_BANCO_READBACK_FAILED';
  END IF;
END $post$;
COMMIT;
