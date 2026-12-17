-- Learning-only. Confirmed Router test-authoring omission #5760, corrected input #5761.
-- No change to runtime, Router, operation contract, or historical executions.
BEGIN;
DO $ekb$
DECLARE code constant text:='LF-ROUTER-SEMANTIC-ALL-ELIGIBLE-PREFLIGHT-001'; tr public.lf_operation_execution%ROWTYPE;
BEGIN
 SELECT e.* INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_native_test_preflight_ekb_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'EKB_TRAIN_AUTHORITY_REQUIRED'; END IF;
 INSERT INTO transversal.error_knowledge
 (codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,pr,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
 VALUES(code,'TESTING','Prueba nativa usa selección semántica incompleta del catálogo vigente',
 'El run 48714678886 de #5760 fue rechazado por Gate2 antes de reservar ejecución. Replay de Router en solo lectura confirmó PROFILE_SELECTOR_CHANNEL_ASSESSMENT_REQUIRED y PROFILE_SELECTOR_CANDIDATE_EVALUATIONS_REQUIRED.',
 'La entrada de prueba fue redactada con un esquema parcial del selector, sin preparar primero el catálogo vigente de LF_INITIAL_ALL_ELIGIBLE ni evaluar cada candidato. No fue defecto del transporte ni del Harness.',
 'PROFILE_PHRASE_GATE2_NOT_VALID con evaluación semántica incompleta bajo LF_INITIAL_ALL_ELIGIBLE',
 'Antes de despachar prueba nativa, ejecutar el prepare oficial del Router y leer los descriptores del catálogo exacto; realizar evaluación cognitiva de todos los candidatos con evidencia y canal recomendado; someter la entrada al validador y comprobar Gate2 READY en solo lectura. No fijar cantidad de candidatos ni cambiar el Router para pasar pruebas.',
 'Reproducción del rechazo #5760 y corrección de la entrada #5761: nueve candidatos vigentes evaluados, semantic VALID, Gate2 READY en replay oficial; el run 48715498766 alcanzó el productor de ejecución y fue bloqueado posteriormente por un defecto distinto. No implica admisión Harness aprobada.',
 'MEDIUM',1,'I05C3-B3c','5761','ACTIVO',
 'https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/48714678886/job/149746170928 ; https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5687#issuecomment-7610132198',
 'DESIGN',ARRAY['GPT_NATIVE','CLAUDE_NATIVE','PROGRAMADOR'],'R2_NO_VE','PROCESS_DEPENDENT',
 'Adaptive Harness: entrada de prueba nativa a Router ACT-0001',
 'https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5761')
 ON CONFLICT(codigo) DO NOTHING;
 IF NOT EXISTS(SELECT FROM public.lf_error_knowledge e WHERE e.codigo=code AND e.validacion LIKE '%semantic VALID%' AND e.prevencion LIKE '%catálogo exacto%')
 THEN RAISE EXCEPTION 'EKB_READBACK_MISSING_OR_CONFLICTING'; END IF;
END $ekb$;
COMMIT;
