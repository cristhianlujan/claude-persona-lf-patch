-- T03 · Contexto documental de lectura. Sin alias ni cambios en el catálogo de pantallas.
-- Huellas Drive: párrafos del documento unidos por LF, UTF-8 sin terminador adicional.
BEGIN;
SET LOCAL lock_timeout='3s';
-- REVISAR A: el pedido sellado debe coincidir con el literal y las dos fuentes.
DO $binding$
BEGIN
  IF NOT EXISTS (
    SELECT FROM public.lf_operation_execution e
    WHERE e.execution_id='EXEC-PROFILE-GATE2-ABDBDFDB833D434159DB8724'
      AND e.manifest#>>'{router_profile_handoff,request_sha256}'='492d5627b76a0662f6785b1f245cc49bdab38cb75482538e72a12217c99c1343'
      AND encode(sha256(convert_to(e.manifest#>>'{router_profile_handoff,literal_request}','UTF8')),'hex')='492d5627b76a0662f6785b1f245cc49bdab38cb75482538e72a12217c99c1343'
      AND e.manifest->>'read_only'='true' AND e.manifest->>'no_write'='true'
  ) THEN
    RAISE EXCEPTION 'PRODUCT_DOCUMENT_REQUEST_DRIFT'
      USING HINT='Releer el pedido original y sus permisos antes de regenerar el dato.';
  END IF;
END
$binding$;
INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,description,valid_from)
VALUES ('NUCLEO','PRODUCT_DOCUMENT:492d5627b76a0662f6785b1f245cc49bdab38cb75482538e72a12217c99c1343',
$doc${
  "business": "LF",
  "profile_code": "PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531",
  "scope_hint": "LF H-021 REQ_HOME_01 y REQ_HOME_02, documentos candidatos V2 de mayo de 2026",
  "subject_ref": "H-021",
  "screen_name": "Home 2 / H-021 Home / Landing",
  "source_status": "CANDIDATO V2 · mayo 2026 · pendiente legal",
  "cta": "Ver si tengo una oferta",
  "destination": "/simulador",
  "constraints": [
    "Alternativa referencial sin promesas ni presión.",
    "Sin captura sensible en Home. Consentimiento explícito y tratamiento visible en el simulador. Sin PII en analítica."
  ],
  "sources": [
    {
      "ref": "https://docs.google.com/document/d/1t9fVjNq_856OvE7nFUud_-E5Z-gT9nnBouhTa4RjJyc/edit",
      "title": "REQ_HOME_01_UX_UI_GOLDEN_SCREEN_COMPLETO",
      "text_sha256": "507736ab6b3dee4ee0a9ef6572ca3e33a58fe5ab8ea566d9cec56786d2a00c06"
    },
    {
      "ref": "https://docs.google.com/document/d/1wG_In_jwWIb11wv4-aa1-BxoRXU3SNZuYeM8rpvMqhE/edit",
      "title": "REQ_HOME_02_BLOQUES_UX_UI",
      "text_sha256": "fa373b9b1c597b7c6737152bc665e53fd32ddf4a51e58a6758f7b6cbeb48da33"
    }
  ]
}$doc$,'JSON','REAL',
'Fuentes documentales para revisión de Home 2. No define la navegación de producción.',now());
-- Conservar el validador de handoff, la lectura canónica, el presupuesto y el recibo existentes.
-- REVISAR B: cambio en el lector SECURITY DEFINER, limitado al documento sellado.
DO $patch$
DECLARE
  fn regprocedure := 'public.lf_profile_execution_channel_context_lf_v1(text,jsonb,jsonb)'::regprocedure;
  src text;
  definition text;
  anchor text := $old$    IF v_pc->>'status' IS DISTINCT FROM 'RESOLVED' THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED',$old$;
  addition text := $new$    -- Only an approved document snapshot may resolve a read-only document request.
    IF v_pc->>'status'='AMBIGUOUS_SUBJECT'
       AND v_pc->>'exact_screen_matches'='0'
       AND v_product_scope->>'target_type'='DOCUMENT'
       AND p_handoff#>>'{semantic_request,router_action_binding,channel_effect_authority}'='false'
    THEN
      DECLARE
        doc jsonb;
      BEGIN
        SELECT c.config_value::jsonb INTO doc
        FROM plataforma.config_global c
        JOIN public.lf_operation_execution e ON e.execution_id=p_execution_id
        WHERE c.scope='NUCLEO'
          AND c.config_key='PRODUCT_DOCUMENT:'||(p_handoff->>'request_sha256')
          AND c.value_type='JSON' AND c.value_status='REAL' AND c.valid_from<=now()
          AND e.manifest->'router_profile_handoff'=p_handoff
          AND p_handoff->>'request_sha256'=encode(sha256(convert_to(p_handoff->>'literal_request','UTF8')),'hex')
          AND e.manifest->>'read_only'='true' AND e.manifest->>'no_write'='true'
        ORDER BY c.valid_from DESC LIMIT 1;
        IF jsonb_typeof(doc->'sources')='array' AND doc->>'business'=p_handoff->>'business'
           AND doc->>'profile_code'=p_handoff->>'profile_code'
           AND doc->>'scope_hint'=v_product_scope->>'target_hint'
           AND nullif(btrim(doc->>'subject_ref'),'') IS NOT NULL
           AND nullif(btrim(doc->>'screen_name'),'') IS NOT NULL
           AND jsonb_array_length(CASE WHEN jsonb_typeof(doc->'sources')='array' THEN doc->'sources' ELSE '[]'::jsonb END)>0
           AND NOT EXISTS (
             SELECT FROM jsonb_array_elements(CASE WHEN jsonb_typeof(doc->'sources')='array' THEN doc->'sources' ELSE '[]'::jsonb END) s
             WHERE nullif(btrim(s->>'ref'),'') IS NULL
                OR coalesce(s->>'text_sha256','') !~ '^[0-9a-f]{64}$'
           )
        THEN
          v_pc:=jsonb_build_object(
            'schema_version','LF_PRODUCT_DOCUMENT_CONTEXT_V1',
            'status','RESOLVED','subject_type','DOCUMENT',
            'subject_ref',doc->>'subject_ref','screen_code',doc->>'subject_ref',
            'screen_name',doc->>'screen_name','product_context',doc,
            'canonical_read_only',true,'downstream_execution_allowed',false);
        END IF;
      END;
    END IF;
$new$;
BEGIN
  -- REVISAR C: compare el cuerpo original y rechace deriva.
  SELECT prosrc,pg_get_functiondef(oid) INTO STRICT src,definition FROM pg_proc WHERE oid=fn;
  IF encode(sha256(convert_to(src,'UTF8')),'hex') <> 'f03fa8c4056cad1df27ebc4122c3b1270dbae54e27ed4e40e2b927131474eaca'
     OR strpos(src,anchor)=0 THEN
    RAISE EXCEPTION 'PRODUCT_DOCUMENT_SOURCE_DRIFT'
      USING HINT='Releer la función LF y regenerar el parche sobre la versión actual.';
  END IF;
  definition:=replace(definition,anchor,addition||anchor);
  definition:=replace(definition,
    $old$          else 'public.lf_router_product_context_v1'$old$,
    $new$          when v_pc->>'schema_version'='LF_PRODUCT_DOCUMENT_CONTEXT_V1'
            then 'plataforma.config_global/NUCLEO/PRODUCT_DOCUMENT'
          else 'public.lf_router_product_context_v1'$new$);
  EXECUTE definition;
  -- REVISAR D: readback exacto del nuevo cuerpo y del JSON efectivo antes de COMMIT.
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid=fn)
       IS DISTINCT FROM '10a2f14f94c8de36854d5aea284aff3d00cbd7a4d9a63533783203533d530165'
     OR (SELECT encode(sha256(convert_to(config_value,'UTF8')),'hex')
         FROM plataforma.config_global
         WHERE scope='NUCLEO' AND config_key='PRODUCT_DOCUMENT:492d5627b76a0662f6785b1f245cc49bdab38cb75482538e72a12217c99c1343'
           AND value_type='JSON' AND value_status='REAL' AND valid_from<=now()
         ORDER BY valid_from DESC LIMIT 1) IS DISTINCT FROM '66d8a9c178ddc8afa1d092be71a88000cb7bfce6fbaf66449ab5c8f6d24c1dd7'
  THEN
    RAISE EXCEPTION 'PRODUCT_DOCUMENT_READBACK_FAILED'
      USING HINT='Revertir el lote y contrastar el cuerpo, la configuración efectiva y las dos huellas Drive.';
  END IF;
END
$patch$;
COMMIT;
