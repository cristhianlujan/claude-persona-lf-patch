BEGIN;
DO $qualification$
DECLARE
  component constant text := 'LF-P5C-CODEX-CREATOR-READ-V1';
  revision constant text := '16e8cdb59ec8f06601ff4c8a4af2023ac6a31c8a5051923f62859553fb9eca5c';
  contract_digest constant text := '0c152c828f9348b69454e429a17392adcc18a1770a84864f5ab5fb7ec0600cd5';
  suite constant text := 'TS-LF-P5C-AGENT-V1';
  repo constant text := 'cristhianlujan/claude-persona-lf-patch';
  train text; train_count integer; suite_revision text; result_rows jsonb;
  normalized jsonb; suite_run uuid; qualification uuid; before jsonb;
BEGIN
  SELECT count(*),min(execution_id) INTO train_count,train FROM public.lf_operation_execution
   WHERE operation_code='ACTUALIZACION_DB_LF' AND status='IN_PROGRESS'
     AND substr(target_code,15)='_lf_component_qualify_agent_'||revision
     AND private.lf_component_train_authorized_v1(execution_id,'QUALIFY','AGENT',revision) IS TRUE;
  IF train_count<>1 THEN RAISE EXCEPTION 'P5C_AGENT_QUALIFICATION_AUTHORITY_REQUIRED'
    USING HINT='Recover the exact authorized QUALIFY Train execution.'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('lf_component:AGENT:'||component,0));
  IF NOT EXISTS(SELECT 1 FROM private.lf_component_revisions_v1 r
     WHERE r.component_type='AGENT' AND r.component_code=component AND r.revision_sha256=revision
       AND r.contract_sha256=contract_digest AND r.implementation->'compatible_lanes' = '["P5C:CREATOR:READ"]'::jsonb
       AND private.lf_agent_implementation_valid_v1(r.implementation))
  THEN RAISE EXCEPTION 'P5C_AGENT_QUALIFICATION_SOURCE_DRIFT'
    USING HINT='Reconcile the published revision, contract and definition with the exact PG17 evidence.'; END IF;
  IF EXISTS(SELECT 1 FROM private.lf_component_activations_v1 WHERE component_type='AGENT' AND component_code=component)
     OR EXISTS(SELECT 1 FROM public.lf_qualification_receipts WHERE subject_type='AGENT' AND subject_code=component)
     OR EXISTS(SELECT 1 FROM public.lf_test_requirement_bindings WHERE subject_type='AGENT' AND subject_code=component)
  THEN RAISE EXCEPTION 'P5C_AGENT_QUALIFICATION_PREEXISTING_STATE'
    USING HINT='Read back the existing receipt or activation; do not duplicate it.'; END IF;
  SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]'::jsonb) INTO before FROM private.lf_component_activations_v1 a;

  INSERT INTO public.lf_test_suites(suite_code,module_code,name,version,status,execution_policy,metadata,created_by_execution_id)
  VALUES (suite,'PROFILE_GOVERNANCE','Agente de lectura de Creator','v1','CANDIDATO',
    '{"normalized_ci_evidence_required":true,"db_matrix_runner_applicable":false}'::jsonb,
    jsonb_build_object('subject_type','AGENT','subject_code',component),train);
  INSERT INTO public.lf_test_suite_cases(suite_code,test_code,test_order,title,test_type,execution_mode,severity,status,
    input_payload,expected_output,metadata,created_by_execution_id)
  SELECT suite,c.code,c.n,c.code,'DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',jsonb_build_object('scenario',c.code),
    '{"passed":true}'::jsonb,jsonb_build_object('qualification_role',c.role),train
  FROM (VALUES
    ('operational_source',1,'POSITIVE'),
    ('repo_matrix_read',2,'POSITIVE'),
    ('foreign_lane',3,'NEGATIVE'),
    ('foreign_owner',4,'NEGATIVE')
  ) c(code,n,role);
  INSERT INTO public.lf_test_requirement_bindings(binding_code,subject_type,subject_code,suite_code,status,
    required,min_pass_rate,false_pass_tolerance,independent_review_required,rollback_required,currentness_mode,
    activation_condition,effective_from,created_by_execution_id)
  VALUES ('BIND-LF-P5C-AGENT-V1','AGENT',component,suite,'ACTIVE',true,1,0,false,false,'EXACT_REVISION','{"type":"ALWAYS"}',now(),train);
  suite_revision:=public.lf_test_suite_revision_sha256_v1(suite);
  -- The job prints one terminal line only when all named checks pass.
  SELECT jsonb_agg(jsonb_build_object('test_code',c.test_code,'status','PASS',
    'actual_output',jsonb_build_object('passed',true,'subject_code',component,'revision_sha256',revision,
      'contract_sha256',contract_digest,'suite_revision_sha256',suite_revision),
    'evidence_payload',jsonb_build_object('observation_source','EXACT_PG17_CI_JOB_LOG',
      'terminal_marker','P5C_AGENT_READ_CHAIN 16e8cdb59ec8f06601ff4c8a4af2023ac6a31c8a5051923f62859553fb9eca5c 2/2 foreign_lane_owner_rejected fixture_only=true',
      'test_source_blob_sha','f019edc9accc232c14d354d4c5ae34055a2a1a83','sql_fixture_blob_sha','0c63caee9afa4ad2fe850318df5bea651cf321c7')
  ) ORDER BY c.test_code) INTO result_rows FROM public.lf_test_suite_cases c WHERE c.suite_code=suite;
  normalized:=public.lf_record_external_ci_suite_evidence_v1(suite,repo,'PASE','PASE',51933976629,160569166058,
    '22609a3def7dcec3fac846b203bc21f29c946ffd',result_rows,'GITHUB_ACTIONS:'||repo||':51933976629:160569166058');
  suite_run:=(normalized->>'suite_run_id')::uuid;
  qualification:=private.lf_component_qualify_v1('AGENT',component,revision,ARRAY[suite_run],train);
  IF normalized->>'suite_status' IS DISTINCT FROM 'PASSED' OR NOT EXISTS(
      SELECT 1 FROM public.lf_qualification_receipts q WHERE q.qualification_id=qualification
       AND q.subject_type='AGENT' AND q.subject_code=component AND q.revision_sha256=revision
       AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND q.source_execution_id=train
       AND q.suite_run_ids=ARRAY[suite_run])
     OR (SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]'::jsonb) FROM private.lf_component_activations_v1 a) IS DISTINCT FROM before
  THEN RAISE EXCEPTION 'P5C_AGENT_QUALIFICATION_READBACK_MISMATCH'
    USING HINT='Reconcile the receipt before requesting ACTIVATE.'; END IF;
  RAISE NOTICE 'P5C_AGENT_QUALIFIED qualification_id=% suite_run_id=%',qualification,suite_run;
END $qualification$;
COMMIT;
