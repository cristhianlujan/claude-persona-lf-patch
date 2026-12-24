DO $apply$
DECLARE tr text; result jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution
 WHERE target_code ~ '^[0-9]{14}_lf_profile_qualification_apply_4304e230cd2771ce114e2f58$' AND status='IN_PROGRESS'
 AND private.lf_profile_support_train_v1(execution_id,'QUALIFICATION');
 result:=private.lf_profile_renewal_emit_v1('PERFIL-SECURITY-ARCHITECT-LF','EXEC-SKILL-AB85206480A2F665','185debabcd91e60c675962a98d8e7d2b5daf2c0a',tr,'QUALIFICATION');
 IF coalesce(result->>'status','') NOT IN ('QUALIFIED','READY')
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_PENDING:%',result->'actions'
   USING HINT='Complete only the listed evidence and resume the same update.'; END IF;
END $apply$;
