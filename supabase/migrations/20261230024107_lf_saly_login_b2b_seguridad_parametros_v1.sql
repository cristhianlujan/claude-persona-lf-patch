-- SALY-LOGIN-A12, A15, A16, A25, A31. Decisión del dueño 29/12/2026.
-- Dictamen EXEC-PROFILE-GATE2-8D1F33D7A816E10A09ECA105. Solo alta de parámetros; no publica reglas ni modifica lógica.
BEGIN;
DO $pre$
BEGIN
  IF EXISTS (SELECT 1 FROM saly.config_global WHERE (scope, config_key) IN (
      ('AUTH', 'LOGIN_B2B_SESSION_IDLE_TIMEOUT_MINUTES'),
      ('AUTH', 'LOGIN_B2B_SESSION_ABSOLUTE_TIMEOUT_MINUTES'),
      ('AUTH', 'LOGIN_B2B_SESSION_WARNING_MINUTES'),
      ('AUTH', 'LOGIN_B2B_MFA_DEVICE_IDLE_DAYS'),
      ('AUTH', 'LOGIN_B2B_MFA_PASSWORD_AGE_DAYS'),
      ('AUTH', 'LOGIN_B2B_MFA_ALWAYS_FOR_FINANCIAL_PERMISSIONS'),
      ('AUTH', 'LOGIN_B2B_DEVICE_MAX_REQUESTS'),
      ('AUTH', 'LOGIN_B2B_DEVICE_WINDOW_MINUTES'),
      ('AUTH', 'LOGIN_B2B_DEVICE_BLOCK_MINUTES'),
      ('AUTH', 'LOGIN_B2B_NETWORK_MAX_REQUESTS'),
      ('AUTH', 'LOGIN_B2B_NETWORK_WINDOW_MINUTES'),
      ('AUTH', 'LOGIN_B2B_NETWORK_BLOCK_MINUTES'),
      ('AUTH', 'LOGIN_B2B_PASSWORD_SPECIAL_CHARACTERS')))
     OR EXISTS (SELECT 1 FROM saly.nucleo_parametros WHERE (scope, config_key) IN (
      ('AUTH', 'LOGIN_B2B_SESSION_IDLE_TIMEOUT_MINUTES'),
      ('AUTH', 'LOGIN_B2B_SESSION_ABSOLUTE_TIMEOUT_MINUTES'),
      ('AUTH', 'LOGIN_B2B_SESSION_WARNING_MINUTES'),
      ('AUTH', 'LOGIN_B2B_MFA_DEVICE_IDLE_DAYS'),
      ('AUTH', 'LOGIN_B2B_MFA_PASSWORD_AGE_DAYS'),
      ('AUTH', 'LOGIN_B2B_MFA_ALWAYS_FOR_FINANCIAL_PERMISSIONS'),
      ('AUTH', 'LOGIN_B2B_DEVICE_MAX_REQUESTS'),
      ('AUTH', 'LOGIN_B2B_DEVICE_WINDOW_MINUTES'),
      ('AUTH', 'LOGIN_B2B_DEVICE_BLOCK_MINUTES'),
      ('AUTH', 'LOGIN_B2B_NETWORK_MAX_REQUESTS'),
      ('AUTH', 'LOGIN_B2B_NETWORK_WINDOW_MINUTES'),
      ('AUTH', 'LOGIN_B2B_NETWORK_BLOCK_MINUTES'),
      ('AUTH', 'LOGIN_B2B_PASSWORD_SPECIAL_CHARACTERS'))) THEN
    RAISE EXCEPTION 'SALY_LOGIN_B2B_SECURITY_PARAMS_PREEXISTS_RECONCILE';
  END IF;
END $pre$;

INSERT INTO saly.config_global (scope, config_key, config_value, value_type, value_status, description, valid_from) VALUES
  ('AUTH', 'LOGIN_B2B_SESSION_IDLE_TIMEOUT_MINUTES', '10', 'INTEGER', 'REAL',
   'SALY-LOGIN-A31. Minutos de inactividad humana. Decisión del dueño 29/12/2026.', now()),
  ('AUTH', 'LOGIN_B2B_SESSION_ABSOLUTE_TIMEOUT_MINUTES', '480', 'INTEGER', 'REAL',
   'SALY-LOGIN-A31. Minutos desde autenticación completa. Decisión del dueño 29/12/2026.', now()),
  ('AUTH', 'LOGIN_B2B_SESSION_WARNING_MINUTES', '2', 'INTEGER', 'REAL',
   'SALY-LOGIN-A31. Minutos de aviso antes del vencimiento más próximo. Decisión del dueño 29/12/2026.', now()),
  ('AUTH', 'LOGIN_B2B_MFA_DEVICE_IDLE_DAYS', '15', 'INTEGER', 'REAL',
   'SALY-LOGIN-A15 / SALY-LOGIN-A16. Días desde último uso válido del mismo usuario y dispositivo. Decisión del dueño 29/12/2026.', now()),
  ('AUTH', 'LOGIN_B2B_MFA_PASSWORD_AGE_DAYS', '90', 'INTEGER', 'REAL',
   'SALY-LOGIN-A15. Días de antigüedad de contraseña para exigir MFA. Decisión del dueño 29/12/2026.', now()),
  ('AUTH', 'LOGIN_B2B_MFA_ALWAYS_FOR_FINANCIAL_PERMISSIONS', 'true', 'BOOLEAN', 'REAL',
   'SALY-LOGIN-A15. Booleano: MFA en cada inicio completo con permiso efectivo de aprobar o mover dinero. Decisión del dueño 29/12/2026.', now()),
  ('AUTH', 'LOGIN_B2B_DEVICE_MAX_REQUESTS', '10', 'INTEGER', 'REAL',
   'SALY-LOGIN-A12. Solicitudes distintas de inicio por dispositivo. Decisión del dueño 29/12/2026.', now()),
  ('AUTH', 'LOGIN_B2B_DEVICE_WINDOW_MINUTES', '15', 'INTEGER', 'REAL',
   'SALY-LOGIN-A12. Minutos de ventana móvil de dispositivo. Decisión del dueño 29/12/2026.', now()),
  ('AUTH', 'LOGIN_B2B_DEVICE_BLOCK_MINUTES', '15', 'INTEGER', 'REAL',
   'SALY-LOGIN-A12. Minutos de bloqueo temporal de nuevos ingresos por dispositivo. Decisión del dueño 29/12/2026.', now()),
  ('AUTH', 'LOGIN_B2B_NETWORK_MAX_REQUESTS', '100', 'INTEGER', 'REAL',
   'SALY-LOGIN-A12. Solicitudes distintas por IP o red; valor piloto; calibrar NAT/CGNAT antes de activar. Decisión del dueño 29/12/2026.', now()),
  ('AUTH', 'LOGIN_B2B_NETWORK_WINDOW_MINUTES', '15', 'INTEGER', 'REAL',
   'SALY-LOGIN-A12. Minutos de ventana móvil de IP o red; valor piloto; calibrar NAT/CGNAT antes de activar. Decisión del dueño 29/12/2026.', now()),
  ('AUTH', 'LOGIN_B2B_NETWORK_BLOCK_MINUTES', '5', 'INTEGER', 'REAL',
   'SALY-LOGIN-A12. Minutos de bloqueo temporal de nuevos ingresos por red; valor piloto; calibrar NAT/CGNAT antes de activar. Decisión del dueño 29/12/2026.', now()),
  ('AUTH', 'LOGIN_B2B_PASSWORD_SPECIAL_CHARACTERS', $signs$!"#$%&'()*+,-./:;<=>?@[\]^_`{|}~$signs$, 'TEXT', 'REAL',
   'SALY-LOGIN-A25. Conjunto de 32 signos ASCII de puntuación; el espacio se permite pero no cuenta como especial. Decisión del dueño 29/12/2026.', now());

INSERT INTO saly.nucleo_parametros (scope, config_key, hecho, minimo, maximo, dueno) VALUES
  ('AUTH', 'LOGIN_B2B_SESSION_IDLE_TIMEOUT_MINUTES', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_B2B_SESSION_ABSOLUTE_TIMEOUT_MINUTES', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_B2B_SESSION_WARNING_MINUTES', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_B2B_MFA_DEVICE_IDLE_DAYS', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_B2B_MFA_PASSWORD_AGE_DAYS', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_B2B_MFA_ALWAYS_FOR_FINANCIAL_PERMISSIONS', NULL, NULL, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_B2B_DEVICE_MAX_REQUESTS', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_B2B_DEVICE_WINDOW_MINUTES', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_B2B_DEVICE_BLOCK_MINUTES', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_B2B_NETWORK_MAX_REQUESTS', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_B2B_NETWORK_WINDOW_MINUTES', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_B2B_NETWORK_BLOCK_MINUTES', NULL, 1, NULL, 'PRODUCTO'),
  ('AUTH', 'LOGIN_B2B_PASSWORD_SPECIAL_CHARACTERS', NULL, NULL, NULL, 'PRODUCTO');

DO $post$
DECLARE
  v_signs text := saly.nucleo_param_valor_v1('AUTH.LOGIN_B2B_PASSWORD_SPECIAL_CHARACTERS');
BEGIN
  IF saly.nucleo_param_valor_v1('AUTH.LOGIN_B2B_SESSION_IDLE_TIMEOUT_MINUTES') IS DISTINCT FROM '10'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_B2B_SESSION_ABSOLUTE_TIMEOUT_MINUTES') IS DISTINCT FROM '480'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_B2B_SESSION_WARNING_MINUTES') IS DISTINCT FROM '2'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_B2B_MFA_DEVICE_IDLE_DAYS') IS DISTINCT FROM '15'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_B2B_MFA_PASSWORD_AGE_DAYS') IS DISTINCT FROM '90'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_B2B_MFA_ALWAYS_FOR_FINANCIAL_PERMISSIONS') IS DISTINCT FROM 'true'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_B2B_DEVICE_MAX_REQUESTS') IS DISTINCT FROM '10'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_B2B_DEVICE_WINDOW_MINUTES') IS DISTINCT FROM '15'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_B2B_DEVICE_BLOCK_MINUTES') IS DISTINCT FROM '15'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_B2B_NETWORK_MAX_REQUESTS') IS DISTINCT FROM '100'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_B2B_NETWORK_WINDOW_MINUTES') IS DISTINCT FROM '15'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_B2B_NETWORK_BLOCK_MINUTES') IS DISTINCT FROM '5'
     OR saly.nucleo_param_valor_v1('AUTH.LOGIN_B2B_PASSWORD_SPECIAL_CHARACTERS') IS DISTINCT FROM $signs$!"#$%&'()*+,-./:;<=>?@[\]^_`{|}~$signs$
     OR (SELECT count(*) FROM saly.nucleo_parametros WHERE (scope, config_key) IN (
      ('AUTH', 'LOGIN_B2B_SESSION_IDLE_TIMEOUT_MINUTES'),
      ('AUTH', 'LOGIN_B2B_SESSION_ABSOLUTE_TIMEOUT_MINUTES'),
      ('AUTH', 'LOGIN_B2B_SESSION_WARNING_MINUTES'),
      ('AUTH', 'LOGIN_B2B_MFA_DEVICE_IDLE_DAYS'),
      ('AUTH', 'LOGIN_B2B_MFA_PASSWORD_AGE_DAYS'),
      ('AUTH', 'LOGIN_B2B_MFA_ALWAYS_FOR_FINANCIAL_PERMISSIONS'),
      ('AUTH', 'LOGIN_B2B_DEVICE_MAX_REQUESTS'),
      ('AUTH', 'LOGIN_B2B_DEVICE_WINDOW_MINUTES'),
      ('AUTH', 'LOGIN_B2B_DEVICE_BLOCK_MINUTES'),
      ('AUTH', 'LOGIN_B2B_NETWORK_MAX_REQUESTS'),
      ('AUTH', 'LOGIN_B2B_NETWORK_WINDOW_MINUTES'),
      ('AUTH', 'LOGIN_B2B_NETWORK_BLOCK_MINUTES'),
      ('AUTH', 'LOGIN_B2B_PASSWORD_SPECIAL_CHARACTERS'))) <> 13
     OR char_length(v_signs) IS DISTINCT FROM 32
     OR strpos(v_signs, ' ') <> 0
     OR (SELECT count(DISTINCT substr(v_signs, i, 1)) FROM generate_series(1, char_length(v_signs)) AS g(i)) <> 32 THEN
    RAISE EXCEPTION 'SALY_LOGIN_B2B_SECURITY_PARAMS_READBACK_FAILED';
  END IF;
END $post$;
COMMIT;
