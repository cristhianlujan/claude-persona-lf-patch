-- PG17: test the actual static migration, without rebuilding a surrogate.
BEGIN;
SET LOCAL search_path = pg_catalog, public;
CREATE TEMP TABLE platform_enterprise_before AS
SELECT jsonb_build_object(
 'lf_rules',(SELECT jsonb_agg(to_jsonb(row_snapshot) ORDER BY codigo) FROM lf_ops.nucleo_reglas row_snapshot),
 'lf_versions',(SELECT jsonb_agg(to_jsonb(row_snapshot) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones row_snapshot),
 'lf_apps',(SELECT jsonb_agg(to_jsonb(row_snapshot) ORDER BY regla,nodo) FROM lf_ops.nucleo_aplicaciones row_snapshot),
 'saly_rules',(SELECT jsonb_agg(to_jsonb(row_snapshot) ORDER BY codigo) FROM saly.nucleo_reglas row_snapshot),
 'saly_versions',(SELECT jsonb_agg(to_jsonb(row_snapshot) ORDER BY regla,version) FROM saly.nucleo_regla_versiones row_snapshot),
 'saly_apps',(SELECT jsonb_agg(to_jsonb(row_snapshot) ORDER BY regla,nodo) FROM saly.nucleo_aplicaciones row_snapshot),
 'compat',(SELECT jsonb_agg(to_jsonb(row_snapshot) ORDER BY codigo) FROM lf_ops.v_reglas_compat_v1 row_snapshot)
) AS snapshot;
DO $test$
DECLARE t record; got text; base jsonb; r jsonb; e jsonb; pts jsonb; after_snapshot jsonb;
BEGIN
 IF EXISTS(SELECT 1 FROM plataforma.nucleo_reglas)
 OR EXISTS(SELECT 1 FROM plataforma.nucleo_autoridades)
 OR EXISTS(SELECT 1 FROM plataforma.nucleo_familias)
 OR EXISTS(SELECT 1 FROM plataforma.nucleo_hechos)
 THEN RAISE EXCEPTION 'PLATAFORMA_CORPORATE_DATA_COPIED'; END IF;
 IF EXISTS(SELECT 1 FROM pg_constraint k JOIN pg_class c ON c.oid=k.conrelid
   JOIN pg_namespace n ON n.oid=c.relnamespace JOIN pg_class rc ON rc.oid=k.confrelid
   JOIN pg_namespace rn ON rn.oid=rc.relnamespace
   WHERE n.nspname='plataforma' AND k.contype='f' AND rn.nspname<>'plataforma')
 THEN RAISE EXCEPTION 'PLATAFORMA_EXTERNAL_FK'; END IF;
 IF EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
           WHERE n.nspname='plataforma' AND
           (p.prosrc ~ '\m(saly|lf_ops)\M\.' OR coalesce(p.proconfig::text,'') ~ '\m(saly|lf_ops)\M'))
 THEN RAISE EXCEPTION 'PLATAFORMA_EXTERNAL_FUNCTION_REFERENCE'; END IF;
 IF has_schema_privilege('anon','plataforma','USAGE')
 OR has_schema_privilege('authenticated','plataforma','USAGE')
 OR has_table_privilege('anon','plataforma.nucleo_reglas','INSERT')
 OR has_table_privilege('authenticated','plataforma.nucleo_reglas','SELECT')
 THEN RAISE EXCEPTION 'PLATAFORMA_CLIENT_PRIVILEGES'; END IF;
 IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='plataforma' AND c.relkind='r' AND c.relrowsecurity) <> 23
 OR (SELECT count(*) FROM pg_policies WHERE schemaname='plataforma' AND policyname='deny_direct_client_access' AND qual='false' AND with_check='false' AND roles @> ARRAY['anon','authenticated']::name[]) <> 23
 THEN RAISE EXCEPTION 'PLATAFORMA_RLS_INCOMPLETE'; END IF;
 RAISE NOTICE 'PLATAFORMA_RLS_PASS 23/23';
 RAISE NOTICE 'PLATAFORMA_ISOLATION_STRUCTURE_PASS';
 FOR t IN SELECT * FROM (VALUES
   ('puerta','PUERTA 26/26'),('evaluacion','EVALUACION 23/23'),
   ('cambio','CAMBIO 16/16'),('contrato','CONTRATO 4/4 (12 casos)'),
   ('calculo','CALCULO 36/36'),('profundidad','PROFUNDIDAD 13/13'),
   ('alcance_inverso','ALCANCE_INVERSO 10/10')) x(test_name,expected)
 LOOP
   EXECUTE format('SELECT plataforma.nucleo_autotest_%s_v1()',t.test_name) INTO got;
   IF got IS DISTINCT FROM t.expected THEN RAISE EXCEPTION 'PLATAFORMA_BAD_VERDICT %: %',t.test_name,got; END IF;
   RAISE NOTICE 'PLATAFORMA_CORE_PASS %: %',t.test_name,got;
 END LOOP;
 -- Synthetic fixture ONLY. Reuses original motor test vocabulary and judge contract.
 PERFORM plataforma.nucleo_autotest_datos_v1();
 base:=jsonb_build_object(
   'codigo','ZZT-PLATFORM-1','clave','zzt_platform_limit','titulo','Límite de intentos de prueba',
   'descripcion','Bloquea los intentos de prueba cuando alcanzan el límite configurado',
   'familia','ZZT_FAM','naturaleza','CONDUCTA','autoridad','ZZT-Q','dueno','PRUEBA',
   'alcance','GLOBAL','modo','HEREDA','clase','TRANSVERSAL','efecto','BLOQUEAR','impacto','IMPLEMENTAR',
   'origen',jsonb_build_object('tipo','CHAT','ref','autotest-plataforma-5663','solicitante','autotest'),
   'condicion',jsonb_build_object('op','>=','izq',jsonb_build_object('hecho','zzt_intentos'),'der',jsonb_build_object('param','ZZT.MAX_INTENTOS')),
   'pruebas',jsonb_build_array(
      jsonb_build_object('casuistica','EN_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
      jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false),
      jsonb_build_object('casuistica','SOBRE_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',1)),'esperado',true)));
 r:=plataforma.nucleo_regla_proponer_v1(base,true);
 IF r->>'resultado' IS DISTINCT FROM 'CANDIDATA'
 OR EXISTS(SELECT 1 FROM plataforma.nucleo_reglas_efectivas_v1('GLOBAL') WHERE regla='ZZT-PLATFORM-1')
 THEN RAISE EXCEPTION 'PLATAFORMA_CANDIDATE_GATE %',r; END IF;
 e:=plataforma.nucleo_regla_evaluar_v1('ZZT-PLATFORM-1',false);
 IF e->>'decision' IS DISTINCT FROM 'BLOQUEADA' THEN RAISE EXCEPTION 'PLATAFORMA_MISSING_JUDGE_GATE %',e; END IF;
 SELECT jsonb_object_agg(codigo,jsonb_build_object('puntaje',1)) INTO pts FROM plataforma.nucleo_rubrica WHERE estado='ACTIVO';
 PERFORM plataforma.nucleo_juicio_registrar_v1(jsonb_build_object(
   'regla','ZZT-PLATFORM-1','hash_evaluado',e->>'hash_paquete','veredicto','PASS',
   'juez','AUTOTEST','modo','CONTEXTO_ACTUAL','revisor_es_productor',true,
   'llamadas_modelo',0,'evidencia_ref','sandbox fixture #5663','puntajes',pts));
 e:=plataforma.nucleo_regla_promover_v1('ZZT-PLATFORM-1');
 IF e->>'resultado' IS DISTINCT FROM 'PROMOVIDA_AUTO'
 OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_reglas_efectivas_v1('GLOBAL') WHERE regla='ZZT-PLATFORM-1' AND version=1)
 OR EXISTS(SELECT 1 FROM lf_ops.nucleo_reglas_efectivas_v1('GLOBAL') WHERE regla='ZZT-PLATFORM-1')
 OR EXISTS(SELECT 1 FROM saly.nucleo_reglas_efectivas_v1('GLOBAL') WHERE regla='ZZT-PLATFORM-1')
 OR EXISTS(SELECT 1 FROM lf_ops.v_reglas_compat_v1 WHERE codigo='ZZT-PLATFORM-1')
 THEN RAISE EXCEPTION 'PLATAFORMA_CROSS_INSTANCE_VISIBILITY %',e; END IF;
 SELECT jsonb_build_object(
 'lf_rules',(SELECT jsonb_agg(to_jsonb(row_snapshot) ORDER BY codigo) FROM lf_ops.nucleo_reglas row_snapshot),
 'lf_versions',(SELECT jsonb_agg(to_jsonb(row_snapshot) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones row_snapshot),
 'lf_apps',(SELECT jsonb_agg(to_jsonb(row_snapshot) ORDER BY regla,nodo) FROM lf_ops.nucleo_aplicaciones row_snapshot),
 'saly_rules',(SELECT jsonb_agg(to_jsonb(row_snapshot) ORDER BY codigo) FROM saly.nucleo_reglas row_snapshot),
 'saly_versions',(SELECT jsonb_agg(to_jsonb(row_snapshot) ORDER BY regla,version) FROM saly.nucleo_regla_versiones row_snapshot),
 'saly_apps',(SELECT jsonb_agg(to_jsonb(row_snapshot) ORDER BY regla,nodo) FROM saly.nucleo_aplicaciones row_snapshot),
 'compat',(SELECT jsonb_agg(to_jsonb(row_snapshot) ORDER BY codigo) FROM lf_ops.v_reglas_compat_v1 row_snapshot)
 ) INTO after_snapshot;
 IF after_snapshot IS DISTINCT FROM (SELECT snapshot FROM platform_enterprise_before)
 THEN RAISE EXCEPTION 'PLATAFORMA_ENTERPRISE_BASELINE_CHANGED'; END IF;
 RAISE NOTICE 'PLATAFORMA_LIFECYCLE_ISOLATION_PASS';
END $test$;
ROLLBACK;
