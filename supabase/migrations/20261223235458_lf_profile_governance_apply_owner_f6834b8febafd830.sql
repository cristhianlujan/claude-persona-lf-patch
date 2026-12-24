-- Owner mandate for one immutable update. No verdict, qualification or runtime effect.
DO $owner$
DECLARE
  tr text; owner_ref text; plan jsonb; payload jsonb; n bigint;
  binding constant jsonb:='{"tree_sha":"25eeb2eaed549d364654e271a3e72cf5591fd3c4","merge_sha":"be964cdc79c0eb7bd4019a7575ea066bd85f289b","manifest_sha":"4594c3d5599e7b9c2ff686953c302aa93b913d8b","profile_code":"PERFIL-DATA-ARCHITECT-LF","proof_sha256":"b34a59192bf3e01547fb403664772bfeb0a75ea3540a56bc2b9670e8c6c3c0c7","entrypoint_sha":"45c7431a0ca5b992b7e30f9e1a3508e1a6147301","update_execution_id":"EXEC-SKILL-3EEDD9B205CD78AE","creation_execution_id":"EXEC-SKILL-69F92AFE2043AB45"}'::jsonb;
  rev constant text:='f6834b8febafd830038df8d1f56a14802cf1671c762bcd983c74b0d8d5143fa2';
  decision_id constant text:='DEC-LF-RENEW-f6834b8febafd830038df8d1';
BEGIN
  SELECT execution_id,'https://github.com/cristhianlujan/claude-persona-lf-patch/pull/'||(manifest->>'pr')
  INTO STRICT tr,owner_ref FROM public.lf_operation_execution
  WHERE target_code ~ '^[0-9]{14}_lf_profile_governance_apply_owner_f6834b8febafd830$' AND status='IN_PROGRESS'
    AND private.lf_profile_support_train_v1(execution_id,'GOVERNANCE');
  PERFORM pg_advisory_xact_lock(hashtextextended('PROFILE_QUALIFICATION:'||(binding->>'profile_code'),0));
  PERFORM 1 FROM public.lf_activos WHERE codigo_activo=binding->>'profile_code'
    AND tipo_activo='PERFIL' AND archived_at IS NULL FOR SHARE;
  plan:=private.lf_profile_renewal_check_v1(binding->>'profile_code',binding->>'update_execution_id',binding->>'tree_sha');
  IF plan->'source_binding' IS DISTINCT FROM binding OR plan->>'revision_sha256' IS DISTINCT FROM rev
    OR plan->'actions' ? 'RECOVER_EXACT_UPDATE_EVIDENCE'
    OR public.lf_lifecycle_transition_spec_v1('PROFILE_LIFECYCLE','PROFILE_CANDIDATE','FORMALIZE_PROFILE')->>'required_permission_code'
       IS DISTINCT FROM 'PERM_PROFILE_FORMALIZE'
  THEN RAISE EXCEPTION 'OWNER_RENEWAL_SCOPE_DRIFT' USING HINT='Recover the exact approved update and permission. Never transfer this mandate.'; END IF;
  LOCK TABLE public.lf_decisiones_gov IN SHARE ROW EXCLUSIVE MODE;
  IF EXISTS(SELECT 1 FROM public.lf_decisiones_gov d WHERE d.id_decision=decision_id OR d.raw_payload->'renewal_binding'=binding) THEN
    IF EXISTS(SELECT 1 FROM public.lf_decisiones_gov d WHERE d.id_decision=decision_id AND d.estado_normalizado='VIGENTE'
      AND d.raw_payload->'renewal_binding'=binding AND d.raw_payload->>'decision'='APPROVE'
      AND d.raw_payload->>'permission_code'='PERM_PROFILE_FORMALIZE' AND d.raw_payload->>'revision_sha256'=rev)
    THEN RETURN; END IF;
    RAISE EXCEPTION 'OWNER_DECISION_CONFLICT' USING HINT='Read the existing decision and resolve any revocation without replacing history.';
  END IF;
  SELECT coalesce(max(decision_number),0)+1 INTO n FROM public.lf_decisiones_gov;
  payload:=jsonb_build_object('renewal_binding',binding,'revision_sha256',rev,'decision','APPROVE',
    'permission_code','PERM_PROFILE_FORMALIZE','owner_ref',owner_ref,'train_execution_id',tr,
    'requires_independent_review',false,'effect_authority',false);
  INSERT INTO public.lf_decisiones_gov(id_decision,fecha,decision,contexto,impacto,estado_original,estado_normalizado,
    documento_relacionado,observaciones,source_sheet_name,migration_batch_id,raw_payload,decision_number,created_by_execution_id)
  VALUES(decision_id,CURRENT_DATE,'Autorizar la renovación de Datos exclusivamente para '||rev,
    'Mandato expreso del dueño para la revisión de #7205. Revisión en el mismo contexto, sin independencia.',
    'Solo formalización de la revisión vinculada. Sin habilitación de efectos adicionales.',
    'VIGENTE','VIGENTE',owner_ref,'Conservar el historial y reutilizar únicamente evidencia aplicable.',
    'CHAT_OWNER_DECISION',gen_random_uuid(),payload,n,tr);
  IF NOT EXISTS(SELECT 1 FROM public.lf_decisiones_gov WHERE id_decision=decision_id AND decision_number=n
    AND estado_normalizado='VIGENTE' AND raw_payload=payload AND created_by_execution_id=tr)
  THEN RAISE EXCEPTION 'OWNER_DECISION_READBACK_FAILED' USING HINT='Inspect the decision and Train provenance before resuming.'; END IF;
END $owner$;
