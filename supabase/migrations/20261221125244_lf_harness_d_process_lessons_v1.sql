-- D1/D2. Solo datos, por el escritor del Train. Precedentes #6108 y #6124.
BEGIN;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text; expected text;
 records jsonb := $lessons$[
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-D1",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "DOCUMENTACION",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6127",
    "codigo": "HARNESS-D07-ESTADO-DOCUMENTAL-001",
    "patron": "HARNESS_D07_PUBLICACION_POSTERIOR_A_GUIA",
    "titulo": "La guía de D07 conservaba un bloqueo anterior a su publicación",
    "descripcion": "El encabezado de d07_reparacion y la fila D07c podían inducir a reabrir trabajo ya integrado.",
    "causa_raiz": "El texto del candidato quedó desfasado respecto al merge de #6058 y la dependencia publicada de P4.",
    "prevencion": "Conciliar el estado con el merge, el plan y el recibo del consumidor. Separar publicación de calificación operativa.",
    "validacion": "D1 #6127, discrepancia D07c.3 y PASE 50435431701.",
    "source_context": "Consolidación de reglas D1",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6127",
    "evidencia": "D1 32102a04 documenta la publicación #6058 como dependencia de #6066 sin reabrir D07."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-D2",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6128",
    "codigo": "HARNESS-UPLOAD-BATCH-VALIDANDO-001",
    "patron": "UPLOAD_BATCH_VALIDANDO_SOLO_SALIDA_EXITOSA",
    "titulo": "El catálogo candidato de carga solo contemplaba éxito desde VALIDANDO",
    "descripcion": "UPLOAD_BATCH en lf_ops.estados_transiciones tenía TR_LOAD_VALIDATE_OK como única salida de B2B_LOAD_VALIDANDO. Hallazgo de diseño, sin incidente productivo acreditado.",
    "causa_raiz": "El flujo candidato no representaba el fallo de validación ni el agotamiento del plazo.",
    "prevencion": "Fijar el inicio por intento, programar reconsulta acotada, devolver a corrección al fallar o vencer y revalidar la recarga. Enlazar M4C-C03 por evidencia de lf_ops sin duplicar la regla en plataforma.",
    "validacion": "#6128 R50436965442, PG17 10 de 10 y ausencia de publicación. La calificación global de ese run falló por el pin de transporte.",
    "source_context": "Proceso B2B del Frente A, contrato en sombra D2",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7859731199",
    "evidencia": "La versión 1 proyecta TR_LOAD_VALIDATE_FAIL a B2B_LOAD_DEVUELTO_CORRECCION. No acredita escritura de lotes ni aprobación de las reglas."
  },
  {
    "codigo": "NATIVE-REVIEWED-TRANSPORT-SUCCESSOR-PIN-MISMATCH-001",
    "pr": "#6128",
    "lote_origen": "HARNESS-FRENTE-D2",
    "source_context": "PASE recuperación en preadmisión, D2",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50436965442",
    "evidencia": "D2 #6128, R50436965442 job 155623816183. test_tracking_subprocess_pre_admission rechazó la revisión tras retirar SALY P5. Fuente 7ff5b29c y líneas verificadas 2174/2219 tras aplicar el parche sin fuzz. Conservar los pares históricos y rechazar cruces. Corrección a76cb246."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_harness_d_process_lessons_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   code0:=item->>'codigo';
   expected:=CASE WHEN code0='NATIVE-REVIEWED-TRANSPORT-SUCCESSOR-PIN-MISMATCH-001'
                  THEN 'RECURRENCE' ELSE 'NEW_ERROR' END;
   PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
   -- El evento de la misma fuente prueba entrega previa, aun si otra
   -- recurrencia actualizó posteriormente source_ref en la ficha.
   IF NOT EXISTS (SELECT 1 FROM public.lf_eventos ev
     WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0
       AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
       AND ev.payload->>'source_ref'=item->>'source_ref') THEN
     receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item,tr);
     IF receipt->>'classification' IS DISTINCT FROM expected
        OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0
        OR receipt#>>'{readback,source_ref}' IS DISTINCT FROM item->>'source_ref'
        OR receipt->>'event_id' IS NULL
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_WRITER_REJECTED:%',code0
       USING HINT='Reconciliar la ocurrencia con el recibo del escritor antes de reintentar.'; END IF;
   END IF;
   IF (SELECT count(*) FROM public.lf_error_knowledge k
       JOIN public.lf_eventos ev ON ev.entidad_codigo=k.codigo AND ev.entidad_tipo='LF_PIPELINE_EKB'
       WHERE k.codigo=code0 AND upper(k.estado) IN ('ACTIVO','ACTIVE')
         AND strpos(k.evidencia,item->>'evidencia')>0
         AND ev.payload->>'classification'=expected
         AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
         AND ev.payload->>'source_ref'=item->>'source_ref'
         AND ev.payload->>'acceptance_declared'='false')<>1
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
