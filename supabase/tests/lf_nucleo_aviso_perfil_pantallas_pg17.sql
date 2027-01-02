-- Aviso de juicio PASS sin perfil y camino completo de una regla visual de SALY, por la puerta gobernada. Todo se revierte.
BEGIN;
-- La réplica reducida no trae el portal Empresas ni las ejecuciones; producción sí. Solo para la prueba.
CREATE TABLE IF NOT EXISTS public.lf_operation_execution(execution_id text PRIMARY KEY,operation_code text,target_type text,target_code text,status text,manifest jsonb,created_by_execution_id text);
CREATE TABLE IF NOT EXISTS public.lf_operation_execution_steps(execution_id text,step_order int,step_id text,status text,evidence_payload jsonb,created_by_execution_id text);
-- El consumidor del Harness puede haber instalado antes ambas tablas reducidas.
-- Completar solo esta transacción de prueba y conservar la procedencia de 50 y 70.
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS created_by_execution_id text;
ALTER TABLE public.lf_operation_execution_steps ADD COLUMN IF NOT EXISTS created_by_execution_id text;
INSERT INTO saly.nucleo_nodos(codigo,padre,nivel,nota) VALUES ('EMPRESAS','GLOBAL','AMBITO','Portal de la prueba') ON CONFLICT (codigo) DO NOTHING;
CREATE TEMP SEQUENCE av_token;
CREATE FUNCTION pg_temp.puerta(p_negocio text, p_item jsonb) RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE q jsonb := jsonb_build_object('schema_version','LF_NUCLEO_RULE_REQUEST_V1','negocio',p_negocio,'reglas',jsonb_build_array(p_item)); r jsonb;
BEGIN
 r := public.lf_nucleo_rule_governed_v1(q,q::text,encode(sha256(convert_to(q::text,'UTF8')),'hex'),current_setting('lf.r_p2_extra'||nextval('av_token')));
 IF r->'results' IS NULL THEN RAISE EXCEPTION 'AV puerta %', r; END IF;
 RETURN r#>'{results,0}';
END $f$;
CREATE FUNCTION pg_temp.ver(p_caso text, p_ok boolean, p_dato jsonb) RETURNS void LANGUAGE plpgsql AS $f$
BEGIN
 IF p_ok IS NOT TRUE THEN RAISE EXCEPTION 'AV_FALLA %: %',p_caso,p_dato; END IF;
 RAISE NOTICE 'AV_OK %',p_caso;
END $f$;
CREATE FUNCTION pg_temp.regla(p_cod text, p_familia text, p_alcance text, p_clase text, p_proponente text DEFAULT 'GPT') RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('tipo','NUEVA','modo','HEREDA','clase',p_clase,'clave',lower(p_cod),'dueno','PRODUCTO','codigo',p_cod,'efecto','BLOQUEAR',
  'origen',jsonb_build_object('tipo','CHAT','ref','pg17://aviso','solicitante','SOLICITANTE','proponente',p_proponente),
  'titulo','Valor visual aprobado '||p_cod,'alcance',p_alcance,'familia',p_familia,'impacto','REVISAR','plazo_dias',14,'autoridad','AV-DEC',
  'condicion','{"op":"=","izq":{"hecho":"av_difiere"},"der":{"lit":true}}'::jsonb,'naturaleza','CONDUCTA',
  'descripcion','Bloquea la conformidad cuando el valor visual difiere del aprobado.',
  'pruebas','[{"casuistica":"SE_CUMPLE","entrada":{"av_difiere":true},"esperado":true},{"casuistica":"NO_SE_CUMPLE","entrada":{"av_difiere":false},"esperado":false}]'::jsonb) $f$;
CREATE FUNCTION pg_temp.catalogo(p_padre text) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('nodos',jsonb_build_array(jsonb_build_object('codigo','AV_PANTALLA','padre',p_padre,'nota','Módulo sintético')),
  'familias',jsonb_build_array(
    jsonb_build_object('codigo',CASE WHEN p_padre='EMPRESAS' THEN 'DESIGN_SYSTEM' ELSE 'AV_FAMILIA' END,'dominio','CALIDAD','tipo','VISUAL','origen','NUEVA','descripcion','Uso de los valores aprobados del sistema de diseño'),
    '{"codigo":"AV_SIN_PERFIL","dominio":"CALIDAD","tipo":"VISUAL","origen":"NUEVA","descripcion":"Familia de prueba sin perfil aprobador"}'::jsonb),
  'autoridades','[{"codigo":"AV-DEC","tipo":"DECISION_DUENO","descripcion":"Autoridad sintética de la prueba"}]'::jsonb,
  'hechos','[{"codigo":"av_difiere","tipo_dato":"boolean","unidad":"ninguna","descripcion":"El valor visual difiere del aprobado"}]'::jsonb,
  'vocabulario',jsonb_build_array(
    jsonb_build_object('familia',CASE WHEN p_padre='EMPRESAS' THEN 'DESIGN_SYSTEM' ELSE 'AV_FAMILIA' END,'hecho','av_difiere','origen','CURADO'),
    '{"familia":"AV_SIN_PERFIL","hecho":"av_difiere","origen":"CURADO"}'::jsonb)) $f$;
CREATE FUNCTION pg_temp.proponer(p_negocio text, p_regla jsonb, p_cat jsonb DEFAULT NULL) RETURNS text LANGUAGE plpgsql AS $f$
DECLARE r jsonb;
BEGIN
 r := pg_temp.puerta(p_negocio, jsonb_strip_nulls(jsonb_build_object('catalogo',p_cat))||jsonb_build_object('op','proponer','regla',p_regla->>'codigo','expected_version',0,'expected_hash',NULL,'payload',p_regla));
 IF r#>>'{receipt,disposition}' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'AV proponer %', r; END IF;
 RETURN r#>>'{receipt,package_sha256}';
END $f$;
CREATE FUNCTION pg_temp.juzgar(p_negocio text, p_cod text, p_hash text, p_veredicto text DEFAULT 'PASS', p_extra jsonb DEFAULT '{}') RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE pts jsonb;
BEGIN
 EXECUTE format('SELECT jsonb_object_agg(codigo,''{"puntaje":1}''::jsonb) FROM %I.nucleo_rubrica WHERE estado=''ACTIVO''',p_negocio) INTO pts;
 RETURN pg_temp.puerta(p_negocio, jsonb_build_object('op','juzgar','regla',p_cod,'expected_version',1,'expected_hash',p_hash,'payload',
  jsonb_build_object('regla',p_cod,'hash_evaluado',p_hash,'veredicto',p_veredicto,'puntajes',pts,'juez','GPT','modo','CONTEXTO_ACTUAL',
   'revisor_es_productor',true,'llamadas_modelo',0,'evidencia_ref','pg17://sintetico')||p_extra));
END $f$;
DO $t$
DECLARE r jsonb; h text; n int; qp text := 'PERFIL-QUALITY-PACK';
BEGIN
 -- Regla visual propia de una pantalla: clase PANTALLA en el portal Empresas.
 h := pg_temp.proponer('saly',pg_temp.regla('AV_VISUAL','DESIGN_SYSTEM','AV_PANTALLA','PANTALLA'),pg_temp.catalogo('EMPRESAS'));
 PERFORM pg_temp.ver('saly acepta clase PANTALLA en EMPRESAS',true,NULL);
 PERFORM pg_temp.proponer('saly',pg_temp.regla('AV_COMUN','DESIGN_SYSTEM','EMPRESAS','TRANSVERSAL'));
 PERFORM pg_temp.ver('saly acepta la regla transversal del portal',true,NULL);
 r := pg_temp.juzgar('saly','AV_VISUAL',h);
 PERFORM pg_temp.ver('PASS sin perfil se guarda y avisa',r#>>'{receipt,disposition}'='JUICIO_REGISTRADO' AND r#>>'{result,aviso,code}'='PERFIL_APROBACION_FALTANTE'
  AND r#>'{result,aviso,perfiles}'=jsonb_build_array(qp) AND r#>>'{result,aviso,familia}'='DESIGN_SYSTEM' AND r#>>'{result,juicio_id}' IS NOT NULL,r);
 r := pg_temp.juzgar('saly','AV_VISUAL',h,'DEVOLVER');
 PERFORM pg_temp.ver('DEVOLVER no avisa',r#>>'{receipt,disposition}'='JUICIO_REGISTRADO' AND NOT (r->'result') ? 'aviso',r);
 -- Aprobación real de Quality Pack: sin aviso, y la regla se publica.
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest,created_by_execution_id)
  VALUES('EXEC-AV-QP','EJECUCION_PERFIL_LF','PROFILE',qp,'COMPLETED','{"business":"SALY"}','EXEC-AV-QP');
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload,created_by_execution_id) VALUES
  ('EXEC-AV-QP',50,'execute_profile','STEP_PASS_WITH_EVIDENCE',jsonb_build_object('profile_output',jsonb_build_object('verdict','PASS_TO_COMPOSER',
    'remaining_risks',jsonb_build_array('nucleo://saly/AV_VISUAL@1?paquete='||h||'&dictamen=APROBAR'))),'EXEC-AV-QP'),
  ('EXEC-AV-QP',70,'semantic_judge','STEP_PASS_WITH_EVIDENCE','{}','EXEC-AV-QP');
 r := pg_temp.juzgar('saly','AV_VISUAL',h,'PASS',jsonb_build_object('aprobacion_perfil',jsonb_build_object('perfil',qp,'ejecucion','EXEC-AV-QP')));
 PERFORM pg_temp.ver('PASS con perfil no avisa',r#>>'{receipt,disposition}'='JUICIO_REGISTRADO' AND NOT (r->'result') ? 'aviso',r);
 r := pg_temp.puerta('saly',jsonb_build_object('op','promover','regla','AV_VISUAL','expected_version',1,'expected_hash',h,'payload','{}'::jsonb));
 PERFORM pg_temp.ver('regla visual aprobada por Quality Pack se publica',(SELECT estado='PUBLICADA' FROM saly.nucleo_regla_versiones WHERE regla='AV_VISUAL' AND version=1),r);
 -- Si la propuso el perfil de la familia, el aviso nombra al suplente y no al proponente.
 PERFORM set_config('av.h',pg_temp.proponer('saly',pg_temp.regla('AV_SEG','DESIGN_SYSTEM','EMPRESAS','TRANSVERSAL',qp)),true);
 r := pg_temp.juzgar('saly','AV_SEG',current_setting('av.h'));
 PERFORM pg_temp.ver('no nombra al perfil que propuso',r#>'{result,aviso,perfiles}'='[]'::jsonb,r);
 PERFORM set_config('av.h',pg_temp.proponer('saly',pg_temp.regla('AV_NADIE','AV_SIN_PERFIL','EMPRESAS','TRANSVERSAL')),true);
 r := pg_temp.juzgar('saly','AV_NADIE',current_setting('av.h'));
 PERFORM pg_temp.ver('familia sin aprobador lo dice',r#>'{result,aviso,perfiles}'='[]'::jsonb AND r#>>'{result,aviso,action}' LIKE '%PERFILES_APROBADORES%',r);
 -- LF: el perfil no es obligatorio, sin aviso. Al activarlo, avisa igual que SALY.
 h := pg_temp.proponer('lf_ops',pg_temp.regla('AV_LF','AV_FAMILIA','B2B','PANTALLA'),pg_temp.catalogo('B2B'));
 r := pg_temp.juzgar('lf_ops','AV_LF',h);
 PERFORM pg_temp.ver('LF no avisa mientras no es obligatorio',r#>>'{receipt,disposition}'='JUICIO_REGISTRADO' AND NOT (r->'result') ? 'aviso',r);
 UPDATE public.lf_global_config SET config_value='true' WHERE scope='NUCLEO_EVAL' AND config_key='PERFIL_OBLIGATORIO';
 r := pg_temp.juzgar('lf_ops','AV_LF',h);
 PERFORM pg_temp.ver('LF avisa si se vuelve obligatorio',r#>>'{result,aviso,code}'='PERFIL_APROBACION_FALTANTE',r);
 SELECT count(*) INTO n FROM jsonb_object_keys(saly.nucleo_param_valor_v1('NUCLEO_EVAL.PERFILES_APROBADORES')::jsonb->'familias');
 PERFORM pg_temp.ver('solo se agrega una familia',n=(SELECT count(*)+1 FROM jsonb_object_keys((SELECT config_value::jsonb->'familias' FROM saly.config_global
  WHERE scope='NUCLEO_EVAL' AND config_key='PERFILES_APROBADORES' ORDER BY valid_from DESC OFFSET 1 LIMIT 1))),to_jsonb(n));
END $t$;
ROLLBACK;
