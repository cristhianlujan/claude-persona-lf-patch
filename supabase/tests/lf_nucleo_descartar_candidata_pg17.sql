-- Descartar por Issue una candidata devuelta: la puerta gobernada completa, un negocio por corrida (@SCHEMA@). Todo se revierte.
BEGIN;
SELECT @SCHEMA@.nucleo_autotest_datos_v1();
CREATE FUNCTION pg_temp.ficha(p_tipo text, p_desc text, p_cod text DEFAULT 'ZZT-DS-1') RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('tipo',p_tipo,'codigo',p_cod,'clave',lower(replace(p_cod,'-','_')),'titulo','Bloqueo por reenvíos de OTP','descripcion',p_desc,
  'familia','ZZT_FAM','naturaleza','CONDUCTA','autoridad','ZZT-Q','dueno','LF_GOVERNANCE','alcance','ZZT-AMB','modo','HEREDA','clase','PANTALLA',
  'efecto','BLOQUEAR','impacto','IMPLEMENTAR','plazo_dias',10,'origen',jsonb_build_object('tipo','CHAT','ref','prueba-descartar','solicitante','autotest','proponente','AUTOTEST'),
  'condicion',jsonb_build_object('op','>=','izq',jsonb_build_object('hecho','zzt_intentos'),'der',jsonb_build_object('param','ZZT.MAX_INTENTOS')),
  'pruebas',jsonb_build_array(
   jsonb_build_object('casuistica','EN_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
   jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false),
   jsonb_build_object('casuistica','SOBRE_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',1)),'esperado',true)))
  -- plataforma exige además un código de resultado catalogado.
  || CASE WHEN '@SCHEMA@'='plataforma' THEN jsonb_build_object('codigo_resultado',(SELECT min(codigo) FROM @SCHEMA@.nucleo_errores)) ELSE '{}' END $f$;
CREATE FUNCTION pg_temp.juzgar(p_cod text, p_version int, p_veredicto text) RETURNS void LANGUAGE sql AS $f$
 SELECT @SCHEMA@.nucleo_juicio_registrar_v1(jsonb_build_object('regla',p_cod,'hash_evaluado',@SCHEMA@.nucleo_hash_paquete_v1(p_cod,p_version),
  'veredicto',p_veredicto,'juez','AUTOTEST','modo','CONTEXTO_ACTUAL','revisor_es_productor',true,'llamadas_modelo',0,'evidencia_ref','prueba descartar',
  'puntajes',(SELECT jsonb_object_agg(codigo,jsonb_build_object('puntaje',1)) FROM @SCHEMA@.nucleo_rubrica WHERE estado='ACTIVO'))) $f$;
CREATE TEMP SEQUENCE ds_token;
CREATE FUNCTION pg_temp.puerta(p_token text, VARIADIC p_items jsonb[]) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT public.lf_nucleo_rule_governed_v1(q,q::text,encode(sha256(convert_to(q::text,'UTF8')),'hex'),
   current_setting('lf.r_p2_'||coalesce(p_token,'extra'||nextval('ds_token'))))
  FROM (SELECT jsonb_build_object('schema_version','LF_NUCLEO_RULE_REQUEST_V1','negocio','@SCHEMA@','reglas',to_jsonb(p_items)) q) s $f$;
CREATE FUNCTION pg_temp.item(p_op text, p_version int, p_payload jsonb, p_cod text DEFAULT 'ZZT-DS-1', p_hash text DEFAULT NULL) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('op',p_op,'regla',p_cod,'expected_version',p_version,
  'expected_hash',coalesce(p_hash,@SCHEMA@.nucleo_hash_paquete_v1(p_cod,p_version),repeat('0',64)),'payload',p_payload) $f$;
CREATE FUNCTION pg_temp.estados(p_cod text DEFAULT 'ZZT-DS-1') RETURNS text LANGUAGE sql AS $f$
 SELECT (SELECT estado FROM @SCHEMA@.nucleo_reglas WHERE codigo=p_cod)||': '||string_agg(version||'='||estado||CASE WHEN vigente_hasta IS NULL THEN '' ELSE '(cerrada)' END,' ' ORDER BY version)
  FROM @SCHEMA@.nucleo_regla_versiones WHERE regla=p_cod $f$;
CREATE FUNCTION pg_temp.ver(p_caso text, p_ok boolean, p_dato text) RETURNS void LANGUAGE plpgsql AS $f$
BEGIN
 IF p_ok IS NOT TRUE THEN RAISE EXCEPTION 'DS_FALLA @SCHEMA@ %: %',p_caso,p_dato; END IF;
 RAISE NOTICE 'DS_OK @SCHEMA@ %: %',p_caso,p_dato;
END $f$;
DO $t$
DECLARE r jsonb; una jsonb; antes text; j jsonb; pago jsonb := '{"autoridad":"ZZT-Q","motivo":"Devuelta por el juicio de prueba"}';
BEGIN
 r := @SCHEMA@.nucleo_regla_proponer_v1(pg_temp.ficha('NUEVA','Bloquea el reenvío de OTP al alcanzar el máximo de reenvíos configurado'));
 PERFORM pg_temp.juzgar('ZZT-DS-1',1,'PASS');
 r := @SCHEMA@.nucleo_regla_promover_v1('ZZT-DS-1');
 IF r->>'resultado' IS DISTINCT FROM 'PROMOVIDA_AUTO' THEN RAISE EXCEPTION 'DS_FIXTURE %',r; END IF;
 r := @SCHEMA@.nucleo_regla_proponer_v1(pg_temp.ficha('CAMBIO','Bloquea el reenvío de OTP y muestra el tiempo de espera al alcanzar el máximo'));
 PERFORM pg_temp.juzgar('ZZT-DS-1',2,'DEVOLVER');
 SELECT to_jsonb(x) INTO STRICT j FROM @SCHEMA@.nucleo_juicios x WHERE regla='ZZT-DS-1' AND version=2;
 antes := pg_temp.estados();
 r := pg_temp.puerta(NULL,pg_temp.item('proponer',2,pg_temp.ficha('CAMBIO','Bloquea el reenvío de OTP, muestra la espera y ofrece otro canal')));
 PERFORM pg_temp.ver('01 sin descartar, el cambio se rechaza', r#>>'{results,0,receipt,disposition}'='RECHAZADA' AND r::text LIKE '%Ya hay una versión candidata abierta%' AND pg_temp.estados()=antes, antes);
 r := pg_temp.puerta(NULL,pg_temp.item('descartar',2,pago,'ZZT-DS-1',repeat('b',64)));
 PERFORM pg_temp.ver('02 huella de otro texto', r#>>'{results,0,result,code}'='NUCLEO_REQUEST_PIN_STALE' AND pg_temp.estados()=antes, r#>>'{results,0,result,code}');
 r := pg_temp.puerta(NULL,pg_temp.item('descartar',1,pago));
 PERFORM pg_temp.ver('03 la versión publicada no se descarta', r#>>'{results,0,result,code}'='NUCLEO_REQUEST_PIN_STALE' AND pg_temp.estados()=antes, r#>>'{results,0,result,code}');
 r := pg_temp.puerta(NULL,pg_temp.item('descartar',2,pago||'{"motivo":"corto"}'),pg_temp.item('descartar',2,pago||'{"aprobado":true}'));
 PERFORM pg_temp.ver('04 sin motivo o con un campo ajeno', r#>>'{results,0,result,code}'='NUCLEO_REQUEST_SCHEMA_INVALID' AND r#>>'{results,1,result,code}'='NUCLEO_REQUEST_SCHEMA_INVALID' AND pg_temp.estados()=antes, r#>>'{results,1,result,code}');
 r := pg_temp.puerta(NULL,pg_temp.item('descartar',2,pago||'{"autoridad":"ZZT-NO-EXISTE"}'));
 PERFORM pg_temp.ver('05 autoridad que no existe', r#>>'{results,0,result,code}'='NUCLEO_DESCARTE_AUTORIDAD_NO_VIGENTE' AND pg_temp.estados()=antes, r#>>'{results,0,result,code}');
 r := pg_temp.puerta('wrong_owner',pg_temp.item('descartar',2,pago));
 PERFORM pg_temp.ver('06 otra identidad no descarta', r->>'outcome'='BLOCKED' AND pg_temp.estados()=antes, r->>'code');
 -- El camino completo en un solo Issue: descartar la devuelta y proponer la corregida.
 una := pg_temp.item('descartar',2,pago);
 r := pg_temp.puerta('valid',una,pg_temp.item('proponer',2,pg_temp.ficha('CAMBIO','Bloquea el reenvío de OTP, muestra la espera y ofrece otro canal')));
 PERFORM pg_temp.ver('07 descartar y corregir en un solo Issue', r#>>'{results,0,receipt,disposition}'='DESCARTADA' AND r#>>'{results,0,receipt,version}'='2'
  AND r#>>'{results,0,receipt,package_sha256}'=una->>'expected_hash' AND r#>>'{results,1,receipt,disposition}'='CANDIDATA'
  AND pg_temp.estados()='VIGENTE: 1=PUBLICADA 2=DESCARTADA 3=CANDIDATA', pg_temp.estados()||' '||r::text);
 PERFORM pg_temp.ver('08 el juicio y las pruebas quedan', (SELECT to_jsonb(x)=j FROM @SCHEMA@.nucleo_juicios x WHERE regla='ZZT-DS-1' AND version=2)
  AND (SELECT count(*)=3 FROM @SCHEMA@.nucleo_regla_pruebas WHERE regla='ZZT-DS-1' AND version=2), j->>'veredicto');
 PERFORM pg_temp.ver('09 la auditoría guarda motivo y autoridad', (SELECT count(*)=1 FROM public.lf_eventos e WHERE e.entidad_codigo='ZZT-DS-1'
  AND e.payload#>>'{nucleo_receipt,op}'='descartar' AND e.payload#>>'{result,resultado}'='DESCARTADA'
  AND e.payload#>>'{result,motivo}'=pago->>'motivo' AND e.payload#>>'{result,autoridad}'='ZZT-Q'), pago->>'motivo');
 r := pg_temp.puerta('valid',una,pg_temp.item('proponer',2,pg_temp.ficha('CAMBIO','Bloquea el reenvío de OTP, muestra la espera y ofrece otro canal')));
 PERFORM pg_temp.ver('10 repetir el mismo Issue no descarta la nueva', r->>'replayed'='true' AND pg_temp.estados()='VIGENTE: 1=PUBLICADA 2=DESCARTADA 3=CANDIDATA', pg_temp.estados());
 -- Sin versión publicada, descartar retira la regla: para corregirla se usa REVISION.
 r := @SCHEMA@.nucleo_regla_proponer_v1(pg_temp.ficha('NUEVA','Bloquea el reenvío de OTP de una regla repetida','ZZT-DS-2')||'{"clave":"zzt_ds_repetida"}');
 IF r->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'DS_FIXTURE_2 %',r; END IF;
 r := pg_temp.puerta(NULL,pg_temp.item('descartar',1,pago,'ZZT-DS-2'));
 PERFORM pg_temp.ver('11 si nunca se publicó, la regla queda retirada', r#>>'{results,0,receipt,disposition}'='DESCARTADA' AND pg_temp.estados('ZZT-DS-2')='RETIRADA: 1=DESCARTADA', pg_temp.estados('ZZT-DS-2'));
END $t$;
ROLLBACK;
