-- Todo perfil recibe en el paso 45 la arquitectura de módulos de su negocio: la ficha del módulo que
-- le toca, sus contratos y qué módulos faltan definir. Amplía el contexto publicado en #6996.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
CREATE VIEW private.lf_business_module_map_v1 AS
 SELECT 'SALY'::text AS business,'saly.nucleo_modulo_mapa_v1'::text AS source,modulo,estado,version,hash,ficha,recibe,entrega FROM saly.nucleo_modulo_mapa_v1
 UNION ALL
 SELECT 'LF','lf_ops.nucleo_modulo_mapa_v1',modulo,estado,version,hash,ficha,recibe,entrega FROM lf_ops.nucleo_modulo_mapa_v1;
REVOKE ALL ON private.lf_business_module_map_v1 FROM PUBLIC, anon, authenticated;

DO $patch$
DECLARE def text; patched text; acl aclitem[]; r text[]; huella text;
BEGIN
 SELECT pg_get_functiondef(p.oid),p.proacl,encode(sha256(convert_to(p.prosrc,'UTF8')),'hex') INTO STRICT def,acl,huella
  FROM pg_proc p WHERE p.oid='private.lf_business_discovery_context_v1(text,jsonb)'::regprocedure;
 IF huella IS DISTINCT FROM '893225cf010039d15cd6ced4f12746d71c70b92a9991ef7a7668b5f374e7f6e4' THEN
  RAISE EXCEPTION 'PROFILE_BUSINESS_CONTEXT_PRESTATE_DRIFT' USING HINT='Rehacer esta migración sobre la función publicada.';
 END IF;
 patched:=def;
 FOREACH r SLICE 1 IN ARRAY ARRAY[
  [$o$  v_objective text;
BEGIN$o$,
   $n$  v_objective text;
  v_map jsonb;
BEGIN$n$],
  [$o$  -- Latest reviewed deliverable of each profile$o$,
   $n$  -- The requested module, or the closest ones, with what they own and exchange. Only names and
  -- versions travel; the full card is read on demand. Modules without a card are shown as pending.
  SELECT jsonb_strip_nulls(jsonb_build_object('source',min(m.source),
     'defined',count(*) FILTER (WHERE m.estado IN ('PUBLICADA','CANDIDATA')),
     'pending',jsonb_agg(m.modulo ORDER BY m.modulo) FILTER (WHERE m.estado='SIN_FICHA'),
     'cards',(SELECT jsonb_agg(jsonb_strip_nulls(jsonb_build_object('module',c.modulo,'state',c.estado,'version',c.version,'sha256',c.hash,
         'purpose',left(c.ficha->>'proposito',160),'owns',c.ficha->'objeto_propio',
         'from',(SELECT jsonb_agg(DISTINCT x->>'entrega') FROM jsonb_array_elements(c.recibe) x),
         'to',(SELECT jsonb_agg(DISTINCT x->>'recibe') FROM jsonb_array_elements(c.entrega) x))) ORDER BY c.puesto)
       FROM (SELECT y.*,CASE WHEN upper(btrim(p_handoff#>>'{scope,target_hint}')) IN (y.modulo,replace(y.modulo,'_',' ')) THEN 0
                ELSE (SELECT q.i FROM jsonb_array_elements_text(v_related) WITH ORDINALITY q(code,i) WHERE q.code=y.modulo) END AS puesto
             FROM private.lf_business_module_map_v1 y WHERE y.business=v_business AND y.ficha IS NOT NULL) c
       WHERE c.puesto IS NOT NULL AND c.puesto<=(SELECT CASE WHEN EXISTS(SELECT FROM private.lf_business_module_map_v1 z WHERE z.business=v_business AND z.ficha IS NOT NULL
          AND upper(btrim(p_handoff#>>'{scope,target_hint}')) IN (z.modulo,replace(z.modulo,'_',' '))) THEN 0 ELSE 2 END))))
   INTO v_map FROM private.lf_business_module_map_v1 m WHERE m.business=v_business HAVING count(*)>0;

  -- Latest reviewed deliverable of each profile$n$],
  [$o$'inventory',v_inventory,'related',v_related,$o$,
   $n$'inventory',v_inventory,'related',v_related,'module_map',v_map,$n$],
  [$o$    'refs',jsonb_build_object($o$,
   $n$    'refs',jsonb_build_object('module','supabase://'||(v_map->>'source')||'/{modulo}',$n$],
  [$o$      'CLASIFICAR',$o$,
   $n$      'MODULOS','Respetar la ficha: un dato tiene un solo módulo dueño y se comparte por contrato. Si el módulo está en pending, proponer su ficha.',
      'CLASIFICAR',$n$]
 ] LOOP
  IF array_length(string_to_array(patched,r[1]),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'PROFILE_BUSINESS_MODULES_ANCHOR: %',left(r[1],60); END IF;
  patched:=replace(patched,r[1],r[2]);
 END LOOP;
 EXECUTE patched;
 IF (SELECT proacl FROM pg_proc WHERE oid='private.lf_business_discovery_context_v1(text,jsonb)'::regprocedure) IS DISTINCT FROM acl THEN
  RAISE EXCEPTION 'PROFILE_BUSINESS_CONTEXT_ACL_DRIFT'; END IF;
END $patch$;
COMMIT;
