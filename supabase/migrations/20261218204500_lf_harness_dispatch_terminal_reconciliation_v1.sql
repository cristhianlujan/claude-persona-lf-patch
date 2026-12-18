-- C2a: correct only the general claim; no data backfill, exact-claim or scheduler/receiver changes.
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

COMMIT;
