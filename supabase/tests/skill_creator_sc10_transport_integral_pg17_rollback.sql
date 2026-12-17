\set ON_ERROR_STOP on
-- SC08 actual post-v0.8 metadata readback, real reservation, reconciliation, and guards. Isolated projection.
-- Actual migration file is supplied by CI; no remote DB or secrets. Not integral consumer E2E.
SELECT current_database() AS db_name, current_setting('server_version_num') AS pg_version, inet_server_addr() AS observed_server_addr, :'expected_server_addr' AS expected_server_addr;
SELECT current_database()='lf_sc10b_sandbox' AND current_setting('server_version_num')::integer BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AND to_regclass('public.lf_operation_registry') IS NULL AS safe_target \gset
\if :safe_target
\else
  SELECT 1/0; -- fail closed; psql ON_ERROR_STOP
\endif
BEGIN;
CREATE SCHEMA sc08_baseline;
CREATE TABLE sc08_baseline.lf_operation_registry(operation_code text,version text,status text,lifecycle_state_code text,operation_type text,applies_to_asset_type text,source_paths jsonb,updated_at timestamptz,created_by_execution_id text,updated_by_execution_id text);
INSERT INTO sc08_baseline.lf_operation_registry SELECT * FROM jsonb_populate_recordset(NULL::sc08_baseline.lf_operation_registry,$snapshot$[{"operation_code":"CREACION_SKILL_LF","version":"v0.8","status":"PRODUCCION_CONTROLADA_READ_ONLY","lifecycle_state_code":"OP_OPERATIONAL","operation_type":"CREATION_PROTOCOL","applies_to_asset_type":"SKILL","source_paths":["gobernanza/repositorios/matriz_repos_lf.yaml","gobernanza/contratos/contrato_skill_lf.yaml","gobernanza/procedimientos/creacion_skill_lf_steps_core.yaml","gobernanza/procedimientos/creacion_skill_lf_steps_validation.yaml","gobernanza/judges/judge_contrato_skill_lf.yaml"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"}]$snapshot$::jsonb);
CREATE TABLE public.lf_operation_registry AS SELECT * FROM sc08_baseline.lf_operation_registry;
ALTER TABLE public.lf_operation_registry ADD COLUMN notes text;
INSERT INTO public.lf_operation_registry SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_registry,$sc10b$[{"notes":"Actualización/remediación controlada de un SKILL existente. Conserva identidad, exige execution binding antes de GitHub write, patch mínimo, validación determinista, judge semántico con coverage manifest, regresión/holdout y readback. No crea un skill nuevo ni habilita runtime/promoción automática.","status":"PRODUCCION_CONTROLADA","version":"v0.1","created_at":"2026-08-27T17:53:13.61427+00:00","updated_at":"2026-09-14T06:11:16.86926+00:00","source_repo":"Supabase/LF_OPERATION_GOVERNANCE","source_model":"SUPABASE_STRUCTURED_OPERATION","source_paths":["public.v_lf_fuente_operativa","public.lf_operation_registry","public.lf_operation_contracts","public.lf_operation_step_contracts","public.lf_operation_execution","public.lf_operation_execution_steps"],"operation_code":"ACTUALIZACION_SKILL_LF","operation_type":"UPDATE_PROTOCOL","operation_domain":"SKILL_MAINTENANCE","operation_family":"SKILL_OPERATIONS","lifecycle_state_code":"OP_OPERATIONAL","applies_to_asset_type":"SKILL","created_by_execution_id":"USER_AUTH_LEARNING_ENGINE_MERGE_20260827","updated_by_execution_id":null}]$sc10b$::jsonb);

-- Actual parent-operation registry preimage loaded before trigger installation, not a production write.
INSERT INTO public.lf_operation_registry SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_registry,$parent_registry$[{"operation_code":"EJECUCION_PERFIL_LF","version":"v0.1","status":"PRODUCCION_CONTROLADA_READ_ONLY","lifecycle_state_code":"OP_OPERATIONAL","operation_type":"PROFILE_EXECUTION","applies_to_asset_type":"PERFIL","source_paths":["public.v_lf_fuente_operativa","public.lf_operation_registry","public.lf_operation_contracts","public.lf_operation_step_contracts"],"updated_at":"2026-09-21 05:50:56.836627+00","created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":"EXEC-RUNTIME-PROFILE-BASELINE-FREEZE-APPLY-20260921-010"}]$parent_registry$::jsonb);
CREATE TABLE sc08_baseline.lf_operation_contracts(operation_code text,contract_code text,contract_path text,contract_sha text,required_before_write jsonb,allowed jsonb,blocked jsonb,required_after_write jsonb,status text,created_at timestamptz,updated_at timestamptz,created_by_execution_id text,updated_by_execution_id text);
INSERT INTO sc08_baseline.lf_operation_contracts SELECT * FROM jsonb_populate_recordset(NULL::sc08_baseline.lf_operation_contracts,$snapshot$[{"operation_code":"CREACION_SKILL_LF","contract_code":"CONTRACT-CREACION_SKILL_LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1","contract_path":"supabase://public/lf_operation_contracts/CREACION_SKILL_LF/no_close_if_required_step_not_clean_pass","contract_sha":"MIGRATION_20260531_CREACION_SKILL_LF_ENFORCEMENT","required_before_write":["router_read","operational_source_read","contract_read","judge_read","all_required_steps_exist_before_final"],"allowed":{"final_status":"BLOCKED_BY_ENFORCEMENT_UNTIL_CLEAN_PASS","base_contract_ref":"CONTRATO_SKILL_LF","validated_allowed":false,"production_allowed":false},"blocked":["MISSING","PASS_WITH_RESTRICTIONS","BLOCKED","RETURN_TO_WORKER","closure_allowed=false","blocked_from_closure=true","security_hold_active","manifest_blocks_closure","symbolic_PASS","symbolic_VALIDATED","final_step_when_blocked"],"required_after_write":["all_required_steps_STEP_PASS_WITH_EVIDENCE","no_missing","no_pass_with_restrictions","no_blocked","no_return_to_worker","closure_allowed_not_false","blocked_from_closure_not_true","security_hold_not_active","manifest_not_blocking","contract_judge_close_report_output_not_symbolic"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-05-31 10:56:59.809964+00","updated_at":"2026-05-31 10:56:59.809964+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":null},{"operation_code":"CREACION_SKILL_LF","contract_code":"CONTRACT-SKILL-GENERAL-DEPTH-LF-v0.1","contract_path":"supabase/public/lf_operation_contracts/CREACION_SKILL_LF/CONTRACT-SKILL-GENERAL-DEPTH-LF-v0.1","contract_sha":"supabase-contract-readback-20260601-skill-general-depth-v01","required_before_write":["router_read","v_lf_fuente_operativa_read","contract_read","execution_bound_to_target_before_change","all_required_depth_steps_registered","step_depth_validation_required","pack_internal_depth_validation_required","examples_depth_validation_required","evals_depth_validation_required","judge_depth_validation_required","schema_depth_validation_required","output_modes_validation_required","blocking_overrides_validation_required","minimal_contract_first_check"],"allowed":{"validated_allowed":false,"runtime_enable_allowed":false,"production_general_allowed":false,"minimal_contract_first_required":true,"small_patch_preferred_when_sufficient":true,"close_allowed_only_after_all_depth_gates_pass":true,"pass_allowed_only_with_concrete_depth_evidence":true,"write_allowed_only_after_canonical_execution_binding":true,"pack_pass_allowed_only_if_each_internal_item_has_depth_matrix":true,"github_required_only_when operation scope includes repository write":true},"blocked":["direct_write_without_lf_operation_execution","step_pass_without_depth_evidence","pack_pass_with_weak_internal_item","symbolic_PASS","symbolic_VALIDATED","score_without_evidence","generic_or_basic_examples_as_depth","non_executable_eval_as_depth","judge_without_fail_if_thresholds","schema_allowing_generic_evidence","freeform_output_mode_without_closed_template","override_not_enforced","runtime_enable","validated_mark","production_general_claim","new_layer_without_minimal_contract_first_check","oversized_example_when_small_contract_patch_sufficient"],"required_after_write":["readback_contract_active","readback_depth_judge_active","negative_skill_weak_internal_pack_blocked","negative_score_without_evidence_blocked","negative_symbolic_pass_blocked","positive_full_depth_pass_documented","no_github_write","no_lf_activos_write","no_runtime","no_validated","minimal_patch_scope_readback"],"status":"ACTIVE_ENFORCEMENT","created_at":"2026-06-02 01:11:25.585947+00","updated_at":"2026-06-02 09:35:50.216322+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":null},{"operation_code":"CREACION_SKILL_LF","contract_code":"CONTRATO_SKILL_LF","contract_path":"gobernanza/contratos/contrato_skill_lf.yaml","contract_sha":"82ac476c854cdd9af4de056cac4e751f1b7b0d4a","required_before_write":["read_router","read_operational_source","read_repo_matrix","read_contract","validate_repo","validate_path","validate_file_name","research_pack_pass","research_pack_evidence_strong","research_to_rules_matrix_present","decision_matrix_present"],"allowed":{"runtime":"NO_HABILITADO","repository":"cristhianlujan/claude-persona-lf-patch","path_prefix":"/skills/","document_status":"CANDIDATO","automatic_impact":"BLOQUEADO","operational_status":"READ_ONLY"},"blocked":["write_without_contract","write_without_readback","missing_research_pack","weak_research_pack_evidence","missing_research_to_rules_matrix","missing_decision_matrix","assistant_freeform_decision","enable_runtime","mark_vigente","mark_aprobado"],"required_after_write":["github_readback","commit_sha","blob_sha","all_required_steps_pass","source_sha_present","contract_sha_present","judge_sha_present","contract_judge","evidence_log_if_available"],"status":"CANDIDATO_READ_ONLY","created_at":"2026-05-28 02:58:26.952614+00","updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"}]$snapshot$::jsonb);
CREATE TABLE public.lf_operation_contracts AS SELECT * FROM sc08_baseline.lf_operation_contracts;
INSERT INTO public.lf_operation_contracts SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_contracts,$sc10b$[{"status":"ACTIVE_ENFORCEMENT","allowed":{"asset_type":"SKILL","minimal_patch":true,"runtime_enable":false,"validated_mark":false,"asset_must_exist":true,"automatic_promotion":false,"candidate_branch_write":true,"preserve_codigo_activo":true,"preserve_skill_identity":true,"github_readback_required":true,"coverage_manifest_required":true,"merge_requires_explicit_user_approval":true},"blocked":["skill_not_found","ambiguous_skill","create_new_skill","write_before_execution_binding","identity_change","runtime_enable","validated_mark","automatic_promotion","merge_without_explicit_user_approval","semantic_regression","incomplete_semantic_coverage","router_direct_divergence"],"created_at":"2026-08-27T17:53:13.61427+00:00","updated_at":"2026-08-27T17:53:13.61427+00:00","contract_sha":null,"contract_code":"CONTRACT-ACTUALIZACION-SKILL-LF-v0.1","contract_path":"public.lf_operation_contracts/ACTUALIZACION_SKILL_LF/CONTRACT-ACTUALIZACION-SKILL-LF-v0.1","operation_code":"ACTUALIZACION_SKILL_LF","required_after_write":["github_readback_exact_head","deterministic_validation_pass","semantic_judge_pass","semantic_coverage_complete","regression_after_pass","fresh_holdout_pass","identity_preserved","no_runtime_change","no_automatic_promotion"],"required_before_write":["router_read","exact_skill_resolved","baseline_read","change_scope_defined","regression_plan_defined","execution_bound_before_write","pre_write_gate_passed"],"created_by_execution_id":"USER_AUTH_LEARNING_ENGINE_MERGE_20260827","updated_by_execution_id":null}]$sc10b$::jsonb);

CREATE TABLE sc08_baseline.lf_operation_step_contracts(operation_code text,step_id text,step_order integer,execution_order integer,mini_judge_code text,status text,required_evidence_keys jsonb,updated_at timestamptz,created_by_execution_id text,updated_by_execution_id text,notes text);
INSERT INTO sc08_baseline.lf_operation_step_contracts SELECT * FROM jsonb_populate_recordset(NULL::sc08_baseline.lf_operation_step_contracts,$snapshot$[{"operation_code":"CREACION_SKILL_LF","step_id":"blocking_overrides_validation","step_order":37,"execution_order":240,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_BLOCKING_OVERRIDES_VALIDATION_V1","status":"ACTIVE","required_evidence_keys":["blocking_overrides_verified","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"canonical_design","step_order":15,"execution_order":150,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CANONICAL_DESIGN_V1","status":"ACTIVE","required_evidence_keys":["canonical_design_done","step_result","blocking_codes","selection_descriptor","consumer_justifications","input_output_contract_refs","execution_binding_plan"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"classification","step_order":10,"execution_order":100,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CLASSIFICATION_V1","status":"ACTIVE","required_evidence_keys":["classification_payload","step_result","blocking_codes","business_scope","authorized_businesses","scope_authority_ref"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"close","step_order":27,"execution_order":370,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CLOSE_V1","status":"ACTIVE","required_evidence_keys":["close_verified","step_result","blocking_codes","documentary_gate_receipt","integral_delivery_status","pending_receipts"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"compatibility","step_order":18,"execution_order":260,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_COMPATIBILITY_V1","status":"ACTIVE","required_evidence_keys":["compatibility_verified","step_result","blocking_codes","consumer_authority_readback","business_channel_effect_compatibility","policy_plan_validation"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"completeness","step_order":17,"execution_order":250,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_COMPLETENESS_V1","status":"ACTIVE","required_evidence_keys":["completeness_verified","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"contract_judge","step_order":26,"execution_order":360,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CONTRACT_JUDGE_V1","status":"ACTIVE","required_evidence_keys":["contract_judged","step_result","blocking_codes","integral_design_judgment","material_evidence_refs"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"contract_read","step_order":4,"execution_order":50,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CONTRACT_READ_V1","status":"ACTIVE","required_evidence_keys":["contract_read","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"creator_asset","step_order":7,"execution_order":30,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CREATOR_ASSET_V1","status":"ACTIVE","required_evidence_keys":["act0043_checked","step_result","blocking_codes","identity_source_ref"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","notes":null},{"operation_code":"CREACION_SKILL_LF","step_id":"decision_matrix","step_order":14,"execution_order":140,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DECISION_MATRIX_V1","status":"ACTIVE","required_evidence_keys":["decision_matrix_built","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"destination_validate","step_order":6,"execution_order":70,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DESTINATION_VALIDATE_V1","status":"ACTIVE","required_evidence_keys":["destination_validated","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"duplicate_check","step_order":9,"execution_order":90,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DUPLICATE_CHECK_V1","status":"ACTIVE","required_evidence_keys":["duplicate_checked","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"Contrato crítico — evita duplicidad de skills."},{"operation_code":"CREACION_SKILL_LF","step_id":"evals_depth_validation","step_order":33,"execution_order":200,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EVALS_DEPTH_VALIDATION_V1","status":"ACTIVE","required_evidence_keys":["evals_depth_verified","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"evidence_log","step_order":25,"execution_order":350,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EVIDENCE_LOG_V1","status":"ACTIVE","required_evidence_keys":["evidence_logged","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"examples_depth_validation","step_order":32,"execution_order":190,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EXAMPLES_DEPTH_VALIDATION_V1","status":"ACTIVE","required_evidence_keys":["examples_depth_verified","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"generic_vs_specific","step_order":11,"execution_order":110,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GENERIC_VS_SPECIFIC_V1","status":"ACTIVE","required_evidence_keys":["generic_vs_specific_decided","step_result","blocking_codes","reuse_assessment","scope_justification"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"github_readback","step_order":24,"execution_order":340,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GITHUB_READBACK_V1","status":"ACTIVE","required_evidence_keys":["repo","branch","readback_files","sha_match_status","files_count","commit_sha","write_plan_hash","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase. | CREATION_FACTORY_PARITY_REPAIR_V1: readback must match exact write receipt."},{"operation_code":"CREACION_SKILL_LF","step_id":"github_write","step_order":23,"execution_order":330,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GITHUB_WRITE_V1","status":"ACTIVE","required_evidence_keys":["repo","branch","written_files","commit_sha","partial_write_detected","write_plan_hash","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase. | CREATION_FACTORY_PARITY_REPAIR_V1: write must match bound write_plan."},{"operation_code":"CREACION_SKILL_LF","step_id":"init_execution","step_order":0,"execution_order":0,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_INIT_EXECUTION","status":"ACTIVE","required_evidence_keys":["execution_row_created","execution_id","operation_code","target_type","status","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":" | GOV-TRANSVERSAL-INIT-EXECUTION-LOT6-20260829: legacy init regularized deterministic using existing execution_sql."},{"operation_code":"CREACION_SKILL_LF","step_id":"intake","step_order":8,"execution_order":80,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_INTAKE_V1","status":"ACTIVE","required_evidence_keys":["skill_intake_payload","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"judge_depth_validation","step_order":34,"execution_order":210,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_JUDGE_DEPTH_VALIDATION_V1","status":"ACTIVE","required_evidence_keys":["judge_depth_verified","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"manifest","step_order":21,"execution_order":290,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_MANIFEST_V1","status":"ACTIVE","required_evidence_keys":["manifest_built","step_result","blocking_codes","association_plan","catalog_plan","descriptor_plan","revision_binding"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"operational_evidence_pack_check","step_order":16,"execution_order":160,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OPERATIONAL_EVIDENCE_PACK_CHECK_V1","status":"ACTIVE","required_evidence_keys":["evidence_pack_checked","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"operational_source","step_order":2,"execution_order":20,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OPERATIONAL_SOURCE_V1","status":"ACTIVE","required_evidence_keys":["source_read","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"Contrato crítico — fuente operativa. Migrado desde patrón CREACION_PERFIL_LF."},{"operation_code":"CREACION_SKILL_LF","step_id":"output_modes_validation","step_order":36,"execution_order":230,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OUTPUT_MODES_VALIDATION_V1","status":"ACTIVE","required_evidence_keys":["output_modes_verified","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"pack_internal_depth_validation","step_order":31,"execution_order":180,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PACK_INTERNAL_DEPTH_VALIDATION_V1","status":"ACTIVE","required_evidence_keys":["pack_depth_verified","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"partial_scope_guard","step_order":38,"execution_order":310,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PARTIAL_SCOPE_GUARD_V1","status":"ACTIVE","required_evidence_keys":["complete_operation_scope_confirmed_or_blocked","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"Materialized from governed Skill v0.7 source; no parallel runtime."},{"operation_code":"CREACION_SKILL_LF","step_id":"pre_write_execution_binding_gate","step_order":29,"execution_order":320,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PRE_WRITE_EXECUTION_BINDING_GATE_V1","status":"ACTIVE","required_evidence_keys":["execution_binding_verified","write_plan","write_plan_hash","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase. | CREATION_FACTORY_PARITY_REPAIR_V1: pre-write now binds exact write_plan + hash."},{"operation_code":"CREACION_SKILL_LF","step_id":"repo_inventory_full","step_order":5,"execution_order":60,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPO_INVENTORY_FULL_V1","status":"ACTIVE","required_evidence_keys":["repo_inventory_read","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"repo_matrix_read","step_order":3,"execution_order":40,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPO_MATRIX_READ_V1","status":"ACTIVE","required_evidence_keys":["repo_matrix_read","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"report_output","step_order":28,"execution_order":380,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPORT_OUTPUT_V1","status":"ACTIVE","required_evidence_keys":["report_generated","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"research_pack","step_order":12,"execution_order":120,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RESEARCH_PACK_V1","status":"ACTIVE","required_evidence_keys":["research_pack_built","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"research_to_rules_matrix","step_order":13,"execution_order":130,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RESEARCH_TO_RULES_MATRIX_V1","status":"ACTIVE","required_evidence_keys":["rules_matrix_built","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"router","step_order":1,"execution_order":10,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_ROUTER_V1","status":"ACTIVE","required_evidence_keys":["router_read","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"Contrato crítico — puerta de entrada. Migrado desde patrón CREACION_PERFIL_LF.\n[SUPABASE_ONLY_ROUTER_20260827] Router resolution is Supabase-only. Do not dereference Google Drive/Docs for operational routing; ACT-0001 external document references are historical provenance only."},{"operation_code":"CREACION_SKILL_LF","step_id":"rubric","step_order":19,"execution_order":270,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RUBRIC_V1","status":"ACTIVE","required_evidence_keys":["rubric_scored","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"rule_trace","step_order":22,"execution_order":300,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RULE_TRACE_V1","status":"ACTIVE","required_evidence_keys":["rule_trace_done","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"sandbox","step_order":20,"execution_order":280,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_SANDBOX_V1","status":"ACTIVE","required_evidence_keys":["sandbox_run","step_result","blocking_codes","functional_case_receipts","negative_scope_cases","exact_candidate_revision"],"updated_at":"2026-12-06 03:59:37.308349+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"schema_depth_validation","step_order":35,"execution_order":220,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_SCHEMA_DEPTH_VALIDATION_V1","status":"ACTIVE","required_evidence_keys":["schema_depth_verified","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."},{"operation_code":"CREACION_SKILL_LF","step_id":"step_depth_validation","step_order":30,"execution_order":170,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_STEP_DEPTH_VALIDATION_V1","status":"ACTIVE","required_evidence_keys":["step_depth_verified","step_result","blocking_codes"],"updated_at":"2026-10-06 19:54:33.993271+00","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase."}]$snapshot$::jsonb);
CREATE TABLE public.lf_operation_step_contracts AS SELECT * FROM sc08_baseline.lf_operation_step_contracts;
ALTER TABLE public.lf_operation_step_contracts ADD COLUMN contract_code text,ADD COLUMN blocking_code text,ADD COLUMN resolver_ref text,ADD COLUMN next_if_pass text,ADD COLUMN next_if_blocked text;
INSERT INTO public.lf_operation_step_contracts SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_step_contracts,$sc10b$[{"notes":"Supabase-only operational contract. No Drive dereference. Existing SKILL identity only; GOV-034 coverage manifest enforced.","status":"ACTIVE_ENFORCEMENT","purpose":"Leer baseline exacta y BEFORE.","step_id":"baseline_read","created_at":"2026-08-27T17:53:13.61427+00:00","step_order":30,"updated_at":"2026-08-27T17:53:13.61427+00:00","next_if_pass":"change_scope","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_ACTUALIZACION_SKILL_LF_BASELINE_READ_NOT_CLEAN","contract_code":"CONTRACT-ACTUALIZACION-SKILL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"ACTUALIZACION_SKILL_LF","output_payload":["baseline_revision","baseline_files","before_evidence"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["baseline_revision","baseline_files","before_evidence"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":30,"mini_judge_code":"JUDGE-ACTUALIZACION-SKILL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["baseline_revision","baseline_files","before_evidence"],"created_by_execution_id":"USER_AUTH_LEARNING_ENGINE_MERGE_20260827","updated_by_execution_id":null},{"notes":"Supabase-only operational contract. No Drive dereference. Existing SKILL identity only; GOV-034 coverage manifest enforced.","status":"ACTIVE_ENFORCEMENT","purpose":"Definir patch mínimo del SKILL, preservaciones y evidence ceiling.","step_id":"change_scope","created_at":"2026-08-27T17:53:13.61427+00:00","step_order":40,"updated_at":"2026-08-27T17:53:13.61427+00:00","next_if_pass":"regression_plan","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_ACTUALIZACION_SKILL_LF_CHANGE_SCOPE_NOT_CLEAN","contract_code":"CONTRACT-ACTUALIZACION-SKILL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"ACTUALIZACION_SKILL_LF","output_payload":["defect","root_cause","minimal_patch_scope","preserved_constraints","evidence_ceiling"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["defect","root_cause","minimal_patch_scope","preserved_constraints","evidence_ceiling"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":40,"mini_judge_code":"JUDGE-ACTUALIZACION-SKILL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["defect","root_cause","minimal_patch_scope","preserved_constraints","evidence_ceiling"],"created_by_execution_id":"USER_AUTH_LEARNING_ENGINE_MERGE_20260827","updated_by_execution_id":null},{"notes":"Supabase-only operational contract. No Drive dereference. Existing SKILL identity only; GOV-034 coverage manifest enforced.","status":"ACTIVE_ENFORCEMENT","purpose":"Cerrar sólo con gates limpios.","step_id":"close","created_at":"2026-08-27T17:53:13.61427+00:00","step_order":120,"updated_at":"2026-08-27T17:53:13.61427+00:00","next_if_pass":"report_output","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_ACTUALIZACION_SKILL_LF_CLOSE_NOT_CLEAN","contract_code":"CONTRACT-ACTUALIZACION-SKILL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"ACTUALIZACION_SKILL_LF","output_payload":["all_required_steps_clean","open_blockers","runtime_unchanged","no_auto_promotion"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["all_required_steps_clean","open_blockers","runtime_unchanged","no_auto_promotion"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":120,"mini_judge_code":"JUDGE-ACTUALIZACION-SKILL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["all_required_steps_clean","open_blockers","runtime_unchanged","no_auto_promotion"],"created_by_execution_id":"USER_AUTH_LEARNING_ENGINE_MERGE_20260827","updated_by_execution_id":null},{"notes":"Supabase-only operational contract. No Drive dereference. Existing SKILL identity only; GOV-034 coverage manifest enforced.","status":"ACTIVE_ENFORCEMENT","purpose":"Ejecutar validators y negativos estructurales.","step_id":"deterministic_validation","created_at":"2026-08-27T17:53:13.61427+00:00","step_order":90,"updated_at":"2026-08-27T17:53:13.61427+00:00","next_if_pass":"semantic_judge","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_ACTUALIZACION_SKILL_LF_DETERMINISTIC_VALIDATION_NOT_CLEAN","contract_code":"CONTRACT-ACTUALIZACION-SKILL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"ACTUALIZACION_SKILL_LF","output_payload":["validator_result","malformed_input_result","negative_regressions"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["validator_result","malformed_input_result","negative_regressions"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":90,"mini_judge_code":"JUDGE-ACTUALIZACION-SKILL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["validator_result","malformed_input_result","negative_regressions"],"created_by_execution_id":"USER_AUTH_LEARNING_ENGINE_MERGE_20260827","updated_by_execution_id":null},{"notes":"Supabase-only operational contract. No Drive dereference. Existing SKILL identity only; GOV-034 coverage manifest enforced.","status":"ACTIVE_ENFORCEMENT","purpose":"Verificar exact-head y archivos.","step_id":"github_readback","created_at":"2026-08-27T17:53:13.61427+00:00","step_order":80,"updated_at":"2026-08-27T17:53:13.61427+00:00","next_if_pass":"deterministic_validation","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_ACTUALIZACION_SKILL_LF_GITHUB_READBACK_NOT_CLEAN","contract_code":"CONTRACT-ACTUALIZACION-SKILL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"ACTUALIZACION_SKILL_LF","output_payload":["exact_head","readback_files","sha_match","identity_preserved"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["exact_head","readback_files","sha_match","identity_preserved"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":80,"mini_judge_code":"JUDGE-ACTUALIZACION-SKILL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["exact_head","readback_files","sha_match","identity_preserved"],"created_by_execution_id":"USER_AUTH_LEARNING_ENGINE_MERGE_20260827","updated_by_execution_id":null},{"notes":"Supabase-only operational contract. No Drive dereference. Existing SKILL identity only; GOV-034 coverage manifest enforced.","status":"ACTIVE_ENFORCEMENT","purpose":"Aplicar patch candidato mínimo.","step_id":"github_write","created_at":"2026-08-27T17:53:13.61427+00:00","step_order":70,"updated_at":"2026-08-27T17:53:13.61427+00:00","next_if_pass":"github_readback","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_ACTUALIZACION_SKILL_LF_GITHUB_WRITE_NOT_CLEAN","contract_code":"CONTRACT-ACTUALIZACION-SKILL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"ACTUALIZACION_SKILL_LF","output_payload":["branch","written_files","commit_sha","identity_preserved"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["branch","written_files","commit_sha","identity_preserved"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":70,"mini_judge_code":"JUDGE-ACTUALIZACION-SKILL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["branch","written_files","commit_sha","identity_preserved"],"created_by_execution_id":"USER_AUTH_LEARNING_ENGINE_MERGE_20260827","updated_by_execution_id":null},{"notes":"Supabase-only operational contract. No Drive dereference. Existing SKILL identity only; GOV-034 coverage manifest enforced.","status":"ACTIVE_ENFORCEMENT","purpose":"Crear execution_id pre-write.","step_id":"init_execution","created_at":"2026-08-27T17:53:13.61427+00:00","step_order":0,"updated_at":"2026-08-27T17:53:13.61427+00:00","next_if_pass":"router","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_ACTUALIZACION_SKILL_LF_INIT_EXECUTION_NOT_CLEAN","contract_code":"CONTRACT-ACTUALIZACION-SKILL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"ACTUALIZACION_SKILL_LF","output_payload":["execution_id_created","target_code","target_path"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["execution_id_created","target_code","target_path"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":0,"mini_judge_code":"JUDGE-ACTUALIZACION-SKILL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["execution_id_created","target_code","target_path"],"created_by_execution_id":"USER_AUTH_LEARNING_ENGINE_MERGE_20260827","updated_by_execution_id":null},{"notes":"Supabase-only operational contract. No Drive dereference. Existing SKILL identity only; GOV-034 coverage manifest enforced.","status":"ACTIVE_ENFORCEMENT","purpose":"Exigir binding previo al write.","step_id":"pre_write_execution_binding_gate","created_at":"2026-08-27T17:53:13.61427+00:00","step_order":60,"updated_at":"2026-08-27T17:53:13.61427+00:00","next_if_pass":"github_write","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_ACTUALIZACION_SKILL_LF_PRE_WRITE_EXECUTION_BINDING_GATE_NOT_CLEAN","contract_code":"CONTRACT-ACTUALIZACION-SKILL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"ACTUALIZACION_SKILL_LF","output_payload":["execution_id","target_code","target_path","write_plan","pre_write_gate_passed"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["execution_id","target_code","target_path","write_plan","pre_write_gate_passed"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":60,"mini_judge_code":"JUDGE-ACTUALIZACION-SKILL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["execution_id","target_code","target_path","write_plan","pre_write_gate_passed"],"created_by_execution_id":"USER_AUTH_LEARNING_ENGINE_MERGE_20260827","updated_by_execution_id":null},{"notes":"Supabase-only operational contract. No Drive dereference. Existing SKILL identity only; GOV-034 coverage manifest enforced.","status":"ACTIVE_ENFORCEMENT","purpose":"Resolver exactamente un SKILL existente sin crear uno nuevo.","step_id":"skill_resolve","created_at":"2026-08-27T17:53:13.61427+00:00","step_order":20,"updated_at":"2026-08-27T17:53:13.61427+00:00","next_if_pass":"baseline_read","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_ACTUALIZACION_SKILL_LF_PROFILE_RESOLVE_NOT_CLEAN","contract_code":"CONTRACT-ACTUALIZACION-SKILL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"ACTUALIZACION_SKILL_LF","output_payload":["codigo_activo","skill_identity","repo_path","exact_skill_resolved"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["codigo_activo","skill_identity","repo_path","exact_skill_resolved"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":20,"mini_judge_code":"JUDGE-ACTUALIZACION-SKILL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["codigo_activo","skill_identity","repo_path","exact_skill_resolved"],"created_by_execution_id":"USER_AUTH_LEARNING_ENGINE_MERGE_20260827","updated_by_execution_id":null},{"notes":"Supabase-only operational contract. No Drive dereference. Existing SKILL identity only; GOV-034 coverage manifest enforced.","status":"ACTIVE_ENFORCEMENT","purpose":"Repetir BEFORE/adversariales/holdout fresco y demostrar no regresión.","step_id":"regression_after","created_at":"2026-08-27T17:53:13.61427+00:00","step_order":110,"updated_at":"2026-08-27T17:53:13.61427+00:00","next_if_pass":"close","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_ACTUALIZACION_SKILL_LF_REGRESSION_AFTER_NOT_CLEAN","contract_code":"CONTRACT-ACTUALIZACION-SKILL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"ACTUALIZACION_SKILL_LF","output_payload":["before_after_matrix","adversarial_result","fresh_holdout_result"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["before_after_matrix","adversarial_result","fresh_holdout_result"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":110,"mini_judge_code":"JUDGE-ACTUALIZACION-SKILL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["before_after_matrix","adversarial_result","fresh_holdout_result"],"created_by_execution_id":"USER_AUTH_LEARNING_ENGINE_MERGE_20260827","updated_by_execution_id":null},{"notes":"Supabase-only operational contract. No Drive dereference. Existing SKILL identity only; GOV-034 coverage manifest enforced.","status":"ACTIVE_ENFORCEMENT","purpose":"Definir positivos, negativos, adversariales y holdout fresco.","step_id":"regression_plan","created_at":"2026-08-27T17:53:13.61427+00:00","step_order":50,"updated_at":"2026-08-27T17:53:13.61427+00:00","next_if_pass":"pre_write_execution_binding_gate","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_ACTUALIZACION_SKILL_LF_REGRESSION_PLAN_NOT_CLEAN","contract_code":"CONTRACT-ACTUALIZACION-SKILL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"ACTUALIZACION_SKILL_LF","output_payload":["positive_cases","negative_cases","adversarial_cases","holdout"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["positive_cases","negative_cases","adversarial_cases","holdout"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":50,"mini_judge_code":"JUDGE-ACTUALIZACION-SKILL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["positive_cases","negative_cases","adversarial_cases","holdout"],"created_by_execution_id":"USER_AUTH_LEARNING_ENGINE_MERGE_20260827","updated_by_execution_id":null},{"notes":"Supabase-only operational contract. No Drive dereference. Existing SKILL identity only; GOV-034 coverage manifest enforced.","status":"ACTIVE_ENFORCEMENT","purpose":"Emitir resumen de cierre.","step_id":"report_output","created_at":"2026-08-27T17:53:13.61427+00:00","step_order":130,"updated_at":"2026-08-27T17:53:13.61427+00:00","next_if_pass":null,"resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_ACTUALIZACION_SKILL_LF_REPORT_OUTPUT_NOT_CLEAN","contract_code":"CONTRACT-ACTUALIZACION-SKILL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"ACTUALIZACION_SKILL_LF","output_payload":["result","exact_head","evidence_refs","open_blockers","next_gate"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["result","exact_head","evidence_refs","open_blockers","next_gate"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":130,"mini_judge_code":"JUDGE-ACTUALIZACION-SKILL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["result","exact_head","evidence_refs","open_blockers","next_gate"],"created_by_execution_id":"USER_AUTH_LEARNING_ENGINE_MERGE_20260827","updated_by_execution_id":null},{"notes":"Supabase-only operational contract. No Drive dereference. Existing SKILL identity only; GOV-034 coverage manifest enforced.","status":"ACTIVE_ENFORCEMENT","purpose":"Resolver ACT-0001 y clasificar modificación.","step_id":"router","created_at":"2026-08-27T17:53:13.61427+00:00","step_order":10,"updated_at":"2026-08-27T17:53:13.61427+00:00","next_if_pass":"skill_resolve","resolver_ref":"public.v_lf_fuente_operativa.ACT-0001 + public.lf_operation_registry","blocking_code":"BLOCKED_ACTUALIZACION_SKILL_LF_ROUTER_NOT_CLEAN","contract_code":"CONTRACT-ACTUALIZACION-SKILL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"ACTUALIZACION_SKILL_LF","output_payload":["router_read","action"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["router_read","action"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":10,"mini_judge_code":"JUDGE-ACTUALIZACION-SKILL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["router_read","action"],"created_by_execution_id":"USER_AUTH_LEARNING_ENGINE_MERGE_20260827","updated_by_execution_id":null},{"notes":"Supabase-only operational contract. No Drive dereference. Existing SKILL identity only; GOV-034 coverage manifest enforced.","status":"ACTIVE_ENFORCEMENT","purpose":"Evaluar semántica, autoridad, directionality, upstream validity, evidence ceiling, coverage manifest y consistencia Router/direct.","step_id":"semantic_judge","created_at":"2026-08-27T17:53:13.61427+00:00","step_order":100,"updated_at":"2026-08-27T17:53:13.61427+00:00","next_if_pass":"regression_after","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_ACTUALIZACION_SKILL_LF_SEMANTIC_JUDGE_NOT_CLEAN","contract_code":"CONTRACT-ACTUALIZACION-SKILL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"ACTUALIZACION_SKILL_LF","output_payload":["semantic_judge_result","authority_checks","directionality_checks","upstream_validity_checks","evidence_ceiling_check","coverage_manifest","router_direct_consistency"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["semantic_judge_result","authority_checks","directionality_checks","upstream_validity_checks","evidence_ceiling_check","coverage_manifest","router_direct_consistency"],"must_match_step_purpose":true,"coverage_manifest_complete":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":100,"mini_judge_code":"JUDGE-ACTUALIZACION-SKILL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["semantic_judge_result","authority_checks","directionality_checks","upstream_validity_checks","evidence_ceiling_check","coverage_manifest","router_direct_consistency"],"created_by_execution_id":"USER_AUTH_LEARNING_ENGINE_MERGE_20260827","updated_by_execution_id":null}]$sc10b$::jsonb);

WITH q AS (SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_step_contracts,$sc10b$[{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Leer contrato operativo aplicable a CREACION_SKILL_LF antes de diseñar outputs.","step_id":"contract_read","created_at":"2026-06-13T06:48:28.459916+00:00","step_order":4,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"GITHUB_API_LF_READER","blocking_code":"BLOCKED_CONTRACT_READ_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_CONTRACT_READ_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","contract_read"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"contract_read","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"contract_read","invented_source_or_destination":true},"execution_order":50,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CONTRACT_READ_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["contract_read","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Validar destino permitido de escritura contra Supabase y GitHub antes de proponer ruta final.","step_id":"destination_validate","created_at":"2026-06-13T06:48:28.459916+00:00","step_order":6,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.v_lf_artifact_destination_registry","blocking_code":"BLOCKED_DESTINATION_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_DESTINATION_VALIDATE_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","destination_validated"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"destination_validated","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"destination_validated","invented_source_or_destination":true},"execution_order":70,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DESTINATION_VALIDATE_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["destination_validated","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Verificar que la skill cubre todos los requisitos del intake y no deja secciones obligatorias vacías.","step_id":"completeness","created_at":"2026-06-13T07:15:03.646389+00:00","step_order":17,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_COMPLETENESS_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_COMPLETENESS_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","completeness_verified"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"completeness_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"completeness_verified","invented_source_or_destination":true},"execution_order":250,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_COMPLETENESS_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["completeness_verified","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"Contrato crítico — fuente operativa. Migrado desde patrón CREACION_PERFIL_LF.","status":"ACTIVE","purpose":"Leer fuente operativa vigente en Supabase y confirmar que la operación puede continuar con activo vigente.","step_id":"operational_source","created_at":"2026-06-10T15:58:11.842132+00:00","step_order":2,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"v_lf_fuente_operativa","blocking_code":"BLOCKED_OPERATIONAL_SOURCE_NOT_READ","contract_code":"CONTRACT_CREACION_SKILL_LF_OPERATIONAL_SOURCE_V1","execution_sql":"SELECT codigo_activo, nombre_canonico, runtime_estado, estado_operativo\nFROM public.v_lf_fuente_operativa\nWHERE estado_operativo IN ('APROBADO', 'ACTIVO')\nORDER BY codigo_activo;","fail_condition":null,"input_required":{"step_input":"supabase_query"},"operation_code":"CREACION_SKILL_LF","output_payload":{"source_read":true,"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"source_read","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"source_read","invented_source_or_destination":true},"execution_order":20,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OPERATIONAL_SOURCE_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["source_read","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Validar que los modos de salida de la skill están definidos y son coherentes entre sí.","step_id":"output_modes_validation","created_at":"2026-06-13T07:14:11.856617+00:00","step_order":36,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_OUTPUT_MODES_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_OUTPUT_MODES_VALIDATION_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","output_modes_verified"],"operation_code":"CREACION_SKILL_LF","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"output_modes_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"output_modes_verified","invented_source_or_destination":true},"execution_order":230,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OUTPUT_MODES_VALIDATION_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["output_modes_verified","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Validar que los overrides de bloqueo de la skill están justificados y no eluden gates.","step_id":"blocking_overrides_validation","created_at":"2026-06-13T07:14:11.856617+00:00","step_order":37,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_BLOCKING_OVERRIDES_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_BLOCKING_OVERRIDES_VALIDATION_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","blocking_overrides_verified"],"operation_code":"CREACION_SKILL_LF","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"blocking_overrides_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"blocking_overrides_verified","invented_source_or_destination":true},"execution_order":240,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_BLOCKING_OVERRIDES_VALIDATION_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["blocking_overrides_verified","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Registrar la evidencia operativa de la skill en el log canónico antes de juzgar contrato y cerrar.","step_id":"evidence_log","created_at":"2026-06-13T07:14:11.856617+00:00","step_order":25,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_EVIDENCE_LOG_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_EVIDENCE_LOG_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","evidence_logged"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"evidence_logged","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"evidence_logged","invented_source_or_destination":true},"execution_order":350,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EVIDENCE_LOG_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["evidence_logged","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Validar que los ejemplos de la skill son suficientes, concretos y representativos del caso de uso.","step_id":"examples_depth_validation","created_at":"2026-06-13T07:14:11.856617+00:00","step_order":32,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_EXAMPLES_DEPTH_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_EXAMPLES_DEPTH_VALIDATION_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","examples_depth_verified"],"operation_code":"CREACION_SKILL_LF","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"examples_depth_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"examples_depth_verified","invented_source_or_destination":true},"execution_order":190,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EXAMPLES_DEPTH_VALIDATION_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["examples_depth_verified","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Validar formulario mínimo y transformar la solicitud en payload operativo completo para la skill.","step_id":"intake","created_at":"2026-06-13T06:48:28.459916+00:00","step_order":8,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_INTAKE_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_INTAKE_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","skill_intake_payload"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"skill_intake_payload","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"skill_intake_payload","invented_source_or_destination":true},"execution_order":80,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_INTAKE_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["skill_intake_payload","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Validar que el mini-judge de la skill evalúa con criterios profundos y no superficiales.","step_id":"judge_depth_validation","created_at":"2026-06-13T07:14:11.856617+00:00","step_order":34,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_JUDGE_DEPTH_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_JUDGE_DEPTH_VALIDATION_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","judge_depth_verified"],"operation_code":"CREACION_SKILL_LF","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"judge_depth_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"judge_depth_verified","invented_source_or_destination":true},"execution_order":210,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_JUDGE_DEPTH_VALIDATION_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["judge_depth_verified","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Validar la profundidad interna del pack de la skill: estructura, secciones y contenido mínimo.","step_id":"pack_internal_depth_validation","created_at":"2026-06-13T07:14:11.856617+00:00","step_order":31,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_PACK_DEPTH_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_PACK_INTERNAL_DEPTH_VALIDATION_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","pack_depth_verified"],"operation_code":"CREACION_SKILL_LF","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"pack_depth_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"pack_depth_verified","invented_source_or_destination":true},"execution_order":180,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PACK_INTERNAL_DEPTH_VALIDATION_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["pack_depth_verified","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"Contrato crítico — evita duplicidad de skills.","status":"ACTIVE","purpose":"Buscar duplicidad o skill aplicable antes de crear un nuevo candidato.","step_id":"duplicate_check","created_at":"2026-06-10T15:58:11.842132+00:00","step_order":9,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"v_lf_fuente_operativa + lf_activos","blocking_code":"BLOCKED_DUPLICATE_CHECK_NOT_DONE","contract_code":"CONTRACT_CREACION_SKILL_LF_DUPLICATE_CHECK_V1","execution_sql":"SELECT codigo_activo, nombre_canonico, estado_operativo, runtime_estado\nFROM public.v_lf_fuente_operativa\nWHERE nombre_canonico ILIKE '%' || :nombre_propuesto || '%'\n   OR codigo_activo = :activo_codigo\nLIMIT 5;","fail_condition":null,"input_required":{"step_input":"nombre_skill_propuesta"},"operation_code":"CREACION_SKILL_LF","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[],"duplicate_checked":true},"pass_condition":{"must_have_evidence":"duplicate_checked","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"duplicate_checked","invented_source_or_destination":true},"execution_order":90,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DUPLICATE_CHECK_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["duplicate_checked","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Consultar inventario/estructura real del repositorio para evitar rutas inventadas.","step_id":"repo_inventory_full","created_at":"2026-06-13T06:48:28.459916+00:00","step_order":5,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"GITHUB_API_LF_READER","blocking_code":"BLOCKED_REPO_INVENTORY_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_REPO_INVENTORY_FULL_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","repo_inventory_read"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"repo_inventory_read","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"repo_inventory_read","invented_source_or_destination":true},"execution_order":60,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPO_INVENTORY_FULL_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["repo_inventory_read","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Aplicar la rúbrica de calidad a la skill y obtener puntajes trazables por criterio antes del sandbox.","step_id":"rubric","created_at":"2026-06-13T07:15:03.646389+00:00","step_order":19,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_RUBRIC_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_RUBRIC_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","rubric_scored"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"rubric_scored","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"rubric_scored","invented_source_or_destination":true},"execution_order":270,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RUBRIC_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["rubric_scored","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Trazar cada regla de la skill hasta su fuente en el research pack para garantizar trazabilidad total.","step_id":"rule_trace","created_at":"2026-06-13T07:15:03.646389+00:00","step_order":22,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_RULE_TRACE_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_RULE_TRACE_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","rule_trace_done"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"rule_trace_done","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"rule_trace_done","invented_source_or_destination":true},"execution_order":300,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RULE_TRACE_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["rule_trace_done","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"Contrato crítico — puerta de entrada. Migrado desde patrón CREACION_PERFIL_LF.\n[SUPABASE_ONLY_ROUTER_20260827] Router resolution is Supabase-only. Do not dereference Google Drive/Docs for operational routing; ACT-0001 external document references are historical provenance only.","status":"ACTIVE","purpose":"Determinar que la solicitud pertenece al flujo operativo correcto y no entrar directo a skills sin Router.","step_id":"router","created_at":"2026-06-10T15:58:11.842132+00:00","step_order":1,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.v_lf_fuente_operativa.ACT-0001 + public.lf_operation_step_contracts/CREACION_SKILL_LF/router","blocking_code":"BLOCKED_ROUTER_NOT_READ","contract_code":"CONTRACT_CREACION_SKILL_LF_ROUTER_V1","execution_sql":"SELECT codigo_activo, runtime_estado, estado_operativo\nFROM public.v_lf_fuente_operativa\nWHERE estado_operativo IN ('APROBADO', 'ACTIVO')\n  AND runtime_estado ILIKE '%APROBADO%'\nLIMIT 5;","fail_condition":null,"input_required":{"step_input":"solicitud_operativa"},"operation_code":"CREACION_SKILL_LF","output_payload":{"router_read":true,"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"router_read","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"router_read","invented_source_or_destination":true},"execution_order":10,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_ROUTER_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["router_read","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Verificar que el pack de evidencia operativa de la skill está completo y respaldado, sin huecos.","step_id":"operational_evidence_pack_check","created_at":"2026-06-13T07:15:03.646389+00:00","step_order":16,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.v_lf_artifact_pack_template_registry","blocking_code":"BLOCKED_EVIDENCE_PACK_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_OPERATIONAL_EVIDENCE_PACK_CHECK_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","evidence_pack_checked"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"evidence_pack_checked","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"evidence_pack_checked","invented_source_or_destination":true},"execution_order":160,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_OPERATIONAL_EVIDENCE_PACK_CHECK_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["evidence_pack_checked","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Resolver matriz/repositorios autorizados para el tipo de artefacto sin hardcodear destino en instrucciones.","step_id":"repo_matrix_read","created_at":"2026-06-13T06:48:28.459916+00:00","step_order":3,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"GITHUB_API_LF_READER","blocking_code":"BLOCKED_REPO_MATRIX_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_REPO_MATRIX_READ_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","repo_matrix_read"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"repo_matrix_read","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"repo_matrix_read","invented_source_or_destination":true},"execution_order":40,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPO_MATRIX_READ_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["repo_matrix_read","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Generar el reporte final de salida de la skill en el formato operativo obligatorio con evidencia.","step_id":"report_output","created_at":"2026-06-13T07:14:11.856617+00:00","step_order":28,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":null,"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_REPORT_OUTPUT_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_REPORT_OUTPUT_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","report_generated"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"report_generated","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"report_generated","invented_source_or_destination":true},"execution_order":380,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPORT_OUTPUT_V1","next_if_blocked":null,"required_evidence_keys":["report_generated","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Definir la matriz de decisiones de la skill con condiciones mutuamente excluyentes y resultados deterministas.","step_id":"decision_matrix","created_at":"2026-06-13T07:15:03.646389+00:00","step_order":14,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_DECISION_MATRIX_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_DECISION_MATRIX_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","decision_matrix_built"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"decision_matrix_built","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"decision_matrix_built","invented_source_or_destination":true},"execution_order":140,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_DECISION_MATRIX_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["decision_matrix_built","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Validar que las evaluaciones de la skill cubren los casos críticos con profundidad suficiente.","step_id":"evals_depth_validation","created_at":"2026-06-13T07:14:11.856617+00:00","step_order":33,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_EVALS_DEPTH_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_EVALS_DEPTH_VALIDATION_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","evals_depth_verified"],"operation_code":"CREACION_SKILL_LF","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"evals_depth_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"evals_depth_verified","invented_source_or_destination":true},"execution_order":200,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_EVALS_DEPTH_VALIDATION_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["evals_depth_verified","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Construir el pack de investigación que fundamenta la skill con fuentes y evidencia verificable, sin inventar datos.","step_id":"research_pack","created_at":"2026-06-13T07:15:03.646389+00:00","step_order":12,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_RESEARCH_PACK_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_RESEARCH_PACK_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","research_pack_built"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"research_pack_built","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"research_pack_built","invented_source_or_destination":true},"execution_order":120,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RESEARCH_PACK_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["research_pack_built","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Transformar los hallazgos del research pack en una matriz trazable de reglas operativas de la skill.","step_id":"research_to_rules_matrix","created_at":"2026-06-13T07:15:03.646389+00:00","step_order":13,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_RESEARCH_TO_RULES_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_RESEARCH_TO_RULES_MATRIX_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","rules_matrix_built"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"rules_matrix_built","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"rules_matrix_built","invented_source_or_destination":true},"execution_order":130,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RESEARCH_TO_RULES_MATRIX_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["rules_matrix_built","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Validar que el schema de la skill está completo con tipos y constraints correctos.","step_id":"schema_depth_validation","created_at":"2026-06-13T07:14:11.856617+00:00","step_order":35,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_SCHEMA_DEPTH_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_SCHEMA_DEPTH_VALIDATION_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","schema_depth_verified"],"operation_code":"CREACION_SKILL_LF","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"schema_depth_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"schema_depth_verified","invented_source_or_destination":true},"execution_order":220,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_SCHEMA_DEPTH_VALIDATION_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["schema_depth_verified","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Validar que cada paso de la skill tiene profundidad operativa real y no es placeholder genérico.","step_id":"step_depth_validation","created_at":"2026-06-13T07:14:11.856617+00:00","step_order":30,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_STEP_DEPTH_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_STEP_DEPTH_VALIDATION_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","step_depth_verified"],"operation_code":"CREACION_SKILL_LF","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"step_depth_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"step_depth_verified","invented_source_or_destination":true},"execution_order":170,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_STEP_DEPTH_VALIDATION_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["step_depth_verified","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":" | GOV-TRANSVERSAL-INIT-EXECUTION-LOT6-20260829: legacy init regularized deterministic using existing execution_sql.","status":"ACTIVE","purpose":"Crear registro obligatorio en lf_operation_execution antes de ejecutar cualquier paso.","step_id":"init_execution","created_at":"2026-06-18T06:34:47.989926+00:00","step_order":0,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_execution","blocking_code":"EXECUTION_INIT_FAILED","contract_code":"CONTRACT_CREACION_SKILL_S0A_INIT_EXECUTION_V1","execution_sql":"INSERT INTO public.lf_operation_execution (execution_id, operation_code, target_type, target_code, status) VALUES (gen_random_uuid()::text, 'CREACION_SKILL_LF', 'SKILL', :activo_codigo, 'IN_PROGRESS') RETURNING execution_id, operation_code, status, started_at;","fail_condition":{"wrong_status":true,"wrong_target_type":true,"wrong_operation_code":true,"execution_init_failed":true,"execution_row_missing":true},"input_required":[],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"status_exact":"IN_PROGRESS","target_type_exact":"SKILL","must_have_evidence":["execution_row_created","execution_id","operation_code","target_type","status"],"must_not_be_generic":true,"operation_code_exact":"CREACION_SKILL_LF"},"block_condition":{},"execution_order":0,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_INIT_EXECUTION","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["execution_row_created","execution_id","operation_code","target_type","status","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"Materialized from governed Skill v0.7 source; no parallel runtime.","status":"ACTIVE","purpose":"Bloquear cualquier intento de ejecutar o cerrar sólo una fracción del protocolo obligatorio de creación de Skill.","step_id":"partial_scope_guard","created_at":"2026-10-06T19:54:33.993271+00:00","step_order":38,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_PARTIAL_SCOPE_GUARD_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_PARTIAL_SCOPE_GUARD_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","complete_operation_scope_confirmed_or_blocked"],"operation_code":"CREACION_SKILL_LF","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[],"complete_operation_scope_confirmed_or_blocked":true},"pass_condition":{"must_have_evidence":"complete_operation_scope_confirmed_or_blocked","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"complete_operation_scope_confirmed_or_blocked","invented_source_or_destination":true},"execution_order":310,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PARTIAL_SCOPE_GUARD_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["complete_operation_scope_confirmed_or_blocked","step_result","blocking_codes"],"created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase. | CREATION_FACTORY_PARITY_REPAIR_V1: pre-write now binds exact write_plan + hash.","status":"ACTIVE","purpose":"Vincular la ejecución a evidencia real verificable antes de cualquier escritura de la skill; bloquear si no hay binding.","step_id":"pre_write_execution_binding_gate","created_at":"2026-06-13T07:14:11.856617+00:00","step_order":29,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_PRE_WRITE_BINDING_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_PRE_WRITE_EXECUTION_BINDING_GATE_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","execution_binding_verified"],"operation_code":"CREACION_SKILL_LF","output_payload":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"pass_condition":{"must_have_evidence":"execution_binding_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"execution_binding_verified","invented_source_or_destination":true},"execution_order":320,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PRE_WRITE_EXECUTION_BINDING_GATE_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["execution_binding_verified","write_plan","write_plan_hash","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase. | CREATION_FACTORY_PARITY_REPAIR_V1: write must match bound write_plan.","status":"ACTIVE","purpose":"Escribir únicamente archivos autorizados por write_plan y pre-write gate.","step_id":"github_write","created_at":"2026-06-10T15:58:11.842132+00:00","step_order":23,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"GITHUB_API_LF_WRITER","blocking_code":"BLOCKED_GITHUB_WRITE_FAILED","contract_code":"CONTRACT_CREACION_SKILL_LF_GITHUB_WRITE_V1","execution_sql":null,"fail_condition":null,"input_required":{"step_input":"write_plan_autorizado"},"operation_code":"CREACION_SKILL_LF","output_payload":{"commit_sha":"","step_result":"PASS|BLOCKED","written_files":[],"partial_write_detected":false},"pass_condition":{"blocked_if":["github_token_missing","write_failed","partial_write_detected_true","written_path_outside_write_plan","commit_sha_missing","file_sha_missing_for_required_file"],"criticality":"CRITICAL_BLOCKING","no_close_if":["unverified_write","partial_write"],"pass_minimum":["writer_called_only_after_pre_write_gate","all_written_paths_in_write_plan","commit_sha_returned","file_sha_returned_for_each_written_file","partial_write_detected_false"]},"block_condition":{"sha_missing":"BLOCKED_WRITE_EVIDENCE_MISSING","write_failed":"BLOCKED_GITHUB_WRITE_FAILED","partial_write":"BLOCKED_PARTIAL_GITHUB_WRITE","token_missing":"BLOCKED_MISSING_GITHUB_TOKEN","path_outside_plan":"BLOCKED_WRITE_OUTSIDE_PLAN"},"execution_order":330,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GITHUB_WRITE_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["repo","branch","written_files","commit_sha","partial_write_detected","write_plan_hash","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase. | CREATION_FACTORY_PARITY_REPAIR_V1: readback must match exact write receipt.","status":"ACTIVE","purpose":"Leer de vuelta archivos escritos y verificar SHA/hash/ruta.","step_id":"github_readback","created_at":"2026-06-10T15:58:11.842132+00:00","step_order":24,"updated_at":"2026-10-06T19:54:33.993271+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"GITHUB_API_LF_READER","blocking_code":"BLOCKED_GITHUB_READBACK_FAILED","contract_code":"CONTRACT_CREACION_SKILL_LF_GITHUB_READBACK_V1","execution_sql":null,"fail_condition":null,"input_required":{"step_input":"written_files_list"},"operation_code":"CREACION_SKILL_LF","output_payload":{"step_result":"PASS|BLOCKED","readback_files":[],"sha_match_status":"PASS|FAIL"},"pass_condition":{"blocked_if":["required_file_not_found","sha_mismatch","content_hash_mismatch","readback_failed","file_count_mismatch"],"criticality":"CRITICAL_BLOCKING","no_close_if":["unverified_readback"],"pass_minimum":["readback_called_after_write","all_required_written_files_read","file_sha_matches_expected_when_provided","readback_file_count_matches_written_files"]},"block_condition":{"sha_mismatch":"BLOCKED_GITHUB_READBACK_SHA_MISMATCH","hash_mismatch":"BLOCKED_GITHUB_READBACK_CONTENT_HASH_MISMATCH","count_mismatch":"BLOCKED_GITHUB_READBACK_COUNT_MISMATCH","file_not_found":"BLOCKED_GITHUB_READBACK_FILE_NOT_FOUND","readback_failed":"BLOCKED_GITHUB_READBACK_FAILED"},"execution_order":340,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GITHUB_READBACK_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["repo","branch","readback_files","sha_match_status","files_count","commit_sha","write_plan_hash","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"notes":null,"status":"ACTIVE","purpose":"Verificar ACT-0043 como activo creador aplicable antes de generar skill.","step_id":"creator_asset","created_at":"2026-06-13T06:48:28.459916+00:00","step_order":7,"updated_at":"2026-12-06T03:59:37.308349+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.v_lf_fuente_operativa.ACT-0043","blocking_code":"BLOCKED_CREATOR_ASSET_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_CREATOR_ASSET_V1","execution_sql":"SELECT codigo_activo, nombre_canonico, runtime_estado, estado_operativo\nFROM public.v_lf_fuente_operativa\nWHERE codigo_activo IN ('ACT-0043', 'ACT-0045')\n  AND runtime_estado ILIKE '%APROBADO%';","fail_condition":null,"input_required":["skill_request_packet","operation_steps","act0043_checked"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"act0043_checked","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"act0043_checked","invented_source_or_destination":true},"execution_order":30,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CREATOR_ASSET_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["act0043_checked","step_result","blocking_codes","identity_source_ref"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Clasificar el tipo de skill, dominio, alcance y roles de destino requeridos.","step_id":"classification","created_at":"2026-06-13T06:48:28.459916+00:00","step_order":10,"updated_at":"2026-12-06T03:59:37.308349+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_CLASSIFICATION_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_CLASSIFICATION_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","classification_payload"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"classification_payload","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"classification_payload","invented_source_or_destination":true},"execution_order":100,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CLASSIFICATION_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["classification_payload","step_result","blocking_codes","business_scope","authorized_businesses","scope_authority_ref"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Decidir si la skill debe ser genérica reutilizable o específica de dominio, evitando duplicar capacidades existentes.","step_id":"generic_vs_specific","created_at":"2026-06-13T07:15:03.646389+00:00","step_order":11,"updated_at":"2026-12-06T03:59:37.308349+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_GENERIC_VS_SPECIFIC_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_GENERIC_VS_SPECIFIC_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","generic_vs_specific_decided"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"generic_vs_specific_decided","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"generic_vs_specific_decided","invented_source_or_destination":true},"execution_order":110,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GENERIC_VS_SPECIFIC_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["generic_vs_specific_decided","step_result","blocking_codes","reuse_assessment","scope_justification"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Diseñar la estructura canónica de la skill alineada a la convención de nombrado y arquitectura del portafolio.","step_id":"canonical_design","created_at":"2026-06-13T07:15:03.646389+00:00","step_order":15,"updated_at":"2026-12-06T03:59:37.308349+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_CANONICAL_DESIGN_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_CANONICAL_DESIGN_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","canonical_design_done"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"canonical_design_done","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"canonical_design_done","invented_source_or_destination":true},"execution_order":150,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CANONICAL_DESIGN_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["canonical_design_done","step_result","blocking_codes","selection_descriptor","consumer_justifications","input_output_contract_refs","execution_binding_plan"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Verificar compatibilidad de la skill con activos rectores, router y contratos vigentes del portafolio.","step_id":"compatibility","created_at":"2026-06-13T07:15:03.646389+00:00","step_order":18,"updated_at":"2026-12-06T03:59:37.308349+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_COMPATIBILITY_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_COMPATIBILITY_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","compatibility_verified"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"compatibility_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"compatibility_verified","invented_source_or_destination":true},"execution_order":260,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_COMPATIBILITY_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["compatibility_verified","step_result","blocking_codes","consumer_authority_readback","business_channel_effect_compatibility","policy_plan_validation"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Ejecutar la skill en sandbox aislado y capturar resultados reales antes de habilitar uso operativo.","step_id":"sandbox","created_at":"2026-06-13T07:15:03.646389+00:00","step_order":20,"updated_at":"2026-12-06T03:59:37.308349+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"GPT_RUNTIME_WITH_SUPABASE_CONTEXT","blocking_code":"BLOCKED_SANDBOX_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_SANDBOX_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","sandbox_run"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"sandbox_run","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"sandbox_run","invented_source_or_destination":true},"execution_order":280,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_SANDBOX_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["sandbox_run","step_result","blocking_codes","functional_case_receipts","negative_scope_cases","exact_candidate_revision"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Generar el manifest canónico de la skill con metadatos, versión y referencias de activos, sin inventar campos.","step_id":"manifest","created_at":"2026-06-13T07:15:03.646389+00:00","step_order":21,"updated_at":"2026-12-06T03:59:37.308349+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_MANIFEST_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_MANIFEST_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","manifest_built"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"manifest_built","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"manifest_built","invented_source_or_destination":true},"execution_order":290,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_MANIFEST_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["manifest_built","step_result","blocking_codes","association_plan","catalog_plan","descriptor_plan","revision_binding"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Juzgar el cumplimiento del contrato operativo de la skill contra la evidencia registrada.","step_id":"contract_judge","created_at":"2026-06-13T07:14:11.856617+00:00","step_order":26,"updated_at":"2026-12-06T03:59:37.308349+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_CONTRACT_JUDGE_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","contract_judged"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"contract_judged","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"contract_judged","invented_source_or_destination":true},"execution_order":360,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CONTRACT_JUDGE_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["contract_judged","step_result","blocking_codes","integral_design_judgment","material_evidence_refs"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"notes":"GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.","status":"ACTIVE","purpose":"Cerrar formalmente el flujo de creación de la skill solo con todos los gates previos en PASS.","step_id":"close","created_at":"2026-06-13T07:14:11.856617+00:00","step_order":27,"updated_at":"2026-12-06T03:59:37.308349+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_CLOSE_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_CLOSE_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","close_verified"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"close_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"close_verified","invented_source_or_destination":true},"execution_order":370,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CLOSE_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["close_verified","step_result","blocking_codes","documentary_gate_receipt","integral_delivery_status","pending_receipts"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"}]$sc10b$::jsonb)) UPDATE public.lf_operation_step_contracts s SET contract_code=q.contract_code,blocking_code=q.blocking_code,resolver_ref=q.resolver_ref,next_if_pass=q.next_if_pass,next_if_blocked=q.next_if_blocked FROM q WHERE s.operation_code=q.operation_code AND s.step_id=q.step_id;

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
INSERT INTO public.v_lf_operation_policy_snapshot SELECT * FROM jsonb_populate_recordset(NULL::public.v_lf_operation_policy_snapshot,$sc10b$[{"required":true,"policy_sha":"2adb62f8b47a599fd6a6ce2ed1f7b545678b15b0283a07dccdc235bea37e3c00","source_ref":"supabase/migrations/20260918050500_lf_s30_github_contract_gate_transversal_closure_v1.sql","policy_code":"POL-LF-OPERATION-LIFECYCLE","policy_name":"POL_LF_OPERATION_LIFECYCLE","policy_role":"GOVERNANCE_LIFECYCLE","tipo_activo":"REGLA","effective_at":"2026-09-18T05:01:27.771472+00:00","operation_code":"ACTUALIZACION_SKILL_LF","policy_payload":{"rules":["FAIL_CLOSED_IF_ANY_REQUIRED_LIFECYCLE_LAYER_MISSING","NO_AUTHORITY_INFERENCE_FROM_SINGLE_STATE_DIMENSION","CANONICAL_OPERATION_CODE_BEFORE_FREE_SEARCH","READBACK_REQUIRED_BEFORE_CLOSE","NO_BINDING_OR_MASSIFICATION_WITHOUT_QUALITY_PERFORMANCE_GOVERNANCE_PASS","TRANSVERSAL_ASSET_MUST_BE_ACTIVE_BEFORE_PASS_CLOSED","TRANSVERSAL_README_MUST_BE_INDEXED_BEFORE_PASS_CLOSED","BIDIRECTIONAL_ASSET_README_READBACK_REQUIRED_BEFORE_CLOSE"],"scope":"TRANSVERSAL_LF_GOVERNANCE","version":"v1.1-operational-closure","authority":"ACT-0001_SUPABASE","principle":"DETERMINISTIC_FIRST_LLM_LAST","policy_kind":"OPERATION_LIFECYCLE_POLICY","minimum_lifecycle":["CURRENT_OPERATION_REGISTRY","ACTIVE_ROUTER_MAPPING","ACTIVE_ENFORCEMENT_CONTRACT","ACTIVE_STEP_CONTRACT"],"closure_requirements":{"validator":"sandbox/lf_contract_gate_test/transversal_asset_readme/validate_active_shared_readmes_v1.py","readme_index":"sandbox/lf_contract_gate_test/transversal_assets/README.md","asset_registry":"public.lf_activos","readme_contract":"lf-transversal-readme-contract/v2","required_readback":true,"required_asset_state":"ACTIVO","transversal_inventory_status":"ACTIVE_SHARED_ENFORCEMENT"}},"policy_version":"v1.1-operational-closure","subtipo_activo":"POLICY_TRANSVERSAL_GOV","policy_updated_at":"2026-09-18T05:01:27.739619+00:00","binding_updated_at":null,"distribution_modes":["DIRECT","ROUTER"]},{"required":true,"policy_sha":"a6bd42d3f6d94c4ae9c16bf1792d26fe85300d038382906f81cca079e77aa22f","source_ref":"supabase/migrations/20260930073000_lf_assurance_completeness_legacy_owner_retirement_v1.sql","policy_code":"POL-LF-POLICY-CONSUMPTION","policy_name":"POL_LF_POLICY_CONSUMPTION","policy_role":"POLICY_CONSUMPTION","tipo_activo":"REGLA","effective_at":"2026-09-30T19:01:59.981942+00:00","operation_code":"ACTUALIZACION_SKILL_LF","policy_payload":{"rules":["RESOLVE_TRANSVERSAL_AND_OPERATION_POLICIES_ONCE","DISTRIBUTE_MINIMUM_REQUIRED_FIELDS","DO_NOT_LOAD_FULL_POLICY_DOCUMENTS_WHEN_SNAPSHOT_SUFFICES","POLICY_SHA_REQUIRED_FOR_READBACK","EXPLICIT_OPERATION_POLICY_EXTENDS_NOT_DUPLICATES_TRANSVERSAL"],"scope":"TRANSVERSAL_LF_GOVERNANCE","version":"v1.3-assurance-cutover","delivery":"COMPACT_RUNTIME_CAPSULE","authority":"SUPABASE","policy_kind":"POLICY_CONSUMPTION_POLICY","snapshot_view":"public.v_lf_operation_policy_snapshot","inheritance_model":"TRANSVERSAL_PLUS_OPERATION_SPECIFIC_ONCE","resolution_source":"public.v_lf_operation_policy_snapshot","context_compilation":{"ekb":{"max_items":12,"base_codes":["GOV-010"],"detail_mode":"JIT_BY_CODE","full_entries_to_model":false},"budget":{"estimator":"UTF8_BYTES_DIV_4","hard_limit_tokens":3000,"soft_limit_tokens":1500},"base_set":{"set_id":"TRANSVERSAL_BASE_SET_V1","capabilities":["ACT-0001","CURRENTNESS_AUTHORITY","OPERATION_MATERIALIZATION_GUARD","PRE_EKB_GATE","GATE_CHECK_OBSERVABILITY","EXECUTION_EVENT_READBACK_INDEX"]},"model_delivery":{"jit_only":true,"full_readmes":false,"policy_payloads":false,"full_ekb_entries":false},"schema_version":"lf-context-admission/v1","conditional_sets":[{"set_id":"WRITE_MUTATION_SET_V1","applies_when":{"operation_types":["UPDATE_PROTOCOL","UPDATE_CANDIDATE","CREATE_CANDIDATE","CREATION_PROTOCOL","CLOSE_PROTOCOL","CREATE_RELATION","MATERIALIZE_EXPLORATION","CONTROLLED_EXECUTION"]},"capabilities":["TRANSACTIONAL_EXECUTION_BEGIN","OPERATION_EFFECT_GUARD","EVENT_CONTRACT_GOVERNANCE","TYPED_EVIDENCE_REGISTRY"]},{"set_id":"DB_MIGRATION_SET_V1","applies_when":{"target_types":["DB","MIGRATION","FUNCTION"],"operation_families":["DATABASE_OPERATIONS"]},"capabilities":["DB_WRITE_TRANSPORT","MIGRATION_SOURCE_PARITY","SCHEMA_FINGERPRINT_GUARD"]},{"set_id":"REPOSITORY_CI_SET_V1","applies_when":{"target_types":["CI_WORKFLOW","GITHUB_GOVERNANCE_BUNDLE","REPOSITORY_GOVERNED_PATHS","SOURCE"],"requires_target_repo":true},"capabilities":["CI_FAST_DEEP_LANE_ROUTER","REPOSITORY_GOVERNANCE_BUNDLE"]},{"set_id":"HIGH_ASSURANCE_SET_V1","applies_when":{"risk_classes":["HIGH","CRITICAL"],"operation_types":["INDEPENDENT_REVIEW","REGRESSION_SUITE"],"operation_domains":["STRATEGY_ASSURANCE","REGRESSION_SUITE"]},"capabilities":["QUALIFICATION_FRAMEWORK","QUALIFICATION_RECEIPTS","INDEPENDENT_ASSURANCE","EVIDENCE_RESOLVER_REGISTRY"]},{"set_id":"STRATEGY_EXECUTION_SET_V1","applies_when":{"target_types":["STRATEGY","STRATEGY_SNAPSHOT","STRATEGY_PORTFOLIO","STRATEGY_PROGRESS"],"operation_domains":["STRATEGY_LIFECYCLE","STRATEGY_FACTORY","STRATEGY_EXECUTION","STRATEGY_ASSURANCE"]},"capabilities":["C05_GENERIC_EXECUTION_RELIABILITY"]}]},"adapter_second_llm_call":false,"required_runtime_fields":["operation_code","policy_code","policy_version","policy_sha","policy_payload"],"max_policy_payload_chars":1800,"single_resolution_per_operation":true},"policy_version":"v1.3-assurance-cutover","subtipo_activo":"POLICY_TRANSVERSAL_GOV","policy_updated_at":"2026-09-30T19:01:59.863157+00:00","binding_updated_at":null,"distribution_modes":["DIRECT","ROUTER"]},{"required":true,"policy_sha":"5fab0c7fec2d7cc88fa13a54db8dfd15c8b7e008b381364f69c707a3675aae46","source_ref":"supabase://public/lf_policy_versions/POL-LF-SOURCE-RESOLUTION/v1.4-transversal-supabase-authority-visual-support","policy_code":"POL-LF-SOURCE-RESOLUTION","policy_name":"POL_LF_SOURCE_RESOLUTION","policy_role":"SOURCE_RESOLUTION","tipo_activo":"REGLA","effective_at":"2026-09-10T05:12:03.869191+00:00","operation_code":"ACTUALIZACION_SKILL_LF","policy_payload":{"rules":["CANONICAL_ID_BEFORE_FREE_SEARCH","REGISTERED_ALIAS_ONLY","SOURCE_OF_TRUTH_BEFORE_REPOSITORY_CONTENT","NO_SIMILARITY_BASED_AUTHORITY_INFERENCE","CLASSIFY_SOURCE_FAMILY_BEFORE_HYDRATION","CONTROLLED_FALLBACK_REQUIRES_EVIDENCE","SUPABASE_IS_ONLY_OPERATIONAL_AUTHORITY","GOOGLE_DRIVE_IS_NON_AUTHORITATIVE_STORAGE","GOOGLE_DRIVE_IMAGE_VISUAL_SUPPORT_ALLOWED_WITH_SUPABASE_BINDING","GOOGLE_DOCS_SHEETS_ARE_NOT_OPERATIONAL_SOURCES","EXTERNAL_STORAGE_URL_MUST_NOT_BE_HYDRATED_FOR_OPERATIONAL_AUTHORITY","VISUAL_SUPPORT_CANNOT_DECIDE_STATE_RULES_ROUTING_PERMISSIONS","VISUAL_SUPPORT_REQUIRES_IMAGE_ASSET_AND_SUPABASE_BINDING","TECHNICAL_REPOSITORY_CONTENT_REQUIRES_EXPLICIT_SUPABASE_BINDING"],"scope":"TRANSVERSAL_LF_GOVERNANCE","version":"v1.4-transversal-supabase-authority-visual-support","authority":"SUPABASE","policy_kind":"SOURCE_RESOLUTION_POLICY","resolution_order":["ACT-0001","public.v_lf_fuente_operativa","CANONICAL_ID","REGISTERED_ALIAS","CANONICAL_BINDING","SOURCE_ARTIFACT","CONTROLLED_FALLBACK"],"family_strategies":{"MIGRATION":{"flow":["SUPABASE_LEDGER_VERSION_NAME_STATE","EXACT_GITHUB_MIGRATION_PATH_PR_HEAD","CANONICAL_PARITY_VALIDATOR","BROADER_SEARCH_IF_UNRESOLVED","ZIP_LAST_RESORT_ONLY"],"rules":["SUPABASE_FIRST_MIGRATIONS","NO_ZIP_MIGRATIONS"],"zip_exception_required_fields":["zip_reason","files_needed","direct_routes_attempted","why_direct_failed"]},"EXISTING_ARTIFACT":{"modes":["EVALUATE_EXISTING","REMEDIATE_EXISTING"],"required":["source_artifact_ref","source_image_sha256","source_dimensions"],"on_missing":"FAIL_CLOSED","downstream_authorized":false,"visual_support_source_policy":{"authority":false,"allowed_asset_types":["IMAGE_ASSET"],"requires_supabase_binding":true,"google_drive_image_allowed":true,"may_decide_operational_state":false,"may_support_visual_evaluation":true,"may_supply_rules_or_permissions":false},"remediate_additional_required":["authorized_delta","target_component_id","visual_evidence","acceptance_criteria"]}},"operational_authority_contract":{"github":{"role":"TECHNICAL_IMPLEMENTATION_ARTIFACT","authority":false,"requires_supabase_binding":true},"google_drive":{"role":"STORAGE_OR_VISUAL_SUPPORT","authority":false,"operational_read":false,"visual_support_read":true,"hydrate_for_operational_decision":false,"visual_support_requires_asset_type":"IMAGE_ASSET","visual_support_requires_supabase_binding":true},"authority_system":"SUPABASE","google_docs_sheets":{"role":"STORAGE_OR_HUMAN_MIRROR","authority":false,"operational_read":false,"visual_support_read":false,"hydrate_for_operational_decision":false},"operational_source":"public.v_lf_fuente_operativa","legacy_import_fields":{"role":"LINEAGE_ONLY","authority":false}}},"policy_version":"v1.4-transversal-supabase-authority-visual-support","subtipo_activo":"POLICY_TRANSVERSAL_GOV","policy_updated_at":"2026-09-10T05:12:03.869191+00:00","binding_updated_at":null,"distribution_modes":["DIRECT","ROUTER"]},{"required":true,"policy_sha":"f0d039a7a0f5588494c1f31b27a57ed7de8877a2a191bcd205cd38a6d5b495b3","source_ref":"supabase://lf_ops/estados_catalogo","policy_code":"POL-LF-STATE-MODEL","policy_name":"POL_LF_STATE_MODEL","policy_role":"STATE_MODEL","tipo_activo":"REGLA","effective_at":"2026-09-14T06:11:17.435429+00:00","operation_code":"ACTUALIZACION_SKILL_LF","policy_payload":{"rules":["LIFECYCLE_STATE_FROM_CANONICAL_CATALOG","SANDBOX_READONLY_AND_IMPACT_ARE_NOT_LIFECYCLE_STATES","LEGACY_STATE_FIELDS_COMPATIBILITY_ONLY","UNKNOWN_STATE_BLOCKS_ACTION"],"scope":"TRANSVERSAL_LF_GOVERNANCE","version":"v2.0-canonical-lifecycle","authority":"SUPABASE","application":"ALL_ROUTER_GOVERNED_ASSET_AND_OPERATION_STATE_DECISIONS","policy_kind":"STATE_MODEL_POLICY","compatibility":{"visibility":"ACCESS_MODE_COMPATIBILITY_NOT_LIFECYCLE","impact_policy":"PERMISSION_GATE_NOT_LIFECYCLE","runtime_state":"EXECUTION_MODE_COMPATIBILITY_NOT_LIFECYCLE","legacy_alias_catalog":"public.cat_estado_normalizacion_lf","strategy_snapshot_status":"NON_AUTHORITATIVE_PROJECTION","operation_registry_status":"NON_AUTHORITATIVE_PROJECTION"},"lifecycle_states":{"STRATEGY_LIFECYCLE":["STRATEGY_PLANNED","STRATEGY_ACTIVE","STRATEGY_CLOSED","STRATEGY_SUPERSEDED"],"OPERATION_LIFECYCLE":["OP_CANDIDATE","OP_OPERATIONAL","OP_RETIRED"]},"canonical_catalog":"lf_ops.estados_catalogo","transition_catalog":"lf_ops.estados_transiciones"},"policy_version":"v2.0-canonical-lifecycle","subtipo_activo":"POLICY_TRANSVERSAL_GOV","policy_updated_at":"2026-09-14T06:11:16.86926+00:00","binding_updated_at":null,"distribution_modes":["DIRECT","ROUTER"]}]$sc10b$::jsonb);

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

INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_type,target_code,target_repo,target_path,manifest)
SELECT e,'ACTUALIZACION_DB_LF','IN_PROGRESS','MIGRATION',c,'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||c||'.sql',
jsonb_build_object('producer','lf-migration-merge-train','pr',0,'train_run_id','11','head_sha',repeat('a',40),'router_authority_receipt',jsonb_build_object('schema_version','LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1','producer_ref','public.lf_router_operation_catalog_match_v1','router','ACT-0001','operation_code','ACTUALIZACION_DB_LF','action_code','UPDATE','execution_id',e,'target_repo','cristhianlujan/claude-persona-lf-patch','target_code',c,'target_type','MIGRATION','target_path','supabase/migrations/'||c||'.sql','route_eligibility_only',true,'fingerprint_sha256',repeat('a',64)))
FROM (SELECT :'sc10b_migration_code' c,concat('EXEC-DB-TRAIN-PR0-',left(:'sc10b_migration_code',14),'-R11') e) f;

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


-- Expanded fixture using actual Router functions, exact registry rows and a qualification-state boundary.
-- No live OIDC token, no production writes. The qualification boundary is toggled for negative tests.
UPDATE public.lf_operation_execution SET status='ABANDONED',manifest=manifest||'{"abandoned_reason":"disposable prior replay"}'::jsonb WHERE operation_code='CREACION_SKILL_LF' AND status='IN_PROGRESS';
ALTER TABLE public.lf_activos ADD COLUMN nombre_canonico text,ADD COLUMN subtipo_activo text,ADD COLUMN estado_documental text,ADD COLUMN runtime_estado text,ADD COLUMN impacto_automatico text,ADD COLUMN version text;
INSERT INTO public.lf_activos SELECT * FROM jsonb_populate_recordset(NULL::public.lf_activos,$sc10b$[{"id":39,"url":null,"version":"v0.1","metadata":{"batch":"11111111-1111-4111-8111-000000000002","migrado_desde":"v_stg_gov_inventario_normalizado_resuelto","operational_source":"SUPABASE","historical_provenance":{"legacy_drive_url":"https://docs.google.com/document/d/1BED_sryStGN4gI5ZkA12Ic0ABlZnzF3K7EMjmNJyGCM","legacy_formato_nativo":"Google Docs"},"operational_resolution":{"asset_registry":"public.v_lf_fuente_operativa","operation_contracts":"public.lf_operation_contracts","operation_step_contracts":"public.lf_operation_step_contracts","profile_runtime_protocol":"public.v_lf_profile_runtime_protocol"},"migration_blocker_resuelto":false,"operational_migration_date":"2026-08-27","operational_migration_note":"Drive is historical provenance only; operational resolution must remain inside Supabase.","external_document_resolution":"DISABLED_FOR_OPERATIONAL_USE"},"created_at":"2026-05-18T20:08:25.750176+00:00","owner_name":"LF_GOVERNANCE","updated_at":"2026-11-13T07:20:21.409447+00:00","archived_at":null,"raw_payload":{"url":null,"tipo":"Google Doc / Skill fábrica candidata","linea":"GOV_SKILL_FACTORY_PERFILES_CARDS","owner":"Cristhian","estado":"PRODUCCION_CONTROLADA_READ_ONLY","version":"v0.1","id_activo":"ACT-0045","activo_padre":"ACT-0043 / SKILL_CREATOR_LF_20260517_v0.2_CANDIDATO","ruta_esperada":"02_PROJECTS / MOTOR_DE_APRENDIZAJE / 02_SKILLS / 00_SKILL_FACTORY / 01_SKILL_CREATOR_LF / 02_SKILL_CANDIDATAS","tipo_original":"Google Doc / Skill fábrica candidata","tipo_relacion":"CAPACIDAD_REUTILIZABLE / SKILL_FACTORY_PERFILES_CARDS","activo_hijo_de":"ACT-0040; ACT-0041; ACT-0042; ACT-0043","formato_nativo":"Supabase / structured operational contract","fuente_rectora":"ACT-0001; ACT-0005; ACT-0040; ACT-0041; ACT-0042; ACT-0043; ACT-0038","estado_original":"PRODUCCION_CONTROLADA_READ_ONLY","nombre_canonico":"SKILL_CREADORA_PERFILES_Y_CARDS_LF_v0.1_CANDIDATO","ultima_revision":"2026-05-17","nota_importacion":"Operational authority is materialized in Supabase. External document is historical provenance only and must not be dereferenced during routing or execution.","rol_arquitectura":"SKILL_INTERNA_CANDIDATA"},"tipo_activo":"SKILL","linea_codigo":"GOV_SKILL_FACTORY_PERFILES_CARDS","codigo_activo":"ACT-0045","nivel_control":"PRODUCCION_CONTROLADA","ruta_esperada":"02_PROJECTS / MOTOR_DE_APRENDIZAJE / 02_SKILLS / 00_SKILL_FACTORY / 01_SKILL_CREATOR_LF / 02_SKILL_CANDIDATAS","tipo_original":"Google Doc / Skill fábrica candidata","formato_nativo":"Supabase / structured operational contract","runtime_estado":"APROBADO_PRODUCCION_CONTROLADA_READ_ONLY","subtipo_activo":"Skill fábrica candidata","archived_reason":null,"estado_original":"PRODUCCION_CONTROLADA_READ_ONLY","nombre_canonico":"SKILL_CREADORA_PERFILES_Y_CARDS_LF_v0.1_CANDIDATO","ultima_revision":"2026-05-17","accion_migracion":"MIGRAR_READ_ONLY","estado_operativo":"APROBADO","rol_arquitectura":"SKILL_INTERNA_CANDIDATA","estado_documental":"APROBADO","source_row_number":45,"source_sheet_name":"00_INVENTARIO_DOCUMENTOS","impacto_automatico":"BLOQUEADO","migration_batch_id":"11111111-1111-4111-8111-000000000002","source_spreadsheet_id":"1hP9J8T-jrk5LYE5gOoNhzhtuWplLnsIXY-Il6k6GxuI","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-DB-TRAIN-PR3806-20261113071927-R43384804628","source_spreadsheet_title":"SHEET_GOV_INVENTARIO_CONTROL_PORTAFOLIO_LF_20260515_v0.1_CANDIDATO"}]$sc10b$::jsonb);

ALTER TABLE public.lf_router_governed_callers ADD COLUMN notes text;
INSERT INTO public.lf_router_governed_callers SELECT * FROM jsonb_populate_recordset(NULL::public.lf_router_governed_callers,$sc10b$[{"notes":"Bootstrap solamente. Reutiliza OIDC del transporte de perfil; Router permanece ACT-0001. No activar hasta comprobacion G1-G5 y pre-write de operacion hija.","status":"ACTIVE","asset_type":"SKILL","created_at":"2026-11-09T14:48:41.953835+00:00","repository":"cristhianlujan/claude-persona-lf-patch","action_code":"SKILL_UPDATE","caller_code":"CALLER-GHA-NATIVE-SKILL-UPDATE-V1","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","caller_method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","operation_code":"ACTUALIZACION_SKILL_LF","literal_template":"Actualizar skill {target}"}]$sc10b$::jsonb);

ALTER TABLE public.lf_router_action_registry ADD COLUMN operation_resolution text;
INSERT INTO public.lf_router_action_registry SELECT * FROM jsonb_populate_recordset(NULL::public.lf_router_action_registry,$sc10b$[{"notes":"Modify/remediate an existing skill.","status":"ACTIVE","asset_type":"SKILL","created_at":"2026-08-27T23:59:24.922807+00:00","updated_at":"2026-08-27T23:59:24.922807+00:00","action_code":"SKILL_UPDATE","write_allowed":true,"operation_code":"ACTUALIZACION_SKILL_LF","operation_resolution":"STATIC","created_by_execution_id":"EXEC-GOV-ROUTER-ACT0001-20260827-001","requires_missing_target":false,"updated_by_execution_id":null,"requires_existing_target":true},{"notes":"Create a new skill only when no existing target resolves.","status":"ACTIVE","asset_type":"SKILL","created_at":"2026-08-27T23:59:24.922807+00:00","updated_at":"2026-08-27T23:59:24.922807+00:00","action_code":"SKILL_CREATE","write_allowed":true,"operation_code":"CREACION_SKILL_LF","operation_resolution":"STATIC","created_by_execution_id":"EXEC-GOV-ROUTER-ACT0001-20260827-001","requires_missing_target":true,"updated_by_execution_id":null,"requires_existing_target":false}]$sc10b$::jsonb);

CREATE TABLE public.v_lf_fuente_operativa_busqueda(codigo_activo text,nombre_canonico text,tipo_activo text,aliases jsonb,keywords jsonb,estado_operativo text,runtime_estado text);
INSERT INTO public.v_lf_fuente_operativa_busqueda SELECT * FROM jsonb_populate_recordset(NULL::public.v_lf_fuente_operativa_busqueda,$sc10b$[{"url":null,"aliases":[],"keywords":[],"metadata":{"batch":"11111111-1111-4111-8111-000000000002","migrado_desde":"v_stg_gov_inventario_normalizado_resuelto","operational_source":"SUPABASE","historical_provenance":{"legacy_drive_url":"https://docs.google.com/document/d/1BED_sryStGN4gI5ZkA12Ic0ABlZnzF3K7EMjmNJyGCM","legacy_formato_nativo":"Google Docs"},"operational_resolution":{"asset_registry":"public.v_lf_fuente_operativa","operation_contracts":"public.lf_operation_contracts","operation_step_contracts":"public.lf_operation_step_contracts","profile_runtime_protocol":"public.v_lf_profile_runtime_protocol"},"migration_blocker_resuelto":false,"operational_migration_date":"2026-08-27","operational_migration_note":"Drive is historical provenance only; operational resolution must remain inside Supabase.","external_document_resolution":"DISABLED_FOR_OPERATIONAL_USE"},"owner_name":"LF_GOVERNANCE","updated_at":"2026-11-13T07:20:21.409447+00:00","tipo_activo":"SKILL","linea_codigo":"GOV_SKILL_FACTORY_PERFILES_CARDS","codigo_activo":"ACT-0045","nivel_control":"PRODUCCION_CONTROLADA","formato_nativo":"Supabase / structured operational contract","runtime_estado":"APROBADO_PRODUCCION_CONTROLADA_READ_ONLY","subtipo_activo":"Skill fábrica candidata","nombre_canonico":"SKILL_CREADORA_PERFILES_Y_CARDS_LF_v0.1_CANDIDATO","ultima_revision":"2026-05-17","decision_version":null,"estado_operativo":"APROBADO","version_original":"v0.1","estado_documental":"APROBADO","source_row_number":45,"impacto_automatico":"BLOQUEADO","migration_batch_id":"11111111-1111-4111-8111-000000000002","router_search_text":"ACT-0045 SKILL_CREADORA_PERFILES_Y_CARDS_LF_v0.1_CANDIDATO SKILL Skill fábrica candidata Supabase / structured operational contract GOV_SKILL_FACTORY_PERFILES_CARDS APROBADO APROBADO APROBADO_PRODUCCION_CONTROLADA_READ_ONLY BLOQUEADO","version_normalizada":"v0.1","requiere_limpieza_version":false}]$sc10b$::jsonb);

CREATE TABLE public.v_lf_router_adapter_bindings(adapter_code text,target_asset_code text,adapter_metadata jsonb);
CREATE TABLE public.v_lf_fuente_operativa(codigo_activo text,runtime_estado text);
CREATE TABLE public.lf_router_block_guidance_v1(blocking_code text,disposition text,owner_layer text,implement_in text,not_allowed text[]);
INSERT INTO public.lf_router_block_guidance_v1 SELECT * FROM jsonb_populate_recordset(NULL::public.lf_router_block_guidance_v1,$sc10b$[{"disposition":"BLOCK_NOT_READY","not_allowed":["saltar la calificacion"],"owner_layer":"OPERATION_QUALIFICATION","implement_in":"Calificar la revision vigente de la operacion (lf_qualification_current_v1 sobre lf_operation_revision_sha256_v1).","blocking_code":"BLOCK_OPERATION_QUALIFICATION_REQUIRED"},{"disposition":"BLOCK_NOT_READY","not_allowed":["inferir la intencion en el Router"],"owner_layer":"CALLER","implement_in":"Adjuntar la atestacion explicita de objetivo en el sobre de entrada.","blocking_code":"BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED"},{"disposition":"BLOCK_NOT_READY","not_allowed":["cambiar la arquitectura para este caso"],"owner_layer":"OPERATION_REGISTRY","implement_in":"Codigo de bloqueo sin guia propia: registrar la operacion con su contrato, pasos y politicas, y entrar por el perfil con el sobre comun. Agregar su fila en lf_router_block_guidance_v1.","blocking_code":"DEFAULT"}]$sc10b$::jsonb);

CREATE TABLE public.lf_router_architecture_config_v1(config_key text,value jsonb);
INSERT INTO public.lf_router_architecture_config_v1 SELECT * FROM jsonb_populate_recordset(NULL::public.lf_router_architecture_config_v1,$sc10b$[{"note":"Perfil que recibe lo que no tiene destino. Cambiar a la version evolucionada (V06) = UPDATE de este dato, una vez registrada (selection registry CURRENT + profile_slug + canonical_profile_key).","value":{"profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF"},"config_key":"FALLBACK_PROFILE","updated_at":"2026-11-04T01:13:13.187005+00:00"},{"note":"Contrato comun de arquitectura que cualquier implementacion nueva debe respetar.","value":{"exit":"LF_PROFILE_RESULT_ROUTER_RETURN_PREPARE_V1","rule":"Toda operacion o habilidad entra y sale por el perfil con el mismo sobre; cada una hace su trabajo por dentro.","entry":"LF_ROUTER_PROFILE_EXECUTION_HANDOFF_V1","router_role":"DERIVE_ONLY","direct_routes_allowed":false,"input_governance_owner":"PROFILE"},"config_key":"COMMON_CONTRACT","updated_at":"2026-11-04T01:13:13.187005+00:00"}]$sc10b$::jsonb);

CREATE TABLE public.lf_test_suites(suite_code text primary key,module_code text,name text,version text,status text,rule_set_code text,execution_policy jsonb,metadata jsonb,created_at timestamptz,updated_at timestamptz,created_by_execution_id text,updated_by_execution_id text);
INSERT INTO public.lf_test_suites SELECT * FROM jsonb_populate_recordset(NULL::public.lf_test_suites,$sc10b$[{"name":"Skill Creation Operation Qualification Matrix","status":"CANDIDATO","version":"v1","metadata":{"precedent":"TS-PROFILE-OP-CREATE-V1","judge_pattern":"JUEZ_DATOS_V1.5","matrix_family":"OPERATION_QUALIFICATION","operation_code":"CREACION_SKILL_LF","review_context":"SAME_CONTEXT_NON_INDEPENDENT","pilot_acceptance":{"A05":"sin consumidor: selector sin skill; cierre integral BLOCKED","A08":"invocacion sin recibo: cierre integral BLOCKED","A10":"solo documental: cierre integral BLOCKED","lot":"08","status":"PENDING_REAL_PILOT_EVIDENCE"}},"created_at":"2026-12-06T04:56:41.60793+00:00","suite_code":"TS-SKILL-OP-CREATE-V1","updated_at":"2026-12-06T04:56:41.60793+00:00","module_code":"SKILL_GOVERNANCE","rule_set_code":null,"execution_policy":{"exact_revision":true,"deterministic_first":true,"false_pass_tolerance":0},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271"}]$sc10b$::jsonb);

CREATE TABLE public.lf_test_suite_cases(suite_code text,test_code text);
INSERT INTO public.lf_test_suite_cases SELECT * FROM jsonb_populate_recordset(NULL::public.lf_test_suite_cases,$sc10b$[{"test_code":"A01","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"A02","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"A03","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"A04","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"A06","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"A07","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"A09","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"P01","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"P02","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"P03","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"P04","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"P05","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"P06","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"P07","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"P08","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"P09","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"P10","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"P11","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"P12","suite_code":"TS-SKILL-OP-CREATE-V1"},{"test_code":"P13","suite_code":"TS-SKILL-OP-CREATE-V1"}]$sc10b$::jsonb);

CREATE TABLE public.lf_test_requirement_bindings(subject_type text,subject_code text,status text,required boolean,effective_from timestamptz);
INSERT INTO public.lf_test_requirement_bindings SELECT * FROM jsonb_populate_recordset(NULL::public.lf_test_requirement_bindings,$sc10b$[{"status":"ACTIVE","required":true,"created_at":"2026-12-06T04:56:41.60793+00:00","suite_code":"TS-SKILL-OP-CREATE-V1","updated_at":"2026-12-06T04:56:41.60793+00:00","binding_code":"BIND-OP-SKILL-CREATE-V1","subject_code":"CREACION_SKILL_LF","subject_type":"OPERATION","min_pass_rate":1,"effective_from":"2026-12-06T04:56:41.986598+00:00","currentness_mode":"EXACT_REVISION","rollback_required":false,"characteristic_code":null,"activation_condition":{"type":"ALWAYS"},"false_pass_tolerance":0,"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","independent_review_required":false}]$sc10b$::jsonb);

CREATE SCHEMA lf_ops;
CREATE TABLE lf_ops.estados_transiciones(entity_type text,action_code text,status text,to_state_code text);
INSERT INTO lf_ops.estados_transiciones SELECT * FROM jsonb_populate_recordset(NULL::lf_ops.estados_transiciones,$sc10b$[{"status":"VIGENTE","created_at":"2026-09-14T06:11:16.86926+00:00","updated_at":"2026-09-14T06:47:39.954782+00:00","action_code":"PROMOTE_OPERATION","entity_type":"OPERATION_LIFECYCLE","to_state_id":42,"from_state_id":41,"to_state_code":"OP_OPERATIONAL","transition_id":39,"audit_required":true,"from_state_code":"OP_CANDIDATE","transition_code":"TR_OP_CANDIDATE_OPERATIONAL","condition_config":{"exact_revision":true,"legacy_projection":{"status":"PRODUCCION_CONTROLADA"},"canonical_lifecycle":true,"qualification_scope":"OPERATION","requires_qualification":true},"requires_comment":false,"source_decision_id":"S30-CANONICAL-LIFECYCLE-20260914","required_permission_id":null,"source_decision_number":null,"required_permission_code":null,"requires_idempotency_key":true}]$sc10b$::jsonb);

CREATE TABLE lf_ops.estados_catalogo(entity_type text,state_code text,status text);
INSERT INTO lf_ops.estados_catalogo SELECT * FROM jsonb_populate_recordset(NULL::lf_ops.estados_catalogo,$sc10b$[{"status":"VIGENTE","state_id":42,"created_at":"2026-09-14T06:11:16.86926+00:00","is_initial":false,"state_code":"OP_OPERATIONAL","state_name":"OPERATIONAL","updated_at":"2026-09-14T06:11:16.86926+00:00","description":"Operation is serving through its governed Router/contract path.","entity_type":"OPERATION_LIFECYCLE","is_terminal":false,"source_decision_id":"S30-CANONICAL-LIFECYCLE-20260914","source_decision_number":null,"badge_component_token_id":null,"badge_component_token_code":null}]$sc10b$::jsonb);

CREATE TABLE public.lf_profile_selection_registry_v1(profile_code text,descriptor_status text);
CREATE TABLE public.lf_profile_selector_policy_v1(profile_code text,channels text[]);
CREATE TABLE public.lf_profile_skill_selection_receipt_v1(skill_run_id text primary key,parent_execution_id text,skill_code text,profile_code text,channel text,selection_mode text,selection_evidence jsonb,selection_sha256 text);
ALTER TABLE public.lf_skill_selection_registry_v1 ADD COLUMN synced_at timestamptz DEFAULT now();
ALTER TABLE public.lf_skill_invocation_v1 ADD COLUMN created_at timestamptz DEFAULT clock_timestamp();
CREATE ROLE supabase_read_only_user NOLOGIN;
REVOKE ALL ON FUNCTION public.lf_router_governed_caller_route_v1(jsonb,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_router_governed_caller_route_v1(jsonb,text,text) TO service_role,supabase_read_only_user;
CREATE OR REPLACE FUNCTION public.lf_lifecycle_action_target_state_v1(p_entity_type text, p_action_code text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v_count int; v_state text; BEGIN SELECT count(DISTINCT t.to_state_code),min(t.to_state_code) INTO v_count,v_state FROM lf_ops.estados_transiciones t JOIN lf_ops.estados_catalogo s ON s.state_code=t.to_state_code AND s.entity_type=t.entity_type AND s.status='VIGENTE' WHERE t.entity_type=p_entity_type AND t.action_code=p_action_code AND t.status='VIGENTE'; IF v_count<>1 THEN RAISE EXCEPTION 'LF_LIFECYCLE_ACTION_TARGET_NOT_UNIQUE:%:%:%',p_entity_type,p_action_code,v_count; END IF; RETURN v_state; END $function$;

CREATE OR REPLACE FUNCTION public.lf_router_intent_handoff_v1(p_request_text text, p_candidates jsonb, p_reference_kind text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  select jsonb_build_object(
    'schema_version','LF_ROUTER_INTENT_HANDOFF_V1',
    'router','ACT-0001',
    'literal_request',p_request_text,
    'request_sha256',encode(extensions.digest(
      convert_to(coalesce(p_request_text,''),'UTF8'),'sha256'),'hex'),
    'reference_kind',p_reference_kind,
    'candidate_subjects',coalesce(p_candidates,'[]'::jsonb),
    'positive_target_refs','[]'::jsonb,
    'excluded_target_refs','[]'::jsonb,
    'allowed_scope',null,
    'forbidden_scope',null,
    'scope_binding_state','UNATTESTED',
    'semantic_consumer_receipt',null,
    'executor_binding_state','NOT_SELECTED',
    'downstream_execution_allowed',false
  );
$function$;

CREATE OR REPLACE FUNCTION public.lf_router_resolve_core_v1(p_request_text text, p_target_hint text DEFAULT NULL::text, p_action_hint text DEFAULT NULL::text, p_asset_type_hint text DEFAULT NULL::text, p_distribution_mode text DEFAULT 'ROUTER'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  v_req text;
  v_executor_candidates jsonb := '[]'::jsonb;
  v_screen_subjects jsonb := '[]'::jsonb;
  v_screen_subject_count integer := 0;
  v_target_norm text;
  v_action text;
  v_type_hint text;
  v_candidate_code text;
  v_asset public.lf_activos%rowtype;
  v_asset_found boolean := false;
  v_rule public.lf_router_action_registry%rowtype;
  v_operation public.lf_operation_registry%rowtype;
  v_target_operation public.lf_operation_registry%rowtype;
  v_contract_refs jsonb := '[]'::jsonb;
  v_next_step jsonb := null;
  v_policy_refs jsonb := '[]'::jsonb;
  v_adapters jsonb := '[]'::jsonb;
  v_required_policy_count integer := 0;
  v_resolved_policy_count integer := 0;
  v_contract_count integer := 0;
  v_step_count integer := 0;
  v_exact_asset_candidates jsonb := '[]'::jsonb;
  v_exact_asset_count integer := 0;
  v_artifact_discovery jsonb := null;
  v_discovery_count integer := 0;
  v_semantic_resume_internal boolean := false;
begin
  v_semantic_resume_internal := (
    current_user = 'postgres'
    and current_setting('lf.router_semantic_resume_request_sha',true) = encode(extensions.digest(convert_to(coalesce(p_request_text,''),'UTF8'),'sha256'),'hex')
    and lower(coalesce(current_setting('lf.router_semantic_resume_target',true),'')) = lower(btrim(coalesce(p_target_hint,'')))
    and upper(coalesce(current_setting('lf.router_semantic_resume_action',true),'')) = upper(btrim(coalesce(p_action_hint,'')))
    and upper(coalesce(current_setting('lf.router_semantic_resume_asset_type',true),'')) = upper(btrim(coalesce(p_asset_type_hint,'')))
  );
  if btrim(coalesce(p_request_text,''))='' then
    return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_EMPTY_REQUEST','router','ACT-0001');
  end if;

  v_req := regexp_replace(translate(lower(coalesce(p_request_text,'')),'áéíóúüñ','aeiouun'),'[^a-z0-9_\- ]+',' ','g');
  v_req := regexp_replace(v_req,'\s+',' ','g');
  v_target_norm := regexp_replace(translate(lower(coalesce(p_target_hint,'')),'áéíóúüñ','aeiouun'),'[^a-z0-9_\- ]+',' ','g');

  v_type_hint := upper(nullif(btrim(coalesce(p_asset_type_hint,'')),''));
  if v_type_hint is null then
    if v_req ~ '(^| )(perfil|profile)( |$)' or v_req ~ '(^| )pidele (al|a|el) ' then v_type_hint := 'PERFIL';
    elsif v_req ~ '(^| )skill( |$)' then v_type_hint := 'SKILL';
    elsif v_req ~ '(^| )adapter( |$)' then v_type_hint := 'ADAPTER';
    elsif v_req ~ '(^| )(vincula|vincular|enlaza|enlazar|asocia|asociar|relaciona|relacionar|relacion|link)( |$)' and v_req ~ '(^| )(regla|policy)( |$)' and v_req ~ '(^| )(pantalla|screen)( |$)' then v_type_hint := 'REGLA_PANTALLA_RELATION';
    elsif v_req ~ '(^| )(policy|politica|regla)( |$)' then v_type_hint := 'REGLA';
    elsif v_req ~ '(^| )(estrategia|strategy)( |$)' then v_type_hint := 'STRATEGY';
    elsif v_req ~ '(^| )(doc|documento)( |$)' then v_type_hint := 'DOC';
    end if;
  end if;

  if v_target_norm<>'' then
    if v_type_hint='OPERATION_CODE' then
      select r.* into v_target_operation
      from public.lf_operation_registry r
      where lower(r.operation_code)=lower(btrim(coalesce(p_target_hint,'')))
      order by r.operation_code
      limit 1;
      v_asset_found := found;
      if v_asset_found then v_candidate_code := v_target_operation.operation_code; end if;
    else
      select b.codigo_activo into v_candidate_code
    from public.v_lf_fuente_operativa_busqueda b
    where (v_type_hint is null or b.tipo_activo=v_type_hint)
      and (
        regexp_replace(translate(lower(b.codigo_activo),'áéíóúüñ','aeiouun'),'[^a-z0-9_\- ]+',' ','g')=v_target_norm
        or regexp_replace(translate(lower(b.nombre_canonico),'áéíóúüñ','aeiouun'),'[^a-z0-9_\- ]+',' ','g')=v_target_norm
        or exists (
          select 1 from jsonb_array_elements_text(coalesce(b.aliases,'[]'::jsonb)) al
          where regexp_replace(translate(lower(al),'áéíóúüñ','aeiouun'),'[^a-z0-9_\- ]+',' ','g')=v_target_norm
        )
      )
      order by b.codigo_activo limit 1;
      v_asset_found := found;
    end if;
  else
    -- Match complete registry identities only; never promote token similarity
    -- or keyword scores into a canonical asset identity.
    select coalesce(jsonb_agg(jsonb_build_object(
             'asset_code',x.codigo_activo,'asset_type',x.tipo_activo
           ) order by x.codigo_activo),'[]'::jsonb), count(*)::integer
      into v_exact_asset_candidates,v_exact_asset_count
    from (
      select distinct b.codigo_activo,b.tipo_activo
      from public.v_lf_fuente_operativa_busqueda b
      where (
          (length(btrim(b.codigo_activo))>=6
            and position(
              ' '||btrim(regexp_replace(translate(lower(b.codigo_activo),
                  'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' '
              in ' '||v_req||' ')>0)
          or ((v_type_hint is null or b.tipo_activo=v_type_hint)
              and (length(btrim(b.nombre_canonico))>=8
            and position(
              ' '||btrim(regexp_replace(translate(lower(b.nombre_canonico),
                  'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' '
              in ' '||v_req||' ')>0))
          or ((v_type_hint is null or b.tipo_activo=v_type_hint)
              and exists (
            select 1 from jsonb_array_elements_text(coalesce(b.aliases,'[]'::jsonb)) al
            where length(btrim(al))>=8
              and position(
                ' '||btrim(regexp_replace(translate(lower(al),
                    'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' '
                in ' '||v_req||' ')>0
          ))
        )
    ) x;

    if v_exact_asset_count>1 then
      return jsonb_build_object(
        'router','ACT-0001','source','SUPABASE','status','BLOCKED',
        'asset_type',null,'action_code',null,'operation_code',null,
        'blocking_code','BLOCK_MULTIPLE_EXACT_TARGETS_NEED_SCOPE',
        'subject_binding_state','AMBIGUOUS',
        'subject_candidates',v_exact_asset_candidates,
        'semantic_handoff',public.lf_router_intent_handoff_v1(
          p_request_text,v_exact_asset_candidates,'CANONICAL_ASSET'),
        'semantic_handoff_v2',public.lf_router_intent_handoff_v2(
          p_request_text,v_exact_asset_candidates,'CANONICAL_ASSET'),
        'semantic_gap_code','POSITIVE_NEGATIVE_TARGET_ROLES_UNATTESTED',
        'semantic_resolution_required',true,
        'request_sha256',encode(extensions.digest(
          convert_to(p_request_text,'UTF8'),'sha256'),'hex'),
        'downstream_execution_allowed',false
      );
    elsif v_exact_asset_count=1 then
      v_candidate_code:=v_exact_asset_candidates->0->>'asset_code';
      v_asset_found:=true;
    end if;
  end if;

  if v_asset_found then
    if v_type_hint='OPERATION_CODE' then
      v_asset.codigo_activo := v_target_operation.operation_code;
      v_asset.nombre_canonico := v_target_operation.operation_code;
      v_asset.tipo_activo := 'OPERATION_CODE';
      v_asset.subtipo_activo := v_target_operation.operation_type;
      v_asset.estado_documental := v_target_operation.lifecycle_state_code;
      v_asset.estado_operativo := v_target_operation.status;
      v_asset.version := v_target_operation.version;
    else
      select a.* into v_asset from public.lf_activos a
      where a.codigo_activo=v_candidate_code and a.archived_at is null limit 1;
      if not found then
        return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_MASTER_ASSET_HYDRATION_FAILED','router','ACT-0001','asset_code',v_candidate_code);
      end if;
      v_type_hint := v_asset.tipo_activo;
    end if;
  end if;

  v_action := upper(nullif(btrim(coalesce(p_action_hint,'')),''));
  if v_action is null then
    if v_req ~ '(^| )(consulta|consultar|estado|metadata|existe)( |$)' then v_action:='ASSET_INSPECTION';
    elsif v_type_hint='REGLA_PANTALLA_RELATION' and v_req ~ '(^| )(vincula|vincular|enlaza|enlazar|asocia|asociar|relaciona|relacionar|relacion|link)( |$)' then v_action:='REGLA_PANTALLA_LINK';
    elsif v_type_hint='CAPABILITY'
      and v_asset_found
      and v_asset.codigo_activo='EDGE_FN_INPUT_GOVERNANCE_AGENT_V1'
      and v_req ~ '(^| )(ejecuta|ejecutar|corre|correr|realiza|realizar)( |$)'
      then v_action:='INPUT_GOVERNANCE_EXECUTION';
    elsif v_type_hint='STRATEGY' and v_req ~ '(^| )(ejecuta|ejecutar|corre|correr|continua|continuar|retoma|retomar)( |$)' then v_action:='STRATEGY_EXECUTION';
    elsif v_type_hint='STRATEGY' and v_req ~ '(^| )(cierra|cerrar|cierre|finaliza|finalizar)( |$)' then v_action:='STRATEGY_CLOSE';
    elsif v_type_hint='STRATEGY' and v_req ~ '(^| )(crea|crear|creame|nuevo|nueva)( |$)' then v_action:='STRATEGY_CREATE';
    elsif v_type_hint='STRATEGY' and v_req ~ '(^| )(corrige|corregir|mejora|mejorar|actualiza|actualizar|remedia|remediar|repara|reparar|modifica|modificar)( |$)' then v_action:='STRATEGY_UPDATE';
    elsif v_type_hint='PERFIL' and v_req ~ '(^| )(crea|crear|creame|nuevo|nueva)( |$)' and v_req ~ '(^| )(perfil|profile)( |$)' then v_action:='PROFILE_CREATE';
    elsif v_type_hint='PERFIL' and v_req ~ '(^| )(corrige|corregir|mejora|mejorar|actualiza|actualizar|remedia|remediar|repara|reparar|modifica|modificar)( |$)' and v_req ~ '(^| )(perfil|profile)( |$)' then v_action:='PROFILE_UPDATE';
    elsif v_type_hint='PERFIL' and v_asset_found then v_action:='PROFILE_EXECUTION';
    elsif v_req ~ '(^| )(crea|crear|creame|nuevo|nueva)( |$)' then
      if v_type_hint='PERFIL' then v_action:='PROFILE_CREATE'; elsif v_type_hint='SKILL' then v_action:='SKILL_CREATE'; elsif v_type_hint='ADAPTER' then v_action:='ADAPTER_CREATE'; elsif v_type_hint='REGLA' then v_action:='REGLA_CREATE'; else v_action:='CREATE'; end if;
    elsif v_req ~ '(^| )(corrige|corregir|mejora|mejorar|actualiza|actualizar|remedia|remediar|repara|reparar|modifica|modificar)( |$)' then
      if v_type_hint='PERFIL' then v_action:='PROFILE_UPDATE'; elsif v_type_hint='SKILL' then v_action:='SKILL_UPDATE'; elsif v_type_hint='ADAPTER' then v_action:='ADAPTER_UPDATE'; elsif v_type_hint='REGLA' then v_action:='REGLA_UPDATE'; else v_action:='UPDATE'; end if;
    else v_action:='ASSET_INSPECTION'; end if;
  end if;

  -- Repository paths are working subjects, never profile/skill executors.
  -- Read only the exact governed checkpoint artifact declarations.
  if nullif(btrim(coalesce(p_target_hint,'')),'') is null
     and p_request_text ~ '[[:alnum:]_.-]+(/[[:alnum:]_.-]+)+[.][[:alnum:]_-]+'
  then
    v_artifact_discovery:=public.lf_router_declared_artifact_candidates_v1(
      p_request_text
    );
    v_discovery_count:=coalesce((v_artifact_discovery->>'match_count')::integer,0);
    return jsonb_build_object(
      'router','ACT-0001','source','SUPABASE','status','BLOCKED',
      'blocking_code',case
        when v_discovery_count=1 then 'BLOCK_ARTIFACT_CONSUMER_UNATTESTED'
        when v_discovery_count>1 then 'BLOCK_MULTIPLE_ARTIFACT_TARGETS'
        else 'BLOCK_EXACT_ARTIFACT_BINDING_UNRESOLVED' end,
      'asset_type',null,'subject_type','REPOSITORY_ARTIFACT',
      'action_code',v_action,'operation_code',null,
      'subject_binding_state',case when v_discovery_count=1 then 'RESOLVED'
        when v_discovery_count>1 then 'AMBIGUOUS' else 'UNRESOLVED' end,
      'subject_candidates',v_artifact_discovery->'matches',
      'semantic_handoff',public.lf_router_intent_handoff_v1(
        p_request_text,v_artifact_discovery->'matches','REPOSITORY_ARTIFACT'),
      'semantic_handoff_v2',public.lf_router_intent_handoff_v2(
        p_request_text,v_artifact_discovery->'matches','REPOSITORY_ARTIFACT'),
      'subject_resolution_source','programacion.engineering_plan_units.action_specs_v1',
      'next_governance_entrypoint',case when v_discovery_count=1 then
        'programacion.fn_engineering_unit_bootstrap_v3' else null end,
      'executor_selection_state','NOT_SELECTED',
      'semantic_gap_code','EXECUTOR_AND_REQUEST_SCOPE_UNATTESTED',
      'semantic_resolution_required',true,
      'request_sha256',encode(extensions.digest(
        convert_to(p_request_text,'UTF8'),'sha256'),'hex'),
      'downstream_execution_allowed',false
    );
  end if;

  -- ACT-0001 target identity is NOT user intent/authorization. The only
  -- reliable path for an explicit mutation target is an independently governed
  -- operation binding. Caller-supplied target/action/type/mode are NOT evidence.
  -- No keyword-based semantic inference or alternate ROUTER mode can bypass.
  if not v_semantic_resume_internal
     and nullif(btrim(coalesce(p_target_hint,'')),'') is not null
     and v_action not in ('ASSET_INSPECTION')
     and v_action in (
       select distinct ar.action_code
       from public.lf_router_action_registry ar
       where ar.requires_existing_target or ar.requires_missing_target
     )
  then
    return jsonb_build_object(
      'router','ACT-0001','source','SUPABASE','status','BLOCKED',
      'blocking_code','BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED',
      'asset_type',null,'action_code',null,'operation_code',null,
      'candidate_asset_type',v_type_hint,
      'candidate_action_code',v_action,
      'subject_binding_state',case when v_asset_found then 'CANDIDATE'
                                   else 'UNRESOLVED' end,
      'subject_candidates',case when v_asset_found then
        jsonb_build_array(jsonb_build_object(
          'asset_code',v_asset.codigo_activo,
          'asset_type',v_asset.tipo_activo))
        else '[]'::jsonb end,
      'semantic_handoff',public.lf_router_intent_handoff_v1(
        p_request_text,case when v_asset_found then
          jsonb_build_array(jsonb_build_object(
            'asset_code',v_asset.codigo_activo,
            'asset_type',v_asset.tipo_activo))
          else '[]'::jsonb end,'CANONICAL_ASSET'),
      'semantic_handoff_v2',public.lf_router_intent_handoff_v2(
        p_request_text,case when v_asset_found then
          jsonb_build_array(jsonb_build_object(
            'asset_code',v_asset.codigo_activo,
            'asset_type',v_asset.tipo_activo))
          else '[]'::jsonb end,'CANONICAL_ASSET')
        || jsonb_build_object(
          'router_action_binding',
          public.lf_router_action_binding_snapshot_v1(p_request_text,v_type_hint,v_action)
        ),
      'semantic_resolution_required',true,
      'semantic_gap_code','EXPLICIT_TARGET_IS_NOT_SCOPE_AUTHORITY',
      'siguiente_paso',jsonb_build_object(
        'tipo','REPETIR_SOLO_CON_TEXTO_LITERAL',
        'llamada_correcta','lf_router_resolve_v1(<texto literal del usuario>)',
        'input_literal',p_request_text,
        'instruccion_es','No envies target, accion ni tipo de activo: el Router no los usa como evidencia. Repite la llamada con SOLO el texto literal del usuario; el Router resuelve la pantalla/activo y el perfil por si mismo y te devuelve el siguiente paso.'),
      'executor_selection_state','NOT_SELECTED',
      'request_sha256',encode(extensions.digest(
        convert_to(p_request_text,'UTF8'),'sha256'),'hex'),
      'downstream_execution_allowed',false
    );
  end if;

  -- Actor-role guard after canonical discovery, before operation resolution.
  -- A screen / subject change does not update a profile, skill or adapter.
  -- Lexical matches are evidence candidates, never execution authority.
  IF nullif(btrim(coalesce(p_target_hint,'')),'') IS NULL
     AND nullif(btrim(coalesce(p_asset_type_hint,'')),'') IS NULL
     AND nullif(btrim(coalesce(p_action_hint,'')),'') IS NULL
     AND (
       v_type_hint IN ('PERFIL','SKILL','ADAPTER')
       OR (
         v_type_hint is null
         and v_req ~ '(^| )(pantalla|screen)( |$)'
       )
     )
     AND v_req ~ '^(por favor )?(cambiar|cambia|modificar|modifica|actualizar|actualiza|corregir|corrige|ajustar|ajusta|editar|edita|reemplazar|reemplaza|renombrar|renombra)( |$)'
     AND NOT v_req ~ '(^| )(perfil|profile|skill|adapter)( |$)'
     AND NOT EXISTS (
       SELECT 1 FROM public.v_lf_fuente_operativa_busqueda b
       WHERE b.codigo_activo=v_asset.codigo_activo
         AND (
           position(' '||btrim(regexp_replace(translate(lower(b.codigo_activo),'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' ' IN ' '||v_req||' ')>0
           OR position(' '||btrim(regexp_replace(translate(lower(b.nombre_canonico),'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' ' IN ' '||v_req||' ')>0
           OR EXISTS (SELECT 1 FROM jsonb_array_elements_text(coalesce(b.aliases,'[]'::jsonb)) al
               WHERE length(btrim(al))>=8
                 AND position(' '||btrim(regexp_replace(translate(lower(al),'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' ' IN ' '||v_req||' ')>0)
         )
     )
  THEN
    SELECT coalesce(jsonb_agg(to_jsonb(c) ORDER BY c.keyword_match_count DESC,c.asset_code),'[]'::jsonb)
      INTO v_executor_candidates
    FROM (
      SELECT b.codigo_activo AS asset_code, b.tipo_activo AS asset_type,
             b.estado_operativo AS operational_status,
             count(DISTINCT kw.keyword) AS keyword_match_count,
             jsonb_agg(DISTINCT kw.keyword) AS matching_keywords
      FROM public.v_lf_fuente_operativa_busqueda b
      CROSS JOIN LATERAL jsonb_array_elements_text(coalesce(b.keywords,'[]'::jsonb)) kw(keyword)
      WHERE b.tipo_activo IN ('PERFIL','SKILL')
        AND length(btrim(kw.keyword))>=3
        AND position(' '||btrim(regexp_replace(translate(lower(kw.keyword),'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' ' IN ' '||v_req||' ')>0
      GROUP BY b.codigo_activo,b.tipo_activo,b.estado_operativo
      ORDER BY count(DISTINCT kw.keyword) DESC,b.codigo_activo
      LIMIT 5
    ) c;
    -- Subject discovery is not executor selection. Match canonical screen
    -- names as complete normalized phrases, not individual lexical keywords.
    SELECT count(*),
           coalesce(jsonb_agg(jsonb_build_object(
             'screen_code',p.codigo,
             'pantalla_id',p.id,
             'screen_name',p.nombre,
             'screen_state',p.estado,
             'module_code',p.module_code
           ) ORDER BY p.codigo),'[]'::jsonb)
      INTO v_screen_subject_count,v_screen_subjects
    FROM lf_ops.pantallas p
    WHERE p.activa
      AND length(btrim(p.nombre))>=8
      AND position(
        ' '||btrim(regexp_replace(
          translate(lower(p.nombre),'áéíóúüñ','aeiouun'),
          '[^a-z0-9_]+',' ','g'
        ))||' '
        IN ' '||v_req||' '
      )>0;

    RETURN jsonb_build_object(
      'router','ACT-0001','source','SUPABASE','status','BLOCKED',
      'blocking_code','BLOCK_EXECUTOR_CAPABILITY_UNATTESTED',
      'asset_type',NULL,'action_code','UPDATE','operation_code',NULL,
      'subject_binding_state',case
        when v_screen_subject_count=1 then 'RESOLVED'
        when v_screen_subject_count>1 then 'AMBIGUOUS'
        else 'UNRESOLVED'
      end,
      'subject_candidates',v_screen_subjects,
      'semantic_handoff',public.lf_router_intent_handoff_v1(
        p_request_text,v_screen_subjects,'CANONICAL_SCREEN'),
      'semantic_handoff_v2',public.lf_router_intent_handoff_v2(
        p_request_text,v_screen_subjects,'CANONICAL_SCREEN'),
      'executor_selection_state','CANDIDATES_ONLY_NOT_AUTHORIZED',
      'executor_candidates',v_executor_candidates,
      'request_sha256',encode(extensions.digest(convert_to(p_request_text,'UTF8'),'sha256'),'hex'),
      'semantic_resolution_required',true,
      'semantic_gap_code','TARGET_VS_EXECUTOR_ROLE_UNATTESTED',
      'siguiente_paso',case
        when v_screen_subject_count=1 and jsonb_array_length(v_executor_candidates)>0 then jsonb_build_object(
          'operation_code','EJECUCION_PERFIL_LF',
          'entrypoint','ROUTER_ONLY',
          'flujo',jsonb_build_array('ACT-0001','EJECUCION_PERFIL_LF',v_executor_candidates->0->>'asset_code'),
          'executor_mode','GPT_NATIVE',
          'read_only',true,
          'no_write',true,
          'profile_source_mode','JIT_BY_REF',
          'input_literal',p_request_text,
          'alcance_permitido',(SELECT coalesce(jsonb_agg(s->>'screen_code'),'[]'::jsonb) FROM jsonb_array_elements(v_screen_subjects) s),
          'nota_es','BLOQUEADO significa que el Router no autoriza efectos; no impide que el perfil trabaje en solo lectura. Abrir esta operacion con la frase literal: el perfil devuelve una propuesta y no escribe. Aplicar el cambio es otra operacion que autoriza el usuario.')
        else null end,
      'downstream_execution_allowed',false
    );
  END IF;

  -- Negative/exclusion expressions are a trigger for independent semantic
  -- resolution, NEVER a classifier or authority to accept/reject a target.
  -- This also applies when callers give explicit typed hints: hints cannot
  -- override the literal user's forbidden scope.
  if not v_semantic_resume_internal
     and v_action <> 'ASSET_INSPECTION'
     and v_req ~ '(^| )(sin|no|excepto|excluye|excluir|excluyendo|excluido|excluida)( |$)'
  then
    return jsonb_build_object(
      'router','ACT-0001','source','SUPABASE','status','BLOCKED',
      'blocking_code','BLOCK_SCOPE_SEMANTICS_UNATTESTED',
      'action_code',v_action,'asset_type',v_type_hint,
      'operation_code',null,
      'subject_binding_state',case when v_asset_found then 'CANDIDATE'
                                   else 'UNRESOLVED' end,
      'subject_candidates',case when v_asset_found then
        jsonb_build_array(jsonb_build_object(
          'asset_code',v_asset.codigo_activo,
          'asset_type',v_asset.tipo_activo))
        else '[]'::jsonb end,
      'semantic_handoff',public.lf_router_intent_handoff_v1(
        p_request_text,case when v_asset_found then
          jsonb_build_array(jsonb_build_object(
            'asset_code',v_asset.codigo_activo,
            'asset_type',v_asset.tipo_activo))
          else '[]'::jsonb end,'CANONICAL_ASSET'),
      'semantic_handoff_v2',public.lf_router_intent_handoff_v2(
        p_request_text,case when v_asset_found then
          jsonb_build_array(jsonb_build_object(
            'asset_code',v_asset.codigo_activo,
            'asset_type',v_asset.tipo_activo))
          else '[]'::jsonb end,'CANONICAL_ASSET'),
      'semantic_resolution_required',true,
      'semantic_gap_code','POSITIVE_NEGATIVE_SCOPE_NOT_BOUND',
      'request_sha256',encode(extensions.digest(
        convert_to(p_request_text,'UTF8'),'sha256'),'hex'),
      'executor_selection_state','NOT_SELECTED',
      'downstream_execution_allowed',false
    );
  end if;

  -- Guard EVERY unstructured mutation before any operation can become READY.
  -- The inferred verb/type is ONLY a candidate; not independent intent or
  -- scope authority. Fully typed callers retain existing downstream gates.
  if v_action <> 'ASSET_INSPECTION'
     and (
       nullif(btrim(coalesce(p_target_hint,'')),'') is null
       or nullif(btrim(coalesce(p_action_hint,'')),'') is null
       or nullif(btrim(coalesce(p_asset_type_hint,'')),'') is null
     )
  then
    return jsonb_build_object(
      'router','ACT-0001','source','SUPABASE','status','BLOCKED',
      'blocking_code','BLOCK_UNSTRUCTURED_MUTATION_INTENT_UNATTESTED',
      'asset_type',null,'action_code',null,'operation_code',null,
      'candidate_asset_type',v_type_hint,
      'candidate_action_code',v_action,
      'subject_binding_state',case when v_asset_found then 'CANDIDATE'
                                   else 'UNRESOLVED' end,
      'subject_candidates',case when v_asset_found then
        jsonb_build_array(jsonb_build_object(
          'asset_code',v_asset.codigo_activo,
          'asset_type',v_asset.tipo_activo))
        else '[]'::jsonb end,
      'semantic_handoff',public.lf_router_intent_handoff_v1(
        p_request_text,
        case when v_asset_found then jsonb_build_array(jsonb_build_object(
          'asset_code',v_asset.codigo_activo,'asset_type',v_asset.tipo_activo))
        else '[]'::jsonb end,
        'CANONICAL_ASSET'),
      'semantic_handoff_v2',public.lf_router_intent_handoff_v2(
        p_request_text,
        case when v_asset_found then jsonb_build_array(jsonb_build_object(
          'asset_code',v_asset.codigo_activo,'asset_type',v_asset.tipo_activo))
        else '[]'::jsonb end,
        'CANONICAL_ASSET'),
      'semantic_gap_code','NATURAL_LANGUAGE_ACTION_SCOPE_NOT_ATTESTED',
      'route_proposal',public.lf_router_route_proposal_v1(p_request_text,v_type_hint,v_action),
      'semantic_resolution_required',true,
      'next_governance_entrypoint','GOVERNED_SEMANTIC_CONSUMER_REQUIRED',
      'request_sha256',encode(extensions.digest(
        convert_to(p_request_text,'UTF8'),'sha256'),'hex'),
      'downstream_execution_allowed',false
    );
  end if;

  if v_action in ('PROFILE_CREATE','SKILL_CREATE','ADAPTER_CREATE','REGLA_CREATE') and v_asset_found and v_target_norm='' then
    if not exists (
      select 1 from public.v_lf_fuente_operativa_busqueda b
      where b.codigo_activo=v_asset.codigo_activo
        and (
          position(regexp_replace(translate(lower(b.codigo_activo),'áéíóúüñ','aeiouun'),'[^a-z0-9_\- ]+',' ','g') in v_req)>0
          or position(regexp_replace(translate(lower(b.nombre_canonico),'áéíóúüñ','aeiouun'),'[^a-z0-9_\- ]+',' ','g') in v_req)>0
          or exists (select 1 from jsonb_array_elements_text(coalesce(b.aliases,'[]'::jsonb)) al where position(regexp_replace(translate(lower(al),'áéíóúüñ','aeiouun'),'[^a-z0-9_\- ]+',' ','g') in v_req)>0)
        )
    ) then v_asset_found := false; end if;
  end if;

  -- ACT-0001 R5: lexical candidate discovery is not identity evidence.
  -- Fail closed for inferred updates and existing-target operations lacking identity
  -- mention. A governed semantic consumer may resolve a gap and resubmit
  -- explicit typed inputs; this SQL never manufactures semantic authority.
  if v_target_norm=''
     and nullif(btrim(coalesce(p_asset_type_hint,'')),'') is null
     and (
       v_action in ('UPDATE','PROFILE_UPDATE','SKILL_UPDATE','ADAPTER_UPDATE',
                    'REGLA_UPDATE','STRATEGY_UPDATE','APP_SHELL_UPDATE',
                    'RUNTIME_UPDATE')
       or (
         v_asset_found and exists (
           select 1 from public.lf_router_action_registry action_route
           where action_route.asset_type=v_type_hint
             and action_route.action_code=v_action
             and action_route.status='ACTIVE'
             and action_route.requires_existing_target
         )
       )
     )
  then
    if not v_asset_found or not exists (
      select 1
      from public.v_lf_fuente_operativa_busqueda b
      where b.codigo_activo=v_asset.codigo_activo
        and (
          position(
            ' '||btrim(regexp_replace(translate(lower(b.codigo_activo),'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' '
            in ' '||v_req||' '
          )>0
          or position(
            ' '||btrim(regexp_replace(translate(lower(b.nombre_canonico),'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' '
            in ' '||v_req||' '
          )>0
          or exists (
            select 1
            from jsonb_array_elements_text(coalesce(b.aliases,'[]'::jsonb)) al
            where length(btrim(regexp_replace(translate(lower(al),'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g')))>=8
              and btrim(regexp_replace(translate(lower(al),'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g')) <> lower(b.tipo_activo)
              and position(
                ' '||btrim(regexp_replace(translate(lower(al),'áéíóúüñ','aeiouun'),'[^a-z0-9_ -]+',' ','g'))||' '
                in ' '||v_req||' '
              )>0
          )
        )
    ) then
      return jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_ROUTER_WRITE_TARGET_IDENTITY_UNVERIFIED',
        'router','ACT-0001',
        'asset_type',v_type_hint,
        'action_code',v_action,
        'candidate_asset_code',case when v_asset_found then v_asset.codigo_activo else null end,
        'semantic_gap_code','NON_DERIVABLE_TARGET_IDENTITY',
        'semantic_resolution_required',true,
        'downstream_execution_allowed',false
      );
    end if;
  end if;
  if v_type_hint is null then
    return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_ASSET_TYPE_UNRESOLVED','router','ACT-0001','action_code',v_action,
      'subject_binding_state','UNRESOLVED','subject_candidates',public.lf_router_lexical_candidates_v1(p_request_text),
      'candidate_basis','LEXICAL_TOKEN_OVERLAP_NOT_IDENTITY_NOT_AUTHORITY',
      'semantic_handoff',public.lf_router_intent_handoff_v1(p_request_text,public.lf_router_lexical_candidates_v1(p_request_text),'CANONICAL_ASSET'),
      'semantic_handoff_v2',public.lf_router_intent_handoff_v2(p_request_text,public.lf_router_lexical_candidates_v1(p_request_text),'CANONICAL_ASSET'),
      'semantic_resolution_required',true,
      'semantic_gap_code','ASSET_TYPE_UNRESOLVED_NEEDS_SEMANTIC_RESOLUTION',
      'clarification_policy','AT_MOST_ONE_MATERIAL_QUESTION_ONLY_IF_SEMANTIC_LAYER_CANNOT_INFER',
      'executor_selection_state','NOT_SELECTED',
      'request_sha256',encode(extensions.digest(convert_to(p_request_text,'UTF8'),'sha256'),'hex'),
      'downstream_execution_allowed',false);
  end if;

  select * into v_rule from public.lf_router_action_registry where asset_type=v_type_hint and action_code=v_action and status='ACTIVE';
  if not found then
    return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_OPERATION_NOT_REGISTERED','router','ACT-0001','asset_type',v_type_hint,'action_code',v_action,'asset_code',case when v_asset_found then v_asset.codigo_activo else null end);
  end if;
  if v_rule.requires_existing_target and not v_asset_found then return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_ASSET_NOT_FOUND','router','ACT-0001','asset_type',v_type_hint,'action_code',v_action,
      'subject_binding_state','UNRESOLVED','subject_candidates',public.lf_router_lexical_candidates_v1(p_request_text),
      'candidate_basis','LEXICAL_TOKEN_OVERLAP_NOT_IDENTITY_NOT_AUTHORITY',
      'semantic_handoff',public.lf_router_intent_handoff_v1(p_request_text,public.lf_router_lexical_candidates_v1(p_request_text),'CANONICAL_ASSET'),
      'semantic_handoff_v2',public.lf_router_intent_handoff_v2(p_request_text,public.lf_router_lexical_candidates_v1(p_request_text),'CANONICAL_ASSET'),
      'semantic_resolution_required',true,
      'semantic_gap_code','ASSET_NOT_FOUND_NEEDS_SEMANTIC_RESOLUTION',
      'clarification_policy','AT_MOST_ONE_MATERIAL_QUESTION_ONLY_IF_SEMANTIC_LAYER_CANNOT_INFER',
      'executor_selection_state','NOT_SELECTED',
      'request_sha256',encode(extensions.digest(convert_to(p_request_text,'UTF8'),'sha256'),'hex'),
      'downstream_execution_allowed',false); end if;
  if v_rule.requires_missing_target and v_asset_found then return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_TARGET_ALREADY_EXISTS','router','ACT-0001','asset_type',v_type_hint,'action_code',v_action,'asset_code',v_asset.codigo_activo); end if;

  if v_rule.operation_resolution='NONE' then
    if v_asset_found then select coalesce(jsonb_agg(to_jsonb(x) order by x.adapter_code),'[]'::jsonb) into v_adapters from public.v_lf_router_adapter_bindings x where x.target_asset_code=v_asset.codigo_activo; end if;
    return jsonb_build_object('status','READY_INSPECTION','router','ACT-0001','source','SUPABASE','discovery_source',case when v_type_hint='OPERATION_CODE' then 'public.lf_operation_registry' else 'public.v_lf_fuente_operativa_busqueda' end,'asset',case when v_asset_found then jsonb_build_object('codigo_activo',v_asset.codigo_activo,'nombre_canonico',v_asset.nombre_canonico,'tipo_activo',v_asset.tipo_activo,'subtipo_activo',v_asset.subtipo_activo,'estado_documental',v_asset.estado_documental,'estado_operativo',v_asset.estado_operativo,'version',v_asset.version) else null end,'asset_type',v_type_hint,'action_code',v_action,'operation_code',null,'adapters',v_adapters,'precedence',jsonb_build_array('OPERATION_CONTRACT','POLICY','ADAPTER','PROFILE','SHELL'));
  end if;

  select * into v_operation from public.lf_operation_registry where operation_code=v_rule.operation_code;
  if not found then return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_OPERATION_REGISTRY_MISSING','router','ACT-0001','operation_code',v_rule.operation_code); end if;
  if v_operation.applies_to_asset_type is not null and v_operation.applies_to_asset_type<>v_type_hint then return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_OPERATION_ASSET_TYPE_MISMATCH','router','ACT-0001','asset_type',v_type_hint,'operation_code',v_operation.operation_code,'applies_to_asset_type',v_operation.applies_to_asset_type); end if;

  if exists (
    select 1 from public.lf_test_requirement_bindings b
    where b.subject_type='OPERATION' and b.subject_code=v_operation.operation_code
      and b.status='ACTIVE' and b.required and b.effective_from<=clock_timestamp()
  ) then
    if v_operation.lifecycle_state_code is distinct from public.lf_lifecycle_action_target_state_v1('OPERATION_LIFECYCLE','PROMOTE_OPERATION') then
      return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_OPERATION_NOT_OPERATIONAL','router','ACT-0001','operation_code',v_operation.operation_code,'operation_lifecycle_state',v_operation.lifecycle_state_code);
    end if;
    if v_operation.operation_code<>'EJECUCION_ESTRATEGIA_LF'
       and not public.lf_qualification_current_v1('OPERATION',v_operation.operation_code,public.lf_operation_revision_sha256_v1(v_operation.operation_code)) then
      return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_OPERATION_QUALIFICATION_REQUIRED','router','ACT-0001','operation_code',v_operation.operation_code,'operation_revision_sha256',public.lf_operation_revision_sha256_v1(v_operation.operation_code));
    end if;
  end if;

  -- Strategy26 G-A: the profile asset itself must be runtime-authorized before
  -- EJECUCION_PERFIL_LF can proceed. Runtime capability is not authority.
  if v_operation.operation_code = 'EJECUCION_PERFIL_LF' and v_asset_found then
    if nullif(btrim(coalesce(v_asset.runtime_estado, '')), '') is null
       or nullif(btrim(coalesce(v_asset.estado_operativo, '')), '') is null
       or nullif(btrim(coalesce(v_asset.estado_documental, '')), '') is null then
      return jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_PROFILE_STATE_INCOMPLETE',
        'router','ACT-0001',
        'source','SUPABASE',
        'asset_type',v_type_hint,
        'action_code',v_action,
        'operation_code',v_operation.operation_code,
        'asset_code',v_asset.codigo_activo,
        'downstream_execution_allowed',false
      );
    end if;

    -- runtime_estado is executor-mode compatibility, not lifecycle authority.
    -- Mode-specific admission is enforced by lf_profile_execution_begin_v1.
    if upper(v_asset.estado_operativo) in ('BLOQUEADO','ELIMINADO')
       or upper(v_asset.estado_documental) = 'ELIMINADO' then
      return jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_PROFILE_RUNTIME_STATE_NOT_AUTHORIZED',
        'router','ACT-0001',
        'source','SUPABASE',
        'asset_type',v_type_hint,
        'action_code',v_action,
        'operation_code',v_operation.operation_code,
        'asset_code',v_asset.codigo_activo,
        'profile_state',jsonb_build_object(
          'estado_documental',v_asset.estado_documental,
          'estado_operativo',v_asset.estado_operativo,
          'runtime_estado',v_asset.runtime_estado,
          'impacto_automatico',v_asset.impacto_automatico
        ),
        'downstream_execution_allowed',false
      );
    end if;
  end if;

  select count(*), coalesce(jsonb_agg(jsonb_build_array(c.contract_code,c.contract_sha) order by c.contract_code),'[]'::jsonb)
    into v_contract_count,v_contract_refs
  from public.lf_operation_contracts c
  where c.operation_code=v_operation.operation_code and c.status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO');
  if v_contract_count=0 then return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_ACTIVE_CONTRACT_MISSING','router','ACT-0001','operation_code',v_operation.operation_code); end if;

  select count(*) into v_step_count from public.lf_operation_step_contracts s
  where s.operation_code=v_operation.operation_code and s.status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO');
  if v_step_count=0 then return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_ACTIVE_STEPS_MISSING','router','ACT-0001','operation_code',v_operation.operation_code); end if;

  select jsonb_build_object(
      'step_id',s.step_id,'execution_order',s.execution_order,'contract_code',s.contract_code,
      'blocking_code',s.blocking_code,'status',s.status,'resolver_ref',s.resolver_ref,
      'required_evidence_keys',s.required_evidence_keys,'next_if_pass',s.next_if_pass,'next_if_blocked',s.next_if_blocked
    ) into v_next_step
  from public.lf_operation_step_contracts s
  where s.operation_code=v_operation.operation_code and s.status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')
  order by coalesce(s.execution_order,s.step_order),s.step_id limit 1;

  select count(*) filter (where p.required) into v_required_policy_count
  from public.v_lf_operation_policy_snapshot p
  where p.operation_code=v_operation.operation_code
    and (p_distribution_mode is null or p_distribution_mode=any(p.distribution_modes));

  select count(*) filter (where p.required and p.policy_sha is not null) into v_resolved_policy_count
  from public.v_lf_operation_policy_snapshot p
  where p.operation_code=v_operation.operation_code
    and (p_distribution_mode is null or p_distribution_mode=any(p.distribution_modes));
  if v_required_policy_count>v_resolved_policy_count then
    return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_REQUIRED_POLICY_MISSING','router','ACT-0001','operation_code',v_operation.operation_code,'required_policy_count',v_required_policy_count,'resolved_policy_count',v_resolved_policy_count);
  end if;

  select coalesce(jsonb_agg(jsonb_build_array(p.policy_code,p.policy_version,p.policy_sha) order by p.policy_role,p.policy_code),'[]'::jsonb) into v_policy_refs
  from public.v_lf_operation_policy_snapshot p
  where p.operation_code=v_operation.operation_code and (p_distribution_mode is null or p_distribution_mode=any(p.distribution_modes));

  if v_asset_found then select coalesce(jsonb_agg(to_jsonb(x) order by x.adapter_code),'[]'::jsonb) into v_adapters from public.v_lf_router_adapter_bindings x where x.target_asset_code=v_asset.codigo_activo; end if;

  if exists (select 1 from jsonb_array_elements(v_adapters) e(value) left join public.v_lf_fuente_operativa f on f.codigo_activo=e.value->>'adapter_code' where lower(coalesce(e.value#>>'{adapter_metadata,router_discoverable}','false'))='true' and (lower(coalesce(e.value#>>'{adapter_metadata,runtime_enabled}','false'))<>'true' or f.codigo_activo is null or upper(coalesce(f.runtime_estado,''))='NO_HABILITADO')) then
    return jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_ADAPTER_RUNTIME_NOT_AUTHORIZED','router','ACT-0001','source','SUPABASE','asset_type',v_type_hint,'action_code',v_action,'operation_code',v_operation.operation_code,'adapters',v_adapters,'adapter_runtime_authority_source','public.v_lf_fuente_operativa','downstream_execution_allowed',false);
  end if;

  -- IG is a selected READ_ONLY skill of the profile, never a Router branch.

  return jsonb_build_object(
    'status','READY_TO_EXECUTE','router','ACT-0001','source','SUPABASE','discovery_source',case when v_type_hint='OPERATION_CODE' then 'public.lf_operation_registry' else 'public.v_lf_fuente_operativa_busqueda' end,
    'asset',case when v_asset_found then jsonb_build_object('codigo_activo',v_asset.codigo_activo,'nombre_canonico',v_asset.nombre_canonico,'tipo_activo',v_asset.tipo_activo,'subtipo_activo',v_asset.subtipo_activo,'estado_documental',v_asset.estado_documental,'estado_operativo',v_asset.estado_operativo,'version',v_asset.version) else null end,
    'asset_type',v_type_hint,'action_code',v_action,'operation_code',v_operation.operation_code,
    'operation_status',v_operation.status,'operation_lifecycle_state',v_operation.lifecycle_state_code,'operation_applies_to_asset_type',v_operation.applies_to_asset_type,
    'contract_count',v_contract_count,'contract_refs',v_contract_refs,
    'step_count',v_step_count,'next_step',v_next_step,'next_step_ref',v_operation.operation_code||'/'||(v_next_step->>'step_id'),
    'required_policy_count',v_required_policy_count,'resolved_policy_count',v_resolved_policy_count,'policy_refs',v_policy_refs,
    'policy_stale_guard','public.lf_operation_policy_snapshot_guard_v1','adapters',v_adapters,
    'precedence',jsonb_build_array('OPERATION_CONTRACT','POLICY','ADAPTER','PROFILE','SHELL'),
    'composition_order',jsonb_build_array('SHELL','PROFILE','ADAPTER','POLICY_AND_CONTRACT_GATES'),
    'downstream_execution_allowed',true
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.lf_router_block_decorate_v1(p_result jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  g public.lf_router_block_guidance_v1%rowtype;
  v_contract jsonb; v_fb text; v_fb_ok boolean := false; v_reason text; v_disp text; v_out jsonb;
BEGIN
  IF p_result IS NULL OR jsonb_typeof(p_result) <> 'object' OR p_result->>'status' IS DISTINCT FROM 'BLOCKED' THEN
    RETURN p_result;
  END IF;
  SELECT * INTO g FROM public.lf_router_block_guidance_v1 WHERE blocking_code = p_result->>'blocking_code';
  IF NOT FOUND THEN SELECT * INTO g FROM public.lf_router_block_guidance_v1 WHERE blocking_code='DEFAULT'; END IF;
  SELECT value INTO v_contract FROM public.lf_router_architecture_config_v1 WHERE config_key='COMMON_CONTRACT';
  v_disp := g.disposition;
  v_out := jsonb_build_object(
    'message','La operacion aun no esta lista para ejecutarse',
    'operation_ready',false,
    'downstream_execution_allowed',false,
    'disposition',v_disp,
    'implementation_guidance',jsonb_build_object(
      'owner_layer',g.owner_layer,'implement_in',g.implement_in,'not_allowed',to_jsonb(g.not_allowed),
      'common_contract',v_contract));
  IF v_disp = 'ROUTE_TO_FALLBACK_PROFILE' THEN
    SELECT value->>'profile_code' INTO v_fb FROM public.lf_router_architecture_config_v1 WHERE config_key='FALLBACK_PROFILE';
    SELECT true INTO v_fb_ok FROM public.lf_activos a
      JOIN public.lf_profile_selection_registry_v1 r ON r.profile_code=a.codigo_activo AND r.descriptor_status='CURRENT'
     WHERE a.codigo_activo=v_fb AND a.tipo_activo='PERFIL' AND a.archived_at IS NULL
       AND nullif(a.metadata->>'profile_slug','') IS NOT NULL AND nullif(a.metadata->>'canonical_profile_key','') IS NOT NULL
     LIMIT 1;
    IF coalesce(v_fb_ok,false) THEN
      v_out := v_out || jsonb_build_object('fallback_profile',v_fb,'fallback_profile_status','READY',
        'derive_via','LF_ROUTER_PROFILE_EXECUTION_HANDOFF_V1','original_blocking_code',p_result->>'blocking_code');
    ELSE
      v_out := v_out || jsonb_build_object('disposition','BLOCK_NOT_READY','fallback_profile',v_fb,'fallback_profile_status','UNAVAILABLE',
        'fallback_unavailable_reason','El perfil de fallback no esta CURRENT en el registro, o esta archivado, o le falta profile_slug/canonical_profile_key');
    END IF;
  END IF;
  -- aditivo de verdad: ante colision de claves gana el resultado original del Router
  RETURN v_out || p_result;
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_router_resolve_v1(p_request_text text, p_target_hint text DEFAULT NULL::text, p_action_hint text DEFAULT NULL::text, p_asset_type_hint text DEFAULT NULL::text, p_distribution_mode text DEFAULT 'ROUTER'::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  SELECT public.lf_router_block_decorate_v1(
    public.lf_router_resolve_core_v1(p_request_text,p_target_hint,p_action_hint,p_asset_type_hint,p_distribution_mode))
$function$;

CREATE OR REPLACE FUNCTION public.lf_router_intent_handoff_v2(p_request_text text, p_candidates jsonb, p_reference_kind text, p_conditions jsonb DEFAULT '[]'::jsonb, p_source_currentness jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
WITH c AS (
 SELECT CASE WHEN jsonb_typeof(coalesce(p_candidates,'[]'::jsonb))='array'
   THEN coalesce(p_candidates,'[]'::jsonb) ELSE '[]'::jsonb END a
), refs AS (
 SELECT coalesce(jsonb_agg(to_jsonb(ref) ORDER BY ord) FILTER(WHERE ref IS NOT NULL),'[]'::jsonb) a
 FROM c LEFT JOIN LATERAL jsonb_array_elements(c.a) WITH ORDINALITY x(item,ord) ON true
 LEFT JOIN LATERAL (SELECT nullif(coalesce(
   x.item->>'asset_code',x.item->>'artifact_ref',x.item->>'path',x.item->>'screen_code',
   x.item->>'operation_code',x.item->>'codigo_activo',x.item->>'code',x.item->>'name'),'') ref) r ON true
), src AS (
 SELECT jsonb_build_object(
   'status','CURRENT',
   'router_source_md5',md5(pg_get_functiondef('public.lf_router_resolve_v1(text,text,text,text,text)'::regprocedure)),
   'authority','ACT-0001_DB_CURRENT') j
)
SELECT jsonb_build_object(
 'schema_version','LF_ROUTER_SEMANTIC_REQUEST_V1','router','ACT-0001',
 'literal_request',p_request_text,
 'request_sha256',encode(extensions.digest(convert_to(coalesce(p_request_text,''),'UTF8'),'sha256'),'hex'),
 'reference_kind',p_reference_kind,'candidate_subjects',(SELECT a FROM c),
 'positive_target_refs','[]'::jsonb,'excluded_target_refs','[]'::jsonb,
 'allowed_scope',(SELECT a FROM refs),'forbidden_scope','[]'::jsonb,
 'conditions',CASE WHEN jsonb_typeof(coalesce(p_conditions,'[]'::jsonb))='array'
                   THEN coalesce(p_conditions,'[]'::jsonb) ELSE jsonb_build_array(p_conditions) END,
 'source_currentness',
   (CASE WHEN jsonb_typeof(coalesce(p_source_currentness,'{}'::jsonb))='object'
         THEN coalesce(p_source_currentness,'{}'::jsonb) ELSE '{}'::jsonb END)||(SELECT j FROM src)
);
$function$;

CREATE OR REPLACE FUNCTION public.lf_router_action_binding_snapshot_v1(p_request_text text, p_asset_type text, p_action_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  v_rule public.lf_router_action_registry%rowtype;
  v_body jsonb;
BEGIN
  SELECT * INTO v_rule
  FROM public.lf_router_action_registry
  WHERE asset_type=upper(nullif(btrim(coalesce(p_asset_type,'')),''))
    AND action_code=upper(nullif(btrim(coalesce(p_action_code,'')),''))
    AND status='ACTIVE'
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object(
      'schema_version','LF_ROUTER_ACTION_BINDING_V1',
      'valid',false,
      'code','ROUTER_ACTION_BINDING_REGISTRY_MISSING'
    );
  END IF;

  v_body:=jsonb_build_object(
    'schema_version','LF_ROUTER_ACTION_BINDING_V1',
    'source','ACT-0001_PRE_SEMANTIC_DERIVATION',
    'request_sha256',encode(extensions.digest(convert_to(coalesce(p_request_text,''),'UTF8'),'sha256'),'hex'),
    'asset_type',v_rule.asset_type,
    'candidate_action_code',v_rule.action_code,
    'action_registry_operation_code',v_rule.operation_code,
    'action_registry_status',v_rule.status,
    'router_source_md5',md5(pg_get_functiondef('public.lf_router_resolve_v1(text,text,text,text,text)'::regprocedure))
  );

  RETURN v_body||jsonb_build_object(
    'binding_sha256','sha256:'||encode(
      extensions.digest(convert_to(v_body::text,'UTF8'),'sha256'),'hex'
    )
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_router_lexical_candidates_v1(p_request_text text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  WITH toks AS (
    SELECT DISTINCT CASE WHEN length(w)>4 AND w LIKE '%s' THEN left(w,length(w)-1) ELSE w END AS tk
    FROM regexp_split_to_table(regexp_replace(translate(lower(coalesce(p_request_text,'')),
           'áéíóúüñ','aeiouun'),'[^a-z0-9]+',' ','g'),' ') AS w
    WHERE length(w)>=5
      AND w NOT IN ('quiero','revisa','ayudame','muestrame','estan','esta','como','sobre','solo',
                    'lectura','cambia','semana','pasada','curso','afectan','armar','para')
  ), cat AS (
    SELECT b.codigo_activo, b.tipo_activo,
           ' '||regexp_replace(translate(lower(b.codigo_activo||' '||b.nombre_canonico||' '
             ||coalesce(b.aliases::text,'')||' '||coalesce(b.keywords::text,'')),
             'áéíóúüñ','aeiouun'),'[^a-z0-9]+',' ','g')||' ' AS norm
    FROM public.v_lf_fuente_operativa_busqueda b
  ), sc AS (
    SELECT c.codigo_activo, c.tipo_activo, count(*) AS score
    FROM toks t JOIN cat c ON position(' '||t.tk IN c.norm)>0
    GROUP BY 1,2
  ), top5 AS (SELECT * FROM sc ORDER BY score DESC, codigo_activo LIMIT 5)
  SELECT coalesce(jsonb_agg(jsonb_build_object('asset_code',codigo_activo,'asset_type',tipo_activo)
                            ORDER BY score DESC, codigo_activo),'[]'::jsonb)
  FROM top5
$function$;

CREATE OR REPLACE FUNCTION public.lf_router_semantic_resume_validate_v1(p_request jsonb, p_result jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
 c jsonb:='[]'::jsonb; bad int:=0; h text; cur text; ok boolean:=true; d text;
BEGIN
 IF jsonb_typeof(p_request)<>'object' OR jsonb_typeof(p_result)<>'object' THEN ok:=false; END IF;
 IF ok AND (NOT(p_request ?& ARRAY['schema_version','router','literal_request','request_sha256','reference_kind',
   'candidate_subjects','positive_target_refs','excluded_target_refs','allowed_scope','forbidden_scope','conditions','source_currentness'])
   OR NOT(p_result ?& ARRAY['schema_version','request_sha256','decision','positive_target_refs','excluded_target_refs',
   'allowed_scope','forbidden_scope','conditions','material_ambiguities','clarification_question','semantic_receipt_sha256']))
 THEN ok:=false; END IF;
 IF ok AND (p_request->>'schema_version'<>'LF_ROUTER_SEMANTIC_REQUEST_V1'
   OR p_request->>'router'<>'ACT-0001' OR p_result->>'schema_version'<>'LF_ROUTER_SEMANTIC_RESULT_V1') THEN ok:=false; END IF;
 IF ok AND (jsonb_typeof(p_request->'candidate_subjects')<>'array'
   OR jsonb_typeof(p_request->'excluded_target_refs')<>'array' OR jsonb_typeof(p_request->'allowed_scope')<>'array'
   OR jsonb_typeof(p_request->'forbidden_scope')<>'array' OR jsonb_typeof(p_request->'conditions')<>'array'
   OR jsonb_typeof(p_request->'source_currentness')<>'object'
   OR jsonb_typeof(p_result->'positive_target_refs')<>'array' OR jsonb_typeof(p_result->'excluded_target_refs')<>'array'
   OR jsonb_typeof(p_result->'allowed_scope')<>'array' OR jsonb_typeof(p_result->'forbidden_scope')<>'array'
   OR jsonb_typeof(p_result->'conditions')<>'array' OR jsonb_typeof(p_result->'material_ambiguities')<>'array') THEN ok:=false; END IF;
 IF ok AND p_result ?| ARRAY['operation_code','action_code','candidate_action_code','router_action_binding','executor','executor_mode','effect_authority','downstream_execution_allowed','route_authority'] THEN ok:=false; END IF;

 IF ok THEN
   h:=encode(extensions.digest(convert_to(coalesce(p_request->>'literal_request',''),'UTF8'),'sha256'),'hex');
   cur:=md5(pg_get_functiondef('public.lf_router_resolve_v1(text,text,text,text,text)'::regprocedure));
   IF p_request->>'request_sha256'<>h OR p_result->>'request_sha256'<>h
      OR p_request#>>'{source_currentness,status}'<>'CURRENT'
      OR p_request#>>'{source_currentness,router_source_md5}'<>cur THEN ok:=false; END IF;
 END IF;

 IF ok THEN
   SELECT coalesce(jsonb_agg(to_jsonb(ref) ORDER BY ord) FILTER(WHERE ref IS NOT NULL),'[]'::jsonb) INTO c
   FROM jsonb_array_elements(p_request->'candidate_subjects') WITH ORDINALITY x(item,ord)
   LEFT JOIN LATERAL (SELECT nullif(coalesce(x.item->>'asset_code',x.item->>'artifact_ref',x.item->>'path',
     x.item->>'screen_code',x.item->>'operation_code',x.item->>'codigo_activo',x.item->>'code',x.item->>'name'),'') ref) r ON true;

   SELECT count(*) INTO bad FROM jsonb_array_elements_text(p_result->'positive_target_refs') z(v)
    WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(c) q(v) WHERE q.v=z.v);
   IF bad>0 THEN ok:=false; END IF;
   SELECT count(*) INTO bad FROM jsonb_array_elements_text(p_result->'allowed_scope') z(v)
    WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(p_request->'allowed_scope') q(v) WHERE q.v=z.v);
   IF bad>0 THEN ok:=false; END IF;
   SELECT count(*) INTO bad FROM jsonb_array_elements_text(p_request->'excluded_target_refs') z(v)
    WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(p_result->'excluded_target_refs') q(v) WHERE q.v=z.v);
   IF bad>0 THEN ok:=false; END IF;
   SELECT count(*) INTO bad FROM jsonb_array_elements_text(p_request->'forbidden_scope') z(v)
    WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(p_result->'forbidden_scope') q(v) WHERE q.v=z.v);
   IF bad>0 THEN ok:=false; END IF;
   SELECT count(*) INTO bad FROM jsonb_array_elements_text(p_result->'positive_target_refs') p(v)
    JOIN jsonb_array_elements_text(p_result->'excluded_target_refs') e(v) ON e.v=p.v;
   IF bad>0 OR NOT((p_result->'conditions') @> (p_request->'conditions')) THEN ok:=false; END IF;
 END IF;

 d:=p_result->>'decision';
 IF ok AND d NOT IN('RESOLVED','CLARIFICATION_REQUIRED','BLOCKED') THEN ok:=false; END IF;
 IF ok AND coalesce(p_result->>'semantic_receipt_sha256','')!~'^[0-9a-f]{64}$' THEN ok:=false; END IF;
 IF ok AND d='CLARIFICATION_REQUIRED' AND nullif(btrim(coalesce(p_result->>'clarification_question','')),'') IS NULL THEN ok:=false; END IF;
 IF ok AND d='RESOLVED' AND jsonb_array_length(p_result->'material_ambiguities')<>0 THEN ok:=false; END IF;

 RETURN jsonb_build_object(
  'schema_version','LF_ROUTER_SEMANTIC_RESUME_VALIDATION_V1',
  'status',CASE WHEN ok THEN 'VALID' ELSE 'BLOCKED' END,
  'router_resume_allowed',(ok AND d='RESOLVED'),'route_authority',false,'effect_authority',false,
  'downstream_execution_allowed',false,'request_sha256',p_request->>'request_sha256',
  'next_action',CASE WHEN NOT ok THEN 'STAY_BLOCKED' WHEN d='RESOLVED' THEN 'ACT0001_REDERIVE_ROUTE_AND_AUTHORITY'
                     WHEN d='CLARIFICATION_REQUIRED' THEN 'CALLER_INTERACTION_REQUIRED' ELSE 'STAY_BLOCKED' END
 );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_router_semantic_resume_route_v1(p_request jsonb, p_result jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  v_validation jsonb;
  v_target text;
  v_asset_type text;
  v_candidate_count integer:=0;
  v_probe jsonb;
  v_action text;
  v_route jsonb;
  v_request_sha text;
  v_action_binding jsonb;
BEGIN
  v_validation:=public.lf_router_semantic_resume_validate_v1(p_request,p_result);

  IF coalesce(v_validation->>'status','')<>'VALID'
     OR coalesce((v_validation->>'router_resume_allowed')::boolean,false) IS NOT TRUE
     OR p_result->>'decision'<>'RESOLVED'
  THEN
    RETURN jsonb_build_object(
      'schema_version','LF_ROUTER_SEMANTIC_ROUTE_RESUME_V1',
      'status','BLOCKED',
      'blocking_code','BLOCK_SEMANTIC_RESUME_INVALID',
      'resume_validation',v_validation,
      'semantic_result_route_authority',false,
      'semantic_result_effect_authority',false,
      'downstream_execution_allowed',false
    );
  END IF;

  IF jsonb_array_length(p_result->'positive_target_refs')<>1 THEN
    RETURN jsonb_build_object(
      'schema_version','LF_ROUTER_SEMANTIC_ROUTE_RESUME_V1',
      'status','BLOCKED',
      'blocking_code','BLOCK_SEMANTIC_RESUME_TARGET_CARDINALITY',
      'resume_validation',v_validation,
      'semantic_result_route_authority',false,
      'semantic_result_effect_authority',false,
      'downstream_execution_allowed',false
    );
  END IF;

  v_target:=p_result#>>'{positive_target_refs,0}';
  SELECT count(*),
         min(coalesce(x.item->>'asset_type',
                      case when x.item ? 'operation_code' then 'OPERATION_CODE' else null end))
    INTO v_candidate_count,v_asset_type
  FROM jsonb_array_elements(p_request->'candidate_subjects') x(item)
  WHERE coalesce(
    x.item->>'asset_code',
    x.item->>'operation_code',
    x.item->>'codigo_activo',
    x.item->>'code'
  )=v_target;

  IF v_candidate_count<>1 OR nullif(v_asset_type,'') IS NULL THEN
    RETURN jsonb_build_object(
      'schema_version','LF_ROUTER_SEMANTIC_ROUTE_RESUME_V1',
      'status','BLOCKED',
      'blocking_code','BLOCK_SEMANTIC_RESUME_TARGET_NOT_CANONICAL_ASSET',
      'resume_validation',v_validation,
      'semantic_result_route_authority',false,
      'semantic_result_effect_authority',false,
      'downstream_execution_allowed',false
    );
  END IF;

  v_request_sha:=p_request->>'request_sha256';

  IF p_request ? 'router_action_binding' THEN
    v_action_binding:=public.lf_router_semantic_action_binding_validate_v1(
      p_request,v_target,v_asset_type
    );
    IF coalesce((v_action_binding->>'valid')::boolean,false) IS NOT TRUE THEN
      RETURN jsonb_build_object(
        'schema_version','LF_ROUTER_SEMANTIC_ROUTE_RESUME_V1',
        'status','BLOCKED',
        'blocking_code','BLOCK_SEMANTIC_RESUME_ACTION_BINDING_INVALID',
        'resume_validation',v_validation,
        'router_action_binding_validation',v_action_binding,
        'semantic_result_route_authority',false,
        'semantic_result_effect_authority',false,
        'downstream_execution_allowed',false
      );
    END IF;
    v_action:=v_action_binding->>'candidate_action_code';

    -- Re-read ACT-0001 using the original Router-derived action candidate.
    -- The specialist never supplies or changes this value.
    v_probe:=public.lf_router_resolve_v1(
      p_request->>'literal_request',v_target,v_action,v_asset_type,'ROUTER'
    );
    IF v_probe->>'blocking_code'<>'BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED'
       OR v_probe->>'candidate_action_code' IS DISTINCT FROM v_action
       OR v_probe->>'candidate_asset_type' IS DISTINCT FROM v_asset_type
    THEN
      RETURN jsonb_build_object(
        'schema_version','LF_ROUTER_SEMANTIC_ROUTE_RESUME_V1',
        'status','BLOCKED',
        'blocking_code','BLOCK_SEMANTIC_RESUME_ACTION_BINDING_RECHECK_FAILED',
        'resume_validation',v_validation,
        'router_action_binding_validation',v_action_binding,
        'router_probe',v_probe,
        'semantic_result_route_authority',false,
        'semantic_result_effect_authority',false,
        'downstream_execution_allowed',false
      );
    END IF;
  ELSE
    -- Legacy T2 requests retain the prior fail-closed derivation path.
    v_probe:=public.lf_router_resolve_v1(
      p_request->>'literal_request',v_target,null,v_asset_type,'ROUTER'
    );
    IF v_probe->>'blocking_code'<>'BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED'
       OR nullif(v_probe->>'candidate_action_code','') IS NULL
       OR v_probe->>'candidate_asset_type' IS DISTINCT FROM v_asset_type
    THEN
      RETURN jsonb_build_object(
        'schema_version','LF_ROUTER_SEMANTIC_ROUTE_RESUME_V1',
        'status','BLOCKED',
        'blocking_code','BLOCK_SEMANTIC_RESUME_ROUTER_PROBE_UNEXPECTED',
        'resume_validation',v_validation,
        'router_probe',v_probe,
        'semantic_result_route_authority',false,
        'semantic_result_effect_authority',false,
        'downstream_execution_allowed',false
      );
    END IF;
    v_action:=v_probe->>'candidate_action_code';
  END IF;

  -- Transaction-local, postgres-only attestation. Direct service_role/read-only
  -- calls to lf_router_resolve_v1 cannot satisfy current_user='postgres'.
  PERFORM set_config('lf.router_semantic_resume_request_sha',v_request_sha,true);
  PERFORM set_config('lf.router_semantic_resume_target',v_target,true);
  PERFORM set_config('lf.router_semantic_resume_action',v_action,true);
  PERFORM set_config('lf.router_semantic_resume_asset_type',v_asset_type,true);

  BEGIN
    v_route:=public.lf_router_resolve_v1(
      p_request->>'literal_request',
      v_target,
      v_action,
      v_asset_type,
      'ROUTER'
    );
  EXCEPTION WHEN OTHERS THEN
    PERFORM set_config('lf.router_semantic_resume_request_sha','',true);
    PERFORM set_config('lf.router_semantic_resume_target','',true);
    PERFORM set_config('lf.router_semantic_resume_action','',true);
    PERFORM set_config('lf.router_semantic_resume_asset_type','',true);
    RAISE;
  END;

  PERFORM set_config('lf.router_semantic_resume_request_sha','',true);
  PERFORM set_config('lf.router_semantic_resume_target','',true);
  PERFORM set_config('lf.router_semantic_resume_action','',true);
  PERFORM set_config('lf.router_semantic_resume_asset_type','',true);

  IF v_route->>'router' IS DISTINCT FROM 'ACT-0001'
     OR v_route->>'blocking_code' IN (
       'BLOCK_MULTIPLE_EXACT_TARGETS_NEED_SCOPE',
       'BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED',
       'BLOCK_SCOPE_SEMANTICS_UNATTESTED',
       'BLOCK_UNSTRUCTURED_MUTATION_INTENT_UNATTESTED'
     )
  THEN
    RETURN jsonb_build_object(
      'schema_version','LF_ROUTER_SEMANTIC_ROUTE_RESUME_V1',
      'status','BLOCKED',
      'blocking_code','BLOCK_SEMANTIC_RESUME_ROUTER_REDERIVE_INVALID',
      'resume_validation',v_validation,
      'router_probe',v_probe,
      'router_result',v_route,
      'semantic_result_route_authority',false,
      'semantic_result_effect_authority',false,
      'downstream_execution_allowed',false
    );
  END IF;

  RETURN jsonb_build_object(
    'schema_version','LF_ROUTER_SEMANTIC_ROUTE_RESUME_V1',
    'status','ROUTER_REDERIVED',
    'request_sha256',v_request_sha,
    'validated_target_ref',v_target,
    'router_derived_action_code',v_action,
    'resume_validation',v_validation,
    'router_probe',v_probe,
    'router_result',v_route,
    'semantic_result_route_authority',false,
    'semantic_result_effect_authority',false,
    'downstream_execution_allowed',false,
    'next_action','OBSERVE_ROUTER_RESULT_T2_SHADOW_ONLY'
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_profile_skill_selection_prepare_context_v1(p_profile_code text, p_channel text, p_decision jsonb, p_ctx jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v_required jsonb:='[]'::jsonb;v_candidates jsonb:='[]'::jsonb;
 v_selected jsonb:='[]'::jsonb;v_findings jsonb:='[]'::jsonb;
 v_unavailable jsonb:='[]'::jsonb;v_input jsonb;
 v_item jsonb;v_choices jsonb;v_one jsonb;v_reason text;v_refs jsonb;
 v_ctx jsonb:=coalesce(p_ctx,'{}'::jsonb);
 r record;n integer;k text;
BEGIN
 IF nullif(btrim(coalesce(p_profile_code,'')),'') IS NULL
 OR p_channel NOT IN ('PRODUCTO','PROGRAMACION','OPERACIONES')
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_PROFILE_CHANNEL_INVALID'); END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_profile_selection_registry_v1 d
  JOIN public.lf_profile_selector_policy_v1 p USING(profile_code)
  WHERE d.profile_code=p_profile_code AND d.descriptor_status='CURRENT'
    AND p_channel=ANY(p.channels))
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_PROFILE_AUTHORITY_INVALID'); END IF;
 IF jsonb_typeof(v_ctx)<>'object' THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_CONTEXT_TRANSPORT_INVALID'); END IF;
 IF v_ctx<>'{}'::jsonb AND (
     v_ctx->>'profile_code' IS DISTINCT FROM p_profile_code
     OR v_ctx->>'channel' IS DISTINCT FROM p_channel
     OR coalesce(v_ctx->>'step','') !~ '^(30|40|45|47|50|60|70|80)$')
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_CONTEXT_BINDING_INVALID'); END IF;
 v_input:=coalesce(v_ctx->'input','{}'::jsonb);
 IF jsonb_typeof(v_input)<>'object' THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_INPUT_TRANSPORT_INVALID'); END IF;
 FOR r IN SELECT p.skill_code,p.selection_mode,p.required_operation,p.allowed_effects,
      c.status AS catalog_status,c.effect,c.required_operation AS catalog_operation,c.handler_fn,
      c.input_required,d.descriptor_status,d.descriptor,d.source_revision,d.source_ref
   FROM public.lf_skill_selector_policy_v1 p
   LEFT JOIN public.lf_skill_catalog_v1 c USING(skill_code)
   LEFT JOIN public.lf_skill_selection_registry_v1 d USING(skill_code)
   WHERE p.profile_code=p_profile_code AND p.enabled AND p_channel=ANY(p.channels)
     AND (
       (p.skill_code IN ('INPUT_GOVERNANCE_CONTEXT_PACK','PROFILE_UPDATE_APPLY','SCREEN_RULES_SNAPSHOT','SKILL_UPDATE_APPLY','PROFILE_RUNTIME_TRANSITION','RULE_CREATE_APPLY','RULE_LINK_APPLY','RULE_UPDATE_APPLY','RULE_UPDATE_PROPOSE')
        AND NOT (p.applicability_contract ?| ARRAY['selection_business','selection_businesses'])
        AND NOT EXISTS (SELECT 1 FROM public.lf_skill_selector_policy_v1 sp
          WHERE sp.skill_code=p.skill_code AND sp.applicability_contract ?| ARRAY['selection_business','selection_businesses']))
       OR EXISTS (
         SELECT 1
         FROM public.lf_operation_execution parent
         WHERE parent.execution_id=v_ctx#>>'{input,execution_id}'
           AND parent.operation_code='EJECUCION_PERFIL_LF'
           AND parent.status='IN_PROGRESS'
           AND parent.target_code=p_profile_code
           AND parent.manifest#>>'{router_profile_handoff,channel}'=p_channel
           AND parent.manifest#>>'{router_profile_handoff,literal_request}'=v_ctx->>'request_text'
           AND (
             (p.applicability_contract ? 'selection_business'
              AND NOT (p.applicability_contract ? 'selection_businesses')
              AND p.applicability_contract->>'selection_business' IN ('LF','SALY')
              AND parent.manifest#>>'{router_profile_handoff,business}' =
                    p.applicability_contract->>'selection_business')
             OR
             (NOT (p.applicability_contract ? 'selection_business')
              AND p.applicability_contract->'selection_businesses' IN
                    ('["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb)
              AND parent.manifest#>>'{router_profile_handoff,business}' IN ('LF','SALY'))
           )
       )
     )
   ORDER BY p.skill_code
 LOOP
   IF r.selection_mode NOT IN ('SEMANTIC_OPTIONAL','DETERMINISTIC_REQUIRED')
   OR r.catalog_status IS DISTINCT FROM 'READY'
   OR r.descriptor_status IS DISTINCT FROM 'CURRENT'
   OR r.catalog_operation IS DISTINCT FROM r.required_operation
   OR r.effect IS NULL OR NOT r.effect=ANY(r.allowed_effects)
   OR coalesce(r.source_revision,'')='' OR r.descriptor->>'schema_version'<>'LF_SKILL_SELECTION_DESCRIPTOR_V1'
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_POLICY_CATALOG_SOURCE_INVALID',
          'skill_code',r.skill_code); END IF;
   IF EXISTS (SELECT 1 FROM public.lf_skill_selector_policy_v1 p
      WHERE p.profile_code=p_profile_code AND p.skill_code=r.skill_code
        AND p.owner_decision_required)
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_OWNER_AUTHORITY_REQUIRED'); END IF;
   IF r.catalog_operation<>'EJECUCION_PERFIL_LF' OR r.effect<>'READ_ONLY' THEN
      v_unavailable:=v_unavailable||jsonb_build_array(jsonb_build_object(
       'skill_code',r.skill_code,'reason','OTHER_OPERATION_OR_EFFECT_NOT_STEP40'));
      CONTINUE;
   END IF;
   IF EXISTS(SELECT 1 FROM unnest(r.input_required) f
      WHERE NOT (v_input ? f)
      OR v_input->f IN ('null'::jsonb,'""'::jsonb,'"{}"'::jsonb,'{}'::jsonb,'[]'::jsonb)
      OR (jsonb_typeof(v_input->f)='string' AND btrim(v_input->>f)=''))
   THEN v_unavailable:=v_unavailable||jsonb_build_array(jsonb_build_object(
      'skill_code',r.skill_code,'reason','INPUT_REQUIRED_NOT_AVAILABLE',
      'required',to_jsonb(r.input_required),'step',v_ctx->>'step'));
      CONTINUE;
   END IF;
   v_item:=jsonb_build_object('skill_code',r.skill_code,'handler_fn',r.handler_fn,
      'required_operation',r.catalog_operation,'effect',r.effect,
      'input_required',to_jsonb(r.input_required),'source_revision',r.source_revision,
      'source_ref',r.source_ref,'descriptor',r.descriptor,
      'selection_context',jsonb_build_object(
        'request_text',v_ctx->>'request_text','intent',v_ctx->>'intent',
        'profile_code',p_profile_code,'channel',p_channel,
        'step',v_ctx->>'step','input_summary',v_ctx->'input_summary'));
   IF r.selection_mode='DETERMINISTIC_REQUIRED' THEN
      v_required:=v_required||jsonb_build_array(v_item||
      jsonb_build_object('selection_mode','DETERMINISTIC_POLICY',
       'selection_evidence',jsonb_build_object('source_revision',r.source_revision)));
   ELSE v_candidates:=v_candidates||jsonb_build_array(v_item); END IF;
 END LOOP;
 IF p_decision IS NULL THEN
   IF jsonb_array_length(v_candidates)=1 AND v_candidates->0->>'effect'='READ_ONLY' THEN
     v_item:=v_candidates->0;
     v_selected:=jsonb_build_array(v_item||jsonb_build_object(
      'selection_mode','DETERMINISTIC_INPUT_UNIQUE',
      'selection_evidence',jsonb_build_object(
       'reason','ONE_ELIGIBLE_READ_ONLY_SKILL_WITH_VALID_INPUT',
       'source_revision',v_item->>'source_revision',
       'input_required',v_item->'input_required','step',v_ctx->>'step')));
   ELSE
     v_findings:=jsonb_build_array(jsonb_build_object(
       'finding_code','SKILL_SEMANTIC_SELECTION_NOT_SUBMITTED',
       'finding_alias','SKILL_SELECTION_PENDING_FINDING',
       'continuation_allowed',true,'production_authorized',false,
       'candidate_count',jsonb_array_length(v_candidates),
       'remediation_action','SUBMIT_SKILL_SELECTION'));
   END IF;
 ELSE
   IF jsonb_typeof(p_decision)<>'object' THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_DECISION_TRANSPORT_INVALID'); END IF;
   IF p_decision ? 'legacy_block_code' THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code',p_decision->>'legacy_block_code'); END IF;
   IF p_decision ? 'selected_skill_code' OR
      jsonb_typeof(p_decision->'selected_skill_codes')<>'array' THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_LIST_SCHEMA_INVALID'); END IF;
   v_choices:=p_decision->'selected_skill_codes';
   n:=jsonb_array_length(v_choices);
   IF n>2 THEN RETURN jsonb_build_object('status','BLOCKED',
     'blocking_code','SKILL_SELECTION_TICKET_LIMIT_EXCEEDED','maximum',2); END IF;
   IF EXISTS(SELECT 1 FROM jsonb_array_elements(v_choices) v
     WHERE jsonb_typeof(v)<>'string' OR nullif(btrim(v#>>'{}'),'') IS NULL)
   OR (SELECT count(DISTINCT v#>>'{}') FROM jsonb_array_elements(v_choices) v)<>n
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_LIST_INVALID_OR_DUPLICATE'); END IF;
   v_reason:=nullif(btrim(coalesce(p_decision->>'reason','')),'');
   v_refs:=p_decision->'evidence_refs';
   IF v_reason IS NULL THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_REASON_MISSING'); END IF;
   IF n>0 AND (jsonb_typeof(v_refs)<>'array' OR jsonb_array_length(v_refs)=0
       OR p_decision->>'review_mode'<>'CURRENT_CONTEXT_REVIEW') THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_EVIDENCE_INVALID'); END IF;
   FOR v_one IN SELECT value FROM jsonb_array_elements(v_choices) LOOP
      k:=v_one#>>'{}';
      SELECT x INTO v_item FROM jsonb_array_elements(v_candidates) x WHERE x->>'skill_code'=k;
      IF v_item IS NULL THEN RETURN jsonb_build_object('status','BLOCKED',
        'blocking_code','SKILL_SELECTION_NOT_IN_ELIGIBLE_INPUT_CANDIDATES','skill_code',k); END IF;
      IF (p_decision->'descriptor_revisions'->>k) IS DISTINCT FROM v_item->>'source_revision' THEN
         RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_SOURCE_STALE',
             'skill_code',k); END IF;
      v_selected:=v_selected||jsonb_build_array(v_item||jsonb_build_object(
        'selection_mode','SEMANTIC_DESCRIPTOR',
        'selection_evidence',jsonb_build_object('reason',v_reason,'evidence_refs',v_refs,
           'descriptor_revision',v_item->>'source_revision',
           'review_mode','CURRENT_CONTEXT_REVIEW','source_ref',v_item->>'source_ref')));
   END LOOP;
   IF n=0 THEN v_findings:=jsonb_build_array(jsonb_build_object(
     'finding_code','SKILL_EXPLICIT_NONE','reason',v_reason,
     'continuation_allowed',true,'production_authorized',false)); END IF;
 END IF;
 RETURN jsonb_build_object('status','READY','skills',v_required||v_selected,
  'selection_status',CASE WHEN jsonb_array_length(v_candidates)>1 AND p_decision IS NULL
      THEN 'SKILL_SELECTION_PENDING_FINDING' ELSE 'SKILL_SELECTION_REQUESTED' END,
  'next_action','SUBMIT_SKILL_SELECTION','selected_skill_codes',coalesce(v_choices,'[]'::jsonb),
  'skill_candidates',v_candidates,'unavailable_skills',v_unavailable,
  'content_findings',v_findings,'required_skills',v_required,
  'profile_code',p_profile_code,'channel',p_channel,'continuation_allowed',true,
  'selection_mode','OPTIONAL_FAIL_OPEN','maximum_selected_skills',2);
END $function$;

CREATE OR REPLACE FUNCTION public.lf_profile_skill_invoke_selected_v1(p_execution_id text, p_channel text, p_skill_code text, p_input jsonb, p_semantic_decision jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE e record; v_plan jsonb; v_skill jsonb; v_out jsonb; v_receipt jsonb;
 v_app_contract jsonb; v_app_evidence jsonb; v_app_path text[];
 v_app_value text;
BEGIN
 SELECT target_code,status,operation_code,manifest INTO e FROM public.lf_operation_execution
 WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.status<>'IN_PROGRESS' OR e.operation_code<>'EJECUCION_PERFIL_LF' THEN
  RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_PARENT_RUN_NOT_ACTIVE'); END IF;
 IF e.manifest#>>'{router_profile_handoff,channel}' IS DISTINCT FROM p_channel THEN
  RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_CHANNEL_NOT_BOUND_TO_PARENT_RUN'); END IF;
 v_plan:=public.lf_profile_execution_plan_for_run_v1(p_execution_id,p_semantic_decision);
 -- Required deterministic skills are not vetoed by a pending OPTIONAL choice.
 -- The optional candidate is NOT automatically selected.
 IF v_plan->>'status'='SKILL_SELECTION_PENDING_FINDING'
    AND p_semantic_decision IS NULL
    AND jsonb_typeof(v_plan#>'{selection_receipt,required_skills}')='array'
    AND EXISTS (SELECT 1 FROM jsonb_array_elements(
       v_plan#>'{selection_receipt,required_skills}') x
       WHERE x->>'skill_code'=p_skill_code
         AND x->>'selection_mode'='DETERMINISTIC_POLICY') THEN
   v_plan:=v_plan||jsonb_build_object(
     'status','READY',
     'skills',v_plan#>'{selection_receipt,required_skills}',
     'selection_mode','SKILL_REQUIRED_POLICY_WITH_OPTIONAL_DEFERRED');
 END IF;
 IF v_plan->>'status'<>'READY' THEN
  RETURN jsonb_build_object('status','BLOCKED',
    'blocking_code',coalesce(v_plan->>'blocking_code', 'SKILL_SEMANTIC_DECISION_PENDING')); END IF;
 SELECT x INTO v_skill FROM jsonb_array_elements(v_plan->'skills') x
 WHERE x->>'skill_code'=p_skill_code;
 IF v_skill IS NULL THEN
  RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_NOT_SELECTED_BY_DB_POLICY'); END IF;
 -- Generic, policy-bound applicability; no skill/IG/profile name is encoded
 -- in the invoker or in the Step40/50 operation contract. A legacy NOT_REQUIRED
 -- receipt MUST NOT trigger a skill invocation.
 SELECT applicability_contract INTO v_app_contract
 FROM public.lf_skill_selector_policy_v1
 WHERE profile_code=e.target_code AND skill_code=p_skill_code
   AND required_operation=v_skill->>'required_operation'
   AND enabled AND p_channel=ANY(channels);
 IF v_app_contract IS NULL THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_APPLICABILITY_POLICY_NOT_FOUND');
 END IF;
 IF coalesce((v_app_contract->>'only_if_applicable')::boolean,false) THEN
   IF v_app_contract->>'evaluation'<>'EVIDENCE_PAYLOAD' OR
      coalesce(v_app_contract->>'evidence_step_id','')='' OR
      jsonb_typeof(v_app_contract->'evidence_json_path')<>'array' THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_APPLICABILITY_POLICY_INVALID');
   END IF;
   SELECT array_agg(path_element ORDER BY ord) INTO v_app_path
   FROM jsonb_array_elements_text(v_app_contract->'evidence_json_path')
       WITH ORDINALITY AS path(path_element,ord);
   IF v_app_path IS NULL OR cardinality(v_app_path)<1 THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_APPLICABILITY_PATH_INVALID');
   END IF;
   SELECT evidence_payload INTO v_app_evidence
   FROM public.lf_operation_execution_steps
   WHERE execution_id=p_execution_id
     AND step_id=v_app_contract->>'evidence_step_id'
     AND status='STEP_PASS_WITH_EVIDENCE';
   IF v_app_evidence IS NULL THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_APPLICABILITY_EVIDENCE_NOT_READY');
   END IF;
   v_app_value:=jsonb_extract_path_text(v_app_evidence,VARIADIC v_app_path);
   IF v_app_value IS DISTINCT FROM v_app_contract->>'positive_literal' THEN
     RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code',case when v_app_value='false'
             then 'SKILL_NOT_REQUIRED_BY_INPUT_VALIDATE'
             else 'SKILL_APPLICABILITY_NOT_ATTESTED' end);
   END IF;
 END IF;
 v_receipt:=jsonb_build_object('execution_id',p_execution_id,'skill_code',p_skill_code,
     'selection_mode',v_skill->>'selection_mode',
     'selection_evidence',v_skill->'selection_evidence','channel',p_channel);
 -- Source authority, input validation, dedupe, handler and child opener belong to official invoker.
 BEGIN
   v_out:=public.lf_skill_invoke_v1(p_skill_code,p_execution_id,p_input);
 EXCEPTION WHEN OTHERS THEN
   RETURN jsonb_build_object('status','SKILL_FAILED_AS_FINDING',
     'parent_execution_id',p_execution_id,'skill_code',p_skill_code,
     'blocking_code',SQLSTATE,'error_message',left(SQLERRM,500),
     'selection_receipt',v_receipt,'effect_authorized',false,
     'next_action','CONTINUE_PROFILE_READ_ONLY_WITH_SKILL_FINDINGS');
 END;
 IF v_out->>'status' IN ('BLOCKED','FAILED','SKILL_FAILED_AS_FINDING') THEN
   RETURN v_out||jsonb_build_object('status','SKILL_FAILED_AS_FINDING',
     'parent_execution_id',p_execution_id,'selection_receipt',v_receipt,
     'effect_authorized',false,
     'next_action','CONTINUE_PROFILE_READ_ONLY_WITH_SKILL_FINDINGS');
 END IF;
 IF v_out->>'status'='COMPLETED' AND nullif(v_out->>'skill_run_id','') IS NOT NULL THEN
   INSERT INTO public.lf_profile_skill_selection_receipt_v1(
     skill_run_id,parent_execution_id,skill_code,profile_code,channel,
     selection_mode,selection_evidence,selection_sha256)
   VALUES (v_out->>'skill_run_id',p_execution_id,p_skill_code,e.target_code,p_channel,
       v_skill->>'selection_mode',v_receipt,
       encode(extensions.digest(convert_to(v_receipt::text,'UTF8'),'sha256'),'hex'))
   ON CONFLICT(skill_run_id) DO NOTHING;
   IF NOT EXISTS(SELECT 1 FROM public.lf_profile_skill_selection_receipt_v1 s
                 WHERE s.skill_run_id=v_out->>'skill_run_id'
                   AND s.parent_execution_id=p_execution_id AND s.skill_code=p_skill_code
                   AND s.selection_evidence=v_receipt) THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_REPLAY_RECEIPT_MISMATCH');
   END IF;
 END IF;
 RETURN v_out||jsonb_build_object('parent_execution_id',p_execution_id,
     'selection_mode',v_skill->>'selection_mode','selection_receipt',v_receipt);
END;
$function$;
DO $$BEGIN
 IF md5(pg_get_functiondef('public.lf_lifecycle_action_target_state_v1(text,text)'::regprocedure)) IS DISTINCT FROM '45ef60c800813f288e5ea743d0ccf53e' THEN RAISE EXCEPTION 'SC10B_REAL_FN_DRIFT lf_lifecycle_action_target_state_v1';END IF;
 IF md5(pg_get_functiondef('public.lf_router_intent_handoff_v1(text,jsonb,text)'::regprocedure)) IS DISTINCT FROM '540bc1b60caf2e3f9d81461f99c509ef' THEN RAISE EXCEPTION 'SC10B_REAL_FN_DRIFT lf_router_intent_handoff_v1';END IF;
 IF md5(pg_get_functiondef('public.lf_router_resolve_core_v1(text,text,text,text,text)'::regprocedure)) IS DISTINCT FROM '9c97ade325b55e5853bb959e613c0d87' THEN RAISE EXCEPTION 'SC10B_REAL_FN_DRIFT lf_router_resolve_core_v1';END IF;
 IF md5(pg_get_functiondef('public.lf_router_block_decorate_v1(jsonb)'::regprocedure)) IS DISTINCT FROM 'e4068816102f236ec193a592fd299ab2' THEN RAISE EXCEPTION 'SC10B_REAL_FN_DRIFT lf_router_block_decorate_v1';END IF;
 IF md5(pg_get_functiondef('public.lf_router_resolve_v1(text,text,text,text,text)'::regprocedure)) IS DISTINCT FROM 'b7a3ecf6fb9d00d5f0474771d98f25a4' THEN RAISE EXCEPTION 'SC10B_REAL_FN_DRIFT lf_router_resolve_v1';END IF;
 IF md5(pg_get_functiondef('public.lf_router_intent_handoff_v2(text,jsonb,text,jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM 'e6c5df658f322e0c67ee7a2bb5972410' THEN RAISE EXCEPTION 'SC10B_REAL_FN_DRIFT lf_router_intent_handoff_v2';END IF;
 IF md5(pg_get_functiondef('public.lf_router_action_binding_snapshot_v1(text,text,text)'::regprocedure)) IS DISTINCT FROM 'ecf55cedb0881da46996d90822f52b8d' THEN RAISE EXCEPTION 'SC10B_REAL_FN_DRIFT lf_router_action_binding_snapshot_v1';END IF;
 IF md5(pg_get_functiondef('public.lf_router_lexical_candidates_v1(text)'::regprocedure)) IS DISTINCT FROM '4ecc407a403eb1721e4a0ab1705f484e' THEN RAISE EXCEPTION 'SC10B_REAL_FN_DRIFT lf_router_lexical_candidates_v1';END IF;
 IF md5(pg_get_functiondef('public.lf_router_semantic_resume_validate_v1(jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM '42e385535e5a8f32d31cc7447a62b860' THEN RAISE EXCEPTION 'SC10B_REAL_FN_DRIFT lf_router_semantic_resume_validate_v1';END IF;
 IF md5(pg_get_functiondef('public.lf_router_semantic_resume_route_v1(jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM '461b8f5e0e3f6fabcef5a4786bcf9ba8' THEN RAISE EXCEPTION 'SC10B_REAL_FN_DRIFT lf_router_semantic_resume_route_v1';END IF;
 IF md5(pg_get_functiondef('public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM '393e593fdbaf1cd37031ebd3ca429aaf' THEN RAISE EXCEPTION 'SC10B_REAL_FN_DRIFT lf_profile_skill_selection_prepare_context_v1';END IF;
 IF md5(pg_get_functiondef('public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM '5518b63ac3a1707ffeda5989a9f1d5c4' THEN RAISE EXCEPTION 'SC10B_REAL_FN_DRIFT lf_profile_skill_invoke_selected_v1';END IF;
END$$;

-- Observe the unmodified update route before the additive migration.
CREATE TEMP TABLE before_update_route AS SELECT public.lf_router_governed_caller_route_v1(
'{"method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","repository":"cristhianlujan/claude-persona-lf-patch","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","run_id":"1234567890","workflow_sha":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}','ACT-0045','skills/profile_creator/SKILL.md') result;
DO $$BEGIN IF (SELECT result#>>'{router_result,status}' FROM before_update_route) IS DISTINCT FROM 'READY_TO_EXECUTE' THEN RAISE EXCEPTION 'SC10B_BASELINE_UPDATE_ROUTE_NOT_READY %',(SELECT result FROM before_update_route);END IF;END$$;
\i :sc10b_migration_path
DO $$BEGIN
 IF (SELECT result FROM before_update_route) IS DISTINCT FROM public.lf_router_governed_caller_route_v1(
'{"method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","repository":"cristhianlujan/claude-persona-lf-patch","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","run_id":"1234567890","workflow_sha":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}','ACT-0045','skills/profile_creator/SKILL.md') THEN RAISE EXCEPTION 'SC10B_UPDATE_ROUTE_DRIFT';END IF;
 IF (SELECT metadata#>>'{pilot_acceptance,semantics}' FROM public.lf_test_suites WHERE suite_code='TS-SKILL-OP-CREATE-V1') IS DISTINCT FROM 'POSITIVE_ACCEPTANCE_REQUIRED' OR (SELECT count(*) FROM public.lf_test_suite_cases WHERE suite_code='TS-SKILL-OP-CREATE-V1')<>20 OR (SELECT status FROM public.lf_router_governed_callers WHERE caller_code='CALLER-GHA-NATIVE-SKILL-CREATE-V1') IS DISTINCT FROM 'DISABLED' THEN RAISE EXCEPTION 'SC10B_METADATA_OR_ACTIVATION_LEAK';END IF;
 RAISE NOTICE 'PASS SC10B_ACTUAL_UPDATE_ROUTE_REGRESSION_AND_POSITIVE_METADATA';
END$$;
-- Candidate activation exclusively within PG17; actual Router + actual invoker + real factory.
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
UPDATE public.lf_router_governed_callers SET status='ACTIVE' WHERE caller_code='CALLER-GHA-NATIVE-SKILL-CREATE-V1';
DO $$DECLARE b text;v jsonb;rp jsonb;inp jsonb;child text;BEGIN
 FOREACH b IN ARRAY ARRAY['LF','SALY'] LOOP
  inp:=public.fixture_sc10_input('SC10_TEST_'||b,'skills/sc10_test_'||lower(b));
  v:=public.lf_skill_invoke_v1('SKILL_CREATE_APPLY','SC10-PARENT-'||b,inp);
  child:=v->>'child_execution_id';
  IF v->>'status' IS DISTINCT FROM 'COMPLETED' OR child IS NULL OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=child AND operation_code='CREACION_SKILL_LF' AND created_by_execution_id='SC10-PARENT-'||b AND manifest->>'github_write_executed'='false' AND manifest->>'runtime_enabled'='false') OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id=child)<>1 THEN RAISE EXCEPTION 'SC10_CHILD_POSITIVE % %',b,v;END IF;
  rp:=public.lf_skill_invoke_v1('SKILL_CREATE_APPLY','SC10-PARENT-'||b,inp);
  IF rp->>'child_execution_id' IS DISTINCT FROM child OR rp->>'replay' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'SC10_REPLAY %',rp;END IF;
  RAISE NOTICE 'PASS SC10B_REAL_ROUTER_FACTORY_CHILD %',b;
 END LOOP;
 UPDATE qualification_boundary SET current_ok=false;
 v:=public.lf_skill_invoke_v1('SKILL_CREATE_APPLY','SC10-PARENT-LF',public.fixture_sc10_input('SC10_TEST_UNQUAL','skills/sc10_test_unqual'));
 IF v->>'blocking_code' IS DISTINCT FROM 'SKILL_CREATE_CHILD_ROUTER_REDERIVATION_DENIED' OR EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE target_code='SC10_TEST_UNQUAL') THEN RAISE EXCEPTION 'SC10_QUALIFICATION_BYPASS %',v;END IF;
 UPDATE qualification_boundary SET current_ok=true;
 v:=public.lf_skill_invoke_v1('SKILL_CREATE_APPLY','SC10-PARENT-LF',public.fixture_sc10_input('SC10_TEST_SALY','skills/sc10_test_duplicate'));
 IF v->>'blocking_code' IS DISTINCT FROM 'SKILL_CREATE_CHILD_TARGET_ALREADY_EXISTS_OR_RESERVED' THEN RAISE EXCEPTION 'SC10_DUPLICATE %',v;END IF;
 IF (SELECT version FROM public.lf_operation_registry WHERE operation_code='CREACION_SKILL_LF') IS DISTINCT FROM 'v0.8'
 OR (SELECT count(*) FROM public.lf_operation_steps WHERE operation_code='CREACION_SKILL_LF' AND active)<>39 OR (SELECT count(*) FROM public.lf_operation_step_contracts WHERE updated_by_execution_id='EXEC-SKILL-V08-REG-TRAIN-47605910428')<>9 THEN RAISE EXCEPTION 'SC10_FACTORY_DRIFT';END IF;
 RAISE NOTICE 'PASS SC10B_QUALIFICATION_DUPLICATE_FACTORY_GUARDS';
END$$;

-- Positive acceptance requires actual catalog/descriptor/consumer and canonical invocation receipt.
-- The handler and package readback below are disposable test data. Actual invoker and selector
-- produce the invocation/selection receipts; no fabricated production receipts.
CREATE FUNCTION public.fixture_sc10b_readonly(p jsonb) RETURNS jsonb LANGUAGE sql AS $$SELECT jsonb_build_object('status','READY','fixture_result','exact text matches')$$;
CREATE FUNCTION public.lf_profile_execution_plan_for_run_v1(p_id text,p_decision jsonb) RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.lf_profile_skill_selection_prepare_context_v1(target_code,manifest#>>'{router_profile_handoff,channel}',p_decision,jsonb_build_object('profile_code',target_code,'channel',manifest#>>'{router_profile_handoff,channel}','step','40','request_text',manifest#>>'{router_profile_handoff,literal_request}','input',jsonb_build_object('execution_id',execution_id))) FROM public.lf_operation_execution WHERE execution_id=p_id
$$;
CREATE TEMP TABLE acceptance_child AS SELECT execution_id FROM public.lf_operation_execution WHERE operation_code='CREACION_SKILL_LF' AND target_code='SC10_TEST_SALY' AND status='IN_PROGRESS';
DO $$DECLARE k text:=(SELECT execution_id FROM acceptance_child);v jsonb;BEGIN
 v:=public.lf_skill_creation_integral_acceptance_v1(k);
 IF v->>'valid' IS DISTINCT FROM 'false' OR v->>'code' IS DISTINCT FROM 'A10_PUBLISHED_READBACK_REQUIRED' THEN RAISE EXCEPTION 'SC10B_DOCUMENTARY_ONLY %',v;END IF;
 BEGIN UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id=k; RAISE EXCEPTION 'SC10B_DIRECT_CLOSE_UNEXPECTED'; EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT LIKE 'SKILL_INTEGRAL_EXECUTION_CLOSE_BLOCKED:%' THEN RAISE;END IF; END;
 RAISE NOTICE 'PASS SC10B_A10_DOCUMENTARY_ONLY_AND_DIRECT_CLOSE_BLOCKED';
END$$;
-- Use the actual clean judge bindings and assertion sets for the minimal ledger preimage.
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
SELECT (SELECT execution_id FROM acceptance_child),b.step_order,b.step_id,b.clean_result_value,'fixture:readback/classification',
  (SELECT jsonb_object_agg(k,to_jsonb('fixture'::text)) FROM jsonb_array_elements_text(b.required_evidence_keys) k)
  ||jsonb_build_object('assertions_checked',CASE WHEN jsonb_typeof(j.pass_if)='array' THEN j.pass_if WHEN jsonb_typeof(j.pass_if->'pass_if')='array' THEN j.pass_if->'pass_if' ELSE (SELECT coalesce(jsonb_agg(key),'[]'::jsonb) FROM jsonb_each(j.pass_if) WHERE value='true'::jsonb) END,'hard_fails_checked','[]'::jsonb,'blocking_findings','[]'::jsonb,'return_to_worker_reasons','[]'::jsonb,'blocking_codes','[]'::jsonb)
  ||CASE WHEN b.step_id='github_readback' THEN jsonb_build_object('readback_files',jsonb_build_array(jsonb_build_object('path','skills/sc10_test_saly/SKILL.md','file_sha',repeat('e',40))),'sha_match_status','PASS','files_count',1)
    ELSE jsonb_build_object('authorized_businesses','["SALY"]'::jsonb) END,'Synthetic test ledger evidence; not live package',(SELECT execution_id FROM acceptance_child)
FROM public.lf_operation_step_judge_bindings b JOIN public.lf_operation_judges j ON j.operation_code=b.operation_code AND j.judge_code=b.judge_code AND j.status='ACTIVE_ENFORCEMENT'
WHERE b.operation_code='CREACION_SKILL_LF' AND b.step_id IN ('github_readback','classification');
INSERT INTO public.lf_skill_catalog_v1(skill_code,status,effect,required_operation,handler_fn,input_required) VALUES('SC10_TEST_SALY','READY','READ_ONLY','EJECUCION_PERFIL_LF','fixture_sc10b_readonly',ARRAY['execution_id']);
INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor_status,descriptor,source_revision,source_ref,synced_at)
VALUES('SC10_TEST_SALY','CURRENT','{"schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1"}','gitblob:'||repeat('e',40),'github://cristhianlujan/claude-persona-lf-patch/skills/sc10_test_saly/SKILL.md',now());
INSERT INTO public.lf_profile_selection_registry_v1 VALUES('SC10_UI_FIXTURE','CURRENT');
INSERT INTO public.lf_profile_selector_policy_v1 VALUES('SC10_UI_FIXTURE',ARRAY['PRODUCTO']);
DO $$DECLARE v jsonb;BEGIN v:=public.lf_skill_creation_integral_acceptance_v1((SELECT execution_id FROM acceptance_child));IF v->>'code' IS DISTINCT FROM 'A05_ENABLED_AUTHORIZED_CONSUMER_REQUIRED' THEN RAISE EXCEPTION 'SC10B_A05 %',v;END IF;RAISE NOTICE 'PASS SC10B_A05_NO_CONSUMER_BLOCKED';END$$;
INSERT INTO public.lf_skill_selector_policy_v1(profile_code,skill_code,required_operation,channels,allowed_effects,selection_mode,enabled,applicability_contract,owner_decision_required)
VALUES('SC10_UI_FIXTURE','SC10_TEST_SALY','EJECUCION_PERFIL_LF',ARRAY['PRODUCTO'],ARRAY['READ_ONLY'],'SEMANTIC_OPTIONAL',true,'{"selection_business":"SALY"}',false);
DO $$DECLARE v jsonb;BEGIN v:=public.lf_skill_creation_integral_acceptance_v1((SELECT execution_id FROM acceptance_child));IF v->>'code' IS DISTINCT FROM 'A08_REAL_REVISION_BOUND_INVOCATION_REQUIRED' THEN RAISE EXCEPTION 'SC10B_A08 %',v;END IF;RAISE NOTICE 'PASS SC10B_A08_NO_INVOCATION_BLOCKED';END$$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,request_sha256,manifest)
VALUES('SC10B-UI-PARENT','EJECUCION_PERFIL_LF','PERFIL','SC10_UI_FIXTURE',repeat('a',64),'{"router_profile_handoff":{"channel":"PRODUCTO","business":"SALY","literal_request":"fixture visible text test"}}');
DO $$DECLARE v jsonb;BEGIN
 v:=public.lf_profile_skill_invoke_selected_v1('SC10B-UI-PARENT','PRODUCTO','SC10_TEST_SALY','{"execution_id":"SC10B-UI-PARENT"}',NULL);
 IF v->>'status' IS DISTINCT FROM 'COMPLETED' OR NOT EXISTS(SELECT 1 FROM public.lf_profile_skill_selection_receipt_v1 WHERE skill_run_id=v->>'skill_run_id') THEN RAISE EXCEPTION 'SC10B_REAL_INVOCATION %',v;END IF;
 v:=public.lf_skill_creation_integral_acceptance_v1((SELECT execution_id FROM acceptance_child));
 IF v->>'valid' IS DISTINCT FROM 'true' OR v->>'A05' IS DISTINCT FROM 'PASS' OR v->>'A08' IS DISTINCT FROM 'PASS' OR v->>'A10' IS DISTINCT FROM 'PASS' THEN RAISE EXCEPTION 'SC10B_POSITIVE_ACCEPTANCE %',v;END IF;
 RAISE NOTICE 'PASS SC10B_A05_A08_A10_ACTUAL_LEDGER_POSITIVE';
END$$;
-- Revoking association after success must fail current readback, not preserve a stale PASS.
UPDATE public.lf_skill_selector_policy_v1 SET enabled=false WHERE skill_code='SC10_TEST_SALY';
DO $$BEGIN IF public.lf_skill_creation_integral_acceptance_v1((SELECT execution_id FROM acceptance_child))->>'valid' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'SC10B_STALE_ASSOCIATION';END IF;RAISE NOTICE 'PASS SC10B_STALE_ASSOCIATION_BLOCKED';END$$;
ROLLBACK;
SELECT to_regclass('public.lf_operation_registry') IS NULL AND to_regprocedure('public.lf_skill_creation_integral_acceptance_v1(text)') IS NULL AS rollback_verified \gset
\if :rollback_verified
 \echo 'SC10B_PG17_ROLLBACK_PASS'
\else
 SELECT 1/0;
\endif
