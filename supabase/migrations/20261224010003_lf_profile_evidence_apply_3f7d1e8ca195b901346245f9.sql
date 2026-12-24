DO $apply$
DECLARE tr text; result jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution
 WHERE target_code ~ '^[0-9]{14}_lf_profile_evidence_apply_3f7d1e8ca195b901346245f9$' AND status='IN_PROGRESS'
 AND private.lf_profile_support_train_v1(execution_id,'EVIDENCE');
 PERFORM private.lf_profile_renewal_canary_v1('PERFIL-SECURITY-ARCHITECT-LF','EXEC-SKILL-FD531443FD6D91ED','4d222a13234de21c2a67dcdcb4c72adb227b6d81',tr,'{"blocking_codes": [], "catch_rate": 1.0, "caught": 51, "controls": 2, "controls_rejected_wrongly": [], "invalid_cases": 51, "merge_sha": "61bd2d3b34f9ee3935087ab8c822cb292b143d4c", "min_cases": 20, "min_catch_rate": 1, "missed_examples": [], "schema": "S26_ADVERSARIAL_RESULT_V1", "schema_gate": true, "seed_sha256": "d3836a5860dbd0a165c83b690d2e19a5a14e6068fc8d035b1146c2c34c922485", "status": "PASS", "text_integrity_battery": {"catch_rate": 1.0, "caught": 96, "invalid_cases": 96, "min_cases": 20, "min_catch_rate": 0.95, "missed_examples": [], "status": "PASS"}, "tree_sha": "4d222a13234de21c2a67dcdcb4c72adb227b6d81"}'::jsonb);
 result:=private.lf_profile_renewal_emit_v1('PERFIL-SECURITY-ARCHITECT-LF','EXEC-SKILL-FD531443FD6D91ED','4d222a13234de21c2a67dcdcb4c72adb227b6d81',tr,'EVIDENCE');
 IF coalesce(result->>'status','') NOT IN ('READY')
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_PENDING:%',result->'actions'
   USING HINT='Complete only the listed evidence and resume the same update.'; END IF;
END $apply$;
