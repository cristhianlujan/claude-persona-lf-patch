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
src=Path('supabase/migrations/20261206193500_lf_skill_creation_sc17_v27_discovery_v1.sql').read_text()
fix=Path('supabase/tests/skill_creator_sc15_requalification_pg17_rollback.sql').read_text()
assert fix.count("ROLLBACK;\nSELECT 'SC15_REQUAL_PG17_ROLLBACK_PASS';")==1
tail=r"""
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
ROLLBACK;
SELECT 'SC17_REQUAL_PG17_ROLLBACK_PASS';
"""
out=Path('.lf_ci/skill_creator_sc17_requal.sql')
out.write_text(fix.replace("ROLLBACK;\nSELECT 'SC15_REQUAL_PG17_ROLLBACK_PASS';",tail))
