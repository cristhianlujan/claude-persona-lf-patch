-- Install the existing private Harness sandbox readback validators only.
-- No product data, grant, effect reservation, contract activation, or producer/PEP
-- authorization is created here. The authenticated producer and PEP remain
-- independently required before any consumer effect.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_governed_db_materialization_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_DB_MATERIALIZATION_TRAIN_AUTHORITY_REQUIRED'; END IF;
 IF to_regprocedure('private.lf_sha256_jsonb_v1(jsonb)') IS NULL
 OR to_regprocedure('private.lf_sandbox_effect_identity_v2(text,uuid,jsonb,jsonb,text,bigint,text)') IS NULL
 OR to_regclass('private.lf_orchestrator_dispatch_receipts_v1') IS NULL
 OR to_regclass('public.lf_operation_contracts') IS NULL
 THEN RAISE EXCEPTION 'HARNESS_DB_MATERIALIZATION_DEPENDENCY_MISSING'; END IF;
END $authority$;

-- BEGIN EXACT CANDIDATE DEFINITIONS
CREATE OR REPLACE FUNCTION private.lf_harness_sandbox_contract_binding_v1(
 p_execution_id text,p_contract_code text,p_contract_sha text,p_policy_sha text,
 p_target_code text,p_action text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $binding$
DECLARE e public.lf_operation_execution%ROWTYPE; c public.lf_operation_contracts%ROWTYPE;
 policy jsonb; target jsonb; action0 jsonb; matches int; reason0 text;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.status IS DISTINCT FROM 'IN_PROGRESS' THEN
  reason0:='BLOCKED_SANDBOX_EXECUTION_NOT_ACTIVE';
 ELSIF coalesce(p_contract_sha,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_policy_sha,'') !~ '^[0-9a-f]{64}$' THEN
  reason0:='BLOCKED_SANDBOX_CONTRACT_PIN_INVALID';
 ELSE
  SELECT count(*) INTO matches FROM public.lf_operation_contracts x
   WHERE x.operation_code=e.operation_code AND x.status='ACTIVE_ENFORCEMENT'
   AND x.allowed ? 'sandbox_construction';
  IF matches=0 THEN
   -- Missing seed is a governed predecessor obligation, not permission to write.
   RETURN jsonb_build_object('state','SEED_REQUIRED','code','CONTRACT_SEED_BEFORE_CONSUMER',
     'execution_id',p_execution_id,'operation_code',e.operation_code,
     'contract_code',p_contract_code,'contract_sha256',p_contract_sha,
     'policy_sha256',p_policy_sha,'target_code',p_target_code,'action',p_action,
     'required_count',1,'actual_count',0,'scope','SANDBOX_ONLY',
     'required_action','ACTUALIZACION_DB_LF','transport','MIGRATION_VIA_MERGE_TRAIN',
     'prevention_rule','GOVERNED_DB_MATERIALIZATION_REQUIRED',
     'migration_required',true,'migration_idempotent_required',true,
     'source_only_sufficient',false,'consumer_allowed',false,
     'verify_readback_before_consumer',true,'effect_authority',false,
     'production_write_allowed',false);
  ELSIF matches<>1 THEN
   reason0:='BLOCKED_SANDBOX_EFFECT_CONTRACT_NOT_UNIQUE';
  ELSE
   SELECT * INTO c FROM public.lf_operation_contracts x WHERE x.operation_code=e.operation_code
    AND x.status='ACTIVE_ENFORCEMENT' AND x.allowed ? 'sandbox_construction';
   policy:=c.allowed->'sandbox_construction';
   IF c.contract_code IS DISTINCT FROM p_contract_code OR c.contract_sha IS DISTINCT FROM p_contract_sha
    OR private.lf_sha256_jsonb_v1(policy) IS DISTINCT FROM p_policy_sha THEN
    reason0:='BLOCKED_SANDBOX_CONTRACT_PIN_DRIFT';
   ELSIF c.allowed->'sandbox_only' IS DISTINCT FROM 'true'::jsonb
    OR c.allowed->'production_allowed' IS DISTINCT FROM 'false'::jsonb
    OR c.allowed->'runtime_effect_enabled' IS DISTINCT FROM 'true'::jsonb THEN
    reason0:='BLOCKED_SANDBOX_SCOPED_WRITE_NOT_DECLARED';
   ELSIF jsonb_typeof(policy->'targets') IS DISTINCT FROM 'array'
    OR nullif(btrim(policy->>'domain_code'),'') IS NULL THEN
    reason0:='BLOCKED_SANDBOX_TARGET_POLICY_INVALID';
   ELSE
    SELECT count(*),jsonb_agg(x)->0 INTO matches,target
     FROM jsonb_array_elements(policy->'targets') x WHERE x->>'code'=p_target_code;
    action0:=target->'actions'->p_action;
    IF matches<>1 OR jsonb_typeof(action0) IS DISTINCT FROM 'object' THEN
     reason0:='BLOCKED_SANDBOX_TARGET_ACTION_UNBOUND';
    ELSIF action0->>'effect' IS DISTINCT FROM 'MUTATION'
     OR action0->>'mutation_kind' IS DISTINCT FROM 'INSERT_NEW'
     OR action0->'max_rows' IS DISTINCT FROM '1'::jsonb
     OR target->>'schema' IS DISTINCT FROM 'public'
     OR target->>'relation' IS DISTINCT FROM 'lf_sandbox_runs'
     OR target->>'invoker_ref' IS DISTINCT FROM 'private.lf_sandbox_run_record_v2(text,jsonb,jsonb)'
     OR coalesce(action0->>'invoker_definition_sha256','') !~ '^[0-9a-f]{64}$'
     OR action0#>>'{row_constraint,key}' IS DISTINCT FROM 'run_id'
     OR action0#>'{row_constraint,fixed_equals,production_blocked}' IS DISTINCT FROM 'true'::jsonb
     OR action0#>>'{row_constraint,fixed_equals,execution_mode}' IS DISTINCT FROM 'DRY_RUN'
     OR action0#>>'{row_constraint,fixed_equals,operation_code}' IS DISTINCT FROM e.operation_code THEN
     reason0:='BLOCKED_SANDBOX_TYPED_WRITE_SCOPE_INVALID';
    END IF;
   END IF;
  END IF;
 END IF;
 RETURN jsonb_build_object('state',CASE WHEN reason0 IS NULL THEN 'CONTRACT_BOUND' ELSE 'BLOCKED' END,
  'code',reason0,'execution_id',p_execution_id,'operation_code',e.operation_code,
  'contract_code',c.contract_code,'contract_sha256',c.contract_sha,
  'policy_sha256',CASE WHEN reason0 IS NULL THEN p_policy_sha END,
  'target_code',p_target_code,'action',p_action,
  'capability_execution_contract','CAPABILITY_EXECUTION_CONTRACT',
  'effect_class','SANDBOX_SCOPED_WRITE','effect_authority',false);
END $binding$;
REVOKE ALL ON FUNCTION private.lf_harness_sandbox_contract_binding_v1(text,text,text,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- Exact bridge material for the existing pre-reservation seam, not an apply
-- path. The existing private identity verifies lease, dispatch, guard, plan,
-- actor, typed writer, payload, and their digests from the canonical sources.
CREATE OR REPLACE FUNCTION private.lf_harness_sandbox_effect_binding_readback_v1(
 p_execution_id text,p_dispatch_receipt_id uuid,p_request jsonb,p_payload jsonb,
 p_lease_owner text,p_lease_fence bigint,p_actor_execution_id text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $bridge$
DECLARE identity0 jsonb; bound0 jsonb; pin0 jsonb; dispatch0 record;
BEGIN
 -- Resolve the exact dispatcher pin before invoking the identity consumer.
 -- A missing seed cannot authorize, reserve, or execute an effect.
 SELECT d.dispatch_scope,d.consumer_execution_id,d.capability_code
 INTO STRICT dispatch0 FROM private.lf_orchestrator_dispatch_receipts_v1 d
 WHERE d.receipt_id=p_dispatch_receipt_id;
 pin0:=dispatch0.dispatch_scope->'sandbox_construction';
 IF dispatch0.consumer_execution_id IS DISTINCT FROM p_execution_id
  OR dispatch0.capability_code IS DISTINCT FROM 'SANDBOX_CONSTRUCTION'
  OR pin0->>'scope' IS DISTINCT FROM 'SANDBOX_ONLY'
  OR pin0->>'cost_policy' IS DISTINCT FROM 'ZERO_COST_ONLY'
  OR pin0->>'actor_execution_id' IS DISTINCT FROM p_actor_execution_id
  OR nullif(btrim(p_actor_execution_id),'') IS NULL
  OR p_request->>'target_code' IS DISTINCT FROM pin0->>'target_code'
  OR p_request->>'action' IS DISTINCT FROM pin0->>'action'
 THEN
  RAISE EXCEPTION 'BLOCKED_SANDBOX_EFFECT_IDENTITY_UNBOUND';
 END IF;
 bound0:=private.lf_harness_sandbox_contract_binding_v1(p_execution_id,pin0->>'contract_code',
  pin0->>'contract_sha256',pin0->>'policy_sha256',pin0->>'target_code',pin0->>'action');
 IF bound0->>'state' IS DISTINCT FROM 'CONTRACT_BOUND' THEN RETURN bound0; END IF;
 identity0:=private.lf_sandbox_effect_identity_v2(p_execution_id,p_dispatch_receipt_id,
  p_request,p_payload,p_lease_owner,p_lease_fence,p_actor_execution_id);
 IF identity0->>'execution_id' IS DISTINCT FROM p_execution_id
  OR identity0->>'dispatch_receipt_id' IS DISTINCT FROM p_dispatch_receipt_id::text
  OR identity0->>'schema_version' IS DISTINCT FROM 'LF_SANDBOX_PRE_EFFECT_IDENTITY_V1'
  OR identity0->>'contract_sha256' IS DISTINCT FROM pin0->>'contract_sha256'
  OR identity0->>'policy_sha256' IS DISTINCT FROM pin0->>'policy_sha256'
  OR identity0->>'writer_sha256' IS DISTINCT FROM pin0->>'invoker_definition_sha256'
  OR identity0->'effect_authority' IS DISTINCT FROM 'false'::jsonb THEN
  RAISE EXCEPTION 'BLOCKED_SANDBOX_EFFECT_IDENTITY_UNBOUND';
 END IF;
 IF identity0#>>'{plan,target_code}' IS DISTINCT FROM pin0->>'target_code'
  OR identity0#>>'{plan,action}' IS DISTINCT FROM pin0->>'action' THEN
  RAISE EXCEPTION 'BLOCKED_SANDBOX_EFFECT_IDENTITY_UNBOUND';
 END IF;
 RETURN jsonb_build_object('state','BLOCKED','code','SANDBOX_PRE_RESERVATION_AUTHORITY_NOT_CONNECTED',
  'contract_binding',bound0,'identity',identity0,'effect_authority',false,
  'prevention_rule','GOVERNED_DB_MATERIALIZATION_REQUIRED',
  'migration_required',true,'migration_idempotent_required',true,
  'source_only_sufficient',false,'consumer_allowed',false,
  'verify_readback_before_consumer',true,'production_write_allowed',false,
  'next_authority','AUTHENTICATED_OCCURRENCE_PRODUCER_AND_NORMATIVE_PEP');
END $bridge$;
REVOKE ALL ON FUNCTION private.lf_harness_sandbox_effect_binding_readback_v1(text,uuid,jsonb,jsonb,text,bigint,text)
 FROM PUBLIC,anon,authenticated,service_role;
-- END EXACT CANDIDATE DEFINITIONS

REVOKE ALL ON FUNCTION private.lf_harness_sandbox_contract_binding_v1(text,text,text,text,text,text) FROM supabase_read_only_user;
REVOKE ALL ON FUNCTION private.lf_harness_sandbox_effect_binding_readback_v1(text,uuid,jsonb,jsonb,text,bigint,text) FROM supabase_read_only_user;
COMMIT;
