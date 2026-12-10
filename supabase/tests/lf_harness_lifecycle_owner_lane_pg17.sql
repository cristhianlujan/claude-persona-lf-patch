-- Disposable PG17 proof for Macrolote 2c: dispatch lane = native owner. Macrolote 1 proof is the fixture.
\i supabase/tests/lf_harness_lifecycle_generic_pg17.sql
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
SELECT 'EXEC-DB-TRAIN-PR5-'||left(:'migration_owner_code',14)||'-R9','ACTUALIZACION_DB_LF','MIGRATION',:'migration_owner_code',
 'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'migration_owner_code'||'.sql','IN_PROGRESS',
 jsonb_build_object('producer','lf-migration-merge-train','pr','5','train_run_id','9');
UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id LIKE 'EXEC-DB-TRAIN-PR1-%';
-- An execution opened by a workflow without executor, queued under the transport name (pre-2c behavior).
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest) VALUES
 ('EXEC-W','OP_GENERICA','PERFIL','PERFIL-W','r','profiles/w','IN_PROGRESS','{"governed_caller_method":"SOME_WORKFLOW_METHOD"}');
INSERT INTO public.lf_operation_execution_steps VALUES ('EXEC-W',0,'init_execution','STEP_CLEAN_PASS','r','{}');
SELECT public.lf_execution_admit_v1('EXEC-W') \gset
INSERT INTO private.lf_harness_dispatch_v1(execution_id,operation_code,cursor_step,lane,classification)
VALUES ('EXEC-W','OP_GENERICA','design','SOME_WORKFLOW_METHOD','RESUME_SAME_EXECUTION');

\i :migration_owner

DO $t$
DECLARE r jsonb;
BEGIN
 PERFORM pg_temp.ok((SELECT lane FROM private.lf_harness_dispatch_v1 WHERE execution_id='EXEC-W' AND status='QUEUED')='NATIVE_OWNER_UNDECLARED','re-laned');
 PERFORM pg_temp.ok(private.lf_execution_lane_v1('EXEC-NEW')='CLAUDE_NATIVE' AND private.lf_execution_lane_v1('EXEC-BLK')='GPT_NATIVE','manifest lane');
 PERFORM pg_temp.ok(private.lf_execution_lane_v1((SELECT execution_id FROM public.lf_operation_execution WHERE execution_id LIKE 'EXEC-DB-TRAIN-PR5-%'))='TRAIN','train lane');
 r := public.lf_harness_dispatch_claim_v1('GPT_NATIVE','gpt:s1');
 PERFORM pg_temp.ok(r->>'outcome'='EMPTY' OR r->>'execution_id'<>'EXEC-W','undeclared not claimable by a native lane');
 r := public.lf_execution_owner_declare_v1('EXEC-W','OTHER','gpt:s1'); PERFORM pg_temp.ok(r->>'code'='OWNER_LANE_INVALID','lane invalid');
 r := public.lf_execution_owner_declare_v1('EXEC-W','GPT_NATIVE','gpt:s1'); PERFORM pg_temp.ok(r->>'outcome'='DECLARED' AND NOT (r->>'idempotent')::boolean,'declared');
 PERFORM pg_temp.ok((SELECT lane FROM private.lf_harness_dispatch_v1 WHERE execution_id='EXEC-W' AND status='QUEUED')='GPT_NATIVE','queue follows owner');
 r := public.lf_execution_owner_declare_v1('EXEC-W','GPT_NATIVE','gpt:s2'); PERFORM pg_temp.ok((r->>'idempotent')::boolean,'idempotent');
 r := public.lf_execution_owner_declare_v1('EXEC-W','CLAUDE_NATIVE','claude:s1'); PERFORM pg_temp.ok(r->>'code'='OWNER_ALREADY_DECLARED','no takeover');
 r := public.lf_execution_owner_declare_v1('EXEC-NEW','GPT_NATIVE','gpt:s1'); PERFORM pg_temp.ok(r->>'code'='OWNER_ALREADY_DECLARED','manifest owner wins');
 r := public.lf_harness_continuity_sweep_v1(50);
 PERFORM pg_temp.ok(EXISTS(SELECT 1 FROM jsonb_array_elements(r->'items') i WHERE i->>'execution_id'='EXEC-W' AND i->>'lane'='GPT_NATIVE'),'sweep lane');
 PERFORM pg_temp.ok(NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r->'items') i WHERE i->>'lane' NOT IN ('GPT_NATIVE','CLAUDE_NATIVE','TRAIN','NATIVE_OWNER_UNDECLARED')),'only owner lanes');
 PERFORM pg_temp.ok(NOT has_function_privilege('anon','public.lf_execution_owner_declare_v1(text,text,text)','EXECUTE')
  AND has_function_privilege('service_role','public.lf_execution_owner_declare_v1(text,text,text)','EXECUTE'),'grants');
END $t$;
\echo LF_HARNESS_LIFECYCLE_OWNER_LANE_PG17_PASS
