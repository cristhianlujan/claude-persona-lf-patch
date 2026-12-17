-- Delta-only assertions after the existing disposable lifecycle facts fixture.
-- Queue, owner and execution data below are isolated; no BOUND normative receipt is manufactured.
ALTER TABLE public.lf_operation_execution ADD COLUMN lease_fence bigint DEFAULT 0, ADD COLUMN completed_at timestamptz;
CREATE TABLE public.v_lf_operation_execution_judge(execution_id text PRIMARY KEY,required_steps bigint,required_steps_pass bigint,fail_count bigint,blocked_count bigint,judge_result text);
UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE operation_code='ACTUALIZACION_DB_LF';
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
SELECT 'EXEC-DB-TRAIN-PR5-'||left(:'migration_owner_code',14)||'-R9','ACTUALIZACION_DB_LF','MIGRATION',:'migration_owner_code',
 'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'migration_owner_code'||'.sql','IN_PROGRESS',
 jsonb_build_object('producer','lf-migration-merge-train','pr','5','train_run_id','9');
\i :migration_owner
UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE operation_code='ACTUALIZACION_DB_LF';
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
SELECT 'EXEC-DB-TRAIN-PR8-'||left(:'migration_producer_code',14)||'-R9','ACTUALIZACION_DB_LF','MIGRATION',:'migration_producer_code',
 'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'migration_producer_code'||'.sql','IN_PROGRESS',
 jsonb_build_object('producer','lf-migration-merge-train','pr','8','train_run_id','9');
\i :migration_producer
DO $t$
DECLARE f jsonb; r jsonb;
BEGIN
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
 VALUES('EXEC-CONTINUITY','OP_GENERICA','PERFIL','PERFIL-CONTINUITY','r','profiles/continuity','IN_PROGRESS','{"executor_mode":"GPT_NATIVE"}');
 INSERT INTO public.lf_operation_execution_steps VALUES('EXEC-CONTINUITY',0,'init_execution','STEP_CLEAN_PASS','r','{}',now());
 r:=public.lf_execution_admit_v1('EXEC-CONTINUITY');
 PERFORM pg_temp.ok(r->>'outcome'='ADMITTED','fixture admission '||r::text);
 UPDATE public.lf_operation_execution SET lease_owner='gpt:worker',lease_expires_at=clock_timestamp()+interval '1 hour',lease_fence=1
 WHERE execution_id='EXEC-CONTINUITY';
 f:=public.lf_execution_facts_v1('EXEC-CONTINUITY','E8');
 PERFORM pg_temp.ok(f#>'{resolved,next_eligible_step_dispatched}'='null'::jsonb,'lease alone not dispatch');
 INSERT INTO private.lf_harness_dispatch_v1(execution_id,operation_code,cursor_step,lane,classification)
 VALUES('EXEC-CONTINUITY','OP_GENERICA','design','GPT_NATIVE','RESUME_SAME_EXECUTION');
 f:=public.lf_execution_facts_v1('EXEC-CONTINUITY','E8');
 PERFORM pg_temp.ok(f#>'{resolved,next_eligible_step_dispatched}'='null'::jsonb,'queued alone not dispatch');
 UPDATE private.lf_harness_dispatch_v1 SET status='CLAIMED',claimed_by='gpt:worker',claimed_at=clock_timestamp(),cursor_step='build'
 WHERE execution_id='EXEC-CONTINUITY';
 f:=public.lf_execution_facts_v1('EXEC-CONTINUITY','E8');
 PERFORM pg_temp.ok(f#>'{resolved,next_eligible_step_dispatched}'='false'::jsonb,'wrong claimed cursor contradicted');
 UPDATE private.lf_harness_dispatch_v1 SET cursor_step='design',lane='CLAUDE_NATIVE' WHERE execution_id='EXEC-CONTINUITY';
 f:=public.lf_execution_facts_v1('EXEC-CONTINUITY','E8');
 PERFORM pg_temp.ok(f#>'{resolved,authorized_executor_and_resume_bound}'='false'::jsonb AND f#>'{resolved,next_eligible_step_dispatched}'='false'::jsonb,'wrong lane contradicted');
 UPDATE private.lf_harness_dispatch_v1 SET lane='GPT_NATIVE',claimed_by='gpt:other' WHERE execution_id='EXEC-CONTINUITY';
 f:=public.lf_execution_facts_v1('EXEC-CONTINUITY','E8');
 PERFORM pg_temp.ok(f#>'{resolved,authorized_executor_and_resume_bound}'='false'::jsonb
  AND f#>'{resolved,next_eligible_step_dispatched}'='null'::jsonb,'wrong lease owner not authorized');
 UPDATE private.lf_harness_dispatch_v1 SET claimed_by='gpt:worker' WHERE execution_id='EXEC-CONTINUITY';
 f:=public.lf_execution_facts_v1('EXEC-CONTINUITY','E8');
 PERFORM pg_temp.ok(f#>'{resolved,next_eligible_step_dispatched}'='true'::jsonb
  AND f#>'{resolved,authorized_executor_and_resume_bound}'='null'::jsonb
  AND f#>>'{continuity_readback,owner,reason}'='NATIVE_OWNER_RECEIPT_UNATTESTED'
  AND f->>'continuity_readback_sha256'=private.lf_sha256_jsonb_v1(f->'continuity_readback')
  AND f#>>'{continuity_readback,evidence_registered}'='false','exact dispatch not owner authority '||f::text);
 UPDATE public.lf_operation_execution SET lease_expires_at=clock_timestamp()-interval '1 second' WHERE execution_id='EXEC-CONTINUITY';
 f:=public.lf_execution_facts_v1('EXEC-CONTINUITY','E8');
 PERFORM pg_temp.ok(f#>'{resolved,next_eligible_step_dispatched}'='null'::jsonb,'expired fence not dispatch proof');
 UPDATE private.lf_harness_dispatch_v1 SET status='SUPERSEDED' WHERE execution_id='EXEC-CONTINUITY';
 INSERT INTO public.lf_operation_execution_steps VALUES('EXEC-CONTINUITY',1,'design','BLOCKED_STEP_NOT_CLEAN','r','{}',now());
 f:=public.lf_execution_facts_v1('EXEC-CONTINUITY','E8');
 PERFORM pg_temp.ok(f#>'{resolved,terminal_or_blocker_claim_valid}'='false'::jsonb,'blocker without reason');
 UPDATE public.lf_operation_execution_steps SET evidence_payload='{"blocking_code":"MISSING_SOURCE"}' WHERE execution_id='EXEC-CONTINUITY' AND step_id='design';
 f:=public.lf_execution_facts_v1('EXEC-CONTINUITY','E8');
 PERFORM pg_temp.ok(f#>'{resolved,terminal_or_blocker_claim_valid}'='null'::jsonb
  AND f#>>'{continuity_readback,terminal,reason}'='BLOCKER_READBACK_PRESENT_RETURN_UNATTESTED','blocker code not return');
 UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=clock_timestamp() WHERE execution_id='EXEC-CONTINUITY';
 f:=public.lf_execution_facts_v1('EXEC-CONTINUITY','E8');
 PERFORM pg_temp.ok(f#>'{resolved,terminal_or_blocker_claim_valid}'='false'::jsonb,'completed with pending contradicted');
 UPDATE public.lf_operation_execution_steps SET status='STEP_CLEAN_PASS' WHERE execution_id='EXEC-CONTINUITY' AND step_id='design';
 INSERT INTO public.lf_operation_execution_steps VALUES('EXEC-CONTINUITY',2,'build','STEP_CLEAN_PASS','r','{}',now());
 UPDATE public.lf_operation_execution SET status='IN_PROGRESS',completed_at=NULL WHERE execution_id='EXEC-CONTINUITY';
 f:=public.lf_execution_facts_v1('EXEC-CONTINUITY','E8');
 PERFORM pg_temp.ok(f#>'{resolved,terminal_or_blocker_claim_valid}'='null'::jsonb,'empty cursor not terminal');
 UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=clock_timestamp() WHERE execution_id='EXEC-CONTINUITY';
 INSERT INTO public.v_lf_operation_execution_judge VALUES('EXEC-CONTINUITY',3,3,0,0,'PASS');
 f:=public.lf_execution_facts_v1('EXEC-CONTINUITY','E8');
 PERFORM pg_temp.ok(f#>'{continuity_readback,terminal,canonical_terminal_readback}'='true'::jsonb
  AND f#>'{resolved,terminal_or_blocker_claim_valid}'='null'::jsonb
  AND f#>>'{continuity_readback,terminal,reason}'='TERMINAL_READBACK_PRESENT_RETURN_UNATTESTED','terminal readback not return');
 PERFORM pg_temp.ok(NOT has_function_privilege('anon','public.lf_execution_facts_v1(text,text)','EXECUTE')
 AND has_function_privilege('service_role','public.lf_execution_facts_v1(text,text)','EXECUTE'),'ACL unchanged');
END $t$;
\echo LF_HARNESS_CONTINUITY_PRODUCER_READBACK_PG17_PASS
