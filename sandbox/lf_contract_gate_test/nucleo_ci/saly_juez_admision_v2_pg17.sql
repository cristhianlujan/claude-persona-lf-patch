-- Disposable PG17, no persistent judgments. Use actual historical candidate.
BEGIN;
DO $test$
DECLARE
  p jsonb; good jsonb; bad jsonb; k text:='CAL_CLARIDAD'; code text; v integer;
  score jsonb:=jsonb_build_object('puntaje',0.99,'evidencia','Ficha: texto ambiguo','argumento','No identifica el evento','correccion','Precisar el evento','observacion','Evidencia: Ficha: texto ambiguo | Argumento: No identifica el evento | Corrección: Precisar el evento');
  verdict text; expected text; i integer; got integer:=0; old_count bigint;
BEGIN
  SELECT regla,version INTO STRICT code,v FROM saly.nucleo_regla_versiones WHERE estado='CANDIDATA' ORDER BY regla LIMIT 1;
  SELECT jsonb_object_agg(codigo,jsonb_build_object('puntaje',1)) INTO good FROM saly.nucleo_rubrica WHERE estado='ACTIVO';
  SELECT count(*) INTO old_count FROM saly.nucleo_juicios;
  p:=jsonb_build_object('regla',code,'hash_evaluado',saly.nucleo_hash_paquete_v1(code,v),'juez','PG17 fixture only','modo','CONTEXTO_ACTUAL','revisor_es_productor',true,'llamadas_modelo',0,'evidencia_ref','pg17-fixture-admision-v2');
  PERFORM saly.nucleo_juicio_registrar_v1(p||jsonb_build_object('veredicto','PASS','puntajes',good));
  PERFORM saly.nucleo_juicio_registrar_v1(p||jsonb_build_object('veredicto','DEVOLVER','puntajes',jsonb_set(good,ARRAY[k],score)));
  FOR i IN 1..9 LOOP
    verdict:='DEVOLVER'; expected:='SALY_JUDGE_REASON_REQUIRED';
    CASE i
      WHEN 1 THEN bad:=jsonb_set(good,ARRAY[k],score); verdict:='PASS'; expected:='SALY_JUDGE_VERDICT_INCONSISTENT';
      WHEN 2 THEN bad:=good; expected:='SALY_JUDGE_VERDICT_INCONSISTENT';
      WHEN 3 THEN bad:=jsonb_set(good,ARRAY[k],score-'evidencia');
      WHEN 4 THEN bad:=jsonb_set(good,ARRAY[k],score-'argumento');
      WHEN 5 THEN bad:=jsonb_set(good,ARRAY[k],score-'correccion');
      WHEN 6 THEN bad:=jsonb_set(good,ARRAY[k],score||jsonb_build_object('observacion','texto libre no coincide'));
      WHEN 7 THEN bad:=jsonb_set(good,ARRAY[k],jsonb_build_object('puntaje',1,'observacion','Defecto')); verdict:='PASS'; expected:='SALY_JUDGE_VERDICT_INCONSISTENT';
      WHEN 8 THEN bad:=good||jsonb_build_object('EXTRA',jsonb_build_object('puntaje',1)); verdict:='PASS'; expected:='SALY_JUDGE_RUBRIC_INVALID';
      WHEN 9 THEN bad:=jsonb_set(good,ARRAY[k],score||jsonb_build_object('argumento','   '));
    END CASE;
    BEGIN
      PERFORM saly.nucleo_juicio_registrar_v1(p||jsonb_build_object('veredicto',verdict,'puntajes',bad));
      RAISE EXCEPTION 'SALY_ADMISION_NEGATIVE_ACCEPTED %',i;
    EXCEPTION WHEN check_violation THEN
      IF SQLERRM NOT LIKE expected||'%' THEN RAISE; END IF;
      got:=got+1;
    END;
  END LOOP;
  -- Direct insertion cannot bypass the gate either.
  BEGIN
    INSERT INTO saly.nucleo_juicios(regla,version,hash_evaluado,veredicto,calidad,semantica,coherencia,puntajes,juez,modo,revisor_es_productor,llamadas_modelo,evidencia_ref)
    VALUES(code,v,p->>'hash_evaluado','PASS',1,1,1,jsonb_set(good,ARRAY[k],score),'PG17 direct fixture','CONTEXTO_ACTUAL',true,0,'pg17-direct-negative');
    RAISE EXCEPTION 'SALY_ADMISION_DIRECT_ACCEPTED';
  EXCEPTION WHEN check_violation THEN
    IF SQLERRM NOT LIKE 'SALY_JUDGE_VERDICT_INCONSISTENT%' THEN RAISE; END IF;
    got:=got+1;
  END;
  IF got<>10 OR (SELECT count(*) FROM saly.nucleo_juicios)<>old_count+2 THEN RAISE EXCEPTION 'SALY_ADMISION_COUNT_FAILED'; END IF;
  RAISE NOTICE 'SALY_ADMISION_V2_PASS 12/12 (2 positive, 10 negative)';
END;
$test$;
ROLLBACK;
