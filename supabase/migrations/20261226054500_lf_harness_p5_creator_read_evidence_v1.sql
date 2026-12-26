BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_p5_creator_read_evidence_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'P5C_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the exact authorized Train execution.'; END IF;
END $authority$;


DO $preflight$
DECLARE failures jsonb;
BEGIN
 SELECT jsonb_agg(f.signature) INTO failures
 FROM (VALUES
  ('private.fn_lf_typed_evidence_payload_valid_v3(text,jsonb)','29b260bafbda82c0d302b9b6bf9d5def3cc05d9a5ce133d45ae71386190e9e9b'),
  ('private.lf_d06_validation_plan_v1(text,text,text)','d2ac62be5a62fc5bd88cf498d108069da078e660141668272669d36d1a09dd04'),
  ('private.lf_p5_projection_v1(text,text,jsonb)','4b9ff72adfe5ce8a44b916cad2c28a1e85462abeda6124da680186c34a31ea65')
 ) f(signature, expected)
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(f.signature)
 WHERE encode(sha256(convert_to(p.prosrc,'UTF8')),'hex') IS DISTINCT FROM f.expected;
 IF failures IS NOT NULL THEN
  RAISE EXCEPTION 'P5C_READ_PREDECESSOR_DRIFT %',failures USING HINT='Reconcile the exact producer and validation sources before applying.';
 END IF;
END $preflight$;

DO $declarations$
DECLARE
 old public.lf_operation_contracts%ROWTYPE;
 tr public.lf_operation_execution%ROWTYPE;
 bindings jsonb;
 next_allowed jsonb;
 declaration jsonb;
 next_code constant text:='CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.2';
 producer_hash text;
 core_hash text;
 event_hash text;
 step_hashes jsonb;
 prior_material jsonb;
 next_material jsonb;
 expected jsonb;
 previous_revision text;
 next_revision text;
 qa_execution text;
 qa jsonb;
 qid uuid;
 sid uuid;
 fingerprint constant text:='ea6de23129000bcb2df9172dffb6cac51f1c6fd2c7d06326edabf0392a3008e9';
 suite_revision constant text:='6afe78d11d4467917f463076620adf96ebefbb7e9d42ba8953de4203d82881cc';
 suite constant text:='TS-PROFILE-OP-CREATE-V1';
 pin_anchor constant text:='h.structure_sha256 IS DISTINCT FROM m->>''structure_sha256''';
 pin_body text;
 before_pins jsonb;
 after_pins jsonb;
BEGIN
 SELECT * INTO STRICT tr FROM public.lf_operation_execution
 WHERE operation_code='ACTUALIZACION_DB_LF' AND status='IN_PROGRESS'
 AND target_code~'^[0-9]{14}_lf_harness_p5_creator_read_evidence_v1$';
 SELECT * INTO STRICT old FROM public.lf_operation_contracts
 WHERE operation_code='CREACION_PERFIL_LF' AND status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
 AND jsonb_typeof(allowed->'lifecycle')='object' FOR UPDATE;
 IF old.contract_code IS DISTINCT FROM 'CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.1'
 OR old.contract_sha IS DISTINCT FROM '551112730f1caa77100c9210612010a7a04be83b1d201b9990f32f7bf2de4e95'
 OR old.allowed IS DISTINCT FROM $prior${"lifecycle":{"domain":"plataforma","events":[{"step_id":"init_execution","event_code":"EXECUTION_REGISTERED","producer_ref":"lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)","harness_action":"ADMIT","step_contract_sha256":"35e9be0940a422dfad9a44913e6c5ecdcea551142eb128531f67ca13fffd5187","event_contract_sha256":"9b7d7e8799a0975ee90a04ccf0de27da92a12c18de551c71992cd519cdbcb0c9","producer_definition_sha256":"ea7d4b4d43759519b9f18b8a9c0904ad158983b2d6e960f918d7c70f8490eb98"},{"step_id":"sandbox","event_code":"STEP_EVIDENCE","producer_ref":"lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)","execution_mode":"REUSE_STEP200_OBSERVED_CASES","harness_action":"PRODUCE","source_step_id":"evals_depth_validation","evidence_ceiling":"NATIVE_SAME_CONTEXT_NOT_INDEPENDENT","recorder_core_ref":"lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)","step_contract_sha256":"debba5974dc88097ea31a73c6dbbb6873c358e8337ae76aadf482177dc22f355","event_contract_sha256":"8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde","producer_definition_sha256":"8ebc78da7ab17860333df56ac1754d9e89ef1defb6d95aac68fbb33e8e3719df","recorder_core_definition_sha256":"bf3b991dcf0eede3a38d9edf2d0a9820bb51c33cd727bd28ce5f81e93fd10d6a"}],"version":1,"policy_refs":[{"code":"POL-LF-OPERATION-LIFECYCLE","sha256":"2adb62f8b47a599fd6a6ce2ed1f7b545678b15b0283a07dccdc235bea37e3c00"},{"code":"POL-LF-POLICY-CONSUMPTION","sha256":"a6bd42d3f6d94c4ae9c16bf1792d26fe85300d038382906f81cca079e77aa22f"}]},"validated_allowed":false,"runtime_enable_allowed":false,"production_general_allowed":false,"minimal_contract_first_required":true,"small_patch_preferred_when_sufficient":true,"close_allowed_only_after_all_depth_gates_pass":true,"pass_allowed_only_with_concrete_depth_evidence":true,"write_allowed_only_after_canonical_execution_binding":true,"pack_pass_allowed_only_if_each_internal_item_has_depth_matrix":true,"github_required_only_when operation scope includes repository write":true}$prior$::jsonb
 THEN RAISE EXCEPTION 'P5C_READ_CONTRACT_DRIFT'; END IF;
 SELECT encode(sha256(convert_to(pg_get_functiondef(to_regprocedure('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)')),'UTF8')),'hex') INTO producer_hash;
 SELECT encode(sha256(convert_to(pg_get_functiondef(to_regprocedure('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)')),'UTF8')),'hex') INTO core_hash;
 SELECT v.contract_sha256 INTO STRICT event_hash
 FROM private.lf_event_type_contracts_v2 v JOIN private.lf_harness_event_map_v1 m ON m.event_code=v.event_type
 WHERE m.harness_event='PRODUCE' AND v.event_type='STEP_EVIDENCE' AND v.active
 AND v.allowed_evidence_schemas=ARRAY['operational-event/v2'];
 prior_material:=public.lf_creator_current_revision_material_v1();
 previous_revision:=public.lf_operation_revision_sha256_v1(old.operation_code);
 IF previous_revision IS DISTINCT FROM prior_material->>'revision_sha256'
 OR public.lf_qualification_current_v1('OPERATION',old.operation_code,previous_revision) IS NOT TRUE
 OR public.lf_required_test_suite_fingerprint_v1('OPERATION',old.operation_code) IS DISTINCT FROM fingerprint
 OR public.lf_test_suite_revision_sha256_v1(suite) IS DISTINCT FROM suite_revision
 THEN RAISE EXCEPTION 'P5C_CREATOR_PREVIOUS_QUALIFICATION_REQUIRED'; END IF;
 IF EXISTS (SELECT 1 FROM public.lf_operation_execution e WHERE e.operation_code=old.operation_code AND e.status='IN_PROGRESS')
 THEN RAISE EXCEPTION 'P5C_CREATOR_ACTIVE_EXECUTION' USING HINT='Complete the active Creator before changing its contract.'; END IF;
 SELECT coalesce(jsonb_object_agg(k.execution_id,public.lf_creator_pinned_context_v1(k.execution_id)),'{}'::jsonb)
  INTO before_pins FROM public.lf_creator_execution_revision_pin_v1 k;
 step_hashes:=private.lf_step_contract_set_v1(old.operation_code);
 IF producer_hash IS DISTINCT FROM '8ebc78da7ab17860333df56ac1754d9e89ef1defb6d95aac68fbb33e8e3719df'
 OR core_hash IS DISTINCT FROM '50d04165004ff1fb4c8301a8f59822ad64967f211dd4eb90dcf86b49af5dd656'
 OR event_hash IS DISTINCT FROM '8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde'
 OR coalesce(step_hashes->>'operational_source','') !~ '^[0-9a-f]{64}$'
 OR coalesce(step_hashes->>'repo_matrix_read','') !~ '^[0-9a-f]{64}$'
 THEN RAISE EXCEPTION 'P5C_READ_PRODUCER_OR_EVENT_DRIFT'; END IF;
 SELECT jsonb_agg(jsonb_build_object(
  'step_id',x.step_id,'event_code','STEP_EVIDENCE','harness_action','PRODUCE',
  'producer_ref','lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)',
  'recorder_core_ref','lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)',
  'producer_definition_sha256',producer_hash,'recorder_core_definition_sha256',core_hash,
  'step_contract_sha256',step_hashes->>x.step_id,'event_contract_sha256',event_hash,
  'p5_evidence_schema',x.schema_version) ORDER BY x.pos)
 INTO bindings FROM (VALUES (1,'operational_source','LF_P5_CREATOR_SOURCE_V1'),
                            (2,'repo_matrix_read','LF_P5_CREATOR_MATRIX_V1')) x(pos,step_id,schema_version);
 next_allowed:=jsonb_set(old.allowed,'{lifecycle,events}',old.allowed#>'{lifecycle,events}'||bindings);
 declaration:=jsonb_build_object('operation_code',old.operation_code,'contract_code',next_code,
  'contract_path',tr.target_path,'allowed',next_allowed,'required_before_write',old.required_before_write,
  'required_after_write',old.required_after_write,'blocked',old.blocked);
 UPDATE public.lf_operation_contracts SET status='SUPERSEDED',updated_by_execution_id=tr.execution_id
 WHERE operation_code=old.operation_code AND contract_code=old.contract_code AND contract_sha=old.contract_sha;
 IF NOT FOUND THEN RAISE EXCEPTION 'P5C_READ_CONTRACT_PREIMAGE_CHANGED'; END IF;
 INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,contract_sha,allowed,
  required_before_write,required_after_write,blocked,status,created_by_execution_id)
 VALUES(old.operation_code,next_code,tr.target_path,private.lf_sha256_jsonb_v1(declaration),next_allowed,
  old.required_before_write,old.required_after_write,old.blocked,old.status,tr.execution_id);
 -- Verify that only the lifecycle successor changed the operation material.
 next_material:=public.lf_creator_current_revision_material_v1();
 next_revision:=public.lf_operation_revision_sha256_v1(old.operation_code);
 SELECT jsonb_set(prior_material->'revision_payload','{contracts}',jsonb_agg(value ORDER BY value->>'contract_code'))
 INTO expected
 FROM (SELECT value FROM jsonb_array_elements(prior_material#>'{revision_payload,contracts}')
        WHERE value->>'contract_code'<>old.contract_code
       UNION ALL SELECT declaration||jsonb_build_object('status',old.status,'contract_sha',private.lf_sha256_jsonb_v1(declaration))) x;
 IF next_material->'revision_payload' IS DISTINCT FROM expected
 OR next_revision IS DISTINCT FROM next_material->>'revision_sha256'
 OR next_revision IS NOT DISTINCT FROM previous_revision
 OR private.lf_step_contract_set_v1(old.operation_code) IS DISTINCT FROM step_hashes
 THEN RAISE EXCEPTION 'P5C_CREATOR_REVISION_DELTA'; END IF;
 -- Preserve the exact qualified predecessor, without relaxing other pins.
 pin_body:=pg_get_functiondef('public.lf_creator_pinned_context_v1(text)'::regprocedure);
 IF (length(pin_body)-length(replace(pin_body,pin_anchor,'')))<>length(pin_anchor)
 THEN RAISE EXCEPTION 'P5C_CREATOR_PIN_READER_DRIFT'; END IF;
 EXECUTE replace(pin_body,pin_anchor,format(
  '(%s AND NOT (h.structure_sha256=%L AND m->>''structure_sha256''=%L))',
  pin_anchor,prior_material->>'structure_sha256',next_material->>'structure_sha256'));
 qa_execution:='EXEC-CREATOR-P5C-REQUAL-TRAIN-'||(tr.manifest->>'train_run_id');
 qa:=public.lf_operation_requalification_bootstrap_v1(
  qa_execution,old.operation_code,'PROFILE_CREATE',
  encode(extensions.digest(convert_to(qa_execution||next_revision||fingerprint||tr.execution_id,'UTF8'),'sha256'),'hex'),
  qa_execution,qa_execution,tr.manifest->>'head_sha');
 qid:=(qa#>>'{qualification,qualification_id}')::uuid;
 IF qa->>'execution_id' IS DISTINCT FROM qa_execution OR qa->>'revision_sha256' IS DISTINCT FROM next_revision
 OR qa->>'suite_set_fingerprint' IS DISTINCT FROM fingerprint OR qa->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED'
 OR qa->'qualification_current' IS DISTINCT FROM 'true'::jsonb OR qa->'runtime_activation' IS DISTINCT FROM 'false'::jsonb
 OR qa->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb OR qa->'production_activation' IS DISTINCT FROM 'false'::jsonb
 OR qa->'router_activation_authorized' IS DISTINCT FROM 'false'::jsonb OR qid IS NULL
 THEN RAISE EXCEPTION 'P5C_CREATOR_REQUALIFICATION_FAILED'; END IF;
 SELECT q.suite_run_ids[1] INTO STRICT sid FROM public.lf_qualification_receipts q
 WHERE q.qualification_id=qid AND q.subject_type='OPERATION' AND q.subject_code=old.operation_code
 AND q.revision_sha256=next_revision AND q.suite_set_fingerprint=fingerprint
 AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL
 AND q.created_by_execution_id=qa_execution AND cardinality(q.suite_run_ids)=1;
 IF sid IS NULL OR NOT EXISTS (SELECT FROM public.lf_test_suite_runs s WHERE s.suite_run_id=sid
  AND s.execution_id=qa_execution AND s.suite_code=suite AND s.status='PASSED' AND s.tests_total=13
  AND s.tests_passed=13 AND s.tests_failed=0 AND s.tests_blocked=0 AND s.tests_review_required=0
  AND s.metadata->>'suite_revision_sha256'=suite_revision)
 OR (SELECT count(*) FROM public.lf_test_runs t WHERE t.suite_run_id=sid AND t.status='PASS')<>13
 OR public.lf_qualification_current_v1('OPERATION',old.operation_code,next_revision) IS NOT TRUE
 OR public.lf_qualification_current_v1('OPERATION',old.operation_code,previous_revision) IS NOT TRUE
 THEN RAISE EXCEPTION 'P5C_CREATOR_QUALIFICATION_READBACK_FAILED'; END IF;
 SELECT coalesce(jsonb_object_agg(k.execution_id,public.lf_creator_pinned_context_v1(k.execution_id)),'{}'::jsonb)
  INTO after_pins FROM public.lf_creator_execution_revision_pin_v1 k;
 IF before_pins IS DISTINCT FROM after_pins THEN RAISE EXCEPTION 'P5C_CREATOR_HISTORICAL_PIN_DRIFT'; END IF;
END $declarations$;

-- G05: the two typed materials refine the existing STEP_EVIDENCE envelope.
-- The shared event and its allowed schema set stay intact.
SELECT set_config('lf.p5c_read_migration',e.execution_id,true)
FROM public.lf_operation_execution e WHERE e.target_code~'^[0-9]{14}_lf_harness_p5_creator_read_evidence_v1$'
 AND e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS';
-- Match the v3 writer pattern. Keep no additional privilege after the transaction.
DO $scope$
BEGIN
 IF has_schema_privilege('lf_governance_owner_v3','private','CREATE') THEN
  RAISE EXCEPTION 'P5C_READ_UNEXPECTED_SCHEMA_PRIVILEGE';
 END IF;
END $scope$;
GRANT CREATE ON SCHEMA private TO lf_governance_owner_v3;
SET LOCAL ROLE lf_governance_owner_v3;
WITH schemas(schema_version,required_keys,description) AS (VALUES
 ('LF_P5_CREATOR_SOURCE_V1',ARRAY['source_read','step_result','blocking_codes','assertions_checked'],'P5 Creator operational source read'),
 ('LF_P5_CREATOR_MATRIX_V1',ARRAY['matriz_repos_lf_yaml_read','step_result','blocking_codes','assertions_checked'],'P5 Creator repository matrix read'))
INSERT INTO private.lf_typed_evidence_schema_registry_v3(schema_version,validator_version,required_keys,description,active,registry_sha256,registered_by_execution_id)
SELECT schema_version,'v3.2',required_keys,description,true,
 encode(sha256(convert_to(jsonb_build_object('schema_version',schema_version,'validator_version','v3.2',
 'required_keys',to_jsonb(required_keys),'description',description,'active',true)::text,'UTF8')),'hex'),
 current_setting('lf.p5c_read_migration')
FROM schemas;

CREATE OR REPLACE FUNCTION private.fn_lf_typed_evidence_payload_valid_v3(p_schema text, p_payload jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private', 'extensions'
AS $function$
declare
  r private.lf_typed_evidence_schema_registry_v3%rowtype;
begin
  select * into r from private.lf_typed_evidence_schema_registry_v3 where schema_version=p_schema and active;
  if not found or jsonb_typeof(p_payload)<>'object' or not (p_payload ?& r.required_keys) then return false; end if;
  case p_schema
    when 'LF_P5_CREATOR_SOURCE_V1' then
      return coalesce(p_payload-ARRAY['source_read','step_result','blocking_codes','next_gate','assertions_checked']='{}'::jsonb
        and p_payload->>'step_result'='STEP_CLEAN_PASS' and p_payload->'blocking_codes'='[]'::jsonb
        and p_payload->'assertions_checked'='["pass_condition_met","step_contract_present","generic_payload_rejected","required_evidence_keys_present"]'::jsonb
        and jsonb_typeof(p_payload->'source_read')='object'
        and p_payload#>>'{source_read,operation_code}'='CREACION_PERFIL_LF'
        and p_payload#>>'{source_read,status}'='PRODUCCION_CONTROLADA_READ_ONLY'
        and nullif(btrim(p_payload#>>'{source_read,source_repo}'),'') is not null
        and jsonb_typeof(p_payload#>'{source_read,source_paths}')='array'
        and jsonb_array_length(p_payload#>'{source_read,source_paths}')>0
        and not exists (select 1 from jsonb_array_elements(p_payload#>'{source_read,source_paths}') x
          where jsonb_typeof(x)<>'string' or nullif(btrim(x#>>'{}'),'') is null),false);
    when 'LF_P5_CREATOR_MATRIX_V1' then
      return coalesce(p_payload-ARRAY['matriz_repos_lf_yaml_read','step_result','blocking_codes','next_gate','assertions_checked']='{}'::jsonb
        and p_payload->>'step_result'='STEP_CLEAN_PASS' and p_payload->'blocking_codes'='[]'::jsonb
        and p_payload->'assertions_checked'='["pass_condition_met","step_contract_present","generic_payload_rejected","required_evidence_keys_present"]'::jsonb
        and jsonb_typeof(p_payload->'matriz_repos_lf_yaml_read')='object'
        and p_payload#>>'{matriz_repos_lf_yaml_read,operation_code}'='CREACION_PERFIL_LF'
        and p_payload#>>'{matriz_repos_lf_yaml_read,status}'='ACTIVE'
        and nullif(btrim(p_payload#>>'{matriz_repos_lf_yaml_read,repo}'),'') is not null
        and nullif(btrim(p_payload#>>'{matriz_repos_lf_yaml_read,branch}'),'') is not null
        and nullif(btrim(p_payload#>>'{matriz_repos_lf_yaml_read,destination_code}'),'') is not null
        and p_payload#>>'{matriz_repos_lf_yaml_read,base_folder}'='profiles'
        and p_payload#>>'{matriz_repos_lf_yaml_read,github_blob_sha}' ~ '^[0-9a-f]{40} ~ '^github://[^@]+@[0-9a-f]{40}/gobernanza/repositorios/matriz_repos_lf[.]yaml$',false);
    when 'architecture-baseline/v1' then return jsonb_typeof(p_payload->'blocked')='number' and jsonb_typeof(p_payload->'not_validated')='number' and jsonb_typeof(p_payload->'pass_with_evidence')='number' and private.fn_lf_try_timestamptz(p_payload->>'frozen_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'architecture-gate-test/v1' then return jsonb_typeof(p_payload->'all_confirmed')='boolean' and jsonb_typeof(p_payload->'probe_persistence')='boolean' and jsonb_typeof(p_payload->'positive_control_count')='number' and jsonb_typeof(p_payload->'negative_rejection_count')='number';
    when 'architecture-program/v2' then return jsonb_typeof(p_payload->'gate_tests')='object' and jsonb_typeof(p_payload->'capabilities')='object' and jsonb_typeof(p_payload->'stored_status')='object' and jsonb_typeof(p_payload->'effective_status')='object' and private.fn_lf_try_timestamptz(p_payload->>'completed_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'architecture-reconciliation/v2' then return jsonb_typeof(p_payload->'artifact_count')='number' and jsonb_typeof(p_payload->'closure_ready')='boolean' and private.fn_lf_try_timestamptz(p_payload->>'reconciled_at') is not null and nullif(p_payload->>'skill_code','') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'context-budget/v1' then return jsonb_typeof(p_payload->'estimated_tokens')='number' and p_payload->>'context_status' in ('GREEN','YELLOW','RED') and private.fn_lf_try_timestamptz(p_payload->>'recorded_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'dependency-auto-reopen/v2' then return jsonb_typeof(p_payload->'artifact_id')='number' and jsonb_typeof(p_payload->'root_artifact_id')='number' and private.fn_lf_try_timestamptz(p_payload->>'reopened_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'event-type-contract-governance/v1' then return p_payload->>'decision'='APPROVED' and jsonb_typeof(p_payload->'request_id')='number' and nullif(p_payload->>'event_type','') is not null and coalesce(p_payload->>'proposed_contract_sha256','') ~ '^[0-9a-f]{64}$' and private.fn_lf_try_timestamptz(p_payload->>'approved_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'gate-test-run/v3' then return jsonb_typeof(p_payload->'artifact_id')='number' and jsonb_typeof(p_payload->'probe_preimage')='object' and p_payload->'probe_preimage'<>'{}'::jsonb and jsonb_typeof(p_payload->'expected_outcome')='object' and jsonb_typeof(p_payload->'observed_outcome')='object' and jsonb_typeof(p_payload->'persisted_effects')='object' and jsonb_typeof(p_payload->'passed')='boolean' and coalesce(p_payload->>'probe_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'persisted_effects_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'evidence_payload_sha256','') ~ '^[0-9a-f]{64}$' and p_payload->>'writer_authentication'='GITHUB_OIDC_HMAC_NONCE_V7'
      and coalesce(p_payload->>'writer_signature_sha256','') ~ '^[0-9a-f]{64}$'
      and coalesce(p_payload->>'writer_nonce_sha256','') ~ '^[0-9a-f]{64}$'
      and private.fn_lf_try_timestamptz(p_payload->>'writer_proof_expires_at') is not null;
    when 'github-reconciliation/v2' then return jsonb_typeof(p_payload->'results')='array' and jsonb_typeof(p_payload->'result_count')='number' and p_payload->>'connector_mode'='CONNECTOR_LIVE_READBACK' and private.fn_lf_try_timestamptz(p_payload->>'reconciled_at') is not null and nullif(p_payload->>'repository','') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'legacy-reaudit/v2' then return jsonb_typeof(p_payload->'legacy_event_id')='number' and nullif(p_payload->>'classification','') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'test-evidence/v2' then return jsonb_typeof(p_payload->'row_id')='number' and jsonb_typeof(p_payload->'test_no')='number' and jsonb_typeof(p_payload->'actual')='object' and jsonb_typeof(p_payload->'expected')='object' and jsonb_typeof(p_payload->'comparison_passed')='boolean' and coalesce(p_payload->>'artifact_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'artifact_git_blob','') ~ '^[0-9a-f]{40}$' and private.fn_lf_try_timestamptz(p_payload->>'executed_at') is not null;
    when 'validation-exemption-governance/v1' then return p_payload->>'decision'='APPROVED' and nullif(p_payload->>'event_type','') is not null and coalesce(p_payload->>'exemption_sha256','') ~ '^[0-9a-f]{64}$' and nullif(p_payload->>'execution_id','') is not null;
    when 'event-contract-baseline/v3' then return jsonb_typeof(p_payload->'contract_count')='number' and coalesce(p_payload->>'registry_sha256','') ~ '^[0-9a-f]{64}$' and jsonb_typeof(p_payload->'contract_versions')='object' and private.fn_lf_try_timestamptz(p_payload->>'approved_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'artifact-repository-sync/v3' then return jsonb_typeof(p_payload->'artifact_id')='number' and nullif(p_payload->>'relative_path','') is not null and coalesce(p_payload->>'previous_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'repository_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'artifact_git_blob','') ~ '^[0-9a-f]{40}$' and coalesce(p_payload->>'merge_commit_sha','') ~ '^[0-9a-f]{40}$' and jsonb_typeof(p_payload->'workflow_run_id')='number' and jsonb_typeof(p_payload->'repository_sync_run_id')='number' and private.fn_lf_try_timestamptz(p_payload->>'synced_at') is not null and nullif(p_payload->>'execution_id','') is not null;

    when 'semantic-resolution/v1' then
      return p_payload->>'evidence_schema_version'='semantic-resolution/v1'
        and (p_payload - array['evidence_schema_version','final_normalized','trace']) = '{}'::jsonb
        and jsonb_typeof(p_payload->'final_normalized')='object'
        and ((p_payload->'final_normalized') - array['subject_ref','property_path','operation','final_value_or_ref','resolution_type','authority_refs','evidence_refs','verification_status','human_required','canonical_effect']) = '{}'::jsonb
        and ((p_payload->'trace') - array['research','alternatives','contradictions']) = '{}'::jsonb
        and jsonb_typeof(p_payload->'trace')='object'
        and not (p_payload ? 'readiness')
        and not ((p_payload->'final_normalized') ? 'readiness')
        and not ((p_payload->'trace') ? 'readiness')
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,subject_ref}','')),'') is not null
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,property_path}','')),'') is not null
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,operation}','')),'') is not null
        and ((p_payload->'final_normalized') ? 'final_value_or_ref')
        and p_payload#>'{final_normalized,final_value_or_ref}' is not null
        and p_payload#>'{final_normalized,final_value_or_ref}' <> 'null'::jsonb
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,resolution_type}','')),'') is not null
        and jsonb_typeof(p_payload#>'{final_normalized,authority_refs}')='array'
        and jsonb_typeof(p_payload#>'{final_normalized,evidence_refs}')='array'
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,verification_status}','')),'') is not null
        and jsonb_typeof(p_payload#>'{final_normalized,human_required}')='boolean'
        and ((p_payload->'final_normalized') ? 'canonical_effect')
        and jsonb_typeof(p_payload#>'{trace,research}')='array'
        and jsonb_typeof(p_payload#>'{trace,alternatives}')='array'
        and jsonb_typeof(p_payload#>'{trace,contradictions}')='array'
        and lower((p_payload->'final_normalized')::text) !~ '(buscar|revisar|investigar|recomendar|considerar)';


    when 'ig-shadow-receipt/v1' then
      return p_payload->>'evidence_schema_version'='ig-shadow-receipt/v1'
        and (p_payload - array['evidence_schema_version','current_release_ref','candidate_release_ref','current_release_sha256','candidate_release_sha256','source_snapshot_sha256','comparison','duration_ms','recorded_at'])='{}'::jsonb
        and nullif(btrim(coalesce(p_payload->>'current_release_ref','')),'') is not null
        and nullif(btrim(coalesce(p_payload->>'candidate_release_ref','')),'') is not null
        and coalesce(p_payload->>'current_release_sha256','') ~ '^[0-9a-f]{64}$'
        and coalesce(p_payload->>'candidate_release_sha256','') ~ '^[0-9a-f]{64}$'
        and coalesce(p_payload->>'source_snapshot_sha256','') ~ '^[0-9a-f]{64}$'
        and jsonb_typeof(p_payload->'comparison')='object'
        and ((p_payload->'comparison') - array['result','method_version','current_output_sha256','candidate_output_sha256','difference_count'])='{}'::jsonb
        and p_payload#>>'{comparison,result}' in ('MATCH','MISMATCH','INCONCLUSIVE')
        and nullif(btrim(coalesce(p_payload#>>'{comparison,method_version}','')),'') is not null
        and coalesce(p_payload#>>'{comparison,current_output_sha256}','') ~ '^[0-9a-f]{64}$'
        and coalesce(p_payload#>>'{comparison,candidate_output_sha256}','') ~ '^[0-9a-f]{64}$'
        and jsonb_typeof(p_payload#>'{comparison,difference_count}')='number'
        and (p_payload#>>'{comparison,difference_count}')::numeric >= 0
        and (p_payload#>>'{comparison,difference_count}')::numeric = trunc((p_payload#>>'{comparison,difference_count}')::numeric)
        and (p_payload#>>'{comparison,result}' <> 'MATCH'
             or ((p_payload#>>'{comparison,current_output_sha256}')=(p_payload#>>'{comparison,candidate_output_sha256}')
                 and (p_payload#>>'{comparison,difference_count}')::numeric=0))
        and (p_payload#>>'{comparison,result}' <> 'MISMATCH'
             or ((p_payload#>>'{comparison,current_output_sha256}')<>(p_payload#>>'{comparison,candidate_output_sha256}')
                 and (p_payload#>>'{comparison,difference_count}')::numeric>0))
        and jsonb_typeof(p_payload->'duration_ms')='number'
        and (p_payload->>'duration_ms')::numeric >= 0
        and private.fn_lf_try_timestamptz(p_payload->>'recorded_at') is not null;

    when 'LF_NUCLEO_RULE_REQUEST_V1' then
      return p_payload->>'schema_version'='LF_NUCLEO_RULE_REQUEST_V1'
        and (p_payload - array['schema_version','op','regla','expected_version','expected_hash','payload'])='{}'::jsonb
        and p_payload->>'op' in ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar','implementacion_registrar')
        and jsonb_typeof(p_payload->'regla')='string'
        and p_payload->>'regla' ~ '^[A-Z][A-Z0-9_-]{1,159}$'
        and jsonb_typeof(p_payload->'expected_version')='number'
        and p_payload->>'expected_version' ~ '^(0|[1-9][0-9]{0,8})$'
        and ((p_payload->>'expected_version'='0' and p_payload->'expected_hash'='null'::jsonb)
             or (p_payload->>'expected_version'<>'0' and p_payload->>'expected_hash' ~ '^[0-9a-f]{64}$'))
        and jsonb_typeof(p_payload->'payload')='object'
        and case p_payload->>'op'
          when 'proponer' then p_payload#>>'{payload,codigo}'=p_payload->>'regla'
          when 'modulo_proponer' then ((p_payload->'payload') - array['proponente','nodos','ficha','contratos'])='{}'::jsonb
            and coalesce(p_payload#>>'{payload,proponente}','') ~ '^PERFIL-[A-Z0-9-]{1,79}$'
            and jsonb_typeof(p_payload#>'{payload,ficha}')='object'
            and jsonb_typeof(coalesce(p_payload#>'{payload,ficha,externos}','{}'))='object'
            and jsonb_typeof(coalesce(p_payload#>'{payload,contratos}','[]'))='array'
            and not exists(select 1 from jsonb_array_elements(coalesce(p_payload#>'{payload,contratos}','[]')) c(v)
              where jsonb_typeof(c.v) is distinct from 'object' or (c.v - array['codigo','entrega','recibe','que','si_falla','fuentes'])<>'{}'::jsonb)
            and jsonb_typeof(coalesce(p_payload#>'{payload,nodos}','[]'))='array'
            and not exists(select 1 from jsonb_array_elements(coalesce(p_payload#>'{payload,nodos}','[]')) n(v)
              where jsonb_typeof(n.v) is distinct from 'object' or (n.v - array['codigo','padre','nivel','nota'])<>'{}'::jsonb
              or coalesce(n.v->>'codigo','') !~ '^[A-Z][A-Z0-9_]{1,79}$' or coalesce(n.v->>'padre','') !~ '^[A-Z][A-Z0-9_]{1,79}$'
              or coalesce(n.v->>'nivel','') not in ('AMBITO','MODULO') or btrim(coalesce(n.v->>'nota',''))='')
          when 'implementacion_registrar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['nodos','evento','entorno','revision','evidencia_ref','ocurrido_en'])='{}'::jsonb
            and jsonb_typeof(p_payload#>'{payload,nodos}')='array'
            and not exists(select 1 from jsonb_array_elements(case when jsonb_typeof(p_payload#>'{payload,nodos}')='array' then p_payload#>'{payload,nodos}' else '[]' end) n(v) where jsonb_typeof(n.v) is distinct from 'string')
            and not exists(select 1 from unnest(array['evento','entorno','revision','evidencia_ref','ocurrido_en']) k
              where jsonb_typeof(p_payload->'payload'->k) is distinct from 'string')
          when 'modulo_aprobar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['perfil','ejecucion'])='{}'::jsonb
            and coalesce(p_payload#>>'{payload,perfil}','') ~ '^PERFIL-[A-Z0-9-]{1,79}$'
            and coalesce(p_payload#>>'{payload,ejecucion}','') ~ '^[A-Z][A-Z0-9_-]{4,159}$'
          when 'promover' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['decision'])='{}'::jsonb
            and (not ((p_payload->'payload') ? 'decision') or p_payload#>'{payload,decision}'='null'::jsonb
              or (jsonb_typeof(p_payload#>'{payload,decision}')='object'
               and ((p_payload#>'{payload,decision}') - array['autoridad','decision','motivo'])='{}'::jsonb
               and p_payload#>>'{payload,decision,decision}' in ('APROBAR','RECHAZAR')
               and length(btrim(p_payload#>>'{payload,decision,autoridad}'))>0
               and length(btrim(p_payload#>>'{payload,decision,motivo}'))>=10))
          when 'juzgar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['regla','hash_evaluado','veredicto','puntajes','juez','modo','revisor_es_productor','llamadas_modelo','evidencia_ref','aprobacion_perfil'])='{}'::jsonb
            and (not ((p_payload->'payload') ? 'aprobacion_perfil') or (
              p_payload#>>'{payload,veredicto}'='PASS'
              and jsonb_typeof(p_payload#>'{payload,aprobacion_perfil}')='object'
              and ((p_payload#>'{payload,aprobacion_perfil}') - array['perfil','ejecucion'])='{}'::jsonb
              and jsonb_typeof(p_payload#>'{payload,aprobacion_perfil,perfil}')='string'
              and p_payload#>>'{payload,aprobacion_perfil,perfil}' ~ '^PERFIL-[A-Z0-9-]{1,79}$'
              and jsonb_typeof(p_payload#>'{payload,aprobacion_perfil,ejecucion}')='string'
              and p_payload#>>'{payload,aprobacion_perfil,ejecucion}' ~ '^[A-Z][A-Z0-9_-]{4,159}$'))
            and ((p_payload->'payload') ?& array['regla','hash_evaluado','veredicto','puntajes','juez','modo','revisor_es_productor','llamadas_modelo','evidencia_ref'])
            and p_payload#>>'{payload,regla}'=p_payload->>'regla'
            and p_payload#>>'{payload,hash_evaluado}' ~ '^[0-9a-f]{64}$'
            and p_payload#>>'{payload,veredicto}' in ('PASS','DEVOLVER')
            and jsonb_typeof(p_payload#>'{payload,puntajes}')='object'
            and jsonb_typeof(p_payload#>'{payload,juez}')='string'
            and p_payload#>>'{payload,juez}' ~ '^[A-Z][A-Z0-9_-]{1,79}$'
            and p_payload#>>'{payload,modo}'='CONTEXTO_ACTUAL'
            and p_payload#>'{payload,revisor_es_productor}'='true'::jsonb
            and jsonb_typeof(p_payload#>'{payload,llamadas_modelo}')='number'
            and p_payload#>>'{payload,llamadas_modelo}'='0'
            and jsonb_typeof(p_payload#>'{payload,evidencia_ref}')='string'
            and length(btrim(p_payload#>>'{payload,evidencia_ref}'))>=5
            and not exists(select 1 from jsonb_each(p_payload#>'{payload,puntajes}') j(k,v)
               where jsonb_typeof(j.v) is distinct from 'object'
               or jsonb_typeof(j.v->'puntaje') is distinct from 'number'
               or (j.v->>'puntaje')::numeric not between 0 and 1
               or ((j.v->>'puntaje')::numeric<1 and length(btrim(coalesce(j.v->>'observacion','')))<10))
          when 'deprecar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['autoridad','motivo'])='{}'::jsonb
            and length(btrim(p_payload#>>'{payload,autoridad}'))>0
            and length(btrim(p_payload#>>'{payload,motivo}'))>=10
          else false end;
    when 'nucleo-rule-governed-receipt/v1' then
      return p_payload->>'evidence_schema_version'='nucleo-rule-governed-receipt/v1'
        and (p_payload - array['evidence_schema_version','identity','op','regla','version','package_sha256','version_sha256','request_sha256','disposition','receipt_sha256'])='{}'::jsonb
        and jsonb_typeof(p_payload->'identity')='object'
        and ((p_payload->'identity') ?& array['repository','workflow_ref','workflow_sha','run_id','run_attempt','actor_id'])
        and p_payload#>>'{identity,repository}'='cristhianlujan/claude-persona-lf-patch'
        and p_payload#>>'{identity,workflow_sha}' ~ '^[0-9a-f]{40}$'
        and p_payload#>>'{identity,run_id}' ~ '^[1-9][0-9]*$'
        and p_payload#>>'{identity,run_attempt}' ~ '^[1-9][0-9]*$'
        and p_payload#>>'{identity,actor_id}' ~ '^[1-9][0-9]*$'
        and ((p_payload->>'op' in ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar','implementacion_registrar')
          and p_payload->>'regla' ~ '^[A-Z][A-Z0-9_-]{1,159}$')
          or (p_payload->>'op'='rechazo_fila' and p_payload->>'disposition'='RECHAZADA'
            and p_payload->>'version'='0' and p_payload->'regla'='null'::jsonb
            and p_payload#>>'{identity,negocio}' in ('plataforma','lf_ops','saly')
            and p_payload#>>'{identity,indice}' ~ '^[1-9][0-9]*$'))
        and jsonb_typeof(p_payload->'version')='number'
        and p_payload->>'version' ~ '^(0|[1-9][0-9]*)$'
        and ((p_payload->>'version'='0' and p_payload->'package_sha256'='null'::jsonb and p_payload->'version_sha256'='null'::jsonb)
          or (p_payload->>'version'<>'0' and p_payload->>'package_sha256' ~ '^[0-9a-f]{64}$' and p_payload->>'version_sha256' ~ '^[0-9a-f]{64}$'))
        and p_payload->>'request_sha256' ~ '^[0-9a-f]{64}$'
        and length(btrim(p_payload->>'disposition'))>0
        and p_payload->>'receipt_sha256'=encode(sha256(convert_to((p_payload-'receipt_sha256')::text,'UTF8')),'hex');
    when 'ci-run-observation/v1' then
      return coalesce(
        p_payload->>'evidence_schema_version'='ci-run-observation/v1'
        and (p_payload - ARRAY['evidence_schema_version','repository','pr','head_sha','run_id','run_attempt','workflow_ref','check_name','status','conclusion','created_at','observed_at','validation_report'])='{}'::jsonb
        and jsonb_typeof(p_payload->'repository')='string'
        and p_payload->>'repository' ~ '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'
        and jsonb_typeof(p_payload->'pr')='number' and p_payload->>'pr' ~ '^[1-9][0-9]*$'
        and jsonb_typeof(p_payload->'head_sha')='string' and p_payload->>'head_sha' ~ '^[0-9a-f]{40}$'
        and jsonb_typeof(p_payload->'run_id')='string' and p_payload->>'run_id' ~ '^[1-9][0-9]*$'
        and jsonb_typeof(p_payload->'run_attempt')='number' and p_payload->>'run_attempt' ~ '^[1-9][0-9]*$'
        and jsonb_typeof(p_payload->'workflow_ref')='string' and length(btrim(p_payload->>'workflow_ref'))>0
        and jsonb_typeof(p_payload->'check_name')='string' and length(btrim(p_payload->>'check_name'))>0
        and jsonb_typeof(p_payload->'status')='string'
        and p_payload->>'status' in ('queued','in_progress','waiting','pending','requested','completed')
        and jsonb_typeof(p_payload->'created_at')='string' and jsonb_typeof(p_payload->'observed_at')='string'
        and private.fn_lf_try_timestamptz(p_payload->>'created_at') is not null
        and private.fn_lf_try_timestamptz(p_payload->>'observed_at') >= private.fn_lf_try_timestamptz(p_payload->>'created_at')
        and ((p_payload->>'status'<>'completed' and p_payload->'conclusion'='null'::jsonb)
          or (p_payload->>'status'='completed' and jsonb_typeof(p_payload->'conclusion')='string'
            and p_payload->>'conclusion' in ('success','failure','cancelled','timed_out','action_required','neutral','skipped','stale','startup_failure')))
        and (p_payload->'validation_report'='null'::jsonb
          or (p_payload->>'status'='completed' and p_payload->>'conclusion'='failure'
            and jsonb_typeof(p_payload->'validation_report')='object'
            and p_payload#>>'{validation_report,verdict}'='FAIL'
            and jsonb_typeof(p_payload#>'{validation_report,failures}')='array'
            and jsonb_typeof(p_payload#>'{validation_report,failure_count}')='number'
            and p_payload#>>'{validation_report,failure_count}'=jsonb_array_length(p_payload#>'{validation_report,failures}')::text
            and not exists(select 1 from jsonb_array_elements(p_payload#>'{validation_report,failures}') f(v)
              where jsonb_typeof(f.v) is distinct from 'object'
                or jsonb_typeof(f.v->'domain') is distinct from 'string' or nullif(btrim(f.v->>'domain'),'') is null
                or jsonb_typeof(f.v->'code') is distinct from 'string' or nullif(btrim(f.v->>'code'),'') is null
                or (f.v ? 'action' and (jsonb_typeof(f.v->'action') is distinct from 'string' or nullif(btrim(f.v->>'action'),'') is null)))
            and (not ((p_payload->'validation_report') ? 'domains_not_run')
              or (jsonb_typeof(p_payload#>'{validation_report,domains_not_run}')='array'
                and not exists(select 1 from jsonb_array_elements(p_payload#>'{validation_report,domains_not_run}') f(v)
                  where jsonb_typeof(f.v) is distinct from 'string' or nullif(btrim(f.v#>>'{}'),'') is null)))
            and (jsonb_array_length(p_payload#>'{validation_report,failures}')>0
              or (jsonb_typeof(p_payload#>'{validation_report,domains_not_run}')='array'
                  and jsonb_array_length(p_payload#>'{validation_report,domains_not_run}')>0)))),false);
    else return false;
  end case;
exception when others then return false;
end
$function$;
RESET ROLE;
REVOKE CREATE ON SCHEMA private FROM lf_governance_owner_v3;

-- G05 pins the definition hash. Register the candidate only; qualification
-- and activation are separate governed decisions. Do not reuse the old pin.
INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
 SELECT 'VALIDATOR','live_evidence_valid',
        private.lf_validator_contract_v1('live_evidence_valid'),
        private.lf_validator_descriptor_v1('live_evidence_valid');

-- The declaration refines the material only for a bound, read-only Creator.
CREATE FUNCTION private.lf_p5_creator_read_schema_v1(p_execution_id text,p_step text,p_base text)
RETURNS text LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT CASE WHEN p_base='operational-event/v2' AND p_step IN ('operational_source','repo_matrix_read')
  AND private.lf_p5_enrolled_v1(p_execution_id)
  AND EXISTS (SELECT 1 FROM public.lf_operation_execution e
   WHERE e.execution_id=p_execution_id AND e.operation_code='CREACION_PERFIL_LF'
   AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1')
 THEN (SELECT x.value->>'p5_evidence_schema' FROM public.lf_operation_contracts c
   CROSS JOIN LATERAL jsonb_array_elements(c.allowed#>'{lifecycle,events}') x(value)
   WHERE c.operation_code='CREACION_PERFIL_LF' AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
   AND x.value->>'step_id'=p_step AND x.value->>'event_code'='STEP_EVIDENCE'
   AND x.value->>'harness_action'='PRODUCE' AND x.value->>'p5_evidence_schema'=CASE p_step
       WHEN 'operational_source' THEN 'LF_P5_CREATOR_SOURCE_V1' ELSE 'LF_P5_CREATOR_MATRIX_V1' END
   AND x.value->>'step_contract_sha256'=(private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).pin_payload#>>ARRAY['steps',p_step])
 ELSE p_base END
$$;
REVOKE ALL ON FUNCTION private.lf_p5_creator_read_schema_v1(text,text,text) FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION private.lf_p5_projection_v1(p_execution_id text, p_step text, p_component jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution; ctx jsonb; st private.lf_lifecycle_stages_v1;
 c public.lf_operation_step_contracts; reg private.lf_typed_evidence_schema_registry_v3; schema0 text;
 lim jsonb; b jsonb; pin private.lf_execution_pins_v1; plan0 jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step,'PRODUCE');
 b:=ctx#>'{harness,producer_binding}';
 SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=private.lf_step_stage_v1(e.operation_code,p_step);
 IF st.effect_stage IS DISTINCT FROM false OR ctx->>'state' IS DISTINCT FROM 'PRESENT'
 OR ctx#>'{harness,step_contract_pin_match}' IS DISTINCT FROM 'true'::jsonb
 OR NOT private.lf_p5_recorder_supported_v1(b)
 OR coalesce(b->'normative_outputs','[]'::jsonb) NOT IN ('null'::jsonb,'[]'::jsonb)
 THEN RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_CONTRACT_UNAVAILABLE'); END IF;
 SELECT * INTO STRICT c FROM public.lf_operation_step_contracts WHERE operation_code=e.operation_code
 AND step_id=p_step AND contract_code=ctx#>>'{stage,contract_code}' AND status IN ('ACTIVE','ACTIVE_ENFORCEMENT');
 SELECT CASE WHEN c.output_payload ? 'evidence_schema_version'
 THEN CASE WHEN c.output_payload->>'evidence_schema_version'=ANY(v.allowed_evidence_schemas) THEN c.output_payload->>'evidence_schema_version' END
 WHEN cardinality(v.allowed_evidence_schemas)=1 THEN v.allowed_evidence_schemas[1] END INTO STRICT schema0
 FROM private.lf_event_type_contracts_v2 v WHERE v.event_type=ctx#>>'{event,event_code}' AND v.active
 AND v.contract_sha256=ctx#>>'{event,contract_sha256}' AND v.contract_version::text=ctx#>>'{event,contract_version}';
 schema0:=private.lf_p5_creator_read_schema_v1(p_execution_id,p_step,schema0);
 SELECT * INTO STRICT reg FROM private.lf_typed_evidence_schema_registry_v3 WHERE schema_version=schema0 AND active;
 IF coalesce(reg.registry_sha256,'') !~ '^[0-9a-f]{64}$' THEN RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_CONTRACT_UNAVAILABLE'); END IF;
 lim:=private.lf_p5_limits_v1();
 IF lim IS NULL THEN RETURN private.lf_p5_fail_v1('RUNTIME_CONFIG_P5_POLICY_UNAVAILABLE'); END IF;
 -- Only public contract metadata, never manifest, previous material, recovery secrets, or SQL.
 -- A dependency whose material is not in the packet remains an explicit required reference.
 IF (SELECT count(*) FROM jsonb_path_query(coalesce(c.input_required,'[]'::jsonb),'$.** ? (@.type() == "string")'))
 > (lim#>>'{P5_MAX_REFERENCES,value}')::int THEN RETURN private.lf_p5_fail_v1('CONTEXT_BUDGET_RETRIEVAL_POLICY_P5_CONTEXT_OVERSIZE'); END IF;
 pin:=private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL');
 plan0:=private.lf_d06_validation_plan_v1(p_execution_id,p_step,'PRODUCE');
 IF pin.seq IS NULL OR plan0->>'state' IS DISTINCT FROM 'PLANNED' THEN RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_CONTRACT_UNAVAILABLE'); END IF;
 RETURN jsonb_build_object('outcome','PROJECTED','contract',jsonb_build_object('operation_revision_sha256',ctx->>'operation_revision_sha256',
 'step_contract_sha256',ctx#>>'{stage,contract_sha256}','event_contract_sha256',ctx#>>'{event,contract_sha256}',
 'context_sha256',private.lf_sha256_jsonb_v1(ctx),'rule_pin_sha256',pin.pin_sha256,'rule_package_sha256',plan0->>'package_digest',
 'purpose',c.purpose,'inputs_required',c.input_required,'required_evidence_keys',c.required_evidence_keys,
 'pass_condition',c.pass_condition,'fail_condition',c.fail_condition,'block_condition',c.block_condition,
 'evidence_schema_version',schema0,'registry_sha256',reg.registry_sha256,'schema_required_keys',reg.required_keys,
 'producer_binding_sha256',private.lf_sha256_jsonb_v1(b),'stage',st.stage),
 'component',p_component,'limits',lim,'effect_authority',false);
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_CONTRACT_UNAVAILABLE');
END $function$;

CREATE OR REPLACE FUNCTION private.lf_d06_validation_plan_v1(p_execution_id text, p_step_id text, p_event text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE ctx jsonb; st private.lf_lifecycle_stages_v1; node0 text; module0 text; schema0 text;
 at0 timestamptz:=statement_timestamp(); pin0 jsonb; pkg jsonb; moment jsonb; item jsonb;
 v record; g jsonb; groups0 jsonb; pair record; resolved jsonb; refs jsonb; disposition0 text;
 mode0 text; entry jsonb; plan0 jsonb; sets jsonb:='{"DUE":[],"SHADOW":[],"NOT_APPLICABLE":[]}';
 op0 text; step0 jsonb; step_count bigint; rules0 jsonb; verified boolean; no_rules boolean:=true;
BEGIN
 -- Discovery cannot require the very contract that a selected rule may need.
 SELECT operation_code INTO op0 FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=private.lf_step_stage_v1(op0,p_step_id);
 node0:=st.nucleo_nodo;
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 moment:=jsonb_build_object('operation_code',op0,'operation_revision_sha256',ctx->'operation_revision_sha256',
   'lifecycle_stage',st.stage,'event_contract_ref',ctx#>'{event,contract_ref}',
   'event_contract_sha256',ctx#>'{event,contract_sha256}','event_contract_version',ctx#>'{event,contract_version}',
   'effect_scope',CASE WHEN st.effect_stage THEN 'EFFECT' ELSE 'NO_EFFECT' END,'domain',ctx->'domain',
   'harness_action',p_event,'occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1');
 -- An optional module only narrows CURRENT. An absent step leaves inherited
 -- rules visible. No mapped stage means no node from which to select a rule.
 SELECT c.output_payload,count(*) OVER () INTO step0,step_count FROM public.lf_operation_step_contracts c
 WHERE c.operation_code=op0 AND c.step_id=p_step_id AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT')
 AND c.contract_code=ctx#>>'{stage,contract_code}';
 IF st.normative_basis='PINNED' THEN
   pin0:=private.lf_harness_normative_reference_readback_v1(p_execution_id,st.stage);
   IF pin0->>'state'='PINNED_REFERENCES_RESOLVED' THEN
     at0:=(pin0#>>'{manifest,at_utc}')::timestamptz;
   ELSE
     -- Inspect only the admitted references for membership. An unverifiable
     -- snapshot cannot authorize evaluation or a switch to CURRENT.
     rules0:=(private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL')).pin_payload
       #>ARRAY['normative_reference_snapshot','scopes',st.stage,'manifest','rules'];
     at0:=NULL;
   END IF;
 ELSIF st.normative_basis='CURRENT' THEN
   IF step_count=1 THEN module0:=step0->>'nucleo_nodo'; END IF;
   IF EXISTS(SELECT FROM plataforma.nucleo_nodos WHERE codigo=module0 AND padre=node0 AND codigo LIKE 'MODULO.%')
   THEN node0:=module0; END IF;
 END IF;
 IF at0 IS NOT NULL AND EXISTS(SELECT FROM plataforma.nucleo_nodos WHERE codigo=node0) THEN
   pkg:=plataforma.nucleo_consumo_paquete_v1(node0,at0,moment);
   rules0:=pkg#>'{manifest,rules}';
   IF pkg->>'status' IS DISTINCT FROM 'COMPOSED' THEN
     -- The same selector used by the composer can still identify obligations
     -- when a parameter or historical reference prevents materialization.
     SELECT jsonb_agg(jsonb_build_object('rule_code',a.regla,'revision',a.version,'disposition',a.detalle))
       INTO rules0 FROM plataforma.nucleo_aplicabilidad_current_v1(node0,at0,moment) a;
   END IF;
   IF pin0 IS NOT NULL THEN
     -- Membership is fixed at admission, even when recomposition lost a rule.
     -- Only the matching revision can supply the current moment's disposition.
     SELECT jsonb_agg(coalesce(cur.ref,admitted.ref)) INTO rules0
     FROM jsonb_array_elements(pin0#>'{manifest,rules}') admitted(ref)
     LEFT JOIN jsonb_array_elements(rules0) cur(ref)
       ON cur.ref->>'rule_code'=admitted.ref->>'rule_code' AND cur.ref->'revision'=admitted.ref->'revision';
   END IF;
 END IF;
 -- Match the condition's actual facts, never a caller or resolver prefix.
 FOR v IN
   SELECT DISTINCT r.ref,x.condicion,x.ficha,x.efecto FROM jsonb_array_elements(rules0) r(ref)
   JOIN plataforma.nucleo_regla_versiones x ON x.regla=r.ref->>'rule_code'
     AND x.version::text=r.ref->>'revision' AND x.estado='PUBLICADA'
   WHERE EXISTS(SELECT FROM jsonb_path_query(x.condicion,'$.**.hecho') f(fact)
     JOIN plataforma.nucleo_hechos h ON h.codigo=f.fact#>>'{}'
     JOIN private.lf_component_revisions_v1 c ON c.component_code=h.codigo AND c.component_type='VALIDATOR')
   ORDER BY r.ref
 LOOP
   no_rules:=false;
   item:=v.ref;
   groups0:=item->'disposition';
   IF item#>>'{disposition,reason}'='BEFORE_ENFORCEABLE_AT' THEN
     groups0:=plataforma.nucleo_aplicabilidad_grupos_v1(v.condicion,v.ficha->'aplicabilidad',moment);
   END IF;
   FOR g IN SELECT value FROM jsonb_array_elements(CASE
     WHEN jsonb_typeof(v.ficha#>'{aplicabilidad,groups}')='array' AND v.ficha#>'{aplicabilidad,groups}'<>'[]'::jsonb
     THEN v.ficha#>'{aplicabilidad,groups}' ELSE '[{"condition_path":[]}]'::jsonb END) LOOP
     IF NOT EXISTS(SELECT FROM jsonb_path_query(v.condicion#>ARRAY(SELECT jsonb_array_elements_text(g->'condition_path')),
         '$.**.hecho') f(fact) JOIN private.lf_component_revisions_v1 c
         ON c.component_type='VALIDATOR' AND c.component_code=f.fact#>>'{}')
     THEN CONTINUE; END IF;
     SELECT x->>'disposition' INTO disposition0 FROM jsonb_array_elements(groups0->'groups') x
      WHERE x->'condition_path'=g->'condition_path';
     mode0:=CASE WHEN disposition0='NOT_DUE' THEN 'NOT_APPLICABLE'
       WHEN item#>>'{disposition,reason}'='BEFORE_ENFORCEABLE_AT' THEN 'SHADOW' ELSE 'DUE' END;
     refs:='[]';
     FOR pair IN SELECT * FROM jsonb_each_text(g->'fact_resolver_refs') ORDER BY key LOOP
       BEGIN
         resolved:=private.lf_d06_validator_resolve_v1(pair.key,pair.value,st.normative_basis);
       EXCEPTION WHEN OTHERS THEN resolved:=NULL; END;
       refs:=refs||jsonb_build_array(jsonb_build_object('fact',pair.key,'ref',pair.value,'component',resolved));
     END LOOP;
     entry:=jsonb_build_object('domain',(item->>'rule_code')||'/'||(g->'condition_path')::text,
       'rule',item-'disposition','path',g->'condition_path','node',v.ficha->>'alcance',
       'disposition',disposition0,'validators',refs,'code',v.ficha->>'codigo_resultado','effect',v.efecto);
     sets:=jsonb_set(sets,ARRAY[mode0],(sets->mode0)||jsonb_build_array(entry));
   END LOOP;
 END LOOP;
 -- Contract, schema and replay checks are requirements of executable groups
 -- only. Missing evidence in a shadow must never become a required failure.
 IF sets->'DUE'<>'[]'::jsonb OR sets->'SHADOW'<>'[]'::jsonb THEN
   SELECT CASE WHEN step0 ? 'evidence_schema_version' THEN
     CASE WHEN (step0->>'evidence_schema_version')=ANY(e.allowed_evidence_schemas)
       THEN step0->>'evidence_schema_version' END
     WHEN cardinality(e.allowed_evidence_schemas)=1 THEN e.allowed_evidence_schemas[1] END
   INTO schema0 FROM private.lf_event_type_contracts_v2 e
   WHERE e.event_type=ctx#>>'{event,event_code}' AND e.active AND e.contract_sha256=ctx#>>'{event,contract_sha256}'
     AND e.contract_version::text=ctx#>>'{event,contract_version}';
   IF p_event='PRODUCE' THEN
     schema0:=private.lf_p5_creator_read_schema_v1(p_execution_id,p_step_id,schema0);
   END IF;
   verified:=step_count=1 AND (module0 IS NULL OR module0=node0)
     AND ctx->>'state'='PRESENT' AND ctx->>'execution_id'=p_execution_id AND ctx->>'operation_code'=op0
     AND ctx#>>'{stage,lifecycle_stage}'=st.stage AND ctx#>>'{stage,step_id}'=p_step_id
     AND ctx#>>'{event,state}'='PRESENT' AND ctx#>>'{harness,lifecycle_contract_state}'='DECLARED'
     AND ctx#>>'{harness,step_contract_pin_match}' IS DISTINCT FROM 'false'
     AND pkg->>'status'='COMPOSED' AND pkg#>>'{manifest,node_ref}'=node0
     AND pkg->>'digest'=private.lf_sha256_jsonb_v1(pkg->'manifest')
     AND plataforma.nucleo_consumo_paquete_releer_v1(pkg->'manifest',pkg->>'digest')->>'status'='REPLAYABLE_REFERENCES';
   IF pin0 IS NOT NULL THEN
     verified:=verified AND pin0->>'state'='PINNED_REFERENCES_RESOLVED'
       AND ctx#>>'{harness,step_contract_pin_match}'='true'
       AND private.lf_recorder_revision_matches_v1(p_execution_id,(private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256,ctx->>'operation_revision_sha256')
       AND (SELECT jsonb_agg(r-ARRAY['applicability','disposition'] ORDER BY r->>'rule_code')
         FROM jsonb_array_elements(pin0#>'{manifest,rules}') r) IS NOT DISTINCT FROM
        (SELECT jsonb_agg(r-ARRAY['applicability','disposition'] ORDER BY r->>'rule_code')
         FROM jsonb_array_elements(pkg#>'{manifest,rules}') r);
   END IF;
   IF sets->'DUE'<>'[]'::jsonb AND (verified IS NOT TRUE OR
      EXISTS(SELECT FROM jsonb_array_elements(sets->'DUE') d WHERE d->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE') OR
      (schema0 IS NULL AND jsonb_path_exists(sets,'$.DUE[*].validators[*] ? (@.fact == "live_evidence_valid")')))
   THEN RAISE EXCEPTION 'DUE_PLAN_UNVERIFIED'; END IF;
 END IF;
 plan0:=sets||jsonb_build_object('state','PLANNED','basis',st.normative_basis,'node',node0,
   'execution_id',p_execution_id,'step_id',p_step_id,'event',p_event,'context_sha256',private.lf_sha256_jsonb_v1(ctx),
   'package_digest',pkg->>'digest','at_utc',pkg#>>'{manifest,at_utc}','pin_digest',pin0->>'digest',
   'schema',schema0,'registry_sha256',(SELECT registry_sha256 FROM private.lf_typed_evidence_schema_registry_v3
     WHERE schema_version=schema0 AND active),'effect_authority',false);
 IF no_rules THEN plan0:=plan0||'{"reason":"NO_VALIDATOR_RULES"}'::jsonb;
 ELSIF verified IS NOT TRUE AND sets->'SHADOW'<>'[]'::jsonb THEN
   plan0:=plan0||'{"reason":"SHADOW_PLAN_UNVERIFIED"}'::jsonb;
 END IF;
 RETURN plan0||jsonb_build_object('digest',private.lf_sha256_jsonb_v1(plan0));
EXCEPTION WHEN OTHERS THEN
 RETURN jsonb_build_object('state','INVALID','code','TESTING_OBLIGATIONS_LIVE_PLAN','effect_authority',false);
END $function$;

COMMIT;

        and p_payload#>>'{matriz_repos_lf_yaml_read,github_matrix_ref}' ~ '^github://[^@]+@[0-9a-f]{40}/gobernanza/repositorios/matriz_repos_lf[.]yaml$',false);
    when 'architecture-baseline/v1' then return jsonb_typeof(p_payload->'blocked')='number' and jsonb_typeof(p_payload->'not_validated')='number' and jsonb_typeof(p_payload->'pass_with_evidence')='number' and private.fn_lf_try_timestamptz(p_payload->>'frozen_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'architecture-gate-test/v1' then return jsonb_typeof(p_payload->'all_confirmed')='boolean' and jsonb_typeof(p_payload->'probe_persistence')='boolean' and jsonb_typeof(p_payload->'positive_control_count')='number' and jsonb_typeof(p_payload->'negative_rejection_count')='number';
    when 'architecture-program/v2' then return jsonb_typeof(p_payload->'gate_tests')='object' and jsonb_typeof(p_payload->'capabilities')='object' and jsonb_typeof(p_payload->'stored_status')='object' and jsonb_typeof(p_payload->'effective_status')='object' and private.fn_lf_try_timestamptz(p_payload->>'completed_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'architecture-reconciliation/v2' then return jsonb_typeof(p_payload->'artifact_count')='number' and jsonb_typeof(p_payload->'closure_ready')='boolean' and private.fn_lf_try_timestamptz(p_payload->>'reconciled_at') is not null and nullif(p_payload->>'skill_code','') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'context-budget/v1' then return jsonb_typeof(p_payload->'estimated_tokens')='number' and p_payload->>'context_status' in ('GREEN','YELLOW','RED') and private.fn_lf_try_timestamptz(p_payload->>'recorded_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'dependency-auto-reopen/v2' then return jsonb_typeof(p_payload->'artifact_id')='number' and jsonb_typeof(p_payload->'root_artifact_id')='number' and private.fn_lf_try_timestamptz(p_payload->>'reopened_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'event-type-contract-governance/v1' then return p_payload->>'decision'='APPROVED' and jsonb_typeof(p_payload->'request_id')='number' and nullif(p_payload->>'event_type','') is not null and coalesce(p_payload->>'proposed_contract_sha256','') ~ '^[0-9a-f]{64}$' and private.fn_lf_try_timestamptz(p_payload->>'approved_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'gate-test-run/v3' then return jsonb_typeof(p_payload->'artifact_id')='number' and jsonb_typeof(p_payload->'probe_preimage')='object' and p_payload->'probe_preimage'<>'{}'::jsonb and jsonb_typeof(p_payload->'expected_outcome')='object' and jsonb_typeof(p_payload->'observed_outcome')='object' and jsonb_typeof(p_payload->'persisted_effects')='object' and jsonb_typeof(p_payload->'passed')='boolean' and coalesce(p_payload->>'probe_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'persisted_effects_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'evidence_payload_sha256','') ~ '^[0-9a-f]{64}$' and p_payload->>'writer_authentication'='GITHUB_OIDC_HMAC_NONCE_V7'
      and coalesce(p_payload->>'writer_signature_sha256','') ~ '^[0-9a-f]{64}$'
      and coalesce(p_payload->>'writer_nonce_sha256','') ~ '^[0-9a-f]{64}$'
      and private.fn_lf_try_timestamptz(p_payload->>'writer_proof_expires_at') is not null;
    when 'github-reconciliation/v2' then return jsonb_typeof(p_payload->'results')='array' and jsonb_typeof(p_payload->'result_count')='number' and p_payload->>'connector_mode'='CONNECTOR_LIVE_READBACK' and private.fn_lf_try_timestamptz(p_payload->>'reconciled_at') is not null and nullif(p_payload->>'repository','') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'legacy-reaudit/v2' then return jsonb_typeof(p_payload->'legacy_event_id')='number' and nullif(p_payload->>'classification','') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'test-evidence/v2' then return jsonb_typeof(p_payload->'row_id')='number' and jsonb_typeof(p_payload->'test_no')='number' and jsonb_typeof(p_payload->'actual')='object' and jsonb_typeof(p_payload->'expected')='object' and jsonb_typeof(p_payload->'comparison_passed')='boolean' and coalesce(p_payload->>'artifact_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'artifact_git_blob','') ~ '^[0-9a-f]{40}$' and private.fn_lf_try_timestamptz(p_payload->>'executed_at') is not null;
    when 'validation-exemption-governance/v1' then return p_payload->>'decision'='APPROVED' and nullif(p_payload->>'event_type','') is not null and coalesce(p_payload->>'exemption_sha256','') ~ '^[0-9a-f]{64}$' and nullif(p_payload->>'execution_id','') is not null;
    when 'event-contract-baseline/v3' then return jsonb_typeof(p_payload->'contract_count')='number' and coalesce(p_payload->>'registry_sha256','') ~ '^[0-9a-f]{64}$' and jsonb_typeof(p_payload->'contract_versions')='object' and private.fn_lf_try_timestamptz(p_payload->>'approved_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'artifact-repository-sync/v3' then return jsonb_typeof(p_payload->'artifact_id')='number' and nullif(p_payload->>'relative_path','') is not null and coalesce(p_payload->>'previous_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'repository_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'artifact_git_blob','') ~ '^[0-9a-f]{40}$' and coalesce(p_payload->>'merge_commit_sha','') ~ '^[0-9a-f]{40}$' and jsonb_typeof(p_payload->'workflow_run_id')='number' and jsonb_typeof(p_payload->'repository_sync_run_id')='number' and private.fn_lf_try_timestamptz(p_payload->>'synced_at') is not null and nullif(p_payload->>'execution_id','') is not null;

    when 'semantic-resolution/v1' then
      return p_payload->>'evidence_schema_version'='semantic-resolution/v1'
        and (p_payload - array['evidence_schema_version','final_normalized','trace']) = '{}'::jsonb
        and jsonb_typeof(p_payload->'final_normalized')='object'
        and ((p_payload->'final_normalized') - array['subject_ref','property_path','operation','final_value_or_ref','resolution_type','authority_refs','evidence_refs','verification_status','human_required','canonical_effect']) = '{}'::jsonb
        and ((p_payload->'trace') - array['research','alternatives','contradictions']) = '{}'::jsonb
        and jsonb_typeof(p_payload->'trace')='object'
        and not (p_payload ? 'readiness')
        and not ((p_payload->'final_normalized') ? 'readiness')
        and not ((p_payload->'trace') ? 'readiness')
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,subject_ref}','')),'') is not null
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,property_path}','')),'') is not null
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,operation}','')),'') is not null
        and ((p_payload->'final_normalized') ? 'final_value_or_ref')
        and p_payload#>'{final_normalized,final_value_or_ref}' is not null
        and p_payload#>'{final_normalized,final_value_or_ref}' <> 'null'::jsonb
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,resolution_type}','')),'') is not null
        and jsonb_typeof(p_payload#>'{final_normalized,authority_refs}')='array'
        and jsonb_typeof(p_payload#>'{final_normalized,evidence_refs}')='array'
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,verification_status}','')),'') is not null
        and jsonb_typeof(p_payload#>'{final_normalized,human_required}')='boolean'
        and ((p_payload->'final_normalized') ? 'canonical_effect')
        and jsonb_typeof(p_payload#>'{trace,research}')='array'
        and jsonb_typeof(p_payload#>'{trace,alternatives}')='array'
        and jsonb_typeof(p_payload#>'{trace,contradictions}')='array'
        and lower((p_payload->'final_normalized')::text) !~ '(buscar|revisar|investigar|recomendar|considerar)';


    when 'ig-shadow-receipt/v1' then
      return p_payload->>'evidence_schema_version'='ig-shadow-receipt/v1'
        and (p_payload - array['evidence_schema_version','current_release_ref','candidate_release_ref','current_release_sha256','candidate_release_sha256','source_snapshot_sha256','comparison','duration_ms','recorded_at'])='{}'::jsonb
        and nullif(btrim(coalesce(p_payload->>'current_release_ref','')),'') is not null
        and nullif(btrim(coalesce(p_payload->>'candidate_release_ref','')),'') is not null
        and coalesce(p_payload->>'current_release_sha256','') ~ '^[0-9a-f]{64}$'
        and coalesce(p_payload->>'candidate_release_sha256','') ~ '^[0-9a-f]{64}$'
        and coalesce(p_payload->>'source_snapshot_sha256','') ~ '^[0-9a-f]{64}$'
        and jsonb_typeof(p_payload->'comparison')='object'
        and ((p_payload->'comparison') - array['result','method_version','current_output_sha256','candidate_output_sha256','difference_count'])='{}'::jsonb
        and p_payload#>>'{comparison,result}' in ('MATCH','MISMATCH','INCONCLUSIVE')
        and nullif(btrim(coalesce(p_payload#>>'{comparison,method_version}','')),'') is not null
        and coalesce(p_payload#>>'{comparison,current_output_sha256}','') ~ '^[0-9a-f]{64}$'
        and coalesce(p_payload#>>'{comparison,candidate_output_sha256}','') ~ '^[0-9a-f]{64}$'
        and jsonb_typeof(p_payload#>'{comparison,difference_count}')='number'
        and (p_payload#>>'{comparison,difference_count}')::numeric >= 0
        and (p_payload#>>'{comparison,difference_count}')::numeric = trunc((p_payload#>>'{comparison,difference_count}')::numeric)
        and (p_payload#>>'{comparison,result}' <> 'MATCH'
             or ((p_payload#>>'{comparison,current_output_sha256}')=(p_payload#>>'{comparison,candidate_output_sha256}')
                 and (p_payload#>>'{comparison,difference_count}')::numeric=0))
        and (p_payload#>>'{comparison,result}' <> 'MISMATCH'
             or ((p_payload#>>'{comparison,current_output_sha256}')<>(p_payload#>>'{comparison,candidate_output_sha256}')
                 and (p_payload#>>'{comparison,difference_count}')::numeric>0))
        and jsonb_typeof(p_payload->'duration_ms')='number'
        and (p_payload->>'duration_ms')::numeric >= 0
        and private.fn_lf_try_timestamptz(p_payload->>'recorded_at') is not null;

    when 'LF_NUCLEO_RULE_REQUEST_V1' then
      return p_payload->>'schema_version'='LF_NUCLEO_RULE_REQUEST_V1'
        and (p_payload - array['schema_version','op','regla','expected_version','expected_hash','payload'])='{}'::jsonb
        and p_payload->>'op' in ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar','implementacion_registrar')
        and jsonb_typeof(p_payload->'regla')='string'
        and p_payload->>'regla' ~ '^[A-Z][A-Z0-9_-]{1,159}$'
        and jsonb_typeof(p_payload->'expected_version')='number'
        and p_payload->>'expected_version' ~ '^(0|[1-9][0-9]{0,8})$'
        and ((p_payload->>'expected_version'='0' and p_payload->'expected_hash'='null'::jsonb)
             or (p_payload->>'expected_version'<>'0' and p_payload->>'expected_hash' ~ '^[0-9a-f]{64}$'))
        and jsonb_typeof(p_payload->'payload')='object'
        and case p_payload->>'op'
          when 'proponer' then p_payload#>>'{payload,codigo}'=p_payload->>'regla'
          when 'modulo_proponer' then ((p_payload->'payload') - array['proponente','nodos','ficha','contratos'])='{}'::jsonb
            and coalesce(p_payload#>>'{payload,proponente}','') ~ '^PERFIL-[A-Z0-9-]{1,79}$'
            and jsonb_typeof(p_payload#>'{payload,ficha}')='object'
            and jsonb_typeof(coalesce(p_payload#>'{payload,ficha,externos}','{}'))='object'
            and jsonb_typeof(coalesce(p_payload#>'{payload,contratos}','[]'))='array'
            and not exists(select 1 from jsonb_array_elements(coalesce(p_payload#>'{payload,contratos}','[]')) c(v)
              where jsonb_typeof(c.v) is distinct from 'object' or (c.v - array['codigo','entrega','recibe','que','si_falla','fuentes'])<>'{}'::jsonb)
            and jsonb_typeof(coalesce(p_payload#>'{payload,nodos}','[]'))='array'
            and not exists(select 1 from jsonb_array_elements(coalesce(p_payload#>'{payload,nodos}','[]')) n(v)
              where jsonb_typeof(n.v) is distinct from 'object' or (n.v - array['codigo','padre','nivel','nota'])<>'{}'::jsonb
              or coalesce(n.v->>'codigo','') !~ '^[A-Z][A-Z0-9_]{1,79}$' or coalesce(n.v->>'padre','') !~ '^[A-Z][A-Z0-9_]{1,79}$'
              or coalesce(n.v->>'nivel','') not in ('AMBITO','MODULO') or btrim(coalesce(n.v->>'nota',''))='')
          when 'implementacion_registrar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['nodos','evento','entorno','revision','evidencia_ref','ocurrido_en'])='{}'::jsonb
            and jsonb_typeof(p_payload#>'{payload,nodos}')='array'
            and not exists(select 1 from jsonb_array_elements(case when jsonb_typeof(p_payload#>'{payload,nodos}')='array' then p_payload#>'{payload,nodos}' else '[]' end) n(v) where jsonb_typeof(n.v) is distinct from 'string')
            and not exists(select 1 from unnest(array['evento','entorno','revision','evidencia_ref','ocurrido_en']) k
              where jsonb_typeof(p_payload->'payload'->k) is distinct from 'string')
          when 'modulo_aprobar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['perfil','ejecucion'])='{}'::jsonb
            and coalesce(p_payload#>>'{payload,perfil}','') ~ '^PERFIL-[A-Z0-9-]{1,79}$'
            and coalesce(p_payload#>>'{payload,ejecucion}','') ~ '^[A-Z][A-Z0-9_-]{4,159}$'
          when 'promover' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['decision'])='{}'::jsonb
            and (not ((p_payload->'payload') ? 'decision') or p_payload#>'{payload,decision}'='null'::jsonb
              or (jsonb_typeof(p_payload#>'{payload,decision}')='object'
               and ((p_payload#>'{payload,decision}') - array['autoridad','decision','motivo'])='{}'::jsonb
               and p_payload#>>'{payload,decision,decision}' in ('APROBAR','RECHAZAR')
               and length(btrim(p_payload#>>'{payload,decision,autoridad}'))>0
               and length(btrim(p_payload#>>'{payload,decision,motivo}'))>=10))
          when 'juzgar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['regla','hash_evaluado','veredicto','puntajes','juez','modo','revisor_es_productor','llamadas_modelo','evidencia_ref','aprobacion_perfil'])='{}'::jsonb
            and (not ((p_payload->'payload') ? 'aprobacion_perfil') or (
              p_payload#>>'{payload,veredicto}'='PASS'
              and jsonb_typeof(p_payload#>'{payload,aprobacion_perfil}')='object'
              and ((p_payload#>'{payload,aprobacion_perfil}') - array['perfil','ejecucion'])='{}'::jsonb
              and jsonb_typeof(p_payload#>'{payload,aprobacion_perfil,perfil}')='string'
              and p_payload#>>'{payload,aprobacion_perfil,perfil}' ~ '^PERFIL-[A-Z0-9-]{1,79}$'
              and jsonb_typeof(p_payload#>'{payload,aprobacion_perfil,ejecucion}')='string'
              and p_payload#>>'{payload,aprobacion_perfil,ejecucion}' ~ '^[A-Z][A-Z0-9_-]{4,159}$'))
            and ((p_payload->'payload') ?& array['regla','hash_evaluado','veredicto','puntajes','juez','modo','revisor_es_productor','llamadas_modelo','evidencia_ref'])
            and p_payload#>>'{payload,regla}'=p_payload->>'regla'
            and p_payload#>>'{payload,hash_evaluado}' ~ '^[0-9a-f]{64}$'
            and p_payload#>>'{payload,veredicto}' in ('PASS','DEVOLVER')
            and jsonb_typeof(p_payload#>'{payload,puntajes}')='object'
            and jsonb_typeof(p_payload#>'{payload,juez}')='string'
            and p_payload#>>'{payload,juez}' ~ '^[A-Z][A-Z0-9_-]{1,79}$'
            and p_payload#>>'{payload,modo}'='CONTEXTO_ACTUAL'
            and p_payload#>'{payload,revisor_es_productor}'='true'::jsonb
            and jsonb_typeof(p_payload#>'{payload,llamadas_modelo}')='number'
            and p_payload#>>'{payload,llamadas_modelo}'='0'
            and jsonb_typeof(p_payload#>'{payload,evidencia_ref}')='string'
            and length(btrim(p_payload#>>'{payload,evidencia_ref}'))>=5
            and not exists(select 1 from jsonb_each(p_payload#>'{payload,puntajes}') j(k,v)
               where jsonb_typeof(j.v) is distinct from 'object'
               or jsonb_typeof(j.v->'puntaje') is distinct from 'number'
               or (j.v->>'puntaje')::numeric not between 0 and 1
               or ((j.v->>'puntaje')::numeric<1 and length(btrim(coalesce(j.v->>'observacion','')))<10))
          when 'deprecar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['autoridad','motivo'])='{}'::jsonb
            and length(btrim(p_payload#>>'{payload,autoridad}'))>0
            and length(btrim(p_payload#>>'{payload,motivo}'))>=10
          else false end;
    when 'nucleo-rule-governed-receipt/v1' then
      return p_payload->>'evidence_schema_version'='nucleo-rule-governed-receipt/v1'
        and (p_payload - array['evidence_schema_version','identity','op','regla','version','package_sha256','version_sha256','request_sha256','disposition','receipt_sha256'])='{}'::jsonb
        and jsonb_typeof(p_payload->'identity')='object'
        and ((p_payload->'identity') ?& array['repository','workflow_ref','workflow_sha','run_id','run_attempt','actor_id'])
        and p_payload#>>'{identity,repository}'='cristhianlujan/claude-persona-lf-patch'
        and p_payload#>>'{identity,workflow_sha}' ~ '^[0-9a-f]{40}$'
        and p_payload#>>'{identity,run_id}' ~ '^[1-9][0-9]*$'
        and p_payload#>>'{identity,run_attempt}' ~ '^[1-9][0-9]*$'
        and p_payload#>>'{identity,actor_id}' ~ '^[1-9][0-9]*$'
        and ((p_payload->>'op' in ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar','implementacion_registrar')
          and p_payload->>'regla' ~ '^[A-Z][A-Z0-9_-]{1,159}$')
          or (p_payload->>'op'='rechazo_fila' and p_payload->>'disposition'='RECHAZADA'
            and p_payload->>'version'='0' and p_payload->'regla'='null'::jsonb
            and p_payload#>>'{identity,negocio}' in ('plataforma','lf_ops','saly')
            and p_payload#>>'{identity,indice}' ~ '^[1-9][0-9]*$'))
        and jsonb_typeof(p_payload->'version')='number'
        and p_payload->>'version' ~ '^(0|[1-9][0-9]*)$'
        and ((p_payload->>'version'='0' and p_payload->'package_sha256'='null'::jsonb and p_payload->'version_sha256'='null'::jsonb)
          or (p_payload->>'version'<>'0' and p_payload->>'package_sha256' ~ '^[0-9a-f]{64}$' and p_payload->>'version_sha256' ~ '^[0-9a-f]{64}$'))
        and p_payload->>'request_sha256' ~ '^[0-9a-f]{64}$'
        and length(btrim(p_payload->>'disposition'))>0
        and p_payload->>'receipt_sha256'=encode(sha256(convert_to((p_payload-'receipt_sha256')::text,'UTF8')),'hex');
    when 'ci-run-observation/v1' then
      return coalesce(
        p_payload->>'evidence_schema_version'='ci-run-observation/v1'
        and (p_payload - ARRAY['evidence_schema_version','repository','pr','head_sha','run_id','run_attempt','workflow_ref','check_name','status','conclusion','created_at','observed_at','validation_report'])='{}'::jsonb
        and jsonb_typeof(p_payload->'repository')='string'
        and p_payload->>'repository' ~ '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'
        and jsonb_typeof(p_payload->'pr')='number' and p_payload->>'pr' ~ '^[1-9][0-9]*$'
        and jsonb_typeof(p_payload->'head_sha')='string' and p_payload->>'head_sha' ~ '^[0-9a-f]{40}$'
        and jsonb_typeof(p_payload->'run_id')='string' and p_payload->>'run_id' ~ '^[1-9][0-9]*$'
        and jsonb_typeof(p_payload->'run_attempt')='number' and p_payload->>'run_attempt' ~ '^[1-9][0-9]*$'
        and jsonb_typeof(p_payload->'workflow_ref')='string' and length(btrim(p_payload->>'workflow_ref'))>0
        and jsonb_typeof(p_payload->'check_name')='string' and length(btrim(p_payload->>'check_name'))>0
        and jsonb_typeof(p_payload->'status')='string'
        and p_payload->>'status' in ('queued','in_progress','waiting','pending','requested','completed')
        and jsonb_typeof(p_payload->'created_at')='string' and jsonb_typeof(p_payload->'observed_at')='string'
        and private.fn_lf_try_timestamptz(p_payload->>'created_at') is not null
        and private.fn_lf_try_timestamptz(p_payload->>'observed_at') >= private.fn_lf_try_timestamptz(p_payload->>'created_at')
        and ((p_payload->>'status'<>'completed' and p_payload->'conclusion'='null'::jsonb)
          or (p_payload->>'status'='completed' and jsonb_typeof(p_payload->'conclusion')='string'
            and p_payload->>'conclusion' in ('success','failure','cancelled','timed_out','action_required','neutral','skipped','stale','startup_failure')))
        and (p_payload->'validation_report'='null'::jsonb
          or (p_payload->>'status'='completed' and p_payload->>'conclusion'='failure'
            and jsonb_typeof(p_payload->'validation_report')='object'
            and p_payload#>>'{validation_report,verdict}'='FAIL'
            and jsonb_typeof(p_payload#>'{validation_report,failures}')='array'
            and jsonb_typeof(p_payload#>'{validation_report,failure_count}')='number'
            and p_payload#>>'{validation_report,failure_count}'=jsonb_array_length(p_payload#>'{validation_report,failures}')::text
            and not exists(select 1 from jsonb_array_elements(p_payload#>'{validation_report,failures}') f(v)
              where jsonb_typeof(f.v) is distinct from 'object'
                or jsonb_typeof(f.v->'domain') is distinct from 'string' or nullif(btrim(f.v->>'domain'),'') is null
                or jsonb_typeof(f.v->'code') is distinct from 'string' or nullif(btrim(f.v->>'code'),'') is null
                or (f.v ? 'action' and (jsonb_typeof(f.v->'action') is distinct from 'string' or nullif(btrim(f.v->>'action'),'') is null)))
            and (not ((p_payload->'validation_report') ? 'domains_not_run')
              or (jsonb_typeof(p_payload#>'{validation_report,domains_not_run}')='array'
                and not exists(select 1 from jsonb_array_elements(p_payload#>'{validation_report,domains_not_run}') f(v)
                  where jsonb_typeof(f.v) is distinct from 'string' or nullif(btrim(f.v#>>'{}'),'') is null)))
            and (jsonb_array_length(p_payload#>'{validation_report,failures}')>0
              or (jsonb_typeof(p_payload#>'{validation_report,domains_not_run}')='array'
                  and jsonb_array_length(p_payload#>'{validation_report,domains_not_run}')>0)))),false);
    else return false;
  end case;
exception when others then return false;
end
$function$;
RESET ROLE;
REVOKE CREATE ON SCHEMA private FROM lf_governance_owner_v3;

-- G05 pins the definition hash. Register the candidate only; qualification
-- and activation are separate governed decisions. Do not reuse the old pin.
INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
 SELECT 'VALIDATOR','live_evidence_valid',
        private.lf_validator_contract_v1('live_evidence_valid'),
        private.lf_validator_descriptor_v1('live_evidence_valid');

-- The declaration refines the material only for a bound, read-only Creator.
CREATE FUNCTION private.lf_p5_creator_read_schema_v1(p_execution_id text,p_step text,p_base text)
RETURNS text LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT CASE WHEN p_base='operational-event/v2' AND p_step IN ('operational_source','repo_matrix_read')
  AND private.lf_p5_enrolled_v1(p_execution_id)
  AND EXISTS (SELECT 1 FROM public.lf_operation_execution e
   WHERE e.execution_id=p_execution_id AND e.operation_code='CREACION_PERFIL_LF'
   AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1')
 THEN (SELECT x.value->>'p5_evidence_schema' FROM public.lf_operation_contracts c
   CROSS JOIN LATERAL jsonb_array_elements(c.allowed#>'{lifecycle,events}') x(value)
   WHERE c.operation_code='CREACION_PERFIL_LF' AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
   AND x.value->>'step_id'=p_step AND x.value->>'event_code'='STEP_EVIDENCE'
   AND x.value->>'harness_action'='PRODUCE' AND x.value->>'p5_evidence_schema'=CASE p_step
       WHEN 'operational_source' THEN 'LF_P5_CREATOR_SOURCE_V1' ELSE 'LF_P5_CREATOR_MATRIX_V1' END
   AND x.value->>'step_contract_sha256'=(private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).pin_payload#>>ARRAY['steps',p_step])
 ELSE p_base END
$$;
REVOKE ALL ON FUNCTION private.lf_p5_creator_read_schema_v1(text,text,text) FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION private.lf_p5_projection_v1(p_execution_id text, p_step text, p_component jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution; ctx jsonb; st private.lf_lifecycle_stages_v1;
 c public.lf_operation_step_contracts; reg private.lf_typed_evidence_schema_registry_v3; schema0 text;
 lim jsonb; b jsonb; pin private.lf_execution_pins_v1; plan0 jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step,'PRODUCE');
 b:=ctx#>'{harness,producer_binding}';
 SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=private.lf_step_stage_v1(e.operation_code,p_step);
 IF st.effect_stage IS DISTINCT FROM false OR ctx->>'state' IS DISTINCT FROM 'PRESENT'
 OR ctx#>'{harness,step_contract_pin_match}' IS DISTINCT FROM 'true'::jsonb
 OR NOT private.lf_p5_recorder_supported_v1(b)
 OR coalesce(b->'normative_outputs','[]'::jsonb) NOT IN ('null'::jsonb,'[]'::jsonb)
 THEN RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_CONTRACT_UNAVAILABLE'); END IF;
 SELECT * INTO STRICT c FROM public.lf_operation_step_contracts WHERE operation_code=e.operation_code
 AND step_id=p_step AND contract_code=ctx#>>'{stage,contract_code}' AND status IN ('ACTIVE','ACTIVE_ENFORCEMENT');
 SELECT CASE WHEN c.output_payload ? 'evidence_schema_version'
 THEN CASE WHEN c.output_payload->>'evidence_schema_version'=ANY(v.allowed_evidence_schemas) THEN c.output_payload->>'evidence_schema_version' END
 WHEN cardinality(v.allowed_evidence_schemas)=1 THEN v.allowed_evidence_schemas[1] END INTO STRICT schema0
 FROM private.lf_event_type_contracts_v2 v WHERE v.event_type=ctx#>>'{event,event_code}' AND v.active
 AND v.contract_sha256=ctx#>>'{event,contract_sha256}' AND v.contract_version::text=ctx#>>'{event,contract_version}';
 schema0:=private.lf_p5_creator_read_schema_v1(p_execution_id,p_step,schema0);
 SELECT * INTO STRICT reg FROM private.lf_typed_evidence_schema_registry_v3 WHERE schema_version=schema0 AND active;
 IF coalesce(reg.registry_sha256,'') !~ '^[0-9a-f]{64}$' THEN RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_CONTRACT_UNAVAILABLE'); END IF;
 lim:=private.lf_p5_limits_v1();
 IF lim IS NULL THEN RETURN private.lf_p5_fail_v1('RUNTIME_CONFIG_P5_POLICY_UNAVAILABLE'); END IF;
 -- Only public contract metadata, never manifest, previous material, recovery secrets, or SQL.
 -- A dependency whose material is not in the packet remains an explicit required reference.
 IF (SELECT count(*) FROM jsonb_path_query(coalesce(c.input_required,'[]'::jsonb),'$.** ? (@.type() == "string")'))
 > (lim#>>'{P5_MAX_REFERENCES,value}')::int THEN RETURN private.lf_p5_fail_v1('CONTEXT_BUDGET_RETRIEVAL_POLICY_P5_CONTEXT_OVERSIZE'); END IF;
 pin:=private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL');
 plan0:=private.lf_d06_validation_plan_v1(p_execution_id,p_step,'PRODUCE');
 IF pin.seq IS NULL OR plan0->>'state' IS DISTINCT FROM 'PLANNED' THEN RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_CONTRACT_UNAVAILABLE'); END IF;
 RETURN jsonb_build_object('outcome','PROJECTED','contract',jsonb_build_object('operation_revision_sha256',ctx->>'operation_revision_sha256',
 'step_contract_sha256',ctx#>>'{stage,contract_sha256}','event_contract_sha256',ctx#>>'{event,contract_sha256}',
 'context_sha256',private.lf_sha256_jsonb_v1(ctx),'rule_pin_sha256',pin.pin_sha256,'rule_package_sha256',plan0->>'package_digest',
 'purpose',c.purpose,'inputs_required',c.input_required,'required_evidence_keys',c.required_evidence_keys,
 'pass_condition',c.pass_condition,'fail_condition',c.fail_condition,'block_condition',c.block_condition,
 'evidence_schema_version',schema0,'registry_sha256',reg.registry_sha256,'schema_required_keys',reg.required_keys,
 'producer_binding_sha256',private.lf_sha256_jsonb_v1(b),'stage',st.stage),
 'component',p_component,'limits',lim,'effect_authority',false);
EXCEPTION WHEN no_data_found OR too_many_rows THEN RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_CONTRACT_UNAVAILABLE');
END $function$;

CREATE OR REPLACE FUNCTION private.lf_d06_validation_plan_v1(p_execution_id text, p_step_id text, p_event text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE ctx jsonb; st private.lf_lifecycle_stages_v1; node0 text; module0 text; schema0 text;
 at0 timestamptz:=statement_timestamp(); pin0 jsonb; pkg jsonb; moment jsonb; item jsonb;
 v record; g jsonb; groups0 jsonb; pair record; resolved jsonb; refs jsonb; disposition0 text;
 mode0 text; entry jsonb; plan0 jsonb; sets jsonb:='{"DUE":[],"SHADOW":[],"NOT_APPLICABLE":[]}';
 op0 text; step0 jsonb; step_count bigint; rules0 jsonb; verified boolean; no_rules boolean:=true;
BEGIN
 -- Discovery cannot require the very contract that a selected rule may need.
 SELECT operation_code INTO op0 FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=private.lf_step_stage_v1(op0,p_step_id);
 node0:=st.nucleo_nodo;
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 moment:=jsonb_build_object('operation_code',op0,'operation_revision_sha256',ctx->'operation_revision_sha256',
   'lifecycle_stage',st.stage,'event_contract_ref',ctx#>'{event,contract_ref}',
   'event_contract_sha256',ctx#>'{event,contract_sha256}','event_contract_version',ctx#>'{event,contract_version}',
   'effect_scope',CASE WHEN st.effect_stage THEN 'EFFECT' ELSE 'NO_EFFECT' END,'domain',ctx->'domain',
   'harness_action',p_event,'occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1');
 -- An optional module only narrows CURRENT. An absent step leaves inherited
 -- rules visible. No mapped stage means no node from which to select a rule.
 SELECT c.output_payload,count(*) OVER () INTO step0,step_count FROM public.lf_operation_step_contracts c
 WHERE c.operation_code=op0 AND c.step_id=p_step_id AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT')
 AND c.contract_code=ctx#>>'{stage,contract_code}';
 IF st.normative_basis='PINNED' THEN
   pin0:=private.lf_harness_normative_reference_readback_v1(p_execution_id,st.stage);
   IF pin0->>'state'='PINNED_REFERENCES_RESOLVED' THEN
     at0:=(pin0#>>'{manifest,at_utc}')::timestamptz;
   ELSE
     -- Inspect only the admitted references for membership. An unverifiable
     -- snapshot cannot authorize evaluation or a switch to CURRENT.
     rules0:=(private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL')).pin_payload
       #>ARRAY['normative_reference_snapshot','scopes',st.stage,'manifest','rules'];
     at0:=NULL;
   END IF;
 ELSIF st.normative_basis='CURRENT' THEN
   IF step_count=1 THEN module0:=step0->>'nucleo_nodo'; END IF;
   IF EXISTS(SELECT FROM plataforma.nucleo_nodos WHERE codigo=module0 AND padre=node0 AND codigo LIKE 'MODULO.%')
   THEN node0:=module0; END IF;
 END IF;
 IF at0 IS NOT NULL AND EXISTS(SELECT FROM plataforma.nucleo_nodos WHERE codigo=node0) THEN
   pkg:=plataforma.nucleo_consumo_paquete_v1(node0,at0,moment);
   rules0:=pkg#>'{manifest,rules}';
   IF pkg->>'status' IS DISTINCT FROM 'COMPOSED' THEN
     -- The same selector used by the composer can still identify obligations
     -- when a parameter or historical reference prevents materialization.
     SELECT jsonb_agg(jsonb_build_object('rule_code',a.regla,'revision',a.version,'disposition',a.detalle))
       INTO rules0 FROM plataforma.nucleo_aplicabilidad_current_v1(node0,at0,moment) a;
   END IF;
   IF pin0 IS NOT NULL THEN
     -- Membership is fixed at admission, even when recomposition lost a rule.
     -- Only the matching revision can supply the current moment's disposition.
     SELECT jsonb_agg(coalesce(cur.ref,admitted.ref)) INTO rules0
     FROM jsonb_array_elements(pin0#>'{manifest,rules}') admitted(ref)
     LEFT JOIN jsonb_array_elements(rules0) cur(ref)
       ON cur.ref->>'rule_code'=admitted.ref->>'rule_code' AND cur.ref->'revision'=admitted.ref->'revision';
   END IF;
 END IF;
 -- Match the condition's actual facts, never a caller or resolver prefix.
 FOR v IN
   SELECT DISTINCT r.ref,x.condicion,x.ficha,x.efecto FROM jsonb_array_elements(rules0) r(ref)
   JOIN plataforma.nucleo_regla_versiones x ON x.regla=r.ref->>'rule_code'
     AND x.version::text=r.ref->>'revision' AND x.estado='PUBLICADA'
   WHERE EXISTS(SELECT FROM jsonb_path_query(x.condicion,'$.**.hecho') f(fact)
     JOIN plataforma.nucleo_hechos h ON h.codigo=f.fact#>>'{}'
     JOIN private.lf_component_revisions_v1 c ON c.component_code=h.codigo AND c.component_type='VALIDATOR')
   ORDER BY r.ref
 LOOP
   no_rules:=false;
   item:=v.ref;
   groups0:=item->'disposition';
   IF item#>>'{disposition,reason}'='BEFORE_ENFORCEABLE_AT' THEN
     groups0:=plataforma.nucleo_aplicabilidad_grupos_v1(v.condicion,v.ficha->'aplicabilidad',moment);
   END IF;
   FOR g IN SELECT value FROM jsonb_array_elements(CASE
     WHEN jsonb_typeof(v.ficha#>'{aplicabilidad,groups}')='array' AND v.ficha#>'{aplicabilidad,groups}'<>'[]'::jsonb
     THEN v.ficha#>'{aplicabilidad,groups}' ELSE '[{"condition_path":[]}]'::jsonb END) LOOP
     IF NOT EXISTS(SELECT FROM jsonb_path_query(v.condicion#>ARRAY(SELECT jsonb_array_elements_text(g->'condition_path')),
         '$.**.hecho') f(fact) JOIN private.lf_component_revisions_v1 c
         ON c.component_type='VALIDATOR' AND c.component_code=f.fact#>>'{}')
     THEN CONTINUE; END IF;
     SELECT x->>'disposition' INTO disposition0 FROM jsonb_array_elements(groups0->'groups') x
      WHERE x->'condition_path'=g->'condition_path';
     mode0:=CASE WHEN disposition0='NOT_DUE' THEN 'NOT_APPLICABLE'
       WHEN item#>>'{disposition,reason}'='BEFORE_ENFORCEABLE_AT' THEN 'SHADOW' ELSE 'DUE' END;
     refs:='[]';
     FOR pair IN SELECT * FROM jsonb_each_text(g->'fact_resolver_refs') ORDER BY key LOOP
       BEGIN
         resolved:=private.lf_d06_validator_resolve_v1(pair.key,pair.value,st.normative_basis);
       EXCEPTION WHEN OTHERS THEN resolved:=NULL; END;
       refs:=refs||jsonb_build_array(jsonb_build_object('fact',pair.key,'ref',pair.value,'component',resolved));
     END LOOP;
     entry:=jsonb_build_object('domain',(item->>'rule_code')||'/'||(g->'condition_path')::text,
       'rule',item-'disposition','path',g->'condition_path','node',v.ficha->>'alcance',
       'disposition',disposition0,'validators',refs,'code',v.ficha->>'codigo_resultado','effect',v.efecto);
     sets:=jsonb_set(sets,ARRAY[mode0],(sets->mode0)||jsonb_build_array(entry));
   END LOOP;
 END LOOP;
 -- Contract, schema and replay checks are requirements of executable groups
 -- only. Missing evidence in a shadow must never become a required failure.
 IF sets->'DUE'<>'[]'::jsonb OR sets->'SHADOW'<>'[]'::jsonb THEN
   SELECT CASE WHEN step0 ? 'evidence_schema_version' THEN
     CASE WHEN (step0->>'evidence_schema_version')=ANY(e.allowed_evidence_schemas)
       THEN step0->>'evidence_schema_version' END
     WHEN cardinality(e.allowed_evidence_schemas)=1 THEN e.allowed_evidence_schemas[1] END
   INTO schema0 FROM private.lf_event_type_contracts_v2 e
   WHERE e.event_type=ctx#>>'{event,event_code}' AND e.active AND e.contract_sha256=ctx#>>'{event,contract_sha256}'
     AND e.contract_version::text=ctx#>>'{event,contract_version}';
   IF p_event='PRODUCE' THEN
     schema0:=private.lf_p5_creator_read_schema_v1(p_execution_id,p_step_id,schema0);
   END IF;
   verified:=step_count=1 AND (module0 IS NULL OR module0=node0)
     AND ctx->>'state'='PRESENT' AND ctx->>'execution_id'=p_execution_id AND ctx->>'operation_code'=op0
     AND ctx#>>'{stage,lifecycle_stage}'=st.stage AND ctx#>>'{stage,step_id}'=p_step_id
     AND ctx#>>'{event,state}'='PRESENT' AND ctx#>>'{harness,lifecycle_contract_state}'='DECLARED'
     AND ctx#>>'{harness,step_contract_pin_match}' IS DISTINCT FROM 'false'
     AND pkg->>'status'='COMPOSED' AND pkg#>>'{manifest,node_ref}'=node0
     AND pkg->>'digest'=private.lf_sha256_jsonb_v1(pkg->'manifest')
     AND plataforma.nucleo_consumo_paquete_releer_v1(pkg->'manifest',pkg->>'digest')->>'status'='REPLAYABLE_REFERENCES';
   IF pin0 IS NOT NULL THEN
     verified:=verified AND pin0->>'state'='PINNED_REFERENCES_RESOLVED'
       AND ctx#>>'{harness,step_contract_pin_match}'='true'
       AND private.lf_recorder_revision_matches_v1(p_execution_id,(private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256,ctx->>'operation_revision_sha256')
       AND (SELECT jsonb_agg(r-ARRAY['applicability','disposition'] ORDER BY r->>'rule_code')
         FROM jsonb_array_elements(pin0#>'{manifest,rules}') r) IS NOT DISTINCT FROM
        (SELECT jsonb_agg(r-ARRAY['applicability','disposition'] ORDER BY r->>'rule_code')
         FROM jsonb_array_elements(pkg#>'{manifest,rules}') r);
   END IF;
   IF sets->'DUE'<>'[]'::jsonb AND (verified IS NOT TRUE OR
      EXISTS(SELECT FROM jsonb_array_elements(sets->'DUE') d WHERE d->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE') OR
      (schema0 IS NULL AND jsonb_path_exists(sets,'$.DUE[*].validators[*] ? (@.fact == "live_evidence_valid")')))
   THEN RAISE EXCEPTION 'DUE_PLAN_UNVERIFIED'; END IF;
 END IF;
 plan0:=sets||jsonb_build_object('state','PLANNED','basis',st.normative_basis,'node',node0,
   'execution_id',p_execution_id,'step_id',p_step_id,'event',p_event,'context_sha256',private.lf_sha256_jsonb_v1(ctx),
   'package_digest',pkg->>'digest','at_utc',pkg#>>'{manifest,at_utc}','pin_digest',pin0->>'digest',
   'schema',schema0,'registry_sha256',(SELECT registry_sha256 FROM private.lf_typed_evidence_schema_registry_v3
     WHERE schema_version=schema0 AND active),'effect_authority',false);
 IF no_rules THEN plan0:=plan0||'{"reason":"NO_VALIDATOR_RULES"}'::jsonb;
 ELSIF verified IS NOT TRUE AND sets->'SHADOW'<>'[]'::jsonb THEN
   plan0:=plan0||'{"reason":"SHADOW_PLAN_UNVERIFIED"}'::jsonb;
 END IF;
 RETURN plan0||jsonb_build_object('digest',private.lf_sha256_jsonb_v1(plan0));
EXCEPTION WHEN OTHERS THEN
 RETURN jsonb_build_object('state','INVALID','code','TESTING_OBLIGATIONS_LIVE_PLAN','effect_authority',false);
END $function$;

COMMIT;
