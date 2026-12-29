-- SALY LOGIN B2B: descarte gobernado de tres borradores DEVOLVER para su reemplazo.
-- Dueño: autorización 29/12/2026 para reemplazar por Train Merge, no publicar reglas.
-- Precedente: 20261124021803_lf_nucleo_s3_juicios_18_auto_3_descartes_v1.sql.
-- Juicio 909 DEVOLVER: identidad/estado indeterminado, revalidación, reserva atómica, evidencia BD, historial y no revelar empresa ajena sin hechos/pruebas específicos.
-- Juicio 910 DEVOLVER: corrección literal a SALY-ADM-042 pendiente y cobertura insuficiente de compatibilidad indeterminada/no concesión implícita.
-- Juicio 911 DEVOLVER: respuesta normalizada y resolución de política antes de emitir sin hechos/pruebas explícitos.
-- La función no persiste el motivo: queda registrado en estos comentarios y los juicios.
-- A24 v3 (juicio 912 PASS) y ADM-042 v2 (juicio 908 PASS) quedan fuera.
BEGIN;
DO $saly_login_discard$
DECLARE
  p jsonb;
  v_codigo text;
  version_esperada integer;
  publicada_esperada integer;
  juicio_esperado bigint;
  candidata_antes jsonb;
  publicada_antes jsonb;
  regla_antes jsonb;
  juicio_actual record;
  resultado jsonb;
  n integer := 0;
BEGIN
  -- El descarte selecciona por regla, no versión. Bloquear previamente todas
  -- las filas existentes del alcance, y rechazar cualquier deriva del objetivo.
  PERFORM 1 FROM saly.nucleo_reglas r
    WHERE r.codigo IN ('SALY-CMO-058','SALY-LOGIN-A01','SALY-LOGIN-A23')
    ORDER BY r.codigo FOR UPDATE;
  PERFORM 1 FROM saly.nucleo_regla_versiones v
    WHERE v.regla IN ('SALY-CMO-058','SALY-LOGIN-A01','SALY-LOGIN-A23')
    ORDER BY v.regla,v.version FOR UPDATE;

  FOR p IN SELECT value FROM jsonb_array_elements($pins$[{"regla":"SALY-CMO-058","version":3,"hash":"bb76142a0d0ddec50813687ea51cee0f6c31e84c37f5dbb5e1824b5002848f96","paquete":"07282674e0eaf915900d24b0aa1c8f634b57f4fdd49370d26eb4035fb8f72269","juicio":909,"publicada":2,"hash_publicada":"31e52e2ff0e3595b37878b36ad04027a2797a0ae8cb6ffe83380b0094ffd41cf","paquete_publicada":"4ce7bcb77f91e16c4cd6b7bf33c2c58396b2ace2792580e56c226442a462bbc3","autoridad":"CMO-DEC-20261201","motivo":"Juicio 909 DEVOLVER: identidad/estado indeterminado, revalidación, reserva atómica, evidencia BD, historial y no revelar empresa ajena sin hechos/pruebas específicos."},{"regla":"SALY-LOGIN-A01","version":3,"hash":"0fdec9d29095b6b8ececc9e184e6071e2ad7c5d5ddfdac0600fa410984b447b1","paquete":"e7951b1ac805f21b7647a91a4bac3fc749df35cdb656851e0b6bfc5984a8eb2b","juicio":910,"publicada":2,"hash_publicada":"6130c370d06936ef2723dd223d331996627fe55ac77176a8b671b79b993f0f7e","paquete_publicada":"b47eb667ef1791a931bd3159929abfe7e2c9865ad4b48d161aaf3f91fea7255e","autoridad":"LOGIN-A01-ANALISIS","motivo":"Juicio 910 DEVOLVER: corrección literal a SALY-ADM-042 pendiente y cobertura insuficiente de compatibilidad indeterminada/no concesión implícita."},{"regla":"SALY-LOGIN-A23","version":3,"hash":"3944f1b6dd3ae44f3fe5aee1ead7c20b45cb35e49d180bf5ffeb00516c62cba6","paquete":"4c94063fdc2f5165619423ae0bb608de1f1a356267e8c2a37d1cfd76aa504ee0","juicio":911,"publicada":2,"hash_publicada":"913e0dea3096fc088f9faa2f382eaa226c57bd1b84ea214a53cf226a8a00b14c","paquete_publicada":"6b31e163d17e57c932c28591b45b77e474cef4401869e1babe98fba2bce9dcff","autoridad":"LOGIN-A23-ANALISIS","motivo":"Juicio 911 DEVOLVER: respuesta normalizada y resolución de política antes de emitir sin hechos/pruebas explícitos."}]$pins$::jsonb)
  LOOP
    v_codigo := p->>'regla';
    version_esperada := (p->>'version')::integer;
    publicada_esperada := (p->>'publicada')::integer;
    juicio_esperado := (p->>'juicio')::bigint;

    SELECT to_jsonb(r) INTO regla_antes FROM saly.nucleo_reglas r
      WHERE r.codigo = v_codigo AND r.estado = 'VIGENTE';
    -- Evitar una resolución ambigua: el encabezado siempre debe ser el exacto.
    IF regla_antes IS NULL OR regla_antes->>'codigo' IS DISTINCT FROM v_codigo THEN
      RAISE EXCEPTION 'SALY_LOGIN_DISCARD_RULE_DRIFT: %', v_codigo;
    END IF;
    SELECT to_jsonb(v) INTO candidata_antes FROM saly.nucleo_regla_versiones v
      WHERE v.regla = v_codigo AND v.version = version_esperada AND v.estado = 'CANDIDATA';
    SELECT to_jsonb(v) INTO publicada_antes FROM saly.nucleo_regla_versiones v
      WHERE v.regla = v_codigo AND v.version = publicada_esperada AND v.estado = 'PUBLICADA';
    IF candidata_antes IS NULL OR publicada_antes IS NULL
      OR (SELECT count(*) FROM saly.nucleo_regla_versiones v WHERE v.regla = v_codigo AND v.estado = 'CANDIDATA') <> 1
      OR (SELECT count(*) FROM saly.nucleo_regla_versiones v WHERE v.regla = v_codigo AND v.estado = 'PUBLICADA') <> 1
      OR (SELECT max(v.version) FROM saly.nucleo_regla_versiones v WHERE v.regla = v_codigo) IS DISTINCT FROM version_esperada
    THEN RAISE EXCEPTION 'SALY_LOGIN_DISCARD_PRECONDITION: %', v_codigo; END IF;
    IF candidata_antes->>'hash' IS DISTINCT FROM p->>'hash'
      OR candidata_antes->>'autoridad' IS DISTINCT FROM p->>'autoridad'
      OR saly.nucleo_hash_paquete_v1(v_codigo,version_esperada) IS DISTINCT FROM p->>'paquete'
      OR publicada_antes->>'hash' IS DISTINCT FROM p->>'hash_publicada'
      OR saly.nucleo_hash_paquete_v1(v_codigo,publicada_esperada) IS DISTINCT FROM p->>'paquete_publicada'
    THEN RAISE EXCEPTION 'SALY_LOGIN_DISCARD_HASH_DRIFT: %', v_codigo; END IF;

    SELECT j.id,j.veredicto,j.hash_evaluado INTO juicio_actual FROM saly.nucleo_juicios j
      WHERE j.regla = v_codigo AND j.version = version_esperada ORDER BY j.id DESC LIMIT 1;
    IF NOT FOUND OR juicio_actual.id IS DISTINCT FROM juicio_esperado
      OR juicio_actual.veredicto IS DISTINCT FROM 'DEVOLVER'
      OR juicio_actual.hash_evaluado IS DISTINCT FROM p->>'paquete'
    THEN RAISE EXCEPTION 'SALY_LOGIN_DISCARD_JUICIO_DRIFT: %', v_codigo; END IF;
    IF NOT EXISTS (SELECT 1 FROM saly.nucleo_autoridades a
      WHERE a.codigo = p->>'autoridad' AND a.estado = 'VIGENTE')
    THEN RAISE EXCEPTION 'SALY_LOGIN_DISCARD_AUTHORITY_DRIFT: %', v_codigo; END IF;

    resultado := saly.nucleo_version_descartar_v1(v_codigo,p->>'autoridad',p->>'motivo');
    IF resultado->>'regla' IS DISTINCT FROM v_codigo
      OR (resultado->>'version')::integer IS DISTINCT FROM version_esperada
      OR resultado->>'estado' IS DISTINCT FROM 'DESCARTADA'
      OR (SELECT to_jsonb(v) FROM saly.nucleo_regla_versiones v
          WHERE v.regla = v_codigo AND v.version = version_esperada)
          IS DISTINCT FROM (candidata_antes || jsonb_build_object('estado','DESCARTADA'))
      OR saly.nucleo_hash_paquete_v1(v_codigo,version_esperada) IS DISTINCT FROM p->>'paquete'
      OR (SELECT count(*) FROM saly.nucleo_regla_versiones v WHERE v.regla = v_codigo AND v.estado = 'CANDIDATA') <> 0
      OR (SELECT to_jsonb(v) FROM saly.nucleo_regla_versiones v
          WHERE v.regla = v_codigo AND v.version = publicada_esperada) IS DISTINCT FROM publicada_antes
      OR (SELECT count(*) FROM saly.nucleo_regla_versiones v WHERE v.regla = v_codigo AND v.estado = 'PUBLICADA') <> 1
      OR saly.nucleo_hash_paquete_v1(v_codigo,publicada_esperada) IS DISTINCT FROM p->>'paquete_publicada'
      OR (SELECT to_jsonb(r) FROM saly.nucleo_reglas r WHERE r.codigo = v_codigo) IS DISTINCT FROM regla_antes
    THEN RAISE EXCEPTION 'SALY_LOGIN_DISCARD_READBACK_FAILED: %', v_codigo; END IF;
    n := n + 1;
    RAISE NOTICE 'SALY_LOGIN_DISCARD_OK regla=% descartada=% juicio=% publicada_intacta=%',v_codigo,version_esperada,juicio_esperado,publicada_esperada;
  END LOOP;
  IF n <> 3 THEN RAISE EXCEPTION 'SALY_LOGIN_DISCARD_COUNT: %', n; END IF;
END $saly_login_discard$;
COMMIT;
