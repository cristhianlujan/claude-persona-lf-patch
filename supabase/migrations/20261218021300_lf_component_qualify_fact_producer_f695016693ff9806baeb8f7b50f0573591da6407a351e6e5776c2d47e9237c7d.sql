-- P2c QUALIFY only; #6081 published registration, exact PASE job observed 18/18.
-- Evidence: https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50206261642/job/154839373194
-- ACTIVATE requires a subsequent Train and the real qualification receipt.
BEGIN;
DO $qualification$
DECLARE
  component constant text := 'ci_wait_age_seconds';
  revision constant text := 'f695016693ff9806baeb8f7b50f0573591da6407a351e6e5776c2d47e9237c7d';
  contract_digest constant text := 'e8ea450779d6cd35e1ebd49887ced81780cb99f995c5ff4f52d1b30c764065cd';
  definition_digest constant text := '3bba24fdb54d1006cf71ed18dfd29868e9b82a1fee8382f1a76df43c7d0c3fc0';
  entrypoint constant text := 'private.lf_ci_wait_age_seconds_v1(text,text,text)';
  suite constant text := 'TS-LF-CI-WAIT-AGE-V1';
  binding constant text := 'BIND-LF-CI-WAIT-AGE-V1';
  repo constant text := 'cristhianlujan/claude-persona-lf-patch';
  evidence_head constant text := 'd27d3c22bb2742d68e5536685394a5730f92d931';
  evidence_workflow constant bigint := 50206261642;
  evidence_job constant bigint := 154839373194;
  proof constant jsonb := $proof${"schema_version":"LF_COMPONENT_QUALIFICATION_CASES_V1","subject_type":"FACT_PRODUCER","subject_code":"ci_wait_age_seconds","revision_sha256":"f695016693ff9806baeb8f7b50f0573591da6407a351e6e5776c2d47e9237c7d","contract_sha256":"e8ea450779d6cd35e1ebd49887ced81780cb99f995c5ff4f52d1b30c764065cd","definition_sha256":"3bba24fdb54d1006cf71ed18dfd29868e9b82a1fee8382f1a76df43c7d0c3fc0","server_version_num":170012,"terminal_marker":"P2C_WAIT_AGE_PG17_PASS 18/18 fixture_only=true","cases":[{"test_code":"registration_without_activation","status":"PASS","observed":{"passed":true,"legacy_cases":6,"legacy_equal":true}},{"test_code":"age_below","status":"PASS","observed":{"passed":true,"age":1799,"decision":"ESPERAR","rule":"ENF_CI_PENDING"}},{"test_code":"age_at","status":"PASS","observed":{"passed":true,"age":1800,"decision":"CORREGIR","rule":"ENF_CI_UNDETERMINED_EXPIRED"}},{"test_code":"age_above","status":"PASS","observed":{"passed":true,"age":1801,"decision":"CORREGIR","rule":"ENF_CI_UNDETERMINED_EXPIRED"}},{"test_code":"no_reset","status":"PASS","observed":{"passed":true}},{"test_code":"foreign","status":"PASS","observed":{"passed":true}},{"test_code":"forged","status":"PASS","observed":{"passed":true}},{"test_code":"missing","status":"PASS","observed":{"passed":true}},{"test_code":"nonterminal_below","status":"PASS","observed":{"passed":true,"age":1799,"decision":"ESPERAR","rule":"ENF_CI_PENDING"}},{"test_code":"nonterminal_at","status":"PASS","observed":{"passed":true,"age":1800,"decision":"CORREGIR","rule":"ENF_CI_STALLED"}},{"test_code":"nonterminal_above","status":"PASS","observed":{"passed":true,"age":1801,"decision":"CORREGIR","rule":"ENF_CI_STALLED"}},{"test_code":"terminal_pass","status":"PASS","observed":{"passed":true}},{"test_code":"rejected","status":"PASS","observed":{"passed":true}},{"test_code":"earlier_deadline","status":"PASS","observed":{"passed":true}},{"test_code":"no_effect","status":"PASS","observed":{"passed":true}},{"test_code":"no_overlap","status":"PASS","observed":{"passed":true}},{"test_code":"anchor_verified","status":"PASS","observed":{"passed":true}},{"test_code":"rollback","status":"PASS","observed":{"passed":true}}]}$proof$::jsonb;
  train text;
  train_count integer;
  result_rows jsonb;
  suite_run uuid;
  suite_revision text;
  normalized jsonb;
  qualification uuid;
  activations_before jsonb;
  revision_before jsonb;
  resolver_before text;
BEGIN
  SELECT count(*),min(execution_id) INTO train_count,train FROM public.lf_operation_execution
   WHERE operation_code='ACTUALIZACION_DB_LF' AND status='IN_PROGRESS'
     AND substr(target_code,15)='_lf_component_qualify_fact_producer_'||revision
     AND private.lf_component_train_authorized_v1(execution_id,'QUALIFY','FACT_PRODUCER',revision) IS TRUE;
  IF train_count<>1 THEN
    RAISE EXCEPTION 'P2C_QUALIFICATION_AUTHORITY_REQUIRED' USING HINT='Recover the exact authorized QUALIFY Train execution.';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('lf_component:FACT_PRODUCER:'||component,0));
  SELECT to_jsonb(r) INTO revision_before FROM private.lf_component_revisions_v1 r
   WHERE r.component_type='FACT_PRODUCER' AND r.component_code=component
     AND r.revision_sha256=revision AND r.contract_sha256=contract_digest
     AND r.implementation->>'entrypoint'=entrypoint
     AND r.implementation->>'definition_sha256'=definition_digest
     AND r.contract=private.lf_fact_producer_contract_v1(component)
     AND private.lf_fact_producer_implementation_valid_v1(r.implementation) IS TRUE
     AND private.lf_component_compatibility_v1('FACT_PRODUCER',component,revision)->'compatible'='true'::jsonb;
  IF revision_before IS NULL
     OR proof->>'subject_type' IS DISTINCT FROM 'FACT_PRODUCER'
     OR proof->>'subject_code' IS DISTINCT FROM component
     OR proof->>'revision_sha256' IS DISTINCT FROM revision
     OR proof->>'contract_sha256' IS DISTINCT FROM contract_digest
     OR proof->>'definition_sha256' IS DISTINCT FROM definition_digest
     OR proof->>'terminal_marker' IS DISTINCT FROM 'P2C_WAIT_AGE_PG17_PASS 18/18 fixture_only=true'
  THEN RAISE EXCEPTION 'P2C_QUALIFICATION_SOURCE_DRIFT' USING HINT='Reconcile the published revision, contract, implementation and exact PG17 evidence.'; END IF;
  IF EXISTS(SELECT 1 FROM private.lf_component_activations_v1 WHERE component_type='FACT_PRODUCER' AND component_code=component)
     OR EXISTS(SELECT 1 FROM public.lf_qualification_receipts WHERE subject_type='FACT_PRODUCER' AND subject_code=component)
     OR EXISTS(SELECT 1 FROM public.lf_test_requirement_bindings WHERE subject_type='FACT_PRODUCER' AND subject_code=component)
  THEN RAISE EXCEPTION 'P2C_QUALIFICATION_PREEXISTING_STATE' USING HINT='Read back the existing governed state; do not duplicate qualification or activation.'; END IF;
  SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]'::jsonb) INTO activations_before
    FROM private.lf_component_activations_v1 a;
  resolver_before:=pg_get_functiondef('private.lf_d06_ci_wait_fact_v1(text,text,text)'::regprocedure);
  IF private.lf_d06_ci_wait_fact_v1('P2C-QUALIFY-ABSENT','no-step','1') IS NOT NULL
  THEN RAISE EXCEPTION 'P2C_QUALIFICATION_UNEXPECTED_ACTIVE' USING HINT='Reconcile the existing producer activation before QUALIFY.'; END IF;

  INSERT INTO public.lf_test_suites(suite_code,module_code,name,version,status,execution_policy,metadata,created_by_execution_id)
  VALUES (suite,'PROFILE_GOVERNANCE','Edad de espera CI del mismo sujeto: límites, paridad y rechazo','v1','CANDIDATO',
    '{"normalized_ci_evidence_required":true,"db_matrix_runner_applicable":false}'::jsonb,
    jsonb_build_object('subject_type','FACT_PRODUCER','subject_code',component,'proof_schema',proof->>'schema_version'),train);
  INSERT INTO public.lf_test_suite_cases(suite_code,test_code,test_order,title,test_type,execution_mode,severity,status,
    input_payload,expected_output,metadata,created_by_execution_id)
  VALUES
    (suite,'registration_without_activation',1,'registration_without_activation','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"registration_without_activation"}','{"passed":true,"legacy_cases":6,"legacy_equal":true}','{"qualification_role":"POSITIVE"}',train),
    (suite,'age_below',2,'age_below','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"age_below"}','{"passed":true,"age":1799,"decision":"ESPERAR","rule":"ENF_CI_PENDING"}','{"qualification_role":"POSITIVE"}',train),
    (suite,'age_at',3,'age_at','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"age_at"}','{"passed":true,"age":1800,"decision":"CORREGIR","rule":"ENF_CI_UNDETERMINED_EXPIRED"}','{"qualification_role":"NEGATIVE"}',train),
    (suite,'age_above',4,'age_above','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"age_above"}','{"passed":true,"age":1801,"decision":"CORREGIR","rule":"ENF_CI_UNDETERMINED_EXPIRED"}','{"qualification_role":"NEGATIVE"}',train),
    (suite,'no_reset',5,'no_reset','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"no_reset"}','{"passed":true}','{"qualification_role":"NEGATIVE"}',train),
    (suite,'foreign',6,'foreign','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"foreign"}','{"passed":true}','{"qualification_role":"NEGATIVE"}',train),
    (suite,'forged',7,'forged','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"forged"}','{"passed":true}','{"qualification_role":"NEGATIVE"}',train),
    (suite,'missing',8,'missing','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"missing"}','{"passed":true}','{"qualification_role":"NEGATIVE"}',train),
    (suite,'nonterminal_below',9,'nonterminal_below','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"nonterminal_below"}','{"passed":true,"age":1799,"decision":"ESPERAR","rule":"ENF_CI_PENDING"}','{"qualification_role":"POSITIVE"}',train),
    (suite,'nonterminal_at',10,'nonterminal_at','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"nonterminal_at"}','{"passed":true,"age":1800,"decision":"CORREGIR","rule":"ENF_CI_STALLED"}','{"qualification_role":"NEGATIVE"}',train),
    (suite,'nonterminal_above',11,'nonterminal_above','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"nonterminal_above"}','{"passed":true,"age":1801,"decision":"CORREGIR","rule":"ENF_CI_STALLED"}','{"qualification_role":"NEGATIVE"}',train),
    (suite,'terminal_pass',12,'terminal_pass','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"terminal_pass"}','{"passed":true}','{"qualification_role":"POSITIVE"}',train),
    (suite,'rejected',13,'rejected','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"rejected"}','{"passed":true}','{"qualification_role":"NEGATIVE"}',train),
    (suite,'earlier_deadline',14,'earlier_deadline','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"earlier_deadline"}','{"passed":true}','{"qualification_role":"NEGATIVE"}',train),
    (suite,'no_effect',15,'no_effect','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"no_effect"}','{"passed":true}','{"qualification_role":"NEGATIVE"}',train),
    (suite,'no_overlap',16,'no_overlap','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"no_overlap"}','{"passed":true}','{"qualification_role":"NEGATIVE"}',train),
    (suite,'anchor_verified',17,'anchor_verified','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"anchor_verified"}','{"passed":true}','{"qualification_role":"POSITIVE"}',train),
    (suite,'rollback',18,'rollback','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"rollback"}','{"passed":true}','{"qualification_role":"NEGATIVE"}',train);
  INSERT INTO public.lf_test_requirement_bindings(binding_code,subject_type,subject_code,suite_code,status,
    required,min_pass_rate,false_pass_tolerance,independent_review_required,rollback_required,currentness_mode,
    activation_condition,effective_from,created_by_execution_id)
  VALUES (binding,'FACT_PRODUCER',component,suite,'ACTIVE',true,1,0,false,false,'EXACT_REVISION','{"type":"ALWAYS"}',now(),train);
  IF jsonb_array_length(proof->'cases')<>18 OR EXISTS (
    SELECT 1 FROM public.lf_test_suite_cases c WHERE c.suite_code=suite AND NOT EXISTS(
      SELECT 1 FROM jsonb_array_elements(proof->'cases') p(item)
      WHERE p.item->>'test_code'=c.test_code AND p.item->>'status'='PASS' AND p.item->'observed'=c.expected_output)
  ) THEN RAISE EXCEPTION 'P2C_QUALIFICATION_OBSERVATION_MISMATCH' USING HINT='Recover every positive and negative case from the exact terminal job.'; END IF;
  suite_revision:=public.lf_test_suite_revision_sha256_v1(suite);
  SELECT jsonb_agg(jsonb_build_object('test_code',p.item->>'test_code','status',p.item->>'status',
    'actual_output',(p.item->'observed')||jsonb_build_object('subject_code',component,'revision_sha256',revision,
      'contract_sha256',contract_digest,'suite_revision_sha256',suite_revision),
    'evidence_payload',jsonb_build_object('evidence_schema',proof->>'schema_version','server_version_num',proof->'server_version_num',
      'observation_source','EXACT_PG17_CI_JOB_LOG','terminal_marker',proof->>'terminal_marker',
      'registration_source_blob_sha','aba4499f396c2c4576f76f944c1f89c667187d38','test_source_blob_sha','00e09ccfb7f1acdb6f5ae69edf842862255eff62',
      'sql_fixture_blob_sha','e3fa41acccb2e02619b09d6e6407afdb72aa0778','rule_fixture_blob_sha','1eb12c3762635d36bae171a6a3f0e0d810788a3a',
      'producer_definition_sha256',definition_digest)
  ) ORDER BY p.item->>'test_code') INTO result_rows FROM jsonb_array_elements(proof->'cases') p(item);
  normalized:=public.lf_record_external_ci_suite_evidence_v1(suite,repo,'PASE','PASE',
    evidence_workflow,evidence_job,evidence_head,result_rows,
    format('GITHUB_ACTIONS:%s:%s:%s',repo,evidence_workflow,evidence_job));
  suite_run:=(normalized->>'suite_run_id')::uuid;
  IF suite_run IS NULL OR normalized->>'suite_status' IS DISTINCT FROM 'PASSED'
      OR (normalized->>'tests_total')::integer IS DISTINCT FROM 18
      OR private.lf_component_proof_v1('FACT_PRODUCER',component,revision,contract_digest,ARRAY[suite_run]) IS NOT TRUE
  THEN RAISE EXCEPTION 'P2C_QUALIFICATION_EVIDENCE_NOT_RECORDED' USING HINT='Reconcile the normalized exact case set, source and suite identity.'; END IF;
  qualification:=private.lf_component_qualify_v1('FACT_PRODUCER',component,revision,ARRAY[suite_run],train);
  IF NOT EXISTS(SELECT 1 FROM public.lf_qualification_receipts q WHERE q.qualification_id=qualification
     AND q.subject_type='FACT_PRODUCER' AND q.subject_code=component AND q.revision_sha256=revision
     AND q.qualification_authority='LF_COMPONENT_QUALIFICATION_V1'
     AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND q.qualified_at IS NOT NULL AND q.source_execution_id=train
     AND q.classification_fingerprint=contract_digest AND q.suite_run_ids=ARRAY[suite_run])
     OR (SELECT to_jsonb(r) FROM private.lf_component_revisions_v1 r WHERE r.component_type='FACT_PRODUCER'
         AND r.component_code=component AND r.revision_sha256=revision) IS DISTINCT FROM revision_before
     OR pg_get_functiondef('private.lf_d06_ci_wait_fact_v1(text,text,text)'::regprocedure) IS DISTINCT FROM resolver_before
     OR private.lf_d06_ci_wait_fact_v1('P2C-QUALIFY-ABSENT','no-step','1') IS NOT NULL
     OR (SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]'::jsonb) FROM private.lf_component_activations_v1 a) IS DISTINCT FROM activations_before
  THEN RAISE EXCEPTION 'P2C_QUALIFICATION_READBACK_MISMATCH' USING HINT='Reconcile the immutable revision and qualification before requesting ACTIVATE.'; END IF;
  RAISE NOTICE 'P2C_WAIT_AGE_QUALIFICATION_RECORDED qualification_id=% suite_run_id=% revision=%',qualification,suite_run,revision;
END $qualification$;
COMMIT;
