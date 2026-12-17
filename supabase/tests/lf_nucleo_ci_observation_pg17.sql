-- Exact candidate migration already replayed; fixtures only; rollback.
BEGIN;
DO $test$
DECLARE subject0 jsonb:='{"repository":"fixture/any-repo","pr":37,"head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","run_id":"9001","run_attempt":1,"workflow_ref":".github/workflows/pase.yml","check_name":"PASE"}';
 obs0 jsonb; obs jsonb; report0 jsonb:='{"verdict":"FAIL","failures":[{"domain":"G05","code":"SHAPE_FAIL","action":"Corregir la forma"},{"domain":"PG17","code":"TEST_FAIL","action":"Corregir la prueba"}],"failure_count":2,"domains_not_run":[]}';
 f jsonb; req jsonb; requests jsonb:=current_setting('lf.r_p2b_requests')::jsonb;
 pending0 jsonb:=requests#>'{0,payload,condicion}'; stalled0 jsonb:=requests#>'{1,payload,condicion}'; rejected0 jsonb:=requests#>'{2,payload,condicion}';
 threshold0 numeric:=plataforma.nucleo_param_valor_v1('NUCLEO.CI_STALL_AFTER_SECONDS')::numeric;
 d int; n int:=0; before0 jsonb; r jsonb; test0 jsonb; x jsonb; msg text;
BEGIN
 SELECT jsonb_agg(to_jsonb(v) ORDER BY regla,version) INTO before0 FROM plataforma.nucleo_regla_versiones v;
 obs0:=subject0||jsonb_build_object('evidence_schema_version','ci-run-observation/v1','status','in_progress','conclusion',NULL,
    'created_at','2026-12-01T00:00:00Z','observed_at','2026-12-01T00:00:01Z','validation_report',NULL);
 IF private.fn_lf_typed_evidence_payload_valid_v3('ci-run-observation/v1',obs0) IS NOT TRUE THEN RAISE EXCEPTION 'R_P2B_G05_POSITIVE'; END IF;n:=n+1;
 FOREACH x IN ARRAY ARRAY[obs0-'run_attempt',obs0||'{"head_sha":"not-sha"}',obs0||'{"status":"in_progress","conclusion":"success"}',
   obs0||'{"observed_at":"2026-11-30T00:00:00Z"}',obs0||'{"fact_authority_verified":true}'] LOOP
  IF private.fn_lf_typed_evidence_payload_valid_v3('ci-run-observation/v1',x) IS TRUE THEN RAISE EXCEPTION 'R_P2B_G05_NEGATIVE %',x; END IF;n:=n+1;
 END LOOP;
 FOR d IN -1..1 LOOP
  obs:=obs0||jsonb_build_object('observed_at',to_char(('2026-12-01 00:00:00+00'::timestamptz + (threshold0+d)*interval '1 second') AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"'));
  r:=private.lf_ci_run_observation_facts_v1(obs,subject0); f:=r->'facts';
  IF f->>'ci_observation_state' IS DISTINCT FROM 'NONTERMINAL' OR (f->>'ci_run_age_seconds')::numeric IS DISTINCT FROM threshold0+d
    OR plataforma.nucleo_eval_v1(pending0,f) IS DISTINCT FROM to_jsonb(d<0)
    OR plataforma.nucleo_eval_v1(stalled0,f) IS DISTINCT FROM to_jsonb(d>=0)
    OR plataforma.nucleo_eval_v1(rejected0,f) IS DISTINCT FROM 'false'::jsonb
    OR r->'fact_authority_verified' IS DISTINCT FROM 'false'::jsonb OR r->'effect_authority' IS DISTINCT FROM 'false'::jsonb
   THEN RAISE EXCEPTION 'R_P2B_BOUNDARY % %',d,r;END IF;n:=n+1;
 END LOOP;
 obs:=obs0||jsonb_build_object('status','completed','conclusion','failure','validation_report',report0);
 r:=private.lf_ci_run_observation_facts_v1(obs,subject0); f:=r->'facts';
 IF f->>'ci_observation_state' IS DISTINCT FROM 'PASE_REJECTED' OR r->'validation_report' IS DISTINCT FROM report0
    OR plataforma.nucleo_eval_v1(rejected0,f) IS DISTINCT FROM 'true'::jsonb
    OR plataforma.nucleo_eval_v1(pending0,f) IS DISTINCT FROM 'false'::jsonb
    OR plataforma.nucleo_eval_v1(stalled0,f) IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'R_P2B_REJECTED %',r; END IF;n:=n+1;
 IF private.fn_lf_typed_evidence_payload_valid_v3('ci-run-observation/v1',jsonb_set(obs,'{validation_report,failure_count}','1')) IS TRUE THEN RAISE EXCEPTION 'R_P2B_REPORT_TRUNCATED'; END IF;n:=n+1;
 FOREACH x IN ARRAY ARRAY[NULL::jsonb,obs||jsonb_build_object('head_sha',repeat('b',40)),obs||'{"run_id":"9002"}',obs||'{"run_attempt":2}',
   obs||'{"validation_report":null}',obs||'{"validation_report":{"verdict":"FAIL","failures":[],"failure_count":0,"domains_not_run":[]}}'] LOOP
   r:=private.lf_ci_run_observation_facts_v1(x,subject0); f:=r->'facts';
   IF f->>'ci_observation_state' IS DISTINCT FROM 'UNDETERMINED' OR f->'ci_run_age_seconds' IS DISTINCT FROM 'null'::jsonb
     OR plataforma.nucleo_eval_v1(pending0,f) IS DISTINCT FROM 'true'::jsonb
     OR plataforma.nucleo_eval_v1(stalled0,f) IS DISTINCT FROM 'false'::jsonb
     OR plataforma.nucleo_eval_v1(rejected0,f) IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'R_P2B_UNKNOWN % %',x,r;END IF;n:=n+1;
 END LOOP;
 f:=private.lf_ci_run_observation_facts_v1(obs0||'{"status":"completed","conclusion":"success"}',subject0)->'facts';
 IF f->>'ci_observation_state' IS DISTINCT FROM 'TERMINAL_PASS' OR plataforma.nucleo_eval_v1(pending0,f) IS DISTINCT FROM 'false'::jsonb
   OR plataforma.nucleo_eval_v1(stalled0,f) IS DISTINCT FROM 'false'::jsonb OR plataforma.nucleo_eval_v1(rejected0,f) IS DISTINCT FROM 'false'::jsonb
   THEN RAISE EXCEPTION 'R_P2B_TERMINAL_SUCCESS %',f;END IF;n:=n+1;
 FOR req IN SELECT value FROM jsonb_array_elements(requests) LOOP
  IF private.fn_lf_typed_evidence_payload_valid_v3('LF_NUCLEO_RULE_REQUEST_V1',req) IS NOT TRUE
    OR req#>>'{payload,plazo_dias}'<>'14' OR req#>>'{payload,impacto}'='NINGUNO'
    OR req#>>'{payload,alcance}'<>'ETAPA.ADMISION' OR req#>>'{payload,modo}'<>'HEREDA' THEN RAISE EXCEPTION 'R_P2B_REQUEST_SCHEMA %',req; END IF;n:=n+1;
  FOR test0 IN SELECT value FROM jsonb_array_elements(req#>'{payload,pruebas}') LOOP
   IF plataforma.nucleo_eval_v1(req#>'{payload,condicion}',test0->'entrada') IS DISTINCT FROM test0->'esperado'
     THEN RAISE EXCEPTION 'R_P2B_REQUEST_CASE % %',req->>'regla',test0;END IF;
  END LOOP;n:=n+1;
  r:=plataforma.nucleo_regla_proponer_v1(req->'payload',false);
  IF r->>'resultado' IS DISTINCT FROM 'EVALUADA_SIN_ESCRIBIR'
    OR r#>>'{validation_report,verdict}' IS DISTINCT FROM 'PASS'
    OR (r->>'bloqueantes')::int IS DISTINCT FROM 0
    OR r#>>'{validation_report,domains,Clase coherente con el alcance}' IS DISTINCT FROM 'PASS'
    OR r#>>'{validation_report,domains,Código de resultado y acción}' IS DISTINCT FROM 'PASS'
    OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_errores e
                  WHERE e.codigo=req#>>'{payload,codigo_resultado}' AND e.puerta='MODULO.D06')
   THEN RAISE EXCEPTION 'R_P2B_SCOPE_ADMISSION % %',req->>'regla',r;END IF;
  RAISE NOTICE 'R_P2B_SCOPE_ADMISSION_PASS % %',req->>'regla',r->'validation_report';n:=n+1;
  -- Negative regression: the unchanged gate still rejects a MODULE anchor.
  r:=plataforma.nucleo_regla_proponer_v1((req->'payload')||'{"alcance":"MODULO.D06"}',false);
  IF r->>'resultado' IS DISTINCT FROM 'RECHAZADA' OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r->'controles') c
       WHERE c->>'control'='Clase coherente con el alcance' AND c->>'ok'='false' AND c->>'n'='19')
    OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r#>'{validation_report,failures}') c
       WHERE c->>'domain'='Clase coherente con el alcance' AND c->>'code'='NUCLEO_PROPUESTA_CONTROL_FALLIDO')
   THEN RAISE EXCEPTION 'R_P2B_CLASS_REGRESSION %',r;END IF;n:=n+1;
  -- Actual proposal in a rolled-back subtransaction: no fabricated judgement,
  -- no promotion, no publication. Verify persistent application and invisibility
  -- to the effective rules resolver while the proposal remains a candidate.
  BEGIN
   r:=plataforma.nucleo_regla_proponer_v1(req->'payload',true);
   IF r->>'resultado' IS DISTINCT FROM 'CANDIDATA' OR NOT EXISTS(
     SELECT 1 FROM plataforma.nucleo_aplicaciones z JOIN plataforma.nucleo_regla_versiones v ON v.regla=z.regla
     WHERE z.regla=req->>'regla' AND z.nodo='ETAPA.ADMISION' AND z.modo='HEREDA' AND v.estado='CANDIDATA'
       AND v.plazo_dias=14 AND v.publicada_desde IS NULL AND v.exigible_desde IS NULL)
     OR EXISTS(SELECT 1 FROM plataforma.nucleo_reglas_efectivas_v1('MODULO.D06') e WHERE e.regla=req->>'regla')
    THEN RAISE EXCEPTION 'R_P2B_CANDIDATE_APPLICATION %',r;END IF;
   RAISE EXCEPTION 'R_P2B_ROLLBACK_CANDIDATE';
  EXCEPTION WHEN raise_exception THEN
   GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT;
   IF msg<>'R_P2B_ROLLBACK_CANDIDATE' THEN RAISE;END IF;
  END;n:=n+1;
 END LOOP;
 IF plataforma.nucleo_efectos_opuestos_v1('PERMITIR','CORREGIR') IS NOT TRUE
   OR plataforma.nucleo_condiciones_solapamiento_v1(rejected0,rejected0)->>'status' IS DISTINCT FROM 'OVERLAP'
   THEN RAISE EXCEPTION 'R_P2B_CONTRADICTION';END IF;n:=n+1;
 IF (SELECT jsonb_agg(to_jsonb(v) ORDER BY regla,version) FROM plataforma.nucleo_regla_versiones v) IS DISTINCT FROM before0
    OR EXISTS(SELECT 1 FROM plataforma.nucleo_reglas WHERE codigo IN ('ENF_CI_PENDING','ENF_CI_STALLED','ENF_CI_REJECTED'))
    THEN RAISE EXCEPTION 'R_P2B_SHADOW_NOT_PUBLISHED';END IF;n:=n+1;
 IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_nodos c JOIN plataforma.nucleo_nodos p ON p.codigo=c.padre
    WHERE c.codigo='MODULO.D06' AND c.nivel='MODULO' AND p.codigo='ETAPA.ADMISION' AND p.nivel='AMBITO')
   THEN RAISE EXCEPTION 'R_P2B_INHERITANCE_PATH'; END IF;n:=n+1;
 IF n<>36 THEN RAISE EXCEPTION 'R_P2B_CASE_COUNT %',n; END IF;
 RAISE NOTICE 'R_P2B_PG17_PASS 36/36; scope admission and candidate rollback; no publication';
END $test$;
ROLLBACK;
