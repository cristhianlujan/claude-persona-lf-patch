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
COMMIT;
