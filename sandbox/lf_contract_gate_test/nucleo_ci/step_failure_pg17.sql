-- Run on an isolated PG17 database. Exercise the actual recorder and failure
-- adapter, with controlled transition and order ports. No production fixtures.
BEGIN;
CREATE SCHEMA private;
CREATE TABLE public.lf_operation_execution(execution_id text,operation_code text,target_type text,status text,manifest jsonb,target_repo text,created_at timestamptz,target_code text);
CREATE TABLE public.lf_operation_registry(operation_code text,applies_to_asset_type text);
CREATE TABLE public.lf_operation_steps(operation_code text,step_id text,step_order int,execution_order int,active boolean,required boolean);
CREATE TABLE public.lf_operation_step_contracts(operation_code text,step_id text,step_order int,status text,blocking_code text,next_if_pass text);
CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text,step_id text,step_order int,status text,judge_code text,required_evidence_keys jsonb,clean_result_value text,blocked_result_value text,return_result_value text);
CREATE TABLE public.lf_operation_judges(operation_code text,judge_code text,status text,result_values jsonb,pass_if jsonb,fail_if jsonb);
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_order int,step_id text,status text,evidence_ref text,evidence_payload jsonb,notes text,created_by_execution_id text);
CREATE TABLE public.lf_operation_contracts(operation_code text,status text,allowed jsonb,contract_sha text);
CREATE TABLE private.lf_execution_transition_receipts_v1(seq int);
CREATE TABLE private.lf_lifecycle_stages_v1(stage text);
CREATE FUNCTION private.lf_sha256_jsonb_v1(jsonb) RETURNS text LANGUAGE sql AS
 $$ SELECT encode(sha256(convert_to($1::text,'UTF8')),'hex') $$;
CREATE FUNCTION private.lf_d07_recorded_step_latest_v1(text,text) RETURNS jsonb LANGUAGE sql AS $$ SELECT NULL::jsonb $$;
CREATE FUNCTION private.lf_d07_recorded_step_scope_v1(text) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"lane":"GPT_NATIVE"}'::jsonb $$;
CREATE FUNCTION private.lf_execution_pin_current_v1(text,text,OUT pin_sha256 text,OUT seq int) RETURNS record LANGUAGE sql AS $$ SELECT 'pin'::text,1 $$;
CREATE FUNCTION public.lf_operation_revision_sha256_v1(text) RETURNS text LANGUAGE sql AS $$ SELECT 'pin'::text $$;
-- SOURCE
DROP FUNCTION public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb);
CREATE FUNCTION public.lf_execution_transition_decide_v1(p_execution_id text,p_step_id text,p_event text,p_occurrence jsonb,p_facts jsonb,p_evidence_refs jsonb)
RETURNS jsonb LANGUAGE plpgsql AS $port$
DECLARE recorder_shadow boolean:=true; codes jsonb:='[]'; decision text:='ALLOW'; r jsonb;
BEGIN
 -- DECISION
 r:=jsonb_build_object('decision',decision,'codes',codes,'event',p_event,'step_id',p_step_id,'execution_id',p_execution_id,
 'effect_authority',false,'recorder_observation',p_occurrence||jsonb_build_object('applied',true,'payload_sha256',private.lf_sha256_jsonb_v1(p_facts->'evidence_payload')),
 'stage_context','{"harness":{"producer_binding":{"state":"DECLARATION_VERIFIED"},"step_contract_pin_match":true}}'::jsonb,
 'occurrence',jsonb_build_object('execution_id',p_execution_id,'step_id',p_step_id,'authority_receipt_ref','github-oidc://org/repo/actions/runs/12345','request_sha256',repeat('a',64)));
 RETURN r||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(r));
END $port$;
DROP FUNCTION public.lf_d07_recorded_step_recovery_v1(text,text,text,text,text);
CREATE FUNCTION public.lf_d07_recorded_step_recovery_v1(text,text,text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('order',jsonb_build_object('execution_id',$1,'step_id',$2,'source_d06_receipt_sha256',$3,
 'state','OFFERED','deadline',now()+interval '5 minutes','action','Reconcile loader','budget','{"max_attempts":2,"attempts_used":0,"remaining":2}'::jsonb,
 'carrier',private.lf_d07_recorded_step_scope_v1($1))) FROM public.lf_operation_execution_steps s
 WHERE execution_id=$1 AND step_id=$2 AND status='FAIL' AND s.evidence_payload#>>'{attempt_history,-1,details,d06_receipt}'=$3
$$;

INSERT INTO public.lf_operation_execution VALUES ('run','EJECUCION_PERFIL_LF','PERFIL','IN_PROGRESS',
 '{"gate2_auto_materialized":true,"governed_caller_method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1"}','org/repo',now(),'product');
INSERT INTO public.lf_operation_contracts VALUES ('EJECUCION_PERFIL_LF','ACTIVE',
 '{"lifecycle":{"recorder":{"mode":"ENFORCED","scope":"GATE2_OIDC","from":"2026-01-01"}}}',repeat('a',64));
INSERT INTO public.lf_operation_registry VALUES ('EJECUCION_PERFIL_LF','PERFIL');
INSERT INTO public.lf_operation_steps VALUES ('EJECUCION_PERFIL_LF','context_admission',5,5,true,true);
INSERT INTO public.lf_operation_step_contracts VALUES ('EJECUCION_PERFIL_LF','context_admission',5,'ACTIVE_ENFORCEMENT','FAIL','next');
INSERT INTO public.lf_operation_step_judge_bindings VALUES ('EJECUCION_PERFIL_LF','context_admission',5,'ACTIVE_ENFORCEMENT','judge','[]','OK','FAIL','RETURN');
INSERT INTO public.lf_operation_judges VALUES ('EJECUCION_PERFIL_LF','judge','ACTIVE_ENFORCEMENT','["OK","FAIL","RETURN"]','[]','[]');
DO $test$
DECLARE reason text; r jsonb; failures text[]:='{}'; n int:=0;
BEGIN
 FOREACH reason IN ARRAY ARRAY['BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED','STEP_LOADER_TIMEOUT','STEP_LOADER_EXCEPTION'] LOOP
  n:=n+1;
  r:=private.lf_record_loader_failure_v1('run','context_admission','run',jsonb_build_object('blocking_code',reason));
  IF (r->>'blocking_code'=reason AND r#>>'{d07_step_recovery,order,step_id}'='context_admission'
    AND (r->>'prior_attempt_count')::int=n) IS NOT TRUE THEN failures:=array_append(failures,reason); END IF;
 END LOOP;
 BEGIN
  PERFORM private.lf_record_loader_failure_v1('run','context_admission','other','{}');
  failures:=array_append(failures,'actor');
 EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT LIKE 'Recover the original%' THEN RAISE; END IF;
 END;
 r:=public.lf_execution_transition_decide_v1('run','context_admission','RETRY','{}','{"evidence_payload":{"recorder_failure":"fake"}}','{}');
 IF r->>'decision' IS DISTINCT FROM 'ALLOW' THEN failures:=array_append(failures,'payload spoof'); END IF;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION 'Reconcile recorder failures %',failures; END IF;
END $test$;
ROLLBACK;
