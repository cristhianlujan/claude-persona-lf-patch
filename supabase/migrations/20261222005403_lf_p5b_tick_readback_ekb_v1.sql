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
    "codigo": "HARNESS-P5B-TICK-EVIDENCE-GAP-001",
    "categoria": "CONTRATO",
    "titulo": "Distinguir el tick ejecutado de un claim productivo acreditado",
    "descripcion": "La verificación posterior al Train encontró un tick exitoso sin una ejecución P5 inscrita que pudiera demostrar la exclusión. La verificación de extremo a extremo queda pendiente.",
    "causa_raiz": "El barrido y el consumo tienen recibos distintos. El único despacho en la ventana histórica acabó sustituido sin dueño y no se observó inscripción P5.",
    "patron": "P5B_TICK_SUCCEEDED_WITHOUT_ELIGIBLE_CLAIM",
    "prevencion": "Correlacionar cron, tick, ejecución abierta, despacho, declaración de dueño, pin OWNER_LANE, lease y recibo de consumo. No crear trabajo artificial ni reabrir despachos sustituidos.",
    "validacion": "En la próxima ejecución real inscrita, verificar el mismo sujeto y pin, un único claim activo, fence vigente y ningún consumo cruzado. Para vencimientos aplicar el plazo y la acción de #6045, comentario 7929666374.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R2_NO_VE",
    "detectability": "PROCESS_DEPENDENT",
    "source_context": "Frente 11, verificación post-Train #6083. Brecha de evidencia, sin fallo funcional atribuido al receptor.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50929265731",
    "pr": "#6083",
    "lote_origen": "HARNESS-P5B-POST-TRAIN",
    "evidencia": "Train R50929265731 COMPLETED, f04e3137, merge d1e13cfb. SHA-256 de prosrc 5/5 y helper 1/1. Tick 1657 a las 00:00 UTC del 22/12/2026, enqueued=0 y released=0. #6418 retiró 9080 como SUPERSEDED sin claim. A las 00:06:19 UTC, cero ejecuciones abiertas, cero claims y cero OWNER_LANE nuevos desde el merge. Sin inferir ausencia de carreras."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_p5b_tick_readback_ekb_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_P5B_TICK_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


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
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_P5B_TICK_EKB_WRITER_REJECTED:%',code0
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
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_P5B_TICK_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
