-- SC15: correct the existing contract judge result vocabulary only.
-- Train authority required; no binding, criteria, trigger or other judge changes.
DO $sc15$
DECLARE n integer; before_row jsonb; after_row jsonb;
BEGIN
 IF (SELECT count(*) FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS'
 AND e.target_type='MIGRATION' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code='20261206120000_lf_skill_creation_sc15_contract_judge_results_v1'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND e.manifest#>>'{router_authority_receipt,operation_code}'='ACTUALIZACION_DB_LF'
 AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
 AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$')<>1
 THEN RAISE EXCEPTION 'SC15_TRAIN_RECEIPT_REQUIRED'; END IF;
 SELECT to_jsonb(j) INTO STRICT before_row FROM public.lf_operation_judges j
 WHERE judge_code='JUDGE_CONTRATO_SKILL_LF' AND operation_code='CREACION_SKILL_LF' FOR UPDATE;
 IF before_row->>'status' IS DISTINCT FROM 'ACTIVE_ENFORCEMENT'
 OR before_row->>'judge_sha' IS DISTINCT FROM '825a4368d3ddfec20bb2cab392563d8a392d1845'
 OR before_row->'result_values' IS DISTINCT FROM '["PASS","FAIL","BLOCKED","RETURN_TO_WORKER"]'::jsonb
 OR (SELECT count(*) FROM public.lf_operation_step_judge_bindings WHERE judge_code='JUDGE_CONTRATO_SKILL_LF')<>1
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_step_judge_bindings WHERE operation_code='CREACION_SKILL_LF'
 AND step_id='contract_judge' AND judge_code='JUDGE_CONTRATO_SKILL_LF' AND status='ACTIVE_ENFORCEMENT'
 AND clean_result_value='STEP_CLEAN_PASS' AND return_result_value='RETURN_TO_WORKER_FOR_SELF_REPAIR'
 AND blocked_result_value='BLOCKED_CONTRACT_JUDGE_NOT_CLEAN')
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_judges WHERE operation_code='CREACION_PERFIL_LF'
 AND judge_code='MINI_JUDGE_CREACION_PERFIL_LF_CONTRACT_JUDGE_V1'
 AND result_values='{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN"}'::jsonb)
 THEN RAISE EXCEPTION 'SC15_JUDGE_PREIMAGE_DRIFT'; END IF;
 UPDATE public.lf_operation_judges SET result_values='{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN"}'::jsonb
 WHERE operation_code='CREACION_SKILL_LF' AND judge_code='JUDGE_CONTRATO_SKILL_LF'
 AND result_values='["PASS","FAIL","BLOCKED","RETURN_TO_WORKER"]'::jsonb;
 GET DIAGNOSTICS n=ROW_COUNT;
 SELECT to_jsonb(j) INTO STRICT after_row FROM public.lf_operation_judges j
 WHERE judge_code='JUDGE_CONTRATO_SKILL_LF' AND operation_code='CREACION_SKILL_LF';
 IF n<>1 OR (after_row-ARRAY['result_values','updated_at']) IS DISTINCT FROM (before_row-ARRAY['result_values','updated_at'])
 OR after_row->'result_values' IS DISTINCT FROM '{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN"}'::jsonb
 THEN RAISE EXCEPTION 'SC15_JUDGE_READBACK_FAILED'; END IF;
END $sc15$;
-- SC15_REQUALIFICATION_BEGIN
-- SC15 qualification only. Existing SC12 data binding; no change to the evaluation engine.
DO $sc15_requal$
DECLARE tr public.lf_operation_execution%ROWTYPE; op constant text:='CREACION_SKILL_LF'; rev constant text:='87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72'; fp text; sr text; eid text; qid uuid; sid uuid; result jsonb; n int; c record; foreign_before jsonb; foreign_after jsonb;
BEGIN
 SELECT * INTO STRICT tr FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS' AND e.target_type='MIGRATION' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code='20261206120000_lf_skill_creation_sc15_contract_judge_results_v1' AND e.target_path='supabase/migrations/'||e.target_code||'.sql' AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND e.manifest#>>'{router_authority_receipt,operation_code}'='ACTUALIZACION_DB_LF' AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$' FOR UPDATE;
 IF coalesce(tr.manifest->>'head_sha','') !~ '^[0-9a-f]{40}$' OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM rev
 OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM 'bf262581764b1ee0f41fbddd59f0ef251cb5996fad24e43b3a465a95837274f1' OR public.lf_qualification_current_v1('OPERATION',op,rev) IS DISTINCT FROM false
 OR md5(pg_get_functiondef('public.lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)'::regprocedure)) IS DISTINCT FROM 'e59e4204606243e5c7d51354c414deb8'
 OR md5(pg_get_functiondef('public.lf_operation_requalification_bootstrap_v1(text,text,text,text,text,text,text)'::regprocedure)) IS DISTINCT FROM '19ed5446c3bf9ebc0ae9c8a068856635'
 OR md5(pg_get_functiondef('public.lf_run_operation_qualification_v1(text,text)'::regprocedure)) IS DISTINCT FROM 'ecd049a3950ff6226acae41e8e425731'
 OR md5(pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure)) IS DISTINCT FROM 'fe08a25c8e3c023d7181194d2dfdee0d'
 OR NOT EXISTS(SELECT 1 FROM public.lf_qualification_receipts WHERE qualification_id='38d6aac1-ae90-4424-9cb0-09f1dd6cffe8' AND subject_type='OPERATION' AND subject_code=op AND revision_sha256='894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93' AND suite_set_fingerprint='bf262581764b1ee0f41fbddd59f0ef251cb5996fad24e43b3a465a95837274f1' AND lifecycle_state_code='QUAL_QUALIFIED' AND invalidated_at IS NULL)
 THEN RAISE EXCEPTION 'SC15_REQUAL_PREIMAGE_DRIFT'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256)) ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_before FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND NOT(q.subject_type='OPERATION' AND q.subject_code=op);
-- SC15_REBIND_BEGIN
UPDATE public.lf_test_suite_cases SET
 metadata=jsonb_set(metadata||jsonb_build_object('sc15_previous_revision_binding',metadata->'sc12_revision_binding'),'{sc12_revision_binding}',(metadata->'sc12_revision_binding')||jsonb_build_object('revision_sha256','87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72','sc15_delta_evidence',$proof${"kind":"SC15_EXACT_CORE_PG17_RESULT_VOCABULARY_DELTA","source_pr":5121,"ci_run_id":"47646855083","ci_job_id":"146073666008","head":"91fe48c1c27bd3433b6c01b00aaecf269dcc053c","core_md5":"fe08a25c8e3c023d7181194d2dfdee0d","old_revision":"894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93","new_revision":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","old_bug_reproduced":true,"clean":"STEP_CLEAN_PASS","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","scope":"ISOLATED_PG17_RECORDER; SC12 and SC07 evidence retained; no real invocation claim"}$proof$::jsonb)),
 updated_by_execution_id=tr.execution_id,updated_at=clock_timestamp()
 WHERE suite_code='TS-SKILL-OP-CREATE-V1' AND test_code IN ('A01','A02','A03','A04','A06','A07','A09') AND status='CANDIDATO'
 AND input_payload->>'probe_code'='SKILL_FACTORY_ACCEPTANCE_CASE' AND metadata#>>'{sc12_revision_binding,revision_sha256}'='894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93'
 AND metadata#>>'{sc12_revision_binding,guard_md5}'='f971dce47692f8b83279cffe8884023c' AND metadata#>>'{sc12_revision_binding,contract_sha}'='4969d85792ac42fab66672d7b99c8de809297408'
 AND metadata#>>'{sc12_revision_binding,result}'='PASS' AND NOT metadata?'sc15_previous_revision_binding';
-- SC15_REBIND_END
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>7 THEN RAISE EXCEPTION 'SC15_REQUAL_CASE_COUNT'; END IF;
-- SC15_PROBE_CHECK_BEGIN
n:=0;
 FOR c IN SELECT * FROM public.lf_test_suite_cases WHERE suite_code='TS-SKILL-OP-CREATE-V1' AND status='CANDIDATO' ORDER BY test_order LOOP
 IF public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION','CREACION_SKILL_LF','87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72')->>'passed' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'SC15_NEW_REVISION_CASE_FAILED:%',c.test_code; END IF;
 IF c.test_code LIKE 'A%' THEN
 IF public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION','CREACION_SKILL_LF','894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93')->>'passed' IS DISTINCT FROM 'false' OR public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION','CREACION_SKILL_LF',repeat('a',64))->>'passed' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'SC15_REVISION_BYPASS:%',c.test_code; END IF;
 END IF; n:=n+1; RAISE NOTICE 'PASS SC15_REQUAL_CASE %',c.test_code;
 END LOOP; IF n<>20 THEN RAISE EXCEPTION 'SC15_REQUAL_TOTAL_CASE_COUNT'; END IF;
-- SC15_PROBE_CHECK_END
 fp:=public.lf_required_test_suite_fingerprint_v1('OPERATION',op); sr:=public.lf_test_suite_revision_sha256_v1('TS-SKILL-OP-CREATE-V1');
 IF fp IS NOT DISTINCT FROM 'bf262581764b1ee0f41fbddd59f0ef251cb5996fad24e43b3a465a95837274f1' THEN RAISE EXCEPTION 'SC15_SUITE_FINGERPRINT_NOT_RENEWED'; END IF;
 eid:='EXEC-SKILL-SC15-REQUAL-TRAIN-'||(tr.manifest->>'train_run_id');
 result:=public.lf_operation_requalification_bootstrap_v1(eid,op,'SKILL_CREATE',encode(extensions.digest(convert_to(eid||rev||fp||tr.execution_id,'UTF8'),'sha256'),'hex'),eid,eid,tr.manifest->>'head_sha');
 qid:=(result#>>'{qualification,qualification_id}')::uuid;
 IF result->>'execution_id' IS DISTINCT FROM eid OR result->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED' OR result->>'revision_sha256' IS DISTINCT FROM rev OR result->>'suite_set_fingerprint' IS DISTINCT FROM fp OR result->'qualification_current' IS DISTINCT FROM 'true'::jsonb OR qid IS NULL THEN RAISE EXCEPTION 'SC15_REQUAL_FAILED:%',result; END IF;
 SELECT q.suite_run_ids[1] INTO sid FROM public.lf_qualification_receipts q WHERE q.qualification_id=qid AND q.subject_type='OPERATION' AND q.subject_code=op AND q.revision_sha256=rev AND q.suite_set_fingerprint=fp AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.created_by_execution_id=eid AND q.invalidated_at IS NULL AND cardinality(q.suite_run_ids)=1;
 IF sid IS NULL OR NOT EXISTS(SELECT 1 FROM public.lf_test_suite_runs s WHERE s.suite_run_id=sid AND s.execution_id=eid AND s.suite_code='TS-SKILL-OP-CREATE-V1' AND s.status='PASSED' AND s.tests_total=20 AND s.tests_passed=20 AND s.tests_failed=0 AND s.tests_blocked=0 AND s.tests_review_required=0 AND s.metadata->>'suite_revision_sha256'=sr)
 OR (SELECT count(*) FROM public.lf_test_runs WHERE suite_run_id=sid AND status='PASS')<>20
 OR EXISTS(SELECT 1 FROM public.lf_test_suite_cases sc WHERE sc.suite_code='TS-SKILL-OP-CREATE-V1' AND sc.status='CANDIDATO' AND NOT EXISTS(SELECT 1 FROM public.lf_test_runs t WHERE t.suite_run_id=sid AND t.execution_id=eid AND t.test_code=sc.test_code AND t.status='PASS' AND t.actual_output->'passed'='true'::jsonb AND t.actual_output->>'status_override' IS NULL AND t.input_payload=sc.input_payload AND t.expected_output=sc.expected_output))
 OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT TRUE THEN RAISE EXCEPTION 'SC15_REQUAL_READBACK_FAILED'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256)) ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_after FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND NOT(q.subject_type='OPERATION' AND q.subject_code=op);
 IF foreign_after IS DISTINCT FROM foreign_before THEN RAISE EXCEPTION 'SC15_FOREIGN_RECEIPTS_DRIFT'; END IF;
 PERFORM public.lf_operation_execution_qualification_guard_v1(op,clock_timestamp());
 RAISE NOTICE 'PASS SC15_REQUAL_ONLY_CREACION_SKILL_LF %',qid;
END $sc15_requal$;
