BEGIN;
-- R-P1b: deterministic overlap for the registered boolean/text vocabulary.
-- Unknown syntax, types, evaluation errors or exhausted bounded search are
-- UNDETERMINED, never DISJOINT. No dynamic SQL or cognitive evaluation.
CREATE FUNCTION plataforma.nucleo_efectos_opuestos_v1(a text,b text)
RETURNS boolean LANGUAGE sql IMMUTABLE
SET search_path TO 'pg_catalog' AS $effects$
 SELECT coalesce((a='PERMITIR' AND b IN ('BLOQUEAR','ESPERAR','CORREGIR'))
              OR (b='PERMITIR' AND a IN ('BLOQUEAR','ESPERAR','CORREGIR')),false)
$effects$;
REVOKE ALL ON FUNCTION plataforma.nucleo_efectos_opuestos_v1(text,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION plataforma.nucleo_overlap_expr_supported_v1(c jsonb)
RETURNS boolean LANGUAGE plpgsql STABLE
SET search_path TO 'pg_catalog','plataforma' AS $$
DECLARE op text:=c->>'op'; x jsonb; typ text;
BEGIN
 IF jsonb_typeof(c) IS DISTINCT FROM 'object' THEN RETURN false; END IF;
 IF c ? 'lit' THEN RETURN jsonb_typeof(c->'lit')='boolean'; END IF;
 IF c ? 'hecho' THEN
   SELECT tipo_dato INTO typ FROM plataforma.nucleo_hechos WHERE codigo=c->>'hecho';
   RETURN typ IS NOT DISTINCT FROM 'boolean';
 END IF;
 IF op='no' THEN RETURN plataforma.nucleo_overlap_expr_supported_v1(c->'izq'); END IF;
 IF op IN ('y','o') THEN RETURN plataforma.nucleo_overlap_expr_supported_v1(c->'izq')
     AND plataforma.nucleo_overlap_expr_supported_v1(c->'der'); END IF;
 IF op NOT IN ('=','!=') OR op IS NULL THEN RETURN false; END IF;
 FOREACH x IN ARRAY ARRAY[c->'izq',c->'der'] LOOP
   IF jsonb_typeof(x) IS DISTINCT FROM 'object' THEN RETURN false; END IF;
   IF x ? 'hecho' THEN
     SELECT tipo_dato INTO typ FROM plataforma.nucleo_hechos WHERE codigo=x->>'hecho';
     IF typ IS NULL OR typ NOT IN ('boolean','text') THEN RETURN false; END IF;
   ELSIF x ? 'lit' THEN
     IF jsonb_typeof(x->'lit') NOT IN ('string','boolean','number','null') THEN RETURN false; END IF;
   ELSIF x ? 'param' THEN
     IF jsonb_typeof(plataforma.nucleo_eval_v1(x,'{}')) NOT IN ('string','boolean','number','null') THEN RETURN false; END IF;
   ELSE RETURN false;
   END IF;
 END LOOP;
 RETURN true;
EXCEPTION WHEN others THEN RETURN false;
END $$;

CREATE FUNCTION plataforma.nucleo_overlap_partial_v1(c jsonb,e jsonb)
RETURNS boolean LANGUAGE plpgsql STABLE
SET search_path TO 'pg_catalog','plataforma' AS $$
DECLARE a boolean; b boolean; op text:=c->>'op'; out0 jsonb;
BEGIN
 IF op='no' THEN RETURN NOT plataforma.nucleo_overlap_partial_v1(c->'izq',e); END IF;
 IF op IN ('y','o') THEN
   a:=plataforma.nucleo_overlap_partial_v1(c->'izq',e);
   b:=plataforma.nucleo_overlap_partial_v1(c->'der',e);
   IF op='y' THEN RETURN a AND b; ELSE RETURN a OR b; END IF;
 END IF;
 IF EXISTS(SELECT 1 FROM plataforma.nucleo_nodos_condicion_v1(c) x
           WHERE x ? 'hecho' AND NOT e ? (x->>'hecho')) THEN RETURN NULL; END IF;
 out0:=plataforma.nucleo_eval_v1(c,e);
 IF jsonb_typeof(out0) IS DISTINCT FROM 'boolean' THEN RETURN NULL; END IF;
 RETURN (out0::text)::boolean;
END $$;

CREATE FUNCTION plataforma.nucleo_overlap_search_v1(a jsonb,b jsonb,dom jsonb,e jsonb,budget integer)
RETURNS jsonb LANGUAGE plpgsql STABLE
SET search_path TO 'pg_catalog','plataforma' AS $$
DECLARE av boolean; bv boolean; k text; val jsonb; child jsonb; used integer:=1;
 unknown0 boolean:=false; witness jsonb:=e;
BEGIN
 IF budget<=0 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','SEARCH_BUDGET','visited',0); END IF;
 av:=plataforma.nucleo_overlap_partial_v1(a,e); bv:=plataforma.nucleo_overlap_partial_v1(b,e);
 IF av IS FALSE OR bv IS FALSE THEN RETURN jsonb_build_object('status','DISJOINT','visited',used); END IF;
 IF av IS TRUE AND bv IS TRUE THEN
   FOR k,val IN SELECT key,value FROM jsonb_each(dom) WHERE NOT e ? key ORDER BY key LOOP
     witness:=witness||jsonb_build_object(k,val->0);
   END LOOP;
   IF plataforma.nucleo_eval_v1(a,witness)='true'::jsonb AND plataforma.nucleo_eval_v1(b,witness)='true'::jsonb THEN
     RETURN jsonb_build_object('status','OVERLAP','witness',witness,'visited',used);
   END IF;
   RETURN jsonb_build_object('status','UNDETERMINED','reason','WITNESS_NOT_VERIFIED','visited',used);
 END IF;
 SELECT key INTO k FROM jsonb_each(dom) WHERE NOT e ? key ORDER BY key LIMIT 1;
 IF k IS NULL THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','EVALUATION_NOT_BOOLEAN','visited',used); END IF;
 FOR val IN SELECT value FROM jsonb_array_elements(dom->k) LOOP
   child:=plataforma.nucleo_overlap_search_v1(a,b,dom,e||jsonb_build_object(k,val),budget-used);
   used:=used+coalesce((child->>'visited')::integer,0);
   IF child->>'status'='OVERLAP' THEN RETURN child||jsonb_build_object('visited',used); END IF;
   IF child->>'status'='UNDETERMINED' THEN unknown0:=true; END IF;
   IF used>=budget THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','SEARCH_BUDGET','visited',used); END IF;
 END LOOP;
 RETURN jsonb_build_object('status',CASE WHEN unknown0 THEN 'UNDETERMINED' ELSE 'DISJOINT' END,'visited',used);
EXCEPTION WHEN others THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','EVALUATION_ERROR','visited',used);
END $$;

CREATE FUNCTION plataforma.nucleo_condiciones_solapamiento_v1(a jsonb,b jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE
SET search_path TO 'pg_catalog','plataforma' AS $$
DECLARE dom jsonb:='{}'; vals jsonb:='[]'; x jsonb; k text; typ text; v jsonb; n integer:=0; fresh text;
BEGIN
 IF plataforma.nucleo_condicion_problema_v1(a) IS NOT NULL OR plataforma.nucleo_condicion_problema_v1(b) IS NOT NULL
 OR plataforma.nucleo_overlap_expr_supported_v1(a) IS NOT TRUE OR plataforma.nucleo_overlap_expr_supported_v1(b) IS NOT TRUE THEN
   RETURN jsonb_build_object('status','UNDETERMINED','reason','UNSUPPORTED_AST_OR_TYPE');
 END IF;
 -- For equality over text, all literal/parameter values plus one fresh value
 -- per text variable cover every equality partition, including fact-to-fact.
 FOR x IN SELECT z FROM (SELECT z FROM plataforma.nucleo_nodos_condicion_v1(a) z
                         UNION SELECT z FROM plataforma.nucleo_nodos_condicion_v1(b) z) s
 LOOP
   IF x ? 'lit' THEN v:=x->'lit';
   ELSIF x ? 'param' THEN v:=plataforma.nucleo_eval_v1(x,'{}');
   ELSE CONTINUE; END IF;
   IF jsonb_typeof(v)='string' AND NOT vals @> jsonb_build_array(v) THEN vals:=vals||jsonb_build_array(v); END IF;
 END LOOP;
 FOR k,typ IN SELECT DISTINCT h.codigo,h.tipo_dato
   FROM (SELECT z FROM plataforma.nucleo_nodos_condicion_v1(a) z
         UNION SELECT z FROM plataforma.nucleo_nodos_condicion_v1(b) z) s
   JOIN plataforma.nucleo_hechos h ON h.codigo=s.z->>'hecho' ORDER BY h.codigo
 LOOP
   IF typ='boolean' THEN dom:=dom||jsonb_build_object(k,'[false,true]'::jsonb);
   ELSE
     n:=n+1; fresh:='__NUCLEO_OVERLAP_OTHER_'||n;
     WHILE vals @> jsonb_build_array(fresh) LOOP fresh:=fresh||'_'; END LOOP;
     vals:=vals||jsonb_build_array(fresh);
     dom:=dom||jsonb_build_object(k,'[]'::jsonb);
   END IF;
 END LOOP;
 FOR k IN SELECT key FROM jsonb_each(dom) WHERE value='[]'::jsonb LOOP
   dom:=jsonb_set(dom,ARRAY[k],vals);
 END LOOP;
 RETURN plataforma.nucleo_overlap_search_v1(a,b,dom,'{}',65536);
EXCEPTION WHEN others THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','DOMAIN_RESOLUTION_ERROR');
END $$;

REVOKE ALL ON FUNCTION plataforma.nucleo_overlap_expr_supported_v1(jsonb),
 plataforma.nucleo_overlap_partial_v1(jsonb,jsonb),
 plataforma.nucleo_overlap_search_v1(jsonb,jsonb,jsonb,jsonb,integer),
 plataforma.nucleo_condiciones_solapamiento_v1(jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;

INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion) VALUES
 ('NUCLEO_RESULTADO_CODIGO_INVALIDO','PROPUESTA','Código de resultado ausente o sin acción correctiva registrada','Registrar el código y acción en nucleo_errores y enviar codigo_resultado.'),
 ('NUCLEO_CONTRADICCION_REGLA','PROPUESTA','Condiciones simultáneas con decisiones incompatibles en el mismo nodo','Reformular condiciones o efectos para eliminar el solapamiento; conservar el alcance autorizado.'),
 ('NUCLEO_CONTRADICCION_INDETERMINADA','PROPUESTA','No se pudo demostrar disjunción de condiciones con efectos incompatibles','Resolver el solapamiento con condiciones verificables o ampliar el evaluador determinista antes de proponer.'),
 ('NUCLEO_PROPUESTA_CONTROL_FALLIDO','PROPUESTA','Control determinista de propuesta no satisfecho','Corregir el control identificado según el detalle devuelto.');

CREATE OR REPLACE FUNCTION plataforma.nucleo_regla_proponer_v1(p jsonb, p_aplicar boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma', 'public'
AS $function$
DECLARE
  ctl jsonb := '[]'::jsonb;
  v_fam record; v_falta text; v_txt text; v_n integer; v_ok boolean;
  v_clase text := upper(p->>'clase'); v_nat text := upper(p->>'naturaleza'); v_alc text := p->>'alcance';
  v_ambito text; v_nivel text; v_clasif text := 'NUEVA'; v_prueba jsonb; v_res jsonb; v_bloq integer;
  v_lits jsonb; v_efectos jsonb; v_bajar text; v_evidencia_bajar jsonb;
  v_conf record; v_overlap jsonb; v_action text; v_code text; v_report jsonb;
  v_tipo text := upper(COALESCE(p->>'tipo','NUEVA')); v_r0 record; v_nodo0 text; v_modo0 text; v_apps integer; v_ultima record; v_ver integer;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('nucleo_proponer:' || coalesce(p->>'clave', ''), 0));

  -- 0 identidad: NUEVA exige código libre; CAMBIO exige la regla existente con la misma identidad y alcance, sin otra candidata
  IF v_tipo = 'NUEVA' THEN
    v_ok := p->>'codigo' IS NOT NULL AND NOT EXISTS (SELECT 1 FROM nucleo_reglas WHERE codigo = p->>'codigo');
    ctl := ctl || jsonb_build_object('n',0,'control','Código libre','ok',v_ok,'bloqueante',true,
      'detalle', CASE WHEN v_ok THEN '' ELSE 'El código ya existe o falta: use otro código o proponga un CAMBIO de la regla existente.' END);
  ELSIF v_tipo = 'CAMBIO' THEN
    SELECT * INTO v_r0 FROM nucleo_reglas WHERE codigo = p->>'codigo';
    SELECT nodo INTO v_nodo0 FROM nucleo_aplicaciones WHERE regla = p->>'codigo' ORDER BY nodo LIMIT 1;
    v_txt := CASE
      WHEN v_r0.codigo IS NULL THEN 'La regla ' || COALESCE(p->>'codigo','(vacía)') || ' no existe: proponga una regla NUEVA.'
      WHEN v_r0.estado NOT IN ('CANDIDATA','VIGENTE') THEN 'La regla está ' || v_r0.estado || ' y no admite cambios.'
      WHEN v_r0.clave <> p->>'clave' OR v_r0.familia <> p->>'familia' OR v_r0.naturaleza <> v_nat THEN 'Un cambio no altera clave, familia ni naturaleza: eso es una regla nueva.'
      WHEN v_nodo0 IS DISTINCT FROM v_alc THEN 'Un cambio no altera el alcance (' || COALESCE(v_nodo0,'-') || '): eso es una regla nueva o una especialización.'
      WHEN EXISTS (SELECT 1 FROM nucleo_regla_versiones WHERE regla = p->>'codigo' AND estado = 'CANDIDATA') THEN 'Ya hay una versión candidata abierta: promuévala o descártela antes de otro cambio.'
      END;
    ctl := ctl || jsonb_build_object('n',0,'control','Regla a cambiar','ok',v_txt IS NULL,'bloqueante',true,'detalle',COALESCE(v_txt,''));
  ELSIF v_tipo = 'REVISION' THEN
    -- Optimistic atomic revision; allowed ONLY before the first publication.
    SELECT * INTO v_r0 FROM nucleo_reglas WHERE codigo=p->>'codigo';
    SELECT nodo,modo INTO v_nodo0,v_modo0 FROM nucleo_aplicaciones WHERE regla=p->>'codigo' ORDER BY nodo LIMIT 1;
    SELECT count(*) INTO v_apps FROM nucleo_aplicaciones WHERE regla=p->>'codigo';
    SELECT * INTO v_ultima FROM nucleo_regla_versiones WHERE regla=p->>'codigo' ORDER BY version DESC LIMIT 1;
    v_txt := CASE
      WHEN v_r0.codigo IS NULL THEN 'REVISION_REGLA_INEXISTENTE'
      WHEN v_r0.estado <> 'CANDIDATA' THEN 'REVISION_SOLO_REGLA_CANDIDATA'
      WHEN v_r0.clave IS DISTINCT FROM p->>'clave' OR v_r0.familia IS DISTINCT FROM p->>'familia'
           OR v_r0.naturaleza IS DISTINCT FROM v_nat THEN 'REVISION_IDENTIDAD_DISTINTA'
      WHEN v_apps <> 1 THEN 'REVISION_APLICACION_NO_UNICA'
      WHEN EXISTS(SELECT 1 FROM nucleo_regla_versiones WHERE regla=p->>'codigo' AND estado='PUBLICADA') THEN 'REVISION_TIENE_VERSION_PUBLICADA'
      WHEN v_ultima.version IS NULL OR v_ultima.estado <> 'CANDIDATA' THEN 'REVISION_SIN_CANDIDATA_ACTUAL'
      WHEN jsonb_typeof(p->'version_anterior') IS DISTINCT FROM 'number'
           OR coalesce(p->>'version_anterior','') !~ '^[1-9][0-9]*$'
           OR (p->>'version_anterior')::numeric <> v_ultima.version THEN 'REVISION_VERSION_OBSOLETA'
      WHEN p->>'hash_anterior' IS DISTINCT FROM v_ultima.hash THEN 'REVISION_HASH_OBSOLETO'
      WHEN length(btrim(coalesce(p->>'motivo_revision',''))) < 10 THEN 'REVISION_SIN_MOTIVO'
      WHEN coalesce(p->'depende','[]'::jsonb) IS DISTINCT FROM coalesce(v_ultima.ficha->'depende','[]'::jsonb)
           THEN 'REVISION_DEPENDENCIAS_REQUIERE_OTRA_RUTA'
    END;
    ctl := ctl || jsonb_build_object('n',0,'control','Revisión de candidata','ok',v_txt IS NULL,'bloqueante',true,'detalle',coalesce(v_txt,''));
  ELSE
    ctl := ctl || jsonb_build_object('n',0,'control','Tipo de propuesta','ok',false,'bloqueante',true,'detalle','El tipo debe ser NUEVA, CAMBIO o REVISION.');
  END IF;

  -- 1 familia existe
  SELECT * INTO v_fam FROM nucleo_familias WHERE codigo = p->>'familia';
  v_ok := FOUND AND v_fam.estado <> 'RETIRADA';
  ctl := ctl || jsonb_build_object('n',1,'control','Familia existe','ok',v_ok,'bloqueante',true,
    'detalle', CASE WHEN v_ok THEN p->>'familia' ELSE 'La familia ' || coalesce(p->>'familia','(vacía)') || ' no existe o está retirada: elija una de plataforma.nucleo_familias.' END);

  -- 2 campos del contrato (global + extensión de la familia)
  SELECT string_agg(k.campo, ', ' ORDER BY k.campo) INTO v_falta FROM nucleo_contrato_campos k
   WHERE (k.familia IS NULL OR k.familia = p->>'familia')
     AND (NOT p ? k.campo OR jsonb_typeof(p->k.campo) = 'null' OR btrim(p->>k.campo) = '' OR p->k.campo IN ('[]'::jsonb, '{}'::jsonb));
  ctl := ctl || jsonb_build_object('n',2,'control','Campos obligatorios','ok',v_falta IS NULL,'bloqueante',true,
    'detalle', CASE WHEN v_falta IS NULL THEN '' ELSE 'Faltan o están vacíos: ' || v_falta END);

  v_txt := nucleo_condicion_problema_v1(p->'condicion');
  ctl := ctl || jsonb_build_object('n',2,'control','Condición bien formada','ok',v_txt IS NULL,'bloqueante',true,
    'detalle', CASE WHEN v_txt IS NULL THEN '' ELSE 'La condición no es válida (' || v_txt || '). Use hojas {"hecho"}, {"param":"SCOPE.CLAVE"}, {"lit"} y operadores y, o, no, =, !=, >, >=, <, <=; para cálculos +, -, *, /, max, min, suma (lista, campo) y redondeo (modo piso|techo|normal, decimales).' END);

  v_ok := jsonb_typeof(p->'origen') = 'object' AND p->'origen'->>'tipo' IN ('IG','CHAT','PERSONA','MIGRACION')
          AND length(btrim(COALESCE(p->'origen'->>'ref',''))) >= 3 AND length(btrim(COALESCE(p->'origen'->>'solicitante',''))) >= 3;
  ctl := ctl || jsonb_build_object('n',2,'control','Origen del cambio','ok',v_ok,'bloqueante',true,
    'detalle', CASE WHEN v_ok THEN '' ELSE 'El origen debe indicar tipo (IG, CHAT, PERSONA o MIGRACION), referencia y solicitante.' END);
  v_ok := upper(p->>'impacto') IN ('NINGUNO','REVISAR','IMPLEMENTAR') AND NOT (v_tipo = 'NUEVA' AND upper(p->>'impacto') = 'NINGUNO')
          AND (p->'plazo_dias' IS NULL OR (jsonb_typeof(p->'plazo_dias') = 'number' AND (p->>'plazo_dias')::numeric >= 0 AND (p->>'plazo_dias')::numeric = trunc((p->>'plazo_dias')::numeric)));
  ctl := ctl || jsonb_build_object('n',18,'control','Impacto declarado','ok',v_ok,'bloqueante',true,
    'detalle', CASE WHEN v_ok THEN '' ELSE 'Impacto NINGUNO, REVISAR o IMPLEMENTAR (una regla nueva no puede ser NINGUNO); plazo_dias entero no negativo.' END);

  -- 3 alcance existe
  SELECT nivel INTO v_nivel FROM nucleo_nodos WHERE codigo = v_alc;
  ctl := ctl || jsonb_build_object('n',3,'control','Alcance existe','ok',v_nivel IS NOT NULL,'bloqueante',true,
    'detalle', CASE WHEN v_nivel IS NOT NULL THEN v_alc ELSE 'El alcance ' || coalesce(v_alc,'(vacío)') || ' no es un nodo del árbol (plataforma.v_nucleo_nodos).' END);

  -- 4 datos dentro del vocabulario de la familia
  SELECT string_agg(DISTINCT x->>'hecho', ', ') INTO v_falta FROM nucleo_nodos_condicion_v1(p->'condicion') x
   WHERE x ? 'hecho' AND NOT EXISTS (SELECT 1 FROM nucleo_familia_vocabulario v WHERE v.familia = p->>'familia' AND v.hecho = x->>'hecho');
  ctl := ctl || jsonb_build_object('n',4,'control','Datos dentro del vocabulario','ok',v_falta IS NULL,'bloqueante',true,
    'detalle', CASE WHEN v_falta IS NULL THEN '' ELSE 'Datos fuera del vocabulario de la familia: ' || v_falta || '. Use un hecho de plataforma.v_nucleo_vocabulario o regístrelo primero.' END);

  -- 5 sin datos fijos (literales permitidos en NUCLEO.LITERALES_PERMITIDOS)
  v_lits := COALESCE(nucleo_param_valor_v1('NUCLEO.LITERALES_PERMITIDOS')::jsonb, '[]'::jsonb);
  SELECT string_agg(x->>'lit', ', ') INTO v_falta FROM nucleo_nodos_condicion_v1(p->'condicion') x
   WHERE x ? 'lit' AND jsonb_typeof(x->'lit') = 'number' AND NOT v_lits @> jsonb_build_array(x->'lit');
  ctl := ctl || jsonb_build_object('n',5,'control','Sin datos fijos','ok',v_falta IS NULL,'bloqueante',true,
    'detalle', CASE WHEN v_falta IS NULL THEN '' ELSE 'Valores fijos en la condición: ' || v_falta || '. Reemplácelos por {"param":"SCOPE.CLAVE"} de config_global.' END);
  SELECT string_agg(x->>'lit', ', ') INTO v_txt FROM nucleo_nodos_condicion_v1(p->'condicion') x
   WHERE x ? 'lit' AND jsonb_typeof(x->'lit') = 'string';
  IF v_txt IS NOT NULL THEN
    ctl := ctl || jsonb_build_object('n',5,'control','Textos fijos en la condición','ok',false,'bloqueante',false,
      'detalle','Verifique que sean valores de una lista del vocabulario: ' || v_txt);
  END IF;

  -- 6 parámetros existen
  SELECT string_agg(DISTINCT x->>'param', ', ') INTO v_falta FROM nucleo_nodos_condicion_v1(p->'condicion') x
   WHERE x ? 'param' AND nucleo_param_valor_v1(x->>'param') IS NULL;
  ctl := ctl || jsonb_build_object('n',6,'control','Parámetros existen','ok',v_falta IS NULL,'bloqueante',true,
    'detalle', CASE WHEN v_falta IS NULL THEN '' ELSE 'Parámetros inexistentes en config_global: ' || v_falta END);

  -- 13 unidades compatibles (hecho comparado con un parámetro registrado en nucleo_parametros)
  SELECT string_agg(format('%s (%s) vs %s (%s)', hi.codigo, hi.unidad, pa.scope || '.' || pa.config_key, hp.unidad), '; ') INTO v_falta
    FROM nucleo_nodos_condicion_v1(p->'condicion') x
    JOIN nucleo_hechos hi ON hi.codigo = COALESCE(x->'izq'->>'hecho', x->'der'->>'hecho')
    JOIN nucleo_parametros pa ON pa.scope || '.' || pa.config_key = COALESCE(x->'der'->>'param', x->'izq'->>'param')
    JOIN nucleo_hechos hp ON hp.codigo = pa.hecho
   WHERE x->>'op' IN ('>','>=','<','<=','=','!=') AND hi.unidad IS DISTINCT FROM hp.unidad;
  ctl := ctl || jsonb_build_object('n',13,'control','Unidades compatibles','ok',v_falta IS NULL,'bloqueante',true,
    'detalle', CASE WHEN v_falta IS NULL THEN '' ELSE 'Unidades distintas: ' || v_falta END);
  SELECT string_agg(DISTINCT x->>'param', ', ') INTO v_txt FROM nucleo_nodos_condicion_v1(p->'condicion') x
   WHERE x ? 'param' AND NOT EXISTS (SELECT 1 FROM nucleo_parametros pa WHERE pa.scope || '.' || pa.config_key = x->>'param');
  IF v_txt IS NOT NULL THEN
    ctl := ctl || jsonb_build_object('n',13,'control','Parámetro sin metadatos','ok',false,'bloqueante',false,
      'detalle','Registre en plataforma.nucleo_parametros el dato y la unidad de: ' || v_txt || ' (sin eso no se puede verificar la unidad).');
  END IF;

  -- 14 parámetro real (no de muestra)
  SELECT string_agg(DISTINCT x->>'param', ', ') INTO v_txt FROM nucleo_nodos_condicion_v1(p->'condicion') x
   WHERE x ? 'param' AND EXISTS (SELECT 1 FROM plataforma.config_global g WHERE g.scope || '.' || g.config_key = x->>'param' AND g.value_status <> 'REAL');
  ctl := ctl || jsonb_build_object('n',14,'control','Parámetros con valor real','ok',v_txt IS NULL,'bloqueante',false,
    'detalle', CASE WHEN v_txt IS NULL THEN '' ELSE 'Usan valor de muestra (no bloquea el desarrollo, sí la producción): ' || v_txt END);

  -- 7 pruebas mínimas de la familia
  v_n := CASE WHEN jsonb_typeof(p->'pruebas') = 'array' THEN jsonb_array_length(p->'pruebas') ELSE 0 END;
  v_ok := v_fam.codigo IS NOT NULL AND v_n >= v_fam.min_pruebas;
  ctl := ctl || jsonb_build_object('n',7,'control','Pruebas mínimas de la familia','ok',v_ok,'bloqueante',true,
    'detalle', format('%s de %s', v_n, coalesce(v_fam.min_pruebas::text,'?')));

  SELECT string_agg(DISTINCT t->>'casuistica', ', ') INTO v_falta
    FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p->'pruebas')='array' THEN p->'pruebas' ELSE '[]' END) t
   WHERE t ? 'casuistica' AND NOT EXISTS (SELECT 1 FROM nucleo_casuisticas k WHERE k.codigo = t->>'casuistica' AND k.estado = 'ACTIVA'
         AND k.naturaleza = v_nat AND (k.familia IS NULL OR k.familia = p->>'familia'));
  ctl := ctl || jsonb_build_object('n',7,'control','Casuísticas conocidas','ok',v_falta IS NULL,'bloqueante',true,
    'detalle', CASE WHEN v_falta IS NULL THEN '' ELSE 'Casuísticas que no existen para esta familia y naturaleza: ' || v_falta || ' (ver plataforma.nucleo_casuisticas).' END);

  -- 8 pruebas relativas al parámetro (ningún valor numérico fijo como entrada)
  SELECT count(*) INTO v_n FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p->'pruebas')='array' THEN p->'pruebas' ELSE '[]' END) t,
       jsonb_each(COALESCE(t->'entrada','{}'::jsonb)) kv
   WHERE jsonb_typeof(kv.value) = 'number' AND NOT v_lits @> jsonb_build_array(kv.value);
  ctl := ctl || jsonb_build_object('n',8,'control','Pruebas relativas al parámetro','ok',v_n = 0,'bloqueante',true,
    'detalle', CASE WHEN v_n = 0 THEN '' ELSE v_n || ' entradas con valor fijo: use {"param":"SCOPE.CLAVE","mas":n}.' END);

  -- 15 las pruebas se ejecutan y pasan
  v_falta := NULL;
  IF jsonb_typeof(p->'pruebas') = 'array' THEN
    FOR v_prueba IN SELECT value FROM jsonb_array_elements(p->'pruebas') LOOP
      BEGIN
        v_res := nucleo_eval_v1(p->'condicion', v_prueba->'entrada');
        IF v_res IS DISTINCT FROM v_prueba->'esperado' THEN
          v_falta := concat_ws('; ', v_falta, format('entrada %s dio %s y se esperaba %s', v_prueba->'entrada', v_res, v_prueba->'esperado'));
        END IF;
      EXCEPTION WHEN others THEN
        v_falta := concat_ws('; ', v_falta, 'error al evaluar: ' || SQLERRM);
      END;
    END LOOP;
  END IF;
  ctl := ctl || jsonb_build_object('n',15,'control','Pruebas se ejecutan y pasan','ok',v_falta IS NULL,'bloqueante',true,
    'detalle', coalesce(v_falta,''));

  -- 16 autoridad registrada y vigente
  v_ok := EXISTS (SELECT 1 FROM nucleo_autoridades WHERE codigo = p->>'autoridad' AND estado = 'VIGENTE');
  ctl := ctl || jsonb_build_object('n',16,'control','Autoridad vigente','ok',v_ok,'bloqueante',true,
    'detalle', CASE WHEN v_ok THEN p->>'autoridad' ELSE 'La autoridad ' || coalesce(p->>'autoridad','(vacía)') || ' no está en plataforma.nucleo_autoridades o no está vigente.' END);

  -- 17 dependencias existen (no vigentes: aviso, frenan la promoción)
  SELECT string_agg(d, ', ') INTO v_falta FROM jsonb_array_elements_text(COALESCE(p->'depende','[]'::jsonb)) d
   WHERE NOT EXISTS (SELECT 1 FROM nucleo_reglas r WHERE r.codigo = d);
  ctl := ctl || jsonb_build_object('n',17,'control','Dependencias existen','ok',v_falta IS NULL,'bloqueante',true,
    'detalle', CASE WHEN v_falta IS NULL THEN '' ELSE 'Dependencias inexistentes: ' || v_falta END);
  SELECT string_agg(d, ', ') INTO v_txt FROM jsonb_array_elements_text(COALESCE(p->'depende','[]'::jsonb)) d
   JOIN nucleo_reglas r ON r.codigo = d WHERE r.estado <> 'VIGENTE';
  IF v_txt IS NOT NULL THEN
    ctl := ctl || jsonb_build_object('n',17,'control','Depende de reglas no vigentes','ok',false,'bloqueante',false,
      'detalle','Entra como candidata, pero no podrá promoverse hasta que estén vigentes: ' || v_txt);
  END IF;

  -- 18 efecto coherente con la naturaleza
  v_efectos := COALESCE(nucleo_param_valor_v1(CASE v_nat WHEN 'DEFINICION' THEN 'NUCLEO.EFECTOS_DEFINICION' ELSE 'NUCLEO.EFECTOS_CONDUCTA' END)::jsonb, '[]');
  v_ok := v_nat IN ('CONDUCTA','DEFINICION') AND v_efectos @> jsonb_build_array(upper(p->>'efecto'));
  ctl := ctl || jsonb_build_object('n',18,'control','Efecto coherente con la naturaleza','ok',v_ok,'bloqueante',true,
    'detalle', CASE WHEN v_ok THEN '' ELSE format('Una regla de %s no puede tener el efecto %s; válidos: %s', coalesce(v_nat,'?'), coalesce(p->>'efecto','?'), v_efectos) END);

  -- 19 clase coherente con el alcance
  WITH RECURSIVE anc(c, nv) AS (
    SELECT codigo, nivel FROM nucleo_nodos WHERE codigo = v_alc
    UNION ALL SELECT n.padre, (SELECT nivel FROM nucleo_nodos WHERE codigo = n.padre)
      FROM nucleo_nodos n JOIN anc ON n.codigo = anc.c WHERE n.padre IS NOT NULL)
  SELECT max(c) FILTER (WHERE nv = 'AMBITO') INTO v_ambito FROM anc;
  v_ok := CASE v_clase
    WHEN 'BACKEND' THEN v_nivel = 'GLOBAL' OR COALESCE(nucleo_param_valor_v1('NUCLEO.AMBITOS_BACKEND')::jsonb, '[]') @> jsonb_build_array(v_ambito)
    WHEN 'PANTALLA' THEN COALESCE(nucleo_param_valor_v1('NUCLEO.AMBITOS_PANTALLA')::jsonb, '[]') @> jsonb_build_array(v_ambito)
    WHEN 'TRANSVERSAL' THEN v_nivel IN ('GLOBAL','AMBITO')
    ELSE false END;
  ctl := ctl || jsonb_build_object('n',19,'control','Clase coherente con el alcance','ok',v_ok,'bloqueante',true,
    'detalle', CASE WHEN v_ok THEN '' ELSE format('Clase %s no corresponde al alcance %s (nivel %s, ámbito %s).', coalesce(v_clase,'?'), coalesce(v_alc,'?'), coalesce(v_nivel,'?'), coalesce(v_ambito,'-')) END);

  -- 9 sin conflicto con una regla FIJA superior de la misma clave
  IF v_nivel IS NOT NULL THEN
    SELECT string_agg(e.regla || ' en ' || e.nodo_origen, ', ') INTO v_falta
      FROM nucleo_reglas_efectivas_v1(v_alc) e WHERE e.clave = p->>'clave' AND e.modo = 'FIJA' AND e.distancia > 0;
  END IF;
  ctl := ctl || jsonb_build_object('n',9,'control','Sin conflicto con reglas fijas superiores','ok',v_falta IS NULL,'bloqueante',true,
    'detalle', CASE WHEN v_falta IS NULL THEN '' ELSE 'Existe una regla FIJA superior con la misma clave: ' || v_falta END);

  -- 10 clasificación contra lo existente
  SELECT CASE WHEN a.nodo = v_alc AND v.condicion = p->'condicion' THEN 'DUPLICADO_DE ' || r.codigo
              WHEN a.nodo = v_alc THEN 'NUEVA_VERSION_DE ' || r.codigo
              ELSE 'ESPECIALIZA ' || r.codigo END
    INTO v_clasif
    FROM nucleo_reglas r
    JOIN nucleo_aplicaciones a ON a.regla = r.codigo
    JOIN LATERAL (SELECT condicion FROM nucleo_regla_versiones WHERE regla = r.codigo ORDER BY version DESC LIMIT 1) v ON true
   WHERE r.clave = p->>'clave' AND r.familia = p->>'familia' AND r.estado NOT IN ('RETIRADA') AND r.codigo IS DISTINCT FROM CASE WHEN v_tipo IN ('CAMBIO','REVISION') THEN p->>'codigo' END
     AND (a.nodo = v_alc OR a.nodo IN (
       WITH RECURSIVE up(c) AS (SELECT padre FROM nucleo_nodos WHERE codigo = v_alc
         UNION ALL SELECT n.padre FROM nucleo_nodos n JOIN up ON n.codigo = up.c WHERE n.padre IS NOT NULL)
       SELECT c FROM up WHERE c IS NOT NULL))
   ORDER BY (a.nodo = v_alc) DESC LIMIT 1;
  v_clasif := COALESCE(v_clasif, 'NUEVA');
  ctl := ctl || jsonb_build_object('n',10,'control','Clasificación contra lo existente',
    'ok', v_clasif NOT LIKE 'DUPLICADO%' AND v_clasif NOT LIKE 'NUEVA_VERSION%','bloqueante',true,
    'detalle', CASE WHEN v_clasif LIKE 'DUPLICADO%' THEN v_clasif || ': ya existe igual en el mismo alcance.'
                    WHEN v_clasif LIKE 'NUEVA_VERSION%' THEN v_clasif || ': es un cambio de una regla existente; use la ruta de versión de esa regla.'
                    ELSE v_clasif END);

  IF v_tipo IN ('CAMBIO','REVISION') THEN
    SELECT * INTO v_ultima FROM nucleo_regla_versiones WHERE regla = p->>'codigo' AND estado <> 'DESCARTADA' ORDER BY version DESC LIMIT 1;
    IF v_ultima.version IS NOT NULL
       AND ROW(v_ultima.titulo, v_ultima.descripcion, v_ultima.condicion, v_ultima.efecto, v_ultima.autoridad, v_ultima.impacto)
           IS NOT DISTINCT FROM ROW(p->>'titulo', p->>'descripcion', p->'condicion', upper(p->>'efecto'), p->>'autoridad', upper(p->>'impacto'))
       AND (SELECT COALESCE(jsonb_agg(jsonb_build_object('c',casuistica,'e',entrada,'x',esperado) ORDER BY n), '[]') FROM nucleo_regla_pruebas
             WHERE regla = v_ultima.regla AND version = v_ultima.version)
           IS NOT DISTINCT FROM (SELECT COALESCE(jsonb_agg(jsonb_build_object('c',t.v->>'casuistica','e',t.v->'entrada','x',t.v->'esperado') ORDER BY t.o), '[]')
             FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p->'pruebas')='array' THEN p->'pruebas' ELSE '[]' END) WITH ORDINALITY t(v, o))
        AND (v_tipo='CAMBIO' OR (v_nodo0 IS NOT DISTINCT FROM v_alc AND v_modo0 IS NOT DISTINCT FROM upper(p->>'modo')))
        AND (v_ultima.ficha->'aplicabilidad') IS NOT DISTINCT FROM (p->'aplicabilidad')
        AND (v_ultima.ficha->'codigo_resultado') IS NOT DISTINCT FROM (p->'codigo_resultado') THEN
      ctl := ctl || jsonb_build_object('n',10,'control','Cambio con contenido','ok',false,'bloqueante',true,
        'detalle','SIN_CAMBIOS: igual a la versión ' || v_ultima.version || '.');
    END IF;
  END IF;

  -- 11 inverso: evidencia vigente concentrada en un subárbol propio.
  -- No presume exclusividad, no cambia alcance y no bloquea la propuesta.
  v_bajar := NULL;
  IF v_nivel IS NOT NULL AND upper(p->>'modo') IN ('HEREDA','FIJA')
     AND nucleo_condicion_problema_v1(p->'condicion') IS NULL THEN
    WITH RECURSIVE
    coinciden AS (
      SELECT DISTINCT r.codigo AS regla, a.nodo, v.version, a.modo
        FROM nucleo_reglas r
        JOIN nucleo_aplicaciones a ON a.regla=r.codigo
        JOIN LATERAL (
          SELECT version, condicion, efecto
          FROM nucleo_regla_versiones
          WHERE regla=r.codigo AND estado='PUBLICADA'
            AND publicada_desde <= now()
            AND (vigente_hasta IS NULL OR vigente_hasta > now())
          ORDER BY version DESC LIMIT 1
        ) v ON true
       WHERE r.estado='VIGENTE' AND r.codigo IS DISTINCT FROM p->>'codigo'
         AND r.clave=p->>'clave' AND r.familia=p->>'familia' AND r.naturaleza=v_nat
         AND v.condicion=p->'condicion' AND v.efecto=upper(p->>'efecto')
    ),
    puntos AS (SELECT DISTINCT nodo FROM coinciden),
    arriba(origen,nodo,padre,distancia) AS (
      SELECT p.nodo,n.codigo,n.padre,0 FROM puntos p JOIN nucleo_nodos n ON n.codigo=p.nodo
      UNION ALL
      SELECT a.origen,n.codigo,n.padre,a.distancia+1
      FROM arriba a JOIN nucleo_nodos n ON n.codigo=a.padre
    ),
    abajo(nodo,ambito) AS (
      SELECT codigo,CASE WHEN nivel='AMBITO' THEN codigo ELSE v_ambito END
      FROM nucleo_nodos WHERE codigo=v_alc
      UNION ALL
      SELECT n.codigo,CASE WHEN n.nivel='AMBITO' THEN n.codigo ELSE a.ambito END
      FROM abajo a JOIN nucleo_nodos n ON n.padre=a.nodo
    ),
    comunes AS (
      SELECT a.nodo,max(a.distancia) AS distancia
      FROM arriba a
      GROUP BY a.nodo
      HAVING count(DISTINCT a.origen)=(SELECT count(*) FROM puntos)
    )
    SELECT c.nodo INTO v_bajar
      FROM comunes c JOIN abajo a ON a.nodo=c.nodo
      JOIN nucleo_nodos n ON n.codigo=c.nodo
     WHERE c.nodo<>v_alc
       AND CASE v_clase
         WHEN 'BACKEND' THEN COALESCE(nucleo_param_valor_v1('NUCLEO.AMBITOS_BACKEND')::jsonb,'[]') @> jsonb_build_array(a.ambito)
         WHEN 'PANTALLA' THEN COALESCE(nucleo_param_valor_v1('NUCLEO.AMBITOS_PANTALLA')::jsonb,'[]') @> jsonb_build_array(a.ambito)
         WHEN 'TRANSVERSAL' THEN n.nivel='AMBITO'
         ELSE false END
     ORDER BY c.distancia,c.nodo LIMIT 1;
    IF v_bajar IS NOT NULL THEN
      SELECT jsonb_agg(jsonb_build_object('regla',r.codigo,'nodo',a.nodo,'version',v.version,'modo',a.modo)
                        ORDER BY r.codigo,a.nodo) INTO v_evidencia_bajar
        FROM nucleo_reglas r JOIN nucleo_aplicaciones a ON a.regla=r.codigo
        JOIN LATERAL (
          SELECT version,condicion,efecto FROM nucleo_regla_versiones
          WHERE regla=r.codigo AND estado='PUBLICADA' AND publicada_desde<=now()
            AND (vigente_hasta IS NULL OR vigente_hasta>now())
          ORDER BY version DESC LIMIT 1
        ) v ON true
       WHERE r.estado='VIGENTE' AND r.codigo IS DISTINCT FROM p->>'codigo'
         AND r.clave=p->>'clave' AND r.familia=p->>'familia' AND r.naturaleza=v_nat
         AND v.condicion=p->'condicion' AND v.efecto=upper(p->>'efecto');
      ctl := ctl || jsonb_build_object('n',11,'control','Alcance correcto (inverso)','ok',false,'bloqueante',false,
        'accion','SUGERIR_BAJAR','alcance_sugerido',v_bajar,'evidencia',v_evidencia_bajar,
        'detalle',format('Revisar si el alcance %s puede bajar a %s: las aplicaciones vigentes equivalentes observadas se concentran en ese subárbol. No acredita exclusividad; confirme la intención y cobertura antes de cambiar.',v_alc,v_bajar));
    END IF;
  END IF;

  -- 11 alcance correcto: copias idénticas en otros nodos (aviso)
  SELECT string_agg(r.codigo || ' en ' || a.nodo, ', ') INTO v_txt
    FROM nucleo_reglas r JOIN nucleo_aplicaciones a ON a.regla = r.codigo
    JOIN LATERAL (SELECT condicion FROM nucleo_regla_versiones WHERE regla = r.codigo ORDER BY version DESC LIMIT 1) v ON true
   WHERE r.clave = p->>'clave' AND v.condicion = p->'condicion' AND a.nodo <> v_alc AND r.codigo <> p->>'codigo';
  IF v_txt IS NOT NULL AND v_bajar IS NULL THEN
    ctl := ctl || jsonb_build_object('n',11,'control','Alcance correcto','ok',false,'bloqueante',false,
      'detalle','Ya existe idéntica en otros nodos (' || v_txt || '): considere registrarla una vez en el nodo común y retirar las copias.');
  END IF;

  -- 12 hacia abajo: reglas de la misma clave en los descendientes (aviso)
  WITH RECURSIVE dn(c) AS (SELECT v_alc UNION ALL SELECT n.codigo FROM nucleo_nodos n JOIN dn ON n.padre = dn.c)
  SELECT string_agg(r.codigo || ' en ' || a.nodo, ', ') INTO v_txt
    FROM nucleo_reglas r JOIN nucleo_aplicaciones a ON a.regla = r.codigo
   WHERE r.clave = p->>'clave' AND a.nodo IN (SELECT c FROM dn) AND a.nodo <> v_alc AND r.codigo <> p->>'codigo';
  IF v_txt IS NOT NULL THEN
    ctl := ctl || jsonb_build_object('n',12,'control','Impacto hacia abajo','ok',false,'bloqueante',false,
      'detalle', CASE WHEN upper(p->>'modo') = 'FIJA' THEN 'Es FIJA y hay reglas de la misma clave abajo (deben resolverse antes de promover): '
                      ELSE 'Hay reglas de la misma clave abajo (quedan como especialización): ' END || v_txt);
  END IF;

  IF p ? 'aplicabilidad' THEN
    v_txt := plataforma.nucleo_aplicabilidad_metadata_problema_v1(p->'condicion',p->'aplicabilidad');
    IF v_txt IS NULL AND p->'aplicabilidad'->>'binding_state'='UNBOUND' AND EXISTS(
       SELECT 1 FROM plataforma.nucleo_regla_versiones v
       WHERE v.regla=p->>'codigo' AND v.estado='PUBLICADA' AND v.vigente_hasta IS NULL
         AND v.ficha ? 'aplicabilidad' AND v.ficha->'aplicabilidad'->>'binding_state' IS DISTINCT FROM 'UNBOUND')
    THEN v_txt:='BOUND_TO_UNBOUND_DOWNGRADE_FORBIDDEN';END IF;
    ctl := ctl || jsonb_build_object('n',2,'control','Metadatos de aplicabilidad','ok',v_txt IS NULL,'bloqueante',true,'detalle',coalesce(v_txt,''));
  END IF;

  -- R-P1b: no first-error exit; all opposing same-node rules are inspected.
  IF v_nat='CONDUCTA' AND upper(p->>'efecto') IN ('BLOQUEAR','ESPERAR','CORREGIR') THEN
    SELECT accion INTO v_action FROM plataforma.nucleo_errores
      WHERE codigo=p->>'codigo_resultado' AND length(btrim(accion))>=10
      AND jsonb_typeof(p->'codigo_resultado')='string';
    ctl := ctl || jsonb_build_object('n',20,'control','Código de resultado y acción','ok',v_action IS NOT NULL,
      'bloqueante',true,'codigo',CASE WHEN v_action IS NULL THEN 'NUCLEO_RESULTADO_CODIGO_INVALIDO' END,
      'accion',coalesce(v_action,(SELECT accion FROM plataforma.nucleo_errores WHERE codigo='NUCLEO_RESULTADO_CODIGO_INVALIDO')),
      'detalle',coalesce(p->>'codigo_resultado','Código de resultado ausente'));
  END IF;
  IF v_nat='CONDUCTA' AND upper(p->>'efecto') IN ('PERMITIR','BLOQUEAR','ESPERAR','CORREGIR') THEN
    FOR v_conf IN SELECT r.codigo,r.clave,v.version,v.condicion,v.efecto
      FROM plataforma.nucleo_reglas r JOIN plataforma.nucleo_aplicaciones a ON a.regla=r.codigo
      JOIN plataforma.nucleo_regla_versiones v ON v.regla=r.codigo
      WHERE a.nodo=v_alc AND r.estado='VIGENTE' AND r.naturaleza='CONDUCTA'
        AND v.estado='PUBLICADA' AND v.publicada_desde<=now()
        AND (v.vigente_hasta IS NULL OR v.vigente_hasta>now())
        AND r.codigo IS DISTINCT FROM p->>'codigo'
        AND plataforma.nucleo_efectos_opuestos_v1(upper(p->>'efecto'),v.efecto)
      ORDER BY r.codigo,v.version
    LOOP
      v_overlap:=plataforma.nucleo_condiciones_solapamiento_v1(p->'condicion',v_conf.condicion);
      IF v_overlap->>'status' IS DISTINCT FROM 'DISJOINT' THEN
        v_code:=CASE WHEN v_overlap->>'status'='OVERLAP' THEN 'NUCLEO_CONTRADICCION_REGLA'
                  ELSE 'NUCLEO_CONTRADICCION_INDETERMINADA' END;
        ctl:=ctl||jsonb_build_object('n',21,'control','Contradicciones en nodo','ok',false,'bloqueante',true,
          'codigo',v_code,'accion',(SELECT accion FROM plataforma.nucleo_errores WHERE codigo=v_code),
          'detalle',jsonb_build_object('regla',v_conf.codigo,'clave',v_conf.clave,'version',v_conf.version,
          'efecto',v_conf.efecto,'nodo',v_alc,'solapamiento',v_overlap));
      END IF;
    END LOOP;
  END IF;
  -- SQL-native projection of the common validation_report contract; the
  -- existing ctl stays authoritative and legacy response fields are preserved.
  ctl := (SELECT coalesce(jsonb_agg(CASE WHEN (x->>'ok')::boolean IS NOT TRUE AND (x->>'bloqueante')::boolean
      THEN x||jsonb_build_object('codigo',coalesce(x->>'codigo','NUCLEO_PROPUESTA_CONTROL_FALLIDO'),
      'accion',coalesce(x->>'accion',nullif(x->>'detalle',''),(SELECT accion FROM plataforma.nucleo_errores
        WHERE codigo='NUCLEO_PROPUESTA_CONTROL_FALLIDO'))) ELSE x END ORDER BY ord),'[]')
      FROM jsonb_array_elements(ctl) WITH ORDINALITY t(x,ord));
  v_report:=jsonb_build_object('schema_version','lf-validation-report/v1',
    'verdict',CASE WHEN EXISTS(SELECT 1 FROM jsonb_array_elements(ctl) x WHERE (x->>'ok')::boolean IS NOT TRUE AND (x->>'bloqueante')::boolean) THEN 'FAIL' ELSE 'PASS' END,
    'domains',(SELECT jsonb_object_agg(d,CASE WHEN failed THEN 'FAIL' ELSE 'PASS' END)
      FROM (SELECT x->>'control' d,bool_or((x->>'ok')::boolean IS NOT TRUE AND (x->>'bloqueante')::boolean) failed
        FROM jsonb_array_elements(ctl) x GROUP BY 1) q),
    'failures',(SELECT coalesce(jsonb_agg(jsonb_build_object('domain',x->>'control','code',x->>'codigo','action',x->>'accion','detail',x->'detalle') ORDER BY ord),'[]')
      FROM jsonb_array_elements(ctl) WITH ORDINALITY t(x,ord) WHERE (x->>'ok')::boolean IS NOT TRUE AND (x->>'bloqueante')::boolean),
    'failure_count',(SELECT count(*) FROM jsonb_array_elements(ctl) x WHERE (x->>'ok')::boolean IS NOT TRUE AND (x->>'bloqueante')::boolean),
    'domains_not_run','[]'::jsonb);

  SELECT count(*) INTO v_bloq FROM jsonb_array_elements(ctl) x WHERE (x->>'ok')::boolean IS NOT TRUE AND (x->>'bloqueante')::boolean;

  IF v_bloq = 0 AND p_aplicar THEN
    IF v_tipo = 'NUEVA' THEN
      INSERT INTO nucleo_reglas (codigo, clave, familia, naturaleza, estado)
      VALUES (p->>'codigo', p->>'clave', p->>'familia', v_nat, 'CANDIDATA');
      INSERT INTO nucleo_aplicaciones (regla, nodo, modo) VALUES (p->>'codigo', v_alc, upper(p->>'modo'));
    ELSIF v_tipo = 'REVISION' THEN
      -- Existing historical content and evidence remain immutable.
      PERFORM set_config('lf.nucleo_publicando',(p->>'codigo')||':'||v_ultima.version,true);
      UPDATE nucleo_regla_versiones SET estado='DESCARTADA'
       WHERE regla=p->>'codigo' AND version=v_ultima.version AND estado='CANDIDATA' AND hash=v_ultima.hash;
      IF NOT FOUND THEN RAISE EXCEPTION 'NUCLEO_REVISION_VERSION_CONFLICT'; END IF;
      PERFORM set_config('lf.nucleo_publicando','',true);
      IF v_nodo0 IS DISTINCT FROM v_alc OR v_modo0 IS DISTINCT FROM upper(p->>'modo') THEN
        UPDATE nucleo_aplicaciones SET nodo=v_alc,modo=upper(p->>'modo') WHERE regla=p->>'codigo' AND nodo=v_nodo0;
        IF NOT FOUND THEN RAISE EXCEPTION 'NUCLEO_REVISION_SCOPE_CONFLICT'; END IF;
      END IF;
    END IF;
    INSERT INTO nucleo_regla_versiones (regla, titulo, descripcion, condicion, efecto, autoridad, impacto, origen, ficha, plazo_dias)
    VALUES (p->>'codigo', p->>'titulo', p->>'descripcion', p->'condicion', upper(p->>'efecto'), p->>'autoridad',
            upper(p->>'impacto'), p->'origen', p - 'pruebas', (p->>'plazo_dias')::int)
    RETURNING version INTO v_ver;
    INSERT INTO nucleo_regla_pruebas (regla, version, n, casuistica, entrada, esperado)
    SELECT p->>'codigo', v_ver, t.ord::int, t.v->>'casuistica', t.v->'entrada', t.v->'esperado'
      FROM jsonb_array_elements(p->'pruebas') WITH ORDINALITY t(v, ord);
    INSERT INTO nucleo_relaciones (origen, destino, tipo)
    SELECT p->>'codigo', d, 'DEPENDE' FROM jsonb_array_elements_text(COALESCE(p->'depende','[]'::jsonb)) d
     WHERE NOT EXISTS (SELECT 1 FROM nucleo_relaciones x WHERE x.origen = p->>'codigo' AND x.destino = d AND x.tipo = 'DEPENDE');
  END IF;

  RETURN jsonb_build_object(
    'resultado', CASE WHEN v_bloq > 0 THEN 'RECHAZADA' WHEN p_aplicar THEN 'CANDIDATA' ELSE 'EVALUADA_SIN_ESCRIBIR' END,
    'tipo', v_tipo, 'version', v_ver, 'clasificacion', v_clasif, 'bloqueantes', v_bloq,
    'avisos', (SELECT count(*) FROM jsonb_array_elements(ctl) x WHERE (x->>'ok')::boolean IS NOT TRUE AND NOT (x->>'bloqueante')::boolean),
    'controles', ctl, 'validation_report', v_report);
END $function$

;
CREATE OR REPLACE FUNCTION plataforma.nucleo_hash_paquete_v1(p_regla text, p_version integer)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
WITH base AS (
 SELECT v.ficha,v.plazo_dias,encode(sha256(convert_to(v.hash||'|'||COALESCE((SELECT string_agg(t.n||':'||COALESCE(t.casuistica,'')||':'||t.entrada::text||':'||t.esperado::text,'|' ORDER BY t.n) FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=v.regla AND t.version=v.version),''),'UTF8')),'hex') legacy_digest
 FROM plataforma.nucleo_regla_versiones v WHERE v.regla=p_regla AND v.version=p_version)
SELECT CASE WHEN ficha ? 'aplicabilidad' THEN encode(sha256(convert_to(jsonb_build_object('hash_contract','NUCLEO_PACKAGE_APPLICABILITY_V1','domain','plataforma','legacy_digest',legacy_digest,'ficha',ficha,'plazo_dias',plazo_dias)::text,'UTF8')),'hex') WHEN ficha ? 'codigo_resultado' THEN encode(sha256(convert_to(jsonb_build_object('hash_contract','NUCLEO_PACKAGE_RESULT_CODE_V1','domain','plataforma','legacy_digest',legacy_digest,'codigo_resultado',ficha->'codigo_resultado')::text,'UTF8')),'hex') ELSE legacy_digest END FROM base
$function$

;
COMMIT;
