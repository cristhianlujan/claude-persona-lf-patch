\set ON_ERROR_STOP on
SELECT current_database()='lf_open_successor_sandbox' AND current_setting('server_version_num')::integer BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AND to_regclass('public.lf_operation_execution') IS NULL AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
BEGIN;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN;
CREATE SCHEMA extensions;
CREATE SCHEMA private;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE TABLE public.lf_operation_execution("execution_id" text PRIMARY KEY,"operation_code" text,"target_type" text,"target_code" text,"target_repo" text,"target_path" text,"status" text DEFAULT 'IN_PROGRESS',"started_at" timestamp with time zone,"completed_at" timestamp with time zone,"manifest" jsonb,"created_at" timestamp with time zone DEFAULT now(),"updated_at" timestamp with time zone,"created_by_execution_id" text,"updated_by_execution_id" text,"idempotency_key" text,"request_sha256" text,"lease_owner" text,"lease_expires_at" timestamp with time zone,"lease_fence" bigint,"checkpoint_seq" bigint,"checkpoint_payload" jsonb);
CREATE TABLE public.lf_operation_execution_steps("execution_id" text,"step_order" integer,"step_id" text,"status" text,"evidence_ref" text,"evidence_payload" jsonb,"observed_at" timestamp with time zone,"notes" text,"created_by_execution_id" text,"created_at" timestamp with time zone DEFAULT now(),"updated_by_execution_id" text,"updated_at" timestamp with time zone);
CREATE TABLE public.lf_operation_steps("operation_code" text,"step_order" integer,"step_id" text,"required" boolean,"evidence_required" text,"source_path" text,"source_sha" text,"active" boolean,"created_at" timestamp with time zone,"updated_at" timestamp with time zone,"execution_order" integer,"created_by_execution_id" text,"updated_by_execution_id" text);
CREATE TABLE public.lf_operation_step_judge_bindings("operation_code" text,"step_order" integer,"step_id" text,"judge_code" text,"clean_result_value" text,"blocked_result_value" text,"return_result_value" text,"required_evidence_keys" jsonb,"status" text,"created_at" timestamp with time zone,"updated_at" timestamp with time zone,"created_by_execution_id" text,"updated_by_execution_id" text);
CREATE TABLE public.lf_operation_contracts("operation_code" text,"contract_code" text,"contract_path" text,"contract_sha" text,"required_before_write" jsonb,"allowed" jsonb,"blocked" jsonb,"required_after_write" jsonb,"status" text,"created_at" timestamp with time zone,"updated_at" timestamp with time zone,"created_by_execution_id" text,"updated_by_execution_id" text);
CREATE TABLE public.lf_router_action_registry("asset_type" text,"action_code" text,"operation_code" text,"operation_resolution" text,"requires_existing_target" boolean,"requires_missing_target" boolean,"write_allowed" boolean,"status" text,"notes" text,"created_by_execution_id" text,"updated_by_execution_id" text,"created_at" timestamp with time zone,"updated_at" timestamp with time zone);
CREATE TABLE public.lf_operation_registry("operation_code" text,"version" text,"status" text,"source_model" text,"source_repo" text,"source_paths" jsonb,"notes" text,"created_at" timestamp with time zone,"updated_at" timestamp with time zone,"operation_family" text,"operation_domain" text,"operation_type" text,"applies_to_asset_type" text,"created_by_execution_id" text,"updated_by_execution_id" text,"lifecycle_state_code" text);
CREATE TABLE public.lf_skill_catalog_v1("skill_code" text,"description" text,"required_operation" text,"handler_fn" text,"effect" text,"input_required" text[],"status" text,"created_at" timestamp with time zone,"opener_fn" text,"child_caller" jsonb,"runtime_slug" text);
CREATE TABLE public.lf_skill_selector_policy_v1("profile_code" text,"skill_code" text,"channels" text[],"required_operation" text,"allowed_effects" text[],"selection_mode" text,"enabled" boolean,"updated_at" timestamp with time zone,"applicability_contract" jsonb,"policy_evidence_ref" text,"owner_decision_required" boolean);
CREATE TABLE public.lf_skill_selection_registry_v1("skill_code" text,"descriptor" jsonb,"source_kind" text,"source_ref" text,"source_revision" text,"descriptor_status" text,"stale_reason" text,"synced_at" timestamp with time zone);
CREATE TABLE public.lf_profile_write_authority_v1("profile_code" text,"operation_code" text,"status" text,"basis" text,"self_update_allowed" boolean);
CREATE TABLE public.lf_skill_invocation_v1("skill_run_id" text PRIMARY KEY,"skill_code" text,"parent_execution_id" text,"profile_code" text,"status" text,"blocking_code" text,"input_sha256" text,"output" jsonb,"evidence_ref" text,"child_execution_id" text,"created_at" timestamp with time zone DEFAULT clock_timestamp());
CREATE UNIQUE INDEX lf_skill_invocation_v1_new_parent_skill_input_uniq ON public.lf_skill_invocation_v1(parent_execution_id,skill_code,input_sha256) WHERE input_sha256 IS NOT NULL;
CREATE TABLE public.lf_activos("id" bigint,"codigo_activo" text,"nombre_canonico" text,"tipo_activo" text,"subtipo_activo" text,"tipo_original" text,"formato_nativo" text,"linea_codigo" text,"estado_original" text,"estado_documental" text,"estado_operativo" text,"nivel_control" text,"runtime_estado" text,"impacto_automatico" text,"accion_migracion" text,"version" text,"ruta_esperada" text,"url" text,"owner_name" text,"ultima_revision" text,"rol_arquitectura" text,"source_spreadsheet_id" text,"source_spreadsheet_title" text,"source_sheet_name" text,"source_row_number" integer,"migration_batch_id" uuid,"raw_payload" jsonb,"metadata" jsonb,"archived_at" timestamp with time zone,"archived_reason" text,"created_at" timestamp with time zone,"updated_at" timestamp with time zone,"created_by_execution_id" text,"updated_by_execution_id" text);
CREATE TABLE public.lf_eventos("id" bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,"evento_tipo" text,"entidad_tipo" text,"entidad_codigo" text,"descripcion" text,"severidad" text,"payload" jsonb,"origen" text,"migration_batch_id" uuid,"created_at" timestamp with time zone,"created_by_execution_id" text,"updated_by_execution_id" text,"updated_at" timestamp with time zone);
CREATE TABLE public.lf_profile_selection_registry_v1("profile_code" text,"canonical_profile_key" text,"profile_slug" text,"descriptor" jsonb,"source_kind" text,"source_ref" text,"source_revision" text,"descriptor_status" text,"stale_reason" text,"synced_at" timestamp with time zone,"synced_by_execution_id" text);
CREATE TABLE public.lf_profile_selector_policy_v1("profile_code" text,"channels" text[],"entry_policy" text,"created_at" timestamp with time zone,"updated_at" timestamp with time zone);
CREATE TABLE public.lf_profile_skill_selection_receipt_v1("skill_run_id" text,"parent_execution_id" text,"skill_code" text,"profile_code" text,"channel" text,"selection_mode" text,"selection_evidence" jsonb,"selection_sha256" text,"recorded_at" timestamp with time zone);
CREATE TABLE public.lf_operation_effect_guard("execution_id" text,"effect_scope" text,"effect_request_sha256" text,"dispatch_key" text,"state" text,"receipt" jsonb,"reserved_at" timestamp with time zone,"resolved_at" timestamp with time zone,"created_by_execution_id" text,"updated_by_execution_id" text,"created_at" timestamp with time zone,"updated_at" timestamp with time zone);

CREATE UNIQUE INDEX fixture_execution_idem ON public.lf_operation_execution(operation_code,idempotency_key) WHERE idempotency_key IS NOT NULL;
CREATE TABLE private.lf_event_type_contracts_v2(event_type text,active boolean,contract_mode text,allowed_evidence_schemas text[]);
INSERT INTO private.lf_event_type_contracts_v2 VALUES('ARTIFACT_RECONCILED',true,'OPERATIONAL',ARRAY['operational-event/v2']);
-- Explicit fixture doubles: Router, qualification/pin, event/authorization infrastructure not under test.
CREATE TABLE public.fixture_qualification(ok boolean);
INSERT INTO public.fixture_qualification VALUES(true);
CREATE FUNCTION public.lf_operation_revision_sha256_v1(text) RETURNS text LANGUAGE sql AS $$SELECT repeat('a',64)$$;
CREATE FUNCTION public.lf_creator_pinned_revision_read_v1(text) RETURNS text LANGUAGE sql AS $$SELECT repeat('a',64)$$;
CREATE FUNCTION public.lf_qualification_current_v1(text,text,text) RETURNS boolean LANGUAGE sql AS $$SELECT ok FROM public.fixture_qualification$$;
CREATE FUNCTION public.lf_router_profile_execution_handoff_validate_v1(jsonb,text,text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"valid":true}'::jsonb$$;
CREATE FUNCTION public.lf_router_governed_caller_route_v1(jsonb,text,text) RETURNS jsonb LANGUAGE sql AS $$SELECT jsonb_build_object('status','ROUTER_REDERIVED','caller_code','CALLER-GHA-NATIVE-PROFILE-CREATE-V1','router_result',jsonb_build_object('status','READY_TO_EXECUTE','operation_code','CREACION_PERFIL_LF','action_code','PROFILE_CREATE'),'semantic_request',jsonb_build_object('positive_target_refs',jsonb_build_array($2)),'semantic_receipt_sha256',repeat('c',64),'downstream_execution_allowed',false)$$;
CREATE FUNCTION public.lf_skill_rule_child_readback_v1(text,text,text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
CREATE FUNCTION private.lf_component_handoff_requested_v1(jsonb) RETURNS boolean LANGUAGE sql AS $$SELECT false$$;
CREATE FUNCTION public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
CREATE OR REPLACE FUNCTION public.fn_lf_operation_reserve_execution_v1(p_execution_id text, p_operation_code text, p_target_type text, p_target_code text, p_idempotency_key text, p_request_sha256 text, p_actor_execution_id text, p_target_repo text DEFAULT NULL::text, p_target_path text DEFAULT NULL::text, p_manifest jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  v_row public.lf_operation_execution%rowtype;
  v_inserted boolean := false;
begin
  if btrim(coalesce(p_execution_id,''))='' then raise exception 'INVALID_EXECUTION_ID'; end if;
  if btrim(coalesce(p_operation_code,''))='' then raise exception 'INVALID_OPERATION_CODE'; end if;
  if btrim(coalesce(p_target_type,''))='' or btrim(coalesce(p_target_code,''))='' then raise exception 'INVALID_TARGET'; end if;
  if btrim(coalesce(p_idempotency_key,''))='' or length(p_idempotency_key)>200 then raise exception 'INVALID_IDEMPOTENCY_KEY'; end if;
  if coalesce(p_request_sha256,'') !~ '^[0-9a-f]{64}$' then raise exception 'INVALID_REQUEST_SHA256'; end if;
  if btrim(coalesce(p_actor_execution_id,''))='' then raise exception 'INVALID_ACTOR_EXECUTION_ID'; end if;
  if p_manifest is null or jsonb_typeof(p_manifest)<>'object' then raise exception 'INVALID_MANIFEST'; end if;

  insert into public.lf_operation_execution(
    execution_id,operation_code,target_type,target_code,target_repo,target_path,
    idempotency_key,request_sha256,manifest,created_by_execution_id
  ) values (
    p_execution_id,p_operation_code,p_target_type,p_target_code,p_target_repo,p_target_path,
    p_idempotency_key,p_request_sha256,p_manifest,p_actor_execution_id
  )
  on conflict (operation_code,idempotency_key) where idempotency_key is not null do nothing
  returning * into v_row;

  if v_row.execution_id is not null then
    v_inserted := true;
  else
    select * into v_row
    from public.lf_operation_execution
    where operation_code=p_operation_code and idempotency_key=p_idempotency_key;
  end if;

  if v_row.execution_id is null then raise exception 'IDEMPOTENCY_RESERVATION_UNAVAILABLE'; end if;
  if v_row.request_sha256 is distinct from p_request_sha256 then
    raise exception 'IDEMPOTENCY_KEY_REUSED_WITH_DIFFERENT_REQUEST';
  end if;
  if v_row.target_type is distinct from p_target_type
     or v_row.target_code is distinct from p_target_code
     or v_row.target_repo is distinct from p_target_repo
     or v_row.target_path is distinct from p_target_path then
    raise exception 'IDEMPOTENCY_REPLAY_TARGET_MISMATCH';
  end if;

  return jsonb_build_object(
    'result',case when v_inserted then 'RESERVED_NEW_EXECUTION' else 'REPLAY_EXISTING_EXECUTION' end,
    'execution_id',v_row.execution_id,
    'operation_code',v_row.operation_code,
    'idempotency_key',v_row.idempotency_key,
    'request_sha256',v_row.request_sha256,
    'status',v_row.status,
    'dispatch_permitted',v_inserted
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.lf_profile_continuity_qualification_read_v1(p_execution_id text, p_revision_sha256 text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE e public.lf_operation_execution%rowtype; a public.lf_operation_execution%rowtype; b jsonb;
BEGIN
 IF coalesce(p_revision_sha256,'') !~ '^[0-9a-f]{64}$' THEN RETURN false; END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.status IS DISTINCT FROM 'IN_PROGRESS'
 OR e.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF' OR e.target_type IS DISTINCT FROM 'PERFIL'
 OR e.target_repo IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch'
 OR coalesce(e.target_path,'') !~ '^profiles/[a-z0-9][a-z0-9_-]*$'
 OR e.manifest->'production_authorized' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'runtime_enabled' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'github_write_executed' IS DISTINCT FROM 'false'::jsonb THEN RETURN false; END IF;
 b:=e.manifest->'creator_continuity_binding';
 IF b->>'schema_version' IS DISTINCT FROM 'LF_CREATOR_CONTINUITY_BINDING_V1'
 OR b->>'execution_id' IS DISTINCT FROM e.execution_id OR b->>'operation_code' IS DISTINCT FROM e.operation_code
 OR b->>'target_code' IS DISTINCT FROM e.target_code OR b->>'target_path' IS DISTINCT FROM e.target_path
 OR b->>'repository' IS DISTINCT FROM e.target_repo
 OR b->>'historical_parent_execution_id' IS DISTINCT FROM e.created_by_execution_id
 OR b->>'scope' IS DISTINCT FROM 'PREWRITE_EVIDENCE_ONLY'
 OR b->>'caller_method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
 OR b->>'workflow_ref' IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main'
 OR b->'github_write_allowed' IS DISTINCT FROM 'false'::jsonb
 OR b->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
 OR b->'production_authorized' IS DISTINCT FROM 'false'::jsonb
 OR coalesce(b->>'candidate_tree','') !~ '^[0-9a-f]{40}$'
 OR b->>'candidate_tree' IS DISTINCT FROM e.manifest#>>'{documentary_preflight,candidate_source_tree_sha}'
 OR b->>'operation_revision_sha256' IS DISTINCT FROM p_revision_sha256 THEN RETURN false; END IF;
 SELECT * INTO a FROM public.lf_operation_execution WHERE execution_id=b->>'bound_by_execution_id';
 IF NOT FOUND OR a.status IS DISTINCT FROM 'COMPLETED'
 OR a.operation_code IS DISTINCT FROM 'ACTUALIZACION_DB_LF' OR a.target_type IS DISTINCT FROM 'MIGRATION'
 OR a.target_repo IS DISTINCT FROM e.target_repo
 OR NOT (
   coalesce(a.target_code,'') ~ '^[0-9]{14}_lf_profile_creation_continuity_binding_v1$'
   OR (
    (a.target_code IS NOT DISTINCT FROM '20261207185300_lf_profile_creation_continuity_binding_003_v1'
     OR (coalesce(a.target_code,'') ~ '^[0-9]{14}_lf_profile_creation_phase4_judges_v1$'
       AND a.manifest->>'pr' IS NOT DISTINCT FROM '5396'
       AND e.execution_id='EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-004'
       AND b->>'predecessor_execution_id' IS NOT DISTINCT FROM 'EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261207-003'
       AND e.manifest->'historical_step_approvals_transfer' IS NOT DISTINCT FROM 'false'::jsonb))
    AND a.execution_id IS NOT DISTINCT FROM e.created_by_execution_id
    AND jsonb_typeof(b->'predecessor_execution_id') IS NOT DISTINCT FROM 'string'
    AND b->>'predecessor_execution_id' IS NOT DISTINCT FROM e.manifest->>'supersedes_execution'
    AND b->'historical_step_approvals_transfer' IS NOT DISTINCT FROM 'false'::jsonb
    AND coalesce(b->>'predecessor_ledger_sha256','') ~ '^[0-9a-f]{64}$'
    AND b->>'predecessor_ledger_sha256' IS NOT DISTINCT FROM e.manifest->>'predecessor_ledger_sha256'
   )
 )
 OR a.target_path IS DISTINCT FROM 'supabase/migrations/'||a.target_code||'.sql'
 OR a.manifest->>'producer' IS DISTINCT FROM 'lf-migration-merge-train'
 OR a.execution_id IS DISTINCT FROM concat('EXEC-DB-TRAIN-PR',a.manifest->>'pr','-',left(a.target_code,14),'-R',a.manifest->>'train_run_id')
 OR a.manifest#>>'{router_authority_receipt,execution_id}' IS DISTINCT FROM a.execution_id
 OR a.manifest#>>'{router_authority_receipt,target_code}' IS DISTINCT FROM a.target_code
 OR coalesce(a.manifest#>>'{router_authority_receipt,fingerprint_sha256}','') !~ '^[0-9a-f]{64}$'
 THEN RETURN false; END IF;
 IF public.lf_creator_pinned_revision_read_v1(p_execution_id) IS DISTINCT FROM p_revision_sha256
 THEN RETURN false; END IF;
 RETURN public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',p_revision_sha256) IS TRUE;
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_profile_creation_begin_v1(p_execution_id text, p_target_code text, p_target_repo text, p_package_root text, p_request_sha256 text, p_idempotency_key text, p_actor_execution_id text, p_manifest jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  r jsonb;
  x public.lf_operation_execution%rowtype;
  actor public.lf_operation_execution%rowtype;
  st public.lf_operation_steps%rowtype;
  b public.lf_operation_step_judge_bindings%rowtype;
  oc public.lf_operation_contracts%rowtype;
  existing public.lf_operation_execution_steps%rowtype;
  route_count int;
  primary_count int;
  supplement_count int;
  ep jsonb;
begin
  if btrim(coalesce(p_execution_id,''))='' or btrim(coalesce(p_target_code,''))=''
     or btrim(coalesce(p_target_repo,''))='' or btrim(coalesce(p_package_root,''))=''
     or coalesce(p_request_sha256,'') !~ '^[0-9a-f]{64}$'
     or btrim(coalesce(p_idempotency_key,''))='' or btrim(coalesce(p_actor_execution_id,''))=''
     or p_manifest is null or jsonb_typeof(p_manifest)<>'object' then raise exception 'LF_PROFILE_CREATION_BEGIN_INPUT_INVALID'; end if;
  if p_target_code !~ '^PERFIL-[A-Z0-9-]+-LF$' then raise exception 'LF_PROFILE_CREATION_TARGET_CODE_INVALID:%',p_target_code; end if;
  if p_target_repo <> 'cristhianlujan/claude-persona-lf-patch' then raise exception 'LF_PROFILE_CREATION_REPO_INVALID'; end if;
  if p_package_root !~ '^profiles/[a-z0-9][a-z0-9_/-]*$' or position('..' in p_package_root)>0 then raise exception 'LF_PROFILE_CREATION_PACKAGE_ROOT_INVALID'; end if;

  select * into actor from public.lf_operation_execution where execution_id=p_actor_execution_id;
  if not found or actor.status<>'IN_PROGRESS' then raise exception 'LF_PROFILE_CREATION_PARENT_EXECUTION_INVALID'; end if;

  select count(*) into route_count from public.lf_router_action_registry where asset_type='PERFIL' and action_code='PROFILE_CREATE' and operation_code='CREACION_PERFIL_LF' and status='ACTIVE' and write_allowed is true;
  if route_count<>1 then raise exception 'LF_PROFILE_CREATION_ROUTE_NOT_ACTIVE:%',route_count; end if;
  if not exists(select 1 from public.lf_operation_registry where operation_code='CREACION_PERFIL_LF' and applies_to_asset_type='PERFIL' and lifecycle_state_code='OP_OPERATIONAL') then raise exception 'LF_PROFILE_CREATION_OPERATION_NOT_OPERATIONAL'; end if;

  select count(*) into primary_count from public.lf_operation_contracts where operation_code='CREACION_PERFIL_LF' and status='ACTIVE_ENFORCEMENT' and contract_code='CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.1';
  select count(*) into supplement_count from public.lf_operation_contracts where operation_code='CREACION_PERFIL_LF' and status='ACTIVE_ENFORCEMENT' and contract_code='CONTRACT-CREACION-PERFIL-LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1';
  if primary_count<>1 or supplement_count<>1 then raise exception 'LF_PROFILE_CREATION_CONTRACT_ROLES_INVALID:primary=% supplement=%',primary_count,supplement_count; end if;
  select * into oc from public.lf_operation_contracts where operation_code='CREACION_PERFIL_LF' and status='ACTIVE_ENFORCEMENT' and contract_code='CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.1';

  r:=public.fn_lf_operation_reserve_execution_v1(
    p_execution_id,'CREACION_PERFIL_LF','PERFIL',p_target_code,p_idempotency_key,p_request_sha256,p_actor_execution_id,p_target_repo,p_package_root,
    p_manifest || jsonb_build_object('contract_code',oc.contract_code,'contract_sha',oc.contract_sha,'supplemental_contract_code','CONTRACT-CREACION-PERFIL-LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1','parent_execution_id',p_actor_execution_id)
  );

  select * into x from public.lf_operation_execution where execution_id=r->>'execution_id' for update;
  if not found or x.operation_code<>'CREACION_PERFIL_LF' or x.target_type<>'PERFIL' or x.target_code is distinct from p_target_code or x.target_repo is distinct from p_target_repo or x.target_path is distinct from p_package_root or x.status<>'IN_PROGRESS' then raise exception 'LF_PROFILE_CREATION_EXECUTION_BINDING_MISMATCH'; end if;
  if public.lf_creator_pinned_revision_read_v1(x.execution_id) is null then raise exception 'CREATOR_EXECUTION_REVISION_INVALID'; end if;

  select * into st from public.lf_operation_steps where operation_code='CREACION_PERFIL_LF' and step_id='init_execution' and active=true;
  if not found then raise exception 'LF_PROFILE_CREATION_INIT_STEP_NOT_ACTIVE'; end if;
  select * into b from public.lf_operation_step_judge_bindings where operation_code='CREACION_PERFIL_LF' and step_id='init_execution' and step_order=st.step_order and status='ACTIVE_ENFORCEMENT';
  if not found then raise exception 'LF_PROFILE_CREATION_INIT_BINDING_NOT_ACTIVE'; end if;

  select * into existing from public.lf_operation_execution_steps where execution_id=x.execution_id and step_order=st.step_order;
  if found then
    if existing.step_id='init_execution' and existing.status=b.clean_result_value then return r || jsonb_build_object('init_step','ALREADY_RECORDED_IDEMPOTENT','next_step','router'); end if;
    raise exception 'LF_PROFILE_CREATION_INIT_STEP_CONFLICT';
  end if;

  ep:=jsonb_build_object(
    'execution_row_created',true,'execution_id',x.execution_id,'operation_code','CREACION_PERFIL_LF','target_type','PERFIL','status',x.status,
    'target_code',p_target_code,'target_repo',p_target_repo,'target_path',p_package_root,'parent_execution_id',p_actor_execution_id,
    'assertions_checked',jsonb_build_array('execution_row_created','operation_code_exact','target_type_perfil','status_in_progress'),
    'hard_fails_checked','[]'::jsonb,'blocking_findings','[]'::jsonb,'return_to_worker_reasons','[]'::jsonb,
    'step_result',b.clean_result_value,'blocking_codes','[]'::jsonb,'mini_judge_code',b.judge_code,'mini_judge_result',b.clean_result_value,'recorded_by_rpc','lf_profile_creation_begin_v1'
  );

  insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
  values(x.execution_id,st.step_order,'init_execution',b.clean_result_value,format('supabase://public/lf_operation_execution/%s',x.execution_id),ep,'Initialized transactionally by governed Profile Creation begin RPC.',p_actor_execution_id);

  select * into existing from public.lf_operation_execution_steps where execution_id=x.execution_id and step_order=st.step_order and step_id='init_execution';
  if not found or existing.status<>b.clean_result_value then raise exception 'LF_PROFILE_CREATION_BEGIN_READBACK_FAILED'; end if;

  return r || jsonb_build_object('init_step','RECORDED','contract_code',oc.contract_code,'contract_sha',oc.contract_sha,'supplemental_contract_code','CONTRACT-CREACION-PERFIL-LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1','next_step','router');
end;
$function$;

CREATE OR REPLACE FUNCTION public.lf_skill_child_caller_manifest_v1(p_skill text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
 select coalesce((select jsonb_build_object('governed_caller_method',c.child_caller->>'method','caller_repository',c.child_caller->>'repository','caller_workflow_ref',c.child_caller->>'workflow_ref')
                  from public.lf_skill_catalog_v1 c where c.skill_code=p_skill and c.child_caller is not null), '{}'::jsonb);
$function$;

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
$function$;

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
              when v_prior.status='COMPLETED' and p_skill='LF_JUDGE_UPDATER' and private.lf_component_handoff_requested_v1(par.manifest->'router_profile_handoff') then 'CONTINUE_GOVERNED_DB_EFFECT_OR_VERIFY_TRAIN_BEFORE_PROFILE_CLOSE'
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
  return jsonb_build_object('status','COMPLETED','skill_run_id',v_run,'output',v_out,'evidence_ref',v_ev,'next_action',CASE WHEN p_skill='LF_JUDGE_UPDATER' AND private.lf_component_handoff_requested_v1(par.manifest->'router_profile_handoff') THEN 'CONTINUE_GOVERNED_DB_EFFECT_OR_VERIFY_TRAIN_BEFORE_PROFILE_CLOSE' ELSE 'CONTINUE_PROFILE' END) || CASE WHEN p_skill='LF_JUDGE_UPDATER' AND private.lf_component_handoff_requested_v1(par.manifest->'router_profile_handoff') THEN jsonb_build_object('effect_verified',false,'workflow_completed',false,'required_effect_operation','ACTUALIZACION_DB_LF') ELSE '{}'::jsonb END;
end $function$;
-- Isolated test doubles for Train authority and creation admission; no production calls.
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(text) RETURNS jsonb LANGUAGE sql AS $fixture$SELECT jsonb_build_object('code','ROUTER_DOWNSTREAM_AUTHORITY_VALID')$fixture$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest) VALUES
 ('EXEC-DB-TRAIN-PR9999-20261209102500-R12345','ACTUALIZACION_DB_LF','MIGRATION','20261209102500_lf_open_successor_execution_v1','cristhianlujan/claude-persona-lf-patch','supabase/migrations/20261209102500_lf_open_successor_execution_v1.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":9999,"train_run_id":"12345"}'),
 ('FIXTURE-CREATOR','CREACION_SKILL_LF','SKILL','LF_SKILL_OPEN_SUCCESSOR_EXECUTION','cristhianlujan/claude-persona-lf-patch','skills/lf_skill_open_successor_execution','IN_PROGRESS','{"automatic_impact":"BLOQUEADO","runtime_enabled":false,"production_impact":false}');
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload) VALUES
 ('FIXTURE-CREATOR',25,'github_readback','STEP_CLEAN_PASS','{"sha_match_status":"PASS","readback_files":[{"path":"skills/lf_skill_open_successor_execution/SKILL.md","file_sha":"123e8b20eceed95783a22e46348f706adf974905"}]}'),
 ('FIXTURE-CREATOR',26,'contract_judge','STEP_CLEAN_PASS','{}');
INSERT INTO public.lf_profile_write_authority_v1(profile_code,operation_code,status,self_update_allowed) VALUES('PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','CREACION_PERFIL_LF','ACTIVE',false);
\ir migration_body.sql

INSERT INTO public.lf_router_action_registry(asset_type,action_code,operation_code,status,write_allowed) VALUES('PERFIL','PROFILE_CREATE','CREACION_PERFIL_LF','ACTIVE',true);
INSERT INTO public.lf_operation_registry(operation_code,applies_to_asset_type,lifecycle_state_code) VALUES('CREACION_PERFIL_LF','PERFIL','OP_OPERATIONAL');
INSERT INTO public.lf_operation_contracts(operation_code,status,contract_code,contract_sha) VALUES
 ('CREACION_PERFIL_LF','ACTIVE_ENFORCEMENT','CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.1',repeat('b',64)),
 ('CREACION_PERFIL_LF','ACTIVE_ENFORCEMENT','CONTRACT-CREACION-PERFIL-LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1',repeat('b',64));
INSERT INTO public.lf_operation_steps(operation_code,step_id,step_order,execution_order,active,required) VALUES ('CREACION_PERFIL_LF','init_execution',0,0,true,true),
('CREACION_PERFIL_LF','router',1,10,true,true),
('CREACION_PERFIL_LF','operational_source',2,20,true,true),
('CREACION_PERFIL_LF','repo_matrix_read',3,40,true,true),
('CREACION_PERFIL_LF','contract_read',4,50,true,true),
('CREACION_PERFIL_LF','repo_inventory_full',5,60,true,true),
('CREACION_PERFIL_LF','destination_validate',6,70,true,true),
('CREACION_PERFIL_LF','creator_asset',7,30,true,true),
('CREACION_PERFIL_LF','intake',8,80,true,true),
('CREACION_PERFIL_LF','duplicate_check',9,90,true,true),
('CREACION_PERFIL_LF','classification',10,100,true,true),
('CREACION_PERFIL_LF','generic_vs_specific',11,110,true,true),
('CREACION_PERFIL_LF','research_pack',12,120,true,true),
('CREACION_PERFIL_LF','research_to_rules_matrix',13,130,true,true),
('CREACION_PERFIL_LF','decision_matrix',14,140,true,true),
('CREACION_PERFIL_LF','canonical_design',15,150,true,true),
('CREACION_PERFIL_LF','operational_evidence_pack_check',16,160,true,true),
('CREACION_PERFIL_LF','step_depth_validation',31,170,true,true);
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_id,step_order,status,clean_result_value,judge_code) SELECT operation_code,step_id,step_order,'ACTIVE_ENFORCEMENT','STEP_CLEAN_PASS','FIXTURE-JUDGE' FROM public.lf_operation_steps;

INSERT INTO public.lf_profile_selection_registry_v1(profile_code,descriptor_status) VALUES('PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','CURRENT');
INSERT INTO public.lf_profile_selector_policy_v1(profile_code,channels) VALUES('PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF',ARRAY['PROGRAMACION']);
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,request_sha256,manifest) VALUES('FIXTURE-PARENT','EJECUCION_PERFIL_LF','PERFIL','PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF',encode(extensions.digest(convert_to('fixture request','UTF8'),'sha256'),'hex'),jsonb_build_object('executor_mode','GPT_NATIVE','read_only',true,'no_write',true,'governed_repair_write',false,'promotion_allowed',false,'router_profile_handoff',jsonb_build_object('profile_code','PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','business','LF','channel','PROGRAMACION','literal_request','fixture request','request_sha256',encode(extensions.digest(convert_to('fixture request','UTF8'),'sha256'),'hex'),'scope',jsonb_build_object('target_type','SKILL'),'router_authorization_receipt',jsonb_build_object('profile_execution_allowed',true,'effect_authority',false))));
CREATE FUNCTION public.fixture_input(p text,t text,path text,reason text DEFAULT 'fixture') RETURNS jsonb LANGUAGE sql AS $$
SELECT jsonb_build_object('predecessor_execution_id',p,'reason',reason,'candidate',jsonb_build_object('branch','lf/candidate/fixture','commit_sha',repeat('1',40),'tree',repeat('2',40)),'_trusted',jsonb_build_object('predecessor_execution_id',p,'target_code',t,'target_path',path,'main_sha',repeat('3',40),'caller',jsonb_build_object('method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1','native_method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1','repository','cristhianlujan/claude-persona-lf-patch','workflow_ref','cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main','workflow_sha',repeat('4',40),'run_id','12345'),'candidate_proof',jsonb_build_object('branch','lf/candidate/fixture','commit_sha',repeat('1',40),'tree',repeat('2',40),'ref_stable',true,'tree_truncated',false,'root_tree_sha',repeat('5',40),'profiles_tree_sha',repeat('6',40),'target_path',path),'main_proof',jsonb_build_object('main_sha',repeat('3',40),'ref_stable',true,'tree_truncated',false,'root_tree_sha',repeat('7',40),'profiles_tree_sha',repeat('8',40),'target_path',path,'profile_tree_sha',repeat('9',40))))$$;
CREATE FUNCTION public.fixture_prior(p text,t text,path text) RETURNS void LANGUAGE plpgsql AS $$BEGIN
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,request_sha256,manifest,created_by_execution_id) VALUES(p,'CREACION_PERFIL_LF','PERFIL',t,'cristhianlujan/claude-persona-lf-patch',path,repeat('e',64),jsonb_build_object('production_authorized',false,'runtime_enabled',false,'promotion_authorized',false,'github_write_executed',false,'runtime_write_executed',false,'automatic_impact_authorized',false,'lifecycle_decision_number',139,'documentary_preflight',jsonb_build_object('profile_source_tree_sha',repeat('9',40),'candidate_source_tree_sha',repeat('2',40))),'FIXTURE-PARENT');
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload,created_by_execution_id) VALUES(p,0,'init_execution','STEP_CLEAN_PASS','{}','FIXTURE-PARENT');
END$$;
CREATE FUNCTION public.fixture_assert(ok boolean,tag text) RETURNS void LANGUAGE plpgsql AS $$BEGIN IF ok IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAILED:%',tag; END IF; RAISE NOTICE 'PASS:%',tag; END$$;
SELECT public.fixture_prior('EXEC-FIXTURE-ALPHA-004','PERFIL-FIXTURE-ALPHA-LF','profiles/alpha');
SELECT public.fixture_prior('EXEC-FIXTURE-BETA-006','PERFIL-FIXTURE-BETA-LF','profiles/beta');
SELECT public.fixture_prior('EXEC-FIXTURE-GAMMA-002','PERFIL-FIXTURE-GAMMA-LF','profiles/gamma');
SELECT public.fixture_assert(public.lf_skill_h_open_successor_propose_v1(public.fixture_input('EXEC-SKILL-AAAAAAAAAAAAAAAA','PERFIL-X-LF','profiles/x'))->>'successor_execution_id'='EXEC-SKILL-AAAAAAAAAAAAAAAA-001','INITIAL_ID');
SELECT public.fixture_assert(public.lf_skill_h_open_successor_propose_v1(public.fixture_input('EXEC-FIXTURE-ALPHA-004','PERFIL-FIXTURE-ALPHA-LF','profiles/alpha'))->>'successor_execution_id'='EXEC-FIXTURE-ALPHA-005','NUMERIC_ID');
CREATE TEMP TABLE fixture_out AS SELECT public.lf_skill_invoke_v1('LF_SKILL_OPEN_SUCCESSOR_EXECUTION','FIXTURE-PARENT',public.fixture_input('EXEC-FIXTURE-ALPHA-004','PERFIL-FIXTURE-ALPHA-LF','profiles/alpha')) AS r;
TABLE fixture_out;
SELECT public.fixture_assert((SELECT r->>'status'='COMPLETED' AND r->>'child_execution_id'='EXEC-FIXTURE-ALPHA-005' FROM fixture_out),'INVOKER_OPENS_GENERIC_CHILD');
SELECT public.fixture_assert(public.lf_skill_invoke_v1('LF_SKILL_OPEN_SUCCESSOR_EXECUTION','FIXTURE-PARENT',jsonb_set(public.fixture_input('EXEC-FIXTURE-ALPHA-004','PERFIL-FIXTURE-ALPHA-LF','profiles/alpha'),'{_trusted,caller,run_id}','"67890"'::jsonb))->>'child_execution_id'='EXEC-FIXTURE-ALPHA-005','RETRY_NEW_OIDC_RUN');
SELECT public.fixture_assert((SELECT status='SUPERSEDED' FROM public.lf_operation_execution WHERE execution_id='EXEC-FIXTURE-ALPHA-004'),'PREDECESSOR_SUPERSEDED');
SELECT public.fixture_assert((SELECT request_sha256=repeat('e',64) AND manifest->'historical_step_approvals_transfer'='false'::jsonb AND manifest->'lifecycle_decision_number'='139'::jsonb FROM public.lf_operation_execution WHERE execution_id='EXEC-FIXTURE-ALPHA-005'),'PRESERVE_REQUEST_AND_LIFECYCLE');
SELECT public.fixture_assert(public.lf_profile_continuity_qualification_read_v1('EXEC-FIXTURE-ALPHA-005',repeat('a',64)),'CONTINUITY');
SELECT public.fixture_assert(public.lf_skill_invoke_v1('LF_SKILL_OPEN_SUCCESSOR_EXECUTION','FIXTURE-PARENT',public.fixture_input('EXEC-FIXTURE-ALPHA-004','PERFIL-FIXTURE-ALPHA-LF','profiles/alpha'))->>'child_execution_id'='EXEC-FIXTURE-ALPHA-005','EXACT_REPLAY');
SELECT public.fixture_assert(public.lf_skill_invoke_v1('LF_SKILL_OPEN_SUCCESSOR_EXECUTION','FIXTURE-PARENT',public.fixture_input('EXEC-FIXTURE-ALPHA-004','PERFIL-FIXTURE-ALPHA-LF','profiles/alpha','different reason'))->>'status'='BLOCKED','DUPLICATE_PREDECESSOR');
SELECT public.fixture_assert(public.lf_skill_invoke_v1('LF_SKILL_OPEN_SUCCESSOR_EXECUTION','FIXTURE-PARENT',jsonb_set(public.fixture_input('EXEC-FIXTURE-BETA-006','PERFIL-FIXTURE-BETA-LF','profiles/beta'),'{_trusted,candidate_proof,tree}',to_jsonb(repeat('f',40))))->>'blocking_code'='SUCCESSOR_TRUSTED_CANDIDATE_INVALID','WRONG_CANDIDATE_TREE');
SELECT public.fixture_assert(public.lf_skill_invoke_v1('LF_SKILL_OPEN_SUCCESSOR_EXECUTION','FIXTURE-PARENT',jsonb_set(public.fixture_input('EXEC-FIXTURE-BETA-006','PERFIL-FIXTURE-BETA-LF','profiles/beta'),'{_trusted,main_proof,profile_tree_sha}',to_jsonb(repeat('f',40))))->>'blocking_code'='SUCCESSOR_MAIN_BASELINE_DRIFT','MAIN_BASELINE_DRIFT');
UPDATE public.fixture_qualification SET ok=false;
SELECT public.fixture_assert(public.lf_skill_invoke_v1('LF_SKILL_OPEN_SUCCESSOR_EXECUTION','FIXTURE-PARENT',public.fixture_input('EXEC-FIXTURE-BETA-006','PERFIL-FIXTURE-BETA-LF','profiles/beta','stale'))->>'status'='BLOCKED','STALE_QUALIFICATION');
UPDATE public.fixture_qualification SET ok=true;
SELECT public.fixture_assert(public.lf_skill_invoke_v1('LF_SKILL_OPEN_SUCCESSOR_EXECUTION','FIXTURE-PARENT',public.fixture_input('EXEC-FIXTURE-BETA-006','PERFIL-FIXTURE-BETA-LF','profiles/beta'))->>'child_execution_id'='EXEC-FIXTURE-BETA-007','SECOND_GENERIC_TARGET');
SELECT public.fixture_assert((SELECT count(*)=3 FROM public.lf_skill_invocation_v1 WHERE skill_code='LF_SKILL_OPEN_SUCCESSOR_EXECUTION' AND status='BLOCKED' AND output->>'predecessor_execution_id'='EXEC-FIXTURE-BETA-006'),'REJECTED_ATTEMPTS_PRESERVED');
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload,created_by_execution_id) VALUES('EXEC-FIXTURE-GAMMA-002',24,'github_write','STEP_CLEAN_PASS','{}','FIXTURE-PARENT');
SELECT public.fixture_assert(public.lf_skill_invoke_v1('LF_SKILL_OPEN_SUCCESSOR_EXECUTION','FIXTURE-PARENT',public.fixture_input('EXEC-FIXTURE-GAMMA-002','PERFIL-FIXTURE-GAMMA-LF','profiles/gamma'))->>'status'='BLOCKED','PREDECESSOR_WRITE_BLOCKED');
CREATE TEMP TABLE fixture_expected AS SELECT jsonb_build_object('operation_code','CREACION_PERFIL_LF','target_type','PERFIL','target_code','PERFIL-FIXTURE-ALPHA-LF','target_path','profiles/alpha','predecessor_execution_id','EXEC-FIXTURE-ALPHA-004','terminal_milestone','SUCCESSOR_OPENED_REPLAY_VERIFIED','last_required_replay_order',170) x;
SELECT public.fixture_assert(NOT public.lf_open_successor_effect_readback_v1('EXEC-FIXTURE-ALPHA-005',(SELECT r->>'skill_run_id' FROM fixture_out),'FIXTURE-PARENT',(SELECT x FROM fixture_expected)),'OPENING_NOT_TERMINAL');
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,created_by_execution_id) SELECT 'EXEC-FIXTURE-ALPHA-005',step_order,step_id,'STEP_CLEAN_PASS','fixture://replayed','{}','FIXTURE-PARENT' FROM public.lf_operation_steps WHERE operation_code='CREACION_PERFIL_LF' AND execution_order BETWEEN 10 AND 160;
SELECT public.fixture_assert(NOT public.lf_open_successor_effect_readback_v1('EXEC-FIXTURE-ALPHA-005',(SELECT r->>'skill_run_id' FROM fixture_out),'FIXTURE-PARENT',(SELECT x FROM fixture_expected)),'PARTIAL_REPLAY_BLOCKED');
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,created_by_execution_id) SELECT 'EXEC-FIXTURE-ALPHA-005',step_order,step_id,'STEP_CLEAN_PASS','fixture://replayed','{}','FIXTURE-PARENT' FROM public.lf_operation_steps WHERE operation_code='CREACION_PERFIL_LF' AND execution_order=170;
SELECT public.fixture_assert(public.lf_open_successor_effect_readback_v1('EXEC-FIXTURE-ALPHA-005',(SELECT r->>'skill_run_id' FROM fixture_out),'FIXTURE-PARENT',(SELECT x FROM fixture_expected)),'REPLAY_170_ACCEPTED');
SELECT public.fixture_assert(NOT public.lf_open_successor_effect_readback_v1('EXEC-FIXTURE-ALPHA-005',(SELECT r->>'skill_run_id' FROM fixture_out),'FIXTURE-PARENT',(SELECT x||'{"target_code":"PERFIL-FORGED-LF"}' FROM fixture_expected)),'WRONG_EFFECT_TARGET');

\if :{?successor_acl_test}
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest) VALUES
 ('EXEC-DB-TRAIN-PR9998-20261209112700-R12346','ACTUALIZACION_DB_LF','MIGRATION','20261209112700_lf_open_successor_close_service_acl_v1','cristhianlujan/claude-persona-lf-patch','supabase/migrations/20261209112700_lf_open_successor_close_service_acl_v1.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":9998,"train_run_id":"12346"}');
SELECT public.fixture_assert(NOT has_function_privilege('service_role','public.lf_open_successor_effect_readback_v1(text,text,text,jsonb)','EXECUTE'),'PREVIOUS_ACL_DENIED');
\ir successor_acl_body.sql
GRANT USAGE ON SCHEMA extensions TO service_role;
GRANT SELECT ON public.lf_operation_execution,public.lf_operation_execution_steps,public.lf_operation_steps,public.lf_operation_step_judge_bindings,public.lf_skill_invocation_v1,public.lf_skill_selection_registry_v1,public.lf_eventos TO service_role;
GRANT SELECT ON fixture_out,fixture_expected TO service_role;
SET LOCAL ROLE service_role;
SELECT public.fixture_assert(public.lf_open_successor_effect_readback_v1('EXEC-FIXTURE-ALPHA-005',(SELECT r->>'skill_run_id' FROM fixture_out),'FIXTURE-PARENT',(SELECT x FROM fixture_expected)),'SERVICE_ROLE_REPLAY_EFFECT_ACCEPTED');
SELECT public.fixture_assert(NOT public.lf_open_successor_effect_readback_v1('EXEC-FIXTURE-ALPHA-005',(SELECT r->>'skill_run_id' FROM fixture_out),'FIXTURE-PARENT',(SELECT x||'{"target_code":"PERFIL-FORGED-LF"}' FROM fixture_expected)),'SERVICE_ROLE_WRONG_TARGET_BLOCKED');
RESET ROLE;
SELECT public.fixture_assert(NOT has_function_privilege('anon','public.lf_open_successor_effect_readback_v1(text,text,text,jsonb)','EXECUTE') AND NOT has_function_privilege('authenticated','public.lf_open_successor_effect_readback_v1(text,text,text,jsonb)','EXECUTE'),'PUBLIC_CONSUMERS_REMAIN_DENIED');
\endif
UPDATE public.lf_eventos SET payload=payload||'{"historical_step_approvals_transfer":true}' WHERE payload->>'successor_execution_id'='EXEC-FIXTURE-ALPHA-005';
SELECT public.fixture_assert(NOT public.lf_open_successor_effect_readback_v1('EXEC-FIXTURE-ALPHA-005',(SELECT r->>'skill_run_id' FROM fixture_out),'FIXTURE-PARENT',(SELECT x FROM fixture_expected)),'EVENT_TAMPER_BLOCKED');
SELECT 'PASS_SUCCESSOR_PG17_FIXTURE_ROLLBACK' AS result;
ROLLBACK;
