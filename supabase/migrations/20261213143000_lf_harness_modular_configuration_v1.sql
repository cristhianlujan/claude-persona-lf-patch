-- M2: register a scoped policy version only. Runtime activation and rule projection remain unchanged.
BEGIN;
DO $configuration$
DECLARE
  migration_name constant text := 'lf_harness_modular_configuration_v1';
  payload constant jsonb :=
$m2_policy$
{
  "policy_code": "POL-LF-HARNESS-MODULAR-CONFIGURATION",
  "policy_version": "v1.0",
  "scope": "PUBLIC_SOURCE_SANDBOX_NON_EFFECT",
  "modules": {
    "core": {
      "activation": "ENABLED",
      "required": true,
      "depends_on": [],
      "when": "AUTHORIZED_COGNITIVE_OPERATION",
      "rule_refs": [
        {
          "path": "AGENTS.md",
          "id": "ZERO_COST_ONLY"
        },
        {
          "path": "AGENTS.md",
          "id": "PRV-CFG-001"
        },
        {
          "path": "AGENTS.md",
          "id": "MANDATE_ENTRY_REQUIRED"
        },
        {
          "path": "AGENTS.md",
          "id": "mandatory exit readback"
        }
      ]
    },
    "lease_fence": {
      "activation": "ENABLED",
      "required": true,
      "depends_on": [
        "core"
      ],
      "when": "LOCAL_DISPATCH",
      "rule_refs": [
        {
          "path": "sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/operational.sql",
          "id": "lf_native_sandbox_claim_v1"
        },
        {
          "path": "sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/operational.sql",
          "id": "lf_native_sandbox_settle_v1"
        }
      ]
    },
    "claim": {
      "activation": "ENABLED",
      "required": true,
      "depends_on": [
        "core",
        "lease_fence"
      ],
      "when": "NATIVE_OFFER",
      "rule_refs": [
        {
          "path": "AGENTS.md",
          "id": "CANONICAL_CLAIM_RESPONSE_REQUIRED"
        },
        {
          "path": "AGENTS.md",
          "id": "NO_YIELD_ON_RUNNING_CI_OR_OPEN_CLAIM"
        }
      ]
    },
    "evaluate": {
      "activation": "ENABLED",
      "required": true,
      "depends_on": [
        "claim"
      ],
      "when": "CLAIMED_CONTRACT",
      "rule_refs": [
        {
          "path": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py",
          "id": "PREVENCIÓN APLICABLE"
        },
        {
          "path": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py",
          "id": "REGRESIÓN SEMÁNTICA"
        },
        {
          "path": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py",
          "id": "EVIDENCIA DE ESTADO"
        }
      ]
    },
    "recorder": {
      "activation": "ENABLED",
      "required": true,
      "depends_on": [
        "evaluate",
        "lease_fence"
      ],
      "when": "JUDGMENT_OR_RECOVERY_RESULT",
      "rule_refs": [
        {
          "path": "sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner.py",
          "id": "resolve_refusal"
        },
        {
          "path": "sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner.py",
          "id": "terminal_readback"
        }
      ]
    },
    "parent": {
      "activation": "CONDITIONAL",
      "required": true,
      "depends_on": [
        "core",
        "recorder"
      ],
      "when": "EXPLICIT_PARENT_CONTRACT",
      "rule_refs": [
        {
          "path": "AGENTS.md",
          "id": "PARENT_EXECUTION_ENSURE_ACTIVE"
        },
        {
          "path": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py",
          "id": "CIERRE JERÁRQUICO"
        }
      ]
    },
    "ci": {
      "activation": "CONDITIONAL",
      "required": true,
      "depends_on": [
        "core"
      ],
      "when": "EXACT_CARRIER_CI_RUN",
      "rule_refs": [
        {
          "path": "CLAUDE.md",
          "id": "NO_LOGS_WHILE_IN_PROGRESS"
        },
        {
          "path": "CLAUDE.md",
          "id": "NO_YIELD_ON_RUNNING_CI_OR_OPEN_CLAIM"
        },
        {
          "path": "CLAUDE.md",
          "id": "WORK_WHILE_CI_RUNS"
        }
      ]
    },
    "publication": {
      "activation": "DISABLED",
      "required": true,
      "depends_on": [
        "ci"
      ],
      "when": "AUTHORIZED_PUBLICATION",
      "rule_refs": [
        {
          "path": "CLAUDE.md",
          "id": "One merge path to `main`: the Train queue"
        },
        {
          "path": "CLAUDE.md",
          "id": "NO_PENDING_CLOSURE_AND_AUTO_MERGE"
        },
        {
          "path": "CLAUDE.md",
          "id": "PASE required check"
        }
      ]
    },
    "ddl": {
      "activation": "DISABLED",
      "required": true,
      "depends_on": [
        "publication"
      ],
      "when": "REQUIRED_PERSISTENT_DDL",
      "rule_refs": [
        {
          "path": "CLAUDE.md",
          "id": "Mandatory database migration route"
        },
        {
          "path": "CLAUDE.md",
          "id": "GOVERNED_DB_MATERIALIZATION_REQUIRED"
        }
      ]
    },
    "declarative_dml": {
      "activation": "DISABLED",
      "required": true,
      "depends_on": [
        "publication"
      ],
      "when": "REQUIRED_PERSISTENT_DECLARATION",
      "rule_refs": [
        {
          "path": "AGENTS.md",
          "id": "GOVERNED_DB_MATERIALIZATION_REQUIRED"
        },
        {
          "path": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py",
          "id": "CONTRACT_SEED_BEFORE_CONSUMER"
        }
      ]
    },
    "effect_authority": {
      "activation": "DISABLED",
      "required": true,
      "depends_on": [
        "lease_fence",
        "recorder",
        "declarative_dml"
      ],
      "when": "AUTHORIZED_EFFECT",
      "rule_refs": [
        {
          "path": "supabase/functions/lf-profiles-governance-caller-v1/harness_lifecycle.ts",
          "id": "transition_decide"
        },
        {
          "path": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py",
          "id": "INTEGRACIÓN MATERIAL"
        },
        {
          "path": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py",
          "id": "prepare_judgment_anchor"
        }
      ]
    },
    "learning": {
      "activation": "CONDITIONAL",
      "required": true,
      "depends_on": [
        "recorder"
      ],
      "when": "VERIFIED_DEFECT_WITH_LEARNING_OBLIGATION",
      "rule_refs": [
        {
          "path": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py",
          "id": "APRENDIZAJE PREVENTIVO"
        },
        {
          "path": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py",
          "id": "prepare_learning"
        }
      ]
    }
  }
}
$m2_policy$::jsonb;
  code constant text := payload->>'policy_code';
  revision constant text := payload->>'policy_version';
  sha constant text := encode(extensions.digest(convert_to(payload::text,'UTF8'),'sha256'),'hex');
  train public.lf_operation_execution%ROWTYPE;
BEGIN
  SELECT * INTO STRICT train FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
    AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
    AND e.target_code~('^[0-9]{14}_'||migration_name||'$')
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',
      left(e.target_code,14),'-R',e.manifest->>'train_run_id');
  IF public.lf_router_downstream_authority_validate_v1(train.execution_id)->>'code'
     IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
    RAISE EXCEPTION 'HARNESS_MODULAR_CONFIGURATION_TRAIN_AUTHORITY_REQUIRED';
  END IF;

  INSERT INTO public.lf_activos (
    codigo_activo,nombre_canonico,tipo_activo,subtipo_activo,
    estado_documental,estado_operativo,version,url,owner_name,nivel_control,
    formato_nativo,runtime_estado,impacto_automatico,ruta_esperada,tipo_original,
    estado_original,accion_migracion,rol_arquitectura,ultima_revision,
    source_spreadsheet_id,source_spreadsheet_title,source_sheet_name,
    source_row_number,migration_batch_id,raw_payload,metadata,
    created_by_execution_id,updated_by_execution_id
  ) VALUES (
    code,'Configuración modular del Harness cognitivo','REGLA','POLICY_OPERATION_GOV',
    'VIGENTE','ACTIVO',revision,'supabase://public/lf_policy_versions/'||code||'/'||revision,
    'LF_GOVERNANCE','GOVERNANCE_ENFORCED','SUPABASE_JSONB','NO_APLICA','BLOQUEADO',
    'Supabase/public/lf_policy_versions/'||code,'POLICY','NUEVO_CANONICO','INVENTARIADO_SUPABASE',
    'Scoped configuration for the existing no-effect Harness carrier',CURRENT_DATE::text,
    'SUPABASE_DIRECT_INVENTORY','LF_SUPABASE_SANDBOX','public.lf_activos',0,
    gen_random_uuid(),jsonb_build_object('key',code,'class','POLICY'),
    jsonb_build_object('policy_kind','HARNESS_MODULAR_CONFIGURATION','scope',payload->>'scope',
      'transversal',false,'router_required',false),
    train.execution_id,train.execution_id
  ) ON CONFLICT (codigo_activo) DO NOTHING;

  IF NOT EXISTS (SELECT 1 FROM public.lf_activos a WHERE a.codigo_activo=code
    AND a.tipo_activo='REGLA' AND a.subtipo_activo='POLICY_OPERATION_GOV'
    AND a.archived_at IS NULL AND a.metadata->>'policy_kind'='HARNESS_MODULAR_CONFIGURATION'
    AND a.metadata->>'scope'=payload->>'scope'
    AND a.metadata->'transversal'='false'::jsonb AND a.metadata->'router_required'='false'::jsonb)
  THEN RAISE EXCEPTION 'HARNESS_MODULAR_CONFIGURATION_ASSET_DRIFT'; END IF;

  INSERT INTO public.lf_policy_versions (
    policy_code,policy_version,policy_payload,policy_sha,status,effective_at,source_ref,
    created_by_execution_id,updated_by_execution_id
  ) VALUES (code,revision,payload,sha,'ACTIVE',clock_timestamp(),train.target_path,
            train.execution_id,train.execution_id)
  ON CONFLICT (policy_code,policy_version) DO NOTHING;

  IF (SELECT count(*) FROM public.lf_policy_versions v WHERE v.policy_code=code AND v.status='ACTIVE')<>1
    OR NOT EXISTS (SELECT 1 FROM public.lf_policy_versions v WHERE v.policy_code=code
      AND v.policy_version=revision AND v.status='ACTIVE' AND v.policy_payload=payload
      AND v.policy_sha=sha AND v.source_ref=train.target_path)
    OR EXISTS (SELECT 1 FROM public.lf_operation_policy_bindings b WHERE b.policy_code=code)
  THEN RAISE EXCEPTION 'HARNESS_MODULAR_CONFIGURATION_READBACK_MISMATCH'; END IF;
END
$configuration$;
COMMIT;
