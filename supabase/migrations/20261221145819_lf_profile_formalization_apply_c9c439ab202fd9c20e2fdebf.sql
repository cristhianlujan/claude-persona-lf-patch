DO $apply$
DECLARE tr text; result jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution
 WHERE target_code ~ '^[0-9]{14}_lf_profile_formalization_apply_c9c439ab202fd9c20e2fdebf$' AND status='IN_PROGRESS'
 AND private.lf_profile_support_train_v1(execution_id,'FORMALIZATION');
 result:=private.lf_profile_renewal_issue_v1('PERFIL-PROCESS-ARCHITECT-LF','EXEC-SKILL-5DC784B9831AFD01','8a7d1adf97aa076f3c039265fde8af0b774d5c8a',tr);
 IF coalesce(result->>'status','') NOT IN ('ISSUED_TRAIN_CLOSE_PENDING','ALREADY_VERIFIED')
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_PENDING:%',result->'actions'
   USING HINT='Complete only the listed evidence and resume the same update.'; END IF;
END $apply$;
