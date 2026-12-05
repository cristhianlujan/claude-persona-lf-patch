-- LF: owner-approved scope, issue #5075 comment 7444319627.
-- CANDIDATE: only descriptor and policy for SKILL_UPDATE_APPLY.
-- No runtime invocation, permission expansion, function or Router change.
-- Apply exclusively by LF Migration Merge Train after admission.
BEGIN;
LOCK TABLE public.lf_skill_selection_registry_v1, public.lf_skill_selector_policy_v1 IN SHARE ROW EXCLUSIVE MODE;
DO $candidate$
DECLARE
  v_profile constant text := 'PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF';
  v_skill constant text := 'SKILL_UPDATE_APPLY';
  v_op constant text := 'ACTUALIZACION_SKILL_LF';
  v_revision constant text := 'sha256:d0f5d0d74446040b3974b449a9ceeb418085acdcfcc8b05f119e450aed326b69';
  v_live_revision text;
  v_count integer;
  v_before jsonb;
  v_after jsonb;
BEGIN
  IF EXISTS(SELECT 1 FROM public.lf_skill_selection_registry_v1 WHERE skill_code=v_skill)
     OR EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 WHERE skill_code=v_skill)
  THEN RAISE EXCEPTION 'SKILL_BINDING_PREIMAGE_DRIFT'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.lf_skill_catalog_v1 c
      WHERE c.skill_code=v_skill AND c.status='READY' AND c.required_operation=v_op
      AND c.effect='WRITE_GOVERNED' AND c.handler_fn='lf_skill_h_skill_update_propose_v1'
      AND c.opener_fn='lf_skill_o_skill_update_v1'
      AND c.input_required=ARRAY['target_code','target_path']::text[])
    OR NOT EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a
      WHERE a.profile_code=v_profile AND a.operation_code=v_op AND a.status='ACTIVE')
    OR NOT EXISTS(SELECT 1 FROM public.lf_profile_selector_policy_v1 p
      JOIN public.lf_profile_selection_registry_v1 r USING(profile_code)
      WHERE p.profile_code=v_profile AND 'PROGRAMACION'=ANY(p.channels)
      AND r.descriptor_status='CURRENT')
    OR to_regprocedure('public.lf_skill_o_skill_update_v1(text,jsonb,text,text,text)') IS NULL
  THEN RAISE EXCEPTION 'SKILL_BINDING_AUTHORITY_OR_SOURCE_DRIFT'; END IF;
  SELECT 'sha256:'||encode(extensions.digest(convert_to(pg_get_functiondef(
    'public.lf_skill_h_skill_update_propose_v1(jsonb)'::regprocedure),'UTF8'),'sha256'),'hex')
    INTO v_live_revision;
  IF v_live_revision IS DISTINCT FROM v_revision
  THEN RAISE EXCEPTION 'SKILL_DESCRIPTOR_SOURCE_DRIFT'; END IF;
  IF md5(pg_get_functiondef('public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)'::regprocedure))
      IS DISTINCT FROM '451f8e4deebde034a5271184187c37c8'
  THEN RAISE EXCEPTION 'SKILL_SELECTOR_SOURCE_DRIFT'; END IF;
  v_before:=public.lf_profile_skill_selection_prepare_context_v1(v_profile,'PROGRAMACION',NULL,'{}'::jsonb);
  IF v_before->>'status' IS DISTINCT FROM 'READY'
  THEN RAISE EXCEPTION 'SKILL_SELECTOR_BASELINE_NOT_READY'; END IF;
  INSERT INTO public.lf_skill_selection_registry_v1
    (skill_code,descriptor,source_kind,source_ref,source_revision,descriptor_status,stale_reason,synced_at)
  VALUES(v_skill,jsonb_build_object('schema_version','LF_SKILL_SELECTION_DESCRIPTOR_V1',
    'description','Propone una actualización de skill mediante objetivo exacto y apertura gobernada de ACTUALIZACION_SKILL_LF.',
    'selection_evidence',jsonb_build_array(
      jsonb_build_object('kind','SOURCE_CONTRACT','value',v_op,'source_section','public.lf_skill_catalog_v1'),
      jsonb_build_object('kind','BOUNDARY','value','SEMANTIC_OPTIONAL; no Step40 write; owner verification by governed opener','source_section','public.lf_skill_h_skill_update_propose_v1'))),
    'SUPABASE_CONTRACT','supabase://public.lf_skill_h_skill_update_propose_v1',v_live_revision,'CURRENT',NULL,clock_timestamp());
  GET DIAGNOSTICS v_count=ROW_COUNT;
  IF v_count<>1 THEN RAISE EXCEPTION 'SKILL_DESCRIPTOR_INSERT_NOT_ONE'; END IF;
  INSERT INTO public.lf_skill_selector_policy_v1
    (profile_code,skill_code,channels,required_operation,allowed_effects,selection_mode,enabled,
     applicability_contract,policy_evidence_ref,owner_decision_required,updated_at)
  VALUES(v_profile,v_skill,ARRAY['PROGRAMACION'],v_op,ARRAY['WRITE_GOVERNED'],'SEMANTIC_OPTIONAL',true,
    jsonb_build_object('evaluation','INPUT_REQUIRED_CONTRACT','only_if_applicable',false),
    'https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5075#issuecomment-7444319627',false,clock_timestamp());
  GET DIAGNOSTICS v_count=ROW_COUNT;
  IF v_count<>1 THEN RAISE EXCEPTION 'SKILL_POLICY_INSERT_NOT_ONE'; END IF;
  IF (SELECT count(*) FROM public.lf_skill_selector_policy_v1 p
      JOIN public.lf_skill_selection_registry_v1 d USING(skill_code)
      WHERE p.profile_code=v_profile AND p.skill_code=v_skill AND p.enabled
      AND NOT p.owner_decision_required AND 'PROGRAMACION'=ANY(p.channels)
      AND p.required_operation=v_op AND p.allowed_effects=ARRAY['WRITE_GOVERNED']::text[]
      AND p.selection_mode='SEMANTIC_OPTIONAL' AND d.descriptor_status='CURRENT'
      AND d.source_revision=v_revision)<>1
  THEN RAISE EXCEPTION 'SKILL_ASSOCIATION_READBACK_FAILED'; END IF;
  -- Discovery only: the existing Step40 guard must remain unchanged.
  -- Compare the complete plan with the exact added unavailable record.
  v_after:=public.lf_profile_skill_selection_prepare_context_v1(v_profile,'PROGRAMACION',NULL,'{}'::jsonb);
  IF (v_after-'unavailable_skills') IS DISTINCT FROM (v_before-'unavailable_skills')
     OR v_after->'unavailable_skills' IS DISTINCT FROM
        (v_before->'unavailable_skills')||jsonb_build_array(jsonb_build_object(
           'skill_code',v_skill,'reason','OTHER_OPERATION_OR_EFFECT_NOT_STEP40'))
  THEN RAISE EXCEPTION 'SKILL_STEP40_REGRESSION'; END IF;
  RAISE NOTICE 'SKILL_ASSOCIATION_READBACK_OK % %',v_profile,v_skill;
END $candidate$;
COMMIT;
