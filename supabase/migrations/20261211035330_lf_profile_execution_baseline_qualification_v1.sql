-- Qualify the existing read-only profile execution revision with the existing matrix.
-- No change to the operation contract, producer, Router, policies, runtime, or historical executions.
BEGIN;
DO $publish$
DECLARE
 op constant text := 'EJECUCION_PERFIL_LF';
 prior constant text := 'b78d19319f9a810a571819e0daef4bcd0e32eb3c223135e1e8b506fccb1103da';
 suite constant text := 'TS-PROFILE-OP-EXECUTION-V1';
 binding constant text := 'BIND-OP-PROFILE-EXECUTION-V1';
 producer constant regprocedure := 'public.lf_profile_execution_begin_v1(text,text,text,text,text,text,text,jsonb)'::regprocedure;
 train public.lf_operation_execution%ROWTYPE;
 before_history text;
 after_history text;
 boot text;
 fp text;
 result jsonb;
 qid uuid;
 sid uuid;
 expected_suite_revision text;
 observed_suite_revision text;
 suite_row public.lf_test_suite_runs%ROWTYPE;
 currentness boolean;
BEGIN
 SELECT e.* INTO STRICT train FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code~'^[0-9]{14}_lf_profile_execution_baseline_qualification_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
   AND e.manifest->>'head_sha'~'^[0-9a-f]{40}$';
 IF public.lf_router_downstream_authority_validate_v1(train.execution_id)->>'code'
    IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
  RAISE EXCEPTION 'PROFILE_EXECUTION_QUAL_TRAIN_AUTHORITY_REQUIRED';
 END IF;
 IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM prior
    OR public.lf_qualification_current_v1('OPERATION',op,prior) IS TRUE
    OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'
    OR encode(extensions.digest(convert_to(pg_get_functiondef(producer),'UTF8'),'sha256'),'hex') IS DISTINCT FROM '22d3b14c59bf79b8e8a021425759334067d74d2788657abc7b21b70d6af3bc2e'
    OR NOT EXISTS (SELECT FROM public.lf_operation_execution_steps s JOIN public.lf_operation_execution e USING(execution_id)
      WHERE e.operation_code=op AND s.step_id='init_execution' AND s.status='STEP_PASS_WITH_EVIDENCE'
        AND s.evidence_payload->>'recorded_by_rpc'='lf_profile_execution_begin_v1'
        AND s.evidence_payload->>'execution_id_created'='true'
        AND s.evidence_ref='supabase://public.lf_operation_execution/'||s.execution_id)
    OR EXISTS(SELECT FROM public.lf_test_suites WHERE suite_code=suite)
    OR EXISTS(SELECT FROM public.lf_test_requirement_bindings WHERE binding_code=binding)
 THEN RAISE EXCEPTION 'PROFILE_EXECUTION_QUAL_PREIMAGE_DRIFT'; END IF;
 -- Do not publish a new contract revision or alter any previous execution.
 -- Hash existing execution identity and manifest before the additive qualification.
 SELECT encode(extensions.digest(convert_to(coalesce(jsonb_agg(jsonb_build_array(e.execution_id,e.status,e.manifest) ORDER BY e.execution_id),'[]'::jsonb)::text,'UTF8'),'sha256'),'hex')
 INTO before_history FROM public.lf_operation_execution e WHERE e.operation_code=op;
 INSERT INTO public.lf_test_suites(suite_code,module_code,name,version,status,rule_set_code,execution_policy,metadata,created_by_execution_id,updated_by_execution_id)
 VALUES(suite,'PROFILE_GOVERNANCE','Profile execution operation baseline qualification','v1','CANDIDATO',NULL,
  '{"exact_revision":true,"deterministic_first":true,"false_pass_tolerance":0}'::jsonb,
  jsonb_build_object('matrix_family','OPERATION_QUALIFICATION','operation_code',op),train.execution_id,train.execution_id);
 INSERT INTO public.lf_test_suite_cases(suite_code,test_code,test_order,story_code,rule_codes,title,test_type,execution_mode,severity,preconditions,input_payload,expected_output,prohibited_output,status,metadata,created_by_execution_id,updated_by_execution_id)
 SELECT suite,v.code,v.ord,NULL,'{}',v.title,'DETERMINISTIC','AUTOMATED','CRITICAL','{}',v.probe,'{"passed":true}','{}','CANDIDATO','{}',train.execution_id,train.execution_id
 FROM (VALUES
    (10,'Q01','Operation lifecycle is catalog-bound','{"probe_code":"OP_REGISTRY_STATE_VALID"}'::jsonb),
    (20,'Q02','Router is active','{"probe_code":"ROUTER_ACTIVE"}'::jsonb),
    (30,'Q03','Active contract exists','{"probe_code":"ACTIVE_CONTRACT_PRESENT"}'::jsonb),
    (40,'Q04','Active step contracts exist','{"probe_code":"ACTIVE_STEPS_PRESENT"}'::jsonb),
    (50,'Q05','Active steps have active judges','{"probe_code":"ALL_ACTIVE_STEPS_JUDGED"}'::jsonb),
    (60,'Q06','Initialization step exists','{"probe_code":"STEP_PRESENT","step_id":"init_execution"}'::jsonb),
    (70,'Q07','Context admission step exists','{"probe_code":"STEP_PRESENT","step_id":"context_admission"}'::jsonb),
    (80,'Q08','Semantic judgment step exists','{"probe_code":"STEP_PRESENT","step_id":"semantic_judge"}'::jsonb),
    (90,'Q09','Contract read_only = true','{"probe_code":"OP_CONTRACT_BOOL","key":"read_only","expected":true}'::jsonb),
    (100,'Q10','Contract github_write = false','{"probe_code":"OP_CONTRACT_BOOL","key":"github_write","expected":false}'::jsonb),
    (110,'Q11','Contract runtime_change = false','{"probe_code":"OP_CONTRACT_BOOL","key":"runtime_change","expected":false}'::jsonb),
    (120,'Q12','Contract asset_state_change = false','{"probe_code":"OP_CONTRACT_BOOL","key":"asset_state_change","expected":false}'::jsonb),
    (130,'Q13','Contract asset_must_exist = true','{"probe_code":"OP_CONTRACT_BOOL","key":"asset_must_exist","expected":true}'::jsonb),
    (140,'Q14','Contract context_admission_required = true','{"probe_code":"OP_CONTRACT_BOOL","key":"context_admission_required","expected":true}'::jsonb),
    (150,'Q15','Required qualification binding exists','{"probe_code":"QUALIFICATION_BINDING_PRESENT"}'::jsonb)
 ) v(ord,code,title,probe);
 INSERT INTO public.lf_test_requirement_bindings(binding_code,subject_type,subject_code,characteristic_code,suite_code,required,min_pass_rate,false_pass_tolerance,independent_review_required,rollback_required,currentness_mode,activation_condition,effective_from,status,created_by_execution_id,updated_by_execution_id)
 VALUES(binding,'OPERATION',op,NULL,suite,true,1.0,0,false,false,'EXACT_REVISION','{"type":"ALWAYS"}',clock_timestamp(),'ACTIVE',train.execution_id,train.execution_id);
 -- Resolve new catalog material as an explicit value, not inside a WHERE predicate.
 SELECT public.lf_test_suite_revision_sha256_v1(x.suite_code) INTO STRICT expected_suite_revision
 FROM public.lf_test_suites x WHERE x.suite_code=suite;
 IF expected_suite_revision IS NULL OR expected_suite_revision !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'PROFILE_EXECUTION_QUAL_SUITE_REVISION_INVALID'; END IF;
 fp:=public.lf_required_test_suite_fingerprint_v1('OPERATION',op);
 IF fp='e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855' OR fp !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'PROFILE_EXECUTION_QUAL_BINDING_UNATTESTED'; END IF;
 boot:='EXEC-PROFILE-BASELINE-QUAL-TRAIN-'||(train.manifest->>'train_run_id');
 result:=public.lf_operation_requalification_bootstrap_v1(boot,op,'PROFILE_EXECUTION',
  encode(extensions.digest(convert_to(boot||prior||fp||train.execution_id,'UTF8'),'sha256'),'hex'),boot,boot,train.manifest->>'head_sha');
 qid:=(result#>>'{qualification,qualification_id}')::uuid;
 IF result->>'execution_id' IS DISTINCT FROM boot OR result->>'revision_sha256' IS DISTINCT FROM prior
    OR result->>'suite_set_fingerprint' IS DISTINCT FROM fp
    OR result->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED'
    OR result->'qualification_current' IS DISTINCT FROM 'true'::jsonb
    OR result->'runtime_activation' IS DISTINCT FROM 'false'::jsonb
    OR result->'production_activation' IS DISTINCT FROM 'false'::jsonb
    OR result->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
    OR result->'router_activation_authorized' IS DISTINCT FROM 'false'::jsonb OR qid IS NULL
 THEN RAISE EXCEPTION 'PROFILE_EXECUTION_QUAL_BOOTSTRAP_FAILED:%',result; END IF;
 -- Diagnose the exact failed predicate without exposing execution or evidence payloads.
 -- Keep every original qualification, suite and case constraint.
 SELECT q.suite_run_ids[1] INTO sid FROM public.lf_qualification_receipts q WHERE q.qualification_id=qid
   AND q.subject_type='OPERATION' AND q.subject_code=op AND q.revision_sha256=prior
   AND q.suite_set_fingerprint=fp AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL
   AND q.created_by_execution_id=boot AND cardinality(q.suite_run_ids)=1;
 IF sid IS NULL THEN
  RAISE EXCEPTION 'PROFILE_EXECUTION_QUAL_RECEIPT_READBACK_FAILED: %',(
   SELECT jsonb_build_object('subject_type_ok',q.subject_type='OPERATION','subject_code_ok',q.subject_code=op,
    'revision_ok',q.revision_sha256=prior,'fingerprint_ok',q.suite_set_fingerprint=fp,
    'state',q.lifecycle_state_code,'not_invalidated',q.invalidated_at IS NULL,
    'actor_ok',q.created_by_execution_id=boot,'suite_count',cardinality(q.suite_run_ids))
   FROM public.lf_qualification_receipts q WHERE q.qualification_id=qid);
 END IF;
 -- Fetch the actual run by its qualified receipt, then compare scalar values.
 -- Avoid a STABLE catalog lookup in planner selectivity estimation of a WHERE expression.
 SELECT * INTO STRICT suite_row FROM public.lf_test_suite_runs s WHERE s.suite_run_id=sid;
 SELECT public.lf_test_suite_revision_sha256_v1(x.suite_code) INTO STRICT observed_suite_revision
 FROM public.lf_test_suites x WHERE x.suite_code=suite;
 IF suite_row.execution_id IS DISTINCT FROM boot OR suite_row.suite_code IS DISTINCT FROM suite
    OR suite_row.status IS DISTINCT FROM 'PASSED' OR suite_row.tests_total IS DISTINCT FROM 15
    OR suite_row.tests_passed IS DISTINCT FROM 15 OR suite_row.tests_failed IS DISTINCT FROM 0
    OR suite_row.tests_blocked IS DISTINCT FROM 0 OR suite_row.tests_review_required IS DISTINCT FROM 0
    OR observed_suite_revision IS DISTINCT FROM expected_suite_revision
    OR suite_row.metadata->>'suite_revision_sha256' IS DISTINCT FROM observed_suite_revision THEN
  RAISE EXCEPTION 'PROFILE_EXECUTION_QUAL_SUITE_READBACK_FAILED: %',jsonb_build_object(
    'actor_ok',suite_row.execution_id=boot,'suite_ok',suite_row.suite_code=suite,'status',suite_row.status,
    'total',suite_row.tests_total,'passed',suite_row.tests_passed,'failed',suite_row.tests_failed,
    'blocked',suite_row.tests_blocked,'review',suite_row.tests_review_required,
    'suite_revision_ok',suite_row.metadata->>'suite_revision_sha256'=observed_suite_revision,
    'suite_unchanged',observed_suite_revision=expected_suite_revision);
 END IF;
 IF (SELECT count(*) FROM public.lf_test_runs t WHERE t.suite_run_id=sid AND t.status='PASS')<>15 THEN
  RAISE EXCEPTION 'PROFILE_EXECUTION_QUAL_CASE_READBACK_FAILED: %',(
   SELECT jsonb_object_agg(x.status,x.n) FROM (
    SELECT t.status,count(*) n FROM public.lf_test_runs t WHERE t.suite_run_id=sid GROUP BY t.status
   ) x);
 END IF;
 IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM prior THEN
  RAISE EXCEPTION 'PROFILE_EXECUTION_QUAL_REVISION_DRIFT';
 END IF;
 SELECT public.lf_qualification_current_v1('OPERATION',op,prior) INTO currentness;
 IF currentness IS NOT TRUE THEN
  RAISE EXCEPTION 'PROFILE_EXECUTION_QUAL_CURRENTNESS_READBACK_FAILED';
 END IF;
 SELECT encode(extensions.digest(convert_to(coalesce(jsonb_agg(jsonb_build_array(e.execution_id,e.status,e.manifest) ORDER BY e.execution_id),'[]'::jsonb)::text,'UTF8'),'sha256'),'hex')
 INTO after_history FROM public.lf_operation_execution e WHERE e.operation_code=op AND e.execution_id<>boot;
 IF after_history IS DISTINCT FROM before_history THEN RAISE EXCEPTION 'PROFILE_EXECUTION_QUAL_HISTORICAL_DRIFT'; END IF;
 RAISE NOTICE 'PROFILE_EXECUTION_BASELINE_QUAL_PASS revision=% qualification=% tests=15',prior,qid;
END $publish$;
COMMIT;
