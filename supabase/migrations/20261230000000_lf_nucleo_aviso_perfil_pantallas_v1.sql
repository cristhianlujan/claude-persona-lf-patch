-- Juicio PASS sin perfil: aviso en la respuesta. Reglas visuales de SALY: aprobador y ámbito de pantallas.
-- El aviso no bloquea ni cambia el juicio guardado. No crea familias, reglas, tablas ni permisos.
BEGIN;
-- Mismo cuerpo publicado en saly y lf_ops; si cambió, no se aplica nada.
DO $patch$
DECLARE s text; def text; huella text; ancla text := $o$'coherencia', round(v_coh,3));
END$o$;
BEGIN
 FOREACH s IN ARRAY ARRAY['saly','lf_ops'] LOOP
  SELECT pg_get_functiondef(p.oid), encode(sha256(convert_to(p.prosrc,'UTF8')),'hex') INTO STRICT def, huella
   FROM pg_proc p WHERE p.oid = format('%I.nucleo_juicio_registrar_v1(jsonb)',s)::regprocedure;
  IF huella IS DISTINCT FROM '0fd53681a5770bec79e4956041e91a0146233b64c46106b5920391f65b28ef94' THEN
   RAISE EXCEPTION 'NUCLEO_PREDECESSOR_DRIFT: %.nucleo_juicio_registrar_v1', s USING HINT='Comparar con la función publicada y conservar sus cambios.';
  END IF;
  IF array_length(string_to_array(def,ancla),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'NUCLEO_AVISO_PERFIL_ANCLA: %', s; END IF;
  EXECUTE replace(def, ancla, $n$'coherencia', round(v_coh,3))
    -- Aviso, no bloqueo: el PASS queda guardado, pero sin perfil la regla no se puede publicar.
    || CASE WHEN p->>'veredicto' = 'PASS' AND NOT p ? 'aprobacion_perfil' AND nucleo_perfil_obligatorio_v1() THEN (
      SELECT jsonb_build_object('aviso', jsonb_build_object('code', 'PERFIL_APROBACION_FALTANTE', 'familia', r.familia, 'perfiles', a.perfiles,
        'action', CASE WHEN a.perfiles = '[]'::jsonb
          THEN 'La regla no se podrá publicar: su familia no tiene perfil aprobador. Definirlo en NUCLEO_EVAL.PERFILES_APROBADORES.'
          ELSE 'La regla no se podrá publicar sin la aprobación de un perfil de la lista. Volver a juzgar con aprobacion_perfil {perfil, ejecucion}.' END))
        FROM nucleo_reglas r
        JOIN nucleo_regla_versiones x ON x.regla = r.codigo AND x.version = v_ver
        CROSS JOIN LATERAL (SELECT nucleo_param_valor_v1('NUCLEO_EVAL.PERFILES_APROBADORES')::jsonb AS cfg) c
        -- Quien propuso la regla no la aprueba; si es el perfil de la familia, aprueba también el suplente.
        CROSS JOIN LATERAL (SELECT coalesce(jsonb_agg(DISTINCT q.perfil), '[]'::jsonb) AS perfiles FROM (
          SELECT jsonb_array_elements_text(c.cfg->'familias'->r.familia) AS perfil
          UNION ALL SELECT c.cfg->>'suplente' WHERE c.cfg->'familias'->r.familia ? (x.origen->>'proponente')) q
          WHERE q.perfil IS DISTINCT FROM x.origen->>'proponente') a
       WHERE r.codigo = p->>'regla') ELSE '{}'::jsonb END;
END$n$);
 END LOOP;
END $patch$;

DO $pre$
BEGIN
 IF saly.nucleo_param_valor_v1('NUCLEO.AMBITOS_PANTALLA')::jsonb IS DISTINCT FROM '[]'::jsonb
    OR saly.nucleo_param_valor_v1('NUCLEO_EVAL.PERFILES_APROBADORES')::jsonb->'familias' IS NULL
    OR saly.nucleo_param_valor_v1('NUCLEO_EVAL.PERFILES_APROBADORES')::jsonb->'familias' ? 'DESIGN_SYSTEM' THEN
  RAISE EXCEPTION 'SALY_REGLAS_VISUALES_CONFIG_RECONCILE' USING HINT='Leer los dos valores vigentes y rehacer el cambio sobre ellos.';
 END IF;
END $pre$;
-- Se agrega una fila vigente por valor; la anterior queda como historial.
INSERT INTO saly.config_global(scope,config_key,config_value,value_type,value_status,description,valid_from) VALUES
('NUCLEO','AMBITOS_PANTALLA','["EMPRESAS"]','JSON','REAL','Ámbitos de SALY con reglas de clase PANTALLA (control 19). Portal Empresas: Login, Home y Carga masiva.',now()),
('NUCLEO_EVAL','PERFILES_APROBADORES',
 jsonb_pretty(jsonb_set(saly.nucleo_param_valor_v1('NUCLEO_EVAL.PERFILES_APROBADORES')::jsonb,'{familias,DESIGN_SYSTEM}','["PERFIL-QUALITY-PACK"]')),
 'JSON','REAL','Perfil que aprueba cada familia de reglas. El suplente aprueba cuando el perfil de la familia propuso la regla. Una familia ausente no tiene aprobador y queda bloqueada. DESIGN_SYSTEM (reglas visuales): PERFIL-UI-ARCHITECT revisa y PERFIL-QUALITY-PACK aprueba, porque la salida de UI no admite el dictamen.',now());
DO $post$
BEGIN
 IF saly.nucleo_param_valor_v1('NUCLEO.AMBITOS_PANTALLA')::jsonb IS DISTINCT FROM '["EMPRESAS"]'::jsonb
    OR saly.nucleo_param_valor_v1('NUCLEO_EVAL.PERFILES_APROBADORES')::jsonb#>'{familias,DESIGN_SYSTEM}' IS DISTINCT FROM '["PERFIL-QUALITY-PACK"]'::jsonb
    OR saly.nucleo_param_valor_v1('NUCLEO_EVAL.PERFILES_APROBADORES')::jsonb#>'{familias,LOGIN_B2B}' IS DISTINCT FROM '["PERFIL-SECURITY-ARCHITECT-LF"]'::jsonb THEN
  RAISE EXCEPTION 'SALY_REGLAS_VISUALES_CONFIG_READBACK_FAILED';
 END IF;
END $post$;
COMMIT;
