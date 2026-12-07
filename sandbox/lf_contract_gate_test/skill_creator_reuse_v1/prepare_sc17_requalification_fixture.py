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
j18=Path('supabase/migrations/20261207084500_lf_j18_effect_continuation_a08_v1.sql').read_text()
a=j18.index(" fn:='public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure;")
b=j18.index(" fn:='public.lf_profile_execution_trust_validation_v2",a)
j18_invoker_patch=j18[a:b]
assert j18_invoker_patch.count('patched:=replace(')==2
tail=r"""
INSERT INTO public.lf_operation_step_judge_bindings SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_step_judge_bindings,$sc17_snapshot$[{"status":"ACTIVE_ENFORCEMENT","step_id":"repo_inventory_full","created_at":"2026-10-06T19:54:33.993271+00:00","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_REPO_INVENTORY_FULL_V1","step_order":5,"updated_at":"2026-10-06T19:54:33.993271+00:00","operation_code":"CREACION_SKILL_LF","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_REPO_INVENTORY_NOT_CLEAN","required_evidence_keys":["repo_inventory_read","step_result","blocking_codes"],"created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"status":"ACTIVE_ENFORCEMENT","step_id":"generic_vs_specific","created_at":"2026-10-06T19:54:33.993271+00:00","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_GENERIC_VS_SPECIFIC_V1","step_order":11,"updated_at":"2026-12-06T07:26:21.531392+00:00","operation_code":"CREACION_SKILL_LF","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_GENERIC_VS_SPECIFIC_NOT_CLEAN","required_evidence_keys":["generic_vs_specific_decided","step_result","blocking_codes","reuse_assessment","scope_justification","naming_validated"],"created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-SKILL-SC12-REG-TRAIN-47622779657"},{"status":"ACTIVE_ENFORCEMENT","step_id":"rubric","created_at":"2026-10-06T19:54:33.993271+00:00","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_RUBRIC_V1","step_order":19,"updated_at":"2026-10-06T19:54:33.993271+00:00","operation_code":"CREACION_SKILL_LF","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_RUBRIC_NOT_CLEAN","required_evidence_keys":["rubric_scored","step_result","blocking_codes"],"created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"},{"status":"ACTIVE_ENFORCEMENT","step_id":"sandbox","created_at":"2026-10-06T19:54:33.993271+00:00","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_SANDBOX_V1","step_order":20,"updated_at":"2026-12-06T03:59:37.308349+00:00","operation_code":"CREACION_SKILL_LF","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_SANDBOX_NOT_CLEAN","required_evidence_keys":["sandbox_run","step_result","blocking_codes","functional_case_receipts","negative_scope_cases","exact_candidate_revision"],"created_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001","updated_by_execution_id":"EXEC-SKILL-V08-REG-TRAIN-47605910428"},{"status":"ACTIVE_ENFORCEMENT","step_id":"pre_write_execution_binding_gate","created_at":"2026-08-30T00:49:09.29861+00:00","judge_code":"MINI_JUDGE_CREACION_SKILL_LF_PRE_WRITE_EXECUTION_BINDING_GATE_V1","step_order":29,"updated_at":"2026-10-06T19:54:33.993271+00:00","operation_code":"CREACION_SKILL_LF","clean_result_value":"STEP_CLEAN_PASS","return_result_value":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked_result_value":"BLOCKED_PRE_WRITE_BINDING_NOT_CLEAN","required_evidence_keys":["execution_binding_verified","write_plan","write_plan_hash","step_result","blocking_codes"],"created_by_execution_id":"GOV-SKILL-MINIJUDGES-20260829","updated_by_execution_id":"EXEC-CREATION-FACTORY-PARITY-SKILL-20261006-001"}]$sc17_snapshot$::jsonb);
UPDATE public.lf_operation_step_contracts SET notes='370 CLOSE — LF_PROFILE_NATIVE_SKILL_STEP_BATCH_REQUEST_V1: close último y único en el lote de cierre. Recuperar github_readback y contract_judge limpios del mismo execution_id. Resolver A05/A08/A10 por lf_skill_creation_integral_acceptance_v1. A05: asociación autorizada real; A08: invocación por perfil y negocio con selected_skill_codes y descriptor_revisions vigentes, hash y output auténticos; A10: readback exacto, catálogo READY, handler, descriptor CURRENT. Si falta evidencia, devolver código exacto y recuperar por la ruta autorizada, sin reiniciar pasos limpios ni conceder permisos. El servidor deriva los recibos y registra 380 antes del estado terminal. No enviar flags de juez. Readback de ambas filas y del estado terminal.' WHERE operation_code='CREACION_SKILL_LF' AND step_id='close';
UPDATE public.lf_operation_step_contracts SET notes='380 REPORT_OUTPUT — Generación por el registrador de fábrica en la misma transacción de close y mientras IN_PROGRESS. Fuente: close STEP_CLEAN_PASS y server_positive_acceptance, catálogo READY e invocaciones reales. LF_SKILL_CREATION_REPORT_V1: identidad, repo/path, source_revision, catálogo/efecto, recibos documentales, aceptación, invocaciones por negocio y output real, límites de certificación/impacto. No reenviar después de close. Si no es limpio, rollback del cierre y reintento del mismo execution_id. Readback obligatorio de close y report_output STEP_CLEAN_PASS y CONTROLLED_READ_ONLY_PASS. Entrega no es promoción.' WHERE operation_code='CREACION_SKILL_LF' AND step_id='report_output';
UPDATE public.lf_operation_judges SET judge_sha='39421ca042a704ef1b0e16d87d8d9907cf3e862cdb88a7d13585932219b6b467',result_values='{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CLOSE_NOT_CLEAN"}'::jsonb WHERE operation_code='CREACION_SKILL_LF' AND judge_code='JUDGE-CREACION_SKILL_LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1';
DO $current$ BEGIN IF public.lf_operation_revision_sha256_v1('CREACION_SKILL_LF') IS DISTINCT FROM '8a8a058393e120df56688c571120899bea47a0a0135102abe9ddd87b7192a52f' THEN RAISE EXCEPTION 'SC17_RECONCILED_FIXTURE_PREIMAGE:%',public.lf_operation_revision_sha256_v1('CREACION_SKILL_LF'); END IF; END $current$;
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
$function$
;
CREATE TRIGGER trg_sc17_fixture_provenance BEFORE INSERT OR UPDATE ON public.lf_operation_step_contracts FOR EACH ROW EXECUTE FUNCTION public.fn_lf_operation_provenance_guard_v1();
CREATE TRIGGER trg_sc17_fixture_provenance BEFORE INSERT OR UPDATE ON public.lf_operation_step_judge_bindings FOR EACH ROW EXECUTE FUNCTION public.fn_lf_operation_provenance_guard_v1();
CREATE TRIGGER trg_sc17_fixture_provenance BEFORE INSERT OR UPDATE ON public.lf_operation_judges FOR EACH ROW EXECUTE FUNCTION public.fn_lf_operation_provenance_guard_v1();
CREATE TEMP TABLE sc17_contracts_before AS SELECT * FROM public.lf_operation_step_contracts;
CREATE TEMP TABLE sc17_bindings_before AS SELECT * FROM public.lf_operation_step_judge_bindings;
CREATE TEMP TABLE sc17_judges_before AS SELECT * FROM public.lf_operation_judges;
CREATE TEMP TABLE sc17_cases_before AS SELECT * FROM public.lf_test_suite_cases;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES ('EXEC-DB-TRAIN-PR1-20261206193500-R1','ACTUALIZACION_DB_LF','MIGRATION','20261206193500_lf_skill_creation_sc17_v27_discovery_v1','cristhianlujan/claude-persona-lf-patch','supabase/migrations/20261206193500_lf_skill_creation_sc17_v27_discovery_v1.sql','IN_PROGRESS',
'{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1","router_authority_receipt":{"operation_code":"ACTUALIZACION_DB_LF","execution_id":"EXEC-DB-TRAIN-PR1-20261206193500-R1","target_path":"supabase/migrations/20261206193500_lf_skill_creation_sc17_v27_discovery_v1.sql","fingerprint_sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}');
DO $negative$ BEGIN
 BEGIN
  UPDATE public.lf_operation_step_contracts SET updated_by_execution_id='EXEC-DB-TRAIN-PR1-20261206193500-R1' WHERE operation_code='CREACION_SKILL_LF' AND step_id='repo_inventory_full';
  RAISE EXCEPTION 'SC17_WRONG_ACTOR_NOT_BLOCKED';
 EXCEPTION WHEN check_violation THEN
  IF SQLERRM NOT LIKE 'LF_OPERATION_PROVENANCE_UPDATED_SCOPE_MISMATCH:%' THEN RAISE; END IF;
 END;
 RAISE NOTICE 'PASS SC17_REAL_GUARD_REJECTS_DB_TRAIN_ACTOR';
END $negative$;
"""+extract(src,'SC17_BINDINGS')+"""
-- The SC15 projection intentionally lacks invocation runtime tables; the actual invoker is separately exercised by SC07 PG17.
SET LOCAL check_function_bodies=off;
DO $j18$ DECLARE source text; patched text; acl aclitem[]; fn regprocedure; BEGIN
"""+j18_invoker_patch+"""
 IF md5(pg_get_functiondef(fn)) IS DISTINCT FROM '8ae5d15be6442d07a30d970aa8ad05a2' THEN RAISE EXCEPTION 'SC17_J18_INVOKER_DRIFT'; END IF;
 IF (SELECT public.lf_eval_strategy_matrix_probe_v1(input_payload,'OPERATION','CREACION_SKILL_LF','87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72')->>'passed' FROM public.lf_test_suite_cases WHERE suite_code='TS-SKILL-OP-CREATE-V1' AND test_code='A01') IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'SC17_J18_DRIFT_NOT_REPRODUCED'; END IF;
 RAISE NOTICE 'PASS SC17_J18_DRIFT_REPRODUCED';
END $j18$;
SET LOCAL check_function_bodies=on;
DO $test$ DECLARE tr record; n int; c record; op constant text:='CREACION_SKILL_LF'; probe_fn regprocedure; probe_source text; probe_patched text; probe_acl aclitem[]; BEGIN SELECT 'FIXTURE-SC17-TRAIN'::text execution_id INTO tr;
"""+extract(src,'SC17_PROBE_PATCH')+extract(src,'SC17_REBIND')+extract(src,'SC17_PROBE_CHECK')+"""
END $test$;

-- Synthetic actor ONLY for isolated provenance regression; actual live bootstrap required in Train.
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest)
VALUES ('FIXTURE-SC17-SAME-OP','CREACION_SKILL_LF','OPERATION','CREACION_SKILL_LF','COMPLETED',
'{"operation_requalification_bootstrap_only":true,"qualification_target_revision_sha256":"a2947c95df499115f7a237ca4603365fdc6bc1bb767b3386f2c8458249f05ac0","exact_source_head":"fixture-head"}');
DO $provenance$ DECLARE tr record; n int; eid text:='FIXTURE-SC17-SAME-OP'; op constant text:='CREACION_SKILL_LF'; BEGIN
 SELECT '{"head_sha":"fixture-head"}'::jsonb manifest INTO tr;
"""+extract(src,'SC17_PROVENANCE')+"""
END $provenance$;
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
