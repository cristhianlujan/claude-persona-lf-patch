\set ON_ERROR_STOP on
-- Isolated PG17 projection: exact live recorder function and exact relevant judge/binding/contract rows.
-- Tests recorder boundary using server-side assertion fixture, not full factory/runtime E2E.
SELECT current_database()='lf_sc15_sandbox' AND current_setting('server_version_num')::int BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AND to_regclass('public.lf_operation_registry') IS NULL AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
BEGIN;
CREATE TABLE public.lf_operation_registry(operation_code text,applies_to_asset_type text);
CREATE TABLE public.lf_operation_execution(execution_id text,operation_code text,target_type text,target_code text,target_repo text,target_path text,status text,manifest jsonb,completed_at timestamptz,updated_at timestamptz,updated_by_execution_id text);
CREATE TABLE public.lf_operation_steps(operation_code text,step_id text,step_order integer,execution_order integer,active boolean,required boolean,source_sha text);
CREATE TABLE public.lf_operation_step_contracts(operation_code text,step_id text,step_order integer,status text,blocking_code text,next_if_pass text);
CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text,step_id text,step_order integer,status text,judge_code text,clean_result_value text,return_result_value text,blocked_result_value text,required_evidence_keys jsonb);
CREATE TABLE public.lf_operation_judges(operation_code text,judge_code text,status text,judge_sha text,pass_if jsonb,fail_if jsonb,result_values jsonb,updated_at timestamptz);
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_order integer,step_id text,status text,evidence_ref text,evidence_payload jsonb,notes text,created_by_execution_id text);
INSERT INTO public.lf_operation_registry VALUES('CREACION_SKILL_LF','SKILL');
INSERT INTO public.lf_operation_steps SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_steps,$snapshot$[{"active":true,"step_id":"contract_judge","required":true,"created_at":"2026-05-30T07:03:05.301458+00:00","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","step_order":26,"updated_at":"2026-10-06T19:54:33.993271+00:00","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","operation_code":"CREACION_SKILL_LF","execution_order":360,"evidence_required":"judge_pass","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"}]$snapshot$::jsonb);
INSERT INTO public.lf_operation_step_contracts SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_step_contracts,$snapshot$[{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Juzgar el cumplimiento del contrato operativo de la skill contra la evidencia registrada.","step_id":"contract_judge","created_at":"2026-06-13T07:14:11.856617+00:00","step_order":26,"updated_at":"2026-12-06T03:59:37.308349+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_CONTRACT_JUDGE_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","contract_judged"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"contract_judged","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"contract_judged","invented_source_or_destination":true},"execution_order":360,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CONTRACT_JUDGE_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["contract_judged","step_result","blocking_codes","integral_design_judgment","material_evidence_refs"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"}]$snapshot$::jsonb);
INSERT INTO public.lf_operation_step_judge_bindings SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_step_judge_bindings,$snapshot$[{"status":"ACTIVE_ENFORCEMENT","step_id":"contract_judge","created_at":"2026-08-30T00:49:09.29861+00:00","judge_code":"JUDGE_CONTRATO_SKILL_LF","step_order":26,"updated_at":"2026-12-06T03:59:37.308349+00:00","operation_code":"CREACION_SKILL_LF","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN","required_evidence_keys":["contract_judged","step_result","blocking_codes","integral_design_judgment","material_evidence_refs"],"created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"}]$snapshot$::jsonb);
INSERT INTO public.lf_operation_judges SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_judges,$snapshot$[{"status":"ACTIVE_ENFORCEMENT","fail_if":["write_without_contract","wrong_repository","wrong_path","runtime_enabled","automatic_impact_enabled","no_readback","missing_execution_id","missing_required_step","missing_research_pack","weak_research_pack_evidence","missing_research_to_rules_matrix","missing_decision_matrix","assistant_freeform_decision","missing_source_sha","missing_contract_sha","missing_judge_sha","blocking_observations"],"pass_if":["repo_matrix_read","contract_read","destination_validated","runtime_no_habilitado","automatic_impact_bloqueado","all_required_steps_pass","research_pack_pass","research_pack_evidence_strong","research_to_rules_matrix_present","decision_matrix_present","source_sha_present","contract_sha_present","judge_sha_present","github_write_done","github_readback_done","no_blocking_observations"],"judge_sha":"825a4368d3ddfec20bb2cab392563d8a392d1845","created_at":"2026-05-28T02:58:26.952614+00:00","judge_code":"JUDGE_CONTRATO_SKILL_LF","judge_path":"gobernanza/judges/judge_contrato_skill_lf.yaml","updated_at":"2026-08-30T00:49:09.29861+00:00","result_values":["PASS","FAIL","BLOCKED","RETURN_TO_WORKER"],"operation_code":"CREACION_SKILL_LF","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"status":"ACTIVE_ENFORCEMENT","fail_if":{"missing_judge":"BLOCKED_REQUIRED_STEP_JUDGE_MISSING","missing_contract":"BLOCKED_REQUIRED_STEP_CONTRACT_MISSING","readback_missing":"NO_CLOSE_IF_READBACK_NOT_VERIFIED","required_step_not_clean":"NO_CLOSE_IF_REQUIRED_STEP_NOT_CLEAN_PASS","generic_critical_contract":"BLOCKED_GENERIC_CRITICAL_STEP_CONTRACT"},"pass_if":{"blocked_if":["required_step_missing_contract","required_step_missing_judge","critical_step_generic_contract","required_step_not_clean_pass","blocking_code_open","readback_not_passed"],"criticality":"CRITICAL_BLOCKING","no_close_if":["any_required_step_not_clean_pass"],"pass_example":{"judge_result":"PASS","missing_judges":[],"missing_contracts":[],"required_steps_clean_pass":true,"generic_critical_contracts":[]},"pass_minimum":["all_required_steps_have_contract","all_required_steps_have_active_mini_judge_binding","all_required_steps_clean_pass_or_explicit_allowed_na","no_critical_step_generic_contract","no_blocking_codes_open","readback_passed_before_close"],"block_example":{"judge_result":"BLOCKED_GENERIC_CRITICAL_STEP_CONTRACT","generic_critical_contracts":["github_write"]},"blocked_result":"NO_CLOSE_IF_REQUIRED_STEP_NOT_CLEAN_PASS","severity_layer":"CLOSE","needs_repair_if":["non_critical_required_step_needs_repair","reporting_step_missing_summary"],"worker_guidance":["Evaluar required steps usando judge bindings activos","Distinguir repairable de hard block","No declarar close si un required step no paso limpio","Listar generic_critical_contracts si existen"],"hard_block_only_if":["critical_step_generic_contract","required_step_missing_judge","required_step_not_clean_pass_after_repair","readback_not_passed"],"repair_before_block":["Si falta evidencia repairable en step no-write, retornar worker","Si contrato critico sigue STRUCTURAL_ONLY, retornar a refinamiento de contrato","Si missing_judge en required step, retornar a backend config"],"semantic_refinement_status":"SEMANTIC_REFINED"},"judge_sha":"CONTRACT_CREACION_PERFIL_LF_CONTRACT_JUDGE_V1","created_at":"2026-06-06T06:13:26.809707+00:00","judge_code":"MINI_JUDGE_CREACION_PERFIL_LF_CONTRACT_JUDGE_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_PERFIL_LF/contract_judge","updated_at":"2026-06-06T08:07:55.421529+00:00","result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN"},"operation_code":"CREACION_PERFIL_LF","created_by_execution_id":"UNKNOWN","updated_by_execution_id":null}]$snapshot$::jsonb);
CREATE OR REPLACE FUNCTION public.lf_record_operation_step_core_v1(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text, p_expected_operation_code text, p_expected_target_type text, p_contract_status text, p_binding_status text, p_judge_status text, p_trust_validation jsonb, p_close_on_report_output boolean, p_recorder_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_execution public.lf_operation_execution%rowtype;
  v_registry public.lf_operation_registry%rowtype;
  v_step public.lf_operation_steps%rowtype;
  v_contract public.lf_operation_step_contracts%rowtype;
  v_binding public.lf_operation_step_judge_bindings%rowtype;
  v_judge public.lf_operation_judges%rowtype;
  v_existing public.lf_operation_execution_steps%rowtype;
  v_contract_count integer := 0;
  v_binding_count integer := 0;
  v_judge_count integer := 0;
  v_prior_missing integer := 0;
  v_prior_bad integer := 0;
  v_required_not_clean integer := 0;
  v_key text;
  v_missing_keys text[] := array[]::text[];
  v_blocking_codes jsonb := '[]'::jsonb;
  v_assertions jsonb := '[]'::jsonb;
  v_hard_fails jsonb := '[]'::jsonb;
  v_pass_if_norm jsonb := '[]'::jsonb;
  v_fail_if_norm jsonb := '[]'::jsonb;
  v_result_values_norm jsonb := '[]'::jsonb;
  v_missing_pass_items text[] := array[]::text[];
  v_triggered_fail_items text[] := array[]::text[];
  v_pass_item text;
  v_fail_item text;
  v_derived_result text;
  v_block_code text;
  v_block_details jsonb := '{}'::jsonb;
  v_payload jsonb;
  v_attempt_history jsonb := '[]'::jsonb;
  v_existing_retryable boolean := false;
  v_snapshot_steps jsonb;
  v_snapshot_applies boolean := false;
  v_snapshot_invalid boolean := false;
  v_route_guard jsonb;
begin
  if p_execution_id is null or btrim(p_execution_id)='' or p_step_id is null or btrim(p_step_id)='' or p_actor_execution_id is null or btrim(p_actor_execution_id)='' then
    return jsonb_build_object('outcome','BLOCKED','code','STEP_IDENTITY_OR_ACTOR_MISSING','durable',false);
  end if;
  if p_step_id='init_execution' then return jsonb_build_object('outcome','BLOCKED','code','INIT_STEP_IMMUTABLE','durable',false); end if;
  if p_evidence_payload is null or jsonb_typeof(p_evidence_payload)<>'object' then return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_PAYLOAD_INVALID','durable',false); end if;
  if p_trust_validation is null
     or jsonb_typeof(p_trust_validation) is distinct from 'object'
     or not (p_trust_validation ? 'valid')
     or jsonb_typeof(p_trust_validation->'valid') is distinct from 'boolean' then
    return jsonb_build_object('outcome','BLOCKED','code','TRUST_VALIDATION_INVALID','durable',false);
  end if;

  select * into v_execution from public.lf_operation_execution where execution_id=p_execution_id for update;
  if not found or v_execution.operation_code<>p_expected_operation_code or v_execution.target_type<>p_expected_target_type then
    return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_IDENTITY_INVALID','durable',false);
  end if;
  if v_execution.status<>'IN_PROGRESS' then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;

  if v_execution.operation_code='EJECUCION_ROUTER_LF' then
    p_trust_validation:=public.lf_router_execution_trust_validation_v1(
      p_execution_id,p_step_id,p_evidence_payload
    );
  end if;

  -- Frozen execution contract is authoritative when present. No silent fallback
  -- when a snapshot is malformed; legacy executions without a snapshot retain
  -- the original current-catalog behavior.
  v_snapshot_steps:=v_execution.manifest#>'{operation_policy_snapshots,PASS_POLICY,policy_payload,required_steps}';
  if v_snapshot_steps is not null then
    if jsonb_typeof(v_snapshot_steps)<>'array' or jsonb_array_length(v_snapshot_steps)=0 then
      return jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID','durable',false);
    end if;
    if exists (
      select 1 from jsonb_array_elements(v_snapshot_steps) a(value)
      where jsonb_typeof(a.value)<>'string' or nullif(btrim(a.value #>> '{}'),'') is null
    ) or (
      select count(*) from jsonb_array_elements_text(v_snapshot_steps)
    ) <> (
      select count(distinct value) from jsonb_array_elements_text(v_snapshot_steps) s(value)
    ) or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) s(value)
      where not exists (
        select 1 from public.lf_operation_steps os
        where os.operation_code=v_execution.operation_code and os.step_id=s.value
          and os.active and os.required
      )
    ) then
      return jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID','durable',false);
    end if;
    v_snapshot_applies:=true;
  end if;


  select * into v_registry from public.lf_operation_registry where operation_code=v_execution.operation_code;
  if not found or v_registry.applies_to_asset_type<>v_execution.target_type then return jsonb_build_object('outcome','BLOCKED','code','OPERATION_REGISTRY_TARGET_MISMATCH','durable',false); end if;

  select * into v_step from public.lf_operation_steps where operation_code=v_execution.operation_code and step_id=p_step_id and active is true;
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_NOT_ACTIVE','durable',false); end if;

  select count(*) into v_contract_count from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_contract_status;
  if v_contract_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_CONTRACT_NOT_EXACT','count',v_contract_count,'durable',false); end if;
  select * into v_contract from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_contract_status limit 1;

  select count(*) into v_binding_count from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_binding_status;
  if v_binding_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_BINDING_NOT_EXACT','count',v_binding_count,'durable',false); end if;
  select * into v_binding from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_binding_status limit 1;

  select count(*) into v_judge_count from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  if v_judge_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_NOT_EXACT','count',v_judge_count,'durable',false); end if;
  select * into v_judge from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;

  select * into v_existing from public.lf_operation_execution_steps where execution_id=p_execution_id and step_order=v_step.step_order;
  if found and v_existing.step_id<>p_step_id then return jsonb_build_object('outcome','BLOCKED','code','STEP_ORDER_ALREADY_BOUND_TO_OTHER_STEP','durable',true); end if;
  if found then
    if v_existing.status=v_binding.clean_result_value
       and v_existing.evidence_ref is not distinct from p_evidence_ref
       and (
         (v_existing.evidence_payload - array[
           'step_result','derived_result','derived_by_judge','mini_judge_code','mini_judge_result',
           'missing_pass_items','triggered_fail_items','attempt_history','recorded_by_rpc','core_recorder',
           'trust_validation','assertions_checked','hard_fails_checked','caller_assertions_ignored',
           'blocking_findings','blocking_codes','return_to_worker_reasons','canonical_route_guard_receipt'
         ]::text[])
         is not distinct from
         (p_evidence_payload - array['assertions_checked','hard_fails_checked','caller_assertions_ignored','blocking_codes','canonical_route_guard_receipt']::text[])
       )
       and coalesce(v_existing.evidence_payload->'blocking_codes','[]'::jsonb)
           is not distinct from coalesce(p_evidence_payload->'blocking_codes','[]'::jsonb)
       and (v_existing.evidence_payload->'trust_validation') is not distinct from p_trust_validation
       and (p_trust_validation->'valid') is not distinct from 'true'::jsonb then
      return jsonb_build_object('outcome','STEP_RECORDED','replay',true,'step_id',p_step_id,'status',v_existing.status,'execution_status',v_execution.status);
    end if;
    if v_existing.status in (v_binding.blocked_result_value,v_binding.return_result_value) then
      v_existing_retryable:=true;
      if jsonb_typeof(v_existing.evidence_payload->'attempt_history')='array' then v_attempt_history:=v_existing.evidence_payload->'attempt_history'; end if;
    else
      return jsonb_build_object('outcome','BLOCKED','code','STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE','status',v_existing.status,'durable',true);
    end if;
  end if;

  select count(*) into v_prior_missing
  from public.lf_operation_steps s
  where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    ))
    and coalesce(s.execution_order,s.step_order)<coalesce(v_step.execution_order,v_step.step_order)
    and not exists(select 1 from public.lf_operation_execution_steps es where es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id);

  select count(*) into v_prior_bad
  from public.lf_operation_steps s
  join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id
  left join public.lf_operation_step_judge_bindings pb on pb.operation_code=s.operation_code and pb.step_order=s.step_order and pb.step_id=s.step_id and pb.status=p_binding_status
  where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    ))
    and coalesce(s.execution_order,s.step_order)<coalesce(v_step.execution_order,v_step.step_order)
    and (pb.clean_result_value is null or es.status<>pb.clean_result_value);

  if v_prior_missing>0 or v_prior_bad>0 then
    v_block_code:='PRIOR_REQUIRED_STEP_NOT_CLEAN';
    v_block_details:=jsonb_build_object('prior_missing',v_prior_missing,'prior_bad',v_prior_bad);
  end if;

  if v_block_code is null and (p_trust_validation->'valid') is distinct from 'true'::jsonb then
    v_block_code:=coalesce(nullif(p_trust_validation->>'code',''),'TRUST_VALIDATION_FAILED');
    v_block_details:=coalesce(p_trust_validation->'details','{}'::jsonb);
  end if;

  if v_block_code is null then
    for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop
      if not (p_evidence_payload ? v_key) or p_evidence_payload->v_key is null or p_evidence_payload->v_key='null'::jsonb or (jsonb_typeof(p_evidence_payload->v_key)='string' and btrim(p_evidence_payload->>v_key)='') then
        v_missing_keys:=array_append(v_missing_keys,v_key);
      end if;
    end loop;
    if cardinality(v_missing_keys)>0 then
      v_block_code:='REQUIRED_EVIDENCE_MISSING';
      v_block_details:=jsonb_build_object('missing_keys',to_jsonb(v_missing_keys));
    end if;
  end if;

  if v_block_code is null
     and v_execution.operation_code='EJECUCION_ESTRATEGIA_LF'
     and p_step_id='pre_write_execution_binding_gate' then
    v_route_guard:=public.lf_strategy_canonical_route_guard_v1(
      p_execution_id,v_execution.operation_code,false
    );
    if coalesce((v_route_guard->>'valid')::boolean,false) is not true then
      v_block_code:=coalesce(nullif(v_route_guard->>'blocking_code',''),'CANONICAL_ROUTE_GUARD_FAILED');
      v_block_details:=jsonb_build_object(
        'route_guard',v_route_guard,
        'execution_id',p_execution_id,
        'step_id',p_step_id
      );
    end if;
  end if;

  if v_block_code is null and p_evidence_payload ? 'blocking_codes' then
    if jsonb_typeof(p_evidence_payload->'blocking_codes')<>'array' then v_block_code:='BLOCKING_CODES_INVALID';
    else v_blocking_codes:=p_evidence_payload->'blocking_codes'; if jsonb_array_length(v_blocking_codes)>0 then v_block_code:=coalesce(v_contract.blocking_code,'STEP_BLOCKED'); v_block_details:=jsonb_build_object('caller_blocking_codes',v_blocking_codes); end if; end if;
  end if;

  if jsonb_typeof(v_judge.result_values)='array' then v_result_values_norm:=v_judge.result_values;
  elsif jsonb_typeof(v_judge.result_values)='object' then select coalesce(jsonb_agg(value order by key),'[]'::jsonb) into v_result_values_norm from jsonb_each_text(v_judge.result_values) where value is not null and btrim(value)<>'';
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_RESULT_VALUES_SHAPE_INVALID','durable',false); end if;

  if jsonb_typeof(v_judge.pass_if)='array' then v_pass_if_norm:=v_judge.pass_if;
  elsif jsonb_typeof(v_judge.pass_if)='object' and jsonb_typeof(v_judge.pass_if->'pass_if')='array' then v_pass_if_norm:=v_judge.pass_if->'pass_if';
  elsif jsonb_typeof(v_judge.pass_if)='object' then select coalesce(jsonb_agg(key order by key),'[]'::jsonb) into v_pass_if_norm from jsonb_each(v_judge.pass_if) where value='true'::jsonb;
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_PASS_IF_SHAPE_INVALID','durable',false); end if;

  if jsonb_typeof(v_judge.fail_if)='array' then v_fail_if_norm:=v_judge.fail_if;
  elsif jsonb_typeof(v_judge.fail_if)='object' and jsonb_typeof(v_judge.fail_if->'fail_if')='array' then v_fail_if_norm:=v_judge.fail_if->'fail_if';
  elsif jsonb_typeof(v_judge.fail_if)='object' then select coalesce(jsonb_agg(key order by key),'[]'::jsonb) into v_fail_if_norm from jsonb_each(v_judge.fail_if) where value='true'::jsonb;
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_FAIL_IF_SHAPE_INVALID','durable',false); end if;

  if (p_trust_validation->'valid') is not distinct from 'true'::jsonb
     and not (p_trust_validation ? 'server_assertions') then
    return jsonb_build_object('outcome','BLOCKED','code','SERVER_ASSERTIONS_REQUIRED_FOR_VALID_TRUST','durable',false);
  end if;
  v_assertions:=coalesce(p_trust_validation->'server_assertions','[]'::jsonb);
  v_hard_fails:=coalesce(p_trust_validation->'server_hard_fails','[]'::jsonb);
  if jsonb_typeof(v_assertions)<>'array' or jsonb_typeof(v_hard_fails)<>'array' then
    if v_block_code is null then v_block_code:='JUDGE_EVIDENCE_ARRAYS_INVALID'; v_block_details:='{}'::jsonb; end if;
  end if;

  if v_block_code is null then
    for v_fail_item in select jsonb_array_elements_text(v_fail_if_norm) loop
      if exists(select 1 from jsonb_array_elements_text(v_hard_fails) hf where hf=v_fail_item) then v_triggered_fail_items:=array_append(v_triggered_fail_items,v_fail_item); end if;
    end loop;
    if cardinality(v_triggered_fail_items)>0 then
      v_block_code:='JUDGE_FAIL_CONDITION_TRIGGERED';
      v_block_details:=jsonb_build_object('triggered_fail_items',to_jsonb(v_triggered_fail_items));
    else
      for v_pass_item in select jsonb_array_elements_text(v_pass_if_norm) loop
        if not exists(select 1 from jsonb_array_elements_text(v_assertions) pa where pa=v_pass_item) then v_missing_pass_items:=array_append(v_missing_pass_items,v_pass_item); end if;
      end loop;
      if cardinality(v_missing_pass_items)>0 then v_derived_result:=v_binding.return_result_value; else v_derived_result:=v_binding.clean_result_value; end if;
    end if;
  end if;

  if v_block_code is not null then v_derived_result:=v_binding.blocked_result_value; end if;
  if not exists(select 1 from jsonb_array_elements_text(v_result_values_norm) rv where rv=v_derived_result) then return jsonb_build_object('outcome','BLOCKED','code','DERIVED_RESULT_NOT_ALLOWED_BY_JUDGE','derived_result',v_derived_result,'durable',false); end if;

  v_payload:=(p_evidence_payload - array['assertions_checked','hard_fails_checked','caller_assertions_ignored']::text[])
    || jsonb_build_object(
      'assertions_checked',v_assertions,
      'hard_fails_checked',v_hard_fails,
      'caller_assertions_ignored',true
    );
  if v_route_guard is not null then
    v_payload:=v_payload||jsonb_build_object('canonical_route_guard_receipt',v_route_guard);
  end if;
  for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop if not (v_payload ? v_key) then v_payload:=v_payload||jsonb_build_object(v_key,null); end if; end loop;

  if v_derived_result=v_binding.blocked_result_value then
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','BLOCKED','code',v_block_code,'evidence_ref',p_evidence_ref,'details',v_block_details));
    v_payload:=v_payload||jsonb_build_object('blocking_findings',jsonb_build_array(v_block_code),'blocking_codes',jsonb_build_array(v_block_code),'return_to_worker_reasons','[]'::jsonb);
  elsif v_derived_result=v_binding.return_result_value then
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','RETURN','code','JUDGE_PASS_CONDITIONS_INCOMPLETE','evidence_ref',p_evidence_ref,'details',jsonb_build_object('missing_pass_items',to_jsonb(v_missing_pass_items))));
    v_payload:=v_payload||jsonb_build_object('blocking_findings','[]'::jsonb,'blocking_codes','[]'::jsonb,'return_to_worker_reasons',to_jsonb(v_missing_pass_items));
  else
    v_payload:=v_payload||jsonb_build_object('blocking_findings','[]'::jsonb,'blocking_codes','[]'::jsonb,'return_to_worker_reasons','[]'::jsonb);
  end if;

  v_payload:=v_payload||jsonb_build_object('step_result',v_derived_result,'derived_result',v_derived_result,'derived_by_judge',v_binding.judge_code,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_derived_result,'missing_pass_items',to_jsonb(v_missing_pass_items),'triggered_fail_items',to_jsonb(v_triggered_fail_items),'attempt_history',v_attempt_history,'recorded_by_rpc',p_recorder_name,'core_recorder','lf_record_operation_step_core_v1','trust_validation',p_trust_validation);

  if v_existing_retryable then
    update public.lf_operation_execution_steps set status=v_derived_result,evidence_ref=p_evidence_ref,evidence_payload=v_payload,notes='Retry persisted transactionally by operation-neutral recorder core.' where execution_id=p_execution_id and step_order=v_step.step_order and step_id=p_step_id;
  else
    insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
    values(p_execution_id,v_step.step_order,p_step_id,v_derived_result,p_evidence_ref,v_payload,'Recorded transactionally by operation-neutral recorder core.',p_actor_execution_id);
  end if;

  if v_derived_result=v_binding.clean_result_value and p_close_on_report_output and p_step_id='report_output' then
    select count(*) into v_required_not_clean
    from public.lf_operation_steps s
    left join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id
    left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_order=s.step_order and b.step_id=s.step_id and b.status=p_binding_status
    where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    )) and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);
    if v_required_not_clean>0 then raise exception 'OPERATION_COMPLETION_NOT_CLEAN execution=% required_not_clean=%',p_execution_id,v_required_not_clean; end if;
    update public.lf_operation_execution set status='COMPLETED',completed_at=coalesce(completed_at,now()),manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('operation_closed',true,'next_gate',coalesce(p_evidence_payload->'next_gate',manifest->'next_gate')),updated_by_execution_id=p_actor_execution_id,updated_at=now() where execution_id=p_execution_id and status='IN_PROGRESS';
  end if;

  return jsonb_build_object('outcome',case when v_derived_result=v_binding.clean_result_value then 'STEP_RECORDED' when v_derived_result=v_binding.return_result_value then 'RETURN_TO_ROUTER' else 'BLOCKED' end,'replay',false,'execution_id',p_execution_id,'operation_code',v_execution.operation_code,'step_id',p_step_id,'step_order',v_step.step_order,'execution_order',v_step.execution_order,'status',v_derived_result,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_derived_result,'next_gate',v_contract.next_if_pass,'resumed_from_blocked',v_existing_retryable,'prior_attempt_count',jsonb_array_length(v_attempt_history),'code',v_block_code);
end;
$function$

DO $core_sha$ BEGIN IF md5(pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure)) IS DISTINCT FROM 'fe08a25c8e3c023d7181194d2dfdee0d' THEN RAISE EXCEPTION 'SC15_CORE_PREIMAGE'; END IF; END $core_sha$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES ('SC15-CLEAN','CREACION_SKILL_LF','SKILL','TEST_CANDIDATE','cristhianlujan/claude-persona-lf-patch','skills/test_candidate','IN_PROGRESS','{}'),
('SC15-BLOCK','CREACION_SKILL_LF','SKILL','TEST_CANDIDATE_2','cristhianlujan/claude-persona-lf-patch','skills/test_candidate_2','IN_PROGRESS','{}'),
('SC15-RETURN','CREACION_SKILL_LF','SKILL','TEST_CANDIDATE_3','cristhianlujan/claude-persona-lf-patch','skills/test_candidate_3','IN_PROGRESS','{}'),
('EXEC-DB-TRAIN-PR1-20261206120000-R1','ACTUALIZACION_DB_LF','MIGRATION','20261206120000_lf_skill_creation_sc15_contract_judge_results_v1','cristhianlujan/claude-persona-lf-patch','supabase/migrations/20261206120000_lf_skill_creation_sc15_contract_judge_results_v1.sql','IN_PROGRESS',
'{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1","router_authority_receipt":{"operation_code":"ACTUALIZACION_DB_LF","execution_id":"EXEC-DB-TRAIN-PR1-20261206120000-R1","target_path":"supabase/migrations/20261206120000_lf_skill_creation_sc15_contract_judge_results_v1.sql","fingerprint_sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}');
CREATE FUNCTION public.sc15_probe(eid text,mode text) RETURNS jsonb LANGUAGE plpgsql AS $probe$
DECLARE v jsonb; a jsonb; h jsonb:='[]'; bc jsonb:='[]';
BEGIN
 SELECT pass_if INTO a FROM public.lf_operation_judges WHERE judge_code='JUDGE_CONTRATO_SKILL_LF';
 IF mode='BLOCK' THEN h:='["blocking_observations"]'; END IF;
 IF mode='RETURN' THEN a:='[]'; END IF;
 v:=public.lf_record_operation_step_core_v1(eid,'contract_judge','fixture://sc15/'||mode,
 jsonb_build_object('contract_judged',true,'step_result','PENDING_SERVER_JUDGE','blocking_codes',bc,'integral_design_judgment',jsonb_build_object('scope','fixture'),'material_evidence_refs',jsonb_build_array('fixture://sc15')),
 eid,'CREACION_SKILL_LF','SKILL','ACTIVE','ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT',
 jsonb_build_object('valid',true,'server_assertions',a,'server_hard_fails',h),false,'lf_record_creation_factory_step_v1');
 RETURN v;
END $probe$;
DO $old$ DECLARE r jsonb; m text; eid text; BEGIN
 FOREACH m IN ARRAY ARRAY['CLEAN','BLOCK','RETURN'] LOOP
 eid:='SC15-'||m; r:=public.sc15_probe(eid,m);
 IF r->>'code' IS DISTINCT FROM 'DERIVED_RESULT_NOT_ALLOWED_BY_JUDGE' OR EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=eid) THEN RAISE EXCEPTION 'SC15_OLD_BUG_NOT_REPRODUCED:%:%',m,r; END IF;
 END LOOP;
 RAISE NOTICE 'PASS SC15_OLD_BUG_REPRODUCED';
END $old$;
CREATE TEMP TABLE sc15_before_judges AS SELECT * FROM public.lf_operation_judges;
CREATE TEMP TABLE sc15_before_bindings AS SELECT * FROM public.lf_operation_step_judge_bindings;
\i supabase/migrations/20261206120000_lf_skill_creation_sc15_contract_judge_results_v1.sql
DO $new$ DECLARE r jsonb; m text; want text; eid text; BEGIN
 FOREACH m IN ARRAY ARRAY['CLEAN','BLOCK','RETURN'] LOOP
 eid:='SC15-'||m;
 want:=CASE m WHEN 'CLEAN' THEN 'STEP_CLEAN_PASS' WHEN 'BLOCK' THEN 'BLOCKED_CONTRACT_JUDGE_NOT_CLEAN' ELSE 'RETURN_TO_WORKER_FOR_SELF_REPAIR' END;
 r:=public.sc15_probe(eid,m);
 IF r->>'status' IS DISTINCT FROM want OR (SELECT status FROM public.lf_operation_execution_steps WHERE execution_id=eid AND step_id='contract_judge') IS DISTINCT FROM want THEN RAISE EXCEPTION 'SC15_NEW_RESULT_MISMATCH:%:%',m,r; END IF;
 IF m='BLOCK' AND r->>'code' IS DISTINCT FROM 'JUDGE_FAIL_CONDITION_TRIGGERED' THEN RAISE EXCEPTION 'SC15_BLOCK_REASON_DRIFT:%',r; END IF;
 RAISE NOTICE 'PASS SC15_% %',m,want;
 END LOOP;
 IF EXISTS(SELECT * FROM sc15_before_bindings EXCEPT SELECT * FROM public.lf_operation_step_judge_bindings)
 OR EXISTS(SELECT to_jsonb(j)-ARRAY['result_values','updated_at'] FROM sc15_before_judges j EXCEPT SELECT to_jsonb(j)-ARRAY['result_values','updated_at'] FROM public.lf_operation_judges j)
 OR EXISTS(SELECT * FROM sc15_before_judges WHERE judge_code<>'JUDGE_CONTRATO_SKILL_LF' EXCEPT SELECT * FROM public.lf_operation_judges WHERE judge_code<>'JUDGE_CONTRATO_SKILL_LF')
 THEN RAISE EXCEPTION 'SC15_SCOPE_DRIFT'; END IF;
 RAISE NOTICE 'PASS SC15_ONLY_RESULT_VOCABULARY_CHANGED';
END $new$;
ROLLBACK;
SELECT 'SC15_PG17_ROLLBACK_PASS';
