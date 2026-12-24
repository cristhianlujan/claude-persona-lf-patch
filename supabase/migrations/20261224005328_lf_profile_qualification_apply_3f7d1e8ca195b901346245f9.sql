DO $apply$
DECLARE tr text; result jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution
 WHERE target_code ~ '^[0-9]{14}_lf_profile_qualification_apply_3f7d1e8ca195b901346245f9$' AND status='IN_PROGRESS'
 AND private.lf_profile_support_train_v1(execution_id,'QUALIFICATION');
 result:=private.lf_profile_renewal_emit_v1('PERFIL-SECURITY-ARCHITECT-LF','EXEC-SKILL-FD531443FD6D91ED','4d222a13234de21c2a67dcdcb4c72adb227b6d81',tr,'QUALIFICATION');
 IF coalesce(result->>'status','') NOT IN ('QUALIFIED','READY')
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_PENDING:%',result->'actions'
   USING HINT='Complete only the listed evidence and resume the same update.'; END IF;
END $apply$;
