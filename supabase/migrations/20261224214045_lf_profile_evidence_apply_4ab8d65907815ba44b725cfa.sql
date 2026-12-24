DO $apply$
DECLARE tr text; result jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution
 WHERE target_code ~ '^[0-9]{14}_lf_profile_evidence_apply_4ab8d65907815ba44b725cfa$' AND status='IN_PROGRESS'
 AND private.lf_profile_support_train_v1(execution_id,'EVIDENCE');
 PERFORM private.lf_profile_renewal_canary_v1('PERFIL-DATA-ARCHITECT-LF','EXEC-SKILL-89E2FCDA0C238A94','2f4bae1a9e7c3ef438dd18b97cbaa8187f6f33f0',tr,'{"blocking_codes": [], "catch_rate": 1.0, "caught": 51, "controls": 2, "controls_rejected_wrongly": [], "invalid_cases": 51, "merge_sha": "8e2b7ac0ed4a4e52c4da57a215a1576ed1c4cbbd", "min_cases": 20, "min_catch_rate": 1, "missed_examples": [], "schema": "S26_ADVERSARIAL_RESULT_V1", "schema_gate": true, "seed_sha256": "9f77174be5eac352ef34170804ba9bf2e8ff47b5bd354606df71337a2bbad494", "status": "PASS", "text_integrity_battery": {"catch_rate": 1.0, "caught": 96, "invalid_cases": 96, "min_cases": 20, "min_catch_rate": 0.95, "missed_examples": [], "status": "PASS"}, "tree_sha": "2f4bae1a9e7c3ef438dd18b97cbaa8187f6f33f0"}'::jsonb);
 result:=private.lf_profile_renewal_emit_v1('PERFIL-DATA-ARCHITECT-LF','EXEC-SKILL-89E2FCDA0C238A94','2f4bae1a9e7c3ef438dd18b97cbaa8187f6f33f0',tr,'EVIDENCE');
 IF coalesce(result->>'status','') NOT IN ('READY')
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_PENDING:%',result->'actions'
   USING HINT='Complete only the listed evidence and resume the same update.'; END IF;
END $apply$;
