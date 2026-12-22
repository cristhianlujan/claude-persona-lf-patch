BEGIN;
DO $guard$
DECLARE failures text[];
BEGIN
 SELECT array_agg('Rebase against production '||sig) INTO failures FROM (VALUES
 ('public.lf_profile_execution_context_admission_v1(text)','c5f1e0a6b698352f14000eec6c2156dd906a8b95d354ec3255f01c71d98d97b5'),
 ('public.lf_profile_native_bridge_prepare_v1(text,text,text,text)','9e022ad9d3ef730f850663541301ecc70f9fd2cfd50fbb1a14baa91cffe8a210'),
 ('public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)','55fdef5d5ee01e0bf74a209b579e1e68e6c07b8831f9946e7fb7c065b944c855'),
 ('public.lf_profile_skill_reconcile_late_v1(text)','e7c65a5cd546116ca49d562628167556df143462c408e3a36ad6d5293adb69af')
 ) AS refs(sig,sha) WHERE (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
 WHERE oid=to_regprocedure(sig)) IS DISTINCT FROM sha;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION '%',failures; END IF;
END
$guard$;

UPDATE public.lf_skill_selector_policy_v1
SET applicability_contract=applicability_contract||'{"target_types":["PANTALLA","SCREEN"]}'::jsonb,
    updated_at=transaction_timestamp()
WHERE skill_code='INPUT_GOVERNANCE_CONTEXT_PACK' AND required_operation='EJECUCION_PERFIL_LF'
 AND NOT (applicability_contract ? 'target_types');

-- A NULL route permits the existing evidence writer to continue.
CREATE FUNCTION private.lf_profile_skill_route_v1(p_id text,p_step text,p_actor text,p_skill text,p_result jsonb)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO pg_catalog AS $route$
DECLARE
 e public.lf_operation_execution%ROWTYPE;
 st text:=p_result->>'status';
 code text:=nullif(p_result->>'blocking_code','');
 deadline timestamptz;
 material jsonb;
BEGIN
 IF st IN ('READY','COMPLETED','SKIPPED','PASS') AND code IS NULL THEN RETURN NULL; END IF;
 IF st IN ('OBSERVATION','WARNING','FINDING') AND code IS NULL
    AND p_result->'blocking'='false'::jsonb THEN RETURN NULL; END IF;
 SELECT * INTO STRICT e FROM public.lf_operation_execution WHERE execution_id=p_id;
 material:=jsonb_build_object('execution_id',p_id,'step_id',p_step,'skill_code',p_skill,
    'router_reentry_required',false,'effect_authorized',false,'continuation_allowed',false);
 IF st IN ('HUMAN_DECISION_REQUIRED','BUSINESS_DECISION_REQUIRED') THEN
   SELECT greatest(e.updated_at,e.started_at)+p.max_idle INTO deadline
   FROM private.lf_harness_deadline_policy_v1 p
   WHERE p.active AND (p.lane IS NULL OR p.lane=private.lf_execution_lane_v1(p_id))
     AND (p.operation_code IS NULL OR p.operation_code=e.operation_code)
     AND (p.applies_to_started_after IS NULL OR e.started_at>=p.applies_to_started_after)
   ORDER BY (p.operation_code IS NULL),(p.lane IS NULL) LIMIT 1;
   RETURN material||jsonb_build_object('owner_question',coalesce(nullif(p_result->>'question',''),nullif(p_result#>>'{input_governance,question}',''),
     format('¿Qué decisión de negocio autorizas para %s en %s (%s)?',p_skill,p_id,coalesce(code,st))),
     'status',CASE WHEN deadline>clock_timestamp() THEN 'HUMAN_DECISION_REQUIRED' ELSE 'BLOCKED' END,
     'decision',CASE WHEN deadline>clock_timestamp() THEN 'ESPERAR' ELSE 'BLOCK' END,
     'blocking_code',CASE WHEN deadline IS NULL THEN 'DEADLINE_POLICY_MISSING'
        WHEN deadline<=clock_timestamp() THEN 'OWNER_DECISION_EXPIRED' ELSE 'OWNER_DECISION_REQUIRED' END,
     'until',deadline,'next_action',CASE WHEN deadline IS NULL THEN 'RESTORE_DEADLINE_POLICY'
       WHEN deadline>clock_timestamp() THEN 'ASK_OWNER_AND_RECONSULT_SAME_SUBJECT'
       ELSE 'READ_ESCALATION_AND_RESUME_AFTER_OWNER_DECISION' END);
 END IF;
 material:=material||jsonb_build_object('status','BLOCKED','blocking_code',coalesce(code,st,'SKILL_RESULT_MISSING'),
   'next_action','REPAIR_AND_RESUME_SAME_STEP','continuation_allowed',false);
 IF e.manifest->'gate2_auto_materialized'='true'::jsonb
    AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
    AND EXISTS (SELECT FROM public.lf_operation_contracts oc
      WHERE oc.operation_code=e.operation_code AND oc.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
      AND (oc.allowed#>'{lifecycle,recorder}') @> '{"mode":"ENFORCED","scope":"GATE2_OIDC"}'::jsonb
      AND e.created_at >= (oc.allowed#>>'{lifecycle,recorder,from}')::timestamptz) THEN
   RETURN material||private.lf_record_loader_failure_v1(p_id,p_step,p_actor,material);
 END IF;
 RETURN material;
END
$route$;
REVOKE ALL ON FUNCTION private.lf_profile_skill_route_v1(text,text,text,text,jsonb) FROM PUBLIC,anon,authenticated;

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
 IF v_app_contract ? 'target_types' THEN
   SELECT evidence_payload->'resolved_scope' INTO v_app_evidence
   FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id
     AND step_id='input_validate' AND status='STEP_PASS_WITH_EVIDENCE';
   v_app_value:=nullif(btrim(coalesce(v_app_evidence,p_input->'scope',e.manifest#>'{router_profile_handoff,scope}')->>'target_type'),'');
   IF v_app_value IS NULL OR v_app_contract->'target_types'='[]'::jsonb OR jsonb_typeof(v_app_contract->'target_types') IS DISTINCT FROM 'array' THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_APPLICABILITY_NOT_ATTESTED',
       'next_action','RESOLVE_TARGET_FROM_INPUT_VALIDATE');
   END IF;
   IF NOT ((v_app_contract->'target_types') ? upper(v_app_value)) THEN
     RETURN jsonb_build_object('status','SKIPPED','reason','TARGET_TYPE_NOT_APPLICABLE',
       'execution_id',p_execution_id,'skill_code',p_skill_code,'target_type',v_app_value,
       'target_types',v_app_contract->'target_types','effect_authorized',false);
   END IF;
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
   IF v_app_value='false' AND v_app_contract->>'positive_literal'='true' THEN
     RETURN jsonb_build_object('status','SKIPPED','reason','SKILL_NOT_REQUIRED_BY_INPUT_VALIDATE',
       'execution_id',p_execution_id,'skill_code',p_skill_code,'effect_authorized',false);
   END IF;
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
 EXCEPTION
 WHEN serialization_failure OR deadlock_detected THEN RAISE;
 WHEN query_canceled OR lock_not_available THEN
   RETURN jsonb_build_object('status','TIMEOUT','blocking_code','STEP_LOADER_TIMEOUT');
 WHEN OTHERS THEN
   RETURN jsonb_build_object('status','BLOCKED',
     'parent_execution_id',p_execution_id,'skill_code',p_skill_code,
     'blocking_code',SQLSTATE,'error_message',left(SQLERRM,500),
     'selection_receipt',v_receipt,'effect_authorized',false,
     'next_action','REPAIR_AND_RESUME_SAME_STEP','continuation_allowed',false);
 END;
 IF v_out->>'status' IN ('BLOCKED','FAILED','SKILL_FAILED_AS_FINDING') THEN
   RETURN v_out||jsonb_build_object('status','BLOCKED',
     'parent_execution_id',p_execution_id,'selection_receipt',v_receipt,
     'effect_authorized',false,
     'next_action','REPAIR_AND_RESUME_SAME_STEP','continuation_allowed',false);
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
  family jsonb;
  target_kind text;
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

  target_kind:=upper(nullif(btrim(prior.evidence_payload#>>'{resolved_scope,target_type}'),''));
  IF target_kind IS NOT NULL AND EXISTS (
    SELECT FROM public.lf_skill_selector_policy_v1 p
    WHERE p.skill_code='INPUT_GOVERNANCE_CONTEXT_PACK' AND p.required_operation=e.operation_code
      AND p.enabled AND jsonb_typeof(p.applicability_contract->'target_types')='array'
      GROUP BY p.skill_code HAVING NOT bool_or((p.applicability_contract->'target_types') ? target_kind)
  ) THEN
    family:=jsonb_build_object('schema_version','LF_FAMILY_SOURCE_CATALOG_REFERENCE_V1',
      'status','SKIPPED','reason','TARGET_TYPE_NOT_APPLICABLE','target_type',target_kind,
      'execution_id',p_execution_id,'source_count',0,'sources','[]'::jsonb,'family_closure_verified',false);
  ELSE
    family:=public.lf_input_family_catalog_context_for_run_v1(p_execution_id);
    IF family->>'status'='SCREEN_NOT_RESOLVED' OR family IS NULL THEN
      RETURN jsonb_build_object('status','BLOCKED','blocking_code','SCREEN_NOT_RESOLVED',
        'next_action','RESOLVE_SCREEN_AND_RETRY_SAME_STEP','server_validated',false,'family_reuse_catalog',family);
    END IF;
  END IF;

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
    'family_reuse_catalog',family,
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
CREATE OR REPLACE FUNCTION public.lf_profile_native_bridge_prepare_v1(p_execution_id text, p_source_revision text, p_source_digest text, p_actor_execution_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  e public.lf_operation_execution%rowtype;
  v_handoff jsonb;
  v_valid jsonb;
  v_actor text;
  v_slug text;
  v_source_ref text;
  v_existing text;
  v_step jsonb;
  v_input jsonb;
  v_base_context jsonb;
  v_context jsonb;
  v_baseline jsonb;
  v_clean integer;
  v_policy_selection jsonb;
  v_ig_ticket jsonb;
  v_skill_plan jsonb;
  v_skill_item jsonb;
  v_route jsonb;
  v_skill_result jsonb;
  v_skill_findings jsonb:='[]'::jsonb;
  v_skill_receipts jsonb:='[]'::jsonb;
  v_skill_selection_findings jsonb:='[]'::jsonb;
  v_input_governance_findings jsonb:='[]'::jsonb;
  v_skill_input jsonb;
  v_skill_code text;
  v_skill_ig jsonb;
  v_selector_finding jsonb;
  v_late jsonb;
BEGIN
  IF nullif(btrim(coalesce(p_execution_id,'')),'') IS NULL
     OR coalesce(p_source_revision,'') !~ '^[0-9a-f]{40}$'
     OR coalesce(p_source_digest,'') !~ '^sha256:[0-9a-f]{64}$' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_SOURCE_BINDING_INVALID'
    );
  END IF;

  SELECT * INTO e
  FROM public.lf_operation_execution
  WHERE execution_id=p_execution_id FOR UPDATE;

  IF NOT FOUND
     OR e.operation_code<>'EJECUCION_PERFIL_LF'
     OR e.target_type<>'PERFIL'
     OR e.status<>'IN_PROGRESS'
     OR NOT COALESCE(
       (e.manifest->>'executor_mode'='GPT_NATIVE'
        AND e.manifest->>'executor_provider'='OPENAI_CHATGPT_NATIVE')
       OR (e.manifest->>'executor_mode'='CLAUDE_NATIVE'
        AND e.manifest->>'executor_provider'='ANTHROPIC_CLAUDE_NATIVE'),
       false) THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_EXECUTION_INVALID'
    );
  END IF;

  v_handoff:=e.manifest->'router_profile_handoff';
  v_valid:=public.lf_router_profile_execution_handoff_validate_v1(
    v_handoff,
    v_handoff->>'literal_request',
    e.target_code
  );
  IF (coalesce((v_valid->>'valid')::boolean,false) IS NOT TRUE
      AND NOT private.lf_existing_profile_read_v1(p_execution_id,v_handoff,v_valid)) THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_HANDOFF_INVALID',
      'handoff_validation',v_valid
    );
  END IF;

  SELECT metadata->>'profile_slug' INTO v_slug
  FROM public.lf_activos
  WHERE codigo_activo=e.target_code
    AND tipo_activo='PERFIL'
    AND archived_at IS NULL;

  IF nullif(v_slug,'') IS NULL
     OR nullif(e.target_repo,'') IS NULL
     OR nullif(e.target_path,'') IS NULL THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_PROFILE_SOURCE_UNRESOLVED'
    );
  END IF;

  v_actor:=coalesce(nullif(btrim(p_actor_execution_id),''),p_execution_id);
  v_source_ref:='github://'||e.target_repo||'@'||p_source_revision||'/'||e.target_path;

  SELECT status INTO v_existing
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id AND step_id='profile_resolve';

  IF v_existing IS NULL THEN
    v_step:=public.lf_record_profile_execution_step_v1(
      p_execution_id,
      'profile_resolve',
      'supabase://public.lf_activos/'||e.target_code,
      jsonb_build_object(
        'exact_profile_resolved',true,
        'codigo_activo',e.target_code,
        'profile_slug',v_slug
      ),
      v_actor
    );
    IF v_step->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' THEN
      RETURN v_step||jsonb_build_object('status','BLOCKED','blocking_code',
        coalesce(v_step->>'code','STEP_RECORDER_NOT_CLEAN'),'router_reentry_required',false);
    END IF;
  ELSIF v_existing<>'STEP_PASS_WITH_EVIDENCE' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_PROFILE_RESOLVE_NOT_CLEAN',
      'step_status',v_existing
    );
  END IF;

  SELECT status INTO v_existing
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id AND step_id='profile_source_read';

  IF v_existing IS NULL THEN
    v_step:=public.lf_record_profile_execution_step_v1(
      p_execution_id,
      'profile_source_read',
      v_source_ref,
      jsonb_build_object(
        'profile_source_ref',v_source_ref,
        'source_revision',p_source_revision,
        'profile_source_digest',p_source_digest,
        'profile_source_path',e.target_path
      ),
      v_actor
    );
    IF v_step->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' THEN
      RETURN v_step||jsonb_build_object('status','BLOCKED','blocking_code',
        coalesce(v_step->>'code','STEP_RECORDER_NOT_CLEAN'),'router_reentry_required',false);
    END IF;
  ELSIF v_existing<>'STEP_PASS_WITH_EVIDENCE' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_PROFILE_SOURCE_NOT_CLEAN',
      'step_status',v_existing
    );
  END IF;

  SELECT evidence_payload INTO v_input
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='input_validate'
    AND status='STEP_PASS_WITH_EVIDENCE';

  IF v_input IS NULL THEN
    BEGIN
      v_input:=public.lf_profile_execution_input_validate_v1(
      p_execution_id,
      v_handoff->>'literal_request',
      v_source_ref,
      v_handoff
    );
    EXCEPTION
      WHEN query_canceled OR lock_not_available THEN
        v_input:=jsonb_build_object('status','BLOCKED','blocking_code','STEP_LOADER_TIMEOUT');
      WHEN serialization_failure OR deadlock_detected THEN RAISE;
      WHEN OTHERS THEN
        v_input:=jsonb_build_object('status','BLOCKED','blocking_code','STEP_LOADER_EXCEPTION','sqlstate',SQLSTATE);
    END;

    IF coalesce(v_input->>'status','BLOCKED') IN ('BLOCKED','FAILED','ERROR','TIMEOUT')
       AND e.manifest->'gate2_auto_materialized'='true'::jsonb
       AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
       AND EXISTS (SELECT 1 FROM public.lf_operation_contracts oc
        WHERE oc.operation_code=e.operation_code AND oc.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
        AND (oc.allowed#>'{lifecycle,recorder}') @> '{"mode":"ENFORCED","scope":"GATE2_OIDC"}'::jsonb
        AND e.created_at >= (oc.allowed#>>'{lifecycle,recorder,from}')::timestamptz) THEN
      RETURN private.lf_record_loader_failure_v1(p_execution_id,'input_validate',v_actor,v_input);
    END IF;
    IF v_input->>'status' IS DISTINCT FROM 'READY' THEN
      IF v_input->>'status'='SCREEN_SELECTION_REQUIRED'
         AND v_input->>'next_action'='RUN_SCREEN_SEMANTIC_SELECTION_AND_SUBMIT'
         AND jsonb_typeof(v_input->'screen_selection_request')='object'
      THEN
        RETURN jsonb_build_object(
          'status','SCREEN_SELECTION_REQUIRED',
          'blocking_code',null,
          'execution_id',p_execution_id,
          'screen_selection_request',v_input->'screen_selection_request',
          'selection_mode','DETERMINISTIC_SHORTLIST_THEN_SEMANTIC',
          'semantic_selection_required',true,
          'submit_entrypoint','public.lf_profile_screen_selector_semantic_submit_v1',
          'submit_raw_entrypoint','public.lf_profile_screen_selector_semantic_submit_raw_v1',
          'next_action','SUBMIT_SCREEN_SELECTION_AND_RETRY_SAME_NATIVE_BRIDGE_PREPARE',
          'resume_via','EJECUCION_PERFIL_LF/input_validate',
          'router_reentry_required',false
        );
      END IF;


      RETURN jsonb_build_object(
        'status',coalesce(v_input->>'status','BLOCKED'),
        'blocking_code',coalesce(
          v_input->>'blocking_code',
          'BLOCK_PROFILE_NATIVE_BRIDGE_INPUT_VALIDATE_NOT_READY'
        ),
        'execution_id',p_execution_id,
        'input_validate',v_input,
        'router_reentry_required',false
      );
    END IF;


    -- Step40 executes all policy-selected READ_ONLY skills; never Router-owned.

    v_skill_plan:=public.lf_profile_execution_plan_for_run_v1(p_execution_id,NULL::jsonb);
    IF e.manifest->'skill_selection_decision' IS NULL
       AND v_skill_plan->>'skill_selection_status'='SKILL_SELECTION_PENDING_FINDING' THEN
      RETURN jsonb_build_object('status','SKILL_SELECTION_REQUIRED',
        'execution_id',p_execution_id,'operation_plan',v_skill_plan,
        'next_action','SUBMIT_SKILL_SELECTION','router_reentry_required',false);
    END IF;
    -- Content findings from the selector are part of Step40's evidence even
    -- when the plan is READY with zero skills. They are not a blocking gate.
    IF jsonb_typeof(v_skill_plan->'content_findings')='array' THEN
      FOR v_selector_finding IN
        SELECT value FROM jsonb_array_elements(v_skill_plan->'content_findings') LOOP
        v_skill_findings:=v_skill_findings||jsonb_build_array(
          v_selector_finding||jsonb_build_object(
            'skill_code','SKILL_SELECTION','status','SKILL_CONTENT_FINDING',
            'continuation_allowed',true,'production_authorized',false));
      END LOOP;
    END IF;
    -- Selected skills are optional to profile continuation. A missing/invalid
    -- skill plan produces an auditable READ_ONLY finding, never implicit skill
    -- execution or permission to write. Router/scope validation is unchanged.
    IF v_skill_plan->>'status'='SKILL_SELECTION_PENDING_FINDING'
       AND jsonb_typeof(v_skill_plan#>'{selection_receipt,required_skills}')='array' THEN
      -- Optional semantic choice is NOT automatically selected. Execute
      -- deterministic mandatory skills from verified DB policy while leaving
      -- optional selection as an auditable finding. No skill scope expansion.
      v_skill_findings:=v_skill_findings||jsonb_build_array(jsonb_build_object(
        'skill_code','OPTIONAL_SKILL_SELECTION',
        'status','SKILL_FAILED_AS_FINDING',
        'blocking_code','SKILL_OPTIONAL_SEMANTIC_DECISION_DEFERRED',
        'remediation_action','NATIVE_SEMANTIC_REVIEW_IN_GOVERNED_FOLLOWUP',
        'continuation_allowed',true,'production_authorized',false,
        'policy_receipt',v_skill_plan->'selection_receipt'));
      v_skill_plan:=v_skill_plan||jsonb_build_object(
        'status','READY',
        'skills',v_skill_plan#>'{selection_receipt,required_skills}',
        'selection_mode','REQUIRED_POLICY_WITH_OPTIONAL_DEFERRED');
    ELSIF v_skill_plan->>'status' IS DISTINCT FROM 'READY' OR jsonb_typeof(v_skill_plan->'skills') IS DISTINCT FROM 'array' THEN
      RETURN private.lf_profile_skill_route_v1(p_execution_id,'input_validate',v_actor,'SKILL_POLICY_SELECTION',
        CASE WHEN v_skill_plan->>'status' IN ('BUSINESS_DECISION_REQUIRED','HUMAN_DECISION_REQUIRED') THEN v_skill_plan
          ELSE jsonb_build_object('status','BLOCKED','blocking_code',coalesce(v_skill_plan->>'blocking_code','SKILL_POLICY_NOT_READY')) END);
    END IF;
    FOR v_skill_item IN SELECT x FROM jsonb_array_elements(v_skill_plan->'skills') x LOOP
      v_skill_code:=v_skill_item->>'skill_code';
      IF v_skill_item->>'effect'<>'READ_ONLY' THEN
        v_skill_receipts:=v_skill_receipts||jsonb_build_array(
          jsonb_build_object('skill_code',v_skill_code,'status','DEFERRED_NOT_STEP40',
             'effect_authorized',false));
        CONTINUE;
      END IF;
      IF public.lf_profile_native_spec_contract_v1(e.target_code,v_skill_code,v_handoff->>'channel') IS NOT NULL THEN
        v_skill_receipts:=v_skill_receipts||jsonb_build_array(jsonb_build_object('skill_code',v_skill_code,'status','DEFERRED_NATIVE_SPEC_REQUIRED','effect_authorized',false));
        CONTINUE;
      END IF;
      v_skill_input:=jsonb_build_object(
        'execution_id',p_execution_id,
        'request_text',v_handoff->>'literal_request',
        'profile_code',e.target_code,
        'scope',v_input->'resolved_scope',
        'consumer','CONTEXT_PACK',
        'pantalla_codigo',v_input#>>'{resolved_scope,resolved_screen_code}'
      );
      v_skill_result:=public.lf_profile_skill_invoke_selected_v1(
        p_execution_id,v_handoff->>'channel',v_skill_code,v_skill_input,e.manifest->'skill_selection_decision'
      );
      IF v_skill_result->>'status'='RUNTIME_REQUIRED' THEN
        v_ig_ticket:=public.lf_profile_skill_runtime_ticket_issue_v1(
          p_execution_id,v_skill_code,v_skill_input);
        IF v_ig_ticket->>'status'='AUTHORIZED' THEN
          RETURN jsonb_build_object(
            'status','SKILL_RUNTIME_REQUIRED','skill_code',v_skill_code,
            'execution_id',p_execution_id,'input_validate',v_input,
            'input_governance_runtime_request',jsonb_build_object(
              'transport','DIRECT_EDGE_INVOCATION',
              'runtime_orchestrator','SUPABASE_EDGE_FUNCTION:lf-profiles-governance-caller-v1',
              'runtime_slug',v_ig_ticket->>'runtime_slug',
              'request_headers',jsonb_build_object(
                'X-LF-Profile-Runtime-Ticket',v_ig_ticket->>'ticket'),
              'request_body',jsonb_build_object(
                'action','profile_skill_runtime_v1','execution_id',p_execution_id,
                'skill_code',v_skill_code) ||
                CASE WHEN v_skill_code='INPUT_GOVERNANCE_CONTEXT_PACK'
                     THEN jsonb_build_object('pantalla_id',v_ig_ticket->'pantalla_id')
                     ELSE '{}'::jsonb END,
              'terminal_statuses',jsonb_build_array('READY','BLOCKED','HUMAN_DECISION_REQUIRED','FAILED'),
              'continuation_statuses',jsonb_build_array('VALIDATOR_RESUME_REQUIRED'),
              'ticket_expires_at',v_ig_ticket->'expires_at',
              'queue_required',false,'polling_required',false),
            'next_action','INVOKE_SELECTED_SKILL_RUNTIME_AND_RETRY_SAME_BRIDGE',
            'router_reentry_required',false);
        END IF;
        v_skill_result:=jsonb_build_object('status','BLOCKED',
          'blocking_code',coalesce(v_ig_ticket->>'code','SKILL_RUNTIME_TICKET_NOT_AUTHORIZED'),
          'ticket_status',v_ig_ticket->>'status','skill_code',v_skill_code,
          'attempt_count',v_ig_ticket->'attempt_count',
          'remediation_action','INVESTIGATE_SKILL_RUNTIME_AND_RECURATE_SOURCES_GOVERNED',
          'continuation_allowed',false,'production_authorized',false);
      END IF;
      v_skill_receipts:=v_skill_receipts||jsonb_build_array(jsonb_build_object(
        'skill_code',v_skill_code,'result',v_skill_result));
      v_route:=private.lf_profile_skill_route_v1(p_execution_id,'input_validate',v_actor,v_skill_code,v_skill_result);
      IF v_route IS NOT NULL THEN RETURN v_route; END IF;
      IF v_skill_result->>'status'='SKIPPED' THEN CONTINUE; END IF;

      IF v_skill_code='INPUT_GOVERNANCE_CONTEXT_PACK' THEN
        v_skill_ig:=coalesce(v_skill_result#>'{output,input_governance}',
          v_skill_result->'input_governance','{}'::jsonb);
      END IF;
      IF v_skill_result->>'status' NOT IN ('READY','COMPLETED','SKIPPED','PASS') THEN
        v_skill_findings:=v_skill_findings||jsonb_build_array(jsonb_build_object(
           'skill_code',v_skill_code,'status','OBSERVATION',
           'continuation_allowed',true,
           'remediation_action',coalesce(v_skill_result->>'remediation_action',
             'REVIEW_SKILL_SOURCE_POLICY_AND_RETRY_GOVERNED'),
           'evidence_ref',v_skill_result->>'evidence_ref',
           'receipt',v_skill_result));
      END IF;
    END LOOP;

    SELECT coalesce(jsonb_agg(f.value),'[]'::jsonb)
      INTO v_skill_selection_findings
      FROM jsonb_array_elements(v_skill_findings) f
      WHERE f.value->>'skill_code' IN
        ('SKILL_SELECTION','OPTIONAL_SKILL_SELECTION','SKILL_POLICY_SELECTION');
    IF EXISTS (SELECT 1 FROM jsonb_array_elements(v_skill_receipts) r
               WHERE r.value->>'skill_code'='INPUT_GOVERNANCE_CONTEXT_PACK'
                 AND jsonb_typeof(r.value->'result')='object') THEN
      SELECT coalesce(jsonb_agg(f.value),'[]'::jsonb)
        INTO v_input_governance_findings
        FROM jsonb_array_elements(v_skill_findings) f
        WHERE f.value->>'skill_code'='INPUT_GOVERNANCE_CONTEXT_PACK';
      IF jsonb_typeof(v_skill_ig->'findings')='array' THEN
        v_input_governance_findings:=v_input_governance_findings||
          (v_skill_ig->'findings');
      END IF;
    END IF;
    v_input:=v_input||jsonb_build_object(
      'skill_selection_closed',true,
      'skill_selection_status',v_skill_plan->>'skill_selection_status',
      'skill_selection_plan_sha256',encode(extensions.digest(convert_to(v_skill_plan::text,'UTF8'),'sha256'),'hex'),
      'skill_selection_findings',v_skill_selection_findings,
      'input_governance_findings',v_input_governance_findings,
      'skill_execution_receipts',v_skill_receipts,
      'skill_findings',v_skill_findings,
      'analysis_scope',case when coalesce((e.manifest->>'governed_repair_write')::boolean,false) then 'GOVERNED_REPAIR' when jsonb_array_length(v_input_governance_findings)>0 then 'READ_ONLY_WITH_IG_FINDINGS' else 'READ_ONLY_PROFILE_VALIDATION' end,
      'input_governance',coalesce(v_skill_ig,'{}'::jsonb)
          ||jsonb_build_object('analysis_scope',
              case when coalesce((e.manifest->>'governed_repair_write')::boolean,false) then 'GOVERNED_REPAIR' when jsonb_array_length(v_input_governance_findings)>0 then 'READ_ONLY_WITH_IG_FINDINGS' else 'READ_ONLY_PROFILE_VALIDATION' end,
              'production_authorized',false,'promotion_authorized',false),
      'production_authorized',false,'promotion_authorized',false,
      'ig_security_clearance',false,
      'mutation_authorized',coalesce((e.manifest->>'governed_repair_write')::boolean,false),
      'allowed_actions',jsonb_build_array('ANALYZE','PROPOSE','VALIDATE','REPORT')
    );
    v_step:=public.lf_record_profile_execution_step_v1(
      p_execution_id,
      'input_validate',
      'supabase://public.lf_profile_execution_input_validate_v1/'||p_execution_id,
      v_input,
      v_actor
    );
    IF v_step->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' THEN
      RETURN v_step||jsonb_build_object('status','BLOCKED','blocking_code',
        coalesce(v_step->>'code','STEP_RECORDER_NOT_CLEAN'),'router_reentry_required',false);
    END IF;

  END IF;

  -- Reconcile a semantic choice made after Step40 was persisted, before Step50.
  -- The old Step40 PASS is never rewritten. The new receipt is append-only.
  v_late:=public.lf_profile_skill_reconcile_late_v1(p_execution_id);
  IF v_late->>'status' IN ('SKILL_RUNTIME_REQUIRED','HUMAN_DECISION_REQUIRED') OR v_late ? 'd07_step_recovery' OR v_late ? 'owner_question' THEN RETURN v_late; END IF;
  IF v_late->>'status'<>'READY' THEN
    RETURN jsonb_build_object('status','BLOCKED',
      'blocking_code',coalesce(v_late->>'blocking_code','SKILL_LATE_RECONCILIATION_INVALID'),
      'late_skill_reconciliation',v_late);
  END IF;

  SELECT evidence_payload INTO v_context
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='context_admission'
    AND status='STEP_PASS_WITH_EVIDENCE';

  IF v_context IS NULL THEN
    BEGIN
      v_base_context:=public.lf_profile_execution_context_admission_v1(p_execution_id);
    EXCEPTION
      WHEN query_canceled OR lock_not_available THEN
        v_base_context:=jsonb_build_object('status','BLOCKED','blocking_code','STEP_LOADER_TIMEOUT');
      WHEN serialization_failure OR deadlock_detected THEN RAISE;
      WHEN OTHERS THEN
        v_base_context:=jsonb_build_object('status','BLOCKED','blocking_code','STEP_LOADER_EXCEPTION','sqlstate',SQLSTATE);
    END;
    IF coalesce(v_base_context->>'status','BLOCKED') IN ('BLOCKED','FAILED','ERROR','TIMEOUT')
       AND e.manifest->'gate2_auto_materialized'='true'::jsonb
       AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
       AND EXISTS (SELECT 1 FROM public.lf_operation_contracts oc
        WHERE oc.operation_code=e.operation_code AND oc.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
        AND (oc.allowed#>'{lifecycle,recorder}') @> '{"mode":"ENFORCED","scope":"GATE2_OIDC"}'::jsonb
        AND e.created_at >= (oc.allowed#>>'{lifecycle,recorder,from}')::timestamptz) THEN
      RETURN private.lf_record_loader_failure_v1(p_execution_id,'context_admission',v_actor,v_base_context);
    END IF;
    IF v_base_context->>'status' IS DISTINCT FROM 'READY' THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code',coalesce(
          v_base_context->>'blocking_code',
          'BLOCK_PROFILE_NATIVE_BRIDGE_BASE_CONTEXT_NOT_READY'
        ),
        'base_context',v_base_context
      );
    END IF;

    BEGIN
      v_context:=public.lf_profile_execution_channel_context_v1(
      p_execution_id,
      v_base_context,
      v_handoff
    );
    EXCEPTION
      WHEN query_canceled OR lock_not_available THEN
        v_context:=jsonb_build_object('status','BLOCKED','blocking_code','STEP_LOADER_TIMEOUT');
      WHEN serialization_failure OR deadlock_detected THEN RAISE;
      WHEN OTHERS THEN
        v_context:=jsonb_build_object('status','BLOCKED','blocking_code','STEP_LOADER_EXCEPTION','sqlstate',SQLSTATE);
    END;
    IF coalesce(v_context->>'status','BLOCKED') IN ('BLOCKED','FAILED','ERROR','TIMEOUT')
       AND e.manifest->'gate2_auto_materialized'='true'::jsonb
       AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
       AND EXISTS (SELECT 1 FROM public.lf_operation_contracts oc
        WHERE oc.operation_code=e.operation_code AND oc.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
        AND (oc.allowed#>'{lifecycle,recorder}') @> '{"mode":"ENFORCED","scope":"GATE2_OIDC"}'::jsonb
        AND e.created_at >= (oc.allowed#>>'{lifecycle,recorder,from}')::timestamptz) THEN
      RETURN private.lf_record_loader_failure_v1(p_execution_id,'context_admission',v_actor,v_context);
    END IF;
    IF v_context->>'status' IS DISTINCT FROM 'READY' THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code',coalesce(
          v_context->>'blocking_code',
          'BLOCK_PROFILE_NATIVE_BRIDGE_CHANNEL_CONTEXT_NOT_READY'
        ),
        'channel_context',v_context
      );
    END IF;

    v_step:=public.lf_record_profile_execution_step_v1(
      p_execution_id,
      'context_admission',
      v_context->>'context_receipt_ref',
      v_context,
      v_actor
    );
    IF v_step->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' THEN
      RETURN v_step||jsonb_build_object('status','BLOCKED','blocking_code',
        coalesce(v_step->>'code','STEP_RECORDER_NOT_CLEAN'),'router_reentry_required',false);
    END IF;
  END IF;

  SELECT evidence_payload INTO v_baseline
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='research_baseline_freeze'
    AND status='STEP_PASS_WITH_EVIDENCE';

  IF v_baseline IS NULL THEN
    v_baseline:=public.lf_profile_execution_research_baseline_v1(
      p_execution_id,
      NULL,
      v_actor
    );
    IF coalesce(v_baseline->>'outcome','') NOT IN (
         'STEP_RECORDED',
         'STEP_ALREADY_RECORDED'
       )
       AND NOT EXISTS(
         SELECT 1
         FROM public.lf_operation_execution_steps
         WHERE execution_id=p_execution_id
           AND step_id='research_baseline_freeze'
           AND status='STEP_PASS_WITH_EVIDENCE'
       ) THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_BASELINE_NOT_READY',
        'baseline_result',v_baseline
      );
    END IF;

    SELECT evidence_payload INTO v_baseline
    FROM public.lf_operation_execution_steps
    WHERE execution_id=p_execution_id
      AND step_id='research_baseline_freeze'
      AND status='STEP_PASS_WITH_EVIDENCE';
  END IF;

  SELECT count(*) INTO v_clean
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND status='STEP_PASS_WITH_EVIDENCE';

  IF v_clean<>7 THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_PRE_MODEL_STEP_COUNT',
      'clean_step_count',v_clean,
      'expected_clean_step_count',7
    );
  END IF;

  v_policy_selection:=public.lf_profile_policy_selection_prepare_v1(p_execution_id);

  IF v_policy_selection->>'status'<>'READY' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code',coalesce(v_policy_selection->>'blocking_code','BLOCK_PROFILE_POLICY_SELECTION_PREPARE_FAILED'),
      'policy_selection',v_policy_selection
    );
  END IF;

  RETURN jsonb_build_object(
    'status','NATIVE_MODEL_INPUT_READY',
    'execution_id',p_execution_id,
    'operation_code','EJECUCION_PERFIL_LF',
    'profile_code',e.target_code,
    'profile_slug',v_slug,
    'profile_source_ref',v_source_ref,
    'profile_source_digest',p_source_digest,
    'literal_request',v_handoff->>'literal_request',
    'input_governance',v_input->'input_governance',
    'late_skill_findings',v_late->'findings',
    'late_skill_execution_receipts',v_late->'receipts',
    'ig_open_work',public.lf_profile_ig_open_work_v1(p_execution_id),
    'ig_open_work_count',jsonb_array_length(public.lf_profile_ig_open_work_v1(p_execution_id)),
    'ig_open_work_response_contract',jsonb_build_object(
      'required',jsonb_array_length(public.lf_profile_ig_open_work_v1(p_execution_id))>0,
      'output_field',public.lf_profile_ig_open_work_output_field_v2(e.target_code,NULL::jsonb),
      'coverage','EXACT_ONE_RESPONSE_PER_FAMILY',
      'allowed_statuses',jsonb_build_array(
        'RESUELTA','NO_CORRESPONDE','DEPENDENCIA','DECISIÓN_REQUERIDA'
      ),
      'resolved_requires_evidence',true,
      'dependency_or_decision_requires_next_action',true
    ),
    'context_receipt_ref',v_context->>'context_receipt_ref',
    'context_receipt_digest',v_context->>'context_receipt_digest',
    'context_capsule',v_context->'context_capsule',
    'research_baseline',v_baseline,
    'policy_resolution_mode','DETERMINISTIC_SHORTLIST_THEN_SEMANTIC',
    'policy_selection_request',v_policy_selection,
    'repair_execution_authority',
      e.manifest->'repair_execution_authority',
    'execution_write_mode',
      case
        when coalesce((e.manifest->>'governed_repair_write')::boolean,false)
          then 'GOVERNED_REPAIR_WRITE'
        else 'READ_ONLY'
      end,
    'clean_step_count',v_clean,
    'next_step','execute_profile',
    'next_action',CASE WHEN EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(v_late->'findings','[]'::jsonb)) x WHERE x->>'finding_code'='SKILL_NATIVE_SPEC_REQUIRED') THEN 'PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT' WHEN e.manifest->>'executor_mode'='CLAUDE_NATIVE' THEN 'EXECUTE_PROFILE_IN_CURRENT_CLAUDE_NATIVE_CONTEXT' ELSE 'EXECUTE_PROFILE_IN_CURRENT_GPT_NATIVE_CONTEXT' END,
    'semantic_judge_after_output','INDEPENDENT_CONTEXT_REQUIRED',
    'router_reentry_required',false
  );
END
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
 v_route jsonb;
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
 IF v_plan->>'status' IS DISTINCT FROM 'READY' OR jsonb_typeof(v_plan->'skills') IS DISTINCT FROM 'array' THEN
   RETURN private.lf_profile_skill_route_v1(p_execution_id,'context_admission',p_execution_id,'SKILL_POLICY_SELECTION',
     CASE WHEN v_plan->>'status' IN ('BUSINESS_DECISION_REQUIRED','HUMAN_DECISION_REQUIRED') THEN v_plan
       ELSE jsonb_build_object('status','BLOCKED','blocking_code',coalesce(v_plan->>'blocking_code','SKILL_POLICY_NOT_READY')) END);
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
   EXCEPTION WHEN serialization_failure OR deadlock_detected THEN RAISE; WHEN OTHERS THEN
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
   v_route:=private.lf_profile_skill_route_v1(p_execution_id,'context_admission',p_execution_id,v_skill_code,v_out);
   IF v_route IS NOT NULL THEN RETURN v_route; END IF;
   v_terminal_status:=CASE WHEN v_out->>'status' IN ('COMPLETED','READY','PASS','SKIPPED')
        THEN v_out->>'status' ELSE 'OBSERVATION' END;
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
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text; expected text;
 records jsonb := $lessons$[
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-S",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "source_context": "Harness S · selección de skills y context_admission",
    "codigo": "HARNESS-SKILL-SCOPE-001",
    "titulo": "Gobernanza de pantalla aplicada fuera de alcance",
    "patron": "SKILL_IG_PROFILE_SCOPE_INVALID",
    "descripcion": "72 contextos con SCREEN_NOT_RESOLVED y PASS. 15 recibos de IG fuera de alcance y tres fallos J18.",
    "causa_raiz": "El selector global consumía la skill sin contrastar el tipo del objetivo. La admisión adjuntaba el catálogo a todos los objetivos.",
    "prevencion": "Comparar resolved_scope.target_type con applicability_contract.target_types antes de invocar. Conservar SKIPPED sin atribuir cierre de familia.",
    "validacion": "En un módulo verificar omisión sin ticket. En pantalla sin resolver verificar BLOCK y orden en el mismo paso.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045",
    "evidencia": "E6FDA4B8EA534239A1B30B41 y 70EA06C6F9368574E4615EA9, MODULE. PG17 skill_scope_pg17.sql con puertos aislados."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-S",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "source_context": "Harness S · selección de skills y context_admission",
    "codigo": "HARNESS-SKILL-ROUTE-001",
    "titulo": "Buena práctica de recuperación de skills en el paso original",
    "patron": "SKILL_FAILED_AS_FINDING",
    "descripcion": "72 contextos con SCREEN_NOT_RESOLVED y PASS. 15 recibos de IG fuera de alcance y tres fallos J18.",
    "causa_raiz": "La conversión incondicional a hallazgo de lectura permitía pasar errores técnicos.",
    "prevencion": "Separar observación explícita, decisión de negocio con plazo y error reparable. Mantener execution_id, cursor, presupuesto y recibos al reanudar.",
    "validacion": "Repetir PG17 con fallo de fuente, respuesta corregida y vencimiento. Verificar OFFERED y comprobar STEP_REVALIDATED en la próxima recurrencia productiva.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045",
    "evidencia": "E6FDA4B8EA534239A1B30B41 y 70EA06C6F9368574E4615EA9, MODULE. PG17 skill_scope_pg17.sql con puertos aislados."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_profile_skill_scope_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_SKILL_SCOPE_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   item:=item||jsonb_build_object('pr','#'||(SELECT manifest->>'pr' FROM public.lf_operation_execution WHERE execution_id=tr));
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
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_SKILL_SCOPE_EKB_WRITER_REJECTED:%',code0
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
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_SKILL_SCOPE_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
