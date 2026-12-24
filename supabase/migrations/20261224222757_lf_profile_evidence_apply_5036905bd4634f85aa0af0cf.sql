DO $apply$
DECLARE tr text; result jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution
 WHERE target_code ~ '^[0-9]{14}_lf_profile_evidence_apply_5036905bd4634f85aa0af0cf$' AND status='IN_PROGRESS'
 AND private.lf_profile_support_train_v1(execution_id,'EVIDENCE');
 PERFORM private.lf_profile_renewal_canary_v1('PERFIL-PROGRAMMING-ANALYSIS-LF','EXEC-SKILL-06EF142CB6A270E4','529bf8368929f55cadbacd8e0297d75351dd9de7',tr,'{"blocking_codes": [], "catch_rate": 1.0, "caught": 51, "controls": 2, "controls_rejected_wrongly": [], "invalid_cases": 51, "merge_sha": "b05b4ee91437e2cbbe3d8f5c86543f142ef0c31a", "min_cases": 20, "min_catch_rate": 1, "missed_examples": [], "schema": "S26_ADVERSARIAL_RESULT_V1", "schema_gate": true, "seed_sha256": "b1aac5b744733293fd9cd18bb6b85fe4b11f3912dc9b5ff3b3995e506708f829", "status": "PASS", "text_integrity_battery": {"catch_rate": 1.0, "caught": 96, "invalid_cases": 96, "min_cases": 20, "min_catch_rate": 0.95, "missed_examples": [], "status": "PASS"}, "tree_sha": "529bf8368929f55cadbacd8e0297d75351dd9de7"}'::jsonb);
 result:=private.lf_profile_renewal_emit_v1('PERFIL-PROGRAMMING-ANALYSIS-LF','EXEC-SKILL-06EF142CB6A270E4','529bf8368929f55cadbacd8e0297d75351dd9de7',tr,'EVIDENCE');
 IF coalesce(result->>'status','') NOT IN ('READY')
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_PENDING:%',result->'actions'
   USING HINT='Complete only the listed evidence and resume the same update.'; END IF;
END $apply$;
