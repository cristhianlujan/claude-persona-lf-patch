-- Gobierno de procesos LF/SALY: lote 1, identidad y versión candidata.
-- Una definición, dos instalaciones autónomas. Sin cambios al núcleo de reglas.
-- Sin datos de producto, sin publicación, sin escritor runtime.
DO $migration$
DECLARE
  s text;
  rol text;
  otro text;
  fallo text;
  n bigint;
  columnas_lf jsonb;
  columnas_saly jsonb;
BEGIN
  FOREACH s IN ARRAY ARRAY['lf_ops','saly'] LOOP
    EXECUTE format($ddl$
      CREATE TABLE %I.procesos (
        codigo text CONSTRAINT procesos_pk PRIMARY KEY,
        created_at timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT procesos_codigo_valido CHECK (codigo <> '' AND codigo = btrim(codigo))
      )
    $ddl$, s);
    EXECUTE format($ddl$
      CREATE TABLE %I.proceso_versiones (
        proceso_codigo text NOT NULL,
        version integer NOT NULL,
        nombre text NOT NULL,
        objetivo text NOT NULL,
        fuente_ref text NOT NULL,
        estado text NOT NULL DEFAULT 'CANDIDATA',
        created_at timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT proceso_versiones_pk PRIMARY KEY (proceso_codigo, version),
        CONSTRAINT proceso_versiones_proceso_fk FOREIGN KEY (proceso_codigo)
          REFERENCES %I.procesos(codigo) ON DELETE RESTRICT ON UPDATE RESTRICT,
        CONSTRAINT proceso_versiones_version_positiva CHECK (version > 0),
        CONSTRAINT proceso_versiones_nombre_no_vacio CHECK (btrim(nombre) <> ''),
        CONSTRAINT proceso_versiones_objetivo_no_vacio CHECK (btrim(objetivo) <> ''),
        CONSTRAINT proceso_versiones_fuente_no_vacia CHECK (btrim(fuente_ref) <> ''),
        -- Publicar se incorporará mediante un contrato posterior, no por alta de fila.
        CONSTRAINT proceso_versiones_solo_candidata CHECK (estado = 'CANDIDATA')
      )
    $ddl$, s, s);
    EXECUTE format('ALTER TABLE %I.procesos ENABLE ROW LEVEL SECURITY', s);
    EXECUTE format('ALTER TABLE %I.proceso_versiones ENABLE ROW LEVEL SECURITY', s);
    EXECUTE format('REVOKE ALL ON TABLE %I.procesos, %I.proceso_versiones FROM PUBLIC',s,s);
    FOREACH rol IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
      IF EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname=rol) THEN
        EXECUTE format('REVOKE ALL ON TABLE %I.procesos, %I.proceso_versiones FROM %I',s,s,rol);
        IF has_table_privilege(rol,format('%I.procesos',s),'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
          OR has_table_privilege(rol,format('%I.proceso_versiones',s),'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') THEN
          RAISE EXCEPTION 'GOV_PROCESOS_ACL_INESPERADA % %',s,rol;
        END IF;
      END IF;
    END LOOP;
  END LOOP;

  -- Paridad estructural: columnas, nulabilidad, tipos y defaults.
  SELECT jsonb_agg(jsonb_build_array(table_name,ordinal_position,column_name,data_type,is_nullable,column_default) ORDER BY table_name,ordinal_position)
    INTO columnas_lf FROM information_schema.columns
    WHERE table_schema='lf_ops' AND table_name IN ('procesos','proceso_versiones');
  SELECT jsonb_agg(jsonb_build_array(table_name,ordinal_position,column_name,data_type,is_nullable,column_default) ORDER BY table_name,ordinal_position)
    INTO columnas_saly FROM information_schema.columns
    WHERE table_schema='saly' AND table_name IN ('procesos','proceso_versiones');
  IF columnas_lf IS NULL OR columnas_saly IS NULL OR columnas_lf IS DISTINCT FROM columnas_saly THEN
    RAISE EXCEPTION 'GOV_PROCESOS_PARIDAD_COLUMNAS';
  END IF;

  -- Ensayos en subtransacción: los fixtures se revierten obligatoriamente.
  BEGIN
    FOREACH s IN ARRAY ARRAY['lf_ops','saly'] LOOP
      EXECUTE format('INSERT INTO %I.procesos(codigo) VALUES ($1),($2)',s)
        USING '__TEST_COMUN__','__TEST_'||s||'__';
      EXECUTE format('INSERT INTO %I.proceso_versiones(proceso_codigo,version,nombre,objetivo,fuente_ref) VALUES ($1,1,$2,$3,$4),($1,2,$2,$3,$4)',s)
        USING '__TEST_COMUN__','Proceso sintético','Objetivo sintético','fixture:lote1';
      EXECUTE format('SELECT count(*) FROM %I.proceso_versiones WHERE proceso_codigo=$1 AND estado=$2',s)
        INTO n USING '__TEST_COMUN__','CANDIDATA';
      IF n IS DISTINCT FROM 2::bigint THEN RAISE EXCEPTION 'GOV_PROCESOS_POSITIVO %',s; END IF;

      BEGIN
        EXECUTE format('INSERT INTO %I.procesos(codigo) VALUES ($1)',s) USING '__TEST_COMUN__';
        RAISE EXCEPTION 'GOV_PROCESOS_FALTA_PK %',s;
      EXCEPTION WHEN unique_violation THEN
        GET STACKED DIAGNOSTICS fallo = CONSTRAINT_NAME;
        IF fallo IS DISTINCT FROM 'procesos_pk' THEN RAISE; END IF;
      END;
      BEGIN
        EXECUTE format('INSERT INTO %I.proceso_versiones(proceso_codigo,version,nombre,objetivo,fuente_ref) VALUES ($1,1,$2,$3,$4)',s)
          USING '__TEST_COMUN__','N','O','fixture:lote1';
        RAISE EXCEPTION 'GOV_PROCESOS_FALTA_PK_VERSION %',s;
      EXCEPTION WHEN unique_violation THEN
        GET STACKED DIAGNOSTICS fallo = CONSTRAINT_NAME;
        IF fallo IS DISTINCT FROM 'proceso_versiones_pk' THEN RAISE; END IF;
      END;
      BEGIN
        EXECUTE format('INSERT INTO %I.proceso_versiones(proceso_codigo,version,nombre,objetivo,fuente_ref) VALUES ($1,0,$2,$3,$4)',s)
          USING '__TEST_COMUN__','N','O','fixture:lote1';
        RAISE EXCEPTION 'GOV_PROCESOS_FALTA_VERSION_POSITIVA %',s;
      EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS fallo = CONSTRAINT_NAME;
        IF fallo IS DISTINCT FROM 'proceso_versiones_version_positiva' THEN RAISE; END IF;
      END;
      BEGIN
        EXECUTE format('INSERT INTO %I.proceso_versiones(proceso_codigo,version,nombre,objetivo,fuente_ref) VALUES ($1,3,$2,$3,$4)',s)
          USING '__TEST_COMUN__','N','O',' ';
        RAISE EXCEPTION 'GOV_PROCESOS_FALTA_FUENTE %',s;
      EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS fallo = CONSTRAINT_NAME;
        IF fallo IS DISTINCT FROM 'proceso_versiones_fuente_no_vacia' THEN RAISE; END IF;
      END;
      BEGIN
        EXECUTE format('UPDATE %I.proceso_versiones SET estado=$1 WHERE proceso_codigo=$2 AND version=1',s)
          USING 'PUBLICADA','__TEST_COMUN__';
        RAISE EXCEPTION 'GOV_PROCESOS_PUBLICACION_INDEBIDA %',s;
      EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS fallo = CONSTRAINT_NAME;
        IF fallo IS DISTINCT FROM 'proceso_versiones_solo_candidata' THEN RAISE; END IF;
      END;
    END LOOP;
    FOREACH s IN ARRAY ARRAY['lf_ops','saly'] LOOP
      otro := CASE WHEN s='lf_ops' THEN 'saly' ELSE 'lf_ops' END;
      BEGIN
        EXECUTE format('INSERT INTO %I.proceso_versiones(proceso_codigo,version,nombre,objetivo,fuente_ref) VALUES ($1,1,$2,$3,$4)',s)
          USING '__TEST_'||otro||'__','N','O','fixture:lote1';
        RAISE EXCEPTION 'GOV_PROCESOS_FK_CRUZADA %',s;
      EXCEPTION WHEN foreign_key_violation THEN
        GET STACKED DIAGNOSTICS fallo = CONSTRAINT_NAME;
        IF fallo IS DISTINCT FROM 'proceso_versiones_proceso_fk' THEN RAISE; END IF;
      END;
    END LOOP;
    RAISE SQLSTATE 'PZ001' USING MESSAGE='GOV_PROCESOS_ROLLBACK_FIXTURES';
  EXCEPTION WHEN SQLSTATE 'PZ001' THEN
    IF SQLERRM IS DISTINCT FROM 'GOV_PROCESOS_ROLLBACK_FIXTURES' THEN RAISE; END IF;
  END;
  FOREACH s IN ARRAY ARRAY['lf_ops','saly'] LOOP
    EXECUTE format('SELECT count(*) FROM %I.procesos',s) INTO n;
    IF n IS DISTINCT FROM 0::bigint THEN RAISE EXCEPTION 'GOV_PROCESOS_RESIDUO %',s; END IF;
    EXECUTE format('SELECT count(*) FROM %I.proceso_versiones',s) INTO n;
    IF n IS DISTINCT FROM 0::bigint THEN RAISE EXCEPTION 'GOV_PROCESOS_RESIDUO_VERSION %',s; END IF;
  END LOOP;
  RAISE NOTICE 'GOV_PROCESOS_LOTE1_ESPEJO_PASS';
END;
$migration$;
