-- LF Adaptive Harness, Macrolote 2b: scheduled continuity sweep and dispatch.
-- One pg_cron job refreshes the dispatch queue: IN_PROGRESS executions without a live lease are classified by the sweep
-- and queued for their owning native lane; stale claims (claimed, no live lease, past the configured TTL) are released
-- so another session of the same lane can resume the same execution. The tick writes only Harness tables (queue and
-- its own tick log); it never changes an execution, never calls Edge, a network service or a paid provider.
-- Cadence, limits, TTL and retention are configuration, not code.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_lifecycle_dispatch_schedule_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_DISPATCH_SCHEDULE_TRAIN_AUTHORITY_REQUIRED'; END IF;
END $authority$;

DO $preflight$
BEGIN
 IF to_regprocedure('public.lf_harness_dispatch_enqueue_v1(integer)') IS NULL OR to_regclass('private.lf_harness_dispatch_v1') IS NULL
  OR to_regprocedure('cron.schedule(text,text,text)') IS NULL THEN
  RAISE EXCEPTION 'HARNESS_DISPATCH_SCHEDULE_PREFLIGHT_DEPENDENCY_MISSING'; END IF;
 IF EXISTS (SELECT 1 FROM cron.job WHERE jobname='lf-harness-dispatch-v1') THEN RAISE EXCEPTION 'HARNESS_DISPATCH_CRON_ALREADY_PRESENT'; END IF;
END $preflight$;

CREATE TABLE private.lf_harness_dispatch_config_v1(
 config_id integer PRIMARY KEY CHECK (config_id=1),
 enabled boolean NOT NULL,
 sweep_limit integer NOT NULL CHECK (sweep_limit BETWEEN 1 AND 2000),
 claim_ttl interval NOT NULL CHECK (claim_ttl BETWEEN interval '5 minutes' AND interval '2 days'),
 tick_retention interval NOT NULL CHECK (tick_retention BETWEEN interval '1 day' AND interval '90 days'));
INSERT INTO private.lf_harness_dispatch_config_v1 VALUES (1,true,500,interval '2 hours',interval '14 days');

CREATE TABLE private.lf_harness_dispatch_ticks_v1(
 tick_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 ticked_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 enqueued integer NOT NULL, released integer NOT NULL, pruned integer NOT NULL, counts jsonb NOT NULL, duration_ms numeric NOT NULL);

CREATE FUNCTION private.lf_harness_dispatch_tick_v1() RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE c private.lf_harness_dispatch_config_v1; t0 timestamptz := clock_timestamp(); rel int := 0; pr int := 0; r jsonb;
BEGIN
 SELECT * INTO c FROM private.lf_harness_dispatch_config_v1 WHERE config_id=1;
 IF NOT FOUND OR NOT c.enabled THEN RETURN jsonb_build_object('outcome','DISABLED'); END IF;
 -- Release stale claims: the claimant is gone (no live lease) and the TTL passed. History is kept (SUPERSEDED).
 UPDATE private.lf_harness_dispatch_v1 d SET status='SUPERSEDED',closed_at=clock_timestamp()
 WHERE d.status='CLAIMED' AND d.claimed_at<clock_timestamp()-c.claim_ttl
 AND NOT EXISTS (SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=d.execution_id
   AND e.lease_expires_at IS NOT NULL AND e.lease_expires_at>clock_timestamp());
 GET DIAGNOSTICS rel = ROW_COUNT;
 r := public.lf_harness_dispatch_enqueue_v1(c.sweep_limit);
 DELETE FROM private.lf_harness_dispatch_ticks_v1 WHERE ticked_at<clock_timestamp()-c.tick_retention;
 GET DIAGNOSTICS pr = ROW_COUNT;
 INSERT INTO private.lf_harness_dispatch_ticks_v1(enqueued,released,pruned,counts,duration_ms)
 VALUES ((r->>'enqueued')::int,rel,pr,coalesce(r->'counts','{}'::jsonb),round(extract(epoch FROM clock_timestamp()-t0)*1000,3));
 RETURN jsonb_build_object('outcome','TICKED','enqueued',(r->>'enqueued')::int,'released',rel,'pruned',pr,'counts',r->'counts');
END $fn$;

-- Read model for native sessions and operators (through Edge/service_role): queue by lane and last tick.
CREATE FUNCTION public.lf_harness_dispatch_status_v1() RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
 SELECT jsonb_build_object('schema_version','LF_HARNESS_DISPATCH_STATUS_V1',
  'queue',(SELECT coalesce(jsonb_object_agg(k,n),'{}'::jsonb) FROM (SELECT lane||':'||status k,count(*) n FROM private.lf_harness_dispatch_v1
     WHERE status IN ('QUEUED','CLAIMED') GROUP BY 1) q),
  'last_tick',(SELECT to_jsonb(t) FROM private.lf_harness_dispatch_ticks_v1 t ORDER BY tick_id DESC LIMIT 1),
  'config',(SELECT to_jsonb(c)-'config_id' FROM private.lf_harness_dispatch_config_v1 c WHERE config_id=1)) $fn$;

REVOKE ALL ON private.lf_harness_dispatch_config_v1, private.lf_harness_dispatch_ticks_v1 FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.lf_harness_dispatch_tick_v1() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.lf_harness_dispatch_status_v1() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_harness_dispatch_status_v1() TO service_role;

DO $job$
BEGIN
 PERFORM cron.schedule('lf-harness-dispatch-v1','*/10 * * * *','select private.lf_harness_dispatch_tick_v1();');
 IF NOT EXISTS (SELECT 1 FROM cron.job WHERE jobname='lf-harness-dispatch-v1' AND active
   AND command='select private.lf_harness_dispatch_tick_v1();') THEN RAISE EXCEPTION 'HARNESS_DISPATCH_CRON_NOT_ACTIVE'; END IF;
END $job$;
COMMIT;
-- Rollback (if needed, by a governed migration): select cron.unschedule('lf-harness-dispatch-v1');
