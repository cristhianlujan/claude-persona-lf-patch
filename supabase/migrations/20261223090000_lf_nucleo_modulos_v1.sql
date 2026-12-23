-- Arquitectura de módulos como datos: ficha versionada por módulo y contratos entre módulos.
-- La misma estructura en lf_ops y saly (espejo, como las reglas); cada negocio con su propio contenido.
-- Entra por la puerta gobernada de reglas que ya existe: dos operaciones nuevas, sin ruta ni permisos nuevos.
-- Diseño dictaminado por PERFIL-DATA-ARCHITECT-LF (EXEC-PROFILE-GATE2-61626811755120B999E4FD65).
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';

-- ===== saly =====
CREATE TABLE saly.nucleo_modulo_versiones(
 modulo text NOT NULL REFERENCES saly.nucleo_nodos(codigo),
 version integer NOT NULL CHECK (version > 0),
 estado text NOT NULL DEFAULT 'CANDIDATA' CHECK (estado IN ('CANDIDATA','PUBLICADA')),
 ficha jsonb NOT NULL CHECK (jsonb_typeof(ficha) = 'object'),
 hash text NOT NULL CHECK (hash ~ '^[0-9a-f]{64}$'),
 proponente text NOT NULL,
 perfil_aprobador text,
 perfil_ejecucion text,
 created_at timestamptz NOT NULL DEFAULT now(),
 publicada_desde timestamptz,
 vigente_hasta timestamptz,
 PRIMARY KEY (modulo, version),
 CHECK ((estado = 'PUBLICADA') = (publicada_desde IS NOT NULL AND perfil_aprobador IS NOT NULL AND perfil_ejecucion IS NOT NULL)),
 CHECK (vigente_hasta IS NULL OR estado = 'PUBLICADA'));
CREATE UNIQUE INDEX nucleo_modulo_una_vigente ON saly.nucleo_modulo_versiones(modulo) WHERE estado = 'PUBLICADA' AND vigente_hasta IS NULL;
COMMENT ON TABLE saly.nucleo_modulo_versiones IS 'Ficha funcional de cada módulo, por versión. Una fila es una versión: no se edita ni se borra.';
CREATE TABLE saly.nucleo_modulo_contratos(
 modulo text NOT NULL,
 version integer NOT NULL,
 codigo text NOT NULL CHECK (codigo ~ '^[A-Z][A-Z0-9_-]{1,79}$'),
 entrega text NOT NULL,
 recibe text NOT NULL,
 que text NOT NULL CHECK (btrim(que) <> ''),
 si_falla text NOT NULL CHECK (btrim(si_falla) <> ''),
 fuentes jsonb NOT NULL CHECK (jsonb_typeof(fuentes) = 'array'),
 PRIMARY KEY (modulo, version, codigo),
 FOREIGN KEY (modulo, version) REFERENCES saly.nucleo_modulo_versiones(modulo, version),
 CHECK (entrega <> recibe),
 CHECK (modulo IN (entrega, recibe)));
COMMENT ON TABLE saly.nucleo_modulo_contratos IS 'Lo que un módulo entrega a otro. Lo guarda quien entrega; si entrega alguien externo, quien recibe.';
ALTER TABLE saly.nucleo_modulo_versiones ENABLE ROW LEVEL SECURITY;
ALTER TABLE saly.nucleo_modulo_contratos ENABLE ROW LEVEL SECURITY;
CREATE POLICY deny_direct_client_access ON saly.nucleo_modulo_versiones FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);
CREATE POLICY deny_direct_client_access ON saly.nucleo_modulo_contratos FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);
REVOKE ALL ON saly.nucleo_modulo_versiones, saly.nucleo_modulo_contratos FROM PUBLIC, anon, authenticated;

CREATE FUNCTION saly.fn_nucleo_modulo_inmutable_v1() RETURNS trigger LANGUAGE plpgsql SET search_path TO 'pg_catalog' AS $function$
BEGIN
 IF TG_TABLE_NAME = 'nucleo_modulo_contratos' AND TG_OP = 'INSERT' THEN
  IF coalesce(current_setting('lf.nucleo_modulo_registrando', true), '') IS DISTINCT FROM NEW.modulo||':'||NEW.version THEN
   RAISE EXCEPTION 'NUCLEO_MODULO_INMUTABLE: un contrato nace con la versión de su módulo';
  END IF;
  RETURN NEW;
 END IF;
 IF TG_OP = 'UPDATE' AND TG_TABLE_NAME = 'nucleo_modulo_versiones' THEN
  IF to_jsonb(NEW) - ARRAY['estado','perfil_aprobador','perfil_ejecucion','publicada_desde','vigente_hasta']
     = to_jsonb(OLD) - ARRAY['estado','perfil_aprobador','perfil_ejecucion','publicada_desde','vigente_hasta']
   AND ((OLD.estado = 'CANDIDATA' AND NEW.estado = 'PUBLICADA' AND NEW.vigente_hasta IS NULL)
     OR (OLD.estado = 'PUBLICADA' AND OLD.vigente_hasta IS NULL AND NEW.vigente_hasta IS NOT NULL
         AND to_jsonb(NEW) - 'vigente_hasta' = to_jsonb(OLD) - 'vigente_hasta')) THEN
   RETURN NEW;
  END IF;
 END IF;
 RAISE EXCEPTION 'NUCLEO_MODULO_INMUTABLE: la versión guardada no se cambia; cree una versión nueva';
END $function$;
CREATE TRIGGER nucleo_modulo_versiones_inmutables BEFORE UPDATE OR DELETE ON saly.nucleo_modulo_versiones
 FOR EACH ROW EXECUTE FUNCTION saly.fn_nucleo_modulo_inmutable_v1();
CREATE TRIGGER nucleo_modulo_contratos_inmutables BEFORE INSERT OR UPDATE OR DELETE ON saly.nucleo_modulo_contratos
 FOR EACH ROW EXECUTE FUNCTION saly.fn_nucleo_modulo_inmutable_v1();

INSERT INTO saly.nucleo_errores(codigo,puerta,significado,accion) VALUES
('NUCLEO_MODULO_INVALIDO','PROPUESTA','La ficha del módulo o sus contratos tienen errores','Corregir cada fallo de validation_report y reenviar la ficha completa.'),
('NUCLEO_MODULO_APROBACION_INVALIDA','PROMOCION','La aprobación del módulo no está acreditada','Corregir cada fallo de validation_report y usar una ejecución terminada de un perfil autorizado con el dictamen de esta versión.'),
('NUCLEO_MODULO_INMUTABLE','PROPUESTA','Una versión guardada del módulo no se cambia','Proponer una versión nueva del módulo.');
INSERT INTO saly.config_global(scope,config_key,config_value,value_type,value_status,description) VALUES
('NUCLEO_MODULO','PERFILES_APROBADORES','{"negocio":"SALY","perfiles":["PERFIL-QUALITY-PACK","PERFIL-PROCESS-ARCHITECT-LF"]}','JSON','REAL','Perfiles que pueden aprobar la ficha de un módulo. Nunca aprueba el mismo perfil que la propuso.');

-- Guarda una versión CANDIDATA. Reúne todos los fallos antes de rechazar.
CREATE FUNCTION saly.nucleo_modulo_proponer_v1(p_modulo text, p_datos jsonb) RETURNS jsonb
 LANGUAGE plpgsql SET search_path TO 'pg_catalog', 'saly' AS $function$
DECLARE
 f jsonb := '[]'; fi jsonb := p_datos->'ficha'; cs jsonb := coalesce(p_datos->'contratos','[]'); fu jsonb; c jsonb; x text; v integer; h text;
 externos jsonb;
BEGIN
 PERFORM pg_advisory_xact_lock(hashtextextended('nucleo_modulo',0));
 INSERT INTO saly.nucleo_nodos(codigo,padre,nivel,nota)
  SELECT n.codigo,n.padre,n.nivel,n.nota FROM jsonb_to_recordset(coalesce(p_datos->'nodos','[]')) n(codigo text,padre text,nivel text,nota text)
   WHERE NOT EXISTS (SELECT 1 FROM saly.nucleo_nodos y WHERE y.codigo = n.codigo)
   ORDER BY array_position(ARRAY['AMBITO','MODULO'], n.nivel);
 IF NOT EXISTS (SELECT 1 FROM saly.nucleo_nodos n WHERE n.codigo = p_modulo AND n.nivel = 'MODULO') THEN
  f := f || jsonb_build_object('domain','modulo','code','MODULO_SIN_NODO','action','Declarar el nodo '||p_modulo||' con su padre en nodos.');
 END IF;

 FOREACH x IN ARRAY ARRAY['nombre','proposito'] LOOP
  IF jsonb_typeof(fi->x) IS DISTINCT FROM 'string' OR btrim(fi->>x) = '' THEN
   f := f || jsonb_build_object('domain','ficha','code','MODULO_CAMPO_VACIO','action','Completar '||x||'.');
  END IF;
 END LOOP;
 FOREACH x IN ARRAY ARRAY['resultado_medible','responsable_funcional'] LOOP
  IF jsonb_typeof(fi->x) IS DISTINCT FROM 'object' OR btrim(coalesce(fi->x->>'situacion','')) = '' THEN
   f := f || jsonb_build_object('domain','ficha','code','MODULO_CAMPO_VACIO','action','Completar '||x||' con su situacion, aunque sea PENDIENTE.');
  END IF;
 END LOOP;
 FOREACH x IN ARRAY ARRAY['actores','objeto_propio','hace','no_hace','vacios'] LOOP
  IF jsonb_typeof(fi->x) IS DISTINCT FROM 'array' OR (x <> 'vacios' AND fi->x = '[]'::jsonb) THEN
   f := f || jsonb_build_object('domain','ficha','code','MODULO_CAMPO_VACIO','action','Completar '||x||' como lista.');
  END IF;
 END LOOP;
 IF f <> '[]'::jsonb THEN
  RAISE EXCEPTION 'NUCLEO_MODULO_INVALIDO' USING DETAIL = jsonb_build_object('schema_version','lf-validation-report/v1','verdict','FAIL','failures',f,'failure_count',jsonb_array_length(f))::text;
 END IF;
 externos := coalesce(fi->'externos','{}');

 -- Las fuentes son las de la ficha y las de cada contrato. Aquí no se guarda su estado: se lee en vivo.
 SELECT coalesce(jsonb_agg(e),'[]') INTO fu FROM (
  SELECT e FROM jsonb_array_elements(CASE WHEN jsonb_typeof(fi->'fuentes')='array' THEN fi->'fuentes' ELSE '[null]' END) e
  UNION ALL SELECT e FROM jsonb_array_elements(cs) k CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(k->'fuentes')='array' THEN k->'fuentes' ELSE '[null]' END) e) s;
 SELECT f || coalesce(jsonb_agg(jsonb_build_object('domain','fuentes','code','MODULO_FUENTE_INVALIDA',
   'action','Indicar tipo (REGLA, DECISION, ENTREGABLE u OTRA) y ref: '||coalesce(e::text,'null')||'.')),'[]') INTO f
  FROM jsonb_array_elements(fu) e WHERE (e->>'tipo' IN ('REGLA','DECISION','ENTREGABLE','OTRA') AND btrim(coalesce(e->>'ref','')) <> '') IS NOT TRUE;
 SELECT f || coalesce(jsonb_agg(DISTINCT jsonb_build_object('domain','fuentes','code','MODULO_REGLA_INEXISTENTE','action','Citar una regla que exista: '||(e->>'ref')||'.')),'[]') INTO f
  FROM jsonb_array_elements(fu) e WHERE e->>'tipo' = 'REGLA' AND NOT EXISTS (SELECT 1 FROM saly.nucleo_reglas r WHERE r.codigo = e->>'ref');

 -- Un dato tiene un solo módulo dueño. Se compara con la última versión de cada otro módulo.
 SELECT f || coalesce(jsonb_agg(jsonb_build_object('domain','objeto_propio','code','MODULO_OBJETO_CON_OTRO_DUENO',
   'action','Quitar «'||o||'» de esta ficha o primero de la de '||m.modulo||'.')),'[]') INTO f
  FROM jsonb_array_elements_text(fi->'objeto_propio') o
  JOIN (SELECT DISTINCT ON (y.modulo) y.modulo, y.ficha FROM saly.nucleo_modulo_versiones y WHERE y.modulo <> p_modulo ORDER BY y.modulo, y.version DESC) m
    ON EXISTS (SELECT 1 FROM jsonb_array_elements_text(m.ficha->'objeto_propio') q WHERE lower(btrim(q)) = lower(btrim(o)));
 SELECT f || coalesce(jsonb_agg(jsonb_build_object('domain','agrupa','code','MODULO_AGRUPA_INVALIDO',
   'action','Agrupar solo nodos MODULO existentes y sin ficha propia: '||a||'.')),'[]') INTO f
  FROM jsonb_array_elements_text(CASE WHEN jsonb_typeof(fi->'agrupa')='array' THEN fi->'agrupa' ELSE '[]' END) a
  WHERE a = p_modulo OR NOT EXISTS (SELECT 1 FROM saly.nucleo_nodos n WHERE n.codigo = a AND n.nivel = 'MODULO')
   OR EXISTS (SELECT 1 FROM saly.nucleo_modulo_versiones y WHERE y.modulo = a);

 FOR c IN SELECT value FROM jsonb_array_elements(cs) LOOP
  IF coalesce(c->>'codigo','') !~ '^[A-Z][A-Z0-9_-]{1,79}$' OR btrim(coalesce(c->>'que','')) = '' OR btrim(coalesce(c->>'si_falla','')) = ''
     OR coalesce(c->>'entrega','') = coalesce(c->>'recibe','') OR (p_modulo IN (c->>'entrega', c->>'recibe')) IS NOT TRUE THEN
   f := f || jsonb_build_object('domain','contratos','code','MODULO_CONTRATO_INVALIDO','action','Completar codigo, entrega, recibe, que y si_falla; este módulo debe ser una de las dos partes: '||coalesce(c->>'codigo','sin código')||'.');
   CONTINUE;
  END IF;
  FOREACH x IN ARRAY ARRAY[c->>'entrega', c->>'recibe'] LOOP
   IF NOT externos ? x AND NOT EXISTS (SELECT 1 FROM saly.nucleo_nodos n WHERE n.codigo = x AND n.nivel = 'MODULO') THEN
    f := f || jsonb_build_object('domain','contratos','code','MODULO_CONTRAPARTE_INEXISTENTE','action','Declarar '||x||' como nodo o como externo: contrato '||(c->>'codigo')||'.');
   END IF;
  END LOOP;
  IF c->>'entrega' <> p_modulo AND NOT externos ? (c->>'entrega') THEN
   f := f || jsonb_build_object('domain','contratos','code','MODULO_CONTRATO_LO_GUARDA_QUIEN_ENTREGA','action','Registrar '||(c->>'codigo')||' en la ficha de '||(c->>'entrega')||'.');
  END IF;
  IF EXISTS (SELECT 1 FROM saly.nucleo_modulo_contratos k WHERE k.codigo = c->>'codigo' AND k.modulo <> p_modulo
     AND k.version = (SELECT max(y.version) FROM saly.nucleo_modulo_versiones y WHERE y.modulo = k.modulo)) THEN
   f := f || jsonb_build_object('domain','contratos','code','MODULO_CONTRATO_REPETIDO','action','Usar otro código: '||(c->>'codigo')||' ya es de otro módulo.');
  END IF;
 END LOOP;
 SELECT f || coalesce(jsonb_agg(jsonb_build_object('domain','contratos','code','MODULO_CONTRATO_REPETIDO','action','Dejar un solo contrato '||k||'.')),'[]') INTO f
  FROM (SELECT e->>'codigo' AS k FROM jsonb_array_elements(cs) e GROUP BY 1 HAVING count(*) > 1) d;
 IF f <> '[]'::jsonb THEN
  RAISE EXCEPTION 'NUCLEO_MODULO_INVALIDO' USING DETAIL = jsonb_build_object('schema_version','lf-validation-report/v1','verdict','FAIL','failures',f,'failure_count',jsonb_array_length(f))::text;
 END IF;

 h := encode(sha256(convert_to(jsonb_build_object('modulo',p_modulo,'ficha',fi,'contratos',cs)::text,'UTF8')),'hex');
 SELECT coalesce(max(y.version),0) + 1 INTO v FROM saly.nucleo_modulo_versiones y WHERE y.modulo = p_modulo;
 INSERT INTO saly.nucleo_modulo_versiones(modulo,version,ficha,hash,proponente) VALUES (p_modulo,v,fi,h,p_datos->>'proponente');
 PERFORM set_config('lf.nucleo_modulo_registrando', p_modulo||':'||v, true);
 INSERT INTO saly.nucleo_modulo_contratos(modulo,version,codigo,entrega,recibe,que,si_falla,fuentes)
  SELECT p_modulo,v,k.codigo,k.entrega,k.recibe,k.que,k.si_falla,k.fuentes
   FROM jsonb_to_recordset(cs) k(codigo text,entrega text,recibe text,que text,si_falla text,fuentes jsonb);
 PERFORM set_config('lf.nucleo_modulo_registrando', '', true);
 RETURN jsonb_build_object('resultado','CANDIDATA','version',v,'hash',h,'validation_report',
  jsonb_build_object('schema_version','lf-validation-report/v1','verdict','PASS','failures','[]'::jsonb,'failure_count',0));
END $function$;

-- Publica la última versión si un perfil autorizado, distinto del que la propuso, aprobó esa versión y huella.
CREATE FUNCTION saly.nucleo_modulo_aprobar_v1(p_modulo text, p_version integer, p_perfil text, p_ejecucion text) RETURNS jsonb
 LANGUAGE plpgsql SET search_path TO 'pg_catalog', 'saly' AS $function$
DECLARE
 f jsonb := '[]'; m record; e record; cfg jsonb := saly.nucleo_param_valor_v1('NUCLEO_MODULO.PERFILES_APROBADORES')::jsonb; s jsonb; r text;
BEGIN
 PERFORM pg_advisory_xact_lock(hashtextextended('nucleo_modulo',0));
 SELECT y.* INTO STRICT m FROM saly.nucleo_modulo_versiones y WHERE y.modulo = p_modulo AND y.version = p_version;
 IF m.estado <> 'CANDIDATA' THEN
  f := f || jsonb_build_object('domain','version','code','MODULO_YA_PUBLICADO','action','Proponer una versión nueva; esta ya está publicada.');
 END IF;
 IF m.proponente = p_perfil THEN
  f := f || jsonb_build_object('domain','perfil','code','PERFIL_ES_PROPONENTE','action','Pedir la aprobación a un perfil distinto del que propuso la ficha.');
 ELSIF (cfg->'perfiles' ? p_perfil) IS NOT TRUE THEN
  f := f || jsonb_build_object('domain','perfil','code','PERFIL_NO_AUTORIZADO','action','La ficha de un módulo la aprueba: '||coalesce(cfg->>'perfiles','ninguno configurado')||'.');
 END IF;
 SELECT x.operation_code, x.target_code, x.status, x.manifest->>'business' AS negocio INTO e
   FROM public.lf_operation_execution x WHERE x.execution_id = p_ejecucion;
 IF NOT FOUND THEN
  f := f || jsonb_build_object('domain','ejecucion','code','PERFIL_EJECUCION_INEXISTENTE','action','Indicar la ejecución real del perfil.');
 ELSE
  IF e.operation_code IS DISTINCT FROM 'EJECUCION_PERFIL_LF' OR e.target_code IS DISTINCT FROM p_perfil THEN
   f := f || jsonb_build_object('domain','ejecucion','code','PERFIL_EJECUCION_AJENA','action','Usar una ejecución del mismo perfil que aprueba.');
  END IF;
  IF e.negocio IS DISTINCT FROM cfg->>'negocio' THEN
   f := f || jsonb_build_object('domain','ejecucion','code','PERFIL_EJECUCION_OTRO_NEGOCIO','action','Usar una ejecución del perfil hecha para este negocio.');
  END IF;
  IF e.status IS DISTINCT FROM 'COMPLETED' OR (SELECT count(DISTINCT z.step_id) FROM public.lf_operation_execution_steps z
      WHERE z.execution_id = p_ejecucion AND z.step_id IN ('execute_profile','semantic_judge') AND z.status = 'STEP_PASS_WITH_EVIDENCE') <> 2 THEN
   f := f || jsonb_build_object('domain','ejecucion','code','PERFIL_EJECUCION_INCOMPLETA','action','Terminar la ejecución del perfil, incluido su juicio.');
  END IF;
  SELECT z.evidence_payload->'profile_output' INTO s FROM public.lf_operation_execution_steps z WHERE z.execution_id = p_ejecucion AND z.step_id = 'execute_profile';
  s := CASE WHEN jsonb_typeof(s->'risks') = 'array' THEN s->'risks' WHEN jsonb_typeof(s->'remaining_risks') = 'array' THEN s->'remaining_risks' ELSE '[]' END;
  r := 'nucleo://'||lower(cfg->>'negocio')||'/modulo/'||p_modulo||'@'||p_version||'?paquete='||m.hash||'&dictamen=';
  IF NOT s ? (r||'APROBAR') OR s ? (r||'DEVOLVER') THEN
   f := f || jsonb_build_object('domain','dictamen','code','PERFIL_SIN_DICTAMEN','action','La salida del perfil debe aprobar este módulo, versión y huella exactos, sin devolverlo: '||r||'APROBAR');
  END IF;
 END IF;
 SELECT f || coalesce(jsonb_agg(jsonb_build_object('domain','objeto_propio','code','MODULO_OBJETO_CON_OTRO_DUENO','action','Publicar antes la versión de '||y.modulo||' que ya no tiene «'||o||'».')),'[]') INTO f
  FROM jsonb_array_elements_text(m.ficha->'objeto_propio') o JOIN saly.nucleo_modulo_versiones y
   ON y.modulo <> p_modulo AND y.estado = 'PUBLICADA' AND y.vigente_hasta IS NULL
   AND EXISTS (SELECT 1 FROM jsonb_array_elements_text(y.ficha->'objeto_propio') q WHERE lower(btrim(q)) = lower(btrim(o)));
 IF f <> '[]'::jsonb THEN
  RAISE EXCEPTION 'NUCLEO_MODULO_APROBACION_INVALIDA' USING DETAIL = jsonb_build_object('schema_version','lf-validation-report/v1','verdict','FAIL','failures',f,'failure_count',jsonb_array_length(f))::text;
 END IF;
 UPDATE saly.nucleo_modulo_versiones SET vigente_hasta = now() WHERE modulo = p_modulo AND estado = 'PUBLICADA' AND vigente_hasta IS NULL;
 UPDATE saly.nucleo_modulo_versiones SET estado = 'PUBLICADA', publicada_desde = now(), perfil_aprobador = p_perfil, perfil_ejecucion = p_ejecucion
  WHERE modulo = p_modulo AND version = p_version;
 RETURN jsonb_build_object('resultado','PUBLICADA','version',p_version,'hash',m.hash);
END $function$;
REVOKE ALL ON FUNCTION saly.fn_nucleo_modulo_inmutable_v1(), saly.nucleo_modulo_proponer_v1(text,jsonb), saly.nucleo_modulo_aprobar_v1(text,integer,text,text) FROM PUBLIC, anon, authenticated;

-- Lectura para personas y perfiles: una fila por módulo del negocio, tenga ficha o no.
CREATE VIEW saly.nucleo_modulo_mapa_v1 AS
WITH rige AS (
 SELECT DISTINCT ON (y.modulo) y.* FROM saly.nucleo_modulo_versiones y WHERE y.vigente_hasta IS NULL
  ORDER BY y.modulo, (y.estado = 'PUBLICADA') DESC, y.version DESC
), contratos AS (
 SELECT k.*, r.estado FROM saly.nucleo_modulo_contratos k JOIN rige r ON r.modulo = k.modulo AND r.version = k.version
), fuentes AS (
 SELECT d.modulo, jsonb_agg(d.e || jsonb_build_object('estado', CASE WHEN d.e->>'tipo' = 'REGLA' THEN
    coalesce((SELECT q.estado FROM saly.nucleo_reglas q WHERE q.codigo = d.e->>'ref'), 'NO_EXISTE') END) ORDER BY d.e->>'tipo', d.e->>'ref') AS lista
  FROM (SELECT r.modulo, e FROM rige r CROSS JOIN LATERAL jsonb_array_elements(r.ficha->'fuentes') e
        UNION SELECT k.modulo, e FROM contratos k CROSS JOIN LATERAL jsonb_array_elements(k.fuentes) e) d GROUP BY d.modulo
)
SELECT n.codigo AS modulo, n.padre AS ambito, coalesce(r.ficha->>'nombre', n.nota) AS nombre,
 CASE WHEN r.modulo IS NOT NULL THEN r.estado WHEN g.modulo IS NOT NULL THEN 'AGRUPADO' ELSE 'SIN_FICHA' END AS estado,
 g.modulo AS agrupado_en, r.version, r.hash, r.ficha,
 (SELECT jsonb_agg(jsonb_build_object('codigo',k.codigo,'entrega',k.entrega,'que',k.que,'si_falla',k.si_falla) ORDER BY k.codigo) FROM contratos k WHERE k.recibe = n.codigo) AS recibe,
 (SELECT jsonb_agg(jsonb_build_object('codigo',k.codigo,'recibe',k.recibe,'que',k.que,'si_falla',k.si_falla) ORDER BY k.codigo) FROM contratos k WHERE k.entrega = n.codigo) AS entrega,
 u.lista AS fuentes, r.perfil_aprobador, r.perfil_ejecucion, r.publicada_desde
FROM saly.nucleo_nodos n
LEFT JOIN rige r ON r.modulo = n.codigo
LEFT JOIN fuentes u ON u.modulo = n.codigo
LEFT JOIN LATERAL (SELECT z.modulo FROM rige z WHERE z.ficha->'agrupa' ? n.codigo ORDER BY z.modulo LIMIT 1) g ON true
WHERE n.nivel = 'MODULO';
REVOKE ALL ON saly.nucleo_modulo_mapa_v1 FROM PUBLIC, anon, authenticated;
COMMENT ON VIEW saly.nucleo_modulo_mapa_v1 IS 'Arquitectura de módulos: ficha que rige, lo que recibe y entrega, y el estado actual de sus reglas. SIN_FICHA = pendiente de definir.';

-- ===== lf_ops =====
CREATE TABLE lf_ops.nucleo_modulo_versiones(
 modulo text NOT NULL REFERENCES lf_ops.nucleo_nodos(codigo),
 version integer NOT NULL CHECK (version > 0),
 estado text NOT NULL DEFAULT 'CANDIDATA' CHECK (estado IN ('CANDIDATA','PUBLICADA')),
 ficha jsonb NOT NULL CHECK (jsonb_typeof(ficha) = 'object'),
 hash text NOT NULL CHECK (hash ~ '^[0-9a-f]{64}$'),
 proponente text NOT NULL,
 perfil_aprobador text,
 perfil_ejecucion text,
 created_at timestamptz NOT NULL DEFAULT now(),
 publicada_desde timestamptz,
 vigente_hasta timestamptz,
 PRIMARY KEY (modulo, version),
 CHECK ((estado = 'PUBLICADA') = (publicada_desde IS NOT NULL AND perfil_aprobador IS NOT NULL AND perfil_ejecucion IS NOT NULL)),
 CHECK (vigente_hasta IS NULL OR estado = 'PUBLICADA'));
CREATE UNIQUE INDEX nucleo_modulo_una_vigente ON lf_ops.nucleo_modulo_versiones(modulo) WHERE estado = 'PUBLICADA' AND vigente_hasta IS NULL;
COMMENT ON TABLE lf_ops.nucleo_modulo_versiones IS 'Ficha funcional de cada módulo, por versión. Una fila es una versión: no se edita ni se borra.';
CREATE TABLE lf_ops.nucleo_modulo_contratos(
 modulo text NOT NULL,
 version integer NOT NULL,
 codigo text NOT NULL CHECK (codigo ~ '^[A-Z][A-Z0-9_-]{1,79}$'),
 entrega text NOT NULL,
 recibe text NOT NULL,
 que text NOT NULL CHECK (btrim(que) <> ''),
 si_falla text NOT NULL CHECK (btrim(si_falla) <> ''),
 fuentes jsonb NOT NULL CHECK (jsonb_typeof(fuentes) = 'array'),
 PRIMARY KEY (modulo, version, codigo),
 FOREIGN KEY (modulo, version) REFERENCES lf_ops.nucleo_modulo_versiones(modulo, version),
 CHECK (entrega <> recibe),
 CHECK (modulo IN (entrega, recibe)));
COMMENT ON TABLE lf_ops.nucleo_modulo_contratos IS 'Lo que un módulo entrega a otro. Lo guarda quien entrega; si entrega alguien externo, quien recibe.';
ALTER TABLE lf_ops.nucleo_modulo_versiones ENABLE ROW LEVEL SECURITY;
ALTER TABLE lf_ops.nucleo_modulo_contratos ENABLE ROW LEVEL SECURITY;
CREATE POLICY deny_direct_client_access ON lf_ops.nucleo_modulo_versiones FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);
CREATE POLICY deny_direct_client_access ON lf_ops.nucleo_modulo_contratos FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);
REVOKE ALL ON lf_ops.nucleo_modulo_versiones, lf_ops.nucleo_modulo_contratos FROM PUBLIC, anon, authenticated;

CREATE FUNCTION lf_ops.fn_nucleo_modulo_inmutable_v1() RETURNS trigger LANGUAGE plpgsql SET search_path TO 'pg_catalog' AS $function$
BEGIN
 IF TG_TABLE_NAME = 'nucleo_modulo_contratos' AND TG_OP = 'INSERT' THEN
  IF coalesce(current_setting('lf.nucleo_modulo_registrando', true), '') IS DISTINCT FROM NEW.modulo||':'||NEW.version THEN
   RAISE EXCEPTION 'NUCLEO_MODULO_INMUTABLE: un contrato nace con la versión de su módulo';
  END IF;
  RETURN NEW;
 END IF;
 IF TG_OP = 'UPDATE' AND TG_TABLE_NAME = 'nucleo_modulo_versiones' THEN
  IF to_jsonb(NEW) - ARRAY['estado','perfil_aprobador','perfil_ejecucion','publicada_desde','vigente_hasta']
     = to_jsonb(OLD) - ARRAY['estado','perfil_aprobador','perfil_ejecucion','publicada_desde','vigente_hasta']
   AND ((OLD.estado = 'CANDIDATA' AND NEW.estado = 'PUBLICADA' AND NEW.vigente_hasta IS NULL)
     OR (OLD.estado = 'PUBLICADA' AND OLD.vigente_hasta IS NULL AND NEW.vigente_hasta IS NOT NULL
         AND to_jsonb(NEW) - 'vigente_hasta' = to_jsonb(OLD) - 'vigente_hasta')) THEN
   RETURN NEW;
  END IF;
 END IF;
 RAISE EXCEPTION 'NUCLEO_MODULO_INMUTABLE: la versión guardada no se cambia; cree una versión nueva';
END $function$;
CREATE TRIGGER nucleo_modulo_versiones_inmutables BEFORE UPDATE OR DELETE ON lf_ops.nucleo_modulo_versiones
 FOR EACH ROW EXECUTE FUNCTION lf_ops.fn_nucleo_modulo_inmutable_v1();
CREATE TRIGGER nucleo_modulo_contratos_inmutables BEFORE INSERT OR UPDATE OR DELETE ON lf_ops.nucleo_modulo_contratos
 FOR EACH ROW EXECUTE FUNCTION lf_ops.fn_nucleo_modulo_inmutable_v1();

INSERT INTO lf_ops.nucleo_errores(codigo,puerta,significado,accion) VALUES
('NUCLEO_MODULO_INVALIDO','PROPUESTA','La ficha del módulo o sus contratos tienen errores','Corregir cada fallo de validation_report y reenviar la ficha completa.'),
('NUCLEO_MODULO_APROBACION_INVALIDA','PROMOCION','La aprobación del módulo no está acreditada','Corregir cada fallo de validation_report y usar una ejecución terminada de un perfil autorizado con el dictamen de esta versión.'),
('NUCLEO_MODULO_INMUTABLE','PROPUESTA','Una versión guardada del módulo no se cambia','Proponer una versión nueva del módulo.');
INSERT INTO public.lf_global_config(scope,config_key,config_value,value_type,value_status,description) VALUES
('NUCLEO_MODULO','PERFILES_APROBADORES','{"negocio":"LF","perfiles":["PERFIL-QUALITY-PACK","PERFIL-PROCESS-ARCHITECT-LF"]}','JSON','REAL','Perfiles que pueden aprobar la ficha de un módulo. Nunca aprueba el mismo perfil que la propuso.');

-- Guarda una versión CANDIDATA. Reúne todos los fallos antes de rechazar.
CREATE FUNCTION lf_ops.nucleo_modulo_proponer_v1(p_modulo text, p_datos jsonb) RETURNS jsonb
 LANGUAGE plpgsql SET search_path TO 'pg_catalog', 'lf_ops' AS $function$
DECLARE
 f jsonb := '[]'; fi jsonb := p_datos->'ficha'; cs jsonb := coalesce(p_datos->'contratos','[]'); fu jsonb; c jsonb; x text; v integer; h text;
 externos jsonb;
BEGIN
 PERFORM pg_advisory_xact_lock(hashtextextended('nucleo_modulo',0));
 INSERT INTO lf_ops.nucleo_nodos(codigo,padre,nivel,nota)
  SELECT n.codigo,n.padre,n.nivel,n.nota FROM jsonb_to_recordset(coalesce(p_datos->'nodos','[]')) n(codigo text,padre text,nivel text,nota text)
   WHERE NOT EXISTS (SELECT 1 FROM lf_ops.nucleo_nodos y WHERE y.codigo = n.codigo)
   ORDER BY array_position(ARRAY['AMBITO','MODULO'], n.nivel);
 IF NOT EXISTS (SELECT 1 FROM lf_ops.nucleo_nodos n WHERE n.codigo = p_modulo AND n.nivel = 'MODULO') THEN
  f := f || jsonb_build_object('domain','modulo','code','MODULO_SIN_NODO','action','Declarar el nodo '||p_modulo||' con su padre en nodos.');
 END IF;

 FOREACH x IN ARRAY ARRAY['nombre','proposito'] LOOP
  IF jsonb_typeof(fi->x) IS DISTINCT FROM 'string' OR btrim(fi->>x) = '' THEN
   f := f || jsonb_build_object('domain','ficha','code','MODULO_CAMPO_VACIO','action','Completar '||x||'.');
  END IF;
 END LOOP;
 FOREACH x IN ARRAY ARRAY['resultado_medible','responsable_funcional'] LOOP
  IF jsonb_typeof(fi->x) IS DISTINCT FROM 'object' OR btrim(coalesce(fi->x->>'situacion','')) = '' THEN
   f := f || jsonb_build_object('domain','ficha','code','MODULO_CAMPO_VACIO','action','Completar '||x||' con su situacion, aunque sea PENDIENTE.');
  END IF;
 END LOOP;
 FOREACH x IN ARRAY ARRAY['actores','objeto_propio','hace','no_hace','vacios'] LOOP
  IF jsonb_typeof(fi->x) IS DISTINCT FROM 'array' OR (x <> 'vacios' AND fi->x = '[]'::jsonb) THEN
   f := f || jsonb_build_object('domain','ficha','code','MODULO_CAMPO_VACIO','action','Completar '||x||' como lista.');
  END IF;
 END LOOP;
 IF f <> '[]'::jsonb THEN
  RAISE EXCEPTION 'NUCLEO_MODULO_INVALIDO' USING DETAIL = jsonb_build_object('schema_version','lf-validation-report/v1','verdict','FAIL','failures',f,'failure_count',jsonb_array_length(f))::text;
 END IF;
 externos := coalesce(fi->'externos','{}');

 -- Las fuentes son las de la ficha y las de cada contrato. Aquí no se guarda su estado: se lee en vivo.
 SELECT coalesce(jsonb_agg(e),'[]') INTO fu FROM (
  SELECT e FROM jsonb_array_elements(CASE WHEN jsonb_typeof(fi->'fuentes')='array' THEN fi->'fuentes' ELSE '[null]' END) e
  UNION ALL SELECT e FROM jsonb_array_elements(cs) k CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(k->'fuentes')='array' THEN k->'fuentes' ELSE '[null]' END) e) s;
 SELECT f || coalesce(jsonb_agg(jsonb_build_object('domain','fuentes','code','MODULO_FUENTE_INVALIDA',
   'action','Indicar tipo (REGLA, DECISION, ENTREGABLE u OTRA) y ref: '||coalesce(e::text,'null')||'.')),'[]') INTO f
  FROM jsonb_array_elements(fu) e WHERE (e->>'tipo' IN ('REGLA','DECISION','ENTREGABLE','OTRA') AND btrim(coalesce(e->>'ref','')) <> '') IS NOT TRUE;
 SELECT f || coalesce(jsonb_agg(DISTINCT jsonb_build_object('domain','fuentes','code','MODULO_REGLA_INEXISTENTE','action','Citar una regla que exista: '||(e->>'ref')||'.')),'[]') INTO f
  FROM jsonb_array_elements(fu) e WHERE e->>'tipo' = 'REGLA' AND NOT EXISTS (SELECT 1 FROM lf_ops.nucleo_reglas r WHERE r.codigo = e->>'ref');

 -- Un dato tiene un solo módulo dueño. Se compara con la última versión de cada otro módulo.
 SELECT f || coalesce(jsonb_agg(jsonb_build_object('domain','objeto_propio','code','MODULO_OBJETO_CON_OTRO_DUENO',
   'action','Quitar «'||o||'» de esta ficha o primero de la de '||m.modulo||'.')),'[]') INTO f
  FROM jsonb_array_elements_text(fi->'objeto_propio') o
  JOIN (SELECT DISTINCT ON (y.modulo) y.modulo, y.ficha FROM lf_ops.nucleo_modulo_versiones y WHERE y.modulo <> p_modulo ORDER BY y.modulo, y.version DESC) m
    ON EXISTS (SELECT 1 FROM jsonb_array_elements_text(m.ficha->'objeto_propio') q WHERE lower(btrim(q)) = lower(btrim(o)));
 SELECT f || coalesce(jsonb_agg(jsonb_build_object('domain','agrupa','code','MODULO_AGRUPA_INVALIDO',
   'action','Agrupar solo nodos MODULO existentes y sin ficha propia: '||a||'.')),'[]') INTO f
  FROM jsonb_array_elements_text(CASE WHEN jsonb_typeof(fi->'agrupa')='array' THEN fi->'agrupa' ELSE '[]' END) a
  WHERE a = p_modulo OR NOT EXISTS (SELECT 1 FROM lf_ops.nucleo_nodos n WHERE n.codigo = a AND n.nivel = 'MODULO')
   OR EXISTS (SELECT 1 FROM lf_ops.nucleo_modulo_versiones y WHERE y.modulo = a);

 FOR c IN SELECT value FROM jsonb_array_elements(cs) LOOP
  IF coalesce(c->>'codigo','') !~ '^[A-Z][A-Z0-9_-]{1,79}$' OR btrim(coalesce(c->>'que','')) = '' OR btrim(coalesce(c->>'si_falla','')) = ''
     OR coalesce(c->>'entrega','') = coalesce(c->>'recibe','') OR (p_modulo IN (c->>'entrega', c->>'recibe')) IS NOT TRUE THEN
   f := f || jsonb_build_object('domain','contratos','code','MODULO_CONTRATO_INVALIDO','action','Completar codigo, entrega, recibe, que y si_falla; este módulo debe ser una de las dos partes: '||coalesce(c->>'codigo','sin código')||'.');
   CONTINUE;
  END IF;
  FOREACH x IN ARRAY ARRAY[c->>'entrega', c->>'recibe'] LOOP
   IF NOT externos ? x AND NOT EXISTS (SELECT 1 FROM lf_ops.nucleo_nodos n WHERE n.codigo = x AND n.nivel = 'MODULO') THEN
    f := f || jsonb_build_object('domain','contratos','code','MODULO_CONTRAPARTE_INEXISTENTE','action','Declarar '||x||' como nodo o como externo: contrato '||(c->>'codigo')||'.');
   END IF;
  END LOOP;
  IF c->>'entrega' <> p_modulo AND NOT externos ? (c->>'entrega') THEN
   f := f || jsonb_build_object('domain','contratos','code','MODULO_CONTRATO_LO_GUARDA_QUIEN_ENTREGA','action','Registrar '||(c->>'codigo')||' en la ficha de '||(c->>'entrega')||'.');
  END IF;
  IF EXISTS (SELECT 1 FROM lf_ops.nucleo_modulo_contratos k WHERE k.codigo = c->>'codigo' AND k.modulo <> p_modulo
     AND k.version = (SELECT max(y.version) FROM lf_ops.nucleo_modulo_versiones y WHERE y.modulo = k.modulo)) THEN
   f := f || jsonb_build_object('domain','contratos','code','MODULO_CONTRATO_REPETIDO','action','Usar otro código: '||(c->>'codigo')||' ya es de otro módulo.');
  END IF;
 END LOOP;
 SELECT f || coalesce(jsonb_agg(jsonb_build_object('domain','contratos','code','MODULO_CONTRATO_REPETIDO','action','Dejar un solo contrato '||k||'.')),'[]') INTO f
  FROM (SELECT e->>'codigo' AS k FROM jsonb_array_elements(cs) e GROUP BY 1 HAVING count(*) > 1) d;
 IF f <> '[]'::jsonb THEN
  RAISE EXCEPTION 'NUCLEO_MODULO_INVALIDO' USING DETAIL = jsonb_build_object('schema_version','lf-validation-report/v1','verdict','FAIL','failures',f,'failure_count',jsonb_array_length(f))::text;
 END IF;

 h := encode(sha256(convert_to(jsonb_build_object('modulo',p_modulo,'ficha',fi,'contratos',cs)::text,'UTF8')),'hex');
 SELECT coalesce(max(y.version),0) + 1 INTO v FROM lf_ops.nucleo_modulo_versiones y WHERE y.modulo = p_modulo;
 INSERT INTO lf_ops.nucleo_modulo_versiones(modulo,version,ficha,hash,proponente) VALUES (p_modulo,v,fi,h,p_datos->>'proponente');
 PERFORM set_config('lf.nucleo_modulo_registrando', p_modulo||':'||v, true);
 INSERT INTO lf_ops.nucleo_modulo_contratos(modulo,version,codigo,entrega,recibe,que,si_falla,fuentes)
  SELECT p_modulo,v,k.codigo,k.entrega,k.recibe,k.que,k.si_falla,k.fuentes
   FROM jsonb_to_recordset(cs) k(codigo text,entrega text,recibe text,que text,si_falla text,fuentes jsonb);
 PERFORM set_config('lf.nucleo_modulo_registrando', '', true);
 RETURN jsonb_build_object('resultado','CANDIDATA','version',v,'hash',h,'validation_report',
  jsonb_build_object('schema_version','lf-validation-report/v1','verdict','PASS','failures','[]'::jsonb,'failure_count',0));
END $function$;

-- Publica la última versión si un perfil autorizado, distinto del que la propuso, aprobó esa versión y huella.
CREATE FUNCTION lf_ops.nucleo_modulo_aprobar_v1(p_modulo text, p_version integer, p_perfil text, p_ejecucion text) RETURNS jsonb
 LANGUAGE plpgsql SET search_path TO 'pg_catalog', 'lf_ops' AS $function$
DECLARE
 f jsonb := '[]'; m record; e record; cfg jsonb := lf_ops.nucleo_param_valor_v1('NUCLEO_MODULO.PERFILES_APROBADORES')::jsonb; s jsonb; r text;
BEGIN
 PERFORM pg_advisory_xact_lock(hashtextextended('nucleo_modulo',0));
 SELECT y.* INTO STRICT m FROM lf_ops.nucleo_modulo_versiones y WHERE y.modulo = p_modulo AND y.version = p_version;
 IF m.estado <> 'CANDIDATA' THEN
  f := f || jsonb_build_object('domain','version','code','MODULO_YA_PUBLICADO','action','Proponer una versión nueva; esta ya está publicada.');
 END IF;
 IF m.proponente = p_perfil THEN
  f := f || jsonb_build_object('domain','perfil','code','PERFIL_ES_PROPONENTE','action','Pedir la aprobación a un perfil distinto del que propuso la ficha.');
 ELSIF (cfg->'perfiles' ? p_perfil) IS NOT TRUE THEN
  f := f || jsonb_build_object('domain','perfil','code','PERFIL_NO_AUTORIZADO','action','La ficha de un módulo la aprueba: '||coalesce(cfg->>'perfiles','ninguno configurado')||'.');
 END IF;
 SELECT x.operation_code, x.target_code, x.status, x.manifest->>'business' AS negocio INTO e
   FROM public.lf_operation_execution x WHERE x.execution_id = p_ejecucion;
 IF NOT FOUND THEN
  f := f || jsonb_build_object('domain','ejecucion','code','PERFIL_EJECUCION_INEXISTENTE','action','Indicar la ejecución real del perfil.');
 ELSE
  IF e.operation_code IS DISTINCT FROM 'EJECUCION_PERFIL_LF' OR e.target_code IS DISTINCT FROM p_perfil THEN
   f := f || jsonb_build_object('domain','ejecucion','code','PERFIL_EJECUCION_AJENA','action','Usar una ejecución del mismo perfil que aprueba.');
  END IF;
  IF e.negocio IS DISTINCT FROM cfg->>'negocio' THEN
   f := f || jsonb_build_object('domain','ejecucion','code','PERFIL_EJECUCION_OTRO_NEGOCIO','action','Usar una ejecución del perfil hecha para este negocio.');
  END IF;
  IF e.status IS DISTINCT FROM 'COMPLETED' OR (SELECT count(DISTINCT z.step_id) FROM public.lf_operation_execution_steps z
      WHERE z.execution_id = p_ejecucion AND z.step_id IN ('execute_profile','semantic_judge') AND z.status = 'STEP_PASS_WITH_EVIDENCE') <> 2 THEN
   f := f || jsonb_build_object('domain','ejecucion','code','PERFIL_EJECUCION_INCOMPLETA','action','Terminar la ejecución del perfil, incluido su juicio.');
  END IF;
  SELECT z.evidence_payload->'profile_output' INTO s FROM public.lf_operation_execution_steps z WHERE z.execution_id = p_ejecucion AND z.step_id = 'execute_profile';
  s := CASE WHEN jsonb_typeof(s->'risks') = 'array' THEN s->'risks' WHEN jsonb_typeof(s->'remaining_risks') = 'array' THEN s->'remaining_risks' ELSE '[]' END;
  r := 'nucleo://'||lower(cfg->>'negocio')||'/modulo/'||p_modulo||'@'||p_version||'?paquete='||m.hash||'&dictamen=';
  IF NOT s ? (r||'APROBAR') OR s ? (r||'DEVOLVER') THEN
   f := f || jsonb_build_object('domain','dictamen','code','PERFIL_SIN_DICTAMEN','action','La salida del perfil debe aprobar este módulo, versión y huella exactos, sin devolverlo: '||r||'APROBAR');
  END IF;
 END IF;
 SELECT f || coalesce(jsonb_agg(jsonb_build_object('domain','objeto_propio','code','MODULO_OBJETO_CON_OTRO_DUENO','action','Publicar antes la versión de '||y.modulo||' que ya no tiene «'||o||'».')),'[]') INTO f
  FROM jsonb_array_elements_text(m.ficha->'objeto_propio') o JOIN lf_ops.nucleo_modulo_versiones y
   ON y.modulo <> p_modulo AND y.estado = 'PUBLICADA' AND y.vigente_hasta IS NULL
   AND EXISTS (SELECT 1 FROM jsonb_array_elements_text(y.ficha->'objeto_propio') q WHERE lower(btrim(q)) = lower(btrim(o)));
 IF f <> '[]'::jsonb THEN
  RAISE EXCEPTION 'NUCLEO_MODULO_APROBACION_INVALIDA' USING DETAIL = jsonb_build_object('schema_version','lf-validation-report/v1','verdict','FAIL','failures',f,'failure_count',jsonb_array_length(f))::text;
 END IF;
 UPDATE lf_ops.nucleo_modulo_versiones SET vigente_hasta = now() WHERE modulo = p_modulo AND estado = 'PUBLICADA' AND vigente_hasta IS NULL;
 UPDATE lf_ops.nucleo_modulo_versiones SET estado = 'PUBLICADA', publicada_desde = now(), perfil_aprobador = p_perfil, perfil_ejecucion = p_ejecucion
  WHERE modulo = p_modulo AND version = p_version;
 RETURN jsonb_build_object('resultado','PUBLICADA','version',p_version,'hash',m.hash);
END $function$;
REVOKE ALL ON FUNCTION lf_ops.fn_nucleo_modulo_inmutable_v1(), lf_ops.nucleo_modulo_proponer_v1(text,jsonb), lf_ops.nucleo_modulo_aprobar_v1(text,integer,text,text) FROM PUBLIC, anon, authenticated;

-- Lectura para personas y perfiles: una fila por módulo del negocio, tenga ficha o no.
CREATE VIEW lf_ops.nucleo_modulo_mapa_v1 AS
WITH rige AS (
 SELECT DISTINCT ON (y.modulo) y.* FROM lf_ops.nucleo_modulo_versiones y WHERE y.vigente_hasta IS NULL
  ORDER BY y.modulo, (y.estado = 'PUBLICADA') DESC, y.version DESC
), contratos AS (
 SELECT k.*, r.estado FROM lf_ops.nucleo_modulo_contratos k JOIN rige r ON r.modulo = k.modulo AND r.version = k.version
), fuentes AS (
 SELECT d.modulo, jsonb_agg(d.e || jsonb_build_object('estado', CASE WHEN d.e->>'tipo' = 'REGLA' THEN
    coalesce((SELECT q.estado FROM lf_ops.nucleo_reglas q WHERE q.codigo = d.e->>'ref'), 'NO_EXISTE') END) ORDER BY d.e->>'tipo', d.e->>'ref') AS lista
  FROM (SELECT r.modulo, e FROM rige r CROSS JOIN LATERAL jsonb_array_elements(r.ficha->'fuentes') e
        UNION SELECT k.modulo, e FROM contratos k CROSS JOIN LATERAL jsonb_array_elements(k.fuentes) e) d GROUP BY d.modulo
)
SELECT n.codigo AS modulo, n.padre AS ambito, coalesce(r.ficha->>'nombre', n.nota) AS nombre,
 CASE WHEN r.modulo IS NOT NULL THEN r.estado WHEN g.modulo IS NOT NULL THEN 'AGRUPADO' ELSE 'SIN_FICHA' END AS estado,
 g.modulo AS agrupado_en, r.version, r.hash, r.ficha,
 (SELECT jsonb_agg(jsonb_build_object('codigo',k.codigo,'entrega',k.entrega,'que',k.que,'si_falla',k.si_falla) ORDER BY k.codigo) FROM contratos k WHERE k.recibe = n.codigo) AS recibe,
 (SELECT jsonb_agg(jsonb_build_object('codigo',k.codigo,'recibe',k.recibe,'que',k.que,'si_falla',k.si_falla) ORDER BY k.codigo) FROM contratos k WHERE k.entrega = n.codigo) AS entrega,
 u.lista AS fuentes, r.perfil_aprobador, r.perfil_ejecucion, r.publicada_desde
FROM lf_ops.nucleo_nodos n
LEFT JOIN rige r ON r.modulo = n.codigo
LEFT JOIN fuentes u ON u.modulo = n.codigo
LEFT JOIN LATERAL (SELECT z.modulo FROM rige z WHERE z.ficha->'agrupa' ? n.codigo ORDER BY z.modulo LIMIT 1) g ON true
WHERE n.nivel = 'MODULO';
REVOKE ALL ON lf_ops.nucleo_modulo_mapa_v1 FROM PUBLIC, anon, authenticated;
COMMENT ON VIEW lf_ops.nucleo_modulo_mapa_v1 IS 'Arquitectura de módulos: ficha que rige, lo que recibe y entrega, y el estado actual de sus reglas. SIN_FICHA = pendiente de definir.';

-- La puerta gobernada se amplía sobre su cuerpo publicado exacto; si cambió, no se aplica nada.
DO $patch$
DECLARE def text; patched text; r text[]; huella text;
BEGIN
 SELECT pg_get_functiondef(p.oid), encode(sha256(convert_to(p.prosrc,'UTF8')),'hex') INTO STRICT def, huella
  FROM pg_proc p WHERE p.oid='public.lf_nucleo_rule_governed_v1(jsonb,text,text,text)'::regprocedure;
 IF huella IS DISTINCT FROM '322d2ecff30c322afa33e0fc3253e04fc9c2c948f104ee9c686a88cb463826ab' THEN
  RAISE EXCEPTION 'NUCLEO_PREDECESSOR_DRIFT: lf_nucleo_rule_governed_v1' USING HINT='Comparar con la función publicada y conservar sus cambios.';
 END IF;
 patched := def;
 FOREACH r SLICE 1 IN ARRAY ARRAY[
  [$o$   IF op0 IS NULL OR op0 NOT IN ('proponer','promover','deprecar','juzgar') THEN$o$,
   $n$   IF op0 IN ('modulo_proponer','modulo_aprobar') AND negocio0='plataforma' THEN
    f:=f||jsonb_build_object('domain','negocio','code','NUCLEO_BUSINESS_INVALID','action','Los módulos se registran en lf_ops o saly.');
   END IF;
   IF op0 IS NULL OR op0 NOT IN ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar') THEN$n$],
  [$o$'Usar proponer, juzgar, promover o deprecar.'$o$,
   $n$'Usar proponer, juzgar, promover, deprecar, modulo_proponer o modulo_aprobar.'$n$],
  [$o$   IF v IS DISTINCT FROM expected0 OR package0$o$,
   $n$   IF op0 IN ('modulo_proponer','modulo_aprobar') THEN
    v:=0; hash0:=NULL;
    CASE negocio0
    WHEN 'lf_ops' THEN SELECT m.version,m.hash INTO v,hash0 FROM lf_ops.nucleo_modulo_versiones m WHERE m.modulo=code0 ORDER BY m.version DESC LIMIT 1;
    WHEN 'saly' THEN SELECT m.version,m.hash INTO v,hash0 FROM saly.nucleo_modulo_versiones m WHERE m.modulo=code0 ORDER BY m.version DESC LIMIT 1;
    END CASE;
    v:=coalesce(v,0); package0:=hash0;
   END IF;
   IF v IS DISTINCT FROM expected0 OR package0$n$],
  [$o$   IF op0='proponer' THEN
    IF upper($o$,
   $n$   IF op0 IN ('modulo_proponer','modulo_aprobar') THEN
    BEGIN
     result0:=CASE negocio0||'.'||op0
     WHEN 'lf_ops.modulo_proponer' THEN lf_ops.nucleo_modulo_proponer_v1(code0,data0)
     WHEN 'lf_ops.modulo_aprobar' THEN lf_ops.nucleo_modulo_aprobar_v1(code0,v,data0->>'perfil',data0->>'ejecucion')
     WHEN 'saly.modulo_proponer' THEN saly.nucleo_modulo_proponer_v1(code0,data0)
     WHEN 'saly.modulo_aprobar' THEN saly.nucleo_modulo_aprobar_v1(code0,v,data0->>'perfil',data0->>'ejecucion') END;
    EXCEPTION WHEN raise_exception THEN
     GET STACKED DIAGNOSTICS action0 = PG_EXCEPTION_DETAIL;
     IF action0 LIKE '{%' THEN result0:=jsonb_build_object('validation_report',action0::jsonb); END IF;
     RAISE;
    END;
    hash0:=result0->>'hash'; package0:=hash0;
   ELSIF op0='proponer' THEN
    IF upper($n$],
  [$o$THEN v:=(result0->>'version')::integer; END IF;
   IF v>0 THEN$o$,
   $n$THEN v:=(result0->>'version')::integer; END IF;
   IF v>0 AND op0 NOT IN ('modulo_proponer','modulo_aprobar') THEN$n$],
  [$o$  IF op0 IS NULL OR op0 NOT IN ('proponer','promover','deprecar','juzgar')
     OR code0$o$,
   $n$  IF op0 IS NULL OR op0 NOT IN ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar')
     OR code0$n$]
 ] LOOP
  IF array_length(string_to_array(patched,r[1]),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'NUCLEO_MODULO_ANCLA: %', left(r[1],80); END IF;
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
 IF huella IS DISTINCT FROM 'de6fa76fa3ecf934db2853560ce477badf5421dc25f187d74bb9b22ef9ec42a0' THEN
  RAISE EXCEPTION 'NUCLEO_PREDECESSOR_DRIFT: fn_lf_typed_evidence_payload_valid_v3' USING HINT='Comparar con la función publicada y conservar sus cambios.';
 END IF;
 patched := def;
 FOREACH r SLICE 1 IN ARRAY ARRAY[
  [$o$        and p_payload->>'op' in ('proponer','promover','deprecar','juzgar')
        and jsonb_typeof(p_payload->'regla')='string'$o$,
   $n$        and p_payload->>'op' in ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar')
        and jsonb_typeof(p_payload->'regla')='string'$n$],
  [$o$          when 'proponer' then p_payload#>>'{payload,codigo}'=p_payload->>'regla'
$o$,
   $n$          when 'proponer' then p_payload#>>'{payload,codigo}'=p_payload->>'regla'
          when 'modulo_proponer' then ((p_payload->'payload') - array['proponente','nodos','ficha','contratos'])='{}'::jsonb
            and coalesce(p_payload#>>'{payload,proponente}','') ~ '^PERFIL-[A-Z0-9-]{1,79}$'
            and jsonb_typeof(p_payload#>'{payload,ficha}')='object'
            and jsonb_typeof(coalesce(p_payload#>'{payload,ficha,externos}','{}'))='object'
            and jsonb_typeof(coalesce(p_payload#>'{payload,contratos}','[]'))='array'
            and not exists(select 1 from jsonb_array_elements(coalesce(p_payload#>'{payload,contratos}','[]')) c(v)
              where jsonb_typeof(c.v) is distinct from 'object' or (c.v - array['codigo','entrega','recibe','que','si_falla','fuentes'])<>'{}'::jsonb)
            and jsonb_typeof(coalesce(p_payload#>'{payload,nodos}','[]'))='array'
            and not exists(select 1 from jsonb_array_elements(coalesce(p_payload#>'{payload,nodos}','[]')) n(v)
              where jsonb_typeof(n.v) is distinct from 'object' or (n.v - array['codigo','padre','nivel','nota'])<>'{}'::jsonb
              or coalesce(n.v->>'codigo','') !~ '^[A-Z][A-Z0-9_]{1,79}$' or coalesce(n.v->>'padre','') !~ '^[A-Z][A-Z0-9_]{1,79}$'
              or coalesce(n.v->>'nivel','') not in ('AMBITO','MODULO') or btrim(coalesce(n.v->>'nota',''))='')
          when 'modulo_aprobar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['perfil','ejecucion'])='{}'::jsonb
            and coalesce(p_payload#>>'{payload,perfil}','') ~ '^PERFIL-[A-Z0-9-]{1,79}$'
            and coalesce(p_payload#>>'{payload,ejecucion}','') ~ '^[A-Z][A-Z0-9_-]{4,159}$'
$n$],
  [$o$        and ((p_payload->>'op' in ('proponer','promover','deprecar','juzgar')$o$,
   $n$        and ((p_payload->>'op' in ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar')$n$]
 ] LOOP
  IF array_length(string_to_array(patched,r[1]),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'NUCLEO_MODULO_ANCLA: %', left(r[1],80); END IF;
  patched := replace(patched,r[1],r[2]);
 END LOOP;
 EXECUTE patched;
END $patch$;
RESET ROLE;
REVOKE CREATE ON SCHEMA private FROM lf_governance_owner_v3;
REVOKE lf_governance_owner_v3 FROM postgres GRANTED BY postgres;
COMMIT;
