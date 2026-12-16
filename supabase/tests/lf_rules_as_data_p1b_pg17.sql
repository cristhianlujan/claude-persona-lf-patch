-- Isolated PG17 only. No production fixtures.
BEGIN;
DO $test$
DECLARE p jsonb; r jsonb; a jsonb; b jsonb; c jsonb; q jsonb; n int:=0; cnt int; before0 jsonb; e1 text; e2 text; expected0 boolean;
BEGIN
 SELECT v.ficha||jsonb_build_object('codigo','R_P1B_PROBE','clave','r_p1b_probe','tipo','NUEVA',
  'pruebas',(SELECT jsonb_agg(jsonb_build_object('casuistica',t.casuistica,'entrada',t.entrada,'esperado',t.esperado) ORDER BY t.n)
    FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=v.regla AND t.version=v.version))
 INTO p FROM plataforma.nucleo_regla_versiones v WHERE v.regla='ZERO_COST_ONLY' AND v.estado='PUBLICADA' AND v.vigente_hasta IS NULL;
 IF p IS NULL THEN RAISE EXCEPTION 'R_P1B_FIXTURE_MISSING'; END IF;
 a:='{"op":"=","izq":{"hecho":"runtime_real_autorizado"},"der":{"lit":true}}';
 b:='{"op":"=","izq":{"hecho":"runtime_real_autorizado"},"der":{"lit":false}}';
 c:='{"op":"o","izq":{"hecho":"costo_cero_acreditado"},"der":{"op":"no","izq":{"hecho":"runtime_real_autorizado"}}}';
 IF plataforma.nucleo_condiciones_solapamiento_v1(a,a)->>'status'<>'OVERLAP' THEN RAISE EXCEPTION 'R_P1B_SAME'; END IF;n:=n+1;
 IF plataforma.nucleo_condiciones_solapamiento_v1(a,b)->>'status'<>'DISJOINT' THEN RAISE EXCEPTION 'R_P1B_DISJOINT'; END IF;n:=n+1;
 IF plataforma.nucleo_condiciones_solapamiento_v1(a,c)->>'status'<>'OVERLAP' THEN RAISE EXCEPTION 'R_P1B_OR'; END IF;n:=n+1;
 IF plataforma.nucleo_condiciones_solapamiento_v1(a,'{"op":"no","izq":{"hecho":"runtime_real_autorizado"}}')->>'status'<>'DISJOINT' THEN RAISE EXCEPTION 'R_P1B_NOT'; END IF;n:=n+1;
 IF plataforma.nucleo_condiciones_solapamiento_v1(a,'{"op":">","izq":{"lit":2},"der":{"lit":1}}')->>'status'<>'UNDETERMINED' THEN RAISE EXCEPTION 'R_P1B_UNKNOWN'; END IF;n:=n+1;
 FOREACH q IN ARRAY ARRAY[p,p||'{"efecto":"ESPERAR"}',p||'{"efecto":"CORREGIR"}',p||'{"codigo_resultado":"NOT_REGISTERED"}'] LOOP
  r:=plataforma.nucleo_regla_proponer_v1(q,false);
  IF r->>'resultado'<>'RECHAZADA' OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r#>'{validation_report,failures}') x
     WHERE x->>'code'='NUCLEO_RESULTADO_CODIGO_INVALIDO' AND length(x->>'action')>=10) THEN
    RAISE EXCEPTION 'R_P1B_MISSING_ACTION %',r; END IF;n:=n+1;
 END LOOP;
 r:=plataforma.nucleo_regla_proponer_v1(p||'{"codigo_resultado":"NUCLEO_EFECTO_INVALIDO"}',false);
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(r#>'{validation_report,failures}') x WHERE x->>'code'='NUCLEO_RESULTADO_CODIGO_INVALIDO')
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'control'='Código de resultado y acción' AND x->>'ok'='true') THEN
   RAISE EXCEPTION 'R_P1B_REGISTERED_ACTION %',r; END IF;n:=n+1;
 -- Same node, different keys. Existing real blocking rules are not rewritten.
 r:=plataforma.nucleo_regla_proponer_v1((p-'aplicabilidad'-'titulo')||'{"efecto":"PERMITIR","condicion":{"lit":true}}',false);
 SELECT count(*) INTO cnt FROM jsonb_array_elements(r#>'{validation_report,failures}') x
 WHERE x->>'code'='NUCLEO_CONTRADICCION_REGLA' AND x#>>'{detail,clave}'<>'r_p1b_probe'
 AND x#>>'{detail,solapamiento,status}'='OVERLAP' AND length(x->>'action')>=10;
 IF cnt<2 OR r->>'resultado'<>'RECHAZADA' OR (r#>>'{validation_report,failure_count}')::int<>(r->>'bloqueantes')::int
 OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r#>'{validation_report,failures}') x WHERE x->>'domain'='Campos obligatorios') THEN
   RAISE EXCEPTION 'R_P1B_ALL_CONFLICTS %',r; END IF;n:=n+1;
 r:=plataforma.nucleo_regla_proponer_v1((p-'aplicabilidad')||'{"efecto":"PERMITIR","condicion":{"lit":false}}',false);
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(r#>'{validation_report,failures}') x WHERE x->>'code'='NUCLEO_CONTRADICCION_REGLA') THEN
   RAISE EXCEPTION 'R_P1B_FALSE_CONFLICT %',r; END IF;n:=n+1;
 IF EXISTS(SELECT 1 FROM plataforma.nucleo_reglas WHERE codigo='R_P1B_PROBE') THEN RAISE EXCEPTION 'R_P1B_DRY_RUN_WROTE'; END IF;n:=n+1;
 -- Exhaustive symmetric truth table over the four decision effects.
 FOREACH e1 IN ARRAY ARRAY['PERMITIR','BLOQUEAR','ESPERAR','CORREGIR'] LOOP
  FOREACH e2 IN ARRAY ARRAY['PERMITIR','BLOQUEAR','ESPERAR','CORREGIR'] LOOP
   expected0:=(e1='PERMITIR')<>(e2='PERMITIR');
   IF plataforma.nucleo_efectos_opuestos_v1(e1,e2) IS DISTINCT FROM expected0 THEN
    RAISE EXCEPTION 'R_P1B_OPPOSING_EFFECTS % %',e1,e2; END IF;n:=n+1;
  END LOOP;
 END LOOP;
 IF n<>29 THEN RAISE EXCEPTION 'R_P1B_CASE_COUNT'; END IF;
 RAISE NOTICE 'R_P1B_PG17_PASS 29/29';
END $test$;
ROLLBACK;
