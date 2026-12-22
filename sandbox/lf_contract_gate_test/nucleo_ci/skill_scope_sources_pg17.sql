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
$function$
;
CREATE OR REPLACE FUNCTION public.lf_profile_execution_context_admission_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions'
AS $function$
declare
  e public.lf_operation_execution%rowtype;
  prior public.lf_operation_execution_steps%rowtype;
  prior_binding public.lf_operation_step_judge_bindings%rowtype;
  existing public.lf_operation_execution_steps%rowtype;
  context_binding public.lf_operation_step_judge_bindings%rowtype;
  compiled jsonb;
  receipt jsonb;
  event_id bigint;
  budget_event_id bigint;
  digest text;
  resolver_version text;
begin
  if nullif(btrim(coalesce(p_execution_id,'')),'') is null then
    raise exception 'BLOCK_PROFILE_CONTEXT_EXECUTION_ID_REQUIRED';
  end if;

  select * into e
  from public.lf_operation_execution
  where execution_id=p_execution_id;

  if not found
     or e.operation_code<>'EJECUCION_PERFIL_LF'
     or e.target_type<>'PERFIL'
     or e.status<>'IN_PROGRESS' then
    raise exception 'BLOCK_PROFILE_CONTEXT_EXECUTION_BINDING_INVALID:%',p_execution_id;
  end if;

  select * into context_binding
  from public.lf_operation_step_judge_bindings
  where operation_code='EJECUCION_PERFIL_LF'
    and step_id='context_admission'
    and status='ACTIVE_ENFORCEMENT';

  select * into existing
  from public.lf_operation_execution_steps
  where execution_id=p_execution_id and step_id='context_admission';

  if found and existing.status=context_binding.clean_result_value then
    return existing.evidence_payload||jsonb_build_object('replay',true);
  end if;

  select * into prior_binding
  from public.lf_operation_step_judge_bindings
  where operation_code='EJECUCION_PERFIL_LF'
    and step_id='input_validate'
    and status='ACTIVE_ENFORCEMENT';

  select * into prior
  from public.lf_operation_execution_steps
  where execution_id=p_execution_id and step_id='input_validate';

  if not found or prior.status<>prior_binding.clean_result_value then
    raise exception 'BLOCK_PROFILE_CONTEXT_INPUT_VALIDATE_NOT_CLEAN:%',p_execution_id;
  end if;

  select version_normalizada into resolver_version
  from public.v_lf_fuente_operativa
  where codigo_activo='EVIDENCE_RESOLVER_REGISTRY'
    and estado_operativo='ACTIVO';

  if resolver_version is null then
    raise exception 'BLOCK_PROFILE_CONTEXT_JIT_RESOLVER_NOT_CURRENT';
  end if;

  compiled:=public.fn_lf_router_preflight_v1(p_execution_id);

  if coalesce(compiled->>'status','')<>'READY'
     or compiled->>'blocking_code' is not null
     or coalesce(compiled#>>'{context_budget,status}','')='RED'
     or coalesce((compiled#>>'{delivery,jit_only}')::boolean,false) is not true
     or coalesce((compiled#>>'{delivery,policy_payloads}')::boolean,true) is not false
     or coalesce((compiled#>>'{delivery,full_ekb_entries}')::boolean,true) is not false
     or coalesce((compiled#>>'{delivery,full_readmes}')::boolean,true) is not false
     or jsonb_typeof(compiled->'lazy_refs')<>'object'
  then
    return jsonb_build_object(
      'status','BLOCKED',
      'blocking_code',coalesce(compiled->>'blocking_code','BLOCK_PROFILE_CONTEXT_ADMISSION_NOT_READY'),
      'compiled_context',compiled,
      'server_validated',false
    );
  end if;

  event_id:=(compiled->>'evento_id')::bigint;
  budget_event_id:=(compiled->>'context_budget_event_id')::bigint;

  select payload->'context_receipt' into receipt
  from public.lf_eventos
  where id=event_id
    and created_by_execution_id=p_execution_id
    and payload->>'producer'='fn_lf_router_preflight_v1';

  if receipt is null then
    raise exception 'BLOCK_PROFILE_CONTEXT_EVENT_READBACK_MISSING:%',event_id;
  end if;

  if not exists (
    select 1
    from private.lf_context_budget_events_v2
    where id=budget_event_id
      and execution_id=p_execution_id
      and evidence_event_id=event_id
      and context_status in ('GREEN','YELLOW')
  ) then
    raise exception 'BLOCK_PROFILE_CONTEXT_BUDGET_READBACK_MISSING:%',budget_event_id;
  end if;

  digest:='sha256:'||encode(
    extensions.digest(convert_to(receipt::text,'UTF8'),'sha256'),'hex'
  );

  return jsonb_build_object(
    'status','READY',
    'blocking_code',null,
    'server_validated',true,
    'compiler_ref','public.fn_lf_router_preflight_v1',
    'context_event_id',event_id,
    'context_budget_event_id',budget_event_id,
    'context_receipt_ref','supabase://public.lf_eventos/'||event_id::text||'#context_receipt',
    'context_receipt_digest',digest,
    'context_budget_status',receipt#>>'{context_budget,status}',
    'context_capsule_estimated_tokens',(receipt#>>'{context_budget,estimated_tokens}')::bigint,
    'context_capsule_bytes',octet_length(receipt::text),
    'soft_limit_tokens',(receipt#>>'{context_budget,soft_limit_tokens}')::bigint,
    'hard_limit_tokens',(receipt#>>'{context_budget,hard_limit_tokens}')::bigint,
    'family_reuse_catalog',public.lf_input_family_catalog_context_for_run_v1(p_execution_id),
    'delivery',receipt->'delivery',
    'lazy_refs',receipt->'lazy_refs',
    'profile_source_mode','JIT_BY_REF',
    'jit_resolver_ref','supabase://public.v_lf_fuente_operativa/EVIDENCE_RESOLVER_REGISTRY',
    'jit_resolver_version',resolver_version,
    'context_capsule',receipt,
    'replay',false
  );
end
$function$
;
CREATE OR REPLACE FUNCTION public.lf_profile_skill_reconcile_late_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
 e public.lf_operation_execution%ROWTYPE;
 v_step jsonb;
 v_plan jsonb;
 v_skill jsonb;
 v_input jsonb;
 v_out jsonb;
 v_ticket jsonb;
 v_previous public.lf_profile_skill_late_receipt_v1%ROWTYPE;
 v_findings jsonb:='[]'::jsonb;
 v_receipts jsonb:='[]'::jsonb;
 v_finding jsonb;
 v_skill_code text;
 v_selection_digest text;
 v_terminal_status text;
 v_cause text:='Semantic skill selected for an existing Step40 PASS but not consumed by that Step40; preserve historical evidence';
BEGIN
 IF current_setting('request.jwt.claim.role',true)<>'service_role'
    AND session_user NOT IN ('postgres','service_role') THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_LATE_CALLER_NOT_AUTHORIZED');
 END IF;
 SELECT * INTO e FROM public.lf_operation_execution
 WHERE execution_id=p_execution_id FOR UPDATE;
 IF NOT FOUND OR e.operation_code<>'EJECUCION_PERFIL_LF'
    OR e.target_type<>'PERFIL' OR e.status<>'IN_PROGRESS' THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_LATE_PARENT_RUN_INVALID');
 END IF;
 SELECT evidence_payload INTO v_step
 FROM public.lf_operation_execution_steps
 WHERE execution_id=p_execution_id AND step_id='input_validate'
   AND status='STEP_PASS_WITH_EVIDENCE';
 IF v_step IS NULL OR e.manifest->'skill_selection_decision' IS NULL THEN
   RETURN jsonb_build_object('status','READY','findings',v_findings,'receipts',v_receipts);
 END IF;
 IF jsonb_typeof(v_step->'skill_execution_receipts')<>'array' THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_LATE_STEP40_RECEIPTS_NOT_ARRAY');
 END IF;
 IF EXISTS(SELECT 1 FROM public.lf_operation_execution_steps
           WHERE execution_id=p_execution_id AND step_id='execute_profile') THEN
   RETURN jsonb_build_object('status','READY','findings',jsonb_build_array(
     jsonb_build_object('finding_code','SKILL_SELECTION_LATE_AFTER_STEP50',
       'cause','Step50 already exists; late invocation forbidden',
       'continuation_allowed',true,'production_authorized',false)),
     'receipts',v_receipts);
 END IF;
 v_plan:=public.lf_profile_execution_plan_for_run_v1(p_execution_id,NULL::jsonb);
 IF v_plan->>'status'<>'READY' OR jsonb_typeof(v_plan->'skills')<>'array' THEN
   RETURN jsonb_build_object('status','READY','findings',jsonb_build_array(
     jsonb_build_object('finding_code','SKILL_LATE_POLICY_PLAN_NOT_READY',
       'cause',coalesce(v_plan->>'blocking_code',v_plan->>'status','PLAN_UNREADABLE'),
       'remediation_action','VERIFY_SKILL_POLICY_IN_GOVERNED_FOLLOWUP',
       'continuation_allowed',true,'production_authorized',false)), 'receipts',v_receipts);
 END IF;
 v_selection_digest:=encode(extensions.digest(
   convert_to((e.manifest->'skill_selection_decision')::text,'UTF8'),'sha256'),'hex');
 FOR v_skill IN SELECT value FROM jsonb_array_elements(v_plan->'skills') LOOP
   v_skill_code:=v_skill->>'skill_code';
   IF v_skill->>'effect'<>'READ_ONLY' THEN CONTINUE; END IF;
   v_finding:=public.lf_profile_native_spec_contract_v1(e.target_code,v_skill_code,e.manifest#>>'{router_profile_handoff,channel}');
   IF v_finding IS NOT NULL THEN
     SELECT coalesce(jsonb_agg(jsonb_build_object('skill_code',i.skill_code,'status',i.status,'skill_run_id',i.skill_run_id,'receipt_ref',i.evidence_ref,'effect_authorized',false,'result',i.output) ORDER BY i.created_at),'[]'::jsonb) INTO v_out
     FROM public.lf_skill_invocation_v1 i JOIN public.lf_profile_skill_selection_receipt_v1 s USING(skill_run_id)
     WHERE i.parent_execution_id=p_execution_id AND s.parent_execution_id=p_execution_id AND i.skill_code=v_skill_code AND s.skill_code=v_skill_code AND i.status='COMPLETED'
       AND s.selection_sha256=encode(extensions.digest(convert_to(s.selection_evidence::text,'UTF8'),'sha256'),'hex')
       AND s.selection_evidence#>>'{selection_evidence,descriptor_revision}'=v_finding->>'descriptor_revision';
     IF jsonb_array_length(v_out)>0 THEN v_receipts:=v_receipts||v_out;
     ELSE v_findings:=v_findings||jsonb_build_array(jsonb_build_object('finding_code','SKILL_NATIVE_SPEC_REQUIRED','skill_code',v_skill_code,'native_spec_contract',v_finding,'historical_step_overwritten',false,'continuation_allowed',true,'production_authorized',false,'remediation_action','PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT','last_blocking_code',(SELECT i.blocking_code FROM public.lf_skill_invocation_v1 i WHERE i.parent_execution_id=p_execution_id AND i.skill_code=v_skill_code AND i.status='BLOCKED' ORDER BY i.created_at DESC LIMIT 1))); END IF;
     CONTINUE;
   END IF;
   IF EXISTS(SELECT 1 FROM jsonb_array_elements(v_step->'skill_execution_receipts') x
             WHERE x->>'skill_code'=v_skill_code) THEN CONTINUE; END IF;
   v_finding:=jsonb_build_object(
      'finding_code','SKILL_SELECTION_LATE',
      'skill_code',v_skill_code,'cause',v_cause,
      'historical_step_overwritten',false,'continuation_allowed',true,
      'production_authorized',false,
      'remediation_action','INVOKE_VIA_LF_PROFILE_SKILL_INVOKE_SELECTED_V1_BEFORE_STEP50');
   v_findings:=v_findings||jsonb_build_array(v_finding);
   SELECT * INTO v_previous FROM public.lf_profile_skill_late_receipt_v1
   WHERE parent_execution_id=p_execution_id AND skill_code=v_skill_code
     AND receipt_kind='TERMINAL';
   IF FOUND THEN
     IF v_previous.selection_sha256<>v_selection_digest THEN
       RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_LATE_RECEIPT_REPLAY_MISMATCH');
     END IF;
     v_receipts:=v_receipts||jsonb_build_array(jsonb_build_object(
       'skill_code',v_skill_code,'status',v_previous.invocation_status,
       'receipt_ref','supabase://public.lf_profile_skill_late_receipt_v1/'
         ||p_execution_id||'/'||v_skill_code||'/TERMINAL',
       'result',v_previous.invocation_result,'replay',true));
     CONTINUE;
   END IF;
   v_input:=jsonb_build_object('execution_id',p_execution_id,
      'request_text',e.manifest#>>'{router_profile_handoff,literal_request}',
      'profile_code',e.target_code,'scope',v_step->'resolved_scope',
      'consumer','CONTEXT_PACK',
      'pantalla_codigo',v_step#>>'{resolved_scope,resolved_screen_code}');
   BEGIN
     v_out:=public.lf_profile_skill_invoke_selected_v1(
       p_execution_id,e.manifest#>>'{router_profile_handoff,channel}',
       v_skill_code,v_input,e.manifest->'skill_selection_decision');
   EXCEPTION WHEN OTHERS THEN
     v_out:=jsonb_build_object('status','SKILL_FAILED_AS_FINDING',
       'blocking_code',SQLSTATE,'error_message',left(SQLERRM,500),
       'continuation_allowed',true);
   END;
   IF v_out->>'status'='RUNTIME_REQUIRED' THEN
     BEGIN
       v_ticket:=public.lf_profile_skill_runtime_ticket_issue_v1(
           p_execution_id,v_skill_code,v_input);
     EXCEPTION WHEN OTHERS THEN
       v_ticket:=jsonb_build_object('status','BLOCKED','code',SQLSTATE,
         'error_message',left(SQLERRM,500));
     END;
     IF v_ticket->>'status'='AUTHORIZED' THEN
       INSERT INTO public.lf_profile_skill_late_receipt_v1(
          parent_execution_id,skill_code,receipt_kind,cause,selection_sha256,
          selection_receipt,invocation_status,invocation_result)
       VALUES (p_execution_id,v_skill_code,'DISPATCH',v_cause,v_selection_digest,
          v_plan->'selection_receipt','RUNTIME_REQUIRED',v_out)
       ON CONFLICT(parent_execution_id,skill_code,receipt_kind) DO NOTHING;
       RETURN jsonb_build_object('status','SKILL_RUNTIME_REQUIRED',
         'execution_id',p_execution_id,'skill_code',v_skill_code,
         'late_skill_findings',v_findings,'late_skill_execution_receipts',v_receipts,
         'input_governance_runtime_request',jsonb_build_object(
           'transport','DIRECT_EDGE_INVOCATION',
           'runtime_orchestrator','SUPABASE_EDGE_FUNCTION:lf-profiles-governance-caller-v1',
           'runtime_slug',v_ticket->>'runtime_slug',
           'request_headers',jsonb_build_object('X-LF-Profile-Runtime-Ticket',v_ticket->>'ticket'),
           'request_body',jsonb_build_object('action','profile_skill_runtime_v1',
             'execution_id',p_execution_id,'skill_code',v_skill_code),
           'ticket_expires_at',v_ticket->'expires_at',
           'terminal_statuses',jsonb_build_array('READY','BLOCKED','HUMAN_DECISION_REQUIRED','FAILED'),
           'continuation_statuses',jsonb_build_array('VALIDATOR_RESUME_REQUIRED'),
           'queue_required',false,'polling_required',false),
         'next_action','INVOKE_SELECTED_SKILL_RUNTIME_AND_RETRY_SAME_BRIDGE',
         'router_reentry_required',false);
     END IF;
     v_out:=jsonb_build_object('status','SKILL_FAILED_AS_FINDING',
       'blocking_code',coalesce(v_ticket->>'code','SKILL_RUNTIME_TICKET_NOT_AUTHORIZED'),
       'attempt_count',v_ticket->'attempt_count','continuation_allowed',true,
       'remediation_action','REVIEW_RUNTIME_TICKET_AND_RETRY_GOVERNED');
   END IF;
   v_terminal_status:=CASE WHEN v_out->>'status' IN ('COMPLETED','READY','PASS','SKIPPED')
        THEN v_out->>'status' ELSE 'SKILL_FAILED_AS_FINDING' END;
   INSERT INTO public.lf_profile_skill_late_receipt_v1(
      parent_execution_id,skill_code,receipt_kind,cause,selection_sha256,
      selection_receipt,invocation_status,invocation_result)
   VALUES(p_execution_id,v_skill_code,'TERMINAL',v_cause,v_selection_digest,
      v_plan->'selection_receipt',v_terminal_status,v_out)
   ON CONFLICT(parent_execution_id,skill_code,receipt_kind) DO NOTHING;
   SELECT * INTO v_previous FROM public.lf_profile_skill_late_receipt_v1
   WHERE parent_execution_id=p_execution_id AND skill_code=v_skill_code
      AND receipt_kind='TERMINAL';
   IF v_previous.selection_sha256<>v_selection_digest
      OR v_previous.invocation_result IS DISTINCT FROM v_out THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_LATE_TERMINAL_READBACK_MISMATCH');
   END IF;
   IF v_terminal_status='COMPLETED' AND NOT EXISTS (
       SELECT 1 FROM public.lf_skill_invocation_v1 i
       JOIN public.lf_profile_skill_selection_receipt_v1 s USING(skill_run_id)
       WHERE i.parent_execution_id=p_execution_id AND s.parent_execution_id=p_execution_id
         AND i.skill_code=v_skill_code AND s.skill_code=v_skill_code
         AND i.skill_run_id=v_out->>'skill_run_id' AND i.status='COMPLETED') THEN
     RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','SKILL_LATE_CANONICAL_INVOCATION_RECEIPT_MISSING');
   END IF;
   v_receipts:=v_receipts||jsonb_build_array(jsonb_build_object(
     'skill_code',v_skill_code,'status',v_terminal_status,
     'receipt_ref','supabase://public.lf_profile_skill_late_receipt_v1/'
       ||p_execution_id||'/'||v_skill_code||'/TERMINAL',
     'result',v_out,'replay',false));
 END LOOP;
 RETURN jsonb_build_object('status','READY','findings',v_findings,'receipts',v_receipts,
   'historical_step_overwritten',false);
END
$function$
;
