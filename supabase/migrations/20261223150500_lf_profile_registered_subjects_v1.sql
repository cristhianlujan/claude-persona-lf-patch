-- El paso 45 busca el objeto pedido en los registros del negocio antes de tratarlo como nuevo.
-- Corrige #6996: un tipo distinto de MODULE se declaraba NO_EXACT_MATCH sin buscarlo.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';

-- One branch per registered source. Another business, kind or source is one more branch here;
-- no profile, channel or consumer changes. Modules keep their own exact resolver.
CREATE VIEW private.lf_business_objects_v1 AS
 WITH nucleo AS (
  SELECT 'SALY'::text AS business,'saly.nucleo_reglas'::text AS source,r.codigo,r.estado::text AS estado,v.titulo,v.version,v.hash
   FROM saly.nucleo_reglas r LEFT JOIN LATERAL (SELECT x.titulo,x.version,x.hash FROM saly.nucleo_regla_versiones x
    WHERE x.regla=r.codigo AND x.estado IN ('PUBLICADA','CANDIDATA') ORDER BY x.vigente_hasta IS NULL DESC,x.estado='PUBLICADA' DESC,x.version DESC LIMIT 1) v ON true
  UNION ALL
  SELECT 'LF','lf_ops.nucleo_reglas',r.codigo,r.estado::text,v.titulo,v.version,v.hash
   FROM lf_ops.nucleo_reglas r LEFT JOIN LATERAL (SELECT x.titulo,x.version,x.hash FROM lf_ops.nucleo_regla_versiones x
    WHERE x.regla=r.codigo AND x.estado IN ('PUBLICADA','CANDIDATA') ORDER BY x.vigente_hasta IS NULL DESC,x.estado='PUBLICADA' DESC,x.version DESC LIMIT 1) v ON true)
 SELECT business,source,'REGLA'::text AS kind,codigo AS code,titulo AS name,estado AS state,version,hash AS sha256 FROM nucleo
 UNION ALL
 -- The same code in the older table is the same rule, not a second object.
 SELECT 'SALY','saly.reglas','REGLA',g.codigo,g.titulo,g.estado::text,NULL,NULL FROM saly.reglas g
  WHERE g.vigente AND NOT EXISTS(SELECT FROM saly.nucleo_reglas n WHERE n.codigo=g.codigo)
 UNION ALL SELECT 'SALY','saly.decisiones','DECISION',d.codigo,d.titulo,d.estado::text,NULL,NULL FROM saly.decisiones d WHERE d.vigente
 UNION ALL SELECT 'LF','lf_ops.pantallas','PANTALLA',p.codigo,p.nombre,p.estado::text,NULL,NULL FROM lf_ops.pantallas p WHERE p.activa;
REVOKE ALL ON private.lf_business_objects_v1 FROM PUBLIC, anon, authenticated;

-- Exact code first, then exact name, always of the requested kind. A code mentioned inside a longer
-- request is a lead with its identity; it never identifies the subject.
CREATE FUNCTION private.lf_business_object_lookup_v1(p_business text,p_kind text,p_hint text)
 RETURNS jsonb LANGUAGE sql STABLE SET search_path TO 'pg_catalog','private'
AS $lookup$
 WITH q AS (SELECT upper(btrim(p_hint)) AS hint,
   CASE upper(p_kind) WHEN 'RULE' THEN 'REGLA' WHEN 'SCREEN' THEN 'PANTALLA' ELSE upper(p_kind) END AS kind),
 o AS (SELECT x.*,q.hint,q.kind AS wanted FROM private.lf_business_objects_v1 x CROSS JOIN q WHERE x.business=p_business),
 by_code AS (SELECT * FROM o WHERE kind=wanted AND upper(code)=hint),
 hits AS (SELECT * FROM by_code UNION ALL
   SELECT * FROM o WHERE kind=wanted AND upper(btrim(name))=hint AND NOT EXISTS(SELECT FROM by_code)),
 mentions AS (SELECT * FROM o WHERE upper(code)=ANY(regexp_split_to_array(hint,'[^A-Z0-9_-]+')))
 SELECT jsonb_build_object(
  'matches',(SELECT count(*) FROM hits),
  'candidates',(SELECT jsonb_agg(code ORDER BY code) FROM hits),
  'object',(SELECT jsonb_strip_nulls(jsonb_build_object('kind',kind,'code',code,'name',left(name,160),'state',state,
     'version',version,'sha256',sha256,'source',source)) FROM hits ORDER BY code LIMIT 1),
  'mentions',(SELECT jsonb_agg(jsonb_strip_nulls(jsonb_build_object('kind',kind,'code',code,'state',state,'version',version,'source',source)) ORDER BY code)
     FROM (SELECT * FROM mentions ORDER BY code LIMIT 8) m),
  'mentions_total',(SELECT count(*) FROM mentions),
  'searched_sources',coalesce((SELECT jsonb_agg(DISTINCT source) FROM o WHERE kind=wanted),'[]'::jsonb))
$lookup$;
REVOKE ALL ON FUNCTION private.lf_business_object_lookup_v1(text,text,text) FROM PUBLIC, anon, authenticated;

DO $patch$
DECLARE def text; acl aclitem[]; r text[]; huella text;
BEGIN
 SELECT pg_get_functiondef(p.oid),p.proacl,encode(sha256(convert_to(p.prosrc,'UTF8')),'hex') INTO STRICT def,acl,huella
  FROM pg_proc p WHERE p.oid='private.lf_profile_stage_channel_context_v1(text,jsonb,jsonb,text)'::regprocedure;
 IF huella IS DISTINCT FROM '38eb7237127d730d4a9f8e792c9e338b427c6f63613a47e3de9c5ebc104039ba' THEN
  RAISE EXCEPTION 'PROFILE_REGISTERED_SUBJECT_PRESTATE_DRIFT' USING HINT='Rehacer esta migración sobre la función publicada.';
 END IF;
 FOREACH r SLICE 1 IN ARRAY ARRAY[
  [$o$  v_new_subject boolean:=false;
BEGIN$o$,
   $n$  v_new_subject boolean:=false;
  v_objects jsonb;
BEGIN$n$],
  [$o$'PEDIDO_GRAFICO','PIEZA_PUBLICITARIA') THEN
    v_new_subject:=true;
  END IF;$o$,
   $n$'PEDIDO_GRAFICO','PIEZA_PUBLICITARIA') THEN
    -- Only a subject that was looked for and not found is a subject to define.
    v_objects:=private.lf_business_object_lookup_v1(p_handoff->>'business',v_kind,p_handoff#>>'{scope,target_hint}');
    IF (v_objects->>'matches')::bigint>1 THEN
      RETURN jsonb_build_object('status','BLOCKED','server_validated',false,
        'blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED','business',p_handoff->>'business','target_type',v_kind,
        'exact_matches',v_objects->'matches','candidates',v_objects->'candidates',
        'action','Several registered objects share this name. Repeat the request with the exact code of one candidate.');
    ELSIF (v_objects->>'matches')::bigint=1 THEN
      v_pc:=jsonb_build_object('schema_version','LF_PROFILE_REGISTERED_OBJECT_V1','status','RESOLVED',
        'business',p_handoff->>'business','target_type',v_kind,'subject_ref',v_objects#>>'{object,code}',
        'object',v_objects->'object','source',v_objects#>>'{object,source}',
        'source_refs',jsonb_build_array('supabase://'||(v_objects#>>'{object,source}')||'/'||(v_objects#>>'{object,code}')),
        'resolution_method','EXACT_REGISTERED_OBJECT','canonical_read_only',true,
        'effect_authority',false,'downstream_execution_allowed',false);
    ELSE
      v_new_subject:=true;
    END IF;
  END IF;$n$],
  [$o$'source','business_context',
      'canonical_read_only',true,'effect_authority',false,'downstream_execution_allowed',false);$o$,
   $n$'source','business_context',
      'canonical_read_only',true,'effect_authority',false,'downstream_execution_allowed',false)
      ||CASE WHEN v_objects IS NULL THEN '{}'::jsonb ELSE jsonb_strip_nulls(jsonb_build_object(
        'searched_sources',v_objects->'searched_sources','registered_mentions',v_objects->'mentions',
        'registered_mentions_total',nullif((v_objects->>'mentions_total')::bigint,0))) END;$n$]
 ] LOOP
  IF array_length(string_to_array(def,r[1]),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'PROFILE_REGISTERED_SUBJECT_ANCHOR: %',left(r[1],60); END IF;
  def:=replace(def,r[1],r[2]);
 END LOOP;
 EXECUTE def;
 IF (SELECT proacl FROM pg_proc WHERE oid='private.lf_profile_stage_channel_context_v1(text,jsonb,jsonb,text)'::regprocedure) IS DISTINCT FROM acl THEN
  RAISE EXCEPTION 'PROFILE_REGISTERED_SUBJECT_ACL_DRIFT'; END IF;
END $patch$;
COMMIT;
