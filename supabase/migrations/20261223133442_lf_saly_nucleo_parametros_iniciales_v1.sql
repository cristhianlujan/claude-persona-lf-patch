-- SALY: valores iniciales de cinco parámetros. Decisión del dueño 23/12/2026 08:28 Lima.
-- Solo agrega datos de configuración. Sin DDL, sin publicar reglas y sin efecto en ejecución.
BEGIN;
DO $pre$
BEGIN
  IF EXISTS (SELECT 1 FROM saly.config_global WHERE (scope, config_key) IN (
      ('TESORERIA', 'OBSERVACION_PLAZO_DIAS_HABILES'),
      ('TESORERIA', 'OCR_CONFIANZA_MINIMA'),
      ('TESORERIA', 'AVISO_REINTENTO_MINUTOS'),
      ('MOTOR_ABONOS', 'DESEMPATE_PERIODO_DIAS'),
      ('BIOMETRIA', 'EVIDENCIA_IDENTIDAD_VIGENCIA_ANIOS')))
     OR EXISTS (SELECT 1 FROM saly.nucleo_parametros WHERE (scope, config_key) IN (
      ('TESORERIA', 'OBSERVACION_PLAZO_DIAS_HABILES'),
      ('TESORERIA', 'OCR_CONFIANZA_MINIMA'),
      ('TESORERIA', 'AVISO_REINTENTO_MINUTOS'),
      ('MOTOR_ABONOS', 'DESEMPATE_PERIODO_DIAS'),
      ('BIOMETRIA', 'EVIDENCIA_IDENTIDAD_VIGENCIA_ANIOS'))) THEN
    RAISE EXCEPTION 'SALY_PARAM_INI_PREEXISTS_RECONCILE';
  END IF;
END $pre$;

INSERT INTO saly.config_global (scope, config_key, config_value, value_type, value_status, description, valid_from) VALUES
  ('TESORERIA', 'OBSERVACION_PLAZO_DIAS_HABILES', '1', 'INTEGER', 'REAL',
   'SALY-TES-018. Días hábiles que una solicitud puede seguir observada antes de avisar al jefe de Tesorería. Al vencer no se rechaza ni se paga sola. Valor inicial del dueño (23/12/2026), por ajustar con la operación real.', now()),
  ('TESORERIA', 'OCR_CONFIANZA_MINIMA', '0.95', 'DECIMAL', 'REAL',
   'SALY-TES-045. Confianza mínima, de 0 a 1, al leer un dato del voucher. Por debajo, una persona lo ingresa a mano. Valor inicial del dueño (23/12/2026), por ajustar con la operación real.', now()),
  ('TESORERIA', 'AVISO_REINTENTO_MINUTOS', '5', 'INTEGER', 'REAL',
   'SALY-TES-052. Minutos de espera antes de reintentar la entrega de un aviso que falló. Valor inicial del dueño (23/12/2026), por ajustar con la operación real.', now()),
  ('MOTOR_ABONOS', 'DESEMPATE_PERIODO_DIAS', '30', 'INTEGER', 'REAL',
   'SALY-MAB-018. Últimos días en que se cuentan los abonos confirmados por canal para desempatar. Valor inicial del dueño (23/12/2026), por ajustar con la operación real.', now()),
  ('BIOMETRIA', 'EVIDENCIA_IDENTIDAD_VIGENCIA_ANIOS', '1', 'INTEGER', 'REAL',
   'SALY-ONB-018. Años que vale la evidencia de identidad para revalidar sin repetir el escaneo. Vence antes si vence el documento. No es el plazo de retención. Valor inicial del dueño (23/12/2026), por ajustar con la operación real.', now());

INSERT INTO saly.nucleo_parametros (scope, config_key, hecho, minimo, maximo, dueno) VALUES
  ('TESORERIA', 'OBSERVACION_PLAZO_DIAS_HABILES', NULL, 1, NULL, 'PRODUCTO'),
  ('TESORERIA', 'OCR_CONFIANZA_MINIMA', NULL, 0, 1, 'PRODUCTO'),
  ('TESORERIA', 'AVISO_REINTENTO_MINUTOS', NULL, 1, NULL, 'PRODUCTO'),
  ('MOTOR_ABONOS', 'DESEMPATE_PERIODO_DIAS', NULL, 1, NULL, 'PRODUCTO'),
  ('BIOMETRIA', 'EVIDENCIA_IDENTIDAD_VIGENCIA_ANIOS', NULL, 1, NULL, 'PRODUCTO');

DO $post$
BEGIN
  IF saly.nucleo_param_valor_v1('TESORERIA.OBSERVACION_PLAZO_DIAS_HABILES') IS DISTINCT FROM '1'
     OR saly.nucleo_param_valor_v1('TESORERIA.OCR_CONFIANZA_MINIMA') IS DISTINCT FROM '0.95'
     OR saly.nucleo_param_valor_v1('TESORERIA.AVISO_REINTENTO_MINUTOS') IS DISTINCT FROM '5'
     OR saly.nucleo_param_valor_v1('MOTOR_ABONOS.DESEMPATE_PERIODO_DIAS') IS DISTINCT FROM '30'
     OR saly.nucleo_param_valor_v1('BIOMETRIA.EVIDENCIA_IDENTIDAD_VIGENCIA_ANIOS') IS DISTINCT FROM '1'
     OR (SELECT count(*) FROM saly.nucleo_parametros WHERE (scope, config_key) IN (
      ('TESORERIA', 'OBSERVACION_PLAZO_DIAS_HABILES'),
      ('TESORERIA', 'OCR_CONFIANZA_MINIMA'),
      ('TESORERIA', 'AVISO_REINTENTO_MINUTOS'),
      ('MOTOR_ABONOS', 'DESEMPATE_PERIODO_DIAS'),
      ('BIOMETRIA', 'EVIDENCIA_IDENTIDAD_VIGENCIA_ANIOS'))) <> 5 THEN
    RAISE EXCEPTION 'SALY_PARAM_INI_READBACK_FAILED';
  END IF;
END $post$;
COMMIT;
