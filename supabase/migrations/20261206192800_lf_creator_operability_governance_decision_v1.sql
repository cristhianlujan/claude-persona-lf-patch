-- LF #5082: register the common functional contract in the governance ledger.
-- Scope is documentary. No assets, selector policies or permissions are changed.
DO $decision$
DECLARE
  migration_suffix constant text := 'lf_creator_operability_governance_decision_v1';
  decision_id constant text := 'DEC-LF-5082-CREATOR-OPERABILITY-001';
  train_id text;
  train_count integer;
  next_number bigint;
  contract constant jsonb := $contract$
  {
    "schema_version": "LF_CREATOR_OPERABILITY_CONTRACT_V1",
    "scope": ["PERFIL", "SKILL"],
    "responsibilities": {
      "creator": {
        "PERFIL": "PROFILE_CREATOR",
        "SKILL": "SKILL_CREATOR",
        "action": "Construir y mejorar el candidato y entregar evidencia ejecutable."
      },
      "judge": "Evaluar la revisión exacta con el contrato vigente y emitir el dictamen.",
      "owner": "Autorizar explícitamente una transición concreta del activo y su revisión.",
      "repair_executor": {
        "profile_code": "PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF",
        "action": "Orquestar la creación, corregir y verificar, y ejecutar la transición autorizada mediante su operación gobernada."
      }
    },
    "authorization": {
      "default_promotion_allowed": false,
      "when_false": "Corregir y verificar en la operación autorizada, sin promoción.",
      "when_true": "La operación de promoción debe resolver y verificar un recibo vigente del Dueño antes de cualquier efecto.",
      "bind_to": [
        "parent_execution_id",
        "promotion_execution_id",
        "asset_type",
        "asset_code",
        "artifact_revision",
        "artifact_sha256",
        "operation_code",
        "transition_code",
        "authorized_target_state",
        "judge_receipt_ref",
        "owner_authorization_receipt_ref"
      ],
      "authority_source": "VERIFIED_OWNER_RECEIPT_AT_EFFECT_TIME",
      "permanent_permission_granted": false
    },
    "asset_routes": {
      "PERFIL": {
        "create_operation": "CREACION_PERFIL_LF",
        "update_operation": "ACTUALIZACION_PERFIL_LF",
        "repair_create_skill": "PROFILE_CREATE_APPLY",
        "reuse_documentary_transition": "TR_PROFILE_FORMALIZE",
        "documentary_permission_code": "PERM_PROFILE_FORMALIZE",
        "documentary_decision_number": 139,
        "documentary_target_state": "PROFILE_FORMALIZED",
        "documentary_runtime_state": "NO_HABILITADO",
        "operability_proof": [
          "Readback VIGENTE y descriptor vigente ligado a la revisión exacta.",
          "Admisión y handoff ACT-0001 en un canal autorizado.",
          "Ejecución controlada con resultado evaluado y registrado."
        ],
        "existing_creation_case": "EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001"
      },
      "SKILL": {
        "create_operation": "CREACION_SKILL_LF",
        "update_operation": "ACTUALIZACION_SKILL_LF",
        "repair_create_skill": "SKILL_CREATE_APPLY",
        "promotion_transition": "PENDING_CANONICAL_SKILL_TRANSITION",
        "operability_proof": [
          "Readback del estado autorizado y descriptor vigente ligado a la revisión exacta.",
          "Catálogo y asociación autorizada para el perfil, canal y efecto declarados.",
          "Invocación gobernada observada con resultado evaluado y registrado."
        ]
      }
    },
    "acceptance": {
      "requires_verified_judgment": true,
      "evaluate_against_exact_candidate_revision": true,
      "requires_controlled_invocation_and_readback": true,
      "automatic_impact_default": "BLOQUEADO",
      "fail_closed": [
        "MISSING_OR_UNVERIFIED_OWNER_AUTHORIZATION",
        "WRONG_ASSET_REVISION_OPERATION_OR_TRANSITION",
        "STALE_OR_FAILED_JUDGE_RECEIPT",
        "UNAUTHORIZED_CHANNEL_OR_EFFECT",
        "DUPLICATE_EFFECT_OR_READBACK_MISMATCH"
      ]
    },
    "operational_authority": false,
    "production_authorized": false,
    "promotion_allowed": false
  }
  $contract$::jsonb;
BEGIN
  SELECT count(*), min(e.execution_id) INTO train_count, train_id
  FROM public.lf_operation_execution e
  WHERE e.operation_code = 'ACTUALIZACION_DB_LF'
    AND e.target_type = 'MIGRATION'
    AND e.status = 'IN_PROGRESS'
    AND e.target_repo = 'cristhianlujan/claude-persona-lf-patch'
    AND e.target_code ~ ('^[0-9]{14}_' || migration_suffix || '$')
    AND e.target_path = 'supabase/migrations/' || e.target_code || '.sql'
    AND e.manifest->>'producer' = 'lf-migration-merge-train'
    AND e.execution_id = concat('EXEC-DB-TRAIN-PR', e.manifest->>'pr', '-', left(e.target_code, 14), '-R', e.manifest->>'train_run_id');

  IF train_count <> 1
     OR public.lf_router_downstream_authority_validate_v1(train_id)->>'code'
        IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
    RAISE EXCEPTION 'CREATOR_OPERABILITY_TRAIN_AUTHORITY_REQUIRED';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM lf_ops.estados_transiciones t
    WHERE t.transition_code = 'TR_PROFILE_FORMALIZE'
      AND t.entity_type = 'PROFILE_LIFECYCLE'
      AND t.from_state_code = 'PROFILE_CANDIDATE'
      AND t.to_state_code = 'PROFILE_FORMALIZED'
      AND t.source_decision_number = 139
      AND t.required_permission_code = 'PERM_PROFILE_FORMALIZE'
      AND t.condition_config#>>'{state_projection,runtime_estado}' = 'NO_HABILITADO'
      AND t.status = 'VIGENTE'
  ) OR (
    SELECT count(*) FROM public.lf_operation_registry o
    WHERE o.lifecycle_state_code = 'OP_OPERATIONAL'
      AND (o.operation_code, o.applies_to_asset_type) IN (
        ('CREACION_PERFIL_LF', 'PERFIL'), ('ACTUALIZACION_PERFIL_LF', 'PERFIL'),
        ('CREACION_SKILL_LF', 'SKILL'), ('ACTUALIZACION_SKILL_LF', 'SKILL')
      )
  ) <> 4 THEN
    RAISE EXCEPTION 'CREATOR_OPERABILITY_CANONICAL_CONTRACT_DRIFT';
  END IF;

  LOCK TABLE public.lf_decisiones_gov IN SHARE ROW EXCLUSIVE MODE;
  IF EXISTS (SELECT 1 FROM public.lf_decisiones_gov WHERE id_decision = decision_id) THEN
    RAISE EXCEPTION 'CREATOR_OPERABILITY_DECISION_ALREADY_REGISTERED';
  END IF;

  SELECT coalesce(max(decision_number), 0) + 1 INTO next_number
  FROM public.lf_decisiones_gov;

  INSERT INTO public.lf_decisiones_gov (
    id_decision, fecha, decision, contexto, impacto, estado_original,
    estado_normalizado, documento_relacionado, observaciones, source_sheet_name,
    migration_batch_id, raw_payload, decision_number, created_by_execution_id
  ) VALUES (
    decision_id, DATE '2026-12-06',
    'Aplicar a perfiles y skills el reparto Creator, Juez, Dueño y Reparador para llegar a un estado operativo autorizado.',
    'Conformidad funcional del dueño en la conversación que continúa LF #5082. El alcance incluye ambos flujos.',
    'Contrato de operatividad registrado. Las operaciones de promoción y sus autorizaciones se verifican por activo y revisión.',
    'VIGENTE', 'VIGENTE',
    'https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5082',
    'Esta decisión funcional no es un recibo de autorización de efecto para un activo.',
    'CHAT_OWNER_DECISION', pg_catalog.gen_random_uuid(),
    jsonb_build_object('creator_operability_contract', contract, 'train_execution_id', train_id),
    next_number, train_id
  );

  IF NOT EXISTS (
    SELECT 1 FROM public.lf_decisiones_gov d
    WHERE d.id_decision = decision_id
      AND d.decision_number = next_number
      AND d.created_by_execution_id = train_id
      AND d.raw_payload->'creator_operability_contract' = contract
  ) THEN
    RAISE EXCEPTION 'CREATOR_OPERABILITY_DECISION_READBACK_FAILED';
  END IF;
END
$decision$;
