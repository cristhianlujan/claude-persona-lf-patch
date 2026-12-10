-- SOURCE-ONLY until installed by the governed Train together with the exact manifest.
-- No privileges, no new orchestrator, registry, lease or ledger. The trusted native
-- carrier must authenticate the actor before calling the private adapter.
CREATE FUNCTION private.lf_sandbox_run_record_v2(p_execution_id text,p_plan jsonb,p_payload jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,public,private AS $writer$
DECLARE row_record public.lf_sandbox_runs%ROWTYPE;
BEGIN
  IF p_plan->>'target_schema' IS DISTINCT FROM 'public'
     OR p_plan->>'target_relation' IS DISTINCT FROM 'lf_sandbox_runs'
     OR p_plan->>'scope' IS DISTINCT FROM 'SANDBOX_ONLY'
     OR p_plan->>'effect' IS DISTINCT FROM 'MUTATION'
     OR p_plan->>'execution_id' IS DISTINCT FROM p_execution_id
     OR nullif(p_plan->>'domain_code','') IS NULL
     OR p_payload->>'operation_code' IS DISTINCT FROM p_plan->>'operation_code'
     OR p_payload->>'execution_mode' IS DISTINCT FROM 'DRY_RUN'
     OR p_payload->'production_blocked' IS DISTINCT FROM 'true'::jsonb
     OR p_payload->>'run_status' IS DISTINCT FROM 'OPEN'
     OR p_payload->>'created_by' IS DISTINCT FROM p_execution_id
     OR p_payload->>'updated_by_execution_id' IS DISTINCT FROM p_execution_id
     OR p_payload->>'run_notes' IS DISTINCT FROM ('SANDBOX_DOMAIN:'||(p_plan->>'domain_code'))
     OR NOT (p_payload ?& ARRAY['run_id','operation_code','execution_mode','production_blocked','run_status','created_by','updated_by_execution_id','run_notes'])
     OR (p_payload-ARRAY['run_id','operation_code','execution_mode','production_blocked','run_status','created_by','updated_by_execution_id','run_notes']) <> '{}'::jsonb
     OR (p_payload @> (p_plan->'row_equals')) IS NOT TRUE THEN
    RAISE EXCEPTION 'SANDBOX_RUN_RECORD_SCOPE_DENIED';
  END IF;
  INSERT INTO public.lf_sandbox_runs(run_id,operation_code,execution_mode,production_blocked,run_status,created_by,updated_by_execution_id,run_notes)
  VALUES ((p_payload->>'run_id')::uuid,p_payload->>'operation_code','DRY_RUN',true,'OPEN',p_execution_id,p_execution_id,p_payload->>'run_notes')
  RETURNING * INTO STRICT row_record;
  RETURN jsonb_build_object('affected_rows',1,'row_sha256',private.lf_component_digest_v1(to_jsonb(row_record)));
END $writer$;

CREATE FUNCTION private.lf_sandbox_construction_apply_v2(
  p_execution_id text,p_dispatch_receipt_id uuid,p_request jsonb,p_payload jsonb,
  p_lease_owner text,p_lease_fence bigint,p_actor_execution_id text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,public,private AS $apply$
DECLARE
  plan jsonb; guard jsonb; pin jsonb; action_policy jsonb; contract_policy jsonb;
  dispatch private.lf_orchestrator_dispatch_receipts_v1%ROWTYPE;
  execution public.lf_operation_execution%ROWTYPE;
  writer_oid oid; writer_hash text;
  effect_scope text; request_hash text; dispatch_key text; reservation jsonb;
  rows_read jsonb; observed jsonb; result jsonb; receipt jsonb; completion jsonb;
  row_key uuid;
BEGIN
  SELECT * INTO STRICT execution FROM public.lf_operation_execution
    WHERE execution_id=p_execution_id AND status='IN_PROGRESS' FOR UPDATE;
  IF execution.lease_owner IS DISTINCT FROM p_lease_owner OR execution.lease_fence IS DISTINCT FROM p_lease_fence
     OR execution.lease_expires_at IS NULL OR execution.lease_expires_at<=clock_timestamp() THEN
    RAISE EXCEPTION 'SANDBOX_STALE_LEASE';
  END IF;
  SELECT * INTO STRICT dispatch FROM private.lf_orchestrator_dispatch_receipts_v1 WHERE receipt_id=p_dispatch_receipt_id;
  guard:=public.fn_lf_capability_orchestrator_entry_guard_v1(p_execution_id,'SANDBOX_CONSTRUCTION',dispatch.plan_digest,p_dispatch_receipt_id);
  IF guard->'ready' IS DISTINCT FROM 'true'::jsonb OR guard->>'decision' IS DISTINCT FROM 'ORCHESTRATOR_ENTRY_ACCEPTED' THEN
    RAISE EXCEPTION 'SANDBOX_DISPATCH_DENIED';
  END IF;
  pin:=dispatch.dispatch_scope->'sandbox_construction';
  IF pin->>'actor_execution_id' IS DISTINCT FROM p_actor_execution_id OR nullif(p_actor_execution_id,'') IS NULL
     OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
     OR private.lf_component_digest_v1(p_payload) IS DISTINCT FROM pin->>'payload_sha256' THEN
    RAISE EXCEPTION 'SANDBOX_ACTOR_OR_PAYLOAD_MISMATCH';
  END IF;
  SELECT c.allowed->'sandbox_construction' INTO STRICT contract_policy FROM public.lf_operation_contracts c
   WHERE c.operation_code=execution.operation_code AND c.contract_code=pin->>'contract_code'
     AND c.contract_sha=pin->>'contract_sha256' AND c.status='ACTIVE_ENFORCEMENT'
     AND c.allowed->'runtime_effect_enabled'='true'::jsonb FOR SHARE;
  IF private.lf_component_digest_v1(contract_policy) IS DISTINCT FROM pin->>'policy_sha256' THEN
    RAISE EXCEPTION 'SANDBOX_POLICY_DRIFT';
  END IF;
  plan:=private.lf_sandbox_construction_plan_v2(p_execution_id,p_dispatch_receipt_id,p_request);
  IF plan->>'state' IS DISTINCT FROM 'READY_FOR_NATIVE_INVOKER' OR plan->>'effect' IS DISTINCT FROM 'MUTATION'
     OR plan->'limit' IS DISTINCT FROM '1'::jsonb OR plan->>'scope' IS DISTINCT FROM 'SANDBOX_ONLY'
     OR (p_payload @> (plan->'row_equals')) IS NOT TRUE
     OR (SELECT jsonb_agg(k ORDER BY k) FROM jsonb_object_keys(p_payload) k)
        IS DISTINCT FROM (SELECT jsonb_agg(k ORDER BY k) FROM jsonb_array_elements_text(plan->'columns') k) THEN
    RAISE EXCEPTION 'SANDBOX_PLAN_OR_PAYLOAD_DENIED: %',coalesce(plan->>'code','INVALID_MUTATION_SCOPE');
  END IF;
  SELECT t->'actions'->(plan->>'action') INTO STRICT action_policy
    FROM jsonb_array_elements(contract_policy->'targets') t WHERE t->>'code'=plan->>'target_code';
  IF action_policy->>'mutation_kind' IS DISTINCT FROM 'INSERT_NEW'
     OR action_policy->>'invoker_definition_sha256' IS DISTINCT FROM pin->>'invoker_definition_sha256'
     OR coalesce(pin->>'invoker_definition_sha256','') !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'SANDBOX_MUTATION_CONTRACT_DENIED';
  END IF;
  writer_oid:=to_regprocedure(plan->>'invoker_ref');
  -- The first supported writer is shared by domains. Resolve the authorized
  -- handler from the contract, then verify it is an installed typed adapter.
  -- Arbitrary SQL identifiers are never executed. Other handler types fail closed.
  IF writer_oid IS DISTINCT FROM to_regprocedure('private.lf_sandbox_run_record_v2(text,jsonb,jsonb)')::oid
     OR plan->>'target_schema' IS DISTINCT FROM 'public'
     OR plan->>'target_relation' IS DISTINCT FROM 'lf_sandbox_runs'
     OR plan#>>'{row_equals,run_id}' IS DISTINCT FROM p_payload->>'run_id'
     OR nullif(p_payload->>'run_id','') IS NULL THEN
    RAISE EXCEPTION 'SANDBOX_TYPED_WRITER_UNSUPPORTED';
  END IF;
  row_key:=(p_payload->>'run_id')::uuid;
  SELECT encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex')
    INTO STRICT writer_hash
    FROM pg_proc p
   WHERE p.oid=writer_oid AND p.prokind='f' AND p.prorettype='jsonb'::regtype
     AND NOT p.prosecdef AND NOT p.proretset AND p.pronargs=3
     AND p.proargtypes[0]='text'::regtype AND p.proargtypes[1]='jsonb'::regtype AND p.proargtypes[2]='jsonb'::regtype;
  IF writer_hash IS DISTINCT FROM pin->>'invoker_definition_sha256' THEN RAISE EXCEPTION 'SANDBOX_WRITER_DRIFT'; END IF;
  effect_scope:='SANDBOX:'||private.lf_component_digest_v1(jsonb_build_array(p_dispatch_receipt_id,plan->'target_code',plan->'action',plan->'row_equals'));
  request_hash:=private.lf_component_digest_v1(jsonb_build_object('plan',plan,'payload',p_payload,'actor',p_actor_execution_id,'writer_sha256',writer_hash));
  dispatch_key:='SANDBOX:'||private.lf_component_digest_v1(jsonb_build_array(p_execution_id,p_dispatch_receipt_id,effect_scope));
  reservation:=public.fn_lf_operation_reserve_effect_v1(p_execution_id,p_lease_owner,p_lease_fence,effect_scope,request_hash,dispatch_key,p_actor_execution_id);
  SELECT coalesce(jsonb_agg(to_jsonb(t)),'[]'::jsonb) INTO rows_read
    FROM public.lf_sandbox_runs t WHERE t.run_id=row_key AND to_jsonb(t) @> (plan->'row_equals');
  IF reservation->>'result'='REPLAY_SUCCEEDED_EFFECT' THEN
    receipt:=reservation->'receipt';
    IF jsonb_array_length(rows_read)<>1 OR private.lf_component_digest_v1(rows_read->0) IS DISTINCT FROM receipt->>'row_sha256' THEN
      RAISE EXCEPTION 'SANDBOX_REPLAY_READBACK_DRIFT';
    END IF;
    RETURN jsonb_build_object('state','REPLAY_SUCCEEDED_EFFECT','receipt',receipt);
  END IF;
  IF reservation->'dispatch_permitted' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'SANDBOX_EFFECT_NOT_RESERVED'; END IF;
  IF jsonb_array_length(rows_read)<>0 THEN RAISE EXCEPTION 'SANDBOX_INSERT_TARGET_ALREADY_EXISTS'; END IF;
  result:=private.lf_sandbox_run_record_v2(p_execution_id,plan,p_payload);
  SELECT coalesce(jsonb_agg(to_jsonb(t)),'[]'::jsonb) INTO rows_read
    FROM public.lf_sandbox_runs t WHERE t.run_id=row_key AND to_jsonb(t) @> (plan->'row_equals');
  observed:=rows_read->0;
  IF jsonb_array_length(rows_read)<>1 OR (observed @> p_payload) IS NOT TRUE
     OR result->'affected_rows' IS DISTINCT FROM '1'::jsonb
     OR result->>'row_sha256' IS DISTINCT FROM private.lf_component_digest_v1(observed) THEN
    RAISE EXCEPTION 'SANDBOX_EFFECT_READBACK_MISMATCH';
  END IF;
  receipt:=jsonb_build_object('schema_version','LF_SANDBOX_EFFECT_RECEIPT_V2','execution_id',p_execution_id,
    'dispatch_receipt_id',p_dispatch_receipt_id,'operation_code',execution.operation_code,'domain_code',plan->>'domain_code',
    'scope','SANDBOX_ONLY','effect_scope',effect_scope,'request_sha256',request_hash,'manifest_sha256',plan->>'manifest_sha256',
    'contract_sha256',plan->>'contract_sha256','policy_sha256',plan->>'policy_sha256','writer_sha256',writer_hash,
    'target_schema',plan->>'target_schema','target_relation',plan->>'target_relation','row_equals',plan->'row_equals',
    'row_sha256',private.lf_component_digest_v1(observed),'affected_rows',1,'production_effect_authorized',false);
  completion:=public.fn_lf_operation_mark_effect_succeeded_v1(p_execution_id,p_lease_owner,p_lease_fence,effect_scope,receipt,p_actor_execution_id);
  IF completion->>'result' IS DISTINCT FROM 'EFFECT_SUCCESS_PERSISTED' THEN RAISE EXCEPTION 'SANDBOX_EFFECT_CONFIRMATION_FAILED'; END IF;
  RETURN jsonb_build_object('state','EFFECT_SUCCEEDED','receipt',receipt);
END $apply$;

REVOKE ALL ON FUNCTION private.lf_sandbox_run_record_v2(text,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_sandbox_construction_apply_v2(text,uuid,jsonb,jsonb,text,bigint,text) FROM PUBLIC,anon,authenticated,service_role;
