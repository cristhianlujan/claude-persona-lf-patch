-- Paso 70: cada dimensión recibida se contesta. Continúa la transacción de deliverable_not_due_pg17.sql.
CREATE TABLE IF NOT EXISTS private.lf_profile_capability_registry_v1(profile_code text,capability_code text,status text,source_ref text,
 updated_at timestamptz,PRIMARY KEY(profile_code,capability_code));
CREATE TABLE IF NOT EXISTS public.lf_eventos(id bigserial PRIMARY KEY,created_by_execution_id text,payload jsonb);
ALTER TABLE public.lf_operation_execution_steps ADD COLUMN IF NOT EXISTS created_at timestamptz, ADD COLUMN IF NOT EXISTS observed_at timestamptz, ADD COLUMN IF NOT EXISTS updated_at timestamptz;
ALTER TABLE public.lf_eventos ADD COLUMN IF NOT EXISTS created_at timestamptz;
-- CANDIDATE
DO $dims$
DECLARE r jsonb; c record; ev text; dims jsonb:='[{"dimension":"ALCANCE","always":true},{"dimension":"DATOS"}]';
 ok jsonb:='{"dimension":"ALCANCE","answer":"DEFINIDA","detail":"Solo el ingreso","source_refs":["regla"],"defined_by":[],"blocks":[]}';
BEGIN
 -- Sin dimensiones recibidas, la misma salida de antes sigue pasando.
 r:=pg_temp.paso70('PERFIL-NUEVO','{"informe":[{"id":"a"}]}');
 ASSERT r->>'status'='CLEAN_CONTEXT_EVAL_VERIFIED',r::text;
 INSERT INTO public.lf_eventos(created_by_execution_id,payload)
  VALUES('run',jsonb_build_object('execution_id','run','context_receipt',jsonb_build_object('business_context',jsonb_build_object('dimensions',dims))))
  RETURNING id::text INTO ev;
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_id,status,evidence_payload)
  VALUES('run','context_admission','STEP_PASS_WITH_EVIDENCE',jsonb_build_object('context_event_id',ev));
 FOR c IN SELECT * FROM (VALUES
  (1,NULL::jsonb,'{ALCANCE,DATOS}'::text[]),
  (2,jsonb_build_array(ok),'{DATOS}'),
  (3,jsonb_build_array(ok,'{"dimension":"DATOS","answer":"NO_APLICA","detail":"No se guarda ningún dato","source_refs":[]}'::jsonb),'{}'),
  (4,jsonb_build_array(ok,'{"dimension":"DATOS","answer":"NO_APLICA","detail":"  "}'::jsonb),'{DATOS}'),
  (5,jsonb_build_array(ok,'{"dimension":"DATOS","answer":"FALTA","detail":"Falta el plazo","defined_by":["DATA_ANALYSIS"],"blocks":["S3"]}'::jsonb),'{}'),
  (6,jsonb_build_array(ok,'{"dimension":"DATOS","answer":"FALTA","detail":"Falta el plazo","defined_by":[],"blocks":["S3"]}'::jsonb),'{DATOS}'),
  (7,jsonb_build_array(ok||'{"source_refs":[]}','{"dimension":"DATOS","answer":"NO_APLICA","detail":"No guarda"}'::jsonb),'{ALCANCE}'),
  (8,jsonb_build_array(ok||'{"answer":"NO_APLICA"}','{"dimension":"DATOS","answer":"NO_APLICA","detail":"No guarda"}'::jsonb),'{ALCANCE}'),
  (9,'"texto"'::jsonb,'{ALCANCE,DATOS}')) v(n,a,falta) LOOP
  r:=pg_temp.paso70('PERFIL-NUEVO',jsonb_strip_nulls(jsonb_build_object('informe','[{"id":"a"}]'::jsonb,'dimension_answers',c.a)));
  IF c.falta='{}' THEN ASSERT r->>'status'='CLEAN_CONTEXT_EVAL_VERIFIED',c.n||r::text;
  ELSE ASSERT r#>'{details,hard_fails}'=(SELECT jsonb_agg('DELIVERABLE_REQUIRED:dimension_answers.'||x) FROM unnest(c.falta) x),c.n||r::text; END IF;
 END LOOP;
 -- Quien declara que no puede entregar no queda obligado.
 r:=pg_temp.paso70('PERFIL-NUEVO','{"status":"NEEDS_INPUT","missing_inputs":["plazo"],"blocking_reason":"Sin plazo no hay cálculo."}');
 ASSERT r->>'status'='CLEAN_CONTEXT_EVAL_VERIFIED',r::text;
END $dims$;
-- Successor projection qualification: the existing judge sees corrected material
-- in an isolated subtransaction. This does NOT grant runtime D07 authority.
-- The A3 fixture separately validates the exact D06/D07 receipt and producer SHA.
CREATE FUNCTION pg_temp.step70_successor_probe(perfil text, prior_sha text, delta jsonb)
 RETURNS jsonb LANGUAGE plpgsql AS $probe$
DECLARE before0 jsonb; raw0 jsonb; successor0 jsonb; result0 jsonb; digest0 text;
BEGIN
 SELECT evidence_payload INTO before0 FROM public.lf_operation_execution_steps
 WHERE execution_id='run' AND step_id='execute_profile' AND status='STEP_PASS_WITH_EVIDENCE';
 raw0:=before0->'profile_output';
 IF before0 IS NULL OR prior_sha IS DISTINCT FROM encode(sha256(convert_to(before0::text,'UTF8')),'hex')
    OR jsonb_typeof(raw0) IS DISTINCT FROM 'object' OR jsonb_typeof(delta) IS DISTINCT FROM 'object'
    OR delta='{}'::jsonb OR EXISTS(SELECT 1 FROM jsonb_object_keys(delta) k WHERE raw0 ? k)
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SUCCESSOR_PROJECTION_PIN_OR_DELTA_INVALID','effect_authority',false); END IF;
 successor0:=raw0||delta;
 digest0:=encode(sha256(convert_to(successor0::text,'UTF8')),'hex');
 BEGIN
  -- Only the pre-existing fixture helper creates the synthetic review; the
  -- published step70 verifier and dimension validator decide the result.
  result0:=pg_temp.paso70(perfil,successor0);
  IF result0->>'status'='CLEAN_CONTEXT_EVAL_VERIFIED' THEN
   ASSERT result0->>'candidate_sha256'=digest0,result0::text;
  END IF;
  RAISE EXCEPTION USING ERRCODE='ZX701',MESSAGE='rollback isolated successor projection';
 EXCEPTION WHEN SQLSTATE 'ZX701' THEN NULL;
 END;
 ASSERT before0 IS NOT DISTINCT FROM (SELECT evidence_payload FROM public.lf_operation_execution_steps
   WHERE execution_id='run' AND step_id='execute_profile'),'historical producer changed';
 RETURN jsonb_build_object('status',result0->>'status','judge_result',result0-'effect_authority',
   'source_evidence_sha256',prior_sha,'candidate_sha256',digest0,'effect_authority',false,
   'synthetic_review',true,'runtime_d07_integrated',false);
END $probe$;
DO $successor$
DECLARE original0 jsonb; prior0 text; r jsonb;
 raw0 jsonb:='{"informe":[{"id":"a"}]}';
 good0 jsonb:='{"dimension_answers":[{"dimension":"ALCANCE","answer":"DEFINIDA","detail":"Solo el ingreso","source_refs":["regla"],"defined_by":[],"blocks":[]},{"dimension":"DATOS","answer":"NO_APLICA","detail":"No guarda","source_refs":[]}]}';
BEGIN
 r:=pg_temp.paso70('PERFIL-NUEVO',raw0);
 ASSERT r->>'status'='BLOCKED',r::text;
 SELECT evidence_payload INTO original0 FROM public.lf_operation_execution_steps
  WHERE execution_id='run' AND step_id='execute_profile';
 prior0:=encode(sha256(convert_to(original0::text,'UTF8')),'hex');
 r:=pg_temp.step70_successor_probe('PERFIL-NUEVO',repeat('0',64),good0);
 ASSERT r->>'blocking_code'='SUCCESSOR_PROJECTION_PIN_OR_DELTA_INVALID',r::text;
 r:=pg_temp.step70_successor_probe('PERFIL-NUEVO',prior0,'{"informe":[]}');
 ASSERT r->>'blocking_code'='SUCCESSOR_PROJECTION_PIN_OR_DELTA_INVALID',r::text;
 r:=pg_temp.step70_successor_probe('PERFIL-NUEVO',prior0,'{"dimension_answers":[]}');
 ASSERT r->>'status'='BLOCKED' AND r#>'{judge_result,details,hard_fails}'=
  '["DELIVERABLE_REQUIRED:dimension_answers.ALCANCE","DELIVERABLE_REQUIRED:dimension_answers.DATOS"]'::jsonb,r::text;
 r:=pg_temp.step70_successor_probe('PERFIL-NUEVO',prior0,good0);
 ASSERT r->>'status'='CLEAN_CONTEXT_EVAL_VERIFIED' AND r->'effect_authority'='false'::jsonb
  AND r->'runtime_d07_integrated'='false'::jsonb,r::text;
 ASSERT original0 IS NOT DISTINCT FROM (SELECT evidence_payload FROM public.lf_operation_execution_steps
  WHERE execution_id='run' AND step_id='execute_profile'),'producer changed';
 r:=pg_temp.paso70('PERFIL-NUEVO',raw0);
 ASSERT r->>'status'='BLOCKED',r::text;
 RAISE NOTICE 'STEP70_SUCCESSOR_PROJECTION_PG17_PASS 5/5 historical_producer_unchanged=true runtime_d07_integrated=false synthetic_review=true';
END $successor$;
-- RECONCILIATION
-- The exact same step-70 judge, with a recovered pre-cutover pin and refreshed
-- step 45. Only the retroactive absent-field obligation is reconciled.
DO $cutover$
DECLARE r jsonb; before_cut timestamptz:=now()-interval '2 hours';
  cutoff timestamptz:=now()-interval '1 hour'; after_cut timestamptz:=now()-interval '30 minutes';
  revision text:=repeat('a',40); raw jsonb:='{"informe":[{"id":"a"}]}'::jsonb;
  missing jsonb:='["DELIVERABLE_REQUIRED:dimension_answers.ALCANCE","DELIVERABLE_REQUIRED:dimension_answers.DATOS"]';
BEGIN
 UPDATE plataforma.config_global SET valid_from=now()-interval '3 hours'
  WHERE scope='NUCLEO' AND config_key='ANALYSIS_DIMENSIONS';
 INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,valid_from)
  SELECT scope,config_key,(config_value::jsonb||'{"version":2,"enabled":true}')::text,value_type,value_status,cutoff
  FROM plataforma.config_global WHERE scope='NUCLEO' AND config_key='ANALYSIS_DIMENSIONS';
 UPDATE public.lf_operation_execution SET created_at=before_cut WHERE execution_id='run';
 UPDATE public.lf_operation_execution_steps SET created_at=before_cut,updated_at=after_cut
  WHERE execution_id='run' AND step_id='context_admission';
 UPDATE public.lf_eventos SET created_at=after_cut WHERE created_by_execution_id='run';
 -- Missing pin: fail closed.
 r:=pg_temp.paso70('PERFIL-NUEVO',raw);
 ASSERT r#>'{details,hard_fails}'=missing,r::text;
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_id,status,evidence_payload,evidence_ref,created_at,observed_at)
 VALUES('run','profile_source_read','STEP_PASS_WITH_EVIDENCE',
   jsonb_build_object('source_revision',revision,'trust_validation','{"valid":true}'::jsonb),
   'github://fixture/repo@'||revision||'/profiles/test/SKILL.md',before_cut,before_cut);
 -- Old source/context pin plus refreshed receipt: no forced new field.
 r:=pg_temp.paso70('PERFIL-NUEVO',raw);
 ASSERT r->>'status'='CLEAN_CONTEXT_EVAL_VERIFIED',r::text;
 -- Other obligations still apply. A supplied incomplete field still fails.
 r:=pg_temp.paso70('PERFIL-NUEVO','{"informe":[]}');
 ASSERT r#>'{details,hard_fails}'='["DELIVERABLE_REQUIRED:informe"]',r::text;
 r:=pg_temp.paso70('PERFIL-NUEVO',raw||'{"dimension_answers":[]}');
 ASSERT r#>'{details,hard_fails}'=missing,r::text;
 -- An untrusted, changed, or post-cutover pin cannot obtain reconciliation.
 UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_set(evidence_payload,'{trust_validation,valid}','false')
  WHERE execution_id='run' AND step_id='profile_source_read';
 r:=pg_temp.paso70('PERFIL-NUEVO',raw); ASSERT r#>'{details,hard_fails}'=missing,r::text;
 UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_set(evidence_payload,'{trust_validation,valid}','true'),
   updated_at=after_cut WHERE execution_id='run' AND step_id='profile_source_read';
 r:=pg_temp.paso70('PERFIL-NUEVO',raw); ASSERT r#>'{details,hard_fails}'=missing,r::text;
 UPDATE public.lf_operation_execution_steps SET updated_at=NULL,created_at=after_cut,observed_at=after_cut
  WHERE execution_id='run' AND step_id='profile_source_read';
 r:=pg_temp.paso70('PERFIL-NUEVO',raw); ASSERT r#>'{details,hard_fails}'=missing,r::text;
 -- A historical context that was not refreshed is not an observed cutover conflict.
 UPDATE public.lf_operation_execution_steps SET created_at=before_cut,observed_at=before_cut
  WHERE execution_id='run' AND step_id='profile_source_read';
 UPDATE public.lf_operation_execution_steps SET updated_at=NULL WHERE execution_id='run' AND step_id='context_admission';
 r:=pg_temp.paso70('PERFIL-NUEVO',raw); ASSERT r#>'{details,hard_fails}'=missing,r::text;
END $cutover$;
-- Transversal candidate in the existing rolled-back PG17 profile fixture.
-- Patch the established server validator, never install an alternative judge.
DO $early_contract$
DECLARE body0 text; marker0 text:='  elsif p_step_id=''semantic_judge'' then';
  addition0 text:=$patch$
  elsif p_step_id IN ('execute_profile','output_validate') then
    IF p_step_id='execute_profile' THEN
      graph_doc:=p_evidence_payload->'profile_output';
    ELSE
      SELECT * INTO execute_step FROM public.lf_operation_execution_steps
       WHERE execution_id=p_execution_id AND step_id='execute_profile'
         AND status='STEP_PASS_WITH_EVIDENCE';
      graph_doc:=execute_step.evidence_payload->'profile_output';
      IF execute_step.step_id IS NULL THEN
        hard:=hard||jsonb_build_array('execute_profile_predecessor_not_clean');
      END IF;
    END IF;
    IF jsonb_typeof(graph_doc) IS DISTINCT FROM 'object' THEN
      hard:=hard||jsonb_build_array('profile_output_missing');
    ELSE
      expected_digest:='sha256:'||encode(extensions.digest(convert_to(graph_doc::text,'UTF8'),'sha256'),'hex');
      IF p_step_id='execute_profile' THEN
        IF p_evidence_payload->>'candidate_digest' IS DISTINCT FROM expected_digest
          OR p_evidence_payload->>'raw_output_sha256' IS DISTINCT FROM substr(expected_digest,8) THEN
          hard:=hard||jsonb_build_array('execute_profile_candidate_digest_mismatch');
        END IF;
      ELSE
        IF execute_step.evidence_payload->>'candidate_digest' IS DISTINCT FROM expected_digest
          OR execute_step.evidence_payload->>'raw_output_sha256' IS DISTINCT FROM substr(expected_digest,8)
          OR p_evidence_payload->>'raw_output_sha256' IS DISTINCT FROM substr(expected_digest,8)
          OR p_evidence_payload#>>'{deterministic_validation,candidate_digest}' IS DISTINCT FROM expected_digest
          OR p_evidence_payload#>>'{deterministic_validation,status}' IS DISTINCT FROM 'PASS'
          OR p_evidence_payload->>'output_contract_result' IS DISTINCT FROM 'PASS' THEN
          hard:=hard||jsonb_build_array('output_validate_candidate_binding_invalid');
        END IF;
      END IF;
      -- Same contextual predicate and explicit not-due contract as step 70.
      IF (SELECT jsonb_path_exists(graph_doc,(c.config_value::jsonb->>'when')::jsonpath,'{}',true)
          FROM plataforma.config_global c WHERE c.scope='NUCLEO' AND c.config_key='DELIVERABLE_NOT_DUE'
          AND c.value_type='JSON' AND c.value_status='REAL' AND c.valid_from<=now()
          ORDER BY c.valid_from DESC LIMIT 1) IS NOT TRUE THEN
        hard:=hard||private.lf_profile_dimensions_unanswered_v1(p_execution_id,graph_doc);
      END IF;
    END IF;
$patch$;
BEGIN
 SELECT pg_get_functiondef('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'::regprocedure) INTO body0;
 ASSERT (length(body0)-length(replace(body0,marker0,'')))/length(marker0)=1,'unexpected trust source; recover pin';
 EXECUTE replace(body0,marker0,addition0||marker0);
END $early_contract$;
-- Step 70 must not consume a valid-looking receipt for a different raw output.
DO $consumer_contract$
DECLARE body0 text; marker0 text:=' candidate:=v50.evidence_payload->>''raw_output_sha256'';';
 addition0 text:=$patch$
 IF v60.evidence_payload->>'raw_output_sha256' IS DISTINCT FROM v50.evidence_payload->>'raw_output_sha256'
    OR v60.evidence_payload#>>'{deterministic_validation,candidate_digest}' IS DISTINCT FROM
       v50.evidence_payload->>'candidate_digest'
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','LF_STEP70_VALIDATOR_CANDIDATE_DRIFT'); END IF;
$patch$;
BEGIN
 SELECT pg_get_functiondef('public.lf_profile_step70_clean_eval_context_verify_v1(text,jsonb)'::regprocedure) INTO body0;
 ASSERT (length(body0)-length(replace(body0,marker0,'')))/length(marker0)=1,'unexpected step70 source; recover pin';
 EXECUTE replace(body0,marker0,addition0||marker0);
END $consumer_contract$;
DO $early_tests$
DECLARE r jsonb; raw0 jsonb:='{"informe":[{"id":"a"}]}';
 good0 jsonb:='{"informe":[{"id":"a"}],"dimension_answers":[{"dimension":"ALCANCE","answer":"DEFINIDA","detail":"Solo el ingreso","source_refs":["regla"],"defined_by":[],"blocks":[]},{"dimension":"DATOS","answer":"NO_APLICA","detail":"No guarda","source_refs":[]}]}';
 p jsonb; h text; h2 text; v jsonb;
 missing jsonb:='["DELIVERABLE_REQUIRED:dimension_answers.ALCANCE","DELIVERABLE_REQUIRED:dimension_answers.DATOS"]';
BEGIN
 -- New, after-cutover context; old cutover and no-delivery tests ran unchanged.
 UPDATE public.lf_operation_execution_steps SET created_at=now(),updated_at=NULL
  WHERE execution_id='run' AND step_id='context_admission';
 INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_id,status,clean_result_value)
 VALUES('EJECUCION_PERFIL_LF','context_admission','ACTIVE_ENFORCEMENT','STEP_PASS_WITH_EVIDENCE'),
       ('EJECUCION_PERFIL_LF','research_baseline_freeze','ACTIVE_ENFORCEMENT','STEP_PASS_WITH_EVIDENCE');
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_id,status,evidence_payload)
 VALUES('run','research_baseline_freeze','STEP_PASS_WITH_EVIDENCE','{"research_baseline_binding":{"applicability":"NOT_REQUIRED"}}');
 h:=encode(sha256(convert_to(raw0::text,'UTF8')),'hex');
 h2:=encode(sha256(convert_to(good0::text,'UTF8')),'hex');
 p:=jsonb_build_object('profile_output',raw0,'candidate_digest','sha256:'||h,'raw_output_sha256',h,
 'context_transport','{"profile_source_mode":"JIT_BY_REF","jit_resolver_ref":"supabase://public.v_lf_fuente_operativa/EVIDENCE_RESOLVER_REGISTRY","jit_only":true,"policy_payloads":false,"full_ekb_entries":false,"full_readmes":false,"full_prefetch_count":0,"hydrated_refs":[]}'::jsonb);
 r:=public.lf_profile_execution_trust_validation_v2('run','execute_profile',p);
 ASSERT r->>'valid'='false' AND r#>'{details,hard_fails}'=missing,r::text;
 r:=public.lf_profile_execution_trust_validation_v2('run','execute_profile',p||'{"candidate_digest":"invalid"}');
 ASSERT r->>'valid'='false' AND (r#>'{details,hard_fails}') @> (missing||'["execute_profile_candidate_digest_mismatch"]'::jsonb),r::text;
 p:=p||jsonb_build_object('profile_output',good0,'candidate_digest','sha256:'||h2,'raw_output_sha256',h2);
 r:=public.lf_profile_execution_trust_validation_v2('run','execute_profile',p);
 ASSERT r->>'valid'='true',r::text;
 UPDATE public.lf_operation_execution_steps SET evidence_payload=p WHERE execution_id='run' AND step_id='execute_profile';
 v:=jsonb_build_object('raw_output_sha256',h2,'output_contract_result','PASS',
   'deterministic_validation',jsonb_build_object('status','PASS','candidate_digest','sha256:'||h2));
 r:=public.lf_profile_execution_trust_validation_v2('run','output_validate',v||jsonb_build_object('raw_output_sha256',h));
 ASSERT r->>'valid'='false' AND (r#>'{details,hard_fails}') ? 'output_validate_candidate_binding_invalid',r::text;
 r:=public.lf_profile_execution_trust_validation_v2('run','output_validate',v);
 ASSERT r->>'valid'='true',r::text;
 UPDATE public.lf_operation_execution_steps SET evidence_payload=v||jsonb_build_object('raw_output_sha256',h) WHERE execution_id='run' AND step_id='output_validate';
 r:=pg_temp.paso70('PERFIL-NUEVO',good0);
 ASSERT r->>'blocking_code'='LF_STEP70_VALIDATOR_CANDIDATE_DRIFT',r::text;
 UPDATE public.lf_operation_execution_steps SET evidence_payload=v WHERE execution_id='run' AND step_id='output_validate';
 r:=pg_temp.paso70('PERFIL-NUEVO',good0);
 ASSERT r->>'status'='CLEAN_CONTEXT_EVAL_VERIFIED',r::text;
 -- Historical accepted incomplete material must still fail both 60 and 70.
 PERFORM pg_temp.paso70('PERFIL-NUEVO',raw0);
 v:=jsonb_build_object('raw_output_sha256',h,'output_contract_result','PASS','deterministic_validation',jsonb_build_object('status','PASS','candidate_digest','sha256:'||h));
 r:=public.lf_profile_execution_trust_validation_v2('run','output_validate',v);
 ASSERT r->>'valid'='false' AND r#>'{details,hard_fails}'=missing,r::text;
 UPDATE public.lf_operation_execution_steps SET evidence_payload=v WHERE execution_id='run' AND step_id='output_validate';
 r:=pg_temp.paso70('PERFIL-NUEVO',raw0);
 ASSERT r->>'status'='BLOCKED' AND r#>'{details,hard_fails}'=missing,r::text;
END $early_tests$;
SELECT 'PROFILE_50_60_70_CONTEXTUAL_CANDIDATE_PASS 9/9 rollback=true published=false';
ROLLBACK;
