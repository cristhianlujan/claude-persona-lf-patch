\set ON_ERROR_STOP on
SELECT current_database()='lf_harness_lifecycle_sandbox' AND current_setting('server_version_num')::integer BETWEEN 170000 AND 179999 AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
BEGIN;
CREATE TABLE IF NOT EXISTS public.lf_operation_contracts(operation_code text,contract_code text,contract_sha text,status text,allowed jsonb);
\i :candidate_config
\i :candidate_admission
CREATE FUNCTION public.lf_record_fixture_admission_step_v1(text,text,text,jsonb,text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"fixture_only":true}'::jsonb$$;
DO $t$
DECLARE op text:='OP_DURABLE_ADMISSION_FIXTURE'; id text; r jsonb; cfg jsonb; n int:=0; p private.lf_execution_pins_v1;
BEGIN
 INSERT INTO public.rev VALUES(op,repeat('4',64));
 INSERT INTO public.lf_operation_steps VALUES(op,0,'init_execution',true,true,0),(op,1,'compose',true,true,1);
 INSERT INTO public.lf_operation_step_contracts VALUES(op,'init_execution',0,'ACTIVE','{}'),(op,'compose',1,'ACTIVE','{}');
 INSERT INTO public.lf_operation_step_judge_bindings VALUES(op,'compose','J','STEP_CLEAN_PASS','ACTIVE_ENFORCEMENT');
 cfg:=jsonb_build_object('schema_version','LF_HARNESS_DURABLE_RECORDER_BINDING_V1','recorder','lf_record_fixture_admission_step_v1',
  'definition_sha256',encode(sha256(convert_to(pg_get_functiondef('public.lf_record_fixture_admission_step_v1(text,text,text,jsonb,text)'::regprocedure),'UTF8')),'hex'));
 FOR id IN SELECT unnest(ARRAY['EXEC-DURABLE-NEW','EXEC-DURABLE-LEGACY','EXEC-DURABLE-BAD','EXEC-DURABLE-AMBIGUOUS']) LOOP
  INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
  VALUES(id,op,'OTHER',id,'r','fixture','IN_PROGRESS','{}');
  INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
  VALUES(id,0,'init_execution','STEP_CLEAN_PASS','fixture://init','{}');
 END LOOP;
 r:=public.lf_execution_admit_v1('EXEC-DURABLE-LEGACY','{"costo_cero_acreditado":true,"later_fact":true}');
 IF r->>'outcome'<>'ADMITTED' OR (private.lf_execution_pin_current_v1('EXEC-DURABLE-LEGACY','OPERATION_REVISION')).pin_payload ? 'harness_durable_recorder' THEN
  RAISE EXCEPTION 'UNCONFIGURED_ADMISSION:%',r;END IF;n:=n+1;
 INSERT INTO public.lf_operation_contracts VALUES(op,'DURABLE_FIXTURE',repeat('e',64),'ACTIVE_ENFORCEMENT',jsonb_build_object('harness_durable_recorder',cfg));
 r:=public.lf_execution_admit_v1('EXEC-DURABLE-NEW','{"costo_cero_acreditado":true,"later_fact":true}');
 p:=private.lf_execution_pin_current_v1('EXEC-DURABLE-NEW','OPERATION_REVISION');
 IF r->>'outcome'<>'ADMITTED' OR p.pin_payload->'harness_durable_recorder' IS DISTINCT FROM cfg OR p.pin_sha256<>public.lf_operation_revision_sha256_v1(op) THEN RAISE EXCEPTION 'NEW_BINDING_PIN:%:%',r,p;END IF;n:=n+1;
 r:=public.lf_execution_admit_v1('EXEC-DURABLE-LEGACY','{"costo_cero_acreditado":true,"later_fact":true}');
 IF r->>'idempotent'<>'true' OR (private.lf_execution_pin_current_v1('EXEC-DURABLE-LEGACY','OPERATION_REVISION')).pin_payload ? 'harness_durable_recorder' THEN RAISE EXCEPTION 'HISTORICAL_PIN_CHANGED:%',r;END IF;n:=n+1;
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{harness_durable_recorder,definition_sha256}',to_jsonb(repeat('0',64))) WHERE operation_code=op;
 r:=public.lf_execution_admit_v1('EXEC-DURABLE-BAD','{"costo_cero_acreditado":true,"later_fact":true}');
 IF r->>'code'<>'HARNESS_DURABLE_RECORDER_UNVERIFIED' OR (private.lf_execution_pin_current_v1('EXEC-DURABLE-BAD','OPERATION_REVISION')).seq IS NOT NULL THEN RAISE EXCEPTION 'BAD_PIN:%',r;END IF;n:=n+1;
 UPDATE public.lf_operation_contracts SET allowed=jsonb_build_object('harness_durable_recorder',cfg) WHERE operation_code=op;
 INSERT INTO public.lf_operation_contracts VALUES(op,'DUPLICATE',repeat('f',64),'ACTIVE_ENFORCEMENT',jsonb_build_object('harness_durable_recorder',cfg));
 r:=public.lf_execution_admit_v1('EXEC-DURABLE-AMBIGUOUS','{"costo_cero_acreditado":true,"later_fact":true}');
 IF r->>'code'<>'HARNESS_DURABLE_BINDING_AMBIGUOUS' OR (private.lf_execution_pin_current_v1('EXEC-DURABLE-AMBIGUOUS','OPERATION_REVISION')).seq IS NOT NULL THEN RAISE EXCEPTION 'AMBIGUOUS_PIN:%',r;END IF;n:=n+1;
 DELETE FROM public.lf_operation_contracts WHERE operation_code=op;
 IF (private.lf_execution_pin_current_v1('EXEC-DURABLE-NEW','OPERATION_REVISION')).pin_payload->'harness_durable_recorder' IS DISTINCT FROM cfg THEN RAISE EXCEPTION 'REMOVAL_MUTATED_PIN';END IF;n:=n+1;
 RAISE NOTICE 'LF_HARNESS_C4_DURABLE_ADMISSION_PG17_PASS %/6 fixture_only=true effect_authority=false',n;
END $t$;
ROLLBACK;
