-- Vía para anotar lo programado: la puerta gobernada completa, un negocio por corrida (@SCHEMA@). Todo se revierte.
BEGIN;
SELECT @SCHEMA@.nucleo_autotest_datos_v1();
CREATE FUNCTION pg_temp.publicar(p_tipo text, p_desc text, p_cod text DEFAULT 'ZZT-PR-1', p_modo text DEFAULT 'HEREDA') RETURNS void LANGUAGE plpgsql AS $f$
DECLARE r jsonb; e jsonb; base jsonb;
BEGIN
 base := jsonb_build_object('tipo',p_tipo,'codigo',p_cod,'clave',lower(replace(p_cod,'-','_')),'titulo','Bloqueo por reenvíos de OTP','descripcion',p_desc,
  'familia','ZZT_FAM','naturaleza','CONDUCTA','autoridad','ZZT-Q','dueno','LF_GOVERNANCE','alcance','ZZT-AMB','modo',p_modo,'clase','PANTALLA',
  'efecto','BLOQUEAR','impacto','IMPLEMENTAR','plazo_dias',10,'origen',jsonb_build_object('tipo','CHAT','ref','prueba-programado','solicitante','autotest'),
  'condicion',jsonb_build_object('op','>=','izq',jsonb_build_object('hecho','zzt_intentos'),'der',jsonb_build_object('param','ZZT.MAX_INTENTOS')),
  'pruebas',jsonb_build_array(
   jsonb_build_object('casuistica','EN_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
   jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false),
   jsonb_build_object('casuistica','SOBRE_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',1)),'esperado',true)));
 -- plataforma exige además un código de resultado catalogado.
 IF '@SCHEMA@'='plataforma' THEN base := base||jsonb_build_object('codigo_resultado',(SELECT min(codigo) FROM @SCHEMA@.nucleo_errores)); END IF;
 r := @SCHEMA@.nucleo_regla_proponer_v1(base);
 IF r->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'PG_FIXTURE %', r; END IF;
 e := @SCHEMA@.nucleo_regla_evaluar_v1(p_cod,false);
 PERFORM @SCHEMA@.nucleo_juicio_registrar_v1(jsonb_build_object('regla',p_cod,'hash_evaluado',e->>'hash_paquete','veredicto','PASS','juez','AUTOTEST',
  'modo','CONTEXTO_ACTUAL','revisor_es_productor',true,'llamadas_modelo',0,'evidencia_ref','prueba programado',
  'puntajes',(SELECT jsonb_object_agg(codigo,jsonb_build_object('puntaje',1)) FROM @SCHEMA@.nucleo_rubrica WHERE estado='ACTIVO')));
 e := @SCHEMA@.nucleo_regla_promover_v1(p_cod);
 IF e->>'resultado' IS DISTINCT FROM 'PROMOVIDA_AUTO' THEN RAISE EXCEPTION 'PG_FIXTURE % %', r, e; END IF;
END $f$;
CREATE FUNCTION pg_temp.ver(p_caso text, p_espera text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE t text;
BEGIN
 SELECT string_agg(concat_ws('|',coalesce(version_en_uso::text,'-'),coalesce(version_vigente::text,'-'),situacion,coalesce(plazo,'-')),' + ') INTO t
  FROM @SCHEMA@.nucleo_cola_trabajo_v2('ZZT-MOD-1','ZZT-PR-1');
 IF coalesce(t,'nada') IS DISTINCT FROM p_espera THEN RAISE EXCEPTION 'PV_FALLA % esperaba % y obtuvo %',p_caso,p_espera,coalesce(t,'nada'); END IF;
 RAISE NOTICE 'PV_OK @SCHEMA@ %: %',p_caso,coalesce(t,'nada');
END $f$;
CREATE TEMP SEQUENCE pv_token;
CREATE FUNCTION pg_temp.puerta(p_token text, VARIADIC p_items jsonb[]) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT public.lf_nucleo_rule_governed_v1(q,q::text,encode(sha256(convert_to(q::text,'UTF8')),'hex'),
   current_setting('lf.r_p2_'||coalesce(p_token,'extra'||nextval('pv_token'))))
  FROM (SELECT jsonb_build_object('schema_version','LF_NUCLEO_RULE_REQUEST_V1','negocio','@SCHEMA@','reglas',to_jsonb(p_items)) q) s $f$;
CREATE FUNCTION pg_temp.hecho(p_version int, p_evento text, p_ref text, p_hace interval, p_mas jsonb DEFAULT '{}', p_hash text DEFAULT NULL) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('op','implementacion_registrar','regla','ZZT-PR-1','expected_version',p_version,
  'expected_hash',coalesce(p_hash,@SCHEMA@.nucleo_hash_paquete_v1('ZZT-PR-1',p_version),repeat('0',64)),
  'payload',jsonb_build_object('nodos',jsonb_build_array('ZZT-MOD-1'),'evento',p_evento,'entorno','PRODUCCION','revision',repeat('a',40),
   'evidencia_ref',p_ref,'ocurrido_en',to_char(now()-p_hace,'YYYY-MM-DD"T"HH24:MI:SSOF'))||p_mas) $f$;
-- Rechazo con acción, con los códigos exactos y sin guardar nada.
CREATE FUNCTION pg_temp.rechaza(p_caso text, p_codigos text, p_item jsonb) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE r jsonb; antes bigint; ahora bigint; c text;
BEGIN
 SELECT count(*) INTO antes FROM @SCHEMA@.nucleo_implementaciones;
 r := pg_temp.puerta(NULL,p_item);
 SELECT count(*) INTO ahora FROM @SCHEMA@.nucleo_implementaciones;
 SELECT string_agg(DISTINCT x->>'code',',' ORDER BY x->>'code') INTO c FROM jsonb_array_elements(r#>'{results,0,result,validation_report,failures}') x;
 c := coalesce(c, r#>>'{results,0,result,code}');
 IF r#>>'{results,0,receipt,disposition}' IS DISTINCT FROM 'RECHAZADA' OR r#>>'{results,0,result,action}' IS NULL OR c IS DISTINCT FROM p_codigos OR antes<>ahora THEN
  RAISE EXCEPTION 'PV_FALLA % esperaba %: %',p_caso,p_codigos,r; END IF;
 RAISE NOTICE 'PV_OK @SCHEMA@ %: %',p_caso,c;
END $f$;
DO $t$
DECLARE r jsonb; una jsonb; n bigint; m bigint; quien text;
BEGIN
 PERFORM pg_temp.publicar('NUEVA','Bloquea el reenvío de OTP al alcanzar el máximo de reenvíos configurado');
 una := pg_temp.hecho(1,'PROGRAMADA','despliegue 1','5 hours');
 r := pg_temp.puerta('valid',una);
 IF r#>>'{results,0,receipt,disposition}' IS DISTINCT FROM 'REGISTRADA' OR r#>>'{results,0,receipt,version}' IS DISTINCT FROM '1'
  OR r#>>'{results,0,result,nuevas}' IS DISTINCT FROM '1' OR r#>>'{results,0,receipt,package_sha256}' IS DISTINCT FROM una->>'expected_hash' THEN RAISE EXCEPTION 'PV_FALLA 01 %',r; END IF;
 PERFORM pg_temp.ver('01 el despliegue deja la regla al día','1|1|AL_DIA|-');
 r := pg_temp.puerta('valid',una);
 SELECT count(*) INTO n FROM @SCHEMA@.nucleo_implementaciones;
 IF r->>'replayed' IS DISTINCT FROM 'true' OR n<>1 THEN RAISE EXCEPTION 'PV_FALLA 02 % %',n,r; END IF;
 RAISE NOTICE 'PV_OK @SCHEMA@ 02 repetir el mismo aviso devuelve el mismo recibo';
 r := pg_temp.puerta(NULL,una);
 SELECT count(*) INTO n FROM @SCHEMA@.nucleo_implementaciones;
 IF r#>>'{results,0,result,nuevas}' IS DISTINCT FROM '0' OR r#>>'{results,0,result,repetidas}' IS DISTINCT FROM '1' OR n<>1 THEN RAISE EXCEPTION 'PV_FALLA 03 % %',n,r; END IF;
 RAISE NOTICE 'PV_OK @SCHEMA@ 03 otro aviso con el mismo hecho no duplica';
 PERFORM pg_temp.publicar('CAMBIO','Bloquea el reenvío de OTP y muestra el tiempo de espera al alcanzar el máximo');
 PERFORM pg_temp.puerta(NULL,pg_temp.hecho(2,'PROGRAMADA','despliegue 2','3 hours'));
 PERFORM pg_temp.ver('04 la versión nueva queda al día','2|2|AL_DIA|-');
 r := pg_temp.puerta(NULL,pg_temp.hecho(1,'VUELTA_ATRAS','despliegue 3','2 hours'));
 IF r#>>'{results,0,receipt,version}' IS DISTINCT FROM '1' THEN RAISE EXCEPTION 'PV_FALLA 05 %',r; END IF;
 PERFORM pg_temp.ver('05 una vuelta atrás deja en uso la anterior','1|2|DESACTUALIZADA|EN_PLAZO');
 PERFORM pg_temp.rechaza('06 huella de otro texto','NUCLEO_REQUEST_PIN_STALE',pg_temp.hecho(2,'PROGRAMADA','despliegue 4','1 hour','{}',repeat('b',64)));
 PERFORM pg_temp.rechaza('07 versión que no existe','NUCLEO_REQUEST_PIN_STALE',pg_temp.hecho(9,'PROGRAMADA','despliegue 4','1 hour'));
 PERFORM pg_temp.rechaza('08 todos los motivos juntos','IMPLEMENTACION_EVENTO,IMPLEMENTACION_LUGAR,IMPLEMENTACION_REVISION',
  pg_temp.hecho(2,'LISTA','despliegue 4','1 hour','{"nodos":["ZZT-NO-EXISTE"],"revision":"abc"}'));
 PERFORM pg_temp.rechaza('09 campo que no corresponde','NUCLEO_REQUEST_SCHEMA_INVALID',pg_temp.hecho(2,'PROGRAMADA','despliegue 4','1 hour','{"aprobado":true}'));
 PERFORM pg_temp.rechaza('10 lugares que no son lista','NUCLEO_REQUEST_SCHEMA_INVALID',pg_temp.hecho(2,'PROGRAMADA','despliegue 4','1 hour','{"nodos":"ZZT-MOD-1"}'));
 SELECT count(*) INTO n FROM @SCHEMA@.nucleo_implementaciones;
 r := pg_temp.puerta('wrong_owner',pg_temp.hecho(2,'PROGRAMADA','despliegue 5','1 hour'));
 una := pg_temp.puerta('expired',pg_temp.hecho(2,'PROGRAMADA','despliegue 5','1 hour'));
 SELECT count(*) INTO m FROM @SCHEMA@.nucleo_implementaciones;
 IF r->>'outcome' IS DISTINCT FROM 'BLOCKED' OR una->>'outcome' IS DISTINCT FROM 'BLOCKED' OR n<>m THEN RAISE EXCEPTION 'PV_FALLA 11 % %',r,una; END IF;
 RAISE NOTICE 'PV_OK @SCHEMA@ 11 otra identidad o un permiso vencido no anotan';
 SELECT string_agg(a.grantee::regrole::text,',') INTO quien FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
  WHERE p.oid='@SCHEMA@.nucleo_implementacion_registrar_v1(text,integer,jsonb)'::regprocedure AND a.grantee<>p.proowner;
 IF quien IS NOT NULL OR has_function_privilege('anon','public.lf_nucleo_rule_governed_v1(jsonb,text,text,text)','EXECUTE')
  OR has_function_privilege('authenticated','public.lf_nucleo_rule_governed_v1(jsonb,text,text,text)','EXECUTE') THEN RAISE EXCEPTION 'PV_FALLA 12 %',quien; END IF;
 RAISE NOTICE 'PV_OK @SCHEMA@ 12 nadie anota sin pasar por la puerta';
END $t$;
ROLLBACK;
