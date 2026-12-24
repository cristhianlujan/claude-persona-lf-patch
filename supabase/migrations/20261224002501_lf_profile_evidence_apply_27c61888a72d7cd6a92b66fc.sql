DO $apply$
DECLARE tr text; result jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution
 WHERE target_code ~ '^[0-9]{14}_lf_profile_evidence_apply_27c61888a72d7cd6a92b66fc$' AND status='IN_PROGRESS'
 AND private.lf_profile_support_train_v1(execution_id,'EVIDENCE');
 PERFORM private.lf_profile_renewal_canary_v1('PERFIL-DATA-ARCHITECT-LF','EXEC-SKILL-3EEDD9B205CD78AE','25eeb2eaed549d364654e271a3e72cf5591fd3c4',tr,'{"blocking_codes": [], "catch_rate": 1.0, "caught": 51, "controls": 2, "controls_rejected_wrongly": [], "invalid_cases": 51, "merge_sha": "be964cdc79c0eb7bd4019a7575ea066bd85f289b", "min_cases": 20, "min_catch_rate": 1, "missed_examples": [], "schema": "S26_ADVERSARIAL_RESULT_V1", "schema_gate": true, "seed_sha256": "3e30c5775b0834929a7f8cbe5692b91b8211ebd5f340e8ec9723bea351585b0e", "status": "PASS", "text_integrity_battery": {"catch_rate": 1.0, "caught": 96, "invalid_cases": 96, "min_cases": 20, "min_catch_rate": 0.95, "missed_examples": [], "status": "PASS"}, "tree_sha": "25eeb2eaed549d364654e271a3e72cf5591fd3c4"}'::jsonb);
 result:=private.lf_profile_renewal_emit_v1('PERFIL-DATA-ARCHITECT-LF','EXEC-SKILL-3EEDD9B205CD78AE','25eeb2eaed549d364654e271a3e72cf5591fd3c4',tr,'EVIDENCE');
 IF coalesce(result->>'status','') NOT IN ('READY')
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_PENDING:%',result->'actions'
   USING HINT='Complete only the listed evidence and resume the same update.'; END IF;
END $apply$;
