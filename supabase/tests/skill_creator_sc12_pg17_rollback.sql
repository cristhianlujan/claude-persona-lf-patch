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
