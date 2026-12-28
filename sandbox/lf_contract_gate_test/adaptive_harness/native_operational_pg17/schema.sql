-- PG17 sandbox schema projection. No copied execution data or credentials.
-- External FK targets outside the selected runtime are not cloned.
-- Isolated workflow container only, never apply on linked Supabase.
\set ON_ERROR_STOP on
SELECT current_database()='postgres' AND current_setting('server_version_num')::integer BETWEEN 170000 AND 179999
 AND to_regclass('public.lf_operation_execution') IS NULL AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
CREATE SCHEMA private; CREATE SCHEMA plataforma; CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE ROLE anon NOLOGIN; CREATE ROLE authenticated NOLOGIN; CREATE ROLE service_role NOLOGIN;
SET search_path=public,private,plataforma,extensions;

-- Projection of the canonical policy registry columns used by local admission.
-- This schema is loaded only in the disposable PG17 carrier.
CREATE TABLE public.lf_policy_versions (
 policy_code text NOT NULL,
 policy_version text NOT NULL,
 policy_payload jsonb NOT NULL,
 policy_sha text NOT NULL CHECK (policy_sha ~ '^[0-9a-f]{64}$'),
 status text NOT NULL CHECK (status IN ('ACTIVE','SUPERSEDED','CANDIDATE','RETIRED')),
 effective_at timestamptz NOT NULL DEFAULT now(),
 source_ref text,
 PRIMARY KEY (policy_code, policy_version),
 UNIQUE (policy_code, policy_sha)
);
CREATE UNIQUE INDEX ux_lf_policy_versions_one_active
 ON public.lf_policy_versions (policy_code) WHERE status='ACTIVE';
CREATE TABLE "plataforma"."nucleo_aplicaciones" (
 "regla" text NOT NULL,
 "nodo" text NOT NULL,
 "modo" text DEFAULT 'HEREDA'::text NOT NULL,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE "plataforma"."nucleo_hechos" (
 "codigo" text NOT NULL,
 "campo_id" integer,
 "tipo_dato" text,
 "unidad" text,
 "descripcion" text,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL,
 "tabla_ref" text,
 "columna_ref" text
);
CREATE TABLE "plataforma"."nucleo_nodos" (
 "codigo" text NOT NULL,
 "padre" text,
 "nivel" text NOT NULL,
 "pantalla_id" integer,
 "nota" text,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE "plataforma"."nucleo_regla_pruebas" (
 "regla" text NOT NULL,
 "version" integer NOT NULL,
 "n" integer NOT NULL,
 "casuistica" text,
 "entrada" jsonb NOT NULL,
 "esperado" jsonb NOT NULL,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE "plataforma"."nucleo_regla_versiones" (
 "regla" text NOT NULL,
 "version" integer NOT NULL,
 "titulo" text NOT NULL,
 "descripcion" text NOT NULL,
 "condicion" jsonb,
 "efecto" text,
 "autoridad" text NOT NULL,
 "publicada_desde" timestamp with time zone,
 "exigible_desde" timestamp with time zone,
 "vigente_hasta" timestamp with time zone,
 "hash" text NOT NULL,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL,
 "estado" text DEFAULT 'CANDIDATA'::text NOT NULL,
 "impacto" text NOT NULL,
 "origen" jsonb NOT NULL,
 "ficha" jsonb NOT NULL,
 "plazo_dias" integer
);
CREATE TABLE "plataforma"."nucleo_reglas" (
 "codigo" text NOT NULL,
 "clave" text NOT NULL,
 "familia" text NOT NULL,
 "naturaleza" text NOT NULL,
 "estado" text DEFAULT 'CANDIDATA'::text NOT NULL,
 "regla_legacy_id" integer,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL,
 "capa_ejecucion" text
);
CREATE TABLE "private"."lf_execution_pins_v1" (
 "seq" bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
 "execution_id" text NOT NULL,
 "pin_kind" text NOT NULL,
 "pin_key" text DEFAULT ''::text NOT NULL,
 "pin_sha256" text NOT NULL,
 "pin_payload" jsonb DEFAULT '{}'::jsonb NOT NULL,
 "stage" text NOT NULL,
 "pinned_at" timestamp with time zone DEFAULT clock_timestamp() NOT NULL
);
CREATE TABLE "private"."lf_harness_dispatch_v1" (
 "dispatch_id" bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
 "execution_id" text NOT NULL,
 "operation_code" text NOT NULL,
 "cursor_step" text,
 "lane" text NOT NULL,
 "classification" text NOT NULL,
 "status" text DEFAULT 'QUEUED'::text NOT NULL,
 "claimed_by" text,
 "claimed_at" timestamp with time zone,
 "created_at" timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
 "closed_at" timestamp with time zone
);
CREATE TABLE "private"."lf_harness_evidence_integrity_patterns_v1" (
 "code" text NOT NULL,
 "pattern_regex" text NOT NULL,
 "active" boolean DEFAULT true NOT NULL,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE "private"."lf_harness_execution_deprecation_v1" (
 "execution_id" text NOT NULL,
 "cohort" text NOT NULL,
 "reason_code" text NOT NULL,
 "reason_text" text NOT NULL,
 "operation_code" text NOT NULL,
 "status_at_deprecation" text NOT NULL,
 "last_activity_at" timestamp with time zone NOT NULL,
 "deprecated_at" timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
 "deprecated_by" text DEFAULT CURRENT_USER NOT NULL
);
CREATE TABLE "private"."lf_harness_execution_escalation_v1" (
 "escalation_id" bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
 "execution_id" text NOT NULL,
 "cause_code" text NOT NULL,
 "policy_code" text NOT NULL,
 "operation_code" text NOT NULL,
 "sweep_class" text NOT NULL,
 "lane" text,
 "cursor_step" text,
 "blocking_code" text,
 "observed" interval NOT NULL,
 "limit_value" interval NOT NULL,
 "condition" jsonb NOT NULL,
 "escalated_at" timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
 "resolved_at" timestamp with time zone,
 "resolved_by" text,
 "resolution_evidence" jsonb
);
CREATE TABLE "private"."lf_harness_execution_status_map_v1" (
 "operation_code" text NOT NULL,
 "status" text NOT NULL,
 "closed_state" text NOT NULL
);
CREATE TABLE "private"."lf_harness_normalization_keys_v1" (
 "normalization_version" integer NOT NULL,
 "key_name" text NOT NULL,
 "reason" text NOT NULL,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE "private"."lf_harness_shadow_scope_v1" (
 "operation_code" text NOT NULL,
 "enabled" boolean NOT NULL,
 "classification_version" integer NOT NULL,
 "dependency_version" integer NOT NULL,
 "normalization_version" integer NOT NULL,
 "input_locators" jsonb DEFAULT '{}'::jsonb NOT NULL,
 "mode" text DEFAULT 'SHADOW'::text NOT NULL,
 "updated_at" timestamp with time zone DEFAULT now() NOT NULL,
 "reuse_targets" text[] DEFAULT '{}'::text[] NOT NULL
);
CREATE TABLE "private"."lf_harness_step_class_v1" (
 "operation_code" text NOT NULL,
 "classification_version" integer NOT NULL,
 "classified_for_revision_sha256" text NOT NULL,
 "step_id" text NOT NULL,
 "effect_class" text NOT NULL,
 "destination_phase" text,
 "facets" jsonb DEFAULT '[]'::jsonb NOT NULL,
 "dependency_mode" text DEFAULT 'DECLARED'::text NOT NULL,
 "parallel_group" text,
 "parallel_condition" text,
 "never_reuse" boolean DEFAULT false NOT NULL,
 "rationale" text NOT NULL,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE "private"."lf_harness_step_edges_v1" (
 "operation_code" text NOT NULL,
 "dependency_version" integer NOT NULL,
 "step_id" text NOT NULL,
 "input_kind" text NOT NULL,
 "depends_on_step_id" text,
 "derivation" text NOT NULL,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE "private"."lf_harness_step_refusals_v1" (
 "refusal_id" bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
 "execution_id" text NOT NULL,
 "step_id" text NOT NULL,
 "refused_at" timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
 "lease_owner" text NOT NULL,
 "lease_fence" bigint NOT NULL,
 "refused_by" text NOT NULL,
 "code" text,
 "output_sha256" text NOT NULL,
 "block_sha256" text,
 "step_contract_sha256" text NOT NULL,
 "result" jsonb NOT NULL
);
CREATE TABLE "private"."lf_lifecycle_stages_v1" (
 "stage" text NOT NULL,
 "ordinal" integer NOT NULL,
 "code" text NOT NULL,
 "nucleo_nodo" text NOT NULL,
 "effect_stage" boolean NOT NULL,
 "normative_basis" text NOT NULL,
 "required_pins" text[] DEFAULT '{}'::text[] NOT NULL,
 "allowed_status" text[] DEFAULT '{IN_PROGRESS}'::text[] NOT NULL
);
CREATE TABLE "private"."lf_operation_step_attempts_v1" (
 "attempt_id" bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
 "execution_id" text NOT NULL,
 "step_id" text NOT NULL,
 "step_order" integer NOT NULL,
 "attempt_no" integer NOT NULL,
 "tg_op" text NOT NULL,
 "step_status" text NOT NULL,
 "step_observed_at" timestamp with time zone,
 "recorded_at" timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
 "operation_code" text NOT NULL,
 "target_code" text NOT NULL,
 "operation_revision_sha256" text,
 "contract_source" text NOT NULL,
 "identity_verifiable" boolean NOT NULL,
 "execution_mode" text,
 "model_id" text,
 "classification_version" integer,
 "dependency_version" integer,
 "normalization_version" integer,
 "effect_class" text NOT NULL,
 "outcome" text NOT NULL,
 "build_sha256" text NOT NULL,
 "artifact_sha256" text NOT NULL,
 "evaluation_sha256" text NOT NULL,
 "build_inputs" jsonb NOT NULL,
 "build_inputs_complete" boolean NOT NULL,
 "missing_inputs" jsonb,
 "dependency_source" text,
 "reuse_decision" text NOT NULL,
 "reuse_reason" text,
 "would_reuse_from_attempt_id" bigint,
 "artifact_equal_to_reuse_source" boolean,
 "effect_idempotency_key" text,
 "effect_repeat_of_attempt_id" bigint,
 "rerun_required_facets" jsonb,
 "artifact_bytes" integer,
 "tokens_in" integer,
 "tokens_out" integer,
 "model_calls" integer,
 "worker_ms" integer,
 "judge_ms" integer,
 "telemetry_source" text,
 "wall_ms_since_previous_attempt" numeric,
 "harness_overhead_ms" numeric NOT NULL,
 "evidence_integrity_findings" jsonb DEFAULT '[]'::jsonb NOT NULL,
 "judge_tokens_in" integer,
 "judge_tokens_out" integer,
 "judge_model_calls" integer
);
CREATE TABLE "private"."lf_operation_step_stages_v1" (
 "operation_code" text NOT NULL,
 "step_id" text NOT NULL,
 "stage" text NOT NULL
);
CREATE TABLE "public"."lf_operation_contracts" (
 "operation_code" text NOT NULL,
 "contract_code" text NOT NULL,
 "contract_path" text NOT NULL,
 "contract_sha" text,
 "required_before_write" jsonb DEFAULT '[]'::jsonb NOT NULL,
 "allowed" jsonb DEFAULT '{}'::jsonb NOT NULL,
 "blocked" jsonb DEFAULT '[]'::jsonb NOT NULL,
 "required_after_write" jsonb DEFAULT '[]'::jsonb NOT NULL,
 "status" text DEFAULT 'CANDIDATO_READ_ONLY'::text NOT NULL,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL,
 "updated_at" timestamp with time zone DEFAULT now() NOT NULL,
 "created_by_execution_id" text DEFAULT 'UNKNOWN'::text NOT NULL,
 "updated_by_execution_id" text
);
CREATE TABLE "public"."lf_operation_execution" (
 "execution_id" text NOT NULL,
 "operation_code" text NOT NULL,
 "target_type" text NOT NULL,
 "target_code" text NOT NULL,
 "target_repo" text,
 "target_path" text,
 "status" text DEFAULT 'IN_PROGRESS'::text NOT NULL,
 "started_at" timestamp with time zone DEFAULT now() NOT NULL,
 "completed_at" timestamp with time zone,
 "manifest" jsonb DEFAULT '{}'::jsonb NOT NULL,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL,
 "updated_at" timestamp with time zone DEFAULT now() NOT NULL,
 "created_by_execution_id" text DEFAULT 'UNKNOWN'::text NOT NULL,
 "updated_by_execution_id" text,
 "idempotency_key" text,
 "request_sha256" text,
 "lease_owner" text,
 "lease_expires_at" timestamp with time zone,
 "lease_fence" bigint DEFAULT 0 NOT NULL,
 "checkpoint_seq" bigint DEFAULT 0 NOT NULL,
 "checkpoint_payload" jsonb DEFAULT '{}'::jsonb NOT NULL
);
CREATE TABLE "public"."lf_operation_execution_steps" (
 "execution_id" text NOT NULL,
 "step_order" integer NOT NULL,
 "step_id" text NOT NULL,
 "status" text NOT NULL,
 "evidence_ref" text,
 "evidence_payload" jsonb DEFAULT '{}'::jsonb NOT NULL,
 "observed_at" timestamp with time zone DEFAULT now() NOT NULL,
 "notes" text,
 "created_by_execution_id" text DEFAULT 'UNKNOWN'::text NOT NULL,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL,
 "updated_by_execution_id" text,
 "updated_at" timestamp with time zone
);
CREATE TABLE "public"."lf_operation_judges" (
 "operation_code" text NOT NULL,
 "judge_code" text NOT NULL,
 "judge_path" text NOT NULL,
 "judge_sha" text,
 "pass_if" jsonb DEFAULT '[]'::jsonb NOT NULL,
 "fail_if" jsonb DEFAULT '[]'::jsonb NOT NULL,
 "result_values" jsonb DEFAULT '["PASS", "FAIL", "BLOCKED"]'::jsonb NOT NULL,
 "status" text DEFAULT 'CANDIDATO_READ_ONLY'::text NOT NULL,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL,
 "updated_at" timestamp with time zone DEFAULT now() NOT NULL,
 "created_by_execution_id" text DEFAULT 'UNKNOWN'::text NOT NULL,
 "updated_by_execution_id" text
);
CREATE TABLE "public"."lf_operation_registry" (
 "operation_code" text NOT NULL,
 "version" text NOT NULL,
 "status" text NOT NULL,
 "source_model" text DEFAULT 'GIT_FIRST_YAML'::text NOT NULL,
 "source_repo" text NOT NULL,
 "source_paths" jsonb DEFAULT '[]'::jsonb NOT NULL,
 "notes" text,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL,
 "updated_at" timestamp with time zone DEFAULT now() NOT NULL,
 "operation_family" text,
 "operation_domain" text,
 "operation_type" text,
 "applies_to_asset_type" text,
 "created_by_execution_id" text DEFAULT 'UNKNOWN'::text NOT NULL,
 "updated_by_execution_id" text,
 "lifecycle_state_code" text NOT NULL
);
CREATE TABLE "public"."lf_operation_step_contracts" (
 "operation_code" text NOT NULL,
 "step_id" text NOT NULL,
 "step_order" integer NOT NULL,
 "execution_order" integer NOT NULL,
 "contract_code" text NOT NULL,
 "purpose" text NOT NULL,
 "input_required" jsonb DEFAULT '[]'::jsonb NOT NULL,
 "resolver_ref" text DEFAULT 'GPT_RUNTIME_WITH_SUPABASE_CONTEXT'::text NOT NULL,
 "output_payload" jsonb DEFAULT '[]'::jsonb NOT NULL,
 "pass_condition" jsonb DEFAULT '{}'::jsonb NOT NULL,
 "block_condition" jsonb DEFAULT '{}'::jsonb NOT NULL,
 "blocking_code" text NOT NULL,
 "mini_judge_code" text NOT NULL,
 "required_evidence_keys" jsonb DEFAULT '[]'::jsonb NOT NULL,
 "next_if_pass" text,
 "next_if_blocked" text,
 "status" text DEFAULT 'ACTIVE'::text NOT NULL,
 "notes" text,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL,
 "updated_at" timestamp with time zone DEFAULT now() NOT NULL,
 "execution_sql" text,
 "fail_condition" jsonb,
 "created_by_execution_id" text DEFAULT 'UNKNOWN'::text NOT NULL,
 "updated_by_execution_id" text
);
CREATE TABLE "public"."lf_operation_step_judge_bindings" (
 "operation_code" text NOT NULL,
 "step_order" integer NOT NULL,
 "step_id" text NOT NULL,
 "judge_code" text NOT NULL,
 "clean_result_value" text NOT NULL,
 "blocked_result_value" text NOT NULL,
 "return_result_value" text NOT NULL,
 "required_evidence_keys" jsonb DEFAULT '[]'::jsonb NOT NULL,
 "status" text DEFAULT 'ACTIVE_ENFORCEMENT'::text NOT NULL,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL,
 "updated_at" timestamp with time zone DEFAULT now() NOT NULL,
 "created_by_execution_id" text DEFAULT 'UNKNOWN'::text NOT NULL,
 "updated_by_execution_id" text
);
CREATE TABLE "public"."lf_operation_steps" (
 "operation_code" text NOT NULL,
 "step_order" integer NOT NULL,
 "step_id" text NOT NULL,
 "required" boolean DEFAULT true NOT NULL,
 "evidence_required" text NOT NULL,
 "source_path" text NOT NULL,
 "source_sha" text,
 "active" boolean DEFAULT true NOT NULL,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL,
 "updated_at" timestamp with time zone DEFAULT now() NOT NULL,
 "execution_order" integer,
 "created_by_execution_id" text DEFAULT 'UNKNOWN'::text NOT NULL,
 "updated_by_execution_id" text
);
CREATE TABLE "public"."lf_router_action_registry" (
 "asset_type" text NOT NULL,
 "action_code" text NOT NULL,
 "operation_code" text,
 "operation_resolution" text DEFAULT 'STATIC'::text NOT NULL,
 "requires_existing_target" boolean DEFAULT true NOT NULL,
 "requires_missing_target" boolean DEFAULT false NOT NULL,
 "write_allowed" boolean DEFAULT false NOT NULL,
 "status" text DEFAULT 'ACTIVE'::text NOT NULL,
 "notes" text,
 "created_by_execution_id" text NOT NULL,
 "updated_by_execution_id" text,
 "created_at" timestamp with time zone DEFAULT now() NOT NULL,
 "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE "plataforma"."nucleo_aplicaciones" ADD CONSTRAINT "nucleo_aplicaciones_modo_valido" CHECK (modo = ANY (ARRAY['HEREDA'::text, 'FIJA'::text, 'SOLO_AQUI'::text]));
ALTER TABLE "plataforma"."nucleo_aplicaciones" ADD CONSTRAINT "nucleo_aplicaciones_pkey" PRIMARY KEY (regla, nodo);
ALTER TABLE "plataforma"."nucleo_hechos" ADD CONSTRAINT "nucleo_hechos_calculado_completo" CHECK (campo_id IS NOT NULL OR columna_ref IS NOT NULL OR tipo_dato IS NOT NULL AND unidad IS NOT NULL AND length(btrim(COALESCE(descripcion, ''::text))) >= 10);
ALTER TABLE "plataforma"."nucleo_hechos" ADD CONSTRAINT "nucleo_hechos_campo_id_key" UNIQUE (campo_id);
ALTER TABLE "plataforma"."nucleo_hechos" ADD CONSTRAINT "nucleo_hechos_campo_por_id" CHECK (campo_id IS NULL OR codigo = ('CAMPO-'::text || campo_id));
ALTER TABLE "plataforma"."nucleo_hechos" ADD CONSTRAINT "nucleo_hechos_campo_sin_copia" CHECK (campo_id IS NULL OR tipo_dato IS NULL AND descripcion IS NULL);
ALTER TABLE "plataforma"."nucleo_hechos" ADD CONSTRAINT "nucleo_hechos_columna_por_ref" CHECK (columna_ref IS NULL OR codigo = ((('COL-'::text || tabla_ref) || '.'::text) || columna_ref) AND tipo_dato IS NULL AND descripcion IS NULL);
ALTER TABLE "plataforma"."nucleo_hechos" ADD CONSTRAINT "nucleo_hechos_origen_unico" CHECK (((campo_id IS NOT NULL)::integer + (columna_ref IS NOT NULL)::integer) <= 1 AND (tabla_ref IS NULL) = (columna_ref IS NULL));
ALTER TABLE "plataforma"."nucleo_hechos" ADD CONSTRAINT "nucleo_hechos_pkey" PRIMARY KEY (codigo);
ALTER TABLE "plataforma"."nucleo_hechos" ADD CONSTRAINT "nucleo_hechos_unidad_valida" CHECK (unidad IS NULL OR (unidad = ANY (ARRAY['veces'::text, 'cantidad'::text, 'segundos'::text, 'minutos'::text, 'horas'::text, 'dias'::text, 'meses'::text, 'milisegundos'::text, 'proporcion'::text, 'soles'::text, 'ninguna'::text])));
ALTER TABLE "plataforma"."nucleo_hechos" ADD CONSTRAINT "plataforma_no_campo_legado" CHECK (campo_id IS NULL);
ALTER TABLE "plataforma"."nucleo_nodos" ADD CONSTRAINT "nucleo_nodos_nivel_valido" CHECK (nivel = ANY (ARRAY['GLOBAL'::text, 'AMBITO'::text, 'MODULO'::text, 'PANTALLA'::text, 'COMPONENTE'::text]));
ALTER TABLE "plataforma"."nucleo_nodos" ADD CONSTRAINT "nucleo_nodos_pantalla_coherente" CHECK ((nivel = 'PANTALLA'::text) = (pantalla_id IS NOT NULL));
ALTER TABLE "plataforma"."nucleo_nodos" ADD CONSTRAINT "nucleo_nodos_pantalla_id_key" UNIQUE (pantalla_id);
ALTER TABLE "plataforma"."nucleo_nodos" ADD CONSTRAINT "nucleo_nodos_pantalla_por_id" CHECK (nivel <> 'PANTALLA'::text OR codigo = ('PANTALLA-'::text || pantalla_id));
ALTER TABLE "plataforma"."nucleo_nodos" ADD CONSTRAINT "nucleo_nodos_pkey" PRIMARY KEY (codigo);
ALTER TABLE "plataforma"."nucleo_nodos" ADD CONSTRAINT "nucleo_nodos_raiz_unica" CHECK ((nivel = 'GLOBAL'::text) = (padre IS NULL));
ALTER TABLE "plataforma"."nucleo_regla_pruebas" ADD CONSTRAINT "nucleo_regla_pruebas_pkey" PRIMARY KEY (regla, version, n);
ALTER TABLE "plataforma"."nucleo_regla_versiones" ADD CONSTRAINT "nucleo_regla_versiones_pkey" PRIMARY KEY (regla, version);
ALTER TABLE "plataforma"."nucleo_regla_versiones" ADD CONSTRAINT "nucleo_versiones_descripcion_minima" CHECK (length(btrim(descripcion)) >= 20);
ALTER TABLE "plataforma"."nucleo_regla_versiones" ADD CONSTRAINT "nucleo_versiones_estado" CHECK (estado = ANY (ARRAY['CANDIDATA'::text, 'PUBLICADA'::text, 'DESCARTADA'::text]));
ALTER TABLE "plataforma"."nucleo_regla_versiones" ADD CONSTRAINT "nucleo_versiones_exigible_tras_publicacion" CHECK (exigible_desde >= publicada_desde);
ALTER TABLE "plataforma"."nucleo_regla_versiones" ADD CONSTRAINT "nucleo_versiones_ficha" CHECK (jsonb_typeof(ficha) = 'object'::text);
ALTER TABLE "plataforma"."nucleo_regla_versiones" ADD CONSTRAINT "nucleo_versiones_impacto" CHECK (impacto = ANY (ARRAY['NINGUNO'::text, 'REVISAR'::text, 'IMPLEMENTAR'::text]));
ALTER TABLE "plataforma"."nucleo_regla_versiones" ADD CONSTRAINT "nucleo_versiones_intervalo_valido" CHECK (vigente_hasta IS NULL OR vigente_hasta >= publicada_desde);
ALTER TABLE "plataforma"."nucleo_regla_versiones" ADD CONSTRAINT "nucleo_versiones_origen" CHECK (jsonb_typeof(origen) = 'object'::text AND ((origen ->> 'tipo'::text) = ANY (ARRAY['IG'::text, 'CHAT'::text, 'PERSONA'::text, 'MIGRACION'::text])) AND length(btrim(COALESCE(origen ->> 'ref'::text, ''::text))) >= 3 AND length(btrim(COALESCE(origen ->> 'solicitante'::text, ''::text))) >= 3);
ALTER TABLE "plataforma"."nucleo_regla_versiones" ADD CONSTRAINT "nucleo_versiones_plazo" CHECK (plazo_dias IS NULL OR plazo_dias >= 0);
ALTER TABLE "plataforma"."nucleo_regla_versiones" ADD CONSTRAINT "nucleo_versiones_publicacion" CHECK ((estado = 'PUBLICADA'::text) = (publicada_desde IS NOT NULL) AND (publicada_desde IS NULL) = (exigible_desde IS NULL) AND (vigente_hasta IS NULL OR estado = 'PUBLICADA'::text));
ALTER TABLE "plataforma"."nucleo_regla_versiones" ADD CONSTRAINT "nucleo_versiones_version_positiva" CHECK (version >= 1);
ALTER TABLE "plataforma"."nucleo_reglas" ADD CONSTRAINT "nucleo_reglas_capa_ejecucion_valida" CHECK (capa_ejecucion = ANY (ARRAY['BACKEND'::text, 'FRONTEND'::text, 'AMBOS'::text]));
ALTER TABLE "plataforma"."nucleo_reglas" ADD CONSTRAINT "nucleo_reglas_clave_formato" CHECK (clave ~ '^[a-z][a-z0-9_]{2,80}$'::text);
ALTER TABLE "plataforma"."nucleo_reglas" ADD CONSTRAINT "nucleo_reglas_codigo_formato" CHECK (codigo ~ '^[A-Z][A-Z0-9_.-]{2,80}$'::text);
ALTER TABLE "plataforma"."nucleo_reglas" ADD CONSTRAINT "nucleo_reglas_estado_valido" CHECK (estado = ANY (ARRAY['BORRADOR'::text, 'CANDIDATA'::text, 'VIGENTE'::text, 'DEPRECADA'::text, 'RETIRADA'::text]));
ALTER TABLE "plataforma"."nucleo_reglas" ADD CONSTRAINT "nucleo_reglas_naturaleza_valida" CHECK (naturaleza = ANY (ARRAY['CONDUCTA'::text, 'DEFINICION'::text]));
ALTER TABLE "plataforma"."nucleo_reglas" ADD CONSTRAINT "nucleo_reglas_pkey" PRIMARY KEY (codigo);
ALTER TABLE "plataforma"."nucleo_reglas" ADD CONSTRAINT "nucleo_reglas_regla_legacy_id_key" UNIQUE (regla_legacy_id);
ALTER TABLE "plataforma"."nucleo_reglas" ADD CONSTRAINT "plataforma_no_regla_legada" CHECK (regla_legacy_id IS NULL);
ALTER TABLE "private"."lf_execution_pins_v1" ADD CONSTRAINT "lf_execution_pins_v1_pin_key_check" CHECK (length(pin_key) <= 200);
ALTER TABLE "private"."lf_execution_pins_v1" ADD CONSTRAINT "lf_execution_pins_v1_pin_kind_check" CHECK (pin_kind = ANY (ARRAY['OPERATION_REVISION'::text, 'STEP_CONTRACT_SET'::text, 'EFFECT_SCOPE'::text, 'RULE_PACKAGE'::text, 'CANDIDATE'::text, 'ARTIFACT'::text, 'VALIDATION_RECEIPT'::text, 'EVALUATION_RECEIPT'::text, 'PUBLICATION'::text, 'ACTIVATION'::text, 'RETIREMENT'::text, 'OWNER_LANE'::text]));
ALTER TABLE "private"."lf_execution_pins_v1" ADD CONSTRAINT "lf_execution_pins_v1_pin_payload_check" CHECK (jsonb_typeof(pin_payload) = 'object'::text AND octet_length(pin_payload::text) <= 262144);
ALTER TABLE "private"."lf_execution_pins_v1" ADD CONSTRAINT "lf_execution_pins_v1_pin_sha256_check" CHECK (pin_sha256 ~ '^[0-9a-f]{64}$'::text);
ALTER TABLE "private"."lf_execution_pins_v1" ADD CONSTRAINT "lf_execution_pins_v1_pkey" PRIMARY KEY (seq);
ALTER TABLE "private"."lf_harness_dispatch_v1" ADD CONSTRAINT "lf_harness_dispatch_v1_pkey" PRIMARY KEY (dispatch_id);
ALTER TABLE "private"."lf_harness_dispatch_v1" ADD CONSTRAINT "lf_harness_dispatch_v1_status_check" CHECK (status = ANY (ARRAY['QUEUED'::text, 'CLAIMED'::text, 'DONE'::text, 'SUPERSEDED'::text]));
ALTER TABLE "private"."lf_harness_evidence_integrity_patterns_v1" ADD CONSTRAINT "lf_harness_evidence_integrity_patterns_v1_pkey" PRIMARY KEY (code);
ALTER TABLE "private"."lf_harness_execution_deprecation_v1" ADD CONSTRAINT "lf_harness_execution_deprecation_v1_pkey" PRIMARY KEY (execution_id);
ALTER TABLE "private"."lf_harness_execution_escalation_v1" ADD CONSTRAINT "lf_harness_execution_escalation_v1_close_needs_evidence" CHECK (resolved_at IS NULL AND resolution_evidence IS NULL AND resolved_by IS NULL OR resolved_at IS NOT NULL AND resolved_by IS NOT NULL AND COALESCE(jsonb_typeof(resolution_evidence), ''::text) = 'object'::text AND COALESCE(resolution_evidence, '{}'::jsonb) <> '{}'::jsonb);
ALTER TABLE "private"."lf_harness_execution_escalation_v1" ADD CONSTRAINT "lf_harness_execution_escalation_v1_pkey" PRIMARY KEY (escalation_id);
ALTER TABLE "private"."lf_harness_execution_status_map_v1" ADD CONSTRAINT "lf_harness_execution_status_map_v1_closed_state_check" CHECK (closed_state = ANY (ARRAY['ACTIVE'::text, 'COMPLETED'::text, 'BLOCKED'::text, 'SUPERSEDED'::text, 'VOID'::text, 'CLOSED_OTHER'::text]));
ALTER TABLE "private"."lf_harness_execution_status_map_v1" ADD CONSTRAINT "lf_harness_execution_status_map_v1_pkey" PRIMARY KEY (operation_code, status);
ALTER TABLE "private"."lf_harness_normalization_keys_v1" ADD CONSTRAINT "lf_harness_normalization_keys_v1_normalization_version_check" CHECK (normalization_version > 0);
ALTER TABLE "private"."lf_harness_normalization_keys_v1" ADD CONSTRAINT "lf_harness_normalization_keys_v1_pkey" PRIMARY KEY (normalization_version, key_name);
ALTER TABLE "private"."lf_harness_normalization_keys_v1" ADD CONSTRAINT "lf_harness_normalization_keys_v1_reason_check" CHECK (reason = ANY (ARRAY['JUDGE_ENVELOPE'::text, 'RECORDER_ENVELOPE'::text, 'EXECUTION_IDENTIFIER'::text]));
ALTER TABLE "private"."lf_harness_shadow_scope_v1" ADD CONSTRAINT "lf_harness_shadow_scope_v1_input_locators_check" CHECK (jsonb_typeof(input_locators) = 'object'::text);
ALTER TABLE "private"."lf_harness_shadow_scope_v1" ADD CONSTRAINT "lf_harness_shadow_scope_v1_mode_check" CHECK (mode = ANY (ARRAY['SHADOW'::text, 'REUSE_PILOT'::text, 'REUSE_GOVERNED'::text]));
ALTER TABLE "private"."lf_harness_shadow_scope_v1" ADD CONSTRAINT "lf_harness_shadow_scope_v1_pilot_targets_check" CHECK (mode = 'SHADOW'::text OR mode = 'REUSE_PILOT'::text AND cardinality(reuse_targets) = 1 OR mode = 'REUSE_GOVERNED'::text AND cardinality(reuse_targets) > 0 AND array_position(reuse_targets, NULL::text) IS NULL AND array_position(reuse_targets, ''::text) IS NULL);
ALTER TABLE "private"."lf_harness_shadow_scope_v1" ADD CONSTRAINT "lf_harness_shadow_scope_v1_pkey" PRIMARY KEY (operation_code);
ALTER TABLE "private"."lf_harness_step_class_v1" ADD CONSTRAINT "lf_harness_step_class_v1_check" CHECK ((parallel_group IS NULL) = (parallel_condition IS NULL));
ALTER TABLE "private"."lf_harness_step_class_v1" ADD CONSTRAINT "lf_harness_step_class_v1_classification_version_check" CHECK (classification_version > 0);
ALTER TABLE "private"."lf_harness_step_class_v1" ADD CONSTRAINT "lf_harness_step_class_v1_classified_for_revision_sha256_check" CHECK (classified_for_revision_sha256 ~ '^[0-9a-f]{64}$'::text);
ALTER TABLE "private"."lf_harness_step_class_v1" ADD CONSTRAINT "lf_harness_step_class_v1_dependency_mode_check" CHECK (dependency_mode = ANY (ARRAY['DECLARED'::text, 'OBSERVED_CONSUMPTION'::text]));
ALTER TABLE "private"."lf_harness_step_class_v1" ADD CONSTRAINT "lf_harness_step_class_v1_destination_phase_check" CHECK (destination_phase = ANY (ARRAY['PRELIMINARY'::text, 'DEFINITIVE'::text]));
ALTER TABLE "private"."lf_harness_step_class_v1" ADD CONSTRAINT "lf_harness_step_class_v1_effect_class_check" CHECK (effect_class = ANY (ARRAY['EFFECT'::text, 'AUTHORIZATION'::text, 'DETERMINISTIC_READ'::text, 'COGNITIVE_RESULT'::text]));
ALTER TABLE "private"."lf_harness_step_class_v1" ADD CONSTRAINT "lf_harness_step_class_v1_facets_check" CHECK (jsonb_typeof(facets) = 'array'::text);
ALTER TABLE "private"."lf_harness_step_class_v1" ADD CONSTRAINT "lf_harness_step_class_v1_parallel_condition_check" CHECK (parallel_condition IS NULL OR parallel_condition = 'INDEPENDENCE_PROVEN_ON_FROZEN_CANDIDATE'::text);
ALTER TABLE "private"."lf_harness_step_class_v1" ADD CONSTRAINT "lf_harness_step_class_v1_pkey" PRIMARY KEY (operation_code, classification_version, step_id);
ALTER TABLE "private"."lf_harness_step_edges_v1" ADD CONSTRAINT "lf_harness_step_edges_v1_check" CHECK ((input_kind = 'STEP'::text) = (depends_on_step_id IS NOT NULL));
ALTER TABLE "private"."lf_harness_step_edges_v1" ADD CONSTRAINT "lf_harness_step_edges_v1_dependency_version_check" CHECK (dependency_version > 0);
ALTER TABLE "private"."lf_harness_step_edges_v1" ADD CONSTRAINT "lf_harness_step_edges_v1_derivation_check" CHECK (derivation = ANY (ARRAY['INFERRED_SEMANTIC'::text, 'OBSERVED_CONSUMPTION'::text]));
ALTER TABLE "private"."lf_harness_step_edges_v1" ADD CONSTRAINT "lf_harness_step_edges_v1_input_kind_check" CHECK (input_kind = ANY (ARRAY['STEP'::text, 'REQUEST'::text, 'CANDIDATE_TREE'::text, 'SOURCE_REVISION'::text, 'ALL_PRIOR'::text]));
ALTER TABLE "private"."lf_harness_step_edges_v1" ADD CONSTRAINT "lf_harness_step_edges_v1_operation_code_dependency_version__key" UNIQUE NULLS NOT DISTINCT (operation_code, dependency_version, step_id, input_kind, depends_on_step_id);
ALTER TABLE "private"."lf_harness_step_refusals_v1" ADD CONSTRAINT "lf_harness_step_refusals_v1_block_sha256_check" CHECK (block_sha256 ~ '^[0-9a-f]{64}$'::text);
ALTER TABLE "private"."lf_harness_step_refusals_v1" ADD CONSTRAINT "lf_harness_step_refusals_v1_output_sha256_check" CHECK (output_sha256 ~ '^[0-9a-f]{64}$'::text);
ALTER TABLE "private"."lf_harness_step_refusals_v1" ADD CONSTRAINT "lf_harness_step_refusals_v1_pkey" PRIMARY KEY (refusal_id);
ALTER TABLE "private"."lf_harness_step_refusals_v1" ADD CONSTRAINT "lf_harness_step_refusals_v1_refused_by_check" CHECK (refused_by = ANY (ARRAY['RECORDER'::text, 'HARNESS_NO_PROGRESS'::text, 'HARNESS_TYPED'::text]));
ALTER TABLE "private"."lf_harness_step_refusals_v1" ADD CONSTRAINT "lf_harness_step_refusals_v1_step_contract_sha256_check" CHECK (step_contract_sha256 ~ '^[0-9a-f]{64}$'::text);
ALTER TABLE "private"."lf_lifecycle_stages_v1" ADD CONSTRAINT "lf_lifecycle_stages_v1_code_check" CHECK (code ~ '^[A-Z][A-Z_]{2,40}$'::text);
ALTER TABLE "private"."lf_lifecycle_stages_v1" ADD CONSTRAINT "lf_lifecycle_stages_v1_code_key" UNIQUE (code);
ALTER TABLE "private"."lf_lifecycle_stages_v1" ADD CONSTRAINT "lf_lifecycle_stages_v1_normative_basis_check" CHECK (normative_basis = ANY (ARRAY['PINNED'::text, 'CURRENT'::text]));
ALTER TABLE "private"."lf_lifecycle_stages_v1" ADD CONSTRAINT "lf_lifecycle_stages_v1_ordinal_key" UNIQUE (ordinal);
ALTER TABLE "private"."lf_lifecycle_stages_v1" ADD CONSTRAINT "lf_lifecycle_stages_v1_pkey" PRIMARY KEY (stage);
ALTER TABLE "private"."lf_lifecycle_stages_v1" ADD CONSTRAINT "lf_lifecycle_stages_v1_stage_check" CHECK (stage ~ '^E([1-9]|1[0-3])$'::text);
ALTER TABLE "private"."lf_operation_step_attempts_v1" ADD CONSTRAINT "lf_operation_step_attempts_v1_artifact_sha256_check" CHECK (artifact_sha256 ~ '^[0-9a-f]{64}$'::text);
ALTER TABLE "private"."lf_operation_step_attempts_v1" ADD CONSTRAINT "lf_operation_step_attempts_v1_build_sha256_check" CHECK (build_sha256 ~ '^[0-9a-f]{64}$'::text);
ALTER TABLE "private"."lf_operation_step_attempts_v1" ADD CONSTRAINT "lf_operation_step_attempts_v1_contract_source_check" CHECK (contract_source = ANY (ARRAY['PINNED_REVISION'::text, 'LIVE_CONTRACT'::text, 'UNVERIFIABLE_REVISION'::text]));
ALTER TABLE "private"."lf_operation_step_attempts_v1" ADD CONSTRAINT "lf_operation_step_attempts_v1_evaluation_sha256_check" CHECK (evaluation_sha256 ~ '^[0-9a-f]{64}$'::text);
ALTER TABLE "private"."lf_operation_step_attempts_v1" ADD CONSTRAINT "lf_operation_step_attempts_v1_outcome_check" CHECK (outcome = ANY (ARRAY['CLEAN'::text, 'RETURN'::text, 'BLOCKED'::text, 'FAIL'::text, 'OTHER'::text]));
ALTER TABLE "private"."lf_operation_step_attempts_v1" ADD CONSTRAINT "lf_operation_step_attempts_v1_pkey" PRIMARY KEY (attempt_id);
ALTER TABLE "private"."lf_operation_step_attempts_v1" ADD CONSTRAINT "lf_operation_step_attempts_v1_reuse_decision_check" CHECK (reuse_decision = ANY (ARRAY['FULL_BUILD_AND_JUDGE'::text, 'REUSE_ARTIFACT_REJUDGE'::text, 'WOULD_REUSE_SHADOW'::text]));
ALTER TABLE "private"."lf_operation_step_attempts_v1" ADD CONSTRAINT "lf_operation_step_attempts_v1_telemetry_source_check" CHECK (telemetry_source = ANY (ARRAY['MEASURED'::text, 'ESTIMATED'::text]));
ALTER TABLE "private"."lf_operation_step_attempts_v1" ADD CONSTRAINT "lf_operation_step_attempts_v1_tg_op_check" CHECK (tg_op = ANY (ARRAY['INSERT'::text, 'UPDATE'::text]));
ALTER TABLE "private"."lf_operation_step_stages_v1" ADD CONSTRAINT "lf_operation_step_stages_v1_pkey" PRIMARY KEY (operation_code, step_id);
ALTER TABLE "public"."lf_operation_contracts" ADD CONSTRAINT "lf_operation_contracts_pkey" PRIMARY KEY (operation_code, contract_code);
ALTER TABLE "public"."lf_operation_execution" ADD CONSTRAINT "lf_operation_execution_idempotency_pair_ck" CHECK (idempotency_key IS NULL AND request_sha256 IS NULL OR idempotency_key IS NOT NULL AND btrim(idempotency_key) <> ''::text AND length(idempotency_key) <= 200 AND request_sha256 ~ '^[0-9a-f]{64}$'::text);
ALTER TABLE "public"."lf_operation_execution" ADD CONSTRAINT "lf_operation_execution_lease_pair_ck" CHECK (lease_owner IS NULL AND lease_expires_at IS NULL OR lease_owner IS NOT NULL AND btrim(lease_owner) <> ''::text AND lease_expires_at IS NOT NULL);
ALTER TABLE "public"."lf_operation_execution" ADD CONSTRAINT "lf_operation_execution_nonnegative_control_ck" CHECK (lease_fence >= 0 AND checkpoint_seq >= 0);
ALTER TABLE "public"."lf_operation_execution" ADD CONSTRAINT "lf_operation_execution_pkey" PRIMARY KEY (execution_id);
ALTER TABLE "public"."lf_operation_execution_steps" ADD CONSTRAINT "lf_operation_execution_steps_pkey" PRIMARY KEY (execution_id, step_order);
ALTER TABLE "public"."lf_operation_judges" ADD CONSTRAINT "lf_operation_judges_pkey" PRIMARY KEY (operation_code, judge_code);
ALTER TABLE "public"."lf_operation_registry" ADD CONSTRAINT "lf_operation_registry_lifecycle_prefix_ck" CHECK (lifecycle_state_code ~~ 'OP_%'::text);
ALTER TABLE "public"."lf_operation_registry" ADD CONSTRAINT "lf_operation_registry_pkey" PRIMARY KEY (operation_code);
ALTER TABLE "public"."lf_operation_step_contracts" ADD CONSTRAINT "lf_operation_step_contracts_pkey" PRIMARY KEY (operation_code, step_id);
ALTER TABLE "public"."lf_operation_step_judge_bindings" ADD CONSTRAINT "lf_operation_step_judge_bindings_pkey" PRIMARY KEY (operation_code, step_order, step_id);
ALTER TABLE "public"."lf_operation_steps" ADD CONSTRAINT "lf_operation_steps_operation_code_step_id_key" UNIQUE (operation_code, step_id);
ALTER TABLE "public"."lf_operation_steps" ADD CONSTRAINT "lf_operation_steps_pkey" PRIMARY KEY (operation_code, step_order);
ALTER TABLE "public"."lf_router_action_registry" ADD CONSTRAINT "lf_router_action_registry_check" CHECK (NOT (requires_existing_target AND requires_missing_target));
ALTER TABLE "public"."lf_router_action_registry" ADD CONSTRAINT "lf_router_action_registry_operation_resolution_check" CHECK (operation_resolution = ANY (ARRAY['STATIC'::text, 'NONE'::text]));
ALTER TABLE "public"."lf_router_action_registry" ADD CONSTRAINT "lf_router_action_registry_pkey" PRIMARY KEY (asset_type, action_code);
ALTER TABLE "plataforma"."nucleo_aplicaciones" ADD CONSTRAINT "nucleo_aplicaciones_nodo_fkey" FOREIGN KEY (nodo) REFERENCES plataforma.nucleo_nodos(codigo);
ALTER TABLE "plataforma"."nucleo_aplicaciones" ADD CONSTRAINT "nucleo_aplicaciones_regla_fkey" FOREIGN KEY (regla) REFERENCES plataforma.nucleo_reglas(codigo);
ALTER TABLE "plataforma"."nucleo_nodos" ADD CONSTRAINT "nucleo_nodos_padre_fkey" FOREIGN KEY (padre) REFERENCES plataforma.nucleo_nodos(codigo);
ALTER TABLE "plataforma"."nucleo_regla_pruebas" ADD CONSTRAINT "nucleo_regla_pruebas_regla_version_fkey" FOREIGN KEY (regla, version) REFERENCES plataforma.nucleo_regla_versiones(regla, version) ON DELETE CASCADE;
ALTER TABLE "plataforma"."nucleo_regla_versiones" ADD CONSTRAINT "nucleo_regla_versiones_regla_fkey" FOREIGN KEY (regla) REFERENCES plataforma.nucleo_reglas(codigo);
ALTER TABLE "private"."lf_execution_pins_v1" ADD CONSTRAINT "lf_execution_pins_v1_execution_id_fkey" FOREIGN KEY (execution_id) REFERENCES lf_operation_execution(execution_id);
ALTER TABLE "private"."lf_execution_pins_v1" ADD CONSTRAINT "lf_execution_pins_v1_stage_fkey" FOREIGN KEY (stage) REFERENCES private.lf_lifecycle_stages_v1(stage);
ALTER TABLE "private"."lf_harness_dispatch_v1" ADD CONSTRAINT "lf_harness_dispatch_v1_execution_id_fkey" FOREIGN KEY (execution_id) REFERENCES lf_operation_execution(execution_id);
ALTER TABLE "private"."lf_harness_execution_deprecation_v1" ADD CONSTRAINT "lf_harness_execution_deprecation_v1_execution_id_fkey" FOREIGN KEY (execution_id) REFERENCES lf_operation_execution(execution_id);
ALTER TABLE "private"."lf_harness_execution_escalation_v1" ADD CONSTRAINT "lf_harness_execution_escalation_v1_execution_id_fkey" FOREIGN KEY (execution_id) REFERENCES lf_operation_execution(execution_id);
ALTER TABLE "private"."lf_operation_step_stages_v1" ADD CONSTRAINT "lf_operation_step_stages_v1_stage_fkey" FOREIGN KEY (stage) REFERENCES private.lf_lifecycle_stages_v1(stage);
ALTER TABLE "public"."lf_operation_contracts" ADD CONSTRAINT "lf_operation_contracts_operation_code_fkey" FOREIGN KEY (operation_code) REFERENCES lf_operation_registry(operation_code) ON DELETE CASCADE;
ALTER TABLE "public"."lf_operation_execution" ADD CONSTRAINT "lf_operation_execution_operation_code_fkey" FOREIGN KEY (operation_code) REFERENCES lf_operation_registry(operation_code) ON DELETE RESTRICT;
ALTER TABLE "public"."lf_operation_execution_steps" ADD CONSTRAINT "lf_operation_execution_steps_execution_id_fkey" FOREIGN KEY (execution_id) REFERENCES lf_operation_execution(execution_id) ON DELETE CASCADE;
ALTER TABLE "public"."lf_operation_judges" ADD CONSTRAINT "lf_operation_judges_operation_code_fkey" FOREIGN KEY (operation_code) REFERENCES lf_operation_registry(operation_code) ON DELETE CASCADE;
ALTER TABLE "public"."lf_operation_step_judge_bindings" ADD CONSTRAINT "lf_operation_step_judge_bindings_operation_code_judge_code_fkey" FOREIGN KEY (operation_code, judge_code) REFERENCES lf_operation_judges(operation_code, judge_code) ON DELETE CASCADE;
ALTER TABLE "public"."lf_operation_step_judge_bindings" ADD CONSTRAINT "lf_operation_step_judge_bindings_operation_code_step_order_fkey" FOREIGN KEY (operation_code, step_order) REFERENCES lf_operation_steps(operation_code, step_order) ON DELETE CASCADE;
ALTER TABLE "public"."lf_operation_steps" ADD CONSTRAINT "lf_operation_steps_operation_code_fkey" FOREIGN KEY (operation_code) REFERENCES lf_operation_registry(operation_code) ON DELETE CASCADE;
CREATE UNIQUE INDEX nucleo_nodos_una_raiz ON plataforma.nucleo_nodos USING btree ((true)) WHERE (nivel = 'GLOBAL'::text);
CREATE UNIQUE INDEX nucleo_versiones_una_candidata ON plataforma.nucleo_regla_versiones USING btree (regla) WHERE (estado = 'CANDIDATA'::text);
CREATE UNIQUE INDEX lf_harness_dispatch_v1_open ON private.lf_harness_dispatch_v1 USING btree (execution_id) WHERE (status = ANY (ARRAY['QUEUED'::text, 'CLAIMED'::text]));
CREATE UNIQUE INDEX lf_harness_execution_escalation_v1_open ON private.lf_harness_execution_escalation_v1 USING btree (execution_id) WHERE (resolved_at IS NULL);
CREATE UNIQUE INDEX uq_lf_operation_contracts_operation_contract ON public.lf_operation_contracts USING btree (operation_code, contract_code);
CREATE UNIQUE INDEX lf_operation_execution_idempotency_uq ON public.lf_operation_execution USING btree (operation_code, idempotency_key) WHERE (idempotency_key IS NOT NULL);
CREATE UNIQUE INDEX uq_lf_operation_execution_steps_execution_step ON public.lf_operation_execution_steps USING btree (execution_id, step_id);
