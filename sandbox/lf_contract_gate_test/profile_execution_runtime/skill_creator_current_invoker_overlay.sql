-- Issue #5551: exact live invoker overlay, ONLY for the existing SC07 disposable PG17 fixture.
-- Not a migration, not a production call, not a qualification receipt.
-- Existing SC07 applies its historical migration and sets up its projected catalog;
-- this overlay is loaded afterwards, before the same existing positive/negative/replay cases.
DO $guard$ BEGIN
 IF current_database()<>'lf_sc07_sandbox' OR current_setting('server_version_num')::integer NOT BETWEEN 170000 AND 179999 OR to_regclass('public.fixture_calls') IS NULL THEN RAISE EXCEPTION 'SC_REQUAL_NOT_ISOLATED'; END IF;
END $guard$;
CREATE SCHEMA IF NOT EXISTS private;
-- Test-only projection of the governed #5534 registry; no runtime table is written.
CREATE TABLE private.lf_component_aliases_v1 (
 business text NOT NULL, channel text NOT NULL, handoff_target_type text NOT NULL,
 alias text NOT NULL, component_type text NOT NULL, component_code text NOT NULL,
 PRIMARY KEY (business,channel,handoff_target_type,alias)
);
INSERT INTO private.lf_component_aliases_v1
SELECT 'LF','PROGRAMACION',t,a,'EVALUATOR','CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1'
FROM (VALUES ('COMPONENTE','MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1'),('JUDGE','juez 18 del profile creator'),('JUDGE','juez número 18 del profile creator'),('JUDGE','juez 18 del profile creator de lf'),('JUDGE','juez número 18 del profile creator de lf')) v(t,a);
CREATE OR REPLACE FUNCTION private.lf_component_handoff_target_v1(h jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
  SELECT jsonb_build_object('component_type', a.component_type, 'component_code', a.component_code)
    FROM private.lf_component_aliases_v1 a
   WHERE a.business = h->>'business' AND a.channel = h->>'channel'
     AND a.handoff_target_type = h#>>'{scope,target_type}'
     AND a.alias = CASE WHEN a.handoff_target_type = 'COMPONENTE' THEN h#>>'{scope,target_hint}'
                        ELSE lower(regexp_replace(btrim(h#>>'{scope,target_hint}'),'[[:space:]]+',' ','g')) END;
$function$;
CREATE OR REPLACE FUNCTION private.lf_component_handoff_requested_v1(h jsonb)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
  SELECT coalesce(private.lf_component_handoff_target_v1(h) IS NOT NULL, false);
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
DO $verify$ BEGIN
 IF md5(pg_get_functiondef('public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '3e8527385d90e0b42e09179f3f181ae6' THEN RAISE EXCEPTION 'SC_REQUAL_INVOKER_SOURCE_DRIFT'; END IF;
 IF private.lf_component_handoff_requested_v1('{"business":"LF","channel":"PROGRAMACION","scope":{"target_type":"JUDGE","target_hint":"juez 18 del profile creator"}}') IS DISTINCT FROM true
 OR private.lf_component_handoff_requested_v1('{"business":"LF","channel":"PROGRAMACION","scope":{"target_type":"SKILL","target_hint":"PROFILE_CREATE_SUCCESSOR_APPLY"}}') IS DISTINCT FROM false
 THEN RAISE EXCEPTION 'SC_REQUAL_COMPONENT_ROUTE_DRIFT'; END IF;
 RAISE NOTICE 'PASS SC_REQUAL_EXACT_INVOKER_3e8527385d90e0b42e09179f3f181ae6';
END $verify$;
