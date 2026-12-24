-- SALY: toda regla necesita la aprobación registrada de un perfil distinto del que la propuso.
-- Con ella y nota de 85 o más se publica sola (D5, precisada por el dueño el 22/12/2026). Sin tablas nuevas.
-- El motor de lf_ops y saly debe ser el mismo código (lf_nucleo_autotest_conjunto_v1, J1 y J2):
-- lf_ops recibe el control APAGADO por configuración y sigue decidiendo igual. plataforma no cambia.
BEGIN;

-- Se reemplazan los cuerpos publicados exactos. Si alguno cambió, no se aplica nada.
DO $pin$
DECLARE v text;
BEGIN
 SELECT string_agg(x.fn, ', ') INTO v FROM (VALUES
  ('saly.nucleo_juicio_registrar_v1(jsonb)','7270e3d9378e19b77cb9842e1eccbbf0'),
  ('lf_ops.nucleo_juicio_registrar_v1(jsonb)','7270e3d9378e19b77cb9842e1eccbbf0'),
  ('saly.nucleo_regla_evaluar_v1(text,boolean)','6311cba9143cac2660dfb47b9a3e6e64'),
  ('lf_ops.nucleo_regla_evaluar_v1(text,boolean)','539ef8d5851082ca3a42d173c2642474'),
  ('saly.nucleo_version_publicar_v1(text,integer)','4f9e1584541597e626ccfa8ddb817962'),
  ('lf_ops.nucleo_version_publicar_v1(text,integer)','4f9e1584541597e626ccfa8ddb817962'),
  ('saly.nucleo_autotest_datos_v1()','90aecc2c8f264d780e009b6fff5b1a32'),
  ('lf_ops.nucleo_autotest_datos_v1()','358a94f98599e7ce6e4e6fb8ea9ddb51'),
  ('public.lf_nucleo_rule_governed_v1(jsonb,text,text,text)','0e6b6b9ab4d163658d0663511add3557'),
  ('private.fn_lf_typed_evidence_payload_valid_v3(text,jsonb)','0056e087d9d2c51ae2fa450cd1a415ba')
 ) x(fn,huella) WHERE (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = x.fn::regprocedure) IS DISTINCT FROM x.huella;
 IF v IS NOT NULL THEN
  RAISE EXCEPTION 'NUCLEO_PREDECESSOR_DRIFT: %', v USING HINT='Comparar con la función publicada y conservar sus cambios.';
 END IF;
END $pin$;

ALTER TABLE saly.nucleo_juicios
 ADD COLUMN perfil_aprobador text,
 ADD COLUMN perfil_ejecucion text,
 ADD CONSTRAINT nucleo_juicios_aprobacion_perfil CHECK (
  (perfil_aprobador IS NULL) = (perfil_ejecucion IS NULL)
  AND (perfil_aprobador IS NULL OR veredicto = 'PASS'));
COMMENT ON COLUMN saly.nucleo_juicios.perfil_aprobador IS 'Perfil que aprobó este contenido exacto. Vacío: el juicio no acredita aprobación de un perfil.';
COMMENT ON COLUMN saly.nucleo_juicios.perfil_ejecucion IS 'Ejecución EJECUCION_PERFIL_LF cuya salida contiene el dictamen de esta regla.';
INSERT INTO saly.nucleo_errores(codigo,puerta,significado,accion) VALUES
('NUCLEO_APROBACION_PERFIL_INVALIDA','JUICIO','La aprobación del perfil no está acreditada','Corregir cada fallo de validation_report y usar una ejecución terminada del perfil autorizado con el dictamen de esta versión.'),
('NUCLEO_PUBLICAR_SIN_PERFIL','PROMOCION','Falta la aprobación de un perfil','Obtener el dictamen del perfil autorizado para la familia sobre el contenido actual y registrarlo con el juicio.');

ALTER TABLE lf_ops.nucleo_juicios
 ADD COLUMN perfil_aprobador text,
 ADD COLUMN perfil_ejecucion text,
 ADD CONSTRAINT nucleo_juicios_aprobacion_perfil CHECK (
  (perfil_aprobador IS NULL) = (perfil_ejecucion IS NULL)
  AND (perfil_aprobador IS NULL OR veredicto = 'PASS'));
COMMENT ON COLUMN lf_ops.nucleo_juicios.perfil_aprobador IS 'Perfil que aprobó este contenido exacto. Vacío: el juicio no acredita aprobación de un perfil.';
COMMENT ON COLUMN lf_ops.nucleo_juicios.perfil_ejecucion IS 'Ejecución EJECUCION_PERFIL_LF cuya salida contiene el dictamen de esta regla.';
INSERT INTO lf_ops.nucleo_errores(codigo,puerta,significado,accion) VALUES
('NUCLEO_APROBACION_PERFIL_INVALIDA','JUICIO','La aprobación del perfil no está acreditada','Corregir cada fallo de validation_report y usar una ejecución terminada del perfil autorizado con el dictamen de esta versión.'),
('NUCLEO_PUBLICAR_SIN_PERFIL','PROMOCION','Falta la aprobación de un perfil','Obtener el dictamen del perfil autorizado para la familia sobre el contenido actual y registrarlo con el juicio.');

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

-- Motor de saly.
CREATE OR REPLACE FUNCTION saly.nucleo_perfil_obligatorio_v1()
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'saly'
AS $function$
 SELECT coalesce(saly.nucleo_param_valor_v1('NUCLEO_EVAL.PERFIL_OBLIGATORIO'),'true') <> 'false'
$function$;

-- Devuelve todos los fallos; una lista vacía acredita la aprobación.
CREATE OR REPLACE FUNCTION saly.nucleo_aprobacion_perfil_fallas_v1(p_regla text, p_version integer, p_perfil text, p_ejecucion text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'saly'
AS $function$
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
END $function$;

CREATE OR REPLACE FUNCTION saly.nucleo_aprobada_por_perfil_v1(p_regla text, p_version integer)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'saly'
AS $function$
 SELECT EXISTS (SELECT 1 FROM saly.nucleo_juicios j
  WHERE j.regla = p_regla AND j.version = p_version AND j.veredicto = 'PASS' AND j.perfil_aprobador IS NOT NULL
    AND j.hash_evaluado = saly.nucleo_hash_paquete_v1(p_regla,p_version)
    AND saly.nucleo_aprobacion_perfil_fallas_v1(p_regla,p_version,j.perfil_aprobador,j.perfil_ejecucion) = '[]'::jsonb)
$function$;

-- Control: reglas publicadas y vigentes sin aprobación acreditada.
CREATE OR REPLACE FUNCTION saly.nucleo_vigentes_sin_perfil_v1()
 RETURNS TABLE(regla text, version integer, familia text, publicada_desde timestamp with time zone, exigible_desde timestamp with time zone)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'saly'
AS $function$
 SELECT v.regla, v.version, r.familia, v.publicada_desde, v.exigible_desde
   FROM saly.nucleo_regla_versiones v JOIN saly.nucleo_reglas r ON r.codigo = v.regla
  WHERE v.estado = 'PUBLICADA' AND v.vigente_hasta IS NULL AND NOT saly.nucleo_aprobada_por_perfil_v1(v.regla,v.version)
  ORDER BY v.exigible_desde, v.regla
$function$;

REVOKE ALL ON FUNCTION saly.nucleo_perfil_obligatorio_v1(), saly.nucleo_aprobacion_perfil_fallas_v1(text,integer,text,text), saly.nucleo_aprobada_por_perfil_v1(text,integer), saly.nucleo_vigentes_sin_perfil_v1() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION saly.nucleo_perfil_obligatorio_v1(), saly.nucleo_aprobacion_perfil_fallas_v1(text,integer,text,text), saly.nucleo_aprobada_por_perfil_v1(text,integer), saly.nucleo_vigentes_sin_perfil_v1() TO service_role;

CREATE OR REPLACE FUNCTION saly.nucleo_juicio_registrar_v1(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'saly', 'public'
AS $function$
DECLARE
  v_ver integer; v_hash text; v_falta text; v_cal numeric; v_sem numeric; v_coh numeric; v_min numeric; v_id bigint;
BEGIN
  SELECT version INTO v_ver FROM nucleo_regla_versiones WHERE regla = p->>'regla' AND estado = 'CANDIDATA';
  IF v_ver IS NULL THEN RAISE EXCEPTION 'NUCLEO_JUICIO_SIN_VERSION_CANDIDATA: %', p->>'regla'; END IF;
  v_hash := nucleo_hash_paquete_v1(p->>'regla', v_ver);
  IF p->>'hash_evaluado' IS DISTINCT FROM v_hash THEN
    RAISE EXCEPTION 'NUCLEO_JUICIO_HASH_DISTINTO: el juez evaluó % y el paquete vigente es %', p->>'hash_evaluado', v_hash;
  END IF;
  SELECT string_agg(r.codigo, ', ' ORDER BY r.codigo) INTO v_falta FROM nucleo_rubrica r
   WHERE r.estado = 'ACTIVO' AND (
     jsonb_typeof(p->'puntajes'->r.codigo->'puntaje') = 'number'
     AND (p->'puntajes'->r.codigo->>'puntaje')::numeric BETWEEN 0 AND 1
     AND ((p->'puntajes'->r.codigo->>'puntaje')::numeric = 1 OR length(btrim(COALESCE(p->'puntajes'->r.codigo->>'observacion',''))) >= 10)) IS NOT TRUE;
  IF v_falta IS NOT NULL THEN
    RAISE EXCEPTION 'NUCLEO_JUICIO_RUBRICA_INCOMPLETA: falta puntaje (0 a 1) u observación (si es menor que 1) en: %', v_falta;
  END IF;
  SELECT avg((p->'puntajes'->codigo->>'puntaje')::numeric) FILTER (WHERE dimension = 'CALIDAD'),
         avg((p->'puntajes'->codigo->>'puntaje')::numeric) FILTER (WHERE dimension = 'SEMANTICA'),
         avg((p->'puntajes'->codigo->>'puntaje')::numeric) FILTER (WHERE dimension = 'COHERENCIA')
    INTO v_cal, v_sem, v_coh FROM nucleo_rubrica WHERE estado = 'ACTIVO';
  v_min := nucleo_config_num_v1('NUCLEO_EVAL.UMBRAL_DIMENSION');
  IF p->>'veredicto' = 'PASS' AND least(v_cal, v_sem, v_coh) < v_min THEN
    RAISE EXCEPTION 'NUCLEO_JUICIO_VEREDICTO_INCOHERENTE: PASS con una dimensión bajo % (calidad %, semántica %, coherencia %)', v_min, round(v_cal,2), round(v_sem,2), round(v_coh,2);
  END IF;
  IF p ? 'aprobacion_perfil' AND (p->>'veredicto' IS DISTINCT FROM 'PASS' OR nucleo_aprobacion_perfil_fallas_v1(
       p->>'regla', v_ver, p#>>'{aprobacion_perfil,perfil}', p#>>'{aprobacion_perfil,ejecucion}') <> '[]'::jsonb) THEN
    RAISE EXCEPTION 'NUCLEO_APROBACION_PERFIL_INVALIDA: %', nucleo_aprobacion_perfil_fallas_v1(
       p->>'regla', v_ver, p#>>'{aprobacion_perfil,perfil}', p#>>'{aprobacion_perfil,ejecucion}');
  END IF;
  INSERT INTO nucleo_juicios (regla, version, hash_evaluado, veredicto, calidad, semantica, coherencia, puntajes, juez, modo,
                              revisor_es_productor, llamadas_modelo, evidencia_ref, perfil_aprobador, perfil_ejecucion)
  VALUES (p->>'regla', v_ver, v_hash, p->>'veredicto', round(v_cal,3), round(v_sem,3), round(v_coh,3), p->'puntajes', p->>'juez',
          p->>'modo', (p->>'revisor_es_productor')::boolean, (p->>'llamadas_modelo')::int, p->>'evidencia_ref', p#>>'{aprobacion_perfil,perfil}', p#>>'{aprobacion_perfil,ejecucion}')
  RETURNING id INTO v_id;
  RETURN jsonb_build_object('juicio_id', v_id, 'version', v_ver, 'calidad', round(v_cal,3), 'semantica', round(v_sem,3), 'coherencia', round(v_coh,3));
END $function$;

CREATE OR REPLACE FUNCTION saly.nucleo_regla_evaluar_v1(p_regla text, p_registrar boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'saly', 'public'
AS $function$
DECLARE
  r record; fam record; j record; t record;
  v_ver integer; v_hash text; v_motivos jsonb := '[]'; v_bloqueos jsonb := '[]';
  v_req integer; v_cub integer; v_faltan text; v_fallan text; v_fallan_n integer[] := '{}'; v_prof numeric; v_cal numeric := 0; v_sem numeric := 0;
  v_juicio_ok boolean := false; v_fres numeric := 0; v_nota integer; v_dec text; v_res jsonb; v_txt text; v_id bigint;
  pp numeric; pc numeric; ps numeric; pj numeric; pf numeric; u_auto numeric; u_manual numeric; u_dim numeric; v_cfg jsonb;
  v_siempre boolean;
BEGIN
  SELECT * INTO r FROM nucleo_reglas WHERE codigo = p_regla;
  IF NOT FOUND THEN RAISE EXCEPTION 'NUCLEO_REGLA_INEXISTENTE: %', p_regla; END IF;
  SELECT version INTO v_ver FROM nucleo_regla_versiones WHERE regla = p_regla AND estado = 'CANDIDATA';
  IF v_ver IS NULL THEN RETURN jsonb_build_object('regla', p_regla, 'decision', 'NO_APLICA', 'estado', r.estado); END IF;
  SELECT * INTO fam FROM nucleo_familias WHERE codigo = r.familia;

  pp := nucleo_config_num_v1('NUCLEO_EVAL.PESO_PROFUNDIDAD'); pc := nucleo_config_num_v1('NUCLEO_EVAL.PESO_CALIDAD');
  ps := nucleo_config_num_v1('NUCLEO_EVAL.PESO_SEMANTICA');  pj := nucleo_config_num_v1('NUCLEO_EVAL.PESO_JUICIO');
  pf := nucleo_config_num_v1('NUCLEO_EVAL.PESO_FRESCURA');
  IF pp + pc + ps + pj + pf <> 100 THEN RAISE EXCEPTION 'NUCLEO_EVAL_PESOS_INVALIDOS: suman %', pp + pc + ps + pj + pf; END IF;
  u_auto := nucleo_config_num_v1('NUCLEO_EVAL.UMBRAL_AUTO'); u_manual := nucleo_config_num_v1('NUCLEO_EVAL.UMBRAL_MANUAL');
  u_dim := nucleo_config_num_v1('NUCLEO_EVAL.UMBRAL_DIMENSION');
  IF u_manual > u_auto THEN RAISE EXCEPTION 'NUCLEO_EVAL_UMBRALES_INVALIDOS: manual % > auto %', u_manual, u_auto; END IF;
  v_cfg := jsonb_build_object('pesos', jsonb_build_array(pp, pc, ps, pj, pf), 'umbral_auto', u_auto, 'umbral_manual', u_manual,
           'umbral_dimension', u_dim, 'dias_frescura', nucleo_config_num_v1('NUCLEO_EVAL.DIAS_FRESCURA'));

  v_hash := nucleo_hash_paquete_v1(p_regla, v_ver);

  -- Pruebas guardadas: se vuelven a ejecutar ahora (con los parámetros vigentes)
  FOR t IN SELECT * FROM nucleo_regla_pruebas WHERE regla = p_regla AND version = v_ver ORDER BY n LOOP
    BEGIN
      v_res := nucleo_eval_v1((SELECT condicion FROM nucleo_regla_versiones WHERE regla = p_regla AND version = v_ver), t.entrada);
      IF v_res IS DISTINCT FROM t.esperado THEN v_fallan := concat_ws(', ', v_fallan, 'prueba ' || t.n); v_fallan_n := v_fallan_n || t.n; END IF;
    EXCEPTION WHEN others THEN v_fallan := concat_ws(', ', v_fallan, 'prueba ' || t.n || ' (' || SQLERRM || ')'); v_fallan_n := v_fallan_n || t.n;
    END;
  END LOOP;
  IF v_fallan IS NOT NULL THEN
    v_motivos := v_motivos || jsonb_build_object('dimension','PRUEBAS','detalle','Fallan con los parámetros vigentes: ' || v_fallan);
  END IF;

  -- Profundidad: casuísticas requeridas cubiertas por una prueba que pasa
  SELECT count(*), count(*) FILTER (WHERE cubierta), string_agg(codigo, ', ' ORDER BY codigo) FILTER (WHERE NOT cubierta)
    INTO v_req, v_cub, v_faltan
    FROM (SELECT k.codigo, EXISTS (
            SELECT 1 FROM nucleo_regla_pruebas t2 WHERE t2.regla = p_regla AND t2.version = v_ver AND t2.casuistica = k.codigo
               AND t2.n <> ALL (v_fallan_n)) AS cubierta
            FROM nucleo_casuisticas k
           WHERE k.estado = 'ACTIVA' AND k.naturaleza = r.naturaleza AND (k.familia IS NULL OR k.familia = r.familia)
             AND k.forma IN ('TODAS', nucleo_forma_condicion_v1((SELECT condicion FROM nucleo_regla_versiones WHERE regla = p_regla AND version = v_ver)))) x;
  v_prof := CASE WHEN v_req = 0 THEN 0 ELSE v_cub::numeric / v_req END;
  IF v_req = 0 THEN v_motivos := v_motivos || jsonb_build_object('dimension','PROFUNDIDAD','detalle','No hay casuísticas definidas para esta familia, naturaleza y forma de condición');
  ELSIF v_faltan IS NOT NULL THEN v_motivos := v_motivos || jsonb_build_object('dimension','PROFUNDIDAD','detalle','Faltan pruebas para las casuísticas: ' || v_faltan);
  END IF;

  -- Juicio vigente: el último de esta versión, atado al hash actual
  SELECT * INTO j FROM nucleo_juicios WHERE regla = p_regla AND version = v_ver ORDER BY id DESC LIMIT 1;
  IF j.id IS NULL THEN
    v_bloqueos := v_bloqueos || jsonb_build_object('dimension','JUICIO','detalle','No tiene juicio: debe juzgarse contra la rúbrica');
  ELSIF j.hash_evaluado <> v_hash THEN
    v_bloqueos := v_bloqueos || jsonb_build_object('dimension','JUICIO','detalle','El juicio corresponde a otro contenido: debe rejuzgarse');
  ELSE
    v_cal := j.calidad; v_sem := least(j.semantica, j.coherencia);
    v_juicio_ok := j.veredicto = 'PASS';
    v_fres := CASE WHEN j.created_at >= now() - make_interval(days => nucleo_config_num_v1('NUCLEO_EVAL.DIAS_FRESCURA')::int) THEN 1
                   ELSE nucleo_config_num_v1('NUCLEO_EVAL.FRESCURA_VENCIDA') END;
    IF v_fres < 1 THEN v_motivos := v_motivos || jsonb_build_object('dimension','FRESCURA','detalle','El juicio superó los días de frescura'); END IF;
    SELECT string_agg(format('%s (%s): %s', k.key, k.value->>'puntaje', k.value->>'observacion'), '; ' ORDER BY k.key) INTO v_txt
      FROM jsonb_each(j.puntajes) k WHERE (k.value->>'puntaje')::numeric < 1;
    IF j.calidad < u_dim OR j.semantica < u_dim OR j.coherencia < u_dim OR j.veredicto = 'DEVOLVER' OR v_txt IS NOT NULL THEN
      v_motivos := v_motivos || jsonb_build_object('dimension','JUEZ','detalle', CASE WHEN j.veredicto = 'DEVOLVER' THEN 'El juez devolvió la regla. ' ELSE '' END || COALESCE(v_txt,''));
    END IF;
  END IF;

  -- Requisitos para poder promover
  IF nucleo_perfil_obligatorio_v1() AND NOT nucleo_aprobada_por_perfil_v1(p_regla, v_ver) THEN
    v_bloqueos := v_bloqueos || jsonb_build_object('dimension','PERFIL','detalle','Falta la aprobación de un perfil autorizado para la familia ' || r.familia || ' sobre el contenido actual');
  END IF;
  SELECT string_agg(d.destino, ', ') INTO v_txt FROM nucleo_relaciones d JOIN nucleo_reglas x ON x.codigo = d.destino
   WHERE d.origen = p_regla AND d.tipo = 'DEPENDE' AND x.estado <> 'VIGENTE';
  IF v_txt IS NOT NULL THEN v_bloqueos := v_bloqueos || jsonb_build_object('dimension','DEPENDENCIAS','detalle','Depende de reglas no vigentes: ' || v_txt); END IF;
  SELECT string_agg(DISTINCT x->>'param', ', ') INTO v_txt
    FROM nucleo_nodos_condicion_v1((SELECT condicion FROM nucleo_regla_versiones WHERE regla = p_regla AND version = v_ver)) x
   WHERE x ? 'param' AND EXISTS (SELECT 1 FROM saly.config_global g WHERE g.scope || '.' || g.config_key = x->>'param'
         AND g.valid_from <= now() AND g.value_status <> 'REAL'
         AND g.valid_from = (SELECT max(g2.valid_from) FROM saly.config_global g2 WHERE g2.scope = g.scope AND g2.config_key = g.config_key AND g2.valid_from <= now()));
  IF v_txt IS NOT NULL THEN v_bloqueos := v_bloqueos || jsonb_build_object('dimension','VALOR_REAL','detalle','Usa parámetros con valor de muestra: ' || v_txt); END IF;
  WITH RECURSIVE dn(c) AS (
      SELECT a.nodo FROM nucleo_aplicaciones a WHERE a.regla = p_regla AND a.modo = 'FIJA'
      UNION ALL SELECT n.codigo FROM nucleo_nodos n JOIN dn ON n.padre = dn.c)
  SELECT string_agg(DISTINCT x.codigo || ' en ' || a.nodo, ', ') INTO v_txt
    FROM nucleo_reglas x JOIN nucleo_aplicaciones a ON a.regla = x.codigo
   WHERE x.clave = r.clave AND x.codigo <> p_regla AND x.estado IN ('CANDIDATA','VIGENTE') AND a.nodo IN (SELECT c FROM dn);
  IF v_txt IS NOT NULL THEN v_bloqueos := v_bloqueos || jsonb_build_object('dimension','FIJA','detalle','Es FIJA y hay reglas de la misma clave debajo que deben resolverse: ' || v_txt); END IF;

  v_nota := round(pp * v_prof + pc * v_cal + ps * v_sem + pj * (CASE WHEN v_juicio_ok THEN 1 ELSE 0 END) + pf * v_fres);
  v_siempre := COALESCE(nucleo_param_valor_v1('NUCLEO_EVAL.TIPOS_SIEMPRE_MANUAL')::jsonb, '[]') @> jsonb_build_array(fam.tipo)
            OR COALESCE(nucleo_param_valor_v1('NUCLEO_EVAL.FAMILIAS_SIEMPRE_MANUAL')::jsonb, '[]') @> jsonb_build_array(r.familia);
  v_dec := CASE
    WHEN jsonb_array_length(v_bloqueos) > 0 THEN 'BLOQUEADA'
    WHEN v_fallan IS NOT NULL OR j.veredicto = 'DEVOLVER' OR v_nota < u_manual THEN 'DEVUELTA'
    WHEN v_nota < u_auto OR v_siempre THEN 'MANUAL'
    ELSE 'AUTO' END;
  IF v_dec = 'MANUAL' AND v_siempre THEN
    v_motivos := v_motivos || jsonb_build_object('dimension','POLITICA','detalle','La familia ' || r.familia || ' siempre requiere decisión humana');
  END IF;
  IF v_dec = 'MANUAL' AND v_nota < u_auto THEN
    v_motivos := v_motivos || jsonb_build_object('dimension','NOTA','detalle', format('Nota %s bajo el umbral automático %s', v_nota, u_auto));
  END IF;
  IF v_dec = 'DEVUELTA' AND v_nota < u_manual THEN
    v_motivos := v_motivos || jsonb_build_object('dimension','NOTA','detalle', format('Nota %s bajo el umbral de revisión %s', v_nota, u_manual));
  END IF;

  IF p_registrar THEN
    INSERT INTO nucleo_evaluaciones (regla, version, hash_paquete, nota, decision, componentes, motivos, config_usada, juicio_id)
    VALUES (p_regla, v_ver, v_hash, v_nota, v_dec,
            jsonb_build_object('profundidad', round(v_prof,3), 'calidad', v_cal, 'semantica', v_sem, 'juicio', v_juicio_ok, 'frescura', v_fres),
            v_bloqueos || v_motivos, v_cfg, j.id)
    RETURNING id INTO v_id;
  END IF;
  RETURN jsonb_build_object('regla', p_regla, 'version', v_ver, 'hash_paquete', v_hash, 'nota', v_nota, 'decision', v_dec,
    'componentes', jsonb_build_object('profundidad', round(v_prof,3), 'calidad', v_cal, 'semantica', v_sem, 'juicio', v_juicio_ok, 'frescura', v_fres),
    'motivos', v_bloqueos || v_motivos, 'evaluacion_id', v_id);
END $function$;

CREATE OR REPLACE FUNCTION saly.nucleo_version_publicar_v1(p_regla text, p_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'saly', 'public'
AS $function$
DECLARE v record; ev record; v_hash text; v_plazo integer;
BEGIN
  SELECT * INTO v FROM nucleo_regla_versiones WHERE regla = p_regla AND version = p_version FOR UPDATE;
  IF NOT FOUND OR v.estado <> 'CANDIDATA' THEN RAISE EXCEPTION 'NUCLEO_PUBLICAR_NO_CANDIDATA: % v%', p_regla, p_version; END IF;
  v_hash := nucleo_hash_paquete_v1(p_regla, p_version);
  SELECT * INTO ev FROM nucleo_evaluaciones WHERE regla = p_regla ORDER BY id DESC LIMIT 1;
  IF ev.id IS NULL OR ev.version <> p_version OR ev.hash_paquete <> v_hash OR NOT (
       ev.decision = 'AUTO' OR (ev.decision = 'MANUAL' AND EXISTS (
         SELECT 1 FROM nucleo_decisiones d WHERE d.evaluacion_id = ev.id AND d.decision = 'APROBAR'))) THEN
    RAISE EXCEPTION 'NUCLEO_PUBLICAR_SIN_PROMOCION: % v% no tiene evaluación AUTO ni aprobación sobre su contenido actual', p_regla, p_version;
  END IF;
  IF nucleo_perfil_obligatorio_v1() AND NOT nucleo_aprobada_por_perfil_v1(p_regla, p_version) THEN
    RAISE EXCEPTION 'NUCLEO_PUBLICAR_SIN_PERFIL: % v% no tiene la aprobación de un perfil sobre su contenido actual', p_regla, p_version;
  END IF;
  v_plazo := CASE WHEN v.impacto = 'NINGUNO' THEN 0
                  ELSE COALESCE(v.plazo_dias, nucleo_config_num_v1('NUCLEO.PLAZO_IMPLEMENTACION_DIAS')::int) END;
  PERFORM set_config('lf.nucleo_publicando', p_regla || ':' || p_version, true);
  UPDATE nucleo_regla_versiones SET vigente_hasta = now()
   WHERE regla = p_regla AND estado = 'PUBLICADA' AND vigente_hasta IS NULL;
  UPDATE nucleo_regla_versiones SET estado = 'PUBLICADA', publicada_desde = now(), exigible_desde = now() + make_interval(days => v_plazo)
   WHERE regla = p_regla AND version = p_version;
  PERFORM set_config('lf.nucleo_publicando', '', true);
  UPDATE nucleo_reglas SET estado = 'VIGENTE' WHERE codigo = p_regla AND estado <> 'VIGENTE';
  RETURN jsonb_build_object('regla', p_regla, 'version', p_version, 'exigible_en_dias', v_plazo);
END $function$;

-- Los autotests heredados prueban el cálculo de la nota; el control tiene su propia prueba PG17.
CREATE OR REPLACE FUNCTION saly.nucleo_autotest_datos_v1()
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'saly', 'public'
AS $function$
DECLARE v_raiz text := (SELECT codigo FROM saly.nucleo_nodos WHERE nivel = 'GLOBAL');
BEGIN
  UPDATE saly.config_global SET config_value = 'false' WHERE scope = 'NUCLEO_EVAL' AND config_key = 'PERFIL_OBLIGATORIO';
  IF v_raiz IS NULL THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_SIN_RAIZ'; END IF;
  INSERT INTO saly.nucleo_familias (codigo, dominio, origen, descripcion, estado, min_pruebas, tipo) VALUES
    ('ZZT_FAM','BACKEND','NUEVA','Familia de prueba del núcleo (autotest)','ACTIVA',2,'TECNICA'),
    ('ZZT_FAM_MANUAL','BACKEND','NUEVA','Familia de prueba que siempre pide decisión humana (autotest)','ACTIVA',2,'TECNICA');
  INSERT INTO saly.nucleo_hechos (codigo, tipo_dato, unidad, descripcion) VALUES
    ('zzt_intentos','integer','veces','Intentos de prueba del núcleo (autotest)'),
    ('zzt_inactividad','integer','segundos','Inactividad de prueba del núcleo (autotest)');
  INSERT INTO saly.nucleo_familia_vocabulario (familia, hecho, origen) VALUES
    ('ZZT_FAM','zzt_intentos','CURADO'), ('ZZT_FAM_MANUAL','zzt_inactividad','CURADO');
  INSERT INTO saly.config_global (scope, config_key, config_value, value_type, value_status, description) VALUES
    ('ZZT','MAX_INTENTOS','3','INTEGER','REAL','Parámetro de prueba del núcleo (autotest)'),
    ('ZZT','INACTIVIDAD_MAX','900','INTEGER','REAL','Parámetro de prueba del núcleo (autotest)');
  INSERT INTO saly.nucleo_autoridades (codigo, tipo, descripcion) VALUES ('ZZT-Q','POLITICA','Autoridad de prueba del núcleo (autotest)');
  INSERT INTO saly.nucleo_nodos (codigo, padre, nivel) VALUES
    ('ZZT-AMB', v_raiz, 'AMBITO'), ('ZZT-BACK', v_raiz, 'AMBITO'), ('ZZT-MOD-1', 'ZZT-AMB', 'MODULO'), ('ZZT-MOD-2', 'ZZT-AMB', 'MODULO');
  UPDATE saly.config_global g SET config_value = (g.config_value::jsonb || to_jsonb(x.extra))::text
    FROM (VALUES ('AMBITOS_PANTALLA','ZZT-AMB'), ('AMBITOS_BACKEND','ZZT-BACK')) x(clave, extra)
   WHERE g.scope = 'NUCLEO' AND g.config_key = x.clave
     AND g.valid_from = (SELECT max(valid_from) FROM saly.config_global WHERE scope = 'NUCLEO' AND config_key = x.clave AND valid_from <= now());
  UPDATE saly.config_global g SET config_value = (g.config_value::jsonb || '["ZZT_FAM_MANUAL"]')::text
   WHERE g.scope = 'NUCLEO_EVAL' AND g.config_key = 'FAMILIAS_SIEMPRE_MANUAL'
     AND g.valid_from = (SELECT max(valid_from) FROM saly.config_global WHERE scope = 'NUCLEO_EVAL' AND config_key = 'FAMILIAS_SIEMPRE_MANUAL' AND valid_from <= now());
  -- Datos de prueba para operaciones de cálculo
  INSERT INTO saly.nucleo_hechos (codigo, tipo_dato, unidad, descripcion) VALUES
    ('zzt_monto','decimal','soles','Monto de prueba del núcleo (autotest de cálculo)'),
    ('zzt_items','json','ninguna','Lista de montos de prueba del núcleo (autotest de cálculo)'),
    ('zzt_activo','boolean','ninguna','Indicador de prueba del núcleo (autotest de profundidad)');
  INSERT INTO saly.nucleo_familia_vocabulario (familia, hecho, origen) VALUES
    ('ZZT_FAM','zzt_monto','CURADO'), ('ZZT_FAM','zzt_items','CURADO'), ('ZZT_FAM','zzt_activo','CURADO');
  INSERT INTO saly.config_global (scope, config_key, config_value, value_type, value_status, description) VALUES
    ('ZZT','MONTO_BASE','100.555','DECIMAL','REAL','Monto de prueba del núcleo (autotest de cálculo)'),
    ('ZZT','DECIMALES','2','INTEGER','REAL','Decimales de prueba del núcleo (autotest de cálculo)');
END $function$;

-- Motor de lf_ops.
CREATE OR REPLACE FUNCTION lf_ops.nucleo_perfil_obligatorio_v1()
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'lf_ops'
AS $function$
 SELECT coalesce(lf_ops.nucleo_param_valor_v1('NUCLEO_EVAL.PERFIL_OBLIGATORIO'),'true') <> 'false'
$function$;

-- Devuelve todos los fallos; una lista vacía acredita la aprobación.
CREATE OR REPLACE FUNCTION lf_ops.nucleo_aprobacion_perfil_fallas_v1(p_regla text, p_version integer, p_perfil text, p_ejecucion text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'lf_ops'
AS $function$
DECLARE
 f jsonb := '[]'; cfg jsonb; v_familia text; v_proponente text; v_perfiles jsonb; v_salida jsonb; v_ref text; e record;
BEGIN
 SELECT r.familia, v.origen->>'proponente' INTO v_familia, v_proponente
   FROM lf_ops.nucleo_regla_versiones v JOIN lf_ops.nucleo_reglas r ON r.codigo = v.regla
  WHERE v.regla = p_regla AND v.version = p_version;
 IF NOT FOUND THEN
  RETURN jsonb_build_array(jsonb_build_object('domain','regla','code','PERFIL_REGLA_INEXISTENTE','action','Indicar una versión existente de la regla.'));
 END IF;
 cfg := lf_ops.nucleo_param_valor_v1('NUCLEO_EVAL.PERFILES_APROBADORES')::jsonb;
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
     AND x #>> '{}' = v_ref||lf_ops.nucleo_hash_paquete_v1(p_regla,p_version)||'&dictamen=APROBAR') THEN
  f := f || jsonb_build_object('domain','dictamen','code','PERFIL_SIN_DICTAMEN','action','La salida del perfil debe aprobar esta regla, versión y huella exactas.');
 END IF;
 IF EXISTS (SELECT 1 FROM jsonb_array_elements(v_salida) x WHERE jsonb_typeof(x) = 'string'
     AND starts_with(x #>> '{}', v_ref) AND right(x #>> '{}', 18) = '&dictamen=DEVOLVER') THEN
  f := f || jsonb_build_object('domain','dictamen','code','PERFIL_DICTAMEN_DEVUELTO','action','El perfil devolvió esta regla: corregirla y pedir otro dictamen.');
 END IF;
 RETURN f;
END $function$;

CREATE OR REPLACE FUNCTION lf_ops.nucleo_aprobada_por_perfil_v1(p_regla text, p_version integer)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'lf_ops'
AS $function$
 SELECT EXISTS (SELECT 1 FROM lf_ops.nucleo_juicios j
  WHERE j.regla = p_regla AND j.version = p_version AND j.veredicto = 'PASS' AND j.perfil_aprobador IS NOT NULL
    AND j.hash_evaluado = lf_ops.nucleo_hash_paquete_v1(p_regla,p_version)
    AND lf_ops.nucleo_aprobacion_perfil_fallas_v1(p_regla,p_version,j.perfil_aprobador,j.perfil_ejecucion) = '[]'::jsonb)
$function$;

-- Control: reglas publicadas y vigentes sin aprobación acreditada.
CREATE OR REPLACE FUNCTION lf_ops.nucleo_vigentes_sin_perfil_v1()
 RETURNS TABLE(regla text, version integer, familia text, publicada_desde timestamp with time zone, exigible_desde timestamp with time zone)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'lf_ops'
AS $function$
 SELECT v.regla, v.version, r.familia, v.publicada_desde, v.exigible_desde
   FROM lf_ops.nucleo_regla_versiones v JOIN lf_ops.nucleo_reglas r ON r.codigo = v.regla
  WHERE v.estado = 'PUBLICADA' AND v.vigente_hasta IS NULL AND NOT lf_ops.nucleo_aprobada_por_perfil_v1(v.regla,v.version)
  ORDER BY v.exigible_desde, v.regla
$function$;

REVOKE ALL ON FUNCTION lf_ops.nucleo_perfil_obligatorio_v1(), lf_ops.nucleo_aprobacion_perfil_fallas_v1(text,integer,text,text), lf_ops.nucleo_aprobada_por_perfil_v1(text,integer), lf_ops.nucleo_vigentes_sin_perfil_v1() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION lf_ops.nucleo_perfil_obligatorio_v1(), lf_ops.nucleo_aprobacion_perfil_fallas_v1(text,integer,text,text), lf_ops.nucleo_aprobada_por_perfil_v1(text,integer), lf_ops.nucleo_vigentes_sin_perfil_v1() TO service_role;

CREATE OR REPLACE FUNCTION lf_ops.nucleo_juicio_registrar_v1(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'lf_ops', 'public'
AS $function$
DECLARE
  v_ver integer; v_hash text; v_falta text; v_cal numeric; v_sem numeric; v_coh numeric; v_min numeric; v_id bigint;
BEGIN
  SELECT version INTO v_ver FROM nucleo_regla_versiones WHERE regla = p->>'regla' AND estado = 'CANDIDATA';
  IF v_ver IS NULL THEN RAISE EXCEPTION 'NUCLEO_JUICIO_SIN_VERSION_CANDIDATA: %', p->>'regla'; END IF;
  v_hash := nucleo_hash_paquete_v1(p->>'regla', v_ver);
  IF p->>'hash_evaluado' IS DISTINCT FROM v_hash THEN
    RAISE EXCEPTION 'NUCLEO_JUICIO_HASH_DISTINTO: el juez evaluó % y el paquete vigente es %', p->>'hash_evaluado', v_hash;
  END IF;
  SELECT string_agg(r.codigo, ', ' ORDER BY r.codigo) INTO v_falta FROM nucleo_rubrica r
   WHERE r.estado = 'ACTIVO' AND (
     jsonb_typeof(p->'puntajes'->r.codigo->'puntaje') = 'number'
     AND (p->'puntajes'->r.codigo->>'puntaje')::numeric BETWEEN 0 AND 1
     AND ((p->'puntajes'->r.codigo->>'puntaje')::numeric = 1 OR length(btrim(COALESCE(p->'puntajes'->r.codigo->>'observacion',''))) >= 10)) IS NOT TRUE;
  IF v_falta IS NOT NULL THEN
    RAISE EXCEPTION 'NUCLEO_JUICIO_RUBRICA_INCOMPLETA: falta puntaje (0 a 1) u observación (si es menor que 1) en: %', v_falta;
  END IF;
  SELECT avg((p->'puntajes'->codigo->>'puntaje')::numeric) FILTER (WHERE dimension = 'CALIDAD'),
         avg((p->'puntajes'->codigo->>'puntaje')::numeric) FILTER (WHERE dimension = 'SEMANTICA'),
         avg((p->'puntajes'->codigo->>'puntaje')::numeric) FILTER (WHERE dimension = 'COHERENCIA')
    INTO v_cal, v_sem, v_coh FROM nucleo_rubrica WHERE estado = 'ACTIVO';
  v_min := nucleo_config_num_v1('NUCLEO_EVAL.UMBRAL_DIMENSION');
  IF p->>'veredicto' = 'PASS' AND least(v_cal, v_sem, v_coh) < v_min THEN
    RAISE EXCEPTION 'NUCLEO_JUICIO_VEREDICTO_INCOHERENTE: PASS con una dimensión bajo % (calidad %, semántica %, coherencia %)', v_min, round(v_cal,2), round(v_sem,2), round(v_coh,2);
  END IF;
  IF p ? 'aprobacion_perfil' AND (p->>'veredicto' IS DISTINCT FROM 'PASS' OR nucleo_aprobacion_perfil_fallas_v1(
       p->>'regla', v_ver, p#>>'{aprobacion_perfil,perfil}', p#>>'{aprobacion_perfil,ejecucion}') <> '[]'::jsonb) THEN
    RAISE EXCEPTION 'NUCLEO_APROBACION_PERFIL_INVALIDA: %', nucleo_aprobacion_perfil_fallas_v1(
       p->>'regla', v_ver, p#>>'{aprobacion_perfil,perfil}', p#>>'{aprobacion_perfil,ejecucion}');
  END IF;
  INSERT INTO nucleo_juicios (regla, version, hash_evaluado, veredicto, calidad, semantica, coherencia, puntajes, juez, modo,
                              revisor_es_productor, llamadas_modelo, evidencia_ref, perfil_aprobador, perfil_ejecucion)
  VALUES (p->>'regla', v_ver, v_hash, p->>'veredicto', round(v_cal,3), round(v_sem,3), round(v_coh,3), p->'puntajes', p->>'juez',
          p->>'modo', (p->>'revisor_es_productor')::boolean, (p->>'llamadas_modelo')::int, p->>'evidencia_ref', p#>>'{aprobacion_perfil,perfil}', p#>>'{aprobacion_perfil,ejecucion}')
  RETURNING id INTO v_id;
  RETURN jsonb_build_object('juicio_id', v_id, 'version', v_ver, 'calidad', round(v_cal,3), 'semantica', round(v_sem,3), 'coherencia', round(v_coh,3));
END $function$;

CREATE OR REPLACE FUNCTION lf_ops.nucleo_regla_evaluar_v1(p_regla text, p_registrar boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'lf_ops', 'public'
AS $function$
DECLARE
  r record; fam record; j record; t record;
  v_ver integer; v_hash text; v_motivos jsonb := '[]'; v_bloqueos jsonb := '[]';
  v_req integer; v_cub integer; v_faltan text; v_fallan text; v_fallan_n integer[] := '{}'; v_prof numeric; v_cal numeric := 0; v_sem numeric := 0;
  v_juicio_ok boolean := false; v_fres numeric := 0; v_nota integer; v_dec text; v_res jsonb; v_txt text; v_id bigint;
  pp numeric; pc numeric; ps numeric; pj numeric; pf numeric; u_auto numeric; u_manual numeric; u_dim numeric; v_cfg jsonb;
  v_siempre boolean;
BEGIN
  SELECT * INTO r FROM nucleo_reglas WHERE codigo = p_regla;
  IF NOT FOUND THEN RAISE EXCEPTION 'NUCLEO_REGLA_INEXISTENTE: %', p_regla; END IF;
  SELECT version INTO v_ver FROM nucleo_regla_versiones WHERE regla = p_regla AND estado = 'CANDIDATA';
  IF v_ver IS NULL THEN RETURN jsonb_build_object('regla', p_regla, 'decision', 'NO_APLICA', 'estado', r.estado); END IF;
  SELECT * INTO fam FROM nucleo_familias WHERE codigo = r.familia;

  pp := nucleo_config_num_v1('NUCLEO_EVAL.PESO_PROFUNDIDAD'); pc := nucleo_config_num_v1('NUCLEO_EVAL.PESO_CALIDAD');
  ps := nucleo_config_num_v1('NUCLEO_EVAL.PESO_SEMANTICA');  pj := nucleo_config_num_v1('NUCLEO_EVAL.PESO_JUICIO');
  pf := nucleo_config_num_v1('NUCLEO_EVAL.PESO_FRESCURA');
  IF pp + pc + ps + pj + pf <> 100 THEN RAISE EXCEPTION 'NUCLEO_EVAL_PESOS_INVALIDOS: suman %', pp + pc + ps + pj + pf; END IF;
  u_auto := nucleo_config_num_v1('NUCLEO_EVAL.UMBRAL_AUTO'); u_manual := nucleo_config_num_v1('NUCLEO_EVAL.UMBRAL_MANUAL');
  u_dim := nucleo_config_num_v1('NUCLEO_EVAL.UMBRAL_DIMENSION');
  IF u_manual > u_auto THEN RAISE EXCEPTION 'NUCLEO_EVAL_UMBRALES_INVALIDOS: manual % > auto %', u_manual, u_auto; END IF;
  v_cfg := jsonb_build_object('pesos', jsonb_build_array(pp, pc, ps, pj, pf), 'umbral_auto', u_auto, 'umbral_manual', u_manual,
           'umbral_dimension', u_dim, 'dias_frescura', nucleo_config_num_v1('NUCLEO_EVAL.DIAS_FRESCURA'));

  v_hash := nucleo_hash_paquete_v1(p_regla, v_ver);

  -- Pruebas guardadas: se vuelven a ejecutar ahora (con los parámetros vigentes)
  FOR t IN SELECT * FROM nucleo_regla_pruebas WHERE regla = p_regla AND version = v_ver ORDER BY n LOOP
    BEGIN
      v_res := nucleo_eval_v1((SELECT condicion FROM nucleo_regla_versiones WHERE regla = p_regla AND version = v_ver), t.entrada);
      IF v_res IS DISTINCT FROM t.esperado THEN v_fallan := concat_ws(', ', v_fallan, 'prueba ' || t.n); v_fallan_n := v_fallan_n || t.n; END IF;
    EXCEPTION WHEN others THEN v_fallan := concat_ws(', ', v_fallan, 'prueba ' || t.n || ' (' || SQLERRM || ')'); v_fallan_n := v_fallan_n || t.n;
    END;
  END LOOP;
  IF v_fallan IS NOT NULL THEN
    v_motivos := v_motivos || jsonb_build_object('dimension','PRUEBAS','detalle','Fallan con los parámetros vigentes: ' || v_fallan);
  END IF;

  -- Profundidad: casuísticas requeridas cubiertas por una prueba que pasa
  SELECT count(*), count(*) FILTER (WHERE cubierta), string_agg(codigo, ', ' ORDER BY codigo) FILTER (WHERE NOT cubierta)
    INTO v_req, v_cub, v_faltan
    FROM (SELECT k.codigo, EXISTS (
            SELECT 1 FROM nucleo_regla_pruebas t2 WHERE t2.regla = p_regla AND t2.version = v_ver AND t2.casuistica = k.codigo
               AND t2.n <> ALL (v_fallan_n)) AS cubierta
            FROM nucleo_casuisticas k
           WHERE k.estado = 'ACTIVA' AND k.naturaleza = r.naturaleza AND (k.familia IS NULL OR k.familia = r.familia)
             AND k.forma IN ('TODAS', nucleo_forma_condicion_v1((SELECT condicion FROM nucleo_regla_versiones WHERE regla = p_regla AND version = v_ver)))) x;
  v_prof := CASE WHEN v_req = 0 THEN 0 ELSE v_cub::numeric / v_req END;
  IF v_req = 0 THEN v_motivos := v_motivos || jsonb_build_object('dimension','PROFUNDIDAD','detalle','No hay casuísticas definidas para esta familia, naturaleza y forma de condición');
  ELSIF v_faltan IS NOT NULL THEN v_motivos := v_motivos || jsonb_build_object('dimension','PROFUNDIDAD','detalle','Faltan pruebas para las casuísticas: ' || v_faltan);
  END IF;

  -- Juicio vigente: el último de esta versión, atado al hash actual
  SELECT * INTO j FROM nucleo_juicios WHERE regla = p_regla AND version = v_ver ORDER BY id DESC LIMIT 1;
  IF j.id IS NULL THEN
    v_bloqueos := v_bloqueos || jsonb_build_object('dimension','JUICIO','detalle','No tiene juicio: debe juzgarse contra la rúbrica');
  ELSIF j.hash_evaluado <> v_hash THEN
    v_bloqueos := v_bloqueos || jsonb_build_object('dimension','JUICIO','detalle','El juicio corresponde a otro contenido: debe rejuzgarse');
  ELSE
    v_cal := j.calidad; v_sem := least(j.semantica, j.coherencia);
    v_juicio_ok := j.veredicto = 'PASS';
    v_fres := CASE WHEN j.created_at >= now() - make_interval(days => nucleo_config_num_v1('NUCLEO_EVAL.DIAS_FRESCURA')::int) THEN 1
                   ELSE nucleo_config_num_v1('NUCLEO_EVAL.FRESCURA_VENCIDA') END;
    IF v_fres < 1 THEN v_motivos := v_motivos || jsonb_build_object('dimension','FRESCURA','detalle','El juicio superó los días de frescura'); END IF;
    SELECT string_agg(format('%s (%s): %s', k.key, k.value->>'puntaje', k.value->>'observacion'), '; ' ORDER BY k.key) INTO v_txt
      FROM jsonb_each(j.puntajes) k WHERE (k.value->>'puntaje')::numeric < 1;
    IF j.calidad < u_dim OR j.semantica < u_dim OR j.coherencia < u_dim OR j.veredicto = 'DEVOLVER' OR v_txt IS NOT NULL THEN
      v_motivos := v_motivos || jsonb_build_object('dimension','JUEZ','detalle', CASE WHEN j.veredicto = 'DEVOLVER' THEN 'El juez devolvió la regla. ' ELSE '' END || COALESCE(v_txt,''));
    END IF;
  END IF;

  -- Requisitos para poder promover
  IF nucleo_perfil_obligatorio_v1() AND NOT nucleo_aprobada_por_perfil_v1(p_regla, v_ver) THEN
    v_bloqueos := v_bloqueos || jsonb_build_object('dimension','PERFIL','detalle','Falta la aprobación de un perfil autorizado para la familia ' || r.familia || ' sobre el contenido actual');
  END IF;
  SELECT string_agg(d.destino, ', ') INTO v_txt FROM nucleo_relaciones d JOIN nucleo_reglas x ON x.codigo = d.destino
   WHERE d.origen = p_regla AND d.tipo = 'DEPENDE' AND x.estado <> 'VIGENTE';
  IF v_txt IS NOT NULL THEN v_bloqueos := v_bloqueos || jsonb_build_object('dimension','DEPENDENCIAS','detalle','Depende de reglas no vigentes: ' || v_txt); END IF;
  SELECT string_agg(DISTINCT x->>'param', ', ') INTO v_txt
    FROM nucleo_nodos_condicion_v1((SELECT condicion FROM nucleo_regla_versiones WHERE regla = p_regla AND version = v_ver)) x
   WHERE x ? 'param' AND EXISTS (SELECT 1 FROM public.lf_global_config g WHERE g.scope || '.' || g.config_key = x->>'param'
         AND g.valid_from <= now() AND g.value_status <> 'REAL'
         AND g.valid_from = (SELECT max(g2.valid_from) FROM public.lf_global_config g2 WHERE g2.scope = g.scope AND g2.config_key = g.config_key AND g2.valid_from <= now()));
  IF v_txt IS NOT NULL THEN v_bloqueos := v_bloqueos || jsonb_build_object('dimension','VALOR_REAL','detalle','Usa parámetros con valor de muestra: ' || v_txt); END IF;
  WITH RECURSIVE dn(c) AS (
      SELECT a.nodo FROM nucleo_aplicaciones a WHERE a.regla = p_regla AND a.modo = 'FIJA'
      UNION ALL SELECT n.codigo FROM nucleo_nodos n JOIN dn ON n.padre = dn.c)
  SELECT string_agg(DISTINCT x.codigo || ' en ' || a.nodo, ', ') INTO v_txt
    FROM nucleo_reglas x JOIN nucleo_aplicaciones a ON a.regla = x.codigo
   WHERE x.clave = r.clave AND x.codigo <> p_regla AND x.estado IN ('CANDIDATA','VIGENTE') AND a.nodo IN (SELECT c FROM dn);
  IF v_txt IS NOT NULL THEN v_bloqueos := v_bloqueos || jsonb_build_object('dimension','FIJA','detalle','Es FIJA y hay reglas de la misma clave debajo que deben resolverse: ' || v_txt); END IF;

  v_nota := round(pp * v_prof + pc * v_cal + ps * v_sem + pj * (CASE WHEN v_juicio_ok THEN 1 ELSE 0 END) + pf * v_fres);
  v_siempre := COALESCE(nucleo_param_valor_v1('NUCLEO_EVAL.TIPOS_SIEMPRE_MANUAL')::jsonb, '[]') @> jsonb_build_array(fam.tipo)
            OR COALESCE(nucleo_param_valor_v1('NUCLEO_EVAL.FAMILIAS_SIEMPRE_MANUAL')::jsonb, '[]') @> jsonb_build_array(r.familia);
  v_dec := CASE
    WHEN jsonb_array_length(v_bloqueos) > 0 THEN 'BLOQUEADA'
    WHEN v_fallan IS NOT NULL OR j.veredicto = 'DEVOLVER' OR v_nota < u_manual THEN 'DEVUELTA'
    WHEN v_nota < u_auto OR v_siempre THEN 'MANUAL'
    ELSE 'AUTO' END;
  IF v_dec = 'MANUAL' AND v_siempre THEN
    v_motivos := v_motivos || jsonb_build_object('dimension','POLITICA','detalle','La familia ' || r.familia || ' siempre requiere decisión humana');
  END IF;
  IF v_dec = 'MANUAL' AND v_nota < u_auto THEN
    v_motivos := v_motivos || jsonb_build_object('dimension','NOTA','detalle', format('Nota %s bajo el umbral automático %s', v_nota, u_auto));
  END IF;
  IF v_dec = 'DEVUELTA' AND v_nota < u_manual THEN
    v_motivos := v_motivos || jsonb_build_object('dimension','NOTA','detalle', format('Nota %s bajo el umbral de revisión %s', v_nota, u_manual));
  END IF;

  IF p_registrar THEN
    INSERT INTO nucleo_evaluaciones (regla, version, hash_paquete, nota, decision, componentes, motivos, config_usada, juicio_id)
    VALUES (p_regla, v_ver, v_hash, v_nota, v_dec,
            jsonb_build_object('profundidad', round(v_prof,3), 'calidad', v_cal, 'semantica', v_sem, 'juicio', v_juicio_ok, 'frescura', v_fres),
            v_bloqueos || v_motivos, v_cfg, j.id)
    RETURNING id INTO v_id;
  END IF;
  RETURN jsonb_build_object('regla', p_regla, 'version', v_ver, 'hash_paquete', v_hash, 'nota', v_nota, 'decision', v_dec,
    'componentes', jsonb_build_object('profundidad', round(v_prof,3), 'calidad', v_cal, 'semantica', v_sem, 'juicio', v_juicio_ok, 'frescura', v_fres),
    'motivos', v_bloqueos || v_motivos, 'evaluacion_id', v_id);
END $function$;

CREATE OR REPLACE FUNCTION lf_ops.nucleo_version_publicar_v1(p_regla text, p_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'lf_ops', 'public'
AS $function$
DECLARE v record; ev record; v_hash text; v_plazo integer;
BEGIN
  SELECT * INTO v FROM nucleo_regla_versiones WHERE regla = p_regla AND version = p_version FOR UPDATE;
  IF NOT FOUND OR v.estado <> 'CANDIDATA' THEN RAISE EXCEPTION 'NUCLEO_PUBLICAR_NO_CANDIDATA: % v%', p_regla, p_version; END IF;
  v_hash := nucleo_hash_paquete_v1(p_regla, p_version);
  SELECT * INTO ev FROM nucleo_evaluaciones WHERE regla = p_regla ORDER BY id DESC LIMIT 1;
  IF ev.id IS NULL OR ev.version <> p_version OR ev.hash_paquete <> v_hash OR NOT (
       ev.decision = 'AUTO' OR (ev.decision = 'MANUAL' AND EXISTS (
         SELECT 1 FROM nucleo_decisiones d WHERE d.evaluacion_id = ev.id AND d.decision = 'APROBAR'))) THEN
    RAISE EXCEPTION 'NUCLEO_PUBLICAR_SIN_PROMOCION: % v% no tiene evaluación AUTO ni aprobación sobre su contenido actual', p_regla, p_version;
  END IF;
  IF nucleo_perfil_obligatorio_v1() AND NOT nucleo_aprobada_por_perfil_v1(p_regla, p_version) THEN
    RAISE EXCEPTION 'NUCLEO_PUBLICAR_SIN_PERFIL: % v% no tiene la aprobación de un perfil sobre su contenido actual', p_regla, p_version;
  END IF;
  v_plazo := CASE WHEN v.impacto = 'NINGUNO' THEN 0
                  ELSE COALESCE(v.plazo_dias, nucleo_config_num_v1('NUCLEO.PLAZO_IMPLEMENTACION_DIAS')::int) END;
  PERFORM set_config('lf.nucleo_publicando', p_regla || ':' || p_version, true);
  UPDATE nucleo_regla_versiones SET vigente_hasta = now()
   WHERE regla = p_regla AND estado = 'PUBLICADA' AND vigente_hasta IS NULL;
  UPDATE nucleo_regla_versiones SET estado = 'PUBLICADA', publicada_desde = now(), exigible_desde = now() + make_interval(days => v_plazo)
   WHERE regla = p_regla AND version = p_version;
  PERFORM set_config('lf.nucleo_publicando', '', true);
  UPDATE nucleo_reglas SET estado = 'VIGENTE' WHERE codigo = p_regla AND estado <> 'VIGENTE';
  RETURN jsonb_build_object('regla', p_regla, 'version', p_version, 'exigible_en_dias', v_plazo);
END $function$;

-- Los autotests heredados prueban el cálculo de la nota; el control tiene su propia prueba PG17.
CREATE OR REPLACE FUNCTION lf_ops.nucleo_autotest_datos_v1()
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'lf_ops', 'public'
AS $function$
DECLARE v_raiz text := (SELECT codigo FROM lf_ops.nucleo_nodos WHERE nivel = 'GLOBAL');
BEGIN
  UPDATE public.lf_global_config SET config_value = 'false' WHERE scope = 'NUCLEO_EVAL' AND config_key = 'PERFIL_OBLIGATORIO';
  IF v_raiz IS NULL THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_SIN_RAIZ'; END IF;
  INSERT INTO lf_ops.nucleo_familias (codigo, dominio, origen, descripcion, estado, min_pruebas, tipo) VALUES
    ('ZZT_FAM','BACKEND','NUEVA','Familia de prueba del núcleo (autotest)','ACTIVA',2,'TECNICA'),
    ('ZZT_FAM_MANUAL','BACKEND','NUEVA','Familia de prueba que siempre pide decisión humana (autotest)','ACTIVA',2,'TECNICA');
  INSERT INTO lf_ops.nucleo_hechos (codigo, tipo_dato, unidad, descripcion) VALUES
    ('zzt_intentos','integer','veces','Intentos de prueba del núcleo (autotest)'),
    ('zzt_inactividad','integer','segundos','Inactividad de prueba del núcleo (autotest)');
  INSERT INTO lf_ops.nucleo_familia_vocabulario (familia, hecho, origen) VALUES
    ('ZZT_FAM','zzt_intentos','CURADO'), ('ZZT_FAM_MANUAL','zzt_inactividad','CURADO');
  INSERT INTO public.lf_global_config (scope, config_key, config_value, value_type, value_status, description) VALUES
    ('ZZT','MAX_INTENTOS','3','INTEGER','REAL','Parámetro de prueba del núcleo (autotest)'),
    ('ZZT','INACTIVIDAD_MAX','900','INTEGER','REAL','Parámetro de prueba del núcleo (autotest)');
  INSERT INTO lf_ops.nucleo_autoridades (codigo, tipo, descripcion) VALUES ('ZZT-Q','POLITICA','Autoridad de prueba del núcleo (autotest)');
  INSERT INTO lf_ops.nucleo_nodos (codigo, padre, nivel) VALUES
    ('ZZT-AMB', v_raiz, 'AMBITO'), ('ZZT-BACK', v_raiz, 'AMBITO'), ('ZZT-MOD-1', 'ZZT-AMB', 'MODULO'), ('ZZT-MOD-2', 'ZZT-AMB', 'MODULO');
  UPDATE public.lf_global_config g SET config_value = (g.config_value::jsonb || to_jsonb(x.extra))::text
    FROM (VALUES ('AMBITOS_PANTALLA','ZZT-AMB'), ('AMBITOS_BACKEND','ZZT-BACK')) x(clave, extra)
   WHERE g.scope = 'NUCLEO' AND g.config_key = x.clave
     AND g.valid_from = (SELECT max(valid_from) FROM public.lf_global_config WHERE scope = 'NUCLEO' AND config_key = x.clave AND valid_from <= now());
  UPDATE public.lf_global_config g SET config_value = (g.config_value::jsonb || '["ZZT_FAM_MANUAL"]')::text
   WHERE g.scope = 'NUCLEO_EVAL' AND g.config_key = 'FAMILIAS_SIEMPRE_MANUAL'
     AND g.valid_from = (SELECT max(valid_from) FROM public.lf_global_config WHERE scope = 'NUCLEO_EVAL' AND config_key = 'FAMILIAS_SIEMPRE_MANUAL' AND valid_from <= now());
  -- Datos de prueba para operaciones de cálculo
  INSERT INTO lf_ops.nucleo_hechos (codigo, tipo_dato, unidad, descripcion) VALUES
    ('zzt_monto','decimal','soles','Monto de prueba del núcleo (autotest de cálculo)'),
    ('zzt_items','json','ninguna','Lista de montos de prueba del núcleo (autotest de cálculo)'),
    ('zzt_activo','boolean','ninguna','Indicador de prueba del núcleo (autotest de profundidad)');
  INSERT INTO lf_ops.nucleo_familia_vocabulario (familia, hecho, origen) VALUES
    ('ZZT_FAM','zzt_monto','CURADO'), ('ZZT_FAM','zzt_items','CURADO'), ('ZZT_FAM','zzt_activo','CURADO');
  INSERT INTO public.lf_global_config (scope, config_key, config_value, value_type, value_status, description) VALUES
    ('ZZT','MONTO_BASE','100.555','DECIMAL','REAL','Monto de prueba del núcleo (autotest de cálculo)'),
    ('ZZT','DECIMALES','2','INTEGER','REAL','Decimales de prueba del núcleo (autotest de cálculo)');
END $function$;

-- Harness: el juicio puede traer la aprobación de un perfil. El formulario anterior sigue siendo válido.
CREATE OR REPLACE FUNCTION public.lf_nucleo_rule_governed_v1(p_request jsonb, p_request_preimage text, p_request_sha256 text, p_oidc_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 f jsonb:='[]'; envelope_failures jsonb; failures jsonb[]; normalized jsonb[]; claims jsonb; caller0 jsonb; receipt jsonb; prior jsonb;
 op0 text:=p_request->>'op'; code0 text:=p_request->>'regla'; data0 jsonb:=p_request->'payload';
 v integer; expected0 integer; package0 text; hash0 text; result0 jsonb;
 execution0 text; now0 bigint:=extract(epoch FROM clock_timestamp())::bigint;
 disposition0 text; error0 text; action0 text; signature0 text; proposer0 text;
 negocio0 text:=CASE WHEN p_request ? 'negocio' THEN p_request->>'negocio' ELSE 'plataforma' END;
 batch0 boolean:=p_request ? 'reglas';
 items jsonb; item jsonb; pos int:=0; cat jsonb; outputs jsonb:='[]';
 base_identity jsonb; original jsonb;
BEGIN
 IF negocio0 IS NULL OR negocio0 NOT IN ('plataforma','lf_ops','saly') THEN
  f:=f||jsonb_build_object('domain','negocio','code','NUCLEO_BUSINESS_INVALID','action','Indicar plataforma, lf_ops o saly.');
 END IF;
 IF batch0 THEN
  items:=p_request->'reglas';
  IF p_request->>'schema_version' IS DISTINCT FROM 'LF_NUCLEO_RULE_REQUEST_V1'
     OR (p_request-array['schema_version','negocio','reglas'])<>'{}'::jsonb
     OR jsonb_typeof(items) IS DISTINCT FROM 'array' OR items='[]'::jsonb THEN
   f:=f||jsonb_build_object('domain','envelope','code','NUCLEO_REQUEST_SCHEMA_INVALID','action','Enviar reglas como lista no vacía con negocio único.');
  END IF;
 ELSE
  items:=jsonb_build_array(CASE WHEN jsonb_typeof(p_request)='object' THEN p_request-'negocio' ELSE p_request END);
 END IF;
 BEGIN
  IF p_request_sha256 IS NULL OR p_request_sha256 !~ '^[0-9a-f]{64}$'
    OR octet_length(p_request_preimage)>65536 OR p_request_preimage::jsonb IS DISTINCT FROM p_request
    OR encode(sha256(convert_to(p_request_preimage,'UTF8')),'hex') IS DISTINCT FROM p_request_sha256 THEN
   RAISE EXCEPTION 'request hash invalid';
  END IF;
 EXCEPTION WHEN others THEN
  f:=f||jsonb_build_object('domain','request_hash','code','NUCLEO_REQUEST_HASH_INVALID','action','Reenviar el Issue exacto por el Edge gobernado para recalcular la huella.');
 END;
 BEGIN
  signature0:=private.fn_lf_pg01_rs256_verify_v1(p_oidc_token);
  claims:=private.fn_lf_pg01_jwt_part_v1(p_oidc_token,2);
 EXCEPTION WHEN others THEN
  f:=f||jsonb_build_object('domain','oidc_signature','code','NUCLEO_OIDC_SIGNATURE_INVALID','action','Obtener un token OIDC vigente del workflow autorizado y reconciliar su clave pública.');
 END;
 IF claims IS NOT NULL THEN
  IF claims->>'iss' IS DISTINCT FROM 'https://token.actions.githubusercontent.com'
   OR claims->>'aud' IS DISTINCT FROM 'lf-profiles-governance-caller-v1'
   OR claims->>'repository' IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch'
   OR claims->>'repository_id' IS DISTINCT FROM '1244397752'
   OR claims->>'ref' IS DISTINCT FROM 'refs/heads/main'
   OR claims->>'workflow_ref' IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main'
   OR claims->>'event_name' IS DISTINCT FROM 'issues'
   OR claims->>'environment' IS DISTINCT FROM 'lf-edge-deploy'
   OR (claims ? 'job_workflow_ref' AND claims->>'job_workflow_ref' IS DISTINCT FROM claims->>'workflow_ref') THEN
   f:=f||jsonb_build_object('domain','oidc_scope','code','NUCLEO_OIDC_SCOPE_INVALID','action','Usar el workflow main, evento Issue y entorno autorizados.');
  END IF;
  IF coalesce(claims->>'run_id','') !~ '^[1-9][0-9]{0,29}$'
   OR coalesce(claims->>'run_attempt','') !~ '^[1-9][0-9]{0,9}$'
   OR coalesce(claims->>'workflow_sha','') !~ '^[0-9a-f]{40}$' THEN
   f:=f||jsonb_build_object('domain','oidc_identity','code','NUCLEO_OIDC_IDENTITY_INVALID','action','Recuperar identidad firmada del run y revisión del workflow.');
  END IF;
  -- The technical lane alone is not human approval; only the repository owner
  -- may authorize a mutation by labeling the exact Issue event.
  IF claims->>'repository_owner_id' IS DISTINCT FROM '259964988'
    OR claims->>'actor_id' IS DISTINCT FROM claims->>'repository_owner_id' THEN
   f:=f||jsonb_build_object('domain','owner_authority','code','NUCLEO_OIDC_OWNER_REQUIRED','action','El dueño debe autorizar el Issue exacto mediante el workflow gobernado.');
  END IF;
  IF coalesce(claims->>'exp','') !~ '^[0-9]{1,12}$'
    OR coalesce(claims->>'iat','') !~ '^[0-9]{1,12}$'
    OR coalesce(claims->>'nbf','') !~ '^[0-9]{1,12}$' THEN
   f:=f||jsonb_build_object('domain','oidc_clock','code','NUCLEO_OIDC_CLOCK_INVALID','action','Solicitar un token OIDC nuevo.');
  ELSIF (claims->>'exp')::bigint<=now0 OR (claims->>'iat')::bigint>now0+60
    OR (claims->>'nbf')::bigint>now0+60 THEN
   f:=f||jsonb_build_object('domain','oidc_clock','code','NUCLEO_OIDC_CLOCK_INVALID','action','Solicitar un token OIDC nuevo.');
  END IF;
 END IF;
 -- Collect every row's deterministic failures before any door. Preserve
 -- the original single-request admission report even for invalid OIDC.
 envelope_failures:=f;
 IF jsonb_typeof(items)='array' THEN
  FOR original IN SELECT value FROM jsonb_array_elements(items) LOOP
   f:='[]';
   item:=CASE WHEN batch0 AND jsonb_typeof(original)='object' THEN
     jsonb_build_object('schema_version',p_request->'schema_version')||original ELSE original END;
   cat:=item->'catalogo';
   IF jsonb_typeof(item)='object' THEN item:=item-'catalogo'; END IF;
   normalized:=array_append(normalized,item);
   op0:=item->>'op'; code0:=item->>'regla'; data0:=item->'payload';
   IF private.fn_lf_typed_evidence_payload_valid_v3('LF_NUCLEO_RULE_REQUEST_V1',item) IS NOT TRUE THEN
    f:=f||jsonb_build_object('domain','G05','code','NUCLEO_REQUEST_SCHEMA_INVALID','action','Corregir los campos y tipos del esquema LF_NUCLEO_RULE_REQUEST_V1.');
   END IF;
   IF op0 IS NULL OR op0 NOT IN ('proponer','promover','deprecar','juzgar') THEN
    f:=f||jsonb_build_object('domain','operation','code','NUCLEO_REQUEST_OP_INVALID','action','Usar proponer, juzgar, promover o deprecar.');
   END IF;
   IF code0 IS NULL OR code0 !~ '^[A-Z][A-Z0-9_-]{1,159}$' THEN
    f:=f||jsonb_build_object('domain','rule','code','NUCLEO_REQUEST_RULE_INVALID','action','Indicar el código exacto de la regla.');
   END IF;
   IF coalesce(item->>'expected_version','') !~ '^(0|[1-9][0-9]{0,8})$' THEN
    f:=f||jsonb_build_object('domain','version','code','NUCLEO_REQUEST_VERSION_INVALID','action','Indicar versión actual o 0 para NUEVA.');
   END IF;
   IF jsonb_typeof(data0) IS DISTINCT FROM 'object' THEN
    f:=f||jsonb_build_object('domain','payload','code','NUCLEO_REQUEST_PAYLOAD_INVALID','action','Enviar el payload de la puerta como objeto.');
   END IF;

   IF cat IS NOT NULL AND (op0 IS DISTINCT FROM 'proponer' OR CASE WHEN jsonb_typeof(cat)='object' THEN (cat-array['nodos','familias','autoridades','hechos','vocabulario','casuisticas'])<>'{}'::jsonb ELSE true END) THEN
    f:=f||jsonb_build_object('domain','catalogo','code','NUCLEO_REQUEST_SCHEMA_INVALID','action','Adjuntar altas de catálogo solo a proponer.');
   END IF;
   failures:=array_append(failures,f);
   IF NOT batch0 THEN envelope_failures:=envelope_failures||f; END IF;
  END LOOP;
 END IF;
 f:=envelope_failures;
 IF jsonb_array_length(f)>0 THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','NUCLEO_GOVERNED_ADMISSION_FAILED','action','Corregir todos los fallos y reemitir por el Issue gobernado.',
    'validation_report',jsonb_build_object('schema_version','lf-validation-report/v1','verdict','FAIL','failures',f,'failure_count',jsonb_array_length(f)));
 END IF;
 caller0:=jsonb_build_object('repository',claims->>'repository','workflow_ref',claims->>'workflow_ref','workflow_sha',claims->>'workflow_sha',
   'run_id',claims->>'run_id','run_attempt',claims->>'run_attempt','actor_id',claims->>'actor_id');
 execution0:='GITHUB-OIDC-NUCLEO-'||(claims->>'run_id')||'-R'||(claims->>'run_attempt');
 PERFORM pg_advisory_xact_lock(hashtextextended(execution0,0));

 base_identity:=caller0;
 SELECT jsonb_agg(e.payload ORDER BY e.id) INTO prior FROM public.lf_eventos e
 WHERE e.evento_tipo='GOVERNANCE_AUDIT' AND e.created_by_execution_id=execution0
   AND e.payload->>'producer'='NUCLEO_RULE_GOVERNED_OIDC_V1';
 IF prior IS NOT NULL THEN
  IF jsonb_array_length(prior)<>jsonb_array_length(items) OR EXISTS(
   SELECT FROM jsonb_array_elements(prior) WITH ORDINALITY a(e,i)
   CROSS JOIN LATERAL (SELECT e->'nucleo_receipt' AS r) t
   WHERE r->>'request_sha256' IS DISTINCT FROM p_request_sha256
     OR ((r->'identity')-array['negocio','indice']) IS DISTINCT FROM base_identity
     OR coalesce(r#>>'{identity,negocio}','plataforma')<>negocio0
     OR coalesce(r#>>'{identity,indice}','1')<>i::text
     OR private.fn_lf_typed_evidence_payload_valid_v3('nucleo-rule-governed-receipt/v1',r) IS NOT TRUE
  ) THEN
   RETURN jsonb_build_object('outcome','BLOCKED','code','NUCLEO_OIDC_RUN_REPLAY_MISMATCH','action','Usar un Issue y run nuevos para otra solicitud.');
  END IF;
  SELECT jsonb_agg(jsonb_build_object('outcome','OK','receipt',e->'nucleo_receipt','result',e->'result','replayed',true) ORDER BY i)
    INTO outputs FROM jsonb_array_elements(prior) WITH ORDINALITY a(e,i);
  RETURN CASE WHEN batch0 THEN jsonb_build_object('outcome','OK','results',outputs,'replayed',true) ELSE outputs->0 END;
 END IF;
 -- Lock in stable order, sharing the exact promotion key used by each existing door.
 PERFORM pg_advisory_xact_lock(k) FROM (
   SELECT DISTINCT hashtextextended('nucleo_promover:'||(x->>'regla'),0) k FROM jsonb_array_elements(items) x
   ORDER BY 1) locks;
 FOR original IN SELECT value FROM jsonb_array_elements(items) LOOP
  pos:=pos+1;
  caller0:=base_identity||jsonb_build_object('negocio',negocio0,'indice',pos);
  item:=normalized[pos];
  cat:=original->'catalogo';
  op0:=item->>'op'; code0:=item->>'regla'; data0:=item->'payload';
  v:=0; hash0:=NULL; package0:=NULL; result0:=NULL; f:='[]'; action0:=NULL;
  BEGIN
   f:=failures[pos];
   IF jsonb_array_length(f)>0 THEN
    result0:=jsonb_build_object('validation_report',jsonb_build_object('schema_version','lf-validation-report/v1',
      'verdict','FAIL','failures',f,'failure_count',jsonb_array_length(f)));
    RAISE EXCEPTION 'NUCLEO_REQUEST_SCHEMA_INVALID';
   END IF;
   expected0:=(item->>'expected_version')::integer;
   CASE negocio0
   WHEN 'plataforma' THEN
   SELECT x.version,x.hash,x.origen->>'proponente' INTO v,hash0,proposer0 FROM plataforma.nucleo_regla_versiones x
    WHERE x.regla=code0 AND (op0 NOT IN ('promover','juzgar') OR x.estado='CANDIDATA')
    AND (op0<>'deprecar' OR (x.estado='PUBLICADA' AND x.vigente_hasta IS NULL))
    ORDER BY x.version DESC LIMIT 1;
   v:=coalesce(v,0);
   IF v>0 THEN package0:=plataforma.nucleo_hash_paquete_v1(code0,v); END IF;
   WHEN 'lf_ops' THEN
   SELECT x.version,x.hash,x.origen->>'proponente' INTO v,hash0,proposer0 FROM lf_ops.nucleo_regla_versiones x
    WHERE x.regla=code0 AND (op0 NOT IN ('promover','juzgar') OR x.estado='CANDIDATA')
    AND (op0<>'deprecar' OR (x.estado='PUBLICADA' AND x.vigente_hasta IS NULL))
    ORDER BY x.version DESC LIMIT 1;
   v:=coalesce(v,0);
   IF v>0 THEN package0:=lf_ops.nucleo_hash_paquete_v1(code0,v); END IF;
   WHEN 'saly' THEN
   SELECT x.version,x.hash,x.origen->>'proponente' INTO v,hash0,proposer0 FROM saly.nucleo_regla_versiones x
    WHERE x.regla=code0 AND (op0 NOT IN ('promover','juzgar') OR x.estado='CANDIDATA')
    AND (op0<>'deprecar' OR (x.estado='PUBLICADA' AND x.vigente_hasta IS NULL))
    ORDER BY x.version DESC LIMIT 1;
   v:=coalesce(v,0);
   IF v>0 THEN package0:=saly.nucleo_hash_paquete_v1(code0,v); END IF;
   END CASE;

   IF v IS DISTINCT FROM expected0 OR package0 IS DISTINCT FROM item->>'expected_hash' THEN
    RAISE EXCEPTION 'NUCLEO_REQUEST_PIN_STALE';
   END IF;
   IF op0='proponer' THEN
    IF upper(data0->>'tipo')='REVISION' AND coalesce(data0#>>'{origen,proponente}','') !~ '^[A-Z][A-Z0-9_-]{1,79}$' THEN
     RAISE EXCEPTION 'NUCLEO_JUICIO_PROPONENTE_NO_ACREDITADO';
    END IF;
    -- Static SQL. Insert-only, never change a pre-existing catalog row.
   CASE negocio0
   WHEN 'plataforma' THEN
    IF cat IS NOT NULL THEN
     INSERT INTO plataforma.nucleo_nodos(codigo,padre,nivel,nota)
      SELECT codigo,padre,'MODULO',nota FROM jsonb_to_recordset(cat->'nodos') x(codigo text,padre text,nota text);
     INSERT INTO plataforma.nucleo_familias(codigo,dominio,origen,descripcion,tipo,estado,min_pruebas)
      SELECT codigo,dominio,origen,descripcion,tipo,coalesce(estado,'EN_FORMACION'),coalesce(min_pruebas,2)
      FROM jsonb_to_recordset(cat->'familias') x(codigo text,dominio text,origen text,descripcion text,tipo text,estado text,min_pruebas int);
     INSERT INTO plataforma.nucleo_autoridades(codigo,tipo,descripcion)
      SELECT codigo,tipo,descripcion FROM jsonb_to_recordset(cat->'autoridades') x(codigo text,tipo text,descripcion text);
     INSERT INTO plataforma.nucleo_hechos(codigo,campo_id,tipo_dato,unidad,descripcion,tabla_ref,columna_ref)
      SELECT * FROM jsonb_to_recordset(cat->'hechos') x(codigo text,campo_id int,tipo_dato text,unidad text,descripcion text,tabla_ref text,columna_ref text);
     INSERT INTO plataforma.nucleo_familia_vocabulario(familia,hecho,origen)
      SELECT * FROM jsonb_to_recordset(cat->'vocabulario') x(familia text,hecho text,origen text);
     INSERT INTO plataforma.nucleo_casuisticas(familia,naturaleza,codigo,descripcion,forma)
      SELECT familia,naturaleza,codigo,descripcion,coalesce(forma,'TODAS')
      FROM jsonb_to_recordset(cat->'casuisticas') x(familia text,naturaleza text,codigo text,descripcion text,forma text);
    END IF;
    result0:=plataforma.nucleo_regla_proponer_v1(data0,true);
   WHEN 'lf_ops' THEN
    IF cat IS NOT NULL THEN
     INSERT INTO lf_ops.nucleo_nodos(codigo,padre,nivel,nota)
      SELECT codigo,padre,'MODULO',nota FROM jsonb_to_recordset(cat->'nodos') x(codigo text,padre text,nota text);
     INSERT INTO lf_ops.nucleo_familias(codigo,dominio,origen,descripcion,tipo,estado,min_pruebas)
      SELECT codigo,dominio,origen,descripcion,tipo,coalesce(estado,'EN_FORMACION'),coalesce(min_pruebas,2)
      FROM jsonb_to_recordset(cat->'familias') x(codigo text,dominio text,origen text,descripcion text,tipo text,estado text,min_pruebas int);
     INSERT INTO lf_ops.nucleo_autoridades(codigo,tipo,descripcion)
      SELECT codigo,tipo,descripcion FROM jsonb_to_recordset(cat->'autoridades') x(codigo text,tipo text,descripcion text);
     INSERT INTO lf_ops.nucleo_hechos(codigo,campo_id,tipo_dato,unidad,descripcion,tabla_ref,columna_ref)
      SELECT * FROM jsonb_to_recordset(cat->'hechos') x(codigo text,campo_id int,tipo_dato text,unidad text,descripcion text,tabla_ref text,columna_ref text);
     INSERT INTO lf_ops.nucleo_familia_vocabulario(familia,hecho,origen)
      SELECT * FROM jsonb_to_recordset(cat->'vocabulario') x(familia text,hecho text,origen text);
     INSERT INTO lf_ops.nucleo_casuisticas(familia,naturaleza,codigo,descripcion,forma)
      SELECT familia,naturaleza,codigo,descripcion,coalesce(forma,'TODAS')
      FROM jsonb_to_recordset(cat->'casuisticas') x(familia text,naturaleza text,codigo text,descripcion text,forma text);
    END IF;
    result0:=lf_ops.nucleo_regla_proponer_v1(data0,true);
   WHEN 'saly' THEN
    IF cat IS NOT NULL THEN
     INSERT INTO saly.nucleo_nodos(codigo,padre,nivel,nota)
      SELECT codigo,padre,'MODULO',nota FROM jsonb_to_recordset(cat->'nodos') x(codigo text,padre text,nota text);
     INSERT INTO saly.nucleo_familias(codigo,dominio,origen,descripcion,tipo,estado,min_pruebas)
      SELECT codigo,dominio,origen,descripcion,tipo,coalesce(estado,'EN_FORMACION'),coalesce(min_pruebas,2)
      FROM jsonb_to_recordset(cat->'familias') x(codigo text,dominio text,origen text,descripcion text,tipo text,estado text,min_pruebas int);
     INSERT INTO saly.nucleo_autoridades(codigo,tipo,descripcion)
      SELECT codigo,tipo,descripcion FROM jsonb_to_recordset(cat->'autoridades') x(codigo text,tipo text,descripcion text);
     INSERT INTO saly.nucleo_hechos(codigo,campo_id,tipo_dato,unidad,descripcion,tabla_ref,columna_ref)
      SELECT * FROM jsonb_to_recordset(cat->'hechos') x(codigo text,campo_id int,tipo_dato text,unidad text,descripcion text,tabla_ref text,columna_ref text);
     INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen)
      SELECT * FROM jsonb_to_recordset(cat->'vocabulario') x(familia text,hecho text,origen text);
     INSERT INTO saly.nucleo_casuisticas(familia,naturaleza,codigo,descripcion,forma)
      SELECT familia,naturaleza,codigo,descripcion,coalesce(forma,'TODAS')
      FROM jsonb_to_recordset(cat->'casuisticas') x(familia text,naturaleza text,codigo text,descripcion text,forma text);
    END IF;
    result0:=saly.nucleo_regla_proponer_v1(data0,true);
   END CASE;

    -- PROPUESTA v2 returns controles only. Keep native v3 report without rewriting it.
    IF NOT (result0 ? 'validation_report') THEN
     SELECT coalesce(jsonb_agg(jsonb_build_object('domain',x->>'control','code','NUCLEO_DOOR_REJECTED',
       'action',coalesce(nullif(x->>'detalle',''),'Revisar '||(x->>'control'))) ORDER BY i),'[]')
      INTO f FROM jsonb_array_elements(result0->'controles') WITH ORDINALITY a(x,i)
      WHERE (x->>'ok')::boolean IS NOT TRUE AND (x->>'bloqueante')::boolean;
     result0:=result0||jsonb_build_object('validation_report',jsonb_build_object('schema_version','lf-validation-report/v1',
      'verdict',CASE WHEN f='[]'::jsonb THEN 'PASS' ELSE 'FAIL' END,'failure_count',jsonb_array_length(f),'failures',f));
    END IF;
    IF result0->>'resultado'='RECHAZADA' THEN RAISE EXCEPTION 'NUCLEO_DOOR_REJECTED'; END IF;
   ELSE
    IF op0='juzgar' THEN
     IF proposer0 IS NULL OR proposer0 !~ '^[A-Z][A-Z0-9_-]{1,79}$' THEN RAISE EXCEPTION 'NUCLEO_JUICIO_PROPONENTE_NO_ACREDITADO'; END IF;
     IF data0->>'hash_evaluado' IS DISTINCT FROM package0 THEN RAISE EXCEPTION 'NUCLEO_JUICIO_HASH_DISTINTO'; END IF;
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
    END IF;
   CASE negocio0
   WHEN 'plataforma' THEN
    result0:=CASE op0
     WHEN 'juzgar' THEN plataforma.nucleo_juicio_registrar_v1(data0)||jsonb_build_object('resultado','JUICIO_REGISTRADO')
     WHEN 'promover' THEN plataforma.nucleo_regla_promover_v1(code0,nullif(data0->'decision','null'::jsonb))
     WHEN 'deprecar' THEN plataforma.nucleo_regla_deprecar_v1(code0,v,hash0,data0->>'autoridad',data0->>'motivo') END;
   WHEN 'lf_ops' THEN
    result0:=CASE op0
     WHEN 'juzgar' THEN lf_ops.nucleo_juicio_registrar_v1(data0)||jsonb_build_object('resultado','JUICIO_REGISTRADO')
     WHEN 'promover' THEN lf_ops.nucleo_regla_promover_v1(code0,nullif(data0->'decision','null'::jsonb))
     WHEN 'deprecar' THEN lf_ops.nucleo_regla_deprecar_v1(code0,v,hash0,data0->>'autoridad',data0->>'motivo') END;
   WHEN 'saly' THEN
    result0:=CASE op0
     WHEN 'juzgar' THEN saly.nucleo_juicio_registrar_v1(data0)||jsonb_build_object('resultado','JUICIO_REGISTRADO')
     WHEN 'promover' THEN saly.nucleo_regla_promover_v1(code0,nullif(data0->'decision','null'::jsonb))
     WHEN 'deprecar' THEN saly.nucleo_regla_deprecar_v1(code0,v,hash0,data0->>'autoridad',data0->>'motivo') END;
   END CASE;

   END IF;
   disposition0:=coalesce(result0->>'resultado',result0->>'estado','INDETERMINADA');
   IF result0->>'version' ~ '^[1-9][0-9]*$' THEN v:=(result0->>'version')::integer; END IF;
   IF v>0 THEN
   CASE negocio0
   WHEN 'plataforma' THEN
    SELECT x.hash INTO hash0 FROM plataforma.nucleo_regla_versiones x WHERE x.regla=code0 AND x.version=v;
    package0:=plataforma.nucleo_hash_paquete_v1(code0,v);
   WHEN 'lf_ops' THEN
    SELECT x.hash INTO hash0 FROM lf_ops.nucleo_regla_versiones x WHERE x.regla=code0 AND x.version=v;
    package0:=lf_ops.nucleo_hash_paquete_v1(code0,v);
   WHEN 'saly' THEN
    SELECT x.hash INTO hash0 FROM saly.nucleo_regla_versiones x WHERE x.regla=code0 AND x.version=v;
    package0:=saly.nucleo_hash_paquete_v1(code0,v);
   END CASE;

   END IF;
   EXCEPTION WHEN others THEN

    error0:=split_part(SQLERRM,':',1);
   CASE negocio0
   WHEN 'plataforma' THEN
    SELECT accion INTO action0 FROM plataforma.nucleo_errores WHERE codigo=error0;
   WHEN 'lf_ops' THEN
    SELECT accion INTO action0 FROM lf_ops.nucleo_errores WHERE codigo=error0;
   WHEN 'saly' THEN
    SELECT accion INTO action0 FROM saly.nucleo_errores WHERE codigo=error0;
   END CASE;

    -- T2 owns only errors raised by each native schema. The public transport
    -- uses the platform catalog exclusively for its own routing errors.
    IF action0 IS NULL AND error0 IN ('NUCLEO_DOOR_REJECTED','NUCLEO_REQUEST_SCHEMA_INVALID',
      'NUCLEO_JUICIO_PROPONENTE_NO_ACREDITADO','NUCLEO_REQUEST_PIN_STALE') THEN
     SELECT accion INTO action0 FROM plataforma.nucleo_errores WHERE codigo=error0;
    END IF;
    IF v IS NULL OR package0 IS NULL OR hash0 IS NULL THEN v:=0; hash0:=NULL; package0:=NULL; END IF;
    IF action0 IS NULL THEN error0:='NUCLEO_DOOR_REJECTED'; action0:='Revisar puerta, catálogo y referencias del negocio antes de reenviar la fila.'; END IF;
    result0:=coalesce(result0,'{}')||jsonb_build_object('code',error0,'action',action0); disposition0:='RECHAZADA';
    IF NOT batch0 AND error0 IN ('NUCLEO_REQUEST_PIN_STALE','NUCLEO_REQUEST_SCHEMA_INVALID') THEN
     RETURN result0||jsonb_build_object('outcome','BLOCKED');
    END IF;
 END;
  -- A malformed row is identified by its signed envelope and ordinal, never by a fabricated rule.
  IF op0 IS NULL OR op0 NOT IN ('proponer','promover','deprecar','juzgar')
     OR code0 IS NULL OR code0 !~ '^[A-Z][A-Z0-9_-]{1,159}$' THEN
   op0:='rechazo_fila'; code0:=NULL;
  END IF;
  receipt:=jsonb_build_object('evidence_schema_version','nucleo-rule-governed-receipt/v1','identity',caller0,'op',op0,'regla',code0,
   'version',v,'package_sha256',package0,'version_sha256',hash0,'request_sha256',p_request_sha256,'disposition',disposition0);
  receipt:=receipt||jsonb_build_object('receipt_sha256',encode(sha256(convert_to(receipt::text,'UTF8')),'hex'));
  IF private.fn_lf_typed_evidence_payload_valid_v3('nucleo-rule-governed-receipt/v1',receipt) IS NOT TRUE THEN
   RAISE EXCEPTION 'NUCLEO_RECEIPT_INVALID' USING HINT='Revisar el registro G05 y la identidad de la versión; toda la operación se revierte.';
  END IF;
  -- Existing immutable operational audit; no acceptance declared. The nested
  -- receipt has independently passed G05. Audit and door are atomic.
  INSERT INTO public.lf_eventos(evento_tipo,entidad_tipo,entidad_codigo,descripcion,severidad,payload,origen,created_by_execution_id)
  VALUES('GOVERNANCE_AUDIT','NUCLEO_RULE',coalesce(code0,execution0||'-'||pos),'Operación de regla mediante autoridad OIDC','INFO',
   jsonb_build_object('evidence_schema_version','operational-event/v2','execution_id',execution0,
    'producer','NUCLEO_RULE_GOVERNED_OIDC_V1','purpose','Auditar operación normativa con identidad y huella',
    'acceptance_declared',false,'negocio',negocio0,'result',
    jsonb_strip_nulls(jsonb_build_object('code',result0->>'code','action',result0->>'action',
      'juicio_id',result0->'juicio_id','version',v,'resultado',disposition0)),
    'occurred_at',clock_timestamp(),'nucleo_receipt',receipt),
   'GITHUB_OIDC',execution0);

 outputs:=outputs||jsonb_build_object('outcome','OK','receipt',receipt,'result',result0,'replayed',false);
 END LOOP;
 RETURN CASE WHEN batch0 THEN jsonb_build_object('outcome','OK','results',outputs,'replayed',false) ELSE outputs->0 END;
END $function$;

GRANT lf_governance_owner_v3 TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA private TO lf_governance_owner_v3;
SET LOCAL ROLE lf_governance_owner_v3;
CREATE OR REPLACE FUNCTION private.fn_lf_typed_evidence_payload_valid_v3(p_schema text, p_payload jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private', 'extensions'
AS $function$
declare
  r private.lf_typed_evidence_schema_registry_v3%rowtype;
begin
  select * into r from private.lf_typed_evidence_schema_registry_v3 where schema_version=p_schema and active;
  if not found or jsonb_typeof(p_payload)<>'object' or not (p_payload ?& r.required_keys) then return false; end if;
  case p_schema
    when 'architecture-baseline/v1' then return jsonb_typeof(p_payload->'blocked')='number' and jsonb_typeof(p_payload->'not_validated')='number' and jsonb_typeof(p_payload->'pass_with_evidence')='number' and private.fn_lf_try_timestamptz(p_payload->>'frozen_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'architecture-gate-test/v1' then return jsonb_typeof(p_payload->'all_confirmed')='boolean' and jsonb_typeof(p_payload->'probe_persistence')='boolean' and jsonb_typeof(p_payload->'positive_control_count')='number' and jsonb_typeof(p_payload->'negative_rejection_count')='number';
    when 'architecture-program/v2' then return jsonb_typeof(p_payload->'gate_tests')='object' and jsonb_typeof(p_payload->'capabilities')='object' and jsonb_typeof(p_payload->'stored_status')='object' and jsonb_typeof(p_payload->'effective_status')='object' and private.fn_lf_try_timestamptz(p_payload->>'completed_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'architecture-reconciliation/v2' then return jsonb_typeof(p_payload->'artifact_count')='number' and jsonb_typeof(p_payload->'closure_ready')='boolean' and private.fn_lf_try_timestamptz(p_payload->>'reconciled_at') is not null and nullif(p_payload->>'skill_code','') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'context-budget/v1' then return jsonb_typeof(p_payload->'estimated_tokens')='number' and p_payload->>'context_status' in ('GREEN','YELLOW','RED') and private.fn_lf_try_timestamptz(p_payload->>'recorded_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'dependency-auto-reopen/v2' then return jsonb_typeof(p_payload->'artifact_id')='number' and jsonb_typeof(p_payload->'root_artifact_id')='number' and private.fn_lf_try_timestamptz(p_payload->>'reopened_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'event-type-contract-governance/v1' then return p_payload->>'decision'='APPROVED' and jsonb_typeof(p_payload->'request_id')='number' and nullif(p_payload->>'event_type','') is not null and coalesce(p_payload->>'proposed_contract_sha256','') ~ '^[0-9a-f]{64}$' and private.fn_lf_try_timestamptz(p_payload->>'approved_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'gate-test-run/v3' then return jsonb_typeof(p_payload->'artifact_id')='number' and jsonb_typeof(p_payload->'probe_preimage')='object' and p_payload->'probe_preimage'<>'{}'::jsonb and jsonb_typeof(p_payload->'expected_outcome')='object' and jsonb_typeof(p_payload->'observed_outcome')='object' and jsonb_typeof(p_payload->'persisted_effects')='object' and jsonb_typeof(p_payload->'passed')='boolean' and coalesce(p_payload->>'probe_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'persisted_effects_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'evidence_payload_sha256','') ~ '^[0-9a-f]{64}$' and p_payload->>'writer_authentication'='GITHUB_OIDC_HMAC_NONCE_V7'
      and coalesce(p_payload->>'writer_signature_sha256','') ~ '^[0-9a-f]{64}$'
      and coalesce(p_payload->>'writer_nonce_sha256','') ~ '^[0-9a-f]{64}$'
      and private.fn_lf_try_timestamptz(p_payload->>'writer_proof_expires_at') is not null;
    when 'github-reconciliation/v2' then return jsonb_typeof(p_payload->'results')='array' and jsonb_typeof(p_payload->'result_count')='number' and p_payload->>'connector_mode'='CONNECTOR_LIVE_READBACK' and private.fn_lf_try_timestamptz(p_payload->>'reconciled_at') is not null and nullif(p_payload->>'repository','') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'legacy-reaudit/v2' then return jsonb_typeof(p_payload->'legacy_event_id')='number' and nullif(p_payload->>'classification','') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'test-evidence/v2' then return jsonb_typeof(p_payload->'row_id')='number' and jsonb_typeof(p_payload->'test_no')='number' and jsonb_typeof(p_payload->'actual')='object' and jsonb_typeof(p_payload->'expected')='object' and jsonb_typeof(p_payload->'comparison_passed')='boolean' and coalesce(p_payload->>'artifact_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'artifact_git_blob','') ~ '^[0-9a-f]{40}$' and private.fn_lf_try_timestamptz(p_payload->>'executed_at') is not null;
    when 'validation-exemption-governance/v1' then return p_payload->>'decision'='APPROVED' and nullif(p_payload->>'event_type','') is not null and coalesce(p_payload->>'exemption_sha256','') ~ '^[0-9a-f]{64}$' and nullif(p_payload->>'execution_id','') is not null;
    when 'event-contract-baseline/v3' then return jsonb_typeof(p_payload->'contract_count')='number' and coalesce(p_payload->>'registry_sha256','') ~ '^[0-9a-f]{64}$' and jsonb_typeof(p_payload->'contract_versions')='object' and private.fn_lf_try_timestamptz(p_payload->>'approved_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'artifact-repository-sync/v3' then return jsonb_typeof(p_payload->'artifact_id')='number' and nullif(p_payload->>'relative_path','') is not null and coalesce(p_payload->>'previous_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'repository_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'artifact_git_blob','') ~ '^[0-9a-f]{40}$' and coalesce(p_payload->>'merge_commit_sha','') ~ '^[0-9a-f]{40}$' and jsonb_typeof(p_payload->'workflow_run_id')='number' and jsonb_typeof(p_payload->'repository_sync_run_id')='number' and private.fn_lf_try_timestamptz(p_payload->>'synced_at') is not null and nullif(p_payload->>'execution_id','') is not null;

    when 'semantic-resolution/v1' then
      return p_payload->>'evidence_schema_version'='semantic-resolution/v1'
        and (p_payload - array['evidence_schema_version','final_normalized','trace']) = '{}'::jsonb
        and jsonb_typeof(p_payload->'final_normalized')='object'
        and ((p_payload->'final_normalized') - array['subject_ref','property_path','operation','final_value_or_ref','resolution_type','authority_refs','evidence_refs','verification_status','human_required','canonical_effect']) = '{}'::jsonb
        and ((p_payload->'trace') - array['research','alternatives','contradictions']) = '{}'::jsonb
        and jsonb_typeof(p_payload->'trace')='object'
        and not (p_payload ? 'readiness')
        and not ((p_payload->'final_normalized') ? 'readiness')
        and not ((p_payload->'trace') ? 'readiness')
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,subject_ref}','')),'') is not null
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,property_path}','')),'') is not null
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,operation}','')),'') is not null
        and ((p_payload->'final_normalized') ? 'final_value_or_ref')
        and p_payload#>'{final_normalized,final_value_or_ref}' is not null
        and p_payload#>'{final_normalized,final_value_or_ref}' <> 'null'::jsonb
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,resolution_type}','')),'') is not null
        and jsonb_typeof(p_payload#>'{final_normalized,authority_refs}')='array'
        and jsonb_typeof(p_payload#>'{final_normalized,evidence_refs}')='array'
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,verification_status}','')),'') is not null
        and jsonb_typeof(p_payload#>'{final_normalized,human_required}')='boolean'
        and ((p_payload->'final_normalized') ? 'canonical_effect')
        and jsonb_typeof(p_payload#>'{trace,research}')='array'
        and jsonb_typeof(p_payload#>'{trace,alternatives}')='array'
        and jsonb_typeof(p_payload#>'{trace,contradictions}')='array'
        and lower((p_payload->'final_normalized')::text) !~ '(buscar|revisar|investigar|recomendar|considerar)';


    when 'ig-shadow-receipt/v1' then
      return p_payload->>'evidence_schema_version'='ig-shadow-receipt/v1'
        and (p_payload - array['evidence_schema_version','current_release_ref','candidate_release_ref','current_release_sha256','candidate_release_sha256','source_snapshot_sha256','comparison','duration_ms','recorded_at'])='{}'::jsonb
        and nullif(btrim(coalesce(p_payload->>'current_release_ref','')),'') is not null
        and nullif(btrim(coalesce(p_payload->>'candidate_release_ref','')),'') is not null
        and coalesce(p_payload->>'current_release_sha256','') ~ '^[0-9a-f]{64}$'
        and coalesce(p_payload->>'candidate_release_sha256','') ~ '^[0-9a-f]{64}$'
        and coalesce(p_payload->>'source_snapshot_sha256','') ~ '^[0-9a-f]{64}$'
        and jsonb_typeof(p_payload->'comparison')='object'
        and ((p_payload->'comparison') - array['result','method_version','current_output_sha256','candidate_output_sha256','difference_count'])='{}'::jsonb
        and p_payload#>>'{comparison,result}' in ('MATCH','MISMATCH','INCONCLUSIVE')
        and nullif(btrim(coalesce(p_payload#>>'{comparison,method_version}','')),'') is not null
        and coalesce(p_payload#>>'{comparison,current_output_sha256}','') ~ '^[0-9a-f]{64}$'
        and coalesce(p_payload#>>'{comparison,candidate_output_sha256}','') ~ '^[0-9a-f]{64}$'
        and jsonb_typeof(p_payload#>'{comparison,difference_count}')='number'
        and (p_payload#>>'{comparison,difference_count}')::numeric >= 0
        and (p_payload#>>'{comparison,difference_count}')::numeric = trunc((p_payload#>>'{comparison,difference_count}')::numeric)
        and (p_payload#>>'{comparison,result}' <> 'MATCH'
             or ((p_payload#>>'{comparison,current_output_sha256}')=(p_payload#>>'{comparison,candidate_output_sha256}')
                 and (p_payload#>>'{comparison,difference_count}')::numeric=0))
        and (p_payload#>>'{comparison,result}' <> 'MISMATCH'
             or ((p_payload#>>'{comparison,current_output_sha256}')<>(p_payload#>>'{comparison,candidate_output_sha256}')
                 and (p_payload#>>'{comparison,difference_count}')::numeric>0))
        and jsonb_typeof(p_payload->'duration_ms')='number'
        and (p_payload->>'duration_ms')::numeric >= 0
        and private.fn_lf_try_timestamptz(p_payload->>'recorded_at') is not null;

    when 'LF_NUCLEO_RULE_REQUEST_V1' then
      return p_payload->>'schema_version'='LF_NUCLEO_RULE_REQUEST_V1'
        and (p_payload - array['schema_version','op','regla','expected_version','expected_hash','payload'])='{}'::jsonb
        and p_payload->>'op' in ('proponer','promover','deprecar','juzgar')
        and jsonb_typeof(p_payload->'regla')='string'
        and p_payload->>'regla' ~ '^[A-Z][A-Z0-9_-]{1,159}$'
        and jsonb_typeof(p_payload->'expected_version')='number'
        and p_payload->>'expected_version' ~ '^(0|[1-9][0-9]{0,8})$'
        and ((p_payload->>'expected_version'='0' and p_payload->'expected_hash'='null'::jsonb)
             or (p_payload->>'expected_version'<>'0' and p_payload->>'expected_hash' ~ '^[0-9a-f]{64}$'))
        and jsonb_typeof(p_payload->'payload')='object'
        and case p_payload->>'op'
          when 'proponer' then p_payload#>>'{payload,codigo}'=p_payload->>'regla'
          when 'promover' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['decision'])='{}'::jsonb
            and (not ((p_payload->'payload') ? 'decision') or p_payload#>'{payload,decision}'='null'::jsonb
              or (jsonb_typeof(p_payload#>'{payload,decision}')='object'
               and ((p_payload#>'{payload,decision}') - array['autoridad','decision','motivo'])='{}'::jsonb
               and p_payload#>>'{payload,decision,decision}' in ('APROBAR','RECHAZAR')
               and length(btrim(p_payload#>>'{payload,decision,autoridad}'))>0
               and length(btrim(p_payload#>>'{payload,decision,motivo}'))>=10))
          when 'juzgar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['regla','hash_evaluado','veredicto','puntajes','juez','modo','revisor_es_productor','llamadas_modelo','evidencia_ref','aprobacion_perfil'])='{}'::jsonb
            and (not ((p_payload->'payload') ? 'aprobacion_perfil') or (
              p_payload#>>'{payload,veredicto}'='PASS'
              and jsonb_typeof(p_payload#>'{payload,aprobacion_perfil}')='object'
              and ((p_payload#>'{payload,aprobacion_perfil}') - array['perfil','ejecucion'])='{}'::jsonb
              and jsonb_typeof(p_payload#>'{payload,aprobacion_perfil,perfil}')='string'
              and p_payload#>>'{payload,aprobacion_perfil,perfil}' ~ '^PERFIL-[A-Z0-9-]{1,79}$'
              and jsonb_typeof(p_payload#>'{payload,aprobacion_perfil,ejecucion}')='string'
              and p_payload#>>'{payload,aprobacion_perfil,ejecucion}' ~ '^[A-Z][A-Z0-9_-]{4,159}$'))
            and ((p_payload->'payload') ?& array['regla','hash_evaluado','veredicto','puntajes','juez','modo','revisor_es_productor','llamadas_modelo','evidencia_ref'])
            and p_payload#>>'{payload,regla}'=p_payload->>'regla'
            and p_payload#>>'{payload,hash_evaluado}' ~ '^[0-9a-f]{64}$'
            and p_payload#>>'{payload,veredicto}' in ('PASS','DEVOLVER')
            and jsonb_typeof(p_payload#>'{payload,puntajes}')='object'
            and jsonb_typeof(p_payload#>'{payload,juez}')='string'
            and p_payload#>>'{payload,juez}' ~ '^[A-Z][A-Z0-9_-]{1,79}$'
            and p_payload#>>'{payload,modo}'='CONTEXTO_ACTUAL'
            and p_payload#>'{payload,revisor_es_productor}'='true'::jsonb
            and jsonb_typeof(p_payload#>'{payload,llamadas_modelo}')='number'
            and p_payload#>>'{payload,llamadas_modelo}'='0'
            and jsonb_typeof(p_payload#>'{payload,evidencia_ref}')='string'
            and length(btrim(p_payload#>>'{payload,evidencia_ref}'))>=5
            and not exists(select 1 from jsonb_each(p_payload#>'{payload,puntajes}') j(k,v)
               where jsonb_typeof(j.v) is distinct from 'object'
               or jsonb_typeof(j.v->'puntaje') is distinct from 'number'
               or (j.v->>'puntaje')::numeric not between 0 and 1
               or ((j.v->>'puntaje')::numeric<1 and length(btrim(coalesce(j.v->>'observacion','')))<10))
          when 'deprecar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['autoridad','motivo'])='{}'::jsonb
            and length(btrim(p_payload#>>'{payload,autoridad}'))>0
            and length(btrim(p_payload#>>'{payload,motivo}'))>=10
          else false end;
    when 'nucleo-rule-governed-receipt/v1' then
      return p_payload->>'evidence_schema_version'='nucleo-rule-governed-receipt/v1'
        and (p_payload - array['evidence_schema_version','identity','op','regla','version','package_sha256','version_sha256','request_sha256','disposition','receipt_sha256'])='{}'::jsonb
        and jsonb_typeof(p_payload->'identity')='object'
        and ((p_payload->'identity') ?& array['repository','workflow_ref','workflow_sha','run_id','run_attempt','actor_id'])
        and p_payload#>>'{identity,repository}'='cristhianlujan/claude-persona-lf-patch'
        and p_payload#>>'{identity,workflow_sha}' ~ '^[0-9a-f]{40}$'
        and p_payload#>>'{identity,run_id}' ~ '^[1-9][0-9]*$'
        and p_payload#>>'{identity,run_attempt}' ~ '^[1-9][0-9]*$'
        and p_payload#>>'{identity,actor_id}' ~ '^[1-9][0-9]*$'
        and ((p_payload->>'op' in ('proponer','promover','deprecar','juzgar')
          and p_payload->>'regla' ~ '^[A-Z][A-Z0-9_-]{1,159}$')
          or (p_payload->>'op'='rechazo_fila' and p_payload->>'disposition'='RECHAZADA'
            and p_payload->>'version'='0' and p_payload->'regla'='null'::jsonb
            and p_payload#>>'{identity,negocio}' in ('plataforma','lf_ops','saly')
            and p_payload#>>'{identity,indice}' ~ '^[1-9][0-9]*$'))
        and jsonb_typeof(p_payload->'version')='number'
        and p_payload->>'version' ~ '^(0|[1-9][0-9]*)$'
        and ((p_payload->>'version'='0' and p_payload->'package_sha256'='null'::jsonb and p_payload->'version_sha256'='null'::jsonb)
          or (p_payload->>'version'<>'0' and p_payload->>'package_sha256' ~ '^[0-9a-f]{64}$' and p_payload->>'version_sha256' ~ '^[0-9a-f]{64}$'))
        and p_payload->>'request_sha256' ~ '^[0-9a-f]{64}$'
        and length(btrim(p_payload->>'disposition'))>0
        and p_payload->>'receipt_sha256'=encode(sha256(convert_to((p_payload-'receipt_sha256')::text,'UTF8')),'hex');
    when 'ci-run-observation/v1' then
      return coalesce(
        p_payload->>'evidence_schema_version'='ci-run-observation/v1'
        and (p_payload - ARRAY['evidence_schema_version','repository','pr','head_sha','run_id','run_attempt','workflow_ref','check_name','status','conclusion','created_at','observed_at','validation_report'])='{}'::jsonb
        and jsonb_typeof(p_payload->'repository')='string'
        and p_payload->>'repository' ~ '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'
        and jsonb_typeof(p_payload->'pr')='number' and p_payload->>'pr' ~ '^[1-9][0-9]*$'
        and jsonb_typeof(p_payload->'head_sha')='string' and p_payload->>'head_sha' ~ '^[0-9a-f]{40}$'
        and jsonb_typeof(p_payload->'run_id')='string' and p_payload->>'run_id' ~ '^[1-9][0-9]*$'
        and jsonb_typeof(p_payload->'run_attempt')='number' and p_payload->>'run_attempt' ~ '^[1-9][0-9]*$'
        and jsonb_typeof(p_payload->'workflow_ref')='string' and length(btrim(p_payload->>'workflow_ref'))>0
        and jsonb_typeof(p_payload->'check_name')='string' and length(btrim(p_payload->>'check_name'))>0
        and jsonb_typeof(p_payload->'status')='string'
        and p_payload->>'status' in ('queued','in_progress','waiting','pending','requested','completed')
        and jsonb_typeof(p_payload->'created_at')='string' and jsonb_typeof(p_payload->'observed_at')='string'
        and private.fn_lf_try_timestamptz(p_payload->>'created_at') is not null
        and private.fn_lf_try_timestamptz(p_payload->>'observed_at') >= private.fn_lf_try_timestamptz(p_payload->>'created_at')
        and ((p_payload->>'status'<>'completed' and p_payload->'conclusion'='null'::jsonb)
          or (p_payload->>'status'='completed' and jsonb_typeof(p_payload->'conclusion')='string'
            and p_payload->>'conclusion' in ('success','failure','cancelled','timed_out','action_required','neutral','skipped','stale','startup_failure')))
        and (p_payload->'validation_report'='null'::jsonb
          or (p_payload->>'status'='completed' and p_payload->>'conclusion'='failure'
            and jsonb_typeof(p_payload->'validation_report')='object'
            and p_payload#>>'{validation_report,verdict}'='FAIL'
            and jsonb_typeof(p_payload#>'{validation_report,failures}')='array'
            and jsonb_typeof(p_payload#>'{validation_report,failure_count}')='number'
            and p_payload#>>'{validation_report,failure_count}'=jsonb_array_length(p_payload#>'{validation_report,failures}')::text
            and not exists(select 1 from jsonb_array_elements(p_payload#>'{validation_report,failures}') f(v)
              where jsonb_typeof(f.v) is distinct from 'object'
                or jsonb_typeof(f.v->'domain') is distinct from 'string' or nullif(btrim(f.v->>'domain'),'') is null
                or jsonb_typeof(f.v->'code') is distinct from 'string' or nullif(btrim(f.v->>'code'),'') is null
                or (f.v ? 'action' and (jsonb_typeof(f.v->'action') is distinct from 'string' or nullif(btrim(f.v->>'action'),'') is null)))
            and (not ((p_payload->'validation_report') ? 'domains_not_run')
              or (jsonb_typeof(p_payload#>'{validation_report,domains_not_run}')='array'
                and not exists(select 1 from jsonb_array_elements(p_payload#>'{validation_report,domains_not_run}') f(v)
                  where jsonb_typeof(f.v) is distinct from 'string' or nullif(btrim(f.v#>>'{}'),'') is null)))
            and (jsonb_array_length(p_payload#>'{validation_report,failures}')>0
              or (jsonb_typeof(p_payload#>'{validation_report,domains_not_run}')='array'
                  and jsonb_array_length(p_payload#>'{validation_report,domains_not_run}')>0)))),false);
    else return false;
  end case;
exception when others then return false;
end
$function$;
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
