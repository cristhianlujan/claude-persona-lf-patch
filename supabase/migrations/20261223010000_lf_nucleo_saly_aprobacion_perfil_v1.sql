-- SALY: toda regla necesita la aprobación registrada de un perfil distinto del que la propuso.
-- Con ella y nota de 85 o más se publica sola (D5, precisada por el dueño el 22/12/2026). Sin tablas nuevas.
-- El motor de lf_ops y saly debe ser el mismo código (lf_nucleo_autotest_conjunto_v1, J1 y J2):
-- lf_ops recibe el control APAGADO por configuración y sigue decidiendo igual. plataforma no cambia.
BEGIN;

DO $tablas$
DECLARE e text;
BEGIN
 FOREACH e IN ARRAY ARRAY['saly','lf_ops'] LOOP
  EXECUTE format('ALTER TABLE %I.nucleo_juicios ADD COLUMN perfil_aprobador text, ADD COLUMN perfil_ejecucion text,
   ADD CONSTRAINT nucleo_juicios_aprobacion_perfil CHECK ((perfil_aprobador IS NULL) = (perfil_ejecucion IS NULL)
    AND (perfil_aprobador IS NULL OR veredicto = ''PASS''))', e);
  EXECUTE format('COMMENT ON COLUMN %I.nucleo_juicios.perfil_aprobador IS %L', e, 'Perfil que aprobó este contenido exacto. Vacío: el juicio no acredita aprobación de un perfil.');
  EXECUTE format('COMMENT ON COLUMN %I.nucleo_juicios.perfil_ejecucion IS %L', e, 'Ejecución EJECUCION_PERFIL_LF cuya salida contiene el dictamen de esta regla.');
  EXECUTE format('INSERT INTO %I.nucleo_errores(codigo,puerta,significado,accion) VALUES (%L,%L,%L,%L),(%L,%L,%L,%L)', e,
   'NUCLEO_APROBACION_PERFIL_INVALIDA','JUICIO','La aprobación del perfil no está acreditada','Corregir cada fallo de validation_report y usar una ejecución terminada del perfil autorizado con el dictamen de esta versión.',
   'NUCLEO_PUBLICAR_SIN_PERFIL','PROMOCION','Falta la aprobación de un perfil','Obtener el dictamen del perfil autorizado para la familia sobre el contenido actual y registrarlo con el juicio.');
 END LOOP;
END $tablas$;

INSERT INTO saly.config_global(scope,config_key,config_value,value_type,value_status,description) VALUES
('NUCLEO_EVAL','PERFIL_OBLIGATORIO','true','BOOLEAN','REAL','Exige la aprobación de un perfil para publicar una regla. Solo el valor false lo desactiva.'),
('NUCLEO_EVAL','FAMILIAS_SIEMPRE_MANUAL','["MOTOR_DISPONIBLE"]','JSON','REAL','Familias de SALY que además del perfil requieren decisión del dueño: montos y topes del dinero disponible (plan aprobado el 22/12/2026).'),
('NUCLEO_EVAL','TIPOS_SIEMPRE_MANUAL','["LEGAL"]','JSON','REAL','Tipos de familia de SALY que además del perfil requieren decisión del dueño: ningún perfil reemplaza la validación legal.'),
('NUCLEO_EVAL','PERFILES_APROBADORES',$cfg${
 "negocio": "SALY",
 "familias": {
  "CARGA_MASIVA": [
   "PERFIL-PROCESS-ARCHITECT-LF"
  ],
  "TRA_ALTA_INDIVIDUAL": [
   "PERFIL-PROCESS-ARCHITECT-LF"
  ],
  "TRA_BAJA_INDIVIDUAL": [
   "PERFIL-PROCESS-ARCHITECT-LF"
  ],
  "TRA_BAJA_MASIVA": [
   "PERFIL-PROCESS-ARCHITECT-LF"
  ],
  "TRA_BUSQUEDA": [
   "PERFIL-PROCESS-ARCHITECT-LF"
  ],
  "TRA_MANTENIMIENTO_REACTIVACION": [
   "PERFIL-PROCESS-ARCHITECT-LF"
  ],
  "VINCULO_LABORAL": [
   "PERFIL-PROCESS-ARCHITECT-LF"
  ],
  "AUTORIZACIONES_EMPRESAS": [
   "PERFIL-PROCESS-ARCHITECT-LF"
  ],
  "GESTION_ADELANTOS": [
   "PERFIL-PROCESS-ARCHITECT-LF"
  ],
  "ONBOARDING": [
   "PERFIL-PROCESS-ARCHITECT-LF"
  ],
  "MOTOR_ABONOS": [
   "PERFIL-PROCESS-ARCHITECT-LF"
  ],
  "PAGOS_EMPRESA": [
   "PERFIL-PROCESS-ARCHITECT-LF"
  ],
  "TESORERIA_ABONOS": [
   "PERFIL-PROCESS-ARCHITECT-LF"
  ],
  "TESORERIA_COBRANZA": [
   "PERFIL-PROCESS-ARCHITECT-LF"
  ],
  "TESORERIA_CONCILIACION": [
   "PERFIL-PROCESS-ARCHITECT-LF"
  ],
  "TESORERIA_CONTROL": [
   "PERFIL-PROCESS-ARCHITECT-LF"
  ],
  "MOTOR_DISPONIBLE": [
   "PERFIL-PROCESS-ARCHITECT-LF"
  ],
  "CALENDARIO": [
   "PERFIL-PROCESS-ARCHITECT-LF"
  ],
  "LOGIN_B2B": [
   "PERFIL-SECURITY-ARCHITECT-LF"
  ],
  "TESORERIA_ACCESO": [
   "PERFIL-SECURITY-ARCHITECT-LF"
  ],
  "ADMIN_EMPRESAS": [
   "PERFIL-SECURITY-ARCHITECT-LF"
  ],
  "ADMIN_PERMISOS": [
   "PERFIL-SECURITY-ARCHITECT-LF"
  ],
  "ADMIN_NOTIFICACIONES": [
   "PERFIL-SECURITY-ARCHITECT-LF"
  ],
  "TESORERIA_SALDOS": [
   "PERFIL-DATA-ARCHITECT-LF"
  ],
  "TESORERIA_INFORMACION": [
   "PERFIL-DATA-ARCHITECT-LF"
  ],
  "REPORTES_EMPRESA": [
   "PERFIL-DATA-ARCHITECT-LF"
  ],
  "GOBERNANZA": [
   "PERFIL-DATA-ARCHITECT-LF"
  ]
 },
 "suplente": "PERFIL-QUALITY-PACK"
}$cfg$,'JSON','REAL','Perfil que aprueba cada familia de reglas. El suplente aprueba cuando el perfil de la familia propuso la regla. Una familia ausente no tiene aprobador y queda bloqueada.');

INSERT INTO public.lf_global_config(scope,config_key,config_value,value_type,value_status,description) VALUES
('NUCLEO_EVAL','PERFIL_OBLIGATORIO','false','BOOLEAN','REAL','Control de aprobación por perfil, apagado en LF hasta que el dueño lo active.');

CREATE FUNCTION saly.nucleo_perfil_obligatorio_v1() RETURNS boolean
LANGUAGE sql STABLE SET search_path TO 'pg_catalog','saly' AS $f$
 SELECT coalesce(saly.nucleo_param_valor_v1('NUCLEO_EVAL.PERFIL_OBLIGATORIO'),'true') <> 'false'
$f$;

-- Devuelve todos los fallos; una lista vacía acredita la aprobación.
CREATE FUNCTION saly.nucleo_aprobacion_perfil_fallas_v1(p_regla text, p_version integer, p_perfil text, p_ejecucion text)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog','saly' AS $f$
DECLARE
 f jsonb := '[]'; cfg jsonb; v_familia text; v_proponente text; v_perfiles jsonb; v_salida jsonb; v_ref text; e record;
BEGIN
 SELECT r.familia, v.origen->>'proponente' INTO v_familia, v_proponente
   FROM saly.nucleo_regla_versiones v JOIN saly.nucleo_reglas r ON r.codigo = v.regla
  WHERE v.regla = p_regla AND v.version = p_version;
 IF NOT FOUND THEN
  RETURN jsonb_build_array(jsonb_build_object('domain','regla','code','PERFIL_REGLA_INEXISTENTE','action','Indicar una versión existente de la regla.'));
 END IF;
 cfg := saly.nucleo_param_valor_v1('NUCLEO_EVAL.PERFILES_APROBADORES')::jsonb;
 v_perfiles := coalesce(cfg->'familias'->v_familia,'[]');

 IF v_proponente IS NULL THEN
  f := f || jsonb_build_object('domain','proponente','code','PERFIL_PROPONENTE_NO_ACREDITADO','action','Registrar origen.proponente en una revisión de la regla.');
 ELSIF v_proponente = p_perfil THEN
  f := f || jsonb_build_object('domain','proponente','code','PERFIL_ES_PROPONENTE','action','Pedir la aprobación a un perfil distinto del que propuso la regla.');
 END IF;

 IF v_perfiles = '[]'::jsonb THEN
  f := f || jsonb_build_object('domain','familia','code','PERFIL_FAMILIA_SIN_APROBADOR','action','Definir qué perfil aprueba la familia '||v_familia||'.');
 ELSIF NOT coalesce(v_perfiles ? p_perfil OR (cfg->>'suplente' = p_perfil AND v_perfiles ? v_proponente), false) THEN
  f := f || jsonb_build_object('domain','familia','code','PERFIL_NO_AUTORIZADO','action','La familia '||v_familia||' la aprueba: '||(SELECT string_agg(x,', ') FROM jsonb_array_elements_text(v_perfiles) x)||'.');
 END IF;

 SELECT x.operation_code, x.target_code, x.status, x.manifest->>'business' AS negocio INTO e
   FROM public.lf_operation_execution x WHERE x.execution_id = p_ejecucion;
 IF NOT FOUND THEN
  RETURN f || jsonb_build_object('domain','ejecucion','code','PERFIL_EJECUCION_INEXISTENTE','action','Indicar la ejecución real del perfil.');
 END IF;
 IF e.operation_code IS DISTINCT FROM 'EJECUCION_PERFIL_LF' OR e.target_code IS DISTINCT FROM p_perfil THEN
  f := f || jsonb_build_object('domain','ejecucion','code','PERFIL_EJECUCION_AJENA','action','Usar una ejecución del mismo perfil que aprueba.');
 END IF;
 IF e.negocio IS DISTINCT FROM cfg->>'negocio' THEN
  f := f || jsonb_build_object('domain','ejecucion','code','PERFIL_EJECUCION_OTRO_NEGOCIO','action','Usar una ejecución del perfil hecha para este negocio.');
 END IF;
 IF e.status IS DISTINCT FROM 'COMPLETED' OR (SELECT count(DISTINCT s.step_id) FROM public.lf_operation_execution_steps s
     WHERE s.execution_id = p_ejecucion AND s.step_id IN ('execute_profile','semantic_judge') AND s.status = 'STEP_PASS_WITH_EVIDENCE') <> 2 THEN
  f := f || jsonb_build_object('domain','ejecucion','code','PERFIL_EJECUCION_INCOMPLETA','action','Terminar la ejecución del perfil, incluido su juicio.');
 END IF;

 SELECT s.evidence_payload->'profile_output' INTO v_salida FROM public.lf_operation_execution_steps s
  WHERE s.execution_id = p_ejecucion AND s.step_id = 'execute_profile';
 IF coalesce(v_salida->>'status', v_salida->>'verdict','') NOT IN ('READY_FOR_REVIEW','PASS_TO_COMPOSER') THEN
  f := f || jsonb_build_object('domain','dictamen','code','PERFIL_RESULTADO_DEVUELTO','action','Resolver lo que devolvió el perfil y volver a ejecutarlo.');
 END IF;
 -- El dictamen es una línea propia de risks (remaining_risks en Calidad) con regla, versión y huella:
 -- una mención, una cita o una versión anterior no aprueban.
 v_salida := CASE WHEN jsonb_typeof(v_salida->'risks') = 'array' THEN v_salida->'risks' WHEN jsonb_typeof(v_salida->'remaining_risks') = 'array' THEN v_salida->'remaining_risks' ELSE '[]' END;
 v_ref := 'nucleo://'||lower(cfg->>'negocio')||'/'||p_regla||'@'||p_version||'?paquete=';
 IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_salida) x WHERE jsonb_typeof(x) = 'string'
     AND x #>> '{}' = v_ref||saly.nucleo_hash_paquete_v1(p_regla,p_version)||'&dictamen=APROBAR') THEN
  f := f || jsonb_build_object('domain','dictamen','code','PERFIL_SIN_DICTAMEN','action','La salida del perfil debe aprobar esta regla, versión y huella exactas.');
 END IF;
 IF EXISTS (SELECT 1 FROM jsonb_array_elements(v_salida) x WHERE jsonb_typeof(x) = 'string'
     AND starts_with(x #>> '{}', v_ref) AND right(x #>> '{}', 18) = '&dictamen=DEVOLVER') THEN
  f := f || jsonb_build_object('domain','dictamen','code','PERFIL_DICTAMEN_DEVUELTO','action','El perfil devolvió esta regla: corregirla y pedir otro dictamen.');
 END IF;
 RETURN f;
END $f$;

CREATE FUNCTION saly.nucleo_aprobada_por_perfil_v1(p_regla text, p_version integer) RETURNS boolean
LANGUAGE sql STABLE SET search_path TO 'pg_catalog','saly' AS $f$
 SELECT EXISTS (SELECT 1 FROM saly.nucleo_juicios j
  WHERE j.regla = p_regla AND j.version = p_version AND j.veredicto = 'PASS' AND j.perfil_aprobador IS NOT NULL
    AND j.hash_evaluado = saly.nucleo_hash_paquete_v1(p_regla,p_version)
    AND saly.nucleo_aprobacion_perfil_fallas_v1(p_regla,p_version,j.perfil_aprobador,j.perfil_ejecucion) = '[]'::jsonb)
$f$;

-- Control: reglas publicadas y vigentes sin aprobación acreditada.
CREATE FUNCTION saly.nucleo_vigentes_sin_perfil_v1()
RETURNS TABLE(regla text, version integer, familia text, publicada_desde timestamptz, exigible_desde timestamptz)
LANGUAGE sql STABLE SET search_path TO 'pg_catalog','saly' AS $f$
 SELECT v.regla, v.version, r.familia, v.publicada_desde, v.exigible_desde
   FROM saly.nucleo_regla_versiones v JOIN saly.nucleo_reglas r ON r.codigo = v.regla
  WHERE v.estado = 'PUBLICADA' AND v.vigente_hasta IS NULL AND NOT saly.nucleo_aprobada_por_perfil_v1(v.regla,v.version)
  ORDER BY v.exigible_desde, v.regla
$f$;

DO $motor$
DECLARE f text; e text;
BEGIN
 FOREACH f IN ARRAY ARRAY['nucleo_perfil_obligatorio_v1()','nucleo_aprobacion_perfil_fallas_v1(text,integer,text,text)','nucleo_aprobada_por_perfil_v1(text,integer)','nucleo_vigentes_sin_perfil_v1()'] LOOP
  EXECUTE replace(pg_get_functiondef(('saly.'||f)::regprocedure),'saly','lf_ops');
  FOREACH e IN ARRAY ARRAY['saly','lf_ops'] LOOP
   EXECUTE format('REVOKE ALL ON FUNCTION %I.%s FROM PUBLIC, anon, authenticated', e, f);
   EXECUTE format('GRANT EXECUTE ON FUNCTION %I.%s TO service_role', e, f);
  END LOOP;
 END LOOP;
END $motor$;

-- Cambios puntuales sobre el cuerpo publicado. Si el cuerpo cambió o el punto no es único, no se aplica nada.
CREATE FUNCTION pg_temp.parche(p_fn regprocedure, p_md5 text, p_cambios text[]) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE d text; c text[];
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid = p_fn) IS DISTINCT FROM p_md5 THEN
  RAISE EXCEPTION 'NUCLEO_PREDECESSOR_DRIFT: %', p_fn USING HINT='Comparar con la función publicada y conservar sus cambios.';
 END IF;
 d := pg_get_functiondef(p_fn);
 FOREACH c SLICE 1 IN ARRAY p_cambios LOOP
  IF (length(d) - length(replace(d, c[1], ''))) <> length(c[1]) THEN
   RAISE EXCEPTION 'NUCLEO_PARCHE_NO_UNICO: % en %', c[1], p_fn;
  END IF;
  d := replace(d, c[1], c[2]);
 END LOOP;
 EXECUTE d;
END $f$;
GRANT EXECUTE ON FUNCTION pg_temp.parche(regprocedure,text,text[]) TO PUBLIC;

SELECT pg_temp.parche(x.fn::regprocedure, x.huella, ARRAY[
 [$a$  INSERT INTO nucleo_juicios (regla, version,$a$,
  $b$  IF p ? 'aprobacion_perfil' AND (p->>'veredicto' IS DISTINCT FROM 'PASS' OR nucleo_aprobacion_perfil_fallas_v1(
       p->>'regla', v_ver, p#>>'{aprobacion_perfil,perfil}', p#>>'{aprobacion_perfil,ejecucion}') <> '[]'::jsonb) THEN
    RAISE EXCEPTION 'NUCLEO_APROBACION_PERFIL_INVALIDA: %', nucleo_aprobacion_perfil_fallas_v1(
       p->>'regla', v_ver, p#>>'{aprobacion_perfil,perfil}', p#>>'{aprobacion_perfil,ejecucion}');
  END IF;
  INSERT INTO nucleo_juicios (regla, version,$b$],
 [$a$llamadas_modelo, evidencia_ref)$a$, $b$llamadas_modelo, evidencia_ref, perfil_aprobador, perfil_ejecucion)$b$],
 [$a$p->>'evidencia_ref')$a$, $b$p->>'evidencia_ref', p#>>'{aprobacion_perfil,perfil}', p#>>'{aprobacion_perfil,ejecucion}')$b$]])
 FROM (VALUES ('saly.nucleo_juicio_registrar_v1(jsonb)','7270e3d9378e19b77cb9842e1eccbbf0'),('lf_ops.nucleo_juicio_registrar_v1(jsonb)','7270e3d9378e19b77cb9842e1eccbbf0')) x(fn,huella);

SELECT pg_temp.parche(x.fn::regprocedure, x.huella, ARRAY[
 [$a$  -- Requisitos para poder promover
$a$, $b$  -- Requisitos para poder promover
  IF nucleo_perfil_obligatorio_v1() AND NOT nucleo_aprobada_por_perfil_v1(p_regla, v_ver) THEN
    v_bloqueos := v_bloqueos || jsonb_build_object('dimension','PERFIL','detalle','Falta la aprobación de un perfil autorizado para la familia ' || r.familia || ' sobre el contenido actual');
  END IF;
$b$]])
 FROM (VALUES ('saly.nucleo_regla_evaluar_v1(text,boolean)','6311cba9143cac2660dfb47b9a3e6e64'),('lf_ops.nucleo_regla_evaluar_v1(text,boolean)','539ef8d5851082ca3a42d173c2642474')) x(fn,huella);

SELECT pg_temp.parche(x.fn::regprocedure, x.huella, ARRAY[
 [$a$  v_plazo := CASE$a$, $b$  IF nucleo_perfil_obligatorio_v1() AND NOT nucleo_aprobada_por_perfil_v1(p_regla, p_version) THEN
    RAISE EXCEPTION 'NUCLEO_PUBLICAR_SIN_PERFIL: % v% no tiene la aprobación de un perfil sobre su contenido actual', p_regla, p_version;
  END IF;
  v_plazo := CASE$b$]])
 FROM (VALUES ('saly.nucleo_version_publicar_v1(text,integer)','4f9e1584541597e626ccfa8ddb817962'),('lf_ops.nucleo_version_publicar_v1(text,integer)','4f9e1584541597e626ccfa8ddb817962')) x(fn,huella);

-- Los autotests heredados prueban el cálculo de la nota; el control nuevo tiene su propia prueba.
SELECT pg_temp.parche('saly.nucleo_autotest_datos_v1()','90aecc2c8f264d780e009b6fff5b1a32', ARRAY[
 [$a$BEGIN
$a$, $b$BEGIN
  UPDATE saly.config_global SET config_value = 'false' WHERE scope = 'NUCLEO_EVAL' AND config_key = 'PERFIL_OBLIGATORIO';
$b$]]);
SELECT pg_temp.parche('lf_ops.nucleo_autotest_datos_v1()','358a94f98599e7ce6e4e6fb8ea9ddb51', ARRAY[
 [$a$BEGIN
$a$, $b$BEGIN
  UPDATE public.lf_global_config SET config_value = 'false' WHERE scope = 'NUCLEO_EVAL' AND config_key = 'PERFIL_OBLIGATORIO';
$b$]]);

-- Harness: el juicio puede traer la aprobación de un perfil. El formulario anterior sigue siendo válido.
SELECT pg_temp.parche('public.lf_nucleo_rule_governed_v1(jsonb,text,text,text)','0e6b6b9ab4d163658d0663511add3557', ARRAY[
 [$a$RAISE EXCEPTION 'NUCLEO_JUICIO_HASH_DISTINTO'; END IF;
$a$, $b$RAISE EXCEPTION 'NUCLEO_JUICIO_HASH_DISTINTO'; END IF;
     IF data0 ? 'aprobacion_perfil' THEN
      f:=CASE WHEN negocio0='saly' THEN saly.nucleo_aprobacion_perfil_fallas_v1(code0,v,data0#>>'{aprobacion_perfil,perfil}',data0#>>'{aprobacion_perfil,ejecucion}')
       ELSE jsonb_build_array(jsonb_build_object('domain','negocio','code','PERFIL_NEGOCIO_NO_HABILITADO','action','La aprobación por perfil está habilitada solo en saly.')) END;
      IF f<>'[]'::jsonb THEN
       result0:=jsonb_build_object('validation_report',jsonb_build_object('schema_version','lf-validation-report/v1',
        'verdict','FAIL','failures',f,'failure_count',jsonb_array_length(f)));
       IF negocio0='saly' THEN RAISE EXCEPTION 'NUCLEO_APROBACION_PERFIL_INVALIDA'; END IF;
       RAISE EXCEPTION 'NUCLEO_REQUEST_SCHEMA_INVALID';
      END IF;
     END IF;
$b$]]);

GRANT lf_governance_owner_v3 TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA private TO lf_governance_owner_v3;
SET LOCAL ROLE lf_governance_owner_v3;
SELECT pg_temp.parche('private.fn_lf_typed_evidence_payload_valid_v3(text,jsonb)','0056e087d9d2c51ae2fa450cd1a415ba', ARRAY[
 [$a$'llamadas_modelo','evidencia_ref'])='{}'::jsonb$a$, $b$'llamadas_modelo','evidencia_ref','aprobacion_perfil'])='{}'::jsonb
            and (not ((p_payload->'payload') ? 'aprobacion_perfil') or (
              p_payload#>>'{payload,veredicto}'='PASS'
              and jsonb_typeof(p_payload#>'{payload,aprobacion_perfil}')='object'
              and ((p_payload#>'{payload,aprobacion_perfil}') - array['perfil','ejecucion'])='{}'::jsonb
              and jsonb_typeof(p_payload#>'{payload,aprobacion_perfil,perfil}')='string'
              and p_payload#>>'{payload,aprobacion_perfil,perfil}' ~ '^PERFIL-[A-Z0-9-]{1,79}$'
              and jsonb_typeof(p_payload#>'{payload,aprobacion_perfil,ejecucion}')='string'
              and p_payload#>>'{payload,aprobacion_perfil,ejecucion}' ~ '^[A-Z][A-Z0-9_-]{4,159}$'))$b$]]);
RESET ROLE;
REVOKE CREATE ON SCHEMA private FROM lf_governance_owner_v3;
REVOKE lf_governance_owner_v3 FROM postgres GRANTED BY postgres;

DO $check$
BEGIN
 IF NOT saly.nucleo_perfil_obligatorio_v1() OR lf_ops.nucleo_perfil_obligatorio_v1() THEN
  RAISE EXCEPTION 'NUCLEO_PERFIL_CONTROL_INESPERADO' USING HINT='Debe quedar encendido en saly y apagado en lf_ops.';
 END IF;
END $check$;
COMMIT;
