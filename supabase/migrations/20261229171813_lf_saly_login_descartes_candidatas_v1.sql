BEGIN;

-- Autorizacion del dueno comunicada por Claude: 29/12/2026 12:19 Lima.
-- A13 v5, juicio 905 DEVOLVER: paridad con/sin cuenta y retencion HMAC no expresadas en hechos/pruebas.
-- A27 v3, juicio 906 DEVOLVER: alcance de repeticion y separacion de ciclo OTP y cuotas.
-- A29 v4, juicio 907 DEVOLVER: aplicabilidad y cuota en reemision, repeticion limitada a cuota.
-- Se conserva el historial y las publicadas; la puerta no persiste el motivo.
-- La puerta de descarte existente es la unica escritura funcional.
DO $discard$
DECLARE
  p record;
  resultado jsonb;
  expected_versions jsonb;
  actual_versions jsonb;
  before_rules jsonb;
  after_rules jsonb;
  codes constant text[] := ARRAY['SALY-LOGIN-A13','SALY-LOGIN-A27','SALY-LOGIN-A29'];
BEGIN
  -- Mismo bloqueo de alta de versiones existente, en orden fijo.
  PERFORM pg_advisory_xact_lock(hashtextextended('saly.nucleo_regla_versiones:' || c, 0))
    FROM unnest(codes) AS x(c) ORDER BY c;
  -- Bloqueo determinista de las reglas y de todo su historial.
  PERFORM 1 FROM saly.nucleo_reglas
   WHERE codigo = ANY(codes) ORDER BY codigo FOR UPDATE;
  PERFORM 1 FROM saly.nucleo_regla_versiones
   WHERE regla = ANY(codes) ORDER BY regla, version FOR UPDATE;

  -- Primero comprobar las tres parejas completas; ninguna escritura si hay deriva.
  FOR p IN SELECT * FROM (VALUES
      ('SALY-LOGIN-A13', 5, '69f1be14008ff93a968334744b9ed621c4923b1d59ecf74548f28c42c23ac26a', '25b3d18e118eb83a72d2e0c8d5eb49d7e2e051823abed7bb9806b2e97173930e',
       4, 'ebb84add6734d3aff12f4905d69d02a8ba73d8a25ce5d5518e7282f65f20be97', 'd34b8a2327f5b62eab44cddfd0f505ea17633afc9c5a25ef503da5b183c704d4', 'LOGIN-A13-ANALISIS', 905),
      ('SALY-LOGIN-A27', 3, 'a9181a5ef432f04e1df37edc931874d2e671ba89feb7231c73b7448aadbdac92', '104f666f3a8138cb6fb8f62d7867080525ea333ab3cbafd8ad38cbc6945c2012',
       2, 'eb6fc1d654bf13e36b1b0459278ef075ac7e0eeb8546a42a24d41ba8396943b3', '3f0f30c31a8f9ff5d937a009c70f7e379d2531265efeaca6c5e1485b4ec637a0', 'LOGIN-A27-ANALISIS', 906),
      ('SALY-LOGIN-A29', 4, '3888a2d15a29dfaf29f70d68c79138f66b2386438b2d8e6d697af7233e60b7e3', '25b907c8bd055dc591aabf09a8b94ec25d1c4543c4a2521d76718f7badca4c65',
       3, 'f29bc3e94795604f848c535c4aa1897f85f49fe6a6742af3225d5c46f4791650', '43f66bc1f275dc81c94945dfccc6ad04227c0799474d83a1bb579360d7257510', 'LOGIN-A29-ANALISIS', 907)
    ) AS x(regla, candidata, hash_candidata, paquete_candidata,
           publicada, hash_publicada, paquete_publicada, autoridad, juicio)
  LOOP
    IF NOT EXISTS (SELECT 1 FROM saly.nucleo_reglas
                   WHERE codigo=p.regla AND estado='VIGENTE')
       OR (SELECT count(*) FROM saly.nucleo_regla_versiones
           WHERE regla=p.regla AND estado='CANDIDATA') <> 1
       OR NOT EXISTS (SELECT 1 FROM saly.nucleo_regla_versiones
                      WHERE regla=p.regla AND version=p.candidata
                        AND estado='CANDIDATA' AND hash=p.hash_candidata)
       OR saly.nucleo_hash_paquete_v1(p.regla,p.candidata)
          IS DISTINCT FROM p.paquete_candidata
    THEN
      RAISE EXCEPTION 'SALY_LOGIN_DESCARTES_CANDIDATE_DRIFT: % v%',p.regla,p.candidata;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM saly.nucleo_juicios j
                   WHERE j.id=p.juicio AND j.regla=p.regla AND j.version=p.candidata
                     AND j.veredicto='DEVOLVER' AND j.hash_evaluado=p.paquete_candidata)
    THEN
      RAISE EXCEPTION 'SALY_LOGIN_DESCARTES_JUDGEMENT_DRIFT: % v% juicio %',p.regla,p.candidata,p.juicio;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM saly.nucleo_regla_versiones
                   WHERE regla=p.regla AND version=p.publicada
                     AND estado='PUBLICADA' AND vigente_hasta IS NULL
                     AND hash=p.hash_publicada)
       OR saly.nucleo_hash_paquete_v1(p.regla,p.publicada)
          IS DISTINCT FROM p.paquete_publicada
    THEN
      RAISE EXCEPTION 'SALY_LOGIN_DESCARTES_PUBLISHED_DRIFT: % v%',p.regla,p.publicada;
    END IF;
  END LOOP;

  SELECT jsonb_agg(to_jsonb(r) ORDER BY r.codigo) INTO before_rules
    FROM saly.nucleo_reglas r WHERE r.codigo=ANY(codes);
  SELECT jsonb_agg(
    CASE WHEN v.estado='CANDIDATA' THEN
      jsonb_set(to_jsonb(v),'{estado}',to_jsonb('DESCARTADA'::text))
      ELSE to_jsonb(v) END ORDER BY v.regla,v.version)
    INTO expected_versions FROM saly.nucleo_regla_versiones v
    WHERE v.regla=ANY(codes);

  FOR p IN SELECT * FROM (VALUES
      ('SALY-LOGIN-A13', 5, '69f1be14008ff93a968334744b9ed621c4923b1d59ecf74548f28c42c23ac26a', '25b3d18e118eb83a72d2e0c8d5eb49d7e2e051823abed7bb9806b2e97173930e',
       4, 'ebb84add6734d3aff12f4905d69d02a8ba73d8a25ce5d5518e7282f65f20be97', 'd34b8a2327f5b62eab44cddfd0f505ea17633afc9c5a25ef503da5b183c704d4', 'LOGIN-A13-ANALISIS', 905),
      ('SALY-LOGIN-A27', 3, 'a9181a5ef432f04e1df37edc931874d2e671ba89feb7231c73b7448aadbdac92', '104f666f3a8138cb6fb8f62d7867080525ea333ab3cbafd8ad38cbc6945c2012',
       2, 'eb6fc1d654bf13e36b1b0459278ef075ac7e0eeb8546a42a24d41ba8396943b3', '3f0f30c31a8f9ff5d937a009c70f7e379d2531265efeaca6c5e1485b4ec637a0', 'LOGIN-A27-ANALISIS', 906),
      ('SALY-LOGIN-A29', 4, '3888a2d15a29dfaf29f70d68c79138f66b2386438b2d8e6d697af7233e60b7e3', '25b907c8bd055dc591aabf09a8b94ec25d1c4543c4a2521d76718f7badca4c65',
       3, 'f29bc3e94795604f848c535c4aa1897f85f49fe6a6742af3225d5c46f4791650', '43f66bc1f275dc81c94945dfccc6ad04227c0799474d83a1bb579360d7257510', 'LOGIN-A29-ANALISIS', 907)
    ) AS x(regla, candidata, hash_candidata, paquete_candidata,
           publicada, hash_publicada, paquete_publicada, autoridad, juicio)
  LOOP
    resultado := saly.nucleo_version_descartar_v1(p.regla,p.autoridad,
      format('Juicio %s: DEVOLVER. Descartar exclusivamente la candidata v%s para corregir sus hallazgos; conservar publicada v%s.',
             p.juicio,p.candidata,p.publicada));
    IF resultado->>'estado' IS DISTINCT FROM 'DESCARTADA'
       OR resultado->>'regla' IS DISTINCT FROM p.regla
       OR resultado->>'version' IS DISTINCT FROM p.candidata::text
    THEN
      RAISE EXCEPTION 'SALY_LOGIN_DESCARTES_RESULT_MISMATCH: % v%',p.regla,p.candidata;
    END IF;
    IF saly.nucleo_hash_paquete_v1(p.regla,p.candidata)
         IS DISTINCT FROM p.paquete_candidata
       OR saly.nucleo_hash_paquete_v1(p.regla,p.publicada)
         IS DISTINCT FROM p.paquete_publicada
    THEN
      RAISE EXCEPTION 'SALY_LOGIN_DESCARTES_PACKAGE_DRIFT: %',p.regla;
    END IF;
  END LOOP;

  SELECT jsonb_agg(to_jsonb(v) ORDER BY v.regla,v.version)
    INTO actual_versions FROM saly.nucleo_regla_versiones v
    WHERE v.regla=ANY(codes);
  SELECT jsonb_agg(to_jsonb(r) ORDER BY r.codigo) INTO after_rules
    FROM saly.nucleo_reglas r WHERE r.codigo=ANY(codes);
  IF actual_versions IS DISTINCT FROM expected_versions
     OR after_rules IS DISTINCT FROM before_rules
  THEN
    RAISE EXCEPTION 'SALY_LOGIN_DESCARTES_FINAL_DRIFT';
  END IF;
  RAISE NOTICE 'SALY_LOGIN_DESCARTES_PASS: 3 candidatas descartadas; publicadas e historial intactos';
END $discard$;

COMMIT;
