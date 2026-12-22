-- C2a: terminal dispatches and seven authorized escalations.
BEGIN;
DO $predecessor$
BEGIN
 IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
     WHERE oid=to_regprocedure('public.lf_harness_dispatch_claim_v1(text,text)')) IS DISTINCT FROM
     '94395e004672b016b31982d3127f1817594dcc82c847dddf5f41eb02008a0580' THEN
  RAISE EXCEPTION 'C2A_PREDECESSOR_DRIFT' USING HINT='Recover the exact current general claim and preserve every branch; publish A2 first.';
 END IF;
 IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
     WHERE oid=to_regprocedure('private.lf_harness_dispatch_tick_v1()')) IS DISTINCT FROM
     '4d4675f3f0a8257a3911e85b6320cdcf44a70b4ea76883e4434163ab6cd24bd7' THEN
  RAISE EXCEPTION 'C2A_PREDECESSOR_DRIFT' USING HINT='Recover the published dispatch tick and preserve TTL, judge and enqueue.';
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

CREATE OR REPLACE FUNCTION private.lf_harness_dispatch_tick_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE c private.lf_harness_dispatch_config_v1; t0 timestamptz := clock_timestamp(); rel int := 0; pr int := 0; r jsonb; j jsonb;
BEGIN
 SELECT * INTO c FROM private.lf_harness_dispatch_config_v1 WHERE config_id=1;
 IF NOT FOUND OR NOT c.enabled THEN RETURN jsonb_build_object('outcome','DISABLED'); END IF;
 -- Retire terminal dispatches immediately. Release stale claims: the claimant is gone (no live lease) and the TTL passed. History is kept (SUPERSEDED).
 UPDATE private.lf_harness_dispatch_v1 d SET status='SUPERSEDED',closed_at=clock_timestamp()
 WHERE d.status IN ('QUEUED','CLAIMED') AND EXISTS (
   SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=d.execution_id AND e.status<>'IN_PROGRESS')
 OR (d.status='CLAIMED' AND d.claimed_at<clock_timestamp()-c.claim_ttl
 AND NOT EXISTS (SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=d.execution_id
   AND e.lease_expires_at IS NOT NULL AND e.lease_expires_at>clock_timestamp()));
 GET DIAGNOSTICS rel = ROW_COUNT;
 j := private.lf_harness_deadline_judge_v1(c.sweep_limit);
 r := public.lf_harness_dispatch_enqueue_v1(c.sweep_limit);
 DELETE FROM private.lf_harness_dispatch_ticks_v1 WHERE ticked_at<clock_timestamp()-c.tick_retention;
 GET DIAGNOSTICS pr = ROW_COUNT;
 INSERT INTO private.lf_harness_dispatch_ticks_v1(enqueued,released,pruned,counts,duration_ms,escalated)
 VALUES ((r->>'enqueued')::int,rel,pr,coalesce(r->'counts','{}'::jsonb),round(extract(epoch FROM clock_timestamp()-t0)*1000,3),(j->>'escalated')::int);
 RETURN jsonb_build_object('outcome','TICKED','enqueued',(r->>'enqueued')::int,'released',rel,'pruned',pr,'counts',r->'counts',
   'escalated',(j->>'escalated')::int,'escalated_by_cause',j->'by_cause');
END $function$;

DO $reconcile$
DECLARE tr text; r record; e0 public.lf_operation_execution%ROWTYPE;
 x0 private.lf_harness_execution_escalation_v1%ROWTYPE; result0 jsonb;
 proof0 jsonb;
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

 UPDATE private.lf_harness_dispatch_v1 d SET status='SUPERSEDED',closed_at=clock_timestamp()
 WHERE d.status IN ('QUEUED','CLAIMED') AND EXISTS (
   SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=d.execution_id AND e.status<>'IN_PROGRESS');

 FOR r IN SELECT * FROM (VALUES
   (1,'EXEC-SKILL-A7D85021C204E8EE','CREACION_PERFIL_LF','DISPATCH_UNCLAIMED'),
   (2,'EXEC-PROFILE-GATE2-9D0A0A53F13D0EF73A73FA88','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED'),
   (3,'EXEC-PROFILE-GATE2-C888D17A2A12EC0951179A3B','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED'),
   (4,'EXEC-PROFILE-GATE2-38C48E48D38ED1F696DC3B19','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED'),
   (5,'EXEC-PROFILE-GATE2-C2B8AA1239AD26775BB0E95E','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED'),
   (6,'EXEC-PROFILE-GATE2-1CDD512386B7D1323983F344','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED'),
   (7,'EXEC-BOOTSTRAP-EJECUCION_P5_SALY-R50053594017','VULNERABILITY_COVERAGE_REPAIR_LF','DISPATCH_UNCLAIMED')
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
     'escalation_id',r.escalation_id,'authority_execution_id',tr,'owner_decision','2026-12-21 12:22 Lima',
     'receipt',result0,'previous_status',e0.status,'previous_last_activity',greatest(e0.started_at,e0.updated_at),
     'action','Retirar sin éxito, conservar evidencias; una nueva necesidad requiere admisión competente.');
  UPDATE private.lf_harness_execution_escalation_v1 SET resolved_at=clock_timestamp(),resolved_by=tr,resolution_evidence=proof0
   WHERE escalation_id=r.escalation_id AND resolved_at IS NULL;
  IF NOT EXISTS(SELECT 1 FROM private.lf_harness_execution_escalation_v1 x
    WHERE x.escalation_id=r.escalation_id AND x.resolved_by=tr AND x.resolution_evidence=proof0 AND x.resolved_at IS NOT NULL) THEN
   RAISE EXCEPTION 'C2A_ESCALATION_READBACK_FAILED:%',r.execution_id USING HINT='Read back the original escalation and its exact abandonment receipt.';
  END IF;
 END LOOP;
END $reconcile$;
COMMIT;
