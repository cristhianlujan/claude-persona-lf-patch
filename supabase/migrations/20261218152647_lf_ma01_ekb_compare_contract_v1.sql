-- MA01 R4/R5: observaciones locales; sin certificar reparacion.
BEGIN;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text;
 records jsonb := $ma01json$[
  {
    "categoria": "TRANSPORT",
    "severidad": "High",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50264333876/job/155030494757",
    "lote_origen": "MA01",
    "pr": "#6085",
    "codigo": "NATIVE-ANCESTRY-INCOMPLETE-001",
    "patron": "COMPARE_OBJECT_MISSING_CHECKPOINT",
    "titulo": "Objeto compare incompleto sin checkpoint",
    "descripcion": "La respuesta JSON válida con solo status=ahead salió del bloque de recuperación. El rechazo de ascendencia posterior no guardó checkpoint.",
    "causa_raiz": "La validación de campos obligatorios quedó repartida dentro y fuera del bloque protegido. Distinto de un fallo al decodificar JSON.",
    "prevencion": "Validar conjuntamente la estructura consumida antes de interpretar el linaje. Conservar operación, identidad y plazo al rechazar respuestas parciales.",
    "validacion": "missing: RuntimeError ARTIFACT_CARRIER_SCOPE_UNATTESTED, checkpoints vacíos. Probar omisiones de campos antes y después de un HTTP 500.",
    "detectability": "LOUD_EARLY",
    "source_context": "MA01-antes.json. Ensayo local 9020b875, runner blob 89fa898285582e49270f4c1499ff7ddafb6d4225. URL de contexto del incidente original, no de la prueba local.",
    "evidencia": "MA01-antes.json SHA256 b26aa1e30e9ab6ce3b2df55ed9c65950e5d16cbad2d4a9c3e5de14ec1d6aeb91. missing: RuntimeError ARTIFACT_CARRIER_SCOPE_UNATTESTED, checkpoints vacíos. Probar omisiones de campos antes y después de un HTTP 500. Sin certificación operativa."
  },
  {
    "categoria": "TRANSPORT",
    "severidad": "High",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50264333876/job/155030494757",
    "lote_origen": "MA01",
    "pr": "#6085",
    "codigo": "NATIVE-ANCESTRY-NONINTEGER-001",
    "patron": "COMPARE_BEHIND_BY_NONINTEGER",
    "titulo": "Distancia no entera aceptada en compare",
    "descripcion": "Con status=ahead y base correcta, false y 0.0 en behind_by alcanzaron la búsqueda de archivo. No acredita admisión.",
    "causa_raiz": "La igualdad Python con cero admite booleanos y flotantes para la distancia de ascendencia.",
    "prevencion": "Exigir entero exacto no negativo antes de comparar la distancia con cero y verificar coherencia de estado y base.",
    "validacion": "boolean y float: REACHED_ARCHIVE_LOOKUP. Rechazar false, 0.0, negativos y nulos, aceptar entero cero con linaje válido.",
    "detectability": "LOUD_EARLY",
    "source_context": "MA01-antes.json. Ensayo local 9020b875, runner blob 89fa898285582e49270f4c1499ff7ddafb6d4225. URL de contexto del incidente original, no de la prueba local.",
    "evidencia": "MA01-antes.json SHA256 b26aa1e30e9ab6ce3b2df55ed9c65950e5d16cbad2d4a9c3e5de14ec1d6aeb91. boolean y float: REACHED_ARCHIVE_LOOKUP. Rechazar false, 0.0, negativos y nulos, aceptar entero cero con linaje válido. Sin certificación operativa."
  }
]$ma01json$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_ma01_ekb_compare_contract_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;

 -- Deterministic preflight before any write: complete packet and unique codes/patterns.
 IF jsonb_array_length(records)<>2 OR
   (SELECT count(DISTINCT r->>'codigo') FROM jsonb_array_elements(records) r)<>2 OR
   (SELECT count(DISTINCT r->>'patron') FROM jsonb_array_elements(records) r)<>2
 THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_PROOF_REQUIRED' USING HINT='Reconcile the two audit findings with the original packet.'; END IF;

 -- Lock in deterministic order and check all duplicate/conflict candidates before recording.
 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   code0:=item->>'codigo';
   PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
   IF EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo<>code0
       AND (k.patron=item->>'patron' OR k.causa_raiz=item->>'causa_raiz'))
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_DUPLICATE:%',code0 USING HINT='Reconcile the existing cause and pattern before retrying.'; END IF;
   IF EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0
     AND (k.patron IS DISTINCT FROM item->>'patron' OR k.causa_raiz IS DISTINCT FROM item->>'causa_raiz'
       OR k.prevencion IS DISTINCT FROM item->>'prevencion' OR k.validacion IS DISTINCT FROM item->>'validacion'
       OR strpos(coalesce(k.evidencia,''),item->>'evidencia')=0))
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_CAUSE_CONFLICT:%',code0 USING HINT='Reconcile the exact recorded occurrence before retrying.'; END IF;
 END LOOP;

 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   code0:=item->>'codigo';
   -- Exact replay is not a new occurrence: do not increment frequency.
   IF NOT EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0) THEN
     receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item,tr);
     IF receipt->>'classification' IS DISTINCT FROM 'NEW_ERROR'
        OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0
        OR receipt#>>'{readback,source_ref}' IS DISTINCT FROM item->>'source_ref'
        OR receipt->>'event_id' IS NULL
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_WRITER_REJECTED:%',code0 USING HINT='Verify writer receipt and event.'; END IF;
   END IF;
   IF (SELECT count(*) FROM public.lf_error_knowledge k WHERE k.codigo=code0 AND k.patron=item->>'patron'
       AND k.causa_raiz=item->>'causa_raiz' AND k.prevencion=item->>'prevencion'
       AND k.validacion=item->>'validacion' AND k.root_cause_family=item->>'root_cause_family'
       AND k.source_ref=item->>'source_ref' AND upper(k.estado) IN ('ACTIVO','ACTIVE')
       AND strpos(k.evidencia,item->>'evidencia')>0)<>1
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0 USING HINT='Compare original evidence, cause and prevention.'; END IF;
   IF (SELECT count(*) FROM public.lf_eventos ev
     WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0
       AND ev.payload->>'classification'='NEW_ERROR'
       AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
       AND ev.payload->>'source_ref'=item->>'source_ref'
       AND ev.payload->>'acceptance_declared'='false')<>1
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0 USING HINT='Verify exactly one writer NEW_ERROR event for the observed source.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
