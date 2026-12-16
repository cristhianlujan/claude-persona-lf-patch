-- Exact base producer qualification, following published EVALUATOR #5535.
-- Evidence: https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49794764447/job/153411223324
-- ACTIVATE is a distinct governed Train action; D03 remains unchanged.
BEGIN;
DO $qualification$
DECLARE
  component constant text := 'public.lf_execution_facts_v1(text,text)';
  revision constant text := '7bf901951bb0e7dd05a4012d8c20bc344587ad746168673ea9c0a13f53b304eb';
  contract_digest constant text := '1af5357de81db764570f7eb9df39133c5cf1fc42f848266efccb2bfa52ad59f4';
  definition_digest constant text := '84bb02cb2ece8da259bd7018474b74010bde1006b3b42e24c11dd2bf7503d52b';
  suite constant text := 'TS-LF-FACT-PRODUCER-BASE-V1';
  binding constant text := 'BIND-LF-FACT-PRODUCER-BASE-V1';
  repo constant text := 'cristhianlujan/claude-persona-lf-patch';
  evidence_head constant text := '8085753cdfa16641576f08298d3ec894be312031';
  evidence_workflow constant bigint := 49794764447;
  evidence_job constant bigint := 153411223324;
  proof constant jsonb := $proof${"schema_version":"LF_FACT_PRODUCER_BASE_QUALIFICATION_CASES_V1","subject_type":"FACT_PRODUCER","subject_code":"public.lf_execution_facts_v1(text,text)","revision_sha256":"7bf901951bb0e7dd05a4012d8c20bc344587ad746168673ea9c0a13f53b304eb","contract_sha256":"1af5357de81db764570f7eb9df39133c5cf1fc42f848266efccb2bfa52ad59f4","definition_sha256":"84bb02cb2ece8da259bd7018474b74010bde1006b3b42e24c11dd2bf7503d52b","server_version":"17.5","cases":[{"test_code":"registration_without_activation_preserves_d03","status":"PASS","observed":{"asserted_case":"registration_without_activation_preserves_d03"}},{"test_code":"unqualified_or_wrong_digest_denied","status":"PASS","observed":{"asserted_case":"unqualified_or_wrong_digest_denied"}},{"test_code":"qualified_base_exact_parity","status":"PASS","observed":{"asserted_case":"qualified_base_exact_parity"}}]}$proof$::jsonb;
  train text;
  result_rows jsonb;
  suite_run uuid;
  suite_revision text;
  normalized jsonb;
  qualification uuid;
  d03_before text;
  activations_before jsonb;
BEGIN
  SELECT execution_id INTO STRICT train FROM public.lf_operation_execution
  WHERE operation_code='ACTUALIZACION_DB_LF' AND status='IN_PROGRESS'
    AND substr(target_code,15)='_lf_component_qualify_fact_producer_'||revision
    AND private.lf_component_train_authorized_v1(execution_id,'QUALIFY','FACT_PRODUCER',revision) IS TRUE;
  PERFORM pg_advisory_xact_lock(hashtextextended('lf_component:FACT_PRODUCER:'||component,0));
  IF proof->>'subject_type' IS DISTINCT FROM 'FACT_PRODUCER'
     OR proof->>'subject_code' IS DISTINCT FROM component
     OR proof->>'revision_sha256' IS DISTINCT FROM revision
     OR proof->>'contract_sha256' IS DISTINCT FROM contract_digest
     OR proof->>'definition_sha256' IS DISTINCT FROM definition_digest
     OR NOT EXISTS (SELECT 1 FROM private.lf_component_revisions_v1 r
       WHERE r.component_type='FACT_PRODUCER' AND r.component_code=component
         AND r.revision_sha256=revision AND r.contract_sha256=contract_digest
         AND r.implementation->>'entrypoint'=component
         AND r.implementation->>'definition_sha256'=definition_digest
         AND private.lf_fact_producer_implementation_valid_v1(r.implementation) IS TRUE)
  THEN RAISE EXCEPTION 'FACT_PRODUCER_QUALIFICATION_SOURCE_DRIFT'; END IF;
  IF EXISTS(SELECT 1 FROM private.lf_component_activations_v1 WHERE component_type='FACT_PRODUCER' AND component_code=component)
     OR EXISTS(SELECT 1 FROM public.lf_test_requirement_bindings WHERE subject_type='FACT_PRODUCER' AND subject_code=component)
  THEN RAISE EXCEPTION 'FACT_PRODUCER_QUALIFICATION_PREEXISTING_STATE'; END IF;
  SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]'::jsonb) INTO activations_before
    FROM private.lf_component_activations_v1 a;
  d03_before:=pg_get_functiondef('private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)'::regprocedure);
  INSERT INTO public.lf_test_suites(suite_code,module_code,name,version,status,execution_policy,metadata,created_by_execution_id)
  VALUES (suite,'PROFILE_GOVERNANCE','Productor de hechos base: paridad y controles de registro','v1','CANDIDATO',
    '{"normalized_ci_evidence_required":true,"db_matrix_runner_applicable":false}'::jsonb,
    jsonb_build_object('subject_type','FACT_PRODUCER','subject_code',component,'proof_schema',proof->>'schema_version'),train);
  INSERT INTO public.lf_test_suite_cases(suite_code,test_code,test_order,title,test_type,execution_mode,severity,status,
    input_payload,expected_output,metadata,created_by_execution_id)
  VALUES
    (suite,'registration_without_activation_preserves_d03',1,'Registro sin activar conserva D03','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"registration_without_activation"}','{"asserted_case":"registration_without_activation_preserves_d03"}','{"qualification_role":"POSITIVE"}',train),
    (suite,'unqualified_or_wrong_digest_denied',2,'Resolver rechaza productor no activo y digest erróneo','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"unqualified_or_wrong_digest"}','{"asserted_case":"unqualified_or_wrong_digest_denied"}','{"qualification_role":"NEGATIVE"}',train),
    (suite,'qualified_base_exact_parity',3,'Base calificada conserva hechos y valores desconocidos','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"base_exact_parity"}','{"asserted_case":"qualified_base_exact_parity"}','{"qualification_role":"POSITIVE"}',train);
  INSERT INTO public.lf_test_requirement_bindings(binding_code,subject_type,subject_code,suite_code,status,
    required,min_pass_rate,false_pass_tolerance,independent_review_required,rollback_required,currentness_mode,
    activation_condition,effective_from,created_by_execution_id)
  VALUES (binding,'FACT_PRODUCER',component,suite,'ACTIVE',true,1,0,false,false,'EXACT_REVISION','{"type":"ALWAYS"}',now(),train);
  IF jsonb_array_length(proof->'cases')<>3 OR EXISTS (
    SELECT 1 FROM public.lf_test_suite_cases c WHERE c.suite_code=suite AND NOT EXISTS(
      SELECT 1 FROM jsonb_array_elements(proof->'cases') p(item)
      WHERE p.item->>'test_code'=c.test_code AND p.item->>'status'='PASS' AND p.item->'observed'=c.expected_output)
  ) THEN RAISE EXCEPTION 'FACT_PRODUCER_QUALIFICATION_OBSERVATION_MISMATCH'; END IF;
  suite_revision:=public.lf_test_suite_revision_sha256_v1(suite);
  SELECT jsonb_agg(jsonb_build_object('test_code',p.item->>'test_code','status',p.item->>'status',
    'actual_output',(p.item->'observed')||jsonb_build_object('subject_code',component,'revision_sha256',revision,
      'contract_sha256',contract_digest,'suite_revision_sha256',suite_revision),
    'evidence_payload',jsonb_build_object('evidence_schema',proof->>'schema_version','server_version',proof->>'server_version',
      'observation_source','EXACT_PG17_CI_JOB_LOG','test_source_blob_sha','cc03c57b8cd438e876231c7a4b8be9ae70c82cb1','producer_definition_sha256',definition_digest)
  ) ORDER BY p.item->>'test_code') INTO result_rows FROM jsonb_array_elements(proof->'cases') p(item);
  normalized:=public.lf_record_external_ci_suite_evidence_v1(suite,repo,'SALY Creative Order PG17 (isolated)',
    'LF component registry + J18 pilot PG17 (PGlite)',evidence_workflow,evidence_job,evidence_head,result_rows,
    format('GITHUB_ACTIONS:%s:%s:%s',repo,evidence_workflow,evidence_job));
  suite_run:=(normalized->>'suite_run_id')::uuid;
  IF suite_run IS NULL OR normalized->>'suite_status' IS DISTINCT FROM 'PASSED'
  THEN RAISE EXCEPTION 'FACT_PRODUCER_QUALIFICATION_EVIDENCE_NOT_RECORDED'; END IF;
  qualification:=private.lf_component_qualify_v1('FACT_PRODUCER',component,revision,ARRAY[suite_run],train);
  IF NOT EXISTS(SELECT 1 FROM public.lf_qualification_receipts q WHERE q.qualification_id=qualification
     AND q.subject_type='FACT_PRODUCER' AND q.subject_code=component AND q.revision_sha256=revision
     AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND q.source_execution_id=train
     AND q.classification_fingerprint=contract_digest AND q.suite_run_ids=ARRAY[suite_run])
     OR pg_get_functiondef('private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)'::regprocedure) IS DISTINCT FROM d03_before
     OR (SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]'::jsonb) FROM private.lf_component_activations_v1 a) IS DISTINCT FROM activations_before
  THEN RAISE EXCEPTION 'FACT_PRODUCER_QUALIFICATION_READBACK_MISMATCH'; END IF;
  RAISE NOTICE 'LF_FACT_PRODUCER_BASE_QUALIFICATION_RECORDED qualification_id=% suite_run_id=% revision=%',qualification,suite_run,revision;
END $qualification$;
COMMIT;
