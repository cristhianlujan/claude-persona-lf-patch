-- C2a: terminal queue reconciliation; one governed repair, no exact-claim or scheduler/receiver changes.
BEGIN;
DO $predecessor$
BEGIN
 IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
     WHERE oid=to_regprocedure('public.lf_harness_dispatch_claim_v1(text,text)')) IS DISTINCT FROM
     '94395e004672b016b31982d3127f1817594dcc82c847dddf5f41eb02008a0580' THEN
  RAISE EXCEPTION 'C2A_PREDECESSOR_DRIFT' USING HINT='Recover the exact current general claim and preserve every branch; publish A2 first.';
 END IF;
END $predecessor$;

CREATE OR REPLACE FUNCTION public.lf_harness_dispatch_claim_v1(p_lane text, p_owner text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE d private.lf_harness_dispatch_v1; plan jsonb; order0 jsonb; out0 jsonb; execution_status text;
BEGIN
 IF p_owner IS NULL OR p_owner !~ '^[A-Za-z0-9:._#-]{3,160}$' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','DISPATCH_OWNER_INVALID'); END IF;
 SELECT q.* INTO d FROM private.lf_harness_dispatch_v1 q
 JOIN public.lf_operation_execution e ON e.execution_id=q.execution_id
 WHERE q.status='QUEUED' AND (p_lane IS NULL OR q.lane=p_lane)
 AND (e.status IS DISTINCT FROM 'IN_PROGRESS' OR (coalesce(private.lf_d07_ci_latest_v1(q.execution_id,q.cursor_step)#>>'{order,state}','')<>'BLOCKED'
 AND (coalesce(private.lf_d07_ci_latest_v1(q.execution_id,q.cursor_step)#>>'{order,state}','')<>'DISPATCHED'
   OR (private.lf_d07_ci_latest_v1(q.execution_id,q.cursor_step)#>>'{order,carrier,owner}'=p_owner
      AND private.lf_d07_ci_latest_v1(q.execution_id,q.cursor_step)#>>'{order,carrier,lane}'=q.lane
      AND private.lf_d07_ci_latest_v1(q.execution_id,q.cursor_step)#>>'{order,carrier,dispatch_id}'=q.dispatch_id::text
      AND (private.lf_d07_ci_latest_v1(q.execution_id,q.cursor_step)#>>'{order,deadline}')::timestamptz>clock_timestamp()))))
 ORDER BY q.dispatch_id LIMIT 1 FOR UPDATE OF e,q SKIP LOCKED;
 IF NOT FOUND THEN RETURN jsonb_build_object('outcome','EMPTY'); END IF;
 -- Execution and dispatch are both locked; reconcile the stale queue row, not the execution.
 SELECT e.status INTO STRICT execution_status FROM public.lf_operation_execution e WHERE e.execution_id=d.execution_id;
 IF execution_status IS DISTINCT FROM 'IN_PROGRESS' THEN
  UPDATE private.lf_harness_dispatch_v1 SET status='SUPERSEDED',closed_at=clock_timestamp() WHERE dispatch_id=d.dispatch_id;
  RETURN jsonb_build_object('outcome','BLOCKED','code','FRESHNESS_INVALIDATION_DISPATCH_EXECUTION_NOT_IN_PROGRESS',
    'action','Reconciliar estado y cursor por el ciclo de vida vigente; no reclamar el despacho cerrado.','execution_id',d.execution_id,'dispatch_id',d.dispatch_id,'execution_status',execution_status,'dispatch_status','SUPERSEDED');
 END IF;
 -- A queued item may predate the new guard. Recheck before claiming.
 IF public.lf_execution_continuation_decide_v1(d.execution_id)->>'code'='HISTORICAL_ADMISSION_EVIDENCE_REQUIRED' THEN
  UPDATE private.lf_harness_dispatch_v1 SET status='SUPERSEDED',closed_at=clock_timestamp() WHERE dispatch_id=d.dispatch_id;
  RETURN jsonb_build_object('outcome','BLOCKED','code','HISTORICAL_ADMISSION_EVIDENCE_REQUIRED','execution_id',d.execution_id);
 END IF;
 UPDATE private.lf_harness_dispatch_v1 SET status='CLAIMED',claimed_by=p_owner,claimed_at=clock_timestamp() WHERE dispatch_id=d.dispatch_id;
 IF to_regprocedure('public.lf_harness_recovery_plan_v1(text)') IS NOT NULL THEN
  BEGIN plan := public.lf_harness_recovery_plan_v1(d.execution_id); EXCEPTION WHEN OTHERS THEN plan := jsonb_build_object('status','UNAVAILABLE'); END;
 END IF;
 order0:=private.lf_d07_ci_latest_v1(d.execution_id,d.cursor_step);
 out0:=jsonb_build_object('outcome','CLAIMED','dispatch_id',d.dispatch_id,'execution_id',d.execution_id,'operation_code',d.operation_code,
  'cursor_step',d.cursor_step,'lane',d.lane,'continuation',public.lf_execution_continuation_decide_v1(d.execution_id),
  'stage_context',CASE WHEN d.cursor_step IS NOT NULL THEN public.lf_execution_stage_context_v1(d.execution_id,d.cursor_step,'RESUME') END,
  'recovery_plan',plan,
  'resume',jsonb_build_object('execution_id',d.execution_id,'step_id',d.cursor_step,'event','RESUME','same_execution',true,
   'decide_with','lf_execution_transition_decide_v1','approvals_transferred',false));
 IF order0#>>'{order,state}'='DISPATCHED' AND order0#>>'{order,carrier,dispatch_id}'=d.dispatch_id::text THEN
   out0:=out0||jsonb_build_object('repair_order',order0->'order','repair_order_receipt_sha256',order0->>'receipt_sha256',
     'resume',jsonb_build_object('execution_id',d.execution_id,'step_id',d.cursor_step,'event',order0#>>'{order,carrier,event}',
       'event_id',order0#>>'{order,carrier,event_id}','same_execution',true,'decide_with','lf_execution_transition_decide_v1',
       'ci_run_id',order0#>>'{order,source,expected_subject,run_id}','next_action','REPAIR_PUSH_AND_RECONSULT_VERIFIED_SUCCESSOR','approvals_transferred',false));
 END IF;
 RETURN out0;
END $function$;

INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion)
VALUES ('FRESHNESS_INVALIDATION_DISPATCH_EXECUTION_NOT_IN_PROGRESS','MODULO.D07','El despacho apunta a una ejecución no IN_PROGRESS.','Reconciliar estado y cursor por el ciclo de vida vigente; no reclamar el despacho cerrado.');

-- Exact one-time data reconciliation authorized by owner at 14:39 Lima.
-- No broad sweep, no retirement of the 87 legacy-deprecated executions.
DO $reconcile$
DECLARE tr text; r record; e0 public.lf_operation_execution%ROWTYPE;
 x0 private.lf_harness_execution_escalation_v1%ROWTYPE; result0 jsonb;
 proof0 jsonb; lesson jsonb := $lesson${
  "consumer_role": [
    "GPT_NATIVE",
    "CLAUDE_NATIVE"
  ],
  "lote_origen": "HARNESS-FRENTE-C",
  "root_cause_family": "R5_EROSION_PROCESO",
  "categoria": "HARNESS",
  "severidad": "High",
  "lifecycle_phase": "IMPLEMENTATION",
  "detectability": "LOUD_EARLY",
  "pr": "#6045",
  "codigo": "HARNESS-DISPATCH-TERMINAL-ORPHAN-001",
  "patron": "FRESHNESS_INVALIDATION_DISPATCH_EXECUTION_NOT_IN_PROGRESS",
  "titulo": "El claim de cola no debe reclamar una ejecución cuyo estado ya no admite continuidad",
  "descripcion": "El cron ejecutó 144/144 ticks; el despacho 8865 seguía QUEUED aunque su ejecución estaba COMPLETED desde 14/12. Los siete despachos escalados habían sido SUPERSEDED, y otro carecía de admisión. No había leases vivos ni dueños fijados en esas ocho ejecuciones.",
  "causa_raiz": "El sweep solo examina IN_PROGRESS; al terminar una ejecución fuera de ese sweep, su QUEUED puede quedar huérfano y el claim general solo comprobaba la cola, el carril y las reglas D07, no el estado vigente de la ejecución.",
  "prevencion": "Reconciliar el despacho no continuable a SUPERSEDED bajo bloqueo de la ejecución y la fila, con código y acción, sin reabrir ni modificar la ejecución. Preservar filtros D07 para IN_PROGRESS. Para escaladas sin dueño y sin avance, usar la ruta de abandono existente sobre sujetos exactos y registrar el recibo; no fabricar dueño, admisión ni PASS.",
  "validacion": "La migración verifica que #8865 quede SUPERSEDED sin reclamar ni tocar la ejecución COMPLETED, y que las ocho escaladas exactas queden ABANDONED con recibo de lf_execution_mark_abandoned_v1. PG17 C2A_DISPATCH_PG17 comprueba antes/después del claim general y el flujo D07, terminal no reclamado, conservar filas ajenas y guardas de retiro.",
  "source_context": "Diagnóstico C1 18/12/2026 14:06 Lima, autorización C2a del dueño 14:39; ejecución de reconciliación por Train, no autoridad de efecto de negocio.",
  "source_ref": "supabase://private/lf_harness_dispatch_v1/8865",
  "evidencia": "tick 1195 (18/12 19:00Z), 144/144 cron, 0 nuevos despachos; fila 8865 QUEUED con EXEC-BOOTSTRAP-HARNESS_SANDBOX_AUDIT_LF-R49200595075 COMPLETED; escalations 1–8, 7 DISPATCH_UNCLAIMED y 1 ADMISSION_EVIDENCE_MISSING, sin OWNER_LANE ni lease vivo, inactivas >24h."
}$lesson$::jsonb;
 lesson_fixture jsonb := $fixture${
  "consumer_role": [
    "GPT_NATIVE",
    "CLAUDE_NATIVE"
  ],
  "lote_origen": "HARNESS-FRENTE-C",
  "root_cause_family": "R5_EROSION_PROCESO",
  "categoria": "HARNESS",
  "severidad": "High",
  "lifecycle_phase": "IMPLEMENTATION",
  "detectability": "LOUD_EARLY",
  "pr": "#6109",
  "codigo": "HARNESS-PG17-JSONB-FIXTURE-CAST-001",
  "patron": "PG17_SOURCE_PATHS_TYPE_MISMATCH",
  "titulo": "Tipar explícitamente los literales JSONB en INSERT SELECT de fixtures",
  "descripcion": "PASE run 50375632592 falló en PG17: source_paths es jsonb pero la expresión SELECT era text.",
  "causa_raiz": "El literal '[]' en SELECT DISTINCT se resolvió como text antes de la asignación a la columna JSONB.",
  "prevencion": "Usar '[]'::jsonb o jsonb_build_array() en INSERT SELECT y calificar con el PostgreSQL real existente.",
  "validacion": "El cambio bab711da introduce '[]'::jsonb. PASE 50376099928 pasó, C2A_DISPATCH_PG17 y paridad D07 antes/después acreditados.",
  "source_context": "C2a PR #6109, fallo real en fixture de escalaciones, no en productor ni producción.",
  "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50375632592/job/155413695857",
  "evidencia": "ERROR: column source_paths is of type jsonb but expression is of type text. Corrida correctiva https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50376099928, job 155415334408, success."
}$fixture$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_harness_dispatch_terminal_reconciliation_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
  RAISE EXCEPTION 'C2A_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.';
 END IF;

 -- Fix the already observed orphan without running a broad lane claim or leasing another subject.
 SELECT * INTO STRICT e0 FROM public.lf_operation_execution
 WHERE execution_id='EXEC-BOOTSTRAP-HARNESS_SANDBOX_AUDIT_LF-R49200595075' FOR UPDATE;
 IF e0.status IS DISTINCT FROM 'COMPLETED' THEN
  RAISE EXCEPTION 'C2A_ORPHAN_STATE_CHANGED' USING HINT='Re-read the actual execution and reconcile its exact dispatch.';
 END IF;
 UPDATE private.lf_harness_dispatch_v1 SET status='SUPERSEDED',closed_at=clock_timestamp()
 WHERE dispatch_id=8865 AND execution_id=e0.execution_id AND status='QUEUED';
 IF NOT EXISTS (SELECT 1 FROM private.lf_harness_dispatch_v1
     WHERE dispatch_id=8865 AND execution_id=e0.execution_id AND status='SUPERSEDED'
     AND closed_at IS NOT NULL AND claimed_by IS NULL AND claimed_at IS NULL) THEN
  RAISE EXCEPTION 'C2A_ORPHAN_READBACK_FAILED' USING HINT='Reconcile dispatch 8865 and its real owner/status before retrying.';
 END IF;

 FOR r IN SELECT * FROM (VALUES
   (1,'EXEC-SKILL-A7D85021C204E8EE','CREACION_PERFIL_LF','DISPATCH_UNCLAIMED'),
   (2,'EXEC-PROFILE-GATE2-9D0A0A53F13D0EF73A73FA88','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED'),
   (3,'EXEC-PROFILE-GATE2-C888D17A2A12EC0951179A3B','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED'),
   (4,'EXEC-PROFILE-GATE2-38C48E48D38ED1F696DC3B19','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED'),
   (5,'EXEC-PROFILE-GATE2-C2B8AA1239AD26775BB0E95E','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED'),
   (6,'EXEC-PROFILE-GATE2-1CDD512386B7D1323983F344','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED'),
   (7,'EXEC-BOOTSTRAP-EJECUCION_P5_SALY-R50053594017','VULNERABILITY_COVERAGE_REPAIR_LF','DISPATCH_UNCLAIMED'),
   (8,'EXEC-SALY-P5-50054276163-8c43b40c1ec9','EJECUCION_P5_SALY','ADMISSION_EVIDENCE_MISSING')
 ) AS authorized(escalation_id,execution_id,operation_code,cause_code) ORDER BY escalation_id LOOP
  SELECT * INTO STRICT e0 FROM public.lf_operation_execution
    WHERE execution_id=r.execution_id AND operation_code=r.operation_code FOR UPDATE;
  SELECT * INTO STRICT x0 FROM private.lf_harness_execution_escalation_v1
    WHERE escalation_id=r.escalation_id AND execution_id=r.execution_id AND cause_code=r.cause_code FOR UPDATE;
  IF e0.status IS DISTINCT FROM 'IN_PROGRESS' OR x0.resolved_at IS NOT NULL
     OR (e0.lease_owner IS NOT NULL AND e0.lease_expires_at>clock_timestamp())
     OR EXISTS (SELECT 1 FROM private.lf_execution_pins_v1 p WHERE p.execution_id=r.execution_id AND p.pin_kind='OWNER_LANE')
     OR EXISTS (SELECT 1 FROM private.lf_harness_execution_deprecation_v1 d WHERE d.execution_id=r.execution_id)
     OR EXISTS (SELECT 1 FROM private.lf_harness_dispatch_v1 d WHERE d.execution_id=r.execution_id AND d.status IN ('QUEUED','CLAIMED')) THEN
    RAISE EXCEPTION 'C2A_RECONCILIATION_SUBJECT_CHANGED:%',r.execution_id
      USING HINT='Recover the live owner, lease, escalation and cursor; do not retire a changed execution.';
  END IF;
  result0:=public.lf_execution_mark_abandoned_v1(r.execution_id,'C2A_OWNER_20261218_'||r.cause_code||'_NO_ACTIVE_OWNER');
  IF result0->>'abandoned' IS DISTINCT FROM 'true' OR result0->>'execution_id' IS DISTINCT FROM r.execution_id
     OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=r.execution_id
       AND e.status='ABANDONED' AND e.completed_at IS NOT NULL) THEN
    RAISE EXCEPTION 'C2A_ABANDON_READBACK_FAILED:%',r.execution_id
      USING HINT='Reconcile current progress under the existing abandonment policy; do not fabricate terminal success.';
  END IF;
  proof0:=jsonb_build_object('disposition','ABANDONED','cause_code',r.cause_code,'execution_id',r.execution_id,
     'escalation_id',r.escalation_id,'authority_execution_id',tr,'owner_decision','2026-12-18 14:39 Lima',
     'receipt',result0,'previous_status',e0.status,'previous_last_activity',greatest(e0.started_at,e0.updated_at),
     'action','Retirar sin éxito, conservar evidencias; una nueva necesidad requiere admisión competente.');
  UPDATE private.lf_harness_execution_escalation_v1 SET resolved_at=clock_timestamp(),resolved_by=tr,resolution_evidence=proof0
   WHERE escalation_id=r.escalation_id AND resolved_at IS NULL;
  IF NOT EXISTS(SELECT 1 FROM private.lf_harness_execution_escalation_v1 x
    WHERE x.escalation_id=r.escalation_id AND x.resolved_by=tr AND x.resolution_evidence=proof0 AND x.resolved_at IS NOT NULL) THEN
   RAISE EXCEPTION 'C2A_ESCALATION_READBACK_FAILED:%',r.execution_id USING HINT='Read back the original escalation and its exact abandonment receipt.';
  END IF;
 END LOOP;

 -- EKB learning through the existing gate/writer; the transaction cannot certify an unapplied repair.
 FOREACH lesson IN ARRAY ARRAY[lesson,lesson_fixture] LOOP
 result0:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',lesson,tr);
 IF result0->>'classification' IS DISTINCT FROM 'NEW_ERROR'
    OR result0#>>'{readback,codigo}' IS DISTINCT FROM lesson->>'codigo'
    OR result0->>'event_id' IS NULL
    OR NOT EXISTS(SELECT 1 FROM public.lf_eventos ev WHERE ev.entidad_tipo='LF_PIPELINE_EKB'
      AND ev.entidad_codigo=lesson->>'codigo' AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
      AND ev.payload->>'classification'='NEW_ERROR' AND ev.payload->>'acceptance_declared'='false') THEN
   RAISE EXCEPTION 'C2A_EKB_READBACK_FAILED' USING HINT='Recover the governed EKB writer receipt and exact occurrence.';
 END IF;
 END LOOP;
END $reconcile$;
COMMIT;
