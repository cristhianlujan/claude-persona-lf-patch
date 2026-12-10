-- SANDBOX ONLY. Run after replay of actual plataforma migrations in isolated PG17.
-- Use psql -v ON_ERROR_STOP=1 -f this_file; no DB credentials or live endpoint.
BEGIN;
-- Isolated registry contract fixture ONLY. Real schema, grants, snapshot trigger
-- and governed admission still require a separate integration test.
-- Fail rather than touch an existing registry.
CREATE TABLE public.lf_activos (
 codigo_activo text PRIMARY KEY, archived_at timestamptz, metadata jsonb NOT NULL
);
CREATE TABLE public.lf_policy_versions (
 policy_code text NOT NULL REFERENCES public.lf_activos(codigo_activo),
 policy_version text NOT NULL, policy_payload jsonb NOT NULL, policy_sha text NOT NULL,
 status text NOT NULL CHECK(status IN ('ACTIVE','SUPERSEDED','CANDIDATE','RETIRED')),
 effective_at timestamptz NOT NULL, superseded_at timestamptz, source_ref text,
 created_by_execution_id text NOT NULL, updated_by_execution_id text,
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(policy_code,policy_version), UNIQUE(policy_code,policy_sha),
 CHECK(policy_sha ~ '^[0-9a-f]{64}
DO $test$
DECLARE p jsonb; q jsonb; item record; r record; n record; expected jsonb; got jsonb;
  first_pin jsonb; repeat_pin jsonb; next_pin jsonb; old_payload jsonb; rejected boolean:=false;
BEGIN
  p := pg_temp.lf_harness_platform_projection_v1();
  q := pg_temp.lf_harness_platform_projection_v1();
  IF p IS DISTINCT FROM q THEN RAISE EXCEPTION 'PROJECTION_NOT_STABLE'; END IF;
  IF p->'rules'='{}'::jsonb THEN RAISE EXCEPTION 'PLATFORM_REPLAY_EMPTY'; END IF;
  FOR n IN SELECT codigo FROM plataforma.nucleo_nodos LOOP
    SELECT coalesce(jsonb_agg(e.regla||':'||e.version::text ORDER BY e.regla,e.version),'[]'::jsonb)
      INTO expected FROM plataforma.nucleo_reglas_efectivas_v1(n.codigo,transaction_timestamp()) e
      JOIN plataforma.nucleo_regla_versiones v ON v.regla=e.regla AND v.version=e.version
      WHERE v.estado='PUBLICADA';
    SELECT coalesce(jsonb_agg(x->>'rule_ref' ORDER BY x->>'rule_ref'),'[]'::jsonb)
      INTO got FROM jsonb_array_elements(p->'nodes'->n.codigo) x;
    -- Compare sets; ordering of numeric versions is not authority.
    IF NOT (got @> expected AND expected @> got AND jsonb_array_length(got)=jsonb_array_length(expected))
       THEN RAISE EXCEPTION 'PROJECTION_SCOPE_MISMATCH %',n.codigo; END IF;
  END LOOP;
  FOR item IN SELECT key,value FROM jsonb_each(p->'rules') LOOP
    SELECT v.hash,v.exigible_desde,v.publicada_desde,v.estado INTO r
      FROM plataforma.nucleo_regla_versiones v
      WHERE v.regla=item.value->>'rule_code' AND v.version=(item.value->>'rule_version')::int;
    IF NOT FOUND OR r.estado<>'PUBLICADA' OR r.hash IS DISTINCT FROM item.value->>'version_sha'
      OR r.exigible_desde IS DISTINCT FROM (item.value->>'enforceable_at')::timestamptz
      OR r.publicada_desde IS DISTINCT FROM (item.value->>'published_at')::timestamptz
      OR item.value ? 'condicion' OR item.value ? 'descripcion'
      THEN RAISE EXCEPTION 'PROJECTION_IDENTITY_OR_AUTHORITY_MISMATCH %',item.key;
    END IF;
    IF item.value->>'package_sha' IS DISTINCT FROM
      plataforma.nucleo_hash_paquete_v1(item.value->>'rule_code',(item.value->>'rule_version')::int)
      THEN RAISE EXCEPTION 'PROJECTION_PACKAGE_SHA_MISMATCH %',item.key; END IF;
  END LOOP;
  IF pg_temp.lf_harness_platform_projection_sha_v1(p) IS DISTINCT FROM
     encode(sha256(convert_to(p::text,'UTF8')),'hex')
    THEN RAISE EXCEPTION 'PROJECTION_REGISTRY_SHA_MISMATCH'; END IF;
  IF (SELECT count(*) FROM jsonb_each(p->'rules')) <>
     (SELECT count(*) FROM plataforma.nucleo_reglas rr JOIN plataforma.nucleo_regla_versiones v ON v.regla=rr.codigo
       WHERE rr.estado='VIGENTE' AND v.estado='PUBLICADA' AND v.publicada_desde<=transaction_timestamp()
        AND (v.vigente_hasta IS NULL OR v.vigente_hasta>transaction_timestamp()))
     THEN RAISE EXCEPTION 'PROJECTION_MISSING_PUBLISHED_RULE'; END IF;
  RAISE NOTICE 'LF_PLATFORM_PROJECTION_REFERENCE_PASS rules=%',(SELECT count(*) FROM jsonb_each(p->'rules'));
  BEGIN
    PERFORM pg_temp.lf_harness_platform_project_registry_v1('ZZT-MISSING','ZZT-PROJECTION-TEST');
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'PLATFORM_PROJECTION_BINDING_MISSING' THEN RAISE; END IF;
    rejected:=true;
  END;
  IF NOT rejected THEN RAISE EXCEPTION 'PROJECTION_MISSING_BINDING_ACCEPTED'; END IF;
  first_pin:=pg_temp.lf_harness_platform_project_registry_v1('ZZT-PLATFORM-PROJECTION','ZZT-PROJECTION-TEST');
  repeat_pin:=pg_temp.lf_harness_platform_project_registry_v1('ZZT-PLATFORM-PROJECTION','ZZT-PROJECTION-TEST');
  IF first_pin->>'status'<>'PROJECTED' OR repeat_pin->>'status'<>'UNCHANGED'
     OR first_pin->>'policy_sha' IS DISTINCT FROM repeat_pin->>'policy_sha'
     OR (SELECT count(*) FROM public.lf_policy_versions)<>1
  THEN RAISE EXCEPTION 'PROJECTION_IDEMPOTENCY_FAILED'; END IF;
  SELECT policy_payload INTO old_payload FROM public.lf_policy_versions WHERE status='ACTIVE';
  -- New scope is a sandbox mutation only, rolled back. No policy or rule is published.
  INSERT INTO plataforma.nucleo_nodos(codigo,padre,nivel,nota)
     VALUES ('ZZT-PROJECTION-NODE','GLOBAL','AMBITO','PG17 sandbox only');
  next_pin:=pg_temp.lf_harness_platform_project_registry_v1('ZZT-PLATFORM-PROJECTION','ZZT-PROJECTION-TEST');
  IF next_pin->>'status'<>'PROJECTED'
     OR next_pin->>'policy_sha'=first_pin->>'policy_sha'
     OR (SELECT count(*) FROM public.lf_policy_versions WHERE status='ACTIVE')<>1
     OR (SELECT count(*) FROM public.lf_policy_versions WHERE status='SUPERSEDED')<>1
     OR NOT EXISTS(SELECT 1 FROM public.lf_policy_versions WHERE status='SUPERSEDED'
       AND policy_sha=first_pin->>'policy_sha' AND policy_payload=old_payload)
     OR NOT EXISTS(SELECT 1 FROM public.lf_policy_versions WHERE status='ACTIVE'
       AND (policy_payload#>'{projection,nodes}') ? 'ZZT-PROJECTION-NODE')
  THEN RAISE EXCEPTION 'PROJECTION_SUCCESSOR_OR_OLD_PIN_FAILED'; END IF;
  RAISE NOTICE 'LF_PLATFORM_PROJECTION_REGISTRY_FIXTURE_PASS';
END
$test$;
ROLLBACK;
),
 CHECK(policy_sha=encode(sha256(convert_to(policy_payload::text,'UTF8')),'hex'))
);
CREATE UNIQUE INDEX ux_lf_policy_versions_one_active ON public.lf_policy_versions(policy_code) WHERE status='ACTIVE';
INSERT INTO public.lf_activos(codigo_activo,metadata) VALUES
 ('ZZT-PLATFORM-PROJECTION','{"source_kind":"PLATFORM_NUCLEO_DERIVED_PROJECTION","projection_schema":"LF_PLATFORM_NUCLEO_PROJECTION_V1"}');
CREATE TEMP TABLE zzt_platform_projection_init(x int);

\ir harness_platform_projection_v1.sql
DO $test$
DECLARE p jsonb; q jsonb; item record; r record; n record; expected jsonb; got jsonb;
BEGIN
  p := pg_temp.lf_harness_platform_projection_v1();
  q := pg_temp.lf_harness_platform_projection_v1();
  IF p IS DISTINCT FROM q THEN RAISE EXCEPTION 'PROJECTION_NOT_STABLE'; END IF;
  IF p->'rules'='{}'::jsonb THEN RAISE EXCEPTION 'PLATFORM_REPLAY_EMPTY'; END IF;
  FOR n IN SELECT codigo FROM plataforma.nucleo_nodos LOOP
    SELECT coalesce(jsonb_agg(e.regla||':'||e.version::text ORDER BY e.regla,e.version),'[]'::jsonb)
      INTO expected FROM plataforma.nucleo_reglas_efectivas_v1(n.codigo,transaction_timestamp()) e
      JOIN plataforma.nucleo_regla_versiones v ON v.regla=e.regla AND v.version=e.version
      WHERE v.estado='PUBLICADA';
    SELECT coalesce(jsonb_agg(x->>'rule_ref' ORDER BY x->>'rule_ref'),'[]'::jsonb)
      INTO got FROM jsonb_array_elements(p->'nodes'->n.codigo) x;
    -- Compare sets; ordering of numeric versions is not authority.
    IF NOT (got @> expected AND expected @> got AND jsonb_array_length(got)=jsonb_array_length(expected))
       THEN RAISE EXCEPTION 'PROJECTION_SCOPE_MISMATCH %',n.codigo; END IF;
  END LOOP;
  FOR item IN SELECT key,value FROM jsonb_each(p->'rules') LOOP
    SELECT v.hash,v.exigible_desde,v.publicada_desde,v.estado INTO r
      FROM plataforma.nucleo_regla_versiones v
      WHERE v.regla=item.value->>'rule_code' AND v.version=(item.value->>'rule_version')::int;
    IF NOT FOUND OR r.estado<>'PUBLICADA' OR r.hash IS DISTINCT FROM item.value->>'version_sha'
      OR r.exigible_desde IS DISTINCT FROM (item.value->>'enforceable_at')::timestamptz
      OR r.publicada_desde IS DISTINCT FROM (item.value->>'published_at')::timestamptz
      OR item.value ? 'condicion' OR item.value ? 'descripcion'
      THEN RAISE EXCEPTION 'PROJECTION_IDENTITY_OR_AUTHORITY_MISMATCH %',item.key;
    END IF;
    IF item.value->>'package_sha' IS DISTINCT FROM
      plataforma.nucleo_hash_paquete_v1(item.value->>'rule_code',(item.value->>'rule_version')::int)
      THEN RAISE EXCEPTION 'PROJECTION_PACKAGE_SHA_MISMATCH %',item.key; END IF;
  END LOOP;
  IF pg_temp.lf_harness_platform_projection_sha_v1(p) IS DISTINCT FROM
     encode(extensions.digest(convert_to(p::text,'UTF8'),'sha256'),'hex')
    THEN RAISE EXCEPTION 'PROJECTION_REGISTRY_SHA_MISMATCH'; END IF;
  RAISE NOTICE 'LF_PLATFORM_PROJECTION_REFERENCE_PASS';
END
$test$;
ROLLBACK;
