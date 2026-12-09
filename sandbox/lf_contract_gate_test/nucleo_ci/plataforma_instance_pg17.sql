-- Sandbox PG17 ONLY. Issue #5663. Prototype a third independent instance
-- from the versioned SALY motor replay, never from a live enterprise database.
-- This is not a migration, production grant, or published rule.
BEGIN;
SET LOCAL search_path = pg_catalog, public;
SET LOCAL check_function_bodies = false;
DO $pre$
BEGIN
 IF current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999
    OR to_regnamespace('plataforma') IS NOT NULL THEN
   RAISE EXCEPTION 'PLATAFORMA_PRECONDITION';
 END IF;
END $pre$;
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
CREATE SCHEMA plataforma;
DO $tables$
DECLARE t text; f record; d text;
 names constant text[] := ARRAY[
 'config_global','nucleo_aplicaciones','nucleo_autoridades','nucleo_casuisticas',
 'nucleo_contrato_campos','nucleo_contrato_casos','nucleo_contratos',
 'nucleo_decisiones','nucleo_deprecaciones','nucleo_errores','nucleo_evaluaciones',
 'nucleo_familia_vocabulario','nucleo_familias','nucleo_hechos','nucleo_implementaciones',
 'nucleo_juicios','nucleo_nodos','nucleo_parametros','nucleo_regla_pruebas',
 'nucleo_regla_versiones','nucleo_reglas','nucleo_relaciones','nucleo_rubrica'];
BEGIN
 FOREACH t IN ARRAY names LOOP
   EXECUTE format('CREATE TABLE plataforma.%I (LIKE saly.%I INCLUDING ALL)',t,t);
   EXECUTE format('ALTER TABLE plataforma.%I ENABLE ROW LEVEL SECURITY',t);
 END LOOP;
 FOR f IN SELECT c.relname AS table_name,k.conname,pg_get_constraintdef(k.oid) AS def,
                 rn.nspname AS ref_schema,rc.relname AS ref_table
          FROM pg_constraint k JOIN pg_class c ON c.oid=k.conrelid
          JOIN pg_namespace n ON n.oid=c.relnamespace
          JOIN pg_class rc ON rc.oid=k.confrelid JOIN pg_namespace rn ON rn.oid=rc.relnamespace
          WHERE n.nspname='saly' AND c.relname=ANY(names) AND k.contype='f'
 LOOP
   IF f.ref_schema='saly' AND f.ref_table=ANY(names) THEN
     d:=replace(f.def,'saly.','plataforma.');
     EXECUTE format('ALTER TABLE plataforma.%I ADD CONSTRAINT %I %s',f.table_name,f.conname,d);
   ELSIF f.ref_schema='saly' AND
      ((f.table_name='nucleo_hechos' AND f.ref_table='campos') OR
       (f.table_name='nucleo_reglas' AND f.ref_table='reglas')) THEN
     -- Platform has no corporate field catalog or corporate legacy rule IDs.
     -- Preserve shape for shared engine, prohibit unsupported bindings.
     NULL;
   ELSE RAISE EXCEPTION 'PLATAFORMA_UNEXPECTED_EXTERNAL_FK %.%',f.table_name,f.conname;
   END IF;
 END LOOP;
END $tables$;
ALTER TABLE plataforma.nucleo_hechos ADD CONSTRAINT plataforma_no_campo_legado CHECK(campo_id IS NULL);
ALTER TABLE plataforma.nucleo_reglas ADD CONSTRAINT plataforma_no_regla_legada CHECK(regla_legacy_id IS NULL);
DO $functions$
DECLARE f record;
BEGIN
 FOR f IN SELECT pg_get_functiondef(p.oid) AS def FROM pg_proc p
          JOIN pg_namespace n ON n.oid=p.pronamespace
          WHERE n.nspname='saly' AND p.proname ~ '^(fn_)?nucleo_'
          ORDER BY p.proname
 LOOP
   EXECUTE regexp_replace(f.def,'\msaly\M','plataforma','g');
 END LOOP;
END $functions$;
DO $views$
DECLARE v record;
BEGIN
 FOR v IN SELECT viewname,definition FROM pg_views
          WHERE schemaname='saly' AND viewname='v_nucleo_cola_remediacion'
 LOOP
   EXECUTE format('CREATE VIEW plataforma.%I AS %s',v.viewname,
                  replace(v.definition,'saly.','plataforma.'));
 END LOOP;
END $views$;
DO $triggers$
DECLARE t record;
BEGIN
 FOR t IN SELECT pg_get_triggerdef(g.oid) AS def
          FROM pg_trigger g JOIN pg_class c ON c.oid=g.tgrelid
          JOIN pg_namespace n ON n.oid=c.relnamespace
          WHERE n.nspname='saly' AND c.relname LIKE 'nucleo_%' AND NOT g.tgisinternal
 LOOP
   EXECUTE replace(t.def,'saly.','plataforma.');
 END LOOP;
END $triggers$;
-- Only shared motor catalogs. No copied companies, authorities, families, facts,
-- applications, business parameters, rules, versions or evidence.
INSERT INTO plataforma.nucleo_contrato_campos SELECT * FROM saly.nucleo_contrato_campos WHERE familia IS NULL;
INSERT INTO plataforma.nucleo_casuisticas SELECT * FROM saly.nucleo_casuisticas WHERE familia IS NULL;
INSERT INTO plataforma.nucleo_contrato_casos SELECT * FROM saly.nucleo_contrato_casos;
INSERT INTO plataforma.nucleo_contratos SELECT * FROM saly.nucleo_contratos;
INSERT INTO plataforma.nucleo_errores SELECT * FROM saly.nucleo_errores;
INSERT INTO plataforma.nucleo_rubrica SELECT * FROM saly.nucleo_rubrica;
INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,description)
SELECT scope,config_key,
       CASE WHEN config_key IN ('AMBITOS_BACKEND','AMBITOS_PANTALLA') THEN '[]' ELSE config_value END,
       value_type,value_status,'Configuración del motor homologado; prototipo aislado PG17'
FROM (SELECT DISTINCT ON(scope,config_key) * FROM saly.config_global
      WHERE scope IN ('NUCLEO','NUCLEO_EVAL') AND valid_from<=now()
      ORDER BY scope,config_key,valid_from DESC) cfg;
INSERT INTO plataforma.nucleo_nodos(codigo,nivel,nota) VALUES('GLOBAL','GLOBAL','Raíz independiente de Plataforma');
REVOKE ALL ON SCHEMA plataforma FROM PUBLIC,anon,authenticated;
REVOKE ALL ON ALL TABLES IN SCHEMA plataforma FROM PUBLIC,anon,authenticated;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA plataforma FROM PUBLIC,anon,authenticated;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA plataforma FROM PUBLIC,anon,authenticated;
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
