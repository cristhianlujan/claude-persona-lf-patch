DO $apply$
DECLARE tr text; result jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution
 WHERE target_code ~ '^[0-9]{14}_lf_profile_evidence_apply_16e1e5fa3aae37bc188cf1fa$' AND status='IN_PROGRESS'
 AND private.lf_profile_support_train_v1(execution_id,'EVIDENCE');
 PERFORM private.lf_profile_renewal_canary_v1('PERFIL-PROCESS-ARCHITECT-LF','EXEC-SKILL-6241061F61D21776','ded0ef9cae82a5aa13abde58e41140df9ad3e783',tr,'{"blocking_codes": [], "catch_rate": 1.0, "caught": 51, "controls": 2, "controls_rejected_wrongly": [], "invalid_cases": 51, "merge_sha": "b1faf8767f9a0bad342b5322a1e62e3bca9a5f84", "min_cases": 20, "min_catch_rate": 1, "missed_examples": [], "schema": "S26_ADVERSARIAL_RESULT_V1", "schema_gate": true, "seed_sha256": "7fa7c4f38f1f50d216621c95cb59afe3efb65913e6a51cbd49473b4d86441203", "status": "PASS", "text_integrity_battery": {"catch_rate": 1.0, "caught": 96, "invalid_cases": 96, "min_cases": 20, "min_catch_rate": 0.95, "missed_examples": [], "status": "PASS"}, "tree_sha": "ded0ef9cae82a5aa13abde58e41140df9ad3e783"}'::jsonb);
 result:=private.lf_profile_renewal_emit_v1('PERFIL-PROCESS-ARCHITECT-LF','EXEC-SKILL-6241061F61D21776','ded0ef9cae82a5aa13abde58e41140df9ad3e783',tr,'EVIDENCE');
 IF coalesce(result->>'status','') NOT IN ('READY')
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_PENDING:%',result->'actions'
   USING HINT='Complete only the listed evidence and resume the same update.'; END IF;
END $apply$;
