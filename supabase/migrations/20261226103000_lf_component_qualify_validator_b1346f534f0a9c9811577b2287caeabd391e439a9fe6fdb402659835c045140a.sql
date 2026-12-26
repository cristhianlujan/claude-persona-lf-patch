BEGIN;
DO $qualification$
DECLARE
  component constant text := 'live_evidence_valid';
  revision constant text := 'b1346f534f0a9c9811577b2287caeabd391e439a9fe6fdb402659835c045140a';
  contract_digest constant text := '58224e3885468b37f841ab51d74081f76aec96445a1bb49e51c143912b92b097';
  definition_digest constant text := 'f96242db1869fe8a764baf73942f2242fab90a475e5acca572d0eeacecf6b9aa';
  suite constant text := 'TS-LF-P5C-EVIDENCE-V1';
  repo constant text := 'cristhianlujan/claude-persona-lf-patch';
  train text; train_count integer; suite_revision text; result_rows jsonb;
  normalized jsonb; suite_run uuid; qualification uuid; before jsonb;
BEGIN
  SELECT count(*),min(execution_id) INTO train_count,train FROM public.lf_operation_execution
   WHERE operation_code='ACTUALIZACION_DB_LF' AND status='IN_PROGRESS'
     AND substr(target_code,15)='_lf_component_qualify_validator_'||revision
     AND private.lf_component_train_authorized_v1(execution_id,'QUALIFY','VALIDATOR',revision) IS TRUE;
  IF train_count<>1 THEN RAISE EXCEPTION 'P5C_EVIDENCE_QUALIFICATION_AUTHORITY_REQUIRED'
    USING HINT='Recover the exact authorized QUALIFY Train execution.'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('lf_component:VALIDATOR:'||component,0));
  IF NOT EXISTS(SELECT 1 FROM private.lf_component_revisions_v1 r
     WHERE r.component_type='VALIDATOR' AND r.component_code=component AND r.revision_sha256=revision
       AND r.contract_sha256=contract_digest AND r.implementation->>'definition_sha256'=definition_digest
       AND private.lf_validator_implementation_valid_v1(r.implementation))
  THEN RAISE EXCEPTION 'P5C_EVIDENCE_QUALIFICATION_SOURCE_DRIFT'
    USING HINT='Reconcile the published revision, contract and definition with the exact PG17 evidence.'; END IF;
  IF EXISTS(SELECT 1 FROM private.lf_component_activations_v1 WHERE component_type='VALIDATOR' AND component_code=component)
     OR EXISTS(SELECT 1 FROM public.lf_qualification_receipts WHERE subject_type='VALIDATOR' AND subject_code=component)
     OR EXISTS(SELECT 1 FROM public.lf_test_requirement_bindings WHERE subject_type='VALIDATOR' AND subject_code=component)
  THEN RAISE EXCEPTION 'P5C_EVIDENCE_QUALIFICATION_PREEXISTING_STATE'
    USING HINT='Read back the existing receipt or activation; do not duplicate it.'; END IF;
  SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]'::jsonb) INTO before FROM private.lf_component_activations_v1 a;

  INSERT INTO public.lf_test_suites(suite_code,module_code,name,version,status,execution_policy,metadata,created_by_execution_id)
  VALUES (suite,'PROFILE_GOVERNANCE','Validación de evidencia de Creator','v1','CANDIDATO',
    '{"normalized_ci_evidence_required":true,"db_matrix_runner_applicable":false}'::jsonb,
    jsonb_build_object('subject_type','VALIDATOR','subject_code',component),train);
  INSERT INTO public.lf_test_suite_cases(suite_code,test_code,test_order,title,test_type,execution_mode,severity,status,
    input_payload,expected_output,metadata,created_by_execution_id)
  SELECT suite,c.code,c.n,c.code,'DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',jsonb_build_object('scenario',c.code),
    '{"passed":true}'::jsonb,jsonb_build_object('qualification_role',c.role),train
  FROM (VALUES
    ('operational_source',1,'POSITIVE'),
    ('repo_matrix_read',2,'POSITIVE'),
    ('crossed_source',3,'NEGATIVE'),
    ('crossed_matrix',4,'NEGATIVE'),
    ('missing_assertions_source',5,'NEGATIVE'),
    ('missing_assertions_matrix',6,'NEGATIVE'),
    ('missing_blob',7,'NEGATIVE')
  ) c(code,n,role);
  INSERT INTO public.lf_test_requirement_bindings(binding_code,subject_type,subject_code,suite_code,status,
    required,min_pass_rate,false_pass_tolerance,independent_review_required,rollback_required,currentness_mode,
    activation_condition,effective_from,created_by_execution_id)
  VALUES ('BIND-LF-P5C-EVIDENCE-V1','VALIDATOR',component,suite,'ACTIVE',true,1,0,false,false,'EXACT_REVISION','{"type":"ALWAYS"}',now(),train);
  suite_revision:=public.lf_test_suite_revision_sha256_v1(suite);
  -- The job prints one terminal line only when all named checks pass.
  SELECT jsonb_agg(jsonb_build_object('test_code',c.test_code,'status','PASS',
    'actual_output',jsonb_build_object('passed',true,'subject_code',component,'revision_sha256',revision,
      'contract_sha256',contract_digest,'suite_revision_sha256',suite_revision),
    'evidence_payload',jsonb_build_object('observation_source','EXACT_PG17_CI_JOB_LOG',
      'terminal_marker','P5C_CREATOR_READ_CHAIN',
      'test_source_blob_sha','a3e66ae8f0183e1aeee46c9dc627002364041c72','sql_fixture_blob_sha','0df1e61f73e460996861e65e30d98001295cd970')
  ) ORDER BY c.test_code) INTO result_rows FROM public.lf_test_suite_cases c WHERE c.suite_code=suite;
  normalized:=public.lf_record_external_ci_suite_evidence_v1(suite,repo,'PASE','PASE',51933202061,160566726515,
    'b59bc48bbbaf47116ef1110349f1147e08e4f850',result_rows,'GITHUB_ACTIONS:'||repo||':51933202061:160566726515');
  suite_run:=(normalized->>'suite_run_id')::uuid;
  qualification:=private.lf_component_qualify_v1('VALIDATOR',component,revision,ARRAY[suite_run],train);
  IF normalized->>'suite_status' IS DISTINCT FROM 'PASSED' OR NOT EXISTS(
      SELECT 1 FROM public.lf_qualification_receipts q WHERE q.qualification_id=qualification
       AND q.subject_type='VALIDATOR' AND q.subject_code=component AND q.revision_sha256=revision
       AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND q.source_execution_id=train
       AND q.suite_run_ids=ARRAY[suite_run])
     OR (SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]'::jsonb) FROM private.lf_component_activations_v1 a) IS DISTINCT FROM before
  THEN RAISE EXCEPTION 'P5C_EVIDENCE_QUALIFICATION_READBACK_MISMATCH'
    USING HINT='Reconcile the receipt before requesting ACTIVATE.'; END IF;
  RAISE NOTICE 'P5C_EVIDENCE_QUALIFIED qualification_id=% suite_run_id=%',qualification,suite_run;
END $qualification$;
COMMIT;
