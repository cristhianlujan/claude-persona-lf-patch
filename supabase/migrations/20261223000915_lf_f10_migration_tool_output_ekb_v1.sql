-- F10 #6045. PRE_EKB_GATE via lf_write_pipeline_ekb_v1.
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
    "lote_origen": "F10-6045",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "MIGRATION_SOURCE_PARITY",
    "severidad": "High",
    "lifecycle_phase": "VALIDATION",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "F10 · T03 H-021 · 22/12/2026",
    "pr": "#6743",
    "codigo": "MIGRATION-TOOL-OUTPUT-AS-SQL",
    "titulo": "Archivo de migración con salida de herramienta",
    "patron": "MIGRATION-TOOL-OUTPUT-AS-SQL",
    "descripcion": "El archivo 20261222153600_lf_product_document_context_v1.sql contenía el JSON de permisos en lugar de SQL. PASE verde no demostró que fuese ejecutable.",
    "causa_raiz": "Una consulta de permisos sobrescribió la variable del SQL. La comparación reutilizó ese resultado como referencia. PASE_CONTROL_REPAIR_QUARANTINE_V1 dejó DB_CANDIDATE_APPLY_ROLLBACK y MIGRATION_SOURCE_PARITY en observación, sin controles bloqueantes para la ruta. Los dos jobs se omitieron.",
    "prevencion": "Separar el artefacto de las respuestas de herramientas. Fijar una huella independiente, descargar el archivo del commit y probar esos bytes en PostgreSQL aislado con precondiciones y readback. Revisar los jobs omitidos antes de declarar evidencia.",
    "validacion": "El JSON original debe fallar en PG17. El SQL descargado debe validar el cuerpo anterior y revertir ante deriva de cuerpo o configuración. Comprobar la huella del archivo y el readback efectivo tras publicación.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6743",
    "evidencia": "PR #6743 HEAD 43c26a09, PASE 51097941565 job 157785024596. Jobs omitidos 157785029915 y 157785563169. Corrección ad2cef36, PG17 local 10/10, SHA256 fe2ab440de8aa27ce14af6461cc2166a16757776a6942178d9634c7495c271f8. Sin afirmar despliegue."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_f10_migration_tool_output_ekb_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(records) LOOP
   code0:=item->>'codigo';
   expected:='NEW_ERROR';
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
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_EKB_WRITER_REJECTED:%',code0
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
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_PROFILE_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;