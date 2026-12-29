-- SALY-LOGIN-A23 / SALY-LOGIN-A24. Decisión del dueño 28/12/2026.
-- Solo alta de los dos parámetros AUTH; no publica reglas ni modifica lógica.
BEGIN;
DO $pre$
BEGIN
  IF EXISTS (SELECT 1 FROM saly.config_global WHERE (scope, config_key) IN (
      ('AUTH', 'OTP_PHONE_FALLBACK_WAIT_SECONDS'),
      ('AUTH', 'PASSWORD_RESET_GRANT_TTL_MINUTES')))
     OR EXISTS (SELECT 1 FROM saly.nucleo_parametros WHERE (scope, config_key) IN (
      ('AUTH', 'OTP_PHONE_FALLBACK_WAIT_SECONDS'),
      ('AUTH', 'PASSWORD_RESET_GRANT_TTL_MINUTES'))) THEN
    RAISE EXCEPTION 'SALY_LOGIN_RECOVERY_PARAMS_PREEXISTS_RECONCILE';
  END IF;
END $pre$;

INSERT INTO saly.config_global (scope, config_key, config_value, value_type, value_status, description, valid_from) VALUES
  ('AUTH', 'OTP_PHONE_FALLBACK_WAIT_SECONDS', '120', 'INTEGER', 'REAL',
   'SALY-LOGIN-A23. Segundos de espera para pasar de WhatsApp a SMS. Decisión del dueño 28/12/2026.', now()),
  ('AUTH', 'PASSWORD_RESET_GRANT_TTL_MINUTES', '5', 'INTEGER', 'REAL',
   'SALY-LOGIN-A24. Minutos de vigencia del grant de cambio de contraseña de un solo uso. Decisión del dueño 28/12/2026.', now());

INSERT INTO saly.nucleo_parametros (scope, config_key, hecho, minimo, maximo, dueno) VALUES
  ('AUTH', 'OTP_PHONE_FALLBACK_WAIT_SECONDS', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'PASSWORD_RESET_GRANT_TTL_MINUTES', NULL, 1, NULL, 'PRODUCTO');

DO $post$
BEGIN
  IF saly.nucleo_param_valor_v1('AUTH.OTP_PHONE_FALLBACK_WAIT_SECONDS') IS DISTINCT FROM '120'
     OR saly.nucleo_param_valor_v1('AUTH.PASSWORD_RESET_GRANT_TTL_MINUTES') IS DISTINCT FROM '5'
     OR (SELECT count(*) FROM saly.nucleo_parametros WHERE (scope, config_key) IN (
         ('AUTH', 'OTP_PHONE_FALLBACK_WAIT_SECONDS'),
         ('AUTH', 'PASSWORD_RESET_GRANT_TTL_MINUTES'))) <> 2 THEN
    RAISE EXCEPTION 'SALY_LOGIN_RECOVERY_PARAMS_READBACK_FAILED';
  END IF;
END $post$;
COMMIT;
