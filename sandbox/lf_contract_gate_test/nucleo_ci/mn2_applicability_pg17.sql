-- MN2 isolated proof. No migration or production authority.
-- #5663; consume the existing condition and evaluator, never a second catalog.
BEGIN;
CREATE FUNCTION plataforma.nucleo_particion_condicion_valida_v1(p_condicion jsonb,p_paths jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER
SET search_path TO pg_catalog,plataforma AS $fn$
DECLARE x jsonb;k jsonb;
BEGIN
 IF jsonb_typeof(p_condicion) IS DISTINCT FROM 'object' OR jsonb_typeof(p_paths) IS DISTINCT FROM 'array' THEN RETURN false; END IF;
 IF jsonb_array_length(p_paths)=0 THEN RETURN false; END IF;
 FOR x IN SELECT value FROM jsonb_array_elements(p_paths) LOOP
  IF jsonb_typeof(x) IS DISTINCT FROM 'array' THEN RETURN false; END IF;
  FOR k IN SELECT value FROM jsonb_array_elements(x) LOOP
   IF k NOT IN ('"izq"'::jsonb,'"der"'::jsonb) THEN RETURN false; END IF;
  END LOOP;
 END LOOP;
 RETURN (WITH RECURSIVE tree(path,ast) AS (
 SELECT ARRAY[]::text[],p_condicion UNION ALL
 SELECT t.path||e.k,t.ast->e.k FROM tree t CROSS JOIN (VALUES ('izq'),('der')) e(k) WHERE t.ast->>'op'='o'
 ), leaves AS (SELECT path FROM tree WHERE ast->>'op' IS DISTINCT FROM 'o'),
 b AS (SELECT ARRAY(SELECT jsonb_array_elements_text(x.p)) path FROM jsonb_array_elements(p_paths) x(p))
 SELECT NOT EXISTS(SELECT 1 FROM tree WHERE jsonb_typeof(ast) IS DISTINCT FROM 'object')
 AND NOT EXISTS(SELECT 1 FROM b WHERE NOT EXISTS(SELECT 1 FROM tree t WHERE t.path=b.path))
 AND NOT EXISTS(SELECT 1 FROM leaves l WHERE (SELECT count(*) FROM b WHERE cardinality(b.path)=0 OR l.path[1:cardinality(b.path)]=b.path)<>1));
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_particion_condicion_valida_v1(jsonb,jsonb) FROM PUBLIC;

CREATE FUNCTION plataforma.nucleo_paquete_historico_ref_v1(p_regla text,p_version integer,p_digest text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma AS $fn$
SELECT jsonb_build_object('domain','plataforma','rule_code',v.regla,'revision',v.version,'digest',p_digest,
 'version_hash',v.hash,'node_ref',v.ficha->>'alcance','mode',v.ficha->>'modo','published_at',v.publicada_desde,
 'enforceable_at',v.exigible_desde,'valid_until',v.vigente_hasta,'authority_ref',v.autoridad,'historical_only',true)
FROM plataforma.nucleo_regla_versiones v
WHERE v.regla=p_regla AND v.version=p_version AND v.estado='PUBLICADA' AND p_digest ~ '^[a-f0-9]{64}$'
 AND plataforma.nucleo_hash_paquete_v1(v.regla,v.version)=p_digest
 AND EXISTS(SELECT 1 FROM plataforma.nucleo_evaluaciones e JOIN plataforma.nucleo_juicios j ON j.id=e.juicio_id
 WHERE e.regla=v.regla AND e.version=v.version AND e.hash_paquete=p_digest AND j.regla=v.regla AND j.version=v.version
 AND j.hash_evaluado=p_digest AND j.veredicto='PASS' AND (e.decision='AUTO' OR (e.decision='MANUAL' AND EXISTS(
 SELECT 1 FROM plataforma.nucleo_decisiones d WHERE d.evaluacion_id=e.id AND d.regla=v.regla AND d.version=v.version
 AND d.hash_paquete=p_digest AND d.decision='APROBAR'))));
$fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_paquete_historico_ref_v1(text,integer,text) FROM PUBLIC;

CREATE FUNCTION plataforma.nucleo_parametro_historico_ref_v1(p_scope text,p_key text,p_valid_from timestamptz,p_digest text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma AS $fn$
WITH g AS (SELECT scope,config_key,valid_from,
 encode(sha256(convert_to(jsonb_build_object('scope',scope,'config_key',config_key,
 'valid_from_utc',to_char(valid_from AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
 'config_value',config_value,'value_type',value_type,'value_status',value_status)::text,'UTF8')),'hex') digest
 FROM plataforma.config_global WHERE scope=p_scope AND config_key=p_key AND valid_from=p_valid_from)
SELECT jsonb_build_object('domain','plataforma','scope',scope,'config_key',config_key,'valid_from',valid_from,'digest',digest)
FROM g WHERE digest=p_digest;
$fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_parametro_historico_ref_v1(text,text,timestamptz,text) FROM PUBLIC;

DO $test$
DECLARE c jsonb;h text;p record;d text;rejected boolean;n int:=0;z record;
BEGIN
 SELECT condicion INTO STRICT c FROM plataforma.nucleo_regla_versiones WHERE regla='CONTINUOUS_EXECUTION_ENFORCEMENT' AND version=1;
 FOR z IN SELECT * FROM (VALUES
 ('exact','[["izq","izq"],["izq","der"],["der"]]'::jsonb,true),
 ('incomplete','[["izq","izq"],["izq","der"]]'::jsonb,false),
 ('overlap','[["izq"],["izq","izq"],["der"]]'::jsonb,false),
 ('duplicate','[["izq","izq"],["izq","der"],["der"],["der"]]'::jsonb,false),
 ('invalid_path','[["izq","izq"],["izq","der"],["der","izq"]]'::jsonb,false),
 ('group','[["izq"],["der"]]'::jsonb,true),
 ('whole','[[]]'::jsonb,true),
 ('invalid_shape','[null]'::jsonb,false)) AS t(id,paths,expected)
 LOOP
 IF plataforma.nucleo_particion_condicion_valida_v1(c,z.paths) IS DISTINCT FROM z.expected THEN RAISE EXCEPTION 'MN2_PARTITION %',z.id; END IF;n:=n+1;
 END LOOP;
 FOR z IN SELECT * FROM (VALUES
 ('true','{"next_eligible_step_dispatched":true}'::jsonb,'false'::jsonb),
 ('false','{"next_eligible_step_dispatched":false}'::jsonb,'true'::jsonb),
 ('null','{"next_eligible_step_dispatched":null}'::jsonb,'true'::jsonb),
 ('type','{"next_eligible_step_dispatched":"true"}'::jsonb,'true'::jsonb)) AS t(id,facts,expected)
 LOOP
 IF plataforma.nucleo_eval_v1(c#>'{izq,izq}',z.facts) IS DISTINCT FROM z.expected THEN RAISE EXCEPTION 'MN2_EVAL %',z.id; END IF;n:=n+1;
 END LOOP;
 rejected:=false;
 BEGIN PERFORM plataforma.nucleo_eval_v1(c#>'{izq,izq}','{}');
 EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT LIKE 'NUCLEO_EVAL_HECHO_SIN_VALOR:%' THEN RAISE; END IF;rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'MN2_MISSING'; END IF;n:=n+1;
 h:=plataforma.nucleo_hash_paquete_v1('ZERO_COST_ONLY',1);
 IF plataforma.nucleo_paquete_historico_ref_v1('ZERO_COST_ONLY',1,h) IS NULL THEN RAISE EXCEPTION 'MN2_HISTORY';END IF;n:=n+1;
 IF plataforma.nucleo_paquete_historico_ref_v1('ZERO_COST_ONLY',2,h) IS NOT NULL THEN RAISE EXCEPTION 'MN2_WRONG_VERSION';END IF;n:=n+1;
 IF plataforma.nucleo_paquete_historico_ref_v1('ZERO_COST_ONLY',1,repeat('0',64)) IS NOT NULL THEN RAISE EXCEPTION 'MN2_WRONG_HASH';END IF;n:=n+1;
 SELECT * INTO STRICT p FROM plataforma.config_global WHERE scope='NATIVE_EXECUTOR' AND config_key='GPT_MODE' ORDER BY valid_from LIMIT 1;
 d:=encode(sha256(convert_to(jsonb_build_object('scope',p.scope,'config_key',p.config_key,'valid_from_utc',to_char(p.valid_from AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'config_value',p.config_value,'value_type',p.value_type,'value_status',p.value_status)::text,'UTF8')),'hex');
 IF plataforma.nucleo_parametro_historico_ref_v1(p.scope,p.config_key,p.valid_from,d) IS NULL THEN RAISE EXCEPTION 'MN2_PARAM'; END IF;n:=n+1;
 IF plataforma.nucleo_parametro_historico_ref_v1(p.scope,p.config_key,p.valid_from,repeat('0',64)) IS NOT NULL THEN RAISE EXCEPTION 'MN2_PARAM_DRIFT';END IF;n:=n+1;
 IF n<>18 THEN RAISE EXCEPTION 'MN2_COUNT %',n;END IF;
 RAISE NOTICE 'MN2_HELPERS_PASS %/18',n;
END $test$;
ROLLBACK;

-- MN2-D: selection by declarative occurrence, fixture contract only.
-- Internal primitive. Trusted context, publication and resolver authority are
-- separate boundaries; this function returns no authorization or rule verdict.
BEGIN;
CREATE FUNCTION plataforma.nucleo_particion_condicion_valida_v1(p_condicion jsonb,p_paths jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER
SET search_path TO pg_catalog,plataforma AS $fn$
DECLARE x jsonb;k jsonb;
BEGIN
 IF jsonb_typeof(p_condicion) IS DISTINCT FROM 'object' OR jsonb_typeof(p_paths) IS DISTINCT FROM 'array' THEN RETURN false; END IF;
 IF jsonb_array_length(p_paths)=0 THEN RETURN false; END IF;
 FOR x IN SELECT value FROM jsonb_array_elements(p_paths) LOOP
  IF jsonb_typeof(x) IS DISTINCT FROM 'array' THEN RETURN false; END IF;
  FOR k IN SELECT value FROM jsonb_array_elements(x) LOOP
   IF k NOT IN ('"izq"'::jsonb,'"der"'::jsonb) THEN RETURN false; END IF;
  END LOOP;
 END LOOP;
 RETURN (WITH RECURSIVE tree(path,ast) AS (
 SELECT ARRAY[]::text[],p_condicion UNION ALL
 SELECT t.path||e.k,t.ast->e.k FROM tree t CROSS JOIN (VALUES ('izq'),('der')) e(k) WHERE t.ast->>'op'='o'
 ), leaves AS (SELECT path FROM tree WHERE ast->>'op' IS DISTINCT FROM 'o'),
 b AS (SELECT ARRAY(SELECT jsonb_array_elements_text(x.p)) path FROM jsonb_array_elements(p_paths) x(p))
 SELECT NOT EXISTS(SELECT 1 FROM tree WHERE jsonb_typeof(ast) IS DISTINCT FROM 'object')
 AND NOT EXISTS(SELECT 1 FROM b WHERE NOT EXISTS(SELECT 1 FROM tree t WHERE t.path=b.path))
 AND NOT EXISTS(SELECT 1 FROM leaves l WHERE (SELECT count(*) FROM b WHERE cardinality(b.path)=0 OR l.path[1:cardinality(b.path)]=b.path)<>1));
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_particion_condicion_valida_v1(jsonb,jsonb) FROM PUBLIC;

CREATE FUNCTION plataforma.nucleo_aplicabilidad_grupos_v1(p_condicion jsonb,p_metadata jsonb,p_contexto jsonb)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER
SET search_path TO pg_catalog,plataforma AS $fn$
DECLARE g jsonb;m jsonb;paths jsonb;sub jsonb;hechos jsonb;bindings jsonb;
        ctx jsonb;matches int;disposition text;outcome jsonb:='[]'::jsonb;
        required_keys text[]:=ARRAY['operation_code','operation_revision_sha256','lifecycle_stage','event_contract_ref','effect_scope'];
BEGIN
 IF jsonb_typeof(p_metadata) IS DISTINCT FROM 'object'
 OR jsonb_typeof(p_metadata->'groups') IS DISTINCT FROM 'array'
 OR jsonb_typeof(p_contexto) IS DISTINCT FROM 'object'
 OR p_metadata->>'schema_version' IS DISTINCT FROM 'NUCLEO_APPLICABILITY_V1'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','INVALID_CONTRACT_OR_CONTEXT');END IF;
 IF NOT p_contexto ?& required_keys OR EXISTS(SELECT 1 FROM unnest(required_keys) k
 WHERE jsonb_typeof(p_contexto->k) IS DISTINCT FROM 'string' OR btrim(p_contexto->>k)='')
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','INCOMPLETE_CONTEXT');END IF;
 IF (p_contexto->>'operation_revision_sha256') !~ '^[0-9a-f]{64}$' THEN
 RETURN jsonb_build_object('status','UNDETERMINED','reason','INVALID_REVISION');END IF;
 SELECT jsonb_agg(value->'condition_path') INTO paths FROM jsonb_array_elements(p_metadata->'groups');
 -- Use the same structural partition helper tested in MN2-B.
 IF NOT plataforma.nucleo_particion_condicion_valida_v1(p_condicion,paths) THEN
 RETURN jsonb_build_object('status','UNDETERMINED','reason','INVALID_PARTITION');END IF;
 FOR g IN SELECT value FROM jsonb_array_elements(p_metadata->'groups') LOOP
  sub:=p_condicion#>ARRAY(SELECT jsonb_array_elements_text(g->'condition_path'));
  SELECT coalesce(jsonb_agg(DISTINCT value),'[]'::jsonb) INTO hechos
  FROM jsonb_path_query(sub,'$.**.hecho') x(value);
  bindings:=g->'fact_resolver_refs';
  IF jsonb_typeof(bindings) IS DISTINCT FROM 'object' OR
    EXISTS(SELECT 1 FROM jsonb_array_elements_text(hechos) h WHERE NOT bindings ? h) OR
    EXISTS(SELECT 1 FROM jsonb_each(bindings) x WHERE NOT hechos ? x.key
       OR jsonb_typeof(x.value) IS DISTINCT FROM 'string' OR btrim(x.value#>>'{}')='')
  THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','FACT_RESOLVER_BINDING_INVALID');END IF;
  IF jsonb_typeof(g->'moments') IS DISTINCT FROM 'array' OR jsonb_array_length(g->'moments')=0 THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason','MOMENTS_MISSING');END IF;
  matches:=0;disposition:='UNDETERMINED';
  FOR m IN SELECT value FROM jsonb_array_elements(g->'moments') LOOP
   ctx:=m->'context';
   IF jsonb_typeof(ctx) IS DISTINCT FROM 'object' OR NOT ctx ?& required_keys
     OR EXISTS(SELECT 1 FROM unnest(required_keys) k WHERE jsonb_typeof(ctx->k) IS DISTINCT FROM 'string' OR btrim(ctx->>k)='')
     OR (ctx->>'operation_revision_sha256') !~ '^[0-9a-f]{64}$'
     OR coalesce(m->>'disposition','') NOT IN ('APPLICABLE_DUE','NOT_DUE')
   THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','MOMENT_INVALID');END IF;
   IF ctx=p_contexto THEN matches:=matches+1;disposition:=m->>'disposition';END IF;
  END LOOP;
  IF matches<>1 THEN disposition:='UNDETERMINED';END IF;
  outcome:=outcome||jsonb_build_array(jsonb_build_object('condition_path',g->'condition_path',
    'disposition',disposition,'required_facts',CASE WHEN disposition='APPLICABLE_DUE' THEN hechos ELSE '[]'::jsonb END,
    'fact_resolver_refs',CASE WHEN disposition='APPLICABLE_DUE' THEN bindings ELSE '{}'::jsonb END));
 END LOOP;
 RETURN jsonb_build_object('status',CASE WHEN EXISTS(SELECT 1 FROM jsonb_array_elements(outcome) x
 WHERE x->>'disposition'='UNDETERMINED') THEN 'UNDETERMINED' ELSE 'SELECTED' END,
 'groups',outcome,'effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_aplicabilidad_grupos_v1(jsonb,jsonb,jsonb) FROM PUBLIC;

DO $test$
DECLARE c jsonb;meta jsonb;ctx jsonb;r jsonb;bad jsonb;z record;n int:=0;due int;u int;
BEGIN
 SELECT condicion INTO STRICT c FROM plataforma.nucleo_regla_versiones WHERE regla='CONTINUOUS_EXECUTION_ENFORCEMENT' AND version=1;
 -- All identities below are synthetic, never operational event contracts or authority.
 WITH contexts AS (
 SELECT e, jsonb_build_object('operation_code','FIXTURE_OP','operation_revision_sha256',repeat('a',64),
 'lifecycle_stage',e,'event_contract_ref','FIXTURE/'||e,'effect_scope','FIXTURE_ISOLATED') ctx
 FROM unnest(ARRAY['ADMISSION','DISPATCH','RESUME','CLOSE']) e),
 groups AS (
 SELECT path,fact,at_event FROM (VALUES
 ('["izq","izq"]'::jsonb,'next_eligible_step_dispatched','DISPATCH'),
 ('["izq","der"]'::jsonb,'authorized_executor_and_resume_bound','RESUME'),
 ('["der"]'::jsonb,'terminal_or_blocker_claim_valid','CLOSE')) g(path,fact,at_event))
 SELECT jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','groups',jsonb_agg(
 jsonb_build_object('condition_path',path,'fact_resolver_refs',jsonb_build_object(fact,'FIXTURE_RESOLVER/'||fact),
 'moments',(SELECT jsonb_agg(jsonb_build_object('context',contexts.ctx,'disposition',CASE WHEN contexts.e=groups.at_event THEN 'APPLICABLE_DUE' ELSE 'NOT_DUE' END) ORDER BY contexts.e) FROM contexts)) ORDER BY path)) INTO meta FROM groups;
 FOR z IN SELECT * FROM (VALUES ('ADMISSION',0,0),('DISPATCH',1,0),('RESUME',1,0),('CLOSE',1,0),('UNKNOWN',0,3)) t(event,expected_due,expected_unknown) LOOP
 ctx:=jsonb_build_object('operation_code','FIXTURE_OP','operation_revision_sha256',repeat('a',64),'lifecycle_stage',z.event,'event_contract_ref','FIXTURE/'||z.event,'effect_scope','FIXTURE_ISOLATED');
 r:=plataforma.nucleo_aplicabilidad_grupos_v1(c,meta,ctx);
 SELECT count(*) FILTER(WHERE value->>'disposition'='APPLICABLE_DUE'),count(*) FILTER(WHERE value->>'disposition'='UNDETERMINED') INTO due,u FROM jsonb_array_elements(r->'groups');
 IF due<>z.expected_due OR u<>z.expected_unknown OR r->>'effect_authority' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'MN2_SELECTION % %',z.event,r;END IF;
 n:=n+1;
 END LOOP;
 ctx:=jsonb_build_object('operation_code','FIXTURE_OP','operation_revision_sha256',repeat('a',64),'lifecycle_stage','DISPATCH','event_contract_ref','FIXTURE/DISPATCH','effect_scope','FIXTURE_ISOLATED');
 r:=plataforma.nucleo_aplicabilidad_grupos_v1(c,meta,ctx-'event_contract_ref');
 IF r->>'reason' IS DISTINCT FROM 'INCOMPLETE_CONTEXT' THEN RAISE EXCEPTION 'MN2_INCOMPLETE_CONTEXT %',r;END IF;n:=n+1;
 r:=plataforma.nucleo_aplicabilidad_grupos_v1(c,meta,jsonb_set(ctx,'{operation_revision_sha256}',to_jsonb(repeat('b',64))));
 IF r->>'status' IS DISTINCT FROM 'UNDETERMINED' THEN RAISE EXCEPTION 'MN2_WRONG_REVISION %',r;END IF;n:=n+1;
 bad:=jsonb_set(meta,'{groups,0,fact_resolver_refs}','{}'::jsonb);
 r:=plataforma.nucleo_aplicabilidad_grupos_v1(c,bad,ctx);
 IF r->>'reason' IS DISTINCT FROM 'FACT_RESOLVER_BINDING_INVALID' THEN RAISE EXCEPTION 'MN2_MISSING_BINDING %',r;END IF;n:=n+1;
 bad:=jsonb_set(meta,'{groups,0,moments}',(meta#>'{groups,0,moments}')||jsonb_build_array(jsonb_build_object('context',ctx,'disposition','APPLICABLE_DUE')));
 r:=plataforma.nucleo_aplicabilidad_grupos_v1(c,bad,ctx);
 IF r->>'status' IS DISTINCT FROM 'UNDETERMINED' THEN RAISE EXCEPTION 'MN2_AMBIGUOUS_MOMENT %',r;END IF;n:=n+1;
 -- Same selector, new declarative rule shape, no Harness change.
 c:='{"op":"!=","izq":{"hecho":"new_fixture_fact"},"der":{"lit":true}}';
 meta:=jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','groups',jsonb_build_array(jsonb_build_object('condition_path','[]'::jsonb,'fact_resolver_refs',jsonb_build_object('new_fixture_fact','FIXTURE_RESOLVER/NEW'),'moments',jsonb_build_array(jsonb_build_object('context',ctx,'disposition','APPLICABLE_DUE')))));
 r:=plataforma.nucleo_aplicabilidad_grupos_v1(c,meta,ctx);
 IF r->>'status' IS DISTINCT FROM 'SELECTED' OR r#>>'{groups,0,required_facts,0}' IS DISTINCT FROM 'new_fixture_fact' OR plataforma.nucleo_eval_v1(c,'{"new_fixture_fact":false}') IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'MN2_NEW_DECLARATIVE_RULE %',r;END IF;n:=n+1;
 IF n<>10 THEN RAISE EXCEPTION 'MN2_SELECTION_COUNT %',n;END IF;
 RAISE NOTICE 'MN2_SELECTION_PASS %/10',n;
END $test$;
ROLLBACK;

-- Version hash binding experiment (only on this disposable PG17).
BEGIN;
DO $preflight$
BEGIN
 IF encode(sha256(convert_to(pg_get_functiondef('plataforma.nucleo_hash_paquete_v1(text,integer)'::regprocedure),'UTF8')),'hex') IS DISTINCT FROM 'ff49e2076d7e9fa34cf9dc34ddd3a3c151ec4921b8e8cd9cefdd751693f011d2' THEN RAISE EXCEPTION 'MN2_HASH_SOURCE_DRIFT';END IF;
 IF encode(sha256(convert_to(pg_get_functiondef('plataforma.nucleo_regla_proponer_v1(jsonb,boolean)'::regprocedure),'UTF8')),'hex') IS DISTINCT FROM 'b7377f9fae26d3527e5424b493b05ed48c71caaef521066c7b93e63e1a8c29e0' THEN RAISE EXCEPTION 'MN2_PROPOSAL_SOURCE_DRIFT';END IF;
 IF EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones WHERE ficha ? 'aplicabilidad') THEN RAISE EXCEPTION 'MN2_EXISTING_METADATA';END IF;
END $preflight$;
CREATE TEMP TABLE mn2_hash_before ON COMMIT DROP AS SELECT regla,version,plataforma.nucleo_hash_paquete_v1(regla,version) digest FROM plataforma.nucleo_regla_versiones;
CREATE OR REPLACE FUNCTION plataforma.nucleo_hash_paquete_v1(p_regla text,p_version integer)
RETURNS text LANGUAGE sql STABLE SET search_path TO pg_catalog,plataforma AS $fn$
WITH base AS (
 SELECT v.ficha,v.plazo_dias,encode(sha256(convert_to(v.hash||'|'||COALESCE((SELECT string_agg(t.n||':'||COALESCE(t.casuistica,'')||':'||t.entrada::text||':'||t.esperado::text,'|' ORDER BY t.n) FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=v.regla AND t.version=v.version),''),'UTF8')),'hex') legacy_digest
 FROM plataforma.nucleo_regla_versiones v WHERE v.regla=p_regla AND v.version=p_version)
SELECT CASE WHEN ficha ? 'aplicabilidad' THEN encode(sha256(convert_to(jsonb_build_object('hash_contract','NUCLEO_PACKAGE_APPLICABILITY_V1','domain','plataforma','legacy_digest',legacy_digest,'ficha',ficha,'plazo_dias',plazo_dias)::text,'UTF8')),'hex') ELSE legacy_digest END FROM base
$fn$;
DO $patch$
DECLARE f text;old_anchor text:=$old$        AND (v_tipo='CAMBIO' OR (v_nodo0 IS NOT DISTINCT FROM v_alc AND v_modo0 IS NOT DISTINCT FROM upper(p->>'modo'))) THEN$old$;
new_anchor text:=$new$        AND (v_tipo='CAMBIO' OR (v_nodo0 IS NOT DISTINCT FROM v_alc AND v_modo0 IS NOT DISTINCT FROM upper(p->>'modo')))
        AND (v_ultima.ficha->'aplicabilidad') IS NOT DISTINCT FROM (p->'aplicabilidad') THEN$new$;
BEGIN
 f:=pg_get_functiondef('plataforma.nucleo_regla_proponer_v1(jsonb,boolean)'::regprocedure);
 IF (length(f)-length(replace(f,old_anchor,'')))/length(old_anchor)<>1 THEN RAISE EXCEPTION 'MN2_PATCH_ANCHOR_NOT_UNIQUE';END IF;
 EXECUTE replace(f,old_anchor,new_anchor);
END $patch$;
DO $test$
DECLARE p jsonb;a jsonb;r jsonb;h1 text;h2 text;vh1 text;vh2 text;v1 int;v2 int;n int:=0;
BEGIN
 IF EXISTS(SELECT 1 FROM mn2_hash_before b WHERE plataforma.nucleo_hash_paquete_v1(b.regla,b.version) IS DISTINCT FROM b.digest) THEN RAISE EXCEPTION 'MN2_LEGACY_HASH_DRIFT';END IF;n:=n+1;
 SELECT v.ficha||jsonb_build_object('tipo','CAMBIO','pruebas',(SELECT jsonb_agg(jsonb_build_object('casuistica',t.casuistica,'entrada',t.entrada,'esperado',t.esperado) ORDER BY t.n) FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=v.regla AND t.version=v.version)) INTO STRICT p FROM plataforma.nucleo_regla_versiones v WHERE v.regla='CONTINUOUS_EXECUTION_ENFORCEMENT' AND v.version=1;
 r:=plataforma.nucleo_regla_proponer_v1(p,false);
 IF r->>'resultado' IS DISTINCT FROM 'RECHAZADA' OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r->'controles') c WHERE c->>'detalle' LIKE 'SIN_CAMBIOS:%') THEN RAISE EXCEPTION 'MN2_IDENTICAL_CHANGE_NOT_REJECTED %',r;END IF;n:=n+1;
 a:=jsonb_build_object('fixture_only',true,'marker','A');
 BEGIN
 r:=plataforma.nucleo_regla_proponer_v1(p||jsonb_build_object('aplicabilidad',a),true);
 IF r->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'MN2_FIXTURE_A %',r;END IF;
 v1:=(r->>'version')::int;SELECT hash INTO STRICT vh1 FROM plataforma.nucleo_regla_versiones WHERE regla=p->>'codigo' AND version=v1;
 h1:=plataforma.nucleo_hash_paquete_v1(p->>'codigo',v1);
 RAISE EXCEPTION USING ERRCODE='PZ001',MESSAGE='ROLLBACK_FIXTURE_A';
 EXCEPTION WHEN SQLSTATE 'PZ001' THEN NULL;END;n:=n+1;
 BEGIN
 r:=plataforma.nucleo_regla_proponer_v1(p||jsonb_build_object('aplicabilidad',a||'{"marker":"B"}'::jsonb),true);
 IF r->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'MN2_FIXTURE_B %',r;END IF;
 v2:=(r->>'version')::int;SELECT hash INTO STRICT vh2 FROM plataforma.nucleo_regla_versiones WHERE regla=p->>'codigo' AND version=v2;
 h2:=plataforma.nucleo_hash_paquete_v1(p->>'codigo',v2);
 RAISE EXCEPTION USING ERRCODE='PZ002',MESSAGE='ROLLBACK_FIXTURE_B';
 EXCEPTION WHEN SQLSTATE 'PZ002' THEN NULL;END;n:=n+1;
 IF v1 IS NULL OR v2 IS DISTINCT FROM v1 OR vh1 IS NULL OR vh2 IS DISTINCT FROM vh1 OR h1 IS NULL OR h2 IS NULL OR h1=h2 THEN RAISE EXCEPTION 'MN2_METADATA_HASH_NOT_BOUND';END IF;n:=n+1;
 IF EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones v WHERE v.regla=p->>'codigo' AND v.estado='CANDIDATA') THEN RAISE EXCEPTION 'MN2_FIXTURE_RESIDUE';END IF;n:=n+1;
 IF EXISTS(SELECT 1 FROM mn2_hash_before b WHERE plataforma.nucleo_hash_paquete_v1(b.regla,b.version) IS DISTINCT FROM b.digest) THEN RAISE EXCEPTION 'MN2_POST_TEST_HASH_DRIFT';END IF;n:=n+1;
 IF n<>7 THEN RAISE EXCEPTION 'MN2_HASH_COUNT';END IF;
 RAISE NOTICE 'MN2_HASH_BINDING_PASS %/7',n;
END $test$;

-- MN2-E: integrate the previously verified primitive with the canonical
-- effective-node lookup. Reuse the functions in the same isolated transaction
-- as the hash change; no operational publication or external grants.
CREATE FUNCTION plataforma.nucleo_particion_condicion_valida_v1(p_condicion jsonb,p_paths jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER
SET search_path TO pg_catalog,plataforma AS $fn$
DECLARE x jsonb;k jsonb;
BEGIN
 IF jsonb_typeof(p_condicion) IS DISTINCT FROM 'object' OR jsonb_typeof(p_paths) IS DISTINCT FROM 'array' THEN RETURN false; END IF;
 IF jsonb_array_length(p_paths)=0 THEN RETURN false; END IF;
 FOR x IN SELECT value FROM jsonb_array_elements(p_paths) LOOP
  IF jsonb_typeof(x) IS DISTINCT FROM 'array' THEN RETURN false; END IF;
  FOR k IN SELECT value FROM jsonb_array_elements(x) LOOP
   IF k NOT IN ('"izq"'::jsonb,'"der"'::jsonb) THEN RETURN false; END IF;
  END LOOP;
 END LOOP;
 RETURN (WITH RECURSIVE tree(path,ast) AS (
 SELECT ARRAY[]::text[],p_condicion UNION ALL
 SELECT t.path||e.k,t.ast->e.k FROM tree t CROSS JOIN (VALUES ('izq'),('der')) e(k) WHERE t.ast->>'op'='o'
 ), leaves AS (SELECT path FROM tree WHERE ast->>'op' IS DISTINCT FROM 'o'),
 b AS (SELECT ARRAY(SELECT jsonb_array_elements_text(x.p)) path FROM jsonb_array_elements(p_paths) x(p))
 SELECT NOT EXISTS(SELECT 1 FROM tree WHERE jsonb_typeof(ast) IS DISTINCT FROM 'object')
 AND NOT EXISTS(SELECT 1 FROM b WHERE NOT EXISTS(SELECT 1 FROM tree t WHERE t.path=b.path))
 AND NOT EXISTS(SELECT 1 FROM leaves l WHERE (SELECT count(*) FROM b WHERE cardinality(b.path)=0 OR l.path[1:cardinality(b.path)]=b.path)<>1));
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_particion_condicion_valida_v1(jsonb,jsonb) FROM PUBLIC;


-- Generic selectors are explicit, not implicit wildcard inference.
-- Match shared stage/event contract digest and domain/effect. Operation
-- identity/revision is still carried and hashed by the request/package.
-- Existing exact selector format is preserved unchanged.
CREATE FUNCTION plataforma.nucleo_momento_coincide_v1(p_selector jsonb,p_contexto jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path TO pg_catalog AS $fn$
DECLARE required0 text[]:=ARRAY['lifecycle_stage','event_contract_ref','event_contract_sha256','domain','effect_scope'];
BEGIN
 IF jsonb_typeof(p_selector) IS DISTINCT FROM 'object' OR jsonb_typeof(p_contexto) IS DISTINCT FROM 'object' THEN RETURN false;END IF;
 IF NOT p_selector ? 'selector_kind' THEN RETURN p_selector=p_contexto;END IF;
 IF p_selector->>'selector_kind' IS DISTINCT FROM 'SHARED_EVENT_CONTRACT'
 OR NOT p_selector ?& required0 OR (SELECT count(*) FROM jsonb_object_keys(p_selector))<>6
 OR EXISTS(SELECT 1 FROM unnest(required0) k WHERE jsonb_typeof(p_selector->k) IS DISTINCT FROM 'string' OR nullif(btrim(p_selector->>k),'') IS NULL)
 OR coalesce(p_selector->>'event_contract_sha256','') !~ '^[0-9a-f]{64}$'
 OR coalesce(p_contexto->>'operation_revision_sha256','') !~ '^[0-9a-f]{64}$'
 OR nullif(btrim(p_contexto->>'operation_code'),'') IS NULL
 THEN RETURN false;END IF;
 RETURN NOT EXISTS(SELECT 1 FROM unnest(required0) k WHERE p_selector->k IS DISTINCT FROM p_contexto->k);
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_momento_coincide_v1(jsonb,jsonb) FROM PUBLIC;

CREATE FUNCTION plataforma.nucleo_aplicabilidad_grupos_v1(p_condicion jsonb,p_metadata jsonb,p_contexto jsonb)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER
SET search_path TO pg_catalog,plataforma AS $fn$
DECLARE g jsonb;m jsonb;paths jsonb;sub jsonb;hechos jsonb;bindings jsonb;
        ctx jsonb;matches int;disposition text;outcome jsonb:='[]'::jsonb;
        required_keys text[]:=ARRAY['operation_code','operation_revision_sha256','lifecycle_stage','event_contract_ref','effect_scope'];
BEGIN
 IF jsonb_typeof(p_metadata) IS DISTINCT FROM 'object'
 OR jsonb_typeof(p_metadata->'groups') IS DISTINCT FROM 'array'
 OR jsonb_typeof(p_contexto) IS DISTINCT FROM 'object'
 OR p_metadata->>'schema_version' IS DISTINCT FROM 'NUCLEO_APPLICABILITY_V1'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','INVALID_CONTRACT_OR_CONTEXT');END IF;
 IF NOT p_contexto ?& required_keys OR EXISTS(SELECT 1 FROM unnest(required_keys) k
 WHERE jsonb_typeof(p_contexto->k) IS DISTINCT FROM 'string' OR btrim(p_contexto->>k)='')
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','INCOMPLETE_CONTEXT');END IF;
 IF (p_contexto->>'operation_revision_sha256') !~ '^[0-9a-f]{64}$' THEN
 RETURN jsonb_build_object('status','UNDETERMINED','reason','INVALID_REVISION');END IF;
 SELECT jsonb_agg(value->'condition_path') INTO paths FROM jsonb_array_elements(p_metadata->'groups');
 -- Use the same structural partition helper tested in MN2-B.
 IF NOT plataforma.nucleo_particion_condicion_valida_v1(p_condicion,paths) THEN
 RETURN jsonb_build_object('status','UNDETERMINED','reason','INVALID_PARTITION');END IF;
 FOR g IN SELECT value FROM jsonb_array_elements(p_metadata->'groups') LOOP
  sub:=p_condicion#>ARRAY(SELECT jsonb_array_elements_text(g->'condition_path'));
  SELECT coalesce(jsonb_agg(DISTINCT value),'[]'::jsonb) INTO hechos
  FROM jsonb_path_query(sub,'$.**.hecho') x(value);
  bindings:=g->'fact_resolver_refs';
  IF jsonb_typeof(bindings) IS DISTINCT FROM 'object' OR
    EXISTS(SELECT 1 FROM jsonb_array_elements_text(hechos) h WHERE NOT bindings ? h) OR
    EXISTS(SELECT 1 FROM jsonb_each(bindings) x WHERE NOT hechos ? x.key
       OR jsonb_typeof(x.value) IS DISTINCT FROM 'string' OR btrim(x.value#>>'{}')='')
  THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','FACT_RESOLVER_BINDING_INVALID');END IF;
  IF jsonb_typeof(g->'moments') IS DISTINCT FROM 'array' OR jsonb_array_length(g->'moments')=0 THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason','MOMENTS_MISSING');END IF;
  matches:=0;disposition:='UNDETERMINED';
  FOR m IN SELECT value FROM jsonb_array_elements(g->'moments') LOOP
   ctx:=m->'context';
   IF jsonb_typeof(ctx) IS DISTINCT FROM 'object' OR coalesce(m->>'disposition','') NOT IN ('APPLICABLE_DUE','NOT_DUE')
   THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','MOMENT_INVALID');END IF;
   IF ctx ? 'selector_kind' THEN
    -- Validate declared selector shape without relying on the current caller.
    IF NOT plataforma.nucleo_momento_coincide_v1(ctx,ctx||jsonb_build_object('operation_code','SHAPE_ONLY','operation_revision_sha256',repeat('0',64)))
    THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','MOMENT_INVALID');END IF;
   ELSIF NOT ctx ?& required_keys OR EXISTS(SELECT 1 FROM unnest(required_keys) k WHERE jsonb_typeof(ctx->k) IS DISTINCT FROM 'string' OR btrim(ctx->>k)='')
     OR (ctx->>'operation_revision_sha256') !~ '^[0-9a-f]{64}$'
   THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','MOMENT_INVALID');END IF;
   IF plataforma.nucleo_momento_coincide_v1(ctx,p_contexto) THEN matches:=matches+1;disposition:=m->>'disposition';END IF;
  END LOOP;
  IF matches<>1 THEN disposition:='UNDETERMINED';END IF;
  outcome:=outcome||jsonb_build_array(jsonb_build_object('condition_path',g->'condition_path',
    'disposition',disposition,'required_facts',CASE WHEN disposition='APPLICABLE_DUE' THEN hechos ELSE '[]'::jsonb END,
    'fact_resolver_refs',CASE WHEN disposition='APPLICABLE_DUE' THEN bindings ELSE '{}'::jsonb END));
 END LOOP;
 RETURN jsonb_build_object('status',CASE WHEN EXISTS(SELECT 1 FROM jsonb_array_elements(outcome) x
 WHERE x->>'disposition'='UNDETERMINED') THEN 'UNDETERMINED' ELSE 'SELECTED' END,
 'groups',outcome,'effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_aplicabilidad_grupos_v1(jsonb,jsonb,jsonb) FROM PUBLIC;


CREATE FUNCTION plataforma.nucleo_aplicabilidad_current_v1(p_nodo text,p_fecha timestamptz,p_contexto jsonb)
RETURNS TABLE(regla text,version integer,digest text,estado_aplicabilidad text,detalle jsonb)
LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma AS $fn$
DECLARE v record; v_prev record; nprev int; r jsonb; h text; reason text;
BEGIN
 IF p_fecha IS NULL THEN RAISE EXCEPTION 'MN2_CLOCK_REQUIRED';END IF;
 FOR v IN SELECT e.regla,e.version,e.conflicto,x.estado,x.exigible_desde,x.condicion,x.ficha,x.publicada_desde
 FROM plataforma.nucleo_reglas_efectivas_v1(p_nodo,p_fecha) e
 JOIN plataforma.nucleo_regla_versiones x ON x.regla=e.regla AND x.version=e.version
 LOOP
  -- Existing node authority remains the only spatial selection mechanism.
  IF v.estado IS DISTINCT FROM 'PUBLICADA' THEN CONTINUE;END IF;
  h:=plataforma.nucleo_hash_paquete_v1(v.regla,v.version);
  reason:=NULL;r:=NULL;
  IF v.conflicto='MISMO_NIVEL' THEN reason:='SPATIAL_CONFLICT';
  ELSIF v.exigible_desde IS NULL THEN reason:='ENFORCEABILITY_UNKNOWN';
  ELSIF v.exigible_desde>p_fecha THEN
   -- Same rule identity/node; walk only the exact prior publication chain.
   -- No reinstatement across retirement or an ambiguous predecessor.
   LOOP
    -- Publication uses transaction now(); several successive versions can
    -- share it. Version identity orders the single canonical publication chain.
    SELECT max(prev.version) INTO nprev FROM plataforma.nucleo_regla_versiones prev
     WHERE prev.regla=v.regla AND prev.version<v.version AND prev.estado='PUBLICADA';
    IF nprev IS NULL THEN
     r:=jsonb_build_object('status','NOT_DUE','reason','BEFORE_ENFORCEABLE_AT','effect_authority',false);EXIT;
    END IF;
    SELECT prev.regla,prev.version,v.conflicto,prev.estado,prev.exigible_desde,
      prev.condicion,prev.ficha,prev.publicada_desde INTO v_prev
    FROM plataforma.nucleo_regla_versiones prev
    WHERE prev.regla=v.regla AND prev.version=nprev AND prev.estado='PUBLICADA'
      AND prev.publicada_desde<=p_fecha AND prev.vigente_hasta=v.publicada_desde;
    IF NOT FOUND THEN reason:='PREDECESSOR_CHAIN_NOT_BOUND';EXIT;END IF;
    -- Multiple nonempty intervals ending at this boundary imply overlap,
    -- unlike a valid sequence of zero-length publications in one transaction.
    IF (SELECT count(*) FROM plataforma.nucleo_regla_versiones prev
        WHERE prev.regla=v.regla AND prev.version<v.version AND prev.estado='PUBLICADA'
          AND prev.vigente_hasta=v.publicada_desde
          AND prev.publicada_desde<prev.vigente_hasta)>1
    THEN reason:='AMBIGUOUS_PREDECESSOR';EXIT;END IF;
    v:=v_prev;h:=plataforma.nucleo_hash_paquete_v1(v.regla,v.version);
    IF v.exigible_desde IS NULL THEN reason:='ENFORCEABILITY_UNKNOWN';EXIT;END IF;
    IF v.exigible_desde<=p_fecha THEN
     IF NOT v.ficha ? 'aplicabilidad' THEN reason:='APPLICABILITY_NOT_BOUND';
     ELSE r:=plataforma.nucleo_aplicabilidad_grupos_v1(v.condicion,v.ficha->'aplicabilidad',p_contexto)
       ||jsonb_build_object('transition','PREDECESSOR_UNTIL_SUCCESSOR_DUE','effect_authority',false);
     END IF;EXIT;
    END IF;
   END LOOP;
  ELSIF NOT v.ficha ? 'aplicabilidad' THEN reason:='APPLICABILITY_NOT_BOUND';
  ELSE r:=plataforma.nucleo_aplicabilidad_grupos_v1(v.condicion,v.ficha->'aplicabilidad',p_contexto);
  END IF;
  IF reason IS NOT NULL THEN r:=jsonb_build_object('status','UNDETERMINED','reason',reason,'effect_authority',false);END IF;
  RETURN QUERY SELECT v.regla,v.version,h,r->>'status',r;
 END LOOP;
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_aplicabilidad_current_v1(text,timestamptz,jsonb) FROM PUBLIC;

DO $test$
DECLARE base jsonb;meta jsonb;ctx jsonb;ctx_adm jsonb;r jsonb;e jsonb;pts jsonb;v record;
 before_version int;before_digest text;baseline int;n int:=0;rejected boolean:=false;
BEGIN
 ctx:=jsonb_build_object('operation_code','FIXTURE_OP','operation_revision_sha256',repeat('a',64),
 'lifecycle_stage','DISPATCH','event_contract_ref','FIXTURE/DISPATCH','effect_scope','FIXTURE_ISOLATED');
 ctx_adm:=ctx||'{"lifecycle_stage":"ADMISSION","event_contract_ref":"FIXTURE/ADMISSION"}'::jsonb;
 SELECT count(*) INTO baseline FROM plataforma.nucleo_reglas_efectivas_v1('GLOBAL',now());
 IF baseline=0 OR (SELECT count(*) FROM plataforma.nucleo_aplicabilidad_current_v1('GLOBAL',now(),ctx))<>baseline THEN RAISE EXCEPTION 'MN2_CURRENT_NODE_COVERAGE';END IF;n:=n+1;
 IF EXISTS(SELECT 1 FROM plataforma.nucleo_aplicabilidad_current_v1('GLOBAL',now(),ctx) WHERE estado_aplicabilidad<>'UNDETERMINED') THEN RAISE EXCEPTION 'MN2_UNBOUND_LEGACY_NOT_UNKNOWN';END IF;n:=n+1;
 BEGIN PERFORM * FROM plataforma.nucleo_aplicabilidad_current_v1('ZZT-ABSENT-MN2',now(),ctx);
 EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT LIKE 'NUCLEO_NODO_INEXISTENTE:%' THEN RAISE;END IF;rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'MN2_NODE_NOT_VALIDATED';END IF;n:=n+1;
 SELECT x.version,x.ficha||jsonb_build_object('tipo','CAMBIO','pruebas',(SELECT jsonb_agg(jsonb_build_object('casuistica',t.casuistica,'entrada',t.entrada,'esperado',t.esperado) ORDER BY t.n) FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=x.regla AND t.version=x.version))
 INTO STRICT before_version,base FROM plataforma.nucleo_regla_versiones x WHERE x.regla='CONTINUOUS_EXECUTION_ENFORCEMENT' AND x.estado='PUBLICADA' AND x.vigente_hasta IS NULL;
 before_digest:=plataforma.nucleo_hash_paquete_v1(base->>'codigo',before_version);
 WITH groups AS (SELECT * FROM (VALUES
 ('["izq","izq"]'::jsonb,'next_eligible_step_dispatched',true),
 ('["izq","der"]'::jsonb,'authorized_executor_and_resume_bound',false),
 ('["der"]'::jsonb,'terminal_or_blocker_claim_valid',false)) g(path,fact,due))
 SELECT jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','groups',jsonb_agg(jsonb_build_object(
 'condition_path',path,'fact_resolver_refs',jsonb_build_object(fact,'FIXTURE_RESOLVER/'||fact),
 'moments',jsonb_build_array(jsonb_build_object('context',ctx,'disposition',CASE WHEN due THEN 'APPLICABLE_DUE' ELSE 'NOT_DUE' END),
 jsonb_build_object('context',ctx_adm,'disposition','NOT_DUE'))) ORDER BY path)) INTO meta FROM groups;
 r:=plataforma.nucleo_regla_proponer_v1(base||jsonb_build_object('aplicabilidad',meta,'plazo_dias',0),true);
 IF r->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'MN2_CURRENT_FIXTURE_CANDIDATE %',r;END IF;
 IF EXISTS(SELECT 1 FROM plataforma.nucleo_aplicabilidad_current_v1('GLOBAL',now(),ctx) a WHERE a.regla=base->>'codigo' AND a.version<>before_version) THEN RAISE EXCEPTION 'MN2_CANDIDATE_VISIBLE';END IF;n:=n+1;
 -- Fixture-only publication inside ROLLBACK, using the existing test oracle.
 e:=plataforma.nucleo_regla_evaluar_v1(base->>'codigo',false);
 SELECT jsonb_object_agg(codigo,jsonb_build_object('puntaje',1)) INTO pts FROM plataforma.nucleo_rubrica WHERE estado='ACTIVO';
 PERFORM plataforma.nucleo_juicio_registrar_v1(jsonb_build_object('regla',base->>'codigo','hash_evaluado',e->>'hash_paquete','veredicto','PASS','juez','AUTOTEST','modo','CONTEXTO_ACTUAL','revisor_es_productor',true,'llamadas_modelo',0,'evidencia_ref','sandbox fixture MN2-E','puntajes',pts));
 e:=plataforma.nucleo_regla_promover_v1(base->>'codigo');
 IF e->>'resultado' IS DISTINCT FROM 'PROMOVIDA_AUTO' THEN RAISE EXCEPTION 'MN2_CURRENT_FIXTURE_PROMOTION %',e;END IF;
 SELECT * INTO STRICT v FROM plataforma.nucleo_aplicabilidad_current_v1('GLOBAL',now(),ctx) a WHERE a.regla=base->>'codigo';
 IF v.version<>before_version+1 OR v.estado_aplicabilidad IS DISTINCT FROM 'SELECTED'
 OR (SELECT count(*) FROM jsonb_array_elements(v.detalle->'groups') g WHERE g->>'disposition'='APPLICABLE_DUE')<>1
 OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v.detalle->'groups') g WHERE g->>'disposition'='APPLICABLE_DUE' AND g->'required_facts'='["next_eligible_step_dispatched"]'::jsonb)
 THEN RAISE EXCEPTION 'MN2_CURRENT_DISPATCH %',row_to_json(v);END IF;n:=n+1;
 SELECT * INTO STRICT v FROM plataforma.nucleo_aplicabilidad_current_v1('GLOBAL',now(),ctx_adm) a WHERE a.regla=base->>'codigo';
 IF v.estado_aplicabilidad IS DISTINCT FROM 'SELECTED' OR EXISTS(SELECT 1 FROM jsonb_array_elements(v.detalle->'groups') g WHERE g->>'disposition'<>'NOT_DUE') THEN RAISE EXCEPTION 'MN2_CURRENT_ADMISSION %',row_to_json(v);END IF;n:=n+1;
 SELECT * INTO STRICT v FROM plataforma.nucleo_aplicabilidad_current_v1('GLOBAL',now(),ctx||'{"event_contract_ref":"FIXTURE/UNKNOWN"}'::jsonb) a WHERE a.regla=base->>'codigo';
 IF v.estado_aplicabilidad IS DISTINCT FROM 'UNDETERMINED' THEN RAISE EXCEPTION 'MN2_CURRENT_UNKNOWN %',row_to_json(v);END IF;n:=n+1;
 IF plataforma.nucleo_hash_paquete_v1(base->>'codigo',before_version) IS DISTINCT FROM before_digest THEN RAISE EXCEPTION 'MN2_CURRENT_HISTORIC_DRIFT';END IF;n:=n+1;
 IF n<>8 THEN RAISE EXCEPTION 'MN2_CURRENT_COUNT %',n;END IF;
 RAISE NOTICE 'MN2_CURRENT_PASS %/8',n;
END $test$;

-- MN2-F: positive transition and type-checked consumption of facts.
-- Selection and evaluator run only against a version read from the nucleus.
-- Input values below are test fixtures, not verified provider receipts.
CREATE FUNCTION plataforma.nucleo_aplicabilidad_resultado_v1(p_nodo text,p_fecha timestamptz,p_contexto jsonb,
 p_regla text,p_version integer,p_digest text,p_path jsonb,p_hechos jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma AS $fn$
DECLARE x record; g jsonb; c jsonb; fact text; typ text; val jsonb;
BEGIN
 SELECT * INTO x FROM plataforma.nucleo_aplicabilidad_current_v1(p_nodo,p_fecha,p_contexto) a
 WHERE a.regla=p_regla AND a.version=p_version AND a.digest=p_digest;
 IF NOT FOUND OR x.estado_aplicabilidad IS DISTINCT FROM 'SELECTED' THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason','EXACT_CURRENT_SELECTION_REQUIRED','effect_authority',false);END IF;
 SELECT value INTO g FROM jsonb_array_elements(x.detalle->'groups') WHERE value->'condition_path'=p_path;
 IF g IS NULL THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','GROUP_UNKNOWN','effect_authority',false);END IF;
 IF g->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE' THEN
  RETURN jsonb_build_object('status',g->>'disposition','effect_authority',false);END IF;
 IF jsonb_typeof(p_hechos) IS DISTINCT FROM 'object' THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason','FACT_OBJECT_REQUIRED','effect_authority',false);END IF;
 SELECT condicion#>ARRAY(SELECT jsonb_array_elements_text(p_path)) INTO STRICT c
 FROM plataforma.nucleo_regla_versiones WHERE regla=p_regla AND version=p_version AND estado='PUBLICADA';
 -- No latest-parameter substitution for a pinned/reference evaluation.
 IF jsonb_path_exists(c,'$.**.param') THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PARAMETER_REFERENCE_REQUIRED','effect_authority',false);END IF;
 FOR fact IN SELECT jsonb_array_elements_text(g->'required_facts') LOOP
  SELECT tipo_dato INTO typ FROM plataforma.nucleo_hechos WHERE codigo=fact;
  val:=p_hechos->fact;
  IF typ IS NULL OR val IS NULL OR val='null'::jsonb OR
      jsonb_typeof(val) IS DISTINCT FROM (CASE typ WHEN 'text' THEN 'string' ELSE typ END)
  THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','FACT_MISSING_OR_TYPE_INVALID','fact',fact,'effect_authority',false);END IF;
 END LOOP;
 val:=plataforma.nucleo_eval_v1(c,p_hechos);
 IF jsonb_typeof(val) IS DISTINCT FROM 'boolean' THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','NON_BOOLEAN_CONDUCTA','effect_authority',false);END IF;
 RETURN jsonb_build_object('status',CASE WHEN val='true'::jsonb THEN 'VIOLATION' ELSE 'GROUP_COMPLIANT' END,
 'rule',p_regla,'version',p_version,'digest',p_digest,'condition_path',p_path,
 'fact_authority_verified',false,'effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_aplicabilidad_resultado_v1(text,timestamptz,jsonb,text,integer,text,jsonb,jsonb) FROM PUBLIC;
DO $test$
DECLARE base jsonb;meta jsonb;ctx jsonb;ctx_adm jsonb;e jsonb;r jsonb;pts jsonb;v record;
 ver int;h text;future_ver int;future_h text;due_at timestamptz;n int:=0;z record;
BEGIN
 ctx:=jsonb_build_object('operation_code','FIXTURE_OP','operation_revision_sha256',repeat('a',64),
 'lifecycle_stage','DISPATCH','event_contract_ref','FIXTURE/DISPATCH','effect_scope','FIXTURE_ISOLATED');
 ctx_adm:=ctx||'{"lifecycle_stage":"ADMISSION","event_contract_ref":"FIXTURE/ADMISSION"}'::jsonb;
 SELECT x.version,x.ficha||jsonb_build_object('tipo','CAMBIO','pruebas',(SELECT jsonb_agg(jsonb_build_object('casuistica',t.casuistica,'entrada',t.entrada,'esperado',t.esperado) ORDER BY t.n) FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=x.regla AND t.version=x.version))
 INTO STRICT ver,base FROM plataforma.nucleo_regla_versiones x WHERE x.regla='CONTINUOUS_EXECUTION_ENFORCEMENT' AND x.estado='PUBLICADA' AND x.vigente_hasta IS NULL;
 h:=plataforma.nucleo_hash_paquete_v1(base->>'codigo',ver);meta:=base->'aplicabilidad';
 FOR z IN SELECT * FROM (VALUES
 ('observed_true','{"next_eligible_step_dispatched":true}'::jsonb,'GROUP_COMPLIANT'),
 ('observed_false','{"next_eligible_step_dispatched":false}'::jsonb,'VIOLATION'),
 ('missing','{}'::jsonb,'UNDETERMINED'),
 ('null','{"next_eligible_step_dispatched":null}'::jsonb,'UNDETERMINED'),
 ('wrong_type','{"next_eligible_step_dispatched":"true"}'::jsonb,'UNDETERMINED')) t(id,facts,expected)
 LOOP
  r:=plataforma.nucleo_aplicabilidad_resultado_v1('GLOBAL',now(),ctx,base->>'codigo',ver,h,'["izq","izq"]',z.facts);
  IF r->>'status' IS DISTINCT FROM z.expected OR r->>'effect_authority' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'MN2_FACT_% %',z.id,r;END IF;n:=n+1;
 END LOOP;
 r:=plataforma.nucleo_aplicabilidad_resultado_v1('GLOBAL',now(),ctx_adm,base->>'codigo',ver,h,'["izq","izq"]','{}');
 IF r->>'status' IS DISTINCT FROM 'NOT_DUE' THEN RAISE EXCEPTION 'MN2_FUTURE_FACT_REQUIRED %',r;END IF;n:=n+1;
 r:=plataforma.nucleo_aplicabilidad_resultado_v1('GLOBAL',now(),ctx,base->>'codigo',ver,repeat('0',64),'["izq","izq"]','{"next_eligible_step_dispatched":true}');
 IF r->>'status' IS DISTINCT FROM 'UNDETERMINED' THEN RAISE EXCEPTION 'MN2_FACT_DIGEST_INVALID %',r;END IF;n:=n+1;
 -- The changed metadata is intentionally test-only. New version is published
 -- via actual fixture gates but not immediately enforceable.
 meta:=meta||jsonb_build_object('fixture_revision','FUTURE');
 r:=plataforma.nucleo_regla_proponer_v1(base||jsonb_build_object('aplicabilidad',meta,'plazo_dias',1),true);
 IF r->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'MN2_FUTURE_CANDIDATE %',r;END IF;
 future_ver:=(r->>'version')::int;
 e:=plataforma.nucleo_regla_evaluar_v1(base->>'codigo',false);
 SELECT jsonb_object_agg(codigo,jsonb_build_object('puntaje',1)) INTO pts FROM plataforma.nucleo_rubrica WHERE estado='ACTIVO';
 PERFORM plataforma.nucleo_juicio_registrar_v1(jsonb_build_object('regla',base->>'codigo','hash_evaluado',e->>'hash_paquete','veredicto','PASS','juez','AUTOTEST','modo','CONTEXTO_ACTUAL','revisor_es_productor',true,'llamadas_modelo',0,'evidencia_ref','sandbox fixture MN2-F','puntajes',pts));
 e:=plataforma.nucleo_regla_promover_v1(base->>'codigo');
 IF e->>'resultado' IS DISTINCT FROM 'PROMOVIDA_AUTO' THEN RAISE EXCEPTION 'MN2_FUTURE_PROMOTION %',e;END IF;
 SELECT exigible_desde INTO STRICT due_at FROM plataforma.nucleo_regla_versiones WHERE regla=base->>'codigo' AND version=future_ver;
 future_h:=plataforma.nucleo_hash_paquete_v1(base->>'codigo',future_ver);
 IF due_at<=now() THEN RAISE EXCEPTION 'MN2_FUTURE_FIXTURE_NOT_FUTURE';END IF;
 SELECT * INTO STRICT v FROM plataforma.nucleo_aplicabilidad_current_v1('GLOBAL',now(),ctx) a WHERE a.regla=base->>'codigo';
 IF v.version<>ver OR v.digest IS DISTINCT FROM h OR v.detalle->>'transition' IS DISTINCT FROM 'PREDECESSOR_UNTIL_SUCCESSOR_DUE' THEN RAISE EXCEPTION 'MN2_PREDECESSOR_COVERAGE %',row_to_json(v);END IF;n:=n+1;
 SELECT * INTO STRICT v FROM plataforma.nucleo_aplicabilidad_current_v1('GLOBAL',due_at,ctx) a WHERE a.regla=base->>'codigo';
 IF v.version<>future_ver OR v.digest IS DISTINCT FROM future_h OR v.estado_aplicabilidad IS DISTINCT FROM 'SELECTED' THEN RAISE EXCEPTION 'MN2_SUCCESSOR_DUE %',row_to_json(v);END IF;n:=n+1;
 IF plataforma.nucleo_hash_paquete_v1(base->>'codigo',ver) IS DISTINCT FROM h THEN RAISE EXCEPTION 'MN2_TRANSITION_HASH_DRIFT';END IF;n:=n+1;
 IF n<>10 THEN RAISE EXCEPTION 'MN2_FACT_TRANSITION_COUNT %',n;END IF;
 RAISE NOTICE 'MN2_FACT_TRANSITION_PASS %/10',n;
END $test$;

-- MN2-G: progressive historical readback. The package is checked against the
-- original promotion/decision, not a current lookup. Parameter bindings below
-- are read-only; a caller-supplied reference never authorizes a new effect.
CREATE FUNCTION plataforma.nucleo_paquete_historico_ref_v1(p_regla text,p_version integer,p_digest text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma AS $fn$
SELECT jsonb_build_object('domain','plataforma','rule_code',v.regla,'revision',v.version,'digest',p_digest,
 'version_hash',v.hash,'node_ref',v.ficha->>'alcance','mode',v.ficha->>'modo','published_at',v.publicada_desde,
 'enforceable_at',v.exigible_desde,'valid_until',v.vigente_hasta,'authority_ref',v.autoridad,'historical_only',true)
FROM plataforma.nucleo_regla_versiones v
WHERE v.regla=p_regla AND v.version=p_version AND v.estado='PUBLICADA' AND p_digest ~ '^[a-f0-9]{64}$'
 AND plataforma.nucleo_hash_paquete_v1(v.regla,v.version)=p_digest
 AND EXISTS(SELECT 1 FROM plataforma.nucleo_evaluaciones e JOIN plataforma.nucleo_juicios j ON j.id=e.juicio_id
 WHERE e.regla=v.regla AND e.version=v.version AND e.hash_paquete=p_digest AND j.regla=v.regla AND j.version=v.version
 AND j.hash_evaluado=p_digest AND j.veredicto='PASS' AND (e.decision='AUTO' OR (e.decision='MANUAL' AND EXISTS(
 SELECT 1 FROM plataforma.nucleo_decisiones d WHERE d.evaluacion_id=e.id AND d.regla=v.regla AND d.version=v.version
 AND d.hash_paquete=p_digest AND d.decision='APROBAR'))));
$fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_paquete_historico_ref_v1(text,integer,text) FROM PUBLIC;

CREATE FUNCTION plataforma.nucleo_parametro_historico_ref_v1(p_scope text,p_key text,p_valid_from timestamptz,p_digest text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma AS $fn$
WITH g AS (SELECT scope,config_key,valid_from,
 encode(sha256(convert_to(jsonb_build_object('scope',scope,'config_key',config_key,
 'valid_from_utc',to_char(valid_from AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
 'config_value',config_value,'value_type',value_type,'value_status',value_status)::text,'UTF8')),'hex') digest
 FROM plataforma.config_global WHERE scope=p_scope AND config_key=p_key AND valid_from=p_valid_from)
SELECT jsonb_build_object('domain','plataforma','scope',scope,'config_key',config_key,'valid_from',valid_from,'digest',digest)
FROM g WHERE digest=p_digest;
$fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_parametro_historico_ref_v1(text,text,timestamptz,text) FROM PUBLIC;

CREATE FUNCTION plataforma.nucleo_detalle_historico_v1(p_regla text,p_version integer,p_digest text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma AS $fn$
SELECT h.ref||jsonb_build_object('condition',v.condicion,'effect',v.efecto,
 'applicability',v.ficha->'aplicabilidad','parameter_refs_required',
 (SELECT coalesce(jsonb_agg(p.ref ORDER BY p.ref),'[]'::jsonb)
  FROM (SELECT DISTINCT x.n#>>'{}' ref FROM jsonb_path_query(v.condicion,'$.**.param') x(n)) p),
 'effect_authority',false)
FROM plataforma.nucleo_regla_versiones v
CROSS JOIN LATERAL (SELECT plataforma.nucleo_paquete_historico_ref_v1(p_regla,p_version,p_digest) ref) h
WHERE v.regla=p_regla AND v.version=p_version AND h.ref IS NOT NULL;
$fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_detalle_historico_v1(text,integer,text) FROM PUBLIC;

-- Bind a copy of the canonical AST to exact historical rows. Do not duplicate
-- any operators or mutate published AST. The canonical evaluator decides.
-- Numeric coercion follows nucleo_eval_v1's parameter leaf semantics.
CREATE FUNCTION plataforma.nucleo_condicion_parametros_fijados_v1(c jsonb,p_refs jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma AS $fn$
DECLARE k text;ref text;scope0 text;key0 text;pr jsonb;value0 text;v jsonb;out0 jsonb:=c;ts timestamptz;
BEGIN
 IF jsonb_typeof(c) IS DISTINCT FROM 'object' OR jsonb_typeof(p_refs) IS DISTINCT FROM 'object'
 THEN RAISE EXCEPTION 'NUCLEO_HISTORICAL_BINDING_INVALID';END IF;
 IF c ? 'lit' OR c ? 'hecho' THEN RETURN c;END IF;
 IF c ? 'param' THEN
  ref:=c->>'param';scope0:=split_part(ref,'.',1);key0:=substr(ref,length(scope0)+2);pr:=p_refs->ref;
  IF jsonb_typeof(pr) IS DISTINCT FROM 'object' OR pr->>'domain' IS DISTINCT FROM 'plataforma'
    OR pr->>'scope' IS DISTINCT FROM scope0 OR pr->>'config_key' IS DISTINCT FROM key0
    OR NOT coalesce(pr->>'digest' ~ '^[a-f0-9]{64}$',false) OR nullif(pr->>'valid_from','') IS NULL
  THEN RAISE EXCEPTION 'NUCLEO_HISTORICAL_PARAM_REF_REQUIRED: %',ref;END IF;
  ts:=(pr->>'valid_from')::timestamptz;
  IF plataforma.nucleo_parametro_historico_ref_v1(scope0,key0,ts,pr->>'digest') IS NULL
  THEN RAISE EXCEPTION 'NUCLEO_HISTORICAL_PARAM_DIGEST_MISMATCH: %',ref;END IF;
  SELECT config_value INTO STRICT value0 FROM plataforma.config_global
    WHERE scope=scope0 AND config_key=key0 AND valid_from=ts;
  v:=to_jsonb(value0);
  v:=CASE WHEN (v #>> '{}') ~ '^-?[0-9]+(\.[0-9]+)?$' THEN to_jsonb((v #>> '{}')::numeric) ELSE v END;
  RETURN jsonb_build_object('lit',v);
 END IF;
 FOREACH k IN ARRAY ARRAY['izq','der','lista','decimales'] LOOP
  IF c ? k THEN out0:=jsonb_set(out0,ARRAY[k],plataforma.nucleo_condicion_parametros_fijados_v1(c->k,p_refs));END IF;
 END LOOP;
 RETURN out0;
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_condicion_parametros_fijados_v1(jsonb,jsonb) FROM PUBLIC;

-- A replay is a historical calculation, not a permission or an atested PIP.
-- Until a real ledger pin is bound, parameter refs and facts are untrusted
-- for authority. Fixture-relative facts are deliberately not accepted.
CREATE FUNCTION plataforma.nucleo_evaluacion_historica_v1(p_regla text,p_version integer,p_digest text,p_refs jsonb,p_hechos jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma AS $fn$
DECLARE d jsonb;c jsonb;v jsonb;
BEGIN
 d:=plataforma.nucleo_detalle_historico_v1(p_regla,p_version,p_digest);
 IF d IS NULL THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','HISTORICAL_PACKAGE_UNKNOWN','effect_authority',false);END IF;
 IF jsonb_typeof(p_refs) IS DISTINCT FROM 'object' OR jsonb_typeof(p_hechos) IS DISTINCT FROM 'object' THEN
 RETURN jsonb_build_object('status','UNDETERMINED','reason','HISTORICAL_INPUT_INVALID','effect_authority',false);END IF;
 IF EXISTS(SELECT 1 FROM jsonb_each(p_hechos) h WHERE jsonb_typeof(h.value)='object' AND h.value ? 'param') THEN
 RETURN jsonb_build_object('status','UNDETERMINED','reason','RELATIVE_FACT_NOT_OBSERVED','effect_authority',false);END IF;
 BEGIN
 c:=plataforma.nucleo_condicion_parametros_fijados_v1(d->'condition',p_refs);
 v:=plataforma.nucleo_eval_v1(c,p_hechos);
 EXCEPTION WHEN OTHERS THEN
 RETURN jsonb_build_object('status','UNDETERMINED','reason',split_part(SQLERRM,':',1),'effect_authority',false);
 END;
 RETURN jsonb_build_object('status','HISTORICAL_EVALUATED','result',v,'rule',p_regla,'version',p_version,'digest',p_digest,
 'historical_only',true,'fact_authority_verified',false,'pin_authority_verified',false,'effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_evaluacion_historica_v1(text,integer,text,jsonb,jsonb) FROM PUBLIC;

DO $test$
DECLARE rule0 text:='NATIVE_EXECUTOR_PROVENANCE';v0 int;h text;c jsonb;d jsonb;g record;refs jsonb:='{}';pr jsonb;
 facts jsonb;result0 jsonb;bad jsonb;digest0 text;before0 text;n int:=0;
BEGIN
 SELECT version,condicion INTO STRICT v0,c FROM plataforma.nucleo_regla_versiones WHERE regla=rule0 AND estado='PUBLICADA' AND vigente_hasta IS NULL;
 h:=plataforma.nucleo_hash_paquete_v1(rule0,v0);
 d:=plataforma.nucleo_detalle_historico_v1(rule0,v0,h);
 IF d IS NULL OR d->'condition' IS DISTINCT FROM c OR jsonb_array_length(d->'parameter_refs_required')<>4 OR d->>'effect_authority' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'MN2_HIST_DETAIL %',d;END IF;n:=n+1;
 IF plataforma.nucleo_detalle_historico_v1(rule0,v0,repeat('0',64)) IS NOT NULL THEN RAISE EXCEPTION 'MN2_HIST_BAD_PACKAGE';END IF;n:=n+1;
 FOR g IN SELECT DISTINCT ON (scope,config_key) * FROM plataforma.config_global WHERE scope='NATIVE_EXECUTOR' AND valid_from<=now() ORDER BY scope,config_key,valid_from DESC LOOP
  digest0:=encode(sha256(convert_to(jsonb_build_object('scope',g.scope,'config_key',g.config_key,
   'valid_from_utc',to_char(g.valid_from AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
   'config_value',g.config_value,'value_type',g.value_type,'value_status',g.value_status)::text,'UTF8')),'hex');
  pr:=plataforma.nucleo_parametro_historico_ref_v1(g.scope,g.config_key,g.valid_from,digest0);
  refs:=refs||jsonb_build_object(g.scope||'.'||g.config_key,pr);
 END LOOP;
 facts:=jsonb_build_object('native_execution_bound',true,'native_remote_fallback_used',false,'native_provenance_valid',true,
 'native_session_current',true,'native_executor_mode',plataforma.nucleo_param_valor_v1('NATIVE_EXECUTOR.GPT_MODE'),
 'native_executor_provider',plataforma.nucleo_param_valor_v1('NATIVE_EXECUTOR.GPT_PROVIDER'));
 result0:=plataforma.nucleo_evaluacion_historica_v1(rule0,v0,h,refs,facts);
 IF result0->>'status' IS DISTINCT FROM 'HISTORICAL_EVALUATED' OR result0->'result' IS DISTINCT FROM 'false'::jsonb OR result0->'result' IS DISTINCT FROM plataforma.nucleo_eval_v1(c,facts) THEN RAISE EXCEPTION 'MN2_HIST_PARITY %',result0;END IF;n:=n+1;
 bad:=refs-'NATIVE_EXECUTOR.GPT_MODE';result0:=plataforma.nucleo_evaluacion_historica_v1(rule0,v0,h,bad,facts);
 IF result0->>'reason' IS DISTINCT FROM 'NUCLEO_HISTORICAL_PARAM_REF_REQUIRED' THEN RAISE EXCEPTION 'MN2_HIST_MISSING_REF %',result0;END IF;n:=n+1;
 bad:=jsonb_set(refs,ARRAY['NATIVE_EXECUTOR.GPT_MODE','digest'],to_jsonb(repeat('0',64)));result0:=plataforma.nucleo_evaluacion_historica_v1(rule0,v0,h,bad,facts);
 IF result0->>'reason' IS DISTINCT FROM 'NUCLEO_HISTORICAL_PARAM_DIGEST_MISMATCH' THEN RAISE EXCEPTION 'MN2_HIST_TAMPER %',result0;END IF;n:=n+1;
 bad:=jsonb_set(refs,ARRAY['NATIVE_EXECUTOR.GPT_MODE','domain'],'"lf_ops"'::jsonb);result0:=plataforma.nucleo_evaluacion_historica_v1(rule0,v0,h,bad,facts);
 IF result0->>'reason' IS DISTINCT FROM 'NUCLEO_HISTORICAL_PARAM_REF_REQUIRED' THEN RAISE EXCEPTION 'MN2_HIST_WRONG_DOMAIN %',result0;END IF;n:=n+1;
 before0:=plataforma.nucleo_param_valor_v1('NATIVE_EXECUTOR.GPT_MODE');
 -- Simulate a different configuration revision in this rollback only.
 -- The new row must be strictly newer than the pinned row yet <= now().
 INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,description,valid_from)
 VALUES('NATIVE_EXECUTOR','GPT_MODE','MN2_FIXTURE_DIFFERENT_MODE','TEXT','REAL','rollback-only historical test',now());
 IF plataforma.nucleo_param_valor_v1('NATIVE_EXECUTOR.GPT_MODE') IS NOT DISTINCT FROM before0 OR plataforma.nucleo_eval_v1(c,facts) IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'MN2_HIST_CURRENT_CHANGE';END IF;n:=n+1;
 result0:=plataforma.nucleo_evaluacion_historica_v1(rule0,v0,h,refs,facts);
 IF result0->'result' IS DISTINCT FROM 'false'::jsonb OR result0->>'effect_authority' IS DISTINCT FROM 'false' OR result0->>'pin_authority_verified' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'MN2_HIST_REPLAY %',result0;END IF;n:=n+1;
 IF plataforma.nucleo_hash_paquete_v1(rule0,v0) IS DISTINCT FROM h THEN RAISE EXCEPTION 'MN2_HIST_HASH_DRIFT';END IF;n:=n+1;
 result0:=plataforma.nucleo_evaluacion_historica_v1(rule0,v0,h,refs,jsonb_set(facts,ARRAY['native_executor_mode'],'{"param":"NATIVE_EXECUTOR.GPT_MODE"}'::jsonb));
 IF result0->>'reason' IS DISTINCT FROM 'RELATIVE_FACT_NOT_OBSERVED' THEN RAISE EXCEPTION 'MN2_HIST_RELATIVE_FACT %',result0;END IF;n:=n+1;
 IF n<>10 THEN RAISE EXCEPTION 'MN2_HIST_COUNT %',n;END IF;
 RAISE NOTICE 'MN2_HISTORICAL_PASS %/10',n;
END $test$;

-- MN2-H: progressive compact list; consumer sees identifiers and obligations
-- without condition AST, evidence payload or parameter values. Cursor binds
-- the exact resolved set and context; it is a consistency token, not authority.
CREATE FUNCTION plataforma.nucleo_consumo_listar_v1(p_nodo text,p_fecha timestamptz,p_contexto jsonb,
 p_limit integer,p_cursor jsonb DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma AS $fn$
DECLARE items jsonb;page0 jsonb;h text;off0 int:=0;n int;next0 jsonb;
BEGIN
 -- Page bounds are transport safety bounds for this isolated contract test.
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR p_fecha IS NULL
 OR jsonb_typeof(p_contexto) IS DISTINCT FROM 'object' THEN
 RETURN jsonb_build_object('status','INVALID_REQUEST','effect_authority',false);END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('domain','plataforma','rule_code',a.regla,
 'revision',a.version,'digest',a.digest,'applicability',a.estado_aplicabilidad,
 'reason',a.detalle->'reason','transition',a.detalle->'transition',
 'groups',coalesce((SELECT jsonb_agg(jsonb_build_object('condition_path',g->'condition_path',
 'disposition',g->'disposition','required_facts',g->'required_facts') ORDER BY g->'condition_path')
 FROM jsonb_array_elements(coalesce(a.detalle->'groups','[]'::jsonb)) g),'[]'::jsonb))
 ORDER BY a.regla COLLATE "C",a.version,a.digest,a.estado_aplicabilidad),'[]'::jsonb)
 INTO items FROM plataforma.nucleo_aplicabilidad_current_v1(p_nodo,p_fecha,p_contexto) a;
 n:=jsonb_array_length(items);
 h:=encode(sha256(convert_to(jsonb_build_object('contract','NUCLEO_CONSUMPTION_LIST_V1','domain','plataforma',
 'node_ref',p_nodo,'at_utc',to_char(p_fecha AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
 'context',p_contexto,'items',items)::text,'UTF8')),'hex');
 IF p_cursor IS NOT NULL THEN
  IF jsonb_typeof(p_cursor) IS DISTINCT FROM 'object' OR p_cursor->>'snapshot_digest' IS DISTINCT FROM h
   OR jsonb_typeof(p_cursor->'offset') IS DISTINCT FROM 'number'
   OR NOT coalesce(p_cursor->>'offset' ~ '^[0-9]{1,9}$',false) THEN
   RETURN jsonb_build_object('status','STALE_OR_INVALID_CURSOR','effect_authority',false);END IF;
  off0:=(p_cursor->>'offset')::int;
  IF off0<=0 OR off0>=n THEN RETURN jsonb_build_object('status','STALE_OR_INVALID_CURSOR','effect_authority',false);END IF;
 END IF;
 SELECT coalesce(jsonb_agg(x.value ORDER BY x.ord),'[]'::jsonb) INTO page0
 FROM jsonb_array_elements(items) WITH ORDINALITY x(value,ord) WHERE x.ord>off0 AND x.ord<=off0+p_limit;
 IF off0+p_limit<n THEN next0:=jsonb_build_object('snapshot_digest',h,'offset',off0+p_limit);END IF;
 RETURN jsonb_build_object('status','LISTED','snapshot_digest',h,'total',n,'items',page0,'next_cursor',next0,
 'context_authority_verified',false,'effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_consumo_listar_v1(text,timestamptz,jsonb,integer,jsonb) FROM PUBLIC;

DO $test$
DECLARE ctx jsonb;first0 jsonb;res jsonb;all0 jsonb:='[]';cursor0 jsonb;d jsonb;item0 jsonb;total0 int;n int:=0;
BEGIN
 ctx:=jsonb_build_object('operation_code','FIXTURE_OP','operation_revision_sha256',repeat('a',64),
 'lifecycle_stage','DISPATCH','event_contract_ref','FIXTURE/DISPATCH','effect_scope','FIXTURE_ISOLATED');
 first0:=plataforma.nucleo_consumo_listar_v1('GLOBAL',now(),ctx,2,NULL);
 total0:=(first0->>'total')::int;
 IF first0->>'status' IS DISTINCT FROM 'LISTED' OR total0<3 OR jsonb_array_length(first0->'items')<>2
 OR first0->>'effect_authority' IS DISTINCT FROM 'false' OR first0->>'context_authority_verified' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'MN2_LIST_FIRST %',first0;END IF;n:=n+1;
 all0:=first0->'items';cursor0:=first0->'next_cursor';
 WHILE cursor0 IS NOT NULL AND cursor0<>'null'::jsonb LOOP
  res:=plataforma.nucleo_consumo_listar_v1('GLOBAL',now(),ctx,2,cursor0);
  IF res->>'status' IS DISTINCT FROM 'LISTED' OR res->>'snapshot_digest' IS DISTINCT FROM first0->>'snapshot_digest' OR jsonb_array_length(res->'items')=0
  THEN RAISE EXCEPTION 'MN2_LIST_PAGE %',res;END IF;
  all0:=all0||(res->'items');cursor0:=res->'next_cursor';
  IF jsonb_array_length(all0)>total0 THEN RAISE EXCEPTION 'MN2_LIST_PAGE_OVERFLOW';END IF;
 END LOOP;
 IF jsonb_array_length(all0) IS DISTINCT FROM total0 OR (SELECT count(*) FROM plataforma.nucleo_aplicabilidad_current_v1('GLOBAL',now(),ctx))<>total0
 THEN RAISE EXCEPTION 'MN2_LIST_COVERAGE';END IF;n:=n+1;
 IF (SELECT count(*) FROM (SELECT DISTINCT value->>'rule_code',value->>'revision',value->>'digest' FROM jsonb_array_elements(all0)) x)<>total0
 THEN RAISE EXCEPTION 'MN2_LIST_DUPLICATE total=% duplicates=% canonical=%',total0,
 (SELECT jsonb_agg(to_jsonb(q)) FROM (SELECT x.value->>'rule_code' rule_code,x.value->>'revision' revision,x.value->>'digest' digest,count(*) n FROM jsonb_array_elements(all0) x GROUP BY 1,2,3 HAVING count(*)>1) q),
 (SELECT jsonb_agg(to_jsonb(q)) FROM (SELECT a.regla,a.version,a.digest,count(*) n FROM plataforma.nucleo_aplicabilidad_current_v1('GLOBAL',now(),ctx) a GROUP BY 1,2,3 HAVING count(*)>1) q);
 END IF;n:=n+1;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(all0) x WHERE x ?| ARRAY['condition','ficha','config_value','fact_resolver_refs'])
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(all0) x CROSS JOIN LATERAL jsonb_array_elements(x->'groups') g WHERE g ?| ARRAY['condition','fact_resolver_refs','config_value'])
 THEN RAISE EXCEPTION 'MN2_LIST_OVERDISCLOSURE';END IF;n:=n+1;
 SELECT value INTO STRICT item0 FROM jsonb_array_elements(all0) WHERE value->>'rule_code'='CONTINUOUS_EXECUTION_ENFORCEMENT';
 IF item0->>'applicability' IS DISTINCT FROM 'SELECTED' OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(item0->'groups') g
 WHERE g->>'disposition'='APPLICABLE_DUE' AND g->'required_facts'='["next_eligible_step_dispatched"]'::jsonb)
 OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(all0) x WHERE x->>'applicability'='UNDETERMINED')
 THEN RAISE EXCEPTION 'MN2_LIST_APPLICABILITY %',item0;END IF;n:=n+1;
 d:=plataforma.nucleo_detalle_historico_v1(item0->>'rule_code',(item0->>'revision')::int,item0->>'digest');
 IF d IS NULL OR d->>'digest' IS DISTINCT FROM item0->>'digest' OR jsonb_typeof(d->'condition') IS DISTINCT FROM 'object'
 THEN RAISE EXCEPTION 'MN2_LIST_DETAIL %',d;END IF;n:=n+1;
 res:=plataforma.nucleo_consumo_listar_v1('GLOBAL',now(),ctx||'{"event_contract_ref":"FIXTURE/UNKNOWN"}'::jsonb,2,first0->'next_cursor');
 IF res->>'status' IS DISTINCT FROM 'STALE_OR_INVALID_CURSOR' THEN RAISE EXCEPTION 'MN2_LIST_CURSOR_CONTEXT %',res;END IF;n:=n+1;
 res:=plataforma.nucleo_consumo_listar_v1('GLOBAL',now(),ctx,2,jsonb_set(first0->'next_cursor','{offset}','999999999'::jsonb));
 IF res->>'status' IS DISTINCT FROM 'STALE_OR_INVALID_CURSOR' THEN RAISE EXCEPTION 'MN2_LIST_CURSOR_OFFSET %',res;END IF;n:=n+1;
 IF plataforma.nucleo_consumo_listar_v1('GLOBAL',now(),ctx,0,NULL)->>'status' IS DISTINCT FROM 'INVALID_REQUEST'
 THEN RAISE EXCEPTION 'MN2_LIST_PAGE_LIMIT';END IF;n:=n+1;
 IF n<>9 THEN RAISE EXCEPTION 'MN2_LIST_COUNT %',n;END IF;
 RAISE NOTICE 'MN2_LIST_PASS %/9',n;
END $test$;


-- MN2-I: a recoverable composition, not a second rule registry.
-- Existing execution ledger may pin this compact manifest and its digest.
-- It contains references and applicability outcomes, never rule AST or values.
CREATE FUNCTION plataforma.nucleo_consumo_paquete_v1(p_nodo text,p_fecha timestamptz,p_contexto jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma AS $fn$
DECLARE a record;g record;d jsonb;ref text;scope0 text;key0 text;refs jsonb;items jsonb:='[]';m jsonb;digest0 text;pr jsonb;
BEGIN
 IF p_fecha IS NULL OR jsonb_typeof(p_contexto) IS DISTINCT FROM 'object' THEN
  RETURN jsonb_build_object('status','INVALID_REQUEST','effect_authority',false);END IF;
 FOR a IN SELECT * FROM plataforma.nucleo_aplicabilidad_current_v1(p_nodo,p_fecha,p_contexto) x ORDER BY x.regla COLLATE "C",x.version,x.digest LOOP
  d:=plataforma.nucleo_detalle_historico_v1(a.regla,a.version,a.digest);
  IF d IS NULL THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','RULE_REFERENCE_NOT_REPLAYABLE','rule',a.regla,'effect_authority',false);END IF;
  refs:='{}';
  FOR ref IN SELECT jsonb_array_elements_text(d->'parameter_refs_required') LOOP
   scope0:=split_part(ref,'.',1);key0:=substr(ref,length(scope0)+2);
   SELECT * INTO g FROM plataforma.config_global WHERE scope=scope0 AND config_key=key0 AND valid_from<=p_fecha ORDER BY valid_from DESC LIMIT 1;
   IF NOT FOUND THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PARAMETER_REFERENCE_MISSING','parameter',ref,'effect_authority',false);END IF;
   digest0:=encode(sha256(convert_to(jsonb_build_object('scope',g.scope,'config_key',g.config_key,
    'valid_from_utc',to_char(g.valid_from AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    'config_value',g.config_value,'value_type',g.value_type,'value_status',g.value_status)::text,'UTF8')),'hex');
   pr:=plataforma.nucleo_parametro_historico_ref_v1(scope0,key0,g.valid_from,digest0);
   IF pr IS NULL THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PARAMETER_REFERENCE_INVALID','parameter',ref,'effect_authority',false);END IF;
   -- Canonical timestamp representation independent of DB session timezone.
   pr:=jsonb_set(pr,'{valid_from}',to_jsonb(to_char(g.valid_from AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"')));
   refs:=refs||jsonb_build_object(ref,pr);
  END LOOP;
  items:=items||jsonb_build_array(jsonb_build_object('rule_code',a.regla,'revision',a.version,'digest',a.digest,
    'applicability',a.estado_aplicabilidad,'disposition',a.detalle,'parameter_refs',refs));
 END LOOP;
 m:=jsonb_build_object('schema_version','NUCLEO_PACKAGE_MANIFEST_V1','domain','plataforma','node_ref',p_nodo,
  'at_utc',to_char(p_fecha AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'context',p_contexto,'rules',items);
 digest0:=encode(sha256(convert_to(m::text,'UTF8')),'hex');
 RETURN jsonb_build_object('status','COMPOSED','manifest',m,'digest',digest0,'context_authority_verified',false,'effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_consumo_paquete_v1(text,timestamptz,jsonb) FROM PUBLIC;

-- p_expected_digest must eventually come from the authorized execution pin,
-- not a user claim. Here it checks integrity only, never authority.
CREATE FUNCTION plataforma.nucleo_consumo_paquete_releer_v1(p_manifest jsonb,p_expected_digest text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma AS $fn$
DECLARE item0 jsonb;d jsonb;ref text;pr jsonb;scope0 text;key0 text;seen jsonb:='{}';n int:=0;
BEGIN
 IF jsonb_typeof(p_manifest) IS DISTINCT FROM 'object' OR p_manifest->>'schema_version' IS DISTINCT FROM 'NUCLEO_PACKAGE_MANIFEST_V1'
  OR p_manifest->>'domain' IS DISTINCT FROM 'plataforma' OR jsonb_typeof(p_manifest->'rules') IS DISTINCT FROM 'array'
  OR p_expected_digest IS DISTINCT FROM encode(sha256(convert_to(p_manifest::text,'UTF8')),'hex')
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PACKAGE_DIGEST_OR_DOMAIN_INVALID','effect_authority',false);END IF;
 FOR item0 IN SELECT value FROM jsonb_array_elements(p_manifest->'rules') LOOP
  IF item0->>'rule_code' IS NULL OR seen ? (item0->>'rule_code') THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','RULE_IDENTITY_DUPLICATE_OR_MISSING','effect_authority',false);END IF;
  seen:=seen||jsonb_build_object(item0->>'rule_code',true);
  d:=plataforma.nucleo_detalle_historico_v1(item0->>'rule_code',(item0->>'revision')::int,item0->>'digest');
  IF d IS NULL OR jsonb_typeof(item0->'parameter_refs') IS DISTINCT FROM 'object'
   OR (SELECT count(*) FROM jsonb_object_keys(item0->'parameter_refs'))<>jsonb_array_length(d->'parameter_refs_required')
  THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','RULE_OR_PARAM_REFERENCE_INVALID','effect_authority',false);END IF;
  FOR ref IN SELECT jsonb_array_elements_text(d->'parameter_refs_required') LOOP
   pr:=item0->'parameter_refs'->ref;scope0:=split_part(ref,'.',1);key0:=substr(ref,length(scope0)+2);
   IF pr->>'domain' IS DISTINCT FROM 'plataforma' OR pr->>'scope' IS DISTINCT FROM scope0 OR pr->>'config_key' IS DISTINCT FROM key0
    OR plataforma.nucleo_parametro_historico_ref_v1(scope0,key0,(pr->>'valid_from')::timestamptz,pr->>'digest') IS NULL
   THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PARAMETER_REFERENCE_INVALID','parameter',ref,'effect_authority',false);END IF;
  END LOOP;
  n:=n+1;
 END LOOP;
 RETURN jsonb_build_object('status','REPLAYABLE_REFERENCES','digest',p_expected_digest,'rule_count',n,
 'historical_only',true,'pin_authority_verified',false,'effect_authority',false);
EXCEPTION WHEN invalid_text_representation OR invalid_datetime_format OR datetime_field_overflow OR numeric_value_out_of_range THEN
 RETURN jsonb_build_object('status','UNDETERMINED','reason','REFERENCE_FORMAT_INVALID','effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_consumo_paquete_releer_v1(jsonb,text) FROM PUBLIC;

DO $test$
DECLARE ctx jsonb;pkg jsonb;m jsonb;h text;res jsonb;bad jsonb;n int:=0;native0 jsonb;
BEGIN
 ctx:=jsonb_build_object('operation_code','FIXTURE_OP','operation_revision_sha256',repeat('a',64),
 'lifecycle_stage','DISPATCH','event_contract_ref','FIXTURE/DISPATCH','effect_scope','FIXTURE_ISOLATED');
 pkg:=plataforma.nucleo_consumo_paquete_v1('GLOBAL',now(),ctx);m:=pkg->'manifest';h:=pkg->>'digest';
 IF pkg->>'status' IS DISTINCT FROM 'COMPOSED' OR jsonb_array_length(m->'rules') IS DISTINCT FROM (SELECT count(*)::int FROM plataforma.nucleo_aplicabilidad_current_v1('GLOBAL',now(),ctx))
 THEN RAISE EXCEPTION 'MN2_PACKAGE_COMPOSE %',pkg;END IF;n:=n+1;
 SELECT value INTO STRICT native0 FROM jsonb_array_elements(m->'rules') WHERE value->>'rule_code'='NATIVE_EXECUTOR_PROVENANCE';
 IF (SELECT count(*) FROM jsonb_object_keys(native0->'parameter_refs'))<>4 OR jsonb_path_exists(m,'$.**.config_value') OR jsonb_path_exists(m,'$.**.condition')
 THEN RAISE EXCEPTION 'MN2_PACKAGE_NOT_REFS_ONLY';END IF;n:=n+1;
 res:=plataforma.nucleo_consumo_paquete_releer_v1(m,h);
 IF res->>'status' IS DISTINCT FROM 'REPLAYABLE_REFERENCES' OR res->>'pin_authority_verified' IS DISTINCT FROM 'false' OR res->>'effect_authority' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'MN2_PACKAGE_READBACK %',res;END IF;n:=n+1;
 res:=plataforma.nucleo_consumo_paquete_releer_v1(m||'{"domain":"lf_ops"}'::jsonb,h);
 IF res->>'status' IS DISTINCT FROM 'UNDETERMINED' THEN RAISE EXCEPTION 'MN2_PACKAGE_WRONG_DOMAIN';END IF;n:=n+1;
 bad:=jsonb_set(m,'{rules,0,digest}',to_jsonb(repeat('0',64)));
 res:=plataforma.nucleo_consumo_paquete_releer_v1(bad,encode(sha256(convert_to(bad::text,'UTF8')),'hex'));
 IF res->>'status' IS DISTINCT FROM 'UNDETERMINED' THEN RAISE EXCEPTION 'MN2_PACKAGE_RULE_REF_TAMPER';END IF;n:=n+1;
 INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,description,valid_from)
 VALUES('NATIVE_EXECUTOR','GPT_PROVIDER','MN2_FIXTURE_PROVIDER_NEXT','TEXT','REAL','rollback-only package test',now());
 pkg:=plataforma.nucleo_consumo_paquete_v1('GLOBAL',now(),ctx);
 IF pkg->>'status' IS DISTINCT FROM 'COMPOSED' OR pkg->>'digest' IS NOT DISTINCT FROM h THEN RAISE EXCEPTION 'MN2_PACKAGE_PARAM_CHANGE';END IF;n:=n+1;
 res:=plataforma.nucleo_consumo_paquete_releer_v1(m,h);
 IF res->>'status' IS DISTINCT FROM 'REPLAYABLE_REFERENCES' OR res->>'digest' IS DISTINCT FROM h THEN RAISE EXCEPTION 'MN2_PACKAGE_HISTORY_DRIFT %',res;END IF;n:=n+1;
 IF n<>7 THEN RAISE EXCEPTION 'MN2_PACKAGE_COUNT %',n;END IF;
 RAISE NOTICE 'MN2_PACKAGE_PASS %/7',n;
END $test$;


-- MN2-J: adapt the published LF_OPERATION_STAGE_CONTEXT_V1 (#5695).
-- This pure mapping is NOT a resolver and does not authenticate its input.
-- Production caller must obtain the context from the private readback
-- function and bind the effect/occurrence to an authorized receipt.
CREATE FUNCTION plataforma.nucleo_contexto_consumo_v1(p_stage jsonb,p_effect_scope text)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path TO pg_catalog AS $fn$
DECLARE s jsonb;e jsonb;ctx jsonb;
BEGIN
 IF jsonb_typeof(p_stage) IS DISTINCT FROM 'object' OR p_stage->>'schema_version' IS DISTINCT FROM 'LF_OPERATION_STAGE_CONTEXT_V1'
 OR p_stage->>'state' IS DISTINCT FROM 'PRESENT' OR p_stage->>'mode' IS DISTINCT FROM 'CURRENT'
 OR coalesce(p_stage->>'operation_revision_sha256','') !~ '^[0-9a-f]{64}$'
 OR nullif(btrim(p_stage->>'operation_code'),'') IS NULL OR nullif(btrim(p_stage->>'domain'),'') IS NULL
 OR (nullif(btrim(p_stage->>'execution_id'),'') IS NULL AND nullif(btrim(p_stage->>'request_ref'),'') IS NULL)
 OR nullif(btrim(p_effect_scope),'') IS NULL
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','STAGE_CONTEXT_UNATTESTED','effect_authority',false);END IF;
 s:=p_stage->'stage';e:=p_stage->'event';
 IF jsonb_typeof(s) IS DISTINCT FROM 'object' OR nullif(btrim(s->>'lifecycle_stage'),'') IS NULL
 OR nullif(btrim(s->>'step_id'),'') IS NULL OR nullif(btrim(s->>'contract_code'),'') IS NULL
 OR nullif(btrim(s->>'contract_ref'),'') IS NULL OR coalesce(s->>'contract_sha256','') !~ '^[0-9a-f]{64}$'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','STEP_CONTRACT_UNATTESTED','effect_authority',false);END IF;
 IF jsonb_typeof(e) IS DISTINCT FROM 'object' OR e->>'state' IS DISTINCT FROM 'PRESENT'
 OR nullif(btrim(e->>'event_code'),'') IS NULL OR nullif(btrim(e->>'contract_ref'),'') IS NULL
 OR coalesce(e->>'contract_sha256','') !~ '^[0-9a-f]{64}$'
 OR coalesce(e->>'contract_version','') !~ '^[1-9][0-9]*$'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','EVENT_CONTRACT_UNATTESTED','effect_authority',false);END IF;
 ctx:=jsonb_build_object('operation_code',p_stage->>'operation_code','operation_revision_sha256',p_stage->>'operation_revision_sha256',
 'lifecycle_stage',s->>'lifecycle_stage','event_contract_ref',e->>'contract_ref','effect_scope',p_effect_scope,
 'event_contract_sha256',e->>'contract_sha256','event_contract_version',e->'contract_version','domain',p_stage->>'domain');
 RETURN jsonb_build_object('status','CONTEXT_MAPPED','context',ctx,'step_contract_ref',s->>'contract_ref','step_contract_sha256',s->>'contract_sha256',
 'request_ref',p_stage->'request_ref','execution_id',p_stage->'execution_id','event_id',e->'event_id',
 'context_authority_verified',false,'effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_contexto_consumo_v1(jsonb,text) FROM PUBLIC;


DO $test$
DECLARE s jsonb;ctx jsonb;other0 jsonb;sel jsonb;r jsonb;n int:=0;c jsonb;meta jsonb;
BEGIN
 -- Synthetic #5695-shaped contexts only. No claim of live producer receipt.
 s:=jsonb_build_object('schema_version','LF_OPERATION_STAGE_CONTEXT_V1','state','PRESENT','mode','CURRENT',
 'operation_code','FIXTURE_FLOW','operation_revision_sha256',repeat('a',64),'domain','PLATAFORMA',
 'request_ref','FIXTURE_REQUEST','stage',jsonb_build_object('step_id','fixture_step','contract_code','FIXTURE_CONTRACT',
 'contract_ref','fixture/step','contract_sha256',repeat('b',64),'lifecycle_stage','E4'),
 'event',jsonb_build_object('state','PRESENT','event_code','FIXTURE_SHARED_EVENT','contract_version',1,
 'contract_ref','fixture/event','contract_sha256',repeat('c',64)));
 r:=plataforma.nucleo_contexto_consumo_v1(s,'FIXTURE_EFFECT');ctx:=r->'context';
 IF r->>'status' IS DISTINCT FROM 'CONTEXT_MAPPED' OR r->>'effect_authority' IS DISTINCT FROM 'false' OR r->>'context_authority_verified' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'MN2_ADAPTER_CURRENT %',r;END IF;n:=n+1;
 other0:=plataforma.nucleo_contexto_consumo_v1(s||jsonb_build_object('operation_code','FIXTURE_SUBFLOW','operation_revision_sha256',repeat('d',64)),'FIXTURE_EFFECT')->'context';
 sel:=jsonb_build_object('selector_kind','SHARED_EVENT_CONTRACT','lifecycle_stage','E4','event_contract_ref','fixture/event',
 'event_contract_sha256',repeat('c',64),'domain','PLATAFORMA','effect_scope','FIXTURE_EFFECT');
 IF NOT plataforma.nucleo_momento_coincide_v1(sel,ctx) OR NOT plataforma.nucleo_momento_coincide_v1(sel,other0)
 THEN RAISE EXCEPTION 'MN2_SHARED_EVENT_REUSE';END IF;n:=n+1;
 IF plataforma.nucleo_momento_coincide_v1(sel,other0||'{"domain":"SALY"}'::jsonb)
 OR plataforma.nucleo_momento_coincide_v1(sel,other0||'{"effect_scope":"OTHER"}'::jsonb)
 OR plataforma.nucleo_momento_coincide_v1(sel,other0||jsonb_build_object('event_contract_sha256',repeat('e',64)))
 THEN RAISE EXCEPTION 'MN2_SHARED_EVENT_SCOPE';END IF;n:=n+1;
 IF NOT plataforma.nucleo_momento_coincide_v1(ctx,ctx) OR plataforma.nucleo_momento_coincide_v1(ctx,other0)
 OR plataforma.nucleo_momento_coincide_v1(sel-'event_contract_sha256',ctx)
 THEN RAISE EXCEPTION 'MN2_SHARED_EVENT_EXACT_COMPAT';END IF;n:=n+1;
 IF plataforma.nucleo_contexto_consumo_v1(s-'event','FIXTURE_EFFECT')->>'status' IS DISTINCT FROM 'UNDETERMINED'
 OR plataforma.nucleo_contexto_consumo_v1(s||'{"mode":"PINNED"}'::jsonb,'FIXTURE_EFFECT')->>'status' IS DISTINCT FROM 'UNDETERMINED'
 OR plataforma.nucleo_contexto_consumo_v1(s-'request_ref','FIXTURE_EFFECT')->>'status' IS DISTINCT FROM 'UNDETERMINED'
 THEN RAISE EXCEPTION 'MN2_ADAPTER_UNKNOWN';END IF;n:=n+1;
 SELECT condicion INTO STRICT c FROM plataforma.nucleo_regla_versiones WHERE regla='CONTINUOUS_EXECUTION_ENFORCEMENT' AND version=1;
 meta:=jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','groups',jsonb_build_array(jsonb_build_object('condition_path','[]'::jsonb,
 'fact_resolver_refs',(SELECT jsonb_object_agg(x.v#>>'{}','FIXTURE_RESOLVER') FROM (SELECT DISTINCT v FROM jsonb_path_query(c,'$.**.hecho') x(v)) x),
 'moments',jsonb_build_array(jsonb_build_object('context',sel,'disposition','APPLICABLE_DUE')))));
 r:=plataforma.nucleo_aplicabilidad_grupos_v1(c,meta,other0);
 IF r->>'status' IS DISTINCT FROM 'SELECTED' OR r#>>'{groups,0,disposition}' IS DISTINCT FROM 'APPLICABLE_DUE'
 THEN RAISE EXCEPTION 'MN2_GENERIC_GROUP_REUSE %',r;END IF;n:=n+1;
 r:=plataforma.nucleo_aplicabilidad_grupos_v1(c,meta,other0||'{"domain":"SALY"}'::jsonb);
 IF r->>'status' IS DISTINCT FROM 'UNDETERMINED' THEN RAISE EXCEPTION 'MN2_GENERIC_GROUP_CROSS_DOMAIN %',r;END IF;n:=n+1;
 IF n<>7 THEN RAISE EXCEPTION 'MN2_ADAPTER_COUNT';END IF;
 RAISE NOTICE 'MN2_ADAPTER_PASS %/7',n;
END $test$;


-- MN2-K: compose one decision from the canonical rule evaluator and a
-- recoverable CURRENT package. This is an isolated calculation, not a
-- pre-effect authorization endpoint. The actual producer must resolve
-- occurrence, scope, and facts from existing authority/evidence receipts.
CREATE FUNCTION plataforma.nucleo_consumo_decision_calcular_v1(p_nodo text,p_fecha timestamptz,p_contexto jsonb,
 p_ocurrencia jsonb,p_observaciones jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma AS $fn$
DECLARE pkg jsonb;m jsonb;h text;item0 jsonb;g jsonb;d jsonb;sub0 jsonb;facts jsonb;obs jsonb;v jsonb;fact text;typ text;
 groups0 jsonb:='[]';due0 int:=0;unknown0 int:=0;viol0 int:=0;notdue0 int:=0;st text;res jsonb;cnt int;
BEGIN
 IF jsonb_typeof(p_contexto) IS DISTINCT FROM 'object' OR jsonb_typeof(p_ocurrencia) IS DISTINCT FROM 'object'
 OR jsonb_typeof(p_observaciones) IS DISTINCT FROM 'array' OR p_fecha IS NULL
 OR coalesce(p_ocurrencia->>'request_sha256','') !~ '^[0-9a-f]{64}$'
 OR nullif(btrim(p_ocurrencia->>'execution_id'),'') IS NULL OR nullif(btrim(p_ocurrencia->>'event_id'),'') IS NULL
 OR nullif(btrim(p_ocurrencia->>'authority_receipt_ref'),'') IS NULL
 OR p_ocurrencia->>'effect_scope' IS DISTINCT FROM p_contexto->>'effect_scope'
 OR p_ocurrencia->>'operation_revision_sha256' IS DISTINCT FROM p_contexto->>'operation_revision_sha256'
 OR p_ocurrencia->>'event_contract_ref' IS DISTINCT FROM p_contexto->>'event_contract_ref'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','OCCURRENCE_BINDING_INVALID','effect_authority',false);END IF;
 pkg:=plataforma.nucleo_consumo_paquete_v1(p_nodo,p_fecha,p_contexto);
 IF pkg->>'status' IS DISTINCT FROM 'COMPOSED' THEN RETURN pkg;END IF;
 m:=pkg->'manifest';h:=pkg->>'digest';
 FOR item0 IN SELECT value FROM jsonb_array_elements(m->'rules') LOOP
  IF item0->>'applicability'='NOT_DUE' THEN notdue0:=notdue0+1;CONTINUE;END IF;
  IF item0->>'applicability' IS DISTINCT FROM 'SELECTED' THEN unknown0:=unknown0+1;END IF;
  d:=plataforma.nucleo_detalle_historico_v1(item0->>'rule_code',(item0->>'revision')::int,item0->>'digest');
  FOR g IN SELECT value FROM jsonb_array_elements(coalesce(item0#>'{disposition,groups}','[]'::jsonb)) LOOP
   IF g->>'disposition'='NOT_DUE' THEN notdue0:=notdue0+1;CONTINUE;END IF;
   IF g->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE' THEN unknown0:=unknown0+1;CONTINUE;END IF;
   due0:=due0+1;st:='UNDETERMINED';facts:='{}';
   SELECT count(*),(jsonb_agg(x.value)->0) INTO cnt,obs FROM jsonb_array_elements(p_observaciones) x
    WHERE x.value->>'rule_code'=item0->>'rule_code' AND x.value->'revision'=item0->'revision'
    AND x.value->>'digest'=item0->>'digest' AND x.value->'condition_path'=g->'condition_path'
    AND x.value->'occurrence'=p_ocurrencia;
   IF cnt=1 AND jsonb_typeof(obs->'facts')='object' AND jsonb_typeof(obs->'evidence_refs')='object' THEN
    facts:=obs->'facts';
    IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(g->'required_facts') required(f)
     LEFT JOIN plataforma.nucleo_hechos nh ON nh.codigo=required.f
     WHERE nh.codigo IS NULL OR facts->required.f IS NULL OR facts->required.f='null'::jsonb
       OR jsonb_typeof(facts->required.f) IS DISTINCT FROM (CASE nh.tipo_dato WHEN 'text' THEN 'string' ELSE nh.tipo_dato END)
       OR nullif(btrim(obs->'evidence_refs'->>required.f),'') IS NULL)
    AND NOT EXISTS(SELECT 1 FROM jsonb_object_keys(facts) f WHERE NOT g->'required_facts' ? f) THEN
     BEGIN
      sub0:=d->'condition'#>ARRAY(SELECT jsonb_array_elements_text(g->'condition_path'));
      sub0:=plataforma.nucleo_condicion_parametros_fijados_v1(sub0,item0->'parameter_refs');
      v:=plataforma.nucleo_eval_v1(sub0,facts);
      IF jsonb_typeof(v)='boolean' THEN st:=CASE WHEN v='true'::jsonb THEN 'VIOLATION' ELSE 'GROUP_COMPLIANT' END;END IF;
     EXCEPTION WHEN OTHERS THEN st:='UNDETERMINED';
     END;
    END IF;
   END IF;
   IF st='VIOLATION' THEN viol0:=viol0+1;ELSIF st='UNDETERMINED' THEN unknown0:=unknown0+1;END IF;
   groups0:=groups0||jsonb_build_array(jsonb_build_object('rule_code',item0->>'rule_code','revision',item0->'revision',
     'digest',item0->>'digest','condition_path',g->'condition_path','calculation',st));
  END LOOP;
 END LOOP;
 res:=jsonb_build_object('schema_version','NUCLEO_DECISION_CALCULATION_V1','status',
  CASE WHEN viol0>0 THEN 'VIOLATION' WHEN unknown0>0 OR due0=0 THEN 'UNDETERMINED' ELSE 'CALCULATED_COMPLIANT' END,
  'occurrence',p_ocurrencia,'package_digest',h,'manifest',m,'groups',groups0,'due',due0,
  'unresolved',unknown0,'violations',viol0,'not_due',notdue0,'observations_digest',encode(sha256(convert_to(p_observaciones::text,'UTF8')),'hex'),
  'context_authority_verified',false,'fact_authority_verified',false,'effect_authority',false);
 RETURN res||jsonb_build_object('calculation_digest',encode(sha256(convert_to(res::text,'UTF8')),'hex'));
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_consumo_decision_calcular_v1(text,timestamptz,jsonb,jsonb,jsonb) FROM PUBLIC;

DO $test$
DECLARE ctx jsonb;occ jsonb;pkg jsonb;item0 jsonb;obs jsonb;r jsonb;n int:=0;
BEGIN
 ctx:=jsonb_build_object('operation_code','FIXTURE_OP','operation_revision_sha256',repeat('a',64),
 'lifecycle_stage','DISPATCH','event_contract_ref','FIXTURE/DISPATCH','effect_scope','FIXTURE_ISOLATED');
 occ:=jsonb_build_object('execution_id','FIXTURE_EXECUTION','event_id','FIXTURE_OCCURRENCE','authority_receipt_ref','FIXTURE_AUTHORITY',
 'request_sha256',repeat('f',64),'effect_scope',ctx->>'effect_scope','operation_revision_sha256',ctx->>'operation_revision_sha256',
 'event_contract_ref',ctx->>'event_contract_ref');
 pkg:=plataforma.nucleo_consumo_paquete_v1('GLOBAL',now(),ctx);
 SELECT value INTO STRICT item0 FROM jsonb_array_elements(pkg#>'{manifest,rules}') WHERE value->>'rule_code'='CONTINUOUS_EXECUTION_ENFORCEMENT';
 obs:=jsonb_build_object('rule_code',item0->>'rule_code','revision',item0->'revision','digest',item0->>'digest',
 'condition_path','["izq","izq"]'::jsonb,'occurrence',occ,'facts','{"next_eligible_step_dispatched":true}'::jsonb,
 'evidence_refs','{"next_eligible_step_dispatched":"FIXTURE_RECEIPT"}'::jsonb);
 r:=plataforma.nucleo_consumo_decision_calcular_v1('GLOBAL',now(),ctx,occ,jsonb_build_array(obs));
 IF r->>'status' IS DISTINCT FROM 'UNDETERMINED' OR r->>'effect_authority' IS DISTINCT FROM 'false'
 OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r->'groups') g WHERE g->>'calculation'='GROUP_COMPLIANT')
 THEN RAISE EXCEPTION 'MN2_DECISION_NO_GLOBAL_PASS %',r->>'status';END IF;n:=n+1;
 r:=plataforma.nucleo_consumo_decision_calcular_v1('GLOBAL',now(),ctx,occ,jsonb_build_array(jsonb_set(obs,'{facts,next_eligible_step_dispatched}','false'::jsonb)));
 IF r->>'status' IS DISTINCT FROM 'VIOLATION' OR (r->>'violations')::int<>1 OR r->>'effect_authority' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'MN2_DECISION_VIOLATION %',r->>'status';END IF;n:=n+1;
 r:=plataforma.nucleo_consumo_decision_calcular_v1('GLOBAL',now(),ctx,occ,jsonb_build_array(obs,obs));
 IF r->>'status' IS DISTINCT FROM 'UNDETERMINED' OR EXISTS(SELECT 1 FROM jsonb_array_elements(r->'groups') g WHERE g->>'calculation'='GROUP_COMPLIANT')
 THEN RAISE EXCEPTION 'MN2_DECISION_DUPLICATE_OBSERVATION';END IF;n:=n+1;
 r:=plataforma.nucleo_consumo_decision_calcular_v1('GLOBAL',now(),ctx,occ,jsonb_build_array(obs-'evidence_refs'));
 IF r->>'status' IS DISTINCT FROM 'UNDETERMINED' OR EXISTS(SELECT 1 FROM jsonb_array_elements(r->'groups') g WHERE g->>'calculation'='GROUP_COMPLIANT')
 THEN RAISE EXCEPTION 'MN2_DECISION_MISSING_RECEIPT';END IF;n:=n+1;
 r:=plataforma.nucleo_consumo_decision_calcular_v1('GLOBAL',now(),ctx,occ||'{"effect_scope":"WRONG"}'::jsonb,jsonb_build_array(obs));
 IF r->>'reason' IS DISTINCT FROM 'OCCURRENCE_BINDING_INVALID' THEN RAISE EXCEPTION 'MN2_DECISION_WRONG_SCOPE';END IF;n:=n+1;
 r:=plataforma.nucleo_consumo_decision_calcular_v1('GLOBAL',now(),ctx,occ,jsonb_build_array(jsonb_set(obs,'{occurrence,event_id}','"OTHER_EVENT"'::jsonb)));
 IF r->>'status' IS DISTINCT FROM 'UNDETERMINED' OR EXISTS(SELECT 1 FROM jsonb_array_elements(r->'groups') g WHERE g->>'calculation'='GROUP_COMPLIANT')
 THEN RAISE EXCEPTION 'MN2_DECISION_WRONG_EVENT';END IF;n:=n+1;
 IF n<>6 THEN RAISE EXCEPTION 'MN2_DECISION_COUNT';END IF;
 RAISE NOTICE 'MN2_DECISION_PASS %/6',n;
END $test$;

ROLLBACK;
