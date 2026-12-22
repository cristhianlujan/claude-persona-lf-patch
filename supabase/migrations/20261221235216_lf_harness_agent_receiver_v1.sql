BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_agent_receiver_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'P5B_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the exact authorized Train execution.'; END IF;
END $authority$;


DO $preflight$
DECLARE drift jsonb;
BEGIN
 -- Exact production predecessors, read from pg_proc.prosrc (2026-12-21 UTC).
 -- Collect every drift/missing function before any candidate write.
 WITH expected(signature,expected_sha256) AS (VALUES
   ('private.fn_lf_harness_lease_guard_v1()','af28f192e1d9db924c46f412d511f20f50eaeb86568e482beb70ddee68697dad'),
   ('private.lf_execution_lane_v1(text)','6ef0a73a39eb58c4b8e384564cadf76aab09b23a1919cb28f3566bc75fdb1e1f'),
   ('public.lf_execution_owner_declare_v1(text,text,text)','ce9d73dad46d463a6b4e138ddc27348827c1f0e2d44777aed754f9b4b037880f'),
   ('public.lf_execution_pin_produce_v1(text,text,text,text,text,jsonb)','d7b39ff8318802ae086bcc3afe7e29d766993621beb471df7a2c2121c97eb2d0'),
   ('public.lf_harness_dispatch_claim_v1(text,text)','7d5163208a7105e75887477fbbec54653d587fc0505472e51a2cf22024b674c6')
 ), observed AS (
  SELECT e.*,encode(sha256(convert_to(p.prosrc,'UTF8')),'hex') AS observed_sha256
  FROM expected e LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e.signature)
 )
 SELECT jsonb_agg(to_jsonb(o) ORDER BY signature) INTO drift
 FROM observed o WHERE observed_sha256 IS DISTINCT FROM expected_sha256;
 IF drift IS NOT NULL THEN
  RAISE EXCEPTION 'P5B_PREDECESSOR_DRIFT' USING
   DETAIL=drift::text,
   HINT='Recover all five exact published definitions and reconcile each diff against pg_get_functiondef; requalify P5b before retrying. Do not overwrite drifted predecessors.';
 END IF;
 IF to_regprocedure('public.lf_harness_agent_resolve_v1(text,text,text,jsonb)') IS NULL
 OR to_regprocedure('public.fn_lf_operation_acquire_lease_v1(text,text,integer,text)') IS NULL
 OR to_regprocedure('private.lf_d06_validation_run_v1(text,text,text,jsonb,jsonb)') IS NULL
 OR to_regclass('private.lf_harness_dispatch_config_v1') IS NULL
 THEN RAISE EXCEPTION 'P5B_PREDECESSOR_REQUIRED' USING HINT='Recover the exact published P5a/P4 and dispatch/lease sources before replay.'; END IF;
END $preflight$;

-- P5b: opt-in receiver, immutable handoff, existing queue and lease. No effect authority.
-- Numeric defaults are candidate Núcleo data, not caller choices.
INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,description)
VALUES ('NUCLEO','P5_CONTEXT_MAX_BYTES','16000','INTEGER','REAL','Maximum UTF8 bytes in a public contract projection'),
 ('NUCLEO','P5_RESULT_MAX_BYTES','12000','INTEGER','REAL','Maximum UTF8 bytes in G05 material'),
 ('NUCLEO','P5_MAX_REFERENCES','16','INTEGER','REAL','Maximum contract input references'),
 ('NUCLEO','P5_LEASE_SECONDS','120','INTEGER','REAL','Receiver lease duration in seconds')
ON CONFLICT DO NOTHING;

INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion) VALUES
('GOVERNANCE_APPROVAL_P5_RECEIVER_AUTH','MODULO.D06','Receiver identity or owner pin differs','Recover the exact OIDC execution and owner binding.'),
('IDEMPOTENCY_CONCURRENCY_P5_CLAIM_HELD','MODULO.D06','A receiver already owns a claim','Reconsult the same dispatch at the persisted claim deadline.'),
('IDEMPOTENCY_CONCURRENCY_P5_LEASE_HELD','MODULO.D06','Lease is held by a live receiver','Reconsult at persisted lease expiry.'),
('IDEMPOTENCY_CONCURRENCY_P5_RECEIVER_ACTIVE','MODULO.D06','Existing carrier cannot be replaced','Continue the existing carrier; do not transfer an active lease or claim.'),
('DEPENDENCIES_P5_CONTRACT_UNAVAILABLE','MODULO.D06','Step contract or qualified recorder unavailable','Recover pinned contract, compatible recorder, schema and no-effect scope.'),
('RUNTIME_CONFIG_P5_POLICY_UNAVAILABLE','MODULO.D06','Receiver limits unavailable or incompatible','Recover valid Núcleo parameter revisions; do not truncate material.'),
('CONTEXT_BUDGET_RETRIEVAL_POLICY_P5_CONTEXT_OVERSIZE','MODULO.D06','Required package exceeds limits','Resolve required public references by digest before offering; do not truncate.'),
('DEPENDENCIES_P5_QUEUE_UNAVAILABLE','MODULO.D06','No eligible dispatch available','Reconcile same execution with the existing dispatch tick; do not start another execution.'),
('API_DATA_CONTRACT_P5_PACKET_MISMATCH','MODULO.D06','Returned binding or packet digest differs','Read the immutable claim package and return the same binding.'),
('API_DATA_CONTRACT_P5_RESULT_DIGEST','MODULO.D06','Material digest differs','Recompute the canonical digest from the exact material.'),
('FRESHNESS_INVALIDATION_P5_FENCE_STALE','MODULO.D06','Claim, owner, cursor or fence no longer current','Read consumed receipt or recover the next claim through the existing tick.'),
('API_DATA_CONTRACT_P5_G05_INVALID','MODULO.D06','Material violates the pinned G05 schema','Correct all reported material shape failures before returning.'),
('GOVERNANCE_APPROVAL_P5_D06_REFUSED','MODULO.D06','D06 did not permit consumption','Follow the exact persisted D06 decision and action; do not invoke the registrar.'),
('TESTING_OBLIGATIONS_P5_RECORDER_REFUSED','MODULO.D06','Competent recorder did not return a clean result','Read recorder refusal and correct through the existing D07 route.'),
('AUDIT_P5_READBACK_REQUIRED','MODULO.D06','Consumption cannot be proved from the ledger','Reconcile the exact recorder row and receipt; never assume consumption.'),
('DEPENDENCIES_P5_D07_PENDING','MODULO.D07','Repair or CI observation owns this step','Use the existing D07 order and verified CI successor; do not duplicate the product.')
ON CONFLICT DO NOTHING;

CREATE FUNCTION private.lf_p5_fail_v1(p_code text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT jsonb_build_object('outcome','FAIL','code',p_code,'action',accion,'effect_authority',false)
 FROM plataforma.nucleo_errores WHERE codigo=p_code
$$;

CREATE FUNCTION private.lf_p5_caller_v1(e public.lf_operation_execution,p_caller jsonb) RETURNS boolean
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT coalesce(p_caller->>'method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
 AND p_caller->>'method'=e.manifest->>'governed_caller_method'
 AND p_caller->>'repository'=e.manifest->>'caller_repository' AND coalesce(p_caller->>'repository','')<>''
 AND p_caller->>'workflow_ref'=e.manifest->>'caller_workflow_ref' AND coalesce(p_caller->>'workflow_ref','')<>''
 AND p_caller->>'workflow_sha' ~ '^[0-9a-f]{40}$' AND p_caller->>'run_id' ~ '^[0-9]{1,30}$',false)
$$;

CREATE FUNCTION private.lf_p5_enrolled_v1(p_execution_id text) RETURNS boolean
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT coalesce((p.pin_payload->>'receiver_contract'='LF_HARNESS_AGENT_RECEIVER_V1'
 AND p.pin_sha256=private.lf_sha256_jsonb_v1(jsonb_build_object('lane',p.pin_key,'owner',p.pin_payload->>'owner'))),false)
 FROM private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE') p
$$;

CREATE FUNCTION public.lf_harness_agent_bind_v1(p_execution_id text,p_lane text,p_owner text,p_caller jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE e public.lf_operation_execution; p private.lf_execution_pins_v1; r jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 IF e.execution_id IS NULL OR NOT private.lf_p5_caller_v1(e,p_caller)
 OR p_owner IS NULL OR p_owner !~ '^[A-Za-z0-9:._#-]{3,160}$' OR p_lane IS NULL OR p_lane !~ '^[A-Za-z0-9_:@./-]{1,160}$'
 THEN RETURN private.lf_p5_fail_v1('GOVERNANCE_APPROVAL_P5_RECEIVER_AUTH'); END IF;
 p:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
 IF private.lf_p5_enrolled_v1(p_execution_id) THEN
  r:=public.lf_harness_agent_resolve_v1(p_execution_id,p_lane,p_owner,p_caller);
  RETURN CASE WHEN r->>'outcome'='RESOLVED' THEN jsonb_build_object('outcome','BOUND','idempotent',true,'effect_authority',false) ELSE r END;
 END IF;
 -- Do not convert a legacy owner, preselected native manifest, or in-flight dispatch.
 PERFORM 1 FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_execution_id AND status IN ('QUEUED','CLAIMED') FOR UPDATE;
 IF p.seq IS NOT NULL OR e.status<>'IN_PROGRESS' OR e.lease_owner IS NOT NULL
 OR private.lf_execution_lane_v1(p_execution_id)<>'NATIVE_OWNER_UNDECLARED'
 OR EXISTS(SELECT FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_execution_id AND status='CLAIMED')
 THEN RETURN private.lf_p5_fail_v1('IDEMPOTENCY_CONCURRENCY_P5_RECEIVER_ACTIVE'); END IF;
 -- Legacy may already use this namespace. Never adopt a pre-existing claim/receipt:
 -- both bind and generic pin production serialize on the execution row.
 IF EXISTS(SELECT FROM private.lf_execution_pins_v1 WHERE execution_id=p_execution_id
   AND pin_kind='ARTIFACT' AND pin_key LIKE 'p5b:%')
 THEN RETURN private.lf_p5_fail_v1('IDEMPOTENCY_CONCURRENCY_P5_RECEIVER_ACTIVE')||
   jsonb_build_object('action','Preserve legacy artifact pins and continue the legacy carrier; enroll only a fresh compatible execution.'); END IF;
 BEGIN
  INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
  VALUES(p_execution_id,'OWNER_LANE',p_lane,private.lf_sha256_jsonb_v1(jsonb_build_object('lane',p_lane,'owner',p_owner)),
   jsonb_build_object('owner',p_owner,'receiver_contract','LF_HARNESS_AGENT_RECEIVER_V1'),'E1');
  r:=public.lf_harness_agent_resolve_v1(p_execution_id,p_lane,p_owner,p_caller);
  IF r->>'outcome' IS DISTINCT FROM 'RESOLVED' OR r#>'{component,descriptor,resume_supported}' IS DISTINCT FROM 'true'::jsonb
   OR NOT coalesce((r#>'{component,descriptor,formats,request}') ? 'LF_HARNESS_AGENT_PACKET_V1',false)
   OR NOT coalesce((r#>'{component,descriptor,formats,result}') ? 'LF_HARNESS_AGENT_RESULT_V1',false)
  THEN RAISE EXCEPTION USING ERRCODE='P5001',MESSAGE='P5 binding refused'; END IF;
  UPDATE private.lf_harness_dispatch_v1 SET lane=p_lane WHERE execution_id=p_execution_id AND status='QUEUED';
 EXCEPTION WHEN SQLSTATE 'P5001' THEN
  RETURN CASE WHEN r->>'outcome'='FAIL' THEN r ELSE private.lf_p5_fail_v1('DEPENDENCIES_P5_CONTRACT_UNAVAILABLE') END;
 END;
 RETURN jsonb_build_object('outcome','BOUND','idempotent',false,'effect_authority',false);
END $$;
CREATE OR REPLACE FUNCTION private.lf_execution_lane_v1(p_execution_id text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT CASE
  WHEN private.lf_p5_enrolled_v1(e.execution_id) THEN (private.lf_execution_pin_current_v1(e.execution_id,'OWNER_LANE')).pin_key
  WHEN e.manifest->>'executor_mode' IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN e.manifest->>'executor_mode'
  WHEN e.manifest->>'execution_mode' IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN e.manifest->>'execution_mode'
  WHEN (private.lf_execution_pin_current_v1(e.execution_id,'OWNER_LANE')).pin_key IN ('GPT_NATIVE','CLAUDE_NATIVE')
   THEN (private.lf_execution_pin_current_v1(e.execution_id,'OWNER_LANE')).pin_key
  WHEN e.operation_code='ACTUALIZACION_DB_LF' AND e.manifest->>'producer'='lf-migration-merge-train' THEN 'TRAIN'
  ELSE 'NATIVE_OWNER_UNDECLARED' END
 FROM public.lf_operation_execution e WHERE e.execution_id=p_execution_id $function$
;
CREATE OR REPLACE FUNCTION private.lf_p5_dispatch_claim_v1(p_lane text, p_owner text, p_execution_id text, p_external boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE d private.lf_harness_dispatch_v1; plan jsonb; order0 jsonb; out0 jsonb; execution_status text;
BEGIN
 IF p_owner IS NULL OR p_owner !~ '^[A-Za-z0-9:._#-]{3,160}$' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','DISPATCH_OWNER_INVALID'); END IF;
 SELECT q.* INTO d FROM private.lf_harness_dispatch_v1 q
 JOIN public.lf_operation_execution e ON e.execution_id=q.execution_id
 AND ((p_external AND q.execution_id=p_execution_id AND private.lf_p5_enrolled_v1(q.execution_id))
   OR (NOT p_external AND NOT coalesce(private.lf_p5_enrolled_v1(q.execution_id),false)))
 WHERE q.status='QUEUED' AND (p_lane IS NULL OR q.lane=p_lane)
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
 UPDATE private.lf_harness_dispatch_v1 SET status='CLAIMED',claimed_by=p_owner,claimed_at=clock_timestamp() WHERE dispatch_id=d.dispatch_id;
 IF to_regprocedure('public.lf_harness_recovery_plan_v1(text)') IS NOT NULL THEN
  BEGIN plan := public.lf_harness_recovery_plan_v1(d.execution_id); EXCEPTION WHEN OTHERS THEN plan := jsonb_build_object('status','UNAVAILABLE'); END;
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
END $function$
;
CREATE OR REPLACE FUNCTION public.lf_harness_dispatch_claim_v1(p_lane text,p_owner text) RETURNS jsonb
LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $$
 SELECT private.lf_p5_dispatch_claim_v1(p_lane,p_owner,NULL,false)
$$;

CREATE FUNCTION private.lf_p5_limits_v1() RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $$
DECLARE r jsonb; n integer;
BEGIN
 SELECT jsonb_object_agg(config_key,jsonb_build_object('value',config_value::integer,
  'valid_from',valid_from,'sha256',private.lf_sha256_jsonb_v1(to_jsonb(c)))),count(*)
 INTO r,n FROM plataforma.config_global c WHERE scope='NUCLEO' AND value_status='REAL'
 AND value_type='INTEGER' AND valid_from<=statement_timestamp()
 AND config_key IN ('P5_CONTEXT_MAX_BYTES','P5_RESULT_MAX_BYTES','P5_MAX_REFERENCES','P5_LEASE_SECONDS');
 IF n<>4 OR (r#>>'{P5_CONTEXT_MAX_BYTES,value}')::int NOT BETWEEN 1 AND 24000
 OR (r#>>'{P5_RESULT_MAX_BYTES,value}')::int NOT BETWEEN 1 AND 14000
 OR (r#>>'{P5_MAX_REFERENCES,value}')::int NOT BETWEEN 1 AND 100
 OR (r#>>'{P5_LEASE_SECONDS,value}')::int NOT BETWEEN 5 AND 3600 THEN RETURN NULL; END IF;
 RETURN r;
EXCEPTION WHEN OTHERS THEN RETURN NULL;
END $$;

-- Static adapter selected from the checked producer signature, never from an agent or operation code.
-- Only the existing leased registrar is supported until another has a qualified adapter.
CREATE FUNCTION private.lf_p5_recorder_supported_v1(b jsonb) RETURNS boolean
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT coalesce(b->>'state'='DECLARATION_VERIFIED'
 AND regexp_replace(b->>'producer_ref','^public\.','')='lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'
 AND regexp_replace(b->>'recorder_core_ref','^public\.','')='lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'
 AND to_regprocedure('public.lf_creator_record_step_leased_v1(text,text,text,jsonb,text,text,bigint)') IS NOT NULL,false)
$$;

CREATE FUNCTION private.lf_p5_projection_v1(p_execution_id text,p_step text,p_component jsonb) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $$
DECLARE e public.lf_operation_execution; ctx jsonb; st private.lf_lifecycle_stages_v1;
 c public.lf_operation_step_contracts; reg private.lf_typed_evidence_schema_registry_v3; schema0 text;
 lim jsonb; b jsonb; pin private.lf_execution_pins_v1; plan0 jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step,'PRODUCE');
 b:=ctx#>'{harness,producer_binding}';
 SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=private.lf_step_stage_v1(e.operation_code,p_step);
 IF st.effect_stage IS DISTINCT FROM false OR ctx->>'state' IS DISTINCT FROM 'PRESENT'
 OR ctx#>'{harness,step_contract_pin_match}' IS DISTINCT FROM 'true'::jsonb
 OR NOT private.lf_p5_recorder_supported_v1(b)
 OR coalesce(b->'normative_outputs','[]'::jsonb) NOT IN ('null'::jsonb,'[]'::jsonb)
 THEN RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_CONTRACT_UNAVAILABLE'); END IF;
 SELECT * INTO STRICT c FROM public.lf_operation_step_contracts WHERE operation_code=e.operation_code
 AND step_id=p_step AND contract_code=ctx#>>'{stage,contract_code}' AND status IN ('ACTIVE','ACTIVE_ENFORCEMENT');
 SELECT CASE WHEN c.output_payload ? 'evidence_schema_version'
 THEN CASE WHEN c.output_payload->>'evidence_schema_version'=ANY(v.allowed_evidence_schemas) THEN c.output_payload->>'evidence_schema_version' END
 WHEN cardinality(v.allowed_evidence_schemas)=1 THEN v.allowed_evidence_schemas[1] END INTO STRICT schema0
 FROM private.lf_event_type_contracts_v2 v WHERE v.event_type=ctx#>>'{event,event_code}' AND v.active
 AND v.contract_sha256=ctx#>>'{event,contract_sha256}' AND v.contract_version::text=ctx#>>'{event,contract_version}';
 SELECT * INTO STRICT reg FROM private.lf_typed_evidence_schema_registry_v3 WHERE schema_version=schema0 AND active;
 IF coalesce(reg.registry_sha256,'') !~ '^[0-9a-f]{64}$' THEN RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_CONTRACT_UNAVAILABLE'); END IF;
 lim:=private.lf_p5_limits_v1();
 IF lim IS NULL THEN RETURN private.lf_p5_fail_v1('RUNTIME_CONFIG_P5_POLICY_UNAVAILABLE'); END IF;
 -- Only public contract metadata, never manifest, previous material, recovery secrets, or SQL.
 -- A dependency whose material is not in the packet remains an explicit required reference.
 IF (SELECT count(*) FROM jsonb_path_query(coalesce(c.input_required,'[]'::jsonb),'$.** ? (@.type() == "string")'))
 > (lim#>>'{P5_MAX_REFERENCES,value}')::int THEN RETURN private.lf_p5_fail_v1('CONTEXT_BUDGET_RETRIEVAL_POLICY_P5_CONTEXT_OVERSIZE'); END IF;
 pin:=private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL');
 plan0:=private.lf_d06_validation_plan_v1(p_execution_id,p_step,'PRODUCE');
 IF pin.seq IS NULL OR plan0->>'state' IS DISTINCT FROM 'PLANNED' THEN RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_CONTRACT_UNAVAILABLE'); END IF;
 RETURN jsonb_build_object('outcome','PROJECTED','contract',jsonb_build_object('operation_revision_sha256',ctx->>'operation_revision_sha256',
 'step_contract_sha256',ctx#>>'{stage,contract_sha256}','event_contract_sha256',ctx#>>'{event,contract_sha256}',
 'context_sha256',private.lf_sha256_jsonb_v1(ctx),'rule_pin_sha256',pin.pin_sha256,'rule_package_sha256',plan0->>'package_digest',
 'purpose',c.purpose,'inputs_required',c.input_required,'required_evidence_keys',c.required_evidence_keys,
 'pass_condition',c.pass_condition,'fail_condition',c.fail_condition,'block_condition',c.block_condition,
 'evidence_schema_version',schema0,'registry_sha256',reg.registry_sha256,'schema_required_keys',reg.required_keys,
 'producer_binding_sha256',private.lf_sha256_jsonb_v1(b),'stage',st.stage),
 'component',p_component,'limits',lim,'effect_authority',false);
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_CONTRACT_UNAVAILABLE');
END $$;

CREATE FUNCTION public.lf_harness_agent_claim_v1(p_execution_id text,p_lane text,p_owner text,p_caller jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE e public.lf_operation_execution; d private.lf_harness_dispatch_v1; p private.lf_execution_pins_v1;
 r jsonb; proj jsonb; packet jsonb; held jsonb; lease_owner0 text; until0 timestamptz; step0 text; dispatch_ttl interval;
 order0 jsonb; gate0 jsonb; prior jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 r:=public.lf_harness_agent_resolve_v1(p_execution_id,p_lane,p_owner,p_caller);
 IF r->>'outcome' IS DISTINCT FROM 'RESOLVED' THEN RETURN r; END IF;
 IF NOT private.lf_p5_enrolled_v1(p_execution_id) THEN RETURN private.lf_p5_fail_v1('GOVERNANCE_APPROVAL_P5_RECEIVER_AUTH'); END IF;
 IF r#>'{component,descriptor,resume_supported}' IS DISTINCT FROM 'true'::jsonb
 OR NOT coalesce((r#>'{component,descriptor,formats,request}') ? 'LF_HARNESS_AGENT_PACKET_V1',false)
 OR NOT coalesce((r#>'{component,descriptor,formats,result}') ? 'LF_HARNESS_AGENT_RESULT_V1',false)
 THEN RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_CONTRACT_UNAVAILABLE'); END IF;
 IF public.lf_execution_continuation_decide_v1(p_execution_id)->>'decision' IS DISTINCT FROM 'SAME_EXECUTION'
 THEN RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_CONTRACT_UNAVAILABLE'); END IF;
 step0:=private.lf_execution_cursor_v1(p_execution_id)->>'next_step';
 IF step0 IS NULL THEN RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_QUEUE_UNAVAILABLE'); END IF;
 -- Do not offer product again while an existing CI or repair decision owns it.
 order0:=private.lf_d07_ci_latest_v1(p_execution_id,step0);
 SELECT decision_material INTO prior FROM private.lf_execution_transition_receipts_v1
 WHERE execution_id=p_execution_id AND step_id=step0 AND receipt_sha256=private.lf_sha256_jsonb_v1(decision_material)
 ORDER BY seq DESC LIMIT 1;
 IF order0#>>'{order,state}'='DEFERRED' AND (order0#>>'{order,deadline}')::timestamptz>clock_timestamp()
 THEN RETURN jsonb_build_object('outcome','WAIT','code','DEPENDENCIES_P5_D07_PENDING','deadline',order0#>>'{order,deadline}',
 'action','Reconsult the exact deferred repair order by its persisted deadline.','effect_authority',false); END IF;
 IF prior->>'decision'='WAIT' AND (prior#>>'{d06_ci,deadline}')::timestamptz>clock_timestamp()
 THEN RETURN jsonb_build_object('outcome','WAIT','code','DEPENDENCIES_P5_D07_PENDING','deadline',prior#>>'{d06_ci,deadline}',
 'action','Reconsult the same CI subject through the published D06 server reader.','effect_authority',false); END IF;
 IF coalesce(order0#>>'{order,state}','') IN ('DISPATCHED','DEFERRED','BLOCKED') OR prior->>'decision' IN ('WAIT','BLOCK','REPAIR')
 THEN RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_D07_PENDING'); END IF;
 SELECT c.claim_ttl INTO dispatch_ttl FROM private.lf_harness_dispatch_config_v1 c WHERE config_id=1 AND enabled;
 IF dispatch_ttl IS NULL OR dispatch_ttl<=interval '0' THEN RETURN private.lf_p5_fail_v1('RUNTIME_CONFIG_P5_POLICY_UNAVAILABLE'); END IF;
 SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_execution_id AND status='CLAIMED'
 ORDER BY dispatch_id DESC LIMIT 1 FOR UPDATE;
 IF d.dispatch_id IS NOT NULL THEN
  p:=private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT','p5b:claim:'||d.dispatch_id);
  IF p.seq IS NOT NULL AND p.pin_sha256=private.lf_canonical_sha256_v1(p.pin_payload)
   AND d.cursor_step=step0 AND d.claimed_by=p_owner AND d.lane=p_lane
   AND p.pin_payload#>>'{binding,claim_run_id}'=p_caller->>'run_id'
   AND p.pin_payload#>>'{binding,lease_owner}'=e.lease_owner AND p.pin_payload#>>'{binding,lease_fence}'=e.lease_fence::text
   AND p.pin_payload->'component'=r->'component' AND e.lease_expires_at>clock_timestamp()
  THEN RETURN jsonb_build_object('outcome','CLAIMED','packet',p.pin_payload,'packet_sha256',p.pin_sha256,'replay',true,'effect_authority',false); END IF;
  until0:=greatest(e.lease_expires_at,d.claimed_at+dispatch_ttl);
  IF until0>clock_timestamp() THEN RETURN jsonb_build_object('outcome','WAIT','code','IDEMPOTENCY_CONCURRENCY_P5_CLAIM_HELD',
   'action','Reconsult the same dispatch at lease/claim expiry; reconcile receipt before retry.',
   'deadline',until0,'effect_authority',false); END IF;
  -- Only the published tick supersedes an expired claim.
  RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_QUEUE_UNAVAILABLE');
 END IF;
 IF e.lease_expires_at>clock_timestamp() THEN RETURN jsonb_build_object('outcome','WAIT','code','IDEMPOTENCY_CONCURRENCY_P5_LEASE_HELD',
  'deadline',e.lease_expires_at,'action','Reconsult exact execution at lease expiry.','effect_authority',false); END IF;
 proj:=private.lf_p5_projection_v1(p_execution_id,step0,r->'component');
 IF proj->>'outcome'<>'PROJECTED' THEN RETURN proj; END IF;
 gate0:=public.lf_execution_step_transition_check_v1(p_execution_id,step0,'RESUME','{}');
 IF gate0->>'decision' NOT IN ('ALLOW','ALLOW_WITH_UNDETERMINED','ALLOW_NORMATIVE_NODE_UNDECLARED')
 THEN RETURN private.lf_p5_fail_v1('GOVERNANCE_APPROVAL_P5_D06_REFUSED')||jsonb_build_object('structural',gate0); END IF;
 BEGIN
  held:=private.lf_p5_dispatch_claim_v1(p_lane,p_owner,p_execution_id,true);
  IF held->>'outcome'<>'CLAIMED' OR held->>'cursor_step' IS DISTINCT FROM step0 OR held ? 'repair_order'
   THEN RAISE EXCEPTION USING ERRCODE='P5002',MESSAGE='P5 dispatch refused'; END IF;
  lease_owner0:='p5b:'||private.lf_canonical_sha256_v1(jsonb_build_object('execution_id',p_execution_id,'owner',p_owner,'caller',p_caller));
  r:=public.fn_lf_operation_acquire_lease_v1(p_execution_id,lease_owner0,(proj#>>'{limits,P5_LEASE_SECONDS,value}')::int,p_execution_id);
  IF r->>'result'<>'LEASE_ACQUIRED' THEN RAISE EXCEPTION USING ERRCODE='P5002',MESSAGE='P5 lease refused'; END IF;
  packet:=(proj-'outcome')||jsonb_build_object('schema_version','LF_HARNESS_AGENT_PACKET_V1','binding',jsonb_build_object(
    'execution_id',p_execution_id,'step_id',step0,'lane',p_lane,'owner',p_owner,'dispatch_id',held->'dispatch_id',
    'claim_run_id',p_caller->>'run_id','lease_owner',lease_owner0,'lease_fence',r->'lease_fence','lease_expires_at',r->'lease_expires_at',
    'claim_sha256',private.lf_canonical_sha256_v1(held),'event','PRODUCE'),'effect_authority',false);
  IF octet_length(packet::text)>(proj#>>'{limits,P5_CONTEXT_MAX_BYTES,value}')::int
  THEN RAISE EXCEPTION USING ERRCODE='P5003',MESSAGE='P5 context oversize'; END IF;
  INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
  VALUES(p_execution_id,'ARTIFACT','p5b:claim:'||(held->>'dispatch_id'),private.lf_canonical_sha256_v1(packet),packet,proj#>>'{contract,stage}')
  RETURNING * INTO p;
 EXCEPTION WHEN SQLSTATE 'P5002' THEN RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_QUEUE_UNAVAILABLE');
 WHEN SQLSTATE 'P5003' THEN RETURN private.lf_p5_fail_v1('CONTEXT_BUDGET_RETRIEVAL_POLICY_P5_CONTEXT_OVERSIZE');
 END;
 RETURN jsonb_build_object('outcome','CLAIMED','packet',p.pin_payload,'packet_sha256',p.pin_sha256,'replay',false,'effect_authority',false);
END $$;
CREATE OR REPLACE FUNCTION public.lf_execution_owner_declare_v1(p_execution_id text, p_lane text, p_owner text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; cur text;
BEGIN
 IF p_lane IS NULL OR p_lane NOT IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN RETURN jsonb_build_object('outcome','BLOCKED','code','OWNER_LANE_INVALID'); END IF;
 IF p_owner IS NULL OR p_owner !~ '^[A-Za-z0-9:._#-]{3,160}$' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','OWNER_INVALID'); END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_FOUND'); END IF;
 IF e.status<>'IN_PROGRESS' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS'); END IF;
 IF (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NULL THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_ADMITTED'); END IF;
 IF private.lf_p5_enrolled_v1(p_execution_id) THEN RETURN jsonb_build_object('outcome','BLOCKED','code','IDEMPOTENCY_CONCURRENCY_P5_RECEIVER_ACTIVE','action','Use the enrolled receiver binding; no owner transfer.'); END IF;
 cur := private.lf_execution_lane_v1(p_execution_id);
 IF e.operation_code='EJECUCION_PERFIL_LF'
    AND e.manifest->>'profile_native_execution_identity'='GITHUB_OIDC_RUN_ID_V1'
    AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1' THEN
   DECLARE pinned private.lf_execution_pins_v1%ROWTYPE; caller_stack text;
   BEGIN
     pinned:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
     IF cur IS DISTINCT FROM p_lane OR e.manifest->>'executor_mode' IS DISTINCT FROM p_lane
        OR p_owner IS DISTINCT FROM e.execution_id THEN
       RETURN jsonb_build_object('outcome','BLOCKED','code','OWNER_ALREADY_DECLARED',
         'action','Use the same admitted execution and its manifest lane.');
     END IF;
     IF pinned.seq IS NOT NULL THEN
       IF pinned.pin_key IS DISTINCT FROM p_lane OR pinned.pin_payload->>'owner' IS DISTINCT FROM p_owner
          OR pinned.pin_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_object('lane',p_lane,'owner',p_owner)) THEN
         RETURN jsonb_build_object('outcome','BLOCKED','code','OWNER_ALREADY_DECLARED',
           'action','Reconcile the original owner pin without replacing it.');
       END IF;
     ELSE
       GET DIAGNOSTICS caller_stack = PG_CONTEXT;
       IF split_part(caller_stack,chr(10),2) !~ '^PL/pgSQL function (public[.])?lf_profile_execution_begin_from_handoff_v1[(]'
          OR e.created_by_execution_id IS DISTINCT FROM p_owner
          OR EXISTS(SELECT FROM public.lf_operation_execution_steps x
            WHERE x.execution_id=p_execution_id AND x.step_id<>'init_execution') THEN
         RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_ADMITTED',
           'action','Use fresh GATE2 admission. Do not backfill an existing execution.');
       END IF;
       -- Fall through to the existing E1 insert under the existing execution lock.
       cur:=NULL;
     END IF;
   END;
 END IF;

 IF cur=p_lane THEN RETURN jsonb_build_object('outcome','DECLARED','lane',cur,'idempotent',true); END IF;
 IF cur IN ('GPT_NATIVE','CLAUDE_NATIVE','TRAIN') THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','OWNER_ALREADY_DECLARED','lane',cur); END IF;
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
 VALUES (p_execution_id,'OWNER_LANE',p_lane,private.lf_sha256_jsonb_v1(jsonb_build_object('lane',p_lane,'owner',p_owner)),
  jsonb_build_object('owner',p_owner),'E1');
 UPDATE private.lf_harness_dispatch_v1 SET lane=p_lane WHERE execution_id=p_execution_id AND status='QUEUED';
 RETURN jsonb_build_object('outcome','DECLARED','lane',p_lane,'idempotent',false);
END $function$
;
CREATE OR REPLACE FUNCTION private.fn_lf_harness_lease_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE ex record;
BEGIN
 SELECT operation_code, lease_owner, lease_fence, lease_expires_at INTO ex FROM public.lf_operation_execution WHERE execution_id = NEW.execution_id;
 IF (ex.operation_code = 'CREACION_PERFIL_LF' OR private.lf_p5_enrolled_v1(NEW.execution_id)) AND ex.lease_owner IS NOT NULL AND ex.lease_expires_at > clock_timestamp()
  AND coalesce(current_setting('lf.harness_lease', true), '') IS DISTINCT FROM ex.lease_owner || '#' || ex.lease_fence THEN
  RAISE EXCEPTION 'LF_HARNESS_LEASE_HELD:%:%', NEW.execution_id, NEW.step_id USING ERRCODE = '55P03';
 END IF;
 RETURN NEW;
END $function$
;
CREATE OR REPLACE FUNCTION public.lf_execution_pin_produce_v1(p_execution_id text, p_kind text, p_key text, p_sha256 text, p_stage text, p_payload jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; cur private.lf_execution_pins_v1; pkg jsonb; chk jsonb; m jsonb; binding_count bigint; rev text; step_hash text; raw text;
BEGIN
 IF p_kind NOT IN ('CANDIDATE','ARTIFACT','VALIDATION_RECEIPT','EVALUATION_RECEIPT','PUBLICATION','ACTIVATION','RETIREMENT','RULE_PACKAGE')
 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','PIN_KIND_NOT_PRODUCIBLE'); END IF;
 IF p_sha256 IS NULL OR p_sha256 !~ '^[0-9a-f]{64}$' OR p_key IS NULL OR length(p_key)>200 THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','PIN_INPUT_INVALID'); END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_FOUND'); END IF;
 -- Restrict only enrolled executions, under the same execution lock as bind.
 IF p_kind='ARTIFACT' AND p_key LIKE 'p5b:%' AND private.lf_p5_enrolled_v1(p_execution_id)
 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','API_DATA_CONTRACT_P5_PACKET_MISMATCH','action','Use the authorized receiver; reserved immutable pins cannot be written by generic pin produce.'); END IF;
 IF (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NULL THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_ADMITTED'); END IF;
 IF NOT EXISTS (SELECT 1 FROM private.lf_lifecycle_stages_v1 s WHERE s.stage=p_stage AND e.status=ANY(s.allowed_status)) THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','PIN_STAGE_NOT_ALLOWED'); END IF;
 -- Typed artifacts use the existing immutable ledger; the operation contract
 -- declares acceptable types and schema identities, not consumer-specific code.
 IF p_kind='ARTIFACT' AND (p_key LIKE 'typed:%' OR p_payload->>'schema_version'='LF_HARNESS_TYPED_ARTIFACT_V1') THEN
  m:=p_payload->'material';
  IF p_key !~ '^typed:[A-Za-z0-9_.:-]{1,194}$'
   OR p_payload->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_TYPED_ARTIFACT_V1'
   OR jsonb_typeof(m) IS DISTINCT FROM 'object'
   OR (p_payload-ARRAY['schema_version','material','lease_owner','lease_fence']) <> '{}'::jsonb
   OR (m-ARRAY['execution_id','operation_revision_sha256','step_id','step_contract_sha256','contract_code','contract_sha256','artifact_type','schema_ref','schema_sha256','content_utf8','content_sha256']) <> '{}'::jsonb
   OR NOT (m ?& ARRAY['execution_id','operation_revision_sha256','step_id','step_contract_sha256','contract_code','contract_sha256','artifact_type','schema_ref','schema_sha256','content_utf8','content_sha256'])
   OR m->>'execution_id' IS DISTINCT FROM p_execution_id
   OR coalesce(m->>'schema_sha256','') !~ '^[0-9a-f]{64}$'
   OR coalesce(m->>'contract_sha256','') !~ '^[0-9a-f]{64}$'
   OR nullif(btrim(m->>'artifact_type'),'') IS NULL OR nullif(btrim(m->>'schema_ref'),'') IS NULL
   OR jsonb_typeof(m->'content_utf8') IS DISTINCT FROM 'string'
   OR p_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(m)
   THEN RETURN jsonb_build_object('outcome','BLOCKED','code','TYPED_ARTIFACT_ENVELOPE_INVALID'); END IF;
  raw:=m->>'content_utf8';
  IF m->>'content_sha256' IS DISTINCT FROM encode(sha256(convert_to(raw,'UTF8')),'hex')
   OR octet_length(raw)>16000 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','TYPED_ARTIFACT_CONTENT_INVALID'); END IF;
  IF e.status<>'IN_PROGRESS' OR e.lease_owner IS NULL OR e.lease_expires_at IS NULL OR e.lease_expires_at<=clock_timestamp()
   OR p_payload->>'lease_owner' IS DISTINCT FROM e.lease_owner OR coalesce(p_payload->>'lease_fence','') !~ '^[1-9][0-9]*$'
   OR p_payload->>'lease_fence' IS DISTINCT FROM e.lease_fence::text
   THEN RETURN jsonb_build_object('outcome','BLOCKED','code','TYPED_ARTIFACT_LEASE_REQUIRED'); END IF;
  rev:=(private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256;
  step_hash:=(private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).pin_payload->'steps'->>(m->>'step_id');
  IF m->>'operation_revision_sha256' IS DISTINCT FROM rev OR rev IS DISTINCT FROM public.lf_operation_revision_sha256_v1(e.operation_code)
   OR step_hash IS NULL OR m->>'step_contract_sha256' IS DISTINCT FROM step_hash
   OR step_hash IS DISTINCT FROM private.lf_step_contract_set_v1(e.operation_code)->>(m->>'step_id')
   OR p_stage IS DISTINCT FROM private.lf_step_stage_v1(e.operation_code,m->>'step_id')
   THEN RETURN jsonb_build_object('outcome','BLOCKED','code','TYPED_ARTIFACT_CONTEXT_MISMATCH'); END IF;
  SELECT count(*) INTO binding_count FROM public.lf_operation_contracts c
   CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(c.allowed->'artifact_pins')='array' THEN c.allowed->'artifact_pins' ELSE '[]'::jsonb END) d
   WHERE c.operation_code=e.operation_code AND c.contract_code=m->>'contract_code' AND c.contract_sha=m->>'contract_sha256'
    AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO') AND d.value=jsonb_build_object('step_id',m->>'step_id','artifact_type',m->>'artifact_type','schema_ref',m->>'schema_ref','schema_sha256',m->>'schema_sha256');
  IF binding_count<>1 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','TYPED_ARTIFACT_CONTRACT_UNDECLARED'); END IF;
  cur:=private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT',p_key);
  p_payload:=jsonb_build_object('schema_version','LF_HARNESS_TYPED_ARTIFACT_V1','material',m);
  IF cur.seq IS NOT NULL THEN
   IF cur.pin_sha256=p_sha256 AND cur.pin_payload=p_payload AND cur.stage=p_stage THEN
    RETURN jsonb_build_object('outcome','PINNED','idempotent',true,'kind',p_kind,'key',p_key,'sha256',p_sha256,'seq',cur.seq,'effect_authority',false);
   END IF;
   RETURN jsonb_build_object('outcome','BLOCKED','code','TYPED_ARTIFACT_IMMUTABLE_CONFLICT');
  END IF;
  INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
   VALUES(p_execution_id,p_kind,p_key,p_sha256,p_payload,p_stage) RETURNING * INTO cur;
  RETURN jsonb_build_object('outcome','PINNED','idempotent',false,'kind',p_kind,'key',p_key,'sha256',p_sha256,'seq',cur.seq,'effect_authority',false);
 END IF;
 -- A rule package is re-pinned only to the current package (never to an arbitrary hash), with evidence of the drift.
 IF p_kind='RULE_PACKAGE' THEN
  pkg := private.lf_rule_package_v1(clock_timestamp());
  IF p_key<>'GLOBAL' OR p_sha256<>(pkg->>'hash') THEN RETURN jsonb_build_object('outcome','BLOCKED','code','RULE_PACKAGE_REPIN_NOT_CURRENT'); END IF;
  p_payload := jsonb_build_object('at',pkg->>'at','repin',true,'previous',(private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL')).pin_sha256);
 END IF;
 cur := private.lf_execution_pin_current_v1(p_execution_id,p_kind,p_key);
 IF cur.seq IS NOT NULL AND cur.pin_sha256=p_sha256 THEN
  RETURN jsonb_build_object('outcome','PINNED','idempotent',true,'kind',p_kind,'key',p_key,'sha256',p_sha256,'seq',cur.seq); END IF;
 -- Receipts bind to the current candidate: a receipt for another candidate is refused.
 IF p_kind IN ('VALIDATION_RECEIPT','EVALUATION_RECEIPT') AND (p_payload->>'candidate_sha256') IS DISTINCT FROM
    (private.lf_execution_pin_current_v1(p_execution_id,'CANDIDATE')).pin_sha256 THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','RECEIPT_CANDIDATE_MISMATCH'); END IF;
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
 VALUES (p_execution_id,p_kind,p_key,p_sha256,coalesce(p_payload,'{}'::jsonb),p_stage) RETURNING * INTO cur;
 RETURN jsonb_build_object('outcome','PINNED','idempotent',false,'kind',p_kind,'key',p_key,'sha256',p_sha256,'seq',cur.seq,
  'supersedes',CASE WHEN p_kind IN ('CANDIDATE','ARTIFACT') THEN true ELSE false END);
EXCEPTION WHEN check_violation THEN RETURN jsonb_build_object('outcome','BLOCKED','code','PIN_PAYLOAD_INVALID');
END $function$
;
REVOKE ALL ON FUNCTION private.lf_p5_fail_v1(text),private.lf_p5_caller_v1(public.lf_operation_execution,jsonb),
 private.lf_p5_enrolled_v1(text),private.lf_p5_dispatch_claim_v1(text,text,text,boolean),
 private.lf_p5_limits_v1(),private.lf_p5_recorder_supported_v1(jsonb),private.lf_p5_projection_v1(text,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.lf_harness_agent_bind_v1(text,text,text,jsonb), public.lf_harness_agent_claim_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.lf_harness_agent_bind_v1(text,text,text,jsonb), public.lf_harness_agent_claim_v1(text,text,text,jsonb) TO service_role;

CREATE FUNCTION public.lf_harness_agent_result_v1(p_execution_id text,p_lane text,p_owner text,p_caller jsonb,p_result jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE e public.lf_operation_execution; p private.lf_execution_pins_v1; old private.lf_execution_pins_v1;
 owner0 private.lf_execution_pins_v1; d private.lf_harness_dispatch_v1; s public.lf_operation_execution_steps;
 t private.lf_execution_transition_receipts_v1; b jsonb; material jsonb; rep jsonb;
 r jsonb; live0 jsonb; structural jsonb; context0 jsonb; occurrence0 jsonb; pre jsonb; decided jsonb; ref0 text;
 projection jsonb; digest0 text; receipt jsonb; id0 text; step0 text; gate0 jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 owner0:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
 IF e.execution_id IS NULL OR NOT private.lf_p5_caller_v1(e,p_caller) OR NOT private.lf_p5_enrolled_v1(p_execution_id)
 OR owner0.pin_key IS DISTINCT FROM p_lane OR owner0.pin_payload->>'owner' IS DISTINCT FROM p_owner
 THEN RETURN private.lf_p5_fail_v1('GOVERNANCE_APPROVAL_P5_RECEIVER_AUTH'); END IF;
 rep:='{"schema_version":"lf-validation-report/v1","name":"p5-receiver","verdict":"PASS","domains":{},"failures":[],"failure_count":0,"domains_not_run":["cognitive"]}';
 id0:=p_result#>>'{binding,dispatch_id}';
 IF coalesce(id0,'') !~ '^[1-9][0-9]{0,18}$' THEN RETURN private.lf_p5_fail_v1('API_DATA_CONTRACT_P5_PACKET_MISMATCH'); END IF;
 p:=private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT','p5b:claim:'||id0);
 IF p.seq IS NULL OR p.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(p.pin_payload)
 THEN RETURN private.lf_p5_fail_v1('API_DATA_CONTRACT_P5_PACKET_MISMATCH'); END IF;
 b:=p.pin_payload->'binding'; step0:=b->>'step_id'; material:=p_result->'material';
 IF jsonb_typeof(p_result) IS DISTINCT FROM 'object' OR p_result->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_AGENT_RESULT_V1'
 OR p_result-'schema_version'-'binding'-'packet_sha256'-'material'-'material_sha256'<>'{}'
 OR p_result->'binding' IS DISTINCT FROM b OR p_result->>'packet_sha256' IS DISTINCT FROM p.pin_sha256
 THEN rep:=private.lf_agent_report_add_v1(rep,'binding','API_DATA_CONTRACT_P5_PACKET_MISMATCH');
 ELSE rep:=jsonb_set(rep,'{domains,binding}','"PASS"',true); END IF;
 IF jsonb_typeof(material) IS DISTINCT FROM 'object' OR octet_length(material::text)>(p.pin_payload#>>'{limits,P5_RESULT_MAX_BYTES,value}')::int
 THEN rep:=private.lf_agent_report_add_v1(rep,'size','CONTEXT_BUDGET_RETRIEVAL_POLICY_P5_CONTEXT_OVERSIZE');
 ELSE
  BEGIN digest0:=private.lf_canonical_sha256_v1(material);
  EXCEPTION WHEN OTHERS THEN digest0:=NULL; END;
  IF digest0 IS NULL OR digest0 IS DISTINCT FROM p_result->>'material_sha256' THEN rep:=private.lf_agent_report_add_v1(rep,'digest','API_DATA_CONTRACT_P5_RESULT_DIGEST');
  ELSE rep:=jsonb_set(rep,'{domains,digest}','"PASS"',true); END IF;
 END IF;
 SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_execution_id AND dispatch_id::text=id0 FOR UPDATE;
 old:=private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT','p5b:consumed:'||id0);
 IF old.seq IS NOT NULL THEN
  -- Replay the exact consumed material even after the lease and execution completed.
  SELECT * INTO s FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id AND step_id=step0;
  IF rep->>'verdict'='PASS' AND old.pin_sha256=private.lf_canonical_sha256_v1(old.pin_payload)
   AND old.pin_payload->>'packet_sha256'=p.pin_sha256 AND old.pin_payload->>'material_sha256'=digest0
   AND d.status='DONE' AND s.evidence_ref=old.pin_payload->>'evidence_ref'
   AND private.lf_step_is_clean_v1(e.operation_code,step0,s.status)
   AND private.lf_sha256_jsonb_v1(to_jsonb(s))=old.pin_payload->>'recorder_row_sha256'
   AND EXISTS(SELECT FROM private.lf_execution_transition_receipts_v1 x WHERE x.execution_id=p_execution_id
    AND x.step_id=step0 AND x.receipt_sha256=old.pin_payload->>'transition_receipt_sha256'
    AND x.receipt_sha256=private.lf_sha256_jsonb_v1(x.decision_material))
  THEN RETURN old.pin_payload||jsonb_build_object('receipt_sha256',old.pin_sha256,'replay',true); END IF;
  RETURN private.lf_p5_fail_v1('AUDIT_P5_READBACK_REQUIRED')||jsonb_build_object('validation_report',rep);
 END IF;
 IF d.status IS DISTINCT FROM 'CLAIMED' OR d.lane IS DISTINCT FROM p_lane OR d.claimed_by IS DISTINCT FROM p_owner
 OR d.cursor_step IS DISTINCT FROM step0 OR e.status IS DISTINCT FROM 'IN_PROGRESS'
 OR private.lf_execution_cursor_v1(p_execution_id)->>'next_step' IS DISTINCT FROM step0
 OR e.lease_owner IS DISTINCT FROM b->>'lease_owner' OR e.lease_fence::text IS DISTINCT FROM b->>'lease_fence'
 OR e.lease_expires_at IS NULL OR e.lease_expires_at<=clock_timestamp() OR e.lease_expires_at IS DISTINCT FROM (b->>'lease_expires_at')::timestamptz
 THEN rep:=private.lf_agent_report_add_v1(rep,'fence','FRESHNESS_INVALIDATION_P5_FENCE_STALE');
 ELSE rep:=jsonb_set(rep,'{domains,fence}','"PASS"',true); END IF;
 r:=public.lf_harness_agent_resolve_v1(p_execution_id,p_lane,p_owner,p_caller);
 projection:=private.lf_p5_projection_v1(p_execution_id,step0,r->'component');
 IF r->>'outcome'<>'RESOLVED' OR projection->>'outcome' IS DISTINCT FROM 'PROJECTED'
 OR ((projection->'contract')-'rule_package_sha256'::text) IS DISTINCT FROM ((p.pin_payload->'contract')-'rule_package_sha256'::text)
 OR projection->'limits' IS DISTINCT FROM p.pin_payload->'limits'
 OR r->'component' IS DISTINCT FROM p.pin_payload->'component'
 THEN rep:=private.lf_agent_report_add_v1(rep,'contract','DEPENDENCIES_P5_CONTRACT_UNAVAILABLE');
 ELSE rep:=jsonb_set(rep,'{domains,contract}','"PASS"',true); END IF;
 IF (CASE WHEN jsonb_typeof(material)='object' AND octet_length(material::text)<=(p.pin_payload#>>'{limits,P5_RESULT_MAX_BYTES,value}')::int THEN private.fn_lf_typed_evidence_payload_valid_v3(p.pin_payload#>>'{contract,evidence_schema_version}',material) ELSE false END) IS NOT TRUE
 THEN rep:=private.lf_agent_report_add_v1(rep,'g05','API_DATA_CONTRACT_P5_G05_INVALID');
 ELSE rep:=jsonb_set(rep,'{domains,g05}','"PASS"',true); END IF;
 -- All independent deterministic failures precede any operation registrar or semantic judgment.
 structural:=public.lf_execution_step_transition_check_v1(p_execution_id,step0,'PRODUCE','{}');
 live0:=private.lf_d06_validation_run_v1(p_execution_id,step0,'PRODUCE',material,structural);
 IF live0#>>'{validation_report,verdict}'='FAIL' THEN
  rep:=rep||jsonb_build_object('verdict','FAIL','domains',(rep->'domains')||(live0#>'{validation_report,domains}'),
   'failures',(rep->'failures')||(live0#>'{validation_report,failures}'),
   'failure_count',(rep->>'failure_count')::integer+(live0#>>'{validation_report,failure_count}')::integer);
 END IF;
 IF structural->>'decision' NOT IN ('ALLOW','ALLOW_WITH_UNDETERMINED','ALLOW_NORMATIVE_NODE_UNDECLARED')
 THEN rep:=private.lf_agent_report_add_v1(rep,'transition','GOVERNANCE_APPROVAL_P5_D06_REFUSED'); END IF;
 IF rep->>'verdict'<>'PASS' THEN RETURN private.lf_p5_fail_v1(coalesce(rep#>>'{failures,0,code}','API_DATA_CONTRACT_P5_G05_INVALID'))
  ||jsonb_build_object('validation_report',rep,'live_validation',live0,'recorder_called',false); END IF;
 occurrence0:=jsonb_build_object('authority_receipt_ref','github-oidc://'||(p_caller->>'repository')||'/actions/runs/'||(p_caller->>'run_id'),
 'request_sha256',private.lf_canonical_sha256_v1(p_result));
 pre:=public.lf_execution_transition_decide_v1(p_execution_id,step0,'PRODUCE',occurrence0,jsonb_build_object('evidence_payload',material),'{}');
 IF pre#>>'{occurrence_binding,phase}'='PREPARED' AND pre->>'decision' IN ('ALLOW','ALLOW_WITH_UNDETERMINED','ALLOW_NORMATIVE_NODE_UNDECLARED')
 THEN decided:=public.lf_execution_transition_decide_v1(p_execution_id,step0,'PRODUCE',
  occurrence0||jsonb_build_object('event_id',pre#>>'{occurrence,event_id}'),jsonb_build_object('evidence_payload',material),'{}');
 ELSE decided:=pre; END IF;
 IF decided->>'decision'='WAIT' AND coalesce(decided#>>'{d06_ci,deadline}','')<>''
 THEN RETURN jsonb_build_object('outcome','WAIT','code','GOVERNANCE_APPROVAL_P5_D06_REFUSED','deadline',decided#>>'{d06_ci,deadline}',
 'action','Reconsult exact CI subject by the published D06 server reader.','transition_receipt_sha256',decided->>'receipt_sha256','effect_authority',false); END IF;
 IF decided->>'decision' NOT IN ('ALLOW','ALLOW_WITH_UNDETERMINED','ALLOW_NORMATIVE_NODE_UNDECLARED')
 OR decided#>>'{occurrence_binding,phase}' IS DISTINCT FROM 'REUSED'
 THEN RETURN private.lf_p5_fail_v1('GOVERNANCE_APPROVAL_P5_D06_REFUSED')||jsonb_build_object('transition_receipt_sha256',decided->>'receipt_sha256','decision',decided->>'decision'); END IF;
 SELECT * INTO t FROM private.lf_execution_transition_receipts_v1 WHERE execution_id=p_execution_id AND step_id=step0
 AND receipt_sha256=decided->>'receipt_sha256' AND receipt_sha256=private.lf_sha256_jsonb_v1(decision_material);
 IF t.seq IS NULL THEN RETURN private.lf_p5_fail_v1('AUDIT_P5_READBACK_REQUIRED'); END IF;
 -- Recheck time after validation. Only the statically linked leased registrar can record.
 IF e.lease_expires_at<=clock_timestamp() THEN RETURN private.lf_p5_fail_v1('FRESHNESS_INVALIDATION_P5_FENCE_STALE'); END IF;
 ref0:=(occurrence0->>'authority_receipt_ref')||'#'||digest0;
 BEGIN
  r:=public.lf_creator_record_step_leased_v1(p_execution_id,step0,ref0,material,p_execution_id,e.lease_owner,e.lease_fence);
  IF r->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' THEN RETURN private.lf_p5_fail_v1('TESTING_OBLIGATIONS_P5_RECORDER_REFUSED')
   ||jsonb_build_object('recorder_code',r->>'code','transition_receipt_sha256',t.receipt_sha256); END IF;
  SELECT * INTO s FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id AND step_id=step0;
  IF s.evidence_ref IS DISTINCT FROM ref0 OR private.lf_step_is_clean_v1(e.operation_code,step0,s.status) IS NOT TRUE
   THEN RAISE EXCEPTION USING ERRCODE='P5004',MESSAGE='P5 recorder readback required'; END IF;
  receipt:=jsonb_build_object('outcome','CONSUMED','execution_id',p_execution_id,'step_id',step0,'dispatch_id',d.dispatch_id,
   'lease_fence',e.lease_fence,'packet_sha256',p.pin_sha256,'material_sha256',digest0,'evidence_ref',s.evidence_ref,
   'recorder_row_sha256',private.lf_sha256_jsonb_v1(to_jsonb(s)),'transition_receipt_sha256',t.receipt_sha256,
   'next_cursor',private.lf_execution_cursor_v1(p_execution_id)->>'next_step','effect_authority',false);
  UPDATE private.lf_harness_dispatch_v1 SET status='DONE',closed_at=clock_timestamp() WHERE dispatch_id=d.dispatch_id;
  PERFORM public.fn_lf_operation_release_lease_v1(p_execution_id,e.lease_owner,e.lease_fence,p_execution_id);
  INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
  VALUES(p_execution_id,'ARTIFACT','p5b:consumed:'||id0,private.lf_canonical_sha256_v1(receipt),receipt,p.stage);
  old:=private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT','p5b:consumed:'||id0);
  IF old.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(receipt) OR old.pin_payload IS DISTINCT FROM receipt
   THEN RAISE EXCEPTION USING ERRCODE='P5004',MESSAGE='P5 consumption readback required'; END IF;
 EXCEPTION WHEN SQLSTATE 'P5004' THEN RETURN private.lf_p5_fail_v1('AUDIT_P5_READBACK_REQUIRED'); END;
 -- Scheduled tick obtains the updated cursor; no new execution and no approval transfer.
 RETURN old.pin_payload||jsonb_build_object('receipt_sha256',old.pin_sha256,'replay',false);
END $$;

REVOKE ALL ON FUNCTION public.lf_harness_agent_result_v1(text,text,text,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.lf_harness_agent_result_v1(text,text,text,jsonb,jsonb) TO service_role;

DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text; expected text;
 records jsonb := $lessons$[
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-P5B-20261221",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "source_context": "Frente 11, calificación aislada de P5b sobre c17912e1",
    "pr": "#6083",
    "codigo": "HARNESS-P5B-CLAIM-PRESERVATION-001",
    "titulo": "Preservar simultáneamente C2a y la exclusión P5",
    "patron": "P5B_CLAIM_PRESERVATION",
    "descripcion": "Preservar simultáneamente C2a y la exclusión P5",
    "causa_raiz": "Al sustituir el cuerpo del claim durante la sincronización local se perdió el predicado de inscripción.",
    "prevencion": "Aplicar la selección P5 sobre el claim vigente con bloqueo de ejecución y despacho. Probar a la vez el acceso externo, el general y los terminales.",
    "validacion": "PG17.9 P5B_RECEIVER_LEGACY_ISOLATION falló con dos WAIT. Al restaurar el predicado, P5B_RECEIVER_PG17_PASS y paridad D07.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6083",
    "evidencia": "PG17.9 P5B_RECEIVER_LEGACY_ISOLATION falló con dos WAIT. Al restaurar el predicado, P5B_RECEIVER_PG17_PASS y paridad D07."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-P5B-20261221",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "source_context": "Frente 11, calificación aislada de P5b sobre c17912e1",
    "pr": "#6083",
    "codigo": "HARNESS-P5B-LAST-RESERVATION-001",
    "titulo": "Doble reserva del último intento heredado",
    "patron": "P5B_LAST_RESERVATION",
    "descripcion": "Doble reserva del último intento heredado",
    "causa_raiz": "Dos sesiones de la misma ejecución comprobaron NOT EXISTS antes de que la primera reserva fuera visible.",
    "prevencion": "Serializar la reserva por ejecución y releer el saldo tras adquirir el bloqueo. Mantener la prueba con el primer INSERT sin confirmar.",
    "validacion": "PG17.9 test_program_budget_in_external_pase_port tras FOR UPDATE por ejecución y comprobación posterior en READ COMMITTED. Dos sesiones, un pin para el intento 3, cuarta reserva rechazada y saldo cero.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6083",
    "evidencia": "PG17.9 test_program_budget_in_external_pase_port con dos intentos heredados. Ambas sesiones devolvieron recibo y quedaron dos pines native-external-repair:3."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_harness_agent_receiver_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_P5B_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   code0:=item->>'codigo';
   expected:='NEW_ERROR';
   PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
   -- El evento de la misma fuente prueba entrega previa, aun si otra
   -- recurrencia actualizó posteriormente source_ref en la ficha.
   IF NOT EXISTS (SELECT 1 FROM public.lf_eventos ev
     WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0
       AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
       AND ev.payload->>'source_ref'=item->>'source_ref') THEN
     receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item,tr);
     IF receipt->>'classification' IS DISTINCT FROM expected
        OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0
        OR receipt#>>'{readback,source_ref}' IS DISTINCT FROM item->>'source_ref'
        OR receipt->>'event_id' IS NULL
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_P5B_EKB_WRITER_REJECTED:%',code0
       USING HINT='Reconciliar la ocurrencia con el recibo del escritor antes de reintentar.'; END IF;
   END IF;
   IF (SELECT count(*) FROM public.lf_error_knowledge k
       JOIN public.lf_eventos ev ON ev.entidad_codigo=k.codigo AND ev.entidad_tipo='LF_PIPELINE_EKB'
       WHERE k.codigo=code0 AND upper(k.estado) IN ('ACTIVO','ACTIVE')
         AND strpos(k.evidencia,item->>'evidencia')>0
         AND ev.payload->>'classification'=expected
         AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
         AND ev.payload->>'source_ref'=item->>'source_ref'
         AND ev.payload->>'acceptance_declared'='false')<>1
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_P5B_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
