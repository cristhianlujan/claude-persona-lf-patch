\set ON_ERROR_STOP on
-- SC08 actual post-v0.8 metadata readback, real reservation, reconciliation, and guards. Isolated projection.
-- Actual migration file is supplied by CI; no remote DB or secrets. Not integral consumer E2E.
SELECT current_database() AS db_name, current_setting('server_version_num') AS pg_version, inet_server_addr() AS observed_server_addr, :'expected_server_addr' AS expected_server_addr;
SELECT current_database()='lf_sc10_sandbox' AND current_setting('server_version_num')::integer BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AND to_regclass('public.lf_operation_registry') IS NULL AS safe_target \gset
\if :safe_target
\else
  SELECT 1/0; -- fail closed; psql ON_ERROR_STOP
\endif
BEGIN;
CREATE SCHEMA sc08_baseline;
CREATE TABLE sc08_baseline.lf_operation_registry(operation_code text,version text,status text,lifecycle_state_code text,operation_type text,applies_to_asset_type text,source_paths jsonb,updated_at timestamptz,created_by_execution_id text,updated_by_execution_id text);
INSERT INTO sc08_baseline.lf_operation_registry SELECT * FROM jsonb_populate_recordset(NULL::sc08_baseline.lf_operation_registry,$snapshot$[{"operation_code":"CREACION_SKILL_LF","version":"v0.8","status":"PRODUCCION_CONTROLADA_READ_ONLY","lifecycle_state_code":"OP_OPERATIONAL","operation_type":"CREATION_PROTOCOL","applies_to_asset_type":"SKILL","source_paths":["gobernanza/repositorios/matriz_repos_lf.yaml","gobernanza/contratos/contrato_skill_lf.yaml","gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","gobernanza/judges/judge_contrato_skill_lf.yaml"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"}]$snapshot$::jsonb);
CREATE TABLE public.lf_operation_registry AS SELECT * FROM sc08_baseline.lf_operation_registry;
-- Actual parent-operation registry preimage loaded before trigger installation, not a production write.
INSERT INTO public.lf_operation_registry SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_registry,$parent_registry$[{"operation_code":"EJECUCION_PERFIL_LF","version":"v0.1","status":"PRODUCCION_CONTROLADA_READ_ONLY","lifecycle_state_code":"OP_OPERATIONAL","operation_type":"PROFILE_EXECUTION","applies_to_asset_type":"PERFIL","source_paths":["public.v_lf_fuente_operativa","public.lf_operation_registry","public.lf_operation_contracts","public.lf_operation_step_contracts"],"updated_at":"2026-09-21 05:50:56.836627+00","created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":"EXEC-RUNTIME-PROFILE-BASELINE-FREEZE-APPLY-20260921-010"}]$parent_registry$::jsonb);
CREATE TABLE sc08_baseline.lf_operation_contracts(operation_code text,contract_code text,contract_path text,contract_sha text,required_before_write jsonb,allowed jsonb,blocked jsonb,required_after_write jsonb,status text,created_at timestamptz,updated_at timestamptz,created_by_execution_id text,updated_by_execution_id text);
INSERT INTO sc08_baseline.lf_operation_contracts SELECT * FROM jsonb_populate_recordset(NULL::sc08_baseline.lf_operation_contracts,$snapshot$[{"operation_code":"CREACION_SKILL_LF","contract_code":"CONTRACT-CREACION_SKILL_LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1","contract_path":"supabase://public/lf_operation_contracts/CREACION_SKILL_LF/no_close_if_required_step_not_clean_pass","contract_sha":"MIGRATION_20260531_CREACION_SKILL_LF_ENFORCEMENT","required_before_write":["router_read","operational_source_read","contract_read","judge_read","all_required_steps_exist_before_final"],"allowed":{"final_status":"BLOCKED_BY_ENFORCEMENT_UNTIL_CLEAN_PASS","base_contract_ref":"CONTRATO_SKILL_LF","validated_allowed":false,"production_allowed":false},"blocked":["MISSING","PASS_WITH_RESTRICTIONS","BLOCKED","RETURN_TO_WORKER","closure_allowed=false","blocked_from_closure=true","security_hold_active","manifest_blocks_closure","symbolic_PASS","symbolic_VALIDATED","final_step_when_blocked"],"required_after_write":["all_required_steps_STEP_PASS_WITH_EVIDENCE","no_missing","no_pass_with_restrictions","no_blocked","no_return_to_worker","closure_allowed_not_false","blocked_from_closure_not_true","security_hold_not_active","manifest_not_blocking","contract_judge_close_report_output_not_symbolic"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-05-31 10:56:59.809964+00","updated_at":"2026-05-31 10:56:59.809964+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":null},{"operation_code":"CREACION_SKILL_LF","contract_code":"CONTRACT-SKILL-GENERAL-DEPTH-LF-v0.1","contract_path":"supabase/public/lf_operation_contracts/CREACION_SKILL_LF/CONTRACT-SKILL-GENERAL-DEPTH-LF-v0.1","contract_sha":"supabase-contract-readback-20260601-skill-general-depth-v01","required_before_write":["router_read","v_lf_fuente_operativa_read","contract_read","execution_bound_to_target_before_change","all_required_depth_steps_registered","step_depth_validation_required","pack_internal_depth_validation_required","examples_depth_validation_required","evals_depth_validation_required","judge_depth_validation_required","schema_depth_validation_required","output_modes_validation_required","blocking_overrides_validation_required","minimal_contract_first_check"],"allowed":{"validated_allowed":false,"runtime_enable_allowed":false,"production_general_allowed":false,"minimal_contract_first_required":true,"small_patch_preferred_when_sufficient":true,"close_allowed_only_after_all_depth_gates_pass":true,"pass_allowed_only_with_concrete_depth_evidence":true,"write_allowed_only_after_canonical_execution_binding":true,"pack_pass_allowed_only_if_each_internal_item_has_depth_matrix":true,"github_required_only_when operation scope includes repository write":true},"blocked":["direct_write_without_lf_operation_execution","step_pass_without_depth_evidence","pack_pass_with_weak_internal_item","symbolic_PASS","symbolic_VALIDATED","score_without_evidence","generic_or_basic_examples_as_depth","non_executable_eval_as_depth","judge_without_fail_if_thresholds","schema_allowing_generic_evidence","freeform_output_mode_without_closed_template","override_not_enforced","runtime_enable","validated_mark","production_general_claim","new_layer_without_minimal_contract_first_check","oversized_example_when_small_contract_patch_sufficient"],"required_after_write":["readback_contract_active","readback_depth_judge_active","negative_skill_weak_internal_pack_blocked","negative_score_without_evidence_blocked","negative_symbolic_pass_blocked","positive_full_depth_pass_documented","no_github_write","no_lf_activos_write","no_runtime","no_validated","minimal_patch_scope_readback"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-06-02 01:11:25.585947+00","updated_at":"2026-06-02 09:35:50.216322+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":null},{"operation_code":"CREACION_SKILL_LF","contract_code":"CONTRATO_SKILL_LF","contract_path":"gobernanza/contratos/contrato_skill_lf.yaml","contract_sha":"82ac476c854cdd9af4de056cac4e751f1b7b0d4a","required_before_write":["read_router","read_operational_source","read_repo_matrix","read_contract","validate_repo","validate_path","validate_file_name","research_pack_pass","research_pack_evidence_strong","research_to_rules_matrix_present","decision_matrix_present"],"allowed":{"runtime":"NO_HABILITADO","repository":"cristhianlujan/claude-persona-lf-patch","path_prefix":"/skills/","document_status":"CANDIDATO","automatic_impact":"BLOQUEADO","operational_status":"READ_ONLY"},"blocked":["write_without_contract","write_without_readback","missing_research_pack","weak_research_pack_evidence","missing_research_to_rules_matrix","missing_decision_matrix","assistant_freeform_decision","enable_runtime","mark_vigente","mark_aprobado"],"required_after_write":["github_readback","commit_sha","blob_sha","all_required_steps_pass","source_sha_present","contract_sha_present","judge_sha_present","contract_judge","evidence_log_if_available"],"status":"CANDIDATO_READ_ONLY","created_at":"2026-05-28 02:58:26.952614+00","updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"}]$snapshot$::jsonb);
CREATE TABLE public.lf_operation_contracts AS SELECT * FROM sc08_baseline.lf_operation_contracts;
CREATE TABLE sc08_baseline.lf_operation_step_contracts(operation_code text,step_id text,step_order integer,execution_order integer,mini_judge_code text,status text,required_evidence_keys jsonb,updated_at timestamptz,created_by_execution_id text,updated_by_execution_id text,notes text);
INSERT INTO sc08_baseline.lf_operation_step_contracts SELECT * FROM jsonb_populate_recordset(NULL::sc08_baseline.lf_operation_step_contracts,$snapshot$[{"operation_code":"CREACION_SKILL_LF","step_id":"blocking_overrides_validation","step_order":37,"execution_order":240,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_BLOCKING_OVERRIDES_VALIDATION_V1","status":"ACTIVE","required_evidence_keys":["blocking_overrides_verified","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"canonical_design","step_order":15,"execution_order":150,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CANONICAL_DESIGN_V1","status":"ACTIVE","required_evidence_keys":["canonical_design_done","step_result","blocking_codes","selection_descriptor","consumer_justifications","input_output_contract_refs","execution_binding_plan"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"classification","step_order":10,"execution_order":100,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CLASSIFICATION_V1","status":"ACTIVE","required_evidence_keys":["classification_payload","step_result","blocking_codes","business_scope","authorized_businesses","scope_authority_ref"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"close","step_order":27,"execution_order":370,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CLOSE_V1","status":"ACTIVE","required_evidence_keys":["close_verified","step_result","blocking_codes","documentary_gate_receipt","integral_delivery_status","pending_receipts"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"compatibility","step_order":18,"execution_order":260,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_COMPATIBILITY_V1","status":"ACTIVE","required_evidence_keys":["compatibility_verified","step_result","blocking_codes","consumer_authority_readback","business_channel_effect_compatibility","policy_plan_validation"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"completeness","step_order":17,"execution_order":250,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_COMPLETENESS_V1","status":"ACTIVE","required_evidence_keys":["completeness_verified","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"contract_judge","step_order":26,"execution_order":360,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CONTRACT_JUDGE_V1","status":"ACTIVE","required_evidence_keys":["contract_judged","step_result","blocking_codes","integral_design_judgment","material_evidence_refs"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"contract_read","step_order":4,"execution_order":50,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CONTRACT_READ_V1","status":"ACTIVE","required_evidence_keys":["contract_read","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"creator_asset","step_order":7,"execution_order":30,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CREATOR_ASSET_V1","status":"ACTIVE","required_evidence_keys":["act0043_checked","step_result","blocking_codes","identity_source_ref"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","notes":null},{"operation_code":"CREACION_SKILL_LF","step_id":"decision_matrix","step_order":14,"execution_order":140,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DECISION_MATRIX_V1","status":"ACTIVE","required_evidence_keys":["decision_matrix_built","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"destination_validate","step_order":6,"execution_order":70,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DESTINATION_VALIDATE_V1","status":"ACTIVE","required_evidence_keys":["destination_validated","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"duplicate_check","step_order":9,"execution_order":90,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DUPLICATE_CHECK_V1","status":"ACTIVE","required_evidence_keys":["duplicate_checked","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"Contrato crítico — evita duplicidad de skills."},{"operation_code":"CREACION_SKILL_LF","step_id":"evals_depth_validation","step_order":33,"execution_order":200,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EVALS_DEPTH_VALIDATION_V1","status":"ACTIVE","required_evidence_keys":["evals_depth_verified","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"evidence_log","step_order":25,"execution_order":350,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EVIDENCE_LOG_V1","status":"ACTIVE","required_evidence_keys":["evidence_logged","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"examples_depth_validation","step_order":32,"execution_order":190,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EXAMPLES_DEPTH_VALIDATION_V1","status":"ACTIVE","required_evidence_keys":["examples_depth_verified","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"generic_vs_specific","step_order":11,"execution_order":110,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GENERIC_VS_SPECIFIC_V1","status":"ACTIVE","required_evidence_keys":["generic_vs_specific_decided","step_result","blocking_codes","reuse_assessment","scope_justification"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"github_readback","step_order":24,"execution_order":340,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GITHUB_READBACK_V1","status":"ACTIVE","required_evidence_keys":["repo","branch","readback_files","sha_match_status","files_count","commit_sha","write_plan_hash","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase. | CREATION_FACTORY_PARITY_REPAIR_V1: readback must match exact write receipt."},{"operation_code":"CREACION_SKILL_LF","step_id":"github_write","step_order":23,"execution_order":330,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GITHUB_WRITE_V1","status":"ACTIVE","required_evidence_keys":["repo","branch","written_files","commit_sha","partial_write_detected","write_plan_hash","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase. | CREATION_FACTORY_PARITY_REPAIR_V1: write must match bound write_plan."},{"operation_code":"CREACION_SKILL_LF","step_id":"init_execution","step_order":0,"execution_order":0,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_INIT_EXECUTION","status":"ACTIVE","required_evidence_keys":["execution_row_created","execution_id","operation_code","target_type","status","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":" | GOV-TRANSVERSAL-INIT-EXECUTION-LOT6-20260829: legacy init regularized deterministic using existing execution_sql."},{"operation_code":"CREACION_SKILL_LF","step_id":"intake","step_order":8,"execution_order":80,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_INTAKE_V1","status":"ACTIVE","required_evidence_keys":["skill_intake_payload","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"judge_depth_validation","step_order":34,"execution_order":210,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_JUDGE_DEPTH_VALIDATION_V1","status":"ACTIVE","required_evidence_keys":["judge_depth_verified","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"manifest","step_order":21,"execution_order":290,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_MANIFEST_V1","status":"ACTIVE","required_evidence_keys":["manifest_built","step_result","blocking_codes","association_plan","catalog_plan","descriptor_plan","revision_binding"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"operational_evidence_pack_check","step_order":16,"execution_order":160,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OPERATIONAL_EVIDENCE_PACK_CHECK_V1","status":"ACTIVE","required_evidence_keys":["evidence_pack_checked","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"operational_source","step_order":2,"execution_order":20,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OPERATIONAL_SOURCE_V1","status":"ACTIVE","required_evidence_keys":["source_read","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"Contrato crítico — fuente operativa. Migrado desde patrón CREACION_PERFIL_LF."},{"operation_code":"CREACION_SKILL_LF","step_id":"output_modes_validation","step_order":36,"execution_order":230,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OUTPUT_MODES_VALIDATION_V1","status":"ACTIVE","required_evidence_keys":["output_modes_verified","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"pack_internal_depth_validation","step_order":31,"execution_order":180,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PACK_INTERNAL_DEPTH_VALIDATION_V1","status":"ACTIVE","required_evidence_keys":["pack_depth_verified","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"partial_scope_guard","step_order":38,"execution_order":310,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PARTIAL_SCOPE_GUARD_V1","status":"ACTIVE","required_evidence_keys":["complete_operation_scope_confirmed_or_blocked","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"Materialized from governed Skill v0.7 source; no parallel runtime."},{"operation_code":"CREACION_SKILL_LF","step_id":"pre_write_execution_binding_gate","step_order":29,"execution_order":320,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PRE_WRITE_EXECUTION_BINDING_GATE_V1","status":"ACTIVE","required_evidence_keys":["execution_binding_verified","write_plan","write_plan_hash","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase. | CREATION_FACTORY_PARITY_REPAIR_V1: pre-write now binds exact write_plan + hash."},{"operation_code":"CREACION_SKILL_LF","step_id":"repo_inventory_full","step_order":5,"execution_order":60,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPO_INVENTORY_FULL_V1","status":"ACTIVE","required_evidence_keys":["repo_inventory_read","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"repo_matrix_read","step_order":3,"execution_order":40,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPO_MATRIX_READ_V1","status":"ACTIVE","required_evidence_keys":["repo_matrix_read","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"report_output","step_order":28,"execution_order":380,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPORT_OUTPUT_V1","status":"ACTIVE","required_evidence_keys":["report_generated","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"research_pack","step_order":12,"execution_order":120,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RESEARCH_PACK_V1","status":"ACTIVE","required_evidence_keys":["research_pack_built","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"research_to_rules_matrix","step_order":13,"execution_order":130,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RESEARCH_TO_RULES_MATRIX_V1","status":"ACTIVE","required_evidence_keys":["rules_matrix_built","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"router","step_order":1,"execution_order":10,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_ROUTER_V1","status":"ACTIVE","required_evidence_keys":["router_read","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"Contrato crítico — puerta de entrada. Migrado desde patrón CREACION_PERFIL_LF.\n[SUPABASE_ONLY_ROUTER_20260827] Router resolution is Supabase-only. Do not dereference Google Drive/Docs for operational routing; ACT-0001 external document references are historical provenance only."},{"operation_code":"CREACION_SKILL_LF","step_id":"rubric","step_order":19,"execution_order":270,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RUBRIC_V1","status":"ACTIVE","required_evidence_keys":["rubric_scored","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"rule_trace","step_order":22,"execution_order":300,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RULE_TRACE_V1","status":"ACTIVE","required_evidence_keys":["rule_trace_done","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"sandbox","step_order":20,"execution_order":280,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_SANDBOX_V1","status":"ACTIVE","required_evidence_keys":["sandbox_run","step_result","blocking_codes","functional_case_receipts","negative_scope_cases","exact_candidate_revision"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"schema_depth_validation","step_order":35,"execution_order":220,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_SCHEMA_DEPTH_VALIDATION_V1","status":"ACTIVE","required_evidence_keys":["schema_depth_verified","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"step_depth_validation","step_order":30,"execution_order":170,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_STEP_DEPTH_VALIDATION_V1","status":"ACTIVE","required_evidence_keys":["step_depth_verified","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."}]$snapshot$::jsonb);
CREATE TABLE public.lf_operation_step_contracts AS SELECT * FROM sc08_baseline.lf_operation_step_contracts;
CREATE TABLE sc08_baseline.lf_operation_step_judge_bindings(operation_code text,step_id text,step_order integer,judge_code text,status text,required_evidence_keys jsonb,updated_at timestamptz,created_by_execution_id text,updated_by_execution_id text,clean_result_value text,blocked_result_value text,return_result_value text);
INSERT INTO sc08_baseline.lf_operation_step_judge_bindings SELECT * FROM jsonb_populate_recordset(NULL::sc08_baseline.lf_operation_step_judge_bindings,$snapshot$[{"operation_code":"CREACION_SKILL_LF","step_id":"blocking_overrides_validation","step_order":37,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_BLOCKING_OVERRIDES_VALIDATION_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["blocking_overrides_verified","step_result","blocking_codes"],"updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_BLOCKING_OVERRIDES_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"canonical_design","step_order":15,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CANONICAL_DESIGN_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["canonical_design_done","step_result","blocking_codes","selection_descriptor","consumer_justifications","input_output_contract_refs","execution_binding_plan"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_CANONICAL_DESIGN_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"classification","step_order":10,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CLASSIFICATION_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["classification_payload","step_result","blocking_codes","business_scope","authorized_businesses","scope_authority_ref"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_CLASSIFICATION_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"close","step_order":27,"judge_code":"JUDGE-CREACION_SKILL_LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["close_verified","step_result","blocking_codes","documentary_gate_receipt","integral_delivery_status","pending_receipts"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_CLOSE_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"compatibility","step_order":18,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_COMPATIBILITY_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["compatibility_verified","step_result","blocking_codes","consumer_authority_readback","business_channel_effect_compatibility","policy_plan_validation"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_COMPATIBILITY_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"completeness","step_order":17,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_COMPLETENESS_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["completeness_verified","step_result","blocking_codes"],"updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_COMPLETENESS_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"contract_judge","step_order":26,"judge_code":"JUDGE_CONTRATO_SKILL_LF","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["contract_judged","step_result","blocking_codes","integral_design_judgment","material_evidence_refs"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"contract_read","step_order":4,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CONTRACT_READ_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["contract_read","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_CONTRACT_READ_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"creator_asset","step_order":7,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CREATOR_ASSET_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["act0043_checked","step_result","blocking_codes","identity_source_ref"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_CREATOR_ASSET_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"decision_matrix","step_order":14,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DECISION_MATRIX_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["decision_matrix_built","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_DECISION_MATRIX_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"destination_validate","step_order":6,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DESTINATION_VALIDATE_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["destination_validated","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_DESTINATION_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"duplicate_check","step_order":9,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DUPLICATE_CHECK_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["duplicate_checked","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_DUPLICATE_CHECK_NOT_DONE","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"evals_depth_validation","step_order":33,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EVALS_DEPTH_VALIDATION_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["evals_depth_verified","step_result","blocking_codes"],"updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_EVALS_DEPTH_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"evidence_log","step_order":25,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EVIDENCE_LOG_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["evidence_logged","step_result","blocking_codes"],"updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_EVIDENCE_LOG_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"examples_depth_validation","step_order":32,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EXAMPLES_DEPTH_VALIDATION_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["examples_depth_verified","step_result","blocking_codes"],"updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_EXAMPLES_DEPTH_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"generic_vs_specific","step_order":11,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GENERIC_VS_SPECIFIC_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["generic_vs_specific_decided","step_result","blocking_codes","reuse_assessment","scope_justification"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_GENERIC_VS_SPECIFIC_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"github_readback","step_order":24,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GITHUB_READBACK_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["repo","branch","readback_files","sha_match_status","files_count","commit_sha","write_plan_hash","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_GITHUB_READBACK_FAILED","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"github_write","step_order":23,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GITHUB_WRITE_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["repo","branch","written_files","commit_sha","partial_write_detected","write_plan_hash","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_GITHUB_WRITE_FAILED","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"init_execution","step_order":0,"judge_code":"MINI_JUDGE_CREACION_SKILL_INIT_EXECUTION","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["execution_row_created","execution_id","operation_code","target_type","status","step_result","blocking_codes"],"updated_at":"2026-08-30 02:17:43.611413+00","created_by_execution_id":"GOV-TRANSVERSAL-INIT-EXECUTION-LOT6-20260829","updated_by_execution_id":"GOV-TRANSVERSAL-INIT-EXECUTION-LOT6-20260829","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"EXECUTION_INIT_FAILED","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"intake","step_order":8,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_INTAKE_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["skill_intake_payload","step_result","blocking_codes"],"updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_INTAKE_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"judge_depth_validation","step_order":34,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_JUDGE_DEPTH_VALIDATION_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["judge_depth_verified","step_result","blocking_codes"],"updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_JUDGE_DEPTH_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"manifest","step_order":21,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_MANIFEST_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["manifest_built","step_result","blocking_codes","association_plan","catalog_plan","descriptor_plan","revision_binding"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_MANIFEST_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"operational_evidence_pack_check","step_order":16,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OPERATIONAL_EVIDENCE_PACK_CHECK_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["evidence_pack_checked","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_EVIDENCE_PACK_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"operational_source","step_order":2,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OPERATIONAL_SOURCE_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["source_read","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_OPERATIONAL_SOURCE_NOT_READ","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"output_modes_validation","step_order":36,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OUTPUT_MODES_VALIDATION_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["output_modes_verified","step_result","blocking_codes"],"updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_OUTPUT_MODES_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"pack_internal_depth_validation","step_order":31,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PACK_INTERNAL_DEPTH_VALIDATION_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["pack_depth_verified","step_result","blocking_codes"],"updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_PACK_DEPTH_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"partial_scope_guard","step_order":38,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PARTIAL_SCOPE_GUARD_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["complete_operation_scope_confirmed_or_blocked","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_PARTIAL_SCOPE_GUARD_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"pre_write_execution_binding_gate","step_order":29,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PRE_WRITE_EXECUTION_BINDING_GATE_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["execution_binding_verified","write_plan","write_plan_hash","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_PRE_WRITE_BINDING_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"repo_inventory_full","step_order":5,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPO_INVENTORY_FULL_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["repo_inventory_read","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_REPO_INVENTORY_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"repo_matrix_read","step_order":3,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPO_MATRIX_READ_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["repo_matrix_read","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_REPO_MATRIX_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"report_output","step_order":28,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPORT_OUTPUT_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["report_generated","step_result","blocking_codes"],"updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_REPORT_OUTPUT_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"research_pack","step_order":12,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RESEARCH_PACK_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["research_pack_built","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_RESEARCH_PACK_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"research_to_rules_matrix","step_order":13,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RESEARCH_TO_RULES_MATRIX_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["rules_matrix_built","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_RESEARCH_TO_RULES_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"router","step_order":1,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_ROUTER_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["router_read","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_ROUTER_NOT_READ","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"rubric","step_order":19,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RUBRIC_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["rubric_scored","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_RUBRIC_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"rule_trace","step_order":22,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RULE_TRACE_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["rule_trace_done","step_result","blocking_codes"],"updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_RULE_TRACE_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"sandbox","step_order":20,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_SANDBOX_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["sandbox_run","step_result","blocking_codes","functional_case_receipts","negative_scope_cases","exact_candidate_revision"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_SANDBOX_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"schema_depth_validation","step_order":35,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_SCHEMA_DEPTH_VALIDATION_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["schema_depth_verified","step_result","blocking_codes"],"updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_SCHEMA_DEPTH_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"},{"operation_code":"CREACION_SKILL_LF","step_id":"step_depth_validation","step_order":30,"judge_code":"MINI_JUDGE_CREACION_SKILL_LF_STEP_DEPTH_VALIDATION_V1","status":"ACTIVE_ENFORCEMENT","required_evidence_keys":["step_depth_verified","step_result","blocking_codes"],"updated_at":"2026-08-30 00:49:09.29861+00","created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","clean_result_value":"STEP_CLEAN_PASS","blocked_result_value":"BLOCKED_STEP_DEPTH_NOT_CLEAN","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR"}]$snapshot$::jsonb);
CREATE TABLE public.lf_operation_step_judge_bindings AS SELECT * FROM sc08_baseline.lf_operation_step_judge_bindings;
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE TABLE public.lf_operation_execution(execution_id text PRIMARY KEY,operation_code text NOT NULL,status text NOT NULL DEFAULT 'IN_PROGRESS',target_type text NOT NULL,target_code text NOT NULL,target_repo text,target_path text,manifest jsonb NOT NULL DEFAULT '{}'::jsonb,started_at timestamptz NOT NULL DEFAULT now(),completed_at timestamptz,created_at timestamptz NOT NULL DEFAULT now(),updated_at timestamptz NOT NULL DEFAULT now(),created_by_execution_id text NOT NULL DEFAULT 'UNKNOWN',updated_by_execution_id text,idempotency_key text,request_sha256 text,lease_owner text,lease_expires_at timestamptz,lease_fence bigint NOT NULL DEFAULT 0,checkpoint_seq bigint NOT NULL DEFAULT 0,checkpoint_payload jsonb NOT NULL DEFAULT '{}'::jsonb);
CREATE UNIQUE INDEX lf_operation_execution_idempotency_uq ON public.lf_operation_execution(operation_code,idempotency_key) WHERE idempotency_key IS NOT NULL;
CREATE TABLE public.lf_operation_steps(operation_code text,step_order integer,step_id text,execution_order integer,active boolean,required boolean,source_path text,source_sha text,updated_at timestamptz,created_by_execution_id text,updated_by_execution_id text);
INSERT INTO public.lf_operation_steps SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_steps,$snapshot$[{"operation_code":"CREACION_SKILL_LF","step_order":0,"step_id":"init_execution","execution_order":0,"active":true,"required":true,"source_path":"supabase://public/lf_operation_step_contracts/CREACION_SKILL_LF/init_execution","source_sha":null,"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":1,"step_id":"router","execution_order":10,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":2,"step_id":"operational_source","execution_order":20,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":3,"step_id":"repo_matrix_read","execution_order":40,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":4,"step_id":"contract_read","execution_order":50,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":5,"step_id":"repo_inventory_full","execution_order":60,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":6,"step_id":"destination_validate","execution_order":70,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":7,"step_id":"creator_asset","execution_order":30,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":8,"step_id":"intake","execution_order":80,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":9,"step_id":"duplicate_check","execution_order":90,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":10,"step_id":"classification","execution_order":100,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":11,"step_id":"generic_vs_specific","execution_order":110,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":12,"step_id":"research_pack","execution_order":120,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":13,"step_id":"research_to_rules_matrix","execution_order":130,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":14,"step_id":"decision_matrix","execution_order":140,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","source_sha":"1218ca3c0f4c395bba336a794583574f2d5fae8a","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":15,"step_id":"canonical_design","execution_order":150,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":16,"step_id":"operational_evidence_pack_check","execution_order":160,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":17,"step_id":"completeness","execution_order":250,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":18,"step_id":"compatibility","execution_order":260,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":19,"step_id":"rubric","execution_order":270,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":20,"step_id":"sandbox","execution_order":280,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":21,"step_id":"manifest","execution_order":290,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":22,"step_id":"rule_trace","execution_order":300,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":23,"step_id":"github_write","execution_order":330,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":24,"step_id":"github_readback","execution_order":340,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":25,"step_id":"evidence_log","execution_order":350,"active":true,"required":false,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":26,"step_id":"contract_judge","execution_order":360,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":27,"step_id":"close","execution_order":370,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":28,"step_id":"report_output","execution_order":380,"active":true,"required":false,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":29,"step_id":"pre_write_execution_binding_gate","execution_order":320,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":30,"step_id":"step_depth_validation","execution_order":170,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":31,"step_id":"pack_internal_depth_validation","execution_order":180,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":32,"step_id":"examples_depth_validation","execution_order":190,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":33,"step_id":"evals_depth_validation","execution_order":200,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":34,"step_id":"judge_depth_validation","execution_order":210,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":35,"step_id":"schema_depth_validation","execution_order":220,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":36,"step_id":"output_modes_validation","execution_order":230,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":37,"step_id":"blocking_overrides_validation","execution_order":240,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"operation_code":"CREACION_SKILL_LF","step_order":38,"step_id":"partial_scope_guard","execution_order":310,"active":true,"required":true,"source_path":"gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","source_sha":"1012a6ce037bfb5540a87c5706960e6465244df2","updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"}]$snapshot$::jsonb);

CREATE TABLE public.lf_operation_judges(operation_code text,judge_code text,status text,pass_if jsonb,fail_if jsonb,result_values jsonb);
INSERT INTO public.lf_operation_judges SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_judges,$snapshot$[{"operation_code":"CREACION_SKILL_LF","judge_code":"JUDGE_CONTRATO_SKILL_LF","status":"ACTIVE_ENFORCEMENT","pass_if":["repo_matrix_read","contract_read","destination_validated","runtime_no_habilitado","automatic_impact_bloqueado","all_required_steps_pass","research_pack_pass","research_pack_evidence_strong","research_to_rules_matrix_present","decision_matrix_present","source_sha_present","contract_sha_present","judge_sha_present","github_write_done","github_readback_done","no_blocking_observations"],"fail_if":["write_without_contract","wrong_repository","wrong_path","runtime_enabled","automatic_impact_enabled","no_readback","missing_execution_id","missing_required_step","missing_research_pack","weak_research_pack_evidence","missing_research_to_rules_matrix","missing_decision_matrix","assistant_freeform_decision","missing_source_sha","missing_contract_sha","missing_judge_sha","blocking_observations"],"result_values":["PASS","FAIL","BLOCKED","RETURN_TO_WORKER"]},{"operation_code":"CREACION_SKILL_LF","judge_code":"JUDGE_STEP_PACK_DEPTH_GATE_LF","status":"ACTIVE_ENFORCEMENT","pass_if":["pre_write_execution_binding_gate_pass","step_depth_validation_pass","pack_internal_depth_validation_pass","examples_depth_validation_pass","evals_depth_validation_pass","judge_depth_validation_pass","schema_depth_validation_pass","output_modes_validation_pass","blocking_overrides_validation_pass"],"fail_if":["missing_execution_binding","missing_step_depth_evidence","weak_pack_item","basic_examples","non_executable_evals","judge_without_fail_if","schema_allows_generic_evidence","freeform_output_mode","override_not_enforced"],"result_values":["DEPTH_PASS","DEPTH_FAIL","RETURN_TO_WORKER","BLOCKED_BY_DEPTH_GATE"]},{"operation_code":"CREACION_SKILL_LF","judge_code":"JUDGE-CREACION_SKILL_LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_if":["all_required_steps_exist","all_required_steps_clean_pass","no_missing","no_pass_with_restrictions","no_blocked","no_return_to_worker","closure_allowed_not_false","blocked_from_closure_not_true","security_hold_not_active","manifest_not_blocking","final_steps_not_symbolic_only"],"base_judge_ref":"JUDGE_CONTRATO_SKILL_LF"},"fail_if":{"fail_if":["missing_required_step","required_step_not_clean_pass","PASS_WITH_RESTRICTIONS","BLOCKED","RETURN_TO_WORKER","closure_allowed_false","blocked_from_closure_true","security_hold_active","manifest_blocks_closure","contract_judge_close_or_report_output_pass_when_blocked","symbolic_PASS","symbolic_VALIDATED"]},"result_values":["PASS_CLEAN","BLOCKED_BY_ENFORCEMENT","FAIL_ENFORCEMENT_STILL_VISIBLE_IN_CHECKLIST"]},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_INIT_EXECUTION","status":"ACTIVE_ENFORCEMENT","pass_if":["execution_row_created","operation_code_exact","target_type_skill","status_in_progress"],"fail_if":["execution_row_missing","execution_init_failed","wrong_operation_code","wrong_target_type","wrong_status"],"result_values":["STEP_CLEAN_PASS","RETURN_TO_WORKER_FOR_SELF_REPAIR","EXECUTION_INIT_FAILED"]},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_BLOCKING_OVERRIDES_VALIDATION_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_BLOCKING_OVERRIDES_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CANONICAL_DESIGN_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"canonical_design_done","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CANONICAL_DESIGN_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CLASSIFICATION_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"classification_payload","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CLASSIFICATION_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CLOSE_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"close_verified","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CLOSE_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_COMPATIBILITY_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"compatibility_verified","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_COMPATIBILITY_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_COMPLETENESS_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_COMPLETENESS_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CONTRACT_JUDGE_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"contract_judged","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CONTRACT_READ_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"contract_read","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_READ_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CREATOR_ASSET_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"act0043_checked","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CREATOR_ASSET_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DECISION_MATRIX_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"decision_matrix_built","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_DECISION_MATRIX_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DESTINATION_VALIDATE_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"destination_validated","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_DESTINATION_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DUPLICATE_CHECK_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"duplicate_checked","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_DUPLICATE_CHECK_NOT_DONE"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EVALS_DEPTH_VALIDATION_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_EVALS_DEPTH_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EVIDENCE_LOG_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_EVIDENCE_LOG_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EXAMPLES_DEPTH_VALIDATION_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_EXAMPLES_DEPTH_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GENERIC_VS_SPECIFIC_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"generic_vs_specific_decided","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_GENERIC_VS_SPECIFIC_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GITHUB_READBACK_V1","status":"ACTIVE_ENFORCEMENT","pass_if":["readback_called_after_write","all_required_written_files_read","file_sha_matches_expected_when_provided","readback_file_count_matches_written_files"],"fail_if":{"sha_mismatch":"BLOCKED_GITHUB_READBACK_SHA_MISMATCH","hash_mismatch":"BLOCKED_GITHUB_READBACK_CONTENT_HASH_MISMATCH","count_mismatch":"BLOCKED_GITHUB_READBACK_COUNT_MISMATCH","file_not_found":"BLOCKED_GITHUB_READBACK_FILE_NOT_FOUND","readback_failed":"BLOCKED_GITHUB_READBACK_FAILED"},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_GITHUB_READBACK_FAILED"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GITHUB_WRITE_V1","status":"ACTIVE_ENFORCEMENT","pass_if":["writer_called_only_after_pre_write_gate","all_written_paths_in_write_plan","commit_sha_returned","file_sha_returned_for_each_written_file","partial_write_detected_false"],"fail_if":{"sha_missing":"BLOCKED_WRITE_EVIDENCE_MISSING","write_failed":"BLOCKED_GITHUB_WRITE_FAILED","partial_write":"BLOCKED_PARTIAL_GITHUB_WRITE","token_missing":"BLOCKED_MISSING_GITHUB_TOKEN","path_outside_plan":"BLOCKED_WRITE_OUTSIDE_PLAN"},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_GITHUB_WRITE_FAILED"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_INTAKE_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_INTAKE_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_JUDGE_DEPTH_VALIDATION_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_JUDGE_DEPTH_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_MANIFEST_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_MANIFEST_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OPERATIONAL_EVIDENCE_PACK_CHECK_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"evidence_pack_checked","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_EVIDENCE_PACK_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OPERATIONAL_SOURCE_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"source_read","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_OPERATIONAL_SOURCE_NOT_READ"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OUTPUT_MODES_VALIDATION_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_OUTPUT_MODES_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PACK_INTERNAL_DEPTH_VALIDATION_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_PACK_DEPTH_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PARTIAL_SCOPE_GUARD_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"complete_operation_scope_confirmed_or_blocked","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_PARTIAL_SCOPE_GUARD_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PRE_WRITE_EXECUTION_BINDING_GATE_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_PRE_WRITE_BINDING_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPO_INVENTORY_FULL_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"repo_inventory_read","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_REPO_INVENTORY_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPO_MATRIX_READ_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"repo_matrix_read","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_REPO_MATRIX_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPORT_OUTPUT_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_REPORT_OUTPUT_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RESEARCH_PACK_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"research_pack_built","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_RESEARCH_PACK_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RESEARCH_TO_RULES_MATRIX_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"rules_matrix_built","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_RESEARCH_TO_RULES_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_ROUTER_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"router_read","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_ROUTER_NOT_READ"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RUBRIC_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"rubric_scored","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_RUBRIC_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RULE_TRACE_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_RULE_TRACE_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_SANDBOX_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"sandbox_run","invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_SANDBOX_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_SCHEMA_DEPTH_VALIDATION_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_SCHEMA_DEPTH_NOT_CLEAN"}},{"operation_code":"CREACION_SKILL_LF","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_STEP_DEPTH_VALIDATION_V1","status":"ACTIVE_ENFORCEMENT","pass_if":{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true},"fail_if":{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true},"result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_STEP_DEPTH_NOT_CLEAN"}}]$snapshot$::jsonb);

CREATE TABLE public.v_lf_operation_policy_snapshot(operation_code text,required boolean,policy_role text,policy_code text,policy_version text,policy_sha text,effective_at timestamptz,binding_updated_at timestamptz,policy_payload jsonb,distribution_modes text[],source_ref text);
INSERT INTO public.v_lf_operation_policy_snapshot SELECT * FROM jsonb_populate_recordset(NULL::public.v_lf_operation_policy_snapshot,$snapshot$[{"operation_code":"CREACION_SKILL_LF","required":true,"policy_role":"GOVERNANCE_LIFECYCLE","policy_code":"POL-LF-OPERATION-LIFECYCLE","policy_version":"v1.1-operational-closure","policy_sha":"2adb62f8b47a599fd6a6ce2ed1f7b545678b15b0283a07dccdc235bea37e3c00","effective_at":"2026-09-18 05:01:27.771472+00","binding_updated_at":"2026-08-30 00:32:30.891554+00","policy_payload":{"rules":["FAIL_CLOSED_IF_ANY_REQUIRED_LIFECYCLE_LAYER_MISSING","NO_AUTHORITY_INFERENCE_FROM_SINGLE_STATE_DIMENSION","CANONICAL_OPERATION_CODE_BEFORE_FREE_SEARCH","READBACK_REQUIRED_BEFORE_CLOSE","NO_BINDING_OR_MASSIFICATION_WITHOUT_QUALITY_PERFORMANCE_GOVERNANCE_PASS","TRANSVERSAL_ASSET_MUST_BE_ACTIVE_BEFORE_PASS_CLOSED","TRANSVERSAL_README_MUST_BE_INDEXED_BEFORE_PASS_CLOSED","BIDIRECTIONAL_ASSET_README_READBACK_REQUIRED_BEFORE_CLOSE"],"scope":"TRANSVERSAL_LF_GOVERNANCE","version":"v1.1-operational-closure","authority":"ACT-0001_SUPABASE","principle":"DETERMINISTIC_FIRST_LLM_LAST","policy_kind":"OPERATION_LIFECYCLE_POLICY","minimum_lifecycle":["CURRENT_OPERATION_REGISTRY","ACTIVE_ROUTER_MAPPING","ACTIVE_ENFORCEMENT_CONTRACT","ACTIVE_STEP_CONTRACT"],"closure_requirements":{"validator":"sandbox/lf_contract_gate_test/transversal_asset_readme/validate_active_shared_readmes_v1.py","readme_index":"sandbox/lf_contract_gate_test/transversal_assets/README.md","asset_registry":"public.lf_activos","readme_contract":"lf-transversal-readme-contract/v2","required_readback":true,"required_asset_state":"ACTIVO","transversal_inventory_status":"ACTIVE_SHARED_ENFORCEMENT"}},"distribution_modes":["DIRECT","ROUTER"],"source_ref":"supabase/migrations/20260918050500_lf_s30_github_contract_gate_transversal_closure_v1.sql"},{"operation_code":"CREACION_SKILL_LF","required":true,"policy_role":"POLICY_CONSUMPTION","policy_code":"POL-LF-POLICY-CONSUMPTION","policy_version":"v1.3-assurance-cutover","policy_sha":"a6bd42d3f6d94c4ae9c16bf1792d26fe85300d038382906f81cca079e77aa22f","effective_at":"2026-09-30 19:01:59.981942+00","binding_updated_at":null,"policy_payload":{"rules":["RESOLVE_TRANSVERSAL_AND_OPERATION_POLICIES_ONCE","DISTRIBUTE_MINIMUM_REQUIRED_FIELDS","DO_NOT_LOAD_FULL_POLICY_DOCUMENTS_WHEN_SNAPSHOT_SUFFICES","POLICY_SHA_REQUIRED_FOR_READBACK","EXPLICIT_OPERATION_POLICY_EXTENDS_NOT_DUPLICATES_TRANSVERSAL"],"scope":"TRANSVERSAL_LF_GOVERNANCE","version":"v1.3-assurance-cutover","delivery":"COMPACT_RUNTIME_CAPSULE","authority":"SUPABASE","policy_kind":"POLICY_CONSUMPTION_POLICY","snapshot_view":"public.v_lf_operation_policy_snapshot","inheritance_model":"TRANSVERSAL_PLUS_OPERATION_SPECIFIC_ONCE","resolution_source":"public.v_lf_operation_policy_snapshot","context_compilation":{"ekb":{"max_items":12,"base_codes":["GOV-010"],"detail_mode":"JIT_BY_CODE","full_entries_to_model":false},"budget":{"estimator":"UTF8_BYTES_DIV_4","hard_limit_tokens":3000,"soft_limit_tokens":1500},"base_set":{"set_id":"TRANSVERSAL_BASE_SET_V1","capabilities":["ACT-0001","CURRENTNESS_AUTHORITY","OPERATION_MATERIALIZATION_GUARD","PRE_EKB_GATE","GATE_CHECK_OBSERVABILITY","EXECUTION_EVENT_READBACK_INDEX"]},"model_delivery":{"jit_only":true,"full_readmes":false,"policy_payloads":false,"full_ekb_entries":false},"schema_version":"lf-context-admission/v1","conditional_sets":[{"set_id":"WRITE_MUTATION_SET_V1","applies_when":{"operation_types":["UPDATE_PROTOCOL","UPDATE_CANDIDATE","CREATE_CANDIDATE","CREATION_PROTOCOL","CLOSE_PROTOCOL","CREATE_RELATION","MATERIALIZE_EXPLORATION","CONTROLLED_EXECUTION"]},"capabilities":["TRANSACTIONAL_EXECUTION_BEGIN","OPERATION_EFFECT_GUARD","EVENT_CONTRACT_GOVERNANCE","TYPED_EVIDENCE_REGISTRY"]},{"set_id":"DB_MIGRATION_SET_V1","applies_when":{"target_types":["DB","MIGRATION","FUNCTION"],"operation_families":["DATABASE_OPERATIONS"]},"capabilities":["DB_WRITE_TRANSPORT","MIGRATION_SOURCE_PARITY","SCHEMA_FINGERPRINT_GUARD"]},{"set_id":"REPOSITORY_CI_SET_V1","applies_when":{"target_types":["CI_WORKFLOW","GITHUB_GOVERNANCE_BUNDLE","REPOSITORY_GOVERNED_PATHS","SOURCE"],"requires_target_repo":true},"capabilities":["CI_FAST_DEEP_LANE_ROUTER","REPOSITORY_GOVERNANCE_BUNDLE"]},{"set_id":"HIGH_ASSURANCE_SET_V1","applies_when":{"risk_classes":["HIGH","CRITICAL"],"operation_types":["INDEPENDENT_REVIEW","REGRESSION_SUITE"],"operation_domains":["STRATEGY_ASSURANCE","REGRESSION_SUITE"]},"capabilities":["QUALIFICATION_FRAMEWORK","QUALIFICATION_RECEIPTS","INDEPENDENT_ASSURANCE","EVIDENCE_RESOLVER_REGISTRY"]},{"set_id":"STRATEGY_EXECUTION_SET_V1","applies_when":{"target_types":["STRATEGY","STRATEGY_SNAPSHOT","STRATEGY_PORTFOLIO","STRATEGY_PROGRESS"],"operation_domains":["STRATEGY_LIFECYCLE","STRATEGY_FACTORY","STRATEGY_EXECUTION","STRATEGY_ASSURANCE"]},"capabilities":["C05_GENERIC_EXECUTION_RELIABILITY"]}]},"adapter_second_llm_call":false,"required_runtime_fields":["operation_code","policy_code","policy_version","policy_sha","policy_payload"],"max_policy_payload_chars":1800,"single_resolution_per_operation":true},"distribution_modes":["DIRECT","ROUTER"],"source_ref":"supabase/migrations/20260930073000_lf_assurance_completeness_legacy_owner_retirement_v1.sql"},{"operation_code":"CREACION_SKILL_LF","required":true,"policy_role":"SOURCE_RESOLUTION","policy_code":"POL-LF-SOURCE-RESOLUTION","policy_version":"v1.4-transversal-supabase-authority-visual-support","policy_sha":"5fab0c7fec2d7cc88fa13a54db8dfd15c8b7e008b381364f69c707a3675aae46","effective_at":"2026-09-10 05:12:03.869191+00","binding_updated_at":null,"policy_payload":{"rules":["CANONICAL_ID_BEFORE_FREE_SEARCH","REGISTERED_ALIAS_ONLY","SOURCE_OF_TRUTH_BEFORE_REPOSITORY_CONTENT","NO_SIMILARITY_BASED_AUTHORITY_INFERENCE","CLASSIFY_SOURCE_FAMILY_BEFORE_HYDRATION","CONTROLLED_FALLBACK_REQUIRES_EVIDENCE","SUPABASE_IS_ONLY_OPERATIONAL_AUTHORITY","GOOGLE_DRIVE_IS_NON_AUTHORITATIVE_STORAGE","GOOGLE_DRIVE_IMAGE_VISUAL_SUPPORT_ALLOWED_WITH_SUPABASE_BINDING","GOOGLE_DOCS_SHEETS_ARE_NOT_OPERATIONAL_SOURCES","EXTERNAL_STORAGE_URL_MUST_NOT_BE_HYDRATED_FOR_OPERATIONAL_AUTHORITY","VISUAL_SUPPORT_CANNOT_DECIDE_STATE_RULES_ROUTING_PERMISSIONS","VISUAL_SUPPORT_REQUIRES_IMAGE_ASSET_AND_SUPABASE_BINDING","TECHNICAL_REPOSITORY_CONTENT_REQUIRES_EXPLICIT_SUPABASE_BINDING"],"scope":"TRANSVERSAL_LF_GOVERNANCE","version":"v1.4-transversal-supabase-authority-visual-support","authority":"SUPABASE","policy_kind":"SOURCE_RESOLUTION_POLICY","resolution_order":["ACT-0001","public.v_lf_fuente_operativa","CANONICAL_ID","REGISTERED_ALIAS","CANONICAL_BINDING","SOURCE_ARTIFACT","CONTROLLED_FALLBACK"],"family_strategies":{"MIGRATION":{"flow":["SUPABASE_LEDGER_VERSION_NAME_STATE","EXACT_GITHUB_MIGRATION_PATH_PR_HEAD","CANONICAL_PARITY_VALIDATOR","BROADER_SEARCH_IF_UNRESOLVED","ZIP_LAST_RESORT_ONLY"],"rules":["SUPABASE_FIRST_MIGRATIONS","NO_ZIP_MIGRATIONS"],"zip_exception_required_fields":["zip_reason","files_needed","direct_routes_attempted","why_direct_failed"]},"EXISTING_ARTIFACT":{"modes":["EVALUATE_EXISTING","REMEDIATE_EXISTING"],"required":["source_artifact_ref","source_image_sha256","source_dimensions"],"on_missing":"FAIL_CLOSED","downstream_authorized":false,"visual_support_source_policy":{"authority":false,"allowed_asset_types":["IMAGE_ASSET"],"requires_supabase_binding":true,"google_drive_image_allowed":true,"may_decide_operational_state":false,"may_support_visual_evaluation":true,"may_supply_rules_or_permissions":false},"remediate_additional_required":["authorized_delta","target_component_id","visual_evidence","acceptance_criteria"]}},"operational_authority_contract":{"github":{"role":"TECHNICAL_IMPLEMENTATION_ARTIFACT","authority":false,"requires_supabase_binding":true},"google_drive":{"role":"STORAGE_OR_VISUAL_SUPPORT","authority":false,"operational_read":false,"visual_support_read":true,"hydrate_for_operational_decision":false,"visual_support_requires_asset_type":"IMAGE_ASSET","visual_support_requires_supabase_binding":true},"authority_system":"SUPABASE","google_docs_sheets":{"role":"STORAGE_OR_HUMAN_MIRROR","authority":false,"operational_read":false,"visual_support_read":false,"hydrate_for_operational_decision":false},"operational_source":"public.v_lf_fuente_operativa","legacy_import_fields":{"role":"LINEAGE_ONLY","authority":false}}},"distribution_modes":["DIRECT","ROUTER"],"source_ref":"supabase://public/lf_policy_versions/POL-LF-SOURCE-RESOLUTION/v1.4-transversal-supabase-authority-visual-support"},{"operation_code":"CREACION_SKILL_LF","required":true,"policy_role":"STATE_MODEL","policy_code":"POL-LF-STATE-MODEL","policy_version":"v2.0-canonical-lifecycle","policy_sha":"f0d039a7a0f5588494c1f31b27a57ed7de8877a2a191bcd205cd38a6d5b495b3","effective_at":"2026-09-14 06:11:17.435429+00","binding_updated_at":null,"policy_payload":{"rules":["LIFECYCLE_STATE_FROM_CANONICAL_CATALOG","SANDBOX_READONLY_AND_IMPACT_ARE_NOT_LIFECYCLE_STATES","LEGACY_STATE_FIELDS_COMPATIBILITY_ONLY","UNKNOWN_STATE_BLOCKS_ACTION"],"scope":"TRANSVERSAL_LF_GOVERNANCE","version":"v2.0-canonical-lifecycle","authority":"SUPABASE","application":"ALL_ROUTER_GOVERNED_ASSET_AND_OPERATION_STATE_DECISIONS","policy_kind":"STATE_MODEL_POLICY","compatibility":{"visibility":"ACCESS_MODE_COMPATIBILITY_NOT_LIFECYCLE","impact_policy":"PERMISSION_GATE_NOT_LIFECYCLE","runtime_state":"EXECUTION_MODE_COMPATIBILITY_NOT_LIFECYCLE","legacy_alias_catalog":"public.cat_estado_normalizacion_lf","strategy_snapshot_status":"NON_AUTHORITATIVE_PROJECTION","operation_registry_status":"NON_AUTHORITATIVE_PROJECTION"},"lifecycle_states":{"STRATEGY_LIFECYCLE":["STRATEGY_PLANNED","STRATEGY_ACTIVE","STRATEGY_CLOSED","STRATEGY_SUPERSEDED"],"OPERATION_LIFECYCLE":["OP_CANDIDATE","OP_OPERATIONAL","OP_RETIRED"]},"canonical_catalog":"lf_ops.estados_catalogo","transition_catalog":"lf_ops.estados_transiciones"},"distribution_modes":["DIRECT","ROUTER"],"source_ref":"supabase://lf_ops/estados_catalogo"}]$snapshot$::jsonb);

CREATE TABLE public.lf_policy_versions(policy_code text,policy_version text,policy_sha text,effective_at timestamptz,superseded_at timestamptz);
INSERT INTO public.lf_policy_versions SELECT * FROM jsonb_populate_recordset(NULL::public.lf_policy_versions,$snapshot$[{"policy_code":"POL-LF-OPERATION-LIFECYCLE","policy_version":"v1.1-operational-closure","policy_sha":"2adb62f8b47a599fd6a6ce2ed1f7b545678b15b0283a07dccdc235bea37e3c00","effective_at":"2026-09-18 05:01:27.771472+00","superseded_at":null},{"policy_code":"POL-LF-POLICY-CONSUMPTION","policy_version":"v1.3-assurance-cutover","policy_sha":"a6bd42d3f6d94c4ae9c16bf1792d26fe85300d038382906f81cca079e77aa22f","effective_at":"2026-09-30 19:01:59.981942+00","superseded_at":null},{"policy_code":"POL-LF-SOURCE-RESOLUTION","policy_version":"v1.4-transversal-supabase-authority-visual-support","policy_sha":"5fab0c7fec2d7cc88fa13a54db8dfd15c8b7e008b381364f69c707a3675aae46","effective_at":"2026-09-10 05:12:03.869191+00","superseded_at":null},{"policy_code":"POL-LF-STATE-MODEL","policy_version":"v2.0-canonical-lifecycle","policy_sha":"f0d039a7a0f5588494c1f31b27a57ed7de8877a2a191bcd205cd38a6d5b495b3","effective_at":"2026-09-14 06:11:17.435429+00","superseded_at":null}]$snapshot$::jsonb);

CREATE TABLE public.lf_profile_handoff_enforcement_v1(operation_code text,enforced boolean);
INSERT INTO public.lf_profile_handoff_enforcement_v1 SELECT * FROM jsonb_populate_recordset(NULL::public.lf_profile_handoff_enforcement_v1,$snapshot$[{"operation_code":"CREACION_SKILL_LF","enforced":false}]$snapshot$::jsonb);

CREATE TABLE public.lf_activos(codigo_activo text,metadata jsonb,archived_at timestamptz,estado_operativo text);
INSERT INTO public.lf_activos SELECT * FROM jsonb_populate_recordset(NULL::public.lf_activos,$snapshot$[{"codigo_activo":"ROUTER_DOWNSTREAM_AUTHORITY","metadata":{"source_kind":"SUPABASE_NATIVE_RECONCILIATION","entry_contract":{"required":true,"guard_code":"ORCHESTRATOR_EXECUTION_GUARD_V1","schema_version":"LF_CAPABILITY_ENTRY_CONTRACT_V1","enforcement_state":"REGISTRY_CUTOVER_REQUIRED","required_entrypoint":"public.fn_lf_capability_bind_from_orchestrator_v1","updated_by_execution_id":"CHATGPT-SUPER-ADMIN-ORCHESTRATOR-ENTRY-GUARD-ASSET-PROJECTION-20260930","direct_new_binding_policy":"BLOCK"},"implementation_asset":"ACT-0001","transversal_inventory":{"gap":"consumer coverage audit remains; ACTUALIZACION_DB_LF is first enforced consumer","class":"ROUTER_ENFORCEMENT","logical_key":"ROUTER_DOWNSTREAM_AUTHORITY","lookup_rule":"ASSET_INVENTORY_FIRST_THEN_CURRENTNESS_THEN_EXPAND_SEARCH","documentation":{"pr":894,"repo":"cristhianlujan/claude-persona-lf-patch","status":"CANONICAL_MERGED_READBACK","main_sha":"4b7e3bf69f472bed27dd971e4724c81af0966b8b","indexed_at":"2026-09-18T01:24:01.388299+00:00","readme_ref":"sandbox/lf_contract_gate_test/transversal_assets/router_downstream_authority/README.md","contract_version":"lf-transversal-readme-contract/v1"},"reconciled_at":"2026-09-17T15:39:23.016023+00:00","schema_version":"TRANSVERSAL_ASSET_INDEX_V1","validation_ids":[4,9,22],"consumers_known":["ACTUALIZACION_DB_LF"],"physical_assets":["ACT-0001","20260917034500_s30_router_ready_downstream_authority_v1","PR871"],"enforcement_mode":"SERVER_BOUND_RECEIPT_PLUS_EFFECT_REVALIDATION","inventory_status":"ACTIVE_SHARED_ENFORCEMENT","logical_asset_only":true,"no_duplicate_engine":true,"discovery_execution_id":"EXEC-S30-TRANSVERSAL-CAPABILITY-DISCOVERY-20260917-001","inventory_execution_id":"EXEC-S30-TRANSVERSAL-CAPABILITY-INVENTORY-20260917-001","source_strategy_snapshot_id":35}},"archived_at":null,"estado_operativo":"ACTIVO"}]$snapshot$::jsonb);

CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_order int,step_id text,status text,evidence_ref text,evidence_payload jsonb,notes text,created_by_execution_id text,primary key(execution_id,step_order));
-- Actual read-only pg_get_functiondef and pg_get_triggerdef from Supabase; no mocked reservation or provenance.
-- MD5 1837873ff152a31db399327dec0f6c11 fn_lf_operation_provenance_guard_v1()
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
-- MD5 311a0377c43c0698ec12826c1a7f6a78 fn_lf_operation_reserve_execution_v1(text,text,text,text,text,text,text,text,text,jsonb)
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
-- MD5 85c1cdb3125dc9ddf2a4089e11d75921 fn_update_lf_operation_contracts_timestamp()
CREATE OR REPLACE FUNCTION public.fn_update_lf_operation_contracts_timestamp()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$ BEGIN NEW.updated_at = NOW(); RETURN NEW; END; $function$;
-- MD5 11b3d3b08f76a0fb1bf4994ad480817a fn_update_lf_operation_execution_timestamp()
CREATE OR REPLACE FUNCTION public.fn_update_lf_operation_execution_timestamp()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$ BEGIN NEW.updated_at = NOW(); RETURN NEW; END; $function$;
-- MD5 0fae16853e248a3df4fa15cca098ed63 fn_update_lf_operation_registry_timestamp()
CREATE OR REPLACE FUNCTION public.fn_update_lf_operation_registry_timestamp()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$ BEGIN NEW.updated_at = NOW(); RETURN NEW; END; $function$;
-- MD5 9b4722962ef69bec2bf05511be6f100e fn_update_lf_operation_step_contracts_timestamp()
CREATE OR REPLACE FUNCTION public.fn_update_lf_operation_step_contracts_timestamp()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$ BEGIN NEW.updated_at = NOW(); RETURN NEW; END; $function$;
-- MD5 0bb23b2e8fa887ee4fbf34c5c634e161 fn_update_lf_operation_step_judge_bindings_timestamp()
CREATE OR REPLACE FUNCTION public.fn_update_lf_operation_step_judge_bindings_timestamp()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$ BEGIN NEW.updated_at = NOW(); RETURN NEW; END; $function$;
-- MD5 e4275adf1e74db917ee88bf23220eede lf_attach_operation_policy_snapshot_v1()
CREATE OR REPLACE FUNCTION public.lf_attach_operation_policy_snapshot_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_required_count integer := 0;
  v_resolved_required_count integer := 0;
  v_snapshots jsonb;
begin
  select
    count(*) filter (where p.required),
    count(*) filter (where p.required and p.policy_sha is not null)
  into v_required_count,v_resolved_required_count
  from public.v_lf_operation_policy_snapshot p
  where p.operation_code=new.operation_code;

  if v_required_count > v_resolved_required_count then
    raise exception 'BLOCK_OPERATION_POLICY_MISSING operation=% required=% resolved=%',
      new.operation_code,v_required_count,v_resolved_required_count;
  end if;

  select jsonb_object_agg(
    p.policy_role,
    case
      when p.binding_updated_at is null then
        jsonb_build_object(
          'policy_code',p.policy_code,
          'policy_version',p.policy_version,
          'policy_sha',p.policy_sha,
          'effective_at',p.effective_at
        )
      else
        jsonb_build_object(
          'policy_code',p.policy_code,
          'policy_version',p.policy_version,
          'policy_sha',p.policy_sha,
          'policy_payload',p.policy_payload,
          'distribution_modes',to_jsonb(p.distribution_modes),
          'effective_at',p.effective_at,
          'source_ref',p.source_ref
        )
    end
  )
  into v_snapshots
  from public.v_lf_operation_policy_snapshot p
  where p.operation_code=new.operation_code
    and p.policy_sha is not null;

  if v_snapshots is not null then
    new.manifest := coalesce(new.manifest,'{}'::jsonb) || jsonb_build_object(
      'operation_policy_snapshots',v_snapshots,
      'operation_policy_snapshot_at',now(),
      'operation_policy_source','SUPABASE'
    );
  end if;

  return new;
end;
$function$;
-- MD5 fc9d5c49bcf7aed2200fe8555a2c5cfc lf_creation_factory_parity_guard_v1(text)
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
-- MD5 ae58eed832144a1ae4dd6b772297e7fe lf_operation_policy_snapshot_guard_v1()
CREATE OR REPLACE FUNCTION public.lf_operation_policy_snapshot_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ DECLARE r record; v_ok boolean; BEGIN IF OLD.manifest ? 'operation_policy_snapshots' AND (OLD.manifest->'operation_policy_snapshots') IS DISTINCT FROM (NEW.manifest->'operation_policy_snapshots') THEN RAISE EXCEPTION 'BLOCK_POLICY_SNAPSHOT_IMMUTABLE execution=% operation=%',NEW.execution_id,NEW.operation_code; END IF; IF NEW.status IS DISTINCT FROM OLD.status AND NOT (NEW.status='ABANDONED' AND OLD.status='IN_PROGRESS' AND NEW.manifest ? 'abandoned_reason') THEN IF NOT (NEW.manifest ? 'operation_policy_snapshots') THEN RAISE EXCEPTION 'BLOCK_OPERATION_POLICY_MISSING execution=% operation=%',NEW.execution_id,NEW.operation_code; END IF; FOR r IN SELECT key AS policy_role,value AS snapshot FROM jsonb_each(NEW.manifest->'operation_policy_snapshots') LOOP SELECT EXISTS(SELECT 1 FROM public.lf_policy_versions p WHERE p.policy_code=r.snapshot->>'policy_code' AND p.policy_version=r.snapshot->>'policy_version' AND p.policy_sha=r.snapshot->>'policy_sha' AND p.effective_at<=OLD.started_at AND (p.superseded_at IS NULL OR p.superseded_at>OLD.started_at)) INTO v_ok; IF NOT v_ok THEN RAISE EXCEPTION 'BLOCK_OPERATION_POLICY_START_SNAPSHOT_INVALID execution=% role=% policy=% version=%',NEW.execution_id,r.policy_role,r.snapshot->>'policy_code',r.snapshot->>'policy_version'; END IF; END LOOP; END IF; RETURN NEW; END $function$;
-- MD5 9315043808128c27b2ab5bb613311f36 lf_prod_enforcement_execution_gate_v01()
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
-- MD5 bc68d86e7b09a253bcbf5e7f957567d8 lf_profile_handoff_required_guard_v1()
CREATE OR REPLACE FUNCTION public.lf_profile_handoff_required_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
declare v_req boolean; v_h jsonb; v_src record; v_snap text; v_exp text;
begin
  select e.enforced into v_req from public.lf_profile_handoff_enforcement_v1 e where e.operation_code=new.operation_code;
  if not coalesce(v_req,false) then return new; end if;
  v_h := new.manifest->'profile_handoff';
  if v_h is null or jsonb_typeof(v_h)<>'object' or nullif(v_h->>'source_execution_id','') is null then
    raise exception 'PROFILE_HANDOFF_REQUIRED: la operacion % escribe y debe venir de un perfil. Falta manifest.profile_handoff.source_execution_id (ejecucion EJECUCION_PERFIL_LF en COMPLETED). Se implementa en: perfil -> retorno al Router -> inicio de esta operacion.', new.operation_code using errcode='P0001';
  end if;
  select e.execution_id,e.operation_code,e.status,e.request_sha256,e.target_code into v_src from public.lf_operation_execution e where e.execution_id=v_h->>'source_execution_id';
  if not found then raise exception 'PROFILE_HANDOFF_SOURCE_NOT_FOUND: la ejecucion de perfil % no existe', v_h->>'source_execution_id' using errcode='P0001'; end if;
  if v_src.operation_code<>'EJECUCION_PERFIL_LF' then raise exception 'PROFILE_HANDOFF_SOURCE_NOT_PROFILE_EXECUTION: % es % y no una ejecucion de perfil', v_src.execution_id, v_src.operation_code using errcode='P0001'; end if;
  if v_src.status='IN_PROGRESS' and exists(select 1 from public.lf_skill_invocation_v1 i where i.skill_run_id=v_h->>'skill_run_id' and i.parent_execution_id=v_src.execution_id and i.child_execution_id=new.execution_id and i.status='COMPLETED') then
    null; -- hijo creado por el invocador universal mientras el perfil padre sigue en curso
  elsif v_src.status<>'COMPLETED' then raise exception 'PROFILE_HANDOFF_SOURCE_NOT_COMPLETED: la ejecucion de perfil % esta en % (debe estar COMPLETED)', v_src.execution_id, v_src.status using errcode='P0001'; end if;
  if not exists(select 1 from public.lf_profile_write_authority_v1 a where a.profile_code=v_src.target_code and a.operation_code=new.operation_code and a.status='ACTIVE') then raise exception 'PROFILE_NOT_AUTHORIZED_FOR_OPERATION: el perfil % no tiene autoridad para %. Se declara en lf_profile_write_authority_v1', v_src.target_code, new.operation_code using errcode='P0001'; end if;
  if new.request_sha256 is not null and v_src.request_sha256 is distinct from new.request_sha256 then raise exception 'PROFILE_HANDOFF_REQUEST_MISMATCH: el pedido de esta operacion no es el que analizo el perfil' using errcode='P0001'; end if;
  v_snap := public.lf_asset_snapshot_sha_v1(new.target_type,new.target_code);
  if v_snap is not null then
    v_exp := v_h->>'analysis_snapshot_sha256';
    if v_exp is null then raise exception 'PROFILE_HANDOFF_SNAPSHOT_MISSING: el perfil debe registrar analysis_snapshot_sha256 del activo % %', new.target_type,new.target_code using errcode='P0001'; end if;
    if v_exp<>v_snap then raise exception 'PROFILE_ANALYSIS_STALE: el activo % % cambio despues del analisis del perfil; repetir el analisis', new.target_type,new.target_code using errcode='P0001'; end if;
  end if;
  return new;
end $function$;
-- MD5 3b86f2c672f280d7d23985ddf95fdb43 lf_router_downstream_authority_consumer_v1(text)
CREATE OR REPLACE FUNCTION public.lf_router_downstream_authority_consumer_v1(p_operation_code text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  select coalesce(
    (
      select case
        when jsonb_typeof(a.metadata #> '{transversal_inventory,consumers_known}')='array'
        then (a.metadata #> '{transversal_inventory,consumers_known}') ? p_operation_code
        when jsonb_typeof(a.metadata #> '{transversal_inventory,consumers_known}')='string'
        then (a.metadata #>> '{transversal_inventory,consumers_known}')=p_operation_code
        else false
      end
      from public.lf_activos a
      where a.codigo_activo='ROUTER_DOWNSTREAM_AUTHORITY'
        and a.archived_at is null
        and a.estado_operativo='ACTIVO'
      limit 1
    ),
    false
  );
$function$;
-- MD5 d08a526a243ff6466f017c94594cf1b1 lf_router_downstream_authority_execution_insert_v1()
CREATE OR REPLACE FUNCTION public.lf_router_downstream_authority_execution_insert_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
declare
  v_auth jsonb;
begin
  if public.lf_router_downstream_authority_consumer_v1(new.operation_code) then
    v_auth := public.lf_router_downstream_authority_build_v1(
      new.execution_id,new.operation_code,new.target_type,new.target_code,new.target_repo,new.target_path
    );
    if coalesce((v_auth->>'valid')::boolean,false) is not true then
      raise exception 'ROUTER_DOWNSTREAM_AUTHORITY_INSERT_BLOCKED:%',coalesce(v_auth->>'code','UNKNOWN');
    end if;
    new.manifest := (coalesce(new.manifest,'{}'::jsonb) - 'router_authority_receipt')
      || jsonb_build_object('router_authority_receipt',v_auth->'receipt');
  else
    new.manifest := coalesce(new.manifest,'{}'::jsonb) - 'router_authority_receipt';
  end if;
  return new;
end;
$function$;
-- MD5 dd9d4f5988200af73fcbec4b96696665 lf_router_downstream_authority_execution_update_guard_v1()
CREATE OR REPLACE FUNCTION public.lf_router_downstream_authority_execution_update_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
begin
  if old.manifest ? 'router_authority_receipt' then
    if new.execution_id is distinct from old.execution_id
       or new.operation_code is distinct from old.operation_code
       or new.target_type is distinct from old.target_type
       or new.target_code is distinct from old.target_code
       or new.target_repo is distinct from old.target_repo
       or new.target_path is distinct from old.target_path then
      raise exception 'ROUTER_DOWNSTREAM_AUTHORITY_EXECUTION_IDENTITY_IMMUTABLE';
    end if;
    if new.manifest->'router_authority_receipt'
       is distinct from old.manifest->'router_authority_receipt' then
      raise exception 'ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_IMMUTABLE';
    end if;
  end if;
  return new;
end;
$function$;
DO $verify$ BEGIN
 IF md5(pg_get_functiondef('public.fn_lf_operation_provenance_guard_v1()'::regprocedure)) IS DISTINCT FROM '1837873ff152a31db399327dec0f6c11' THEN RAISE EXCEPTION 'V08_FIXTURE_FUNCTION_DRIFT fn_lf_operation_provenance_guard_v1'; END IF;
 IF md5(pg_get_functiondef('public.fn_lf_operation_reserve_execution_v1(text,text,text,text,text,text,text,text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '311a0377c43c0698ec12826c1a7f6a78' THEN RAISE EXCEPTION 'V08_FIXTURE_FUNCTION_DRIFT fn_lf_operation_reserve_execution_v1'; END IF;
 IF md5(pg_get_functiondef('public.fn_update_lf_operation_contracts_timestamp()'::regprocedure)) IS DISTINCT FROM '85c1cdb3125dc9ddf2a4089e11d75921' THEN RAISE EXCEPTION 'V08_FIXTURE_FUNCTION_DRIFT fn_update_lf_operation_contracts_timestamp'; END IF;
 IF md5(pg_get_functiondef('public.fn_update_lf_operation_execution_timestamp()'::regprocedure)) IS DISTINCT FROM '11b3d3b08f76a0fb1bf4994ad480817a' THEN RAISE EXCEPTION 'V08_FIXTURE_FUNCTION_DRIFT fn_update_lf_operation_execution_timestamp'; END IF;
 IF md5(pg_get_functiondef('public.fn_update_lf_operation_registry_timestamp()'::regprocedure)) IS DISTINCT FROM '0fae16853e248a3df4fa15cca098ed63' THEN RAISE EXCEPTION 'V08_FIXTURE_FUNCTION_DRIFT fn_update_lf_operation_registry_timestamp'; END IF;
 IF md5(pg_get_functiondef('public.fn_update_lf_operation_step_contracts_timestamp()'::regprocedure)) IS DISTINCT FROM '9b4722962ef69bec2bf05511be6f100e' THEN RAISE EXCEPTION 'V08_FIXTURE_FUNCTION_DRIFT fn_update_lf_operation_step_contracts_timestamp'; END IF;
 IF md5(pg_get_functiondef('public.fn_update_lf_operation_step_judge_bindings_timestamp()'::regprocedure)) IS DISTINCT FROM '0bb23b2e8fa887ee4fbf34c5c634e161' THEN RAISE EXCEPTION 'V08_FIXTURE_FUNCTION_DRIFT fn_update_lf_operation_step_judge_bindings_timestamp'; END IF;
 IF md5(pg_get_functiondef('public.lf_attach_operation_policy_snapshot_v1()'::regprocedure)) IS DISTINCT FROM 'e4275adf1e74db917ee88bf23220eede' THEN RAISE EXCEPTION 'V08_FIXTURE_FUNCTION_DRIFT lf_attach_operation_policy_snapshot_v1'; END IF;
 IF md5(pg_get_functiondef('public.lf_creation_factory_parity_guard_v1(text)'::regprocedure)) IS DISTINCT FROM 'fc9d5c49bcf7aed2200fe8555a2c5cfc' THEN RAISE EXCEPTION 'V08_FIXTURE_FUNCTION_DRIFT lf_creation_factory_parity_guard_v1'; END IF;
 IF md5(pg_get_functiondef('public.lf_operation_policy_snapshot_guard_v1()'::regprocedure)) IS DISTINCT FROM 'ae58eed832144a1ae4dd6b772297e7fe' THEN RAISE EXCEPTION 'V08_FIXTURE_FUNCTION_DRIFT lf_operation_policy_snapshot_guard_v1'; END IF;
 IF md5(pg_get_functiondef('public.lf_prod_enforcement_execution_gate_v01()'::regprocedure)) IS DISTINCT FROM '9315043808128c27b2ab5bb613311f36' THEN RAISE EXCEPTION 'V08_FIXTURE_FUNCTION_DRIFT lf_prod_enforcement_execution_gate_v01'; END IF;
 IF md5(pg_get_functiondef('public.lf_profile_handoff_required_guard_v1()'::regprocedure)) IS DISTINCT FROM 'bc68d86e7b09a253bcbf5e7f957567d8' THEN RAISE EXCEPTION 'V08_FIXTURE_FUNCTION_DRIFT lf_profile_handoff_required_guard_v1'; END IF;
 IF md5(pg_get_functiondef('public.lf_router_downstream_authority_consumer_v1(text)'::regprocedure)) IS DISTINCT FROM '3b86f2c672f280d7d23985ddf95fdb43' THEN RAISE EXCEPTION 'V08_FIXTURE_FUNCTION_DRIFT lf_router_downstream_authority_consumer_v1'; END IF;
 IF md5(pg_get_functiondef('public.lf_router_downstream_authority_execution_insert_v1()'::regprocedure)) IS DISTINCT FROM 'd08a526a243ff6466f017c94594cf1b1' THEN RAISE EXCEPTION 'V08_FIXTURE_FUNCTION_DRIFT lf_router_downstream_authority_execution_insert_v1'; END IF;
 IF md5(pg_get_functiondef('public.lf_router_downstream_authority_execution_update_guard_v1()'::regprocedure)) IS DISTINCT FROM 'dd9d4f5988200af73fcbec4b96696665' THEN RAISE EXCEPTION 'V08_FIXTURE_FUNCTION_DRIFT lf_router_downstream_authority_execution_update_guard_v1'; END IF;
END $verify$;
CREATE TRIGGER trg_lf_operation_contracts_timestamp BEFORE UPDATE ON public.lf_operation_contracts FOR EACH ROW EXECUTE FUNCTION public.fn_update_lf_operation_contracts_timestamp();
CREATE TRIGGER trg_lf_operation_registry_provenance_guard_v1 BEFORE INSERT OR UPDATE OF operation_code, created_by_execution_id, updated_by_execution_id ON public.lf_operation_registry FOR EACH ROW EXECUTE FUNCTION public.fn_lf_operation_provenance_guard_v1();
CREATE TRIGGER trg_lf_operation_registry_timestamp BEFORE UPDATE ON public.lf_operation_registry FOR EACH ROW EXECUTE FUNCTION public.fn_update_lf_operation_registry_timestamp();
CREATE TRIGGER trg_lf_operation_step_contracts_provenance_guard_v1 BEFORE INSERT OR UPDATE OF operation_code, created_by_execution_id, updated_by_execution_id ON public.lf_operation_step_contracts FOR EACH ROW EXECUTE FUNCTION public.fn_lf_operation_provenance_guard_v1();
CREATE TRIGGER trg_lf_operation_step_contracts_timestamp BEFORE UPDATE ON public.lf_operation_step_contracts FOR EACH ROW EXECUTE FUNCTION public.fn_update_lf_operation_step_contracts_timestamp();
CREATE TRIGGER trg_lf_operation_step_judge_bindings_provenance_guard_v1 BEFORE INSERT OR UPDATE OF operation_code, created_by_execution_id, updated_by_execution_id ON public.lf_operation_step_judge_bindings FOR EACH ROW EXECUTE FUNCTION public.fn_lf_operation_provenance_guard_v1();
CREATE TRIGGER trg_lf_operation_step_judge_bindings_timestamp BEFORE UPDATE ON public.lf_operation_step_judge_bindings FOR EACH ROW EXECUTE FUNCTION public.fn_update_lf_operation_step_judge_bindings_timestamp();

-- LIVE MD5 cf6ff460bd29d21d5e0e68cb4a1dbe6b
CREATE OR REPLACE FUNCTION public.fn_update_lf_operation_steps_timestamp()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$ BEGIN NEW.updated_at = NOW(); RETURN NEW; END; $function$;

-- LIVE MD5 e44ff6aa09f0a9f2f23e4bd7f42d7677
CREATE OR REPLACE FUNCTION public.lf_creation_factory_reconcile_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  e public.lf_operation_execution%rowtype;
  v_parity jsonb;
begin
  select * into e
  from public.lf_operation_execution
  where execution_id=p_execution_id
  for update;

  if not found
     or e.operation_code not in ('CREACION_CARD_LF','CREACION_SKILL_LF')
     or e.status<>'IN_PROGRESS' then
    return jsonb_build_object('valid',false,'code','CREATION_FACTORY_RECONCILE_EXECUTION_INVALID');
  end if;

  if e.operation_code='CREACION_SKILL_LF' then
    update public.lf_operation_steps
    set execution_order = case step_id
      when 'init_execution' then 0
      when 'router' then 10
      when 'operational_source' then 20
      when 'creator_asset' then 30
      when 'repo_matrix_read' then 40
      when 'contract_read' then 50
      when 'repo_inventory_full' then 60
      when 'destination_validate' then 70
      when 'intake' then 80
      when 'duplicate_check' then 90
      when 'classification' then 100
      when 'generic_vs_specific' then 110
      when 'research_pack' then 120
      when 'research_to_rules_matrix' then 130
      when 'decision_matrix' then 140
      when 'canonical_design' then 150
      when 'operational_evidence_pack_check' then 160
      when 'step_depth_validation' then 170
      when 'pack_internal_depth_validation' then 180
      when 'examples_depth_validation' then 190
      when 'evals_depth_validation' then 200
      when 'judge_depth_validation' then 210
      when 'schema_depth_validation' then 220
      when 'output_modes_validation' then 230
      when 'blocking_overrides_validation' then 240
      when 'completeness' then 250
      when 'compatibility' then 260
      when 'rubric' then 270
      when 'sandbox' then 280
      when 'manifest' then 290
      when 'rule_trace' then 300
      when 'partial_scope_guard' then 310
      when 'pre_write_execution_binding_gate' then 320
      when 'github_write' then 330
      when 'github_readback' then 340
      when 'evidence_log' then 350
      when 'contract_judge' then 360
      when 'close' then 370
      when 'report_output' then 380
      else execution_order
    end,
    updated_at=now(),
    updated_by_execution_id=p_execution_id
    where operation_code='CREACION_SKILL_LF' and active is true;

    insert into public.lf_operation_steps(
      operation_code,step_order,step_id,required,evidence_required,source_path,source_sha,active,
      execution_order,created_by_execution_id,updated_by_execution_id
    )
    select
      'CREACION_SKILL_LF',38,'partial_scope_guard',true,
      'complete_operation_scope_confirmed_or_blocked',
      'gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml',
      '1012a6ce037bfb5540a87c5706960e6465244df2',
      true,310,p_execution_id,p_execution_id
    where not exists (
      select 1 from public.lf_operation_steps
      where operation_code='CREACION_SKILL_LF' and step_id='partial_scope_guard'
    );

    update public.lf_operation_steps
    set source_path='gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml',
        source_sha='1012a6ce037bfb5540a87c5706960e6465244df2',
        updated_at=now(),
        updated_by_execution_id=p_execution_id
    where operation_code='CREACION_SKILL_LF'
      and step_id in (
        'canonical_design','operational_evidence_pack_check','completeness','compatibility','rubric','sandbox',
        'manifest','rule_trace','partial_scope_guard','pre_write_execution_binding_gate','github_write',
        'github_readback','evidence_log','step_depth_validation','pack_internal_depth_validation',
        'examples_depth_validation','evals_depth_validation','judge_depth_validation','schema_depth_validation',
        'output_modes_validation','blocking_overrides_validation','contract_judge','close','report_output'
      );

    insert into public.lf_operation_step_contracts(
      operation_code,step_id,step_order,execution_order,contract_code,purpose,input_required,resolver_ref,
      output_payload,pass_condition,block_condition,blocking_code,mini_judge_code,required_evidence_keys,
      next_if_pass,next_if_blocked,status,notes,created_by_execution_id,updated_by_execution_id
    )
    select
      'CREACION_SKILL_LF','partial_scope_guard',38,310,
      'CONTRACT_CREACION_SKILL_LF_PARTIAL_SCOPE_GUARD_V1',
      'Bloquear cualquier intento de ejecutar o cerrar sólo una fracción del protocolo obligatorio de creación de Skill.',
      '["skill_request_packet","operation_steps","complete_operation_scope_confirmed_or_blocked"]'::jsonb,
      'public.lf_operation_step_judge_bindings + public.lf_operation_judges',
      '{"step_result":"PASS|BLOCKED","blocking_codes":[],"complete_operation_scope_confirmed_or_blocked":true}'::jsonb,
      '{"must_have_evidence":"complete_operation_scope_confirmed_or_blocked","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true}'::jsonb,
      '{"scope_bypass":true,"generic_payload":true,"missing_evidence":"complete_operation_scope_confirmed_or_blocked","invented_source_or_destination":true}'::jsonb,
      'BLOCKED_PARTIAL_SCOPE_GUARD_NOT_CLEAN',
      'MINI_JUDGE_CREACION_SKILL_LF_PARTIAL_SCOPE_GUARD_V1',
      '["complete_operation_scope_confirmed_or_blocked","step_result","blocking_codes"]'::jsonb,
      'NEXT_BY_EXECUTION_ORDER','RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG','ACTIVE',
      'Materialized from governed Skill v0.7 source; no parallel runtime.',
      p_execution_id,p_execution_id
    where not exists (
      select 1 from public.lf_operation_step_contracts
      where operation_code='CREACION_SKILL_LF' and step_id='partial_scope_guard'
    );

    update public.lf_operation_step_contracts c
    set execution_order=s.execution_order,
        step_order=s.step_order,
        updated_at=now(),
        updated_by_execution_id=p_execution_id
    from public.lf_operation_steps s
    where c.operation_code='CREACION_SKILL_LF'
      and s.operation_code=c.operation_code
      and s.step_id=c.step_id
      and c.status='ACTIVE';

    update public.lf_operation_registry
    set version='v0.7',
        notes=case
          when coalesce(notes,'') like '%CREATION_FACTORY_PARITY_REPAIR_V1%' then notes
          else coalesce(notes,'')||' | CREATION_FACTORY_PARITY_REPAIR_V1: source-authoritative execution order restored; partial-scope guard restored; judge/binding parity enforced by common guard.'
        end,
        updated_at=now(),
        updated_by_execution_id=p_execution_id
    where operation_code='CREACION_SKILL_LF';

    update public.lf_operation_contracts
    set contract_sha='22d856068c9a35435c06cb5f6e238790d343462e',
        updated_at=now(),
        updated_by_execution_id=p_execution_id
    where operation_code='CREACION_SKILL_LF'
      and contract_code='CONTRATO_SKILL_LF';

    update public.lf_operation_step_contracts
    set required_evidence_keys='["execution_binding_verified","write_plan","write_plan_hash","step_result","blocking_codes"]'::jsonb,
        notes=coalesce(notes,'')||' | CREATION_FACTORY_PARITY_REPAIR_V1: pre-write now binds exact write_plan + hash.',
        updated_at=now(),
        updated_by_execution_id=p_execution_id
    where operation_code='CREACION_SKILL_LF'
      and step_id='pre_write_execution_binding_gate'
      and status='ACTIVE';

    update public.lf_operation_step_judge_bindings
    set required_evidence_keys='["execution_binding_verified","write_plan","write_plan_hash","step_result","blocking_codes"]'::jsonb,
        updated_at=now(),
        updated_by_execution_id=p_execution_id
    where operation_code='CREACION_SKILL_LF'
      and step_id='pre_write_execution_binding_gate'
      and status='ACTIVE_ENFORCEMENT';

    update public.lf_operation_step_contracts
    set required_evidence_keys='["repo","branch","written_files","commit_sha","partial_write_detected","write_plan_hash","blocking_codes"]'::jsonb,
        notes=coalesce(notes,'')||' | CREATION_FACTORY_PARITY_REPAIR_V1: write must match bound write_plan.',
        updated_at=now(),
        updated_by_execution_id=p_execution_id
    where operation_code='CREACION_SKILL_LF'
      and step_id='github_write'
      and status='ACTIVE';

    update public.lf_operation_step_contracts
    set required_evidence_keys='["repo","branch","readback_files","sha_match_status","files_count","commit_sha","write_plan_hash","blocking_codes"]'::jsonb,
        notes=coalesce(notes,'')||' | CREATION_FACTORY_PARITY_REPAIR_V1: readback must match exact write receipt.',
        updated_at=now(),
        updated_by_execution_id=p_execution_id
    where operation_code='CREACION_SKILL_LF'
      and step_id='github_readback'
      and status='ACTIVE';
  end if;

  insert into public.lf_operation_judges(
    operation_code,judge_code,judge_path,judge_sha,pass_if,fail_if,result_values,status,
    created_by_execution_id,updated_by_execution_id
  )
  select
    c.operation_code,
    c.mini_judge_code,
    'supabase://public/lf_operation_step_contracts/'||c.operation_code||'/'||c.step_id,
    c.contract_code,
    case
      when jsonb_typeof(c.pass_condition)='object'
        and jsonb_typeof(c.pass_condition->'pass_minimum')='array'
        then c.pass_condition->'pass_minimum'
      else '{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true}'::jsonb
    end,
    case
      when jsonb_typeof(c.block_condition)='object'
        and not exists (
          select 1 from jsonb_each(c.block_condition) x where jsonb_typeof(x.value)<>'boolean'
        )
        then c.block_condition || '{"step_contract_missing":true,"required_evidence_missing":true}'::jsonb
      else c.block_condition
    end,
    jsonb_build_object(
      'pass','STEP_CLEAN_PASS',
      'return','RETURN_TO_WORKER_FOR_SELF_REPAIR',
      'blocked',coalesce(nullif(c.blocking_code,''),'BLOCKED_STEP_NOT_CLEAN')
    ),
    'ACTIVE_ENFORCEMENT',p_execution_id,p_execution_id
  from public.lf_operation_step_contracts c
  join public.lf_operation_steps s
    on s.operation_code=c.operation_code and s.step_id=c.step_id and s.step_order=c.step_order
  where c.operation_code=e.operation_code
    and c.status='ACTIVE'
    and s.active is true
    and c.mini_judge_code is not null
    and not exists (
      select 1 from public.lf_operation_judges j
      where j.operation_code=c.operation_code and j.judge_code=c.mini_judge_code
    );

  insert into public.lf_operation_step_judge_bindings(
    operation_code,step_order,step_id,judge_code,clean_result_value,blocked_result_value,
    return_result_value,required_evidence_keys,status,created_by_execution_id,updated_by_execution_id
  )
  select
    c.operation_code,c.step_order,c.step_id,c.mini_judge_code,
    'STEP_CLEAN_PASS',
    coalesce(nullif(c.blocking_code,''),'BLOCKED_STEP_NOT_CLEAN'),
    'RETURN_TO_WORKER_FOR_SELF_REPAIR',
    c.required_evidence_keys,
    'ACTIVE_ENFORCEMENT',p_execution_id,p_execution_id
  from public.lf_operation_step_contracts c
  join public.lf_operation_steps s
    on s.operation_code=c.operation_code and s.step_id=c.step_id and s.step_order=c.step_order
  join public.lf_operation_judges j
    on j.operation_code=c.operation_code and j.judge_code=c.mini_judge_code
  where c.operation_code=e.operation_code
    and c.status='ACTIVE'
    and s.active is true
    and j.status='ACTIVE_ENFORCEMENT'
    and not exists (
      select 1 from public.lf_operation_step_judge_bindings b
      where b.operation_code=c.operation_code and b.step_order=c.step_order and b.step_id=c.step_id
    );

  v_parity:=public.lf_creation_factory_parity_guard_v1(e.operation_code);
  return v_parity||jsonb_build_object('reconciled_by_execution_id',p_execution_id);
end
$function$;

-- LIVE MD5 1bc1c36944443a119b8ecb1c49a4b945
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

-- LIVE MD5 52b5b34babb632fd551cc313c04b3f62
CREATE OR REPLACE FUNCTION public.lf_reserve_creation_factory_execution_v1(p_execution_id text, p_operation_code text, p_target_code text, p_idempotency_key text, p_request_sha256 text, p_actor_execution_id text, p_target_repo text DEFAULT NULL::text, p_target_path text DEFAULT NULL::text, p_manifest jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  v_target_type text;
  v_result jsonb;
  v_reconcile jsonb;
  v_init public.lf_operation_steps%rowtype;
  v_binding public.lf_operation_step_judge_bindings%rowtype;
begin
  select applies_to_asset_type into v_target_type
  from public.lf_operation_registry
  where operation_code=p_operation_code
    and operation_type='CREATION_PROTOCOL'
    and status in ('PRODUCCION_CONTROLADA_READ_ONLY','CANDIDATO_READ_ONLY');

  if v_target_type is null or p_operation_code not in ('CREACION_CARD_LF','CREACION_SKILL_LF') then
    return jsonb_build_object('result','BLOCKED','code','CREATION_FACTORY_OPERATION_NOT_ADMITTED');
  end if;

  v_result:=public.fn_lf_operation_reserve_execution_v1(
    p_execution_id,p_operation_code,v_target_type,p_target_code,p_idempotency_key,p_request_sha256,
    p_actor_execution_id,p_target_repo,p_target_path,
    coalesce(p_manifest,'{}'::jsonb)||jsonb_build_object(
      'creation_factory_guard','CREATION_FACTORY_PARITY_REPAIR_V1',
      'runtime_enabled',false,
      'production_impact',false,
      'automatic_impact','BLOQUEADO'
    )
  );

  if v_result->>'status'<>'IN_PROGRESS' then
    return v_result;
  end if;

  v_reconcile:=public.lf_creation_factory_reconcile_v1(p_execution_id);
  if coalesce((v_reconcile->>'valid')::boolean,false) is not true then
    return v_result||jsonb_build_object(
      'dispatch_permitted',false,
      'code','CREATION_FACTORY_RECONCILIATION_FAILED',
      'factory_parity',v_reconcile
    );
  end if;

  select * into v_init from public.lf_operation_steps
  where operation_code=p_operation_code and step_id='init_execution' and active is true;

  if v_init.step_id is not null then
    select * into v_binding from public.lf_operation_step_judge_bindings
    where operation_code=p_operation_code and step_id='init_execution'
      and step_order=v_init.step_order and status='ACTIVE_ENFORCEMENT';

    insert into public.lf_operation_execution_steps(
      execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id
    )
    select
      p_execution_id,v_init.step_order,'init_execution',v_binding.clean_result_value,
      'supabase://public/lf_operation_execution/'||p_execution_id,
      jsonb_build_object(
        'execution_row_created',true,
        'execution_id',p_execution_id,
        'operation_code',p_operation_code,
        'target_type',v_target_type,
        'status','IN_PROGRESS',
        'step_result',v_binding.clean_result_value,
        'blocking_codes','[]'::jsonb,
        'blocking_findings','[]'::jsonb,
        'return_to_worker_reasons','[]'::jsonb,
        'assertions_checked',jsonb_build_array(
          'execution_row_created','operation_code_exact','target_type_skill','status_in_progress'
        ),
        'hard_fails_checked','[]'::jsonb,
        'recorded_by_rpc','lf_reserve_creation_factory_execution_v1'
      ),
      'Server-derived init_execution for governed creation factory.',
      p_execution_id
    where not exists (
      select 1 from public.lf_operation_execution_steps
      where execution_id=p_execution_id and step_id='init_execution'
    );
  end if;

  return v_result||jsonb_build_object('factory_parity',v_reconcile,'target_type',v_target_type);
end
$function$;
DO $fp$ BEGIN
IF md5(pg_get_functiondef('public.fn_update_lf_operation_steps_timestamp()'::regprocedure)) IS DISTINCT FROM 'cf6ff460bd29d21d5e0e68cb4a1dbe6b' THEN RAISE EXCEPTION 'SC08_FIXTURE_FUNCTION_DRIFT fn_update_lf_operation_steps_timestamp'; END IF;
IF md5(pg_get_functiondef('public.lf_creation_factory_reconcile_v1(text)'::regprocedure)) IS DISTINCT FROM 'e44ff6aa09f0a9f2f23e4bd7f42d7677' THEN RAISE EXCEPTION 'SC08_FIXTURE_FUNCTION_DRIFT lf_creation_factory_reconcile_v1'; END IF;
IF md5(pg_get_functiondef('public.lf_prod_enforcement_step_gate_v01()'::regprocedure)) IS DISTINCT FROM '1bc1c36944443a119b8ecb1c49a4b945' THEN RAISE EXCEPTION 'SC08_FIXTURE_FUNCTION_DRIFT lf_prod_enforcement_step_gate_v01'; END IF;
IF md5(pg_get_functiondef('public.lf_reserve_creation_factory_execution_v1(text,text,text,text,text,text,text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '52b5b34babb632fd551cc313c04b3f62' THEN RAISE EXCEPTION 'SC08_FIXTURE_FUNCTION_DRIFT lf_reserve_creation_factory_execution_v1'; END IF;
END $fp$;
-- Historical readback is a fixture for checking registered source provenance, never a new authority.
INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_type,target_code,manifest) SELECT execution_id,operation_code,status,target_type,target_code,manifest FROM jsonb_populate_recordset(NULL::public.lf_operation_execution,$historical$[{"execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","operation_code":"CREACION_SKILL_LF","status":"COMPLETED","target_type":"SKILL","target_code":"SKILL_CREATOR_V08_CONTRACT_REGISTRATION","manifest":{"runtime_enabled":false,"bindings_updated":9,"governance_scope":"SKILL_CREATOR_V08_CONTRACT_REGISTRATION","contracts_updated":9,"governance_target":"CREACION_SKILL_LF","no_asset_creation":true,"registration_result":"CONTRACT_METADATA_REGISTERED","source_contract_sha":"82ac476c854cdd9af4de056cac4e751f1b7b0d4a","activation_authorized":false,"factory_parity_result":{"valid":true,"verdict":"PASS","active_steps":39,"operation_code":"CREACION_SKILL_LF","judge_exact_steps":39,"binding_exact_steps":39,"contract_exact_steps":39,"missing_or_ambiguous":[]},"governance_repair_only":true,"operation_policy_source":"SUPABASE","governance_registration_pr":"5085","operation_policy_snapshots":{"STATE_MODEL":{"policy_sha":"f0d039a7a0f5588494c1f31b27a57ed7de8877a2a191bcd205cd38a6d5b495b3","policy_code":"POL-LF-STATE-MODEL","effective_at":"2026-09-14T06:11:17.435429+00:00","policy_version":"v2.0-canonical-lifecycle"},"SOURCE_RESOLUTION":{"policy_sha":"5fab0c7fec2d7cc88fa13a54db8dfd15c8b7e008b381364f69c707a3675aae46","policy_code":"POL-LF-SOURCE-RESOLUTION","effective_at":"2026-09-10T05:12:03.869191+00:00","policy_version":"v1.4-transversal-supabase-authority-visual-support"},"POLICY_CONSUMPTION":{"policy_sha":"a6bd42d3f6d94c4ae9c16bf1792d26fe85300d038382906f81cca079e77aa22f","policy_code":"POL-LF-POLICY-CONSUMPTION","effective_at":"2026-09-30T19:01:59.981942+00:00","policy_version":"v1.3-assurance-cutover"},"GOVERNANCE_LIFECYCLE":{"policy_sha":"2adb62f8b47a599fd6a6ce2ed1f7b545678b15b0283a07dccdc235bea37e3c00","source_ref":"supabase/migrations/20260918050500_lf_s30_github_contract_gate_transversal_closure_v1.sql","policy_code":"POL-LF-OPERATION-LIFECYCLE","effective_at":"2026-09-18T05:01:27.771472+00:00","policy_payload":{"rules":["FAIL_CLOSED_IF_ANY_REQUIRED_LIFECYCLE_LAYER_MISSING","NO_AUTHORITY_INFERENCE_FROM_SINGLE_STATE_DIMENSION","CANONICAL_OPERATION_CODE_BEFORE_FREE_SEARCH","READBACK_REQUIRED_BEFORE_CLOSE","NO_BINDING_OR_MASSIFICATION_WITHOUT_QUALITY_PERFORMANCE_GOVERNANCE_PASS","TRANSVERSAL_ASSET_MUST_BE_ACTIVE_BEFORE_PASS_CLOSED","TRANSVERSAL_README_MUST_BE_INDEXED_BEFORE_PASS_CLOSED","BIDIRECTIONAL_ASSET_README_READBACK_REQUIRED_BEFORE_CLOSE"],"scope":"TRANSVERSAL_LF_GOVERNANCE","version":"v1.1-operational-closure","authority":"ACT-0001_SUPABASE","principle":"DETERMINISTIC_FIRST_LLM_LAST","policy_kind":"OPERATION_LIFECYCLE_POLICY","minimum_lifecycle":["CURRENT_OPERATION_REGISTRY","ACTIVE_ROUTER_MAPPING","ACTIVE_ENFORCEMENT_CONTRACT","ACTIVE_STEP_CONTRACT"],"closure_requirements":{"validator":"sandbox/lf_contract_gate_test/transversal_asset_readme/validate_active_shared_readmes_v1.py","readme_index":"sandbox/lf_contract_gate_test/transversal_assets/README.md","asset_registry":"public.lf_activos","readme_contract":"lf-transversal-readme-contract/v2","required_readback":true,"required_asset_state":"ACTIVO","transversal_inventory_status":"ACTIVE_SHARED_ENFORCEMENT"}},"policy_version":"v1.1-operational-closure","distribution_modes":["DIRECT","ROUTER"]}},"governance_transport_run_id":"47605910428","operation_policy_snapshot_at":"2026-12-06T03:59:37.308349+00:00","governance_transport_head_sha":"dfd5576c2d7574146700c9c1bf882731d0dfa990","governance_transport_operation":"ACTUALIZACION_DB_LF","governance_transport_target_path":"supabase/migrations/20261206024900_lf_creation_skill_contract_v08.sql","governance_transport_execution_id":"EXEC-DB-TRAIN-PR5085-20261206024900-R47605910428","governance_transport_router_fingerprint":"ec6820113f4d257957cf3b595e32717b9a5119a3a4c363f330a20e875c5fae20"}}]$historical$::jsonb);

SAVEPOINT missing_train;
\set ON_ERROR_STOP off
\i :migration_path
\set observed_state :SQLSTATE
\set ON_ERROR_STOP on
ROLLBACK TO SAVEPOINT missing_train;
SELECT :'observed_state' IN ('P0001','25P02') AS expected_rejection \gset
\if :expected_rejection
  \echo 'PASS SC08_MISSING_TRAIN'
\else
  SELECT 1/0;
\endif
INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_type,target_code,target_repo,target_path,manifest)
SELECT e,'ACTUALIZACION_DB_LF','IN_PROGRESS','MIGRATION',c,'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||c||'.sql',
jsonb_build_object('producer','lf-migration-merge-train','pr',0,'train_run_id','0','router_authority_receipt',jsonb_build_object('schema_version','LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1','producer_ref','public.lf_router_operation_catalog_match_v1','router','ACT-0001','operation_code','ACTUALIZACION_DB_LF','action_code','UPDATE','execution_id',e,'target_repo','cristhianlujan/claude-persona-lf-patch','target_code',c,'target_type','MIGRATION','target_path','supabase/migrations/'||c||'.sql','route_eligibility_only',true,'fingerprint_sha256',repeat('a',64)))
FROM (SELECT :'migration_code' c,concat('EXEC-DB-TRAIN-PR0-',left(:'migration_code',14),'-R0') e) f;

-- Existing SC08 Train fixture remains. SC10 needs its own exact synthetic receipt.
INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_type,target_code,target_repo,target_path,manifest)
SELECT e,'ACTUALIZACION_DB_LF','IN_PROGRESS','MIGRATION',c,'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||c||'.sql',
jsonb_build_object('producer','lf-migration-merge-train','pr',0,'train_run_id','10','router_authority_receipt',jsonb_build_object('schema_version','LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1','producer_ref','public.lf_router_operation_catalog_match_v1','router','ACT-0001','operation_code','ACTUALIZACION_DB_LF','action_code','UPDATE','execution_id',e,'target_repo','cristhianlujan/claude-persona-lf-patch','target_code',c,'target_type','MIGRATION','target_path','supabase/migrations/'||c||'.sql','route_eligibility_only',true,'fingerprint_sha256',repeat('a',64)))
FROM (SELECT :'sc10_migration_code' c,concat('EXEC-DB-TRAIN-PR0-',left(:'sc10_migration_code',14),'-R10') e) f;

CREATE TRIGGER trg_00_lf_operation_policy_snapshot_v1 BEFORE INSERT ON public.lf_operation_execution FOR EACH ROW EXECUTE FUNCTION public.lf_attach_operation_policy_snapshot_v1();
CREATE TRIGGER trg_01_lf_operation_policy_snapshot_guard_v1 BEFORE UPDATE OF status, manifest ON public.lf_operation_execution FOR EACH ROW EXECUTE FUNCTION public.lf_operation_policy_snapshot_guard_v1();
CREATE TRIGGER trg_02_lf_profile_handoff_required_v1 BEFORE INSERT ON public.lf_operation_execution FOR EACH ROW EXECUTE FUNCTION public.lf_profile_handoff_required_guard_v1();
CREATE TRIGGER trg_lf_operation_execution_timestamp BEFORE UPDATE ON public.lf_operation_execution FOR EACH ROW EXECUTE FUNCTION public.fn_update_lf_operation_execution_timestamp();
CREATE TRIGGER trg_lf_prod_enforcement_execution_v01 BEFORE INSERT OR UPDATE ON public.lf_operation_execution FOR EACH ROW EXECUTE FUNCTION public.lf_prod_enforcement_execution_gate_v01();
CREATE TRIGGER trg_lf_router_downstream_authority_insert_v1 BEFORE INSERT ON public.lf_operation_execution FOR EACH ROW EXECUTE FUNCTION public.lf_router_downstream_authority_execution_insert_v1();
CREATE TRIGGER trg_lf_router_downstream_authority_update_guard_v1 BEFORE UPDATE OF operation_code, target_type, target_code, target_repo, target_path, manifest ON public.lf_operation_execution FOR EACH ROW EXECUTE FUNCTION public.lf_router_downstream_authority_execution_update_guard_v1();


CREATE TRIGGER trg_lf_operation_steps_provenance_guard_v1 BEFORE INSERT OR UPDATE OF operation_code,created_by_execution_id,updated_by_execution_id ON public.lf_operation_steps FOR EACH ROW EXECUTE FUNCTION public.fn_lf_operation_provenance_guard_v1();
CREATE TRIGGER trg_lf_operation_steps_timestamp BEFORE UPDATE ON public.lf_operation_steps FOR EACH ROW EXECUTE FUNCTION public.fn_update_lf_operation_steps_timestamp();
CREATE TRIGGER trg_lf_prod_enforcement_step_v01 BEFORE INSERT OR UPDATE ON public.lf_operation_execution_steps FOR EACH ROW EXECUTE FUNCTION public.lf_prod_enforcement_step_gate_v01();
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN;
GRANT EXECUTE ON FUNCTION public.lf_creation_factory_reconcile_v1(text) TO PUBLIC;
GRANT EXECUTE ON FUNCTION public.lf_creation_factory_reconcile_v1(text) TO anon,authenticated,service_role;
CREATE TEMP TABLE before_functions AS SELECT proname,proacl::text acl,md5(pg_get_functiondef(oid)) md5 FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname IN ('lf_creation_factory_reconcile_v1','lf_reserve_creation_factory_execution_v1','fn_lf_operation_provenance_guard_v1','lf_creation_factory_parity_guard_v1');
SAVEPOINT preimage_drift;
UPDATE public.lf_operation_contracts SET contract_sha=repeat('a',40) WHERE contract_code='CONTRATO_SKILL_LF';
\set ON_ERROR_STOP off
\i :migration_path
\set observed_state :SQLSTATE
\set ON_ERROR_STOP on
ROLLBACK TO SAVEPOINT preimage_drift;
SELECT :'observed_state' IN ('P0001','25P02') AS expected_rejection \gset
\if :expected_rejection
 \echo 'PASS SC08_REGISTERED_PREIMAGE_DRIFT'
\else
 SELECT 1/0;
\endif
\i :migration_path
DO $test$ DECLARE v jsonb; rec jsonb; old jsonb; now_rows jsonb; BEGIN
 SELECT jsonb_build_object('registry',(SELECT jsonb_agg(to_jsonb(t) ORDER BY operation_code) FROM public.lf_operation_registry t),'contracts',(SELECT jsonb_agg(to_jsonb(t) ORDER BY contract_code) FROM public.lf_operation_contracts t),'steps',(SELECT jsonb_agg(to_jsonb(t) ORDER BY step_id) FROM public.lf_operation_steps t),'deep',(SELECT jsonb_agg(to_jsonb(t) ORDER BY step_id) FROM public.lf_operation_step_contracts t),'bindings',(SELECT jsonb_agg(to_jsonb(t) ORDER BY step_id) FROM public.lf_operation_step_judge_bindings t),'judges',(SELECT jsonb_agg(to_jsonb(t) ORDER BY judge_code) FROM public.lf_operation_judges t)) INTO old;
 v:=public.lf_reserve_creation_factory_execution_v1('SC08-FIXTURE-RUN','CREACION_SKILL_LF','SC08_TEST_SKILL','sc08-fixture',repeat('a',64),'SC08-FIXTURE-RUN','cristhianlujan/claude-persona-lf-patch','skills/sc08_fixture','{}');
 IF v->>'status' IS DISTINCT FROM 'IN_PROGRESS' OR v#>>'{factory_parity,valid}' IS DISTINCT FROM 'true' OR v#>>'{factory_parity,registry_version}' IS DISTINCT FROM 'v0.8' OR v#>>'{factory_parity,contract_sha}' IS DISTINCT FROM '82ac476c854cdd9af4de056cac4e751f1b7b0d4a' THEN RAISE EXCEPTION 'SC08_RESERVE_FAILED %',v;END IF;
 IF (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id='SC08-FIXTURE-RUN' AND step_id='init_execution' AND status='STEP_CLEAN_PASS')<>1 THEN RAISE EXCEPTION 'SC08_INIT_NOT_CLEAN';END IF;
 rec:=public.lf_creation_factory_reconcile_v1('SC08-FIXTURE-RUN');
 IF rec->>'valid' IS DISTINCT FROM 'true' OR rec->>'active_steps' IS DISTINCT FROM '39' THEN RAISE EXCEPTION 'SC08_RECONCILE_FAILED %',rec;END IF;
 SELECT jsonb_build_object('registry',(SELECT jsonb_agg(to_jsonb(t) ORDER BY operation_code) FROM public.lf_operation_registry t),'contracts',(SELECT jsonb_agg(to_jsonb(t) ORDER BY contract_code) FROM public.lf_operation_contracts t),'steps',(SELECT jsonb_agg(to_jsonb(t) ORDER BY step_id) FROM public.lf_operation_steps t),'deep',(SELECT jsonb_agg(to_jsonb(t) ORDER BY step_id) FROM public.lf_operation_step_contracts t),'bindings',(SELECT jsonb_agg(to_jsonb(t) ORDER BY step_id) FROM public.lf_operation_step_judge_bindings t),'judges',(SELECT jsonb_agg(to_jsonb(t) ORDER BY judge_code) FROM public.lf_operation_judges t)) INTO now_rows;
 IF old IS DISTINCT FROM now_rows THEN RAISE EXCEPTION 'SC08_METADATA_MUTATED';END IF;
 IF (SELECT count(*) FROM public.lf_operation_step_contracts WHERE updated_by_execution_id='EXEC-SKILL-V08-REG-TRAIN-47605910428')<>9 OR (SELECT count(*) FROM public.lf_operation_step_judge_bindings WHERE updated_by_execution_id='EXEC-SKILL-V08-REG-TRAIN-47605910428')<>9 THEN RAISE EXCEPTION 'SC08_NINE_PROVENANCE_DRIFT';END IF;
 RAISE NOTICE 'PASS SC08_RESERVE_RECONCILE_V08_39_9_NO_MUTATION';
END $test$;
SAVEPOINT evidence_drift;
UPDATE public.lf_operation_step_contracts SET required_evidence_keys='[]' WHERE step_id='close';
DO $$DECLARE v jsonb;BEGIN v:=public.lf_creation_factory_reconcile_v1('SC08-FIXTURE-RUN'); IF v->>'valid' IS DISTINCT FROM 'false' OR v->>'code' IS DISTINCT FROM 'SKILL_FACTORY_REGISTERED_EVIDENCE_DRIFT' THEN RAISE EXCEPTION 'SC08_NEGATIVE_EVIDENCE %',v;END IF; RAISE NOTICE 'PASS SC08_EVIDENCE_DRIFT_BLOCK'; END$$;
ROLLBACK TO SAVEPOINT evidence_drift;
SAVEPOINT contract_drift;
UPDATE public.lf_operation_contracts SET contract_sha=repeat('a',40) WHERE contract_code='CONTRATO_SKILL_LF';
DO $$DECLARE v jsonb;BEGIN v:=public.lf_creation_factory_reconcile_v1('SC08-FIXTURE-RUN'); IF v->>'valid' IS DISTINCT FROM 'false' OR v->>'code' IS DISTINCT FROM 'SKILL_FACTORY_CONTRACT_PROVENANCE_DRIFT' THEN RAISE EXCEPTION 'SC08_NEGATIVE_CONTRACT %',v;END IF; RAISE NOTICE 'PASS SC08_CONTRACT_DRIFT_BLOCK'; END$$;
ROLLBACK TO SAVEPOINT contract_drift;
DO $$DECLARE observed text;BEGIN
 BEGIN UPDATE public.lf_operation_step_contracts SET updated_by_execution_id=(SELECT execution_id FROM public.lf_operation_execution WHERE operation_code='ACTUALIZACION_DB_LF' AND target_code ~ '^[0-9]{14}_lf_skill_creation_reconcile_v1$') WHERE step_id='creator_asset'; RAISE EXCEPTION 'SC08_PROVENANCE_UNEXPECTED_PASS';
 EXCEPTION WHEN check_violation THEN GET STACKED DIAGNOSTICS observed=MESSAGE_TEXT; IF observed NOT LIKE 'LF_OPERATION_PROVENANCE_UPDATED_SCOPE_MISMATCH:%:ACTUALIZACION_DB_LF:CREACION_SKILL_LF' THEN RAISE;END IF; RAISE NOTICE 'PASS SC08_PROVENANCE_NEGATIVE';END;
 IF EXISTS(SELECT 1 FROM before_functions b JOIN pg_proc p ON p.proname=b.proname AND p.pronamespace='public'::regnamespace WHERE p.proacl::text IS DISTINCT FROM b.acl OR (b.proname<>'lf_creation_factory_reconcile_v1' AND md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM b.md5)) THEN RAISE EXCEPTION 'SC08_FUNCTION_OR_ACL_DRIFT';END IF;
END$$;

-- SC10-A: actual opener/handler/invoker and SC08 factory/guards. Fixture only.
CREATE TABLE public.lf_skill_selector_policy_v1(profile_code text,skill_code text,required_operation text,channels text[],allowed_effects text[],selection_mode text,enabled boolean,applicability_contract jsonb,owner_decision_required boolean,primary key(profile_code,skill_code,required_operation));
CREATE TABLE public.lf_skill_catalog_v1(skill_code text primary key,status text,effect text,required_operation text,handler_fn text,input_required text[],opener_fn text);
CREATE TABLE public.lf_skill_selection_registry_v1(skill_code text,descriptor_status text,descriptor jsonb,source_revision text,source_ref text);
CREATE TABLE public.lf_profile_write_authority_v1(profile_code text,operation_code text,status text);
CREATE TABLE public.lf_skill_invocation_v1(skill_run_id text primary key,skill_code text,parent_execution_id text,profile_code text,status text,blocking_code text,input_sha256 text,output jsonb,evidence_ref text,child_execution_id text);
ALTER TABLE public.lf_skill_catalog_v1 ADD COLUMN child_caller jsonb;
ALTER TABLE public.lf_profile_write_authority_v1 ADD COLUMN self_update_allowed boolean;
ALTER TABLE public.lf_activos ADD COLUMN tipo_activo text;
INSERT INTO public.lf_skill_catalog_v1 SELECT * FROM jsonb_populate_recordset(NULL::public.lf_skill_catalog_v1,$live$[{"skill_code":"SKILL_UPDATE_APPLY","status":"READY","effect":"WRITE_GOVERNED","required_operation":"ACTUALIZACION_SKILL_LF","handler_fn":"lf_skill_h_skill_update_propose_v1","input_required":["target_code","target_path"],"opener_fn":"lf_skill_o_skill_update_v1","child_caller":{"method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","repository":"cristhianlujan/claude-persona-lf-patch","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main"}},{"skill_code":"SKILL_CREATE_APPLY","status":"DRAFT","effect":"WRITE_GOVERNED","required_operation":"CREACION_SKILL_LF","handler_fn":"lf_skill_h_skill_create_propose_v1","input_required":["target_code","target_path"],"opener_fn":null,"child_caller":null}]$live$::jsonb);

INSERT INTO public.lf_skill_selector_policy_v1 SELECT * FROM jsonb_populate_recordset(NULL::public.lf_skill_selector_policy_v1,$live$[{"profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","skill_code":"SKILL_CREATE_APPLY","required_operation":"CREACION_SKILL_LF","channels":["PROGRAMACION"],"allowed_effects":["WRITE_GOVERNED"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":false,"applicability_contract":{"evaluation":"INPUT_REQUIRED_CONTRACT","only_if_applicable":false},"owner_decision_required":false},{"profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","skill_code":"SKILL_UPDATE_APPLY","required_operation":"ACTUALIZACION_SKILL_LF","channels":["PROGRAMACION"],"allowed_effects":["WRITE_GOVERNED"],"selection_mode":"SEMANTIC_OPTIONAL","enabled":true,"applicability_contract":{"evaluation":"INPUT_REQUIRED_CONTRACT","only_if_applicable":false},"owner_decision_required":false}]$live$::jsonb);

INSERT INTO public.lf_skill_selection_registry_v1 SELECT * FROM jsonb_populate_recordset(NULL::public.lf_skill_selection_registry_v1,$live$[{"skill_code":"SKILL_UPDATE_APPLY","descriptor_status":"CURRENT","descriptor":{"description":"Propone una actualización de skill mediante objetivo exacto y apertura gobernada de ACTUALIZACION_SKILL_LF.","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"SOURCE_CONTRACT","value":"ACTUALIZACION_SKILL_LF","source_section":"public.lf_skill_catalog_v1"},{"kind":"BOUNDARY","value":"SEMANTIC_OPTIONAL; no Step40 write; owner verification by governed opener","source_section":"public.lf_skill_h_skill_update_propose_v1"}]},"source_revision":"sha256:d0f5d0d74446040b3974b449a9ceeb418085acdcfcc8b05f119e450aed326b69","source_ref":"supabase://public.lf_skill_h_skill_update_propose_v1"},{"skill_code":"SKILL_CREATE_APPLY","descriptor_status":"CURRENT","descriptor":{"description":"Candidato para CREACION_SKILL_LF mediante el receptor existente, sin autorización de efecto.","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"SOURCE_CONTRACT","value":"CREACION_SKILL_LF","source_section":"gobernanza/contratos/contrato_skill_lf.yaml"},{"kind":"BOUNDARY","value":"DRAFT: no opener/caller; no Step40 write; existing receiver lf_reserve_creation_factory_execution_v1","source_section":"public.lf_skill_h_skill_create_propose_v1"}]},"source_revision":"sha256:4677fc1be184abc2fea77ff8ec8942bd4b6dd77b9dcc9f8c8a29109d1a36e8c9","source_ref":"supabase://public.lf_skill_h_skill_create_propose_v1"}]$live$::jsonb);

INSERT INTO public.lf_profile_write_authority_v1 SELECT * FROM jsonb_populate_recordset(NULL::public.lf_profile_write_authority_v1,$live$[{"profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","operation_code":"ACTUALIZACION_SKILL_LF","status":"ACTIVE","self_update_allowed":false},{"profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","operation_code":"CREACION_SKILL_LF","status":"ACTIVE","self_update_allowed":false}]$live$::jsonb);

-- LIVE MD5 d95f96f4c0fba29786ee2bcdf4e61d52
CREATE OR REPLACE FUNCTION public.lf_operation_execution_qualification_guard_v1(p_operation_code text, p_execution_started_at timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE gate_from timestamptz; rev text;
BEGIN
  IF btrim(coalesce(p_operation_code,''))='' OR p_execution_started_at IS NULL THEN
    RAISE EXCEPTION 'LF_OPERATION_EXECUTION_QUALIFICATION_GUARD_INPUT_INVALID';
  END IF;
  gate_from:=public.lf_qualification_gate_effective_from_v1('OPERATION');
  IF gate_from IS NOT NULL AND p_execution_started_at>=gate_from THEN
    rev:=public.lf_operation_revision_sha256_v1(p_operation_code);
    IF NOT public.lf_qualification_current_v1('OPERATION',p_operation_code,rev) THEN
      RAISE EXCEPTION 'LF_OPERATION_EXECUTION_QUALIFICATION_REQUIRED:%:%',p_operation_code,rev;
    END IF;
  END IF;
END $function$;

-- LIVE MD5 7d2953a9d783bfd4045822ff8f7a5487
CREATE OR REPLACE FUNCTION public.lf_skill_child_caller_manifest_v1(p_skill text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
 select coalesce((select jsonb_build_object('governed_caller_method',c.child_caller->>'method','caller_repository',c.child_caller->>'repository','caller_workflow_ref',c.child_caller->>'workflow_ref')
                  from public.lf_skill_catalog_v1 c where c.skill_code=p_skill and c.child_caller is not null), '{}'::jsonb);
$function$;

-- LIVE MD5 f10ad5bc9fc8706c8d9ba51a7ae35f43
CREATE OR REPLACE FUNCTION public.lf_skill_h_skill_create_propose_v1(p_input jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v_code text:=p_input->>'target_code'; v_root text:=p_input->>'target_path';
BEGIN
  IF jsonb_typeof(p_input) IS DISTINCT FROM 'object'
     OR jsonb_typeof(p_input->'target_code') IS DISTINCT FROM 'string'
     OR jsonb_typeof(p_input->'target_path') IS DISTINCT FROM 'string'
     OR coalesce(v_code,'') !~ '^[A-Z][A-Z0-9_-]{3,159}$'
     OR coalesce(v_root,'') !~ '^skills/[a-z0-9][a-z0-9_-]*$'
  THEN RAISE EXCEPTION 'SKILL_CREATE_HANDLER_INVALID_TARGET'; END IF;
  RETURN jsonb_build_object('target_code',v_code,'target_path',v_root,
    'operacion_requerida','CREACION_SKILL_LF','escribe',false,
    'owner_verification','DEFER_TO_GOVERNED_CREATION_RECEIVER');
END
$function$;

-- LIVE MD5 27305b47b6d5d67226e21731f2a036bb
CREATE OR REPLACE FUNCTION public.lf_skill_invoke_v1(p_skill text, p_execution_id text, p_input jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
declare c record; par record; v_run text := 'RUN-'||upper(substr(md5(random()::text||clock_timestamp()::text),1,20)); v_in text; v_missing text[]; k text; v_out jsonb; v_code text; v_prof text; v_ev text; v_child text; v_status text; v_prior public.lf_skill_invocation_v1%ROWTYPE; v_prior_count integer; v_rule_receipt jsonb;
begin
  v_in := encode(extensions.digest(convert_to(coalesce(p_input,'{}'::jsonb)::text,'UTF8'),'sha256'),'hex');
  select * into par from public.lf_operation_execution e where e.execution_id=p_execution_id and e.operation_code='EJECUCION_PERFIL_LF' and e.status='IN_PROGRESS';
  v_prof := par.target_code;
  if not found then v_code:='PARENT_EXECUTION_NOT_ACTIVE';
  else
    select * into c from public.lf_skill_catalog_v1 s where s.skill_code=p_skill;
    if not found then v_code:='SKILL_NOT_FOUND';
    elsif c.status<>'READY' then v_code:='SKILL_NOT_READY';
    elsif not (
      (p_skill IN ('PROFILE_RUNTIME_TRANSITION','RULE_CREATE_APPLY','RULE_LINK_APPLY','RULE_UPDATE_APPLY','RULE_UPDATE_PROPOSE' )
       and not exists (select 1 from public.lf_skill_selector_policy_v1 p where p.skill_code=p_skill))
      or (
        not (coalesce(p_input,'{}'::jsonb) ? 'execution_id'
             and p_input->>'execution_id' is distinct from p_execution_id)
        and exists (
          select 1 from public.lf_skill_selector_policy_v1 p
          where p.skill_code=p_skill and p.profile_code=v_prof
            and p.required_operation=c.required_operation
            and p.enabled and p.owner_decision_required is false
            and par.manifest#>>'{router_profile_handoff,channel}'=any(p.channels)
            and c.effect=any(p.allowed_effects)
            and (
              (p_skill IN ('INPUT_GOVERNANCE_CONTEXT_PACK','PROFILE_UPDATE_APPLY','SCREEN_RULES_SNAPSHOT','SKILL_UPDATE_APPLY','PROFILE_RUNTIME_TRANSITION','RULE_CREATE_APPLY','RULE_LINK_APPLY','RULE_UPDATE_APPLY','RULE_UPDATE_PROPOSE' )
               and not (p.applicability_contract ?| array['selection_business','selection_businesses'])
               and not exists (select 1 from public.lf_skill_selector_policy_v1 sp where sp.skill_code=p_skill
                   and sp.applicability_contract ?| array['selection_business','selection_businesses']))
              or (
                exists (select 1 from public.lf_skill_selection_registry_v1 d where d.skill_code=p_skill
                  and d.descriptor_status='CURRENT' and nullif(d.source_revision,'') is not null
                  and d.descriptor->>'schema_version'='LF_SKILL_SELECTION_DESCRIPTOR_V1')
                and (
                  (p.applicability_contract ? 'selection_business'
                   and not (p.applicability_contract ? 'selection_businesses')
                   and p.applicability_contract->>'selection_business' in ('LF','SALY')
                   and par.manifest#>>'{router_profile_handoff,business}'=p.applicability_contract->>'selection_business')
                  or (not (p.applicability_contract ? 'selection_business')
                   and p.applicability_contract->'selection_businesses' in ('["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb)
                   and par.manifest#>>'{router_profile_handoff,business}' in ('LF','SALY'))
                )
              )
            )
        )
      )
    ) then v_code:='SKILL_BUSINESS_POLICY_NOT_AUTHORIZED';
    elsif c.effect='WRITE_GOVERNED' and not exists(select 1 from public.lf_profile_write_authority_v1 a where a.profile_code=v_prof and a.operation_code=c.required_operation and a.status='ACTIVE') then v_code:='SKILL_NOT_AUTHORIZED_FOR_PROFILE';
    else
      v_missing := array[]::text[];
      foreach k in array c.input_required loop if nullif(p_input->>k,'') is null then v_missing:=v_missing||k; end if; end loop;
      if array_length(v_missing,1) is not null then v_code:='SKILL_INPUT_INVALID';
      elsif not exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname=c.handler_fn) then v_code:='SKILL_HANDLER_MISSING';
      else
        -- One parent+skill+input may open only one invocation/child.
        -- Advisory transaction lock serializes two concurrent calls before the effect.
        perform pg_catalog.pg_advisory_xact_lock(
          pg_catalog.hashtextextended(p_execution_id||':'||p_skill||':'||v_in,0)
        );
        select count(*) into v_prior_count
          from public.lf_skill_invocation_v1 i
         where i.parent_execution_id=p_execution_id and i.skill_code=p_skill
           and i.input_sha256=v_in;
        if v_prior_count>1 then
          return jsonb_build_object('status','BLOCKED',
            'blocking_code','SKILL_REPLAY_AMBIGUOUS_HISTORY','replay',false,
            'next_action','RECONCILE_HISTORICAL_DUPLICATES_WITHOUT_DELETE');
        elsif v_prior_count=1 then
          select * into v_prior from public.lf_skill_invocation_v1 i
           where i.parent_execution_id=p_execution_id and i.skill_code=p_skill
             and i.input_sha256=v_in;
          if v_prior.profile_code is distinct from v_prof then
            return jsonb_build_object('status','BLOCKED',
              'blocking_code','SKILL_REPLAY_PROFILE_MISMATCH','replay',false);
          end if;
          if v_prior.child_execution_id is not null and
             not exists(
               select 1 from public.lf_operation_execution e
                where e.execution_id=v_prior.child_execution_id
                  and e.operation_code=c.required_operation
                  and e.created_by_execution_id=p_execution_id
             ) then
            return jsonb_build_object('status','BLOCKED',
              'blocking_code','SKILL_REPLAY_CHILD_BINDING_MISMATCH','replay',false);
          end if;
          IF p_skill='RULE_UPDATE_APPLY' AND v_prior.child_execution_id IS NOT NULL THEN
            v_rule_receipt:=public.lf_skill_rule_child_readback_v1(
              p_execution_id,v_prior.skill_run_id,v_prior.child_execution_id);
          ELSE
            v_rule_receipt:=NULL;
          END IF;
          return jsonb_build_object(
            'status',v_prior.status,
            'skill_run_id',v_prior.skill_run_id,
            'output',coalesce(v_prior.output,'{}'::jsonb),
            'evidence_ref',v_prior.evidence_ref,
            'child_execution_id',v_prior.child_execution_id,
            'blocking_code',v_prior.blocking_code,
            'replay',true,
            'effect_verified',coalesce(v_rule_receipt->>'status','')='APPLIED_VERIFIED',
            'child_receipt',v_rule_receipt,
            'next_action',case
              when v_rule_receipt->>'status'='APPLIED_VERIFIED' then 'CONTINUE_PROFILE'
              when v_prior.child_execution_id is not null then 'VERIFY_CHILD_OPERATION_BEFORE_PROFILE_CLOSE'
              when v_prior.status='COMPLETED' then 'CONTINUE_PROFILE'
              else 'FIX_REQUEST_AND_RETRY' end
          );
        end if;
        begin
          execute format('select public.%I($1)',c.handler_fn) into v_out using p_input;
        exception when others then
          v_code:='SKILL_HANDLER_ERROR';
        end;
      end if;
    end if;
  end if;
  -- A runtime request is NOT a completed invocation; retry from the same RUN.
  IF v_code IS NULL AND v_out->>'status' IN ('RUNTIME_REQUIRED','INPUT_GOVERNANCE_REQUIRED') THEN
    RETURN jsonb_build_object('status','RUNTIME_REQUIRED','skill_code',p_skill,
      'parent_execution_id',p_execution_id,'output',v_out,
      'runtime_request',v_out->'runtime_request',
      'next_action','DISPATCH_SELECTED_SKILL_RUNTIME_THROUGH_PROFILE');
  END IF;
  IF v_code IS NULL AND v_out->>'status' IN ('BLOCKED','FAILED','HUMAN_DECISION_REQUIRED') THEN
    v_ev:='SKILLRUN:'||v_run||':'||encode(extensions.digest(convert_to(v_out::text,'UTF8'),'sha256'),'hex');
    INSERT INTO public.lf_skill_invocation_v1(
      skill_run_id,skill_code,parent_execution_id,profile_code,status,
      blocking_code,input_sha256,output,evidence_ref
    ) VALUES(v_run,p_skill,p_execution_id,v_prof,'BLOCKED',
      coalesce(v_out->>'blocking_code','SKILL_RUNTIME_OR_EVIDENCE_BLOCKED'),
      v_in,v_out,v_ev);
    RETURN jsonb_build_object('status','BLOCKED','skill_run_id',v_run,
      'output',v_out,'evidence_ref',v_ev,'skill_code',p_skill,
      'blocking_code',coalesce(v_out->>'blocking_code','SKILL_BLOCKED_AS_FINDING'));
  END IF;
  if v_code is null and exists(select 1 from public.lf_skill_catalog_v1 s2 where s2.skill_code=p_skill and s2.effect='WRITE_GOVERNED') then
    v_child := 'EXEC-SKILL-'||substr(v_run,5,16);
    v_ev := 'SKILLRUN:'||v_run||':'||encode(extensions.digest(convert_to(v_out::text,'UTF8'),'sha256'),'hex');
    insert into public.lf_skill_invocation_v1(skill_run_id,skill_code,parent_execution_id,profile_code,status,input_sha256,output,evidence_ref,child_execution_id) values(v_run,p_skill,p_execution_id,v_prof,'COMPLETED',v_in,v_out,v_ev,v_child);
    begin
      if c.opener_fn is null then
      insert into public.lf_operation_execution(execution_id,operation_code,target_type,target_code,manifest,request_sha256,idempotency_key,created_by_execution_id)
      values(v_child,c.required_operation,coalesce(p_input->>'target_type','REGLA'),coalesce(p_input->>'target_code',p_input->>'regla_codigo'),
        jsonb_build_object('profile_handoff',jsonb_build_object('source_execution_id',p_execution_id,'skill_run_id',v_run,'analysis_snapshot_sha256',p_input->>'analysis_snapshot_sha256','via','SKILL_INVOKER')) || public.lf_skill_child_caller_manifest_v1(p_skill),
        par.request_sha256,'skill-child-v1:'||v_run,p_execution_id);
      else
        execute format('select public.%I($1,$2,$3,$4,$5)',c.opener_fn) using v_child,p_input,p_execution_id,v_run,par.request_sha256;
      end if;
    exception when others then
      v_code := coalesce(nullif(split_part(sqlerrm,':',1),''),'SKILL_CHILD_EXECUTION_BLOCKED');
      update public.lf_skill_invocation_v1 set status='BLOCKED', blocking_code=v_code, child_execution_id=null where skill_run_id=v_run;
      return jsonb_build_object('status','BLOCKED','skill_run_id',v_run,'output','{}'::jsonb,'evidence_ref',null,'blocking_code',v_code,'detail',left(sqlerrm,220),'next_action','FIX_REQUEST_AND_RETRY');
    end;
    IF p_skill='RULE_UPDATE_APPLY' THEN
      v_rule_receipt:=public.lf_skill_rule_child_readback_v1(p_execution_id,v_run,v_child);
    ELSE
      v_rule_receipt:=NULL;
    END IF;
    return jsonb_build_object('status','COMPLETED','skill_run_id',v_run,
      'output',v_out,'evidence_ref',v_ev,'child_execution_id',v_child,
      'effect_verified',coalesce(v_rule_receipt->>'status','')='APPLIED_VERIFIED',
      'child_receipt',v_rule_receipt,
      'next_action',case when v_rule_receipt->>'status'='APPLIED_VERIFIED'
        then 'CONTINUE_PROFILE' else 'VERIFY_CHILD_OPERATION_BEFORE_PROFILE_CLOSE' end);
  end if;
  if v_code is not null then
    v_status := case when v_code='SKILL_HANDLER_ERROR' then 'FAILED' else 'BLOCKED' end;
    insert into public.lf_skill_invocation_v1(skill_run_id,skill_code,parent_execution_id,profile_code,status,blocking_code,input_sha256) values(v_run,p_skill,p_execution_id,v_prof,v_status,v_code,v_in);
    return jsonb_build_object('status',v_status,'skill_run_id',v_run,'output','{}'::jsonb,'evidence_ref',null,'blocking_code',v_code,'missing_inputs',to_jsonb(v_missing),'next_action','FIX_REQUEST_AND_RETRY');
  end if;
  v_ev := 'SKILLRUN:'||v_run||':'||encode(extensions.digest(convert_to(v_out::text,'UTF8'),'sha256'),'hex');
  insert into public.lf_skill_invocation_v1(skill_run_id,skill_code,parent_execution_id,profile_code,status,input_sha256,output,evidence_ref) values(v_run,p_skill,p_execution_id,v_prof,'COMPLETED',v_in,v_out,v_ev);
  return jsonb_build_object('status','COMPLETED','skill_run_id',v_run,'output',v_out,'evidence_ref',v_ev,'next_action','CONTINUE_PROFILE');
end $function$;

CREATE FUNCTION public.lf_skill_rule_child_readback_v1(text,text,text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
-- The qualification state is a fixture boundary. Production opener calls the real guard.
CREATE TEMP TABLE qualification_boundary(current_ok boolean);
INSERT INTO qualification_boundary VALUES(true);
CREATE FUNCTION public.lf_qualification_gate_effective_from_v1(text) RETURNS timestamptz LANGUAGE sql STABLE AS $$SELECT '2026-01-01'::timestamptz$$;
CREATE FUNCTION public.lf_operation_revision_sha256_v1(text) RETURNS text LANGUAGE sql STABLE AS $$SELECT '93232df5fe0cbfd410d5e8eb40bc6df4ce9eb27385c920d8e26981596c80626a'::text$$;
CREATE FUNCTION public.lf_qualification_current_v1(text,text,text) RETURNS boolean LANGUAGE sql STABLE AS $$SELECT current_ok FROM pg_temp.qualification_boundary$$;
CREATE TABLE public.lf_router_governed_callers(caller_code text,caller_method text,repository text,workflow_ref text,asset_type text,action_code text,operation_code text,literal_template text,status text);
CREATE TABLE public.lf_router_action_registry(asset_type text,action_code text,operation_code text,status text,write_allowed bool,requires_missing_target bool,requires_existing_target bool);
CREATE OR REPLACE FUNCTION public.lf_router_governed_caller_route_v1(p_caller jsonb, p_target_code text, p_target_path text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  v_c public.lf_router_governed_callers%rowtype;
  v_reg_op text;
  v_reg_count integer;
  v_asset public.lf_activos%rowtype;
  v_lit text;
  v_sha text;
  v_cur text;
  v_receipt_src text;
  v_receipt text;
  v_req jsonb;
  v_res jsonb;
  v_rt jsonb;
  v_target text := upper(btrim(coalesce(p_target_code,'')));
  v_path text := btrim(coalesce(p_target_path,''));
BEGIN
  IF jsonb_typeof(coalesce(p_caller,'null'::jsonb)) <> 'object'
     OR coalesce(p_caller->>'method','') = '' OR coalesce(p_caller->>'repository','') = ''
     OR coalesce(p_caller->>'workflow_ref','') = '' OR coalesce(p_caller->>'run_id','') = ''
     OR coalesce(p_caller->>'workflow_sha','') !~ '^[0-9a-f]{40}$' THEN
    RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
      'blocking_code','BLOCK_GOVERNED_CALLER_IDENTITY_INCOMPLETE','downstream_execution_allowed',false);
  END IF;

  SELECT * INTO v_c FROM public.lf_router_governed_callers g
   WHERE g.status = 'ACTIVE' AND g.caller_method = p_caller->>'method'
     AND g.repository = p_caller->>'repository' AND g.workflow_ref = p_caller->>'workflow_ref';
  IF NOT FOUND THEN
    RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
      'blocking_code','BLOCK_GOVERNED_CALLER_NOT_REGISTERED','downstream_execution_allowed',false);
  END IF;

  -- El registro no puede desviarse de la accion registrada en el Router.
  SELECT count(*), min(operation_code) INTO v_reg_count, v_reg_op
    FROM public.lf_router_action_registry
   WHERE asset_type = v_c.asset_type AND action_code = v_c.action_code AND status = 'ACTIVE';
  IF v_reg_count <> 1 OR v_reg_op IS DISTINCT FROM v_c.operation_code THEN
    RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
      'blocking_code','BLOCK_GOVERNED_CALLER_ACTION_REGISTRY_DRIFT','caller_code',v_c.caller_code,'downstream_execution_allowed',false);
  END IF;

  IF v_c.action_code = 'PROFILE_CREATE' THEN
    -- Only an authorized registry row can supply the documentary create lane.
    IF v_c.caller_code IS DISTINCT FROM 'CALLER-GHA-PROCESS-ARCHITECT-CREATE-V1'
       OR v_c.caller_method IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_EXACT_PROFILE_CREATOR_DOCUMENTARY_V1'
       OR v_c.repository IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch'
       OR v_c.workflow_ref IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-customer-profile-creator-governance-caller.yml@refs/heads/main'
       OR v_c.asset_type IS DISTINCT FROM 'PERFIL'
       OR v_c.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF'
       OR v_c.literal_template IS DISTINCT FROM 'Crear perfil {target}'
       OR v_target IS DISTINCT FROM 'PERFIL-PROCESS-ARCHITECT-LF'
       OR v_path IS DISTINCT FROM 'profiles/process_architect'
       OR p_caller->>'candidate_source_tree_sha' IS DISTINCT FROM '79982fbf829bd5bb92b08f0fa14cd095369f1eae'
       OR coalesce(p_caller->>'profile_source_phase','') NOT IN ('BASELINE_PREPARATION','PUBLISHED_READBACK')
       OR ((p_caller->>'profile_source_phase'='BASELINE_PREPARATION'
            AND p_caller->>'profile_source_tree_sha'='4dc4f9014895a5a29c61a9d1f44ceb65bc156767')
        OR (p_caller->>'profile_source_phase'='PUBLISHED_READBACK'
            AND p_caller->>'profile_source_tree_sha'='79982fbf829bd5bb92b08f0fa14cd095369f1eae')) IS NOT TRUE
       OR p_caller->'production_authorized' IS DISTINCT FROM 'false'::jsonb
       OR p_caller->'runtime_enabled' IS DISTINCT FROM 'false'::jsonb
       OR p_caller->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
    THEN
      RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
        'blocking_code','BLOCK_PROFILE_CREATION_DOCUMENTARY_SCOPE','caller_code',v_c.caller_code,'downstream_execution_allowed',false);
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.lf_router_action_registry
       WHERE status = 'ACTIVE' AND asset_type = 'PERFIL' AND action_code = 'PROFILE_CREATE'
         AND operation_code = 'CREACION_PERFIL_LF' AND write_allowed IS TRUE
         AND requires_missing_target IS TRUE AND requires_existing_target IS FALSE
    ) THEN
      RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
        'blocking_code','BLOCK_PROFILE_CREATION_ACTION_DRIFT','caller_code',v_c.caller_code,'downstream_execution_allowed',false);
    END IF;
    IF EXISTS (SELECT 1 FROM public.lf_activos a WHERE a.codigo_activo = v_target) THEN
      RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
        'blocking_code','BLOCK_TARGET_ALREADY_EXISTS','caller_code',v_c.caller_code,'downstream_execution_allowed',false);
    END IF;
    -- Supply the authorized proposal as a subject for semantic re-derivation.
    -- This row variable is used to build the request and is never persisted.
    v_asset.codigo_activo := v_target;
    v_asset.tipo_activo := v_c.asset_type;
  ELSE
    SELECT * INTO v_asset FROM public.lf_activos a WHERE a.codigo_activo = v_target AND a.archived_at IS NULL LIMIT 1;
    IF NOT FOUND OR v_asset.tipo_activo IS DISTINCT FROM v_c.asset_type OR v_path = '' THEN
      RETURN jsonb_build_object('schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001','status','BLOCKED',
        'blocking_code','BLOCK_GOVERNED_CALLER_TARGET_NOT_ALLOWED','caller_code',v_c.caller_code,'downstream_execution_allowed',false);
    END IF;
  END IF;

  v_lit := replace(v_c.literal_template,'{target}',v_asset.codigo_activo);
  v_sha := encode(extensions.digest(convert_to(v_lit,'UTF8'),'sha256'),'hex');
  v_cur := md5(pg_get_functiondef('public.lf_router_resolve_v1(text,text,text,text,text)'::regprocedure));
  v_receipt_src := jsonb_build_object(
    'attestation','CALLER_REGISTRY_DISPATCH_V1','caller_code',v_c.caller_code,'caller_method',v_c.caller_method,
    'caller_workflow_ref',v_c.workflow_ref,'caller_workflow_sha',p_caller->>'workflow_sha','caller_run_id',p_caller->>'run_id',
    'literal_request',v_lit,'request_sha256',v_sha,'target_code',v_asset.codigo_activo,'target_path',v_path)::text;
  IF v_c.action_code = 'PROFILE_CREATE' THEN
    v_receipt_src := (v_receipt_src::jsonb || jsonb_build_object(
      'profile_source_tree_sha',p_caller->>'profile_source_tree_sha',
      'profile_source_phase',p_caller->>'profile_source_phase',
      'candidate_source_tree_sha',p_caller->>'candidate_source_tree_sha',
      'production_authorized',false,'runtime_enabled',false,'promotion_authorized',false
    ))::text;
  END IF;
  v_receipt := encode(extensions.digest(convert_to(v_receipt_src,'UTF8'),'sha256'),'hex');

  v_req := jsonb_build_object('schema_version','LF_ROUTER_SEMANTIC_REQUEST_V1','router','ACT-0001',
    'literal_request',v_lit,'request_sha256',v_sha,'reference_kind','EXPLICIT_CODE',
    'candidate_subjects',jsonb_build_array(jsonb_build_object('asset_code',v_asset.codigo_activo,'asset_type',v_asset.tipo_activo)),
    'excluded_target_refs','[]'::jsonb,'positive_target_refs',jsonb_build_array(v_asset.codigo_activo),
    'allowed_scope',jsonb_build_array(v_c.action_code),'forbidden_scope','[]'::jsonb,'conditions','[]'::jsonb,
    'source_currentness',jsonb_build_object('status','CURRENT','router_source_md5',v_cur));
  v_res := jsonb_build_object('schema_version','LF_ROUTER_SEMANTIC_RESULT_V1','request_sha256',v_sha,'decision','RESOLVED',
    'positive_target_refs',jsonb_build_array(v_asset.codigo_activo),'excluded_target_refs','[]'::jsonb,
    'allowed_scope',jsonb_build_array(v_c.action_code),'forbidden_scope','[]'::jsonb,'conditions','[]'::jsonb,
    'material_ambiguities','[]'::jsonb,'clarification_question',null,'semantic_receipt_sha256',v_receipt);

  v_rt := public.lf_router_semantic_resume_route_v1(v_req, v_res);

  RETURN jsonb_build_object(
    'schema_version','LF_ROUTER_GOVERNED_CALLER_ROUTE_V1','router','ACT-0001',
    'status', v_rt->>'status',
    'blocking_code', v_rt->>'blocking_code',
    'caller_code', v_c.caller_code,
    'semantic_receipt_sha256', v_receipt,
    'semantic_request', v_req,
    'router_result', v_rt->'router_result',
    'resume_route', v_rt,
    'semantic_result_route_authority', false,
    'semantic_result_effect_authority', false,
    'downstream_execution_allowed', false);
END
$function$;

DO $$BEGIN
 IF md5(pg_get_functiondef('public.lf_router_governed_caller_route_v1(jsonb,text,text)'::regprocedure)) IS DISTINCT FROM '8b27efbb2ccdcf3aaa776bc55a4ab97d' THEN RAISE EXCEPTION 'SC10_ROUTER_FIXTURE_DRIFT';END IF;
END$$;
\i :sc10_migration_path
DO $$BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.lf_skill_catalog_v1 WHERE skill_code='SKILL_CREATE_APPLY' AND status='DRAFT' AND opener_fn IS NULL AND child_caller IS NULL) OR EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 WHERE skill_code='SKILL_CREATE_APPLY' AND enabled) OR has_function_privilege('service_role','public.lf_skill_o_skill_create_v1(text,jsonb,text,text,text)','EXECUTE') THEN RAISE EXCEPTION 'SC10_ACTIVATION_LEAK';END IF;
 RAISE NOTICE 'PASS SC10_OPENER_INSTALLED_INACTIVE';
END$$;

-- Candidate policy activation exclusively within the disposable transaction.
UPDATE public.lf_skill_catalog_v1 SET status='READY',opener_fn='lf_skill_o_skill_create_v1',child_caller='{"method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_SKILL_CREATE_V1","repository":"cristhianlujan/claude-persona-lf-patch","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main"}' WHERE skill_code='SKILL_CREATE_APPLY';
UPDATE public.lf_skill_selector_policy_v1 SET enabled=true,applicability_contract=applicability_contract||'{"selection_businesses":["LF","SALY"]}' WHERE skill_code='SKILL_CREATE_APPLY';
CREATE FUNCTION public.fixture_sc10_input(code text,root text) RETURNS jsonb LANGUAGE sql AS $$SELECT jsonb_build_object('target_code',code,'target_path',root,'_trusted',jsonb_build_object('main_sha',repeat('a',40),'caller',jsonb_build_object('method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_SKILL_CREATE_V1','native_method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1','repository','cristhianlujan/claude-persona-lf-patch','workflow_ref','cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main','workflow_sha',repeat('b',40),'run_id','1234567890'),'github_target_absence',jsonb_build_object('target_code',code,'root_path',root,'main_sha',repeat('a',40),'root_tree_sha',repeat('c',40),'skills_tree_sha',repeat('d',40),'target_absent',true,'tree_truncated',false)))$$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,request_sha256,manifest)
SELECT 'SC10-PARENT-'||b,'EJECUCION_PERFIL_LF','PERFIL',CASE WHEN b='OTHER' THEN 'OTHER_PROFILE' ELSE 'PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' END,repeat('a',64),jsonb_build_object('read_only',true,'no_write',true,'no_promotion',true,'router_profile_handoff',jsonb_build_object('channel','PROGRAMACION','business',CASE WHEN b='OTHER' THEN 'LF' ELSE b END,'router_authorization_receipt',jsonb_build_object('profile_execution_allowed',true,'effect_authority',false))) FROM unnest(ARRAY['LF','SALY','OTHER']) b;
DO $$DECLARE v jsonb;BEGIN
 v:=public.lf_skill_invoke_v1('SKILL_CREATE_APPLY','SC10-PARENT-OTHER',public.fixture_sc10_input('SC10_TEST_OTHER','skills/sc10_test_other'));
 IF v->>'blocking_code' IS DISTINCT FROM 'SKILL_BUSINESS_POLICY_NOT_AUTHORIZED' THEN RAISE EXCEPTION 'SC10_UNAUTHORIZED_PROFILE %',v;END IF;
 v:=public.lf_skill_invoke_v1('SKILL_CREATE_APPLY','SC10-PARENT-LF',jsonb_build_object('target_code','SC10_TEST_TRUST','target_path','skills/sc10_test_trust'));
 IF v->>'blocking_code' IS DISTINCT FROM 'SKILL_CREATE_CHILD_SERVER_TRUST_MISSING' THEN RAISE EXCEPTION 'SC10_UNTRUSTED_CALL %',v;END IF;
 v:=public.lf_skill_invoke_v1('SKILL_CREATE_APPLY','SC10-PARENT-LF',public.fixture_sc10_input('SC10_TEST_ROUTER','skills/sc10_test_router'));
 IF v->>'blocking_code' IS DISTINCT FROM 'SKILL_CREATE_CHILD_ROUTER_REDERIVATION_DENIED' OR EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE target_code='SC10_TEST_ROUTER') THEN RAISE EXCEPTION 'SC10_ROUTER_NOT_FAIL_CLOSED %',v;END IF;
 RAISE NOTICE 'PASS SC10_REAL_ROUTER_FAIL_CLOSED_AND_UNAUTHORIZED';
END$$;
-- Explicit synthetic Router boundary: enables opener-only positive regression.
-- No live Router create lane is represented as installed or qualified.
CREATE OR REPLACE FUNCTION public.lf_router_governed_caller_route_v1(p_caller jsonb,p_target_code text,p_target_path text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','ROUTER_REDERIVED','caller_code','CALLER-GHA-NATIVE-SKILL-CREATE-V1','router_result',jsonb_build_object('status','READY_TO_EXECUTE','operation_code','CREACION_SKILL_LF','action_code','SKILL_CREATE'),'semantic_receipt_sha256',repeat('a',64),'downstream_execution_allowed',false)
 WHERE p_caller->>'method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_SKILL_CREATE_V1' AND p_caller#>>'{new_skill_target,target_code}'=p_target_code AND p_caller#>>'{new_skill_target,root_path}'=p_target_path
$$;
DO $$DECLARE b text;v jsonb;rp jsonb;inp jsonb;child text;BEGIN
 FOREACH b IN ARRAY ARRAY['LF','SALY'] LOOP
  inp:=public.fixture_sc10_input('SC10_TEST_'||b,'skills/sc10_test_'||lower(b));
  v:=public.lf_skill_invoke_v1('SKILL_CREATE_APPLY','SC10-PARENT-'||b,inp);
  child:=v->>'child_execution_id';
  IF v->>'status' IS DISTINCT FROM 'COMPLETED' OR child IS NULL OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=child AND operation_code='CREACION_SKILL_LF' AND created_by_execution_id='SC10-PARENT-'||b AND manifest->>'github_write_executed'='false' AND manifest->>'runtime_enabled'='false') OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id=child)<>1 THEN RAISE EXCEPTION 'SC10_CHILD_POSITIVE % %',b,v;END IF;
  rp:=public.lf_skill_invoke_v1('SKILL_CREATE_APPLY','SC10-PARENT-'||b,inp);
  IF rp->>'child_execution_id' IS DISTINCT FROM child OR rp->>'replay' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'SC10_REPLAY %',rp;END IF;
  RAISE NOTICE 'PASS SC10_FACTORY_CHILD_FIXTURE %',b;
 END LOOP;
 UPDATE qualification_boundary SET current_ok=false;
 v:=public.lf_skill_invoke_v1('SKILL_CREATE_APPLY','SC10-PARENT-LF',public.fixture_sc10_input('SC10_TEST_UNQUAL','skills/sc10_test_unqual'));
 IF v->>'blocking_code' IS DISTINCT FROM 'LF_OPERATION_EXECUTION_QUALIFICATION_REQUIRED' OR EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE target_code='SC10_TEST_UNQUAL') THEN RAISE EXCEPTION 'SC10_QUALIFICATION_BYPASS %',v;END IF;
 UPDATE qualification_boundary SET current_ok=true;
 v:=public.lf_skill_invoke_v1('SKILL_CREATE_APPLY','SC10-PARENT-LF',public.fixture_sc10_input('SC10_TEST_SALY','skills/sc10_test_duplicate'));
 IF v->>'blocking_code' IS DISTINCT FROM 'SKILL_CREATE_CHILD_TARGET_ALREADY_EXISTS_OR_RESERVED' THEN RAISE EXCEPTION 'SC10_DUPLICATE %',v;END IF;
 IF (SELECT version FROM public.lf_operation_registry WHERE operation_code='CREACION_SKILL_LF') IS DISTINCT FROM 'v0.8'
 OR (SELECT count(*) FROM public.lf_operation_steps WHERE operation_code='CREACION_SKILL_LF' AND active)<>39 OR (SELECT count(*) FROM public.lf_operation_step_contracts WHERE updated_by_execution_id='EXEC-SKILL-V08-REG-TRAIN-47605910428')<>9 THEN RAISE EXCEPTION 'SC10_FACTORY_DRIFT';END IF;
 RAISE NOTICE 'PASS SC10_QUALIFICATION_DUPLICATE_FACTORY_GUARDS';
END$$;
ROLLBACK;
SELECT to_regclass('public.lf_operation_registry') IS NULL AND to_regprocedure('public.lf_skill_o_skill_create_v1(text,jsonb,text,text,text)') IS NULL AS rollback_verified \gset
\if :rollback_verified
 \echo 'SC10_OPENER_FIXTURE_ROLLBACK_PASS'
\else
 SELECT 1/0;
\endif
