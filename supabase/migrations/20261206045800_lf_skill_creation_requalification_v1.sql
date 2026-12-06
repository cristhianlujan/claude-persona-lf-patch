-- SC-09 #5089: requalify only CREACION_SKILL_LF via its existing bootstrap.
-- Source baseline: 2caf64bce7b09d950b87588fa4f9af4c73f0ec23.
-- No definition, binding, lifecycle policy or guard is changed.
DO $requal$
DECLARE
  op constant text := 'CREACION_SKILL_LF';
  eid constant text := 'EXEC-LF-SC09-REQUAL-SKILL-CREATE-20261206-001';
  base_head constant text := '2caf64bce7b09d950b87588fa4f9af4c73f0ec23';
  rev constant text := '93232df5fe0cbfd410d5e8eb40bc6df4ce9eb27385c920d8e26981596c80626a';
  fp constant text := '31312fe18d9674692360b4236b4d09b20dc483c7fe0044f47920b21281f2e726';
  suite_rev constant text := 'faa4947073e6b46f637ef3ab4c1e34f83e0e527cff43520d23dd8f7cfae62d72';
  suite constant text := 'TS-SKILL-OP-CREATE-V1';
  result jsonb;
  qid uuid;
  sid uuid;
  request_sha text;
BEGIN
  IF (SELECT count(*) FROM public.lf_operation_execution e
     WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS'
       AND e.target_type='MIGRATION' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
       AND e.target_code ~ '^[0-9]{14}_lf_skill_creation_requalification_v1
     OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM fp
     OR public.lf_test_suite_revision_sha256_v1(suite) IS DISTINCT FROM suite_rev THEN
    RAISE EXCEPTION 'LF_SC09_REQUAL_PREIMAGE_DRIFT';
  END IF;
  IF public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT FALSE THEN
    RAISE EXCEPTION 'LF_SC09_REQUAL_ALREADY_CURRENT';
  END IF;
  IF (SELECT count(*) FROM public.lf_test_requirement_bindings b
      WHERE b.subject_type='OPERATION' AND b.subject_code IN ('*',op)
        AND b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
        AND public.lf_test_requirement_applies_v1(b.binding_code,'OPERATION',op)) <> 1
     OR NOT EXISTS (SELECT 1 FROM public.lf_test_requirement_bindings b
       WHERE b.binding_code='BIND-OP-SKILL-CREATE-V1' AND b.subject_type='OPERATION'
         AND b.subject_code=op AND b.suite_code=suite AND b.status='ACTIVE'
         AND b.required AND b.effective_from<=clock_timestamp()
         AND b.independent_review_required IS FALSE
         AND b.min_pass_rate=1 AND b.false_pass_tolerance=0
         AND public.lf_test_requirement_applies_v1(b.binding_code,'OPERATION',op))
     OR (SELECT count(*) FROM public.lf_test_suite_cases c
         WHERE c.suite_code=suite AND c.status='CANDIDATO') <> 20
     OR EXISTS (SELECT 1 FROM public.lf_test_suite_cases c
         WHERE c.suite_code=suite AND c.status='CANDIDATO'
           AND c.execution_mode IS DISTINCT FROM 'AUTOMATED') THEN
    RAISE EXCEPTION 'LF_SC09_REQUAL_REQUIREMENTS_CHANGED';
  END IF;
  IF EXISTS (SELECT 1 FROM public.lf_operation_execution e
      WHERE e.execution_id=eid OR (e.operation_code=op AND e.idempotency_key=eid)) THEN
    RAISE EXCEPTION 'LF_SC09_REQUAL_EXECUTION_ALREADY_EXISTS';
  END IF;

  -- The migration execution identifies itself; no invented external reviewer.
  request_sha := encode(extensions.digest(convert_to(
    'LF-SC09|REQUALIFICATION_ONLY|'||op||'|SKILL_CREATE|'||base_head||'|'||rev||'|'||fp,
    'UTF8'),'sha256'),'hex');
  result := public.lf_operation_requalification_bootstrap_v1(
    eid,op,'SKILL_CREATE',request_sha,eid,eid,base_head);
  qid := (result#>>'{qualification,qualification_id}')::uuid;
  IF result->>'execution_id' IS DISTINCT FROM eid
     OR result->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED'
     OR result->>'route_binding_kind' IS DISTINCT FROM 'ACTIVE_ROUTER'
     OR result->>'route_asset_type' IS DISTINCT FROM 'SKILL'
     OR result->>'revision_sha256' IS DISTINCT FROM rev
     OR result->>'suite_set_fingerprint' IS DISTINCT FROM fp
     OR result->'qualification_current' IS DISTINCT FROM 'true'::jsonb
     OR result->'runtime_activation' IS DISTINCT FROM 'false'::jsonb
     OR result->'production_activation' IS DISTINCT FROM 'false'::jsonb
     OR result->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
     OR result->'router_activation_authorized' IS DISTINCT FROM 'false'::jsonb
     OR qid IS NULL THEN
    RAISE EXCEPTION 'LF_SC09_REQUAL_BOOTSTRAP_FAILED:%',result;
  END IF;

  SELECT q.suite_run_ids[1] INTO sid
  FROM public.lf_qualification_receipts q
  WHERE q.qualification_id=qid AND q.subject_type='OPERATION'
    AND q.subject_code=op AND q.revision_sha256=rev
    AND q.suite_set_fingerprint=fp AND q.lifecycle_state_code='QUAL_QUALIFIED'
    AND q.created_by_execution_id=eid AND q.invalidated_at IS NULL
    AND cardinality(q.suite_run_ids)=1 AND q.qualified_at IS NOT NULL;
  IF sid IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.lf_test_suite_runs s
    WHERE s.suite_run_id=sid AND s.execution_id=eid AND s.suite_code=suite
      AND s.status='PASSED' AND s.tests_total=20 AND s.tests_passed=20
      AND s.tests_failed=0 AND s.tests_blocked=0 AND s.tests_review_required=0
      AND s.metadata->>'suite_revision_sha256'=suite_rev
  ) OR (SELECT count(*) FROM public.lf_test_runs t
        WHERE t.suite_run_id=sid) <> 20
    OR EXISTS (SELECT 1 FROM public.lf_test_suite_cases c
      WHERE c.suite_code=suite AND c.status='CANDIDATO'
        AND NOT EXISTS (SELECT 1 FROM public.lf_test_runs t
          WHERE t.suite_run_id=sid AND t.execution_id=eid AND t.suite_code=suite
            AND t.test_code=c.test_code AND t.status='PASS'
            AND t.actual_output->'passed'='true'::jsonb
            AND t.actual_output->>'status_override' IS NULL
            AND t.input_payload=c.input_payload AND t.expected_output=c.expected_output))
    OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT TRUE THEN
    RAISE EXCEPTION 'LF_SC09_REQUAL_PERSISTED_EVIDENCE_INVALID';
  END IF;
  PERFORM public.lf_operation_execution_qualification_guard_v1(op,clock_timestamp());
END
$requal$;

       AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
       AND e.manifest->>'producer'='lf-migration-merge-train'
       AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
       AND e.manifest#>>'{router_authority_receipt,operation_code}'='ACTUALIZACION_DB_LF'
       AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
       AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
       AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}
     OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM fp
     OR public.lf_test_suite_revision_sha256_v1(suite) IS DISTINCT FROM suite_rev THEN
    RAISE EXCEPTION 'LF_SC09_REQUAL_PREIMAGE_DRIFT';
  END IF;
  IF public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT FALSE THEN
    RAISE EXCEPTION 'LF_SC09_REQUAL_ALREADY_CURRENT';
  END IF;
  IF (SELECT count(*) FROM public.lf_test_requirement_bindings b
      WHERE b.subject_type='OPERATION' AND b.subject_code IN ('*',op)
        AND b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
        AND public.lf_test_requirement_applies_v1(b.binding_code,'OPERATION',op)) <> 1
     OR NOT EXISTS (SELECT 1 FROM public.lf_test_requirement_bindings b
       WHERE b.binding_code='BIND-OP-SKILL-CREATE-V1' AND b.subject_type='OPERATION'
         AND b.subject_code=op AND b.suite_code=suite AND b.status='ACTIVE'
         AND b.required AND b.effective_from<=clock_timestamp()
         AND b.independent_review_required IS FALSE
         AND b.min_pass_rate=1 AND b.false_pass_tolerance=0
         AND public.lf_test_requirement_applies_v1(b.binding_code,'OPERATION',op))
     OR (SELECT count(*) FROM public.lf_test_suite_cases c
         WHERE c.suite_code=suite AND c.status='CANDIDATO') <> 20
     OR EXISTS (SELECT 1 FROM public.lf_test_suite_cases c
         WHERE c.suite_code=suite AND c.status='CANDIDATO'
           AND c.execution_mode IS DISTINCT FROM 'AUTOMATED') THEN
    RAISE EXCEPTION 'LF_SC09_REQUAL_REQUIREMENTS_CHANGED';
  END IF;
  IF EXISTS (SELECT 1 FROM public.lf_operation_execution e
      WHERE e.execution_id=eid OR (e.operation_code=op AND e.idempotency_key=eid)) THEN
    RAISE EXCEPTION 'LF_SC09_REQUAL_EXECUTION_ALREADY_EXISTS';
  END IF;

  -- The migration execution identifies itself; no invented external reviewer.
  request_sha := encode(extensions.digest(convert_to(
    'LF-SC09|REQUALIFICATION_ONLY|'||op||'|SKILL_CREATE|'||base_head||'|'||rev||'|'||fp,
    'UTF8'),'sha256'),'hex');
  result := public.lf_operation_requalification_bootstrap_v1(
    eid,op,'SKILL_CREATE',request_sha,eid,eid,base_head);
  qid := (result#>>'{qualification,qualification_id}')::uuid;
  IF result->>'execution_id' IS DISTINCT FROM eid
     OR result->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED'
     OR result->>'route_binding_kind' IS DISTINCT FROM 'ACTIVE_ROUTER'
     OR result->>'route_asset_type' IS DISTINCT FROM 'SKILL'
     OR result->>'revision_sha256' IS DISTINCT FROM rev
     OR result->>'suite_set_fingerprint' IS DISTINCT FROM fp
     OR result->'qualification_current' IS DISTINCT FROM 'true'::jsonb
     OR result->'runtime_activation' IS DISTINCT FROM 'false'::jsonb
     OR result->'production_activation' IS DISTINCT FROM 'false'::jsonb
     OR result->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
     OR result->'router_activation_authorized' IS DISTINCT FROM 'false'::jsonb
     OR qid IS NULL THEN
    RAISE EXCEPTION 'LF_SC09_REQUAL_BOOTSTRAP_FAILED:%',result;
  END IF;

  SELECT q.suite_run_ids[1] INTO sid
  FROM public.lf_qualification_receipts q
  WHERE q.qualification_id=qid AND q.subject_type='OPERATION'
    AND q.subject_code=op AND q.revision_sha256=rev
    AND q.suite_set_fingerprint=fp AND q.lifecycle_state_code='QUAL_QUALIFIED'
    AND q.created_by_execution_id=eid AND q.invalidated_at IS NULL
    AND cardinality(q.suite_run_ids)=1 AND q.qualified_at IS NOT NULL;
  IF sid IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.lf_test_suite_runs s
    WHERE s.suite_run_id=sid AND s.execution_id=eid AND s.suite_code=suite
      AND s.status='PASSED' AND s.tests_total=20 AND s.tests_passed=20
      AND s.tests_failed=0 AND s.tests_blocked=0 AND s.tests_review_required=0
      AND s.metadata->>'suite_revision_sha256'=suite_rev
  ) OR (SELECT count(*) FROM public.lf_test_runs t
        WHERE t.suite_run_id=sid) <> 20
    OR EXISTS (SELECT 1 FROM public.lf_test_suite_cases c
      WHERE c.suite_code=suite AND c.status='CANDIDATO'
        AND NOT EXISTS (SELECT 1 FROM public.lf_test_runs t
          WHERE t.suite_run_id=sid AND t.execution_id=eid AND t.suite_code=suite
            AND t.test_code=c.test_code AND t.status='PASS'
            AND t.actual_output->'passed'='true'::jsonb
            AND t.actual_output->>'status_override' IS NULL
            AND t.input_payload=c.input_payload AND t.expected_output=c.expected_output))
    OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT TRUE THEN
    RAISE EXCEPTION 'LF_SC09_REQUAL_PERSISTED_EVIDENCE_INVALID';
  END IF;
  PERFORM public.lf_operation_execution_qualification_guard_v1(op,clock_timestamp());
END
$requal$;
)<>1 THEN
    RAISE EXCEPTION 'LF_SC09_TRAIN_RECEIPT_REQUIRED';
  END IF;
  IF (SELECT version FROM public.lf_operation_registry WHERE operation_code=op) IS DISTINCT FROM 'v0.8'
     OR md5(pg_get_functiondef('public.lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)'::regprocedure)) IS DISTINCT FROM '826b8019cd52e6bea8a00c74026f095f'
     OR md5(pg_get_functiondef('public.lf_operation_requalification_bootstrap_v1(text,text,text,text,text,text,text)'::regprocedure)) IS DISTINCT FROM '19ed5446c3bf9ebc0ae9c8a068856635'
     OR md5(pg_get_functiondef('public.lf_run_operation_qualification_v1(text,text)'::regprocedure)) IS DISTINCT FROM 'ecd049a3950ff6226acae41e8e425731'
     OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id='EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271' AND status='COMPLETED' AND manifest#>>'{closure_evidence,parity}'='PASS' AND manifest#>>'{closure_evidence,merge_sha}'='2caf64bce7b09d950b87588fa4f9af4c73f0ec23')
     OR EXISTS(SELECT 1 FROM public.lf_test_suite_cases WHERE suite_code=suite AND test_code IN ('A05','A08','A10')) THEN
    RAISE EXCEPTION 'LF_SC09_REGISTERED_PREIMAGE_DRIFT';
  END IF;
  IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM rev
     OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM fp
     OR public.lf_test_suite_revision_sha256_v1(suite) IS DISTINCT FROM suite_rev THEN
    RAISE EXCEPTION 'LF_SC09_REQUAL_PREIMAGE_DRIFT';
  END IF;
  IF public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT FALSE THEN
    RAISE EXCEPTION 'LF_SC09_REQUAL_ALREADY_CURRENT';
  END IF;
  IF (SELECT count(*) FROM public.lf_test_requirement_bindings b
      WHERE b.subject_type='OPERATION' AND b.subject_code IN ('*',op)
        AND b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
        AND public.lf_test_requirement_applies_v1(b.binding_code,'OPERATION',op)) <> 1
     OR NOT EXISTS (SELECT 1 FROM public.lf_test_requirement_bindings b
       WHERE b.binding_code='BIND-OP-SKILL-CREATE-V1' AND b.subject_type='OPERATION'
         AND b.subject_code=op AND b.suite_code=suite AND b.status='ACTIVE'
         AND b.required AND b.effective_from<=clock_timestamp()
         AND b.independent_review_required IS FALSE
         AND b.min_pass_rate=1 AND b.false_pass_tolerance=0
         AND public.lf_test_requirement_applies_v1(b.binding_code,'OPERATION',op))
     OR (SELECT count(*) FROM public.lf_test_suite_cases c
         WHERE c.suite_code=suite AND c.status='CANDIDATO') <> 20
     OR EXISTS (SELECT 1 FROM public.lf_test_suite_cases c
         WHERE c.suite_code=suite AND c.status='CANDIDATO'
           AND c.execution_mode IS DISTINCT FROM 'AUTOMATED') THEN
    RAISE EXCEPTION 'LF_SC09_REQUAL_REQUIREMENTS_CHANGED';
  END IF;
  IF EXISTS (SELECT 1 FROM public.lf_operation_execution e
      WHERE e.execution_id=eid OR (e.operation_code=op AND e.idempotency_key=eid)) THEN
    RAISE EXCEPTION 'LF_SC09_REQUAL_EXECUTION_ALREADY_EXISTS';
  END IF;

  -- The migration execution identifies itself; no invented external reviewer.
  request_sha := encode(extensions.digest(convert_to(
    'LF-SC09|REQUALIFICATION_ONLY|'||op||'|SKILL_CREATE|'||base_head||'|'||rev||'|'||fp,
    'UTF8'),'sha256'),'hex');
  result := public.lf_operation_requalification_bootstrap_v1(
    eid,op,'SKILL_CREATE',request_sha,eid,eid,base_head);
  qid := (result#>>'{qualification,qualification_id}')::uuid;
  IF result->>'execution_id' IS DISTINCT FROM eid
     OR result->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED'
     OR result->>'route_binding_kind' IS DISTINCT FROM 'ACTIVE_ROUTER'
     OR result->>'route_asset_type' IS DISTINCT FROM 'SKILL'
     OR result->>'revision_sha256' IS DISTINCT FROM rev
     OR result->>'suite_set_fingerprint' IS DISTINCT FROM fp
     OR result->'qualification_current' IS DISTINCT FROM 'true'::jsonb
     OR result->'runtime_activation' IS DISTINCT FROM 'false'::jsonb
     OR result->'production_activation' IS DISTINCT FROM 'false'::jsonb
     OR result->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
     OR result->'router_activation_authorized' IS DISTINCT FROM 'false'::jsonb
     OR qid IS NULL THEN
    RAISE EXCEPTION 'LF_SC09_REQUAL_BOOTSTRAP_FAILED:%',result;
  END IF;

  SELECT q.suite_run_ids[1] INTO sid
  FROM public.lf_qualification_receipts q
  WHERE q.qualification_id=qid AND q.subject_type='OPERATION'
    AND q.subject_code=op AND q.revision_sha256=rev
    AND q.suite_set_fingerprint=fp AND q.lifecycle_state_code='QUAL_QUALIFIED'
    AND q.created_by_execution_id=eid AND q.invalidated_at IS NULL
    AND cardinality(q.suite_run_ids)=1 AND q.qualified_at IS NOT NULL;
  IF sid IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.lf_test_suite_runs s
    WHERE s.suite_run_id=sid AND s.execution_id=eid AND s.suite_code=suite
      AND s.status='PASSED' AND s.tests_total=20 AND s.tests_passed=20
      AND s.tests_failed=0 AND s.tests_blocked=0 AND s.tests_review_required=0
      AND s.metadata->>'suite_revision_sha256'=suite_rev
  ) OR (SELECT count(*) FROM public.lf_test_runs t
        WHERE t.suite_run_id=sid) <> 20
    OR EXISTS (SELECT 1 FROM public.lf_test_suite_cases c
      WHERE c.suite_code=suite AND c.status='CANDIDATO'
        AND NOT EXISTS (SELECT 1 FROM public.lf_test_runs t
          WHERE t.suite_run_id=sid AND t.execution_id=eid AND t.suite_code=suite
            AND t.test_code=c.test_code AND t.status='PASS'
            AND t.actual_output->'passed'='true'::jsonb
            AND t.actual_output->>'status_override' IS NULL
            AND t.input_payload=c.input_payload AND t.expected_output=c.expected_output))
    OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT TRUE THEN
    RAISE EXCEPTION 'LF_SC09_REQUAL_PERSISTED_EVIDENCE_INVALID';
  END IF;
  PERFORM public.lf_operation_execution_qualification_guard_v1(op,clock_timestamp());
END
$requal$;
