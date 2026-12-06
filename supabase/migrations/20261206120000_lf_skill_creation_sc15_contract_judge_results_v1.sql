-- SC15: correct the existing contract judge result vocabulary only.
-- Train authority required; no binding, criteria, trigger or other judge changes.
DO $sc15$
DECLARE n integer; before_row jsonb; after_row jsonb;
BEGIN
 IF (SELECT count(*) FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS'
 AND e.target_type='MIGRATION' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code='20261206120000_lf_skill_creation_sc15_contract_judge_results_v1'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND e.manifest#>>'{router_authority_receipt,operation_code}'='ACTUALIZACION_DB_LF'
 AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
 AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$')<>1
 THEN RAISE EXCEPTION 'SC15_TRAIN_RECEIPT_REQUIRED'; END IF;
 SELECT to_jsonb(j) INTO STRICT before_row FROM public.lf_operation_judges j
 WHERE judge_code='JUDGE_CONTRATO_SKILL_LF' AND operation_code='CREACION_SKILL_LF' FOR UPDATE;
 IF before_row->>'status' IS DISTINCT FROM 'ACTIVE_ENFORCEMENT'
 OR before_row->>'judge_sha' IS DISTINCT FROM '825a4368d3ddfec20bb2cab392563d8a392d1845'
 OR before_row->'result_values' IS DISTINCT FROM '["PASS","FAIL","BLOCKED","RETURN_TO_WORKER"]'::jsonb
 OR (SELECT count(*) FROM public.lf_operation_step_judge_bindings WHERE judge_code='JUDGE_CONTRATO_SKILL_LF')<>1
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_step_judge_bindings WHERE operation_code='CREACION_SKILL_LF'
 AND step_id='contract_judge' AND judge_code='JUDGE_CONTRATO_SKILL_LF' AND status='ACTIVE_ENFORCEMENT'
 AND clean_result_value='STEP_CLEAN_PASS' AND return_result_value='RETURN_TO_WORKER_FOR_SELF_REPAIR'
 AND blocked_result_value='BLOCKED_CONTRACT_JUDGE_NOT_CLEAN')
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_judges WHERE operation_code='CREACION_PERFIL_LF'
 AND judge_code='MINI_JUDGE_CREACION_PERFIL_LF_CONTRACT_JUDGE_V1'
 AND result_values='{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN"}'::jsonb)
 THEN RAISE EXCEPTION 'SC15_JUDGE_PREIMAGE_DRIFT'; END IF;
 UPDATE public.lf_operation_judges SET result_values='{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN"}'::jsonb
 WHERE operation_code='CREACION_SKILL_LF' AND judge_code='JUDGE_CONTRATO_SKILL_LF'
 AND result_values='["PASS","FAIL","BLOCKED","RETURN_TO_WORKER"]'::jsonb;
 GET DIAGNOSTICS n=ROW_COUNT;
 SELECT to_jsonb(j) INTO STRICT after_row FROM public.lf_operation_judges j
 WHERE judge_code='JUDGE_CONTRATO_SKILL_LF' AND operation_code='CREACION_SKILL_LF';
 IF n<>1 OR (after_row-ARRAY['result_values','updated_at']) IS DISTINCT FROM (before_row-ARRAY['result_values','updated_at'])
 OR after_row->'result_values' IS DISTINCT FROM '{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN"}'::jsonb
 THEN RAISE EXCEPTION 'SC15_JUDGE_READBACK_FAILED'; END IF;
END $sc15$;
