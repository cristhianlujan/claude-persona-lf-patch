-- Register only the documentary route check for Process Architect.
-- The Train may reassign the version prefix. The governed operation receipt
-- must match the versioned migration it actually applies.
BEGIN;

DO $train$
BEGIN
  IF NOT EXISTS (
    SELECT 1
      FROM public.lf_operation_execution e
     WHERE e.operation_code = 'ACTUALIZACION_DB_LF'
       AND e.target_type = 'MIGRATION'
       AND e.status = 'IN_PROGRESS'
       AND e.target_repo = 'cristhianlujan/claude-persona-lf-patch'
       AND e.target_code ~ '^[0-9]{14}_lf_process_architect_documentary_caller_v1$'
       AND e.target_path = 'supabase/migrations/' || e.target_code || '.sql'
       AND e.manifest->>'producer' = 'lf-migration-merge-train'
       AND e.execution_id = concat('EXEC-DB-TRAIN-PR', e.manifest->>'pr', '-', left(e.target_code, 14), '-R', e.manifest->>'train_run_id')
       AND e.manifest#>>'{router_authority_receipt,schema_version}' = 'LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1'
       AND e.manifest#>>'{router_authority_receipt,producer_ref}' = 'public.lf_router_operation_catalog_match_v1'
       AND e.manifest#>>'{router_authority_receipt,router}' = 'ACT-0001'
       AND e.manifest#>>'{router_authority_receipt,operation_code}' = e.operation_code
       AND e.manifest#>>'{router_authority_receipt,action_code}' = 'UPDATE'
       AND e.manifest#>>'{router_authority_receipt,execution_id}' = e.execution_id
       AND e.manifest#>>'{router_authority_receipt,target_repo}' = e.target_repo
       AND e.manifest#>>'{router_authority_receipt,target_code}' = e.target_code
       AND e.manifest#>>'{router_authority_receipt,target_type}' = e.target_type
       AND e.manifest#>>'{router_authority_receipt,target_path}' = e.target_path
       AND e.manifest#>>'{router_authority_receipt,route_eligibility_only}' = 'true'
       AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$'
  ) THEN
    RAISE EXCEPTION 'PROCESS_ARCHITECT_DOCUMENTARY_TRAIN_RECEIPT_REQUIRED';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.lf_router_governed_callers
    WHERE caller_code = 'CALLER-GHA-PROCESS-ARCHITECT-CREATE-V1'
       OR caller_method = 'GITHUB_ACTIONS_OIDC_EXACT_PROFILE_CREATOR_DOCUMENTARY_V1'
  ) THEN
    RAISE EXCEPTION 'PROCESS_ARCHITECT_DOCUMENTARY_CALLER_ALREADY_BOUND';
  END IF;
END
$train$;

-- Exact Router patch rehearsed with the source candidate merged by PR #5071.
-- The protected caller must derive the source tree from GitHub main and the
-- identity from verified OIDC before reaching this function.
DO $patch$
DECLARE
  v_oid regprocedure := 'public.lf_router_governed_caller_route_v1(jsonb,text,text)'::regprocedure;
  v_definition text := pg_get_functiondef(v_oid);
  v_prior_md5 constant text := '5615b6371d1da49f9dfe8cce186d41bc';
  v_existing constant text := $old$  SELECT * INTO v_asset FROM public.lf_activos a WHERE a.codigo_activo = v_target AND a.archived_at IS NULL LIMIT 1;
  IF NOT FOUND OR v_asset.tipo_activo IS DISTINCT FROM v_c.asset_type OR v_path = '' THEN
    RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
      'blocking_code','BLOCK_GOVERNED_CALLER_TARGET_NOT_ALLOWED','caller_code',v_c.caller_code,'downstream_execution_allowed',false);
  END IF;$old$;
  v_candidate constant text := $new$  IF v_c.action_code = 'PROFILE_CREATE' THEN
    -- Only an authorized registry row can supply the documentary create lane.
    IF v_c.caller_code IS DISTINCT FROM 'CALLER-GHA-PROCESS-ARCHITECT-CREATE-V1'
       OR v_c.caller_method IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_EXACT_PROFILE_CREATOR_DOCUMENTARY_V1'
       OR v_c.repository IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch'
       OR v_c.workflow_ref IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-customer-profile-creator-governance-caller.yml@refs/heads/main'
       OR v_c.asset_type IS DISTINCT FROM 'PERFIL'
       OR v_c.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF'
       OR v_c.literal_template IS DISTINCT FROM 'Crear perfil {target}'
       OR v_target IS DISTINCT FROM 'PERFIL-PROCESS-ARCHITECT'
       OR v_path IS DISTINCT FROM 'profiles/process_architect'
       OR p_caller->>'profile_source_tree_sha' IS DISTINCT FROM '4dc4f9014895a5a29c61a9d1f44ceb65bc156767'
       OR p_caller->'production_authorized' IS DISTINCT FROM 'false'::jsonb
       OR p_caller->'runtime_enabled' IS DISTINCT FROM 'false'::jsonb
       OR p_caller->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
    THEN
      RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
        'blocking_code','BLOCK_PROFILE_CREATION_DOCUMENTARY_SCOPE','caller_code',v_c.caller_code,'downstream_execution_allowed',false);
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.lf_router_action_registry
       WHERE status = 'ACTIVE' AND asset_type = 'PERFIL' AND action_code = 'PROFILE_CREATE'
         AND operation_code = 'CREACION_PERFIL_LF' AND write_allowed IS TRUE
         AND requires_missing_target IS TRUE AND requires_existing_target IS FALSE
    ) THEN
      RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
        'blocking_code','BLOCK_PROFILE_CREATION_ACTION_DRIFT','caller_code',v_c.caller_code,'downstream_execution_allowed',false);
    END IF;
    IF EXISTS (SELECT 1 FROM public.lf_activos a WHERE a.codigo_activo = v_target) THEN
      RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
        'blocking_code','BLOCK_TARGET_ALREADY_EXISTS','caller_code',v_c.caller_code,'downstream_execution_allowed',false);
    END IF;
    -- Supply the authorized proposal as a subject for semantic re-derivation.
    -- This row variable is used to build the request and is never persisted.
    v_asset.codigo_activo := v_target;
    v_asset.tipo_activo := v_c.asset_type;
  ELSE
    SELECT * INTO v_asset FROM public.lf_activos a WHERE a.codigo_activo = v_target AND a.archived_at IS NULL LIMIT 1;
    IF NOT FOUND OR v_asset.tipo_activo IS DISTINCT FROM v_c.asset_type OR v_path = '' THEN
      RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
        'blocking_code','BLOCK_GOVERNED_CALLER_TARGET_NOT_ALLOWED','caller_code',v_c.caller_code,'downstream_execution_allowed',false);
    END IF;
  END IF;$new$;
  v_hash_line constant text := $hash$  v_receipt := encode(extensions.digest(convert_to(v_receipt_src,'UTF8'),'sha256'),'hex');$hash$;
BEGIN
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid = v_oid) IS DISTINCT FROM v_prior_md5 THEN
    RAISE EXCEPTION 'PROFILE_CREATION_ROUTE_BASELINE_DRIFT';
  END IF;
  IF (length(v_definition) - length(replace(v_definition,v_existing,''))) <> length(v_existing)
     OR (length(v_definition) - length(replace(v_definition,v_hash_line,''))) <> length(v_hash_line) THEN
    RAISE EXCEPTION 'PROFILE_CREATION_ROUTE_ANCHOR_MISMATCH';
  END IF;

  v_definition := replace(v_definition,v_existing,v_candidate);
  v_definition := replace(v_definition,v_hash_line,$bind$  IF v_c.action_code = 'PROFILE_CREATE' THEN
    v_receipt_src := (v_receipt_src::jsonb || jsonb_build_object(
      'profile_source_tree_sha',p_caller->>'profile_source_tree_sha',
      'production_authorized',false,'runtime_enabled',false,'promotion_authorized',false
    ))::text;
  END IF;
$bind$ || v_hash_line);
  EXECUTE v_definition;
END
$patch$;

INSERT INTO public.lf_router_governed_callers
  (caller_code, caller_method, repository, workflow_ref, asset_type, action_code,
   operation_code, literal_template, status, notes)
VALUES
  ('CALLER-GHA-PROCESS-ARCHITECT-CREATE-V1',
   'GITHUB_ACTIONS_OIDC_EXACT_PROFILE_CREATOR_DOCUMENTARY_V1',
   'cristhianlujan/claude-persona-lf-patch',
   'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-customer-profile-creator-governance-caller.yml@refs/heads/main',
   'PERFIL', 'PROFILE_CREATE', 'CREACION_PERFIL_LF', 'Crear perfil {target}', 'ACTIVE',
   'Exact read-only preflight for PERFIL-PROCESS-ARCHITECT, profiles/process_architect, tree 4dc4f9014895a5a29c61a9d1f44ceb65bc156767. The existing verified OIDC workflow may derive the route. The receipt grants no effect, profile creation, runtime or promotion.');

COMMIT;
