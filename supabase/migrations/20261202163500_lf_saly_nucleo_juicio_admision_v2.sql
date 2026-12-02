-- SALY only, prospective enforcement. Historical judgments remain untouched.
BEGIN;
CREATE FUNCTION saly.fn_nucleo_juicio_admision_v2() RETURNS trigger
LANGUAGE plpgsql SET search_path TO pg_catalog,saly
AS $guard$
DECLARE
  expected text[] := ARRAY['CAL_ACCIONABLE','CAL_ALCANCE','CAL_CLARIDAD','COH_EFECTO','COH_TEXTO_CONDICION','SEM_NO_CONTRADICE','SEM_NO_DUPLICA'];
  k text; s jsonb; n numeric; failed integer:=0; e text; a text; c text;
BEGIN
  IF (SELECT array_agg(codigo ORDER BY codigo COLLATE "C") FROM saly.nucleo_rubrica WHERE estado='ACTIVO') IS DISTINCT FROM expected
     OR jsonb_typeof(NEW.puntajes) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'SALY_JUDGE_RUBRIC_INVALID' USING ERRCODE='23514';
  END IF;
  IF (SELECT array_agg(key ORDER BY key COLLATE "C") FROM jsonb_object_keys(NEW.puntajes) AS x(key)) IS DISTINCT FROM expected THEN
    RAISE EXCEPTION 'SALY_JUDGE_RUBRIC_INVALID' USING ERRCODE='23514';
  END IF;
  FOREACH k IN ARRAY expected LOOP
    s:=NEW.puntajes->k;
    IF jsonb_typeof(s) IS DISTINCT FROM 'object' OR jsonb_typeof(s->'puntaje') IS DISTINCT FROM 'number' THEN
      RAISE EXCEPTION 'SALY_JUDGE_RUBRIC_INVALID: %',k USING ERRCODE='23514';
    END IF;
    n:=(s->>'puntaje')::numeric;
    IF n NOT BETWEEN 0 AND 1 THEN RAISE EXCEPTION 'SALY_JUDGE_RUBRIC_INVALID: %',k USING ERRCODE='23514'; END IF;
    IF n=1 THEN
      IF EXISTS(SELECT 1 FROM unnest(ARRAY['observacion','argumento','correccion']) AS f(key)
         WHERE s ? f.key AND s->f.key <> 'null'::jsonb AND s->f.key <> '""'::jsonb) THEN
        RAISE EXCEPTION 'SALY_JUDGE_VERDICT_INCONSISTENT: %',k USING ERRCODE='23514';
      END IF;
    ELSE
      failed:=failed+1;
      IF EXISTS(SELECT 1 FROM unnest(ARRAY['evidencia','argumento','correccion']) AS f(key)
         WHERE jsonb_typeof(s->f.key) IS DISTINCT FROM 'string' OR coalesce(s->>f.key,'') !~ '[^[:space:]]') THEN
        RAISE EXCEPTION 'SALY_JUDGE_REASON_REQUIRED: %',k USING ERRCODE='23514';
      END IF;
      e:=regexp_replace(s->>'evidencia','^[[:space:]]+|[[:space:]]+$','','g');
      a:=regexp_replace(s->>'argumento','^[[:space:]]+|[[:space:]]+$','','g');
      c:=regexp_replace(s->>'correccion','^[[:space:]]+|[[:space:]]+$','','g');
      IF lower(e)=lower(a) OR lower(e)=lower(c) OR lower(a)=lower(c)
         OR s->>'observacion' IS DISTINCT FROM ('Evidencia: '||e||' | Argumento: '||a||' | Corrección: '||c) THEN
        RAISE EXCEPTION 'SALY_JUDGE_REASON_REQUIRED: %',k USING ERRCODE='23514';
      END IF;
    END IF;
  END LOOP;
  IF NEW.veredicto IS DISTINCT FROM CASE WHEN failed=0 THEN 'PASS' ELSE 'DEVOLVER' END THEN
    RAISE EXCEPTION 'SALY_JUDGE_VERDICT_INCONSISTENT' USING ERRCODE='23514';
  END IF;
  RETURN NEW;
END;
$guard$;
REVOKE ALL ON FUNCTION saly.fn_nucleo_juicio_admision_v2() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER trg_nucleo_juicio_admision_v2 BEFORE INSERT ON saly.nucleo_juicios
FOR EACH ROW EXECUTE FUNCTION saly.fn_nucleo_juicio_admision_v2();
COMMIT;
