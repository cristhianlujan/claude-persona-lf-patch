\set ON_ERROR_STOP on
-- Disposable PG17 projection. Actual function definitions, synthetic rows.
-- Router validation is stubbed ONLY in this fixture. No claim of actual invocation.
SELECT current_database()='lf_skillowner_sandbox' AND current_setting('server_version_num')::int BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AND to_regclass('public.lf_activos') IS NULL AS safe_target \gset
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
ALTER TABLE public.lf_activos ADD UNIQUE(codigo_activo);
ALTER TABLE public.lf_operation_execution ADD PRIMARY KEY(execution_id);
ALTER TABLE public.lf_operation_execution_steps ADD PRIMARY KEY(execution_id,step_id);
CREATE OR REPLACE FUNCTION public.lf_skill_creation_integral_acceptance_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; c public.lf_skill_catalog_v1%ROWTYPE; d public.lf_skill_selection_registry_v1%ROWTYPE;
 rb jsonb; cl jsonb; source_blob text; b text; businesses jsonb; proof jsonb:='[]'::jsonb; inv record; match_count int;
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
           AND EXISTS(SELECT 1 FROM public.lf_operation_steps st WHERE st.operation_code=ch.operation_code AND st.active AND st.required)
           AND NOT EXISTS(SELECT 1 FROM public.lf_operation_steps st LEFT JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=st.operation_code AND j.step_id=st.step_id AND j.step_order=st.step_order AND j.status='ACTIVE_ENFORCEMENT' LEFT JOIN public.lf_operation_execution_steps es ON es.execution_id=ch.execution_id AND es.step_id=st.step_id AND es.step_order=st.step_order WHERE st.operation_code=ch.operation_code AND st.active AND st.required AND (j.clean_result_value IS NULL OR es.status IS DISTINCT FROM j.clean_result_value))))
     )
   ORDER BY i.created_at DESC,i.skill_run_id LIMIT 1;
   IF NOT FOUND THEN RETURN jsonb_build_object('valid',false,'code','A08_REAL_REVISION_BOUND_INVOCATION_REQUIRED','business',b);END IF;
   proof:=proof||jsonb_build_array(jsonb_build_object('business',b,'profile_code',inv.profile_code,'skill_run_id',inv.skill_run_id,'parent_execution_id',inv.parent_execution_id,'child_execution_id',inv.child_execution_id));
 END LOOP;
 RETURN jsonb_build_object('valid',true,'A05','PASS','A08','PASS','A10','PASS','source_revision',d.source_revision,'receipts',proof,'scope','THREE_POSITIVE_ACCEPTANCE_CRITERIA_ONLY');
END
$function$

;
CREATE OR REPLACE FUNCTION public.lf_skill_o_skill_update_v1(p_child text, p_input jsonb, p_parent text, p_run text, p_request_sha text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  v_par public.lf_operation_execution%ROWTYPE;
  v_inv public.lf_skill_invocation_v1%ROWTYPE;
  v_asset public.lf_activos%ROWTYPE;
  v_step public.lf_operation_steps%ROWTYPE;
  v_binding public.lf_operation_step_judge_bindings%ROWTYPE;
  v_contract public.lf_operation_contracts%ROWTYPE;
  v_existing public.lf_operation_execution_steps%ROWTYPE;
  v_t jsonb;
  v_owner jsonb;
  v_c jsonb;
  v_g jsonb;
  v_r jsonb;
  v_res jsonb;
  v_ep jsonb;
  v_root text;
  v_canonical_root text;
  v_owner_execution text;
  v_hist_count integer;
  v_root_count integer;
  v_required_count integer;
  v_path text := btrim(coalesce(p_input->>'target_path',''));
  v_target text := upper(btrim(coalesce(p_input->>'target_code','')));
  v_repo constant text := 'cristhianlujan/claude-persona-lf-patch';
  v_op constant text := 'ACTUALIZACION_SKILL_LF';
BEGIN
  IF p_input IS NULL OR jsonb_typeof(p_input)<>'object'
     OR v_target !~ '^[A-Z][A-Z0-9_-]{3,159}$'
     OR v_path !~ '^skills/[a-z0-9_-]+(/[A-Za-z0-9_.-]+)+$'
     OR position('..' IN v_path)>0 OR position('//' IN v_path)>0
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_TARGET_INVALID'; END IF;
  -- Refuse any call that did not originate at the existing governed profile
  -- invoker. _trusted is replaced by Edge after OIDC and exact GitHub readback.
  v_t := p_input->'_trusted';
  IF jsonb_typeof(v_t) IS DISTINCT FROM 'object'
     OR coalesce(v_t->>'main_sha','') !~ '^[0-9a-f]{40}$'
     OR coalesce(v_t->>'target_blob_sha','') !~ '^[0-9a-f]{40}$'
     OR jsonb_typeof(v_t->'caller') IS DISTINCT FROM 'object'
     OR coalesce(v_t->'caller'->>'method','') <>
          'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
     OR coalesce(v_t->'caller'->>'repository','') <> v_repo
     OR coalesce(v_t->'caller'->>'run_id','') !~ '^[1-9][0-9]{4,19}$'
     OR coalesce(v_t->'caller'->>'workflow_sha','') !~ '^[0-9a-f]{40}$'
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_SERVER_TRUST_MISSING'; END IF;

  SELECT * INTO v_par
  FROM public.lf_operation_execution WHERE execution_id=p_parent
    AND operation_code='EJECUCION_PERFIL_LF' AND status='IN_PROGRESS'
    AND target_type='PERFIL' FOR UPDATE;
  IF NOT FOUND OR v_par.manifest->>'read_only' IS DISTINCT FROM 'true'
    OR v_par.manifest->>'no_write' IS DISTINCT FROM 'true'
    OR (CASE WHEN v_par.manifest ? 'promotion_allowed'
         THEN v_par.manifest->'promotion_allowed' IS DISTINCT FROM 'false'::jsonb
         ELSE v_par.manifest->>'no_promotion' IS DISTINCT FROM 'true'
       END)
    OR v_par.manifest->'router_profile_handoff'
       ->'router_authorization_receipt'->>'profile_execution_allowed'
       IS DISTINCT FROM 'true'
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_PARENT_NOT_AUTHORIZED'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1
    WHERE profile_code=v_par.target_code AND operation_code=v_op
      AND status='ACTIVE')
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_PROFILE_OPERATION_NOT_AUTHORIZED'; END IF;
  IF p_request_sha IS DISTINCT FROM v_par.request_sha256
    OR coalesce(p_run,'') !~ '^RUN-[A-Z0-9]{16,24}$'
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_REQUEST_OR_RUN_MISMATCH'; END IF;
  SELECT * INTO v_inv FROM public.lf_skill_invocation_v1
  WHERE skill_run_id=p_run AND skill_code='SKILL_UPDATE_APPLY'
    AND parent_execution_id=p_parent AND child_execution_id=p_child
    AND profile_code=v_par.target_code AND status='COMPLETED'
    AND input_sha256=encode(extensions.digest(convert_to(p_input::text,'UTF8'),'sha256'),'hex')
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_INVOCATION_UNBOUND'; END IF;

  SELECT * INTO v_asset FROM public.lf_activos
  WHERE codigo_activo=v_target AND tipo_activo='SKILL'
    AND archived_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_ASSET_NOT_CURRENT'; END IF;
  -- G1 owner: combine a canonical COMPLETED skill update (all active
  -- contract steps clean) with the README at the exact current GitHub main.
  -- No new owner registry; neither Drive history nor sandbox receipts authorize.
  v_owner := v_t->'github_owner';
  v_root := v_owner->>'root_path';
  IF jsonb_typeof(v_owner) IS DISTINCT FROM 'object'
    OR v_owner->>'asset_code' IS DISTINCT FROM v_target
    OR v_owner->>'main_sha' IS DISTINCT FROM v_t->>'main_sha'
    OR coalesce(v_owner->>'readme_blob_sha','') !~ '^[0-9a-f]{40}$'
    OR coalesce(v_root,'') !~ '^skills/[a-z0-9_-]+$'
    OR v_owner->>'readme_path' IS DISTINCT FROM v_root||'/README.md'
    OR v_path NOT LIKE v_root||'/%'
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_CURRENT_OWNER_PROOF_INVALID'; END IF;

  SELECT count(*) INTO v_required_count
    FROM public.lf_operation_step_contracts
    WHERE operation_code=v_op AND status='ACTIVE_ENFORCEMENT';
  IF v_required_count<>14
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_STEP_CONTRACT_DRIFT:%',v_required_count; END IF;

  WITH verified_owner AS (
    SELECT e.execution_id,e.target_path
    FROM public.lf_operation_execution e
    JOIN public.lf_operation_execution_steps sr
      ON sr.execution_id=e.execution_id AND sr.step_id='skill_resolve'
    WHERE e.operation_code=v_op AND e.target_type='SKILL'
      AND e.target_code=v_target AND e.status='COMPLETED'
      AND sr.status='STEP_PASS_WITH_EVIDENCE'
      AND sr.evidence_payload->>'codigo_activo'=v_target
      AND sr.evidence_payload->>'repo_path'=e.target_path
      AND sr.evidence_payload->>'exact_skill_resolved'='true'
      AND (SELECT count(*) FROM public.lf_operation_execution_steps x
           WHERE x.execution_id=e.execution_id)=v_required_count
      AND (SELECT count(*) FROM public.lf_operation_execution_steps x
           WHERE x.execution_id=e.execution_id
             AND x.status='STEP_PASS_WITH_EVIDENCE')=v_required_count
      AND NOT EXISTS (
        SELECT 1 FROM public.lf_operation_step_contracts c
        LEFT JOIN public.lf_operation_execution_steps x
          ON x.execution_id=e.execution_id AND x.step_id=c.step_id
             AND x.step_order=c.step_order
        WHERE c.operation_code=v_op AND c.status='ACTIVE_ENFORCEMENT'
          AND x.status IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE'
      )
  )
  SELECT count(*),count(DISTINCT target_path),
         min(target_path),min(execution_id)
  INTO v_hist_count,v_root_count,v_canonical_root,v_owner_execution
  FROM verified_owner;
  IF v_hist_count<1 OR v_root_count<>1 OR v_canonical_root IS DISTINCT FROM v_root
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_CANONICAL_OWNER_NOT_VERIFIED'; END IF;
  -- Explicitly re-derive ACT-0001 receipt for the REGISTERED OIDC caller;
  -- no Router execution or direct profile dispatch is introduced.
  v_c := public.lf_skill_child_caller_manifest_v1('SKILL_UPDATE_APPLY');
  IF v_c->>'governed_caller_method' IS DISTINCT FROM v_t->'caller'->>'method'
    OR v_c->>'caller_repository' IS DISTINCT FROM v_repo
    OR v_c->>'caller_workflow_ref' IS DISTINCT FROM v_t->'caller'->>'workflow_ref'
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_CALLER_BINDING_MISMATCH'; END IF;
  v_g:=public.lf_router_governed_caller_route_v1(
    jsonb_build_object(
      'method',v_c->>'governed_caller_method',
      'repository',v_c->>'caller_repository',
      'workflow_ref',v_c->>'caller_workflow_ref',
      'run_id',v_t->'caller'->>'run_id',
      'workflow_sha',v_t->'caller'->>'workflow_sha'),
    v_target,v_path);
  v_r:=v_g->'router_result';
  IF v_g->>'status' IS DISTINCT FROM 'ROUTER_REDERIVED'
    OR v_r->>'status' IS DISTINCT FROM 'READY_TO_EXECUTE'
    OR v_r->>'operation_code' IS DISTINCT FROM v_op
    OR v_r->>'action_code' IS DISTINCT FROM 'SKILL_UPDATE'
    OR v_g->>'semantic_receipt_sha256' !~ '^[0-9a-f]{64}$'
    OR v_g->>'downstream_execution_allowed' IS DISTINCT FROM 'false'
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_ROUTER_REDERIVATION_DENIED:%',
    coalesce(v_g->>'blocking_code',v_r->>'status','UNKNOWN'); END IF;

  SELECT * INTO v_contract FROM public.lf_operation_contracts
  WHERE operation_code=v_op AND status='ACTIVE_ENFORCEMENT';
  IF NOT FOUND OR (SELECT count(*) FROM public.lf_operation_contracts
    WHERE operation_code=v_op AND status='ACTIVE_ENFORCEMENT')<>1
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_CONTRACT_NOT_EXACT'; END IF;
  SELECT * INTO v_step FROM public.lf_operation_steps
  WHERE operation_code=v_op AND step_id='init_execution' AND active=true;
  SELECT * INTO v_binding FROM public.lf_operation_step_judge_bindings
  WHERE operation_code=v_op AND step_id='init_execution'
    AND step_order=v_step.step_order AND status='ACTIVE_ENFORCEMENT';
  IF v_step.step_id IS DISTINCT FROM 'init_execution'
     OR v_binding.clean_result_value IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE'
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_INIT_GATE_INVALID'; END IF;

  v_res:=public.fn_lf_operation_reserve_execution_v1(
    p_child,v_op,'SKILL',v_target,
    'skill-child-v1:'||p_run,p_request_sha,p_parent,v_repo,v_path,
    jsonb_build_object(
      'contract_code',v_contract.contract_code,
      'contract_sha',v_contract.contract_sha,
      'profile_handoff',jsonb_build_object(
        'source_execution_id',p_parent,'skill_run_id',p_run,'via','SKILL_INVOKER'),
      'router','ACT-0001',
      'router_semantic_receipt_sha256',v_g->>'semantic_receipt_sha256',
      'router_governed_caller_code',v_g->>'caller_code',
      'initial_main_revision',v_t->>'main_sha',
      'initial_target_blob_sha',v_t->>'target_blob_sha',
      'owner_provenance',jsonb_build_object(
        'canonical_execution_id',v_owner_execution,
        'canonical_root_path',v_root,
        'source','public.lf_operation_execution+GitHub_MAIN_README',
        'readme_blob_sha',v_owner->>'readme_blob_sha'),
      'github_write_executed',false,'runtime_write_executed',false,
      'production_authorized',false,'automatic_runtime_promotion',false,
      'target_root_path',v_root) || v_c
  );
  IF v_res->>'execution_id' IS DISTINCT FROM p_child
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_RESERVATION_MISMATCH'; END IF;
  IF v_res->>'result'='REPLAY_EXISTING_EXECUTION' THEN
    SELECT * INTO v_existing FROM public.lf_operation_execution_steps
    WHERE execution_id=p_child AND step_id='init_execution'
      AND status=v_binding.clean_result_value;
    IF NOT FOUND THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_REPLAY_NOT_CLEAN'; END IF;
    RETURN v_res||jsonb_build_object('init_step','ALREADY_RECORDED_IDEMPOTENT','next_step','router');
  END IF;
  IF v_res->>'result' IS DISTINCT FROM 'RESERVED_NEW_EXECUTION'
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_RESERVATION_NOT_NEW'; END IF;

  v_ep:=jsonb_build_object(
    'execution_id_created',p_child,
    'execution_row_created',true,
    'target_code',v_target,'target_path',v_path,
    'operation_code',v_op,'target_type','SKILL',
    'source_revision',v_t->>'main_sha',
    'asset_owner_binding',v_asset.codigo_activo,
    'verified_owner_execution_id',v_owner_execution,
    'owner_readme_blob_sha',v_owner->>'readme_blob_sha',
    'router_semantic_receipt_sha256',v_g->>'semantic_receipt_sha256',
    'assertions_checked',jsonb_build_array('execution_row_created',
      'asset_current_owner_verified','router_rederived','parent_operation_active'),
    'hard_fails_checked','[]'::jsonb,
    'blocking_codes','[]'::jsonb,
    'step_result',v_binding.clean_result_value,
    'mini_judge_code',v_binding.judge_code,
    'mini_judge_result',v_binding.clean_result_value,
    'recorded_by_rpc','lf_skill_o_skill_update_v1');
  INSERT INTO public.lf_operation_execution_steps(
      execution_id,step_order,step_id,status,evidence_ref,
      evidence_payload,notes,created_by_execution_id)
  VALUES(p_child,v_step.step_order,'init_execution',v_binding.clean_result_value,
      'supabase://public/lf_operation_execution/'||p_child,
      v_ep,'Governed skill update init: no GitHub or product write',p_parent);
  SELECT * INTO v_existing FROM public.lf_operation_execution_steps
  WHERE execution_id=p_child AND step_id='init_execution'
    AND status=v_binding.clean_result_value;
  IF NOT FOUND THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_INIT_READBACK_FAILED'; END IF;
  RETURN v_res||jsonb_build_object('init_step','RECORDED','next_step','router',
    'no_write_performed',true,'source_revision',v_t->>'main_sha');
END
$function$

;
CREATE OR REPLACE FUNCTION public.lf_skill_update_child_step_v1(p_parent text, p_child text, p_step text, p_evidence_ref text, p_evidence jsonb, p_server_context jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  v_child public.lf_operation_execution%ROWTYPE;
  v_parent public.lf_operation_execution%ROWTYPE;
  v_step public.lf_operation_steps%ROWTYPE;
  v_binding public.lf_operation_step_judge_bindings%ROWTYPE;
  v_catalog public.lf_skill_catalog_v1%ROWTYPE;
  v_inv public.lf_skill_invocation_v1%ROWTYPE;
  v_caller public.lf_router_governed_callers%ROWTYPE;
  v_manifest jsonb;
  v_current text;
  v_blob text;
  v_owner jsonb;
  v_expected_plan_sha text;
  v_write_plan jsonb;
  v_failure text;
  v_result jsonb;
  v_source jsonb;
BEGIN
  IF coalesce(p_parent,'') !~ '^EXEC-PROFILE-GATE2-[A-Za-z0-9]{8,64}$'
    OR coalesce(p_child,'') !~ '^EXEC-SKILL-[A-Za-z0-9]{12,40}$'
    OR p_step NOT IN ('router','skill_resolve','baseline_read','change_scope',
                      'regression_plan','pre_write_execution_binding_gate')
    OR nullif(btrim(coalesce(p_evidence_ref,'')),'') IS NULL
    OR length(p_evidence_ref)>1500
    OR jsonb_typeof(p_evidence) IS DISTINCT FROM 'object'
    OR length(p_evidence::text)>44000
    OR jsonb_typeof(p_server_context) IS DISTINCT FROM 'object'
  THEN
    RETURN jsonb_build_object('outcome','BLOCKED',
      'code','SKILL_UPDATE_STEP_REQUEST_INVALID','durable',false);
  END IF;
  IF p_evidence ?| array['server_assertions','server_hard_fails',
     'trust_validation','derived_result','derived_by_judge'] THEN
    RETURN jsonb_build_object('outcome','BLOCKED',
      'code','SKILL_UPDATE_CALLER_JUDGE_FIELDS_FORBIDDEN','durable',false);
  END IF;

  SELECT * INTO v_parent FROM public.lf_operation_execution
    WHERE execution_id=p_parent AND operation_code='EJECUCION_PERFIL_LF'
      AND target_type='PERFIL' AND status='IN_PROGRESS';
  SELECT * INTO v_child FROM public.lf_operation_execution
    WHERE execution_id=p_child AND operation_code='ACTUALIZACION_SKILL_LF'
      AND target_type='SKILL' AND target_code='ACT-0045'
      AND status='IN_PROGRESS' AND created_by_execution_id=p_parent
    FOR UPDATE;
  IF v_parent.execution_id IS NULL OR v_child.execution_id IS NULL
     OR v_child.request_sha256 IS DISTINCT FROM v_parent.request_sha256
     OR v_parent.manifest->>'read_only' IS DISTINCT FROM 'true'
     OR v_parent.manifest->>'no_write' IS DISTINCT FROM 'true'
     OR NOT (((v_parent.manifest ? 'promotion_allowed') AND (v_parent.manifest->'promotion_allowed' = 'false'::jsonb) IS TRUE) OR (NOT (v_parent.manifest ? 'promotion_allowed') AND (v_parent.manifest->>'no_promotion' = 'true') IS TRUE))
     OR v_parent.manifest#>>'{router_profile_handoff,router_authorization_receipt,profile_execution_allowed}'
        IS DISTINCT FROM 'true'
     OR v_child.manifest#>>'{profile_handoff,source_execution_id}' IS DISTINCT FROM p_parent
     OR v_child.manifest->>'router_governed_caller_code' IS DISTINCT FROM 'CALLER-GHA-NATIVE-SKILL-UPDATE-V1'
     OR v_child.target_repo IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch'
     OR v_child.target_path NOT LIKE 'skills/profile_creator/%'
  THEN
    RETURN jsonb_build_object('outcome','BLOCKED',
      'code','SKILL_UPDATE_STEP_PARENT_CHILD_BINDING_INVALID','durable',false);
  END IF;
  SELECT * INTO v_catalog FROM public.lf_skill_catalog_v1
    WHERE skill_code='SKILL_UPDATE_APPLY' AND status='READY'
      AND required_operation='ACTUALIZACION_SKILL_LF'
      AND effect='WRITE_GOVERNED';
  SELECT * INTO v_caller FROM public.lf_router_governed_callers
    WHERE caller_code='CALLER-GHA-NATIVE-SKILL-UPDATE-V1'
      AND operation_code='ACTUALIZACION_SKILL_LF'
      AND status='ACTIVE';
  SELECT * INTO v_inv FROM public.lf_skill_invocation_v1
    WHERE parent_execution_id=p_parent AND child_execution_id=p_child
      AND skill_code='SKILL_UPDATE_APPLY' AND status='COMPLETED';
  IF v_catalog.skill_code IS NULL OR v_caller.caller_code IS NULL
    OR v_inv.skill_run_id IS NULL OR v_inv.profile_code IS DISTINCT FROM v_parent.target_code
    OR v_child.manifest#>>'{profile_handoff,skill_run_id}' IS DISTINCT FROM v_inv.skill_run_id
    OR NOT EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1
      WHERE profile_code=v_parent.target_code AND operation_code='ACTUALIZACION_SKILL_LF'
        AND status='ACTIVE')
  THEN
    RETURN jsonb_build_object('outcome','BLOCKED',
      'code','SKILL_UPDATE_STEP_INVOCATION_AUTHORITY_INVALID','durable',false);
  END IF;

  -- This envelope exists ONLY because the exact GitHub Actions OIDC workload
  -- authenticated at the EXISTING Edge, and that Edge independently fetched
  -- github/heads/main, target blob and current README. The request's _trusted
  -- field is always discarded by the transport.
  v_current:=p_server_context->>'main_sha';
  v_blob:=p_server_context->>'target_blob_sha';
  v_owner:=p_server_context->'github_owner';
  IF coalesce(v_current,'') !~ '^[0-9a-f]{40}$'
     OR coalesce(v_blob,'') !~ '^[0-9a-f]{40}$'
     OR v_blob IS DISTINCT FROM v_child.manifest->>'initial_target_blob_sha'
     OR coalesce(v_owner->>'readme_blob_sha','') IS DISTINCT FROM
           v_child.manifest#>>'{owner_provenance,readme_blob_sha}'
     OR v_owner->>'root_path' IS DISTINCT FROM
           v_child.manifest#>>'{owner_provenance,canonical_root_path}'
     OR v_owner->>'asset_code' IS DISTINCT FROM v_child.target_code
     OR v_owner->>'main_sha' IS DISTINCT FROM v_current
     OR p_server_context#>>'{caller,method}' IS DISTINCT FROM v_caller.caller_method
     OR p_server_context#>>'{caller,repository}' IS DISTINCT FROM v_caller.repository
     OR p_server_context#>>'{caller,workflow_ref}' IS DISTINCT FROM v_caller.workflow_ref
     OR coalesce(p_server_context#>>'{caller,workflow_sha}','') !~ '^[0-9a-f]{40}$'
     OR coalesce(p_server_context#>>'{caller,run_id}','') !~ '^[1-9][0-9]{4,19}$'
  THEN
    RETURN jsonb_build_object('outcome','BLOCKED',
      'code','SKILL_UPDATE_STEP_SERVER_CONTEXT_OR_DRIFT_INVALID','durable',false);
  END IF;

  SELECT * INTO v_step FROM public.lf_operation_steps
    WHERE operation_code='ACTUALIZACION_SKILL_LF'
      AND step_id=p_step AND active IS TRUE;
  SELECT * INTO v_binding FROM public.lf_operation_step_judge_bindings
    WHERE operation_code='ACTUALIZACION_SKILL_LF'
      AND step_id=p_step AND step_order=v_step.step_order
      AND status='ACTIVE_ENFORCEMENT';
  IF v_step.step_id IS NULL OR v_binding.step_id IS NULL
    OR NOT EXISTS(SELECT 1 FROM public.lf_operation_step_contracts c
      WHERE c.operation_code='ACTUALIZACION_SKILL_LF' AND c.step_id=p_step
        AND c.step_order=v_step.step_order AND c.status='ACTIVE_ENFORCEMENT')
  THEN
    RETURN jsonb_build_object('outcome','BLOCKED',
      'code','SKILL_UPDATE_STEP_ACTIVE_CONTRACT_MISSING','durable',false);
  END IF;
  IF jsonb_typeof(p_evidence->'blocking_codes') IS DISTINCT FROM 'array'
    OR jsonb_array_length(p_evidence->'blocking_codes') <> 0 THEN
    RETURN jsonb_build_object('outcome','BLOCKED',
      'code','SKILL_UPDATE_STEP_BLOCKING_CODES_NOT_CLEAN','durable',false);
  END IF;
  -- The first 6 steps are a bounded specification/pre-write gate.
  -- Check material evidence, not just the presence of a key or caller PASS.
  IF p_step='router' THEN
    IF p_evidence->>'action' IS DISTINCT FROM 'SKILL_UPDATE'
      OR p_evidence->>'router_read' IS DISTINCT FROM
        v_child.manifest->>'router_semantic_receipt_sha256'
    THEN v_failure:='SKILL_UPDATE_ROUTER_RECEIPT_MISMATCH'; END IF;
  ELSIF p_step='skill_resolve' THEN
    IF p_evidence->>'codigo_activo' IS DISTINCT FROM v_child.target_code
      OR p_evidence->>'repo_path' IS DISTINCT FROM
         v_child.manifest#>>'{owner_provenance,canonical_root_path}'
      OR p_evidence->>'exact_skill_resolved' IS DISTINCT FROM 'true'
      OR p_evidence->>'skill_identity' IS DISTINCT FROM 'PROFILE_CREATOR'
    THEN v_failure:='SKILL_UPDATE_SKILL_RESOLVE_MISMATCH'; END IF;
  ELSIF p_step='baseline_read' THEN
    IF p_evidence->>'baseline_revision' IS DISTINCT FROM
         v_child.manifest->>'initial_main_revision'
      OR jsonb_typeof(p_evidence->'baseline_files') IS DISTINCT FROM 'array'
      OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(
        coalesce(p_evidence->'baseline_files','[]'::jsonb)) f
        WHERE f->>'path'=v_child.target_path
          AND f->>'blob_sha'=v_child.manifest->>'initial_target_blob_sha')
      OR nullif(btrim(coalesce(p_evidence->>'before_evidence','')),'') IS NULL
    THEN v_failure:='SKILL_UPDATE_BASELINE_READ_NOT_BOUND'; END IF;
  ELSIF p_step='change_scope' THEN
    IF length(btrim(coalesce(p_evidence->>'defect','')))<20
      OR length(btrim(coalesce(p_evidence->>'root_cause','')))<20
      OR jsonb_typeof(p_evidence->'minimal_patch_scope') IS DISTINCT FROM 'array'
      OR jsonb_array_length(p_evidence->'minimal_patch_scope')<>1
      OR p_evidence->'minimal_patch_scope'->>0 IS DISTINCT FROM v_child.target_path
      OR jsonb_typeof(p_evidence->'preserved_constraints') IS DISTINCT FROM 'array'
      OR jsonb_array_length(p_evidence->'preserved_constraints')<2
      OR length(btrim(coalesce(p_evidence->>'evidence_ceiling','')))<12
    THEN v_failure:='SKILL_UPDATE_CHANGE_SCOPE_UNSUPPORTED'; END IF;
  ELSIF p_step='regression_plan' THEN
    IF jsonb_typeof(p_evidence->'positive_cases') IS DISTINCT FROM 'array'
      OR jsonb_array_length(p_evidence->'positive_cases')<1
      OR jsonb_typeof(p_evidence->'negative_cases') IS DISTINCT FROM 'array'
      OR jsonb_array_length(p_evidence->'negative_cases')<2
      OR jsonb_typeof(p_evidence->'adversarial_cases') IS DISTINCT FROM 'array'
      OR jsonb_array_length(p_evidence->'adversarial_cases')<2
      OR length(btrim(coalesce(p_evidence->>'holdout','')))<12
    THEN v_failure:='SKILL_UPDATE_REGRESSION_PLAN_INCOMPLETE'; END IF;
  ELSIF p_step='pre_write_execution_binding_gate' THEN
    v_write_plan:=p_evidence->'write_plan';
    IF p_evidence->>'execution_id' IS DISTINCT FROM p_child
      OR p_evidence->>'target_code' IS DISTINCT FROM v_child.target_code
      OR p_evidence->>'target_path' IS DISTINCT FROM v_child.target_path
      OR p_evidence->>'pre_write_gate_passed' IS DISTINCT FROM 'true'
      OR coalesce(v_current,'') !~ '^[0-9a-f]{40}$'
      OR jsonb_typeof(v_write_plan) IS DISTINCT FROM 'array'
      OR jsonb_array_length(v_write_plan)<>1
      OR v_write_plan->0->>'path' IS DISTINCT FROM v_child.target_path
      OR coalesce(v_write_plan->0->>'content_sha256','') !~ '^[0-9a-f]{64}$'
      OR p_evidence->>'bound_revision' IS DISTINCT FROM v_current
      OR p_evidence->>'source_blob_sha' IS DISTINCT FROM v_blob
      OR p_evidence->>'write_plan_hash' IS DISTINCT FROM
         encode(extensions.digest(convert_to(v_write_plan::text,'UTF8'),'sha256'),'hex')
    THEN v_failure:='SKILL_UPDATE_PREWRITE_BINDING_NOT_PROVEN'; END IF;
  END IF;
  IF v_failure IS NOT NULL THEN
    RETURN jsonb_build_object('outcome','BLOCKED','code',v_failure,'durable',false);
  END IF;

  -- Do not trust caller assertions. The existing recorder and active judge
  -- always derive the status, enforce order and perform persistent readback.
  v_result:=public.lf_record_operation_step_core_v1(
     p_child,p_step,p_evidence_ref,p_evidence,p_parent,
     'ACTUALIZACION_SKILL_LF','SKILL',
     'ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT',
     jsonb_build_object(
        'valid',true,
        'source','OIDC_EDGE_EXACT_GITHUB_MAIN_AND_BLOB',
        'server_assertions','[]'::jsonb,
        'server_hard_fails','[]'::jsonb,
        'current_main_sha',v_current,
        'verified_target_blob_sha',v_blob),
     false,'lf_skill_update_child_step_v1'
  );

  -- The gate records a refreshed main revision if unrelated commits moved main
  -- but the source target blob and owner declaration have NOT changed.
  -- It never writes the file; the actual GitHub writer is a separate gate.
  IF p_step='pre_write_execution_binding_gate'
     AND v_result->>'outcome'='STEP_RECORDED'
     AND v_result->>'status'=v_binding.clean_result_value THEN
    UPDATE public.lf_operation_execution
       SET manifest=manifest||jsonb_build_object(
           'pre_write_bound_main_revision',v_current,
           'pre_write_bound_target_blob_sha',v_blob,
           'pre_write_bound_write_plan_sha256',p_evidence->>'write_plan_hash',
           'pre_write_readback_source','EXISTING_OIDC_EDGE_GITHUB_MAIN')
    WHERE execution_id=p_child;
  END IF;
  RETURN v_result || jsonb_build_object('no_file_write',true,
    'transport','EXISTING_PROFILE_OIDC_EDGE',
    'step_writer','lf_record_operation_step_core_v1');
END
$function$

;
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(p_id text) RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT jsonb_build_object('code',CASE WHEN EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=p_id AND manifest->>'producer'='lf-migration-merge-train') THEN 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' ELSE 'FIXTURE_DENIED' END) $$;
CREATE FUNCTION public.fixture_owner_handler(p jsonb) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{}'::jsonb $$;
INSERT INTO public.lf_activos(codigo_activo,tipo_activo,nombre_canonico,estado_documental,estado_operativo,runtime_estado,metadata,impacto_automatico) VALUES('ACT-0043','SKILL','fixture legacy','APROBADO','APROBADO','APROBADO_PRODUCCION_CONTROLADA_READ_ONLY','{}','BLOQUEADO');
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,created_at) VALUES
('EXEC-SKILL-4F7370443A29DBD6','CREACION_SKILL_LF','SKILL','LF_JUDGE_UPDATER','cristhianlujan/claude-persona-lf-patch','skills/lf_judge_updater','CONTROLLED_READ_ONLY_PASS','{"operation_closed":true}',now()-interval '2 hours'),
('EXEC-FIXTURE-OWNER-PARENT','EJECUCION_PERFIL_LF','PERFIL','FIXTURE_REPAIR',null,null,'IN_PROGRESS','{"router_profile_handoff":{"business":"LF","channel":"PROGRAMACION"}}',now()-interval '2 hours');
INSERT INTO public.lf_operation_steps(operation_code,step_order,step_id,execution_order,active) VALUES
('CREACION_SKILL_LF',0,'init_execution',0,true),
('CREACION_SKILL_LF',1,'router',10,true),
('CREACION_SKILL_LF',2,'operational_source',20,true),
('CREACION_SKILL_LF',7,'creator_asset',30,true),
('CREACION_SKILL_LF',3,'repo_matrix_read',40,true),
('CREACION_SKILL_LF',4,'contract_read',50,true),
('CREACION_SKILL_LF',5,'repo_inventory_full',60,true),
('CREACION_SKILL_LF',6,'destination_validate',70,true),
('CREACION_SKILL_LF',8,'intake',80,true),
('CREACION_SKILL_LF',9,'duplicate_check',90,true),
('CREACION_SKILL_LF',10,'classification',100,true),
('CREACION_SKILL_LF',11,'generic_vs_specific',110,true),
('CREACION_SKILL_LF',12,'research_pack',120,true),
('CREACION_SKILL_LF',13,'research_to_rules_matrix',130,true),
('CREACION_SKILL_LF',14,'decision_matrix',140,true),
('CREACION_SKILL_LF',15,'canonical_design',150,true),
('CREACION_SKILL_LF',16,'operational_evidence_pack_check',160,true),
('CREACION_SKILL_LF',30,'step_depth_validation',170,true),
('CREACION_SKILL_LF',31,'pack_internal_depth_validation',180,true),
('CREACION_SKILL_LF',32,'examples_depth_validation',190,true),
('CREACION_SKILL_LF',33,'evals_depth_validation',200,true),
('CREACION_SKILL_LF',34,'judge_depth_validation',210,true),
('CREACION_SKILL_LF',35,'schema_depth_validation',220,true),
('CREACION_SKILL_LF',36,'output_modes_validation',230,true),
('CREACION_SKILL_LF',37,'blocking_overrides_validation',240,true),
('CREACION_SKILL_LF',17,'completeness',250,true),
('CREACION_SKILL_LF',18,'compatibility',260,true),
('CREACION_SKILL_LF',19,'rubric',270,true),
('CREACION_SKILL_LF',20,'sandbox',280,true),
('CREACION_SKILL_LF',21,'manifest',290,true),
('CREACION_SKILL_LF',22,'rule_trace',300,true),
('CREACION_SKILL_LF',38,'partial_scope_guard',310,true),
('CREACION_SKILL_LF',29,'pre_write_execution_binding_gate',320,true),
('CREACION_SKILL_LF',23,'github_write',330,true),
('CREACION_SKILL_LF',24,'github_readback',340,true),
('CREACION_SKILL_LF',25,'evidence_log',350,true),
('CREACION_SKILL_LF',26,'contract_judge',360,true),
('CREACION_SKILL_LF',27,'close',370,true),
('CREACION_SKILL_LF',28,'report_output',380,true);
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,clean_result_value,status) SELECT operation_code,step_order,step_id,'STEP_CLEAN_PASS','ACTIVE_ENFORCEMENT' FROM public.lf_operation_steps;
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload)
SELECT 'EXEC-SKILL-4F7370443A29DBD6',step_order,step_id,'STEP_CLEAN_PASS',
 CASE step_id
 WHEN 'classification' THEN '{"authorized_businesses":["LF"]}'::jsonb
 WHEN 'creator_asset' THEN '{"act0043_checked":{"operational_identity":"ACT-0043","pack_path":"skills/skill_creator/SKILL.md"}}'::jsonb
 WHEN 'github_readback' THEN '{"sha_match_status":"PASS","readback_files":[{"path":"skills/lf_judge_updater/SKILL.md","file_sha":"b1731f835e32dddfbe5d4481531e42e0127860bc"},{"path":"skills/lf_judge_updater/README.md","file_sha":"31bbc41b863dc9ffdf07aeae788cdd367f2b3319"}]}'::jsonb
 WHEN 'close' THEN '{"server_positive_acceptance":{"valid":true,"source_revision":"gitblob:b1731f835e32dddfbe5d4481531e42e0127860bc"}}'::jsonb
 WHEN 'report_output' THEN '{"report_generated":{"execution_id":"EXEC-SKILL-4F7370443A29DBD6","skill_code":"LF_JUDGE_UPDATER","source_revision":"gitblob:b1731f835e32dddfbe5d4481531e42e0127860bc"}}'::jsonb
 ELSE '{}'::jsonb END FROM public.lf_operation_steps;
INSERT INTO public.lf_skill_catalog_v1(skill_code,status,effect,required_operation,handler_fn) VALUES('LF_JUDGE_UPDATER','READY','READ_ONLY','EJECUCION_PERFIL_LF','fixture_owner_handler');
INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor_status,descriptor,source_revision,source_ref,synced_at) VALUES('LF_JUDGE_UPDATER','CURRENT','{"schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1"}','gitblob:b1731f835e32dddfbe5d4481531e42e0127860bc','github://cristhianlujan/claude-persona-lf-patch/skills/lf_judge_updater/SKILL.md',now()-interval '1 hour');
INSERT INTO public.lf_profile_selection_registry_v1(profile_code,descriptor_status) VALUES('FIXTURE_REPAIR','CURRENT');
INSERT INTO public.lf_profile_selector_policy_v1(profile_code,channels) VALUES('FIXTURE_REPAIR',ARRAY['PROGRAMACION']);
INSERT INTO public.lf_skill_selector_policy_v1(profile_code,skill_code,required_operation,channels,allowed_effects,selection_mode,enabled,applicability_contract,owner_decision_required) VALUES('FIXTURE_REPAIR','LF_JUDGE_UPDATER','EJECUCION_PERFIL_LF',ARRAY['PROGRAMACION'],ARRAY['READ_ONLY'],'SEMANTIC_OPTIONAL',true,'{"selection_business":"LF"}',false);
WITH x AS (SELECT '{"status":"CANDIDATE_READY_FOR_VERIFICATION"}'::jsonb AS o)
INSERT INTO public.lf_skill_invocation_v1(skill_run_id,skill_code,parent_execution_id,profile_code,status,output,evidence_ref) SELECT 'RUN-FIXTURE-OWNER','LF_JUDGE_UPDATER','EXEC-FIXTURE-OWNER-PARENT','FIXTURE_REPAIR','COMPLETED',o,'SKILLRUN:RUN-FIXTURE-OWNER:'||encode(extensions.digest(convert_to(o::text,'UTF8'),'sha256'),'hex') FROM x;
WITH x AS (SELECT '{"selection_evidence":{"descriptor_revision":"gitblob:b1731f835e32dddfbe5d4481531e42e0127860bc"}}'::jsonb AS e)
INSERT INTO public.lf_profile_skill_selection_receipt_v1(skill_run_id,parent_execution_id,skill_code,profile_code,channel,selection_evidence,selection_sha256) SELECT 'RUN-FIXTURE-OWNER','EXEC-FIXTURE-OWNER-PARENT','LF_JUDGE_UPDATER','FIXTURE_REPAIR','PROGRAMACION',e,encode(extensions.digest(convert_to(e::text,'UTF8'),'sha256'),'hex') FROM x;
DO $$ BEGIN
 IF public.lf_skill_creation_integral_acceptance_v1('EXEC-SKILL-4F7370443A29DBD6')->>'valid' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'OWNER_FIXTURE_ACCEPTANCE_INVALID'; END IF;
END $$;
-- Negative: missing Train. The actual migration has its own transaction.
\set ON_ERROR_STOP off
\i :migration_path
\set ON_ERROR_STOP on
DO $$BEGIN
 IF EXISTS(SELECT 1 FROM public.lf_activos WHERE codigo_activo='LF_JUDGE_UPDATER')
 OR (SELECT metadata FROM public.lf_activos WHERE codigo_activo='ACT-0043')<>'{}'::jsonb
 OR md5(pg_get_functiondef('public.lf_skill_o_skill_update_v1(text,jsonb,text,text,text)'::regprocedure))<>'ddd80456a91ba6665c3933c0aed28a16'
 THEN RAISE EXCEPTION 'OWNER_MISSING_TRAIN_MUTATED'; END IF;
 RAISE NOTICE 'PASS OWNER_NO_TRAIN_ROLLBACK';
END$$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
SELECT 'EXEC-DB-TRAIN-PR0-'||left(:'migration_code',14)||'-R1','ACTUALIZACION_DB_LF','MIGRATION',:'migration_code','cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'migration_code'||'.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":0,"train_run_id":"1"}';
UPDATE public.lf_operation_execution_steps SET status='BLOCKED' WHERE execution_id='EXEC-SKILL-4F7370443A29DBD6' AND step_id='report_output';
\set ON_ERROR_STOP off
\i :migration_path
\set ON_ERROR_STOP on
DO $$BEGIN
 IF EXISTS(SELECT 1 FROM public.lf_activos WHERE codigo_activo='LF_JUDGE_UPDATER') OR (SELECT metadata FROM public.lf_activos WHERE codigo_activo='ACT-0043')<>'{}'::jsonb
 THEN RAISE EXCEPTION 'OWNER_INCOMPLETE_CREATION_MUTATED'; END IF;
 RAISE NOTICE 'PASS OWNER_INCOMPLETE_CREATION_ROLLBACK';
END$$;
UPDATE public.lf_operation_execution_steps SET status='STEP_CLEAN_PASS' WHERE execution_id='EXEC-SKILL-4F7370443A29DBD6' AND step_id='report_output';
\i :migration_path
DO $$BEGIN
 IF (SELECT count(*) FROM public.lf_activos)<>2 OR NOT EXISTS(SELECT 1 FROM public.lf_activos WHERE codigo_activo='LF_JUDGE_UPDATER' AND estado_documental='CANDIDATO' AND estado_operativo='READ_ONLY' AND impacto_automatico='BLOQUEADO' AND metadata#>>'{governed_skill_owner_v1,creation_execution_id}'='EXEC-SKILL-4F7370443A29DBD6')
 OR NOT EXISTS(SELECT 1 FROM public.lf_activos WHERE codigo_activo='ACT-0043' AND estado_operativo='APROBADO' AND metadata#>>'{governed_skill_owner_v1,root_path}'='skills/skill_creator')
 OR EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE operation_code='ACTUALIZACION_SKILL_LF')
 THEN RAISE EXCEPTION 'OWNER_POSITIVE_READBACK_FAILED'; END IF;
 IF strpos(pg_get_functiondef('public.lf_skill_o_skill_update_v1(text,jsonb,text,text,text)'::regprocedure),'This is first-update provenance')=0 OR strpos(pg_get_functiondef('public.lf_skill_update_child_step_v1(text,text,text,text,jsonb,jsonb)'::regprocedure),'skills/lf_judge_updater/SKILL.md')=0 THEN RAISE EXCEPTION 'OWNER_PATCH_MISSING'; END IF;
 RAISE NOTICE 'PASS OWNER_REGISTRATION_WITHOUT_FAKE_HISTORY';
END$$;
-- Probe actual opener through its ownership decision. Stop at the next
-- canonical caller lookup; no new execution or fake effect is credited.
CREATE FUNCTION public.lf_skill_child_caller_manifest_v1(p_skill text) RETURNS jsonb LANGUAGE plpgsql AS $fixture$ BEGIN RAISE EXCEPTION 'FIXTURE_REACHED_CALLER_LOOKUP'; END $fixture$;
UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE target_code=:'migration_code' AND operation_code='ACTUALIZACION_DB_LF';
UPDATE public.lf_operation_execution SET request_sha256=repeat('a',64),manifest=manifest||'{"read_only":true,"no_write":true,"promotion_allowed":false,"router_profile_handoff":{"router_authorization_receipt":{"profile_execution_allowed":true}}}'::jsonb WHERE execution_id='EXEC-FIXTURE-OWNER-PARENT';
INSERT INTO public.lf_profile_write_authority_v1(profile_code,operation_code,status) VALUES('FIXTURE_REPAIR','ACTUALIZACION_SKILL_LF','ACTIVE');
INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,status) SELECT 'ACTUALIZACION_SKILL_LF','fixture_step_'||n,'ACTIVE_ENFORCEMENT' FROM generate_series(1,14) n;
DO $probe$
DECLARE a record; p jsonb; mode text; actual text; expected text; reg text; root text; blob text; rm text;
BEGIN
 FOR a IN SELECT codigo_activo,metadata->'governed_skill_owner_v1' AS proof FROM public.lf_activos WHERE codigo_activo IN ('ACT-0043','LF_JUDGE_UPDATER')
 LOOP
  reg:=a.proof->>'registration_execution_id';root:=a.proof->>'root_path';blob:=a.proof->>'skill_blob_sha';rm:=a.proof->>'readme_blob_sha';
  FOREACH mode IN ARRAY ARRAY['exact','stale_target','stale_readme','unfinished_train','wrong_path','promotion'] LOOP
   UPDATE public.lf_operation_execution SET status=CASE WHEN mode='unfinished_train' THEN 'IN_PROGRESS' ELSE 'COMPLETED' END WHERE execution_id=reg;
   UPDATE public.lf_operation_execution SET manifest=jsonb_set(manifest,'{promotion_allowed}',to_jsonb(mode='promotion')) WHERE execution_id='EXEC-FIXTURE-OWNER-PARENT';
   p:=jsonb_build_object('target_code',a.codigo_activo,'target_path',root||CASE WHEN mode='wrong_path' THEN '/OTHER.md' ELSE '/SKILL.md' END,
   '_trusted',jsonb_build_object('main_sha',repeat('b',40),'target_blob_sha',CASE WHEN mode='stale_target' THEN repeat('c',40) ELSE blob END,
   'caller',jsonb_build_object('method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1','repository','cristhianlujan/claude-persona-lf-patch','run_id','12345','workflow_sha',repeat('d',40)),
   'github_owner',jsonb_build_object('asset_code',a.codigo_activo,'root_path',root,'readme_path',root||'/README.md','readme_blob_sha',CASE WHEN mode='stale_readme' THEN repeat('e',40) ELSE rm END,'main_sha',repeat('b',40))));
   DELETE FROM public.lf_skill_invocation_v1 WHERE skill_run_id='RUN-0123456789ABCDEF';
   INSERT INTO public.lf_skill_invocation_v1(skill_run_id,skill_code,parent_execution_id,profile_code,status,input_sha256,child_execution_id)
   VALUES('RUN-0123456789ABCDEF','SKILL_UPDATE_APPLY','EXEC-FIXTURE-OWNER-PARENT','FIXTURE_REPAIR','COMPLETED',encode(extensions.digest(convert_to(p::text,'UTF8'),'sha256'),'hex'),'EXEC-SKILL-FIXTURE-OWNER');
   expected:=CASE WHEN mode='exact' THEN 'FIXTURE_REACHED_CALLER_LOOKUP' WHEN mode='promotion' THEN 'SKILL_UPDATE_CHILD_PARENT_NOT_AUTHORIZED' ELSE 'SKILL_UPDATE_CHILD_CANONICAL_OWNER_NOT_VERIFIED' END;
   BEGIN
    PERFORM public.lf_skill_o_skill_update_v1('EXEC-SKILL-FIXTURE-OWNER',p,'EXEC-FIXTURE-OWNER-PARENT','RUN-0123456789ABCDEF',repeat('a',64));
    RAISE EXCEPTION 'UNEXPECTED_RETURN';
   EXCEPTION WHEN OTHERS THEN actual:=SQLERRM; END;
   IF actual IS DISTINCT FROM expected THEN RAISE EXCEPTION 'OWNER_OPENER_PROBE % % expected=% actual=%',a.codigo_activo,mode,expected,actual;END IF;
   RAISE NOTICE 'PASS OWNER_OPENER_PROBE % %',a.codigo_activo,mode;
  END LOOP;
 END LOOP;
 IF EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE operation_code='ACTUALIZACION_SKILL_LF') THEN RAISE EXCEPTION 'OWNER_PROBE_UNEXPECTED_CHILD';END IF;
END $probe$;
-- No production connection. Positive checks are in a disposable database.
\echo OWNER_PG17_PROJECTION_PASS
