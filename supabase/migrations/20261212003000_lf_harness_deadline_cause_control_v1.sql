-- Deadline-and-cause control for the harness (owner decision 2026-12-12), for open runs that are not deprecated.
-- Deadlines and causes are data. A fixed ceiling in the table's CHECK caps every deadline and never adjusts itself.
-- When a deadline passes, the harness stops re-queuing the run and records the exact condition that failed.
-- The run itself (public.lf_operation_execution) is never updated, so none of its triggers fire.
-- An escalation can only be closed with evidence; once closed, the run goes back to the normal sweep.

CREATE TABLE private.lf_harness_escalation_cause_v1 (
  cause_code     text PRIMARY KEY,
  sweep_class    text UNIQUE,           -- sweep class this cause explains when the idle deadline passes; NULL = queue-level cause
  condition_es   text NOT NULL,         -- the exact condition that failed
  next_action_es text NOT NULL,         -- what clears it
  owner_kind     text NOT NULL CHECK (owner_kind IN ('HUMAN', 'HARNESS_OWNER', 'PROFILE_OWNER')),
  active         boolean NOT NULL DEFAULT true
);
INSERT INTO private.lf_harness_escalation_cause_v1 (cause_code, sweep_class, condition_es, next_action_es, owner_kind) VALUES
 ('DISPATCH_UNCLAIMED', NULL,
  'La ejecucion esta en cola y ningun worker de su carril la tomo dentro del plazo.',
  'Activar o declarar un consumidor para ese carril, o reasignar el carril de la ejecucion.', 'HARNESS_OWNER'),
 ('NO_PROGRESS', 'RESUME_SAME_EXECUTION',
  'Era reanudable y no avanzo ningun paso dentro del plazo.',
  'Revisar por que el worker la toma y la suelta sin avanzar el cursor.', 'HARNESS_OWNER'),
 ('STEP_CONTRACT_MISSING', 'NO_STEP_CONTRACT',
  'La operacion no tiene contrato de pasos, asi que el arnes no sabe cual es el siguiente.',
  'Registrar el contrato de pasos de la operacion.', 'PROFILE_OWNER'),
 ('STEP_BLOCKED', 'BLOCKED_ACCREDITED',
  'El siguiente paso esta bloqueado con un codigo acreditado y nadie lo resolvio dentro del plazo.',
  'Resolver el bloqueo indicado en blocking_code.', 'PROFILE_OWNER'),
 ('ADMISSION_EVIDENCE_MISSING', 'HISTORICAL_EVIDENCE_REQUIRED',
  'Falta la evidencia de admision para continuar.',
  'Aportar la evidencia de admision o deprecar la ejecucion.', 'HUMAN'),
 ('CLOSE_WITHOUT_EVIDENCE', 'CLOSE_PENDING',
  'Todos los pasos estan hechos, pero nadie la cerro con evidencia de cumplimiento.',
  'Cerrarla con la evidencia verificable de cumplimiento.', 'HARNESS_OWNER'),
 ('SUCCESSOR_NOT_CREATED', 'SUCCESSOR_REQUIRED',
  'Requiere una ejecucion sucesora y no se creo dentro del plazo.',
  'Crear la sucesora o cerrar esta ejecucion.', 'HARNESS_OWNER');

CREATE TABLE private.lf_harness_deadline_policy_v1 (
  policy_code    text PRIMARY KEY,
  lane           text,                  -- NULL = any lane
  operation_code text,                  -- NULL = any operation
  max_unclaimed  interval NOT NULL,     -- longest a run may wait in the queue with nobody taking it
  max_idle       interval NOT NULL,     -- longest a run may go without any progress
  applies_to_started_after timestamptz, -- NULL = every open run that is not deprecated
  active         boolean NOT NULL DEFAULT true,
  -- Fixed ceilings: data can tighten a deadline, never lift it past these.
  CONSTRAINT lf_harness_deadline_policy_v1_unclaimed_ceiling CHECK (max_unclaimed > interval '0' AND max_unclaimed <= interval '24 hours'),
  CONSTRAINT lf_harness_deadline_policy_v1_idle_ceiling CHECK (max_idle > interval '0' AND max_idle <= interval '72 hours'),
  CONSTRAINT lf_harness_deadline_policy_v1_scope UNIQUE NULLS NOT DISTINCT (lane, operation_code)
);
-- Starting point: the queue wait matches the existing claim TTL (2 hours); one day without progress.
INSERT INTO private.lf_harness_deadline_policy_v1 (policy_code, lane, operation_code, max_unclaimed, max_idle)
VALUES ('HARNESS_DEFAULT', NULL, NULL, interval '2 hours', interval '24 hours');

CREATE TABLE private.lf_harness_execution_escalation_v1 (
  escalation_id       bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  execution_id        text NOT NULL REFERENCES public.lf_operation_execution(execution_id),
  cause_code          text NOT NULL REFERENCES private.lf_harness_escalation_cause_v1(cause_code),
  policy_code         text NOT NULL REFERENCES private.lf_harness_deadline_policy_v1(policy_code),
  operation_code      text NOT NULL,
  sweep_class         text NOT NULL,
  lane                text,
  cursor_step         text,
  blocking_code       text,
  observed            interval NOT NULL,
  limit_value         interval NOT NULL,
  condition           jsonb NOT NULL,
  escalated_at        timestamptz NOT NULL DEFAULT clock_timestamp(),
  resolved_at         timestamptz,
  resolved_by         text,
  resolution_evidence jsonb,
  CONSTRAINT lf_harness_execution_escalation_v1_close_needs_evidence CHECK (
    (resolved_at IS NULL AND resolution_evidence IS NULL AND resolved_by IS NULL)
    OR (resolved_at IS NOT NULL AND resolved_by IS NOT NULL
        AND coalesce(jsonb_typeof(resolution_evidence), '') = 'object'
        AND coalesce(resolution_evidence, '{}'::jsonb) <> '{}'::jsonb))
);
CREATE UNIQUE INDEX lf_harness_execution_escalation_v1_open
  ON private.lf_harness_execution_escalation_v1 (execution_id) WHERE resolved_at IS NULL;

ALTER TABLE private.lf_harness_escalation_cause_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.lf_harness_deadline_policy_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.lf_harness_execution_escalation_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.lf_harness_escalation_cause_v1, private.lf_harness_deadline_policy_v1, private.lf_harness_execution_escalation_v1
  FROM PUBLIC, anon, authenticated, service_role;

-- Sweep: same body as live, plus runs with an open escalation are left out (and counted), like deprecated runs.
CREATE OR REPLACE FUNCTION public.lf_harness_continuity_sweep_v1(p_limit integer DEFAULT 500)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e record; cur jsonb; dec jsonb; blk_step text; blk_code text; cls text; items jsonb := '[]'::jsonb; counts jsonb := '{}'::jsonb;
BEGIN
 FOR e IN SELECT * FROM public.lf_operation_execution WHERE status='IN_PROGRESS'
   AND NOT EXISTS (SELECT 1 FROM private.lf_harness_execution_deprecation_v1 dx WHERE dx.execution_id=lf_operation_execution.execution_id)
   AND NOT EXISTS (SELECT 1 FROM private.lf_harness_execution_escalation_v1 ex WHERE ex.execution_id=lf_operation_execution.execution_id AND ex.resolved_at IS NULL)
   ORDER BY started_at LIMIT greatest(1,least(coalesce(p_limit,500),2000)) LOOP
  IF e.lease_owner IS NOT NULL AND e.lease_expires_at>clock_timestamp() THEN cls:='LEASE_LIVE'; cur:=NULL; dec:=NULL; blk_code:=NULL;
  ELSE
   cur := private.lf_execution_cursor_v1(e.execution_id);
   dec := public.lf_execution_continuation_decide_v1(e.execution_id);
   blk_step := NULL; blk_code := NULL;
   SELECT x.step_id,coalesce(x.evidence_payload->>'blocking_code',x.evidence_payload->>'code',x.status) INTO blk_step,blk_code
   FROM public.lf_operation_execution_steps x WHERE x.execution_id=e.execution_id
    AND (x.status ~ '^(BLOCKED|RETURN_TO_)' ) AND x.step_id=(cur->>'next_step') LIMIT 1;
   cls := CASE WHEN (cur->>'required')::int=0 THEN 'NO_STEP_CONTRACT'
    WHEN blk_step IS NOT NULL THEN 'BLOCKED_ACCREDITED'
    WHEN dec->>'code'='HISTORICAL_ADMISSION_EVIDENCE_REQUIRED' THEN 'HISTORICAL_EVIDENCE_REQUIRED'
    WHEN (cur->>'pending')::int=0 THEN 'CLOSE_PENDING'
    WHEN dec->>'decision'='SUCCESSOR_REQUIRED' THEN 'SUCCESSOR_REQUIRED'
    ELSE 'RESUME_SAME_EXECUTION' END;
  END IF;
  counts := counts||jsonb_build_object(cls,coalesce((counts->>cls)::int,0)+1);
  items := items||jsonb_build_object('execution_id',e.execution_id,'operation_code',e.operation_code,'classification',cls,
   'next_step',cur->>'next_step','pending',(cur->>'pending')::int,'admitted',CASE WHEN dec IS NOT NULL THEN (private.lf_execution_pin_current_v1(e.execution_id,'OPERATION_REVISION')).seq IS NOT NULL END,
   'continuity',dec->>'code','blocking_code',CASE WHEN cls='BLOCKED_ACCREDITED' THEN blk_code WHEN cls='HISTORICAL_EVIDENCE_REQUIRED' THEN dec->>'code' END,
   'lane',private.lf_execution_lane_v1(e.execution_id),
   'idle_hours',round(extract(epoch FROM clock_timestamp()-greatest(e.updated_at,e.started_at))/3600.0,1));
 END LOOP;
 RETURN jsonb_build_object('schema_version','LF_HARNESS_CONTINUITY_SWEEP_V1','at',clock_timestamp(),'counts',counts,'items',items,
   'deprecated_excluded',(SELECT count(*) FROM private.lf_harness_execution_deprecation_v1 dx JOIN public.lf_operation_execution ex USING (execution_id) WHERE ex.status='IN_PROGRESS'),
   'escalated_excluded',(SELECT count(*) FROM private.lf_harness_execution_escalation_v1 es JOIN public.lf_operation_execution ex USING (execution_id) WHERE ex.status='IN_PROGRESS' AND es.resolved_at IS NULL));
END $function$;

-- Judge: for each swept run without a live lease, apply the most specific active policy.
-- Queue wait past max_unclaimed -> DISPATCH_UNCLAIMED. Otherwise no progress past max_idle -> the cause of its sweep class.
-- It records the exact condition (observed vs limit) and closes the run's open queue rows so it stops being retried.
CREATE FUNCTION private.lf_harness_deadline_judge_v1(p_limit integer DEFAULT 500)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE sw jsonb; it jsonb; ex record; pol record; queued_since timestamptz; cause text; obs interval; lim interval; rule text;
        n int := 0; by_cause jsonb := '{}'::jsonb; out jsonb := '[]'::jsonb; now_ts timestamptz := clock_timestamp();
BEGIN
 sw := public.lf_harness_continuity_sweep_v1(p_limit);
 FOR it IN SELECT value FROM jsonb_array_elements(sw->'items') LOOP
  CONTINUE WHEN it->>'classification' = 'LEASE_LIVE';
  SELECT * INTO ex FROM public.lf_operation_execution WHERE execution_id = it->>'execution_id';
  SELECT * INTO pol FROM private.lf_harness_deadline_policy_v1 p
   WHERE p.active AND (p.lane IS NULL OR p.lane = it->>'lane') AND (p.operation_code IS NULL OR p.operation_code = ex.operation_code)
   ORDER BY (p.operation_code IS NULL), (p.lane IS NULL) LIMIT 1;
  CONTINUE WHEN NOT FOUND;
  CONTINUE WHEN pol.applies_to_started_after IS NOT NULL AND ex.started_at < pol.applies_to_started_after;
  queued_since := (SELECT q.created_at FROM private.lf_harness_dispatch_v1 q WHERE q.execution_id = ex.execution_id AND q.status = 'QUEUED');
  cause := NULL;
  IF queued_since IS NOT NULL AND now_ts - queued_since > pol.max_unclaimed THEN
   cause := 'DISPATCH_UNCLAIMED'; obs := now_ts - queued_since; lim := pol.max_unclaimed; rule := 'queued_unclaimed > max_unclaimed';
  ELSIF now_ts - greatest(ex.updated_at, ex.started_at) > pol.max_idle THEN
   SELECT c.cause_code INTO cause FROM private.lf_harness_escalation_cause_v1 c WHERE c.active AND c.sweep_class = it->>'classification';
   obs := now_ts - greatest(ex.updated_at, ex.started_at); lim := pol.max_idle; rule := 'no_progress > max_idle';
  END IF;
  CONTINUE WHEN cause IS NULL;
  INSERT INTO private.lf_harness_execution_escalation_v1
   (execution_id, cause_code, policy_code, operation_code, sweep_class, lane, cursor_step, blocking_code, observed, limit_value, condition)
  VALUES (ex.execution_id, cause, pol.policy_code, ex.operation_code, it->>'classification', it->>'lane', it->>'next_step', it->>'blocking_code',
   obs, lim, jsonb_build_object('rule', rule, 'observed_hours', round(extract(epoch FROM obs)/3600.0, 1), 'limit_hours', round(extract(epoch FROM lim)/3600.0, 1),
    'queued_since', CASE WHEN cause = 'DISPATCH_UNCLAIMED' THEN queued_since END, 'last_progress_at', greatest(ex.updated_at, ex.started_at)))
  ON CONFLICT DO NOTHING;
  CONTINUE WHEN NOT FOUND;
  UPDATE private.lf_harness_dispatch_v1 q SET status = 'SUPERSEDED', closed_at = now_ts
   WHERE q.execution_id = ex.execution_id AND q.status IN ('QUEUED', 'CLAIMED');
  n := n + 1; by_cause := by_cause || jsonb_build_object(cause, coalesce((by_cause->>cause)::int, 0) + 1);
  out := out || jsonb_build_object('execution_id', ex.execution_id, 'cause_code', cause, 'rule', rule,
   'observed_hours', round(extract(epoch FROM obs)/3600.0, 1), 'limit_hours', round(extract(epoch FROM lim)/3600.0, 1), 'lane', it->>'lane');
 END LOOP;
 RETURN jsonb_build_object('schema_version', 'LF_HARNESS_DEADLINE_JUDGE_V1', 'escalated', n, 'by_cause', by_cause, 'items', out);
END $function$;
REVOKE ALL ON FUNCTION private.lf_harness_deadline_judge_v1(integer) FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE private.lf_harness_dispatch_ticks_v1 ADD COLUMN escalated integer NOT NULL DEFAULT 0;

-- Tick: same body as live, plus the judge runs after stale claims are released and before enqueue.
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
 -- Release stale claims: the claimant is gone (no live lease) and the TTL passed. History is kept (SUPERSEDED).
 UPDATE private.lf_harness_dispatch_v1 d SET status='SUPERSEDED',closed_at=clock_timestamp()
 WHERE d.status='CLAIMED' AND d.claimed_at<clock_timestamp()-c.claim_ttl
 AND NOT EXISTS (SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=d.execution_id
   AND e.lease_expires_at IS NOT NULL AND e.lease_expires_at>clock_timestamp());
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
