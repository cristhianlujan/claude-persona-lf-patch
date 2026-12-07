\set ON_ERROR_STOP on
-- Fixture only. Workflow starts an isolated localhost PG17 service.
SELECT current_database()='lf_sc17_sandbox' AND current_setting('server_version_num')::int BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AND to_regclass('public.lf_operation_registry') IS NULL AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
BEGIN;
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN;
CREATE TABLE public.lf_operation_execution(execution_id text PRIMARY KEY,operation_code text,target_type text,target_code text,target_repo text,target_path text,status text,manifest jsonb,created_by_execution_id text);
CREATE TABLE public.lf_operation_steps(operation_code text,step_id text,step_order integer,execution_order integer,active boolean,required boolean,source_sha text);
CREATE TABLE public.lf_operation_step_contracts(operation_code text,step_id text,step_order integer,status text,required_evidence_keys jsonb);
CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text,step_id text,step_order integer,status text,judge_code text,clean_result_value text,required_evidence_keys jsonb);
CREATE TABLE public.lf_operation_judges(operation_code text,judge_code text,status text,judge_sha text,pass_if jsonb);
CREATE TABLE public.lf_operation_contracts(operation_code text,contract_code text,contract_sha text);
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_order integer,step_id text,status text,evidence_ref text,evidence_payload jsonb,PRIMARY KEY(execution_id,step_id));
\i sandbox/lf_contract_gate_test/skill_creator_reuse_v1/skill_v27_gate_live_preimage.sql
\i sandbox/lf_contract_gate_test/skill_creator_reuse_v1/skill_v27_gate_candidate.sql
-- Existing contract shape, activated only inside isolated fixture.
INSERT INTO public.lf_operation_steps SELECT 'CREACION_SKILL_LF',name,n,n*10,true,true,repeat('a',40)
 FROM unnest(ARRAY['repo_inventory_full','intake','classification','generic_vs_specific','research_pack','research_to_rules_matrix','decision_matrix','canonical_design','contract_read','compatibility','rubric','sandbox','manifest','rule_trace','pre_write_execution_binding_gate','github_write','github_readback','evidence_log','contract_judge']) WITH ORDINALITY AS x(name,n);
INSERT INTO public.lf_operation_step_contracts SELECT operation_code,step_id,step_order,'ACTIVE',
 CASE WHEN step_id='pre_write_execution_binding_gate' THEN '["execution_binding_verified","write_plan","write_plan_hash","blocking_codes","skill_v27_receipt"]'::jsonb
 WHEN step_id='contract_judge' THEN '["contract_judged","blocking_codes","integral_design_judgment","material_evidence_refs","skill_v27_receipt"]'::jsonb ELSE '["blocking_codes"]'::jsonb END FROM public.lf_operation_steps;
INSERT INTO public.lf_operation_step_judge_bindings SELECT operation_code,step_id,step_order,'ACTIVE_ENFORCEMENT',
 CASE WHEN step_id='contract_judge' THEN 'JUDGE_CONTRATO_SKILL_LF' ELSE 'FIXTURE_MINI_JUDGE' END,'STEP_CLEAN_PASS',required_evidence_keys FROM public.lf_operation_step_contracts;
INSERT INTO public.lf_operation_judges VALUES
 ('CREACION_SKILL_LF','FIXTURE_MINI_JUDGE','ACTIVE_ENFORCEMENT','fixture','{"pass_condition_met":true,"required_evidence_keys_present":true}'),
 ('CREACION_SKILL_LF','JUDGE_CONTRATO_SKILL_LF','ACTIVE_ENFORCEMENT',repeat('b',40),'["no_blocking_observations","research_pack_evidence_strong"]');
INSERT INTO public.lf_operation_contracts VALUES('CREACION_SKILL_LF','CONTRATO_SKILL_LF',repeat('c',40));
-- A separate Card path verifies unchanged ordinary trust checks.
INSERT INTO public.lf_operation_steps VALUES('CREACION_CARD_LF','intake',1,10,true,true,'card');
INSERT INTO public.lf_operation_step_contracts VALUES('CREACION_CARD_LF','intake',1,'ACTIVE','["blocking_codes","card_input"]');
INSERT INTO public.lf_operation_step_judge_bindings VALUES('CREACION_CARD_LF','intake',1,'ACTIVE_ENFORCEMENT','CARD_FIXTURE','STEP_CLEAN_PASS','["blocking_codes","card_input"]');
INSERT INTO public.lf_operation_judges VALUES('CREACION_CARD_LF','CARD_FIXTURE','ACTIVE_ENFORCEMENT','card','["card_structural"]');
COMMIT;
