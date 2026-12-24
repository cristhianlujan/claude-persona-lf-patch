-- Registro de lo programado: casos del plan, un negocio por corrida (@SCHEMA@). Todo se revierte.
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
CREATE FUNCTION pg_temp.anotar(p_version int, p_evento text, p_ref text, p_hace interval, p_entorno text DEFAULT 'PRODUCCION') RETURNS jsonb LANGUAGE sql AS $f$
 SELECT @SCHEMA@.nucleo_implementacion_registrar_v1('ZZT-PR-1',p_version,jsonb_build_object('nodos',jsonb_build_array('ZZT-MOD-1'),'evento',p_evento,
  'entorno',p_entorno,'revision',repeat('a',40),'evidencia_ref',p_ref,'ocurrido_en',now()-p_hace)) $f$;
CREATE FUNCTION pg_temp.ver(p_caso text, p_espera text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE t text;
BEGIN
 SELECT string_agg(concat_ws('|',coalesce(version_en_uso::text,'-'),coalesce(version_vigente::text,'-'),situacion,coalesce(plazo,'-')),' + ') INTO t
  FROM @SCHEMA@.nucleo_cola_trabajo_v2('ZZT-MOD-1','ZZT-PR-1');
 IF coalesce(t,'nada') IS DISTINCT FROM p_espera THEN RAISE EXCEPTION 'PG_FALLA % esperaba % y obtuvo %',p_caso,p_espera,coalesce(t,'nada'); END IF;
 RAISE NOTICE 'PG_OK @SCHEMA@ %: %',p_caso,coalesce(t,'nada');
END $f$;
DO $t$
DECLARE r jsonb; d text; ok boolean; n bigint; m bigint; h text; pag record; ult_n text; ult_r text; plan text; x record;
BEGIN
 PERFORM pg_temp.publicar('NUEVA','Bloquea el reenvío de OTP al alcanzar el máximo de reenvíos configurado');
 PERFORM pg_temp.ver('01 sin anotar no es lo mismo que no programada','-|1|SIN_COMPROBAR|EN_PLAZO');
 PERFORM pg_temp.anotar(1,'NO_PROGRAMADA','revision de codigo 1','9 hours');
 PERFORM pg_temp.ver('02 comprobada y no está','-|1|NO_PROGRAMADA|EN_PLAZO');
 PERFORM pg_temp.anotar(1,'PROGRAMADA','despliegue pruebas 1','8 hours','PRUEBAS');
 PERFORM pg_temp.ver('03 en pruebas no cuenta como programada','-|1|NO_PROGRAMADA|EN_PLAZO');
 PERFORM pg_temp.anotar(1,'PROGRAMADA','despliegue 1','7 hours');
 PERFORM pg_temp.ver('04 en producción','1|1|AL_DIA|-');
 PERFORM pg_temp.publicar('CAMBIO','Bloquea el reenvío de OTP al alcanzar el máximo de reenvíos; aplica solo a SMS');
 PERFORM pg_temp.publicar('CAMBIO','Bloquea el reenvío de OTP al alcanzar el máximo de reenvíos; aplica a SMS y correo');
 PERFORM pg_temp.ver('05 dos cambios seguidos, una sola fila y se salta el del medio','1|3|DESACTUALIZADA|EN_PLAZO');
 SELECT string_agg(campo||':'||(despues#>>'{}'),',') INTO d FROM @SCHEMA@.nucleo_version_cambio_v1('ZZT-PR-1',1,3);
 IF d IS DISTINCT FROM 'descripcion:Bloquea el reenvío de OTP al alcanzar el máximo de reenvíos; aplica a SMS y correo' THEN RAISE EXCEPTION 'PG_FALLA 06 %',d; END IF;
 SELECT count(*) INTO n FROM @SCHEMA@.nucleo_version_cambio_v1('ZZT-PR-1',NULL,3) WHERE antes IS NULL;
 IF n<>5 THEN RAISE EXCEPTION 'PG_FALLA 06b regla completa %',n; END IF;
 RAISE NOTICE 'PG_OK @SCHEMA@ 06 solo cambia el texto y la fórmula igual no lo oculta';
 PERFORM pg_temp.anotar(3,'PROGRAMADA','despliegue 3','5 hours');
 PERFORM pg_temp.ver('07 programado el último','3|3|AL_DIA|-');
 PERFORM pg_temp.anotar(1,'VUELTA_ATRAS','despliegue 4','4 hours');
 PERFORM pg_temp.ver('08 vuelta atrás, el pendiente reaparece','1|3|DESACTUALIZADA|EN_PLAZO');
 PERFORM pg_temp.anotar(3,'PROGRAMADA','despliegue 3 bis','270 minutes');
 PERFORM pg_temp.ver('09 aviso atrasado no pisa la vuelta atrás','1|3|DESACTUALIZADA|EN_PLAZO');
 PERFORM pg_temp.publicar('CAMBIO','Bloquea el reenvío de OTP al alcanzar el máximo de reenvíos configurado');
 PERFORM pg_temp.ver('10 se vuelve a publicar lo que ya está en uso','1|4|AL_DIA|-');

 r := pg_temp.anotar(1,'VUELTA_ATRAS','despliegue 4','4 hours');
 IF r->>'nuevas'<>'0' OR r->>'repetidas'<>'1' THEN RAISE EXCEPTION 'PG_FALLA 11 %',r; END IF;
 RAISE NOTICE 'PG_OK @SCHEMA@ 11 repetir el aviso no duplica';
 ok:=false;
 BEGIN PERFORM pg_temp.anotar(3,'PROGRAMADA','despliegue 4','4 hours');
 EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS d=PG_EXCEPTION_DETAIL; ok:=d LIKE '%IMPLEMENTACION_EVIDENCIA_REUSADA%'; END;
 IF NOT ok THEN RAISE EXCEPTION 'PG_FALLA 12'; END IF;
 RAISE NOTICE 'PG_OK @SCHEMA@ 12 una evidencia no acredita dos hechos';
 BEGIN PERFORM @SCHEMA@.nucleo_implementacion_registrar_v1('ZZT-PR-1',99,'{"nodos":["NO-EXISTE"],"evento":"X","entorno":"Y","revision":"abc","ocurrido_en":"2999-01-01","otro":1}');
  d:='{}';
 EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS d=PG_EXCEPTION_DETAIL; END;
 IF (d::jsonb->>'failure_count')::int IS DISTINCT FROM 8 THEN RAISE EXCEPTION 'PG_FALLA 13 %',d; END IF;
 ok:=false;
 BEGIN PERFORM @SCHEMA@.nucleo_implementacion_registrar_v1('ZZT-PR-1',3,jsonb_build_object('nodos',jsonb_build_array('ZZT-MOD-1'),'evento','PROGRAMADA','entorno','PRODUCCION',
   'revision',repeat('a',40),'evidencia_ref','despliegue sin zona','ocurrido_en','2026-12-01 10:00'));
 EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS d=PG_EXCEPTION_DETAIL; ok:=d LIKE '%IMPLEMENTACION_FECHA%'; END;
 IF NOT ok THEN RAISE EXCEPTION 'PG_FALLA 13b fecha sin zona'; END IF;
 RAISE NOTICE 'PG_OK @SCHEMA@ 13 rechaza con todos los motivos juntos';
 ok:=false; BEGIN UPDATE @SCHEMA@.nucleo_implementaciones SET version=1; EXCEPTION WHEN raise_exception THEN ok:=SQLERRM LIKE 'NUCLEO_HISTORIAL_INMUTABLE%'; END;
 IF NOT ok THEN RAISE EXCEPTION 'PG_FALLA 14'; END IF;
 RAISE NOTICE 'PG_OK @SCHEMA@ 14 el historial no se modifica';

 SELECT hash INTO h FROM @SCHEMA@.nucleo_regla_versiones WHERE regla='ZZT-PR-1' AND version=4;
 PERFORM @SCHEMA@.nucleo_regla_deprecar_v1('ZZT-PR-1',4,h,'ZZT-Q','Se retira en la prueba de lo programado');
 PERFORM pg_temp.ver('15 regla retirada que sigue en el código','1|-|POR_RETIRAR|-');
 PERFORM pg_temp.anotar(1,'RETIRADA','despliegue 5','1 hour');
 PERFORM pg_temp.ver('16 retirada también del código','nada');

 -- Reglas de solo este lugar puestas en un lugar con hijos: antes se perdían.
 PERFORM pg_temp.publicar('NUEVA','Bloquea el reenvío de OTP solo en el ámbito que tiene hijos, sin heredarlo a ellos','ZZT-PR-2','SOLO_AQUI');
 SELECT string_agg(nodo||'|'||situacion,',') INTO d FROM @SCHEMA@.nucleo_cola_trabajo_v2(p_regla=>'ZZT-PR-2');
 IF d IS DISTINCT FROM 'ZZT-AMB|SIN_COMPROBAR' THEN RAISE EXCEPTION 'PG_FALLA 17a %',d; END IF;
 SELECT count(*) INTO n FROM @SCHEMA@.nucleo_aplicaciones a JOIN @SCHEMA@.nucleo_reglas g ON g.codigo=a.regla AND g.estado='VIGENTE'
  WHERE a.modo='SOLO_AQUI' AND EXISTS(SELECT 1 FROM @SCHEMA@.nucleo_nodos c WHERE c.padre=a.nodo)
   AND NOT EXISTS(SELECT 1 FROM @SCHEMA@.nucleo_cola_trabajo_v2(a.nodo,a.regla));
 IF n<>0 THEN RAISE EXCEPTION 'PG_FALLA 17 faltan %',n; END IF;
 SELECT count(*),count(DISTINCT (nodo,regla)) INTO n,m FROM @SCHEMA@.nucleo_cola_trabajo_v2();
 IF n<>m OR n=0 THEN RAISE EXCEPTION 'PG_FALLA 17b % %',n,m; END IF;
 RAISE NOTICE 'PG_OK @SCHEMA@ 17 una fila por regla y lugar: %',n;
 m:=0;
 LOOP
  SELECT count(*) c,(array_agg(nodo ORDER BY nodo DESC,regla DESC))[1] un,(array_agg(regla ORDER BY nodo DESC,regla DESC))[1] ur INTO pag
   FROM @SCHEMA@.nucleo_cola_trabajo_v2(p_limite=>97,p_desde_nodo=>ult_n,p_desde_regla=>ult_r);
  EXIT WHEN pag.c=0; m:=m+pag.c; ult_n:=pag.un; ult_r:=pag.ur;
 END LOOP;
 IF n<>m THEN RAISE EXCEPTION 'PG_FALLA 18 paginado % de %',m,n; END IF;
 RAISE NOTICE 'PG_OK @SCHEMA@ 18 las páginas suman lo mismo que la lista completa';
 IF has_function_privilege('service_role','@SCHEMA@.nucleo_implementacion_registrar_v1(text,integer,jsonb)','EXECUTE')
  OR has_function_privilege('anon','@SCHEMA@.nucleo_cola_trabajo_v2(text,text,text,boolean,timestamptz,integer,text,text)','EXECUTE')
  OR has_table_privilege('service_role','@SCHEMA@.nucleo_implementaciones','INSERT') THEN RAISE EXCEPTION 'PG_FALLA 19 permisos'; END IF;
 RAISE NOTICE 'PG_OK @SCHEMA@ 19 nadie nuevo puede escribir';
END $t$;
-- Crecimiento: 200 mil hechos en un lugar. La lectura no debe recorrer el historial.
INSERT INTO @SCHEMA@.nucleo_implementaciones(regla,version,nodo,evidencia_ref,ocurrido_en)
 SELECT v.regla,v.version,'ZZT-MOD-1','volumen '||g,now()-interval '400 days'+g*interval '1 minute'
  FROM generate_series(1,4000) g CROSS JOIN (SELECT DISTINCT ON (regla) regla,version FROM @SCHEMA@.nucleo_regla_versiones WHERE estado='PUBLICADA' ORDER BY regla LIMIT 50) v;
ANALYZE @SCHEMA@.nucleo_implementaciones;
DO $t$
DECLARE t0 timestamptz; ms numeric; r jsonb; n bigint; antes bigint; leidas bigint;
BEGIN
 SET LOCAL track_functions='none';
 t0:=clock_timestamp(); SELECT count(*) INTO n FROM @SCHEMA@.nucleo_cola_trabajo_v2('ZZT-MOD-1'); ms:=extract(epoch FROM clock_timestamp()-t0)*1000;
 EXECUTE $q$EXPLAIN (FORMAT JSON) SELECT i.version FROM @SCHEMA@.nucleo_implementaciones i WHERE i.nodo='ZZT-MOD-1' AND i.entorno='PRODUCCION' AND i.regla='ZZT-PR-1'
  AND i.ocurrido_en<=now() ORDER BY i.ocurrido_en DESC,i.id DESC LIMIT 1$q$ INTO r;
 IF r::text NOT LIKE '%nucleo_implementaciones_ultimo%' OR r::text LIKE '%Seq Scan%' THEN RAISE EXCEPTION 'PG_FALLA 20 plan %',r; END IF;
 SELECT pg_stat_get_xact_tuples_returned('@SCHEMA@.nucleo_implementaciones'::regclass) INTO antes;
 PERFORM count(*) FROM @SCHEMA@.nucleo_cola_trabajo_v2('ZZT-MOD-1');
 leidas:=pg_stat_get_xact_tuples_returned('@SCHEMA@.nucleo_implementaciones'::regclass)-antes;
 IF leidas>0 THEN RAISE EXCEPTION 'PG_FALLA 20 recorrió % filas de la tabla',leidas; END IF;
 RAISE NOTICE 'PG_OK @SCHEMA@ 20 con 200 mil hechos lee por índice: % filas en % ms',n,round(ms,1);
END $t$;
ROLLBACK;
