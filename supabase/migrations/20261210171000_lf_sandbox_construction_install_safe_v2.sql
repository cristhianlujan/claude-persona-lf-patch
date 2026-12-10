-- Installation-only revision: no authority registration, no CURRENT pointer,
-- no grants or enabled effect. Preserve historical candidate evidence.
BEGIN;
DO $authority$
DECLARE n integer; train text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,train
 FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code='20261210171000_lf_sandbox_construction_install_safe_v2'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(train)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
  RAISE EXCEPTION 'SANDBOX_INSTALL_TRAIN_AUTHORITY_REQUIRED';
 END IF;
END $authority$;
-- One contract-driven planner for the existing sandbox invoker.
-- Registry, canonical receipt and binding stay in the existing LF authorities.
CREATE FUNCTION private.lf_sandbox_construction_plan_v2(
  p_execution_id text,
  p_dispatch_receipt_id uuid,
  p_request jsonb
) RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER
SET search_path = pg_catalog, public, private
AS $engine$
WITH input AS (
  SELECT p_request AS request
), authority AS (
  SELECT e.execution_id, e.operation_code, d.receipt_id, b.bound_version,
         r.status AS operation_status,r.lifecycle_state_code,c.allowed->'runtime_effect_enabled' AS runtime_effect_enabled,
         d.dispatch_scope->'sandbox_construction' AS pin,
         c.allowed->'sandbox_construction' AS policy
  FROM private.lf_orchestrator_dispatch_receipts_v1 d
  JOIN public.lf_operation_execution e ON e.execution_id=d.consumer_execution_id
  JOIN public.lf_operation_execution o ON o.execution_id=d.orchestrator_execution_id
  JOIN public.lf_operation_registry r ON r.operation_code=e.operation_code
  JOIN public.lf_capability_binding b
    ON b.execution_id=e.execution_id AND b.capability_code=d.capability_code
  JOIN public.lf_capability_version_registry v
    ON v.capability_code=b.capability_code AND v.version=b.bound_version AND v.manifest_sha256=b.bound_manifest_sha256
  JOIN public.lf_operation_contracts c
    ON c.operation_code=e.operation_code
   AND c.contract_code=d.dispatch_scope#>>'{sandbox_construction,contract_code}'
   AND c.contract_sha=d.dispatch_scope#>>'{sandbox_construction,contract_sha256}'
  WHERE d.receipt_id=p_dispatch_receipt_id AND e.execution_id=p_execution_id
    AND d.capability_code='SANDBOX_CONSTRUCTION'
    AND d.guard_code='ORCHESTRATOR_EXECUTION_GUARD_V1'
    AND e.status='IN_PROGRESS' AND o.status='IN_PROGRESS'
    AND e.manifest->>'orchestrator_execution_id'=d.orchestrator_execution_id
    AND e.manifest->>'plan_digest'=d.plan_digest
    AND e.manifest->>'capability_code'=d.capability_code
    AND e.manifest->'sandbox_construction'=d.dispatch_scope->'sandbox_construction'
    AND b.binding_state IN ('BOUND','PINNED')
    AND v.release_state='RELEASED'
    AND v.manifest#>>'{contract,schema_version}'='LF_SANDBOX_CONSTRUCTION_V2'
    AND v.manifest_sha256=d.dispatch_scope#>>'{sandbox_construction,manifest_sha256}'
    AND c.status='ACTIVE_ENFORCEMENT'
    AND c.contract_sha ~ '^[0-9a-f]{64}$'
    AND private.lf_component_digest_v1(c.allowed->'sandbox_construction')
      =d.dispatch_scope#>>'{sandbox_construction,policy_sha256}'
),
-- Begin shared resolver
targets AS MATERIALIZED (
  SELECT a.*, t.target
  FROM authority a CROSS JOIN input i
  CROSS JOIN LATERAL jsonb_array_elements(
    CASE WHEN jsonb_typeof(a.policy->'targets')='array' THEN a.policy->'targets' ELSE '[]'::jsonb END
  ) t(target)
  WHERE a.policy->>'domain_code'=a.pin->>'domain_code'
    AND t.target->>'code'=i.request->>'target_code'
    AND t.target->>'code'=a.pin->>'target_code'
), descriptors AS (
  SELECT t.*, i.request, t.target->'actions'->(i.request->>'action') AS action,
         c.oid AS relation_oid, c.relrowsecurity AS row_security
  FROM targets t CROSS JOIN input i
  LEFT JOIN pg_namespace n ON n.nspname=t.target->>'schema'
  LEFT JOIN pg_class c ON c.relnamespace=n.oid AND c.relname=t.target->>'relation' AND c.relkind IN ('r','p')
), limits AS (
  SELECT d.*,
    CASE WHEN jsonb_typeof(request->'limit')='number' AND request->>'limit' ~ '^[1-9][0-9]{0,9}$'
      THEN (request->>'limit')::bigint END AS requested_rows,
    CASE WHEN jsonb_typeof(action->'max_rows')='number' AND action->>'max_rows' ~ '^[1-9][0-9]{0,9}$'
      THEN (action->>'max_rows')::bigint END AS maximum_rows
  FROM descriptors d
), verified AS (
  SELECT l.*,
    CASE
      WHEN pin->>'scope' IS DISTINCT FROM 'SANDBOX_ONLY'
        OR pin->>'cost_policy' IS DISTINCT FROM 'ZERO_COST_ONLY'
        OR coalesce(pin->>'executor_mode','') NOT IN ('GPT_NATIVE','CLAUDE_NATIVE')
        THEN 'SANDBOX_EXECUTION_SCOPE_DENIED'
      WHEN (lifecycle_state_code='OP_OPERATIONAL'
          OR (lifecycle_state_code='OP_CANDIDATE' AND operation_status='SANDBOX_ACTIVE')) IS NOT TRUE
        THEN 'SANDBOX_OPERATION_LIFECYCLE_DENIED'
      WHEN relation_oid IS NULL OR row_security IS NOT TRUE THEN 'SANDBOX_DESTINATION_UNVERIFIED'
      WHEN nullif(btrim(target->>'invoker_ref'),'') IS NULL
        OR target->>'invoker_ref' IS DISTINCT FROM pin->>'invoker_ref'
        OR request->>'action' IS DISTINCT FROM pin->>'action'
        OR jsonb_typeof(action) IS DISTINCT FROM 'object'
        THEN 'SANDBOX_ACTION_OR_INVOKER_DENIED'
      WHEN coalesce(action->>'effect','') NOT IN ('READ_ONLY','MUTATION')
        THEN 'SANDBOX_EFFECT_UNDETERMINED'
      WHEN action->>'effect'='MUTATION' AND runtime_effect_enabled IS DISTINCT FROM 'true'::jsonb
        THEN 'SANDBOX_CONTRACT_EFFECT_DISABLED'
      WHEN requested_rows IS NULL OR maximum_rows IS NULL OR requested_rows>maximum_rows
        THEN 'SANDBOX_ROW_LIMIT_DENIED'
      WHEN jsonb_typeof(action->'row_constraint') IS DISTINCT FROM 'object'
        OR jsonb_typeof(action#>'{row_constraint,fixed_equals}') IS DISTINCT FROM 'object'
        OR jsonb_typeof(pin->'row_ref') IS NULL
        OR jsonb_typeof(pin->'row_ref') NOT IN ('string','number')
        OR nullif(btrim(pin->>'row_ref'),'') IS NULL
        OR NOT EXISTS (
          SELECT 1 FROM pg_attribute p
          WHERE p.attrelid=l.relation_oid AND p.attnum>0 AND NOT p.attisdropped
            AND p.attname=action#>>'{row_constraint,key}'
        )
        OR EXISTS (
          SELECT 1 FROM jsonb_each(
            CASE WHEN jsonb_typeof(action#>'{row_constraint,fixed_equals}')='object'
              THEN action#>'{row_constraint,fixed_equals}' ELSE '{}'::jsonb END
          ) predicate(column_name,value)
          WHERE predicate.column_name=action#>>'{row_constraint,key}'
            OR jsonb_typeof(predicate.value) NOT IN ('string','number','boolean')
            OR NOT EXISTS (
              SELECT 1 FROM pg_attribute p WHERE p.attrelid=l.relation_oid AND p.attnum>0
                AND NOT p.attisdropped AND p.attname=predicate.column_name
            )
        ) THEN 'SANDBOX_ROW_SCOPE_UNVERIFIED'
      WHEN jsonb_typeof(action->'columns') IS DISTINCT FROM 'array'
        OR jsonb_typeof(request->'columns') IS DISTINCT FROM 'array'
        OR (CASE WHEN jsonb_typeof(request->'columns')='array' THEN jsonb_array_length(request->'columns') ELSE 0 END)=0
        OR EXISTS (
          SELECT 1 FROM jsonb_array_elements(
            CASE WHEN jsonb_typeof(request->'columns')='array' THEN request->'columns' ELSE '[]'::jsonb END
          ) x(value)
          WHERE jsonb_typeof(x.value) IS DISTINCT FROM 'string'
            OR NOT coalesce((action->'columns') @> jsonb_build_array(x.value),false)
            OR NOT EXISTS (
              SELECT 1 FROM pg_attribute p WHERE p.attrelid=l.relation_oid
                AND p.attnum>0 AND NOT p.attisdropped AND p.attname=x.value#>>'{}'
            )
        ) THEN 'SANDBOX_COLUMNS_DENIED'
    END AS rejection
  FROM limits l
), result AS (
  SELECT CASE
    WHEN jsonb_typeof(i.request) IS DISTINCT FROM 'object'
      OR CASE WHEN jsonb_typeof(i.request)='object' THEN
        (i.request - ARRAY['target_code','action','columns','limit']) <> '{}'::jsonb ELSE true END
      OR jsonb_typeof(i.request->'target_code') IS DISTINCT FROM 'string'
      OR jsonb_typeof(i.request->'action') IS DISTINCT FROM 'string'
      THEN jsonb_build_object('state','BLOCK','code','SANDBOX_REQUEST_INVALID')
    WHEN (SELECT count(*) FROM authority)<>1
      THEN jsonb_build_object('state','UNDETERMINED','code','SANDBOX_AUTHORITY_UNRESOLVED')
    WHEN (SELECT count(*) FROM targets)<>1
      THEN jsonb_build_object('state','BLOCK','code','SANDBOX_TARGET_UNRESOLVED')
    ELSE (
      SELECT CASE WHEN rejection IS NOT NULL THEN jsonb_build_object('state','BLOCK','code',rejection)
        ELSE jsonb_build_object(
          'state','READY_FOR_NATIVE_INVOKER','execution_id',execution_id,'dispatch_receipt_id',receipt_id,
          'operation_code',operation_code,'domain_code',policy->>'domain_code','version',bound_version,
          'target_code',target->>'code','target_schema',target->>'schema','target_relation',target->>'relation',
          'invoker_ref',target->>'invoker_ref','action',request->>'action','effect',action->>'effect',
          'columns',request->'columns',
          'row_equals',(action#>'{row_constraint,fixed_equals}')
            || jsonb_build_object(action#>>'{row_constraint,key}',pin->'row_ref'),'limit',requested_rows,
          'scope',pin->>'scope','cost_policy',pin->>'cost_policy',
          'contract_sha256',pin->>'contract_sha256','policy_sha256',pin->>'policy_sha256',
          'manifest_sha256',pin->>'manifest_sha256'
        ) END FROM verified
    )
  END AS plan FROM input i
)
SELECT plan FROM result;
-- End shared resolver
$engine$;

REVOKE ALL ON FUNCTION private.lf_sandbox_construction_plan_v2(text,uuid,jsonb)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION private.lf_sandbox_construction_plan_v2(text,uuid,jsonb) FROM supabase_read_only_user;

-- Begin native effect adapter (exact source mirror, no grants)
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

CREATE FUNCTION private.lf_sandbox_effect_identity_v2(
  p_execution_id text,p_dispatch_receipt_id uuid,p_request jsonb,p_payload jsonb,
  p_lease_owner text,p_lease_fence bigint,p_actor_execution_id text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,public,private AS $identity$
DECLARE
  plan jsonb; guard jsonb; pin jsonb; action_policy jsonb; contract_policy jsonb;
  dispatch private.lf_orchestrator_dispatch_receipts_v1%ROWTYPE;
  execution public.lf_operation_execution%ROWTYPE;
  writer_oid oid; writer_hash text;
  effect_scope text; request_hash text; dispatch_key text;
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
  RETURN jsonb_build_object('schema_version','LF_SANDBOX_PRE_EFFECT_IDENTITY_V1',
    'execution_id',p_execution_id,'dispatch_receipt_id',p_dispatch_receipt_id,
    'operation_code',execution.operation_code,'actor_execution_id',p_actor_execution_id,
    'domain_code',plan->>'domain_code','manifest_sha256',plan->>'manifest_sha256',
    'contract_sha256',plan->>'contract_sha256','policy_sha256',plan->>'policy_sha256',
    'effect_scope',effect_scope,'request_sha256',request_hash,'dispatch_key',dispatch_key,
    'writer_sha256',writer_hash,'row_key',row_key,'plan',plan,'effect_authority',false);
END $identity$;
REVOKE ALL ON FUNCTION private.lf_sandbox_effect_identity_v2(text,uuid,jsonb,jsonb,text,bigint,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.lf_sandbox_construction_apply_v2(
  p_execution_id text,p_dispatch_receipt_id uuid,p_request jsonb,p_payload jsonb,
  p_lease_owner text,p_lease_fence bigint,p_actor_execution_id text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,public,private AS $apply$
DECLARE
  identity jsonb; plan jsonb; writer_hash text;
  effect_scope text; request_hash text; dispatch_key text; reservation jsonb;
  rows_read jsonb; observed jsonb; result jsonb; receipt jsonb; completion jsonb;
  row_key uuid;
BEGIN
  identity:=private.lf_sandbox_effect_identity_v2(p_execution_id,p_dispatch_receipt_id,p_request,p_payload,p_lease_owner,p_lease_fence,p_actor_execution_id);
  plan:=identity->'plan';
  writer_hash:=identity->>'writer_sha256';
  effect_scope:=identity->>'effect_scope';
  request_hash:=identity->>'request_sha256';
  dispatch_key:=identity->>'dispatch_key';
  row_key:=(identity->>'row_key')::uuid;
  -- Installation-only hold. The agreed typed effect identity is produced above.
  -- A later governed revision must connect the real carrier/ledger authority
  -- here, in this transaction. Neither an OIDC envelope digest nor a computed
  -- normative status is authority. Do not remove this hold before that link.
  RAISE EXCEPTION 'SANDBOX_PRE_RESERVATION_AUTHORITY_NOT_CONNECTED';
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
    'dispatch_receipt_id',p_dispatch_receipt_id,'operation_code',identity->>'operation_code','domain_code',plan->>'domain_code',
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

-- Self-description comes from the same immutable capability version, not a new
-- catalog. The carrier still owns caller authentication; these helpers are private.
CREATE FUNCTION private.lf_sandbox_bound_material_v2(p_execution_id text,p_dispatch_receipt_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog,public,private AS $context$
 SELECT jsonb_build_object('manifest',v.manifest,'manifest_sha256',v.manifest_sha256,
   'operation_code',e.operation_code,'pin',d.dispatch_scope->'sandbox_construction',
   'dispatch_scope',d.dispatch_scope,'receipt_id',d.receipt_id)
 FROM private.lf_orchestrator_dispatch_receipts_v1 d
 JOIN public.lf_operation_execution e ON e.execution_id=d.consumer_execution_id
 JOIN public.lf_capability_binding b ON b.execution_id=e.execution_id AND b.capability_code=d.capability_code
 JOIN public.lf_capability_version_registry v ON v.capability_code=b.capability_code
   AND v.version=b.bound_version AND v.manifest_sha256=b.bound_manifest_sha256
 WHERE d.receipt_id=p_dispatch_receipt_id AND e.execution_id=p_execution_id
   AND d.capability_code='SANDBOX_CONSTRUCTION' AND b.binding_state IN ('BOUND','PINNED')
   AND v.release_state='RELEASED'
   AND v.manifest#>>'{contract,operation_catalog,schema_version}'='LF_CAPABILITY_OPERATION_CATALOG_V1'
   AND v.manifest_sha256=d.dispatch_scope#>>'{sandbox_construction,manifest_sha256}'
   AND e.manifest->'sandbox_construction'=d.dispatch_scope->'sandbox_construction'
   AND public.fn_lf_capability_orchestrator_entry_guard_v1(e.execution_id,d.capability_code,d.plan_digest,d.receipt_id)->'ready'='true'::jsonb;
$context$;

CREATE FUNCTION private.lf_sandbox_operation_describe_v2(p_execution_id text,p_dispatch_receipt_id uuid,p_operation_code text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog,public,private AS $describe$
DECLARE material jsonb; descriptor jsonb;
BEGIN
  material:=private.lf_sandbox_bound_material_v2(p_execution_id,p_dispatch_receipt_id);
  IF material IS NULL THEN RETURN jsonb_build_object('state','UNDETERMINED','code','SANDBOX_BOUND_CONTEXT_UNATTESTED','effect_authority',false); END IF;
  descriptor:=material#>ARRAY['manifest','contract','operation_catalog','operations',p_operation_code];
  IF jsonb_typeof(descriptor) IS DISTINCT FROM 'object' THEN
    RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_OPERATION_UNDECLARED','effect_authority',false);
  END IF;
  RETURN jsonb_build_object('state','DECLARED','operation_code',p_operation_code,
    'manifest_sha256',material->>'manifest_sha256','operation_descriptor',descriptor,
    'handler_state',descriptor#>>'{handler,state}','effect_authority',false);
END $describe$;

-- Read the actual existing run and canonical effect ledger. No self-certified
-- state and no claim that an audit row proves construction or publication.
CREATE FUNCTION private.lf_sandbox_run_inspect_v2(p_execution_id text,p_dispatch_receipt_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog,public,private AS $inspect$
DECLARE material jsonb; pin jsonb; run_row jsonb; proof jsonb; n integer; pending integer; row_key uuid;
BEGIN
  material:=private.lf_sandbox_bound_material_v2(p_execution_id,p_dispatch_receipt_id);
  IF material IS NULL THEN RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_BOUND_CONTEXT_UNATTESTED','effect_authority',false); END IF;
  pin:=material->'pin';
  IF pin->>'scope' IS DISTINCT FROM 'SANDBOX_ONLY' OR pin->>'action' IS DISTINCT FROM 'REGISTER_RUN'
     OR pin->>'invoker_ref' IS DISTINCT FROM 'private.lf_sandbox_run_record_v2(text,jsonb,jsonb)'
     OR coalesce(pin->>'row_ref','') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' THEN
    RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_INSPECTION_SCOPE_DENIED','effect_authority',false);
  END IF;
  row_key:=(pin->>'row_ref')::uuid;
  SELECT to_jsonb(r) INTO run_row FROM public.lf_sandbox_runs r WHERE r.run_id=row_key
    AND r.operation_code=material->>'operation_code' AND r.created_by=p_execution_id
    AND r.updated_by_execution_id=p_execution_id AND r.production_blocked AND r.execution_mode='DRY_RUN'
    AND r.run_notes=('SANDBOX_DOMAIN:'||(pin->>'domain_code'));
  SELECT count(*), (jsonb_agg(g.receipt)->0) INTO n,proof FROM public.lf_operation_effect_guard g
    WHERE g.execution_id=p_execution_id AND g.state='SUCCEEDED'
      AND g.receipt->>'dispatch_receipt_id'=p_dispatch_receipt_id::text
      AND g.receipt->>'schema_version'='LF_SANDBOX_EFFECT_RECEIPT_V2'
      AND g.receipt->>'manifest_sha256'=material->>'manifest_sha256'
      AND g.receipt->>'operation_code'=material->>'operation_code'
      AND g.receipt->>'domain_code'=pin->>'domain_code'
      AND g.receipt->>'contract_sha256'=pin->>'contract_sha256'
      AND g.receipt->>'policy_sha256'=pin->>'policy_sha256'
      AND g.receipt#>>'{row_equals,run_id}'=row_key::text
      AND g.receipt->'production_effect_authorized'='false'::jsonb
      AND g.receipt->>'request_sha256'=g.effect_request_sha256;
  IF n=0 AND run_row IS NULL THEN
    SELECT count(*) INTO pending FROM public.lf_operation_effect_guard g
      WHERE g.execution_id=p_execution_id AND g.state='RESERVED'
      AND g.effect_scope LIKE 'SANDBOX:%';
    RETURN jsonb_build_object('state',CASE WHEN pending=0 THEN 'NOT_STARTED' ELSE 'EFFECT_RESERVED' END,
      'execution_id',p_execution_id,'construction_verified',false,'effect_authority',false);
  END IF;
  IF n<>1 OR run_row IS NULL OR private.lf_component_digest_v1(run_row) IS DISTINCT FROM proof->>'row_sha256' THEN
    RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_RUN_READBACK_MISMATCH','construction_verified',false,'effect_authority',false);
  END IF;
  RETURN jsonb_build_object('state','VERIFIED_RUN_RECORD','execution_id',p_execution_id,
    'run_id',row_key,'run_status',run_row->>'run_status','receipt',proof,
    'construction_verified',false,'publication_authorized',false,'effect_authority',false);
END $inspect$;

-- Native cognition supplies artifact bytes. This deterministic assembler verifies
-- the exact dispatched input, scoped contract, safe paths, size and content hashes.
-- It does not execute code, mutate a repository, register or publish a revision.
CREATE FUNCTION private.lf_sandbox_prepare_bundle_v2(p_execution_id text,p_dispatch_receipt_id uuid,p_request jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog,public,private AS $build$
DECLARE material jsonb; pin jsonb; policy jsonb; item jsonb; normalized jsonb:='[]'::jsonb;
  path text; content text; seen text[]:=ARRAY[]::text[]; byte_count bigint:=0; bundle jsonb;
  max_files integer; max_bytes bigint; prefix text;
BEGIN
  material:=private.lf_sandbox_bound_material_v2(p_execution_id,p_dispatch_receipt_id);
  IF material IS NULL THEN RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_BOUND_CONTEXT_UNATTESTED'); END IF;
  pin:=material->'pin';
  IF pin->>'scope' IS DISTINCT FROM 'SANDBOX_ONLY' OR pin->>'cost_policy' IS DISTINCT FROM 'ZERO_COST_ONLY'
     OR coalesce(pin->>'executor_mode','') NOT IN ('GPT_NATIVE','CLAUDE_NATIVE')
     OR pin->>'action' IS DISTINCT FROM 'BUILD_CANDIDATE'
     OR private.lf_component_digest_v1(p_request) IS DISTINCT FROM pin->>'payload_sha256'
     OR jsonb_typeof(p_request) IS DISTINCT FROM 'object'
     OR (p_request-ARRAY['target_kind','target_code','artifacts']) <> '{}'::jsonb
     OR jsonb_typeof(p_request->'artifacts') IS DISTINCT FROM 'array'
     OR jsonb_typeof(p_request->'target_kind') IS DISTINCT FROM 'string'
     OR jsonb_typeof(p_request->'target_code') IS DISTINCT FROM 'string'
     OR p_request->>'target_kind' IS DISTINCT FROM pin->>'target_kind'
     OR p_request->>'target_code' IS DISTINCT FROM pin->>'target_code' THEN
    RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_BUILD_REQUEST_DENIED');
  END IF;
  SELECT c.allowed->'artifact_construction' INTO policy FROM public.lf_operation_contracts c
    JOIN public.lf_operation_registry o USING(operation_code)
    WHERE c.operation_code=material->>'operation_code' AND c.contract_code=pin->>'contract_code'
      AND c.contract_sha=pin->>'contract_sha256' AND c.contract_sha ~ '^[0-9a-f]{64}$' AND c.status='ACTIVE_ENFORCEMENT'
      AND (o.lifecycle_state_code='OP_OPERATIONAL' OR (o.lifecycle_state_code='OP_CANDIDATE' AND o.status='SANDBOX_ACTIVE'));
  IF policy IS NULL OR private.lf_component_digest_v1(policy) IS DISTINCT FROM pin->>'policy_sha256'
     OR policy->>'domain_code' IS DISTINCT FROM pin->>'domain_code'
     OR policy->'candidate_build_enabled' IS DISTINCT FROM 'true'::jsonb
     OR NOT coalesce(policy->'target_kinds' @> jsonb_build_array(p_request->>'target_kind'),false)
     OR policy->>'target_code' IS DISTINCT FROM p_request->>'target_code'
     OR coalesce(policy->>'max_files','') !~ '^[1-9][0-9]{0,2}$'
     OR coalesce(policy->>'max_bytes','') !~ '^[1-9][0-9]{0,6}$' THEN
    RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_BUILD_POLICY_DENIED');
  END IF;
  max_files:=(policy->>'max_files')::integer; max_bytes:=(policy->>'max_bytes')::bigint; prefix:=policy->>'path_prefix';
  IF prefix IS NULL OR prefix !~ '^[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)*/$'
     OR jsonb_array_length(p_request->'artifacts') NOT BETWEEN 1 AND least(max_files,100)
     OR max_bytes>1000000 THEN RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_BUILD_LIMIT_DENIED'); END IF;
  FOR item IN SELECT value FROM jsonb_array_elements(p_request->'artifacts') LOOP
    path:=item->>'path'; content:=item->>'content';
    IF jsonb_typeof(item) IS DISTINCT FROM 'object' OR (item-ARRAY['path','content','sha256']) <> '{}'::jsonb
       OR jsonb_typeof(item->'path') IS DISTINCT FROM 'string' OR jsonb_typeof(item->'content') IS DISTINCT FROM 'string'
       OR path !~ '^[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)*/[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)*$'
       OR left(path,length(prefix)) IS DISTINCT FROM prefix OR length(path)>512 OR path=ANY(seen)
       OR encode(sha256(convert_to(content,'UTF8')),'hex') IS DISTINCT FROM item->>'sha256' THEN
      RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_BUILD_ARTIFACT_DENIED');
    END IF;
    seen:=array_append(seen,path); byte_count:=byte_count+octet_length(convert_to(content,'UTF8'));
    IF byte_count>max_bytes THEN RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_BUILD_LIMIT_DENIED'); END IF;
    normalized:=normalized||jsonb_build_array(item);
  END LOOP;
  SELECT jsonb_agg(value ORDER BY value->>'path') INTO normalized FROM jsonb_array_elements(normalized);
  bundle:=jsonb_build_object('schema_version','LF_SANDBOX_CANDIDATE_BUNDLE_V1','scope','SANDBOX_ONLY',
    'execution_id',p_execution_id,'dispatch_receipt_id',p_dispatch_receipt_id,'operation_code',material->>'operation_code',
    'domain_code',pin->>'domain_code','target_kind',p_request->>'target_kind','target_code',p_request->>'target_code',
    'contract_sha256',pin->>'contract_sha256','manifest_sha256',material->>'manifest_sha256',
    'artifacts',normalized,'byte_count',byte_count);
  RETURN jsonb_build_object('state','CANDIDATE_PREPARED','bundle',bundle,
    'bundle_sha256',private.lf_component_digest_v1(bundle),'quality_state','QUALITY_PENDING',
    'registered',false,'publication_authorized',false,'effect_authority',false);
END $build$;

REVOKE ALL ON FUNCTION private.lf_sandbox_bound_material_v2(text,uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_sandbox_operation_describe_v2(text,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_sandbox_run_inspect_v2(text,uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_sandbox_prepare_bundle_v2(text,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- Pure, capability-agnostic descriptor projection. Never selects a revision,
-- authenticates a caller or grants an effect. The trusted reader supplies the
-- exact manifest; L3/L4 stay with the existing transport and evidence ledger.
CREATE FUNCTION private.lf_capability_operation_descriptor_project_v1(p_manifest jsonb,p_level text,p_operation_code text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog,public,private AS $projection$
DECLARE c jsonb; op jsonb; result jsonb;
BEGIN
  c:=p_manifest#>'{contract,operation_catalog}';
  IF c->>'schema_version' IS DISTINCT FROM 'LF_CAPABILITY_OPERATION_CATALOG_V1'
     OR jsonb_typeof(c->'operations') IS DISTINCT FROM 'object'
     OR c->'semantic_signals_authority' IS DISTINCT FROM 'false'::jsonb
     OR nullif(p_manifest->>'capability_code','') IS NULL
     OR nullif(p_manifest->>'version','') IS NULL THEN
    RETURN jsonb_build_object('state','BLOCK','code','CAPABILITY_DESCRIPTOR_INVALID','effect_authority',false);
  END IF;
  IF p_level='L0' AND p_operation_code IS NULL THEN
    SELECT jsonb_build_object('purpose',c->>'purpose','semantic_signals',
      coalesce((SELECT jsonb_agg(DISTINCT s.value) FROM jsonb_each(c->'operations') x
      CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(x.value->'semantic_signals')='array' THEN x.value->'semantic_signals' ELSE '[]'::jsonb END) s(value)),'[]'::jsonb))
      INTO result;
  ELSIF p_level='L1' AND p_operation_code IS NULL THEN
    SELECT coalesce(jsonb_agg(jsonb_build_object('operation_code',x.key,'purpose',x.value->>'purpose',
      'stage',x.value->>'stage','owner',x.value->>'owner','handler_state',x.value#>>'{handler,state}',
      'effect',x.value->>'effect','availability',x.value->>'availability') ORDER BY x.key),'[]'::jsonb)
      INTO result FROM jsonb_each(c->'operations') x;
  ELSIF p_level='L2' AND p_operation_code IS NOT NULL THEN
    op:=c->'operations'->p_operation_code;
    IF jsonb_typeof(op) IS DISTINCT FROM 'object' THEN
      RETURN jsonb_build_object('state','BLOCK','code','CAPABILITY_OPERATION_UNDECLARED','effect_authority',false);
    END IF;
    result:=op;
  ELSE
    RETURN jsonb_build_object('state','BLOCK','code','CAPABILITY_DESCRIPTOR_LEVEL_DENIED','effect_authority',false);
  END IF;
  RETURN jsonb_build_object('state','DECLARED','level',p_level,'capability_code',p_manifest->>'capability_code',
    'version',p_manifest->>'version','descriptor',result,'effect_authority',false);
END $projection$;
REVOKE ALL ON FUNCTION private.lf_capability_operation_descriptor_project_v1(jsonb,text,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.lf_sandbox_operation_descriptor_read_v2(p_execution_id text,p_dispatch_receipt_id uuid,p_level text,p_operation_code text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog,public,private AS $read$
DECLARE material jsonb; projected jsonb;
BEGIN
  material:=private.lf_sandbox_bound_material_v2(p_execution_id,p_dispatch_receipt_id);
  IF material IS NULL THEN
    RETURN jsonb_build_object('state','UNDETERMINED','code','SANDBOX_BOUND_CONTEXT_UNATTESTED','effect_authority',false);
  END IF;
  projected:=private.lf_capability_operation_descriptor_project_v1(material->'manifest',p_level,p_operation_code);
  RETURN projected||jsonb_build_object('manifest_sha256',material->>'manifest_sha256');
END $read$;
REVOKE ALL ON FUNCTION private.lf_sandbox_operation_descriptor_read_v2(text,uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;

-- Read-only candidate successor. Exact base and delta are pinned in the
-- existing dispatch; the existing BUILD handler validates the derived bytes.
-- This is integrity/impact evidence, not registration or historic authority.
CREATE FUNCTION private.lf_sandbox_prepare_successor_v2(p_execution_id text,p_dispatch_receipt_id uuid,p_base jsonb,p_base_sha256 text,p_delta jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog,public,private AS $successor$
DECLARE material jsonb; pin jsonb; item jsonb; path text; files jsonb:='{}'; original jsonb;
  seen text[]:=ARRAY[]::text[]; removals text[]:=ARRAY[]::text[]; changed text[]:=ARRAY[]::text[];
  added text[]:=ARRAY[]::text[]; removed text[]:=ARRAY[]::text[]; unchanged text[]:=ARRAY[]::text[];
  request jsonb; result jsonb; bytes bigint:=0;
BEGIN
  material:=private.lf_sandbox_bound_material_v2(p_execution_id,p_dispatch_receipt_id);
  IF material IS NULL THEN RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_BOUND_CONTEXT_UNATTESTED'); END IF;
  pin:=material->'pin';
  IF jsonb_typeof(p_base) IS DISTINCT FROM 'object' OR jsonb_typeof(p_delta) IS DISTINCT FROM 'object'
     OR coalesce(p_base_sha256,'') !~ '^[0-9a-f]{64}$'
     OR octet_length(p_base::text)>3000000 OR octet_length(p_delta::text)>3000000
     OR private.lf_component_digest_v1(p_base) IS DISTINCT FROM p_base_sha256
     OR pin->>'base_bundle_sha256' IS DISTINCT FROM p_base_sha256
     OR pin->>'delta_sha256' IS DISTINCT FROM private.lf_component_digest_v1(p_delta)
     OR p_base->>'schema_version' IS DISTINCT FROM 'LF_SANDBOX_CANDIDATE_BUNDLE_V1'
     OR p_base->>'scope' IS DISTINCT FROM 'SANDBOX_ONLY'
     OR p_base->>'domain_code' IS DISTINCT FROM pin->>'domain_code'
     OR p_base->>'operation_code' IS DISTINCT FROM material->>'operation_code'
     OR p_base->>'target_kind' IS DISTINCT FROM pin->>'target_kind'
     OR p_base->>'target_code' IS DISTINCT FROM pin->>'target_code'
     OR nullif(p_base->>'execution_id','') IS NULL
     OR p_base->>'execution_id'=p_execution_id
     OR p_base->>'dispatch_receipt_id' IS NOT DISTINCT FROM p_dispatch_receipt_id::text
     OR coalesce(p_base->>'dispatch_receipt_id','') !~ '^[0-9a-fA-F-]{36}$'
     OR coalesce(p_base->>'contract_sha256','') !~ '^[0-9a-f]{64}$'
     OR coalesce(p_base->>'manifest_sha256','') !~ '^[0-9a-f]{64}$'
     OR jsonb_typeof(p_base->'artifacts') IS DISTINCT FROM 'array'
     OR jsonb_typeof(p_delta->'upserts') IS DISTINCT FROM 'array'
     OR jsonb_typeof(p_delta->'remove_paths') IS DISTINCT FROM 'array'
     OR (p_delta-ARRAY['upserts','remove_paths']) <> '{}'::jsonb THEN
    RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_SUCCESSOR_SCOPE_OR_PIN_DENIED');
  END IF;
  IF jsonb_array_length(p_base->'artifacts') NOT BETWEEN 1 AND 100
     OR jsonb_array_length(p_delta->'upserts')>100 OR jsonb_array_length(p_delta->'remove_paths')>100 THEN
    RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_SUCCESSOR_LIMIT_DENIED');
  END IF;
  FOR item IN SELECT value FROM jsonb_array_elements(p_base->'artifacts') LOOP
    path:=item->>'path';
    IF jsonb_typeof(item) IS DISTINCT FROM 'object' OR (item-ARRAY['path','content','sha256'])<>'{}'::jsonb
       OR jsonb_typeof(item->'path') IS DISTINCT FROM 'string' OR jsonb_typeof(item->'content') IS DISTINCT FROM 'string'
       OR path !~ '^[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)*/[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)*$'
       OR length(path)>512 OR path=ANY(seen)
       OR encode(sha256(convert_to(item->>'content','UTF8')),'hex') IS DISTINCT FROM item->>'sha256' THEN
      RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_SUCCESSOR_BASE_INVALID');
    END IF;
    bytes:=bytes+octet_length(convert_to(item->>'content','UTF8'));
    seen:=array_append(seen,path); files:=files||jsonb_build_object(path,item);
  END LOOP;
  IF bytes>1000000 OR to_jsonb(bytes) IS DISTINCT FROM p_base->'byte_count' THEN
    RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_SUCCESSOR_BASE_INVALID');
  END IF;
  original:=files;
  FOR item IN SELECT value FROM jsonb_array_elements(p_delta->'remove_paths') LOOP
    IF jsonb_typeof(item) IS DISTINCT FROM 'string' THEN
      RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_SUCCESSOR_DELTA_INVALID');
    END IF;
    path:=item#>>'{}';
    IF NOT (files ? path) OR path=ANY(removals) THEN
      RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_SUCCESSOR_DELTA_INVALID');
    END IF;
    removals:=array_append(removals,path); removed:=array_append(removed,path); files:=files-path;
  END LOOP;
  seen:=ARRAY[]::text[];
  FOR item IN SELECT value FROM jsonb_array_elements(p_delta->'upserts') LOOP
    path:=item->>'path';
    IF jsonb_typeof(item) IS DISTINCT FROM 'object' OR jsonb_typeof(item->'path') IS DISTINCT FROM 'string'
       OR path=ANY(seen) OR path=ANY(removals) THEN
      RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_SUCCESSOR_DELTA_INVALID');
    END IF;
    seen:=array_append(seen,path); files:=files||jsonb_build_object(path,item);
  END LOOP;
  IF files=original THEN RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_SUCCESSOR_NO_CHANGE'); END IF;
  FOR path IN SELECT key FROM jsonb_each(files) ORDER BY key LOOP
    IF NOT (original ? path) THEN added:=array_append(added,path);
    ELSIF files->path IS DISTINCT FROM original->path THEN changed:=array_append(changed,path);
    ELSE unchanged:=array_append(unchanged,path); END IF;
  END LOOP;
  SELECT jsonb_build_object('target_kind',pin->>'target_kind','target_code',pin->>'target_code',
    'artifacts',coalesce(jsonb_agg(value ORDER BY key),'[]'::jsonb)) INTO request FROM jsonb_each(files);
  result:=private.lf_sandbox_prepare_bundle_v2(p_execution_id,p_dispatch_receipt_id,request);
  IF result->>'state' IS DISTINCT FROM 'CANDIDATE_PREPARED' THEN RETURN result; END IF;
  RETURN jsonb_build_object('state','SUCCESSOR_CANDIDATE_PREPARED','base_bundle_sha256',p_base_sha256,
    'delta_sha256',private.lf_component_digest_v1(p_delta),'successor',result,
    'impact',jsonb_build_object('added',to_jsonb(added),'changed',to_jsonb(changed),'removed',to_jsonb(removed),'unchanged',to_jsonb(unchanged)),
    'base_material_verified',true,'lineage_authority_verified',false,'publication_authorized',false,'effect_authority',false);
END $successor$;
REVOKE ALL ON FUNCTION private.lf_sandbox_prepare_successor_v2(text,uuid,jsonb,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- A revert is a NEW candidate from exact previous material, not a persisted
-- compensation or a change to CURRENT. All authority remains with the bound
-- BUILD policy and pinned exact base, restore material, delta and request.
CREATE FUNCTION private.lf_sandbox_prepare_restore_v2(p_execution_id text,p_dispatch_receipt_id uuid,p_base jsonb,p_base_sha256 text,p_restore jsonb,p_restore_sha256 text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog,public,private AS $restore$
DECLARE material jsonb; pin jsonb; item jsonb; path text; prior_files jsonb:='{}'; restore_files jsonb:='{}';
  seen text[]:=ARRAY[]::text[]; bytes bigint:=0; delta jsonb; result jsonb;
BEGIN
  material:=private.lf_sandbox_bound_material_v2(p_execution_id,p_dispatch_receipt_id);
  IF material IS NULL THEN RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_BOUND_CONTEXT_UNATTESTED'); END IF;
  pin:=material->'pin';
  IF jsonb_typeof(p_base) IS DISTINCT FROM 'object' OR jsonb_typeof(p_restore) IS DISTINCT FROM 'object'
     OR octet_length(p_base::text)>3000000 OR octet_length(p_restore::text)>3000000
     OR coalesce(p_restore_sha256,'') !~ '^[0-9a-f]{64}$'
     OR private.lf_component_digest_v1(p_restore) IS DISTINCT FROM p_restore_sha256
     OR pin->>'restore_bundle_sha256' IS DISTINCT FROM p_restore_sha256
     OR p_restore->>'schema_version' IS DISTINCT FROM 'LF_SANDBOX_CANDIDATE_BUNDLE_V1'
     OR p_restore->>'scope' IS DISTINCT FROM 'SANDBOX_ONLY'
     OR p_restore->>'domain_code' IS DISTINCT FROM pin->>'domain_code'
     OR p_restore->>'operation_code' IS DISTINCT FROM material->>'operation_code'
     OR p_restore->>'target_kind' IS DISTINCT FROM pin->>'target_kind'
     OR p_restore->>'target_code' IS DISTINCT FROM pin->>'target_code'
     OR nullif(p_restore->>'execution_id','') IS NULL
     OR p_restore->>'execution_id'=p_execution_id
     OR p_restore->>'dispatch_receipt_id' IS NOT DISTINCT FROM p_dispatch_receipt_id::text
     OR coalesce(p_restore->>'dispatch_receipt_id','') !~ '^[0-9a-fA-F-]{36}$'
     OR coalesce(p_restore->>'contract_sha256','') !~ '^[0-9a-f]{64}$'
     OR coalesce(p_restore->>'manifest_sha256','') !~ '^[0-9a-f]{64}$'
     OR jsonb_typeof(p_base->'artifacts') IS DISTINCT FROM 'array'
     OR jsonb_typeof(p_restore->'artifacts') IS DISTINCT FROM 'array' THEN
    RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_RESTORE_SCOPE_OR_PIN_DENIED');
  END IF;
  IF jsonb_array_length(p_base->'artifacts') NOT BETWEEN 1 AND 100 OR jsonb_array_length(p_restore->'artifacts') NOT BETWEEN 1 AND 100 THEN
    RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_RESTORE_LIMIT_DENIED');
  END IF;
  FOR item IN SELECT value FROM jsonb_array_elements(p_base->'artifacts') LOOP
    path:=item->>'path';
    IF jsonb_typeof(item) IS DISTINCT FROM 'object' OR jsonb_typeof(item->'path') IS DISTINCT FROM 'string' OR path=ANY(seen) THEN
      RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_RESTORE_BASE_INVALID');
    END IF;
    seen:=array_append(seen,path);prior_files:=prior_files||jsonb_build_object(path,item);
  END LOOP;
  seen:=ARRAY[]::text[];
  FOR item IN SELECT value FROM jsonb_array_elements(p_restore->'artifacts') LOOP
    path:=item->>'path';
    IF jsonb_typeof(item) IS DISTINCT FROM 'object' OR (item-ARRAY['path','content','sha256'])<>'{}'::jsonb
       OR jsonb_typeof(item->'path') IS DISTINCT FROM 'string' OR jsonb_typeof(item->'content') IS DISTINCT FROM 'string'
       OR path !~ '^[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)*/[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)*$'
       OR length(path)>512 OR path=ANY(seen)
       OR encode(sha256(convert_to(item->>'content','UTF8')),'hex') IS DISTINCT FROM item->>'sha256' THEN
      RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_RESTORE_MATERIAL_INVALID');
    END IF;
    bytes:=bytes+octet_length(convert_to(item->>'content','UTF8'));
    seen:=array_append(seen,path);restore_files:=restore_files||jsonb_build_object(path,item);
  END LOOP;
  IF bytes>1000000 OR to_jsonb(bytes) IS DISTINCT FROM p_restore->'byte_count' THEN
    RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_RESTORE_MATERIAL_INVALID');
  END IF;
  SELECT jsonb_build_object('upserts',coalesce((SELECT jsonb_agg(value ORDER BY key) FROM jsonb_each(restore_files) WHERE prior_files->key IS DISTINCT FROM value),'[]'::jsonb),
    'remove_paths',coalesce((SELECT jsonb_agg(key ORDER BY key) FROM jsonb_each(prior_files) WHERE NOT (restore_files ? key)),'[]'::jsonb)) INTO delta;
  result:=private.lf_sandbox_prepare_successor_v2(p_execution_id,p_dispatch_receipt_id,p_base,p_base_sha256,delta);
  IF result->>'state' IS DISTINCT FROM 'SUCCESSOR_CANDIDATE_PREPARED' THEN RETURN result; END IF;
  IF result#>'{successor,bundle,artifacts}' IS DISTINCT FROM (SELECT jsonb_agg(value ORDER BY key) FROM jsonb_each(restore_files)) THEN
    RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_RESTORE_READBACK_MISMATCH');
  END IF;
  RETURN result||jsonb_build_object('state','RESTORE_CANDIDATE_PREPARED','restore_bundle_sha256',p_restore_sha256,
    'persistent_compensation_performed',false,'lineage_authority_verified',false);
END $restore$;
REVOKE ALL ON FUNCTION private.lf_sandbox_prepare_restore_v2(text,uuid,jsonb,text,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;

-- CLOSE material only: recompute exact BUILD output using the original bound
-- request; never equate byte integrity with functional or overall closure.
CREATE FUNCTION private.lf_sandbox_close_material_v2(p_execution_id text,p_dispatch_receipt_id uuid,p_request jsonb,p_expected_bundle_sha256 text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog,public,private AS $close$
DECLARE result jsonb; receipt jsonb;
BEGIN
  IF coalesce(p_expected_bundle_sha256,'') !~ '^[0-9a-f]{64}$' THEN
    RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_CLOSE_DIGEST_INVALID');
  END IF;
  result:=private.lf_sandbox_prepare_bundle_v2(p_execution_id,p_dispatch_receipt_id,p_request);
  IF result->>'state' IS DISTINCT FROM 'CANDIDATE_PREPARED' THEN RETURN result; END IF;
  IF result->>'bundle_sha256' IS DISTINCT FROM p_expected_bundle_sha256 THEN
    RETURN jsonb_build_object('state','BLOCK','code','SANDBOX_CLOSE_MATERIAL_DRIFT');
  END IF;
  receipt:=jsonb_build_object('schema_version','LF_SANDBOX_MATERIAL_READBACK_V1',
    'execution_id',p_execution_id,'dispatch_receipt_id',p_dispatch_receipt_id,
    'operation_code',result#>>'{bundle,operation_code}','domain_code',result#>>'{bundle,domain_code}',
    'target_kind',result#>>'{bundle,target_kind}','target_code',result#>>'{bundle,target_code}',
    'contract_sha256',result#>>'{bundle,contract_sha256}','manifest_sha256',result#>>'{bundle,manifest_sha256}',
    'bundle_sha256',p_expected_bundle_sha256,'byte_count',result#>'{bundle,byte_count}',
    'material_verified',true,'quality_state','QUALITY_PENDING','overall_closed',false,
    'registered',false,'publication_authorized',false,'effect_authority',false);
  RETURN jsonb_build_object('state','MATERIAL_CLOSED_QUALITY_PENDING','bundle',result->'bundle',
    'material_readback',receipt,'material_readback_sha256',private.lf_component_digest_v1(receipt),
    'overall_closed',false,'publication_authorized',false,'effect_authority',false);
END $close$;
REVOKE ALL ON FUNCTION private.lf_sandbox_close_material_v2(text,uuid,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;

REVOKE ALL ON FUNCTION private.lf_sandbox_effect_identity_v2(text,uuid,jsonb,jsonb,text,bigint,text) FROM supabase_read_only_user;
REVOKE ALL ON FUNCTION private.lf_sandbox_run_record_v2(text,jsonb,jsonb) FROM supabase_read_only_user;
REVOKE ALL ON FUNCTION private.lf_sandbox_construction_apply_v2(text,uuid,jsonb,jsonb,text,bigint,text) FROM supabase_read_only_user;
REVOKE ALL ON FUNCTION private.lf_sandbox_bound_material_v2(text,uuid) FROM supabase_read_only_user;
REVOKE ALL ON FUNCTION private.lf_sandbox_operation_describe_v2(text,uuid,text) FROM supabase_read_only_user;
REVOKE ALL ON FUNCTION private.lf_sandbox_run_inspect_v2(text,uuid) FROM supabase_read_only_user;
REVOKE ALL ON FUNCTION private.lf_sandbox_prepare_bundle_v2(text,uuid,jsonb) FROM supabase_read_only_user;
REVOKE ALL ON FUNCTION private.lf_capability_operation_descriptor_project_v1(jsonb,text,text) FROM supabase_read_only_user;
REVOKE ALL ON FUNCTION private.lf_sandbox_operation_descriptor_read_v2(text,uuid,text,text) FROM supabase_read_only_user;
REVOKE ALL ON FUNCTION private.lf_sandbox_prepare_successor_v2(text,uuid,jsonb,text,jsonb) FROM supabase_read_only_user;
REVOKE ALL ON FUNCTION private.lf_sandbox_prepare_restore_v2(text,uuid,jsonb,text,jsonb,text) FROM supabase_read_only_user;
REVOKE ALL ON FUNCTION private.lf_sandbox_close_material_v2(text,uuid,jsonb,text) FROM supabase_read_only_user;
COMMIT;
