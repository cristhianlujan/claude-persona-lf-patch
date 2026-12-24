-- Vía para anotar lo programado: operación implementacion_registrar en la puerta gobernada del Núcleo.
-- Misma identidad, recibo y auditoría que las reglas. No da permisos nuevos: el registro sigue cerrado
-- a todos los roles y solo lo ejecuta la puerta. No anota nada ni cambia reglas.
BEGIN;
-- La puerta se amplía sobre su cuerpo publicado exacto; si cambió, no se aplica nada.
DO $patch$
DECLARE def text; patched text; r text[]; huella text;
BEGIN
 SELECT pg_get_functiondef(p.oid), encode(sha256(convert_to(p.prosrc,'UTF8')),'hex') INTO STRICT def, huella
  FROM pg_proc p WHERE p.oid='public.lf_nucleo_rule_governed_v1(jsonb,text,text,text)'::regprocedure;
 IF huella IS DISTINCT FROM '2dde91ed41836446667cdfde900eed47e09dd09a7c29bef33b45bc3fcb08ae83' THEN
  RAISE EXCEPTION 'NUCLEO_PREDECESSOR_DRIFT: lf_nucleo_rule_governed_v1' USING HINT='Comparar con la función publicada y conservar sus cambios.';
 END IF;
 patched := def;
 FOREACH r SLICE 1 IN ARRAY ARRAY[
  [$o$   IF op0 IS NULL OR op0 NOT IN ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar') THEN$o$,
   $n$   IF op0 IS NULL OR op0 NOT IN ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar','implementacion_registrar') THEN$n$],
  [$o$deprecar, modulo_proponer o modulo_aprobar.'$o$,
   $n$deprecar, modulo_proponer, modulo_aprobar o implementacion_registrar.'$n$],
  [$o$   IF v IS DISTINCT FROM expected0 OR package0$o$,
   $n$   -- Se anota la versión indicada, no la última: una vuelta atrás deja en uso una anterior.
   IF op0='implementacion_registrar' THEN
    v:=0; hash0:=NULL; package0:=NULL;
    CASE negocio0
    WHEN 'plataforma' THEN SELECT x.version,x.hash,plataforma.nucleo_hash_paquete_v1(code0,x.version) INTO v,hash0,package0 FROM plataforma.nucleo_regla_versiones x WHERE x.regla=code0 AND x.version=expected0 AND x.estado='PUBLICADA';
    WHEN 'lf_ops' THEN SELECT x.version,x.hash,lf_ops.nucleo_hash_paquete_v1(code0,x.version) INTO v,hash0,package0 FROM lf_ops.nucleo_regla_versiones x WHERE x.regla=code0 AND x.version=expected0 AND x.estado='PUBLICADA';
    WHEN 'saly' THEN SELECT x.version,x.hash,saly.nucleo_hash_paquete_v1(code0,x.version) INTO v,hash0,package0 FROM saly.nucleo_regla_versiones x WHERE x.regla=code0 AND x.version=expected0 AND x.estado='PUBLICADA';
    END CASE;
    v:=coalesce(v,0);
   END IF;
   IF v IS DISTINCT FROM expected0 OR package0$n$],
  [$o$    hash0:=result0->>'hash'; package0:=hash0;
   ELSIF op0='proponer' THEN$o$,
   $n$    hash0:=result0->>'hash'; package0:=hash0;
   ELSIF op0='implementacion_registrar' THEN
    BEGIN
     result0:=CASE negocio0
     WHEN 'plataforma' THEN plataforma.nucleo_implementacion_registrar_v1(code0,v,data0)
     WHEN 'lf_ops' THEN lf_ops.nucleo_implementacion_registrar_v1(code0,v,data0)
     WHEN 'saly' THEN saly.nucleo_implementacion_registrar_v1(code0,v,data0) END;
    EXCEPTION WHEN raise_exception THEN
     GET STACKED DIAGNOSTICS action0 = PG_EXCEPTION_DETAIL;
     IF action0 LIKE '{%' THEN result0:=jsonb_build_object('validation_report',action0::jsonb); END IF;
     RAISE;
    END;
   ELSIF op0='proponer' THEN$n$],
  [$o$  IF op0 IS NULL OR op0 NOT IN ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar')
     OR code0$o$,
   $n$  IF op0 IS NULL OR op0 NOT IN ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar','implementacion_registrar')
     OR code0$n$]
 ] LOOP
  IF array_length(string_to_array(patched,r[1]),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'NUCLEO_IMPLEMENTACION_ANCLA: %', left(r[1],80); END IF;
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
 IF huella IS DISTINCT FROM 'f894062bc8f53db8902155dab1047b8f31d7188eac631df7a1fb7b44dc72216e' THEN
  RAISE EXCEPTION 'NUCLEO_PREDECESSOR_DRIFT: fn_lf_typed_evidence_payload_valid_v3' USING HINT='Comparar con la función publicada y conservar sus cambios.';
 END IF;
 patched := def;
 FOREACH r SLICE 1 IN ARRAY ARRAY[
  [$o$        and p_payload->>'op' in ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar')
        and jsonb_typeof(p_payload->'regla')='string'$o$,
   $n$        and p_payload->>'op' in ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar','implementacion_registrar')
        and jsonb_typeof(p_payload->'regla')='string'$n$],
  [$o$          when 'modulo_aprobar' then$o$,
   $n$          when 'implementacion_registrar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['nodos','evento','entorno','revision','evidencia_ref','ocurrido_en'])='{}'::jsonb
            and jsonb_typeof(p_payload#>'{payload,nodos}')='array'
            and not exists(select 1 from jsonb_array_elements(case when jsonb_typeof(p_payload#>'{payload,nodos}')='array' then p_payload#>'{payload,nodos}' else '[]' end) n(v) where jsonb_typeof(n.v) is distinct from 'string')
            and not exists(select 1 from unnest(array['evento','entorno','revision','evidencia_ref','ocurrido_en']) k
              where jsonb_typeof(p_payload->'payload'->k) is distinct from 'string')
          when 'modulo_aprobar' then$n$],
  [$o$        and ((p_payload->>'op' in ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar')$o$,
   $n$        and ((p_payload->>'op' in ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar','implementacion_registrar')$n$]
 ] LOOP
  IF array_length(string_to_array(patched,r[1]),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'NUCLEO_IMPLEMENTACION_ANCLA: %', left(r[1],80); END IF;
  patched := replace(patched,r[1],r[2]);
 END LOOP;
 EXECUTE patched;
END $patch$;
RESET ROLE;
REVOKE CREATE ON SCHEMA private FROM lf_governance_owner_v3;
REVOKE lf_governance_owner_v3 FROM postgres GRANTED BY postgres;
COMMIT;
