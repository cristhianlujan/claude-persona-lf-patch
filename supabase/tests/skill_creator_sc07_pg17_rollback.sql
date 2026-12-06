\set ON_ERROR_STOP on
-- SC-07 frozen candidate CI adaptation. Exact live function source, projection fixtures, no remote writes.
-- Frozen source pg17_sc07.sql SHA256 202b71cdfac9a09903c717cdcb7b3ab952739269f8f6566a6acae3af3a5542f8.
-- No full Router/IG execution or integral-closure qualification; explicit oracle-only cases below.
SELECT current_database() AS db_name,current_setting('server_version_num') AS pg_version,inet_server_addr() AS observed_server_addr,:'expected_server_addr' AS expected_server_addr;
SELECT current_database()='lf_sc07_sandbox' AND current_setting('server_version_num')::integer BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AND to_regclass('public.lf_operation_registry') IS NULL AND to_regclass('public.lf_skill_catalog_v1') IS NULL AS safe_target \gset
\if :safe_target
\else
  SELECT 1/0;
\endif
BEGIN;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN;
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE TABLE public.lf_operation_execution(execution_id text primary key,operation_code text,status text,target_code text,target_type text,manifest jsonb,request_sha256 text,idempotency_key text,created_by_execution_id text,target_repo text,target_path text);
CREATE TABLE public.lf_profile_selection_registry_v1(profile_code text,descriptor_status text);
CREATE TABLE public.lf_profile_selector_policy_v1(profile_code text,channels text[]);
CREATE TABLE public.lf_skill_selector_policy_v1(profile_code text,skill_code text,required_operation text,channels text[],allowed_effects text[],selection_mode text,enabled boolean,applicability_contract jsonb,owner_decision_required boolean,primary key(profile_code,skill_code,required_operation));
CREATE TABLE public.lf_skill_catalog_v1(skill_code text primary key,status text,effect text,required_operation text,handler_fn text,input_required text[],opener_fn text);
CREATE TABLE public.lf_skill_selection_registry_v1(skill_code text,descriptor_status text,descriptor jsonb,source_revision text,source_ref text);
CREATE TABLE public.lf_profile_write_authority_v1(profile_code text,operation_code text,status text);
CREATE TABLE public.lf_skill_invocation_v1(skill_run_id text primary key,skill_code text,parent_execution_id text,profile_code text,status text,blocking_code text,input_sha256 text,output jsonb,evidence_ref text,child_execution_id text);
CREATE TABLE public.lf_profile_skill_selection_receipt_v1(skill_run_id text primary key,parent_execution_id text,skill_code text,profile_code text,channel text,selection_mode text,selection_evidence jsonb,selection_sha256 text);
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text,status text,evidence_payload jsonb);
CREATE TABLE public.fixture_calls(input jsonb);
CREATE FUNCTION public.fixture_handler(p jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN INSERT INTO public.fixture_calls VALUES(p); RETURN jsonb_build_object('status','COMPLETED','fixture',true); END$$;
-- Fixture boundaries outside the functions under test. No real Router/IG effect or actual skill creation.
CREATE FUNCTION public.lf_skill_child_caller_manifest_v1(text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
CREATE FUNCTION public.lf_skill_rule_child_readback_v1(text,text,text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
CREATE TABLE public.lf_operation_registry(operation_code text,version text,status text,created_by_execution_id text,updated_by_execution_id text);
INSERT INTO public.lf_operation_registry SELECT * FROM jsonb_populate_record(NULL::public.lf_operation_registry,$snapshot${"status":"PRODUCCION_CONTROLADA_READ_ONLY","version":"v0.8","operation_code":"CREACION_SKILL_LF","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"}$snapshot$::jsonb);

CREATE TABLE public.lf_operation_step_contracts(operation_code text,step_id text,created_by_execution_id text,updated_by_execution_id text);
INSERT INTO public.lf_operation_step_contracts SELECT * FROM jsonb_populate_record(NULL::public.lf_operation_step_contracts,$snapshot${"step_id":"creator_asset","operation_code":"CREACION_SKILL_LF","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"}$snapshot$::jsonb);

CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text,step_id text,created_by_execution_id text,updated_by_execution_id text);
INSERT INTO public.lf_operation_step_judge_bindings SELECT * FROM jsonb_populate_record(NULL::public.lf_operation_step_judge_bindings,$snapshot${"step_id":"creator_asset","operation_code":"CREACION_SKILL_LF","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"}$snapshot$::jsonb);

-- LIVE MD5 1837873ff152a31db399327dec0f6c11 fn_lf_operation_provenance_guard_v1()
CREATE OR REPLACE FUNCTION public.fn_lf_operation_provenance_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_created_operation text;
  v_updated_operation text;
  v_created_status text;
  v_updated_status text;
  v_created_manifest jsonb;
  v_updated_manifest jsonb;
  v_validate_created boolean;
  v_validate_updated boolean;
  v_target_status text;
  v_created_bootstrap_allowed boolean := false;
  v_updated_bootstrap_allowed boolean := false;
  v_created_runtime_update_allowed boolean := false;
  v_updated_runtime_update_allowed boolean := false;
begin
  if tg_op = 'UPDATE' and new.operation_code is distinct from old.operation_code then
    raise exception 'LF_OPERATION_PROVENANCE_OPERATION_CODE_IMMUTABLE:%:%', old.operation_code, new.operation_code
      using errcode = '23514';
  end if;

  v_validate_created := tg_op = 'INSERT'
    or (tg_op = 'UPDATE' and new.created_by_execution_id is distinct from old.created_by_execution_id);
  v_validate_updated := tg_op = 'INSERT'
    or (tg_op = 'UPDATE' and new.updated_by_execution_id is distinct from old.updated_by_execution_id);

  if tg_table_name = 'lf_operation_registry' then
    v_target_status := new.status;
  else
    select r.status into v_target_status
    from public.lf_operation_registry r
    where r.operation_code = new.operation_code;
  end if;

  if v_validate_created then
    if new.created_by_execution_id is null or btrim(new.created_by_execution_id) = '' or new.created_by_execution_id = 'UNKNOWN' then
      raise exception 'LF_OPERATION_PROVENANCE_CREATED_EXECUTION_REQUIRED'
        using errcode = '23514';
    end if;

    select e.operation_code,e.status,e.manifest
      into v_created_operation,v_created_status,v_created_manifest
    from public.lf_operation_execution e
    where e.execution_id = new.created_by_execution_id;

    if v_created_operation is null then
      raise exception 'LF_OPERATION_PROVENANCE_CREATED_EXECUTION_MISSING:%', new.created_by_execution_id
        using errcode = '23503';
    end if;

    v_created_bootstrap_allowed :=
      v_created_operation = 'VULNERABILITY_COVERAGE_REPAIR_LF'
      and v_created_status = 'IN_PROGRESS'
      and coalesce((v_created_manifest->>'governance_bootstrap')::boolean,false) = true
      and v_created_manifest->>'bootstrap_operation_code' = new.operation_code
      and coalesce(v_created_manifest->>'bootstrap_status_ceiling','') = 'SANDBOX_ACTIVE'
      and v_target_status in ('SANDBOX_ACTIVE','CANDIDATO_READ_ONLY');

    v_created_runtime_update_allowed :=
      v_created_operation = 'ACTUALIZACION_RUNTIME_EJECUCION_PERFIL_LF'
      and v_created_status = 'IN_PROGRESS'
      and coalesce((v_created_manifest->>'runtime_update_governed')::boolean,false) = true
      and v_created_manifest->>'target_operation' = new.operation_code;

    if v_created_operation <> new.operation_code
       and not v_created_bootstrap_allowed
       and not v_created_runtime_update_allowed then
      raise exception 'LF_OPERATION_PROVENANCE_CREATED_SCOPE_MISMATCH:%:%:%',
        new.created_by_execution_id, v_created_operation, new.operation_code
        using errcode = '23514';
    end if;
  end if;

  if v_validate_updated and new.updated_by_execution_id is not null and btrim(new.updated_by_execution_id) <> '' then
    select e.operation_code,e.status,e.manifest
      into v_updated_operation,v_updated_status,v_updated_manifest
    from public.lf_operation_execution e
    where e.execution_id = new.updated_by_execution_id;

    if v_updated_operation is null then
      raise exception 'LF_OPERATION_PROVENANCE_UPDATED_EXECUTION_MISSING:%', new.updated_by_execution_id
        using errcode = '23503';
    end if;

    v_updated_bootstrap_allowed :=
      v_updated_operation = 'VULNERABILITY_COVERAGE_REPAIR_LF'
      and v_updated_status = 'IN_PROGRESS'
      and coalesce((v_updated_manifest->>'governance_bootstrap')::boolean,false) = true
      and v_updated_manifest->>'bootstrap_operation_code' = new.operation_code
      and coalesce(v_updated_manifest->>'bootstrap_status_ceiling','') = 'SANDBOX_ACTIVE'
      and v_target_status in ('SANDBOX_ACTIVE','CANDIDATO_READ_ONLY');

    v_updated_runtime_update_allowed :=
      v_updated_operation = 'ACTUALIZACION_RUNTIME_EJECUCION_PERFIL_LF'
      and v_updated_status = 'IN_PROGRESS'
      and coalesce((v_updated_manifest->>'runtime_update_governed')::boolean,false) = true
      and v_updated_manifest->>'target_operation' = new.operation_code;

    if v_updated_operation <> new.operation_code
       and not v_updated_bootstrap_allowed
       and not v_updated_runtime_update_allowed then
      raise exception 'LF_OPERATION_PROVENANCE_UPDATED_SCOPE_MISMATCH:%:%:%',
        new.updated_by_execution_id, v_updated_operation, new.operation_code
        using errcode = '23514';
    end if;
  end if;

  return new;
end;
$function$;

-- LIVE MD5 5518b63ac3a1707ffeda5989a9f1d5c4 lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)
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
$function$;

-- LIVE MD5 451f8e4deebde034a5271184187c37c8 lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)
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
 r record;n integer;k text;
BEGIN
 IF nullif(btrim(coalesce(p_profile_code,'')),'') IS NULL
 OR p_channel NOT IN ('PRODUCTO','PROGRAMACION','OPERACIONES')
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
 FOR r IN SELECT p.skill_code,p.selection_mode,p.required_operation,p.allowed_effects,
      c.status AS catalog_status,c.effect,c.required_operation AS catalog_operation,c.handler_fn,
      c.input_required,d.descriptor_status,d.descriptor,d.source_revision,d.source_ref
   FROM public.lf_skill_selector_policy_v1 p
   LEFT JOIN public.lf_skill_catalog_v1 c USING(skill_code)
   LEFT JOIN public.lf_skill_selection_registry_v1 d USING(skill_code)
   WHERE p.profile_code=p_profile_code AND p.enabled AND p_channel=ANY(p.channels)
     AND (
       NOT (p.applicability_contract ? 'selection_business')
       OR EXISTS (
         SELECT 1
         FROM public.lf_operation_execution parent
         WHERE parent.execution_id=v_ctx#>>'{input,execution_id}'
           AND parent.operation_code='EJECUCION_PERFIL_LF'
           AND parent.status='IN_PROGRESS'
           AND parent.target_code=p_profile_code
           AND parent.manifest#>>'{router_profile_handoff,channel}'=p_channel
           AND parent.manifest#>>'{router_profile_handoff,business}'=
               p.applicability_contract->>'selection_business'
           AND parent.manifest#>>'{router_profile_handoff,literal_request}'=
               v_ctx->>'request_text'
       )
     )
   ORDER BY p.skill_code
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
   IF jsonb_array_length(v_candidates)=1 AND v_candidates->0->>'effect'='READ_ONLY' THEN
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
 RETURN jsonb_build_object('status','READY','skills',v_required||v_selected,
  'selection_status',CASE WHEN jsonb_array_length(v_candidates)>1 AND p_decision IS NULL
      THEN 'SKILL_SELECTION_PENDING_FINDING' ELSE 'SKILL_SELECTION_REQUESTED' END,
  'next_action','SUBMIT_SKILL_SELECTION','selected_skill_codes',coalesce(v_choices,'[]'::jsonb),
  'skill_candidates',v_candidates,'unavailable_skills',v_unavailable,
  'content_findings',v_findings,'required_skills',v_required,
  'profile_code',p_profile_code,'channel',p_channel,'continuation_allowed',true,
  'selection_mode','OPTIONAL_FAIL_OPEN','maximum_selected_skills',2);
END $function$;

-- LIVE MD5 0b6973d8fa94fb0c0d100743058e6be4 lf_skill_invoke_v1(text,text,jsonb)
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
  return jsonb_build_object('status','COMPLETED','skill_run_id',v_run,'output',v_out,'evidence_ref',v_ev,'next_action','CONTINUE_PROFILE');
end $function$;

DO $verify$ BEGIN
 IF md5(pg_get_functiondef('public.fn_lf_operation_provenance_guard_v1()'::regprocedure)) IS DISTINCT FROM '1837873ff152a31db399327dec0f6c11' THEN RAISE EXCEPTION 'SC07_FIXTURE_FUNCTION_DRIFT fn_lf_operation_provenance_guard_v1'; END IF;
 IF md5(pg_get_functiondef('public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM '5518b63ac3a1707ffeda5989a9f1d5c4' THEN RAISE EXCEPTION 'SC07_FIXTURE_FUNCTION_DRIFT lf_profile_skill_invoke_selected_v1'; END IF;
 IF md5(pg_get_functiondef('public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM '451f8e4deebde034a5271184187c37c8' THEN RAISE EXCEPTION 'SC07_FIXTURE_FUNCTION_DRIFT lf_profile_skill_selection_prepare_context_v1'; END IF;
 IF md5(pg_get_functiondef('public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '0b6973d8fa94fb0c0d100743058e6be4' THEN RAISE EXCEPTION 'SC07_FIXTURE_FUNCTION_DRIFT lf_skill_invoke_v1'; END IF;
END $verify$;
CREATE TRIGGER trg_lf_operation_registry_provenance_guard_v1 BEFORE INSERT OR UPDATE OF operation_code, created_by_execution_id, updated_by_execution_id ON public.lf_operation_registry FOR EACH ROW EXECUTE FUNCTION public.fn_lf_operation_provenance_guard_v1();
CREATE TRIGGER trg_lf_operation_step_contracts_provenance_guard_v1 BEFORE INSERT OR UPDATE OF operation_code, created_by_execution_id, updated_by_execution_id ON public.lf_operation_step_contracts FOR EACH ROW EXECUTE FUNCTION public.fn_lf_operation_provenance_guard_v1();
CREATE TRIGGER trg_lf_operation_step_judge_bindings_provenance_guard_v1 BEFORE INSERT OR UPDATE OF operation_code, created_by_execution_id, updated_by_execution_id ON public.lf_operation_step_judge_bindings FOR EACH ROW EXECUTE FUNCTION public.fn_lf_operation_provenance_guard_v1();
REVOKE ALL ON FUNCTION public.lf_skill_invoke_v1(text,text,jsonb),public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.lf_skill_invoke_v1(text,text,jsonb),public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb) TO anon,authenticated,service_role;
CREATE TEMP TABLE fixture_acl AS SELECT proname,proacl::text AS acl FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname IN ('lf_skill_invoke_v1','lf_profile_skill_invoke_selected_v1','lf_profile_skill_selection_prepare_context_v1');
DO $$BEGIN
 IF has_function_privilege('anon','public.lf_skill_invoke_v1(text,text,jsonb)','EXECUTE') OR has_function_privilege('authenticated','public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)','EXECUTE') OR NOT has_function_privilege('service_role','public.lf_skill_invoke_v1(text,text,jsonb)','EXECUTE') OR NOT has_function_privilege('anon','public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)','EXECUTE') THEN RAISE EXCEPTION 'SC07_FIXTURE_ACL_MISMATCH'; END IF;
END$$;
CREATE FUNCTION public.lf_profile_execution_plan_for_run_v1(p_id text,p_decision jsonb) RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.lf_profile_skill_selection_prepare_context_v1(target_code,manifest#>>'{router_profile_handoff,channel}',p_decision,jsonb_build_object('profile_code',target_code,'channel',manifest#>>'{router_profile_handoff,channel}','step','40','request_text',manifest#>>'{router_profile_handoff,literal_request}','input',jsonb_build_object('execution_id',execution_id))) FROM public.lf_operation_execution WHERE execution_id=p_id
$$;
INSERT INTO public.lf_profile_selection_registry_v1 VALUES ('UI','CURRENT'),('OTHER','CURRENT');
INSERT INTO public.lf_profile_selector_policy_v1 VALUES ('UI',ARRAY['PRODUCTO','OPERACIONES']),('OTHER',ARRAY['PRODUCTO','OPERACIONES']);
INSERT INTO public.lf_skill_catalog_v1 VALUES ('FIXTURE','READY','READ_ONLY','EJECUCION_PERFIL_LF','fixture_handler',ARRAY['execution_id'],NULL);
INSERT INTO public.lf_skill_selection_registry_v1 VALUES ('FIXTURE','CURRENT','{"schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1"}','fixture-revision','fixture-source');
INSERT INTO public.lf_skill_selector_policy_v1 VALUES ('UI','FIXTURE','EJECUCION_PERFIL_LF',ARRAY['PRODUCTO'],ARRAY['READ_ONLY'],'SEMANTIC_OPTIONAL',true,'{"selection_business":"SALY"}',false);
INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,manifest) VALUES ('BASE','EJECUCION_PERFIL_LF','IN_PROGRESS','UI','{"router_profile_handoff":{"channel":"PRODUCTO","business":"LF","literal_request":"fixture"}}');
DO $$DECLARE v jsonb;BEGIN v:=public.lf_skill_invoke_v1('FIXTURE','BASE','{"execution_id":"BASE"}'); IF v->>'status' IS DISTINCT FROM 'COMPLETED' OR (SELECT count(*) FROM public.fixture_calls)<>1 THEN RAISE EXCEPTION 'BASELINE_BYPASS_NOT_REPRODUCED %',v; END IF; RAISE NOTICE 'PASS baseline_bypass (defect reproduced on fixture)'; END$$;
TRUNCATE public.fixture_calls,public.lf_skill_invocation_v1;
-- Reject the actual migration without the synthetic, exact-bound Train fixture.
SAVEPOINT missing_train;
\set ON_ERROR_STOP off
\i :migration_path
\set observed_state :SQLSTATE
\set ON_ERROR_STOP on
ROLLBACK TO SAVEPOINT missing_train;
SELECT :'observed_state'='P0001' AS expected_rejection \gset
\if :expected_rejection
  \echo 'PASS missing_train_receipt'
\else
  SELECT 1/0;
\endif
INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_type,target_code,target_repo,target_path,manifest)
SELECT e,'ACTUALIZACION_DB_LF','IN_PROGRESS','MIGRATION',c,'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||c||'.sql',
jsonb_build_object('producer','lf-migration-merge-train','pr',0,'train_run_id','0','router_authority_receipt',jsonb_build_object('schema_version','LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1','producer_ref','public.lf_router_operation_catalog_match_v1','router','ACT-0001','operation_code','ACTUALIZACION_DB_LF','action_code','UPDATE','execution_id',e,'target_repo','cristhianlujan/claude-persona-lf-patch','target_code',c,'target_type','MIGRATION','target_path','supabase/migrations/'||c||'.sql','route_eligibility_only',true,'fingerprint_sha256',repeat('a',64)))
FROM (SELECT :'migration_code' c,concat('EXEC-DB-TRAIN-PR0-',left(:'migration_code',14),'-R0') e) f;
-- The function patch does not modify operation metadata; confirm that real provenance still rejects the wrong actor.
DO $$DECLARE observed text;BEGIN
 BEGIN
 UPDATE public.lf_operation_step_contracts SET updated_by_execution_id=(SELECT execution_id FROM public.lf_operation_execution WHERE operation_code='ACTUALIZACION_DB_LF') WHERE step_id='creator_asset';
 RAISE EXCEPTION 'SC07_PROVENANCE_UNEXPECTED_PASS';
 EXCEPTION WHEN check_violation THEN
 GET STACKED DIAGNOSTICS observed=MESSAGE_TEXT;
 IF observed NOT LIKE 'LF_OPERATION_PROVENANCE_UPDATED_SCOPE_MISMATCH:%:ACTUALIZACION_DB_LF:CREACION_SKILL_LF' THEN RAISE EXCEPTION 'SC07_PROVENANCE_WRONG_ERROR %',observed; END IF;
 RAISE NOTICE 'PASS SC07_PROVENANCE_NEGATIVE';
 END;
END$$;
\i :migration_path
DO $$BEGIN IF EXISTS(SELECT 1 FROM fixture_acl a JOIN pg_proc p ON p.proname=a.proname AND p.pronamespace='public'::regnamespace WHERE p.proacl::text IS DISTINCT FROM a.acl) THEN RAISE EXCEPTION 'ACL_DRIFT'; END IF; RAISE NOTICE 'PASS acl_preserved (fixture grants unchanged)';END$$;
CREATE TEMP TABLE fixture_findings(code text);
CREATE TEMP TABLE cases(name text,scope jsonb,business text,profile text,channel text,enabled bool,owner_required bool,operation text,effects text[],descriptor_status text,input_spoof bool,expected_selection bool,expected_direct bool);
INSERT INTO cases VALUES
('lf_ok','{"selection_business":"LF"}','LF','UI','PRODUCTO',true,false,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'CURRENT',false,true,true),
('saly_ok','{"selection_business":"SALY"}','SALY','UI','PRODUCTO',true,false,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'CURRENT',false,true,true),
('both_lf','{"selection_businesses":["LF","SALY"]}','LF','UI','PRODUCTO',true,false,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'CURRENT',false,true,true),
('both_saly','{"selection_businesses":["SALY","LF"]}','SALY','UI','PRODUCTO',true,false,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'CURRENT',false,true,true),
('saly_wrong','{"selection_business":"SALY"}','LF','UI','PRODUCTO',true,false,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'CURRENT',false,false,false),
('wrong_profile','{"selection_business":"SALY"}','SALY','OTHER','PRODUCTO',true,false,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'CURRENT',false,false,false),
('wrong_channel','{"selection_business":"SALY"}','SALY','UI','OPERACIONES',true,false,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'CURRENT',false,false,false),
('disabled','{"selection_business":"SALY"}','SALY','UI','PRODUCTO',false,false,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'CURRENT',false,false,false),
('owner_pending','{"selection_business":"SALY"}','SALY','UI','PRODUCTO',true,true,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'CURRENT',false,false,false),
('wrong_operation','{"selection_business":"SALY"}','SALY','UI','PRODUCTO',true,false,'ACTUALIZACION_SKILL_LF',ARRAY['READ_ONLY'],'CURRENT',false,false,false),
('wrong_effect','{"selection_business":"SALY"}','SALY','UI','PRODUCTO',true,false,'EJECUCION_PERFIL_LF',ARRAY['WRITE_GOVERNED'],'CURRENT',false,false,false),
('missing_business','{"selection_business":"SALY"}',NULL,'UI','PRODUCTO',true,false,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'CURRENT',false,false,false),
('unknown_business','{"selection_businesses":["LF","SALY"]}','OTHER','UI','PRODUCTO',true,false,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'CURRENT',false,false,false),
('both_keys','{"selection_business":"LF","selection_businesses":["LF","SALY"]}','LF','UI','PRODUCTO',true,false,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'CURRENT',false,false,false),
('malformed_array','{"selection_businesses":"SALY"}','SALY','UI','PRODUCTO',true,false,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'CURRENT',false,false,false),
('duplicate_array','{"selection_businesses":["LF","LF"]}','LF','UI','PRODUCTO',true,false,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'CURRENT',false,false,false),
('single_array','{"selection_businesses":["LF"]}','LF','UI','PRODUCTO',true,false,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'CURRENT',false,false,false),
('spoofed_input','{"selection_business":"SALY"}','SALY','UI','PRODUCTO',true,false,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'CURRENT',true,true,false),
('stale','{"selection_business":"SALY"}','SALY','UI','PRODUCTO',true,false,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'STALE',false,false,false),
('unscoped_new','{}','SALY','UI','PRODUCTO',true,false,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'CURRENT',false,false,false);
-- Frozen cases exercise real selector and invokers, with synthetic inputs and instrumented handler.
DO $$DECLARE c record; v jsonb; d jsonb; inp jsonb; selected bool; direct_ok bool; calls int; run_id text;
BEGIN FOR c IN SELECT * FROM cases LOOP
 DELETE FROM public.lf_skill_selector_policy_v1;
 INSERT INTO public.lf_skill_selector_policy_v1 VALUES ('UI','FIXTURE',c.operation,ARRAY['PRODUCTO'],c.effects,'SEMANTIC_OPTIONAL',c.enabled,c.scope,c.owner_required);
 UPDATE public.lf_skill_selection_registry_v1 SET descriptor_status=c.descriptor_status;
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,manifest) VALUES (c.name,'EJECUCION_PERFIL_LF','IN_PROGRESS',c.profile,jsonb_build_object('router_profile_handoff',jsonb_build_object('channel',c.channel,'business',c.business,'literal_request','fixture')));
 v:=public.lf_profile_execution_plan_for_run_v1(c.name,NULL);
 selected:=coalesce(v->>'status'='READY' AND EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(v->'skills','[]'::jsonb)) x WHERE x->>'skill_code'='FIXTURE'),false);
 IF selected IS DISTINCT FROM c.expected_selection THEN RAISE EXCEPTION 'SELECTION_FAIL % %',c.name,v;END IF;
 inp:=jsonb_build_object('execution_id',CASE WHEN c.input_spoof THEN 'BASE' ELSE c.name END);
 SELECT count(*) INTO calls FROM public.fixture_calls;
 d:=public.lf_skill_invoke_v1('FIXTURE',c.name,inp);
 direct_ok:=coalesce(d->>'status'='COMPLETED',false);
 IF direct_ok IS DISTINCT FROM c.expected_direct THEN RAISE EXCEPTION 'DIRECT_FAIL % %',c.name,d; END IF;
 IF NOT direct_ok AND (SELECT count(*) FROM public.fixture_calls)<>calls THEN RAISE EXCEPTION 'BLOCKED_HANDLER_EXECUTED %',c.name;END IF;
 v:=public.lf_profile_skill_invoke_selected_v1(c.name,c.channel,'FIXTURE',inp,NULL);
 IF coalesce(v->>'status'='COMPLETED',false) IS DISTINCT FROM (c.expected_selection AND c.expected_direct) THEN RAISE EXCEPTION 'SELECTED_FAIL % %',c.name,v; END IF;
 IF v->>'status'='COMPLETED' AND NOT EXISTS(SELECT 1 FROM public.lf_profile_skill_selection_receipt_v1 WHERE skill_run_id=v->>'skill_run_id' AND parent_execution_id=c.name) THEN RAISE EXCEPTION 'MISSING_SELECTION_RECEIPT %',c.name;END IF;
 IF (SELECT count(*) FROM public.fixture_calls)<>calls+(CASE WHEN c.expected_direct THEN 1 ELSE 0 END) THEN RAISE EXCEPTION 'HANDLER_CALL_COUNT_MISMATCH %',c.name;END IF;
 RAISE NOTICE 'PASS fixture case %',c.name;
END LOOP; END$$;
-- No-context selector; missing association (A05 selection half).
UPDATE public.lf_skill_selection_registry_v1 SET descriptor_status='CURRENT';
UPDATE public.lf_skill_selector_policy_v1 SET applicability_contract='{"selection_business":"SALY"}',enabled=true,owner_decision_required=false;
DO $$DECLARE v jsonb;BEGIN v:=public.lf_profile_skill_selection_prepare_context_v1('UI','PRODUCTO',NULL,'{}'); IF coalesce(jsonb_array_length(v->'skills'),0)<>0 THEN RAISE EXCEPTION 'MISSING_CONTEXT_ADMITTED'; END IF; RAISE NOTICE 'PASS missing_context'; END$$;
DELETE FROM public.lf_skill_selector_policy_v1;
DO $$DECLARE v jsonb;BEGIN v:=public.lf_profile_execution_plan_for_run_v1('saly_ok',NULL); IF coalesce(jsonb_array_length(v->'skills'),0)<>0 THEN RAISE EXCEPTION 'NO_CONSUMER_ADMITTED'; END IF; RAISE NOTICE 'PASS no_consumer selection'; END$$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,manifest) VALUES ('deleted_scope','EJECUCION_PERFIL_LF','IN_PROGRESS','UI','{"router_profile_handoff":{"channel":"PRODUCTO","business":"LF","literal_request":"fixture"}}');
DO $$DECLARE v jsonb; n int;BEGIN SELECT count(*) INTO n FROM public.fixture_calls; v:=public.lf_skill_invoke_v1('FIXTURE','deleted_scope','{"execution_id":"deleted_scope"}'); IF v->>'blocking_code' IS DISTINCT FROM 'SKILL_BUSINESS_POLICY_NOT_AUTHORIZED' OR (SELECT count(*) FROM public.fixture_calls)<>n THEN RAISE EXCEPTION 'R03_SCOPE_DELETION_BYPASS'; ELSE RAISE NOTICE 'PASS deleted_scope'; END IF; END$$;
INSERT INTO public.lf_skill_catalog_v1 VALUES ('RULE_CREATE_APPLY_FAKE','READY','READ_ONLY','EJECUCION_PERFIL_LF','fixture_handler',ARRAY['execution_id'],NULL),('SALY_CREATIVE_FACTORY','READY','READ_ONLY','EJECUCION_PERFIL_LF','fixture_handler',ARRAY['execution_id'],NULL);
DO $$DECLARE code text; v jsonb; n int;BEGIN
 FOREACH code IN ARRAY ARRAY['RULE_CREATE_APPLY_FAKE','SALY_CREATIVE_FACTORY'] LOOP
   SELECT count(*) INTO n FROM public.fixture_calls;
   v:=public.lf_skill_invoke_v1(code,'deleted_scope','{"execution_id":"deleted_scope"}');
   IF v->>'blocking_code' IS DISTINCT FROM 'SKILL_BUSINESS_POLICY_NOT_AUTHORIZED' OR (SELECT count(*) FROM public.fixture_calls)<>n THEN RAISE EXCEPTION 'R03_UNLISTED_OR_SCOPED_CODE_ADMITTED % %',code,v; END IF;
   RAISE NOTICE 'PASS no-policy exact-code regression %',code;
 END LOOP;
END$$;
INSERT INTO public.lf_skill_selector_policy_v1 VALUES ('UI','FIXTURE','EJECUCION_PERFIL_LF',ARRAY['PRODUCTO'],ARRAY['READ_ONLY'],'SEMANTIC_OPTIONAL',false,'{"selection_business":"SALY"}',false);
DO $$DECLARE v jsonb;n int;BEGIN SELECT count(*) INTO n FROM public.fixture_calls; v:=public.lf_skill_invoke_v1('FIXTURE','saly_ok','{"execution_id":"saly_ok"}'); IF v->>'blocking_code' IS DISTINCT FROM 'SKILL_BUSINESS_POLICY_NOT_AUTHORIZED' OR (SELECT count(*) FROM public.fixture_calls)<>n THEN RAISE EXCEPTION 'REPLAY_BYPASS %',v;END IF;RAISE NOTICE 'PASS replay_disabled';END$$;
INSERT INTO public.lf_skill_catalog_v1 VALUES ('RULE_UPDATE_PROPOSE','READY','PROPOSE_ONLY','ACTUALIZACION_REGLA_LF','fixture_handler',ARRAY['execution_id'],NULL),('PROFILE_RUNTIME_TRANSITION','READY','WRITE_GOVERNED','TRANSICION_RUNTIME_PERFIL_READ_ONLY_LF','fixture_handler',ARRAY['execution_id'],NULL);
DO $$DECLARE v jsonb;BEGIN v:=public.lf_skill_invoke_v1('RULE_UPDATE_PROPOSE','saly_ok','{"execution_id":"saly_ok"}'); IF v->>'status' IS DISTINCT FROM 'COMPLETED' THEN RAISE EXCEPTION 'LEGACY_REGRESSION %',v; END IF;RAISE NOTICE 'PASS legacy_direct';
 v:=public.lf_skill_invoke_v1('PROFILE_RUNTIME_TRANSITION','saly_ok','{"execution_id":"saly_ok"}'); IF v->>'blocking_code' IS DISTINCT FROM 'SKILL_NOT_AUTHORIZED_FOR_PROFILE' THEN RAISE EXCEPTION 'WRITE_BYPASS %',v; END IF; RAISE NOTICE 'PASS write_denied';
 INSERT INTO public.lf_profile_write_authority_v1 VALUES ('UI','TRANSICION_RUNTIME_PERFIL_READ_ONLY_LF','ACTIVE');
 v:=public.lf_skill_invoke_v1('PROFILE_RUNTIME_TRANSITION','saly_ok','{"execution_id":"saly_ok","target_code":"FIXTURE-CHILD"}'); IF v->>'status' IS DISTINCT FROM 'COMPLETED' OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=v->>'child_execution_id' AND created_by_execution_id='saly_ok') THEN RAISE EXCEPTION 'LEGACY_CHILD_REGRESSION %',v;END IF; RAISE NOTICE 'PASS legacy_write_child (fixture, not actual IG owner path)'; END$$;
INSERT INTO public.lf_skill_catalog_v1 VALUES ('SCREEN_RULES_SNAPSHOT','READY','READ_ONLY','EJECUCION_PERFIL_LF','fixture_handler',ARRAY['execution_id'],NULL);
INSERT INTO public.lf_skill_selector_policy_v1 VALUES ('UI','SCREEN_RULES_SNAPSHOT','EJECUCION_PERFIL_LF',ARRAY['PRODUCTO'],ARRAY['READ_ONLY'],'SEMANTIC_OPTIONAL',true,'{}',false);
DO $$DECLARE v jsonb; n int;BEGIN
 v:=public.lf_skill_invoke_v1('SCREEN_RULES_SNAPSHOT','saly_ok','{"execution_id":"saly_ok"}'); IF v->>'status' IS DISTINCT FROM 'COMPLETED' THEN RAISE EXCEPTION 'LEGACY_POLICY_REGRESSION %',v; END IF;
 DELETE FROM public.lf_skill_selector_policy_v1 WHERE skill_code='SCREEN_RULES_SNAPSHOT'; SELECT count(*) INTO n FROM public.fixture_calls;
 v:=public.lf_skill_invoke_v1('SCREEN_RULES_SNAPSHOT','saly_ok','{"execution_id":"saly_ok"}'); IF v->>'blocking_code' IS DISTINCT FROM 'SKILL_BUSINESS_POLICY_NOT_AUTHORIZED' OR (SELECT count(*) FROM public.fixture_calls)<>n THEN RAISE EXCEPTION 'R03_LEGACY_POLICY_DELETE_BYPASS %',v; END IF;
 RAISE NOTICE 'PASS legacy_existing_policy_and_deleted_policy'; END$$;

-- Owner review 2026-12-05: all seven CURRENT skills and all 22 enabled associations
-- from actual read-only Supabase rows. Preserve exact policy/catalog/descriptor names.
-- Instrumented boundary for unrelated handlers; real Creative Factory and Skill Update
-- handler/opener below. No OIDC/Router/IG external effect is asserted.
SAVEPOINT real_association_regressions;
TRUNCATE public.lf_skill_selector_policy_v1,public.lf_skill_catalog_v1,public.lf_skill_selection_registry_v1,public.lf_profile_selection_registry_v1,public.lf_profile_selector_policy_v1,public.lf_profile_write_authority_v1;
INSERT INTO public.lf_skill_catalog_v1(skill_code,status,effect,required_operation,handler_fn,input_required,opener_fn) SELECT skill_code,status,effect,required_operation,handler_fn,input_required,opener_fn FROM jsonb_populate_recordset(NULL::public.lf_skill_catalog_v1,$live$[{"skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","status":"READY","effect":"READ_ONLY","required_operation":"EJECUCION_PERFIL_LF","handler_fn":"lf_skill_h_input_governance_context_pack_v1","input_required":["request_text","profile_code","scope","consumer"],"opener_fn":null},{"skill_code":"PROFILE_UPDATE_APPLY","status":"READY","effect":"WRITE_GOVERNED","required_operation":"ACTUALIZACION_PERFIL_LF","handler_fn":"lf_skill_h_profile_update_propose_v1","input_required":["target_code","target_path"],"opener_fn":"lf_skill_o_profile_update_v1"},{"skill_code":"SALY_APP_VISUAL_PROBE","status":"READY","effect":"READ_ONLY","required_operation":"EJECUCION_PERFIL_LF","handler_fn":"lf_skill_h_saly_app_visual_probe_v1","input_required":["execution_id"],"opener_fn":null},{"skill_code":"SALY_CREATIVE_FACTORY","status":"READY","effect":"READ_ONLY","required_operation":"EJECUCION_PERFIL_LF","handler_fn":"lf_skill_h_saly_creative_factory_v1","input_required":["execution_id"],"opener_fn":null},{"skill_code":"SALY_VISUAL_CONTEXT_INVENTORY","status":"READY","effect":"READ_ONLY","required_operation":"EJECUCION_PERFIL_LF","handler_fn":"lf_skill_h_saly_visual_context_inventory_v1","input_required":["execution_id"],"opener_fn":null},{"skill_code":"SCREEN_RULES_SNAPSHOT","status":"READY","effect":"READ_ONLY","required_operation":"EJECUCION_PERFIL_LF","handler_fn":"lf_skill_h_screen_rules_snapshot_v1","input_required":["pantalla_codigo"],"opener_fn":null},{"skill_code":"SKILL_UPDATE_APPLY","status":"READY","effect":"WRITE_GOVERNED","required_operation":"ACTUALIZACION_SKILL_LF","handler_fn":"lf_skill_h_skill_update_propose_v1","input_required":["target_code","target_path"],"opener_fn":"lf_skill_o_skill_update_v1"}]$live$::jsonb);

INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor_status,descriptor,source_revision,source_ref) SELECT skill_code,descriptor_status,descriptor,source_revision,source_ref FROM jsonb_populate_recordset(NULL::public.lf_skill_selection_registry_v1,$live$[{"skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","descriptor_status":"CURRENT","descriptor":{"description":"Resuelve preparación y evidencia de Input Governance solo cuando la política de perfil lo permite","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"context readiness y autoridad de entrada del perfil","source_section":"INPUT_GOVERNANCE_EXECUTION_CONTRACT"},{"kind":"BOUNDARY","value":"no crear segundo RUN de perfil, no escribir ni declarar CURRENT sin readback","source_section":"EKB/7"}]},"source_revision":"sha256:25dd30f67ed5759209b11a7e7d993d7766bd3c5cedf5f79a61976e25362980dc","source_ref":"supabase://public.lf_skill_h_input_governance_context_pack_v1"},{"skill_code":"PROFILE_UPDATE_APPLY","descriptor_status":"CURRENT","descriptor":{"description":"Abre la operacion gobernada ACTUALIZACION_PERFIL_LF desde un perfil (reemplaza la entrada directa de actualizacion de perfiles)","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"SOURCE_CONTRACT","value":"ACTUALIZACION_PERFIL_LF","source_section":"public.lf_skill_catalog_v1"},{"kind":"BOUNDARY","value":"SEMANTIC_OPTIONAL; no Step40 write; official authorized writer only","source_section":"public.lf_profile_skill_selection_prepare_v1"}]},"source_revision":"sha256:a7e79d47faf8bdbbd358c3491401288b8613aebfff5790e2a9a0caacb6e17ae5","source_ref":"supabase://public.lf_skill_h_profile_update_propose_v1"},{"skill_code":"SALY_APP_VISUAL_PROBE","descriptor_status":"CURRENT","descriptor":{"description":"Probe READ_ONLY: Hola mundo y transporte auténtico de UI para SALY/PRODUCTO. Sin diseño ni generación visual.","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"Demostrar que UI recibió el handoff SALY y seleccionó el skill dentro del mismo RUN; devolver Hola mundo y el transporte real.","source_section":"Propósito"},{"kind":"ACTIVATION","value":"Solo para el piloto explícito de UI Architect en SALY PRODUCTO, con RUN gobernado y readback de selección.","source_section":"Activación"},{"kind":"BOUNDARY","value":"No disponible para LF ni otros canales; sin generación de imágenes, escritura, aprobación visual o segundo RUN.","source_section":"Control de seguridad"}]},"source_revision":"gitblob:1736f40ed9fc9668703d7581f561cb54fe1ee11e","source_ref":"github://cristhianlujan/claude-persona-lf-patch/skills/saly_app_visual_probe/SKILL.md"},{"skill_code":"SALY_CREATIVE_FACTORY","descriptor_status":"CURRENT","descriptor":{"description":"Genera la imagen (PNG) de un pedido gráfico SALY o LF autorizado, por el canal directo de render, en menos de 2 minutos y sin PR; cada negocio con su propia identidad.","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"Producir la imagen real de un pedido de la Fábrica Digital SALY contra su spec sellado.","source_section":"Entrada"},{"kind":"ACTIVATION","value":"Elegir con RUN UI Architect SALY PRODUCTO cuando el pedido pide generar o regenerar la imagen de un pedido autorizado.","source_section":"Pasos"},{"kind":"BOUNDARY","value":"Solo pedidos de saly.creative_render_authorizations_v1; prohibida evidencia declarada a mano, PR por imagen y generador del chat.","source_section":"Prohibido"}]},"source_revision":"gitblob:e5fecbc3df0ad27d7afc20787f1f0a9cddbd06a8","source_ref":"github://cristhianlujan/claude-persona-lf-patch/skills/creative_factory/SKILL.md"},{"skill_code":"SALY_VISUAL_CONTEXT_INVENTORY","descriptor_status":"CURRENT","descriptor":{"description":"Lee el inventario aprobado de tokens y logos SALY para un futuro estándar APP_SCREEN o APP_MOCKUP; devuelve fuentes/versiones y bloqueos sin generar imágenes.","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"Inventariar fuentes oficiales SALY de identidad visual para UI: tokens efectivos, logos aprobados y límites del estándar.","source_section":"Qué hace"},{"kind":"ACTIVATION","value":"Elegir solo con RUN UI Architect SALY PRODUCTO auténtico cuando el pedido requiere fuentes visuales o readiness de pantallas/mockups.","source_section":"Entrada requerida"},{"kind":"BOUNDARY","value":"No cambia tokens, no genera imágenes, no permite LF, no promueve candidatos, retorna SOURCE_INVENTORY_ONLY sin estándar vigente.","source_section":"Límites y aceptación"}]},"source_revision":"gitblob:3aa981f4b05c40abafb78917937429c6e5202a53","source_ref":"github://cristhianlujan/claude-persona-lf-patch/skills/saly_visual_context_inventory/SKILL.md"},{"skill_code":"SCREEN_RULES_SNAPSHOT","descriptor_status":"CURRENT","descriptor":{"description":"Lee reglas de una pantalla y devuelve huella del analisis","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"SOURCE_CONTRACT","value":"EJECUCION_PERFIL_LF","source_section":"public.lf_skill_catalog_v1"},{"kind":"BOUNDARY","value":"SEMANTIC_OPTIONAL; READ_ONLY skill with source-bound screen code","source_section":"public.lf_profile_skill_selection_prepare_v1"}]},"source_revision":"sha256:e1d9545da14de1f43ebab0a803624c79fdac46f2f33b42ff4ce95a9ca849ddb4","source_ref":"supabase://public.lf_skill_h_screen_rules_snapshot_v1"},{"skill_code":"SKILL_UPDATE_APPLY","descriptor_status":"CURRENT","descriptor":{"description":"Propone una actualización de skill mediante objetivo exacto y apertura gobernada de ACTUALIZACION_SKILL_LF.","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"SOURCE_CONTRACT","value":"ACTUALIZACION_SKILL_LF","source_section":"public.lf_skill_catalog_v1"},{"kind":"BOUNDARY","value":"SEMANTIC_OPTIONAL; no Step40 write; owner verification by governed opener","source_section":"public.lf_skill_h_skill_update_propose_v1"}]},"source_revision":"sha256:d0f5d0d74446040b3974b449a9ceeb418085acdcfcc8b05f119e450aed326b69","source_ref":"supabase://public.lf_skill_h_skill_update_propose_v1"}]$live$::jsonb);

INSERT INTO public.lf_skill_selector_policy_v1(profile_code,skill_code,required_operation,channels,allowed_effects,selection_mode,enabled,applicability_contract,owner_decision_required) SELECT profile_code,skill_code,required_operation,channels,allowed_effects,selection_mode,enabled,applicability_contract,owner_decision_required FROM jsonb_populate_recordset(NULL::public.lf_skill_selector_policy_v1,$live$[{"profile_code":"ACT-0051","skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO","PROGRAMACION"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_input_governance_context_pack_v1","input_required":["request_text","profile_code","scope","consumer"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Resuelve preparación y evidencia de Input Governance solo cuando la política de perfil lo permite","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"context readiness y autoridad de entrada del perfil","source_section":"INPUT_GOVERNANCE_EXECUTION_CONTRACT"},{"kind":"BOUNDARY","value":"no crear segundo RUN de perfil, no escribir ni declarar CURRENT sin readback","source_section":"EKB/7"}]},"source_revision":"sha256:25dd30f67ed5759209b11a7e7d993d7766bd3c5cedf5f79a61976e25362980dc","source_ref":"supabase://public.lf_skill_h_input_governance_context_pack_v1"},{"profile_code":"PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING","skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_input_governance_context_pack_v1","input_required":["request_text","profile_code","scope","consumer"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Resuelve preparación y evidencia de Input Governance solo cuando la política de perfil lo permite","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"context readiness y autoridad de entrada del perfil","source_section":"INPUT_GOVERNANCE_EXECUTION_CONTRACT"},{"kind":"BOUNDARY","value":"no crear segundo RUN de perfil, no escribir ni declarar CURRENT sin readback","source_section":"EKB/7"}]},"source_revision":"sha256:25dd30f67ed5759209b11a7e7d993d7766bd3c5cedf5f79a61976e25362980dc","source_ref":"supabase://public.lf_skill_h_input_governance_context_pack_v1"},{"profile_code":"PERFIL-CX-TRUST-EXPERIENCE-ARCHITECT-LF-20260531","skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_input_governance_context_pack_v1","input_required":["request_text","profile_code","scope","consumer"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Resuelve preparación y evidencia de Input Governance solo cuando la política de perfil lo permite","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"context readiness y autoridad de entrada del perfil","source_section":"INPUT_GOVERNANCE_EXECUTION_CONTRACT"},{"kind":"BOUNDARY","value":"no crear segundo RUN de perfil, no escribir ni declarar CURRENT sin readback","source_section":"EKB/7"}]},"source_revision":"sha256:25dd30f67ed5759209b11a7e7d993d7766bd3c5cedf5f79a61976e25362980dc","source_ref":"supabase://public.lf_skill_h_input_governance_context_pack_v1"},{"profile_code":"PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF","skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","required_operation":"EJECUCION_PERFIL_LF","channels":["OPERACIONES"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_input_governance_context_pack_v1","input_required":["request_text","profile_code","scope","consumer"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Resuelve preparación y evidencia de Input Governance solo cuando la política de perfil lo permite","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"context readiness y autoridad de entrada del perfil","source_section":"INPUT_GOVERNANCE_EXECUTION_CONTRACT"},{"kind":"BOUNDARY","value":"no crear segundo RUN de perfil, no escribir ni declarar CURRENT sin readback","source_section":"EKB/7"}]},"source_revision":"sha256:25dd30f67ed5759209b11a7e7d993d7766bd3c5cedf5f79a61976e25362980dc","source_ref":"supabase://public.lf_skill_h_input_governance_context_pack_v1"},{"profile_code":"PERFIL-GAMIFICATION-SYSTEM-ARCHITECT","skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_input_governance_context_pack_v1","input_required":["request_text","profile_code","scope","consumer"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Resuelve preparación y evidencia de Input Governance solo cuando la política de perfil lo permite","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"context readiness y autoridad de entrada del perfil","source_section":"INPUT_GOVERNANCE_EXECUTION_CONTRACT"},{"kind":"BOUNDARY","value":"no crear segundo RUN de perfil, no escribir ni declarar CURRENT sin readback","source_section":"EKB/7"}]},"source_revision":"sha256:25dd30f67ed5759209b11a7e7d993d7766bd3c5cedf5f79a61976e25362980dc","source_ref":"supabase://public.lf_skill_h_input_governance_context_pack_v1"},{"profile_code":"PERFIL-PRODUCT-DIRECTOR-LF","skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_input_governance_context_pack_v1","input_required":["request_text","profile_code","scope","consumer"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Resuelve preparación y evidencia de Input Governance solo cuando la política de perfil lo permite","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"context readiness y autoridad de entrada del perfil","source_section":"INPUT_GOVERNANCE_EXECUTION_CONTRACT"},{"kind":"BOUNDARY","value":"no crear segundo RUN de perfil, no escribir ni declarar CURRENT sin readback","source_section":"EKB/7"}]},"source_revision":"sha256:25dd30f67ed5759209b11a7e7d993d7766bd3c5cedf5f79a61976e25362980dc","source_ref":"supabase://public.lf_skill_h_input_governance_context_pack_v1"},{"profile_code":"PERFIL-QUALITY-PACK","skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO","PROGRAMACION","OPERACIONES"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_input_governance_context_pack_v1","input_required":["request_text","profile_code","scope","consumer"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Resuelve preparación y evidencia de Input Governance solo cuando la política de perfil lo permite","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"context readiness y autoridad de entrada del perfil","source_section":"INPUT_GOVERNANCE_EXECUTION_CONTRACT"},{"kind":"BOUNDARY","value":"no crear segundo RUN de perfil, no escribir ni declarar CURRENT sin readback","source_section":"EKB/7"}]},"source_revision":"sha256:25dd30f67ed5759209b11a7e7d993d7766bd3c5cedf5f79a61976e25362980dc","source_ref":"supabase://public.lf_skill_h_input_governance_context_pack_v1"},{"profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO","PROGRAMACION","OPERACIONES"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_input_governance_context_pack_v1","input_required":["request_text","profile_code","scope","consumer"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Resuelve preparación y evidencia de Input Governance solo cuando la política de perfil lo permite","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"context readiness y autoridad de entrada del perfil","source_section":"INPUT_GOVERNANCE_EXECUTION_CONTRACT"},{"kind":"BOUNDARY","value":"no crear segundo RUN de perfil, no escribir ni declarar CURRENT sin readback","source_section":"EKB/7"}]},"source_revision":"sha256:25dd30f67ed5759209b11a7e7d993d7766bd3c5cedf5f79a61976e25362980dc","source_ref":"supabase://public.lf_skill_h_input_governance_context_pack_v1"},{"profile_code":"PERFIL-UI-ARCHITECT","skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO","PROGRAMACION"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_input_governance_context_pack_v1","input_required":["request_text","profile_code","scope","consumer"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Resuelve preparación y evidencia de Input Governance solo cuando la política de perfil lo permite","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"context readiness y autoridad de entrada del perfil","source_section":"INPUT_GOVERNANCE_EXECUTION_CONTRACT"},{"kind":"BOUNDARY","value":"no crear segundo RUN de perfil, no escribir ni declarar CURRENT sin readback","source_section":"EKB/7"}]},"source_revision":"sha256:25dd30f67ed5759209b11a7e7d993d7766bd3c5cedf5f79a61976e25362980dc","source_ref":"supabase://public.lf_skill_h_input_governance_context_pack_v1"},{"profile_code":"PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531","skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_input_governance_context_pack_v1","input_required":["request_text","profile_code","scope","consumer"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Resuelve preparación y evidencia de Input Governance solo cuando la política de perfil lo permite","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"context readiness y autoridad de entrada del perfil","source_section":"INPUT_GOVERNANCE_EXECUTION_CONTRACT"},{"kind":"BOUNDARY","value":"no crear segundo RUN de perfil, no escribir ni declarar CURRENT sin readback","source_section":"EKB/7"}]},"source_revision":"sha256:25dd30f67ed5759209b11a7e7d993d7766bd3c5cedf5f79a61976e25362980dc","source_ref":"supabase://public.lf_skill_h_input_governance_context_pack_v1"},{"profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","skill_code":"PROFILE_UPDATE_APPLY","required_operation":"ACTUALIZACION_PERFIL_LF","channels":["PRODUCTO","PROGRAMACION","OPERACIONES"],"allowed_effects":["WRITE_GOVERNED"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"evaluation":"INPUT_REQUIRED_CONTRACT","only_if_applicable":false},"owner_decision_required":false,"catalog_status":"READY","effect":"WRITE_GOVERNED","handler_fn":"lf_skill_h_profile_update_propose_v1","input_required":["target_code","target_path"],"opener_fn":"lf_skill_o_profile_update_v1","descriptor_status":"CURRENT","descriptor":{"description":"Abre la operacion gobernada ACTUALIZACION_PERFIL_LF desde un perfil (reemplaza la entrada directa de actualizacion de perfiles)","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"SOURCE_CONTRACT","value":"ACTUALIZACION_PERFIL_LF","source_section":"public.lf_skill_catalog_v1"},{"kind":"BOUNDARY","value":"SEMANTIC_OPTIONAL; no Step40 write; official authorized writer only","source_section":"public.lf_profile_skill_selection_prepare_v1"}]},"source_revision":"sha256:a7e79d47faf8bdbbd358c3491401288b8613aebfff5790e2a9a0caacb6e17ae5","source_ref":"supabase://public.lf_skill_h_profile_update_propose_v1"},{"profile_code":"PERFIL-UI-ARCHITECT","skill_code":"SALY_APP_VISUAL_PROBE","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"evaluation":"PARENT_RUN_BUSINESS_EXACT","scope_evidence":"RUN_MANIFEST_ROUTER_PROFILE_HANDOFF","effect_authority":false,"only_if_applicable":false,"selection_business":"SALY"},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_saly_app_visual_probe_v1","input_required":["execution_id"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Probe READ_ONLY: Hola mundo y transporte auténtico de UI para SALY/PRODUCTO. Sin diseño ni generación visual.","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"Demostrar que UI recibió el handoff SALY y seleccionó el skill dentro del mismo RUN; devolver Hola mundo y el transporte real.","source_section":"Propósito"},{"kind":"ACTIVATION","value":"Solo para el piloto explícito de UI Architect en SALY PRODUCTO, con RUN gobernado y readback de selección.","source_section":"Activación"},{"kind":"BOUNDARY","value":"No disponible para LF ni otros canales; sin generación de imágenes, escritura, aprobación visual o segundo RUN.","source_section":"Control de seguridad"}]},"source_revision":"gitblob:1736f40ed9fc9668703d7581f561cb54fe1ee11e","source_ref":"github://cristhianlujan/claude-persona-lf-patch/skills/saly_app_visual_probe/SKILL.md"},{"profile_code":"PERFIL-UI-ARCHITECT","skill_code":"SALY_CREATIVE_FACTORY","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"evaluation":"PARENT_RUN_BUSINESS_EXACT","scope_evidence":"RUN_MANIFEST_ROUTER_PROFILE_HANDOFF","effect_authority":false,"only_if_applicable":false,"selection_business":"SALY"},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_saly_creative_factory_v1","input_required":["execution_id"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Genera la imagen (PNG) de un pedido gráfico SALY o LF autorizado, por el canal directo de render, en menos de 2 minutos y sin PR; cada negocio con su propia identidad.","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"Producir la imagen real de un pedido de la Fábrica Digital SALY contra su spec sellado.","source_section":"Entrada"},{"kind":"ACTIVATION","value":"Elegir con RUN UI Architect SALY PRODUCTO cuando el pedido pide generar o regenerar la imagen de un pedido autorizado.","source_section":"Pasos"},{"kind":"BOUNDARY","value":"Solo pedidos de saly.creative_render_authorizations_v1; prohibida evidencia declarada a mano, PR por imagen y generador del chat.","source_section":"Prohibido"}]},"source_revision":"gitblob:e5fecbc3df0ad27d7afc20787f1f0a9cddbd06a8","source_ref":"github://cristhianlujan/claude-persona-lf-patch/skills/creative_factory/SKILL.md"},{"profile_code":"PERFIL-UI-ARCHITECT","skill_code":"SALY_VISUAL_CONTEXT_INVENTORY","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"evaluation":"PARENT_RUN_BUSINESS_EXACT","scope_evidence":"RUN_MANIFEST_ROUTER_PROFILE_HANDOFF","effect_authority":false,"only_if_applicable":false,"selection_business":"SALY"},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_saly_visual_context_inventory_v1","input_required":["execution_id"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Lee el inventario aprobado de tokens y logos SALY para un futuro estándar APP_SCREEN o APP_MOCKUP; devuelve fuentes/versiones y bloqueos sin generar imágenes.","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"Inventariar fuentes oficiales SALY de identidad visual para UI: tokens efectivos, logos aprobados y límites del estándar.","source_section":"Qué hace"},{"kind":"ACTIVATION","value":"Elegir solo con RUN UI Architect SALY PRODUCTO auténtico cuando el pedido requiere fuentes visuales o readiness de pantallas/mockups.","source_section":"Entrada requerida"},{"kind":"BOUNDARY","value":"No cambia tokens, no genera imágenes, no permite LF, no promueve candidatos, retorna SOURCE_INVENTORY_ONLY sin estándar vigente.","source_section":"Límites y aceptación"}]},"source_revision":"gitblob:3aa981f4b05c40abafb78917937429c6e5202a53","source_ref":"github://cristhianlujan/claude-persona-lf-patch/skills/saly_visual_context_inventory/SKILL.md"},{"profile_code":"PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING","skill_code":"SCREEN_RULES_SNAPSHOT","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"evaluation":"INPUT_REQUIRED_CONTRACT","only_if_applicable":false},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_screen_rules_snapshot_v1","input_required":["pantalla_codigo"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Lee reglas de una pantalla y devuelve huella del analisis","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"SOURCE_CONTRACT","value":"EJECUCION_PERFIL_LF","source_section":"public.lf_skill_catalog_v1"},{"kind":"BOUNDARY","value":"SEMANTIC_OPTIONAL; READ_ONLY skill with source-bound screen code","source_section":"public.lf_profile_skill_selection_prepare_v1"}]},"source_revision":"sha256:e1d9545da14de1f43ebab0a803624c79fdac46f2f33b42ff4ce95a9ca849ddb4","source_ref":"supabase://public.lf_skill_h_screen_rules_snapshot_v1"},{"profile_code":"PERFIL-CX-TRUST-EXPERIENCE-ARCHITECT-LF-20260531","skill_code":"SCREEN_RULES_SNAPSHOT","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"evaluation":"INPUT_REQUIRED_CONTRACT","only_if_applicable":false},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_screen_rules_snapshot_v1","input_required":["pantalla_codigo"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Lee reglas de una pantalla y devuelve huella del analisis","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"SOURCE_CONTRACT","value":"EJECUCION_PERFIL_LF","source_section":"public.lf_skill_catalog_v1"},{"kind":"BOUNDARY","value":"SEMANTIC_OPTIONAL; READ_ONLY skill with source-bound screen code","source_section":"public.lf_profile_skill_selection_prepare_v1"}]},"source_revision":"sha256:e1d9545da14de1f43ebab0a803624c79fdac46f2f33b42ff4ce95a9ca849ddb4","source_ref":"supabase://public.lf_skill_h_screen_rules_snapshot_v1"},{"profile_code":"PERFIL-GAMIFICATION-SYSTEM-ARCHITECT","skill_code":"SCREEN_RULES_SNAPSHOT","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"evaluation":"INPUT_REQUIRED_CONTRACT","only_if_applicable":false},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_screen_rules_snapshot_v1","input_required":["pantalla_codigo"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Lee reglas de una pantalla y devuelve huella del analisis","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"SOURCE_CONTRACT","value":"EJECUCION_PERFIL_LF","source_section":"public.lf_skill_catalog_v1"},{"kind":"BOUNDARY","value":"SEMANTIC_OPTIONAL; READ_ONLY skill with source-bound screen code","source_section":"public.lf_profile_skill_selection_prepare_v1"}]},"source_revision":"sha256:e1d9545da14de1f43ebab0a803624c79fdac46f2f33b42ff4ce95a9ca849ddb4","source_ref":"supabase://public.lf_skill_h_screen_rules_snapshot_v1"},{"profile_code":"PERFIL-PRODUCT-DIRECTOR-LF","skill_code":"SCREEN_RULES_SNAPSHOT","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"evaluation":"INPUT_REQUIRED_CONTRACT","only_if_applicable":false},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_screen_rules_snapshot_v1","input_required":["pantalla_codigo"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Lee reglas de una pantalla y devuelve huella del analisis","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"SOURCE_CONTRACT","value":"EJECUCION_PERFIL_LF","source_section":"public.lf_skill_catalog_v1"},{"kind":"BOUNDARY","value":"SEMANTIC_OPTIONAL; READ_ONLY skill with source-bound screen code","source_section":"public.lf_profile_skill_selection_prepare_v1"}]},"source_revision":"sha256:e1d9545da14de1f43ebab0a803624c79fdac46f2f33b42ff4ce95a9ca849ddb4","source_ref":"supabase://public.lf_skill_h_screen_rules_snapshot_v1"},{"profile_code":"PERFIL-QUALITY-PACK","skill_code":"SCREEN_RULES_SNAPSHOT","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO","PROGRAMACION","OPERACIONES"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"evaluation":"INPUT_REQUIRED_CONTRACT","only_if_applicable":false},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_screen_rules_snapshot_v1","input_required":["pantalla_codigo"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Lee reglas de una pantalla y devuelve huella del analisis","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"SOURCE_CONTRACT","value":"EJECUCION_PERFIL_LF","source_section":"public.lf_skill_catalog_v1"},{"kind":"BOUNDARY","value":"SEMANTIC_OPTIONAL; READ_ONLY skill with source-bound screen code","source_section":"public.lf_profile_skill_selection_prepare_v1"}]},"source_revision":"sha256:e1d9545da14de1f43ebab0a803624c79fdac46f2f33b42ff4ce95a9ca849ddb4","source_ref":"supabase://public.lf_skill_h_screen_rules_snapshot_v1"},{"profile_code":"PERFIL-UI-ARCHITECT","skill_code":"SCREEN_RULES_SNAPSHOT","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO","PROGRAMACION"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"evaluation":"INPUT_REQUIRED_CONTRACT","only_if_applicable":false},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_screen_rules_snapshot_v1","input_required":["pantalla_codigo"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Lee reglas de una pantalla y devuelve huella del analisis","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"SOURCE_CONTRACT","value":"EJECUCION_PERFIL_LF","source_section":"public.lf_skill_catalog_v1"},{"kind":"BOUNDARY","value":"SEMANTIC_OPTIONAL; READ_ONLY skill with source-bound screen code","source_section":"public.lf_profile_skill_selection_prepare_v1"}]},"source_revision":"sha256:e1d9545da14de1f43ebab0a803624c79fdac46f2f33b42ff4ce95a9ca849ddb4","source_ref":"supabase://public.lf_skill_h_screen_rules_snapshot_v1"},{"profile_code":"PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531","skill_code":"SCREEN_RULES_SNAPSHOT","required_operation":"EJECUCION_PERFIL_LF","channels":["PRODUCTO"],"allowed_effects":["READ_ONLY"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"evaluation":"INPUT_REQUIRED_CONTRACT","only_if_applicable":false},"owner_decision_required":false,"catalog_status":"READY","effect":"READ_ONLY","handler_fn":"lf_skill_h_screen_rules_snapshot_v1","input_required":["pantalla_codigo"],"opener_fn":null,"descriptor_status":"CURRENT","descriptor":{"description":"Lee reglas de una pantalla y devuelve huella del analisis","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"SOURCE_CONTRACT","value":"EJECUCION_PERFIL_LF","source_section":"public.lf_skill_catalog_v1"},{"kind":"BOUNDARY","value":"SEMANTIC_OPTIONAL; READ_ONLY skill with source-bound screen code","source_section":"public.lf_profile_skill_selection_prepare_v1"}]},"source_revision":"sha256:e1d9545da14de1f43ebab0a803624c79fdac46f2f33b42ff4ce95a9ca849ddb4","source_ref":"supabase://public.lf_skill_h_screen_rules_snapshot_v1"},{"profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","skill_code":"SKILL_UPDATE_APPLY","required_operation":"ACTUALIZACION_SKILL_LF","channels":["PROGRAMACION"],"allowed_effects":["WRITE_GOVERNED"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"evaluation":"INPUT_REQUIRED_CONTRACT","only_if_applicable":false},"owner_decision_required":false,"catalog_status":"READY","effect":"WRITE_GOVERNED","handler_fn":"lf_skill_h_skill_update_propose_v1","input_required":["target_code","target_path"],"opener_fn":"lf_skill_o_skill_update_v1","descriptor_status":"CURRENT","descriptor":{"description":"Propone una actualización de skill mediante objetivo exacto y apertura gobernada de ACTUALIZACION_SKILL_LF.","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"SOURCE_CONTRACT","value":"ACTUALIZACION_SKILL_LF","source_section":"public.lf_skill_catalog_v1"},{"kind":"BOUNDARY","value":"SEMANTIC_OPTIONAL; no Step40 write; owner verification by governed opener","source_section":"public.lf_skill_h_skill_update_propose_v1"}]},"source_revision":"sha256:d0f5d0d74446040b3974b449a9ceeb418085acdcfcc8b05f119e450aed326b69","source_ref":"supabase://public.lf_skill_h_skill_update_propose_v1"}]$live$::jsonb);

INSERT INTO public.lf_profile_selection_registry_v1(profile_code,descriptor_status) SELECT profile_code,descriptor_status FROM jsonb_populate_recordset(NULL::public.lf_profile_selection_registry_v1,$live$[{"profile_code":"ACT-0051","descriptor_status":"CURRENT","channels":["PRODUCTO","PROGRAMACION"]},{"profile_code":"PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING","descriptor_status":"CURRENT","channels":["PRODUCTO"]},{"profile_code":"PERFIL-CX-TRUST-EXPERIENCE-ARCHITECT-LF-20260531","descriptor_status":"CURRENT","channels":["PRODUCTO"]},{"profile_code":"PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF","descriptor_status":"CURRENT","channels":["OPERACIONES"]},{"profile_code":"PERFIL-GAMIFICATION-SYSTEM-ARCHITECT","descriptor_status":"CURRENT","channels":["PRODUCTO"]},{"profile_code":"PERFIL-PRODUCT-DIRECTOR-LF","descriptor_status":"CURRENT","channels":["PRODUCTO"]},{"profile_code":"PERFIL-QUALITY-PACK","descriptor_status":"CURRENT","channels":["PRODUCTO","PROGRAMACION","OPERACIONES"]},{"profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","descriptor_status":"CURRENT","channels":["PRODUCTO","PROGRAMACION","OPERACIONES"]},{"profile_code":"PERFIL-UI-ARCHITECT","descriptor_status":"CURRENT","channels":["PRODUCTO","PROGRAMACION"]},{"profile_code":"PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531","descriptor_status":"CURRENT","channels":["PRODUCTO"]}]$live$::jsonb);

INSERT INTO public.lf_profile_selector_policy_v1(profile_code,channels) SELECT profile_code,channels FROM jsonb_populate_recordset(NULL::public.lf_profile_selector_policy_v1,$live$[{"profile_code":"ACT-0051","descriptor_status":"CURRENT","channels":["PRODUCTO","PROGRAMACION"]},{"profile_code":"PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING","descriptor_status":"CURRENT","channels":["PRODUCTO"]},{"profile_code":"PERFIL-CX-TRUST-EXPERIENCE-ARCHITECT-LF-20260531","descriptor_status":"CURRENT","channels":["PRODUCTO"]},{"profile_code":"PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF","descriptor_status":"CURRENT","channels":["OPERACIONES"]},{"profile_code":"PERFIL-GAMIFICATION-SYSTEM-ARCHITECT","descriptor_status":"CURRENT","channels":["PRODUCTO"]},{"profile_code":"PERFIL-PRODUCT-DIRECTOR-LF","descriptor_status":"CURRENT","channels":["PRODUCTO"]},{"profile_code":"PERFIL-QUALITY-PACK","descriptor_status":"CURRENT","channels":["PRODUCTO","PROGRAMACION","OPERACIONES"]},{"profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","descriptor_status":"CURRENT","channels":["PRODUCTO","PROGRAMACION","OPERACIONES"]},{"profile_code":"PERFIL-UI-ARCHITECT","descriptor_status":"CURRENT","channels":["PRODUCTO","PROGRAMACION"]},{"profile_code":"PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531","descriptor_status":"CURRENT","channels":["PRODUCTO"]}]$live$::jsonb);

INSERT INTO public.lf_profile_write_authority_v1(profile_code,operation_code,status) SELECT profile_code,operation_code,status FROM jsonb_populate_recordset(NULL::public.lf_profile_write_authority_v1,$live$[{"profile_code":"ACT-0051","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-CX-TRUST-EXPERIENCE-ARCHITECT-LF-20260531","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-GAMIFICATION-SYSTEM-ARCHITECT","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-PRODUCT-DIRECTOR-LF","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-QUALITY-PACK","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","operation_code":"ACTUALIZACION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","operation_code":"ACTUALIZACION_SKILL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-UI-ARCHITECT","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"}]$live$::jsonb);

CREATE SCHEMA saly;
CREATE TABLE saly.creative_render_authorizations_v1(order_id bigint,item_id bigint,layout jsonb);
CREATE TABLE saly.creative_renders_v1(id bigint,order_id bigint,png_sha256 text,width int,height int,created_at timestamptz);
INSERT INTO saly.creative_render_authorizations_v1 VALUES(12,120,'{"fixture":true}');
CREATE TABLE public.lf_activos(codigo_activo text,tipo_activo text,archived_at timestamptz);
CREATE TABLE public.lf_operation_steps(operation_code text,step_id text,step_order int,active bool);
CREATE TABLE public.lf_operation_contracts(operation_code text,status text,contract_code text,contract_sha text);
ALTER TABLE public.lf_operation_execution_steps ADD COLUMN step_order int;
ALTER TABLE public.lf_operation_execution_steps ADD COLUMN evidence_ref text;
ALTER TABLE public.lf_operation_execution_steps ADD COLUMN notes text;
ALTER TABLE public.lf_operation_execution_steps ADD COLUMN created_by_execution_id text;
ALTER TABLE public.lf_operation_step_contracts ADD COLUMN status text;
ALTER TABLE public.lf_operation_step_contracts ADD COLUMN step_order int;
ALTER TABLE public.lf_operation_step_judge_bindings ADD COLUMN status text;
ALTER TABLE public.lf_operation_step_judge_bindings ADD COLUMN step_order int;
ALTER TABLE public.lf_operation_step_judge_bindings ADD COLUMN clean_result_value text;
ALTER TABLE public.lf_operation_step_judge_bindings ADD COLUMN judge_code text;
-- Actual live MD5 58dd7e7b23415478d4943dff5be2deeb
CREATE OR REPLACE FUNCTION public.lf_skill_h_saly_creative_factory_v1(p_input jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions', 'saly'
AS $function$
DECLARE
  e public.lf_operation_execution%ROWTYPE;
  h jsonb;
  bound_skills jsonb;
  v_order bigint;
  a saly.creative_render_authorizations_v1%ROWTYPE;
  v_last jsonb;
  v_req_order text;
BEGIN
  IF jsonb_typeof(p_input)<>'object'
     OR nullif(btrim(coalesce(p_input->>'execution_id','')),'') IS NULL
  THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','SALY_CREATIVE_PARENT_EXECUTION_REQUIRED'); END IF;
  IF (p_input ? 'business_code') OR (p_input ? 'project_code') OR (p_input ? 'source_override')
     OR (p_input ? 'png_sha256') OR (p_input ? 'artifact_ref')
  THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','SALY_CREATIVE_CALLER_AUTHORITY_FORBIDDEN'); END IF;
  IF (p_input ? 'order_id') AND coalesce(p_input->>'order_id','') !~ '^[1-9][0-9]{0,8}$'
  THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','SALY_CREATIVE_ORDER_ID_INVALID'); END IF;

  SELECT * INTO e FROM public.lf_operation_execution
  WHERE execution_id=p_input->>'execution_id'
    AND operation_code='EJECUCION_PERFIL_LF'
    AND target_type='PERFIL'
    AND target_code='PERFIL-UI-ARCHITECT'
    AND status='IN_PROGRESS';
  IF NOT FOUND THEN RETURN jsonb_build_object('status','BLOCKED',
    'blocking_code','SALY_CREATIVE_PARENT_RUN_NOT_ACTIVE_OR_WRONG_PROFILE'); END IF;

  h:=e.manifest->'router_profile_handoff';
  bound_skills:=e.manifest#>'{skill_selection_readback,selected_skill_codes}';
  IF jsonb_typeof(h)<>'object'
     OR h->>'business' IS DISTINCT FROM 'SALY'
     OR h->>'channel' IS DISTINCT FROM 'PRODUCTO'
     OR h->>'profile_code' IS DISTINCT FROM 'PERFIL-UI-ARCHITECT'
     OR h->>'operation_code' IS DISTINCT FROM 'EJECUCION_PERFIL_LF'
     OR nullif(h->>'literal_request','') IS NULL
     OR e.request_sha256 IS DISTINCT FROM
        encode(extensions.digest(convert_to(h->>'literal_request','UTF8'),'sha256'),'hex')
  THEN RETURN jsonb_build_object('status','BLOCKED',
    'blocking_code','SALY_CREATIVE_HANDOFF_SOURCE_INVALID'); END IF;

  -- El pedido sale del texto literal del RUN padre (fuente del dueño), no del llamador.
  -- Si el llamador también lo envía, debe coincidir.
  v_req_order:=(regexp_match(h->>'literal_request',
     'pedido(?:\s+gr[aá]fico)?\s+(?:n[°ºo.]*\s*)?([0-9]{1,9})','i'))[1];
  IF v_req_order IS NULL OR v_req_order !~ '^[1-9][0-9]{0,8}$'
  THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','SALY_CREATIVE_ORDER_ID_NOT_IN_REQUEST'); END IF;
  IF (p_input ? 'order_id') AND p_input->>'order_id' IS DISTINCT FROM v_req_order
  THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','SALY_CREATIVE_ORDER_ID_MISMATCH_REQUEST'); END IF;
  v_order:=v_req_order::bigint;

  IF jsonb_typeof(bound_skills)<>'array'
     OR NOT (bound_skills @> '["SALY_CREATIVE_FACTORY"]'::jsonb)
     OR e.manifest#>>'{skill_selection_readback,source}' IS DISTINCT FROM
        'OFFICIAL_SKILL_POLICY_CURRENT_RUN'
  THEN RETURN jsonb_build_object('status','BLOCKED',
    'blocking_code','SALY_CREATIVE_SKILL_NOT_SELECTED_BY_PARENT'); END IF;

  SELECT * INTO a FROM saly.creative_render_authorizations_v1 WHERE order_id=v_order;
  IF NOT FOUND THEN RETURN jsonb_build_object('status','BLOCKED',
    'blocking_code','SALY_RENDER_ORDER_NOT_AUTHORIZED','order_id',v_order); END IF;

  SELECT jsonb_build_object('render_id',r.id,'png_sha256',r.png_sha256,
           'width',r.width,'height',r.height,'created_at',r.created_at)
  INTO v_last
  FROM saly.creative_renders_v1 r WHERE r.order_id=v_order ORDER BY r.id DESC LIMIT 1;

  RETURN jsonb_build_object(
    'status','READY',
    'schema_version','SALY_CREATIVE_FACTORY_SKILL_RESULT_V1',
    'execution_id',e.execution_id,
    'order_id',v_order,
    'item_id',a.item_id,
    'layout',a.layout,
    'effect','READ_ONLY',
    'next_action',jsonb_build_object(
      'kind','GITHUB_ISSUE_COMMENT',
      'repository','cristhianlujan/claude-persona-lf-patch',
      'issue_number',4886,
      'body',format('/generar %s',v_order)),
    'evidence_rule','EDGE_COMPUTED_FROM_BYTES',
    'last_render',v_last
  );
END
$function$;

-- Actual live MD5 90919f32f44984c713771d80e4825754
CREATE OR REPLACE FUNCTION public.lf_skill_h_skill_update_propose_v1(p_input jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_code text := upper(btrim(coalesce(p_input->>'target_code','')));
  v_path text := btrim(coalesce(p_input->>'target_path',''));
BEGIN
  IF p_input IS NULL OR jsonb_typeof(p_input)<>'object'
    OR v_code !~ '^[A-Z][A-Z0-9_-]{3,159}$'
    OR v_path !~ '^skills/[a-z0-9_-]+(/[A-Za-z0-9_.-]+)+$'
    OR position('..' IN v_path)>0 OR position('//' IN v_path)>0
  THEN
    RAISE EXCEPTION 'SKILL_UPDATE_HANDLER_INVALID_TARGET';
  END IF;
  -- This handler is PROPOSE_ONLY and cannot declare the asset's owner.
  -- Exact owner binding is resolved server-side by the opener.
  RETURN jsonb_build_object(
    'target_code',v_code, 'target_path',v_path,
    'operacion_requerida','ACTUALIZACION_SKILL_LF',
    'escribe',false, 'owner_verification','DEFER_TO_GOVERNED_OPENER');
END
$function$;

-- Actual live MD5 b01b64f88593ee67e13bf855d51857c4
CREATE OR REPLACE FUNCTION public.lf_skill_o_skill_update_v1(p_child text, p_input jsonb, p_parent text, p_run text, p_request_sha text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  v_par public.lf_operation_execution%ROWTYPE;
  v_inv public.lf_skill_invocation_v1%ROWTYPE;
  v_asset public.lf_activos%ROWTYPE;
  v_step public.lf_operation_steps%ROWTYPE;
  v_binding public.lf_operation_step_judge_bindings%ROWTYPE;
  v_contract public.lf_operation_contracts%ROWTYPE;
  v_existing public.lf_operation_execution_steps%ROWTYPE;
  v_t jsonb;
  v_owner jsonb;
  v_c jsonb;
  v_g jsonb;
  v_r jsonb;
  v_res jsonb;
  v_ep jsonb;
  v_root text;
  v_canonical_root text;
  v_owner_execution text;
  v_hist_count integer;
  v_root_count integer;
  v_required_count integer;
  v_path text := btrim(coalesce(p_input->>'target_path',''));
  v_target text := upper(btrim(coalesce(p_input->>'target_code','')));
  v_repo constant text := 'cristhianlujan/claude-persona-lf-patch';
  v_op constant text := 'ACTUALIZACION_SKILL_LF';
BEGIN
  IF p_input IS NULL OR jsonb_typeof(p_input)<>'object'
     OR v_target !~ '^[A-Z][A-Z0-9_-]{3,159}$'
     OR v_path !~ '^skills/[a-z0-9_-]+(/[A-Za-z0-9_.-]+)+$'
     OR position('..' IN v_path)>0 OR position('//' IN v_path)>0
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_TARGET_INVALID'; END IF;
  -- Refuse any call that did not originate at the existing governed profile
  -- invoker. _trusted is replaced by Edge after OIDC and exact GitHub readback.
  v_t := p_input->'_trusted';
  IF jsonb_typeof(v_t) IS DISTINCT FROM 'object'
     OR coalesce(v_t->>'main_sha','') !~ '^[0-9a-f]{40}$'
     OR coalesce(v_t->>'target_blob_sha','') !~ '^[0-9a-f]{40}$'
     OR jsonb_typeof(v_t->'caller') IS DISTINCT FROM 'object'
     OR coalesce(v_t->'caller'->>'method','') <>
          'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
     OR coalesce(v_t->'caller'->>'repository','') <> v_repo
     OR coalesce(v_t->'caller'->>'run_id','') !~ '^[1-9][0-9]{4,19}$'
     OR coalesce(v_t->'caller'->>'workflow_sha','') !~ '^[0-9a-f]{40}$'
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_SERVER_TRUST_MISSING'; END IF;

  SELECT * INTO v_par
  FROM public.lf_operation_execution WHERE execution_id=p_parent
    AND operation_code='EJECUCION_PERFIL_LF' AND status='IN_PROGRESS'
    AND target_type='PERFIL' FOR UPDATE;
  IF NOT FOUND OR v_par.manifest->>'read_only' IS DISTINCT FROM 'true'
    OR v_par.manifest->>'no_write' IS DISTINCT FROM 'true'
    OR v_par.manifest->>'no_promotion' IS DISTINCT FROM 'true'
    OR v_par.manifest->'router_profile_handoff'
       ->'router_authorization_receipt'->>'profile_execution_allowed'
       IS DISTINCT FROM 'true'
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_PARENT_NOT_AUTHORIZED'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1
    WHERE profile_code=v_par.target_code AND operation_code=v_op
      AND status='ACTIVE')
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_PROFILE_OPERATION_NOT_AUTHORIZED'; END IF;
  IF p_request_sha IS DISTINCT FROM v_par.request_sha256
    OR coalesce(p_run,'') !~ '^RUN-[A-Z0-9]{16,24}$'
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_REQUEST_OR_RUN_MISMATCH'; END IF;
  SELECT * INTO v_inv FROM public.lf_skill_invocation_v1
  WHERE skill_run_id=p_run AND skill_code='SKILL_UPDATE_APPLY'
    AND parent_execution_id=p_parent AND child_execution_id=p_child
    AND profile_code=v_par.target_code AND status='COMPLETED'
    AND input_sha256=encode(extensions.digest(convert_to(p_input::text,'UTF8'),'sha256'),'hex')
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_INVOCATION_UNBOUND'; END IF;

  SELECT * INTO v_asset FROM public.lf_activos
  WHERE codigo_activo=v_target AND tipo_activo='SKILL'
    AND archived_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_ASSET_NOT_CURRENT'; END IF;
  -- G1 owner: combine a canonical COMPLETED skill update (all active
  -- contract steps clean) with the README at the exact current GitHub main.
  -- No new owner registry; neither Drive history nor sandbox receipts authorize.
  v_owner := v_t->'github_owner';
  v_root := v_owner->>'root_path';
  IF jsonb_typeof(v_owner) IS DISTINCT FROM 'object'
    OR v_owner->>'asset_code' IS DISTINCT FROM v_target
    OR v_owner->>'main_sha' IS DISTINCT FROM v_t->>'main_sha'
    OR coalesce(v_owner->>'readme_blob_sha','') !~ '^[0-9a-f]{40}$'
    OR coalesce(v_root,'') !~ '^skills/[a-z0-9_-]+$'
    OR v_owner->>'readme_path' IS DISTINCT FROM v_root||'/README.md'
    OR v_path NOT LIKE v_root||'/%'
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_CURRENT_OWNER_PROOF_INVALID'; END IF;

  SELECT count(*) INTO v_required_count
    FROM public.lf_operation_step_contracts
    WHERE operation_code=v_op AND status='ACTIVE_ENFORCEMENT';
  IF v_required_count<>14
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_STEP_CONTRACT_DRIFT:%',v_required_count; END IF;

  WITH verified_owner AS (
    SELECT e.execution_id,e.target_path
    FROM public.lf_operation_execution e
    JOIN public.lf_operation_execution_steps sr
      ON sr.execution_id=e.execution_id AND sr.step_id='skill_resolve'
    WHERE e.operation_code=v_op AND e.target_type='SKILL'
      AND e.target_code=v_target AND e.status='COMPLETED'
      AND sr.status='STEP_PASS_WITH_EVIDENCE'
      AND sr.evidence_payload->>'codigo_activo'=v_target
      AND sr.evidence_payload->>'repo_path'=e.target_path
      AND sr.evidence_payload->>'exact_skill_resolved'='true'
      AND (SELECT count(*) FROM public.lf_operation_execution_steps x
           WHERE x.execution_id=e.execution_id)=v_required_count
      AND (SELECT count(*) FROM public.lf_operation_execution_steps x
           WHERE x.execution_id=e.execution_id
             AND x.status='STEP_PASS_WITH_EVIDENCE')=v_required_count
      AND NOT EXISTS (
        SELECT 1 FROM public.lf_operation_step_contracts c
        LEFT JOIN public.lf_operation_execution_steps x
          ON x.execution_id=e.execution_id AND x.step_id=c.step_id
             AND x.step_order=c.step_order
        WHERE c.operation_code=v_op AND c.status='ACTIVE_ENFORCEMENT'
          AND x.status IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE'
      )
  )
  SELECT count(*),count(DISTINCT target_path),
         min(target_path),min(execution_id)
  INTO v_hist_count,v_root_count,v_canonical_root,v_owner_execution
  FROM verified_owner;
  IF v_hist_count<1 OR v_root_count<>1 OR v_canonical_root IS DISTINCT FROM v_root
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_CANONICAL_OWNER_NOT_VERIFIED'; END IF;
  -- Explicitly re-derive ACT-0001 receipt for the REGISTERED OIDC caller;
  -- no Router execution or direct profile dispatch is introduced.
  v_c := public.lf_skill_child_caller_manifest_v1('SKILL_UPDATE_APPLY');
  IF v_c->>'governed_caller_method' IS DISTINCT FROM v_t->'caller'->>'method'
    OR v_c->>'caller_repository' IS DISTINCT FROM v_repo
    OR v_c->>'caller_workflow_ref' IS DISTINCT FROM v_t->'caller'->>'workflow_ref'
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_CALLER_BINDING_MISMATCH'; END IF;
  v_g:=public.lf_router_governed_caller_route_v1(
    jsonb_build_object(
      'method',v_c->>'governed_caller_method',
      'repository',v_c->>'caller_repository',
      'workflow_ref',v_c->>'caller_workflow_ref',
      'run_id',v_t->'caller'->>'run_id',
      'workflow_sha',v_t->'caller'->>'workflow_sha'),
    v_target,v_path);
  v_r:=v_g->'router_result';
  IF v_g->>'status' IS DISTINCT FROM 'ROUTER_REDERIVED'
    OR v_r->>'status' IS DISTINCT FROM 'READY_TO_EXECUTE'
    OR v_r->>'operation_code' IS DISTINCT FROM v_op
    OR v_r->>'action_code' IS DISTINCT FROM 'SKILL_UPDATE'
    OR v_g->>'semantic_receipt_sha256' !~ '^[0-9a-f]{64}$'
    OR v_g->>'downstream_execution_allowed' IS DISTINCT FROM 'false'
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_ROUTER_REDERIVATION_DENIED:%',
    coalesce(v_g->>'blocking_code',v_r->>'status','UNKNOWN'); END IF;

  SELECT * INTO v_contract FROM public.lf_operation_contracts
  WHERE operation_code=v_op AND status='ACTIVE_ENFORCEMENT';
  IF NOT FOUND OR (SELECT count(*) FROM public.lf_operation_contracts
    WHERE operation_code=v_op AND status='ACTIVE_ENFORCEMENT')<>1
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_CONTRACT_NOT_EXACT'; END IF;
  SELECT * INTO v_step FROM public.lf_operation_steps
  WHERE operation_code=v_op AND step_id='init_execution' AND active=true;
  SELECT * INTO v_binding FROM public.lf_operation_step_judge_bindings
  WHERE operation_code=v_op AND step_id='init_execution'
    AND step_order=v_step.step_order AND status='ACTIVE_ENFORCEMENT';
  IF v_step.step_id IS DISTINCT FROM 'init_execution'
     OR v_binding.clean_result_value IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE'
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_INIT_GATE_INVALID'; END IF;

  v_res:=public.fn_lf_operation_reserve_execution_v1(
    p_child,v_op,'SKILL',v_target,
    'skill-child-v1:'||p_run,p_request_sha,p_parent,v_repo,v_path,
    jsonb_build_object(
      'contract_code',v_contract.contract_code,
      'contract_sha',v_contract.contract_sha,
      'profile_handoff',jsonb_build_object(
        'source_execution_id',p_parent,'skill_run_id',p_run,'via','SKILL_INVOKER'),
      'router','ACT-0001',
      'router_semantic_receipt_sha256',v_g->>'semantic_receipt_sha256',
      'router_governed_caller_code',v_g->>'caller_code',
      'initial_main_revision',v_t->>'main_sha',
      'initial_target_blob_sha',v_t->>'target_blob_sha',
      'owner_provenance',jsonb_build_object(
        'canonical_execution_id',v_owner_execution,
        'canonical_root_path',v_root,
        'source','public.lf_operation_execution+GitHub_MAIN_README',
        'readme_blob_sha',v_owner->>'readme_blob_sha'),
      'github_write_executed',false,'runtime_write_executed',false,
      'production_authorized',false,'automatic_runtime_promotion',false,
      'target_root_path',v_root) || v_c
  );
  IF v_res->>'execution_id' IS DISTINCT FROM p_child
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_RESERVATION_MISMATCH'; END IF;
  IF v_res->>'result'='REPLAY_EXISTING_EXECUTION' THEN
    SELECT * INTO v_existing FROM public.lf_operation_execution_steps
    WHERE execution_id=p_child AND step_id='init_execution'
      AND status=v_binding.clean_result_value;
    IF NOT FOUND THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_REPLAY_NOT_CLEAN'; END IF;
    RETURN v_res||jsonb_build_object('init_step','ALREADY_RECORDED_IDEMPOTENT','next_step','router');
  END IF;
  IF v_res->>'result' IS DISTINCT FROM 'RESERVED_NEW_EXECUTION'
  THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_RESERVATION_NOT_NEW'; END IF;

  v_ep:=jsonb_build_object(
    'execution_id_created',p_child,
    'execution_row_created',true,
    'target_code',v_target,'target_path',v_path,
    'operation_code',v_op,'target_type','SKILL',
    'source_revision',v_t->>'main_sha',
    'asset_owner_binding',v_asset.codigo_activo,
    'verified_owner_execution_id',v_owner_execution,
    'owner_readme_blob_sha',v_owner->>'readme_blob_sha',
    'router_semantic_receipt_sha256',v_g->>'semantic_receipt_sha256',
    'assertions_checked',jsonb_build_array('execution_row_created',
      'asset_current_owner_verified','router_rederived','parent_operation_active'),
    'hard_fails_checked','[]'::jsonb,
    'blocking_codes','[]'::jsonb,
    'step_result',v_binding.clean_result_value,
    'mini_judge_code',v_binding.judge_code,
    'mini_judge_result',v_binding.clean_result_value,
    'recorded_by_rpc','lf_skill_o_skill_update_v1');
  INSERT INTO public.lf_operation_execution_steps(
      execution_id,step_order,step_id,status,evidence_ref,
      evidence_payload,notes,created_by_execution_id)
  VALUES(p_child,v_step.step_order,'init_execution',v_binding.clean_result_value,
      'supabase://public/lf_operation_execution/'||p_child,
      v_ep,'Governed skill update init: no GitHub or product write',p_parent);
  SELECT * INTO v_existing FROM public.lf_operation_execution_steps
  WHERE execution_id=p_child AND step_id='init_execution'
    AND status=v_binding.clean_result_value;
  IF NOT FOUND THEN RAISE EXCEPTION 'SKILL_UPDATE_CHILD_INIT_READBACK_FAILED'; END IF;
  RETURN v_res||jsonb_build_object('init_step','RECORDED','next_step','router',
    'no_write_performed',true,'source_revision',v_t->>'main_sha');
END
$function$;

DO $$BEGIN
 IF md5(pg_get_functiondef('public.lf_skill_h_saly_creative_factory_v1(jsonb)'::regprocedure)) IS DISTINCT FROM '58dd7e7b23415478d4943dff5be2deeb' THEN RAISE EXCEPTION 'HANDLER_SOURCE_DRIFT lf_skill_h_saly_creative_factory_v1';END IF;
 IF md5(pg_get_functiondef('public.lf_skill_h_skill_update_propose_v1(jsonb)'::regprocedure)) IS DISTINCT FROM '90919f32f44984c713771d80e4825754' THEN RAISE EXCEPTION 'HANDLER_SOURCE_DRIFT lf_skill_h_skill_update_propose_v1';END IF;
 IF md5(pg_get_functiondef('public.lf_skill_o_skill_update_v1(text,jsonb,text,text,text)'::regprocedure)) IS DISTINCT FROM 'b01b64f88593ee67e13bf855d51857c4' THEN RAISE EXCEPTION 'HANDLER_SOURCE_DRIFT lf_skill_o_skill_update_v1';END IF;
END$$;
CREATE FUNCTION public.lf_skill_h_input_governance_context_pack_v1(p jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN INSERT INTO public.fixture_calls VALUES(p||jsonb_build_object('fixture_handler','INPUT_GOVERNANCE_CONTEXT_PACK')); RETURN jsonb_build_object('status','COMPLETED','fixture',true); END$$;
CREATE FUNCTION public.lf_skill_h_profile_update_propose_v1(p jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN INSERT INTO public.fixture_calls VALUES(p||jsonb_build_object('fixture_handler','PROFILE_UPDATE_APPLY')); RETURN jsonb_build_object('status','COMPLETED','fixture',true); END$$;
CREATE FUNCTION public.lf_skill_h_saly_app_visual_probe_v1(p jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN INSERT INTO public.fixture_calls VALUES(p||jsonb_build_object('fixture_handler','SALY_APP_VISUAL_PROBE')); RETURN jsonb_build_object('status','COMPLETED','fixture',true); END$$;
CREATE FUNCTION public.lf_skill_h_saly_visual_context_inventory_v1(p jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN INSERT INTO public.fixture_calls VALUES(p||jsonb_build_object('fixture_handler','SALY_VISUAL_CONTEXT_INVENTORY')); RETURN jsonb_build_object('status','COMPLETED','fixture',true); END$$;
CREATE FUNCTION public.lf_skill_h_screen_rules_snapshot_v1(p jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN INSERT INTO public.fixture_calls VALUES(p||jsonb_build_object('fixture_handler','SCREEN_RULES_SNAPSHOT')); RETURN jsonb_build_object('status','COMPLETED','fixture',true); END$$;
-- Other write skill opener boundary (not a full profile update).
CREATE FUNCTION public.lf_skill_o_profile_update_v1(p_child text,p_input jsonb,p_parent text,p_run text,p_request_sha text) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,created_by_execution_id) VALUES(p_child,'ACTUALIZACION_PERFIL_LF','IN_PROGRESS',p_input->>'target_code','PERFIL',p_parent); RETURN jsonb_build_object('fixture',true);END$$;
DO $regress$
DECLARE r record; b text; ch text; eid text; inp jsonb; ctx jsonb; dec jsonb; v jsonb; d jsonb; n int; req text:='ejecutar pedido 12'; selected boolean; expected boolean; reached boolean;
BEGIN
 IF (SELECT count(*) FROM public.lf_skill_selector_policy_v1)<>22 OR (SELECT count(*) FROM public.lf_skill_selection_registry_v1 WHERE descriptor_status='CURRENT')<>7 THEN RAISE EXCEPTION 'REAL_POLICY_CARDINALITY';END IF;
 FOR r IN SELECT p.*,c.effect,c.input_required,d.source_revision FROM public.lf_skill_selector_policy_v1 p JOIN public.lf_skill_catalog_v1 c USING(skill_code) JOIN public.lf_skill_selection_registry_v1 d USING(skill_code) ORDER BY p.skill_code,p.profile_code LOOP
 FOREACH b IN ARRAY ARRAY['LF','SALY'] LOOP
  FOREACH ch IN ARRAY r.channels LOOP
   eid:='LIVE-'||md5(r.profile_code||':'||r.skill_code||':'||b||':'||ch);
   inp:=jsonb_build_object('execution_id',eid,'request_text',req,'profile_code',r.profile_code,'scope',jsonb_build_object('fixture',true),'consumer','CONTEXT_PACK','pantalla_codigo','FIXTURE','target_code','ACT-0043','target_path','skills/skill_creator/SKILL.md');
   INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,request_sha256,manifest) VALUES(eid,'EJECUCION_PERFIL_LF','IN_PROGRESS',r.profile_code,'PERFIL',encode(extensions.digest(convert_to(req,'UTF8'),'sha256'),'hex'),jsonb_build_object('router_profile_handoff',jsonb_build_object('channel',ch,'business',b,'literal_request',req,'profile_code',r.profile_code,'operation_code','EJECUCION_PERFIL_LF'),'skill_selection_readback',jsonb_build_object('selected_skill_codes',jsonb_build_array(r.skill_code),'source','OFFICIAL_SKILL_POLICY_CURRENT_RUN')));
   ctx:=jsonb_build_object('profile_code',r.profile_code,'channel',ch,'step','40','request_text',req,'input',inp);
   expected:= NOT (r.applicability_contract ? 'selection_business') OR r.applicability_contract->>'selection_business'=b;
   IF r.effect='READ_ONLY' THEN
    dec:=jsonb_build_object('selected_skill_codes',jsonb_build_array(r.skill_code),'reason','fixture exact policy regression','evidence_refs',jsonb_build_array('fixture://readback'),'review_mode','CURRENT_CONTEXT_REVIEW','descriptor_revisions',jsonb_build_object(r.skill_code,r.source_revision));
    v:=public.lf_profile_skill_selection_prepare_context_v1(r.profile_code,ch,dec,ctx);
    selected:=coalesce(v->>'status'='READY' AND EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(v->'skills','[]'::jsonb)) x WHERE x->>'skill_code'=r.skill_code),false);
    IF selected IS DISTINCT FROM expected THEN RAISE EXCEPTION 'REAL_SELECTION_REGRESSION % % % % %',r.skill_code,r.profile_code,ch,b,v;END IF;
   ELSE
    -- WRITE_GOVERNED belongs to its own operation, never Step40 selection.
    v:=public.lf_profile_skill_selection_prepare_context_v1(r.profile_code,ch,NULL,ctx);
    IF EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(v->'skills','[]'::jsonb)) x WHERE x->>'skill_code'=r.skill_code) THEN RAISE EXCEPTION 'WRITE_IN_STEP40 %',r.skill_code;END IF;
   END IF;
   SELECT count(*) INTO n FROM public.fixture_calls;
   d:=public.lf_skill_invoke_v1(r.skill_code,eid,inp);
   IF NOT expected THEN
    IF d->>'blocking_code' IS DISTINCT FROM 'SKILL_BUSINESS_POLICY_NOT_AUTHORIZED' OR (SELECT count(*) FROM public.fixture_calls)<>n THEN RAISE EXCEPTION 'REAL_SCOPE_BYPASS % %',r.skill_code,d;END IF;
   ELSIF r.skill_code='SALY_CREATIVE_FACTORY' THEN
    IF d->>'status' IS DISTINCT FROM 'COMPLETED' OR d#>>'{output,status}' IS DISTINCT FROM 'READY' OR d#>>'{output,order_id}' IS DISTINCT FROM '12' THEN RAISE EXCEPTION 'REAL_CREATIVE_HANDLER_REGRESSION %',d;END IF;
   ELSIF r.skill_code='SKILL_UPDATE_APPLY' THEN
    -- The genuine opener MUST reject missing OIDC trust. Proves new guard admits
    -- Reparador to real handler/opener but does not fabricate a trusted caller.
    IF d->>'blocking_code' IS DISTINCT FROM 'SKILL_UPDATE_CHILD_SERVER_TRUST_MISSING' THEN RAISE EXCEPTION 'REAL_REPAIR_ROUTE_REGRESSION %',d;END IF;
   ELSE
    IF d->>'status' IS DISTINCT FROM 'COMPLETED' OR (SELECT count(*) FROM public.fixture_calls)<>n+1 THEN RAISE EXCEPTION 'REAL_POLICY_INVOKER_REGRESSION % %',r.skill_code,d;END IF;
   END IF;
   RAISE NOTICE 'PASS live association % % % %',r.skill_code,r.profile_code,ch,b;
  END LOOP;
 END LOOP;
 END LOOP;
END $regress$;

INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_type,target_code,manifest) VALUES ('FIXTURE-UPDATE-AUTHORITY','ACTUALIZACION_SKILL_LF','IN_PROGRESS','SKILL','FIXTURE','{}');
-- Positive governed child opening: reuse official PG17 fixture boundaries (synthetic trust).
CREATE TABLE public.lf_router_governed_callers(caller_code text,operation_code text,status text);
CREATE OR REPLACE FUNCTION public.lf_skill_child_caller_manifest_v1(p_skill text)
RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT jsonb_build_object(
   'governed_caller_method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1',
   'caller_repository','cristhianlujan/claude-persona-lf-patch',
   'caller_workflow_ref','cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main');
$$;
CREATE FUNCTION public.lf_router_governed_caller_route_v1(p_caller jsonb,p_target text,p_path text)
RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT CASE WHEN EXISTS(SELECT 1 FROM public.lf_router_governed_callers
     WHERE caller_code='CALLER-GHA-NATIVE-SKILL-UPDATE-V1' AND status='ACTIVE')
 THEN jsonb_build_object('status','ROUTER_REDERIVED',
   'router_result',jsonb_build_object('status','READY_TO_EXECUTE',
     'operation_code','ACTUALIZACION_SKILL_LF','action_code','SKILL_UPDATE'),
   'semantic_receipt_sha256',repeat('c',64),
   'downstream_execution_allowed',false,
   'caller_code','CALLER-GHA-NATIVE-SKILL-UPDATE-V1')
 ELSE jsonb_build_object('status','BLOCKED',
   'blocking_code','BLOCK_GOVERNED_CALLER_NOT_REGISTERED') END;
$$;
CREATE FUNCTION public.fn_lf_operation_reserve_execution_v1(
 p_execution_id text,p_operation_code text,p_target_type text,p_target_code text,
 p_idempotency_key text,p_request_sha256 text,p_actor_execution_id text,
 p_target_repo text DEFAULT NULL,p_target_path text DEFAULT NULL,p_manifest jsonb DEFAULT '{}'::jsonb)
RETURNS jsonb LANGUAGE plpgsql AS $$
BEGIN
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,
   target_code,status,manifest,request_sha256,target_repo,target_path,
   idempotency_key,created_by_execution_id)
 VALUES(p_execution_id,p_operation_code,p_target_type,p_target_code,
  'IN_PROGRESS',p_manifest,p_request_sha256,p_target_repo,p_target_path,
   p_idempotency_key,p_actor_execution_id);
 RETURN jsonb_build_object('result','RESERVED_NEW_EXECUTION',
   'execution_id',p_execution_id);
END $$;


INSERT INTO public.lf_router_governed_callers VALUES ('CALLER-GHA-NATIVE-SKILL-UPDATE-V1','ACTUALIZACION_SKILL_LF','ACTIVE');
INSERT INTO public.lf_activos VALUES('ACT-0045','SKILL',NULL);
INSERT INTO public.lf_operation_contracts VALUES ('ACTUALIZACION_SKILL_LF','ACTIVE_ENFORCEMENT','CONTRACT-ACTUALIZACION-SKILL-LF-v0.1',repeat('a',40));
INSERT INTO public.lf_operation_steps VALUES(
 'ACTUALIZACION_SKILL_LF','init_execution',0,true);
INSERT INTO public.lf_operation_step_contracts(operation_code,step_order,step_id,status,created_by_execution_id,updated_by_execution_id) VALUES
 ('ACTUALIZACION_SKILL_LF',0,'init_execution','ACTIVE_ENFORCEMENT','FIXTURE-UPDATE-AUTHORITY','FIXTURE-UPDATE-AUTHORITY'),
 ('ACTUALIZACION_SKILL_LF',10,'router','ACTIVE_ENFORCEMENT','FIXTURE-UPDATE-AUTHORITY','FIXTURE-UPDATE-AUTHORITY'),
 ('ACTUALIZACION_SKILL_LF',20,'skill_resolve','ACTIVE_ENFORCEMENT','FIXTURE-UPDATE-AUTHORITY','FIXTURE-UPDATE-AUTHORITY'),
 ('ACTUALIZACION_SKILL_LF',30,'baseline_read','ACTIVE_ENFORCEMENT','FIXTURE-UPDATE-AUTHORITY','FIXTURE-UPDATE-AUTHORITY'),
 ('ACTUALIZACION_SKILL_LF',40,'change_scope','ACTIVE_ENFORCEMENT','FIXTURE-UPDATE-AUTHORITY','FIXTURE-UPDATE-AUTHORITY'),
 ('ACTUALIZACION_SKILL_LF',50,'regression_plan','ACTIVE_ENFORCEMENT','FIXTURE-UPDATE-AUTHORITY','FIXTURE-UPDATE-AUTHORITY'),
 ('ACTUALIZACION_SKILL_LF',60,'pre_write_execution_binding_gate','ACTIVE_ENFORCEMENT','FIXTURE-UPDATE-AUTHORITY','FIXTURE-UPDATE-AUTHORITY'),
 ('ACTUALIZACION_SKILL_LF',70,'github_write','ACTIVE_ENFORCEMENT','FIXTURE-UPDATE-AUTHORITY','FIXTURE-UPDATE-AUTHORITY'),
 ('ACTUALIZACION_SKILL_LF',80,'github_readback','ACTIVE_ENFORCEMENT','FIXTURE-UPDATE-AUTHORITY','FIXTURE-UPDATE-AUTHORITY'),
 ('ACTUALIZACION_SKILL_LF',90,'deterministic_validation','ACTIVE_ENFORCEMENT','FIXTURE-UPDATE-AUTHORITY','FIXTURE-UPDATE-AUTHORITY'),
 ('ACTUALIZACION_SKILL_LF',100,'semantic_judge','ACTIVE_ENFORCEMENT','FIXTURE-UPDATE-AUTHORITY','FIXTURE-UPDATE-AUTHORITY'),
 ('ACTUALIZACION_SKILL_LF',110,'regression_after','ACTIVE_ENFORCEMENT','FIXTURE-UPDATE-AUTHORITY','FIXTURE-UPDATE-AUTHORITY'),
 ('ACTUALIZACION_SKILL_LF',120,'close','ACTIVE_ENFORCEMENT','FIXTURE-UPDATE-AUTHORITY','FIXTURE-UPDATE-AUTHORITY'),
 ('ACTUALIZACION_SKILL_LF',130,'report_output','ACTIVE_ENFORCEMENT','FIXTURE-UPDATE-AUTHORITY','FIXTURE-UPDATE-AUTHORITY');
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_id,step_order,status,clean_result_value,judge_code,created_by_execution_id,updated_by_execution_id) VALUES(
 'ACTUALIZACION_SKILL_LF','init_execution',0,'ACTIVE_ENFORCEMENT',
 'STEP_PASS_WITH_EVIDENCE','JUDGE-ACTUALIZACION-SKILL-LF-v0.1','FIXTURE-UPDATE-AUTHORITY','FIXTURE-UPDATE-AUTHORITY');

INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest,request_sha256,created_by_execution_id,target_path) VALUES ('FIXTURE-CANONICAL-OWNER','ACTUALIZACION_SKILL_LF','SKILL','ACT-0045','COMPLETED','{}',repeat('a',64),'FIXTURE-UPDATE-AUTHORITY','skills/profile_creator');
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload) SELECT 'FIXTURE-CANONICAL-OWNER',step_order,step_id,'STEP_PASS_WITH_EVIDENCE',CASE WHEN step_id='skill_resolve' THEN jsonb_build_object('codigo_activo','ACT-0045','repo_path','skills/profile_creator','exact_skill_resolved',true) ELSE '{}'::jsonb END FROM public.lf_operation_step_contracts WHERE operation_code='ACTUALIZACION_SKILL_LF';
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest,request_sha256) VALUES ('FIXTURE-REPARADOR-TRUSTED','EJECUCION_PERFIL_LF','PERFIL','PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','IN_PROGRESS','{"read_only":true,"no_write":true,"no_promotion":true,"router_profile_handoff":{"channel":"PROGRAMACION","business":"LF","router_authorization_receipt":{"profile_execution_allowed":true}}}',repeat('a',64));
DO $repair$ DECLARE inp jsonb; out jsonb; replay jsonb; child text; BEGIN
 inp:=jsonb_build_object('target_code','ACT-0045','target_path','skills/profile_creator/SKILL.md','_trusted',jsonb_build_object('main_sha',repeat('a',40),'target_blob_sha',repeat('b',40),'caller',jsonb_build_object('method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1','repository','cristhianlujan/claude-persona-lf-patch','run_id','1234567890','workflow_sha',repeat('d',40),'workflow_ref','cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main'),'github_owner',jsonb_build_object('asset_code','ACT-0045','root_path','skills/profile_creator','readme_path','skills/profile_creator/README.md','readme_blob_sha',repeat('e',40),'main_sha',repeat('a',40))));
 out:=public.lf_skill_invoke_v1('SKILL_UPDATE_APPLY','FIXTURE-REPARADOR-TRUSTED',inp);child:=out->>'child_execution_id';
 IF out->>'status' IS DISTINCT FROM 'COMPLETED' OR child IS NULL OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=child AND operation_code='ACTUALIZACION_SKILL_LF' AND created_by_execution_id='FIXTURE-REPARADOR-TRUSTED' AND manifest->>'github_write_executed'='false' AND manifest->>'runtime_write_executed'='false') OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id=child AND step_id='init_execution' AND status='STEP_PASS_WITH_EVIDENCE')<>1 OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id=child)<>1 THEN RAISE EXCEPTION 'REPARADOR_CHILD_REGRESSION %',out;END IF;
 replay:=public.lf_skill_invoke_v1('SKILL_UPDATE_APPLY','FIXTURE-REPARADOR-TRUSTED',inp);
 IF replay->>'child_execution_id' IS DISTINCT FROM child OR replay->>'replay' IS DISTINCT FROM 'true' OR (SELECT count(*) FROM public.lf_operation_execution WHERE created_by_execution_id='FIXTURE-REPARADOR-TRUSTED')<>1 THEN RAISE EXCEPTION 'REPARADOR_REPLAY_REGRESSION %',replay;END IF;
 RAISE NOTICE 'PASS REPARADOR_TRUSTED_FIXTURE_CHILD_INIT_ONLY';
END $repair$;

ROLLBACK TO SAVEPOINT real_association_regressions;

-- A05/A08/A10 oracle for missing final gate evidence. No counterfeit production closure.
DO $$DECLARE row record; eligible bool;BEGIN FOR row IN SELECT * FROM (VALUES ('no_consumer',false,true,true),('missing_invocation',true,false,true),('document_only',false,false,true)) x(name,association_ok,invocation_ok,document_ok) LOOP eligible:=row.association_ok AND row.invocation_ok AND row.document_ok; IF eligible THEN RAISE EXCEPTION 'ORACLE_FAILURE %',row.name;END IF; RAISE NOTICE 'ORACLE_ONLY % must block; actual v0.8 integral consumer not tested',row.name; END LOOP; END$$;
DO $$BEGIN IF EXISTS(SELECT 1 FROM fixture_findings) THEN RAISE EXCEPTION 'SC07_NO_GO: %',(SELECT string_agg(code,',') FROM fixture_findings); END IF;END$$;
ROLLBACK;
SELECT to_regclass('public.lf_operation_registry') IS NULL AND to_regclass('public.lf_skill_catalog_v1') IS NULL AND to_regprocedure('public.fn_lf_operation_provenance_guard_v1()') IS NULL AS rollback_verified \gset
\if :rollback_verified
  \echo 'SC07_PG17_FIXTURE_PASS. Fixture function tests completed. A05/A08/A10 real integral gate remains NOT_EXECUTED; Router/IG full route not tested.'
\else
  SELECT 1/0;
\endif
