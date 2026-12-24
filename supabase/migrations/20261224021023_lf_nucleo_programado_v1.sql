-- Registro de lo programado: qué versión de cada regla está en uso, dónde y desde cuándo, y qué falta programar.
-- Amplía nucleo_implementaciones (vacía en los tres negocios) y corrige la cola existente. No publica ni cambia reglas.
-- El historial solo crece; toda lectura toma el último hecho de cada lugar por índice, no recorre el historial.
BEGIN;
DO $programado$
DECLARE
  s text;
  acl record;
  filas bigint;
  huella text;
  ddl text := $tpl$
ALTER TABLE __S__.nucleo_implementaciones
  DROP CONSTRAINT nucleo_implementaciones_pkey,
  ADD COLUMN id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  ADD COLUMN evento text NOT NULL DEFAULT 'PROGRAMADA'
    CONSTRAINT nucleo_implementaciones_evento CHECK (evento IN ('PROGRAMADA','VUELTA_ATRAS','RETIRADA','NO_PROGRAMADA')),
  ADD COLUMN entorno text NOT NULL DEFAULT 'PRODUCCION'
    CONSTRAINT nucleo_implementaciones_entorno CHECK (entorno IN ('PRUEBAS','PRODUCCION')),
  ADD COLUMN revision text
    CONSTRAINT nucleo_implementaciones_revision CHECK (revision ~ '^([0-9a-f]{40}|[0-9a-f]{64})$'),
  ADD COLUMN ocurrido_en timestamptz NOT NULL DEFAULT now(),
  ADD CONSTRAINT nucleo_implementaciones_hecho UNIQUE (regla, nodo, entorno, evidencia_ref);
CREATE INDEX nucleo_implementaciones_ultimo ON __S__.nucleo_implementaciones
  (nodo, entorno, regla, ocurrido_en DESC, id DESC) INCLUDE (version, evento);
CREATE INDEX nucleo_aplicaciones_nodo ON __S__.nucleo_aplicaciones (nodo, regla) INCLUDE (modo);
COMMENT ON TABLE __S__.nucleo_implementaciones IS
  'Historial inmutable de lo programado. Una fila por hecho: versión de una regla en un lugar y entorno. Vale el último por ocurrido_en, id. Sin filas = sin comprobar.';
COMMENT ON COLUMN __S__.nucleo_implementaciones.version IS
  'PROGRAMADA y VUELTA_ATRAS: versión que queda en uso. RETIRADA: versión que se quitó. NO_PROGRAMADA: versión que se comprobó que no está.';
COMMENT ON COLUMN __S__.nucleo_implementaciones.evidencia_ref IS
  'Despliegue o comprobación que lo acredita. Uno por hecho: repetirlo no crea otra fila.';

CREATE FUNCTION __S__.nucleo_version_cambio_v1(p_regla text, p_desde integer, p_hasta integer)
RETURNS TABLE(campo text, antes jsonb, despues jsonb)
LANGUAGE sql STABLE SET search_path TO 'pg_catalog', '__S__' AS $f$
  WITH partes AS (
    SELECT v.version, c.campo, c.valor
      FROM nucleo_regla_versiones v
      CROSS JOIN LATERAL (VALUES
        ('titulo', to_jsonb(v.titulo)), ('descripcion', to_jsonb(v.descripcion)),
        ('condicion', v.condicion), ('efecto', to_jsonb(v.efecto)),
        ('pruebas', (SELECT jsonb_agg(jsonb_build_object('casuistica', t.casuistica, 'entrada', t.entrada, 'esperado', t.esperado) ORDER BY t.n)
                       FROM nucleo_regla_pruebas t WHERE t.regla = v.regla AND t.version = v.version))) c(campo, valor)
     WHERE v.regla = p_regla AND v.version IN (p_desde, p_hasta))
  SELECT h.campo, d.valor, h.valor
    FROM partes h LEFT JOIN partes d ON d.version = p_desde AND d.campo = h.campo
   WHERE h.version = p_hasta AND d.valor IS DISTINCT FROM h.valor
$f$;
COMMENT ON FUNCTION __S__.nucleo_version_cambio_v1(text, integer, integer) IS
  'Solo los campos distintos entre dos versiones. p_desde NULL devuelve la regla completa.';

CREATE FUNCTION __S__.nucleo_cola_trabajo_v2(
  p_nodo text DEFAULT NULL, p_regla text DEFAULT NULL, p_entorno text DEFAULT 'PRODUCCION',
  p_solo_pendientes boolean DEFAULT false, p_fecha timestamptz DEFAULT now(),
  p_limite integer DEFAULT NULL, p_desde_nodo text DEFAULT NULL, p_desde_regla text DEFAULT NULL)
RETURNS TABLE(nodo text, regla text, version_en_uso integer, version_vigente integer, situacion text, plazo text,
              exigible_desde timestamptz, evento text, revision text, evidencia_ref text, ocurrido_en timestamptz)
LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog', '__S__' AS $f$
#variable_conflict use_column
DECLARE lugar record; faltan integer := p_limite; n integer;
BEGIN
  FOR lugar IN
    SELECT x.codigo, NOT EXISTS (SELECT 1 FROM nucleo_nodos c WHERE c.padre = x.codigo) AS hoja
      FROM nucleo_nodos x
     WHERE (p_nodo IS NULL OR x.codigo = p_nodo) AND (p_desde_nodo IS NULL OR x.codigo >= p_desde_nodo)
     ORDER BY x.codigo
  LOOP
    EXIT WHEN faltan <= 0;
    RETURN QUERY
    WITH RECURSIVE vigentes AS (
      -- Un lugar con hijos solo responde por las reglas SOLO_AQUI; las demás se programan en sus hijos.
      SELECT e.regla, e.version FROM nucleo_reglas_efectivas_v1(lugar.codigo, p_fecha) e
       WHERE lugar.hoja OR e.modo = 'SOLO_AQUI'),
    anotadas(regla) AS (
      -- Salta de regla en regla por el índice, sin leer el historial de cada una.
      (SELECT i.regla FROM nucleo_implementaciones i
        WHERE i.nodo = lugar.codigo AND i.entorno = p_entorno ORDER BY i.regla LIMIT 1)
      UNION ALL
      SELECT (SELECT i.regla FROM nucleo_implementaciones i
               WHERE i.nodo = lugar.codigo AND i.entorno = p_entorno AND i.regla > a.regla ORDER BY i.regla LIMIT 1)
        FROM anotadas a WHERE a.regla IS NOT NULL),
    cruce AS (
      SELECT COALESCE(v.regla, a.regla) AS regla, v.version AS vigente
        FROM vigentes v FULL JOIN (SELECT x.regla FROM anotadas x WHERE x.regla IS NOT NULL) a ON a.regla = v.regla),
    estado AS (
      SELECT c.regla, c.vigente, u.*,
             CASE WHEN u.evento IN ('PROGRAMADA','VUELTA_ATRAS') THEN u.version END AS en_uso
        FROM cruce c
        LEFT JOIN LATERAL (
          SELECT i.version, i.evento, i.id AS hecho, i.ocurrido_en FROM nucleo_implementaciones i
           WHERE i.nodo = lugar.codigo AND i.entorno = p_entorno AND i.regla = c.regla AND i.ocurrido_en <= p_fecha
           ORDER BY i.ocurrido_en DESC, i.id DESC LIMIT 1) u ON true
       WHERE (p_regla IS NULL OR c.regla = p_regla)
         AND (p_desde_regla IS NULL OR lugar.codigo > p_desde_nodo OR c.regla > p_desde_regla)),
    resuelto AS (
      SELECT e.*, x.exigible,
             CASE WHEN e.vigente IS NULL THEN 'POR_RETIRAR'
                  WHEN e.evento IS NULL THEN 'SIN_COMPROBAR'
                  WHEN e.en_uso IS NULL THEN 'NO_PROGRAMADA'
                  WHEN x.exigible IS NULL THEN 'AL_DIA'
                  -- Volver a publicar el contenido que ya está en uso no pide programar nada.
                  WHEN NOT EXISTS (SELECT 1 FROM nucleo_version_cambio_v1(e.regla, e.en_uso, e.vigente)) THEN 'AL_DIA'
                  ELSE 'DESACTUALIZADA' END AS situacion
        FROM estado e
        LEFT JOIN LATERAL (
          SELECT min(w.exigible_desde) AS exigible FROM nucleo_regla_versiones w
           WHERE w.regla = e.regla AND w.estado = 'PUBLICADA' AND w.impacto <> 'NINGUNO'
             AND w.version > COALESCE(e.en_uso, 0) AND w.version <= e.vigente) x ON true
       WHERE e.vigente IS NOT NULL OR e.en_uso IS NOT NULL)
    SELECT lugar.codigo, r.regla, r.en_uso, r.vigente, r.situacion,
           CASE WHEN r.situacion IN ('AL_DIA','POR_RETIRAR') THEN NULL
                WHEN r.exigible <= p_fecha THEN 'DESFASADO' ELSE 'EN_PLAZO' END,
           CASE WHEN r.situacion NOT IN ('AL_DIA','POR_RETIRAR') THEN r.exigible END,
           r.evento, d.revision, d.evidencia_ref, r.ocurrido_en
      FROM resuelto r LEFT JOIN nucleo_implementaciones d ON d.id = r.hecho
     WHERE NOT p_solo_pendientes OR r.situacion <> 'AL_DIA'
     ORDER BY r.regla LIMIT faltan;
    GET DIAGNOSTICS n = ROW_COUNT;
    faltan := faltan - n;
  END LOOP;
END $f$;
COMMENT ON FUNCTION __S__.nucleo_cola_trabajo_v2(text, text, text, boolean, timestamptz, integer, text, text) IS
  'Una fila por regla y lugar: versión en uso, versión vigente y situación. Para la página siguiente, pasar el último nodo y regla recibidos.';

CREATE OR REPLACE FUNCTION __S__.nucleo_cola_trabajo_v1(p_nodo text DEFAULT NULL::text, p_fecha timestamptz DEFAULT now())
RETURNS TABLE(nodo text, regla text, version_implementada integer, version_pendiente integer, exigible_desde timestamptz, estado text)
LANGUAGE sql STABLE SET search_path TO 'pg_catalog', '__S__' AS $f$
  -- Contrato v1 sobre el mismo cálculo de v2, para que no haya dos respuestas distintas.
  SELECT q.nodo, q.regla, q.version_en_uso, CASE WHEN q.plazo IS NOT NULL THEN q.version_vigente END,
         q.exigible_desde, COALESCE(q.plazo, 'AL_DIA')
    FROM nucleo_cola_trabajo_v2(p_nodo => p_nodo, p_fecha => p_fecha) q
   WHERE q.version_vigente IS NOT NULL
$f$;

CREATE FUNCTION __S__.nucleo_implementacion_registrar_v1(p_regla text, p_version integer, p_datos jsonb)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO 'pg_catalog', '__S__' AS $f$
DECLARE
  f jsonb := '[]'; lugares jsonb := p_datos->'nodos'; cuando timestamptz; t text; nuevas integer;
BEGIN
  IF jsonb_typeof(p_datos) IS DISTINCT FROM 'object'
     OR (p_datos - ARRAY['nodos','evento','entorno','revision','evidencia_ref','ocurrido_en']) <> '{}'::jsonb THEN
    f := f || jsonb_build_object('domain','datos','code','IMPLEMENTACION_CAMPOS','action','Enviar solo nodos, evento, entorno, revision, evidencia_ref y ocurrido_en.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM nucleo_regla_versiones WHERE regla = p_regla AND version = p_version AND estado = 'PUBLICADA') THEN
    f := f || jsonb_build_object('domain','version','code','IMPLEMENTACION_VERSION_NO_PUBLICADA','action','Indicar una versión publicada de la regla.');
  END IF;
  IF COALESCE(p_datos->>'evento','') NOT IN ('PROGRAMADA','VUELTA_ATRAS','RETIRADA','NO_PROGRAMADA') THEN
    f := f || jsonb_build_object('domain','evento','code','IMPLEMENTACION_EVENTO','action','Usar PROGRAMADA, VUELTA_ATRAS, RETIRADA o NO_PROGRAMADA.');
  END IF;
  IF COALESCE(p_datos->>'entorno','') NOT IN ('PRUEBAS','PRODUCCION') THEN
    f := f || jsonb_build_object('domain','entorno','code','IMPLEMENTACION_ENTORNO','action','Usar PRUEBAS o PRODUCCION.');
  END IF;
  IF COALESCE(p_datos->>'revision','') !~ '^([0-9a-f]{40}|[0-9a-f]{64})$' THEN
    f := f || jsonb_build_object('domain','revision','code','IMPLEMENTACION_REVISION','action','Indicar la revisión exacta del código, completa.');
  END IF;
  IF length(btrim(COALESCE(p_datos->>'evidencia_ref',''))) < 5 THEN
    f := f || jsonb_build_object('domain','evidencia_ref','code','IMPLEMENTACION_EVIDENCIA','action','Indicar el despliegue o la comprobación que lo acredita.');
  END IF;
  BEGIN
    -- Sin zona horaria la base supondría la suya y el orden de los hechos saldría corrido.
    IF p_datos->>'ocurrido_en' ~ '^\d{4}-\d\d-\d\d[T ]\d\d:\d\d(:\d\d(\.\d+)?)?(Z|[+-]\d\d(:?\d\d)?)$' THEN
      cuando := (p_datos->>'ocurrido_en')::timestamptz;
    END IF;
  EXCEPTION WHEN others THEN cuando := NULL;
  END;
  IF cuando IS NULL OR cuando > clock_timestamp() + interval '5 minutes' THEN
    f := f || jsonb_build_object('domain','ocurrido_en','code','IMPLEMENTACION_FECHA','action','Indicar cuándo ocurrió, con zona horaria y sin fechas futuras.');
  END IF;
  IF jsonb_typeof(lugares) IS DISTINCT FROM 'array' OR lugares = '[]'::jsonb THEN
    f := f || jsonb_build_object('domain','nodos','code','IMPLEMENTACION_LUGAR','action','Indicar al menos un lugar.');
  ELSE
    SELECT string_agg(COALESCE(x, 'null'), ', ') INTO t FROM jsonb_array_elements_text(lugares) x
     WHERE NOT EXISTS (SELECT 1 FROM nucleo_nodos n WHERE n.codigo = x);
    IF t IS NOT NULL THEN
      f := f || jsonb_build_object('domain','nodos','code','IMPLEMENTACION_LUGAR','action','Corregir los lugares que no existen: ' || t);
    END IF;
    SELECT string_agg(i.nodo, ', ') INTO t FROM nucleo_implementaciones i
     WHERE i.regla = p_regla AND i.entorno = p_datos->>'entorno' AND i.evidencia_ref = btrim(p_datos->>'evidencia_ref') AND lugares ? i.nodo
       AND (i.version, i.evento, i.revision, i.ocurrido_en) IS DISTINCT FROM (p_version, p_datos->>'evento', p_datos->>'revision', cuando);
    IF t IS NOT NULL THEN
      f := f || jsonb_build_object('domain','evidencia_ref','code','IMPLEMENTACION_EVIDENCIA_REUSADA','action','Esa evidencia ya acredita otro hecho en: ' || t || '. Usar la del despliegue correcto.');
    END IF;
  END IF;
  IF f <> '[]'::jsonb THEN
    RAISE EXCEPTION 'NUCLEO_IMPLEMENTACION_INVALIDA: % v%', p_regla, p_version USING DETAIL =
      jsonb_build_object('schema_version','lf-validation-report/v1','verdict','FAIL','failures',f,'failure_count',jsonb_array_length(f))::text;
  END IF;
  INSERT INTO nucleo_implementaciones (regla, version, nodo, evento, entorno, revision, evidencia_ref, ocurrido_en)
  SELECT DISTINCT p_regla, p_version, x, p_datos->>'evento', p_datos->>'entorno', p_datos->>'revision', btrim(p_datos->>'evidencia_ref'), cuando
    FROM jsonb_array_elements_text(lugares) x
  ON CONFLICT ON CONSTRAINT nucleo_implementaciones_hecho DO NOTHING;
  GET DIAGNOSTICS nuevas = ROW_COUNT;
  -- Otro envío simultáneo pudo guardar primero un hecho distinto con la misma evidencia.
  IF EXISTS (SELECT 1 FROM nucleo_implementaciones i
     WHERE i.regla = p_regla AND i.entorno = p_datos->>'entorno' AND i.evidencia_ref = btrim(p_datos->>'evidencia_ref') AND lugares ? i.nodo
       AND (i.version, i.evento, i.revision, i.ocurrido_en) IS DISTINCT FROM (p_version, p_datos->>'evento', p_datos->>'revision', cuando)) THEN
    RAISE EXCEPTION 'NUCLEO_IMPLEMENTACION_SIMULTANEA: % v%', p_regla, p_version;
  END IF;
  RETURN jsonb_build_object('resultado','REGISTRADA','regla',p_regla,'version',p_version,'nuevas',nuevas,
    'repetidas',(SELECT count(DISTINCT x) FROM jsonb_array_elements_text(lugares) x) - nuevas);
END $f$;
COMMENT ON FUNCTION __S__.nucleo_implementacion_registrar_v1(text, integer, jsonb) IS
  'Anota un hecho de programación en uno o más lugares. Rechaza con todos los motivos y no guarda nada; repetir el mismo hecho no duplica.';
REVOKE ALL ON FUNCTION __S__.nucleo_version_cambio_v1(text, integer, integer),
  __S__.nucleo_cola_trabajo_v2(text, text, text, boolean, timestamptz, integer, text, text),
  __S__.nucleo_implementacion_registrar_v1(text, integer, jsonb) FROM PUBLIC, anon, authenticated, service_role;

INSERT INTO __S__.nucleo_errores (codigo, puerta, significado, accion) VALUES
  ('NUCLEO_IMPLEMENTACION_INVALIDA', 'IMPLEMENTACION', 'El hecho de programación tiene datos que faltan o no son válidos',
   'Corregir todos los motivos del informe y volver a enviarlo; no se guardó nada'),
  ('NUCLEO_IMPLEMENTACION_SIMULTANEA', 'IMPLEMENTACION', 'Otro envío simultáneo ya usó esa evidencia para un hecho distinto',
   'Leer el hecho guardado y enviar cada despliegue con su propia evidencia; no se guardó nada');
UPDATE __S__.nucleo_contratos SET estado = 'REEMPLAZADO' WHERE puerta = 'COLA' AND version = 1 AND estado = 'VIGENTE';
INSERT INTO __S__.nucleo_contratos (puerta, version, funcion, descripcion, entrada, salida) VALUES
  ('COLA', 2, 'nucleo_cola_trabajo_v2', 'Una fila por regla y lugar: versión en uso, versión vigente y lo que falta programar o retirar',
   '{"nodo":"text, opcional","regla":"text, opcional","entorno":"PRODUCCION|PRUEBAS","solo_pendientes":"boolean","fecha":"timestamptz, opcional","limite":"entero, opcional","desde_nodo":"text, último recibido","desde_regla":"text, última recibida"}',
   '{"filas":["nodo","regla","version_en_uso","version_vigente","situacion SIN_COMPROBAR|NO_PROGRAMADA|DESACTUALIZADA|AL_DIA|POR_RETIRAR","plazo EN_PLAZO|DESFASADO|null","exigible_desde","evento","revision","evidencia_ref","ocurrido_en"]}'),
  ('CAMBIO', 1, 'nucleo_version_cambio_v1', 'Campos distintos entre dos versiones de una regla; sin versión de partida devuelve la regla completa',
   '{"regla":"text","desde":"entero o null","hasta":"entero"}',
   '{"filas":["campo titulo|descripcion|condicion|efecto|pruebas","antes","despues"]}'),
  ('IMPLEMENTACION', 1, 'nucleo_implementacion_registrar_v1', 'Anota qué versión quedó en uso, se retiró o se comprobó que no está, en uno o más lugares',
   '{"regla":"text","version":"entero publicado","nodos":"[text]","evento":"PROGRAMADA|VUELTA_ATRAS|RETIRADA|NO_PROGRAMADA","entorno":"PRODUCCION|PRUEBAS","revision":"commit completo","evidencia_ref":"despliegue o comprobación","ocurrido_en":"timestamptz"}',
   '{"resultado":"REGISTRADA","nuevas":"entero","repetidas":"entero"}');
$tpl$;
BEGIN
  FOREACH s IN ARRAY ARRAY['lf_ops','saly','plataforma'] LOOP
    EXECUTE format('LOCK TABLE %I.nucleo_implementaciones IN ACCESS EXCLUSIVE MODE', s);
    EXECUTE format('SELECT count(*) FROM %I.nucleo_implementaciones', s) INTO filas;
    IF filas <> 0 THEN
      RAISE EXCEPTION 'NUCLEO_PROGRAMADO_TABLA_CON_DATOS: %', s USING HINT = 'Decidir evento, entorno y fecha de esas filas antes de ampliar.';
    END IF;
    SELECT md5(replace(p.prosrc, s || '.', '')) INTO huella FROM pg_proc p
     WHERE p.oid = format('%I.nucleo_cola_trabajo_v1(text,timestamptz)', s)::regprocedure;
    IF huella IS DISTINCT FROM '7594afc83c89056f6ab1580a86f7f516' THEN
      RAISE EXCEPTION 'NUCLEO_PREDECESSOR_DRIFT: %.nucleo_cola_trabajo_v1', s USING HINT = 'Comparar con la función publicada y conservar sus cambios.';
    END IF;
    EXECUTE replace(ddl, '__S__', s);
    -- Las lecturas nuevas las ejecuta quien ya podía leer la cola. Registrar queda solo para el dueño de la base.
    FOR acl IN
      SELECT a.grantee::regrole::text AS rol FROM pg_proc p CROSS JOIN LATERAL aclexplode(p.proacl) a
       WHERE p.oid = format('%I.nucleo_cola_trabajo_v1(text,timestamptz)', s)::regprocedure
         AND a.privilege_type = 'EXECUTE' AND a.grantee <> 0 AND a.grantee <> p.proowner
    LOOP
      EXECUTE format('GRANT EXECUTE ON FUNCTION %1$I.nucleo_version_cambio_v1(text,integer,integer), %1$I.nucleo_cola_trabajo_v2(text,text,text,boolean,timestamptz,integer,text,text) TO %2$s', s, acl.rol);
    END LOOP;
  END LOOP;
END $programado$;
COMMIT;
