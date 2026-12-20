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
    "pr": "#6234",
    "classification": "NEW_ERROR",
    "codigo": "SKILL-BATCH-EXACT-TREE-REPLAY-001",
    "patron": "El evaluador devuelve UNMEASURED aunque existen recibos locales para los mismos casos.",
    "titulo": "Vincular el lote a los bytes exactos de la revisión publicada",
    "descripcion": "Un salto de línea final adicional en la copia local cambió el identificador del árbol. Los ocho recibos de #6227 no acreditaban la revisión candidata.",
    "causa_raiz": "Se calculó la identidad sobre una copia reconstruida sin comprobar su igualdad con los blobs de la revisión.",
    "prevencion": "Obtener los bytes del commit, comparar el árbol completo antes de producir evidencia y separar las ejecuciones históricas por identidad. Conservar preimágenes y ausencia de archivos nuevos para rollback.",
    "validacion": "Contrastar los hashes antes y después del Train. Repetir sobre la revisión exacta. Separar evaluación del validador y autorización del perfil.",
    "source_context": "Actualizador de skills y perfil de procesos, #6216, #6227, #6234 y #6231. Prueba de rollback aislada.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50566787078",
    "evidencia": "Readback de 16 archivos en #6216 y 8 en #6234. Rollback local 2/2 al árbol 8442b6575ba9196b7d33f538ab2d08e53d5483e9. #6229 y #6230 UNMEASURED. Candidata 6977d57b árbol 5c38f48d15ca2a5e3bde7544333e8f98b075e5b112c97df199d7eff6204a7cf3. Comparación 50566787078 de calibración 2/8 a 8/8, sin regresiones observadas. No acredita calidad profesional A/B/C/D."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_skill_batch_replay_ekb_v1$'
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
