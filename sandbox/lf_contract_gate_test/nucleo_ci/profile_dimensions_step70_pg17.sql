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

-- Sandbox-only early check: use the exact existing Núcleo rule and resolver,
-- retaining the step 70 defense. No migration or productive write.
DO $early_candidate$
DECLARE fn text; anchor text:=$old$  elsif p_step_id='semantic_judge' then$old$;
replacement text:=$new$  elsif p_step_id='execute_profile' then
    if not coalesce((select jsonb_path_exists(p_evidence_payload->'profile_output',
                                 (c.config_value::jsonb->>'when')::jsonpath,'{}',true)
          from plataforma.config_global c
         where c.scope='NUCLEO' and c.config_key='DELIVERABLE_NOT_DUE'
           and c.value_type='JSON' and c.value_status='REAL' and c.valid_from<=now()
         order by c.valid_from desc limit 1),false) then
      hard:=hard||private.lf_profile_dimensions_unanswered_v1(p_execution_id,p_evidence_payload->'profile_output');
    end if;

  elsif p_step_id='semantic_judge' then$new$;
-- Reconstruct the real predecessor contract for the existing trust validator.
payload jsonb:='{"context_transport":{"profile_source_mode":"JIT_BY_REF","jit_resolver_ref":"supabase://public.v_lf_fuente_operativa/EVIDENCE_RESOLVER_REGISTRY","jit_only":true,"policy_payloads":false,"full_ekb_entries":false,"full_readmes":false,"full_prefetch_count":0,"hydrated_refs":[]},"profile_output":{"informe":[{"id":"a"}]}}';
raw jsonb; r jsonb; old_output jsonb; c record;
ok jsonb:='{"dimension":"ALCANCE","answer":"DEFINIDA","detail":"Solo ingreso","source_refs":["regla"],"defined_by":[],"blocks":[]}';
missing jsonb:='["DELIVERABLE_REQUIRED:dimension_answers.ALCANCE","DELIVERABLE_REQUIRED:dimension_answers.DATOS"]';
BEGIN
 UPDATE public.lf_operation_execution SET created_at=now(),target_code='PERFIL-NUEVO' WHERE execution_id='run';
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_id,status,evidence_payload)
 VALUES('run','research_baseline_freeze','STEP_PASS_WITH_EVIDENCE','{"research_baseline_binding":{"applicability":"NOT_REQUIRED"}}');
 INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_id,status,clean_result_value)
 VALUES('EJECUCION_PERFIL_LF','context_admission','ACTIVE_ENFORCEMENT','STEP_PASS_WITH_EVIDENCE'),
       ('EJECUCION_PERFIL_LF','research_baseline_freeze','ACTIVE_ENFORCEMENT','STEP_PASS_WITH_EVIDENCE');
 raw:=payload->'profile_output';
 -- Mutation control: published code accepts the same omitted fields at 50,
 -- but rejects the already-pinned candidate at 70.
 r:=public.lf_profile_execution_trust_validation_v2('run','execute_profile',payload);
 ASSERT r->>'valid'='true',r::text;
 r:=pg_temp.paso70('PERFIL-NUEVO',raw);
 ASSERT r#>'{details,hard_fails}'=missing,r::text;
 SELECT evidence_payload INTO old_output FROM public.lf_operation_execution_steps WHERE execution_id='run' AND step_id='execute_profile';
 SELECT pg_get_functiondef('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'::regprocedure) INTO fn;
 ASSERT length(fn)-length(replace(fn,anchor,''))=length(anchor),'CANDIDATE_SOURCE_ANCHOR_NOT_UNIQUE';
 EXECUTE replace(fn,anchor,replacement);
 FOR c IN SELECT * FROM (VALUES
   (1,raw,missing),
   (2,raw||jsonb_build_object('dimension_answers',jsonb_build_array(ok)),'["DELIVERABLE_REQUIRED:dimension_answers.DATOS"]'::jsonb),
   (3,raw||jsonb_build_object('dimension_answers',jsonb_build_array(ok,'{"dimension":"DATOS","answer":"NO_APLICA","detail":"No guarda"}'::jsonb)),'[]'::jsonb),
   (4,raw||jsonb_build_object('dimension_answers',jsonb_build_array(ok,'{"dimension":"DATOS","answer":"FALTA","detail":"Falta plazo","defined_by":["DATA_ANALYSIS"],"blocks":["S3"]}'::jsonb)),'[]'::jsonb),
   (5,raw||'{"dimension_answers":"texto"}'::jsonb,missing),
   (6,'{"status":"NEEDS_INPUT","missing_inputs":["plazo"],"blocking_reason":"Sin plazo no hay cálculo."}'::jsonb,'[]'::jsonb),
   (7,raw||'{"self_verdict":"NEEDS_ADJUSTMENT"}'::jsonb,missing)
 ) v(n,doc,expected) LOOP
   r:=public.lf_profile_execution_trust_validation_v2('run','execute_profile',jsonb_set(payload,'{profile_output}',c.doc));
   IF c.expected='[]'::jsonb THEN ASSERT r->>'valid'='true',c.n||r::text;
   ELSE ASSERT r->>'valid'='false' AND r#>'{details,hard_fails}'=c.expected AND length(r#>>'{details,action}')>0,c.n||r::text; END IF;
 END LOOP;
 ASSERT old_output=(SELECT evidence_payload FROM public.lf_operation_execution_steps WHERE execution_id='run' AND step_id='execute_profile'),'NO_HISTORICAL_REWRITE';
 r:=pg_temp.paso70('PERFIL-NUEVO',raw);
 ASSERT r#>'{details,hard_fails}'=missing,r::text;
 -- No admitted dimensions means no new requirement.
 UPDATE public.lf_eventos ev SET payload=jsonb_set(ev.payload,'{context_receipt,business_context,dimensions}','[]'::jsonb) WHERE created_by_execution_id='run';
 r:=public.lf_profile_execution_trust_validation_v2('run','execute_profile',payload);
 ASSERT r->>'valid'='true',r::text;
 RAISE NOTICE 'EARLY_DIMENSIONS_SANDBOX_PASS: baseline defect; seven candidate cases; unchanged pinned output; step70 defense; no-context regression';
END $early_candidate$;

ROLLBACK;
