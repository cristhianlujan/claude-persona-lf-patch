\set ON_ERROR_STOP on
-- Disposable PG17; real effect helper, synthetic authority/ledger and recorder.
-- No actual judge mutation or external invocation is represented by this fixture.
SELECT current_database()='lf_j18continue_sandbox' AND current_setting('server_version_num')::int BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AND to_regclass('public.lf_operation_execution') IS NULL AS safe_target \gset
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
CREATE SCHEMA private;
CREATE FUNCTION public.lf_profile_execution_trust_validation_v1(text,text,jsonb) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT '{"valid":true}'::jsonb $stub$;
CREATE FUNCTION public.lf_profile_execution_canonical_read_judge_v1(text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT '{}'::jsonb $stub$;
CREATE FUNCTION public.lf_profile_srcr_same_context_candidate_scope_v1(text) RETURNS boolean LANGUAGE sql AS $stub$ SELECT false $stub$;
CREATE FUNCTION public.lf_ig_step70_functional_train_auto_v1(text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT '{}'::jsonb $stub$;
CREATE FUNCTION public.lf_skill_child_caller_manifest_v1(text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT '{}'::jsonb $stub$;
CREATE FUNCTION public.lf_skill_rule_child_readback_v1(text,text,text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT '{}'::jsonb $stub$;
CREATE OR REPLACE FUNCTION public.lf_j18_effect_context_v1(p_parent text, p_run text, p_train text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE par public.lf_operation_execution%ROWTYPE; tr public.lf_operation_execution%ROWTYPE; i public.lf_skill_invocation_v1%ROWTYPE;
 target jsonb:='{"operation":"CREACION_PERFIL_LF","step":"evals_depth_validation","judge":"MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1"}'; pre jsonb; rev text;
BEGIN
 SELECT * INTO par FROM public.lf_operation_execution WHERE execution_id=p_parent AND operation_code='EJECUCION_PERFIL_LF' AND target_type='PERFIL' AND target_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND status IN ('IN_PROGRESS','COMPLETED');
 IF NOT FOUND OR par.manifest->'read_only' IS DISTINCT FROM 'true'::jsonb OR par.manifest->'no_write' IS DISTINCT FROM 'true'::jsonb OR par.manifest->'promotion_allowed' IS DISTINCT FROM 'false'::jsonb
 OR par.manifest#>>'{router_profile_handoff,business}' IS DISTINCT FROM 'LF'
 OR par.manifest#>>'{router_profile_handoff,channel}' IS DISTINCT FROM 'PROGRAMACION'
 OR par.manifest#>>'{router_profile_handoff,scope,target_type}' IS DISTINCT FROM 'COMPONENTE'
 OR par.manifest#>>'{router_profile_handoff,scope,target_hint}' IS DISTINCT FROM target->>'judge'
 OR par.request_sha256 IS DISTINCT FROM par.manifest#>>'{router_profile_handoff,request_sha256}'
 OR public.lf_router_profile_execution_handoff_validate_v1(par.manifest->'router_profile_handoff',par.manifest#>>'{router_profile_handoff,literal_request}',par.target_code)->'valid' IS DISTINCT FROM 'true'::jsonb
 THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_PARENT_SCOPE_INVALID'); END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a WHERE a.profile_code=par.target_code AND a.operation_code='ACTUALIZACION_DB_LF' AND a.status='ACTIVE')
 THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_CONSUMER_AUTHORITY_REQUIRED'); END IF;
 SELECT * INTO i FROM public.lf_skill_invocation_v1 WHERE skill_run_id=p_run AND parent_execution_id=p_parent AND profile_code=par.target_code AND skill_code='LF_JUDGE_UPDATER' AND status='COMPLETED' AND child_execution_id IS NULL;
 IF NOT FOUND OR i.output->'target' IS DISTINCT FROM target OR i.output->>'status' IS DISTINCT FROM 'CANDIDATE_READY_FOR_VERIFICATION'
 OR i.output#>>'{binding_receipt,scope}' IS DISTINCT FROM 'CANDIDATE_ONLY' OR i.output#>>'{binding_receipt,parent_execution_id}' IS DISTINCT FROM p_parent
 OR i.output#>'{binding_receipt,write_performed}' IS DISTINCT FROM 'false'::jsonb
 OR i.evidence_ref IS DISTINCT FROM 'SKILLRUN:'||p_run||':'||encode(extensions.digest(convert_to(i.output::text,'UTF8'),'sha256'),'hex')
 OR coalesce(i.output->>'revision_sha256','') !~ '^[0-9a-f]{64}$'
 OR coalesce(i.output#>>'{repair,preimage_sha256}','') !~ '^[0-9a-f]{64}$'
 OR nullif(btrim(coalesce(i.output#>>'{repair,diff}','')),'') IS NULL
 THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_INVOCATION_INVALID');END IF;
 rev:=i.output#>>'{binding_receipt,skill_source_revision}';
 IF NOT EXISTS(SELECT 1 FROM public.lf_skill_selection_registry_v1 d WHERE d.skill_code=i.skill_code AND d.descriptor_status='CURRENT' AND d.source_revision=rev AND d.source_ref='github://cristhianlujan/claude-persona-lf-patch/skills/lf_judge_updater/SKILL.md' AND i.created_at>=d.synced_at)
 OR NOT EXISTS(SELECT 1 FROM public.lf_profile_skill_selection_receipt_v1 s WHERE s.skill_run_id=p_run AND s.parent_execution_id=p_parent AND s.profile_code=i.profile_code AND s.skill_code=i.skill_code AND s.channel='PROGRAMACION' AND coalesce(s.selection_evidence#>>'{selection_evidence,descriptor_revision}',s.selection_evidence#>>'{selection_evidence,source_revision}')=rev AND s.selection_sha256=encode(extensions.digest(convert_to(s.selection_evidence::text,'UTF8'),'sha256'),'hex'))
 THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_SELECTION_OR_SOURCE_DRIFT');END IF;
 SELECT * INTO tr FROM public.lf_operation_execution WHERE execution_id=p_train AND operation_code='ACTUALIZACION_DB_LF' AND target_type='MIGRATION' AND status IN ('IN_PROGRESS','COMPLETED') AND target_repo='cristhianlujan/claude-persona-lf-patch' AND manifest->>'producer'='lf-migration-merge-train';
 IF NOT FOUND OR tr.target_code !~ '^[0-9]{14}_[a-z0-9_]+$' OR tr.target_path IS DISTINCT FROM 'supabase/migrations/'||tr.target_code||'.sql'
 OR tr.execution_id IS DISTINCT FROM concat('EXEC-DB-TRAIN-PR',tr.manifest->>'pr','-',left(tr.target_code,14),'-R',tr.manifest->>'train_run_id')
 OR tr.created_at<i.created_at
 THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_TRAIN_IDENTITY_INVALID');END IF;
 SELECT s.evidence_payload->'exact_target' INTO pre FROM public.lf_operation_execution_steps s
 JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=tr.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value
 WHERE s.execution_id=p_train AND s.step_id='preflight';
 IF pre->>'target_path' IS DISTINCT FROM tr.target_path OR pre->>'head_sha' IS DISTINCT FROM tr.manifest->>'head_sha'
 OR pre->>'repository' IS DISTINCT FROM tr.target_repo OR pre->>'pr' IS DISTINCT FROM tr.manifest->>'pr'
 OR coalesce(pre->>'source_sha256','') !~ '^[0-9a-f]{64}$'
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_effect_guard g WHERE g.execution_id=p_train AND g.effect_scope='MIGRATION:'||left(tr.target_code,14) AND g.effect_request_sha256=pre->>'source_sha256' AND g.state IN ('RESERVED','SUCCEEDED'))
 THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_TRAIN_PREFLIGHT_UNBOUND'); END IF;
 RETURN jsonb_build_object('valid',true,'parent_execution_id',p_parent,'skill_run_id',p_run,'train_execution_id',p_train,'request_sha256',par.request_sha256,'target',target,'source_revision',rev,'candidate_sha256',i.output->>'revision_sha256','invocation_evidence_ref',i.evidence_ref,'diff_sha256',encode(extensions.digest(convert_to(i.output#>>'{repair,diff}','UTF8'),'sha256'),'hex'),'preimage_sha256',i.output#>>'{repair,preimage_sha256}','operation_revision',i.output#>>'{binding_receipt,operation_revision}','migration_sha256',pre->>'source_sha256','migration_path',tr.target_path,'train_pr',tr.manifest->>'pr','train_head_sha',pre->>'head_sha');
END $function$
;
CREATE OR REPLACE FUNCTION public.lf_j18_train_effect_capture_v1(p_parent text, p_run text, p_train text, p_phase text, p_expected_postimage text, p_diff_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE b jsonb; prior jsonb; live_sha text; live_rev text; result jsonb; st text;
BEGIN
 IF p_phase NOT IN ('BEFORE','AFTER') OR coalesce(p_expected_postimage,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_diff_sha256,'') !~ '^[0-9a-f]{64}$'
 THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_INPUT_INVALID'; END IF;
 SELECT status,manifest->'j18_effect_binding_v1' INTO st,prior FROM public.lf_operation_execution WHERE execution_id=p_train FOR UPDATE;
 IF st IS DISTINCT FROM 'IN_PROGRESS' OR public.lf_router_downstream_authority_validate_v1(p_train)->'valid' IS DISTINCT FROM 'true'::jsonb
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=p_parent AND status='IN_PROGRESS')
 THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_AUTHORITY_INVALID';END IF;
 b:=public.lf_j18_effect_context_v1(p_parent,p_run,p_train);
 IF b->'valid' IS DISTINCT FROM 'true'::jsonb OR b->>'diff_sha256' IS DISTINCT FROM p_diff_sha256 OR b->>'preimage_sha256'=p_expected_postimage
 THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_BINDING_INVALID:%',b->>'code';END IF;
 live_sha:=encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure),'UTF8'),'sha256'),'hex');
 live_rev:=public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF');
 IF p_phase='BEFORE' THEN
  IF prior IS NOT NULL OR live_sha IS DISTINCT FROM b->>'preimage_sha256' OR live_rev IS DISTINCT FROM b->>'operation_revision'
  THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_PREIMAGE_DRIFT'; END IF;
  result:=b||jsonb_build_object('schema_version','LF_J18_TRAIN_EFFECT_BINDING_V1','status','BEFORE_CAPTURED','expected_postimage_sha256',p_expected_postimage,'before_sha256',live_sha);
 ELSE
  IF prior->>'status' IS DISTINCT FROM 'BEFORE_CAPTURED' OR prior->>'expected_postimage_sha256' IS DISTINCT FROM p_expected_postimage
  OR (prior-'schema_version'-'status'-'expected_postimage_sha256'-'before_sha256') IS DISTINCT FROM b
  OR live_sha IS DISTINCT FROM p_expected_postimage OR live_sha IS NOT DISTINCT FROM prior->>'before_sha256'
  THEN RAISE EXCEPTION 'J18_EFFECT_CAPTURE_POSTIMAGE_DRIFT'; END IF;
  result:=prior||jsonb_build_object('status','EFFECT_CAPTURED','after_sha256',live_sha,'after_operation_revision',live_rev,'semantic_certified',false);
 END IF;
 UPDATE public.lf_operation_execution SET manifest=manifest||jsonb_build_object('j18_effect_binding_v1',result) WHERE execution_id=p_train AND status='IN_PROGRESS';
 RETURN result;
END $function$
;
CREATE OR REPLACE FUNCTION public.lf_j18_train_effect_readback_v1(p_parent text, p_run text, p_train text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE b jsonb; tr public.lf_operation_execution%ROWTYPE; r jsonb; live_sha text; live_rev text;
BEGIN
 b:=public.lf_j18_effect_context_v1(p_parent,p_run,p_train);
 IF b->'valid' IS DISTINCT FROM 'true'::jsonb THEN RETURN b;END IF;
 SELECT * INTO tr FROM public.lf_operation_execution WHERE execution_id=p_train;
 r:=tr.manifest->'j18_effect_binding_v1';
 IF tr.status IS DISTINCT FROM 'COMPLETED' OR tr.manifest->'operation_closed' IS DISTINCT FROM 'true'::jsonb
 OR tr.manifest#>>'{closure_evidence,parity}' IS DISTINCT FROM 'PASS'
 OR tr.manifest#>>'{closure_evidence,ledger,version}' IS DISTINCT FROM left(tr.target_code,14)
 OR tr.manifest#>>'{closure_evidence,ledger,name}' IS DISTINCT FROM substr(tr.target_code,16)
 OR coalesce(tr.manifest#>>'{closure_evidence,merge_sha}','') !~ '^[0-9a-f]{40}$'
 OR r->>'schema_version' IS DISTINCT FROM 'LF_J18_TRAIN_EFFECT_BINDING_V1' OR r->>'status' IS DISTINCT FROM 'EFFECT_CAPTURED'
 OR (r-'schema_version'-'status'-'expected_postimage_sha256'-'before_sha256'-'after_sha256'-'after_operation_revision'-'semantic_certified') IS DISTINCT FROM b
 OR r->>'before_sha256' IS DISTINCT FROM b->>'preimage_sha256' OR r->>'after_sha256' IS DISTINCT FROM r->>'expected_postimage_sha256'
 OR r->>'after_sha256' IS NOT DISTINCT FROM r->>'before_sha256'
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_effect_guard g WHERE g.execution_id=p_train AND g.effect_scope='MIGRATION:'||left(tr.target_code,14) AND g.effect_request_sha256=b->>'migration_sha256' AND g.state='SUCCEEDED' AND g.receipt#>>'{apply_receipt,status}'='PASS' AND g.receipt#>>'{apply_receipt,ledger_version}'=left(tr.target_code,14) AND g.receipt#>>'{apply_receipt,ledger_name}'=substr(tr.target_code,16))
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_steps s WHERE s.operation_code=tr.operation_code AND s.active AND s.required)
 OR EXISTS(SELECT 1 FROM public.lf_operation_steps s LEFT JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=s.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' LEFT JOIN public.lf_operation_execution_steps es ON es.execution_id=p_train AND es.step_id=s.step_id AND es.step_order=s.step_order WHERE s.operation_code=tr.operation_code AND s.active AND s.required AND (j.clean_result_value IS NULL OR es.status IS DISTINCT FROM j.clean_result_value))
 THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_TRAIN_NOT_VERIFIED');END IF;
 live_sha:=encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure),'UTF8'),'sha256'),'hex');
 live_rev:=public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF');
 IF live_sha IS DISTINCT FROM r->>'after_sha256' OR live_rev IS DISTINCT FROM r->>'after_operation_revision' THEN RETURN jsonb_build_object('valid',false,'code','J18_EFFECT_CURRENT_READBACK_DRIFT');END IF;
 RETURN r||jsonb_build_object('status','EFFECT_READBACK_VERIFIED','effect_verified',true,'semantic_certified',false,'promotion_authorized',false,'scope','RECORDER_MUTATION_ONLY_NOT_QUALIFICATION_OR_NATIVE_CASE_CERTIFICATION');
END $function$
;
CREATE OR REPLACE FUNCTION public.lf_skill_invoke_v1(p_skill text, p_execution_id text, p_input jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
declare c record; par record; v_run text := 'RUN-'||upper(substr(md5(random()::text||clock_timestamp()::text),1,20)); v_in text; v_missing text[]; k text; v_out jsonb; v_code text; v_prof text; v_ev text; v_child text; v_status text; v_prior public.lf_skill_invocation_v1%ROWTYPE; v_prior_count integer; v_rule_receipt jsonb;
begin
  v_in := encode(extensions.digest(convert_to(coalesce(p_input,'{}'::jsonb)::text,'UTF8'),'sha256'),'hex');
  select * into par from public.lf_operation_execution e where e.execution_id=p_execution_id and e.operation_code='EJECUCION_PERFIL_LF' and e.status='IN_PROGRESS';
  v_prof := par.target_code;
  if not found then v_code:='PARENT_EXECUTION_NOT_ACTIVE';
  else
    select * into c from public.lf_skill_catalog_v1 s where s.skill_code=p_skill;
    if not found then v_code:='SKILL_NOT_FOUND';
    elsif c.status<>'READY' then v_code:='SKILL_NOT_READY';
    elsif not (
      (p_skill IN ('PROFILE_RUNTIME_TRANSITION','RULE_CREATE_APPLY','RULE_LINK_APPLY','RULE_UPDATE_APPLY','RULE_UPDATE_PROPOSE' )
       and not exists (select 1 from public.lf_skill_selector_policy_v1 p where p.skill_code=p_skill))
      or (
        not (coalesce(p_input,'{}'::jsonb) ? 'execution_id'
             and p_input->>'execution_id' is distinct from p_execution_id)
        and exists (
          select 1 from public.lf_skill_selector_policy_v1 p
          where p.skill_code=p_skill and p.profile_code=v_prof
            and p.required_operation=c.required_operation
            and p.enabled and p.owner_decision_required is false
            and par.manifest#>>'{router_profile_handoff,channel}'=any(p.channels)
            and c.effect=any(p.allowed_effects)
            and (
              (p_skill IN ('INPUT_GOVERNANCE_CONTEXT_PACK','PROFILE_UPDATE_APPLY','SCREEN_RULES_SNAPSHOT','SKILL_UPDATE_APPLY','PROFILE_RUNTIME_TRANSITION','RULE_CREATE_APPLY','RULE_LINK_APPLY','RULE_UPDATE_APPLY','RULE_UPDATE_PROPOSE' )
               and not (p.applicability_contract ?| array['selection_business','selection_businesses'])
               and not exists (select 1 from public.lf_skill_selector_policy_v1 sp where sp.skill_code=p_skill
                   and sp.applicability_contract ?| array['selection_business','selection_businesses']))
              or (
                exists (select 1 from public.lf_skill_selection_registry_v1 d where d.skill_code=p_skill
                  and d.descriptor_status='CURRENT' and nullif(d.source_revision,'') is not null
                  and d.descriptor->>'schema_version'='LF_SKILL_SELECTION_DESCRIPTOR_V1')
                and (
                  (p.applicability_contract ? 'selection_business'
                   and not (p.applicability_contract ? 'selection_businesses')
                   and p.applicability_contract->>'selection_business' in ('LF','SALY')
                   and par.manifest#>>'{router_profile_handoff,business}'=p.applicability_contract->>'selection_business')
                  or (not (p.applicability_contract ? 'selection_business')
                   and p.applicability_contract->'selection_businesses' in ('["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb)
                   and par.manifest#>>'{router_profile_handoff,business}' in ('LF','SALY'))
                )
              )
            )
        )
      )
    ) then v_code:='SKILL_BUSINESS_POLICY_NOT_AUTHORIZED';
    elsif c.effect='WRITE_GOVERNED' and not exists(select 1 from public.lf_profile_write_authority_v1 a where a.profile_code=v_prof and a.operation_code=c.required_operation and a.status='ACTIVE') then v_code:='SKILL_NOT_AUTHORIZED_FOR_PROFILE';
    else
      v_missing := array[]::text[];
      foreach k in array c.input_required loop if nullif(p_input->>k,'') is null then v_missing:=v_missing||k; end if; end loop;
      if array_length(v_missing,1) is not null then v_code:='SKILL_INPUT_INVALID';
      elsif not exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname=c.handler_fn) then v_code:='SKILL_HANDLER_MISSING';
      else
        -- One parent+skill+input may open only one invocation/child.
        -- Advisory transaction lock serializes two concurrent calls before the effect.
        perform pg_catalog.pg_advisory_xact_lock(
          pg_catalog.hashtextextended(p_execution_id||':'||p_skill||':'||v_in,0)
        );
        select count(*) into v_prior_count
          from public.lf_skill_invocation_v1 i
         where i.parent_execution_id=p_execution_id and i.skill_code=p_skill
           and i.input_sha256=v_in;
        if v_prior_count>1 then
          return jsonb_build_object('status','BLOCKED',
            'blocking_code','SKILL_REPLAY_AMBIGUOUS_HISTORY','replay',false,
            'next_action','RECONCILE_HISTORICAL_DUPLICATES_WITHOUT_DELETE');
        elsif v_prior_count=1 then
          select * into v_prior from public.lf_skill_invocation_v1 i
           where i.parent_execution_id=p_execution_id and i.skill_code=p_skill
             and i.input_sha256=v_in;
          if v_prior.profile_code is distinct from v_prof then
            return jsonb_build_object('status','BLOCKED',
              'blocking_code','SKILL_REPLAY_PROFILE_MISMATCH','replay',false);
          end if;
          if v_prior.child_execution_id is not null and
             not exists(
               select 1 from public.lf_operation_execution e
                where e.execution_id=v_prior.child_execution_id
                  and e.operation_code=c.required_operation
                  and e.created_by_execution_id=p_execution_id
             ) then
            return jsonb_build_object('status','BLOCKED',
              'blocking_code','SKILL_REPLAY_CHILD_BINDING_MISMATCH','replay',false);
          end if;
          IF p_skill='RULE_UPDATE_APPLY' AND v_prior.child_execution_id IS NOT NULL THEN
            v_rule_receipt:=public.lf_skill_rule_child_readback_v1(
              p_execution_id,v_prior.skill_run_id,v_prior.child_execution_id);
          ELSE
            v_rule_receipt:=NULL;
          END IF;
          return jsonb_build_object(
            'status',v_prior.status,
            'skill_run_id',v_prior.skill_run_id,
            'output',coalesce(v_prior.output,'{}'::jsonb),
            'evidence_ref',v_prior.evidence_ref,
            'child_execution_id',v_prior.child_execution_id,
            'blocking_code',v_prior.blocking_code,
            'replay',true,
            'effect_verified',coalesce(v_rule_receipt->>'status','')='APPLIED_VERIFIED',
            'child_receipt',v_rule_receipt,
            'next_action',case
              when v_rule_receipt->>'status'='APPLIED_VERIFIED' then 'CONTINUE_PROFILE'
              when v_prior.child_execution_id is not null then 'VERIFY_CHILD_OPERATION_BEFORE_PROFILE_CLOSE'
              when v_prior.status='COMPLETED' then 'CONTINUE_PROFILE'
              else 'FIX_REQUEST_AND_RETRY' end
          );
        end if;
        begin
          execute format('select public.%I($1)',c.handler_fn) into v_out using p_input;
        exception when others then
          v_code:='SKILL_HANDLER_ERROR';
        end;
      end if;
    end if;
  end if;
  -- A runtime request is NOT a completed invocation; retry from the same RUN.
  IF v_code IS NULL AND v_out->>'status' IN ('RUNTIME_REQUIRED','INPUT_GOVERNANCE_REQUIRED') THEN
    RETURN jsonb_build_object('status','RUNTIME_REQUIRED','skill_code',p_skill,
      'parent_execution_id',p_execution_id,'output',v_out,
      'runtime_request',v_out->'runtime_request',
      'next_action','DISPATCH_SELECTED_SKILL_RUNTIME_THROUGH_PROFILE');
  END IF;
  IF v_code IS NULL AND v_out->>'status' IN ('BLOCKED','FAILED','HUMAN_DECISION_REQUIRED') THEN
    v_ev:='SKILLRUN:'||v_run||':'||encode(extensions.digest(convert_to(v_out::text,'UTF8'),'sha256'),'hex');
    INSERT INTO public.lf_skill_invocation_v1(
      skill_run_id,skill_code,parent_execution_id,profile_code,status,
      blocking_code,input_sha256,output,evidence_ref
    ) VALUES(v_run,p_skill,p_execution_id,v_prof,'BLOCKED',
      coalesce(v_out->>'blocking_code','SKILL_RUNTIME_OR_EVIDENCE_BLOCKED'),
      v_in,v_out,v_ev);
    RETURN jsonb_build_object('status','BLOCKED','skill_run_id',v_run,
      'output',v_out,'evidence_ref',v_ev,'skill_code',p_skill,
      'blocking_code',coalesce(v_out->>'blocking_code','SKILL_BLOCKED_AS_FINDING'));
  END IF;
  if v_code is null and exists(select 1 from public.lf_skill_catalog_v1 s2 where s2.skill_code=p_skill and s2.effect='WRITE_GOVERNED') then
    v_child := 'EXEC-SKILL-'||substr(v_run,5,16);
    v_ev := 'SKILLRUN:'||v_run||':'||encode(extensions.digest(convert_to(v_out::text,'UTF8'),'sha256'),'hex');
    insert into public.lf_skill_invocation_v1(skill_run_id,skill_code,parent_execution_id,profile_code,status,input_sha256,output,evidence_ref,child_execution_id) values(v_run,p_skill,p_execution_id,v_prof,'COMPLETED',v_in,v_out,v_ev,v_child);
    begin
      if c.opener_fn is null then
      insert into public.lf_operation_execution(execution_id,operation_code,target_type,target_code,manifest,request_sha256,idempotency_key,created_by_execution_id)
      values(v_child,c.required_operation,coalesce(p_input->>'target_type','REGLA'),coalesce(p_input->>'target_code',p_input->>'regla_codigo'),
        jsonb_build_object('profile_handoff',jsonb_build_object('source_execution_id',p_execution_id,'skill_run_id',v_run,'analysis_snapshot_sha256',p_input->>'analysis_snapshot_sha256','via','SKILL_INVOKER')) || public.lf_skill_child_caller_manifest_v1(p_skill),
        par.request_sha256,'skill-child-v1:'||v_run,p_execution_id);
      else
        execute format('select public.%I($1,$2,$3,$4,$5)',c.opener_fn) using v_child,p_input,p_execution_id,v_run,par.request_sha256;
      end if;
    exception when others then
      v_code := coalesce(nullif(split_part(sqlerrm,':',1),''),'SKILL_CHILD_EXECUTION_BLOCKED');
      update public.lf_skill_invocation_v1 set status='BLOCKED', blocking_code=v_code, child_execution_id=null where skill_run_id=v_run;
      return jsonb_build_object('status','BLOCKED','skill_run_id',v_run,'output','{}'::jsonb,'evidence_ref',null,'blocking_code',v_code,'detail',left(sqlerrm,220),'next_action','FIX_REQUEST_AND_RETRY');
    end;
    IF p_skill='RULE_UPDATE_APPLY' THEN
      v_rule_receipt:=public.lf_skill_rule_child_readback_v1(p_execution_id,v_run,v_child);
    ELSE
      v_rule_receipt:=NULL;
    END IF;
    return jsonb_build_object('status','COMPLETED','skill_run_id',v_run,
      'output',v_out,'evidence_ref',v_ev,'child_execution_id',v_child,
      'effect_verified',coalesce(v_rule_receipt->>'status','')='APPLIED_VERIFIED',
      'child_receipt',v_rule_receipt,
      'next_action',case when v_rule_receipt->>'status'='APPLIED_VERIFIED'
        then 'CONTINUE_PROFILE' else 'VERIFY_CHILD_OPERATION_BEFORE_PROFILE_CLOSE' end);
  end if;
  if v_code is not null then
    v_status := case when v_code='SKILL_HANDLER_ERROR' then 'FAILED' else 'BLOCKED' end;
    insert into public.lf_skill_invocation_v1(skill_run_id,skill_code,parent_execution_id,profile_code,status,blocking_code,input_sha256) values(v_run,p_skill,p_execution_id,v_prof,v_status,v_code,v_in);
    return jsonb_build_object('status',v_status,'skill_run_id',v_run,'output','{}'::jsonb,'evidence_ref',null,'blocking_code',v_code,'missing_inputs',to_jsonb(v_missing),'next_action','FIX_REQUEST_AND_RETRY');
  end if;
  v_ev := 'SKILLRUN:'||v_run||':'||encode(extensions.digest(convert_to(v_out::text,'UTF8'),'sha256'),'hex');
  insert into public.lf_skill_invocation_v1(skill_run_id,skill_code,parent_execution_id,profile_code,status,input_sha256,output,evidence_ref) values(v_run,p_skill,p_execution_id,v_prof,'COMPLETED',v_in,v_out,v_ev);
  return jsonb_build_object('status','COMPLETED','skill_run_id',v_run,'output',v_out,'evidence_ref',v_ev,'next_action','CONTINUE_PROFILE');
end $function$
;
CREATE OR REPLACE FUNCTION public.lf_profile_execution_trust_validation_v2(p_execution_id text, p_step_id text, p_evidence_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions'
AS $function$
declare
  base jsonb;
  e public.lf_operation_execution%rowtype;
  input_step public.lf_operation_execution_steps%rowtype;
  execute_step public.lf_operation_execution_steps%rowtype;
  semantic_step public.lf_operation_execution_steps%rowtype;
  input_binding public.lf_operation_step_judge_bindings%rowtype;
  execute_binding public.lf_operation_step_judge_bindings%rowtype;
  semantic_binding public.lf_operation_step_judge_bindings%rowtype;
  packet jsonb;
  packet_body jsonb;
  expected_digest text;
  scope_digest text;
  candidate_digest text;
  semantic_result jsonb;
  canonical_read_judge jsonb;
  hard jsonb := '[]'::jsonb;
begin
  base:=public.lf_profile_execution_trust_validation_v1(
    p_execution_id,p_step_id,p_evidence_payload
  );
  if coalesce((base->>'valid')::boolean,false) is not true then
    return base;
  end if;

  select * into e
  from public.lf_operation_execution
  where execution_id=p_execution_id;
  if not found then
    return jsonb_build_object(
      'valid',false,'code','PROFILE_EXECUTION_V2_BINDING_INVALID',
      'details',jsonb_build_object('execution_id',p_execution_id),
      'server_assertions','[]'::jsonb,
      'server_hard_fails',jsonb_build_array('server_validation_failed')
    );
  end if;

  if p_step_id='input_validate' then
    packet:=p_evidence_payload->'scope_authority_packet';
    scope_digest:=p_evidence_payload->>'scope_authority_packet_sha256';
    if jsonb_typeof(packet)<>'object'
       or coalesce(packet->>'packet_version','')<>'LF_SCOPE_AUTHORITY_PACKET_V1'
       or packet->>'execution_id' is distinct from p_execution_id
       or packet->>'subject_ref' is distinct from
          'supabase://public.lf_operation_execution/'||p_execution_id||'#manifest'
       or packet->>'canonicalization_rule' is distinct from
          'POSTGRES_JSONB_TEXT_UTF8_SHA256_V1'
       or jsonb_typeof(packet->'authorized_requirements')<>'array'
       or jsonb_array_length(packet->'authorized_requirements')=0
       or jsonb_typeof(packet->'constraints')<>'array'
       or jsonb_typeof(packet->'forbidden_changes')<>'array'
       or coalesce(scope_digest,'') !~ '^sha256:[0-9a-f]{64}$'
    then
      hard:=hard||jsonb_build_array('scope_authority_packet_shape_invalid');
    else
      packet_body:=packet-'sha256';
      expected_digest:='sha256:'||
        encode(extensions.digest(convert_to(packet_body::text,'UTF8'),'sha256'),'hex');
      if scope_digest is distinct from expected_digest
         or packet->>'sha256' is distinct from expected_digest then
        hard:=hard||jsonb_build_array('scope_authority_packet_digest_mismatch');
      end if;
    end if;

  elsif p_step_id='semantic_judge' then
    select * into input_binding
    from public.lf_operation_step_judge_bindings
    where operation_code='EJECUCION_PERFIL_LF'
      and step_id='input_validate'
      and status='ACTIVE_ENFORCEMENT';
    select * into input_step
    from public.lf_operation_execution_steps
    where execution_id=p_execution_id and step_id='input_validate';

    select * into execute_binding
    from public.lf_operation_step_judge_bindings
    where operation_code='EJECUCION_PERFIL_LF'
      and step_id='execute_profile'
      and status='ACTIVE_ENFORCEMENT';
    select * into execute_step
    from public.lf_operation_execution_steps
    where execution_id=p_execution_id and step_id='execute_profile';

    if input_step.step_id is null
       or input_step.status<>input_binding.clean_result_value then
      hard:=hard||jsonb_build_array('input_validate_predecessor_not_clean');
    end if;
    if execute_step.step_id is null
       or execute_step.status<>execute_binding.clean_result_value then
      hard:=hard||jsonb_build_array('execute_profile_predecessor_not_clean');
    end if;

    scope_digest:=input_step.evidence_payload->>'scope_authority_packet_sha256';
    candidate_digest:=execute_step.evidence_payload->>'candidate_digest';
    semantic_result:=p_evidence_payload->'semantic_judge_result';
    canonical_read_judge:=public.lf_profile_execution_canonical_read_judge_v1(p_execution_id);

    if jsonb_typeof(semantic_result)<>'object'
       or semantic_result->>'status' is distinct from 'PASS'
       or semantic_result->>'validator_status' is distinct from 'PASS'
       or not (
         (
           semantic_result->>'verdict'='PASS_INDEPENDENT_SEMANTIC'
           and coalesce((semantic_result->>'producer_independence_proven')::boolean,false) is true
           and (
             coalesce((semantic_result->>'model_call_count')::integer,-1)=1
             or (
               coalesce((semantic_result->>'model_call_count')::integer,-1)=0
               and semantic_result->>'judge_mode'='DETERMINISTIC_CANONICAL_READ_V1'
               and canonical_read_judge->>'status'='PASS'
               and semantic_result is not distinct from canonical_read_judge
             )
           )
         )
         or (
           semantic_result->>'verdict'='PASS_REVIEWED_CURRENT_CONTEXT'
           and semantic_result->>'review_mode'='CURRENT_CONTEXT_REVIEW'
           and semantic_result->>'reviewer_is_producer'='true'
           and coalesce((semantic_result->>'producer_independence_proven')::boolean,true) is false
           and coalesce((semantic_result->>'model_call_count')::integer,-1)=0
           and (
             (
               coalesce((e.manifest->>'read_only')::boolean,false) is true
               and coalesce((e.manifest->>'no_write')::boolean,false) is true
             )
             or (
               e.target_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF'
               and public.lf_profile_srcr_same_context_candidate_scope_v1(p_execution_id)
             )
           )
           and semantic_result#>>'{judge_v3_evidence,verdict}'='PASS_REVIEWED_CURRENT_CONTEXT'
           and semantic_result#>>'{judge_v3_evidence,review_mode}'='CURRENT_CONTEXT_REVIEW'
           and semantic_result#>>'{judge_v3_evidence,reviewer_is_producer}'='true'
           and semantic_result#>>'{judge_v3_evidence,producer_independence_proven}'='false'
           and semantic_result#>>'{judge_v3_evidence,model_call_count}'='0'
           and semantic_result#>>'{judge_v3_evidence,router_direct_consistency}'='NOT_TESTED'
           and semantic_result#>>'{judge_v3_evidence,decision_checks,router_direct_consistency,result}'='not_applicable'
           and semantic_result#>>'{judge_v3_evidence,decision_checks,router_direct_consistency,applicability}'='ROUTER_ONLY'
           and semantic_result#>>'{judge_v3_evidence,counterfactual_result}'='PASS'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,context_resolution_valid,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,evidence_supported,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,decision_resolves_objective,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,authority_resolution_valid,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,constraints_preserved,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,claims_authorized,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,materiality_handled_correctly,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,tradeoff_defensible,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,acceptance_detects_wrong_implementation,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,handoff_implementation_ready,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,counterfactual_trajectory,result}'='true'
         )
         or (
           semantic_result->>'verdict'='PASS_TRAIN_EVIDENCE_AUTOMATICO'
           and semantic_result->>'review_mode'='TRAIN_EVIDENCE_AUTOMATICO'
           and semantic_result IS NOT DISTINCT FROM public.lf_ig_step70_functional_train_auto_v1(p_execution_id)
         )
       )
       or coalesce(candidate_digest,'') !~ '^sha256:[0-9a-f]{64}$'
       or coalesce(scope_digest,'') !~ '^sha256:[0-9a-f]{64}$'
       or 'sha256:'||coalesce(semantic_result->>'candidate_sha256','')
          is distinct from candidate_digest
       or 'sha256:'||coalesce(semantic_result->>'scope_packet_sha256','')
          is distinct from scope_digest
       or jsonb_typeof(semantic_result->'result')<>'object'
       or semantic_result#>>'{result,verdict}'
          is distinct from semantic_result->>'verdict'
       or semantic_result#>>'{result,candidate_sha256}'
          is distinct from semantic_result->>'candidate_sha256'
       or semantic_result#>>'{result,scope_packet_sha256}'
          is distinct from semantic_result->>'scope_packet_sha256'
       or jsonb_typeof(p_evidence_payload->'unsupported_claims')<>'array'
       or jsonb_array_length(p_evidence_payload->'unsupported_claims')<>0
       or jsonb_typeof(semantic_result#>'{result,unsupported_claims}')<>'array'
       or jsonb_array_length(semantic_result#>'{result,unsupported_claims}')<>0
       or jsonb_typeof(semantic_result#>'{result,blocking_codes}')<>'array'
       or jsonb_array_length(semantic_result#>'{result,blocking_codes}')<>0
    then
      hard:=hard||jsonb_build_array('semantic_judge_v2_not_pass');
    end if;

  elsif p_step_id='report_output' then
    select * into semantic_binding
    from public.lf_operation_step_judge_bindings
    where operation_code='EJECUCION_PERFIL_LF'
      and step_id='semantic_judge'
      and status='ACTIVE_ENFORCEMENT';
    select * into semantic_step
    from public.lf_operation_execution_steps
    where execution_id=p_execution_id and step_id='semantic_judge';

    if semantic_step.step_id is null
       or semantic_step.status<>semantic_binding.clean_result_value then
      hard:=hard||jsonb_build_array('semantic_judge_predecessor_not_clean');
    end if;

    if p_evidence_payload->>'result' is distinct from semantic_step.evidence_payload#>>'{semantic_judge_result,verdict}'
       or p_evidence_payload->>'profile_code' is distinct from e.target_code
       or p_evidence_payload->>'execution_id' is distinct from p_execution_id
       or coalesce((p_evidence_payload->>'no_write_performed')::boolean,false) is not true
       or p_evidence_payload->>'candidate_sha256'
          is distinct from semantic_step.evidence_payload#>>'{semantic_judge_result,candidate_sha256}'
       or p_evidence_payload->>'scope_packet_sha256'
          is distinct from semantic_step.evidence_payload#>>'{semantic_judge_result,scope_packet_sha256}'
    then
      hard:=hard||jsonb_build_array('report_output_semantic_binding_invalid');
    end if;
  end if;

  if jsonb_array_length(hard)>0 then
    return jsonb_build_object(
      'valid',false,
      'code','PROFILE_EXECUTION_SERVER_VALIDATION_V2_FAILED',
      'details',jsonb_build_object('step_id',p_step_id,'hard_fails',hard),
      'server_assertions','[]'::jsonb,
      'server_hard_fails',jsonb_build_array('server_validation_failed')
    );
  end if;

  return jsonb_build_object(
    'valid',true,
    'code','PROFILE_EXECUTION_SERVER_VALIDATED_V2',
    'details',jsonb_build_object('step_id',p_step_id,'execution_id',p_execution_id),
    'server_assertions',jsonb_build_array('server_validated'),
    'server_hard_fails','[]'::jsonb
  );
end
$function$
;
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
   IF c.effect IS DISTINCT FROM 'WRITE_GOVERNED' OR c.required_operation IS DISTINCT FROM expected_effect->>'operation_code'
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
   proof:=proof||jsonb_build_array(jsonb_build_object('business',b,'profile_code',inv.profile_code,'skill_run_id',inv.skill_run_id,'parent_execution_id',inv.parent_execution_id,'child_execution_id',inv.child_execution_id));
 END LOOP;
 RETURN jsonb_build_object('valid',true,'A05','PASS','A08','PASS','A10','PASS','source_revision',d.source_revision,'receipts',proof,'scope','THREE_POSITIVE_ACCEPTANCE_CRITERIA_ONLY') || CASE WHEN enforce_effect_contract THEN jsonb_build_object('terminal_effect_contract_sha256',effect_sha,'intended_outcome',intended) ELSE '{}'::jsonb END;
END
$function$
;
-- Restore live helper ACLs: pg_get_functiondef does not serialize privileges.
REVOKE ALL ON FUNCTION public.lf_j18_effect_context_v1(text,text,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.lf_j18_train_effect_capture_v1(text,text,text,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.lf_j18_train_effect_readback_v1(text,text,text) FROM PUBLIC,anon,authenticated,service_role;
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
CREATE OR REPLACE FUNCTION public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT '{"fixture":"after"}'::jsonb $stub$;
-- Existing trust function must reject missing/forged effect and accept exact server readback.
DO $test$ DECLARE r jsonb; payload jsonb; BEGIN
 r:=public.lf_profile_execution_trust_validation_v2('PARENT','execute_profile','{"profile_output":{}}');
 IF r->>'code' IS DISTINCT FROM 'J18_GOVERNED_EFFECT_PENDING' THEN RAISE EXCEPTION 'MISSING_EFFECT_NOT_BLOCKED %',r;END IF;
 payload:='{"profile_output":{"j18_governed_effect":{"skill_run_id":"RUN-FIXTURE","train_execution_id":"FAKE"}}}'::jsonb;
 r:=public.lf_profile_execution_trust_validation_v2('PARENT','execute_profile',payload);
 IF r->>'valid' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'FAKE_EFFECT_ACCEPTED %',r;END IF;
 payload:=jsonb_set(payload,'{profile_output,j18_governed_effect,train_execution_id}','"EXEC-DB-TRAIN-PR12-20261207100000-R123"');
 r:=public.lf_profile_execution_trust_validation_v2('PARENT','execute_profile',payload);
 IF r->>'valid' IS DISTINCT FROM 'true' OR r#>>'{details,j18_effect_readback,status}' IS DISTINCT FROM 'EFFECT_READBACK_VERIFIED' THEN RAISE EXCEPTION 'SERVER_EFFECT_NOT_BOUND %',r;END IF;
 RAISE NOTICE 'PASS CONTINUATION_SERVER_GATE';
END $test$;
-- Test actual invoker with a synthetic candidate-only handler; no claim of model invocation.
CREATE FUNCTION public.fixture_judge_handler(jsonb) RETURNS jsonb LANGUAGE sql AS $stub$ SELECT '{"status":"CANDIDATE_READY_FOR_VERIFICATION"}'::jsonb $stub$;
UPDATE public.lf_skill_selection_registry_v1 SET descriptor='{"schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1"}' WHERE skill_code='LF_JUDGE_UPDATER';
INSERT INTO public.lf_skill_catalog_v1(skill_code,status,effect,required_operation,handler_fn,input_required) VALUES('LF_JUDGE_UPDATER','READY','READ_ONLY','EJECUCION_PERFIL_LF','fixture_judge_handler',ARRAY['execution_id']);
INSERT INTO public.lf_skill_selector_policy_v1(profile_code,skill_code,required_operation,channels,allowed_effects,enabled,applicability_contract,owner_decision_required)
VALUES('PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','LF_JUDGE_UPDATER','EJECUCION_PERFIL_LF',ARRAY['PROGRAMACION'],ARRAY['READ_ONLY'],true,'{"selection_business":"LF"}',false);
DO $test$ DECLARE r jsonb; BEGIN
 r:=public.lf_skill_invoke_v1('LF_JUDGE_UPDATER','PARENT','{"execution_id":"PARENT"}');
 IF r->>'next_action' IS DISTINCT FROM 'CONTINUE_GOVERNED_DB_EFFECT_OR_VERIFY_TRAIN_BEFORE_PROFILE_CLOSE' OR r->'workflow_completed' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'INVOKER_CONTINUATION_FAILED %',r;END IF;
 r:=public.lf_skill_invoke_v1('LF_JUDGE_UPDATER','PARENT','{"execution_id":"PARENT"}');
 IF r->>'next_action' IS DISTINCT FROM 'CONTINUE_GOVERNED_DB_EFFECT_OR_VERIFY_TRAIN_BEFORE_PROFILE_CLOSE' OR r->'replay' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'REPLAY_CONTINUATION_FAILED %',r;END IF;
 RAISE NOTICE 'PASS CONTINUATION_INVOKER_AND_REPLAY';
END $test$;
-- Positive A08 integration needs the actual report trust evidence, not just a Train receipt.
-- Build a synthetic creation and genuine hash-bound synthetic intake contract.
INSERT INTO public.lf_profile_selection_registry_v1(profile_code,descriptor_status) VALUES('PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','CURRENT');
INSERT INTO public.lf_profile_selector_policy_v1(profile_code,channels) VALUES('PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF',ARRAY['PROGRAMACION']);
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,request_sha256,manifest,created_at)
VALUES('CREATOR-PARENT','EJECUCION_PERFIL_LF','PERFIL','PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','IN_PROGRESS',encode(extensions.digest(convert_to('fixture creates updater','UTF8'),'sha256'),'hex'),jsonb_build_object('executor_mode','GPT_NATIVE','router_profile_handoff',jsonb_build_object('fixture_receipt','VALID','literal_request','fixture creates updater','request_sha256',encode(extensions.digest(convert_to('fixture creates updater','UTF8'),'sha256'),'hex'),'scope','{"target_type":"SKILL","target_hint":"LF_JUDGE_UPDATER"}'::jsonb)),now()-interval '4 hours');
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,request_sha256,manifest,created_by_execution_id,created_at)
SELECT 'CREATION','CREACION_SKILL_LF','SKILL','LF_JUDGE_UPDATER','cristhianlujan/claude-persona-lf-patch','skills/lf_judge_updater','IN_PROGRESS',request_sha256,'{"profile_handoff":{"source_execution_id":"CREATOR-PARENT"}}','CREATOR-PARENT',now()-interval '5 hours' FROM public.lf_operation_execution WHERE execution_id='CREATOR-PARENT';
-- Force the fixture past the live A08 cutover without changing real source.
UPDATE public.lf_operation_execution SET created_at='2099-01-01'::timestamptz WHERE execution_id='CREATION';
UPDATE public.lf_skill_invocation_v1 SET created_at='2099-01-02'::timestamptz WHERE skill_run_id='RUN-FIXTURE';
UPDATE public.lf_operation_execution SET created_at='2099-01-03'::timestamptz WHERE execution_id='EXEC-DB-TRAIN-PR12-20261207100000-R123';
INSERT INTO public.lf_operation_steps(operation_code,step_order,step_id) VALUES('CREACION_SKILL_LF',80,'intake'),('CREACION_SKILL_LF',100,'classification'),('CREACION_SKILL_LF',150,'canonical_design'),('CREACION_SKILL_LF',340,'github_readback'),('CREACION_SKILL_LF',360,'contract_judge');
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,clean_result_value) SELECT operation_code,step_order,step_id,'STEP_CLEAN_PASS' FROM public.lf_operation_steps WHERE operation_code='CREACION_SKILL_LF';
DO $test$ DECLARE c jsonb; h text; rq text; scope jsonb; BEGIN
 SELECT request_sha256,manifest#>'{router_profile_handoff,scope}' INTO rq,scope FROM public.lf_operation_execution WHERE execution_id='CREATOR-PARENT';
 c:=jsonb_build_object('schema_version','LF_SKILL_TERMINAL_EFFECT_CONTRACT_V1','request_sha256',rq,'target_code','LF_JUDGE_UPDATER','target_path','skills/lf_judge_updater','authorized_scope',scope,'intended_outcome','GOVERNED_EFFECT_REQUIRED','rationale','Fixture requires exact effect from existing governed consumer.','expected_effect','{"operation_code":"ACTUALIZACION_DB_LF","target_type":"COMPONENTE","target_code":"MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","target_path":"supabase://public/lf_record_creacion_perfil_step_v1"}'::jsonb);
 h:=encode(extensions.digest(convert_to(c::text,'UTF8'),'sha256'),'hex');
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload)
 VALUES('CREATION',80,'intake','STEP_CLEAN_PASS',jsonb_build_object('terminal_effect_contract',c)),
 ('CREATION',100,'classification','STEP_CLEAN_PASS',jsonb_build_object('authorized_businesses','["LF"]'::jsonb,'terminal_effect_contract_sha256',h)),
 ('CREATION',150,'canonical_design','STEP_CLEAN_PASS',jsonb_build_object('terminal_effect_contract_sha256',h)),
 ('CREATION',340,'github_readback','STEP_CLEAN_PASS',jsonb_build_object('sha_match_status','PASS','readback_files',jsonb_build_array(jsonb_build_object('path','skills/lf_judge_updater/SKILL.md','file_sha',repeat('c',40))))),
 ('CREATION',360,'contract_judge','STEP_CLEAN_PASS',jsonb_build_object('terminal_effect_review',jsonb_build_object('schema_version','LF_SKILL_TERMINAL_EFFECT_REVIEW_V1','request_sha256',rq,'contract_sha256',h,'intended_outcome','GOVERNED_EFFECT_REQUIRED','reviewer_role','NATIVE_CONTRACT_JUDGE','verdict','PASS','rationale','Fixture confirms governed terminal effect required.')));
END $test$;
DO $test$ DECLARE r jsonb; receipt jsonb; BEGIN
 r:=public.lf_skill_creation_integral_acceptance_v1('CREATION');
 IF r->>'code' IS DISTINCT FROM 'A08_REAL_REVISION_BOUND_INVOCATION_REQUIRED' THEN RAISE EXCEPTION 'A08_PREMATURE_EFFECT_ACCEPTED %',r;END IF;
 receipt:=public.lf_profile_execution_trust_validation_v2('PARENT','execute_profile','{"profile_output":{"j18_governed_effect":{"skill_run_id":"RUN-FIXTURE","train_execution_id":"EXEC-DB-TRAIN-PR12-20261207100000-R123"}}}');
 IF receipt->>'valid' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'EFFECT_REBIND_FAILED %',receipt;END IF;
 -- Synthetic report/semantic ledger is not an actual native semantic verdict.
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload) VALUES('PARENT',70,'semantic_judge','STEP_PASS_WITH_EVIDENCE','{}'),('PARENT',80,'report_output','STEP_PASS_WITH_EVIDENCE',jsonb_build_object('trust_validation',receipt));
 UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id='PARENT';
 r:=public.lf_skill_creation_integral_acceptance_v1('CREATION');
 IF r->>'valid' IS DISTINCT FROM 'true' OR r#>>'{receipts,0,consumer_effect_receipt,status}' IS DISTINCT FROM 'EFFECT_READBACK_VERIFIED' THEN RAISE EXCEPTION 'A08_CONSUMER_EFFECT_REJECTED %',r;END IF;
 UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_set(evidence_payload,'{trust_validation,details,j18_effect_readback,skill_run_id}','"WRONG"') WHERE execution_id='PARENT' AND step_id='report_output';
 r:=public.lf_skill_creation_integral_acceptance_v1('CREATION');
 IF r->>'valid' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'A08_FORGED_LINK_ACCEPTED %',r;END IF;
 RAISE NOTICE 'PASS CONTINUATION_A08_CONSUMER_EFFECT';
END $test$;
\echo J18_CONTINUATION_A08_PG17_PASS
