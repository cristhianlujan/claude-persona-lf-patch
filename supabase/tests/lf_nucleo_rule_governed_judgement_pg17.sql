-- Isolated PG17, real cryptographic verification with ephemeral fixture key.
BEGIN;
DO $test$
DECLARE p jsonb; req jsonb; r jsonb; first0 jsonb; j jsonb; hp text; v int; n int:=0; k int; token text; code0 text:='R_P2A_PROBE'; before0 bigint;
BEGIN
 SELECT (v.ficha-'aplicabilidad')||jsonb_build_object('codigo',code0,'clave','r_p2a_probe','tipo','NUEVA','alcance','ETAPA.ADMISION','modo','HEREDA','impacto','REVISAR','plazo_dias',14,'codigo_resultado','NUCLEO_EFECTO_INVALIDO',
  'origen',v.origen||jsonb_build_object('proponente','GPT'),
  'pruebas',(SELECT jsonb_agg(jsonb_build_object('casuistica',t.casuistica,'entrada',t.entrada,'esperado',t.esperado) ORDER BY t.n) FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=v.regla AND t.version=v.version))
 INTO p FROM plataforma.nucleo_regla_versiones v WHERE v.regla='ZERO_COST_ONLY' AND v.estado='PUBLICADA' AND v.vigente_hasta IS NULL;
 req:=jsonb_build_object('schema_version','LF_NUCLEO_RULE_REQUEST_V1','op','proponer','regla',code0,'expected_version',0,'expected_hash',NULL,'payload',p);
 r:=public.lf_nucleo_rule_governed_v1(req,req::text,encode(sha256(convert_to(req::text,'UTF8')),'hex'),current_setting('lf.r_p2_valid'));
 IF r#>>'{receipt,disposition}' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'R_P2A_PROPOSE %',r;END IF;n:=n+1;
 v:=(r#>>'{receipt,version}')::int; hp:=r#>>'{receipt,package_sha256}';
 SELECT jsonb_build_object('regla',code0,'hash_evaluado',hp,'veredicto','PASS','puntajes',jsonb_object_agg(codigo,jsonb_build_object('puntaje',1)),'juez','CLAUDE','modo','INDEPENDIENTE','revisor_es_productor',false,'llamadas_modelo',1,'evidencia_ref','pg17://synthetic-rubric-test-only') INTO j FROM plataforma.nucleo_rubrica WHERE estado='ACTIVO';
 req:=req||jsonb_build_object('op','juzgar','expected_version',v,'expected_hash',hp,'payload',j);
 IF private.fn_lf_typed_evidence_payload_valid_v3('LF_NUCLEO_RULE_REQUEST_V1',req) IS NOT TRUE THEN RAISE EXCEPTION 'R_P2A_G05';END IF;n:=n+1;
 p:=jsonb_set(req,'{payload,juez}','"GPT"');r:=public.lf_nucleo_rule_governed_v1(p,p::text,encode(sha256(convert_to(p::text,'UTF8')),'hex'),current_setting('lf.r_p2_other'));
 IF r#>>'{result,code}' IS DISTINCT FROM 'NUCLEO_JUICIO_NO_INDEPENDIENTE' OR length(r#>>'{result,action}')<10 OR EXISTS(SELECT 1 FROM plataforma.nucleo_juicios WHERE regla=code0) THEN RAISE EXCEPTION 'R_P2A_SELF %',r;END IF;n:=n+1;
 p:=req||jsonb_build_object('expected_hash',repeat('f',64));r:=public.lf_nucleo_rule_governed_v1(p,p::text,encode(sha256(convert_to(p::text,'UTF8')),'hex'),current_setting('lf.r_p2_extra1'));
 IF r->>'code' IS DISTINCT FROM 'NUCLEO_REQUEST_PIN_STALE' OR EXISTS(SELECT 1 FROM plataforma.nucleo_juicios WHERE regla=code0) THEN RAISE EXCEPTION 'R_P2A_STALE %',r;END IF;n:=n+1;
 token:=current_setting('lf.r_p2_extra2');r:=public.lf_nucleo_rule_governed_v1(req,req::text,encode(sha256(convert_to(req::text,'UTF8')),'hex'),token);
 IF r#>>'{receipt,disposition}' IS DISTINCT FROM 'JUICIO_REGISTRADO' OR private.fn_lf_typed_evidence_payload_valid_v3('nucleo-rule-governed-receipt/v1',r->'receipt') IS NOT TRUE OR (SELECT count(*) FROM plataforma.nucleo_juicios WHERE regla=code0 AND version=v AND juez='CLAUDE' AND hash_evaluado=hp)<>1 THEN RAISE EXCEPTION 'R_P2A_JUDGE %',r;END IF;n:=n+1;
 first0:=r;SELECT count(*) INTO before0 FROM public.lf_eventos;
 r:=public.lf_nucleo_rule_governed_v1(req,req::text,encode(sha256(convert_to(req::text,'UTF8')),'hex'),token);
 IF r->>'replayed' IS DISTINCT FROM 'true' OR r->'receipt' IS DISTINCT FROM first0->'receipt' OR (SELECT count(*) FROM public.lf_eventos)<>before0 OR (SELECT count(*) FROM plataforma.nucleo_juicios WHERE regla=code0)<>1 THEN RAISE EXCEPTION 'R_P2A_REPLAY %',r;END IF;n:=n+1;
 p:=req||jsonb_build_object('op','promover','payload','{}'::jsonb);
 r:=public.lf_nucleo_rule_governed_v1(p,p::text,encode(sha256(convert_to(p::text,'UTF8')),'hex'),current_setting('lf.r_p2_extra3'));
 IF r#>>'{receipt,disposition}' IS DISTINCT FROM 'PROMOVIDA_AUTO' OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones x WHERE x.regla=code0 AND x.version=v AND x.estado='PUBLICADA' AND x.publicada_desde<=now() AND x.exigible_desde=x.publicada_desde+interval '14 days' AND x.exigible_desde>now()) THEN RAISE EXCEPTION 'R_P2A_PROMOTE %',r;END IF;n:=n+1;
 IF n<>7 THEN RAISE EXCEPTION 'R_P2A_COUNT';END IF;
 RAISE NOTICE 'R_P2A_PG17_PASS 7/7; fixture only; rollback';
END $test$;
ROLLBACK;
