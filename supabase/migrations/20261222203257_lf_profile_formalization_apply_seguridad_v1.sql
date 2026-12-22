-- Formaliza PERFIL-SECURITY-ARCHITECT-LF, solo lectura, con la calificación y la autorización ya registradas.
-- La función existente revisa antes y después el catálogo de selección; sin efecto ni runtime remoto.
DO $formalize$
DECLARE v_train text; v_auth uuid; v_result jsonb;
BEGIN
 SELECT e.execution_id INTO STRICT v_train FROM public.lf_operation_execution e
 WHERE e.target_code ~ '^[0-9]{14}_lf_profile_formalization_apply_seguridad_v1$'
 AND e.status='IN_PROGRESS' AND private.lf_profile_support_train_v1(e.execution_id,'FORMALIZATION');
 SELECT ev.receipt_id INTO STRICT v_auth FROM private.lf_evidence_ledger_v1 ev
 WHERE ev.receipt_kind='PROFILE_FORMALIZATION_AUTHORIZATION' AND ev.verification_state='VERIFIED'
 AND ev.receipt_payload->>'creation_execution_id'='EXEC-SKILL-5653EAE877B6097D' AND ev.subject_ref='PERFIL-SECURITY-ARCHITECT-LF';
 v_result:=private.lf_profile_formalization_apply_v1('EXEC-SKILL-5653EAE877B6097D','94e70ae541f33b6b572111e0978ccc0e017bd21bfed28618b404db6cafa39544',v_auth,v_train);
 IF v_result->>'status' IS DISTINCT FROM 'FORMALIZED_CATALOG_PREVIEW_VERIFIED_TRAIN_CLOSE_PENDING'
 OR v_result#>>'{receipt,schema_version}' IS DISTINCT FROM 'LF_PROFILE_FORMALIZATION_RECEIPT_V2'
 THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_READBACK:%',v_result; END IF;
END $formalize$;
