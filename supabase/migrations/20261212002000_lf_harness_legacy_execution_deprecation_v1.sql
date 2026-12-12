-- Deprecate legacy harness executions (owner decision 2026-12-11): they are not re-run and not deleted.
-- They stay in public.lf_operation_execution as history (status untouched, so no execution trigger fires),
-- and the harness sweep, dispatcher and audits stop picking them up.

CREATE TABLE private.lf_harness_execution_deprecation_v1 (
  execution_id          text PRIMARY KEY REFERENCES public.lf_operation_execution(execution_id),
  cohort                text NOT NULL,
  reason_code           text NOT NULL,
  reason_text           text NOT NULL,
  operation_code        text NOT NULL,
  status_at_deprecation text NOT NULL,
  last_activity_at      timestamptz NOT NULL,
  deprecated_at         timestamptz NOT NULL DEFAULT clock_timestamp(),
  deprecated_by         text NOT NULL DEFAULT current_user
);
ALTER TABLE private.lf_harness_execution_deprecation_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.lf_harness_execution_deprecation_v1 FROM PUBLIC, anon, authenticated, service_role;

-- Cohort: every open execution that has no live lease and was never admitted natively by the harness
-- (no OPERATION_REVISION pin). Natively admitted runs and runs with a live lease stay active.
INSERT INTO private.lf_harness_execution_deprecation_v1
  (execution_id, cohort, reason_code, reason_text, operation_code, status_at_deprecation, last_activity_at)
SELECT e.execution_id,
       'LEGACY_PRE_MODULAR_MONOLITH_20261211',
       'LEGACY_NOT_RERUN',
       'Ejecucion anterior a la nueva arquitectura (monolito modular). Decision del dueno: no se vuelve a correr ni se borra; queda como historico y fuera de los controles.',
       e.operation_code, e.status, greatest(e.updated_at, e.started_at)
FROM public.lf_operation_execution e
WHERE e.status = 'IN_PROGRESS'
  AND NOT (e.lease_owner IS NOT NULL AND e.lease_expires_at > clock_timestamp())
  AND (private.lf_execution_pin_current_v1(e.execution_id, 'OPERATION_REVISION')).seq IS NULL
ON CONFLICT (execution_id) DO NOTHING;

-- Their open dispatch rows are closed; history is kept (SUPERSEDED is an existing status).
UPDATE private.lf_harness_dispatch_v1 d
   SET status = 'SUPERSEDED', closed_at = clock_timestamp()
 WHERE d.status IN ('QUEUED', 'CLAIMED')
   AND EXISTS (SELECT 1 FROM private.lf_harness_execution_deprecation_v1 x WHERE x.execution_id = d.execution_id);

-- Open executions that controls and audits should look at: in progress and not deprecated.
CREATE VIEW private.lf_operation_execution_open_v1 WITH (security_invoker = true) AS
SELECT e.*
FROM public.lf_operation_execution e
WHERE e.status = 'IN_PROGRESS'
  AND NOT EXISTS (SELECT 1 FROM private.lf_harness_execution_deprecation_v1 x WHERE x.execution_id = e.execution_id);
REVOKE ALL ON private.lf_operation_execution_open_v1 FROM PUBLIC, anon, authenticated, service_role;

-- Sweep: same body as live, plus the exclusion and a top-level count of what was left out.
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
   'deprecated_excluded',(SELECT count(*) FROM private.lf_harness_execution_deprecation_v1 dx JOIN public.lf_operation_execution ex USING (execution_id) WHERE ex.status='IN_PROGRESS'));
END $function$;
