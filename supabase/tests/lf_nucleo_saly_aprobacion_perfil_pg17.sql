-- Filas sintéticas en la base PG17 desechable. Sin Issue ni Edge.
BEGIN;
-- La base reducida no trae el libro de ejecuciones: solo las columnas publicadas que usa el control.
CREATE TABLE IF NOT EXISTS public.lf_operation_execution(execution_id text PRIMARY KEY,operation_code text NOT NULL,target_type text NOT NULL,target_code text NOT NULL,
 status text NOT NULL,manifest jsonb NOT NULL,created_by_execution_id text NOT NULL);
CREATE TABLE IF NOT EXISTS public.lf_operation_execution_steps(execution_id text NOT NULL REFERENCES public.lf_operation_execution,step_order integer NOT NULL,step_id text NOT NULL,
 status text NOT NULL,evidence_payload jsonb NOT NULL,created_by_execution_id text NOT NULL,PRIMARY KEY(execution_id,step_order));
-- La cadena completa ya trae estas tablas sin esta columna.
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS created_by_execution_id text;
ALTER TABLE public.lf_operation_execution_steps ADD COLUMN IF NOT EXISTS created_by_execution_id text;
CREATE TEMP SEQUENCE ap_token;
-- Una solicitud por la puerta gobernada, con un token firmado distinto cada vez.
CREATE FUNCTION pg_temp.puerta(p_negocio text, p_item jsonb) RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE q jsonb := jsonb_build_object('schema_version','LF_NUCLEO_RULE_REQUEST_V1','negocio',p_negocio,'reglas',jsonb_build_array(p_item)); r jsonb;
BEGIN
 r := public.lf_nucleo_rule_governed_v1(q,q::text,encode(sha256(convert_to(q::text,'UTF8')),'hex'),current_setting('lf.r_p2_extra'||nextval('ap_token')));
 IF r->'results' IS NULL THEN RAISE EXCEPTION 'AP puerta %', r; END IF;
 RETURN r#>'{results,0}';
END $f$;
CREATE FUNCTION pg_temp.regla(p_codigo text, p_familia text, p_proponente text) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('tipo','NUEVA','modo','HEREDA','clase','BACKEND','clave',lower(p_codigo),'dueno','PRODUCTO','codigo',p_codigo,'efecto','CLASIFICAR',
  'origen',jsonb_build_object('tipo','CHAT','ref','pg17://original','solicitante','SOLICITANTE','proponente',p_proponente),
  'titulo','Clasificación de una respuesta '||p_codigo,'alcance','AP_LAB','familia',p_familia,'impacto','REVISAR','plazo_dias',14,'autoridad','AP-DEC',
  'condicion','{"op":"=","izq":{"hecho":"ap_cantidad"},"der":{"lit":"SI"}}'::jsonb,'naturaleza','DEFINICION',
  'descripcion','Una respuesta afirmativa da verdadero, la negativa da falso.',
  'pruebas','[{"casuistica":"VALOR_TIPICO","entrada":{"ap_cantidad":"SI"},"esperado":true},{"casuistica":"VALOR_BORDE","entrada":{"ap_cantidad":"NO"},"esperado":false}]'::jsonb)
$f$;
CREATE FUNCTION pg_temp.catalogo(p_padre text) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('nodos',jsonb_build_array(jsonb_build_object('codigo','AP_LAB','padre',p_padre,'nota','Módulo sintético')),
 'familias','[{"codigo":"AP_FAMILIA","dominio":"NEGOCIO","tipo":"NEGOCIO","origen":"NUEVA","estado":"ACTIVA","descripcion":"Familia de prueba con perfil aprobador"},{"codigo":"AP_SIN_PERFIL","dominio":"NEGOCIO","tipo":"NEGOCIO","origen":"NUEVA","estado":"ACTIVA","descripcion":"Familia de prueba sin perfil aprobador"}]'::jsonb,
 'autoridades','[{"codigo":"AP-DEC","tipo":"DECISION_DUENO","descripcion":"Autoridad sintética de la prueba"}]'::jsonb,
 'hechos','[{"codigo":"ap_cantidad","tipo_dato":"text","unidad":"ninguna","descripcion":"Cantidad sintética de prueba"}]'::jsonb,
 'vocabulario','[{"familia":"AP_FAMILIA","hecho":"ap_cantidad","origen":"CURADO"},{"familia":"AP_SIN_PERFIL","hecho":"ap_cantidad","origen":"CURADO"}]'::jsonb)
$f$;
CREATE FUNCTION pg_temp.proponer(p_negocio text, p_regla jsonb, p_cat jsonb DEFAULT NULL) RETURNS text LANGUAGE plpgsql AS $f$
DECLARE r jsonb;
BEGIN
 r := pg_temp.puerta(p_negocio, jsonb_strip_nulls(jsonb_build_object('catalogo',p_cat))||jsonb_build_object('op','proponer','regla',p_regla->>'codigo','expected_version',0,'expected_hash',NULL,'payload',p_regla));
 IF r#>>'{receipt,disposition}' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'AP proponer %', r; END IF;
 RETURN r#>>'{receipt,package_sha256}';
END $f$;
CREATE FUNCTION pg_temp.juicio(p_negocio text, p_regla text, p_version int, p_hash text, p_extra jsonb DEFAULT '{}') RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE pts jsonb;
BEGIN
 IF p_negocio = 'saly' THEN SELECT jsonb_object_agg(codigo,'{"puntaje":1}'::jsonb) INTO pts FROM saly.nucleo_rubrica WHERE estado='ACTIVO';
 ELSE SELECT jsonb_object_agg(codigo,'{"puntaje":1}'::jsonb) INTO pts FROM lf_ops.nucleo_rubrica WHERE estado='ACTIVO'; END IF;
 RETURN pg_temp.puerta(p_negocio, jsonb_build_object('op','juzgar','regla',p_regla,'expected_version',p_version,'expected_hash',p_hash,'payload',
  jsonb_build_object('regla',p_regla,'hash_evaluado',p_hash,'veredicto','PASS','puntajes',pts,'juez','GPT','modo','CONTEXTO_ACTUAL','revisor_es_productor',true,'llamadas_modelo',0,'evidencia_ref','pg17://sintetico')||p_extra));
END $f$;
CREATE FUNCTION pg_temp.aprobacion(p_perfil text, p_ejecucion text) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('aprobacion_perfil',jsonb_build_object('perfil',p_perfil,'ejecucion',p_ejecucion)) $f$;
CREATE FUNCTION pg_temp.promover(p_negocio text, p_regla text, p_version int, p_hash text, p_decision jsonb DEFAULT NULL) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT pg_temp.puerta(p_negocio, jsonb_build_object('op','promover','regla',p_regla,'expected_version',p_version,'expected_hash',p_hash,
  'payload',CASE WHEN p_decision IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('decision',p_decision) END)) $f$;
CREATE FUNCTION pg_temp.dictamen(p_regla text, p_version int, p_hash text, p_voto text DEFAULT 'APROBAR') RETURNS text LANGUAGE sql AS $f$
 SELECT 'nucleo://saly/'||p_regla||'@'||p_version||'?paquete='||p_hash||'&dictamen='||p_voto $f$;
CREATE FUNCTION pg_temp.ejecucion(p_id text, p_perfil text, p_ref text, p_status text DEFAULT 'COMPLETED', p_negocio text DEFAULT 'SALY', p_salida text DEFAULT 'READY_FOR_REVIEW', p_juicio text DEFAULT 'STEP_PASS_WITH_EVIDENCE')
RETURNS text LANGUAGE plpgsql AS $f$
BEGIN
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest,created_by_execution_id)
 VALUES(p_id,'EJECUCION_PERFIL_LF','PROFILE',p_perfil,p_status,jsonb_build_object('business',p_negocio),p_id);
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload,created_by_execution_id) VALUES
 (p_id,50,'execute_profile','STEP_PASS_WITH_EVIDENCE',jsonb_build_object('profile_output',jsonb_build_object(CASE WHEN p_perfil='PERFIL-QUALITY-PACK' THEN 'verdict' ELSE 'status' END,p_salida,
   CASE WHEN p_perfil='PERFIL-QUALITY-PACK' THEN 'remaining_risks' ELSE 'risks' END,jsonb_build_array('Riesgo sintético',p_ref))),p_id),
 (p_id,70,'semantic_judge',p_juicio,'{}',p_id);
 RETURN p_id;
END $f$;
-- Espera un rechazo con ese código exacto y sin juicio nuevo.
CREATE FUNCTION pg_temp.rechaza(p_caso text, p_codigo text, p_r jsonb) RETURNS void LANGUAGE plpgsql AS $f$
BEGIN
 IF p_r#>>'{receipt,disposition}' IS DISTINCT FROM 'RECHAZADA' OR p_r#>>'{result,action}' IS NULL
  OR (SELECT array_agg(x->>'code') FROM jsonb_array_elements(p_r#>'{result,validation_report,failures}') x) IS DISTINCT FROM string_to_array(p_codigo,',') THEN
  RAISE EXCEPTION 'AP % esperaba %: %', p_caso, p_codigo, p_r; END IF;
 RAISE NOTICE 'AP OK % -> %', p_caso, p_codigo;
END $f$;

DO $ap$
DECLARE
 h text; h1 text; h2 text; r jsonb; ok boolean; antes jsonb; n bigint;
 seg text := 'PERFIL-SECURITY-ARCHITECT-LF'; dat text := 'PERFIL-DATA-ARCHITECT-LF'; qp text := 'PERFIL-QUALITY-PACK';
 si jsonb := '{"autoridad":"AP-DEC","decision":"APROBAR","motivo":"Decisión sintética del dueño"}';
BEGIN
 -- Reparto real completo: ninguna familia publicada queda con un perfil mal escrito.
 IF (SELECT count(*) FROM jsonb_each(saly.nucleo_param_valor_v1('NUCLEO_EVAL.PERFILES_APROBADORES')::jsonb->'familias')) <> 27 THEN RAISE EXCEPTION 'AP reparto'; END IF;
 UPDATE saly.config_global SET config_value = jsonb_set(config_value::jsonb,'{familias,AP_FAMILIA}',jsonb_build_array(seg))::text
  WHERE scope='NUCLEO_EVAL' AND config_key='PERFILES_APROBADORES';
 h := pg_temp.proponer('saly',pg_temp.regla('AP_UNO','AP_FAMILIA','GPT'),pg_temp.catalogo(saly.nucleo_param_valor_v1('NUCLEO.AMBITOS_BACKEND')::jsonb->>0));

 -- 1. Sin perfil: nota completa y aun así bloqueada, también con decisión del dueño.
 r := pg_temp.juicio('saly','AP_UNO',1,h);
 IF r#>>'{receipt,disposition}' IS DISTINCT FROM 'JUICIO_REGISTRADO' THEN RAISE EXCEPTION 'AP formulario anterior %', r; END IF;
 RAISE NOTICE 'AP OK formulario anterior sigue registrando';
 r := pg_temp.promover('saly','AP_UNO',1,h);
 IF r#>>'{receipt,disposition}' IS DISTINCT FROM 'BLOQUEADA' OR r#>>'{result,nota}' IS DISTINCT FROM '100' OR NOT r#>'{result,motivos}' @> '[{"dimension":"PERFIL"}]' THEN RAISE EXCEPTION 'AP sin perfil %', r; END IF;
 RAISE NOTICE 'AP OK sin perfil -> BLOQUEADA con nota 100';
 r := pg_temp.promover('saly','AP_UNO',1,h,si);
 IF r#>>'{result,code}' IS DISTINCT FROM 'NUCLEO_DECISION_NO_APLICA' THEN RAISE EXCEPTION 'AP dueño sin perfil %', r; END IF;
 RAISE NOTICE 'AP OK la decisión del dueño no reemplaza al perfil';

 -- 2. Aprobaciones que no valen.
 n := (SELECT count(*) FROM saly.nucleo_juicios);
 PERFORM pg_temp.rechaza('perfil de otra materia','PERFIL_NO_AUTORIZADO',pg_temp.juicio('saly','AP_UNO',1,h,pg_temp.aprobacion(dat,pg_temp.ejecucion('EXEC-AP-DATOS',dat,pg_temp.dictamen('AP_UNO',1,h)))));
 PERFORM pg_temp.rechaza('Calidad sin que proponga el perfil de la familia','PERFIL_NO_AUTORIZADO',pg_temp.juicio('saly','AP_UNO',1,h,pg_temp.aprobacion(qp,pg_temp.ejecucion('EXEC-AP-QP0',qp,pg_temp.dictamen('AP_UNO',1,h),p_salida=>'PASS_TO_COMPOSER'))));
 PERFORM pg_temp.rechaza('ejecución inventada','PERFIL_EJECUCION_INEXISTENTE',pg_temp.juicio('saly','AP_UNO',1,h,pg_temp.aprobacion(seg,'EXEC-AP-NO-EXISTE')));
 PERFORM pg_temp.rechaza('ejecución de otro perfil','PERFIL_EJECUCION_AJENA',pg_temp.juicio('saly','AP_UNO',1,h,pg_temp.aprobacion(seg,'EXEC-AP-DATOS')));
 PERFORM pg_temp.rechaza('ejecución sin terminar','PERFIL_EJECUCION_INCOMPLETA',pg_temp.juicio('saly','AP_UNO',1,h,pg_temp.aprobacion(seg,pg_temp.ejecucion('EXEC-AP-ABIERTA',seg,pg_temp.dictamen('AP_UNO',1,h),'IN_PROGRESS'))));
 PERFORM pg_temp.rechaza('ejecución sin juicio aprobado','PERFIL_EJECUCION_INCOMPLETA',pg_temp.juicio('saly','AP_UNO',1,h,pg_temp.aprobacion(seg,pg_temp.ejecucion('EXEC-AP-SINJUEZ',seg,pg_temp.dictamen('AP_UNO',1,h),p_juicio=>'STEP_BLOCKED'))));
 PERFORM pg_temp.rechaza('ejecución de LF','PERFIL_EJECUCION_OTRO_NEGOCIO',pg_temp.juicio('saly','AP_UNO',1,h,pg_temp.aprobacion(seg,pg_temp.ejecucion('EXEC-AP-LF',seg,pg_temp.dictamen('AP_UNO',1,h),p_negocio=>'LF'))));
 PERFORM pg_temp.rechaza('perfil que devolvió su trabajo','PERFIL_RESULTADO_DEVUELTO',pg_temp.juicio('saly','AP_UNO',1,h,pg_temp.aprobacion(seg,pg_temp.ejecucion('EXEC-AP-DEVUELTA',seg,pg_temp.dictamen('AP_UNO',1,h),p_salida=>'RETURN_TO_ORCHESTRATOR'))));
 PERFORM pg_temp.rechaza('solo menciona la regla','PERFIL_SIN_DICTAMEN',pg_temp.juicio('saly','AP_UNO',1,h,pg_temp.aprobacion(seg,pg_temp.ejecucion('EXEC-AP-MENCION',seg,'supabase://saly.nucleo_regla_versiones/AP_UNO@1'))));
 UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_set(evidence_payload,'{profile_output,request_summary}',to_jsonb(pg_temp.dictamen('AP_UNO',1,h))) WHERE execution_id='EXEC-AP-MENCION' AND step_id='execute_profile';
 PERFORM pg_temp.rechaza('dictamen citado fuera de su lugar','PERFIL_SIN_DICTAMEN',pg_temp.juicio('saly','AP_UNO',1,h,pg_temp.aprobacion(seg,'EXEC-AP-MENCION')));
 PERFORM pg_temp.rechaza('perfil que devolvió la regla','PERFIL_SIN_DICTAMEN,PERFIL_DICTAMEN_DEVUELTO',pg_temp.juicio('saly','AP_UNO',1,h,pg_temp.aprobacion(seg,pg_temp.ejecucion('EXEC-AP-NO',seg,pg_temp.dictamen('AP_UNO',1,h,'DEVOLVER')))));
 PERFORM pg_temp.rechaza('varios fallos juntos','PERFIL_NO_AUTORIZADO,PERFIL_EJECUCION_AJENA,PERFIL_EJECUCION_INCOMPLETA',pg_temp.juicio('saly','AP_UNO',1,h,pg_temp.aprobacion(dat,'EXEC-AP-ABIERTA')));
 PERFORM pg_temp.rechaza('formulario con un campo de más','NUCLEO_REQUEST_SCHEMA_INVALID',pg_temp.juicio('saly','AP_UNO',1,h,'{"aprobacion_perfil":{"perfil":"PERFIL-SECURITY-ARCHITECT-LF","ejecucion":"EXEC-AP-DATOS","nota":"x"}}'));
 IF (SELECT count(*) FROM saly.nucleo_juicios) <> n THEN RAISE EXCEPTION 'AP un rechazo dejó juicio'; END IF;

 -- 3. Aprobación correcta. Una familia reservada espera al dueño; las demás se publican con nota de 85 o más.
 r := pg_temp.juicio('saly','AP_UNO',1,h,pg_temp.aprobacion(seg,pg_temp.ejecucion('EXEC-AP-OK',seg,pg_temp.dictamen('AP_UNO',1,h))));
 IF r#>>'{receipt,disposition}' IS DISTINCT FROM 'JUICIO_REGISTRADO' OR NOT EXISTS(SELECT 1 FROM saly.nucleo_juicios WHERE regla='AP_UNO' AND perfil_aprobador=seg AND perfil_ejecucion='EXEC-AP-OK') THEN RAISE EXCEPTION 'AP correcta %', r; END IF;
 IF saly.nucleo_param_valor_v1('NUCLEO_EVAL.FAMILIAS_SIEMPRE_MANUAL')::jsonb <> '["MOTOR_DISPONIBLE"]' OR saly.nucleo_param_valor_v1('NUCLEO_EVAL.TIPOS_SIEMPRE_MANUAL')::jsonb <> '["LEGAL"]' THEN RAISE EXCEPTION 'AP reservadas'; END IF;
 UPDATE saly.config_global SET config_value='["AP_FAMILIA"]' WHERE scope='NUCLEO_EVAL' AND config_key='FAMILIAS_SIEMPRE_MANUAL';
 r := pg_temp.promover('saly','AP_UNO',1,h);
 IF r#>>'{receipt,disposition}' IS DISTINCT FROM 'PENDIENTE_DECISION' THEN RAISE EXCEPTION 'AP reservada %', r; END IF;
 RAISE NOTICE 'AP OK familia reservada con perfil -> espera al dueño';
 UPDATE saly.config_global SET config_value='["MOTOR_DISPONIBLE"]' WHERE scope='NUCLEO_EVAL' AND config_key='FAMILIAS_SIEMPRE_MANUAL';
 r := pg_temp.promover('saly','AP_UNO',1,h);
 IF r#>>'{receipt,disposition}' IS DISTINCT FROM 'PROMOVIDA_AUTO' OR (SELECT estado FROM saly.nucleo_reglas WHERE codigo='AP_UNO')<>'VIGENTE' THEN RAISE EXCEPTION 'AP publica %', r; END IF;
 RAISE NOTICE 'AP OK con perfil y nota 100 -> publicada';
 IF EXISTS(SELECT 1 FROM saly.nucleo_vigentes_sin_perfil_v1() WHERE regla='AP_UNO') THEN RAISE EXCEPTION 'AP detector falso'; END IF;

 -- 4. Contenido nuevo: la aprobación anterior no sirve.
 h1 := h;
 r := pg_temp.puerta('saly',jsonb_build_object('op','proponer','regla','AP_UNO','expected_version',1,'expected_hash',h1,'payload',
  pg_temp.regla('AP_UNO','AP_FAMILIA','GPT')||jsonb_build_object('tipo','CAMBIO','descripcion','La respuesta SI da verdadero y cualquier otra respuesta da falso.')));
 h2 := r#>>'{receipt,package_sha256}';
 IF r#>>'{receipt,version}' IS DISTINCT FROM '2' OR h2 = h1 THEN RAISE EXCEPTION 'AP cambio %', r; END IF;
 PERFORM pg_temp.rechaza('aprobación de la versión anterior','PERFIL_SIN_DICTAMEN',pg_temp.juicio('saly','AP_UNO',2,h2,pg_temp.aprobacion(seg,'EXEC-AP-OK')));
 PERFORM pg_temp.rechaza('versión nueva con huella anterior','PERFIL_SIN_DICTAMEN',pg_temp.juicio('saly','AP_UNO',2,h2,pg_temp.aprobacion(seg,pg_temp.ejecucion('EXEC-AP-HUELLA',seg,pg_temp.dictamen('AP_UNO',2,h1)))));
 r := pg_temp.juicio('saly','AP_UNO',2,h2);
 r := pg_temp.promover('saly','AP_UNO',2,h2);
 IF r#>>'{receipt,disposition}' IS DISTINCT FROM 'BLOQUEADA' THEN RAISE EXCEPTION 'AP versión nueva %', r; END IF;
 RAISE NOTICE 'AP OK versión nueva -> BLOQUEADA hasta otra aprobación';
 -- La publicación vuelve a comprobar aunque la evaluación y la decisión existan.
 INSERT INTO saly.nucleo_evaluaciones(regla,version,hash_paquete,nota,decision,componentes,motivos,config_usada) VALUES('AP_UNO',2,h2,100,'AUTO','{}','[]','{}');
 ok := false; BEGIN PERFORM saly.nucleo_version_publicar_v1('AP_UNO',2); EXCEPTION WHEN others THEN ok := SQLERRM LIKE 'NUCLEO_PUBLICAR_SIN_PERFIL%'; END;
 IF NOT ok THEN RAISE EXCEPTION 'AP publicación automática sin perfil'; END IF;
 RAISE NOTICE 'AP OK evaluación AUTO sin perfil -> no publica';
 INSERT INTO saly.nucleo_evaluaciones(regla,version,hash_paquete,nota,decision,componentes,motivos,config_usada) VALUES('AP_UNO',2,h2,100,'MANUAL','{}','[]','{}') RETURNING id INTO n;
 INSERT INTO saly.nucleo_decisiones(regla,version,hash_paquete,evaluacion_id,decision,autoridad,motivo) VALUES('AP_UNO',2,h2,n,'APROBAR','AP-DEC','Decisión sintética del dueño');
 ok := false; BEGIN PERFORM saly.nucleo_version_publicar_v1('AP_UNO',2); EXCEPTION WHEN others THEN ok := SQLERRM LIKE 'NUCLEO_PUBLICAR_SIN_PERFIL%'; END;
 IF NOT ok THEN RAISE EXCEPTION 'AP publicación sin perfil'; END IF;
 RAISE NOTICE 'AP OK publicación interna sin perfil -> rechazada';

 -- 5. Propone el perfil de la familia: no se aprueba a sí mismo; aprueba Calidad.
 h := pg_temp.proponer('saly',pg_temp.regla('AP_DOS','AP_FAMILIA',seg));
 PERFORM pg_temp.rechaza('el mismo perfil que propuso','PERFIL_ES_PROPONENTE',pg_temp.juicio('saly','AP_DOS',1,h,pg_temp.aprobacion(seg,pg_temp.ejecucion('EXEC-AP-MISMO',seg,pg_temp.dictamen('AP_DOS',1,h)))));
 r := pg_temp.juicio('saly','AP_DOS',1,h,pg_temp.aprobacion(qp,pg_temp.ejecucion('EXEC-AP-QP',qp,pg_temp.dictamen('AP_DOS',1,h),p_salida=>'PASS_TO_COMPOSER')));
 IF r#>>'{receipt,disposition}' IS DISTINCT FROM 'JUICIO_REGISTRADO' THEN RAISE EXCEPTION 'AP suplente %', r; END IF;
 RAISE NOTICE 'AP OK Calidad aprueba cuando propone el perfil de la familia';
 -- 6. Familia sin aprobador.
 h := pg_temp.proponer('saly',pg_temp.regla('AP_TRES','AP_SIN_PERFIL','GPT'));
 PERFORM pg_temp.rechaza('familia sin perfil','PERFIL_FAMILIA_SIN_APROBADOR',pg_temp.juicio('saly','AP_TRES',1,h,pg_temp.aprobacion(seg,pg_temp.ejecucion('EXEC-AP-SINFAM',seg,pg_temp.dictamen('AP_TRES',1,h)))));

 -- 7. El detector encuentra las publicadas sin perfil.
 UPDATE saly.config_global SET config_value='false' WHERE scope='NUCLEO_EVAL' AND config_key='PERFIL_OBLIGATORIO';
 r := pg_temp.juicio('saly','AP_TRES',1,h); r := pg_temp.promover('saly','AP_TRES',1,h);
 IF r#>>'{receipt,disposition}' IS DISTINCT FROM 'PROMOVIDA_AUTO' THEN RAISE EXCEPTION 'AP control apagado %', r; END IF;
 UPDATE saly.config_global SET config_value='true' WHERE scope='NUCLEO_EVAL' AND config_key='PERFIL_OBLIGATORIO';
 IF NOT EXISTS(SELECT 1 FROM saly.nucleo_vigentes_sin_perfil_v1() WHERE regla='AP_TRES') THEN RAISE EXCEPTION 'AP detector'; END IF;
 RAISE NOTICE 'AP OK el detector lista la publicada sin perfil';

 -- 8. LF sigue igual: publica como antes y no acepta el campo nuevo.
 h := pg_temp.proponer('lf_ops',pg_temp.regla('AP_LF','AP_FAMILIA','GPT'),pg_temp.catalogo(lf_ops.nucleo_param_valor_v1('NUCLEO.AMBITOS_BACKEND')::jsonb->>0));
 PERFORM pg_temp.rechaza('campo nuevo en LF','PERFIL_NEGOCIO_NO_HABILITADO',pg_temp.juicio('lf_ops','AP_LF',1,h,pg_temp.aprobacion(seg,'EXEC-AP-OK')));
 r := pg_temp.juicio('lf_ops','AP_LF',1,h); r := pg_temp.promover('lf_ops','AP_LF',1,h);
 IF r#>>'{receipt,disposition}' IS DISTINCT FROM 'PROMOVIDA_AUTO' THEN RAISE EXCEPTION 'AP LF %', r; END IF;
 RAISE NOTICE 'AP OK LF publica igual que antes';
 RAISE NOTICE 'AP PASS';
END $ap$;
ROLLBACK;
