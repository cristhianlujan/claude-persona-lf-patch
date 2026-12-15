-- Combined disposable carrier: registry lifecycle and Train fixture are loaded by
-- lf_evaluator_independent_revision_pg17.mjs. Only upstream context/cursor/judge
-- inputs below are synthetic. Producer and D03 bodies are loaded from migrations.
CREATE SCHEMA IF NOT EXISTS plataforma;
CREATE TABLE private.lf_lifecycle_stages_v1(stage text PRIMARY KEY,required_pins text[],allowed_status text[],effect_stage boolean);
INSERT INTO private.lf_lifecycle_stages_v1 VALUES('E1',ARRAY['OPERATION_REVISION','STEP_CONTRACT_SET'],ARRAY['IN_PROGRESS','COMPLETED'],false);
CREATE TABLE private.lf_execution_pins_v1(execution_id text,pin_kind text,pin_key text,pin_sha256 text,pin_payload jsonb,seq bigint);
CREATE TABLE private.lf_harness_dispatch_v1(execution_id text,status text,operation_code text,cursor_step text,lane text,claimed_by text,claimed_at timestamptz,created_at timestamptz,dispatch_id text);
CREATE TABLE private.lf_execution_transition_receipts_v1(execution_id text,step_id text,event text,receipt_sha256 text,decision_material jsonb,occurrence jsonb,stage_context_sha256 text,seq bigint,normative_status text);
CREATE TABLE private.lf_evidence_ledger_v1(receipt_id uuid,execution_id text,capability_code text,gate_code text,receipt_kind text,subject_type text,subject_ref text,subject_sha256 text,source_head_sha text,authority_ref text,resolver_id text,provider text,provider_ref text,verification_method text,verification_state text,verification_payload jsonb,receipt_payload jsonb,created_by_execution_id text,receipt_sha256 text,verified_at timestamptz);
CREATE TABLE private.lf_evidence_resolver_registry_v1(resolver_id text,active boolean,trust_level text,provider text,verification_method text);
CREATE TABLE plataforma.nucleo_hechos(codigo text PRIMARY KEY,tipo_dato text);
CREATE TABLE private.lf_fact_test_context(execution_id text PRIMARY KEY,context jsonb);
CREATE FUNCTION private.lf_sha256_jsonb_v1(jsonb) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT encode(sha256(convert_to($1::text,'UTF8')),'hex')$$;
CREATE FUNCTION private.lf_execution_pin_current_v1(p_execution_id text,p_kind text,p_key text DEFAULT NULL) RETURNS private.lf_execution_pins_v1 LANGUAGE sql STABLE AS $$SELECT p.* FROM private.lf_execution_pins_v1 p WHERE p.execution_id=p_execution_id AND p.pin_kind=p_kind AND (p_key IS NULL OR p.pin_key=p_key) ORDER BY p.seq DESC LIMIT 1$$;
CREATE FUNCTION public.lf_execution_continuation_decide_v1(text) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT jsonb_build_object('execution_id',$1,'decision','SAME_EXECUTION')$$;
CREATE FUNCTION private.lf_execution_cursor_v1(text) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT jsonb_build_object('required',1,'pending',CASE WHEN status='COMPLETED' THEN 0 ELSE 1 END,'next_step','init_execution') FROM public.lf_operation_execution WHERE execution_id=$1$$;
CREATE FUNCTION private.lf_execution_lane_v1(text) RETURNS text LANGUAGE sql STABLE AS $$SELECT 'GPT_NATIVE'::text$$;
CREATE FUNCTION private.lf_step_contract_set_v1(text) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT jsonb_build_object('init_execution',repeat('b',64))$$;
CREATE FUNCTION private.lf_effect_scope_v1(public.lf_operation_execution) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT '{}'::jsonb$$;
CREATE VIEW public.v_lf_operation_execution_judge AS SELECT execution_id,1::bigint required_steps,1::bigint required_steps_pass,0::bigint fail_count,0::bigint blocked_count,'PASS'::text judge_result FROM public.lf_operation_execution WHERE status='COMPLETED';
CREATE FUNCTION public.lf_execution_stage_context_v1(text,text,text) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT context FROM private.lf_fact_test_context WHERE execution_id=$1$$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,manifest,completed_at) VALUES
 ('fact-fixture-known','FACT_FIXTURE','COMPLETED','{"executor_mode":"GPT_NATIVE"}',clock_timestamp()),
 ('fact-fixture-unknown','FACT_FIXTURE','IN_PROGRESS','{"executor_mode":"GPT_NATIVE"}',NULL);
INSERT INTO private.lf_execution_pins_v1 SELECT e,'OPERATION_REVISION','FACT_FIXTURE',repeat('a',64),'{}'::jsonb,1 FROM unnest(ARRAY['fact-fixture-known','fact-fixture-unknown']) e;
INSERT INTO private.lf_execution_pins_v1 SELECT e,'STEP_CONTRACT_SET','FACT_FIXTURE',repeat('b',64),jsonb_build_object('steps',jsonb_build_object('init_execution',repeat('b',64))),2 FROM unnest(ARRAY['fact-fixture-known','fact-fixture-unknown']) e;
INSERT INTO private.lf_evidence_resolver_registry_v1 VALUES('FIXTURE_SUPABASE',true,'TRUSTED_PROVIDER_BOUND','SUPABASE','SUPABASE_SQL_READBACK_PLUS_DB_DIGEST');
INSERT INTO plataforma.nucleo_hechos VALUES('execution_pinned_required_contract_preserved','boolean');
