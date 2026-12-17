-- Governed registration and exact-revision qualification of SANDBOX_CONSTRUCTION.
-- The source remains isolated and no current pointer is written.
-- Evidence: https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/48422577121/job/148727539167
BEGIN;
DO $qualification$
DECLARE
  component constant text := 'SANDBOX_CONSTRUCTION';
  revision constant text := '5381e856889ff3893bad038e2bd7a46c5e8c6299555a000df4874c84868ad2ae';
  contract_digest constant text := 'b99d8a4fac52baf81e1b6e9ce68e79df3b9c119aa76d58e54f1f06a2ec228cdc';
  suite constant text := 'TS-LF-CAPABILITY-SANDBOX-CONSTRUCTION-V1';
  binding constant text := 'BIND-LF-CAPABILITY-SANDBOX-CONSTRUCTION-V1';
  repo constant text := 'cristhianlujan/claude-persona-lf-patch';
  evidence_head constant text := 'ed38cd7c26acdf57c110c058f0b4942593ce40e1';
  source_root constant text := 'sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/';
  evidence_workflow constant bigint := 48422577121;
  evidence_job constant bigint := 148727539167;
  proof constant jsonb := $proof${"schema_version":"LF_COMPONENT_QUALIFICATION_CASES_V1","subject_code":"SANDBOX_CONSTRUCTION","revision_sha256":"5381e856889ff3893bad038e2bd7a46c5e8c6299555a000df4874c84868ad2ae","contract_sha256":"b99d8a4fac52baf81e1b6e9ce68e79df3b9c119aa76d58e54f1f06a2ec228cdc","server_version":"17.5","cases":[{"test_code":"exact-carrier","status":"PASS","observed":{"decision":"SANDBOX_CANDIDATE_READY","issuer":"DISPATCH_RECEIPT_ISSUED","admission":"CONSUMER_ADMITTED","entry_guard":"ORCHESTRATOR_ENTRY_ACCEPTED","carrier_scope":"PG17_ISOLATED"}},{"test_code":"crossed-manifest","status":"PASS","observed":{"decision":"BLOCK_CURRENTNESS_MISMATCH","ready":false}}]}$proof$::jsonb;
  exact_manifest constant jsonb := $manifest${
  "schema_version": "LF_CAPABILITY_MANIFEST_V1",
  "capability_code": "SANDBOX_CONSTRUCTION",
  "version": "1.0.0",
  "contract": {
    "schema_version": "LF_SANDBOX_CONSTRUCTION_V1",
    "input": {
      "scope": "SANDBOX_ONLY",
      "operation": "EVIDENCE_READBACK",
      "expected_source_sha256": "SHA256"
    },
    "output": {
      "ready": "SANDBOX_CANDIDATE_READY",
      "block": "BLOCK",
      "quality": "QUALITY_PENDING"
    },
    "scope": "SANDBOX_ONLY",
    "authorization": "ORCHESTRATOR_EXECUTION_GUARD_V1"
  },
  "delivery": {
    "mode": "ISOLATED_CANDIDATE",
    "implementation_ref": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/sandbox_construction_candidate.mjs",
    "implementation_sha256": "ced9f3238ee2794b4b67ecd73bdfd1c45ec60b87bb0e1dcf67e0c351744cb013",
    "reference_commit": "80678a4c1e34a00e5f6b009f3dfdf250ea8e63b7",
    "reference_contract": "profiles/systemic_root_cause_repair_lf/contracts/main_contract.md",
    "reference_validator": "profiles/systemic_root_cause_repair_lf/validators/runtime_validate.py",
    "carrier": {
      "provider": "GITHUB_ACTIONS",
      "repository": "cristhianlujan/claude-persona-lf-patch",
      "workflow": ".github/workflows/saly-creative-order-create-pg17.yml",
      "job": "lf-sandbox-construction-contract",
      "scope": "PG17_ISOLATED"
    }
  },
  "installation": {
    "required": false
  },
  "dependencies": {
    "selector": {
      "capability_code": "CAPABILITY_SELECTOR",
      "version": "1.0.0",
      "manifest_sha256": "fd4d6b41303dad446873c9d9d9ad1e3a87461f880f458b68debfcacacb4c1ff3"
    },
    "admission": {
      "capability_code": "CONSUMER_ADMISSION",
      "version": "1.0.0",
      "manifest_sha256": "aac7876af1740b7828bb607eba448f9540ae3998a51fad6d5b21670d2f803135"
    },
    "governance": [
      "ORCHESTRATOR_EXECUTION_GUARD_V1"
    ],
    "packages": [
      "Node.js"
    ]
  },
  "compatibility": {
    "contract_authority": "EXACT_CONTRACT",
    "version_authority": "LF_CAPABILITY_REGISTRY"
  },
  "migration": {
    "mode": "CANDIDATE_ONLY"
  },
  "rollback": {
    "mode": "EXISTING_POINTER_AND_RETIREMENT_GOVERNANCE"
  },
  "usage": {
    "effect": "SANDBOX_ONLY",
    "operation": "EVIDENCE_READBACK",
    "coverage": "PG17_ISOLATED",
    "validator_ref": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/governed_candidate_test.mjs"
  },
  "currentness": {
    "basis": "EXACT_REGISTERED_VERSION_AND_SOURCE"
  }
}$manifest$::jsonb;
  train text;
  manifest_readback text;
  result_rows jsonb;
  suite_run uuid;
  suite_revision text;
  normalized jsonb;
  qualification uuid;
BEGIN
  SELECT execution_id INTO STRICT train
    FROM public.lf_operation_execution
   WHERE operation_code='ACTUALIZACION_DB_LF' AND status='IN_PROGRESS'
     AND substring(target_code from 15)='_lf_component_qualify_capability_'||revision
     AND private.lf_component_train_authorized_v1(execution_id,'QUALIFY','CAPABILITY',revision) IS TRUE;

  IF proof->>'subject_code' IS DISTINCT FROM component
     OR proof->>'revision_sha256' IS DISTINCT FROM revision
     OR proof->>'contract_sha256' IS DISTINCT FROM contract_digest
     OR private.lf_component_digest_v1(exact_manifest) IS DISTINCT FROM revision
     OR private.lf_component_digest_v1(exact_manifest->'contract') IS DISTINCT FROM contract_digest
     OR exact_manifest#>>'{delivery,carrier,scope}' IS DISTINCT FROM 'PG17_ISOLATED' THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_SOURCE_DRIFT';
  END IF;

  IF EXISTS (SELECT 1 FROM public.lf_capability_registry WHERE capability_code=component)
     OR NOT EXISTS (
       SELECT 1 FROM public.lf_capability_current c
       WHERE c.capability_code=exact_manifest#>>'{dependencies,selector,capability_code}'
         AND c.version=exact_manifest#>>'{dependencies,selector,version}'
         AND c.manifest_sha256=exact_manifest#>>'{dependencies,selector,manifest_sha256}'
     ) OR NOT EXISTS (
       SELECT 1 FROM public.lf_capability_current c
       WHERE c.capability_code=exact_manifest#>>'{dependencies,admission,capability_code}'
         AND c.version=exact_manifest#>>'{dependencies,admission,version}'
         AND c.manifest_sha256=exact_manifest#>>'{dependencies,admission,manifest_sha256}'
     ) THEN
    RAISE EXCEPTION 'LF_COMPONENT_CAPABILITY_REGISTRY_PREIMAGE_DRIFT';
  END IF;

  INSERT INTO public.lf_capability_registry(
    capability_code,capability_name,capability_kind,owner_scope,status,description,
    created_by_execution_id,updated_by_execution_id,entry_guard_required,entry_guard_code
  ) VALUES (
    component,'Sandbox Construction','TRANSVERSAL','SUPER_ADMIN','ACTIVE',
    'Exact-revision sandbox evidence construction with governed admission and dispatch.',
    train,train,true,'ORCHESTRATOR_EXECUTION_GUARD_V1'
  );
  INSERT INTO public.lf_capability_version_registry(
    capability_code,version,version_major,version_minor,version_patch,release_state,
    manifest,manifest_sha256,source_ref,docs_ref,validator_ref,created_by_execution_id
  ) VALUES (
    component,'1.0.0',1,0,0,'RELEASED',exact_manifest,revision,
    'github://'||repo||'@'||evidence_head||'/'||source_root||'sandbox_construction_candidate.mjs',
    'github://'||repo||'@'||evidence_head||'/'||source_root||'README.md',
    'github://'||repo||'@'||evidence_head||'/'||source_root||'governed_issuer_pg17.mjs',train
  ) RETURNING manifest_sha256 INTO manifest_readback;
  IF manifest_readback IS DISTINCT FROM revision THEN
    RAISE EXCEPTION 'LF_COMPONENT_CAPABILITY_MANIFEST_MISMATCH';
  END IF;

  INSERT INTO public.lf_test_suites(suite_code,module_code,name,version,status,execution_policy,metadata,created_by_execution_id)
  VALUES (suite,'PROFILE_GOVERNANCE','Exact sandbox carrier and crossed manifest','v1','CANDIDATO',
    '{"normalized_ci_evidence_required":true,"db_matrix_runner_applicable":false}'::jsonb,
    jsonb_build_object('subject_type','CAPABILITY','subject_code',component,'proof_schema',proof->>'schema_version'),train);
  INSERT INTO public.lf_test_suite_cases(suite_code,test_code,test_order,title,test_type,execution_mode,severity,status,
    input_payload,expected_output,metadata,created_by_execution_id)
  VALUES
    (suite,'exact-carrier',1,'Exact hosted carrier admits and invokes the sandbox',
     'DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO','{"scenario":"exact_manifest"}'::jsonb,
     $case${"decision":"SANDBOX_CANDIDATE_READY","issuer":"DISPATCH_RECEIPT_ISSUED","admission":"CONSUMER_ADMITTED","entry_guard":"ORCHESTRATOR_ENTRY_ACCEPTED","carrier_scope":"PG17_ISOLATED"}$case$::jsonb,
     '{"qualification_role":"POSITIVE"}'::jsonb,train),
    (suite,'crossed-manifest',2,'A crossed manifest is rejected by the executor binding',
     'DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO','{"scenario":"crossed_manifest"}'::jsonb,
     $case${"decision":"BLOCK_CURRENTNESS_MISMATCH","ready":false}$case$::jsonb,
     '{"qualification_role":"NEGATIVE"}'::jsonb,train);
  INSERT INTO public.lf_test_requirement_bindings(binding_code,subject_type,subject_code,suite_code,status,
    required,min_pass_rate,false_pass_tolerance,independent_review_required,rollback_required,currentness_mode,
    activation_condition,effective_from,created_by_execution_id)
  VALUES (binding,'CAPABILITY',component,suite,'ACTIVE',true,1,0,false,false,'EXACT_REVISION','{"type":"ALWAYS"}',now(),train);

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
      'observation_source','EXACT_PG17_CI_JOB_LOG','carrier_scope','PG17_ISOLATED',
      'carrier_receipt_sha256','4f65d3825dc09b5cb5a348df7654ecb01f78603c3dc8bffcfbb3ea32ee751f68',
      'artifact_archive_sha256','1fe45e753bde3a4b7c72db1c52294b7c3b06cd6de84bd43e22726a4d6c1d0f98')
  ) ORDER BY p.case_result->>'test_code') INTO result_rows
  FROM jsonb_array_elements(proof->'cases') p(case_result);

  normalized := public.lf_record_external_ci_suite_evidence_v1(suite,repo,'SALY Creative Order PG17 (isolated)',
    'LF sandbox construction exact contracts',evidence_workflow,evidence_job,evidence_head,result_rows,
    format('GITHUB_ACTIONS:%s:%s:%s',repo,evidence_workflow,evidence_job));
  suite_run := (normalized->>'suite_run_id')::uuid;
  IF suite_run IS NULL OR normalized->>'suite_status' IS DISTINCT FROM 'PASSED' THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_EVIDENCE_NOT_RECORDED';
  END IF;
  qualification := private.lf_component_qualify_v1('CAPABILITY',component,revision,ARRAY[suite_run],train);
  IF NOT EXISTS (
    SELECT 1 FROM public.lf_qualification_receipts q
    WHERE q.qualification_id=qualification AND q.lifecycle_state_code='QUAL_QUALIFIED'
      AND q.subject_type='CAPABILITY' AND q.subject_code=component AND q.revision_sha256=revision
  ) OR EXISTS (SELECT 1 FROM public.lf_capability_current c WHERE c.capability_code=component) THEN
    RAISE EXCEPTION 'LF_COMPONENT_CAPABILITY_QUALIFICATION_READBACK_INVALID';
  END IF;
END $qualification$;
COMMIT;
