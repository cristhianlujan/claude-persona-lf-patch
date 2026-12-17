\set ON_ERROR_STOP on
-- Isolated PG17 projection: live schema, canonical metadata and actual recorder/guards.
-- Synthetic ledger, parent and invocation fixtures only; this is not live admission evidence.
-- The Train validation dependency is a single test stub, not a test of Router or Train authentication.
SELECT current_database()='lf_scclose_sandbox' AND current_setting('server_version_num')::integer BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AND to_regclass('public.lf_operation_registry') IS NULL AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE TABLE public.lf_operation_contracts(operation_code text, contract_code text, contract_path text, contract_sha text, required_before_write jsonb default '[]'::jsonb, allowed jsonb default '{}'::jsonb, blocked jsonb default '[]'::jsonb, required_after_write jsonb default '[]'::jsonb, status text default 'CANDIDATO_READ_ONLY'::text, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text);
CREATE TABLE public.lf_operation_execution(execution_id text, operation_code text, target_type text, target_code text, target_repo text, target_path text, status text default 'IN_PROGRESS'::text, started_at timestamp with time zone default now(), completed_at timestamp with time zone, manifest jsonb default '{}'::jsonb, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text, idempotency_key text, request_sha256 text, lease_owner text, lease_expires_at timestamp with time zone, lease_fence bigint default 0, checkpoint_seq bigint default 0, checkpoint_payload jsonb default '{}'::jsonb);
CREATE TABLE public.lf_operation_execution_steps(execution_id text, step_order integer, step_id text, status text, evidence_ref text, evidence_payload jsonb default '{}'::jsonb, observed_at timestamp with time zone default now(), notes text, created_by_execution_id text default 'UNKNOWN'::text, created_at timestamp with time zone default now(), updated_by_execution_id text, updated_at timestamp with time zone);
CREATE TABLE public.lf_operation_judges(operation_code text, judge_code text, judge_path text, judge_sha text, pass_if jsonb default '[]'::jsonb, fail_if jsonb default '[]'::jsonb, result_values jsonb default '["PASS", "FAIL", "BLOCKED"]'::jsonb, status text default 'CANDIDATO_READ_ONLY'::text, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text);
CREATE TABLE public.lf_operation_registry(operation_code text, version text, status text, source_model text default 'GIT_FIRST_YAML'::text, source_repo text, source_paths jsonb default '[]'::jsonb, notes text, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), operation_family text, operation_domain text, operation_type text, applies_to_asset_type text, created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text, lifecycle_state_code text);
CREATE TABLE public.lf_operation_step_contracts(operation_code text, step_id text, step_order integer, execution_order integer, contract_code text, purpose text, input_required jsonb default '[]'::jsonb, resolver_ref text default 'GPT_RUNTIME_WITH_SUPABASE_CONTEXT'::text, output_payload jsonb default '[]'::jsonb, pass_condition jsonb default '{}'::jsonb, block_condition jsonb default '{}'::jsonb, blocking_code text, mini_judge_code text, required_evidence_keys jsonb default '[]'::jsonb, next_if_pass text, next_if_blocked text, status text default 'ACTIVE'::text, notes text, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), execution_sql text, fail_condition jsonb, created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text);
CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text, step_order integer, step_id text, judge_code text, clean_result_value text, blocked_result_value text, return_result_value text, required_evidence_keys jsonb default '[]'::jsonb, status text default 'ACTIVE_ENFORCEMENT'::text, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text);
CREATE TABLE public.lf_operation_steps(operation_code text, step_order integer, step_id text, required boolean default true, evidence_required text, source_path text, source_sha text, active boolean default true, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now(), execution_order integer, created_by_execution_id text default 'UNKNOWN'::text, updated_by_execution_id text);
CREATE TABLE public.lf_profile_selection_registry_v1(profile_code text, canonical_profile_key text, profile_slug text, descriptor jsonb, source_kind text, source_ref text, source_revision text, descriptor_status text default 'CURRENT'::text, stale_reason text, synced_at timestamp with time zone default clock_timestamp(), synced_by_execution_id text);
CREATE TABLE public.lf_profile_selector_policy_v1(profile_code text, channels text[], entry_policy text, created_at timestamp with time zone default now(), updated_at timestamp with time zone default now());
CREATE TABLE public.lf_profile_skill_selection_receipt_v1(skill_run_id text, parent_execution_id text, skill_code text, profile_code text, channel text, selection_mode text, selection_evidence jsonb, selection_sha256 text, recorded_at timestamp with time zone default now());
CREATE TABLE public.lf_profile_write_authority_v1(profile_code text, operation_code text, status text default 'PROPOSED'::text, basis text, self_update_allowed boolean default false);
CREATE TABLE public.lf_skill_catalog_v1(skill_code text, description text, required_operation text, handler_fn text, effect text, input_required text[] default '{}'::text[], status text, created_at timestamp with time zone default now(), opener_fn text, child_caller jsonb, runtime_slug text);
CREATE TABLE public.lf_skill_invocation_v1(skill_run_id text, skill_code text, parent_execution_id text, profile_code text, status text, blocking_code text, input_sha256 text, output jsonb, evidence_ref text, child_execution_id text, created_at timestamp with time zone default now());
CREATE TABLE public.lf_skill_selection_registry_v1(skill_code text, descriptor jsonb, source_kind text, source_ref text, source_revision text, descriptor_status text, stale_reason text, synced_at timestamp with time zone default now());
CREATE TABLE public.lf_skill_selector_policy_v1(profile_code text, skill_code text, channels text[], required_operation text, allowed_effects text[], selection_mode text, enabled boolean default true, updated_at timestamp with time zone default now(), applicability_contract jsonb default '{"evaluation": "INPUT_REQUIRED_CONTRACT", "only_if_applicable": false}'::jsonb, policy_evidence_ref text, owner_decision_required boolean default true);
ALTER TABLE public.lf_operation_execution ADD PRIMARY KEY(execution_id);
CREATE UNIQUE INDEX fixture_idempotency ON public.lf_operation_execution(operation_code,idempotency_key) WHERE idempotency_key IS NOT NULL;
ALTER TABLE public.lf_operation_execution_steps ADD PRIMARY KEY(execution_id,step_order);
INSERT INTO public.lf_operation_registry SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_registry,$fixture_lf_operation_registry$[{"operation_code":"EJECUCION_PERFIL_LF","version":"v0.1","status":"PRODUCCION_CONTROLADA_READ_ONLY","source_model":"SUPABASE_STRUCTURED_OPERATION","source_repo":"Supabase/LF_OPERATION_GOVERNANCE","source_paths":["public.v_lf_fuente_operativa","public.lf_operation_registry","public.lf_operation_contracts","public.lf_operation_step_contracts"],"notes":"Uso read-only de un perfil existente. Resolver primero exactamente un activo PERFIL; no crea, no modifica GitHub, no habilita runtime y no cambia estado del activo. | 2026-09-20 context wiring: mandatory server-derived context_admission before execute_profile; compact JIT-only receipt, current resolver readback, and exact receipt digest binding enforced. | 2026-09-21 research baseline wiring: canonical profile asset decides applicability; durable baseline_freeze step precedes execute_profile; exact snapshot/digest is rebound at server trust validation; legacy profiles default NOT_REQUIRED.","created_at":"2026-08-27 06:11:02.712359+00","updated_at":"2026-09-21 05:50:56.836627+00","operation_family":"PROFILE_OPERATIONS","operation_domain":"PROFILE_EXECUTION","operation_type":"PROFILE_EXECUTION","applies_to_asset_type":"PERFIL","created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":"EXEC-RUNTIME-PROFILE-BASELINE-FREEZE-APPLY-20260921-010","lifecycle_state_code":"OP_OPERATIONAL"},{"operation_code":"CREACION_SKILL_LF","version":"v0.8","status":"PRODUCCION_CONTROLADA_READ_ONLY","source_model":"GIT_FIRST_YAML","source_repo":"cristhianlujan/claude-persona-lf-patch","source_paths":["gobernanza/repositorios/matriz_repos_lf.yaml","gobernanza/contratos/contrato_skill_lf.yaml","gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","gobernanza/judges/judge_contrato_skill_lf.yaml"],"notes":"Operacion de creacion de skills LF indexada desde YAML Git-first. | ACLARACION: lf_operation_* es modulo interno de control operativo de ejecucion, no capa nueva ni sistema paralelo. Se usa dentro del flujo Router -> fuente operativa -> activo vigente -> operation_code -> contrato/pasos/judge -> ejecucion -> verificacion -> cierre. | REGULARIZACION_STEP_GATE_L2L3_001: se agregan research_to_rules_matrix y decision_matrix como gates obligatorios; contrato y judge reforzados con source_sha/contract_sha/judge_sha. | CREATION_FACTORY_PARITY_REPAIR_V1: source-authoritative execution order restored; partial-scope guard restored; judge/binding parity enforced by common guard.","created_at":"2026-05-28 02:58:26.952614+00","updated_at":"2026-12-06 03:59:37.308349+00","operation_family":"GOVERNANCE","operation_domain":"SKILL_FACTORY","operation_type":"CREATION_PROTOCOL","applies_to_asset_type":"SKILL","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","lifecycle_state_code":"OP_OPERATIONAL"},{"operation_code":"CREACION_CARD_LF","version":"v0.5","status":"PRODUCCION_CONTROLADA_READ_ONLY","source_model":"GIT_FIRST_YAML","source_repo":"cristhianlujan/claude-persona-lf-patch","source_paths":["gobernanza/repositorios/matriz_repos_lf.yaml","gobernanza/contratos/contrato_card_lf.yaml","gobernanza/procedimientos/creacion_card_lf_steps_core.yaml","gobernanza/procedimientos/creacion_card_lf_steps_validation.yaml","gobernanza/judges/judge_contrato_card_lf.yaml"],"notes":"Operacion de creacion de cards LF indexada desde YAML Git-first. | ACLARACION: lf_operation_* es modulo interno de control operativo de ejecucion, no capa nueva ni sistema paralelo. Se usa dentro del flujo Router -> fuente operativa -> activo vigente -> operation_code -> contrato/pasos/judge -> ejecucion -> verificacion -> cierre. | REGULARIZACION_STEP_GATE_L2L3_001: se agregan research_to_rules_matrix y decision_matrix como gates obligatorios; contrato y judge reforzados con source_sha/contract_sha/judge_sha. | CARD_CREATE_TOP_TIER_GATE_V1: creation pre-write requires exact L4 TOP_TIER certification, independent assurance receipt and subject revision anti-replay binding.","created_at":"2026-05-28 02:58:26.952614+00","updated_at":"2026-10-06 20:18:19.574471+00","operation_family":"GOVERNANCE","operation_domain":"CARD_FACTORY","operation_type":"CREATION_PROTOCOL","applies_to_asset_type":"CARD","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CARD-CREATE-TOP-TIER-REPAIR-20261006-001","lifecycle_state_code":"OP_OPERATIONAL"},{"operation_code":"ACTUALIZACION_DB_LF","version":"v0.1","status":"SANDBOX_ACTIVE","source_model":"SUPABASE_STRUCTURED_OPERATION","source_repo":"Supabase/LF_OPERATION_GOVERNANCE","source_paths":["public.lf_capability_binding","public.lf_capability_current","public.lf_capability_registry","public.lf_operation_contracts","public.lf_operation_effect_guard","public.lf_operation_judges","public.lf_operation_registry","public.lf_operation_step_contracts","public.lf_operation_step_judge_bindings","public.lf_operation_steps","public.lf_router_action_registry","public.lf_router_downstream_authority_validate_v1"],"notes":"Ruta canónica sandbox para reparación mínima y reversible de DB/MIGRATION/FUNCTION/TRIGGER. No producción; exige EKB/schema/source-first, target exacto, rollback y readback/regresión. DB_WRITE_TRANSPORT v1 is the transversal selector for write-channel choice; authority remains in Router/contracts. A1 uses server-bound Router authority receipt and effect-time revalidation; caller-declared router JSON is not authority.","created_at":"2026-09-03 16:52:30.385083+00","updated_at":"2026-09-17 22:43:47.487254+00","operation_family":"DATABASE_OPERATIONS","operation_domain":"DATABASE_MAINTENANCE","operation_type":"UPDATE_PROTOCOL","applies_to_asset_type":null,"created_by_execution_id":"EXEC-PROGRAMMING-E2E-DB-ROUTE-REPAIR-20260903-001","updated_by_execution_id":"EXEC-S30-ROUTER-DOWNSTREAM-AUTHORITY-A1-20260917-001","lifecycle_state_code":"OP_CANDIDATE"}]$fixture_lf_operation_registry$::jsonb);
INSERT INTO public.lf_operation_steps SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_steps,$fixture_lf_operation_steps$[{"operation_code":"CREACION_SKILL_LF","step_order":10,"step_id":"classification","required":true,"evidence_required":"skill_lf_classified","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":100,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":11,"step_id":"generic_vs_specific","required":true,"evidence_required":"naming_validated","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1efae2c27c0e75efbdb61d2b60057c0ea23f31a5","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-12-06 07:26:21.531392+00","execution_order":110,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-SC12-REG-TRAIN-47622779657"},{"operation_code":"CREACION_SKILL_LF","step_order":12,"step_id":"research_pack","required":true,"evidence_required":"internal_public_trusted_sources","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":120,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":13,"step_id":"research_to_rules_matrix","required":true,"evidence_required":"research_to_rules_matrix_present","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":130,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":14,"step_id":"decision_matrix","required":true,"evidence_required":"decision_matrix_present","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":140,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":1,"step_id":"router","required":true,"evidence_required":"router_read","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":10,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":2,"step_id":"operational_source","required":true,"evidence_required":"source_read","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":20,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":3,"step_id":"repo_matrix_read","required":true,"evidence_required":"matriz_repos_lf_yaml_read","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":40,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":4,"step_id":"contract_read","required":true,"evidence_required":"contrato_skill_lf_yaml_read","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":50,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":5,"step_id":"repo_inventory_full","required":true,"evidence_required":"repo_tree_pattern_recent_commits_comparable_assets_canonical_path_gap_report","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":60,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":6,"step_id":"destination_validate","required":true,"evidence_required":"repo_path_file_validated","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":70,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":7,"step_id":"creator_asset","required":true,"evidence_required":"skill_creator_checked","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":30,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":8,"step_id":"intake","required":true,"evidence_required":"intake_minimo","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":80,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":9,"step_id":"duplicate_check","required":true,"evidence_required":"duplicate_checked","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":90,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":29,"step_id":"pre_write_execution_binding_gate","required":true,"evidence_required":"execution_bound_to_target_before_change","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-06-01 22:56:01.900447+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":320,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":0,"step_id":"init_execution","required":true,"evidence_required":"true","source_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/init_execution","source_sha":null,"active":true,"created_at":"2026-06-18 06:34:16.859179+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":0,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":34,"step_id":"judge_depth_validation","required":true,"evidence_required":"judges_have_fail_if_thresholds_and_overrides","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-06-01 22:56:48.912164+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":210,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":15,"step_id":"canonical_design","required":true,"evidence_required":"design_complete","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":150,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":16,"step_id":"operational_evidence_pack_check","required":true,"evidence_required":"examples_fixtures_evals_judges_self_repair_or_explicit_na","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":160,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":17,"step_id":"completeness","required":true,"evidence_required":"output_completeness","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":250,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":18,"step_id":"compatibility","required":true,"evidence_required":"profile_card_adapter_compatibility","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":260,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":19,"step_id":"rubric","required":true,"evidence_required":"rubric_result","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":270,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":20,"step_id":"sandbox","required":true,"evidence_required":"sandbox_result","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":280,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":21,"step_id":"manifest","required":true,"evidence_required":"manifest_present","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":290,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":22,"step_id":"rule_trace","required":true,"evidence_required":"trace_present","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":300,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":23,"step_id":"github_write","required":true,"evidence_required":"file_commit_sha","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":330,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":24,"step_id":"github_readback","required":true,"evidence_required":"file_readback_sha","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":340,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":25,"step_id":"evidence_log","required":false,"evidence_required":"lf_eventos_if_available","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":350,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":26,"step_id":"contract_judge","required":true,"evidence_required":"judge_pass","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":360,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":27,"step_id":"close","required":true,"evidence_required":"no_blocking_observations","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":370,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":28,"step_id":"report_output","required":false,"evidence_required":"act0046_report_or_execution_summary","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-05-30 07:03:05.301458+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":380,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":35,"step_id":"schema_depth_validation","required":true,"evidence_required":"schemas_require_non_generic_evidence","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-06-01 22:56:48.912164+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":220,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":30,"step_id":"step_depth_validation","required":true,"evidence_required":"step_has_depth_evidence_payload","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-06-01 22:56:01.900447+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":170,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":31,"step_id":"pack_internal_depth_validation","required":true,"evidence_required":"pack_items_have_depth_matrix","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-06-01 22:56:01.900447+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":180,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":32,"step_id":"examples_depth_validation","required":true,"evidence_required":"examples_are_robust_and_testable","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-06-01 22:56:01.900447+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":190,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":33,"step_id":"evals_depth_validation","required":true,"evidence_required":"evals_are_executable_with_expected_result","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-06-01 22:56:01.900447+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":200,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":36,"step_id":"output_modes_validation","required":true,"evidence_required":"closed_output_modes_and_templates_present","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-06-01 22:56:48.912164+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":230,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":37,"step_id":"blocking_overrides_validation","required":true,"evidence_required":"blocking_overrides_prevent_weak_depth_close","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-06-01 22:56:48.912164+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":240,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":38,"step_id":"partial_scope_guard","required":true,"evidence_required":"complete_operation_scope_confirmed_or_blocked","source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","active":true,"created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","execution_order":310,"created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"}]$fixture_lf_operation_steps$::jsonb);
INSERT INTO public.lf_operation_step_contracts SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_step_contracts,$fixture_lf_operation_step_contracts$[{"operation_code":"CREACION_SKILL_LF","step_id":"contract_read","step_order":4,"execution_order":50,"contract_code":"CONTRACT_CREACION_SKILL_LF_CONTRACT_READ_V1","purpose":"Leer contrato operativo aplicable a CREACION_SKILL_LF antes de diseñar outputs.","input_required":["skill_request_packet","operation_steps","contract_read"],"resolver_ref":"GITHUB_API_LF_READER","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"contract_read","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"contract_read","invented_source_or_destination":true},"blocking_code":"BLOCKED_CONTRACT_READ_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CONTRACT_READ_V1","required_evidence_keys":["contract_read","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"destination_validate","step_order":6,"execution_order":70,"contract_code":"CONTRACT_CREACION_SKILL_LF_DESTINATION_VALIDATE_V1","purpose":"Validar destino permitido de escritura contra Supabase y GitHub antes de proponer ruta final.","input_required":["skill_request_packet","operation_steps","destination_validated"],"resolver_ref":"public.v_lf_artifact_destination_registry","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"destination_validated","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"destination_validated","invented_source_or_destination":true},"blocking_code":"BLOCKED_DESTINATION_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DESTINATION_VALIDATE_V1","required_evidence_keys":["destination_validated","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"completeness","step_order":17,"execution_order":250,"contract_code":"CONTRACT_CREACION_SKILL_LF_COMPLETENESS_V1","purpose":"Verificar que la skill cubre todos los requisitos del intake y no deja secciones obligatorias vacías.","input_required":["skill_request_packet","operation_steps","completeness_verified"],"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"completeness_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"completeness_verified","invented_source_or_destination":true},"blocking_code":"BLOCKED_COMPLETENESS_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_COMPLETENESS_V1","required_evidence_keys":["completeness_verified","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"operational_source","step_order":2,"execution_order":20,"contract_code":"CONTRACT_CREACION_SKILL_LF_OPERATIONAL_SOURCE_V1","purpose":"Leer fuente operativa vigente en Supabase y confirmar que la operación puede continuar con activo vigente.","input_required":{"step_input":"supabase_query"},"resolver_ref":"v_lf_fuente_operativa","output_payload":{"source_read":true,"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"source_read","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"source_read","invented_source_or_destination":true},"blocking_code":"BLOCKED_OPERATIONAL_SOURCE_NOT_READ","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OPERATIONAL_SOURCE_V1","required_evidence_keys":["source_read","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"Contrato crítico — fuente operativa. Migrado desde patrón CREACION_PERFIL_LF.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"output_modes_validation","step_order":36,"execution_order":230,"contract_code":"CONTRACT_CREACION_SKILL_LF_OUTPUT_MODES_VALIDATION_V1","purpose":"Validar que los modos de salida de la skill están definidos y son coherentes entre sí.","input_required":["skill_request_packet","operation_steps","output_modes_verified"],"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"output_modes_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"output_modes_verified","invented_source_or_destination":true},"blocking_code":"BLOCKED_OUTPUT_MODES_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OUTPUT_MODES_VALIDATION_V1","required_evidence_keys":["output_modes_verified","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"blocking_overrides_validation","step_order":37,"execution_order":240,"contract_code":"CONTRACT_CREACION_SKILL_LF_BLOCKING_OVERRIDES_VALIDATION_V1","purpose":"Validar que los overrides de bloqueo de la skill están justificados y no eluden gates.","input_required":["skill_request_packet","operation_steps","blocking_overrides_verified"],"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"blocking_overrides_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"blocking_overrides_verified","invented_source_or_destination":true},"blocking_code":"BLOCKED_BLOCKING_OVERRIDES_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_BLOCKING_OVERRIDES_VALIDATION_V1","required_evidence_keys":["blocking_overrides_verified","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"evidence_log","step_order":25,"execution_order":350,"contract_code":"CONTRACT_CREACION_SKILL_LF_EVIDENCE_LOG_V1","purpose":"Registrar la evidencia operativa de la skill en el log canónico antes de juzgar contrato y cerrar.","input_required":["skill_request_packet","operation_steps","evidence_logged"],"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"evidence_logged","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"evidence_logged","invented_source_or_destination":true},"blocking_code":"BLOCKED_EVIDENCE_LOG_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EVIDENCE_LOG_V1","required_evidence_keys":["evidence_logged","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"examples_depth_validation","step_order":32,"execution_order":190,"contract_code":"CONTRACT_CREACION_SKILL_LF_EXAMPLES_DEPTH_VALIDATION_V1","purpose":"Validar que los ejemplos de la skill son suficientes, concretos y representativos del caso de uso.","input_required":["skill_request_packet","operation_steps","examples_depth_verified"],"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"examples_depth_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"examples_depth_verified","invented_source_or_destination":true},"blocking_code":"BLOCKED_EXAMPLES_DEPTH_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EXAMPLES_DEPTH_VALIDATION_V1","required_evidence_keys":["examples_depth_verified","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"intake","step_order":8,"execution_order":80,"contract_code":"CONTRACT_CREACION_SKILL_LF_INTAKE_V1","purpose":"Validar formulario mínimo y transformar la solicitud en payload operativo completo para la skill.","input_required":["skill_request_packet","operation_steps","skill_intake_payload"],"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"skill_intake_payload","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"skill_intake_payload","invented_source_or_destination":true},"blocking_code":"BLOCKED_INTAKE_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_INTAKE_V1","required_evidence_keys":["skill_intake_payload","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"judge_depth_validation","step_order":34,"execution_order":210,"contract_code":"CONTRACT_CREACION_SKILL_LF_JUDGE_DEPTH_VALIDATION_V1","purpose":"Validar que el mini-judge de la skill evalúa con criterios profundos y no superficiales.","input_required":["skill_request_packet","operation_steps","judge_depth_verified"],"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"judge_depth_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"judge_depth_verified","invented_source_or_destination":true},"blocking_code":"BLOCKED_JUDGE_DEPTH_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_JUDGE_DEPTH_VALIDATION_V1","required_evidence_keys":["judge_depth_verified","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"pack_internal_depth_validation","step_order":31,"execution_order":180,"contract_code":"CONTRACT_CREACION_SKILL_LF_PACK_INTERNAL_DEPTH_VALIDATION_V1","purpose":"Validar la profundidad interna del pack de la skill: estructura, secciones y contenido mínimo.","input_required":["skill_request_packet","operation_steps","pack_depth_verified"],"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"pack_depth_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"pack_depth_verified","invented_source_or_destination":true},"blocking_code":"BLOCKED_PACK_DEPTH_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PACK_INTERNAL_DEPTH_VALIDATION_V1","required_evidence_keys":["pack_depth_verified","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"duplicate_check","step_order":9,"execution_order":90,"contract_code":"CONTRACT_CREACION_SKILL_LF_DUPLICATE_CHECK_V1","purpose":"Buscar duplicidad o skill aplicable antes de crear un nuevo candidato.","input_required":{"step_input":"nombre_skill_propuesta"},"resolver_ref":"v_lf_fuente_operativa + lf_activos","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[],"duplicate_checked":true},"pass_condition":{"must_have_evidence":"duplicate_checked","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"duplicate_checked","invented_source_or_destination":true},"blocking_code":"BLOCKED_DUPLICATE_CHECK_NOT_DONE","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DUPLICATE_CHECK_V1","required_evidence_keys":["duplicate_checked","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"Contrato crítico — evita duplicidad de skills.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"repo_inventory_full","step_order":5,"execution_order":60,"contract_code":"CONTRACT_CREACION_SKILL_LF_REPO_INVENTORY_FULL_V1","purpose":"Consultar inventario/estructura real del repositorio para evitar rutas inventadas.","input_required":["skill_request_packet","operation_steps","repo_inventory_read"],"resolver_ref":"GITHUB_API_LF_READER","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"repo_inventory_read","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"repo_inventory_read","invented_source_or_destination":true},"blocking_code":"BLOCKED_REPO_INVENTORY_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPO_INVENTORY_FULL_V1","required_evidence_keys":["repo_inventory_read","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"rubric","step_order":19,"execution_order":270,"contract_code":"CONTRACT_CREACION_SKILL_LF_RUBRIC_V1","purpose":"Aplicar la rúbrica de calidad a la skill y obtener puntajes trazables por criterio antes del sandbox.","input_required":["skill_request_packet","operation_steps","rubric_scored"],"resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"rubric_scored","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"rubric_scored","invented_source_or_destination":true},"blocking_code":"BLOCKED_RUBRIC_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RUBRIC_V1","required_evidence_keys":["rubric_scored","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"rule_trace","step_order":22,"execution_order":300,"contract_code":"CONTRACT_CREACION_SKILL_LF_RULE_TRACE_V1","purpose":"Trazar cada regla de la skill hasta su fuente en el research pack para garantizar trazabilidad total.","input_required":["skill_request_packet","operation_steps","rule_trace_done"],"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"rule_trace_done","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"rule_trace_done","invented_source_or_destination":true},"blocking_code":"BLOCKED_RULE_TRACE_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RULE_TRACE_V1","required_evidence_keys":["rule_trace_done","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"router","step_order":1,"execution_order":10,"contract_code":"CONTRACT_CREACION_SKILL_LF_ROUTER_V1","purpose":"Determinar que la solicitud pertenece al flujo operativo correcto y no entrar directo a skills sin Router.","input_required":{"step_input":"solicitud_operativa"},"resolver_ref":"public.v_lf_fuente_operativa.ACT-0001 + public.lf_operation_step_contracts/CREACION_SKILL_LF/router","output_payload":{"router_read":true,"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"router_read","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"router_read","invented_source_or_destination":true},"blocking_code":"BLOCKED_ROUTER_NOT_READ","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_ROUTER_V1","required_evidence_keys":["router_read","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"Contrato crítico — puerta de entrada. Migrado desde patrón CREACION_PERFIL_LF.\n[SUPABASE_ONLY_ROUTER_20260827] Router resolution is Supabase-only. Do not dereference Google Drive/Docs for operational routing; ACT-0001 external document references are historical provenance only.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"operational_evidence_pack_check","step_order":16,"execution_order":160,"contract_code":"CONTRACT_CREACION_SKILL_LF_OPERATIONAL_EVIDENCE_PACK_CHECK_V1","purpose":"Verificar que el pack de evidencia operativa de la skill está completo y respaldado, sin huecos.","input_required":["skill_request_packet","operation_steps","evidence_pack_checked"],"resolver_ref":"public.v_lf_artifact_pack_template_registry","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"evidence_pack_checked","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"evidence_pack_checked","invented_source_or_destination":true},"blocking_code":"BLOCKED_EVIDENCE_PACK_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OPERATIONAL_EVIDENCE_PACK_CHECK_V1","required_evidence_keys":["evidence_pack_checked","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"repo_matrix_read","step_order":3,"execution_order":40,"contract_code":"CONTRACT_CREACION_SKILL_LF_REPO_MATRIX_READ_V1","purpose":"Resolver matriz/repositorios autorizados para el tipo de artefacto sin hardcodear destino en instrucciones.","input_required":["skill_request_packet","operation_steps","repo_matrix_read"],"resolver_ref":"GITHUB_API_LF_READER","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"repo_matrix_read","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"repo_matrix_read","invented_source_or_destination":true},"blocking_code":"BLOCKED_REPO_MATRIX_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPO_MATRIX_READ_V1","required_evidence_keys":["repo_matrix_read","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"report_output","step_order":28,"execution_order":380,"contract_code":"CONTRACT_CREACION_SKILL_LF_REPORT_OUTPUT_V1","purpose":"Generar el reporte final de salida de la skill en el formato operativo obligatorio con evidencia.","input_required":["skill_request_packet","operation_steps","report_generated"],"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"report_generated","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"report_generated","invented_source_or_destination":true},"blocking_code":"BLOCKED_REPORT_OUTPUT_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPORT_OUTPUT_V1","required_evidence_keys":["report_generated","step_result","blocking_codes"],"next_if_pass":null,"next_if_blocked":null,"status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"decision_matrix","step_order":14,"execution_order":140,"contract_code":"CONTRACT_CREACION_SKILL_LF_DECISION_MATRIX_V1","purpose":"Definir la matriz de decisiones de la skill con condiciones mutuamente excluyentes y resultados deterministas.","input_required":["skill_request_packet","operation_steps","decision_matrix_built"],"resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"decision_matrix_built","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"decision_matrix_built","invented_source_or_destination":true},"blocking_code":"BLOCKED_DECISION_MATRIX_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DECISION_MATRIX_V1","required_evidence_keys":["decision_matrix_built","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"evals_depth_validation","step_order":33,"execution_order":200,"contract_code":"CONTRACT_CREACION_SKILL_LF_EVALS_DEPTH_VALIDATION_V1","purpose":"Validar que las evaluaciones de la skill cubren los casos críticos con profundidad suficiente.","input_required":["skill_request_packet","operation_steps","evals_depth_verified"],"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"evals_depth_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"evals_depth_verified","invented_source_or_destination":true},"blocking_code":"BLOCKED_EVALS_DEPTH_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EVALS_DEPTH_VALIDATION_V1","required_evidence_keys":["evals_depth_verified","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"research_pack","step_order":12,"execution_order":120,"contract_code":"CONTRACT_CREACION_SKILL_LF_RESEARCH_PACK_V1","purpose":"Construir el pack de investigación que fundamenta la skill con fuentes y evidencia verificable, sin inventar datos.","input_required":["skill_request_packet","operation_steps","research_pack_built"],"resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"research_pack_built","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"research_pack_built","invented_source_or_destination":true},"blocking_code":"BLOCKED_RESEARCH_PACK_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RESEARCH_PACK_V1","required_evidence_keys":["research_pack_built","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"research_to_rules_matrix","step_order":13,"execution_order":130,"contract_code":"CONTRACT_CREACION_SKILL_LF_RESEARCH_TO_RULES_MATRIX_V1","purpose":"Transformar los hallazgos del research pack en una matriz trazable de reglas operativas de la skill.","input_required":["skill_request_packet","operation_steps","rules_matrix_built"],"resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"rules_matrix_built","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"rules_matrix_built","invented_source_or_destination":true},"blocking_code":"BLOCKED_RESEARCH_TO_RULES_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RESEARCH_TO_RULES_MATRIX_V1","required_evidence_keys":["rules_matrix_built","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"schema_depth_validation","step_order":35,"execution_order":220,"contract_code":"CONTRACT_CREACION_SKILL_LF_SCHEMA_DEPTH_VALIDATION_V1","purpose":"Validar que el schema de la skill está completo con tipos y constraints correctos.","input_required":["skill_request_packet","operation_steps","schema_depth_verified"],"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"schema_depth_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"schema_depth_verified","invented_source_or_destination":true},"blocking_code":"BLOCKED_SCHEMA_DEPTH_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_SCHEMA_DEPTH_VALIDATION_V1","required_evidence_keys":["schema_depth_verified","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"step_depth_validation","step_order":30,"execution_order":170,"contract_code":"CONTRACT_CREACION_SKILL_LF_STEP_DEPTH_VALIDATION_V1","purpose":"Validar que cada paso de la skill tiene profundidad operativa real y no es placeholder genérico.","input_required":["skill_request_packet","operation_steps","step_depth_verified"],"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"step_depth_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"step_depth_verified","invented_source_or_destination":true},"blocking_code":"BLOCKED_STEP_DEPTH_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_STEP_DEPTH_VALIDATION_V1","required_evidence_keys":["step_depth_verified","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"init_execution","step_order":0,"execution_order":0,"contract_code":"CONTRACT_CREACION_SKILL_S0A_INIT_EXECUTION_V1","purpose":"Crear registro obligatorio en lf_operation_execution antes de ejecutar cualquier paso.","input_required":[],"resolver_ref":"public.lf_operation_execution","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"status_exact":"IN_PROGRESS","target_type_exact":"SKILL","must_have_evidence":["execution_row_created","execution_id","operation_code","target_type","status"],"must_not_be_generic":true,"operation_code_exact":"CREACION_SKILL_LF"},"block_condition":{},"blocking_code":"EXECUTION_INIT_FAILED","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_INIT_EXECUTION","required_evidence_keys":["execution_row_created","execution_id","operation_code","target_type","status","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":" | GOV-TRANSVERSAL-INIT-EXECUTION-LOT6-20260829: legacy init regularized deterministic using existing execution_sql.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"partial_scope_guard","step_order":38,"execution_order":310,"contract_code":"CONTRACT_CREACION_SKILL_LF_PARTIAL_SCOPE_GUARD_V1","purpose":"Bloquear cualquier intento de ejecutar o cerrar sólo una fracción del protocolo obligatorio de creación de Skill.","input_required":["skill_request_packet","operation_steps","complete_operation_scope_confirmed_or_blocked"],"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[],"complete_operation_scope_confirmed_or_blocked":true},"pass_condition":{"must_have_evidence":"complete_operation_scope_confirmed_or_blocked","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"complete_operation_scope_confirmed_or_blocked","invented_source_or_destination":true},"blocking_code":"BLOCKED_PARTIAL_SCOPE_GUARD_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PARTIAL_SCOPE_GUARD_V1","required_evidence_keys":["complete_operation_scope_confirmed_or_blocked","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"Materialized from governed Skill v0.7 source; no parallel runtime.","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"pre_write_execution_binding_gate","step_order":29,"execution_order":320,"contract_code":"CONTRACT_CREACION_SKILL_LF_PRE_WRITE_EXECUTION_BINDING_GATE_V1","purpose":"Vincular la ejecución a evidencia real verificable antes de cualquier escritura de la skill; bloquear si no hay binding.","input_required":["skill_request_packet","operation_steps","execution_binding_verified"],"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"execution_binding_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"execution_binding_verified","invented_source_or_destination":true},"blocking_code":"BLOCKED_PRE_WRITE_BINDING_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PRE_WRITE_EXECUTION_BINDING_GATE_V1","required_evidence_keys":["execution_binding_verified","write_plan","write_plan_hash","step_result","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase. | CREATION_FACTORY_PARITY_REPAIR_V1: pre-write now binds exact write_plan + hash.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"github_write","step_order":23,"execution_order":330,"contract_code":"CONTRACT_CREACION_SKILL_LF_GITHUB_WRITE_V1","purpose":"Escribir únicamente archivos autorizados por write_plan y pre-write gate.","input_required":{"step_input":"write_plan_autorizado"},"resolver_ref":"GITHUB_API_LF_WRITER","output_payload":{"commit_sha":"","step_result":"PASS|BLOCKED","written_files":[],"partial_write_detected":false},"pass_condition":{"blocked_if":["github_token_missing","write_failed","partial_write_detected_true","written_path_outside_write_plan","commit_sha_missing","file_sha_missing_for_required_file"],"criticality":"CRITICAL_BLOCKING","no_close_if":["unverified_write","partial_write"],"pass_minimum":["writer_called_only_after_pre_write_gate","all_written_paths_in_write_plan","commit_sha_returned","file_sha_returned_for_each_written_file","partial_write_detected_false"]},"block_condition":{"sha_missing":"BLOCKED_WRITE_EVIDENCE_MISSING","write_failed":"BLOCKED_GITHUB_WRITE_FAILED","partial_write":"BLOCKED_PARTIAL_GITHUB_WRITE","token_missing":"BLOCKED_MISSING_GITHUB_TOKEN","path_outside_plan":"BLOCKED_WRITE_OUTSIDE_PLAN"},"blocking_code":"BLOCKED_GITHUB_WRITE_FAILED","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GITHUB_WRITE_V1","required_evidence_keys":["repo","branch","written_files","commit_sha","partial_write_detected","write_plan_hash","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase. | CREATION_FACTORY_PARITY_REPAIR_V1: write must match bound write_plan.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"github_readback","step_order":24,"execution_order":340,"contract_code":"CONTRACT_CREACION_SKILL_LF_GITHUB_READBACK_V1","purpose":"Leer de vuelta archivos escritos y verificar SHA/hash/ruta.","input_required":{"step_input":"written_files_list"},"resolver_ref":"GITHUB_API_LF_READER","output_payload":{"step_result":"PASS|BLOCKED","readback_files":[],"sha_match_status":"PASS|FAIL"},"pass_condition":{"blocked_if":["required_file_not_found","sha_mismatch","content_hash_mismatch","readback_failed","file_count_mismatch"],"criticality":"CRITICAL_BLOCKING","no_close_if":["unverified_readback"],"pass_minimum":["readback_called_after_write","all_required_written_files_read","file_sha_matches_expected_when_provided","readback_file_count_matches_written_files"]},"block_condition":{"sha_mismatch":"BLOCKED_GITHUB_READBACK_SHA_MISMATCH","hash_mismatch":"BLOCKED_GITHUB_READBACK_CONTENT_HASH_MISMATCH","count_mismatch":"BLOCKED_GITHUB_READBACK_COUNT_MISMATCH","file_not_found":"BLOCKED_GITHUB_READBACK_FILE_NOT_FOUND","readback_failed":"BLOCKED_GITHUB_READBACK_FAILED"},"blocking_code":"BLOCKED_GITHUB_READBACK_FAILED","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GITHUB_READBACK_V1","required_evidence_keys":["repo","branch","readback_files","sha_match_status","files_count","commit_sha","write_plan_hash","blocking_codes"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase. | CREATION_FACTORY_PARITY_REPAIR_V1: readback must match exact write receipt.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_id":"creator_asset","step_order":7,"execution_order":30,"contract_code":"CONTRACT_CREACION_SKILL_LF_CREATOR_ASSET_V1","purpose":"Verificar ACT-0043 como activo creador aplicable antes de generar skill.","input_required":["skill_request_packet","operation_steps","act0043_checked"],"resolver_ref":"public.v_lf_fuente_operativa.ACT-0043","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"act0043_checked","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"act0043_checked","invented_source_or_destination":true},"blocking_code":"BLOCKED_CREATOR_ASSET_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CREATOR_ASSET_V1","required_evidence_keys":["act0043_checked","step_result","blocking_codes","identity_source_ref"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":null,"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"operation_code":"CREACION_SKILL_LF","step_id":"classification","step_order":10,"execution_order":100,"contract_code":"CONTRACT_CREACION_SKILL_LF_CLASSIFICATION_V1","purpose":"Clasificar el tipo de skill, dominio, alcance y roles de destino requeridos.","input_required":["skill_request_packet","operation_steps","classification_payload"],"resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"classification_payload","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"classification_payload","invented_source_or_destination":true},"blocking_code":"BLOCKED_CLASSIFICATION_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CLASSIFICATION_V1","required_evidence_keys":["classification_payload","step_result","blocking_codes","business_scope","authorized_businesses","scope_authority_ref"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"operation_code":"CREACION_SKILL_LF","step_id":"canonical_design","step_order":15,"execution_order":150,"contract_code":"CONTRACT_CREACION_SKILL_LF_CANONICAL_DESIGN_V1","purpose":"Diseñar la estructura canónica de la skill alineada a la convención de nombrado y arquitectura del portafolio.","input_required":["skill_request_packet","operation_steps","canonical_design_done"],"resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"canonical_design_done","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"canonical_design_done","invented_source_or_destination":true},"blocking_code":"BLOCKED_CANONICAL_DESIGN_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CANONICAL_DESIGN_V1","required_evidence_keys":["canonical_design_done","step_result","blocking_codes","selection_descriptor","consumer_justifications","input_output_contract_refs","execution_binding_plan"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"operation_code":"CREACION_SKILL_LF","step_id":"compatibility","step_order":18,"execution_order":260,"contract_code":"CONTRACT_CREACION_SKILL_LF_COMPATIBILITY_V1","purpose":"Verificar compatibilidad de la skill con activos rectores, router y contratos vigentes del portafolio.","input_required":["skill_request_packet","operation_steps","compatibility_verified"],"resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"compatibility_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"compatibility_verified","invented_source_or_destination":true},"blocking_code":"BLOCKED_COMPATIBILITY_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_COMPATIBILITY_V1","required_evidence_keys":["compatibility_verified","step_result","blocking_codes","consumer_authority_readback","business_channel_effect_compatibility","policy_plan_validation"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"operation_code":"CREACION_SKILL_LF","step_id":"sandbox","step_order":20,"execution_order":280,"contract_code":"CONTRACT_CREACION_SKILL_LF_SANDBOX_V1","purpose":"Ejecutar la skill en sandbox aislado y capturar resultados reales antes de habilitar uso operativo.","input_required":["skill_request_packet","operation_steps","sandbox_run"],"resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"sandbox_run","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"sandbox_run","invented_source_or_destination":true},"blocking_code":"BLOCKED_SANDBOX_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_SANDBOX_V1","required_evidence_keys":["sandbox_run","step_result","blocking_codes","functional_case_receipts","negative_scope_cases","exact_candidate_revision"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"operation_code":"CREACION_SKILL_LF","step_id":"manifest","step_order":21,"execution_order":290,"contract_code":"CONTRACT_CREACION_SKILL_LF_MANIFEST_V1","purpose":"Generar el manifest canónico de la skill con metadatos, versión y referencias de activos, sin inventar campos.","input_required":["skill_request_packet","operation_steps","manifest_built"],"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"manifest_built","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"manifest_built","invented_source_or_destination":true},"blocking_code":"BLOCKED_MANIFEST_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_MANIFEST_V1","required_evidence_keys":["manifest_built","step_result","blocking_codes","association_plan","catalog_plan","descriptor_plan","revision_binding"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"operation_code":"CREACION_SKILL_LF","step_id":"contract_judge","step_order":26,"execution_order":360,"contract_code":"CONTRACT_CREACION_SKILL_LF_CONTRACT_JUDGE_V1","purpose":"Juzgar el cumplimiento del contrato operativo de la skill contra la evidencia registrada.","input_required":["skill_request_packet","operation_steps","contract_judged"],"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"contract_judged","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"contract_judged","invented_source_or_destination":true},"blocking_code":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CONTRACT_JUDGE_V1","required_evidence_keys":["contract_judged","step_result","blocking_codes","integral_design_judgment","material_evidence_refs"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"operation_code":"CREACION_SKILL_LF","step_id":"close","step_order":27,"execution_order":370,"contract_code":"CONTRACT_CREACION_SKILL_LF_CLOSE_V1","purpose":"Cerrar formalmente el flujo de creación de la skill solo con todos los gates previos en PASS.","input_required":["skill_request_packet","operation_steps","close_verified"],"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"close_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"close_verified","invented_source_or_destination":true},"blocking_code":"BLOCKED_CLOSE_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CLOSE_V1","required_evidence_keys":["close_verified","step_result","blocking_codes","documentary_gate_receipt","integral_delivery_status","pending_receipts"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"operation_code":"CREACION_SKILL_LF","step_id":"generic_vs_specific","step_order":11,"execution_order":110,"contract_code":"CONTRACT_CREACION_SKILL_LF_GENERIC_VS_SPECIFIC_V1","purpose":"Decidir si la skill debe ser genérica reutilizable o específica de dominio, evitando duplicar capacidades existentes.","input_required":["skill_request_packet","operation_steps","generic_vs_specific_decided"],"resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"naming_policy_ref":"gobernanza/contratos/contrato_skill_lf.yaml#integral_delivery.scope.naming_policy","must_have_evidence":"generic_vs_specific_decided","must_not_be_generic":true,"must_match_step_purpose":true,"naming_validated_required":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"generic_vs_specific_decided","invented_source_or_destination":true,"invalid_or_missing_naming_scope":true},"blocking_code":"BLOCKED_GENERIC_VS_SPECIFIC_NOT_CLEAN","mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GENERIC_VS_SPECIFIC_V1","required_evidence_keys":["generic_vs_specific_decided","step_result","blocking_codes","reuse_assessment","scope_justification","naming_validated"],"next_if_pass":"NEXT_BY_EXECUTION_ORDER","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","status":"ACTIVE","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-SC12-REG-TRAIN-47622779657"}]$fixture_lf_operation_step_contracts$::jsonb);
INSERT INTO public.lf_operation_step_judge_bindings SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_step_judge_bindings,$fixture_lf_operation_step_judge_bindings$[{"operation_code":"CREACION_SKILL_LF","step_order":0,"step_id":"init_execution","judge_code":"MINI_JUDGE_CREACION_SKILL_INIT_EXECUTION","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"EXECUTION_INIT_FAILED","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["execution_row_created","execution_id","operation_code","target_type","status","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 02:17:43.611413+00","updated_at":"2026-08-30 02:17:43.611413+00","created_by_execution_id":"GOV-TRANSVERSAL-INIT-EXECUTION-LOT6-20260829","updated_by_execution_id":"GOV-TRANSVERSAL-INIT-EXECUTION-LOT6-20260829"},{"operation_code":"CREACION_SKILL_LF","step_order":37,"step_id":"blocking_overrides_validation","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_BLOCKING_OVERRIDES_VALIDATION_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_BLOCKING_OVERRIDES_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["blocking_overrides_verified","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","step_order":17,"step_id":"completeness","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_COMPLETENESS_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_COMPLETENESS_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["completeness_verified","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","step_order":33,"step_id":"evals_depth_validation","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EVALS_DEPTH_VALIDATION_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_EVALS_DEPTH_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["evals_depth_verified","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","step_order":25,"step_id":"evidence_log","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EVIDENCE_LOG_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_EVIDENCE_LOG_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["evidence_logged","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","step_order":32,"step_id":"examples_depth_validation","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EXAMPLES_DEPTH_VALIDATION_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_EXAMPLES_DEPTH_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["examples_depth_verified","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","step_order":8,"step_id":"intake","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_INTAKE_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_INTAKE_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["skill_intake_payload","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","step_order":34,"step_id":"judge_depth_validation","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_JUDGE_DEPTH_VALIDATION_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_JUDGE_DEPTH_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["judge_depth_verified","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","step_order":21,"step_id":"manifest","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_MANIFEST_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_MANIFEST_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["manifest_built","step_result","blocking_codes","association_plan","catalog_plan","descriptor_plan","revision_binding"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"operation_code":"CREACION_SKILL_LF","step_order":36,"step_id":"output_modes_validation","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OUTPUT_MODES_VALIDATION_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_OUTPUT_MODES_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["output_modes_verified","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","step_order":31,"step_id":"pack_internal_depth_validation","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PACK_INTERNAL_DEPTH_VALIDATION_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_PACK_DEPTH_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["pack_depth_verified","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","step_order":29,"step_id":"pre_write_execution_binding_gate","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PRE_WRITE_EXECUTION_BINDING_GATE_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_PRE_WRITE_BINDING_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["execution_binding_verified","write_plan","write_plan_hash","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":28,"step_id":"report_output","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPORT_OUTPUT_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_REPORT_OUTPUT_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["report_generated","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","step_order":22,"step_id":"rule_trace","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RULE_TRACE_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_RULE_TRACE_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["rule_trace_done","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","step_order":35,"step_id":"schema_depth_validation","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_SCHEMA_DEPTH_VALIDATION_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_SCHEMA_DEPTH_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["schema_depth_verified","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","step_order":30,"step_id":"step_depth_validation","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_STEP_DEPTH_VALIDATION_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_STEP_DEPTH_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["step_depth_verified","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","step_order":27,"step_id":"close","judge_code":"JUDGE-CREACION_SKILL_LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_CLOSE_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["close_verified","step_result","blocking_codes","documentary_gate_receipt","integral_delivery_status","pending_receipts"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"operation_code":"CREACION_SKILL_LF","step_order":4,"step_id":"contract_read","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CONTRACT_READ_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_CONTRACT_READ_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["contract_read","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":6,"step_id":"destination_validate","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DESTINATION_VALIDATE_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_DESTINATION_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["destination_validated","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":2,"step_id":"operational_source","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OPERATIONAL_SOURCE_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_OPERATIONAL_SOURCE_NOT_READ","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["source_read","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":9,"step_id":"duplicate_check","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DUPLICATE_CHECK_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_DUPLICATE_CHECK_NOT_DONE","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["duplicate_checked","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":5,"step_id":"repo_inventory_full","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPO_INVENTORY_FULL_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_REPO_INVENTORY_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["repo_inventory_read","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":19,"step_id":"rubric","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RUBRIC_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_RUBRIC_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["rubric_scored","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":1,"step_id":"router","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_ROUTER_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_ROUTER_NOT_READ","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["router_read","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":16,"step_id":"operational_evidence_pack_check","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OPERATIONAL_EVIDENCE_PACK_CHECK_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_EVIDENCE_PACK_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["evidence_pack_checked","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":3,"step_id":"repo_matrix_read","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPO_MATRIX_READ_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_REPO_MATRIX_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["repo_matrix_read","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":14,"step_id":"decision_matrix","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DECISION_MATRIX_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_DECISION_MATRIX_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["decision_matrix_built","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":12,"step_id":"research_pack","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RESEARCH_PACK_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_RESEARCH_PACK_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["research_pack_built","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":13,"step_id":"research_to_rules_matrix","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RESEARCH_TO_RULES_MATRIX_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_RESEARCH_TO_RULES_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["rules_matrix_built","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":38,"step_id":"partial_scope_guard","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PARTIAL_SCOPE_GUARD_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_PARTIAL_SCOPE_GUARD_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["complete_operation_scope_confirmed_or_blocked","step_result","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":23,"step_id":"github_write","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GITHUB_WRITE_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_GITHUB_WRITE_FAILED","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["repo","branch","written_files","commit_sha","partial_write_detected","write_plan_hash","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":24,"step_id":"github_readback","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GITHUB_READBACK_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_GITHUB_READBACK_FAILED","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["repo","branch","readback_files","sha_match_status","files_count","commit_sha","write_plan_hash","blocking_codes"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":7,"step_id":"creator_asset","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CREATOR_ASSET_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_CREATOR_ASSET_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["act0043_checked","step_result","blocking_codes","identity_source_ref"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"operation_code":"CREACION_SKILL_LF","step_order":10,"step_id":"classification","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CLASSIFICATION_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_CLASSIFICATION_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["classification_payload","step_result","blocking_codes","business_scope","authorized_businesses","scope_authority_ref"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"operation_code":"CREACION_SKILL_LF","step_order":11,"step_id":"generic_vs_specific","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GENERIC_VS_SPECIFIC_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_GENERIC_VS_SPECIFIC_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["generic_vs_specific_decided","step_result","blocking_codes","reuse_assessment","scope_justification","naming_validated"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-12-06 07:26:21.531392+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-SKILL-SC12-REG-TRAIN-47622779657"},{"operation_code":"CREACION_SKILL_LF","step_order":15,"step_id":"canonical_design","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CANONICAL_DESIGN_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_CANONICAL_DESIGN_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["canonical_design_done","step_result","blocking_codes","selection_descriptor","consumer_justifications","input_output_contract_refs","execution_binding_plan"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"operation_code":"CREACION_SKILL_LF","step_order":18,"step_id":"compatibility","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_COMPATIBILITY_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_COMPATIBILITY_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["compatibility_verified","step_result","blocking_codes","consumer_authority_readback","business_channel_effect_compatibility","policy_plan_validation"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"operation_code":"CREACION_SKILL_LF","step_order":20,"step_id":"sandbox","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_SANDBOX_V1","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_SANDBOX_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["sandbox_run","step_result","blocking_codes","functional_case_receipts","negative_scope_cases","exact_candidate_revision"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"operation_code":"CREACION_SKILL_LF","step_order":26,"step_id":"contract_judge","judge_code":"JUDGE_CONTRATO_SKILL_LF","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","required_evidence_keys":["contract_judged","step_result","blocking_codes","integral_design_judgment","material_evidence_refs"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"}]$fixture_lf_operation_step_judge_bindings$::jsonb);
INSERT INTO public.lf_operation_judges SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_judges,$fixture_lf_operation_judges$[{"operation_code":"CREACION_SKILL_LF","judge_code":"JUDGE_CONTRATO_SKILL_LF","judge_path":"gobernanza/judges/judge_contrato_skill_lf.yaml","judge_sha":"825a4368d3ddfec20bb2cab392563d8a392d1845","pass_if":["repo_matrix_read","contract_read","destination_validated","runtime_no_habilitado","automatic_impact_bloqueado","all_required_steps_pass","research_pack_pass","research_pack_evidence_strong","research_to_rules_matrix_present","decision_matrix_present","source_sha_present","contract_sha_present","judge_sha_present","github_write_done","github_readback_done","no_blocking_observations"],"fail_if":["write_without_contract","wrong_repository","wrong_path","runtime_enabled","automatic_impact_enabled","no_readback","missing_execution_id","missing_required_step","missing_research_pack","weak_research_pack_evidence","missing_research_to_rules_matrix","missing_decision_matrix","assistant_freeform_decision","missing_source_sha","missing_contract_sha","missing_judge_sha","blocking_observations"],"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-05-28 02:58:26.952614+00","updated_at":"2026-12-06 12:17:30.235089+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","judge_code":"JUDGE_STEP_PACK_DEPTH_GATE_LF","judge_path":"supabase/judges/step_pack_depth_gate_lf","judge_sha":"JUDGE-DEPTH-GATE-20260601-001","pass_if":["pre_write_execution_binding_gate_pass","step_depth_validation_pass","pack_internal_depth_validation_pass","examples_depth_validation_pass","evals_depth_validation_pass","judge_depth_validation_pass","schema_depth_validation_pass","output_modes_validation_pass","blocking_overrides_validation_pass"],"fail_if":["missing_execution_binding","missing_step_depth_evidence","weak_pack_item","basic_examples","non_executable_evals","judge_without_fail_if","schema_allows_generic_evidence","freeform_output_mode","override_not_enforced"],"result_values":["DEPTH_PASS","DEPTH_FAIL","RETURN_TO_WORKER","BLOCKED_BY_DEPTH_GATE"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-06-01 23:03:25.583649+00","updated_at":"2026-06-01 23:03:25.583649+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":null},{"operation_code":"CREACION_SKILL_LF","judge_code":"JUDGE-CREACION_SKILL_LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1","judge_path":"supabase://public/lf_operation_judges/CREACION_SKILL_LF/no_close_if_required_step_not_clean_pass","judge_sha":"MIGRATION_20260531_CREACION_SKILL_LF_ENFORCEMENT","pass_if":{"pass_if":["all_required_steps_exist","all_required_steps_clean_pass","no_missing","no_pass_with_restrictions","no_blocked","no_return_to_worker","closure_allowed_not_false","blocked_from_closure_not_true","security_hold_not_active","manifest_not_blocking","final_steps_not_symbolic_only"],"base_judge_ref":"JUDGE_CONTRATO_SKILL_LF"},"fail_if":{"fail_if":["missing_required_step","required_step_not_clean_pass","PASS_WITH_RESTRICTIONS","BLOCKED","RETURN_TO_WORKER","closure_allowed_false","blocked_from_closure_true","security_hold_active","manifest_blocks_closure","contract_judge_close_or_report_output_pass_when_blocked","symbolic_PASS","symbolic_VALIDATED"]},"result_values":["PASS_CLEAN","BLOCKED_BY_ENFORCEMENT","FAIL_ENFORCEMENT_STILL_VISIBLE_IN_CHECKLIST"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-05-31 10:56:59.809964+00","updated_at":"2026-05-31 10:56:59.809964+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":null},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_INIT_EXECUTION","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/init_execution","judge_sha":null,"pass_if":["execution_row_created","operation_code_exact","target_type_skill","status_in_progress"],"fail_if":["execution_row_missing","execution_init_failed","wrong_operation_code","wrong_target_type","wrong_status"],"result_values":["STEP_CLEAN_PASS","RETURN_TO_WORKER_FOR_SELF_REPAIR","EXECUTION_INIT_FAILED"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 02:17:43.611413+00","updated_at":"2026-08-30 02:17:43.611413+00","created_by_execution_id":"GOV-TRANSVERSAL-INIT-EXECUTION-LOT6-20260829","updated_by_execution_id":"GOV-TRANSVERSAL-INIT-EXECUTION-LOT6-20260829"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_BLOCKING_OVERRIDES_VALIDATION_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/blocking_overrides_validation","judge_sha":"CONTRACT_CREACION_SKILL_LF_BLOCKING_OVERRIDES_VALIDATION_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_BLOCKING_OVERRIDES_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CANONICAL_DESIGN_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/canonical_design","judge_sha":"CONTRACT_CREACION_SKILL_LF_CANONICAL_DESIGN_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"canonical_design_done","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CANONICAL_DESIGN_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CLASSIFICATION_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/classification","judge_sha":"CONTRACT_CREACION_SKILL_LF_CLASSIFICATION_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"classification_payload","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CLASSIFICATION_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CLOSE_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/close","judge_sha":"CONTRACT_CREACION_SKILL_LF_CLOSE_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"close_verified","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CLOSE_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_COMPATIBILITY_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/compatibility","judge_sha":"CONTRACT_CREACION_SKILL_LF_COMPATIBILITY_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"compatibility_verified","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_COMPATIBILITY_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_COMPLETENESS_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/completeness","judge_sha":"CONTRACT_CREACION_SKILL_LF_COMPLETENESS_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_COMPLETENESS_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CONTRACT_JUDGE_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/contract_judge","judge_sha":"CONTRACT_CREACION_SKILL_LF_CONTRACT_JUDGE_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"contract_judged","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CONTRACT_READ_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/contract_read","judge_sha":"CONTRACT_CREACION_SKILL_LF_CONTRACT_READ_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"contract_read","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_READ_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CREATOR_ASSET_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/creator_asset","judge_sha":"CONTRACT_CREACION_SKILL_LF_CREATOR_ASSET_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"act0043_checked","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CREATOR_ASSET_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DECISION_MATRIX_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/decision_matrix","judge_sha":"CONTRACT_CREACION_SKILL_LF_DECISION_MATRIX_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"decision_matrix_built","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_DECISION_MATRIX_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DESTINATION_VALIDATE_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/destination_validate","judge_sha":"CONTRACT_CREACION_SKILL_LF_DESTINATION_VALIDATE_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"destination_validated","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_DESTINATION_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DUPLICATE_CHECK_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/duplicate_check","judge_sha":"CONTRACT_CREACION_SKILL_LF_DUPLICATE_CHECK_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"duplicate_checked","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_DUPLICATE_CHECK_NOT_DONE"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EVALS_DEPTH_VALIDATION_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/evals_depth_validation","judge_sha":"CONTRACT_CREACION_SKILL_LF_EVALS_DEPTH_VALIDATION_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_EVALS_DEPTH_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EVIDENCE_LOG_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/evidence_log","judge_sha":"CONTRACT_CREACION_SKILL_LF_EVIDENCE_LOG_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_EVIDENCE_LOG_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EXAMPLES_DEPTH_VALIDATION_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/examples_depth_validation","judge_sha":"CONTRACT_CREACION_SKILL_LF_EXAMPLES_DEPTH_VALIDATION_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_EXAMPLES_DEPTH_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GENERIC_VS_SPECIFIC_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/generic_vs_specific","judge_sha":"CONTRACT_CREACION_SKILL_LF_GENERIC_VS_SPECIFIC_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"generic_vs_specific_decided","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_GENERIC_VS_SPECIFIC_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GITHUB_READBACK_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/github_readback","judge_sha":"CONTRACT_CREACION_SKILL_LF_GITHUB_READBACK_V1","pass_if":["readback_called_after_write","all_required_written_files_read","file_sha_matches_expected_when_provided","readback_file_count_matches_written_files"],"fail_if":{"sha_mismatch":"BLOCKED_GITHUB_READBACK_SHA_MISMATCH","hash_mismatch":"BLOCKED_GITHUB_READBACK_CONTENT_HASH_MISMATCH","count_mismatch":"BLOCKED_GITHUB_READBACK_COUNT_MISMATCH","file_not_found":"BLOCKED_GITHUB_READBACK_FILE_NOT_FOUND","readback_failed":"BLOCKED_GITHUB_READBACK_FAILED"},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_GITHUB_READBACK_FAILED"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GITHUB_WRITE_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/github_write","judge_sha":"CONTRACT_CREACION_SKILL_LF_GITHUB_WRITE_V1","pass_if":["writer_called_only_after_pre_write_gate","all_written_paths_in_write_plan","commit_sha_returned","file_sha_returned_for_each_written_file","partial_write_detected_false"],"fail_if":{"sha_missing":"BLOCKED_WRITE_EVIDENCE_MISSING","write_failed":"BLOCKED_GITHUB_WRITE_FAILED","partial_write":"BLOCKED_PARTIAL_GITHUB_WRITE","token_missing":"BLOCKED_MISSING_GITHUB_TOKEN","path_outside_plan":"BLOCKED_WRITE_OUTSIDE_PLAN"},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_GITHUB_WRITE_FAILED"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_INTAKE_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/intake","judge_sha":"CONTRACT_CREACION_SKILL_LF_INTAKE_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_INTAKE_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_JUDGE_DEPTH_VALIDATION_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/judge_depth_validation","judge_sha":"CONTRACT_CREACION_SKILL_LF_JUDGE_DEPTH_VALIDATION_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_JUDGE_DEPTH_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_MANIFEST_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/manifest","judge_sha":"CONTRACT_CREACION_SKILL_LF_MANIFEST_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_MANIFEST_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OPERATIONAL_EVIDENCE_PACK_CHECK_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/operational_evidence_pack_check","judge_sha":"CONTRACT_CREACION_SKILL_LF_OPERATIONAL_EVIDENCE_PACK_CHECK_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"evidence_pack_checked","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_EVIDENCE_PACK_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OPERATIONAL_SOURCE_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/operational_source","judge_sha":"CONTRACT_CREACION_SKILL_LF_OPERATIONAL_SOURCE_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"source_read","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_OPERATIONAL_SOURCE_NOT_READ"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OUTPUT_MODES_VALIDATION_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/output_modes_validation","judge_sha":"CONTRACT_CREACION_SKILL_LF_OUTPUT_MODES_VALIDATION_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_OUTPUT_MODES_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PACK_INTERNAL_DEPTH_VALIDATION_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/pack_internal_depth_validation","judge_sha":"CONTRACT_CREACION_SKILL_LF_PACK_INTERNAL_DEPTH_VALIDATION_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_PACK_DEPTH_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PARTIAL_SCOPE_GUARD_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/partial_scope_guard","judge_sha":"CONTRACT_CREACION_SKILL_LF_PARTIAL_SCOPE_GUARD_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"complete_operation_scope_confirmed_or_blocked","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_PARTIAL_SCOPE_GUARD_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PRE_WRITE_EXECUTION_BINDING_GATE_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/pre_write_execution_binding_gate","judge_sha":"CONTRACT_CREACION_SKILL_LF_PRE_WRITE_EXECUTION_BINDING_GATE_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_PRE_WRITE_BINDING_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPO_INVENTORY_FULL_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/repo_inventory_full","judge_sha":"CONTRACT_CREACION_SKILL_LF_REPO_INVENTORY_FULL_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"repo_inventory_read","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_REPO_INVENTORY_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPO_MATRIX_READ_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/repo_matrix_read","judge_sha":"CONTRACT_CREACION_SKILL_LF_REPO_MATRIX_READ_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"repo_matrix_read","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_REPO_MATRIX_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPORT_OUTPUT_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/report_output","judge_sha":"CONTRACT_CREACION_SKILL_LF_REPORT_OUTPUT_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_REPORT_OUTPUT_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RESEARCH_PACK_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/research_pack","judge_sha":"CONTRACT_CREACION_SKILL_LF_RESEARCH_PACK_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"research_pack_built","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_RESEARCH_PACK_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RESEARCH_TO_RULES_MATRIX_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/research_to_rules_matrix","judge_sha":"CONTRACT_CREACION_SKILL_LF_RESEARCH_TO_RULES_MATRIX_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"rules_matrix_built","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_RESEARCH_TO_RULES_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_ROUTER_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/router","judge_sha":"CONTRACT_CREACION_SKILL_LF_ROUTER_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"router_read","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_ROUTER_NOT_READ"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RUBRIC_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/rubric","judge_sha":"CONTRACT_CREACION_SKILL_LF_RUBRIC_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"rubric_scored","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_RUBRIC_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RULE_TRACE_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/rule_trace","judge_sha":"CONTRACT_CREACION_SKILL_LF_RULE_TRACE_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_RULE_TRACE_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_SANDBOX_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/sandbox","judge_sha":"CONTRACT_CREACION_SKILL_LF_SANDBOX_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"sandbox_run","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_SANDBOX_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-10-06 19:54:33.993271+00","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_SCHEMA_DEPTH_VALIDATION_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/schema_depth_validation","judge_sha":"CONTRACT_CREACION_SKILL_LF_SCHEMA_DEPTH_VALIDATION_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_SCHEMA_DEPTH_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_STEP_DEPTH_VALIDATION_V1","judge_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/step_depth_validation","judge_sha":"CONTRACT_CREACION_SKILL_LF_STEP_DEPTH_VALIDATION_V1","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_STEP_DEPTH_NOT_CLEAN"},"status":"ACTIVE_ENFORCEMENT","created_at":"2026-08-30 00:49:09.29861+00","updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"}]$fixture_lf_operation_judges$::jsonb);
INSERT INTO public.lf_operation_contracts SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_contracts,$fixture_lf_operation_contracts$[{"operation_code":"CREACION_SKILL_LF","contract_code":"CONTRACT-CREACION_SKILL_LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1","contract_path":"supabase://public/lf_operation_contracts/CREACION_SKILL_LF/no_close_if_required_step_not_clean_pass","contract_sha":"MIGRATION_20260531_CREACION_SKILL_LF_ENFORCEMENT","required_before_write":["router_read","operational_source_read","contract_read","judge_read","all_required_steps_exist_before_final"],"allowed":{"final_status":"BLOCKED_BY_ENFORCEMENT_UNTIL_CLEAN_PASS","base_contract_ref":"CONTRATO_SKILL_LF","validated_allowed":false,"production_allowed":false},"blocked":["MISSING","PASS_WITH_RESTRICTIONS","BLOCKED","RETURN_TO_WORKER","closure_allowed=false","blocked_from_closure=true","security_hold_active","manifest_blocks_closure","symbolic_PASS","symbolic_VALIDATED","final_step_when_blocked"],"required_after_write":["all_required_steps_STEP_PASS_WITH_EVIDENCE","no_missing","no_pass_with_restrictions","no_blocked","no_return_to_worker","closure_allowed_not_false","blocked_from_closure_not_true","security_hold_not_active","manifest_not_blocking","contract_judge_close_report_output_not_symbolic"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-05-31 10:56:59.809964+00","updated_at":"2026-05-31 10:56:59.809964+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":null},{"operation_code":"CREACION_SKILL_LF","contract_code":"CONTRACT-SKILL-GENERAL-DEPTH-LF-v0.1","contract_path":"supabase/public/lf_operation_contracts/CREACION_SKILL_LF/CONTRACT-SKILL-GENERAL-DEPTH-LF-v0.1","contract_sha":"supabase-contract-readback-20260601-skill-general-depth-v01","required_before_write":["router_read","v_lf_fuente_operativa_read","contract_read","execution_bound_to_target_before_change","all_required_depth_steps_registered","step_depth_validation_required","pack_internal_depth_validation_required","examples_depth_validation_required","evals_depth_validation_required","judge_depth_validation_required","schema_depth_validation_required","output_modes_validation_required","blocking_overrides_validation_required","minimal_contract_first_check"],"allowed":{"validated_allowed":false,"runtime_enable_allowed":false,"production_general_allowed":false,"minimal_contract_first_required":true,"small_patch_preferred_when_sufficient":true,"close_allowed_only_after_all_depth_gates_pass":true,"pass_allowed_only_with_concrete_depth_evidence":true,"write_allowed_only_after_canonical_execution_binding":true,"pack_pass_allowed_only_if_each_internal_item_has_depth_matrix":true,"github_required_only_when operation scope includes repository write":true},"blocked":["direct_write_without_lf_operation_execution","step_pass_without_depth_evidence","pack_pass_with_weak_internal_item","symbolic_PASS","symbolic_VALIDATED","score_without_evidence","generic_or_basic_examples_as_depth","non_executable_eval_as_depth","judge_without_fail_if_thresholds","schema_allowing_generic_evidence","freeform_output_mode_without_closed_template","override_not_enforced","runtime_enable","validated_mark","production_general_claim","new_layer_without_minimal_contract_first_check","oversized_example_when_small_contract_patch_sufficient"],"required_after_write":["readback_contract_active","readback_depth_judge_active","negative_skill_weak_internal_pack_blocked","negative_score_without_evidence_blocked","negative_symbolic_pass_blocked","positive_full_depth_pass_documented","no_github_write","no_lf_activos_write","no_runtime","no_validated","minimal_patch_scope_readback"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-06-02 01:11:25.585947+00","updated_at":"2026-06-02 09:35:50.216322+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":null},{"operation_code":"CREACION_SKILL_LF","contract_code":"CONTRATO_SKILL_LF","contract_path":"gobernanza/contratos/contrato_skill_lf.yaml","contract_sha":"4969d85792ac42fab66672d7b99c8de809297408","required_before_write":["read_router","read_operational_source","read_repo_matrix","read_contract","validate_repo","validate_path","validate_file_name","research_pack_pass","research_pack_evidence_strong","research_to_rules_matrix_present","decision_matrix_present"],"allowed":{"runtime":"NO_HABILITADO","repository":"cristhianlujan/claude-persona-lf-patch","path_prefix":"/skills/","document_status":"CANDIDATO","automatic_impact":"BLOQUEADO","operational_status":"READ_ONLY"},"blocked":["write_without_contract","write_without_readback","missing_research_pack","weak_research_pack_evidence","missing_research_to_rules_matrix","missing_decision_matrix","assistant_freeform_decision","enable_runtime","mark_vigente","mark_aprobado"],"required_after_write":["github_readback","commit_sha","blob_sha","all_required_steps_pass","source_sha_present","contract_sha_present","judge_sha_present","contract_judge","evidence_log_if_available"],"status":"CANDIDATO_READ_ONLY","created_at":"2026-05-28 02:58:26.952614+00","updated_at":"2026-12-06 07:26:21.531392+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-SC12-REG-TRAIN-47622779657"}]$fixture_lf_operation_contracts$::jsonb);
-- Live preimage MD5 1837873ff152a31db399327dec0f6c11
CREATE OR REPLACE FUNCTION public.fn_lf_operation_provenance_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_created_operation text;
  v_updated_operation text;
  v_created_status text;
  v_updated_status text;
  v_created_manifest jsonb;
  v_updated_manifest jsonb;
  v_validate_created boolean;
  v_validate_updated boolean;
  v_target_status text;
  v_created_bootstrap_allowed boolean := false;
  v_updated_bootstrap_allowed boolean := false;
  v_created_runtime_update_allowed boolean := false;
  v_updated_runtime_update_allowed boolean := false;
begin
  if tg_op = 'UPDATE' and new.operation_code is distinct from old.operation_code then
    raise exception 'LF_OPERATION_PROVENANCE_OPERATION_CODE_IMMUTABLE:%:%', old.operation_code, new.operation_code
      using errcode = '23514';
  end if;

  v_validate_created := tg_op = 'INSERT'
    or (tg_op = 'UPDATE' and new.created_by_execution_id is distinct from old.created_by_execution_id);
  v_validate_updated := tg_op = 'INSERT'
    or (tg_op = 'UPDATE' and new.updated_by_execution_id is distinct from old.updated_by_execution_id);

  if tg_table_name = 'lf_operation_registry' then
    v_target_status := new.status;
  else
    select r.status into v_target_status
    from public.lf_operation_registry r
    where r.operation_code = new.operation_code;
  end if;

  if v_validate_created then
    if new.created_by_execution_id is null or btrim(new.created_by_execution_id) = '' or new.created_by_execution_id = 'UNKNOWN' then
      raise exception 'LF_OPERATION_PROVENANCE_CREATED_EXECUTION_REQUIRED'
        using errcode = '23514';
    end if;

    select e.operation_code,e.status,e.manifest
      into v_created_operation,v_created_status,v_created_manifest
    from public.lf_operation_execution e
    where e.execution_id = new.created_by_execution_id;

    if v_created_operation is null then
      raise exception 'LF_OPERATION_PROVENANCE_CREATED_EXECUTION_MISSING:%', new.created_by_execution_id
        using errcode = '23503';
    end if;

    v_created_bootstrap_allowed :=
      v_created_operation = 'VULNERABILITY_COVERAGE_REPAIR_LF'
      and v_created_status = 'IN_PROGRESS'
      and coalesce((v_created_manifest->>'governance_bootstrap')::boolean,false) = true
      and v_created_manifest->>'bootstrap_operation_code' = new.operation_code
      and coalesce(v_created_manifest->>'bootstrap_status_ceiling','') = 'SANDBOX_ACTIVE'
      and v_target_status in ('SANDBOX_ACTIVE','CANDIDATO_READ_ONLY');

    v_created_runtime_update_allowed :=
      v_created_operation = 'ACTUALIZACION_RUNTIME_EJECUCION_PERFIL_LF'
      and v_created_status = 'IN_PROGRESS'
      and coalesce((v_created_manifest->>'runtime_update_governed')::boolean,false) = true
      and v_created_manifest->>'target_operation' = new.operation_code;

    if v_created_operation <> new.operation_code
       and not v_created_bootstrap_allowed
       and not v_created_runtime_update_allowed then
      raise exception 'LF_OPERATION_PROVENANCE_CREATED_SCOPE_MISMATCH:%:%:%',
        new.created_by_execution_id, v_created_operation, new.operation_code
        using errcode = '23514';
    end if;
  end if;

  if v_validate_updated and new.updated_by_execution_id is not null and btrim(new.updated_by_execution_id) <> '' then
    select e.operation_code,e.status,e.manifest
      into v_updated_operation,v_updated_status,v_updated_manifest
    from public.lf_operation_execution e
    where e.execution_id = new.updated_by_execution_id;

    if v_updated_operation is null then
      raise exception 'LF_OPERATION_PROVENANCE_UPDATED_EXECUTION_MISSING:%', new.updated_by_execution_id
        using errcode = '23503';
    end if;

    v_updated_bootstrap_allowed :=
      v_updated_operation = 'VULNERABILITY_COVERAGE_REPAIR_LF'
      and v_updated_status = 'IN_PROGRESS'
      and coalesce((v_updated_manifest->>'governance_bootstrap')::boolean,false) = true
      and v_updated_manifest->>'bootstrap_operation_code' = new.operation_code
      and coalesce(v_updated_manifest->>'bootstrap_status_ceiling','') = 'SANDBOX_ACTIVE'
      and v_target_status in ('SANDBOX_ACTIVE','CANDIDATO_READ_ONLY');

    v_updated_runtime_update_allowed :=
      v_updated_operation = 'ACTUALIZACION_RUNTIME_EJECUCION_PERFIL_LF'
      and v_updated_status = 'IN_PROGRESS'
      and coalesce((v_updated_manifest->>'runtime_update_governed')::boolean,false) = true
      and v_updated_manifest->>'target_operation' = new.operation_code;

    if v_updated_operation <> new.operation_code
       and not v_updated_bootstrap_allowed
       and not v_updated_runtime_update_allowed then
      raise exception 'LF_OPERATION_PROVENANCE_UPDATED_SCOPE_MISMATCH:%:%:%',
        new.updated_by_execution_id, v_updated_operation, new.operation_code
        using errcode = '23514';
    end if;
  end if;

  return new;
end;
$function$;
-- Live preimage MD5 311a0377c43c0698ec12826c1a7f6a78
CREATE OR REPLACE FUNCTION public.fn_lf_operation_reserve_execution_v1(p_execution_id text, p_operation_code text, p_target_type text, p_target_code text, p_idempotency_key text, p_request_sha256 text, p_actor_execution_id text, p_target_repo text DEFAULT NULL::text, p_target_path text DEFAULT NULL::text, p_manifest jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  v_row public.lf_operation_execution%rowtype;
  v_inserted boolean := false;
begin
  if btrim(coalesce(p_execution_id,''))='' then raise exception 'INVALID_EXECUTION_ID'; end if;
  if btrim(coalesce(p_operation_code,''))='' then raise exception 'INVALID_OPERATION_CODE'; end if;
  if btrim(coalesce(p_target_type,''))='' or btrim(coalesce(p_target_code,''))='' then raise exception 'INVALID_TARGET'; end if;
  if btrim(coalesce(p_idempotency_key,''))='' or length(p_idempotency_key)>200 then raise exception 'INVALID_IDEMPOTENCY_KEY'; end if;
  if coalesce(p_request_sha256,'') !~ '^[0-9a-f]{64}$' then raise exception 'INVALID_REQUEST_SHA256'; end if;
  if btrim(coalesce(p_actor_execution_id,''))='' then raise exception 'INVALID_ACTOR_EXECUTION_ID'; end if;
  if p_manifest is null or jsonb_typeof(p_manifest)<>'object' then raise exception 'INVALID_MANIFEST'; end if;

  insert into public.lf_operation_execution(
    execution_id,operation_code,target_type,target_code,target_repo,target_path,
    idempotency_key,request_sha256,manifest,created_by_execution_id
  ) values (
    p_execution_id,p_operation_code,p_target_type,p_target_code,p_target_repo,p_target_path,
    p_idempotency_key,p_request_sha256,p_manifest,p_actor_execution_id
  )
  on conflict (operation_code,idempotency_key) where idempotency_key is not null do nothing
  returning * into v_row;

  if v_row.execution_id is not null then
    v_inserted := true;
  else
    select * into v_row
    from public.lf_operation_execution
    where operation_code=p_operation_code and idempotency_key=p_idempotency_key;
  end if;

  if v_row.execution_id is null then raise exception 'IDEMPOTENCY_RESERVATION_UNAVAILABLE'; end if;
  if v_row.request_sha256 is distinct from p_request_sha256 then
    raise exception 'IDEMPOTENCY_KEY_REUSED_WITH_DIFFERENT_REQUEST';
  end if;
  if v_row.target_type is distinct from p_target_type
     or v_row.target_code is distinct from p_target_code
     or v_row.target_repo is distinct from p_target_repo
     or v_row.target_path is distinct from p_target_path then
    raise exception 'IDEMPOTENCY_REPLAY_TARGET_MISMATCH';
  end if;

  return jsonb_build_object(
    'result',case when v_inserted then 'RESERVED_NEW_EXECUTION' else 'REPLAY_EXISTING_EXECUTION' end,
    'execution_id',v_row.execution_id,
    'operation_code',v_row.operation_code,
    'idempotency_key',v_row.idempotency_key,
    'request_sha256',v_row.request_sha256,
    'status',v_row.status,
    'dispatch_permitted',v_inserted
  );
end;
$function$;
-- Live preimage MD5 fc9d5c49bcf7aed2200fe8555a2c5cfc
CREATE OR REPLACE FUNCTION public.lf_creation_factory_parity_guard_v1(p_operation_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  v_active integer;
  v_contract_ok integer;
  v_binding_ok integer;
  v_judge_ok integer;
  v_missing jsonb;
begin
  if p_operation_code not in ('CREACION_CARD_LF','CREACION_SKILL_LF','CREACION_PERFIL_LF') then
    return jsonb_build_object('valid',false,'verdict','BLOCK','code','UNSUPPORTED_CREATION_FACTORY');
  end if;

  select count(*) into v_active
  from public.lf_operation_steps s
  where s.operation_code=p_operation_code and s.active is true;

  select count(*) into v_contract_ok
  from public.lf_operation_steps s
  where s.operation_code=p_operation_code and s.active is true
    and (select count(*) from public.lf_operation_step_contracts c
         where c.operation_code=s.operation_code and c.step_id=s.step_id
           and c.step_order=s.step_order and c.status='ACTIVE')=1;

  select count(*) into v_binding_ok
  from public.lf_operation_steps s
  where s.operation_code=p_operation_code and s.active is true
    and (select count(*) from public.lf_operation_step_judge_bindings b
         where b.operation_code=s.operation_code and b.step_id=s.step_id
           and b.step_order=s.step_order and b.status='ACTIVE_ENFORCEMENT')=1;

  select count(*) into v_judge_ok
  from public.lf_operation_steps s
  where s.operation_code=p_operation_code and s.active is true
    and exists (
      select 1
      from public.lf_operation_step_judge_bindings b
      join public.lf_operation_judges j
        on j.operation_code=b.operation_code and j.judge_code=b.judge_code
      where b.operation_code=s.operation_code and b.step_id=s.step_id
        and b.step_order=s.step_order and b.status='ACTIVE_ENFORCEMENT'
        and j.status='ACTIVE_ENFORCEMENT'
    );

  select coalesce(jsonb_agg(jsonb_build_object(
    'step_id',s.step_id,'step_order',s.step_order,'execution_order',s.execution_order,
    'contract_count',(select count(*) from public.lf_operation_step_contracts c
      where c.operation_code=s.operation_code and c.step_id=s.step_id and c.step_order=s.step_order and c.status='ACTIVE'),
    'binding_count',(select count(*) from public.lf_operation_step_judge_bindings b
      where b.operation_code=s.operation_code and b.step_id=s.step_id and b.step_order=s.step_order and b.status='ACTIVE_ENFORCEMENT')
  ) order by coalesce(s.execution_order,s.step_order),s.step_order),'[]'::jsonb)
  into v_missing
  from public.lf_operation_steps s
  where s.operation_code=p_operation_code and s.active is true
    and (
      (select count(*) from public.lf_operation_step_contracts c
       where c.operation_code=s.operation_code and c.step_id=s.step_id and c.step_order=s.step_order and c.status='ACTIVE')<>1
      or
      (select count(*) from public.lf_operation_step_judge_bindings b
       where b.operation_code=s.operation_code and b.step_id=s.step_id and b.step_order=s.step_order and b.status='ACTIVE_ENFORCEMENT')<>1
      or not exists (
        select 1 from public.lf_operation_step_judge_bindings b
        join public.lf_operation_judges j on j.operation_code=b.operation_code and j.judge_code=b.judge_code
        where b.operation_code=s.operation_code and b.step_id=s.step_id and b.step_order=s.step_order
          and b.status='ACTIVE_ENFORCEMENT' and j.status='ACTIVE_ENFORCEMENT'
      )
    );

  return jsonb_build_object(
    'valid',v_active>0 and v_active=v_contract_ok and v_active=v_binding_ok and v_active=v_judge_ok,
    'verdict',case when v_active>0 and v_active=v_contract_ok and v_active=v_binding_ok and v_active=v_judge_ok then 'PASS' else 'BLOCK' end,
    'operation_code',p_operation_code,
    'active_steps',v_active,
    'contract_exact_steps',v_contract_ok,
    'binding_exact_steps',v_binding_ok,
    'judge_exact_steps',v_judge_ok,
    'missing_or_ambiguous',v_missing
  );
end
$function$;
-- Live preimage MD5 8811f9620760110936fd41c7b620de59
CREATE OR REPLACE FUNCTION public.lf_creation_factory_trust_validation_v1(p_execution_id text, p_step_id text, p_evidence_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  e public.lf_operation_execution%rowtype;
  s public.lf_operation_steps%rowtype;
  c public.lf_operation_step_contracts%rowtype;
  b public.lf_operation_step_judge_bindings%rowtype;
  j public.lf_operation_judges%rowtype;
  v_parity jsonb;
  v_missing text[] := array[]::text[];
  v_key text;
  v_assertions jsonb := '[]'::jsonb;
  v_hard jsonb := '[]'::jsonb;
  v_prior_missing integer := 0;
  v_prior_bad integer := 0;
  v_pred_bad integer := 0;
  v_contract_sha text;
  v_prewrite public.lf_operation_execution_steps%rowtype;
  v_prewrite_binding public.lf_operation_step_judge_bindings%rowtype;
  v_write public.lf_operation_execution_steps%rowtype;
  v_write_binding public.lf_operation_step_judge_bindings%rowtype;
  v_write_plan jsonb;
  v_written jsonb;
  v_readback jsonb;
  v_expected_plan_hash text;
  v_bad_count integer := 0;
  v_expertise jsonb := '{}'::jsonb;
begin
  if nullif(btrim(coalesce(p_execution_id,'')),'') is null
     or nullif(btrim(coalesce(p_step_id,'')),'') is null
     or p_evidence_payload is null
     or jsonb_typeof(p_evidence_payload)<>'object' then
    return jsonb_build_object('valid',false,'code','CREATION_FACTORY_TRUST_INPUT_INVALID',
      'server_assertions','[]'::jsonb,'server_hard_fails',jsonb_build_array('server_validation_failed'));
  end if;

  select * into e from public.lf_operation_execution where execution_id=p_execution_id;
  if not found
     or e.operation_code not in ('CREACION_CARD_LF','CREACION_SKILL_LF')
     or e.status<>'IN_PROGRESS'
     or (e.operation_code='CREACION_CARD_LF' and e.target_type<>'CARD')
     or (e.operation_code='CREACION_SKILL_LF' and e.target_type<>'SKILL') then
    return jsonb_build_object('valid',false,'code','CREATION_FACTORY_EXECUTION_BINDING_INVALID',
      'server_assertions','[]'::jsonb,'server_hard_fails',jsonb_build_array('server_validation_failed'));
  end if;

  v_parity:=public.lf_creation_factory_parity_guard_v1(e.operation_code);
  if coalesce((v_parity->>'valid')::boolean,false) is not true then
    return jsonb_build_object('valid',false,'code','CREATION_FACTORY_PARITY_NOT_CLEAN',
      'details',v_parity,'server_assertions','[]'::jsonb,
      'server_hard_fails',jsonb_build_array('factory_parity_failed'));
  end if;

  select * into s from public.lf_operation_steps
  where operation_code=e.operation_code and step_id=p_step_id and active is true;
  if not found or p_step_id='init_execution' then
    return jsonb_build_object('valid',false,'code','CREATION_FACTORY_STEP_INVALID',
      'server_assertions','[]'::jsonb,'server_hard_fails',jsonb_build_array('server_validation_failed'));
  end if;

  select * into c from public.lf_operation_step_contracts
  where operation_code=e.operation_code and step_id=p_step_id
    and step_order=s.step_order and status='ACTIVE';
  select * into b from public.lf_operation_step_judge_bindings
  where operation_code=e.operation_code and step_id=p_step_id
    and step_order=s.step_order and status='ACTIVE_ENFORCEMENT';
  select * into j from public.lf_operation_judges
  where operation_code=e.operation_code and judge_code=b.judge_code
    and status='ACTIVE_ENFORCEMENT';

  if c.step_id is null or b.step_id is null or j.judge_code is null then
    return jsonb_build_object('valid',false,'code','CREATION_FACTORY_AUTHORITY_CHAIN_INCOMPLETE',
      'server_assertions','[]'::jsonb,'server_hard_fails',jsonb_build_array('server_validation_failed'));
  end if;

  for v_key in select jsonb_array_elements_text(b.required_evidence_keys) loop
    if not (p_evidence_payload ? v_key)
       or p_evidence_payload->v_key is null
       or p_evidence_payload->v_key='null'::jsonb
       or (jsonb_typeof(p_evidence_payload->v_key)='string' and btrim(p_evidence_payload->>v_key)='') then
      v_missing:=array_append(v_missing,v_key);
    end if;
  end loop;
  if cardinality(v_missing)>0 then
    v_hard:=v_hard||jsonb_build_array('required_evidence_missing');
  end if;

  if jsonb_typeof(p_evidence_payload->'blocking_codes')<>'array'
     or jsonb_array_length(coalesce(p_evidence_payload->'blocking_codes','["__invalid__"]'::jsonb))<>0 then
    v_hard:=v_hard||jsonb_build_array('blocking_codes_not_clean');
  end if;

  if e.operation_code='CREACION_CARD_LF' and p_step_id='pre_write_execution_binding_gate' then
    if coalesce((p_evidence_payload->>'execution_bound_to_target_before_change')::boolean,false) is not true
       or coalesce(p_evidence_payload->>'proposed_card_sha256','') !~ '^[0-9a-f]{64}$'
       or jsonb_typeof(p_evidence_payload->'expertise_quality_gate')<>'object'
       or coalesce(p_evidence_payload->'expertise_quality_gate'->>'subject_revision_sha256','')
            <> coalesce(p_evidence_payload->>'proposed_card_sha256','') then
      v_hard:=v_hard||jsonb_build_array('card_prewrite_top_tier_binding_invalid');
    else
      v_expertise:=public.lf_validate_card_expertise_gate_v1(
        p_execution_id,
        'expertise_quality_gate',
        p_evidence_payload->'expertise_quality_gate'
      );
      if coalesce((v_expertise->>'valid')::boolean,false) is not true then
        v_hard:=v_hard||jsonb_build_array('card_expertise_top_tier_not_proven:'||coalesce(v_expertise->>'code','UNKNOWN'));
      end if;
    end if;
  end if;

  if e.operation_code='CREACION_SKILL_LF' and p_step_id='pre_write_execution_binding_gate' then
    if coalesce((p_evidence_payload->>'execution_binding_verified')::boolean,false) is not true
       or jsonb_typeof(p_evidence_payload->'write_plan')<>'array'
       or jsonb_array_length(p_evidence_payload->'write_plan')=0
       or coalesce(p_evidence_payload->>'write_plan_hash','') !~ '^[0-9a-f]{64}$' then
      v_hard:=v_hard||jsonb_build_array('skill_prewrite_plan_invalid');
    else
      v_write_plan:=p_evidence_payload->'write_plan';
      v_expected_plan_hash:=encode(
        extensions.digest(convert_to(v_write_plan::text,'UTF8'),'sha256'),'hex'
      );
      if p_evidence_payload->>'write_plan_hash' is distinct from v_expected_plan_hash then
        v_hard:=v_hard||jsonb_build_array('skill_prewrite_plan_hash_mismatch');
      end if;

      select count(*) into v_bad_count
      from jsonb_array_elements(v_write_plan) x
      where jsonb_typeof(x)<>'object'
         or nullif(btrim(coalesce(x->>'path','')),'') is null
         or coalesce(x->>'sha256','') !~ '^[0-9a-f]{64}$';
      if v_bad_count<>0 then
        v_hard:=v_hard||jsonb_build_array('skill_prewrite_plan_item_invalid');
      end if;

      select count(*) into v_bad_count
      from (
        select x->>'path' as path,count(*) n
        from jsonb_array_elements(v_write_plan) x
        group by x->>'path'
        having count(*)<>1
      ) d;
      if v_bad_count<>0 then
        v_hard:=v_hard||jsonb_build_array('skill_prewrite_plan_duplicate_path');
      end if;
    end if;
  end if;

  if p_step_id in ('github_write','github_readback') then
    select * into v_prewrite_binding
    from public.lf_operation_step_judge_bindings
    where operation_code=e.operation_code and step_id='pre_write_execution_binding_gate'
      and status='ACTIVE_ENFORCEMENT';
    select * into v_prewrite
    from public.lf_operation_execution_steps
    where execution_id=p_execution_id and step_id='pre_write_execution_binding_gate';

    if v_prewrite.step_id is null
       or v_prewrite_binding.clean_result_value is null
       or v_prewrite.status<>v_prewrite_binding.clean_result_value then
      v_hard:=v_hard||jsonb_build_array('write_chain_predecessor_not_clean');
    end if;

    if e.operation_code='CREACION_CARD_LF' and p_step_id='github_write'
       and coalesce(p_evidence_payload->>'file_commit_sha','') !~ '^[0-9a-f]{40}$' then
      v_hard:=v_hard||jsonb_build_array('card_file_commit_sha_invalid');
    elsif e.operation_code='CREACION_CARD_LF' and p_step_id='github_readback'
       and coalesce(p_evidence_payload->>'file_readback_sha','') !~ '^[0-9a-f]{40}$' then
      v_hard:=v_hard||jsonb_build_array('card_file_readback_sha_invalid');
    elsif e.operation_code='CREACION_SKILL_LF' and p_step_id='github_write' then
      v_write_plan:=v_prewrite.evidence_payload->'write_plan';
      v_expected_plan_hash:=v_prewrite.evidence_payload->>'write_plan_hash';
      v_written:=p_evidence_payload->'written_files';

      if jsonb_typeof(v_write_plan)<>'array'
         or jsonb_array_length(v_write_plan)=0
         or coalesce(v_expected_plan_hash,'') !~ '^[0-9a-f]{64}$'
         or p_evidence_payload->>'write_plan_hash' is distinct from v_expected_plan_hash
         or p_evidence_payload->>'repo' is distinct from e.target_repo
         or nullif(btrim(coalesce(p_evidence_payload->>'branch','')),'') is null
         or coalesce(p_evidence_payload->>'commit_sha','') !~ '^[0-9a-f]{40}$'
         or jsonb_typeof(v_written)<>'array'
         or jsonb_array_length(v_written)<>jsonb_array_length(v_write_plan)
         or coalesce((p_evidence_payload->>'partial_write_detected')::boolean,true) is not false then
        v_hard:=v_hard||jsonb_build_array('skill_github_write_evidence_invalid');
      else
        select count(*) into v_bad_count
        from jsonb_array_elements(v_written) wf
        where jsonb_typeof(wf)<>'object'
           or nullif(btrim(coalesce(wf->>'path','')),'') is null
           or coalesce(wf->>'file_sha','') !~ '^[0-9a-f]{40}$'
           or not exists (
             select 1 from jsonb_array_elements(v_write_plan) wp
             where wp->>'path'=wf->>'path'
               and (
                 not (wf ? 'content_sha256')
                 or wf->>'content_sha256'=wp->>'sha256'
               )
           );
        if v_bad_count<>0 then
          v_hard:=v_hard||jsonb_build_array('skill_written_file_not_bound_to_plan');
        end if;

        select count(*) into v_bad_count
        from jsonb_array_elements(v_write_plan) wp
        where not exists (
          select 1 from jsonb_array_elements(v_written) wf
          where wf->>'path'=wp->>'path'
        );
        if v_bad_count<>0 then
          v_hard:=v_hard||jsonb_build_array('skill_write_plan_not_fully_materialized');
        end if;
      end if;

    elsif e.operation_code='CREACION_SKILL_LF' and p_step_id='github_readback' then
      select * into v_write_binding
      from public.lf_operation_step_judge_bindings
      where operation_code=e.operation_code and step_id='github_write'
        and status='ACTIVE_ENFORCEMENT';
      select * into v_write
      from public.lf_operation_execution_steps
      where execution_id=p_execution_id and step_id='github_write';

      v_written:=v_write.evidence_payload->'written_files';
      v_readback:=p_evidence_payload->'readback_files';

      if v_write.step_id is null
         or v_write_binding.clean_result_value is null
         or v_write.status<>v_write_binding.clean_result_value
         or p_evidence_payload->>'repo' is distinct from v_write.evidence_payload->>'repo'
         or p_evidence_payload->>'branch' is distinct from v_write.evidence_payload->>'branch'
         or p_evidence_payload->>'commit_sha' is distinct from v_write.evidence_payload->>'commit_sha'
         or p_evidence_payload->>'write_plan_hash' is distinct from v_write.evidence_payload->>'write_plan_hash'
         or p_evidence_payload->>'sha_match_status'<>'PASS'
         or jsonb_typeof(v_readback)<>'array'
         or jsonb_typeof(v_written)<>'array'
         or jsonb_array_length(v_readback)<>jsonb_array_length(v_written)
         or coalesce((p_evidence_payload->>'files_count')::integer,-1)<>jsonb_array_length(v_written) then
        v_hard:=v_hard||jsonb_build_array('skill_github_readback_evidence_invalid');
      else
        select count(*) into v_bad_count
        from jsonb_array_elements(v_readback) rb
        where jsonb_typeof(rb)<>'object'
           or nullif(btrim(coalesce(rb->>'path','')),'') is null
           or coalesce(rb->>'file_sha','') !~ '^[0-9a-f]{40}$'
           or not exists (
             select 1 from jsonb_array_elements(v_written) wf
             where wf->>'path'=rb->>'path'
               and wf->>'file_sha'=rb->>'file_sha'
               and (
                 not (wf ? 'content_sha256')
                 or not (rb ? 'content_sha256')
                 or wf->>'content_sha256'=rb->>'content_sha256'
               )
           );
        if v_bad_count<>0 then
          v_hard:=v_hard||jsonb_build_array('skill_readback_not_exact_write');
        end if;
      end if;
    end if;
  end if;

  if p_step_id in ('card_examples_depth_judge','contract_judge','close') then
    select count(*) into v_prior_missing
    from public.lf_operation_steps ps
    where ps.operation_code=e.operation_code and ps.required is true and ps.active is true
      and coalesce(ps.execution_order,ps.step_order)<coalesce(s.execution_order,s.step_order)
      and not exists (
        select 1 from public.lf_operation_execution_steps pe
        where pe.execution_id=p_execution_id and pe.step_id=ps.step_id and pe.step_order=ps.step_order
      );

    select count(*) into v_prior_bad
    from public.lf_operation_steps ps
    left join public.lf_operation_step_judge_bindings pb
      on pb.operation_code=ps.operation_code and pb.step_id=ps.step_id and pb.step_order=ps.step_order
      and pb.status='ACTIVE_ENFORCEMENT'
    join public.lf_operation_execution_steps pe
      on pe.execution_id=p_execution_id and pe.step_id=ps.step_id and pe.step_order=ps.step_order
    where ps.operation_code=e.operation_code and ps.required is true and ps.active is true
      and coalesce(ps.execution_order,ps.step_order)<coalesce(s.execution_order,s.step_order)
      and (pb.clean_result_value is null or pe.status<>pb.clean_result_value);

    if v_prior_missing>0 or v_prior_bad>0 then
      v_hard:=v_hard||jsonb_build_array('required_predecessor_not_clean');
    end if;
  end if;

  if p_step_id='card_examples_depth_judge'
     and coalesce((p_evidence_payload->>'card_examples_depth_judge_pass')::boolean,false) is not true then
    v_hard:=v_hard||jsonb_build_array('card_examples_depth_not_proven');
  end if;

  if p_step_id='contract_judge' then
    select contract_sha into v_contract_sha
    from public.lf_operation_contracts
    where operation_code=e.operation_code
      and contract_code=case when e.operation_code='CREACION_CARD_LF' then 'CONTRATO_CARD_LF' else 'CONTRATO_SKILL_LF' end
    limit 1;

    if (e.manifest->>'automatic_impact') is distinct from 'BLOQUEADO'
       or coalesce((e.manifest->>'runtime_enabled')::boolean,true) is not false
       or coalesce((e.manifest->>'production_impact')::boolean,true) is not false
       or p_evidence_payload->>'source_sha' is distinct from s.source_sha
       or p_evidence_payload->>'contract_sha' is distinct from v_contract_sha
       or p_evidence_payload->>'judge_sha' is distinct from j.judge_sha
       or (e.operation_code='CREACION_CARD_LF'
           and coalesce((p_evidence_payload->>'judge_pass_and_scope_confirmed')::boolean,false) is not true)
       or (e.operation_code='CREACION_SKILL_LF'
           and coalesce((p_evidence_payload->>'contract_judged')::boolean,false) is not true) then
      v_hard:=v_hard||jsonb_build_array('contract_judge_server_binding_invalid');
    end if;
  end if;

  if p_step_id='close' then
    if (e.manifest->>'automatic_impact') is distinct from 'BLOQUEADO'
       or coalesce((e.manifest->>'runtime_enabled')::boolean,true) is not false
       or coalesce((e.manifest->>'production_impact')::boolean,true) is not false
       or coalesce((e.manifest->>'security_hold_active')::boolean,false) is true
       or (e.operation_code='CREACION_CARD_LF'
           and coalesce((p_evidence_payload->>'no_blocking_observations_and_scope_confirmed')::boolean,false) is not true)
       or (e.operation_code='CREACION_SKILL_LF'
           and coalesce((p_evidence_payload->>'close_verified')::boolean,false) is not true) then
      v_hard:=v_hard||jsonb_build_array('close_server_binding_invalid');
    end if;
  end if;

  if jsonb_array_length(v_hard)>0 then
    return jsonb_build_object(
      'valid',false,
      'code','CREATION_FACTORY_SERVER_VALIDATION_FAILED',
      'details',jsonb_build_object('step_id',p_step_id,'missing_keys',to_jsonb(v_missing),'hard_fails',v_hard),
      'server_assertions','[]'::jsonb,
      'server_hard_fails',jsonb_build_array('server_validation_failed')
    );
  end if;

  if jsonb_typeof(j.pass_if)='array' then
    v_assertions:=j.pass_if;
  elsif jsonb_typeof(j.pass_if)='object' and jsonb_typeof(j.pass_if->'pass_if')='array' then
    v_assertions:=j.pass_if->'pass_if';
  elsif jsonb_typeof(j.pass_if)='object' then
    select coalesce(jsonb_agg(key order by key),'[]'::jsonb)
    into v_assertions
    from jsonb_each(j.pass_if)
    where value='true'::jsonb;
  else
    return jsonb_build_object('valid',false,'code','CREATION_FACTORY_JUDGE_PASS_SHAPE_INVALID',
      'server_assertions','[]'::jsonb,'server_hard_fails',jsonb_build_array('server_validation_failed'));
  end if;

  if e.operation_code='CREACION_CARD_LF'
     and p_step_id='pre_write_execution_binding_gate'
     and coalesce((v_expertise->>'valid')::boolean,false) is true then
    v_assertions:=v_assertions||coalesce(v_expertise->'server_assertions','[]'::jsonb);
  end if;

  return jsonb_build_object(
    'valid',true,
    'code','CREATION_FACTORY_SERVER_VALIDATED',
    'details',jsonb_build_object(
      'step_id',p_step_id,
      'execution_id',p_execution_id,
      'expertise_validation',case when v_expertise='{}'::jsonb then null else v_expertise end
    ),
    'server_assertions',v_assertions,
    'server_hard_fails','[]'::jsonb
  );
end
$function$;
-- Live preimage MD5 9315043808128c27b2ab5bb613311f36
CREATE OR REPLACE FUNCTION public.lf_prod_enforcement_execution_gate_v01()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  v_registry_exists boolean;
  v_is_final boolean;
  v_proof jsonb;
  v_required text[] := array[
    'operation_code',
    'execution_id',
    'target_asset',
    'phase',
    'step_id',
    'input_refs',
    'output_refs',
    'evidence_refs',
    'source_sha_or_row_id',
    'contract_sha',
    'judge_sha',
    'assertions_checked',
    'hard_fails_checked',
    'scope_validates',
    'scope_does_not_validate',
    'state_ceiling',
    'next_allowed_operation',
    'next_blocked_operation',
    'result',
    'readback_refs_if_apply'
  ];
  v_key text;
  v_missing text[] := array[]::text[];
begin
  select exists (
    select 1
    from public.lf_operation_registry r
    where r.operation_code = new.operation_code
  ) into v_registry_exists;

  if not v_registry_exists then
    raise exception 'LF_PROD_ENFORCEMENT_BLOCK: operation_code % not found in registry', new.operation_code
      using errcode = 'P0001';
  end if;

  if upper(coalesce(new.status, '')) in ('PASS','OK','DONE','VALIDATED','CLOSED') then
    raise exception 'LF_PROD_ENFORCEMENT_BLOCK: symbolic execution status % is not allowed', new.status
      using errcode = 'P0001';
  end if;

  v_is_final :=
       upper(coalesce(new.status, '')) like '%CONTROLLED_IMPACT_EXECUTED%'
    or upper(coalesce(new.status, '')) like '%READBACK_PASS%'
    or upper(coalesce(new.status, '')) like '%QA_PASS%'
    or upper(coalesce(new.status, '')) like '%VERIFIED%'
    or upper(coalesce(new.status, '')) like '%CLOSED_WITH_VERIFIED_EVIDENCE%'
    or upper(coalesce(new.status, '')) like '%ERROR_CLOSED%'
    or upper(coalesce(new.status, '')) like '%PRODUCCION_GENERAL%'
    or upper(coalesce(new.status, '')) like '%NO_READ_ONLY%'
    or upper(coalesce(new.status, '')) like '%NON_READ_ONLY%';

  if v_is_final then
    if new.manifest is null or jsonb_typeof(new.manifest) <> 'object' then
      raise exception 'LF_PROD_ENFORCEMENT_BLOCK: final execution status requires manifest object'
        using errcode = 'P0001';
    end if;

    v_proof := new.manifest -> 'proof_object';

    if v_proof is null or jsonb_typeof(v_proof) <> 'object' then
      raise exception 'LF_PROD_ENFORCEMENT_BLOCK: final execution status requires manifest.proof_object object'
        using errcode = 'P0001';
    end if;

    foreach v_key in array v_required loop
      if not (v_proof ? v_key) then
        v_missing := array_append(v_missing, v_key);
      end if;
    end loop;

    if array_length(v_missing, 1) is not null then
      raise exception 'LF_PROD_ENFORCEMENT_BLOCK: proof_object missing required keys %', array_to_string(v_missing, ',')
        using errcode = 'P0001';
    end if;

    if jsonb_typeof(v_proof -> 'assertions_checked') <> 'array'
       or jsonb_array_length(v_proof -> 'assertions_checked') = 0 then
      raise exception 'LF_PROD_ENFORCEMENT_BLOCK: proof_object.assertions_checked must be non-empty array'
        using errcode = 'P0001';
    end if;

    if jsonb_typeof(v_proof -> 'hard_fails_checked') <> 'array'
       or jsonb_array_length(v_proof -> 'hard_fails_checked') = 0 then
      raise exception 'LF_PROD_ENFORCEMENT_BLOCK: proof_object.hard_fails_checked must be non-empty array'
        using errcode = 'P0001';
    end if;

    if jsonb_typeof(v_proof -> 'evidence_refs') <> 'array'
       or jsonb_array_length(v_proof -> 'evidence_refs') = 0 then
      raise exception 'LF_PROD_ENFORCEMENT_BLOCK: proof_object.evidence_refs must be non-empty array'
        using errcode = 'P0001';
    end if;

    if jsonb_typeof(v_proof -> 'readback_refs_if_apply') <> 'array'
       or jsonb_array_length(v_proof -> 'readback_refs_if_apply') = 0 then
      raise exception 'LF_PROD_ENFORCEMENT_BLOCK: final execution status requires readback_refs_if_apply non-empty array'
        using errcode = 'P0001';
    end if;

    if not exists (
      select 1
      from public.lf_operation_execution_steps st
      where st.execution_id = new.execution_id
    ) then
      raise exception 'LF_PROD_ENFORCEMENT_BLOCK: final execution status requires at least one execution step'
        using errcode = 'P0001';
    end if;
  end if;

  return new;
end;
$function$;
-- Live preimage MD5 1bc1c36944443a119b8ecb1c49a4b945
CREATE OR REPLACE FUNCTION public.lf_prod_enforcement_step_gate_v01()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  v_operation_code text;
  v_manifest jsonb;
  v_canonical_exists boolean;
  v_max_step integer;
  v_missing_required integer;
  v_restricted_steps integer;
  v_binding public.lf_operation_step_judge_bindings%rowtype;
  v_has_binding boolean := false;
  v_judge_result_values jsonb;
  v_pass_if jsonb;
  v_fail_if jsonb;
  v_result_values_norm jsonb := '[]'::jsonb;
  v_pass_if_norm jsonb := '[]'::jsonb;
  v_fail_if_norm jsonb := '[]'::jsonb;
  v_required_key text;
  v_missing_keys text[] := array[]::text[];
  v_assertions jsonb;
  v_hard_fails jsonb;
  v_blocking_findings jsonb;
  v_return_reasons jsonb;
  v_pass_item text;
  v_fail_item text;
  v_missing_pass_items text[] := array[]::text[];
  v_triggered_fail_items text[] := array[]::text[];
  v_derived_result text;
begin
  select e.operation_code, e.manifest into v_operation_code, v_manifest
  from public.lf_operation_execution e where e.execution_id = new.execution_id;
  if v_operation_code is null then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: execution_id % does not exist for step gate', new.execution_id using errcode = 'P0001'; end if;
  select max(s.step_order) into v_max_step from public.lf_operation_steps s where s.operation_code = v_operation_code and s.active is true;
  if v_max_step is null then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: operation_code % has no active canonical steps', v_operation_code using errcode = 'P0001'; end if;
  if new.step_order > v_max_step then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: step_order % exceeds canonical max % for operation %', new.step_order, v_max_step, v_operation_code using errcode = 'P0001'; end if;
  select exists (select 1 from public.lf_operation_steps s where s.operation_code=v_operation_code and s.step_order=new.step_order and s.step_id=new.step_id and s.active is true) into v_canonical_exists;
  if not v_canonical_exists then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: non-canonical step %.% for operation %', new.step_order,new.step_id,v_operation_code using errcode='P0001'; end if;
  if upper(coalesce(new.status,'')) in ('PASS','OK','DONE','VALIDATED','PASS_WITH_RESTRICTIONS') then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: symbolic step status % is not allowed',new.status using errcode='P0001'; end if;
  select * into v_binding from public.lf_operation_step_judge_bindings b where b.operation_code=v_operation_code and b.step_order=new.step_order and b.step_id=new.step_id and b.status='ACTIVE_ENFORCEMENT';
  v_has_binding := found;
  if v_has_binding then
    select j.result_values,j.pass_if,j.fail_if into v_judge_result_values,v_pass_if,v_fail_if from public.lf_operation_judges j where j.operation_code=v_binding.operation_code and j.judge_code=v_binding.judge_code and j.status='ACTIVE_ENFORCEMENT';
    if v_judge_result_values is null then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: active judge % missing for operation %',v_binding.judge_code,v_operation_code using errcode='P0001'; end if;
    if jsonb_typeof(v_judge_result_values)='array' then v_result_values_norm:=v_judge_result_values;
    elsif jsonb_typeof(v_judge_result_values)='object' then select coalesce(jsonb_agg(value order by key),'[]'::jsonb) into v_result_values_norm from jsonb_each_text(v_judge_result_values) where value is not null and btrim(value)<>'';
    else raise exception 'LF_PROD_ENFORCEMENT_BLOCK: unsupported result_values JSONB shape % for judge %',jsonb_typeof(v_judge_result_values),v_binding.judge_code using errcode='P0001'; end if;
    if jsonb_typeof(v_pass_if)='array' then v_pass_if_norm:=v_pass_if;
    elsif jsonb_typeof(v_pass_if)='object' and jsonb_typeof(v_pass_if->'pass_if')='array' then v_pass_if_norm:=v_pass_if->'pass_if';
    elsif jsonb_typeof(v_pass_if)='object' then select coalesce(jsonb_agg(key order by key),'[]'::jsonb) into v_pass_if_norm from jsonb_each(v_pass_if) where value='true'::jsonb;
    else raise exception 'LF_PROD_ENFORCEMENT_BLOCK: unsupported pass_if JSONB shape % for judge %',jsonb_typeof(v_pass_if),v_binding.judge_code using errcode='P0001'; end if;
    if jsonb_typeof(v_fail_if)='array' then v_fail_if_norm:=v_fail_if;
    elsif jsonb_typeof(v_fail_if)='object' and jsonb_typeof(v_fail_if->'fail_if')='array' then v_fail_if_norm:=v_fail_if->'fail_if';
    elsif jsonb_typeof(v_fail_if)='object' then select coalesce(jsonb_agg(key order by key),'[]'::jsonb) into v_fail_if_norm from jsonb_each(v_fail_if) where value='true'::jsonb;
    else raise exception 'LF_PROD_ENFORCEMENT_BLOCK: unsupported fail_if JSONB shape % for judge %',jsonb_typeof(v_fail_if),v_binding.judge_code using errcode='P0001'; end if;
    if not exists (select 1 from jsonb_array_elements_text(v_result_values_norm) rv where rv=new.status) then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: step status % is not in judge result_values for %.%',new.status,v_operation_code,new.step_id using errcode='P0001'; end if;
    if new.evidence_payload is null or jsonb_typeof(new.evidence_payload)<>'object' then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: bound step requires evidence_payload object for judge-derived result' using errcode='P0001'; end if;
    for v_required_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop if not (new.evidence_payload ? v_required_key) then v_missing_keys:=array_append(v_missing_keys,v_required_key); end if; end loop;
    if array_length(v_missing_keys,1) is not null then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: evidence_payload missing required judge keys % for %.%',array_to_string(v_missing_keys,','),v_operation_code,new.step_id using errcode='P0001'; end if;
    v_assertions:=coalesce(new.evidence_payload->'assertions_checked','[]'::jsonb); v_hard_fails:=coalesce(new.evidence_payload->'hard_fails_checked','[]'::jsonb); v_blocking_findings:=coalesce(new.evidence_payload->'blocking_findings','[]'::jsonb); v_return_reasons:=coalesce(new.evidence_payload->'return_to_worker_reasons','[]'::jsonb);
    if jsonb_typeof(v_assertions)<>'array' or jsonb_typeof(v_hard_fails)<>'array' or jsonb_typeof(v_blocking_findings)<>'array' or jsonb_typeof(v_return_reasons)<>'array' then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: judge evidence arrays invalid' using errcode='P0001'; end if;
    if jsonb_array_length(v_return_reasons)>0 then v_derived_result:=v_binding.return_result_value;
    elsif jsonb_array_length(v_blocking_findings)>0 then v_derived_result:=v_binding.blocked_result_value;
    else
      for v_fail_item in select jsonb_array_elements_text(v_fail_if_norm) loop if exists(select 1 from jsonb_array_elements_text(v_hard_fails) hf where hf=v_fail_item) then v_triggered_fail_items:=array_append(v_triggered_fail_items,v_fail_item); end if; end loop;
      if array_length(v_triggered_fail_items,1) is not null then v_derived_result:=v_binding.blocked_result_value;
      else for v_pass_item in select jsonb_array_elements_text(v_pass_if_norm) loop if not exists(select 1 from jsonb_array_elements_text(v_assertions) pa where pa=v_pass_item) then v_missing_pass_items:=array_append(v_missing_pass_items,v_pass_item); end if; end loop;
        if array_length(v_missing_pass_items,1) is not null then v_derived_result:=v_binding.return_result_value; else v_derived_result:=v_binding.clean_result_value; end if;
      end if;
    end if;
    if new.status<>v_derived_result then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: manual status % does not match judge-derived result % for %.%',new.status,v_derived_result,v_operation_code,new.step_id using errcode='P0001'; end if;
    new.evidence_payload:=new.evidence_payload||jsonb_build_object('derived_result',v_derived_result,'derived_by_judge',v_binding.judge_code,'manual_status_accepted_only_if_matches_derived',true,'missing_pass_items',coalesce(to_jsonb(v_missing_pass_items),'[]'::jsonb),'triggered_fail_items',coalesce(to_jsonb(v_triggered_fail_items),'[]'::jsonb),'judge_jsonb_shape_compatibility','ARRAY_OR_OBJECT_V1');
  end if;
  if v_has_binding and new.step_id in ('contract_judge','close','report_output','audit_trail') and upper(coalesce(new.status,'')) in ('READBACK_PASS','CLOSED_WITH_VERIFIED_EVIDENCE','QA_PASS','VERIFIED') then
    if coalesce(v_manifest->>'mini_judge_verdict','')='PASS_WITH_RESTRICTIONS' then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: % cannot pass when manifest mini_judge_verdict=PASS_WITH_RESTRICTIONS',new.step_id using errcode='P0001'; end if;
    if coalesce((v_manifest->>'closure_allowed')::boolean,true) is false then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: % cannot pass when manifest closure_allowed=false',new.step_id using errcode='P0001'; end if;
    if coalesce((v_manifest->>'blocked_from_closure')::boolean,false) is true then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: % cannot pass when manifest blocked_from_closure=true',new.step_id using errcode='P0001'; end if;
    select count(*) into v_missing_required from public.lf_operation_steps s left join public.lf_operation_execution_steps es on es.execution_id=new.execution_id and es.step_order=s.step_order and es.step_id=s.step_id where s.operation_code=v_operation_code and s.active is true and s.required is true and s.step_order<new.step_order and (es.execution_id is null or coalesce(es.status,'MISSING')='MISSING');
    if v_missing_required>0 then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: % cannot pass with % prior required steps missing',new.step_id,v_missing_required using errcode='P0001'; end if;
    select count(*) into v_restricted_steps from public.lf_operation_execution_steps es where es.execution_id=new.execution_id and es.step_order<new.step_order and upper(coalesce(es.status,'')) like '%PASS_WITH_RESTRICTIONS%';
    if v_restricted_steps>0 then raise exception 'LF_PROD_ENFORCEMENT_BLOCK: % cannot pass with % prior PASS_WITH_RESTRICTIONS steps',new.step_id,v_restricted_steps using errcode='P0001'; end if;
  end if;
  return new;
end;
$function$;
-- Live preimage MD5 4f58b97e78b37441bb9ab4dd6c1ae84c
CREATE OR REPLACE FUNCTION public.lf_record_creacion_skill_step_v1(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
begin
  if not exists (
    select 1 from public.lf_operation_execution
    where execution_id=p_execution_id and operation_code='CREACION_SKILL_LF' and target_type='SKILL'
  ) then
    return jsonb_build_object('outcome','BLOCKED','code','SKILL_CREATION_EXECUTION_IDENTITY_INVALID','durable',false);
  end if;
  return public.lf_record_creation_factory_step_v1(
    p_execution_id,p_step_id,p_evidence_ref,p_evidence_payload,p_actor_execution_id
  );
end
$function$;
-- Live preimage MD5 894db4ffde39362de941bb3eca102718
CREATE OR REPLACE FUNCTION public.lf_record_creation_factory_step_v1(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  e public.lf_operation_execution%rowtype;
  v_trust jsonb;
  v_result jsonb;
  v_required_not_clean integer;
begin
  select * into e from public.lf_operation_execution where execution_id=p_execution_id;
  if not found or e.operation_code not in ('CREACION_CARD_LF','CREACION_SKILL_LF') then
    return jsonb_build_object('outcome','BLOCKED','code','CREATION_FACTORY_EXECUTION_IDENTITY_INVALID','durable',false);
  end if;

  v_trust:=public.lf_creation_factory_trust_validation_v1(p_execution_id,p_step_id,p_evidence_payload);

  v_result:=public.lf_record_operation_step_core_v1(
    p_execution_id,p_step_id,p_evidence_ref,p_evidence_payload,p_actor_execution_id,
    e.operation_code,e.target_type,
    'ACTIVE','ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT',
    v_trust,false,'lf_record_creation_factory_step_v1'
  );

  if v_result->>'outcome'='STEP_RECORDED' and p_step_id='close' then
    select count(*) into v_required_not_clean
    from public.lf_operation_steps s
    left join public.lf_operation_execution_steps es
      on es.execution_id=p_execution_id and es.step_id=s.step_id and es.step_order=s.step_order
    left join public.lf_operation_step_judge_bindings b
      on b.operation_code=s.operation_code and b.step_id=s.step_id and b.step_order=s.step_order
      and b.status='ACTIVE_ENFORCEMENT'
    where s.operation_code=e.operation_code and s.required is true and s.active is true
      and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);

    if v_required_not_clean>0 then
      raise exception 'CREATION_FACTORY_COMPLETION_NOT_CLEAN execution=% required_not_clean=%',
        p_execution_id,v_required_not_clean;
    end if;

    update public.lf_operation_execution
    set status='CONTROLLED_READ_ONLY_PASS',
        completed_at=coalesce(completed_at,now()),
        manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object(
          'operation_closed',true,
          'closure_allowed',true,
          'blocked_from_closure',false,
          'next_gate','report_output_optional'
        ),
        updated_by_execution_id=p_actor_execution_id,
        updated_at=now()
    where execution_id=p_execution_id and status='IN_PROGRESS';

    v_result:=v_result||jsonb_build_object('execution_status','CONTROLLED_READ_ONLY_PASS');
  end if;

  return v_result;
end
$function$;
-- Live preimage MD5 fe08a25c8e3c023d7181194d2dfdee0d
CREATE OR REPLACE FUNCTION public.lf_record_operation_step_core_v1(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text, p_expected_operation_code text, p_expected_target_type text, p_contract_status text, p_binding_status text, p_judge_status text, p_trust_validation jsonb, p_close_on_report_output boolean, p_recorder_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_execution public.lf_operation_execution%rowtype;
  v_registry public.lf_operation_registry%rowtype;
  v_step public.lf_operation_steps%rowtype;
  v_contract public.lf_operation_step_contracts%rowtype;
  v_binding public.lf_operation_step_judge_bindings%rowtype;
  v_judge public.lf_operation_judges%rowtype;
  v_existing public.lf_operation_execution_steps%rowtype;
  v_contract_count integer := 0;
  v_binding_count integer := 0;
  v_judge_count integer := 0;
  v_prior_missing integer := 0;
  v_prior_bad integer := 0;
  v_required_not_clean integer := 0;
  v_key text;
  v_missing_keys text[] := array[]::text[];
  v_blocking_codes jsonb := '[]'::jsonb;
  v_assertions jsonb := '[]'::jsonb;
  v_hard_fails jsonb := '[]'::jsonb;
  v_pass_if_norm jsonb := '[]'::jsonb;
  v_fail_if_norm jsonb := '[]'::jsonb;
  v_result_values_norm jsonb := '[]'::jsonb;
  v_missing_pass_items text[] := array[]::text[];
  v_triggered_fail_items text[] := array[]::text[];
  v_pass_item text;
  v_fail_item text;
  v_derived_result text;
  v_block_code text;
  v_block_details jsonb := '{}'::jsonb;
  v_payload jsonb;
  v_attempt_history jsonb := '[]'::jsonb;
  v_existing_retryable boolean := false;
  v_snapshot_steps jsonb;
  v_snapshot_applies boolean := false;
  v_snapshot_invalid boolean := false;
  v_route_guard jsonb;
begin
  if p_execution_id is null or btrim(p_execution_id)='' or p_step_id is null or btrim(p_step_id)='' or p_actor_execution_id is null or btrim(p_actor_execution_id)='' then
    return jsonb_build_object('outcome','BLOCKED','code','STEP_IDENTITY_OR_ACTOR_MISSING','durable',false);
  end if;
  if p_step_id='init_execution' then return jsonb_build_object('outcome','BLOCKED','code','INIT_STEP_IMMUTABLE','durable',false); end if;
  if p_evidence_payload is null or jsonb_typeof(p_evidence_payload)<>'object' then return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_PAYLOAD_INVALID','durable',false); end if;
  if p_trust_validation is null
     or jsonb_typeof(p_trust_validation) is distinct from 'object'
     or not (p_trust_validation ? 'valid')
     or jsonb_typeof(p_trust_validation->'valid') is distinct from 'boolean' then
    return jsonb_build_object('outcome','BLOCKED','code','TRUST_VALIDATION_INVALID','durable',false);
  end if;

  select * into v_execution from public.lf_operation_execution where execution_id=p_execution_id for update;
  if not found or v_execution.operation_code<>p_expected_operation_code or v_execution.target_type<>p_expected_target_type then
    return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_IDENTITY_INVALID','durable',false);
  end if;
  if v_execution.status<>'IN_PROGRESS' then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;

  if v_execution.operation_code='EJECUCION_ROUTER_LF' then
    p_trust_validation:=public.lf_router_execution_trust_validation_v1(
      p_execution_id,p_step_id,p_evidence_payload
    );
  end if;

  -- Frozen execution contract is authoritative when present. No silent fallback
  -- when a snapshot is malformed; legacy executions without a snapshot retain
  -- the original current-catalog behavior.
  v_snapshot_steps:=v_execution.manifest#>'{operation_policy_snapshots,PASS_POLICY,policy_payload,required_steps}';
  if v_snapshot_steps is not null then
    if jsonb_typeof(v_snapshot_steps)<>'array' or jsonb_array_length(v_snapshot_steps)=0 then
      return jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID','durable',false);
    end if;
    if exists (
      select 1 from jsonb_array_elements(v_snapshot_steps) a(value)
      where jsonb_typeof(a.value)<>'string' or nullif(btrim(a.value #>> '{}'),'') is null
    ) or (
      select count(*) from jsonb_array_elements_text(v_snapshot_steps)
    ) <> (
      select count(distinct value) from jsonb_array_elements_text(v_snapshot_steps) s(value)
    ) or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) s(value)
      where not exists (
        select 1 from public.lf_operation_steps os
        where os.operation_code=v_execution.operation_code and os.step_id=s.value
          and os.active and os.required
      )
    ) then
      return jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID','durable',false);
    end if;
    v_snapshot_applies:=true;
  end if;


  select * into v_registry from public.lf_operation_registry where operation_code=v_execution.operation_code;
  if not found or v_registry.applies_to_asset_type<>v_execution.target_type then return jsonb_build_object('outcome','BLOCKED','code','OPERATION_REGISTRY_TARGET_MISMATCH','durable',false); end if;

  select * into v_step from public.lf_operation_steps where operation_code=v_execution.operation_code and step_id=p_step_id and active is true;
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_NOT_ACTIVE','durable',false); end if;

  select count(*) into v_contract_count from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_contract_status;
  if v_contract_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_CONTRACT_NOT_EXACT','count',v_contract_count,'durable',false); end if;
  select * into v_contract from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_contract_status limit 1;

  select count(*) into v_binding_count from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_binding_status;
  if v_binding_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_BINDING_NOT_EXACT','count',v_binding_count,'durable',false); end if;
  select * into v_binding from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_binding_status limit 1;

  select count(*) into v_judge_count from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  if v_judge_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_NOT_EXACT','count',v_judge_count,'durable',false); end if;
  select * into v_judge from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;

  select * into v_existing from public.lf_operation_execution_steps where execution_id=p_execution_id and step_order=v_step.step_order;
  if found and v_existing.step_id<>p_step_id then return jsonb_build_object('outcome','BLOCKED','code','STEP_ORDER_ALREADY_BOUND_TO_OTHER_STEP','durable',true); end if;
  if found then
    if v_existing.status=v_binding.clean_result_value
       and v_existing.evidence_ref is not distinct from p_evidence_ref
       and (
         (v_existing.evidence_payload - array[
           'step_result','derived_result','derived_by_judge','mini_judge_code','mini_judge_result',
           'missing_pass_items','triggered_fail_items','attempt_history','recorded_by_rpc','core_recorder',
           'trust_validation','assertions_checked','hard_fails_checked','caller_assertions_ignored',
           'blocking_findings','blocking_codes','return_to_worker_reasons','canonical_route_guard_receipt'
         ]::text[])
         is not distinct from
         (p_evidence_payload - array['assertions_checked','hard_fails_checked','caller_assertions_ignored','blocking_codes','canonical_route_guard_receipt']::text[])
       )
       and coalesce(v_existing.evidence_payload->'blocking_codes','[]'::jsonb)
           is not distinct from coalesce(p_evidence_payload->'blocking_codes','[]'::jsonb)
       and (v_existing.evidence_payload->'trust_validation') is not distinct from p_trust_validation
       and (p_trust_validation->'valid') is not distinct from 'true'::jsonb then
      return jsonb_build_object('outcome','STEP_RECORDED','replay',true,'step_id',p_step_id,'status',v_existing.status,'execution_status',v_execution.status);
    end if;
    if v_existing.status in (v_binding.blocked_result_value,v_binding.return_result_value) then
      v_existing_retryable:=true;
      if jsonb_typeof(v_existing.evidence_payload->'attempt_history')='array' then v_attempt_history:=v_existing.evidence_payload->'attempt_history'; end if;
    else
      return jsonb_build_object('outcome','BLOCKED','code','STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE','status',v_existing.status,'durable',true);
    end if;
  end if;

  select count(*) into v_prior_missing
  from public.lf_operation_steps s
  where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    ))
    and coalesce(s.execution_order,s.step_order)<coalesce(v_step.execution_order,v_step.step_order)
    and not exists(select 1 from public.lf_operation_execution_steps es where es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id);

  select count(*) into v_prior_bad
  from public.lf_operation_steps s
  join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id
  left join public.lf_operation_step_judge_bindings pb on pb.operation_code=s.operation_code and pb.step_order=s.step_order and pb.step_id=s.step_id and pb.status=p_binding_status
  where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    ))
    and coalesce(s.execution_order,s.step_order)<coalesce(v_step.execution_order,v_step.step_order)
    and (pb.clean_result_value is null or es.status<>pb.clean_result_value);

  if v_prior_missing>0 or v_prior_bad>0 then
    v_block_code:='PRIOR_REQUIRED_STEP_NOT_CLEAN';
    v_block_details:=jsonb_build_object('prior_missing',v_prior_missing,'prior_bad',v_prior_bad);
  end if;

  if v_block_code is null and (p_trust_validation->'valid') is distinct from 'true'::jsonb then
    v_block_code:=coalesce(nullif(p_trust_validation->>'code',''),'TRUST_VALIDATION_FAILED');
    v_block_details:=coalesce(p_trust_validation->'details','{}'::jsonb);
  end if;

  if v_block_code is null then
    for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop
      if not (p_evidence_payload ? v_key) or p_evidence_payload->v_key is null or p_evidence_payload->v_key='null'::jsonb or (jsonb_typeof(p_evidence_payload->v_key)='string' and btrim(p_evidence_payload->>v_key)='') then
        v_missing_keys:=array_append(v_missing_keys,v_key);
      end if;
    end loop;
    if cardinality(v_missing_keys)>0 then
      v_block_code:='REQUIRED_EVIDENCE_MISSING';
      v_block_details:=jsonb_build_object('missing_keys',to_jsonb(v_missing_keys));
    end if;
  end if;

  if v_block_code is null
     and v_execution.operation_code='EJECUCION_ESTRATEGIA_LF'
     and p_step_id='pre_write_execution_binding_gate' then
    v_route_guard:=public.lf_strategy_canonical_route_guard_v1(
      p_execution_id,v_execution.operation_code,false
    );
    if coalesce((v_route_guard->>'valid')::boolean,false) is not true then
      v_block_code:=coalesce(nullif(v_route_guard->>'blocking_code',''),'CANONICAL_ROUTE_GUARD_FAILED');
      v_block_details:=jsonb_build_object(
        'route_guard',v_route_guard,
        'execution_id',p_execution_id,
        'step_id',p_step_id
      );
    end if;
  end if;

  if v_block_code is null and p_evidence_payload ? 'blocking_codes' then
    if jsonb_typeof(p_evidence_payload->'blocking_codes')<>'array' then v_block_code:='BLOCKING_CODES_INVALID';
    else v_blocking_codes:=p_evidence_payload->'blocking_codes'; if jsonb_array_length(v_blocking_codes)>0 then v_block_code:=coalesce(v_contract.blocking_code,'STEP_BLOCKED'); v_block_details:=jsonb_build_object('caller_blocking_codes',v_blocking_codes); end if; end if;
  end if;

  if jsonb_typeof(v_judge.result_values)='array' then v_result_values_norm:=v_judge.result_values;
  elsif jsonb_typeof(v_judge.result_values)='object' then select coalesce(jsonb_agg(value order by key),'[]'::jsonb) into v_result_values_norm from jsonb_each_text(v_judge.result_values) where value is not null and btrim(value)<>'';
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_RESULT_VALUES_SHAPE_INVALID','durable',false); end if;

  if jsonb_typeof(v_judge.pass_if)='array' then v_pass_if_norm:=v_judge.pass_if;
  elsif jsonb_typeof(v_judge.pass_if)='object' and jsonb_typeof(v_judge.pass_if->'pass_if')='array' then v_pass_if_norm:=v_judge.pass_if->'pass_if';
  elsif jsonb_typeof(v_judge.pass_if)='object' then select coalesce(jsonb_agg(key order by key),'[]'::jsonb) into v_pass_if_norm from jsonb_each(v_judge.pass_if) where value='true'::jsonb;
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_PASS_IF_SHAPE_INVALID','durable',false); end if;

  if jsonb_typeof(v_judge.fail_if)='array' then v_fail_if_norm:=v_judge.fail_if;
  elsif jsonb_typeof(v_judge.fail_if)='object' and jsonb_typeof(v_judge.fail_if->'fail_if')='array' then v_fail_if_norm:=v_judge.fail_if->'fail_if';
  elsif jsonb_typeof(v_judge.fail_if)='object' then select coalesce(jsonb_agg(key order by key),'[]'::jsonb) into v_fail_if_norm from jsonb_each(v_judge.fail_if) where value='true'::jsonb;
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_FAIL_IF_SHAPE_INVALID','durable',false); end if;

  if (p_trust_validation->'valid') is not distinct from 'true'::jsonb
     and not (p_trust_validation ? 'server_assertions') then
    return jsonb_build_object('outcome','BLOCKED','code','SERVER_ASSERTIONS_REQUIRED_FOR_VALID_TRUST','durable',false);
  end if;
  v_assertions:=coalesce(p_trust_validation->'server_assertions','[]'::jsonb);
  v_hard_fails:=coalesce(p_trust_validation->'server_hard_fails','[]'::jsonb);
  if jsonb_typeof(v_assertions)<>'array' or jsonb_typeof(v_hard_fails)<>'array' then
    if v_block_code is null then v_block_code:='JUDGE_EVIDENCE_ARRAYS_INVALID'; v_block_details:='{}'::jsonb; end if;
  end if;

  if v_block_code is null then
    for v_fail_item in select jsonb_array_elements_text(v_fail_if_norm) loop
      if exists(select 1 from jsonb_array_elements_text(v_hard_fails) hf where hf=v_fail_item) then v_triggered_fail_items:=array_append(v_triggered_fail_items,v_fail_item); end if;
    end loop;
    if cardinality(v_triggered_fail_items)>0 then
      v_block_code:='JUDGE_FAIL_CONDITION_TRIGGERED';
      v_block_details:=jsonb_build_object('triggered_fail_items',to_jsonb(v_triggered_fail_items));
    else
      for v_pass_item in select jsonb_array_elements_text(v_pass_if_norm) loop
        if not exists(select 1 from jsonb_array_elements_text(v_assertions) pa where pa=v_pass_item) then v_missing_pass_items:=array_append(v_missing_pass_items,v_pass_item); end if;
      end loop;
      if cardinality(v_missing_pass_items)>0 then v_derived_result:=v_binding.return_result_value; else v_derived_result:=v_binding.clean_result_value; end if;
    end if;
  end if;

  if v_block_code is not null then v_derived_result:=v_binding.blocked_result_value; end if;
  if not exists(select 1 from jsonb_array_elements_text(v_result_values_norm) rv where rv=v_derived_result) then return jsonb_build_object('outcome','BLOCKED','code','DERIVED_RESULT_NOT_ALLOWED_BY_JUDGE','derived_result',v_derived_result,'durable',false); end if;

  v_payload:=(p_evidence_payload - array['assertions_checked','hard_fails_checked','caller_assertions_ignored']::text[])
    || jsonb_build_object(
      'assertions_checked',v_assertions,
      'hard_fails_checked',v_hard_fails,
      'caller_assertions_ignored',true
    );
  if v_route_guard is not null then
    v_payload:=v_payload||jsonb_build_object('canonical_route_guard_receipt',v_route_guard);
  end if;
  for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop if not (v_payload ? v_key) then v_payload:=v_payload||jsonb_build_object(v_key,null); end if; end loop;

  if v_derived_result=v_binding.blocked_result_value then
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','BLOCKED','code',v_block_code,'evidence_ref',p_evidence_ref,'details',v_block_details));
    v_payload:=v_payload||jsonb_build_object('blocking_findings',jsonb_build_array(v_block_code),'blocking_codes',jsonb_build_array(v_block_code),'return_to_worker_reasons','[]'::jsonb);
  elsif v_derived_result=v_binding.return_result_value then
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','RETURN','code','JUDGE_PASS_CONDITIONS_INCOMPLETE','evidence_ref',p_evidence_ref,'details',jsonb_build_object('missing_pass_items',to_jsonb(v_missing_pass_items))));
    v_payload:=v_payload||jsonb_build_object('blocking_findings','[]'::jsonb,'blocking_codes','[]'::jsonb,'return_to_worker_reasons',to_jsonb(v_missing_pass_items));
  else
    v_payload:=v_payload||jsonb_build_object('blocking_findings','[]'::jsonb,'blocking_codes','[]'::jsonb,'return_to_worker_reasons','[]'::jsonb);
  end if;

  v_payload:=v_payload||jsonb_build_object('step_result',v_derived_result,'derived_result',v_derived_result,'derived_by_judge',v_binding.judge_code,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_derived_result,'missing_pass_items',to_jsonb(v_missing_pass_items),'triggered_fail_items',to_jsonb(v_triggered_fail_items),'attempt_history',v_attempt_history,'recorded_by_rpc',p_recorder_name,'core_recorder','lf_record_operation_step_core_v1','trust_validation',p_trust_validation);

  if v_existing_retryable then
    update public.lf_operation_execution_steps set status=v_derived_result,evidence_ref=p_evidence_ref,evidence_payload=v_payload,notes='Retry persisted transactionally by operation-neutral recorder core.' where execution_id=p_execution_id and step_order=v_step.step_order and step_id=p_step_id;
  else
    insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
    values(p_execution_id,v_step.step_order,p_step_id,v_derived_result,p_evidence_ref,v_payload,'Recorded transactionally by operation-neutral recorder core.',p_actor_execution_id);
  end if;

  if v_derived_result=v_binding.clean_result_value and p_close_on_report_output and p_step_id='report_output' then
    select count(*) into v_required_not_clean
    from public.lf_operation_steps s
    left join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id
    left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_order=s.step_order and b.step_id=s.step_id and b.status=p_binding_status
    where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    )) and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);
    if v_required_not_clean>0 then raise exception 'OPERATION_COMPLETION_NOT_CLEAN execution=% required_not_clean=%',p_execution_id,v_required_not_clean; end if;
    update public.lf_operation_execution set status='COMPLETED',completed_at=coalesce(completed_at,now()),manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('operation_closed',true,'next_gate',coalesce(p_evidence_payload->'next_gate',manifest->'next_gate')),updated_by_execution_id=p_actor_execution_id,updated_at=now() where execution_id=p_execution_id and status='IN_PROGRESS';
  end if;

  return jsonb_build_object('outcome',case when v_derived_result=v_binding.clean_result_value then 'STEP_RECORDED' when v_derived_result=v_binding.return_result_value then 'RETURN_TO_ROUTER' else 'BLOCKED' end,'replay',false,'execution_id',p_execution_id,'operation_code',v_execution.operation_code,'step_id',p_step_id,'step_order',v_step.step_order,'execution_order',v_step.execution_order,'status',v_derived_result,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_derived_result,'next_gate',v_contract.next_if_pass,'resumed_from_blocked',v_existing_retryable,'prior_attempt_count',jsonb_array_length(v_attempt_history),'code',v_block_code);
end;
$function$;
-- Live preimage MD5 f5a7a03a8362ea3ac05c7f52b8f21442
CREATE OR REPLACE FUNCTION public.lf_skill_creation_integral_acceptance_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; c public.lf_skill_catalog_v1%ROWTYPE; d public.lf_skill_selection_registry_v1%ROWTYPE;
 rb jsonb; cl jsonb; source_blob text; b text; businesses jsonb; proof jsonb:='[]'::jsonb; inv record; match_count int;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id AND operation_code='CREACION_SKILL_LF' AND target_type='SKILL';
 IF NOT FOUND OR e.target_path !~ '^skills/[a-z0-9][a-z0-9_-]*/?$' THEN RETURN jsonb_build_object('valid',false,'code','A10_CANONICAL_PACKAGE_REQUIRED'); END IF;
 SELECT s.evidence_payload INTO rb FROM public.lf_operation_execution_steps s JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=e.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value WHERE s.execution_id=p_execution_id AND s.step_id='github_readback';
 IF jsonb_typeof(rb->'readback_files') IS DISTINCT FROM 'array' OR rb->>'sha_match_status' IS DISTINCT FROM 'PASS' THEN RETURN jsonb_build_object('valid',false,'code','A10_PUBLISHED_READBACK_REQUIRED'); END IF;
 SELECT count(*),min(x->>'file_sha') INTO match_count,source_blob FROM jsonb_array_elements(rb->'readback_files') x WHERE x->>'path'=rtrim(e.target_path,'/')||'/SKILL.md';
 IF match_count<>1 OR coalesce(source_blob,'') !~ '^[0-9a-f]{40}$' THEN RETURN jsonb_build_object('valid',false,'code','A10_EXACT_SKILL_SOURCE_REQUIRED'); END IF;
 SELECT * INTO c FROM public.lf_skill_catalog_v1 WHERE skill_code=e.target_code AND status='READY';
 IF NOT FOUND OR c.handler_fn IS NULL OR to_regprocedure('public.'||c.handler_fn||'(jsonb)') IS NULL THEN RETURN jsonb_build_object('valid',false,'code','A10_READY_CATALOG_HANDLER_REQUIRED'); END IF;
 SELECT * INTO d FROM public.lf_skill_selection_registry_v1 WHERE skill_code=e.target_code AND descriptor_status='CURRENT' AND descriptor->>'schema_version'='LF_SKILL_SELECTION_DESCRIPTOR_V1' AND source_revision='gitblob:'||source_blob AND source_ref='github://' || e.target_repo || '/' || rtrim(e.target_path,'/') || '/SKILL.md';
 IF NOT FOUND THEN RETURN jsonb_build_object('valid',false,'code','A10_CURRENT_EXACT_DESCRIPTOR_REQUIRED'); END IF;
 SELECT s.evidence_payload INTO cl FROM public.lf_operation_execution_steps s JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=e.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value WHERE s.execution_id=p_execution_id AND s.step_id='classification';
 businesses:=cl->'authorized_businesses';
 IF businesses IS NULL OR businesses NOT IN ('["LF"]'::jsonb,'["SALY"]'::jsonb,'["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb) THEN RETURN jsonb_build_object('valid',false,'code','A05_BUSINESS_SCOPE_REQUIRED'); END IF;
 FOR b IN SELECT jsonb_array_elements_text(businesses) LOOP
  IF NOT EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 p JOIN public.lf_profile_selection_registry_v1 pr USING(profile_code) JOIN public.lf_profile_selector_policy_v1 pp USING(profile_code)
     WHERE p.skill_code=e.target_code AND p.enabled AND p.owner_decision_required=false AND p.required_operation=c.required_operation AND c.effect=ANY(p.allowed_effects) AND pr.descriptor_status='CURRENT' AND p.channels&&pp.channels
     AND ((p.applicability_contract->>'selection_business'=b AND NOT (p.applicability_contract?'selection_businesses')) OR (NOT(p.applicability_contract?'selection_business') AND p.applicability_contract->'selection_businesses' IN ('["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb)))
     AND (c.effect<>'WRITE_GOVERNED' OR EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a WHERE a.profile_code=p.profile_code AND a.operation_code=c.required_operation AND a.status='ACTIVE')))
  THEN RETURN jsonb_build_object('valid',false,'code','A05_ENABLED_AUTHORIZED_CONSUMER_REQUIRED','business',b); END IF;
  SELECT i.skill_run_id,i.parent_execution_id,i.profile_code,i.child_execution_id INTO inv
   FROM public.lf_skill_invocation_v1 i
   JOIN public.lf_operation_execution par ON par.execution_id=i.parent_execution_id AND par.operation_code='EJECUCION_PERFIL_LF' AND par.target_code=i.profile_code
   JOIN public.lf_skill_selector_policy_v1 p ON p.skill_code=i.skill_code AND p.profile_code=i.profile_code AND p.enabled AND p.owner_decision_required=false AND p.required_operation=c.required_operation AND c.effect=ANY(p.allowed_effects) AND par.manifest#>>'{router_profile_handoff,channel}'=ANY(p.channels)
   JOIN public.lf_profile_selection_registry_v1 pr ON pr.profile_code=i.profile_code AND pr.descriptor_status='CURRENT'
   JOIN public.lf_profile_selector_policy_v1 pp ON pp.profile_code=i.profile_code AND par.manifest#>>'{router_profile_handoff,channel}'=ANY(pp.channels)
   WHERE i.skill_code=e.target_code AND i.status='COMPLETED' AND i.created_at>=d.synced_at AND i.created_at>=e.created_at
     AND par.manifest#>>'{router_profile_handoff,business}'=b AND jsonb_typeof(i.output)='object' AND i.output<>'{}'::jsonb AND coalesce(i.output->>'status','') NOT IN ('BLOCKED','FAILED','RUNTIME_REQUIRED','HUMAN_DECISION_REQUIRED')
     AND i.evidence_ref='SKILLRUN:'||i.skill_run_id||':'||encode(extensions.digest(convert_to(i.output::text,'UTF8'),'sha256'),'hex')
     AND ((p.applicability_contract->>'selection_business'=b AND NOT(p.applicability_contract?'selection_businesses')) OR (NOT(p.applicability_contract?'selection_business') AND p.applicability_contract->'selection_businesses' IN ('["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb)))
     AND (
       (c.effect='READ_ONLY' AND i.child_execution_id IS NULL AND EXISTS(SELECT 1 FROM public.lf_profile_skill_selection_receipt_v1 sr WHERE sr.skill_run_id=i.skill_run_id AND sr.parent_execution_id=i.parent_execution_id AND sr.profile_code=i.profile_code AND sr.skill_code=i.skill_code AND sr.channel=par.manifest#>>'{router_profile_handoff,channel}' AND coalesce(sr.selection_evidence#>>'{selection_evidence,descriptor_revision}',sr.selection_evidence#>>'{selection_evidence,source_revision}')=d.source_revision AND sr.selection_sha256=encode(extensions.digest(convert_to(sr.selection_evidence::text,'UTF8'),'sha256'),'hex')))
       OR (c.effect='WRITE_GOVERNED' AND EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a WHERE a.profile_code=i.profile_code AND a.operation_code=c.required_operation AND a.status='ACTIVE')
         AND EXISTS(SELECT 1 FROM public.lf_operation_execution ch WHERE ch.execution_id=i.child_execution_id AND ch.operation_code=c.required_operation AND ch.created_by_execution_id=i.parent_execution_id AND ch.status='COMPLETED' AND ch.manifest#>>'{profile_handoff,skill_run_id}'=i.skill_run_id AND ch.manifest#>>'{profile_handoff,source_execution_id}'=i.parent_execution_id
           AND EXISTS(SELECT 1 FROM public.lf_operation_steps st WHERE st.operation_code=ch.operation_code AND st.active AND st.required)
           AND NOT EXISTS(SELECT 1 FROM public.lf_operation_steps st LEFT JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=st.operation_code AND j.step_id=st.step_id AND j.step_order=st.step_order AND j.status='ACTIVE_ENFORCEMENT' LEFT JOIN public.lf_operation_execution_steps es ON es.execution_id=ch.execution_id AND es.step_id=st.step_id AND es.step_order=st.step_order WHERE st.operation_code=ch.operation_code AND st.active AND st.required AND (j.clean_result_value IS NULL OR es.status IS DISTINCT FROM j.clean_result_value))))
     )
   ORDER BY i.created_at DESC,i.skill_run_id LIMIT 1;
   IF NOT FOUND THEN RETURN jsonb_build_object('valid',false,'code','A08_REAL_REVISION_BOUND_INVOCATION_REQUIRED','business',b);END IF;
   proof:=proof||jsonb_build_array(jsonb_build_object('business',b,'profile_code',inv.profile_code,'skill_run_id',inv.skill_run_id,'parent_execution_id',inv.parent_execution_id,'child_execution_id',inv.child_execution_id));
 END LOOP;
 RETURN jsonb_build_object('valid',true,'A05','PASS','A08','PASS','A10','PASS','source_revision',d.source_revision,'receipts',proof,'scope','THREE_POSITIVE_ACCEPTANCE_CRITERIA_ONLY');
END
$function$;
-- Live preimage MD5 f08a751cc6c06239695b7dd182fa5a16
CREATE OR REPLACE FUNCTION public.lf_skill_creation_integral_close_execution_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v jsonb;
BEGIN
 IF NEW.operation_code='CREACION_SKILL_LF' AND NEW.target_type='SKILL' AND (NEW.status IN ('COMPLETED','CONTROLLED_READ_ONLY_PASS') OR NEW.manifest->>'operation_closed'='true') AND (TG_OP='INSERT' OR OLD.status IS DISTINCT FROM NEW.status OR OLD.manifest->>'operation_closed' IS DISTINCT FROM NEW.manifest->>'operation_closed') THEN
  -- Exact administrative registration lane; not a created skill or closure of its package.
  IF NEW.target_code='SKILL_CREATOR_SC10_CONTRACT_REGISTRATION' AND NEW.target_path='gobernanza/contratos/contrato_skill_lf.yaml' AND NEW.manifest->>'governance_scope'='SKILL_CREATOR_SC10_CONTRACT_REGISTRATION' AND NEW.manifest->>'no_asset_creation'='true' AND NEW.manifest->>'activation_authorized'='false' AND EXISTS(SELECT 1 FROM public.lf_operation_execution tr WHERE tr.execution_id=NEW.manifest->>'governance_transport_execution_id' AND tr.operation_code='ACTUALIZACION_DB_LF' AND tr.status='IN_PROGRESS' AND tr.target_code~'^[0-9]{14}_lf_skill_create_governed_transport_and_integral_close_v1$' AND tr.manifest->>'producer'='lf-migration-merge-train') THEN RETURN NEW;END IF;
  v:=public.lf_skill_creation_integral_acceptance_v1(NEW.execution_id);
  IF v->>'valid' IS DISTINCT FROM 'true' OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps st JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=NEW.operation_code AND b.step_id=st.step_id AND b.step_order=st.step_order AND b.status='ACTIVE_ENFORCEMENT' AND st.status=b.clean_result_value WHERE st.execution_id=NEW.execution_id AND st.step_id='close' AND st.evidence_payload->>'integral_delivery_status'='INTEGRAL_DELIVERY_VERIFIED' AND st.evidence_payload->'pending_receipts'='[]'::jsonb AND st.evidence_payload#>>'{server_positive_acceptance,valid}'='true') THEN RAISE EXCEPTION 'SKILL_INTEGRAL_EXECUTION_CLOSE_BLOCKED:%',coalesce(v->>'code','CLEAN_CLOSE_RECEIPT_REQUIRED');END IF;
 END IF;
 RETURN NEW;
END $function$;
-- Live preimage MD5 f971dce47692f8b83279cffe8884023c
CREATE OR REPLACE FUNCTION public.lf_skill_creation_integral_close_step_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v jsonb; sc text; code text; bs jsonb; proof jsonb;
BEGIN
 IF NEW.step_id='generic_vs_specific' AND EXISTS(SELECT 1 FROM public.lf_operation_execution e JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=e.operation_code AND b.step_id=NEW.step_id AND b.step_order=NEW.step_order AND b.status='ACTIVE_ENFORCEMENT' WHERE e.execution_id=NEW.execution_id AND e.operation_code='CREACION_SKILL_LF' AND e.target_type='SKILL' AND NEW.status=b.clean_result_value) THEN
  SELECT e.target_code, s.evidence_payload->>'business_scope', s.evidence_payload->'authorized_businesses' INTO code,sc,bs
  FROM public.lf_operation_execution e
  JOIN public.lf_operation_execution_steps s ON s.execution_id=e.execution_id AND s.step_id='classification'
  JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=e.operation_code AND b.step_id=s.step_id AND b.step_order=s.step_order AND b.status='ACTIVE_ENFORCEMENT' AND s.status=b.clean_result_value
  WHERE e.execution_id=NEW.execution_id;
  proof:=NEW.evidence_payload->'naming_validated';
  IF code IS NULL OR btrim(code)='' OR jsonb_typeof(proof) IS DISTINCT FROM 'object' OR proof->>'skill_code' IS DISTINCT FROM code OR proof->>'business_scope' IS DISTINCT FROM sc OR proof->>'result' IS DISTINCT FROM 'PASS' OR
     NOT coalesce(CASE sc
       WHEN 'TRANSVERSAL' THEN bs IN ('["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb) AND left(upper(code),3)<>'LF_' AND left(upper(code),5)<>'SALY_'
       WHEN 'LF' THEN bs='["LF"]'::jsonb AND left(code,3)='LF_' AND length(code)>3
       WHEN 'SALY' THEN bs='["SALY"]'::jsonb AND left(code,5)='SALY_' AND length(code)>5
       ELSE false END,false) THEN
    RAISE EXCEPTION 'SKILL_CREATION_NAMING_SCOPE_BLOCKED';
  END IF;
  NEW.evidence_payload:=NEW.evidence_payload||jsonb_build_object('server_naming_validation',jsonb_build_object('skill_code',code,'business_scope',sc,'result','PASS'));
 END IF;
 IF NEW.step_id='close' AND EXISTS(SELECT 1 FROM public.lf_operation_execution e JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=e.operation_code AND b.step_id=NEW.step_id AND b.step_order=NEW.step_order AND b.status='ACTIVE_ENFORCEMENT' WHERE e.execution_id=NEW.execution_id AND e.operation_code='CREACION_SKILL_LF' AND NEW.status=b.clean_result_value) THEN
  v:=public.lf_skill_creation_integral_acceptance_v1(NEW.execution_id);
  IF v->>'valid' IS DISTINCT FROM 'true' OR NEW.evidence_payload->>'integral_delivery_status' IS DISTINCT FROM 'INTEGRAL_DELIVERY_VERIFIED' OR NEW.evidence_payload->'pending_receipts' IS DISTINCT FROM '[]'::jsonb THEN RAISE EXCEPTION 'SKILL_INTEGRAL_CLOSE_BLOCKED:%',coalesce(v->>'code','PENDING_RECEIPTS_OR_STATUS'); END IF;
  NEW.evidence_payload:=NEW.evidence_payload||jsonb_build_object('server_positive_acceptance',v);
 END IF;
 RETURN NEW;
END $function$;

-- Explicitly bounded test double for the Train caller: not production authentication.
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(p_id text) RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT CASE WHEN EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=p_id
  AND execution_id='EXEC-DB-TRAIN-PR999999-'||left(target_code,14)||'-R999999999'
  AND operation_code='ACTUALIZACION_DB_LF' AND target_type='MIGRATION'
  AND status='IN_PROGRESS' AND manifest->>'producer'='lf-migration-merge-train')
 THEN '{"code":"ROUTER_DOWNSTREAM_AUTHORITY_VALID"}'::jsonb ELSE '{"code":"FIXTURE_AUTHORITY_DENIED"}'::jsonb END
$$;
-- Real operation provenance and enforcement triggers from the live schema.
CREATE TRIGGER trg_lf_operation_step_contracts_provenance_guard_v1 BEFORE INSERT OR UPDATE OF operation_code,created_by_execution_id,updated_by_execution_id ON public.lf_operation_step_contracts FOR EACH ROW EXECUTE FUNCTION public.fn_lf_operation_provenance_guard_v1();
CREATE TRIGGER trg_lf_operation_judges_provenance_guard_v1 BEFORE INSERT OR UPDATE OF operation_code,created_by_execution_id,updated_by_execution_id ON public.lf_operation_judges FOR EACH ROW EXECUTE FUNCTION public.fn_lf_operation_provenance_guard_v1();
CREATE TRIGGER trg_lf_prod_enforcement_execution_v01 BEFORE INSERT OR UPDATE ON public.lf_operation_execution FOR EACH ROW EXECUTE FUNCTION public.lf_prod_enforcement_execution_gate_v01();
CREATE TRIGGER trg_lf_skill_creation_integral_close_execution_v1 BEFORE INSERT OR UPDATE ON public.lf_operation_execution FOR EACH ROW EXECUTE FUNCTION public.lf_skill_creation_integral_close_execution_guard_v1();
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES('EXEC-DB-TRAIN-PR999999-'||left(:'migration_code',14)||'-R999999999','ACTUALIZACION_DB_LF','MIGRATION',:'migration_code','cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'migration_code'||'.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":"999999","train_run_id":"999999999","head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","router_authority_receipt":{"fingerprint_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}}');
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,created_by_execution_id)
VALUES('EXEC-SC-CLOSE-FIXTURE','CREACION_SKILL_LF','SKILL','LF_CLOSE_FIXTURE','cristhianlujan/claude-persona-lf-patch','skills/lf_close_fixture','IN_PROGRESS','{"automatic_impact":"BLOQUEADO","runtime_enabled":false,"production_impact":false}', 'EXEC-SC-PARENT-FIXTURE'),
('EXEC-SC-PARENT-FIXTURE','EJECUCION_PERFIL_LF','PERFIL','FIXTURE_REPAIR','cristhianlujan/claude-persona-lf-patch','profiles/fixture/SKILL.md','IN_PROGRESS','{"router_profile_handoff":{"business":"LF","channel":"PROGRAMACION"}}','FIXTURE');
-- 37 historical clean rows are test preconditions. Not new judge attestations.
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,created_by_execution_id)
SELECT 'EXEC-SC-CLOSE-FIXTURE',s.step_order,s.step_id,b.clean_result_value,'fixture:prior/'||s.step_id,
 CASE s.step_id WHEN 'classification' THEN '{"authorized_businesses":["LF"]}'::jsonb
 WHEN 'github_readback' THEN jsonb_build_object('readback_files',jsonb_build_array(jsonb_build_object('path','skills/lf_close_fixture/SKILL.md','file_sha',repeat('e',40))),'sha_match_status','PASS')
 ELSE '{}'::jsonb END,'FIXTURE'
FROM public.lf_operation_steps s JOIN public.lf_operation_step_judge_bindings b USING(operation_code,step_order,step_id)
WHERE s.operation_code='CREACION_SKILL_LF' AND s.active AND s.execution_order<370 AND b.status='ACTIVE_ENFORCEMENT';
CREATE TRIGGER trg_lf_prod_enforcement_step_v01 BEFORE INSERT OR UPDATE ON public.lf_operation_execution_steps FOR EACH ROW EXECUTE FUNCTION public.lf_prod_enforcement_step_gate_v01();
CREATE TRIGGER trg_lf_skill_creation_integral_close_step_v1 BEFORE INSERT OR UPDATE ON public.lf_operation_execution_steps FOR EACH ROW EXECUTE FUNCTION public.lf_skill_creation_integral_close_step_guard_v1();
CREATE TEMP TABLE baseline_judges AS SELECT * FROM public.lf_operation_judges;
CREATE TEMP TABLE baseline_contracts AS SELECT * FROM public.lf_operation_step_contracts;
DO $$BEGIN
 IF (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-SC-CLOSE-FIXTURE')<>37 THEN RAISE EXCEPTION 'FIXTURE_PRIOR_COUNT';END IF;
END$$;
-- Apply the exact PR migration in this disposable database only.
\i :migration_path
DO $$BEGIN
 IF (SELECT count(*) FROM public.lf_operation_judges j JOIN baseline_judges b USING(operation_code,judge_code) WHERE to_jsonb(j) IS DISTINCT FROM to_jsonb(b))<>1
 OR (SELECT count(*) FROM public.lf_operation_step_contracts c JOIN baseline_contracts b USING(operation_code,step_id) WHERE to_jsonb(c) IS DISTINCT FROM to_jsonb(b))<>2
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE target_code='SKILL_CREATOR_CLOSE_REPORT_REGISTRATION_V1' AND status='COMPLETED')
 THEN RAISE EXCEPTION 'SC_CLOSE_METADATA_SCOPE_OR_PROVENANCE'; END IF;
 RAISE NOTICE 'PASS SC_CLOSE_METADATA_SCOPE';
END$$;
BEGIN;
CREATE FUNCTION public.fixture_close_invoke(p jsonb) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"status":"READY"}'::jsonb$$;
CREATE FUNCTION public.fixture_try_close() RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.lf_record_creacion_skill_step_v1('EXEC-SC-CLOSE-FIXTURE','close','fixture:close','{"step_result":"PENDING_SERVER_JUDGE","blocking_codes":[]}'::jsonb,'EXEC-SC-PARENT-FIXTURE')
$$;
DO $$DECLARE r jsonb;BEGIN
 r:=public.fixture_try_close();
 IF r->>'code' IS DISTINCT FROM 'A10_READY_CATALOG_HANDLER_REQUIRED' THEN RAISE EXCEPTION 'A10_EXPECTED %',r; END IF;
 RAISE NOTICE 'PASS SC_CLOSE_A10_BLOCK';
END$$;
INSERT INTO public.lf_skill_catalog_v1(skill_code,status,effect,required_operation,handler_fn,input_required) VALUES('LF_CLOSE_FIXTURE','READY','READ_ONLY','EJECUCION_PERFIL_LF','fixture_close_invoke',ARRAY['execution_id']);
INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor_status,descriptor,source_revision,source_ref,synced_at) VALUES('LF_CLOSE_FIXTURE','CURRENT','{"schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1"}','gitblob:'||repeat('e',40),'github://cristhianlujan/claude-persona-lf-patch/skills/lf_close_fixture/SKILL.md',now()-interval '1 hour');
DO $$DECLARE r jsonb;BEGIN
 r:=public.fixture_try_close(); IF r->>'code' IS DISTINCT FROM 'A05_ENABLED_AUTHORIZED_CONSUMER_REQUIRED' THEN RAISE EXCEPTION 'A05_EXPECTED %',r;END IF;
 RAISE NOTICE 'PASS SC_CLOSE_A05_BLOCK';
END$$;
INSERT INTO public.lf_profile_selection_registry_v1(profile_code,descriptor_status) VALUES('FIXTURE_REPAIR','CURRENT');
INSERT INTO public.lf_profile_selector_policy_v1(profile_code,channels) VALUES('FIXTURE_REPAIR',ARRAY['PROGRAMACION']);
INSERT INTO public.lf_skill_selector_policy_v1(profile_code,skill_code,required_operation,channels,allowed_effects,selection_mode,enabled,applicability_contract,owner_decision_required)
VALUES('FIXTURE_REPAIR','LF_CLOSE_FIXTURE','EJECUCION_PERFIL_LF',ARRAY['PROGRAMACION'],ARRAY['READ_ONLY'],'SEMANTIC_OPTIONAL',true,'{"selection_business":"LF"}',false);
DO $$DECLARE r jsonb;BEGIN
 r:=public.fixture_try_close(); IF r->>'code' IS DISTINCT FROM 'A08_REAL_REVISION_BOUND_INVOCATION_REQUIRED' THEN RAISE EXCEPTION 'A08_EXPECTED %',r;END IF;
 RAISE NOTICE 'PASS SC_CLOSE_A08_BLOCK';
END$$;
-- Synthetic ledger receipt with actual digest validation. No claim of an actual provider call.
WITH x AS (SELECT '{"status":"CANDIDATE_READY_FOR_VERIFICATION","semantic_certified":false,"binding_receipt":{"scope":"CANDIDATE_ONLY","case_execution_attested":false,"write_performed":false}}'::jsonb AS output)
INSERT INTO public.lf_skill_invocation_v1(skill_run_id,skill_code,parent_execution_id,profile_code,status,output,evidence_ref,created_at)
SELECT 'RUN-SC-CLOSE-FIXTURE','LF_CLOSE_FIXTURE','EXEC-SC-PARENT-FIXTURE','FIXTURE_REPAIR','COMPLETED',output,'SKILLRUN:RUN-SC-CLOSE-FIXTURE:'||encode(extensions.digest(convert_to(output::text,'UTF8'),'sha256'),'hex'),clock_timestamp() FROM x;
WITH x AS (SELECT jsonb_build_object('selection_evidence',jsonb_build_object('descriptor_revision','gitblob:'||repeat('e',40))) AS e)
INSERT INTO public.lf_profile_skill_selection_receipt_v1(skill_run_id,parent_execution_id,skill_code,profile_code,channel,selection_evidence,selection_sha256)
SELECT 'RUN-SC-CLOSE-FIXTURE','EXEC-SC-PARENT-FIXTURE','LF_CLOSE_FIXTURE','FIXTURE_REPAIR','PROGRAMACION',e,encode(extensions.digest(convert_to(e::text,'UTF8'),'sha256'),'hex') FROM x;
DO $$DECLARE r jsonb;BEGIN
 UPDATE public.lf_skill_selector_policy_v1 SET enabled=false WHERE skill_code='LF_CLOSE_FIXTURE';
 r:=public.fixture_try_close(); IF r->>'code' IS DISTINCT FROM 'A05_ENABLED_AUTHORIZED_CONSUMER_REQUIRED' THEN RAISE EXCEPTION 'REVOKED_ASSOCIATION %',r;END IF;
 UPDATE public.lf_skill_selector_policy_v1 SET enabled=true WHERE skill_code='LF_CLOSE_FIXTURE';
 UPDATE public.lf_profile_skill_selection_receipt_v1 SET selection_sha256=repeat('0',64) WHERE skill_run_id='RUN-SC-CLOSE-FIXTURE';
 r:=public.fixture_try_close(); IF r->>'code' IS DISTINCT FROM 'A08_REAL_REVISION_BOUND_INVOCATION_REQUIRED' THEN RAISE EXCEPTION 'BAD_RECEIPT %',r;END IF;
 UPDATE public.lf_profile_skill_selection_receipt_v1 SET selection_sha256=encode(extensions.digest(convert_to(selection_evidence::text,'UTF8'),'sha256'),'hex') WHERE skill_run_id='RUN-SC-CLOSE-FIXTURE';
 RAISE NOTICE 'PASS SC_CLOSE_REVOCATION_HASH';
END$$;
-- Simulated report write failure on the actual step writer. No successful close may persist.
CREATE FUNCTION public.fixture_reject_report() RETURNS trigger LANGUAGE plpgsql AS $$BEGIN IF NEW.step_id='report_output' THEN RAISE EXCEPTION 'FIXTURE_REPORT_WRITE_FAILURE';END IF;RETURN NEW;END$$;
CREATE TRIGGER fixture_reject_report BEFORE INSERT ON public.lf_operation_execution_steps FOR EACH ROW EXECUTE FUNCTION public.fixture_reject_report();
DO $$BEGIN
 BEGIN PERFORM public.fixture_try_close(); RAISE EXCEPTION 'EXPECTED_REPORT_FAILURE';EXCEPTION WHEN raise_exception THEN IF SQLERRM IS DISTINCT FROM 'FIXTURE_REPORT_WRITE_FAILURE' THEN RAISE; END IF;END;
 IF (SELECT status FROM public.lf_operation_execution WHERE execution_id='EXEC-SC-CLOSE-FIXTURE') IS DISTINCT FROM 'IN_PROGRESS'
 OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-SC-CLOSE-FIXTURE')<>37 THEN RAISE EXCEPTION 'PARTIAL_CLOSE';END IF;
 RAISE NOTICE 'PASS SC_CLOSE_REPORT_FAILURE_ROLLBACK';
END$$;
DROP TRIGGER fixture_reject_report ON public.lf_operation_execution_steps;
DO $$DECLARE r jsonb;BEGIN
 r:=public.fixture_try_close();
 IF r->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' OR r->>'execution_status' IS DISTINCT FROM 'CONTROLLED_READ_ONLY_PASS' OR r->>'report_status' IS DISTINCT FROM 'STEP_CLEAN_PASS'
 OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-SC-CLOSE-FIXTURE' AND status='STEP_CLEAN_PASS')<>39
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-SC-CLOSE-FIXTURE' AND step_id='report_output' AND evidence_payload#>>'{report_generated,schema_version}'='LF_SKILL_CREATION_REPORT_V1' AND evidence_payload#>>'{report_generated,invocations,0,semantic_certified}'='false')
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id='EXEC-SC-CLOSE-FIXTURE' AND status='CONTROLLED_READ_ONLY_PASS' AND manifest->>'automatic_impact'='BLOQUEADO' AND manifest->>'runtime_enabled'='false') THEN RAISE EXCEPTION 'SC_CLOSE_POSITIVE %',r;END IF;
 r:=public.fixture_try_close();
 IF r->>'code' IS DISTINCT FROM 'EXECUTION_NOT_IN_PROGRESS' OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-SC-CLOSE-FIXTURE')<>39 THEN RAISE EXCEPTION 'SC_CLOSE_REPLAY %',r;END IF;
 RAISE NOTICE 'PASS SC_CLOSE_ATOMIC_39_AND_REPLAY';
END$$;
ROLLBACK;
SELECT (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-SC-CLOSE-FIXTURE')=37 AND (SELECT status FROM public.lf_operation_execution WHERE execution_id='EXEC-SC-CLOSE-FIXTURE')='IN_PROGRESS' AS rollback_verified \gset
\if :rollback_verified
 \echo SC_CLOSE_PG17_ROLLBACK_PASS
\else
 SELECT 1/0;
\endif
