-- Formalización del Analista de Programación (lf_profile_qualification_apply_analista_stage_v1). Mismo recorrido que Seguridad y Datos del 22/12/2026.
-- Revisión del mismo contexto, no independiente. Sin tablas ni validadores nuevos.
DO $stage$
DECLARE v_train text; v_creation text; v_code text; v_suite text; v_run uuid; v_receipts uuid[]; v_res jsonb;
BEGIN
 SELECT e.execution_id INTO STRICT v_train FROM public.lf_operation_execution e
 WHERE e.target_code ~ '^[0-9]{14}_lf_profile_qualification_apply_analista_stage_v1$'
 AND e.status='IN_PROGRESS' AND private.lf_profile_support_train_v1(e.execution_id,'QUALIFICATION');
 FOR v_creation,v_code IN VALUES ('EXEC-SKILL-959F4DDDBC79A8AC','PERFIL-PROGRAMMING-ANALYSIS-LF') LOOP
  SELECT sc.suite_code INTO STRICT v_suite FROM public.lf_test_requirement_bindings sc
  WHERE sc.subject_type='PERFIL' AND sc.subject_code=v_code AND sc.status='ACTIVE' AND sc.required;
  SELECT DISTINCT (ev.receipt_payload#>>'{profile_case_binding,suite_run_id}')::uuid INTO STRICT v_run FROM private.lf_evidence_ledger_v1 ev
  WHERE ev.receipt_kind='PROFILE_CASE_EXECUTION' AND ev.receipt_payload->>'creation_execution_id'=v_creation
  AND ev.receipt_payload#>>'{profile_case_binding,suite_code}'=v_suite AND ev.verification_state='VERIFIED';
  SELECT array_agg(ev.receipt_id ORDER BY ev.receipt_payload#>>'{profile_case_binding,test_code}') INTO v_receipts FROM private.lf_evidence_ledger_v1 ev
  WHERE ev.receipt_kind='PROFILE_CASE_EXECUTION' AND ev.receipt_payload->>'creation_execution_id'=v_creation
  AND ev.receipt_payload#>>'{profile_case_binding,suite_code}'=v_suite AND ev.receipt_payload#>>'{profile_case_binding,suite_run_id}'=v_run::text AND ev.verification_state='VERIFIED';
  v_res:=private.lf_profile_native_cases_import_v1(v_creation,v_suite,v_run,v_receipts,v_train);
  IF v_res->>'status' IS DISTINCT FROM 'PROFILE_RAW_IMPORTED' THEN RAISE EXCEPTION 'PROFILE_RAW_IMPORT_READBACK:%',v_res; END IF;
  v_res:=private.lf_profile_qualification_stage_v1(v_creation,ARRAY[v_run],v_train);
  IF v_res->>'status' IS DISTINCT FROM 'READY_FOR_REVIEW' THEN RAISE EXCEPTION 'PROFILE_NATIVE_STAGE_READBACK:%',v_res; END IF;
 END LOOP;
END $stage$;
