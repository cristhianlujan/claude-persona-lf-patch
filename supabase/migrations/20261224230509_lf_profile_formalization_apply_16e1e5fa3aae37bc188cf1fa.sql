DO $apply$
DECLARE tr text; result jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution
 WHERE target_code ~ '^[0-9]{14}_lf_profile_formalization_apply_16e1e5fa3aae37bc188cf1fa$' AND status='IN_PROGRESS'
 AND private.lf_profile_support_train_v1(execution_id,'FORMALIZATION');
 result:=private.lf_profile_renewal_issue_v1('PERFIL-PROCESS-ARCHITECT-LF','EXEC-SKILL-6241061F61D21776','ded0ef9cae82a5aa13abde58e41140df9ad3e783',tr);
 IF coalesce(result->>'status','') NOT IN ('ISSUED_TRAIN_CLOSE_PENDING','ALREADY_VERIFIED')
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_PENDING:%',result->'actions'
   USING HINT='Complete only the listed evidence and resume the same update.'; END IF;
END $apply$;
