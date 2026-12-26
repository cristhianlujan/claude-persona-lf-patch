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
  ('private.lf_p5_projection_v1(text,text,jsonb)','4b9ff72adfe5ce8a44b916cad2c28a1e85462abeda6124da680186c34a31ea65'),
  ('private.lf_d06_validation_run_v1(text,text,text,jsonb,jsonb)','d2fc641deb54a0b3d6fcd3357d981cccd2305131215a3a9364135219037425bd'),
  ('public.lf_harness_agent_result_v1(text,text,text,jsonb,jsonb)','3d90828b2d32eb1cede0c099f650c16e571530d0ffb7ca8c9d4d80edff70aac4'),
  ('private.lf_validator_descriptor_v1(text)','c0a6a41392bcd9959179efe035c1282e7e8dfafb2669d971b843db711e5df4c2')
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
 next_code constant text:='CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.3';
 begin_body text;
 begin_hash text;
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
 IF EXISTS (SELECT FROM public.lf_operation_contracts WHERE operation_code=old.operation_code AND contract_code=next_code)
 THEN RAISE EXCEPTION 'P5C_CREATOR_SUCCESSOR_ALREADY_RESERVED' USING HINT='Reconcile candidate and active contract versions.'; END IF;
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
 -- The opener selects the primary contract twice. Update those exact references
 -- and bind its new definition to ADMIT in the same transaction.
 begin_body:=pg_get_functiondef('public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)'::regprocedure);
 IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
     WHERE oid='public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)'::regprocedure)
      IS DISTINCT FROM '04ed0d7b5095af5e09d00e782250455a5bc909bc68741a939ff210e1d2d01ffc'
 OR (length(begin_body)-length(replace(begin_body,old.contract_code,'')))<>2*length(old.contract_code)
 OR old.allowed#>>'{lifecycle,events,0,step_id}' IS DISTINCT FROM 'init_execution'
 THEN RAISE EXCEPTION 'P5C_CREATOR_BEGIN_DRIFT'; END IF;
 EXECUTE replace(begin_body,old.contract_code,next_code);
 begin_hash:=encode(sha256(convert_to(pg_get_functiondef(
    'public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)'::regprocedure),'UTF8')),'hex');
 next_allowed:=jsonb_set(old.allowed,'{lifecycle,events}',old.allowed#>'{lifecycle,events}'||bindings);
 next_allowed:=jsonb_set(next_allowed,'{lifecycle,events,0,producer_definition_sha256}',to_jsonb(begin_hash),false);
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
-- The existing append-only registry authorizes the Train writer directly.
-- The protected v3 function is the sole implementation of its existing schemas.
DO $scope$
BEGIN
 IF private.fn_governance_role_separation_v7_valid() IS NOT TRUE
 OR NOT has_table_privilege(current_user,'private.lf_typed_evidence_schema_registry_v3','INSERT')
 OR NOT pg_has_role(current_user,'lf_governance_owner_v3','MEMBER')
 THEN RAISE EXCEPTION 'P5C_G05_WRITER_INVALID'; END IF;
 IF EXISTS (SELECT FROM private.lf_component_activations_v1 WHERE component_type='VALIDATOR' AND component_code='live_evidence_valid')
 THEN RAISE EXCEPTION 'P5C_G05_PRIOR_ACTIVATION_INVALID'; END IF;
END $scope$;
WITH schemas(schema_version,required_keys,description) AS (VALUES
 ('LF_P5_CREATOR_SOURCE_V1',ARRAY['source_read','step_result','blocking_codes','assertions_checked'],'P5 Creator operational source read'),
 ('LF_P5_CREATOR_MATRIX_V1',ARRAY['matriz_repos_lf_yaml_read','step_result','blocking_codes','assertions_checked'],'P5 Creator repository matrix read'))
INSERT INTO private.lf_typed_evidence_schema_registry_v3(schema_version,validator_version,required_keys,description,active,registry_sha256,registered_by_execution_id)
SELECT schema_version,'v4.p5c.1',required_keys,description,true,
 encode(sha256(convert_to(jsonb_build_object('schema_version',schema_version,'validator_version','v4.p5c.1',
 'required_keys',to_jsonb(required_keys),'description',description,'active',true)::text,'UTF8')),'hex'),
 current_setting('lf.p5c_read_migration')
FROM schemas;

CREATE FUNCTION private.lf_g05_evidence_valid_v4(p_schema text, p_payload jsonb)
RETURNS boolean LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $function$
DECLARE r private.lf_typed_evidence_schema_registry_v3%ROWTYPE;
BEGIN
 IF p_schema IS NULL THEN RETURN false; END IF;
 IF p_schema NOT IN ('LF_P5_CREATOR_SOURCE_V1','LF_P5_CREATOR_MATRIX_V1')
 THEN RETURN private.fn_lf_typed_evidence_payload_valid_v3(p_schema,p_payload); END IF;
 SELECT * INTO r FROM private.lf_typed_evidence_schema_registry_v3 WHERE schema_version=p_schema AND active;
 IF NOT FOUND OR r.validator_version IS DISTINCT FROM 'v4.p5c.1'
 OR r.registry_sha256 IS DISTINCT FROM encode(sha256(convert_to(jsonb_build_object('schema_version',r.schema_version,
  'validator_version',r.validator_version,'required_keys',to_jsonb(r.required_keys),'description',r.description,'active',true)::text,'UTF8')),'hex')
 OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object' OR NOT (p_payload ?& r.required_keys)
 THEN RETURN false; END IF;
 CASE p_schema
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
        and p_payload#>>'{matriz_repos_lf_yaml_read,github_blob_sha}' ~ '^[0-9a-f]{40}$'

        and p_payload#>>'{matriz_repos_lf_yaml_read,github_matrix_ref}' ~ '^github://[^@]+@[0-9a-f]{40}/gobernanza/repositorios/matriz_repos_lf[.]yaml$',false);
    ELSE RETURN false;
 END CASE;
EXCEPTION WHEN data_exception THEN RETURN false;
END $function$;
REVOKE ALL ON FUNCTION private.lf_g05_evidence_valid_v4(text,jsonb) FROM PUBLIC,anon,authenticated;

-- P5 and D06 share a single versioned entry point. The public receiver
-- still checks the exact packet, schema, lease and transition before recording.
CREATE OR REPLACE FUNCTION private.lf_validator_descriptor_v1(p_code text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT jsonb_build_object('interface','LF_DETERMINISTIC_VALIDATOR_V1','fact',p_code,
   'signature',v.signature,'definition_sha256',encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex'))
 FROM (VALUES
   ('live_evidence_valid','private.lf_g05_evidence_valid_v4(text,jsonb)','boolean'::regtype),
   ('live_transition_valid','public.lf_execution_step_transition_check_v1(text,text,text,jsonb)','jsonb'::regtype),
   ('live_step_pin_valid','public.lf_execution_stage_context_v1(text,text,text)','jsonb'::regtype),
   ('required_skills_completed','private.lf_profile_required_skills_completed_v1(text)','boolean'::regtype),
   ('child_operations_closed','private.lf_profile_open_child_operations_v1(text)','jsonb'::regtype)
 ) v(fact,signature,return_type)
 JOIN pg_proc p ON p.oid=to_regprocedure(v.signature) AND p.prokind='f' AND p.prorettype=v.return_type
 WHERE v.fact=p_code
$function$;

CREATE OR REPLACE FUNCTION private.lf_d06_validation_run_v1(p_execution_id text, p_step_id text, p_event text, p_payload jsonb, p_structural jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE plan0 jsonb; ctx jsonb; mode0 text; entry jsonb; validator jsonb; fact text; ok boolean;
 facts0 jsonb; rule0 jsonb; result0 jsonb; condition0 jsonb; domain0 text; code0 text;
 action0 text; decision0 text; domains0 jsonb; failures0 jsonb; missing0 jsonb; reports jsonb:='{}';
 unavailable constant text:='TESTING_OBLIGATIONS_LIVE_UNAVAILABLE';
 invalid constant text:='TESTING_OBLIGATIONS_LIVE_PLAN';
BEGIN
 plan0:=private.lf_d06_validation_plan_v1(p_execution_id,p_step_id,p_event);
 IF plan0->>'state' IS DISTINCT FROM 'PLANNED'
 OR plan0->>'digest' IS DISTINCT FROM private.lf_sha256_jsonb_v1(plan0-'digest') THEN
   plan0:=plan0||'{"DUE":[{"domain":"plan"}],"SHADOW":[]}'::jsonb;
 ELSIF plan0->'DUE'='[]'::jsonb AND plan0->'SHADOW'='[]'::jsonb THEN
   RETURN jsonb_build_object('state','SKIPPED','reason',coalesce(plan0->>'reason','NOT_APPLICABLE'),
     'plan',plan0,'decision','PRESERVE','validation_report',NULL,'effect_authority',false);
 END IF;
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 FOREACH mode0 IN ARRAY ARRAY['DUE','SHADOW'] LOOP
   domains0:='{}'; failures0:='[]'; missing0:='[]';
   FOR entry IN SELECT value FROM jsonb_array_elements(plan0->mode0) LOOP
     domain0:=entry->>'domain'; code0:=NULL; facts0:='{}'; rule0:=entry->'rule';
     BEGIN
       IF plan0->>'reason'='SHADOW_PLAN_UNVERIFIED' OR entry->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE'
       OR coalesce(jsonb_array_length(entry->'validators'),0)=0
       OR plan0->>'context_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(ctx) THEN code0:=invalid; END IF;
       FOR validator IN SELECT value FROM jsonb_array_elements(entry->'validators') WHERE code0 IS NULL LOOP
         fact:=validator->>'fact'; ok:=NULL;
         BEGIN
           IF validator#>>'{component,implementation,interface}'='LF_DETERMINISTIC_VALIDATOR_V1'
           AND validator#>>'{component,implementation,fact}'=fact THEN
             CASE fact
             WHEN 'live_evidence_valid' THEN
               IF plan0->>'registry_sha256' ~ '^[0-9a-f]{64}$' THEN
                 ok:=coalesce(private.lf_g05_evidence_valid_v4(plan0->>'schema',p_payload),false);
               END IF;
             WHEN 'live_transition_valid' THEN
               -- Reuse the exact result already obtained by the official gate.
               ok:=(p_structural->>'decision' IN ('ALLOW','ALLOW_WITH_UNDETERMINED','ALLOW_NORMATIVE_NODE_UNDECLARED')
                   AND p_structural->'codes'='[]'::jsonb);
             WHEN 'live_step_pin_valid' THEN
               ok:=ctx#>'{harness,step_contract_pin_match}'='true'::jsonb;
             WHEN 'required_skills_completed' THEN
               -- Server tables only; neither the payload nor the caller is read.
               ok:=private.lf_profile_required_skills_completed_v1(p_execution_id);
             WHEN 'child_operations_closed' THEN
               ok:=private.lf_profile_open_child_operations_v1(p_execution_id)='[]'::jsonb;
             ELSE ok:=NULL;
             END CASE;
           END IF;
           IF ok IS NULL THEN code0:=unavailable;
           ELSE facts0:=facts0||jsonb_build_object(fact,ok); END IF;
         EXCEPTION WHEN OTHERS THEN code0:='TESTING_OBLIGATIONS_LIVE_ERROR'; END;
       END LOOP;
       IF code0 IS NULL THEN
         IF entry->'path'='[]'::jsonb THEN
           result0:=plataforma.nucleo_evaluacion_historica_v1(rule0->>'rule_code',(rule0->>'revision')::int,
             rule0->>'digest',rule0->'parameter_refs',facts0);
           ok:=CASE WHEN result0->>'status'='HISTORICAL_EVALUATED' THEN (result0->>'result')::boolean END;
         ELSE
           -- Use the official parameter substitution on each disjoint OR group.
           condition0:=(plataforma.nucleo_detalle_historico_v1(rule0->>'rule_code',
             (rule0->>'revision')::int,rule0->>'digest')->'condition')#>ARRAY(SELECT jsonb_array_elements_text(entry->'path'));
           condition0:=plataforma.nucleo_condicion_parametros_fijados_v1(condition0,rule0->'parameter_refs');
           ok:=plataforma.nucleo_eval_v1(condition0,facts0)::boolean;
         END IF;
         IF ok IS NULL THEN code0:=invalid;
         ELSIF ok THEN code0:=coalesce(entry->>'code',invalid); END IF;
       END IF;
     EXCEPTION WHEN OTHERS THEN code0:='TESTING_OBLIGATIONS_LIVE_ERROR'; END;
     IF code0 IS NOT NULL THEN
       SELECT accion INTO action0 FROM plataforma.nucleo_errores WHERE codigo=code0;
       IF nullif(btrim(action0),'') IS NULL THEN
         code0:=unavailable;
         SELECT accion INTO STRICT action0 FROM plataforma.nucleo_errores WHERE codigo=code0;
       END IF;
       IF code0 IN (unavailable,invalid,'TESTING_OBLIGATIONS_LIVE_ERROR') THEN
         missing0:=missing0||to_jsonb(domain0);
       END IF;
       failures0:=failures0||jsonb_build_array(jsonb_build_object('domain',domain0,'code',code0,
         'action',action0,'detail',jsonb_build_object('action',action0)));
       IF mode0='DUE' THEN
         -- No passive wait: only P3b owns the bounded reconsultation port.
         decision0:=CASE WHEN decision0='BLOQUEAR' OR entry->>'effect'='BLOQUEAR'
           OR code0 IN (invalid,unavailable,'TESTING_OBLIGATIONS_LIVE_ERROR') THEN 'BLOQUEAR' ELSE 'CORREGIR' END;
       END IF;
     END IF;
     domains0:=domains0||jsonb_build_object(domain0,CASE WHEN code0 IS NULL THEN 'PASS' ELSE 'FAIL' END);
   END LOOP;
   reports:=reports||jsonb_build_object(mode0,jsonb_build_object('schema_version','lf-validation-report/v1',
     'name','d06-live-'||lower(mode0),'domains',domains0,'failures',failures0,
     'failure_count',jsonb_array_length(failures0),'domains_not_run',missing0,
     'verdict',CASE WHEN failures0='[]'::jsonb THEN 'PASS' ELSE 'FAIL' END));
 END LOOP;
 RETURN jsonb_build_object('plan',plan0,'input_sha256',private.lf_sha256_jsonb_v1(coalesce(p_payload,'null')),
   'structural_sha256',private.lf_sha256_jsonb_v1(p_structural),'validation_report',reports->'DUE',
   'shadow_report',reports->'SHADOW','decision',coalesce(decision0,'PRESERVE'),'effect_authority',false);
END $function$;

CREATE OR REPLACE FUNCTION public.lf_harness_agent_result_v1(p_execution_id text, p_lane text, p_owner text, p_caller jsonb, p_result jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution; p private.lf_execution_pins_v1; old private.lf_execution_pins_v1;
 owner0 private.lf_execution_pins_v1; d private.lf_harness_dispatch_v1; s public.lf_operation_execution_steps;
 t private.lf_execution_transition_receipts_v1; b jsonb; material jsonb; rep jsonb;
 r jsonb; live0 jsonb; structural jsonb; context0 jsonb; occurrence0 jsonb; pre jsonb; decided jsonb; ref0 text;
 projection jsonb; digest0 text; receipt jsonb; id0 text; step0 text; gate0 jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 owner0:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
 IF e.execution_id IS NULL OR NOT private.lf_p5_caller_v1(e,p_caller) OR NOT private.lf_p5_enrolled_v1(p_execution_id)
 OR owner0.pin_key IS DISTINCT FROM p_lane OR owner0.pin_payload->>'owner' IS DISTINCT FROM p_owner
 THEN RETURN private.lf_p5_fail_v1('GOVERNANCE_APPROVAL_P5_RECEIVER_AUTH'); END IF;
 rep:='{"schema_version":"lf-validation-report/v1","name":"p5-receiver","verdict":"PASS","domains":{},"failures":[],"failure_count":0,"domains_not_run":["cognitive"]}';
 id0:=p_result#>>'{binding,dispatch_id}';
 IF coalesce(id0,'') !~ '^[1-9][0-9]{0,18}$' THEN RETURN private.lf_p5_fail_v1('API_DATA_CONTRACT_P5_PACKET_MISMATCH'); END IF;
 p:=private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT','p5b:claim:'||id0);
 IF p.seq IS NULL OR p.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(p.pin_payload)
 THEN RETURN private.lf_p5_fail_v1('API_DATA_CONTRACT_P5_PACKET_MISMATCH'); END IF;
 b:=p.pin_payload->'binding'; step0:=b->>'step_id'; material:=p_result->'material';
 IF jsonb_typeof(p_result) IS DISTINCT FROM 'object' OR p_result->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_AGENT_RESULT_V1'
 OR p_result-'schema_version'-'binding'-'packet_sha256'-'material'-'material_sha256'<>'{}'
 OR p_result->'binding' IS DISTINCT FROM b OR p_result->>'packet_sha256' IS DISTINCT FROM p.pin_sha256
 THEN rep:=private.lf_agent_report_add_v1(rep,'binding','API_DATA_CONTRACT_P5_PACKET_MISMATCH');
 ELSE rep:=jsonb_set(rep,'{domains,binding}','"PASS"',true); END IF;
 IF jsonb_typeof(material) IS DISTINCT FROM 'object' OR octet_length(material::text)>(p.pin_payload#>>'{limits,P5_RESULT_MAX_BYTES,value}')::int
 THEN rep:=private.lf_agent_report_add_v1(rep,'size','CONTEXT_BUDGET_RETRIEVAL_POLICY_P5_CONTEXT_OVERSIZE');
 ELSE
  BEGIN digest0:=private.lf_canonical_sha256_v1(material);
  EXCEPTION WHEN OTHERS THEN digest0:=NULL; END;
  IF digest0 IS NULL OR digest0 IS DISTINCT FROM p_result->>'material_sha256' THEN rep:=private.lf_agent_report_add_v1(rep,'digest','API_DATA_CONTRACT_P5_RESULT_DIGEST');
  ELSE rep:=jsonb_set(rep,'{domains,digest}','"PASS"',true); END IF;
 END IF;
 SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_execution_id AND dispatch_id::text=id0 FOR UPDATE;
 old:=private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT','p5b:consumed:'||id0);
 IF old.seq IS NOT NULL THEN
  -- Replay the exact consumed material even after the lease and execution completed.
  SELECT * INTO s FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id AND step_id=step0;
  IF rep->>'verdict'='PASS' AND old.pin_sha256=private.lf_canonical_sha256_v1(old.pin_payload)
   AND old.pin_payload->>'packet_sha256'=p.pin_sha256 AND old.pin_payload->>'material_sha256'=digest0
   AND d.status='DONE' AND s.evidence_ref=old.pin_payload->>'evidence_ref'
   AND private.lf_step_is_clean_v1(e.operation_code,step0,s.status)
   AND private.lf_sha256_jsonb_v1(to_jsonb(s))=old.pin_payload->>'recorder_row_sha256'
   AND EXISTS(SELECT FROM private.lf_execution_transition_receipts_v1 x WHERE x.execution_id=p_execution_id
    AND x.step_id=step0 AND x.receipt_sha256=old.pin_payload->>'transition_receipt_sha256'
    AND x.receipt_sha256=private.lf_sha256_jsonb_v1(x.decision_material))
  THEN RETURN old.pin_payload||jsonb_build_object('receipt_sha256',old.pin_sha256,'replay',true); END IF;
  RETURN private.lf_p5_fail_v1('AUDIT_P5_READBACK_REQUIRED')||jsonb_build_object('validation_report',rep);
 END IF;
 IF d.status IS DISTINCT FROM 'CLAIMED' OR d.lane IS DISTINCT FROM p_lane OR d.claimed_by IS DISTINCT FROM p_owner
 OR d.cursor_step IS DISTINCT FROM step0 OR e.status IS DISTINCT FROM 'IN_PROGRESS'
 OR private.lf_execution_cursor_v1(p_execution_id)->>'next_step' IS DISTINCT FROM step0
 OR e.lease_owner IS DISTINCT FROM b->>'lease_owner' OR e.lease_fence::text IS DISTINCT FROM b->>'lease_fence'
 OR e.lease_expires_at IS NULL OR e.lease_expires_at<=clock_timestamp() OR e.lease_expires_at IS DISTINCT FROM (b->>'lease_expires_at')::timestamptz
 THEN rep:=private.lf_agent_report_add_v1(rep,'fence','FRESHNESS_INVALIDATION_P5_FENCE_STALE');
 ELSE rep:=jsonb_set(rep,'{domains,fence}','"PASS"',true); END IF;
 r:=public.lf_harness_agent_resolve_v1(p_execution_id,p_lane,p_owner,p_caller);
 projection:=private.lf_p5_projection_v1(p_execution_id,step0,r->'component');
 IF r->>'outcome'<>'RESOLVED' OR projection->>'outcome' IS DISTINCT FROM 'PROJECTED'
 OR ((projection->'contract')-'rule_package_sha256'::text) IS DISTINCT FROM ((p.pin_payload->'contract')-'rule_package_sha256'::text)
 OR projection->'limits' IS DISTINCT FROM p.pin_payload->'limits'
 OR r->'component' IS DISTINCT FROM p.pin_payload->'component'
 THEN rep:=private.lf_agent_report_add_v1(rep,'contract','DEPENDENCIES_P5_CONTRACT_UNAVAILABLE');
 ELSE rep:=jsonb_set(rep,'{domains,contract}','"PASS"',true); END IF;
 IF (CASE WHEN jsonb_typeof(material)='object' AND octet_length(material::text)<=(p.pin_payload#>>'{limits,P5_RESULT_MAX_BYTES,value}')::int THEN private.lf_g05_evidence_valid_v4(p.pin_payload#>>'{contract,evidence_schema_version}',material) ELSE false END) IS NOT TRUE
 THEN rep:=private.lf_agent_report_add_v1(rep,'g05','API_DATA_CONTRACT_P5_G05_INVALID');
 ELSE rep:=jsonb_set(rep,'{domains,g05}','"PASS"',true); END IF;
 -- All independent deterministic failures precede any operation registrar or semantic judgment.
 structural:=public.lf_execution_step_transition_check_v1(p_execution_id,step0,'PRODUCE','{}');
 live0:=private.lf_d06_validation_run_v1(p_execution_id,step0,'PRODUCE',material,structural);
 IF live0#>>'{validation_report,verdict}'='FAIL' THEN
  rep:=rep||jsonb_build_object('verdict','FAIL','domains',(rep->'domains')||(live0#>'{validation_report,domains}'),
   'failures',(rep->'failures')||(live0#>'{validation_report,failures}'),
   'failure_count',(rep->>'failure_count')::integer+(live0#>>'{validation_report,failure_count}')::integer);
 END IF;
 IF structural->>'decision' NOT IN ('ALLOW','ALLOW_WITH_UNDETERMINED','ALLOW_NORMATIVE_NODE_UNDECLARED')
 THEN rep:=private.lf_agent_report_add_v1(rep,'transition','GOVERNANCE_APPROVAL_P5_D06_REFUSED'); END IF;
 IF rep->>'verdict'<>'PASS' THEN RETURN private.lf_p5_fail_v1(coalesce(rep#>>'{failures,0,code}','API_DATA_CONTRACT_P5_G05_INVALID'))
  ||jsonb_build_object('validation_report',rep,'live_validation',live0,'recorder_called',false); END IF;
 occurrence0:=jsonb_build_object('authority_receipt_ref','github-oidc://'||(p_caller->>'repository')||'/actions/runs/'||(p_caller->>'run_id'),
 'request_sha256',private.lf_canonical_sha256_v1(p_result));
 pre:=public.lf_execution_transition_decide_v1(p_execution_id,step0,'PRODUCE',occurrence0,jsonb_build_object('evidence_payload',material),'{}');
 IF pre#>>'{occurrence_binding,phase}'='PREPARED' AND pre->>'decision' IN ('ALLOW','ALLOW_WITH_UNDETERMINED','ALLOW_NORMATIVE_NODE_UNDECLARED')
 THEN decided:=public.lf_execution_transition_decide_v1(p_execution_id,step0,'PRODUCE',
  occurrence0||jsonb_build_object('event_id',pre#>>'{occurrence,event_id}'),jsonb_build_object('evidence_payload',material),'{}');
 ELSE decided:=pre; END IF;
 IF decided->>'decision'='WAIT' AND coalesce(decided#>>'{d06_ci,deadline}','')<>''
 THEN RETURN jsonb_build_object('outcome','WAIT','code','GOVERNANCE_APPROVAL_P5_D06_REFUSED','deadline',decided#>>'{d06_ci,deadline}',
 'action','Reconsult exact CI subject by the published D06 server reader.','transition_receipt_sha256',decided->>'receipt_sha256','effect_authority',false); END IF;
 IF decided->>'decision' NOT IN ('ALLOW','ALLOW_WITH_UNDETERMINED','ALLOW_NORMATIVE_NODE_UNDECLARED')
 OR decided#>>'{occurrence_binding,phase}' IS DISTINCT FROM 'REUSED'
 THEN RETURN private.lf_p5_fail_v1('GOVERNANCE_APPROVAL_P5_D06_REFUSED')||jsonb_build_object('transition_receipt_sha256',decided->>'receipt_sha256','decision',decided->>'decision'); END IF;
 SELECT * INTO t FROM private.lf_execution_transition_receipts_v1 WHERE execution_id=p_execution_id AND step_id=step0
 AND receipt_sha256=decided->>'receipt_sha256' AND receipt_sha256=private.lf_sha256_jsonb_v1(decision_material);
 IF t.seq IS NULL THEN RETURN private.lf_p5_fail_v1('AUDIT_P5_READBACK_REQUIRED'); END IF;
 -- Recheck time after validation. Only the statically linked leased registrar can record.
 IF e.lease_expires_at<=clock_timestamp() THEN RETURN private.lf_p5_fail_v1('FRESHNESS_INVALIDATION_P5_FENCE_STALE'); END IF;
 ref0:=(occurrence0->>'authority_receipt_ref')||'#'||digest0;
 BEGIN
  r:=public.lf_creator_record_step_leased_v1(p_execution_id,step0,ref0,material,p_execution_id,e.lease_owner,e.lease_fence);
  IF r->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' THEN RETURN private.lf_p5_fail_v1('TESTING_OBLIGATIONS_P5_RECORDER_REFUSED')
   ||jsonb_build_object('recorder_code',r->>'code','transition_receipt_sha256',t.receipt_sha256); END IF;
  SELECT * INTO s FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id AND step_id=step0;
  IF s.evidence_ref IS DISTINCT FROM ref0 OR private.lf_step_is_clean_v1(e.operation_code,step0,s.status) IS NOT TRUE
   THEN RAISE EXCEPTION USING ERRCODE='P5004',MESSAGE='P5 recorder readback required'; END IF;
  receipt:=jsonb_build_object('outcome','CONSUMED','execution_id',p_execution_id,'step_id',step0,'dispatch_id',d.dispatch_id,
   'lease_fence',e.lease_fence,'packet_sha256',p.pin_sha256,'material_sha256',digest0,'evidence_ref',s.evidence_ref,
   'recorder_row_sha256',private.lf_sha256_jsonb_v1(to_jsonb(s)),'transition_receipt_sha256',t.receipt_sha256,
   'next_cursor',private.lf_execution_cursor_v1(p_execution_id)->>'next_step','effect_authority',false);
  UPDATE private.lf_harness_dispatch_v1 SET status='DONE',closed_at=clock_timestamp() WHERE dispatch_id=d.dispatch_id;
  PERFORM public.fn_lf_operation_release_lease_v1(p_execution_id,e.lease_owner,e.lease_fence,p_execution_id);
  INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
  VALUES(p_execution_id,'ARTIFACT','p5b:consumed:'||id0,private.lf_canonical_sha256_v1(receipt),receipt,p.stage);
  old:=private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT','p5b:consumed:'||id0);
  IF old.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(receipt) OR old.pin_payload IS DISTINCT FROM receipt
   THEN RAISE EXCEPTION USING ERRCODE='P5004',MESSAGE='P5 consumption readback required'; END IF;
 EXCEPTION WHEN SQLSTATE 'P5004' THEN RETURN private.lf_p5_fail_v1('AUDIT_P5_READBACK_REQUIRED'); END;
 -- Scheduled tick obtains the updated cursor; no new execution and no approval transfer.
 RETURN old.pin_payload||jsonb_build_object('receipt_sha256',old.pin_sha256,'replay',false);
END $function$;

DO $readback$
BEGIN
 IF private.fn_governance_role_separation_v7_valid() IS NOT TRUE
 OR (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
     WHERE oid='private.fn_lf_typed_evidence_payload_valid_v3(text,jsonb)'::regprocedure) IS DISTINCT FROM '29b260bafbda82c0d302b9b6bf9d5def3cc05d9a5ce133d45ae71386190e9e9b'
 OR private.lf_validator_descriptor_v1('live_evidence_valid')->>'signature' IS DISTINCT FROM 'private.lf_g05_evidence_valid_v4(text,jsonb)'
 THEN RAISE EXCEPTION 'P5C_G05_SHARED_VALIDATOR_READBACK_FAILED'; END IF;
END $readback$;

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
 IF schema0 IN ('LF_P5_CREATOR_SOURCE_V1','LF_P5_CREATOR_MATRIX_V1') AND NOT EXISTS (
   SELECT FROM private.lf_component_activations_v1 a JOIN private.lf_component_revisions_v1 v
    USING(component_type,component_code,revision_sha256)
   WHERE a.component_type='VALIDATOR' AND a.component_code='live_evidence_valid'
   AND v.implementation=private.lf_validator_descriptor_v1(a.component_code)
   AND private.lf_component_activation_current_v1(a.activation_id) IS TRUE
 ) THEN RETURN private.lf_p5_fail_v1('DEPENDENCIES_P5_CONTRACT_UNAVAILABLE'); END IF;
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
