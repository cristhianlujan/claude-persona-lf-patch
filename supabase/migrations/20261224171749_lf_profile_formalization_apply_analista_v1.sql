-- Formalización del Analista de Programación (lf_profile_formalization_apply_analista_v1). Mismo recorrido que Seguridad y Datos del 22/12/2026.
-- Revisión del mismo contexto, no independiente. Sin tablas ni validadores nuevos.
DO $formalize$
DECLARE v_train text; v_auth uuid; v_result jsonb;
BEGIN
 SELECT e.execution_id INTO STRICT v_train FROM public.lf_operation_execution e
 WHERE e.target_code ~ '^[0-9]{14}_lf_profile_formalization_apply_analista_v1$'
 AND e.status='IN_PROGRESS' AND private.lf_profile_support_train_v1(e.execution_id,'FORMALIZATION');
 SELECT ev.receipt_id INTO STRICT v_auth FROM private.lf_evidence_ledger_v1 ev
 WHERE ev.receipt_kind='PROFILE_FORMALIZATION_AUTHORIZATION' AND ev.verification_state='VERIFIED'
 AND ev.receipt_payload->>'creation_execution_id'='EXEC-SKILL-959F4DDDBC79A8AC' AND ev.subject_ref='PERFIL-PROGRAMMING-ANALYSIS-LF';
 v_result:=private.lf_profile_formalization_apply_v1('EXEC-SKILL-959F4DDDBC79A8AC','52b193c2bf83e773589a64ee95964d7aaee448404cc84bc8b9cedb8b62bbd1fa',v_auth,v_train);
 IF v_result->>'status' IS DISTINCT FROM 'FORMALIZED_CATALOG_PREVIEW_VERIFIED_TRAIN_CLOSE_PENDING'
 OR v_result#>>'{receipt,schema_version}' IS DISTINCT FROM 'LF_PROFILE_FORMALIZATION_RECEIPT_V2'
 THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_READBACK:%',v_result; END IF;
END $formalize$;

-- Nacimiento completo en la misma transacción: skills comunes, skill propia y responsabilidad. Así nunca se puede elegir sin su skill.
DO $birth$
DECLARE c constant text:='PERFIL-PROGRAMMING-ANALYSIS-LF'; v_owner constant text:='chat://owner/2026-12-24T15:33:05Z'; n integer;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.lf_skill_catalog_v1 k JOIN public.lf_skill_selection_registry_v1 d USING(skill_code) WHERE k.skill_code='PROGRAMMING_ANALYSIS_LF' AND k.status='READY' AND k.effect='READ_ONLY' AND d.descriptor_status='CURRENT') THEN RAISE EXCEPTION 'SKILL_DEL_ANALISTA_NO_LISTA'; END IF;
 INSERT INTO public.lf_skill_selector_policy_v1(profile_code,skill_code,channels,required_operation,allowed_effects,selection_mode,enabled,applicability_contract,policy_evidence_ref,owner_decision_required)
 SELECT p.profile_code,'*',p.channels,u.required_operation,u.allowed_effects,u.selection_mode,true,jsonb_set(u.applicability_contract,'{subscription,channels}',to_jsonb(p.channels)),v_owner,false
 FROM public.lf_profile_selector_policy_v1 p JOIN public.lf_skill_selector_policy_v1 u ON u.profile_code='PERFIL-PROCESS-ARCHITECT-LF' AND u.skill_code='*' AND u.required_operation='EJECUCION_PERFIL_LF' WHERE p.profile_code=c;
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SKILLS_COMUNES:%',n; END IF;
 INSERT INTO public.lf_skill_selector_policy_v1(profile_code,skill_code,channels,required_operation,allowed_effects,selection_mode,enabled,applicability_contract,policy_evidence_ref,owner_decision_required)
 SELECT p.profile_code,'PROGRAMMING_ANALYSIS_LF',p.channels,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'SEMANTIC_OPTIONAL',true,
 '{"evaluation":"PARENT_RUN_BUSINESS_EXACT","selection_businesses":["LF","SALY"],"only_if_applicable":false,"scope_evidence":"RUN_MANIFEST_ROUTER_PROFILE_HANDOFF","effect_authority":false,"native_spec_preparation":{"next_action":"PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT","request_schema":"LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1","required_input":["execution_id","entrega","runtime"],"runtime":"skills/programming_analysis/runtime/entregar.py","guide":"docs/harness/consumo/analista_ficha.md","preparation_owner":"SELECTED_NATIVE_PROFILE","generic_auto_invoke":false}}',
 v_owner,false FROM public.lf_profile_selector_policy_v1 p WHERE p.profile_code=c;
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SKILL_PROPIA:%',n; END IF;
 INSERT INTO private.lf_profile_capability_registry_v1(capability_code,profile_code,status,source_ref) VALUES('PROGRAMMING_ANALYSIS',c,'CURRENT','supabase://public.lf_activos/'||c);
END $birth$;
