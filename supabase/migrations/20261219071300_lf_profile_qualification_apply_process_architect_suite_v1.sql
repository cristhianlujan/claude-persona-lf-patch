-- Bind only the six tests of approved L6 quality-pack rubric to existing 007 profile.
-- Reuse native binding from 20261206070900. No new validator, no effect.
DO $suite$
DECLARE tr text; r jsonb;
BEGIN
 SELECT e.execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.target_code ~ '^[0-9]{14}_lf_profile_qualification_apply_process_architect_suite_v1$'
 AND e.status='IN_PROGRESS' AND private.lf_profile_support_train_v1(e.execution_id,'QUALIFICATION');
 r:=private.lf_profile_native_suite_bind_v1('EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-007',139,tr);
 IF r->>'status' IS DISTINCT FROM 'PROFILE_SUITE_BOUND' THEN RAISE EXCEPTION 'PROFILE_SUITE_BIND_READBACK:%',r; END IF;
END $suite$;
