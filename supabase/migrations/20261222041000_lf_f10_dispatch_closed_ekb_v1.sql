-- F10 #6045. PRE_EKB_GATE via lf_write_pipeline_ekb_v1.
BEGIN;
DO $learning$
DECLARE
 r record; proof jsonb; fails text[] := '{}';
 tr text; item jsonb; receipt jsonb; code0 text; expected text;
 records jsonb := $lessons$[
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "F10-6045",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "BUENA_PRACTICA",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "source_context": "F10 · Recuperación de alertas históricas de despacho · 21/12/2026",
    "pr": "#6045",
    "codigo": "HARNESS-DISPATCH-TERMINAL-READBACK",
    "titulo": "Conciliar la alerta de despacho con el cierre real de la misma ejecución",
    "patron": "HARNESS-DISPATCH-TERMINAL-READBACK",
    "descripcion": "Una ejecución completada puede conservar una alerta DISPATCH_UNCLAIMED anterior aunque el despacho ya haya sido sustituido.",
    "causa_raiz": "El vencimiento retira el despacho de la cola. La continuación nativa del mismo expediente puede completar el paso 80 sin resolver el registro histórico de escalamiento.",
    "prevencion": "Verificar identidad, recibos 70 y 80, secuencia completa y ausencia de despacho abierto. Conciliar solo la alerta sin abandonar ni reabrir el expediente.",
    "validacion": "Leer resolución, ejecución de Train y evidencia del cierre. Comprobar el estado COMPLETED original y evento único.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7936623080",
    "evidencia": "Alertas 20 y 21, despachos 9101 y 9105. Procesos LF 5C2CF5C3 y SALY 11999D14. Ambos 11/11, pasos 70 y 80 verificados. Actions 50967021323 y 50968149953."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_f10_dispatch_closed_ekb_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;

 FOR r IN SELECT * FROM (VALUES
 (20,9101,'EXEC-PROFILE-GATE2-5C2CF5C306575FDA62D5591D','LF'),
 (21,9105,'EXEC-PROFILE-GATE2-11999D14FC2E47DA85E235F6','SALY')
 ) AS x(alert_id,dispatch_id,eid,biz) ORDER BY alert_id LOOP
   PERFORM 1 FROM private.lf_harness_execution_escalation_v1 a
    WHERE a.escalation_id=r.alert_id AND a.execution_id=r.eid AND a.cause_code='DISPATCH_UNCLAIMED'
      AND a.cursor_step='execute_profile' AND a.lane='GPT_NATIVE' AND a.operation_code='EJECUCION_PERFIL_LF'
      AND a.resolved_at IS NULL FOR UPDATE;
   IF NOT FOUND THEN
     fails:=array_append(fails,r.eid||' revisar titular y resolución previa'); CONTINUE;
   END IF;
   SELECT jsonb_build_object('disposition','COMPLETED','execution_id',e.execution_id,
     'authority_execution_id',tr,'escalation_id',r.alert_id,'dispatch_id',d.dispatch_id,
     'cause_code','DISPATCH_UNCLAIMED','business',r.biz,'source_ref',records#>>'{0,source_ref}',
     'receipt',jsonb_build_object('execution_id',e.execution_id,'passed',11,
      'judge',j.evidence_payload#>>'{semantic_judge_result,verdict}','report_ref',s.evidence_ref,
      'report_sha256',encode(sha256(convert_to(s.evidence_payload::text,'UTF8')),'hex')))
   INTO proof FROM public.lf_operation_execution e
   JOIN private.lf_harness_dispatch_v1 d ON d.execution_id=e.execution_id AND d.dispatch_id=r.dispatch_id
    AND d.status='SUPERSEDED' AND d.closed_at IS NOT NULL
   JOIN public.lf_operation_execution_steps j ON j.execution_id=e.execution_id AND j.step_id='semantic_judge'
    AND j.step_order=70 AND j.evidence_payload#>>'{semantic_judge_result,verdict}'='PASS_REVIEWED_CURRENT_CONTEXT'
   JOIN public.lf_operation_execution_steps s ON s.execution_id=e.execution_id AND s.step_id='report_output'
    AND s.step_order=80 AND s.evidence_payload->>'result'='PASS_REVIEWED_CURRENT_CONTEXT' AND s.evidence_ref IS NOT NULL
   WHERE e.execution_id=r.eid AND e.operation_code='EJECUCION_PERFIL_LF'
     AND e.target_code='PERFIL-PROCESS-ARCHITECT-LF' AND e.status='COMPLETED'
     AND e.manifest->>'operation_closed'='true' AND e.manifest->>'business'=r.biz AND e.lease_owner IS NULL
     AND NOT EXISTS(SELECT FROM private.lf_harness_dispatch_v1 z WHERE z.execution_id=r.eid AND z.closed_at IS NULL)
     AND (SELECT array_agg(t.step_order::int ORDER BY t.step_order) FROM public.lf_operation_execution_steps t
          WHERE t.execution_id=r.eid AND t.status='STEP_PASS_WITH_EVIDENCE')=ARRAY[0,10,20,30,40,45,47,50,60,70,80];
   IF proof IS NULL THEN
     fails:=array_append(fails,r.eid||' recuperar recibos y comprobar despacho terminal'); CONTINUE;
   END IF;
   UPDATE private.lf_harness_execution_escalation_v1 SET resolved_at=clock_timestamp(),
     resolved_by=tr,resolution_evidence=proof WHERE escalation_id=r.alert_id AND execution_id=r.eid AND resolved_at IS NULL;
   IF NOT EXISTS (SELECT FROM private.lf_harness_execution_escalation_v1 a WHERE a.escalation_id=r.alert_id
       AND a.resolved_by=tr AND a.resolution_evidence=proof AND a.resolved_at IS NOT NULL) THEN
     fails:=array_append(fails,r.eid||' verificar resolución y recibo');
   END IF;
 END LOOP;
 IF cardinality(fails)>0 THEN RAISE EXCEPTION 'F10 %',fails; END IF;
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