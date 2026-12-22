BEGIN;
create schema private;create schema extensions;create schema plataforma;
CREATE ROLE lf_governance_owner_v3 NOLOGIN;
GRANT USAGE ON SCHEMA private TO lf_governance_owner_v3;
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

ALTER TABLE public.lf_operation_execution ADD completed_at timestamptz;
ALTER TABLE public.lf_activos ADD codigo_activo text, ADD tipo_activo text, ADD archived_at timestamptz, ADD metadata jsonb;
ALTER TABLE public.lf_qualification_receipts ADD qualification_id uuid,ADD subject_type text,ADD subject_code text,ADD revision_sha256 text,ADD source_execution_id text,ADD lifecycle_state_code text,ADD qualified_at timestamptz,ADD invalidated_at timestamptz, ADD qualification_input jsonb,ADD independent_review_ref jsonb,ADD qualification_authority text,ADD suite_run_ids uuid[], ADD suite_set_fingerprint text;
CREATE TABLE private.lf_evidence_ledger_v1(receipt_id uuid,receipt_payload jsonb,subject_sha256 text,subject_ref text,receipt_kind text,verification_state text);

CREATE TABLE plataforma.config_global(scope text, config_key text, config_value text, value_type text,
 value_status text, description text, valid_from timestamptz default now());
-- FUNCTIONS
DO $test$
DECLARE v jsonb; j jsonb; bad jsonb; r jsonb; good jsonb;
 sample jsonb; review jsonb; output_doc jsonb; hash text; result70 jsonb;
BEGIN
ASSERT (SELECT proowner='lf_governance_owner_v3'::regrole FROM pg_proc
 WHERE oid='private.fn_lf_typed_evidence_payload_valid_v3(text,jsonb)'::regprocedure);
ASSERT NOT has_schema_privilege('lf_governance_owner_v3','private','CREATE');
ASSERT NOT pg_has_role('postgres','lf_governance_owner_v3','MEMBER') OR
 NOT EXISTS (SELECT FROM pg_auth_members WHERE member='postgres'::regrole
 AND roleid='lf_governance_owner_v3'::regrole AND grantor='postgres'::regrole);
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
-- The same upstream verdict must fail for each unmodified historical candidate.
UPDATE public.lf_operation_execution SET target_code='PERFIL-PROCESS-ARCHITECT-LF' WHERE execution_id='run';
FOR sample IN SELECT jsonb_array_elements(-- QUALITY_SAMPLES
) LOOP
 output_doc:=(sample->>'raw')::jsonb;
 hash:=encode(sha256(convert_to(output_doc::text,'UTF8')),'hex');
 ASSERT sample->>'sha256' IS NULL OR hash=sample->>'sha256',sample->>'execution';
 UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_build_object(
   'raw_output_sha256',hash,'candidate_digest','sha256:'||hash,'profile_output',output_doc)
   WHERE execution_id='run' AND step_id='execute_profile';
 UPDATE public.lf_operation_execution_steps SET evidence_payload=evidence_payload||
   jsonb_build_object('scope_authority_packet',jsonb_build_object('authorized_requirements',
     jsonb_build_array(jsonb_build_object('statement',sample->>'input'))))
   WHERE execution_id='run' AND step_id='input_validate';
 review:=replace(good::text,repeat('a',64),hash)::jsonb;
 result70:=public.lf_profile_execution_trust_validation_v2('run','semantic_judge',
   jsonb_build_object('semantic_judge_result',review,'unsupported_claims','[]'::jsonb,
                      'semantic_review_receipt_ref','fixture'));
 r:=public.lf_profile_step70_clean_eval_context_verify_v1('run',review);
 IF sample->'expected'='[]'::jsonb THEN
   ASSERT result70->>'valid'='true' AND r->>'status'='CLEAN_CONTEXT_EVAL_VERIFIED',result70::text||r::text;
 ELSE
   ASSERT result70->>'valid'='false' AND r->>'status'='BLOCKED',result70::text||r::text;
   ASSERT NOT EXISTS (SELECT FROM jsonb_array_elements_text(sample->'expected') x(code)
       WHERE NOT ((result70#>'{details,hard_fails}') ? ('DELIVERABLE_REQUIRED:'||code))),
       (sample->>'execution')||result70::text;
   IF sample->>'execution' IN ('15_of_16','duplicate_16') THEN
     ASSERT (result70#>'{details,hard_fails}')='["DELIVERABLE_REQUIRED:graph.reference_edges"]'::jsonb,result70::text;
   END IF;
 END IF;
END LOOP;
UPDATE public.lf_operation_execution SET target_code='profile' WHERE execution_id='run';
UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_build_object(
 'raw_output_sha256',repeat('a',64),'candidate_digest','sha256:'||repeat('a',64))
 WHERE execution_id='run' AND step_id='execute_profile';
j:='{"schema_version":"LF_NUCLEO_RULE_REQUEST_V1","op":"juzgar","regla":"RULE_TEST","expected_version":1,"payload":{"regla":"RULE_TEST","veredicto":"PASS","puntajes":{"C1":{"puntaje":1}},"juez":"GPT","modo":"CONTEXTO_ACTUAL","revisor_es_productor":true,"llamadas_modelo":0,"evidencia_ref":"fixture"}}';
j:=j||jsonb_build_object('expected_hash',repeat('a',64));
j:=jsonb_set(j,'{payload,hash_evaluado}',j->'expected_hash');
ASSERT private.fn_lf_typed_evidence_payload_valid_v3('LF_NUCLEO_RULE_REQUEST_V1',j);
ASSERT NOT private.fn_lf_typed_evidence_payload_valid_v3('LF_NUCLEO_RULE_REQUEST_V1',jsonb_set(j,'{payload,modo}','"INDEPENDIENTE"'));
END $test$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,completed_at) VALUES('upd','ACTUALIZACION_PERFIL_LF','PERFIL','profile','COMPLETED',now());
INSERT INTO public.lf_activos(codigo_activo,tipo_activo,metadata) VALUES('profile','PERFIL',jsonb_build_object('last_update_execution_id','upd','integral_creation',jsonb_build_object('qualification_id','00000000-0000-0000-0000-000000000001','creation_execution_id','creation'),'last_governed_merge_sha',repeat('e',40),'entrypoint_sha','entry','manifest_sha','manifest'));
INSERT INTO public.lf_operation_execution_steps SELECT null,'upd',sid,case sid
when 'deterministic_validation' then jsonb_build_object('proof',jsonb_build_object('technical_validation','PASS','proof_sha256',repeat('a',64)))
when 'semantic_judge' then '{"independent":false,"recorded_by_rpc":"lf_record_profile_operation_step_v1","derived_result":"STEP_PASS_WITH_EVIDENCE","mini_judge_result":"STEP_PASS_WITH_EVIDENCE","mini_judge_code":"J1","derived_by_judge":"J1","semantic_judge_result":"PASS_SELF_REVIEW_NOT_INDEPENDENT","blocking_codes":[],"blocking_findings":[]}'::jsonb
when 'regression_after' then '{"holdout_result":"PASS","adversarial_result":"PASS","blocking_codes":[],"blocking_findings":[]}'::jsonb
when 'post_merge_reconcile' then jsonb_build_object('merge_sha',repeat('e',40),'entrypoint_sha','entry','manifest_sha','manifest')
else '{}'::jsonb end,'fixture','STEP_PASS_WITH_EVIDENCE' FROM unnest(string_to_array('github_readback deterministic_validation semantic_judge regression_after post_merge_reconcile close report_output',' ')) sid;
INSERT INTO public.lf_operation_step_judge_bindings SELECT null,'ACTUALIZACION_PERFIL_LF',step_id,'ACTIVE_ENFORCEMENT',status FROM public.lf_operation_execution_steps WHERE execution_id='upd';
CREATE FUNCTION public.lf_required_test_suite_fingerprint_v1(text,text) RETURNS text LANGUAGE sql AS 'select ''suite''::text';
INSERT INTO public.lf_qualification_receipts(qualification_id,subject_type,subject_code,lifecycle_state_code,qualified_at,suite_run_ids,suite_set_fingerprint) VALUES ('00000000-0000-0000-0000-000000000001','PERFIL','profile','QUAL_QUALIFIED',now(),array[gen_random_uuid()],'suite');
DO $test$
DECLARE plan jsonb;
BEGIN
plan:=private.lf_profile_renewal_scope_v1('profile','upd',repeat('e',40));
ASSERT plan->>'verified_review' ~ '^sha256:[0-9a-f]{64}$',plan::text;
ASSERT plan->'actions' ? 'VERIFY_REVISION_CANARY';
ASSERT plan->'actions' ? 'OBTAIN_RENEWAL_AUTHORIZATION';
UPDATE public.lf_operation_execution_steps SET evidence_payload=evidence_payload||'{"independent":true}' WHERE execution_id='upd' AND step_id='semantic_judge';
plan:=private.lf_profile_renewal_check_v1('profile','upd',repeat('e',40));
ASSERT plan->'actions' ? 'RECOVER_BOUND_SEMANTIC_JUDGE_STEP';
END $test$;
ROLLBACK;
