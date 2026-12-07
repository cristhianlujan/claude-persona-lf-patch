-- Gobierno de procesos LF/SALY — candidato espejo, sin cambios al núcleo de reglas.
-- Fuente: sandbox/lf_contract_gate_test/nucleo_ci/procesos_saly/base_candidata.sql
-- Blob a9d7d72083a5bde989f6e8277ea3ffa8cd44e4b3 (PR #4606).
-- Adaptaciones: esquema parametrizado, mensajes neutrales, objetivo versionado.
-- SELLADA congela definición; NO publica ni activa un proceso.
-- El vínculo con nucleo_nodos es local a cada instancia, no cruza negocios.
BEGIN;
DO $instalar$
DECLARE s text;
BEGIN
  FOREACH s IN ARRAY ARRAY['lf_ops','saly'] LOOP
    EXECUTE replace($plantilla$
-- Key required by the composite FK; codigo is already unique. No change to nucleus behavior.
CREATE UNIQUE INDEX procesos_nodo_codigo_nivel_uidx ON __SCHEMA__.nucleo_nodos(codigo,nivel);
CREATE TABLE __SCHEMA__.procesos (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  codigo text NOT NULL UNIQUE CHECK (btrim(codigo) <> ''),
  nodo_codigo text NOT NULL,
  nodo_nivel text GENERATED ALWAYS AS ('MODULO'::text) STORED NOT NULL,
  creado_en timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT procesos_nodo_modulo_fk FOREIGN KEY (nodo_codigo,nodo_nivel)
    REFERENCES __SCHEMA__.nucleo_nodos(codigo,nivel) ON UPDATE RESTRICT ON DELETE RESTRICT
);
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
CREATE TABLE __SCHEMA__.procesos_versiones (
  proceso_id bigint NOT NULL REFERENCES __SCHEMA__.procesos(id),
  version integer NOT NULL CHECK (version > 0),
  titulo text NOT NULL CHECK (btrim(titulo) <> ''),
  objetivo text NOT NULL CHECK (btrim(objetivo) <> ''),
  motivo text NOT NULL CHECK (btrim(motivo) <> ''),
  origen_ref text NOT NULL CHECK (btrim(origen_ref) <> ''),
  creado_por text NOT NULL CHECK (btrim(creado_por) <> ''),
  estado text NOT NULL DEFAULT 'BORRADOR' CHECK (estado IN ('BORRADOR','SELLADA')),
  creado_en timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (proceso_id,version)
);
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
CREATE TABLE __SCHEMA__.procesos_pasos (
  proceso_id bigint NOT NULL REFERENCES __SCHEMA__.procesos(id),
  paso_id bigint GENERATED ALWAYS AS IDENTITY,
  codigo text NOT NULL CHECK (btrim(codigo) <> ''),
  PRIMARY KEY (proceso_id,paso_id), UNIQUE (proceso_id,codigo)
);
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
CREATE TABLE __SCHEMA__.procesos_pasos_versiones (
  proceso_id bigint NOT NULL,
  paso_id bigint NOT NULL,
  version integer NOT NULL CHECK (version > 0),
  titulo text NOT NULL CHECK (btrim(titulo) <> ''),
  descripcion text NOT NULL CHECK (btrim(descripcion) <> ''),
  PRIMARY KEY (proceso_id,paso_id,version),
  FOREIGN KEY (proceso_id,paso_id) REFERENCES __SCHEMA__.procesos_pasos(proceso_id,paso_id)
);
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
CREATE TABLE __SCHEMA__.procesos_version_pasos (
  proceso_id bigint NOT NULL,
  proceso_version integer NOT NULL,
  paso_id bigint NOT NULL,
  paso_version integer NOT NULL,
  orden integer NOT NULL CHECK (orden > 0),
  es_inicio boolean NOT NULL DEFAULT false,
  es_fin boolean NOT NULL DEFAULT false,
  PRIMARY KEY (proceso_id,proceso_version,paso_id),
  UNIQUE (proceso_id,proceso_version,orden),
  FOREIGN KEY (proceso_id,proceso_version) REFERENCES __SCHEMA__.procesos_versiones(proceso_id,version),
  FOREIGN KEY (proceso_id,paso_id,paso_version) REFERENCES __SCHEMA__.procesos_pasos_versiones(proceso_id,paso_id,version)
);
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
CREATE UNIQUE INDEX procesos_un_inicio_idx ON __SCHEMA__.procesos_version_pasos(proceso_id,proceso_version) WHERE es_inicio;
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
CREATE TABLE __SCHEMA__.procesos_version_transiciones (
  proceso_id bigint NOT NULL,
  proceso_version integer NOT NULL,
  desde_paso bigint NOT NULL,
  hacia_paso bigint NOT NULL,
  ruta text NOT NULL CHECK (btrim(ruta) <> ''),
  PRIMARY KEY (proceso_id,proceso_version,desde_paso,ruta),
  FOREIGN KEY (proceso_id,proceso_version,desde_paso) REFERENCES __SCHEMA__.procesos_version_pasos(proceso_id,proceso_version,paso_id),
  FOREIGN KEY (proceso_id,proceso_version,hacia_paso) REFERENCES __SCHEMA__.procesos_version_pasos(proceso_id,proceso_version,paso_id)
);
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
-- Identidades y definiciones de pasos son inmutables: para corregir, insertar nueva versión.
CREATE FUNCTION __SCHEMA__.procesos_inmutable_v1() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $$
BEGIN RAISE EXCEPTION 'GOV_PROCESO_INMUTABLE' USING ERRCODE='55000'; END; $$;
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
CREATE TRIGGER procesos_identidad_inmutable BEFORE UPDATE OR DELETE ON __SCHEMA__.procesos FOR EACH ROW EXECUTE FUNCTION __SCHEMA__.procesos_inmutable_v1();
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
CREATE TRIGGER procesos_paso_identidad_inmutable BEFORE UPDATE OR DELETE ON __SCHEMA__.procesos_pasos FOR EACH ROW EXECUTE FUNCTION __SCHEMA__.procesos_inmutable_v1();
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
CREATE TRIGGER procesos_paso_version_inmutable BEFORE UPDATE OR DELETE ON __SCHEMA__.procesos_pasos_versiones FOR EACH ROW EXECUTE FUNCTION __SCHEMA__.procesos_inmutable_v1();
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
-- El proceso solo puede ubicarse en un nodo de nivel MODULO del núcleo (la identidad es inmutable tras insertar).
CREATE FUNCTION __SCHEMA__.procesos_nodo_guard_v1() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM __SCHEMA__.nucleo_nodos WHERE codigo=NEW.nodo_codigo AND nivel='MODULO') THEN
    RAISE EXCEPTION 'GOV_PROCESO_NODO_NO_MODULO' USING ERRCODE='23514';
  END IF;
  RETURN NEW;
END; $$;
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
CREATE TRIGGER procesos_nodo_guard BEFORE INSERT ON __SCHEMA__.procesos FOR EACH ROW EXECUTE FUNCTION __SCHEMA__.procesos_nodo_guard_v1();
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
-- Serializa cambios de composición contra sellado y bloquea traslado entre versiones.
CREATE FUNCTION __SCHEMA__.procesos_composicion_guard_v1() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $$
DECLARE p bigint; v integer; e text;
BEGIN
  IF TG_OP='UPDATE' AND (NEW.proceso_id,NEW.proceso_version) IS DISTINCT FROM (OLD.proceso_id,OLD.proceso_version) THEN
    RAISE EXCEPTION 'GOV_PROCESO_TRASLADO_PROHIBIDO' USING ERRCODE='55000';
  END IF;
  IF TG_OP='DELETE' THEN p:=OLD.proceso_id; v:=OLD.proceso_version; ELSE p:=NEW.proceso_id; v:=NEW.proceso_version; END IF;
  SELECT estado INTO e FROM __SCHEMA__.procesos_versiones WHERE proceso_id=p AND version=v FOR UPDATE;
  IF e IS DISTINCT FROM 'BORRADOR' THEN RAISE EXCEPTION 'GOV_PROCESO_NO_EDITABLE' USING ERRCODE='55000'; END IF;
  IF TG_OP='DELETE' THEN RETURN OLD; END IF; RETURN NEW;
END; $$;
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
CREATE TRIGGER procesos_composicion_guard BEFORE INSERT OR UPDATE OR DELETE ON __SCHEMA__.procesos_version_pasos FOR EACH ROW EXECUTE FUNCTION __SCHEMA__.procesos_composicion_guard_v1();
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
CREATE TRIGGER procesos_transicion_guard BEFORE INSERT OR UPDATE OR DELETE ON __SCHEMA__.procesos_version_transiciones FOR EACH ROW EXECUTE FUNCTION __SCHEMA__.procesos_composicion_guard_v1();
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
-- Sellado de definición, NO publicación, aprobación, ni activación operacional.
CREATE FUNCTION __SCHEMA__.procesos_version_guard_v1() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $$
DECLARE total integer; alcanzables integer; con_salida integer;
BEGIN
  IF TG_OP='INSERT' THEN
    IF NEW.estado <> 'BORRADOR' THEN RAISE EXCEPTION 'GOV_PROCESO_INSERTAR_BORRADOR' USING ERRCODE='55000'; END IF;
    RETURN NEW;
  END IF;
  IF OLD.estado='SELLADA' OR TG_OP='DELETE' THEN RAISE EXCEPTION 'GOV_PROCESO_VERSION_INMUTABLE' USING ERRCODE='55000'; END IF;
  IF (NEW.proceso_id,NEW.version) IS DISTINCT FROM (OLD.proceso_id,OLD.version) THEN RAISE EXCEPTION 'GOV_PROCESO_IDENTIDAD_INMUTABLE' USING ERRCODE='55000'; END IF;
  IF NEW.estado='SELLADA' THEN
    SELECT count(*) INTO total FROM __SCHEMA__.procesos_version_pasos WHERE proceso_id=NEW.proceso_id AND proceso_version=NEW.version;
    IF NOT EXISTS (SELECT 1 FROM __SCHEMA__.procesos_version_pasos WHERE proceso_id=NEW.proceso_id AND proceso_version=NEW.version AND es_inicio)
    OR NOT EXISTS (SELECT 1 FROM __SCHEMA__.procesos_version_pasos WHERE proceso_id=NEW.proceso_id AND proceso_version=NEW.version AND es_fin) THEN
      RAISE EXCEPTION 'GOV_PROCESO_SIN_INICIO_FIN' USING ERRCODE='23514';
    END IF;
    WITH RECURSIVE r(paso) AS (
      SELECT paso_id FROM __SCHEMA__.procesos_version_pasos WHERE proceso_id=NEW.proceso_id AND proceso_version=NEW.version AND es_inicio
      UNION SELECT t.hacia_paso FROM r JOIN __SCHEMA__.procesos_version_transiciones t ON t.desde_paso=r.paso WHERE t.proceso_id=NEW.proceso_id AND t.proceso_version=NEW.version
    ) SELECT count(*) INTO alcanzables FROM r;
    WITH RECURSIVE r(paso) AS (
      SELECT paso_id FROM __SCHEMA__.procesos_version_pasos WHERE proceso_id=NEW.proceso_id AND proceso_version=NEW.version AND es_fin
      UNION SELECT t.desde_paso FROM r JOIN __SCHEMA__.procesos_version_transiciones t ON t.hacia_paso=r.paso WHERE t.proceso_id=NEW.proceso_id AND t.proceso_version=NEW.version
    ) SELECT count(*) INTO con_salida FROM r;
    IF total<>alcanzables OR total<>con_salida THEN RAISE EXCEPTION 'GOV_PROCESO_FLUJO_INCOMPLETO' USING ERRCODE='23514'; END IF;
    IF EXISTS (SELECT 1 FROM __SCHEMA__.procesos_version_transiciones t JOIN __SCHEMA__.procesos_version_pasos p ON (p.proceso_id,p.proceso_version,p.paso_id)=(t.proceso_id,t.proceso_version,t.desde_paso) WHERE t.proceso_id=NEW.proceso_id AND t.proceso_version=NEW.version AND p.es_fin) THEN RAISE EXCEPTION 'GOV_PROCESO_FIN_CON_SALIDA' USING ERRCODE='23514'; END IF;
  END IF;
  RETURN NEW;
END; $$;
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
CREATE TRIGGER procesos_version_guard BEFORE INSERT OR UPDATE OR DELETE ON __SCHEMA__.procesos_versiones FOR EACH ROW EXECUTE FUNCTION __SCHEMA__.procesos_version_guard_v1();
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
-- Rechaza TRUNCATE mediante un trigger de sentencia mientras el trigger permanezca habilitado.
-- Los triggers de fila no cubren TRUNCATE. No protege contra un dueño o administrador
-- autorizado que pueda deshabilitar/eliminar el trigger o alterar/eliminar la tabla.
DO $$ DECLARE t text; BEGIN
FOREACH t IN ARRAY ARRAY['procesos','procesos_versiones','procesos_pasos','procesos_pasos_versiones','procesos_version_pasos','procesos_version_transiciones'] LOOP
EXECUTE format('CREATE TRIGGER procesos_truncate_bloqueado BEFORE TRUNCATE ON __SCHEMA__.%I FOR EACH STATEMENT EXECUTE FUNCTION __SCHEMA__.procesos_inmutable_v1()',t);
END LOOP;
END $$;
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
-- Crea la siguiente versión BORRADOR con número automático y sin choques entre sesiones concurrentes.
CREATE FUNCTION __SCHEMA__.procesos_version_crear_v1(p_proceso bigint, p_titulo text, p_objetivo text, p_motivo text, p_origen text, p_por text) RETURNS integer
LANGUAGE plpgsql SET search_path=pg_catalog AS $$
DECLARE v integer;
BEGIN
  PERFORM 1 FROM __SCHEMA__.procesos WHERE id=p_proceso FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'GOV_PROCESO_NO_EXISTE' USING ERRCODE='23503'; END IF;
  SELECT coalesce(max(version),0)+1 INTO v FROM __SCHEMA__.procesos_versiones WHERE proceso_id=p_proceso;
  INSERT INTO __SCHEMA__.procesos_versiones(proceso_id,version,titulo,objetivo,motivo,origen_ref,creado_por) VALUES (p_proceso,v,p_titulo,p_objetivo,p_motivo,p_origen,p_por);
  RETURN v;
END; $$;
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
-- Cerrado por defecto: sin grants de escritura para clientes; no conceder nuevas puertas aquí.
DO $$ DECLARE t text; BEGIN
  FOREACH t IN ARRAY ARRAY['procesos','procesos_versiones','procesos_pasos','procesos_pasos_versiones','procesos_version_pasos','procesos_version_transiciones'] LOOP
    EXECUTE format('ALTER TABLE __SCHEMA__.%I ENABLE ROW LEVEL SECURITY',t);
    EXECUTE format('CREATE POLICY deny_direct_client_access ON __SCHEMA__.%I AS PERMISSIVE FOR ALL TO anon, authenticated USING (false) WITH CHECK (false)',t);
    EXECUTE format('REVOKE ALL ON TABLE __SCHEMA__.%I FROM PUBLIC, anon, authenticated, service_role',t);
  END LOOP;
  EXECUTE 'REVOKE ALL ON SEQUENCE __SCHEMA__.procesos_id_seq, __SCHEMA__.procesos_pasos_paso_id_seq FROM PUBLIC, anon, authenticated, service_role';
END $$;
$plantilla$, '__SCHEMA__', quote_ident(s));
    EXECUTE replace($plantilla$
REVOKE ALL ON FUNCTION __SCHEMA__.procesos_inmutable_v1(), __SCHEMA__.procesos_composicion_guard_v1(), __SCHEMA__.procesos_version_guard_v1(), __SCHEMA__.procesos_nodo_guard_v1(), __SCHEMA__.procesos_version_crear_v1(bigint,text,text,text,text,text) FROM PUBLIC, anon, authenticated, service_role;
$plantilla$, '__SCHEMA__', quote_ident(s));
  END LOOP;
END;
$instalar$;

-- Autoprueba del DDL exacto. Fixtures efímeros sin consumir secuencias.
DO $qa$
DECLARE
  s text;
  modulo text;
  padre_qa text;
  nivel_qa text;
  v integer;
  n bigint;
  e text;
  err text;
  columnas_lf jsonb;
  columnas_saly jsonb;
  fks_lf jsonb;
  fks_saly jsonb;
  t text;
  rol text;
BEGIN
  SELECT jsonb_agg(jsonb_build_array(table_name,ordinal_position,column_name,data_type,is_nullable,column_default,is_identity,identity_generation) ORDER BY table_name,ordinal_position) INTO columnas_lf
    FROM information_schema.columns WHERE table_schema='lf_ops' AND table_name IN ('procesos','procesos_versiones','procesos_pasos','procesos_pasos_versiones','procesos_version_pasos','procesos_version_transiciones');
  SELECT jsonb_agg(jsonb_build_array(table_name,ordinal_position,column_name,data_type,is_nullable,column_default,is_identity,identity_generation) ORDER BY table_name,ordinal_position) INTO columnas_saly
    FROM information_schema.columns WHERE table_schema='saly' AND table_name IN ('procesos','procesos_versiones','procesos_pasos','procesos_pasos_versiones','procesos_version_pasos','procesos_version_transiciones');
  IF columnas_lf IS NULL OR columnas_lf IS DISTINCT FROM columnas_saly THEN
    RAISE EXCEPTION 'GOV_PROCESOS_PARIDAD_COLUMNAS';
  END IF;
  SELECT jsonb_agg(jsonb_build_array(c.relname, k.conname, replace(pg_get_constraintdef(k.oid), 'lf_ops.', '__LOCAL__.')) ORDER BY c.relname,k.conname) INTO fks_lf
    FROM pg_constraint k JOIN pg_class c ON c.oid=k.conrelid JOIN pg_namespace a ON a.oid=c.relnamespace
    WHERE a.nspname='lf_ops' AND c.relname IN ('procesos','procesos_versiones','procesos_pasos','procesos_pasos_versiones','procesos_version_pasos','procesos_version_transiciones');
  SELECT jsonb_agg(jsonb_build_array(c.relname, k.conname, replace(pg_get_constraintdef(k.oid), 'saly.', '__LOCAL__.')) ORDER BY c.relname,k.conname) INTO fks_saly
    FROM pg_constraint k JOIN pg_class c ON c.oid=k.conrelid JOIN pg_namespace a ON a.oid=c.relnamespace
    WHERE a.nspname='saly' AND c.relname IN ('procesos','procesos_versiones','procesos_pasos','procesos_pasos_versiones','procesos_version_pasos','procesos_version_transiciones');
  IF fks_lf IS NULL OR fks_lf IS DISTINCT FROM fks_saly THEN RAISE EXCEPTION 'GOV_PROCESOS_PARIDAD_CONSTRAINTS'; END IF;
  IF EXISTS (
    SELECT 1 FROM pg_constraint k JOIN pg_class c ON c.oid=k.conrelid JOIN pg_namespace a ON a.oid=c.relnamespace
    JOIN pg_class d ON d.oid=k.confrelid JOIN pg_namespace b ON b.oid=d.relnamespace
    WHERE k.contype='f' AND a.nspname IN ('lf_ops','saly') AND c.relname IN ('procesos','procesos_versiones','procesos_pasos','procesos_pasos_versiones','procesos_version_pasos','procesos_version_transiciones') AND a.nspname<>b.nspname
  ) THEN RAISE EXCEPTION 'GOV_PROCESOS_FK_CRUZADA'; END IF;
  FOREACH s IN ARRAY ARRAY['lf_ops','saly'] LOOP
    FOREACH t IN ARRAY ARRAY['procesos','procesos_versiones','procesos_pasos','procesos_pasos_versiones','procesos_version_pasos','procesos_version_transiciones'] LOOP
      IF NOT EXISTS (SELECT 1 FROM pg_class c JOIN pg_namespace a ON a.oid=c.relnamespace WHERE a.nspname=s AND c.relname=t AND c.relrowsecurity) THEN RAISE EXCEPTION 'GOV_PROCESOS_RLS % %',s,t; END IF;
      IF NOT EXISTS (SELECT 1 FROM pg_policies p WHERE p.schemaname=s AND p.tablename=t AND p.policyname='deny_direct_client_access' AND p.permissive='PERMISSIVE' AND p.cmd='ALL' AND p.roles @> ARRAY['anon','authenticated']::name[] AND cardinality(p.roles)=2 AND p.qual='false' AND p.with_check='false') OR (SELECT count(*) FROM pg_policies p WHERE p.schemaname=s AND p.tablename=t) <> 1 THEN
        RAISE EXCEPTION 'GOV_PROCESOS_POLICY % %',s,t;
      END IF;
      FOREACH rol IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
        IF has_table_privilege(rol,format('%I.%I',s,t),'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') THEN RAISE EXCEPTION 'GOV_PROCESOS_ACL % % %',s,t,rol; END IF;
      END LOOP;
    END LOOP;
    FOREACH rol IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
      IF has_sequence_privilege(rol,format('%I.procesos_id_seq',s),'USAGE,SELECT,UPDATE') OR has_sequence_privilege(rol,format('%I.procesos_pasos_paso_id_seq',s),'USAGE,SELECT,UPDATE') OR has_function_privilege(rol,format('%I.procesos_version_crear_v1(bigint,text,text,text,text,text)',s),'EXECUTE') THEN
        RAISE EXCEPTION 'GOV_PROCESOS_PRIVILEGIO_INDIRECTO % %',s,rol;
      END IF;
    END LOOP;
    RAISE NOTICE 'GOV_PROCESOS_RLS_CONFIG_PASS % 6/6',s;
    -- The module is an existing local dependency, not a fixture inserted into rules.
    EXECUTE format('SELECT codigo FROM %I.nucleo_nodos WHERE nivel=$1 ORDER BY codigo LIMIT 1',s) INTO modulo USING 'MODULO';
    IF modulo IS NULL THEN RAISE EXCEPTION 'GOV_PROCESOS_MODULO_LOCAL_NO_DISPONIBLE %',s; END IF;
    BEGIN
      -- I01.06: isolated leaf, so the nucleus hierarchy guard cannot mask the FK.
      EXECUTE format('SELECT codigo FROM %I.nucleo_nodos WHERE nivel=$1 ORDER BY codigo LIMIT 1',s) INTO padre_qa USING 'AMBITO';
      IF padre_qa IS NULL THEN RAISE EXCEPTION 'I0106_FIXTURE_NO_AMBITO %',s; END IF;
      EXECUTE format('INSERT INTO %I.nucleo_nodos(codigo,padre,nivel) VALUES ($1,$2,$3)',s) USING '__QA_I0106_NODE__',padre_qa,'MODULO';
      -- Positive control: an unreferenced node can still change level.
      EXECUTE format('UPDATE %I.nucleo_nodos SET nivel=$1 WHERE codigo=$2',s) USING 'COMPONENTE','__QA_I0106_NODE__';
      EXECUTE format('UPDATE %I.nucleo_nodos SET nivel=$1 WHERE codigo=$2',s) USING 'MODULO','__QA_I0106_NODE__';
      EXECUTE format('INSERT INTO %I.procesos(id,codigo,nodo_codigo) OVERRIDING SYSTEM VALUE VALUES (-91006,$1,$2)',s) USING '__QA_I0106_PROC__','__QA_I0106_NODE__';
      BEGIN
        EXECUTE format('UPDATE %I.nucleo_nodos SET nivel=$1 WHERE codigo=$2',s) USING 'COMPONENTE','__QA_I0106_NODE__';
        RAISE EXCEPTION 'I0106_UPDATE_ALLOWED %',s;
      EXCEPTION WHEN foreign_key_violation THEN
        GET STACKED DIAGNOSTICS err=CONSTRAINT_NAME;
        IF err IS DISTINCT FROM 'procesos_nodo_modulo_fk' THEN RAISE; END IF;
        RAISE NOTICE 'I0106_UPDATE_REJECTED % SQLSTATE=% constraint=%',s,SQLSTATE,err;
      END;
      EXECUTE format('SELECT n.nivel FROM %I.procesos p JOIN %I.nucleo_nodos n ON n.codigo=p.nodo_codigo WHERE p.id=-91006',s,s) INTO nivel_qa;
      IF nivel_qa IS DISTINCT FROM 'MODULO' THEN RAISE EXCEPTION 'I0106_READBACK_FAILED %',s; END IF;
      RAISE NOTICE 'I0106_READBACK_PASS % MODULO',s;
      EXECUTE format('INSERT INTO %I.procesos(id,codigo,nodo_codigo) OVERRIDING SYSTEM VALUE VALUES (-1,$1,$2)',s) USING '__QA_PROCESO__',modulo;
      EXECUTE format('SELECT %I.procesos_version_crear_v1(-1,$1,$2,$3,$4,$5)',s) INTO v USING 'QA','Objetivo QA','Motivo QA','fixture:qa','fixture';
      IF v IS DISTINCT FROM 1 THEN RAISE EXCEPTION 'GOV_PROCESOS_VERSION_1 %',s; END IF;
      EXECUTE format('SELECT %I.procesos_version_crear_v1(-1,$1,$2,$3,$4,$5)',s) INTO v USING 'QA2','Objetivo QA2','Motivo QA2','fixture:qa','fixture';
      IF v IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'GOV_PROCESOS_VERSION_2 %',s; END IF;
      EXECUTE format('INSERT INTO %I.procesos_pasos(proceso_id,paso_id,codigo) OVERRIDING SYSTEM VALUE VALUES (-1,-1,$1),(-1,-2,$2)',s) USING 'INICIO','FIN';
      EXECUTE format('INSERT INTO %I.procesos_pasos_versiones(proceso_id,paso_id,version,titulo,descripcion) VALUES (-1,-1,1,$1,$1),(-1,-2,1,$2,$2)',s) USING 'Inicio','Fin';
      EXECUTE format('INSERT INTO %I.procesos_version_pasos(proceso_id,proceso_version,paso_id,paso_version,orden,es_inicio,es_fin) VALUES (-1,1,-1,1,1,true,false),(-1,1,-2,1,2,false,true)',s);
      BEGIN
        EXECUTE format('UPDATE %I.procesos_versiones SET estado=$1 WHERE proceso_id=-1 AND version=1',s) USING 'SELLADA';
        RAISE EXCEPTION 'GOV_PROCESOS_SELLADO_INCOMPLETO %',s;
      EXCEPTION WHEN check_violation THEN
        IF SQLERRM IS DISTINCT FROM 'GOV_PROCESO_FLUJO_INCOMPLETO' THEN RAISE; END IF;
      END;
      EXECUTE format('INSERT INTO %I.procesos_version_transiciones(proceso_id,proceso_version,desde_paso,hacia_paso,ruta) VALUES (-1,1,-1,-2,$1)',s) USING 'NORMAL';
      EXECUTE format('UPDATE %I.procesos_versiones SET estado=$1 WHERE proceso_id=-1 AND version=1',s) USING 'SELLADA';
      EXECUTE format('SELECT estado FROM %I.procesos_versiones WHERE proceso_id=-1 AND version=1',s) INTO e;
      IF e IS DISTINCT FROM 'SELLADA' THEN RAISE EXCEPTION 'GOV_PROCESOS_SELLADO_POSITIVO %',s; END IF;
      BEGIN
        EXECUTE format('DELETE FROM %I.procesos_version_transiciones WHERE proceso_id=-1 AND proceso_version=1',s);
        RAISE EXCEPTION 'GOV_PROCESOS_EDICION_SELLADA %',s;
      EXCEPTION WHEN SQLSTATE '55000' THEN
        IF SQLERRM IS DISTINCT FROM 'GOV_PROCESO_NO_EDITABLE' THEN RAISE; END IF;
      END;
      BEGIN
        EXECUTE format('INSERT INTO %I.procesos_version_transiciones(proceso_id,proceso_version,desde_paso,hacia_paso,ruta) VALUES (-1,2,-1,-2,$1)',s) USING 'INVALIDA';
        RAISE EXCEPTION 'GOV_PROCESOS_TRANSICION_VERSION_AJENA %',s;
      EXCEPTION WHEN foreign_key_violation THEN
        GET STACKED DIAGNOSTICS err=CONSTRAINT_NAME;
        IF err NOT IN ('procesos_version_transiciones_proceso_id_proceso_version_desde_fkey','procesos_version_transiciones_proceso_id_proceso_version_hacia_fkey') THEN
          -- Validate actual catalog FK identity and endpoints; do not depend on truncated auto-name.
          IF NOT EXISTS (SELECT 1 FROM pg_constraint k JOIN pg_class c ON c.oid=k.conrelid JOIN pg_namespace a ON a.oid=c.relnamespace JOIN pg_class d ON d.oid=k.confrelid WHERE a.nspname=s AND c.relname='procesos_version_transiciones' AND d.relname='procesos_version_pasos' AND k.conname=err AND k.contype='f') THEN RAISE; END IF;
        END IF;
      END;
      BEGIN
        EXECUTE format('UPDATE %I.procesos_versiones SET estado=$1 WHERE proceso_id=-1 AND version=2',s) USING 'PUBLICADA';
        RAISE EXCEPTION 'GOV_PROCESOS_PUBLICACION_INDEBIDA %',s;
      EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS err=CONSTRAINT_NAME;
        IF err IS DISTINCT FROM 'procesos_versiones_estado_check' THEN RAISE; END IF;
      END;
      RAISE SQLSTATE 'PZ001' USING MESSAGE='GOV_PROCESOS_ROLLBACK_FIXTURES';
    EXCEPTION WHEN SQLSTATE 'PZ001' THEN
      IF SQLERRM IS DISTINCT FROM 'GOV_PROCESOS_ROLLBACK_FIXTURES' THEN RAISE; END IF;
    END;
    EXECUTE format('SELECT count(*) FROM %I.nucleo_nodos WHERE codigo=$1',s) INTO n USING '__QA_I0106_NODE__';
    IF n IS DISTINCT FROM 0::bigint THEN RAISE EXCEPTION 'I0106_NODE_RESIDUE %',s; END IF;
    RAISE NOTICE 'I0106_ROLLBACK_PASS %',s;
    FOREACH t IN ARRAY ARRAY['procesos','procesos_versiones','procesos_pasos','procesos_pasos_versiones','procesos_version_pasos','procesos_version_transiciones'] LOOP
      EXECUTE format('SELECT count(*) FROM %I.%I',s,t) INTO n;
      IF n IS DISTINCT FROM 0::bigint THEN RAISE EXCEPTION 'GOV_PROCESOS_RESIDUO % %',s,t; END IF;
    END LOOP;
    RAISE NOTICE 'GOV_PROCESOS_INSTANCIA_PASS %',s;
  END LOOP;
  RAISE NOTICE 'GOV_PROCESOS_LOTE1_ESPEJO_PASS';
END;
$qa$;
COMMIT;
