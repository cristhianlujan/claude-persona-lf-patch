\set ON_ERROR_STOP on
-- Candidate registration replay, not qualification. The known missing probe must block atomically.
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
SAVEPOINT no_train;
\set ON_ERROR_STOP off
\i :migration_path
\set observed_state :SQLSTATE
\set ON_ERROR_STOP on
ROLLBACK TO SAVEPOINT no_train;
SELECT :'observed_state'='P0001' AS expected_rejection \gset
\if :expected_rejection
\else
 SELECT 1/0;
\endif
INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_type,target_code,target_repo,target_path,manifest)
SELECT e,'ACTUALIZACION_DB_LF','IN_PROGRESS','MIGRATION',c,'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||c||'.sql',
jsonb_build_object('producer','lf-migration-merge-train','pr',0,'train_run_id','0','router_authority_receipt',jsonb_build_object('schema_version','LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1','producer_ref','public.lf_router_operation_catalog_match_v1','router','ACT-0001','operation_code','ACTUALIZACION_DB_LF','action_code','UPDATE','execution_id',e,'target_repo','cristhianlujan/claude-persona-lf-patch','target_code',c,'target_type','MIGRATION','target_path','supabase/migrations/'||c||'.sql','route_eligibility_only',true,'fingerprint_sha256',repeat('a',64)))
FROM (SELECT :'migration_code' c,concat('EXEC-DB-TRAIN-PR0-',left(:'migration_code',14),'-R0') e) f;
SAVEPOINT missing_probes;
\set ON_ERROR_STOP off
\i :migration_path
\set observed_state :SQLSTATE
\set ON_ERROR_STOP on
ROLLBACK TO SAVEPOINT missing_probes;
SELECT :'observed_state'='P0001' AND NOT EXISTS(SELECT 1 FROM public.lf_test_suites) AND NOT EXISTS(SELECT 1 FROM public.lf_test_suite_cases) AND NOT EXISTS(SELECT 1 FROM public.lf_test_requirement_bindings) AS blocked_atomically \gset
\if :blocked_atomically
 \echo 'SC09_MISSING_PROBES_BLOCKED_ATOMICALLY'
\else
 SELECT 1/0;
\endif
ROLLBACK;
SELECT to_regclass('public.lf_test_suites') IS NULL AS rolled_back \gset
\if :rolled_back
 \echo 'SC09_NEGATIVE_REGISTRATION_REPLAY_PASS_NOT_QUALIFIED'
\else
 SELECT 1/0;
\endif
