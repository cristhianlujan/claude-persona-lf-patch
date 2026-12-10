-- MN2 RELEASE CANDIDATE / SANDBOX ONLY / NEVER APPLY AS MIGRATION
-- Exact source: 21579043e286af3a0b5efbbac7a1b695eff4b313 / sandbox/lf_contract_gate_test/nucleo_ci/mn2_applicability_pg17.sql / blob b4d26bbe45290bf12c55626f54419cdd1efcd436
-- 15 new definitions and 2 existing function adjustments; no fixtures, no grants,
-- no new catalog, no activation, no rule publication. Final ROLLBACK is mandatory.
-- Not authorized for production. Metadata registration validation, caller ACL,
-- fact/receipt binding and authentic ACTUALIZACION_DB_LF admission remain pending.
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
 -- Internal normative definition may be complete before the integration binding.
 -- Unbound never selects an event, asserts NOT_DUE or grants effect authority.
 IF p_metadata->>'binding_state'='UNBOUND' THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason','INTEGRATION_BINDING_PENDING','effect_authority',false);
 END IF;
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


-- MN2-Q: validate applicability structure at the existing proposal door.
-- Shape checking is not a producer authorization or an independent judgment.
CREATE FUNCTION plataforma.nucleo_aplicabilidad_metadata_problema_v1(c jsonb,m jsonb)
RETURNS text LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma AS $fn$
DECLARE g jsonb;moment0 jsonb;ctx jsonb;r jsonb;matching int;paths jsonb;sub0 jsonb;actual jsonb;req jsonb;
BEGIN
 IF jsonb_typeof(m) IS DISTINCT FROM 'object' OR m->>'schema_version' IS DISTINCT FROM 'NUCLEO_APPLICABILITY_V1'
 OR jsonb_typeof(m->'groups') IS DISTINCT FROM 'array' OR jsonb_array_length(m->'groups')=0
 THEN RETURN 'INVALID_APPLICABILITY_METADATA';END IF;
 -- The same versioned ficha may carry a complete internal definition
 -- before the external contracts and producer bindings are agreed.
 IF m->>'binding_state'='UNBOUND' THEN
  IF NOT m ?& ARRAY['schema_version','binding_state','scope_semantic','groups'] OR
     (SELECT count(*) FROM jsonb_object_keys(m))<>4
     OR jsonb_typeof(m->'scope_semantic') IS DISTINCT FROM 'string' OR nullif(btrim(m->>'scope_semantic'),'') IS NULL
  THEN RETURN 'UNBOUND_SCOPE_INVALID';END IF;
  SELECT jsonb_agg(value->'condition_path') INTO paths FROM jsonb_array_elements(m->'groups');
  IF plataforma.nucleo_particion_condicion_valida_v1(c,paths) IS NOT TRUE THEN RETURN 'INVALID_PARTITION';END IF;
  FOR g IN SELECT value FROM jsonb_array_elements(m->'groups') LOOP
   IF jsonb_typeof(g) IS DISTINCT FROM 'object' OR NOT g ?& ARRAY['condition_path','required_facts','requirements']
    OR (SELECT count(*) FROM jsonb_object_keys(g))<>3 OR jsonb_typeof(g->'required_facts') IS DISTINCT FROM 'array'
    OR jsonb_typeof(g->'requirements') IS DISTINCT FROM 'array' THEN RETURN 'UNBOUND_GROUP_INVALID';END IF;
   sub0:=c#>ARRAY(SELECT jsonb_array_elements_text(g->'condition_path'));
   SELECT coalesce(jsonb_agg(k ORDER BY k COLLATE "C"),'[]'::jsonb) INTO actual
    FROM (SELECT DISTINCT x.value#>>'{}' AS k FROM jsonb_path_query(sub0,'$.**.hecho') AS x(value)) a;
   IF actual IS DISTINCT FROM g->'required_facts'
    OR jsonb_array_length(g->'requirements')<>jsonb_array_length(actual)
    OR (SELECT count(DISTINCT x->>'fact_code') FROM jsonb_array_elements(g->'requirements') x)<>jsonb_array_length(actual)
   THEN RETURN 'UNBOUND_FACT_COVERAGE_INVALID';END IF;
   FOR req IN SELECT value FROM jsonb_array_elements(g->'requirements') LOOP
    IF jsonb_typeof(req) IS DISTINCT FROM 'object' OR NOT req ?& ARRAY['fact_code','value_type','when_due_semantic']
     OR (SELECT count(*) FROM jsonb_object_keys(req))<>3
     OR NOT actual ? (req->>'fact_code') OR jsonb_typeof(req->'when_due_semantic') IS DISTINCT FROM 'string'
     OR nullif(btrim(req->>'when_due_semantic'),'') IS NULL
     OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=req->>'fact_code' AND h.tipo_dato=req->>'value_type')
    THEN RETURN 'UNBOUND_FACT_REQUIREMENT_INVALID';END IF;
   END LOOP;
  END LOOP;
  RETURN NULL;
 END IF;
 IF m ? 'binding_state' AND m->>'binding_state' IS DISTINCT FROM 'BOUND' THEN RETURN 'BINDING_STATE_INVALID';END IF;
 FOR g IN SELECT value FROM jsonb_array_elements(m->'groups') LOOP
  IF jsonb_typeof(g->'moments') IS DISTINCT FROM 'array' OR jsonb_array_length(g->'moments')=0
  THEN RETURN 'MOMENTS_MISSING';END IF;
  FOR moment0 IN SELECT value FROM jsonb_array_elements(g->'moments') LOOP
   ctx:=moment0->'context';
   IF jsonb_typeof(ctx) IS DISTINCT FROM 'object' THEN RETURN 'INVALID_MOMENT_CONTEXT';END IF;
   IF ctx ? 'selector_kind' THEN
    ctx:=(ctx-'selector_kind')||jsonb_build_object('operation_code','SHAPE_ONLY','operation_revision_sha256',repeat('0',64));
   END IF;
   r:=plataforma.nucleo_aplicabilidad_grupos_v1(c,m,ctx);
   IF r ? 'reason' THEN RETURN r->>'reason';END IF;
   SELECT count(*) INTO matching FROM jsonb_array_elements(r->'groups') x
   WHERE x->'condition_path'=g->'condition_path' AND x->>'disposition'=moment0->>'disposition';
   IF matching<>1 THEN RETURN 'AMBIGUOUS_OR_UNMATCHED_MOMENT';END IF;
  END LOOP;
 END LOOP;
 RETURN NULL;
EXCEPTION WHEN invalid_parameter_value OR invalid_text_representation THEN
 RETURN 'INVALID_APPLICABILITY_METADATA';
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_aplicabilidad_metadata_problema_v1(jsonb,jsonb) FROM PUBLIC;

DO $proposal_metadata$
DECLARE f text;anchor text:=$anchor$  SELECT count(*) INTO v_bloq FROM jsonb_array_elements(ctl) x WHERE (x->>'ok')::boolean IS NOT TRUE AND (x->>'bloqueante')::boolean;$anchor$;
patch text:=$patch$  IF p ? 'aplicabilidad' THEN
    v_txt := plataforma.nucleo_aplicabilidad_metadata_problema_v1(p->'condicion',p->'aplicabilidad');
    IF v_txt IS NULL AND p->'aplicabilidad'->>'binding_state'='UNBOUND' AND EXISTS(
       SELECT 1 FROM plataforma.nucleo_regla_versiones v
       WHERE v.regla=p->>'codigo' AND v.estado='PUBLICADA' AND v.vigente_hasta IS NULL
         AND v.ficha ? 'aplicabilidad' AND v.ficha->'aplicabilidad'->>'binding_state' IS DISTINCT FROM 'UNBOUND')
    THEN v_txt:='BOUND_TO_UNBOUND_DOWNGRADE_FORBIDDEN';END IF;
    ctl := ctl || jsonb_build_object('n',2,'control','Metadatos de aplicabilidad','ok',v_txt IS NULL,'bloqueante',true,'detalle',coalesce(v_txt,''));
  END IF;

$patch$;
BEGIN
 f:=pg_get_functiondef('plataforma.nucleo_regla_proponer_v1(jsonb,boolean)'::regprocedure);
 IF (length(f)-length(replace(f,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'MN2_PROPOSAL_METADATA_ANCHOR';END IF;
 EXECUTE replace(f,anchor,patch||anchor);
END $proposal_metadata$;

-- Rehearsal only: reuse nucleo_contratos; preserve LECTURA v1 and all other
-- gates. PROPUESTA v3 extends the existing door. No registry is added.
UPDATE plataforma.nucleo_contratos SET estado='REEMPLAZADO' WHERE puerta='PROPUESTA' AND version=2 AND estado='VIGENTE';
INSERT INTO plataforma.nucleo_contratos(puerta,version,funcion,descripcion,entrada,salida,estado)
SELECT puerta,3,funcion,'Propuesta con validación estructural opcional de metadatos de aplicabilidad, sin sustituir juicio ni promoción.',
 entrada||jsonb_build_object('aplicabilidad','NUCLEO_APPLICABILITY_V1 opcional; definición semántica UNBOUND o momentos y resolutores vinculados; no concede efecto'),
 salida,'VIGENTE' FROM plataforma.nucleo_contratos WHERE puerta='PROPUESTA' AND version=2;
INSERT INTO plataforma.nucleo_contratos(puerta,version,funcion,descripcion,entrada,salida,estado) VALUES
('LECTURA_APLICABILIDAD',1,'nucleo_consumo_listar_v1','Lista compacta de reglas y obligaciones con contexto, referencia exacta y cursor.',
 '{"nodo":"text","fecha":"timestamptz","contexto":"jsonb","limit":"integer","cursor":"jsonb opcional"}',
 '{"items":"referencias compactas y grupos","next_cursor":"jsonb","snapshot_digest":"sha256","effect_authority":false}','VIGENTE'),
('LECTURA_DETALLE',1,'nucleo_detalle_historico_v1','Detalle de versión exacta y referencias de parámetros sujetos a hash de paquete.',
 '{"regla":"text","version":"integer","digest":"sha256"}','{"condition":"AST","parameter_refs_required":"array","effect_authority":false}','VIGENTE'),
('LECTURA_PAQUETE',1,'nucleo_consumo_paquete_v1','Composición recuperable de referencias normativas, contexto y parámetros fijados.',
 '{"nodo":"text","fecha":"timestamptz","contexto":"jsonb"}','{"status":"COMPOSED|UNDETERMINED|INVALID_REQUEST","manifest":"jsonb","digest":"sha256","effect_authority":false}','VIGENTE'),
('RELECTURA_PAQUETE',1,'nucleo_consumo_paquete_releer_v1','Verificación histórica de referencias exactas sin habilitar nuevos efectos.',
 '{"manifest":"jsonb","expected_digest":"sha256"}','{"status":"REPLAYABLE_REFERENCES|UNDETERMINED","pin_authority_verified":false,"effect_authority":false}','VIGENTE'),
('EVALUACION_HISTORICA',1,'nucleo_evaluacion_historica_v1','Cálculo histórico con versión y parámetros exactos, no decisión de autorización.',
 '{"regla":"text","version":"integer","digest":"sha256","refs":"jsonb","hechos":"jsonb"}','{"status":"HISTORICAL_EVALUATED|UNDETERMINED","effect_authority":false}','VIGENTE'),
('CALCULO_CONSUMO',1,'nucleo_consumo_decision_calcular_v1','Cálculo de obligaciones por ocurrencia; no acredita autoridad de ejecución.',
 '{"nodo":"text","fecha":"timestamptz","contexto":"jsonb","ocurrencia":"jsonb","observaciones":"jsonb"}','{"status":"CALCULATED_COMPLIANT|VIOLATION|UNDETERMINED","fact_authority_verified":false,"effect_authority":false}','VIGENTE');

DO $contract_readback$
DECLARE c jsonb;base jsonb;m jsonb;r jsonb;sel jsonb;cnt int;
BEGIN
 SELECT condicion,ficha||jsonb_build_object('tipo','CAMBIO','pruebas',
  (SELECT jsonb_agg(jsonb_build_object('casuistica',t.casuistica,'entrada',t.entrada,'esperado',t.esperado) ORDER BY t.n)
   FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=v.regla AND t.version=v.version))
 INTO STRICT c,base FROM plataforma.nucleo_regla_versiones v
 WHERE regla='CONTINUOUS_EXECUTION_ENFORCEMENT' AND estado='PUBLICADA' AND vigente_hasta IS NULL;
 sel:=jsonb_build_object('selector_kind','SHARED_EVENT_CONTRACT','lifecycle_stage','E4','event_contract_ref','fixture/event',
  'event_contract_sha256',repeat('c',64),'domain','PLATAFORMA','effect_scope','FIXTURE_EFFECT');
 m:=jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','groups',jsonb_build_array(jsonb_build_object('condition_path','[]'::jsonb,
 'fact_resolver_refs',(SELECT jsonb_object_agg(x.v#>>'{}','FIXTURE_RESOLVER') FROM (SELECT DISTINCT v FROM jsonb_path_query(c,'$.**.hecho') x(v)) x),
 'moments',jsonb_build_array(jsonb_build_object('context',sel,'disposition','APPLICABLE_DUE')))));
 IF plataforma.nucleo_aplicabilidad_metadata_problema_v1(c,m) IS NOT NULL THEN RAISE EXCEPTION 'MN2_CONTRACT_VALID_SHAPE';END IF;
 r:=plataforma.nucleo_regla_proponer_v1(base||jsonb_build_object('aplicabilidad',m),false);
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'control'='Metadatos de aplicabilidad' AND x->'ok'='true'::jsonb)
 THEN RAISE EXCEPTION 'MN2_CONTRACT_PROPOSAL_VALID';END IF;
 r:=plataforma.nucleo_regla_proponer_v1(base||'{"aplicabilidad":{}}'::jsonb,false);
 IF r->>'resultado' IS DISTINCT FROM 'RECHAZADA' OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r->'controles') x
 WHERE x->>'control'='Metadatos de aplicabilidad' AND x->'ok'='false'::jsonb AND x->'bloqueante'='true'::jsonb)
 THEN RAISE EXCEPTION 'MN2_CONTRACT_PROPOSAL_INVALID';END IF;
 IF plataforma.nucleo_aplicabilidad_metadata_problema_v1(c,jsonb_set(m,'{groups,0,moments}',(m#>'{groups,0,moments}')||(m#>'{groups,0,moments}'))) IS NULL
 THEN RAISE EXCEPTION 'MN2_CONTRACT_AMBIGUOUS_SELECTOR';END IF;
 SELECT count(*) INTO cnt FROM plataforma.nucleo_contratos WHERE estado='VIGENTE';
 IF cnt<>14 OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_contratos WHERE puerta='LECTURA' AND version=1 AND estado='VIGENTE')
 OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_contratos WHERE puerta='PROPUESTA' AND version=2 AND estado='REEMPLAZADO')
 OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_contratos WHERE puerta='PROPUESTA' AND version=3 AND estado='VIGENTE')
 THEN RAISE EXCEPTION 'MN2_CONTRACT_REGISTRY %',cnt;END IF;
 RAISE NOTICE 'MN2_CONTRACT_REGISTRY_PASS 5/5';
END $contract_readback$;


-- MN2 isolated PG17 dependency surface, derived from live pg_attribute/format_type.
-- Structural fixture ONLY: no copied operational rows, no grants, no trust guard bypass.
-- Apply inside rollback transaction only. Missing real samples are explicitly reported as 0.
CREATE SCHEMA IF NOT EXISTS private;
CREATE TABLE IF NOT EXISTS private.lf_evidence_ledger_v1 (
 receipt_id uuid,
 execution_id text,
 capability_code text,
 gate_code text,
 receipt_kind text,
 subject_type text,
 subject_ref text,
 subject_sha256 text,
 source_head_sha text,
 authority_ref text,
 resolver_id text,
 provider text,
 provider_ref text,
 verification_method text,
 verification_state text,
 verification_payload jsonb,
 receipt_payload jsonb,
 receipt_sha256 text,
 created_by_execution_id text,
 verified_at timestamp with time zone,
 created_at timestamp with time zone
);
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS receipt_id uuid;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS execution_id text;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS capability_code text;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS gate_code text;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS receipt_kind text;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS subject_type text;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS subject_ref text;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS subject_sha256 text;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS source_head_sha text;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS authority_ref text;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS resolver_id text;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS provider text;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS provider_ref text;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS verification_method text;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS verification_state text;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS verification_payload jsonb;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS receipt_payload jsonb;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS receipt_sha256 text;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS created_by_execution_id text;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS verified_at timestamp with time zone;
ALTER TABLE private.lf_evidence_ledger_v1 ADD COLUMN IF NOT EXISTS created_at timestamp with time zone;
CREATE TABLE IF NOT EXISTS private.lf_evidence_resolver_registry_v1 (
 resolver_id text,
 provider text,
 verification_method text,
 trust_level text,
 active boolean,
 description text,
 created_by_execution_id text,
 created_at timestamp with time zone
);
ALTER TABLE private.lf_evidence_resolver_registry_v1 ADD COLUMN IF NOT EXISTS resolver_id text;
ALTER TABLE private.lf_evidence_resolver_registry_v1 ADD COLUMN IF NOT EXISTS provider text;
ALTER TABLE private.lf_evidence_resolver_registry_v1 ADD COLUMN IF NOT EXISTS verification_method text;
ALTER TABLE private.lf_evidence_resolver_registry_v1 ADD COLUMN IF NOT EXISTS trust_level text;
ALTER TABLE private.lf_evidence_resolver_registry_v1 ADD COLUMN IF NOT EXISTS active boolean;
ALTER TABLE private.lf_evidence_resolver_registry_v1 ADD COLUMN IF NOT EXISTS description text;
ALTER TABLE private.lf_evidence_resolver_registry_v1 ADD COLUMN IF NOT EXISTS created_by_execution_id text;
ALTER TABLE private.lf_evidence_resolver_registry_v1 ADD COLUMN IF NOT EXISTS created_at timestamp with time zone;
CREATE TABLE IF NOT EXISTS public.lf_capability_binding (
 execution_id text,
 capability_code text,
 bound_version text,
 bound_manifest_sha256 text,
 binding_mode text,
 binding_state text,
 step_count_at_bind integer,
 rebind_count integer,
 bound_at timestamp with time zone,
 last_checked_at timestamp with time zone,
 bound_by_execution_id text,
 last_checked_by_execution_id text
);
ALTER TABLE public.lf_capability_binding ADD COLUMN IF NOT EXISTS execution_id text;
ALTER TABLE public.lf_capability_binding ADD COLUMN IF NOT EXISTS capability_code text;
ALTER TABLE public.lf_capability_binding ADD COLUMN IF NOT EXISTS bound_version text;
ALTER TABLE public.lf_capability_binding ADD COLUMN IF NOT EXISTS bound_manifest_sha256 text;
ALTER TABLE public.lf_capability_binding ADD COLUMN IF NOT EXISTS binding_mode text;
ALTER TABLE public.lf_capability_binding ADD COLUMN IF NOT EXISTS binding_state text;
ALTER TABLE public.lf_capability_binding ADD COLUMN IF NOT EXISTS step_count_at_bind integer;
ALTER TABLE public.lf_capability_binding ADD COLUMN IF NOT EXISTS rebind_count integer;
ALTER TABLE public.lf_capability_binding ADD COLUMN IF NOT EXISTS bound_at timestamp with time zone;
ALTER TABLE public.lf_capability_binding ADD COLUMN IF NOT EXISTS last_checked_at timestamp with time zone;
ALTER TABLE public.lf_capability_binding ADD COLUMN IF NOT EXISTS bound_by_execution_id text;
ALTER TABLE public.lf_capability_binding ADD COLUMN IF NOT EXISTS last_checked_by_execution_id text;
CREATE TABLE IF NOT EXISTS public.lf_capability_current (
 capability_code text,
 version text,
 manifest_sha256 text,
 previous_version text,
 promoted_at timestamp with time zone,
 promoted_by_execution_id text,
 promotion_reason text
);
ALTER TABLE public.lf_capability_current ADD COLUMN IF NOT EXISTS capability_code text;
ALTER TABLE public.lf_capability_current ADD COLUMN IF NOT EXISTS version text;
ALTER TABLE public.lf_capability_current ADD COLUMN IF NOT EXISTS manifest_sha256 text;
ALTER TABLE public.lf_capability_current ADD COLUMN IF NOT EXISTS previous_version text;
ALTER TABLE public.lf_capability_current ADD COLUMN IF NOT EXISTS promoted_at timestamp with time zone;
ALTER TABLE public.lf_capability_current ADD COLUMN IF NOT EXISTS promoted_by_execution_id text;
ALTER TABLE public.lf_capability_current ADD COLUMN IF NOT EXISTS promotion_reason text;
CREATE TABLE IF NOT EXISTS public.lf_capability_version_registry (
 capability_code text,
 version text,
 version_major integer,
 version_minor integer,
 version_patch integer,
 release_state text,
 supersedes_version text,
 manifest jsonb,
 manifest_sha256 text,
 source_ref text,
 docs_ref text,
 validator_ref text,
 created_at timestamp with time zone,
 created_by_execution_id text
);
ALTER TABLE public.lf_capability_version_registry ADD COLUMN IF NOT EXISTS capability_code text;
ALTER TABLE public.lf_capability_version_registry ADD COLUMN IF NOT EXISTS version text;
ALTER TABLE public.lf_capability_version_registry ADD COLUMN IF NOT EXISTS version_major integer;
ALTER TABLE public.lf_capability_version_registry ADD COLUMN IF NOT EXISTS version_minor integer;
ALTER TABLE public.lf_capability_version_registry ADD COLUMN IF NOT EXISTS version_patch integer;
ALTER TABLE public.lf_capability_version_registry ADD COLUMN IF NOT EXISTS release_state text;
ALTER TABLE public.lf_capability_version_registry ADD COLUMN IF NOT EXISTS supersedes_version text;
ALTER TABLE public.lf_capability_version_registry ADD COLUMN IF NOT EXISTS manifest jsonb;
ALTER TABLE public.lf_capability_version_registry ADD COLUMN IF NOT EXISTS manifest_sha256 text;
ALTER TABLE public.lf_capability_version_registry ADD COLUMN IF NOT EXISTS source_ref text;
ALTER TABLE public.lf_capability_version_registry ADD COLUMN IF NOT EXISTS docs_ref text;
ALTER TABLE public.lf_capability_version_registry ADD COLUMN IF NOT EXISTS validator_ref text;
ALTER TABLE public.lf_capability_version_registry ADD COLUMN IF NOT EXISTS created_at timestamp with time zone;
ALTER TABLE public.lf_capability_version_registry ADD COLUMN IF NOT EXISTS created_by_execution_id text;
CREATE TABLE IF NOT EXISTS public.lf_operation_execution (
 execution_id text,
 operation_code text,
 target_type text,
 target_code text,
 target_repo text,
 target_path text,
 status text,
 started_at timestamp with time zone,
 completed_at timestamp with time zone,
 manifest jsonb,
 created_at timestamp with time zone,
 updated_at timestamp with time zone,
 created_by_execution_id text,
 updated_by_execution_id text,
 idempotency_key text,
 request_sha256 text,
 lease_owner text,
 lease_expires_at timestamp with time zone,
 lease_fence bigint,
 checkpoint_seq bigint,
 checkpoint_payload jsonb
);
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS execution_id text;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS operation_code text;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS target_type text;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS target_code text;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS target_repo text;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS target_path text;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS status text;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS started_at timestamp with time zone;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS completed_at timestamp with time zone;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS manifest jsonb;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS created_at timestamp with time zone;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS updated_at timestamp with time zone;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS created_by_execution_id text;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS updated_by_execution_id text;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS idempotency_key text;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS request_sha256 text;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS lease_owner text;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS lease_expires_at timestamp with time zone;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS lease_fence bigint;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS checkpoint_seq bigint;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS checkpoint_payload jsonb;
CREATE TABLE IF NOT EXISTS public.lf_skill_invocation_v1 (
 skill_run_id text,
 skill_code text,
 parent_execution_id text,
 profile_code text,
 status text,
 blocking_code text,
 input_sha256 text,
 output jsonb,
 evidence_ref text,
 child_execution_id text,
 created_at timestamp with time zone
);
ALTER TABLE public.lf_skill_invocation_v1 ADD COLUMN IF NOT EXISTS skill_run_id text;
ALTER TABLE public.lf_skill_invocation_v1 ADD COLUMN IF NOT EXISTS skill_code text;
ALTER TABLE public.lf_skill_invocation_v1 ADD COLUMN IF NOT EXISTS parent_execution_id text;
ALTER TABLE public.lf_skill_invocation_v1 ADD COLUMN IF NOT EXISTS profile_code text;
ALTER TABLE public.lf_skill_invocation_v1 ADD COLUMN IF NOT EXISTS status text;
ALTER TABLE public.lf_skill_invocation_v1 ADD COLUMN IF NOT EXISTS blocking_code text;
ALTER TABLE public.lf_skill_invocation_v1 ADD COLUMN IF NOT EXISTS input_sha256 text;
ALTER TABLE public.lf_skill_invocation_v1 ADD COLUMN IF NOT EXISTS output jsonb;
ALTER TABLE public.lf_skill_invocation_v1 ADD COLUMN IF NOT EXISTS evidence_ref text;
ALTER TABLE public.lf_skill_invocation_v1 ADD COLUMN IF NOT EXISTS child_execution_id text;
ALTER TABLE public.lf_skill_invocation_v1 ADD COLUMN IF NOT EXISTS created_at timestamp with time zone;

-- MN2-S / deliverable 7: resolve evidence from the existing immutable ledger,
-- never from a caller's fact value or boolean claiming verification.
-- Candidate only. No new registry or grant. Receipt integrity is not fact authority.
CREATE FUNCTION plataforma.nucleo_recibo_fuente_releer_v1(p_receipt_id uuid,p_receipt_sha256 text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma,private,public AS $fn$
DECLARE l private.lf_evidence_ledger_v1%ROWTYPE;env jsonb;composition jsonb;
BEGIN
 IF p_receipt_id IS NULL OR coalesce(p_receipt_sha256,'') !~ '^[0-9a-f]{64}$' THEN
 RETURN jsonb_build_object('status','UNDETERMINED','reason','RECEIPT_REF_INVALID','effect_authority',false);END IF;
 SELECT * INTO l FROM private.lf_evidence_ledger_v1 WHERE receipt_id=p_receipt_id;
 IF NOT FOUND OR l.receipt_sha256 IS DISTINCT FROM p_receipt_sha256 OR l.verification_state IS DISTINCT FROM 'VERIFIED'
 OR l.verified_at IS NULL OR l.verification_payload->'provider_readback_verified' IS DISTINCT FROM 'true'::jsonb
 OR l.verification_payload->'digest_recomputed' IS DISTINCT FROM 'true'::jsonb THEN
 RETURN jsonb_build_object('status','UNDETERMINED','reason','RECEIPT_NOT_VERIFIED','effect_authority',false);END IF;
 IF (SELECT count(*) FROM private.lf_evidence_resolver_registry_v1 r WHERE r.provider=l.provider
 AND r.verification_method=l.verification_method AND r.trust_level='TRUSTED_PROVIDER_BOUND' AND r.active)<>1
 OR NOT EXISTS(SELECT 1 FROM private.lf_evidence_resolver_registry_v1 r WHERE r.resolver_id=l.resolver_id
 AND r.provider=l.provider AND r.verification_method=l.verification_method AND r.trust_level='TRUSTED_PROVIDER_BOUND' AND r.active)
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','RESOLVER_NOT_CURRENT','effect_authority',false);END IF;
 env:=jsonb_build_object('schema_version','LF_EVIDENCE_LEDGER_RECEIPT_V1','execution_id',l.execution_id,
 'capability_code',l.capability_code,'gate_code',l.gate_code,'receipt_kind',l.receipt_kind,'subject_type',l.subject_type,
 'subject_ref',l.subject_ref,'subject_sha256',l.subject_sha256,'source_head_sha',l.source_head_sha,'authority_ref',l.authority_ref,
 'resolver_id',l.resolver_id,'provider',l.provider,'provider_ref',l.provider_ref,'verification_method',l.verification_method,
 'verification_state',l.verification_state,'verification_payload',l.verification_payload,'receipt_payload',l.receipt_payload,
 'created_by_execution_id',l.created_by_execution_id);
 composition:=jsonb_build_object('schema_version','LF_EVIDENCE_COMPOSITION_V1',
 'orchestrator_execution_id',l.receipt_payload->>'orchestrator_execution_id','plan_digest',l.receipt_payload->>'plan_digest',
 'ledger_execution_id',l.created_by_execution_id,'producer_execution_id',l.execution_id,'producer_capability_code',l.capability_code,
 'gate_code',l.gate_code,'receipt_kind',l.receipt_kind,'subject_type',l.subject_type,'subject_ref',l.subject_ref,
 'subject_sha256',l.subject_sha256,'source_head_sha',l.source_head_sha,'authority_ref',l.authority_ref,'resolver_id',l.resolver_id,
 'provider',l.provider,'provider_ref',l.provider_ref,'verification_method',l.verification_method);
 IF encode(sha256(convert_to(env::text,'UTF8')),'hex') IS DISTINCT FROM l.receipt_sha256
 OR encode(sha256(convert_to(composition::text,'UTF8')),'hex') IS DISTINCT FROM l.receipt_payload->>'composition_sha256'
 OR l.receipt_payload->>'producer_execution_id' IS DISTINCT FROM l.execution_id
 OR l.receipt_payload->>'ledger_execution_id' IS DISTINCT FROM l.created_by_execution_id
 OR l.receipt_payload->>'producer_capability_code' IS DISTINCT FROM l.capability_code
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','RECEIPT_BINDING_INVALID','effect_authority',false);END IF;
 RETURN jsonb_build_object('status','SOURCE_RECEIPT_VERIFIED','receipt_id',l.receipt_id,'receipt_sha256',l.receipt_sha256,
 'producer_execution_id',l.execution_id,'producer_capability_code',l.capability_code,'resolver_id',l.resolver_id,
 'subject_ref',l.subject_ref,'subject_sha256',l.subject_sha256,'authority_ref',l.authority_ref,
 'fact_authority_verified',false,'effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_recibo_fuente_releer_v1(uuid,text) FROM PUBLIC;

-- The producer mapping is supplied by an existing versioned capability
-- manifest, never a new master registry. Proposed extension:
-- manifest.contract.normative_fact_outputs[output_code] = descriptor.
-- The group fact_resolver_refs value must equal SHA256(canonical reference).
-- An undeclared output does not become an authorized fact by naming it.
CREATE FUNCTION plataforma.nucleo_hecho_fuente_resolver_v1(p_nodo text,p_fecha timestamptz,p_contexto jsonb,
 p_regla text,p_revision integer,p_digest text,p_path jsonb,p_fact text,
 p_output_code text,p_receipt_id uuid,p_receipt_sha256 text,p_ocurrencia jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma,private,public AS $fn$
DECLARE pkg jsonb;item0 jsonb;g jsonb;expected text;r jsonb;l private.lf_evidence_ledger_v1%ROWTYPE;
 v public.lf_capability_version_registry%ROWTYPE;out0 jsonb;ref0 jsonb;obs jsonb;val jsonb;typ text;n int;
BEGIN
 IF p_fecha IS NULL OR jsonb_typeof(p_contexto) IS DISTINCT FROM 'object' OR jsonb_typeof(p_ocurrencia) IS DISTINCT FROM 'object'
 OR nullif(btrim(p_fact),'') IS NULL OR nullif(btrim(p_output_code),'') IS NULL THEN
 RETURN jsonb_build_object('status','UNDETERMINED','reason','FACT_REQUEST_INVALID','effect_authority',false);END IF;
 pkg:=plataforma.nucleo_consumo_paquete_v1(p_nodo,p_fecha,p_contexto);
 IF pkg->>'status' IS DISTINCT FROM 'COMPOSED' THEN RETURN pkg;END IF;
 SELECT count(*),jsonb_agg(x.value)->0 INTO n,item0 FROM jsonb_array_elements(pkg#>'{manifest,rules}') x
 WHERE x.value->>'rule_code'=p_regla AND x.value->'revision'=to_jsonb(p_revision) AND x.value->>'digest'=p_digest;
 IF n<>1 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','RULE_NOT_SELECTED','effect_authority',false);END IF;
 SELECT count(*),jsonb_agg(x.value)->0 INTO n,g FROM jsonb_array_elements(coalesce(item0#>'{disposition,groups}','[]'::jsonb)) x
 WHERE x.value->'condition_path'=p_path AND x.value->>'disposition'='APPLICABLE_DUE' AND x.value->'required_facts' ? p_fact;
 IF n<>1 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','FACT_NOT_DUE','effect_authority',false);END IF;
 expected:=g->'fact_resolver_refs'->>p_fact;
 r:=plataforma.nucleo_recibo_fuente_releer_v1(p_receipt_id,p_receipt_sha256);
 IF r->>'status' IS DISTINCT FROM 'SOURCE_RECEIPT_VERIFIED' THEN RETURN r;END IF;
 SELECT * INTO STRICT l FROM private.lf_evidence_ledger_v1 WHERE receipt_id=p_receipt_id;
 SELECT count(*) INTO n FROM public.lf_capability_binding b JOIN public.lf_capability_version_registry vr
 ON vr.capability_code=b.capability_code AND vr.version=b.bound_version AND vr.manifest_sha256=b.bound_manifest_sha256
 JOIN public.lf_capability_current cur ON cur.capability_code=vr.capability_code AND cur.version=vr.version AND cur.manifest_sha256=vr.manifest_sha256
 WHERE b.execution_id=l.execution_id AND b.capability_code=l.capability_code AND b.binding_state IN ('BOUND','PINNED');
 IF n<>1 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PRODUCER_BINDING_UNRESOLVED','effect_authority',false);END IF;
 SELECT vr.* INTO STRICT v FROM public.lf_capability_binding b JOIN public.lf_capability_version_registry vr
 ON vr.capability_code=b.capability_code AND vr.version=b.bound_version AND vr.manifest_sha256=b.bound_manifest_sha256
 JOIN public.lf_capability_current cur ON cur.capability_code=vr.capability_code AND cur.version=vr.version AND cur.manifest_sha256=vr.manifest_sha256
 WHERE b.execution_id=l.execution_id AND b.capability_code=l.capability_code AND b.binding_state IN ('BOUND','PINNED');
 ref0:=jsonb_build_object('capability_code',v.capability_code,'version',v.version,'manifest_sha256',v.manifest_sha256,'output_code',p_output_code);
 out0:=v.manifest#>ARRAY['contract','normative_fact_outputs',p_output_code];
 IF expected IS DISTINCT FROM encode(sha256(convert_to(ref0::text,'UTF8')),'hex')
 OR jsonb_typeof(out0) IS DISTINCT FROM 'object' OR out0->>'fact_code' IS DISTINCT FROM p_fact
 OR out0->>'receipt_kind' IS DISTINCT FROM l.receipt_kind OR out0->>'subject_type' IS DISTINCT FROM l.subject_type
 OR out0->>'resolver_id' IS DISTINCT FROM l.resolver_id OR out0->>'gate_code' IS DISTINCT FROM l.gate_code
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PRODUCER_OUTPUT_CONTRACT_UNRESOLVED','effect_authority',false);END IF;
 obs:=l.receipt_payload->'normative_observation';
 IF jsonb_typeof(obs) IS DISTINCT FROM 'object' OR obs->>'fact_code' IS DISTINCT FROM p_fact
 OR obs->'occurrence' IS DISTINCT FROM p_ocurrencia OR obs->'producer_ref' IS DISTINCT FROM ref0
 OR encode(sha256(convert_to(obs::text,'UTF8')),'hex') IS DISTINCT FROM l.subject_sha256
 OR p_ocurrencia->>'operation_revision_sha256' IS DISTINCT FROM p_contexto->>'operation_revision_sha256'
 OR p_ocurrencia->>'event_contract_ref' IS DISTINCT FROM p_contexto->>'event_contract_ref'
 OR p_ocurrencia->>'effect_scope' IS DISTINCT FROM p_contexto->>'effect_scope'
 OR p_ocurrencia->>'authority_receipt_ref' IS DISTINCT FROM l.authority_ref
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','FACT_OCCURRENCE_BINDING_INVALID','effect_authority',false);END IF;
 SELECT CASE tipo_dato WHEN 'text' THEN 'string' ELSE tipo_dato END INTO typ FROM plataforma.nucleo_hechos WHERE codigo=p_fact;
 val:=obs->'value';
 IF typ IS NULL OR jsonb_typeof(val) IS DISTINCT FROM typ OR out0->>'value_type' IS DISTINCT FROM typ
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','FACT_TYPE_INVALID','effect_authority',false);END IF;
 -- Source binding only: event occurrence and authority still require independent
 -- readback by their authoritative producer; never infer effect permission.
 RETURN jsonb_build_object('status','FACT_SOURCE_BOUND','fact_code',p_fact,'value',val,'receipt',r,
 'producer_ref',ref0,'occurrence',p_ocurrencia,'context_authority_verified',false,'effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_hecho_fuente_resolver_v1(text,timestamptz,jsonb,text,integer,text,jsonb,text,text,uuid,text,jsonb) FROM PUBLIC;

DO $source_readback$
DECLARE l record;r jsonb;n int:=0;
BEGIN
 -- Existing ledger rows only. A replay with no retained operational receipts
 -- reports 0, not a fabricated successful producer proof.
 FOR l IN SELECT DISTINCT ON (provider) receipt_id,receipt_sha256,provider
 FROM private.lf_evidence_ledger_v1 WHERE verification_state='VERIFIED' ORDER BY provider,created_at DESC LOOP
  r:=plataforma.nucleo_recibo_fuente_releer_v1(l.receipt_id,l.receipt_sha256);
  IF r->>'status' IS DISTINCT FROM 'SOURCE_RECEIPT_VERIFIED' OR r->>'effect_authority' IS DISTINCT FROM 'false'
  THEN RAISE EXCEPTION 'MN2_SOURCE_RECEIPT_READBACK % %',l.provider,r;END IF;
  IF plataforma.nucleo_recibo_fuente_releer_v1(l.receipt_id,repeat('0',64))->>'status' IS DISTINCT FROM 'UNDETERMINED'
  THEN RAISE EXCEPTION 'MN2_SOURCE_WRONG_DIGEST';END IF;
  n:=n+1;
 END LOOP;
 IF plataforma.nucleo_recibo_fuente_releer_v1(NULL,repeat('0',64))->>'reason' IS DISTINCT FROM 'RECEIPT_REF_INVALID'
 THEN RAISE EXCEPTION 'MN2_SOURCE_INVALID_REF';END IF;
 IF plataforma.nucleo_hecho_fuente_resolver_v1('GLOBAL',now(),'{}','UNKNOWN',1,repeat('0',64),'[]','unknown','unknown',NULL,repeat('0',64),'{}')->>'status' IS DISTINCT FROM 'UNDETERMINED'
 THEN RAISE EXCEPTION 'MN2_SOURCE_UNDECLARED_FACT';END IF;
 RAISE NOTICE 'MN2_SOURCE_BINDING_PASS; real provider samples %; no authority claimed',n;
END $source_readback$;


-- MN2-T / deliverable 8: read actual existing child invocation identity.
-- This adapter covers skill invocations, not unregistered generic flow links.
-- It does not close a child or parent, nor infer scope or inherited permission.
CREATE FUNCTION plataforma.nucleo_vinculo_hijo_releer_v1(p_parent text,p_child text,p_invocation text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma,public AS $fn$
DECLARE n int;body0 jsonb;
BEGIN
 IF nullif(btrim(p_parent),'') IS NULL OR nullif(btrim(p_child),'') IS NULL OR nullif(btrim(p_invocation),'') IS NULL
 OR p_parent=p_child THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','RELATION_REF_INVALID','effect_authority',false);END IF;
 SELECT count(*),jsonb_agg(jsonb_build_object('source','public.lf_skill_invocation_v1','parent_execution_id',p.execution_id,
 'parent_operation_code',p.operation_code,'parent_request_sha256',p.request_sha256,'child_execution_id',c.execution_id,
 'child_operation_code',c.operation_code,'child_request_sha256',c.request_sha256,'child_created_by_execution_id',c.created_by_execution_id,
 'invocation_ref',i.skill_run_id,'skill_code',i.skill_code,'invocation_input_sha256',i.input_sha256,'invocation_evidence_ref',i.evidence_ref))->0
 INTO n,body0
 FROM public.lf_skill_invocation_v1 i JOIN public.lf_operation_execution p ON p.execution_id=i.parent_execution_id
 JOIN public.lf_operation_execution c ON c.execution_id=i.child_execution_id
 WHERE i.skill_run_id=p_invocation AND i.parent_execution_id=p_parent AND i.child_execution_id=p_child
 AND c.created_by_execution_id=p.execution_id;
 IF n<>1 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','RELATION_NOT_UNIQUE_OR_MISSING','effect_authority',false);END IF;
 RETURN jsonb_build_object('status','RELATION_READBACK','relation',body0,
 'relation_sha256',encode(sha256(convert_to(body0::text,'UTF8')),'hex'),
 'parent_status',(SELECT status FROM public.lf_operation_execution WHERE execution_id=p_parent),
 'child_status',(SELECT status FROM public.lf_operation_execution WHERE execution_id=p_child),
 'invocation_status',(SELECT status FROM public.lf_skill_invocation_v1 WHERE skill_run_id=p_invocation),
 'scope_authority_verified',false,'return_authority_verified',false,'join_authority_verified',false,'effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_vinculo_hijo_releer_v1(text,text,text) FROM PUBLIC;

-- Composition preview for exact parent and child package references. It never
-- promotes inherited obligations to APPLICABLE_DUE without a scope contract.
-- Same rule with different versions stays distinguishable. Child permission
-- cannot be broadened by parent package or invocation COMPLETED.
CREATE FUNCTION plataforma.nucleo_paquetes_padre_hijo_v1(p_parent text,p_child text,p_invocation text,
 p_parent_manifest jsonb,p_parent_digest text,p_child_manifest jsonb,p_child_digest text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma AS $fn$
DECLARE rel jsonb;pr jsonb;cr jsonb;refs jsonb;
BEGIN
 rel:=plataforma.nucleo_vinculo_hijo_releer_v1(p_parent,p_child,p_invocation);
 IF rel->>'status' IS DISTINCT FROM 'RELATION_READBACK' THEN RETURN rel;END IF;
 pr:=plataforma.nucleo_consumo_paquete_releer_v1(p_parent_manifest,p_parent_digest);
 cr:=plataforma.nucleo_consumo_paquete_releer_v1(p_child_manifest,p_child_digest);
 IF pr->>'status' IS DISTINCT FROM 'REPLAYABLE_REFERENCES' OR cr->>'status' IS DISTINCT FROM 'REPLAYABLE_REFERENCES'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PACKAGE_REFERENCE_INVALID','effect_authority',false);END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('rule_code',p->>'rule_code','parent_revision',p->'revision','parent_digest',p->>'digest',
 'child_revision',c->'revision','child_digest',c->>'digest',
 'relation',CASE WHEN c IS NULL THEN 'PARENT_ONLY_REQUIRES_SCOPE_RESOLUTION' WHEN p->'revision'=c->'revision' AND p->>'digest'=c->>'digest'
 THEN 'SHARED_EXACT_REFERENCE' ELSE 'DISTINCT_REVISIONS_REQUIRE_TRANSITION_RESOLUTION' END) ORDER BY p->>'rule_code'),'[]'::jsonb)
 INTO refs FROM jsonb_array_elements(p_parent_manifest->'rules') p
 LEFT JOIN LATERAL (SELECT value c FROM jsonb_array_elements(p_child_manifest->'rules') WHERE value->>'rule_code'=p->>'rule_code') x ON true;
 RETURN jsonb_build_object('status','RELATION_PACKAGE_PREVIEW','relation_sha256',rel->>'relation_sha256',
 'parent_package_digest',p_parent_digest,'child_package_digest',p_child_digest,'reference_comparison',refs,
 'pin_authority_verified',false,'scope_authority_verified',false,'return_authority_verified',false,'effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_paquetes_padre_hijo_v1(text,text,text,jsonb,text,jsonb,text) FROM PUBLIC;

DO $relation_readback$
DECLARE l record;r jsonb;n int:=0;
BEGIN
 FOR l IN SELECT i.parent_execution_id,i.child_execution_id,i.skill_run_id
 FROM public.lf_skill_invocation_v1 i JOIN public.lf_operation_execution c ON c.execution_id=i.child_execution_id
 WHERE c.created_by_execution_id=i.parent_execution_id ORDER BY i.created_at DESC LIMIT 1 LOOP
  r:=plataforma.nucleo_vinculo_hijo_releer_v1(l.parent_execution_id,l.child_execution_id,l.skill_run_id);
  IF r->>'status' IS DISTINCT FROM 'RELATION_READBACK' OR r->>'effect_authority' IS DISTINCT FROM 'false'
   OR r->>'return_authority_verified' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'MN2_RELATION_READBACK %',r;END IF;
  IF plataforma.nucleo_vinculo_hijo_releer_v1(l.child_execution_id,l.parent_execution_id,l.skill_run_id)->>'status' IS DISTINCT FROM 'UNDETERMINED'
   THEN RAISE EXCEPTION 'MN2_RELATION_WRONG_DIRECTION';END IF;
  n:=n+1;
 END LOOP;
 IF plataforma.nucleo_vinculo_hijo_releer_v1(NULL,NULL,NULL)->>'reason' IS DISTINCT FROM 'RELATION_REF_INVALID'
 THEN RAISE EXCEPTION 'MN2_RELATION_INVALID_REF';END IF;
 RAISE NOTICE 'MN2_RELATION_READBACK_PASS; real invocation samples %; no closure claimed',n;
END $relation_readback$;


-- MN2-U / gate 9: common consumer calculation using only references to
-- producer receipts, not caller-supplied fact values. Stage readback and
-- effect identity are input from existing carrier. Neither is proof of
-- occurrence authority merely because the JSON matches. No effect permission.
CREATE FUNCTION plataforma.nucleo_consumo_desde_recibos_v1(p_nodo text,p_stage jsonb,p_identity jsonb,
 p_occurrence jsonb,p_refs jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO pg_catalog,plataforma AS $fn$
DECLARE mapped jsonb;ctx jsonb;pkg jsonb;item0 jsonb;g jsonb;ref0 jsonb;fact0 text;r jsonb;
 observations jsonb:='[]';facts jsonb;refs jsonb;problems jsonb:='[]';cnt int;at0 timestamptz:=now();result0 jsonb;
BEGIN
 IF jsonb_typeof(p_stage) IS DISTINCT FROM 'object' OR jsonb_typeof(p_identity) IS DISTINCT FROM 'object'
 OR jsonb_typeof(p_occurrence) IS DISTINCT FROM 'object' OR jsonb_typeof(p_refs) IS DISTINCT FROM 'array'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','CONSUMPTION_INPUT_INVALID','effect_authority',false);END IF;
 mapped:=plataforma.nucleo_contexto_consumo_v1(p_stage,p_identity->>'effect_scope');
 IF mapped->>'status' IS DISTINCT FROM 'CONTEXT_MAPPED' THEN RETURN mapped;END IF;
 ctx:=mapped->'context';
 IF nullif(btrim(p_identity->>'execution_id'),'') IS NULL
 OR p_identity->>'execution_id' IS DISTINCT FROM p_stage->>'execution_id'
 OR p_identity->>'operation_code' IS DISTINCT FROM ctx->>'operation_code'
 OR p_identity->>'domain_code' IS DISTINCT FROM ctx->>'domain'
 OR nullif(btrim(p_identity->>'dispatch_receipt_id'),'') IS NULL
 OR coalesce(p_identity->>'request_sha256','') !~ '^[0-9a-f]{64}$'
 OR p_occurrence->>'execution_id' IS DISTINCT FROM p_identity->>'execution_id'
 OR p_occurrence->>'dispatch_receipt_id' IS DISTINCT FROM p_identity->>'dispatch_receipt_id'
 OR p_occurrence->>'request_sha256' IS DISTINCT FROM p_identity->>'request_sha256'
 OR p_occurrence->>'effect_scope' IS DISTINCT FROM p_identity->>'effect_scope'
 OR p_occurrence->>'operation_revision_sha256' IS DISTINCT FROM ctx->>'operation_revision_sha256'
 OR p_occurrence->>'event_contract_ref' IS DISTINCT FROM ctx->>'event_contract_ref'
 OR p_occurrence->>'event_contract_sha256' IS DISTINCT FROM ctx->>'event_contract_sha256'
 OR p_occurrence->>'step_contract_sha256' IS DISTINCT FROM mapped->>'step_contract_sha256'
 OR p_occurrence->>'domain' IS DISTINCT FROM ctx->>'domain'
 OR nullif(btrim(p_occurrence->>'event_id'),'') IS NULL
 OR nullif(btrim(p_occurrence->>'authority_receipt_ref'),'') IS NULL
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','CONSUMPTION_IDENTITY_MISMATCH','effect_authority',false);END IF;
 -- Reference-only input; no arbitrary observations or claims.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(p_refs) x WHERE jsonb_typeof(x.value) IS DISTINCT FROM 'object'
 OR NOT x.value ?& ARRAY['rule_code','revision','digest','condition_path','fact_code','output_code','receipt_id','receipt_sha256']
 OR (SELECT count(*) FROM jsonb_object_keys(CASE WHEN jsonb_typeof(x.value)='object' THEN x.value ELSE '{}'::jsonb END))<>8
 OR coalesce(x.value->>'receipt_id','') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
 OR coalesce(x.value->>'receipt_sha256','') !~ '^[0-9a-f]{64}$')
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','FACT_REFERENCE_INPUT_INVALID','effect_authority',false);END IF;
 pkg:=plataforma.nucleo_consumo_paquete_v1(p_nodo,at0,ctx);
 IF pkg->>'status' IS DISTINCT FROM 'COMPOSED' THEN RETURN pkg;END IF;
 FOR item0 IN SELECT value FROM jsonb_array_elements(pkg#>'{manifest,rules}') LOOP
  FOR g IN SELECT value FROM jsonb_array_elements(coalesce(item0#>'{disposition,groups}','[]'::jsonb)) LOOP
   IF g->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE' THEN CONTINUE;END IF;
   facts:='{}';refs:='{}';
   FOR fact0 IN SELECT value FROM jsonb_array_elements_text(g->'required_facts') LOOP
    SELECT count(*),jsonb_agg(x.value)->0 INTO cnt,ref0 FROM jsonb_array_elements(p_refs) x
    WHERE x.value->>'rule_code'=item0->>'rule_code' AND x.value->'revision'=item0->'revision'
     AND x.value->>'digest'=item0->>'digest' AND x.value->'condition_path'=g->'condition_path'
     AND x.value->>'fact_code'=fact0;
    IF cnt<>1 THEN
     problems:=problems||jsonb_build_array(jsonb_build_object('rule_code',item0->>'rule_code','fact_code',fact0,'reason','FACT_REFERENCE_MISSING_OR_AMBIGUOUS'));CONTINUE;
    END IF;
    r:=plataforma.nucleo_hecho_fuente_resolver_v1(p_nodo,at0,ctx,item0->>'rule_code',(item0->>'revision')::int,
      item0->>'digest',g->'condition_path',fact0,ref0->>'output_code',(ref0->>'receipt_id')::uuid,ref0->>'receipt_sha256',p_occurrence);
    IF r->>'status' IS DISTINCT FROM 'FACT_SOURCE_BOUND' THEN
     problems:=problems||jsonb_build_array(jsonb_build_object('rule_code',item0->>'rule_code','fact_code',fact0,'reason',coalesce(r->>'reason','FACT_SOURCE_UNRESOLVED')));CONTINUE;
    END IF;
    facts:=facts||jsonb_build_object(fact0,r->'value');
    refs:=refs||jsonb_build_object(fact0,(ref0->>'receipt_id')||'@'||(ref0->>'receipt_sha256'));
   END LOOP;
   observations:=observations||jsonb_build_array(jsonb_build_object('rule_code',item0->>'rule_code','revision',item0->'revision',
    'digest',item0->>'digest','condition_path',g->'condition_path','occurrence',p_occurrence,'facts',facts,'evidence_refs',refs));
  END LOOP;
 END LOOP;
 result0:=plataforma.nucleo_consumo_decision_calcular_v1(p_nodo,at0,ctx,p_occurrence,observations);
 RETURN jsonb_build_object('schema_version','NUCLEO_RECEIPT_CONSUMPTION_V1',
 'status',CASE WHEN result0->>'status'='VIOLATION' THEN 'VIOLATION' ELSE 'UNDETERMINED' END,
 'reason','OCCURRENCE_AUTHORITY_REQUIRES_CARRIER_READBACK','calculation',result0,
 'unresolved_sources',problems,'package_digest',pkg->>'digest',
 'identity_sha256',encode(sha256(convert_to(p_identity::text,'UTF8')),'hex'),
 'occurrence_sha256',encode(sha256(convert_to(p_occurrence::text,'UTF8')),'hex'),
 'context_authority_verified',false,'effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_consumo_desde_recibos_v1(text,jsonb,jsonb,jsonb,jsonb) FROM PUBLIC;

DO $consumer_readback$
DECLARE stage0 jsonb;identity0 jsonb;occ jsonb;r jsonb;n int:=0;
BEGIN
 -- Structural inputs for interface checks, not real event/authority receipts.
 stage0:=jsonb_build_object('schema_version','LF_OPERATION_STAGE_CONTEXT_V1','state','PRESENT','mode','CURRENT',
 'operation_code','FIXTURE','operation_revision_sha256',repeat('a',64),'execution_id','FIXTURE_EXEC','domain','LF',
 'stage',jsonb_build_object('step_id','FIXTURE_STEP','contract_code','FIXTURE','contract_ref','fixture/step','contract_sha256',repeat('b',64),'lifecycle_stage','E4'),
 'event',jsonb_build_object('state','PRESENT','event_code','FIXTURE_EVENT','contract_ref','fixture/event','contract_sha256',repeat('c',64),'contract_version',1));
 identity0:=jsonb_build_object('execution_id','FIXTURE_EXEC','operation_code','FIXTURE','domain_code','LF',
 'dispatch_receipt_id','FIXTURE_DISPATCH','effect_scope','FIXTURE_SCOPE','request_sha256',repeat('d',64));
 occ:=jsonb_build_object('execution_id','FIXTURE_EXEC','dispatch_receipt_id','FIXTURE_DISPATCH','request_sha256',repeat('d',64),
 'effect_scope','FIXTURE_SCOPE','operation_revision_sha256',repeat('a',64),'step_contract_sha256',repeat('b',64),
 'event_contract_ref','fixture/event','event_contract_sha256',repeat('c',64),'domain','LF','event_id','FIXTURE_OCCURRENCE','authority_receipt_ref','FIXTURE_REF');
 r:=plataforma.nucleo_consumo_desde_recibos_v1('GLOBAL',stage0,identity0,occ,'[]');
 IF r->>'status' IS DISTINCT FROM 'UNDETERMINED' OR r->>'effect_authority' IS DISTINCT FROM 'false'
 THEN RAISE EXCEPTION 'MN2_CONSUMER_UNATTESTED_PASS %',r;END IF;n:=n+1;
 r:=plataforma.nucleo_consumo_desde_recibos_v1('GLOBAL',stage0,identity0,occ||'{"effect_scope":"OTHER"}','[]');
 IF r->>'reason' IS DISTINCT FROM 'CONSUMPTION_IDENTITY_MISMATCH' THEN RAISE EXCEPTION 'MN2_CONSUMER_SCOPE';END IF;n:=n+1;
 r:=plataforma.nucleo_consumo_desde_recibos_v1('GLOBAL',stage0,identity0||'{"domain_code":"SALY"}',occ,'[]');
 IF r->>'reason' IS DISTINCT FROM 'CONSUMPTION_IDENTITY_MISMATCH' THEN RAISE EXCEPTION 'MN2_CONSUMER_DOMAIN';END IF;n:=n+1;
 r:=plataforma.nucleo_consumo_desde_recibos_v1('GLOBAL',stage0,identity0,occ,'[{"value":true}]');
 IF r->>'reason' IS DISTINCT FROM 'FACT_REFERENCE_INPUT_INVALID' THEN RAISE EXCEPTION 'MN2_CONSUMER_CALLER_FACT';END IF;n:=n+1;
 r:=plataforma.nucleo_consumo_desde_recibos_v1('GLOBAL',stage0||'{"mode":"PINNED"}',identity0,occ,'[]');
 IF r->>'reason' IS DISTINCT FROM 'STAGE_CONTEXT_UNATTESTED' THEN RAISE EXCEPTION 'MN2_CONSUMER_HISTORICAL_EFFECT';END IF;n:=n+1;
 RAISE NOTICE 'MN2_CONSUMER_INTERFACE_PASS %/5; no live authority claimed',n;
END $consumer_readback$;

DO $release_readback$
BEGIN
 IF EXISTS(SELECT 1 FROM mn2_hash_before b WHERE plataforma.nucleo_hash_paquete_v1(b.regla,b.version) IS DISTINCT FROM b.digest) THEN RAISE EXCEPTION 'MN2_RELEASE_EXISTING_HASH_DRIFT';END IF;
 IF encode(sha256(convert_to(pg_get_functiondef('plataforma.nucleo_eval_v1(jsonb,jsonb)'::regprocedure),'UTF8')),'hex') IS DISTINCT FROM 'addaecb687b0c031ce4df3b2be7c9a3fb28801401912653e6ef83ac7c58910bf' THEN RAISE EXCEPTION 'MN2_RELEASE_EVALUATOR_DRIFT';END IF;
 RAISE NOTICE 'MN2_RELEASE_DEFINITIONS_PASS';
END $release_readback$;
ROLLBACK;
