-- F10 #6045. Scope references before G05. No change to graph or verdict rules.
BEGIN;
CREATE OR REPLACE FUNCTION private.lf_nucleo_deliverable_scope_v1(doc jsonb, admission jsonb)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SET search_path=pg_catalog AS $scope$
DECLARE
  biz text := admission#>>'{router_profile_handoff,business}';
  digest text := admission#>>'{router_profile_handoff,request_sha256}';
  refs jsonb;
BEGIN
  IF doc IS NULL OR NOT (doc ? 'references') THEN RETURN doc; END IF;
  IF jsonb_typeof(admission#>'{router_profile_handoff,business}') IS DISTINCT FROM 'string'
     OR jsonb_typeof(admission->'business') IS DISTINCT FROM 'string'
     OR nullif(btrim(biz),'') IS NULL OR biz IS DISTINCT FROM admission->>'business'
     OR coalesce(digest,'') !~ '^[0-9a-f]{64}$'
     OR admission->>'input_sha256' IS DISTINCT FROM 'sha256:'||digest
     OR jsonb_typeof(doc->'references') IS DISTINCT FROM 'array' THEN
    RETURN NULL;
  END IF;
  IF EXISTS (SELECT FROM jsonb_array_elements(doc->'references') r
             WHERE jsonb_typeof(r->'business') IS DISTINCT FROM 'string'
                OR nullif(btrim(r->>'business'),'') IS NULL) THEN RETURN NULL; END IF;
  SELECT coalesce(jsonb_agg(r ORDER BY ord),'[]'::jsonb) INTO refs
    FROM jsonb_array_elements(doc->'references') WITH ORDINALITY a(r,ord)
   WHERE r->>'business'=biz;
  RETURN jsonb_set(doc,'{references}',refs);
END $scope$;
REVOKE ALL ON FUNCTION private.lf_nucleo_deliverable_scope_v1(jsonb,jsonb) FROM PUBLIC;

DO $migration$
DECLARE
  consumer regprocedure := to_regprocedure('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)');
  item record;
  prior jsonb;
  wanted jsonb;
  observed jsonb;
  failures text[] := '{}';
  marker text := '    for required_path in';
  hook text := $hook$    -- F10: scope only the reference data, preserving common collections.
    IF requirements ? 'references' THEN
      IF private.lf_nucleo_deliverable_scope_v1(requirements,e.manifest) IS NULL THEN
        hard:=hard||jsonb_build_array('DELIVERABLE_REQUIRED:reference_business_invalid');
      ELSE
        requirements:=private.lf_nucleo_deliverable_scope_v1(requirements,e.manifest);
      END IF;
    END IF;
$hook$;
  definition text;
  src text;
BEGIN
  IF consumer IS NULL THEN
    IF to_regclass('supabase_migrations.schema_migrations') IS NOT NULL THEN
      RAISE EXCEPTION 'F10 restore #6374 before applying reference scope';
    END IF;
    -- Reduced PG17 replay lacks the profile runtime. Test selector below.
    RETURN;
  END IF;
  SELECT pg_get_functiondef(consumer),prosrc INTO definition,src FROM pg_proc WHERE oid=consumer;
  IF encode(sha256(convert_to(src,'UTF8')),'hex') <> '736ac79a698bc466742512e0d292d46efa158c88dbb9e33fc416d9454f03d778'
     OR array_length(string_to_array(src,marker),1)<>2 THEN
    RAISE EXCEPTION 'F10 reconcile #6374 consumer digest and rerun scope tests';
  END IF;
  -- Immutable original references from #6374 and #6449, indexed by JSONB digest.
  FOR item IN SELECT * FROM (VALUES
    ('DELIVERABLE_REQUIRED:PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF','51049f038c8d0065e89eb624d26a05e15dfbec1fffbd2de10200136eb1da5f80','LF'),
    ('DELIVERABLE_REQUIRED:PERFIL-PROCESS-ARCHITECT-LF','612a54fd01127f8065e8678ab15d264aa7b298537bcef23f14d13d86b6804676','LF'),
    ('DELIVERABLE_REQUIRED:PERFIL-PRODUCT-DIRECTOR-LF','e07900eeba7421c89cd0fcc8082e1f89b1bc77df01290987ab649f2741ce464b','SALY'),
    ('DELIVERABLE_REQUIRED:PERFIL-QUALITY-PACK','846a69ec31a32891a7ba830ccc088e2e3dff4b64481dea0f7a07c5ac3879ba0b','SALY'),
    ('DELIVERABLE_REQUIRED:PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','d7dea97bf8e5e39d32ca75d2c441fa492b7f17bb8010c9442077620aec7fbafb','LF'),
    ('DELIVERABLE_REQUIRED:PERFIL-UI-ARCHITECT','9d01843cfc3c8dc440223d7634b3ab51da5b2b771f7e1e9e62a129d2b753ef41','SALY')
  ) AS bindings(k,digest,biz) ORDER BY k LOOP
    PERFORM pg_advisory_xact_lock(hashtextextended('NUCLEO:'||item.k,0));
    SELECT config_value::jsonb INTO prior FROM plataforma.config_global
      WHERE scope='NUCLEO' AND config_key=item.k AND value_status='REAL'
        AND value_type='JSON' AND valid_from<=now() ORDER BY valid_from DESC LIMIT 1;
    IF EXISTS (SELECT FROM plataforma.config_global WHERE scope='NUCLEO' AND config_key=item.k AND valid_from>now())
      OR encode(sha256(convert_to((prior#>'{references,0}')::text,'UTF8')),'hex') IS DISTINCT FROM item.digest THEN
      failures:=array_append(failures,item.k||' reconcile current or scheduled reference'); CONTINUE;
    END IF;
    wanted:=jsonb_set(prior,'{references,0,business}',to_jsonb(item.biz))
            || jsonb_build_object('version',(prior->>'version')::int+1);
    IF EXISTS (SELECT FROM jsonb_array_elements(wanted->'references') r WHERE nullif(btrim(r->>'business'),'') IS NULL) THEN
      failures:=array_append(failures,item.k||' bind missing business from original request'); CONTINUE;
    END IF;
    INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,description)
      VALUES('NUCLEO',item.k,wanted::text,'JSON','REAL','F10 #6045 · Referencias por negocio del mandato');
    SELECT config_value::jsonb INTO observed FROM plataforma.config_global
      WHERE scope='NUCLEO' AND config_key=item.k AND value_status='REAL' AND valid_from<=now()
      ORDER BY valid_from DESC LIMIT 1;
    IF observed IS DISTINCT FROM wanted THEN failures:=array_append(failures,item.k||' verify effective version'); END IF;
  END LOOP;
  IF cardinality(failures)>0 THEN RAISE EXCEPTION 'F10 %',failures; END IF;
  EXECUTE replace(definition,marker,hook||marker);
  IF (SELECT prosrc FROM pg_proc WHERE oid=consumer) IS DISTINCT FROM replace(src,marker,hook||marker) THEN
    RAISE EXCEPTION 'F10 verify exact G05 selector integration';
  END IF;
END $migration$;

DO $test$
DECLARE
  doc jsonb := '{"collections":["process.nodes","process.transitions","process.decisions"],"references":[{"business":"LF","subject":"UPLOAD_BATCH"},{"business":"SALY","subject":"Carga Masiva"}]}';
  ctx jsonb;
  result jsonb;
  biz text;
  failures text[] := '{}';
BEGIN
  FOREACH biz IN ARRAY ARRAY['LF','SALY','OTHER'] LOOP
    ctx:=jsonb_build_object('business',biz,'input_sha256','sha256:'||repeat('a',64),
        'router_profile_handoff',jsonb_build_object('business',biz,'request_sha256',repeat('a',64),
        'literal_request','UPLOAD_BATCH y SALY Carga Masiva'));
    result:=private.lf_nucleo_deliverable_scope_v1(doc,ctx);
    IF result->'collections' IS DISTINCT FROM doc->'collections' OR
       result->'references' IS DISTINCT FROM (CASE biz WHEN 'LF' THEN jsonb_build_array(doc#>'{references,0}')
        WHEN 'SALY' THEN jsonb_build_array(doc#>'{references,1}') ELSE '[]'::jsonb END) THEN
      failures:=array_append(failures,biz||' isolate references and retain collections');
    END IF;
  END LOOP;
  IF private.lf_nucleo_deliverable_scope_v1(doc,ctx-'input_sha256') IS NOT NULL
    OR private.lf_nucleo_deliverable_scope_v1(doc,ctx||'{"business":"LF"}'::jsonb) IS NOT NULL
    OR private.lf_nucleo_deliverable_scope_v1(doc #- '{references,0,business}',ctx) IS NOT NULL THEN
    failures:=array_append(failures,'reject unbound reference, mismatch or missing digest');
  END IF;
  IF cardinality(failures)>0 THEN RAISE EXCEPTION 'F10 %',failures; END IF;
  RAISE NOTICE 'F10_REFERENCE_SCOPE_OK';
END $test$;
COMMIT;
