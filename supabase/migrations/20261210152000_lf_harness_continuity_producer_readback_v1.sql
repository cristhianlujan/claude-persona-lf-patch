-- Narrow correction of the three CONTINUOUS_EXECUTION_ENFORCEMENT producer facts.
-- No new authority, table, grant, worker, rule binding or mutation of existing runs.
-- Readback of exact claim/cursor/fence is distinct from authenticated receiver and return.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_continuity_producer_readback_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_CONTINUITY_PRODUCER_TRAIN_AUTHORITY_REQUIRED'; END IF;
END $authority$;


DO $preflight$
BEGIN
 IF to_regprocedure('public.lf_execution_facts_v1(text,text)') IS NULL
 OR to_regprocedure('private.lf_execution_lane_v1(text)') IS NULL
 OR to_regclass('public.v_lf_operation_execution_judge') IS NULL
 THEN RAISE EXCEPTION 'HARNESS_CONTINUITY_PRODUCER_DEPENDENCY_MISSING'; END IF;
END $preflight$;
CREATE OR REPLACE FUNCTION public.lf_execution_facts_v1(p_execution_id text,p_stage text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; st private.lf_lifecycle_stages_v1%ROWTYPE; cont jsonb; cur jsonb;
 cand private.lf_execution_pins_v1; val private.lf_execution_pins_v1; ev private.lf_execution_pins_v1; art private.lf_execution_pins_v1;
 scope private.lf_execution_pins_v1; d private.lf_harness_dispatch_v1; lease_live boolean; mode text; k text;
 pins_ok boolean := true; same_target integer; f jsonb := '{}'::jsonb;
 lane0 text; owner_pin private.lf_execution_pins_v1; revision_pin private.lf_execution_pins_v1; step_pin private.lf_execution_pins_v1;
 cursor0 text; contract0 text; pin_contract0 text; claim_exact boolean; lease_bound boolean;
 dispatched boolean; executor_bound boolean; terminal_valid boolean; terminal_readback boolean;
 blocker0 jsonb; judge0 record; report0 jsonb; dispatch_reason text; owner_reason text; terminal_reason text;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_EXECUTION_FACTS_V1','outcome','EXECUTION_NOT_FOUND','resolved','{}'::jsonb); END IF;
 IF p_stage IS NOT NULL THEN SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=p_stage; END IF;
 cont := public.lf_execution_continuation_decide_v1(p_execution_id);
 cur := private.lf_execution_cursor_v1(p_execution_id);
 cand := private.lf_execution_pin_current_v1(p_execution_id,'CANDIDATE');
 val := private.lf_execution_pin_current_v1(p_execution_id,'VALIDATION_RECEIPT');
 ev := private.lf_execution_pin_current_v1(p_execution_id,'EVALUATION_RECEIPT');
 art := private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT');
 scope := private.lf_execution_pin_current_v1(p_execution_id,'EFFECT_SCOPE');
 SELECT * INTO d FROM private.lf_harness_dispatch_v1 x WHERE x.execution_id=p_execution_id AND x.status IN ('QUEUED','CLAIMED');
 lease_live := e.lease_expires_at IS NOT NULL AND e.lease_expires_at>clock_timestamp();
 mode := e.manifest->>'executor_mode';
 -- Distinguish durable dequeue evidence from executor and terminal authority.
 lane0:=private.lf_execution_lane_v1(p_execution_id);
 cursor0:=cur->>'next_step';
 owner_pin:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
 revision_pin:=private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION');
 step_pin:=private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET');
 contract0:=private.lf_step_contract_set_v1(e.operation_code)->>cursor0;
 pin_contract0:=step_pin.pin_payload->'steps'->>cursor0;
 claim_exact:=d.status='CLAIMED' AND d.operation_code=e.operation_code AND cursor0 IS NOT NULL
   AND d.cursor_step=cursor0 AND d.lane=lane0 AND lane0 IN ('GPT_NATIVE','CLAUDE_NATIVE')
   AND nullif(btrim(d.claimed_by),'') IS NOT NULL AND d.claimed_at IS NOT NULL AND d.claimed_at>=d.created_at;
 lease_bound:=lease_live AND nullif(btrim(e.lease_owner),'') IS NOT NULL AND e.lease_fence>0
   AND e.lease_owner=d.claimed_by;
 dispatch_reason:='DISPATCH_ACK_UNATTESTED';
 owner_reason:='NATIVE_OWNER_RECEIPT_UNATTESTED';
 terminal_reason:='TERMINAL_OR_BLOCKER_RETURN_UNATTESTED';
 IF d.status='CLAIMED' THEN
  IF d.operation_code IS DISTINCT FROM e.operation_code
    OR d.cursor_step IS DISTINCT FROM cursor0 OR cursor0 IS NULL
    OR d.lane IS DISTINCT FROM lane0 THEN
   dispatched:=false; dispatch_reason:='DISPATCH_CURSOR_OR_LANE_MISMATCH';
  ELSIF claim_exact IS TRUE AND lease_bound IS TRUE
    AND e.status='IN_PROGRESS' AND cont->>'decision'='SAME_EXECUTION'
    AND revision_pin.seq IS NOT NULL
    AND coalesce(contract0,'') ~ '^[0-9a-f]{64}$' AND pin_contract0=contract0 THEN
   -- The destination pulled the exact queue item and holds the corresponding
   -- live fenced lease. This is dequeue/dispatch evidence, not native identity.
   dispatched:=true; dispatch_reason:='EXACT_CLAIM_AND_FENCED_LEASE_READBACK';
  END IF;
  IF d.lane IS DISTINCT FROM lane0
     OR (lease_live AND e.lease_owner IS DISTINCT FROM d.claimed_by)
     OR (owner_pin.seq IS NOT NULL AND (owner_pin.pin_key IS DISTINCT FROM d.lane
          OR owner_pin.pin_payload->>'owner' IS DISTINCT FROM d.claimed_by)) THEN
   executor_bound:=false; owner_reason:='DISPATCH_OWNER_OR_LEASE_CONTRADICTED';
  END IF;
 END IF;
 -- Owner labels, lane and a lease are insufficient to attest the authenticated
 -- receiver and exact resume receipt. Leave unknown until the existing ledger
 -- has a qualified producer/occurrence binding; do not invent a positive.
 SELECT jsonb_build_object('step_id',x.step_id,'status',x.status,
   'blocking_code',coalesce(nullif(btrim(x.evidence_payload->>'blocking_code'),''),
    nullif(btrim(x.evidence_payload#>>'{step_result,blocking_codes,0}'),''),
    nullif(btrim(x.evidence_payload#>>'{blocking_codes,0}'),''),
    nullif(btrim(x.evidence_payload->>'code'),'')),
   'evidence_ref',x.evidence_ref)
 INTO blocker0 FROM public.lf_operation_execution_steps x WHERE x.execution_id=p_execution_id
 AND x.step_id=cursor0 AND x.status ~ '^(BLOCKED|RETURN_TO_)'
 ORDER BY x.observed_at DESC NULLS LAST LIMIT 1;
 IF e.status='COMPLETED' THEN
  SELECT j.required_steps,j.required_steps_pass,j.fail_count,j.blocked_count,j.judge_result
   INTO judge0 FROM public.v_lf_operation_execution_judge j WHERE j.execution_id=p_execution_id;
  IF coalesce((cur->>'required')::int,0)>0 THEN
   IF (cur->>'pending')::int>0 OR (judge0.judge_result IS NOT NULL AND
      (judge0.judge_result<>'PASS' OR judge0.required_steps_pass IS DISTINCT FROM judge0.required_steps
       OR judge0.required_steps IS DISTINCT FROM (cur->>'required')::bigint
       OR coalesce(judge0.fail_count,0)>0 OR coalesce(judge0.blocked_count,0)>0)) THEN
    terminal_readback:=false; terminal_valid:=false; terminal_reason:='TERMINAL_READBACK_CONTRADICTED';
   ELSIF e.completed_at IS NOT NULL AND (cur->>'pending')::int=0 AND judge0.judge_result='PASS'
    AND judge0.required_steps=(cur->>'required')::bigint AND judge0.required_steps_pass=judge0.required_steps
    AND judge0.fail_count=0 AND judge0.blocked_count=0 THEN
    terminal_readback:=true; terminal_reason:='TERMINAL_READBACK_PRESENT_RETURN_UNATTESTED';
   END IF;
  END IF;
 ELSIF blocker0 IS NOT NULL THEN
  IF blocker0->>'blocking_code' IS NULL OR nullif(btrim(blocker0->>'evidence_ref'),'') IS NULL THEN
   terminal_valid:=false; terminal_reason:='BLOCKER_EVIDENCE_INCOMPLETE';
  ELSE terminal_reason:='BLOCKER_READBACK_PRESENT_RETURN_UNATTESTED'; END IF;
 END IF;
 report0:=jsonb_build_object('execution_id',p_execution_id,'operation_code',e.operation_code,
   'cursor',cursor0,'operation_revision_pin_sha256',revision_pin.pin_sha256,
   'step_contract_sha256',contract0,'pinned_step_contract_sha256',pin_contract0,
   'dispatch',jsonb_build_object('dispatch_id',d.dispatch_id,'status',d.status,'cursor_step',d.cursor_step,
     'lane',d.lane,'claimed_by',d.claimed_by,'claimed_at',d.claimed_at,'claim_exact',claim_exact,'reason',dispatch_reason),
   'owner',jsonb_build_object('declared_lane',lane0,'owner_pin_sha256',owner_pin.pin_sha256,'lease_owner',e.lease_owner,
     'lease_fence',e.lease_fence,'lease_expires_at',e.lease_expires_at,'lease_bound',lease_bound,'reason',owner_reason),
   'terminal',jsonb_build_object('status',e.status,'completed_at',e.completed_at,'cursor_readback',cur,
     'canonical_terminal_readback',terminal_readback,'blocker',blocker0,'reason',terminal_reason),
   'occurrence_authority_verified',false,'fact_authority_verified',false,'evidence_registered',false);
 IF e.target_code IS NOT NULL THEN
  SELECT count(*) INTO same_target FROM public.lf_operation_execution x
  WHERE x.operation_code=e.operation_code AND x.target_code=e.target_code AND x.status='IN_PROGRESS';
 END IF;
 IF st.stage IS NOT NULL THEN
  FOREACH k IN ARRAY st.required_pins LOOP
   IF (private.lf_execution_pin_current_v1(p_execution_id,k)).seq IS NULL THEN pins_ok := false; END IF;
  END LOOP;
 END IF;
 f := jsonb_build_object(
  -- continuity and contract pinning
  'execution_pinned_required_contract_preserved',CASE WHEN cont->>'decision'='SUCCESSOR_REQUIRED' THEN false
    WHEN cont->>'decision'='SAME_EXECUTION' AND (private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).seq IS NOT NULL THEN true END,
  'recovery_cursor_and_revision_valid',CASE WHEN cont->>'decision'='SUCCESSOR_REQUIRED' THEN false
    WHEN cont->>'decision'='SAME_EXECUTION' AND (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NOT NULL THEN true END,
  'lot_durable_cursor_current',CASE WHEN cur IS NOT NULL AND (cur->>'required')::int>0 THEN true END,
  -- dispatch and single writer
  'recovery_single_writer_idempotent',CASE WHEN lease_live AND d.status='CLAIMED' AND d.claimed_by IS DISTINCT FROM e.lease_owner THEN false
    WHEN lease_live OR d.dispatch_id IS NOT NULL THEN true END,
  'next_eligible_step_dispatched',dispatched,
  'authorized_executor_and_resume_bound',executor_bound,
  'queue_claim_atomic_valid',CASE WHEN d.status='CLAIMED' THEN true END,
  'terminal_or_blocker_claim_valid',terminal_valid,
  -- produced artifacts and receipts bound to the current candidate
  'durable_artifact_and_state_bound',CASE WHEN cand.seq IS NOT NULL OR art.seq IS NOT NULL THEN true END,
  'durable_readback_verified',CASE WHEN art.seq IS NULL OR art.pin_payload->>'readback_sha256' IS NULL THEN NULL
    ELSE art.pin_payload->>'readback_sha256'=art.pin_sha256 END,
  'effective_verdict_current_evidence',CASE WHEN ev.seq IS NULL OR cand.seq IS NULL THEN NULL ELSE ev.pin_payload->>'candidate_sha256'=cand.pin_sha256 END,
  'judgment_exact_subject_and_evidence_valid',CASE WHEN ev.seq IS NULL OR cand.seq IS NULL THEN NULL ELSE ev.pin_payload->>'candidate_sha256'=cand.pin_sha256 END,
  'invalidation_material_graph_propagated',CASE WHEN cand.seq IS NULL OR (val.seq IS NULL AND ev.seq IS NULL) THEN NULL
    ELSE coalesce(val.pin_payload->>'candidate_sha256'=cand.pin_sha256,true) AND coalesce(ev.pin_payload->>'candidate_sha256'=cand.pin_sha256,true) END,
  -- effect scope and identity
  'mutation_target_explicit_and_read_only_preserved',CASE WHEN scope.seq IS NULL THEN NULL
    ELSE scope.pin_sha256=private.lf_sha256_jsonb_v1(private.lf_effect_scope_v1(e)) END,
  'canonical_task_identity_owner_unique',CASE WHEN same_target IS NULL THEN NULL WHEN e.status='IN_PROGRESS' THEN same_target=1 END,
  -- lifecycle layers and terminal readback
  'operation_lifecycle_layers_valid',CASE WHEN st.stage IS NULL THEN NULL ELSE pins_ok AND e.status=ANY(st.allowed_status) END,
  'operation_terminal_readback_valid',CASE WHEN e.status='COMPLETED' THEN (cur->>'pending')::int=0 END,
  -- runtime facts declared by the governed manifest
  'native_executor_mode',to_jsonb(mode),
  'openai_api_live',CASE WHEN mode IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN false END,
  'source_authority_supabase',true);
 RETURN jsonb_build_object('schema_version','LF_EXECUTION_FACTS_V1','outcome','RESOLVED','execution_id',p_execution_id,
  'stage',p_stage,'continuity_readback',report0,'continuity_readback_sha256',private.lf_sha256_jsonb_v1(report0),'resolved',f,'resolved_count',(SELECT count(*) FROM jsonb_each(f) x WHERE x.value<>'null'::jsonb));
END $fn$;


COMMIT;
