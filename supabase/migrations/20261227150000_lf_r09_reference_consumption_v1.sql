-- T04/R09: reference-only activation; candidate #8073, exact native judge and PG17 readback.
-- Retain explicit deny, selected descriptor pin, READ_ONLY and prior invocation history.
BEGIN;
DO $guard$
DECLARE failures text[]:='{}';
BEGIN
 IF encode(sha256(convert_to(pg_get_functiondef('public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)'::regprocedure),'UTF8')),'hex') IS DISTINCT FROM 'ce270d0a42e7d8b7958f4ec897b61207db639fe269fe5dbb7a2ea2b8defa0e32' THEN failures:=failures||'lf_profile_skill_invoke_selected_v1'::text; END IF;
 IF encode(sha256(convert_to(pg_get_functiondef('public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)'::regprocedure),'UTF8')),'hex') IS DISTINCT FROM '723289a8a658801cf53b019b3d54a9f533cce8c0de3ead277185e040397c0964' THEN failures:=failures||'lf_profile_skill_selection_prepare_context_v1'::text; END IF;
 IF encode(sha256(convert_to(pg_get_functiondef('public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure),'UTF8')),'hex') IS DISTINCT FROM 'f1ecb3017fbf79cae361dc4e0dd245e7f0584984abf7e4a7b7e78e4fb2995489' THEN failures:=failures||'lf_skill_invoke_v1'::text; END IF;
 IF encode(sha256(convert_to(pg_get_functiondef('public.lf_profile_native_spec_contract_v1(text,text,text)'::regprocedure),'UTF8')),'hex') IS DISTINCT FROM '4baac7fc2a537d6763ec246ce5db1f6c0e075f7293c0370e84456286d05c1ca1' THEN failures:=failures||'lf_profile_native_spec_contract_v1'::text; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_capability_current c JOIN public.lf_capability_version_registry r USING(capability_code,version,manifest_sha256) WHERE c.capability_code='TARGETED_EVIDENCE_ACQUISITION' AND c.version='1.0.0' AND c.manifest_sha256='8e5167977369010e3baa2a7694c9544c2b9dddffd4ed4e88a43b677e1abb525d') THEN failures:=failures||'CAPABILITY_PIN'::text; END IF;
 IF EXISTS(SELECT 1 FROM public.lf_skill_catalog_v1 WHERE skill_code='TARGETED_EVIDENCE_ACQUISITION') THEN failures:=failures||'REFERENCE_ALREADY_EXISTS'::text; END IF;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION 'R09_REFERENCE_SOURCE_DRIFT %',failures USING HINT='Reconcile exact source or current capability, then requalify before activation.'; END IF;
END $guard$;
CREATE FUNCTION private.lf_r06_bound_subscription_v1(p_id text,p_skill text,p_input jsonb) RETURNS jsonb
LANGUAGE sql STABLE SET search_path TO pg_catalog,public,private AS $f$
 SELECT s->'applicability_contract'
 FROM public.lf_operation_execution e
 CROSS JOIN LATERAL jsonb_array_elements(private.skill_resolve_v1(e.target_code,e.manifest#>>'{router_profile_handoff,channel}',jsonb_build_object('input',jsonb_build_object('execution_id',e.execution_id),'request_text',e.manifest#>>'{router_profile_handoff,literal_request}'))->'skills') s
 JOIN public.lf_skill_catalog_v1 c ON c.skill_code=s->>'skill_code'
 WHERE e.execution_id=p_id AND e.status='IN_PROGRESS' AND e.operation_code='EJECUCION_PERFIL_LF'
 AND e.target_type='PERFIL' AND p_input->>'execution_id'=p_id AND s->>'skill_code'=p_skill
 AND s->>'reason'='SUBSCRIPTION' AND s->>'effect'='READ_ONLY' AND s->>'required_operation'=e.operation_code
 AND c.opener_fn IS NULL AND c.child_caller IS NULL AND c.runtime_slug IS NULL
 AND s->'owner_decision_required'='false'::jsonb
 AND (e.manifest#>'{skill_selection_decision,selected_skill_codes}') ? p_skill
 AND e.manifest#>>'{skill_selection_decision,review_mode}'='CURRENT_CONTEXT_REVIEW'
 AND e.manifest#>>ARRAY['skill_selection_decision','descriptor_revisions',p_skill]=s->>'source_revision'
 AND NOT EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 p WHERE p.profile_code=e.target_code AND p.skill_code=p_skill)
$f$;
REVOKE ALL ON FUNCTION private.lf_r06_bound_subscription_v1(text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION public.lf_skill_h_targeted_evidence_reference_v1(p_input jsonb) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path TO pg_catalog,public,private AS $f$
DECLARE result jsonb; ref text; expected text; actual text; consumer text;
BEGIN
 SELECT d.descriptor->>'capability_manifest_sha256',d.descriptor->>'capability_reference'
 INTO expected,ref FROM public.lf_skill_selection_registry_v1 d WHERE d.skill_code='TARGETED_EVIDENCE_ACQUISITION' AND d.descriptor_status='CURRENT';
 SELECT c.manifest_sha256 INTO actual FROM public.lf_capability_current c JOIN public.lf_capability_version_registry r USING(capability_code,version,manifest_sha256)
 WHERE c.capability_code='TARGETED_EVIDENCE_ACQUISITION' AND split_part(c.version,'.',1)='1';
 IF ref IS DISTINCT FROM 'TARGETED_EVIDENCE_ACQUISITION@1' OR expected IS NULL OR actual IS DISTINCT FROM expected THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','CAPABILITY_REFERENCE_PIN_MISMATCH'); END IF;
 IF jsonb_typeof(p_input->'request') IS DISTINCT FROM 'object' THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','CAPABILITY_REQUEST_REQUIRED'); END IF;
 SELECT e.target_code INTO consumer FROM public.lf_operation_execution e WHERE e.execution_id=p_input->>'execution_id' AND e.status='IN_PROGRESS' AND e.operation_code='EJECUCION_PERFIL_LF';
 IF consumer IS NULL OR (p_input#>>'{request,consumer_ref}' IS NOT NULL AND p_input#>>'{request,consumer_ref}' IS DISTINCT FROM consumer) THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','CAPABILITY_CONSUMER_MISMATCH'); END IF;
 result:=public.lf_targeted_evidence_acquisition_plan_v1((p_input->'request')||jsonb_build_object('consumer_ref',consumer));
 IF result->'effects_executed' IS DISTINCT FROM 'false'::jsonb OR
    ((result->>'state'='CONTINUE' AND result->>'code'='NEXT_MINIMAL_EVIDENCE_SELECTED') OR
     (result->>'state'='STOP' AND result->>'code' IN ('STOP_DECISION_RESOLVED','STOP_NO_DECISION_CHANGING_EVIDENCE'))) IS NOT TRUE THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code',coalesce(result->>'code','CAPABILITY_INVALID_RESULT'),'planner_result',result); END IF;
 RETURN jsonb_build_object('status','COMPLETED','planner_result',result,'capability_reference',ref,'manifest_sha256',actual,'effect_authority',false);
END $f$;
REVOKE ALL ON FUNCTION public.lf_skill_h_targeted_evidence_reference_v1(jsonb) FROM PUBLIC,anon,authenticated,service_role;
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
   v_app_contract:=private.lf_r06_bound_subscription_v1(p_execution_id,p_skill_code,p_input);
 END IF;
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
$function$;

-- Exact single-anchor patch follows the deployed SC07/J18 precedent. No new
-- dynamic handler dispatch: the unchanged invoker source is pinned and its ACL verified.
DO $invoker_patch$
DECLARE fn regprocedure:='public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure;
 source text; patched text; acl aclitem[]; old text:=$old$    ) then v_code:='SKILL_BUSINESS_POLICY_NOT_AUTHORIZED';$old$;
 revised text:=$new$      or private.lf_r06_bound_subscription_v1(p_execution_id,p_skill,p_input) IS NOT NULL
    ) then v_code:='SKILL_BUSINESS_POLICY_NOT_AUTHORIZED';$new$;
BEGIN
 SELECT pg_get_functiondef(oid),proacl INTO STRICT source,acl FROM pg_proc WHERE oid=fn;
 IF encode(sha256(convert_to(source,'UTF8')),'hex') IS DISTINCT FROM 'f1ecb3017fbf79cae361dc4e0dd245e7f0584984abf7e4a7b7e78e4fb2995489'
 OR (length(source)-length(replace(source,old,'')))/length(old)<>1 THEN
  RAISE EXCEPTION 'R09_INVOKER_ANCHOR_DRIFT' USING HINT='Reconcile exact invoker source and requalify.';
 END IF;
 patched:=replace(source,old,revised);
 EXECUTE patched;
 IF pg_get_functiondef(fn) IS DISTINCT FROM patched OR (SELECT proacl FROM pg_proc WHERE oid=fn) IS DISTINCT FROM acl THEN
  RAISE EXCEPTION 'R09_INVOKER_READBACK_DRIFT' USING HINT='Preserve all unchanged code and grants.';
 END IF;
END $invoker_patch$;

CREATE OR REPLACE FUNCTION public.lf_profile_native_spec_contract_v1(p_profile text, p_skill text, p_channel text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
 SELECT coalesce((SELECT p.applicability_contract->'native_spec_preparation'||jsonb_build_object('descriptor_revision',d.source_revision,'source_ref',d.source_ref,'specialized_target_resolution',p.applicability_contract->'specialized_target_resolution','fresh_candidate_binding',p.applicability_contract->'fresh_candidate_binding','terminal_effect_output',p.applicability_contract->'terminal_effect_output')
 FROM public.lf_skill_selector_policy_v1 p JOIN public.lf_skill_catalog_v1 c USING(skill_code) JOIN public.lf_skill_selection_registry_v1 d USING(skill_code)
 WHERE p.profile_code=p_profile AND p.skill_code=p_skill AND p.enabled AND p_channel=ANY(p.channels)
 AND p.allowed_effects=ARRAY['READ_ONLY']::text[] AND NOT p.owner_decision_required AND c.status='READY' AND c.effect='READ_ONLY'
 AND c.required_operation=p.required_operation AND d.descriptor_status='CURRENT'
 AND jsonb_typeof(p.applicability_contract->'native_spec_preparation')='object'
 AND p.applicability_contract#>'{native_spec_preparation,generic_auto_invoke}'='false'::jsonb),(
      SELECT s#>'{descriptor,native_spec_preparation}'||jsonb_build_object('descriptor_revision',s->>'source_revision','source_ref',s->>'source_ref')
      FROM jsonb_array_elements(private.skill_resolve_v1(p_profile,p_channel,'{}'::jsonb)->'skills') s
      JOIN public.lf_skill_catalog_v1 c ON c.skill_code=s->>'skill_code'
      WHERE s->>'skill_code'=p_skill AND s->>'reason'='SUBSCRIPTION'
      AND s->>'selection_mode'='SEMANTIC_OPTIONAL' AND s->>'effect'='READ_ONLY'
      AND s->>'required_operation'='EJECUCION_PERFIL_LF'
      AND s->'owner_decision_required'='false'::jsonb
      AND c.opener_fn IS NULL AND c.child_caller IS NULL AND c.runtime_slug IS NULL
      AND jsonb_typeof(s#>'{descriptor,native_spec_preparation}')='object'
      AND s#>'{descriptor,native_spec_preparation,generic_auto_invoke}'='false'::jsonb
      AND s#>>'{descriptor,native_spec_preparation,preparation_owner}'='SELECTED_NATIVE_PROFILE'
      AND s#>>'{descriptor,native_spec_preparation,request_schema}'='LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1'
      AND s#>>'{descriptor,native_spec_preparation,next_action}'='PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT'
      AND s#>'{descriptor,native_spec_preparation,required_input}'=to_jsonb(c.input_required)
      AND 'execution_id'=ANY(c.input_required)
      AND NOT EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 p WHERE p.profile_code=p_profile AND p.skill_code=p_skill)
    ))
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
 r record;n integer;k text;v_resolution jsonb;v_subscriptions jsonb;
BEGIN
 IF nullif(btrim(coalesce(p_profile_code,'')),'') IS NULL
 OR NOT EXISTS(SELECT 1 FROM public.lf_profile_selector_policy_v1 p WHERE p_channel=ANY(p.channels))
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
 v_resolution:=private.skill_resolve_v1(p_profile_code,p_channel,v_ctx);
 IF v_resolution#>>'{validation_report,verdict}' IS DISTINCT FROM 'PASS' THEN
   RETURN jsonb_build_object('status','BLOCKED',
     'blocking_code',v_resolution#>>'{validation_report,failures,0,code}',
     'skill_code',v_resolution#>>'{validation_report,failures,0,detail,skill_code}',
     'validation_report',v_resolution->'validation_report');
 END IF;
 FOR r IN SELECT * FROM jsonb_to_recordset(v_resolution->'skills') AS x(
   skill_code text,selection_mode text,required_operation text,allowed_effects text[],
   catalog_status text,effect text,catalog_operation text,handler_fn text,input_required text[],
   descriptor_status text,descriptor jsonb,source_revision text,source_ref text)
 ORDER BY skill_code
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
   AND NOT (nullif(v_input->>'execution_id','') IS NOT NULL
      AND EXISTS(SELECT 1 FROM jsonb_array_elements(v_resolution->'skills') s
       JOIN public.lf_skill_catalog_v1 c ON c.skill_code=s->>'skill_code'
       WHERE s->>'skill_code'=r.skill_code AND s->>'reason'='SUBSCRIPTION'
       AND s->>'selection_mode'='SEMANTIC_OPTIONAL' AND s->>'effect'='READ_ONLY'
       AND s->>'required_operation'='EJECUCION_PERFIL_LF'
       AND s->'owner_decision_required'='false'::jsonb
       AND c.opener_fn IS NULL AND c.child_caller IS NULL AND c.runtime_slug IS NULL
       AND jsonb_typeof(s#>'{descriptor,native_spec_preparation}')='object'
       AND s#>'{descriptor,native_spec_preparation,generic_auto_invoke}'='false'::jsonb
       AND s#>>'{descriptor,native_spec_preparation,preparation_owner}'='SELECTED_NATIVE_PROFILE'
       AND s#>>'{descriptor,native_spec_preparation,request_schema}'='LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1'
       AND s#>>'{descriptor,native_spec_preparation,next_action}'='PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT'
       AND s#>'{descriptor,native_spec_preparation,required_input}'=to_jsonb(c.input_required)
       AND 'execution_id'=ANY(c.input_required)
       AND NOT EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 p WHERE p.profile_code=p_profile_code AND p.skill_code=r.skill_code)))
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
   IF jsonb_array_length(v_candidates)=1 AND v_candidates->0->>'effect'='READ_ONLY' AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_resolution->'skills') s WHERE s->>'reason'='SUBSCRIPTION' AND s->>'skill_code'=v_candidates->0->>'skill_code') THEN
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
 -- Projection only: the governed VOLATILE selection paths persist this exact snapshot.
 SELECT coalesce(jsonb_agg(jsonb_build_object(
   'profile_code',p_profile_code,'channel',p_channel,'skill_code',s->>'skill_code',
   'reason',s->>'reason','policy_skill_code',s->>'policy_skill_code',
   'descriptor_version',s#>>'{descriptor,schema_version}',
   'descriptor_revision',s->>'source_revision','source_ref',s->>'source_ref')
   ORDER BY s->>'skill_code'),'[]'::jsonb)
 INTO v_subscriptions FROM jsonb_array_elements(v_resolution->'skills') s
 WHERE s->>'reason'='SUBSCRIPTION';
 RETURN jsonb_build_object('status','READY','skills',v_required||v_selected,
  'selection_status',CASE WHEN p_decision IS NULL AND (jsonb_array_length(v_candidates)>1 OR
       EXISTS(SELECT 1 FROM jsonb_array_elements(v_candidates) c JOIN jsonb_array_elements(v_resolution->'skills') s
         ON s->>'skill_code'=c->>'skill_code' WHERE s->>'reason'='SUBSCRIPTION'))
      THEN 'SKILL_SELECTION_PENDING_FINDING' ELSE 'SKILL_SELECTION_REQUESTED' END,
  'next_action','SUBMIT_SKILL_SELECTION','selected_skill_codes',coalesce(v_choices,'[]'::jsonb),
  'skill_candidates',v_candidates,'unavailable_skills',v_unavailable,
  'content_findings',v_findings,'required_skills',v_required,
  'profile_code',p_profile_code,'channel',p_channel,'continuation_allowed',true,
  'selection_mode','OPTIONAL_FAIL_OPEN','maximum_selected_skills',2)
 || CASE WHEN jsonb_array_length(v_subscriptions)>0
 THEN jsonb_build_object('subscription_observations',v_subscriptions) ELSE '{}'::jsonb END;
END $function$;
INSERT INTO public.lf_skill_catalog_v1(skill_code, description, required_operation, handler_fn, effect, input_required, status)
VALUES ('TARGETED_EVIDENCE_ACQUISITION','Choose only material evidence which can change the pending decision; stop when exhausted.','EJECUCION_PERFIL_LF','lf_skill_h_targeted_evidence_reference_v1','READ_ONLY',ARRAY['execution_id','request'],'READY');
INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor,source_kind,source_ref,source_revision,descriptor_status,stale_reason)
VALUES ('TARGETED_EVIDENCE_ACQUISITION',$descriptor${"schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","domain":"CAPABILITY","tags":["UNIVERSAL"],"description":"Choose only material evidence which can change the pending decision; stop when exhausted.","selection_evidence":[{"kind":"PURPOSE","value":"Domain-agnostic deterministic read-only planner","source_section":"contract"},{"kind":"BOUNDARY","value":"Requires unresolved reasons and available candidates; does not fetch, approve, or execute effects","source_section":"contract"}],"capability_reference":"TARGETED_EVIDENCE_ACQUISITION@1","capability_manifest_sha256":"8e5167977369010e3baa2a7694c9544c2b9dddffd4ed4e88a43b677e1abb525d","native_spec_preparation":{"next_action":"PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT","request_schema":"LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1","required_input":["execution_id","request"],"preparation_owner":"SELECTED_NATIVE_PROFILE","generic_auto_invoke":false}}$descriptor$::jsonb,'CAPABILITY_REFERENCE','supabase://public.lf_targeted_evidence_acquisition_plan_v1','sha256:8e5167977369010e3baa2a7694c9544c2b9dddffd4ed4e88a43b677e1abb525d','CURRENT',NULL);
-- Readback does not fabricate an execution, selection, invocation or professional judgment.
DO $verify$
DECLARE failures text[]:='{}'; p record; s jsonb;
BEGIN
 FOR p IN SELECT profile_code,unnest(channels) channel FROM public.lf_skill_selector_policy_v1 WHERE skill_code='*' AND enabled AND profile_code IN ('PERFIL-QUALITY-PACK','PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF') LOOP
  s:=public.lf_profile_native_spec_contract_v1(p.profile_code,'TARGETED_EVIDENCE_ACQUISITION',p.channel);
  IF s->'required_input' IS DISTINCT FROM '["execution_id","request"]'::jsonb OR s->'generic_auto_invoke' IS DISTINCT FROM 'false'::jsonb OR s->>'descriptor_revision' IS DISTINCT FROM 'sha256:8e5167977369010e3baa2a7694c9544c2b9dddffd4ed4e88a43b677e1abb525d' THEN failures:=failures||(p.profile_code||':'||p.channel); END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 WHERE skill_code='TARGETED_EVIDENCE_ACQUISITION') THEN failures:=failures||'unexpected_exact_policy'::text; END IF;
 IF has_function_privilege('service_role','private.lf_r06_bound_subscription_v1(text,text,jsonb)','EXECUTE') OR has_function_privilege('service_role','public.lf_skill_h_targeted_evidence_reference_v1(jsonb)','EXECUTE') THEN failures:=failures||'unexpected_execution_grant'::text; END IF;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION 'R09_REFERENCE_READBACK_FAILED %',failures USING HINT='Reconcile subscription, source, and existing authority; do not widen privileges.'; END IF;
END $verify$;
COMMIT;
