-- LF | Stage two existing creation operations as inactive catalogue candidates.
-- Owner scope: register and associate creators with the Reparador.
-- DRAFT ONLY: no caller, no opener, no invocation, no runtime activation.
-- The existing creator operations remain the sole owners of creation.
-- EKB GOV-SKILL-DETERMINISTIC-FIRST-REPLICATION-001.
BEGIN;
LOCK TABLE public.lf_skill_catalog_v1, public.lf_skill_selection_registry_v1,
  public.lf_skill_selector_policy_v1 IN SHARE ROW EXCLUSIVE MODE;
DO $preflight$
BEGIN
  IF EXISTS (SELECT 1 FROM public.lf_skill_catalog_v1
    WHERE required_operation IN ('CREACION_PERFIL_LF','CREACION_SKILL_LF')
       OR skill_code IN ('PROFILE_CREATE_APPLY','SKILL_CREATE_APPLY'))
  THEN RAISE EXCEPTION 'LF_CREATE_BINDING_PREIMAGE_DRIFT'; END IF;
  IF (SELECT count(*) FROM public.lf_profile_write_authority_v1
      WHERE profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF'
      AND operation_code IN ('CREACION_PERFIL_LF','CREACION_SKILL_LF') AND status='ACTIVE')<>2
  OR (SELECT count(*) FROM public.lf_operation_registry
      WHERE operation_code IN ('CREACION_PERFIL_LF','CREACION_SKILL_LF')
      AND lifecycle_state_code='OP_OPERATIONAL' AND status='PRODUCCION_CONTROLADA_READ_ONLY')<>2
  THEN RAISE EXCEPTION 'LF_CREATE_BINDING_AUTHORITY_DRIFT'; END IF;
  IF to_regprocedure('public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)') IS NULL
     OR to_regprocedure('public.lf_reserve_creation_factory_execution_v1(text,text,text,text,text,text,text,text,jsonb)') IS NULL
     OR public.lf_creation_factory_parity_guard_v1('CREACION_SKILL_LF')->>'valid' IS DISTINCT FROM 'true'
  THEN RAISE EXCEPTION 'LF_CREATE_EXISTING_RECEIVER_DRIFT'; END IF;
END
$preflight$;
-- These adapters only validate a proposed new destination and identify its
-- existing operation. They cannot attest absence, reserve, or write a target.
CREATE FUNCTION public.lf_skill_h_profile_create_propose_v1(p_input jsonb)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER
SET search_path TO pg_catalog, public
AS $handler$
DECLARE v_code text:=p_input->>'target_code'; v_root text:=p_input->>'target_path';
BEGIN
  IF jsonb_typeof(p_input) IS DISTINCT FROM 'object'
     OR jsonb_typeof(p_input->'target_code') IS DISTINCT FROM 'string'
     OR jsonb_typeof(p_input->'target_path') IS DISTINCT FROM 'string'
     OR coalesce(v_code,'') !~ '^PERFIL-[A-Z0-9-]+-LF$'
     OR coalesce(v_root,'') !~ '^profiles/[a-z0-9][a-z0-9_/-]*$'
     OR position('..' IN v_root)>0 OR position('//' IN v_root)>0
     OR right(v_root,1)='/'
  THEN RAISE EXCEPTION 'PROFILE_CREATE_HANDLER_INVALID_TARGET'; END IF;
  RETURN jsonb_build_object('target_code',v_code,'target_path',v_root,
    'operacion_requerida','CREACION_PERFIL_LF','escribe',false,
    'owner_verification','DEFER_TO_GOVERNED_CREATION_RECEIVER');
END
$handler$;
CREATE FUNCTION public.lf_skill_h_skill_create_propose_v1(p_input jsonb)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER
SET search_path TO pg_catalog, public
AS $handler$
DECLARE v_code text:=p_input->>'target_code'; v_root text:=p_input->>'target_path';
BEGIN
  IF jsonb_typeof(p_input) IS DISTINCT FROM 'object'
     OR jsonb_typeof(p_input->'target_code') IS DISTINCT FROM 'string'
     OR jsonb_typeof(p_input->'target_path') IS DISTINCT FROM 'string'
     OR coalesce(v_code,'') !~ '^[A-Z][A-Z0-9_-]{3,159}$'
     OR coalesce(v_root,'') !~ '^skills/[a-z0-9][a-z0-9_-]*$'
  THEN RAISE EXCEPTION 'SKILL_CREATE_HANDLER_INVALID_TARGET'; END IF;
  RETURN jsonb_build_object('target_code',v_code,'target_path',v_root,
    'operacion_requerida','CREACION_SKILL_LF','escribe',false,
    'owner_verification','DEFER_TO_GOVERNED_CREATION_RECEIVER');
END
$handler$;
-- No grant of invocability; new functions only, no existing ACL change.
REVOKE ALL ON FUNCTION public.lf_skill_h_profile_create_propose_v1(jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.lf_skill_h_skill_create_propose_v1(jsonb) FROM PUBLIC, anon, authenticated;
DO $stage$
DECLARE
  r record;
  v_profile constant text:='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF';
  v_before jsonb; v_after jsonb; v_revision text;
  v_probe jsonb; v_rejected boolean; v_count integer;
BEGIN
  v_before:=public.lf_profile_skill_selection_prepare_context_v1(v_profile,'PROGRAMACION',NULL,'{}'::jsonb);
  FOR r IN SELECT * FROM (VALUES
    ('PROFILE_CREATE_APPLY','CREACION_PERFIL_LF','lf_skill_h_profile_create_propose_v1',
     'lf_profile_creation_begin_v1','ACT-0045','gobernanza/contratos/contrato_perfil_lf.yaml',
     'PERFIL-CANDIDATE-TEST-LF','profiles/candidate_test'),
    ('SKILL_CREATE_APPLY','CREACION_SKILL_LF','lf_skill_h_skill_create_propose_v1',
     'lf_reserve_creation_factory_execution_v1','ACT-0043','gobernanza/contratos/contrato_skill_lf.yaml',
     'SKILL_CANDIDATE_TEST_LF','skills/candidate_test')
  ) AS v(skill,op,handler,receiver,creator,contract_ref,test_code,test_path)
  LOOP
    EXECUTE format('SELECT public.%I($1)',r.handler) INTO v_probe
      USING jsonb_build_object('target_code',r.test_code,'target_path',r.test_path);
    IF v_probe->>'operacion_requerida' IS DISTINCT FROM r.op
       OR v_probe->>'escribe' IS DISTINCT FROM 'false'
       OR v_probe->>'target_path' IS DISTINCT FROM r.test_path
    THEN RAISE EXCEPTION 'LF_CREATE_HANDLER_POSITIVE_FAILED:%',r.skill; END IF;
    v_rejected:=false;
    BEGIN
      EXECUTE format('SELECT public.%I($1)',r.handler) INTO v_probe
        USING jsonb_build_object('target_code',r.test_code,'target_path','profiles/../bad');
    EXCEPTION WHEN raise_exception THEN
      IF SQLERRM NOT IN ('PROFILE_CREATE_HANDLER_INVALID_TARGET','SKILL_CREATE_HANDLER_INVALID_TARGET')
      THEN RAISE; END IF;
      v_rejected:=true;
    END;
    IF NOT v_rejected THEN RAISE EXCEPTION 'LF_CREATE_HANDLER_NEGATIVE_FAILED:%',r.skill; END IF;
    SELECT 'sha256:'||encode(extensions.digest(convert_to(pg_get_functiondef(
      to_regprocedure('public.'||r.handler||'(jsonb)')),'UTF8'),'sha256'),'hex') INTO v_revision;
    IF v_revision IS NULL THEN RAISE EXCEPTION 'LF_CREATE_DESCRIPTOR_SOURCE_MISSING'; END IF;
    INSERT INTO public.lf_skill_catalog_v1
      (skill_code,description,required_operation,handler_fn,effect,input_required,status,opener_fn,child_caller)
    VALUES (r.skill,'Candidato inactivo: reutiliza '||r.receiver||'; falta atestación de destino nuevo, selección explícita y opener.',
      r.op,r.handler,'WRITE_GOVERNED',ARRAY['target_code','target_path'],'DRAFT',NULL,NULL);
    INSERT INTO public.lf_skill_selection_registry_v1
      (skill_code,descriptor,source_kind,source_ref,source_revision,descriptor_status,stale_reason,synced_at)
    VALUES(r.skill,jsonb_build_object('schema_version','LF_SKILL_SELECTION_DESCRIPTOR_V1',
      'description','Candidato para '||r.op||' mediante el receptor existente, sin autorización de efecto.',
      'selection_evidence',jsonb_build_array(
        jsonb_build_object('kind','SOURCE_CONTRACT','value',r.op,'source_section',r.contract_ref),
        jsonb_build_object('kind','BOUNDARY','value','DRAFT: no opener/caller; no Step40 write; existing receiver '||r.receiver,'source_section','public.'||r.handler))),
      'SUPABASE_CONTRACT','supabase://public.'||r.handler,v_revision,'CURRENT',NULL,clock_timestamp());
    INSERT INTO public.lf_skill_selector_policy_v1
      (profile_code,skill_code,channels,required_operation,allowed_effects,selection_mode,enabled,
       applicability_contract,policy_evidence_ref,owner_decision_required,updated_at)
    VALUES(v_profile,r.skill,ARRAY['PROGRAMACION'],r.op,ARRAY['WRITE_GOVERNED'],'SEMANTIC_OPTIONAL',false,
      jsonb_build_object('evaluation','INPUT_REQUIRED_CONTRACT','only_if_applicable',false),
      'https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5075',false,clock_timestamp());
    IF NOT EXISTS (SELECT 1 FROM public.lf_skill_catalog_v1 c
      JOIN public.lf_skill_selection_registry_v1 d USING(skill_code)
      JOIN public.lf_skill_selector_policy_v1 p USING(skill_code)
      WHERE c.skill_code=r.skill AND c.status='DRAFT' AND c.opener_fn IS NULL AND c.child_caller IS NULL
      AND c.required_operation=r.op AND d.source_revision=v_revision AND d.descriptor_status='CURRENT'
      AND p.profile_code=v_profile AND p.required_operation=r.op AND p.enabled=false)
    THEN RAISE EXCEPTION 'LF_CREATE_INACTIVE_READBACK_FAILED:%',r.skill; END IF;
  END LOOP;
  v_after:=public.lf_profile_skill_selection_prepare_context_v1(v_profile,'PROGRAMACION',NULL,'{}'::jsonb);
  IF v_after IS DISTINCT FROM v_before
  THEN RAISE EXCEPTION 'LF_CREATE_STEP40_REGRESSION'; END IF;
  SELECT count(*) INTO v_count FROM public.lf_skill_catalog_v1 WHERE required_operation IN ('CREACION_PERFIL_LF','CREACION_SKILL_LF') AND status='DRAFT';
  IF v_count<>2 THEN RAISE EXCEPTION 'LF_CREATE_STAGE_COUNT_MISMATCH'; END IF;
  RAISE NOTICE 'LF_CREATION_STAGE_PASS: two inactive candidate bindings, no invocation or effect';
END
$stage$;

-- Lote 27: additive discovery and explicit child selection candidate.
-- Existing Step40 path remains byte-for-byte identical; no invocation or opener changes.
DO $creation_selection_patch$
DECLARE
  v_before jsonb; v_after jsonb; v_plans_before jsonb; v_plans_after jsonb;
  v_e public.lf_operation_execution%ROWTYPE; v_ctx jsonb; v_probe jsonb; v_count int;
BEGIN
  IF md5(pg_get_functiondef('public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)'::regprocedure))
       IS DISTINCT FROM '451f8e4deebde034a5271184187c37c8'
     OR md5(pg_get_functiondef('public.lf_profile_execution_plan_for_run_v1(text,jsonb)'::regprocedure))
       IS DISTINCT FROM 'aad1da51ada01add2dba88b00b9635d6'
  THEN RAISE EXCEPTION 'CREATION_SELECTION_PREIMAGE_DRIFT'; END IF;
  SELECT coalesce(jsonb_agg(jsonb_build_object('profile',x.profile_code,'channel',x.channel,'decision',x.decision,
   'result',public.lf_profile_skill_selection_prepare_context_v1(x.profile_code,x.channel,x.decision,'{}'::jsonb))
   ORDER BY x.profile_code,x.channel,x.decision::text),'[]'::jsonb)
 INTO v_before
 FROM (SELECT p.profile_code, unnest(p.channels) AS channel, v.decision
   FROM public.lf_profile_selector_policy_v1 p CROSS JOIN (VALUES
    (NULL::jsonb),(jsonb_build_object('selected_skill_codes','[]'::jsonb,'reason','regression fixture')),
    (jsonb_build_object('selected_skill_codes',jsonb_build_array('UNREGISTERED_REGRESSION_TEST'),'reason','negative regression fixture','evidence_refs',jsonb_build_array('fixture'),'review_mode','CURRENT_CONTEXT_REVIEW'))
   ) v(decision)) x;
  SELECT coalesce(jsonb_agg(jsonb_build_object('execution_id',e.execution_id,
   'plan',public.lf_profile_execution_plan_for_run_v1(e.execution_id,NULL)-'governed_creation_selection')
   ORDER BY e.execution_id),'[]'::jsonb)
 INTO v_plans_before
 FROM public.lf_operation_execution e
 WHERE e.status='IN_PROGRESS' AND e.operation_code='EJECUCION_PERFIL_LF'
 AND EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a
   WHERE a.profile_code=e.target_code AND a.status='ACTIVE'
   AND a.operation_code IN ('CREACION_PERFIL_LF','CREACION_SKILL_LF'));
  EXECUTE $creation_selector_definition$CREATE OR REPLACE FUNCTION public.lf_profile_skill_selection_prepare_context_v1(p_profile_code text, p_channel text, p_decision jsonb, p_ctx jsonb)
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
 v_creation_parent public.lf_operation_execution%ROWTYPE; v_creation_inventory jsonb;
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

 -- Explicit creation-child selection is isolated from the Step40 read-only ticket.
 -- This is selection evidence only; it neither invokes a skill nor opens a child.
 IF v_ctx->>'selection_scope'='GOVERNED_CREATION_CHILD_V1' THEN
   SELECT * INTO v_creation_parent FROM public.lf_operation_execution
     WHERE execution_id=v_ctx->>'execution_id'
       AND operation_code='EJECUCION_PERFIL_LF' AND status='IN_PROGRESS'
       AND target_type='PERFIL' AND target_code=p_profile_code;
   IF NOT FOUND OR v_ctx->>'profile_code' IS DISTINCT FROM p_profile_code
     OR v_ctx->>'channel' IS DISTINCT FROM p_channel
     OR v_creation_parent.manifest#>>'{router_profile_handoff,channel}' IS DISTINCT FROM p_channel
     OR v_ctx->>'request_sha256' IS DISTINCT FROM v_creation_parent.request_sha256
     OR v_ctx->>'request_text' IS DISTINCT FROM v_creation_parent.manifest#>>'{router_profile_handoff,literal_request}'
     OR v_creation_parent.manifest->>'read_only' IS DISTINCT FROM 'true'
     OR v_creation_parent.manifest->>'no_write' IS DISTINCT FROM 'true'
     OR v_creation_parent.manifest#>>'{router_profile_handoff,router_authorization_receipt,profile_execution_allowed}' IS DISTINCT FROM 'true'
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','CREATION_SELECTION_PARENT_NOT_BOUND','effect_authorized',false); END IF;
   SELECT coalesce(jsonb_agg(jsonb_build_object(
  'operation_code',b.operation_code,'skill_code',b.skill_code,
  'catalog_status',b.catalog_status,'policy_enabled',b.policy_enabled,
  'source_revision',b.source_revision,'source_ref',b.source_ref,'descriptor',b.descriptor,
  'input_required',b.input_required,'state',b.state,
  'eligible_for_semantic_selection',b.state='ELIGIBLE_FOR_SEMANTIC_SELECTION'
 ) ORDER BY b.operation_code,b.skill_code),'[]'::jsonb)
 INTO v_creation_inventory
 FROM (
 SELECT a.operation_code,c.skill_code,c.status AS catalog_status,p.enabled AS policy_enabled,
        d.source_revision,d.source_ref,d.descriptor,c.input_required,
  CASE WHEN c.skill_code IS NULL THEN 'CREATION_CATALOG_UNREGISTERED'
   WHEN p.skill_code IS NULL THEN 'CREATION_POLICY_UNREGISTERED'
   WHEN c.status IS DISTINCT FROM 'READY' OR p.enabled IS DISTINCT FROM true
     THEN 'CREATION_BINDING_INACTIVE'
   WHEN p.required_operation IS DISTINCT FROM a.operation_code
     OR c.effect IS DISTINCT FROM 'WRITE_GOVERNED'
     OR coalesce('WRITE_GOVERNED'=ANY(p.allowed_effects),false) IS NOT TRUE
     OR p.selection_mode IS DISTINCT FROM 'SEMANTIC_OPTIONAL'
     OR p.owner_decision_required IS DISTINCT FROM false
     OR p.applicability_contract ? 'selection_business'
     OR coalesce(p.applicability_contract->>'only_if_applicable','false') IS DISTINCT FROM 'false'
     THEN 'CREATION_POLICY_NOT_ELIGIBLE'
   WHEN d.descriptor_status IS DISTINCT FROM 'CURRENT'
     OR d.descriptor->>'schema_version' IS DISTINCT FROM 'LF_SKILL_SELECTION_DESCRIPTOR_V1'
     OR nullif(d.source_revision,'') IS NULL OR nullif(d.source_ref,'') IS NULL
     THEN 'CREATION_DESCRIPTOR_NOT_CURRENT'
   WHEN to_regprocedure('public.'||c.handler_fn||'(jsonb)') IS NULL THEN 'CREATION_HANDLER_UNBOUND'
   WHEN d.source_revision IS DISTINCT FROM
     'sha256:'||encode(extensions.digest(convert_to(pg_get_functiondef(
       to_regprocedure('public.'||c.handler_fn||'(jsonb)')),'UTF8'),'sha256'),'hex')
     THEN 'CREATION_DESCRIPTOR_SOURCE_DRIFT'
   WHEN to_regprocedure('public.'||c.opener_fn||'(text,jsonb,text,text,text)') IS NULL
     OR jsonb_typeof(c.child_caller) IS DISTINCT FROM 'object'
     OR NOT EXISTS (SELECT 1 FROM public.lf_router_governed_callers g
       WHERE g.operation_code=a.operation_code AND g.status='ACTIVE'
         AND g.caller_method=c.child_caller->>'method'
         AND g.repository=c.child_caller->>'repository'
         AND g.workflow_ref=c.child_caller->>'workflow_ref')
     THEN 'CREATION_RECEIVER_UNBOUND'
   ELSE 'ELIGIBLE_FOR_SEMANTIC_SELECTION' END AS state
 FROM public.lf_profile_write_authority_v1 a
 LEFT JOIN public.lf_skill_catalog_v1 c ON c.required_operation=a.operation_code
 LEFT JOIN public.lf_skill_selector_policy_v1 p ON p.skill_code=c.skill_code
   AND p.profile_code=a.profile_code AND p_channel=ANY(p.channels)
 LEFT JOIN public.lf_skill_selection_registry_v1 d ON d.skill_code=c.skill_code
 WHERE a.profile_code=p_profile_code AND a.status='ACTIVE'
   AND a.operation_code IN ('CREACION_PERFIL_LF','CREACION_SKILL_LF')
 ) b;
   IF p_decision IS NULL THEN
     RETURN jsonb_build_object('status','READY','selection_scope','GOVERNED_CREATION_CHILD_V1',
       'selection_status','DISCOVERY_ONLY','execution_id',v_creation_parent.execution_id,
       'request_sha256',v_creation_parent.request_sha256,'profile_code',p_profile_code,'channel',p_channel,
       'inventory',v_creation_inventory,'selected_skill_codes','[]'::jsonb,'skills','[]'::jsonb,
       'effect_authorized',false,'downstream_execution_allowed',false);
   END IF;
   IF jsonb_typeof(p_decision) IS DISTINCT FROM 'object'
     OR p_decision->>'selection_scope' IS DISTINCT FROM 'GOVERNED_CREATION_CHILD_V1'
     OR p_decision->>'parent_execution_id' IS DISTINCT FROM v_creation_parent.execution_id
     OR p_decision->>'parent_request_sha256' IS DISTINCT FROM v_creation_parent.request_sha256
     OR p_decision->>'review_mode' IS DISTINCT FROM 'CURRENT_CONTEXT_REVIEW'
     OR nullif(btrim(coalesce(p_decision->>'reason','')),'') IS NULL
     OR jsonb_typeof(p_decision->'selected_skill_codes') IS DISTINCT FROM 'array'
     OR jsonb_typeof(p_decision->'descriptor_revisions') IS DISTINCT FROM 'object'
     OR jsonb_typeof(p_decision->'evidence_refs') IS DISTINCT FROM 'array'
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','CREATION_SELECTION_DECISION_UNBOUND','effect_authorized',false); END IF;
   IF jsonb_array_length(p_decision->'selected_skill_codes')<>1
      OR jsonb_typeof(p_decision#>'{selected_skill_codes,0}') IS DISTINCT FROM 'string'
      OR jsonb_array_length(p_decision->'evidence_refs')=0
      OR EXISTS (SELECT 1 FROM jsonb_array_elements(p_decision->'evidence_refs') x
                 WHERE jsonb_typeof(x) IS DISTINCT FROM 'string' OR nullif(btrim(x#>>'{}'),'') IS NULL)
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','CREATION_SELECTION_REQUIRES_EXPLICIT_ONE','effect_authorized',false); END IF;
   v_input:=v_ctx->'input';
   IF jsonb_typeof(v_input) IS DISTINCT FROM 'object'
      OR jsonb_typeof(v_input->'target_code') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_input->'target_path') IS DISTINCT FROM 'string'
      OR nullif(btrim(v_input->>'target_code'),'') IS NULL
      OR nullif(btrim(v_input->>'target_path'),'') IS NULL
      OR p_decision->>'target_code' IS DISTINCT FROM v_input->>'target_code'
      OR p_decision->>'target_path' IS DISTINCT FROM v_input->>'target_path'
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','CREATION_SELECTION_TARGET_UNBOUND','effect_authorized',false); END IF;
   k:=p_decision#>>'{selected_skill_codes,0}';
   SELECT x INTO v_item FROM jsonb_array_elements(v_creation_inventory) x WHERE x->>'skill_code'=k;
   IF v_item IS NULL OR v_item->>'eligible_for_semantic_selection' IS DISTINCT FROM 'true'
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code',coalesce(v_item->>'state','CREATION_SKILL_NOT_IN_INVENTORY'),'skill_code',k,'effect_authorized',false); END IF;
   IF p_decision->'descriptor_revisions'->>k IS DISTINCT FROM v_item->>'source_revision'
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','CREATION_SELECTION_SOURCE_STALE','effect_authorized',false); END IF;
   RETURN jsonb_build_object('status','READY','selection_scope','GOVERNED_CREATION_CHILD_V1',
     'selection_status','SEMANTIC_SELECTION_ONLY','execution_id',v_creation_parent.execution_id,
     'request_sha256',v_creation_parent.request_sha256,'selected_skill_codes',jsonb_build_array(k),
     'selected_candidate',v_item,'target_code',v_input->>'target_code','target_path',v_input->>'target_path',
     'decision',p_decision,'effect_authorized',false,'downstream_execution_allowed',false);
 END IF;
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
END $function$
$creation_selector_definition$;
  EXECUTE $creation_plan_definition$CREATE OR REPLACE FUNCTION public.lf_profile_execution_plan_for_run_v1(p_execution_id text, p_decision jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE;v_handoff jsonb;v_scope jsonb;
 v_input jsonb;v_ctx jsonb;v_decision jsonb;v_selected jsonb;v_oldplan jsonb;v_screen_request jsonb;v_screen_validation jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.operation_code<>'EJECUCION_PERFIL_LF' OR e.status<>'IN_PROGRESS' THEN
 RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_RUN_INVALID'); END IF;
 v_handoff:=e.manifest->'router_profile_handoff';
 IF jsonb_typeof(v_handoff)<>'object' OR coalesce(v_handoff->>'literal_request','')='' OR
    coalesce(v_handoff->>'channel','')='' THEN
 RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_RUN_HANDOFF_UNREADABLE'); END IF;
 SELECT evidence_payload->'resolved_scope' INTO v_scope
 FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id
 AND step_id='input_validate' AND status='STEP_PASS_WITH_EVIDENCE';

 IF v_scope IS NULL AND upper(coalesce(v_handoff#>>'{scope,target_type}',''))='PANTALLA'
   AND jsonb_typeof(e.manifest->'screen_selection_result')='object' THEN
   v_screen_request:=public.lf_profile_screen_selector_semantic_prepare_v1(
     v_handoff->>'literal_request',v_handoff->'scope');
   v_screen_validation:=public.lf_profile_screen_selector_semantic_validate_v1(
     v_screen_request,e.manifest->'screen_selection_result');
   IF v_screen_validation->>'status'='VALID'
      AND v_screen_validation->>'decision'='SELECTED'
      AND nullif(v_screen_validation->>'selected_screen_code','') IS NOT NULL THEN
     v_scope:=coalesce(v_handoff->'scope','{}'::jsonb)||
       jsonb_build_object('resolved_screen_code',
         v_screen_validation->>'selected_screen_code',
         'resolution_method','DETERMINISTIC_SHORTLIST_THEN_SEMANTIC');
   END IF;
 END IF;
 -- Rehydrate the same validated scope for both the selector and the binder.
 IF v_scope IS NULL AND e.manifest->>'executor_mode' IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN
   SELECT public.lf_profile_execution_input_validate_v1(
     e.execution_id,v_handoff->>'literal_request',s.evidence_ref,v_handoff
   ) INTO v_screen_validation
   FROM public.lf_operation_execution_steps s WHERE s.execution_id=e.execution_id
     AND s.step_id='profile_source_read' AND s.status='STEP_PASS_WITH_EVIDENCE';
   IF v_screen_validation->>'status'='READY' THEN
     v_scope:=v_screen_validation->'resolved_scope';
   END IF;
 END IF;
 v_input:=jsonb_build_object('execution_id',p_execution_id,
   'request_text',v_handoff->>'literal_request',
   'profile_code',e.target_code,'consumer','CONTEXT_PACK');
 IF jsonb_typeof(v_scope)='object' AND v_scope<>'{}'::jsonb THEN
   v_input:=v_input||jsonb_build_object('scope',v_scope,
       'pantalla_codigo',v_scope->>'resolved_screen_code');
 END IF;
 v_ctx:=jsonb_build_object('profile_code',e.target_code,
    'channel',v_handoff->>'channel',
    'step',CASE WHEN v_scope IS NOT NULL THEN '40' ELSE '30' END,
    'request_text',v_handoff->>'literal_request',
    'intent',coalesce(v_handoff->>'intent',v_handoff->>'literal_request'),
    'input',v_input,
    'input_summary',jsonb_build_object('available_keys',
      (SELECT jsonb_agg(k ORDER BY k) FROM jsonb_object_keys(v_input) k),
      'screen_code',v_input->>'pantalla_codigo'));
 v_decision:=coalesce(e.manifest->'skill_selection_decision',p_decision);
 IF v_decision IS NOT NULL AND v_decision ? 'selected_skill_code' THEN
   v_decision:=public.lf_skill_selection_legacy_running_compat_v1(p_execution_id,v_decision);
 END IF;
 v_selected:=public.lf_profile_skill_selection_prepare_context_v1(
   e.target_code,v_handoff->>'channel',v_decision,v_ctx);
 v_oldplan:=public.lf_profile_execution_plan_v1(e.target_code,v_handoff->>'channel',NULL);
 IF v_oldplan->>'operation_code'<>'EJECUCION_PERFIL_LF' OR
    jsonb_array_length(coalesce(v_oldplan->'steps','[]'::jsonb))<>11 THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_OPERATION_PLAN_CONTRACT_INVALID'); END IF;

 -- Inventory is additive: it never becomes the Step40 skills list or decision.
 IF EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a
   WHERE a.profile_code=e.target_code AND a.status='ACTIVE'
     AND a.operation_code IN ('CREACION_PERFIL_LF','CREACION_SKILL_LF')) THEN
   v_oldplan:=v_oldplan||jsonb_build_object('governed_creation_selection',
     public.lf_profile_skill_selection_prepare_context_v1(e.target_code,v_handoff->>'channel',NULL,
       jsonb_build_object('selection_scope','GOVERNED_CREATION_CHILD_V1',
         'execution_id',e.execution_id,'profile_code',e.target_code,'channel',v_handoff->>'channel',
         'request_sha256',e.request_sha256,'request_text',v_handoff->>'literal_request')));
 END IF;
 RETURN v_oldplan||jsonb_build_object(
    'status',v_selected->>'status','skills',coalesce(v_selected->'skills','[]'::jsonb),
    'selection_receipt',v_selected,
    'skill_candidates',v_selected->'skill_candidates',
    'selected_skill_codes',v_selected->'selected_skill_codes',
    'skill_selection_status',v_selected->>'selection_status',
    'content_findings',v_selected->'content_findings',
    'continuation_allowed',v_selected->'continuation_allowed',
    'next_action',v_selected->>'next_action',
    'blocking_code',v_selected->>'blocking_code');
END $function$
$creation_plan_definition$;
  SELECT coalesce(jsonb_agg(jsonb_build_object('profile',x.profile_code,'channel',x.channel,'decision',x.decision,
   'result',public.lf_profile_skill_selection_prepare_context_v1(x.profile_code,x.channel,x.decision,'{}'::jsonb))
   ORDER BY x.profile_code,x.channel,x.decision::text),'[]'::jsonb)
 INTO v_after
 FROM (SELECT p.profile_code, unnest(p.channels) AS channel, v.decision
   FROM public.lf_profile_selector_policy_v1 p CROSS JOIN (VALUES
    (NULL::jsonb),(jsonb_build_object('selected_skill_codes','[]'::jsonb,'reason','regression fixture')),
    (jsonb_build_object('selected_skill_codes',jsonb_build_array('UNREGISTERED_REGRESSION_TEST'),'reason','negative regression fixture','evidence_refs',jsonb_build_array('fixture'),'review_mode','CURRENT_CONTEXT_REVIEW'))
   ) v(decision)) x;
  SELECT coalesce(jsonb_agg(jsonb_build_object('execution_id',e.execution_id,
   'plan',public.lf_profile_execution_plan_for_run_v1(e.execution_id,NULL)-'governed_creation_selection')
   ORDER BY e.execution_id),'[]'::jsonb)
 INTO v_plans_after
 FROM public.lf_operation_execution e
 WHERE e.status='IN_PROGRESS' AND e.operation_code='EJECUCION_PERFIL_LF'
 AND EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a
   WHERE a.profile_code=e.target_code AND a.status='ACTIVE'
   AND a.operation_code IN ('CREACION_PERFIL_LF','CREACION_SKILL_LF'));
  IF v_before IS DISTINCT FROM v_after OR v_plans_before IS DISTINCT FROM v_plans_after
  THEN RAISE EXCEPTION 'CREATION_SELECTION_LEGACY_REGRESSION'; END IF;
  -- On each live authorized Reparador run, prove candidate discovery never selects a DRAFT.
  -- Do not mutate or reuse a RUN as execution evidence.
  FOR v_e IN SELECT e.* FROM public.lf_operation_execution e
    WHERE e.status='IN_PROGRESS' AND e.operation_code='EJECUCION_PERFIL_LF'
    AND e.target_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF'
    AND e.manifest#>>'{router_profile_handoff,channel}'='PROGRAMACION'
    AND e.manifest->>'read_only'='true' AND e.manifest->>'no_write'='true'
    AND e.manifest#>>'{router_profile_handoff,router_authorization_receipt,profile_execution_allowed}'='true'
  LOOP
    v_ctx:=jsonb_build_object('selection_scope','GOVERNED_CREATION_CHILD_V1','execution_id',v_e.execution_id,
      'profile_code',v_e.target_code,'channel','PROGRAMACION','request_sha256',v_e.request_sha256,
      'request_text',v_e.manifest#>>'{router_profile_handoff,literal_request}',
      'input',jsonb_build_object('target_code','PERFIL-CANDIDATE-TEST-LF','target_path','profiles/candidate_test'));
    v_probe:=public.lf_profile_skill_selection_prepare_context_v1(v_e.target_code,'PROGRAMACION',NULL,v_ctx);
    IF v_probe->>'selection_status' IS DISTINCT FROM 'DISCOVERY_ONLY'
       OR v_probe->'selected_skill_codes' IS DISTINCT FROM '[]'::jsonb
       OR (SELECT count(*) FROM jsonb_array_elements(v_probe->'inventory') x
           WHERE x->>'state'='CREATION_BINDING_INACTIVE' AND x->>'eligible_for_semantic_selection'='false')<>2
    THEN RAISE EXCEPTION 'CREATION_DISCOVERY_DRAFT_CHECK_FAILED'; END IF;
    v_probe:=public.lf_profile_skill_selection_prepare_context_v1(v_e.target_code,'PROGRAMACION',
      jsonb_build_object('selection_scope','GOVERNED_CREATION_CHILD_V1','parent_execution_id',v_e.execution_id,
        'parent_request_sha256',v_e.request_sha256,'review_mode','CURRENT_CONTEXT_REVIEW',
        'selected_skill_codes',jsonb_build_array('PROFILE_CREATE_APPLY'),'reason','negative fixture DRAFT',
        'evidence_refs',jsonb_build_array('migration:test'),'descriptor_revisions','{}'::jsonb,
        'target_code','PERFIL-CANDIDATE-TEST-LF','target_path','profiles/candidate_test'),v_ctx);
    IF v_probe->>'blocking_code' IS DISTINCT FROM 'CREATION_BINDING_INACTIVE'
    THEN RAISE EXCEPTION 'CREATION_DRAFT_SELECTION_NOT_REJECTED'; END IF;
    v_probe:=public.lf_profile_skill_selection_prepare_context_v1(v_e.target_code,'PROGRAMACION',NULL,
      v_ctx||jsonb_build_object('request_sha256','wrong'));
    IF v_probe->>'blocking_code' IS DISTINCT FROM 'CREATION_SELECTION_PARENT_NOT_BOUND'
    THEN RAISE EXCEPTION 'CREATION_PARENT_BINDING_NEGATIVE_FAILED'; END IF;
  END LOOP;
  RAISE NOTICE 'CREATION_SELECTION_LEGACY_EQUIVALENCE_OK selector_cases=% run_cases=%',jsonb_array_length(v_before),jsonb_array_length(v_plans_before);
END
$creation_selection_patch$;

-- Existing selected invoker: explicit creation scope only. DRAFT bindings
-- must fail in the selector before any skill invocation. No new RPC/dispatcher.
DO $creation_invoker_patch$
DECLARE v_e public.lf_operation_execution%ROWTYPE; v_result jsonb; v_before_count bigint; v_after_count bigint;
BEGIN
  IF md5(pg_get_functiondef('public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)'::regprocedure))
       IS DISTINCT FROM '5518b63ac3a1707ffeda5989a9f1d5c4'
  THEN RAISE EXCEPTION 'CREATION_INVOKER_PREIMAGE_DRIFT'; END IF;
  EXECUTE $creation_invoker_definition$CREATE OR REPLACE FUNCTION public.lf_profile_skill_invoke_selected_v1(p_execution_id text, p_channel text, p_skill_code text, p_input jsonb, p_semantic_decision jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE e record; v_plan jsonb; v_skill jsonb; v_out jsonb; v_receipt jsonb;
 v_app_contract jsonb; v_app_evidence jsonb; v_app_path text[];
 v_app_value text;
 v_creation_mode boolean:=false; v_creation_selection jsonb; v_creation_candidate jsonb; v_creation_trust jsonb; v_creation_dest jsonb;
BEGIN
 SELECT target_code,status,operation_code,manifest,request_sha256 INTO e FROM public.lf_operation_execution
 WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.status<>'IN_PROGRESS' OR e.operation_code<>'EJECUCION_PERFIL_LF' THEN
  RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_PARENT_RUN_NOT_ACTIVE'); END IF;
 IF e.manifest#>>'{router_profile_handoff,channel}' IS DISTINCT FROM p_channel THEN
  RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_CHANNEL_NOT_BOUND_TO_PARENT_RUN'); END IF;

 IF p_semantic_decision->>'selection_scope'='GOVERNED_CREATION_CHILD_V1' THEN
   v_creation_mode:=true;
   -- Resolve from the authenticated parent and the exact requested destination.
   -- The Step40 sticky decision is NOT read or replaced.
   v_creation_selection:=public.lf_profile_skill_selection_prepare_context_v1(e.target_code,p_channel,
     p_semantic_decision,jsonb_build_object('selection_scope','GOVERNED_CREATION_CHILD_V1',
       'execution_id',p_execution_id,'profile_code',e.target_code,'channel',p_channel,
       'request_sha256',e.request_sha256,'request_text',e.manifest#>>'{router_profile_handoff,literal_request}',
       'input',p_input));
   IF v_creation_selection->>'status' IS DISTINCT FROM 'READY'
      OR v_creation_selection->>'selection_status' IS DISTINCT FROM 'SEMANTIC_SELECTION_ONLY'
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code',coalesce(v_creation_selection->>'blocking_code','CREATION_SELECTION_NOT_READY'),
     'effect_authorized',false); END IF;
   v_creation_candidate:=v_creation_selection->'selected_candidate';
   IF v_creation_candidate->>'skill_code' IS DISTINCT FROM p_skill_code
      OR v_creation_candidate->>'operation_code' NOT IN ('CREACION_PERFIL_LF','CREACION_SKILL_LF')
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','CREATION_INVOCATION_SELECTION_MISMATCH','effect_authorized',false); END IF;
   v_creation_trust:=p_input->'_trusted';
   v_creation_dest:=v_creation_trust->'github_destination';
   IF jsonb_typeof(v_creation_trust) IS DISTINCT FROM 'object'
      OR jsonb_typeof(v_creation_dest) IS DISTINCT FROM 'object'
      OR coalesce(v_creation_trust->>'main_sha','') !~ '^[0-9a-f]{40}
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
   -- The generic invoker treats an opener returning normally as success.
   -- For a creation child require real canonical init/readback before returning
   -- success. This is in the same subtransaction as the call: rollback on drift.
   IF v_creation_mode AND v_out->>'status'='COMPLETED' THEN
     IF nullif(v_out->>'child_execution_id','') IS NULL
        OR nullif(v_out->>'skill_run_id','') IS NULL
        OR NOT EXISTS (SELECT 1 FROM public.lf_operation_execution child
          JOIN public.lf_operation_execution_steps init ON init.execution_id=child.execution_id
            AND init.step_id='init_execution'
          JOIN public.lf_operation_step_judge_bindings binding ON binding.operation_code=child.operation_code
            AND binding.step_id='init_execution' AND binding.step_order=init.step_order
            AND binding.status='ACTIVE_ENFORCEMENT' AND binding.clean_result_value=init.status
          WHERE child.execution_id=v_out->>'child_execution_id'
            AND child.operation_code=v_creation_candidate->>'operation_code'
            AND child.target_code=p_input->>'target_code' AND child.target_path=p_input->>'target_path'
            AND child.created_by_execution_id=p_execution_id
            AND child.manifest#>>'{profile_handoff,source_execution_id}'=p_execution_id
            AND child.manifest#>>'{profile_handoff,skill_run_id}'=v_out->>'skill_run_id'
            AND child.status IN ('IN_PROGRESS','COMPLETED','CONTROLLED_READ_ONLY_PASS'))
     THEN RAISE EXCEPTION 'CREATION_INVOCATION_CHILD_READBACK_MISSING'; END IF;
   END IF;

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

      OR v_creation_trust ? 'target_blob_sha'
      OR v_creation_dest->'absence_verified' IS DISTINCT FROM 'true'::jsonb
      OR v_creation_dest->>'method' IS DISTINCT FROM 'EXACT_REVISION_PARENT_DIRECTORY_INVENTORY'
      OR v_creation_dest->>'main_sha' IS DISTINCT FROM v_creation_trust->>'main_sha'
      OR v_creation_dest->>'target_code' IS DISTINCT FROM p_input->>'target_code'
      OR v_creation_dest->>'root_path' IS DISTINCT FROM p_input->>'target_path'
      OR v_creation_dest->>'parent_path' IS DISTINCT FROM CASE v_creation_candidate->>'operation_code'
           WHEN 'CREACION_PERFIL_LF' THEN 'profiles' ELSE 'skills' END
      OR jsonb_typeof(v_creation_trust->'caller') IS DISTINCT FROM 'object'
      OR coalesce(v_creation_trust#>>'{caller,run_id}','') !~ '^[1-9][0-9]*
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

      OR coalesce(v_creation_trust#>>'{caller,workflow_sha}','') !~ '^[0-9a-f]{40}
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

   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','CREATION_INVOCATION_DESTINATION_PROOF_INVALID','effect_authorized',false); END IF;
   IF NOT EXISTS (SELECT 1 FROM public.lf_skill_catalog_v1 c
      WHERE c.skill_code=p_skill_code AND c.required_operation=v_creation_candidate->>'operation_code'
      AND c.status='READY' AND c.effect='WRITE_GOVERNED' AND c.opener_fn IS NOT NULL
      AND c.child_caller->>'method'=v_creation_trust#>>'{caller,method}'
      AND c.child_caller->>'repository'=v_creation_trust#>>'{caller,repository}'
      AND c.child_caller->>'workflow_ref'=v_creation_trust#>>'{caller,workflow_ref}')
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','CREATION_INVOCATION_CALLER_UNBOUND','effect_authorized',false); END IF;
   -- No promotion or GitHub write authority is issued here. The registered
   -- existing creator opener still owns target exclusion, Router receipt,
   -- concurrency/idempotency and canonical init. Fail closed until that opener exists.
   v_plan:=jsonb_build_object('status','READY','skills',jsonb_build_array(
     v_creation_candidate||jsonb_build_object('required_operation',v_creation_candidate->>'operation_code',
       'effect','WRITE_GOVERNED','selection_mode','SEMANTIC_DESCRIPTOR',
       'selection_evidence',jsonb_build_object('selection_scope','GOVERNED_CREATION_CHILD_V1',
         'parent_request_sha256',e.request_sha256,'target_code',p_input->>'target_code','target_path',p_input->>'target_path',
         'descriptor_revision',v_creation_candidate->>'source_revision',
         'reason',p_semantic_decision->>'reason','evidence_refs',p_semantic_decision->'evidence_refs',
         'review_mode','CURRENT_CONTEXT_REVIEW','source_ref',v_creation_candidate->>'source_ref'))));
 ELSE
 v_plan:=public.lf_profile_execution_plan_for_run_v1(p_execution_id,p_semantic_decision);
 END IF;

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
$creation_invoker_definition$;
  FOR v_e IN SELECT e.* FROM public.lf_operation_execution e
    WHERE e.status='IN_PROGRESS' AND e.operation_code='EJECUCION_PERFIL_LF'
    AND e.target_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF'
    AND e.manifest#>>'{router_profile_handoff,channel}'='PROGRAMACION'
    AND e.manifest->>'read_only'='true' AND e.manifest->>'no_write'='true'
    AND e.manifest#>>'{router_profile_handoff,router_authorization_receipt,profile_execution_allowed}'='true'
  LOOP
    SELECT count(*) INTO v_before_count FROM public.lf_skill_invocation_v1 WHERE parent_execution_id=v_e.execution_id;
    v_result:=public.lf_profile_skill_invoke_selected_v1(v_e.execution_id,'PROGRAMACION','PROFILE_CREATE_APPLY',
      jsonb_build_object('target_code','PERFIL-CANDIDATE-TEST-LF','target_path','profiles/candidate_test'),
      jsonb_build_object('selection_scope','GOVERNED_CREATION_CHILD_V1','parent_execution_id',v_e.execution_id,
        'parent_request_sha256',v_e.request_sha256,'review_mode','CURRENT_CONTEXT_REVIEW',
        'selected_skill_codes',jsonb_build_array('PROFILE_CREATE_APPLY'),'reason','negative fixture DRAFT',
        'evidence_refs',jsonb_build_array('migration:test'),'descriptor_revisions','{}'::jsonb,
        'target_code','PERFIL-CANDIDATE-TEST-LF','target_path','profiles/candidate_test'));
    SELECT count(*) INTO v_after_count FROM public.lf_skill_invocation_v1 WHERE parent_execution_id=v_e.execution_id;
    IF v_result->>'blocking_code' IS DISTINCT FROM 'CREATION_BINDING_INACTIVE'
       OR v_before_count IS DISTINCT FROM v_after_count
    THEN RAISE EXCEPTION 'CREATION_INVOKER_DRAFT_MUST_NOT_INVOKE'; END IF;
  END LOOP;
END
$creation_invoker_patch$;
COMMIT;
