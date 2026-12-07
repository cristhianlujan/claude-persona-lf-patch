\set ON_ERROR_STOP on
-- SC16 disposable PG17: real acceptance function, fixture-only sources;
-- Router validation is stubbed only here; no real effect or invocation is claimed.
SELECT current_database()='lf_sc16_sandbox' AND current_setting('server_version_num')::int BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AND to_regclass('public.lf_operation_execution') IS NULL AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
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
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(p text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT '{"valid":true}'::jsonb $stub$;
CREATE FUNCTION public.lf_router_profile_execution_handoff_validate_v1(h jsonb,l text,p text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT jsonb_build_object('valid',coalesce(h->>'fixture_receipt'='VALID',false)) $stub$;
CREATE FUNCTION public.fixture_handler(p jsonb) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT '{}'::jsonb $stub$;
-- Current acceptance also references the unrelated J18 branch in its query plan.
-- These disposable signatures satisfy relation/regprocedure resolution only.
-- No J18 evidence or result is manufactured; SC16 never enters that branch.
CREATE TABLE public.lf_operation_effect_guard(execution_id text,state text,effect_request_sha256 text,receipt jsonb);
CREATE FUNCTION public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text) RETURNS jsonb LANGUAGE plpgsql AS $fixture$ BEGIN RAISE EXCEPTION 'SC16_UNEXPECTED_J18_RECORDER'; END $fixture$;
CREATE FUNCTION public.lf_operation_revision_sha256_v1(text) RETURNS text LANGUAGE plpgsql AS $fixture$ BEGIN RAISE EXCEPTION 'SC16_UNEXPECTED_J18_REVISION'; END $fixture$;
CREATE OR REPLACE FUNCTION public.lf_skill_creation_integral_acceptance_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; c public.lf_skill_catalog_v1%ROWTYPE; d public.lf_skill_selection_registry_v1%ROWTYPE;
 rb jsonb; cl jsonb; source_blob text; b text; businesses jsonb; proof jsonb:='[]'::jsonb; inv record; match_count int;
 effect_contract jsonb; effect_review jsonb; effect_sha text; intended text; expected_effect jsonb;
 parent_row public.lf_operation_execution%ROWTYPE; handoff jsonb; intake jsonb; design jsonb; judgment jsonb;
 enforce_effect_contract boolean:=false;
 consumer_train_effect boolean:=false;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id AND operation_code='CREACION_SKILL_LF' AND target_type='SKILL';
 IF NOT FOUND OR e.target_path !~ '^skills/[a-z0-9][a-z0-9_-]*/?$' THEN RETURN jsonb_build_object('valid',false,'code','A10_CANONICAL_PACKAGE_REQUIRED'); END IF;
 SELECT s.evidence_payload INTO rb FROM public.lf_operation_execution_steps s JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=e.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value WHERE s.execution_id=p_execution_id AND s.step_id='github_readback';
 IF jsonb_typeof(rb->'readback_files') IS DISTINCT FROM 'array' OR rb->>'sha_match_status' IS DISTINCT FROM 'PASS' THEN RETURN jsonb_build_object('valid',false,'code','A10_PUBLISHED_READBACK_REQUIRED'); END IF;
 SELECT count(*),min(x->>'file_sha') INTO match_count,source_blob FROM jsonb_array_elements(rb->'readback_files') x WHERE x->>'path'=rtrim(e.target_path,'/')||'/SKILL.md';
 IF match_count<>1 OR coalesce(source_blob,'') !~ '^[0-9a-f]{40}$' THEN RETURN jsonb_build_object('valid',false,'code','A10_EXACT_SKILL_SOURCE_REQUIRED'); END IF;
 SELECT * INTO c FROM public.lf_skill_catalog_v1 WHERE skill_code=e.target_code AND status='READY';
 IF NOT FOUND OR c.handler_fn IS NULL OR to_regprocedure('public.'||c.handler_fn||'(jsonb)') IS NULL THEN RETURN jsonb_build_object('valid',false,'code','A10_READY_CATALOG_HANDLER_REQUIRED'); END IF;
 SELECT * INTO d FROM public.lf_skill_selection_registry_v1 WHERE skill_code=e.target_code AND descriptor_status='CURRENT' AND descriptor->>'schema_version'='LF_SKILL_SELECTION_DESCRIPTOR_V1' AND source_revision='gitblob:'||source_blob AND source_ref='github://' || e.target_repo || '/' || rtrim(e.target_path,'/') || '/SKILL.md';
 IF NOT FOUND THEN RETURN jsonb_build_object('valid',false,'code','A10_CURRENT_EXACT_DESCRIPTOR_REQUIRED'); END IF;
 SELECT s.evidence_payload INTO cl FROM public.lf_operation_execution_steps s JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=e.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value WHERE s.execution_id=p_execution_id AND s.step_id='classification';
 businesses:=cl->'authorized_businesses';
 IF businesses IS NULL OR businesses NOT IN ('["LF"]'::jsonb,'["SALY"]'::jsonb,'["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb) THEN RETURN jsonb_build_object('valid',false,'code','A05_BUSINESS_SCOPE_REQUIRED'); END IF;
 -- Forward-only: the authoritative migration's registration time is frozen in this definition.
 -- Historical executions and already registered in-flight executions retain their contract.
 IF e.created_at IS NULL THEN RETURN jsonb_build_object('valid',false,'code','A08_CREATION_TIME_REQUIRED'); END IF;
 enforce_effect_contract:=e.created_at>='2026-12-07 08:05:07.925721+00'::timestamptz;
 IF enforce_effect_contract THEN
  SELECT * INTO parent_row FROM public.lf_operation_execution WHERE execution_id=e.manifest#>>'{profile_handoff,source_execution_id}'
    AND execution_id=e.created_by_execution_id AND operation_code='EJECUCION_PERFIL_LF' AND target_type='PERFIL';
  IF NOT FOUND THEN RETURN jsonb_build_object('valid',false,'code','A08_ORIGINAL_REQUEST_PARENT_REQUIRED'); END IF;
  handoff:=parent_row.manifest->'router_profile_handoff';
  IF e.request_sha256 IS DISTINCT FROM parent_row.request_sha256
   OR e.request_sha256 IS DISTINCT FROM handoff->>'request_sha256'
   OR coalesce(e.request_sha256,'') !~ '^[0-9a-f]{64}$'
   OR encode(extensions.digest(convert_to(coalesce(handoff->>'literal_request',''),'UTF8'),'sha256'),'hex') IS DISTINCT FROM e.request_sha256
   OR coalesce(parent_row.manifest->>'executor_mode','') NOT IN ('GPT_NATIVE','CLAUDE_NATIVE')
   OR public.lf_router_profile_execution_handoff_validate_v1(handoff,handoff->>'literal_request',parent_row.target_code)->'valid' IS DISTINCT FROM 'true'::jsonb
  THEN RETURN jsonb_build_object('valid',false,'code','A08_ORIGINAL_REQUEST_BINDING_INVALID'); END IF;
  SELECT s.evidence_payload INTO intake FROM public.lf_operation_execution_steps s JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=e.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value WHERE s.execution_id=p_execution_id AND s.step_id='intake';
  SELECT s.evidence_payload INTO design FROM public.lf_operation_execution_steps s JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=e.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value WHERE s.execution_id=p_execution_id AND s.step_id='canonical_design';
  SELECT s.evidence_payload INTO judgment FROM public.lf_operation_execution_steps s JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=e.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value WHERE s.execution_id=p_execution_id AND s.step_id='contract_judge';
  effect_contract:=intake->'terminal_effect_contract';
  intended:=effect_contract->>'intended_outcome';
  expected_effect:=effect_contract->'expected_effect';
  IF jsonb_typeof(effect_contract) IS DISTINCT FROM 'object'
   OR effect_contract->>'schema_version' IS DISTINCT FROM 'LF_SKILL_TERMINAL_EFFECT_CONTRACT_V1'
   OR effect_contract->>'request_sha256' IS DISTINCT FROM e.request_sha256
   OR effect_contract->>'target_code' IS DISTINCT FROM e.target_code
   OR effect_contract->>'target_path' IS DISTINCT FROM e.target_path
   OR effect_contract->'authorized_scope' IS DISTINCT FROM handoff->'scope'
   OR coalesce(intended,'') NOT IN ('INFORMATION_ONLY','CANDIDATE_DELIVERY','GOVERNED_EFFECT_REQUIRED')
   OR length(btrim(coalesce(effect_contract->>'rationale','')))<20
  THEN RETURN jsonb_build_object('valid',false,'code','A08_TERMINAL_EFFECT_CONTRACT_REQUIRED'); END IF;
  effect_sha:=encode(extensions.digest(convert_to(effect_contract::text,'UTF8'),'sha256'),'hex');
  effect_review:=judgment->'terminal_effect_review';
  IF cl->>'terminal_effect_contract_sha256' IS DISTINCT FROM effect_sha
   OR design->>'terminal_effect_contract_sha256' IS DISTINCT FROM effect_sha
   OR jsonb_typeof(effect_review) IS DISTINCT FROM 'object'
   OR effect_review->>'schema_version' IS DISTINCT FROM 'LF_SKILL_TERMINAL_EFFECT_REVIEW_V1'
   OR effect_review->>'request_sha256' IS DISTINCT FROM e.request_sha256
   OR effect_review->>'contract_sha256' IS DISTINCT FROM effect_sha
   OR effect_review->>'intended_outcome' IS DISTINCT FROM intended
   OR effect_review->>'reviewer_role' IS DISTINCT FROM 'NATIVE_CONTRACT_JUDGE'
   OR effect_review->>'verdict' IS DISTINCT FROM 'PASS'
   OR length(btrim(coalesce(effect_review->>'rationale','')))<20
  THEN RETURN jsonb_build_object('valid',false,'code','A08_TERMINAL_EFFECT_REVIEW_REQUIRED'); END IF;
  -- The native interpretation is reviewed in the existing contract-judge step.
  -- This server gate validates binding and evidence, not cognitive independence.
  IF intended='GOVERNED_EFFECT_REQUIRED' THEN
   IF jsonb_typeof(expected_effect) IS DISTINCT FROM 'object'
    OR nullif(btrim(coalesce(expected_effect->>'operation_code','')),'') IS NULL
    OR nullif(btrim(coalesce(expected_effect->>'target_type','')),'') IS NULL
    OR nullif(btrim(coalesce(expected_effect->>'target_code','')),'') IS NULL
    OR nullif(btrim(coalesce(expected_effect->>'target_path','')),'') IS NULL
   THEN RETURN jsonb_build_object('valid',false,'code','A08_EXACT_EFFECT_TARGET_REQUIRED'); END IF;
   -- The only currently implemented consumer-owned DB effect adapter is the LF J18 pilot.
   -- READ_ONLY describes the skill component, not the terminal outcome.
   consumer_train_effect:=coalesce(c.skill_code='LF_JUDGE_UPDATER' AND c.effect='READ_ONLY'
     AND c.required_operation='EJECUCION_PERFIL_LF' AND businesses='["LF"]'::jsonb
     AND expected_effect->>'operation_code'='ACTUALIZACION_DB_LF'
     AND expected_effect->>'target_type'='COMPONENTE'
     AND expected_effect->>'target_code'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1'
     AND expected_effect->>'target_path'='supabase://public/lf_record_creacion_perfil_step_v1',false);
   IF NOT consumer_train_effect AND (c.effect IS DISTINCT FROM 'WRITE_GOVERNED' OR c.required_operation IS DISTINCT FROM expected_effect->>'operation_code')
   THEN RETURN jsonb_build_object('valid',false,'code','A08_GOVERNED_EFFECT_ROUTE_REQUIRED'); END IF;
  ELSE
   IF expected_effect IS DISTINCT FROM 'null'::jsonb OR c.effect IS DISTINCT FROM 'READ_ONLY'
   THEN RETURN jsonb_build_object('valid',false,'code','A08_TERMINAL_EFFECT_MODE_MISMATCH'); END IF;
  END IF;
 END IF;
 FOR b IN SELECT jsonb_array_elements_text(businesses) LOOP
  IF NOT EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 p JOIN public.lf_profile_selection_registry_v1 pr USING(profile_code) JOIN public.lf_profile_selector_policy_v1 pp USING(profile_code)
     WHERE p.skill_code=e.target_code AND p.enabled AND p.owner_decision_required=false AND p.required_operation=c.required_operation AND c.effect=ANY(p.allowed_effects) AND pr.descriptor_status='CURRENT' AND p.channels&&pp.channels
     AND ((p.applicability_contract->>'selection_business'=b AND NOT (p.applicability_contract?'selection_businesses')) OR (NOT(p.applicability_contract?'selection_business') AND p.applicability_contract->'selection_businesses' IN ('["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb)))
     AND (c.effect<>'WRITE_GOVERNED' OR EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a WHERE a.profile_code=p.profile_code AND a.operation_code=c.required_operation AND a.status='ACTIVE')))
  THEN RETURN jsonb_build_object('valid',false,'code','A05_ENABLED_AUTHORIZED_CONSUMER_REQUIRED','business',b); END IF;
  SELECT i.skill_run_id,i.parent_execution_id,i.profile_code,i.child_execution_id INTO inv
   FROM public.lf_skill_invocation_v1 i
   JOIN public.lf_operation_execution par ON par.execution_id=i.parent_execution_id AND par.operation_code='EJECUCION_PERFIL_LF' AND par.target_code=i.profile_code
   JOIN public.lf_skill_selector_policy_v1 p ON p.skill_code=i.skill_code AND p.profile_code=i.profile_code AND p.enabled AND p.owner_decision_required=false AND p.required_operation=c.required_operation AND c.effect=ANY(p.allowed_effects) AND par.manifest#>>'{router_profile_handoff,channel}'=ANY(p.channels)
   JOIN public.lf_profile_selection_registry_v1 pr ON pr.profile_code=i.profile_code AND pr.descriptor_status='CURRENT'
   JOIN public.lf_profile_selector_policy_v1 pp ON pp.profile_code=i.profile_code AND par.manifest#>>'{router_profile_handoff,channel}'=ANY(pp.channels)
   WHERE i.skill_code=e.target_code AND i.status='COMPLETED' AND i.created_at>=d.synced_at AND i.created_at>=e.created_at
     AND par.manifest#>>'{router_profile_handoff,business}'=b AND jsonb_typeof(i.output)='object' AND i.output<>'{}'::jsonb AND coalesce(i.output->>'status','') NOT IN ('BLOCKED','FAILED','RUNTIME_REQUIRED','HUMAN_DECISION_REQUIRED')
     AND i.evidence_ref='SKILLRUN:'||i.skill_run_id||':'||encode(extensions.digest(convert_to(i.output::text,'UTF8'),'sha256'),'hex')
     AND ((p.applicability_contract->>'selection_business'=b AND NOT(p.applicability_contract?'selection_businesses')) OR (NOT(p.applicability_contract?'selection_business') AND p.applicability_contract->'selection_businesses' IN ('["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb)))
     AND (NOT consumer_train_effect OR (
       par.status='COMPLETED' AND EXISTS(
         SELECT 1 FROM public.lf_operation_execution_steps s
         CROSS JOIN LATERAL (SELECT s.evidence_payload#>'{trust_validation,details,j18_effect_readback}' r) proof_row
         JOIN public.lf_operation_execution tr ON tr.execution_id=proof_row.r->>'train_execution_id'
         WHERE s.execution_id=par.execution_id AND s.step_id='report_output' AND s.status='STEP_PASS_WITH_EVIDENCE'
         AND s.evidence_payload#>>'{trust_validation,code}'='PROFILE_EXECUTION_SERVER_VALIDATED_V2'
         AND s.evidence_payload#>>'{trust_validation,valid}'='true'
         AND proof_row.r->>'status'='EFFECT_READBACK_VERIFIED' AND proof_row.r->'effect_verified'='true'::jsonb
         AND proof_row.r->>'skill_run_id'=i.skill_run_id AND proof_row.r->>'parent_execution_id'=i.parent_execution_id
         AND proof_row.r->>'source_revision'=d.source_revision AND proof_row.r->>'invocation_evidence_ref'=i.evidence_ref
         AND tr.operation_code='ACTUALIZACION_DB_LF' AND tr.status='COMPLETED' AND tr.manifest->'operation_closed'='true'::jsonb
         AND tr.manifest#>>'{j18_effect_binding_v1,skill_run_id}'=i.skill_run_id
         AND tr.manifest#>>'{j18_effect_binding_v1,parent_execution_id}'=i.parent_execution_id
         AND tr.manifest#>>'{j18_effect_binding_v1,after_sha256}'=proof_row.r->>'after_sha256'
         AND proof_row.r->>'after_sha256'=encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure),'UTF8'),'sha256'),'hex')
         AND proof_row.r->>'after_operation_revision'=public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF')
         AND EXISTS(SELECT 1 FROM public.lf_operation_effect_guard g WHERE g.execution_id=tr.execution_id AND g.state='SUCCEEDED' AND g.effect_request_sha256=proof_row.r->>'migration_sha256' AND g.receipt#>>'{apply_receipt,status}'='PASS')
       )
       AND EXISTS(SELECT 1 FROM public.lf_operation_execution_steps sem WHERE sem.execution_id=par.execution_id AND sem.step_id='semantic_judge' AND sem.status='STEP_PASS_WITH_EVIDENCE')
     ))
     AND (
       (c.effect='READ_ONLY' AND i.child_execution_id IS NULL AND EXISTS(SELECT 1 FROM public.lf_profile_skill_selection_receipt_v1 sr WHERE sr.skill_run_id=i.skill_run_id AND sr.parent_execution_id=i.parent_execution_id AND sr.profile_code=i.profile_code AND sr.skill_code=i.skill_code AND sr.channel=par.manifest#>>'{router_profile_handoff,channel}' AND coalesce(sr.selection_evidence#>>'{selection_evidence,descriptor_revision}',sr.selection_evidence#>>'{selection_evidence,source_revision}')=d.source_revision AND sr.selection_sha256=encode(extensions.digest(convert_to(sr.selection_evidence::text,'UTF8'),'sha256'),'hex')))
       OR (c.effect='WRITE_GOVERNED' AND EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a WHERE a.profile_code=i.profile_code AND a.operation_code=c.required_operation AND a.status='ACTIVE')
         AND EXISTS(SELECT 1 FROM public.lf_operation_execution ch WHERE ch.execution_id=i.child_execution_id AND ch.operation_code=c.required_operation AND ch.created_by_execution_id=i.parent_execution_id AND ch.status='COMPLETED' AND ch.manifest#>>'{profile_handoff,skill_run_id}'=i.skill_run_id AND ch.manifest#>>'{profile_handoff,source_execution_id}'=i.parent_execution_id
           AND (NOT enforce_effect_contract OR (intended='GOVERNED_EFFECT_REQUIRED' AND ch.operation_code=expected_effect->>'operation_code' AND ch.target_type=expected_effect->>'target_type' AND ch.target_code=expected_effect->>'target_code' AND ch.target_path=expected_effect->>'target_path' AND ch.request_sha256=par.request_sha256))
           AND EXISTS(SELECT 1 FROM public.lf_operation_steps st WHERE st.operation_code=ch.operation_code AND st.active AND st.required)
           AND NOT EXISTS(SELECT 1 FROM public.lf_operation_steps st LEFT JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=st.operation_code AND j.step_id=st.step_id AND j.step_order=st.step_order AND j.status='ACTIVE_ENFORCEMENT' LEFT JOIN public.lf_operation_execution_steps es ON es.execution_id=ch.execution_id AND es.step_id=st.step_id AND es.step_order=st.step_order WHERE st.operation_code=ch.operation_code AND st.active AND st.required AND (j.clean_result_value IS NULL OR es.status IS DISTINCT FROM j.clean_result_value))))
     )
   ORDER BY i.created_at DESC,i.skill_run_id LIMIT 1;
   IF NOT FOUND THEN RETURN jsonb_build_object('valid',false,'code','A08_REAL_REVISION_BOUND_INVOCATION_REQUIRED','business',b);END IF;
   proof:=proof||jsonb_build_array(jsonb_build_object('business',b,'profile_code',inv.profile_code,'skill_run_id',inv.skill_run_id,'parent_execution_id',inv.parent_execution_id,'child_execution_id',inv.child_execution_id)||CASE WHEN consumer_train_effect THEN jsonb_build_object('consumer_effect_receipt',(SELECT s.evidence_payload#>'{trust_validation,details,j18_effect_readback}' FROM public.lf_operation_execution_steps s WHERE s.execution_id=inv.parent_execution_id AND s.step_id='report_output' AND s.status='STEP_PASS_WITH_EVIDENCE')) ELSE '{}'::jsonb END);
 END LOOP;
 RETURN jsonb_build_object('valid',true,'A05','PASS','A08','PASS','A10','PASS','source_revision',d.source_revision,'receipts',proof,'scope','THREE_POSITIVE_ACCEPTANCE_CRITERIA_ONLY') || CASE WHEN enforce_effect_contract THEN jsonb_build_object('terminal_effect_contract_sha256',effect_sha,'intended_outcome',intended) ELSE '{}'::jsonb END;
END
$function$
;

CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE SCHEMA lf_ops; CREATE SCHEMA saly;
CREATE TABLE lf_ops.pantallas(id integer PRIMARY KEY,codigo text,version text,activa boolean);
CREATE TABLE lf_ops.pantalla_artefactos(id bigint PRIMARY KEY,pantalla_id integer,artifact_type text,status text,is_current boolean,checksum_sha256 text,storage_metadata jsonb);
CREATE TABLE saly.proyecto(id bigint PRIMARY KEY,codigo text);
CREATE TABLE saly.creative_orders(id bigint PRIMARY KEY,project_id bigint);
CREATE TABLE saly.creative_render_copy_v1(order_id bigint PRIMARY KEY,copy jsonb);
CREATE TABLE saly.creative_renders_v1(id bigint PRIMARY KEY,order_id bigint,layout text,png_sha256 text,spec_sha256 text,width integer,height integer,render_receipt jsonb);
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,created_at)
VALUES('SC16-FIXTURE-CREATION','CREACION_SKILL_LF','SKILL','UI_VISIBLE_TEXT_CHECK','cristhianlujan/claude-persona-lf-patch','skills/ui_visible_text_check','IN_PROGRESS','2026-12-06 10:03:45+00');
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_id,step_order,clean_result_value)
VALUES('CREACION_SKILL_LF','github_readback',340,'STEP_CLEAN_PASS'),('CREACION_SKILL_LF','classification',100,'STEP_CLEAN_PASS');
INSERT INTO public.lf_operation_execution_steps(execution_id,step_id,step_order,status,evidence_payload) VALUES
('SC16-FIXTURE-CREATION','github_readback',340,'STEP_CLEAN_PASS','{"sha_match_status":"PASS","readback_files":[{"path":"skills/ui_visible_text_check/SKILL.md","file_sha":"b562db9dc27a4a710474b963b848ddac06d33c8d"}]}'),
('SC16-FIXTURE-CREATION','classification',100,'STEP_CLEAN_PASS','{"authorized_businesses":["LF","SALY"]}');
INSERT INTO public.lf_profile_selection_registry_v1(profile_code,descriptor_status) VALUES('PERFIL-UI-ARCHITECT','CURRENT');
INSERT INTO public.lf_profile_selector_policy_v1(profile_code,channels) VALUES('PERFIL-UI-ARCHITECT',ARRAY['PRODUCTO','PROGRAMACION']);
DO $$ BEGIN
 IF public.lf_skill_creation_integral_acceptance_v1('SC16-FIXTURE-CREATION')->>'code' IS DISTINCT FROM 'A10_READY_CATALOG_HANDLER_REQUIRED' THEN RAISE EXCEPTION 'SC16_PRE_A10'; END IF;
END $$;
\i :migration_path
DO $$ BEGIN
 IF public.lf_skill_creation_integral_acceptance_v1('SC16-FIXTURE-CREATION')->>'code' IS DISTINCT FROM 'A08_REAL_REVISION_BOUND_INVOCATION_REQUIRED' THEN
  RAISE EXCEPTION 'SC16_POST_A10: %',public.lf_skill_creation_integral_acceptance_v1('SC16-FIXTURE-CREATION'); END IF;
 RAISE NOTICE 'SC16_A10_ADVANCES_TO_A08';
END $$;
BEGIN;
INSERT INTO lf_ops.pantallas VALUES(1,'SCREEN','v1',true);
INSERT INTO saly.proyecto VALUES(1,'SALY-001');
INSERT INTO saly.creative_orders VALUES(1,1);
INSERT INTO saly.creative_render_copy_v1 VALUES(1,'{"title":"Confirmación"}');
DO $cases$
DECLARE b text; req text; r jsonb; spec jsonb; img jsonb; ocr jsonb; packet jsonb; locator text; v_ref text; rev text; source_id bigint; channel text;
BEGIN
 FOREACH b IN ARRAY ARRAY['LF','SALY'] LOOP
  channel:=CASE WHEN b='LF' THEN 'PRODUCTO' ELSE 'PROGRAMACION' END;
  req:='Verifica UI_TEXT_SOURCE='||b||':1:SCREEN:DEFAULT';
  INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest,request_sha256)
  VALUES('RUN-'||b,'EJECUCION_PERFIL_LF','PERFIL','PERFIL-UI-ARCHITECT','IN_PROGRESS',
   jsonb_build_object('router_profile_handoff',jsonb_build_object('business',b,'channel',channel,'profile_code','PERFIL-UI-ARCHITECT','operation_code','EJECUCION_PERFIL_LF','effect_authority',false,'literal_request',req),
   'skill_selection_readback','{"source":"OFFICIAL_SKILL_POLICY_CURRENT_RUN","selected_skill_codes":["UI_VISIBLE_TEXT_CHECK"]}'::jsonb),
   encode(extensions.digest(convert_to(req,'UTF8'),'sha256'),'hex'));
  spec:=jsonb_build_object('business',b,'screen','SCREEN','state','DEFAULT','current',true,'ref','fixture://spec','screen_version','v1','normalization','EXACT',
   'items','[{"id":"title","region":"title","text":"Confirmación","required":true}]'::jsonb);
  rev:=CASE WHEN b='LF' THEN encode(extensions.digest(convert_to(spec::text,'UTF8'),'sha256'),'hex') ELSE repeat('a',64) END;
  spec:=spec||jsonb_build_object('revision',rev);
  v_ref:=CASE WHEN b='LF' THEN 'supabase://lf_ops/pantalla_artefactos/1' ELSE 'supabase://saly/creative_renders_v1/1' END;
  img:=jsonb_build_object('business',b,'screen','SCREEN','state','DEFAULT','ref',v_ref,'sha256',repeat('b',64),'width',360,'height',800);
  ocr:=jsonb_build_object('business',b,'ref','fixture://ocr','method','existing-producer-fixture','image_sha256',repeat('b',64),'coverage','FULL','coverage_ref','fixture://coverage',
   'items','[{"id":"ocr1","region":"title","raw":"Confirmación","ref":"fixture://crop","bbox":[10,10,100,30],"certainty":"CONFIRMED"}]'::jsonb);
  packet:=jsonb_build_object('spec',spec,'image',img,'ocr',ocr,'copy_sha256',encode(extensions.digest(convert_to('{"title":"Confirmación"}'::jsonb::text,'UTF8'),'sha256'),'hex'));
  IF b='LF' THEN INSERT INTO lf_ops.pantalla_artefactos VALUES(1,1,'SCREENSHOT','VIGENTE',true,repeat('b',64),jsonb_build_object('visible_text_check',packet));
  ELSE INSERT INTO saly.creative_renders_v1 VALUES(1,1,'SCREEN',repeat('b',64),rev,360,800,jsonb_build_object('visible_text_check',packet)); END IF;
  r:=public.lf_skill_h_ui_visible_text_check_v1(jsonb_build_object('execution_id','RUN-'||b,'ocr','{"forged":true}'::jsonb));
  IF r->>'verdict' IS DISTINCT FROM 'PASS' OR r->>'status' IS DISTINCT FROM 'COMPLETED' THEN RAISE EXCEPTION 'SC16_PASS % %',b,r; END IF;
  RAISE NOTICE 'SC16_HANDLER_PASS %',b;
  packet:=jsonb_set(packet,'{ocr,items,0,raw}','"Confirmacion"');
  IF b='LF' THEN UPDATE lf_ops.pantalla_artefactos SET storage_metadata=jsonb_build_object('visible_text_check',packet) WHERE id=1;
  ELSE UPDATE saly.creative_renders_v1 SET render_receipt=jsonb_build_object('visible_text_check',packet) WHERE id=1; END IF;
  r:=public.lf_skill_h_ui_visible_text_check_v1(jsonb_build_object('execution_id','RUN-'||b));
  IF r->>'verdict' IS DISTINCT FROM 'FAIL' OR r->>'status' IS DISTINCT FROM 'COMPLETED' OR r#>>'{findings,0,kind}' IS DISTINCT FROM 'MISMATCH' THEN RAISE EXCEPTION 'SC16_FAIL % %',b,r; END IF;
  RAISE NOTICE 'SC16_HANDLER_FAIL %',b;
  packet:=jsonb_set(packet,'{ocr,items,0,certainty}','"UNCERTAIN"');
  IF b='LF' THEN UPDATE lf_ops.pantalla_artefactos SET storage_metadata=jsonb_build_object('visible_text_check',packet) WHERE id=1;
  ELSE UPDATE saly.creative_renders_v1 SET render_receipt=jsonb_build_object('visible_text_check',packet) WHERE id=1; END IF;
  r:=public.lf_skill_h_ui_visible_text_check_v1(jsonb_build_object('execution_id','RUN-'||b));
  IF r->>'verdict' IS DISTINCT FROM 'REVIEW' OR r->>'status' IS DISTINCT FROM 'COMPLETED' THEN RAISE EXCEPTION 'SC16_REVIEW % %',b,r; END IF;
  RAISE NOTICE 'SC16_HANDLER_REVIEW %',b;
  packet:=jsonb_set(packet,'{ocr,coverage}','"PARTIAL"');
  IF b='LF' THEN UPDATE lf_ops.pantalla_artefactos SET storage_metadata=jsonb_build_object('visible_text_check',packet) WHERE id=1;
  ELSE UPDATE saly.creative_renders_v1 SET render_receipt=jsonb_build_object('visible_text_check',packet) WHERE id=1; END IF;
  r:=public.lf_skill_h_ui_visible_text_check_v1(jsonb_build_object('execution_id','RUN-'||b,'ocr',ocr));
  IF r->>'status' IS DISTINCT FROM 'BLOCKED' OR r->>'blocking_code' IS DISTINCT FROM 'BLOCKED_OCR_EVIDENCE' THEN RAISE EXCEPTION 'SC16_BLOCK % %',b,r; END IF;
  RAISE NOTICE 'SC16_HANDLER_BLOCKED %',b;
 END LOOP;
 r:=public.lf_skill_h_ui_visible_text_check_v1('{"execution_id":"MISSING"}');
 IF r->>'blocking_code' IS DISTINCT FROM 'BLOCKED_SCOPE_OR_AUTHORITY' THEN RAISE EXCEPTION 'SC16_MISSING_PARENT'; END IF;
 IF EXISTS(SELECT 1 FROM public.lf_skill_invocation_v1) THEN RAISE EXCEPTION 'SC16_HANDLER_WRITES_RECEIPT'; END IF;
END $cases$;
ROLLBACK;
SELECT 'SC16_PG17_PASS' AS marker;
