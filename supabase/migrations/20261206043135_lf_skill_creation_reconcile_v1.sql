-- SC-08: prevent runtime rollback of the registered Skill factory. No metadata writes.
DO $sc08$
DECLARE before_acl text;
BEGIN
 IF (SELECT count(*) FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_skill_creation_reconcile_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND e.manifest#>>'{router_authority_receipt,schema_version}'='LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1'
 AND e.manifest#>>'{router_authority_receipt,producer_ref}'='public.lf_router_operation_catalog_match_v1'
 AND e.manifest#>>'{router_authority_receipt,router}'='ACT-0001'
 AND e.manifest#>>'{router_authority_receipt,operation_code}'=e.operation_code
 AND e.manifest#>>'{router_authority_receipt,action_code}'='UPDATE'
 AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
 AND e.manifest#>>'{router_authority_receipt,target_repo}'=e.target_repo
 AND e.manifest#>>'{router_authority_receipt,target_code}'=e.target_code
 AND e.manifest#>>'{router_authority_receipt,target_type}'=e.target_type
 AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
 AND e.manifest#>>'{router_authority_receipt,route_eligibility_only}'='true'
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$')<>1 THEN RAISE EXCEPTION 'SC08_TRAIN_RECEIPT_REQUIRED'; END IF;
 IF md5(pg_get_functiondef('public.lf_creation_factory_reconcile_v1(text)'::regprocedure)) IS DISTINCT FROM 'e44ff6aa09f0a9f2f23e4bd7f42d7677'
 OR md5(pg_get_functiondef('public.lf_reserve_creation_factory_execution_v1(text,text,text,text,text,text,text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '52b5b34babb632fd551cc313c04b3f62'
 OR md5(pg_get_functiondef('public.fn_lf_operation_provenance_guard_v1()'::regprocedure)) IS DISTINCT FROM '1837873ff152a31db399327dec0f6c11'
 THEN RAISE EXCEPTION 'SC08_PREIMAGE_DRIFT'; END IF;
 IF (SELECT count(*) FROM public.lf_operation_registry WHERE operation_code='CREACION_SKILL_LF' AND version='v0.8')<>1
 OR (SELECT count(*) FROM public.lf_operation_contracts WHERE operation_code='CREACION_SKILL_LF' AND contract_code='CONTRATO_SKILL_LF' AND contract_sha='82ac476c854cdd9af4de056cac4e751f1b7b0d4a')<>1
 OR (public.lf_creation_factory_parity_guard_v1('CREACION_SKILL_LF')->>'valid') IS DISTINCT FROM 'true'
 THEN RAISE EXCEPTION 'SC08_REGISTERED_PREIMAGE_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE operation_code='CREACION_SKILL_LF' AND status='IN_PROGRESS') THEN RAISE EXCEPTION 'SC08_ACTIVE_CREATION_RUN'; END IF;
 SELECT proacl::text INTO before_acl FROM pg_proc WHERE oid='public.lf_creation_factory_reconcile_v1(text)'::regprocedure;
 IF before_acl IS DISTINCT FROM '{=X/postgres,postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}' THEN RAISE EXCEPTION 'SC08_ACL_PREIMAGE_DRIFT'; END IF;
END $sc08$;

CREATE OR REPLACE FUNCTION public.lf_creation_factory_reconcile_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  e public.lf_operation_execution%rowtype;
  v_parity jsonb;
  v_registry public.lf_operation_registry%rowtype;
  v_contract public.lf_operation_contracts%rowtype;
begin
  select * into e
  from public.lf_operation_execution
  where execution_id=p_execution_id
  for update;

  if not found
     or e.operation_code not in ('CREACION_CARD_LF','CREACION_SKILL_LF')
     or e.status<>'IN_PROGRESS' then
    return jsonb_build_object('valid',false,'code','CREATION_FACTORY_RECONCILE_EXECUTION_INVALID');
  end if;

  if e.operation_code='CREACION_SKILL_LF' then
    -- The registered factory is authoritative. Runtime must not replay a historical repair.
    select * into v_registry from public.lf_operation_registry
    where operation_code=e.operation_code and operation_type='CREATION_PROTOCOL'
      and status in ('PRODUCCION_CONTROLADA_READ_ONLY','CANDIDATO_READ_ONLY')
    for share;
    if not found or nullif(btrim(v_registry.version),'') is null then
      return jsonb_build_object('valid',false,'code','SKILL_FACTORY_REGISTRY_INVALID');
    end if;
    select * into v_contract from public.lf_operation_contracts
    where operation_code=e.operation_code and contract_code='CONTRATO_SKILL_LF'
      and status in ('CANDIDATO_READ_ONLY','ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')
    for share;
    if not found or coalesce(v_contract.contract_sha,'') !~ '^[0-9a-f]{40}$'
       or not coalesce(v_registry.source_paths ? v_contract.contract_path,false) then
      return jsonb_build_object('valid',false,'code','SKILL_FACTORY_CONTRACT_INVALID');
    end if;
    -- If the registered contract has a source-bound registration receipt, it must agree.
    if exists (select 1 from public.lf_operation_execution x
      where x.execution_id=v_contract.updated_by_execution_id
        and x.manifest ? 'source_contract_sha'
        and (x.operation_code is distinct from e.operation_code
          or x.status is distinct from 'COMPLETED'
          or x.manifest->>'source_contract_sha' is distinct from v_contract.contract_sha)) then
      return jsonb_build_object('valid',false,'code','SKILL_FACTORY_CONTRACT_PROVENANCE_DRIFT');
    end if;
    v_parity:=public.lf_creation_factory_parity_guard_v1(e.operation_code);
    if coalesce((v_parity->>'valid')::boolean,false) is not true then
      return v_parity||jsonb_build_object('code','SKILL_FACTORY_REGISTERED_PARITY_INVALID');
    end if;
    if exists (
      select 1 from public.lf_operation_steps s
      join public.lf_operation_step_contracts c using(operation_code,step_id,step_order)
      join public.lf_operation_step_judge_bindings b using(operation_code,step_id,step_order)
      where s.operation_code=e.operation_code and s.active and c.status='ACTIVE'
        and b.status='ACTIVE_ENFORCEMENT' and (
          s.execution_order is distinct from c.execution_order
          or c.required_evidence_keys is distinct from b.required_evidence_keys
          or jsonb_typeof(c.required_evidence_keys) is distinct from 'array'
          or c.required_evidence_keys='[]'::jsonb)
    ) then
      return v_parity||jsonb_build_object('valid',false,'verdict','BLOCK','code','SKILL_FACTORY_REGISTERED_EVIDENCE_DRIFT');
    end if;
    -- No mutation: preserve version, source hashes, execution orders, contracts,
    -- bindings, judges, timestamps and provenance, including future governed additions.
    return v_parity||jsonb_build_object('reconciled_by_execution_id',p_execution_id,
      'registry_version',v_registry.version,'contract_sha',v_contract.contract_sha,
      'reconciliation_mode','REGISTERED_FACTORY_READ_ONLY');
  end if;

  insert into public.lf_operation_judges(
    operation_code,judge_code,judge_path,judge_sha,pass_if,fail_if,result_values,status,
    created_by_execution_id,updated_by_execution_id
  )
  select
    c.operation_code,
    c.mini_judge_code,
    'supabase://public/lf_operation_step_contracts/'||c.operation_code||'/'||c.step_id,
    c.contract_code,
    case
      when jsonb_typeof(c.pass_condition)='object'
        and jsonb_typeof(c.pass_condition->'pass_minimum')='array'
        then c.pass_condition->'pass_minimum'
      else '{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true}'::jsonb
    end,
    case
      when jsonb_typeof(c.block_condition)='object'
        and not exists (
          select 1 from jsonb_each(c.block_condition) x where jsonb_typeof(x.value)<>'boolean'
        )
        then c.block_condition || '{"step_contract_missing":true,"required_evidence_missing":true}'::jsonb
      else c.block_condition
    end,
    jsonb_build_object(
      'pass','STEP_CLEAN_PASS',
      'return','RETURN_TO_WORKER_FOR_SELF_REPAIR',
      'blocked',coalesce(nullif(c.blocking_code,''),'BLOCKED_STEP_NOT_CLEAN')
    ),
    'ACTIVE_ENFORCEMENT',p_execution_id,p_execution_id
  from public.lf_operation_step_contracts c
  join public.lf_operation_steps s
    on s.operation_code=c.operation_code and s.step_id=c.step_id and s.step_order=c.step_order
  where c.operation_code=e.operation_code
    and c.status='ACTIVE'
    and s.active is true
    and c.mini_judge_code is not null
    and not exists (
      select 1 from public.lf_operation_judges j
      where j.operation_code=c.operation_code and j.judge_code=c.mini_judge_code
    );

  insert into public.lf_operation_step_judge_bindings(
    operation_code,step_order,step_id,judge_code,clean_result_value,blocked_result_value,
    return_result_value,required_evidence_keys,status,created_by_execution_id,updated_by_execution_id
  )
  select
    c.operation_code,c.step_order,c.step_id,c.mini_judge_code,
    'STEP_CLEAN_PASS',
    coalesce(nullif(c.blocking_code,''),'BLOCKED_STEP_NOT_CLEAN'),
    'RETURN_TO_WORKER_FOR_SELF_REPAIR',
    c.required_evidence_keys,
    'ACTIVE_ENFORCEMENT',p_execution_id,p_execution_id
  from public.lf_operation_step_contracts c
  join public.lf_operation_steps s
    on s.operation_code=c.operation_code and s.step_id=c.step_id and s.step_order=c.step_order
  join public.lf_operation_judges j
    on j.operation_code=c.operation_code and j.judge_code=c.mini_judge_code
  where c.operation_code=e.operation_code
    and c.status='ACTIVE'
    and s.active is true
    and j.status='ACTIVE_ENFORCEMENT'
    and not exists (
      select 1 from public.lf_operation_step_judge_bindings b
      where b.operation_code=c.operation_code and b.step_order=c.step_order and b.step_id=c.step_id
    );

  v_parity:=public.lf_creation_factory_parity_guard_v1(e.operation_code);
  return v_parity||jsonb_build_object('reconciled_by_execution_id',p_execution_id);
end
$function$;

DO $sc08_verify$
BEGIN
 IF (SELECT proacl::text FROM pg_proc WHERE oid='public.lf_creation_factory_reconcile_v1(text)'::regprocedure) IS DISTINCT FROM '{=X/postgres,postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}' THEN RAISE EXCEPTION 'SC08_ACL_DRIFT'; END IF;
END $sc08_verify$;
