-- Isolated PG17. Compile the candidate functions with the same names and signatures.
BEGIN;
CREATE SCHEMA private;
CREATE TABLE public.lf_operation_execution(execution_id text,operation_code text,status text,manifest jsonb);
CREATE TABLE public.lf_operation_contracts(operation_code text,allowed jsonb);
CREATE TABLE public.lf_operation_registry(dummy text);
CREATE TABLE public.lf_operation_steps(dummy text);
CREATE TABLE public.lf_operation_step_contracts(dummy text);
CREATE TABLE public.lf_operation_step_judge_bindings(dummy text);
CREATE TABLE public.lf_operation_judges(dummy text);
CREATE TABLE public.lf_operation_execution_steps(dummy text);
CREATE TABLE private.lf_execution_pins_v1(execution_id text,pin_kind text,pin_key text,pin_sha256 text,pinned_at timestamptz);
CREATE TABLE public.lf_qualification_receipts(subject_code text,revision_sha256 text,invalidated_at timestamptz,qualified_at timestamptz);
CREATE FUNCTION private.lf_execution_pin_current_v1(text,text) RETURNS private.lf_execution_pins_v1 LANGUAGE sql AS
 $$ SELECT * FROM private.lf_execution_pins_v1 WHERE execution_id=$1 AND pin_kind=$2 $$;
CREATE FUNCTION private.lf_d07_recorded_step_scope_v1(text) RETURNS jsonb LANGUAGE sql AS
 $$ SELECT '{}'::jsonb WHERE $1<>'ownerless' $$;
CREATE FUNCTION public.lf_qualification_current_v1(text,text,text) RETURNS boolean LANGUAGE sql AS
 $$ SELECT EXISTS (SELECT FROM public.lf_qualification_receipts WHERE subject_code=$2 AND revision_sha256=$3 AND invalidated_at IS NULL) $$;
-- MATCHER
-- DEFINITIONS
DO $test$
DECLARE
 c public.lf_operation_contracts%ROWTYPE;
 core constant text:='public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)';
 old_sha constant text:='8084e3c0d55dbca6be70e9c84d854a6b19a2efee7f259761739d95bbbd2522a9';
 core_sha text:=encode(sha256(convert_to(pg_get_functiondef(core::regprocedure),'UTF8')),'hex');
 prior constant text:='2b58f7941f55c00f5add27c8414b700e593c0d616426632abd133fb231407dd6';
 successor constant text:='7d136e993cb6d74f0cb55cc42b8479bc964a2cd993dbda91471c37eea1fc4d69';
 op constant text:='EJECUCION_PERFIL_LF';
 digest text; events jsonb; failures text[]:='{}'; t record;
BEGIN
 IF core_sha IS DISTINCT FROM '50d04165004ff1fb4c8301a8f59822ad64967f211dd4eb90dcf86b49af5dd656' THEN failures:=array_append(failures,'definition'); END IF;
 SELECT jsonb_build_object('lifecycle',jsonb_build_object('events',jsonb_agg(
  CASE WHEN i=0 THEN '{"harness_action":"ADMIT"}'::jsonb ELSE jsonb_build_object(
  'i',i,'recorder_core_ref',core,'recorder_core_definition_sha256',old_sha) END ORDER BY i))) INTO c.allowed
 FROM generate_series(0,40) i;
 -- REBIND
 IF events->0 IS DISTINCT FROM '{"harness_action":"ADMIT"}'::jsonb OR events#>>'{40,i}'<>'40'
 THEN failures:=array_append(failures,'ADMIT/order'); END IF;
 INSERT INTO public.lf_operation_execution
 SELECT id,op,'IN_PROGRESS','{"gate2_auto_materialized":true,"governed_caller_method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1"}'
 FROM unnest(ARRAY['open','ownerless','drift','late','closed','foreign']) id;
 INSERT INTO private.lf_execution_pins_v1
 SELECT execution_id,'OPERATION_REVISION',op,prior,now()-interval '1 hour' FROM public.lf_operation_execution;
 INSERT INTO private.lf_execution_pins_v1
 SELECT execution_id,'STEP_CONTRACT_SET',op,CASE WHEN execution_id='drift' THEN repeat('a',64)
 ELSE '61db2e0319feb9297d07db3f428f90b696e346a3a4f718662e19c2877d8fcce1' END,now() FROM public.lf_operation_execution;
 UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id='closed';
 UPDATE public.lf_operation_execution SET operation_code='OTHER' WHERE execution_id='foreign';
 UPDATE private.lf_execution_pins_v1 SET pinned_at=now()+interval '1 hour' WHERE execution_id='late';
 INSERT INTO public.lf_qualification_receipts VALUES(op,successor,NULL,now());
 FOR t IN SELECT * FROM (VALUES
 ('open',prior,successor,true),('open',successor,successor,true),('open',successor,prior,false),
 ('open',prior,repeat('a',64),false),('open',NULL,successor,false),('missing',prior,successor,false),
 ('drift',prior,successor,false),('late',prior,successor,false),('closed',prior,successor,false),
 ('ownerless',prior,successor,false),('foreign',prior,successor,false)) x(id,pin,rev,expected)
 LOOP
  IF private.lf_recorder_revision_matches_v1(t.id,t.pin,t.rev) IS DISTINCT FROM t.expected THEN
    failures:=array_append(failures,t.id||'/'||coalesce(t.pin,'missing')); END IF;
 END LOOP;
 UPDATE public.lf_qualification_receipts SET invalidated_at=now();
 IF private.lf_recorder_revision_matches_v1('open',prior,successor) THEN failures:=array_append(failures,'revoked'); END IF;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION 'Recheck narrow revision succession %',failures; END IF;
END $test$;
ROLLBACK;
