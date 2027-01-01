-- #6045. Qualify the exact pre-promotion revision through the existing framework.
-- The Router entry, lifecycle, provider effect, and existing executions stay unchanged.
BEGIN;
DO $edge$
DECLARE
 op constant text := 'DEPLOY_SUPABASE_EDGE_FUNCTION_LF';
 prior constant text := '1529825890e7f7d6f2dae2bb8a1eb392e042e6317e4f8f10ea89050e4c0ce15a';
 suite constant text := 'TS-EDGE-OP-DEPLOY-V1';
 binding constant text := 'BIND-OP-EDGE-DEPLOY-V1';
 guard_sha constant text := '68027b42b080843e0c3917b10ce5a01d47a4bd45e416280e5c97f8e0154a607e';
 judge_sha_pin constant text := 'fa8cb9ab58d41092ef40e37dfc466de38452255cadefbebeda7287467b8c2337';
 train public.lf_operation_execution%ROWTYPE;
 boot text;
 rev text;
 suite_rev text;
 fp text;
 result jsonb;
 qid uuid;
 sid uuid;
BEGIN
 SELECT e.* INTO STRICT train FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code~'^[0-9]{14}_lf_edge_operation_qualification_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
   AND e.manifest->>'head_sha'~'^[0-9a-f]{40}$' FOR UPDATE;
 IF public.lf_router_downstream_authority_validate_v1(train.execution_id)->>'code'
    IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
   RAISE EXCEPTION 'EDGE_QUAL_TRAIN_AUTHORITY_REQUIRED';
 END IF;
 PERFORM 1 FROM public.lf_operation_registry WHERE operation_code=op FOR UPDATE;
 PERFORM 1 FROM public.lf_operation_contracts WHERE operation_code=op FOR UPDATE;
 IF NOT EXISTS (SELECT FROM public.lf_operation_registry WHERE operation_code=op
    AND lifecycle_state_code='OP_CANDIDATE' AND status='CANDIDATO_READ_ONLY')
 OR NOT EXISTS (SELECT FROM public.lf_activos WHERE codigo_activo='QUALIFICATION_FRAMEWORK'
    AND archived_at IS NULL AND estado_operativo='ACTIVO'
    AND metadata#>>'{transversal_inventory,inventory_status}'='ACTIVE_SHARED_ENFORCEMENT')
 OR NOT EXISTS (SELECT FROM public.lf_router_action_registry WHERE operation_code=op
    AND asset_type='SUPABASE_EDGE_FUNCTION' AND action_code='EDGE_FUNCTION_DEPLOY'
    AND status='CANDIDATO_READ_ONLY' AND write_allowed IS FALSE)
 OR EXISTS (SELECT FROM public.lf_operation_execution WHERE operation_code=op)
 OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM prior
 OR public.lf_strategy_matrix_engine_sha256_v1() IS DISTINCT FROM '5f1af2478631dda17e57aabb21c65cbf67065972f3727a94557f8d36018ac098'
 OR EXISTS (SELECT FROM public.lf_test_suites WHERE suite_code=suite)
 OR EXISTS (SELECT FROM public.lf_test_requirement_bindings WHERE binding_code=binding
       OR (subject_type='OPERATION' AND subject_code IN (op,'*') AND required AND status='ACTIVE'))
 THEN RAISE EXCEPTION 'EDGE_QUAL_PREIMAGE_DRIFT'; END IF;

 -- Verify both sides of all eight step interfaces before testing them.
 IF (SELECT count(DISTINCT s.step_id) FROM public.lf_operation_steps s
   JOIN public.lf_operation_step_contracts t USING(operation_code,step_id,step_order)
   JOIN public.lf_operation_step_judge_bindings b USING(operation_code,step_id,step_order)
   JOIN public.lf_operation_judges j ON j.operation_code=s.operation_code AND j.judge_code=b.judge_code
   WHERE s.operation_code=op AND s.active AND s.required AND b.judge_code=t.mini_judge_code
   AND t.status='ACTIVE_ENFORCEMENT' AND b.status=t.status AND j.status=t.status
   AND t.required_evidence_keys=b.required_evidence_keys
   AND to_jsonb(string_to_array(s.evidence_required,','))=t.required_evidence_keys
   AND t.pass_condition->>'validator_sha256'=judge_sha_pin AND j.judge_sha=judge_sha_pin
   AND t.pass_condition->>'validator_source'=j.judge_path)<>8 THEN
   RAISE EXCEPTION 'EDGE_QUAL_STEP_BINDING_DRIFT';
 END IF;
 IF private.lf_operation_revision_archive_v1(op,prior,train.execution_id) IS DISTINCT FROM prior
 THEN RAISE EXCEPTION 'EDGE_QUAL_ARCHIVE_REQUIRED'; END IF;
 -- Include the contract in the revision. Never enable the provider as part of qualification.
 UPDATE public.lf_operation_contracts SET status='ACTIVE_ENFORCEMENT',
    updated_by_execution_id=train.execution_id, updated_at=clock_timestamp()
 WHERE operation_code=op AND contract_code='CONTRACT-DEPLOY-SUPABASE-EDGE-FUNCTION-LF-v1'
   AND contract_sha=guard_sha AND contract_path='sandbox/lf_contract_gate_test/edge_function_operation/edge_deploy_guard_v1.py'
   AND status='CANDIDATE_READ_ONLY'
   AND required_before_write='{"exact_main_sha_required":true,"target_isolation_required":true,"r17_canonical_event_required":true,"jwt_mode_preservation_required":true,"deployed_rollback_source_parity_required":true,"operation_current_qualification_required":true,"signed_human_runtime_authorization_required":true,"operation_effect_guard_reserved_exact_required":true}'::jsonb
   AND required_after_write='{"rollback_on_failure":true,"no_release_promotion":true,"effect_receipt_required":true,"single_real_oidc_preflight":true,"restored_source_readback_required":true,"source_version_and_sha_reconciled":true,"provider_idempotency_receipt_required":true,"provider_rollback_drill_receipt_required":true,"independent_supabase_deployed_files_readback":true}'::jsonb
   AND allowed='{"asset_type":"SUPABASE_EDGE_FUNCTION","target_count_max":1,"auto_cp2_execution":false,"deployment_transport":"GOVERNED_SUPABASE_EDGE_MANAGEMENT_API","auto_release_promotion":false,"runtime_effect_enabled":false,"sql_write_from_deployer":false}'::jsonb
   AND blocked='["SOURCE_NOT_EXACT_MAIN","UNAUTHORIZED_RUNTIME_EFFECT","OPERATION_NOT_QUALIFIED","EFFECT_GUARD_NOT_RESERVED","R17_PREFLIGHT_NOT_PASSED","ROLLBACK_NOT_LIVE_VERIFIED","OTHER_FUNCTION_DELTA","JWT_MODE_DRIFT","SOURCE_DEPLOY_MISMATCH"]'::jsonb;
 IF NOT FOUND THEN RAISE EXCEPTION 'EDGE_QUAL_CONTRACT_DRIFT'; END IF;
 rev:=public.lf_operation_revision_sha256_v1(op);
 IF rev IS NULL OR rev=prior THEN RAISE EXCEPTION 'EDGE_QUAL_REVISION_MISSING'; END IF;

 INSERT INTO public.lf_test_suites(suite_code,module_code,name,version,status,execution_policy,metadata,
   created_by_execution_id,updated_by_execution_id)
 VALUES(suite,'SUPABASE_EDGE_FUNCTION','Edge operation pre-promotion contract','v1','CANDIDATO',
   '{"exact_revision":true,"deterministic_first":true,"false_pass_tolerance":0}'::jsonb,
   jsonb_build_object('matrix_family','OPERATION_QUALIFICATION','operation_code',op,'prepromotion',true),
   train.execution_id,train.execution_id);
 INSERT INTO public.lf_test_suite_cases(suite_code,test_code,test_order,title,test_type,execution_mode,
   severity,preconditions,input_payload,expected_output,prohibited_output,status,created_by_execution_id,updated_by_execution_id)
 SELECT suite,'Q'||lpad(n::text,2,'0'),n*10,concat_ws(' ',probe->>'probe_code',probe->>'step_id',probe->>'key'),
   'DETERMINISTIC','AUTOMATED','CRITICAL','{}',probe,'{"passed":true}','{}','CANDIDATO',train.execution_id,train.execution_id
 FROM (VALUES
   (1,'{"probe_code":"OP_REGISTRY_STATE_VALID"}'::jsonb),
   (2,'{"probe_code":"ACTIVE_CONTRACT_PRESENT"}'::jsonb),
   (3,'{"probe_code":"ACTIVE_STEPS_PRESENT"}'::jsonb),
   (4,'{"probe_code":"ALL_ACTIVE_STEPS_JUDGED"}'::jsonb),
   (5,'{"probe_code":"QUALIFICATION_BINDING_PRESENT"}'::jsonb),
   (6,'{"probe_code":"STEP_PRESENT","step_id":"init_execution"}'::jsonb),
   (7,'{"probe_code":"STEP_PRESENT","step_id":"source_baseline"}'::jsonb),
   (8,'{"probe_code":"STEP_PRESENT","step_id":"r17_preflight"}'::jsonb),
   (9,'{"probe_code":"STEP_PRESENT","step_id":"human_authority"}'::jsonb),
   (10,'{"probe_code":"STEP_PRESENT","step_id":"effect_guard"}'::jsonb),
   (11,'{"probe_code":"STEP_PRESENT","step_id":"edge_deploy"}'::jsonb),
   (12,'{"probe_code":"STEP_PRESENT","step_id":"independent_readback"}'::jsonb),
   (13,'{"probe_code":"STEP_PRESENT","step_id":"close"}'::jsonb),
   (14,'{"probe_code":"OP_CONTRACT_BOOL","key":"auto_cp2_execution","expected":false}'::jsonb),
   (15,'{"probe_code":"OP_CONTRACT_BOOL","key":"auto_release_promotion","expected":false}'::jsonb),
   (16,'{"probe_code":"OP_CONTRACT_BOOL","key":"runtime_effect_enabled","expected":false}'::jsonb),
   (17,'{"probe_code":"OP_CONTRACT_BOOL","key":"sql_write_from_deployer","expected":false}'::jsonb)
 ) cases(n,probe);
 INSERT INTO public.lf_test_requirement_bindings(binding_code,subject_type,subject_code,suite_code,
   required,min_pass_rate,false_pass_tolerance,independent_review_required,rollback_required,currentness_mode,
   activation_condition,effective_from,status,created_by_execution_id,updated_by_execution_id)
 VALUES(binding,'OPERATION',op,suite,true,1.0,0,false,true,'EXACT_REVISION',
   '{"type":"ALWAYS","phase":"PREPROMOTION","router_not_required_pre_promotion":true}',
   now(),'ACTIVE',train.execution_id,train.execution_id);

 suite_rev:=public.lf_test_suite_revision_sha256_v1(suite);
 fp:=public.lf_required_test_suite_fingerprint_v1('OPERATION',op);
 boot:='EXEC-EDGE-QUAL-TRAIN-'||(train.manifest->>'train_run_id');
 result:=public.lf_operation_requalification_bootstrap_v1(boot,op,'PROMOTE_OPERATION',
   encode(extensions.digest(convert_to(boot||rev||fp||train.execution_id,'UTF8'),'sha256'),'hex'),
   boot,boot,train.manifest->>'head_sha');
 qid:=(result#>>'{qualification,qualification_id}')::uuid;
 IF result->>'execution_id' IS DISTINCT FROM boot OR result->>'revision_sha256' IS DISTINCT FROM rev
    OR result->>'suite_set_fingerprint' IS DISTINCT FROM fp
    OR result->>'route_binding_kind' IS DISTINCT FROM 'PREPROMOTION_LIFECYCLE_QUALIFICATION'
    OR NOT (result @> '{"bootstrap_execution_status":"COMPLETED","qualification_current":true,
      "runtime_activation":false,"production_activation":false,"promotion_authorized":false,
      "router_activation_authorized":false}'::jsonb)
    OR qid IS NULL THEN RAISE EXCEPTION 'EDGE_QUAL_BOOTSTRAP_FAILED'; END IF;
 SELECT q.suite_run_ids[1] INTO STRICT sid FROM public.lf_qualification_receipts q
   WHERE q.qualification_id=qid AND q.subject_type='OPERATION' AND q.subject_code=op
   AND q.revision_sha256=rev AND q.suite_set_fingerprint=fp AND q.created_by_execution_id=boot
   AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND cardinality(q.suite_run_ids)=1;
 IF NOT EXISTS (SELECT FROM public.lf_test_suite_runs r WHERE r.suite_run_id=sid AND r.execution_id=boot
   AND r.suite_code=suite AND r.status='PASSED' AND r.tests_total=17 AND r.tests_passed=17
   AND r.tests_failed=0 AND r.tests_blocked=0 AND r.tests_review_required=0
   AND r.metadata->>'suite_revision_sha256'=suite_rev)
 OR (SELECT count(DISTINCT test_code) FROM public.lf_test_runs WHERE suite_run_id=sid AND status='PASS')<>17
 OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM rev
 OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT TRUE
 OR NOT EXISTS (SELECT FROM public.lf_operation_execution WHERE execution_id=boot AND operation_code=op
   AND status='COMPLETED' AND manifest->>'exact_source_head'=train.manifest->>'head_sha')
 OR EXISTS (SELECT FROM public.lf_router_action_registry WHERE operation_code=op AND (status='ACTIVE' OR write_allowed))
 THEN RAISE EXCEPTION 'EDGE_QUAL_READBACK_FAILED'; END IF;
END $edge$;
COMMIT;
