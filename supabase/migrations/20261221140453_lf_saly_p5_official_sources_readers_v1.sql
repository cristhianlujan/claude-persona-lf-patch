-- SALY P5 official sources: let the read-only database role run the two sealed-data readers
-- the P5 export uses (saly.company_profile_v1 and saly.client_company_v1).
-- pg_read_all_data members can already read every table these functions read, so this adds no
-- new data access; app roles (anon, authenticated) stay without access.
-- Route only: ACT-0001 -> ACTUALIZACION_DB_LF -> LF Migration Merge Train exact-head.
BEGIN;

DO $preflight$
BEGIN
 IF to_regprocedure('saly.company_profile_v1(text,text)') IS NULL
 OR to_regprocedure('saly.client_company_v1(text,text,text)') IS NULL
 THEN RAISE EXCEPTION 'SALY_P5_OFFICIAL_READERS_BASELINE_DRIFT'; END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='pg_read_all_data')
 THEN RAISE EXCEPTION 'SALY_P5_OFFICIAL_READERS_ROLE_MISSING'; END IF;
 IF has_function_privilege('pg_read_all_data','saly.client_company_v1(text,text,text)','EXECUTE')
 THEN RAISE EXCEPTION 'SALY_P5_OFFICIAL_READERS_ALREADY_GRANTED'; END IF;
END $preflight$;

GRANT EXECUTE ON FUNCTION saly.company_profile_v1(text,text), saly.client_company_v1(text,text,text)
 TO pg_read_all_data;

DO $postflight$
DECLARE r text;
BEGIN
 IF NOT has_function_privilege('pg_read_all_data','saly.company_profile_v1(text,text)','EXECUTE')
 OR NOT has_function_privilege('pg_read_all_data','saly.client_company_v1(text,text,text)','EXECUTE')
 THEN RAISE EXCEPTION 'SALY_P5_OFFICIAL_READERS_NOT_GRANTED'; END IF;
 FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname=r) AND (
     has_function_privilege(r,'saly.company_profile_v1(text,text)','EXECUTE')
     OR has_function_privilege(r,'saly.client_company_v1(text,text,text)','EXECUTE'))
  THEN RAISE EXCEPTION 'SALY_P5_OFFICIAL_READERS_APP_ROLE_ACCESS'; END IF;
 END LOOP;
END $postflight$;

COMMIT;
