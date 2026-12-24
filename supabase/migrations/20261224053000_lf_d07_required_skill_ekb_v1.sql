-- F/T04 · receta EKB para la orden D07 de skill obligatoria (#7132). PRE_EKB_GATE via lf_write_pipeline_ekb_v1.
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
    "lote_origen": "F-T04-APRENDIZAJE-D07",
    "root_cause_family": "R5_EROSION_PROCESO",
    "severidad": "High",
    "detectability": "LOUD_EARLY",
    "source_context": "F/T04 · reparación D07 con receta EKB · 24/12/2026",
    "categoria": "PROFILE_EXECUTION",
    "lifecycle_phase": "VALIDATION",
    "pr": "#7132",
    "codigo": "D07-REQUIRED-SKILL-MISSING-001",
    "patron": "TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING",
    "titulo": "El paso 50 se frena porque falta una skill obligatoria",
    "descripcion": "El perfil entregó su resultado sin haber corrido una skill que input_validate dejó pendiente. D06 responde REPAIR y D07 ofrece la orden, que hasta ahora salía sin receta porque el código del freno no estaba en la EKB.",
    "causa_raiz": "input_validate deja la skill en DEFERRED_NATIVE_SPEC_REQUIRED y el ejecutor pasa a execute_profile sin invocarla.",
    "prevencion": "Antes de entregar profile_output, leer en input_validate las skills en DEFERRED_NATIVE_SPEC_REQUIRED e invocar cada una en la misma ejecución. Si el paso ya se frenó: reclamar la orden con op=recorded_step_repair_claim y source_receipt_sha256 igual a order.source_d06_receipt_sha256, invocar la skill pendiente y reenviar profile_output en la misma ejecución.",
    "validacion": "La skill pendiente tiene una invocación COMPLETED con recibo de selección en la misma ejecución y la orden queda en STEP_REVALIDATED con el despacho DONE, sin abrir otra ejecución ni renovar el presupuesto.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/7132",
    "evidencia": "EXEC-PROFILE-GATE2-1837F060EA76D362F61D6B70: recibos 1982 REPAIR, 1983 OFFERED, 1984 DISPATCHED y 1986 STEP_REVALIDATED, despacho 9416 DONE y cierre 11/11 el 23/12/2026."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_d07_required_skill_ekb_v1$'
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