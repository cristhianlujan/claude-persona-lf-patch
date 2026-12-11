-- Qualify the immutable typed interface metadata revision from observed exact-HEAD PG17 CI.
BEGIN;
DO $qualification$
DECLARE
  component constant text := 'SANDBOX_CONSTRUCTION';
  revision constant text := 'a0224bcf6f462bb878d6a654feb10b7948069dfc781d65bc14b826bb5af4b87c';
  predecessor constant text := 'fda62accf79c1a507fd8d8034b1523cb09a453ca38048a7ac6e184f6d5c81c4d';
  contract_digest constant text := 'd1c185d4db2a2bbf639819337b0e9850f688eb5a04de168e48cb725757f3050c';
  suite constant text := 'TS-LF-CAPABILITY-INTERFACE-NEED-V1';
  suite_binding constant text := 'BIND-LF-CAPABILITY-INTERFACE-NEED-V1';
  repository constant text := 'cristhianlujan/claude-persona-lf-patch';
  evidence_head constant text := '3bd25694ea76fa155b5f12c62b46ef16b0a699ba';
  evidence_workflow constant bigint := 48682101652;
  evidence_job constant bigint := 149635357421;
  proof constant jsonb := $proof${"scope":"PG17_ISOLATED_INTERFACE_NEED_ONLY","source_sha":"3bd25694ea76fa155b5f12c62b46ef16b0a699ba","subject_code":"SANDBOX_CONSTRUCTION","revision_sha256":"a0224bcf6f462bb878d6a654feb10b7948069dfc781d65bc14b826bb5af4b87c","contract_sha256":"d1c185d4db2a2bbf639819337b0e9850f688eb5a04de168e48cb725757f3050c","server_version":"17.5","cases":[{"test_code":"qualified-need-material","status":"PASS","observed":{"criteria":6,"current":"CLEAR","historical_pin":"UNCHANGED"}},{"test_code":"data-only-provider-and-isolation","status":"PASS","observed":{"compatible_signatures":2,"non_evaluation":"CLEAR","cross_scope":"UNDETERMINED","tampering":"UNDETERMINED","private_acl":true}}],"effect_authority":false,"live_writes":0}$proof$::jsonb;
  train text; manifest_current jsonb; observed jsonb; normalized jsonb; suite_run uuid; suite_revision text; qualified uuid;
BEGIN
  SELECT e.execution_id INTO STRICT train FROM public.lf_operation_execution e
   WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS'
     AND substring(e.target_code from 15)='_lf_component_qualify_capability_'||revision
     AND private.lf_component_train_authorized_v1(e.execution_id,'QUALIFY','CAPABILITY',revision) IS TRUE;
  PERFORM pg_advisory_xact_lock(hashtextextended(component,0));
  SELECT v.manifest INTO STRICT manifest_current FROM public.lf_capability_version_registry v
    WHERE v.capability_code=component AND v.version='2.2.0' AND v.manifest_sha256=revision AND v.release_state='RELEASED';
  IF private.lf_component_digest_v1(manifest_current) IS DISTINCT FROM revision
    OR private.lf_component_digest_v1(manifest_current->'contract') IS DISTINCT FROM contract_digest
    OR manifest_current#>>'{contract,evaluation_material,contract_sha256}' IS DISTINCT FROM '2bc60418f84c93e151cefd510d237abf361f6583a93ab6a1199fdac85ca5e6cb'
    OR manifest_current#>'{compatibility,interface_discovery}' IS DISTINCT FROM $metadata$[{"interface_code":"EVALUATION_CRITERIA_MATERIAL_V1","contract_sha256":"2bc60418f84c93e151cefd510d237abf361f6583a93ab6a1199fdac85ca5e6cb","purpose_codes":["ASSESS_REQUIREMENTS"],"material_type":"CRITERIA","compatibility":{"schema_code":"LF_EVALUATION_CRITERIA_MATERIAL_V1","schema_sha256":"2bc60418f84c93e151cefd510d237abf361f6583a93ab6a1199fdac85ca5e6cb","payload_member":"criteria"},"material_key":"evaluation_material"}]$metadata$::jsonb
    OR manifest_current#>>'{delivery,pre_reservation,state}' IS DISTINCT FROM 'INSTALLATION_HOLD'
    OR public.lf_qualification_current_v1('CAPABILITY',component,predecessor) IS NOT TRUE
    OR NOT EXISTS (SELECT FROM public.lf_capability_current WHERE capability_code=component AND manifest_sha256=predecessor)
    OR EXISTS (SELECT FROM public.lf_qualification_receipts WHERE subject_type='CAPABILITY' AND subject_code=component AND revision_sha256=revision)
  THEN RAISE EXCEPTION 'INTERFACE_NEED_QUALIFICATION_PREIMAGE_DRIFT'; END IF;

  IF proof->>'scope' IS DISTINCT FROM 'PG17_ISOLATED_INTERFACE_NEED_ONLY'
    OR proof->>'source_sha' IS DISTINCT FROM evidence_head
    OR proof->>'subject_code' IS DISTINCT FROM component
    OR proof->>'revision_sha256' IS DISTINCT FROM revision
    OR proof->>'contract_sha256' IS DISTINCT FROM contract_digest
    OR proof->>'server_version' !~ '^17[.]'
    OR proof->'effect_authority' IS DISTINCT FROM 'false'::jsonb
    OR proof->'live_writes' IS DISTINCT FROM '0'::jsonb
    OR jsonb_array_length(proof->'cases')<>2
  THEN RAISE EXCEPTION 'INTERFACE_NEED_CI_PROOF_MISMATCH'; END IF;

  INSERT INTO public.lf_test_suites(suite_code,module_code,name,version,status,execution_policy,metadata,created_by_execution_id)
  VALUES(suite,'PROFILE_GOVERNANCE','Exact modular discovery by need','v1','CANDIDATO',
    '{"normalized_ci_evidence_required":true,"db_matrix_runner_applicable":false}'::jsonb,
    jsonb_build_object('subject_type','CAPABILITY','subject_code',component,'proof_scope',proof->>'scope'),train);
  INSERT INTO public.lf_test_suite_cases(suite_code,test_code,test_order,title,test_type,execution_mode,severity,status,input_payload,expected_output,metadata,created_by_execution_id)
  VALUES
    (suite,'qualified-need-material',1,'Qualified needs resolve and historical exact pins are stable','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"qualified-need-material"}','{"criteria":6,"current":"CLEAR","historical_pin":"UNCHANGED"}',
      '{"qualification_role":"POSITIVE"}',train),
    (suite,'data-only-provider-and-isolation',2,'Additional interface and non-evaluation material with scope isolation','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',
      '{"scenario":"data-only-provider-and-isolation"}','{"compatible_signatures":2,"non_evaluation":"CLEAR","cross_scope":"UNDETERMINED","tampering":"UNDETERMINED","private_acl":true}',
      '{"qualification_role":"NEGATIVE"}',train);
  INSERT INTO public.lf_test_requirement_bindings(binding_code,subject_type,subject_code,suite_code,status,required,
    min_pass_rate,false_pass_tolerance,independent_review_required,rollback_required,currentness_mode,activation_condition,effective_from,created_by_execution_id)
  VALUES(suite_binding,'CAPABILITY',component,suite,'ACTIVE',true,1,0,false,false,'EXACT_REVISION',
    jsonb_build_object('type','COMPONENT_REVISION_EXACT','revision_sha256',revision),now(),train);
  IF EXISTS (SELECT FROM public.lf_test_suite_cases c WHERE c.suite_code=suite
    AND NOT EXISTS (SELECT FROM jsonb_array_elements(proof->'cases') p(item) WHERE p.item->>'test_code'=c.test_code
      AND p.item->>'status'='PASS' AND p.item->'observed'=c.expected_output))
  THEN RAISE EXCEPTION 'INTERFACE_NEED_OBSERVATION_MISMATCH'; END IF;
  suite_revision:=public.lf_test_suite_revision_sha256_v1(suite);
  SELECT jsonb_agg(jsonb_build_object('test_code',item->>'test_code','status',item->>'status',
    'actual_output',item->'observed'||jsonb_build_object('subject_code',component,'revision_sha256',revision,
      'contract_sha256',contract_digest,'suite_revision_sha256',suite_revision),
    'evidence_payload',jsonb_build_object('evidence_schema','LF_COMPONENT_QUALIFICATION_CASES_V1','server_version',proof->>'server_version',
      'observation_source','EXACT_PG17_CI_JOB_LOG','scope',proof->>'scope','carrier_authorized',false,'live_writes',0))
    ORDER BY item->>'test_code') INTO observed FROM jsonb_array_elements(proof->'cases') p(item);
  normalized:=public.lf_record_external_ci_suite_evidence_v1(suite,repository,'SALY Creative Order PG17 (isolated)',
    'LF capability interface source PG17',evidence_workflow,evidence_job,evidence_head,observed,
    format('GITHUB_ACTIONS:%s:%s:%s',repository,evidence_workflow,evidence_job));
  suite_run:=(normalized->>'suite_run_id')::uuid;
  IF suite_run IS NULL OR normalized->>'suite_status' IS DISTINCT FROM 'PASSED'
    THEN RAISE EXCEPTION 'INTERFACE_NEED_EVIDENCE_NOT_RECORDED'; END IF;
  qualified:=private.lf_component_qualify_v1('CAPABILITY',component,revision,ARRAY[suite_run],train);
  IF NOT EXISTS (SELECT FROM public.lf_qualification_receipts q WHERE q.qualification_id=qualified
    AND q.subject_type='CAPABILITY' AND q.subject_code=component AND q.revision_sha256=revision
    AND q.classification_fingerprint=contract_digest AND q.lifecycle_state_code='QUAL_QUALIFIED')
    OR public.lf_qualification_current_v1('CAPABILITY',component,revision) IS NOT TRUE
    OR public.lf_qualification_current_v1('CAPABILITY',component,predecessor) IS NOT TRUE
    OR NOT EXISTS (SELECT FROM public.lf_capability_current WHERE capability_code=component AND manifest_sha256=predecessor)
  THEN RAISE EXCEPTION 'INTERFACE_NEED_QUALIFICATION_READBACK_FAILED'; END IF;
END $qualification$;
COMMIT;
