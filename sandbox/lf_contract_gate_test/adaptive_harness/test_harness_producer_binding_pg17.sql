-- Run after the existing lifecycle/receipt-binding proof, in its same PG17 session.
-- The registry/provenance rows below are explicit fixture authority; no live attestation.
BEGIN;
SET LOCAL client_min_messages=notice;
CREATE FUNCTION public.fixture_stage_producer_v1(text) RETURNS text LANGUAGE sql AS $$ SELECT $1 $$;
CREATE FUNCTION private.fixture_stage_recorder_v1(text) RETURNS text LANGUAGE sql AS $$ SELECT $1 $$;
CREATE TABLE public.v_lf_event_contract_provenance_effective_v4(event_type text,contract_version int,contract_sha256 text,provenance_valid boolean);
INSERT INTO public.v_lf_event_contract_provenance_effective_v4
 SELECT event_type,contract_version,contract_sha256,true FROM private.lf_event_type_contracts_v2 WHERE active;
CREATE TEMP TABLE binding_fixture(execution_id text, declaration jsonb);
DO $setup$
DECLARE e text:='EXEC-PRODUCER-'||gen_random_uuid()::text; d jsonb; c jsonb;
BEGIN
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
 VALUES(e,'OP_GENERICA','PERFIL','FIXTURE-PRODUCER','fixture','profiles/fixture','IN_PROGRESS','{"executor_mode":"GPT_NATIVE"}');
 INSERT INTO public.lf_operation_execution_steps VALUES(e,0,'init_execution','STEP_CLEAN_PASS','fixture://init','{}');
 PERFORM public.lf_execution_admit_v1(e);
 d:=jsonb_build_object('step_id','design','harness_action','ENTER','event_code','STEP_EVIDENCE',
 'event_contract_sha256',(SELECT contract_sha256 FROM private.lf_event_type_contracts_v2 WHERE event_type='STEP_EVIDENCE'),
 'step_contract_sha256',(private.lf_execution_pin_current_v1(e,'STEP_CONTRACT_SET')).pin_payload->'steps'->>'design',
 'producer_ref','public.fixture_stage_producer_v1(text)',
 'producer_definition_sha256',encode(sha256(convert_to(pg_get_functiondef('public.fixture_stage_producer_v1(text)'::regprocedure),'UTF8')),'hex'),
 'recorder_core_ref','private.fixture_stage_recorder_v1(text)',
 'recorder_core_definition_sha256',encode(sha256(convert_to(pg_get_functiondef('private.fixture_stage_recorder_v1(text)'::regprocedure),'UTF8')),'hex'));
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d)) WHERE contract_code='CONTRACT-OP';
 INSERT INTO binding_fixture VALUES(e,d);
 c:=public.lf_execution_stage_context_v1(e,'design','RETRY');
 PERFORM pg_temp.ok(c#>>'{event,state}'='PRESENT','baseline accepts same generic event with undeclared action');
END $setup$;
\i :producer_binding_candidate
DO $test$
DECLARE e text; d jsonb; r jsonb; n int:=0; prior_revision text;
BEGIN
 SELECT execution_id,declaration INTO STRICT e,d FROM binding_fixture;
 r:=public.lf_execution_stage_context_v1(e,'design','ENTER');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,state}'='DECLARATION_VERIFIED'
 AND r#>>'{harness,producer_binding,effect_authority}'='false'
 AND r#>>'{harness,producer_binding,occurrence_authority_verified}'='false','positive exact producer and recorder '||r::text);n:=n+1;
 r:=public.lf_execution_stage_context_v1(e,'design','RETRY');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,reason}'='EXACT_EVENT_ACTION_DECLARATION_NOT_UNIQUE','wrong action denied '||r::text);n:=n+1;
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d,d)) WHERE contract_code='CONTRACT-OP';
 r:=public.lf_execution_stage_context_v1(e,'design','ENTER');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,reason}'='EXACT_EVENT_ACTION_DECLARATION_NOT_UNIQUE','duplicate declaration denied');n:=n+1;
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d||jsonb_build_object('step_contract_sha256',repeat('0',64)))) WHERE contract_code='CONTRACT-OP';
 r:=public.lf_execution_stage_context_v1(e,'design','ENTER');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,reason}'='PRODUCER_STEP_PIN_MISMATCH','wrong step pin');n:=n+1;
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d||jsonb_build_object('producer_definition_sha256',repeat('0',64)))) WHERE contract_code='CONTRACT-OP';
 r:=public.lf_execution_stage_context_v1(e,'design','ENTER');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,reason}'='EVENT_PRODUCER_DEFINITION_UNVERIFIED','wrong producer hash');n:=n+1;
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d||jsonb_build_object('producer_ref','public.nonexistent_fixture(text)'))) WHERE contract_code='CONTRACT-OP';
 r:=public.lf_execution_stage_context_v1(e,'design','ENTER');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,reason}'='EVENT_PRODUCER_DEFINITION_UNVERIFIED','unresolved producer');n:=n+1;
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d||jsonb_build_object('recorder_core_definition_sha256',repeat('0',64)))) WHERE contract_code='CONTRACT-OP';
 r:=public.lf_execution_stage_context_v1(e,'design','ENTER');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,reason}'='EVENT_RECORDER_DEFINITION_UNVERIFIED','wrong recorder hash');n:=n+1;
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d)) WHERE contract_code='CONTRACT-OP';
 UPDATE public.v_lf_event_contract_provenance_effective_v4 SET provenance_valid=false WHERE event_type='STEP_EVIDENCE';
 r:=public.lf_execution_stage_context_v1(e,'design','ENTER');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,reason}'='EVENT_PROVENANCE_UNVERIFIED','provenance absent');n:=n+1;
 UPDATE public.v_lf_event_contract_provenance_effective_v4 SET provenance_valid=true WHERE event_type='STEP_EVIDENCE';
 SELECT sha INTO prior_revision FROM public.rev WHERE op='OP_GENERICA';
 UPDATE public.rev SET sha=repeat('0',64) WHERE op='OP_GENERICA';
 r:=public.lf_execution_stage_context_v1(e,'design','ENTER');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,reason}'='OPERATION_REVISION_PIN_MISMATCH','revision changed');n:=n+1;
 UPDATE public.rev SET sha=prior_revision WHERE op='OP_GENERICA';
 r:=public.lf_execution_transition_decide_v1(e,'design','ENTER',
 jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1','request_sha256',repeat('1',64)));
 PERFORM pg_temp.ok(r#>>'{stage_context,harness,producer_binding,state}'='DECLARATION_VERIFIED'
 AND r->>'effect_authority'='false'
 AND EXISTS(SELECT 1 FROM private.lf_execution_transition_receipts_v1 x WHERE x.receipt_sha256=r->>'receipt_sha256'
 AND x.decision_material#>>'{stage_context,harness,producer_binding,state}'='DECLARATION_VERIFIED'),
 'actual transition receipt consumes verified declaration without effect grant '||r::text);n:=n+1;
 PERFORM pg_temp.ok(has_function_privilege('service_role','public.lf_execution_stage_context_v1(text,text,text)','EXECUTE')
 AND NOT has_function_privilege('anon','public.lf_execution_stage_context_v1(text,text,text)','EXECUTE'),'ACL unchanged');n:=n+1;
 RAISE NOTICE 'LF_HARNESS_D03_D04_PRODUCER_BINDING_PG17_PASS cases=% fixture_only=true effect_authority=false',n;
END $test$;
ROLLBACK;
