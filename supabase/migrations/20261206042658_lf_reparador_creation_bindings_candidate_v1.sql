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
      'SUPABASE_CONTRACT','supabase://public.'||r.handler,v_revision,'CURRENT',NULL,now());
    INSERT INTO public.lf_skill_selector_policy_v1
      (profile_code,skill_code,channels,required_operation,allowed_effects,selection_mode,enabled,
       applicability_contract,policy_evidence_ref,owner_decision_required,updated_at)
    SELECT p.profile_code,r.skill,p.channels,r.op,p.allowed_effects,p.selection_mode,false,
      p.applicability_contract,'https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5080',p.owner_decision_required,now()
    FROM public.lf_skill_selector_policy_v1 p
    WHERE p.profile_code=v_profile AND p.enabled
      AND p.skill_code=CASE r.skill WHEN 'PROFILE_CREATE_APPLY' THEN 'PROFILE_UPDATE_APPLY' ELSE 'SKILL_UPDATE_APPLY' END
      AND p.allowed_effects=ARRAY['WRITE_GOVERNED'] AND p.selection_mode='SEMANTIC_OPTIONAL';
    GET DIAGNOSTICS v_count=ROW_COUNT;
    IF v_count<>1 THEN RAISE EXCEPTION 'LF_CREATE_POLICY_TEMPLATE_DRIFT:%',r.skill; END IF;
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
COMMIT;
