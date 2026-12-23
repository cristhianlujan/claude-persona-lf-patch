-- QUALIFY only. Nine cases observed in the exact PASE job of the published head.
-- Evidence: https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/51358129309/job/158670962440
-- ACTIVATE is a separate Train on the receipt recorded here.
BEGIN;
DO $qualification$
DECLARE
  component constant text := 'required_skills_completed';
  revision constant text := '6e6899be125dd2812ac1af51e2bb71fc327e4e1d4ceeab8a4062769e25f9e8bc';
  contract_digest constant text := '489da66952454ddf3778e05f18d9cfbf6e3a171dcb83b7cb7ce179e03936ecc8';
  definition_digest constant text := '800b2235add749437d5d111dd22d936f93f14876c065ea240ca30973bf171b01';
  suite constant text := 'TS-LF-REQUIRED-SKILL-V1';
  repo constant text := 'cristhianlujan/claude-persona-lf-patch';
  train text; train_count integer; suite_revision text; result_rows jsonb;
  normalized jsonb; suite_run uuid; qualification uuid; before jsonb;
BEGIN
  SELECT count(*),min(execution_id) INTO train_count,train FROM public.lf_operation_execution
   WHERE operation_code='ACTUALIZACION_DB_LF' AND status='IN_PROGRESS'
     AND substr(target_code,15)='_lf_component_qualify_validator_'||revision
     AND private.lf_component_train_authorized_v1(execution_id,'QUALIFY','VALIDATOR',revision) IS TRUE;
  IF train_count<>1 THEN RAISE EXCEPTION 'REQUIRED_SKILL_QUALIFICATION_AUTHORITY_REQUIRED'
    USING HINT='Recover the exact authorized QUALIFY Train execution.'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('lf_component:VALIDATOR:'||component,0));
  IF NOT EXISTS(SELECT 1 FROM private.lf_component_revisions_v1 r
     WHERE r.component_type='VALIDATOR' AND r.component_code=component AND r.revision_sha256=revision
       AND r.contract_sha256=contract_digest AND r.implementation->>'definition_sha256'=definition_digest
       AND private.lf_validator_implementation_valid_v1(r.implementation))
  THEN RAISE EXCEPTION 'REQUIRED_SKILL_QUALIFICATION_SOURCE_DRIFT'
    USING HINT='Reconcile the published revision, contract and definition with the exact PG17 evidence.'; END IF;
  IF EXISTS(SELECT 1 FROM private.lf_component_activations_v1 WHERE component_type='VALIDATOR' AND component_code=component)
     OR EXISTS(SELECT 1 FROM public.lf_qualification_receipts WHERE subject_type='VALIDATOR' AND subject_code=component)
     OR EXISTS(SELECT 1 FROM public.lf_test_requirement_bindings WHERE subject_type='VALIDATOR' AND subject_code=component)
  THEN RAISE EXCEPTION 'REQUIRED_SKILL_QUALIFICATION_PREEXISTING_STATE'
    USING HINT='Read back the existing receipt or activation; do not duplicate it.'; END IF;
  SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]'::jsonb) INTO before FROM private.lf_component_activations_v1 a;

  INSERT INTO public.lf_test_suites(suite_code,module_code,name,version,status,execution_policy,metadata,created_by_execution_id)
  VALUES (suite,'PROFILE_GOVERNANCE','Skill obligatoria calculada por el servidor: decide, repara y continúa','v1','CANDIDATO',
    '{"normalized_ci_evidence_required":true,"db_matrix_runner_applicable":false}'::jsonb,
    jsonb_build_object('subject_type','VALIDATOR','subject_code',component),train);
  INSERT INTO public.lf_test_suite_cases(suite_code,test_code,test_order,title,test_type,execution_mode,severity,status,
    input_payload,expected_output,metadata,created_by_execution_id)
  SELECT suite,c.code,c.n,c.code,'DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',jsonb_build_object('scenario',c.code),
    '{"passed":true}'::jsonb,jsonb_build_object('qualification_role',c.role),train
  FROM (VALUES
    ('admitted_before_rule',1,'POSITIVE'),
    ('snapshot',2,'POSITIVE'),
    ('pass_without_skill',3,'POSITIVE'),
    ('pass_with_skill',4,'POSITIVE'),
    ('block',5,'NEGATIVE'),
    ('order',6,'NEGATIVE'),
    ('repair_and_continue',7,'POSITIVE'),
    ('unavailable',8,'NEGATIVE'),
    ('rollback',9,'NEGATIVE')
  ) c(code,n,role);
  INSERT INTO public.lf_test_requirement_bindings(binding_code,subject_type,subject_code,suite_code,status,
    required,min_pass_rate,false_pass_tolerance,independent_review_required,rollback_required,currentness_mode,
    activation_condition,effective_from,created_by_execution_id)
  VALUES ('BIND-LF-REQUIRED-SKILL-V1','VALIDATOR',component,suite,'ACTIVE',true,1,0,false,false,'EXACT_REVISION','{"type":"ALWAYS"}',now(),train);
  suite_revision:=public.lf_test_suite_revision_sha256_v1(suite);
  -- The job prints one terminal line only when all nine named checks pass.
  SELECT jsonb_agg(jsonb_build_object('test_code',c.test_code,'status','PASS',
    'actual_output',jsonb_build_object('passed',true,'subject_code',component,'revision_sha256',revision,
      'contract_sha256',contract_digest,'suite_revision_sha256',suite_revision),
    'evidence_payload',jsonb_build_object('observation_source','EXACT_PG17_CI_JOB_LOG',
      'terminal_marker','D06_REQUIRED_SKILL_PG17_PASS 9/9 fixture_only=true',
      'test_source_blob_sha','817f5ceb5b121b1db9d7954a37ae61fd9c168f2f','sql_fixture_blob_sha','424361bd2a36e78347bc97358849f676c96be10b')
  ) ORDER BY c.test_code) INTO result_rows FROM public.lf_test_suite_cases c WHERE c.suite_code=suite;
  normalized:=public.lf_record_external_ci_suite_evidence_v1(suite,repo,'PASE','PASE',51358129309,158670962440,
    'b1437dcc5af809df306a02a91e4f64e916685e98',result_rows,'GITHUB_ACTIONS:'||repo||':51358129309:158670962440');
  suite_run:=(normalized->>'suite_run_id')::uuid;
  qualification:=private.lf_component_qualify_v1('VALIDATOR',component,revision,ARRAY[suite_run],train);
  IF normalized->>'suite_status' IS DISTINCT FROM 'PASSED' OR NOT EXISTS(
      SELECT 1 FROM public.lf_qualification_receipts q WHERE q.qualification_id=qualification
       AND q.subject_type='VALIDATOR' AND q.subject_code=component AND q.revision_sha256=revision
       AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND q.source_execution_id=train
       AND q.suite_run_ids=ARRAY[suite_run])
     OR (SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]'::jsonb) FROM private.lf_component_activations_v1 a) IS DISTINCT FROM before
  THEN RAISE EXCEPTION 'REQUIRED_SKILL_QUALIFICATION_READBACK_MISMATCH'
    USING HINT='Reconcile the receipt before requesting ACTIVATE.'; END IF;
  RAISE NOTICE 'REQUIRED_SKILL_QUALIFIED qualification_id=% suite_run_id=%',qualification,suite_run;
END $qualification$;
COMMIT;
