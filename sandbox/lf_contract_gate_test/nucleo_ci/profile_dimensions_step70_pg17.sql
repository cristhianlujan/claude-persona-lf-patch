-- Paso 70: cada dimensión recibida se contesta. Continúa la transacción de deliverable_not_due_pg17.sql.
CREATE TABLE IF NOT EXISTS private.lf_profile_capability_registry_v1(profile_code text,capability_code text,status text,source_ref text,
 updated_at timestamptz,PRIMARY KEY(profile_code,capability_code));
CREATE TABLE IF NOT EXISTS public.lf_eventos(id bigserial PRIMARY KEY,created_by_execution_id text,payload jsonb);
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
ROLLBACK;
