\if :{?sc12_probe_mode}
-- Disposable PG17 projection only: exact shared engine sources from live; no engine changes in migration.
SELECT current_database()='lf_sc09_sandbox' AND current_setting('server_version_num')::integer BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AS sc12_probe_safe \gset
\if :sc12_probe_safe
\else
 SELECT 1/0;
\endif
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;
-- These definitions are unchanged preimages. Dependencies outside the projection are not called.
SET LOCAL check_function_bodies=off;
CREATE OR REPLACE FUNCTION public.lf_canary_strategy_material_change_invalidates_qualification_v1(p_snapshot_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE s public.lf_strategy_snapshots%rowtype; qid uuid; initial_state text; qualifying_state text; qualified_state text; stale_state text; rev text; cf text; fp text; observed text; ok boolean:=false;
BEGIN
 SELECT * INTO s FROM public.lf_strategy_snapshots WHERE id=p_snapshot_id;
 IF NOT FOUND OR public.lf_lifecycle_state_is_terminal_v1('STRATEGY_LIFECYCLE',s.lifecycle_state_code) THEN RETURN jsonb_build_object('passed',false,'reason','INVALID_CANARY_FIXTURE'); END IF;
 rev:=public.lf_strategy_revision_sha256_v1(s.id); cf:=public.lf_strategy_classification_fingerprint_v1(s.id); fp:=public.lf_required_test_suite_fingerprint_v1('STRATEGY',s.snapshot_code);
 initial_state:=public.lf_lifecycle_initial_state_v1('QUALIFICATION_LIFECYCLE');
 qualifying_state:=public.lf_lifecycle_resolve_transition_v1('QUALIFICATION_LIFECYCLE',initial_state,'START_QUALIFICATION');
 qualified_state:=public.lf_lifecycle_resolve_transition_v1('QUALIFICATION_LIFECYCLE',qualifying_state,'PASS_QUALIFICATION');
 stale_state:=public.lf_lifecycle_resolve_transition_v1('QUALIFICATION_LIFECYCLE',qualified_state,'INVALIDATE_QUALIFICATION');
 BEGIN
   INSERT INTO public.lf_qualification_receipts(subject_type,subject_code,subject_ref,revision_sha256,classification_fingerprint,lifecycle_state_code,suite_set_fingerprint,created_by_execution_id)
   VALUES('STRATEGY',s.snapshot_code,format('canary://strategy/%s',s.id),rev,cf,NULL,fp,'EXEC-S30-STRATEGY-QUALIFICATION-FRAMEWORK-20260914-001') RETURNING qualification_id INTO qid;
   UPDATE public.lf_qualification_receipts SET lifecycle_state_code=qualifying_state WHERE qualification_id=qid;
   UPDATE public.lf_qualification_receipts SET lifecycle_state_code=qualified_state,qualified_at=clock_timestamp() WHERE qualification_id=qid;
   UPDATE public.lf_strategy_snapshots SET content_payload=coalesce(content_payload,'{}'::jsonb)||jsonb_build_object('__qualification_invalidation_canary',clock_timestamp()::text) WHERE id=s.id;
   SELECT lifecycle_state_code INTO observed FROM public.lf_qualification_receipts WHERE qualification_id=qid;
   IF observed=stale_state THEN ok:=true; END IF;
   RAISE EXCEPTION USING ERRCODE='P0Q12',MESSAGE='S30_CANARY_ROLLBACK';
 EXCEPTION WHEN SQLSTATE 'P0Q12' THEN NULL;
 END;
 RETURN jsonb_build_object('passed',ok,'snapshot_id',s.id,'snapshot_code',s.snapshot_code,'observed_state',observed,'expected_state',stale_state,'persistent_mutation',false);
END $function$;
CREATE OR REPLACE FUNCTION public.lf_canary_strategy_unqualified_execution_block_v1(p_snapshot_id bigint)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  SELECT public.lf_canary_strategy_owner_first_assurance_boundary_v2(p_snapshot_id);
$function$;
CREATE OR REPLACE FUNCTION public.lf_run_strategy_matrix_suite_v1(p_suite_code text, p_subject_type text, p_subject_code text, p_revision_sha256 text, p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare sr uuid; c public.lf_test_suite_cases%rowtype; ev jsonb; st text; passed int:=0; failed int:=0; blocked int:=0; reviews int:=0; total int:=0; startv timestamptz:=clock_timestamp(); suite_rev text; ov text;
begin
 if not exists(select 1 from public.lf_test_suites where suite_code=p_suite_code) then raise exception 'LF_MATRIX_SUITE_MISSING:%',p_suite_code; end if;
 suite_rev:=public.lf_test_suite_revision_sha256_v1(p_suite_code);
 insert into public.lf_test_suite_runs(suite_code,execution_id,environment,application_version,rule_set_version,executor_type,executor_name,status,started_at,manifest,metadata,created_by_execution_id)
 values(p_suite_code,p_execution_id,'SUPABASE_LIVE','S36_WP3_ASSET_LIFECYCLE_V1','S36-WP3-v1','DETERMINISTIC_DB','lf_run_strategy_matrix_suite_v1','IN_PROGRESS',startv,jsonb_build_object('subject_type',p_subject_type,'subject_code',p_subject_code,'revision_sha256',p_revision_sha256,'suite_revision_sha256',suite_rev),jsonb_build_object('subject_type',p_subject_type,'subject_code',p_subject_code,'revision_sha256',p_revision_sha256,'suite_revision_sha256',suite_rev),p_execution_id) returning suite_run_id into sr;
 for c in select * from public.lf_test_suite_cases where suite_code=p_suite_code and status='CANDIDATO' order by test_order loop
   total:=total+1;
   if c.execution_mode='INDEPENDENT_REVIEW' then st:='REVIEW_REQUIRED'; reviews:=reviews+1; ev:=jsonb_build_object('passed',false,'review_required',true,'probe_code',c.input_payload->>'probe_code');
   else ev:=public.lf_eval_strategy_matrix_probe_v1(c.input_payload,p_subject_type,p_subject_code,p_revision_sha256); ov:=nullif(ev->>'status_override',''); if ov='BLOCK' then st:='BLOCKED'; blocked:=blocked+1; elsif ov='FAIL' then st:='FAIL'; failed:=failed+1; elsif coalesce((ev->>'passed')::boolean,false) then st:='PASS'; passed:=passed+1; else st:='FAIL'; failed:=failed+1; end if; end if;
   insert into public.lf_test_runs(suite_run_id,suite_code,test_code,execution_id,operation_code,environment,application_version,rule_set_version,executor_type,executor_name,status,input_payload,expected_output,actual_output,severity,started_at,completed_at,duration_ms,evidence_payload,metadata,created_by_execution_id)
   values(sr,p_suite_code,c.test_code,p_execution_id,case when p_subject_type='OPERATION' then p_subject_code else null end,'SUPABASE_LIVE','S36_WP3_ASSET_LIFECYCLE_V1','S36-WP3-v1','DETERMINISTIC_DB','lf_run_strategy_matrix_suite_v1',st,c.input_payload,c.expected_output,ev,c.severity,clock_timestamp(),clock_timestamp(),0,ev,jsonb_build_object('subject_type',p_subject_type,'subject_code',p_subject_code,'revision_sha256',p_revision_sha256,'suite_revision_sha256',suite_rev),p_execution_id);
 end loop;
 update public.lf_test_suite_runs set status=case when failed>0 then 'FAILED' when blocked>0 then 'BLOCKED' when reviews>0 then 'REVIEW_REQUIRED' else 'PASSED' end,completed_at=clock_timestamp(),duration_ms=(extract(epoch from (clock_timestamp()-startv))*1000)::bigint,tests_total=total,tests_passed=passed,tests_failed=failed,tests_blocked=blocked,tests_review_required=reviews,updated_at=clock_timestamp(),updated_by_execution_id=p_execution_id where suite_run_id=sr;
 return jsonb_build_object('suite_run_id',sr,'suite_code',p_suite_code,'suite_revision_sha256',suite_rev,'status',case when failed>0 then 'FAILED' when blocked>0 then 'BLOCKED' when reviews>0 then 'REVIEW_REQUIRED' else 'PASSED' end,'tests_total',total,'tests_passed',passed,'tests_failed',failed,'tests_blocked',blocked,'tests_review_required',reviews);
end
$function$;
CREATE OR REPLACE FUNCTION public.lf_strategy_execution_qualification_guard_v1(p_snapshot_id bigint, p_execution_started_at timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE s public.lf_strategy_snapshots%rowtype; gate_from timestamptz; rev text;
BEGIN
 SELECT * INTO s FROM public.lf_strategy_snapshots WHERE id=p_snapshot_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'LF_STRATEGY_EXECUTION_TARGET_MISSING_ID:%',p_snapshot_id; END IF;
 gate_from:=public.lf_qualification_gate_effective_from_v1('STRATEGY');
 IF gate_from IS NOT NULL AND p_execution_started_at>=gate_from THEN
   rev:=public.lf_strategy_revision_sha256_v1(s.id);
   IF NOT public.lf_qualification_current_v1('STRATEGY',s.snapshot_code,rev) THEN
     RAISE EXCEPTION 'LF_STRATEGY_EXECUTION_QUALIFICATION_REQUIRED:%:%',s.snapshot_code,rev;
   END IF;
 END IF;
END $function$;
CREATE OR REPLACE FUNCTION public.lf_strategy_matrix_engine_sha256_v1()
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE payload text;
BEGIN
 SELECT string_agg(pg_get_functiondef(p.oid),E'\n---ENGINE---\n' ORDER BY p.proname,p.oid::regprocedure::text) INTO payload
 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
 WHERE n.nspname='public' AND p.oid::regprocedure::text IN (
  'lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)',
  'lf_run_strategy_matrix_suite_v1(text,text,text,text,text)',
  'lf_canary_strategy_unqualified_execution_block_v1(bigint)',
  'lf_canary_strategy_material_change_invalidates_qualification_v1(bigint)',
  'lf_strategy_execution_qualification_guard_v1(bigint,timestamp with time zone)'
 );
 RETURN encode(extensions.digest(convert_to(coalesce(payload,''),'UTF8'),'sha256'),'hex');
END $function$;
SET LOCAL check_function_bodies=on;
DO $$BEGIN IF public.lf_strategy_matrix_engine_sha256_v1() IS DISTINCT FROM '5a045e29bff512bfdda9836aa11837da7f80ea018ce6829fe6d9356d13afe116' THEN RAISE EXCEPTION 'SC12_ENGINE_PREIMAGE_DRIFT %',public.lf_strategy_matrix_engine_sha256_v1(); END IF; END$$;
CREATE TEMP TABLE sc12_engine_before AS SELECT public.lf_strategy_matrix_engine_sha256_v1() AS engine_sha;
\i :guard_path
UPDATE public.lf_operation_contracts SET contract_sha='4969d85792ac42fab66672d7b99c8de809297408' WHERE operation_code='CREACION_SKILL_LF' AND contract_code='CONTRATO_SKILL_LF';
DO $qualification_cases$ DECLARE c record; n int:=0; BEGIN
 FOR c IN SELECT * FROM public.lf_test_suite_cases WHERE suite_code='TS-SKILL-OP-CREATE-V1' AND test_code LIKE 'A%' ORDER BY test_order LOOP
  IF public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION','CREACION_SKILL_LF','93232df5fe0cbfd410d5e8eb40bc6df4ce9eb27385c920d8e26981596c80626a')->>'passed' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'SC12_PREIMAGE_CASE_FAILED %',c.test_code; END IF;
  IF public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION','CREACION_SKILL_LF','894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93')->>'passed' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'SC12_UNEXPECTED_NEW_REVISION_ACCEPTED %',c.test_code; END IF;
  n:=n+1; RAISE NOTICE 'PASS SC12_CANONICAL_NEW_REVISION_BLOCKED %',c.test_code;
 END LOOP;
 IF n<>7 THEN RAISE EXCEPTION 'SC12_CASE_COUNT'; END IF;
 IF (SELECT engine_sha FROM sc12_engine_before) IS DISTINCT FROM public.lf_strategy_matrix_engine_sha256_v1() THEN RAISE EXCEPTION 'SC12_SHARED_ENGINE_DRIFT'; END IF;
 RAISE NOTICE 'PASS SC12_SHARED_ENGINE_UNCHANGED';
END $qualification_cases$;
\else
\set ON_ERROR_STOP on
SELECT current_database()='lf_sc12_sandbox' AND current_setting('server_version_num')::integer BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AND to_regclass('public.lf_operation_execution') IS NULL AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
BEGIN;
CREATE TABLE public.lf_operation_execution(execution_id text PRIMARY KEY,operation_code text,target_type text,target_code text);
CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text,step_id text,step_order int,status text,clean_result_value text);
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text,step_order int,status text,evidence_payload jsonb,PRIMARY KEY(execution_id,step_id));
INSERT INTO public.lf_operation_step_judge_bindings VALUES ('CREACION_SKILL_LF','classification',10,'ACTIVE_ENFORCEMENT','STEP_CLEAN_PASS'),('CREACION_SKILL_LF','generic_vs_specific',11,'ACTIVE_ENFORCEMENT','STEP_CLEAN_PASS');
-- Exact previous function and unchanged trigger; fixture ledger only, not production executions.
CREATE OR REPLACE FUNCTION public.lf_skill_creation_integral_close_step_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v jsonb;
BEGIN
 IF NEW.step_id='close' AND EXISTS(SELECT 1 FROM public.lf_operation_execution e JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=e.operation_code AND b.step_id=NEW.step_id AND b.step_order=NEW.step_order AND b.status='ACTIVE_ENFORCEMENT' WHERE e.execution_id=NEW.execution_id AND e.operation_code='CREACION_SKILL_LF' AND NEW.status=b.clean_result_value) THEN
  v:=public.lf_skill_creation_integral_acceptance_v1(NEW.execution_id);
  IF v->>'valid' IS DISTINCT FROM 'true' OR NEW.evidence_payload->>'integral_delivery_status' IS DISTINCT FROM 'INTEGRAL_DELIVERY_VERIFIED' OR NEW.evidence_payload->'pending_receipts' IS DISTINCT FROM '[]'::jsonb THEN RAISE EXCEPTION 'SKILL_INTEGRAL_CLOSE_BLOCKED:%',coalesce(v->>'code','PENDING_RECEIPTS_OR_STATUS'); END IF;
  NEW.evidence_payload:=NEW.evidence_payload||jsonb_build_object('server_positive_acceptance',v);
 END IF;
 RETURN NEW;
END $function$;
CREATE TRIGGER trg_lf_skill_creation_integral_close_step_v1 BEFORE INSERT OR UPDATE ON public.lf_operation_execution_steps FOR EACH ROW EXECUTE FUNCTION public.lf_skill_creation_integral_close_step_guard_v1();
DO $$BEGIN IF md5(pg_get_functiondef('public.lf_skill_creation_integral_close_step_guard_v1()'::regprocedure)) IS DISTINCT FROM 'c7b618404a5c67424db3e3bc2bc8fd5f' THEN RAISE EXCEPTION 'SC12_GUARD_PREIMAGE_DRIFT'; END IF; END$$;
\i :guard_path
CREATE TEMP TABLE cases(code text,scope text,expected boolean);
\copy cases FROM '.lf_ci/skill_creator_sc12_pg17/cases.csv' CSV
DO $$DECLARE c record; id text; ok boolean; businesses jsonb; i int:=0; BEGIN
 IF (SELECT count(*) FROM cases)<>6 THEN RAISE EXCEPTION 'SC12_CASE_COUNT'; END IF;
 FOR c IN SELECT * FROM cases LOOP
  i:=i+1; id:='FIXTURE-SC12-'||i;
  businesses:=CASE c.scope WHEN 'TRANSVERSAL' THEN '["LF","SALY"]'::jsonb WHEN 'LF' THEN '["LF"]'::jsonb WHEN 'SALY' THEN '["SALY"]'::jsonb END;
  INSERT INTO public.lf_operation_execution VALUES(id,'CREACION_SKILL_LF','SKILL',c.code);
  INSERT INTO public.lf_operation_execution_steps VALUES(id,'classification',10,'STEP_CLEAN_PASS',jsonb_build_object('business_scope',c.scope,'authorized_businesses',businesses));
  ok:=true;
  BEGIN
   INSERT INTO public.lf_operation_execution_steps VALUES(id,'generic_vs_specific',11,'STEP_CLEAN_PASS',jsonb_build_object('naming_validated',jsonb_build_object('skill_code',c.code,'business_scope',c.scope,'result','PASS')));
  EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'SKILL_CREATION_NAMING_SCOPE_BLOCKED' THEN RAISE; END IF; ok:=false;
  END;
  IF ok IS DISTINCT FROM c.expected OR (ok AND NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=id AND step_id='generic_vs_specific' AND evidence_payload#>>'{server_naming_validation,result}'='PASS')) OR (NOT ok AND EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=id AND step_id='generic_vs_specific')) THEN RAISE EXCEPTION 'SC12_CASE_FAILED % % %',c.code,c.scope,ok; END IF;
  RAISE NOTICE 'PASS SC12_NAMING_CASE % % %',c.code,c.scope,ok;
 END LOOP;
END$$;
-- Reject a false worker assertion even with an otherwise valid transversal code.
DO $$BEGIN
 INSERT INTO public.lf_operation_execution VALUES('FIXTURE-SC12-SPOOF','CREACION_SKILL_LF','SKILL','SC12_FIXTURE');
 INSERT INTO public.lf_operation_execution_steps VALUES('FIXTURE-SC12-SPOOF','classification',10,'STEP_CLEAN_PASS','{"business_scope":"TRANSVERSAL","authorized_businesses":["LF"]}');
 BEGIN INSERT INTO public.lf_operation_execution_steps VALUES('FIXTURE-SC12-SPOOF','generic_vs_specific',11,'STEP_CLEAN_PASS','{"naming_validated":{"skill_code":"SC12_FIXTURE","business_scope":"TRANSVERSAL","result":"PASS"}}'); RAISE EXCEPTION 'UNEXPECTED_PASS'; EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'SKILL_CREATION_NAMING_SCOPE_BLOCKED' THEN RAISE; END IF; END;
 RAISE NOTICE 'PASS SC12_SCOPE_SPOOF_BLOCKED';
END$$;
ROLLBACK;
SELECT to_regclass('public.lf_operation_execution') IS NULL AND to_regprocedure('public.lf_skill_creation_integral_close_step_guard_v1()') IS NULL AS rollback_verified \gset
\if :rollback_verified
 \echo 'SC12_PG17_ROLLBACK_PASS'
\else
 SELECT 1/0;
\endif
\endif
