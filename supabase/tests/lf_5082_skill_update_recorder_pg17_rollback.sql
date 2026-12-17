\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_setting('server_version_num')::integer / 10000 <> 17 OR current_database() <> 'lf_5082_recorder_sandbox' THEN
  RAISE EXCEPTION 'LF5082_NOT_PG17_SANDBOX';
 END IF;
END $$;
\i sandbox/lf_contract_gate_test/profile_execution_runtime/fixtures/skill_update_continuation_pg17_fixture.sql
\i supabase/migrations/20261109211053_lf_skill_update_child_step_existing_core_v1.sql
\i .lf_ci/lf_5082_recorder/provenance.sql
DO $$ BEGIN
 IF md5(pg_get_functiondef('public.lf_skill_update_child_step_v1(text,text,text,text,jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM 'ab057bce20b02dbe3b0c5872c7095b27'
 OR md5(pg_get_functiondef('public.fn_lf_operation_provenance_guard_v1()'::regprocedure)) IS DISTINCT FROM '1837873ff152a31db399327dec0f6c11'
 THEN RAISE EXCEPTION 'LF5082_PREIMAGE_DRIFT'; END IF;
END $$;
SAVEPOINT legacy_before;
\i sandbox/lf_contract_gate_test/profile_execution_runtime/fixtures/skill_update_continuation_pg17_assert.sql
ROLLBACK TO SAVEPOINT legacy_before;
UPDATE public.lf_operation_execution SET manifest=manifest||'{"promotion_allowed":false,"no_promotion":false}'::jsonb WHERE execution_id='EXEC-PROFILE-GATE2-8DC96C01CF8C81DEEAB067DA';
DO $$ DECLARE v jsonb; BEGIN
 v:=public.lf_skill_update_child_step_v1('EXEC-PROFILE-GATE2-8DC96C01CF8C81DEEAB067DA','EXEC-SKILL-49797550002EE84C','router','fixture:baseline','{}','{}');
 IF v->>'code' IS DISTINCT FROM 'SKILL_UPDATE_STEP_PARENT_CHILD_BINDING_INVALID' THEN RAISE EXCEPTION 'LF5082_BASELINE_NOT_REPRODUCED %',v;END IF;
 RAISE NOTICE 'PASS LF5082_OLD_GUARD_REPRODUCED';
END $$;
SAVEPOINT no_receipt;
\set ON_ERROR_STOP off
\i supabase/migrations/20261206212000_lf_skill_update_recorder_promotion_guard_v1.sql
\set failure_state :SQLSTATE
ROLLBACK TO SAVEPOINT no_receipt;
\set ON_ERROR_STOP on
SELECT :'failure_state' = 'P0001' AND md5(pg_get_functiondef('public.lf_skill_update_child_step_v1(text,text,text,text,jsonb,jsonb)'::regprocedure))='ab057bce20b02dbe3b0c5872c7095b27' AS no_receipt_blocked \gset
\if :no_receipt_blocked
\else
 SELECT 1/0;
\endif
INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_type,target_code,target_repo,target_path,manifest)
SELECT e,'ACTUALIZACION_DB_LF','IN_PROGRESS','MIGRATION',c,'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||c||'.sql',
jsonb_build_object('producer','lf-migration-merge-train','pr',0,'train_run_id','1','router_authority_receipt',jsonb_build_object('schema_version','LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1','producer_ref','public.lf_router_operation_catalog_match_v1','router','ACT-0001','operation_code','ACTUALIZACION_DB_LF','action_code','UPDATE','execution_id',e,'target_repo','cristhianlujan/claude-persona-lf-patch','target_code',c,'target_type','MIGRATION','target_path','supabase/migrations/'||c||'.sql','route_eligibility_only',true,'fingerprint_sha256',repeat('a',64)))
FROM (SELECT '20261206212000_lf_skill_update_recorder_promotion_guard_v1' c,'EXEC-DB-TRAIN-PR0-20261206212000-R1' e) f;
\i supabase/migrations/20261206212000_lf_skill_update_recorder_promotion_guard_v1.sql
SAVEPOINT canonical;
\i sandbox/lf_contract_gate_test/profile_execution_runtime/fixtures/skill_update_continuation_pg17_assert.sql
DO $$ BEGIN
 IF (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-SKILL-49797550002EE84C' AND status='STEP_PASS_WITH_EVIDENCE')<>7 THEN RAISE EXCEPTION 'LF5082_CANONICAL_COUNT'; END IF;
 RAISE NOTICE 'PASS LF5082_CANONICAL_SIX_STEPS';
END $$;
ROLLBACK TO SAVEPOINT canonical;
DO $negative$ DECLARE r record; v jsonb; p constant text:='EXEC-PROFILE-GATE2-8DC96C01CF8C81DEEAB067DA'; BEGIN
 FOR r IN SELECT * FROM (VALUES
 ('true_conflict','{"promotion_allowed":true,"no_promotion":true}'::jsonb),
 ('missing','{}'::jsonb),('legacy_false','{"no_promotion":false}'::jsonb),
 ('null','{"promotion_allowed":null,"no_promotion":true}'::jsonb),
 ('string','{"promotion_allowed":"false","no_promotion":true}'::jsonb),
 ('object','{"promotion_allowed":{},"no_promotion":true}'::jsonb),
 ('write_allowed','{"promotion_allowed":false,"no_write":false}'::jsonb),
 ('not_readonly','{"promotion_allowed":false,"read_only":false}'::jsonb)
 ) x(label,patch)
 LOOP
 UPDATE public.lf_operation_execution SET manifest=(manifest-'promotion_allowed'-'no_promotion')||'{"read_only":true,"no_write":true}'::jsonb||r.patch WHERE execution_id=p;
 v:=public.lf_skill_update_child_step_v1(p,'EXEC-SKILL-49797550002EE84C','router','fixture:negative','{}','{}');
 IF v->>'code' IS DISTINCT FROM 'SKILL_UPDATE_STEP_PARENT_CHILD_BINDING_INVALID' OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-SKILL-49797550002EE84C')<>1 THEN RAISE EXCEPTION 'LF5082_NEGATIVE_FAILED % %',r.label,v; END IF;
 RAISE NOTICE 'PASS LF5082_RECORDER_NEGATIVE %',r.label;
 END LOOP;
END $negative$;
UPDATE public.lf_operation_execution SET manifest=(manifest-'promotion_allowed')||'{"no_promotion":true,"read_only":true,"no_write":true}'::jsonb WHERE execution_id='EXEC-PROFILE-GATE2-8DC96C01CF8C81DEEAB067DA';
\i sandbox/lf_contract_gate_test/profile_execution_runtime/fixtures/skill_update_continuation_pg17_assert.sql
ROLLBACK;
SELECT to_regclass('public.lf_operation_execution') IS NULL AND to_regprocedure('public.lf_skill_update_child_step_v1(text,text,text,text,jsonb,jsonb)') IS NULL AS rollback_ok \gset
\if :rollback_ok
 \echo 'LF5082_RECORDER_PG17_ROLLBACK_PASS'
\else
 SELECT 1/0;
\endif
