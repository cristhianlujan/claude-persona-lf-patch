-- Enforce descriptor reconciliation before existing Profile Updater close/report, including replay.
BEGIN;
DO $guard$
DECLARE
 d text:=pg_get_functiondef('public.lf_record_profile_operation_step_v1(text,text,text,jsonb,text)'::regprocedure);
 n integer;
 actor text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,actor FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_profile_update_descriptor_close_guard_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(actor)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN RAISE EXCEPTION 'PROFILE_DESCRIPTOR_CLOSE_TRAIN_REQUIRED'; END IF;
 IF md5(d) IS DISTINCT FROM 'd0fe0c2f87cd0fee437b167c12dcf001' THEN RAISE EXCEPTION 'PROFILE_DESCRIPTOR_CLOSE_PREIMAGE_DRIFT'; END IF;
 EXECUTE $new_recorder$
CREATE OR REPLACE FUNCTION public.lf_record_profile_operation_step_v1(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_execution public.lf_operation_execution%rowtype;
  v_step public.lf_operation_steps%rowtype;
  v_contract public.lf_operation_step_contracts%rowtype;
  v_binding public.lf_operation_step_judge_bindings%rowtype;
  v_existing public.lf_operation_execution_steps%rowtype;
  v_key text;
  v_missing_keys text[] := array[]::text[];
  v_prior_missing integer := 0;
  v_prior_bad integer := 0;
  v_required_not_clean integer := 0;
  v_blocking_codes jsonb := '[]'::jsonb;
  v_payload jsonb;
  v_attempt_history jsonb := '[]'::jsonb;
  v_existing_retryable boolean := false;
  v_block_code text;
  v_block_details jsonb := '{}'::jsonb;
  v_snapshot_steps jsonb;
  v_snapshot_applies boolean := false;
  v_trust jsonb;
  v_route_resolution jsonb;
  v_has_evolved_route boolean := false;
  v_descriptor_asset_meta jsonb;
  v_descriptor_asset_raw jsonb;
  v_descriptor_expected text;
begin
  if p_execution_id is null or btrim(p_execution_id) = '' or p_step_id is null or btrim(p_step_id) = '' then return jsonb_build_object('outcome','BLOCKED','code','STEP_IDENTITY_MISSING','durable',false); end if;
  if p_step_id = 'init_execution' then return jsonb_build_object('outcome','BLOCKED','code','INIT_STEP_IMMUTABLE','durable',false); end if;
  if p_evidence_payload is null or jsonb_typeof(p_evidence_payload) <> 'object' then return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_PAYLOAD_INVALID','durable',false); end if;
  select * into v_execution from public.lf_operation_execution where execution_id = p_execution_id for update;
  if not found or v_execution.target_type <> 'PERFIL' or v_execution.operation_code not in ('CREACION_PERFIL_LF','ACTUALIZACION_PERFIL_LF') then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_IDENTITY_INVALID','durable',false); end if;
  if v_execution.status <> 'IN_PROGRESS' then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;

  -- Resolve immutable PASS_POLICY requirements from execution, not today's catalog.
  -- Absent snapshots retain the original current-catalog enforcement.
  v_snapshot_steps:=v_execution.manifest#>'{operation_policy_snapshots,PASS_POLICY,policy_payload,required_steps}';
  IF v_snapshot_steps IS NOT NULL THEN
    IF jsonb_typeof(v_snapshot_steps)<>'array'
       OR jsonb_array_length(v_snapshot_steps)=0
       OR EXISTS (SELECT 1 FROM jsonb_array_elements(v_snapshot_steps) x WHERE jsonb_typeof(x.value)<>'string')
       OR (SELECT count(*) FROM jsonb_array_elements_text(v_snapshot_steps))
          <> (SELECT count(DISTINCT value) FROM jsonb_array_elements_text(v_snapshot_steps) t(value))
       OR EXISTS (
          SELECT 1 FROM jsonb_array_elements_text(v_snapshot_steps) t(value)
          WHERE nullif(btrim(t.value),'') IS NULL
             OR NOT EXISTS (
                SELECT 1 FROM public.lf_operation_steps st
                WHERE st.operation_code=v_execution.operation_code
                  AND st.step_id=t.value AND st.required AND st.active
             )
       ) THEN
      RETURN jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID','durable',false);
    END IF;
    v_snapshot_applies:=true;
  END IF;

  -- PE10_C6: no effect on historical v0.1 executions. Route authority is
  -- the immutable policy snapshot attached to THIS execution.
  v_has_evolved_route := v_execution.operation_code='ACTUALIZACION_PERFIL_LF'
    and v_execution.manifest#>'{operation_policy_snapshots,PASS_POLICY,policy_payload,required_steps_by_outcome}' IS NOT NULL;
  IF v_has_evolved_route THEN
    v_route_resolution := public.lf_profile_update_effective_route_v1(p_execution_id);
    IF v_route_resolution->>'outcome' NOT IN ('AWAITING_EVOLUTION_DECISION','UPDATE','NO_CHANGE')
      OR coalesce(jsonb_typeof(v_route_resolution->'effective_steps'),'')<>'array'
      OR jsonb_array_length(v_route_resolution->'effective_steps')=0
    THEN RETURN jsonb_build_object('outcome','BLOCKED','code','PROFILE_UPDATE_EVOLUTION_ROUTE_UNRESOLVED','durable',false,'route',v_route_resolution); END IF;
    v_snapshot_steps := v_route_resolution->'effective_steps';
    v_snapshot_applies := true;
    IF NOT (v_snapshot_steps ? p_step_id) THEN
      RETURN jsonb_build_object('outcome','BLOCKED','code','PROFILE_UPDATE_STEP_NOT_ON_FROZEN_ROUTE','durable',false,'step_id',p_step_id);
    END IF;
  END IF;

  -- Source UPDATE terminality is verified by the server, including clean replay.
  -- No new step, no global catalog gate and no runtime promotion.
  IF v_has_evolved_route AND v_route_resolution->>'outcome'='UPDATE'
     AND v_snapshot_steps ? 'post_merge_reconcile'
     AND p_step_id IN ('close','report_output') THEN
    SELECT a.metadata, a.raw_payload INTO v_descriptor_asset_meta,v_descriptor_asset_raw
    FROM public.lf_activos a WHERE a.codigo_activo=v_execution.target_code
      AND a.tipo_activo='PERFIL' AND a.archived_at IS NULL FOR SHARE;
    IF NOT FOUND THEN
      RETURN jsonb_build_object('outcome','BLOCKED','code','PROFILE_UPDATE_DESCRIPTOR_ASSET_MISSING','durable',false,'retryable',true);
    END IF;
    IF nullif(v_descriptor_asset_meta->>'canonical_profile_key','') IS NOT NULL THEN
      SELECT es.evidence_payload->>'entrypoint_sha' INTO v_descriptor_expected
      FROM public.lf_operation_execution_steps es
      JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=v_execution.operation_code
       AND b.step_id=es.step_id AND b.status='ACTIVE_ENFORCEMENT' AND b.clean_result_value=es.status
      WHERE es.execution_id=p_execution_id AND es.step_id='post_merge_reconcile';
      IF coalesce(v_descriptor_expected,'') !~ '^[0-9a-f]{40}
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_NOT_ACTIVE','durable',false); end if;
  select * into v_contract from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and status=case when v_execution.operation_code='ACTUALIZACION_PERFIL_LF' then 'ACTIVE_ENFORCEMENT' else 'ACTIVE' end;
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_CONTRACT_MISSING','durable',false); end if;
  select * into v_binding from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and status='ACTIVE_ENFORCEMENT';
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_BINDING_MISSING','durable',false); end if;
  select * into v_existing from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id=p_step_id;
  if found then
    if v_existing.status=v_binding.clean_result_value and v_existing.evidence_ref=p_evidence_ref and v_existing.evidence_payload @> p_evidence_payload then
      if v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='report_output' then
        select count(*) into v_required_not_clean
        from public.lf_operation_steps s
        left join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_id=s.step_id
        left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_id=s.step_id and b.status='ACTIVE_ENFORCEMENT'
        where s.operation_code=v_execution.operation_code and s.required is true and s.active is true and (not v_snapshot_applies or exists (select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id) where frozen.step_id=s.step_id))
          and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);
        if v_required_not_clean>0 then return jsonb_build_object('outcome','BLOCKED','code','PROFILE_UPDATE_COMPLETION_NOT_CLEAN','required_not_clean',v_required_not_clean,'durable',false); end if;
        update public.lf_operation_execution
        set status='COMPLETED',
            completed_at=coalesce(completed_at,now()),
            manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('operation_closed',true,'next_gate',coalesce(p_evidence_payload->'next_gate',manifest->'next_gate')),
            updated_by_execution_id=p_actor_execution_id,
            updated_at=now()
        where execution_id=p_execution_id and status='IN_PROGRESS';
      end if;
      return jsonb_build_object('outcome','STEP_RECORDED','replay',true,'step_id',p_step_id,'status',v_existing.status,'execution_status',case when v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='report_output' then 'COMPLETED' else v_execution.status end);
    end if;
    if v_existing.status in (v_binding.blocked_result_value,v_binding.return_result_value) then v_existing_retryable:=true; if jsonb_typeof(v_existing.evidence_payload->'attempt_history')='array' then v_attempt_history:=v_existing.evidence_payload->'attempt_history'; end if; else return jsonb_build_object('outcome','BLOCKED','code','STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE','status',v_existing.status,'durable',true); end if;
  end if;
  select count(*) into v_prior_missing from public.lf_operation_steps s where s.operation_code=v_execution.operation_code and s.required is true and s.active is true and (not v_snapshot_applies or exists (select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id) where frozen.step_id=s.step_id)) and coalesce(s.execution_order,0)<coalesce(v_step.execution_order,0) and not exists(select 1 from public.lf_operation_execution_steps es where es.execution_id=p_execution_id and es.step_id=s.step_id);
  select count(*) into v_prior_bad from public.lf_operation_steps s join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_id=s.step_id left join public.lf_operation_step_judge_bindings pb on pb.operation_code=s.operation_code and pb.step_id=s.step_id and pb.status='ACTIVE_ENFORCEMENT' where s.operation_code=v_execution.operation_code and s.required is true and s.active is true and (not v_snapshot_applies or exists (select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id) where frozen.step_id=s.step_id)) and coalesce(s.execution_order,0)<coalesce(v_step.execution_order,0) and (pb.clean_result_value is null or es.status<>pb.clean_result_value);
  if v_prior_missing>0 or v_prior_bad>0 then v_block_code:='PRIOR_REQUIRED_STEP_NOT_CLEAN'; v_block_details:=jsonb_build_object('prior_missing',v_prior_missing,'prior_bad',v_prior_bad); end if;
  if v_block_code is null then for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop if not (p_evidence_payload ? v_key) or p_evidence_payload->v_key is null or p_evidence_payload->v_key='null'::jsonb or (jsonb_typeof(p_evidence_payload->v_key)='string' and btrim(p_evidence_payload->>v_key)='') then v_missing_keys:=array_append(v_missing_keys,v_key); end if; end loop; if cardinality(v_missing_keys)>0 then v_block_code:='REQUIRED_EVIDENCE_MISSING'; v_block_details:=jsonb_build_object('missing_keys',to_jsonb(v_missing_keys)); end if; end if;
  if v_block_code is null and p_evidence_payload ? 'blocking_codes' then if jsonb_typeof(p_evidence_payload->'blocking_codes')<>'array' then v_block_code:='BLOCKING_CODES_INVALID'; else v_blocking_codes:=p_evidence_payload->'blocking_codes'; if jsonb_array_length(v_blocking_codes)>0 then v_block_code:=coalesce(v_contract.blocking_code,'STEP_BLOCKED'); v_block_details:=jsonb_build_object('caller_blocking_codes',v_blocking_codes); end if; end if; end if;
  if v_block_code is null and v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='pre_write_execution_binding_gate' then
    v_trust:=p_evidence_payload->'server_trust_context';
    if coalesce(p_evidence_payload->'server_trust_context_valid','false'::jsonb) <> 'true'::jsonb or p_evidence_payload->>'server_trust_context_source'<>'run-creacion-perfil-lf' or jsonb_typeof(v_trust)<>'object' or v_trust->>'resolver'<>'GITHUB_PUBLIC_API_EXACT_REF_V1' or v_trust->>'repository'<>coalesce(v_execution.target_repo,'') or v_trust->>'ref'<>'main' or v_trust->>'target_path'<>coalesce(v_execution.target_path,'') or v_trust->>'bound_revision'<>p_evidence_payload->>'bound_revision' or v_trust->>'continuity_state' not in ('CURRENT_BOUND','STALE_REBOUND_CURRENT') or (v_trust->>'revision_sha') !~ '^[0-9a-f]{40}$' or (v_trust->>'target_blob_sha') !~ '^[0-9a-f]{40}$' or (v_trust->>'baseline_revision') !~ '^[0-9a-f]{40}$' then v_block_code:='PROFILE_UPDATE_SERVER_TRUST_CONTEXT_NOT_MATERIALIZED'; v_block_details:=jsonb_build_object('reason','Validated server-derived trust context required'); end if;
  end if;
  IF v_block_code IS NULL AND v_has_evolved_route
    AND p_step_id IN ('method_selection','evolution_decision') THEN
    v_block_code := public.lf_profile_update_evolution_step_guard_v1(
      p_execution_id,p_step_id,p_evidence_payload);
    IF v_block_code IS NOT NULL THEN
      v_block_details:=jsonb_build_object('reason','Verified evolution step evidence required; caller assertions alone do not grant authority');
    END IF;
  END IF;
  if v_block_code is null and v_execution.operation_code='ACTUALIZACION_PERFIL_LF' then
    v_block_code:=public.lf_profile_update_substantive_block_v1(p_execution_id,p_step_id,p_evidence_payload,v_execution.manifest);
    if v_block_code is not null then v_block_details:=jsonb_build_object('reason','Substantive Profile update/graduation evidence did not satisfy fail-closed contract','graduation_contract',v_execution.manifest->>'graduation_contract'); end if;
  end if;
  if v_block_code is not null then
    v_payload:=p_evidence_payload; for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop if not (v_payload ? v_key) then v_payload:=v_payload||jsonb_build_object(v_key,null); end if; end loop;
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','BLOCKED','code',v_block_code,'evidence_ref',p_evidence_ref,'details',v_block_details));
    v_payload:=v_payload||jsonb_build_object('step_result',v_binding.blocked_result_value,'blocking_findings',jsonb_build_array(v_block_code),'blocking_codes',jsonb_build_array(v_block_code),'return_to_worker_reasons','[]'::jsonb,'assertions_checked',coalesce(v_payload->'assertions_checked','[]'::jsonb),'hard_fails_checked',coalesce(v_payload->'hard_fails_checked','[]'::jsonb),'blocked_by_recorder',true,'blocked_reason_code',v_block_code,'blocked_details',v_block_details,'attempt_history',v_attempt_history,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_binding.blocked_result_value,'recorded_by_rpc','lf_record_profile_operation_step_v1');
    if v_existing_retryable then update public.lf_operation_execution_steps set status=v_binding.blocked_result_value,evidence_ref=p_evidence_ref,evidence_payload=v_payload,notes='Blocked attempt persisted transactionally; retry remains allowed on same row.' where execution_id=p_execution_id and step_id=p_step_id; else insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id) values(p_execution_id,v_step.step_order,p_step_id,v_binding.blocked_result_value,p_evidence_ref,v_payload,'Blocked attempt persisted transactionally by common governed Profile operation recorder.',p_actor_execution_id); end if;
    return jsonb_build_object('outcome','BLOCKED','code',v_block_code,'durable',true,'execution_id',p_execution_id,'operation_code',v_execution.operation_code,'step_id',p_step_id,'status',v_binding.blocked_result_value,'retryable',true,'attempt_count',jsonb_array_length(v_attempt_history))||v_block_details;
  end if;
  v_payload:=p_evidence_payload||jsonb_build_object('step_result',v_binding.clean_result_value,'blocking_codes','[]'::jsonb,'blocking_findings','[]'::jsonb,'return_to_worker_reasons','[]'::jsonb,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_binding.clean_result_value,'recorded_by_rpc','lf_record_profile_operation_step_v1','attempt_history',v_attempt_history);
  if v_existing_retryable then update public.lf_operation_execution_steps set status=v_binding.clean_result_value,evidence_ref=p_evidence_ref,evidence_payload=v_payload,notes='Clean retry accepted transactionally; prior blocked attempts preserved in attempt_history.' where execution_id=p_execution_id and step_id=p_step_id; else insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id) values(p_execution_id,v_step.step_order,p_step_id,v_binding.clean_result_value,p_evidence_ref,v_payload,'Recorded transactionally by common governed Profile operation recorder.',p_actor_execution_id); end if;
  if v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='report_output' then
    select count(*) into v_required_not_clean
    from public.lf_operation_steps s
    left join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_id=s.step_id
    left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_id=s.step_id and b.status='ACTIVE_ENFORCEMENT'
    where s.operation_code=v_execution.operation_code and s.required is true and s.active is true and (not v_snapshot_applies or exists (select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id) where frozen.step_id=s.step_id))
      and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);
    if v_required_not_clean>0 then raise exception 'PROFILE_UPDATE_COMPLETION_NOT_CLEAN execution=% required_not_clean=%',p_execution_id,v_required_not_clean; end if;
    update public.lf_operation_execution
    set status='COMPLETED',
        completed_at=coalesce(completed_at,now()),
        manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('operation_closed',true,'next_gate',coalesce(p_evidence_payload->'next_gate',manifest->'next_gate')),
        updated_by_execution_id=p_actor_execution_id,
        updated_at=now()
    where execution_id=p_execution_id and status='IN_PROGRESS';
  end if;
  return jsonb_build_object('outcome','STEP_RECORDED','replay',false,'execution_id',p_execution_id,'operation_code',v_execution.operation_code,'step_id',p_step_id,'step_order',v_step.step_order,'execution_order',v_step.execution_order,'status',v_binding.clean_result_value,'execution_status',case when v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='report_output' then 'COMPLETED' else v_execution.status end,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_binding.clean_result_value,'next_gate',v_contract.next_if_pass,'resumed_from_blocked',v_existing_retryable,'prior_attempt_count',jsonb_array_length(v_attempt_history));
end;
$function$

         OR v_descriptor_asset_meta->>'entrypoint_sha' IS DISTINCT FROM v_descriptor_expected
         OR v_descriptor_asset_raw->>'skill_sha' IS DISTINCT FROM v_descriptor_expected
         OR v_descriptor_asset_meta->>'last_update_execution_id' IS DISTINCT FROM p_execution_id THEN
        RETURN jsonb_build_object('outcome','BLOCKED','code','PROFILE_UPDATE_DESCRIPTOR_SOURCE_NOT_RECONCILED','durable',false,'retryable',true,'next_action','RECONCILE_EXACT_CURRENT_SOURCE');
      END IF;
      PERFORM 1 FROM public.lf_profile_selection_registry_v1 r
      WHERE r.profile_code=v_execution.target_code
        AND r.canonical_profile_key=v_descriptor_asset_meta->>'canonical_profile_key'
        AND r.descriptor_status='CURRENT' AND r.source_kind='GITHUB_SKILL'
        AND r.source_revision=v_descriptor_expected
        AND split_part(r.source_ref,'@',1)='github://'||v_execution.target_repo
        AND split_part(split_part(r.source_ref,'@',2),'/',1) ~ '^[0-9a-f]{40}
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_NOT_ACTIVE','durable',false); end if;
  select * into v_contract from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and status=case when v_execution.operation_code='ACTUALIZACION_PERFIL_LF' then 'ACTIVE_ENFORCEMENT' else 'ACTIVE' end;
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_CONTRACT_MISSING','durable',false); end if;
  select * into v_binding from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and status='ACTIVE_ENFORCEMENT';
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_BINDING_MISSING','durable',false); end if;
  select * into v_existing from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id=p_step_id;
  if found then
    if v_existing.status=v_binding.clean_result_value and v_existing.evidence_ref=p_evidence_ref and v_existing.evidence_payload @> p_evidence_payload then
      if v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='report_output' then
        select count(*) into v_required_not_clean
        from public.lf_operation_steps s
        left join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_id=s.step_id
        left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_id=s.step_id and b.status='ACTIVE_ENFORCEMENT'
        where s.operation_code=v_execution.operation_code and s.required is true and s.active is true and (not v_snapshot_applies or exists (select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id) where frozen.step_id=s.step_id))
          and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);
        if v_required_not_clean>0 then return jsonb_build_object('outcome','BLOCKED','code','PROFILE_UPDATE_COMPLETION_NOT_CLEAN','required_not_clean',v_required_not_clean,'durable',false); end if;
        update public.lf_operation_execution
        set status='COMPLETED',
            completed_at=coalesce(completed_at,now()),
            manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('operation_closed',true,'next_gate',coalesce(p_evidence_payload->'next_gate',manifest->'next_gate')),
            updated_by_execution_id=p_actor_execution_id,
            updated_at=now()
        where execution_id=p_execution_id and status='IN_PROGRESS';
      end if;
      return jsonb_build_object('outcome','STEP_RECORDED','replay',true,'step_id',p_step_id,'status',v_existing.status,'execution_status',case when v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='report_output' then 'COMPLETED' else v_execution.status end);
    end if;
    if v_existing.status in (v_binding.blocked_result_value,v_binding.return_result_value) then v_existing_retryable:=true; if jsonb_typeof(v_existing.evidence_payload->'attempt_history')='array' then v_attempt_history:=v_existing.evidence_payload->'attempt_history'; end if; else return jsonb_build_object('outcome','BLOCKED','code','STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE','status',v_existing.status,'durable',true); end if;
  end if;
  select count(*) into v_prior_missing from public.lf_operation_steps s where s.operation_code=v_execution.operation_code and s.required is true and s.active is true and (not v_snapshot_applies or exists (select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id) where frozen.step_id=s.step_id)) and coalesce(s.execution_order,0)<coalesce(v_step.execution_order,0) and not exists(select 1 from public.lf_operation_execution_steps es where es.execution_id=p_execution_id and es.step_id=s.step_id);
  select count(*) into v_prior_bad from public.lf_operation_steps s join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_id=s.step_id left join public.lf_operation_step_judge_bindings pb on pb.operation_code=s.operation_code and pb.step_id=s.step_id and pb.status='ACTIVE_ENFORCEMENT' where s.operation_code=v_execution.operation_code and s.required is true and s.active is true and (not v_snapshot_applies or exists (select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id) where frozen.step_id=s.step_id)) and coalesce(s.execution_order,0)<coalesce(v_step.execution_order,0) and (pb.clean_result_value is null or es.status<>pb.clean_result_value);
  if v_prior_missing>0 or v_prior_bad>0 then v_block_code:='PRIOR_REQUIRED_STEP_NOT_CLEAN'; v_block_details:=jsonb_build_object('prior_missing',v_prior_missing,'prior_bad',v_prior_bad); end if;
  if v_block_code is null then for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop if not (p_evidence_payload ? v_key) or p_evidence_payload->v_key is null or p_evidence_payload->v_key='null'::jsonb or (jsonb_typeof(p_evidence_payload->v_key)='string' and btrim(p_evidence_payload->>v_key)='') then v_missing_keys:=array_append(v_missing_keys,v_key); end if; end loop; if cardinality(v_missing_keys)>0 then v_block_code:='REQUIRED_EVIDENCE_MISSING'; v_block_details:=jsonb_build_object('missing_keys',to_jsonb(v_missing_keys)); end if; end if;
  if v_block_code is null and p_evidence_payload ? 'blocking_codes' then if jsonb_typeof(p_evidence_payload->'blocking_codes')<>'array' then v_block_code:='BLOCKING_CODES_INVALID'; else v_blocking_codes:=p_evidence_payload->'blocking_codes'; if jsonb_array_length(v_blocking_codes)>0 then v_block_code:=coalesce(v_contract.blocking_code,'STEP_BLOCKED'); v_block_details:=jsonb_build_object('caller_blocking_codes',v_blocking_codes); end if; end if; end if;
  if v_block_code is null and v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='pre_write_execution_binding_gate' then
    v_trust:=p_evidence_payload->'server_trust_context';
    if coalesce(p_evidence_payload->'server_trust_context_valid','false'::jsonb) <> 'true'::jsonb or p_evidence_payload->>'server_trust_context_source'<>'run-creacion-perfil-lf' or jsonb_typeof(v_trust)<>'object' or v_trust->>'resolver'<>'GITHUB_PUBLIC_API_EXACT_REF_V1' or v_trust->>'repository'<>coalesce(v_execution.target_repo,'') or v_trust->>'ref'<>'main' or v_trust->>'target_path'<>coalesce(v_execution.target_path,'') or v_trust->>'bound_revision'<>p_evidence_payload->>'bound_revision' or v_trust->>'continuity_state' not in ('CURRENT_BOUND','STALE_REBOUND_CURRENT') or (v_trust->>'revision_sha') !~ '^[0-9a-f]{40}$' or (v_trust->>'target_blob_sha') !~ '^[0-9a-f]{40}$' or (v_trust->>'baseline_revision') !~ '^[0-9a-f]{40}$' then v_block_code:='PROFILE_UPDATE_SERVER_TRUST_CONTEXT_NOT_MATERIALIZED'; v_block_details:=jsonb_build_object('reason','Validated server-derived trust context required'); end if;
  end if;
  IF v_block_code IS NULL AND v_has_evolved_route
    AND p_step_id IN ('method_selection','evolution_decision') THEN
    v_block_code := public.lf_profile_update_evolution_step_guard_v1(
      p_execution_id,p_step_id,p_evidence_payload);
    IF v_block_code IS NOT NULL THEN
      v_block_details:=jsonb_build_object('reason','Verified evolution step evidence required; caller assertions alone do not grant authority');
    END IF;
  END IF;
  if v_block_code is null and v_execution.operation_code='ACTUALIZACION_PERFIL_LF' then
    v_block_code:=public.lf_profile_update_substantive_block_v1(p_execution_id,p_step_id,p_evidence_payload,v_execution.manifest);
    if v_block_code is not null then v_block_details:=jsonb_build_object('reason','Substantive Profile update/graduation evidence did not satisfy fail-closed contract','graduation_contract',v_execution.manifest->>'graduation_contract'); end if;
  end if;
  if v_block_code is not null then
    v_payload:=p_evidence_payload; for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop if not (v_payload ? v_key) then v_payload:=v_payload||jsonb_build_object(v_key,null); end if; end loop;
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','BLOCKED','code',v_block_code,'evidence_ref',p_evidence_ref,'details',v_block_details));
    v_payload:=v_payload||jsonb_build_object('step_result',v_binding.blocked_result_value,'blocking_findings',jsonb_build_array(v_block_code),'blocking_codes',jsonb_build_array(v_block_code),'return_to_worker_reasons','[]'::jsonb,'assertions_checked',coalesce(v_payload->'assertions_checked','[]'::jsonb),'hard_fails_checked',coalesce(v_payload->'hard_fails_checked','[]'::jsonb),'blocked_by_recorder',true,'blocked_reason_code',v_block_code,'blocked_details',v_block_details,'attempt_history',v_attempt_history,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_binding.blocked_result_value,'recorded_by_rpc','lf_record_profile_operation_step_v1');
    if v_existing_retryable then update public.lf_operation_execution_steps set status=v_binding.blocked_result_value,evidence_ref=p_evidence_ref,evidence_payload=v_payload,notes='Blocked attempt persisted transactionally; retry remains allowed on same row.' where execution_id=p_execution_id and step_id=p_step_id; else insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id) values(p_execution_id,v_step.step_order,p_step_id,v_binding.blocked_result_value,p_evidence_ref,v_payload,'Blocked attempt persisted transactionally by common governed Profile operation recorder.',p_actor_execution_id); end if;
    return jsonb_build_object('outcome','BLOCKED','code',v_block_code,'durable',true,'execution_id',p_execution_id,'operation_code',v_execution.operation_code,'step_id',p_step_id,'status',v_binding.blocked_result_value,'retryable',true,'attempt_count',jsonb_array_length(v_attempt_history))||v_block_details;
  end if;
  v_payload:=p_evidence_payload||jsonb_build_object('step_result',v_binding.clean_result_value,'blocking_codes','[]'::jsonb,'blocking_findings','[]'::jsonb,'return_to_worker_reasons','[]'::jsonb,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_binding.clean_result_value,'recorded_by_rpc','lf_record_profile_operation_step_v1','attempt_history',v_attempt_history);
  if v_existing_retryable then update public.lf_operation_execution_steps set status=v_binding.clean_result_value,evidence_ref=p_evidence_ref,evidence_payload=v_payload,notes='Clean retry accepted transactionally; prior blocked attempts preserved in attempt_history.' where execution_id=p_execution_id and step_id=p_step_id; else insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id) values(p_execution_id,v_step.step_order,p_step_id,v_binding.clean_result_value,p_evidence_ref,v_payload,'Recorded transactionally by common governed Profile operation recorder.',p_actor_execution_id); end if;
  if v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='report_output' then
    select count(*) into v_required_not_clean
    from public.lf_operation_steps s
    left join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_id=s.step_id
    left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_id=s.step_id and b.status='ACTIVE_ENFORCEMENT'
    where s.operation_code=v_execution.operation_code and s.required is true and s.active is true and (not v_snapshot_applies or exists (select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id) where frozen.step_id=s.step_id))
      and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);
    if v_required_not_clean>0 then raise exception 'PROFILE_UPDATE_COMPLETION_NOT_CLEAN execution=% required_not_clean=%',p_execution_id,v_required_not_clean; end if;
    update public.lf_operation_execution
    set status='COMPLETED',
        completed_at=coalesce(completed_at,now()),
        manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('operation_closed',true,'next_gate',coalesce(p_evidence_payload->'next_gate',manifest->'next_gate')),
        updated_by_execution_id=p_actor_execution_id,
        updated_at=now()
    where execution_id=p_execution_id and status='IN_PROGRESS';
  end if;
  return jsonb_build_object('outcome','STEP_RECORDED','replay',false,'execution_id',p_execution_id,'operation_code',v_execution.operation_code,'step_id',p_step_id,'step_order',v_step.step_order,'execution_order',v_step.execution_order,'status',v_binding.clean_result_value,'execution_status',case when v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='report_output' then 'COMPLETED' else v_execution.status end,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_binding.clean_result_value,'next_gate',v_contract.next_if_pass,'resumed_from_blocked',v_existing_retryable,'prior_attempt_count',jsonb_array_length(v_attempt_history));
end;
$function$

        AND substring(split_part(r.source_ref,'@',2) from 42)=v_descriptor_asset_meta->>'repo_path'||'/SKILL.md'
        AND jsonb_typeof(r.descriptor)='object'
        AND nullif(btrim(r.descriptor->>'description'),'') IS NOT NULL
        AND jsonb_typeof(r.descriptor->'selection_evidence')='array'
      FOR SHARE;
      IF NOT FOUND THEN
        RETURN jsonb_build_object('outcome','BLOCKED','code','PROFILE_UPDATE_DESCRIPTOR_RESYNC_REQUIRED','durable',false,'retryable',true,'profile_code',v_execution.target_code,'expected_source_revision',v_descriptor_expected,'next_action','RESYNC_DESCRIPTOR_VIA_EXISTING_MERGE_TRAIN');
      END IF;
    END IF;
  END IF;

  select * into v_step from public.lf_operation_steps where operation_code=v_execution.operation_code and step_id=p_step_id and active is true;
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_NOT_ACTIVE','durable',false); end if;
  select * into v_contract from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and status=case when v_execution.operation_code='ACTUALIZACION_PERFIL_LF' then 'ACTIVE_ENFORCEMENT' else 'ACTIVE' end;
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_CONTRACT_MISSING','durable',false); end if;
  select * into v_binding from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and status='ACTIVE_ENFORCEMENT';
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_BINDING_MISSING','durable',false); end if;
  select * into v_existing from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id=p_step_id;
  if found then
    if v_existing.status=v_binding.clean_result_value and v_existing.evidence_ref=p_evidence_ref and v_existing.evidence_payload @> p_evidence_payload then
      if v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='report_output' then
        select count(*) into v_required_not_clean
        from public.lf_operation_steps s
        left join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_id=s.step_id
        left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_id=s.step_id and b.status='ACTIVE_ENFORCEMENT'
        where s.operation_code=v_execution.operation_code and s.required is true and s.active is true and (not v_snapshot_applies or exists (select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id) where frozen.step_id=s.step_id))
          and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);
        if v_required_not_clean>0 then return jsonb_build_object('outcome','BLOCKED','code','PROFILE_UPDATE_COMPLETION_NOT_CLEAN','required_not_clean',v_required_not_clean,'durable',false); end if;
        update public.lf_operation_execution
        set status='COMPLETED',
            completed_at=coalesce(completed_at,now()),
            manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('operation_closed',true,'next_gate',coalesce(p_evidence_payload->'next_gate',manifest->'next_gate')),
            updated_by_execution_id=p_actor_execution_id,
            updated_at=now()
        where execution_id=p_execution_id and status='IN_PROGRESS';
      end if;
      return jsonb_build_object('outcome','STEP_RECORDED','replay',true,'step_id',p_step_id,'status',v_existing.status,'execution_status',case when v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='report_output' then 'COMPLETED' else v_execution.status end);
    end if;
    if v_existing.status in (v_binding.blocked_result_value,v_binding.return_result_value) then v_existing_retryable:=true; if jsonb_typeof(v_existing.evidence_payload->'attempt_history')='array' then v_attempt_history:=v_existing.evidence_payload->'attempt_history'; end if; else return jsonb_build_object('outcome','BLOCKED','code','STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE','status',v_existing.status,'durable',true); end if;
  end if;
  select count(*) into v_prior_missing from public.lf_operation_steps s where s.operation_code=v_execution.operation_code and s.required is true and s.active is true and (not v_snapshot_applies or exists (select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id) where frozen.step_id=s.step_id)) and coalesce(s.execution_order,0)<coalesce(v_step.execution_order,0) and not exists(select 1 from public.lf_operation_execution_steps es where es.execution_id=p_execution_id and es.step_id=s.step_id);
  select count(*) into v_prior_bad from public.lf_operation_steps s join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_id=s.step_id left join public.lf_operation_step_judge_bindings pb on pb.operation_code=s.operation_code and pb.step_id=s.step_id and pb.status='ACTIVE_ENFORCEMENT' where s.operation_code=v_execution.operation_code and s.required is true and s.active is true and (not v_snapshot_applies or exists (select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id) where frozen.step_id=s.step_id)) and coalesce(s.execution_order,0)<coalesce(v_step.execution_order,0) and (pb.clean_result_value is null or es.status<>pb.clean_result_value);
  if v_prior_missing>0 or v_prior_bad>0 then v_block_code:='PRIOR_REQUIRED_STEP_NOT_CLEAN'; v_block_details:=jsonb_build_object('prior_missing',v_prior_missing,'prior_bad',v_prior_bad); end if;
  if v_block_code is null then for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop if not (p_evidence_payload ? v_key) or p_evidence_payload->v_key is null or p_evidence_payload->v_key='null'::jsonb or (jsonb_typeof(p_evidence_payload->v_key)='string' and btrim(p_evidence_payload->>v_key)='') then v_missing_keys:=array_append(v_missing_keys,v_key); end if; end loop; if cardinality(v_missing_keys)>0 then v_block_code:='REQUIRED_EVIDENCE_MISSING'; v_block_details:=jsonb_build_object('missing_keys',to_jsonb(v_missing_keys)); end if; end if;
  if v_block_code is null and p_evidence_payload ? 'blocking_codes' then if jsonb_typeof(p_evidence_payload->'blocking_codes')<>'array' then v_block_code:='BLOCKING_CODES_INVALID'; else v_blocking_codes:=p_evidence_payload->'blocking_codes'; if jsonb_array_length(v_blocking_codes)>0 then v_block_code:=coalesce(v_contract.blocking_code,'STEP_BLOCKED'); v_block_details:=jsonb_build_object('caller_blocking_codes',v_blocking_codes); end if; end if; end if;
  if v_block_code is null and v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='pre_write_execution_binding_gate' then
    v_trust:=p_evidence_payload->'server_trust_context';
    if coalesce(p_evidence_payload->'server_trust_context_valid','false'::jsonb) <> 'true'::jsonb or p_evidence_payload->>'server_trust_context_source'<>'run-creacion-perfil-lf' or jsonb_typeof(v_trust)<>'object' or v_trust->>'resolver'<>'GITHUB_PUBLIC_API_EXACT_REF_V1' or v_trust->>'repository'<>coalesce(v_execution.target_repo,'') or v_trust->>'ref'<>'main' or v_trust->>'target_path'<>coalesce(v_execution.target_path,'') or v_trust->>'bound_revision'<>p_evidence_payload->>'bound_revision' or v_trust->>'continuity_state' not in ('CURRENT_BOUND','STALE_REBOUND_CURRENT') or (v_trust->>'revision_sha') !~ '^[0-9a-f]{40}$' or (v_trust->>'target_blob_sha') !~ '^[0-9a-f]{40}$' or (v_trust->>'baseline_revision') !~ '^[0-9a-f]{40}$' then v_block_code:='PROFILE_UPDATE_SERVER_TRUST_CONTEXT_NOT_MATERIALIZED'; v_block_details:=jsonb_build_object('reason','Validated server-derived trust context required'); end if;
  end if;
  IF v_block_code IS NULL AND v_has_evolved_route
    AND p_step_id IN ('method_selection','evolution_decision') THEN
    v_block_code := public.lf_profile_update_evolution_step_guard_v1(
      p_execution_id,p_step_id,p_evidence_payload);
    IF v_block_code IS NOT NULL THEN
      v_block_details:=jsonb_build_object('reason','Verified evolution step evidence required; caller assertions alone do not grant authority');
    END IF;
  END IF;
  if v_block_code is null and v_execution.operation_code='ACTUALIZACION_PERFIL_LF' then
    v_block_code:=public.lf_profile_update_substantive_block_v1(p_execution_id,p_step_id,p_evidence_payload,v_execution.manifest);
    if v_block_code is not null then v_block_details:=jsonb_build_object('reason','Substantive Profile update/graduation evidence did not satisfy fail-closed contract','graduation_contract',v_execution.manifest->>'graduation_contract'); end if;
  end if;
  if v_block_code is not null then
    v_payload:=p_evidence_payload; for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop if not (v_payload ? v_key) then v_payload:=v_payload||jsonb_build_object(v_key,null); end if; end loop;
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','BLOCKED','code',v_block_code,'evidence_ref',p_evidence_ref,'details',v_block_details));
    v_payload:=v_payload||jsonb_build_object('step_result',v_binding.blocked_result_value,'blocking_findings',jsonb_build_array(v_block_code),'blocking_codes',jsonb_build_array(v_block_code),'return_to_worker_reasons','[]'::jsonb,'assertions_checked',coalesce(v_payload->'assertions_checked','[]'::jsonb),'hard_fails_checked',coalesce(v_payload->'hard_fails_checked','[]'::jsonb),'blocked_by_recorder',true,'blocked_reason_code',v_block_code,'blocked_details',v_block_details,'attempt_history',v_attempt_history,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_binding.blocked_result_value,'recorded_by_rpc','lf_record_profile_operation_step_v1');
    if v_existing_retryable then update public.lf_operation_execution_steps set status=v_binding.blocked_result_value,evidence_ref=p_evidence_ref,evidence_payload=v_payload,notes='Blocked attempt persisted transactionally; retry remains allowed on same row.' where execution_id=p_execution_id and step_id=p_step_id; else insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id) values(p_execution_id,v_step.step_order,p_step_id,v_binding.blocked_result_value,p_evidence_ref,v_payload,'Blocked attempt persisted transactionally by common governed Profile operation recorder.',p_actor_execution_id); end if;
    return jsonb_build_object('outcome','BLOCKED','code',v_block_code,'durable',true,'execution_id',p_execution_id,'operation_code',v_execution.operation_code,'step_id',p_step_id,'status',v_binding.blocked_result_value,'retryable',true,'attempt_count',jsonb_array_length(v_attempt_history))||v_block_details;
  end if;
  v_payload:=p_evidence_payload||jsonb_build_object('step_result',v_binding.clean_result_value,'blocking_codes','[]'::jsonb,'blocking_findings','[]'::jsonb,'return_to_worker_reasons','[]'::jsonb,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_binding.clean_result_value,'recorded_by_rpc','lf_record_profile_operation_step_v1','attempt_history',v_attempt_history);
  if v_existing_retryable then update public.lf_operation_execution_steps set status=v_binding.clean_result_value,evidence_ref=p_evidence_ref,evidence_payload=v_payload,notes='Clean retry accepted transactionally; prior blocked attempts preserved in attempt_history.' where execution_id=p_execution_id and step_id=p_step_id; else insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id) values(p_execution_id,v_step.step_order,p_step_id,v_binding.clean_result_value,p_evidence_ref,v_payload,'Recorded transactionally by common governed Profile operation recorder.',p_actor_execution_id); end if;
  if v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='report_output' then
    select count(*) into v_required_not_clean
    from public.lf_operation_steps s
    left join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_id=s.step_id
    left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_id=s.step_id and b.status='ACTIVE_ENFORCEMENT'
    where s.operation_code=v_execution.operation_code and s.required is true and s.active is true and (not v_snapshot_applies or exists (select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id) where frozen.step_id=s.step_id))
      and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);
    if v_required_not_clean>0 then raise exception 'PROFILE_UPDATE_COMPLETION_NOT_CLEAN execution=% required_not_clean=%',p_execution_id,v_required_not_clean; end if;
    update public.lf_operation_execution
    set status='COMPLETED',
        completed_at=coalesce(completed_at,now()),
        manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('operation_closed',true,'next_gate',coalesce(p_evidence_payload->'next_gate',manifest->'next_gate')),
        updated_by_execution_id=p_actor_execution_id,
        updated_at=now()
    where execution_id=p_execution_id and status='IN_PROGRESS';
  end if;
  return jsonb_build_object('outcome','STEP_RECORDED','replay',false,'execution_id',p_execution_id,'operation_code',v_execution.operation_code,'step_id',p_step_id,'step_order',v_step.step_order,'execution_order',v_step.execution_order,'status',v_binding.clean_result_value,'execution_status',case when v_execution.operation_code='ACTUALIZACION_PERFIL_LF' and p_step_id='report_output' then 'COMPLETED' else v_execution.status end,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_binding.clean_result_value,'next_gate',v_contract.next_if_pass,'resumed_from_blocked',v_existing_retryable,'prior_attempt_count',jsonb_array_length(v_attempt_history));
end;
$function$

$new_recorder$;
END
$guard$;
COMMIT;
