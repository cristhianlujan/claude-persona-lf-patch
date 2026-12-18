-- A2: exact owner repair claim. Additive; no change to the general queue claim.
BEGIN;
CREATE FUNCTION public.lf_harness_dispatch_claim_exact_v1(
 p_execution_id text, p_dispatch_id bigint, p_lane text, p_owner text, p_order_receipt_sha256 text, p_repository text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; d private.lf_harness_dispatch_v1%ROWTYPE;
 owner0 private.lf_execution_pins_v1%ROWTYPE; order0 jsonb; carrier0 jsonb; recovery0 jsonb;
 failures jsonb := '[]'::jsonb; code0 text; action0 text; now0 timestamptz;
BEGIN
 -- Validate all independent input domains before locking or producing any effect.
 IF p_execution_id IS NULL OR p_execution_id !~ '^[A-Za-z0-9:._-]{3,200}$' THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('code','DISPATCH_EXACT_EXECUTION_INVALID','action','Recover the exact execution ID.'));
 END IF;
 IF p_dispatch_id IS NULL OR p_dispatch_id<1 OR p_dispatch_id>9007199254740991 THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('code','DISPATCH_EXACT_ID_INVALID','action','Recover the dispatch ID from the sealed order.'));
 END IF;
 IF p_lane IS NULL OR p_lane NOT IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('code','DISPATCH_EXACT_LANE_INVALID','action','Recover the authorized native lane.'));
 END IF;
 IF p_owner IS NULL OR p_owner !~ '^[A-Za-z0-9:._#-]{3,160}$' THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('code','DISPATCH_EXACT_OWNER_INVALID','action','Recover the pinned owner.'));
 END IF;
 IF p_order_receipt_sha256 IS NULL OR p_order_receipt_sha256 !~ '^[0-9a-f]{64}$' THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('code','DISPATCH_EXACT_RECEIPT_INVALID','action','Recover the canonical transition receipt.'));
 END IF;
 IF p_repository IS NULL OR p_repository !~ '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+
  RETURN jsonb_build_object('outcome','BLOCKED','code','DISPATCH_EXACT_INPUT_INVALID','action','Correct every invalid domain.','failures',failures,'effect_authority',false);
 END IF;
 -- Same lock order as D07 owner order; never select another execution.
 BEGIN
  SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE NOWAIT;
  IF NOT FOUND THEN
   RETURN jsonb_build_object('outcome','BLOCKED','code','DISPATCH_EXACT_EXECUTION_NOT_FOUND','action','Reconcile the existing execution; do not create another.','effect_authority',false);
  END IF;
  SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE dispatch_id=p_dispatch_id AND execution_id=p_execution_id FOR UPDATE NOWAIT;
  IF NOT FOUND THEN
   RETURN jsonb_build_object('outcome','BLOCKED','code','DISPATCH_EXACT_NOT_FOUND','action','Reconcile the exact queued order; never claim a different row.','effect_authority',false);
  END IF;
 EXCEPTION WHEN lock_not_available THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','DISPATCH_EXACT_BUSY','action','Reconsult this same order within its fixed deadline; do not select another row.','effect_authority',false);
 END;
 now0:=clock_timestamp();
 owner0:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
 order0:=private.lf_d07_ci_latest_v1(p_execution_id,d.cursor_step);
 recovery0:=order0->'order';
 carrier0:=recovery0->'carrier';
 IF e.lease_owner IS NOT NULL AND e.lease_expires_at>now0 THEN
  code0:='DISPATCH_EXACT_LEASE_LIVE'; action0:='Reconsult the same execution after the existing lease expires or is released, before the order deadline.';
 ELSIF d.lane IS DISTINCT FROM p_lane OR private.lf_execution_lane_v1(p_execution_id) IS DISTINCT FROM p_lane
  OR owner0.pin_key IS DISTINCT FROM p_lane OR owner0.pin_payload->>'owner' IS DISTINCT FROM p_owner
  OR owner0.pin_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_object('lane',p_lane,'owner',p_owner)) THEN
  code0:='DISPATCH_EXACT_LANE_OWNER_MISMATCH'; action0:='Recover the exact pinned owner/lane; do not transfer authority.';
 ELSIF e.status IS DISTINCT FROM 'IN_PROGRESS' OR (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NULL
  OR public.lf_execution_continuation_decide_v1(p_execution_id)->>'decision' IS DISTINCT FROM 'SAME_EXECUTION'
  OR private.lf_execution_cursor_v1(p_execution_id)->>'next_step' IS DISTINCT FROM d.cursor_step THEN
  code0:='DISPATCH_EXACT_ADMISSION_CHANGED'; action0:='Reconcile admission and the existing cursor; do not restart.';
 ELSIF order0->>'receipt_sha256' IS DISTINCT FROM p_order_receipt_sha256 OR recovery0->>'state' IS DISTINCT FROM 'DISPATCHED'
  OR recovery0->>'schema_version' IS DISTINCT FROM 'LF_D07_OWNER_REPAIR_ORDER_V1'
  OR recovery0->'effect_authority' IS DISTINCT FROM 'false'::jsonb
  OR carrier0->>'execution_id' IS DISTINCT FROM p_execution_id OR carrier0->>'step_id' IS DISTINCT FROM d.cursor_step
  OR carrier0->>'dispatch_id' IS DISTINCT FROM p_dispatch_id::text OR carrier0->>'lane' IS DISTINCT FROM p_lane
  OR carrier0->>'owner' IS DISTINCT FROM p_owner OR carrier0->>'owner_lane_sha256' IS DISTINCT FROM owner0.pin_sha256
  OR recovery0#>>'{source,expected_subject,repository}' IS DISTINCT FROM p_repository THEN
  code0:='DISPATCH_EXACT_ORDER_MISMATCH'; action0:='Read the latest sealed order and its receipt for this execution.';
 ELSIF (recovery0->>'deadline') IS NULL OR (recovery0->>'deadline')::timestamptz<=now0 THEN
  code0:='DISPATCH_EXACT_DEADLINE_EXPIRED'; action0:='Reconsult the canonical transition for the recorded expiry; preserve budget.';
 ELSIF d.status IS DISTINCT FROM 'QUEUED' AND NOT (d.status='CLAIMED' AND d.claimed_by IS NOT DISTINCT FROM p_owner) THEN
  code0:='DISPATCH_EXACT_NOT_CLAIMABLE'; action0:='Reconcile the exact queue row/owner; never claim a second row.';
 END IF;
 IF code0 IS NOT NULL THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code',code0,'action',action0,'execution_id',p_execution_id,'dispatch_id',p_dispatch_id,'effect_authority',false);
 END IF;
 -- Reuse the existing queue/lease fence. Repair of source code does not hold
 -- an operation write lease; a later effect still requires the existing lease.
 -- Idempotent readback for the exact already-claimed row, no renewed deadline.
 IF d.status='QUEUED' THEN
  UPDATE private.lf_harness_dispatch_v1 SET status='CLAIMED',claimed_by=p_owner,claimed_at=now0
   WHERE dispatch_id=p_dispatch_id AND execution_id=p_execution_id AND status='QUEUED' RETURNING * INTO d;
 END IF;
 RETURN jsonb_build_object('schema_version','LF_D07_EXACT_CLAIM_V1','outcome','CLAIMED','execution_id',d.execution_id,
   'dispatch_id',d.dispatch_id,'cursor_step',d.cursor_step,'lane',d.lane,'owner',d.claimed_by,'claimed_at',d.claimed_at,
   'repair_order',recovery0,'repair_order_receipt_sha256',order0->>'receipt_sha256','effect_authority',false,
   'resume',jsonb_build_object('execution_id',d.execution_id,'step_id',d.cursor_step,'event',carrier0->>'event',
    'event_id',carrier0->>'event_id','same_execution',true,'decide_with','lf_execution_transition_decide_v1',
    'ci_run_id',recovery0#>>'{source,expected_subject,run_id}','next_action','REPAIR_PUSH_AND_RECONSULT_VERIFIED_SUCCESSOR','approvals_transferred',false));
END $function$;
REVOKE ALL ON FUNCTION public.lf_harness_dispatch_claim_exact_v1(text,bigint,text,text,text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_harness_dispatch_claim_exact_v1(text,bigint,text,text,text,text) TO service_role;
COMMIT;
 THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('code','DISPATCH_EXACT_REPOSITORY_INVALID','action','Recover the verified OIDC repository.'));
 END IF;
 IF jsonb_array_length(failures)>0 THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','DISPATCH_EXACT_INPUT_INVALID','action','Correct every invalid domain.','failures',failures,'effect_authority',false);
 END IF;
 -- Same lock order as D07 owner order; never select another execution.
 BEGIN
  SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE NOWAIT;
  IF NOT FOUND THEN
   RETURN jsonb_build_object('outcome','BLOCKED','code','DISPATCH_EXACT_EXECUTION_NOT_FOUND','action','Reconcile the existing execution; do not create another.','effect_authority',false);
  END IF;
  SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE dispatch_id=p_dispatch_id AND execution_id=p_execution_id FOR UPDATE NOWAIT;
  IF NOT FOUND THEN
   RETURN jsonb_build_object('outcome','BLOCKED','code','DISPATCH_EXACT_NOT_FOUND','action','Reconcile the exact queued order; never claim a different row.','effect_authority',false);
  END IF;
 EXCEPTION WHEN lock_not_available THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','DISPATCH_EXACT_BUSY','action','Reconsult this same order within its fixed deadline; do not select another row.','effect_authority',false);
 END;
 now0:=clock_timestamp();
 owner0:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
 order0:=private.lf_d07_ci_latest_v1(p_execution_id,d.cursor_step);
 recovery0:=order0->'order';
 carrier0:=recovery0->'carrier';
 IF e.lease_owner IS NOT NULL AND e.lease_expires_at>now0 THEN
  code0:='DISPATCH_EXACT_LEASE_LIVE'; action0:='Reconsult the same execution after the existing lease expires or is released, before the order deadline.';
 ELSIF d.lane IS DISTINCT FROM p_lane OR private.lf_execution_lane_v1(p_execution_id) IS DISTINCT FROM p_lane
  OR owner0.pin_key IS DISTINCT FROM p_lane OR owner0.pin_payload->>'owner' IS DISTINCT FROM p_owner
  OR owner0.pin_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_object('lane',p_lane,'owner',p_owner)) THEN
  code0:='DISPATCH_EXACT_LANE_OWNER_MISMATCH'; action0:='Recover the exact pinned owner/lane; do not transfer authority.';
 ELSIF e.status IS DISTINCT FROM 'IN_PROGRESS' OR (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NULL
  OR public.lf_execution_continuation_decide_v1(p_execution_id)->>'decision' IS DISTINCT FROM 'SAME_EXECUTION'
  OR private.lf_execution_cursor_v1(p_execution_id)->>'next_step' IS DISTINCT FROM d.cursor_step THEN
  code0:='DISPATCH_EXACT_ADMISSION_CHANGED'; action0:='Reconcile admission and the existing cursor; do not restart.';
 ELSIF order0->>'receipt_sha256' IS DISTINCT FROM p_order_receipt_sha256 OR recovery0->>'state' IS DISTINCT FROM 'DISPATCHED'
  OR recovery0->>'schema_version' IS DISTINCT FROM 'LF_D07_OWNER_REPAIR_ORDER_V1'
  OR recovery0->'effect_authority' IS DISTINCT FROM 'false'::jsonb
  OR carrier0->>'execution_id' IS DISTINCT FROM p_execution_id OR carrier0->>'step_id' IS DISTINCT FROM d.cursor_step
  OR carrier0->>'dispatch_id' IS DISTINCT FROM p_dispatch_id::text OR carrier0->>'lane' IS DISTINCT FROM p_lane
  OR carrier0->>'owner' IS DISTINCT FROM p_owner OR carrier0->>'owner_lane_sha256' IS DISTINCT FROM owner0.pin_sha256 THEN
  code0:='DISPATCH_EXACT_ORDER_MISMATCH'; action0:='Read the latest sealed order and its receipt for this execution.';
 ELSIF (recovery0->>'deadline') IS NULL OR (recovery0->>'deadline')::timestamptz<=now0 THEN
  code0:='DISPATCH_EXACT_DEADLINE_EXPIRED'; action0:='Reconsult the canonical transition for the recorded expiry; preserve budget.';
 ELSIF d.status IS DISTINCT FROM 'QUEUED' AND NOT (d.status='CLAIMED' AND d.claimed_by=p_owner) THEN
  code0:='DISPATCH_EXACT_NOT_CLAIMABLE'; action0:='Reconcile the exact queue row/owner; never claim a second row.';
 END IF;
 IF code0 IS NOT NULL THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code',code0,'action',action0,'execution_id',p_execution_id,'dispatch_id',p_dispatch_id,'effect_authority',false);
 END IF;
 -- Reuse the existing queue/lease fence. Repair of source code does not hold
 -- an operation write lease; a later effect still requires the existing lease.
 -- Idempotent readback for the exact already-claimed row, no renewed deadline.
 IF d.status='QUEUED' THEN
  UPDATE private.lf_harness_dispatch_v1 SET status='CLAIMED',claimed_by=p_owner,claimed_at=now0
   WHERE dispatch_id=p_dispatch_id AND execution_id=p_execution_id AND status='QUEUED' RETURNING * INTO d;
 END IF;
 RETURN jsonb_build_object('schema_version','LF_D07_EXACT_CLAIM_V1','outcome','CLAIMED','execution_id',d.execution_id,
   'dispatch_id',d.dispatch_id,'cursor_step',d.cursor_step,'lane',d.lane,'owner',d.claimed_by,'claimed_at',d.claimed_at,
   'repair_order',recovery0,'repair_order_receipt_sha256',order0->>'receipt_sha256','effect_authority',false,
   'resume',jsonb_build_object('execution_id',d.execution_id,'step_id',d.cursor_step,'event',carrier0->>'event',
    'event_id',carrier0->>'event_id','same_execution',true,'decide_with','lf_execution_transition_decide_v1',
    'ci_run_id',recovery0#>>'{source,expected_subject,run_id}','next_action','REPAIR_PUSH_AND_RECONSULT_VERIFIED_SUCCESSOR','approvals_transferred',false));
END $function$;
REVOKE ALL ON FUNCTION public.lf_harness_dispatch_claim_exact_v1(text,bigint,text,text,text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_harness_dispatch_claim_exact_v1(text,bigint,text,text,text,text) TO service_role;
COMMIT;
