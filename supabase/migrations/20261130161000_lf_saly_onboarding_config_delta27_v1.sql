-- SALY onboarding: delta de 27 valores iniciales aprobados, documento 40 (30/11/2026).
-- Solo config_global. No DDL, nodos, reglas, hechos, asociaciones ni activacion runtime.
-- No convertir anos a dias/meses; homologacion de unidad y binding en lote separado.
BEGIN;
DO $delta$
DECLARE
 p record;
 n integer := 0;
BEGIN
 FOR p IN SELECT * FROM (VALUES
    ('AUTH', 'BIO_IDLE_TIMEOUT_MINUTES', '5', 'INTEGER', 'Fuente SALY doc.40, doc.15; ONB-036; unidad minutos; valor inicial aprobado, sin binding runtime.'),
    ('AUTH', 'SAME_DEVICE_REQUIRED', 'true', 'BOOLEAN', 'Fuente SALY doc.40, doc.15; ONB-036; unidad ninguna; valor inicial aprobado, sin binding runtime.'),
    ('ONBOARDING', 'ATTEMPT_VALIDITY_HOURS', '24', 'INTEGER', 'Fuente SALY doc.40, doc.15; ONB-036/053; unidad horas; valor inicial aprobado, sin binding runtime.'),
    ('ONBOARDING', 'CARD_REGISTRATION_ENABLED', 'true', 'BOOLEAN', 'Fuente SALY doc.40, doc.17; ONB-045/047; unidad ninguna; valor inicial aprobado, sin binding runtime.'),
    ('ONBOARDING', 'CARD_SKIP_ON_ERROR_ALLOWED', 'true', 'BOOLEAN', 'Fuente SALY doc.40, doc.17; ONB-045/047; unidad ninguna; valor inicial aprobado, sin binding runtime.'),
    ('ONBOARDING', 'INCOMPLETE_DATA_RETENTION_DAYS', '30', 'INTEGER', 'Fuente SALY doc.40, doc.18; ONB-055; unidad días; valor inicial aprobado, sin binding runtime.'),
    ('AUDIT', 'ONBOARDING_INCOMPLETE_LOG_RETENTION_DAYS', '90', 'INTEGER', 'Fuente SALY doc.40, doc.18; ONB-055/059; unidad días; valor inicial aprobado, sin binding runtime.'),
    ('AUDIT', 'ONBOARDING_COMPLETED_LOG_OPERATIONAL_RETENTION_DAYS', '730', 'INTEGER', 'Fuente SALY doc.40, doc.18; ONB-055/059; unidad días; valor inicial aprobado, sin binding runtime.'),
    ('AUDIT', 'ONBOARDING_COMPLETED_LOG_RETENTION_YEARS', '10', 'INTEGER', 'Fuente SALY doc.40, doc.18; ONB-055/059; unidad años; valor inicial aprobado, sin binding runtime.'),
    ('LEGAL', 'CONTRACT_RETENTION_YEARS', '10', 'INTEGER', 'Fuente SALY doc.40, doc.18; ONB-024/055; unidad años; valor inicial aprobado, sin binding runtime.'),
    ('BIOMETRIA', 'INCOMPLETE_RETENTION_DAYS', '30', 'INTEGER', 'Fuente SALY doc.40, doc.18; ONB-025/026/055; unidad días; valor inicial aprobado, sin binding runtime.'),
    ('BIOMETRIA', 'SUCCESS_RETENTION_MAX_YEARS', '10', 'INTEGER', 'Fuente SALY doc.40, doc.18; ONB-025/026/055; unidad años; valor inicial aprobado, sin binding runtime.'),
    ('AUTH', 'OTP_GLOBAL_BLOCK_ENABLED', 'true', 'BOOLEAN', 'Fuente SALY doc.40, doc.25; ONB-041; unidad ninguna; valor inicial aprobado, sin binding runtime.'),
    ('AUTH', 'OTP_GLOBAL_MAX_FAILED_ATTEMPTS', '10', 'INTEGER', 'Fuente SALY doc.40, doc.25; ONB-041; unidad veces; valor inicial aprobado, sin binding runtime.'),
    ('AUTH', 'OTP_GLOBAL_WINDOW_MINUTES', '15', 'INTEGER', 'Fuente SALY doc.40, doc.25; ONB-041; unidad minutos; valor inicial aprobado, sin binding runtime.'),
    ('AUTH', 'OTP_GLOBAL_BLOCK_DURATION_MINUTES', '15', 'INTEGER', 'Fuente SALY doc.40, doc.25; ONB-041; unidad minutos; valor inicial aprobado, sin binding runtime.'),
    ('AUTH', 'OTP_PHONE_PRIMARY_DELIVERY_METHOD', 'WHATSAPP', 'TEXT', 'Fuente SALY doc.40, doc.26; ONB-040; unidad ninguna; valor inicial aprobado, sin binding runtime.'),
    ('AUTH', 'OTP_PHONE_FALLBACK_DELIVERY_METHOD', 'SMS', 'TEXT', 'Fuente SALY doc.40, doc.26; ONB-040; unidad ninguna; valor inicial aprobado, sin binding runtime.'),
    ('AUTH', 'OTP_PHONE_FALLBACK_ENABLED', 'true', 'BOOLEAN', 'Fuente SALY doc.40, doc.26; ONB-040; unidad ninguna; valor inicial aprobado, sin binding runtime.'),
    ('AUTH', 'OTP_EMAIL_DELIVERY_METHOD', 'EMAIL', 'TEXT', 'Fuente SALY doc.40, doc.26; ONB-040; unidad ninguna; valor inicial aprobado, sin binding runtime.'),
    ('AUTH', 'ONBOARDING_DEVICE_MAX_QUERIES', '5', 'INTEGER', 'Fuente SALY doc.40, doc.29; ONB-039/057; unidad veces; valor inicial aprobado, sin binding runtime.'),
    ('AUTH', 'ONBOARDING_DEVICE_WINDOW_MINUTES', '15', 'INTEGER', 'Fuente SALY doc.40, doc.29; ONB-039/057; unidad minutos; valor inicial aprobado, sin binding runtime.'),
    ('AUTH', 'ONBOARDING_DEVICE_BLOCK_DURATION_MINUTES', '15', 'INTEGER', 'Fuente SALY doc.40, doc.29; ONB-039/057; unidad minutos; valor inicial aprobado, sin binding runtime.'),
    ('ONBOARDING', 'INCOMPLETE_DATA_TOTAL_RETENTION_DAYS', '90', 'INTEGER', 'Fuente SALY doc.40, doc.39; ONB-055; unidad días; valor inicial aprobado, sin binding runtime.'),
    ('AUDIT', 'ONBOARDING_INCOMPLETE_LOG_TOTAL_RETENTION_DAYS', '180', 'INTEGER', 'Fuente SALY doc.40, doc.39; ONB-055; unidad días; valor inicial aprobado, sin binding runtime.'),
    ('LEGAL', 'CONTRACT_POST_END_OPERATIONAL_DAYS', '30', 'INTEGER', 'Fuente SALY doc.40, doc.39; ONB-055; unidad días; valor inicial aprobado, sin binding runtime.'),
    ('BIOMETRIA', 'SUCCESS_POST_END_OPERATIONAL_DAYS', '30', 'INTEGER', 'Fuente SALY doc.40, doc.39; ONB-055; unidad días; valor inicial aprobado, sin binding runtime.')
 ) AS v(scope, config_key, config_value, value_type, description)
 LOOP
   IF EXISTS (SELECT 1 FROM saly.config_global g WHERE g.scope=p.scope AND g.config_key=p.config_key) THEN
     RAISE EXCEPTION 'SALY_ONB_CONFIG_DELTA_COLLISION %.%',p.scope,p.config_key;
   END IF;
   IF NOT ((p.value_type='INTEGER' AND p.config_value ~ '^[0-9]+$')
       OR (p.value_type='BOOLEAN' AND p.config_value IN ('true','false'))
       OR (p.value_type='TEXT' AND p.config_value IN ('WHATSAPP','SMS','EMAIL'))) THEN
     RAISE EXCEPTION 'SALY_ONB_CONFIG_DELTA_INVALID_TYPE %.%',p.scope,p.config_key;
   END IF;
   INSERT INTO saly.config_global(scope,config_key,config_value,value_type,value_status,description)
   VALUES(p.scope,p.config_key,p.config_value,p.value_type,'REAL',p.description);
   IF (SELECT count(*) FROM saly.config_global g WHERE g.scope=p.scope AND g.config_key=p.config_key AND g.config_value=p.config_value AND g.value_type=p.value_type AND g.value_status='REAL')<>1
     OR saly.nucleo_param_valor_v1(p.scope||'.'||p.config_key) IS DISTINCT FROM p.config_value THEN
     RAISE EXCEPTION 'SALY_ONB_CONFIG_DELTA_READBACK %.%',p.scope,p.config_key;
   END IF;
   n:=n+1;
 END LOOP;
 IF n<>27 THEN RAISE EXCEPTION 'SALY_ONB_CONFIG_DELTA_COUNT %',n; END IF;
 RAISE NOTICE 'SALY_ONB_CONFIG_DELTA_PASS %',n;
END $delta$;
COMMIT;
