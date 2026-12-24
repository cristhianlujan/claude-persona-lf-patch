DO $apply$
DECLARE tr text; result jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution
 WHERE target_code ~ '^[0-9]{14}_lf_profile_evidence_apply_4304e230cd2771ce114e2f58$' AND status='IN_PROGRESS'
 AND private.lf_profile_support_train_v1(execution_id,'EVIDENCE');
 PERFORM private.lf_profile_renewal_canary_v1('PERFIL-SECURITY-ARCHITECT-LF','EXEC-SKILL-AB85206480A2F665','185debabcd91e60c675962a98d8e7d2b5daf2c0a',tr,'{"blocking_codes": [], "catch_rate": 1.0, "caught": 51, "controls": 2, "controls_rejected_wrongly": [], "invalid_cases": 51, "merge_sha": "e6886669ad07bb62d514d7ae007ea825fd4d8693", "min_cases": 20, "min_catch_rate": 1, "missed_examples": [], "schema": "S26_ADVERSARIAL_RESULT_V1", "schema_gate": true, "seed_sha256": "e822ae4b0f21f5544fd6f845d498115eaf0cdc752903f9872f4077e3bbf8eaad", "status": "PASS", "text_integrity_battery": {"catch_rate": 1.0, "caught": 96, "invalid_cases": 96, "min_cases": 20, "min_catch_rate": 0.95, "missed_examples": [], "status": "PASS"}, "tree_sha": "185debabcd91e60c675962a98d8e7d2b5daf2c0a"}'::jsonb);
 result:=private.lf_profile_renewal_emit_v1('PERFIL-SECURITY-ARCHITECT-LF','EXEC-SKILL-AB85206480A2F665','185debabcd91e60c675962a98d8e7d2b5daf2c0a',tr,'EVIDENCE');
 IF coalesce(result->>'status','') NOT IN ('READY')
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_PENDING:%',result->'actions'
   USING HINT='Complete only the listed evidence and resume the same update.'; END IF;
END $apply$;
