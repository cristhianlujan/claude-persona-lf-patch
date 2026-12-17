-- Qualify a single evaluator revision using the exact PG17 GitHub job.
-- Job: https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/48198388156/job/147944047735
-- The job checked out b4e6074e01c83caed1a2c49cd891599a7d9c0a3a and emitted the case observations below.
BEGIN;
DO $qualification$
DECLARE
  component constant text := 'CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1';
  revision constant text := 'c9bee4a0fecc91185fb39398d2605a5be635bea19e8ef433f426691b3cd048f1';
  contract_digest constant text := '7ba3ffdd1b138dac2cc2ad281e7f82c94c251df1c093db4e8d5f0f8874368179';
  suite constant text := 'TS-LF-EVALUATOR-CREATOR-EVALS-DEPTH-V1';
  binding constant text := 'BIND-LF-EVALUATOR-CREATOR-EVALS-DEPTH-V1';
  repo constant text := 'cristhianlujan/claude-persona-lf-patch';
  evidence_head constant text := 'b4e6074e01c83caed1a2c49cd891599a7d9c0a3a';
  evidence_workflow constant bigint := 48198388156;
  evidence_job constant bigint := 147944047735;
  proof constant jsonb := $proof${"schema_version":"LF_COMPONENT_QUALIFICATION_CASES_V1","subject_code":"CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","revision_sha256":"c9bee4a0fecc91185fb39398d2605a5be635bea19e8ef433f426691b3cd048f1","contract_sha256":"7ba3ffdd1b138dac2cc2ad281e7f82c94c251df1c093db4e8d5f0f8874368179","server_version":"17.5","cases":[{"test_code":"LF-EVALUATOR-CONTRACT-COMPATIBLE","status":"PASS","observed":{"served_version":"J18_CONTEXTUAL_REVIEW_V3_1","operation_revision_unchanged":true,"creator_receipts":1,"same_contract":true,"unchanged_creator_probes":13}},{"test_code":"LF-EVALUATOR-CONTRACT-INCOMPATIBLE","status":"PASS","observed":{"compatible":false,"affected_consumers":["evals_depth_validation"]}}]}$proof$::jsonb;
  train text;
  operation_revision text;
  operation_receipts bigint;
  activation_count bigint;
  result_rows jsonb;
  suite_run uuid;
  suite_revision text;
  normalized jsonb;
  qualification uuid;
BEGIN
  SELECT execution_id INTO STRICT train
    FROM public.lf_operation_execution
   WHERE operation_code='ACTUALIZACION_DB_LF' AND status='IN_PROGRESS'
     AND substring(target_code from 15)='_lf_component_qualify_evaluator_'||revision
     AND private.lf_component_train_authorized_v1(execution_id,'QUALIFY','EVALUATOR',revision) IS TRUE;
  IF private.lf_component_train_authorized_v1(train,'QUALIFY','EVALUATOR',revision) IS NOT TRUE THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_AUTHORITY_REQUIRED';
  END IF;
  IF proof->>'subject_code' IS DISTINCT FROM component OR proof->>'revision_sha256' IS DISTINCT FROM revision
     OR proof->>'contract_sha256' IS DISTINCT FROM contract_digest
     OR NOT EXISTS (SELECT 1 FROM private.lf_component_revisions_v1 r WHERE r.component_type='EVALUATOR'
       AND r.component_code=component AND r.revision_sha256=revision AND r.contract_sha256=contract_digest) THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_SOURCE_DRIFT';
  END IF;

  operation_revision := public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF');
  IF public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',operation_revision) IS NOT TRUE THEN
    RAISE EXCEPTION 'LF_COMPONENT_CREATOR_QUALIFICATION_NOT_CURRENT';
  END IF;
  SELECT count(*) INTO operation_receipts FROM public.lf_qualification_receipts
   WHERE subject_type='OPERATION' AND subject_code='CREACION_PERFIL_LF';
  SELECT count(*) INTO activation_count FROM private.lf_component_activations_v1
   WHERE component_type='EVALUATOR' AND component_code=component;

  INSERT INTO public.lf_test_suites(suite_code,module_code,name,version,status,execution_policy,metadata,created_by_execution_id)
  VALUES (suite,'PROFILE_GOVERNANCE','Compatibilidad del evaluador de profundidad del Creator','v1','CANDIDATO',
    '{"normalized_ci_evidence_required":true,"db_matrix_runner_applicable":false}'::jsonb,
    jsonb_build_object('subject_type','EVALUATOR','subject_code',component,'proof_schema',proof->>'schema_version'),train);

  INSERT INTO public.lf_test_suite_cases(suite_code,test_code,test_order,title,test_type,execution_mode,severity,status,
    input_payload,expected_output,metadata,created_by_execution_id)
  VALUES
    (suite,'LF-EVALUATOR-CONTRACT-COMPATIBLE',1,'Una revisión interna conserva la interfaz y la calificación del Creator',
     'DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO','{"scenario":"compatible_revision"}'::jsonb,
     '{"served_version":"J18_CONTEXTUAL_REVIEW_V3_1","operation_revision_unchanged":true,"creator_receipts":1,"same_contract":true,"unchanged_creator_probes":13}'::jsonb,
     '{"qualification_role":"POSITIVE","operation_code":"CREACION_PERFIL_LF"}'::jsonb,train),
    (suite,'LF-EVALUATOR-CONTRACT-INCOMPATIBLE',2,'Un requisito de evidencia nuevo identifica el consumo incompatible',
     'DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO','{"scenario":"changed_required_evidence"}'::jsonb,
     '{"compatible":false,"affected_consumers":["evals_depth_validation"]}'::jsonb,
     '{"qualification_role":"NEGATIVE","operation_code":"CREACION_PERFIL_LF"}'::jsonb,train);

  INSERT INTO public.lf_test_requirement_bindings(binding_code,subject_type,subject_code,suite_code,status,
    required,min_pass_rate,false_pass_tolerance,independent_review_required,rollback_required,currentness_mode,
    activation_condition,effective_from,created_by_execution_id)
  VALUES (binding,'EVALUATOR',component,suite,'ACTIVE',true,1,0,false,false,'EXACT_REVISION','{"type":"ALWAYS"}'::jsonb,now(),train);

  IF jsonb_array_length(proof->'cases')<>2 OR EXISTS (
    SELECT 1 FROM public.lf_test_suite_cases c
    WHERE c.suite_code=suite AND NOT EXISTS (
      SELECT 1 FROM jsonb_array_elements(proof->'cases') p(case_result)
      WHERE p.case_result->>'test_code'=c.test_code AND p.case_result->>'status'='PASS'
        AND p.case_result->'observed'=c.expected_output
    )
  ) THEN RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_OBSERVATION_MISMATCH'; END IF;

  suite_revision := public.lf_test_suite_revision_sha256_v1(suite);
  SELECT jsonb_agg(jsonb_build_object(
    'test_code',p.case_result->>'test_code','status',p.case_result->>'status',
    'actual_output',(p.case_result->'observed')||jsonb_build_object('subject_code',component,
      'revision_sha256',revision,'contract_sha256',contract_digest,'suite_revision_sha256',suite_revision),
    'evidence_payload',jsonb_build_object('evidence_schema',proof->>'schema_version','server_version',proof->>'server_version',
      'observation_source','EXACT_PG17_CI_JOB_LOG','test_source_sha256','68af62d8b32a54686810ac7ec53385a357fa6f003d6eb9c5fb0e4aa73e4c7e9b',
      'registry_migration_sha256','825726c2e1793d0b877bc6304011d22d96278ebcb593ef5012554fce18ed3fd8',
      'fixture_sha256','37a30aa67c93ddb9413390b8d4634f82ce461a6fb020235dec2588fb5d7efa99')
  ) ORDER BY p.case_result->>'test_code') INTO result_rows
  FROM jsonb_array_elements(proof->'cases') p(case_result);

  normalized := public.lf_record_external_ci_suite_evidence_v1(suite,repo,'SALY Creative Order PG17 (isolated)',
    'LF component registry + J18 pilot PG17 (PGlite)',evidence_workflow,evidence_job,evidence_head,result_rows,
    format('GITHUB_ACTIONS:%s:%s:%s',repo,evidence_workflow,evidence_job));
  suite_run := (normalized->>'suite_run_id')::uuid;
  IF suite_run IS NULL OR normalized->>'suite_status' IS DISTINCT FROM 'PASSED' THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_EVIDENCE_NOT_RECORDED';
  END IF;

  qualification := private.lf_component_qualify_v1('EVALUATOR',component,revision,ARRAY[suite_run],train);
  IF NOT EXISTS (SELECT 1 FROM public.lf_qualification_receipts q
      WHERE q.qualification_id=qualification AND q.lifecycle_state_code='QUAL_QUALIFIED'
        AND q.source_execution_id=train AND q.revision_sha256=revision
        AND q.classification_fingerprint=contract_digest AND q.suite_run_ids=ARRAY[suite_run])
     OR public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') IS DISTINCT FROM operation_revision
     OR public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',operation_revision) IS NOT TRUE
     OR (SELECT count(*) FROM public.lf_qualification_receipts WHERE subject_type='OPERATION'
         AND subject_code='CREACION_PERFIL_LF') IS DISTINCT FROM operation_receipts
     OR (SELECT count(*) FROM private.lf_component_activations_v1
         WHERE component_type='EVALUATOR' AND component_code=component) IS DISTINCT FROM activation_count THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_READBACK_MISMATCH';
  END IF;
  RAISE NOTICE 'LF_COMPONENT_QUALIFICATION_RECORDED qualification_id=% suite_run_id=% revision=%',qualification,suite_run,revision;
END $qualification$;
COMMIT;
