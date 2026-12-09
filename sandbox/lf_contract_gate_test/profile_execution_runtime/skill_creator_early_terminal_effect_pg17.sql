\set ON_ERROR_STOP on
-- Disposable PG17 only. Synthetic Router receipts, real existing trigger and migration.
SELECT current_database()='lf_skill_early_effect_sandbox' AND current_setting('server_version_num')::int BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AND to_regclass('public.lf_operation_execution') IS NULL AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE TABLE public.lf_operation_execution(execution_id text PRIMARY KEY,operation_code text,target_type text,target_code text,target_repo text,target_path text,status text,manifest jsonb,created_at timestamptz DEFAULT clock_timestamp(),created_by_execution_id text,request_sha256 text);
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_order int,step_id text,status text,evidence_payload jsonb,PRIMARY KEY(execution_id,step_id));
CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text,step_id text,step_order int,status text,clean_result_value text);
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(p text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT jsonb_build_object('valid',p LIKE 'EXEC-DB-TRAIN-PR0-%-R1') $stub$;
CREATE FUNCTION public.lf_router_profile_execution_handoff_validate_v1(h jsonb,l text,p text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT jsonb_build_object('valid',coalesce(h->>'fixture_receipt'='VALID',false)) $stub$;
CREATE FUNCTION public.lf_skill_creation_integral_acceptance_v1(p text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT '{"valid":false,"code":"ISOLATED_FIXTURE_NOT_CLOSE_TEST"}'::jsonb $stub$;
CREATE OR REPLACE FUNCTION public.lf_skill_creation_integral_close_step_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v jsonb; sc text; code text; bs jsonb; proof jsonb;
BEGIN
 IF NEW.step_id='generic_vs_specific' AND EXISTS(SELECT 1 FROM public.lf_operation_execution e JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=e.operation_code AND b.step_id=NEW.step_id AND b.step_order=NEW.step_order AND b.status='ACTIVE_ENFORCEMENT' WHERE e.execution_id=NEW.execution_id AND e.operation_code='CREACION_SKILL_LF' AND e.target_type='SKILL' AND NEW.status=b.clean_result_value) THEN
  SELECT e.target_code, s.evidence_payload->>'business_scope', s.evidence_payload->'authorized_businesses' INTO code,sc,bs
  FROM public.lf_operation_execution e
  JOIN public.lf_operation_execution_steps s ON s.execution_id=e.execution_id AND s.step_id='classification'
  JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=e.operation_code AND b.step_id=s.step_id AND b.step_order=s.step_order AND b.status='ACTIVE_ENFORCEMENT' AND s.status=b.clean_result_value
  WHERE e.execution_id=NEW.execution_id;
  proof:=NEW.evidence_payload->'naming_validated';
  IF code IS NULL OR btrim(code)='' OR jsonb_typeof(proof) IS DISTINCT FROM 'object' OR proof->>'skill_code' IS DISTINCT FROM code OR proof->>'business_scope' IS DISTINCT FROM sc OR proof->>'result' IS DISTINCT FROM 'PASS' OR
     NOT coalesce(CASE sc
       WHEN 'TRANSVERSAL' THEN bs IN ('["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb) AND left(upper(code),3)<>'LF_' AND left(upper(code),5)<>'SALY_'
       WHEN 'LF' THEN bs='["LF"]'::jsonb AND left(code,3)='LF_' AND length(code)>3
       WHEN 'SALY' THEN bs='["SALY"]'::jsonb AND left(code,5)='SALY_' AND length(code)>5
       ELSE false END,false) THEN
    RAISE EXCEPTION 'SKILL_CREATION_NAMING_SCOPE_BLOCKED';
  END IF;
  NEW.evidence_payload:=NEW.evidence_payload||jsonb_build_object('server_naming_validation',jsonb_build_object('skill_code',code,'business_scope',sc,'result','PASS'));
 END IF;
 IF NEW.step_id='close' AND EXISTS(SELECT 1 FROM public.lf_operation_execution e JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=e.operation_code AND b.step_id=NEW.step_id AND b.step_order=NEW.step_order AND b.status='ACTIVE_ENFORCEMENT' WHERE e.execution_id=NEW.execution_id AND e.operation_code='CREACION_SKILL_LF' AND NEW.status=b.clean_result_value) THEN
  v:=public.lf_skill_creation_integral_acceptance_v1(NEW.execution_id);
  IF v->>'valid' IS DISTINCT FROM 'true' OR NEW.evidence_payload->>'integral_delivery_status' IS DISTINCT FROM 'INTEGRAL_DELIVERY_VERIFIED' OR NEW.evidence_payload->'pending_receipts' IS DISTINCT FROM '[]'::jsonb THEN RAISE EXCEPTION 'SKILL_INTEGRAL_CLOSE_BLOCKED:%',coalesce(v->>'code','PENDING_RECEIPTS_OR_STATUS'); END IF;
  NEW.evidence_payload:=NEW.evidence_payload||jsonb_build_object('server_positive_acceptance',v);
 END IF;
 RETURN NEW;
END $function$
;
CREATE TRIGGER trg_lf_skill_creation_integral_close_step_v1 BEFORE INSERT OR UPDATE ON public.lf_operation_execution_steps FOR EACH ROW EXECUTE FUNCTION public.lf_skill_creation_integral_close_step_guard_v1();
INSERT INTO public.lf_operation_step_judge_bindings VALUES ('CREACION_SKILL_LF','intake',80,'ACTIVE_ENFORCEMENT','STEP_CLEAN_PASS'),('CREACION_SKILL_LF','classification',100,'ACTIVE_ENFORCEMENT','STEP_CLEAN_PASS');
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest,request_sha256)
SELECT 'PARENT','EJECUCION_PERFIL_LF','PERFIL','REPAIR','IN_PROGRESS',jsonb_build_object('executor_mode','GPT_NATIVE','router_profile_handoff',jsonb_build_object('fixture_receipt','VALID','literal_request','fixture original request','request_sha256',sha,'scope',jsonb_build_object('target_type','SKILL','target_hint','FIXTURE_SKILL'))),sha FROM (SELECT encode(extensions.digest(convert_to('fixture original request','UTF8'),'sha256'),'hex') sha) x;
CREATE FUNCTION public.fixture_new(p_id text,p_time timestamptz) RETURNS void LANGUAGE sql AS $fixture$
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_path,status,manifest,created_by_execution_id,request_sha256,created_at)
 SELECT p_id,'CREACION_SKILL_LF','SKILL','FIXTURE_SKILL','skills/fixture_skill','IN_PROGRESS','{"profile_handoff":{"source_execution_id":"PARENT"}}','PARENT',request_sha256,p_time FROM public.lf_operation_execution WHERE execution_id='PARENT'
$fixture$;
SELECT public.fixture_new('OLD',clock_timestamp()-interval '1 day');
INSERT INTO public.lf_operation_execution_steps VALUES ('OLD',80,'intake','STEP_CLEAN_PASS','{}');
CREATE TABLE public.fixture_old AS SELECT * FROM public.lf_operation_execution_steps WHERE execution_id='OLD';
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
SELECT 'EXEC-DB-TRAIN-PR0-'||left(:'migration_code',14)||'-R1','ACTUALIZACION_DB_LF','MIGRATION',:'migration_code','cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'migration_code'||'.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":0,"train_run_id":"1"}';
\i :migration_path
DO $check$ BEGIN IF EXISTS(SELECT * FROM public.fixture_old EXCEPT SELECT * FROM public.lf_operation_execution_steps WHERE execution_id='OLD') THEN RAISE EXCEPTION 'HISTORICAL_RECEIPT_CHANGED'; END IF; END $check$;
CREATE FUNCTION public.fixture_contract(p_outcome text) RETURNS jsonb LANGUAGE sql AS $fixture$
 SELECT jsonb_build_object('schema_version','LF_SKILL_TERMINAL_EFFECT_CONTRACT_V1','request_sha256',request_sha256,'target_code','FIXTURE_SKILL','target_path','skills/fixture_skill','authorized_scope',manifest#>'{router_profile_handoff,scope}','intended_outcome',p_outcome,'rationale','Synthetic fixture with explicit terminal outcome.','expected_effect',CASE WHEN p_outcome='GOVERNED_EFFECT_REQUIRED' THEN '{"operation_code":"CREACION_PERFIL_LF","target_type":"PERFIL","target_code":"FIXTURE_PROFILE","target_path":"profiles/fixture_profile"}'::jsonb ELSE 'null'::jsonb END)
 FROM public.lf_operation_execution WHERE execution_id='PARENT'
$fixture$;
CREATE FUNCTION public.fixture_try(p_id text,p_step text,p_payload jsonb,p_expected text,p_status text DEFAULT 'STEP_CLEAN_PASS') RETURNS void LANGUAGE plpgsql AS $fixture$
DECLARE actual text;
BEGIN
 BEGIN
  INSERT INTO public.lf_operation_execution_steps VALUES(p_id,CASE p_step WHEN 'intake' THEN 80 ELSE 100 END,p_step,p_status,p_payload);
 EXCEPTION WHEN OTHERS THEN actual:=SQLERRM;
 END;
 IF actual IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'EARLY_EFFECT_EXPECTED % GOT %',p_expected,actual; END IF;
 RAISE NOTICE 'PASS EARLY_EFFECT_CASE % % %',p_id,p_step,coalesce(p_expected,'VALID');
END $fixture$;
SELECT public.fixture_try('OLD','classification','{}',NULL);
SELECT public.fixture_new('NEW',clock_timestamp()+interval '1 second');
SELECT public.fixture_try('NEW','classification','{}','SKILL_CREATION_CLASSIFICATION_CLEAN_INTAKE_REQUIRED');
SELECT public.fixture_try('NEW','intake','{}','SKILL_CREATION_INTAKE_TERMINAL_EFFECT_CONTRACT_INVALID');
SELECT public.fixture_try('NEW','intake',jsonb_build_object('terminal_effect_contract',jsonb_set(public.fixture_contract('GOVERNED_EFFECT_REQUIRED'),'{request_sha256}',to_jsonb(repeat('b',64)))),'SKILL_CREATION_INTAKE_TERMINAL_EFFECT_CONTRACT_INVALID');
SELECT public.fixture_try('NEW','intake',jsonb_build_object('terminal_effect_contract',jsonb_set(public.fixture_contract('GOVERNED_EFFECT_REQUIRED'),'{target_code}','"WRONG"')),'SKILL_CREATION_INTAKE_TERMINAL_EFFECT_CONTRACT_INVALID');
SELECT public.fixture_try('NEW','intake',jsonb_build_object('terminal_effect_contract',jsonb_set(public.fixture_contract('GOVERNED_EFFECT_REQUIRED'),'{authorized_scope}','{}')),'SKILL_CREATION_INTAKE_TERMINAL_EFFECT_CONTRACT_INVALID');
SELECT public.fixture_try('NEW','intake',jsonb_build_object('terminal_effect_contract',jsonb_set(public.fixture_contract('GOVERNED_EFFECT_REQUIRED'),'{expected_effect}','null')),'SKILL_CREATION_INTAKE_EXACT_EFFECT_TARGET_REQUIRED');
SELECT public.fixture_try('NEW','intake',jsonb_build_object('terminal_effect_contract',public.fixture_contract('GOVERNED_EFFECT_REQUIRED')),NULL);
SELECT public.fixture_try('NEW','classification','{}','SKILL_CREATION_CLASSIFICATION_EFFECT_DIGEST_MISMATCH');
SELECT public.fixture_try('NEW','classification',jsonb_build_object('terminal_effect_contract_sha256',repeat('b',64)),'SKILL_CREATION_CLASSIFICATION_EFFECT_DIGEST_MISMATCH');
SELECT public.fixture_try('NEW','classification',jsonb_build_object('terminal_effect_contract_sha256',encode(extensions.digest(convert_to(public.fixture_contract('GOVERNED_EFFECT_REQUIRED')::text,'UTF8'),'sha256'),'hex')),NULL);
DO $check$ DECLARE actual text; BEGIN
 BEGIN UPDATE public.lf_operation_execution_steps SET evidence_payload='{}' WHERE execution_id='NEW' AND step_id='classification'; EXCEPTION WHEN OTHERS THEN actual:=SQLERRM; END;
 IF actual IS DISTINCT FROM 'SKILL_CREATION_CLASSIFICATION_EFFECT_DIGEST_MISMATCH' THEN RAISE EXCEPTION 'CLASSIFICATION_UPDATE_BYPASS %',actual;END IF;
 RAISE NOTICE 'PASS EARLY_EFFECT_UPDATE_REJECTED';
END $check$;
SELECT public.fixture_new('READONLY',clock_timestamp()+interval '1 second');
SELECT public.fixture_try('READONLY','intake',jsonb_build_object('terminal_effect_contract',public.fixture_contract('INFORMATION_ONLY')-'expected_effect'),'SKILL_CREATION_INTAKE_EFFECT_MODE_MISMATCH');
SELECT public.fixture_try('READONLY','intake',jsonb_build_object('terminal_effect_contract',public.fixture_contract('INFORMATION_ONLY')),NULL);
SELECT public.fixture_try('READONLY','classification',jsonb_build_object('terminal_effect_contract_sha256',encode(extensions.digest(convert_to(public.fixture_contract('INFORMATION_ONLY')::text,'UTF8'),'sha256'),'hex')),NULL);
SELECT public.fixture_new('CANDIDATE',clock_timestamp()+interval '1 second');
SELECT public.fixture_try('CANDIDATE','intake',jsonb_build_object('terminal_effect_contract',public.fixture_contract('CANDIDATE_DELIVERY')),NULL);
SELECT public.fixture_try('CANDIDATE','classification',jsonb_build_object('terminal_effect_contract_sha256',encode(extensions.digest(convert_to(public.fixture_contract('CANDIDATE_DELIVERY')::text,'UTF8'),'sha256'),'hex')),NULL);
SELECT public.fixture_new('RETURN',clock_timestamp()+interval '1 second');
SELECT public.fixture_try('RETURN','intake','{}',NULL,'RETURN_TO_WORKER_FOR_SELF_REPAIR');
\echo SKILL_CREATOR_EARLY_TERMINAL_EFFECT_PG17_PASS
