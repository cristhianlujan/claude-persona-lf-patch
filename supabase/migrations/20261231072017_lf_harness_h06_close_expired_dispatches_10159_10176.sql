-- Owner-directed retirement of the two expired, unclaimed offers.
-- Preserve the pinned owners, closed dispatches and recorded steps.
BEGIN;
DO $close$
DECLARE
 tr text; r record; e0 public.lf_operation_execution%ROWTYPE;
 x0 private.lf_harness_execution_escalation_v1%ROWTYPE;
 receipt jsonb; proof jsonb; verified integer:=0;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_harness_h06_close_expired_dispatches_10159_10176$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
  RAISE EXCEPTION 'H06_TRAIN_AUTHORITY_REQUIRED';
 END IF;

 FOR r IN SELECT * FROM (VALUES
  (77,10159,'EXEC-PROFILE-GATE2-68BD0EECB78239C9CC2D59E3',
   '6c76f8322c726e1bbd6e5082363aa5078ce3c56866be4606cf383b68e4b5e55a','4133630f03dde9c573daedf86dc2715cb373273988fe6438592ebf702f8175a4',
   '2026-12-30 01:22:26.63715+00'::timestamptz,'2026-12-31 01:30:00.232961+00'::timestamptz),
  (78,10176,'EXEC-PROFILE-GATE2-F5860C5FC1A64F584DD4111E',
   'f595059776eb23257cdb46d3c0aaa40cda769fd1ea382339076fa5727dabe3f9','44994a1a278d52733ac79927aa404295ab959467b2ede93bd16e009b0814887f',
   '2026-12-30 05:03:19.294936+00'::timestamptz,'2026-12-31 05:10:00.227134+00'::timestamptz)
 ) AS subjects(escalation_id,dispatch_id,execution_id,request_sha,owner_sha,last_update,closed_at)
 ORDER BY escalation_id LOOP
  SELECT * INTO STRICT e0 FROM public.lf_operation_execution
   WHERE execution_id=r.execution_id AND operation_code='EJECUCION_PERFIL_LF' FOR UPDATE;
  SELECT * INTO STRICT x0 FROM private.lf_harness_execution_escalation_v1
   WHERE escalation_id=r.escalation_id AND execution_id=r.execution_id
     AND cause_code='DISPATCH_UNCLAIMED' AND cursor_step='input_validate' AND lane='GPT_NATIVE' FOR UPDATE;
  IF e0.status IS DISTINCT FROM 'IN_PROGRESS' OR e0.completed_at IS NOT NULL
    OR e0.updated_at IS DISTINCT FROM r.last_update OR e0.request_sha256 IS DISTINCT FROM r.request_sha
    OR e0.lease_owner IS NOT NULL OR e0.lease_expires_at IS NOT NULL
    OR x0.resolved_at IS NOT NULL OR x0.resolved_by IS NOT NULL OR x0.resolution_evidence IS NOT NULL
    OR x0.condition#>>'{transport_recovery,mode}' IS DISTINCT FROM 'EXACT_PINNED_OWNER_CONTINUATION'
    OR x0.condition#>>'{transport_recovery,dispatch_id}' IS DISTINCT FROM r.dispatch_id::text
    OR x0.condition#>>'{transport_recovery,scope,owner}' IS DISTINCT FROM r.execution_id
    OR x0.condition#>>'{transport_recovery,scope,owner_lane_sha256}' IS DISTINCT FROM r.owner_sha
    OR x0.condition#>>'{transport_recovery,scope,request_sha256}' IS DISTINCT FROM r.request_sha
    OR (x0.condition#>>'{transport_recovery,deadline}')::timestamptz IS DISTINCT FROM r.last_update+interval '24 hours'
    OR r.last_update+interval '24 hours' >= now()
    OR NOT EXISTS (SELECT 1 FROM private.lf_execution_pins_v1 p WHERE p.execution_id=r.execution_id
      AND p.pin_kind='OWNER_LANE' AND p.pin_key='GPT_NATIVE' AND p.pin_sha256=r.owner_sha
      AND p.pin_payload->>'owner'=r.execution_id)
    OR (SELECT count(*) FROM private.lf_harness_dispatch_v1 WHERE execution_id=r.execution_id)<>1
    OR NOT EXISTS (SELECT 1 FROM private.lf_harness_dispatch_v1 d WHERE d.execution_id=r.execution_id
       AND d.dispatch_id=r.dispatch_id AND d.status='SUPERSEDED' AND d.closed_at=r.closed_at
       AND d.claimed_by IS NULL AND d.claimed_at IS NULL AND d.cursor_step='input_validate' AND d.lane='GPT_NATIVE')
    OR EXISTS (SELECT 1 FROM private.lf_operation_execution_steps s WHERE s.execution_id=r.execution_id
       AND (s.step_id='input_validate' OR s.observed_at>=now()-interval '24 hours'))
    OR EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 a WHERE a.execution_id=r.execution_id
       AND a.step_id='input_validate')
    OR EXISTS (SELECT 1 FROM private.lf_harness_execution_deprecation_v1 WHERE execution_id=r.execution_id)
  THEN RAISE EXCEPTION 'H06_CLOSURE_SUBJECT_CHANGED:%',r.escalation_id; END IF;

  receipt:=public.lf_execution_mark_abandoned_v1(r.execution_id,'H06_OWNER_CLOSE_EXPIRED_UNCLAIMED_20261231');
  IF receipt->>'abandoned' IS DISTINCT FROM 'true' OR receipt->>'execution_id' IS DISTINCT FROM r.execution_id
    OR NOT EXISTS (SELECT 1 FROM public.lf_operation_execution WHERE execution_id=r.execution_id
       AND status='ABANDONED' AND completed_at IS NOT NULL AND lease_owner IS NULL AND lease_expires_at IS NULL)
  THEN RAISE EXCEPTION 'H06_ABANDON_READBACK_FAILED:%',r.escalation_id; END IF;
  proof:=jsonb_build_object('disposition','ABANDONED','execution_id',r.execution_id,
     'escalation_id',r.escalation_id,'dispatch_id',r.dispatch_id,'cause_code',x0.cause_code,
     'owner_decision','2026-12-31 Lima: cerrar sin recuperar','authority_execution_id',tr,
     'previous_status',e0.status,'previous_last_activity',e0.updated_at,'receipt',receipt);
  UPDATE private.lf_harness_execution_escalation_v1 SET resolved_at=clock_timestamp(),resolved_by=tr,resolution_evidence=proof
    WHERE escalation_id=r.escalation_id AND execution_id=r.execution_id AND resolved_at IS NULL;
  IF NOT FOUND OR NOT EXISTS (SELECT 1 FROM private.lf_harness_execution_escalation_v1 x
     WHERE x.escalation_id=r.escalation_id AND x.execution_id=r.execution_id AND x.resolved_by=tr
       AND x.resolved_at IS NOT NULL AND x.resolution_evidence=proof)
  THEN RAISE EXCEPTION 'H06_RESOLUTION_READBACK_FAILED:%',r.escalation_id; END IF;
  verified:=verified+1;
 END LOOP;
 IF verified<>2 THEN RAISE EXCEPTION 'H06_CLOSURE_INCOMPLETE'; END IF;
END $close$;
COMMIT;
