-- Learning only; one EKB finding. No runtime, rules, functions or token changes.
BEGIN;
DO $ekb$
DECLARE
 tr public.lf_operation_execution%ROWTYPE;
 v_code constant text := 'KNOWLEDGE-LIFECYCLE-CONTEXT-001';
 v_pattern constant text := 'KNOWLEDGE_LIFECYCLE_UNDIFFERENTIATED';
 v_cause constant text := 'No separar estabilidad epistemica, vigencia temporal y dependencia del contexto antes de reutilizar conocimiento.';
 v_prevention constant text := 'Clasificar conocimiento en fundamentos relativamente estables, conocimiento evolutivo y contexto de aplicacion; consultar fuentes existentes, evaluar autoridad, evidencia, alcance y vigencia segun dominio, riesgo y cambio material; actualizar solo lo necesario. Registrar fuente, fecha de consulta, version, condiciones de reutilizacion y disparadores de revision. No imponer caducidad universal ni confundir novedad con calidad. Recuperar conocimiento vigente antes de investigar; abstenerse si una afirmacion material sigue sin verificar.';
 v_validation constant text := 'Candidato a aprendizaje: probar reutilizacion de fundamentos sin investigacion redundante, revalidacion de datos cambiantes y contexto nuevo, rechazo de fuente obsoleta o fuera de alcance y preservacion de trazabilidad. Medir calidad y ahorro real antes de homologar; persistencia EKB no acredita enforcement ni eficacia.';
 v_evidence constant text := 'Conversacion SALY design 2026-12-14: el operador distingue fundamentos de marca de tendencias, tecnologia y contexto; solicita aprendizaje transversal y registro EKB. Metodo exploratorio v0.1 persistido y recuperado en Drive; politica de vigencia propuesta, no ensayada. No se ha medido ahorro ni recurrencia.';
 v_ref constant text := 'https://docs.google.com/document/d/1c9U5VV88PoLH1kZGcj9yX0lOp1D_pjzn-kvrxGH1mAs/edit';
BEGIN
 SELECT e.* INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_code ~ '^[0-9]{14}_lf_knowledge_lifecycle_context_ekb_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
   RAISE EXCEPTION 'EKB_TRAIN_AUTHORITY_REQUIRED';
 END IF;
 IF EXISTS(SELECT 1 FROM transversal.error_knowledge k WHERE k.codigo<>v_code AND k.patron=v_pattern) THEN
   RAISE EXCEPTION 'EKB_SEMANTIC_DUPLICATE_PATTERN:%',v_pattern;
 END IF;
 INSERT INTO transversal.error_knowledge(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
 VALUES(v_code,'KNOWLEDGE_GOVERNANCE','Gestion diferenciada de vigencia y contexto del conocimiento','Hallazgo metodologico: aplicar una politica temporal uniforme puede inducir investigacion redundante o reutilizacion de datos desactualizados. Distinguir fundamentos, conocimiento evolutivo y contexto especifico.',v_cause,v_pattern,v_prevention,v_validation,'MEDIUM',1,'KNOWLEDGE_LIFECYCLE_FINDING','ACTIVO',v_evidence,'DESIGN',ARRAY['GPT_NATIVE','CLAUDE_NATIVE'],'R2_NO_VE','PROCESS_DEPENDENT','SALY exploracion estrategica; aprendizaje transversal candidato',v_ref)
 ON CONFLICT(codigo) DO NOTHING;
 IF NOT EXISTS(SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=v_code AND k.patron=v_pattern AND k.causa_raiz=v_cause AND k.prevencion=v_prevention AND k.validacion=v_validation AND k.evidencia=v_evidence AND k.source_ref=v_ref) THEN
   RAISE EXCEPTION 'EKB_NEW_READBACK_MISMATCH:%',v_code;
 END IF;
END $ekb$;
COMMIT;
