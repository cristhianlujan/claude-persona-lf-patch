-- Disposable PG17 proof for Macrolote 2b: scheduled sweep/dispatch tick. pg_cron is stubbed (schema cron, job table,
-- schedule function) with the production signature; the Macrolote 1 proof is the fixture.
\i supabase/tests/lf_harness_lifecycle_generic_pg17.sql
CREATE SCHEMA cron;
CREATE TABLE cron.job(jobid bigserial PRIMARY KEY, jobname text UNIQUE, schedule text, command text, active boolean DEFAULT true);
CREATE FUNCTION cron.schedule(n text,s text,c text) RETURNS bigint LANGUAGE sql AS
 $$ INSERT INTO cron.job(jobname,schedule,command) VALUES (n,s,c) RETURNING jobid $$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
SELECT 'EXEC-DB-TRAIN-PR4-'||left(:'migration_dispatch_code',14)||'-R9','ACTUALIZACION_DB_LF','MIGRATION',:'migration_dispatch_code',
 'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'migration_dispatch_code'||'.sql','IN_PROGRESS',
 jsonb_build_object('producer','lf-migration-merge-train','pr','4','train_run_id','9');
UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id LIKE 'EXEC-DB-TRAIN-PR1-%';

\i :migration_dispatch

DO $t$
DECLARE r jsonb; d bigint;
BEGIN
 PERFORM pg_temp.ok((SELECT schedule FROM cron.job WHERE jobname='lf-harness-dispatch-v1')='*/10 * * * *','cron scheduled');
 -- A resumable execution with no lease is queued for its lane on the tick.
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest) VALUES
  ('EXEC-T','OP_GENERICA','PERFIL','PERFIL-T','r','profiles/t','IN_PROGRESS','{"executor_mode":"GPT_NATIVE"}');
 INSERT INTO public.lf_operation_execution_steps VALUES ('EXEC-T',0,'init_execution','STEP_CLEAN_PASS','r','{}');
 PERFORM public.lf_execution_admit_v1('EXEC-T');
 r := private.lf_harness_dispatch_tick_v1(); PERFORM pg_temp.ok(r->>'outcome'='TICKED' AND (r->>'enqueued')::int>=1,'tick enqueues '||r::text);
 PERFORM pg_temp.ok(EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 WHERE execution_id='EXEC-T' AND status='QUEUED' AND lane='GPT_NATIVE'),'queued in lane');
 r := private.lf_harness_dispatch_tick_v1(); PERFORM pg_temp.ok((SELECT count(*) FROM private.lf_harness_dispatch_v1 WHERE execution_id='EXEC-T' AND status IN ('QUEUED','CLAIMED'))=1,'idempotent tick');
 -- Claimed and abandoned: released after TTL, then re-queued for the same execution.
 r := public.lf_harness_dispatch_claim_v1('GPT_NATIVE','gpt:session-a');
 WHILE r->>'outcome'='CLAIMED' AND r->>'execution_id'<>'EXEC-T' LOOP r := public.lf_harness_dispatch_claim_v1('GPT_NATIVE','gpt:session-a'); END LOOP;
 PERFORM pg_temp.ok(r->>'execution_id'='EXEC-T','claimed');
 SELECT dispatch_id INTO d FROM private.lf_harness_dispatch_v1 WHERE execution_id='EXEC-T' AND status='CLAIMED';
 r := private.lf_harness_dispatch_tick_v1(); PERFORM pg_temp.ok((r->>'released')::int=0,'fresh claim kept');
 UPDATE private.lf_harness_dispatch_v1 SET claimed_at=clock_timestamp()-interval '3 hours' WHERE dispatch_id=d;
 UPDATE public.lf_operation_execution SET lease_owner='gpt:session-a',lease_expires_at=clock_timestamp()+interval '1 hour' WHERE execution_id='EXEC-T';
 r := private.lf_harness_dispatch_tick_v1(); PERFORM pg_temp.ok((SELECT status FROM private.lf_harness_dispatch_v1 WHERE dispatch_id=d)='CLAIMED','live lease keeps claim');
 UPDATE public.lf_operation_execution SET lease_expires_at=clock_timestamp()-interval '1 minute' WHERE execution_id='EXEC-T';
 r := private.lf_harness_dispatch_tick_v1();
 PERFORM pg_temp.ok((r->>'released')::int=1 AND (SELECT status FROM private.lf_harness_dispatch_v1 WHERE dispatch_id=d)='SUPERSEDED'
  AND EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 WHERE execution_id='EXEC-T' AND status='QUEUED' AND dispatch_id>d),'released and re-queued '||r::text);
 -- Disabled by configuration: no writes.
 UPDATE private.lf_harness_dispatch_config_v1 SET enabled=false;
 PERFORM pg_temp.ok(private.lf_harness_dispatch_tick_v1()->>'outcome'='DISABLED','disabled');
 UPDATE private.lf_harness_dispatch_config_v1 SET enabled=true;
 r := public.lf_harness_dispatch_status_v1(); PERFORM pg_temp.ok((r#>>'{queue,GPT_NATIVE:QUEUED}')::int>=1 AND r->'last_tick' IS NOT NULL,'status '||r::text);
 PERFORM pg_temp.ok(NOT has_function_privilege('anon','public.lf_harness_dispatch_status_v1()','EXECUTE')
  AND NOT has_function_privilege('service_role','private.lf_harness_dispatch_tick_v1()','EXECUTE'),'grants');
END $t$;
\echo LF_HARNESS_LIFECYCLE_DISPATCH_SCHEDULE_PG17_PASS
