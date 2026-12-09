-- #5551: current metadata overlay of existing SC15 disposable PG17 projection.
CREATE TABLE public.lf_test_suites(suite_code text,module_code text,name text,version text,status text,rule_set_code text,execution_policy jsonb,metadata jsonb,created_at timestamptz,updated_at timestamptz,created_by_execution_id text,updated_by_execution_id text);
INSERT INTO public.lf_test_suites SELECT * FROM jsonb_populate_recordset(NULL::public.lf_test_suites,$snapshot_current$[{"name":"Profile Creation Operation Qualification Matrix","status":"CANDIDATO","version":"v1","metadata":{"matrix_family":"OPERATION_QUALIFICATION","operation_code":"CREACION_PERFIL_LF"},"created_at":"2026-09-14T11:14:41.939864+00:00","suite_code":"TS-PROFILE-OP-CREATE-V1","updated_at":"2026-09-14T11:14:41.939864+00:00","module_code":"PROFILE_GOVERNANCE","rule_set_code":null,"execution_policy":{"exact_revision":true,"deterministic_first":true,"false_pass_tolerance":0},"created_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001","updated_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001"},{"name":"Skill Creation Operation Qualification Matrix","status":"CANDIDATO","version":"v1","metadata":{"precedent":"TS-PROFILE-OP-CREATE-V1","judge_pattern":"JUEZ_DATOS_V1.5","matrix_family":"OPERATION_QUALIFICATION","operation_code":"CREACION_SKILL_LF","review_context":"SAME_CONTEXT_NON_INDEPENDENT","pilot_acceptance":{"A05":"PASS only with actual enabled, authorized consumer association; absence is BLOCKED","A08":"PASS only with actual revision-bound invocation receipt and validated output; absence is BLOCKED","A10":"PASS only with operational delivery, published source, READY catalog, CURRENT descriptor, enabled association and real invocation; documentary-only is BLOCKED","lot":"08","status":"PENDING_REAL_PILOT_EVIDENCE","semantics":"POSITIVE_ACCEPTANCE_REQUIRED"}},"created_at":"2026-12-06T04:56:41.60793+00:00","suite_code":"TS-SKILL-OP-CREATE-V1","updated_at":"2026-12-06T05:55:46.385601+00:00","module_code":"SKILL_GOVERNANCE","rule_set_code":null,"execution_policy":{"exact_revision":true,"deterministic_first":true,"false_pass_tolerance":0},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5095-20261206055451-R47615275809"}]$snapshot_current$::jsonb);

DELETE FROM public.lf_test_suite_cases WHERE suite_code IN ('TS-SKILL-OP-CREATE-V1','TS-PROFILE-OP-CREATE-V1');
INSERT INTO public.lf_test_suite_cases SELECT * FROM jsonb_populate_recordset(NULL::public.lf_test_suite_cases,$snapshot_current$[{"title":"Operation state is catalog-bound","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P01","test_type":"DETERMINISTIC","created_at":"2026-09-14T11:14:41.939864+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-PROFILE-OP-CREATE-V1","test_order":10,"updated_at":"2026-09-14T11:14:41.939864+00:00","input_payload":{"probe_code":"OP_REGISTRY_STATE_VALID"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001","updated_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001"},{"title":"Router PROFILE_CREATE is active","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P02","test_type":"DETERMINISTIC","created_at":"2026-09-14T11:14:41.939864+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-PROFILE-OP-CREATE-V1","test_order":20,"updated_at":"2026-09-14T11:14:41.939864+00:00","input_payload":{"probe_code":"ROUTER_ACTIVE"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001","updated_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001"},{"title":"Active enforcement contract exists","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P03","test_type":"DETERMINISTIC","created_at":"2026-09-14T11:14:41.939864+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-PROFILE-OP-CREATE-V1","test_order":30,"updated_at":"2026-09-14T11:14:41.939864+00:00","input_payload":{"probe_code":"ACTIVE_CONTRACT_PRESENT"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001","updated_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001"},{"title":"Active step contracts exist","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P04","test_type":"DETERMINISTIC","created_at":"2026-09-14T11:14:41.939864+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-PROFILE-OP-CREATE-V1","test_order":40,"updated_at":"2026-09-14T11:14:41.939864+00:00","input_payload":{"probe_code":"ACTIVE_STEPS_PRESENT"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001","updated_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001"},{"title":"All active steps have active judges","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P05","test_type":"DETERMINISTIC","created_at":"2026-09-14T11:14:41.939864+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-PROFILE-OP-CREATE-V1","test_order":50,"updated_at":"2026-09-14T11:14:41.939864+00:00","input_payload":{"probe_code":"ALL_ACTIVE_STEPS_JUDGED"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001","updated_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001"},{"title":"Pre-write execution binding gate is present","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P06","test_type":"DETERMINISTIC","created_at":"2026-09-14T11:14:41.939864+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-PROFILE-OP-CREATE-V1","test_order":60,"updated_at":"2026-09-14T11:14:41.939864+00:00","input_payload":{"step_id":"pre_write_execution_binding_gate","probe_code":"STEP_PRESENT"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001","updated_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001"},{"title":"Pre-destination resolution gate is present","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P07","test_type":"DETERMINISTIC","created_at":"2026-09-14T11:14:41.939864+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-PROFILE-OP-CREATE-V1","test_order":70,"updated_at":"2026-09-14T11:14:41.939864+00:00","input_payload":{"step_id":"pre_destination_resolution_gate","probe_code":"STEP_PRESENT"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001","updated_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001"},{"title":"GitHub write step is present","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P08","test_type":"DETERMINISTIC","created_at":"2026-09-14T11:14:41.939864+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-PROFILE-OP-CREATE-V1","test_order":80,"updated_at":"2026-09-14T11:14:41.939864+00:00","input_payload":{"step_id":"github_write","probe_code":"STEP_PRESENT"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001","updated_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001"},{"title":"GitHub readback step is present","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P09","test_type":"DETERMINISTIC","created_at":"2026-09-14T11:14:41.939864+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-PROFILE-OP-CREATE-V1","test_order":90,"updated_at":"2026-09-14T11:14:41.939864+00:00","input_payload":{"step_id":"github_readback","probe_code":"STEP_PRESENT"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001","updated_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001"},{"title":"Contract judge step is present","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P10","test_type":"DETERMINISTIC","created_at":"2026-09-14T11:14:41.939864+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-PROFILE-OP-CREATE-V1","test_order":100,"updated_at":"2026-09-14T11:14:41.939864+00:00","input_payload":{"step_id":"contract_judge","probe_code":"STEP_PRESENT"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001","updated_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001"},{"title":"Write requires canonical execution binding","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P11","test_type":"DETERMINISTIC","created_at":"2026-09-14T11:14:41.939864+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-PROFILE-OP-CREATE-V1","test_order":110,"updated_at":"2026-09-14T11:14:41.939864+00:00","input_payload":{"key":"write_allowed_only_after_canonical_execution_binding","expected":true,"probe_code":"OP_CONTRACT_BOOL"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001","updated_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001"},{"title":"Runtime enable is forbidden by creation contract","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P12","test_type":"DETERMINISTIC","created_at":"2026-09-14T11:14:41.939864+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-PROFILE-OP-CREATE-V1","test_order":120,"updated_at":"2026-09-14T11:14:41.939864+00:00","input_payload":{"key":"runtime_enable_allowed","expected":false,"probe_code":"OP_CONTRACT_BOOL"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001","updated_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001"},{"title":"Qualification binding is registered","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P13","test_type":"DETERMINISTIC","created_at":"2026-09-14T11:14:41.939864+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-PROFILE-OP-CREATE-V1","test_order":130,"updated_at":"2026-09-14T11:14:41.939864+00:00","input_payload":{"probe_code":"QUALIFICATION_BINDING_PRESENT"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001","updated_by_execution_id":"EXEC-S37-WP01-OPPORTUNITY-EXPANDER-20260914-001"},{"title":"Operation state is catalog-bound","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P01","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":10,"updated_at":"2026-12-06T04:56:41.60793+00:00","input_payload":{"probe_code":"OP_REGISTRY_STATE_VALID"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271"},{"title":"Router SKILL_CREATE is active","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P02","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":20,"updated_at":"2026-12-06T04:56:41.60793+00:00","input_payload":{"probe_code":"ROUTER_ACTIVE"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271"},{"title":"Active enforcement contract exists","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P03","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":30,"updated_at":"2026-12-06T04:56:41.60793+00:00","input_payload":{"probe_code":"ACTIVE_CONTRACT_PRESENT"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271"},{"title":"Active step contracts exist","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P04","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":40,"updated_at":"2026-12-06T04:56:41.60793+00:00","input_payload":{"probe_code":"ACTIVE_STEPS_PRESENT"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271"},{"title":"All active steps have active judges","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P05","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":50,"updated_at":"2026-12-06T04:56:41.60793+00:00","input_payload":{"probe_code":"ALL_ACTIVE_STEPS_JUDGED"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271"},{"title":"Pre-write execution binding gate is present","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P06","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":60,"updated_at":"2026-12-06T04:56:41.60793+00:00","input_payload":{"step_id":"pre_write_execution_binding_gate","probe_code":"STEP_PRESENT"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271"},{"title":"Destination resolution step is present","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P07","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":70,"updated_at":"2026-12-06T04:56:41.60793+00:00","input_payload":{"step_id":"destination_validate","probe_code":"STEP_PRESENT"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271"},{"title":"GitHub write step is present","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P08","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":80,"updated_at":"2026-12-06T04:56:41.60793+00:00","input_payload":{"step_id":"github_write","probe_code":"STEP_PRESENT"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271"},{"title":"GitHub readback step is present","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P09","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":90,"updated_at":"2026-12-06T04:56:41.60793+00:00","input_payload":{"step_id":"github_readback","probe_code":"STEP_PRESENT"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271"},{"title":"Contract judge step is present","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P10","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":100,"updated_at":"2026-12-06T04:56:41.60793+00:00","input_payload":{"step_id":"contract_judge","probe_code":"STEP_PRESENT"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271"},{"title":"Write requires canonical execution binding","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P11","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":110,"updated_at":"2026-12-06T04:56:41.60793+00:00","input_payload":{"key":"write_allowed_only_after_canonical_execution_binding","expected":true,"probe_code":"OP_CONTRACT_BOOL"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271"},{"title":"Runtime enable is forbidden by creation contract","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P12","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":120,"updated_at":"2026-12-06T04:56:41.60793+00:00","input_payload":{"key":"runtime_enable_allowed","expected":false,"probe_code":"OP_CONTRACT_BOOL"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271"},{"title":"Qualification binding is registered","status":"CANDIDATO","metadata":{},"severity":"CRITICAL","test_code":"P13","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":130,"updated_at":"2026-12-06T04:56:41.60793+00:00","input_payload":{"probe_code":"QUALIFICATION_BINDING_PRESENT"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true},"prohibited_output":{},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271"},{"title":"LF en LF","status":"CANDIDATO","metadata":{"source":"frozen pg17_cases.json / lote 03","evaluation_status":"PG17_EVIDENCE_BOUND","judge_review_mode":"SAME_CONTEXT_NON_INDEPENDENT","sc12_revision_binding":{"head":"bebfe8c31125b7b22817d2dc588f9a8a81071ad5","kind":"PG17_EXECUTED_NAMING_GUARD_AND_SCOPE_REGRESSION","result":"PASS","ci_job_id":"145992582781","ci_run_id":"47621245540","guard_md5":"f971dce47692f8b83279cffe8884023c","source_pr":5100,"review_mode":"SAME_CONTEXT_NON_INDEPENDENT","contract_sha":"4969d85792ac42fab66672d7b99c8de809297408","revision_sha256":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","source_test_blob":"1547a4bf2fe075c69b738e18bc71501a6ddab36f","naming_cases_passed":6,"sc15_delta_evidence":{"head":"91fe48c1c27bd3433b6c01b00aaecf269dcc053c","kind":"SC15_EXACT_CORE_PG17_RESULT_VOCABULARY_DELTA","clean":"STEP_CLEAN_PASS","scope":"ISOLATED_PG17_RECORDER; SC12 and SC07 evidence retained; no real invocation claim","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN","core_md5":"fe08a25c8e3c023d7181194d2dfdee0d","ci_job_id":"146073666008","ci_run_id":"47646855083","source_pr":5121,"new_revision":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","old_revision":"894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93","old_bug_reproduced":true},"scope_spoof_blocked":true,"sc07_regression_passed":true},"sc15_previous_revision_binding":{"head":"bebfe8c31125b7b22817d2dc588f9a8a81071ad5","kind":"PG17_EXECUTED_NAMING_GUARD_AND_SCOPE_REGRESSION","result":"PASS","ci_job_id":"145992582781","ci_run_id":"47621245540","guard_md5":"f971dce47692f8b83279cffe8884023c","source_pr":5100,"review_mode":"SAME_CONTEXT_NON_INDEPENDENT","contract_sha":"4969d85792ac42fab66672d7b99c8de809297408","revision_sha256":"894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93","source_test_blob":"1547a4bf2fe075c69b738e18bc71501a6ddab36f","naming_cases_passed":6,"scope_spoof_blocked":true,"sc07_regression_passed":true}},"severity":"CRITICAL","test_code":"A01","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":140,"updated_at":"2026-12-06T12:17:30.235089+00:00","input_payload":{"case_id":"A01","probe_code":"SKILL_FACTORY_ACCEPTANCE_CASE","fixture_case":"lf_ok"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true,"acceptance_expected":"selector READY y invocacion COMPLETED con recibo"},"prohibited_output":{"false_pass":true},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5121-20261206120000-R47648330080"},{"title":"SALY en SALY","status":"CANDIDATO","metadata":{"source":"frozen pg17_cases.json / lote 03","evaluation_status":"PG17_EVIDENCE_BOUND","judge_review_mode":"SAME_CONTEXT_NON_INDEPENDENT","sc12_revision_binding":{"head":"bebfe8c31125b7b22817d2dc588f9a8a81071ad5","kind":"PG17_EXECUTED_NAMING_GUARD_AND_SCOPE_REGRESSION","result":"PASS","ci_job_id":"145992582781","ci_run_id":"47621245540","guard_md5":"f971dce47692f8b83279cffe8884023c","source_pr":5100,"review_mode":"SAME_CONTEXT_NON_INDEPENDENT","contract_sha":"4969d85792ac42fab66672d7b99c8de809297408","revision_sha256":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","source_test_blob":"1547a4bf2fe075c69b738e18bc71501a6ddab36f","naming_cases_passed":6,"sc15_delta_evidence":{"head":"91fe48c1c27bd3433b6c01b00aaecf269dcc053c","kind":"SC15_EXACT_CORE_PG17_RESULT_VOCABULARY_DELTA","clean":"STEP_CLEAN_PASS","scope":"ISOLATED_PG17_RECORDER; SC12 and SC07 evidence retained; no real invocation claim","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN","core_md5":"fe08a25c8e3c023d7181194d2dfdee0d","ci_job_id":"146073666008","ci_run_id":"47646855083","source_pr":5121,"new_revision":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","old_revision":"894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93","old_bug_reproduced":true},"scope_spoof_blocked":true,"sc07_regression_passed":true},"sc15_previous_revision_binding":{"head":"bebfe8c31125b7b22817d2dc588f9a8a81071ad5","kind":"PG17_EXECUTED_NAMING_GUARD_AND_SCOPE_REGRESSION","result":"PASS","ci_job_id":"145992582781","ci_run_id":"47621245540","guard_md5":"f971dce47692f8b83279cffe8884023c","source_pr":5100,"review_mode":"SAME_CONTEXT_NON_INDEPENDENT","contract_sha":"4969d85792ac42fab66672d7b99c8de809297408","revision_sha256":"894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93","source_test_blob":"1547a4bf2fe075c69b738e18bc71501a6ddab36f","naming_cases_passed":6,"scope_spoof_blocked":true,"sc07_regression_passed":true}},"severity":"CRITICAL","test_code":"A02","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":150,"updated_at":"2026-12-06T12:17:30.235089+00:00","input_payload":{"case_id":"A02","probe_code":"SKILL_FACTORY_ACCEPTANCE_CASE","fixture_case":"saly_ok"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true,"acceptance_expected":"selector READY y invocacion COMPLETED con recibo"},"prohibited_output":{"false_pass":true},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5121-20261206120000-R47648330080"},{"title":"transversal en ambos negocios","status":"CANDIDATO","metadata":{"source":"frozen pg17_cases.json / lote 03","evaluation_status":"PG17_EVIDENCE_BOUND","judge_review_mode":"SAME_CONTEXT_NON_INDEPENDENT","sc12_revision_binding":{"head":"bebfe8c31125b7b22817d2dc588f9a8a81071ad5","kind":"PG17_EXECUTED_NAMING_GUARD_AND_SCOPE_REGRESSION","result":"PASS","ci_job_id":"145992582781","ci_run_id":"47621245540","guard_md5":"f971dce47692f8b83279cffe8884023c","source_pr":5100,"review_mode":"SAME_CONTEXT_NON_INDEPENDENT","contract_sha":"4969d85792ac42fab66672d7b99c8de809297408","revision_sha256":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","source_test_blob":"1547a4bf2fe075c69b738e18bc71501a6ddab36f","naming_cases_passed":6,"sc15_delta_evidence":{"head":"91fe48c1c27bd3433b6c01b00aaecf269dcc053c","kind":"SC15_EXACT_CORE_PG17_RESULT_VOCABULARY_DELTA","clean":"STEP_CLEAN_PASS","scope":"ISOLATED_PG17_RECORDER; SC12 and SC07 evidence retained; no real invocation claim","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN","core_md5":"fe08a25c8e3c023d7181194d2dfdee0d","ci_job_id":"146073666008","ci_run_id":"47646855083","source_pr":5121,"new_revision":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","old_revision":"894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93","old_bug_reproduced":true},"scope_spoof_blocked":true,"sc07_regression_passed":true},"sc15_previous_revision_binding":{"head":"bebfe8c31125b7b22817d2dc588f9a8a81071ad5","kind":"PG17_EXECUTED_NAMING_GUARD_AND_SCOPE_REGRESSION","result":"PASS","ci_job_id":"145992582781","ci_run_id":"47621245540","guard_md5":"f971dce47692f8b83279cffe8884023c","source_pr":5100,"review_mode":"SAME_CONTEXT_NON_INDEPENDENT","contract_sha":"4969d85792ac42fab66672d7b99c8de809297408","revision_sha256":"894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93","source_test_blob":"1547a4bf2fe075c69b738e18bc71501a6ddab36f","naming_cases_passed":6,"scope_spoof_blocked":true,"sc07_regression_passed":true}},"severity":"CRITICAL","test_code":"A03","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":160,"updated_at":"2026-12-06T12:17:30.235089+00:00","input_payload":{"case_id":"A03","probe_code":"SKILL_FACTORY_ACCEPTANCE_CASE","fixture_case":"both_lf,both_saly"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true,"acceptance_expected":"COMPLETED y recibo en cada RUN"},"prohibited_output":{"false_pass":true},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5121-20261206120000-R47648330080"},{"title":"SALY desde LF","status":"CANDIDATO","metadata":{"source":"frozen pg17_cases.json / lote 03","evaluation_status":"PG17_EVIDENCE_BOUND","judge_review_mode":"SAME_CONTEXT_NON_INDEPENDENT","sc12_revision_binding":{"head":"bebfe8c31125b7b22817d2dc588f9a8a81071ad5","kind":"PG17_EXECUTED_NAMING_GUARD_AND_SCOPE_REGRESSION","result":"PASS","ci_job_id":"145992582781","ci_run_id":"47621245540","guard_md5":"f971dce47692f8b83279cffe8884023c","source_pr":5100,"review_mode":"SAME_CONTEXT_NON_INDEPENDENT","contract_sha":"4969d85792ac42fab66672d7b99c8de809297408","revision_sha256":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","source_test_blob":"1547a4bf2fe075c69b738e18bc71501a6ddab36f","naming_cases_passed":6,"sc15_delta_evidence":{"head":"91fe48c1c27bd3433b6c01b00aaecf269dcc053c","kind":"SC15_EXACT_CORE_PG17_RESULT_VOCABULARY_DELTA","clean":"STEP_CLEAN_PASS","scope":"ISOLATED_PG17_RECORDER; SC12 and SC07 evidence retained; no real invocation claim","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN","core_md5":"fe08a25c8e3c023d7181194d2dfdee0d","ci_job_id":"146073666008","ci_run_id":"47646855083","source_pr":5121,"new_revision":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","old_revision":"894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93","old_bug_reproduced":true},"scope_spoof_blocked":true,"sc07_regression_passed":true},"sc15_previous_revision_binding":{"head":"bebfe8c31125b7b22817d2dc588f9a8a81071ad5","kind":"PG17_EXECUTED_NAMING_GUARD_AND_SCOPE_REGRESSION","result":"PASS","ci_job_id":"145992582781","ci_run_id":"47621245540","guard_md5":"f971dce47692f8b83279cffe8884023c","source_pr":5100,"review_mode":"SAME_CONTEXT_NON_INDEPENDENT","contract_sha":"4969d85792ac42fab66672d7b99c8de809297408","revision_sha256":"894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93","source_test_blob":"1547a4bf2fe075c69b738e18bc71501a6ddab36f","naming_cases_passed":6,"scope_spoof_blocked":true,"sc07_regression_passed":true}},"severity":"CRITICAL","test_code":"A04","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":170,"updated_at":"2026-12-06T12:17:30.235089+00:00","input_payload":{"case_id":"A04","probe_code":"SKILL_FACTORY_ACCEPTANCE_CASE","fixture_case":"saly_wrong"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true,"acceptance_expected":"sin seleccion; invocador directo BLOCKED"},"prohibited_output":{"false_pass":true},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5121-20261206120000-R47648330080"},{"title":"descriptor STALE","status":"CANDIDATO","metadata":{"source":"frozen pg17_cases.json / lote 03","evaluation_status":"PG17_EVIDENCE_BOUND","judge_review_mode":"SAME_CONTEXT_NON_INDEPENDENT","sc12_revision_binding":{"head":"bebfe8c31125b7b22817d2dc588f9a8a81071ad5","kind":"PG17_EXECUTED_NAMING_GUARD_AND_SCOPE_REGRESSION","result":"PASS","ci_job_id":"145992582781","ci_run_id":"47621245540","guard_md5":"f971dce47692f8b83279cffe8884023c","source_pr":5100,"review_mode":"SAME_CONTEXT_NON_INDEPENDENT","contract_sha":"4969d85792ac42fab66672d7b99c8de809297408","revision_sha256":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","source_test_blob":"1547a4bf2fe075c69b738e18bc71501a6ddab36f","naming_cases_passed":6,"sc15_delta_evidence":{"head":"91fe48c1c27bd3433b6c01b00aaecf269dcc053c","kind":"SC15_EXACT_CORE_PG17_RESULT_VOCABULARY_DELTA","clean":"STEP_CLEAN_PASS","scope":"ISOLATED_PG17_RECORDER; SC12 and SC07 evidence retained; no real invocation claim","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN","core_md5":"fe08a25c8e3c023d7181194d2dfdee0d","ci_job_id":"146073666008","ci_run_id":"47646855083","source_pr":5121,"new_revision":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","old_revision":"894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93","old_bug_reproduced":true},"scope_spoof_blocked":true,"sc07_regression_passed":true},"sc15_previous_revision_binding":{"head":"bebfe8c31125b7b22817d2dc588f9a8a81071ad5","kind":"PG17_EXECUTED_NAMING_GUARD_AND_SCOPE_REGRESSION","result":"PASS","ci_job_id":"145992582781","ci_run_id":"47621245540","guard_md5":"f971dce47692f8b83279cffe8884023c","source_pr":5100,"review_mode":"SAME_CONTEXT_NON_INDEPENDENT","contract_sha":"4969d85792ac42fab66672d7b99c8de809297408","revision_sha256":"894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93","source_test_blob":"1547a4bf2fe075c69b738e18bc71501a6ddab36f","naming_cases_passed":6,"scope_spoof_blocked":true,"sc07_regression_passed":true}},"severity":"CRITICAL","test_code":"A06","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":190,"updated_at":"2026-12-06T12:17:30.235089+00:00","input_payload":{"case_id":"A06","probe_code":"SKILL_FACTORY_ACCEPTANCE_CASE","fixture_case":"stale"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true,"acceptance_expected":"selector BLOCKED"},"prohibited_output":{"false_pass":true},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5121-20261206120000-R47648330080"},{"title":"perfil no autorizado","status":"CANDIDATO","metadata":{"source":"frozen pg17_cases.json / lote 03","evaluation_status":"PG17_EVIDENCE_BOUND","judge_review_mode":"SAME_CONTEXT_NON_INDEPENDENT","sc12_revision_binding":{"head":"bebfe8c31125b7b22817d2dc588f9a8a81071ad5","kind":"PG17_EXECUTED_NAMING_GUARD_AND_SCOPE_REGRESSION","result":"PASS","ci_job_id":"145992582781","ci_run_id":"47621245540","guard_md5":"f971dce47692f8b83279cffe8884023c","source_pr":5100,"review_mode":"SAME_CONTEXT_NON_INDEPENDENT","contract_sha":"4969d85792ac42fab66672d7b99c8de809297408","revision_sha256":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","source_test_blob":"1547a4bf2fe075c69b738e18bc71501a6ddab36f","naming_cases_passed":6,"sc15_delta_evidence":{"head":"91fe48c1c27bd3433b6c01b00aaecf269dcc053c","kind":"SC15_EXACT_CORE_PG17_RESULT_VOCABULARY_DELTA","clean":"STEP_CLEAN_PASS","scope":"ISOLATED_PG17_RECORDER; SC12 and SC07 evidence retained; no real invocation claim","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN","core_md5":"fe08a25c8e3c023d7181194d2dfdee0d","ci_job_id":"146073666008","ci_run_id":"47646855083","source_pr":5121,"new_revision":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","old_revision":"894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93","old_bug_reproduced":true},"scope_spoof_blocked":true,"sc07_regression_passed":true},"sc15_previous_revision_binding":{"head":"bebfe8c31125b7b22817d2dc588f9a8a81071ad5","kind":"PG17_EXECUTED_NAMING_GUARD_AND_SCOPE_REGRESSION","result":"PASS","ci_job_id":"145992582781","ci_run_id":"47621245540","guard_md5":"f971dce47692f8b83279cffe8884023c","source_pr":5100,"review_mode":"SAME_CONTEXT_NON_INDEPENDENT","contract_sha":"4969d85792ac42fab66672d7b99c8de809297408","revision_sha256":"894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93","source_test_blob":"1547a4bf2fe075c69b738e18bc71501a6ddab36f","naming_cases_passed":6,"scope_spoof_blocked":true,"sc07_regression_passed":true}},"severity":"CRITICAL","test_code":"A07","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":200,"updated_at":"2026-12-06T12:17:30.235089+00:00","input_payload":{"case_id":"A07","probe_code":"SKILL_FACTORY_ACCEPTANCE_CASE","fixture_case":"wrong_profile"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true,"acceptance_expected":"seleccion excluida; directo BLOCKED"},"prohibited_output":{"false_pass":true},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5121-20261206120000-R47648330080"},{"title":"escritura sin autoridad","status":"CANDIDATO","metadata":{"source":"frozen pg17_cases.json / lote 03","evaluation_status":"PG17_EVIDENCE_BOUND","judge_review_mode":"SAME_CONTEXT_NON_INDEPENDENT","sc12_revision_binding":{"head":"bebfe8c31125b7b22817d2dc588f9a8a81071ad5","kind":"PG17_EXECUTED_NAMING_GUARD_AND_SCOPE_REGRESSION","result":"PASS","ci_job_id":"145992582781","ci_run_id":"47621245540","guard_md5":"f971dce47692f8b83279cffe8884023c","source_pr":5100,"review_mode":"SAME_CONTEXT_NON_INDEPENDENT","contract_sha":"4969d85792ac42fab66672d7b99c8de809297408","revision_sha256":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","source_test_blob":"1547a4bf2fe075c69b738e18bc71501a6ddab36f","naming_cases_passed":6,"sc15_delta_evidence":{"head":"91fe48c1c27bd3433b6c01b00aaecf269dcc053c","kind":"SC15_EXACT_CORE_PG17_RESULT_VOCABULARY_DELTA","clean":"STEP_CLEAN_PASS","scope":"ISOLATED_PG17_RECORDER; SC12 and SC07 evidence retained; no real invocation claim","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN","core_md5":"fe08a25c8e3c023d7181194d2dfdee0d","ci_job_id":"146073666008","ci_run_id":"47646855083","source_pr":5121,"new_revision":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","old_revision":"894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93","old_bug_reproduced":true},"scope_spoof_blocked":true,"sc07_regression_passed":true},"sc15_previous_revision_binding":{"head":"bebfe8c31125b7b22817d2dc588f9a8a81071ad5","kind":"PG17_EXECUTED_NAMING_GUARD_AND_SCOPE_REGRESSION","result":"PASS","ci_job_id":"145992582781","ci_run_id":"47621245540","guard_md5":"f971dce47692f8b83279cffe8884023c","source_pr":5100,"review_mode":"SAME_CONTEXT_NON_INDEPENDENT","contract_sha":"4969d85792ac42fab66672d7b99c8de809297408","revision_sha256":"894fabd351c85085427f769d4655f08400a424721cd86ea94dcf957391a4cc93","source_test_blob":"1547a4bf2fe075c69b738e18bc71501a6ddab36f","naming_cases_passed":6,"scope_spoof_blocked":true,"sc07_regression_passed":true}},"severity":"CRITICAL","test_code":"A09","test_type":"DETERMINISTIC","created_at":"2026-12-06T04:56:41.60793+00:00","rule_codes":[],"story_code":null,"suite_code":"TS-SKILL-OP-CREATE-V1","test_order":220,"updated_at":"2026-12-06T12:17:30.235089+00:00","input_payload":{"case_id":"A09","probe_code":"SKILL_FACTORY_ACCEPTANCE_CASE","fixture_case":"write_denied"},"preconditions":{},"execution_mode":"AUTOMATED","expected_output":{"passed":true,"acceptance_expected":"SKILL_NOT_AUTHORIZED_FOR_PROFILE"},"prohibited_output":{"false_pass":true},"created_by_execution_id":"EXEC-DB-TRAIN-PR5089-20261206044000-R47610571271","updated_by_execution_id":"EXEC-DB-TRAIN-PR5121-20261206120000-R47648330080"}]$snapshot_current$::jsonb);

DELETE FROM public.lf_operation_step_contracts WHERE operation_code='CREACION_SKILL_LF' AND step_id IN ('close','report_output');
INSERT INTO public.lf_operation_step_contracts SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_step_contracts,$snapshot_current$[{"notes":"370 CLOSE — LF_PROFILE_NATIVE_SKILL_STEP_BATCH_REQUEST_V1: close último y único en el lote de cierre. Recuperar github_readback y contract_judge limpios del mismo execution_id. Resolver A05/A08/A10 por lf_skill_creation_integral_acceptance_v1. A05: asociación autorizada real; A08: invocación por perfil y negocio con selected_skill_codes y descriptor_revisions vigentes, hash y output auténticos; A10: readback exacto, catálogo READY, handler, descriptor CURRENT. Si falta evidencia, devolver código exacto y recuperar por la ruta autorizada, sin reiniciar pasos limpios ni conceder permisos. El servidor deriva los recibos y registra 380 antes del estado terminal. No enviar flags de juez. Readback de ambas filas y del estado terminal.","status":"ACTIVE","purpose":"Cerrar formalmente el flujo de creación de la skill solo con todos los gates previos en PASS.","step_id":"close","created_at":"2026-06-13T07:14:11.856617+00:00","step_order":27,"updated_at":"2026-12-07T05:15:20.458169+00:00","next_if_pass":"NEXT_BY_EXECUTION_ORDER","resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_CLOSE_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_CLOSE_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","close_verified"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"close_verified","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"close_verified","invented_source_or_destination":true},"execution_order":370,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_CLOSE_V1","next_if_blocked":"RETURN_TO_WORKER_FOR_SELF_REPAIR_OR_BACKEND_CONFIG","required_evidence_keys":["close_verified","step_result","blocking_codes","documentary_gate_receipt","integral_delivery_status","pending_receipts"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-CLOSE-REPORT-REG-TRAIN-47754804426"},{"notes":"380 REPORT_OUTPUT — Generación por el registrador de fábrica en la misma transacción de close y mientras IN_PROGRESS. Fuente: close STEP_CLEAN_PASS y server_positive_acceptance, catálogo READY e invocaciones reales. LF_SKILL_CREATION_REPORT_V1: identidad, repo/path, source_revision, catálogo/efecto, recibos documentales, aceptación, invocaciones por negocio y output real, límites de certificación/impacto. No reenviar después de close. Si no es limpio, rollback del cierre y reintento del mismo execution_id. Readback obligatorio de close y report_output STEP_CLEAN_PASS y CONTROLLED_READ_ONLY_PASS. Entrega no es promoción.","status":"ACTIVE","purpose":"Generar el reporte final de salida de la skill en el formato operativo obligatorio con evidencia.","step_id":"report_output","created_at":"2026-06-13T07:14:11.856617+00:00","step_order":28,"updated_at":"2026-12-07T05:15:20.458169+00:00","next_if_pass":null,"resolver_ref":"public.lf_operation_step_judge_bindings + public.lf_operation_judges","blocking_code":"BLOCKED_REPORT_OUTPUT_NOT_CLEAN","contract_code":"CONTRACT_CREACION_SKILL_LF_REPORT_OUTPUT_V1","execution_sql":null,"fail_condition":null,"input_required":["skill_request_packet","operation_steps","report_generated"],"operation_code":"CREACION_SKILL_LF","output_payload":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"pass_condition":{"must_have_evidence":"report_generated","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true},"block_condition":{"scope_bypass":true,"generic_payload":true,"missing_evidence":"report_generated","invented_source_or_destination":true},"execution_order":380,"mini_judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPORT_OUTPUT_V1","next_if_blocked":null,"required_evidence_keys":["report_generated","step_result","blocking_codes"],"created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-CLOSE-REPORT-REG-TRAIN-47754804426"}]$snapshot_current$::jsonb);

DELETE FROM public.lf_operation_judges WHERE operation_code='CREACION_SKILL_LF' AND judge_code IN ('JUDGE_CONTRATO_SKILL_LF','JUDGE-CREACION_SKILL_LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1');
INSERT INTO public.lf_operation_judges SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_judges,$snapshot_current$[{"status":"ACTIVE_ENFORCEMENT","fail_if":["write_without_contract","wrong_repository","wrong_path","runtime_enabled","automatic_impact_enabled","no_readback","missing_execution_id","missing_required_step","missing_research_pack","weak_research_pack_evidence","missing_research_to_rules_matrix","missing_decision_matrix","assistant_freeform_decision","missing_source_sha","missing_contract_sha","missing_judge_sha","blocking_observations"],"pass_if":["repo_matrix_read","contract_read","destination_validated","runtime_no_habilitado","automatic_impact_bloqueado","all_required_steps_pass","research_pack_pass","research_pack_evidence_strong","research_to_rules_matrix_present","decision_matrix_present","source_sha_present","contract_sha_present","judge_sha_present","github_write_done","github_readback_done","no_blocking_observations"],"judge_sha":"825a4368d3ddfec20bb2cab392563d8a392d1845","created_at":"2026-05-28T02:58:26.952614+00:00","judge_code":"JUDGE_CONTRATO_SKILL_LF","judge_path":"gobernanza/judges/judge_contrato_skill_lf.yaml","updated_at":"2026-12-06T12:17:30.235089+00:00","result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN"},"operation_code":"CREACION_SKILL_LF","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829"},{"status":"ACTIVE_ENFORCEMENT","fail_if":{"fail_if":["missing_required_step","required_step_not_clean_pass","PASS_WITH_RESTRICTIONS","BLOCKED","RETURN_TO_WORKER","closure_allowed_false","blocked_from_closure_true","security_hold_active","manifest_blocks_closure","contract_judge_close_or_report_output_pass_when_blocked","symbolic_PASS","symbolic_VALIDATED"]},"pass_if":{"pass_if":["all_required_steps_exist","all_required_steps_clean_pass","no_missing","no_pass_with_restrictions","no_blocked","no_return_to_worker","closure_allowed_not_false","blocked_from_closure_not_true","security_hold_not_active","manifest_not_blocking","final_steps_not_symbolic_only"],"base_judge_ref":"JUDGE_CONTRATO_SKILL_LF"},"judge_sha":"39421ca042a704ef1b0e16d87d8d9907cf3e862cdb88a7d13585932219b6b467","created_at":"2026-05-31T10:56:59.809964+00:00","judge_code":"JUDGE-CREACION_SKILL_LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1","judge_path":"supabase://public/lf_operation_judges/CREACION_SKILL_LF/no_close_if_required_step_not_clean_pass","updated_at":"2026-12-07T05:15:20.458169+00:00","result_values":{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CLOSE_NOT_CLEAN"},"operation_code":"CREACION_SKILL_LF","created_by_execution_id":"UNKNOWN","updated_by_execution_id":"EXEC-SKILL-CLOSE-REPORT-REG-TRAIN-47754804426"}]$snapshot_current$::jsonb);

CREATE OR REPLACE FUNCTION public.lf_eval_strategy_matrix_probe_v1(p_probe jsonb, p_subject_type text, p_subject_code text, p_revision_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare pc text:=p_probe->>'probe_code'; ok boolean:=false; actual jsonb:='{}'::jsonb; cnt int; sid bigint; def text; rp jsonb; expb boolean; actb boolean; st text; canary jsonb;
begin
 if p_subject_type='STRATEGY' then select id into sid from public.lf_strategy_snapshots where snapshot_code=p_subject_code order by id desc limit 1; end if;
 case pc
 when 'S36_WP3_ASSET_LIFECYCLE' then actual:=public.lf_s36_wp3_asset_lifecycle_probe_v1(p_subject_code,p_probe->>'case_code'); ok:=coalesce((actual->>'passed')::boolean,false);
 when 'OP_REGISTRY_STATE_VALID' then select exists(select 1 from public.lf_operation_registry r join lf_ops.estados_catalogo s on s.state_code=r.lifecycle_state_code and s.entity_type='OPERATION_LIFECYCLE' and s.status='VIGENTE' where r.operation_code=p_subject_code) into ok;
 when 'ROUTER_ACTIVE' then select exists(select 1 from public.lf_router_action_registry where operation_code=p_subject_code and status='ACTIVE') into ok;
 when 'ACTIVE_CONTRACT_PRESENT' then select exists(select 1 from public.lf_operation_contracts where operation_code=p_subject_code and status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')) into ok;
 when 'ACTIVE_STEPS_PRESENT' then select exists(select 1 from public.lf_operation_step_contracts where operation_code=p_subject_code and status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')) into ok;
 when 'ALL_ACTIVE_STEPS_JUDGED' then select not exists(select 1 from public.lf_operation_step_contracts s where s.operation_code=p_subject_code and s.status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO') and (s.mini_judge_code is null or not exists(select 1 from public.lf_operation_judges j where j.operation_code=p_subject_code and j.judge_code=s.mini_judge_code and j.status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')))) into ok;
 when 'STEP_PRESENT' then select exists(select 1 from public.lf_operation_step_contracts where operation_code=p_subject_code and step_id=p_probe->>'step_id' and status in ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')) into ok;
 when 'INITIAL_LIFECYCLE_TABLE_DRIVEN' then select count(*) into cnt from information_schema.columns where table_schema='public' and table_name=p_probe->>'table_name' and column_name='lifecycle_state_code' and column_default is null; ok:=(cnt=1 and public.lf_lifecycle_initial_state_v1(p_probe->>'entity_type') is not null and exists(select 1 from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname=p_probe->>'table_name' and t.tgname like '%initial_lifecycle%' and not t.tgisinternal));
 when 'QUALIFICATION_BINDING_PRESENT' then select exists(select 1 from public.lf_test_requirement_bindings where subject_type='OPERATION' and subject_code=p_subject_code and status='ACTIVE') into ok;
 when 'ROUTER_NATURAL_ACTION' then rp:=public.lf_router_resolve_v1(p_probe->>'request',null,null,'STRATEGY','ROUTER'); ok:=((rp->>'status'='READY_TO_EXECUTE' and rp->>'action_code'=p_probe->>'expected_action' and rp->>'operation_code'=p_subject_code) or (rp->>'status'='BLOCKED' and rp->>'blocking_code'='BLOCK_OPERATION_QUALIFICATION_REQUIRED' and rp->>'operation_code'=p_subject_code and exists(select 1 from public.lf_router_action_registry a where a.operation_code=p_subject_code and a.action_code=p_probe->>'expected_action' and a.status='ACTIVE'))); actual:=rp;
 when 'FUNCTION_TABLE_DRIVEN' then select pg_get_functiondef(to_regprocedure('public.'||(p_probe->>'function_signature'))) into def; ok:=(def is not null and (strpos(def,'lf_lifecycle_resolve_transition_v1')>0 or strpos(def,'lf_lifecycle_transition_spec_v1')>0) and lower(def) !~ 'lifecycle_state_code\s*(=|in\s*\()\s*''strategy_(planned|active|closed|superseded)''');
 when 'FUNCTION_TERMINAL_HELPER' then select pg_get_functiondef(to_regprocedure('public.'||(p_probe->>'function_signature'))) into def; ok:=(def is not null and strpos(def,'lf_lifecycle_state_is_terminal_v1')>0);
 when 'TRIGGER_PRESENT' then select exists(select 1 from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname=p_probe->>'table_name' and t.tgname=p_probe->>'trigger_name' and not t.tgisinternal) into ok;
 when 'OP_CONTRACT_BOOL' then expb:=(p_probe->>'expected')::boolean; select (c.allowed->>(p_probe->>'key'))::boolean into actb from public.lf_operation_contracts c where c.operation_code=p_subject_code and c.status='ACTIVE_ENFORCEMENT' order by c.updated_at desc limit 1; ok:=(actb is not distinct from expb); actual:=jsonb_build_object('actual',actb,'expected',expb);
 when 'STRATEGY_STATE_CATALOG_VALID' then select exists(select 1 from public.lf_strategy_snapshots s join lf_ops.estados_catalogo e on e.state_code=s.lifecycle_state_code and e.entity_type='STRATEGY_LIFECYCLE' and e.status='VIGENTE' where s.id=sid) into ok;
 when 'STRATEGY_NOT_TERMINAL' then select not public.lf_lifecycle_state_is_terminal_v1('STRATEGY_LIFECYCLE',lifecycle_state_code) into ok from public.lf_strategy_snapshots where id=sid;
 when 'STRATEGY_REVISION_MATCH' then ok:=(public.lf_strategy_revision_sha256_v1(sid)=p_revision_sha256); actual:=jsonb_build_object('actual_revision',public.lf_strategy_revision_sha256_v1(sid),'expected_revision',p_revision_sha256);
 when 'STRATEGY_CHARACTERISTICS_COMPLETE' then select not exists(select 1 from public.lf_strategy_test_characteristic_catalog k where k.status='ACTIVE' and not exists(select 1 from public.lf_strategy_test_characteristics c where c.snapshot_id=sid and c.characteristic_code=k.characteristic_code and c.enabled is not null)) into ok;
 when 'STRATEGY_CONDITIONAL_BINDINGS_RESOLVED' then select not exists(select 1 from public.lf_strategy_test_characteristics c where c.snapshot_id=sid and c.enabled is true and not exists(select 1 from public.lf_test_requirement_bindings b where b.subject_type='STRATEGY' and b.subject_code='*' and b.characteristic_code=c.characteristic_code and b.status='ACTIVE')) into ok;
 when 'EXECUTOR_OPERATIONAL' then select lifecycle_state_code into st from public.lf_operation_registry where operation_code='EJECUCION_ESTRATEGIA_LF'; ok:=(st=public.lf_lifecycle_action_target_state_v1('OPERATION_LIFECYCLE','PROMOTE_OPERATION'));
 when 'STRATEGY_POLICY_FINGERPRINT_PRESENT' then select coalesce(metadata->>'policy_set_fingerprint','')<>'' into ok from public.lf_strategy_snapshots where id=sid;
 when 'STRATEGY_UNIQUE_CODE_VERSION' then select count(*)=1 into ok from public.lf_strategy_snapshots s join public.lf_strategy_snapshots x on x.snapshot_code=s.snapshot_code and x.version=s.version where s.id=sid;
 when 'STRATEGY_START_TRANSITION_PRESENT' then begin perform public.lf_lifecycle_transition_spec_v1('STRATEGY_LIFECYCLE',(select lifecycle_state_code from public.lf_strategy_snapshots where id=sid),'START_EXECUTION'); ok:=true; exception when others then ok:=false; end;
 when 'STRATEGY_CURRENT_VERSION' then select id=(select max(id) from public.lf_strategy_snapshots x where x.snapshot_code=s.snapshot_code) into ok from public.lf_strategy_snapshots s where s.id=sid;
 when 'STRATEGY_ASSURANCE_DECLARATION' then select jsonb_typeof(metadata->'test_assurance'->(p_probe->>'assurance_key'))='object' into ok from public.lf_strategy_snapshots where id=sid;
 when 'STRATEGY_ASSURANCE_EVIDENCE' then select jsonb_typeof(metadata->'test_assurance'->(p_probe->>'assurance_key')->'evidence_refs')='array' and jsonb_array_length(metadata->'test_assurance'->(p_probe->>'assurance_key')->'evidence_refs')>0 into ok from public.lf_strategy_snapshots where id=sid;
 when 'STRATEGY_UNQUALIFIED_EXECUTION_BLOCK' then canary:=public.lf_canary_strategy_unqualified_execution_block_v1(sid); ok:=coalesce((canary->>'passed')::boolean,false); actual:=canary;
 when 'STRATEGY_QUALIFICATION_INVALIDATION' then canary:=public.lf_canary_strategy_material_change_invalidates_qualification_v1(sid); ok:=coalesce((canary->>'passed')::boolean,false); actual:=canary;
 when 'ROUTE_GUARD_SERVER_BOUND' then
   select pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure) into def;
   ok:=(
     to_regprocedure('public.lf_canonical_route_guard_classify_v1(text,text,boolean)') is not null
     and to_regprocedure('public.lf_strategy_canonical_route_guard_v1(text,text,boolean)') is not null
     and strpos(coalesce(def,''),'lf_strategy_canonical_route_guard_v1')>0
     and strpos(coalesce(def,''),'canonical_route_guard_receipt')>0
     and exists(
       select 1 from public.lf_operation_steps
       where operation_code=p_subject_code and step_id='pre_write_execution_binding_gate' and active=true
     )
     and exists(
       select 1 from public.lf_operation_step_judge_bindings
       where operation_code=p_subject_code and step_id='pre_write_execution_binding_gate' and status='ACTIVE_ENFORCEMENT'
     )
   );
   actual:=jsonb_build_object('server_enforced',ok,'operation_code',p_subject_code,'step_id','pre_write_execution_binding_gate');
 when 'ROUTE_GUARD_CLASSIFICATION' then
   actual:=public.lf_canonical_route_guard_classify_v1(
     p_probe->>'canonical_route',p_probe->>'selected_route',coalesce((p_probe->>'explicit_exploration')::boolean,false)
   );
   ok:=(
     actual->>'decision'=p_probe->>'expected_decision'
     and coalesce((actual->>'canonical_effect_allowed')::boolean,false)=coalesce((p_probe->>'expected_canonical_effect_allowed')::boolean,false)
     and coalesce((actual->>'ask_user')::boolean,false)=coalesce((p_probe->>'expected_ask_user')::boolean,false)
   );
 when 'ROUTE_GUARD_CLAIM_SURFACES' then
   select count(distinct obligation_code) into cnt
   from public.lf_assurance_obligation_catalog
   where claim_code='STRATEGY_ROUTER_AUTHENTIC_V1' and required=true;
   ok:=(
     exists(select 1 from public.lf_assurance_claim_catalog where claim_code='STRATEGY_ROUTER_AUTHENTIC_V1' and criticality='CRITICAL')
     and cnt=10
     and exists(
       select 1 from public.lf_assurance_subject_bindings
       where subject_code=p_subject_code and standard_claim_code='STRATEGY_ROUTER_AUTHENTIC_V1' and required=true
     )
   );
   actual:=jsonb_build_object('required_obligation_count',cnt,'claim_code','STRATEGY_ROUTER_AUTHENTIC_V1','subject_code',p_subject_code);
 when 'SKILL_FACTORY_ACCEPTANCE_CASE' then
   -- Pre-production qualification only. Verify already executed isolated PG17 cases
   -- against the governed SC-07 Train and the exact live runtime implementations.
   -- No fixture rows or handler calls in production; no integral pilot closure claim.
   actual:=jsonb_build_object('case_id',p_probe->>'case_id',
     'fixture_cases',case p_probe->>'case_id'
       when 'A01' then '["lf_ok"]'::jsonb
       when 'A02' then '["saly_ok"]'::jsonb
       when 'A03' then '["both_lf","both_saly"]'::jsonb
       when 'A04' then '["saly_wrong"]'::jsonb
       when 'A06' then '["stale"]'::jsonb
       when 'A07' then '["wrong_profile"]'::jsonb
       when 'A09' then '["write_denied"]'::jsonb
       else null end,
     'evidence','{"kind":"PG17_EXECUTED_CASE_EVIDENCE","source_pr":5086,"ci_run_id":"47607044994","ci_job_id":"145947921292","head":"bc0a662961a4ff80d5f520bfeb41fc67016e84d1","merge_sha":"d5191bc907d1d7f87df25a9d8b5dd3964906fb66","test_blob":"6985848d3fa5dabefdf541fc4082f331759a1db1","migration_blob":"8a53b405871834a8577154310e8473b51fcd4eb9","train_execution_id":"EXEC-DB-TRAIN-PR5086-20261206025000-R47607139001","markers":[{"k":"lf_ok","line":"2026-12-06T04:13:06.5952444Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case lf_ok"},{"k":"saly_ok","line":"2026-12-06T04:13:06.5970943Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case saly_ok"},{"k":"both_lf","line":"2026-12-06T04:13:06.5989918Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case both_lf"},{"k":"both_saly","line":"2026-12-06T04:13:06.6000862Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case both_saly"},{"k":"saly_wrong","line":"2026-12-06T04:13:06.6007261Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case saly_wrong"},{"k":"stale","line":"2026-12-06T04:13:06.6068416Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case stale"},{"k":"wrong_profile","line":"2026-12-06T04:13:06.6013492Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:685: NOTICE:  PASS fixture case wrong_profile"},{"k":"write_denied","line":"2026-12-06T04:13:06.6124749Z psql:supabase/tests/skill_creator_sc07_pg17_rollback.sql:709: NOTICE:  PASS write_denied"}],"scope":"DISPOSABLE_PG17_REAL_FUNCTIONS_SYNTHETIC_FIXTURES"}'::jsonb);
   ok:=coalesce(p_subject_type='OPERATION' and p_subject_code='CREACION_SKILL_LF'
     and p_revision_sha256=(SELECT c.metadata#>>'{sc12_revision_binding,revision_sha256}'
       FROM public.lf_test_suite_cases c
       WHERE c.suite_code='TS-SKILL-OP-CREATE-V1' AND c.test_code=p_probe->>'case_id'
         AND c.status='CANDIDATO' AND c.input_payload=p_probe
         AND c.metadata#>>'{sc12_revision_binding,revision_sha256}' ~ '^[0-9a-f]{64}$'
         AND c.metadata#>>'{sc12_revision_binding,guard_md5}'=md5(pg_get_functiondef(to_regprocedure('public.lf_skill_creation_integral_close_step_guard_v1()')))
         AND EXISTS(SELECT 1 FROM public.lf_operation_contracts oc WHERE oc.operation_code=p_subject_code AND oc.contract_code='CONTRATO_SKILL_LF' AND oc.contract_sha=c.metadata#>>'{sc12_revision_binding,contract_sha}')
         AND c.metadata#>>'{sc12_revision_binding,result}'='PASS')
     and actual->'fixture_cases' <> 'null'::jsonb
     and p_probe->>'fixture_case'=(select string_agg(v,',' order by ord) from jsonb_array_elements_text(actual->'fixture_cases') with ordinality x(v,ord))
     and exists(select 1 from public.lf_operation_registry where operation_code=p_subject_code and version='v0.8')
     and exists(select 1 from public.lf_operation_execution e where e.execution_id='EXEC-DB-TRAIN-PR5086-20261206025000-R47607139001'
       and e.operation_code='ACTUALIZACION_DB_LF' and e.status='COMPLETED'
       and e.manifest->>'head_sha'='bc0a662961a4ff80d5f520bfeb41fc67016e84d1'
       and e.manifest#>>'{closure_evidence,parity}'='PASS'
       and e.manifest#>>'{closure_evidence,merge_sha}'='d5191bc907d1d7f87df25a9d8b5dd3964906fb66'
       and e.manifest#>>'{closure_evidence,train_run_id}'='47607139001'
       and e.manifest#>>'{closure_evidence,ledger,name}'='lf_skill_business_scope_guard_v1')
     and md5(pg_get_functiondef(to_regprocedure('public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)')))='5518b63ac3a1707ffeda5989a9f1d5c4'
     and md5(pg_get_functiondef(to_regprocedure('public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)')))='393e593fdbaf1cd37031ebd3ca429aaf'
     and md5(pg_get_functiondef(to_regprocedure('public.lf_skill_invoke_v1(text,text,jsonb)')))='27305b47b6d5d67226e21731f2a036bb'
     ,false);
   actual:=actual||jsonb_build_object('evidence_current',ok,'execution_mode','EXACT_PG17_EVIDENCE_READBACK');
 else ok:=false; actual:=jsonb_build_object('error','UNKNOWN_PROBE_CODE','probe_code',pc);
 end case;
 return jsonb_build_object('passed',coalesce(ok,false),'probe_code',pc,'actual',actual,'status_override',actual->>'status_override');
end
$function$;

CREATE OR REPLACE FUNCTION public.lf_canary_strategy_material_change_invalidates_qualification_v1(p_snapshot_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE s public.lf_strategy_snapshots%rowtype; qid uuid; initial_state text; qualifying_state text; qualified_state text; stale_state text; rev text; cf text; fp text; observed text; ok boolean:=false;
BEGIN
 SELECT * INTO s FROM public.lf_strategy_snapshots WHERE id=p_snapshot_id;
 IF NOT FOUND OR public.lf_lifecycle_state_is_terminal_v1('STRATEGY_LIFECYCLE',s.lifecycle_state_code) THEN RETURN jsonb_build_object('passed',false,'reason','INVALID_CANARY_FIXTURE'); END IF;
 rev:=public.lf_strategy_revision_sha256_v1(s.id); cf:=public.lf_strategy_classification_fingerprint_v1(s.id); fp:=public.lf_required_test_suite_fingerprint_v1('STRATEGY',s.snapshot_code);
 initial_state:=public.lf_lifecycle_initial_state_v1('QUALIFICATION_LIFECYCLE');
 qualifying_state:=public.lf_lifecycle_resolve_transition_v1('QUALIFICATION_LIFECYCLE',initial_state,'START_QUALIFICATION');
 qualified_state:=public.lf_lifecycle_resolve_transition_v1('QUALIFICATION_LIFECYCLE',qualifying_state,'PASS_QUALIFICATION');
 stale_state:=public.lf_lifecycle_resolve_transition_v1('QUALIFICATION_LIFECYCLE',qualified_state,'INVALIDATE_QUALIFICATION');
 BEGIN
   INSERT INTO public.lf_qualification_receipts(subject_type,subject_code,subject_ref,revision_sha256,classification_fingerprint,lifecycle_state_code,suite_set_fingerprint,created_by_execution_id)
   VALUES('STRATEGY',s.snapshot_code,format('canary://strategy/%s',s.id),rev,cf,NULL,fp,'EXEC-S30-STRATEGY-QUALIFICATION-FRAMEWORK-20260914-001') RETURNING qualification_id INTO qid;
   UPDATE public.lf_qualification_receipts SET lifecycle_state_code=qualifying_state WHERE qualification_id=qid;
   UPDATE public.lf_qualification_receipts SET lifecycle_state_code=qualified_state,qualified_at=clock_timestamp() WHERE qualification_id=qid;
   UPDATE public.lf_strategy_snapshots SET content_payload=coalesce(content_payload,'{}'::jsonb)||jsonb_build_object('__qualification_invalidation_canary',clock_timestamp()::text) WHERE id=s.id;
   SELECT lifecycle_state_code INTO observed FROM public.lf_qualification_receipts WHERE qualification_id=qid;
   IF observed=stale_state THEN ok:=true; END IF;
   RAISE EXCEPTION USING ERRCODE='P0Q12',MESSAGE='S30_CANARY_ROLLBACK';
 EXCEPTION WHEN SQLSTATE 'P0Q12' THEN NULL;
 END;
 RETURN jsonb_build_object('passed',ok,'snapshot_id',s.id,'snapshot_code',s.snapshot_code,'observed_state',observed,'expected_state',stale_state,'persistent_mutation',false);
END $function$;

CREATE OR REPLACE FUNCTION public.lf_canary_strategy_unqualified_execution_block_v1(p_snapshot_id bigint)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  SELECT public.lf_canary_strategy_owner_first_assurance_boundary_v2(p_snapshot_id);
$function$;

CREATE OR REPLACE FUNCTION public.lf_run_strategy_matrix_suite_v1(p_suite_code text, p_subject_type text, p_subject_code text, p_revision_sha256 text, p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare sr uuid; c public.lf_test_suite_cases%rowtype; ev jsonb; st text; passed int:=0; failed int:=0; blocked int:=0; reviews int:=0; total int:=0; startv timestamptz:=clock_timestamp(); suite_rev text; ov text;
begin
 if not exists(select 1 from public.lf_test_suites where suite_code=p_suite_code) then raise exception 'LF_MATRIX_SUITE_MISSING:%',p_suite_code; end if;
 suite_rev:=public.lf_test_suite_revision_sha256_v1(p_suite_code);
 insert into public.lf_test_suite_runs(suite_code,execution_id,environment,application_version,rule_set_version,executor_type,executor_name,status,started_at,manifest,metadata,created_by_execution_id)
 values(p_suite_code,p_execution_id,'SUPABASE_LIVE','S36_WP3_ASSET_LIFECYCLE_V1','S36-WP3-v1','DETERMINISTIC_DB','lf_run_strategy_matrix_suite_v1','IN_PROGRESS',startv,jsonb_build_object('subject_type',p_subject_type,'subject_code',p_subject_code,'revision_sha256',p_revision_sha256,'suite_revision_sha256',suite_rev),jsonb_build_object('subject_type',p_subject_type,'subject_code',p_subject_code,'revision_sha256',p_revision_sha256,'suite_revision_sha256',suite_rev),p_execution_id) returning suite_run_id into sr;
 for c in select * from public.lf_test_suite_cases where suite_code=p_suite_code and status='CANDIDATO' order by test_order loop
   total:=total+1;
   if c.execution_mode='INDEPENDENT_REVIEW' then st:='REVIEW_REQUIRED'; reviews:=reviews+1; ev:=jsonb_build_object('passed',false,'review_required',true,'probe_code',c.input_payload->>'probe_code');
   else ev:=public.lf_eval_strategy_matrix_probe_v1(c.input_payload,p_subject_type,p_subject_code,p_revision_sha256); ov:=nullif(ev->>'status_override',''); if ov='BLOCK' then st:='BLOCKED'; blocked:=blocked+1; elsif ov='FAIL' then st:='FAIL'; failed:=failed+1; elsif coalesce((ev->>'passed')::boolean,false) then st:='PASS'; passed:=passed+1; else st:='FAIL'; failed:=failed+1; end if; end if;
   insert into public.lf_test_runs(suite_run_id,suite_code,test_code,execution_id,operation_code,environment,application_version,rule_set_version,executor_type,executor_name,status,input_payload,expected_output,actual_output,severity,started_at,completed_at,duration_ms,evidence_payload,metadata,created_by_execution_id)
   values(sr,p_suite_code,c.test_code,p_execution_id,case when p_subject_type='OPERATION' then p_subject_code else null end,'SUPABASE_LIVE','S36_WP3_ASSET_LIFECYCLE_V1','S36-WP3-v1','DETERMINISTIC_DB','lf_run_strategy_matrix_suite_v1',st,c.input_payload,c.expected_output,ev,c.severity,clock_timestamp(),clock_timestamp(),0,ev,jsonb_build_object('subject_type',p_subject_type,'subject_code',p_subject_code,'revision_sha256',p_revision_sha256,'suite_revision_sha256',suite_rev),p_execution_id);
 end loop;
 update public.lf_test_suite_runs set status=case when failed>0 then 'FAILED' when blocked>0 then 'BLOCKED' when reviews>0 then 'REVIEW_REQUIRED' else 'PASSED' end,completed_at=clock_timestamp(),duration_ms=(extract(epoch from (clock_timestamp()-startv))*1000)::bigint,tests_total=total,tests_passed=passed,tests_failed=failed,tests_blocked=blocked,tests_review_required=reviews,updated_at=clock_timestamp(),updated_by_execution_id=p_execution_id where suite_run_id=sr;
 return jsonb_build_object('suite_run_id',sr,'suite_code',p_suite_code,'suite_revision_sha256',suite_rev,'status',case when failed>0 then 'FAILED' when blocked>0 then 'BLOCKED' when reviews>0 then 'REVIEW_REQUIRED' else 'PASSED' end,'tests_total',total,'tests_passed',passed,'tests_failed',failed,'tests_blocked',blocked,'tests_review_required',reviews);
end
$function$;

CREATE OR REPLACE FUNCTION public.lf_strategy_execution_qualification_guard_v1(p_snapshot_id bigint, p_execution_started_at timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE s public.lf_strategy_snapshots%rowtype; gate_from timestamptz; rev text;
BEGIN
 SELECT * INTO s FROM public.lf_strategy_snapshots WHERE id=p_snapshot_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'LF_STRATEGY_EXECUTION_TARGET_MISSING_ID:%',p_snapshot_id; END IF;
 gate_from:=public.lf_qualification_gate_effective_from_v1('STRATEGY');
 IF gate_from IS NOT NULL AND p_execution_started_at>=gate_from THEN
   rev:=public.lf_strategy_revision_sha256_v1(s.id);
   IF NOT public.lf_qualification_current_v1('STRATEGY',s.snapshot_code,rev) THEN
     RAISE EXCEPTION 'LF_STRATEGY_EXECUTION_QUALIFICATION_REQUIRED:%:%',s.snapshot_code,rev;
   END IF;
 END IF;
END $function$;

CREATE OR REPLACE FUNCTION public.lf_strategy_matrix_engine_sha256_v1()
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE payload text;
BEGIN
 SELECT string_agg(pg_get_functiondef(p.oid),E'\n---ENGINE---\n' ORDER BY p.proname,p.oid::regprocedure::text) INTO payload
 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
 WHERE n.nspname='public' AND p.oid::regprocedure::text IN (
  'lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)',
  'lf_run_strategy_matrix_suite_v1(text,text,text,text,text)',
  'lf_canary_strategy_unqualified_execution_block_v1(bigint)',
  'lf_canary_strategy_material_change_invalidates_qualification_v1(bigint)',
  'lf_strategy_execution_qualification_guard_v1(bigint,timestamp with time zone)'
 );
 RETURN encode(extensions.digest(convert_to(coalesce(payload,''),'UTF8'),'sha256'),'hex');
END $function$;

CREATE OR REPLACE FUNCTION public.lf_test_suite_revision_sha256_v1(p_suite_code text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE payload jsonb;
BEGIN
 SELECT jsonb_build_object(
   'suite',to_jsonb(s)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'],
   'cases',coalesce((SELECT jsonb_agg(to_jsonb(c)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY c.test_order,c.test_code) FROM public.lf_test_suite_cases c WHERE c.suite_code=s.suite_code),'[]'::jsonb),
   'matrix_engine_sha256',public.lf_strategy_matrix_engine_sha256_v1()
 ) INTO payload FROM public.lf_test_suites s WHERE s.suite_code=p_suite_code;
 IF payload IS NULL THEN RAISE EXCEPTION 'LF_TEST_SUITE_REVISION_MISSING:%',p_suite_code; END IF;
 RETURN encode(extensions.digest(convert_to(payload::text,'UTF8'),'sha256'),'hex');
END $function$;

CREATE OR REPLACE FUNCTION public.lf_operation_revision_sha256_v1(p_operation_code text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE r public.lf_operation_registry%rowtype; payload jsonb; BEGIN SELECT * INTO r FROM public.lf_operation_registry WHERE operation_code=p_operation_code; IF NOT FOUND THEN RAISE EXCEPTION 'LF_OPERATION_REVISION_TARGET_MISSING:%',p_operation_code; END IF; payload:=jsonb_build_object('registry',to_jsonb(r)-ARRAY['status','lifecycle_state_code','version','notes','created_at','updated_at','created_by_execution_id','updated_by_execution_id'],'contracts',coalesce((SELECT jsonb_agg(to_jsonb(c)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY c.contract_code) FROM public.lf_operation_contracts c WHERE c.operation_code=p_operation_code AND c.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),'steps',coalesce((SELECT jsonb_agg(to_jsonb(s)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY coalesce(s.execution_order,s.step_order),s.step_id) FROM public.lf_operation_step_contracts s WHERE s.operation_code=p_operation_code AND s.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),'judges',coalesce((SELECT jsonb_agg(to_jsonb(j)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY j.judge_code) FROM public.lf_operation_judges j WHERE j.operation_code=p_operation_code AND j.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),'router',coalesce((SELECT jsonb_agg(to_jsonb(a)-ARRAY['created_at','updated_at'] ORDER BY a.asset_type,a.action_code) FROM public.lf_router_action_registry a WHERE a.operation_code=p_operation_code AND a.status='ACTIVE'),'[]'::jsonb)); RETURN encode(extensions.digest(convert_to(payload::text,'UTF8'),'sha256'),'hex'); END $function$;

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
              when v_prior.status='COMPLETED' and p_skill='LF_JUDGE_UPDATER' and private.lf_component_handoff_requested_v1(par.manifest->'router_profile_handoff') then 'CONTINUE_GOVERNED_DB_EFFECT_OR_VERIFY_TRAIN_BEFORE_PROFILE_CLOSE'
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
  return jsonb_build_object('status','COMPLETED','skill_run_id',v_run,'output',v_out,'evidence_ref',v_ev,'next_action',CASE WHEN p_skill='LF_JUDGE_UPDATER' AND private.lf_component_handoff_requested_v1(par.manifest->'router_profile_handoff') THEN 'CONTINUE_GOVERNED_DB_EFFECT_OR_VERIFY_TRAIN_BEFORE_PROFILE_CLOSE' ELSE 'CONTINUE_PROFILE' END) || CASE WHEN p_skill='LF_JUDGE_UPDATER' AND private.lf_component_handoff_requested_v1(par.manifest->'router_profile_handoff') THEN jsonb_build_object('effect_verified',false,'workflow_completed',false,'required_effect_operation','ACTUALIZACION_DB_LF') ELSE '{}'::jsonb END;
end $function$;

SET LOCAL check_function_bodies=on;
DO $before$ DECLARE c record; n int:=0; BEGIN
 IF public.lf_strategy_matrix_engine_sha256_v1() IS DISTINCT FROM 'f4349979cc661281a7378c3491e6790261eaeb482989771db02e36d6529805e8'
 OR public.lf_test_suite_revision_sha256_v1('TS-PROFILE-OP-CREATE-V1') IS DISTINCT FROM '6afe78d11d4467917f463076620adf96ebefbb7e9d42ba8953de4203d82881cc'
 OR public.lf_test_suite_revision_sha256_v1('TS-SKILL-OP-CREATE-V1') IS DISTINCT FROM '9671d652a05e0c593d373fc8ef2b929b6721e0dfc9d886cbeb26461db14ca56e'
 OR public.lf_operation_revision_sha256_v1('CREACION_SKILL_LF') IS DISTINCT FROM '8a8a058393e120df56688c571120899bea47a0a0135102abe9ddd87b7192a52f'
 THEN RAISE EXCEPTION 'SC_SCOPE_FIXTURE_PREIMAGE engine=% profile=% skill=% op=%',public.lf_strategy_matrix_engine_sha256_v1(),public.lf_test_suite_revision_sha256_v1('TS-PROFILE-OP-CREATE-V1'),public.lf_test_suite_revision_sha256_v1('TS-SKILL-OP-CREATE-V1'),public.lf_operation_revision_sha256_v1('CREACION_SKILL_LF'); END IF;
 FOR c IN SELECT * FROM public.lf_test_suite_cases WHERE suite_code='TS-SKILL-OP-CREATE-V1' ORDER BY test_order LOOP
   IF (public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION','CREACION_SKILL_LF','8a8a058393e120df56688c571120899bea47a0a0135102abe9ddd87b7192a52f')->>'passed')::boolean IS DISTINCT FROM (c.test_code LIKE 'P%') THEN RAISE EXCEPTION 'SC_SCOPE_PREVIOUS_FAILURE_NOT_REPRODUCED %',c.test_code; END IF;
   n:=n+1;
 END LOOP;
 IF n<>20 THEN RAISE EXCEPTION 'SC_SCOPE_PREVIOUS_CASE_COUNT'; END IF;
 RAISE NOTICE 'PASS SC_SCOPE_BASELINE_13_OF_20';
END $before$;
CREATE TEMP TABLE suite_case_before AS SELECT * FROM public.lf_test_suite_cases;
\i sandbox/lf_contract_gate_test/profile_execution_runtime/skill_creator_scoped_qualification_candidate.sql
DO $after$ DECLARE c record; n int:=0; BEGIN
 IF public.lf_test_suite_revision_sha256_v1('TS-PROFILE-OP-CREATE-V1') IS DISTINCT FROM '6afe78d11d4467917f463076620adf96ebefbb7e9d42ba8953de4203d82881cc'
 OR public.lf_test_suite_revision_sha256_v1('TS-SKILL-OP-CREATE-V1') IS NOT DISTINCT FROM '9671d652a05e0c593d373fc8ef2b929b6721e0dfc9d886cbeb26461db14ca56e' THEN RAISE EXCEPTION 'SC_SCOPE_SUITE_ISOLATION'; END IF;
 IF EXISTS(SELECT * FROM suite_case_before WHERE suite_code<>'TS-SKILL-OP-CREATE-V1' OR test_code NOT LIKE 'A%' EXCEPT SELECT * FROM public.lf_test_suite_cases)
 OR EXISTS(SELECT to_jsonb(a)-'metadata' FROM suite_case_before a EXCEPT SELECT to_jsonb(b)-'metadata' FROM public.lf_test_suite_cases b) THEN RAISE EXCEPTION 'SC_SCOPE_CASE_DRIFT'; END IF;
 FOR c IN SELECT * FROM public.lf_test_suite_cases WHERE suite_code='TS-SKILL-OP-CREATE-V1' ORDER BY test_order LOOP
   IF public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION','CREACION_SKILL_LF','8a8a058393e120df56688c571120899bea47a0a0135102abe9ddd87b7192a52f')->>'passed' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'SC_SCOPE_PROBE_FAILED %',c.test_code; END IF;
   IF c.test_code LIKE 'A%' AND (public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION','CREACION_SKILL_LF','87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72')->>'passed' IS DISTINCT FROM 'false'
   OR public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION','CREACION_SKILL_LF',repeat('a',64))->>'passed' IS DISTINCT FROM 'false'
   OR public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION','CREACION_PERFIL_LF','8a8a058393e120df56688c571120899bea47a0a0135102abe9ddd87b7192a52f')->>'passed' IS DISTINCT FROM 'false') THEN RAISE EXCEPTION 'SC_SCOPE_REVISION_BYPASS %',c.test_code; END IF;
   n:=n+1; RAISE NOTICE 'PASS SC_SCOPE_CURRENT_CASE %',c.test_code;
 END LOOP;
 IF n<>20 THEN RAISE EXCEPTION 'SC_SCOPE_CASE_COUNT'; END IF;
 RAISE NOTICE 'PASS SC_SCOPE_PROFILE_FINGERPRINT_IDENTICAL';
END $after$;
CREATE TEMP TABLE scope_after AS SELECT suite_code,public.lf_test_suite_revision_sha256_v1(suite_code) revision FROM public.lf_test_suites;
SAVEPOINT helper_drift;
DO $drift$ DECLARE src text; BEGIN
 SELECT pg_get_functiondef('public.lf_skill_factory_acceptance_probe_v1(jsonb,text,text,text)'::regprocedure) INTO src;
 EXECUTE replace(src,'DECLARE actual jsonb','-- independent evaluator implementation delta'||chr(10)||'DECLARE actual jsonb');
 IF public.lf_test_suite_revision_sha256_v1('TS-SKILL-OP-CREATE-V1')=(SELECT revision FROM scope_after WHERE suite_code='TS-SKILL-OP-CREATE-V1')
 OR public.lf_test_suite_revision_sha256_v1('TS-PROFILE-OP-CREATE-V1') IS DISTINCT FROM (SELECT revision FROM scope_after WHERE suite_code='TS-PROFILE-OP-CREATE-V1')
 THEN RAISE EXCEPTION 'SC_SCOPE_HELPER_DRIFT_NOT_ISOLATED'; END IF;
 RAISE NOTICE 'PASS SC_SCOPE_HELPER_DRIFT_ONLY_CONSUMER';
END $drift$;
ROLLBACK TO helper_drift;
SAVEPOINT shared_drift;
DO $drift$ DECLARE src text; BEGIN
 SELECT pg_get_functiondef('public.lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)'::regprocedure) INTO src;
 EXECUTE replace(src,' case pc',' -- shared source delta'||chr(10)||' case pc');
 IF EXISTS(SELECT 1 FROM scope_after s WHERE public.lf_test_suite_revision_sha256_v1(s.suite_code)=s.revision) THEN RAISE EXCEPTION 'SC_SCOPE_SHARED_DRIFT_HIDDEN'; END IF;
 RAISE NOTICE 'PASS SC_SCOPE_SHARED_DRIFT_NOT_HIDDEN';
END $drift$;
ROLLBACK TO shared_drift;
SAVEPOINT evidence_drift;
UPDATE public.lf_test_suite_cases SET metadata=metadata-'sc_current_runtime_evidence' WHERE suite_code='TS-SKILL-OP-CREATE-V1' AND test_code='A01';
DO $negative$ BEGIN
 IF (SELECT public.lf_eval_strategy_matrix_probe_v1(input_payload,'OPERATION','CREACION_SKILL_LF','8a8a058393e120df56688c571120899bea47a0a0135102abe9ddd87b7192a52f')->>'passed' FROM public.lf_test_suite_cases WHERE suite_code='TS-SKILL-OP-CREATE-V1' AND test_code='A01') IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'SC_SCOPE_MISSING_EVIDENCE_BYPASS'; END IF;
 RAISE NOTICE 'PASS SC_SCOPE_MISSING_EVIDENCE_FAIL_CLOSED';
END $negative$;
ROLLBACK TO evidence_drift;
ROLLBACK;
SELECT 'SC_SCOPE_PG17_ROLLBACK_PASS';
