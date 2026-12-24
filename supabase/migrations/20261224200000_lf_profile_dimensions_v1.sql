-- Cada dimensión del análisis tiene un responsable y quien la recibe la contesta.
-- En el Login de SALY el Analista marcó lista una parte llamada "Formulario, mensajes, tema y accesibilidad"
-- sin que ningún requisito tratara el tema ni la accesibilidad (EXEC-PROFILE-GATE2-4402F8916B48F9FBC3320F4C),
-- y nada lo hizo notar. Aquí la lista es dato (ANALYSIS_DIMENSIONS) y el perfil se deduce de su
-- responsabilidad registrada: no hay nombres de perfiles en el código.
-- Esta migración no cambia ninguna ejecución: la lista nace apagada ("enabled":false) y así no se entrega ni se exige
-- nada. Se enciende con una fila nueva cuando los siete perfiles ya declaran dimension_answers.
BEGIN;

INSERT INTO private.lf_profile_capability_registry_v1(profile_code,capability_code,status,source_ref,updated_at)
SELECT p,c,'CURRENT','supabase://public.lf_activos/'||p,now() FROM (VALUES
 ('PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531','EXPERIENCE_DEFINITION'),
 ('PERFIL-UI-ARCHITECT','ACCESSIBILITY_DEFINITION'),
 ('PERFIL-PROCESS-ARCHITECT-LF','OPERATIONAL_LIMITS_DEFINITION'),
 ('PERFIL-PROCESS-ARCHITECT-LF','LAUNCH_DEFINITION')) v(p,c);

-- Dimensiones que contesta un perfil: las de sus responsabilidades. La responsabilidad "collector" las recibe todas,
-- con el responsable de cada una. NULL si la lista está apagada o no le toca ninguna.
CREATE FUNCTION private.lf_profile_dimensions_v1(p_profile_code text) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' AS $fn$
 WITH doc AS (
  SELECT c.config_value::jsonb d FROM plataforma.config_global c
  WHERE c.scope='NUCLEO' AND c.config_key='ANALYSIS_DIMENSIONS' AND c.value_type='JSON'
   AND c.value_status='REAL' AND c.valid_from<=now()
  ORDER BY c.valid_from DESC LIMIT 1
 ), mine AS (
  SELECT array_agg(k.capability_code) caps FROM private.lf_profile_capability_registry_v1 k
  WHERE k.profile_code=p_profile_code AND k.status='CURRENT'
 )
 SELECT jsonb_agg(CASE WHEN doc.d->>'collector'=ANY(mine.caps) THEN x.item ELSE x.item-'owner' END ORDER BY x.n)
 FROM doc CROSS JOIN mine CROSS JOIN LATERAL jsonb_array_elements(doc.d->'dimensions') WITH ORDINALITY x(item,n)
 WHERE doc.d->'enabled'='true'::jsonb AND (doc.d->>'collector'=ANY(mine.caps) OR x.item->>'owner'=ANY(mine.caps))
$fn$;
REVOKE ALL ON FUNCTION private.lf_profile_dimensions_v1(text) FROM PUBLIC;

-- Dimensiones entregadas en el paso 45 que la salida no contesta. Se compara contra lo que esa ejecución recibió:
-- si no recibió ninguna, no se le exige ninguna. Una respuesta vale si está completa: DEFINIDA con fuente,
-- FALTA con quién la define y qué frena, NO_APLICA con motivo y solo donde se admite.
CREATE FUNCTION private.lf_profile_dimensions_unanswered_v1(p_execution_id text,p_output jsonb) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' AS $fn$
 SELECT coalesce(jsonb_agg('DELIVERABLE_REQUIRED:dimension_answers.'||(x.item->>'dimension') ORDER BY x.n),'[]'::jsonb)
 FROM public.lf_operation_execution_steps s
 JOIN public.lf_eventos ev ON ev.id::text=s.evidence_payload->>'context_event_id' AND ev.created_by_execution_id=s.execution_id
 CROSS JOIN LATERAL jsonb_array_elements(CASE
   WHEN jsonb_typeof(ev.payload#>'{context_receipt,business_context,dimensions}')='array'
   THEN ev.payload#>'{context_receipt,business_context,dimensions}' ELSE '[]'::jsonb END) WITH ORDINALITY x(item,n)
 WHERE s.execution_id=p_execution_id AND s.step_id='context_admission' AND NOT EXISTS (
  SELECT FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_output->'dimension_answers')='array'
    THEN p_output->'dimension_answers' ELSE '[]'::jsonb END) a(r)
  WHERE a.r->>'dimension'=x.item->>'dimension' AND a.r->>'detail' ~ '[^[:space:]]'
   AND CASE a.r->>'answer'
    WHEN 'DEFINIDA' THEN jsonb_path_exists(a.r,'strict $.source_refs[*]',silent=>true)
    WHEN 'FALTA' THEN jsonb_path_exists(a.r,'strict $.defined_by[*]',silent=>true) AND jsonb_path_exists(a.r,'strict $.blocks[*]',silent=>true)
    WHEN 'NO_APLICA' THEN x.item->'always' IS DISTINCT FROM 'true'::jsonb
    ELSE false END)
$fn$;
REVOKE ALL ON FUNCTION private.lf_profile_dimensions_unanswered_v1(text,jsonb) FROM PUBLIC;

DO $patch$
DECLARE def text; acl aclitem[]; c record; r text[];
BEGIN
 FOR c IN SELECT * FROM (VALUES
  -- 1. Paso 45: el conocimiento del negocio lleva las dimensiones del perfil.
  ('private.lf_business_discovery_context_v1(text,jsonb)','af871e9cce82249366799c307ebc4584',ARRAY[
   [$o$    'objective',v_objective,'modules',v_modules,$o$,
    $n$    'dimensions',private.lf_profile_dimensions_v1(p_handoff->>'profile_code'),
    'objective',v_objective,'modules',v_modules,$n$]]),
  -- 2. Una pantalla registrada de LF se admite sin conocimiento del negocio. Conserva su contexto y suma solo
  -- las dimensiones; si no caben en el presupuesto, vuelve la misma admisión de siempre.
  ('private.lf_profile_stage_channel_context_v1(text,jsonb,jsonb,text)','c287e3a0a64554e7fd7640e5fae18c05',ARRAY[
   [$o$  v_general boolean:=false;
$o$,
    $n$  v_general boolean:=false;
  v_screen boolean:=false;
$n$],
   [$o$    ELSIF v_passthrough->>'status'='READY' OR NOT EXISTS ($o$,
    $n$    ELSIF v_passthrough->>'status'='READY' AND private.lf_profile_dimensions_v1(p_handoff->>'profile_code') IS NOT NULL THEN
      v_screen:=true;
      p_base_context:=v_passthrough;
    ELSIF v_passthrough->>'status'='READY' OR NOT EXISTS ($n$],
   [$o$    IF v_knowledge->>'status' IS DISTINCT FROM 'READY' THEN v_knowledge:=NULL; END IF;
$o$,
    $n$    IF v_knowledge->>'status' IS DISTINCT FROM 'READY' THEN v_knowledge:=NULL; END IF;
    IF v_screen AND v_knowledge IS NOT NULL THEN
      v_knowledge:=jsonb_build_object('schema_version',v_knowledge->'schema_version','status','READY',
        'business',v_knowledge->'business','dimensions',v_knowledge->'dimensions','projection','DIMENSIONS_ONLY');
    END IF;
$n$]]),
  -- 3. Paso 70: la entrega completa contesta lo que recibió. Una salida sin entrega (DELIVERABLE_NOT_DUE) queda exenta.
  ('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)','7091b14866f0015c8e7dbc33706819fc',ARRAY[
   [$o$         order by c.valid_from desc limit 1) then
      requirements:=null;
    end if;
$o$,
    $n$         order by c.valid_from desc limit 1) then
      requirements:=null;
    else
      hard:=hard||private.lf_profile_dimensions_unanswered_v1(p_execution_id,execute_step.evidence_payload->'profile_output');
    end if;
$n$],
   [$o$'Completar campos, conectar nodos,$o$,$n$'Completar campos, contestar cada dimensión recibida, conectar nodos,$n$]])
 ) x(sig,md5,edits) LOOP
  SELECT pg_get_functiondef(oid),proacl INTO def,acl FROM pg_proc WHERE oid=to_regprocedure(c.sig);
  IF md5(def) IS DISTINCT FROM c.md5 THEN
   RAISE EXCEPTION 'Reconciliar la definición vigente de % antes de aplicar (%)',c.sig,md5(def);
  END IF;
  FOREACH r SLICE 1 IN ARRAY c.edits LOOP
   IF array_length(string_to_array(def,r[1]),1)<>2 THEN
    RAISE EXCEPTION 'Texto no único en %: %',c.sig,left(r[1],80);
   END IF;
   def:=replace(def,r[1],r[2]);
  END LOOP;
  EXECUTE def;
  IF (SELECT proacl FROM pg_proc WHERE oid=to_regprocedure(c.sig)) IS DISTINCT FROM acl THEN
   RAISE EXCEPTION 'Los permisos de % cambiaron',c.sig;
  END IF;
 END LOOP;
END $patch$;

DO $config$
DECLARE k constant text:='ANALYSIS_DIMENSIONS';
BEGIN
 PERFORM pg_advisory_xact_lock(hashtextextended('NUCLEO:'||k,0));
 IF EXISTS (SELECT FROM plataforma.config_global WHERE scope='NUCLEO' AND config_key=k) THEN
  RAISE EXCEPTION 'Reconciliar la versión existente de % antes de aplicar',k;
 END IF;
 INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,description)
 VALUES('NUCLEO',k,$json${"version":1,"enabled":false,"collector":"PROGRAMMING_ANALYSIS","dimensions":[
   {"dimension": "ALCANCE", "question": "¿Para quién es, qué resuelve y qué queda fuera?", "owner": "PROGRAMMING_ANALYSIS", "always": true},
   {"dimension": "REGLAS", "question": "¿Qué pasa en el caso normal, en el límite y en el rechazo?", "owner": "PROGRAMMING_ANALYSIS", "always": true},
   {"dimension": "RECORRIDO", "question": "¿Qué ve y hace la persona, paso a paso, también si algo falla?", "owner": "EXPERIENCE_DEFINITION"},
   {"dimension": "VISUAL", "question": "¿Cambia algo que se ve? ¿Contra qué se compara?", "owner": "VISUAL_DEFINITION"},
   {"dimension": "ACCESIBILIDAD", "question": "¿Puede usarlo alguien con teclado, lector de pantalla o baja visión?", "owner": "ACCESSIBILITY_DEFINITION"},
   {"dimension": "DATOS", "question": "¿Qué se guarda, por cuánto tiempo y qué exige la ley?", "owner": "DATA_ANALYSIS"},
   {"dimension": "SEGURIDAD", "question": "¿Quién puede hacerlo y cómo se podría abusar?", "owner": "SECURITY_ANALYSIS"},
   {"dimension": "SERVICIOS", "question": "¿Con qué se conecta, qué entra, qué sale y qué responde en cada caso?", "owner": "PROGRAMMING_IMPLEMENTATION"},
   {"dimension": "RAPIDEZ_Y_FALLAS", "question": "¿Cuánto puede tardar, con cuánta gente y qué pasa si algo se cae?", "owner": "OPERATIONAL_LIMITS_DEFINITION"},
   {"dimension": "PUESTA_EN_MARCHA", "question": "¿Cómo se activa, se mide, se atiende y se deshace?", "owner": "LAUNCH_DEFINITION"}
 ]}$json$::jsonb::text,'JSON','REAL',
  'Dimensiones del análisis y la responsabilidad que define cada una. Mismos códigos que la skill programming_analysis.');
END $config$;
COMMIT;
