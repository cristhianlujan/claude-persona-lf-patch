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
    "lote_origen": "HARNESS-FRENTE-10",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CI",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6210",
    "classification": "NEW_ERROR",
    "codigo": "PROFILE-UPDATER-CASE-ADMISSION-001",
    "patron": "El actualizador informa NO_UPDATE_REQUIRED con S26 completo cuando el perfil carece de casos operativos registrados y acepta contradicciones.",
    "titulo": "Medición estructural completa sin cobertura de contradicciones y alta de casos bloqueada",
    "descripcion": "Process Architect aceptó dos controles válidos y seis mutaciones incorrectas del ejemplo PA-FIX-1. El evaluador operativo distingue los ocho veredictos esperados en una reproducción aislada sin atestación de modelo.",
    "causa_raiz": "La medición sin casos aplicables no observa el defecto. El transporte de actualización de skill exige archivo destino existente y un único cambio. El primer caso nuevo no tiene archivo predecesor.",
    "prevencion": "Separar conformidad estructural y cobertura operativa. Verificar admisión de nuevos casos y ejecuciones vinculadas antes del paso de selección. Evitar decidir NO_CHANGE ante un defecto reproducido sin cobertura.",
    "validacion": "Repetir medición sobre la misma revisión, comprobar seis incumplimientos y dos controles válidos. Requerir recibo oficial con casos admitidos antes de modificar el perfil.",
    "source_context": "Prueba local sintética, no dictamen profesional ni autorización. Padre #6206, hija #6207, inventario #6209.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50562722673",
    "evidencia": "Medición oficial 50562356234 de 20b5348e: 15/15 NO_UPDATE_REQUIRED, huella 4aa2a57b248a0a7d850fe37fb76acc34fcf1de97f4a1961deb69075383b75937 reproducida. Con ocho casos locales, OPERATIONAL_COVERAGE señala seis fallos. #6210 HTTP 409 PROFILE_SKILL_EXACT_TARGET_FILE_REQUIRED."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-10",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CI",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6192",
    "classification": "NEW_ERROR",
    "codigo": "PROFILE-POSTUPDATE-PIN-DRIFT-001",
    "patron": "Después de actualizar el perfil de procesos el descriptor está CURRENT y la selección queda inhabilitada.",
    "titulo": "El descriptor actualizado puede perder admisión aunque figure vigente",
    "descripcion": "La reconciliación tras actualizar no demuestra por sí misma que la nueva revisión esté cubierta por la formalización documental.",
    "causa_raiz": "La admisión integral contrasta la referencia completa del descriptor con la revisión formalizada. El registro actualizado apunta a otro commit incluso cuando coincide el blob de SKILL.md.",
    "prevencion": "Antes del cierre comprobar admisión integral y elegibilidad real del Router. Conservar la evidencia válida y obtener calificación y autorización de la revisión cambiada sin copiar recibos anteriores.",
    "validacion": "Comparar revisión, árbol y fuente. Exigir readback de selección y prueba de admisión en solo lectura sin activar runtime remoto.",
    "source_context": "Process Architect LF. Actualización EXEC-SKILL-3994225C17920EDD cerrada. Se detectó una condición necesaria incumplida, sin excluir otras.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6192",
    "evidencia": "Referencia b23725b2 frente a f6fb8c89, blob da235dff. Cambiaron contrato runtime, manifiesto, referencia y validador. El catálogo devuelve PROFILE_INTEGRAL_FORMALIZATION_NOT_CURRENT."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_profile_update_coverage_ekb_v1$'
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
