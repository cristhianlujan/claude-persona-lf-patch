-- A3: bridge observed recorded-step failure to exact D07 evidence repair. No effect authority.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_d07_recorded_step_recovery_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'D07_A3_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the exact authorized Train execution.'; END IF;
END $authority$;
DO $preflight$
DECLARE failures text[];
BEGIN
 SELECT array_agg(signature ORDER BY signature) INTO failures FROM (VALUES
  ('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)','a4d41ecc2ccddc6771fdc4dffbfcd0c7bb3009521cda2c6e1e87f67d2b0b9691'),
  ('public.lf_harness_dispatch_claim_exact_v1(text,bigint,text,text,text,text)','be4249632f9b61961b95db75b81c02229462b548737131d1bb820cfa6c421a86'),
  ('public.lf_harness_dispatch_enqueue_v1(integer)','aa5aef0461ea21e78ba9a028fb2504c17e86f1d8c62b91206bb80f3f82de6145'),
  ('private.lf_d07_ci_owner_order_v1(text,text,jsonb,jsonb,timestamp with time zone)','bf3d1d59b92840378800eea5770f0463b77abb5bcc8c48a8332184ca8812c143')
 ) v(signature,expected) LEFT JOIN pg_proc p ON p.oid=to_regprocedure(signature)
 WHERE encode(sha256(convert_to(p.prosrc,'UTF8')),'hex') IS DISTINCT FROM expected;
 IF failures IS NOT NULL THEN RAISE EXCEPTION 'D07_A3_PREDECESSOR_DRIFT:%',failures USING HINT='Reconcile exact production functions before replay.'; END IF;
END $preflight$;

-- Recorded-step D07 uses only real ledger failures, never a shadow denial alone.
CREATE FUNCTION private.lf_d07_recorded_step_latest_v1(p_execution_id text,p_step_id text)
RETURNS jsonb LANGUAGE sql STABLE SET search_path TO 'pg_catalog' AS $function$
 SELECT CASE WHEN r.receipt_sha256=private.lf_sha256_jsonb_v1(r.decision_material)
  THEN jsonb_build_object('receipt_sha256',r.receipt_sha256,'order',r.decision_material->'d07_step_recovery') END
 FROM private.lf_execution_transition_receipts_v1 r WHERE r.execution_id=p_execution_id
 AND r.step_id=p_step_id AND r.decision_material ? 'd07_step_recovery'
 ORDER BY r.seq DESC LIMIT 1
$function$;

CREATE FUNCTION private.lf_d07_recorded_step_scope_v1(p_execution_id text)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog' AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; parent0 public.lf_operation_execution%ROWTYPE;
 pin0 private.lf_execution_pins_v1%ROWTYPE; lane0 text; h jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.status NOT IN ('IN_PROGRESS','CONTROLLED_READ_ONLY_PASS') THEN RETURN NULL; END IF;
 lane0:=private.lf_execution_lane_v1(p_execution_id);
 pin0:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
 IF lane0 IN ('GPT_NATIVE','CLAUDE_NATIVE') AND pin0.pin_key=lane0
  AND pin0.pin_sha256=private.lf_sha256_jsonb_v1(jsonb_build_object('lane',lane0,'owner',pin0.pin_payload->>'owner'))
  AND (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NOT NULL
  AND public.lf_execution_continuation_decide_v1(p_execution_id)->>'decision'='SAME_EXECUTION'
  AND e.manifest->>'caller_repository'=e.target_repo AND nullif(e.manifest->>'caller_workflow_ref','') IS NOT NULL THEN
   RETURN jsonb_build_object('scope','RECORDED_EVIDENCE_ONLY','basis','PINNED_OWNER','lane',lane0,'owner',pin0.pin_payload->>'owner',
     'owner_lane_sha256',pin0.pin_sha256,'repository',e.target_repo,'workflow_ref',e.manifest->>'caller_workflow_ref','request_sha256',e.request_sha256);
 END IF;
 -- Historical server-created handoff: do not backfill pins, change the lane,
 -- attest a missing revision or confer effect authority. The verified original
 -- parent carrier can submit replacement evidence only through its recorder.
 h:=e.manifest->'profile_handoff';
 IF h->>'via' IS DISTINCT FROM 'SKILL_INVOKER' OR h->>'source_execution_id' IS DISTINCT FROM e.created_by_execution_id
  OR e.manifest->'runtime_enabled' IS DISTINCT FROM 'false'::jsonb
  OR e.manifest->'production_authorized' IS DISTINCT FROM 'false'::jsonb
  OR e.manifest->'production_impact' IS DISTINCT FROM 'false'::jsonb
  OR pin0.seq IS NOT NULL OR (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NOT NULL THEN RETURN NULL; END IF;
 SELECT * INTO parent0 FROM public.lf_operation_execution WHERE execution_id=e.created_by_execution_id;
 IF NOT FOUND OR parent0.status<>'IN_PROGRESS' OR parent0.execution_id=e.execution_id
  OR coalesce(parent0.manifest->>'executor_mode','') NOT IN ('GPT_NATIVE','CLAUDE_NATIVE')
  OR parent0.manifest->>'governed_caller_method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
  OR parent0.request_sha256 IS NULL OR e.request_sha256 IS DISTINCT FROM parent0.request_sha256
  OR e.target_repo IS DISTINCT FROM parent0.target_repo OR e.manifest->>'caller_repository' IS DISTINCT FROM e.target_repo
  OR parent0.manifest->>'caller_repository' IS DISTINCT FROM e.target_repo
  OR nullif(e.manifest->>'caller_workflow_ref','') IS NULL
  OR e.manifest->>'caller_workflow_ref' IS DISTINCT FROM parent0.manifest->>'caller_workflow_ref'
  OR NOT EXISTS (SELECT 1 FROM public.lf_skill_invocation_v1 i WHERE i.skill_run_id=h->>'skill_run_id'
    AND i.parent_execution_id=parent0.execution_id AND i.child_execution_id=e.execution_id AND i.status='COMPLETED'
    AND i.output->>'target_code'=e.target_code AND i.output->>'target_path'=e.target_path
    AND i.output->>'operacion_requerida'=e.operation_code AND i.output->'escribe'='false'::jsonb)
 THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('scope','RECORDED_EVIDENCE_ONLY','basis','ORIGINAL_GOVERNED_HANDOFF','lane',parent0.manifest->>'executor_mode',
  'owner',parent0.execution_id,'repository',e.target_repo,'workflow_ref',e.manifest->>'caller_workflow_ref',
  'request_sha256',e.request_sha256,'skill_run_id',h->>'skill_run_id');
END $function$;

-- The source is the unmodified D06 decision. Appended receipts bind the D07
-- state to it; the original normative verdict (including BLOCK) never changes.
CREATE FUNCTION private.lf_d07_recorded_step_append_v1(p_source private.lf_execution_transition_receipts_v1,p_order jsonb)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO 'pg_catalog' AS $function$
DECLARE m jsonb; h text;
BEGIN
 m:=p_source.decision_material||jsonb_build_object('d07_step_recovery',p_order);
 h:=private.lf_sha256_jsonb_v1(m);
 INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,stage,event,decision,codes,stage_context_state,
 stage_context_sha256,structural_receipt_sha256,normative_status,normative_reason,normative_calculation_digest,occurrence,receipt_sha256,decision_material)
 VALUES(p_source.execution_id,p_source.step_id,p_source.stage,p_source.event,p_source.decision,p_source.codes,p_source.stage_context_state,
 p_source.stage_context_sha256,p_source.structural_receipt_sha256,p_source.normative_status,p_source.normative_reason,
 p_source.normative_calculation_digest,p_source.occurrence,h,m);
 RETURN jsonb_build_object('receipt_sha256',h,'order',p_order);
END $function$;

CREATE FUNCTION public.lf_d07_recorded_step_recovery_v1(p_execution_id text,p_step_id text,p_source_receipt_sha256 text,
 p_repository text DEFAULT NULL,p_workflow_ref text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; s public.lf_operation_execution_steps%ROWTYPE;
 src private.lf_execution_transition_receipts_v1%ROWTYPE; d private.lf_harness_dispatch_v1%ROWTYPE;
 scope0 jsonb; prior jsonb; ord jsonb; attempt0 jsonb; state0 text; now0 timestamptz:=clock_timestamp();
 max_idle0 interval; limit0 int; used0 int; prior_limit int; deadline0 timestamptz; out0 jsonb; code0 text;
 failed0 boolean; clean0 boolean; bound0 jsonb; base0 jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 prior:=private.lf_d07_recorded_step_latest_v1(p_execution_id,p_step_id);
 ord:=prior->'order'; state0:=ord->>'state';
 SELECT * INTO src FROM private.lf_execution_transition_receipts_v1 r WHERE r.execution_id=p_execution_id AND r.step_id=p_step_id
  AND r.receipt_sha256=p_source_receipt_sha256 AND NOT (r.decision_material ? 'd07_step_recovery')
  AND r.receipt_sha256=private.lf_sha256_jsonb_v1(r.decision_material)
  AND r.decision_material#>>'{recorder_observation,mode}'='SHADOW'
  AND r.decision_material#>'{recorder_observation,applied}'='false'::jsonb
  AND r.decision_material->'effect_authority'='false'::jsonb
 ORDER BY r.seq DESC LIMIT 1;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO s FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id AND step_id=p_step_id;
 IF NOT FOUND OR s.evidence_payload->>'core_recorder' IS DISTINCT FROM 'lf_record_operation_step_core_v1' THEN RETURN NULL; END IF;
 attempt0:=s.evidence_payload->'attempt_history'->-1;
 SELECT to_jsonb(j) INTO bound0 FROM public.lf_operation_step_judge_bindings j
 WHERE j.operation_code=e.operation_code AND j.step_id=p_step_id AND j.step_order=s.step_order
 AND j.judge_code=s.evidence_payload->>'derived_by_judge' AND j.status='ACTIVE_ENFORCEMENT';
 failed0:=coalesce(s.status IN (bound0->>'blocked_result_value',bound0->>'return_result_value')
  AND attempt0->>'outcome' IN ('BLOCKED','RETURN') AND nullif(attempt0->>'code','') IS NOT NULL
  AND attempt0->>'evidence_ref'=s.evidence_ref,false);
 clean0:=coalesce(s.status=bound0->>'clean_result_value' AND s.evidence_payload#>'{trust_validation,valid}'='true'::jsonb,false);
 scope0:=private.lf_d07_recorded_step_scope_v1(p_execution_id);
 -- No new validation of the operation: only bind the existing decision,
 -- durable recorder result, cursor and previously authorized carrier.
 IF p_repository IS NOT NULL AND (scope0 IS NULL OR scope0->>'repository' IS DISTINCT FROM p_repository
  OR scope0->>'workflow_ref' IS DISTINCT FROM p_workflow_ref) THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','SOURCE_AUTHORITY_PROVENANCE_D07_DISPATCH_EXACT_ORDER_MISMATCH',
   'action','Recover the original authenticated carrier; do not transfer authority.','effect_authority',false);
 END IF;
 IF state0 IN ('OFFERED','DISPATCHED') AND (ord->>'deadline')::timestamptz<=now0 THEN
  UPDATE private.lf_harness_dispatch_v1 SET status='SUPERSEDED',closed_at=now0
   WHERE execution_id=p_execution_id AND dispatch_id=(ord->>'dispatch_id')::bigint AND status IN ('QUEUED','CLAIMED');
  RETURN private.lf_d07_recorded_step_append_v1(src,ord||jsonb_build_object('state','BLOCKED',
   'code','TIMEOUT_RETRY_D07_TRANSPORT_EXHAUSTED','action','Reconcile the original repair deadline; do not restart.'));
 END IF;
 IF state0='BLOCKED' THEN RETURN prior; END IF;
 IF scope0 IS NULL OR (scope0->>'basis'='ORIGINAL_GOVERNED_HANDOFF' AND s.created_by_execution_id IS DISTINCT FROM scope0->>'owner') THEN RETURN NULL; END IF;
 IF state0='DISPATCHED' AND clean0 AND src.event='RETRY' AND src.seq>(ord->>'source_seq')::bigint
  AND ord->'carrier'=scope0 AND private.lf_sha256_jsonb_v1(attempt0)=ord->>'attempt_sha256'
  AND p_repository IS NULL THEN
  UPDATE private.lf_harness_dispatch_v1 SET status='DONE',closed_at=now0
   WHERE execution_id=p_execution_id AND cursor_step=p_step_id AND dispatch_id=(ord->>'dispatch_id')::bigint
    AND status='CLAIMED' AND claimed_by=scope0->>'owner';
  IF FOUND THEN
   RETURN private.lf_d07_recorded_step_append_v1(src,ord||jsonb_build_object('state','STEP_REVALIDATED',
    'return_d06_receipt_sha256',src.receipt_sha256,'recorded_step_status',s.status,
    'revalidated_evidence_sha256',private.lf_sha256_jsonb_v1(s.evidence_payload),'normative_pass',src.decision='ALLOW'));
  END IF;
 END IF;
 IF NOT failed0 OR e.status<>'IN_PROGRESS' OR private.lf_execution_cursor_v1(p_execution_id)->>'next_step' IS DISTINCT FROM p_step_id
  OR (attempt0->>'at')::timestamptz<src.recorded_at
  OR src.seq IS DISTINCT FROM (SELECT max(r.seq) FROM private.lf_execution_transition_receipts_v1 r
   WHERE r.execution_id=p_execution_id AND r.step_id=p_step_id AND r.decision_material#>>'{recorder_observation,mode}'='SHADOW'
   AND NOT (r.decision_material ? 'd07_step_recovery'))
  OR src.decision NOT IN ('BLOCK','REPAIR') THEN RETURN NULL; END IF;
 IF state0='DISPATCHED' AND ord->>'source_d06_receipt_sha256'=src.receipt_sha256 THEN
  IF p_repository IS NULL THEN RETURN prior; END IF;
  RETURN public.lf_harness_dispatch_claim_exact_v1(p_execution_id,(ord->>'dispatch_id')::bigint,
   scope0->>'lane',scope0->>'owner',prior->>'receipt_sha256',p_repository);
 END IF;
 IF state0='OFFERED' AND ord->>'source_d06_receipt_sha256'=src.receipt_sha256 THEN
  IF p_repository IS NULL THEN RETURN prior; END IF;
 ELSE
  -- Reserve nothing at observation time. A distinct, real failed retry does not
  -- renew the first order's deadline or attempt budget.
  SELECT CASE WHEN config_value ~ '^[1-3]$' THEN config_value::integer END INTO limit0
   FROM plataforma.config_global WHERE scope='NUCLEO' AND config_key='D07_REPAIR_MAX_ATTEMPTS' AND value_status='REAL' AND value_type='INTEGER';
  SELECT coalesce(max((b->>'attempts_used')::int),0),min((b->>'max_attempts')::int) INTO used0,prior_limit
   FROM private.lf_execution_transition_receipts_v1 r
   CROSS JOIN LATERAL (VALUES(r.decision_material#>'{d07_step_recovery,budget}'),(r.decision_material#>'{d07_recovery,budget}')) v(b)
   WHERE r.execution_id=p_execution_id AND r.receipt_sha256=private.lf_sha256_jsonb_v1(r.decision_material) AND b IS NOT NULL;
  IF prior_limit IS NOT NULL AND limit0 IS NOT NULL THEN limit0:=least(limit0,prior_limit); END IF;
  SELECT max_idle INTO max_idle0 FROM private.lf_harness_deadline_policy_v1 pol
   WHERE pol.active AND (pol.applies_to_started_after IS NULL OR e.started_at>=pol.applies_to_started_after)
    AND (pol.lane IS NULL OR pol.lane=scope0->>'lane') AND (pol.operation_code IS NULL OR pol.operation_code=e.operation_code)
   ORDER BY (pol.operation_code IS NULL),(pol.lane IS NULL) LIMIT 1;
  IF limit0 IS NULL OR max_idle0 IS NULL OR max_idle0<=interval '0'
   OR e.manifest ? 'prior_recovery' OR EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 p WHERE p.execution_id=p_execution_id
     AND (p.pin_key LIKE 'native-external-repair:%' OR p.pin_key LIKE 'native-external-result:%')) THEN
    code0:='GOVERNANCE_APPROVAL_D07_BUDGET_UNATTESTED';
  ELSIF used0>=limit0 THEN code0:='TIMEOUT_RETRY_D07_REPAIR_BUDGET_EXHAUSTED'; END IF;
  deadline0:=least(src.recorded_at+max_idle0,coalesce((ord->>'deadline')::timestamptz,'infinity'::timestamptz));
  IF state0='DISPATCHED' AND src.seq>(ord->>'source_seq')::bigint THEN
   UPDATE private.lf_harness_dispatch_v1 SET status='DONE',closed_at=now0
    WHERE execution_id=p_execution_id AND cursor_step=p_step_id AND dispatch_id=(ord->>'dispatch_id')::bigint
     AND status='CLAIMED' AND claimed_by=scope0->>'owner';
   IF NOT FOUND THEN RETURN NULL; END IF;
  END IF;
  ord:=jsonb_build_object('schema_version','LF_D07_RECORDED_STEP_ORDER_V1','state',CASE WHEN code0 IS NULL THEN 'OFFERED' ELSE 'BLOCKED' END,
   'source_d06_receipt_sha256',src.receipt_sha256,'source_seq',src.seq,'carrier',scope0,'execution_id',p_execution_id,'step_id',p_step_id,
   'attempt_sha256',private.lf_sha256_jsonb_v1(attempt0),'recorded_step_status',s.status,'recorded_error',attempt0->>'code',
   'code',coalesce(code0,attempt0->>'code'),'action',CASE WHEN code0 IS NULL THEN
   'Reconcile the recorded rejection against its authoritative source; submit corrected evidence to the same step through the original governed recorder and revalidate D06.'
   ELSE 'Reconcile the recorded budget or deadline; do not restart or grant authority.' END,
   'budget',jsonb_build_object('max_attempts',limit0,'attempts_used',used0,'remaining',greatest(0,limit0-used0)),
   'deadline',deadline0,'effect_authority',false);
  prior:=private.lf_d07_recorded_step_append_v1(src,ord);
  IF p_repository IS NULL OR code0 IS NOT NULL THEN RETURN prior; END IF;
 END IF;
 -- Atomic exact claim: never expose a queued evidence order to general claim.
 IF ord->'carrier' IS DISTINCT FROM scope0 THEN RETURN NULL; END IF;
 IF coalesce(private.lf_d07_ci_latest_v1(p_execution_id,p_step_id)#>>'{order,state}','') IN ('DISPATCHED','DEFERRED') THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_NOT_CLAIMABLE',
   'action','Consume the existing CI order before claiming recorded evidence.','effect_authority',false);
 END IF;
 IF e.lease_owner IS NOT NULL AND e.lease_expires_at>now0 THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_LEASE_LIVE',
   'action','Reconsult the exact order when the current lease releases; preserve deadline and budget.','effect_authority',false);
 END IF;
 BEGIN
  SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_execution_id AND status IN ('QUEUED','CLAIMED') FOR UPDATE;
  IF NOT FOUND THEN
   INSERT INTO private.lf_harness_dispatch_v1(execution_id,operation_code,cursor_step,lane,classification)
    VALUES(p_execution_id,e.operation_code,p_step_id,scope0->>'lane','RESUME_SAME_EXECUTION') RETURNING * INTO d;
  END IF;
  IF d.cursor_step IS DISTINCT FROM p_step_id OR d.lane IS DISTINCT FROM scope0->>'lane'
    OR d.status IS DISTINCT FROM 'QUEUED' THEN RAISE EXCEPTION 'D07_RECORDED_QUEUE_CONFLICT'; END IF;
  SELECT coalesce(max((b->>'attempts_used')::int),0),min((b->>'max_attempts')::int) INTO used0,prior_limit
   FROM private.lf_execution_transition_receipts_v1 r
   CROSS JOIN LATERAL (VALUES(r.decision_material#>'{d07_step_recovery,budget}'),(r.decision_material#>'{d07_recovery,budget}')) v(b)
   WHERE r.execution_id=p_execution_id AND r.receipt_sha256=private.lf_sha256_jsonb_v1(r.decision_material) AND b IS NOT NULL;
  limit0:=least((ord#>>'{budget,max_attempts}')::int,prior_limit);
  IF limit0 IS NULL OR used0>=limit0 THEN RAISE EXCEPTION 'D07_RECORDED_BUDGET_EXHAUSTED'; END IF;
  used0:=used0+1;
  ord:=ord||jsonb_build_object('state','DISPATCHED','dispatch_id',d.dispatch_id,'budget',
    jsonb_build_object('max_attempts',limit0,'attempts_used',used0,'remaining',greatest(0,limit0-used0)));
  prior:=private.lf_d07_recorded_step_append_v1(src,ord);
  out0:=public.lf_harness_dispatch_claim_exact_v1(p_execution_id,d.dispatch_id,d.lane,scope0->>'owner',prior->>'receipt_sha256',p_repository);
  IF out0->>'outcome' IS DISTINCT FROM 'CLAIMED' THEN RAISE EXCEPTION 'D07_RECORDED_EXACT_CLAIM_REJECTED'; END IF;
 EXCEPTION WHEN OTHERS THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','DEPENDENCIES_D07_DISPATCH_EXACT_NOT_FOUND',
   'action','Reconcile the exact queue and order; no reservation committed.','effect_authority',false);
 END;
 RETURN out0;
END $function$;

REVOKE ALL ON FUNCTION private.lf_d07_recorded_step_latest_v1(text,text),private.lf_d07_recorded_step_scope_v1(text),
 private.lf_d07_recorded_step_append_v1(private.lf_execution_transition_receipts_v1,jsonb) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.lf_d07_recorded_step_recovery_v1(text,text,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_d07_recorded_step_recovery_v1(text,text,text,text,text) TO service_role;

CREATE OR REPLACE FUNCTION public.lf_harness_dispatch_claim_exact_v1(p_execution_id text, p_dispatch_id bigint, p_lane text, p_owner text, p_order_receipt_sha256 text, p_repository text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; d private.lf_harness_dispatch_v1%ROWTYPE;
 owner0 private.lf_execution_pins_v1%ROWTYPE; order0 jsonb; carrier0 jsonb; recovery0 jsonb;
 failures jsonb := '[]'::jsonb; code0 text; action0 text; now0 timestamptz; paths0 jsonb; contract_count integer; step_order0 jsonb; step_scope0 jsonb;
BEGIN
 -- Validate all independent input domains before locking or producing any effect.
 IF p_execution_id IS NULL OR p_execution_id !~ '^[A-Za-z0-9:._-]{3,200}$' THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('code','API_DATA_CONTRACT_D07_DISPATCH_EXACT_EXECUTION_INVALID','action','Recover the exact execution ID.'));
 END IF;
 IF p_dispatch_id IS NULL OR p_dispatch_id<1 OR p_dispatch_id>9007199254740991 THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('code','API_DATA_CONTRACT_D07_DISPATCH_EXACT_ID_INVALID','action','Recover the dispatch ID from the sealed order.'));
 END IF;
 IF p_lane IS NULL OR p_lane NOT IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('code','GOVERNANCE_APPROVAL_D07_DISPATCH_EXACT_LANE_INVALID','action','Recover the authorized native lane.'));
 END IF;
 IF p_owner IS NULL OR p_owner !~ '^[A-Za-z0-9:._#-]{3,160}$' THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('code','GOVERNANCE_APPROVAL_D07_DISPATCH_EXACT_OWNER_INVALID','action','Recover the pinned owner.'));
 END IF;
 IF p_order_receipt_sha256 IS NULL OR p_order_receipt_sha256 !~ '^[0-9a-f]{64}$' THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('code','API_DATA_CONTRACT_D07_DISPATCH_EXACT_RECEIPT_INVALID','action','Recover the canonical transition receipt.'));
 END IF;
 IF p_repository IS NULL OR p_repository !~ '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'
 THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('code','SOURCE_AUTHORITY_PROVENANCE_D07_DISPATCH_EXACT_REPOSITORY_INVALID','action','Recover the verified OIDC repository.'));
 END IF;
 IF jsonb_array_length(failures)>0 THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','API_DATA_CONTRACT_D07_DISPATCH_EXACT_INPUT_INVALID','action','Correct every invalid domain.','failures',failures,'effect_authority',false);
 END IF;
 -- Same lock order as D07 owner order; never select another execution.
 BEGIN
  SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE NOWAIT;
  IF NOT FOUND THEN
   RETURN jsonb_build_object('outcome','BLOCKED','code','DEPENDENCIES_D07_DISPATCH_EXACT_EXECUTION_NOT_FOUND','action','Reconcile the existing execution; do not create another.','effect_authority',false);
  END IF;
  SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE dispatch_id=p_dispatch_id AND execution_id=p_execution_id FOR UPDATE NOWAIT;
  IF NOT FOUND THEN
   RETURN jsonb_build_object('outcome','BLOCKED','code','DEPENDENCIES_D07_DISPATCH_EXACT_NOT_FOUND','action','Reconcile the exact queued order; never claim a different row.','effect_authority',false);
  END IF;
 EXCEPTION WHEN lock_not_available THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_BUSY','action','Reconsult this same order within its fixed deadline; do not select another row.','effect_authority',false);
 END;
 now0:=clock_timestamp();
 -- Typed recorded-evidence order. The CI branch below remains unchanged.
 step_order0:=private.lf_d07_recorded_step_latest_v1(p_execution_id,d.cursor_step);
 IF step_order0#>>'{order,dispatch_id}'=p_dispatch_id::text AND step_order0#>>'{order,state}'='DISPATCHED' THEN
  recovery0:=step_order0->'order'; step_scope0:=private.lf_d07_recorded_step_scope_v1(p_execution_id);
  IF e.lease_owner IS NOT NULL AND e.lease_expires_at>now0 THEN
   code0:='IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_LEASE_LIVE';
  ELSIF step_scope0 IS NULL OR d.lane IS DISTINCT FROM p_lane OR step_scope0->>'lane' IS DISTINCT FROM p_lane
   OR step_scope0->>'owner' IS DISTINCT FROM p_owner THEN
   code0:='GOVERNANCE_APPROVAL_D07_DISPATCH_EXACT_LANE_OWNER_MISMATCH';
  ELSIF e.status<>'IN_PROGRESS' OR private.lf_execution_cursor_v1(p_execution_id)->>'next_step' IS DISTINCT FROM d.cursor_step THEN
   code0:='FRESHNESS_INVALIDATION_D07_DISPATCH_EXACT_ADMISSION_CHANGED';
  ELSIF step_order0->>'receipt_sha256' IS DISTINCT FROM p_order_receipt_sha256 OR recovery0->'carrier' IS DISTINCT FROM step_scope0
   OR step_scope0->>'repository' IS DISTINCT FROM p_repository OR e.target_repo IS DISTINCT FROM p_repository
   OR recovery0->'effect_authority' IS DISTINCT FROM 'false'::jsonb THEN
   code0:='SOURCE_AUTHORITY_PROVENANCE_D07_DISPATCH_EXACT_ORDER_MISMATCH';
  ELSIF (recovery0->>'deadline')::timestamptz<=now0 THEN
   code0:='TIMEOUT_RETRY_D07_DISPATCH_EXACT_DEADLINE_EXPIRED';
  ELSIF d.status<>'QUEUED' AND NOT (d.status='CLAIMED' AND d.claimed_by=p_owner) THEN
   code0:='IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_NOT_CLAIMABLE';
  END IF;
  IF code0 IS NOT NULL THEN RETURN jsonb_build_object('outcome','BLOCKED','code',code0,
    'action','Reconcile the exact recorded-evidence order, cursor and original carrier; preserve budget.','effect_authority',false); END IF;
  IF d.status='QUEUED' THEN
   UPDATE private.lf_harness_dispatch_v1 SET status='CLAIMED',claimed_by=p_owner,claimed_at=now0
    WHERE dispatch_id=p_dispatch_id AND execution_id=p_execution_id AND status='QUEUED' RETURNING * INTO d;
  END IF;
  RETURN jsonb_build_object('schema_version','LF_D07_EXACT_CLAIM_V1','outcome','CLAIMED','execution_id',p_execution_id,
   'dispatch_id',d.dispatch_id,'cursor_step',d.cursor_step,'lane',d.lane,'owner',d.claimed_by,'claimed_at',d.claimed_at,
   'allowed_paths','[]'::jsonb,'repair_order',recovery0,'repair_order_receipt_sha256',p_order_receipt_sha256,'effect_authority',false,
   'resume',jsonb_build_object('execution_id',p_execution_id,'step_id',d.cursor_step,'same_execution',true,
   'next_action','CORRECT_EVIDENCE_AND_RECONSULT_SAME_GOVERNED_RECORDER','approvals_transferred',false));
 END IF;
 owner0:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
 order0:=private.lf_d07_ci_latest_v1(p_execution_id,d.cursor_step);
 recovery0:=order0->'order';
 carrier0:=recovery0->'carrier';
 IF e.lease_owner IS NOT NULL AND e.lease_expires_at>now0 THEN
  code0:='IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_LEASE_LIVE'; action0:='Reconsult the same execution after the existing lease expires or is released, before the order deadline.';
 ELSIF d.lane IS DISTINCT FROM p_lane OR private.lf_execution_lane_v1(p_execution_id) IS DISTINCT FROM p_lane
  OR owner0.pin_key IS DISTINCT FROM p_lane OR owner0.pin_payload->>'owner' IS DISTINCT FROM p_owner
  OR owner0.pin_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_object('lane',p_lane,'owner',p_owner)) THEN
  code0:='GOVERNANCE_APPROVAL_D07_DISPATCH_EXACT_LANE_OWNER_MISMATCH'; action0:='Recover the exact pinned owner/lane; do not transfer authority.';
 ELSIF e.status IS DISTINCT FROM 'IN_PROGRESS' OR (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NULL
  OR public.lf_execution_continuation_decide_v1(p_execution_id)->>'decision' IS DISTINCT FROM 'SAME_EXECUTION'
  OR private.lf_execution_cursor_v1(p_execution_id)->>'next_step' IS DISTINCT FROM d.cursor_step THEN
  code0:='FRESHNESS_INVALIDATION_D07_DISPATCH_EXACT_ADMISSION_CHANGED'; action0:='Reconcile admission and the existing cursor; do not restart.';
 ELSIF order0->>'receipt_sha256' IS DISTINCT FROM p_order_receipt_sha256 OR recovery0->>'state' IS DISTINCT FROM 'DISPATCHED'
  OR recovery0->>'schema_version' IS DISTINCT FROM 'LF_D07_OWNER_REPAIR_ORDER_V1'
  OR recovery0->'effect_authority' IS DISTINCT FROM 'false'::jsonb
  OR carrier0->>'execution_id' IS DISTINCT FROM p_execution_id OR carrier0->>'step_id' IS DISTINCT FROM d.cursor_step
  OR carrier0->>'dispatch_id' IS DISTINCT FROM p_dispatch_id::text OR carrier0->>'lane' IS DISTINCT FROM p_lane
  OR carrier0->>'owner' IS DISTINCT FROM p_owner OR carrier0->>'owner_lane_sha256' IS DISTINCT FROM owner0.pin_sha256
  OR recovery0#>>'{source,expected_subject,repository}' IS DISTINCT FROM p_repository
  OR e.target_repo IS DISTINCT FROM p_repository THEN
  code0:='SOURCE_AUTHORITY_PROVENANCE_D07_DISPATCH_EXACT_ORDER_MISMATCH'; action0:='Read the latest sealed order and its receipt for this execution.';
 ELSIF (recovery0->>'deadline') IS NULL OR (recovery0->>'deadline')::timestamptz<=now0 THEN
  code0:='TIMEOUT_RETRY_D07_DISPATCH_EXACT_DEADLINE_EXPIRED'; action0:='Reconsult the canonical transition for the recorded expiry; preserve budget.';
 ELSIF d.status IS DISTINCT FROM 'QUEUED' AND NOT (d.status='CLAIMED' AND d.claimed_by=p_owner) THEN
  code0:='IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_NOT_CLAIMABLE'; action0:='Reconcile the exact queue row/owner; never claim a second row.';
 END IF;
 IF code0 IS NULL THEN
  SELECT count(*) INTO contract_count FROM public.lf_operation_step_contracts
   WHERE operation_code=e.operation_code AND step_id=d.cursor_step AND status='ACTIVE';
  SELECT input_required->'allowed_paths' INTO paths0 FROM public.lf_operation_step_contracts
   WHERE operation_code=e.operation_code AND step_id=d.cursor_step AND status='ACTIVE' LIMIT 1;
  IF contract_count<>1 OR jsonb_typeof(paths0) IS DISTINCT FROM 'array' THEN
   code0:='GOVERNANCE_APPROVAL_D07_DISPATCH_EXACT_SCOPE_UNRESOLVED'; action0:='Recover the unique active step contract and its allowed_paths before correcting.';
  ELSIF jsonb_array_length(paths0)=0 OR EXISTS(SELECT 1 FROM jsonb_array_elements(paths0) v WHERE jsonb_typeof(v) IS DISTINCT FROM 'string' OR length(btrim(v#>>'{}'))=0) THEN
   code0:='GOVERNANCE_APPROVAL_D07_DISPATCH_EXACT_SCOPE_UNRESOLVED'; action0:='Recover the unique active step contract and its allowed_paths before correcting.';
  END IF;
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
   'allowed_paths',paths0,'repair_order',recovery0,'repair_order_receipt_sha256',order0->>'receipt_sha256','effect_authority',false,
   'resume',jsonb_build_object('execution_id',d.execution_id,'step_id',d.cursor_step,'event',carrier0->>'event',
    'event_id',carrier0->>'event_id','same_execution',true,'decide_with','lf_execution_transition_decide_v1',
    'ci_run_id',recovery0#>>'{source,expected_subject,run_id}','next_action','REPAIR_PUSH_AND_RECONSULT_VERIFIED_SUCCESSOR','approvals_transferred',false));
END $function$;

CREATE OR REPLACE FUNCTION public.lf_record_operation_step_core_v1(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text, p_expected_operation_code text, p_expected_target_type text, p_contract_status text, p_binding_status text, p_judge_status text, p_trust_validation jsonb, p_close_on_report_output boolean, p_recorder_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_execution public.lf_operation_execution%rowtype;
  v_registry public.lf_operation_registry%rowtype;
  v_step public.lf_operation_steps%rowtype;
  v_contract public.lf_operation_step_contracts%rowtype;
  v_binding public.lf_operation_step_judge_bindings%rowtype;
  v_judge public.lf_operation_judges%rowtype;
  v_existing public.lf_operation_execution_steps%rowtype;
  v_contract_count integer := 0;
  v_binding_count integer := 0;
  v_judge_count integer := 0;
  v_prior_missing integer := 0;
  v_prior_bad integer := 0;
  v_required_not_clean integer := 0;
  v_key text;
  v_missing_keys text[] := array[]::text[];
  v_blocking_codes jsonb := '[]'::jsonb;
  v_assertions jsonb := '[]'::jsonb;
  v_hard_fails jsonb := '[]'::jsonb;
  v_pass_if_norm jsonb := '[]'::jsonb;
  v_fail_if_norm jsonb := '[]'::jsonb;
  v_result_values_norm jsonb := '[]'::jsonb;
  v_missing_pass_items text[] := array[]::text[];
  v_triggered_fail_items text[] := array[]::text[];
  v_pass_item text;
  v_fail_item text;
  v_derived_result text;
  v_block_code text;
  v_block_details jsonb := '{}'::jsonb;
  v_payload jsonb;
  v_attempt_history jsonb := '[]'::jsonb;
  v_existing_retryable boolean := false;
  v_snapshot_steps jsonb;
  v_snapshot_applies boolean := false;
  v_snapshot_invalid boolean := false;
  v_route_guard jsonb;
  v_shadow_receipt jsonb; v_d07_recorded jsonb;
begin
  if p_execution_id is null or btrim(p_execution_id)='' or p_step_id is null or btrim(p_step_id)='' or p_actor_execution_id is null or btrim(p_actor_execution_id)='' then
    return jsonb_build_object('outcome','BLOCKED','code','STEP_IDENTITY_OR_ACTOR_MISSING','durable',false);
  end if;
  if p_step_id='init_execution' then return jsonb_build_object('outcome','BLOCKED','code','INIT_STEP_IMMUTABLE','durable',false); end if;
  if p_evidence_payload is null or jsonb_typeof(p_evidence_payload)<>'object' then return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_PAYLOAD_INVALID','durable',false); end if;
  if p_trust_validation is null
     or jsonb_typeof(p_trust_validation) is distinct from 'object'
     or not (p_trust_validation ? 'valid')
     or jsonb_typeof(p_trust_validation->'valid') is distinct from 'boolean' then
    return jsonb_build_object('outcome','BLOCKED','code','TRUST_VALIDATION_INVALID','durable',false);
  end if;

  select * into v_execution from public.lf_operation_execution where execution_id=p_execution_id for update;
  if not found or v_execution.operation_code<>p_expected_operation_code or v_execution.target_type<>p_expected_target_type then
    return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_IDENTITY_INVALID','durable',false);
  end if;
  if v_execution.status<>'IN_PROGRESS' and not (
    v_execution.operation_code='CREACION_PERFIL_LF' and p_expected_operation_code='CREACION_PERFIL_LF'
    and p_recorder_name='lf_record_creacion_perfil_step_v1' and p_step_id='report_output'
    and p_close_on_report_output is false and v_execution.status='CONTROLLED_READ_ONLY_PASS'
    and exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
      and e.step_id='close' and e.status='STEP_CLEAN_PASS')
  ) then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;

  if v_execution.operation_code='EJECUCION_ROUTER_LF' then
    p_trust_validation:=public.lf_router_execution_trust_validation_v1(
      p_execution_id,p_step_id,p_evidence_payload
    );
  end if;

  -- Frozen execution contract is authoritative when present. No silent fallback
  -- when a snapshot is malformed; legacy executions without a snapshot retain
  -- the original current-catalog behavior.
  v_snapshot_steps:=v_execution.manifest#>'{operation_policy_snapshots,PASS_POLICY,policy_payload,required_steps}';
  if v_snapshot_steps is not null then
    if jsonb_typeof(v_snapshot_steps)<>'array' or jsonb_array_length(v_snapshot_steps)=0 then
      return jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID','durable',false);
    end if;
    if exists (
      select 1 from jsonb_array_elements(v_snapshot_steps) a(value)
      where jsonb_typeof(a.value)<>'string' or nullif(btrim(a.value #>> '{}'),'') is null
    ) or (
      select count(*) from jsonb_array_elements_text(v_snapshot_steps)
    ) <> (
      select count(distinct value) from jsonb_array_elements_text(v_snapshot_steps) s(value)
    ) or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) s(value)
      where not exists (
        select 1 from public.lf_operation_steps os
        where os.operation_code=v_execution.operation_code and os.step_id=s.value
          and os.active and os.required
      )
    ) then
      return jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID','durable',false);
    end if;
    v_snapshot_applies:=true;
  end if;


  select * into v_registry from public.lf_operation_registry where operation_code=v_execution.operation_code;
  if not found or v_registry.applies_to_asset_type<>v_execution.target_type then return jsonb_build_object('outcome','BLOCKED','code','OPERATION_REGISTRY_TARGET_MISMATCH','durable',false); end if;

  select * into v_step from public.lf_operation_steps where operation_code=v_execution.operation_code and step_id=p_step_id and active is true;
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_NOT_ACTIVE','durable',false); end if;

  select count(*) into v_contract_count from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_contract_status;
  if v_contract_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_CONTRACT_NOT_EXACT','count',v_contract_count,'durable',false); end if;
  select * into v_contract from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_contract_status limit 1;

  select count(*) into v_binding_count from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_binding_status;
  if v_binding_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_BINDING_NOT_EXACT','count',v_binding_count,'durable',false); end if;
  select * into v_binding from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_binding_status limit 1;

  if v_execution.operation_code='CREACION_PERFIL_LF' then
  select count(*) into v_judge_count from public.lf_creator_pinned_judges_v1(p_execution_id) where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  else
  select count(*) into v_judge_count from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  end if;
  if v_judge_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_NOT_EXACT','count',v_judge_count,'durable',false); end if;
  if v_execution.operation_code='CREACION_PERFIL_LF' then
  select * into v_judge from public.lf_creator_pinned_judges_v1(p_execution_id) where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;
  else
  select * into v_judge from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;
  end if;

  select * into v_existing from public.lf_operation_execution_steps where execution_id=p_execution_id and step_order=v_step.step_order;
  if found and v_existing.step_id<>p_step_id then return jsonb_build_object('outcome','BLOCKED','code','STEP_ORDER_ALREADY_BOUND_TO_OTHER_STEP','durable',true); end if;
  if found then
    if v_existing.status=v_binding.clean_result_value
       and v_existing.evidence_ref is not distinct from p_evidence_ref
       and (
         (v_existing.evidence_payload - array[
           'step_result','derived_result','derived_by_judge','mini_judge_code','mini_judge_result',
           'missing_pass_items','triggered_fail_items','attempt_history','recorded_by_rpc','core_recorder',
           'trust_validation','assertions_checked','hard_fails_checked','caller_assertions_ignored',
           'blocking_findings','blocking_codes','return_to_worker_reasons','canonical_route_guard_receipt'
         ]::text[])
         is not distinct from
         (p_evidence_payload - array['assertions_checked','hard_fails_checked','caller_assertions_ignored','blocking_codes','canonical_route_guard_receipt']::text[])
       )
       and coalesce(v_existing.evidence_payload->'blocking_codes','[]'::jsonb)
           is not distinct from coalesce(p_evidence_payload->'blocking_codes','[]'::jsonb)
       and (v_existing.evidence_payload->'trust_validation') is not distinct from p_trust_validation
       and (p_trust_validation->'valid') is not distinct from 'true'::jsonb then
      return jsonb_build_object('outcome','STEP_RECORDED','replay',true,'step_id',p_step_id,'status',v_existing.status,'execution_status',v_execution.status);
    end if;
    if v_existing.status in (v_binding.blocked_result_value,v_binding.return_result_value) then
      v_existing_retryable:=true;
      if jsonb_typeof(v_existing.evidence_payload->'attempt_history')='array' then v_attempt_history:=v_existing.evidence_payload->'attempt_history'; end if;
    else
      return jsonb_build_object('outcome','BLOCKED','code','STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE','status',v_existing.status,'durable',true);
    end if;
  end if;

  -- A1: observe the official D06 transition before the legacy recorder
  -- evaluates/persists a new step attempt. No caller can select enforcement;
  -- replay, identity/contract guards, and all legacy outcomes remain unchanged.
  begin
    v_shadow_receipt:=public.lf_execution_transition_decide_v1(p_execution_id,p_step_id,
      case when v_existing_retryable then 'RETRY' else 'ENTER' end,
      '{"mode":"SHADOW"}'::jsonb,jsonb_build_object('evidence_payload',p_evidence_payload),'{}'::jsonb);
  exception when others then
    -- Observation cannot become a new execution gate. Do not present a missing
    -- receipt as PASS. Preserve a bounded diagnostic without payload or secrets.
    raise warning 'D06_A1_SHADOW_RECEIPT_UNAVAILABLE execution=% step=% sqlstate=%; action=RECONCILE_TRANSITION_RECEIPT_AND_REVALIDATE',p_execution_id,p_step_id,SQLSTATE;
  end;

  select count(*) into v_prior_missing
  from public.lf_operation_steps s
  where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    ))
    and coalesce(s.execution_order,s.step_order)<coalesce(v_step.execution_order,v_step.step_order)
    and not exists(select 1 from public.lf_operation_execution_steps es where es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id);

  select count(*) into v_prior_bad
  from public.lf_operation_steps s
  join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id
  left join public.lf_operation_step_judge_bindings pb on pb.operation_code=s.operation_code and pb.step_order=s.step_order and pb.step_id=s.step_id and pb.status=p_binding_status
  where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    ))
    and coalesce(s.execution_order,s.step_order)<coalesce(v_step.execution_order,v_step.step_order)
    and (pb.clean_result_value is null or es.status<>pb.clean_result_value);

  if v_prior_missing>0 or v_prior_bad>0 then
    v_block_code:='PRIOR_REQUIRED_STEP_NOT_CLEAN';
    v_block_details:=jsonb_build_object('prior_missing',v_prior_missing,'prior_bad',v_prior_bad);
  end if;

  if v_block_code is null and (p_trust_validation->'valid') is distinct from 'true'::jsonb then
    v_block_code:=coalesce(nullif(p_trust_validation->>'code',''),'TRUST_VALIDATION_FAILED');
    v_block_details:=coalesce(p_trust_validation->'details','{}'::jsonb);
  end if;

  if v_block_code is null then
    for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop
      if not (p_evidence_payload ? v_key) or p_evidence_payload->v_key is null or p_evidence_payload->v_key='null'::jsonb or (jsonb_typeof(p_evidence_payload->v_key)='string' and btrim(p_evidence_payload->>v_key)='') then
        v_missing_keys:=array_append(v_missing_keys,v_key);
      end if;
    end loop;
    if cardinality(v_missing_keys)>0 then
      v_block_code:='REQUIRED_EVIDENCE_MISSING';
      v_block_details:=jsonb_build_object('missing_keys',to_jsonb(v_missing_keys));
    end if;
  end if;

  if v_block_code is null
     and v_execution.operation_code='EJECUCION_ESTRATEGIA_LF'
     and p_step_id='pre_write_execution_binding_gate' then
    v_route_guard:=public.lf_strategy_canonical_route_guard_v1(
      p_execution_id,v_execution.operation_code,false
    );
    if coalesce((v_route_guard->>'valid')::boolean,false) is not true then
      v_block_code:=coalesce(nullif(v_route_guard->>'blocking_code',''),'CANONICAL_ROUTE_GUARD_FAILED');
      v_block_details:=jsonb_build_object(
        'route_guard',v_route_guard,
        'execution_id',p_execution_id,
        'step_id',p_step_id
      );
    end if;
  end if;

  if v_block_code is null and p_evidence_payload ? 'blocking_codes' then
    if jsonb_typeof(p_evidence_payload->'blocking_codes')<>'array' then v_block_code:='BLOCKING_CODES_INVALID';
    else v_blocking_codes:=p_evidence_payload->'blocking_codes'; if jsonb_array_length(v_blocking_codes)>0 then v_block_code:=coalesce(v_contract.blocking_code,'STEP_BLOCKED'); v_block_details:=jsonb_build_object('caller_blocking_codes',v_blocking_codes); end if; end if;
  end if;

  if jsonb_typeof(v_judge.result_values)='array' then v_result_values_norm:=v_judge.result_values;
  elsif jsonb_typeof(v_judge.result_values)='object' then select coalesce(jsonb_agg(value order by key),'[]'::jsonb) into v_result_values_norm from jsonb_each_text(v_judge.result_values) where value is not null and btrim(value)<>'';
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_RESULT_VALUES_SHAPE_INVALID','durable',false); end if;

  if jsonb_typeof(v_judge.pass_if)='array' then v_pass_if_norm:=v_judge.pass_if;
  elsif jsonb_typeof(v_judge.pass_if)='object' and jsonb_typeof(v_judge.pass_if->'pass_if')='array' then v_pass_if_norm:=v_judge.pass_if->'pass_if';
  elsif jsonb_typeof(v_judge.pass_if)='object' then select coalesce(jsonb_agg(key order by key),'[]'::jsonb) into v_pass_if_norm from jsonb_each(v_judge.pass_if) where value='true'::jsonb;
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_PASS_IF_SHAPE_INVALID','durable',false); end if;

  if jsonb_typeof(v_judge.fail_if)='array' then v_fail_if_norm:=v_judge.fail_if;
  elsif jsonb_typeof(v_judge.fail_if)='object' and jsonb_typeof(v_judge.fail_if->'fail_if')='array' then v_fail_if_norm:=v_judge.fail_if->'fail_if';
  elsif jsonb_typeof(v_judge.fail_if)='object' then select coalesce(jsonb_agg(key order by key),'[]'::jsonb) into v_fail_if_norm from jsonb_each(v_judge.fail_if) where value='true'::jsonb;
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_FAIL_IF_SHAPE_INVALID','durable',false); end if;

  if (p_trust_validation->'valid') is not distinct from 'true'::jsonb
     and not (p_trust_validation ? 'server_assertions') then
    return jsonb_build_object('outcome','BLOCKED','code','SERVER_ASSERTIONS_REQUIRED_FOR_VALID_TRUST','durable',false);
  end if;
  v_assertions:=coalesce(p_trust_validation->'server_assertions','[]'::jsonb);
  v_hard_fails:=coalesce(p_trust_validation->'server_hard_fails','[]'::jsonb);
  if jsonb_typeof(v_assertions)<>'array' or jsonb_typeof(v_hard_fails)<>'array' then
    if v_block_code is null then v_block_code:='JUDGE_EVIDENCE_ARRAYS_INVALID'; v_block_details:='{}'::jsonb; end if;
  end if;

  if v_block_code is null then
    for v_fail_item in select jsonb_array_elements_text(v_fail_if_norm) loop
      if exists(select 1 from jsonb_array_elements_text(v_hard_fails) hf where hf=v_fail_item) then v_triggered_fail_items:=array_append(v_triggered_fail_items,v_fail_item); end if;
    end loop;
    if cardinality(v_triggered_fail_items)>0 then
      v_block_code:='JUDGE_FAIL_CONDITION_TRIGGERED';
      v_block_details:=jsonb_build_object('triggered_fail_items',to_jsonb(v_triggered_fail_items));
    else
      for v_pass_item in select jsonb_array_elements_text(v_pass_if_norm) loop
        if not exists(select 1 from jsonb_array_elements_text(v_assertions) pa where pa=v_pass_item) then v_missing_pass_items:=array_append(v_missing_pass_items,v_pass_item); end if;
      end loop;
      if cardinality(v_missing_pass_items)>0 then v_derived_result:=v_binding.return_result_value; else v_derived_result:=v_binding.clean_result_value; end if;
    end if;
  end if;

  if v_block_code is not null then v_derived_result:=v_binding.blocked_result_value; end if;
  if not exists(select 1 from jsonb_array_elements_text(v_result_values_norm) rv where rv=v_derived_result) then return jsonb_build_object('outcome','BLOCKED','code','DERIVED_RESULT_NOT_ALLOWED_BY_JUDGE','derived_result',v_derived_result,'durable',false); end if;

  v_payload:=(p_evidence_payload - array['assertions_checked','hard_fails_checked','caller_assertions_ignored']::text[])
    || jsonb_build_object(
      'assertions_checked',v_assertions,
      'hard_fails_checked',v_hard_fails,
      'caller_assertions_ignored',true
    );
  if v_route_guard is not null then
    v_payload:=v_payload||jsonb_build_object('canonical_route_guard_receipt',v_route_guard);
  end if;
  for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop if not (v_payload ? v_key) then v_payload:=v_payload||jsonb_build_object(v_key,null); end if; end loop;

  if v_derived_result=v_binding.blocked_result_value then
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','BLOCKED','code',v_block_code,'evidence_ref',p_evidence_ref,'details',v_block_details));
    v_payload:=v_payload||jsonb_build_object('blocking_findings',jsonb_build_array(v_block_code),'blocking_codes',jsonb_build_array(v_block_code),'return_to_worker_reasons','[]'::jsonb);
  elsif v_derived_result=v_binding.return_result_value then
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','RETURN','code','JUDGE_PASS_CONDITIONS_INCOMPLETE','evidence_ref',p_evidence_ref,'details',jsonb_build_object('missing_pass_items',to_jsonb(v_missing_pass_items))));
    v_payload:=v_payload||jsonb_build_object('blocking_findings','[]'::jsonb,'blocking_codes','[]'::jsonb,'return_to_worker_reasons',to_jsonb(v_missing_pass_items));
  else
    v_payload:=v_payload||jsonb_build_object('blocking_findings','[]'::jsonb,'blocking_codes','[]'::jsonb,'return_to_worker_reasons','[]'::jsonb);
  end if;

  v_payload:=v_payload||jsonb_build_object('step_result',v_derived_result,'derived_result',v_derived_result,'derived_by_judge',v_binding.judge_code,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_derived_result,'missing_pass_items',to_jsonb(v_missing_pass_items),'triggered_fail_items',to_jsonb(v_triggered_fail_items),'attempt_history',v_attempt_history,'recorded_by_rpc',p_recorder_name,'core_recorder','lf_record_operation_step_core_v1','trust_validation',p_trust_validation);

  if v_existing_retryable then
    update public.lf_operation_execution_steps set status=v_derived_result,evidence_ref=p_evidence_ref,evidence_payload=v_payload,notes='Retry persisted transactionally by operation-neutral recorder core.' where execution_id=p_execution_id and step_order=v_step.step_order and step_id=p_step_id;
  else
    insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
    values(p_execution_id,v_step.step_order,p_step_id,v_derived_result,p_evidence_ref,v_payload,'Recorded transactionally by operation-neutral recorder core.',p_actor_execution_id);
  end if;

  -- A3: observe the durable outcome, not a shadow denial on a clean step.
  begin
    if v_shadow_receipt->>'receipt_sha256' is not null then
      v_d07_recorded:=public.lf_d07_recorded_step_recovery_v1(p_execution_id,p_step_id,v_shadow_receipt->>'receipt_sha256');
    end if;
  exception when others then
    raise warning 'D07_RECORDED_STEP_ORDER_UNAVAILABLE execution=% step=% sqlstate=%; action=RECONCILE_D06_AND_DURABLE_STEP',p_execution_id,p_step_id,SQLSTATE;
  end;

  if v_derived_result=v_binding.clean_result_value and p_close_on_report_output and p_step_id='report_output' then
    select count(*) into v_required_not_clean
    from public.lf_operation_steps s
    left join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id
    left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_order=s.step_order and b.step_id=s.step_id and b.status=p_binding_status
    where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    )) and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);
    if v_required_not_clean>0 then raise exception 'OPERATION_COMPLETION_NOT_CLEAN execution=% required_not_clean=%',p_execution_id,v_required_not_clean; end if;
    update public.lf_operation_execution set status='COMPLETED',completed_at=coalesce(completed_at,now()),manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('operation_closed',true,'next_gate',coalesce(p_evidence_payload->'next_gate',manifest->'next_gate')),updated_by_execution_id=p_actor_execution_id,updated_at=now() where execution_id=p_execution_id and status='IN_PROGRESS';
  end if;

  return jsonb_build_object('outcome',case when v_derived_result=v_binding.clean_result_value then 'STEP_RECORDED' when v_derived_result=v_binding.return_result_value then 'RETURN_TO_ROUTER' else 'BLOCKED' end,'replay',false,'execution_id',p_execution_id,'operation_code',v_execution.operation_code,'step_id',p_step_id,'step_order',v_step.step_order,'execution_order',v_step.execution_order,'status',v_derived_result,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_derived_result,'next_gate',v_contract.next_if_pass,'resumed_from_blocked',v_existing_retryable,'prior_attempt_count',jsonb_array_length(v_attempt_history),'code',v_block_code)||case when v_d07_recorded is not null then jsonb_build_object('d07_step_recovery',v_d07_recorded) else '{}'::jsonb end;
end;
$function$;

CREATE OR REPLACE FUNCTION public.lf_harness_dispatch_enqueue_v1(p_limit integer DEFAULT 500)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE sw jsonb; it jsonb; n int := 0; s int := 0; due record; expired int:=0; rr jsonb;
BEGIN
 -- The existing dispatch sweep closes elapsed D07 orders through the same recorder.
 FOR due IN SELECT DISTINCT ON (r.execution_id,r.step_id) r.execution_id,r.step_id,r.event,r.occurrence,r.decision_material
   FROM private.lf_execution_transition_receipts_v1 r JOIN public.lf_operation_execution e USING(execution_id)
   WHERE e.status='IN_PROGRESS' AND r.decision_material ? 'd07_recovery'
   AND r.receipt_sha256=private.lf_sha256_jsonb_v1(r.decision_material)
   AND private.lf_d07_ci_latest_v1(r.execution_id,r.step_id)->>'receipt_sha256'=r.receipt_sha256
   AND r.decision_material#>>'{d07_recovery,state}' IN ('DISPATCHED','DEFERRED')
   AND (r.decision_material#>>'{d07_recovery,deadline}')::timestamptz<=clock_timestamp()
   ORDER BY r.execution_id,r.step_id,r.seq DESC LIMIT greatest(1,least(coalesce(p_limit,500),500))
 LOOP
   rr:=public.lf_execution_transition_decide_v1(due.execution_id,due.step_id,due.event,
     jsonb_build_object('event_id',due.occurrence->>'event_id','authority_receipt_ref',due.occurrence->>'authority_receipt_ref',
       'request_sha256',due.occurrence->>'request_sha256'),'{}'::jsonb,'{}'::jsonb);
   IF rr->>'decision'='BLOCK' AND rr#>>'{d07_recovery,state}'='BLOCKED' THEN expired:=expired+1; END IF;
 END LOOP;
 -- Reuse the existing sweep for the fixed recorded-evidence deadline.
 FOR due IN SELECT r.execution_id,r.step_id,r.decision_material FROM private.lf_execution_transition_receipts_v1 r
   WHERE r.decision_material ? 'd07_step_recovery'
   AND private.lf_d07_recorded_step_latest_v1(r.execution_id,r.step_id)->>'receipt_sha256'=r.receipt_sha256
   AND r.decision_material#>>'{d07_step_recovery,state}' IN ('OFFERED','DISPATCHED')
   AND (r.decision_material#>>'{d07_step_recovery,deadline}')::timestamptz<=clock_timestamp()
   ORDER BY r.seq LIMIT greatest(1,least(coalesce(p_limit,500),500))
 LOOP
   rr:=public.lf_d07_recorded_step_recovery_v1(due.execution_id,due.step_id,
    due.decision_material#>>'{d07_step_recovery,source_d06_receipt_sha256}');
   IF rr#>>'{order,state}'='BLOCKED' THEN expired:=expired+1; END IF;
 END LOOP;
 sw := public.lf_harness_continuity_sweep_v1(p_limit);
 FOR it IN SELECT value FROM jsonb_array_elements(sw->'items') LOOP
  -- An open item whose cursor moved or whose execution is no longer resumable is superseded.
  UPDATE private.lf_harness_dispatch_v1 d SET status='SUPERSEDED',closed_at=clock_timestamp()
   WHERE d.execution_id=it->>'execution_id' AND d.status IN ('QUEUED','CLAIMED')
   AND NOT (d.status='CLAIMED' AND coalesce(private.lf_d07_recorded_step_latest_v1(d.execution_id,d.cursor_step)#>>'{order,state}','')='DISPATCHED'
     AND private.lf_d07_recorded_step_latest_v1(d.execution_id,d.cursor_step)#>>'{order,dispatch_id}'=d.dispatch_id::text)
   AND (it->>'classification' NOT IN ('RESUME_SAME_EXECUTION','LEASE_LIVE') OR (it->>'classification'='RESUME_SAME_EXECUTION' AND d.cursor_step IS DISTINCT FROM it->>'next_step'));
  GET DIAGNOSTICS s = ROW_COUNT;
  IF it->>'classification'='RESUME_SAME_EXECUTION'
   AND coalesce(private.lf_d07_ci_latest_v1(it->>'execution_id',it->>'next_step')#>>'{order,state}','') NOT IN ('BLOCKED','DISPATCHED')
   AND coalesce(private.lf_d07_recorded_step_latest_v1(it->>'execution_id',it->>'next_step')#>>'{order,state}','') NOT IN ('OFFERED','BLOCKED','DISPATCHED') THEN
   INSERT INTO private.lf_harness_dispatch_v1(execution_id,operation_code,cursor_step,lane,classification)
   VALUES (it->>'execution_id',it->>'operation_code',it->>'next_step',it->>'lane',it->>'classification') ON CONFLICT DO NOTHING;
   IF FOUND THEN n:=n+1; END IF;
  END IF;
 END LOOP;
 RETURN jsonb_build_object('schema_version','LF_HARNESS_DISPATCH_ENQUEUE_V1','enqueued',n,'counts',sw->'counts','d07_canonical_expired',expired);
END $function$;

CREATE OR REPLACE FUNCTION private.lf_d07_ci_owner_order_v1(p_execution_id text, p_step_id text, p_occurrence jsonb, p_ci jsonb, p_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; owner0 private.lf_execution_pins_v1%ROWTYPE;
 d private.lf_harness_dispatch_v1%ROWTYPE; prior jsonb; previous_order jsonb; budget0 jsonb;
 limit0 integer; used0 integer:=0; family0 text; codes0 jsonb; ekb0 jsonb; query0 jsonb;
 code0 text; action0 text; lane0 text; deadline0 timestamptz; lease_live boolean;
 prior_limit integer; max_idle0 interval; prior_state text; carrier0 jsonb; source0 jsonb;
 result0 jsonb;
BEGIN
 prior:=private.lf_d07_ci_latest_v1(p_execution_id,p_step_id);
 previous_order:=prior->'order'; prior_state:=previous_order->>'state';
 IF p_ci->>'transition_decision' IS DISTINCT FROM 'REPAIR' AND previous_order IS NULL THEN RETURN NULL; END IF;
 IF p_ci->>'decision'='LEGACY' AND previous_order IS NULL THEN RETURN NULL; END IF;
 -- Only the recorder may call this function, after G05 and the legacy gate.
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 prior:=private.lf_d07_ci_latest_v1(p_execution_id,p_step_id);
 previous_order:=prior->'order'; prior_state:=previous_order->>'state';
 owner0:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
 lane0:=private.lf_execution_lane_v1(p_execution_id);
 deadline0:=coalesce((previous_order->>'deadline')::timestamptz,(p_ci->>'deadline')::timestamptz,p_at);
 carrier0:=jsonb_build_object('execution_id',p_execution_id,'step_id',p_step_id,
  'event_id',p_occurrence->>'event_id','event',p_occurrence->>'harness_action','lane',lane0,'owner',owner0.pin_payload->>'owner',
  'owner_lane_sha256',owner0.pin_sha256);
 source0:=jsonb_build_object('expected_subject',p_ci->'expected_subject','source_refs',p_ci->'source_refs',
   'source_verified',p_ci->'source_verified','g05_verified',p_ci->'g05_verified','read_failures',p_ci->'read_failures',
   'source_reason',p_ci->'source_reason','ci_receipt_sha256',p_ci->>'receipt_sha256','successor',p_ci->'successor');
 budget0:=previous_order->'budget';
 IF prior_state='BLOCKED' THEN RETURN previous_order; END IF;
 IF previous_order IS NOT NULL AND p_occurrence->>'event_id' IS DISTINCT FROM previous_order#>>'{carrier,event_id}' THEN
  RETURN previous_order||jsonb_build_object('state','BLOCKED','code','API_DATA_CONTRACT_D07_CI_ORDER_OCCURRENCE_MISMATCH',
   'action','Reconcile the original sealed occurrence without allocating another attempt.');
 END IF;
 -- A verified new favorable recorder receipt can release this exact queue
 -- item. A local repair or foreign run cannot establish that conclusion.
 IF prior_state IN ('DISPATCHED','DEFERRED') AND p_at>=deadline0 THEN code0:='TIMEOUT_RETRY_D07_TRANSPORT_EXHAUSTED'; END IF;
 IF code0 IS NULL AND prior_state='DISPATCHED' AND p_ci->>'transition_decision' NOT IN ('REPAIR','WAIT','BLOCK') THEN
  IF p_ci->'source_verified'='true'::jsonb AND p_ci->'g05_verified'='true'::jsonb
   AND p_ci#>>'{package_evaluation,observation_projection,facts,ci_observation_state}'='TERMINAL_PASS'
   AND p_ci#>'{successor,from}'=previous_order#>'{source,expected_subject}'
   AND p_ci#>>'{successor,head_sha}'=p_ci#>>'{expected_subject,head_sha}'
   AND p_ci#>>'{successor,run_id}'=p_ci#>>'{expected_subject,run_id}'
   AND p_at<deadline0
   AND EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 q WHERE q.dispatch_id=(previous_order#>>'{carrier,dispatch_id}')::bigint
     AND q.execution_id=p_execution_id AND q.cursor_step=p_step_id AND q.status='CLAIMED'
     AND q.claimed_by=previous_order#>>'{carrier,owner}') THEN
    UPDATE private.lf_harness_dispatch_v1 SET status='DONE',closed_at=p_at
     WHERE dispatch_id=(previous_order#>>'{carrier,dispatch_id}')::bigint AND execution_id=p_execution_id AND cursor_step=p_step_id;
    RETURN previous_order||jsonb_build_object('state','CI_REVALIDATED','return_source',source0,'effect_authority',false);
  END IF;
  code0:='FRESHNESS_INVALIDATION_D07_CI_RETURN_UNVERIFIED';
 END IF;
 IF previous_order IS NOT NULL AND prior_state='CI_REVALIDATED' AND p_ci->>'transition_decision'<>'REPAIR' THEN RETURN NULL; END IF;
 -- Reuse one reservation for the same source. Never charge a tick or readback.
 IF code0 IS NULL AND prior_state='DISPATCHED'
   AND p_ci->'expected_subject'=previous_order#>'{source,expected_subject}'
   AND p_occurrence->>'event_id'=previous_order#>>'{carrier,event_id}' AND p_at<deadline0
   AND EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 q WHERE q.dispatch_id=(previous_order#>>'{carrier,dispatch_id}')::bigint
      AND q.execution_id=p_execution_id AND q.cursor_step=p_step_id AND q.status IN ('QUEUED','CLAIMED')) THEN
  RETURN previous_order||jsonb_build_object('last_ci_receipt_sha256',p_ci->>'receipt_sha256');
 END IF;
 IF code0 IS NULL AND p_at>=deadline0 AND (prior_state='DISPATCHED' OR p_ci->'source_verified' IS DISTINCT FROM 'true'::jsonb
      OR prior_state='DEFERRED') THEN code0:='TIMEOUT_RETRY_D07_TRANSPORT_EXHAUSTED'; END IF;
 IF code0 IS NULL AND prior_state='DISPATCHED' AND p_ci->>'transition_decision'='REPAIR'
  AND (p_ci#>'{successor,from}' IS DISTINCT FROM previous_order#>'{source,expected_subject}'
       OR p_ci->'source_verified' IS DISTINCT FROM 'true'::jsonb OR p_ci->'g05_verified' IS DISTINCT FROM 'true'::jsonb)
 THEN
  RETURN previous_order||jsonb_build_object('last_ci_receipt_sha256',p_ci->>'receipt_sha256');
 END IF;
 IF code0 IS NULL AND p_ci->>'transition_decision'<>'REPAIR' THEN
  IF prior_state IS NULL THEN RETURN NULL; END IF;
  RETURN previous_order||jsonb_build_object('last_ci_receipt_sha256',p_ci->>'receipt_sha256');
 END IF;
 IF code0 IS NULL AND (e.status<>'IN_PROGRESS' OR p_occurrence->>'effect_scope'<>'NO_EFFECT'
    OR owner0.seq IS NULL OR owner0.pin_key IS DISTINCT FROM lane0
    OR nullif(owner0.pin_payload->>'owner','') IS NULL
    OR owner0.pin_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_object('lane',lane0,'owner',owner0.pin_payload->>'owner'))
    OR (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NULL
    OR private.lf_execution_cursor_v1(p_execution_id)->>'next_step' IS DISTINCT FROM p_step_id
    OR public.lf_execution_continuation_decide_v1(p_execution_id)->>'decision' IS DISTINCT FROM 'SAME_EXECUTION') THEN
   code0:='GOVERNANCE_APPROVAL_D07_OWNER_LANE_UNATTESTED';
 END IF;
 IF code0 IS NULL AND (p_ci->'source_verified' IS DISTINCT FROM 'true'::jsonb OR p_ci->'g05_verified' IS DISTINCT FROM 'true'::jsonb
   OR p_ci->'expected_subject' IS NULL OR p_ci->'expected_subject'='null'::jsonb) THEN
   code0:='DEPENDENCIES_D07_RECOVERY_PORT_UNAVAILABLE';
 END IF;
 IF code0 IS NULL THEN
  SELECT CASE WHEN config_value ~ '^[1-3]$' THEN config_value::integer END INTO limit0
    FROM plataforma.config_global WHERE scope='NUCLEO' AND config_key='D07_REPAIR_MAX_ATTEMPTS' AND value_status='REAL' AND value_type='INTEGER';
  SELECT coalesce(max((b->>'attempts_used')::integer),0),
         min((b->>'max_attempts')::integer)
    INTO used0,prior_limit
   FROM private.lf_execution_transition_receipts_v1 x
   CROSS JOIN LATERAL (VALUES(x.decision_material#>'{d07_recovery,budget}'),(x.decision_material#>'{d07_step_recovery,budget}')) v(b)
   WHERE x.execution_id=p_execution_id AND b IS NOT NULL
    AND x.receipt_sha256=private.lf_sha256_jsonb_v1(x.decision_material);
  IF prior_limit IS NOT NULL THEN limit0:=least(limit0,prior_limit); END IF;
  -- Historical native archives have their own authority. A new SQL order
  -- cannot reset or silently combine an inherited sandbox budget.
  IF limit0 IS NULL OR limit0<1 OR used0<0 OR EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 p
      WHERE p.execution_id=p_execution_id AND (p.pin_key LIKE 'native-external-repair:%' OR p.pin_key LIKE 'native-external-result:%'))
     OR (e.manifest ? 'prior_recovery') THEN
    code0:='GOVERNANCE_APPROVAL_D07_BUDGET_UNATTESTED';
  ELSE
    budget0:=jsonb_build_object('max_attempts',limit0,'attempts_used',used0,'remaining',greatest(0,limit0-used0));
    IF used0>=limit0 THEN code0:='TIMEOUT_RETRY_D07_REPAIR_BUDGET_EXHAUSTED'; END IF;
  END IF;
 END IF;
 IF code0 IS NULL THEN
  SELECT config_value INTO family0 FROM plataforma.config_global WHERE scope='NUCLEO' AND config_key='D07_CI_ROOT_CAUSE_FAMILY' AND value_status='REAL';
  SELECT coalesce(jsonb_agg(DISTINCT to_jsonb(a->>'code')),'[]'::jsonb) INTO codes0
   FROM jsonb_array_elements(coalesce(p_ci#>'{repair,actions}','[]'::jsonb)) a WHERE nullif(a->>'code','') IS NOT NULL;
  IF nullif(family0,'') IS NULL OR jsonb_array_length(codes0)=0 THEN code0:='API_DATA_CONTRACT_D07_CI_DIAGNOSTICS_REQUIRED';
  ELSE
   query0:=jsonb_build_object('codes',codes0,'family',family0,'source','public.lf_error_knowledge',
      'execution_id',p_execution_id,'step_id',p_step_id);
   BEGIN
    SELECT coalesce(jsonb_agg(jsonb_build_object('code',k.codigo,'source_ref',k.source_ref,
       'basis',CASE WHEN (codes0 ? k.codigo) OR (codes0 ? replace(k.codigo,'-','_')) OR (codes0 ? k.patron) THEN 'CODE_OR_PATTERN' ELSE 'FAMILY' END,
       'knowledge_sha256',private.lf_sha256_jsonb_v1(jsonb_build_object('code',k.codigo,'pattern',k.patron,'family',k.root_cause_family,
         'cause',k.causa_raiz,'prevention',k.prevencion,'validation',k.validacion,'source_ref',k.source_ref)),
       'applicability','REQUIRES_CURRENT_JUDGMENT') ORDER BY k.codigo),'[]'::jsonb) INTO ekb0
     FROM public.lf_error_knowledge k WHERE upper(k.estado) IN ('ACTIVE','ACTIVO','OPEN','ABIERTO')
      AND nullif(k.source_ref,'') IS NOT NULL AND ((codes0 ? k.codigo) OR (codes0 ? replace(k.codigo,'-','_'))
      OR (codes0 ? k.patron) OR k.root_cause_family=family0);
    ekb0:=jsonb_build_object('query',query0,'query_sha256',private.lf_sha256_jsonb_v1(query0),
      'status',CASE WHEN jsonb_array_length(ekb0)>0 THEN 'MATCHES' ELSE 'NO_MATCH' END,'results',ekb0,'effect_authority',false);
   EXCEPTION WHEN OTHERS THEN code0:='DEPENDENCIES_D07_EKB_LOOKUP_FAILED'; END;
  END IF;
 END IF;
 IF code0 IS NULL THEN
  -- The queue's existing single-open invariant is the reservation fence.
  SELECT * INTO d FROM private.lf_harness_dispatch_v1 q WHERE q.execution_id=p_execution_id AND q.status IN ('QUEUED','CLAIMED') FOR UPDATE;
  lease_live:=coalesce(e.lease_owner IS NOT NULL AND e.lease_expires_at>p_at,false);
  IF prior_state='DISPATCHED' AND d.status='CLAIMED' AND NOT lease_live
   AND p_ci#>'{successor,from}'=previous_order#>'{source,expected_subject}'
   AND d.dispatch_id=(previous_order#>>'{carrier,dispatch_id}')::bigint
   AND d.claimed_by=previous_order#>>'{carrier,owner}' THEN
   UPDATE private.lf_harness_dispatch_v1 SET status='DONE',closed_at=p_at WHERE dispatch_id=d.dispatch_id;
   d:=NULL;
  END IF;
  IF d.dispatch_id IS NULL AND NOT lease_live THEN
   INSERT INTO private.lf_harness_dispatch_v1(execution_id,operation_code,cursor_step,lane,classification)
    VALUES(p_execution_id,e.operation_code,p_step_id,lane0,'RESUME_SAME_EXECUTION')
    ON CONFLICT DO NOTHING;
   SELECT * INTO d FROM private.lf_harness_dispatch_v1 q WHERE q.execution_id=p_execution_id AND q.status IN ('QUEUED','CLAIMED') FOR UPDATE;
  END IF;
  IF d.dispatch_id IS NULL OR d.cursor_step IS DISTINCT FROM p_step_id OR d.lane IS DISTINCT FROM lane0
     OR (d.status='CLAIMED' AND d.claimed_by IS DISTINCT FROM owner0.pin_payload->>'owner')
     OR (lease_live AND d.status<>'CLAIMED') THEN code0:='GOVERNANCE_APPROVAL_D07_OWNER_LANE_UNATTESTED';
  ELSE
   SELECT max_idle INTO max_idle0 FROM private.lf_harness_deadline_policy_v1 pol
     WHERE pol.active AND (pol.applies_to_started_after IS NULL OR e.started_at>=pol.applies_to_started_after) AND (pol.lane IS NULL OR pol.lane=lane0) AND (pol.operation_code IS NULL OR pol.operation_code=e.operation_code)
     ORDER BY (pol.operation_code IS NULL),(pol.lane IS NULL) LIMIT 1;
   IF max_idle0 IS NULL OR max_idle0<=interval '0' THEN code0:='GOVERNANCE_APPROVAL_D07_OWNER_LANE_UNATTESTED';
   ELSE
    -- Separate repair deadline governed by the existing queue policy. The
    -- original CI transport deadline stays immutable in the order.
    deadline0:=least(p_at+max_idle0,coalesce((previous_order->>'deadline')::timestamptz,'infinity'::timestamptz));
    budget0:=jsonb_build_object('max_attempts',limit0,'attempts_used',used0+1,'remaining',greatest(0,limit0-used0-1));
    carrier0:=carrier0||jsonb_build_object('dispatch_id',d.dispatch_id);
    RETURN jsonb_build_object('schema_version','LF_D07_OWNER_REPAIR_ORDER_V1','state','DISPATCHED',
      'last_ci_receipt_sha256',p_ci->>'receipt_sha256','code','D07_CORRECT_SAME_CARRIER','action','Consume the existing owner-lane claim and repair only the authorized code; revalidate CI.',
      'carrier',carrier0,'source',source0,'actions',p_ci#>'{repair,actions}','ekb',ekb0,'budget',budget0,
      'deadline',deadline0,'transport_deadline',p_ci->'deadline','package_digest',p_ci->>'package_digest','effect_authority',false);
   END IF;
  END IF;
 END IF;
 SELECT accion INTO action0 FROM plataforma.nucleo_errores WHERE codigo=code0;
 result0:=jsonb_build_object('schema_version','LF_D07_OWNER_REPAIR_ORDER_V1',
  'state',CASE WHEN code0 IN ('TIMEOUT_RETRY_D07_REPAIR_BUDGET_EXHAUSTED','TIMEOUT_RETRY_D07_TRANSPORT_EXHAUSTED',
      'FRESHNESS_INVALIDATION_D07_CI_RETURN_UNVERIFIED','GOVERNANCE_APPROVAL_D07_BUDGET_UNATTESTED') OR p_at>=deadline0 THEN 'BLOCKED' ELSE 'DEFERRED' END,
  'code',code0,'action',coalesce(action0,'Recover the exact owner, source and recorded diagnosis; do not reset the budget.'),
  'carrier',coalesce(previous_order->'carrier',carrier0),'source',source0,
  'actions',coalesce(p_ci#>'{repair,actions}',previous_order->'actions'),'ekb',coalesce(ekb0,previous_order->'ekb'),
  'budget',budget0,'deadline',deadline0,'transport_deadline',p_ci->'deadline','package_digest',p_ci->>'package_digest','effect_authority',false);
 IF result0->>'state'='BLOCKED' AND previous_order#>>'{carrier,dispatch_id}' IS NOT NULL THEN
  UPDATE private.lf_harness_dispatch_v1 SET status='SUPERSEDED',closed_at=p_at
    WHERE dispatch_id=(previous_order#>>'{carrier,dispatch_id}')::bigint AND execution_id=p_execution_id
      AND cursor_step=p_step_id AND status IN ('QUEUED','CLAIMED');
 END IF;
 RETURN result0;
END $function$;

COMMIT;
