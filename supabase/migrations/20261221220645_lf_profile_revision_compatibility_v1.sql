-- #6366 / #6367. Only read continuation, never admission or authority.
BEGIN;
SET LOCAL search_path TO public,pg_catalog;
DO $guard$
DECLARE failures text[];
BEGIN
 SELECT array_agg('Rebase and review '||sig) INTO failures
 FROM (VALUES
 ('private.lf_d06_validation_plan_v1(text,text,text)','8db44849193153f1f0f04ce24b11890fc7bd499f1a8395df6eb70142a68c6332'),
 ('public.lf_execution_continuation_decide_v1(text)','10cce63ada86d3f7059b6932ca9e58660749f5640819f685b6eb6db5b176f607'),
 ('public.lf_execution_step_transition_check_v1(text,text,text,jsonb)','5bb8645b766db147d437a870d4984b1c7899d2b364f2ef2e118f5a6082c969f9'),
 ('private.lf_harness_build_identity_v1(public.lf_operation_execution,private.lf_harness_shadow_scope_v1,text,jsonb)','928d72f21dc23dc8f78def99cde65a9434b0c75b228c4fb3e3b4564f7389db62'),
 ('private.lf_harness_normative_calculate_pinned_v1(text,text,jsonb,jsonb,jsonb)','3dc01e61991f68ee9935e5fd4f8b9e0bc3459bb75d805a62d2146254fed1322d'),
 ('public.lf_profile_execution_canonical_read_judge_v1(text)','5684f7a4827b35a1b83cfb5437f42f14a201bb7df55ee2c33983d590ae1c0471'),
 ('public.lf_profile_execution_channel_context_lf_v1(text,jsonb,jsonb)','e7adf8b30a689c806142b10d70dc8cfad9b6e831b6ab0eee69573710c97e7d25'),
 ('public.lf_profile_execution_channel_context_v1(text,jsonb,jsonb)','f646c1b378cfcd2aa6fc9254d3e5422aa95eca22c1c11d6fcc87e7e825b921d8'),
 ('public.lf_profile_execution_input_validate_v1(text,text,text,jsonb)','44a6439a81f904ac4f533217af658b137de512b6b56ee6fc69784a242e32e9b2'),
 ('public.lf_profile_native_bridge_prepare_v1(text,text,text,text)','46aada79179d0b1ed53d21552812e49b091845da425ce0d21a5897f293e5c8f2'),
 ('public.lf_profile_screen_selector_semantic_submit_v1(text,jsonb,text)','6728c3500c30ddb4d916b78b02eebb501e33785dd40b64904b528d7329c79d61'),
 ('private.lf_recorder_revision_matches_v1(text,text,text)','1da4b2c72345d80cd7b0497972ec9779c9adc8b0758db94b8d103bc807153ed6'),
 ('public.lf_router_profile_execution_handoff_validate_v1(jsonb,text,text)','96e7da14b042f6790cbacb1b2cefc6b952e13fc7667ff74c2b05e4d9cf2242f5')
 ) f(sig,sha) WHERE encode(sha256(convert_to(pg_get_functiondef(to_regprocedure(sig)),'UTF8')),'hex') IS DISTINCT FROM sha;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION '%',failures; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION private.lf_recorder_revision_matches_v1(p_id text,p_pin text,p_current text)
RETURNS boolean LANGUAGE plpgsql STABLE SET search_path TO pg_catalog AS $match$
DECLARE e public.lf_operation_execution%ROWTYPE; admission private.lf_execution_pins_v1;
 steps private.lf_execution_pins_v1; owner0 private.lf_execution_pins_v1; scope0 private.lf_execution_pins_v1;
BEGIN
 IF coalesce(p_pin,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_current,'') !~ '^[0-9a-f]{64}$' THEN RETURN false; END IF;
 
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_id;
 IF p_pin=p_current THEN
   IF NOT FOUND THEN RETURN false; END IF;
   IF e.operation_code='EJECUCION_PERFIL_LF' AND e.manifest->'gate2_auto_materialized'='true'::jsonb THEN
     RETURN public.lf_qualification_current_v1('OPERATION',e.operation_code,p_current) IS TRUE
       AND (private.lf_execution_pin_current_v1(p_id,'OPERATION_REVISION')).pin_sha256 IS NOT DISTINCT FROM p_pin;
   END IF;
   RETURN true;
 END IF;
 IF NOT FOUND OR e.status IS DISTINCT FROM 'IN_PROGRESS' OR e.operation_code IS DISTINCT FROM 'EJECUCION_PERFIL_LF'
    OR e.manifest->'gate2_auto_materialized' IS DISTINCT FROM 'true'::jsonb
    OR e.manifest->>'governed_caller_method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
    OR e.manifest->>'caller_repository' IS DISTINCT FROM e.target_repo
    OR nullif(e.manifest->>'caller_workflow_ref','') IS NULL
    OR p_current IS DISTINCT FROM public.lf_operation_revision_sha256_v1(e.operation_code)
    OR public.lf_qualification_current_v1('OPERATION',e.operation_code,p_current) IS NOT TRUE
 THEN RETURN false; END IF;
 admission:=private.lf_execution_pin_current_v1(p_id,'OPERATION_REVISION');
 steps:=private.lf_execution_pin_current_v1(p_id,'STEP_CONTRACT_SET');
 owner0:=private.lf_execution_pin_current_v1(p_id,'OWNER_LANE');
 scope0:=private.lf_execution_pin_current_v1(p_id,'EFFECT_SCOPE');
 -- No call through D07 here: D07 itself consumes the continuation decision.
 IF admission.pin_key IS DISTINCT FROM e.operation_code OR admission.pin_sha256 IS DISTINCT FROM p_pin
    OR admission.pinned_at IS NULL OR steps.pin_sha256 IS NULL OR scope0.pin_sha256 IS NULL
    OR steps.pin_payload->'steps' IS DISTINCT FROM private.lf_step_contract_set_v1(e.operation_code)
    OR steps.pin_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(steps.pin_payload->'steps')
    OR scope0.pin_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(private.lf_effect_scope_v1(e))
    OR owner0.pin_key IS DISTINCT FROM private.lf_execution_lane_v1(p_id)
    OR coalesce(owner0.pin_key,'') NOT IN ('GPT_NATIVE','CLAUDE_NATIVE')
    OR owner0.pin_payload->>'owner' IS DISTINCT FROM p_id
    OR owner0.pin_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_object('lane',owner0.pin_key,'owner',p_id))
 THEN RETURN false; END IF;
 -- Only the legacy pair established by the two successful Train receipts.
 -- The PR numbers identify provenance, never the hashes being compared.
 RETURN EXISTS (
   SELECT 1 FROM public.lf_qualification_receipts before0
   JOIN public.lf_qualification_receipts after0 ON after0.subject_code=before0.subject_code
   JOIN public.lf_operation_execution t0 ON before0.created_by_execution_id='EXEC-D06-GATE2-TRAIN-'||(t0.manifest->>'train_run_id')
   JOIN public.lf_operation_execution t1 ON after0.created_by_execution_id='EXEC-D06-REPINS-TRAIN-'||(t1.manifest->>'train_run_id')
   WHERE before0.subject_type='OPERATION' AND after0.subject_type='OPERATION'
    AND before0.subject_code=e.operation_code AND before0.revision_sha256=p_pin AND after0.revision_sha256=p_current
    AND before0.invalidated_at IS NULL AND after0.invalidated_at IS NULL
    AND admission.pinned_at BETWEEN before0.qualified_at AND after0.qualified_at
    AND t0.operation_code='ACTUALIZACION_DB_LF' AND t1.operation_code=t0.operation_code
    AND t0.target_repo=e.target_repo AND t1.target_repo=e.target_repo
    AND t0.manifest->>'producer'='lf-migration-merge-train' AND t1.manifest->>'producer'='lf-migration-merge-train'
    AND t0.status='COMPLETED' AND t1.status='COMPLETED'
    AND t0.manifest->>'pr'='6341' AND t1.manifest->>'pr'='6366'
    AND t0.target_code='20261221184600_lf_d06_gate2_enforcement_v1'
    AND t1.target_code='20261221215431_lf_d06_recorder_pin_successor_v1'
 ) OR EXISTS (
   SELECT FROM private.lf_component_activations_v1 a
   JOIN private.lf_component_succession_v1 s ON s.predecessor_activation_id=a.activation_id
   JOIN private.lf_component_activations_v1 b ON b.activation_id=s.successor_activation_id
   WHERE a.component_type='OPERATION' AND b.component_type=a.component_type
    AND a.component_code=e.operation_code AND b.component_code=a.component_code
    AND b.consumer_scope=a.consumer_scope AND s.disposition='COMPATIBLE'
    AND a.revision_sha256=p_pin AND b.revision_sha256=p_current
    AND private.lf_component_pin_valid_v1(a.activation_id)
    AND private.lf_component_activation_current_v1(b.activation_id)
 );
END
$match$;
-- The current Router verdict stays unchanged. A previously admitted read
-- can continue only on the exact sealed handoff and a verified successor.
CREATE FUNCTION private.lf_existing_profile_read_v1(p_id text, h jsonb, verdict jsonb)
RETURNS boolean LANGUAGE sql STABLE SET search_path TO pg_catalog AS $read$
 SELECT EXISTS (
 SELECT FROM public.lf_operation_execution e
 JOIN public.lf_operation_execution_steps s ON s.execution_id=e.execution_id AND s.step_id='router'
 WHERE e.execution_id=p_id AND e.status='IN_PROGRESS' AND e.operation_code='EJECUCION_PERFIL_LF'
   AND verdict='{"valid":false,"code":"PROFILE_HANDOFF_OPERATION_REVISION_STALE"}'::jsonb
   AND e.manifest->'router_profile_handoff'=h AND e.target_code=h->>'profile_code'
   AND e.manifest @> '{"no_write":true,"governed_repair_write":false}'::jsonb
   AND h->'effect_authority'='false'::jsonb AND h#>'{router_authorization_receipt,effect_authority}'='false'::jsonb
   AND (h->'repair_execution_authority' IS NULL OR h->'repair_execution_authority'='null'::jsonb)
   AND s.status='STEP_PASS_WITH_EVIDENCE' AND s.evidence_payload#>'{trust_validation,valid}'='true'::jsonb
   AND s.evidence_payload->>'handoff_fingerprint_sha256'=h->>'fingerprint_sha256'
   AND s.evidence_payload->'router_authorization_receipt'=h->'router_authorization_receipt'
   AND h->>'operation_revision_sha256'=h#>>'{router_authorization_receipt,operation_revision_sha256}'
   AND h->>'operation_revision_sha256'=(private.lf_execution_pin_current_v1(p_id,'OPERATION_REVISION')).pin_sha256
   AND private.lf_recorder_revision_matches_v1(p_id,h->>'operation_revision_sha256',
       public.lf_operation_revision_sha256_v1(e.operation_code))
 )
$read$;
REVOKE ALL ON FUNCTION private.lf_existing_profile_read_v1(text,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;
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
    ELSIF v_skill_plan->>'status'<>'READY' THEN
      v_skill_findings:=v_skill_findings||jsonb_build_array(jsonb_build_object(
        'skill_code','SKILL_POLICY_SELECTION',
        'status','SKILL_FAILED_AS_FINDING',
        'blocking_code',coalesce(v_skill_plan->>'blocking_code','SKILL_POLICY_NOT_READY'),
        'remediation_action','REPAIR_PROFILE_SKILL_POLICY_AND_RERUN_SKILL',
        'continuation_allowed',true,'production_authorized',false,
        'policy_receipt',v_skill_plan));
      v_skill_plan:=jsonb_build_object('status','READY','skills','[]'::jsonb);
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
        v_skill_result:=jsonb_build_object('status','SKILL_FAILED_AS_FINDING',
          'blocking_code',coalesce(v_ig_ticket->>'code','SKILL_RUNTIME_TICKET_NOT_AUTHORIZED'),
          'ticket_status',v_ig_ticket->>'status','skill_code',v_skill_code,
          'attempt_count',v_ig_ticket->'attempt_count',
          'remediation_action','INVESTIGATE_SKILL_RUNTIME_AND_RECURATE_SOURCES_GOVERNED',
          'continuation_allowed',true,'production_authorized',false);
      END IF;
      v_skill_receipts:=v_skill_receipts||jsonb_build_array(jsonb_build_object(
        'skill_code',v_skill_code,'result',v_skill_result));
      IF v_skill_code='INPUT_GOVERNANCE_CONTEXT_PACK' THEN
        v_skill_ig:=coalesce(v_skill_result#>'{output,input_governance}',
          v_skill_result->'input_governance','{}'::jsonb);
        IF v_skill_result->>'status' NOT IN ('READY','COMPLETED','SKIPPED','PASS') THEN
          -- IG is only a policy-selected READ_ONLY skill; its failure is a
          -- finding, not a success claim or a gate for Step45/50/70/80.
          v_skill_ig:=v_skill_ig||jsonb_build_object(
            'status','BLOCKED',
            'blocking_code',coalesce(v_skill_result->>'blocking_code',
                                     v_skill_result->>'status','IG_SKILL_NOT_READY'),
            'continuation_allowed',true,
            'remediation_action',coalesce(v_skill_result->>'remediation_action',
              'RECURATE_IG_FROM_CURRENT_CANONICAL_SOURCES'),
            'production_authorized',false,'promotion_authorized',false);
        END IF;
      END IF;
      IF v_skill_result->>'status' NOT IN ('READY','COMPLETED','SKIPPED','PASS') THEN
        v_skill_findings:=v_skill_findings||jsonb_build_array(jsonb_build_object(
           'skill_code',v_skill_code,'status','SKILL_FAILED_AS_FINDING',
           'blocking_code',coalesce(v_skill_result->>'blocking_code',
                                     v_skill_result->>'status','SKILL_FAILED'),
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
  IF v_late->>'status'='SKILL_RUNTIME_REQUIRED' THEN RETURN v_late; END IF;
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
$function$;
CREATE OR REPLACE FUNCTION public.lf_profile_execution_channel_context_lf_v1(p_execution_id text, p_base_context jsonb, p_handoff jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions', 'lf_ops', 'lf_design'
AS $function$
DECLARE
  v_valid jsonb;
  v_pc jsonb;
  v_capsule jsonb;
  v_bytes bigint;
  v_tokens bigint;
  v_soft bigint;
  v_hard bigint;
  v_status text;
  v_event_id bigint;
  v_budget_event_id bigint;
  v_digest text;
  v_task_intent text;
  v_ig_requirement text;
  v_screen_id integer;
  v_screen_code text;
  v_screen_name text;
  v_screen_status text;
  v_screen_version text;
  v_module_code text;
  v_shell_code text;
  v_direct_rules jsonb:='[]'::jsonb;
  v_category_counts jsonb:='{}'::jsonb;
  v_effective_rule_count integer:=0;
  v_product_scope jsonb;
  v_screen_selection_result jsonb;
  v_screen_selection_request jsonb;
  v_screen_selection_validation jsonb;
BEGIN
  v_valid:=public.lf_router_profile_execution_handoff_validate_v1(
    p_handoff,
    p_handoff->>'literal_request',
    p_handoff->>'profile_code'
  );
  IF (coalesce((v_valid->>'valid')::boolean,false) IS NOT TRUE
      AND NOT private.lf_existing_profile_read_v1(p_execution_id,p_handoff,v_valid)) THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_CHANNEL_CONTEXT_HANDOFF_INVALID',
      'handoff_validation',v_valid,
      'server_validated',false
    );
  END IF;

  IF p_handoff->>'channel'<>'PRODUCTO' THEN
    RETURN p_base_context||jsonb_build_object(
      'channel_context_mode','NOT_REQUIRED',
      'channel',p_handoff->>'channel'
    );
  END IF;

  v_task_intent:=upper(coalesce(
    p_handoff#>>'{semantic_request,router_action_binding,profile_task_intent}',
    ''
  ));
  v_ig_requirement:=upper(coalesce(
    p_handoff#>>'{semantic_request,router_action_binding,input_governance_requirement}',
    ''
  ));

  v_product_scope:=coalesce(p_handoff->'scope','{}'::jsonb);

  IF v_ig_requirement='REQUIRED_BY_TASK'
     AND upper(coalesce(p_handoff#>>'{scope,target_type}',''))='PANTALLA' THEN

    SELECT manifest->'screen_selection_result'
      INTO v_screen_selection_result
    FROM public.lf_operation_execution
    WHERE execution_id=p_execution_id
      AND operation_code='EJECUCION_PERFIL_LF'
      AND status='IN_PROGRESS';

    v_screen_selection_request:=public.lf_profile_screen_selector_semantic_prepare_v1(
      p_handoff->>'literal_request',
      p_handoff->'scope'
    );

    IF v_screen_selection_result IS NULL
       OR jsonb_typeof(v_screen_selection_result)<>'object' THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_SCREEN_SELECTION_MISSING',
        'server_validated',false
      );
    END IF;

    v_screen_selection_validation:=public.lf_profile_screen_selector_semantic_validate_v1(
      v_screen_selection_request,
      v_screen_selection_result
    );

    IF v_screen_selection_validation->>'status'<>'VALID'
       OR v_screen_selection_result->>'decision'<>'SELECTED'
       OR nullif(v_screen_selection_result->>'selected_screen_code','') IS NULL THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_SCREEN_SELECTION_INVALID',
        'screen_selection_validation',v_screen_selection_validation,
        'server_validated',false
      );
    END IF;

    v_product_scope:=v_product_scope||jsonb_build_object(
      'target_hint',v_screen_selection_result->>'selected_screen_code',
      'resolution_status','RESOLVED',
      'resolved_screen_code',v_screen_selection_result->>'selected_screen_code',
      'resolution_method','DETERMINISTIC_SHORTLIST_THEN_SEMANTIC'
    );
  END IF;

  -- A validated screen-selection receipt is the Product channel subject.
  -- Never re-extract a competing screen from the whole phrase (which may
  -- mention related screens); retain the compact canonical rule read.
  IF (v_task_intent='READ_PRODUCT_DEFINITION'
      AND v_ig_requirement='NOT_REQUIRED_CANONICAL_READ')
     OR (v_screen_selection_result->>'decision'='SELECTED'
         AND v_screen_selection_validation->>'status'='VALID'
         AND upper(coalesce(p_handoff#>>'{scope,target_type}',''))='PANTALLA') THEN

    SELECT p.id,p.codigo,p.nombre,p.estado,p.version,p.module_code,m.app_shell_code
      INTO v_screen_id,v_screen_code,v_screen_name,v_screen_status,v_screen_version,
           v_module_code,v_shell_code
    FROM lf_ops.pantallas p
    JOIN lf_ops.modulos m ON m.module_code=p.module_code
    WHERE p.activa
      AND (
        upper(p.codigo)=upper(coalesce(
          v_screen_selection_result->>'selected_screen_code',
          p_handoff#>>'{scope,target_hint}',''))
        OR upper(p.nombre)=upper(coalesce(
          v_screen_selection_result->>'selected_screen_code',
          p_handoff#>>'{scope,target_hint}',''))
      );

    IF v_screen_id IS NULL THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_PRODUCT_CANONICAL_READ_SUBJECT_NOT_RESOLVED',
        'target_hint',p_handoff#>>'{scope,target_hint}',
        'server_validated',false
      );
    END IF;

    SELECT coalesce(
      jsonb_agg(
        jsonb_build_array(r.codigo,r.titulo,r.estado)
        ORDER BY r.categoria,r.codigo
      ),
      '[]'::jsonb
    )
      INTO v_direct_rules
    FROM lf_ops.reglas_pantallas rp
    JOIN lf_ops.v_reglas_compat_v1 r ON r.id=rp.regla_id
    WHERE rp.pantalla_id=v_screen_id;

    SELECT coalesce(jsonb_object_agg(q.categoria,q.cnt ORDER BY q.categoria),'{}'::jsonb)
      INTO v_category_counts
    FROM (
      SELECT r.categoria,count(*)::integer cnt
      FROM lf_ops.reglas_pantallas rp
      JOIN lf_ops.v_reglas_compat_v1 r ON r.id=rp.regla_id
      WHERE rp.pantalla_id=v_screen_id
      GROUP BY r.categoria
    ) q;

    SELECT jsonb_array_length(coalesce(sc.contract->'rules','[]'::jsonb))
      INTO v_effective_rule_count
    FROM lf_ops.fn_screen_contract_v1(
      v_shell_code,v_module_code,v_screen_code
    ) sc
    LIMIT 1;

    v_pc:=jsonb_build_object(
      'schema_version','LF_PRODUCT_CANONICAL_RULE_READ_V1',
      'status','RESOLVED',
      'subject_ref',v_screen_code,
      'subject_name',v_screen_name,
      'screen_status',v_screen_status,
      'screen_version',v_screen_version,
      'task_intent',v_task_intent,
      'input_governance_requirement',v_ig_requirement,
      'direct_rule_count',jsonb_array_length(v_direct_rules),
      'effective_rule_count',coalesce(v_effective_rule_count,0),
      'rule_tuple_schema',jsonb_build_array('code','title','status'),
      'direct_rules',v_direct_rules,
      'category_counts',v_category_counts,
      'direct_rules_ref','supabase://lf_ops.reglas_pantallas/'||v_screen_code,
      'effective_rules_ref',
        'supabase://lf_ops.fn_screen_contract_v1/'||
        v_shell_code||'/'||v_module_code||'/'||v_screen_code||'#rules',
      'projection_mode','COMPACT_DIRECT_RULES_EFFECTIVE_AGGREGATE_LAZY',
      'canonical_read_only',true
    );
  ELSE
    v_pc:=public.lf_router_product_context_v1(
      p_handoff->>'literal_request',
      v_product_scope
    );
    IF v_pc->>'status' IS DISTINCT FROM 'RESOLVED' THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED',
        'product_context_summary',v_pc-'product_context',
        'server_validated',false
      );
    END IF;
  END IF;

  v_capsule:=coalesce(p_base_context->'context_capsule','{}'::jsonb)
    ||jsonb_build_object(
      'channel_context',
      jsonb_build_object(
        'channel','PRODUCTO',
        'screen_selection_receipt_sha256',
          case
            when jsonb_typeof(v_screen_selection_result)='object'
              then v_screen_selection_result->>'semantic_receipt_sha256'
            else null
          end,
        'source',case
          when v_pc->>'schema_version'='LF_PRODUCT_CANONICAL_RULE_READ_V1'
            then 'lf_ops.reglas_pantallas + lf_ops.fn_screen_contract_v1#rule_count'
          else 'public.lf_router_product_context_v1'
        end,
        'product_context',v_pc
      )
    );

  v_bytes:=octet_length(v_capsule::text);
  v_tokens:=ceil(v_bytes/4.0)::bigint;
  v_soft:=coalesce((p_base_context->>'soft_limit_tokens')::bigint,1500);
  v_hard:=coalesce((p_base_context->>'hard_limit_tokens')::bigint,3000);
  v_status:=case
    when v_tokens>v_hard then 'RED'
    when v_tokens>v_soft then 'YELLOW'
    else 'GREEN'
  end;

  -- Keep the hard context gate. The full canonical Product snapshot can be
  -- much larger than this execution's context token budget. When that happens,
  -- transmit only source-bound metadata, an exact snapshot digest and lazy refs.
  -- Actual rules/elements MUST be read from the pinned canonical sources for
  -- model execution; absence of a valid source still blocks the operation.
  -- Preserve hard context budget: compact only a verified canonical Product
  -- read, retaining exact source refs and digests for deferred, current reads.
  -- No truncation of a rule or authority claim; no widened token limits.
  IF v_status='RED'
     AND v_pc->>'schema_version'='LF_PRODUCT_CANONICAL_RULE_READ_V1'
  THEN
    IF v_pc->>'status' IS DISTINCT FROM 'RESOLVED'
       OR v_pc->>'subject_ref' IS DISTINCT FROM v_screen_code
       OR nullif(v_pc->>'direct_rules_ref','') IS NULL
       OR nullif(v_pc->>'effective_rules_ref','') IS NULL
       OR jsonb_typeof(v_pc->'direct_rules')<>'array'
       OR nullif(v_pc->>'direct_rule_count','') IS NULL
       OR nullif(v_pc->>'effective_rule_count','') IS NULL
    THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_PRODUCT_CANONICAL_COMPACT_SOURCE_INVALID',
        'server_validated',false
      );
    END IF;

    IF jsonb_array_length(v_pc->'direct_rules')
       <> (v_pc->>'direct_rule_count')::integer
    THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_PRODUCT_CANONICAL_COMPACT_COUNT_MISMATCH',
        'server_validated',false
      );
    END IF;

    v_pc:=(v_pc-'direct_rules')||jsonb_build_object(
      'projection_mode','CANONICAL_RULES_DIGEST_LAZY_V1',
      'direct_rules_materialized',false,
      'full_context_requires_lazy_read',true,
      'readback_currentness_required',true,
      'direct_rules_snapshot_sha256','sha256:'||encode(
         extensions.digest(convert_to((v_pc->'direct_rules')::text,'UTF8'),'sha256'),'hex'
      ),
      'canonical_read_snapshot_sha256','sha256:'||encode(
         extensions.digest(convert_to(v_pc::text,'UTF8'),'sha256'),'hex'
      ),
      'snapshot_screen_code',v_screen_code,
      'snapshot_direct_rule_count',(v_pc->>'direct_rule_count')::integer,
      'snapshot_effective_rule_count',(v_pc->>'effective_rule_count')::integer
    );
    v_capsule:=jsonb_set(
      v_capsule,'{channel_context,product_context}',v_pc,true
    );
    v_bytes:=octet_length(v_capsule::text);
    v_tokens:=ceil(v_bytes/4.0)::bigint;
    v_status:=case
      when v_tokens>v_hard then 'RED'
      when v_tokens>v_soft then 'YELLOW'
      else 'GREEN'
    end;
  END IF;

  IF v_status='RED'
     AND v_pc->>'schema_version'='LF_ROUTER_PRODUCT_CONTEXT_V1'
     AND v_pc->>'status'='RESOLVED'
     AND jsonb_typeof(v_pc->'product_context')='object'
     AND nullif(v_pc->>'subject_ref','') IS NOT NULL
     AND nullif(v_pc#>>'{canonical_context_source,app_shell_code}','') IS NOT NULL
     AND nullif(v_pc#>>'{canonical_context_source,module_code}','') IS NOT NULL
  THEN
    v_pc:=(v_pc-'product_context')
      ||jsonb_build_object(
        'projection_mode','CANONICAL_CONTEXT_COMPACT_LAZY_V1',
        'full_context_requires_lazy_read',true,
        'product_context',jsonb_build_object(
          'projection_mode','CANONICAL_SOURCE_REF_WITH_SNAPSHOT_DIGEST_V1',
          'full_snapshot_sha256','sha256:'||encode(
            extensions.digest(convert_to((v_pc->'product_context')::text,'UTF8'),'sha256'),'hex'
          ),
          'full_snapshot_bytes',octet_length((v_pc->'product_context')::text),
          'canonical_contract_ref',
            'supabase://lf_ops.fn_screen_contract_v1/'||
            (v_pc#>>'{canonical_context_source,app_shell_code}')||'/'||
            (v_pc#>>'{canonical_context_source,module_code}')||'/'||
            (v_pc->>'subject_ref'),
          'canonical_elements_ref',
            'supabase://lf_ops.pantalla_elementos/'||(v_pc->>'subject_ref')
        )
      );
    v_capsule:=jsonb_set(
      v_capsule,'{channel_context,product_context}',v_pc,true
    );
    v_bytes:=octet_length(v_capsule::text);
    v_tokens:=ceil(v_bytes/4.0)::bigint;
    v_status:=case
      when v_tokens>v_hard then 'RED'
      when v_tokens>v_soft then 'YELLOW'
      else 'GREEN'
    end;
  END IF;

  IF v_status='RED' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_BUDGET_RED',
      'context_projection_schema',v_pc->>'schema_version',
      'estimated_tokens',v_tokens,
      'hard_limit_tokens',v_hard,
      'server_validated',false
    );
  END IF;

  v_capsule:=jsonb_set(
    v_capsule,
    '{context_budget}',
    jsonb_build_object(
      'estimated_tokens',v_tokens,
      'soft_limit_tokens',v_soft,
      'hard_limit_tokens',v_hard,
      'status',v_status
    ),
    true
  );

  INSERT INTO public.lf_eventos(
    evento_tipo,entidad_tipo,entidad_codigo,descripcion,severidad,payload,origen,
    created_by_execution_id
  ) VALUES (
    'SESION_INICIO','ACTIVO','ACT-0001',
    'Channel-specific context hydration for governed profile execution.',
    'INFO',
    jsonb_build_object(
      'evidence_schema_version','operational-event/v2',
      'producer','lf_profile_execution_channel_context_v1',
      'purpose','Hydrate bounded channel-specific Product context for governed profile execution.',
      'occurred_at',clock_timestamp(),
      'execution_id',p_execution_id,
      'acceptance_declared',false,
      'channel','PRODUCTO',
      'base_context_receipt_ref',p_base_context->>'context_receipt_ref',
      'context_receipt',v_capsule
    ),
    'DB_FUNCTION',
    p_execution_id
  ) RETURNING id INTO v_event_id;

  INSERT INTO private.lf_context_budget_events_v2(
    execution_id,estimated_tokens,context_status,source,recommendation,
    evidence_event_id
  ) VALUES (
    p_execution_id,v_tokens,v_status,
    'lf_profile_execution_channel_context_v1',
    case
      when v_status='YELLOW'
        then 'Prefer lazy reads for any additional Product detail.'
      else null
    end,
    v_event_id
  )
  RETURNING id INTO v_budget_event_id;

  v_digest:='sha256:'||encode(
    extensions.digest(convert_to(v_capsule::text,'UTF8'),'sha256'),'hex'
  );

  RETURN p_base_context
    ||jsonb_build_object(
      'status','READY',
      'blocking_code',null,
      'server_validated',true,
      'channel','PRODUCTO',
      'channel_context_mode',
        case
          when v_pc->>'schema_version'='LF_PRODUCT_CANONICAL_RULE_READ_V1'
            then 'CANONICAL_READ_COMPACT'
          else 'HYDRATED_BY_EXECUTION'
        end,
      'context_event_id',v_event_id,
      'context_budget_event_id',v_budget_event_id,
      'context_receipt_ref',
        'supabase://public.lf_eventos/'||v_event_id::text||'#context_receipt',
      'context_receipt_digest',v_digest,
      'context_budget_status',v_status,
      'context_capsule_estimated_tokens',v_tokens,
      'context_capsule_bytes',v_bytes,
      'context_capsule',v_capsule
    );
END
$function$;
CREATE OR REPLACE FUNCTION public.lf_profile_execution_channel_context_v1(p_execution_id text, p_base_context jsonb, p_handoff jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions', 'saly'
AS $function$
DECLARE
  v_valid jsonb;
  v_order text;
  a record;
  v_pc jsonb;
  v_capsule jsonb;
  v_bytes bigint;
  v_tokens bigint;
  v_soft bigint;
  v_hard bigint;
  v_status text;
  v_event_id bigint;
  v_budget_event_id bigint;
  v_digest text;
BEGIN
  IF p_handoff->>'channel' IS DISTINCT FROM 'PRODUCTO'
     OR p_handoff->>'business' IS DISTINCT FROM 'SALY'
     OR upper(coalesce(p_handoff#>>'{scope,target_type}','')) IS DISTINCT FROM 'PEDIDO_GRAFICO' THEN
    RETURN public.lf_profile_execution_channel_context_lf_v1(p_execution_id,p_base_context,p_handoff);
  END IF;

  v_valid:=public.lf_router_profile_execution_handoff_validate_v1(
    p_handoff,p_handoff->>'literal_request',p_handoff->>'profile_code');
  IF (coalesce((v_valid->>'valid')::boolean,false) IS NOT TRUE
      AND NOT private.lf_existing_profile_read_v1(p_execution_id,p_handoff,v_valid)) THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_CHANNEL_CONTEXT_HANDOFF_INVALID',
      'handoff_validation',v_valid,'server_validated',false);
  END IF;

  v_order:=(regexp_match(p_handoff->>'literal_request',
     'pedido(?:\s+gr[aá]fico)?\s+(?:n[°ºo.]*\s*)?([0-9]{1,9})','i'))[1];
  SELECT x.order_id,x.item_id,x.layout INTO a
  FROM saly.creative_render_authorizations_v1 x
  WHERE v_order IS NOT NULL AND x.order_id=v_order::bigint;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_SALY_ORDER_CONTEXT_NOT_RESOLVED',
      'order_ref',v_order,'server_validated',false);
  END IF;

  v_pc:=jsonb_build_object(
    'schema_version','SALY_CREATIVE_ORDER_CONTEXT_V1','status','RESOLVED','business','SALY',
    'subject_ref','SALY-PEDIDO-'||a.order_id,'order_id',a.order_id,'item_id',a.item_id,
    'layout',a.layout,'source','saly.creative_render_authorizations_v1',
    'resolution_method','ORDER_NUMBER_IN_LITERAL_REQUEST','canonical_read_only',true);
  v_capsule:=coalesce(p_base_context->'context_capsule','{}'::jsonb)
    ||jsonb_build_object('channel_context',jsonb_build_object(
      'channel','PRODUCTO','screen_selection_receipt_sha256',null,
      'source','saly.creative_render_authorizations_v1','product_context',v_pc));

  v_bytes:=octet_length(v_capsule::text);
  v_tokens:=ceil(v_bytes/4.0)::bigint;
  v_soft:=coalesce((p_base_context->>'soft_limit_tokens')::bigint,1500);
  v_hard:=coalesce((p_base_context->>'hard_limit_tokens')::bigint,3000);
  v_status:=case when v_tokens>v_hard then 'RED' when v_tokens>v_soft then 'YELLOW' else 'GREEN' end;
  IF v_status='RED' THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_BUDGET_RED',
      'context_projection_schema',v_pc->>'schema_version','estimated_tokens',v_tokens,
      'hard_limit_tokens',v_hard,'server_validated',false);
  END IF;
  v_capsule:=jsonb_set(v_capsule,'{context_budget}',jsonb_build_object('estimated_tokens',v_tokens,
    'soft_limit_tokens',v_soft,'hard_limit_tokens',v_hard,'status',v_status),true);

  INSERT INTO public.lf_eventos(evento_tipo,entidad_tipo,entidad_codigo,descripcion,severidad,payload,origen,
    created_by_execution_id)
  VALUES ('SESION_INICIO','ACTIVO','ACT-0001',
    'Channel-specific context hydration for governed profile execution.','INFO',
    jsonb_build_object('evidence_schema_version','operational-event/v2',
      'producer','lf_profile_execution_channel_context_v1',
      'purpose','Hydrate bounded channel-specific Product context for governed profile execution.',
      'occurred_at',clock_timestamp(),'execution_id',p_execution_id,'acceptance_declared',false,
      'channel','PRODUCTO','base_context_receipt_ref',p_base_context->>'context_receipt_ref',
      'context_receipt',v_capsule),
    'DB_FUNCTION',p_execution_id)
  RETURNING id INTO v_event_id;

  INSERT INTO private.lf_context_budget_events_v2(execution_id,estimated_tokens,context_status,source,
    recommendation,evidence_event_id)
  VALUES (p_execution_id,v_tokens,v_status,'lf_profile_execution_channel_context_v1',
    case when v_status='YELLOW' then 'Prefer lazy reads for any additional Product detail.' else null end,
    v_event_id)
  RETURNING id INTO v_budget_event_id;

  v_digest:='sha256:'||encode(extensions.digest(convert_to(v_capsule::text,'UTF8'),'sha256'),'hex');
  RETURN p_base_context||jsonb_build_object(
    'status','READY','blocking_code',null,'server_validated',true,'channel','PRODUCTO',
    'channel_context_mode','HYDRATED_BY_EXECUTION','context_event_id',v_event_id,
    'context_budget_event_id',v_budget_event_id,
    'context_receipt_ref','supabase://public.lf_eventos/'||v_event_id::text||'#context_receipt',
    'context_receipt_digest',v_digest,'context_budget_status',v_status,
    'context_capsule_estimated_tokens',v_tokens,'context_capsule_bytes',v_bytes,
    'context_capsule',v_capsule);
END
$function$;
CREATE OR REPLACE FUNCTION public.lf_profile_execution_input_validate_v1(p_execution_id text, p_input_literal text, p_input_source_ref text, p_handoff jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'programacion'
AS $function$
DECLARE
  v_exec public.lf_operation_execution%rowtype;
  v_handoff_validation jsonb;
  v_scope jsonb;
  v_adapters jsonb:='[]'::jsonb;



  v_screen_request jsonb;
  v_screen_result jsonb;
  v_screen_validation jsonb;
  v_resolved_scope jsonb;


BEGIN
  SELECT * INTO v_exec
  FROM public.lf_operation_execution
  WHERE execution_id=p_execution_id;

  IF NOT FOUND
     OR v_exec.operation_code<>'EJECUCION_PERFIL_LF'
     OR v_exec.target_type<>'PERFIL'
     OR v_exec.status<>'IN_PROGRESS' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_INPUT_VALIDATE_EXECUTION_INVALID',
      'router_reentry_required',false
    );
  END IF;

  v_handoff_validation:=public.lf_router_profile_execution_handoff_validate_v1(
    p_handoff,p_input_literal,v_exec.target_code
  );
  IF (coalesce((v_handoff_validation->>'valid')::boolean,false) IS NOT TRUE
      AND NOT private.lf_existing_profile_read_v1(p_execution_id,p_handoff,v_handoff_validation)) THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_INPUT_VALIDATE_HANDOFF_INVALID',
      'handoff_validation',v_handoff_validation,
      'router_reentry_required',false
    );
  END IF;

  v_scope:=public.lf_profile_execution_scope_authority_packet_v1(
    p_execution_id,p_input_literal,p_input_source_ref
  );
  IF v_scope->>'status' IS DISTINCT FROM 'READY'
     OR jsonb_typeof(v_scope->'scope_authority_packet')<>'object'
     OR nullif(v_scope->>'scope_packet_sha256','') IS NULL THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_INPUT_VALIDATE_SCOPE_NOT_READY',
      'scope_result',v_scope,
      'router_reentry_required',false
    );
  END IF;

  -- Step40 validates scope and semantic screen; skill applicability belongs to
  -- the profile's live skill policy, NEVER to Router task binding metadata.
  IF upper(coalesce(p_handoff#>>'{scope,target_type}',''))='PANTALLA' THEN
      v_screen_request:=public.lf_profile_screen_selector_semantic_prepare_v1(
        p_input_literal,
        p_handoff->'scope'
      );

      IF v_screen_request->>'status'<>'READY'
         OR coalesce((v_screen_request->>'candidate_screen_count')::integer,0)<=0 THEN
        v_resolved_scope:=coalesce(p_handoff->'scope','{}'::jsonb)
          || jsonb_build_object(
            'resolution_status','NO_MATCH',
            'resolved_screen_code',null,
            'resolution_method','GOVERNED_SEMANTIC_NO_MATCH_FINDING',
            'screen_selection_findings',jsonb_build_array(
               jsonb_build_object('code','SCREEN_CATALOG_NO_CANDIDATES',
                  'evidence',v_screen_request,'owner_decision_required',false,
                  'production_authorized',false))
          );
        RETURN jsonb_build_object(
          'status','READY','blocking_code',null,'server_validated',true,
          'input_scope','ROUTER_AUTHORIZED_PROFILE_EXECUTION',
          'activation_trigger_match',true,
          'scope_authority_packet',v_scope->'scope_authority_packet',
          'scope_authority_packet_sha256',v_scope->>'scope_packet_sha256',
          'resolved_scope',v_resolved_scope,
          'screen_selection_findings',v_resolved_scope->'screen_selection_findings',
          'analysis_scope','READ_ONLY_WITH_SCREEN_FINDINGS',
          'production_authorized',false,'promotion_authorized',false,
          'mutation_authorized',false,
          'allowed_actions',jsonb_build_array('ANALYZE','PROPOSE','VALIDATE','REPORT'),
          'router_handoff_fingerprint',p_handoff->>'fingerprint_sha256',
          'router_reentry_required',false
        );
      END IF;

      v_screen_result:=v_exec.manifest->'screen_selection_result';

      IF v_screen_result IS NULL OR jsonb_typeof(v_screen_result)<>'object' THEN
        RETURN jsonb_build_object(
          'status','SCREEN_SELECTION_REQUIRED',
          'blocking_code',null,
          'execution_id',p_execution_id,
          'screen_selection_request',v_screen_request,
          'selection_mode','DETERMINISTIC_SHORTLIST_THEN_SEMANTIC',
          'semantic_selection_required',true,
          'submit_entrypoint','public.lf_profile_screen_selector_semantic_submit_v1',
          'submit_raw_entrypoint','public.lf_profile_screen_selector_semantic_submit_raw_v1',
          'resume_via','EJECUCION_PERFIL_LF/input_validate',
          'router_reentry_required',false,
          'next_action','RUN_SCREEN_SEMANTIC_SELECTION_AND_SUBMIT'
        );
      END IF;

      v_screen_validation:=public.lf_profile_screen_selector_semantic_validate_v1(
        v_screen_request,v_screen_result
      );

      IF v_screen_validation->>'status'<>'VALID' THEN
        RETURN jsonb_build_object(
          'status','BLOCKED',
          'blocking_code','BLOCK_PROFILE_SCREEN_SELECTION_RECEIPT_INVALID',
          'screen_selection_validation',v_screen_validation,
          'router_reentry_required',false
        );
      END IF;

      IF v_screen_result->>'decision'='AMBIGUOUS' THEN
        RETURN jsonb_build_object(
          'status','SCREEN_SELECTION_AMBIGUOUS',
          'blocking_code','BLOCK_PROFILE_SCREEN_SELECTION_AMBIGUOUS',
          'screen_selection_request',v_screen_request,
          'screen_selection_result',v_screen_result,
          'screen_selection_validation',v_screen_validation,
          'router_reentry_required',false,
          'next_action','HUMAN_OR_CALLER_DECISION_REQUIRED'
        );
      ELSIF v_screen_result->>'decision'='NO_MATCH' THEN
        v_resolved_scope:=coalesce(p_handoff->'scope','{}'::jsonb)
          || jsonb_build_object(
            'resolution_status','NO_MATCH',
            'resolved_screen_code',null,
            'resolution_method','GOVERNED_SEMANTIC_NO_MATCH_FINDING',
            'screen_selection_findings',jsonb_build_array(
               jsonb_build_object('code','SCREEN_SEMANTIC_NO_MATCH',
                  'evidence',v_screen_result,'owner_decision_required',false,
                  'production_authorized',false))
          );
        RETURN jsonb_build_object(
          'status','READY','blocking_code',null,'server_validated',true,
          'input_scope','ROUTER_AUTHORIZED_PROFILE_EXECUTION',
          'activation_trigger_match',true,
          'scope_authority_packet',v_scope->'scope_authority_packet',
          'scope_authority_packet_sha256',v_scope->>'scope_packet_sha256',
          'resolved_scope',v_resolved_scope,
          'screen_selection_findings',v_resolved_scope->'screen_selection_findings',
          'analysis_scope','READ_ONLY_WITH_SCREEN_FINDINGS',
          'production_authorized',false,'promotion_authorized',false,
          'mutation_authorized',false,
          'allowed_actions',jsonb_build_array('ANALYZE','PROPOSE','VALIDATE','REPORT'),
          'router_handoff_fingerprint',p_handoff->>'fingerprint_sha256',
          'router_reentry_required',false
        );
      ELSIF v_screen_result->>'decision'<>'SELECTED' THEN
        RETURN jsonb_build_object(
          'status','BLOCKED',
          'blocking_code','BLOCK_PROFILE_SCREEN_SELECTION_DECISION_INVALID',
          'screen_selection_result',v_screen_result,
          'router_reentry_required',false
        );
      END IF;

      v_resolved_scope:=coalesce(p_handoff->'scope','{}'::jsonb)
        ||jsonb_build_object(
          'target_hint',v_screen_result->>'selected_screen_code',
          'resolution_status','RESOLVED',
          'resolved_screen_code',v_screen_result->>'selected_screen_code',
          'resolution_method','DETERMINISTIC_SHORTLIST_THEN_SEMANTIC',
          'screen_selection_request',v_screen_request,
          'screen_selection_result',v_screen_result
        );

  END IF;
  RETURN jsonb_build_object(
     'status','READY','blocking_code',null,'server_validated',true,
     'input_scope','ROUTER_AUTHORIZED_PROFILE_EXECUTION',
     'activation_trigger_match',true,
     'scope_authority_packet',v_scope->'scope_authority_packet',
     'scope_authority_packet_sha256',v_scope->>'scope_packet_sha256',
     'resolved_scope',coalesce(v_resolved_scope,p_handoff->'scope','{}'::jsonb),
     'analysis_scope','READ_ONLY_PROFILE_VALIDATION',
     'production_authorized',false,'promotion_authorized',false,
     'mutation_authorized',false,
     'allowed_actions',jsonb_build_array('ANALYZE','PROPOSE','VALIDATE','REPORT'),
     'router_handoff_fingerprint',p_handoff->>'fingerprint_sha256',
     'router_reentry_required',false
  );
END
$function$;
CREATE OR REPLACE FUNCTION public.lf_profile_execution_canonical_read_judge_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  e public.lf_operation_execution%rowtype;
  v_input public.lf_operation_execution_steps%rowtype;
  v_context public.lf_operation_execution_steps%rowtype;
  v_execute public.lf_operation_execution_steps%rowtype;
  v_validate public.lf_operation_execution_steps%rowtype;
  v_handoff jsonb;
  v_handoff_validation jsonb;
  v_profile_slug text;
  v_pc jsonb;
  v_out jsonb;
  v_direct_rules jsonb;
  v_blockers jsonb;
  v_assumptions jsonb;
  v_direct_ref text;
  v_effective_ref text;
  v_subject text;
  v_direct_count integer;
  v_effective_count integer;
  v_candidate_digest text;
  v_scope_digest text;
  v_out_text text;
  v_hard jsonb:='[]'::jsonb;
  v_body jsonb;
  v_family_gate jsonb;
BEGIN
  IF nullif(btrim(coalesce(p_execution_id,'')),'') IS NULL THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'verdict','BLOCKED_DETERMINISTIC_CANONICAL_READ',
      'blocking_codes',jsonb_build_array('CANONICAL_READ_EXECUTION_ID_REQUIRED'),
      'judge_mode','DETERMINISTIC_CANONICAL_READ_V1',
      'producer_independence_proven',false,'review_mode','CURRENT_CONTEXT_REVIEW',
      'model_call_count',0
    );
  END IF;

  SELECT * INTO e
  FROM public.lf_operation_execution
  WHERE execution_id=p_execution_id;

  IF NOT FOUND THEN
    v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_EXECUTION_AUTHORITY_INVALID');
  ELSE
    v_handoff:=e.manifest->'router_profile_handoff';

    IF e.operation_code<>'EJECUCION_PERFIL_LF'
       OR e.target_type<>'PERFIL'
       OR e.status NOT IN ('IN_PROGRESS','COMPLETED')
       OR e.manifest->>'executor_mode'<>'GPT_NATIVE'
       OR e.manifest->>'executor_provider'<>'OPENAI_CHATGPT_NATIVE'
       OR coalesce((e.manifest->>'read_only')::boolean,false) IS NOT TRUE
       OR coalesce((e.manifest->>'no_write')::boolean,false) IS NOT TRUE
       OR e.manifest#>>'{router_profile_handoff,channel}'<>'PRODUCTO'
       OR e.manifest#>>'{router_profile_handoff,business}'<>'LF'
       OR e.manifest#>>'{router_profile_handoff,semantic_request,router_action_binding,profile_task_intent}'
            <>'READ_PRODUCT_DEFINITION'
       OR e.manifest#>>'{router_profile_handoff,semantic_request,router_action_binding,input_governance_requirement}'
            <>'NOT_REQUIRED_CANONICAL_READ'
    THEN
      v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_EXECUTION_AUTHORITY_INVALID');
    END IF;

    v_handoff_validation:=public.lf_router_profile_execution_handoff_validate_v1(
      v_handoff,
      v_handoff->>'literal_request',
      e.target_code
    );

    IF (coalesce((v_handoff_validation->>'valid')::boolean,false) IS NOT TRUE
      AND NOT private.lf_existing_profile_read_v1(p_execution_id,v_handoff,v_handoff_validation))
       OR v_handoff->>'profile_code' IS DISTINCT FROM e.target_code THEN
      v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_PROFILE_HANDOFF_INVALID');
    END IF;

    SELECT a.metadata->>'profile_slug'
      INTO v_profile_slug
    FROM public.lf_activos a
    WHERE a.codigo_activo=e.target_code
      AND a.tipo_activo='PERFIL'
      AND a.archived_at IS NULL
    LIMIT 1;

    IF nullif(v_profile_slug,'') IS NULL THEN
      v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_PROFILE_REGISTRY_UNRESOLVED');
    END IF;
  END IF;

  SELECT * INTO v_input
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='input_validate'
    AND status='STEP_PASS_WITH_EVIDENCE';

  IF v_input.step_id IS NULL
     OR v_input.evidence_payload#>>'{input_governance,status}'<>'NOT_REQUIRED'
     OR v_input.evidence_payload#>>'{input_governance,decision}'<>'SKIP'
     OR v_input.evidence_payload#>>'{input_governance,profile_task_intent}'<>'READ_PRODUCT_DEFINITION'
     OR v_input.evidence_payload#>>'{input_governance,input_governance_requirement}'<>'NOT_REQUIRED_CANONICAL_READ'
     OR coalesce((v_input.evidence_payload#>>'{input_governance,continuation_allowed}')::boolean,false) IS NOT TRUE
     OR coalesce((v_input.evidence_payload#>>'{input_governance,router_reentry_required}')::boolean,true) IS TRUE
  THEN
    v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_INPUT_GOVERNANCE_INVALID');
  END IF;

  v_scope_digest:=v_input.evidence_payload->>'scope_authority_packet_sha256';
  IF coalesce(v_scope_digest,'') !~ '^sha256:[0-9a-f]{64}$' THEN
    v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_SCOPE_DIGEST_INVALID');
  END IF;

  SELECT * INTO v_context
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='context_admission'
    AND status='STEP_PASS_WITH_EVIDENCE';

  v_pc:=v_context.evidence_payload#>'{context_capsule,channel_context,product_context}';
  IF v_context.step_id IS NULL
     OR jsonb_typeof(v_pc)<>'object'
     OR v_pc->>'schema_version'<>'LF_PRODUCT_CANONICAL_RULE_READ_V1'
     OR nullif(v_pc->>'subject_ref','') IS NULL
     OR nullif(v_pc->>'direct_rules_ref','') IS NULL
     OR nullif(v_pc->>'effective_rules_ref','') IS NULL
     OR coalesce(v_pc->>'direct_rule_count','') !~ '^[0-9]+$'
     OR coalesce(v_pc->>'effective_rule_count','') !~ '^[0-9]+$'
     OR jsonb_typeof(v_pc->'direct_rules')<>'array'
  THEN
    v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_CONTEXT_INVALID');
  ELSE
    v_subject:=v_pc->>'subject_ref';
    v_direct_ref:=v_pc->>'direct_rules_ref';
    v_effective_ref:=v_pc->>'effective_rules_ref';
    v_direct_count:=(v_pc->>'direct_rule_count')::integer;
    v_effective_count:=(v_pc->>'effective_rule_count')::integer;
    v_direct_rules:=v_pc->'direct_rules';

    IF v_direct_count<=0
       OR v_effective_count<v_direct_count
       OR jsonb_array_length(v_direct_rules)<>v_direct_count
       OR EXISTS(
         SELECT 1
         FROM jsonb_array_elements(v_direct_rules) r(value)
         WHERE jsonb_typeof(r.value)<>'array'
           OR jsonb_array_length(r.value)<>3
           OR EXISTS(
             SELECT 1
             FROM jsonb_array_elements(r.value) f(value)
             WHERE jsonb_typeof(f.value)<>'string'
               OR nullif(btrim(f.value#>>'{}'),'') IS NULL
           )
       )
    THEN
      v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_RULE_PROJECTION_INVALID');
    END IF;
  END IF;

  SELECT * INTO v_execute
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='execute_profile'
    AND status='STEP_PASS_WITH_EVIDENCE';

  SELECT * INTO v_validate
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='output_validate'
    AND status='STEP_PASS_WITH_EVIDENCE';

  v_out:=v_execute.evidence_payload->'profile_output';
  v_candidate_digest:=v_execute.evidence_payload->>'candidate_digest';
  -- LF family reuse V1-V5: content finding, not a transport hard-block.
  v_family_gate:=public.lf_input_family_claims_gate_for_run_v1(p_execution_id,v_out);
  IF v_family_gate->>'status'='RETURN_TO_WORKER' THEN
    RETURN jsonb_build_object('status','RETURN_TO_WORKER',
      'verdict','FAMILY_REUSE_CONTENT_REPAIR_REQUIRED',
      'continuation_allowed',true,'automatic_rule_creation',false,
      'next_action','REPAIR_NATIVE_PROFILE_OUTPUT_SAME_RUN',
      'family_reuse_gate',v_family_gate);
  END IF;

  IF v_execute.step_id IS NULL
     OR jsonb_typeof(v_out)<>'object'
     OR coalesce(v_candidate_digest,'') !~ '^sha256:[0-9a-f]{64}$'
     OR v_candidate_digest IS DISTINCT FROM
        'sha256:'||encode(
          extensions.digest(convert_to(v_out::text,'UTF8'),'sha256'),'hex'
        )
     OR (
       nullif(v_out->>'worker','') IS NOT NULL
       AND nullif(v_profile_slug,'') IS NOT NULL
       AND v_out->>'worker' IS DISTINCT FROM v_profile_slug
     )
     OR (
       nullif(v_out->>'self_verdict','') IS NOT NULL
       AND v_out->>'self_verdict'<>'PASS'
     )
  THEN
    v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_PRODUCER_OUTPUT_INVALID');
  END IF;

  IF v_validate.step_id IS NULL
     OR v_validate.evidence_payload->>'output_contract_result'<>'PASS'
     OR coalesce((v_validate.evidence_payload#>>'{deterministic_validation,valid}')::boolean,false) IS NOT TRUE
     OR v_validate.evidence_payload#>>'{deterministic_validation,status}'<>'PASS'
     OR v_validate.evidence_payload->>'raw_output_sha256'
          IS DISTINCT FROM substr(v_candidate_digest,8)
  THEN
    v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_OUTPUT_VALIDATOR_NOT_PASS');
  END IF;

  v_out_text:=coalesce(v_out::text,'');

  -- Capability-level semantic binding: the producer schema may vary by profile,
  -- but the canonical subject, both authoritative refs and both server-derived
  -- counts must be represented in the validated candidate.
  IF nullif(v_subject,'') IS NULL
     OR nullif(v_direct_ref,'') IS NULL
     OR nullif(v_effective_ref,'') IS NULL
     OR position(v_subject in v_out_text)=0
     OR position(v_direct_ref in v_out_text)=0
     OR position(v_effective_ref in v_out_text)=0
     OR position(v_direct_count::text in v_out_text)=0
     OR position(v_effective_count::text in v_out_text)=0
  THEN
    v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_MATERIAL_CLAIMS_NOT_DERIVED');
  END IF;

  v_blockers:=v_out#>'{deliverable_created,blockers}';
  v_assumptions:=v_out#>'{deliverable_created,open_assumptions}';

  IF (v_blockers IS NOT NULL AND (
        jsonb_typeof(v_blockers)<>'array'
        OR jsonb_array_length(v_blockers)<>0
      ))
     OR (v_assumptions IS NOT NULL AND (
        jsonb_typeof(v_assumptions)<>'array'
        OR jsonb_array_length(v_assumptions)<>0
      ))
  THEN
    v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_UNRESOLVED_BLOCKER_OR_ASSUMPTION');
  END IF;

  IF jsonb_array_length(v_hard)>0 THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'verdict','BLOCKED_DETERMINISTIC_CANONICAL_READ',
      'validator_status',case
        when v_validate.evidence_payload#>>'{deterministic_validation,status}'='PASS'
          then 'PASS' else 'BLOCKED' end,
      'producer_independence_proven',false,'review_mode','CURRENT_CONTEXT_REVIEW',
      'model_call_count',0,
      'judge_mode','DETERMINISTIC_CANONICAL_READ_V1',
      'candidate_sha256',case
        when coalesce(v_candidate_digest,'') ~ '^sha256:[0-9a-f]{64}$'
          then substr(v_candidate_digest,8) else null end,
      'scope_packet_sha256',case
        when coalesce(v_scope_digest,'') ~ '^sha256:[0-9a-f]{64}$'
          then substr(v_scope_digest,8) else null end,
      'blocking_codes',v_hard,
      'unsupported_claims','[]'::jsonb,
      'result',jsonb_build_object(
        'verdict','BLOCKED_DETERMINISTIC_CANONICAL_READ',
        'candidate_sha256',case
          when coalesce(v_candidate_digest,'') ~ '^sha256:[0-9a-f]{64}$'
            then substr(v_candidate_digest,8) else null end,
        'scope_packet_sha256',case
          when coalesce(v_scope_digest,'') ~ '^sha256:[0-9a-f]{64}$'
            then substr(v_scope_digest,8) else null end,
        'unsupported_claims','[]'::jsonb,
        'blocking_codes',v_hard
      )
    );
  END IF;

  v_body:=jsonb_build_object(
    'status','PASS',
    'verdict','PASS_REVIEWED_CURRENT_CONTEXT',
    'validator_status','PASS',
    'producer_independence_proven',false,'review_mode','CURRENT_CONTEXT_REVIEW',
    'model_call_count',0,
    'judge_mode','DETERMINISTIC_CANONICAL_READ_V1',
    'candidate_sha256',substr(v_candidate_digest,8),
    'scope_packet_sha256',substr(v_scope_digest,8),
    'unsupported_claims','[]'::jsonb,
    'deterministic_readback',jsonb_build_object(
      'profile_task_intent','READ_PRODUCT_DEFINITION',
      'input_governance_requirement','NOT_REQUIRED_CANONICAL_READ',
      'product_context_schema','LF_PRODUCT_CANONICAL_RULE_READ_V1',
      'subject_ref',v_subject,
      'direct_rule_count',v_direct_count,
      'effective_rule_count',v_effective_count,
      'direct_rules_ref',v_direct_ref,
      'effective_rules_ref',v_effective_ref,
      'output_validator','PASS',
      'no_write',true
    ),
    'result',jsonb_build_object(
      'verdict','PASS_REVIEWED_CURRENT_CONTEXT',
      'judge_mode','DETERMINISTIC_CANONICAL_READ_V1',
      'candidate_sha256',substr(v_candidate_digest,8),
      'scope_packet_sha256',substr(v_scope_digest,8),
      'unsupported_claims','[]'::jsonb,
      'blocking_codes','[]'::jsonb
    )
  );
  RETURN v_body;
END
$function$;
CREATE OR REPLACE FUNCTION public.lf_profile_screen_selector_semantic_submit_v1(p_execution_id text, p_draft jsonb, p_actor_execution_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  e public.lf_operation_execution%rowtype;
  v_handoff jsonb;
  v_handoff_validation jsonb;
  v_request jsonb;
  v_final jsonb;
  v_existing jsonb;
  v_actor text;
BEGIN
  SELECT * INTO e
  FROM public.lf_operation_execution
  WHERE execution_id=p_execution_id
  FOR UPDATE;

  IF NOT FOUND
     OR e.operation_code<>'EJECUCION_PERFIL_LF'
     OR e.target_type<>'PERFIL'
     OR e.status<>'IN_PROGRESS' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_SCREEN_SELECTOR_EXECUTION_INVALID'
    );
  END IF;

  v_handoff:=e.manifest->'router_profile_handoff';
  v_handoff_validation:=public.lf_router_profile_execution_handoff_validate_v1(
    v_handoff,
    v_handoff->>'literal_request',
    e.target_code
  );

  IF (coalesce((v_handoff_validation->>'valid')::boolean,false) IS NOT TRUE
      AND NOT private.lf_existing_profile_read_v1(p_execution_id,v_handoff,v_handoff_validation)) THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_SCREEN_SELECTOR_HANDOFF_INVALID',
      'handoff_validation',v_handoff_validation
    );
  END IF;

  v_request:=public.lf_profile_screen_selector_semantic_prepare_v1(
    v_handoff->>'literal_request',
    v_handoff->'scope'
  );

  IF v_request->>'status'<>'READY'
     OR coalesce((v_request->>'candidate_screen_count')::integer,0)<=0 THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_SCREEN_SELECTOR_NO_CANDIDATES',
      'screen_selection_request',v_request
    );
  END IF;

  v_final:=public.lf_profile_screen_selector_semantic_finalize_v1(
    v_request,p_draft
  );

  IF v_final->>'status'<>'VALID' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_SCREEN_SELECTOR_SEMANTIC_INVALID',
      'finalize',v_final
    );
  END IF;

  v_existing:=e.manifest->'screen_selection_result';
  IF jsonb_typeof(v_existing)='object' THEN
    IF v_existing->>'semantic_receipt_sha256'
         IS NOT DISTINCT FROM v_final#>>'{result,semantic_receipt_sha256}' THEN
      RETURN jsonb_build_object(
        'status','ALREADY_BOUND',
        'execution_id',p_execution_id,
        'screen_selection_result',v_existing,
        'screen_selection_validation',v_final->'validation',
        'next_action','RETRY_SAME_NATIVE_BRIDGE_PREPARE',
        'router_reentry_required',false
      );
    END IF;

    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_SCREEN_SELECTOR_ALREADY_BOUND_DIFFERENT_RESULT',
      'execution_id',p_execution_id
    );
  END IF;

  v_actor:=coalesce(nullif(btrim(p_actor_execution_id),''),p_execution_id);

  UPDATE public.lf_operation_execution
  SET manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object(
        'screen_selection_schema_version','LF_PROFILE_SCREEN_SELECTOR_BINDING_V1',
        'screen_selection_request_sha256',v_request->>'request_sha256',
        'screen_selection_catalog_sha256',v_request->>'catalog_sha256',
        'screen_selection_result',v_final->'result',
        'screen_selection_validation',v_final->'validation',
        'screen_selection_bound_by',v_actor,
        'screen_selection_bound_at',to_char(clock_timestamp() at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"')
      ),
      updated_by_execution_id=v_actor,
      updated_at=clock_timestamp()
  WHERE execution_id=p_execution_id
    AND status='IN_PROGRESS';

  RETURN jsonb_build_object(
    'status','BOUND',
    'execution_id',p_execution_id,
    'screen_selection_result',v_final->'result',
    'screen_selection_validation',v_final->'validation',
    'next_action',case
      when v_final#>>'{result,decision}'='SELECTED'
        then 'RETRY_SAME_NATIVE_BRIDGE_PREPARE'
      when v_final#>>'{result,decision}'='AMBIGUOUS'
        then 'HUMAN_OR_CALLER_DECISION_REQUIRED'
      else 'NO_SCREEN_MATCH_BLOCKED'
    end,
    'router_reentry_required',false
  );
END
$function$;
CREATE OR REPLACE FUNCTION private.lf_d06_validation_plan_v1(p_execution_id text, p_step_id text, p_event text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE ctx jsonb; st private.lf_lifecycle_stages_v1; node0 text; module0 text; schema0 text;
 at0 timestamptz:=statement_timestamp(); pin0 jsonb; pkg jsonb; moment jsonb; item jsonb;
 v record; g jsonb; groups0 jsonb; pair record; resolved jsonb; refs jsonb; disposition0 text;
 mode0 text; entry jsonb; plan0 jsonb; sets jsonb:='{"DUE":[],"SHADOW":[],"NOT_APPLICABLE":[]}';
 op0 text; step0 jsonb; step_count bigint; rules0 jsonb; verified boolean; no_rules boolean:=true;
BEGIN
 -- Discovery cannot require the very contract that a selected rule may need.
 SELECT operation_code INTO op0 FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=private.lf_step_stage_v1(op0,p_step_id);
 node0:=st.nucleo_nodo;
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 moment:=jsonb_build_object('operation_code',op0,'operation_revision_sha256',ctx->'operation_revision_sha256',
   'lifecycle_stage',st.stage,'event_contract_ref',ctx#>'{event,contract_ref}',
   'event_contract_sha256',ctx#>'{event,contract_sha256}','event_contract_version',ctx#>'{event,contract_version}',
   'effect_scope',CASE WHEN st.effect_stage THEN 'EFFECT' ELSE 'NO_EFFECT' END,'domain',ctx->'domain',
   'harness_action',p_event,'occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1');
 -- An optional module only narrows CURRENT. An absent step leaves inherited
 -- rules visible. No mapped stage means no node from which to select a rule.
 SELECT c.output_payload,count(*) OVER () INTO step0,step_count FROM public.lf_operation_step_contracts c
 WHERE c.operation_code=op0 AND c.step_id=p_step_id AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT')
 AND c.contract_code=ctx#>>'{stage,contract_code}';
 IF st.normative_basis='PINNED' THEN
   pin0:=private.lf_harness_normative_reference_readback_v1(p_execution_id,st.stage);
   IF pin0->>'state'='PINNED_REFERENCES_RESOLVED' THEN
     at0:=(pin0#>>'{manifest,at_utc}')::timestamptz;
   ELSE
     -- Inspect only the admitted references for membership. An unverifiable
     -- snapshot cannot authorize evaluation or a switch to CURRENT.
     rules0:=(private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL')).pin_payload
       #>ARRAY['normative_reference_snapshot','scopes',st.stage,'manifest','rules'];
     at0:=NULL;
   END IF;
 ELSIF st.normative_basis='CURRENT' THEN
   IF step_count=1 THEN module0:=step0->>'nucleo_nodo'; END IF;
   IF EXISTS(SELECT FROM plataforma.nucleo_nodos WHERE codigo=module0 AND padre=node0 AND codigo LIKE 'MODULO.%')
   THEN node0:=module0; END IF;
 END IF;
 IF at0 IS NOT NULL AND EXISTS(SELECT FROM plataforma.nucleo_nodos WHERE codigo=node0) THEN
   pkg:=plataforma.nucleo_consumo_paquete_v1(node0,at0,moment);
   rules0:=pkg#>'{manifest,rules}';
   IF pkg->>'status' IS DISTINCT FROM 'COMPOSED' THEN
     -- The same selector used by the composer can still identify obligations
     -- when a parameter or historical reference prevents materialization.
     SELECT jsonb_agg(jsonb_build_object('rule_code',a.regla,'revision',a.version,'disposition',a.detalle))
       INTO rules0 FROM plataforma.nucleo_aplicabilidad_current_v1(node0,at0,moment) a;
   END IF;
   IF pin0 IS NOT NULL THEN
     -- Membership is fixed at admission, even when recomposition lost a rule.
     -- Only the matching revision can supply the current moment's disposition.
     SELECT jsonb_agg(coalesce(cur.ref,admitted.ref)) INTO rules0
     FROM jsonb_array_elements(pin0#>'{manifest,rules}') admitted(ref)
     LEFT JOIN jsonb_array_elements(rules0) cur(ref)
       ON cur.ref->>'rule_code'=admitted.ref->>'rule_code' AND cur.ref->'revision'=admitted.ref->'revision';
   END IF;
 END IF;
 -- Match the condition's actual facts, never a caller or resolver prefix.
 FOR v IN
   SELECT DISTINCT r.ref,x.condicion,x.ficha,x.efecto FROM jsonb_array_elements(rules0) r(ref)
   JOIN plataforma.nucleo_regla_versiones x ON x.regla=r.ref->>'rule_code'
     AND x.version::text=r.ref->>'revision' AND x.estado='PUBLICADA'
   WHERE EXISTS(SELECT FROM jsonb_path_query(x.condicion,'$.**.hecho') f(fact)
     JOIN plataforma.nucleo_hechos h ON h.codigo=f.fact#>>'{}'
     JOIN private.lf_component_revisions_v1 c ON c.component_code=h.codigo AND c.component_type='VALIDATOR')
   ORDER BY r.ref
 LOOP
   no_rules:=false;
   item:=v.ref;
   groups0:=item->'disposition';
   IF item#>>'{disposition,reason}'='BEFORE_ENFORCEABLE_AT' THEN
     groups0:=plataforma.nucleo_aplicabilidad_grupos_v1(v.condicion,v.ficha->'aplicabilidad',moment);
   END IF;
   FOR g IN SELECT value FROM jsonb_array_elements(CASE
     WHEN jsonb_typeof(v.ficha#>'{aplicabilidad,groups}')='array' AND v.ficha#>'{aplicabilidad,groups}'<>'[]'::jsonb
     THEN v.ficha#>'{aplicabilidad,groups}' ELSE '[{"condition_path":[]}]'::jsonb END) LOOP
     IF NOT EXISTS(SELECT FROM jsonb_path_query(v.condicion#>ARRAY(SELECT jsonb_array_elements_text(g->'condition_path')),
         '$.**.hecho') f(fact) JOIN private.lf_component_revisions_v1 c
         ON c.component_type='VALIDATOR' AND c.component_code=f.fact#>>'{}')
     THEN CONTINUE; END IF;
     SELECT x->>'disposition' INTO disposition0 FROM jsonb_array_elements(groups0->'groups') x
      WHERE x->'condition_path'=g->'condition_path';
     mode0:=CASE WHEN disposition0='NOT_DUE' THEN 'NOT_APPLICABLE'
       WHEN item#>>'{disposition,reason}'='BEFORE_ENFORCEABLE_AT' THEN 'SHADOW' ELSE 'DUE' END;
     refs:='[]';
     FOR pair IN SELECT * FROM jsonb_each_text(g->'fact_resolver_refs') ORDER BY key LOOP
       BEGIN
         resolved:=private.lf_d06_validator_resolve_v1(pair.key,pair.value,st.normative_basis);
       EXCEPTION WHEN OTHERS THEN resolved:=NULL; END;
       refs:=refs||jsonb_build_array(jsonb_build_object('fact',pair.key,'ref',pair.value,'component',resolved));
     END LOOP;
     entry:=jsonb_build_object('domain',(item->>'rule_code')||'/'||(g->'condition_path')::text,
       'rule',item-'disposition','path',g->'condition_path','node',v.ficha->>'alcance',
       'disposition',disposition0,'validators',refs,'code',v.ficha->>'codigo_resultado','effect',v.efecto);
     sets:=jsonb_set(sets,ARRAY[mode0],(sets->mode0)||jsonb_build_array(entry));
   END LOOP;
 END LOOP;
 -- Contract, schema and replay checks are requirements of executable groups
 -- only. Missing evidence in a shadow must never become a required failure.
 IF sets->'DUE'<>'[]'::jsonb OR sets->'SHADOW'<>'[]'::jsonb THEN
   SELECT CASE WHEN step0 ? 'evidence_schema_version' THEN
     CASE WHEN (step0->>'evidence_schema_version')=ANY(e.allowed_evidence_schemas)
       THEN step0->>'evidence_schema_version' END
     WHEN cardinality(e.allowed_evidence_schemas)=1 THEN e.allowed_evidence_schemas[1] END
   INTO schema0 FROM private.lf_event_type_contracts_v2 e
   WHERE e.event_type=ctx#>>'{event,event_code}' AND e.active AND e.contract_sha256=ctx#>>'{event,contract_sha256}'
     AND e.contract_version::text=ctx#>>'{event,contract_version}';
   verified:=step_count=1 AND (module0 IS NULL OR module0=node0)
     AND ctx->>'state'='PRESENT' AND ctx->>'execution_id'=p_execution_id AND ctx->>'operation_code'=op0
     AND ctx#>>'{stage,lifecycle_stage}'=st.stage AND ctx#>>'{stage,step_id}'=p_step_id
     AND ctx#>>'{event,state}'='PRESENT' AND ctx#>>'{harness,lifecycle_contract_state}'='DECLARED'
     AND ctx#>>'{harness,step_contract_pin_match}' IS DISTINCT FROM 'false'
     AND pkg->>'status'='COMPOSED' AND pkg#>>'{manifest,node_ref}'=node0
     AND pkg->>'digest'=private.lf_sha256_jsonb_v1(pkg->'manifest')
     AND plataforma.nucleo_consumo_paquete_releer_v1(pkg->'manifest',pkg->>'digest')->>'status'='REPLAYABLE_REFERENCES';
   IF pin0 IS NOT NULL THEN
     verified:=verified AND pin0->>'state'='PINNED_REFERENCES_RESOLVED'
       AND ctx#>>'{harness,step_contract_pin_match}'='true'
       AND private.lf_recorder_revision_matches_v1(p_execution_id,(private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256,ctx->>'operation_revision_sha256')
       AND (SELECT jsonb_agg(r-ARRAY['applicability','disposition'] ORDER BY r->>'rule_code')
         FROM jsonb_array_elements(pin0#>'{manifest,rules}') r) IS NOT DISTINCT FROM
        (SELECT jsonb_agg(r-ARRAY['applicability','disposition'] ORDER BY r->>'rule_code')
         FROM jsonb_array_elements(pkg#>'{manifest,rules}') r);
   END IF;
   IF sets->'DUE'<>'[]'::jsonb AND (verified IS NOT TRUE OR
      EXISTS(SELECT FROM jsonb_array_elements(sets->'DUE') d WHERE d->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE') OR
      (schema0 IS NULL AND jsonb_path_exists(sets,'$.DUE[*].validators[*] ? (@.fact == "live_evidence_valid")')))
   THEN RAISE EXCEPTION 'DUE_PLAN_UNVERIFIED'; END IF;
 END IF;
 plan0:=sets||jsonb_build_object('state','PLANNED','basis',st.normative_basis,'node',node0,
   'execution_id',p_execution_id,'step_id',p_step_id,'event',p_event,'context_sha256',private.lf_sha256_jsonb_v1(ctx),
   'package_digest',pkg->>'digest','at_utc',pkg#>>'{manifest,at_utc}','pin_digest',pin0->>'digest',
   'schema',schema0,'registry_sha256',(SELECT registry_sha256 FROM private.lf_typed_evidence_schema_registry_v3
     WHERE schema_version=schema0 AND active),'effect_authority',false);
 IF no_rules THEN plan0:=plan0||'{"reason":"NO_VALIDATOR_RULES"}'::jsonb;
 ELSIF verified IS NOT TRUE AND sets->'SHADOW'<>'[]'::jsonb THEN
   plan0:=plan0||'{"reason":"SHADOW_PLAN_UNVERIFIED"}'::jsonb;
 END IF;
 RETURN plan0||jsonb_build_object('digest',private.lf_sha256_jsonb_v1(plan0));
EXCEPTION WHEN OTHERS THEN
 RETURN jsonb_build_object('state','INVALID','code','TESTING_OBLIGATIONS_LIVE_PLAN','effect_authority',false);
END $function$;
CREATE OR REPLACE FUNCTION private.lf_harness_build_identity_v1(p_exec lf_operation_execution, p_scope private.lf_harness_shadow_scope_v1, p_step_id text, p_evidence jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_match jsonb; v_policy jsonb; v_sel jsonb; v_evo jsonb; v_bundle jsonb; v_projection jsonb;
 v_loc jsonb := p_scope.input_locators;
 v_class private.lf_harness_step_class_v1%ROWTYPE;
 v_contract jsonb; v_judge jsonb; v_ctx jsonb; v_rev text; v_source text := 'LIVE_CONTRACT'; v_verifiable boolean := true;
 v_worker_view jsonb; v_upstream jsonb := '{}'::jsonb; v_missing jsonb := '[]'::jsonb;
 v_dep_source text := 'DECLARED'; v_edge record; v_sha text; v_consumed jsonb; v_order integer; v_inputs jsonb;
BEGIN
 SELECT * INTO v_class FROM private.lf_harness_step_class_v1 c
  WHERE c.operation_code = p_exec.operation_code AND c.classification_version = p_scope.classification_version AND c.step_id = p_step_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'LF_HARNESS_STEP_UNCLASSIFIED:%', p_step_id; END IF;

 IF p_scope.mode='REUSE_GOVERNED' THEN
  -- Canonical admitted identity, not the Creator's historical resolver.
  -- Current contract read is safe only if its exact step hash matches the pin.
  v_rev:=(private.lf_execution_pin_current_v1(p_exec.execution_id,'OPERATION_REVISION')).pin_sha256;
  v_verifiable:=coalesce(v_rev ~ '^[0-9a-f]{64}$'
   AND private.lf_recorder_revision_matches_v1(p_exec.execution_id,v_rev,public.lf_operation_revision_sha256_v1(p_exec.operation_code))
   AND v_class.classified_for_revision_sha256=v_rev
   AND (private.lf_execution_pin_current_v1(p_exec.execution_id,'STEP_CONTRACT_SET')).pin_payload->'steps'->>p_step_id
      =private.lf_step_contract_set_v1(p_exec.operation_code)->>p_step_id
   AND private.lf_harness_reuse_scope_allowed_v1(p_exec,p_scope),false);
  v_source:=CASE WHEN v_verifiable THEN 'PINNED_REVISION' ELSE 'UNVERIFIABLE_REVISION' END;
 ELSE
 v_rev := private.lf_harness_manifest_locate_v1(p_exec.manifest, v_loc, 'OPERATION_REVISION');
 IF v_loc ? 'OPERATION_REVISION' THEN
  BEGIN
   v_ctx := public.lf_creator_pinned_context_v1(p_exec.execution_id);
  EXCEPTION WHEN OTHERS THEN v_ctx := NULL;
  END;
  IF v_ctx IS NOT NULL AND (v_rev IS NULL OR v_rev = v_ctx->>'revision_sha256') THEN
   v_rev := v_ctx->>'revision_sha256';
   SELECT st INTO v_contract FROM jsonb_array_elements(v_ctx #> '{revision_payload,steps}') st WHERE st->>'step_id' = p_step_id LIMIT 1;
   SELECT jd INTO v_judge FROM jsonb_array_elements(coalesce(v_ctx->'effective_judges', v_ctx #> '{revision_payload,judges}')) jd
    WHERE jd->>'judge_code' = v_contract->>'mini_judge_code' LIMIT 1;
   v_source := 'PINNED_REVISION';
  END IF;
  IF v_contract IS NULL THEN v_source := 'UNVERIFIABLE_REVISION'; v_verifiable := false; END IF;
 END IF;
 END IF;
 IF v_contract IS NULL THEN
  SELECT to_jsonb(c) INTO v_contract FROM public.lf_operation_step_contracts c
   WHERE c.operation_code = p_exec.operation_code AND c.step_id = p_step_id;
  SELECT to_jsonb(j) INTO v_judge FROM public.lf_operation_judges j
   WHERE j.operation_code = p_exec.operation_code AND j.judge_code = v_contract->>'mini_judge_code';
 END IF;
 IF v_contract IS NULL THEN RAISE EXCEPTION 'LF_HARNESS_CONTRACT_NOT_FOUND:%', p_step_id; END IF;

 v_worker_view := jsonb_build_object('step_id', p_step_id, 'purpose', v_contract->'purpose',
  'input_required', v_contract->'input_required', 'output_payload', v_contract->'output_payload',
  'pass_condition', v_contract->'pass_condition', 'block_condition', v_contract->'block_condition',
  'fail_condition', v_contract->'fail_condition', 'required_evidence_keys', v_contract->'required_evidence_keys',
  'resolver_ref', v_contract->'resolver_ref', 'execution_sql', v_contract->'execution_sql', 'blocking_code', v_contract->'blocking_code');

 SELECT coalesce(s.execution_order, -1) INTO v_order FROM public.lf_operation_steps s
  WHERE s.operation_code = p_exec.operation_code AND s.step_id = p_step_id;
 IF v_class.dependency_mode = 'OBSERVED_CONSUMPTION' THEN
  v_dep_source := 'OBSERVED_CONSUMPTION';
  v_consumed := CASE WHEN jsonb_typeof(p_evidence->'consumed_refs') = 'array' THEN p_evidence->'consumed_refs' ELSE '[]'::jsonb END;
  IF jsonb_array_length(v_consumed) = 0 OR EXISTS (
    SELECT 1 FROM jsonb_array_elements(v_consumed) r
    WHERE NOT EXISTS (SELECT 1 FROM private.lf_harness_step_class_v1 c JOIN public.lf_operation_steps s
       ON s.operation_code = c.operation_code AND s.step_id = c.step_id AND s.active IS TRUE
      WHERE c.operation_code = p_exec.operation_code AND c.classification_version = p_scope.classification_version
        AND c.step_id = CASE jsonb_typeof(r.value) WHEN 'string' THEN r.value #>> '{}' WHEN 'object' THEN r.value->>'step_id' END
        AND coalesce(s.execution_order, -1) < v_order)) THEN
   v_dep_source := 'CONSUMPTION_UNVERIFIABLE';
   v_missing := v_missing || '"consumed_refs:UNVERIFIABLE"'::jsonb;
  END IF;
 END IF;

 FOR v_edge IN
  SELECT e.input_kind, e.depends_on_step_id FROM private.lf_harness_step_edges_v1 e
   WHERE e.operation_code = p_exec.operation_code AND e.dependency_version = p_scope.dependency_version AND e.step_id = p_step_id
     AND v_class.dependency_mode <> 'OBSERVED_CONSUMPTION'
  UNION ALL
  SELECT 'STEP', CASE jsonb_typeof(r.value) WHEN 'string' THEN r.value #>> '{}' ELSE r.value->>'step_id' END
   FROM jsonb_array_elements(coalesce(v_consumed,'[]'::jsonb)) r
   WHERE v_dep_source = 'OBSERVED_CONSUMPTION'
 LOOP
  v_sha := NULL;
  IF v_edge.input_kind = 'STEP' THEN
   SELECT CASE WHEN a.outcome = 'CLEAN' THEN a.artifact_sha256 END INTO v_sha FROM private.lf_operation_step_attempts_v1 a
    WHERE a.execution_id = p_exec.execution_id AND a.step_id = v_edge.depends_on_step_id
    ORDER BY a.attempt_id DESC LIMIT 1;
   IF v_sha IS NULL THEN v_missing := v_missing || to_jsonb('step:' || v_edge.depends_on_step_id);
   ELSE v_upstream := v_upstream || jsonb_build_object('step:' || v_edge.depends_on_step_id, v_sha); END IF;
  ELSIF v_edge.input_kind = 'REQUEST' THEN
   IF p_exec.request_sha256 IS NULL THEN v_missing := v_missing || '"request"'::jsonb;
   ELSE v_upstream := v_upstream || jsonb_build_object('request', p_exec.request_sha256); END IF;
  ELSIF v_edge.input_kind IN ('CANDIDATE_TREE','SOURCE_REVISION') THEN
   v_sha := private.lf_harness_manifest_locate_v1(p_exec.manifest, v_loc, v_edge.input_kind);
   IF v_sha IS NULL THEN v_missing := v_missing || to_jsonb(lower(v_edge.input_kind));
   ELSE v_upstream := v_upstream || jsonb_build_object(lower(v_edge.input_kind), v_sha); END IF;
  ELSIF v_edge.input_kind = 'ALL_PRIOR' THEN
   IF v_dep_source = 'DECLARED' THEN v_dep_source := 'ALL_PRIOR'; END IF;
   SELECT v_upstream || coalesce(jsonb_object_agg('step:' || s.step_id, la.artifact_sha256) FILTER (WHERE la.artifact_sha256 IS NOT NULL), '{}'::jsonb),
          v_missing || coalesce(jsonb_agg(to_jsonb('step:' || s.step_id)) FILTER (WHERE la.artifact_sha256 IS NULL), '[]'::jsonb)
     INTO v_upstream, v_missing
     FROM public.lf_operation_steps s
     LEFT JOIN LATERAL (SELECT CASE WHEN a.outcome = 'CLEAN' THEN a.artifact_sha256 END AS artifact_sha256
       FROM private.lf_operation_step_attempts_v1 a
       WHERE a.execution_id = p_exec.execution_id AND a.step_id = s.step_id
       ORDER BY a.attempt_id DESC LIMIT 1) la ON true
    WHERE s.operation_code = p_exec.operation_code AND s.active IS TRUE AND coalesce(s.execution_order, -1) < v_order;
  END IF;
 END LOOP;

 v_inputs := jsonb_build_object('worker_contract_sha256', private.lf_canonical_sha256_v1(v_worker_view),
  'upstream', v_upstream,
  'execution_mode', private.lf_harness_manifest_locate_v1(p_exec.manifest, v_loc, 'EXECUTION_MODE'),
  'model_id', private.lf_harness_manifest_locate_v1(p_exec.manifest, v_loc, 'MODEL_ID'));
 IF p_scope.mode='REUSE_GOVERNED' THEN
  -- Separate canonical builds from historical pilot identities. Exact
  -- artifact target and classification/dependency identities travel in the hash.
  v_inputs:=v_inputs||jsonb_build_object('identity_basis','CANONICAL_EXECUTION_PINS',
   'operation_code',p_exec.operation_code,'target_type',p_exec.target_type,
   'target_code',p_exec.target_code,'target_repo',p_exec.target_repo,'target_path',p_exec.target_path,
   'classification_version',p_scope.classification_version,'dependency_version',p_scope.dependency_version,
   'normalization_version',p_scope.normalization_version);
 END IF;
 -- Differential matching is opt-in through the pinned updater contract and the
 -- verified measure. Keep raw upstream hashes for the independent claim guard.
 v_match := v_inputs;
 IF p_exec.operation_code='ACTUALIZACION_PERFIL_LF' AND p_scope.mode='REUSE_GOVERNED'
    AND (p_exec.target_code=ANY(p_scope.reuse_targets) OR p_scope.reuse_targets=ARRAY['ACTIVE_PROFILE_CATALOG']::text[]) AND v_class.effect_class='COGNITIVE_RESULT' AND NOT v_class.never_reuse THEN
  SELECT c.allowed->'differential_inputs' INTO v_policy FROM public.lf_operation_contracts c
   WHERE c.operation_code=p_exec.operation_code AND c.contract_code=p_exec.manifest->>'contract_code'
     AND c.contract_sha=p_exec.manifest->>'contract_sha' AND c.status='ACTIVE_ENFORCEMENT';
  SELECT s.evidence_payload INTO v_sel FROM public.lf_operation_execution_steps s
   JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=p_exec.operation_code
    AND b.step_id=s.step_id AND b.status='ACTIVE_ENFORCEMENT' AND s.status=b.clean_result_value
   WHERE s.execution_id=p_exec.execution_id AND s.step_id='method_selection';
  SELECT s.evidence_payload INTO v_evo FROM public.lf_operation_execution_steps s
   JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=p_exec.operation_code
    AND b.step_id=s.step_id AND b.status='ACTIVE_ENFORCEMENT' AND s.status=b.clean_result_value
   WHERE s.execution_id=p_exec.execution_id AND s.step_id='evolution_decision';
  v_bundle:=v_sel->'verified_update_inputs';
  v_projection:=v_bundle->'steps'->p_step_id;
  IF NOT coalesce(v_verifiable AND (v_policy->>'target'=p_exec.target_code OR
    (v_policy->>'target_source'='ACTIVE_PROFILE_CATALOG' AND p_scope.reuse_targets=ARRAY['ACTIVE_PROFILE_CATALOG']::text[]))
    AND v_policy->>'dependency_version'=p_scope.dependency_version::text
    AND v_policy->>'binding'='VERIFIED_INTENT_SEPARATE_FROM_EXECUTION'
    AND v_sel->>'server_trust_context_source'='run-creacion-perfil-lf'
    AND v_sel->'server_trust_context_valid'='true'::jsonb
    AND v_sel#>>'{server_trust_context,base_sha}'=p_exec.manifest->>'initial_main_revision'
    AND v_sel#>>'{server_trust_context,proof_sha256}'=v_sel->>'profile_assessment_sha256'
    AND v_evo->>'profile_assessment_sha256'=v_sel->>'profile_assessment_sha256'
    AND v_evo->>'decision'='UPDATE' AND v_evo->>'evolution_mode'='PATCH'
    AND NOT (v_evo ? 'scope_expansion_context')
    AND v_bundle->>'schema'='lf-profile-measured-inputs/v1'
    AND v_bundle->>'execution_id'=p_exec.execution_id
    AND v_bundle->>'revision'=p_exec.manifest->>'initial_main_revision'
    AND v_projection->>'contract_sha256'=p_exec.manifest->>'contract_sha'
    AND v_projection->>'target'=p_exec.target_code AND v_projection->>'repository'=p_exec.target_repo
    AND v_projection->>'path'=p_exec.target_path
    AND jsonb_typeof(v_policy->'required')='array'
    AND NOT EXISTS (SELECT FROM jsonb_array_elements_text(v_policy->'required') k
        WHERE nullif(trim(v_projection->>k),'') IS NULL OR jsonb_typeof(v_projection->k)<>'string'
           OR (right(k,7)='_sha256' AND v_projection->>k !~ '^[0-9a-f]{64}$'))
    AND (p_step_id<>'regression_plan' OR v_upstream ? 'step:change_scope'),false)
  THEN
   v_missing:=v_missing||'"VERIFIED_DIFFERENTIAL_INPUTS_REQUIRED"'::jsonb;
  ELSE
   v_inputs:=v_inputs||jsonb_build_object('model_id',v_projection->'model','execution_mode',v_projection->'mode',
    'verified_inputs',v_projection,'revision_pin',v_rev,'decision',v_evo->'decision','evolution_mode',v_evo->'evolution_mode');
   v_match:=v_inputs-'upstream';
   IF p_step_id='regression_plan' THEN
    v_match:=v_match||jsonb_build_object('scope_artifact',v_upstream->'step:change_scope');
   END IF;
  END IF;
 END IF;
 RETURN jsonb_build_object('build_sha256', private.lf_canonical_sha256_v1(v_match), 'build_inputs', v_inputs,
  'complete', jsonb_array_length(v_missing) = 0, 'missing', v_missing, 'dependency_source', v_dep_source,
  'contract_source', v_source, 'identity_verifiable', v_verifiable, 'operation_revision_sha256', v_rev,
  'contract', v_contract, 'judge', v_judge,
  'effect_class', v_class.effect_class, 'never_reuse', v_class.never_reuse, 'facets', v_class.facets);
END $function$;
CREATE OR REPLACE FUNCTION private.lf_harness_normative_calculate_pinned_v1(p_execution_id text, p_stage text, p_context jsonb, p_occurrence jsonb, p_receipt_ids jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE ref0 jsonb; m jsonb; pkg jsonb; calc jsonb; rr jsonb; expected jsonb; observed jsonb; evidence jsonb; material0 jsonb;
 op private.lf_execution_pins_v1; steps private.lf_execution_pins_v1;
 e public.lf_operation_execution%ROWTYPE; event0 record; n int;
BEGIN
 ref0:=private.lf_harness_normative_reference_readback_v1(p_execution_id,p_stage);
 IF ref0->>'state' IS DISTINCT FROM 'PINNED_REFERENCES_RESOLVED' THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason',ref0->>'reason','basis','PINNED','effect_authority',false);
 END IF;
 m:=ref0->'manifest';
 op:=private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION');
 steps:=private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET');
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.operation_code IS DISTINCT FROM op.pin_key
 OR jsonb_typeof(p_context) IS DISTINCT FROM 'object'
 OR jsonb_typeof(p_occurrence) IS DISTINCT FROM 'object'
 OR jsonb_typeof(p_receipt_ids) IS DISTINCT FROM 'array'
 OR p_context->>'operation_code' IS DISTINCT FROM op.pin_key
 OR p_context->>'operation_revision_sha256' IS DISTINCT FROM op.pin_sha256
 OR p_context->>'lifecycle_stage' IS DISTINCT FROM p_stage
 OR p_context->>'effect_scope' IS DISTINCT FROM 'NO_EFFECT'
 OR p_context->>'domain' IS DISTINCT FROM m->>'domain'
 OR p_occurrence->>'execution_id' IS DISTINCT FROM p_execution_id
 OR p_occurrence->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_OCCURRENCE_BINDING_V1'
 OR p_occurrence->>'operation_revision_sha256' IS DISTINCT FROM op.pin_sha256
 OR p_occurrence->>'effect_scope' IS DISTINCT FROM 'NO_EFFECT'
 OR p_occurrence->>'domain' IS DISTINCT FROM p_context->>'domain'
 OR p_occurrence->>'event_contract_ref' IS DISTINCT FROM p_context->>'event_contract_ref'
 OR p_occurrence->>'event_contract_sha256' IS DISTINCT FROM p_context->>'event_contract_sha256'
 OR p_occurrence->'event_contract_version' IS DISTINCT FROM p_context->'event_contract_version'
 OR p_occurrence->>'harness_action' IS DISTINCT FROM p_context->>'harness_action'
 OR p_context->>'occurrence_schema_version' IS DISTINCT FROM p_occurrence->>'schema_version'
 OR coalesce(p_occurrence->>'step_contract_sha256','') !~ '^[0-9a-f]{64}$'
 OR steps.pin_payload#>>ARRAY['steps',p_occurrence->>'step_id'] IS DISTINCT FROM p_occurrence->>'step_contract_sha256'
 OR private.lf_step_stage_v1(e.operation_code,p_occurrence->>'step_id') IS DISTINCT FROM p_stage
 OR NOT private.lf_recorder_revision_matches_v1(p_execution_id,op.pin_sha256,public.lf_operation_revision_sha256_v1(e.operation_code))
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_CONTEXT_MISMATCH',
   'basis','PINNED','effect_authority',false); END IF;
 -- Current source is used only to verify the exact operation revision, never
 -- as a normative substitute. Archive-only context remains explicitly unknown.
 SELECT count(*),min(ev.value->>'event_code') AS event_code INTO event0
 FROM public.lf_operation_contracts c
 CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(c.allowed#>'{lifecycle,events}')='array'
   THEN c.allowed#>'{lifecycle,events}' ELSE '[]'::jsonb END) ev(value)
 WHERE c.operation_code=e.operation_code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
 AND c.allowed#>>'{lifecycle,domain}'=p_context->>'domain'
 AND ev.value->>'step_id'=p_occurrence->>'step_id'
 AND ev.value->>'harness_action'=p_occurrence->>'harness_action'
 AND ev.value->>'step_contract_sha256'=p_occurrence->>'step_contract_sha256'
 AND ev.value->>'event_contract_sha256'=p_occurrence->>'event_contract_sha256'
 AND ('supabase://private/lf_event_type_contracts_v2/'||(ev.value->>'event_code'))=p_occurrence->>'event_contract_ref';
 IF event0.count<>1 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_EVENT_UNATTESTED',
  'basis','PINNED','effect_authority',false); END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('rule_code',r->'rule_code','revision',r->'revision','digest',r->'digest',
  'parameter_refs',r->'parameter_refs') ORDER BY r->>'rule_code'),'[]'::jsonb)
 INTO expected FROM jsonb_array_elements(m->'rules') r;
 pkg:=plataforma.nucleo_consumo_paquete_v1(m->>'node_ref',(m->>'at_utc')::timestamptz,p_context);
 IF pkg->>'status' IS DISTINCT FROM 'COMPOSED'
 OR pkg#>>'{manifest,node_ref}' IS DISTINCT FROM m->>'node_ref'
 OR pkg#>>'{manifest,at_utc}' IS DISTINCT FROM m->>'at_utc'
 OR pkg#>'{manifest,context}' IS DISTINCT FROM p_context
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_PACKAGE_UNAVAILABLE',
  'basis','PINNED','effect_authority',false); END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('rule_code',r->'rule_code','revision',r->'revision','digest',r->'digest',
  'parameter_refs',r->'parameter_refs') ORDER BY r->>'rule_code'),'[]'::jsonb)
 INTO observed FROM jsonb_array_elements(pkg#>'{manifest,rules}') r;
 IF expected IS DISTINCT FROM observed THEN RETURN jsonb_build_object('status','UNDETERMINED',
  'reason','PINNED_NORMATIVE_REFERENCE_DRIFT','basis','PINNED','effect_authority',false); END IF;
 -- Never accept caller facts on the pinned path. Use the same trusted
 -- observation reader as CURRENT, against the historically resolved manifest.
 IF p_receipt_ids='[]'::jsonb THEN
  evidence:=jsonb_build_object('status','UNDETERMINED','observations','[]'::jsonb,'effect_authority',false);
 ELSIF to_regprocedure('private.lf_normative_observations_readback_v1(jsonb,jsonb,jsonb)') IS NULL THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_OBSERVATION_READER_UNAVAILABLE','basis','PINNED','effect_authority',false);
 ELSE
  evidence:=private.lf_normative_observations_readback_v1(pkg->'manifest',p_occurrence,p_receipt_ids);
  IF evidence->>'status' IS DISTINCT FROM 'OBSERVATIONS_READBACK'
    OR jsonb_typeof(evidence->'observations') IS DISTINCT FROM 'array' OR evidence->'observations'='[]'::jsonb
  THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_EVIDENCE_UNRESOLVED','basis','PINNED','effect_authority',false); END IF;
 END IF;
 calc:=plataforma.nucleo_consumo_decision_calcular_v1(m->>'node_ref',(m->>'at_utc')::timestamptz,p_context,p_occurrence,evidence->'observations');
 IF calc->>'package_digest' IS DISTINCT FROM pkg->>'digest'
 OR calc->'manifest' IS DISTINCT FROM pkg->'manifest'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_CALCULATION_DRIFT',
  'basis','PINNED','effect_authority',false); END IF;
 rr:=plataforma.nucleo_consumo_paquete_releer_v1(calc->'manifest',calc->>'package_digest');
 IF rr->>'status' IS DISTINCT FROM 'REPLAYABLE_REFERENCES'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_PACKAGE_UNREPLAYABLE',
  'basis','PINNED','effect_authority',false); END IF;
 IF calc->>'status'='CALCULATED_COMPLIANT' AND evidence->>'status' IS DISTINCT FROM 'OBSERVATIONS_READBACK'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_EVIDENCE_UNRESOLVED','basis','PINNED','effect_authority',false); END IF;
 material0:=jsonb_build_object('occurrence',p_occurrence,'stage_context',p_context,'calculation',calc,
  'historical_readback',rr,'observation_readback',evidence,'status',calc->>'status','effect_authority',false);
 RETURN jsonb_build_object('observation_readback',evidence,'evidence_registered',false,
  'evidence_material',material0,'evidence_material_sha256',private.lf_sha256_jsonb_v1(material0),
  'status',calc->>'status','basis','PINNED','reference_snapshot_sha256',ref0->>'snapshot_sha256',
  'calculation',calc,'historical_readback',rr,'occurrence_authority_verified',false,'fact_authority_verified',false,'effect_authority',false);
END $function$;
CREATE OR REPLACE FUNCTION public.lf_execution_continuation_decide_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; rev private.lf_execution_pins_v1; cs private.lf_execution_pins_v1;
 es private.lf_execution_pins_v1; cur jsonb; cur_rev text; pend jsonb; changed jsonb := '[]'::jsonb; s text;
 lease_live boolean; out jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_EXECUTION_CONTINUATION_V1','execution_id',p_execution_id,'decision','NOT_FOUND'); END IF;
 lease_live := e.lease_owner IS NOT NULL AND e.lease_expires_at > clock_timestamp();
 out := jsonb_build_object('schema_version','LF_EXECUTION_CONTINUATION_V1','execution_id',p_execution_id,'status',e.status,
  'operation_code',e.operation_code,'lease_live',lease_live);
 IF e.status<>'IN_PROGRESS' THEN RETURN out||jsonb_build_object('decision','NOT_CONTINUABLE','code','EXECUTION_STATUS_'||e.status); END IF;
 rev := private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION');
 IF rev.seq IS NULL THEN
  IF EXISTS(SELECT 1 FROM public.lf_operation_execution_steps x WHERE x.execution_id=p_execution_id AND x.step_id<>'init_execution') THEN
   -- Same earlier-pin adapter already used by lf_execution_admit_v1; no new authority.
   cur_rev:=NULL;
   IF to_regprocedure('public.lf_creator_pinned_revision_read_v1(text)') IS NOT NULL THEN
    BEGIN cur_rev:=public.lf_creator_pinned_revision_read_v1(p_execution_id);
    EXCEPTION WHEN OTHERS THEN cur_rev:=NULL; END;
   END IF;
   IF coalesce(cur_rev,'') !~ '^[0-9a-f]{64}$' THEN
    RETURN out||jsonb_build_object('decision','NOT_CONTINUABLE','code','HISTORICAL_ADMISSION_EVIDENCE_REQUIRED');
   END IF;
  END IF;
  RETURN out||jsonb_build_object('decision','ADMIT_REQUIRED','code','EXECUTION_NOT_PINNED');
 END IF;
 es := private.lf_execution_pin_current_v1(p_execution_id,'EFFECT_SCOPE');
 IF es.seq IS NOT NULL AND es.pin_sha256<>private.lf_sha256_jsonb_v1(private.lf_effect_scope_v1(e)) THEN
  RETURN out||jsonb_build_object('decision','SUCCESSOR_REQUIRED','code','EFFECT_SCOPE_CHANGED'); END IF;
 cur_rev := public.lf_operation_revision_sha256_v1(e.operation_code);
 IF NOT private.lf_recorder_revision_matches_v1(p_execution_id,rev.pin_sha256,cur_rev) THEN
  IF e.operation_code='EJECUCION_PERFIL_LF' AND e.manifest->'gate2_auto_materialized'='true'::jsonb THEN
    RETURN out||jsonb_build_object('decision','SUCCESSOR_REQUIRED','code','OPERATION_REVISION_INCOMPATIBLE',
      'action','Verify the qualified succession, original pins and admitted owner lane.');
  END IF;
  -- Revision drift is incompatible only if the contract of a step still pending changed (done steps keep their pins).
  cs := private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET');
  cur := private.lf_step_contract_set_v1(e.operation_code);
  pend := private.lf_execution_cursor_v1(p_execution_id)->'pending_steps';
  FOR s IN SELECT jsonb_array_elements_text(pend) LOOP
   IF cs.seq IS NULL OR (cs.pin_payload->'steps'->>s) IS DISTINCT FROM (cur->>s) THEN changed := changed||to_jsonb(s); END IF;
  END LOOP;
  IF jsonb_array_length(changed)>0 THEN
   RETURN out||jsonb_build_object('decision','SUCCESSOR_REQUIRED','code','OPERATION_REVISION_INCOMPATIBLE','changed_pending_steps',changed); END IF;
  RETURN out||jsonb_build_object('decision','SAME_EXECUTION','code','OPERATION_REVISION_COMPATIBLE_DRIFT');
 END IF;
 RETURN out||jsonb_build_object('decision','SAME_EXECUTION','code',CASE WHEN lease_live THEN 'LEASE_LIVE' ELSE 'RESUMABLE' END);
END $function$;
DO $readback$
DECLARE x record; failures text[]:='{}'; current0 text; v jsonb;
BEGIN
 current0:=public.lf_operation_revision_sha256_v1('EJECUCION_PERFIL_LF');
 IF public.lf_qualification_current_v1('OPERATION','EJECUCION_PERFIL_LF',current0) IS NOT TRUE THEN
   failures:=array_append(failures,'Recover current qualification');
 END IF;
 FOR x IN SELECT e.execution_id,e.target_code,e.manifest->'router_profile_handoff' h,p.pin_sha256
   FROM public.lf_operation_execution e JOIN private.lf_execution_pins_v1 p USING(execution_id)
   WHERE e.operation_code='EJECUCION_PERFIL_LF' AND e.status='IN_PROGRESS' AND p.pin_kind='OPERATION_REVISION'
    AND e.manifest->'no_write'='true'::jsonb AND e.manifest->'gate2_auto_materialized'='true'::jsonb
    AND p.pin_sha256<>current0 AND EXISTS(SELECT FROM private.lf_execution_pins_v1 o
       WHERE o.execution_id=e.execution_id AND o.pin_kind='OWNER_LANE')
    AND NOT EXISTS(SELECT FROM private.lf_harness_execution_deprecation_v1 d WHERE d.execution_id=e.execution_id)
 LOOP
   v:=public.lf_router_profile_execution_handoff_validate_v1(x.h,x.h->>'literal_request',x.target_code);
   IF private.lf_existing_profile_read_v1(x.execution_id,x.h,v) IS NOT TRUE
     OR public.lf_execution_continuation_decide_v1(x.execution_id)->>'decision' IS DISTINCT FROM 'SAME_EXECUTION'
     OR private.lf_recorder_revision_matches_v1(x.execution_id,repeat('0',64),current0) IS NOT FALSE
     OR private.lf_existing_profile_read_v1(x.execution_id,x.h||'{"effect_authority":true}'::jsonb,v) IS NOT FALSE
   THEN failures:=array_append(failures,'Reconcile admitted handoff and pins on '||x.execution_id); END IF;
 END LOOP;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION '%',failures; END IF;
END $readback$;
COMMIT;
