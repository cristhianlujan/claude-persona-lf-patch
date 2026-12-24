-- Formalización del Analista de Programación (lf_profile_qualification_apply_analista_finalize_v1). Mismo recorrido que Seguridad y Datos del 22/12/2026.
-- Revisión del mismo contexto, no independiente. Sin tablas ni validadores nuevos.
DO $finalize$
DECLARE v_train text; v_creation text; v_code text; v_qualification uuid; v_review uuid; v_result jsonb;
BEGIN
 SELECT e.execution_id INTO STRICT v_train FROM public.lf_operation_execution e
 WHERE e.target_code ~ '^[0-9]{14}_lf_profile_qualification_apply_analista_finalize_v1$'
 AND e.status='IN_PROGRESS' AND private.lf_profile_support_train_v1(e.execution_id,'QUALIFICATION');
 FOR v_creation,v_code IN VALUES ('EXEC-SKILL-959F4DDDBC79A8AC','PERFIL-PROGRAMMING-ANALYSIS-LF') LOOP
  SELECT q.qualification_id INTO STRICT v_qualification FROM public.lf_qualification_receipts q
  WHERE q.source_execution_id=v_creation AND q.subject_code=v_code AND q.subject_type='PERFIL'
  AND q.lifecycle_state_code='QUAL_QUALIFYING' AND q.invalidated_at IS NULL;
  SELECT ev.receipt_id INTO STRICT v_review FROM private.lf_evidence_ledger_v1 ev
  WHERE ev.receipt_kind='PROFILE_NATIVE_QUALITY_PACK' AND ev.verification_state='VERIFIED'
  AND ev.receipt_payload->>'creation_execution_id'=v_creation
  AND ev.receipt_payload#>>'{profile_judge_binding,qualification_id}'=v_qualification::text;
  v_result:=private.lf_profile_native_finalize_v1(v_qualification,v_review,v_train);
  IF v_result->>'status' IS DISTINCT FROM 'QUALIFIED_WITH_NATIVE_QUALITY_PACK_TRAIN_CLOSE_PENDING'
  OR v_result->>'state' IS DISTINCT FROM 'QUAL_QUALIFIED' THEN
  RAISE EXCEPTION 'PROFILE_NATIVE_FINALIZE_READBACK:%',v_result; END IF;
 END LOOP;
END $finalize$;
