-- Rollback test for 20261221050000_lf_saly_p5_official_sources_readers_v1.sql (run after it).
-- A pg_read_all_data member can run both readers; app roles cannot. Nothing persists.
\set ON_ERROR_STOP on
BEGIN;
-- Every pg_read_all_data member in production (postgres, supabase_etl_admin, supabase_read_only_user)
-- has BYPASSRLS, read 21/12/2026; the probe mirrors that.
CREATE ROLE saly_p5_reader_probe NOLOGIN BYPASSRLS IN ROLE pg_read_all_data;
SET LOCAL ROLE saly_p5_reader_probe;
DO $t$
DECLARE v jsonb;
BEGIN
 v:=saly.client_company_v1('SALY-001','SIM-ALTO-HUARANGO');
 IF v->>'client_code'<>'SIM-ALTO-HUARANGO' OR length(v->>'facts_sha256')<>64 THEN RAISE EXCEPTION 'T1_CLIENT_READ'; END IF;
 v:=saly.company_profile_v1('SALY-001');
 IF v->>'schema'<>'SALY_COMPANY_PROFILE_V1' THEN RAISE EXCEPTION 'T2_PROFILE_READ'; END IF;
END $t$;
RESET ROLE;
DO $t$
BEGIN
 IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon')
 AND (has_function_privilege('anon','saly.client_company_v1(text,text,text)','EXECUTE')
      OR has_function_privilege('authenticated','saly.company_profile_v1(text,text)','EXECUTE'))
 THEN RAISE EXCEPTION 'T3_APP_ROLE_ACCESS'; END IF;
 RAISE NOTICE 'SALY_P5_OFFICIAL_READERS_V1_ROLLBACK_OK 3/3';
END $t$;
ROLLBACK;
