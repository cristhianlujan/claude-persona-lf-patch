BEGIN;
SET LOCAL search_path TO public,pg_catalog;
DO $guard$
BEGIN
 IF encode(sha256(convert_to(pg_get_functiondef('private.lf_harness_dispatch_tick_v1()'::regprocedure),'UTF8')),'hex')
 IS DISTINCT FROM '5dea79fcfd8a03c4c3e8260d3b18bd130d5cba9c2a49072cec89034ba7746af8' THEN
   RAISE EXCEPTION 'Review and rebase dispatch_tick before scheduling';
 END IF;
END $guard$;

-- Only the authenticated Edge consumes a fresh signed tick. No caller-selected execution.
CREATE FUNCTION public.lf_native_wake_take_v1(p_tick bigint)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $wake$
DECLARE now0 timestamptz:=clock_timestamp(); cap int; job jsonb; item record; used0 int; cutoff timestamptz;
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('lf_native_wake_take_v1',0)) THEN RETURN NULL; END IF;
 UPDATE private.lf_harness_dispatch_ticks_v1 SET counts=counts||'{"wake_taken":true}'::jsonb
 WHERE tick_id=p_tick AND ticked_at BETWEEN now0-interval '60 seconds' AND now0
   AND counts ? 'wake_request' AND NOT counts ? 'wake_taken';
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT CASE WHEN config_value ~ '^[1-3]$' THEN config_value::int END INTO cap
 FROM plataforma.config_global WHERE scope='NUCLEO' AND config_key='D07_REPAIR_MAX_ATTEMPTS'
 AND value_status='REAL' AND value_type='INTEGER';
 IF cap IS NULL THEN RETURN NULL; END IF;

 FOR item IN
 WITH orders AS (
   SELECT r.execution_id,r.step_id,r.recorded_at,r.decision_material->'d07_step_recovery' o
   FROM private.lf_execution_transition_receipts_v1 r
   WHERE r.decision_material#>>'{d07_step_recovery,state}' IN ('OFFERED','DISPATCHED')
   AND private.lf_d07_recorded_step_latest_v1(r.execution_id,r.step_id)->>'receipt_sha256'=r.receipt_sha256
 ), candidates AS (
   SELECT execution_id,step_id,recorded_at since0,o FROM orders
   UNION ALL
   SELECT q.execution_id,q.cursor_step,q.created_at,NULL::jsonb FROM private.lf_harness_dispatch_v1 q
   WHERE q.lane='GPT_NATIVE' AND q.classification='RESUME_SAME_EXECUTION'
    AND (q.status='QUEUED' OR (q.status='CLAIMED' AND q.claimed_by='LF_WAKE:'||q.execution_id))
    AND NOT EXISTS(SELECT FROM orders o WHERE o.execution_id=q.execution_id)
    AND coalesce(private.lf_d07_recorded_step_latest_v1(q.execution_id,q.cursor_step)#>>'{order,state}','')<>'BLOCKED'
 )
 SELECT x.*,e.started_at,pol.max_idle,pol.max_unclaimed,d.dispatch_id,d.status,d.claimed_by
 FROM candidates x JOIN public.lf_operation_execution e USING(execution_id)
 JOIN private.lf_harness_dispatch_config_v1 cfg ON cfg.config_id=1 AND cfg.enabled
 JOIN LATERAL (SELECT * FROM private.lf_harness_deadline_policy_v1 p WHERE p.active
  AND (p.lane IS NULL OR p.lane='GPT_NATIVE') AND (p.operation_code IS NULL OR p.operation_code=e.operation_code)
  ORDER BY (p.operation_code IS NULL),(p.lane IS NULL) LIMIT 1) pol ON true
 LEFT JOIN private.lf_harness_dispatch_v1 d ON d.execution_id=e.execution_id AND d.status IN ('QUEUED','CLAIMED')
 WHERE e.status='IN_PROGRESS' AND e.operation_code='EJECUCION_PERFIL_LF'
  AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
  AND e.execution_id ~ '^EXEC-PROFILE-GATE2-[0-9A-F]{24}$'
  AND private.lf_execution_lane_v1(e.execution_id)='GPT_NATIVE'
  AND EXISTS(SELECT FROM private.lf_execution_pin_current_v1(e.execution_id,'OWNER_LANE') pin WHERE pin.pin_key='GPT_NATIVE' AND pin.pin_payload->>'owner'=e.execution_id)
  AND coalesce(e.lease_expires_at,'-infinity')<=now0
  AND e.started_at>now0-cfg.tick_retention AND e.started_at>now0-pol.max_idle
  AND (pol.applies_to_started_after IS NULL OR e.started_at>=pol.applies_to_started_after)
  AND NOT EXISTS(SELECT FROM private.lf_harness_execution_escalation_v1 esc WHERE esc.execution_id=e.execution_id AND esc.resolved_at IS NULL)
  AND coalesce(private.lf_d07_ci_latest_v1(e.execution_id,x.step_id)#>>'{order,state}','') NOT IN ('BLOCKED','DISPATCHED','DEFERRED')
  AND (d.dispatch_id IS NULL OR (d.lane='GPT_NATIVE' AND d.cursor_step=x.step_id))
 ORDER BY x.since0 FOR UPDATE OF e SKIP LOCKED
 LOOP
  cutoff:=least(item.started_at+item.max_idle,coalesce((item.o->>'deadline')::timestamptz,item.since0+item.max_unclaimed));
  CONTINUE WHEN cutoff<=now0;
  SELECT count(*) INTO used0 FROM private.lf_harness_dispatch_ticks_v1 t
   WHERE t.counts#>>'{wake,execution_id}'=item.execution_id;
  CONTINUE WHEN used0>=cap;
  IF item.o->>'state'='OFFERED' THEN
   CONTINUE WHEN (item.status='CLAIMED' AND item.claimed_by IS DISTINCT FROM 'LF_WAKE:'||item.execution_id) OR coalesce((item.o#>>'{budget,remaining}')::int,0)<=0
    OR coalesce(item.o->>'source_d06_receipt_sha256','') !~ '^[a-f0-9]{64}$';
   -- Return only our own transport claim to the exact OIDC repair claimant.
   IF item.status='CLAIMED' THEN
    UPDATE private.lf_harness_dispatch_v1 SET status='QUEUED',claimed_by=NULL,claimed_at=NULL
     WHERE dispatch_id=item.dispatch_id AND status='CLAIMED' AND claimed_by='LF_WAKE:'||item.execution_id;
    CONTINUE WHEN NOT FOUND;
   END IF;
   job:=jsonb_build_object('kind','REPAIR','source',item.o->>'source_d06_receipt_sha256');
  ELSE
   IF item.o IS NOT NULL THEN
    CONTINUE WHEN item.dispatch_id::text IS DISTINCT FROM item.o->>'dispatch_id'
     OR item.status IS DISTINCT FROM 'CLAIMED' OR item.claimed_by IS DISTINCT FROM item.execution_id;
   END IF;
   job:=jsonb_build_object('kind','RESUME','source',item.o->>'source_d06_receipt_sha256');
  END IF;
  job:=job||jsonb_build_object('execution_id',item.execution_id,'step_id',item.step_id,'dispatch_id',item.dispatch_id);
  -- A delivered issue is the handoff, including a possible cognitive wait.
  CONTINUE WHEN EXISTS(SELECT FROM private.lf_harness_dispatch_ticks_v1 t
   LEFT JOIN net._http_response h ON h.id=(t.counts->>'wake_request')::bigint
   WHERE t.counts->'wake' @> job AND (t.counts ? 'wake_delivered' OR h.status_code=200 OR t.ticked_at>now0-interval '5 minutes'));
  IF item.o IS NULL THEN
   UPDATE private.lf_harness_dispatch_v1 SET status='CLAIMED',claimed_by='LF_WAKE:'||item.execution_id,
     claimed_at=coalesce(claimed_at,now0)
   WHERE dispatch_id=item.dispatch_id AND execution_id=item.execution_id AND cursor_step=item.step_id
    AND lane='GPT_NATIVE' AND (status='QUEUED' OR (status='CLAIMED' AND claimed_by='LF_WAKE:'||item.execution_id));
   CONTINUE WHEN NOT FOUND;
  END IF;
  UPDATE private.lf_harness_dispatch_ticks_v1 SET counts=counts||jsonb_build_object('wake',job||
   jsonb_build_object('attempt',used0+1,'limit',cap,'deadline',cutoff,'on_timeout','STOP_WAKE_AND_ESCALATE_VIA_DEADLINE_JUDGE'))
   WHERE tick_id=p_tick;
  RETURN job;
 END LOOP;
 RETURN NULL;
END $wake$;
REVOKE ALL ON FUNCTION public.lf_native_wake_take_v1(bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_native_wake_take_v1(bigint) TO service_role;
CREATE OR REPLACE FUNCTION private.lf_harness_dispatch_tick_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE tid bigint; secret0 text; req bigint; c private.lf_harness_dispatch_config_v1; t0 timestamptz := clock_timestamp(); rel int := 0; pr int := 0; r jsonb; j jsonb;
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
 VALUES ((r->>'enqueued')::int,rel,pr,coalesce(r->'counts','{}'::jsonb),round(extract(epoch FROM clock_timestamp()-t0)*1000,3),(j->>'escalated')::int) RETURNING tick_id INTO tid;
 BEGIN
  IF EXISTS(SELECT FROM private.lf_harness_dispatch_v1 d WHERE d.lane='GPT_NATIVE'
    AND d.operation_code='EJECUCION_PERFIL_LF' AND d.status IN ('QUEUED','CLAIMED'))
   OR EXISTS(SELECT FROM private.lf_execution_transition_receipts_v1 r JOIN public.lf_operation_execution e USING(execution_id)
    WHERE e.status='IN_PROGRESS' AND e.operation_code='EJECUCION_PERFIL_LF'
     AND r.decision_material#>>'{d07_step_recovery,state}' IN ('OFFERED','DISPATCHED')
     AND private.lf_execution_lane_v1(e.execution_id)='GPT_NATIVE'
     AND private.lf_d07_recorded_step_latest_v1(e.execution_id,r.step_id)->>'receipt_sha256'=r.receipt_sha256) THEN
   SELECT decrypted_secret INTO secret0 FROM vault.decrypted_secrets WHERE name='LF_HARNESS_WAKE_SECRET';
   IF secret0 ~ '^[a-f0-9]{64}$' THEN
    UPDATE private.lf_harness_dispatch_ticks_v1 t SET counts=counts||'{"wake_delivered":true}'::jsonb
    FROM net._http_response h WHERE h.id=(t.counts->>'wake_request')::bigint
     AND t.counts ? 'wake' AND NOT t.counts ? 'wake_delivered' AND h.status_code=200;
    req:=net.http_post(url:='https://mhwmirqcgxxukpctffuv.supabase.co/functions/v1/lf-profiles-governance-caller-v1/wake',
     headers:=jsonb_build_object('x-lf-tick',tid::text,'x-lf-wake',
      encode(extensions.hmac('LF_WAKE_V1:'||tid::text,secret0,'sha256'),'hex')),body:='{}'::jsonb,timeout_milliseconds:=25000);
    UPDATE private.lf_harness_dispatch_ticks_v1 SET counts=counts||jsonb_build_object('wake_request',req) WHERE tick_id=tid;
   ELSE
    UPDATE private.lf_harness_dispatch_ticks_v1 SET counts=counts||'{"wake_action":"CONFIGURE_VAULT_AND_EDGE"}'::jsonb WHERE tick_id=tid;
   END IF;
  END IF;
 EXCEPTION WHEN OTHERS THEN
  UPDATE private.lf_harness_dispatch_ticks_v1 SET counts=counts||jsonb_build_object('wake_action','CHECK_VAULT_PG_NET', 'sqlstate',SQLSTATE) WHERE tick_id=tid;
 END;
 RETURN jsonb_build_object('outcome','TICKED','enqueued',(r->>'enqueued')::int,'released',rel,'pruned',pr,'counts',r->'counts',
   'escalated',(j->>'escalated')::int,'escalated_by_cause',j->'by_cause');
END $function$
;
COMMIT;
