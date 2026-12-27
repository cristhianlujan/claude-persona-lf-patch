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
-- Real profile contract projection (isolated, not a live registration).
-- 45/47 -> 50: public.lf_profile_execution_trust_validation_v1
-- 50 -> 60: public.lf_profile_native_bridge_record_output_v1 (same raw SHA).
-- 40/50/60 -> 70: public.lf_profile_step70_clean_eval_context_verify_v1
-- 70 -> 80: public.lf_profile_execution_trust_validation_v2
-- 50 -> 80: conditional J18 effect verification; included conservatively.
-- Eligibility is stricter than the historic consumer contract and applies only
-- to succession: a clean historic row is NOT a D06 rejection receipt.
CREATE FUNCTION pg_temp.profile_succession_preflight(eid text)
RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE p40 jsonb; p50 jsonb; p60 jsonb; m jsonb; h text; failures jsonb:='[]';
BEGIN
 SELECT manifest INTO m FROM public.lf_operation_execution
 WHERE execution_id=eid AND operation_code='EJECUCION_PERFIL_LF' AND status='IN_PROGRESS';
 IF NOT FOUND THEN RETURN jsonb_build_object('eligible',false,'failures',jsonb_build_array('PROFILE_EXECUTION_NOT_ACTIVE')); END IF;
 SELECT evidence_payload INTO p40 FROM public.lf_operation_execution_steps
 WHERE execution_id=eid AND step_id='input_validate' AND status='STEP_PASS_WITH_EVIDENCE';
 SELECT evidence_payload INTO p50 FROM public.lf_operation_execution_steps
 WHERE execution_id=eid AND step_id='execute_profile' AND status='STEP_PASS_WITH_EVIDENCE';
 SELECT evidence_payload INTO p60 FROM public.lf_operation_execution_steps
 WHERE execution_id=eid AND step_id='output_validate' AND status='STEP_PASS_WITH_EVIDENCE';
 IF EXISTS (SELECT 1 FROM unnest(ARRAY[p40,p50,p60]) AS x(p)
   WHERE p->>'core_recorder' IS DISTINCT FROM 'lf_record_operation_step_core_v1'
   OR p#>'{trust_validation,valid}' IS DISTINCT FROM 'true'::jsonb) THEN
  failures:=failures||jsonb_build_array('PROFILE_RECORDER_TRUST_REQUIRED');
 END IF;
 IF p40->'mutation_authorized' IS DISTINCT FROM 'false'::jsonb
 OR p40->'production_authorized' IS DISTINCT FROM 'false'::jsonb
 OR p40->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
 OR coalesce(p40->>'scope_authority_packet_sha256','') !~ '^sha256:[0-9a-f]{64}$'
 OR coalesce(m->'promotion_allowed','false'::jsonb) IS DISTINCT FROM 'false'::jsonb
 OR coalesce(m->'governed_repair_write','false'::jsonb) IS DISTINCT FROM 'false'::jsonb
 OR p50#>>'{step50_effect_verification,status}' IS DISTINCT FROM 'ALLOW_NO_PROMOTION'
 OR p50#>>'{step50_effect_verification,code}' IS DISTINCT FROM 'STEP50_NO_EFFECT_ALLOWED_NO_PROMOTION'
 OR p50#>>'{profile_output,repair_execution,mode}'='EXECUTED_WITH_READBACK' THEN
  failures:=failures||jsonb_build_array('PROFILE_NO_EFFECT_NOT_ATTESTED');
 END IF;
 h:=p50->>'raw_output_sha256';
 IF coalesce(h,'') !~ '^[0-9a-f]{64}$'
 OR jsonb_typeof(p50->'profile_output') IS DISTINCT FROM 'object'
 OR h IS DISTINCT FROM encode(sha256(convert_to((p50->'profile_output')::text,'UTF8')),'hex')
 OR p50->>'candidate_digest' IS DISTINCT FROM 'sha256:'||h
 OR p60->>'raw_output_sha256' IS DISTINCT FROM h
 OR p60#>>'{deterministic_validation,candidate_digest}' IS DISTINCT FROM 'sha256:'||h
 OR p60#>>'{deterministic_validation,status}' IS DISTINCT FROM 'PASS' THEN
  failures:=failures||jsonb_build_array('PROFILE_50_60_DIGEST_CHAIN_INVALID');
 END IF;
 RETURN jsonb_build_object('eligible',failures='[]'::jsonb,'failures',failures,
  'candidate_sha256',h,'effect_authority',false);
END $f$;
DO $profile_chain$
DECLARE h text; v jsonb; a40 jsonb; a50 jsonb; a60 jsonb; j jsonb; r jsonb; dest text[];
 stamp jsonb:='{"core_recorder":"lf_record_operation_step_core_v1","trust_validation":{"valid":true}}';
BEGIN
 -- These fixture stamps simulate the shape of the existing server recorder,
 -- not genuine receipts. The actual profile trust validators are unchanged.
 SELECT evidence_payload||stamp||'{"mutation_authorized":false,"production_authorized":false,"promotion_authorized":false}' INTO a40
 FROM public.lf_operation_execution_steps WHERE execution_id='run' AND step_id='input_validate';
 SELECT evidence_payload||stamp||'{"step50_effect_verification":{"status":"ALLOW_NO_PROMOTION","code":"STEP50_NO_EFFECT_ALLOWED_NO_PROMOTION"}}' INTO a50
 FROM public.lf_operation_execution_steps WHERE execution_id='run' AND step_id='execute_profile';
 h:=a50->>'raw_output_sha256';
 a60:=stamp||jsonb_build_object('raw_output_sha256',h,'output_contract_result','PASS',
  'deterministic_validation',jsonb_build_object('status','PASS','candidate_digest','sha256:'||h));
 UPDATE public.lf_operation_execution_steps SET evidence_payload=CASE step_id WHEN 'input_validate' THEN a40 WHEN 'execute_profile' THEN a50 ELSE a60 END
 WHERE execution_id='run' AND step_id IN ('input_validate','execute_profile','output_validate');
 r:=pg_temp.profile_succession_preflight('run'); ASSERT r->>'eligible'='true',r::text;
 -- Conservative closure reuses the semantic dependency direction; 70/80
 -- may stay unmaterialized, and a J18 path may consume 50 directly at 80.
 WITH RECURSIVE edges(src,dst) AS (VALUES ('context_admission','execute_profile'),
  ('research_baseline_freeze','execute_profile'),('execute_profile','output_validate'),
  ('input_validate','semantic_judge'),('execute_profile','semantic_judge'),
  ('output_validate','semantic_judge'),('semantic_judge','report_output'),
  ('execute_profile','report_output')), closure(step) AS (
  SELECT 'execute_profile' UNION SELECT e.dst FROM closure c JOIN edges e ON e.src=c.step)
 SELECT array_agg(step ORDER BY step) INTO dest FROM closure;
 ASSERT dest=ARRAY['execute_profile','output_validate','report_output','semantic_judge'];
 -- Test missing authority, effect and stale hash at the same time; report
 -- every domain without granting the recovery authority.
 UPDATE public.lf_operation_execution_steps SET evidence_payload=a40-'production_authorized'
 WHERE execution_id='run' AND step_id='input_validate';
 UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_set(a60,'{raw_output_sha256}',to_jsonb(repeat('0',64)))-'core_recorder'
 WHERE execution_id='run' AND step_id='output_validate';
 r:=pg_temp.profile_succession_preflight('run');
 ASSERT r->'failures'='["PROFILE_RECORDER_TRUST_REQUIRED","PROFILE_NO_EFFECT_NOT_ATTESTED","PROFILE_50_60_DIGEST_CHAIN_INVALID"]'::jsonb,r::text;
 UPDATE public.lf_operation_execution_steps SET evidence_payload=a40 WHERE execution_id='run' AND step_id='input_validate';
 UPDATE public.lf_operation_execution_steps SET evidence_payload=a60 WHERE execution_id='run' AND step_id='output_validate';
 UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_set(a40,'{mutation_authorized}','true')
 WHERE execution_id='run' AND step_id='input_validate';
 r:=pg_temp.profile_succession_preflight('run'); ASSERT r->'failures' ? 'PROFILE_NO_EFFECT_NOT_ATTESTED',r::text;
 UPDATE public.lf_operation_execution_steps SET evidence_payload=a40 WHERE execution_id='run' AND step_id='input_validate';
 UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_set(a50,'{step50_effect_verification,status}','"VERIFIED"')
 WHERE execution_id='run' AND step_id='execute_profile';
 r:=pg_temp.profile_succession_preflight('run'); ASSERT r->'failures' ? 'PROFILE_NO_EFFECT_NOT_ATTESTED',r::text;
 UPDATE public.lf_operation_execution_steps SET evidence_payload=a50 WHERE execution_id='run' AND step_id='execute_profile';
 -- Actual consumer 80 must reject before a clean 70 exists. No synthetic
 -- judge PASS is persisted as business evidence: this is rollback-only.
 j:=jsonb_build_object('result','PASS_REVIEWED_CURRENT_CONTEXT','profile_code','PERFIL-NUEVO',
  'execution_id','run','no_write_performed',true,'candidate_sha256',h,'scope_packet_sha256',repeat('b',64));
 r:=public.lf_profile_execution_trust_validation_v2('run','report_output',j);
 ASSERT r->>'valid'='false' AND r#>'{details,hard_fails}' ? 'semantic_judge_predecessor_not_clean',r::text;
 INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_id,status,clean_result_value)
 VALUES('EJECUCION_PERFIL_LF','semantic_judge','ACTIVE_ENFORCEMENT','STEP_PASS_WITH_EVIDENCE');
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_id,status,evidence_payload)
 VALUES('run','semantic_judge','STEP_PASS_WITH_EVIDENCE',
  jsonb_build_object('semantic_judge_result',jsonb_build_object('verdict','PASS_REVIEWED_CURRENT_CONTEXT',
   'candidate_sha256',h,'scope_packet_sha256',repeat('b',64))));
 r:=public.lf_profile_execution_trust_validation_v2('run','report_output',j);
 ASSERT r->>'valid'='true',r::text;
 r:=public.lf_profile_execution_trust_validation_v2('run','report_output',jsonb_set(j,'{candidate_sha256}',to_jsonb(repeat('0',64))));
 ASSERT r->>'valid'='false' AND r#>'{details,hard_fails}' ? 'report_output_semantic_binding_invalid',r::text;
END $profile_chain$;
SELECT 'PROFILE_SUCCESSION_CONTRACT_PG17 PASS scope_explicit=true digest_chain=true all_failures=true report80_binding=true projection_only=true';
ROLLBACK;
