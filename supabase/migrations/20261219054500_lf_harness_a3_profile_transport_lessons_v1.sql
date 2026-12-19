-- A3: dos aprendizajes verificados; recurrencia legacy pendiente de reconciliación; datos exclusivamente.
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
    "pr": "#6148/#6149",
    "classification": "NEW_ERROR",
    "codigo": "PROFILE-CREATOR-PHASE4-TRANSPORT-PREFLIGHT-001",
    "patron": "Valid phase4_checkpoint requests rejected as missing steps by transport preflight after governed parser accepts the union variant",
    "titulo": "Alinear el preflight de transporte con los puertos existentes del Creator",
    "descripcion": "El APPEND legítimo del checkpoint fase 4 pasó el parser gobernado, pero el preflight de call_json exigía steps y detuvo el transporte antes de Edge. No fue un rechazo de las evidencias ni una decisión D06.",
    "causa_raiz": "La unión de formas del transport_preflight_fault no contemplaba el puerto phase4_checkpoint ya admitido por governed_request y Edge; el fallback para profile_native_creator_step_batch_v1 exigía steps.",
    "prevencion": "Reutilizar la comprobación exact-key del union existente para seleccionar el envelope phase4_checkpoint; mantener todas las otras ramas, ejercitar READ/APPEND y negativos mixtos y verificar checkpoint persistido antes de liberar el siguiente lote. No ampliar validación de negocio ni reiniciar ejecución.",
    "validacion": "PR #6149 merge d7c49b63, PASE R50449634113 SUCCESS, Train R50449806803 SUCCESS. Reintento de #6148 R50449896939 SUCCESS, #6150 R50449975595 y #6151 R50450037849 SUCCESS; checkpoint_seq=3, tres lotes, misma ejecución 007 y lease liberado.",
    "source_context": "Transporte OIDC Creator fase 4, preflight local del runner antes de Edge.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50448094318/job/155659730197",
    "evidencia": "PROFILE_TRANSPORT_PRECALL_INVALID:steps, #6148 R50448094318 job155659730197 línea 189. PR #6149 exacto ef967e76 publicado d7c49b63; la llamada original se reanudó sin alterar su payload ni abrir otro intento: R50449896939 SUCCESS, checkpoint 1; R50449975595 y R50450037849 SUCCESS, checkpoint_seq=3; plan 6c09a1f126b28a1e0c9d1f0c1a9fc3a7e984164166ad854a2a5b029f331bcbb0."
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
    "pr": "#6154",
    "classification": "NEW_ERROR",
    "codigo": "EKB-LEGACY-UNDERSCORE-CODE-REPLAY-001",
    "patron": "Existing legacy EKB code contains underscores and is rejected by canonical hyphen-only writer before recurrence lookup",
    "titulo": "No duplicar causas históricas al registrar recurrencias por el writer canónico",
    "descripcion": "El Train #6154 se detuvo antes de aplicar al intentar escribir una recurrencia de CI_CHANGESET_COVERAGE_INCOMPLETE. El error 23514 del writer exige código canónico aunque la fila histórica exista. La transacción completa se revirtió.",
    "causa_raiz": "lf_write_pipeline_ekb_v1 valida codigo con regexp ^[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+$ antes de consultar la fila existente; el identificador legado CI_CHANGESET_COVERAGE_INCOMPLETE contiene underscores. El lote inicial no contrastó gramática del escritor con el identificador previo.",
    "prevencion": "Antes de ensamblar un lote de recurrencias verificar gramática del writer y referencia canónica existente, sin invocarlo fuera del carrier gobernado. Aislar las lecciones compatibles; no insertar un alias duplicado ni renombrar la clave histórica sin una operación gobernada de reconciliación que preserve trazabilidad. Registrar la recurrencia CI tras resolver el identificador legado.",
    "validacion": "R50450549141 job155667460745 ERROR 23514; verificado estado BLOCKED del Train, cero filas de schema_migrations para versión 20261219054500 y frecuencia histórica 1 intacta. El lote corregido aísla la recurrencia incompatible; reconciliación legado pendiente, no se afirma resuelta.",
    "source_context": "Writer gobernado EKB y reintento data-only después de pre-apply STOP.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50450549141/job/155667460745",
    "evidencia": "R50450549141 job155667460745 línea de error exacta: pipeline EKB writer requires canonical error codigo (23514). CI_CHANGESET_COVERAGE_INCOMPLETE frecuencia 1; R50448415839 PASE falla por clasificación, #6149 corrige changeset, R50448563377/R50449634113 SUCCESS y Train R50449806803 SUCCESS. Recurrencia observada pero no escrita: normalizar por ruta gobernada preservando registro, historial y frecuencia; no duplicar ni modificar writer sin autorización."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_harness_a3_profile_transport_lessons_v1$'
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