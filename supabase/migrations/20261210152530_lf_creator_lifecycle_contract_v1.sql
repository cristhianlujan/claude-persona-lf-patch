-- Declare Creator E1 and E4 on the existing contract. The ledger keeps occurrence authority.
BEGIN;
DO $publish$
DECLARE
  op constant text := 'CREACION_PERFIL_LF';
  code constant text := 'CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.1';
  prior_revision constant text := 'b94a8999ae1dd14bfc5016eadd60eccb6987ca6003c0569510d47466a278e3db';
  fingerprint constant text := 'ea6de23129000bcb2df9172dffb6cac51f1c6fd2c7d06326edabf0392a3008e9';
  suite constant text := 'TS-PROFILE-OP-CREATE-V1';
  suite_revision constant text := '6afe78d11d4467917f463076620adf96ebefbb7e9d42ba8953de4203d82881cc';
  producer constant regprocedure := 'public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)'::regprocedure;
  producer_sha constant text := 'ea7d4b4d43759519b9f18b8a9c0904ad158983b2d6e960f918d7c70f8490eb98';
  event_sha constant text := '9b7d7e8799a0975ee90a04ccf0de27da92a12c18de551c71992cd519cdbcb0c9';
  step_sha constant text := '35e9be0940a422dfad9a44913e6c5ecdcea551142eb128531f67ca13fffd5187';
  sandbox_step_sha constant text := 'debba5974dc88097ea31a73c6dbbb6873c358e8337ae76aadf482177dc22f355';
  step_event_sha constant text := '8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde';
  sandbox_recorder constant regprocedure := 'public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure;
  sandbox_recorder_sha constant text := '8ebc78da7ab17860333df56ac1754d9e89ef1defb6d95aac68fbb33e8e3719df';
  sandbox_core constant regprocedure := 'public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure;
  sandbox_core_sha constant text := 'bf3b991dcf0eede3a38d9edf2d0a9820bb51c33cd727bd28ce5f81e93fd10d6a';
  lifecycle_policy_sha constant text := '2adb62f8b47a599fd6a6ce2ed1f7b545678b15b0283a07dccdc235bea37e3c00';
  consumption_policy_sha constant text := 'a6bd42d3f6d94c4ae9c16bf1792d26fe85300d038382906f81cca079e77aa22f';
  pin_reader constant regprocedure := 'public.lf_creator_pinned_context_v1(text)'::regprocedure;
  pin_anchor constant text := 'h.structure_sha256 IS DISTINCT FROM m->>''structure_sha256''';
  excluded constant text[] := ARRAY['contract_sha','created_at','updated_at','created_by_execution_id','updated_by_execution_id'];
  train public.lf_operation_execution%ROWTYPE;
  contract public.lf_operation_contracts%ROWTYPE;
  before_material jsonb;
  after_material jsonb;
  before_pins jsonb;
  after_pins jsonb;
  old_steps jsonb;
  expected_payload jsonb;
  allowed_next jsonb;
  contract_digest text;
  body text;
  qualification_execution text;
  next_revision text;
  sandbox_proof_execution text;
  result jsonb;
  v_qid uuid;
  v_sid uuid;
  context jsonb;
  affected integer;
BEGIN
  SELECT e.* INTO STRICT train FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
    AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
    AND e.target_code~'^[0-9]{14}_lf_creator_lifecycle_contract_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
    AND e.manifest->>'head_sha' ~ '^[0-9a-f]{40}$';
  IF public.lf_router_downstream_authority_validate_v1(train.execution_id)->>'code'
      IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
    RAISE EXCEPTION 'CREATOR_E1_TRAIN_AUTHORITY_REQUIRED';
  END IF;

  old_steps := private.lf_step_contract_set_v1(op);
  IF old_steps->>'sandbox' IS DISTINCT FROM sandbox_step_sha
     OR private.lf_step_stage_v1(op,'sandbox') IS DISTINCT FROM 'E4'
     OR NOT EXISTS (SELECT FROM private.lf_lifecycle_stages_v1 WHERE stage='E4' AND effect_stage IS FALSE)
     OR encode(extensions.digest(convert_to(pg_get_functiondef(sandbox_recorder),'UTF8'),'sha256'),'hex')
          IS DISTINCT FROM sandbox_recorder_sha
     OR encode(extensions.digest(convert_to(pg_get_functiondef(sandbox_core),'UTF8'),'sha256'),'hex')
          IS DISTINCT FROM sandbox_core_sha
     OR NOT EXISTS (
       SELECT FROM private.lf_event_type_contracts_v2 v WHERE v.event_type='STEP_EVIDENCE'
         AND v.active AND v.contract_version=1 AND v.contract_sha256=step_event_sha)
     OR NOT EXISTS (
       SELECT FROM private.lf_harness_event_map_v1 m WHERE m.harness_event='PRODUCE' AND m.event_code='STEP_EVIDENCE') THEN
    RAISE EXCEPTION 'CREATOR_E4_DECLARATION_EVIDENCE_DRIFT';
  END IF;
  -- Recheck the observed case material required by the existing phase 4 recorder.
  SELECT s.execution_id INTO sandbox_proof_execution
  FROM public.lf_operation_execution_steps s JOIN public.lf_operation_execution e USING (execution_id)
  CROSS JOIN LATERAL (
    SELECT s.evidence_payload->'snapshot_source' AS snapshot,
      s.evidence_payload->'evals_are_executable_with_expected_result' AS proof
  ) material
  CROSS JOIN LATERAL (
    SELECT count(*) AS total, count(DISTINCT item->>'id') AS distinct_ids, count(*) FILTER (WHERE
      nullif(btrim(item->>'run_ref'),'') IS NOT NULL
      AND item->>'observed_status'=item->>'expected_status'
      AND item->>'raw_sha256'=encode(extensions.digest(convert_to((item->'raw_output')::text,'UTF8'),'sha256'),'hex')
    ) AS verified
    FROM jsonb_array_elements(CASE WHEN jsonb_typeof(material.proof->'case_results')='array'
      THEN material.proof->'case_results' ELSE '[]'::jsonb END) AS c(item)
  ) cases
  WHERE e.operation_code=op AND e.target_type='PERFIL' AND s.step_id='evals_depth_validation'
    AND s.status='STEP_CLEAN_PASS' AND s.evidence_payload->>'recorded_by_rpc'='lf_record_creacion_perfil_step_v1'
    AND material.snapshot->>'schema_version'='LF_CREATOR_STEP_SOURCE_V1'
    AND material.snapshot->>'execution_id'=s.execution_id
    AND material.snapshot->>'candidate_tree' ~ '^[0-9a-f]{40}$'
    AND material.proof->>'candidate_revision'=material.snapshot->>'candidate_tree'
    AND cases.total>0 AND cases.total=cases.distinct_ids AND cases.total=cases.verified
  ORDER BY s.execution_id LIMIT 1;
  IF sandbox_proof_execution IS NULL THEN RAISE EXCEPTION 'CREATOR_E4_OBSERVED_CASE_EVIDENCE_REQUIRED'; END IF;

  before_material := public.lf_creator_current_revision_material_v1();
  IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM prior_revision
     OR before_material->>'revision_sha256' IS DISTINCT FROM prior_revision
     OR old_steps->>'init_execution' IS DISTINCT FROM step_sha
     OR private.lf_step_stage_v1(op,'init_execution') IS DISTINCT FROM 'E1'
     OR public.lf_qualification_current_v1('OPERATION',op,prior_revision) IS NOT TRUE
     OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM fingerprint
     OR public.lf_test_suite_revision_sha256_v1(suite) IS DISTINCT FROM suite_revision THEN
    RAISE EXCEPTION 'CREATOR_E1_REVISION_PREIMAGE_DRIFT';
  END IF;
  IF encode(extensions.digest(convert_to(pg_get_functiondef(producer),'UTF8'),'sha256'),'hex')
      IS DISTINCT FROM producer_sha
     OR NOT EXISTS (
       SELECT FROM public.lf_operation_execution_steps s JOIN public.lf_operation_execution e USING (execution_id)
       WHERE e.operation_code=op AND e.target_type='PERFIL' AND s.step_id='init_execution'
         AND s.status='STEP_CLEAN_PASS' AND s.evidence_payload->>'recorded_by_rpc'='lf_profile_creation_begin_v1'
         AND s.evidence_payload->'execution_row_created'='true'::jsonb
         AND s.evidence_ref='supabase://public/lf_operation_execution/'||e.execution_id)
     OR NOT EXISTS (
       SELECT FROM private.lf_event_type_contracts_v2 v WHERE v.event_type='EXECUTION_REGISTERED'
         AND v.active AND v.contract_version=1 AND v.contract_sha256=event_sha)
     OR NOT EXISTS (
       SELECT FROM private.lf_harness_event_map_v1 m WHERE m.harness_event='ADMIT' AND m.event_code='EXECUTION_REGISTERED')
     OR (SELECT count(*) FROM public.v_lf_operation_policy_snapshot s
         WHERE s.operation_code=op AND s.required AND s.policy_payload->>'scope'='TRANSVERSAL_LF_GOVERNANCE'
           AND (s.policy_code,s.policy_sha) IN (('POL-LF-OPERATION-LIFECYCLE',lifecycle_policy_sha),
             ('POL-LF-POLICY-CONSUMPTION',consumption_policy_sha)))<>2 THEN
    RAISE EXCEPTION 'CREATOR_E1_DECLARATION_EVIDENCE_DRIFT';
  END IF;

  SELECT * INTO STRICT contract FROM public.lf_operation_contracts c
  WHERE c.operation_code=op AND c.contract_code=code AND c.status='ACTIVE_ENFORCEMENT'
    AND c.contract_sha='supabase-contract-readback-20260601-profile-general-depth-v01'
  FOR UPDATE;
  IF jsonb_typeof(contract.allowed) IS DISTINCT FROM 'object' OR EXISTS (
       SELECT FROM public.lf_operation_contracts c WHERE c.operation_code=op
        AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO') AND c.allowed ? 'lifecycle') THEN
    RAISE EXCEPTION 'CREATOR_E1_LIFECYCLE_CONTRACT_NOT_UNIQUE';
  END IF;
  SELECT coalesce(jsonb_object_agg(p.execution_id, public.lf_creator_pinned_context_v1(p.execution_id)),'{}'::jsonb)
    INTO before_pins FROM public.lf_creator_execution_revision_pin_v1 p;
  body := pg_get_functiondef(pin_reader);
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=pin_reader) IS DISTINCT FROM 'e4dc63daee60399a7b1f23aec7b14b6c'
     OR (length(body)-length(replace(body,pin_anchor,'')))/length(pin_anchor)<>1 THEN
    RAISE EXCEPTION 'CREATOR_E1_PIN_READER_PREIMAGE_DRIFT';
  END IF;

  allowed_next := contract.allowed || jsonb_build_object('lifecycle',jsonb_build_object(
    'version',1,'domain','plataforma',
    'policy_refs',jsonb_build_array(
      jsonb_build_object('code','POL-LF-OPERATION-LIFECYCLE','sha256',lifecycle_policy_sha),
      jsonb_build_object('code','POL-LF-POLICY-CONSUMPTION','sha256',consumption_policy_sha)),
    'events', jsonb_build_array(
      jsonb_build_object('step_id','init_execution','event_code','EXECUTION_REGISTERED','event_contract_sha256',event_sha,
        'step_contract_sha256',step_sha,'harness_action','ADMIT','producer_ref',producer::text,
        'producer_definition_sha256',producer_sha),
      jsonb_build_object('step_id','sandbox','event_code','STEP_EVIDENCE','event_contract_sha256',step_event_sha,
        'step_contract_sha256',sandbox_step_sha,'harness_action','PRODUCE','producer_ref',sandbox_recorder::text,
        'producer_definition_sha256',sandbox_recorder_sha,'recorder_core_ref',sandbox_core::text,
        'recorder_core_definition_sha256',sandbox_core_sha,'source_step_id','evals_depth_validation',
        'execution_mode','REUSE_STEP200_OBSERVED_CASES','evidence_ceiling','NATIVE_SAME_CONTEXT_NOT_INDEPENDENT'))));
  -- Hash the semantic row, excluding the self-reference and mutable audit columns.
  contract_digest := encode(extensions.digest(convert_to(
    ((to_jsonb(contract)-excluded)||jsonb_build_object('allowed',allowed_next))::text,'UTF8'),'sha256'),'hex');
  UPDATE public.lf_operation_contracts SET allowed=allowed_next,contract_sha=contract_digest,
    updated_by_execution_id=train.execution_id,updated_at=clock_timestamp()
  WHERE operation_code=op AND contract_code=code;
  GET DIAGNOSTICS affected=ROW_COUNT;
  IF affected<>1 THEN RAISE EXCEPTION 'CREATOR_E1_CONTRACT_WRITE_COUNT'; END IF;

  SELECT jsonb_set(before_material->'revision_payload','{contracts}',
    jsonb_agg(CASE WHEN value->>'contract_code'=code THEN
      value||jsonb_build_object('contract_sha',contract_digest,'allowed',allowed_next)
      ELSE value END ORDER BY position))
  INTO expected_payload
  FROM jsonb_array_elements(before_material#>'{revision_payload,contracts}') WITH ORDINALITY c(value,position);
  after_material := public.lf_creator_current_revision_material_v1();
  next_revision := public.lf_operation_revision_sha256_v1(op);
  IF after_material->'revision_payload' IS DISTINCT FROM expected_payload
     OR after_material->>'revision_sha256' IS DISTINCT FROM next_revision OR next_revision=prior_revision
     OR after_material->>'structure_sha256' IS NOT DISTINCT FROM before_material->>'structure_sha256'
     OR private.lf_step_contract_set_v1(op) IS DISTINCT FROM old_steps THEN
    RAISE EXCEPTION 'CREATOR_E1_UNAUTHORIZED_REVISION_DELTA';
  END IF;

  -- The two verified structural digests differ only by the declaration above.
  -- Other structural revisions still fail the existing guard, and the old pin
  -- still requires its own valid qualification and authenticated identity.
  EXECUTE replace(body,pin_anchor,format(
    '(%s AND NOT (h.structure_sha256=%L AND m->>''structure_sha256''=%L))',
    pin_anchor,before_material->>'structure_sha256',after_material->>'structure_sha256'));

  qualification_execution := 'EXEC-CREATOR-LIFECYCLE-REQUAL-TRAIN-'||(train.manifest->>'train_run_id');
  result := public.lf_operation_requalification_bootstrap_v1(
    qualification_execution,op,'PROFILE_CREATE',
    encode(extensions.digest(convert_to(qualification_execution||next_revision||fingerprint||train.execution_id,'UTF8'),'sha256'),'hex'),
    qualification_execution,qualification_execution,train.manifest->>'head_sha');
  v_qid := (result#>>'{qualification,qualification_id}')::uuid;
  IF result->>'execution_id' IS DISTINCT FROM qualification_execution
     OR result->>'revision_sha256' IS DISTINCT FROM next_revision
     OR result->>'suite_set_fingerprint' IS DISTINCT FROM fingerprint
     OR result->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED'
     OR result->'qualification_current' IS DISTINCT FROM 'true'::jsonb
     OR result->'runtime_activation' IS DISTINCT FROM 'false'::jsonb
     OR result->'production_activation' IS DISTINCT FROM 'false'::jsonb
     OR result->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
     OR result->'router_activation_authorized' IS DISTINCT FROM 'false'::jsonb
     OR v_qid IS NULL THEN
    RAISE EXCEPTION 'CREATOR_E1_REQUALIFICATION_FAILED:%',result;
  END IF;
  SELECT q.suite_run_ids[1] INTO v_sid FROM public.lf_qualification_receipts q
  WHERE q.qualification_id=v_qid AND q.subject_type='OPERATION' AND q.subject_code=op
    AND q.revision_sha256=next_revision AND q.suite_set_fingerprint=fingerprint
    AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL
    AND q.created_by_execution_id=qualification_execution AND cardinality(q.suite_run_ids)=1;
  IF v_sid IS NULL OR NOT EXISTS (
    SELECT FROM public.lf_test_suite_runs s
    WHERE s.suite_run_id=v_sid AND s.execution_id=qualification_execution AND s.suite_code=suite
      AND s.status='PASSED' AND s.tests_total=13 AND s.tests_passed=13 AND s.tests_failed=0
      AND s.tests_blocked=0 AND s.tests_review_required=0 AND s.metadata->>'suite_revision_sha256'=suite_revision)
    OR (SELECT count(*) FROM public.lf_test_runs t WHERE t.suite_run_id=v_sid AND t.status='PASS')<>13
    OR public.lf_qualification_current_v1('OPERATION',op,next_revision) IS NOT TRUE
    OR public.lf_qualification_current_v1('OPERATION',op,prior_revision) IS NOT TRUE THEN
    RAISE EXCEPTION 'CREATOR_E1_QUALIFICATION_READBACK_FAILED';
  END IF;

  SELECT coalesce(jsonb_object_agg(p.execution_id, public.lf_creator_pinned_context_v1(p.execution_id)),'{}'::jsonb)
    INTO after_pins FROM public.lf_creator_execution_revision_pin_v1 p;
  IF after_pins IS DISTINCT FROM before_pins THEN RAISE EXCEPTION 'CREATOR_E1_HISTORICAL_PIN_DRIFT'; END IF;
  context := private.lf_operation_stage_contract_readback_v1(jsonb_build_object(
    'schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT','operation_code',op,
    'request_ref','supabase://public/lf_operation_execution/'||train.execution_id,
    'operation_contract_code',code,'event_code','EXECUTION_REGISTERED'));
  IF context->>'domain' IS DISTINCT FROM 'plataforma' OR context#>>'{stage,step_id}' IS DISTINCT FROM 'init_execution'
     OR context#>>'{event,contract_sha256}' IS DISTINCT FROM event_sha
     OR context->>'operation_revision_sha256' IS DISTINCT FROM next_revision THEN
    RAISE EXCEPTION 'CREATOR_E1_DECLARATION_READBACK_FAILED';
  END IF;
  context := private.lf_operation_stage_contract_readback_v1(jsonb_build_object(
    'schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT','operation_code',op,
    'execution_id',sandbox_proof_execution,'step_id','sandbox','operation_contract_code',code,'event_code','STEP_EVIDENCE'));
  IF context->>'domain' IS DISTINCT FROM 'plataforma' OR context#>>'{stage,lifecycle_stage}' IS DISTINCT FROM 'E4'
     OR context#>>'{event,contract_sha256}' IS DISTINCT FROM step_event_sha
     OR context->>'operation_revision_sha256' IS DISTINCT FROM next_revision THEN
    RAISE EXCEPTION 'CREATOR_E4_DECLARATION_READBACK_FAILED';
  END IF;
  RAISE NOTICE 'CREATOR_LIFECYCLE_PASS revision=% contract=% qualification=%',next_revision,contract_digest,v_qid;
END
$publish$;
COMMIT;
