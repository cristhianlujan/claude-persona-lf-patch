-- Sincronización y tres aprendizajes del mismo cierre.
-- Reutiliza el writer y autoridad Train de #6124. No DDL ni redefiniciones.
BEGIN;
-- lf_selector_descriptor_resync (PERFIL-PROCESS-ARCHITECT-LF)
-- Generada por gen_selector_descriptor_resync.py: cada texto de evidencia del descriptor es literal en el
-- SKILL.md de github://cristhianlujan/claude-persona-lf-patch@b23725b245556df052ac34cfd0adc65e97b48dcf/profiles/process_architect/SKILL.md (blob da235dffc6747924ba16b57767a3b29470ebd31d). Sin cambios de runtime, SKILL ni contrato.
DO $resync$
DECLARE
  n integer;
  v jsonb;
BEGIN
  SELECT count(*) INTO n FROM public.lf_profile_selection_registry_v1 WHERE profile_code='PERFIL-PROCESS-ARCHITECT-LF' AND descriptor_status='STALE_SOURCE_CHANGED';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_PRESTATE_DRIFT:PERFIL-PROCESS-ARCHITECT-LF:%', n; END IF;
  SELECT count(*) INTO n FROM public.lf_activos WHERE codigo_activo='PERFIL-PROCESS-ARCHITECT-LF' AND tipo_activo='PERFIL' AND archived_at IS NULL AND raw_payload->>'skill_sha'='da235dffc6747924ba16b57767a3b29470ebd31d' AND metadata->>'entrypoint_sha'='da235dffc6747924ba16b57767a3b29470ebd31d';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_SOURCE_SHA_MISMATCH:PERFIL-PROCESS-ARCHITECT-LF:%', n; END IF;
  v := public.lf_profile_selector_descriptor_sync_v1(
    'PERFIL-PROCESS-ARCHITECT-LF',
    '{"description": "Diseña, evalúa y evoluciona procesos empresariales LF y SALY. Mantiene coherencia entre reglas, actividades, decisiones, eventos, excepciones, responsables y evidencia a lo largo del ciclo de vida.", "schema_version": "LF_PROFILE_SELECTION_DESCRIPTOR_V1", "selection_evidence": [{"kind": "PURPOSE", "value": "Diseña, evalúa y evoluciona procesos empresariales LF y SALY. Mantiene coherencia entre reglas, actividades, decisiones, eventos, excepciones, responsables y evidencia a lo largo del ciclo de vida.", "source_section": "Purpose"}, {"kind": "ACTIVATION", "value": "Seleccionar cuando la decisión principal sea diseñar, simplificar, automatizar o cambiar un proceso funcional, sus flujos, sus reglas de decisión o sus controles de ciclo de vida.", "source_section": "Activation triggers"}, {"kind": "EXCLUSION", "value": "Derivar a Producto para definir política o prioridades, a Backend para diseñar implementación de APIs y orquestación técnica, y a Datos para modelo persistente y migraciones. La ejecución financiera, el despliegue y la promoción requieren sus propias operaciones autorizadas.", "source_section": "Do not activate when"}]}'::jsonb,
    'GITHUB_SKILL',
    'github://cristhianlujan/claude-persona-lf-patch@b23725b245556df052ac34cfd0adc65e97b48dcf/profiles/process_architect/SKILL.md',
    'da235dffc6747924ba16b57767a3b29470ebd31d',
    'SELECTOR-DESCRIPTOR-RESYNC');
  IF v->>'outcome' <> 'SYNCED' THEN RAISE EXCEPTION 'SELECTOR_RESYNC_FAILED:%', v; END IF;

  v := public.lf_profile_selector_catalog_v1();
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v->'profiles') p
    WHERE p->>'profile_code'='PERFIL-PROCESS-ARCHITECT-LF'
      AND p->>'descriptor_status'='CURRENT'
      AND p->>'descriptor_source_revision'='da235dffc6747924ba16b57767a3b29470ebd31d') THEN
    RAISE EXCEPTION 'SELECTOR_RESYNC_TARGET_NOT_CURRENT:%', 'PERFIL-PROCESS-ARCHITECT-LF';
  END IF;
END
$resync$;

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
    "pr": "#6186",
    "classification": "NEW_ERROR",
    "codigo": "PROFILE-UPDATE-PARENT-HANDOFF-001",
    "patron": "El inicio directo de una actualización no aportó el origen requerido por el control de escritura.",
    "titulo": "Abrir la actualización desde el perfil Reparador autorizado",
    "descripcion": "El inicio directo de una actualización no aportó el origen requerido por el control de escritura.",
    "causa_raiz": "El contrato de inicio directo carece del handoff exigido por lf_profile_handoff_required_guard_v1 para ACTUALIZACION_PERFIL_LF.",
    "prevencion": "Consultar las autoridades actuales. Usar el Router, el perfil autorizado y PROFILE_UPDATE_APPLY sobre el activo exacto. Comprobar que el hijo herede identidad y política antes de escribir.",
    "validacion": "#6180 R50466204194 PROFILE_HANDOFF_REQUIRED. #6181 y #6182 abrieron EXEC-SKILL-3994225C17920EDD. #6184 paso 60 acreditado.",
    "source_context": "Actualización de contrato nativo Process Architect LF, EXEC-SKILL-3994225C17920EDD.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50466204194",
    "evidencia": "#6180 R50466204194 PROFILE_HANDOFF_REQUIRED. #6181 y #6182 abrieron EXEC-SKILL-3994225C17920EDD. #6184 paso 60 acreditado."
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
    "pr": "#6186",
    "classification": "NEW_ERROR",
    "codigo": "PROFILE-VALIDATOR-NATIVE-TRANSPORT-001",
    "patron": "La prueba del paquete fue correcta antes del cambio, pero el consumidor nativo no podía utilizar su resultado.",
    "titulo": "Probar el esquema, la interfaz del validador y las referencias con el consumidor nativo",
    "descripcion": "La prueba del paquete fue correcta antes del cambio, pero el consumidor nativo no podía utilizar su resultado.",
    "causa_raiz": "La ruta nativa exige un booleano valid y errors; el validador del paquete exponía status y errors. Las referencias externas no se resuelven desde el RAW.",
    "prevencion": "Ejecutar el consumidor canónico con dos salidas y un negativo, verificar fuentes versionadas sin autorizar referencias aportadas por el modelo. Medir el perfil antes y después de publicar el contrato.",
    "validacion": "#6186 85c712b4. Medición R50466471400 3/15. Comparación oficial R50466885221 15/15 PASS. Dos dictámenes en el consumidor local y rechazo del ejemplo inválido.",
    "source_context": "Actualización de contrato nativo Process Architect LF, EXEC-SKILL-3994225C17920EDD.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50466885221",
    "evidencia": "#6186 85c712b4. Medición R50466471400 3/15. Comparación oficial R50466885221 15/15 PASS. Dos dictámenes en el consumidor local y rechazo del ejemplo inválido."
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
    "pr": "#6186",
    "classification": "NEW_ERROR",
    "codigo": "PROFILE-UPDATE-RESYNC-BEFORE-CLOSE-001",
    "patron": "El paso 115 puede dejar STALE_SOURCE_CHANGED incluso con SKILL.md idéntico.",
    "titulo": "Sincronizar el descriptor tras el paso 115 antes de cerrar o reanudar",
    "descripcion": "El perfil publicado perdió temporalmente la admisión en el selector. Las dos continuaciones devolvieron SKILL_PROFILE_AUTHORITY_INVALID.",
    "causa_raiz": "El paso 115 exige reconfirmar el descriptor del selector para la revisión publicada aunque el blob de entrada no varíe.",
    "prevencion": "Comprobar el estado tras 115. Si está obsoleto, usar gen_selector_descriptor_resync.py contra main, verificar literales y blob, publicar por Train y comprobar CURRENT antes de 120 y 130. Reanudar las mismas ejecuciones.",
    "validacion": "R50467186516 PROFILE_UPDATE_DESCRIPTOR_RESYNC_REQUIRED, R50467173146 y R50467215056 SOURCE_BIND 409. Blob da235dffc6747924ba16b57767a3b29470ebd31d.",
    "source_context": "Actualización de contrato nativo Process Architect LF, EXEC-SKILL-3994225C17920EDD.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50467186516",
    "evidencia": "Paso 115 acreditado en EXEC-SKILL-3994225C17920EDD. Catálogo STALE_SOURCE_CHANGED tras #6186."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_selector_descriptor_resync_process_architect_v1$'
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
