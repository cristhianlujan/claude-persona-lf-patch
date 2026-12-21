BEGIN;
create schema private;create schema extensions;create schema plataforma;
create table public.lf_ig_native_chat_receipt_v1(id text);
create table public.lf_activos(id text);
create table private.lf_typed_evidence_schema_registry_v3(id text);
create table public.lf_qualification_receipts(id text);
create table public.lf_operation_step_judge_bindings(id text);
create table public.lf_operation_execution(id text);
create table public.lf_operation_execution_steps(id text);
CREATE FUNCTION extensions.digest(bytea,text) RETURNS bytea LANGUAGE sql AS 'select sha256($1)';
CREATE TABLE public.lf_ig_functional_train_evidence_v1(id text);
ALTER TABLE public.lf_operation_execution ADD execution_id text,ADD operation_code text,ADD target_code text,ADD target_type text,ADD manifest jsonb,ADD status text;
ALTER TABLE public.lf_operation_execution_steps ADD execution_id text, ADD step_id text, ADD evidence_payload jsonb, ADD evidence_ref text, ADD status text;
ALTER TABLE public.lf_operation_step_judge_bindings ADD operation_code text, ADD step_id text, ADD status text, ADD clean_result_value text;
ALTER TABLE public.lf_ig_native_chat_receipt_v1 ADD execution_id text, ADD seq int;
ALTER TABLE private.lf_typed_evidence_schema_registry_v3 ADD schema_version text, ADD active boolean, ADD required_keys text[];
INSERT INTO private.lf_typed_evidence_schema_registry_v3 VALUES(null,'LF_NUCLEO_RULE_REQUEST_V1',true,'{}');
INSERT INTO public.lf_operation_execution VALUES(null,'run','EJECUCION_PERFIL_LF','profile','PERFIL','{"read_only":false,"no_write":false}', 'IN_PROGRESS');
INSERT INTO public.lf_operation_execution_steps SELECT null,'run',sid,p,'fixture','STEP_PASS_WITH_EVIDENCE' FROM (values
 ('input_validate',jsonb_build_object('scope_authority_packet_sha256','sha256:'||repeat('b',64))),
 ('execute_profile',jsonb_build_object('raw_output_sha256',repeat('a',64),'candidate_digest','sha256:'||repeat('a',64))),
 ('output_validate','{"deterministic_validation":{"status":"PASS"}}'::jsonb)) t(sid,p);
INSERT INTO public.lf_operation_step_judge_bindings SELECT null,'EJECUCION_PERFIL_LF',step_id,'ACTIVE_ENFORCEMENT',status from public.lf_operation_execution_steps;

-- FUNCTIONS
DO $test$
DECLARE v jsonb; j jsonb; bad jsonb; r jsonb; good jsonb;
BEGIN
v:=jsonb_build_object('review_mode','CURRENT_CONTEXT_REVIEW','verdict','PASS_REVIEWED_CURRENT_CONTEXT',
'candidate_sha256',repeat('a',64),'scope_packet_sha256',repeat('b',64),'reviewer_is_producer',true,'producer_independence_proven',false,
'model_call_count',0,'blocking_codes','[]'::jsonb,'unsupported_claims','[]'::jsonb);
j:=v||jsonb_build_object('source_refs',jsonb_build_array('fixture'),'resolved_context_refs',jsonb_build_array('fixture'),
'router_direct_consistency','NOT_TESTED','counterfactual_result','PASS','decision_checks',
(SELECT jsonb_object_agg(k,jsonb_build_object('result',true)) FROM unnest(string_to_array('context_resolution_valid evidence_supported decision_resolves_objective authority_resolution_valid constraints_preserved claims_authorized materiality_handled_correctly tradeoff_defensible acceptance_detects_wrong_implementation handoff_implementation_ready counterfactual_trajectory',' ')) k)
||'{"router_direct_consistency":{"result":"not_applicable","applicability":"ROUTER_ONLY"}}'::jsonb);
good:=v||jsonb_build_object('status','PASS','validator_status','PASS','judge_v3_evidence',j,'result',v);
r:=public.lf_profile_step70_clean_eval_context_verify_v1('run',good);
ASSERT r->>'status'='CLEAN_CONTEXT_EVAL_VERIFIED' AND r->>'effect_authority'='true',r::text;
FOREACH bad IN ARRAY ARRAY[good-'review_mode',good||'{"review_mode":"INDEPENDENT_EVAL_CONTEXT"}',good||'{"candidate_sha256":"drift"}',good-'judge_v3_evidence',jsonb_set(good,'{judge_v3_evidence,decision_checks,evidence_supported,result}','false'),good||'{"model_call_count":1}',good||'{"reviewer_is_producer":false}'] LOOP
 ASSERT public.lf_profile_step70_clean_eval_context_verify_v1('run',bad)->>'status'='BLOCKED', left((bad-'result'-'judge_v3_evidence')::text,620);
END LOOP;
j:='{"schema_version":"LF_NUCLEO_RULE_REQUEST_V1","op":"juzgar","regla":"RULE_TEST","expected_version":1,"payload":{"regla":"RULE_TEST","veredicto":"PASS","puntajes":{"C1":{"puntaje":1}},"juez":"GPT","modo":"CONTEXTO_ACTUAL","revisor_es_productor":true,"llamadas_modelo":0,"evidencia_ref":"fixture"}}';
j:=j||jsonb_build_object('expected_hash',repeat('a',64));
j:=jsonb_set(j,'{payload,hash_evaluado}',j->'expected_hash');
ASSERT private.fn_lf_typed_evidence_payload_valid_v3('LF_NUCLEO_RULE_REQUEST_V1',j);
ASSERT NOT private.fn_lf_typed_evidence_payload_valid_v3('LF_NUCLEO_RULE_REQUEST_V1',jsonb_set(j,'{payload,modo}','"INDEPENDIENTE"'));
END $test$;
ROLLBACK;
