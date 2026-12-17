\set ON_ERROR_STOP on
DO $$ BEGIN IF current_database()<>'lf_updater_descriptor_close_sandbox' OR current_setting('server_version_num')::int/10000<>17 THEN RAISE EXCEPTION 'DISPOSABLE_PG17_REQUIRED'; END IF; END $$;
CREATE TABLE public.lf_operation_execution(execution_id text primary key,operation_code text,target_type text,target_code text,target_repo text,target_path text,status text,manifest jsonb,created_by_execution_id text,updated_by_execution_id text,completed_at timestamptz,updated_at timestamptz);
CREATE TABLE public.lf_operation_steps(operation_code text,step_id text,step_order int,execution_order int,required boolean,active boolean);
CREATE TABLE public.lf_operation_step_contracts(operation_code text,step_id text,step_order int,status text,blocking_code text,next_if_pass text);
CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text,step_id text,step_order int,status text,judge_code text,clean_result_value text,blocked_result_value text,return_result_value text,required_evidence_keys jsonb);
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text,step_order int,status text,evidence_ref text,evidence_payload jsonb,created_by_execution_id text,notes text,primary key(execution_id,step_order));
CREATE TABLE public.lf_activos(codigo_activo text primary key,tipo_activo text,archived_at timestamptz,metadata jsonb,raw_payload jsonb);
CREATE TABLE public.lf_profile_selection_registry_v1(profile_code text primary key,canonical_profile_key text,descriptor_status text,source_kind text,source_ref text,source_revision text,descriptor jsonb);
-- Test doubles only for unrelated gates. Recorder and patch use exact live source.
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(text) RETURNS jsonb LANGUAGE sql AS $$ SELECT jsonb_build_object('code','ROUTER_DOWNSTREAM_AUTHORITY_VALID') $$;
CREATE FUNCTION public.lf_profile_update_effective_route_v1(text) RETURNS jsonb LANGUAGE sql AS $$ SELECT jsonb_build_object('outcome',CASE WHEN $1='N' THEN 'NO_CHANGE' ELSE 'UPDATE' END,'effective_steps',CASE WHEN $1='N' THEN '["close","report_output"]'::jsonb ELSE '["post_merge_reconcile","close","report_output"]'::jsonb END) $$;
CREATE FUNCTION public.lf_profile_update_evolution_step_guard_v1(text,text,jsonb) RETURNS text LANGUAGE sql AS $$ SELECT NULL::text $$;
CREATE FUNCTION public.lf_profile_update_substantive_block_v1(text,text,jsonb,jsonb) RETURNS text LANGUAGE sql AS $$ SELECT NULL::text $$;
INSERT INTO public.lf_operation_steps SELECT 'ACTUALIZACION_PERFIL_LF',s,n,n,true,true FROM (VALUES ('post_merge_reconcile',115),('close',120),('report_output',130)) x(s,n);
INSERT INTO public.lf_operation_step_contracts SELECT operation_code,step_id,step_order,'ACTIVE_ENFORCEMENT','BLOCK','NEXT' FROM public.lf_operation_steps;
INSERT INTO public.lf_operation_step_judge_bindings SELECT operation_code,step_id,step_order,'ACTIVE_ENFORCEMENT','J','PASS','BLOCK','RETURN','[]'::jsonb FROM public.lf_operation_steps;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES ('U','ACTUALIZACION_PERFIL_LF','PERFIL','P','cristhianlujan/claude-persona-lf-patch','profiles/p','IN_PROGRESS','{"operation_policy_snapshots":{"PASS_POLICY":{"policy_payload":{"required_steps_by_outcome":{}}}}}'),
 ('N','ACTUALIZACION_PERFIL_LF','PERFIL','P','cristhianlujan/claude-persona-lf-patch','profiles/p','IN_PROGRESS','{"operation_policy_snapshots":{"PASS_POLICY":{"policy_payload":{"required_steps_by_outcome":{}}}}}');
INSERT INTO public.lf_operation_execution_steps(execution_id,step_id,step_order,status,evidence_ref,evidence_payload) VALUES ('U','post_merge_reconcile',115,'PASS','ref',jsonb_build_object('entrypoint_sha',repeat('a',40)));
INSERT INTO public.lf_activos VALUES ('P','PERFIL',NULL,jsonb_build_object('canonical_profile_key','p','entrypoint_sha',repeat('a',40),'last_update_execution_id','U','repo_path','profiles/p'),jsonb_build_object('skill_sha',repeat('a',40)));
INSERT INTO public.lf_profile_selection_registry_v1 VALUES ('P','p','STALE_SOURCE_CHANGED','GITHUB_SKILL','github://cristhianlujan/claude-persona-lf-patch@'||repeat('b',40)||'/profiles/p/SKILL.md',repeat('a',40),'{"description":"Test","selection_evidence":[{}]}');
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
;
DO $$ BEGIN IF md5(pg_get_functiondef('public.lf_record_profile_operation_step_v1(text,text,text,jsonb,text)'::regprocedure))<>'d0fe0c2f87cd0fee437b167c12dcf001' THEN RAISE EXCEPTION 'PREIMAGE_MISMATCH'; END IF; END $$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES (concat('EXEC-DB-TRAIN-PR1-',left(:'migration_code',14),'-R1'),'ACTUALIZACION_DB_LF','MIGRATION',:'migration_code','cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'migration_code'||'.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1"}');
\i :migration
DO $test$
DECLARE r jsonb; p jsonb:='{}';
BEGIN
 r:=public.lf_record_profile_operation_step_v1('U','close','ref',p,'U');
 IF r->>'code' IS DISTINCT FROM 'PROFILE_UPDATE_DESCRIPTOR_RESYNC_REQUIRED' THEN RAISE EXCEPTION 'STALE_CLOSE_NOT_BLOCKED:%',r; END IF;
 UPDATE public.lf_profile_selection_registry_v1 SET descriptor_status='CURRENT',source_revision=repeat('c',40);
 r:=public.lf_record_profile_operation_step_v1('U','close','ref',p,'U');
 IF r->>'code' IS DISTINCT FROM 'PROFILE_UPDATE_DESCRIPTOR_RESYNC_REQUIRED' THEN RAISE EXCEPTION 'WRONG_SHA_NOT_BLOCKED:%',r; END IF;
 UPDATE public.lf_profile_selection_registry_v1 SET source_revision=repeat('a',40),source_ref='github://cristhianlujan/claude-persona-lf-patch@'||repeat('b',40)||'/profiles/other/SKILL.md';
 r:=public.lf_record_profile_operation_step_v1('U','close','ref',p,'U');
 IF r->>'code' IS DISTINCT FROM 'PROFILE_UPDATE_DESCRIPTOR_RESYNC_REQUIRED' THEN RAISE EXCEPTION 'WRONG_PATH_NOT_BLOCKED:%',r; END IF;
 UPDATE public.lf_profile_selection_registry_v1 SET source_ref='github://cristhianlujan/claude-persona-lf-patch@'||repeat('b',40)||'/profiles/p/SKILL.md';
 r:=public.lf_record_profile_operation_step_v1('U','close','ref',p,'U');
 IF r->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' THEN RAISE EXCEPTION 'CURRENT_CLOSE_FAILED:%',r; END IF;
 UPDATE public.lf_profile_selection_registry_v1 SET descriptor_status='STALE_SOURCE_CHANGED';
 r:=public.lf_record_profile_operation_step_v1('U','close','ref',p,'U');
 IF r->>'code' IS DISTINCT FROM 'PROFILE_UPDATE_DESCRIPTOR_RESYNC_REQUIRED' THEN RAISE EXCEPTION 'STALE_REPLAY_NOT_BLOCKED:%',r; END IF;
 r:=public.lf_record_profile_operation_step_v1('U','report_output','ref',p,'U');
 IF r->>'code' IS DISTINCT FROM 'PROFILE_UPDATE_DESCRIPTOR_RESYNC_REQUIRED' THEN RAISE EXCEPTION 'STALE_REPORT_NOT_BLOCKED:%',r; END IF;
 IF (SELECT status FROM public.lf_operation_execution WHERE execution_id='U')<>'IN_PROGRESS' THEN RAISE EXCEPTION 'FALSE_CLOSE'; END IF;
 r:=public.lf_record_profile_operation_step_v1('N','close','ref',p,'N');
 IF r->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' THEN RAISE EXCEPTION 'NO_CHANGE_REGRESSION:%',r; END IF;
 r:=public.lf_record_profile_operation_step_v1('N','report_output','ref',p,'N');
 IF r->>'execution_status' IS DISTINCT FROM 'COMPLETED' THEN RAISE EXCEPTION 'NO_CHANGE_NOT_COMPLETE:%',r; END IF;
 UPDATE public.lf_profile_selection_registry_v1 SET descriptor_status='CURRENT';
 r:=public.lf_record_profile_operation_step_v1('U','report_output','ref',p,'U');
 IF r->>'execution_status' IS DISTINCT FROM 'COMPLETED' THEN RAISE EXCEPTION 'RECOVERED_REPORT_FAILED:%',r; END IF;
 RAISE NOTICE 'LF_PROFILE_UPDATE_DESCRIPTOR_CLOSE_PG17_PASS';
END
$test$;
