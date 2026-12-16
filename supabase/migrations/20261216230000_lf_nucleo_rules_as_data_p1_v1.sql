-- E1-E3 only. Draft for independent review; no publication or PEP runtime change.
BEGIN;

-- E1: the four decision effects are the CONDUCTA vocabulary.
-- DEFINICION is an existing distinct nature, not a PEP decision.
INSERT INTO plataforma.config_global
(scope,config_key,config_value,value_type,value_status,description,valid_from)
VALUES ('NUCLEO','EFECTOS_CONDUCTA','["PERMITIR","BLOQUEAR","ESPERAR","CORREGIR"]',
        'JSON','REAL','Vocabulario de decisiones del PDP de Plataforma',now());

ALTER TABLE plataforma.nucleo_regla_versiones
 ADD CONSTRAINT nucleo_versiones_efecto_v1
 CHECK (efecto IN ('PERMITIR','BLOQUEAR','ESPERAR','CORREGIR',
                   'CALCULAR','CLASIFICAR','DEFINIR','FORMATEAR'));

CREATE FUNCTION plataforma.fn_nucleo_efecto_vocabulario_v1()
RETURNS trigger LANGUAGE plpgsql
SET search_path TO 'pg_catalog','plataforma'
AS $$
DECLARE naturaleza0 text; efectos0 jsonb;
BEGIN
 SELECT naturaleza INTO naturaleza0 FROM plataforma.nucleo_reglas WHERE codigo=NEW.regla;
 efectos0:=plataforma.nucleo_param_valor_v1(
   CASE naturaleza0 WHEN 'CONDUCTA' THEN 'NUCLEO.EFECTOS_CONDUCTA'
                    WHEN 'DEFINICION' THEN 'NUCLEO.EFECTOS_DEFINICION' END)::jsonb;
 IF NEW.efecto IS NULL OR (efectos0 @> jsonb_build_array(NEW.efecto)) IS NOT TRUE THEN
   RAISE EXCEPTION 'NUCLEO_EFECTO_INVALIDO' USING HINT='Elegir un efecto del vocabulario vigente de la naturaleza de la regla.';
 END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION plataforma.fn_nucleo_efecto_vocabulario_v1() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER trg_nucleo_efecto_vocabulario_v1
 BEFORE INSERT ON plataforma.nucleo_regla_versiones FOR EACH ROW
 EXECUTE FUNCTION plataforma.fn_nucleo_efecto_vocabulario_v1();

-- E3: only spatial metadata; no rules, applications or PEP activation.
INSERT INTO plataforma.nucleo_nodos(codigo,padre,nivel,nota) VALUES
 ('MODULO.D06','ETAPA.ADMISION','MODULO','PEP enforcement; ubicación de catálogo, no limita sus etapas de consumo.'),
 ('MODULO.D07','ETAPA.CORRECCION','MODULO','PEP reparación; ubicación de catálogo, no activa ejecución.'),
 ('MODULO.PASE','ETAPA.VALIDACION','MODULO','PEP validación determinista; ubicación de catálogo.'),
 ('MODULO.CREATOR','ETAPA.CONSTRUCCION','MODULO','PEP construcción; ubicación de catálogo.');

-- E2: preserve legacy NUCLEO_ codes and existing action constraint.
-- A family code has the registered family prefix plus an underscore and suffix.
-- For these new codes puerta is the registered MODULO.* PEP identity.
ALTER TABLE plataforma.nucleo_errores DROP CONSTRAINT nucleo_errores_codigo;
ALTER TABLE plataforma.nucleo_errores ADD CONSTRAINT nucleo_errores_codigo
 CHECK (codigo ~ '^[A-Z][A-Z0-9_]*_[A-Z][A-Z0-9_]*$');

CREATE FUNCTION plataforma.fn_nucleo_error_familia_v1()
RETURNS trigger LANGUAGE plpgsql
SET search_path TO 'pg_catalog','plataforma'
AS $$
BEGIN
 IF length(btrim(coalesce(NEW.accion,'')))<10 OR length(btrim(coalesce(NEW.significado,'')))<10 THEN
   RAISE EXCEPTION 'NUCLEO_ERROR_ACCION_INVALIDA' USING HINT='Registrar significado y acción correctiva de al menos diez caracteres.';
 END IF;
 IF NEW.codigo ~ '^NUCLEO_[A-Z_]+$' THEN RETURN NEW; END IF;
 IF NEW.codigo IS NULL OR NEW.codigo !~ '^[A-Z][A-Z0-9_]*_[A-Z][A-Z0-9_]*$'
   OR NOT EXISTS (
     SELECT 1 FROM plataforma.nucleo_familias f
      WHERE f.estado='ACTIVA' AND starts_with(NEW.codigo,f.codigo||'_')
        AND substr(NEW.codigo,length(f.codigo)+2) ~ '^[A-Z][A-Z0-9_]*$'
   ) THEN
   RAISE EXCEPTION 'NUCLEO_ERROR_CODIGO_INVALIDO' USING HINT='Usar NUCLEO_ histórico o el prefijo de una familia activa seguido de un código.';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM plataforma.nucleo_nodos n WHERE n.codigo=NEW.puerta
                  AND n.nivel='MODULO' AND starts_with(n.codigo,'MODULO.')) THEN
   RAISE EXCEPTION 'NUCLEO_ERROR_PEP_INVALIDO' USING HINT='Indicar en puerta un PEP MODULO.* registrado.';
 END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION plataforma.fn_nucleo_error_familia_v1() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER trg_nucleo_error_familia_v1
 BEFORE INSERT OR UPDATE ON plataforma.nucleo_errores FOR EACH ROW
 EXECUTE FUNCTION plataforma.fn_nucleo_error_familia_v1();

INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion) VALUES
 ('NUCLEO_EFECTO_INVALIDO','PROPUESTA','Efecto ajeno al vocabulario de la naturaleza','Elegir un efecto del vocabulario vigente de la naturaleza.'),
 ('NUCLEO_ERROR_ACCION_INVALIDA','INTERNO','Significado o acción correctiva insuficiente','Registrar significado y acción de al menos diez caracteres.'),
 ('NUCLEO_ERROR_CODIGO_INVALIDO','INTERNO','Código sin prefijo de familia activa','Usar prefijo de familia activa o NUCLEO_ histórico.'),
 ('NUCLEO_ERROR_PEP_INVALIDO','INTERNO','Puerta sin identidad de PEP registrado','Indicar un nodo MODULO.* registrado como puerta.');

-- PG17 functional regression, exercised by migration replay. All fixture writes
-- are rolled back in the inner subtransaction, including candidate hashes.
DO $test$
DECLARE r plataforma.nucleo_regla_versiones%ROWTYPE; e text; msg text;
 before0 jsonb; after0 jsonb; n int:=0;
BEGIN
 SELECT coalesce(jsonb_agg(to_jsonb(v) ORDER BY regla,version),'[]') INTO before0
 FROM plataforma.nucleo_regla_versiones v;
 SELECT v.* INTO r FROM plataforma.nucleo_regla_versiones v
 JOIN plataforma.nucleo_reglas k ON k.codigo=v.regla
 WHERE k.naturaleza='CONDUCTA' AND v.estado='PUBLICADA' ORDER BY v.regla,v.version LIMIT 1;
 IF NOT FOUND THEN RAISE EXCEPTION 'R_P1_FIXTURE_MISSING'; END IF;
 IF (SELECT count(*) FROM plataforma.nucleo_nodos WHERE nivel='MODULO' AND
    (codigo,padre) IN (('MODULO.D06','ETAPA.ADMISION'),('MODULO.D07','ETAPA.CORRECCION'),
    ('MODULO.PASE','ETAPA.VALIDACION'),('MODULO.CREATOR','ETAPA.CONSTRUCCION')))<>4 THEN
   RAISE EXCEPTION 'R_P1_NODE_MAPPING_FAILED';
 END IF;
 BEGIN
   FOREACH e IN ARRAY ARRAY['PERMITIR','BLOQUEAR','ESPERAR','CORREGIR'] LOOP
     INSERT INTO plataforma.nucleo_regla_versiones(regla,titulo,descripcion,condicion,efecto,autoridad,impacto,origen,ficha,plazo_dias)
     VALUES(r.regla,r.titulo,r.descripcion,r.condicion,e,r.autoridad,r.impacto,r.origen,r.ficha,r.plazo_dias);
     n:=n+1;
   END LOOP;
   FOREACH e IN ARRAY ARRAY['AVISAR','CALCULAR','INVALIDO'] LOOP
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
    OR n<>12 THEN RAISE EXCEPTION 'R_P1_REGRESSION_OR_ROLLBACK_FAILED'; END IF;
 RAISE NOTICE 'R_P1_E1_E2_E3_PG17_PASS 12/12; four nodes; exact rule history preserved';
END $test$;
COMMIT;
