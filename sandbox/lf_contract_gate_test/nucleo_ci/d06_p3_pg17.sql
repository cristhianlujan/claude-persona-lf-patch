-- Test-only fixture publication in disposable PG17; caller wraps in ROLLBACK.
DO $p3_test$
DECLARE req jsonb; payload jsonb; meta jsonb; refs jsonb; pts jsonb; q jsonb; e jsonb;
 context0 jsonb:=jsonb_build_object('operation_code','P3_FIXTURE','operation_revision_sha256',repeat('a',64),
 'lifecycle_stage','E1','event_contract_ref','fixture/ci-observation','effect_scope','NO_EFFECT');
 subject0 jsonb:='{"repository":"fixture/any-repo","pr":37,"head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","run_id":"9001","run_attempt":1,"workflow_ref":".github/workflows/pase.yml","check_name":"PASE"}';
 obs0 jsonb; report0 jsonb:='{"verdict":"FAIL","failures":[{"domain":"G05","code":"SHAPE_FAIL","action":"Correct shape"},{"domain":"PG17","code":"TEST_FAIL","action":"Correct test"}],"failure_count":2,"domains_not_run":[]}';
 threshold0 numeric:=plataforma.nucleo_param_valor_v1('NUCLEO.CI_STALL_AFTER_SECONDS')::numeric;
 due_at timestamptz; at0 timestamptz:=transaction_timestamp(); at_case timestamptz;
 cases0 jsonb; case0 jsonb; got jsonb; ok boolean; msg text; name0 text;
 requests jsonb:=current_setting('lf.r_p2b_requests')::jsonb;
BEGIN
 obs0:=subject0||jsonb_build_object('evidence_schema_version','ci-run-observation/v1','status','in_progress','conclusion',NULL,
 'created_at','2026-12-01T00:00:00Z','observed_at','2026-12-01T00:00:01Z','validation_report',NULL);
 got:=private.lf_d06_package_enforcement_v1(context0,obs0,subject0,at0,at0+interval '1 minute');
 ok:=got->>'decision'='LEGACY' AND jsonb_array_length(got->'selected_rules')=0 AND got->>'package_digest' ~ '^[0-9a-f]{64}
 RAISE NOTICE 'D06_P3_CASE %',jsonb_build_object('name','legacy_empty','ok',coalesce(ok,false),'response',got);
 BEGIN
 FOR req IN SELECT value FROM jsonb_array_elements(requests) LOOP
  payload:=req->'payload';
  SELECT jsonb_object_agg(f,'CALLER_EVIDENCE/ci-run-observation/v1/'||f) INTO refs FROM
   (SELECT DISTINCT value#>>'{}' f FROM jsonb_path_query(payload->'condicion','$.**.hecho') x(value)) s;
  meta:=jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','binding_state','BOUND','groups',
    jsonb_build_array(jsonb_build_object('condition_path','[]'::jsonb,'fact_resolver_refs',refs,'moments',
    jsonb_build_array(jsonb_build_object('context',context0,'disposition','APPLICABLE_DUE')))));
  q:=plataforma.nucleo_regla_proponer_v1(payload||jsonb_build_object('aplicabilidad',meta),true);
  IF q->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'D06_FIXTURE_PROPOSAL % %',req->>'regla',q;END IF;
  e:=plataforma.nucleo_regla_evaluar_v1(req->>'regla',false);
  SELECT jsonb_object_agg(codigo,jsonb_build_object('puntaje',1)) INTO pts FROM plataforma.nucleo_rubrica WHERE estado='ACTIVO';
  PERFORM plataforma.nucleo_juicio_registrar_v1(jsonb_build_object('regla',req->>'regla','hash_evaluado',e->>'hash_paquete',
   'veredicto','PASS','juez','AUTOTEST_P3','modo','CONTEXTO_ACTUAL','revisor_es_productor',false,'llamadas_modelo',0,
   'evidencia_ref','sandbox fixture P3 rollback only','puntajes',pts));
  e:=plataforma.nucleo_regla_promover_v1(req->>'regla');
  IF e->>'resultado'='PENDIENTE_DECISION' THEN
   e:=plataforma.nucleo_regla_promover_v1(req->>'regla',jsonb_build_object('autoridad',payload->>'autoridad','decision','APROBAR',
    'motivo','Test-only isolated fixture, rolled back; no owner authority claimed'));
  END IF;
  IF e->>'resultado' NOT IN ('PROMOVIDA_AUTO','PROMOVIDA_MANUAL') THEN RAISE EXCEPTION 'D06_FIXTURE_PROMOTION % %',req->>'regla',e;END IF;
 END LOOP;
 SELECT max(v.exigible_desde) INTO due_at FROM plataforma.nucleo_regla_versiones v
 WHERE v.regla IN (SELECT value->>'regla' FROM jsonb_array_elements(requests)) AND v.estado='PUBLICADA';
 IF due_at IS NULL OR due_at<=at0 THEN RAISE EXCEPTION 'D06_FIXTURE_SHADOW_BOUNDARY';END IF;
 cases0:=jsonb_build_array(
  jsonb_build_object('name','shadow','at',at0,'observation',obs0,'expected','LEGACY'),
  jsonb_build_object('name','no_run','at',due_at,'observation',NULL,'expected','ESPERAR'),
  jsonb_build_object('name','queued','at',due_at,'observation',obs0||'{"status":"queued"}','expected','ESPERAR'),
  jsonb_build_object('name','running','at',due_at,'observation',obs0,'expected','ESPERAR'),
  jsonb_build_object('name','stalled','at',due_at,'observation',obs0||jsonb_build_object('observed_at',
    to_char(('2026-12-01 00:00:00+00'::timestamptz+threshold0*interval '1 second') AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"')),'expected','CORREGIR'),
  jsonb_build_object('name','rejected','at',due_at,'observation',obs0||jsonb_build_object('status','completed','conclusion','failure','validation_report',report0),'expected','CORREGIR'),
  jsonb_build_object('name','success','at',due_at,'observation',obs0||'{"status":"completed","conclusion":"success"}','expected','LEGACY'),
  jsonb_build_object('name','unclassified','at',due_at,'observation',obs0,'expected','ESPERAR'),
  jsonb_build_object('name','wait_expired','at',due_at,'observation',obs0,'expected','ESPERAR'));
 FOR case0 IN SELECT value FROM jsonb_array_elements(cases0) LOOP
  name0:=case0->>'name';at_case:=(case0->>'at')::timestamptz;
  BEGIN
   got:=private.lf_d06_package_enforcement_v1(CASE WHEN name0='unclassified' THEN context0||'{"event_contract_ref":"fixture/unclassified"}' ELSE context0 END,
    NULLIF(case0->'observation','null'::jsonb),subject0,at_case,CASE WHEN name0='wait_expired' THEN at_case ELSE at_case+interval '1 minute' END);
   ok:=got->>'decision'=case0->>'expected' AND got->'terminal_response_allowed'='false'::jsonb
    AND got->'effect_authority'='false'::jsonb AND got->'legacy_gate_preserved'='true'::jsonb
    AND got->>'package_digest' ~ '^[a-f0-9]{64}$'
    AND got->>'receipt_sha256'=encode(sha256(convert_to((got-'receipt_sha256')::text,'UTF8')),'hex');
   ok:=ok AND got#>'{observation_projection,g05,verified}'=to_jsonb(name0<>'no_run')
     AND got#>'{observation_projection,g05,subject_verified}'=to_jsonb(name0<>'no_run')
     AND got#>'{observation_projection,fact_authority_verified}'='false'::jsonb;
   IF name0='shadow' THEN ok:=ok AND jsonb_array_length(got->'shadow')=3 AND jsonb_array_length(got->'applied')=0
     AND EXISTS(SELECT 1 FROM jsonb_array_elements(got->'shadow') x WHERE x->>'effect'='ESPERAR' AND x->>'result'='MATCH');END IF;
   IF name0 IN ('no_run','queued','running','wait_expired') THEN ok:=ok AND EXISTS(
     SELECT 1 FROM jsonb_array_elements(got->'applied') x WHERE x->>'effect'='ESPERAR' AND nullif(x->>'action','') IS NOT NULL);END IF;
   IF name0 IN ('stalled','rejected') THEN ok:=ok AND EXISTS(
     SELECT 1 FROM jsonb_array_elements(got->'applied') x WHERE x->>'effect'='CORREGIR' AND nullif(x->>'action','') IS NOT NULL);END IF;
   IF name0='rejected' THEN ok:=ok AND got#>'{observation_projection,validation_report}'=report0;END IF;
   IF name0='unclassified' THEN ok:=ok AND got#>>'{validation_report,verdict}'='FAIL' AND (got#>>'{validation_report,failure_count}')::int>0;END IF;
   IF name0='wait_expired' THEN ok:=ok AND got#>'{wait,retry_allowed}'='false'::jsonb AND got#>>'{wait,next_action}'='RECOVER_AUTHORIZED_CONTINUATION';END IF;
   IF name0 IN ('no_run','queued','running') THEN ok:=ok AND got#>'{wait,retry_allowed}'='true'::jsonb;END IF;
   RAISE NOTICE 'D06_P3_CASE %',jsonb_build_object('name',name0,'ok',coalesce(ok,false),'response',got);
  EXCEPTION WHEN OTHERS THEN GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT;
   RAISE NOTICE 'D06_P3_CASE %',jsonb_build_object('name',name0,'ok',false,'error',msg);
  END;
 END LOOP;
  RAISE EXCEPTION USING ERRCODE='P3001', MESSAGE='ROLLBACK_P2B_FIXTURE_ONLY';
 EXCEPTION WHEN SQLSTATE 'P3001' THEN NULL;
 END;
 -- Additional rules effective in MODULO.D06; each is proposed, promoted,
 -- consumed, and rolled back independently. Never disable the contradiction guard.
 -- The preceding three P2b fixture publications were rolled back first.
 -- Control 19 requires TRANSVERSAL at AMBITO/GLOBAL; use ETAPA.ADMISION/HEREDA,
 -- exactly as the published P2b route, rather than bypassing the proposal gate.
 -- They match terminal success below and at/above the existing CI age parameter. Both use the
 -- existing fact catalog and G05 projector; no change to the official rules.
 FOR case0 IN SELECT value FROM jsonb_array_elements(
  '[{"name":"block","effect":"BLOQUEAR","op":"<","offset":-1,"other":0},{"name":"permit","effect":"PERMITIR","op":">=","offset":0,"other":-1}]'::jsonb) LOOP
  name0:=case0->>'name';
  BEGIN
  payload:=(requests->0->'payload')||jsonb_build_object(
   'codigo','ZZT_P3_'||upper(name0),'clave','zzt_p3_'||name0,
   'alcance','ETAPA.ADMISION','modo','HEREDA','efecto',case0->>'effect',
   'codigo_resultado','TIMEOUT_RETRY_P3_'||upper(name0),
   'titulo','Prueba aislada del efecto '||name0,
   'descripcion','Fixture aislado de proyección de efectos en PG17. No constituye regla oficial.',
   'condicion',jsonb_build_object('op','y','izq',jsonb_build_object('op','=','izq',jsonb_build_object('hecho','ci_observation_state'),'der',jsonb_build_object('lit','TERMINAL_PASS')),
      'der',jsonb_build_object('op',case0->>'op','izq',jsonb_build_object('hecho','ci_run_age_seconds'),'der',jsonb_build_object('param','NUCLEO.CI_STALL_AFTER_SECONDS'))),
   'pruebas',jsonb_build_array(
     jsonb_build_object('casuistica','SE_CUMPLE','entrada',jsonb_build_object('ci_observation_state','TERMINAL_PASS','ci_run_age_seconds',jsonb_build_object('param','NUCLEO.CI_STALL_AFTER_SECONDS','mas',case0->'offset')),'esperado',true),
     jsonb_build_object('casuistica','NO_SE_CUMPLE','entrada',jsonb_build_object('ci_observation_state','TERMINAL_PASS','ci_run_age_seconds',jsonb_build_object('param','NUCLEO.CI_STALL_AFTER_SECONDS','mas',case0->'other')),'esperado',false),
     jsonb_build_object('casuistica','NO_SE_CUMPLE','entrada',jsonb_build_object('ci_observation_state','NONTERMINAL','ci_run_age_seconds',jsonb_build_object('param','NUCLEO.CI_STALL_AFTER_SECONDS','mas',case0->'offset')),'esperado',false)),
   'aplicabilidad',jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','binding_state','BOUND','groups',jsonb_build_array(
    jsonb_build_object('condition_path','[]'::jsonb,'fact_resolver_refs',jsonb_build_object('ci_observation_state','CALLER_EVIDENCE/ci-run-observation/v1/ci_observation_state','ci_run_age_seconds','CALLER_EVIDENCE/ci-run-observation/v1/ci_run_age_seconds'),
    'moments',jsonb_build_array(jsonb_build_object('context',context0,'disposition','APPLICABLE_DUE'))))));
  INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion) VALUES
   (payload->>'codigo_resultado','MODULO.D06','Fixture P3 de efecto '||name0,'Resolver la condición de prueba y consultar el gate previo.');
  q:=plataforma.nucleo_regla_proponer_v1(payload,true);
  IF q->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'D06_EFFECT_FIXTURE_PROPOSAL % %',name0,q;END IF;
  e:=plataforma.nucleo_regla_evaluar_v1(payload->>'codigo',false);
  SELECT jsonb_object_agg(codigo,jsonb_build_object('puntaje',1)) INTO pts FROM plataforma.nucleo_rubrica WHERE estado='ACTIVO';
  PERFORM plataforma.nucleo_juicio_registrar_v1(jsonb_build_object('regla',payload->>'codigo','hash_evaluado',e->>'hash_paquete',
   'veredicto','PASS','juez','AUTOTEST_P3','modo','CONTEXTO_ACTUAL','revisor_es_productor',false,'llamadas_modelo',0,
   'evidencia_ref','sandbox fixture P3 rollback only','puntajes',pts));
  e:=plataforma.nucleo_regla_promover_v1(payload->>'codigo');
  IF e->>'resultado'='PENDIENTE_DECISION' THEN
   e:=plataforma.nucleo_regla_promover_v1(payload->>'codigo',jsonb_build_object('autoridad',payload->>'autoridad','decision','APROBAR','motivo','Fixture isolated PG17 rollback only'));
  END IF;
  IF e->>'resultado' NOT IN ('PROMOVIDA_AUTO','PROMOVIDA_MANUAL') THEN RAISE EXCEPTION 'D06_EFFECT_FIXTURE_PROMOTION % %',name0,e;END IF;
   SELECT max(exigible_desde) INTO at_case FROM plataforma.nucleo_regla_versiones
     WHERE regla=payload->>'codigo' AND estado='PUBLICADA';
   got:=private.lf_d06_package_enforcement_v1(context0,obs0||jsonb_build_object('status','completed','conclusion','success','observed_at',
    to_char(('2026-12-01 00:00:00+00'::timestamptz+(threshold0+(case0->>'offset')::int)*interval '1 second') AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"')),
    subject0,at_case,at_case+interval '1 minute');
   ok:=got->>'decision'=case0->>'effect' AND got->'effect_authority'='false'::jsonb
    AND got->'legacy_gate_preserved'='true'::jsonb AND got->'terminal_response_allowed'='false'::jsonb
    AND got#>'{observation_projection,g05,verified}'='true'::jsonb
    AND got#>'{observation_projection,g05,subject_verified}'='true'::jsonb
    AND EXISTS(SELECT 1 FROM plataforma.nucleo_reglas_efectivas_v1('MODULO.D06',at_case) x WHERE x.regla='ZZT_P3_'||upper(name0))
    AND EXISTS(SELECT 1 FROM jsonb_array_elements(got->'applied') x WHERE x->>'rule_code'='ZZT_P3_'||upper(name0)
      AND x->>'effect'=case0->>'effect' AND x->>'action' IS NOT NULL)
    AND got->>'receipt_sha256'=encode(sha256(convert_to((got-'receipt_sha256')::text,'UTF8')),'hex');
   RAISE NOTICE 'D06_P3_CASE %',jsonb_build_object('name',name0,'ok',coalesce(ok,false),'response',got);
   RAISE EXCEPTION USING ERRCODE='P3002',MESSAGE='ROLLBACK_SINGLE_EFFECT_FIXTURE_ONLY';
  EXCEPTION WHEN SQLSTATE 'P3002' THEN NULL;
   WHEN OTHERS THEN GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT;
    RAISE NOTICE 'D06_P3_CASE %',jsonb_build_object('name',name0,'ok',false,'error',msg);
  END;
 END LOOP;
END $p3_test$;

   AND got#>'{observation_projection,g05,verified}'='true'::jsonb
   AND got#>'{observation_projection,g05,subject_verified}'='true'::jsonb
   AND got#>'{observation_projection,fact_authority_verified}'='false'::jsonb;
 -- Exercise bad shape and foreign subject without granting authority or changing the empty-package gate.
 q:=private.lf_d06_package_enforcement_v1(context0,obs0||'{"run_attempt":"invalid"}'::jsonb,subject0,at0,at0+interval '1 minute');
 ok:=ok AND q#>'{observation_projection,g05,verified}'='false'::jsonb AND q#>>'{observation_projection,facts,ci_observation_state}'='UNDETERMINED';
 q:=private.lf_d06_package_enforcement_v1(context0,obs0,subject0||'{"run_id":"9002"}'::jsonb,at0,at0+interval '1 minute');
 ok:=ok AND q#>'{observation_projection,g05,verified}'='true'::jsonb AND q#>'{observation_projection,g05,subject_verified}'='false'::jsonb
   AND q#>>'{observation_projection,facts,ci_observation_state}'='UNDETERMINED';
 RAISE NOTICE 'D06_P3_CASE %',jsonb_build_object('name','legacy_empty','ok',coalesce(ok,false),'response',got);
 BEGIN
 FOR req IN SELECT value FROM jsonb_array_elements(requests) LOOP
  payload:=req->'payload';
  SELECT jsonb_object_agg(f,'CALLER_EVIDENCE/ci-run-observation/v1/'||f) INTO refs FROM
   (SELECT DISTINCT value#>>'{}' f FROM jsonb_path_query(payload->'condicion','$.**.hecho') x(value)) s;
  meta:=jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','binding_state','BOUND','groups',
    jsonb_build_array(jsonb_build_object('condition_path','[]'::jsonb,'fact_resolver_refs',refs,'moments',
    jsonb_build_array(jsonb_build_object('context',context0,'disposition','APPLICABLE_DUE')))));
  q:=plataforma.nucleo_regla_proponer_v1(payload||jsonb_build_object('aplicabilidad',meta),true);
  IF q->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'D06_FIXTURE_PROPOSAL % %',req->>'regla',q;END IF;
  e:=plataforma.nucleo_regla_evaluar_v1(req->>'regla',false);
  SELECT jsonb_object_agg(codigo,jsonb_build_object('puntaje',1)) INTO pts FROM plataforma.nucleo_rubrica WHERE estado='ACTIVO';
  PERFORM plataforma.nucleo_juicio_registrar_v1(jsonb_build_object('regla',req->>'regla','hash_evaluado',e->>'hash_paquete',
   'veredicto','PASS','juez','AUTOTEST_P3','modo','CONTEXTO_ACTUAL','revisor_es_productor',false,'llamadas_modelo',0,
   'evidencia_ref','sandbox fixture P3 rollback only','puntajes',pts));
  e:=plataforma.nucleo_regla_promover_v1(req->>'regla');
  IF e->>'resultado'='PENDIENTE_DECISION' THEN
   e:=plataforma.nucleo_regla_promover_v1(req->>'regla',jsonb_build_object('autoridad',payload->>'autoridad','decision','APROBAR',
    'motivo','Test-only isolated fixture, rolled back; no owner authority claimed'));
  END IF;
  IF e->>'resultado' NOT IN ('PROMOVIDA_AUTO','PROMOVIDA_MANUAL') THEN RAISE EXCEPTION 'D06_FIXTURE_PROMOTION % %',req->>'regla',e;END IF;
 END LOOP;
 SELECT max(v.exigible_desde) INTO due_at FROM plataforma.nucleo_regla_versiones v
 WHERE v.regla IN (SELECT value->>'regla' FROM jsonb_array_elements(requests)) AND v.estado='PUBLICADA';
 IF due_at IS NULL OR due_at<=at0 THEN RAISE EXCEPTION 'D06_FIXTURE_SHADOW_BOUNDARY';END IF;
 cases0:=jsonb_build_array(
  jsonb_build_object('name','shadow','at',at0,'observation',obs0,'expected','LEGACY'),
  jsonb_build_object('name','no_run','at',due_at,'observation',NULL,'expected','ESPERAR'),
  jsonb_build_object('name','queued','at',due_at,'observation',obs0||'{"status":"queued"}','expected','ESPERAR'),
  jsonb_build_object('name','running','at',due_at,'observation',obs0,'expected','ESPERAR'),
  jsonb_build_object('name','stalled','at',due_at,'observation',obs0||jsonb_build_object('observed_at',
    to_char(('2026-12-01 00:00:00+00'::timestamptz+threshold0*interval '1 second') AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"')),'expected','CORREGIR'),
  jsonb_build_object('name','rejected','at',due_at,'observation',obs0||jsonb_build_object('status','completed','conclusion','failure','validation_report',report0),'expected','CORREGIR'),
  jsonb_build_object('name','success','at',due_at,'observation',obs0||'{"status":"completed","conclusion":"success"}','expected','LEGACY'),
  jsonb_build_object('name','unclassified','at',due_at,'observation',obs0,'expected','ESPERAR'),
  jsonb_build_object('name','wait_expired','at',due_at,'observation',obs0,'expected','ESPERAR'));
 FOR case0 IN SELECT value FROM jsonb_array_elements(cases0) LOOP
  name0:=case0->>'name';at_case:=(case0->>'at')::timestamptz;
  BEGIN
   got:=private.lf_d06_package_enforcement_v1(CASE WHEN name0='unclassified' THEN context0||'{"event_contract_ref":"fixture/unclassified"}' ELSE context0 END,
    NULLIF(case0->'observation','null'::jsonb),subject0,at_case,CASE WHEN name0='wait_expired' THEN at_case ELSE at_case+interval '1 minute' END);
   ok:=got->>'decision'=case0->>'expected' AND got->'terminal_response_allowed'='false'::jsonb
    AND got->'effect_authority'='false'::jsonb AND got->'legacy_gate_preserved'='true'::jsonb
    AND got->>'package_digest' ~ '^[a-f0-9]{64}$'
    AND got->>'receipt_sha256'=encode(sha256(convert_to((got-'receipt_sha256')::text,'UTF8')),'hex');
   IF name0='shadow' THEN ok:=ok AND jsonb_array_length(got->'shadow')=3 AND jsonb_array_length(got->'applied')=0
     AND EXISTS(SELECT 1 FROM jsonb_array_elements(got->'shadow') x WHERE x->>'effect'='ESPERAR' AND x->>'result'='MATCH');END IF;
   IF name0 IN ('no_run','queued','running','wait_expired') THEN ok:=ok AND EXISTS(
     SELECT 1 FROM jsonb_array_elements(got->'applied') x WHERE x->>'effect'='ESPERAR' AND nullif(x->>'action','') IS NOT NULL);END IF;
   IF name0 IN ('stalled','rejected') THEN ok:=ok AND EXISTS(
     SELECT 1 FROM jsonb_array_elements(got->'applied') x WHERE x->>'effect'='CORREGIR' AND nullif(x->>'action','') IS NOT NULL);END IF;
   IF name0='rejected' THEN ok:=ok AND got#>'{observation_projection,validation_report}'=report0;END IF;
   IF name0='unclassified' THEN ok:=ok AND got#>>'{validation_report,verdict}'='FAIL' AND (got#>>'{validation_report,failure_count}')::int>0;END IF;
   IF name0='wait_expired' THEN ok:=ok AND got#>'{wait,retry_allowed}'='false'::jsonb AND got#>>'{wait,next_action}'='RECOVER_AUTHORIZED_CONTINUATION';END IF;
   IF name0 IN ('no_run','queued','running') THEN ok:=ok AND got#>'{wait,retry_allowed}'='true'::jsonb;END IF;
   RAISE NOTICE 'D06_P3_CASE %',jsonb_build_object('name',name0,'ok',coalesce(ok,false),'response',got);
  EXCEPTION WHEN OTHERS THEN GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT;
   RAISE NOTICE 'D06_P3_CASE %',jsonb_build_object('name',name0,'ok',false,'error',msg);
  END;
 END LOOP;
  RAISE EXCEPTION USING ERRCODE='P3001', MESSAGE='ROLLBACK_P2B_FIXTURE_ONLY';
 EXCEPTION WHEN SQLSTATE 'P3001' THEN NULL;
 END;
 -- Additional rules effective in MODULO.D06; each is proposed, promoted,
 -- consumed, and rolled back independently. Never disable the contradiction guard.
 -- The preceding three P2b fixture publications were rolled back first.
 -- Control 19 requires TRANSVERSAL at AMBITO/GLOBAL; use ETAPA.ADMISION/HEREDA,
 -- exactly as the published P2b route, rather than bypassing the proposal gate.
 -- They match terminal success below and at/above the existing CI age parameter. Both use the
 -- existing fact catalog and G05 projector; no change to the official rules.
 FOR case0 IN SELECT value FROM jsonb_array_elements(
  '[{"name":"block","effect":"BLOQUEAR","op":"<","offset":-1,"other":0},{"name":"permit","effect":"PERMITIR","op":">=","offset":0,"other":-1}]'::jsonb) LOOP
  name0:=case0->>'name';
  BEGIN
  payload:=(requests->0->'payload')||jsonb_build_object(
   'codigo','ZZT_P3_'||upper(name0),'clave','zzt_p3_'||name0,
   'alcance','ETAPA.ADMISION','modo','HEREDA','efecto',case0->>'effect',
   'codigo_resultado','TIMEOUT_RETRY_P3_'||upper(name0),
   'titulo','Prueba aislada del efecto '||name0,
   'descripcion','Fixture aislado de proyección de efectos en PG17. No constituye regla oficial.',
   'condicion',jsonb_build_object('op','y','izq',jsonb_build_object('op','=','izq',jsonb_build_object('hecho','ci_observation_state'),'der',jsonb_build_object('lit','TERMINAL_PASS')),
      'der',jsonb_build_object('op',case0->>'op','izq',jsonb_build_object('hecho','ci_run_age_seconds'),'der',jsonb_build_object('param','NUCLEO.CI_STALL_AFTER_SECONDS'))),
   'pruebas',jsonb_build_array(
     jsonb_build_object('casuistica','SE_CUMPLE','entrada',jsonb_build_object('ci_observation_state','TERMINAL_PASS','ci_run_age_seconds',jsonb_build_object('param','NUCLEO.CI_STALL_AFTER_SECONDS','mas',case0->'offset')),'esperado',true),
     jsonb_build_object('casuistica','NO_SE_CUMPLE','entrada',jsonb_build_object('ci_observation_state','TERMINAL_PASS','ci_run_age_seconds',jsonb_build_object('param','NUCLEO.CI_STALL_AFTER_SECONDS','mas',case0->'other')),'esperado',false),
     jsonb_build_object('casuistica','NO_SE_CUMPLE','entrada',jsonb_build_object('ci_observation_state','NONTERMINAL','ci_run_age_seconds',jsonb_build_object('param','NUCLEO.CI_STALL_AFTER_SECONDS','mas',case0->'offset')),'esperado',false)),
   'aplicabilidad',jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','binding_state','BOUND','groups',jsonb_build_array(
    jsonb_build_object('condition_path','[]'::jsonb,'fact_resolver_refs',jsonb_build_object('ci_observation_state','CALLER_EVIDENCE/ci-run-observation/v1/ci_observation_state','ci_run_age_seconds','CALLER_EVIDENCE/ci-run-observation/v1/ci_run_age_seconds'),
    'moments',jsonb_build_array(jsonb_build_object('context',context0,'disposition','APPLICABLE_DUE'))))));
  INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion) VALUES
   (payload->>'codigo_resultado','MODULO.D06','Fixture P3 de efecto '||name0,'Resolver la condición de prueba y consultar el gate previo.');
  q:=plataforma.nucleo_regla_proponer_v1(payload,true);
  IF q->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'D06_EFFECT_FIXTURE_PROPOSAL % %',name0,q;END IF;
  e:=plataforma.nucleo_regla_evaluar_v1(payload->>'codigo',false);
  SELECT jsonb_object_agg(codigo,jsonb_build_object('puntaje',1)) INTO pts FROM plataforma.nucleo_rubrica WHERE estado='ACTIVO';
  PERFORM plataforma.nucleo_juicio_registrar_v1(jsonb_build_object('regla',payload->>'codigo','hash_evaluado',e->>'hash_paquete',
   'veredicto','PASS','juez','AUTOTEST_P3','modo','CONTEXTO_ACTUAL','revisor_es_productor',false,'llamadas_modelo',0,
   'evidencia_ref','sandbox fixture P3 rollback only','puntajes',pts));
  e:=plataforma.nucleo_regla_promover_v1(payload->>'codigo');
  IF e->>'resultado'='PENDIENTE_DECISION' THEN
   e:=plataforma.nucleo_regla_promover_v1(payload->>'codigo',jsonb_build_object('autoridad',payload->>'autoridad','decision','APROBAR','motivo','Fixture isolated PG17 rollback only'));
  END IF;
  IF e->>'resultado' NOT IN ('PROMOVIDA_AUTO','PROMOVIDA_MANUAL') THEN RAISE EXCEPTION 'D06_EFFECT_FIXTURE_PROMOTION % %',name0,e;END IF;
   SELECT max(exigible_desde) INTO at_case FROM plataforma.nucleo_regla_versiones
     WHERE regla=payload->>'codigo' AND estado='PUBLICADA';
   got:=private.lf_d06_package_enforcement_v1(context0,obs0||jsonb_build_object('status','completed','conclusion','success','observed_at',
    to_char(('2026-12-01 00:00:00+00'::timestamptz+(threshold0+(case0->>'offset')::int)*interval '1 second') AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"')),
    subject0,at_case,at_case+interval '1 minute');
   ok:=got->>'decision'=case0->>'effect' AND got->'effect_authority'='false'::jsonb
    AND got->'legacy_gate_preserved'='true'::jsonb AND got->'terminal_response_allowed'='false'::jsonb
    AND EXISTS(SELECT 1 FROM plataforma.nucleo_reglas_efectivas_v1('MODULO.D06',at_case) x WHERE x.regla='ZZT_P3_'||upper(name0))
    AND EXISTS(SELECT 1 FROM jsonb_array_elements(got->'applied') x WHERE x->>'rule_code'='ZZT_P3_'||upper(name0)
      AND x->>'effect'=case0->>'effect' AND x->>'action' IS NOT NULL)
    AND got->>'receipt_sha256'=encode(sha256(convert_to((got-'receipt_sha256')::text,'UTF8')),'hex');
   RAISE NOTICE 'D06_P3_CASE %',jsonb_build_object('name',name0,'ok',coalesce(ok,false),'response',got);
   RAISE EXCEPTION USING ERRCODE='P3002',MESSAGE='ROLLBACK_SINGLE_EFFECT_FIXTURE_ONLY';
  EXCEPTION WHEN SQLSTATE 'P3002' THEN NULL;
   WHEN OTHERS THEN GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT;
    RAISE NOTICE 'D06_P3_CASE %',jsonb_build_object('name',name0,'ok',false,'error',msg);
  END;
 END LOOP;
END $p3_test$;
