-- Candidate: cognitive profile discovery across all eligible LF profiles.
-- No new route, function, role, grant, authority, skill, business or direct effect.
-- Existing channel/entry policy remains mandatory at admission; derived paths and SALY unchanged.
-- Train only. Native semantic quality is not certified by the structural fixtures below.
BEGIN;
DO $global_selection$
DECLARE
  d text;
  acl_before aclitem[];
  actor text;
  n integer;
  legacy_before jsonb;
  legacy_after jsonb;
BEGIN
  SELECT count(*),min(e.execution_id) INTO n,actor FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
    AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
    AND e.target_code ~ '^[0-9]{14}_lf_profile_selector_global_cognitive_admission_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
  IF n<>1 OR public.lf_router_downstream_authority_validate_v1(actor)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
    THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_TRAIN_REQUIRED'; END IF;
  legacy_before:=jsonb_build_array(
    public.lf_profile_selector_semantic_prepare_v2('Revisar definicion SALY','PRODUCTO',NULL,jsonb_build_object('negocio_codigo','SALY')),
    public.lf_profile_selector_semantic_prepare_v2('Legacy selection','OPERACIONES',NULL,NULL),
    public.lf_profile_selector_semantic_prepare_v2('Invalid derivation remains outside new initial scope','PROGRAMACION',jsonb_build_object('source_execution_id','TEST-NONEXISTENT'),jsonb_build_object('negocio_codigo','LF')));
  d:=pg_get_functiondef('public.lf_profile_selector_semantic_prepare_v2(text,text,jsonb,jsonb)'::regprocedure);
  IF md5(d) IS DISTINCT FROM '5db387f11a2519c57f789d7c63fa9fb5' THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_PREIMAGE_DRIFT:lf_profile_selector_semantic_prepare_v2'; END IF;
  acl_before:=(SELECT proacl FROM pg_proc WHERE oid='public.lf_profile_selector_semantic_prepare_v2(text,text,jsonb,jsonb)'::regprocedure);
  IF strpos(d,$old_0$  v_fallback text;
begin$old_0$)=0 OR (length(d)-length(replace(d,$old_0$  v_fallback text;
begin$old_0$,'')))<>length($old_0$  v_fallback text;
begin$old_0$) THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_ANCHOR_DRIFT:lf_profile_selector_semantic_prepare_v2:0'; END IF;
  d:=replace(d,$old_0$  v_fallback text;
begin$old_0$,$new_0$  v_fallback text;
  v_global_initial boolean;
  v_admitted_codes jsonb;
  v_admission_profiles jsonb;
  v_result jsonb;
begin$new_0$);
  IF strpos(d,$old_1$  v_catalog_sha:=encode(extensions.digest(convert_to(v_profiles::text,'UTF8'),'sha256'),'hex');
  return jsonb_build_object($old_1$)=0 OR (length(d)-length(replace(d,$old_1$  v_catalog_sha:=encode(extensions.digest(convert_to(v_profiles::text,'UTF8'),'sha256'),'hex');
  return jsonb_build_object($old_1$,'')))<>length($old_1$  v_catalog_sha:=encode(extensions.digest(convert_to(v_profiles::text,'UTF8'),'sha256'),'hex');
  return jsonb_build_object($old_1$) THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_ANCHOR_DRIFT:lf_profile_selector_semantic_prepare_v2:1'; END IF;
  d:=replace(d,$old_1$  v_catalog_sha:=encode(extensions.digest(convert_to(v_profiles::text,'UTF8'),'sha256'),'hex');
  return jsonb_build_object($old_1$,$new_1$  -- The channel/entry-policy query above is an admission query, never the cognitive discovery query for initial LF.
  v_admission_profiles:=v_profiles;
  v_global_initial:=coalesce(p_stage1->>'negocio_codigo'='LF',false) AND v_src IS NULL AND v_deriv IS NULL;
  IF v_global_initial THEN
    SELECT coalesce(jsonb_agg(p->>'profile_code' ORDER BY p->>'profile_code'),'[]'::jsonb)
      INTO v_admitted_codes FROM jsonb_array_elements(v_admission_profiles) p;
    -- v_all is the unfiltered, eligible CURRENT descriptor set; no entry_policy or channel predicate is applied to it.
    v_profiles:=v_all;
  END IF;
  v_catalog_sha:=encode(extensions.digest(convert_to(v_profiles::text,'UTF8'),'sha256'),'hex');
  v_result:=jsonb_build_object($new_1$);
  IF strpos(d,$old_2$    'route_authority',false,'effect_authority',false,'downstream_execution_allowed',false);
end $function$$old_2$)=0 OR (length(d)-length(replace(d,$old_2$    'route_authority',false,'effect_authority',false,'downstream_execution_allowed',false);
end $function$$old_2$,'')))<>length($old_2$    'route_authority',false,'effect_authority',false,'downstream_execution_allowed',false);
end $function$$old_2$) THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_ANCHOR_DRIFT:lf_profile_selector_semantic_prepare_v2:2'; END IF;
  d:=replace(d,$old_2$    'route_authority',false,'effect_authority',false,'downstream_execution_allowed',false);
end $function$$old_2$,$new_2$    'route_authority',false,'effect_authority',false,'downstream_execution_allowed',false);
  IF v_global_initial THEN
    v_result:=v_result || jsonb_build_object(
      'selection_scope','LF_INITIAL_ALL_ELIGIBLE','business_code','LF',
      'admission_profile_codes',v_admitted_codes,
      'channel_policy',jsonb_build_object(
        'PRODUCTO','Definir, modificar o verificar la definicion funcional canonica del producto; no programar.',
        'PROGRAMACION','Ciclo tecnico de software/plataforma, incluido mantenimiento, pruebas y despliegue; no inventar definicion funcional.',
        'OPERACIONES','Consultas y transacciones existentes del producto vigente; no cambiar software ni definiciones.'),
      'channel_policy_ref','docs/programming-agent/LF_ROUTER_CHANNEL_POLICY_CANDIDATE_V1.md',
      'semantic_rules',((v_result->'semantic_rules') - 'CANDIDATES_ALREADY_FILTERED_BY_CHANNEL_AND_ENTRY_POLICY')
        || jsonb_build_array('EVALUATE_EVERY_ELIGIBLE_PROFILE_ON_DECLARED_CAPABILITIES',
          'CHANNEL_IS_PROVISIONAL_DO_NOT_USE_IT_TO_EXCLUDE_COGNITIVE_CANDIDATES',
          'DO_NOT_USE_ADMISSION_CODES_AS_COGNITIVE_SCORE',
          'SELECTION_NEVER_GRANTS_ADMISSION',
          'ONE_EVALUATION_AND_DESCRIPTOR_EVIDENCE_FOR_EACH_PROFILE',
          'CLASSIFY_CHANNEL_FROM_LITERAL_TASK_AND_CHANNEL_POLICY_NOT_FROM_PROFILE_NAME_OR_ADMISSION_CODES',
          'SELECTED_REQUIRES_RECOMMENDED_CHANNEL_AND_REASON; ROUTER_RESEALS_STAGE1_IF_NEEDED'),
      'semantic_output_contract',(v_result->'semantic_output_contract') || jsonb_build_object(
        'candidate_evaluations',jsonb_build_array(jsonb_build_object('profile_code','candidate profile code',
          'fit','MATCH|PARTIAL|NO_MATCH','reason','non-empty string')),
        'recommended_channel','PRODUCTO|PROGRAMACION|OPERACIONES (required when SELECTED)',
        'channel_reason','non-empty task and channel-policy justification (required when SELECTED)'));
  END IF;
  RETURN v_result;
end $function$$new_2$);
  EXECUTE d;
  IF (SELECT proacl FROM pg_proc WHERE oid='public.lf_profile_selector_semantic_prepare_v2(text,text,jsonb,jsonb)'::regprocedure) IS DISTINCT FROM acl_before THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_ACL_DRIFT:lf_profile_selector_semantic_prepare_v2'; END IF;

  d:=pg_get_functiondef('public.lf_profile_selector_semantic_finalize_v1(jsonb,jsonb)'::regprocedure);
  IF md5(d) IS DISTINCT FROM '4e5e30b1935741bf52e6c6d363820856' THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_PREIMAGE_DRIFT:lf_profile_selector_semantic_finalize_v1'; END IF;
  acl_before:=(SELECT proacl FROM pg_proc WHERE oid='public.lf_profile_selector_semantic_finalize_v1(jsonb,jsonb)'::regprocedure);
  IF strpos(d,$old_0$  v_receipt:=encode($old_0$)=0 OR (length(d)-length(replace(d,$old_0$  v_receipt:=encode($old_0$,'')))<>length($old_0$  v_receipt:=encode($old_0$) THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_ANCHOR_DRIFT:lf_profile_selector_semantic_finalize_v1:0'; END IF;
  d:=replace(d,$old_0$  v_receipt:=encode($old_0$,$new_0$  IF p_request->>'selection_scope'='LF_INITIAL_ALL_ELIGIBLE' THEN
    v_result:=v_result||jsonb_build_object('candidate_evaluations',p_draft->'candidate_evaluations',
      'recommended_channel',p_draft->'recommended_channel','channel_reason',p_draft->'channel_reason');
  END IF;

  v_receipt:=encode($new_0$);
  EXECUTE d;
  IF (SELECT proacl FROM pg_proc WHERE oid='public.lf_profile_selector_semantic_finalize_v1(jsonb,jsonb)'::regprocedure) IS DISTINCT FROM acl_before THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_ACL_DRIFT:lf_profile_selector_semantic_finalize_v1'; END IF;

  d:=pg_get_functiondef('public.lf_profile_selector_semantic_validate_v1(jsonb,jsonb)'::regprocedure);
  IF md5(d) IS DISTINCT FROM '2be57e3f7147b7f2feda1a634fc08440' THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_PREIMAGE_DRIFT:lf_profile_selector_semantic_validate_v1'; END IF;
  acl_before:=(SELECT proacl FROM pg_proc WHERE oid='public.lf_profile_selector_semantic_validate_v1(jsonb,jsonb)'::regprocedure);
  IF strpos(d,$old_0$p_request->'derivation', case when nullif(p_request->>'authority_asset_type','') is null then NULL::jsonb else jsonb_build_object('alcance',jsonb_build_object('target_type',p_request->>'authority_asset_type')) end);$old_0$)=0 OR (length(d)-length(replace(d,$old_0$p_request->'derivation', case when nullif(p_request->>'authority_asset_type','') is null then NULL::jsonb else jsonb_build_object('alcance',jsonb_build_object('target_type',p_request->>'authority_asset_type')) end);$old_0$,'')))<>length($old_0$p_request->'derivation', case when nullif(p_request->>'authority_asset_type','') is null then NULL::jsonb else jsonb_build_object('alcance',jsonb_build_object('target_type',p_request->>'authority_asset_type')) end);$old_0$) THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_ANCHOR_DRIFT:lf_profile_selector_semantic_validate_v1:0'; END IF;
  d:=replace(d,$old_0$p_request->'derivation', case when nullif(p_request->>'authority_asset_type','') is null then NULL::jsonb else jsonb_build_object('alcance',jsonb_build_object('target_type',p_request->>'authority_asset_type')) end);$old_0$,$new_0$p_request->'derivation', case when p_request->>'selection_scope'='LF_INITIAL_ALL_ELIGIBLE' AND p_request->>'business_code'='LF' then jsonb_build_object('negocio_codigo','LF','alcance',jsonb_build_object('target_type',p_request->>'authority_asset_type')) when nullif(p_request->>'authority_asset_type','') is null then NULL::jsonb else jsonb_build_object('alcance',jsonb_build_object('target_type',p_request->>'authority_asset_type')) end);$new_0$);
  IF strpos(d,$old_1$     OR p_request->>'catalog_profile_count' IS DISTINCT FROM v_current->>'catalog_profile_count'
  THEN$old_1$)=0 OR (length(d)-length(replace(d,$old_1$     OR p_request->>'catalog_profile_count' IS DISTINCT FROM v_current->>'catalog_profile_count'
  THEN$old_1$,'')))<>length($old_1$     OR p_request->>'catalog_profile_count' IS DISTINCT FROM v_current->>'catalog_profile_count'
  THEN$old_1$) THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_ANCHOR_DRIFT:lf_profile_selector_semantic_validate_v1:1'; END IF;
  d:=replace(d,$old_1$     OR p_request->>'catalog_profile_count' IS DISTINCT FROM v_current->>'catalog_profile_count'
  THEN$old_1$,$new_1$     OR p_request->>'catalog_profile_count' IS DISTINCT FROM v_current->>'catalog_profile_count'
     OR p_request->>'selection_scope' IS DISTINCT FROM v_current->>'selection_scope'
     OR (v_current->>'selection_scope'='LF_INITIAL_ALL_ELIGIBLE' AND p_request IS DISTINCT FROM v_current)
  THEN$new_1$);
  IF strpos(d,$old_2$  v_expected_receipt:=encode($old_2$)=0 OR (length(d)-length(replace(d,$old_2$  v_expected_receipt:=encode($old_2$,'')))<>length($old_2$  v_expected_receipt:=encode($old_2$) THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_ANCHOR_DRIFT:lf_profile_selector_semantic_validate_v1:2'; END IF;
  d:=replace(d,$old_2$  v_expected_receipt:=encode($old_2$,$new_2$  -- Enforce complete cognitive evaluation, not just a winner. This is structural evidence, not a semantic quality certification.
  IF v_current->>'selection_scope'='LF_INITIAL_ALL_ELIGIBLE' THEN
    IF v_decision='SELECTED' AND (coalesce(p_result->>'recommended_channel','') NOT IN ('PRODUCTO','PROGRAMACION','OPERACIONES')
       OR jsonb_typeof(p_result->'channel_reason') IS DISTINCT FROM 'string'
       OR nullif(btrim(coalesce(p_result->>'channel_reason','')),'') IS NULL) THEN
      v_blocking:=v_blocking||jsonb_build_array('PROFILE_SELECTOR_CHANNEL_ASSESSMENT_REQUIRED');
    END IF;
    IF jsonb_typeof(p_result->'candidate_evaluations') IS DISTINCT FROM 'array' THEN
      v_blocking:=v_blocking||jsonb_build_array('PROFILE_SELECTOR_CANDIDATE_EVALUATIONS_REQUIRED');
    ELSE
      IF jsonb_array_length(p_result->'candidate_evaluations') <> jsonb_array_length(v_current->'candidate_profiles')
         OR EXISTS (SELECT 1 FROM jsonb_array_elements(p_result->'candidate_evaluations') e
           WHERE jsonb_typeof(e) IS DISTINCT FROM 'object'
              OR nullif(btrim(coalesce(e->>'profile_code','')),'') IS NULL
              OR coalesce(e->>'fit','') NOT IN ('MATCH','PARTIAL','NO_MATCH')
              OR jsonb_typeof(e->'reason') IS DISTINCT FROM 'string'
              OR nullif(btrim(coalesce(e->>'reason','')),'') IS NULL
              OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_current->'candidate_profiles') p WHERE p->>'profile_code'=e->>'profile_code'))
         OR EXISTS (SELECT 1 FROM jsonb_array_elements(v_current->'candidate_profiles') p
           WHERE (SELECT count(*) FROM jsonb_array_elements(p_result->'candidate_evaluations') e WHERE e->>'profile_code'=p->>'profile_code')<>1)
      THEN v_blocking:=v_blocking||jsonb_build_array('PROFILE_SELECTOR_CANDIDATE_EVALUATION_COVERAGE_INVALID'); END IF;
      IF jsonb_typeof(v_evidence) IS DISTINCT FROM 'array' THEN
        v_blocking:=v_blocking||jsonb_build_array('PROFILE_SELECTOR_CANDIDATE_EVIDENCE_REQUIRED');
      ELSIF EXISTS (SELECT 1 FROM jsonb_array_elements(v_current->'candidate_profiles') p
           WHERE NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_evidence) e WHERE e->>'profile_code'=p->>'profile_code'))
      THEN v_blocking:=v_blocking||jsonb_build_array('PROFILE_SELECTOR_CANDIDATE_EVIDENCE_REQUIRED'); END IF;
      IF (v_decision='SELECTED' AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(p_result->'candidate_evaluations') e WHERE e->>'profile_code'=v_selected AND e->>'fit'='MATCH'))
         OR (v_decision='NO_MATCH' AND EXISTS (SELECT 1 FROM jsonb_array_elements(p_result->'candidate_evaluations') e WHERE e->>'fit'='MATCH'))
         OR (v_decision='AMBIGUOUS' AND EXISTS (SELECT 1 FROM jsonb_array_elements(v_ambiguous) a WHERE NOT EXISTS (SELECT 1 FROM jsonb_array_elements(p_result->'candidate_evaluations') e WHERE e->>'profile_code'=a#>>'{}' AND e->>'fit'='MATCH')))
      THEN v_blocking:=v_blocking||jsonb_build_array('PROFILE_SELECTOR_CANDIDATE_EVALUATION_DECISION_MISMATCH'); END IF;
    END IF;
  END IF;

  v_expected_receipt:=encode($new_2$);
  EXECUTE d;
  IF (SELECT proacl FROM pg_proc WHERE oid='public.lf_profile_selector_semantic_validate_v1(jsonb,jsonb)'::regprocedure) IS DISTINCT FROM acl_before THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_ACL_DRIFT:lf_profile_selector_semantic_validate_v1'; END IF;

  d:=pg_get_functiondef('public.lf_router_profile_after_selection_v1(jsonb,jsonb)'::regprocedure);
  IF md5(d) IS DISTINCT FROM 'fd8ee08cf8be636537fc4e4749d55631' THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_PREIMAGE_DRIFT:lf_router_profile_after_selection_v1'; END IF;
  acl_before:=(SELECT proacl FROM pg_proc WHERE oid='public.lf_router_profile_after_selection_v1(jsonb,jsonb)'::regprocedure);
  IF strpos(d,$old_0$  v_profile:=p_selection_result->>'selected_profile_code';

  SELECT$old_0$)=0 OR (length(d)-length(replace(d,$old_0$  v_profile:=p_selection_result->>'selected_profile_code';

  SELECT$old_0$,'')))<>length($old_0$  v_profile:=p_selection_result->>'selected_profile_code';

  SELECT$old_0$) THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_ANCHOR_DRIFT:lf_router_profile_after_selection_v1:0'; END IF;
  d:=replace(d,$old_0$  v_profile:=p_selection_result->>'selected_profile_code';

  SELECT$old_0$,$new_0$  v_profile:=p_selection_result->>'selected_profile_code';

  -- A cognitive winner is not an admitted profile. Recompute the legacy channel/entry-policy admission set from authoritative sources.
  IF v_selection_request->>'selection_scope'='LF_INITIAL_ALL_ELIGIBLE'
     AND (p_selection_result->>'recommended_channel' IS DISTINCT FROM v_channel
       OR NOT coalesce((v_selection_request->'admission_profile_codes') ? v_profile,false))
  THEN
    RETURN v_base||jsonb_build_object('status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_SELECTION_ADMISSION_RECONCILIATION_REQUIRED',
      'paso',v_channel||'_PROFILE_SELECTION_ADMISSION_RECONCILIATION',
      'perfil_candidato',v_profile,'semantic_selection_preserved',true,
      'profile_selection_receipt_sha256',p_selection_result->>'semantic_receipt_sha256',
      'admission_profile_codes',v_selection_request->'admission_profile_codes',
      'next_action','RECONCILE_CHANNEL_AND_ENTRY_POLICY',
      'recommended_channel',p_selection_result->>'recommended_channel',
      'channel_reason',p_selection_result->>'channel_reason',
      'siguiente_paso_es','El consumidor de contexto V2 vuelve a sellar Stage 1 una sola vez si cambia el canal recomendado; verifica mismo literal, alcance, catalogo y recibo. Si el canal confirmado no admite el perfil por politica o autoridad, bloquear sin reemplazar el match ni fabricar derivaciones.',
      'effect_authority',false,'downstream_execution_allowed',false);
  END IF;

  SELECT$new_0$);
  EXECUTE d;
  IF (SELECT proacl FROM pg_proc WHERE oid='public.lf_router_profile_after_selection_v1(jsonb,jsonb)'::regprocedure) IS DISTINCT FROM acl_before THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_ACL_DRIFT:lf_router_profile_after_selection_v1'; END IF;

  d:=pg_get_functiondef('public.lf_router_pipeline_context_profile_semantic_submit_v2(text,text)'::regprocedure);
  IF md5(d) IS DISTINCT FROM 'ed882ae63da334294ea4a1bd275ff280' THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_PREIMAGE_DRIFT:lf_router_pipeline_context_profile_semantic_submit_v2'; END IF;
  acl_before:=(SELECT proacl FROM pg_proc WHERE oid='public.lf_router_pipeline_context_profile_semantic_submit_v2(text,text)'::regprocedure);
  IF strpos(d,$old_0$      v_after jsonb; v_gate jsonb; v_literal text;
      v_sha text;$old_0$)=0 OR (length(d)-length(replace(d,$old_0$      v_after jsonb; v_gate jsonb; v_literal text;
      v_sha text;$old_0$,'')))<>length($old_0$      v_after jsonb; v_gate jsonb; v_literal text;
      v_sha text;$old_0$) THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_ANCHOR_DRIFT:lf_router_pipeline_context_profile_semantic_submit_v2:0'; END IF;
  d:=replace(d,$old_0$      v_after jsonb; v_gate jsonb; v_literal text;
      v_sha text;$old_0$,$new_0$      v_after jsonb; v_gate jsonb; v_literal text;
      v_sha text;
      v_reseal jsonb; v_reprep jsonb; v_revalidation jsonb; v_revised_stage jsonb;
      v_original_stage jsonb;$new_0$);
  IF strpos(d,$old_1$      v_after:=public.lf_router_profile_after_selection_v1(v_ctx->'stage1_payload',v_sel);$old_1$)=0 OR (length(d)-length(replace(d,$old_1$      v_after:=public.lf_router_profile_after_selection_v1(v_ctx->'stage1_payload',v_sel);$old_1$,'')))<>length($old_1$      v_after:=public.lf_router_profile_after_selection_v1(v_ctx->'stage1_payload',v_sel);$old_1$) THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_ANCHOR_DRIFT:lf_router_pipeline_context_profile_semantic_submit_v2:1'; END IF;
  d:=replace(d,$old_1$      v_after:=public.lf_router_profile_after_selection_v1(v_ctx->'stage1_payload',v_sel);$old_1$,$new_1$      -- The recommendation is cognitive classification, not execution authority.
      -- Reseal exactly once through the existing Stage1 contract; no second selector call or new run.
      IF v_prep#>>'{profile_selection_request,selection_scope}'='LF_INITIAL_ALL_ELIGIBLE'
         AND v_sel->>'recommended_channel' IS DISTINCT FROM v_ctx#>>'{stage1_payload,canal_candidato}' THEN
        v_original_stage:=v_ctx->'stage1_payload';
        v_revised_stage:=v_original_stage||jsonb_build_object('canal_candidato',v_sel->>'recommended_channel',
          'razon_seleccion',v_sel->>'channel_reason');
        v_reseal:=public.lf_router_pipeline_context_stage1_submit_v2(p_context_token,v_revised_stage);
        IF v_reseal->>'status' IS DISTINCT FROM 'NEXT_TRANSITION_READY'
           OR v_reseal->>'next_step' IS DISTINCT FROM 'profile_semantic_selection'
           OR ((v_reseal->'stage1_payload')-ARRAY['canal_candidato','razon_seleccion']) IS DISTINCT FROM
              (v_original_stage-ARRAY['canal_candidato','razon_seleccion'])
           OR v_reseal#>>'{stage1_payload,canal_candidato}' IS DISTINCT FROM v_sel->>'recommended_channel'
        THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PROFILE_CHANNEL_RESEAL_INVALID',
          'semantic_result',v_sel,'effect_authority',false,'downstream_execution_allowed',false); END IF;
        v_reprep:=public.lf_router_pipeline_context_profile_semantic_prepare_v2(v_reseal->>'context_token');
        IF v_reprep->>'status' IS DISTINCT FROM 'PROFILE_SELECTION_REQUESTED'
           OR v_reprep#>>'{profile_selection_request,selection_scope}' IS DISTINCT FROM 'LF_INITIAL_ALL_ELIGIBLE'
           OR v_reprep#>'{profile_selection_request,candidate_profiles}' IS DISTINCT FROM v_prep#>'{profile_selection_request,candidate_profiles}'
           OR v_reprep#>>'{profile_selection_request,catalog_sha256}' IS DISTINCT FROM v_sel->>'catalog_sha256'
        THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PROFILE_CHANNEL_CATALOG_DRIFT',
          'semantic_result',v_sel,'effect_authority',false,'downstream_execution_allowed',false); END IF;
        v_revalidation:=public.lf_profile_selector_semantic_validate_v1(v_reprep->'profile_selection_request',v_sel);
        IF v_revalidation->>'status' IS DISTINCT FROM 'VALID' THEN
          RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PROFILE_CHANNEL_RESEAL_SELECTION_INVALID',
            'semantic_result',v_sel,'semantic_validation',v_revalidation,'effect_authority',false,'downstream_execution_allowed',false);
        END IF;
        v_raw_result:=jsonb_set(v_raw_result,'{validation}',v_revalidation,false);
        v_ctx:=convert_from(decode(substr(v_reseal->>'context_token',7),'base64'),'UTF8')::jsonb;
      END IF;
      v_after:=public.lf_router_profile_after_selection_v1(v_ctx->'stage1_payload',v_sel);$new_1$);
  IF strpos(d,$old_2$          'after_selection_result',v_after,'effect_authority',false);$old_2$)=0 OR (length(d)-length(replace(d,$old_2$          'after_selection_result',v_after,'effect_authority',false);$old_2$,'')))<>length($old_2$          'after_selection_result',v_after,'effect_authority',false);$old_2$) THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_ANCHOR_DRIFT:lf_router_pipeline_context_profile_semantic_submit_v2:2'; END IF;
  d:=replace(d,$old_2$          'after_selection_result',v_after,'effect_authority',false);$old_2$,$new_2$          'after_selection_result',v_after,'effect_authority',false,'downstream_execution_allowed',false)
          || CASE WHEN v_after->>'next_action'='RECONCILE_CHANNEL_AND_ENTRY_POLICY' THEN
            jsonb_build_object('next_action','STOP_ADMISSION_POLICY_NOT_SATISFIED',
              'semantic_result',v_sel,'semantic_validation',v_raw_result->'validation') ELSE '{}'::jsonb END;$new_2$);
  EXECUTE d;
  IF (SELECT proacl FROM pg_proc WHERE oid='public.lf_router_pipeline_context_profile_semantic_submit_v2(text,text)'::regprocedure) IS DISTINCT FROM acl_before THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_ACL_DRIFT:lf_router_pipeline_context_profile_semantic_submit_v2'; END IF;
  legacy_after:=jsonb_build_array(
    public.lf_profile_selector_semantic_prepare_v2('Revisar definicion SALY','PRODUCTO',NULL,jsonb_build_object('negocio_codigo','SALY')),
    public.lf_profile_selector_semantic_prepare_v2('Legacy selection','OPERACIONES',NULL,NULL),
    public.lf_profile_selector_semantic_prepare_v2('Invalid derivation remains outside new initial scope','PROGRAMACION',jsonb_build_object('source_execution_id','TEST-NONEXISTENT'),jsonb_build_object('negocio_codigo','LF')));
  IF legacy_before IS DISTINCT FROM legacy_after THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_LEGACY_PARITY_FAILED'; END IF;
END
$global_selection$;

DO $verify_global$
DECLARE
  literal constant text:='Ingresa por el router Actualiza el juez 18 del Profile Creator de LF';
  repair constant text:='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF';
  channel text;
  s jsonb;
  req jsonb;
  full_set jsonb;
  first_set jsonb;
  evals jsonb;
  refs jsonb;
  draft jsonb;
  finalized jsonb;
  out jsonb;
  intake jsonb;
  routed jsonb;
  prepared jsonb;
  submitted jsonb;
BEGIN
  SELECT coalesce(jsonb_agg(p ORDER BY p->>'profile_code'),'[]'::jsonb) INTO full_set
  FROM jsonb_array_elements(public.lf_profile_selector_catalog_v1()->'profiles') p
  WHERE coalesce((p->>'selection_eligible')::boolean,false) AND p->>'descriptor_status'='CURRENT'
    AND jsonb_typeof(p->'descriptor')='object' AND nullif(btrim(coalesce(p#>>'{descriptor,description}','')),'') IS NOT NULL;
  IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(full_set) p WHERE p->>'profile_code'=repair)
    THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_REPAIR_NOT_CURRENT'; END IF;
  FOREACH channel IN ARRAY ARRAY['OPERACIONES','PROGRAMACION','PRODUCTO'] LOOP
    s:=jsonb_build_object('schema_version','LF_ROUTER_STAGE1_V2','texto_original',literal,'es_operacion',true,'ambiguo',false,
      'respuesta_directa',false,'sujeto','juez 18 del Profile Creator','accion','Actualizar',
      'formas_busqueda',jsonb_build_array('actualizar juez 18 del Profile Creator'),'alternativas','[]'::jsonb,'correcciones','[]'::jsonb,
      'downstream_execution_allowed',false,'canal_candidato',channel,'negocio_codigo','LF','negocios_afectados','[]'::jsonb,
      'razon_seleccion','Fixture determinista de reconciliacion; no certifica juicio semantico',
      'alcance',jsonb_build_object('target_type','JUDGE','target_hint','juez 18','resolution_status','UNRESOLVED'));
    req:=public.lf_profile_selector_semantic_prepare_v2(literal,channel,NULL,s);
    IF req->>'selection_scope' IS DISTINCT FROM 'LF_INITIAL_ALL_ELIGIBLE'
       OR req->'candidate_profiles' IS DISTINCT FROM full_set
       OR req->>'effect_authority' IS DISTINCT FROM 'false'
       OR req->>'downstream_execution_allowed' IS DISTINCT FROM 'false'
    THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_DISCOVERY_FAILED:%',channel; END IF;
    IF first_set IS NULL THEN first_set:=req->'candidate_profiles';
    ELSIF first_set IS DISTINCT FROM req->'candidate_profiles' THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_CHANNEL_DEPENDENCE'; END IF;
    -- Deliberately synthetic selector fixture, only structural/admission regression.
    SELECT jsonb_agg(jsonb_build_object('profile_code',p->>'profile_code','fit',CASE WHEN p->>'profile_code'=repair THEN 'MATCH' ELSE 'NO_MATCH' END,'reason','Structural fixture; native assessment separately required') ORDER BY p->>'profile_code'),
      jsonb_agg(jsonb_build_object('profile_code',p->>'profile_code','kind',p#>>'{descriptor,selection_evidence,0,kind}','source_section',p#>>'{descriptor,selection_evidence,0,source_section}') ORDER BY p->>'profile_code')
      INTO evals,refs FROM jsonb_array_elements(req->'candidate_profiles') p;
    draft:=jsonb_build_object('decision','SELECTED','selected_profile_code',repair,'ambiguous_profile_codes','[]'::jsonb,
      'reason','Structural fixture: selected candidate, not cognitive proof','evidence_refs',refs,'material_ambiguities','[]'::jsonb,'candidate_evaluations',evals,
      'recommended_channel','PROGRAMACION','channel_reason','Structural fixture: maintenance of an existing technical governance judge');
    finalized:=public.lf_profile_selector_semantic_finalize_v1(req,draft);
    IF finalized->>'status' IS DISTINCT FROM 'VALID' THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_FIXTURE_INVALID:%:%',channel,finalized; END IF;
    IF public.lf_profile_selector_semantic_finalize_v1(req,draft-'recommended_channel')->>'status' IS DISTINCT FROM 'BLOCKED'
       OR public.lf_profile_selector_semantic_finalize_v1(req,draft-'channel_reason')->>'status' IS DISTINCT FROM 'BLOCKED'
       OR public.lf_profile_selector_semantic_finalize_v1(req,draft-'candidate_evaluations')->>'status' IS DISTINCT FROM 'BLOCKED'
       OR public.lf_profile_selector_semantic_finalize_v1(req,jsonb_set(draft,'{candidate_evaluations}',evals-0))->>'status' IS DISTINCT FROM 'BLOCKED'
       OR public.lf_profile_selector_semantic_finalize_v1(req,jsonb_set(draft,'{candidate_evaluations}',evals||jsonb_build_array(evals->0)))->>'status' IS DISTINCT FROM 'BLOCKED'
       OR public.lf_profile_selector_semantic_finalize_v1(req,jsonb_set(draft,'{evidence_refs}',refs-0))->>'status' IS DISTINCT FROM 'BLOCKED'
       OR public.lf_profile_selector_semantic_finalize_v1(jsonb_set(req,'{admission_profile_codes}',jsonb_build_array('UNAUTHORIZED')),draft)->>'status' IS DISTINCT FROM 'BLOCKED'
    THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_NEGATIVE_REGRESSION:%',channel; END IF;
    out:=public.lf_router_profile_after_selection_v1(s,finalized->'result');
    IF channel IN ('OPERACIONES','PRODUCTO') AND (out->>'blocking_code' IS DISTINCT FROM 'BLOCK_PROFILE_SELECTION_ADMISSION_RECONCILIATION_REQUIRED' OR out->>'next_action' IS DISTINCT FROM 'RECONCILE_CHANNEL_AND_ENTRY_POLICY')
    THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_ADMISSION_BYPASS:%',out; END IF;
    IF channel='PROGRAMACION' AND out->>'status' IS DISTINCT FROM 'READY_FOR_GATE2'
    THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_EXISTING_REPAIR_ADMISSION_REGRESSION:%',out; END IF;
    IF out->>'downstream_execution_allowed' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_UNEXPECTED_EFFECT_AUTHORITY'; END IF;
    -- Exercise the actual public context pipeline, not only internal helpers.
    intake:=public.lf_router_pipeline_context_begin_v2(literal);
    routed:=public.lf_router_pipeline_context_stage1_submit_v2(intake->>'context_token',s);
    IF routed->>'status' IS DISTINCT FROM 'NEXT_TRANSITION_READY'
       OR routed->>'next_step' IS DISTINCT FROM 'profile_semantic_selection'
       OR routed->'profile_selection_request' IS DISTINCT FROM req
    THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_PUBLIC_STAGE1_FAILED:%:%',channel,routed->>'status'; END IF;
    prepared:=public.lf_router_pipeline_context_profile_semantic_prepare_v2(routed->>'context_token');
    IF prepared->>'status' IS DISTINCT FROM 'PROFILE_SELECTION_REQUESTED'
       OR prepared->'profile_selection_request' IS DISTINCT FROM req
    THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_PUBLIC_PREPARE_FAILED:%',channel; END IF;
    submitted:=public.lf_router_pipeline_context_profile_semantic_submit_v2(routed->>'context_token',draft::text);
    IF submitted->>'effect_authority' IS DISTINCT FROM 'false'
       OR submitted->>'downstream_execution_allowed' IS DISTINCT FROM 'false'
       OR submitted#>'{semantic_result,candidate_evaluations}' IS DISTINCT FROM evals
    THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_PUBLIC_EVIDENCE_FAILED:%:%',channel,submitted->>'status'; END IF;
    IF submitted->>'status' IS DISTINCT FROM 'GATE2_DERIVED_PENDING_GOVERNED_ADMISSION'
       OR submitted#>>'{gate2_derivation,status}' IS DISTINCT FROM 'READY'
       OR submitted->>'next_action' IS DISTINCT FROM 'HANDOFF_CONTEXT_TO_SELECTED_PROFILE'
       OR submitted#>>'{stage1_payload,canal_candidato}' IS DISTINCT FROM 'PROGRAMACION'
       OR ((submitted->'stage1_payload')-ARRAY['canal_candidato','razon_seleccion']) IS DISTINCT FROM (s-ARRAY['canal_candidato','razon_seleccion'])
       OR submitted#>>'{semantic_result,semantic_receipt_sha256}' IS DISTINCT FROM finalized#>>'{result,semantic_receipt_sha256}'
    THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_PUBLIC_GATE2_FAILED:%:%',channel,submitted; END IF;
    -- The same match must still fail closed when a recommended channel cannot admit it.
    out:=public.lf_router_pipeline_context_profile_semantic_submit_v2(routed->>'context_token',
      (draft||jsonb_build_object('recommended_channel','OPERACIONES','channel_reason','Negative structural fixture, incompatible admission'))::text);
    IF out->>'blocking_code' IS DISTINCT FROM 'BLOCK_PROFILE_SELECTION_ADMISSION_RECONCILIATION_REQUIRED'
       OR out->>'next_action' IS DISTINCT FROM 'STOP_ADMISSION_POLICY_NOT_SATISFIED'
       OR out->>'effect_authority' IS DISTINCT FROM 'false'
    THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_PUBLIC_ADMISSION_BYPASS:%:%',channel,out; END IF;
    IF public.lf_router_pipeline_context_profile_semantic_submit_v2(routed->>'context_token',(draft-'candidate_evaluations')::text)->>'blocking_code'
       IS DISTINCT FROM 'BLOCK_ROUTER_PROFILE_SEMANTIC_SELECTION_INVALID'
    THEN RAISE EXCEPTION 'GLOBAL_PROFILE_SELECTION_PUBLIC_COVERAGE_BYPASS:%',channel; END IF;
  END LOOP;
END
$verify_global$;
COMMIT;
