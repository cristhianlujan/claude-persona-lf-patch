\set ON_ERROR_STOP on
-- Registration replay and evidence-bound evaluator checks. No live qualification receipt.
SELECT current_database()='lf_sc09_sandbox' AND current_setting('server_version_num')::integer BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AND to_regclass('public.lf_test_suites') IS NULL AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
BEGIN;
CREATE TABLE public.lf_operation_registry(operation_code text primary key,version text);
INSERT INTO public.lf_operation_registry VALUES ('CREACION_SKILL_LF','v0.8');
CREATE TABLE public.lf_operation_contracts(operation_code text,contract_code text,contract_sha text);
INSERT INTO public.lf_operation_contracts VALUES ('CREACION_SKILL_LF','CONTRATO_SKILL_LF','82ac476c854cdd9af4de056cac4e751f1b7b0d4a');
CREATE TABLE public.lf_operation_execution(execution_id text primary key,operation_code text,status text,target_type text,target_code text,target_repo text,target_path text,manifest jsonb);
CREATE TABLE public.lf_test_suites(suite_code text primary key,module_code text not null,name text not null,version text not null,status text not null,rule_set_code text,execution_policy jsonb not null,metadata jsonb not null,created_at timestamptz not null default now(),updated_at timestamptz not null default now(),created_by_execution_id text not null,updated_by_execution_id text);
CREATE TABLE public.lf_test_suite_cases(suite_code text references public.lf_test_suites(suite_code),test_code text,test_order int not null,story_code text,rule_codes text[] not null,title text not null,test_type text not null,execution_mode text not null,severity text not null,preconditions jsonb not null,input_payload jsonb not null,expected_output jsonb not null,prohibited_output jsonb not null,status text not null,metadata jsonb not null,created_at timestamptz not null default now(),updated_at timestamptz not null default now(),created_by_execution_id text not null,updated_by_execution_id text,primary key(suite_code,test_code),unique(suite_code,test_order));
CREATE TABLE public.lf_test_requirement_bindings(binding_code text primary key,subject_type text not null check(subject_type in ('OPERATION','STRATEGY')),subject_code text not null,characteristic_code text,suite_code text not null references public.lf_test_suites(suite_code),required boolean not null,min_pass_rate numeric not null check(min_pass_rate between 0 and 1),false_pass_tolerance int not null check(false_pass_tolerance>=0),independent_review_required boolean not null,rollback_required boolean not null,currentness_mode text not null,activation_condition jsonb not null,effective_from timestamptz not null,status text not null,created_at timestamptz not null default now(),updated_at timestamptz not null default now(),created_by_execution_id text not null,updated_by_execution_id text);
-- Live function definitions and hashes. Unused relation references remain unevaluated in this negative projection.
-- MD5 ad2e451dc1c5364d73206cc40f42f6ea
CREATE OR REPLACE FUNCTION public.fn_update_lf_test_suite_cases_timestamp()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$ BEGIN NEW.updated_at = NOW(); RETURN NEW; END; $function$;
-- MD5 af96ab8e36bd230e1f9b07034b6797d8
CREATE OR REPLACE FUNCTION public.fn_update_lf_test_suites_timestamp()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$ BEGIN NEW.updated_at = NOW(); RETURN NEW; END; $function$;
-- MD5 bf3670759aa91c3f08bf18fff9cfdd93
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
-- MD5 e27a814c721df0d03dc187dae82e8161
CREATE OR REPLACE FUNCTION public.lf_eval_strategy_matrix_probe_v1(p_probe jsonb, p_subject_type text, p_subject_code text, p_revision_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare pc text:=p_probe->>'probe_code'; ok boolean:=false; actual jsonb:='{}'::jsonb; cnt int; sid bigint; def text; rp jsonb; expb boolean; actb boolean; st text; canary jsonb;
begin
 if p_subject_type='STRATEGY' then select id into sid from public.lf_strategy_snapshots where snapshot_code=p_subject_code order by id desc limit 1; end if;
 case pc
 when 'S36_WP3_ASSET_LIFECYCLE' then actual:=public.lf_s36_wp3_asset_lifecycle_probe_v1(p_subject_code,p_probe->>'case_code'); ok:=coalesce((actual->>'passed')::boolean,false);
 when 'OP_REGISTRY_STATE_VALID' then select exists(select 1 from public.lf_operation_registry r join lf_ops.estados_catalogo s on s.state_code=r.lifecycle_state_code and s.entity_type='OPERATION_LIFECYCLE' and s.status='VIGENTE' where r.operation_code=p_subject_code) into ok;
 when 'ROUTER_ACTIVE' then select exists(select 1 from public.lf_router_action_registry where operation_code=p_subject_code and status='ACTIVE') into ok;
 when 'ACTIVE_CONTRACT_PRESENT' then select exists(select 1 from public.lf_operation_contracts where operation_code=p_subject_code and status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')) into ok;
 when 'ACTIVE_STEPS_PRESENT' then select exists(select 1 from public.lf_operation_step_contracts where operation_code=p_subject_code and status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')) into ok;
 when 'ALL_ACTIVE_STEPS_JUDGED' then select not exists(select 1 from public.lf_operation_step_contracts s where s.operation_code=p_subject_code and s.status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO') and (s.mini_judge_code is null or not exists(select 1 from public.lf_operation_judges j where j.operation_code=p_subject_code and j.judge_code=s.mini_judge_code and j.status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')))) into ok;
 when 'STEP_PRESENT' then select exists(select 1 from public.lf_operation_step_contracts where operation_code=p_subject_code and step_id=p_probe->>'step_id' and status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')) into ok;
 when 'INITIAL_LIFECYCLE_TABLE_DRIVEN' then select count(*) into cnt from information_schema.columns where table_schema='public' and table_name=p_probe->>'table_name' and column_name='lifecycle_state_code' and column_default is null; ok:=(cnt=1 and public.lf_lifecycle_initial_state_v1(p_probe->>'entity_type') is not null and exists(select 1 from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname=p_probe->>'table_name' and t.tgname like '%initial_lifecycle%' and not t.tgisinternal));
 when 'QUALIFICATION_BINDING_PRESENT' then select exists(select 1 from public.lf_test_requirement_bindings where subject_type='OPERATION' and subject_code=p_subject_code and status='ACTIVE') into ok;
 when 'ROUTER_NATURAL_ACTION' then rp:=public.lf_router_resolve_v1(p_probe->>'request',null,null,'STRATEGY','ROUTER'); ok:=((rp->>'status'='READY_TO_EXECUTE' and rp->>'action_code'=p_probe->>'expected_action' and rp->>'operation_code'=p_subject_code) or (rp->>'status'='BLOCKED' and rp->>'blocking_code'='BLOCK_OPERATION_QUALIFICATION_REQUIRED' and rp->>'operation_code'=p_subject_code and exists(select 1 from public.lf_router_action_registry a where a.operation_code=p_subject_code and a.action_code=p_probe->>'expected_action' and a.status='ACTIVE'))); actual:=rp;
 when 'FUNCTION_TABLE_DRIVEN' then select pg_get_functiondef(to_regprocedure('public.'||(p_probe->>'function_signature'))) into def; ok:=(def is not null and (strpos(def,'lf_lifecycle_resolve_transition_v1')>0 or strpos(def,'lf_lifecycle_transition_spec_v1')>0) and lower(def) !~ 'lifecycle_state_code\s*(=|in\s*\()\s*''strategy_(planned|active|closed|superseded)''');
 when 'FUNCTION_TERMINAL_HELPER' then select pg_get_functiondef(to_regprocedure('public.'||(p_probe->>'function_signature'))) into def; ok:=(def is not null and strpos(def,'lf_lifecycle_state_is_terminal_v1')>0);
 when 'TRIGGER_PRESENT' then select exists(select 1 from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname=p_probe->>'table_name' and t.tgname=p_probe->>'trigger_name' and not t.tgisinternal) into ok;
 when 'OP_CONTRACT_BOOL' then expb:=(p_probe->>'expected')::boolean; select (c.allowed->>(p_probe->>'key'))::boolean into actb from public.lf_operation_contracts c where c.operation_code=p_subject_code and c.status='ACTIVE_ENFORCEMENT' order by c.updated_at desc limit 1; ok:=(actb is not distinct from expb); actual:=jsonb_build_object('actual',actb,'expected',expb);
 when 'STRATEGY_STATE_CATALOG_VALID' then select exists(select 1 from public.lf_strategy_snapshots s join lf_ops.estados_catalogo e on e.state_code=s.lifecycle_state_code and e.entity_type='STRATEGY_LIFECYCLE' and e.status='VIGENTE' where s.id=sid) into ok;
 when 'STRATEGY_NOT_TERMINAL' then select not public.lf_lifecycle_state_is_terminal_v1('STRATEGY_LIFECYCLE',lifecycle_state_code) into ok from public.lf_strategy_snapshots where id=sid;
 when 'STRATEGY_REVISION_MATCH' then ok:=(public.lf_strategy_revision_sha256_v1(sid)=p_revision_sha256); actual:=jsonb_build_object('actual_revision',public.lf_strategy_revision_sha256_v1(sid),'expected_revision',p_revision_sha256);
 when 'STRATEGY_CHARACTERISTICS_COMPLETE' then select not exists(select 1 from public.lf_strategy_test_characteristic_catalog k where k.status='ACTIVE' and not exists(select 1 from public.lf_strategy_test_characteristics c where c.snapshot_id=sid and c.characteristic_code=k.characteristic_code and c.enabled is not null)) into ok;
 when 'STRATEGY_CONDITIONAL_BINDINGS_RESOLVED' then select not exists(select 1 from public.lf_strategy_test_characteristics c where c.snapshot_id=sid and c.enabled is true and not exists(select 1 from public.lf_test_requirement_bindings b where b.subject_type='STRATEGY' and b.subject_code='*' and b.characteristic_code=c.characteristic_code and b.status='ACTIVE')) into ok;
 when 'EXECUTOR_OPERATIONAL' then select lifecycle_state_code into st from public.lf_operation_registry where operation_code='EJECUCION_ESTRATEGIA_LF'; ok:=(st=public.lf_lifecycle_action_target_state_v1('OPERATION_LIFECYCLE','PROMOTE_OPERATION'));
 when 'STRATEGY_POLICY_FINGERPRINT_PRESENT' then select coalesce(metadata->>'policy_set_fingerprint','')<>'' into ok from public.lf_strategy_snapshots where id=sid;
 when 'STRATEGY_UNIQUE_CODE_VERSION' then select count(*)=1 into ok from public.lf_strategy_snapshots s join public.lf_strategy_snapshots x on x.snapshot_code=s.snapshot_code and x.version=s.version where s.id=sid;
 when 'STRATEGY_START_TRANSITION_PRESENT' then begin perform public.lf_lifecycle_transition_spec_v1('STRATEGY_LIFECYCLE',(select lifecycle_state_code from public.lf_strategy_snapshots where id=sid),'START_EXECUTION'); ok:=true; exception when others then ok:=false; end;
 when 'STRATEGY_CURRENT_VERSION' then select id=(select max(id) from public.lf_strategy_snapshots x where x.snapshot_code=s.snapshot_code) into ok from public.lf_strategy_snapshots s where s.id=sid;
 when 'STRATEGY_ASSURANCE_DECLARATION' then select jsonb_typeof(metadata->'test_assurance'->(p_probe->>'assurance_key'))='object' into ok from public.lf_strategy_snapshots where id=sid;
 when 'STRATEGY_ASSURANCE_EVIDENCE' then select jsonb_typeof(metadata->'test_assurance'->(p_probe->>'assurance_key')->'evidence_refs')='array' and jsonb_array_length(metadata->'test_assurance'->(p_probe->>'assurance_key')->'evidence_refs')>0 into ok from public.lf_strategy_snapshots where id=sid;
 when 'STRATEGY_UNQUALIFIED_EXECUTION_BLOCK' then canary:=public.lf_canary_strategy_unqualified_execution_block_v1(sid); ok:=coalesce((canary->>'passed')::boolean,false); actual:=canary;
 when 'STRATEGY_QUALIFICATION_INVALIDATION' then canary:=public.lf_canary_strategy_material_change_invalidates_qualification_v1(sid); ok:=coalesce((canary->>'passed')::boolean,false); actual:=canary;
 when 'ROUTE_GUARD_SERVER_BOUND' then
   select pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure) into def;
   ok:=(
     to_regprocedure('public.lf_canonical_route_guard_classify_v1(text,text,boolean)') is not null
     and to_regprocedure('public.lf_strategy_canonical_route_guard_v1(text,text,boolean)') is not null
     and strpos(coalesce(def,''),'lf_strategy_canonical_route_guard_v1')>0
     and strpos(coalesce(def,''),'canonical_route_guard_receipt')>0
     and exists(
       select 1 from public.lf_operation_steps
       where operation_code=p_subject_code and step_id='pre_write_execution_binding_gate' and active=true
     )
     and exists(
       select 1 from public.lf_operation_step_judge_bindings
       where operation_code=p_subject_code and step_id='pre_write_execution_binding_gate' and status='ACTIVE_ENFORCEMENT'
     )
   );
   actual:=jsonb_build_object('server_enforced',ok,'operation_code',p_subject_code,'step_id','pre_write_execution_binding_gate');
 when 'ROUTE_GUARD_CLASSIFICATION' then
   actual:=public.lf_canonical_route_guard_classify_v1(
     p_probe->>'canonical_route',p_probe->>'selected_route',coalesce((p_probe->>'explicit_exploration')::boolean,false)
   );
   ok:=(
     actual->>'decision'=p_probe->>'expected_decision'
     and coalesce((actual->>'canonical_effect_allowed')::boolean,false)=coalesce((p_probe->>'expected_canonical_effect_allowed')::boolean,false)
     and coalesce((actual->>'ask_user')::boolean,false)=coalesce((p_probe->>'expected_ask_user')::boolean,false)
   );
 when 'ROUTE_GUARD_CLAIM_SURFACES' then
   select count(distinct obligation_code) into cnt
   from public.lf_assurance_obligation_catalog
   where claim_code='STRATEGY_ROUTER_AUTHENTIC_V1' and required=true;
   ok:=(
     exists(select 1 from public.lf_assurance_claim_catalog where claim_code='STRATEGY_ROUTER_AUTHENTIC_V1' and criticality='CRITICAL')
     and cnt=10
     and exists(
       select 1 from public.lf_assurance_subject_bindings
       where subject_code=p_subject_code and standard_claim_code='STRATEGY_ROUTER_AUTHENTIC_V1' and required=true
     )
   );
   actual:=jsonb_build_object('required_obligation_count',cnt,'claim_code','STRATEGY_ROUTER_AUTHENTIC_V1','subject_code',p_subject_code);
 else ok:=false; actual:=jsonb_build_object('error','UNKNOWN_PROBE_CODE','probe_code',pc);
 end case;
 return jsonb_build_object('passed',coalesce(ok,false),'probe_code',pc,'actual',actual,'status_override',actual->>'status_override');
end
$function$;
DO $verify$ BEGIN
 IF md5(pg_get_functiondef('public.fn_update_lf_test_suite_cases_timestamp()'::regprocedure)) IS DISTINCT FROM 'ad2e451dc1c5364d73206cc40f42f6ea' THEN RAISE EXCEPTION 'SC09_FIXTURE_FUNCTION_DRIFT fn_update_lf_test_suite_cases_timestamp'; END IF;
 IF md5(pg_get_functiondef('public.fn_update_lf_test_suites_timestamp()'::regprocedure)) IS DISTINCT FROM 'af96ab8e36bd230e1f9b07034b6797d8' THEN RAISE EXCEPTION 'SC09_FIXTURE_FUNCTION_DRIFT fn_update_lf_test_suites_timestamp'; END IF;
 IF md5(pg_get_functiondef('public.lf_creation_factory_reconcile_v1(text)'::regprocedure)) IS DISTINCT FROM 'bf3670759aa91c3f08bf18fff9cfdd93' THEN RAISE EXCEPTION 'SC09_FIXTURE_FUNCTION_DRIFT lf_creation_factory_reconcile_v1'; END IF;
 IF md5(pg_get_functiondef('public.lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)'::regprocedure)) IS DISTINCT FROM 'e27a814c721df0d03dc187dae82e8161' THEN RAISE EXCEPTION 'SC09_FIXTURE_FUNCTION_DRIFT lf_eval_strategy_matrix_probe_v1'; END IF;
END $verify$;
CREATE TRIGGER trg_lf_test_suites_timestamp BEFORE UPDATE ON public.lf_test_suites FOR EACH ROW EXECUTE FUNCTION public.fn_update_lf_test_suites_timestamp();
CREATE TRIGGER trg_lf_test_suite_cases_timestamp BEFORE UPDATE ON public.lf_test_suite_cases FOR EACH ROW EXECUTE FUNCTION public.fn_update_lf_test_suite_cases_timestamp();
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN;
GRANT EXECUTE ON FUNCTION public.lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text) TO PUBLIC,anon,authenticated,service_role;
CREATE TABLE public.lf_skill_invocation_v1(skill_run_id text primary key,skill_code text,parent_execution_id text,profile_code text,status text,blocking_code text,input_sha256 text,output jsonb,evidence_ref text,child_execution_id text);
CREATE OR REPLACE FUNCTION public.lf_profile_skill_invoke_selected_v1(p_execution_id text, p_channel text, p_skill_code text, p_input jsonb, p_semantic_decision jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE e record; v_plan jsonb; v_skill jsonb; v_out jsonb; v_receipt jsonb;
 v_app_contract jsonb; v_app_evidence jsonb; v_app_path text[];
 v_app_value text;
BEGIN
 SELECT target_code,status,operation_code,manifest INTO e FROM public.lf_operation_execution
 WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.status<>'IN_PROGRESS' OR e.operation_code<>'EJECUCION_PERFIL_LF' THEN
  RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_PARENT_RUN_NOT_ACTIVE'); END IF;
 IF e.manifest#>>'{router_profile_handoff,channel}' IS DISTINCT FROM p_channel THEN
  RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_CHANNEL_NOT_BOUND_TO_PARENT_RUN'); END IF;
 v_plan:=public.lf_profile_execution_plan_for_run_v1(p_execution_id,p_semantic_decision);
 -- Required deterministic skills are not vetoed by a pending OPTIONAL choice.
 -- The optional candidate is NOT automatically selected.
 IF v_plan->>'status'='SKILL_SELECTION_PENDING_FINDING'
    AND p_semantic_decision IS NULL
    AND jsonb_typeof(v_plan#>'{selection_receipt,required_skills}')='array'
    AND EXISTS (SELECT 1 FROM jsonb_array_elements(
       v_plan#>'{selection_receipt,required_skills}') x
       WHERE x->>'skill_code'=p_skill_code
         AND x->>'selection_mode'='DETERMINISTIC_POLICY') THEN
   v_plan:=v_plan||jsonb_build_object(
     'status','READY',
     'skills',v_plan#>'{selection_receipt,required_skills}',
     'selection_mode','SKILL_REQUIRED_POLICY_WITH_OPTIONAL_DEFERRED');
 END IF;
 IF v_plan->>'status'<>'READY' THEN
  RETURN jsonb_build_object('status','BLOCKED',
    'blocking_code',coalesce(v_plan->>'blocking_code', 'SKILL_SEMANTIC_DECISION_PENDING')); END IF;
 SELECT x INTO v_skill FROM jsonb_array_elements(v_plan->'skills') x
 WHERE x->>'skill_code'=p_skill_code;
 IF v_skill IS NULL THEN
  RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_NOT_SELECTED_BY_DB_POLICY'); END IF;
 -- Generic, policy-bound applicability; no skill/IG/profile name is encoded
 -- in the invoker or in the Step40/50 operation contract. A legacy NOT_REQUIRED
 -- receipt MUST NOT trigger a skill invocation.
 SELECT applicability_contract INTO v_app_contract
 FROM public.lf_skill_selector_policy_v1
 WHERE profile_code=e.target_code AND skill_code=p_skill_code
   AND required_operation=v_skill->>'required_operation'
   AND enabled AND p_channel=ANY(channels);
 IF v_app_contract IS NULL THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_APPLICABILITY_POLICY_NOT_FOUND');
 END IF;
 IF coalesce((v_app_contract->>'only_if_applicable')::boolean,false) THEN
   IF v_app_contract->>'evaluation'<>'EVIDENCE_PAYLOAD' OR
      coalesce(v_app_contract->>'evidence_step_id','')='' OR
      jsonb_typeof(v_app_contract->'evidence_json_path')<>'array' THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_APPLICABILITY_POLICY_INVALID');
   END IF;
   SELECT array_agg(path_element ORDER BY ord) INTO v_app_path
   FROM jsonb_array_elements_text(v_app_contract->'evidence_json_path')
       WITH ORDINALITY AS path(path_element,ord);
   IF v_app_path IS NULL OR cardinality(v_app_path)<1 THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_APPLICABILITY_PATH_INVALID');
   END IF;
   SELECT evidence_payload INTO v_app_evidence
   FROM public.lf_operation_execution_steps
   WHERE execution_id=p_execution_id
     AND step_id=v_app_contract->>'evidence_step_id'
     AND status='STEP_PASS_WITH_EVIDENCE';
   IF v_app_evidence IS NULL THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_APPLICABILITY_EVIDENCE_NOT_READY');
   END IF;
   v_app_value:=jsonb_extract_path_text(v_app_evidence,VARIADIC v_app_path);
   IF v_app_value IS DISTINCT FROM v_app_contract->>'positive_literal' THEN
     RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code',case when v_app_value='false'
             then 'SKILL_NOT_REQUIRED_BY_INPUT_VALIDATE'
             else 'SKILL_APPLICABILITY_NOT_ATTESTED' end);
   END IF;
 END IF;
 v_receipt:=jsonb_build_object('execution_id',p_execution_id,'skill_code',p_skill_code,
     'selection_mode',v_skill->>'selection_mode',
     'selection_evidence',v_skill->'selection_evidence','channel',p_channel);
 -- Source authority, input validation, dedupe, handler and child opener belong to official invoker.
 BEGIN
   v_out:=public.lf_skill_invoke_v1(p_skill_code,p_execution_id,p_input);
 EXCEPTION WHEN OTHERS THEN
   RETURN jsonb_build_object('status','SKILL_FAILED_AS_FINDING',
     'parent_execution_id',p_execution_id,'skill_code',p_skill_code,
     'blocking_code',SQLSTATE,'error_message',left(SQLERRM,500),
     'selection_receipt',v_receipt,'effect_authorized',false,
     'next_action','CONTINUE_PROFILE_READ_ONLY_WITH_SKILL_FINDINGS');
 END;
 IF v_out->>'status' IN ('BLOCKED','FAILED','SKILL_FAILED_AS_FINDING') THEN
   RETURN v_out||jsonb_build_object('status','SKILL_FAILED_AS_FINDING',
     'parent_execution_id',p_execution_id,'selection_receipt',v_receipt,
     'effect_authorized',false,
     'next_action','CONTINUE_PROFILE_READ_ONLY_WITH_SKILL_FINDINGS');
 END IF;
 IF v_out->>'status'='COMPLETED' AND nullif(v_out->>'skill_run_id','') IS NOT NULL THEN
   INSERT INTO public.lf_profile_skill_selection_receipt_v1(
     skill_run_id,parent_execution_id,skill_code,profile_code,channel,
     selection_mode,selection_evidence,selection_sha256)
   VALUES (v_out->>'skill_run_id',p_execution_id,p_skill_code,e.target_code,p_channel,
       v_skill->>'selection_mode',v_receipt,
       encode(extensions.digest(convert_to(v_receipt::text,'UTF8'),'sha256'),'hex'))
   ON CONFLICT(skill_run_id) DO NOTHING;
   IF NOT EXISTS(SELECT 1 FROM public.lf_profile_skill_selection_receipt_v1 s
                 WHERE s.skill_run_id=v_out->>'skill_run_id'
                   AND s.parent_execution_id=p_execution_id AND s.skill_code=p_skill_code
                   AND s.selection_evidence=v_receipt) THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_REPLAY_RECEIPT_MISMATCH');
   END IF;
 END IF;
 RETURN v_out||jsonb_build_object('parent_execution_id',p_execution_id,
     'selection_mode',v_skill->>'selection_mode','selection_receipt',v_receipt);
END;
$function$;
CREATE OR REPLACE FUNCTION public.lf_profile_skill_selection_prepare_context_v1(p_profile_code text, p_channel text, p_decision jsonb, p_ctx jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v_required jsonb:='[]'::jsonb;v_candidates jsonb:='[]'::jsonb;
 v_selected jsonb:='[]'::jsonb;v_findings jsonb:='[]'::jsonb;
 v_unavailable jsonb:='[]'::jsonb;v_input jsonb;
 v_item jsonb;v_choices jsonb;v_one jsonb;v_reason text;v_refs jsonb;
 v_ctx jsonb:=coalesce(p_ctx,'{}'::jsonb);
 r record;n integer;k text;
BEGIN
 IF nullif(btrim(coalesce(p_profile_code,'')),'') IS NULL
 OR p_channel NOT IN ('PRODUCTO','PROGRAMACION','OPERACIONES')
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_PROFILE_CHANNEL_INVALID'); END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_profile_selection_registry_v1 d
  JOIN public.lf_profile_selector_policy_v1 p USING(profile_code)
  WHERE d.profile_code=p_profile_code AND d.descriptor_status='CURRENT'
    AND p_channel=ANY(p.channels))
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_PROFILE_AUTHORITY_INVALID'); END IF;
 IF jsonb_typeof(v_ctx)<>'object' THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_CONTEXT_TRANSPORT_INVALID'); END IF;
 IF v_ctx<>'{}'::jsonb AND (
     v_ctx->>'profile_code' IS DISTINCT FROM p_profile_code
     OR v_ctx->>'channel' IS DISTINCT FROM p_channel
     OR coalesce(v_ctx->>'step','') !~ '^(30|40|45|47|50|60|70|80)$')
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_CONTEXT_BINDING_INVALID'); END IF;
 v_input:=coalesce(v_ctx->'input','{}'::jsonb);
 IF jsonb_typeof(v_input)<>'object' THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_INPUT_TRANSPORT_INVALID'); END IF;
 FOR r IN SELECT p.skill_code,p.selection_mode,p.required_operation,p.allowed_effects,
      c.status AS catalog_status,c.effect,c.required_operation AS catalog_operation,c.handler_fn,
      c.input_required,d.descriptor_status,d.descriptor,d.source_revision,d.source_ref
   FROM public.lf_skill_selector_policy_v1 p
   LEFT JOIN public.lf_skill_catalog_v1 c USING(skill_code)
   LEFT JOIN public.lf_skill_selection_registry_v1 d USING(skill_code)
   WHERE p.profile_code=p_profile_code AND p.enabled AND p_channel=ANY(p.channels)
     AND (
       (p.skill_code IN ('INPUT_GOVERNANCE_CONTEXT_PACK','PROFILE_UPDATE_APPLY','SCREEN_RULES_SNAPSHOT','SKILL_UPDATE_APPLY','PROFILE_RUNTIME_TRANSITION','RULE_CREATE_APPLY','RULE_LINK_APPLY','RULE_UPDATE_APPLY','RULE_UPDATE_PROPOSE')
        AND NOT (p.applicability_contract ?| ARRAY['selection_business','selection_businesses'])
        AND NOT EXISTS (SELECT 1 FROM public.lf_skill_selector_policy_v1 sp
          WHERE sp.skill_code=p.skill_code AND sp.applicability_contract ?| ARRAY['selection_business','selection_businesses']))
       OR EXISTS (
         SELECT 1
         FROM public.lf_operation_execution parent
         WHERE parent.execution_id=v_ctx#>>'{input,execution_id}'
           AND parent.operation_code='EJECUCION_PERFIL_LF'
           AND parent.status='IN_PROGRESS'
           AND parent.target_code=p_profile_code
           AND parent.manifest#>>'{router_profile_handoff,channel}'=p_channel
           AND parent.manifest#>>'{router_profile_handoff,literal_request}'=v_ctx->>'request_text'
           AND (
             (p.applicability_contract ? 'selection_business'
              AND NOT (p.applicability_contract ? 'selection_businesses')
              AND p.applicability_contract->>'selection_business' IN ('LF','SALY')
              AND parent.manifest#>>'{router_profile_handoff,business}' =
                    p.applicability_contract->>'selection_business')
             OR
             (NOT (p.applicability_contract ? 'selection_business')
              AND p.applicability_contract->'selection_businesses' IN
                    ('["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb)
              AND parent.manifest#>>'{router_profile_handoff,business}' IN ('LF','SALY'))
           )
       )
     )
   ORDER BY p.skill_code
 LOOP
   IF r.selection_mode NOT IN ('SEMANTIC_OPTIONAL','DETERMINISTIC_REQUIRED')
   OR r.catalog_status IS DISTINCT FROM 'READY'
   OR r.descriptor_status IS DISTINCT FROM 'CURRENT'
   OR r.catalog_operation IS DISTINCT FROM r.required_operation
   OR r.effect IS NULL OR NOT r.effect=ANY(r.allowed_effects)
   OR coalesce(r.source_revision,'')='' OR r.descriptor->>'schema_version'<>'LF_SKILL_SELECTION_DESCRIPTOR_V1'
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_POLICY_CATALOG_SOURCE_INVALID',
          'skill_code',r.skill_code); END IF;
   IF EXISTS (SELECT 1 FROM public.lf_skill_selector_policy_v1 p
      WHERE p.profile_code=p_profile_code AND p.skill_code=r.skill_code
        AND p.owner_decision_required)
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_OWNER_AUTHORITY_REQUIRED'); END IF;
   IF r.catalog_operation<>'EJECUCION_PERFIL_LF' OR r.effect<>'READ_ONLY' THEN
      v_unavailable:=v_unavailable||jsonb_build_array(jsonb_build_object(
       'skill_code',r.skill_code,'reason','OTHER_OPERATION_OR_EFFECT_NOT_STEP40'));
      CONTINUE;
   END IF;
   IF EXISTS(SELECT 1 FROM unnest(r.input_required) f
      WHERE NOT (v_input ? f)
      OR v_input->f IN ('null'::jsonb,'""'::jsonb,'"{}"'::jsonb,'{}'::jsonb,'[]'::jsonb)
      OR (jsonb_typeof(v_input->f)='string' AND btrim(v_input->>f)=''))
   THEN v_unavailable:=v_unavailable||jsonb_build_array(jsonb_build_object(
      'skill_code',r.skill_code,'reason','INPUT_REQUIRED_NOT_AVAILABLE',
      'required',to_jsonb(r.input_required),'step',v_ctx->>'step'));
      CONTINUE;
   END IF;
   v_item:=jsonb_build_object('skill_code',r.skill_code,'handler_fn',r.handler_fn,
      'required_operation',r.catalog_operation,'effect',r.effect,
      'input_required',to_jsonb(r.input_required),'source_revision',r.source_revision,
      'source_ref',r.source_ref,'descriptor',r.descriptor,
      'selection_context',jsonb_build_object(
        'request_text',v_ctx->>'request_text','intent',v_ctx->>'intent',
        'profile_code',p_profile_code,'channel',p_channel,
        'step',v_ctx->>'step','input_summary',v_ctx->'input_summary'));
   IF r.selection_mode='DETERMINISTIC_REQUIRED' THEN
      v_required:=v_required||jsonb_build_array(v_item||
      jsonb_build_object('selection_mode','DETERMINISTIC_POLICY',
       'selection_evidence',jsonb_build_object('source_revision',r.source_revision)));
   ELSE v_candidates:=v_candidates||jsonb_build_array(v_item); END IF;
 END LOOP;
 IF p_decision IS NULL THEN
   IF jsonb_array_length(v_candidates)=1 AND v_candidates->0->>'effect'='READ_ONLY' THEN
     v_item:=v_candidates->0;
     v_selected:=jsonb_build_array(v_item||jsonb_build_object(
      'selection_mode','DETERMINISTIC_INPUT_UNIQUE',
      'selection_evidence',jsonb_build_object(
       'reason','ONE_ELIGIBLE_READ_ONLY_SKILL_WITH_VALID_INPUT',
       'source_revision',v_item->>'source_revision',
       'input_required',v_item->'input_required','step',v_ctx->>'step')));
   ELSE
     v_findings:=jsonb_build_array(jsonb_build_object(
       'finding_code','SKILL_SEMANTIC_SELECTION_NOT_SUBMITTED',
       'finding_alias','SKILL_SELECTION_PENDING_FINDING',
       'continuation_allowed',true,'production_authorized',false,
       'candidate_count',jsonb_array_length(v_candidates),
       'remediation_action','SUBMIT_SKILL_SELECTION'));
   END IF;
 ELSE
   IF jsonb_typeof(p_decision)<>'object' THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_DECISION_TRANSPORT_INVALID'); END IF;
   IF p_decision ? 'legacy_block_code' THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code',p_decision->>'legacy_block_code'); END IF;
   IF p_decision ? 'selected_skill_code' OR
      jsonb_typeof(p_decision->'selected_skill_codes')<>'array' THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_LIST_SCHEMA_INVALID'); END IF;
   v_choices:=p_decision->'selected_skill_codes';
   n:=jsonb_array_length(v_choices);
   IF n>2 THEN RETURN jsonb_build_object('status','BLOCKED',
     'blocking_code','SKILL_SELECTION_TICKET_LIMIT_EXCEEDED','maximum',2); END IF;
   IF EXISTS(SELECT 1 FROM jsonb_array_elements(v_choices) v
     WHERE jsonb_typeof(v)<>'string' OR nullif(btrim(v#>>'{}'),'') IS NULL)
   OR (SELECT count(DISTINCT v#>>'{}') FROM jsonb_array_elements(v_choices) v)<>n
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_LIST_INVALID_OR_DUPLICATE'); END IF;
   v_reason:=nullif(btrim(coalesce(p_decision->>'reason','')),'');
   v_refs:=p_decision->'evidence_refs';
   IF v_reason IS NULL THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_REASON_MISSING'); END IF;
   IF n>0 AND (jsonb_typeof(v_refs)<>'array' OR jsonb_array_length(v_refs)=0
       OR p_decision->>'review_mode'<>'CURRENT_CONTEXT_REVIEW') THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_EVIDENCE_INVALID'); END IF;
   FOR v_one IN SELECT value FROM jsonb_array_elements(v_choices) LOOP
      k:=v_one#>>'{}';
      SELECT x INTO v_item FROM jsonb_array_elements(v_candidates) x WHERE x->>'skill_code'=k;
      IF v_item IS NULL THEN RETURN jsonb_build_object('status','BLOCKED',
        'blocking_code','SKILL_SELECTION_NOT_IN_ELIGIBLE_INPUT_CANDIDATES','skill_code',k); END IF;
      IF (p_decision->'descriptor_revisions'->>k) IS DISTINCT FROM v_item->>'source_revision' THEN
         RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_SOURCE_STALE',
             'skill_code',k); END IF;
      v_selected:=v_selected||jsonb_build_array(v_item||jsonb_build_object(
        'selection_mode','SEMANTIC_DESCRIPTOR',
        'selection_evidence',jsonb_build_object('reason',v_reason,'evidence_refs',v_refs,
           'descriptor_revision',v_item->>'source_revision',
           'review_mode','CURRENT_CONTEXT_REVIEW','source_ref',v_item->>'source_ref')));
   END LOOP;
   IF n=0 THEN v_findings:=jsonb_build_array(jsonb_build_object(
     'finding_code','SKILL_EXPLICIT_NONE','reason',v_reason,
     'continuation_allowed',true,'production_authorized',false)); END IF;
 END IF;
 RETURN jsonb_build_object('status','READY','skills',v_required||v_selected,
  'selection_status',CASE WHEN jsonb_array_length(v_candidates)>1 AND p_decision IS NULL
      THEN 'SKILL_SELECTION_PENDING_FINDING' ELSE 'SKILL_SELECTION_REQUESTED' END,
  'next_action','SUBMIT_SKILL_SELECTION','selected_skill_codes',coalesce(v_choices,'[]'::jsonb),
  'skill_candidates',v_candidates,'unavailable_skills',v_unavailable,
  'content_findings',v_findings,'required_skills',v_required,
  'profile_code',p_profile_code,'channel',p_channel,'continuation_allowed',true,
  'selection_mode','OPTIONAL_FAIL_OPEN','maximum_selected_skills',2);
END $function$;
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
end $function$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_type,target_code,target_repo,target_path,manifest) SELECT execution_id,operation_code,status,target_type,target_code,target_repo,target_path,manifest FROM jsonb_populate_record(NULL::public.lf_operation_execution,$historical${"execution_id":"EXEC-DB-TRAIN-PR5086-20261206025000-R47607139001","operation_code":"ACTUALIZACION_DB_LF","status":"COMPLETED","target_type":"MIGRATION","target_code":"20261206025000_lf_skill_business_scope_guard_v1","target_repo":"cristhianlujan/claude-persona-lf-patch","target_path":"supabase/migrations/20261206025000_lf_skill_business_scope_guard_v1.sql","manifest":{"pr":5086,"head_sha":"bc0a662961a4ff80d5f520bfeb41fc67016e84d1","producer":"lf-migration-merge-train","closed_by":"lf_close_db_operation_execution_v1","train_run_id":"47607139001","closure_evidence":{"pr":5086,"ledger":{"name":"lf_skill_business_scope_guard_v1","version":"20261206025000"},"parity":"PASS","merge_sha":"d5191bc907d1d7f87df25a9d8b5dd3964906fb66","train_run_id":"47607139001"},"operation_closed":true,"operation_policy_source":"SUPABASE","router_authority_receipt":{"router":"ACT-0001","issued_at":"2026-12-06T04:14:18.272651Z","action_code":"UPDATE","policy_refs":[["POL-LF-OPERATION-LIFECYCLE","v1.1-operational-closure","2adb62f8b47a599fd6a6ce2ed1f7b545678b15b0283a07dccdc235bea37e3c00"],["POL-LF-MIGRATION-NAMING","v1.0","5fb543fd8cb294c3bea2b2fe5b7d44b7161cc0e88e4bea2e001b050dc284f576"],["POL-LF-POLICY-CONSUMPTION","v1.3-assurance-cutover","a6bd42d3f6d94c4ae9c16bf1792d26fe85300d038382906f81cca079e77aa22f"],["POL-LF-SOURCE-RESOLUTION","v1.4-transversal-supabase-authority-visual-support","5fab0c7fec2d7cc88fa13a54db8dfd15c8b7e008b381364f69c707a3675aae46"],["POL-LF-STATE-MODEL","v2.0-canonical-lifecycle","f0d039a7a0f5588494c1f31b27a57ed7de8877a2a191bcd205cd38a6d5b495b3"]],"target_code":"20261206025000_lf_skill_business_scope_guard_v1","target_path":"supabase/migrations/20261206025000_lf_skill_business_scope_guard_v1.sql","target_repo":"cristhianlujan/claude-persona-lf-patch","target_type":"MIGRATION","execution_id":"EXEC-DB-TRAIN-PR5086-20261206025000-R47607139001","producer_ref":"public.lf_router_operation_catalog_match_v1","authority_ref":"ROUTER_DOWNSTREAM_AUTHORITY","contract_refs":[["CONTRACT-ACTUALIZACION-DB-LF-v0.1","ab2a04183c24636a01ba4ea69bc546773206bd494b458370259f488c7e474fad"]],"operation_code":"ACTUALIZACION_DB_LF","schema_version":"LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1","scope_attested":false,"operation_status":"SANDBOX_ACTIVE","fingerprint_sha256":"59f3d2f30773c0971ed4ba070bae3c7209c77dbb89b9bc4e54038c4de17b752b","step_binding_sha256":"27eef3f7ce5a4d14090756be903a60804e00e36be12b5404b5b618d9bbe137b2","required_policy_count":5,"resolved_policy_count":5,"route_eligibility_only":true,"operation_lifecycle_state":"OP_CANDIDATE","operation_revision_sha256":"bb4ca3a92fbb8cfbf5e33e7e5f629993368f984f7afd40c9a7bb0faa7b7b61b4"},"operation_policy_snapshots":{"STATE_MODEL":{"policy_sha":"f0d039a7a0f5588494c1f31b27a57ed7de8877a2a191bcd205cd38a6d5b495b3","policy_code":"POL-LF-STATE-MODEL","effective_at":"2026-09-14T06:11:17.435429+00:00","policy_version":"v2.0-canonical-lifecycle"},"MIGRATION_NAMING":{"policy_sha":"5fb543fd8cb294c3bea2b2fe5b7d44b7161cc0e88e4bea2e001b050dc284f576","source_ref":"supabase/migrations/20261012220000_lf_migration_naming_policy_v1.sql","policy_code":"POL-LF-MIGRATION-NAMING","effective_at":"2026-10-12T22:14:37.39897+00:00","policy_payload":{"rules":["READ_CLASSIFIER_ON_MAIN_BEFORE_NAMING_A_MIGRATION","UNCLASSIFIED_NAME_REQUIRES_SEPARATE_CLASSIFICATION_PR_MERGED_TO_MAIN_FIRST","CLASSIFICATION_PR_INCLUDES_POSITIVE_AND_NEGATIVE_TEST","NO_PREFIX_BROADENING_WITHOUT_OWNER_APPROVAL","DO_NOT_LABEL_READY_TO_MERGE_IF_UNCLASSIFIED","LISTS_LIVE_ONLY_IN_CLASSIFIER_NOT_IN_THIS_POLICY"],"scope":"OPERATION_ACTUALIZACION_DB_LF","version":"v1.0","authority":"GIT_CLASSIFIER_ON_MAIN","known_gap":"TRAIN_CLASSIFIES_AFTER_APPLY_UNTIL_PRE_APPLY_CHECK_LANDS","policy_kind":"MIGRATION_NAMING_POLICY","failure_code":"FAIL_UNCLASSIFIED_POST_CUTOVER_MIGRATION","test_pattern":"sandbox/lf_contract_gate_test/migration_source_parity/test_f0_train_exact_classification.py","classifier_ref":"main","accepted_if_any":["MANAGED_PREFIXES","STRATEGY_MIGRATION_RE","MANAGED_EXACT_NAMES","CLASSIFIED_EXTERNAL_PREFIXES","CLASSIFIED_EXTERNAL_NAMES"],"classifier_path":"sandbox/lf_contract_gate_test/migration_source_parity/lf_migration_source_parity_ci_context.py","name_definition":"migration filename without the 14-digit version and .sql","prevention_rule":"PRV-CI-009"},"policy_version":"v1.0","distribution_modes":["DIRECT","ROUTER"]},"SOURCE_RESOLUTION":{"policy_sha":"5fab0c7fec2d7cc88fa13a54db8dfd15c8b7e008b381364f69c707a3675aae46","policy_code":"POL-LF-SOURCE-RESOLUTION","effective_at":"2026-09-10T05:12:03.869191+00:00","policy_version":"v1.4-transversal-supabase-authority-visual-support"},"POLICY_CONSUMPTION":{"policy_sha":"a6bd42d3f6d94c4ae9c16bf1792d26fe85300d038382906f81cca079e77aa22f","policy_code":"POL-LF-POLICY-CONSUMPTION","effective_at":"2026-09-30T19:01:59.981942+00:00","policy_version":"v1.3-assurance-cutover"},"GOVERNANCE_LIFECYCLE":{"policy_sha":"2adb62f8b47a599fd6a6ce2ed1f7b545678b15b0283a07dccdc235bea37e3c00","policy_code":"POL-LF-OPERATION-LIFECYCLE","effective_at":"2026-09-18T05:01:27.771472+00:00","policy_version":"v1.1-operational-closure"}},"operation_policy_snapshot_at":"2026-12-06T04:14:18.192185+00:00"}}$historical$::jsonb);
SAVEPOINT no_train;
\set ON_ERROR_STOP off
\i :migration_path
\set observed_state :SQLSTATE
\set ON_ERROR_STOP on
ROLLBACK TO SAVEPOINT no_train;
SELECT :'observed_state' IN ('P0001','25P02') AND NOT EXISTS(SELECT 1 FROM public.lf_test_suites) AS expected_rejection \gset
\if :expected_rejection
\else
 SELECT 1/0;
\endif
INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_type,target_code,target_repo,target_path,manifest)
SELECT e,'ACTUALIZACION_DB_LF','IN_PROGRESS','MIGRATION',c,'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||c||'.sql',
jsonb_build_object('producer','lf-migration-merge-train','pr',0,'train_run_id','0','router_authority_receipt',jsonb_build_object('schema_version','LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1','producer_ref','public.lf_router_operation_catalog_match_v1','router','ACT-0001','operation_code','ACTUALIZACION_DB_LF','action_code','UPDATE','execution_id',e,'target_repo','cristhianlujan/claude-persona-lf-patch','target_code',c,'target_type','MIGRATION','target_path','supabase/migrations/'||c||'.sql','route_eligibility_only',true,'fingerprint_sha256',repeat('a',64)))
FROM (SELECT :'migration_code' c,concat('EXEC-DB-TRAIN-PR0-',left(:'migration_code',14),'-R0') e) f;

\i :migration_path
DO $cases$ DECLARE c record; v jsonb; n int:=0; BEGIN
 IF (SELECT count(*) FROM public.lf_test_suite_cases WHERE suite_code='TS-SKILL-OP-CREATE-V1')<>20 OR EXISTS(SELECT 1 FROM public.lf_test_suite_cases WHERE test_code IN ('A05','A08','A10')) OR NOT EXISTS(SELECT 1 FROM public.lf_test_suites WHERE metadata#>>'{pilot_acceptance,lot}'='08') THEN RAISE EXCEPTION 'SC09_CASE_SCOPE'; END IF;
 FOR c IN SELECT * FROM public.lf_test_suite_cases WHERE test_code LIKE 'A%' ORDER BY test_order LOOP
  v:=public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION','CREACION_SKILL_LF','93232df5fe0cbfd410d5e8eb40bc6df4ce9eb27385c920d8e26981596c80626a');
  IF v->>'passed' IS DISTINCT FROM 'true' OR v#>>'{actual,evidence_current}' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'SC09_CASE_FAILED % %',c.test_code,v;END IF;
  n:=n+1; RAISE NOTICE 'PASS SC09_CANONICAL_CASE %',c.test_code;
  v:=public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION','CREACION_PERFIL_LF','93232df5fe0cbfd410d5e8eb40bc6df4ce9eb27385c920d8e26981596c80626a');
  IF v->>'passed' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'SC09_WRONG_SUBJECT';END IF;
  v:=public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION','CREACION_SKILL_LF',repeat('a',64));
  IF v->>'passed' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'SC09_WRONG_REVISION';END IF;
 END LOOP;
 IF n<>7 THEN RAISE EXCEPTION 'SC09_COUNT';END IF;
 v:=public.lf_eval_strategy_matrix_probe_v1('{"probe_code":"SKILL_FACTORY_ACCEPTANCE_CASE","case_id":"A05","fixture_case":"no_consumer"}','OPERATION','CREACION_SKILL_LF','93232df5fe0cbfd410d5e8eb40bc6df4ce9eb27385c920d8e26981596c80626a');
 IF v->>'passed' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'SC09_PILOT_CASE_ADMITTED';END IF;
 RAISE NOTICE 'PASS SC09_SCOPE_NEGATIVES';
END $cases$;
SAVEPOINT proof_drift;
UPDATE public.lf_operation_execution SET status='BLOCKED' WHERE execution_id='EXEC-DB-TRAIN-PR5086-20261206025000-R47607139001';
DO $$BEGIN IF (public.lf_eval_strategy_matrix_probe_v1('{"probe_code":"SKILL_FACTORY_ACCEPTANCE_CASE","case_id":"A01","fixture_case":"lf_ok"}','OPERATION','CREACION_SKILL_LF','93232df5fe0cbfd410d5e8eb40bc6df4ce9eb27385c920d8e26981596c80626a')->>'passed') IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'SC09_PROOF_DRIFT_BYPASS';END IF;RAISE NOTICE 'PASS SC09_PROOF_DRIFT_BLOCK';END$$;
ROLLBACK TO SAVEPOINT proof_drift;
DO $$BEGIN IF (public.lf_eval_strategy_matrix_probe_v1('{"probe_code":"UNKNOWN_SC09"}','OPERATION','CREACION_PERFIL_LF',repeat('a',64))#>>'{actual,error}') IS DISTINCT FROM 'UNKNOWN_PROBE_CODE' OR (public.lf_eval_strategy_matrix_probe_v1('{"probe_code":"QUALIFICATION_BINDING_PRESENT"}','OPERATION','CREACION_SKILL_LF',repeat('a',64))->>'passed') IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'SC09_EXISTING_PROBE_REGRESSION';END IF;RAISE NOTICE 'PASS SC09_EXISTING_PROBE_REGRESSION';END$$;
ROLLBACK;
SELECT to_regclass('public.lf_test_suites') IS NULL AS rolled_back \gset
\if :rolled_back
 \echo 'SC09_PG17_REGISTRATION_ROLLBACK_PASS'
\else
 SELECT 1/0;
\endif
