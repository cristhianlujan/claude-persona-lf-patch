-- Disposable PG17 only: exact official readback of Núcleo functions
-- and historical ZERO_COST_ONLY evaluation/juicio. No new judgment.
CREATE TABLE IF NOT EXISTS plataforma.config_global(scope text,config_key text,config_value text,value_type text,value_status text,description text,valid_from timestamptz,created_at timestamptz);
CREATE TABLE IF NOT EXISTS plataforma.nucleo_juicios(id bigint,regla text,version int,hash_evaluado text,veredicto text);
CREATE TABLE IF NOT EXISTS plataforma.nucleo_evaluaciones(id bigint,regla text,version int,hash_paquete text,decision text,juicio_id bigint);
CREATE TABLE IF NOT EXISTS plataforma.nucleo_decisiones(evaluacion_id bigint,regla text,version int,hash_paquete text,decision text);
INSERT INTO plataforma.nucleo_juicios VALUES(88,'ZERO_COST_ONLY',3,'20b134fef63b70f97f2b2eace62e29149783c41dfcb58ea29cbceaffd163f932','PASS');
INSERT INTO plataforma.nucleo_evaluaciones VALUES(88,'ZERO_COST_ONLY',3,'20b134fef63b70f97f2b2eace62e29149783c41dfcb58ea29cbceaffd163f932','AUTO',88);
CREATE OR REPLACE FUNCTION plataforma.nucleo_hash_paquete_v1(p_regla text, p_version integer)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
WITH base AS (
 SELECT v.ficha,v.plazo_dias,encode(sha256(convert_to(v.hash||'|'||COALESCE((SELECT string_agg(t.n||':'||COALESCE(t.casuistica,'')||':'||t.entrada::text||':'||t.esperado::text,'|' ORDER BY t.n) FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=v.regla AND t.version=v.version),''),'UTF8')),'hex') legacy_digest
 FROM plataforma.nucleo_regla_versiones v WHERE v.regla=p_regla AND v.version=p_version)
SELECT CASE WHEN ficha ? 'aplicabilidad' THEN encode(sha256(convert_to(jsonb_build_object('hash_contract','NUCLEO_PACKAGE_APPLICABILITY_V1','domain','plataforma','legacy_digest',legacy_digest,'ficha',ficha,'plazo_dias',plazo_dias)::text,'UTF8')),'hex') ELSE legacy_digest END FROM base
$function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_reglas_efectivas_v1(p_nodo text, p_fecha timestamp with time zone DEFAULT now())
 RETURNS TABLE(regla text, clave text, version integer, nodo_origen text, modo text, distancia integer, conflicto text)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM plataforma.nucleo_nodos WHERE codigo = p_nodo) THEN
    RAISE EXCEPTION 'NUCLEO_NODO_INEXISTENTE: %', p_nodo;
  END IF;
  RETURN QUERY
  WITH RECURSIVE anc(nodo, d) AS (
    SELECT p_nodo, 0
    UNION ALL
    SELECT n.padre, anc.d + 1 FROM plataforma.nucleo_nodos n JOIN anc ON n.codigo = anc.nodo WHERE n.padre IS NOT NULL),
  cand AS (
    SELECT r.codigo AS regla, r.clave, v.version, a.nodo, a.modo, anc.d
      FROM plataforma.nucleo_aplicaciones a
      JOIN anc ON anc.nodo = a.nodo
      JOIN plataforma.nucleo_reglas r ON r.codigo = a.regla AND r.estado = 'VIGENTE'
      JOIN plataforma.nucleo_regla_versiones v ON v.regla = r.codigo
       AND v.publicada_desde <= p_fecha AND (v.vigente_hasta IS NULL OR v.vigente_hasta > p_fecha)
     WHERE a.modo <> 'SOLO_AQUI' OR anc.d = 0),
  fija AS (SELECT c.clave, max(c.d) AS d FROM cand c WHERE c.modo = 'FIJA' GROUP BY c.clave),
  elegido AS (
    SELECT c.clave, COALESCE(f.d, min(c.d)) AS d
      FROM cand c LEFT JOIN fija f ON f.clave = c.clave
     GROUP BY c.clave, f.d)
  SELECT c.regla, c.clave, c.version, c.nodo, c.modo, c.d,
         CASE
           WHEN (SELECT count(*) FROM cand x WHERE x.clave = c.clave AND x.d = c.d) > 1 THEN 'MISMO_NIVEL'
           WHEN c.modo = 'FIJA' AND EXISTS (SELECT 1 FROM cand x WHERE x.clave = c.clave AND x.d < c.d) THEN 'FIJA_IGNORA_ESPECIALIZACION'
         END
    FROM cand c JOIN elegido e ON e.clave = c.clave AND e.d = c.d
   WHERE NOT EXISTS (SELECT 1 FROM fija f WHERE f.clave = c.clave) OR c.modo = 'FIJA';
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_particion_condicion_valida_v1(p_condicion jsonb, p_paths jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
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
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_momento_coincide_v1(p_selector jsonb, p_contexto jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE required0 text[]:=ARRAY['lifecycle_stage','event_contract_ref','event_contract_sha256','domain','effect_scope'];
BEGIN
 IF jsonb_typeof(p_selector) IS DISTINCT FROM 'object' OR jsonb_typeof(p_contexto) IS DISTINCT FROM 'object' THEN RETURN false;END IF;
 IF NOT p_selector ? 'selector_kind' THEN RETURN p_selector=p_contexto;END IF;
 IF p_selector->>'selector_kind'='SHARED_EVENT_ACTION_CONTRACT' THEN
  required0:=required0||ARRAY['harness_action','occurrence_schema_version'];
  IF p_selector->>'occurrence_schema_version' IS DISTINCT FROM 'LF_HARNESS_OCCURRENCE_BINDING_V1'
   OR coalesce(p_selector->>'harness_action','') !~ '^[A-Z][A-Z_]*$' THEN RETURN false;END IF;
 ELSIF p_selector->>'selector_kind' IS DISTINCT FROM 'SHARED_EVENT_CONTRACT' THEN RETURN false;END IF;
 IF NOT p_selector ?& required0 OR (SELECT count(*) FROM jsonb_object_keys(p_selector))<>cardinality(required0)+1
 OR EXISTS(SELECT 1 FROM unnest(required0) k WHERE jsonb_typeof(p_selector->k) IS DISTINCT FROM 'string' OR nullif(btrim(p_selector->>k),'') IS NULL)
 OR coalesce(p_selector->>'event_contract_sha256','') !~ '^[0-9a-f]{64}$'
 OR coalesce(p_contexto->>'operation_revision_sha256','') !~ '^[0-9a-f]{64}$'
 OR nullif(btrim(p_contexto->>'operation_code'),'') IS NULL THEN RETURN false;END IF;
 RETURN NOT EXISTS(SELECT 1 FROM unnest(required0) k WHERE p_selector->k IS DISTINCT FROM p_contexto->k);
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_aplicabilidad_grupos_v1(p_condicion jsonb, p_metadata jsonb, p_contexto jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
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
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_aplicabilidad_current_v1(p_nodo text, p_fecha timestamp with time zone, p_contexto jsonb)
 RETURNS TABLE(regla text, version integer, digest text, estado_aplicabilidad text, detalle jsonb)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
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
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_paquete_historico_ref_v1(p_regla text, p_version integer, p_digest text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_detalle_historico_v1(p_regla text, p_version integer, p_digest text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
SELECT h.ref||jsonb_build_object('condition',v.condicion,'effect',v.efecto,
 'applicability',v.ficha->'aplicabilidad','parameter_refs_required',
 (SELECT coalesce(jsonb_agg(p.ref ORDER BY p.ref),'[]'::jsonb)
  FROM (SELECT DISTINCT x.n#>>'{}' ref FROM jsonb_path_query(v.condicion,'$.**.param') x(n)) p),
 'effect_authority',false)
FROM plataforma.nucleo_regla_versiones v
CROSS JOIN LATERAL (SELECT plataforma.nucleo_paquete_historico_ref_v1(p_regla,p_version,p_digest) ref) h
WHERE v.regla=p_regla AND v.version=p_version AND h.ref IS NOT NULL;
$function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_parametro_historico_ref_v1(p_scope text, p_key text, p_valid_from timestamp with time zone, p_digest text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
WITH g AS (SELECT scope,config_key,valid_from,
 encode(sha256(convert_to(jsonb_build_object('scope',scope,'config_key',config_key,
 'valid_from_utc',to_char(valid_from AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
 'config_value',config_value,'value_type',value_type,'value_status',value_status)::text,'UTF8')),'hex') digest
 FROM plataforma.config_global WHERE scope=p_scope AND config_key=p_key AND valid_from=p_valid_from)
SELECT jsonb_build_object('domain','plataforma','scope',scope,'config_key',config_key,'valid_from',valid_from,'digest',digest)
FROM g WHERE digest=p_digest;
$function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_consumo_paquete_v1(p_nodo text, p_fecha timestamp with time zone, p_contexto jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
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
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_consumo_paquete_releer_v1(p_manifest jsonb, p_expected_digest text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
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
END $function$;

-- Exact published decision calculation dependencies, no substitute evaluator.
CREATE OR REPLACE FUNCTION plataforma.nucleo_eval_v1(c jsonb, e jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
DECLARE a jsonb; b jsonb; v jsonb; x numeric; y numeric; d numeric; it jsonb;
BEGIN
  IF c IS NULL OR jsonb_typeof(c) <> 'object' THEN RAISE EXCEPTION 'NUCLEO_EVAL_NODO_INVALIDO: %', c; END IF;
  IF c ? 'lit' THEN RETURN c->'lit'; END IF;
  IF c ? 'param' THEN
    v := to_jsonb(plataforma.nucleo_param_valor_v1(c->>'param'));
    IF v IS NULL OR v = 'null'::jsonb THEN RAISE EXCEPTION 'NUCLEO_EVAL_PARAM_INEXISTENTE: %', c->>'param'; END IF;
    RETURN CASE WHEN (v #>> '{}') ~ '^-?[0-9]+(\.[0-9]+)?$' THEN to_jsonb((v #>> '{}')::numeric) ELSE v END;
  END IF;
  IF c ? 'hecho' THEN
    v := e->(c->>'hecho');
    IF v IS NULL THEN RAISE EXCEPTION 'NUCLEO_EVAL_HECHO_SIN_VALOR: %', c->>'hecho'; END IF;
    IF jsonb_typeof(v) = 'object' AND v ? 'param' THEN
      RETURN to_jsonb(plataforma.nucleo_param_valor_v1(v->>'param')::numeric + COALESCE((v->>'mas')::numeric, 0));
    END IF;
    RETURN v;
  END IF;
  IF c->>'op' IS NULL OR c->>'op' NOT IN ('y','o','no','=','!=','>','>=','<','<=','+','-','*','/','max','min','suma','redondeo') THEN
    RAISE EXCEPTION 'NUCLEO_EVAL_OPERADOR_INVALIDO: %', c->>'op';
  END IF;
  IF c->>'op' = 'no' THEN RETURN to_jsonb(NOT (plataforma.nucleo_eval_v1(c->'izq', e))::text::boolean); END IF;
  -- Cálculo: suma de una lista (opcionalmente de un campo de cada elemento)
  IF c->>'op' = 'suma' THEN
    a := plataforma.nucleo_eval_v1(c->'lista', e);
    IF jsonb_typeof(a) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'NUCLEO_EVAL_LISTA_INVALIDA: %', a; END IF;
    x := 0;
    FOR it IN SELECT value FROM jsonb_array_elements(a) LOOP
      v := CASE WHEN c ? 'campo' THEN it->(c->>'campo') ELSE it END;
      IF jsonb_typeof(v) IS DISTINCT FROM 'number' THEN RAISE EXCEPTION 'NUCLEO_EVAL_NO_NUMERICO: % en la lista', coalesce(v::text, 'ausente'); END IF;
      x := x + (v #>> '{}')::numeric;
    END LOOP;
    RETURN to_jsonb(x);
  END IF;
  a := plataforma.nucleo_eval_v1(c->'izq', e);
  -- Cálculo: redondeo a los decimales indicados por un parámetro
  IF c->>'op' = 'redondeo' THEN
    b := plataforma.nucleo_eval_v1(c->'decimales', e);
    IF jsonb_typeof(a) IS DISTINCT FROM 'number' THEN RAISE EXCEPTION 'NUCLEO_EVAL_NO_NUMERICO: %', a; END IF;
    IF jsonb_typeof(b) IS DISTINCT FROM 'number' OR (b #>> '{}')::numeric NOT BETWEEN 0 AND 10
       OR (b #>> '{}')::numeric <> trunc((b #>> '{}')::numeric) THEN
      RAISE EXCEPTION 'NUCLEO_EVAL_DECIMALES_INVALIDOS: %', b;
    END IF;
    x := (a #>> '{}')::numeric; d := power(10::numeric, (b #>> '{}')::int);
    RETURN to_jsonb(round(CASE c->>'modo' WHEN 'piso' THEN floor(x * d) / d WHEN 'techo' THEN ceil(x * d) / d ELSE round(x, (b #>> '{}')::int) END, (b #>> '{}')::int));
  END IF;
  b := plataforma.nucleo_eval_v1(c->'der', e);
  IF c->>'op' IN ('+','-','*','/','max','min') THEN
    IF jsonb_typeof(a) IS DISTINCT FROM 'number' OR jsonb_typeof(b) IS DISTINCT FROM 'number' THEN
      RAISE EXCEPTION 'NUCLEO_EVAL_NO_NUMERICO: % % %', a, c->>'op', b;
    END IF;
    x := (a #>> '{}')::numeric; y := (b #>> '{}')::numeric;
    IF c->>'op' = '/' AND y = 0 THEN RAISE EXCEPTION 'NUCLEO_EVAL_DIVISION_CERO: % / 0', x; END IF;
    RETURN to_jsonb(CASE c->>'op' WHEN '+' THEN x + y WHEN '-' THEN x - y WHEN '*' THEN x * y WHEN '/' THEN x / y
                                  WHEN 'max' THEN greatest(x, y) ELSE least(x, y) END);
  END IF;
  RETURN to_jsonb(CASE c->>'op'
    WHEN 'y'  THEN a::text::boolean AND b::text::boolean
    WHEN 'o'  THEN a::text::boolean OR b::text::boolean
    WHEN '='  THEN a = b
    WHEN '!=' THEN a <> b
    WHEN '>'  THEN (a #>> '{}')::numeric >  (b #>> '{}')::numeric
    WHEN '>=' THEN (a #>> '{}')::numeric >= (b #>> '{}')::numeric
    WHEN '<'  THEN (a #>> '{}')::numeric <  (b #>> '{}')::numeric
    WHEN '<=' THEN (a #>> '{}')::numeric <= (b #>> '{}')::numeric
    END);
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_condicion_parametros_fijados_v1(c jsonb, p_refs jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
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
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_consumo_decision_calcular_v1(p_nodo text, p_fecha timestamp with time zone, p_contexto jsonb, p_ocurrencia jsonb, p_observaciones jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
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
END $function$;
