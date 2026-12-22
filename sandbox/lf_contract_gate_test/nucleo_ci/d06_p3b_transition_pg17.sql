-- Actual official transition, G05 server preflight, and recorder; isolated provider fixtures only.
-- The runner installs the exact prior and candidate definitions, and executes this
-- in one rolled-back PG17 transaction. No live provider/owner authority is claimed.
CREATE OR REPLACE FUNCTION private.lf_step_stage_v1(p_operation_code text,p_step_id text) RETURNS text
LANGUAGE sql STABLE AS $$ SELECT 'E1'::text $$;
CREATE OR REPLACE FUNCTION public.lf_execution_step_transition_check_v1(p_execution_id text,p_step_id text,p_event text,p_facts jsonb DEFAULT '{}'::jsonb)
RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT jsonb_build_object('decision',CASE WHEN p_step_id='guarded' THEN 'BLOCK' ELSE 'ALLOW_WITH_UNDETERMINED' END,
 'codes',CASE WHEN p_step_id='guarded' THEN '["FIXTURE_LEGACY_GUARD"]'::jsonb ELSE '[]'::jsonb END,'receipt_sha256',repeat('c',64),
 'authorization_guidance',jsonb_build_object('next_action','FIXTURE_EXISTING_GATE','effect_authority',false)) $$;
CREATE OR REPLACE FUNCTION public.lf_execution_stage_context_v1(p_execution_id text,p_step_id text,p_event text DEFAULT NULL)
RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT jsonb_build_object('state','PRESENT','domain','PLATAFORMA',
 'operation_revision_sha256',repeat('a',64),'stage',jsonb_build_object('contract_sha256',repeat('b',64)),
 'event',jsonb_build_object('state','PRESENT','contract_ref','fixture/p3b','contract_sha256',repeat('c',64),'contract_version',1),
 'harness',jsonb_build_object('lifecycle_contract_state','DECLARED','step_contract_pin_match',true)) $$;
CREATE TEMP TABLE p3b_provider(execution_id text,step_id text,observation jsonb,expected_subject jsonb);
CREATE FUNCTION pg_temp.p3b_verify(r jsonb,expect0 text,legacy0 text,source0 boolean) RETURNS boolean LANGUAGE sql AS $$
 SELECT coalesce(r->>'decision'=expect0 AND r#>>'{d06_ci,legacy_decision}'=legacy0
   AND r#>'{d06_ci,source_verified}'=to_jsonb(source0)
   AND r#>'{d06_ci,legacy_gate_preserved}'='true'::jsonb AND r->'effect_authority'='false'::jsonb
   AND r#>>'{d06_ci,package_digest}' ~ '^[0-9a-f]{64}$'
   AND r#>>'{d06_ci,receipt_sha256}'=private.lf_sha256_jsonb_v1((r->'d06_ci')-'receipt_sha256')
   AND EXISTS(SELECT 1 FROM private.lf_execution_transition_receipts_v1 x
     WHERE x.receipt_sha256=r->>'receipt_sha256' AND x.decision_material=(r-'receipt_sha256')
     AND x.decision=r->>'decision' AND x.receipt_sha256=private.lf_sha256_jsonb_v1(x.decision_material)),false)
$$;
CREATE FUNCTION pg_temp.p3b_call(e text,step0 text,claim0 jsonb,include_claim boolean DEFAULT true) RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.lf_execution_transition_decide_v1(e,step0,'ENTER',
 jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1','request_sha256',repeat('d',64)),
 CASE WHEN include_claim THEN jsonb_build_object('d06_ci_server',
   coalesce((SELECT jsonb_build_object('state','VERIFIED','verified',true,'source','SERVER_GITHUB_PUBLIC',
     'run_id','9001','observation',observation,'expected_subject',expected_subject,'report_source','GITHUB_ACTIONS_JOBS_AND_STEPS')
    FROM pg_temp.p3b_provider WHERE execution_id=e AND step_id=step0),
     jsonb_build_object('state','UNAVAILABLE','verified',false,'run_id','9001','code','CI_READER_UNAVAILABLE',
       'read_failures','[{"source":"SERVER_GITHUB_PUBLIC","code":"GITHUB_PUBLIC_READBACK_429"},{"source":"SERVER_BROKER_V2_INSTALLATION_READER","code":"GITHUB_AUTH_READBACK_503"}]'::jsonb)),
   'ci_run_observation',claim0) ELSE '{}'::jsonb END)
$$;
CREATE FUNCTION pg_temp.p3b_fixture_publish(payload jsonb,context0 jsonb,days0 int) RETURNS void LANGUAGE plpgsql AS $$
DECLARE refs jsonb; meta jsonb; q jsonb; e jsonb; pts jsonb;
BEGIN
 SELECT jsonb_object_agg(f,'CALLER_EVIDENCE/ci-run-observation/v1/'||f) INTO refs
 FROM (SELECT DISTINCT value#>>'{}' f FROM jsonb_path_query(payload->'condicion','$.**.hecho') x(value)) s;
 meta:=jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','binding_state','BOUND','groups',
  jsonb_build_array(jsonb_build_object('condition_path','[]'::jsonb,'fact_resolver_refs',refs,'moments',
    jsonb_build_array(jsonb_build_object('context',context0,'disposition','APPLICABLE_DUE')))));
 q:=plataforma.nucleo_regla_proponer_v1(payload||jsonb_build_object('aplicabilidad',meta,'plazo_dias',days0),true);
 IF q->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'P3B_FIXTURE_PROPOSE %',q; END IF;
 e:=plataforma.nucleo_regla_evaluar_v1(payload->>'codigo',false);
 SELECT jsonb_object_agg(codigo,jsonb_build_object('puntaje',1)) INTO pts FROM plataforma.nucleo_rubrica WHERE estado='ACTIVO';
 PERFORM plataforma.nucleo_juicio_registrar_v1(jsonb_build_object('regla',payload->>'codigo','hash_evaluado',e->>'hash_paquete',
   'veredicto','PASS','juez','AUTOTEST_P3B','modo','CONTEXTO_ACTUAL','revisor_es_productor',false,'llamadas_modelo',0,
   'evidencia_ref','PG17 fixture only, rolled back','puntajes',pts));
 e:=plataforma.nucleo_regla_promover_v1(payload->>'codigo');
 IF e->>'resultado'='PENDIENTE_DECISION' THEN
  e:=plataforma.nucleo_regla_promover_v1(payload->>'codigo',jsonb_build_object('autoridad',payload->>'autoridad','decision','APROBAR','motivo','PG17 fixture only, no real owner decision'));
 END IF;
 IF e->>'resultado' NOT IN ('PROMOVIDA_AUTO','PROMOVIDA_MANUAL') THEN RAISE EXCEPTION 'P3B_FIXTURE_PROMOTE %',e;END IF;
END $$;
DO $baseline$
DECLARE r jsonb; legacy jsonb;
BEGIN
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,lease_expires_at)
 VALUES('ZZT-P3B','P3_FIXTURE','CAPABILITY','ZZT-P3B','fixture/repo','fixture/ci','IN_PROGRESS',
  jsonb_build_object('pr',37,'head_sha',repeat('a',40)),clock_timestamp()+interval '5 minutes');
 r:=pg_temp.p3b_call('ZZT-P3B','baseline',NULL,false);
 legacy:=pg_temp.p3b_call('ZZT-P3B','baseline',NULL,true);
 RAISE NOTICE 'D06_P3B_CASE %',jsonb_build_object('name','empty_legacy','ok',
  coalesce(NOT (r ? 'd06_ci') AND pg_temp.p3b_verify(legacy,r->>'decision',r->>'decision',false)
   AND (r-ARRAY['occurrence','receipt_sha256'])=(legacy-ARRAY['occurrence','receipt_sha256','d06_ci'])
   AND legacy#>>'{d06_ci,decision}'='LEGACY',false),'response',legacy);
 r:=private.lf_d06_ci_observation_readback_v1('ZZT-P3B','baseline',
    '{"state":"UNAVAILABLE","run_id":"9001","code":"CI_READER_UNAVAILABLE","verified":false}'::jsonb);
 RAISE NOTICE 'D06_P3B_CASE %',jsonb_build_object('name','reader_unavailable','ok',
   r->>'state'='UNAVAILABLE' AND r->>'code'='CI_READER_UNAVAILABLE' AND r->'verified'='false'::jsonb
   AND NOT has_function_privilege('service_role','private.lf_d06_ci_observation_readback_v1(text,text,jsonb)','EXECUTE'),'response',r);
END $baseline$;
-- The temp fixture supplies only the server envelope; the real SQL preflight and G05 remain installed.
DO $cases$
DECLARE requests jsonb:=current_setting('lf.r_p2b_requests')::jsonb;
 context0 jsonb:=jsonb_build_object('operation_code','P3_FIXTURE','operation_revision_sha256',repeat('a',64),
  'lifecycle_stage','E1','event_contract_ref','fixture/p3b','effect_scope','NO_EFFECT',
  'domain','PLATAFORMA','harness_action','ENTER','event_contract_sha256',repeat('c',64),
  'event_contract_version',1,'occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1');
 subject0 jsonb:='{"repository":"fixture/repo","pr":37,"head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","run_id":"9001","run_attempt":1,"workflow_ref":".github/workflows/pase.yml","check_name":"PASE"}';
 obs jsonb; good jsonb; req jsonb; r jsonb; row0 jsonb; payload jsonb; case0 jsonb; name0 text; step0 text; ok boolean; msg text;
 threshold0 numeric:=plataforma.nucleo_param_valor_v1('NUCLEO.CI_STALL_AFTER_SECONDS')::numeric;
 report0 jsonb:='{"verdict":"FAIL","failures":[{"domain":"G05","code":"SHAPE_FAIL","action":"Correct shape"},{"domain":"PG17","code":"TEST_FAIL","action":"Correct test"},{"domain":"github_actions","code":"TESTING_OBLIGATIONS_CI_JOB_FAILED","action":"Diagnosticar y corregir el job exacto por D07.","job_id":42,"job_name":"fixture-ci","conclusion":"failure"}],"failure_count":3,"domains_not_run":[]}';
BEGIN
 obs:=subject0||jsonb_build_object('evidence_schema_version','ci-run-observation/v1','status','in_progress','conclusion',NULL,
 'created_at',to_char((date_trunc('second',clock_timestamp())-interval '1 second') AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"'),
 'observed_at',to_char(date_trunc('second',clock_timestamp()) AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"'),'validation_report',NULL);
 good:=obs||'{"status":"completed","conclusion":"success"}';
 BEGIN
  PERFORM pg_temp.p3b_fixture_publish(requests->0->'payload',context0,14);
  INSERT INTO pg_temp.p3b_provider VALUES('ZZT-P3B','shadow',obs,subject0);
  r:=pg_temp.p3b_call('ZZT-P3B','shadow',obs);
  RAISE NOTICE 'D06_P3B_CASE %',jsonb_build_object('name','shadow','ok',
    pg_temp.p3b_verify(r,'ALLOW_WITH_UNDETERMINED','ALLOW_WITH_UNDETERMINED',true)
    AND r#>>'{d06_ci,decision}'='LEGACY' AND jsonb_array_length(r#>'{d06_ci,package_evaluation,shadow}')=1,'response',r);
  RAISE EXCEPTION USING ERRCODE='P3B01',MESSAGE='ROLLBACK_SHADOW_FIXTURE';
 EXCEPTION WHEN SQLSTATE 'P3B01' THEN NULL; WHEN OTHERS THEN GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT;
  RAISE NOTICE 'D06_P3B_CASE %',jsonb_build_object('name','shadow','ok',false,'error',msg);
 END;
 BEGIN
  FOR req IN SELECT value FROM jsonb_array_elements(requests) LOOP
   PERFORM pg_temp.p3b_fixture_publish(req->'payload',context0,0);
  END LOOP;
  FOR case0 IN SELECT value FROM jsonb_array_elements(jsonb_build_array(
   jsonb_build_object('name','wait','observation',obs,'expect','WAIT','effect','ESPERAR'),
   jsonb_build_object('name','repair','observation',obs||jsonb_build_object('status','completed','conclusion','failure','validation_report',report0),'expect','REPAIR','effect','CORREGIR'),
   jsonb_build_object('name','forged_success','claim',good,'expect','WAIT','effect','ESPERAR'),
   jsonb_build_object('name','wrong_subject','observation',good||'{"run_id":"9002"}','expect','REPAIR','effect','CORREGIR'),
   jsonb_build_object('name','invalid_claim','observation','{"status":"success"}'::jsonb,'expect','REPAIR','effect','CORREGIR'),
   jsonb_build_object('name','wrong_sha','observation',good||jsonb_build_object('head_sha',repeat('f',40)),'expect','REPAIR','effect','CORREGIR'),
   jsonb_build_object('name','stalled','observation',obs||jsonb_build_object('created_at',
      to_char((date_trunc('second',clock_timestamp())-threshold0*interval '1 second') AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"'),
      'observed_at',to_char(date_trunc('second',clock_timestamp()) AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"')),
     'expect','REPAIR','effect','CORREGIR')
  )) LOOP
   name0:=case0->>'name';
   BEGIN
    IF case0 ? 'observation' THEN INSERT INTO pg_temp.p3b_provider VALUES('ZZT-P3B',name0,case0->'observation',subject0);END IF;
    r:=pg_temp.p3b_call('ZZT-P3B',name0,coalesce(case0->'claim',case0->'observation'));
    ok:=pg_temp.p3b_verify(r,case0->>'expect','ALLOW_WITH_UNDETERMINED',name0 IN ('wait','repair','stalled'))
       AND r#>>'{d06_ci,decision}'=case0->>'effect';
    IF name0 IN ('wait','repair','stalled') THEN ok:=ok AND EXISTS(SELECT 1 FROM jsonb_array_elements(r#>'{d06_ci,applied}') v WHERE v->>'effect'=case0->>'effect' AND nullif(v->>'action','') IS NOT NULL); END IF;
    IF name0='repair' THEN ok:=ok AND r#>'{d06_ci,package_evaluation,observation_projection,validation_report}'=report0
      AND (r#>'{d06_ci,validation_report,failures}') @> (report0->'failures');END IF;
    IF name0='stalled' THEN ok:=ok AND EXISTS(SELECT 1 FROM jsonb_array_elements(r#>'{d06_ci,repair,actions}') v
      WHERE v->>'code'='TIMEOUT_RETRY_CI_STALLED' AND v->>'action' LIKE '%relanzar la corrida%') AND r#>'{d06_ci,wait}'='null'::jsonb;END IF;
    IF name0='wait' THEN ok:=ok AND r#>>'{d06_ci,wait,next_action}'='RECONSULT_SAME_SUBJECT'
      AND r#>>'{d06_ci,wait,next_tick_at}' IS NOT NULL AND r#>>'{d06_ci,wait,timeout_action}' IS NOT NULL;END IF;
    IF name0='forged_success' THEN
     ok:=ok AND jsonb_array_length(r#>'{d06_ci,applied}')=0 AND r#>'{d06_ci,wait,backoff_seconds}'='5'::jsonb
       AND r#>>'{d06_ci,wait,next_action}'='RECONSULT_SAME_SUBJECT'
       AND jsonb_array_length(r#>'{d06_ci,read_failures}')=2
       AND EXISTS(SELECT 1 FROM jsonb_array_elements(r#>'{d06_ci,validation_report,failures}') v
         WHERE v->>'code'='TIMEOUT_RETRY_CI_READER_RETRY' AND nullif(v->>'action','') IS NOT NULL);
    END IF;
    IF name0 IN ('wrong_subject','invalid_claim','wrong_sha') THEN
      ok:=ok AND jsonb_array_length(r#>'{d06_ci,applied}')=0 AND r#>>'{d06_ci,source_state}'='REJECTED'
       AND r#>'{d06_ci,wait}'='null'::jsonb
       AND EXISTS(SELECT 1 FROM jsonb_array_elements(r#>'{d06_ci,validation_report,failures}') v
         WHERE v->>'code'='TIMEOUT_RETRY_CI_OBSERVATION_INVALID' AND nullif(v->>'action','') IS NOT NULL);
    END IF;
    RAISE NOTICE 'D06_P3B_CASE %',jsonb_build_object('name',name0,'ok',coalesce(ok,false),'response',r);
   EXCEPTION WHEN OTHERS THEN GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT;
    RAISE NOTICE 'D06_P3B_CASE %',jsonb_build_object('name',name0,'ok',false,'error',msg);
   END;
  END LOOP;
  r:=pg_temp.p3b_call('ZZT-P3B','forged_success',NULL,false);
  RAISE NOTICE 'D06_P3B_CASE %',jsonb_build_object('name','omission_no_bypass','ok',
   pg_temp.p3b_verify(r,'WAIT','ALLOW_WITH_UNDETERMINED',false)
     AND r#>'{d06_ci,wait,backoff_seconds}'='10'::jsonb AND r#>>'{d06_ci,wait,next_tick_at}' IS NOT NULL,'response',r);
  -- The same run is re-read at another tick. Its deadline cannot grow.
  row0:=r;
  r:=pg_temp.p3b_call('ZZT-P3B','forged_success',NULL,true);
  RAISE NOTICE 'D06_P3B_CASE %',jsonb_build_object('name','reader_backoff','ok',
    pg_temp.p3b_verify(r,'WAIT','ALLOW_WITH_UNDETERMINED',false)
    AND r#>'{d06_ci,wait,backoff_seconds}'='20'::jsonb AND r#>>'{d06_ci,deadline}'=row0#>>'{d06_ci,deadline}','response',r);
  UPDATE public.lf_operation_execution SET lease_expires_at=clock_timestamp()-interval '1 second' WHERE execution_id='ZZT-P3B';
  r:=pg_temp.p3b_call('ZZT-P3B','forged_success',NULL,false);
  RAISE NOTICE 'D06_P3B_CASE %',jsonb_build_object('name','expired_wait','ok',
    pg_temp.p3b_verify(r,'REPAIR','ALLOW_WITH_UNDETERMINED',false)
     AND r#>'{d06_ci,wait}'='null'::jsonb AND r#>>'{d06_ci,repair,next_action}'='D07_CORRECT_SAME_CARRIER'
     AND EXISTS(SELECT 1 FROM jsonb_array_elements(r#>'{d06_ci,repair,actions}') v
       WHERE v->>'code'='TIMEOUT_RETRY_CI_READER_EXHAUSTED' AND nullif(v->>'action','') IS NOT NULL),'response',r);
  -- Valid CI still pending when the carrier deadline expires: corrective exit.
  r:=pg_temp.p3b_call('ZZT-P3B','wait',obs,true);
  RAISE NOTICE 'D06_P3B_CASE %',jsonb_build_object('name','pending_deadline','ok',
   pg_temp.p3b_verify(r,'REPAIR','ALLOW_WITH_UNDETERMINED',true) AND r#>'{d06_ci,wait}'='null'::jsonb
    AND EXISTS(SELECT 1 FROM jsonb_array_elements(r#>'{d06_ci,repair,actions}') v WHERE v->>'code'='TIMEOUT_RETRY_CI_WAIT_EXPIRED'),'response',r);
  RAISE EXCEPTION USING ERRCODE='P3B02',MESSAGE='ROLLBACK_DUE_FIXTURES';
 EXCEPTION WHEN SQLSTATE 'P3B02' THEN NULL; WHEN OTHERS THEN GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT;
  RAISE NOTICE 'D06_P3B_SETUP_ERROR %',msg;
 END;
 -- Independent single-effect fixtures use the same condition/parameter and real
 -- proposal/judgment/promotion path as P3, with zero-day fixture-only deadlines.
 FOR case0 IN SELECT value FROM jsonb_array_elements(
  '[{"name":"block","effect":"BLOQUEAR","op":"<","offset":-1,"other":0,"expect":"BLOCK"},{"name":"permit","effect":"PERMITIR","op":">=","offset":0,"other":-1,"expect":"ALLOW_WITH_UNDETERMINED"}]'::jsonb) LOOP
  name0:=case0->>'name';
  BEGIN
   payload:=(requests->0->'payload')||jsonb_build_object('codigo','ZZT_P3B_'||upper(name0),'clave','zzt_p3b_'||name0,
    'alcance','ETAPA.ADMISION','modo','HEREDA','efecto',case0->>'effect','codigo_resultado','TIMEOUT_RETRY_P3B_'||upper(name0),
    'titulo','Prueba aislada de transición '||name0,'descripcion','Fixture aislado de transición oficial, sin publicación real.',
    'condicion',jsonb_build_object('op','y','izq',jsonb_build_object('op','=','izq',jsonb_build_object('hecho','ci_observation_state'),'der',jsonb_build_object('lit','TERMINAL_PASS')),
     'der',jsonb_build_object('op',case0->>'op','izq',jsonb_build_object('hecho','ci_run_age_seconds'),'der',jsonb_build_object('param','NUCLEO.CI_STALL_AFTER_SECONDS'))),
    'pruebas',jsonb_build_array(
     jsonb_build_object('casuistica','SE_CUMPLE','entrada',jsonb_build_object('ci_observation_state','TERMINAL_PASS','ci_run_age_seconds',jsonb_build_object('param','NUCLEO.CI_STALL_AFTER_SECONDS','mas',case0->'offset')),'esperado',true),
     jsonb_build_object('casuistica','NO_SE_CUMPLE','entrada',jsonb_build_object('ci_observation_state','TERMINAL_PASS','ci_run_age_seconds',jsonb_build_object('param','NUCLEO.CI_STALL_AFTER_SECONDS','mas',case0->'other')),'esperado',false),
     jsonb_build_object('casuistica','NO_SE_CUMPLE','entrada',jsonb_build_object('ci_observation_state','NONTERMINAL','ci_run_age_seconds',jsonb_build_object('param','NUCLEO.CI_STALL_AFTER_SECONDS','mas',case0->'offset')),'esperado',false)));
   INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion) VALUES
    (payload->>'codigo_resultado','MODULO.D06','Fixture P3b de efecto '||name0,'Resolver condición y conservar el gate previo.');
   PERFORM pg_temp.p3b_fixture_publish(payload,context0,0);
   good:=obs||jsonb_build_object('status','completed','conclusion','success','created_at',
    to_char((date_trunc('second',clock_timestamp())-(threshold0+(case0->>'offset')::int)*interval '1 second') AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"'),
    'observed_at',to_char(date_trunc('second',clock_timestamp()) AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"'));
   INSERT INTO pg_temp.p3b_provider VALUES('ZZT-P3B',name0,good,subject0);
   r:=pg_temp.p3b_call('ZZT-P3B',name0,good);
   RAISE NOTICE 'D06_P3B_CASE %',jsonb_build_object('name',name0,'ok',
    pg_temp.p3b_verify(r,case0->>'expect','ALLOW_WITH_UNDETERMINED',true)
     AND r#>>'{d06_ci,decision}'=case0->>'effect','response',r);
   IF name0='permit' THEN
    INSERT INTO pg_temp.p3b_provider VALUES('ZZT-P3B','guarded',good,subject0);
    r:=pg_temp.p3b_call('ZZT-P3B','guarded',good);
    RAISE NOTICE 'D06_P3B_CASE %',jsonb_build_object('name','legacy_block_preserved','ok',
     pg_temp.p3b_verify(r,'BLOCK','BLOCK',true) AND r#>>'{d06_ci,decision}'='PERMITIR'
       AND (r->'codes' ? 'FIXTURE_LEGACY_GUARD'),'response',r);
   END IF;
   RAISE EXCEPTION USING ERRCODE='P3B03',MESSAGE='ROLLBACK_SINGLE_EFFECT_FIXTURE';
  EXCEPTION WHEN SQLSTATE 'P3B03' THEN NULL; WHEN OTHERS THEN GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT;
   RAISE NOTICE 'D06_P3B_CASE %',jsonb_build_object('name',name0,'ok',false,'error',msg);
  END;
 END LOOP;
END $cases$;
