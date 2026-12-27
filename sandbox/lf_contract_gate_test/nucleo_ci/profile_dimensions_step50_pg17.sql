-- Continues the real step-70 dimension/cutover fixture; no production rows.
-- The existing v1 context/baseline checks are exercised, not stubbed.
UPDATE public.lf_operation_execution SET target_code='PERFIL-NUEVO' WHERE execution_id='run';
UPDATE public.lf_operation_execution_steps SET created_at=now(),observed_at=now(),updated_at=NULL
 WHERE execution_id='run' AND step_id IN ('context_admission','profile_source_read');
UPDATE public.lf_eventos SET created_at=now() WHERE created_by_execution_id='run';
INSERT INTO public.lf_operation_execution_steps(execution_id,step_id,status,evidence_payload)
 VALUES('run','research_baseline_freeze','STEP_PASS_WITH_EVIDENCE',
 '{"research_baseline_binding":{"applicability":"NOT_REQUIRED","baseline_digest":"fixture-baseline"},"baseline_receipt_ref":"fixture-baseline-ref"}');
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_id,status,clean_result_value)
 VALUES ('EJECUCION_PERFIL_LF','context_admission','ACTIVE_ENFORCEMENT','STEP_PASS_WITH_EVIDENCE'),
 ('EJECUCION_PERFIL_LF','research_baseline_freeze','ACTIVE_ENFORCEMENT','STEP_PASS_WITH_EVIDENCE');
CREATE FUNCTION pg_temp.paso50(salida jsonb) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT public.lf_profile_execution_trust_validation_v2('run','execute_profile',jsonb_build_object(
  'profile_output',salida,'research_baseline_digest','fixture-baseline','research_baseline_ref','fixture-baseline-ref',
  'context_transport',jsonb_build_object('profile_source_mode','JIT_BY_REF',
    'jit_resolver_ref','supabase://public.v_lf_fuente_operativa/EVIDENCE_RESOLVER_REGISTRY',
    'jit_only',true,'policy_payloads',false,'full_ekb_entries',false,'full_readmes',false,
    'full_prefetch_count',0,'hydrated_refs','[]'::jsonb)))
$f$;
DO $before$
DECLARE r jsonb;
BEGIN
 r:=pg_temp.paso50('{"informe":[{"id":"a"}]}');
 ASSERT r->>'valid'='true',r::text;
END $before$;
-- STEP50_CANDIDATE
DO $cases$
DECLARE r jsonb; c record; old_dims jsonb;
 raw jsonb:='{"informe":[{"id":"a"}]}';
 missing jsonb:='["DELIVERABLE_REQUIRED:dimension_answers.ALCANCE","DELIVERABLE_REQUIRED:dimension_answers.DATOS"]';
 ok jsonb:='{"dimension":"ALCANCE","answer":"DEFINIDA","detail":"Solo el ingreso","source_refs":["regla"]}';
 good jsonb:='{"dimension":"DATOS","answer":"FALTA","detail":"Falta plazo de retención","defined_by":["DATA_ANALYSIS"],"blocks":["S3"]}';
BEGIN
 FOR c IN SELECT * FROM (VALUES
  (1,NULL::jsonb,missing),
  (2,jsonb_build_array(ok),'["DELIVERABLE_REQUIRED:dimension_answers.DATOS"]'::jsonb),
  (3,jsonb_build_array(ok,good),'[]'::jsonb),
  (4,jsonb_build_array(ok,good||'{"defined_by":[]}'),'["DELIVERABLE_REQUIRED:dimension_answers.DATOS"]'::jsonb),
  (5,jsonb_build_array(ok||'{"source_refs":[]}',good),'["DELIVERABLE_REQUIRED:dimension_answers.ALCANCE"]'::jsonb),
  (6,jsonb_build_array(ok||'{"answer":"NO_APLICA"}',good),'["DELIVERABLE_REQUIRED:dimension_answers.ALCANCE"]'::jsonb),
  (7,'{}'::jsonb,missing)
 ) v(n,a,falta) LOOP
  r:=pg_temp.paso50(raw||jsonb_strip_nulls(jsonb_build_object('dimension_answers',c.a)));
  IF c.falta='[]' THEN ASSERT r->>'valid'='true',c.n||r::text;
  ELSE ASSERT r->>'valid'='false' AND r#>'{details,hard_fails}'=c.falta,c.n||r::text; END IF;
 END LOOP;
 -- Explicit non-delivery still uses the same policy; never waive a due deliverable.
 r:=pg_temp.paso50('{"status":"NEEDS_INPUT","missing_inputs":["plazo"],"blocking_reason":"Sin plazo no hay cálculo."}');
 ASSERT r->>'valid'='true',r::text;
 -- No new requirement if none was in the admitted receipt.
 SELECT payload#>'{context_receipt,business_context,dimensions}' INTO old_dims
 FROM public.lf_eventos WHERE created_by_execution_id='run';
 UPDATE public.lf_eventos SET payload=jsonb_set(payload,'{context_receipt,business_context,dimensions}','[]')
 WHERE created_by_execution_id='run';
 r:=pg_temp.paso50(raw); ASSERT r->>'valid'='true',r::text;
 UPDATE public.lf_eventos SET payload=jsonb_set(payload,'{context_receipt,business_context,dimensions}',old_dims)
 WHERE created_by_execution_id='run';
 -- Same semantic judge, not disabled by early check.
 r:=pg_temp.paso70('PERFIL-NUEVO',raw); ASSERT r#>'{details,hard_fails}'=missing,r::text;
 r:=pg_temp.paso70('PERFIL-NUEVO',raw||jsonb_build_object('dimension_answers',jsonb_build_array(ok,good)));
 ASSERT r->>'status'='CLEAN_CONTEXT_EVAL_VERIFIED',r::text;
END $cases$;
ROLLBACK;
