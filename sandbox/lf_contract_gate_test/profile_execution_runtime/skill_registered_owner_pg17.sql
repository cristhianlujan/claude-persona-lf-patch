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
CREATE OR REPLACE FUNCTION public.lf_skill_o_skill_update_v1(p_child text,p_input jsonb,p_parent text,p_run text,p_request_sha text)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO 'pg_catalog','public','extensions' AS $function$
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
  -- The authenticated Edge resolves every file at one immutable revision.
  IF p_input ? 'related_paths' OR v_t ? 'file_set' THEN
    IF v_target <> 'ACT-0045' OR jsonb_typeof(v_t->'file_set') IS DISTINCT FROM 'array'
       OR jsonb_typeof(p_input->'related_paths') IS DISTINCT FROM 'array'
    THEN RAISE EXCEPTION 'SKILL_BATCH_OWNER_OR_INPUT_INVALID' USING HINT='Use an authorized skill and explicit paths.'; END IF;
    IF jsonb_array_length(v_t->'file_set') NOT BETWEEN 1 AND 20
       OR v_t#>>'{file_set,0,path}' IS DISTINCT FROM v_path
       OR v_t#>>'{file_set,0,blob_sha}' IS DISTINCT FROM v_t->>'target_blob_sha'
       OR (SELECT jsonb_agg(f->'path' ORDER BY n) FROM jsonb_array_elements(v_t->'file_set') WITH ORDINALITY AS x(f,n)) IS DISTINCT FROM p_input->'related_paths'
       OR (SELECT count(DISTINCT lower(f->>'path')) FROM jsonb_array_elements(v_t->'file_set') f) <> jsonb_array_length(v_t->'file_set')
       OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_t->'file_set') f
         WHERE coalesce(f->>'path','') !~ '^skills/profile_creator/([a-zA-Z0-9_-][a-zA-Z0-9_.-]*/)*[a-zA-Z0-9_-][a-zA-Z0-9_.-]*$'
           OR strpos(f->>'path','..')>0
           OR split_part(f->>'path','/',3)<>split_part(v_path,'/',3)
           OR EXISTS (SELECT FROM jsonb_array_elements(v_t->'file_set') g WHERE starts_with(lower(g->>'path'),lower(f->>'path')||'/'))
           OR lower(f->>'path') IN ('skills/profile_creator/skill.md','skills/profile_creator/readme.md','skills/profile_creator/validators/validate_candidate_depth.py')
           OR NOT (f ? 'blob_sha') OR (f->>'blob_sha' IS NOT NULL AND f->>'blob_sha' !~ '^[0-9a-f]{40}$'))
    THEN RAISE EXCEPTION 'SKILL_BATCH_BASELINE_INVALID' USING HINT='Re-read exact owner paths, existing blobs and verified absence at main.'; END IF;
  END IF;
  IF jsonb_typeof(v_t) IS DISTINCT FROM 'object'
     OR coalesce(v_t->>'main_sha','') !~ '^[0-9a-f]{40}$'
     OR (NOT (v_t ? 'file_set') AND coalesce(v_t->>'target_blob_sha','') !~ '^[0-9a-f]{40}$')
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
    SELECT e.execution_id,sr.evidence_payload->>'repo_path' AS target_path
    FROM public.lf_operation_execution e
    JOIN public.lf_operation_execution_steps sr
      ON sr.execution_id=e.execution_id AND sr.step_id='skill_resolve'
    WHERE e.operation_code=v_op AND e.target_type='SKILL'
      AND e.target_code=v_target AND e.status='COMPLETED'
      AND sr.status='STEP_PASS_WITH_EVIDENCE'
      AND sr.evidence_payload->>'codigo_activo'=v_target
      AND e.target_repo=v_repo
      AND sr.evidence_payload->>'repo_path' ~ '^skills/[a-z0-9_-]+$'
      AND e.target_path ~ '^skills/[a-z0-9_-]+(/[A-Za-z0-9_.-]+)*$'
      AND position('..' in e.target_path)=0
      AND (e.target_path=sr.evidence_payload->>'repo_path'
        OR starts_with(e.target_path,(sr.evidence_payload->>'repo_path')||'/'))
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
  IF v_hist_count=0 AND v_root_count=0
    AND ((v_target='ACT-0043' AND v_path='skills/skill_creator/SKILL.md')
       OR (v_target='LF_JUDGE_UPDATER' AND v_path='skills/lf_judge_updater/SKILL.md'))
    AND v_asset.metadata#>>'{governed_skill_owner_v1,schema_version}'='LF_GOVERNED_SKILL_OWNER_V1'
    AND v_asset.metadata#>>'{governed_skill_owner_v1,asset_code}'=v_target
    AND v_asset.metadata#>>'{governed_skill_owner_v1,root_path}'=v_root
    AND v_asset.metadata#>>'{governed_skill_owner_v1,skill_blob_sha}'=v_t->>'target_blob_sha'
    AND v_asset.metadata#>>'{governed_skill_owner_v1,readme_blob_sha}'=v_owner->>'readme_blob_sha'
    AND EXISTS(SELECT 1 FROM public.lf_operation_execution r
      WHERE r.execution_id=v_asset.metadata#>>'{governed_skill_owner_v1,registration_execution_id}'
      AND r.operation_code='ACTUALIZACION_DB_LF' AND r.target_type='MIGRATION' AND r.status='COMPLETED'
      AND r.target_code~'^[0-9]{14}_lf_skill_first_update_ownership_v1$'
      AND r.manifest->>'producer'='lf-migration-merge-train')
  THEN
    -- This is first-update provenance, not fabricated historical counts.
    v_owner_execution:=v_asset.metadata#>>'{governed_skill_owner_v1,owner_execution_id}';
  ELSIF v_hist_count<1 OR v_root_count<>1 OR v_canonical_root IS DISTINCT FROM v_root
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_CANONICAL_OWNER_NOT_VERIFIED'; END IF;
  IF v_owner_execution IS NULL THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_CANONICAL_OWNER_NOT_VERIFIED'; END IF;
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
      'update_file_set',v_t->'file_set',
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
$function$;
CREATE FUNCTION public.lf_skill_child_caller_manifest_v1(p_skill text) RETURNS jsonb LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'FIXTURE_REACHED_CALLER_LOOKUP'; END $$;
INSERT INTO public.lf_activos(codigo_activo,tipo_activo,nombre_canonico,estado_operativo,ruta_esperada,created_by_execution_id)
VALUES('EXAMPLE_NAMED','SKILL','Synthetic skill','READ_ONLY','skills/example_named/SKILL.md','FIXTURE-REGISTRATION');
INSERT INTO public.lf_skill_catalog_v1(skill_code,status) VALUES('EXAMPLE_NAMED','READY');
INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor_status,source_ref,source_revision)
VALUES('EXAMPLE_NAMED','CURRENT','github://cristhianlujan/claude-persona-lf-patch/skills/example_named/SKILL.md','gitblob:'||repeat('a',40));
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest,request_sha256) VALUES
('FIXTURE-REGISTRATION','ACTUALIZACION_DB_LF','MIGRATION','fixture','COMPLETED','{"producer":"lf-migration-merge-train"}',NULL),
('FIXTURE-PARENT','EJECUCION_PERFIL_LF','PERFIL','FIXTURE_PROFILE','IN_PROGRESS','{"read_only":true,"no_write":true,"promotion_allowed":false,"router_profile_handoff":{"router_authorization_receipt":{"profile_execution_allowed":true}}}',repeat('f',64));
INSERT INTO public.lf_profile_write_authority_v1(profile_code,operation_code,status) VALUES('FIXTURE_PROFILE','ACTUALIZACION_SKILL_LF','ACTIVE');
INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,status)
SELECT 'ACTUALIZACION_SKILL_LF',CASE WHEN n=1 THEN 'skill_resolve' ELSE 'step_'||n END,n,'ACTIVE_ENFORCEMENT' FROM generate_series(1,14) n;
-- Invented history, same three public skill identities and canonical roots.
INSERT INTO public.lf_activos(codigo_activo,tipo_activo,nombre_canonico,estado_operativo,ruta_esperada,metadata)
SELECT code,'SKILL','Synthetic historical skill','READ_ONLY',root||'/SKILL.md',
  CASE WHEN code='LF_JUDGE_UPDATER' THEN jsonb_build_object('governed_skill_owner_v1',
    jsonb_build_object('asset_code',code,'root_path',root,'readme_blob_sha',repeat('e',40))) ELSE '{}'::jsonb END
FROM (VALUES ('ACT-0045','skills/profile_creator'),('ACT-0046','skills/learning_engine'),('LF_JUDGE_UPDATER','skills/lf_judge_updater')) t(code,root);
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status)
SELECT 'FIXTURE-HIST-'||code,'ACTUALIZACION_SKILL_LF','SKILL',code,'cristhianlujan/claude-persona-lf-patch',root||'/SKILL.md','COMPLETED'
FROM (VALUES ('ACT-0045','skills/profile_creator'),('ACT-0046','skills/learning_engine'),('LF_JUDGE_UPDATER','skills/lf_judge_updater')) t(code,root);
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload)
SELECT e.execution_id,c.step_order,c.step_id,'STEP_PASS_WITH_EVIDENCE',
  CASE WHEN c.step_id='skill_resolve' THEN jsonb_build_object('codigo_activo',e.target_code,'repo_path',regexp_replace(e.target_path,'/SKILL.md
DO $test$
DECLARE mode text;p jsonb;target text;root text;blob text;actual text;expected text;
BEGIN
 FOREACH mode IN ARRAY ARRAY['registered','unregistered','wrong_folder','stale_blob','inactive','parent_denied'] LOOP
  target:=CASE WHEN mode='unregistered' THEN 'UNKNOWN_SKILL' ELSE 'EXAMPLE_NAMED' END;
  root:=CASE WHEN mode='wrong_folder' THEN 'skills/another' ELSE 'skills/example_named' END;
  blob:=CASE WHEN mode='stale_blob' THEN repeat('c',40) ELSE repeat('a',40) END;
  UPDATE public.lf_activos SET estado_operativo=CASE WHEN mode='inactive' THEN 'RETIRED' ELSE 'READ_ONLY' END;
  UPDATE public.lf_operation_execution SET manifest=jsonb_set(manifest,'{promotion_allowed}',to_jsonb(mode='parent_denied')) WHERE execution_id='FIXTURE-PARENT';
  p:=jsonb_build_object('target_code',target,'target_path',root||'/SKILL.md','_trusted',
    jsonb_build_object('main_sha',repeat('b',40),'target_blob_sha',blob,'caller',
      jsonb_build_object('method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1','repository','cristhianlujan/claude-persona-lf-patch','run_id','12345','workflow_sha',repeat('d',40)),
      'github_owner',jsonb_build_object('asset_code',target,'root_path',root,'readme_path',root||'/README.md','readme_blob_sha',repeat('e',40),'main_sha',repeat('b',40),'declared_asset_code',target,'skill_blob_sha',blob)));
  DELETE FROM public.lf_skill_invocation_v1;
  INSERT INTO public.lf_skill_invocation_v1(skill_run_id,skill_code,parent_execution_id,profile_code,status,input_sha256,child_execution_id)
  VALUES('RUN-0123456789ABCDEF','SKILL_UPDATE_APPLY','FIXTURE-PARENT','FIXTURE_PROFILE','COMPLETED',encode(extensions.digest(convert_to(p::text,'UTF8'),'sha256'),'hex'),'FIXTURE-CHILD');
  expected:=CASE mode WHEN 'registered' THEN 'FIXTURE_REACHED_CALLER_LOOKUP' WHEN 'unregistered' THEN 'SKILL_UPDATE_CHILD_ASSET_NOT_CURRENT' WHEN 'parent_denied' THEN 'SKILL_UPDATE_CHILD_PARENT_NOT_AUTHORIZED' ELSE 'SKILL_UPDATE_CHILD_CANONICAL_OWNER_NOT_VERIFIED' END;
  BEGIN
    PERFORM public.lf_skill_o_skill_update_v1('FIXTURE-CHILD',p,'FIXTURE-PARENT','RUN-0123456789ABCDEF',repeat('f',64));
    RAISE EXCEPTION 'UNEXPECTED_RETURN';
  EXCEPTION WHEN OTHERS THEN actual:=SQLERRM; END;
  IF actual IS DISTINCT FROM expected THEN RAISE EXCEPTION 'OWNER_PROBE % actual=% expected=%',mode,actual,expected; END IF;
  RAISE NOTICE 'PASS %',mode;
 END LOOP;
 IF EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id='FIXTURE-CHILD') THEN RAISE EXCEPTION 'UNEXPECTED_CHILD';END IF;
END $test$;
\echo REGISTERED_OWNER_PG17_PROBE_PASS
,''),'exact_skill_resolved',true) ELSE '{}'::jsonb END
FROM public.lf_operation_execution e CROSS JOIN public.lf_operation_step_contracts c WHERE e.execution_id LIKE 'FIXTURE-HIST-%';

CREATE FUNCTION public.fixture_historical_owner_probe(p_phase text) RETURNS void LANGUAGE plpgsql AS $probe$
DECLARE item record; p jsonb; actual text;
BEGIN
 FOR item IN SELECT * FROM (VALUES ('ACT-0045','skills/profile_creator'),('ACT-0046','skills/learning_engine'),('LF_JUDGE_UPDATER','skills/lf_judge_updater')) t(code,root) LOOP
  p:=jsonb_build_object('target_code',item.code,'target_path',item.root||'/SKILL.md','_trusted',
    jsonb_build_object('main_sha',repeat('b',40),'target_blob_sha',repeat('a',40),'caller',
      jsonb_build_object('method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1','repository','cristhianlujan/claude-persona-lf-patch','run_id','12345','workflow_sha',repeat('d',40)),
      'github_owner',jsonb_build_object('asset_code',item.code,'root_path',item.root,'readme_path',item.root||'/README.md','readme_blob_sha',repeat('e',40),'main_sha',repeat('b',40),'declared_asset_code',CASE WHEN item.code='LF_JUDGE_UPDATER' THEN NULL ELSE item.code END,'skill_blob_sha',repeat('a',40))));
  DELETE FROM public.lf_skill_invocation_v1;
  INSERT INTO public.lf_skill_invocation_v1(skill_run_id,skill_code,parent_execution_id,profile_code,status,input_sha256,child_execution_id)
  VALUES('RUN-0123456789ABCDEF','SKILL_UPDATE_APPLY','FIXTURE-PARENT','FIXTURE_PROFILE','COMPLETED',encode(extensions.digest(convert_to(p::text,'UTF8'),'sha256'),'hex'),'FIXTURE-CHILD');
  BEGIN
    PERFORM public.lf_skill_o_skill_update_v1('FIXTURE-CHILD',p,'FIXTURE-PARENT','RUN-0123456789ABCDEF',repeat('f',64));
    RAISE EXCEPTION 'UNEXPECTED_RETURN';
  EXCEPTION WHEN OTHERS THEN actual:=SQLERRM; END;
  IF actual IS DISTINCT FROM 'FIXTURE_REACHED_CALLER_LOOKUP' THEN RAISE EXCEPTION 'HISTORY_PROBE % % actual=%',p_phase,item.code,actual; END IF;
  RAISE NOTICE 'HISTORY_PASS % %',p_phase,item.code;
 END LOOP;
END $probe$;
SELECT public.fixture_historical_owner_probe('before');
\i :migration_path
SELECT public.fixture_historical_owner_probe('after');
DROP FUNCTION public.fixture_historical_owner_probe(text);
DO $test$
DECLARE mode text;p jsonb;target text;root text;blob text;actual text;expected text;
BEGIN
 FOREACH mode IN ARRAY ARRAY['registered','unregistered','wrong_folder','stale_blob','inactive','parent_denied'] LOOP
  target:=CASE WHEN mode='unregistered' THEN 'UNKNOWN_SKILL' ELSE 'EXAMPLE_NAMED' END;
  root:=CASE WHEN mode='wrong_folder' THEN 'skills/another' ELSE 'skills/example_named' END;
  blob:=CASE WHEN mode='stale_blob' THEN repeat('c',40) ELSE repeat('a',40) END;
  UPDATE public.lf_activos SET estado_operativo=CASE WHEN mode='inactive' THEN 'RETIRED' ELSE 'READ_ONLY' END;
  UPDATE public.lf_operation_execution SET manifest=jsonb_set(manifest,'{promotion_allowed}',to_jsonb(mode='parent_denied')) WHERE execution_id='FIXTURE-PARENT';
  p:=jsonb_build_object('target_code',target,'target_path',root||'/SKILL.md','_trusted',
    jsonb_build_object('main_sha',repeat('b',40),'target_blob_sha',blob,'caller',
      jsonb_build_object('method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1','repository','cristhianlujan/claude-persona-lf-patch','run_id','12345','workflow_sha',repeat('d',40)),
      'github_owner',jsonb_build_object('asset_code',target,'root_path',root,'readme_path',root||'/README.md','readme_blob_sha',repeat('e',40),'main_sha',repeat('b',40),'declared_asset_code',target,'skill_blob_sha',blob)));
  DELETE FROM public.lf_skill_invocation_v1;
  INSERT INTO public.lf_skill_invocation_v1(skill_run_id,skill_code,parent_execution_id,profile_code,status,input_sha256,child_execution_id)
  VALUES('RUN-0123456789ABCDEF','SKILL_UPDATE_APPLY','FIXTURE-PARENT','FIXTURE_PROFILE','COMPLETED',encode(extensions.digest(convert_to(p::text,'UTF8'),'sha256'),'hex'),'FIXTURE-CHILD');
  expected:=CASE mode WHEN 'registered' THEN 'FIXTURE_REACHED_CALLER_LOOKUP' WHEN 'unregistered' THEN 'SKILL_UPDATE_CHILD_ASSET_NOT_CURRENT' WHEN 'parent_denied' THEN 'SKILL_UPDATE_CHILD_PARENT_NOT_AUTHORIZED' ELSE 'SKILL_UPDATE_CHILD_CANONICAL_OWNER_NOT_VERIFIED' END;
  BEGIN
    PERFORM public.lf_skill_o_skill_update_v1('FIXTURE-CHILD',p,'FIXTURE-PARENT','RUN-0123456789ABCDEF',repeat('f',64));
    RAISE EXCEPTION 'UNEXPECTED_RETURN';
  EXCEPTION WHEN OTHERS THEN actual:=SQLERRM; END;
  IF actual IS DISTINCT FROM expected THEN RAISE EXCEPTION 'OWNER_PROBE % actual=% expected=%',mode,actual,expected; END IF;
  RAISE NOTICE 'PASS %',mode;
 END LOOP;
 IF EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id='FIXTURE-CHILD') THEN RAISE EXCEPTION 'UNEXPECTED_CHILD';END IF;
END $test$;
\echo REGISTERED_OWNER_PG17_PROBE_PASS
