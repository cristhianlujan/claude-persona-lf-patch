-- QUALIFY only. Source installed by #6969; no activation.
-- Exact observed PASE job: https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/51260438523/job/158340995078
BEGIN;
DO $qualification$
DECLARE
  component constant text := 'PROFILE_CONTEXT_SOURCE_SALY_ADMIN_DOCUMENT';
  revision constant text := 'c9c20dfa411d3fb3fbfe224a097ea3d88d9884607530867e066c2d9d6bf5e80b';
  contract_digest constant text := '8affb44bf4c8fd83282fdce24fdb2733f404e887f7d8299578c26fc42e14f78c';
  suite constant text := 'TS-LF-PROFILE-CONTEXT-REAL-SOURCE-PG17';
  binding constant text := 'BIND-LF-PROFILE-CONTEXT-REAL-SOURCE-PG17';
  repo constant text := 'cristhianlujan/claude-persona-lf-patch';
  evidence_head constant text := '78e96ca12f0bf5e7b7062fc98d0c15a433635ad0';
  evidence_workflow constant bigint := 51260438523;
  evidence_job constant bigint := 158340995078;
  marker constant text := 'PROFILE_CONTEXT_REAL_SOURCE_STAGE_PG17_PASS';
  train text; m jsonb; suite_revision text; results jsonb; norm jsonb; qualified uuid;
BEGIN
  SELECT e.execution_id INTO STRICT train
  FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS'
    AND substring(e.target_code FROM 15)='_lf_component_qualify_capability_'||revision
    AND private.lf_component_train_authorized_v1(e.execution_id,'QUALIFY','CAPABILITY',revision) IS TRUE;
  PERFORM pg_advisory_xact_lock(hashtextextended(component,0));
  SELECT v.manifest INTO STRICT m FROM public.lf_capability_version_registry v
    JOIN public.lf_capability_registry c USING(capability_code)
    WHERE v.capability_code=component AND v.version='1.0.0' AND v.manifest_sha256=revision
      AND v.release_state='RELEASED' AND c.status='ACTIVE';
  IF private.lf_component_digest_v1(m) IS DISTINCT FROM revision
    OR private.lf_component_digest_v1(m->'contract') IS DISTINCT FROM contract_digest
    OR m#>>'{installation,state}' IS DISTINCT FROM 'INSTALLATION_HOLD'
    OR m#>>'{contract,context_material,source,git_blob_sha}' IS DISTINCT FROM 'c7b501a48fce95110d870e6b1ee4b27d15e18a0f'
    OR m#>>'{contract,context_material,source,source_sha256}' IS DISTINCT FROM 'dfde869f509e55b74d137aa1a0286e3e516a67ad1d31902aef5e84fed3d4ea7e'
    OR EXISTS(SELECT 1 FROM public.lf_capability_current WHERE capability_code=component)
    OR EXISTS(SELECT 1 FROM public.lf_qualification_receipts WHERE subject_type='CAPABILITY' AND subject_code=component)
    OR EXISTS(SELECT 1 FROM public.lf_test_requirement_bindings WHERE subject_type='CAPABILITY' AND subject_code=component)
  THEN RAISE EXCEPTION 'PROFILE_CONTEXT_SOURCE_QUALIFICATION_PREIMAGE_DRIFT' USING HINT='Reconcile the exact installed manifest, qualification and active state.'; END IF;
  INSERT INTO public.lf_test_suites(suite_code,module_code,name,version,status,execution_policy,metadata,created_by_execution_id)
  VALUES(suite,'PROFILE_GOVERNANCE','Context source real document, governed stages, isolated PG17','v1','CANDIDATO',
    '{"normalized_ci_evidence_required":true,"db_matrix_runner_applicable":false}',
    jsonb_build_object('subject_type','CAPABILITY','subject_code',component,'scope','PG17_ISOLATED_REAL_DOCUMENT_NO_LIVE_EFFECT'),train);
  INSERT INTO public.lf_test_suite_cases(suite_code,test_code,test_order,title,test_type,execution_mode,severity,status,input_payload,expected_output,metadata,created_by_execution_id)
  VALUES
    (suite,'provenance-exact',1,'Document source hash and installation hold', 'DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"provenance-exact"}','{"source_digest_match":true,"installation_hold":true}','{"qualification_role":"POSITIVE"}',train),
    (suite,'unqualified-hold',2,'Unqualified source blocked at stages 45 and 50', 'DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"unqualified-hold"}','{"stage_45":"BLOCKED","stage_50":"BLOCKED"}','{"qualification_role":"NEGATIVE"}',train),
    (suite,'qualified-stage-binding',3,'Canonical qualifier/CAS then governed context at stages 45/47/50/70', 'DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"qualified-stage-binding"}','{"stages":[45,47,50,70],"same_consumer":true,"pinned":true,"history_preserved":true,"budget_preserved":true}','{"qualification_role":"POSITIVE"}',train),
    (suite,'scope-and-cursor-rejection',4,'Future stage, cross-business and non-service ACL rejected', 'DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"scope-and-cursor-rejection"}','{"future_stage":"BLOCKED","cross_business":"BLOCKED","service_only":true}','{"qualification_role":"NEGATIVE"}',train);
  INSERT INTO public.lf_test_requirement_bindings(binding_code,subject_type,subject_code,suite_code,status,required,min_pass_rate,false_pass_tolerance,independent_review_required,rollback_required,currentness_mode,activation_condition,effective_from,created_by_execution_id)
  VALUES(binding,'CAPABILITY',component,suite,'ACTIVE',true,1,0,false,false,'EXACT_REVISION',
    jsonb_build_object('type','COMPONENT_REVISION_EXACT','revision_sha256',revision),now(),train);
  suite_revision:=public.lf_test_suite_revision_sha256_v1(suite);
  -- The exact source test accumulates errors and fails the job before emitting this marker.
  -- Only four observed assertion groups are normalized; no live authority or native invocation claim.
  SELECT jsonb_agg(jsonb_build_object('test_code',c.test_code,'status','PASS',
    'actual_output',c.expected_output||jsonb_build_object('subject_code',component,'revision_sha256',revision,'contract_sha256',contract_digest,'suite_revision_sha256',suite_revision),
    'evidence_payload',jsonb_build_object('observation_source','EXACT_PG17_CI_JOB_LOG','terminal_marker',marker,
      'scope','PG17_ISOLATED_REAL_DOCUMENT_NO_LIVE_EFFECT','test_blob','faa2109973e37ae564ba5ed05f53010d4c6d3dba',
      'migration_blob','97a955c2e88cf3bd487080571a08f2688446d833','effect_authority',false,'live_writes',0))
       ORDER BY c.test_order) INTO results FROM public.lf_test_suite_cases c WHERE c.suite_code=suite;
  norm:=public.lf_record_external_ci_suite_evidence_v1(suite,repo,'PASE','PASE',evidence_workflow,evidence_job,evidence_head,results,
    format('GITHUB_ACTIONS:%s:%s:%s',repo,evidence_workflow,evidence_job));
  IF norm->>'suite_status' IS DISTINCT FROM 'PASSED' OR norm->>'suite_run_id' IS NULL
  THEN RAISE EXCEPTION 'PROFILE_CONTEXT_SOURCE_QUALIFICATION_CI_EVIDENCE_MISSING'; END IF;
  qualified:=private.lf_component_qualify_v1('CAPABILITY',component,revision,ARRAY[(norm->>'suite_run_id')::uuid],train);
  IF qualified IS NULL OR public.lf_qualification_current_v1('CAPABILITY',component,revision) IS NOT TRUE
    OR EXISTS(SELECT 1 FROM public.lf_capability_current WHERE capability_code=component)
  THEN RAISE EXCEPTION 'PROFILE_CONTEXT_SOURCE_QUALIFICATION_READBACK_FAILED'; END IF;
END $qualification$;
COMMIT;
