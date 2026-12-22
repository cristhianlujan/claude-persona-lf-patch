-- LF acceso B2B: vencimiento máximo configurable de la confianza de un equipo.
-- Decisión del dueño 22/12/2026 Lima: 90 días como máximo.
-- Registra el parámetro y su dato. Sin DDL, sin publicar reglas y sin efecto en ejecución.
BEGIN;
DO $pre$
BEGIN
  IF EXISTS (SELECT 1 FROM public.lf_global_config WHERE scope = 'AUTH' AND config_key = 'TRUSTED_DEVICE_MAX_DAYS')
     OR EXISTS (SELECT 1 FROM lf_ops.nucleo_parametros WHERE scope = 'AUTH' AND config_key = 'TRUSTED_DEVICE_MAX_DAYS')
     OR EXISTS (SELECT 1 FROM lf_ops.nucleo_hechos WHERE codigo = 'b2b_acc_dias_desde_confianza') THEN
    RAISE EXCEPTION 'AUTH_TRUSTED_DEVICE_MAX_PREEXISTS_RECONCILE';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM lf_ops.nucleo_familias WHERE codigo = 'MFA_OTP_SSO' AND estado <> 'RETIRADA') THEN
    RAISE EXCEPTION 'AUTH_TRUSTED_DEVICE_MAX_FAMILY_MISSING';
  END IF;
END $pre$;

INSERT INTO public.lf_global_config (scope, config_key, config_value, value_type, value_status, description, valid_from) VALUES
  ('AUTH', 'TRUSTED_DEVICE_MAX_DAYS', '90', 'INTEGER', 'REAL',
   'Días máximos de confianza de un equipo B2B desde la última validación con código. Decisión del dueño (22/12/2026).', now());

INSERT INTO lf_ops.nucleo_hechos (codigo, tipo_dato, unidad, descripcion) VALUES
  ('b2b_acc_dias_desde_confianza', 'integer', 'dias',
   'Días transcurridos desde que se otorgó la confianza del equipo con un código validado.');

INSERT INTO lf_ops.nucleo_familia_vocabulario (familia, hecho, origen) VALUES
  ('MFA_OTP_SSO', 'b2b_acc_dias_desde_confianza', 'CURADO');

INSERT INTO lf_ops.nucleo_parametros (scope, config_key, hecho, minimo, maximo, dueno) VALUES
  ('AUTH', 'TRUSTED_DEVICE_MAX_DAYS', 'b2b_acc_dias_desde_confianza', 1, 90, 'PRODUCTO');

DO $post$
BEGIN
  IF lf_ops.nucleo_param_valor_v1('AUTH.TRUSTED_DEVICE_MAX_DAYS') IS DISTINCT FROM '90'
     OR NOT EXISTS (SELECT 1 FROM lf_ops.nucleo_parametros p
                      JOIN lf_ops.nucleo_familia_vocabulario v ON v.hecho = p.hecho AND v.familia = 'MFA_OTP_SSO'
                     WHERE p.scope = 'AUTH' AND p.config_key = 'TRUSTED_DEVICE_MAX_DAYS') THEN
    RAISE EXCEPTION 'AUTH_TRUSTED_DEVICE_MAX_READBACK_FAILED';
  END IF;
END $post$;
COMMIT;
