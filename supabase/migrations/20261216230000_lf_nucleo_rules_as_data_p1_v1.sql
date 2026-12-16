-- E1-E3 only. Draft for independent review; no publication or PEP runtime change.
BEGIN;

-- E1: append effects by publishing a successor of the existing config key.
-- Preserve every previous member, metadata and historical version.
DO $config$
DECLARE v plataforma.config_global%ROWTYPE; next0 jsonb;
BEGIN
 SELECT * INTO v FROM plataforma.config_global
 WHERE scope='NUCLEO' AND config_key='EFECTOS_CONDUCTA' AND valid_from<=now()
 ORDER BY valid_from DESC LIMIT 1;
 IF NOT FOUND OR jsonb_typeof(v.config_value::jsonb) IS DISTINCT FROM 'array' THEN
   RAISE EXCEPTION 'NUCLEO_EFECTO_CONFIG_INVALIDO' USING HINT='Restaurar la versión vigente del vocabulario de conducta antes de agregar efectos.';
 END IF;
 next0:=v.config_value::jsonb;
 IF NOT next0 @> '["ESPERAR"]'::jsonb THEN next0:=next0||'["ESPERAR"]'::jsonb; END IF;
 IF NOT next0 @> '["CORREGIR"]'::jsonb THEN next0:=next0||'["CORREGIR"]'::jsonb; END IF;
 IF next0 IS DISTINCT FROM v.config_value::jsonb THEN
   INSERT INTO plataforma.config_global
   (scope,config_key,config_value,value_type,value_status,description,valid_from)
   VALUES(v.scope,v.config_key,next0::text,v.value_type,v.value_status,v.description,now());
 END IF;
END $config$;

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
 ('NUCLEO_EFECTO_CONFIG_INVALIDO','INTERNO','Vocabulario de conducta ausente o inválido','Restaurar la versión vigente del vocabulario de conducta.'),
 ('NUCLEO_EFECTO_INVALIDO','PROPUESTA','Efecto ajeno al vocabulario de la naturaleza','Elegir un efecto del vocabulario vigente de la naturaleza.'),
 ('NUCLEO_ERROR_ACCION_INVALIDA','INTERNO','Significado o acción correctiva insuficiente','Registrar significado y acción de al menos diez caracteres.'),
 ('NUCLEO_ERROR_CODIGO_INVALIDO','INTERNO','Código sin prefijo de familia activa','Usar prefijo de familia activa o NUCLEO_ histórico.'),
 ('NUCLEO_ERROR_PEP_INVALIDO','INTERNO','Puerta sin identidad de PEP registrado','Indicar un nodo MODULO.* registrado como puerta.');

COMMIT;
