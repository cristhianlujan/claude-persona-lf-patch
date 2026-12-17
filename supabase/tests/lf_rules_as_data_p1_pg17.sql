-- Disposable PG17 carrier only. Never applied to production.
BEGIN;
DO $test$
DECLARE r plataforma.nucleo_regla_versiones%ROWTYPE; e text; msg text;
 before0 jsonb; after0 jsonb; n int:=0;
BEGIN
 SELECT coalesce(jsonb_agg(to_jsonb(v) ORDER BY regla,version),'[]') INTO before0
 FROM plataforma.nucleo_regla_versiones v;
 SELECT v.* INTO r FROM plataforma.nucleo_regla_versiones v
 JOIN plataforma.nucleo_reglas k ON k.codigo=v.regla
 WHERE k.naturaleza='CONDUCTA' AND v.estado='PUBLICADA'
 AND NOT EXISTS (SELECT 1 FROM plataforma.nucleo_regla_versiones c WHERE c.regla=v.regla AND c.estado='CANDIDATA') ORDER BY v.regla,v.version LIMIT 1;
 IF NOT FOUND THEN RAISE EXCEPTION 'R_P1_FIXTURE_MISSING'; END IF;
 IF plataforma.nucleo_param_valor_v1('NUCLEO.EFECTOS_CONDUCTA')::jsonb @>
    '["BLOQUEAR","RECHAZAR","AVISAR","EXIGIR","PERMITIR","OCULTAR","MOSTRAR","ESPERAR","CORREGIR"]'::jsonb IS NOT TRUE
    OR jsonb_array_length(plataforma.nucleo_param_valor_v1('NUCLEO.EFECTOS_CONDUCTA')::jsonb)<>9
    OR plataforma.nucleo_param_valor_v1('NUCLEO.EFECTOS_DEFINICION')::jsonb IS DISTINCT FROM
      '["CALCULAR","CLASIFICAR","DEFINIR","FORMATEAR"]'::jsonb
    OR NOT EXISTS (SELECT 1 FROM plataforma.config_global WHERE scope='NUCLEO' AND config_key='EFECTOS_CONDUCTA'
      AND config_value::jsonb @> '["BLOQUEAR","RECHAZAR","AVISAR","EXIGIR","PERMITIR","OCULTAR","MOSTRAR"]'::jsonb
      AND jsonb_array_length(config_value::jsonb)=7) THEN
   RAISE EXCEPTION 'R_P1_VOCABULARY_HISTORY_FAILED';
 END IF;
 IF (SELECT count(*) FROM plataforma.nucleo_nodos WHERE nivel='MODULO' AND
    (codigo,padre) IN (('MODULO.D06','ETAPA.ADMISION'),('MODULO.D07','ETAPA.CORRECCION'),
    ('MODULO.PASE','ETAPA.VALIDACION'),('MODULO.CREATOR','ETAPA.CONSTRUCCION')))<>4 THEN
   RAISE EXCEPTION 'R_P1_NODE_MAPPING_FAILED';
 END IF;
 BEGIN
   FOREACH e IN ARRAY ARRAY['BLOQUEAR','RECHAZAR','AVISAR','EXIGIR','PERMITIR','OCULTAR','MOSTRAR','ESPERAR','CORREGIR'] LOOP
     BEGIN
     INSERT INTO plataforma.nucleo_regla_versiones(regla,titulo,descripcion,condicion,efecto,autoridad,impacto,origen,ficha,plazo_dias)
     VALUES(r.regla,r.titulo,r.descripcion,r.condicion,e,r.autoridad,r.impacto,r.origen,r.ficha,r.plazo_dias);
     RAISE EXCEPTION 'R_P1_ROLLBACK_POSITIVE';
     EXCEPTION WHEN raise_exception THEN
       GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT;
       IF msg<>'R_P1_ROLLBACK_POSITIVE' THEN RAISE; END IF;
       n:=n+1;
     END;
   END LOOP;
   FOREACH e IN ARRAY ARRAY['CALCULAR','INVALIDO'] LOOP
     BEGIN
       INSERT INTO plataforma.nucleo_regla_versiones(regla,titulo,descripcion,condicion,efecto,autoridad,impacto,origen,ficha,plazo_dias)
       VALUES(r.regla,r.titulo,r.descripcion,r.condicion,e,r.autoridad,r.impacto,r.origen,r.ficha,r.plazo_dias);
       RAISE EXCEPTION 'R_P1_EXPECTED_REJECTION';
     EXCEPTION WHEN raise_exception THEN
       GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT;
       IF msg<>'NUCLEO_EFECTO_INVALIDO' THEN RAISE; END IF;
       n:=n+1;
     END;
   END LOOP;
   INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion)
    VALUES ('SECURITY_R_P_ONE_TEST','MODULO.D06','Significado de prueba aislada','Corregir el valor de prueba aislada'),
           ('NUCLEO_R_P_ONE_TEST','PROPUESTA','Significado de prueba aislada','Corregir el valor de prueba aislada');
   n:=n+2;
   BEGIN
     INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion)
      VALUES ('UNKNOWN_R_P_ONE_TEST','MODULO.D06','Significado de prueba aislada','Corregir el valor de prueba aislada');
     RAISE EXCEPTION 'R_P1_EXPECTED_REJECTION';
   EXCEPTION WHEN raise_exception THEN
     GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT;
     IF msg<>'NUCLEO_ERROR_CODIGO_INVALIDO' THEN RAISE; END IF; n:=n+1;
   END;
   BEGIN
     INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion)
      VALUES ('SECURITY_R_P_ONE_BAD_PEP','GLOBAL','Significado de prueba aislada','Corregir el valor de prueba aislada');
     RAISE EXCEPTION 'R_P1_EXPECTED_REJECTION';
   EXCEPTION WHEN raise_exception THEN
     GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT;
     IF msg<>'NUCLEO_ERROR_PEP_INVALIDO' THEN RAISE; END IF; n:=n+1;
   END;
   BEGIN
     INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion)
      VALUES ('SECURITY_R_P_ONE_BAD_ACTION','MODULO.D06','Significado de prueba aislada','');
     RAISE EXCEPTION 'R_P1_EXPECTED_REJECTION';
   EXCEPTION WHEN raise_exception THEN
     GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT;
     IF msg<>'NUCLEO_ERROR_ACCION_INVALIDA' THEN RAISE; END IF; n:=n+1;
   END;
   RAISE EXCEPTION 'R_P1_ROLLBACK_FIXTURES';
 EXCEPTION WHEN raise_exception THEN
   GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT;
   IF msg<>'R_P1_ROLLBACK_FIXTURES' THEN RAISE; END IF;
 END;
 SELECT coalesce(jsonb_agg(to_jsonb(v) ORDER BY regla,version),'[]') INTO after0
 FROM plataforma.nucleo_regla_versiones v;
 IF before0 IS DISTINCT FROM after0 OR EXISTS (SELECT 1 FROM plataforma.nucleo_errores
    WHERE codigo IN ('SECURITY_R_P_ONE_TEST','NUCLEO_R_P_ONE_TEST'))
    OR n<>16 THEN RAISE EXCEPTION 'R_P1_REGRESSION_OR_ROLLBACK_FAILED'; END IF;
 RAISE NOTICE 'R_P1_E1_E2_E3_PG17_PASS 16/16; four nodes; exact rule history preserved';
END $test$;
ROLLBACK;
