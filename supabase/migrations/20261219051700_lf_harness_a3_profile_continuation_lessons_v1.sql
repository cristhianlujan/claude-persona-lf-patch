-- A3: un aprendizaje nuevo y una recurrencia verificada; datos exclusivamente.
-- Reutiliza el writer y autoridad Train de #6124. No DDL ni redefiniciones.
BEGIN;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text; class0 text; freq0 integer;
 records jsonb := $lessons$[
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-A3-PERFIL-PROCESOS",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CI",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6139",
    "classification": "NEW_ERROR",
    "codigo": "PROFILE-CREATOR-INCOMPLETE-ATTEMPT-RESERVATION-001",
    "patron": "Prior incomplete Creator execution reservation with target path already present but no official profile registration",
    "titulo": "Distinguir intento de creación y perfil registrado; utilizar sucesión gobernada",
    "descripcion": "La ejecución previa 006 conservaba 26 pasos limpios y una reserva activa; existía material fuente en main, pero no un registro oficial del perfil de procesos. Abrir una segunda creación ordinaria habría chocado con los requisitos de ausencia y reserva del opener; no se lo invocó.",
    "causa_raiz": "La existencia de fuente y una reserva del intento incompleto no acreditan registro del activo; tratar el candidato histórico como perfil materializado o abrir un intento paralelo ignora el lifecycle de creación.",
    "prevencion": "Reconciliar el catálogo y el destino; si el intento no produjo efectos y cumple el contrato, usar LF_SKILL_OPEN_SUCCESSOR_EXECUTION con padre exacto, superseder el intento anterior sin reabrir su ledger y efectuar nuevos juicios. Reutilizar el árbol exacto sin transferir PASS ni habilitar efectos.",
    "validacion": "Issue #6139, R50447062104 SUCCESS, evento 23096: 006 SUPERSEDED, 007 autorizado PREWRITE_EVIDENCE_ONLY, árbol aaccaf76aa7ec80611011df41c8001f4e69a93fc. No se declaró perfil creado.",
    "source_context": "Readback de catálogo, reserva y sucesión exacta en creación de perfil de procesos.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50447062104",
    "evidencia": "EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-006 conserva 26 pasos; sucesor -007, RUN-4192537D86F86BCDC015, evento 23096, parent EXEC-PROFILE-GATE2-7017AB5FD8F956B2634738A3; sin efecto ni autoridad de escritura."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-A3-PERFIL-PROCESOS",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CI",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6144/#6145",
    "classification": "RECURRENCE",
    "codigo": "NATIVE-DISPATCH-CONTRACT-PREFLIGHT-001",
    "source_context": "Límite de transporte del parser Creator exacto, sin reiniciar ejecución.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50447634356/job/155658264358",
    "evidencia": "#6144 R50447634356 job155658264358: CREATOR_STEP_BATCH_INVALID línea 492; lote cinco pasos JSON 55333 caracteres excede 52000; parser limita además cada payload a 44000 y cada lote a siete pasos. #6145 R50447795650: reenvío solo step 200 sin recortar evidencia, readback evals_depth_validation STEP_CLEAN_PASS en misma ejecución -007. No confundir exit75 de checkpoint posterior con fallo del paso; validar cursor y tamaño antes de siguiente lote."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_harness_a3_profile_continuation_lessons_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;
 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo' LOOP
  code0:=item->>'codigo'; class0:=item->>'classification';
  PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
  IF EXISTS (SELECT 1 FROM public.lf_eventos ev WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0 AND ev.payload->>'source_ref'=item->>'source_ref') THEN
   IF (SELECT count(*) FROM public.lf_eventos ev WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0 AND ev.payload->>'source_ref'=item->>'source_ref' AND ev.payload->>'classification'=class0 AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1' AND ev.payload->>'acceptance_declared'='false')<>1
   OR NOT EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0 AND strpos(k.evidencia,item->>'evidencia')>0)
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0 USING HINT='Reconcile the original occurrence and event before retry.'; END IF;
   CONTINUE;
  END IF;
  SELECT frecuencia INTO freq0 FROM public.lf_error_knowledge WHERE codigo=code0;
  IF (class0='NEW_ERROR' AND (freq0 IS NOT NULL OR EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo<>code0 AND (k.patron=item->>'patron' OR k.causa_raiz=item->>'causa_raiz'))))
   OR (class0='RECURRENCE' AND freq0 IS NULL)
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_CAUSE_CONFLICT:%',code0 USING HINT='Reconcile the existing cause or recurrence before recording.'; END IF;
  receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item-'classification',tr);
  IF receipt->>'classification' IS DISTINCT FROM class0 OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0
    OR receipt#>>'{readback,source_ref}' IS DISTINCT FROM item->>'source_ref' OR receipt->>'event_id' IS NULL
    OR (receipt->>'frequency_after')::integer IS DISTINCT FROM coalesce(freq0,0)+1
    THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_WRITER_REJECTED:%',code0 USING HINT='Verify writer receipt and event.'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0 AND k.source_ref=item->>'source_ref' AND upper(k.estado) IN ('ACTIVO','ACTIVE') AND k.frecuencia=coalesce(freq0,0)+1 AND strpos(k.evidencia,item->>'evidencia')>0)
    OR (SELECT count(*) FROM public.lf_eventos ev WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0 AND ev.payload->>'source_ref'=item->>'source_ref' AND ev.payload->>'classification'=class0 AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1' AND ev.payload->>'acceptance_declared'='false')<>1
    THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0 USING HINT='Compare observed evidence, writer event and frequency.'; END IF;
 END LOOP;
END $learning$;
COMMIT;