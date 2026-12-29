-- Descartar por Issue una candidata devuelta: operación descartar en la puerta gobernada del Núcleo.
-- Usa la función publicada nucleo_version_descartar_v1 de cada negocio. Misma identidad, huella, recibo y
-- auditoría que deprecar. No borra nada: la candidata, sus pruebas y sus juicios quedan como historial.
-- No da permisos nuevos, no agrega controles y no descarta ninguna candidata al aplicarse.
BEGIN;
-- La puerta se amplía sobre su cuerpo publicado exacto; si cambió, no se aplica nada.
DO $patch$
DECLARE def text; patched text; r text[]; huella text; s text;
BEGIN
 SELECT pg_get_functiondef(p.oid), encode(sha256(convert_to(p.prosrc,'UTF8')),'hex') INTO STRICT def, huella
  FROM pg_proc p WHERE p.oid='public.lf_nucleo_rule_governed_v1(jsonb,text,text,text)'::regprocedure;
 IF huella IS DISTINCT FROM '67711263f615f879c4604be69b8942f4f45498a28867e0f643093381d5d30817' THEN
  RAISE EXCEPTION 'NUCLEO_PREDECESSOR_DRIFT: lf_nucleo_rule_governed_v1' USING HINT='Comparar con la función publicada y conservar sus cambios.';
 END IF;
 patched := def;
 FOREACH r SLICE 1 IN ARRAY ARRAY[
  [$o$'modulo_aprobar','implementacion_registrar') THEN$o$,
   $n$'modulo_aprobar','implementacion_registrar','descartar') THEN$n$],
  [$o$modulo_aprobar o implementacion_registrar.'$o$,
   $n$modulo_aprobar, implementacion_registrar o descartar.'$n$],
  [$o$'modulo_aprobar','implementacion_registrar')
     OR code0$o$,
   $n$'modulo_aprobar','implementacion_registrar','descartar')
     OR code0$n$],
  -- El motivo y la autoridad quedan en la auditoría: la puerta nativa solo los devuelve.
  [$o$      'juicio_id',result0->'juicio_id',$o$,
   $n$      'autoridad',CASE WHEN op0='descartar' THEN result0->'autoridad' END,
      'motivo',CASE WHEN op0='descartar' THEN result0->'motivo' END,
      'juicio_id',result0->'juicio_id',$n$]
 ] LOOP
  IF array_length(string_to_array(patched,r[1]),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'NUCLEO_DESCARTAR_ANCLA: %', left(r[1],80); END IF;
  patched := replace(patched,r[1],r[2]);
 END LOOP;
 -- Como promover y juzgar, descartar apunta a la candidata abierta, en los tres negocios.
 IF array_length(string_to_array(patched,$o$(op0 NOT IN ('promover','juzgar') OR x.estado='CANDIDATA')$o$),1) IS DISTINCT FROM 4 THEN
  RAISE EXCEPTION 'NUCLEO_DESCARTAR_ANCLA: candidata';
 END IF;
 patched := replace(patched,$o$(op0 NOT IN ('promover','juzgar') OR x.estado='CANDIDATA')$o$,
  $n$(op0 NOT IN ('promover','juzgar','descartar') OR x.estado='CANDIDATA')$n$);
 FOREACH s IN ARRAY ARRAY['plataforma','lf_ops','saly'] LOOP
  r := ARRAY[format($o$THEN %s.nucleo_regla_deprecar_v1(code0,v,hash0,data0->>'autoridad',data0->>'motivo') END;$o$,s),
   format($n$THEN %1$s.nucleo_regla_deprecar_v1(code0,v,hash0,data0->>'autoridad',data0->>'motivo')
     WHEN 'descartar' THEN %1$s.nucleo_version_descartar_v1(code0,data0->>'autoridad',data0->>'motivo') END;$n$,s)];
  IF array_length(string_to_array(patched,r[1]),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'NUCLEO_DESCARTAR_ANCLA: %', left(r[1],80); END IF;
  patched := replace(patched,r[1],r[2]);
 END LOOP;
 EXECUTE patched;
END $patch$;

GRANT lf_governance_owner_v3 TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA private TO lf_governance_owner_v3;
SET LOCAL ROLE lf_governance_owner_v3;
DO $patch$
DECLARE def text; patched text; r text[]; huella text;
BEGIN
 SELECT pg_get_functiondef(p.oid), encode(sha256(convert_to(p.prosrc,'UTF8')),'hex') INTO STRICT def, huella
  FROM pg_proc p WHERE p.oid='private.fn_lf_typed_evidence_payload_valid_v3(text,jsonb)'::regprocedure;
 IF huella IS DISTINCT FROM '29b260bafbda82c0d302b9b6bf9d5def3cc05d9a5ce133d45ae71386190e9e9b' THEN
  RAISE EXCEPTION 'NUCLEO_PREDECESSOR_DRIFT: fn_lf_typed_evidence_payload_valid_v3' USING HINT='Comparar con la función publicada y conservar sus cambios.';
 END IF;
 patched := def;
 FOREACH r SLICE 1 IN ARRAY ARRAY[
  [$o$'modulo_aprobar','implementacion_registrar')
        and jsonb_typeof(p_payload->'regla')='string'$o$,
   $n$'modulo_aprobar','implementacion_registrar','descartar')
        and jsonb_typeof(p_payload->'regla')='string'$n$],
  [$o$          when 'deprecar' then p_payload->>'expected_version'<>'0'$o$,
   $n$          when 'descartar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['autoridad','motivo'])='{}'::jsonb
            and length(btrim(p_payload#>>'{payload,autoridad}'))>0
            and length(btrim(p_payload#>>'{payload,motivo}'))>=10
          when 'deprecar' then p_payload->>'expected_version'<>'0'$n$],
  [$o$        and ((p_payload->>'op' in ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar','implementacion_registrar')$o$,
   $n$        and ((p_payload->>'op' in ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar','implementacion_registrar','descartar')$n$]
 ] LOOP
  IF array_length(string_to_array(patched,r[1]),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'NUCLEO_DESCARTAR_ANCLA: %', left(r[1],80); END IF;
  patched := replace(patched,r[1],r[2]);
 END LOOP;
 EXECUTE patched;
END $patch$;
RESET ROLE;
REVOKE CREATE ON SCHEMA private FROM lf_governance_owner_v3;
REVOKE lf_governance_owner_v3 FROM postgres GRANTED BY postgres;
COMMIT;
