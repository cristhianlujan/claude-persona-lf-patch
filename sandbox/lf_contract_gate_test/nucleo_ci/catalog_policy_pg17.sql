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

-- SCREEN NO MATCH
SAVEPOINT screen_case;
DO $screen$
DECLARE
  ev jsonb := '{"decision":"NO_MATCH","selected_screen_code":null,"ambiguous_screen_codes":[],"material_ambiguities":[]}';
  findings jsonb := jsonb_build_array(jsonb_build_object('code','SCREEN_SEMANTIC_NO_MATCH','evidence',ev,
    'production_authorized',false,'owner_decision_required',false));
  clean jsonb := jsonb_build_object('server_validated',true,'screen_selection_findings',findings,
    'resolved_scope',jsonb_build_object('target_type','PANTALLA','resolution_status','NO_MATCH',
      'resolution_method','GOVERNED_SEMANTIC_NO_MATCH_FINDING','resolved_screen_code',null,'screen_selection_findings',findings));
  item jsonb;
  r jsonb;
BEGIN
  UPDATE lf_operation_execution SET manifest=manifest||jsonb_build_object('screen_selection_result',ev) WHERE execution_id='run';
  FOREACH item IN ARRAY ARRAY[clean,clean-'screen_selection_findings',
      jsonb_set(clean,'{resolved_scope,resolution_status}','"AMBIGUOUS"'),
      jsonb_set(clean,'{server_validated}','false'),clean #- '{resolved_scope,screen_selection_findings}'] LOOP
    UPDATE lf_operation_execution_steps SET evidence_payload=item WHERE execution_id='run' AND step_id='input_validate';
    r:=lf_profile_execution_context_admission_v1('run');
    IF item=clean AND @patched@ THEN
      IF (r->>'status'='READY' AND r#>>'{family_reuse_catalog,status}'='SKIPPED'
          AND r#>>'{family_reuse_catalog,reason}'='GOVERNED_SCREEN_NO_MATCH') IS NOT TRUE THEN
        RAISE EXCEPTION 'Expected SKIPPED for recorded NO_MATCH, got %',r;
      END IF;
    ELSIF r->>'blocking_code' IS DISTINCT FROM 'SCREEN_NOT_RESOLVED' THEN
      RAISE EXCEPTION 'Unverified screen was accepted: %',r;
    END IF;
  END LOOP;
END $screen$;
ROLLBACK TO screen_case;
RELEASE screen_case;
