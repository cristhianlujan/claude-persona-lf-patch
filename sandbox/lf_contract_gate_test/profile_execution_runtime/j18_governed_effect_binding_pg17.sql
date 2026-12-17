\set ON_ERROR_STOP on
-- Disposable PG17; real effect helper, synthetic authority/ledger and recorder.
-- No actual judge mutation or external invocation is represented by this fixture.
SELECT current_database()='lf_j18effect_sandbox' AND current_setting('server_version_num')::int BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AND to_regclass('public.lf_operation_execution') IS NULL AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE ROLE anon;
CREATE ROLE authenticated;
CREATE ROLE service_role;
CREATE TABLE public.lf_operation_contracts(operation_code text, contract_code text, contract_path text, contract_sha text, required_before_write jsonb default '[]'::jsonb, allowed jsonb default '{}'::jsonb, blocked jsonb default '[]'::jsonb, required_after_write jsonb default '[]'::jsonb, status text default 'CANDIDATO_READ_ONLY'::text, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text);
CREATE TABLE public.lf_operation_execution(execution_id text, operation_code text, target_type text, target_code text, target_repo text, target_path text, status text default 'IN_PROGRESS'::text, started_at timestamp with time zone default now(), completed_at timestamp with time zone, manifest jsonb default '{}'::jsonb, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text, idempotency_key text, request_sha256 text, lease_owner text, lease_expires_at timestamp with time zone, lease_fence bigint default 0, checkpoint_seq bigint default 0, checkpoint_payload jsonb default '{}'::jsonb);
CREATE TABLE public.lf_operation_execution_steps(execution_id text, step_order integer, step_id text, status text, evidence_ref text, evidence_payload jsonb default '{}'::jsonb, observed_at timestamp with time zone default now(), notes text, created_by_execution_id text default 'UNKNOWN'::text, created_at timestamp with time zone default now(), updated_by_execution_id text, updated_at timestamp with time zone);
CREATE TABLE public.lf_operation_judges(operation_code text, judge_code text, judge_path text, judge_sha text, pass_if jsonb default '[]'::jsonb, fail_if jsonb default '[]'::jsonb, result_values jsonb default '["PASS", "FAIL", "BLOCKED"]'::jsonb, status text default 'CANDIDATO_READ_ONLY'::text, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text);
CREATE TABLE public.lf_operation_registry(operation_code text, version text, status text, source_model text default 'GIT_FIRST_YAML'::text, source_repo text, source_paths jsonb default '[]'::jsonb, notes text, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), operation_family text, operation_domain text, operation_type text, applies_to_asset_type text, created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text, lifecycle_state_code text);
CREATE TABLE public.lf_operation_step_contracts(operation_code text, step_id text, step_order integer, execution_order integer, contract_code text, purpose text, input_required jsonb default '[]'::jsonb, resolver_ref text default 'GPT_RUNTIME_WITH_SUPABASE_CONTEXT'::text, output_payload jsonb default '[]'::jsonb, pass_condition jsonb default '{}'::jsonb, block_condition jsonb default '{}'::jsonb, blocking_code text, mini_judge_code text, required_evidence_keys jsonb default '[]'::jsonb, next_if_pass text, next_if_blocked text, status text default 'ACTIVE'::text, notes text, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), execution_sql text, fail_condition jsonb, created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text);
CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text, step_order integer, step_id text, judge_code text, clean_result_value text, blocked_result_value text, return_result_value text, required_evidence_keys jsonb default '[]'::jsonb, status text default 'ACTIVE_ENFORCEMENT'::text, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text);
CREATE TABLE public.lf_operation_steps(operation_code text, step_order integer, step_id text, required boolean default true, evidence_required text, source_path text, source_sha text, active boolean default true, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), execution_order integer, created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text);
CREATE TABLE public.lf_profile_selection_registry_v1(profile_code text, canonical_profile_key text, profile_slug text, descriptor jsonb, source_kind text, source_ref text, source_revision text, descriptor_status text default 'CURRENT'::text, stale_reason text, synced_at timestamp with time zone default clock_timestamp(), synced_by_execution_id text);
CREATE TABLE public.lf_profile_selector_policy_v1(profile_code text, channels text[], entry_policy text, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now());
CREATE TABLE public.lf_profile_skill_selection_receipt_v1(skill_run_id text, parent_execution_id text, skill_code text, profile_code text, channel text, selection_mode text, selection_evidence jsonb, selection_sha256 text, recorded_at timestamp with time zone default now());
CREATE TABLE public.lf_profile_write_authority_v1(profile_code text, operation_code text, status text default 'PROPOSED'::text, basis text, self_update_allowed boolean default false);
CREATE TABLE public.lf_skill_catalog_v1(skill_code text, description text, required_operation text, handler_fn text, effect text, input_required text[] default '{}'::text[], status text, created_at timestamp with time zone default now(), opener_fn text, child_caller jsonb, runtime_slug text);
CREATE TABLE public.lf_skill_invocation_v1(skill_run_id text, skill_code text, parent_execution_id text, profile_code text, status text, blocking_code text, input_sha256 text, output jsonb, evidence_ref text, child_execution_id text, created_at timestamp with time zone default now());
CREATE TABLE public.lf_skill_selection_registry_v1(skill_code text, descriptor jsonb, source_kind text, source_ref text, source_revision text, descriptor_status text, stale_reason text, synced_at timestamp with time zone default now());
CREATE TABLE public.lf_skill_selector_policy_v1(profile_code text, skill_code text, channels text[], required_operation text, allowed_effects text[], selection_mode text, enabled boolean default true, updated_at timestamp with time zone default now(), applicability_contract jsonb default '{"evaluation": "INPUT_REQUIRED_CONTRACT", "only_if_applicable": false}'::jsonb, policy_evidence_ref text, owner_decision_required boolean default true);
CREATE TABLE public.lf_activos(id bigint GENERATED BY DEFAULT AS IDENTITY,codigo_activo text,nombre_canonico text,tipo_activo text,subtipo_activo text,tipo_original text,formato_nativo text,linea_codigo text,estado_original text,estado_documental text,estado_operativo text,nivel_control text,runtime_estado text,impacto_automatico text,accion_migracion text,version text,ruta_esperada text,url text,owner_name text DEFAULT 'LF_GOVERNANCE'::text,ultima_revision text,rol_arquitectura text,source_spreadsheet_id text,source_spreadsheet_title text,source_sheet_name text,source_row_number integer,migration_batch_id uuid,raw_payload jsonb DEFAULT '{}'::jsonb,metadata jsonb DEFAULT '{}'::jsonb,archived_at timestamp with time zone,archived_reason text,created_at timestamp with time zone DEFAULT now(),updated_at timestamp with time zone DEFAULT now(),created_by_execution_id text DEFAULT 'UNKNOWN'::text,updated_by_execution_id text);
CREATE TABLE public.lf_router_governed_callers(caller_code text,caller_method text,repository text,workflow_ref text,asset_type text,action_code text,operation_code text,literal_template text,status text DEFAULT 'ACTIVE'::text,notes text,created_at timestamp with time zone DEFAULT now());
ALTER TABLE public.lf_operation_execution ADD PRIMARY KEY(execution_id);
ALTER TABLE public.lf_operation_execution_steps ADD PRIMARY KEY(execution_id,step_id);
CREATE TABLE public.lf_operation_effect_guard(execution_id text,effect_scope text,effect_request_sha256 text,state text,receipt jsonb);
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(p text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT '{"valid":true}'::jsonb $stub$;
CREATE FUNCTION public.lf_router_profile_execution_handoff_validate_v1(h jsonb,l text,p text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT jsonb_build_object('valid',coalesce(h->>'fixture_receipt'='VALID',false)) $stub$;
CREATE FUNCTION public.lf_operation_revision_sha256_v1(p text) RETURNS text LANGUAGE sql AS $stub$ SELECT repeat('a',64) $stub$;
CREATE FUNCTION public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT '{"fixture":"before"}'::jsonb $stub$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
SELECT 'EXEC-DB-TRAIN-PR0-'||left(:'migration_code',14)||'-R1','ACTUALIZACION_DB_LF','MIGRATION',:'migration_code','cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'migration_code'||'.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":0,"train_run_id":"1"}';
\i :migration_path
CREATE TABLE public.fixture_hashes(before_sha text,after_sha text);
INSERT INTO public.fixture_hashes SELECT encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure),'UTF8'),'sha256'),'hex'),null;
CREATE OR REPLACE FUNCTION public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT '{"fixture":"after"}'::jsonb $stub$;
UPDATE public.fixture_hashes SET after_sha=encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure),'UTF8'),'sha256'),'hex');
CREATE OR REPLACE FUNCTION public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT '{"fixture":"before"}'::jsonb $stub$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,request_sha256,manifest,created_at)
VALUES('PARENT','EJECUCION_PERFIL_LF','PERFIL','PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','IN_PROGRESS',repeat('b',64),jsonb_build_object('read_only',true,'no_write',true,'promotion_allowed',false,'router_profile_handoff',jsonb_build_object('business','LF','channel','PROGRAMACION','request_sha256',repeat('b',64),'literal_request','fixture','fixture_receipt','VALID','scope',jsonb_build_object('target_type','COMPONENTE','target_hint','MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1'))),now()-interval '3 hours');
INSERT INTO public.lf_profile_write_authority_v1(profile_code,operation_code,status) VALUES('PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','ACTUALIZACION_DB_LF','ACTIVE');
INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor_status,source_revision,source_ref,synced_at)
VALUES('LF_JUDGE_UPDATER','CURRENT','gitblob:'||repeat('c',40),'github://cristhianlujan/claude-persona-lf-patch/skills/lf_judge_updater/SKILL.md',now()-interval '3 hours');
WITH x AS (SELECT jsonb_build_object('target','{"operation":"CREACION_PERFIL_LF","step":"evals_depth_validation","judge":"MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1"}'::jsonb,'status','CANDIDATE_READY_FOR_VERIFICATION','revision_sha256',repeat('d',64),'repair',jsonb_build_object('preimage_sha256',before_sha,'diff','fixture exact patch'),'binding_receipt',jsonb_build_object('scope','CANDIDATE_ONLY','parent_execution_id','PARENT','write_performed',false,'skill_source_revision','gitblob:'||repeat('c',40),'operation_revision',repeat('a',64))) o FROM public.fixture_hashes)
INSERT INTO public.lf_skill_invocation_v1(skill_run_id,skill_code,parent_execution_id,profile_code,status,output,evidence_ref,created_at)
SELECT 'RUN-FIXTURE','LF_JUDGE_UPDATER','PARENT','PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','COMPLETED',o,'SKILLRUN:RUN-FIXTURE:'||encode(extensions.digest(convert_to(o::text,'UTF8'),'sha256'),'hex'),now()-interval '2 hours' FROM x;
WITH x AS (SELECT jsonb_build_object('selection_evidence',jsonb_build_object('descriptor_revision','gitblob:'||repeat('c',40))) e)
INSERT INTO public.lf_profile_skill_selection_receipt_v1(skill_run_id,parent_execution_id,skill_code,profile_code,channel,selection_evidence,selection_sha256)
SELECT 'RUN-FIXTURE','PARENT','LF_JUDGE_UPDATER','PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','PROGRAMACION',e,encode(extensions.digest(convert_to(e::text,'UTF8'),'sha256'),'hex') FROM x;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,created_at)
VALUES('EXEC-DB-TRAIN-PR12-20261207100000-R123','ACTUALIZACION_DB_LF','MIGRATION','20261207100000_fixture','cristhianlujan/claude-persona-lf-patch','supabase/migrations/20261207100000_fixture.sql','IN_PROGRESS',jsonb_build_object('producer','lf-migration-merge-train','pr',12,'train_run_id','123','head_sha',repeat('e',40)),now()-interval '1 hour');
INSERT INTO public.lf_operation_steps(operation_code,step_order,step_id) VALUES('ACTUALIZACION_DB_LF',10,'preflight'),('ACTUALIZACION_DB_LF',20,'patch'),('ACTUALIZACION_DB_LF',30,'verify');
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,clean_result_value) SELECT operation_code,step_order,step_id,'PASS_CLEAN' FROM public.lf_operation_steps;
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload) VALUES('EXEC-DB-TRAIN-PR12-20261207100000-R123',10,'preflight','PASS_CLEAN',jsonb_build_object('exact_target',jsonb_build_object('target_path','supabase/migrations/20261207100000_fixture.sql','head_sha',repeat('e',40),'repository','cristhianlujan/claude-persona-lf-patch','pr',12,'source_sha256',repeat('f',64))));
INSERT INTO public.lf_operation_effect_guard VALUES('EXEC-DB-TRAIN-PR12-20261207100000-R123','MIGRATION:20261207100000',repeat('f',64),'RESERVED',null);
CREATE FUNCTION public.fixture_capture(p_phase text,p_diff text DEFAULT null) RETURNS jsonb LANGUAGE sql AS $stub$
 SELECT public.lf_j18_train_effect_capture_v1('PARENT','RUN-FIXTURE','EXEC-DB-TRAIN-PR12-20261207100000-R123',p_phase,after_sha,coalesce(p_diff,encode(extensions.digest(convert_to('fixture exact patch','UTF8'),'sha256'),'hex'))) FROM public.fixture_hashes
$stub$;
CREATE FUNCTION public.fixture_readback() RETURNS jsonb LANGUAGE sql AS $stub$ SELECT public.lf_j18_train_effect_readback_v1('PARENT','RUN-FIXTURE','EXEC-DB-TRAIN-PR12-20261207100000-R123') $stub$;
DO $test$ DECLARE r jsonb; BEGIN
 IF has_function_privilege('service_role','public.lf_j18_train_effect_capture_v1(text,text,text,text,text,text)','EXECUTE') THEN RAISE EXCEPTION 'CAPTURE_PRIVILEGE_LEAK';END IF;
 r:=public.fixture_readback();IF r->>'code' IS DISTINCT FROM 'J18_EFFECT_TRAIN_NOT_VERIFIED' THEN RAISE EXCEPTION 'MISSING_EFFECT_NOT_BLOCKED %',r;END IF;
 BEGIN PERFORM public.fixture_capture('BEFORE',repeat('0',64)); RAISE EXCEPTION 'EXPECTED_BINDING_REJECTION';EXCEPTION WHEN OTHERS THEN IF SQLERRM NOT LIKE 'J18_EFFECT_CAPTURE_BINDING_INVALID:%' THEN RAISE;END IF;END;
 UPDATE public.lf_operation_execution SET manifest=jsonb_set(manifest,'{router_profile_handoff,scope,target_hint}','"OTHER_JUDGE"') WHERE execution_id='PARENT';
 r:=public.fixture_readback();IF r->>'code' IS DISTINCT FROM 'J18_EFFECT_PARENT_SCOPE_INVALID' THEN RAISE EXCEPTION 'WRONG_SCOPE_NOT_BLOCKED %',r;END IF;
 UPDATE public.lf_operation_execution SET manifest=jsonb_set(manifest,'{router_profile_handoff,scope,target_hint}','"MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1"') WHERE execution_id='PARENT';
 RAISE NOTICE 'PASS J18_EFFECT_NEGATIVE_SCOPE_AND_DIFF';
 r:=public.fixture_capture('BEFORE');IF r->>'status' IS DISTINCT FROM 'BEFORE_CAPTURED' THEN RAISE EXCEPTION 'BEFORE_FAILED %',r;END IF;
 BEGIN PERFORM public.fixture_capture('AFTER');RAISE EXCEPTION 'EXPECTED_NO_EFFECT_REJECTION';EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'J18_EFFECT_CAPTURE_POSTIMAGE_DRIFT' THEN RAISE;END IF;END;
 RAISE NOTICE 'PASS J18_EFFECT_NO_CHANGE_REJECTED';
END $test$;
CREATE OR REPLACE FUNCTION public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT '{"fixture":"after"}'::jsonb $stub$;
DO $test$ DECLARE r jsonb;BEGIN
 r:=public.fixture_capture('AFTER');IF r->>'status' IS DISTINCT FROM 'EFFECT_CAPTURED' THEN RAISE EXCEPTION 'AFTER_FAILED %',r;END IF;
 r:=public.fixture_readback();IF r->>'code' IS DISTINCT FROM 'J18_EFFECT_TRAIN_NOT_VERIFIED' THEN RAISE EXCEPTION 'OPEN_TRAIN_ACCEPTED %',r;END IF;
 RAISE NOTICE 'PASS J18_EFFECT_OPEN_TRAIN_BLOCKED';
END $test$;
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status) VALUES('EXEC-DB-TRAIN-PR12-20261207100000-R123',20,'patch','PASS_CLEAN'),('EXEC-DB-TRAIN-PR12-20261207100000-R123',30,'verify','PASS_CLEAN');
UPDATE public.lf_operation_execution SET status='COMPLETED',manifest=manifest||jsonb_build_object('operation_closed',true,'closure_evidence',jsonb_build_object('parity','PASS','ledger',jsonb_build_object('version','20261207100000','name','fixture'),'merge_sha',repeat('1',40))) WHERE execution_id='EXEC-DB-TRAIN-PR12-20261207100000-R123';
UPDATE public.lf_operation_effect_guard SET state='SUCCEEDED',receipt='{"apply_receipt":{"status":"PASS","ledger_version":"20261207100000","ledger_name":"fixture"}}' WHERE execution_id='EXEC-DB-TRAIN-PR12-20261207100000-R123';
DO $test$ DECLARE r jsonb;BEGIN
 r:=public.fixture_readback();IF r->>'status' IS DISTINCT FROM 'EFFECT_READBACK_VERIFIED' OR r->'effect_verified' IS DISTINCT FROM 'true'::jsonb OR r->'semantic_certified' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'POSITIVE_FAILED %',r;END IF;
 RAISE NOTICE 'PASS J18_EFFECT_EXACT_READBACK';
 UPDATE public.lf_operation_execution_steps SET status='FAIL' WHERE execution_id='EXEC-DB-TRAIN-PR12-20261207100000-R123' AND step_id='verify';
 r:=public.fixture_readback();IF r->>'code' IS DISTINCT FROM 'J18_EFFECT_TRAIN_NOT_VERIFIED' THEN RAISE EXCEPTION 'INCOMPLETE_TRAIN_ACCEPTED %',r;END IF;
 UPDATE public.lf_operation_execution_steps SET status='PASS_CLEAN' WHERE execution_id='EXEC-DB-TRAIN-PR12-20261207100000-R123' AND step_id='verify';
 UPDATE public.lf_operation_effect_guard SET effect_request_sha256=repeat('0',64) WHERE execution_id='EXEC-DB-TRAIN-PR12-20261207100000-R123';
 r:=public.fixture_readback();IF r->>'code' IS DISTINCT FROM 'J18_EFFECT_TRAIN_PREFLIGHT_UNBOUND' THEN RAISE EXCEPTION 'WRONG_HASH_ACCEPTED %',r;END IF;
 UPDATE public.lf_operation_effect_guard SET effect_request_sha256=repeat('f',64) WHERE execution_id='EXEC-DB-TRAIN-PR12-20261207100000-R123';
 RAISE NOTICE 'PASS J18_EFFECT_RECEIPT_NEGATIVES';
END $test$;
CREATE OR REPLACE FUNCTION public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT '{"fixture":"drift"}'::jsonb $stub$;
DO $test$ DECLARE r jsonb;BEGIN
 r:=public.fixture_readback();IF r->>'code' IS DISTINCT FROM 'J18_EFFECT_CURRENT_READBACK_DRIFT' THEN RAISE EXCEPTION 'STALE_EFFECT_ACCEPTED %',r;END IF;
 RAISE NOTICE 'PASS J18_EFFECT_CURRENT_DRIFT';
END $test$;
\echo J18_EFFECT_BINDING_PG17_PASS
