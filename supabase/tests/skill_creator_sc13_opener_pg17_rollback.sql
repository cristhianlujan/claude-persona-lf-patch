\set ON_ERROR_STOP on
-- Included in the pinned SC10-B PG17 rollback harness, before provenance
-- trigger installation for baseline rows and after its full regression.
\if :sc13_preimage
-- Frozen live readback 2026-12-06: registry already seeded by SC10-B.
-- Reconcile its projected fields to the exact current row before triggers install.
-- Load real canonical step rows, contracts and judge; no status rewriting.
WITH r AS (SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_registry,$sc13_registry$[{"notes":"Uso read-only de un perfil existente. Resolver primero exactamente un activo PERFIL; no crea, no modifica GitHub, no habilita runtime y no cambia estado del activo. | 2026-09-20 context wiring: mandatory server-derived context_admission before execute_profile; compact JIT-only receipt, current resolver readback, and exact receipt digest binding enforced. | 2026-09-21 research baseline wiring: canonical profile asset decides applicability; durable baseline_freeze step precedes execute_profile; exact snapshot/digest is rebound at server trust validation; legacy profiles default NOT_REQUIRED.","status":"PRODUCCION_CONTROLADA_READ_ONLY","version":"v0.1","created_at":"2026-08-27T06:11:02.712359+00:00","updated_at":"2026-09-21T05:50:56.836627+00:00","source_repo":"Supabase/LF_OPERATION_GOVERNANCE","source_model":"SUPABASE_STRUCTURED_OPERATION","source_paths":["public.v_lf_fuente_operativa","public.lf_operation_registry","public.lf_operation_contracts","public.lf_operation_step_contracts"],"operation_code":"EJECUCION_PERFIL_LF","operation_type":"PROFILE_EXECUTION","operation_domain":"PROFILE_EXECUTION","operation_family":"PROFILE_OPERATIONS","lifecycle_state_code":"OP_OPERATIONAL","applies_to_asset_type":"PERFIL","created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":"EXEC-RUNTIME-PROFILE-BASELINE-FREEZE-APPLY-20260921-010"}]$sc13_registry$::jsonb))
UPDATE public.lf_operation_registry p SET notes=r.notes,version=r.version,status=r.status,lifecycle_state_code=r.lifecycle_state_code,operation_type=r.operation_type,applies_to_asset_type=r.applies_to_asset_type,source_paths=r.source_paths,updated_at=r.updated_at,created_by_execution_id=r.created_by_execution_id,updated_by_execution_id=r.updated_by_execution_id FROM r WHERE p.operation_code=r.operation_code;
INSERT INTO public.lf_operation_step_contracts SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_step_contracts,$sc13_contracts$[{"notes":"Supabase-only operational contract. No Drive dereference.","status":"ACTIVE_ENFORCEMENT","purpose":"Crear execution_id antes de ejecutar el perfil.","step_id":"init_execution","created_at":"2026-08-27T06:12:01.171299+00:00","step_order":0,"updated_at":"2026-09-21T05:50:56.836627+00:00","next_if_pass":"router","resolver_ref":"public.lf_profile_execution_begin_v1","blocking_code":"BLOCKED_EJECUCION_PERFIL_LF_INIT_EXECUTION_NOT_CLEAN","contract_code":"CONTRACT-EJECUCION-PERFIL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"EJECUCION_PERFIL_LF","output_payload":["execution_id_created"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["execution_id_created"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":0,"mini_judge_code":"JUDGE-EJECUCION-PERFIL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["execution_id_created"],"created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":"EXEC-RUNTIME-PROFILE-BASELINE-FREEZE-APPLY-20260921-010"},{"notes":"Supabase-only operational contract. No Drive dereference.","status":"ACTIVE_ENFORCEMENT","purpose":"Resolver ACT-0001 y clasificar uso de perfil.","step_id":"router","created_at":"2026-08-27T06:12:01.171299+00:00","step_order":10,"updated_at":"2026-09-21T05:50:56.836627+00:00","next_if_pass":"profile_resolve","resolver_ref":"public.lf_router_resolve_v1","blocking_code":"BLOCKED_EJECUCION_PERFIL_LF_ROUTER_NOT_CLEAN","contract_code":"CONTRACT-EJECUCION-PERFIL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"EJECUCION_PERFIL_LF","output_payload":["router_read","action"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["router_read","action"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":10,"mini_judge_code":"JUDGE-EJECUCION-PERFIL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["router_read","action"],"created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":"EXEC-RUNTIME-PROFILE-BASELINE-FREEZE-APPLY-20260921-010"},{"notes":"Supabase-only operational contract. No Drive dereference.","status":"ACTIVE_ENFORCEMENT","purpose":"Resolver exactamente un PERFIL.","step_id":"profile_resolve","created_at":"2026-08-27T06:12:01.171299+00:00","step_order":20,"updated_at":"2026-09-21T05:50:56.836627+00:00","next_if_pass":"profile_source_read","resolver_ref":"CANONICAL_PROFILE_ASSET_RESOLUTION","blocking_code":"BLOCKED_EJECUCION_PERFIL_LF_PROFILE_RESOLVE_NOT_CLEAN","contract_code":"CONTRACT-EJECUCION-PERFIL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"EJECUCION_PERFIL_LF","output_payload":["exact_profile_resolved","codigo_activo","profile_slug"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["exact_profile_resolved","codigo_activo","profile_slug"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":20,"mini_judge_code":"JUDGE-EJECUCION-PERFIL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["exact_profile_resolved","codigo_activo","profile_slug"],"created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":"EXEC-RUNTIME-PROFILE-BASELINE-FREEZE-APPLY-20260921-010"},{"notes":"Supabase-only operational contract. No Drive dereference.","status":"ACTIVE_ENFORCEMENT","purpose":"Leer entrypoint/contratos sin write.","step_id":"profile_source_read","created_at":"2026-08-27T06:12:01.171299+00:00","step_order":30,"updated_at":"2026-09-21T05:50:56.836627+00:00","next_if_pass":"input_validate","resolver_ref":"EXACT_PROFILE_SOURCE_READBACK","blocking_code":"BLOCKED_EJECUCION_PERFIL_LF_PROFILE_SOURCE_READ_NOT_CLEAN","contract_code":"CONTRACT-EJECUCION-PERFIL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"EJECUCION_PERFIL_LF","output_payload":["profile_source_ref","source_revision"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["profile_source_ref","source_revision"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":30,"mini_judge_code":"JUDGE-EJECUCION-PERFIL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["profile_source_ref","source_revision"],"created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":"EXEC-RUNTIME-PROFILE-BASELINE-FREEZE-APPLY-20260921-010"},{"notes":"Supabase-only operational contract. Materializes producer-independent scope authority packet before profile execution; no Drive dereference. | CONTEXT_PACK/INPUT_GOVERNANCE pending or blocked is handled by the profile execution worker; the same Router decision is not re-entered.","status":"ACTIVE_ENFORCEMENT","purpose":"Validar scope y trigger.","step_id":"input_validate","created_at":"2026-08-27T06:12:01.171299+00:00","step_order":40,"updated_at":"2026-11-14T15:58:54.569501+00:00","next_if_pass":"context_admission","resolver_ref":"public.lf_profile_execution_input_validate_v1","blocking_code":"BLOCKED_EJECUCION_PERFIL_LF_INPUT_VALIDATE_NOT_CLEAN","contract_code":"CONTRACT-EJECUCION-PERFIL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"EJECUCION_PERFIL_LF","output_payload":["input_scope","activation_trigger_match","scope_authority_packet","scope_authority_packet_sha256"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["input_scope","activation_trigger_match","scope_authority_packet","scope_authority_packet_sha256"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":40,"mini_judge_code":"JUDGE-EJECUCION-PERFIL-LF-v0.1","next_if_blocked":"RETURN_TO_WORKER","required_evidence_keys":["input_scope","activation_trigger_match","scope_authority_packet","scope_authority_packet_sha256"],"created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":"EXEC-RUNTIME-SEMANTIC-JUDGE-WIRING-20260922-001"},{"notes":"Mandatory server-derived bounded context gate. Full policies, EKB entries and READMEs remain out of model transport by default.","status":"ACTIVE_ENFORCEMENT","purpose":"Compilar y verificar el contexto mínimo necesario antes de despachar el modelo.","step_id":"context_admission","created_at":"2026-09-20T10:26:39.527635+00:00","step_order":45,"updated_at":"2026-10-24T18:35:22.788945+00:00","next_if_pass":"research_baseline_freeze","resolver_ref":"public.lf_profile_execution_context_admission_v1 + public.lf_profile_execution_channel_context_v1","blocking_code":"BLOCKED_EJECUCION_PERFIL_LF_CONTEXT_ADMISSION_NOT_CLEAN","contract_code":"CONTRACT-EJECUCION-PERFIL-LF-v0.1","execution_sql":"public.lf_profile_execution_context_admission_v1(text)","fail_condition":{"server_validation_failed":true},"input_required":[],"operation_code":"EJECUCION_PERFIL_LF","output_payload":["context_receipt_ref","context_receipt_digest","context_budget_status","context_event_id","context_budget_event_id","delivery","lazy_refs","profile_source_mode","jit_resolver_ref","server_validated"],"pass_condition":{"delivery":"COMPACT_JIT_ONLY","server_validated":true,"context_budget_status":["GREEN","YELLOW"]},"block_condition":{"context_budget_red":true,"full_prefetch_forbidden":true,"missing_context_receipt":true,"context_readback_mismatch":true},"execution_order":45,"mini_judge_code":"MINI_JUDGE_EJECUCION_PERFIL_CONTEXT_ADMISSION_V1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["context_receipt_ref","context_receipt_digest","context_budget_status","context_event_id","context_budget_event_id","delivery","lazy_refs","profile_source_mode","jit_resolver_ref","server_validated"],"created_by_execution_id":"EXEC-RUNTIME-CONTEXT-ADMISSION-WIRING-20260920-003","updated_by_execution_id":"EXEC-RUNTIME-PROFILE-BASELINE-FREEZE-APPLY-20260921-010"},{"notes":"Deterministic-first handshake. NOT_REQUIRED closes server-side with null envelope. PRE_RESEARCH_ALWAYS returns BASELINE_REQUIRED without recording, then the same profile model generates the compact envelope and retries this exact step.","status":"ACTIVE_ENFORCEMENT","purpose":"Freeze a compact server-bound pre-research solution baseline when the canonical profile asset requires it; otherwise close as server-side N/A.","step_id":"research_baseline_freeze","created_at":"2026-09-21T05:50:56.836627+00:00","step_order":47,"updated_at":"2026-09-21T05:50:56.836627+00:00","next_if_pass":"execute_profile","resolver_ref":"public.lf_profile_execution_research_baseline_v1","blocking_code":"BLOCKED_EJECUCION_PERFIL_LF_RESEARCH_BASELINE_NOT_CLEAN","contract_code":"CONTRACT-EJECUCION-PERFIL-LF-v0.1","execution_sql":"public.lf_profile_execution_research_baseline_v1(text,jsonb,text)","fail_condition":{"server_validation_failed":true},"input_required":[],"operation_code":"EJECUCION_PERFIL_LF","output_payload":["research_baseline_binding","baseline_receipt_ref","server_validated"],"pass_condition":{"server_validated":true,"applicability_source":"PROFILE_ASSET_METADATA","clean_step_immutable":true},"block_condition":{"binding_mismatch":true,"missing_or_mutated_baseline":true,"external_pre_freeze_evidence":true},"execution_order":47,"mini_judge_code":"MINI_JUDGE_EJECUCION_PERFIL_RESEARCH_BASELINE_V1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["research_baseline_binding","baseline_receipt_ref","server_validated"],"created_by_execution_id":"EXEC-RUNTIME-PROFILE-BASELINE-FREEZE-APPLY-20260921-010","updated_by_execution_id":"EXEC-RUNTIME-PROFILE-BASELINE-FREEZE-APPLY-20260921-010"},{"notes":"Supabase-only operational contract. No Drive dereference.","status":"ACTIVE_ENFORCEMENT","purpose":"Ejecutar el perfil read-only.","step_id":"execute_profile","created_at":"2026-08-27T06:12:01.171299+00:00","step_order":50,"updated_at":"2026-09-21T05:50:56.836627+00:00","next_if_pass":"output_validate","resolver_ref":"public.lf_record_profile_execution_step_v1 + SELECTED_PROFILE_MODEL_RUNTIME","blocking_code":"BLOCKED_EJECUCION_PERFIL_LF_EXECUTE_PROFILE_NOT_CLEAN","contract_code":"CONTRACT-EJECUCION-PERFIL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"EJECUCION_PERFIL_LF","output_payload":["context_receipt_digest","context_receipt_ref","context_transport","profile_output","research_baseline_digest","research_baseline_ref","source_refs"],"pass_condition":{"context_delivery":"COMPACT_JIT_ONLY","must_not_be_generic":true,"required_evidence_keys":["profile_output","source_refs"],"full_prefetch_forbidden":true,"must_match_step_purpose":true,"research_baseline_exact_binding":true,"context_admission_predecessor_clean":true,"research_baseline_predecessor_clean":true,"research_baseline_output_immutable_when_required":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":50,"mini_judge_code":"JUDGE-EJECUCION-PERFIL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["context_receipt_digest","context_receipt_ref","context_transport","profile_output","research_baseline_digest","research_baseline_ref","source_refs"],"created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":"EXEC-RUNTIME-PROFILE-BASELINE-FREEZE-APPLY-20260921-010"},{"notes":"Supabase-only operational contract. No Drive dereference.","status":"ACTIVE_ENFORCEMENT","purpose":"Validar output contract.","step_id":"output_validate","created_at":"2026-08-27T06:12:01.171299+00:00","step_order":60,"updated_at":"2026-09-21T05:50:56.836627+00:00","next_if_pass":"semantic_judge","resolver_ref":"BOUND_PROFILE_OUTPUT_VALIDATOR","blocking_code":"BLOCKED_EJECUCION_PERFIL_LF_OUTPUT_VALIDATE_NOT_CLEAN","contract_code":"CONTRACT-EJECUCION-PERFIL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"EJECUCION_PERFIL_LF","output_payload":["output_contract_result","deterministic_validation"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["output_contract_result","deterministic_validation"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":60,"mini_judge_code":"JUDGE-EJECUCION-PERFIL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["output_contract_result","deterministic_validation"],"created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":"EXEC-RUNTIME-PROFILE-BASELINE-FREEZE-APPLY-20260921-010"},{"notes":"Supabase-only operational contract. No Drive dereference.","status":"ACTIVE_ENFORCEMENT","purpose":"Validar soporte semántico.","step_id":"semantic_judge","created_at":"2026-08-27T06:12:01.171299+00:00","step_order":70,"updated_at":"2026-09-21T05:50:56.836627+00:00","next_if_pass":"report_output","resolver_ref":"BOUND_SEMANTIC_JUDGE","blocking_code":"BLOCKED_EJECUCION_PERFIL_LF_SEMANTIC_JUDGE_NOT_CLEAN","contract_code":"CONTRACT-EJECUCION-PERFIL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"EJECUCION_PERFIL_LF","output_payload":["semantic_judge_result","unsupported_claims"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["semantic_judge_result","unsupported_claims"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":70,"mini_judge_code":"JUDGE-EJECUCION-PERFIL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["semantic_judge_result","unsupported_claims"],"created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":"EXEC-RUNTIME-PROFILE-BASELINE-FREEZE-APPLY-20260921-010"},{"notes":"Supabase-only operational contract. No Drive dereference.","status":"ACTIVE_ENFORCEMENT","purpose":"Entregar resultado trazable.","step_id":"report_output","created_at":"2026-08-27T06:12:01.171299+00:00","step_order":80,"updated_at":"2026-09-21T05:50:56.836627+00:00","next_if_pass":null,"resolver_ref":"DETERMINISTIC_REPORT_OUTPUT","blocking_code":"BLOCKED_EJECUCION_PERFIL_LF_REPORT_OUTPUT_NOT_CLEAN","contract_code":"CONTRACT-EJECUCION-PERFIL-LF-v0.1","execution_sql":null,"fail_condition":null,"input_required":[],"operation_code":"EJECUCION_PERFIL_LF","output_payload":["result","profile_code","execution_id","no_write_performed"],"pass_condition":{"must_not_be_generic":true,"required_evidence_keys":["result","profile_code","execution_id","no_write_performed"],"must_match_step_purpose":true},"block_condition":{"generic_payload":true,"wrong_action_or_target":true,"missing_required_evidence":true},"execution_order":80,"mini_judge_code":"JUDGE-EJECUCION-PERFIL-LF-v0.1","next_if_blocked":"RETURN_TO_ROUTER","required_evidence_keys":["result","profile_code","execution_id","no_write_performed"],"created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":"EXEC-RUNTIME-PROFILE-BASELINE-FREEZE-APPLY-20260921-010"}]$sc13_contracts$::jsonb);
INSERT INTO public.lf_operation_steps SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_steps,$sc13_steps$[{"active":true,"step_id":"init_execution","required":true,"created_at":"2026-08-27T06:12:01.171299+00:00","source_sha":null,"step_order":0,"updated_at":"2026-08-27T06:12:01.171299+00:00","source_path":"public.lf_operation_step_contracts/EJECUCION_PERFIL_LF/init_execution","operation_code":"EJECUCION_PERFIL_LF","execution_order":0,"evidence_required":"execution_id_created","created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":null},{"active":true,"step_id":"router","required":true,"created_at":"2026-08-27T06:12:01.171299+00:00","source_sha":null,"step_order":10,"updated_at":"2026-08-27T06:12:01.171299+00:00","source_path":"public.lf_operation_step_contracts/EJECUCION_PERFIL_LF/router","operation_code":"EJECUCION_PERFIL_LF","execution_order":10,"evidence_required":"router_read; action=PROFILE_EXECUTION","created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":null},{"active":true,"step_id":"profile_resolve","required":true,"created_at":"2026-08-27T06:12:01.171299+00:00","source_sha":null,"step_order":20,"updated_at":"2026-08-27T06:12:01.171299+00:00","source_path":"public.lf_operation_step_contracts/EJECUCION_PERFIL_LF/profile_resolve","operation_code":"EJECUCION_PERFIL_LF","execution_order":20,"evidence_required":"exact_profile_resolved; codigo_activo; profile_slug","created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":null},{"active":true,"step_id":"profile_source_read","required":true,"created_at":"2026-08-27T06:12:01.171299+00:00","source_sha":null,"step_order":30,"updated_at":"2026-08-27T06:12:01.171299+00:00","source_path":"public.lf_operation_step_contracts/EJECUCION_PERFIL_LF/profile_source_read","operation_code":"EJECUCION_PERFIL_LF","execution_order":30,"evidence_required":"profile_source_ref; source_revision","created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":null},{"active":true,"step_id":"input_validate","required":true,"created_at":"2026-08-27T06:12:01.171299+00:00","source_sha":null,"step_order":40,"updated_at":"2026-08-27T06:12:01.171299+00:00","source_path":"public.lf_operation_step_contracts/EJECUCION_PERFIL_LF/input_validate","operation_code":"EJECUCION_PERFIL_LF","execution_order":40,"evidence_required":"input_scope; activation_trigger_match","created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":null},{"active":true,"step_id":"context_admission","required":true,"created_at":"2026-09-20T10:26:39.527635+00:00","source_sha":null,"step_order":45,"updated_at":"2026-09-20T10:26:39.527635+00:00","source_path":"public.lf_operation_step_contracts/EJECUCION_PERFIL_LF/context_admission","operation_code":"EJECUCION_PERFIL_LF","execution_order":45,"evidence_required":"context_receipt_ref; context_receipt_digest; context_budget_status; context_event_id; context_budget_event_id; delivery; lazy_refs; profile_source_mode; jit_resolver_ref; server_validated","created_by_execution_id":"EXEC-RUNTIME-CONTEXT-ADMISSION-WIRING-20260920-003","updated_by_execution_id":"EXEC-RUNTIME-CONTEXT-ADMISSION-WIRING-20260920-003"},{"active":true,"step_id":"research_baseline_freeze","required":true,"created_at":"2026-09-21T05:50:56.836627+00:00","source_sha":"4d2de745272a3d5b746deab20de182dc560798d031388aa7d7086de411537f35","step_order":47,"updated_at":"2026-09-21T05:50:56.836627+00:00","source_path":"sandbox/lf_contract_gate_test/profile_execution_runtime/profile_research_baseline_freeze_contract_v1.json","operation_code":"EJECUCION_PERFIL_LF","execution_order":47,"evidence_required":"research_baseline_binding; baseline_receipt_ref; server_validated","created_by_execution_id":"EXEC-RUNTIME-PROFILE-BASELINE-FREEZE-APPLY-20260921-010","updated_by_execution_id":"EXEC-RUNTIME-PROFILE-BASELINE-FREEZE-APPLY-20260921-010"},{"active":true,"step_id":"execute_profile","required":true,"created_at":"2026-08-27T06:12:01.171299+00:00","source_sha":null,"step_order":50,"updated_at":"2026-09-21T05:50:56.836627+00:00","source_path":"public.lf_operation_step_contracts/EJECUCION_PERFIL_LF/execute_profile","operation_code":"EJECUCION_PERFIL_LF","execution_order":50,"evidence_required":"profile_output; source_refs; context_receipt_ref; context_receipt_digest; context_transport; research_baseline_ref; research_baseline_digest","created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":"EXEC-RUNTIME-PROFILE-BASELINE-FREEZE-APPLY-20260921-010"},{"active":true,"step_id":"output_validate","required":true,"created_at":"2026-08-27T06:12:01.171299+00:00","source_sha":null,"step_order":60,"updated_at":"2026-08-27T06:12:01.171299+00:00","source_path":"public.lf_operation_step_contracts/EJECUCION_PERFIL_LF/output_validate","operation_code":"EJECUCION_PERFIL_LF","execution_order":60,"evidence_required":"output_contract_result; deterministic_validation","created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":null},{"active":true,"step_id":"semantic_judge","required":true,"created_at":"2026-08-27T06:12:01.171299+00:00","source_sha":null,"step_order":70,"updated_at":"2026-08-27T06:12:01.171299+00:00","source_path":"public.lf_operation_step_contracts/EJECUCION_PERFIL_LF/semantic_judge","operation_code":"EJECUCION_PERFIL_LF","execution_order":70,"evidence_required":"semantic_judge_result; unsupported_claims","created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":null},{"active":true,"step_id":"report_output","required":true,"created_at":"2026-08-27T06:12:01.171299+00:00","source_sha":null,"step_order":80,"updated_at":"2026-08-27T06:12:01.171299+00:00","source_path":"public.lf_operation_step_contracts/EJECUCION_PERFIL_LF/report_output","operation_code":"EJECUCION_PERFIL_LF","execution_order":80,"evidence_required":"result; profile_code; execution_id; no_write_performed","created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":null}]$sc13_steps$::jsonb);
INSERT INTO public.lf_operation_judges SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_judges,$sc13_judges$[{"status":"ACTIVE_ENFORCEMENT","fail_if":[],"pass_if":[],"judge_sha":null,"created_at":"2026-08-27T06:11:02.712359+00:00","judge_code":"JUDGE-EJECUCION-PERFIL-LF-v0.1","judge_path":"public.lf_operation_judges/EJECUCION_PERFIL_LF/JUDGE-EJECUCION-PERFIL-LF-v0.1","updated_at":"2026-08-27T06:14:36.922403+00:00","result_values":["STEP_PASS_WITH_EVIDENCE","BLOCKED_STEP_NOT_CLEAN","RETURN_TO_ROUTER"],"operation_code":"EJECUCION_PERFIL_LF","created_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827","updated_by_execution_id":"USER_AUTH_PROFILE_ROUTING_20260827"}]$sc13_judges$::jsonb);
DO $sc13_seed$ BEGIN
 IF (SELECT count(*) FROM public.lf_operation_registry WHERE operation_code='EJECUCION_PERFIL_LF')<>1
 OR (SELECT count(*) FROM public.lf_operation_steps WHERE operation_code='EJECUCION_PERFIL_LF' AND active)<>11
 OR (SELECT count(*) FROM public.lf_operation_step_contracts WHERE operation_code='EJECUCION_PERFIL_LF' AND status='ACTIVE_ENFORCEMENT')<>11
 OR (SELECT count(*) FROM public.lf_operation_judges WHERE operation_code='EJECUCION_PERFIL_LF' AND judge_code='JUDGE-EJECUCION-PERFIL-LF-v0.1' AND status='ACTIVE_ENFORCEMENT')<>1
 THEN RAISE EXCEPTION 'SC13_PROFILE_CANONICAL_PREIMAGE_INCOMPLETE'; END IF;
 RAISE NOTICE 'PASS SC13_PROFILE_CANONICAL_PREIMAGE_11_11';
END $sc13_seed$;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_type,target_code,target_repo,target_path,manifest)
SELECT e,'ACTUALIZACION_DB_LF','IN_PROGRESS','MIGRATION',c,'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||c||'.sql',
jsonb_build_object('producer','lf-migration-merge-train','pr',0,'train_run_id','13','router_authority_receipt',jsonb_build_object('schema_version','LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1','producer_ref','public.lf_router_operation_catalog_match_v1','router','ACT-0001','operation_code','ACTUALIZACION_DB_LF','action_code','UPDATE','execution_id',e,'target_repo','cristhianlujan/claude-persona-lf-patch','target_code',c,'target_type','MIGRATION','target_path','supabase/migrations/'||c||'.sql','route_eligibility_only',true,'fingerprint_sha256',repeat('a',64)))
FROM (SELECT :'sc13_migration_code' c,concat('EXEC-DB-TRAIN-PR0-',left(:'sc13_migration_code',14),'-R13') e) f;
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_id,step_order,judge_code,status,required_evidence_keys,clean_result_value,blocked_result_value,return_result_value,created_by_execution_id,updated_by_execution_id)
VALUES ('EJECUCION_PERFIL_LF','init_execution',0,'JUDGE-EJECUCION-PERFIL-LF-v0.1','ACTIVE_ENFORCEMENT','["execution_id_created"]','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER','USER_AUTH_PROFILE_ROUTING_20260827','USER_AUTH_PROFILE_ROUTING_20260827');
\else
-- Upstream Gate2 validation, native admission and router-step recording are explicit
-- test boundaries. No claim of live Gate2 admission. The actual pinned BEGIN
-- functions, canonical reserve, invoker, Router create lane and opener are executed.
INSERT INTO public.lf_activos(codigo_activo,tipo_activo,metadata,estado_operativo,estado_documental,runtime_estado)
SELECT 'PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','PERFIL','{"research_baseline_mode":"NOT_REQUIRED"}','READ_ONLY','CANDIDATO','CANDIDATE_READ_ONLY'
WHERE NOT EXISTS(SELECT 1 FROM public.lf_activos WHERE codigo_activo='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF');
CREATE FUNCTION public.lf_router_profile_execution_handoff_validate_v1(p_handoff jsonb,p_literal_request text,p_profile_code text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('valid',true,'governed_repair_write_allowed',false,'promotion_allowed',false)
 WHERE p_profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND p_handoff->>'channel'='PROGRAMACION'
 AND p_handoff->>'business' IN ('LF','SALY') AND p_handoff#>>'{router_authorization_receipt,profile_execution_allowed}'='true'
 AND p_handoff#>>'{router_authorization_receipt,effect_authority}'='false'
$$;
CREATE FUNCTION public.lf_profile_execution_executor_admission_v1(p_profile_code text,p_executor_mode text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('admitted',true,'executor_mode',p_executor_mode) WHERE p_profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND p_executor_mode='GPT_NATIVE'
$$;
CREATE FUNCTION public.lf_record_profile_execution_step_v1(p_execution_id text,p_step_id text,p_evidence_ref text,p_evidence_payload jsonb,p_actor_execution_id text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('status','STEP_PASS_WITH_EVIDENCE','fixture_boundary','ROUTER_STEP_RECORDER')
$$;
CREATE OR REPLACE FUNCTION public.lf_profile_execution_begin_v1(p_execution_id text, p_idempotency_key text, p_request_sha256 text, p_actor_execution_id text, p_profile_code text, p_target_repo text, p_target_path text, p_manifest jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  r jsonb;
  b public.lf_operation_step_judge_bindings%rowtype;
  v_baseline_mode text;
  v_baseline_contract jsonb;
  v_executor_mode text;
  v_executor_admission jsonb;
begin
  if nullif(btrim(coalesce(p_profile_code,'')),'') is null
     or nullif(btrim(coalesce(p_target_repo,'')),'') is null
     or nullif(btrim(coalesce(p_target_path,'')),'') is null then
    raise exception 'PROFILE_EXECUTION_BEGIN_TARGET_REQUIRED';
  end if;

  v_executor_mode:=upper(nullif(btrim(coalesce(p_manifest->>'executor_mode','')),''));
  IF v_executor_mode IS NULL AND nullif(btrim(coalesce(p_manifest->>'queue_request_id','')) ,'') IS NOT NULL THEN
    v_executor_mode:='REMOTE_API';
  END IF;
  v_executor_admission:=public.lf_profile_execution_executor_admission_v1(
    p_profile_code,v_executor_mode
  );
  IF coalesce((v_executor_admission->>'admitted')::boolean,false) IS NOT TRUE THEN
    raise exception 'PROFILE_EXECUTION_EXECUTOR_ADMISSION_BLOCKED:%',v_executor_admission::text;
  END IF;

  select coalesce(nullif(metadata->>'research_baseline_mode',''),'NOT_REQUIRED'),
         metadata->'research_baseline_contract'
    into v_baseline_mode,v_baseline_contract
  from public.lf_activos
  where codigo_activo=p_profile_code
    and tipo_activo='PERFIL'
    and archived_at is null;

  if v_baseline_mode is null then
    raise exception 'PROFILE_EXECUTION_BEGIN_PROFILE_ASSET_NOT_FOUND:%',p_profile_code;
  end if;
  if v_baseline_mode not in ('NOT_REQUIRED','PRE_RESEARCH_ALWAYS') then
    raise exception 'PROFILE_RESEARCH_BASELINE_MODE_INVALID:%',v_baseline_mode;
  end if;
  if v_baseline_mode='PRE_RESEARCH_ALWAYS' then
    if jsonb_typeof(v_baseline_contract)<>'object'
       or v_baseline_contract->>'contract_version'<>'PROFILE_RESEARCH_BASELINE_BINDING_V1'
       or nullif(btrim(coalesce(v_baseline_contract->>'capture_stage','')),'') is null
       or v_baseline_contract->>'profile_validator_binding'<>'PROFILE_OUTPUT_VALIDATOR_BOUND_V1'
       or jsonb_typeof(v_baseline_contract->'snapshot_schema')<>'object'
       or octet_length((v_baseline_contract->'snapshot_schema')::text)>12000
       or jsonb_typeof(v_baseline_contract->'snapshot_binding_paths')<>'object'
       or exists( select 1 from jsonb_each(v_baseline_contract->'snapshot_binding_paths') b(source,path) where source not in ('input_digest','profile_source_digest','evidence_refs','capture_stage') or jsonb_typeof(path)<>'array' or jsonb_array_length(path)=0 or jsonb_array_length(path)>12 or exists(select 1 from jsonb_array_elements(path) p(value) where jsonb_typeof(value)<>'string' or nullif(btrim(value#>>'{}'),'') is null) )
       or (select count(*) from (select path::text from jsonb_each(v_baseline_contract->'snapshot_binding_paths') b(source,path) group by path::text having count(*)>1) d)>0
       or jsonb_typeof(v_baseline_contract->'output_snapshot_path')<>'array'
       or jsonb_array_length(v_baseline_contract->'output_snapshot_path')=0
       or jsonb_typeof(v_baseline_contract->'output_digest_path')<>'array'
       or jsonb_array_length(v_baseline_contract->'output_digest_path')=0
       or exists(select 1 from jsonb_array_elements(v_baseline_contract->'output_snapshot_path') x(value) where jsonb_typeof(value)<>'string' or nullif(btrim(value#>>'{}'),'') is null)
       or exists(select 1 from jsonb_array_elements(v_baseline_contract->'output_digest_path') x(value) where jsonb_typeof(value)<>'string' or nullif(btrim(value#>>'{}'),'') is null)
    then
      raise exception 'PROFILE_RESEARCH_BASELINE_CONTRACT_INVALID';
    end if;
  else
    v_baseline_contract:=null;
  end if;

  r:=public.fn_lf_operation_reserve_execution_v1(
    p_execution_id,'EJECUCION_PERFIL_LF',
    'PERFIL',p_profile_code,
    p_idempotency_key,p_request_sha256,p_actor_execution_id,
    p_target_repo,p_target_path,
    coalesce(p_manifest,'{}'::jsonb)||jsonb_build_object(
      'profile_execution_governed',true,
      'context_admission_required',true,
      'context_delivery','COMPACT_JIT_ONLY',
      'profile_source_mode','JIT_BY_REF',
      'research_baseline_mode',v_baseline_mode,
      'research_baseline_contract',v_baseline_contract,
      'automatic_impact',false,
      'executor_mode',v_executor_mode,
      'executor_admission_receipt',v_executor_admission
    )
  );

  select * into b
  from public.lf_operation_step_judge_bindings
  where operation_code='EJECUCION_PERFIL_LF'
    and step_id='init_execution'
    and status='ACTIVE_ENFORCEMENT';

  if r->>'result'='RESERVED_NEW_EXECUTION' then
    insert into public.lf_operation_execution_steps(
      execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id
    ) values(
      r->>'execution_id',0,'init_execution',b.clean_result_value,
      'supabase://public.lf_operation_execution/'||(r->>'execution_id'),
      jsonb_build_object(
        'execution_id_created',true,
        'profile_code',p_profile_code,
        'context_admission_required',true,
        'research_baseline_mode',v_baseline_mode,
        'research_baseline_contract',v_baseline_contract,
        'step_result',b.clean_result_value,
        'blocking_codes','[]'::jsonb,
        'mini_judge_code',b.judge_code,
        'mini_judge_result',b.clean_result_value,
        'recorded_by_rpc','lf_profile_execution_begin_v1'
      ),
      'Profile execution init materialized after canonical reserve.',
      p_actor_execution_id
    );
  end if;

  return r||jsonb_build_object(
    'init_materialized',true,
    'context_admission_required',true,
    'research_baseline_mode',v_baseline_mode,
    'research_baseline_contract',v_baseline_contract
  );
end
$function$
;
CREATE OR REPLACE FUNCTION public.lf_profile_execution_begin_from_handoff_v1(p_handoff jsonb, p_executor_mode text, p_execution_id text, p_idempotency_key text, p_actor_execution_id text, p_target_repo text, p_target_path text, p_manifest jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_valid jsonb;
  v_admission jsonb;
  v_begin jsonb;
  v_step jsonb;
  v_profile text:=p_handoff->>'profile_code';
  v_literal text:=p_handoff->>'literal_request';
  v_mode text:=upper(nullif(btrim(coalesce(p_executor_mode,'')),'')); 
  v_provider text;
  v_existing text;
  v_repair_write boolean:=false;
  v_prev jsonb;
  v_src text:=nullif(p_handoff#>>'{scope,source_execution_id}','');
BEGIN
  v_valid:=public.lf_router_profile_execution_handoff_validate_v1(
    p_handoff,v_literal,v_profile
  );

  IF coalesce((v_valid->>'valid')::boolean,false) IS NOT TRUE THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_EXECUTION_HANDOFF_INVALID',
      'handoff_validation',v_valid
    );
  END IF;

  v_admission:=public.lf_profile_execution_executor_admission_v1(
    v_profile,v_mode
  );

  IF coalesce((v_admission->>'admitted')::boolean,false) IS NOT TRUE THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_EXECUTOR_NOT_ADMITTED',
      'executor_admission',v_admission
    );
  END IF;

  v_repair_write:=coalesce(
    (v_valid->>'governed_repair_write_allowed')::boolean,
    false
  );

  v_provider:=case v_mode
    when 'GPT_NATIVE' then 'OPENAI_CHATGPT_NATIVE'
    when 'CLAUDE_NATIVE' then 'ANTHROPIC_CLAUDE_NATIVE'
    else null
  end;

  IF v_src IS NOT NULL THEN SELECT jsonb_build_array(jsonb_build_object('execution_id',v_src,'output_ref',s.evidence_ref,'deliverable_sha256',s.evidence_payload->>'raw_output_sha256','summary',left(coalesce(s.evidence_payload#>>'{profile_output,summary}',s.evidence_payload->>'step_result',''),500))) INTO v_prev FROM public.lf_operation_execution_steps s WHERE s.execution_id=v_src AND s.step_id='execute_profile' AND s.status='STEP_PASS_WITH_EVIDENCE' AND s.evidence_ref IS NOT NULL ORDER BY s.observed_at DESC LIMIT 1; IF v_prev IS NULL THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PREVIOUS_OUTPUTS_MISSING','source_execution_id',v_src); END IF; END IF; v_begin:=public.lf_profile_execution_begin_v1(
    p_execution_id,
    p_idempotency_key,
    p_handoff->>'request_sha256',
    p_actor_execution_id,
    v_profile,
    p_target_repo,
    p_target_path,
    coalesce(p_manifest,'{}'::jsonb)
      ||jsonb_build_object(
        'executor_mode',v_mode,
        'executor_provider',v_provider,
        'router_profile_handoff',p_handoff,
        'router_authority_receipt',
          p_handoff->'router_authorization_receipt',
        'repair_execution_authority',
          p_handoff->'repair_execution_authority',
        'input_sha256','sha256:'||(p_handoff->>'request_sha256'),
        'read_only',not v_repair_write,
        'no_write',not v_repair_write,
        'governed_repair_write',v_repair_write,
        'readback_required',v_repair_write,
        'rollback_required',v_repair_write,
        'previous_outputs',coalesce(v_prev,'[]'::jsonb),'no_promotion',false,
        'promotion_allowed',coalesce((v_valid->>'promotion_allowed')::boolean,false),
        'automatic_impact',false
      )
  );

  SELECT status INTO v_existing
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='router';

  IF v_existing IS NULL THEN
    v_step:=public.lf_record_profile_execution_step_v1(
      p_execution_id,
      'router',
      'router-authorization://'
        ||(p_handoff#>>'{router_authorization_receipt,fingerprint_sha256}'),
      jsonb_build_object(
        'router_read','AUTHORIZED_HANDOFF_RECEIPT_VALIDATED',
        'action','PROFILE_EXECUTION',
        'router_authorization_receipt',
          p_handoff->'router_authorization_receipt',
        'repair_execution_authority',
          p_handoff->'repair_execution_authority',
        'governed_repair_write',v_repair_write,
        'semantic_request',p_handoff->'semantic_request',
        'semantic_result',p_handoff->'semantic_result',
        'handoff_fingerprint_sha256',
          p_handoff->>'fingerprint_sha256',
        'channel',p_handoff->>'channel',
        'business',p_handoff->>'business',
        'reentered_router',false
      ),
      p_actor_execution_id
    );
  ELSE
    v_step:=jsonb_build_object(
      'outcome','STEP_ALREADY_PRESENT',
      'status',v_existing
    );
  END IF;

  RETURN v_begin||jsonb_build_object(
    'status','READY',
    'router_handoff_validated',true,
    'router_authorization_carried_forward',true,
    'governed_repair_write',v_repair_write,
    'promotion_allowed',coalesce((v_valid->>'promotion_allowed')::boolean,false),
    'repair_execution_authority',
      p_handoff->'repair_execution_authority',
    'router_step',v_step,
    'next_step','profile_resolve',
    'reentered_router',false
  );
END
$function$
;

DO $sc13_begin$
DECLARE v jsonb; h jsonb; b text; id text; target text;
BEGIN
 IF md5(pg_get_functiondef('public.lf_profile_execution_begin_from_handoff_v1(jsonb,text,text,text,text,text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '263d1a027a8e895f76560df0210483ef'
 OR md5(pg_get_functiondef('public.lf_profile_execution_begin_v1(text,text,text,text,text,text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '7a9129c31fd11443c2ed92107bcb7d8b'
 THEN RAISE EXCEPTION 'SC13_BEGIN_FIXTURE_DRIFT'; END IF;
 FOREACH b IN ARRAY ARRAY['LF','SALY'] LOOP
  id:='SC13-REAL-PARENT-'||b;
  h:=jsonb_build_object('profile_code','PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','literal_request','fixture create skill '||b,'request_sha256',repeat('f',64),'channel','PROGRAMACION','business',b,'router_authorization_receipt',jsonb_build_object('profile_execution_allowed',true,'effect_authority',false,'fingerprint_sha256',repeat('b',64)));
  v:=public.lf_profile_execution_begin_from_handoff_v1(h,'GPT_NATIVE',id,id,id,'cristhianlujan/claude-persona-lf-patch','profiles/systemic_root_cause_repair','{}');
  IF v->>'status' IS DISTINCT FROM 'READY' OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=id AND manifest->'no_promotion'='false'::jsonb AND manifest->'promotion_allowed'='false'::jsonb AND manifest->'read_only'='true'::jsonb AND manifest->'no_write'='true'::jsonb)
  OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=id AND step_id='init_execution' AND status='STEP_PASS_WITH_EVIDENCE')
  THEN RAISE EXCEPTION 'SC13_REAL_BEGIN_MANIFEST % %',b,v; END IF;
  RAISE NOTICE 'PASS SC13_REAL_BEGIN_MANIFEST %',b;
 END LOOP;
 v:=public.lf_skill_invoke_v1('SKILL_CREATE_APPLY','SC13-REAL-PARENT-LF',public.fixture_sc10_input('SC13_BEFORE','skills/sc13_before'));
 IF v->>'blocking_code' IS DISTINCT FROM 'SKILL_CREATE_CHILD_PARENT_NOT_AUTHORIZED' THEN RAISE EXCEPTION 'SC13_OLD_BUG_NOT_REPRODUCED %',v; END IF;
 RAISE NOTICE 'PASS SC13_OLD_BUG_REPRODUCED';
END $sc13_begin$;
\i :sc13_migration_path
DO $sc13_cases$
DECLARE v jsonb; b text; id text; target text; k text; bad_id text; val boolean;
BEGIN
 FOREACH b IN ARRAY ARRAY['LF','SALY'] LOOP
  id:='SC13-REAL-PARENT-'||b; target:='SC13_TEST_'||b;
  v:=public.lf_skill_invoke_v1('SKILL_CREATE_APPLY',id,public.fixture_sc10_input(target,'skills/'||lower(target)));
  IF v->>'status' IS DISTINCT FROM 'COMPLETED' OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=v->>'child_execution_id' AND created_by_execution_id=id AND operation_code='CREACION_SKILL_LF' AND target_code=target AND manifest->>'github_write_executed'='false' AND manifest->>'runtime_enabled'='false')
  THEN RAISE EXCEPTION 'SC13_REAL_PARENT_CHILD % %',b,v;END IF;
  RAISE NOTICE 'PASS SC13_REAL_PARENT_CHILD %',b;
 END LOOP;
 -- Isolated single-field mutations of the real generated manifest, not valid
 -- upstream handoffs. These independently exercise each authorization guard.
 FOREACH k IN ARRAY ARRAY['promotion_allowed','read_only','no_write'] LOOP
  bad_id:='SC13-MUT-'||k; target:='SC13_BAD_'||upper(k); val:=k='promotion_allowed';
  INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,request_sha256,manifest)
  SELECT bad_id,operation_code,target_type,target_code,request_sha256,manifest||jsonb_build_object(k,val)
   FROM public.lf_operation_execution WHERE execution_id='SC13-REAL-PARENT-LF';
  v:=public.lf_skill_invoke_v1('SKILL_CREATE_APPLY',bad_id,public.fixture_sc10_input(target,'skills/'||lower(target)));
  IF v->>'blocking_code' IS DISTINCT FROM 'SKILL_CREATE_CHILD_PARENT_NOT_AUTHORIZED' OR EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE target_code=target)
  THEN RAISE EXCEPTION 'SC13_NEGATIVE_GUARD % %',k,v; END IF;
  RAISE NOTICE 'PASS SC13_BLOCK %',k;
 END LOOP;
END $sc13_cases$;
\endif
