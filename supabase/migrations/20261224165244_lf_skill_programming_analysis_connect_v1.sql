-- Da de alta PROGRAMMING_ANALYSIS_LF (v0.6) en el catálogo de skills, solo lectura, con el manejador ya publicado.
-- Nadie puede usarla todavía: la asignación al perfil llega con su formalización.
-- Vuelta atrás: borrar las dos filas de PROGRAMMING_ANALYSIS_LF.
BEGIN;
INSERT INTO public.lf_skill_catalog_v1(skill_code,description,required_operation,handler_fn,effect,input_required,status)
VALUES('PROGRAMMING_ANALYSIS_LF','Llenar con las reglas y módulos publicados la ficha con la que se programa, separar lo que cambió de lo que sigue igual y controlarla antes de entregarla.','EJECUCION_PERFIL_LF','lf_skill_h_programming_analysis_v1','READ_ONLY',ARRAY['execution_id'],'READY');
INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor,source_kind,source_ref,source_revision,descriptor_status)
VALUES('PROGRAMMING_ANALYSIS_LF',$d${"schema_version": "LF_SKILL_SELECTION_DESCRIPTOR_V1", "description": "Llenar con las reglas y módulos publicados la ficha con la que se programa, separar lo que cambió de lo que sigue igual y controlarla antes de entregarla.", "selection_evidence": [{"kind": "PURPOSE", "value": "Llenar con las reglas y módulos publicados la ficha con la que se programa, separar lo que cambió de lo que sigue igual y controlarla antes de entregarla.", "source_section": "Para qué sirve"}, {"kind": "ACTIVATION", "value": "Cuando hay que programar una pantalla o un cambio de LF o SALY. No sirve para una consulta suelta ni para escribir código.", "source_section": "Cuándo se usa"}, {"kind": "BOUNDARY", "value": "Esta skill lee, llena y comprueba; no decide. Interpretar el pedido, medir el impacto y repartir los pendientes es del perfil Analista.", "source_section": "De quién es cada cosa"}]}$d$::jsonb,'GITHUB_SKILL','github://cristhianlujan/claude-persona-lf-patch/skills/programming_analysis/SKILL.md','gitblob:6e823287bf1cd30200511827d6c372acd108544e','CURRENT');
DO $post$
BEGIN
 IF public.lf_skill_h_programming_analysis_v1('{"execution_id":"NO-EXISTE"}')->>'status' IS DISTINCT FROM 'BLOCKED'
 OR EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 p WHERE p.skill_code='PROGRAMMING_ANALYSIS_LF')
 THEN RAISE EXCEPTION 'SKILL_CONNECT_READBACK_FAILED'; END IF;
END $post$;
COMMIT;
