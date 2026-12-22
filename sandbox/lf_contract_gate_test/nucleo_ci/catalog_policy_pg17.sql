DO $policy$
DECLARE r jsonb; failures text[]:='{}';
BEGIN
 IF NOT EXISTS (SELECT FROM lf_skill_selector_policy_v1 WHERE skill_code='INPUT_GOVERNANCE_CONTEXT_PACK'
   AND applicability_contract @> '{"context_catalog":"family_reuse_catalog","target_types":["PANTALLA","SCREEN"]}') THEN
   failures:=array_append(failures,'bootstrap');
 END IF;
 UPDATE lf_skill_selector_policy_v1 SET applicability_contract=applicability_contract-'context_catalog'
 WHERE skill_code='INPUT_GOVERNANCE_CONTEXT_PACK';
 UPDATE lf_skill_selector_policy_v1 SET applicability_contract=applicability_contract||'{"context_catalog":"family_reuse_catalog"}'::jsonb
 WHERE skill_code='SECOND';
 UPDATE lf_operation_execution_steps SET evidence_payload='{"resolved_scope":{"target_type":"PANTALLA"}}' WHERE step_id='input_validate';
 r:=lf_profile_execution_context_admission_v1('run');
 IF r#>>'{family_reuse_catalog,status}' IS DISTINCT FROM 'SKIPPED' THEN failures:=array_append(failures,'old provider still selected'); END IF;
 UPDATE lf_operation_execution_steps SET evidence_payload='{"resolved_scope":{"target_type":"DOC"}}' WHERE step_id='input_validate';
 r:=lf_profile_execution_context_admission_v1('run');
 IF r->>'blocking_code' IS DISTINCT FROM 'SCREEN_NOT_RESOLVED' THEN failures:=array_append(failures,'DOC not routed'); END IF;
 UPDATE lf_skill_selector_policy_v1 SET enabled=false WHERE skill_code='SECOND';
 UPDATE lf_operation_execution_steps SET evidence_payload='{"resolved_scope":{"target_type":"MODULE"}}' WHERE step_id='input_validate';
 r:=lf_profile_execution_context_admission_v1('run');
 IF r->>'blocking_code' IS DISTINCT FROM 'SCREEN_NOT_RESOLVED' THEN failures:=array_append(failures,'inactive provider allowed skip'); END IF;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION 'Review catalog selection %',failures; END IF;
END $policy$;
