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
  v_before jsonb; v_after jsonb; v_plans_before jsonb; v_plans_after jsonb; v_def text;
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
  v_def:=pg_get_functiondef('public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)'::regprocedure);
  IF cardinality(string_to_array(v_def,$sdecla$ r record;n integer;k text;$sdecla$)) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'CREATION_PATCH_ANCHOR_DRIFT:sdecl'; END IF;
  v_def:=replace(v_def,$sdecla$ r record;n integer;k text;$sdecla$,$sdeclb$ r record;n integer;k text;
 v_creation_parent public.lf_operation_execution%ROWTYPE; v_creation_inventory jsonb;$sdeclb$);
  IF cardinality(string_to_array(v_def,$sbrancha$ IF v_ctx<>'{}'::jsonb AND ($sbrancha$)) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'CREATION_PATCH_ANCHOR_DRIFT:sbranch'; END IF;
  v_def:=replace(v_def,$sbrancha$ IF v_ctx<>'{}'::jsonb AND ($sbrancha$,$sbranchb$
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
 IF v_ctx<>'{}'::jsonb AND ($sbranchb$);
  EXECUTE v_def;
  v_def:=pg_get_functiondef('public.lf_profile_execution_plan_for_run_v1(text,jsonb)'::regprocedure);
  IF cardinality(string_to_array(v_def,$pbrancha$ RETURN v_oldplan||jsonb_build_object($pbrancha$)) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'CREATION_PATCH_ANCHOR_DRIFT:pbranch'; END IF;
  v_def:=replace(v_def,$pbrancha$ RETURN v_oldplan||jsonb_build_object($pbrancha$,$pbranchb$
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
 RETURN v_oldplan||jsonb_build_object($pbranchb$);
  EXECUTE v_def;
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
-- Existing selected invoker: explicit creation scope only. No new RPC.
DO $creation_invoker_patch$
DECLARE v_def text; v_e public.lf_operation_execution%ROWTYPE; v_result jsonb; v_before_count bigint; v_after_count bigint; v_case record;
BEGIN
  v_def:=pg_get_functiondef('public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)'::regprocedure);
  IF md5(v_def) IS DISTINCT FROM '5518b63ac3a1707ffeda5989a9f1d5c4'
  THEN RAISE EXCEPTION 'CREATION_INVOKER_PREIMAGE_DRIFT'; END IF;
  IF cardinality(string_to_array(v_def,$idecla$ v_app_value text;$idecla$)) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'CREATION_PATCH_ANCHOR_DRIFT:idecl'; END IF;
  v_def:=replace(v_def,$idecla$ v_app_value text;$idecla$,$ideclb$ v_app_value text;
 v_creation_mode boolean:=false; v_creation_selection jsonb; v_creation_candidate jsonb; v_creation_trust jsonb; v_creation_dest jsonb;$ideclb$);
  IF cardinality(string_to_array(v_def,$iselecta$ SELECT target_code,status,operation_code,manifest INTO e FROM public.lf_operation_execution$iselecta$)) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'CREATION_PATCH_ANCHOR_DRIFT:iselect'; END IF;
  v_def:=replace(v_def,$iselecta$ SELECT target_code,status,operation_code,manifest INTO e FROM public.lf_operation_execution$iselecta$,$iselectb$ SELECT target_code,status,operation_code,manifest,request_sha256 INTO e FROM public.lf_operation_execution$iselectb$);
  IF cardinality(string_to_array(v_def,$iroutea$ v_plan:=public.lf_profile_execution_plan_for_run_v1(p_execution_id,p_semantic_decision);$iroutea$)) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'CREATION_PATCH_ANCHOR_DRIFT:iroute'; END IF;
  v_def:=replace(v_def,$iroutea$ v_plan:=public.lf_profile_execution_plan_for_run_v1(p_execution_id,p_semantic_decision);$iroutea$,$irouteb$
 IF p_semantic_decision->>'selection_scope'='GOVERNED_CREATION_CHILD_V1' THEN
   v_creation_mode:=true;
   PERFORM 1 FROM public.lf_operation_execution
     WHERE execution_id=p_execution_id AND status='IN_PROGRESS' AND request_sha256=e.request_sha256
     FOR UPDATE;
   IF NOT FOUND THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','CREATION_PARENT_CHANGED'); END IF;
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
      OR NOT coalesce(v_creation_candidate->>'operation_code' IN ('CREACION_PERFIL_LF','CREACION_SKILL_LF'),false)
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','CREATION_INVOCATION_SELECTION_MISMATCH','effect_authorized',false); END IF;
   v_creation_trust:=p_input->'_trusted';
   v_creation_dest:=v_creation_trust->'github_destination';
   IF jsonb_typeof(v_creation_trust) IS DISTINCT FROM 'object'
      OR jsonb_typeof(v_creation_dest) IS DISTINCT FROM 'object'
      OR coalesce(v_creation_trust->>'main_sha','') !~ '^[0-9a-f]{40}$'
      OR v_creation_trust ? 'target_blob_sha'
      OR v_creation_dest->'absence_verified' IS DISTINCT FROM 'true'::jsonb
      OR v_creation_dest->>'method' IS DISTINCT FROM 'EXACT_REVISION_PARENT_DIRECTORY_INVENTORY'
      OR v_creation_dest->>'main_sha' IS DISTINCT FROM v_creation_trust->>'main_sha'
      OR v_creation_dest->>'target_code' IS DISTINCT FROM p_input->>'target_code'
      OR v_creation_dest->>'root_path' IS DISTINCT FROM p_input->>'target_path'
      OR v_creation_dest->>'parent_path' IS DISTINCT FROM CASE v_creation_candidate->>'operation_code'
           WHEN 'CREACION_PERFIL_LF' THEN 'profiles' ELSE 'skills' END
      OR jsonb_typeof(v_creation_trust->'caller') IS DISTINCT FROM 'object'
      OR coalesce(v_creation_trust#>>'{caller,run_id}','') !~ '^[1-9][0-9]*$'
      OR coalesce(v_creation_trust#>>'{caller,workflow_sha}','') !~ '^[0-9a-f]{40}$'
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','CREATION_INVOCATION_DESTINATION_PROOF_INVALID','effect_authorized',false); END IF;
   IF NOT EXISTS (SELECT 1 FROM public.lf_skill_catalog_v1 c
      WHERE c.skill_code=p_skill_code AND c.required_operation=v_creation_candidate->>'operation_code'
      AND c.status='READY' AND c.effect='WRITE_GOVERNED' AND c.opener_fn IS NOT NULL
      AND c.child_caller->>'method'=v_creation_trust#>>'{caller,method}'
      AND c.child_caller->>'repository'=v_creation_trust#>>'{caller,repository}'
      AND c.child_caller->>'workflow_ref'=v_creation_trust#>>'{caller,workflow_ref}')
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','CREATION_INVOCATION_CALLER_UNBOUND','effect_authorized',false); END IF;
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
$irouteb$);
  IF cardinality(string_to_array(v_def,$ireadbacka$   v_out:=public.lf_skill_invoke_v1(p_skill_code,p_execution_id,p_input);$ireadbacka$)) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'CREATION_PATCH_ANCHOR_DRIFT:ireadback'; END IF;
  v_def:=replace(v_def,$ireadbacka$   v_out:=public.lf_skill_invoke_v1(p_skill_code,p_execution_id,p_input);$ireadbacka$,$ireadbackb$   v_out:=public.lf_skill_invoke_v1(p_skill_code,p_execution_id,p_input);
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
     IF EXISTS (SELECT 1 FROM public.lf_profile_skill_selection_receipt_v1 s
       WHERE s.skill_run_id=v_out->>'skill_run_id'
         AND (s.parent_execution_id IS DISTINCT FROM p_execution_id OR s.skill_code IS DISTINCT FROM p_skill_code
              OR s.selection_evidence IS DISTINCT FROM v_receipt))
     THEN RAISE EXCEPTION 'CREATION_INVOCATION_REPLAY_RECEIPT_MISMATCH'; END IF;
   END IF;
$ireadbackb$);
  EXECUTE v_def;
  FOR v_e IN SELECT e.* FROM public.lf_operation_execution e
    WHERE e.status='IN_PROGRESS' AND e.operation_code='EJECUCION_PERFIL_LF'
    AND e.target_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF'
    AND e.manifest#>>'{router_profile_handoff,channel}'='PROGRAMACION'
    AND e.manifest->>'read_only'='true' AND e.manifest->>'no_write'='true'
    AND e.manifest#>>'{router_profile_handoff,router_authorization_receipt,profile_execution_allowed}'='true'
  LOOP
    FOR v_case IN SELECT * FROM (VALUES
       ('PROFILE_CREATE_APPLY','PERFIL-CANDIDATE-TEST-LF','profiles/candidate_test'),
       ('SKILL_CREATE_APPLY','SKILL_CANDIDATE_TEST_LF','skills/candidate_test')
     ) c(skill,code,path)
    LOOP
      SELECT count(*) INTO v_before_count FROM public.lf_skill_invocation_v1 WHERE parent_execution_id=v_e.execution_id;
      v_result:=public.lf_profile_skill_invoke_selected_v1(v_e.execution_id,'PROGRAMACION',v_case.skill,
        jsonb_build_object('target_code',v_case.code,'target_path',v_case.path),
        jsonb_build_object('selection_scope','GOVERNED_CREATION_CHILD_V1','parent_execution_id',v_e.execution_id,
          'parent_request_sha256',v_e.request_sha256,'review_mode','CURRENT_CONTEXT_REVIEW',
          'selected_skill_codes',jsonb_build_array(v_case.skill),'reason','negative fixture DRAFT',
          'evidence_refs',jsonb_build_array('migration:test'),'descriptor_revisions','{}'::jsonb,
          'target_code',v_case.code,'target_path',v_case.path));
      SELECT count(*) INTO v_after_count FROM public.lf_skill_invocation_v1 WHERE parent_execution_id=v_e.execution_id;
      IF v_result->>'blocking_code' IS DISTINCT FROM 'CREATION_BINDING_INACTIVE'
         OR v_before_count IS DISTINCT FROM v_after_count
      THEN RAISE EXCEPTION 'CREATION_INVOKER_DRAFT_MUST_NOT_INVOKE:%',v_case.skill; END IF;
    END LOOP;
  END LOOP;
END
$creation_invoker_patch$;

-- Lote 28: bridge the two DRAFT bindings to the original creation receivers.
-- This adapter does not grant authority, record router PASS, write source,
-- create lf_activos rows or enable a creator. The current caller limitation
-- is preserved and remains a NO-GO for activation.
DO $creation_receivers_preimage$
BEGIN
  IF md5(pg_get_functiondef('public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)'::regprocedure))
       IS DISTINCT FROM 'b9da477274b4d9e3062af8cd901686f3'
     OR md5(pg_get_functiondef('public.lf_reserve_creation_factory_execution_v1(text,text,text,text,text,text,text,text,jsonb)'::regprocedure))
       IS DISTINCT FROM '52b5b34babb632fd551cc313c04b3f62'
     OR md5(pg_get_functiondef('public.lf_router_governed_caller_route_v1(jsonb,text,text)'::regprocedure))
       IS DISTINCT FROM '31cfa1fa74a69aa73dd4bb25d5e00190'
  THEN RAISE EXCEPTION 'CREATION_RECEIVER_PREIMAGE_DRIFT'; END IF;
END
$creation_receivers_preimage$;

CREATE FUNCTION public.lf_skill_o_creation_factory_v1(
  p_child text,p_input jsonb,p_parent text,p_run text,p_request_sha text
) RETURNS jsonb
LANGUAGE plpgsql SECURITY INVOKER
SET search_path TO pg_catalog, public, extensions
AS $creation_opener$
DECLARE
  v_parent public.lf_operation_execution%ROWTYPE;
  v_inv public.lf_skill_invocation_v1%ROWTYPE;
  v_catalog public.lf_skill_catalog_v1%ROWTYPE;
  v_caller public.lf_router_governed_callers%ROWTYPE;
  v_child public.lf_operation_execution%ROWTYPE;
  v_trust jsonb; v_dest jsonb; v_identity jsonb; v_route jsonb;
  v_router jsonb; v_manifest jsonb; v_res jsonb; v_proposal jsonb;
  v_target text; v_path text; v_type text; v_action text; v_operation text;
  v_key text; v_lock bigint;
  v_repo constant text:='cristhianlujan/claude-persona-lf-patch';
BEGIN
  IF jsonb_typeof(p_input) IS DISTINCT FROM 'object'
     OR coalesce(p_run,'') !~ '^RUN-[A-Z0-9]{16,24}$'
     OR p_child IS DISTINCT FROM 'EXEC-SKILL-'||substr(p_run,5,16)
     OR coalesce(p_request_sha,'') !~ '^[0-9a-f]{64}$'
     OR nullif(btrim(coalesce(p_parent,'')),'') IS NULL
  THEN RAISE EXCEPTION 'CREATION_OPENER_INPUT_INVALID'; END IF;
  SELECT * INTO v_parent FROM public.lf_operation_execution
    WHERE execution_id=p_parent AND operation_code='EJECUCION_PERFIL_LF'
      AND target_type='PERFIL' AND status='IN_PROGRESS' FOR UPDATE;
  IF NOT FOUND OR v_parent.request_sha256 IS DISTINCT FROM p_request_sha
     OR v_parent.manifest->>'read_only' IS DISTINCT FROM 'true'
     OR v_parent.manifest->>'no_write' IS DISTINCT FROM 'true'
     OR v_parent.manifest->>'governed_repair_write' IS DISTINCT FROM 'false'
     OR v_parent.manifest#>>'{router_profile_handoff,profile_code}' IS DISTINCT FROM v_parent.target_code
     OR v_parent.manifest#>>'{router_profile_handoff,router_authorization_receipt,profile_execution_allowed}' IS DISTINCT FROM 'true'
     OR v_parent.manifest#>>'{router_profile_handoff,router_authorization_receipt,effect_authority}' IS DISTINCT FROM 'false'
  THEN RAISE EXCEPTION 'CREATION_OPENER_PARENT_NOT_AUTHORIZED'; END IF;

  SELECT * INTO v_inv FROM public.lf_skill_invocation_v1
    WHERE skill_run_id=p_run AND parent_execution_id=p_parent
      AND child_execution_id=p_child AND profile_code=v_parent.target_code
      AND status='COMPLETED'
      AND input_sha256=encode(extensions.digest(convert_to(p_input::text,'UTF8'),'sha256'),'hex');
  IF NOT FOUND THEN RAISE EXCEPTION 'CREATION_OPENER_INVOCATION_UNBOUND'; END IF;
  SELECT * INTO v_catalog FROM public.lf_skill_catalog_v1 WHERE skill_code=v_inv.skill_code;
  IF NOT FOUND OR v_catalog.status IS DISTINCT FROM 'READY'
     OR v_catalog.effect IS DISTINCT FROM 'WRITE_GOVERNED'
     OR v_catalog.opener_fn IS DISTINCT FROM 'lf_skill_o_creation_factory_v1'
  THEN RAISE EXCEPTION 'CREATION_OPENER_CATALOG_INACTIVE'; END IF;
  v_operation:=v_catalog.required_operation;
  IF v_operation='CREACION_PERFIL_LF' AND v_inv.skill_code='PROFILE_CREATE_APPLY' THEN
    v_type:='PERFIL'; v_action:='PROFILE_CREATE';
    v_proposal:=public.lf_skill_h_profile_create_propose_v1(p_input);
  ELSIF v_operation='CREACION_SKILL_LF' AND v_inv.skill_code='SKILL_CREATE_APPLY' THEN
    v_type:='SKILL'; v_action:='SKILL_CREATE';
    v_proposal:=public.lf_skill_h_skill_create_propose_v1(p_input);
  ELSE RAISE EXCEPTION 'CREATION_OPENER_OPERATION_MISMATCH'; END IF;
  IF v_proposal->>'operacion_requerida' IS DISTINCT FROM v_operation
     OR v_proposal->>'escribe' IS DISTINCT FROM 'false'
     OR NOT EXISTS (SELECT 1 FROM public.lf_profile_write_authority_v1 a
       WHERE a.profile_code=v_parent.target_code AND a.operation_code=v_operation AND a.status='ACTIVE')
     OR NOT EXISTS (SELECT 1 FROM public.lf_skill_selector_policy_v1 p
       WHERE p.profile_code=v_parent.target_code AND p.skill_code=v_inv.skill_code
       AND p.required_operation=v_operation AND p.enabled AND NOT p.owner_decision_required
       AND v_parent.manifest#>>'{router_profile_handoff,channel}'=ANY(p.channels)
       AND 'WRITE_GOVERNED'=ANY(p.allowed_effects))
  THEN RAISE EXCEPTION 'CREATION_OPENER_OPERATION_NOT_AUTHORIZED'; END IF;

  v_target:=v_proposal->>'target_code'; v_path:=v_proposal->>'target_path';
  v_trust:=p_input->'_trusted'; v_dest:=v_trust->'github_destination'; v_identity:=v_trust->'caller';
  IF jsonb_typeof(v_trust) IS DISTINCT FROM 'object'
     OR jsonb_typeof(v_dest) IS DISTINCT FROM 'object'
     OR jsonb_typeof(v_identity) IS DISTINCT FROM 'object'
     OR coalesce(v_trust->>'main_sha','') !~ '^[0-9a-f]{40}$'
     OR v_trust ? 'target_blob_sha'
     OR v_dest->'absence_verified' IS DISTINCT FROM 'true'::jsonb
     OR v_dest->>'method' IS DISTINCT FROM 'EXACT_REVISION_PARENT_DIRECTORY_INVENTORY'
     OR v_dest->>'main_sha' IS DISTINCT FROM v_trust->>'main_sha'
     OR v_dest->>'target_code' IS DISTINCT FROM v_target
     OR v_dest->>'root_path' IS DISTINCT FROM v_path
     OR v_identity->>'repository' IS DISTINCT FROM v_repo
     OR coalesce(v_identity->>'run_id','') !~ '^[1-9][0-9]*$'
     OR coalesce(v_identity->>'workflow_sha','') !~ '^[0-9a-f]{40}$'
     OR v_catalog.child_caller->>'method' IS DISTINCT FROM v_identity->>'method'
     OR v_catalog.child_caller->>'repository' IS DISTINCT FROM v_identity->>'repository'
     OR v_catalog.child_caller->>'workflow_ref' IS DISTINCT FROM v_identity->>'workflow_ref'
  THEN RAISE EXCEPTION 'CREATION_OPENER_DESTINATION_OR_CALLER_UNBOUND'; END IF;
  SELECT * INTO v_caller FROM public.lf_router_governed_callers g
    WHERE g.status='ACTIVE' AND g.caller_method=v_identity->>'method'
      AND g.repository=v_identity->>'repository' AND g.workflow_ref=v_identity->>'workflow_ref'
      AND g.asset_type=v_type AND g.action_code=v_action AND g.operation_code=v_operation;
  IF NOT FOUND THEN RAISE EXCEPTION 'CREATION_OPENER_CALLER_NOT_ADMITTED'; END IF;

  -- Ask the existing ACT-0001 entry point. Do not inject a subject or fabricate a receipt.
  v_route:=public.lf_router_governed_caller_route_v1(v_identity,v_target,v_path);
  v_router:=v_route->'router_result';
  IF v_route->>'status' IS DISTINCT FROM 'ROUTER_REDERIVED'
     OR v_router->>'status' IS DISTINCT FROM 'READY_TO_EXECUTE'
     OR v_router->>'operation_code' IS DISTINCT FROM v_operation
     OR v_router->>'action_code' IS DISTINCT FROM v_action
     OR v_route->>'caller_code' IS DISTINCT FROM v_caller.caller_code
     OR coalesce(v_route->>'semantic_receipt_sha256','') !~ '^[0-9a-f]{64}$'
     OR v_route->>'downstream_execution_allowed' IS DISTINCT FROM 'false'
     OR v_route#>>'{semantic_request,positive_target_refs,0}' IS DISTINCT FROM v_target
  THEN RAISE EXCEPTION 'CREATION_OPENER_ROUTE_NOT_ADMITTED:%',
       coalesce(v_route->>'blocking_code',v_router->>'status','UNKNOWN'); END IF;

  -- Serialize this bridge's same-code and same-root reservations in fixed order.
  -- All other creation producers still need cross-writer regression validation.
  FOR v_lock IN SELECT DISTINCT k FROM unnest(ARRAY[
      hashtextextended('LF_CREATION_CODE:'||upper(v_target),0),
      hashtextextended('LF_CREATION_PATH:'||v_repo||':'||lower(v_path),0)
    ]) AS keys(k) ORDER BY k
  LOOP PERFORM pg_advisory_xact_lock(v_lock); END LOOP;
  IF EXISTS (SELECT 1 FROM public.lf_activos a WHERE upper(a.codigo_activo)=upper(v_target)
             OR (a.archived_at IS NULL AND lower(rtrim(coalesce(a.ruta_esperada,''),'/'))=lower(v_path)))
    OR EXISTS (SELECT 1 FROM public.lf_operation_execution e
      WHERE e.operation_code IN ('CREACION_PERFIL_LF','CREACION_SKILL_LF')
        AND e.target_type IN ('PERFIL','SKILL') AND e.execution_id<>p_child
        AND (upper(e.target_code)=upper(v_target)
          OR (e.target_repo=v_repo AND lower(rtrim(coalesce(e.target_path,''),'/'))=lower(v_path)))
        AND e.status NOT IN ('ABANDONED','CANCELLED','BLOCKED_BY_ENFORCEMENT'))
  THEN RAISE EXCEPTION 'CREATION_OPENER_DESTINATION_ALREADY_RESERVED'; END IF;
  -- Target-scoped key prevents a second child when OIDC run metadata changes.
  -- A different parent/child is a conflict, not an excuse to reuse someone else's RUN.
  v_key:='creation-target-v1:'||encode(extensions.digest(convert_to(v_type||':'||v_target,'UTF8'),'sha256'),'hex');
  v_manifest:=jsonb_build_object(
      'profile_handoff',jsonb_build_object('source_execution_id',p_parent,'skill_run_id',p_run,'via','SKILL_INVOKER'),
      'parent_execution_id',p_parent,'initial_main_revision',v_trust->>'main_sha',
      'github_destination',v_dest,'router','ACT-0001',
      'router_governed_caller_code',v_route->>'caller_code',
      'router_semantic_receipt_sha256',v_route->>'semantic_receipt_sha256',
      'router_semantic_request',v_route->'semantic_request',
      'caller_run_id',v_identity->>'run_id','caller_workflow_sha',v_identity->>'workflow_sha',
      'target_root_path',v_path,'runtime_enabled',false,'production_impact',false,
      'production_authorized',false,'promotion_authorized',false,'automatic_impact','BLOQUEADO',
      'github_write_executed',false,'runtime_write_executed',false)
      || public.lf_skill_child_caller_manifest_v1(v_inv.skill_code);
  IF v_operation='CREACION_PERFIL_LF' THEN
    v_res:=public.lf_profile_creation_begin_v1(p_child,v_target,v_repo,v_path,p_request_sha,v_key,p_parent,v_manifest);
  ELSE
    v_res:=public.lf_reserve_creation_factory_execution_v1(p_child,v_operation,v_target,v_key,p_request_sha,p_parent,v_repo,v_path,v_manifest);
    IF v_res#>>'{factory_parity,valid}' IS DISTINCT FROM 'true'
    THEN RAISE EXCEPTION 'CREATION_OPENER_FACTORY_PARITY_FAILED'; END IF;
  END IF;
  IF v_res->>'execution_id' IS DISTINCT FROM p_child
     OR v_res->>'status' IS DISTINCT FROM 'IN_PROGRESS'
     OR v_res->>'result' IS DISTINCT FROM 'RESERVED_NEW_EXECUTION'
     OR v_res->>'dispatch_permitted' IS DISTINCT FROM 'true'
  THEN RAISE EXCEPTION 'CREATION_OPENER_RESERVATION_NOT_NEW_OR_EXACT'; END IF;
  SELECT * INTO v_child FROM public.lf_operation_execution WHERE execution_id=p_child;
  IF NOT FOUND OR v_child.operation_code IS DISTINCT FROM v_operation
     OR v_child.target_type IS DISTINCT FROM v_type OR v_child.target_code IS DISTINCT FROM v_target
     OR v_child.target_repo IS DISTINCT FROM v_repo OR v_child.target_path IS DISTINCT FROM v_path
     OR v_child.created_by_execution_id IS DISTINCT FROM p_parent
     OR v_child.request_sha256 IS DISTINCT FROM p_request_sha
     OR v_child.status IS DISTINCT FROM 'IN_PROGRESS'
     OR v_child.manifest->'runtime_enabled' IS DISTINCT FROM 'false'::jsonb
     OR v_child.manifest->'production_authorized' IS DISTINCT FROM 'false'::jsonb
     OR v_child.manifest->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
     OR v_child.manifest->>'automatic_impact' IS DISTINCT FROM 'BLOQUEADO'
     OR NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps s
        JOIN public.lf_operation_step_judge_bindings b
          ON b.operation_code=v_operation AND b.step_id=s.step_id
          AND b.step_order=s.step_order AND b.status='ACTIVE_ENFORCEMENT'
          AND b.clean_result_value=s.status
        WHERE s.execution_id=p_child AND s.step_id='init_execution')
  THEN RAISE EXCEPTION 'CREATION_OPENER_CHILD_INIT_READBACK_FAILED'; END IF;
  RETURN v_res||jsonb_build_object('init_step','RECORDED','next_step','router',
    'child_effect_verified',false,'no_source_write_performed',true);
END
$creation_opener$;
REVOKE ALL ON FUNCTION public.lf_skill_o_creation_factory_v1(text,jsonb,text,text,text) FROM PUBLIC, anon, authenticated;

DO $creation_opener_stage$
DECLARE n integer; v_case record;
BEGIN
  -- Invalid input cannot reach either receiver. No real RUN is created by this test.
  BEGIN
    PERFORM public.lf_skill_o_creation_factory_v1(NULL,'{}'::jsonb,NULL,NULL,NULL);
    RAISE EXCEPTION 'CREATION_OPENER_NEGATIVE_FAILED';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM IS DISTINCT FROM 'CREATION_OPENER_INPUT_INVALID' THEN RAISE; END IF;
  END;
  UPDATE public.lf_skill_catalog_v1 SET opener_fn='lf_skill_o_creation_factory_v1'
    WHERE skill_code IN ('PROFILE_CREATE_APPLY','SKILL_CREATE_APPLY')
      AND status='DRAFT' AND opener_fn IS NULL AND child_caller IS NULL;
  GET DIAGNOSTICS n=ROW_COUNT;
  IF n<>2 THEN RAISE EXCEPTION 'CREATION_OPENER_DRAFT_BINDING_COUNT'; END IF;
  IF (SELECT count(*) FROM public.lf_skill_catalog_v1 c
      JOIN public.lf_skill_selector_policy_v1 p USING(skill_code)
      WHERE c.skill_code IN ('PROFILE_CREATE_APPLY','SKILL_CREATE_APPLY')
        AND c.status='DRAFT' AND c.opener_fn='lf_skill_o_creation_factory_v1'
        AND c.child_caller IS NULL AND p.profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND NOT p.enabled)<>2
  THEN RAISE EXCEPTION 'CREATION_OPENER_DRAFT_READBACK_FAILED'; END IF;
  RAISE NOTICE 'CREATION_OPENER_STAGED_INACTIVE';
END
$creation_opener_stage$;
COMMIT;
