-- Filas sintéticas en la base PG17 desechable. Sin Issue ni Edge. Cada caso corre igual en saly y en lf_ops.
BEGIN;
CREATE TABLE IF NOT EXISTS public.lf_operation_execution(execution_id text PRIMARY KEY,operation_code text NOT NULL,target_type text NOT NULL,target_code text NOT NULL,
 status text NOT NULL,manifest jsonb NOT NULL,created_by_execution_id text NOT NULL);
CREATE TABLE IF NOT EXISTS public.lf_operation_execution_steps(execution_id text NOT NULL REFERENCES public.lf_operation_execution,step_order integer NOT NULL,step_id text NOT NULL,
 status text NOT NULL,evidence_payload jsonb NOT NULL,created_by_execution_id text NOT NULL,PRIMARY KEY(execution_id,step_order));
-- La cadena completa ya trae estas tablas sin esta columna.
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS created_by_execution_id text;
ALTER TABLE public.lf_operation_execution_steps ADD COLUMN IF NOT EXISTS created_by_execution_id text;
CREATE TEMP SEQUENCE mo_token;
CREATE FUNCTION pg_temp.puerta(p_negocio text, VARIADIC p_items jsonb[]) RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE q jsonb := jsonb_build_object('schema_version','LF_NUCLEO_RULE_REQUEST_V1','negocio',p_negocio,'reglas',to_jsonb(p_items)); r jsonb;
BEGIN
 r := public.lf_nucleo_rule_governed_v1(q,q::text,encode(sha256(convert_to(q::text,'UTF8')),'hex'),current_setting('lf.r_p2_extra'||nextval('mo_token')));
 IF r->'results' IS NULL THEN RAISE EXCEPTION 'MO puerta %', r; END IF;
 RETURN r->'results';
END $f$;
CREATE FUNCTION pg_temp.ficha(p_objeto text, p_mas jsonb DEFAULT '{}') RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('nombre','Módulo '||p_objeto,'proposito','Propósito de prueba','resultado_medible','{"situacion":"PROPUESTA","medida":"Casos cerrados"}'::jsonb,
  'responsable_funcional','{"situacion":"PENDIENTE"}'::jsonb,'actores','["Persona"]'::jsonb,'objeto_propio',jsonb_build_array(p_objeto),'hace','["Guardar"]'::jsonb,
  'no_hace','["Pagar"]'::jsonb,'vacios','[]'::jsonb,'fuentes','[{"tipo":"DECISION","ref":"DEC-1"}]'::jsonb,'externos','{"PERSONA":"Persona"}'::jsonb)||p_mas $f$;
CREATE FUNCTION pg_temp.contrato(p_codigo text, p_entrega text, p_recibe text) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('codigo',p_codigo,'entrega',p_entrega,'recibe',p_recibe,'que','Dato de prueba','si_falla','Se detiene','fuentes','[]'::jsonb) $f$;
CREATE FUNCTION pg_temp.propone(p_modulo text, p_version int, p_hash text, p_ficha jsonb, p_contratos jsonb DEFAULT '[]', p_nodos jsonb DEFAULT '[]') RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('op','modulo_proponer','regla',p_modulo,'expected_version',p_version,'expected_hash',p_hash,
  'payload',jsonb_build_object('proponente','PERFIL-PRODUCT-DIRECTOR','ficha',p_ficha,'contratos',p_contratos,'nodos',p_nodos)) $f$;
CREATE FUNCTION pg_temp.aprueba(p_modulo text, p_version int, p_hash text, p_perfil text, p_ejecucion text) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('op','modulo_aprobar','regla',p_modulo,'expected_version',p_version,'expected_hash',p_hash,
  'payload',jsonb_build_object('perfil',p_perfil,'ejecucion',p_ejecucion)) $f$;
CREATE FUNCTION pg_temp.ejecucion(p_id text, p_perfil text, p_refs jsonb, p_negocio text, p_status text DEFAULT 'COMPLETED') RETURNS text LANGUAGE plpgsql AS $f$
BEGIN
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest,created_by_execution_id)
 VALUES(p_id,'EJECUCION_PERFIL_LF','PROFILE',p_perfil,p_status,jsonb_build_object('business',p_negocio),p_id);
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload,created_by_execution_id) VALUES
 (p_id,50,'execute_profile','STEP_PASS_WITH_EVIDENCE',jsonb_build_object('profile_output',jsonb_build_object('remaining_risks',p_refs)),p_id),
 (p_id,70,'semantic_judge','STEP_PASS_WITH_EVIDENCE','{}',p_id);
 RETURN p_id;
END $f$;
-- Espera el rechazo de la primera fila con esos códigos exactos.
CREATE FUNCTION pg_temp.rechaza(p_caso text, p_codigos text, p_r jsonb) RETURNS void LANGUAGE plpgsql AS $f$
BEGIN
 IF p_r#>>'{0,receipt,disposition}' IS DISTINCT FROM 'RECHAZADA' OR p_r#>>'{0,result,action}' IS NULL
  OR (SELECT string_agg(DISTINCT x->>'code',',' ORDER BY x->>'code') FROM jsonb_array_elements(p_r#>'{0,result,validation_report,failures}') x) IS DISTINCT FROM p_codigos THEN
  RAISE EXCEPTION 'MO % esperaba %: %', p_caso, p_codigos, p_r; END IF;
 RAISE NOTICE 'MO OK % -> %', p_caso, p_codigos;
END $f$;
CREATE FUNCTION pg_temp.foto(p_esquema text) RETURNS text LANGUAGE plpgsql AS $f$
DECLARE r text;
BEGIN
 EXECUTE format('SELECT md5(concat((SELECT jsonb_agg(n ORDER BY codigo) FROM %1$I.nucleo_nodos n),(SELECT jsonb_agg(v ORDER BY modulo,version) FROM %1$I.nucleo_modulo_versiones v),(SELECT jsonb_agg(c ORDER BY modulo,version,codigo) FROM %1$I.nucleo_modulo_contratos c)))',p_esquema) INTO r;
 RETURN r;
END $f$;

DO $mo$
DECLARE
 e text; neg text; r jsonb; h1 text; h2 text; h3 text; antes text; otro text; m jsonb; n int;
 qp text := 'PERFIL-QUALITY-PACK'; pd text := 'PERFIL-PRODUCT-DIRECTOR'; dic text; codigo_regla text;
 nodos jsonb := '[{"codigo":"MO_UNO","padre":"MO_AMBITO","nivel":"MODULO","nota":"Uno"},{"codigo":"MO_DOS","padre":"MO_AMBITO","nivel":"MODULO","nota":"Dos"},{"codigo":"MO_PARTE","padre":"MO_AMBITO","nivel":"MODULO","nota":"Parte"},{"codigo":"MO_PENDIENTE","padre":"MO_AMBITO","nivel":"MODULO","nota":"Sin definir"},{"codigo":"MO_AMBITO","padre":"GLOBAL","nivel":"AMBITO","nota":"Ámbito de prueba"}]';
BEGIN
 FOREACH e IN ARRAY ARRAY['saly','lf_ops'] LOOP
  neg := CASE e WHEN 'saly' THEN 'SALY' ELSE 'LF' END;
  otro := pg_temp.foto(CASE e WHEN 'saly' THEN 'lf_ops' ELSE 'saly' END);
  EXECUTE format('SELECT codigo FROM %I.nucleo_reglas ORDER BY codigo LIMIT 1',e) INTO codigo_regla;

  -- 1. Un módulo que no existía entra completo solo con datos: ámbito, nodos, ficha y contratos.
  r := pg_temp.puerta(e, pg_temp.propone('MO_UNO',0,NULL,
     pg_temp.ficha('Cosa uno',jsonb_build_object('agrupa','["MO_PARTE"]'::jsonb,'fuentes',CASE WHEN codigo_regla IS NULL THEN '[]'::jsonb ELSE jsonb_build_array(jsonb_build_object('tipo','REGLA','ref',codigo_regla)) END)),
     jsonb_build_array(pg_temp.contrato('MO-1','MO_UNO','MO_DOS'),pg_temp.contrato('MO-2','PERSONA','MO_UNO')),nodos),
   pg_temp.propone('MO_DOS',0,NULL,pg_temp.ficha('Cosa dos')));
  h1 := r#>>'{0,receipt,package_sha256}'; h2 := r#>>'{1,receipt,package_sha256}';
  IF r#>>'{0,receipt,disposition}' IS DISTINCT FROM 'CANDIDATA' OR r#>>'{1,receipt,disposition}' IS DISTINCT FROM 'CANDIDATA' OR r#>>'{0,receipt,version}' IS DISTINCT FROM '1' THEN RAISE EXCEPTION 'MO alta %', r; END IF;
  EXECUTE format('SELECT jsonb_object_agg(modulo,to_jsonb(v)) FROM %I.nucleo_modulo_mapa_v1 v WHERE modulo LIKE ''MO\_%%''',e) INTO m;
  IF m#>>'{MO_UNO,estado}'<>'CANDIDATA' OR m#>>'{MO_PARTE,estado}'<>'AGRUPADO' OR m#>>'{MO_PARTE,agrupado_en}'<>'MO_UNO'
   OR m#>>'{MO_DOS,recibe,0,codigo}'<>'MO-1' OR m#>>'{MO_UNO,entrega,0,recibe}'<>'MO_DOS' OR m#>>'{MO_UNO,recibe,0,entrega}'<>'PERSONA'
   OR (codigo_regla IS NOT NULL AND m#>>'{MO_UNO,fuentes,0,estado}' IS NULL) THEN RAISE EXCEPTION 'MO mapa %', m; END IF;
  EXECUTE format('SELECT count(*) FROM %I.nucleo_modulo_mapa_v1 WHERE estado=''SIN_FICHA''',e) INTO n;
  IF n = 0 THEN RAISE EXCEPTION 'MO módulos sin ficha no aparecen como pendientes'; END IF;
  RAISE NOTICE 'MO OK % alta de módulos nuevos solo con datos; % módulos siguen pendientes', neg, n;

  -- 2. Rechazos: todos los fallos juntos y nada guardado, ni siquiera los nodos.
  antes := pg_temp.foto(e);
  PERFORM pg_temp.rechaza('ficha vacía','MODULO_CAMPO_VACIO,MODULO_SIN_NODO',pg_temp.puerta(e,pg_temp.propone('MO_NADA',0,NULL,'{}')));
  PERFORM pg_temp.rechaza('varios fallos y nodo nuevo','MODULO_AGRUPA_INVALIDO,MODULO_CONTRAPARTE_INEXISTENTE,MODULO_CONTRATO_LO_GUARDA_QUIEN_ENTREGA,MODULO_CONTRATO_REPETIDO,MODULO_FUENTE_INVALIDA,MODULO_OBJETO_CON_OTRO_DUENO,MODULO_REGLA_INEXISTENTE',
   pg_temp.puerta(e,pg_temp.propone('MO_TRES',0,NULL,pg_temp.ficha(' cosa UNO ','{"agrupa":["MO_UNO"],"fuentes":[{"tipo":"REGLA","ref":"NO-EXISTE"},{"tipo":"X","ref":""}]}'),
    jsonb_build_array(pg_temp.contrato('MO-1','MO_TRES','NO_EXISTE'),pg_temp.contrato('MO-3','MO_UNO','MO_TRES')),'[{"codigo":"MO_TRES","padre":"MO_AMBITO","nivel":"MODULO","nota":"Tres"}]')));
  PERFORM pg_temp.rechaza('contrato ajeno e incompleto','MODULO_CONTRATO_INVALIDO',pg_temp.puerta(e,pg_temp.propone('MO_DOS',1,h2,pg_temp.ficha('Cosa dos'),jsonb_build_array(pg_temp.contrato('MO-4','MO_UNO','PERSONA'),pg_temp.contrato('MO-5','MO_DOS','MO_DOS')))));
  r := pg_temp.puerta(e,pg_temp.propone('MO_DOS',0,NULL,pg_temp.ficha('Cosa dos')));
  IF r#>>'{0,result,code}' IS DISTINCT FROM 'NUCLEO_REQUEST_PIN_STALE' THEN RAISE EXCEPTION 'MO versión vieja %', r; END IF;
  r := pg_temp.puerta(e,jsonb_set(pg_temp.propone('MO_DOS',1,h2,pg_temp.ficha('Cosa dos')),'{payload,extra}','1'));
  IF r#>>'{0,receipt,disposition}' IS DISTINCT FROM 'RECHAZADA' THEN RAISE EXCEPTION 'MO campo de más %', r; END IF;
  IF pg_temp.foto(e) <> antes THEN RAISE EXCEPTION 'MO un rechazo dejó datos'; END IF;

  -- 3. Solo publica con el dictamen exacto de un perfil autorizado distinto del que propuso.
  dic := 'nucleo://'||lower(neg)||'/modulo/MO_UNO@1?paquete='||h1||'&dictamen=';
  PERFORM pg_temp.ejecucion('EXEC-MO-OK-'||neg,qp,jsonb_build_array('Riesgo',dic||'APROBAR'),neg);
  PERFORM pg_temp.rechaza('ejecución inventada','PERFIL_EJECUCION_INEXISTENTE',pg_temp.puerta(e,pg_temp.aprueba('MO_UNO',1,h1,qp,'EXEC-MO-NO')));
  PERFORM pg_temp.rechaza('perfil no autorizado','PERFIL_EJECUCION_AJENA,PERFIL_NO_AUTORIZADO',pg_temp.puerta(e,pg_temp.aprueba('MO_UNO',1,h1,'PERFIL-UX-LF','EXEC-MO-OK-'||neg)));
  PERFORM pg_temp.rechaza('el mismo perfil que propuso','PERFIL_EJECUCION_AJENA,PERFIL_ES_PROPONENTE',pg_temp.puerta(e,pg_temp.aprueba('MO_UNO',1,h1,pd,'EXEC-MO-OK-'||neg)));
  PERFORM pg_temp.rechaza('otro negocio y sin terminar','PERFIL_EJECUCION_INCOMPLETA,PERFIL_EJECUCION_OTRO_NEGOCIO',pg_temp.puerta(e,pg_temp.aprueba('MO_UNO',1,h1,qp,pg_temp.ejecucion('EXEC-MO-X-'||neg,qp,jsonb_build_array(dic||'APROBAR'),'OTRO','IN_PROGRESS'))));
  PERFORM pg_temp.rechaza('perfil que lo devolvió','PERFIL_SIN_DICTAMEN',pg_temp.puerta(e,pg_temp.aprueba('MO_UNO',1,h1,qp,pg_temp.ejecucion('EXEC-MO-D-'||neg,qp,jsonb_build_array(dic||'APROBAR',dic||'DEVOLVER'),neg))));
  IF pg_temp.foto(e) <> antes THEN RAISE EXCEPTION 'MO una aprobación inválida dejó datos'; END IF;
  r := pg_temp.puerta(e,pg_temp.aprueba('MO_UNO',1,h1,qp,'EXEC-MO-OK-'||neg));
  IF r#>>'{0,receipt,disposition}' IS DISTINCT FROM 'PUBLICADA' OR r#>>'{0,receipt,package_sha256}' IS DISTINCT FROM h1 THEN RAISE EXCEPTION 'MO publicar %', r; END IF;
  PERFORM pg_temp.rechaza('publicar dos veces','MODULO_YA_PUBLICADO',pg_temp.puerta(e,pg_temp.aprueba('MO_UNO',1,h1,qp,'EXEC-MO-OK-'||neg)));

  -- 4. Una versión nueva no reemplaza a la publicada hasta su propia aprobación; la anterior queda guardada.
  r := pg_temp.puerta(e,pg_temp.propone('MO_UNO',1,h1,pg_temp.ficha('Cosa uno','{"proposito":"Otro"}')));
  h3 := r#>>'{0,receipt,package_sha256}';
  EXECUTE format('SELECT version FROM %I.nucleo_modulo_mapa_v1 WHERE modulo=''MO_UNO''',e) INTO n;
  IF n <> 1 OR h3 IS NULL OR h3 = h1 THEN RAISE EXCEPTION 'MO versión nueva % %', n, r; END IF;
  PERFORM pg_temp.rechaza('aprobación de la versión anterior','PERFIL_SIN_DICTAMEN',pg_temp.puerta(e,pg_temp.aprueba('MO_UNO',2,h3,qp,'EXEC-MO-OK-'||neg)));
  r := pg_temp.puerta(e,pg_temp.aprueba('MO_UNO',2,h3,qp,pg_temp.ejecucion('EXEC-MO-2-'||neg,qp,jsonb_build_array('nucleo://'||lower(neg)||'/modulo/MO_UNO@2?paquete='||h3||'&dictamen=APROBAR'),neg)));
  EXECUTE format('SELECT count(*) FROM %I.nucleo_modulo_versiones WHERE modulo=''MO_UNO'' AND (version=1 AND vigente_hasta IS NOT NULL OR version=2 AND vigente_hasta IS NULL AND estado=''PUBLICADA'')',e) INTO n;
  IF n <> 2 THEN RAISE EXCEPTION 'MO reemplazo %', r; END IF;

  -- 5. Lo guardado no se cambia por fuera de la ruta.
  FOREACH codigo_regla IN ARRAY ARRAY['UPDATE %I.nucleo_modulo_versiones SET ficha=''{}'' WHERE modulo=''MO_DOS''','DELETE FROM %I.nucleo_modulo_contratos WHERE modulo=''MO_UNO''',
    'UPDATE %I.nucleo_modulo_contratos SET que=''x'' WHERE modulo=''MO_UNO''','INSERT INTO %I.nucleo_modulo_contratos VALUES(''MO_DOS'',1,''MO-9'',''MO_DOS'',''MO_UNO'',''x'',''x'',''[]'')'] LOOP
   BEGIN EXECUTE format(codigo_regla,e); RAISE EXCEPTION 'MO % se pudo cambiar', codigo_regla;
   EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT LIKE 'NUCLEO_MODULO_INMUTABLE%' THEN RAISE; END IF; END;
  END LOOP;
  IF pg_temp.foto(CASE e WHEN 'saly' THEN 'lf_ops' ELSE 'saly' END) <> otro THEN RAISE EXCEPTION 'MO un negocio cambió al otro'; END IF;
  RAISE NOTICE 'MO OK % completo', neg;
 END LOOP;
 PERFORM pg_temp.rechaza('plataforma no tiene módulos de negocio','NUCLEO_BUSINESS_INVALID',pg_temp.puerta('plataforma',pg_temp.propone('MO_UNO',0,NULL,pg_temp.ficha('Cosa uno'))));
 IF has_table_privilege('anon','saly.nucleo_modulo_versiones','SELECT') OR has_table_privilege('authenticated','lf_ops.nucleo_modulo_mapa_v1','SELECT') THEN RAISE EXCEPTION 'MO acceso de clientes'; END IF;
 RAISE NOTICE 'MO %', public.lf_nucleo_autotest_conjunto_v1();
 RAISE NOTICE 'MO PASS';
END $mo$;
ROLLBACK;
