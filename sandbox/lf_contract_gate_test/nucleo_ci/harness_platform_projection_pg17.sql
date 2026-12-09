-- SANDBOX ONLY. Run after replay of actual plataforma migrations in isolated PG17.
-- Use psql -v ON_ERROR_STOP=1 -f this_file; no DB credentials or live endpoint.
BEGIN;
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
