-- Conecta VISUAL_DIRECTION a UI Architect, solo lectura, LF y SALY, por el mismo camino de SECURITY_ACCESS_REVIEW.
-- La entrega la comprueba la sesión nativa con runtime/revisar.py; PostgreSQL no ejecuta Python.
-- Además deja de ofrecer a UI la prueba de transporte SALY_APP_VISUAL_PROBE, que ocupaba uno de sus dos lugares. No la borra.
-- Vuelta atrás: enabled=false en la fila de VISUAL_DIRECTION y enabled=true en la de la prueba.
BEGIN;
CREATE FUNCTION public.lf_skill_h_visual_direction_v1(p_input jsonb) RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog','public','private'
AS $h$ SELECT private.lf_skill_native_review_accept_v1('VISUAL_DIRECTION','045782a1b2239871d9ca6afa17203ff65fd67cfb',p_input) $h$;
REVOKE ALL ON FUNCTION public.lf_skill_h_visual_direction_v1(jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_skill_h_visual_direction_v1(jsonb) TO service_role;
INSERT INTO public.lf_skill_catalog_v1(skill_code,description,required_operation,handler_fn,effect,input_required,status)
VALUES('VISUAL_DIRECTION',$q$Diseñar o rediseñar una pantalla de LF o SALY con criterio propio: abrir direcciones realmente distintas, proponer mejoras que nadie pidió, elegir con motivos y corregir lo flojo antes de entregar.$q$,'EJECUCION_PERFIL_LF','lf_skill_h_visual_direction_v1','READ_ONLY',ARRAY['execution_id','request','result','runtime'],'READY');
INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor,source_kind,source_ref,source_revision,descriptor_status)
VALUES('VISUAL_DIRECTION',$d${"schema_version": "LF_SKILL_SELECTION_DESCRIPTOR_V1", "description": "Diseñar o rediseñar una pantalla de LF o SALY con criterio propio: abrir direcciones realmente distintas, proponer mejoras que nadie pidió, elegir con motivos y corregir lo flojo antes de entregar.", "selection_evidence": [{"kind": "PURPOSE", "value": "Diseñar o rediseñar una pantalla de LF o SALY con criterio propio: abrir direcciones realmente distintas, proponer mejoras que nadie pidió, elegir con motivos y corregir lo flojo antes de entregar.", "source_section": "Para qué sirve"}, {"kind": "ACTIVATION", "value": "Cuando el pedido es crear o rediseñar una pantalla, o pide propuestas o alternativas de diseño web o app. No sirve para corregir un defecto puntual, decidir un solo atributo, revisar textos ni hacer una pieza publicitaria.", "source_section": "Cuándo se usa"}, {"kind": "BOUNDARY", "value": "Decide presentación: jerarquía, composición, estados y tono visual. No decide recorrido, alcance, precios, permisos, textos legales ni datos: eso se propone o se devuelve a quien lo define. Una propuesta nunca se presenta como regla ni se cuela en el diseño como si la hubieran pedido.", "source_section": "Límites"}]}$d$::jsonb,'GITHUB_SKILL','github://cristhianlujan/claude-persona-lf-patch/skills/visual_direction/SKILL.md','gitblob:a8ad9e725f577ddaaa3b8252a8e44e44e9d1d03d','CURRENT');
INSERT INTO public.lf_skill_selector_policy_v1(profile_code,skill_code,channels,required_operation,allowed_effects,selection_mode,enabled,applicability_contract,policy_evidence_ref,owner_decision_required)
SELECT p.profile_code,'VISUAL_DIRECTION',p.channels,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'SEMANTIC_OPTIONAL',true,$a${"evaluation": "PARENT_RUN_BUSINESS_EXACT", "selection_businesses": ["LF", "SALY"], "only_if_applicable": false, "scope_evidence": "RUN_MANIFEST_ROUTER_PROFILE_HANDOFF", "effect_authority": false, "native_spec_preparation": {"next_action": "PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT", "request_schema": "LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1", "required_input": ["execution_id", "request", "result", "runtime"], "runtime": "skills/visual_direction/runtime/revisar.py", "preparation_owner": "SELECTED_NATIVE_PROFILE", "generic_auto_invoke": false}}$a$::jsonb,'owner://lf/2026-12-24/1717/direccion-visual',false
FROM public.lf_profile_selector_policy_v1 p WHERE p.profile_code='PERFIL-UI-ARCHITECT';
UPDATE public.lf_skill_selector_policy_v1 SET enabled=false,updated_at=now() WHERE profile_code='PERFIL-UI-ARCHITECT' AND skill_code='SALY_APP_VISUAL_PROBE';
DO $post$
BEGIN
 IF public.lf_skill_h_visual_direction_v1('{"execution_id":"NO-EXISTE"}')->>'status' IS DISTINCT FROM 'BLOCKED'
 OR (SELECT count(*) FROM public.lf_skill_selector_policy_v1 p WHERE p.profile_code='PERFIL-UI-ARCHITECT' AND p.skill_code='VISUAL_DIRECTION' AND p.enabled)<>1
 OR EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 p WHERE p.profile_code='PERFIL-UI-ARCHITECT' AND p.skill_code='SALY_APP_VISUAL_PROBE' AND p.enabled)
 THEN RAISE EXCEPTION 'VISUAL_DIRECTION_CONNECT_READBACK_FAILED'; END IF;
END $post$;
COMMIT;
