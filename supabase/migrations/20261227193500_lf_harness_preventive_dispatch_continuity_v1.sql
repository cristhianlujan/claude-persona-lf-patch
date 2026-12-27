-- Authorized technical cutover of PR #8107; no history DML, no new grants.
-- Train controls target, authority and version; stop safely on concurrent activity or source drift.
BEGIN;
SET LOCAL lock_timeout = '2s';
LOCK TABLE public.lf_operation_execution, private.lf_harness_dispatch_v1,
 private.lf_harness_execution_escalation_v1 IN SHARE ROW EXCLUSIVE MODE NOWAIT;
DO $cutover$
DECLARE failures text[] := '{}';
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.lf_harness_deadline_judge_v1(integer)')) IS DISTINCT FROM '9b1ca7df1f393e5d2275f8fbfa0cb205' THEN failures:=array_append(failures,'DEADLINE_JUDGE_SOURCE_DRIFT'); END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.lf_p5_dispatch_claim_v1(text,text,text,boolean)')) IS DISTINCT FROM '0dbbe5a47d894869a5621f4b55399255' THEN failures:=array_append(failures,'DISPATCH_CLAIM_SOURCE_DRIFT'); END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.lf_harness_dispatch_status_v1()')) IS DISTINCT FROM '27e75f8743d24f79da2e9fe4ac0043e9' THEN failures:=array_append(failures,'DISPATCH_STATUS_SOURCE_DRIFT'); END IF;
 IF EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE status='IN_PROGRESS' AND operation_code<>'ACTUALIZACION_DB_LF' AND lease_owner IS NOT NULL AND lease_expires_at>clock_timestamp()) THEN failures:=array_append(failures,'LIVE_LEASE'); END IF;
 IF EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 WHERE status IN ('QUEUED','CLAIMED')) THEN failures:=array_append(failures,'ACTIVE_DISPATCH'); END IF;
 IF EXISTS(SELECT 1 FROM private.lf_harness_execution_escalation_v1 WHERE condition ? 'transport_recovery') THEN failures:=array_append(failures,'EXISTING_RECOVERY_MARKER'); END IF;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION 'PREVENTIVE_CUTOVER_BLOCKED: %', array_to_string(failures,','); END IF;
END
$cutover$;
-- QUALIFIED_CANDIDATE_START
CREATE OR REPLACE FUNCTION private.lf_harness_deadline_judge_v1(p_limit integer DEFAULT 500)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE sw jsonb; it jsonb; ex record; pol record; queued_since timestamptz; queued_id bigint; scope0 jsonb; recovery0 jsonb; cause text; obs interval; lim interval; rule text;
        n int := 0; by_cause jsonb := '{}'::jsonb; out jsonb := '[]'::jsonb; now_ts timestamptz := clock_timestamp();
BEGIN
 -- Only new, explicitly marked transport recoveries can expire here. No historical replay.
 -- Lock the execution and original dispatch before expiry, without waiting on a
 -- claimant holding an open transaction. The next ordinary tick revisits skipped rows.
 WITH due AS MATERIALIZED (
   SELECT q.dispatch_id FROM private.lf_harness_dispatch_v1 q
   JOIN private.lf_harness_execution_escalation_v1 x USING(execution_id)
   JOIN public.lf_operation_execution e USING(execution_id)
   WHERE x.resolved_at IS NULL AND q.status='QUEUED' AND e.status='IN_PROGRESS'
   AND x.condition#>>'{transport_recovery,dispatch_id}'=q.dispatch_id::text
   AND x.condition#>>'{transport_recovery,mode}'='EXACT_PINNED_OWNER_CONTINUATION'
   AND (x.condition#>>'{transport_recovery,deadline}')::timestamptz<=now_ts
   AND NOT EXISTS(SELECT 1 FROM private.lf_harness_execution_deprecation_v1 dp WHERE dp.execution_id=q.execution_id)
   ORDER BY q.dispatch_id LIMIT greatest(1,least(coalesce(p_limit,500),2000))
   FOR UPDATE OF e,q SKIP LOCKED
 )
 UPDATE private.lf_harness_dispatch_v1 q SET status='SUPERSEDED',closed_at=now_ts
 FROM due WHERE q.dispatch_id=due.dispatch_id AND q.status='QUEUED';
 sw := public.lf_harness_continuity_sweep_v1(p_limit);
 FOR it IN SELECT value FROM jsonb_array_elements(sw->'items') LOOP
  CONTINUE WHEN it->>'classification' = 'LEASE_LIVE';
  SELECT * INTO ex FROM public.lf_operation_execution WHERE execution_id = it->>'execution_id' FOR UPDATE SKIP LOCKED;
  CONTINUE WHEN NOT FOUND OR ex.status<>'IN_PROGRESS'
   OR (ex.lease_owner IS NOT NULL AND ex.lease_expires_at>now_ts)
   OR EXISTS(SELECT 1 FROM private.lf_harness_execution_deprecation_v1 d WHERE d.execution_id=ex.execution_id)
   OR private.lf_execution_cursor_v1(ex.execution_id)->>'next_step' IS DISTINCT FROM it->>'next_step';
  -- A live exact D07 order has its own immutable deadline and recovery path.
  CONTINUE WHEN coalesce(private.lf_d07_ci_latest_v1(ex.execution_id,it->>'next_step')#>>'{order,state}','') IN ('DISPATCHED','DEFERRED');
  CONTINUE WHEN coalesce(private.lf_d07_recorded_step_latest_v1(ex.execution_id,it->>'next_step')#>>'{order,state}','') IN ('OFFERED','DISPATCHED');
  SELECT * INTO pol FROM private.lf_harness_deadline_policy_v1 p
   WHERE p.active AND (p.lane IS NULL OR p.lane = it->>'lane') AND (p.operation_code IS NULL OR p.operation_code = ex.operation_code)
   ORDER BY (p.operation_code IS NULL), (p.lane IS NULL) LIMIT 1;
  CONTINUE WHEN NOT FOUND;
  CONTINUE WHEN pol.applies_to_started_after IS NOT NULL AND ex.started_at < pol.applies_to_started_after;
  SELECT q.created_at,q.dispatch_id INTO queued_since,queued_id
   FROM private.lf_harness_dispatch_v1 q WHERE q.execution_id=ex.execution_id AND q.status='QUEUED' FOR UPDATE SKIP LOCKED;
  recovery0:=NULL; scope0:=NULL;
  cause := NULL;
  IF queued_since IS NOT NULL AND now_ts - queued_since > pol.max_unclaimed THEN
   cause := 'DISPATCH_UNCLAIMED'; obs := now_ts - queued_since; lim := pol.max_unclaimed; rule := 'queued_unclaimed > max_unclaimed';
  ELSIF now_ts - greatest(ex.updated_at, ex.started_at) > pol.max_idle THEN
   SELECT c.cause_code INTO cause FROM private.lf_harness_escalation_cause_v1 c WHERE c.active AND c.sweep_class = it->>'classification';
   obs := now_ts - greatest(ex.updated_at, ex.started_at); lim := pol.max_idle; rule := 'no_progress > max_idle';
  END IF;
  CONTINUE WHEN cause IS NULL;
  -- Transport expiry is not a step FAIL. Retain the SAME queued row so an exact
  -- eligible pinned owner can resume before the existing max_idle ceiling.
  -- No new offer, budget, attempt, deadline or D06 receipt is fabricated.
  IF cause='DISPATCH_UNCLAIMED' AND it->>'classification'='RESUME_SAME_EXECUTION'
   AND ex.manifest->'read_only'='true'::jsonb AND ex.manifest->'no_write'='true'::jsonb
   AND NOT coalesce(private.lf_p5_enrolled_v1(ex.execution_id),false)
   AND now_ts<greatest(ex.updated_at,ex.started_at)+pol.max_idle
   AND NOT EXISTS(SELECT 1 FROM private.lf_execution_transition_receipts_v1 r WHERE r.execution_id=ex.execution_id AND r.step_id=it->>'next_step' AND (r.decision_material ? 'd07_recovery' OR r.decision_material ? 'd07_step_recovery')) THEN
    scope0:=private.lf_d07_recorded_step_scope_v1(ex.execution_id);
    IF scope0->>'basis'='PINNED_OWNER' AND scope0->>'lane'=it->>'lane'
      AND public.lf_harness_recovery_plan_v1(ex.execution_id)->>'status'='PLANNED'
      AND public.lf_harness_recovery_plan_v1(ex.execution_id)->>'cursor'=it->>'next_step'
      AND nullif(scope0->>'owner','') IS NOT NULL AND scope0->>'request_sha256'=ex.request_sha256
      AND EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 q WHERE q.dispatch_id=queued_id
        AND q.execution_id=ex.execution_id AND q.cursor_step=it->>'next_step' AND q.lane=it->>'lane' AND q.status='QUEUED') THEN
      recovery0:=jsonb_build_object('mode','EXACT_PINNED_OWNER_CONTINUATION','dispatch_id',queued_id,
        'cursor',it->>'next_step','scope',scope0,'deadline',greatest(ex.updated_at,ex.started_at)+pol.max_idle,
        'next_action','CLAIM_ORIGINAL_DISPATCH_THEN_D06','effect_authority',false);
    END IF;
  END IF;
  INSERT INTO private.lf_harness_execution_escalation_v1
   (execution_id, cause_code, policy_code, operation_code, sweep_class, lane, cursor_step, blocking_code, observed, limit_value, condition)
  VALUES (ex.execution_id, cause, pol.policy_code, ex.operation_code, it->>'classification', it->>'lane', it->>'next_step', it->>'blocking_code',
   obs, lim, jsonb_build_object('rule', rule, 'observed_hours', round(extract(epoch FROM obs)/3600.0, 1), 'limit_hours', round(extract(epoch FROM lim)/3600.0, 1),
    'queued_since', CASE WHEN cause = 'DISPATCH_UNCLAIMED' THEN queued_since END, 'last_progress_at', greatest(ex.updated_at, ex.started_at)) || CASE WHEN recovery0 IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('transport_recovery',recovery0) END)
  ON CONFLICT DO NOTHING;
  CONTINUE WHEN NOT FOUND;
  UPDATE private.lf_harness_dispatch_v1 q SET status = 'SUPERSEDED', closed_at = now_ts
   WHERE q.execution_id = ex.execution_id AND q.status IN ('QUEUED', 'CLAIMED')
    AND (recovery0 IS NULL OR q.dispatch_id IS DISTINCT FROM queued_id);
  n := n + 1; by_cause := by_cause || jsonb_build_object(cause, coalesce((by_cause->>cause)::int, 0) + 1);
  out := out || jsonb_build_object('execution_id', ex.execution_id, 'cause_code', cause, 'rule', rule,
   'observed_hours', round(extract(epoch FROM obs)/3600.0, 1), 'limit_hours', round(extract(epoch FROM lim)/3600.0, 1), 'lane', it->>'lane',
   'next_action',coalesce(recovery0->>'next_action','RECONCILE_EXISTING_ESCALATION_NO_AUTOREPLAY'));
 END LOOP;
 RETURN jsonb_build_object('schema_version', 'LF_HARNESS_DEADLINE_JUDGE_V1', 'escalated', n, 'by_cause', by_cause, 'items', out);
END $function$;
CREATE OR REPLACE FUNCTION private.lf_p5_dispatch_claim_v1(p_lane text, p_owner text, p_execution_id text, p_external boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE d private.lf_harness_dispatch_v1; plan jsonb; order0 jsonb; out0 jsonb; execution_status text; recovery0 jsonb; escalation0 bigint;
BEGIN
 IF p_owner IS NULL OR p_owner !~ '^[A-Za-z0-9:._#-]{3,160}$' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','DISPATCH_OWNER_INVALID'); END IF;
 SELECT q.* INTO d FROM private.lf_harness_dispatch_v1 q
 JOIN public.lf_operation_execution e ON e.execution_id=q.execution_id
 AND ((p_external AND q.execution_id=p_execution_id AND private.lf_p5_enrolled_v1(q.execution_id))
   OR (NOT p_external AND NOT coalesce(private.lf_p5_enrolled_v1(q.execution_id),false)))
 WHERE q.status='QUEUED' AND (p_lane IS NULL OR q.lane=p_lane)
 AND NOT EXISTS (SELECT 1 FROM private.lf_harness_execution_deprecation_v1 dp WHERE dp.execution_id=q.execution_id)
 AND NOT EXISTS (SELECT 1 FROM private.lf_harness_execution_escalation_v1 x WHERE x.execution_id=q.execution_id AND x.resolved_at IS NULL
    AND NOT coalesce((
      NOT p_external AND x.cause_code='DISPATCH_UNCLAIMED'
      AND x.condition#>>'{transport_recovery,mode}'='EXACT_PINNED_OWNER_CONTINUATION'
      AND x.condition#>>'{transport_recovery,dispatch_id}'=q.dispatch_id::text
      AND x.condition#>>'{transport_recovery,cursor}'=q.cursor_step
      AND x.condition#>>'{transport_recovery,scope,owner}'=p_owner
      AND x.condition#>>'{transport_recovery,scope,lane}'=q.lane
      AND (x.condition#>>'{transport_recovery,deadline}')::timestamptz>clock_timestamp()
      AND x.condition#>'{transport_recovery,scope}'=private.lf_d07_recorded_step_scope_v1(q.execution_id)
      AND e.manifest->'read_only'='true'::jsonb AND e.manifest->'no_write'='true'::jsonb
      AND NOT (e.lease_owner IS NOT NULL AND coalesce(e.lease_expires_at>clock_timestamp(),false))
      AND private.lf_execution_cursor_v1(q.execution_id)->>'next_step'=q.cursor_step
      AND NOT EXISTS(SELECT 1 FROM private.lf_execution_transition_receipts_v1 r WHERE r.execution_id=q.execution_id AND r.step_id=q.cursor_step AND (r.decision_material ? 'd07_recovery' OR r.decision_material ? 'd07_step_recovery'))
      AND NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps z WHERE z.execution_id=q.execution_id AND z.step_id=q.cursor_step AND z.status ~ '^(BLOCKED|RETURN_TO_)')
      AND public.lf_harness_recovery_plan_v1(q.execution_id)->>'status'='PLANNED'
      AND public.lf_harness_recovery_plan_v1(q.execution_id)->>'cursor'=q.cursor_step
    ),false))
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
 -- Re-read exact escalation with locks before the claim; never resolve a
 -- historical or unrelated escalation. The ordinary D06 resume is unchanged.
 SELECT x.escalation_id,x.condition->'transport_recovery' INTO escalation0,recovery0
 FROM private.lf_harness_execution_escalation_v1 x WHERE x.execution_id=d.execution_id
 AND x.resolved_at IS NULL FOR UPDATE;
 IF FOUND THEN
   IF recovery0->>'mode' IS DISTINCT FROM 'EXACT_PINNED_OWNER_CONTINUATION'
    OR recovery0->>'dispatch_id' IS DISTINCT FROM d.dispatch_id::text
    OR recovery0->>'cursor' IS DISTINCT FROM d.cursor_step
    OR recovery0#>>'{scope,owner}' IS DISTINCT FROM p_owner
    OR recovery0#>>'{scope,lane}' IS DISTINCT FROM d.lane
    OR (recovery0->>'deadline')::timestamptz<=clock_timestamp()
    OR recovery0->'scope' IS DISTINCT FROM private.lf_d07_recorded_step_scope_v1(d.execution_id)
    OR private.lf_execution_cursor_v1(d.execution_id)->>'next_step' IS DISTINCT FROM d.cursor_step
    OR EXISTS(SELECT 1 FROM private.lf_execution_transition_receipts_v1 r WHERE r.execution_id=d.execution_id AND r.step_id=d.cursor_step AND (r.decision_material ? 'd07_recovery' OR r.decision_material ? 'd07_step_recovery'))
    OR EXISTS(SELECT 1 FROM public.lf_operation_execution_steps z WHERE z.execution_id=d.execution_id AND z.step_id=d.cursor_step AND z.status ~ '^(BLOCKED|RETURN_TO_)') THEN
      RETURN jsonb_build_object('outcome','BLOCKED','code','ESCALATION_RECOVERY_AUTHORITY_CHANGED','action','Reconcile exact cursor and owner; keep history.');
   END IF;
   plan:=public.lf_harness_recovery_plan_v1(d.execution_id);
   IF plan->>'status' IS DISTINCT FROM 'PLANNED' OR plan->>'cursor' IS DISTINCT FROM d.cursor_step THEN
      RETURN jsonb_build_object('outcome','BLOCKED','code','ESCALATION_RECOVERY_PLAN_UNAVAILABLE','action','Recover canonical plan without changing the cursor.');
   END IF;
 END IF;
 UPDATE private.lf_harness_dispatch_v1 SET status='CLAIMED',claimed_by=p_owner,claimed_at=clock_timestamp() WHERE dispatch_id=d.dispatch_id;
 IF escalation0 IS NULL AND to_regprocedure('public.lf_harness_recovery_plan_v1(text)') IS NOT NULL THEN
  BEGIN plan := public.lf_harness_recovery_plan_v1(d.execution_id); EXCEPTION WHEN OTHERS THEN plan := jsonb_build_object('status','UNAVAILABLE'); END;
 END IF;
 IF escalation0 IS NOT NULL THEN
   UPDATE private.lf_harness_execution_escalation_v1 x
    SET resolved_at=clock_timestamp(),resolved_by=p_owner,
        resolution_evidence=jsonb_build_object('disposition','ORIGINAL_DISPATCH_CLAIMED','execution_id',d.execution_id,
          'dispatch_id',d.dispatch_id,'cursor',d.cursor_step,'owner',p_owner,'scope',recovery0->'scope',
          'next_action','CONTINUE_D06_EXISTING_CURSOR','effect_authority',false)
    WHERE x.escalation_id=escalation0 AND x.execution_id=d.execution_id AND x.resolved_at IS NULL;
   IF NOT FOUND THEN RAISE EXCEPTION 'ESCALATION_RECOVERY_CONCURRENT_CHANGE'; END IF;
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
CREATE OR REPLACE FUNCTION public.lf_harness_dispatch_status_v1()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT jsonb_build_object('schema_version','LF_HARNESS_DISPATCH_STATUS_V1',
  'queue',(SELECT coalesce(jsonb_object_agg(k,n),'{}'::jsonb) FROM (SELECT lane||':'||status k,count(*) n FROM private.lf_harness_dispatch_v1
     WHERE status IN ('QUEUED','CLAIMED') GROUP BY 1) q),
  'unresolved_escalation_count',(SELECT count(*) FROM private.lf_harness_execution_escalation_v1 x
    JOIN public.lf_operation_execution e USING(execution_id) WHERE x.resolved_at IS NULL AND e.status='IN_PROGRESS'
    AND NOT EXISTS(SELECT 1 FROM private.lf_harness_execution_deprecation_v1 d WHERE d.execution_id=x.execution_id)),
  'escalation_actions',(SELECT coalesce(jsonb_agg(to_jsonb(q) ORDER BY q.escalation_id),'[]'::jsonb) FROM
    (SELECT x.escalation_id,x.execution_id,x.cursor_step,x.cause_code,
       CASE WHEN x.condition#>>'{transport_recovery,mode}'='EXACT_PINNED_OWNER_CONTINUATION'
          AND (x.condition#>>'{transport_recovery,deadline}')::timestamptz>clock_timestamp()
          AND EXISTS (SELECT 1 FROM private.lf_harness_dispatch_v1 d WHERE d.execution_id=x.execution_id AND d.status='QUEUED'
          AND d.dispatch_id::text=x.condition#>>'{transport_recovery,dispatch_id}')
       THEN 'CLAIM_ORIGINAL_DISPATCH_THEN_D06' ELSE 'RECONCILE_EXISTING_ESCALATION_NO_AUTOREPLAY' END AS next_action
       FROM private.lf_harness_execution_escalation_v1 x JOIN public.lf_operation_execution e USING(execution_id)
       WHERE x.resolved_at IS NULL AND e.status='IN_PROGRESS'
       AND NOT EXISTS(SELECT 1 FROM private.lf_harness_execution_deprecation_v1 d WHERE d.execution_id=x.execution_id)
       ORDER BY x.escalation_id LIMIT 100) q),
  'last_tick',(SELECT to_jsonb(t) FROM private.lf_harness_dispatch_ticks_v1 t ORDER BY tick_id DESC LIMIT 1),
  'config',(SELECT to_jsonb(c)-'config_id' FROM private.lf_harness_dispatch_config_v1 c WHERE config_id=1)) $function$;
-- QUALIFIED_CANDIDATE_END
COMMIT;
