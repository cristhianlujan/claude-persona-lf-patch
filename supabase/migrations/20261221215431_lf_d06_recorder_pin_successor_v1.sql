-- #6364 / #6365. Compare live definitions before any DDL. Train only.
BEGIN;
DO $pre$
DECLARE failures text[];
BEGIN
 SELECT array_agg('Rebase against the active definition of '||sig) INTO failures
 FROM (VALUES
  ('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)','cb92c201d2d47d1a5cd4408e06a560e4e461a47dc8ccd96f03bcdc31eedd5980'),
  ('public.lf_execution_stage_context_v1(text,text,text)','bec50d0f4c857c84b211b08b63f1be5dd693133002b48d3ab69c5964fd9d2a2c')
 ) f(sig,sha) WHERE encode(sha256(convert_to(pg_get_functiondef(to_regprocedure(sig)),'UTF8')),'hex') IS DISTINCT FROM sha;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION '%',failures; END IF;
END
$pre$;
-- Only one verified edge. Never replace the stored admission revision or grant effects.
CREATE FUNCTION private.lf_recorder_revision_matches_v1(p_id text,p_pin text,p_current text)
RETURNS boolean LANGUAGE plpgsql STABLE SET search_path TO pg_catalog AS $match$
BEGIN
 IF p_pin IS NULL OR p_current IS NULL THEN RETURN false; END IF;
 IF p_pin=p_current THEN RETURN true; END IF;
 IF p_pin<>'2b58f7941f55c00f5add27c8414b700e593c0d616426632abd133fb231407dd6' OR p_current<>'7d136e993cb6d74f0cb55cc42b8479bc964a2cd993dbda91471c37eea1fc4d69' THEN RETURN false; END IF;
 RETURN EXISTS (
   SELECT FROM public.lf_operation_execution e
   JOIN private.lf_execution_pins_v1 p ON p.execution_id=e.execution_id
   JOIN public.lf_qualification_receipts q ON q.subject_code=e.operation_code
     AND q.revision_sha256=p_current AND q.invalidated_at IS NULL AND q.qualified_at>p.pinned_at
   WHERE e.execution_id=p_id AND e.operation_code='EJECUCION_PERFIL_LF'
     AND e.status='IN_PROGRESS' AND e.manifest->'gate2_auto_materialized'='true'::jsonb
     AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
     AND p.pin_kind='OPERATION_REVISION' AND p.pin_key=e.operation_code AND p.pin_sha256=p_pin
     AND (private.lf_execution_pin_current_v1(p_id,'STEP_CONTRACT_SET')).pin_sha256=
       '61db2e0319feb9297d07db3f428f90b696e346a3a4f718662e19c2877d8fcce1'
     AND private.lf_d07_recorded_step_scope_v1(p_id) IS NOT NULL
     AND public.lf_qualification_current_v1('OPERATION',e.operation_code,p_current)
 );
END
$match$;
REVOKE ALL ON FUNCTION private.lf_recorder_revision_matches_v1(text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION private.lf_recorder_revision_matches_v1(text,text,text) TO service_role;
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
  v_enforce boolean:=false; v_policy jsonb; v_order jsonb; v_shadow_receipt jsonb; v_d07_recorded jsonb;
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
  if v_execution.status<>'IN_PROGRESS' and not (
    v_execution.operation_code='CREACION_PERFIL_LF' and p_expected_operation_code='CREACION_PERFIL_LF'
    and p_recorder_name='lf_record_creacion_perfil_step_v1' and p_step_id='report_output'
    and p_close_on_report_output is false and v_execution.status='CONTROLLED_READ_ONLY_PASS'
    and exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
      and e.step_id='close' and e.status='STEP_CLEAN_PASS')
  ) then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;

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

  if v_execution.operation_code='CREACION_PERFIL_LF' then
  select count(*) into v_judge_count from public.lf_creator_pinned_judges_v1(p_execution_id) where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  else
  select count(*) into v_judge_count from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  end if;
  if v_judge_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_NOT_EXACT','count',v_judge_count,'durable',false); end if;
  if v_execution.operation_code='CREACION_PERFIL_LF' then
  select * into v_judge from public.lf_creator_pinned_judges_v1(p_execution_id) where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;
  else
  select * into v_judge from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;
  end if;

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

  -- Scope is fixed at admission. Retries before the cut retain the preceding policy.
  if v_execution.operation_code='EJECUCION_PERFIL_LF'
     and v_execution.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
     and v_execution.manifest->'gate2_auto_materialized'='true'::jsonb then
    select allowed#>'{lifecycle,recorder}' into strict v_policy from public.lf_operation_contracts
     where operation_code=v_execution.operation_code and status in ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
       and jsonb_typeof(allowed->'lifecycle')='object' and contract_sha ~ '^[0-9a-f]{64}$';
    if (v_policy @> '{"mode":"ENFORCED","scope":"GATE2_OIDC"}'::jsonb
        and isfinite((v_policy->>'from')::timestamptz) and v_execution.created_at is not null) is not true then
      raise exception 'Restore the qualified GATE2/OIDC recorder policy and admission timestamp';
    end if;
    v_enforce:=v_execution.created_at>=(v_policy->>'from')::timestamptz
      or coalesce(v_policy#>>'{previous,target}'=v_execution.target_code
        and v_execution.created_at>=(v_policy#>>'{previous,from}')::timestamptz,false);
    if v_enforce and (private.lf_d07_recorded_step_scope_v1(p_execution_id) is null
      or not private.lf_recorder_revision_matches_v1(p_execution_id,
        (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256,
        public.lf_operation_revision_sha256_v1(v_execution.operation_code))) then
      raise exception 'Recover the same pinned D07 carrier and revision before recording this step';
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

  begin
    v_shadow_receipt:=public.lf_execution_transition_decide_v1(p_execution_id,p_step_id,
      case when v_existing_retryable then 'RETRY' else 'ENTER' end,
      jsonb_build_object('mode',case when v_enforce then 'ENFORCED' else 'SHADOW' end),jsonb_build_object('evidence_payload',p_evidence_payload) ||
      case when v_block_code is not null or cardinality(v_missing_pass_items)>0 then
        jsonb_build_object('recorder_failure',coalesce(v_block_code,'JUDGE_PASS_CONDITIONS_INCOMPLETE'))
      else '{}'::jsonb end,'{}'::jsonb);
  exception when others then
    if v_enforce then raise; end if; -- Observation cannot become a new execution gate. Do not present a missing
    -- receipt as PASS. Preserve a bounded diagnostic without payload or secrets.
    raise warning 'D06_A1_SHADOW_RECEIPT_UNAVAILABLE execution=% step=% sqlstate=%; action=RECONCILE_TRANSITION_RECEIPT_AND_REVALIDATE',p_execution_id,p_step_id,SQLSTATE;
  end;

  if v_enforce then
    if (v_shadow_receipt->>'receipt_sha256'=private.lf_sha256_jsonb_v1(v_shadow_receipt-'receipt_sha256')
       and v_shadow_receipt->>'execution_id'=p_execution_id and v_shadow_receipt->>'step_id'=p_step_id
       and v_shadow_receipt->>'event'=case when v_existing_retryable then 'RETRY' else 'ENTER' end
       and v_shadow_receipt @> '{"recorder_observation":{"mode":"ENFORCED","applied":true},"effect_authority":false}'::jsonb
       and v_shadow_receipt#>>'{recorder_observation,payload_sha256}'=private.lf_sha256_jsonb_v1(p_evidence_payload)
       and v_shadow_receipt#>>'{stage_context,harness,producer_binding,state}'='DECLARATION_VERIFIED'
       and v_shadow_receipt#>>'{stage_context,harness,step_contract_pin_match}'='true'
       and v_shadow_receipt#>>'{occurrence,execution_id}'=p_execution_id
       and v_shadow_receipt#>>'{occurrence,step_id}'=p_step_id
       and v_shadow_receipt#>>'{occurrence,authority_receipt_ref}' like 'github-oidc://'||v_execution.target_repo||'/actions/runs/%'
       and v_shadow_receipt#>>'{occurrence,request_sha256}' ~ '^[0-9a-f]{64}$'
       and v_shadow_receipt->>'decision' in ('ALLOW','ALLOW_WITH_UNDETERMINED','BLOCK','REPAIR')) is not true then
      raise exception 'Reconcile D06 identity, envelope, pins and OIDC on the same step';
    end if;
    if v_shadow_receipt->>'decision' in ('BLOCK','REPAIR') then
      v_block_code:=coalesce(v_block_code,v_shadow_receipt#>>'{codes,0}',v_contract.blocking_code,'STEP_BLOCKED');
      v_block_details:=coalesce(v_block_details,'{}'::jsonb)||jsonb_build_object(
        'd06_receipt',v_shadow_receipt->>'receipt_sha256','d06_codes',v_shadow_receipt->'codes',
        'd06_decision',v_shadow_receipt->>'decision');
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

  -- A3: observe the durable outcome, not a shadow denial on a clean step.
  begin
    if v_shadow_receipt->>'receipt_sha256' is not null then
      v_d07_recorded:=public.lf_d07_recorded_step_recovery_v1(p_execution_id,p_step_id,v_shadow_receipt->>'receipt_sha256');
    end if;
  exception when others then
    if v_enforce then raise; end if; raise warning 'D07_RECORDED_STEP_ORDER_UNAVAILABLE execution=% step=% sqlstate=%; action=RECONCILE_D06_AND_DURABLE_STEP',p_execution_id,p_step_id,SQLSTATE;
  end;

  if v_enforce and v_shadow_receipt->>'decision' in ('BLOCK','REPAIR') then
    v_order:=v_d07_recorded->'order';
    if (v_order->>'execution_id'=p_execution_id and v_order->>'step_id'=p_step_id
      and v_order->>'source_d06_receipt_sha256'=v_shadow_receipt->>'receipt_sha256'
      and v_order->>'state' in ('OFFERED','BLOCKED') and nullif(btrim(v_order->>'action'),'') is not null
      and v_order->>'deadline' is not null and isfinite((v_order->>'deadline')::timestamptz)
      and (v_order->>'state'='BLOCKED' or (v_order->>'deadline')::timestamptz>clock_timestamp())
      and v_order->'budget' ?& array['max_attempts','attempts_used','remaining']
      and v_order->'carrier'=private.lf_d07_recorded_step_scope_v1(p_execution_id)) is not true then
      raise exception 'Recover the same D07 order with its original deadline, carrier and budget';
    end if;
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

  return jsonb_build_object('outcome',case when v_derived_result=v_binding.clean_result_value then 'STEP_RECORDED' when v_derived_result=v_binding.return_result_value then 'RETURN_TO_ROUTER' else 'BLOCKED' end,'replay',false,'execution_id',p_execution_id,'operation_code',v_execution.operation_code,'step_id',p_step_id,'step_order',v_step.step_order,'execution_order',v_step.execution_order,'status',v_derived_result,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_derived_result,'next_gate',v_contract.next_if_pass,'resumed_from_blocked',v_existing_retryable,'prior_attempt_count',jsonb_array_length(v_attempt_history),'code',v_block_code)||case when v_d07_recorded is not null then jsonb_build_object('d07_step_recovery',v_d07_recorded) else '{}'::jsonb end;
end;
$function$;
CREATE OR REPLACE FUNCTION public.lf_execution_stage_context_v1(p_execution_id text, p_step_id text, p_event text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; contracts text[]; ev text; ctx jsonb; codes jsonb:='[]'::jsonb;
 pinned text; lc_state text; operation_pin text; contract_sha0 text; declarations jsonb;
 declaration jsonb; binding jsonb; producer_oid regprocedure; recorder_oid regprocedure;
 producer_ref0 text; recorder_ref0 text; reason0 text; provenance_count int;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR nullif(btrim(p_step_id),'') IS NULL THEN
  RETURN jsonb_build_object('schema_version','LF_OPERATION_STAGE_CONTEXT_V1','state','BLOCKED',
   'code',CASE WHEN NOT FOUND THEN 'EXECUTION_NOT_FOUND' ELSE 'STEP_ID_REQUIRED' END); END IF;
 IF p_event IS NOT NULL THEN
  SELECT event_code INTO ev FROM private.lf_harness_event_map_v1 WHERE harness_event=p_event;
  IF ev IS NULL THEN codes:=codes||'"LIFECYCLE_EVENT_UNMAPPED"'; END IF;
 END IF;
 SELECT coalesce(array_agg(c.contract_code ORDER BY c.contract_code),'{}') INTO contracts
 FROM public.lf_operation_contracts c
 WHERE c.operation_code=e.operation_code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
  AND jsonb_typeof(c.allowed->'lifecycle')='object' AND c.contract_sha ~ '^[0-9a-f]{64}$';
 lc_state := CASE cardinality(contracts) WHEN 0 THEN 'UNDECLARED' WHEN 1 THEN 'DECLARED' ELSE 'AMBIGUOUS' END;
 IF lc_state<>'DECLARED' THEN codes:=codes||to_jsonb('OPERATION_LIFECYCLE_CONTRACT_'||lc_state); END IF;
 ctx := private.lf_operation_stage_contract_readback_v1(jsonb_strip_nulls(jsonb_build_object(
  'schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT','operation_code',e.operation_code,
  'execution_id',p_execution_id,'step_id',p_step_id,
  'operation_contract_code',CASE WHEN lc_state='DECLARED' THEN contracts[1] END,'event_code',ev)));
 -- Same execution: the step contract read now must be the one pinned at admission.
 pinned := (private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).pin_payload->'steps'->>p_step_id;
 IF pinned IS NOT NULL AND ctx#>>'{stage,contract_sha256}' IS DISTINCT FROM pinned THEN
  codes:=codes||'"STEP_CONTRACT_DRIFT_FROM_PIN"'; END IF;
 -- A generic event type is not an exact action declaration. Resolve the
 -- registered producer and optional recorder from the SAME active contract.
 -- This verifies material identity only; it cannot certify an occurrence or grant effects.
 operation_pin:=(private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256;
 IF p_event IS NULL THEN reason0:='HARNESS_ACTION_NOT_REQUESTED';
 ELSIF lc_state<>'DECLARED' THEN reason0:='LIFECYCLE_CONTRACT_NOT_UNIQUE';
 ELSIF ev IS NULL OR ctx->>'state' IS DISTINCT FROM 'PRESENT' THEN reason0:='STAGE_CONTEXT_UNRESOLVED';
 ELSIF coalesce(operation_pin,'') !~ '^[0-9a-f]{64}$'
   OR NOT private.lf_recorder_revision_matches_v1(p_execution_id,operation_pin,ctx->>'operation_revision_sha256') THEN reason0:='OPERATION_REVISION_PIN_MISMATCH';
 ELSIF coalesce(pinned,'') !~ '^[0-9a-f]{64}$'
   OR pinned IS DISTINCT FROM ctx#>>'{stage,contract_sha256}' THEN reason0:='STEP_CONTRACT_PIN_MISMATCH';
 ELSE
   SELECT c.contract_sha,coalesce(jsonb_agg(x.value ORDER BY x.value::text)
     FILTER(WHERE x.value IS NOT NULL),'[]'::jsonb)
   INTO contract_sha0,declarations
   FROM public.lf_operation_contracts c
   LEFT JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(c.allowed#>'{lifecycle,events}')='array'
     THEN c.allowed#>'{lifecycle,events}' ELSE '[]'::jsonb END) x(value)
     ON x.value->>'step_id'=p_step_id AND x.value->>'event_code'=ev AND x.value->>'harness_action'=p_event
   WHERE c.operation_code=e.operation_code AND c.contract_code=contracts[1]
     AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
   GROUP BY c.contract_sha;
   IF coalesce(jsonb_array_length(declarations),0)<>1 THEN reason0:='EXACT_EVENT_ACTION_DECLARATION_NOT_UNIQUE';
   ELSE
     declaration:=declarations->0;
     IF declaration->>'step_contract_sha256' IS DISTINCT FROM pinned THEN reason0:='PRODUCER_STEP_PIN_MISMATCH';
     ELSIF ctx#>>'{event,state}' IS DISTINCT FROM 'PRESENT'
       OR declaration->>'event_contract_sha256' IS DISTINCT FROM ctx#>>'{event,contract_sha256}'
       THEN reason0:='PRODUCER_EVENT_CONTRACT_MISMATCH';
     ELSE
       SELECT count(*) INTO provenance_count FROM public.v_lf_event_contract_provenance_effective_v4 v
       WHERE v.event_type=ev AND v.contract_sha256=declaration->>'event_contract_sha256' AND v.provenance_valid
         AND v.contract_version::text=ctx#>>'{event,contract_version}';
       IF provenance_count<>1 THEN reason0:='EVENT_PROVENANCE_UNVERIFIED';
       ELSE
         producer_ref0:=declaration->>'producer_ref';
         recorder_ref0:=declaration->>'recorder_core_ref';
         -- Existing declarations may use the public schema's unqualified signature.
         -- Never resolve through a caller-controlled search_path or execute a registered name.
         BEGIN
           IF producer_ref0 ~ '^([a-z_][a-z0-9_]*\.)?[a-z_][a-z0-9_]*\([^;]*\)$' THEN
             producer_oid:=to_regprocedure(CASE WHEN split_part(producer_ref0,'(',1) LIKE '%.%'
               THEN producer_ref0 ELSE 'public.'||producer_ref0 END);
           END IF;
           IF recorder_ref0 ~ '^([a-z_][a-z0-9_]*\.)?[a-z_][a-z0-9_]*\([^;]*\)$' THEN
             recorder_oid:=to_regprocedure(CASE WHEN split_part(recorder_ref0,'(',1) LIKE '%.%'
               THEN recorder_ref0 ELSE 'public.'||recorder_ref0 END);
           END IF;
         EXCEPTION WHEN invalid_name OR invalid_text_representation OR undefined_function OR undefined_object OR syntax_error OR ambiguous_function THEN
           producer_oid:=NULL; recorder_oid:=NULL;
         END;
         IF producer_oid IS NULL OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=producer_oid AND p.prokind='f'
           AND encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex')=declaration->>'producer_definition_sha256')
         THEN reason0:='EVENT_PRODUCER_DEFINITION_UNVERIFIED';
         ELSIF (declaration ? 'recorder_core_ref' OR declaration ? 'recorder_core_definition_sha256')
           AND (recorder_oid IS NULL OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=recorder_oid AND p.prokind='f'
             AND encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex')=declaration->>'recorder_core_definition_sha256'))
         THEN reason0:='EVENT_RECORDER_DEFINITION_UNVERIFIED';
         END IF;
       END IF;
     END IF;
   END IF;
 END IF;
 binding:=jsonb_build_object('state',CASE WHEN reason0 IS NULL THEN 'DECLARATION_VERIFIED' ELSE 'UNDETERMINED' END,
   'reason',reason0,'operation_contract_sha256',contract_sha0,'operation_revision_sha256',operation_pin,
   'step_contract_sha256',pinned,'harness_action',p_event,'event_code',ev,
   'event_contract_sha256',ctx#>>'{event,contract_sha256}',
   'producer_ref',CASE WHEN reason0 IS NULL THEN producer_ref0 END,
   'producer_definition_sha256',CASE WHEN reason0 IS NULL THEN declaration->>'producer_definition_sha256' END,
   'recorder_core_ref',CASE WHEN reason0 IS NULL THEN recorder_ref0 END,
   'recorder_core_definition_sha256',CASE WHEN reason0 IS NULL THEN declaration->>'recorder_core_definition_sha256' END,
   'normative_outputs',CASE WHEN reason0 IS NULL THEN declaration->'normative_outputs' END,
   'occurrence_authority_verified',false,'writer_authority_verified',false,'effect_authority',false);
 RETURN ctx||jsonb_build_object('harness',jsonb_build_object('lifecycle_contract_state',lc_state,
  'lifecycle_contract_code',CASE WHEN lc_state='DECLARED' THEN contracts[1] END,
  'harness_event',p_event,'event_code',ev,'pinned_step_contract_sha256',pinned,
  'step_contract_pin_match',CASE WHEN pinned IS NULL THEN NULL ELSE ctx#>>'{stage,contract_sha256}'=pinned END,
  'codes',codes,'producer_binding',binding));
END $function$;
DO $profile$
DECLARE
 op constant text := 'EJECUCION_PERFIL_LF';
 code constant text := 'CONTRACT-EJECUCION-PERFIL-LF-v0.1';
 prior constant text := '2b58f7941f55c00f5add27c8414b700e593c0d616426632abd133fb231407dd6';
 fp constant text := '3963d71695dc053388b370c52027f610dd6cbee45e464183293ad6f09591aee0';
 producer constant text := 'public.lf_record_profile_execution_step_v1(text,text,text,jsonb,text)';
 core constant text := 'public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)';
 admission constant text := 'public.lf_profile_execution_begin_v1(text,text,text,text,text,text,text,jsonb)';
 prod_sha constant text := '477cd1220dc1e3fe53adca1c0ddc6ac8cef4df5b6c92f9f49a76122831b48273';
 core_sha constant text := '50d04165004ff1fb4c8301a8f59822ad64967f211dd4eb90dcf86b49af5dd656';
 admit_sha constant text := '22d3b14c59bf79b8e8a021425759334067d74d2788657abc7b21b70d6af3bc2e';
 evidence constant text := '8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde';
 registered constant text := '9b7d7e8799a0975ee90a04ccf0de27da92a12c18de551c71992cd519cdbcb0c9';
 train public.lf_operation_execution%ROWTYPE;
 c public.lf_operation_contracts%ROWTYPE;
 steps jsonb; events jsonb; item jsonb; ctx jsonb; material jsonb; result jsonb;
 open_id text; original_pins jsonb; old_sha constant text:='8084e3c0d55dbca6be70e9c84d854a6b19a2efee7f259761739d95bbbd2522a9';
 digest text; rev text; boot text; failures text[] := '{}';
BEGIN
 SELECT e.* INTO STRICT train FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
    AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
    AND e.target_code~'^[0-9]{14}_lf_d06_recorder_pin_successor_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
    AND e.manifest->>'head_sha' ~ '^[0-9a-f]{40}$';
  IF public.lf_router_downstream_authority_validate_v1(train.execution_id)->>'code'
      IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
   RAISE EXCEPTION 'PROFILE_LIFECYCLE_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution.';
 END IF;
 LOCK TABLE public.lf_operation_contracts IN SHARE ROW EXCLUSIVE MODE;
 SELECT * INTO STRICT c FROM public.lf_operation_contracts
 WHERE operation_code=op AND status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO');
 material:=to_jsonb(c)-ARRAY['contract_sha','created_at','updated_at','created_by_execution_id','updated_by_execution_id'];
 steps:=private.lf_step_contract_set_v1(op);
 IF c.contract_code<>code OR c.contract_sha IS DISTINCT FROM private.lf_sha256_jsonb_v1(material) OR c.allowed#>>'{lifecycle,recorder,mode}' IS DISTINCT FROM 'ENFORCED'
    OR private.lf_sha256_jsonb_v1(material) IS DISTINCT FROM '5c09cd5baadaf7ab1c000fae05ebd70bc283757ed22a2f829da364001d0a644d'
    OR private.lf_sha256_jsonb_v1(steps) IS DISTINCT FROM '61db2e0319feb9297d07db3f428f90b696e346a3a4f718662e19c2877d8fcce1'
    OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM prior
    OR public.lf_qualification_current_v1('OPERATION',op,prior) IS NOT TRUE
 THEN failures:=array_append(failures,'Rebase against the unique qualified contract and step pins'); END IF;
 IF EXISTS(SELECT FROM public.lf_operation_execution WHERE operation_code=op AND lease_expires_at>clock_timestamp() AND status='IN_PROGRESS')
 THEN failures:=array_append(failures,'Wait for active profile leases to finish'); END IF;
 IF public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM fp
    OR public.lf_test_suite_revision_sha256_v1('TS-PROFILE-OP-EXECUTION-V1') IS DISTINCT FROM 'a2113525ee8f5eb51c80b94a841b5dd638613c20a7d01dabafbda849de3eb0ee'
 THEN failures:=array_append(failures,'Requalify the current suite before changing the contract'); END IF;
 SELECT failures||ARRAY(SELECT 'Reaudit producer '||sig FROM
   (VALUES (producer,prod_sha),(core,core_sha),(admission,admit_sha)) f(sig,sha)
   WHERE encode(sha256(convert_to(pg_get_functiondef(to_regprocedure(sig)),'UTF8')),'hex') IS DISTINCT FROM sha)
 INTO failures;
 SELECT failures||ARRAY(SELECT 'Restore unique provenance for '||ev FROM
   (VALUES ('STEP_EVIDENCE',evidence),('EXECUTION_REGISTERED',registered)) v(ev,sha)
   WHERE (SELECT count(*) FROM public.v_lf_event_contract_provenance_effective_v4 p
     WHERE p.event_type=v.ev AND p.contract_sha256=v.sha AND p.contract_version=1 AND p.provenance_valid)<>1)
 INTO failures;
 IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
     WHERE oid='public.lf_d07_recorded_step_recovery_v1(text,text,text,text,text)'::regprocedure)
      IS DISTINCT FROM '3afb6d25238857220d5966368e94de7102fed0f95e632bf1caa67a04a1a110fd'
 THEN failures:=array_append(failures,'Reaudit the D07 same-step port'); END IF;
 IF EXISTS (SELECT FROM public.lf_operation_contracts x CROSS JOIN LATERAL
   jsonb_array_elements(x.allowed#>'{lifecycle,events}') t(v)
   WHERE x.operation_code<>op AND x.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
     AND v->>'recorder_core_definition_sha256' IN (old_sha,core_sha,'cb92c201d2d47d1a5cd4408e06a560e4e461a47dc8ccd96f03bcdc31eedd5980'))
 THEN failures:=array_append(failures,'Obtain authority for other current core bindings first'); END IF;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION '%',failures; END IF;
 original_pins:=(SELECT coalesce(jsonb_object_agg(e.execution_id,x.snapshot),'{}'::jsonb) FROM public.lf_operation_execution e
 CROSS JOIN LATERAL (SELECT jsonb_agg(to_jsonb(p) ORDER BY p.seq) snapshot FROM private.lf_execution_pins_v1 p
    WHERE p.execution_id=e.execution_id) x
 WHERE e.operation_code=op AND e.status='IN_PROGRESS'
   AND (private.lf_execution_pin_current_v1(e.execution_id,'OPERATION_REVISION')).pin_sha256=prior
   AND e.manifest->'gate2_auto_materialized'='true'::jsonb
   AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1');
 -- BEGIN REBIND
 digest:=core_sha;
 SELECT jsonb_agg(CASE WHEN v->>'recorder_core_ref'=core AND v->>'recorder_core_definition_sha256'=old_sha
    THEN jsonb_set(v,'{recorder_core_definition_sha256}',to_jsonb(digest)) ELSE v END ORDER BY i)
 INTO events FROM jsonb_array_elements(c.allowed#>'{lifecycle,events}') WITH ORDINALITY t(v,i);
 IF digest IS NULL OR digest=old_sha OR jsonb_array_length(events)<>41
   OR (SELECT count(*) FROM jsonb_array_elements(events) t(v) WHERE v->>'recorder_core_definition_sha256'=digest)<>40
 THEN RAISE EXCEPTION 'Reconcile all forty recorder bindings and preserve ADMIT'; END IF;
 c.allowed:=jsonb_set(c.allowed,'{lifecycle,events}',events);
 -- END REBIND
 digest:=private.lf_sha256_jsonb_v1(material||jsonb_build_object('allowed',c.allowed));
 UPDATE public.lf_operation_contracts SET allowed=c.allowed,contract_sha=digest,updated_by_execution_id=train.execution_id
 WHERE operation_code=op AND contract_code=code AND contract_sha=c.contract_sha;
 IF NOT FOUND THEN RAISE EXCEPTION 'Recheck the contract before retrying Train'; END IF;
 FOR item IN SELECT DISTINCT v- 'harness_action' FROM jsonb_array_elements(events) t(v) LOOP
   ctx:=private.lf_operation_stage_contract_readback_v1(jsonb_build_object(
     'schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT','request_ref',train.execution_id,'operation_code',op,
     'operation_contract_code',code,'step_id',item->>'step_id','event_code',item->>'event_code'));
   IF ctx->>'state' IS DISTINCT FROM 'PRESENT' OR ctx#>>'{event,state}' IS DISTINCT FROM 'PRESENT'
      OR ctx#>>'{stage,contract_sha256}' IS DISTINCT FROM item->>'step_contract_sha256'
      OR ctx#>>'{event,contract_sha256}' IS DISTINCT FROM item->>'event_contract_sha256'
   THEN failures:=array_append(failures,'Reconcile stage and event pins for '||(item->>'step_id')); END IF;
 END LOOP;
 rev:=public.lf_operation_revision_sha256_v1(op);
 IF rev IS DISTINCT FROM '7d136e993cb6d74f0cb55cc42b8479bc964a2cd993dbda91471c37eea1fc4d69' OR digest IS DISTINCT FROM '0ced76357efb1c2f1f48319cc9869b1d8b00d928a971e8b255f582a6c409efea' THEN
   failures:=array_append(failures,'Reconcile the exact successor hash and contract material');
 END IF;
 IF rev IS NULL OR rev=prior OR cardinality(failures)>0 THEN
   RAISE EXCEPTION 'Recheck revision and stage readbacks: %',failures; END IF;
 boot:='EXEC-D06-REPINS-TRAIN-'||(train.manifest->>'train_run_id');
 result:=public.lf_operation_requalification_bootstrap_v1(boot,op,'PROFILE_EXECUTION',
   encode(sha256(convert_to(boot||rev||fp||train.execution_id,'UTF8')),'hex'),boot,boot,train.manifest->>'head_sha');
 IF result->>'execution_id' IS DISTINCT FROM boot OR result->>'revision_sha256' IS DISTINCT FROM rev
    OR result->>'suite_set_fingerprint' IS DISTINCT FROM fp
    OR result->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED'
    OR NOT coalesce(result @> '{"qualification_current":true,"runtime_activation":false,"production_activation":false,"promotion_authorized":false,"router_activation_authorized":false}',false)
    OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT TRUE
    OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM rev
    OR NOT EXISTS(SELECT FROM public.lf_qualification_receipts q JOIN public.lf_test_suite_runs r ON r.suite_run_id=ANY(q.suite_run_ids)
      WHERE q.qualification_id=(result#>>'{qualification,qualification_id}')::uuid AND q.subject_code=op
      AND q.revision_sha256=rev AND q.created_by_execution_id=boot AND q.invalidated_at IS NULL
      AND r.execution_id=boot AND r.suite_code='TS-PROFILE-OP-EXECUTION-V1'
      AND r.status='PASSED' AND r.tests_total=15 AND r.tests_passed=15)
 THEN RAISE EXCEPTION 'Review the official qualification receipt and restore 15/15 before retrying'; END IF;

 IF original_pins IS DISTINCT FROM (SELECT coalesce(jsonb_object_agg(e.execution_id,x.snapshot),'{}'::jsonb) FROM public.lf_operation_execution e
 CROSS JOIN LATERAL (SELECT jsonb_agg(to_jsonb(p) ORDER BY p.seq) snapshot FROM private.lf_execution_pins_v1 p
    WHERE p.execution_id=e.execution_id) x
 WHERE e.operation_code=op AND e.status='IN_PROGRESS'
   AND (private.lf_execution_pin_current_v1(e.execution_id,'OPERATION_REVISION')).pin_sha256=prior
   AND e.manifest->'gate2_auto_materialized'='true'::jsonb
   AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1') THEN
   RAISE EXCEPTION 'Restore the exact open execution pins and retry on a stable cohort';
 END IF;
 FOR open_id IN SELECT jsonb_object_keys(original_pins) LOOP
   FOR item IN SELECT v FROM jsonb_array_elements(events) t(v) WHERE v->>'recorder_core_ref'=core LOOP
     ctx:=public.lf_execution_stage_context_v1(open_id,item->>'step_id',item->>'harness_action');
     IF ctx#>>'{harness,producer_binding,state}' IS DISTINCT FROM 'DECLARATION_VERIFIED'
       OR ctx#>>'{harness,producer_binding,recorder_core_definition_sha256}' IS DISTINCT FROM core_sha
       OR ctx#>>'{harness,step_contract_pin_match}' IS DISTINCT FROM 'true'
     THEN failures:=array_append(failures,concat_ws('/',open_id,item->>'step_id',item->>'harness_action',
         ctx#>>'{harness,producer_binding,reason}')); END IF;
   END LOOP;
 END LOOP;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION 'Reconcile open bindings: %',failures; END IF;
END
$profile$;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text; expected text;
 records jsonb := $lessons$[
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-D06-PIN",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "source_context": "Harness · GATE2 y recuperación del mismo paso · #6045",
    "pr": "#6364",
    "codigo": "HARNESS-RECORDER-PIN-001",
    "titulo": "Una redefinición del registrador dejó obsoletas 40 declaraciones de eventos",
    "patron": "EVENT_RECORDER_DEFINITION_UNVERIFIED",
    "descripcion": "La reanudación GATE2 de Producto devolvió PREPARE 502 y la transacción no persistió el rechazo del paso.",
    "causa_raiz": "La migración #6364 cambió el registrador sin renovar sus referencias en el contrato de ciclo de vida.",
    "prevencion": "todo PR que redefine una función pineada en un contrato actualiza el pin y recalifica en la misma migración",
    "validacion": "Comparar pg_get_functiondef con cada declaración, conservar los pines de admisión y comprobar el recibo de recalificación de la revisión sucesora.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6364",
    "evidencia": "Issue #6365, run 50905167726, PREPARE 502. SQLSTATE P0001 en el registrador. 40 de 40 eventos apuntaban a 8084e3c0 en lugar de cb92c201."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_d06_recorder_pin_successor_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   code0:=item->>'codigo';
   expected:='NEW_ERROR';
   PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
   -- El evento de la misma fuente prueba entrega previa, aun si otra
   -- recurrencia actualizó posteriormente source_ref en la ficha.
   IF NOT EXISTS (SELECT 1 FROM public.lf_eventos ev
     WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0
       AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
       AND ev.payload->>'source_ref'=item->>'source_ref') THEN
     receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item,tr);
     IF receipt->>'classification' IS DISTINCT FROM expected
        OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0
        OR receipt#>>'{readback,source_ref}' IS DISTINCT FROM item->>'source_ref'
        OR receipt->>'event_id' IS NULL
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_WRITER_REJECTED:%',code0
       USING HINT='Reconciliar la ocurrencia con el recibo del escritor antes de reintentar.'; END IF;
   END IF;
   IF (SELECT count(*) FROM public.lf_error_knowledge k
       JOIN public.lf_eventos ev ON ev.entidad_codigo=k.codigo AND ev.entidad_tipo='LF_PIPELINE_EKB'
       WHERE k.codigo=code0 AND upper(k.estado) IN ('ACTIVO','ACTIVE')
         AND strpos(k.evidencia,item->>'evidencia')>0
         AND ev.payload->>'classification'=expected
         AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
         AND ev.payload->>'source_ref'=item->>'source_ref'
         AND ev.payload->>'acceptance_declared'='false')<>1
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
