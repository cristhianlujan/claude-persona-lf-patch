DO $apply$
DECLARE tr text; result jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution
 WHERE target_code ~ '^[0-9]{14}_lf_profile_formalization_apply_5036905bd4634f85aa0af0cf$' AND status='IN_PROGRESS'
 AND private.lf_profile_support_train_v1(execution_id,'FORMALIZATION');
 result:=private.lf_profile_renewal_issue_v1('PERFIL-PROGRAMMING-ANALYSIS-LF','EXEC-SKILL-06EF142CB6A270E4','529bf8368929f55cadbacd8e0297d75351dd9de7',tr);
 IF coalesce(result->>'status','') NOT IN ('ISSUED_TRAIN_CLOSE_PENDING','ALREADY_VERIFIED')
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_PENDING:%',result->'actions'
   USING HINT='Complete only the listed evidence and resume the same update.'; END IF;
END $apply$;
