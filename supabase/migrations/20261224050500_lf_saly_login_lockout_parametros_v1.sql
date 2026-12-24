-- SALY: valores del bloqueo escalonado del ingreso de empresas (SALY-LOGIN-A13).
-- Fuente: decisión del dueño 10/12/2026, trasladar a SALY los umbrales de LF (public.lf_global_config, mismos nombres y valores). Solo datos de configuración, sin DDL.
BEGIN;
DO $pre$
BEGIN
  IF EXISTS (SELECT 1 FROM saly.config_global WHERE (scope, config_key) IN (
      ('AUTH', 'LOGIN_LOCKOUT_ATTEMPTS_1'),
      ('AUTH', 'LOGIN_LOCKOUT_MINUTES_1'),
      ('AUTH', 'LOGIN_LOCKOUT_ATTEMPTS_2'),
      ('AUTH', 'LOGIN_LOCKOUT_MINUTES_2'),
      ('AUTH', 'LOGIN_LOCKOUT_ATTEMPTS_3'),
      ('AUTH', 'LOGIN_LOCKOUT_MINUTES_3'),
      ('AUTH', 'LOGIN_LOCKOUT_ATTEMPT_WINDOW_MINUTES'),
      ('AUTH', 'LOGIN_LOCKOUT_RESET_MINUTES')))
     OR EXISTS (SELECT 1 FROM saly.nucleo_parametros WHERE (scope, config_key) IN (
      ('AUTH', 'LOGIN_LOCKOUT_ATTEMPTS_1'),
      ('AUTH', 'LOGIN_LOCKOUT_MINUTES_1'),
      ('AUTH', 'LOGIN_LOCKOUT_ATTEMPTS_2'),
      ('AUTH', 'LOGIN_LOCKOUT_MINUTES_2'),
      ('AUTH', 'LOGIN_LOCKOUT_ATTEMPTS_3'),
      ('AUTH', 'LOGIN_LOCKOUT_MINUTES_3'),
      ('AUTH', 'LOGIN_LOCKOUT_ATTEMPT_WINDOW_MINUTES'),
      ('AUTH', 'LOGIN_LOCKOUT_RESET_MINUTES'))) THEN
    RAISE EXCEPTION 'SALY_LOGIN_LOCKOUT_PREEXISTS_RECONCILE';
  END IF;
END $pre$;

INSERT INTO saly.config_global (scope, config_key, config_value, value_type, value_status, description, valid_from) VALUES
  ('AUTH', 'LOGIN_LOCKOUT_ATTEMPTS_1', '5', 'INTEGER', 'REAL',
   'SALY-LOGIN-A13. Fallos de contraseña hasta el primer bloqueo. Decisión del dueño 10/12/2026.', now()),
  ('AUTH', 'LOGIN_LOCKOUT_MINUTES_1', '15', 'INTEGER', 'REAL',
   'SALY-LOGIN-A13. Minutos del primer bloqueo. Decisión del dueño 10/12/2026.', now()),
  ('AUTH', 'LOGIN_LOCKOUT_ATTEMPTS_2', '3', 'INTEGER', 'REAL',
   'SALY-LOGIN-A13. Fallos adicionales hasta el segundo bloqueo. Decisión del dueño 10/12/2026.', now()),
  ('AUTH', 'LOGIN_LOCKOUT_MINUTES_2', '60', 'INTEGER', 'REAL',
   'SALY-LOGIN-A13. Minutos del segundo bloqueo. Decisión del dueño 10/12/2026.', now()),
  ('AUTH', 'LOGIN_LOCKOUT_ATTEMPTS_3', '3', 'INTEGER', 'REAL',
   'SALY-LOGIN-A13. Fallos adicionales hasta el tercer bloqueo. Decisión del dueño 10/12/2026.', now()),
  ('AUTH', 'LOGIN_LOCKOUT_MINUTES_3', '1440', 'INTEGER', 'REAL',
   'SALY-LOGIN-A13. Minutos del tercer bloqueo. Decisión del dueño 10/12/2026.', now()),
  ('AUTH', 'LOGIN_LOCKOUT_ATTEMPT_WINDOW_MINUTES', '30', 'INTEGER', 'REAL',
   'SALY-LOGIN-A13. Ventana móvil en minutos, por cuenta y con hora del servidor, para juntar los fallos del primer bloqueo. Excluye OTP, MFA, rate limit y fallos de servicio. Decisión del dueño 10/12/2026.', now()),
  ('AUTH', 'LOGIN_LOCKOUT_RESET_MINUTES', '1440', 'INTEGER', 'REAL',
   'SALY-LOGIN-A13. Minutos desde el último bloqueo de la cuenta para reiniciar la escala. No cuenta IP ni dispositivo. Decisión del dueño 10/12/2026.', now());

INSERT INTO saly.nucleo_parametros (scope, config_key, hecho, minimo, maximo, dueno) VALUES
  ('AUTH', 'LOGIN_LOCKOUT_ATTEMPTS_1', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_LOCKOUT_MINUTES_1', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_LOCKOUT_ATTEMPTS_2', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_LOCKOUT_MINUTES_2', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_LOCKOUT_ATTEMPTS_3', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_LOCKOUT_MINUTES_3', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_LOCKOUT_ATTEMPT_WINDOW_MINUTES', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_LOCKOUT_RESET_MINUTES', NULL, 1, NULL, 'PRODUCTO');

DO $post$
BEGIN
  IF saly.nucleo_param_valor_v1('AUTH.LOGIN_LOCKOUT_ATTEMPTS_1') IS DISTINCT FROM '5'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_LOCKOUT_MINUTES_1') IS DISTINCT FROM '15'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_LOCKOUT_ATTEMPTS_2') IS DISTINCT FROM '3'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_LOCKOUT_MINUTES_2') IS DISTINCT FROM '60'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_LOCKOUT_ATTEMPTS_3') IS DISTINCT FROM '3'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_LOCKOUT_MINUTES_3') IS DISTINCT FROM '1440'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_LOCKOUT_ATTEMPT_WINDOW_MINUTES') IS DISTINCT FROM '30'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_LOCKOUT_RESET_MINUTES') IS DISTINCT FROM '1440' THEN
    RAISE EXCEPTION 'SALY_LOGIN_LOCKOUT_READBACK_FAILED';
  END IF;
END $post$;
COMMIT;
