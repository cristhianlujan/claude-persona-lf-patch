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
    "pr": "#6203",
    "classification": "NEW_ERROR",
    "codigo": "SELECTOR-ADAPTIVE-CONFIDENCE-DRIFT-001",
    "patron": "Con fiabilidad invertida sin aviso E adaptativa pierde cobertura frente a D en cuatro de veinte contextos sintéticos aunque mejora frente a E congelada.",
    "titulo": "Separar deriva silenciosa, revisión de contexto y coste de planificación del selector",
    "descripcion": "Ensayo de composición opcional sobre el registro fijado. La confianza móvil reduce el daño de una inversión oculta pero tarda en observar fallos. El coste del planificador crece al explorar futuros alternativos.",
    "causa_raiz": "Una ventana de resultados de métodos ejecutados conserva aciertos anteriores al cambio y no incluye alternativas no intentadas. El planificador exhaustivo explora combinaciones de éxitos y fallos además de conjuntos elegibles.",
    "prevencion": "Invalidar historial por revisión, contrastar con D en cambios silenciosos y retorno, medir tiempo de planificación aparte de los puntos de ejecución. Exigir evidencia independiente de vigencia y coste antes de activar.",
    "validacion": "Repetir el protocolo fijado b460fbf9 con los mismos datos por política. Inspeccionar pérdidas por contexto y probar con reserva profesional antes de promover. No tratar los parámetros del ensayo como política.",
    "source_context": "Frente 10. Simulación local, sin autoridad de ejecución. Resultados de solicitudes 21 a 60 por régimen. Reloj local Python 3.12.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/commit/39ef1f2e79eb938afad7f2b62d1def6e63fbb798",
    "evidencia": "20 contextos por 12 semillas. Inversión oculta D 6914, E 6251 y E adaptativa 6788 de 9600. Revisión anunciada D y adaptativa 6914. Planificación mediana en microsegundos D 29.224 y adaptativa 106.656 con historial, mil mediciones por estrategia. Sin promoción."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_selector_adaptive_drift_ekb_v1$'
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
