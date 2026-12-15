-- Read-only live definition projection for disposable PG17 qualification only.
-- No live execution rows, credentials, or production authority are copied.
-- Train validation below is a controlled fixture boundary; never an operational receipt.
CREATE OR REPLACE FUNCTION public.fn_lf_operation_provenance_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_created_operation text;
  v_updated_operation text;
  v_created_status text;
  v_updated_status text;
  v_created_manifest jsonb;
  v_updated_manifest jsonb;
  v_validate_created boolean;
  v_validate_updated boolean;
  v_target_status text;
  v_created_bootstrap_allowed boolean := false;
  v_updated_bootstrap_allowed boolean := false;
  v_created_runtime_update_allowed boolean := false;
  v_updated_runtime_update_allowed boolean := false;
begin
  if tg_op = 'UPDATE' and new.operation_code is distinct from old.operation_code then
    raise exception 'LF_OPERATION_PROVENANCE_OPERATION_CODE_IMMUTABLE:%:%', old.operation_code, new.operation_code
      using errcode = '23514';
  end if;

  v_validate_created := tg_op = 'INSERT'
    or (tg_op = 'UPDATE' and new.created_by_execution_id is distinct from old.created_by_execution_id);
  v_validate_updated := tg_op = 'INSERT'
    or (tg_op = 'UPDATE' and new.updated_by_execution_id is distinct from old.updated_by_execution_id);

  if tg_table_name = 'lf_operation_registry' then
    v_target_status := new.status;
  else
    select r.status into v_target_status
    from public.lf_operation_registry r
    where r.operation_code = new.operation_code;
  end if;

  if v_validate_created then
    if new.created_by_execution_id is null or btrim(new.created_by_execution_id) = '' or new.created_by_execution_id = 'UNKNOWN' then
      raise exception 'LF_OPERATION_PROVENANCE_CREATED_EXECUTION_REQUIRED'
        using errcode = '23514';
    end if;

    select e.operation_code,e.status,e.manifest
      into v_created_operation,v_created_status,v_created_manifest
    from public.lf_operation_execution e
    where e.execution_id = new.created_by_execution_id;

    if v_created_operation is null then
      raise exception 'LF_OPERATION_PROVENANCE_CREATED_EXECUTION_MISSING:%', new.created_by_execution_id
        using errcode = '23503';
    end if;

    v_created_bootstrap_allowed :=
      v_created_operation = 'VULNERABILITY_COVERAGE_REPAIR_LF'
      and v_created_status = 'IN_PROGRESS'
      and coalesce((v_created_manifest->>'governance_bootstrap')::boolean,false) = true
      and v_created_manifest->>'bootstrap_operation_code' = new.operation_code
      and coalesce(v_created_manifest->>'bootstrap_status_ceiling','') = 'SANDBOX_ACTIVE'
      and v_target_status in ('SANDBOX_ACTIVE','CANDIDATO_READ_ONLY');

    v_created_runtime_update_allowed :=
      v_created_operation = 'ACTUALIZACION_RUNTIME_EJECUCION_PERFIL_LF'
      and v_created_status = 'IN_PROGRESS'
      and coalesce((v_created_manifest->>'runtime_update_governed')::boolean,false) = true
      and v_created_manifest->>'target_operation' = new.operation_code;

    if v_created_operation <> new.operation_code
       and not v_created_bootstrap_allowed
       and not v_created_runtime_update_allowed then
      raise exception 'LF_OPERATION_PROVENANCE_CREATED_SCOPE_MISMATCH:%:%:%',
        new.created_by_execution_id, v_created_operation, new.operation_code
        using errcode = '23514';
    end if;
  end if;

  if v_validate_updated and new.updated_by_execution_id is not null and btrim(new.updated_by_execution_id) <> '' then
    select e.operation_code,e.status,e.manifest
      into v_updated_operation,v_updated_status,v_updated_manifest
    from public.lf_operation_execution e
    where e.execution_id = new.updated_by_execution_id;

    if v_updated_operation is null then
      raise exception 'LF_OPERATION_PROVENANCE_UPDATED_EXECUTION_MISSING:%', new.updated_by_execution_id
        using errcode = '23503';
    end if;

    v_updated_bootstrap_allowed :=
      v_updated_operation = 'VULNERABILITY_COVERAGE_REPAIR_LF'
      and v_updated_status = 'IN_PROGRESS'
      and coalesce((v_updated_manifest->>'governance_bootstrap')::boolean,false) = true
      and v_updated_manifest->>'bootstrap_operation_code' = new.operation_code
      and coalesce(v_updated_manifest->>'bootstrap_status_ceiling','') = 'SANDBOX_ACTIVE'
      and v_target_status in ('SANDBOX_ACTIVE','CANDIDATO_READ_ONLY');

    v_updated_runtime_update_allowed :=
      v_updated_operation = 'ACTUALIZACION_RUNTIME_EJECUCION_PERFIL_LF'
      and v_updated_status = 'IN_PROGRESS'
      and coalesce((v_updated_manifest->>'runtime_update_governed')::boolean,false) = true
      and v_updated_manifest->>'target_operation' = new.operation_code;

    if v_updated_operation <> new.operation_code
       and not v_updated_bootstrap_allowed
       and not v_updated_runtime_update_allowed then
      raise exception 'LF_OPERATION_PROVENANCE_UPDATED_SCOPE_MISMATCH:%:%:%',
        new.updated_by_execution_id, v_updated_operation, new.operation_code
        using errcode = '23514';
    end if;
  end if;

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.fn_lf_operation_registry_materialization_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  v_lifecycle_required boolean;
  v_required_steps integer;
  v_active_contracts integer;
  v_active_bindings integer;
  v_active_bound_judges integer;
begin
  if new.status <> 'PRODUCCION_CONTROLADA' then
    return new;
  end if;

  if tg_op = 'UPDATE' and new.status is not distinct from old.status then
    return new;
  end if;

  select exists (
    select 1
    from public.lf_operation_policy_bindings p
    where p.operation_code = new.operation_code
      and p.policy_role = 'GOVERNANCE_LIFECYCLE'
      and p.required = true
      and p.binding_status = 'ACTIVE'
  ) into v_lifecycle_required;

  if not v_lifecycle_required then
    return new;
  end if;

  select count(*) into v_required_steps
  from public.lf_operation_steps s
  where s.operation_code = new.operation_code and s.required = true;

  if v_required_steps = 0 then
    raise exception 'LF_OPERATION_MATERIALIZATION_REQUIRED_STEPS_MISSING:%', new.operation_code using errcode = '23514';
  end if;

  select count(*) into v_active_contracts
  from public.lf_operation_steps s
  join public.lf_operation_step_contracts c
    on c.operation_code = s.operation_code and c.step_order = s.step_order and c.step_id = s.step_id and c.status = 'ACTIVE_ENFORCEMENT'
  where s.operation_code = new.operation_code and s.required = true;

  if v_active_contracts <> v_required_steps then
    raise exception 'LF_OPERATION_MATERIALIZATION_CONTRACT_GAP:%:%:%', new.operation_code, v_active_contracts, v_required_steps using errcode = '23514';
  end if;

  select count(*), count(*) filter (where j.judge_code is not null)
    into v_active_bindings, v_active_bound_judges
  from public.lf_operation_steps s
  join public.lf_operation_step_judge_bindings b
    on b.operation_code = s.operation_code and b.step_order = s.step_order and b.step_id = s.step_id and b.status = 'ACTIVE_ENFORCEMENT'
  left join public.lf_operation_judges j
    on j.operation_code = b.operation_code and j.judge_code = b.judge_code and j.status = 'ACTIVE_ENFORCEMENT'
  where s.operation_code = new.operation_code and s.required = true;

  if v_active_bindings <> v_required_steps or v_active_bound_judges <> v_required_steps then
    raise exception 'LF_OPERATION_MATERIALIZATION_JUDGE_GAP:%:%:%:%', new.operation_code, v_active_bindings, v_active_bound_judges, v_required_steps using errcode = '23514';
  end if;

  return new;
end;
$function$;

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

CREATE OR REPLACE FUNCTION public.lf_assign_initial_lifecycle_state_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v_entity_type text:=TG_ARGV[0]; v_initial text; BEGIN v_initial:=public.lf_lifecycle_initial_state_v1(v_entity_type); IF NEW.lifecycle_state_code IS NULL OR btrim(NEW.lifecycle_state_code)='' THEN NEW.lifecycle_state_code:=v_initial; ELSIF NEW.lifecycle_state_code<>v_initial THEN RAISE EXCEPTION 'LF_LIFECYCLE_INSERT_MUST_START_INITIAL:%:%:%',v_entity_type,NEW.lifecycle_state_code,v_initial; END IF; RETURN NEW; END $function$;

CREATE OR REPLACE FUNCTION public.lf_lifecycle_initial_state_v1(p_entity_type text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v_count int; v_state text; BEGIN
 SELECT count(*),min(state_code) INTO v_count,v_state FROM lf_ops.estados_catalogo WHERE entity_type=p_entity_type AND status='VIGENTE' AND is_initial;
 IF v_count<>1 THEN RAISE EXCEPTION 'LF_LIFECYCLE_INITIAL_STATE_NOT_UNIQUE:%:%',p_entity_type,v_count; END IF; RETURN v_state;
END $function$;

CREATE OR REPLACE FUNCTION public.lf_prod_enforcement_execution_gate_v01()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  v_registry_exists boolean;
  v_is_final boolean;
  v_proof jsonb;
  v_required text[] := array[
    'operation_code',
    'execution_id',
    'target_asset',
    'phase',
    'step_id',
    'input_refs',
    'output_refs',
    'evidence_refs',
    'source_sha_or_row_id',
    'contract_sha',
    'judge_sha',
    'assertions_checked',
    'hard_fails_checked',
    'scope_validates',
    'scope_does_not_validate',
    'state_ceiling',
    'next_allowed_operation',
    'next_blocked_operation',
    'result',
    'readback_refs_if_apply'
  ];
  v_key text;
  v_missing text[] := array[]::text[];
begin
  select exists (
    select 1
    from public.lf_operation_registry r
    where r.operation_code = new.operation_code
  ) into v_registry_exists;

  if not v_registry_exists then
    raise exception 'LF_PROD_ENFORCEMENT_BLOCK: operation_code % not found in registry', new.operation_code
      using errcode = 'P0001';
  end if;

  if upper(coalesce(new.status, '')) in ('PASS','OK','DONE','VALIDATED','CLOSED') then
    raise exception 'LF_PROD_ENFORCEMENT_BLOCK: symbolic execution status % is not allowed', new.status
      using errcode = 'P0001';
  end if;

  v_is_final :=
       upper(coalesce(new.status, '')) like '%CONTROLLED_IMPACT_EXECUTED%'
    or upper(coalesce(new.status, '')) like '%READBACK_PASS%'
    or upper(coalesce(new.status, '')) like '%QA_PASS%'
    or upper(coalesce(new.status, '')) like '%VERIFIED%'
    or upper(coalesce(new.status, '')) like '%CLOSED_WITH_VERIFIED_EVIDENCE%'
    or upper(coalesce(new.status, '')) like '%ERROR_CLOSED%'
    or upper(coalesce(new.status, '')) like '%PRODUCCION_GENERAL%'
    or upper(coalesce(new.status, '')) like '%NO_READ_ONLY%'
    or upper(coalesce(new.status, '')) like '%NON_READ_ONLY%';

  if v_is_final then
    if new.manifest is null or jsonb_typeof(new.manifest) <> 'object' then
      raise exception 'LF_PROD_ENFORCEMENT_BLOCK: final execution status requires manifest object'
        using errcode = 'P0001';
    end if;

    v_proof := new.manifest -> 'proof_object';

    if v_proof is null or jsonb_typeof(v_proof) <> 'object' then
      raise exception 'LF_PROD_ENFORCEMENT_BLOCK: final execution status requires manifest.proof_object object'
        using errcode = 'P0001';
    end if;

    foreach v_key in array v_required loop
      if not (v_proof ? v_key) then
        v_missing := array_append(v_missing, v_key);
      end if;
    end loop;

    if array_length(v_missing, 1) is not null then
      raise exception 'LF_PROD_ENFORCEMENT_BLOCK: proof_object missing required keys %', array_to_string(v_missing, ',')
        using errcode = 'P0001';
    end if;

    if jsonb_typeof(v_proof -> 'assertions_checked') <> 'array'
       or jsonb_array_length(v_proof -> 'assertions_checked') = 0 then
      raise exception 'LF_PROD_ENFORCEMENT_BLOCK: proof_object.assertions_checked must be non-empty array'
        using errcode = 'P0001';
    end if;

    if jsonb_typeof(v_proof -> 'hard_fails_checked') <> 'array'
       or jsonb_array_length(v_proof -> 'hard_fails_checked') = 0 then
      raise exception 'LF_PROD_ENFORCEMENT_BLOCK: proof_object.hard_fails_checked must be non-empty array'
        using errcode = 'P0001';
    end if;

    if jsonb_typeof(v_proof -> 'evidence_refs') <> 'array'
       or jsonb_array_length(v_proof -> 'evidence_refs') = 0 then
      raise exception 'LF_PROD_ENFORCEMENT_BLOCK: proof_object.evidence_refs must be non-empty array'
        using errcode = 'P0001';
    end if;

    if jsonb_typeof(v_proof -> 'readback_refs_if_apply') <> 'array'
       or jsonb_array_length(v_proof -> 'readback_refs_if_apply') = 0 then
      raise exception 'LF_PROD_ENFORCEMENT_BLOCK: final execution status requires readback_refs_if_apply non-empty array'
        using errcode = 'P0001';
    end if;

    if not exists (
      select 1
      from public.lf_operation_execution_steps st
      where st.execution_id = new.execution_id
    ) then
      raise exception 'LF_PROD_ENFORCEMENT_BLOCK: final execution status requires at least one execution step'
        using errcode = 'P0001';
    end if;
  end if;

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.lf_sha256_jsonb_v1(p jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ SELECT encode(sha256(convert_to(p::text,'UTF8')),'hex') $function$;

CREATE TABLE lf_ops.estados_catalogo(entity_type text, state_code text PRIMARY KEY, status text, is_initial boolean);
INSERT INTO lf_ops.estados_catalogo VALUES ('OPERATION_LIFECYCLE','OP_CANDIDATE','VIGENTE',true);
ALTER TABLE public.lf_operation_registry ADD FOREIGN KEY(lifecycle_state_code) REFERENCES lf_ops.estados_catalogo(state_code);
CREATE TRIGGER trg_lf_operation_registry_initial_lifecycle_v1 BEFORE INSERT ON public.lf_operation_registry
 FOR EACH ROW EXECUTE FUNCTION public.lf_assign_initial_lifecycle_state_v1('OPERATION_LIFECYCLE');
CREATE TRIGGER trg_lf_operation_registry_materialization_guard_v1 BEFORE INSERT OR UPDATE OF status ON public.lf_operation_registry
 FOR EACH ROW EXECUTE FUNCTION public.fn_lf_operation_registry_materialization_guard_v1();
CREATE TRIGGER trg_lf_operation_registry_provenance_guard_v1 BEFORE INSERT OR UPDATE OF operation_code,created_by_execution_id,updated_by_execution_id ON public.lf_operation_registry
 FOR EACH ROW EXECUTE FUNCTION public.fn_lf_operation_provenance_guard_v1();
CREATE TRIGGER trg_lf_prod_enforcement_execution_v01 BEFORE INSERT OR UPDATE ON public.lf_operation_execution
 FOR EACH ROW EXECUTE FUNCTION public.lf_prod_enforcement_execution_gate_v01();
CREATE TABLE public.declaration_train_fixture(execution_id text PRIMARY KEY, valid boolean NOT NULL);
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(p_execution_id text) RETURNS jsonb LANGUAGE sql STABLE AS $fixture$
 SELECT jsonb_build_object('code',CASE WHEN EXISTS (SELECT 1 FROM public.declaration_train_fixture WHERE execution_id=p_execution_id AND valid)
 THEN 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' ELSE 'FIXTURE_AUTHORITY_NOT_VALID' END)
$fixture$;
