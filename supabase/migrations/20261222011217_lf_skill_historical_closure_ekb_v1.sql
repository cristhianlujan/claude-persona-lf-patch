BEGIN;
SET LOCAL search_path TO public,pg_catalog;
DO $guard$
BEGIN
 IF encode(sha256(convert_to(pg_get_functiondef('public.lf_write_pipeline_ekb_v1(text,jsonb,text)'::regprocedure),'UTF8')),'hex')
 IS DISTINCT FROM 'ab007064d530ff88479add10411e8404c0de7107423bcc07f7db9251fef97b2a' THEN RAISE EXCEPTION 'Review current EKB writer and rebase before applying'; END IF;
END $guard$;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text; expected text;
 records jsonb := $lessons$[
  {
    "codigo": "HARNESS-S-CATALOG-HISTORICAL-001",
    "categoria": "CONTRATO",
    "titulo": "Cierre S · Un catálogo sin resolver requiere clasificación explícita",
    "descripcion": "La primera disposición proponía conservar 52 admisiones con salvedad. El dueño indicó que el catálogo sin resolver era un error técnico no detectado en su momento.",
    "causa_raiz": "La admisión devolvía READY y el paso se registraba limpio sin distinguir la aplicabilidad del catálogo del resultado de la skill. La revisión histórica confundió ausencia de fallo de skill con catálogo resuelto.",
    "patron": "ERROR_TECNICO_NO_DETECTADO_EN_SU_MOMENTO",
    "prevencion": "Separar el estado del catálogo de la invocación. Para objetivos fuera de alcance registrar SKIPPED y motivo. Para errores reparables usar D06 y D07 en el mismo paso. Anexar la clasificación histórica sin modificar recibos ni repetir deprecaciones.",
    "validacion": "Contrastar cada evento con el inventario de #6419 y ambas huellas de evidencia, contar IDs únicos y comparar las 31 deprecaciones antes y después. Verificar en nuevas admisiones el recibo de omisión y 11 pasos limpios.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R2_NO_VE",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "Frente S · Selector #6419 y disposición histórica #6432 · seguimiento #6045",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6432",
    "pr": "#6432",
    "lote_origen": "HARNESS-S-CIERRE",
    "evidencia": "#6419 HARNESS-SKILL-SCOPE-001 y HARNESS-SKILL-ROUTE-001, recalificación 6/6 con 66/66 pasos limpios. #6432 c20d4516 EXEC-DB-TRAIN-PR6432-20261222010939-R50939672696 COMPLETED. public.lf_eventos PROFILE.CONTEXT.S6419. 72 ejecuciones y 72 eventos únicos, clasificación y huellas 72/72. 52 errores técnicos no detectados, 15 no aplicables, 3 J18 y 2 sin tipo. 31 deprecaciones intactas con SHA256 antes y después 8f72078de51ee8bf9bd2b061ed3e0448b76a2f47c231d0cc5a9e8342c9ce0193. https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7932676833"
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_skill_historical_closure_ekb_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_SKILL_HISTORICAL_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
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
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_SKILL_HISTORICAL_EKB_WRITER_REJECTED:%',code0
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
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_SKILL_HISTORICAL_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
