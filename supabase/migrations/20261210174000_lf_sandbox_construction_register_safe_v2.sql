-- Register the exact installed read-only descriptor offer, not qualification or activation.
-- #5680 / 7593806425; #5720 exact installation Train 48605415088.
BEGIN;
DO $register$
DECLARE
  train text; n integer; observed text; matched integer;
  v_manifest constant jsonb := $manifest${
  "schema_version": "LF_CAPABILITY_MANIFEST_V1",
  "capability_code": "SANDBOX_CONSTRUCTION",
  "version": "2.0.0",
  "contract": {
    "schema_version": "LF_SANDBOX_CONSTRUCTION_V2",
    "input": {
      "authority_scope": "SANDBOX_ONLY",
      "identity": "CANONICAL_DISPATCH_RECEIPT_AND_CAPABILITY_BINDING",
      "request": [
        "target_code",
        "action",
        "columns",
        "limit"
      ]
    },
    "output": {
      "ready": "READY_FOR_NATIVE_INVOKER",
      "blocked": "BLOCK",
      "undetermined": "UNDETERMINED",
      "row_constraints": "EXACT_EQUALITY_PREDICATES"
    },
    "scope": "SANDBOX_ONLY",
    "authorization": "ORCHESTRATOR_EXECUTION_GUARD_V1",
    "effect_invocation": {
      "schema_version": "LF_SANDBOX_EFFECT_INVOCATION_V1",
      "scope": "SANDBOX_ONLY",
      "mutation_kind": "INSERT_NEW",
      "input": {
        "execution_id": "TEXT",
        "dispatch_receipt_id": "UUID",
        "request": {
          "target_code": "TEXT",
          "action": "TEXT",
          "columns": "TEXT_ARRAY",
          "limit": 1
        },
        "payload": "JSON_OBJECT",
        "lease_owner": "TEXT",
        "lease_fence": "BIGINT",
        "actor_execution_id": "TEXT"
      },
      "output": {
        "success_states": [
          "EFFECT_SUCCEEDED",
          "REPLAY_SUCCEEDED_EFFECT"
        ],
        "receipt_schema": "LF_SANDBOX_EFFECT_RECEIPT_V2",
        "failure": "FAIL_CLOSED_NO_EFFECT"
      },
      "authority": {
        "dispatch": "ORCHESTRATOR_EXECUTION_GUARD_V1",
        "operation_contract": "EXACT_PINNED",
        "effect_reservation": "LF_OPERATION_EFFECT_GUARD",
        "cost_policy": "ZERO_COST_ONLY",
        "native_transport": "AUTHENTICATED_REQUIRED"
      }
    },
    "operation_catalog": {
      "schema_version": "LF_CAPABILITY_OPERATION_CATALOG_V1",
      "purpose": "Preparar y verificar construcciones técnicas candidatas en un entorno aislado, con límites contractuales, evidencia de efectos y recuperación verificable. Aplica cuando la solución requiere un entorno de ensayo o ensamblado de artefactos; no para consultas generales, redacción ordinaria, publicación, ejecución arbitraria ni efectos en producción. La disponibilidad y compatibilidad se verifican por operación; el Harness coordina y el Núcleo decide reglas.",
      "consumer_model": "ANY_AUTHORIZED_COMPONENT_VIA_OPERATION_CONTRACT",
      "consumer_examples": [
        "PROFILE",
        "SKILL",
        "CAPABILITY",
        "SOLUTION",
        "AUTOMATION",
        "OTHER"
      ],
      "semantic_signals_authority": false,
      "deterministic_authority": "EXISTING_CONTRACTS_GUARDS_AND_NUCLEUS",
      "state_authority": {
        "coordination": "ADAPTIVE_HARNESS",
        "run_record": "public.lf_sandbox_runs",
        "effect_receipt": "public.lf_operation_effect_guard",
        "version": "public.lf_capability_version_registry",
        "activation": "public.lf_capability_current"
      },
      "sequence": "CONTRACT_DEPENDENT_NOT_UNIVERSAL",
      "extension": {
        "same_handler_new_case": "GOVERNED_OPERATION_CONTRACT_CONFIGURATION",
        "new_consumer": "VERSIONED_EXPLICIT_COMPATIBILITY_SCOPE_NO_CORE_CHANGE",
        "new_effect_kind": "QUALIFIED_TYPED_ADAPTER_AND_NEW_COMPATIBLE_REVISION",
        "unsupported": "BLOCK_NO_EFFECT",
        "no_new_registry": true
      },
      "operations": {
        "DISCOVER": {
          "purpose": "Identificar una capacidad que permite construir, ensayar o aislar una solución",
          "semantic_signals": [
            "necesidad de preparar o ensayar una construcción técnica sin afectar sistemas activos",
            "identificar un entorno aislado compatible con una interfaz requerida"
          ],
          "stage": "DISCOVERY",
          "deterministic": {
            "required_current_inputs": [
              "interface_requirement",
              "authenticated_consumer_context"
            ],
            "additional_stage_material": [],
            "authority": "EXACT_OPERATION_AND_STAGE_CONTRACT; APPLICABLE_NORMATIVE_DECISION_BEFORE_EFFECT",
            "signals": [
              "IDENTITY_AND_REVISION_ATTESTED",
              "CURRENT_STAGE_INPUTS_PRESENT",
              "HANDLER_COMPATIBLE",
              "EFFECT_AUTHORITY_WHEN_APPLICABLE"
            ],
            "on_missing": "UNDETERMINED_OR_BLOCK_DEPENDENT_OPERATION",
            "no_future_artifact_requirement": true
          },
          "outputs": [
            "compatible_interface",
            "manifest_revision"
          ],
          "handler": {
            "state": "EXISTING_DEPENDENCY",
            "ref": "private.lf_capability_interface_discovery_v1",
            "dependencies": [
              "CAPABILITY_SELECTOR"
            ]
          },
          "effect": "NONE",
          "transition": "No crea ni reserva ejecución",
          "availability": "DELEGATED_DEPENDENCY_NOT_EFFECT_AUTHORITY",
          "owner": "EXISTING_CATALOG_OR_HARNESS"
        },
        "ADMIT": {
          "purpose": "Determinar si la solicitud puede iniciar desde cero",
          "semantic_signals": [
            "iniciar una construcción técnica nueva sin paquete o artefacto previo",
            "comprobar requisitos de la etapa inicial sin exigir evidencia futura"
          ],
          "stage": "ADMISSION",
          "deterministic": {
            "required_current_inputs": [
              "request_ref",
              "operation_authority",
              "scope"
            ],
            "additional_stage_material": [],
            "authority": "EXACT_OPERATION_AND_STAGE_CONTRACT; APPLICABLE_NORMATIVE_DECISION_BEFORE_EFFECT",
            "signals": [
              "IDENTITY_AND_REVISION_ATTESTED",
              "CURRENT_STAGE_INPUTS_PRESENT",
              "HANDLER_COMPATIBLE",
              "EFFECT_AUTHORITY_WHEN_APPLICABLE"
            ],
            "on_missing": "UNDETERMINED_OR_BLOCK_DEPENDENT_OPERATION",
            "no_future_artifact_requirement": true
          },
          "outputs": [
            "admission_decision",
            "missing_current_inputs"
          ],
          "handler": {
            "state": "EXISTING_DEPENDENCY",
            "ref": "public.lf_consumer_admission_evaluate_v1",
            "dependencies": [
              "CONSUMER_ADMISSION"
            ]
          },
          "effect": "NONE",
          "transition": "Admisión del consumidor permanece en Harness; no exige candidato",
          "availability": "DELEGATED_DEPENDENCY_NOT_EFFECT_AUTHORITY",
          "owner": "EXISTING_CATALOG_OR_HARNESS"
        },
        "DEEPEN": {
          "purpose": "Resolver destino, acción, límites y recursos necesarios",
          "semantic_signals": [
            "resolver el destino, los límites o el adaptador de una construcción aislada aún indeterminados"
          ],
          "stage": "CONTEXT_RESOLUTION",
          "deterministic": {
            "required_current_inputs": [
              "execution_id",
              "dispatch_receipt_id",
              "request"
            ],
            "additional_stage_material": [],
            "authority": "EXACT_OPERATION_AND_STAGE_CONTRACT; APPLICABLE_NORMATIVE_DECISION_BEFORE_EFFECT",
            "signals": [
              "IDENTITY_AND_REVISION_ATTESTED",
              "CURRENT_STAGE_INPUTS_PRESENT",
              "HANDLER_COMPATIBLE",
              "EFFECT_AUTHORITY_WHEN_APPLICABLE"
            ],
            "on_missing": "UNDETERMINED_OR_BLOCK_DEPENDENT_OPERATION",
            "no_future_artifact_requirement": true
          },
          "outputs": [
            "bounded_plan",
            "block_or_undetermined"
          ],
          "handler": {
            "state": "IMPLEMENTED_CANDIDATE",
            "ref": "private.lf_sandbox_construction_plan_v2",
            "dependencies": []
          },
          "effect": "READ_ONLY",
          "transition": "Resolución no equivale a permiso de efecto",
          "availability": "CANDIDATE_ONLY_UNTIL_GOVERNED_ACTIVATION",
          "owner": "SANDBOX_ENVIRONMENT"
        },
        "INITIALIZE": {
          "purpose": "Registrar una corrida aislada nueva si corresponde al contrato",
          "semantic_signals": [
            "registrar una corrida aislada bajo contrato; no implica aprovisionar el entorno"
          ],
          "stage": "INITIALIZATION",
          "deterministic": {
            "required_current_inputs": [
              "execution_id",
              "dispatch_receipt_id",
              "request",
              "payload",
              "lease_owner",
              "lease_fence",
              "actor_execution_id"
            ],
            "additional_stage_material": [],
            "authority": "EXACT_OPERATION_AND_STAGE_CONTRACT; APPLICABLE_NORMATIVE_DECISION_BEFORE_EFFECT",
            "signals": [
              "IDENTITY_AND_REVISION_ATTESTED",
              "CURRENT_STAGE_INPUTS_PRESENT",
              "HANDLER_COMPATIBLE",
              "EFFECT_AUTHORITY_WHEN_APPLICABLE"
            ],
            "on_missing": "UNDETERMINED_OR_BLOCK_DEPENDENT_OPERATION",
            "no_future_artifact_requirement": true
          },
          "outputs": [
            "effect_receipt",
            "row_sha256"
          ],
          "handler": {
            "state": "IMPLEMENTED_CANDIDATE",
            "ref": "private.lf_sandbox_construction_apply_v2",
            "dependencies": []
          },
          "effect": "BOUNDED_MUTATION",
          "transition": "Register an audit run only; does not provision an isolated environment",
          "availability": "UNAVAILABLE_PENDING_AUTHENTICATED_EFFECT_AUTHORITY",
          "owner": "SANDBOX_ENVIRONMENT"
        },
        "BUILD": {
          "purpose": "Ensamblar material nativo en un candidato verificable de cualquier clase acreditada",
          "semantic_signals": [
            "ensamblar contenidos técnicos nativos en un candidato verificable sin instalarlo"
          ],
          "stage": "CONSTRUCTION",
          "deterministic": {
            "required_current_inputs": [
              "execution_id",
              "dispatch_receipt_id",
              "request"
            ],
            "additional_stage_material": [
              "native_artifact_material"
            ],
            "authority": "EXACT_OPERATION_AND_STAGE_CONTRACT; APPLICABLE_NORMATIVE_DECISION_BEFORE_EFFECT",
            "signals": [
              "IDENTITY_AND_REVISION_ATTESTED",
              "CURRENT_STAGE_INPUTS_PRESENT",
              "HANDLER_COMPATIBLE",
              "EFFECT_AUTHORITY_WHEN_APPLICABLE"
            ],
            "on_missing": "UNDETERMINED_OR_BLOCK_DEPENDENT_OPERATION",
            "no_future_artifact_requirement": true
          },
          "outputs": [
            "candidate_bundle",
            "bundle_sha256"
          ],
          "handler": {
            "state": "IMPLEMENTED_CANDIDATE",
            "ref": "private.lf_sandbox_prepare_bundle_v2",
            "dependencies": []
          },
          "effect": "READ_ONLY",
          "transition": "Assemble candidate bytes only; does not execute, persist or register a solution",
          "availability": "EXPERIMENTAL_CANDIDATE_ONLY",
          "owner": "SANDBOX_ENVIRONMENT"
        },
        "EXECUTE": {
          "purpose": "Aplicar un efecto permitido por contrato y adaptador tipado",
          "semantic_signals": [
            "aplicar un efecto aislado explícitamente permitido por un adaptador tipado y autoridad verificada"
          ],
          "stage": "EFFECT",
          "deterministic": {
            "required_current_inputs": [
              "execution_id",
              "dispatch_receipt_id",
              "request",
              "payload",
              "lease_owner",
              "lease_fence",
              "actor_execution_id"
            ],
            "additional_stage_material": [],
            "authority": "EXACT_OPERATION_AND_STAGE_CONTRACT; APPLICABLE_NORMATIVE_DECISION_BEFORE_EFFECT",
            "signals": [
              "IDENTITY_AND_REVISION_ATTESTED",
              "CURRENT_STAGE_INPUTS_PRESENT",
              "HANDLER_COMPATIBLE",
              "EFFECT_AUTHORITY_WHEN_APPLICABLE"
            ],
            "on_missing": "UNDETERMINED_OR_BLOCK_DEPENDENT_OPERATION",
            "no_future_artifact_requirement": true
          },
          "outputs": [
            "effect_receipt",
            "readback"
          ],
          "handler": {
            "state": "IMPLEMENTED_CANDIDATE",
            "ref": "private.lf_sandbox_construction_apply_v2",
            "dependencies": []
          },
          "effect": "BOUNDED_MUTATION",
          "transition": "Por ahora únicamente INSERT_NEW en registro de corrida",
          "availability": "UNAVAILABLE_PENDING_AUTHENTICATED_EFFECT_AUTHORITY",
          "owner": "SANDBOX_ENVIRONMENT"
        },
        "UPDATE": {
          "purpose": "Construir una revisión sucesora de una construcción existente",
          "semantic_signals": [
            "preparar una revisión sucesora de una construcción aislada preservando la base"
          ],
          "stage": "CONSTRUCTION",
          "deterministic": {
            "required_current_inputs": [
              "execution_id",
              "dispatch_receipt_id",
              "base_bundle",
              "base_bundle_sha256",
              "authorized_delta"
            ],
            "additional_stage_material": [],
            "authority": "EXACT_OPERATION_AND_STAGE_CONTRACT; APPLICABLE_NORMATIVE_DECISION_BEFORE_EFFECT",
            "signals": [
              "IDENTITY_AND_REVISION_ATTESTED",
              "CURRENT_STAGE_INPUTS_PRESENT",
              "HANDLER_COMPATIBLE",
              "EFFECT_AUTHORITY_WHEN_APPLICABLE"
            ],
            "on_missing": "UNDETERMINED_OR_BLOCK_DEPENDENT_OPERATION",
            "no_future_artifact_requirement": true
          },
          "outputs": [
            "successor_candidate",
            "impact_readback"
          ],
          "handler": {
            "state": "IMPLEMENTED_CANDIDATE",
            "ref": "private.lf_sandbox_prepare_successor_v2",
            "dependencies": []
          },
          "effect": "READ_ONLY",
          "transition": "Prepare an unregistered successor bundle from exact pinned base and delta; no overwrite, registration or authorization",
          "availability": "EXPERIMENTAL_CANDIDATE_ONLY",
          "owner": "SANDBOX_ENVIRONMENT"
        },
        "VALIDATE": {
          "purpose": "Validar material y readback contra evidencias de la etapa",
          "semantic_signals": [
            "contrastar evidencia de construcción aislada con requisitos; un registro de corrida no acredita calidad funcional"
          ],
          "stage": "VALIDATION",
          "deterministic": {
            "required_current_inputs": [
              "execution_id",
              "dispatch_receipt_id"
            ],
            "additional_stage_material": [],
            "authority": "EXACT_OPERATION_AND_STAGE_CONTRACT; APPLICABLE_NORMATIVE_DECISION_BEFORE_EFFECT",
            "signals": [
              "IDENTITY_AND_REVISION_ATTESTED",
              "CURRENT_STAGE_INPUTS_PRESENT",
              "HANDLER_COMPATIBLE",
              "EFFECT_AUTHORITY_WHEN_APPLICABLE"
            ],
            "on_missing": "UNDETERMINED_OR_BLOCK_DEPENDENT_OPERATION",
            "no_future_artifact_requirement": true
          },
          "outputs": [
            "run_record_verification",
            "construction_validation_pending"
          ],
          "handler": {
            "state": "IMPLEMENTED_CANDIDATE",
            "ref": "private.lf_sandbox_run_inspect_v2",
            "dependencies": []
          },
          "effect": "READ_ONLY",
          "transition": "Valida registro/recibo; no califica solución",
          "availability": "EXPERIMENTAL_CANDIDATE_ONLY",
          "owner": "SANDBOX_ENVIRONMENT"
        },
        "RECOVER": {
          "purpose": "Consultar evidencia y recuperar efecto interrumpido sin duplicarlo",
          "semantic_signals": [
            "comprobar el recibo de una construcción interrumpida antes de repetir efectos"
          ],
          "stage": "RECOVERY",
          "deterministic": {
            "required_current_inputs": [
              "execution_id",
              "dispatch_receipt_id"
            ],
            "additional_stage_material": [],
            "authority": "EXACT_OPERATION_AND_STAGE_CONTRACT; APPLICABLE_NORMATIVE_DECISION_BEFORE_EFFECT",
            "signals": [
              "IDENTITY_AND_REVISION_ATTESTED",
              "CURRENT_STAGE_INPUTS_PRESENT",
              "HANDLER_COMPATIBLE",
              "EFFECT_AUTHORITY_WHEN_APPLICABLE"
            ],
            "on_missing": "UNDETERMINED_OR_BLOCK_DEPENDENT_OPERATION",
            "no_future_artifact_requirement": true
          },
          "outputs": [
            "observed_effect_state",
            "receipt_or_pending"
          ],
          "handler": {
            "state": "IMPLEMENTED_CANDIDATE",
            "ref": "private.lf_sandbox_run_inspect_v2",
            "dependencies": []
          },
          "effect": "READ_ONLY",
          "transition": "Inspect effect receipt; does not restore an environment or coordinate work",
          "availability": "EXPERIMENTAL_CANDIDATE_ONLY",
          "owner": "SANDBOX_ENVIRONMENT"
        },
        "REUSE": {
          "purpose": "Obtener referencia verificable de resultado para evaluar reutilización",
          "semantic_signals": [
            "comparar evidencia y compatibilidad de construcciones anteriores sin transferir aprobaciones"
          ],
          "stage": "REUSE",
          "deterministic": {
            "required_current_inputs": [
              "execution_id",
              "dispatch_receipt_id"
            ],
            "additional_stage_material": [],
            "authority": "EXACT_OPERATION_AND_STAGE_CONTRACT; APPLICABLE_NORMATIVE_DECISION_BEFORE_EFFECT",
            "signals": [
              "IDENTITY_AND_REVISION_ATTESTED",
              "CURRENT_STAGE_INPUTS_PRESENT",
              "HANDLER_COMPATIBLE",
              "EFFECT_AUTHORITY_WHEN_APPLICABLE"
            ],
            "on_missing": "UNDETERMINED_OR_BLOCK_DEPENDENT_OPERATION",
            "no_future_artifact_requirement": true
          },
          "outputs": [
            "existing_effect_receipt",
            "row_sha256"
          ],
          "handler": {
            "state": "IMPLEMENTED_CANDIDATE",
            "ref": "private.lf_sandbox_run_inspect_v2",
            "dependencies": []
          },
          "effect": "READ_ONLY",
          "transition": "No autoriza reutilización entre ejecuciones; compatibilidad se acredita aparte",
          "availability": "EXPERIMENTAL_CANDIDATE_ONLY",
          "owner": "SANDBOX_ENVIRONMENT"
        },
        "REVERT": {
          "purpose": "Restaurar material candidato como una nueva revisión sin alterar efectos persistentes",
          "semantic_signals": [
            "restaurar o compensar una construcción aislada bajo autorización específica"
          ],
          "stage": "COMPENSATION",
          "deterministic": {
            "required_current_inputs": [
              "execution_id",
              "dispatch_receipt_id",
              "base_bundle",
              "base_bundle_sha256",
              "restore_bundle",
              "restore_bundle_sha256"
            ],
            "additional_stage_material": [],
            "authority": "EXACT_OPERATION_AND_STAGE_CONTRACT; APPLICABLE_NORMATIVE_DECISION_BEFORE_EFFECT",
            "signals": [
              "IDENTITY_AND_REVISION_ATTESTED",
              "CURRENT_STAGE_INPUTS_PRESENT",
              "HANDLER_COMPATIBLE",
              "EFFECT_AUTHORITY_WHEN_APPLICABLE"
            ],
            "on_missing": "UNDETERMINED_OR_BLOCK_DEPENDENT_OPERATION",
            "no_future_artifact_requirement": true
          },
          "outputs": [
            "restore_candidate",
            "impact_readback"
          ],
          "handler": {
            "state": "IMPLEMENTED_CANDIDATE",
            "ref": "private.lf_sandbox_prepare_restore_v2",
            "dependencies": []
          },
          "effect": "READ_ONLY",
          "transition": "Prepare a new candidate with exact previous material; persistent compensation remains unsupported",
          "availability": "EXPERIMENTAL_CANDIDATE_ONLY",
          "owner": "SANDBOX_ENVIRONMENT",
          "unsupported_effects": [
            "PERSISTENT_COMPENSATION"
          ]
        },
        "CONSULT": {
          "purpose": "Consultar estado observado, resultados y evidencias",
          "semantic_signals": [
            "releer estado observado y recibos de una construcción aislada"
          ],
          "stage": "QUERY",
          "deterministic": {
            "required_current_inputs": [
              "execution_id",
              "dispatch_receipt_id"
            ],
            "additional_stage_material": [],
            "authority": "EXACT_OPERATION_AND_STAGE_CONTRACT; APPLICABLE_NORMATIVE_DECISION_BEFORE_EFFECT",
            "signals": [
              "IDENTITY_AND_REVISION_ATTESTED",
              "CURRENT_STAGE_INPUTS_PRESENT",
              "HANDLER_COMPATIBLE",
              "EFFECT_AUTHORITY_WHEN_APPLICABLE"
            ],
            "on_missing": "UNDETERMINED_OR_BLOCK_DEPENDENT_OPERATION",
            "no_future_artifact_requirement": true
          },
          "outputs": [
            "observed_run_state",
            "receipt"
          ],
          "handler": {
            "state": "IMPLEMENTED_CANDIDATE",
            "ref": "private.lf_sandbox_run_inspect_v2",
            "dependencies": []
          },
          "effect": "READ_ONLY",
          "transition": "No actualiza estado",
          "availability": "EXPERIMENTAL_CANDIDATE_ONLY",
          "owner": "SANDBOX_ENVIRONMENT"
        },
        "CLOSE": {
          "purpose": "Cerrar la integridad del material candidato y entregar evidencia sin aprobar calidad funcional",
          "semantic_signals": [
            "entregar resultados verificables de la construcción al Harness sin publicar ni activar"
          ],
          "stage": "CLOSURE",
          "deterministic": {
            "required_current_inputs": [
              "execution_id",
              "dispatch_receipt_id",
              "request",
              "expected_bundle_sha256"
            ],
            "additional_stage_material": [],
            "authority": "EXACT_OPERATION_AND_STAGE_CONTRACT; APPLICABLE_NORMATIVE_DECISION_BEFORE_EFFECT",
            "signals": [
              "IDENTITY_AND_REVISION_ATTESTED",
              "CURRENT_STAGE_INPUTS_PRESENT",
              "HANDLER_COMPATIBLE",
              "EFFECT_AUTHORITY_WHEN_APPLICABLE"
            ],
            "on_missing": "UNDETERMINED_OR_BLOCK_DEPENDENT_OPERATION",
            "no_future_artifact_requirement": true
          },
          "outputs": [
            "verified_candidate_bundle",
            "material_readback"
          ],
          "handler": {
            "state": "IMPLEMENTED_CANDIDATE",
            "ref": "private.lf_sandbox_close_material_v2",
            "dependencies": []
          },
          "effect": "READ_ONLY",
          "transition": "Recompute exact bound BUILD output and close material integrity only; quality and overall closure remain pending",
          "availability": "EXPERIMENTAL_CANDIDATE_ONLY",
          "owner": "SANDBOX_RESULT_EXPORT_AND_HARNESS_CLOSURE",
          "unsupported_effects": [
            "FUNCTIONAL_QUALIFICATION",
            "OVERALL_HARNESS_CLOSURE",
            "PERSISTENT_EFFECT_CLOSURE"
          ]
        }
      },
      "progressive_disclosure": {
        "schema_version": "LF_CAPABILITY_DESCRIPTOR_LEVELS_V1",
        "L0": {
          "purpose": "Identify a possible capability",
          "fields": [
            "purpose",
            "semantic_signals",
            "effect_authority"
          ],
          "source": "EXACT_MANIFEST_SUMMARY"
        },
        "L1": {
          "purpose": "Select an operation and check handler availability",
          "fields": [
            "operation_code",
            "purpose",
            "stage",
            "owner",
            "handler_state",
            "effect",
            "availability"
          ],
          "source": "EXACT_MANIFEST_SUMMARY"
        },
        "L2": {
          "purpose": "Read only the selected operation contract",
          "source": "EXACT_MANIFEST_OPERATION",
          "requires": [
            "operation_code"
          ]
        },
        "L3": {
          "purpose": "Execute using accredited inputs and authority",
          "source": "EXISTING_AUTHENTICATED_TRANSPORT_AND_OPERATION_CONTRACT",
          "descriptor_authorizes": false
        },
        "L4": {
          "purpose": "Read observed evidence and receipts",
          "source": "EXISTING_CANONICAL_READBACK",
          "descriptor_authorizes": false
        }
      },
      "adoption": {
        "mode": "INCREMENTAL_CONSERVATIVE",
        "phase_1": "DESCRIPTORS_AND_READ_ONLY_PROJECTION",
        "phase_2": "ISOLATED_ENVIRONMENT_ADAPTERS_AND_LIFECYCLE",
        "phase_3": "GOVERNED_OPERATIONAL_ACTIVATION",
        "preserve_existing_execution": true,
        "semantic_authorizes_effect": false
      },
      "environment_lifecycle": {
        "state": "EXPERIMENTAL_NOT_OFFERED",
        "contract_ref": "manifest.contract.experimental_environment",
        "owner": "SANDBOX_ENVIRONMENT",
        "coordination_owner": "ADAPTIVE_HARNESS",
        "scope": "DISPOSABLE_PG17_CI_ONLY",
        "does_not_replace_effect_ledger": true
      },
      "native_semantic_acceptance": {
        "schema_version": "LF_NATIVE_SEMANTIC_ACCEPTANCE_V1",
        "scope": "SANDBOX_ONLY",
        "status": "REQUIRED_BEFORE_OPERATIONAL_ACTIVATION",
        "model_calls": "NATIVE_ONLY_NO_PAID_API",
        "execution_owner": "ADAPTIVE_HARNESS",
        "decision_authority": false,
        "selection_method": "COMPARE_REQUEST_MEANING_AGAINST_ALL_ELIGIBLE_L0_L1_DESCRIPTORS; NO_KEYWORD_ONLY_ROUTING",
        "progressive_read": "L2_ONLY_FOR_SELECTED_OPERATION_OR_MATERIAL_AMBIGUITY",
        "outcomes": [
          "PROPOSE_OPERATION",
          "DEEPEN",
          "REUSE_OR_RECOVER",
          "NO_MATCH",
          "BLOCK_DEPENDENT_EFFECT"
        ],
        "required_evidence": [
          "literal_request",
          "exact_catalog_and_manifest_revision",
          "candidate_set_ref",
          "selected_operation_or_no_match",
          "reason_with_descriptor_refs",
          "requested_deeper_reads",
          "missing_stage_inputs",
          "unavailable_handler_disposition",
          "native_executor_provenance",
          "effect_authority_false"
        ],
        "validation": "Existing deterministic selector, admission, stage contract, authority and effect guard remain authoritative. Native semantic proposal cannot grant effects or claim execution. A different native provider must independently evaluate blind cases; fixtures and same-model replay cannot substitute.",
        "suite_ref": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_semantic_acceptance_v1.json",
        "requirement": "Both GPT_NATIVE and CLAUDE_NATIVE independent evaluation; actual discovery through authenticated carrier and complete catalog required for operational acceptance."
      }
    },
    "operation_descriptor": {
      "schema_version": "LF_SANDBOX_OPERATION_DESCRIPTOR_V1",
      "input": {
        "execution_id": "TEXT",
        "dispatch_receipt_id": "UUID",
        "operation_code": "TEXT_REQUIRED_ONLY_FOR_L2",
        "level": [
          "L0",
          "L1",
          "L2"
        ]
      },
      "output": {
        "operation_descriptor": "JSON_OBJECT",
        "bound_revision_sha256": "SHA256",
        "availability": "DECLARED_HANDLER_STATE",
        "effect_authority": false,
        "level": "L0_L1_L2"
      },
      "authority": "EXACT_BOUND_MANIFEST_AND_ENTRY_GUARD; PRE_BIND_DISCOVERY_USES_EXISTING_CATALOG_SOURCE"
    },
    "artifact_build": {
      "schema_version": "LF_SANDBOX_ARTIFACT_BUILD_V1",
      "scope": "SANDBOX_ONLY",
      "input": {
        "execution_id": "TEXT",
        "dispatch_receipt_id": "UUID",
        "request": {
          "target_kind": "CONTRACT_DEFINED_TEXT",
          "target_code": "CONTRACT_DEFINED_TEXT",
          "artifacts": [
            {
              "path": "SAFE_RELATIVE_PATH",
              "content": "UTF8_TEXT",
              "sha256": "SHA256"
            }
          ]
        }
      },
      "output": {
        "state": "CANDIDATE_PREPARED",
        "bundle_sha256": "SHA256",
        "bundle": "JSON_OBJECT",
        "publication_authorized": false
      },
      "authority": "EXACT_BOUND_MANIFEST_OPERATION_CONTRACT_DISPATCH_PIN",
      "effect": "READ_ONLY_CANDIDATE_ASSEMBLY"
    },
    "run_inspection": {
      "schema_version": "LF_SANDBOX_RUN_INSPECTION_V1",
      "input": {
        "execution_id": "TEXT",
        "dispatch_receipt_id": "UUID"
      },
      "output": {
        "state": [
          "NOT_STARTED",
          "EFFECT_RESERVED",
          "VERIFIED_RUN_RECORD",
          "BLOCK"
        ],
        "receipt": "EXACT_EFFECT_RECEIPT_IF_PRESENT",
        "construction_verified": false,
        "effect_authority": false
      },
      "authority": "EXACT_BOUND_MANIFEST_AND_DISPATCHED_RUN"
    },
    "experimental_environment": {
      "schema_version": "LF_SANDBOX_DISPOSABLE_ENVIRONMENT_V1",
      "scope": "SANDBOX_ONLY",
      "carrier": "CI_ISOLATED_EXPERIMENT",
      "network": "NONE",
      "credential_policy": "NO_HOSTED_CREDENTIALS",
      "workspace": "EPHEMERAL_DATABASE",
      "operations": {
        "CREATE": {
          "input": [
            "environment_ref",
            "image_digest"
          ],
          "output": [
            "environment_ref",
            "observed_isolation"
          ]
        },
        "LOAD": {
          "input": [
            "environment_ref",
            "bounded_dataset"
          ],
          "output": [
            "dataset_sha256"
          ]
        },
        "CHECKPOINT": {
          "input": [
            "environment_ref"
          ],
          "output": [
            "snapshot_ref",
            "snapshot_sha256"
          ]
        },
        "UPDATE": {
          "input": [
            "environment_ref",
            "expected_state_sha256",
            "typed_delta:{upserts,remove_ids}"
          ],
          "output": [
            "state_sha256",
            "base_checkpoint",
            "rows"
          ],
          "handler_ref": "environment_lifecycle_pg17.py:Environment.update",
          "scope": "DISPOSABLE_ENVIRONMENT_ONLY"
        },
        "RESTORE": {
          "input": [
            "environment_ref",
            "snapshot_ref",
            "snapshot_sha256"
          ],
          "output": [
            "state_sha256"
          ],
          "handler_ref": "environment_lifecycle_pg17.py:Environment.restore"
        },
        "INSPECT": {
          "input": [
            "environment_ref"
          ],
          "output": [
            "observed_state",
            "state_sha256"
          ]
        },
        "EXPORT": {
          "input": [
            "environment_ref",
            "expected_state_sha256"
          ],
          "output": [
            "artifact",
            "artifact_sha256"
          ]
        },
        "RELEASE": {
          "input": [
            "environment_ref"
          ],
          "output": [
            "verified_absent"
          ]
        },
        "CLOSE": {
          "input": [
            "environment_ref",
            "expected_state_sha256"
          ],
          "output": [
            "artifact",
            "artifact_sha256",
            "verified_absent"
          ],
          "handler_ref": "environment_lifecycle_pg17.py:Environment.close",
          "quality_verified": false,
          "publication_authorized": false
        }
      },
      "constraints": {
        "arbitrary_sql": false,
        "arbitrary_shell": false,
        "host_mounts": false,
        "privileged": false,
        "production_authorized": false,
        "operational_carrier_authorized": false
      },
      "image_ref": "postgres@sha256:00bc86618629af00d2937fdc5a5d63db3ff8450acf52f0636ec813c7f4902929",
      "checkpoint_persistence": {
        "mode": "EXISTING_GITHUB_ACTIONS_ARTIFACT",
        "retention_days": 30,
        "lineage": [
          "exact_source_sha",
          "workflow_run_id_and_attempt",
          "source_environment_ref",
          "image_digest",
          "artifact_sha256",
          "state_sha256"
        ],
        "successor_restore": "CI_FIXTURE_ONLY_NEW_CONTAINER",
        "runtime_authority": "REQUIRES_CANONICAL_AUTHENTICATED_SUCCESSOR_RECEIPT",
        "publication_authorized": false
      },
      "concurrent_update": "EXACT_OBSERVED_BASE_RECHECK_UNDER_TABLE_LOCK"
    },
    "pre_effect_identity": {
      "schema_version": "LF_SANDBOX_PRE_EFFECT_IDENTITY_V1",
      "implementation": "private.lf_sandbox_effect_identity_v2(text,uuid,jsonb,jsonb,text,bigint,text)",
      "availability": "CANDIDATE_INTERNAL_ONLY",
      "input_ref": "manifest.contract.effect_invocation.input",
      "outputs": [
        "execution_id",
        "dispatch_receipt_id",
        "operation_code",
        "actor_execution_id",
        "domain_code",
        "manifest_sha256",
        "contract_sha256",
        "policy_sha256",
        "effect_scope",
        "request_sha256",
        "dispatch_key",
        "writer_sha256",
        "row_key",
        "plan"
      ],
      "authority": false,
      "locks": "EXISTING_EXECUTION_AND_CONTRACT_LOCKS_SAME_TRANSACTION",
      "reservation": false,
      "usage": "Authenticated integration resolves exact identity and direct normative decision; apply recomputes the same identity under locks before reservation. An identity packet alone never authorizes effects.",
      "activation_blocked_until": "APPLICABLE_NORMATIVE_CONTROL"
    },
    "artifact_successor": {
      "schema_version": "LF_SANDBOX_ARTIFACT_SUCCESSOR_V1",
      "scope": "SANDBOX_ONLY",
      "input": {
        "execution_id": "TEXT",
        "dispatch_receipt_id": "UUID",
        "base_bundle": "EXACT_BUILD_BUNDLE",
        "base_bundle_sha256": "SHA256",
        "delta": {
          "upserts": "ARTIFACT_ARRAY",
          "remove_paths": "EXISTING_RELATIVE_PATH_ARRAY"
        }
      },
      "pins": [
        "base_bundle_sha256",
        "delta_sha256",
        "payload_sha256"
      ],
      "output": [
        "successor",
        "impact",
        "base_bundle_sha256",
        "delta_sha256"
      ],
      "authority": "EXACT_BOUND_BUILD_POLICY_AND_DERIVED_REQUEST; HISTORICAL_LINEAGE_UNATTESTED",
      "publication_authorized": false,
      "effect_authority": false
    },
    "artifact_restore": {
      "schema_version": "LF_SANDBOX_ARTIFACT_RESTORE_V1",
      "scope": "SANDBOX_ONLY",
      "input": [
        "execution_id",
        "dispatch_receipt_id",
        "base_bundle",
        "base_bundle_sha256",
        "restore_bundle",
        "restore_bundle_sha256"
      ],
      "pins": [
        "base_bundle_sha256",
        "restore_bundle_sha256",
        "delta_sha256",
        "payload_sha256"
      ],
      "output": [
        "successor",
        "impact",
        "restore_bundle_sha256"
      ],
      "authority": "EXACT_BOUND_BUILD_POLICY_AND_PINNED_MATERIAL; HISTORICAL_LINEAGE_UNATTESTED",
      "persistent_compensation_performed": false,
      "publication_authorized": false
    },
    "material_close": {
      "schema_version": "LF_SANDBOX_MATERIAL_READBACK_V1",
      "scope": "SANDBOX_ONLY",
      "input": [
        "execution_id",
        "dispatch_receipt_id",
        "request",
        "expected_bundle_sha256"
      ],
      "output": [
        "bundle",
        "material_readback",
        "material_readback_sha256"
      ],
      "state": "MATERIAL_CLOSED_QUALITY_PENDING",
      "overall_closed": false,
      "publication_authorized": false
    }
  },
  "delivery": {
    "mode": "SUPABASE_NATIVE_TRANSVERSAL_CAPABILITY",
    "implementation": "private.lf_sandbox_construction_apply_v2",
    "implementation_ref": "supabase://private/lf_sandbox_construction_apply_v2",
    "implementation_sha256": "3abf28ae1e12982bf483930c877dd77ef7469ba7cbde0712dc4c5473c725a38f",
    "planner": "private.lf_sandbox_construction_plan_v2",
    "operation_authority": "public.lf_operation_contracts.allowed.sandbox_construction",
    "carrier_state": "UNATTESTED_EFFECTS_BLOCKED_BEFORE_RESERVATION",
    "supported_effect_handlers": [
      {
        "invoker_ref": "private.lf_sandbox_run_record_v2(text,jsonb,jsonb)",
        "target": "public.lf_sandbox_runs",
        "kind": "INSERT_NEW",
        "dispatch": "STATIC_TYPED_ADAPTER",
        "other_handlers": "BLOCK_UNSUPPORTED"
      }
    ],
    "lifecycle_handlers": {
      "descriptor": "private.lf_sandbox_operation_describe_v2",
      "build": "private.lf_sandbox_prepare_bundle_v2",
      "inspect": "private.lf_sandbox_run_inspect_v2",
      "unsupported": [
        "PERSISTENT_COMPENSATION",
        "FUNCTIONAL_QUALIFICATION",
        "OVERALL_HARNESS_CLOSURE",
        "PERSISTENT_EFFECT_CLOSURE"
      ],
      "progressive_descriptor": "private.lf_sandbox_operation_descriptor_read_v2",
      "generic_projection": "private.lf_capability_operation_descriptor_project_v1",
      "update": "private.lf_sandbox_prepare_successor_v2",
      "revert": "private.lf_sandbox_prepare_restore_v2",
      "close": "private.lf_sandbox_close_material_v2"
    },
    "pre_effect_identity": "private.lf_sandbox_effect_identity_v2",
    "pre_reservation": {
      "state": "INSTALLATION_HOLD",
      "code": "SANDBOX_PRE_RESERVATION_AUTHORITY_NOT_CONNECTED",
      "identity_ref": "private.lf_sandbox_effect_identity_v2(text,uuid,jsonb,jsonb,text,bigint,text)",
      "identity_schema": "LF_SANDBOX_PRE_EFFECT_IDENTITY_V1",
      "identity_is_authority": false,
      "carrier_binding_pending": true
    },
    "historical_candidate": {
      "source_commit": "45fc152053e75310b4b290853de4180050ba51d0",
      "manifest_blob": "0375e24da8c22425a95bf70539c1b5df4780863b",
      "implementation_sha256": "923d72d8c46b949e752aed43130b8d6e3f7e3a211a7f7766b584788cc8841dd6",
      "installation_sha256": "3e0f758db70394b15b1df737b33e3aa369ff33629db562cc824b210a7ff431c6",
      "ci_job": 149124964407
    }
  },
  "installation": {
    "required": true,
    "route": "LF_MIGRATION_MERGE_TRAIN",
    "source_ref": "supabase/migrations/20261210171000_lf_sandbox_construction_install_safe_v2.sql",
    "source_sha256": "bbf70d199355e654cf365607cda4d8e60415fb79a644a65e8d13ce5f76080dcc",
    "grants_added": false
  },
  "dependencies": {
    "selector": {
      "capability_code": "CAPABILITY_SELECTOR",
      "version": "1.0.0",
      "manifest_sha256": "fd4d6b41303dad446873c9d9d9ad1e3a87461f880f458b68debfcacacb4c1ff3"
    },
    "admission": {
      "capability_code": "CONSUMER_ADMISSION",
      "version": "1.0.0",
      "manifest_sha256": "aac7876af1740b7828bb607eba448f9540ae3998a51fad6d5b21670d2f803135"
    },
    "governance": [
      "ORCHESTRATOR_EXECUTION_GUARD_V1"
    ]
  },
  "compatibility": {
    "contract_authority": "EXACT_CONTRACT",
    "version_authority": "LF_CAPABILITY_REGISTRY",
    "supersedes": "1.0.0",
    "contract_change": "REQUEST_AND_RESULT",
    "provided_interfaces": [
      {
        "interface_code": "SANDBOX_OPERATION_DESCRIPTOR_V1",
        "contract_sha256": "d74b6e9ce08cd4dc44dd874f527a5c510a1b158aa788c3ba6c9790ade027f75a",
        "consumer_scopes": [
          "OPERATION/ANALISIS_RIESGO_CONTENIDO_LF",
          "OPERATION/INGESTA_EMPRESARIAL_SALY",
          "OPERATION/CREACION_SKILL_LF",
          "OPERATION/CREACION_PERFIL_LF"
        ]
      }
    ],
    "consumer_scope_authority": "CANDIDATE_INTERFACE_COMPATIBILITY_ONLY; OPERATION_EFFECT_AUTHORITY_REQUIRED",
    "deferred_interfaces": [
      {
        "interface_code": "SANDBOX_ISOLATED_INSERT_V1",
        "contract_sha256": "115f320f0b6770623ff798f4d1c88c93b15e13af97777f885ef6f648f79b25b8",
        "consumer_scopes": [
          "OPERATION/ANALISIS_RIESGO_CONTENIDO_LF",
          "OPERATION/INGESTA_EMPRESARIAL_SALY"
        ]
      },
      {
        "interface_code": "SANDBOX_ARTIFACT_BUILD_V1",
        "contract_sha256": "b86502719e24d009809bb94dd65026c0c43016859e1ee68d1e6d702b3b4b8db7",
        "consumer_scopes": [
          "OPERATION/CREACION_SKILL_LF",
          "OPERATION/CREACION_PERFIL_LF"
        ]
      },
      {
        "interface_code": "SANDBOX_RUN_INSPECTION_V1",
        "contract_sha256": "3bd20e62d39030892ee7063b130f9005e60a220f185fc9266139afd4f3f2b015",
        "consumer_scopes": [
          "OPERATION/ANALISIS_RIESGO_CONTENIDO_LF",
          "OPERATION/INGESTA_EMPRESARIAL_SALY"
        ]
      }
    ]
  },
  "migration": {
    "mode": "INSTALLATION_ONLY_PENDING_EXACT_QUALIFICATION_AND_CURRENT",
    "activation_blocked_until": [
      "AUTHENTICATED_CARRIER",
      "EXACT_OPERATION_EFFECT_AUTHORITY",
      "APPLICABLE_NORMATIVE_CONTROL",
      "EXACT_REVISION_QUALIFICATION",
      "NATIVE_SEMANTIC_ACCEPTANCE_GPT_AND_CLAUDE"
    ]
  },
  "rollback": {
    "mode": "EXISTING_POINTER_AND_RETIREMENT_GOVERNANCE"
  },
  "usage": {
    "effect": "SANDBOX_ONLY",
    "operation": "RESOLVE_AND_APPLY_BOUNDED_SANDBOX_EFFECT",
    "coverage": "INSTALLATION_ONLY_NO_EFFECT_AUTHORITY",
    "validator_ref": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_safe_install_pg17.mjs",
    "entrypoint": "public.fn_lf_capability_bind_from_orchestrator_v1",
    "implementation": "private.lf_sandbox_construction_apply_v2"
  },
  "currentness": {
    "basis": "EXACT_GOVERNED_REGISTRATION_AND_QUALIFICATION_REQUIRED"
  }
}$manifest$::jsonb;
  expected constant text := 'c6c4a478991e064830dc0a80166b42b53c59cbb7dce92115a50808c45749d426';
  expected_contract constant text := '292394ef23f8c954d7e9662bf80790696ceacd90a9791d06276a97c36784fe7e';
  installed_functions constant jsonb := $functions${"lf_sandbox_construction_plan_v2":"857db1abf5e2a8bef877b2ffc250592b36da36cd4584bfc1de2388ee175e6063","lf_sandbox_run_record_v2":"5dee5e82a5cd2b32cd4c4d67128ffe373bd3825247eb0eb008286b0c68b61a5d","lf_sandbox_effect_identity_v2":"acf885a7ae015b55993bd073a9d4d805dc744286dfe44fd8e678b452282cbd0f","lf_sandbox_construction_apply_v2":"412d3a54ad155ca3cd2f5f953c1ad3622fe5d79d247db21e010fedc36c11b1de","lf_sandbox_bound_material_v2":"28ea4ac4c0565e9b6ef188d180f3c45ccb14414b3d178bb65becd19e12c2a9fb","lf_sandbox_operation_describe_v2":"fc306c6f4018bf676ebb07b863b5351415d852916d714d39c05fcfb66066380b","lf_sandbox_run_inspect_v2":"2abfcc3dc70afbc6e3e86d7933c5b153716f819302caee0a415498f33ff3edb9","lf_sandbox_prepare_bundle_v2":"b60e789ae220af1e2e95cc458499b776895776ad9094de43e27e98b7f96b37e5","lf_capability_operation_descriptor_project_v1":"f7659548539d5ed9e3d92c2cc6c4e27ed43c86a31ed2f946712d46ae79a7d677","lf_sandbox_operation_descriptor_read_v2":"3064ad16fa8a650e06849af3417ebcc34aad33917a1d6ade4e6f9c67bd6e3149","lf_sandbox_prepare_successor_v2":"e237b5c19e0f8033b4b3cb65a8cca9a4d1f748dfb0ff62023c1e974c7855d708","lf_sandbox_prepare_restore_v2":"9d6eb86e5b72dca1ae6f1945c0478bf1cb0f6b0d8b595482387e561f96f84abf","lf_sandbox_close_material_v2":"e13c085a8aa74e48d08d48d3398a1d68013c9a8d1dcfa4822f7b0373dd5e6a03"}$functions$::jsonb;
BEGIN
  SELECT count(*),min(e.execution_id) INTO n,train
  FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
    AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
    AND e.target_code='20261210174000_lf_sandbox_construction_register_safe_v2' AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
  IF n<>1 OR public.lf_router_downstream_authority_validate_v1(train)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
    RAISE EXCEPTION 'SANDBOX_REGISTER_TRAIN_AUTHORITY_REQUIRED';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('SANDBOX_CONSTRUCTION',0));
  IF private.lf_component_digest_v1(v_manifest) IS DISTINCT FROM expected
     OR private.lf_component_digest_v1(v_manifest->'contract') IS DISTINCT FROM expected_contract
     OR v_manifest#>>'{delivery,pre_reservation,state}' IS DISTINCT FROM 'INSTALLATION_HOLD'
     OR v_manifest#>>'{installation,source_sha256}' IS DISTINCT FROM 'bbf70d199355e654cf365607cda4d8e60415fb79a644a65e8d13ce5f76080dcc'
     OR jsonb_array_length(v_manifest#>'{compatibility,provided_interfaces}')<>1
     OR v_manifest#>>'{compatibility,provided_interfaces,0,interface_code}' IS DISTINCT FROM 'SANDBOX_OPERATION_DESCRIPTOR_V1'
     OR private.lf_component_digest_v1(v_manifest#>'{contract,operation_descriptor}') IS DISTINCT FROM v_manifest#>>'{compatibility,provided_interfaces,0,contract_sha256}'
  THEN RAISE EXCEPTION 'SANDBOX_REGISTER_MANIFEST_DRIFT'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.lf_operation_execution e
    JOIN public.lf_operation_execution_steps s ON s.execution_id=e.execution_id AND s.step_id='preflight' AND s.status='PASS_CLEAN'
    WHERE e.execution_id='EXEC-DB-TRAIN-PR5720-20261210171000-R48605415088' AND e.status='COMPLETED'
    AND s.evidence_payload#>>'{exact_target,source_sha256}'=v_manifest#>>'{installation,source_sha256}'
    AND s.evidence_payload#>>'{exact_target,head_sha}'='01e121b1a34bd93cf6f9731ea6a0170fcfd7bf04'
    AND s.evidence_payload#>>'{exact_target,target_path}'=v_manifest#>>'{installation,source_ref}'
  ) THEN RAISE EXCEPTION 'SANDBOX_INSTALLATION_TRAIN_EVIDENCE_REQUIRED'; END IF;
  SELECT count(*) INTO matched FROM jsonb_each_text(installed_functions) i(name,sha)
   JOIN pg_proc p ON p.proname=i.name JOIN pg_namespace ns ON ns.oid=p.pronamespace AND ns.nspname='private'
   WHERE encode(sha256(convert_to(p.prosrc,'UTF8')),'hex')=i.sha AND NOT p.prosecdef
   AND NOT has_function_privilege('anon',p.oid,'EXECUTE')
   AND NOT has_function_privilege('authenticated',p.oid,'EXECUTE')
   AND NOT has_function_privilege('service_role',p.oid,'EXECUTE')
   AND NOT has_function_privilege('supabase_read_only_user',p.oid,'EXECUTE');
  IF matched<>13 THEN RAISE EXCEPTION 'SANDBOX_INSTALLATION_READBACK_DRIFT'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.lf_capability_registry WHERE capability_code='SANDBOX_CONSTRUCTION' AND status='ACTIVE'
       AND entry_guard_required AND entry_guard_code='ORCHESTRATOR_EXECUTION_GUARD_V1')
     OR NOT EXISTS (SELECT 1 FROM public.lf_capability_version_registry WHERE capability_code='SANDBOX_CONSTRUCTION' AND version='1.0.0'
       AND manifest_sha256='5381e856889ff3893bad038e2bd7a46c5e8c6299555a000df4874c84868ad2ae' AND release_state='RELEASED')
     OR EXISTS (SELECT 1 FROM public.lf_capability_version_registry WHERE capability_code='SANDBOX_CONSTRUCTION' AND version='2.0.0')
     OR EXISTS (SELECT 1 FROM public.lf_capability_current WHERE capability_code='SANDBOX_CONSTRUCTION')
     OR EXISTS (SELECT 1 FROM public.lf_operation_contracts WHERE status='ACTIVE_ENFORCEMENT' AND allowed ? 'sandbox_construction')
     OR EXISTS (SELECT 1 FROM jsonb_each(v_manifest->'dependencies') d(key,value)
          WHERE d.key IN ('selector','admission') AND NOT EXISTS (
            SELECT 1 FROM public.lf_capability_current c WHERE c.capability_code=d.value->>'capability_code'
            AND c.version=d.value->>'version' AND c.manifest_sha256=d.value->>'manifest_sha256'))
  THEN RAISE EXCEPTION 'SANDBOX_REGISTER_PREIMAGE_DRIFT'; END IF;
  INSERT INTO public.lf_capability_version_registry(
    capability_code,version,version_major,version_minor,version_patch,release_state,
    manifest,manifest_sha256,source_ref,docs_ref,validator_ref,created_by_execution_id)
  VALUES('SANDBOX_CONSTRUCTION','2.0.0',2,0,0,'RELEASED',v_manifest,expected,
    'github://cristhianlujan/claude-persona-lf-patch@05be843d4c39991520b7b6bc2cd879360ae8ebea/' || (v_manifest#>>'{installation,source_ref}'),
    'github://cristhianlujan/claude-persona-lf-patch@05be843d4c39991520b7b6bc2cd879360ae8ebea/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/SANDBOX_CONSTRUCTION_TRANSVERSAL_DESIGN.md',
    'github://cristhianlujan/claude-persona-lf-patch@05be843d4c39991520b7b6bc2cd879360ae8ebea/sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_safe_install_pg17.mjs',train)
  RETURNING manifest_sha256 INTO observed;
  IF observed IS DISTINCT FROM expected OR EXISTS (SELECT 1 FROM public.lf_capability_current WHERE capability_code='SANDBOX_CONSTRUCTION')
     OR EXISTS (SELECT 1 FROM public.lf_qualification_receipts WHERE subject_type='CAPABILITY' AND subject_code='SANDBOX_CONSTRUCTION' AND revision_sha256=expected)
  THEN RAISE EXCEPTION 'SANDBOX_REGISTER_READBACK_INVALID'; END IF;
END $register$;
COMMIT;
