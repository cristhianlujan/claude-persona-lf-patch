-- Qualify only the installed V2 descriptor offer. No CURRENT or effect authority.
-- #5726 verified publication edff69b1b8c83fce4af31d22c3b9b0c190cf37c2; exact job 149468483357.
BEGIN;
DO $qualification$
DECLARE
  component constant text := 'SANDBOX_CONSTRUCTION';
  revision constant text := 'c6c4a478991e064830dc0a80166b42b53c59cbb7dce92115a50808c45749d426';
  previous_revision constant text := '5381e856889ff3893bad038e2bd7a46c5e8c6299555a000df4874c84868ad2ae';
  contract_digest constant text := '292394ef23f8c954d7e9662bf80790696ceacd90a9791d06276a97c36784fe7e';
  previous_fingerprint constant text := 'd6d05f9dbb141cd4856b703c627531cb75d3c1240738a97d69ac0ebb602d4e39';
  suite constant text := 'TS-LF-CAPABILITY-SANDBOX-DESCRIPTOR-V2';
  binding constant text := 'BIND-LF-CAPABILITY-SANDBOX-DESCRIPTOR-V2';
  repo constant text := 'cristhianlujan/claude-persona-lf-patch';
  evidence_head constant text := '8b9b44613950291c95583827f0f6a74c6aa8a881';
  evidence_workflow constant bigint := 48634898823;
  evidence_job constant bigint := 149468483357;
  proof constant jsonb := $proof${"scope":"PG17_ISOLATED_DESCRIPTOR_ADMISSION_ONLY","source_sha":"8b9b44613950291c95583827f0f6a74c6aa8a881","subject_code":"SANDBOX_CONSTRUCTION","revision_sha256":"c6c4a478991e064830dc0a80166b42b53c59cbb7dce92115a50808c45749d426","contract_sha256":"292394ef23f8c954d7e9662bf80790696ceacd90a9791d06276a97c36784fe7e","server_version":"17.5","cases":[{"test_code":"exact-descriptor-interface","status":"PASS","observed":{"discovery":"PRESENT","scope":"OPERATION/CREACION_PERFIL_LF","issuer":"DISPATCH_RECEIPT_ISSUED","entry_guard":"ORCHESTRATOR_ENTRY_ACCEPTED","pinned":"PRESENT","descriptor":"DECLARED","declared_operations":13,"execute_availability":"UNAVAILABLE_PENDING_AUTHENTICATED_EFFECT_AUTHORITY","effect_authority":false}},{"test_code":"crossed-descriptor-interface","status":"PASS","observed":{"crossed_manifest":"BLOCK_CURRENTNESS_MISMATCH","other_scope":"INTERFACE_EVIDENCE_MISSING","wrong_contract":"INTERFACE_EVIDENCE_MISSING","deferred_interface":"INTERFACE_EVIDENCE_MISSING","crossed_context":"UNDETERMINED","reservations":0,"writes":0}},{"test_code":"descriptor-consumer-admitted","status":"PASS","observed":{"admission":"CONSUMER_ADMITTED","scope":"OPERATION/CREACION_PERFIL_LF","descriptor":"DECLARED","receiver_and_currentness":"ISOLATED_FIXTURES","effect_authority":false}},{"test_code":"descriptor-admission-rejected","status":"PASS","observed":{"crossed_revision":"CAPABILITY_VERSION_STALE_OR_INCOMPATIBLE","missing_receiver":"RECEIVER_PASS_RECEIPT_REQUIRED","stale_currentness":"CURRENTNESS_NOT_CURRENT","reservations":0,"writes":0}}],"qualification":false,"carrier_authorized":false,"live_writes":0}$proof$::jsonb;
  train text; v_manifest jsonb; result_rows jsonb; suite_run uuid; suite_revision text; normalized jsonb; qualification uuid; affected integer;
BEGIN
  SELECT execution_id INTO STRICT train FROM public.lf_operation_execution
   WHERE operation_code='ACTUALIZACION_DB_LF' AND status='IN_PROGRESS'
     AND substring(target_code from 15)='_lf_component_qualify_capability_'||revision
     AND private.lf_component_train_authorized_v1(execution_id,'QUALIFY','CAPABILITY',revision) IS TRUE;
  PERFORM pg_advisory_xact_lock(hashtextextended(component,0));
  SELECT v.manifest INTO STRICT v_manifest FROM public.lf_capability_version_registry v
   WHERE v.capability_code=component AND v.manifest_sha256=revision AND v.version='2.0.0' AND v.release_state='RELEASED';
  IF private.lf_component_digest_v1(v_manifest) IS DISTINCT FROM revision
     OR private.lf_component_digest_v1(v_manifest->'contract') IS DISTINCT FROM contract_digest
     OR jsonb_array_length(v_manifest#>'{compatibility,provided_interfaces}') IS DISTINCT FROM 1
     OR v_manifest#>>'{compatibility,provided_interfaces,0,interface_code}' IS DISTINCT FROM 'SANDBOX_OPERATION_DESCRIPTOR_V1'
     OR v_manifest#>>'{delivery,pre_reservation,state}' IS DISTINCT FROM 'INSTALLATION_HOLD'
     OR proof->>'scope' IS DISTINCT FROM 'PG17_ISOLATED_DESCRIPTOR_ADMISSION_ONLY'
     OR proof->>'source_sha' IS DISTINCT FROM evidence_head OR proof->>'subject_code' IS DISTINCT FROM component
     OR proof->>'revision_sha256' IS DISTINCT FROM revision OR proof->>'contract_sha256' IS DISTINCT FROM contract_digest
     OR proof->'carrier_authorized' IS DISTINCT FROM 'false'::jsonb OR proof->'qualification' IS DISTINCT FROM 'false'::jsonb
     OR proof->'live_writes' IS DISTINCT FROM '0'::jsonb
     OR NOT EXISTS (SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.lf_sandbox_construction_apply_v2(text,uuid,jsonb,jsonb,text,bigint,text)') AND strpos(prosrc,'SANDBOX_PRE_RESERVATION_AUTHORITY_NOT_CONNECTED')>0)
  THEN RAISE EXCEPTION 'LF_SANDBOX_DESCRIPTOR_QUALIFICATION_SCOPE_DRIFT'; END IF;
  IF EXISTS (SELECT 1 FROM public.lf_capability_current WHERE capability_code=component)
     OR EXISTS (SELECT 1 FROM public.lf_capability_binding WHERE capability_code=component)
     OR EXISTS (SELECT 1 FROM public.lf_operation_contracts WHERE status='ACTIVE_ENFORCEMENT' AND allowed ? 'sandbox_construction')
     OR EXISTS (SELECT 1 FROM public.lf_qualification_receipts q WHERE q.subject_type='CAPABILITY' AND q.subject_code=component AND q.revision_sha256=revision)
     OR EXISTS (SELECT 1 FROM public.lf_test_suites s WHERE s.suite_code=suite)
     OR public.lf_required_test_suite_fingerprint_v1('CAPABILITY',component,previous_revision) IS DISTINCT FROM previous_fingerprint
     OR public.lf_qualification_current_v1('CAPABILITY',component,previous_revision) IS NOT TRUE
     OR NOT EXISTS(SELECT 1 FROM public.lf_qualification_receipts q WHERE q.qualification_id='26555a49-4276-4543-a77c-7b66f7bdb6ac' AND q.revision_sha256=previous_revision AND q.suite_set_fingerprint=previous_fingerprint AND q.invalidated_at IS NULL)
  THEN RAISE EXCEPTION 'LF_SANDBOX_DESCRIPTOR_QUALIFICATION_PREIMAGE_DRIFT'; END IF;
  IF EXISTS (SELECT 1 FROM (VALUES
     ('ASSET_RETIREMENT_GOVERNANCE','1.0.0','5ae32390ee2743f74cf00b0fd4fdbfcea17162f637024e2856bdc6fd261fa9e6'),
     ('CAPABILITY_VERSION_COMPATIBILITY','1.0.0','f2894a7f433ccd1c92f6f1bd4783c3e27b7f9b94ab28b4ab08b6732c92259bf1'),
     ('CONSUMER_ADMISSION','1.0.0','aac7876af1740b7828bb607eba448f9540ae3998a51fad6d5b21670d2f803135'),
     ('CURRENTNESS_AUTHORITY','1.0.0','9f715dc226fd55a60c4002fa1960f848c4bf39e80b8863792eeef451073fce09')
  ) d(code,version,sha) WHERE NOT EXISTS (SELECT 1 FROM public.lf_capability_current c WHERE c.capability_code=d.code AND c.version=d.version AND c.manifest_sha256=d.sha))
  THEN RAISE EXCEPTION 'LF_SANDBOX_DESCRIPTOR_ADMISSION_DEPENDENCY_DRIFT'; END IF;
  -- The V1 suite, cases, receipts and evidence stay unchanged. Only scope its
  -- existing obligation to the immutable V1 revision for which it was authored.
  UPDATE public.lf_test_requirement_bindings b SET activation_condition=jsonb_build_object('type','COMPONENT_REVISION_EXACT','revision_sha256',previous_revision),
    updated_by_execution_id=train,updated_at=clock_timestamp()
    WHERE b.binding_code='BIND-LF-CAPABILITY-SANDBOX-CONSTRUCTION-V1' AND b.subject_type='CAPABILITY' AND b.subject_code=component
      AND b.suite_code='TS-LF-CAPABILITY-SANDBOX-CONSTRUCTION-V1' AND b.status='ACTIVE' AND b.required
      AND b.currentness_mode='EXACT_REVISION' AND b.activation_condition='{"type":"ALWAYS"}'::jsonb
      AND b.min_pass_rate=1 AND b.false_pass_tolerance=0 AND b.independent_review_required IS FALSE AND b.rollback_required IS FALSE;
  GET DIAGNOSTICS affected=ROW_COUNT;
  IF affected<>1 THEN RAISE EXCEPTION 'LF_SANDBOX_V1_BINDING_SCOPE_DRIFT'; END IF;
  INSERT INTO public.lf_test_suites(suite_code,module_code,name,version,status,execution_policy,metadata,created_by_execution_id)
  VALUES (suite,'PROFILE_GOVERNANCE','Exact V2 sandbox read-only descriptor and admission','v2','CANDIDATO',
    '{"normalized_ci_evidence_required":true,"db_matrix_runner_applicable":false}'::jsonb,
    jsonb_build_object('subject_type','CAPABILITY','subject_code',component,'proof_scope',proof->>'scope','claim_ceiling','DESCRIPTOR_ONLY_NO_AUTHENTICATED_EFFECT_AUTHORITY'),train);
  INSERT INTO public.lf_test_suite_cases(suite_code,test_code,test_order,title,test_type,execution_mode,severity,status,input_payload,expected_output,metadata,created_by_execution_id)
  VALUES
    (suite,'exact-descriptor-interface',1,'Exact descriptor discovery, dispatch, pin and readback','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',jsonb_build_object('scenario','exact-descriptor-interface'),$case${"discovery":"PRESENT","scope":"OPERATION/CREACION_PERFIL_LF","issuer":"DISPATCH_RECEIPT_ISSUED","entry_guard":"ORCHESTRATOR_ENTRY_ACCEPTED","pinned":"PRESENT","descriptor":"DECLARED","declared_operations":13,"execute_availability":"UNAVAILABLE_PENDING_AUTHENTICATED_EFFECT_AUTHORITY","effect_authority":false}$case$::jsonb,jsonb_build_object('qualification_role','POSITIVE'),train),
    (suite,'crossed-descriptor-interface',2,'Crossed descriptor contract or scope is denied','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',jsonb_build_object('scenario','crossed-descriptor-interface'),$case${"crossed_manifest":"BLOCK_CURRENTNESS_MISMATCH","other_scope":"INTERFACE_EVIDENCE_MISSING","wrong_contract":"INTERFACE_EVIDENCE_MISSING","deferred_interface":"INTERFACE_EVIDENCE_MISSING","crossed_context":"UNDETERMINED","reservations":0,"writes":0}$case$::jsonb,jsonb_build_object('qualification_role','NEGATIVE'),train),
    (suite,'descriptor-consumer-admitted',3,'Exact read-only descriptor admitted with isolated currentness and receiver','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',jsonb_build_object('scenario','descriptor-consumer-admitted'),$case${"admission":"CONSUMER_ADMITTED","scope":"OPERATION/CREACION_PERFIL_LF","descriptor":"DECLARED","receiver_and_currentness":"ISOLATED_FIXTURES","effect_authority":false}$case$::jsonb,jsonb_build_object('qualification_role','POSITIVE'),train),
    (suite,'descriptor-admission-rejected',4,'Stale revision or missing receiver rejected before effects','DETERMINISTIC','AUTOMATED','CRITICAL','CANDIDATO',jsonb_build_object('scenario','descriptor-admission-rejected'),$case${"crossed_revision":"CAPABILITY_VERSION_STALE_OR_INCOMPATIBLE","missing_receiver":"RECEIVER_PASS_RECEIPT_REQUIRED","stale_currentness":"CURRENTNESS_NOT_CURRENT","reservations":0,"writes":0}$case$::jsonb,jsonb_build_object('qualification_role','NEGATIVE'),train);
  INSERT INTO public.lf_test_requirement_bindings(binding_code,subject_type,subject_code,suite_code,status,required,min_pass_rate,false_pass_tolerance,independent_review_required,rollback_required,currentness_mode,activation_condition,effective_from,created_by_execution_id)
  VALUES (binding,'CAPABILITY',component,suite,'ACTIVE',true,1,0,false,false,'EXACT_REVISION',jsonb_build_object('type','COMPONENT_REVISION_EXACT','revision_sha256',revision),now(),train);
  IF jsonb_array_length(proof->'cases')<>4 OR EXISTS (SELECT 1 FROM public.lf_test_suite_cases c WHERE c.suite_code=suite
      AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(proof->'cases') p(case_result) WHERE p.case_result->>'test_code'=c.test_code
        AND p.case_result->>'status'='PASS' AND p.case_result->'observed'=c.expected_output))
  THEN RAISE EXCEPTION 'LF_SANDBOX_DESCRIPTOR_OBSERVATION_MISMATCH'; END IF;
  suite_revision := public.lf_test_suite_revision_sha256_v1(suite);
  SELECT jsonb_agg(jsonb_build_object('test_code',p.case_result->>'test_code','status',p.case_result->>'status',
    'actual_output',p.case_result->'observed'||jsonb_build_object('subject_code',component,'revision_sha256',revision,'contract_sha256',contract_digest,'suite_revision_sha256',suite_revision),
    'evidence_payload',jsonb_build_object('evidence_schema','LF_COMPONENT_QUALIFICATION_CASES_V1','server_version',proof->>'server_version',
      'observation_source','EXACT_PG17_CI_JOB_LOG','scope',proof->>'scope','currentness_and_receiver','ISOLATED_FIXTURES','carrier_authorized',false,'live_writes',0))
    ORDER BY p.case_result->>'test_code') INTO result_rows FROM jsonb_array_elements(proof->'cases') p(case_result);
  normalized:=public.lf_record_external_ci_suite_evidence_v1(suite,repo,'SALY Creative Order PG17 (isolated)','LF sandbox descriptor admission PG17',evidence_workflow,evidence_job,evidence_head,result_rows,
    format('GITHUB_ACTIONS:%s:%s:%s',repo,evidence_workflow,evidence_job));
  suite_run:=(normalized->>'suite_run_id')::uuid;
  IF suite_run IS NULL OR normalized->>'suite_status' IS DISTINCT FROM 'PASSED' THEN RAISE EXCEPTION 'LF_SANDBOX_DESCRIPTOR_EVIDENCE_NOT_RECORDED'; END IF;
  qualification:=private.lf_component_qualify_v1('CAPABILITY',component,revision,ARRAY[suite_run],train);
  IF NOT EXISTS(SELECT 1 FROM public.lf_qualification_receipts q WHERE q.qualification_id=qualification AND q.revision_sha256=revision AND q.subject_type='CAPABILITY' AND q.subject_code=component AND q.lifecycle_state_code='QUAL_QUALIFIED')
     OR public.lf_qualification_current_v1('CAPABILITY',component,revision) IS NOT TRUE
     OR public.lf_qualification_current_v1('CAPABILITY',component,previous_revision) IS NOT TRUE
     OR public.lf_required_test_suite_fingerprint_v1('CAPABILITY',component,previous_revision) IS DISTINCT FROM previous_fingerprint
     OR EXISTS(SELECT 1 FROM public.lf_capability_current WHERE capability_code=component)
  THEN RAISE EXCEPTION 'LF_SANDBOX_DESCRIPTOR_QUALIFICATION_READBACK_INVALID'; END IF;
END $qualification$;
COMMIT;
