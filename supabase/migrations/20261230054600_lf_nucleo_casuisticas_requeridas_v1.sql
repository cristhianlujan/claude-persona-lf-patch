-- Un control en cada negocio. Reversión: restaurar los cuerpos exactos anteriores.
BEGIN;
DO $migration$
DECLARE f regprocedure; BEGIN
 f:='lf_ops.nucleo_regla_proponer_v1(jsonb,boolean)'::regprocedure;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM 'de3069ef6f75f5a7b1d468d1765a9a0c' THEN RAISE EXCEPTION 'PROPOSER_CHANGED_SINCE_REVIEW'; END IF;
 EXECUTE replace(pg_get_functiondef(f),$anchor$  -- 8 pruebas relativas al parámetro (ningún valor numérico fijo como entrada)$anchor$,$replacement$  -- Casuísticas requeridas: misma selección que nucleo_regla_evaluar_v1.
  SELECT count(*), string_agg(k.codigo, ', ' ORDER BY k.codigo) FILTER (WHERE NOT EXISTS (
    SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p->'pruebas')='array' THEN p->'pruebas' ELSE '[]' END) t
    WHERE t->>'casuistica'=k.codigo)) INTO v_n, v_falta
  FROM nucleo_casuisticas k WHERE k.estado='ACTIVA' AND k.naturaleza=v_nat
    AND (k.familia IS NULL OR k.familia=p->>'familia')
    AND k.forma IN ('TODAS',nucleo_forma_condicion_v1(p->'condicion'));
  ctl := ctl || jsonb_build_object('n',7,'control','Casuísticas requeridas','ok',v_n>0 AND v_falta IS NULL,'bloqueante',true,
    'detalle',CASE WHEN v_n=0 THEN 'Definir casuísticas para familia, naturaleza y forma' WHEN v_falta IS NOT NULL THEN 'Agregar pruebas para: '||v_falta ELSE '' END);

  -- 8 pruebas relativas al parámetro (ningún valor numérico fijo como entrada)$replacement$);
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM '89c127c452269adcedf0e55091e049a9' THEN RAISE EXCEPTION 'PROPOSER_READBACK_FAILED'; END IF;
 f:='saly.nucleo_regla_proponer_v1(jsonb,boolean)'::regprocedure;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM '45cea2d1c8b51214e1e053e3eb47b7b5' THEN RAISE EXCEPTION 'PROPOSER_CHANGED_SINCE_REVIEW'; END IF;
 EXECUTE replace(pg_get_functiondef(f),$anchor$  -- 8 pruebas relativas al parámetro (ningún valor numérico fijo como entrada)$anchor$,$replacement$  -- Casuísticas requeridas: misma selección que nucleo_regla_evaluar_v1.
  SELECT count(*), string_agg(k.codigo, ', ' ORDER BY k.codigo) FILTER (WHERE NOT EXISTS (
    SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p->'pruebas')='array' THEN p->'pruebas' ELSE '[]' END) t
    WHERE t->>'casuistica'=k.codigo)) INTO v_n, v_falta
  FROM nucleo_casuisticas k WHERE k.estado='ACTIVA' AND k.naturaleza=v_nat
    AND (k.familia IS NULL OR k.familia=p->>'familia')
    AND k.forma IN ('TODAS',nucleo_forma_condicion_v1(p->'condicion'));
  ctl := ctl || jsonb_build_object('n',7,'control','Casuísticas requeridas','ok',v_n>0 AND v_falta IS NULL,'bloqueante',true,
    'detalle',CASE WHEN v_n=0 THEN 'Definir casuísticas para familia, naturaleza y forma' WHEN v_falta IS NOT NULL THEN 'Agregar pruebas para: '||v_falta ELSE '' END);

  -- 8 pruebas relativas al parámetro (ningún valor numérico fijo como entrada)$replacement$);
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM 'ab9e0e0d52daacd832d839fb65bab265' THEN RAISE EXCEPTION 'PROPOSER_READBACK_FAILED'; END IF;
END $migration$;
-- Adaptar exclusivamente los casos sintéticos existentes al contrato de casuísticas.
DO $fixtures$
DECLARE f regprocedure; d text; BEGIN
 f:='lf_ops.nucleo_autotest_puerta_v1()'::regprocedure; d:=pg_get_functiondef(f);
 IF strpos(d,$o$         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false)$o$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$o$         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false)$o$,$n$         jsonb_build_object('casuistica','EN_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
         jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false),
         jsonb_build_object('casuistica','SOBRE_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',1)),'esperado',true)$n$);
 IF strpos(d,$o$         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.PARAM_MUESTRA')),'esperado',true),
         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.PARAM_MUESTRA','mas',-1)),'esperado',false)$o$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$o$         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.PARAM_MUESTRA')),'esperado',true),
         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.PARAM_MUESTRA','mas',-1)),'esperado',false)$o$,$n$         jsonb_build_object('casuistica','EN_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.PARAM_MUESTRA')),'esperado',true),
         jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.PARAM_MUESTRA','mas',-1)),'esperado',false),
         jsonb_build_object('casuistica','SOBRE_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.PARAM_MUESTRA','mas',1)),'esperado',true)$n$);
 IF strpos(d,$o$    IF (SELECT count(*) FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' IN ('7','8') AND (x->>'ok')::boolean = false) <> 2$o$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$o$    IF (SELECT count(*) FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' IN ('7','8') AND (x->>'ok')::boolean = false) <> 2$o$,$n$    IF (SELECT count(*) FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' IN ('7','8') AND (x->>'ok')::boolean = false) <> 3$n$);
 IF strpos(d,$o$    -- C2 código repetido$o$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$o$    -- C2 código repetido$o$,$n$    r := lf_ops.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X-CAS','clave','zzt_x_cas','pruebas',(base->'pruebas')-2), false);
    IF r->>'resultado' <> 'RECHAZADA' OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'control'='Casuísticas requeridas' AND NOT (x->>'ok')::boolean AND x->>'detalle' LIKE '%SOBRE_EL_LIMITE%') THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: falta casuística requerida'; END IF;
    -- C2 código repetido$n$);
 EXECUTE d;
 f:='saly.nucleo_autotest_puerta_v1()'::regprocedure; d:=pg_get_functiondef(f);
 IF strpos(d,$o$         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false)$o$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$o$         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false)$o$,$n$         jsonb_build_object('casuistica','EN_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
         jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false),
         jsonb_build_object('casuistica','SOBRE_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',1)),'esperado',true)$n$);
 IF strpos(d,$o$         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.PARAM_MUESTRA')),'esperado',true),
         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.PARAM_MUESTRA','mas',-1)),'esperado',false)$o$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$o$         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.PARAM_MUESTRA')),'esperado',true),
         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.PARAM_MUESTRA','mas',-1)),'esperado',false)$o$,$n$         jsonb_build_object('casuistica','EN_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.PARAM_MUESTRA')),'esperado',true),
         jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.PARAM_MUESTRA','mas',-1)),'esperado',false),
         jsonb_build_object('casuistica','SOBRE_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.PARAM_MUESTRA','mas',1)),'esperado',true)$n$);
 IF strpos(d,$o$    IF (SELECT count(*) FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' IN ('7','8') AND (x->>'ok')::boolean = false) <> 2$o$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$o$    IF (SELECT count(*) FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' IN ('7','8') AND (x->>'ok')::boolean = false) <> 2$o$,$n$    IF (SELECT count(*) FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' IN ('7','8') AND (x->>'ok')::boolean = false) <> 3$n$);
 IF strpos(d,$o$    -- C2 código repetido$o$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$o$    -- C2 código repetido$o$,$n$    r := saly.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X-CAS','clave','zzt_x_cas','pruebas',(base->'pruebas')-2), false);
    IF r->>'resultado' <> 'RECHAZADA' OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'control'='Casuísticas requeridas' AND NOT (x->>'ok')::boolean AND x->>'detalle' LIKE '%SOBRE_EL_LIMITE%') THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: falta casuística requerida'; END IF;
    -- C2 código repetido$n$);
 EXECUTE d;
END $fixtures$;
-- Casos históricos del evaluador: simular política anterior solo dentro de la transacción de prueba.
DO $evalfixture$
DECLARE f regprocedure; d text; BEGIN
 f:='saly.nucleo_autotest_evaluacion_v1()'::regprocedure; d:=pg_get_functiondef(f);
 IF strpos(d,$o$    r := saly.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-2','clave','zzt_ev_dos','pruebas', (base->'pruebas') - 2));$o$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$o$    r := saly.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-2','clave','zzt_ev_dos','pruebas', (base->'pruebas') - 2));$o$,$n$    -- Reproducir una versión anterior a la exigencia de cobertura; revertir la política antes de evaluar.
    UPDATE saly.nucleo_casuisticas SET estado='RETIRADA' WHERE codigo='SOBRE_EL_LIMITE';
    r := saly.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-2','clave','zzt_ev_dos','pruebas', (base->'pruebas') - 2));
    UPDATE saly.nucleo_casuisticas SET estado='ACTIVA' WHERE codigo='SOBRE_EL_LIMITE';
    IF r->>'resultado' <> 'CANDIDATA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: legacy candidate (%)',r; END IF;$n$);
 IF strpos(d,$o$    r := saly.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-3','clave','zzt_ev_tres','pruebas', (base->'pruebas') - 2));$o$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$o$    r := saly.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-3','clave','zzt_ev_tres','pruebas', (base->'pruebas') - 2));$o$,$n$    -- Reproducir una versión anterior a la exigencia de cobertura; revertir la política antes de evaluar.
    UPDATE saly.nucleo_casuisticas SET estado='RETIRADA' WHERE codigo='SOBRE_EL_LIMITE';
    r := saly.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-3','clave','zzt_ev_tres','pruebas', (base->'pruebas') - 2));
    UPDATE saly.nucleo_casuisticas SET estado='ACTIVA' WHERE codigo='SOBRE_EL_LIMITE';
    IF r->>'resultado' <> 'CANDIDATA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: legacy candidate (%)',r; END IF;$n$);
 IF strpos(d,$o$         jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.EV_MUESTRA','mas',-1)),'esperado',false))));$o$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$o$         jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.EV_MUESTRA','mas',-1)),'esperado',false))));$o$,$n$         jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.EV_MUESTRA','mas',-1)),'esperado',false),
         jsonb_build_object('casuistica','SOBRE_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.EV_MUESTRA','mas',1)),'esperado',true))));$n$);
 EXECUTE d;
 f:='lf_ops.nucleo_autotest_evaluacion_v1()'::regprocedure; d:=pg_get_functiondef(f);
 IF strpos(d,$o$    r := lf_ops.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-2','clave','zzt_ev_dos','pruebas', (base->'pruebas') - 2));$o$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$o$    r := lf_ops.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-2','clave','zzt_ev_dos','pruebas', (base->'pruebas') - 2));$o$,$n$    -- Reproducir una versión anterior a la exigencia de cobertura; revertir la política antes de evaluar.
    UPDATE lf_ops.nucleo_casuisticas SET estado='RETIRADA' WHERE codigo='SOBRE_EL_LIMITE';
    r := lf_ops.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-2','clave','zzt_ev_dos','pruebas', (base->'pruebas') - 2));
    UPDATE lf_ops.nucleo_casuisticas SET estado='ACTIVA' WHERE codigo='SOBRE_EL_LIMITE';
    IF r->>'resultado' <> 'CANDIDATA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: legacy candidate (%)',r; END IF;$n$);
 IF strpos(d,$o$    r := lf_ops.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-3','clave','zzt_ev_tres','pruebas', (base->'pruebas') - 2));$o$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$o$    r := lf_ops.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-3','clave','zzt_ev_tres','pruebas', (base->'pruebas') - 2));$o$,$n$    -- Reproducir una versión anterior a la exigencia de cobertura; revertir la política antes de evaluar.
    UPDATE lf_ops.nucleo_casuisticas SET estado='RETIRADA' WHERE codigo='SOBRE_EL_LIMITE';
    r := lf_ops.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-3','clave','zzt_ev_tres','pruebas', (base->'pruebas') - 2));
    UPDATE lf_ops.nucleo_casuisticas SET estado='ACTIVA' WHERE codigo='SOBRE_EL_LIMITE';
    IF r->>'resultado' <> 'CANDIDATA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: legacy candidate (%)',r; END IF;$n$);
 IF strpos(d,$o$         jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.EV_MUESTRA','mas',-1)),'esperado',false))));$o$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$o$         jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.EV_MUESTRA','mas',-1)),'esperado',false))));$o$,$n$         jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.EV_MUESTRA','mas',-1)),'esperado',false),
         jsonb_build_object('casuistica','SOBRE_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.EV_MUESTRA','mas',1)),'esperado',true))));$n$);
 EXECUTE d;
END $evalfixture$;

-- Alinear los demás fixtures de propuesta; nunca alterar las migraciones históricas.
DO $otherfixtures$
DECLARE f regprocedure; d text; BEGIN
 f:='lf_ops.nucleo_contrato_verificar_v1()'::regprocedure; d:=pg_get_functiondef(f);
 IF strpos(d,$old$        jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false)));$old$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$old$        jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false)));$old$,$new$        jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false),
        jsonb_build_object('casuistica','SOBRE_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',1)),'esperado',true)));$new$);
 EXECUTE d;
 f:='lf_ops.nucleo_autotest_alcance_inverso_v1()'::regprocedure; d:=pg_get_functiondef(f);
 IF strpos(d,$old$    'pruebas',jsonb_build_array(jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
    jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false)));$old$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$old$    'pruebas',jsonb_build_array(jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
    jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false)));$old$,$new$    'pruebas',jsonb_build_array(jsonb_build_object('casuistica','EN_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
    jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false),
    jsonb_build_object('casuistica','SOBRE_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',1)),'esperado',true)));$new$);
 EXECUTE d;
 f:='lf_ops.nucleo_autotest_calculo_v1()'::regprocedure; d:=pg_get_functiondef(f);
 IF strpos(d,$old$        jsonb_build_object('entrada',jsonb_build_object('zzt_items','[{"monto":10.555},{"monto":4.25}]'::jsonb),'esperado',14.80),
        jsonb_build_object('entrada',jsonb_build_object('zzt_items','[]'::jsonb),'esperado',0)));$old$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$old$        jsonb_build_object('entrada',jsonb_build_object('zzt_items','[{"monto":10.555},{"monto":4.25}]'::jsonb),'esperado',14.80),
        jsonb_build_object('entrada',jsonb_build_object('zzt_items','[]'::jsonb),'esperado',0)));$old$,$new$        jsonb_build_object('casuistica','VALOR_TIPICO','entrada',jsonb_build_object('zzt_items','[{"monto":10.555},{"monto":4.25}]'::jsonb),'esperado',14.80),
        jsonb_build_object('casuistica','VALOR_BORDE','entrada',jsonb_build_object('zzt_items','[]'::jsonb),'esperado',0)));$new$);
 EXECUTE d;
 f:='lf_ops.nucleo_autotest_profundidad_v1()'::regprocedure; d:=pg_get_functiondef(f);
 IF strpos(d,$old$      r := lf_ops.nucleo_regla_proponer_v1(k.payload || jsonb_build_object('codigo', k.codigo, 'clave', lower(replace(k.codigo,'-','_'))));
      IF r->>'resultado' <> 'CANDIDATA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: % no entró (%)', k.caso, r; END IF;$old$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$old$      r := lf_ops.nucleo_regla_proponer_v1(k.payload || jsonb_build_object('codigo', k.codigo, 'clave', lower(replace(k.codigo,'-','_'))));
      IF r->>'resultado' <> 'CANDIDATA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: % no entró (%)', k.caso, r; END IF;$old$,$new$      r := lf_ops.nucleo_regla_proponer_v1(k.payload || jsonb_build_object('codigo', k.codigo, 'clave', lower(replace(k.codigo,'-','_'))));
      IF k.falta IS NOT NULL THEN
        IF r->>'resultado' <> 'RECHAZADA' OR NOT EXISTS (
          SELECT 1 FROM jsonb_array_elements(r->'controles') x
          WHERE x->>'control'='Casuísticas requeridas' AND NOT (x->>'ok')::boolean
            AND position(k.falta IN x->>'detalle')>0 AND position(k.no_debe IN x->>'detalle')=0
        ) THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: % debe rechazarse por la cobertura faltante (%)', k.caso,r; END IF;
        v_n := v_n+1;
        CONTINUE;
      END IF;
      IF r->>'resultado' <> 'CANDIDATA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: % no entró (%)', k.caso, r; END IF;$new$);
 EXECUTE d;
 f:='lf_ops.nucleo_autotest_evaluacion_v1()'::regprocedure; d:=pg_get_functiondef(f);
 IF strpos(d,$old$  base jsonb; r jsonb; e jsonb; h text; ok boolean; pts jsonb; pts_bajo jsonb; jui jsonb;$old$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$old$  base jsonb; r jsonb; e jsonb; h text; ok boolean; pts jsonb; pts_bajo jsonb; jui jsonb;$old$,$new$  base jsonb; r jsonb; e jsonb; h text; ok boolean; pts jsonb; pts_bajo jsonb; jui jsonb;
  casuisticas_antes jsonb;$new$);
 IF strpos(d,$old$BEGIN
  BEGIN
    PERFORM lf_ops.nucleo_autotest_datos_v1();$old$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$old$BEGIN
  BEGIN
    PERFORM lf_ops.nucleo_autotest_datos_v1();$old$,$new$BEGIN
  SELECT jsonb_agg(to_jsonb(k) ORDER BY k.codigo) INTO casuisticas_antes FROM lf_ops.nucleo_casuisticas k;
  -- Una excepción entre retirada y restitución debe deshacer incluso la retirada.
  BEGIN
    UPDATE lf_ops.nucleo_casuisticas SET estado='RETIRADA' WHERE codigo='SOBRE_EL_LIMITE' AND estado='ACTIVA';
    IF NOT FOUND THEN RAISE EXCEPTION 'AUTOTEST_ROLLBACK_FIXTURE_MISSING'; END IF;
    RAISE EXCEPTION 'AUTOTEST_FORCED_MIDWAY';
  EXCEPTION WHEN others THEN
    IF SQLERRM <> 'AUTOTEST_FORCED_MIDWAY' THEN RAISE; END IF;
  END;
  IF (SELECT jsonb_agg(to_jsonb(k) ORDER BY k.codigo) FROM lf_ops.nucleo_casuisticas k) IS DISTINCT FROM casuisticas_antes THEN
    RAISE EXCEPTION 'AUTOTEST_CASUISTICAS_ROLLBACK_LEAK'; END IF;
  BEGIN
    PERFORM lf_ops.nucleo_autotest_datos_v1();$new$);
 IF strpos(d,$old$  RETURN 'EVALUACION 23/23';$old$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$old$  RETURN 'EVALUACION 23/23';$old$,$new$  IF (SELECT jsonb_agg(to_jsonb(k) ORDER BY k.codigo) FROM lf_ops.nucleo_casuisticas k) IS DISTINCT FROM casuisticas_antes THEN
    RAISE EXCEPTION 'AUTOTEST_CASUISTICAS_ROLLBACK_LEAK'; END IF;
  RETURN 'EVALUACION 23/23';$new$);
 EXECUTE d;
 f:='saly.nucleo_contrato_verificar_v1()'::regprocedure; d:=pg_get_functiondef(f);
 IF strpos(d,$old$        jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false)));$old$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$old$        jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false)));$old$,$new$        jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false),
        jsonb_build_object('casuistica','SOBRE_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',1)),'esperado',true)));$new$);
 EXECUTE d;
 f:='saly.nucleo_autotest_alcance_inverso_v1()'::regprocedure; d:=pg_get_functiondef(f);
 IF strpos(d,$old$    'pruebas',jsonb_build_array(jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
    jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false)));$old$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$old$    'pruebas',jsonb_build_array(jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
    jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false)));$old$,$new$    'pruebas',jsonb_build_array(jsonb_build_object('casuistica','EN_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
    jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false),
    jsonb_build_object('casuistica','SOBRE_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',1)),'esperado',true)));$new$);
 EXECUTE d;
 f:='saly.nucleo_autotest_calculo_v1()'::regprocedure; d:=pg_get_functiondef(f);
 IF strpos(d,$old$        jsonb_build_object('entrada',jsonb_build_object('zzt_items','[{"monto":10.555},{"monto":4.25}]'::jsonb),'esperado',14.80),
        jsonb_build_object('entrada',jsonb_build_object('zzt_items','[]'::jsonb),'esperado',0)));$old$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$old$        jsonb_build_object('entrada',jsonb_build_object('zzt_items','[{"monto":10.555},{"monto":4.25}]'::jsonb),'esperado',14.80),
        jsonb_build_object('entrada',jsonb_build_object('zzt_items','[]'::jsonb),'esperado',0)));$old$,$new$        jsonb_build_object('casuistica','VALOR_TIPICO','entrada',jsonb_build_object('zzt_items','[{"monto":10.555},{"monto":4.25}]'::jsonb),'esperado',14.80),
        jsonb_build_object('casuistica','VALOR_BORDE','entrada',jsonb_build_object('zzt_items','[]'::jsonb),'esperado',0)));$new$);
 EXECUTE d;
 f:='saly.nucleo_autotest_profundidad_v1()'::regprocedure; d:=pg_get_functiondef(f);
 IF strpos(d,$old$      r := saly.nucleo_regla_proponer_v1(k.payload || jsonb_build_object('codigo', k.codigo, 'clave', lower(replace(k.codigo,'-','_'))));
      IF r->>'resultado' <> 'CANDIDATA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: % no entró (%)', k.caso, r; END IF;$old$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$old$      r := saly.nucleo_regla_proponer_v1(k.payload || jsonb_build_object('codigo', k.codigo, 'clave', lower(replace(k.codigo,'-','_'))));
      IF r->>'resultado' <> 'CANDIDATA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: % no entró (%)', k.caso, r; END IF;$old$,$new$      r := saly.nucleo_regla_proponer_v1(k.payload || jsonb_build_object('codigo', k.codigo, 'clave', lower(replace(k.codigo,'-','_'))));
      IF k.falta IS NOT NULL THEN
        IF r->>'resultado' <> 'RECHAZADA' OR NOT EXISTS (
          SELECT 1 FROM jsonb_array_elements(r->'controles') x
          WHERE x->>'control'='Casuísticas requeridas' AND NOT (x->>'ok')::boolean
            AND position(k.falta IN x->>'detalle')>0 AND position(k.no_debe IN x->>'detalle')=0
        ) THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: % debe rechazarse por la cobertura faltante (%)', k.caso,r; END IF;
        v_n := v_n+1;
        CONTINUE;
      END IF;
      IF r->>'resultado' <> 'CANDIDATA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: % no entró (%)', k.caso, r; END IF;$new$);
 EXECUTE d;
 f:='saly.nucleo_autotest_evaluacion_v1()'::regprocedure; d:=pg_get_functiondef(f);
 IF strpos(d,$old$  base jsonb; r jsonb; e jsonb; h text; ok boolean; pts jsonb; pts_bajo jsonb; jui jsonb;$old$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$old$  base jsonb; r jsonb; e jsonb; h text; ok boolean; pts jsonb; pts_bajo jsonb; jui jsonb;$old$,$new$  base jsonb; r jsonb; e jsonb; h text; ok boolean; pts jsonb; pts_bajo jsonb; jui jsonb;
  casuisticas_antes jsonb;$new$);
 IF strpos(d,$old$BEGIN
  BEGIN
    PERFORM saly.nucleo_autotest_datos_v1();$old$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$old$BEGIN
  BEGIN
    PERFORM saly.nucleo_autotest_datos_v1();$old$,$new$BEGIN
  SELECT jsonb_agg(to_jsonb(k) ORDER BY k.codigo) INTO casuisticas_antes FROM saly.nucleo_casuisticas k;
  -- Una excepción entre retirada y restitución debe deshacer incluso la retirada.
  BEGIN
    UPDATE saly.nucleo_casuisticas SET estado='RETIRADA' WHERE codigo='SOBRE_EL_LIMITE' AND estado='ACTIVA';
    IF NOT FOUND THEN RAISE EXCEPTION 'AUTOTEST_ROLLBACK_FIXTURE_MISSING'; END IF;
    RAISE EXCEPTION 'AUTOTEST_FORCED_MIDWAY';
  EXCEPTION WHEN others THEN
    IF SQLERRM <> 'AUTOTEST_FORCED_MIDWAY' THEN RAISE; END IF;
  END;
  IF (SELECT jsonb_agg(to_jsonb(k) ORDER BY k.codigo) FROM saly.nucleo_casuisticas k) IS DISTINCT FROM casuisticas_antes THEN
    RAISE EXCEPTION 'AUTOTEST_CASUISTICAS_ROLLBACK_LEAK'; END IF;
  BEGIN
    PERFORM saly.nucleo_autotest_datos_v1();$new$);
 IF strpos(d,$old$  RETURN 'EVALUACION 23/23';$old$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$old$  RETURN 'EVALUACION 23/23';$old$,$new$  IF (SELECT jsonb_agg(to_jsonb(k) ORDER BY k.codigo) FROM saly.nucleo_casuisticas k) IS DISTINCT FROM casuisticas_antes THEN
    RAISE EXCEPTION 'AUTOTEST_CASUISTICAS_ROLLBACK_LEAK'; END IF;
  RETURN 'EVALUACION 23/23';$new$);
 EXECUTE d;
END $otherfixtures$;
-- Fixture de aislamiento cruzado J4 (también consume ambos proponentes).
DO $crossfixture$
DECLARE f regprocedure:='public.lf_nucleo_autotest_conjunto_v1()'::regprocedure; d text;
BEGIN
 d:=pg_get_functiondef(f);
 IF strpos(d,$old$        jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
        jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false)));$old$)=0 THEN RAISE EXCEPTION 'AUTOTEST_FIXTURE_ANCHOR_MISSING'; END IF;
 d:=replace(d,$old$        jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
        jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false)));$old$,$new$        jsonb_build_object('casuistica','EN_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
        jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false),
        jsonb_build_object('casuistica','SOBRE_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',1)),'esperado',true)));$new$);
 EXECUTE d;
END $crossfixture$;
COMMIT;
