-- Sandbox-only candidate consumer adaptation. Preserve ACLs, all other source and qualification/structure guards.
DO $guard$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_creator_pin_bind_v1(text,text,text)'::regprocedure) IS DISTINCT FROM '52f374c5b546ad1faebfcb8d52a49a51' THEN RAISE EXCEPTION 'CREATOR_HOMOLOGATION_PREIMAGE_DRIFT:lf_creator_pin_bind_v1'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_creator_pinned_context_v1(text)'::regprocedure) IS DISTINCT FROM 'c0bf5c8f417975cd5b72befcf5e54ebf' THEN RAISE EXCEPTION 'CREATOR_HOMOLOGATION_PREIMAGE_DRIFT:lf_creator_pinned_context_v1'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)'::regprocedure) IS DISTINCT FROM '22ded63e6466cfd1cf5b61991045f87a' THEN RAISE EXCEPTION 'CREATOR_HOMOLOGATION_PREIMAGE_DRIFT:lf_profile_creation_begin_v1'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION public.lf_creator_pin_bind_v1(p_execution_id text, p_revision text, p_source text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; m jsonb; h public.lf_creator_revision_history_v1%ROWTYPE; k public.lf_creator_execution_revision_pin_v1%ROWTYPE;
BEGIN
 SELECT * INTO STRICT e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF e.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF' OR e.target_type IS DISTINCT FROM (SELECT r.applies_to_asset_type FROM public.lf_operation_registry r WHERE r.operation_code=e.operation_code) OR e.status IS DISTINCT FROM 'IN_PROGRESS'
 OR p_source IS NULL OR p_source NOT IN ('NEW_EXECUTION','HISTORICAL_AUTHENTICATED_GRANT') OR p_revision IS NULL
 OR (e.manifest ? 'creator_continuity_binding' AND e.manifest#>>'{creator_continuity_binding,operation_revision_sha256}' IS DISTINCT FROM p_revision)
 THEN RAISE EXCEPTION 'CREATOR_EXECUTION_REVISION_INVALID'; END IF;
 m:=public.lf_creator_current_revision_material_v1();
 IF m->>'revision_sha256' IS DISTINCT FROM p_revision OR public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') IS DISTINCT FROM p_revision
 OR public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',p_revision) IS NOT TRUE
 THEN RAISE EXCEPTION 'CREATOR_EXECUTION_REVISION_INVALID'; END IF;
 INSERT INTO public.lf_creator_revision_history_v1(revision_sha256,revision_payload,structure_sha256)
 VALUES(p_revision,m->'revision_payload',m->>'structure_sha256') ON CONFLICT(revision_sha256) DO NOTHING;
 SELECT * INTO STRICT h FROM public.lf_creator_revision_history_v1 WHERE revision_sha256=p_revision;
 IF h.revision_payload IS DISTINCT FROM m->'revision_payload' OR h.structure_sha256 IS DISTINCT FROM m->>'structure_sha256' THEN RAISE EXCEPTION 'CREATOR_REVISION_HISTORY_CONFLICT'; END IF;
 INSERT INTO public.lf_creator_execution_revision_pin_v1(execution_id,revision_sha256,identity_sha256,pin_source,evaluator_pins)
 SELECT e.execution_id,p_revision,public.lf_creator_execution_identity_v1(e),p_source,
        CASE WHEN p_source='NEW_EXECUTION' THEN private.lf_component_capture_pins_v1('EVALUATOR',e.operation_code,m->'revision_payload'->'judges') END
 WHERE NOT EXISTS (SELECT 1 FROM public.lf_creator_execution_revision_pin_v1 WHERE execution_id=e.execution_id)
 ON CONFLICT(execution_id) DO NOTHING;
 SELECT * INTO STRICT k FROM public.lf_creator_execution_revision_pin_v1 WHERE execution_id=e.execution_id;
 IF k.revision_sha256 IS DISTINCT FROM p_revision OR k.identity_sha256 IS DISTINCT FROM public.lf_creator_execution_identity_v1(e)
 THEN RAISE EXCEPTION 'CREATOR_EXECUTION_REPIN_FORBIDDEN'; END IF;
END $function$;

CREATE OR REPLACE FUNCTION public.lf_creator_pinned_context_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; k public.lf_creator_execution_revision_pin_v1%ROWTYPE; h public.lf_creator_revision_history_v1%ROWTYPE; m jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF' OR NOT (
 e.status='IN_PROGRESS' OR (e.status='CONTROLLED_READ_ONLY_PASS' AND EXISTS(
 SELECT 1 FROM public.lf_operation_execution_steps es WHERE es.execution_id=e.execution_id AND es.step_id='close' AND es.status='STEP_CLEAN_PASS'))
 ) THEN RETURN NULL; END IF;
 -- The original recorders restrict CONTROLLED_READ_ONLY_PASS to report_output only.
 -- Legacy unpinned records fail closed; no fabricated historical revision.
 SELECT * INTO k FROM public.lf_creator_execution_revision_pin_v1 WHERE execution_id=p_execution_id;
 IF NOT FOUND OR k.identity_sha256 IS DISTINCT FROM public.lf_creator_execution_identity_v1(e) THEN RETURN NULL; END IF;
 IF e.manifest ? 'creator_continuity_binding' AND e.manifest#>>'{creator_continuity_binding,operation_revision_sha256}' IS DISTINCT FROM k.revision_sha256 THEN RETURN NULL; END IF;
 SELECT * INTO h FROM public.lf_creator_revision_history_v1 WHERE revision_sha256=k.revision_sha256;
 IF NOT FOUND OR h.revision_sha256 IS DISTINCT FROM encode(extensions.digest(convert_to(h.revision_payload::text,'UTF8'),'sha256'),'hex') THEN RETURN NULL; END IF;
 IF e.target_type IS DISTINCT FROM h.revision_payload#>>'{registry,applies_to_asset_type}' THEN RETURN NULL; END IF;
 m:=public.lf_creator_current_revision_material_v1();
 IF (h.structure_sha256 IS DISTINCT FROM m->>'structure_sha256' AND NOT (h.structure_sha256='e241d16a8e48597b5105d80f257822162a5ab165ebf48fb554645029e2065ca1' AND m->>'structure_sha256'='a725d06f19ca43880391075726450dfdc3ce1236cd9385a5afdeb24cb30a863b')) OR public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',h.revision_sha256) IS NOT TRUE THEN RETURN NULL; END IF;
 IF private.lf_component_base_revoked_v1('EVALUATOR',e.operation_code,h.revision_payload->'judges',coalesce(k.evaluator_pins,'{}'::jsonb)) IS NOT NULL THEN RETURN NULL; END IF;
 IF k.evaluator_pins IS NOT NULL AND k.evaluator_pins <> '{}'::jsonb THEN
  m := private.lf_component_resolve_pins_v1('EVALUATOR',h.revision_payload->'judges',k.evaluator_pins);
  IF m IS NULL THEN RETURN NULL; END IF;
  RETURN jsonb_build_object('revision_sha256',h.revision_sha256,'revision_payload',h.revision_payload,
                            'effective_judges',m,'evaluator_pins',k.evaluator_pins);
 END IF;
 RETURN jsonb_build_object('revision_sha256',h.revision_sha256,'revision_payload',h.revision_payload);
END $function$;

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
  v_entity_type text;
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

  select applies_to_asset_type into v_entity_type from public.lf_operation_registry where operation_code='CREACION_PERFIL_LF' and lifecycle_state_code='OP_OPERATIONAL';
  if coalesce(v_entity_type,'') !~ '^[A-Z][A-Z0-9_]*$' then raise exception 'LF_PROFILE_CREATION_OPERATION_NOT_OPERATIONAL'; end if;
  select count(*) into route_count from public.lf_router_action_registry where asset_type=v_entity_type and action_code='PROFILE_CREATE' and operation_code='CREACION_PERFIL_LF' and status='ACTIVE' and write_allowed is true;
  if route_count<>1 then raise exception 'LF_PROFILE_CREATION_ROUTE_NOT_ACTIVE:%',route_count; end if;
  if not exists(select 1 from public.lf_operation_registry where operation_code='CREACION_PERFIL_LF' and applies_to_asset_type=v_entity_type and lifecycle_state_code='OP_OPERATIONAL') then raise exception 'LF_PROFILE_CREATION_OPERATION_NOT_OPERATIONAL'; end if;

  select count(*) into primary_count from public.lf_operation_contracts where operation_code='CREACION_PERFIL_LF' and status='ACTIVE_ENFORCEMENT' and allowed ? 'destination_selection';
  select count(*) into supplement_count from public.lf_operation_contracts where operation_code='CREACION_PERFIL_LF' and status='ACTIVE_ENFORCEMENT' and contract_code='CONTRACT-CREACION-PERFIL-LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1';
  if primary_count<>1 or supplement_count<>1 then raise exception 'LF_PROFILE_CREATION_CONTRACT_ROLES_INVALID:primary=% supplement=%',primary_count,supplement_count; end if;
  select * into oc from public.lf_operation_contracts where operation_code='CREACION_PERFIL_LF' and status='ACTIVE_ENFORCEMENT' and allowed ? 'destination_selection';
  if oc.allowed#>>'{destination_selection,schema_version}' is distinct from 'LF_OPERATION_DESTINATION_SELECTION_V1'
     or oc.allowed#>>'{destination_selection,entity_type}' is distinct from v_entity_type
     or not exists(select 1 from public.lf_operation_step_contracts c where c.operation_code=oc.operation_code and c.step_id='init_execution' and c.status='ACTIVE' and c.pass_condition->>'target_type_exact'=v_entity_type) then
    raise exception 'LF_PROFILE_CREATION_IDENTITY_CONTRACT_MISMATCH';
  end if;

  r:=public.fn_lf_operation_reserve_execution_v1(
    p_execution_id,'CREACION_PERFIL_LF',v_entity_type,p_target_code,p_idempotency_key,p_request_sha256,p_actor_execution_id,p_target_repo,p_package_root,
    p_manifest || jsonb_build_object('contract_code',oc.contract_code,'contract_sha',oc.contract_sha,'supplemental_contract_code','CONTRACT-CREACION-PERFIL-LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1','parent_execution_id',p_actor_execution_id)
  );

  select * into x from public.lf_operation_execution where execution_id=r->>'execution_id' for update;
  if not found or x.operation_code<>'CREACION_PERFIL_LF' or x.target_type is distinct from v_entity_type or x.target_code is distinct from p_target_code or x.target_repo is distinct from p_target_repo or x.target_path is distinct from p_package_root or x.status<>'IN_PROGRESS' then raise exception 'LF_PROFILE_CREATION_EXECUTION_BINDING_MISMATCH'; end if;
  if public.lf_creator_pinned_revision_read_v1(x.execution_id) is null then raise exception 'CREATOR_EXECUTION_REVISION_INVALID'; end if;

  select * into st from public.lf_operation_steps where operation_code='CREACION_PERFIL_LF' and step_id='init_execution' and active=true;
  if not found then raise exception 'LF_PROFILE_CREATION_INIT_STEP_NOT_ACTIVE'; end if;
  select * into b from public.lf_operation_step_judge_bindings where operation_code='CREACION_PERFIL_LF' and step_id='init_execution' and step_order=st.step_order and status='ACTIVE_ENFORCEMENT';
  if not found then raise exception 'LF_PROFILE_CREATION_INIT_BINDING_NOT_ACTIVE'; end if;
  if not exists(select 1 from public.lf_operation_judges j where j.operation_code=b.operation_code and j.judge_code=b.judge_code and j.status='ACTIVE_ENFORCEMENT' and j.pass_if is not distinct from jsonb_build_array('execution_row_created','operation_code_exact','target_type_matches_contract','status_in_progress')) then raise exception 'LF_PROFILE_CREATION_INIT_JUDGE_NOT_COMPATIBLE'; end if;

  select * into existing from public.lf_operation_execution_steps where execution_id=x.execution_id and step_order=st.step_order;
  if found then
    if existing.step_id='init_execution' and existing.status=b.clean_result_value then return r || jsonb_build_object('init_step','ALREADY_RECORDED_IDEMPOTENT','next_step','router'); end if;
    raise exception 'LF_PROFILE_CREATION_INIT_STEP_CONFLICT';
  end if;

  ep:=jsonb_build_object(
    'execution_row_created',true,'execution_id',x.execution_id,'operation_code','CREACION_PERFIL_LF','target_type',x.target_type,'status',x.status,
    'target_code',p_target_code,'target_repo',p_target_repo,'target_path',p_package_root,'parent_execution_id',p_actor_execution_id,
    'assertions_checked',jsonb_build_array('execution_row_created','operation_code_exact','target_type_matches_contract','status_in_progress'),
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
