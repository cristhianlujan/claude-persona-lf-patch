-- Tres aprendizajes del perfil de procesos, solo datos.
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
    "pr": "#6172",
    "classification": "NEW_ERROR",
    "codigo": "PROFILE-NATIVE-LEDGER-CONTINUATION-001",
    "patron": "El estado IN_PROGRESS con checkpoint_seq=0 ocultaba siete pasos acreditados de once.",
    "titulo": "Distinguir avance del perfil y contador de checkpoints",
    "descripcion": "El estado IN_PROGRESS con checkpoint_seq=0 ocultaba siete pasos acreditados de once.",
    "causa_raiz": "El puente entrega NATIVE_MODEL_INPUT_READY al chat y termina el job con código 1 sin actualizar el contador de checkpoints del Creator.",
    "prevencion": "Consultar lf_operation_execution_steps y la última fase efectiva del job. Reanudar con profile_output en el mismo execution_id, sin relanzar el inicio.",
    "validacion": "R50464680493, pasos 0,10,20,30,40,45,47 STEP_PASS_WITH_EVIDENCE. #6177 alcanzó precheck 50.",
    "source_context": "Prueba READ_ONLY Process Architect LF tras #6172, ejecución GPT Native.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50464680493",
    "evidencia": "R50464680493, pasos 0,10,20,30,40,45,47 STEP_PASS_WITH_EVIDENCE. #6177 alcanzó precheck 50."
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
    "pr": "#6172",
    "classification": "NEW_ERROR",
    "codigo": "PROFILE-SKILL-SCREEN-SCOPE-001",
    "patron": "Con alcance MODULE solo se seleccionó LF_PROCESS_FLOW_MAP aunque ambas políticas estaban habilitadas.",
    "titulo": "Vincular la pantalla al probar mapa y reglas juntos",
    "descripcion": "Con alcance MODULE solo se seleccionó LF_PROCESS_FLOW_MAP aunque ambas políticas estaban habilitadas.",
    "causa_raiz": "SCREEN_RULES_SNAPSHOT exige pantalla_codigo y el selector de pantalla solo aplica a PANTALLA.",
    "prevencion": "En pruebas de ambas capacidades identificar la pantalla real, resolver el catálogo y enviar decisión de pantalla y selección con revisiones vigentes antes del paso 40. Verificar las dos invocaciones.",
    "validacion": "B2B-CARGA-002 en #6175 y #6176. RUN-1CD1B2A5E74E1721CF4B y RUN-1954376AE806B5059A8D COMPLETED, 16 transiciones y 43 reglas.",
    "source_context": "Prueba READ_ONLY Process Architect LF tras #6172, ejecución GPT Native.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50465314354",
    "evidencia": "B2B-CARGA-002 en #6175 y #6176. RUN-1CD1B2A5E74E1721CF4B y RUN-1954376AE806B5059A8D COMPLETED, 16 transiciones y 43 reglas."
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
    "pr": "#6172",
    "classification": "NEW_ERROR",
    "codigo": "PROFILE-NATIVE-RUNTIME-BINDING-GAP-001",
    "patron": "El perfil CURRENT tiene esquema y validador de paquete, pero no puede registrar el dictamen nativo.",
    "titulo": "Verificar el enlace del validador antes de declarar operativo un perfil",
    "descripcion": "El perfil CURRENT tiene esquema y validador de paquete, pero no puede registrar el dictamen nativo.",
    "causa_raiz": "El paquete publicado por #6160 carece de profiles/process_architect/contracts/runtime_binding.json exigido por run_bound_validator en el paso 50.",
    "prevencion": "Comprobar en la revisión efectiva que el esquema y validador están vinculados y que su interfaz admite evidencia real. Reanudar ambas ejecuciones tras la corrección autorizada. No omitir el validador.",
    "validacion": "R50465338901 #6177 STEP50_EFFECT_PRECHECK_OR_BOUND_VALIDATOR PROFILE_RUNTIME_BINDING_REQUIRED. Sin cierre de perfil. Reproducido en #6178 R50465422835 con dos skills.",
    "source_context": "Prueba READ_ONLY Process Architect LF tras #6172, ejecución GPT Native.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50465338901",
    "evidencia": "R50465338901 #6177 STEP50_EFFECT_PRECHECK_OR_BOUND_VALIDATOR PROFILE_RUNTIME_BINDING_REQUIRED. Sin cierre de perfil. Reproducido en #6178 R50465422835 con dos skills."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_harness_process_native_lessons_v1$'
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
