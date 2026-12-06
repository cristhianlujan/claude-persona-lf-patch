-- Issue #5082, step 0: register the exact new-profile lifecycle policy.
-- Base main: 0bddf97142ec768e6fc5174f6feb277c4e83dcb7.
-- Apply only through the migration Merge Train. No role grant or profile activation.
DO $governance$
DECLARE
  target constant text := '20261206074400_lf_profile_governance_apply_process_architect_v1';
  alias_id constant text := 'DEC-LF-5082-PROFILE-LIFECYCLE-001';
  train_id text;
  receipt_count bigint;
  next_number bigint;
  decision_number_out bigint;
  batch_id uuid;
  policy jsonb;
  applied jsonb;
  spec jsonb;
  permission_id_out bigint;
BEGIN
  IF md5(pg_get_functiondef(to_regprocedure('private.lf_profile_lifecycle_policy_v1()')))
       IS DISTINCT FROM '47aa3892bc4b0041bcff2e86ab513fe7'
     OR md5(pg_get_functiondef(to_regprocedure('private.lf_profile_lifecycle_apply_v1(bigint,text)')))
       IS DISTINCT FROM '2ed7856729117ce757f0c760abcd0b40'
     OR md5(pg_get_functiondef(to_regprocedure('private.lf_profile_support_train_v1(text,text)')))
       IS DISTINCT FROM '9765d98425bca60cbdccf5eed5cf82f4'
     OR md5(pg_get_functiondef(to_regprocedure('private.lf_profile_native_rubric_v1()')))
       IS DISTINCT FROM '4f9bf7c40a0171b653a7ba574e29daae'
     OR md5(pg_get_functiondef(to_regprocedure('public.lf_lifecycle_transition_spec_v1(text,text,text)')))
       IS DISTINCT FROM '96412787ef50e225afe526cc6a300441'
     OR md5(pg_get_functiondef(to_regprocedure('public.lf_router_downstream_authority_validate_v1(text)')))
       IS DISTINCT FROM 'd02468cd79f208ef9de1234cd399befd' THEN
    RAISE EXCEPTION 'LF_5082_GOV_PREIMAGE_DRIFT';
  END IF;

  SELECT count(*), min(e.execution_id) INTO receipt_count, train_id
  FROM public.lf_operation_execution e
  WHERE e.target_code=target AND e.status='IN_PROGRESS';
  IF receipt_count<>1 OR train_id IS NULL THEN
    RAISE EXCEPTION 'LF_5082_GOV_TRAIN_RECEIPT_NOT_UNIQUE:%',receipt_count;
  END IF;
  IF private.lf_profile_support_train_v1(train_id,'GOVERNANCE') IS NOT TRUE THEN
    RAISE EXCEPTION 'LF_5082_GOV_TRAIN_AUTHORITY_REQUIRED';
  END IF;

  policy := private.lf_profile_lifecycle_policy_v1();
  IF policy IS NULL OR jsonb_typeof(policy) IS DISTINCT FROM 'object'
     OR policy->>'schema_version' IS DISTINCT FROM 'LF_PROFILE_LIFECYCLE_POLICY_V1'
     OR policy->>'scope' IS DISTINCT FROM 'NEW_PERFIL_ONLY'
     OR policy->'effect_authority' IS DISTINCT FROM 'false'::jsonb
     OR policy->'independence_claimed' IS DISTINCT FROM 'false'::jsonb THEN
    RAISE EXCEPTION 'LF_5082_GOV_POLICY_INVALID';
  END IF;

  LOCK TABLE public.lf_decisiones_gov IN SHARE ROW EXCLUSIVE MODE;
  IF EXISTS (SELECT 1 FROM public.lf_decisiones_gov d
             WHERE d.id_decision=alias_id OR d.raw_payload ? 'profile_lifecycle_policy') THEN
    RAISE EXCEPTION 'LF_5082_GOV_DECISION_ALREADY_EXISTS';
  END IF;
  SELECT coalesce(max(d.decision_number),0)+1 INTO next_number
  FROM public.lf_decisiones_gov d;
  batch_id := pg_catalog.gen_random_uuid();

  INSERT INTO public.lf_decisiones_gov
    (id_decision,fecha,decision,contexto,impacto,estado_original,
     estado_normalizado,documento_relacionado,observaciones,
     source_sheet_name,migration_batch_id,raw_payload,decision_number,
     created_by_execution_id)
  VALUES
    (alias_id,'2026-12-06',
     'Habilitar transicion documental a VIGENTE READ_ONLY para perfiles nuevos por calificacion nativa y formalizacion gobernada; sin runtime remoto ni impacto automatico.',
     'Mandato del dueno en Issue #5082 y handoff L5A-FINAL; paso 0 de PERFIL-PROCESS-ARCHITECT-LF.',
     'Registrar el modelo de ciclo de vida para perfiles nuevos; no formaliza ni activa un perfil individual.',
     'VIGENTE','VIGENTE',
     'https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5082#issuecomment-7453776102',
     'QUALITY_PACK en el mismo contexto, sin independencia ni autoridad de efecto. Sin concesion de roles.',
     'CHAT_OWNER_DECISION',batch_id,
     jsonb_build_object('profile_lifecycle_policy',policy,'issue_number',5082,
       'train_execution_id',train_id,'effect_authority',false),
     next_number,train_id)
  RETURNING decision_number INTO decision_number_out;

  applied := private.lf_profile_lifecycle_apply_v1(decision_number_out,train_id);
  spec := public.lf_lifecycle_transition_spec_v1('PROFILE_LIFECYCLE',
            'PROFILE_CANDIDATE','FORMALIZE_PROFILE');

  SELECT p.permission_id INTO STRICT permission_id_out
  FROM lf_ops.permisos p
  WHERE p.permission_code='PERM_PROFILE_FORMALIZE'
    AND p.resource_type='PERFIL' AND p.action_code='FORMALIZE_PROFILE'
    AND p.status='VIGENTE' AND p.source_decision_id=alias_id
    AND p.source_decision_number=decision_number_out;

  IF applied->>'status' IS DISTINCT FROM 'PROFILE_LIFECYCLE_REGISTERED'
     OR applied->'role_granted' IS DISTINCT FROM 'false'::jsonb
     OR applied->'effect_authority' IS DISTINCT FROM 'false'::jsonb
     OR applied->>'permission_id' IS DISTINCT FROM permission_id_out::text
     OR applied->'transition' IS DISTINCT FROM spec
     OR spec->>'transition_code' IS DISTINCT FROM 'TR_PROFILE_FORMALIZE'
     OR spec->>'to_state_code' IS DISTINCT FROM 'PROFILE_FORMALIZED'
     OR spec->>'required_permission_code' IS DISTINCT FROM 'PERM_PROFILE_FORMALIZE'
     OR spec->>'required_permission_id' IS DISTINCT FROM permission_id_out::text
     OR spec->>'source_decision_id' IS DISTINCT FROM alias_id
     OR spec->>'source_decision_number' IS DISTINCT FROM decision_number_out::text
     OR spec->>'status' IS DISTINCT FROM 'VIGENTE'
     OR spec#>'{condition_config,state_projection}' IS DISTINCT FROM policy->'state_projection'
     OR NOT EXISTS (
       SELECT 1 FROM public.lf_decisiones_gov d
       WHERE d.id_decision=alias_id AND d.decision_number=decision_number_out
         AND d.estado_normalizado='VIGENTE' AND d.created_by_execution_id=train_id
         AND d.raw_payload->'profile_lifecycle_policy'=policy
     )
     OR (SELECT count(*) FROM lf_ops.estados_catalogo s
         WHERE s.entity_type='PROFILE_LIFECYCLE'
           AND s.state_code IN ('PROFILE_CANDIDATE','PROFILE_FORMALIZED')
           AND s.status='VIGENTE' AND s.source_decision_id=alias_id
           AND s.source_decision_number=decision_number_out)<>2 THEN
    RAISE EXCEPTION 'LF_5082_GOV_READBACK_FAILED';
  END IF;
  RAISE NOTICE 'LF_5082_GOV_OK decision_number=% train=% batch=% permission_id=% transition=%',
    decision_number_out,train_id,batch_id,permission_id_out,spec;
END
$governance$;
