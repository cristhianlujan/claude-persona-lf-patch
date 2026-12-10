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
 CHECK(policy_sha ~ '^[0-9a-f]{64}$'),
 CHECK(policy_sha=encode(sha256(convert_to(policy_payload::text,'UTF8')),'hex'))
);
CREATE UNIQUE INDEX ux_lf_policy_versions_one_active ON public.lf_policy_versions(policy_code) WHERE status='ACTIVE';
INSERT INTO public.lf_activos(codigo_activo,metadata) VALUES
 ('ZZT-PLATFORM-PROJECTION','{"source_kind":"PLATFORM_NUCLEO_DERIVED_PROJECTION","projection_schema":"LF_PLATFORM_NUCLEO_PROJECTION_V1"}');
CREATE TABLE public.lf_operation_execution (
 execution_id text PRIMARY KEY, started_at timestamptz NOT NULL, manifest jsonb NOT NULL
);
CREATE TEMP TABLE zzt_platform_projection_init(x int);

\ir harness_platform_projection_v1.sql
DO $test$
DECLARE p jsonb; q jsonb; item record; r record; n record; expected jsonb; got jsonb;
  first_pin jsonb; repeat_pin jsonb; next_pin jsonb; old_payload jsonb; rejected boolean:=false; pin_result jsonb; snapshot jsonb;
  continuity_ref text; facts jsonb; observed jsonb; native_ref text; native_facts jsonb;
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
  -- Time-separated historical pin fixture: no real execution is created.
  UPDATE public.lf_policy_versions SET effective_at=transaction_timestamp()-interval '2 seconds'
    WHERE status='ACTIVE';
  snapshot:=jsonb_build_object('operation_policy_snapshots',jsonb_build_object('PLATFORM_NUCLEO',
    jsonb_build_object('policy_code',first_pin->>'policy_code','policy_version',first_pin->>'policy_version',
      'policy_sha',first_pin->>'policy_sha')));
  INSERT INTO public.lf_operation_execution VALUES
    ('ZZT-PIN',transaction_timestamp()-interval '1 second',snapshot),
    ('ZZT-TAMPER',transaction_timestamp()-interval '1 second',
      jsonb_set(snapshot,'{operation_policy_snapshots,PLATFORM_NUCLEO,policy_sha}',to_jsonb(repeat('0',64)))),
    ('ZZT-NO-PIN',transaction_timestamp()-interval '1 second','{}'::jsonb);
  pin_result:=pg_temp.lf_harness_platform_pin_read_v1('ZZT-PIN','GLOBAL');
  IF pin_result->>'status' IS DISTINCT FROM 'PIN_VALID_CURRENT'
     OR pin_result->>'effect_authority' IS DISTINCT FROM 'false'
     OR jsonb_array_length(pin_result->'rule_refs')<>(SELECT count(*) FROM jsonb_each(p->'rules'))
     OR pg_temp.lf_harness_platform_pin_read_v1('ZZT-TAMPER','GLOBAL')->>'code' IS DISTINCT FROM 'PLATFORM_POLICY_PIN_INVALID'
     OR pg_temp.lf_harness_platform_pin_read_v1('ZZT-NO-PIN','GLOBAL')->>'code' IS DISTINCT FROM 'PLATFORM_POLICY_PIN_MISSING'
     OR pg_temp.lf_harness_platform_pin_read_v1('ZZT-PIN','ZZT-ABSENT')->>'code' IS DISTINCT FROM 'PLATFORM_SCOPE_NOT_PINNED'
  THEN RAISE EXCEPTION 'PLATFORM_PIN_READ_OR_NEGATIVE_FAILED'; END IF;
  -- Canonical rule conditions, test facts only. This verifies the adapter, not runtime truth.
  SELECT key INTO STRICT continuity_ref FROM jsonb_each(p->'rules')
    WHERE value->>'rule_code'='CONTINUOUS_EXECUTION_ENFORCEMENT';
  SELECT entrada INTO STRICT facts FROM plataforma.nucleo_regla_pruebas
    WHERE regla='CONTINUOUS_EXECUTION_ENFORCEMENT' AND version=(p#>>ARRAY['rules',continuity_ref,'rule_version'])::int
      AND esperado='false'::jsonb ORDER BY plataforma.nucleo_regla_pruebas.n LIMIT 1;
  observed:=pg_temp.lf_harness_platform_predicate_v1('ZZT-PIN','GLOBAL',continuity_ref,facts);
  IF observed->>'status' IS DISTINCT FROM 'PREDICATE_OBSERVED' OR observed->'predicate' IS DISTINCT FROM 'false'::jsonb
     OR observed->>'effect_authority' IS DISTINCT FROM 'false'
     OR observed->>'applicability_certified' IS DISTINCT FROM 'false'
  THEN RAISE EXCEPTION 'PLATFORM_CONTINUITY_PREDICATE_PASS_CASE %',observed; END IF;
  observed:=pg_temp.lf_harness_platform_predicate_v1('ZZT-PIN','GLOBAL',continuity_ref,
    facts||jsonb_build_object('next_eligible_step_dispatched',false));
  IF observed->'predicate' IS DISTINCT FROM 'true'::jsonb OR observed->>'normative_effect' IS DISTINCT FROM 'BLOQUEAR'
  THEN RAISE EXCEPTION 'PLATFORM_CONTINUITY_PREDICATE_NEGATIVE %',observed; END IF;
  IF pg_temp.lf_harness_platform_predicate_v1('ZZT-PIN','GLOBAL',continuity_ref,
       facts-'next_eligible_step_dispatched')->>'code' IS DISTINCT FROM 'PLATFORM_FACT_MISSING'
     OR pg_temp.lf_harness_platform_predicate_v1('ZZT-PIN','GLOBAL',continuity_ref,
       facts||jsonb_build_object('next_eligible_step_dispatched','true'))->>'code' IS DISTINCT FROM 'PLATFORM_FACT_TYPE_INVALID'
     OR pg_temp.lf_harness_platform_predicate_v1('ZZT-PIN','GLOBAL',continuity_ref,
       facts||jsonb_build_object('ZZT-unbound',true))->>'code' IS DISTINCT FROM 'PLATFORM_UNDECLARED_FACT'
     OR pg_temp.lf_harness_platform_predicate_v1('ZZT-TAMPER','GLOBAL',continuity_ref,facts)->>'code' IS DISTINCT FROM 'PLATFORM_POLICY_PIN_INVALID'
     OR pg_temp.lf_harness_platform_predicate_v1('ZZT-PIN','GLOBAL','ZZT-OUTSIDE:1',facts)->>'code' IS DISTINCT FROM 'PLATFORM_RULE_OUTSIDE_PINNED_SCOPE'
  THEN RAISE EXCEPTION 'PLATFORM_PREDICATE_ADMISSION_NEGATIVES_FAILED'; END IF;
  SELECT key INTO STRICT native_ref FROM jsonb_each(p->'rules')
    WHERE value->>'rule_code'='NATIVE_EXECUTOR_PROVENANCE';
  SELECT entrada INTO STRICT native_facts FROM plataforma.nucleo_regla_pruebas
    WHERE regla='NATIVE_EXECUTOR_PROVENANCE' AND version=(p#>>ARRAY['rules',native_ref,'rule_version'])::int
      AND esperado='false'::jsonb ORDER BY plataforma.nucleo_regla_pruebas.n LIMIT 1;
  observed:=pg_temp.lf_harness_platform_predicate_v1('ZZT-PIN','GLOBAL',native_ref,native_facts);
  IF observed->'predicate' IS DISTINCT FROM 'false'::jsonb
     OR observed->'dependencies' IS DISTINCT FROM p#>ARRAY['rules',native_ref,'dependencies']
     OR observed->>'dependencies_certified' IS DISTINCT FROM 'false'
  THEN RAISE EXCEPTION 'PLATFORM_PARAMETER_PREDICATE_FAILED %',observed; END IF;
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
  pin_result:=pg_temp.lf_harness_platform_pin_read_v1('ZZT-PIN','GLOBAL');
  IF pin_result->>'status' IS DISTINCT FROM 'PIN_VALID_HISTORICAL_REVALIDATE'
     OR pin_result->>'policy_sha' IS DISTINCT FROM first_pin->>'policy_sha'
     OR (SELECT manifest FROM public.lf_operation_execution WHERE execution_id='ZZT-PIN') IS DISTINCT FROM snapshot
  THEN RAISE EXCEPTION 'PLATFORM_HISTORICAL_PIN_REVALIDATION_FAILED'; END IF;
  IF pg_temp.lf_harness_platform_predicate_v1('ZZT-PIN','GLOBAL',continuity_ref,facts)->>'code'
      IS DISTINCT FROM 'PLATFORM_PIN_REVALIDATION_REQUIRED'
  THEN RAISE EXCEPTION 'PLATFORM_HISTORICAL_PREDICATE_ACCEPTED'; END IF;
  RAISE NOTICE 'LF_PLATFORM_PREDICATE_FIXTURE_PASS';
  RAISE NOTICE 'LF_PLATFORM_PROJECTION_PIN_FIXTURE_PASS';
  RAISE NOTICE 'LF_PLATFORM_PROJECTION_REGISTRY_FIXTURE_PASS';
END
$test$;
ROLLBACK;
