"""Replay exact SC15 baseline, then SC17 binding and requalification probes in isolated PG17.
No production credentials and no synthetic live qualification receipt.
"""
from pathlib import Path
base=Path('.lf_ci/skill_creator_sc15_pg17');base.mkdir(parents=True,exist_ok=True)
sc15=Path('supabase/migrations/20261206120000_lf_skill_creation_sc15_contract_judge_results_v1.sql').read_text()
def extract(src,tag):
    a='-- '+tag+'_BEGIN\n';b='-- '+tag+'_END'
    assert src.count(a)==src.count(b)==1,tag
    return src.split(a)[1].split(b)[0]
(base/'judge_only.sql').write_text(sc15.split('-- SC15_REQUALIFICATION_BEGIN')[0])
(base/'requal_rebind.sql').write_text("DO $test$ DECLARE tr record; n int; BEGIN SELECT 'FIXTURE-SC15-TRAIN'::text execution_id INTO tr;\n"+extract(sc15,'SC15_REBIND')+"\nGET DIAGNOSTICS n=ROW_COUNT; IF n<>7 THEN RAISE EXCEPTION 'SC15_TEST_REBIND_COUNT'; END IF; END $test$;\n")
(base/'requal_probes.sql').write_text("DO $test$ DECLARE n int; c record; BEGIN\n"+extract(sc15,'SC15_PROBE_CHECK')+"\nEND $test$;\n")
paths=list(Path('supabase/migrations').glob('*_lf_skill_creation_sc17_v27_discovery_v1.sql'))
assert len(paths)==1,'SC17_MIGRATION_CARDINALITY'
src=paths[0].read_text()
fix=Path('supabase/tests/skill_creator_sc15_requalification_pg17_rollback.sql').read_text()
assert fix.count("ROLLBACK;\nSELECT 'SC15_REQUAL_PG17_ROLLBACK_PASS';")==1
tail=r"""
INSERT INTO public.lf_operation_step_judge_bindings SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_step_judge_bindings,$sc17_snapshot$[{"status":"ACTIVE_ENFORCEMENT","step_id":"repo_inventory_full","created_at":"2026-10-06T19:54:33.993271+00:00","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPO_INVENTORY_FULL_V1","step_order":5,"updated_at":"2026-10-06T19:54:33.993271+00:00","operation_code":"CREACION_SKILL_LF","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_REPO_INVENTORY_NOT_CLEAN","required_evidence_keys":["repo_inventory_read","step_result","blocking_codes"],"created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"status":"ACTIVE_ENFORCEMENT","step_id":"generic_vs_specific","created_at":"2026-10-06T19:54:33.993271+00:00","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GENERIC_VS_SPECIFIC_V1","step_order":11,"updated_at":"2026-12-06T07:26:21.531392+00:00","operation_code":"CREACION_SKILL_LF","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_GENERIC_VS_SPECIFIC_NOT_CLEAN","required_evidence_keys":["generic_vs_specific_decided","step_result","blocking_codes","reuse_assessment","scope_justification","naming_validated"],"created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-SKILL-SC12-REG-TRAIN-47622779657"},{"status":"ACTIVE_ENFORCEMENT","step_id":"rubric","created_at":"2026-10-06T19:54:33.993271+00:00","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RUBRIC_V1","step_order":19,"updated_at":"2026-10-06T19:54:33.993271+00:00","operation_code":"CREACION_SKILL_LF","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_RUBRIC_NOT_CLEAN","required_evidence_keys":["rubric_scored","step_result","blocking_codes"],"created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"status":"ACTIVE_ENFORCEMENT","step_id":"sandbox","created_at":"2026-10-06T19:54:33.993271+00:00","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_SANDBOX_V1","step_order":20,"updated_at":"2026-12-06T03:59:37.308349+00:00","operation_code":"CREACION_SKILL_LF","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_SANDBOX_NOT_CLEAN","required_evidence_keys":["sandbox_run","step_result","blocking_codes","functional_case_receipts","negative_scope_cases","exact_candidate_revision"],"created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"status":"ACTIVE_ENFORCEMENT","step_id":"pre_write_execution_binding_gate","created_at":"2026-08-30T00:49:09.29861+00:00","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PRE_WRITE_EXECUTION_BINDING_GATE_V1","step_order":29,"updated_at":"2026-10-06T19:54:33.993271+00:00","operation_code":"CREACION_SKILL_LF","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_PRE_WRITE_BINDING_NOT_CLEAN","required_evidence_keys":["execution_binding_verified","write_plan","write_plan_hash","step_result","blocking_codes"],"created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"}]$sc17_snapshot$::jsonb);
CREATE TEMP TABLE sc17_contracts_before AS SELECT * FROM public.lf_operation_step_contracts;
CREATE TEMP TABLE sc17_bindings_before AS SELECT * FROM public.lf_operation_step_judge_bindings;
CREATE TEMP TABLE sc17_judges_before AS SELECT * FROM public.lf_operation_judges;
CREATE TEMP TABLE sc17_cases_before AS SELECT * FROM public.lf_test_suite_cases;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES ('EXEC-DB-TRAIN-PR1-20261206193500-R1','ACTUALIZACION_DB_LF','MIGRATION','20261206193500_lf_skill_creation_sc17_v27_discovery_v1','cristhianlujan/claude-persona-lf-patch','supabase/migrations/20261206193500_lf_skill_creation_sc17_v27_discovery_v1.sql','IN_PROGRESS',
'{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1","router_authority_receipt":{"operation_code":"ACTUALIZACION_DB_LF","execution_id":"EXEC-DB-TRAIN-PR1-20261206193500-R1","target_path":"supabase/migrations/20261206193500_lf_skill_creation_sc17_v27_discovery_v1.sql","fingerprint_sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}');
"""+extract(src,'SC17_BINDINGS')+"""
DO $test$ DECLARE tr record; n int; c record; op constant text:='CREACION_SKILL_LF'; BEGIN SELECT 'FIXTURE-SC17-TRAIN'::text execution_id INTO tr;
"""+extract(src,'SC17_REBIND')+extract(src,'SC17_PROBE_CHECK')+"""
END $test$;
DO $scope$ BEGIN
 IF (SELECT count(*) FROM sc17_contracts_before a JOIN public.lf_operation_step_contracts b USING(operation_code,step_id,step_order) WHERE to_jsonb(a) IS DISTINCT FROM to_jsonb(b))<>6
 OR (SELECT count(*) FROM sc17_bindings_before a JOIN public.lf_operation_step_judge_bindings b USING(operation_code,step_id,step_order) WHERE to_jsonb(a) IS DISTINCT FROM to_jsonb(b))<>6
 OR (SELECT count(*) FROM sc17_judges_before a JOIN public.lf_operation_judges b USING(operation_code,judge_code) WHERE to_jsonb(a) IS DISTINCT FROM to_jsonb(b))<>1
 OR (SELECT count(*) FROM sc17_cases_before a JOIN public.lf_test_suite_cases b USING(suite_code,test_code) WHERE to_jsonb(a) IS DISTINCT FROM to_jsonb(b))<>7
 OR EXISTS(SELECT to_jsonb(a)-ARRAY['required_evidence_keys','output_payload','updated_at','updated_by_execution_id'] FROM sc17_contracts_before a EXCEPT SELECT to_jsonb(b)-ARRAY['required_evidence_keys','output_payload','updated_at','updated_by_execution_id'] FROM public.lf_operation_step_contracts b)
 OR EXISTS(SELECT to_jsonb(a)-ARRAY['required_evidence_keys','updated_at','updated_by_execution_id'] FROM sc17_bindings_before a EXCEPT SELECT to_jsonb(b)-ARRAY['required_evidence_keys','updated_at','updated_by_execution_id'] FROM public.lf_operation_step_judge_bindings b)
 OR EXISTS(SELECT to_jsonb(a)-ARRAY['judge_sha','updated_at','updated_by_execution_id'] FROM sc17_judges_before a EXCEPT SELECT to_jsonb(b)-ARRAY['judge_sha','updated_at','updated_by_execution_id'] FROM public.lf_operation_judges b)
 THEN RAISE EXCEPTION 'SC17_SCOPE_DRIFT'; END IF;
 RAISE NOTICE 'PASS SC17_EXACT_BINDINGS_AND_REVISION';
END $scope$;
CREATE TABLE public.lf_error_knowledge(id uuid,codigo text,categoria text,titulo text,descripcion text,causa_raiz text,patron text,prevencion text,validacion text,severidad text,frecuencia integer,primera_vez timestamptz,ultima_vez timestamptz,lote_origen text,pr text,estado text,evidencia text,lifecycle_phase text,consumer_role text[],root_cause_family text,detectability text,source_context text,source_ref text,created_at timestamptz,updated_at timestamptz);
DO $ekb$ BEGIN
"""+extract(src,'SC17_EKB')+"""
END $ekb$;
ROLLBACK;
SELECT 'SC17_REQUAL_PG17_ROLLBACK_PASS';
"""
out=Path('.lf_ci/skill_creator_sc17_requal.sql')
out.write_text(fix.replace("ROLLBACK;\nSELECT 'SC15_REQUAL_PG17_ROLLBACK_PASS';",tail))
