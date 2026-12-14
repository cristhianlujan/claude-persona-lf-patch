-- Isolated schema-only negative and default checks. No authority is seeded.
BEGIN;
DO $check$
DECLARE n integer;
BEGIN
 SELECT count(*) INTO n FROM pg_attribute
 WHERE attrelid='public.lf_sandbox_runs'::regclass AND attname='production_blocked' AND attnotnull;
 IF n<>1 THEN RAISE EXCEPTION 'NORMATIVE_REPLAY_CATALOG_DRIFT:public.lf_sandbox_runs'; END IF;
 IF (SELECT pg_get_expr(d.adbin,d.adrelid) FROM pg_attrdef d JOIN pg_attribute a
      ON a.attrelid=d.adrelid AND a.attnum=d.adnum
      WHERE d.adrelid='public.lf_sandbox_runs'::regclass AND a.attname='production_blocked') IS DISTINCT FROM 'true'
 THEN RAISE EXCEPTION 'NORMATIVE_REPLAY_CATALOG_DEFAULT_DRIFT:public.lf_sandbox_runs'; END IF;
 IF EXISTS (SELECT 1 FROM public.lf_operation_effect_guard)
 OR EXISTS (SELECT 1 FROM private.lf_orchestrator_dispatch_receipts_v1)
 OR EXISTS (SELECT 1 FROM public.lf_sandbox_runs)
 THEN RAISE EXCEPTION 'NORMATIVE_REPLAY_CATALOG_DRIFT:sandbox_effect'; END IF;
 RAISE NOTICE 'NORMATIVE_REPLAY_SANDBOX_SCHEMA_PASS fixture_only=true effect_authority=false';
END $check$;
ROLLBACK;
