-- #5663 / #5667: tercera instancia autónoma del motor homologado LF/SALY.

-- DDL estático extraído del catálogo del motor SALY; no copia datos empresariales ni depende de SALY al instalar.

-- Configuración y catálogos técnicos propios. RLS y denegación explícita desde el alta.

BEGIN;

SET LOCAL search_path = pg_catalog, public;

SET LOCAL check_function_bodies = false;

CREATE SCHEMA plataforma;

CREATE TABLE plataforma.config_global (
  "scope" text NOT NULL,
  "config_key" text NOT NULL,
  "config_value" text NOT NULL,
  "value_type" text NOT NULL,
  "value_status" text NOT NULL,
  "description" text,
  "valid_from" timestamp with time zone DEFAULT now() NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE plataforma.nucleo_aplicaciones (
  "regla" text NOT NULL,
  "nodo" text NOT NULL,
  "modo" text DEFAULT 'HEREDA'::text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE plataforma.nucleo_autoridades (
  "codigo" text NOT NULL,
  "tipo" text NOT NULL,
  "descripcion" text NOT NULL,
  "estado" text DEFAULT 'VIGENTE'::text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE plataforma.nucleo_casuisticas (
  "familia" text,
  "naturaleza" text NOT NULL,
  "codigo" text NOT NULL,
  "descripcion" text NOT NULL,
  "estado" text DEFAULT 'ACTIVA'::text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "forma" text DEFAULT 'TODAS'::text NOT NULL
);

CREATE TABLE plataforma.nucleo_contrato_campos (
  "familia" text,
  "campo" text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE plataforma.nucleo_contrato_casos (
  "caso" text NOT NULL,
  "puerta" text NOT NULL,
  "descripcion" text NOT NULL,
  "entrada" jsonb NOT NULL,
  "esperado" jsonb NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE plataforma.nucleo_contratos (
  "puerta" text NOT NULL,
  "version" integer NOT NULL,
  "funcion" text NOT NULL,
  "descripcion" text NOT NULL,
  "entrada" jsonb NOT NULL,
  "salida" jsonb NOT NULL,
  "estado" text DEFAULT 'VIGENTE'::text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE plataforma.nucleo_decisiones (
  "id" bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  "regla" text NOT NULL,
  "version" integer NOT NULL,
  "hash_paquete" text NOT NULL,
  "evaluacion_id" bigint NOT NULL,
  "decision" text NOT NULL,
  "autoridad" text NOT NULL,
  "motivo" text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE plataforma.nucleo_deprecaciones (
  "regla" text NOT NULL,
  "version" integer NOT NULL,
  "hash_version" text NOT NULL,
  "autoridad" text NOT NULL,
  "motivo" text NOT NULL,
  "publicada_desde" timestamp with time zone NOT NULL,
  "vigente_hasta" timestamp with time zone NOT NULL
);

CREATE TABLE plataforma.nucleo_errores (
  "codigo" text NOT NULL,
  "puerta" text NOT NULL,
  "significado" text NOT NULL,
  "accion" text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE plataforma.nucleo_evaluaciones (
  "id" bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  "regla" text NOT NULL,
  "version" integer NOT NULL,
  "hash_paquete" text NOT NULL,
  "nota" integer NOT NULL,
  "decision" text NOT NULL,
  "componentes" jsonb NOT NULL,
  "motivos" jsonb NOT NULL,
  "config_usada" jsonb NOT NULL,
  "juicio_id" bigint,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE plataforma.nucleo_familia_vocabulario (
  "familia" text NOT NULL,
  "hecho" text NOT NULL,
  "origen" text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE plataforma.nucleo_familias (
  "codigo" text NOT NULL,
  "dominio" text NOT NULL,
  "origen" text NOT NULL,
  "descripcion" text NOT NULL,
  "estado" text DEFAULT 'EN_FORMACION'::text NOT NULL,
  "min_pruebas" integer DEFAULT 2 NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "tipo" text NOT NULL
);

CREATE TABLE plataforma.nucleo_hechos (
  "codigo" text NOT NULL,
  "campo_id" integer,
  "tipo_dato" text,
  "unidad" text,
  "descripcion" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "tabla_ref" text,
  "columna_ref" text
);

CREATE TABLE plataforma.nucleo_implementaciones (
  "regla" text NOT NULL,
  "version" integer NOT NULL,
  "nodo" text NOT NULL,
  "evidencia_ref" text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE plataforma.nucleo_juicios (
  "id" bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  "regla" text NOT NULL,
  "version" integer NOT NULL,
  "hash_evaluado" text NOT NULL,
  "veredicto" text NOT NULL,
  "calidad" numeric(4,3) NOT NULL,
  "semantica" numeric(4,3) NOT NULL,
  "coherencia" numeric(4,3) NOT NULL,
  "puntajes" jsonb NOT NULL,
  "juez" text NOT NULL,
  "modo" text NOT NULL,
  "revisor_es_productor" boolean NOT NULL,
  "llamadas_modelo" integer NOT NULL,
  "evidencia_ref" text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE plataforma.nucleo_nodos (
  "codigo" text NOT NULL,
  "padre" text,
  "nivel" text NOT NULL,
  "pantalla_id" integer,
  "nota" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE plataforma.nucleo_parametros (
  "scope" text NOT NULL,
  "config_key" text NOT NULL,
  "hecho" text,
  "minimo" numeric,
  "maximo" numeric,
  "dueno" text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE plataforma.nucleo_regla_pruebas (
  "regla" text NOT NULL,
  "version" integer NOT NULL,
  "n" integer NOT NULL,
  "casuistica" text,
  "entrada" jsonb NOT NULL,
  "esperado" jsonb NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE plataforma.nucleo_regla_versiones (
  "regla" text NOT NULL,
  "version" integer NOT NULL,
  "titulo" text NOT NULL,
  "descripcion" text NOT NULL,
  "condicion" jsonb,
  "efecto" text,
  "autoridad" text NOT NULL,
  "publicada_desde" timestamp with time zone,
  "exigible_desde" timestamp with time zone,
  "vigente_hasta" timestamp with time zone,
  "hash" text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "estado" text DEFAULT 'CANDIDATA'::text NOT NULL,
  "impacto" text NOT NULL,
  "origen" jsonb NOT NULL,
  "ficha" jsonb NOT NULL,
  "plazo_dias" integer
);

CREATE TABLE plataforma.nucleo_reglas (
  "codigo" text NOT NULL,
  "clave" text NOT NULL,
  "familia" text NOT NULL,
  "naturaleza" text NOT NULL,
  "estado" text DEFAULT 'CANDIDATA'::text NOT NULL,
  "regla_legacy_id" integer,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "capa_ejecucion" text
);

CREATE TABLE plataforma.nucleo_relaciones (
  "origen" text NOT NULL,
  "destino" text NOT NULL,
  "tipo" text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE plataforma.nucleo_rubrica (
  "codigo" text NOT NULL,
  "dimension" text NOT NULL,
  "criterio" text NOT NULL,
  "estado" text DEFAULT 'ACTIVO'::text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

ALTER TABLE plataforma.config_global ADD CONSTRAINT "config_global_key_nonempty" CHECK ((btrim(config_key) <> ''::text));

ALTER TABLE plataforma.config_global ADD CONSTRAINT "config_global_scope_nonempty" CHECK ((btrim(scope) <> ''::text));

ALTER TABLE plataforma.config_global ADD CONSTRAINT "config_global_status_check" CHECK ((value_status = ANY (ARRAY['FICTICIO'::text, 'REAL'::text])));

ALTER TABLE plataforma.config_global ADD CONSTRAINT "config_global_type_check" CHECK ((value_type = ANY (ARRAY['TEXT'::text, 'INTEGER'::text, 'DECIMAL'::text, 'BOOLEAN'::text, 'JSON'::text, 'EMAIL'::text])));

ALTER TABLE plataforma.config_global ADD CONSTRAINT "config_global_value_nonempty" CHECK ((btrim(config_value) <> ''::text));

ALTER TABLE plataforma.config_global ADD CONSTRAINT "config_global_unique_version" UNIQUE (scope, config_key, valid_from);

ALTER TABLE plataforma.nucleo_aplicaciones ADD CONSTRAINT "nucleo_aplicaciones_modo_valido" CHECK ((modo = ANY (ARRAY['HEREDA'::text, 'FIJA'::text, 'SOLO_AQUI'::text])));

ALTER TABLE plataforma.nucleo_aplicaciones ADD CONSTRAINT "nucleo_aplicaciones_pkey" PRIMARY KEY (regla, nodo);

ALTER TABLE plataforma.nucleo_autoridades ADD CONSTRAINT "nucleo_autoridades_descripcion_minima" CHECK ((length(btrim(descripcion)) >= 10));

ALTER TABLE plataforma.nucleo_autoridades ADD CONSTRAINT "nucleo_autoridades_estado_valido" CHECK ((estado = ANY (ARRAY['VIGENTE'::text, 'REEMPLAZADA'::text, 'RETIRADA'::text])));

ALTER TABLE plataforma.nucleo_autoridades ADD CONSTRAINT "nucleo_autoridades_tipo_valido" CHECK ((tipo = ANY (ARRAY['DECISION_DUENO'::text, 'NORMA'::text, 'POLITICA'::text, 'ANALISIS'::text])));

ALTER TABLE plataforma.nucleo_autoridades ADD CONSTRAINT "nucleo_autoridades_pkey" PRIMARY KEY (codigo);

ALTER TABLE plataforma.nucleo_casuisticas ADD CONSTRAINT "nucleo_casuisticas_codigo" CHECK ((codigo ~ '^[A-Z][A-Z0-9_]{2,60}$'::text));

ALTER TABLE plataforma.nucleo_casuisticas ADD CONSTRAINT "nucleo_casuisticas_descripcion" CHECK ((length(btrim(descripcion)) >= 10));

ALTER TABLE plataforma.nucleo_casuisticas ADD CONSTRAINT "nucleo_casuisticas_estado" CHECK ((estado = ANY (ARRAY['ACTIVA'::text, 'RETIRADA'::text])));

ALTER TABLE plataforma.nucleo_casuisticas ADD CONSTRAINT "nucleo_casuisticas_forma" CHECK ((forma = ANY (ARRAY['TODAS'::text, 'UMBRAL'::text, 'CATEGORICA'::text])));

ALTER TABLE plataforma.nucleo_casuisticas ADD CONSTRAINT "nucleo_casuisticas_naturaleza" CHECK ((naturaleza = ANY (ARRAY['CONDUCTA'::text, 'DEFINICION'::text])));

ALTER TABLE plataforma.nucleo_contrato_campos ADD CONSTRAINT "nucleo_contrato_campo_formato" CHECK ((campo ~ '^[a-z][a-z0-9_]{1,60}$'::text));

ALTER TABLE plataforma.nucleo_contrato_casos ADD CONSTRAINT "nucleo_contrato_casos_puerta" CHECK ((puerta = ANY (ARRAY['LECTURA'::text, 'PROPUESTA'::text])));

ALTER TABLE plataforma.nucleo_contrato_casos ADD CONSTRAINT "nucleo_contrato_casos_pkey" PRIMARY KEY (caso);

ALTER TABLE plataforma.nucleo_contratos ADD CONSTRAINT "nucleo_contratos_descripcion" CHECK ((length(btrim(descripcion)) >= 20));

ALTER TABLE plataforma.nucleo_contratos ADD CONSTRAINT "nucleo_contratos_estado" CHECK ((estado = ANY (ARRAY['VIGENTE'::text, 'REEMPLAZADO'::text])));

ALTER TABLE plataforma.nucleo_contratos ADD CONSTRAINT "nucleo_contratos_pkey" PRIMARY KEY (puerta, version);

ALTER TABLE plataforma.nucleo_decisiones ADD CONSTRAINT "nucleo_decisiones_decision" CHECK ((decision = ANY (ARRAY['APROBAR'::text, 'RECHAZAR'::text])));

ALTER TABLE plataforma.nucleo_decisiones ADD CONSTRAINT "nucleo_decisiones_motivo" CHECK ((length(btrim(motivo)) >= 10));

ALTER TABLE plataforma.nucleo_decisiones ADD CONSTRAINT "nucleo_decisiones_pkey" PRIMARY KEY (id);

ALTER TABLE plataforma.nucleo_deprecaciones ADD CONSTRAINT "nucleo_deprecaciones_check" CHECK ((vigente_hasta >= publicada_desde));

ALTER TABLE plataforma.nucleo_deprecaciones ADD CONSTRAINT "nucleo_deprecaciones_hash_version_check" CHECK ((hash_version ~ '^[0-9a-f]{64}$'::text));

ALTER TABLE plataforma.nucleo_deprecaciones ADD CONSTRAINT "nucleo_deprecaciones_motivo_check" CHECK ((length(btrim(motivo)) >= 10));

ALTER TABLE plataforma.nucleo_deprecaciones ADD CONSTRAINT "nucleo_deprecaciones_pkey" PRIMARY KEY (regla, version);

ALTER TABLE plataforma.nucleo_errores ADD CONSTRAINT "nucleo_errores_codigo" CHECK ((codigo ~ '^NUCLEO_[A-Z_]+$'::text));

ALTER TABLE plataforma.nucleo_errores ADD CONSTRAINT "nucleo_errores_textos" CHECK (((length(btrim(significado)) >= 10) AND (length(btrim(accion)) >= 10)));

ALTER TABLE plataforma.nucleo_errores ADD CONSTRAINT "nucleo_errores_pkey" PRIMARY KEY (codigo);

ALTER TABLE plataforma.nucleo_evaluaciones ADD CONSTRAINT "nucleo_evaluaciones_decision" CHECK ((decision = ANY (ARRAY['AUTO'::text, 'MANUAL'::text, 'DEVUELTA'::text, 'BLOQUEADA'::text])));

ALTER TABLE plataforma.nucleo_evaluaciones ADD CONSTRAINT "nucleo_evaluaciones_pkey" PRIMARY KEY (id);

ALTER TABLE plataforma.nucleo_familia_vocabulario ADD CONSTRAINT "nucleo_familia_vocabulario_origen_valido" CHECK ((origen = ANY (ARRAY['ENTIDAD_CAMPO'::text, 'CURADO'::text, 'COLUMNA_NEGOCIO'::text, 'JUEZ'::text])));

ALTER TABLE plataforma.nucleo_familia_vocabulario ADD CONSTRAINT "nucleo_familia_vocabulario_pkey" PRIMARY KEY (familia, hecho);

ALTER TABLE plataforma.nucleo_familias ADD CONSTRAINT "nucleo_familias_codigo_formato" CHECK ((codigo ~ '^[A-Z][A-Z0-9_]{2,62}$'::text));

ALTER TABLE plataforma.nucleo_familias ADD CONSTRAINT "nucleo_familias_descripcion_minima" CHECK ((length(btrim(descripcion)) >= 20));

ALTER TABLE plataforma.nucleo_familias ADD CONSTRAINT "nucleo_familias_dominio_valido" CHECK ((dominio = ANY (ARRAY['CALIDAD'::text, 'NEGOCIO'::text, 'BACKEND'::text])));

ALTER TABLE plataforma.nucleo_familias ADD CONSTRAINT "nucleo_familias_estado_valido" CHECK ((estado = ANY (ARRAY['EN_FORMACION'::text, 'ACTIVA'::text, 'RETIRADA'::text])));

ALTER TABLE plataforma.nucleo_familias ADD CONSTRAINT "nucleo_familias_min_pruebas_positivo" CHECK ((min_pruebas >= 1));

ALTER TABLE plataforma.nucleo_familias ADD CONSTRAINT "nucleo_familias_origen_valido" CHECK ((origen = ANY (ARRAY['IG'::text, 'NUEVA'::text])));

ALTER TABLE plataforma.nucleo_familias ADD CONSTRAINT "nucleo_familias_tipo_valido" CHECK ((tipo = ANY (ARRAY['TECNICA'::text, 'VISUAL'::text, 'NEGOCIO'::text, 'LEGAL'::text])));

ALTER TABLE plataforma.nucleo_familias ADD CONSTRAINT "nucleo_familias_pkey" PRIMARY KEY (codigo);

ALTER TABLE plataforma.nucleo_hechos ADD CONSTRAINT "nucleo_hechos_calculado_completo" CHECK (((campo_id IS NOT NULL) OR (columna_ref IS NOT NULL) OR ((tipo_dato IS NOT NULL) AND (unidad IS NOT NULL) AND (length(btrim(COALESCE(descripcion, ''::text))) >= 10))));

ALTER TABLE plataforma.nucleo_hechos ADD CONSTRAINT "nucleo_hechos_campo_por_id" CHECK (((campo_id IS NULL) OR (codigo = ('CAMPO-'::text || campo_id))));

ALTER TABLE plataforma.nucleo_hechos ADD CONSTRAINT "nucleo_hechos_campo_sin_copia" CHECK (((campo_id IS NULL) OR ((tipo_dato IS NULL) AND (descripcion IS NULL))));

ALTER TABLE plataforma.nucleo_hechos ADD CONSTRAINT "nucleo_hechos_columna_por_ref" CHECK (((columna_ref IS NULL) OR ((codigo = ((('COL-'::text || tabla_ref) || '.'::text) || columna_ref)) AND (tipo_dato IS NULL) AND (descripcion IS NULL))));

ALTER TABLE plataforma.nucleo_hechos ADD CONSTRAINT "nucleo_hechos_origen_unico" CHECK ((((((campo_id IS NOT NULL))::integer + ((columna_ref IS NOT NULL))::integer) <= 1) AND ((tabla_ref IS NULL) = (columna_ref IS NULL))));

ALTER TABLE plataforma.nucleo_hechos ADD CONSTRAINT "nucleo_hechos_unidad_valida" CHECK (((unidad IS NULL) OR (unidad = ANY (ARRAY['veces'::text, 'cantidad'::text, 'segundos'::text, 'minutos'::text, 'horas'::text, 'dias'::text, 'meses'::text, 'milisegundos'::text, 'proporcion'::text, 'soles'::text, 'ninguna'::text]))));

ALTER TABLE plataforma.nucleo_hechos ADD CONSTRAINT "nucleo_hechos_pkey" PRIMARY KEY (codigo);

ALTER TABLE plataforma.nucleo_hechos ADD CONSTRAINT "nucleo_hechos_campo_id_key" UNIQUE (campo_id);

ALTER TABLE plataforma.nucleo_implementaciones ADD CONSTRAINT "nucleo_implementaciones_evidencia" CHECK ((length(btrim(evidencia_ref)) >= 5));

ALTER TABLE plataforma.nucleo_implementaciones ADD CONSTRAINT "nucleo_implementaciones_pkey" PRIMARY KEY (regla, nodo, version);

ALTER TABLE plataforma.nucleo_juicios ADD CONSTRAINT "nucleo_juicios_evidencia" CHECK ((length(btrim(evidencia_ref)) >= 5));

ALTER TABLE plataforma.nucleo_juicios ADD CONSTRAINT "nucleo_juicios_hash" CHECK ((hash_evaluado ~ '^[0-9a-f]{64}$'::text));

ALTER TABLE plataforma.nucleo_juicios ADD CONSTRAINT "nucleo_juicios_llamadas" CHECK ((llamadas_modelo >= 0));

ALTER TABLE plataforma.nucleo_juicios ADD CONSTRAINT "nucleo_juicios_modo" CHECK ((modo = ANY (ARRAY['INDEPENDIENTE'::text, 'CONTEXTO_ACTUAL'::text])));

ALTER TABLE plataforma.nucleo_juicios ADD CONSTRAINT "nucleo_juicios_procedencia_honesta" CHECK (((modo <> 'INDEPENDIENTE'::text) OR ((NOT revisor_es_productor) AND (llamadas_modelo >= 1))));

ALTER TABLE plataforma.nucleo_juicios ADD CONSTRAINT "nucleo_juicios_rango" CHECK (((calidad >= (0)::numeric) AND (calidad <= (1)::numeric) AND ((semantica >= (0)::numeric) AND (semantica <= (1)::numeric)) AND ((coherencia >= (0)::numeric) AND (coherencia <= (1)::numeric))));

ALTER TABLE plataforma.nucleo_juicios ADD CONSTRAINT "nucleo_juicios_veredicto" CHECK ((veredicto = ANY (ARRAY['PASS'::text, 'DEVOLVER'::text])));

ALTER TABLE plataforma.nucleo_juicios ADD CONSTRAINT "nucleo_juicios_pkey" PRIMARY KEY (id);

ALTER TABLE plataforma.nucleo_nodos ADD CONSTRAINT "nucleo_nodos_nivel_valido" CHECK ((nivel = ANY (ARRAY['GLOBAL'::text, 'AMBITO'::text, 'MODULO'::text, 'PANTALLA'::text, 'COMPONENTE'::text])));

ALTER TABLE plataforma.nucleo_nodos ADD CONSTRAINT "nucleo_nodos_pantalla_coherente" CHECK (((nivel = 'PANTALLA'::text) = (pantalla_id IS NOT NULL)));

ALTER TABLE plataforma.nucleo_nodos ADD CONSTRAINT "nucleo_nodos_pantalla_por_id" CHECK (((nivel <> 'PANTALLA'::text) OR (codigo = ('PANTALLA-'::text || pantalla_id))));

ALTER TABLE plataforma.nucleo_nodos ADD CONSTRAINT "nucleo_nodos_raiz_unica" CHECK (((nivel = 'GLOBAL'::text) = (padre IS NULL)));

ALTER TABLE plataforma.nucleo_nodos ADD CONSTRAINT "nucleo_nodos_pkey" PRIMARY KEY (codigo);

ALTER TABLE plataforma.nucleo_nodos ADD CONSTRAINT "nucleo_nodos_pantalla_id_key" UNIQUE (pantalla_id);

ALTER TABLE plataforma.nucleo_parametros ADD CONSTRAINT "nucleo_parametros_rango_valido" CHECK (((minimo IS NULL) OR (maximo IS NULL) OR (minimo <= maximo)));

ALTER TABLE plataforma.nucleo_parametros ADD CONSTRAINT "nucleo_parametros_pkey" PRIMARY KEY (scope, config_key);

ALTER TABLE plataforma.nucleo_regla_pruebas ADD CONSTRAINT "nucleo_regla_pruebas_pkey" PRIMARY KEY (regla, version, n);

ALTER TABLE plataforma.nucleo_regla_versiones ADD CONSTRAINT "nucleo_versiones_descripcion_minima" CHECK ((length(btrim(descripcion)) >= 20));

ALTER TABLE plataforma.nucleo_regla_versiones ADD CONSTRAINT "nucleo_versiones_estado" CHECK ((estado = ANY (ARRAY['CANDIDATA'::text, 'PUBLICADA'::text, 'DESCARTADA'::text])));

ALTER TABLE plataforma.nucleo_regla_versiones ADD CONSTRAINT "nucleo_versiones_exigible_tras_publicacion" CHECK ((exigible_desde >= publicada_desde));

ALTER TABLE plataforma.nucleo_regla_versiones ADD CONSTRAINT "nucleo_versiones_ficha" CHECK ((jsonb_typeof(ficha) = 'object'::text));

ALTER TABLE plataforma.nucleo_regla_versiones ADD CONSTRAINT "nucleo_versiones_impacto" CHECK ((impacto = ANY (ARRAY['NINGUNO'::text, 'REVISAR'::text, 'IMPLEMENTAR'::text])));

ALTER TABLE plataforma.nucleo_regla_versiones ADD CONSTRAINT "nucleo_versiones_intervalo_valido" CHECK (((vigente_hasta IS NULL) OR (vigente_hasta >= publicada_desde)));

ALTER TABLE plataforma.nucleo_regla_versiones ADD CONSTRAINT "nucleo_versiones_origen" CHECK (((jsonb_typeof(origen) = 'object'::text) AND ((origen ->> 'tipo'::text) = ANY (ARRAY['IG'::text, 'CHAT'::text, 'PERSONA'::text, 'MIGRACION'::text])) AND (length(btrim(COALESCE((origen ->> 'ref'::text), ''::text))) >= 3) AND (length(btrim(COALESCE((origen ->> 'solicitante'::text), ''::text))) >= 3)));

ALTER TABLE plataforma.nucleo_regla_versiones ADD CONSTRAINT "nucleo_versiones_plazo" CHECK (((plazo_dias IS NULL) OR (plazo_dias >= 0)));

ALTER TABLE plataforma.nucleo_regla_versiones ADD CONSTRAINT "nucleo_versiones_publicacion" CHECK ((((estado = 'PUBLICADA'::text) = (publicada_desde IS NOT NULL)) AND ((publicada_desde IS NULL) = (exigible_desde IS NULL)) AND ((vigente_hasta IS NULL) OR (estado = 'PUBLICADA'::text))));

ALTER TABLE plataforma.nucleo_regla_versiones ADD CONSTRAINT "nucleo_versiones_version_positiva" CHECK ((version >= 1));

ALTER TABLE plataforma.nucleo_regla_versiones ADD CONSTRAINT "nucleo_regla_versiones_pkey" PRIMARY KEY (regla, version);

ALTER TABLE plataforma.nucleo_reglas ADD CONSTRAINT "nucleo_reglas_capa_ejecucion_valida" CHECK ((capa_ejecucion = ANY (ARRAY['BACKEND'::text, 'FRONTEND'::text, 'AMBOS'::text])));

ALTER TABLE plataforma.nucleo_reglas ADD CONSTRAINT "nucleo_reglas_clave_formato" CHECK ((clave ~ '^[a-z][a-z0-9_]{2,80}$'::text));

ALTER TABLE plataforma.nucleo_reglas ADD CONSTRAINT "nucleo_reglas_codigo_formato" CHECK ((codigo ~ '^[A-Z][A-Z0-9_.-]{2,80}$'::text));

ALTER TABLE plataforma.nucleo_reglas ADD CONSTRAINT "nucleo_reglas_estado_valido" CHECK ((estado = ANY (ARRAY['BORRADOR'::text, 'CANDIDATA'::text, 'VIGENTE'::text, 'DEPRECADA'::text, 'RETIRADA'::text])));

ALTER TABLE plataforma.nucleo_reglas ADD CONSTRAINT "nucleo_reglas_naturaleza_valida" CHECK ((naturaleza = ANY (ARRAY['CONDUCTA'::text, 'DEFINICION'::text])));

ALTER TABLE plataforma.nucleo_reglas ADD CONSTRAINT "nucleo_reglas_pkey" PRIMARY KEY (codigo);

ALTER TABLE plataforma.nucleo_reglas ADD CONSTRAINT "nucleo_reglas_regla_legacy_id_key" UNIQUE (regla_legacy_id);

ALTER TABLE plataforma.nucleo_relaciones ADD CONSTRAINT "nucleo_relaciones_no_reflexiva" CHECK ((origen <> destino));

ALTER TABLE plataforma.nucleo_relaciones ADD CONSTRAINT "nucleo_relaciones_tipo_valido" CHECK ((tipo = ANY (ARRAY['REFINA'::text, 'SOBRESCRIBE'::text, 'DEPENDE'::text, 'CONFLICTA'::text, 'REEMPLAZA'::text])));

ALTER TABLE plataforma.nucleo_relaciones ADD CONSTRAINT "nucleo_relaciones_pkey" PRIMARY KEY (origen, destino, tipo);

ALTER TABLE plataforma.nucleo_rubrica ADD CONSTRAINT "nucleo_rubrica_criterio" CHECK ((length(btrim(criterio)) >= 20));

ALTER TABLE plataforma.nucleo_rubrica ADD CONSTRAINT "nucleo_rubrica_dimension" CHECK ((dimension = ANY (ARRAY['CALIDAD'::text, 'SEMANTICA'::text, 'COHERENCIA'::text])));

ALTER TABLE plataforma.nucleo_rubrica ADD CONSTRAINT "nucleo_rubrica_estado" CHECK ((estado = ANY (ARRAY['ACTIVO'::text, 'RETIRADO'::text])));

ALTER TABLE plataforma.nucleo_rubrica ADD CONSTRAINT "nucleo_rubrica_pkey" PRIMARY KEY (codigo);

ALTER TABLE plataforma.nucleo_aplicaciones ADD CONSTRAINT "nucleo_aplicaciones_nodo_fkey" FOREIGN KEY (nodo) REFERENCES plataforma.nucleo_nodos(codigo);

ALTER TABLE plataforma.nucleo_aplicaciones ADD CONSTRAINT "nucleo_aplicaciones_regla_fkey" FOREIGN KEY (regla) REFERENCES plataforma.nucleo_reglas(codigo);

ALTER TABLE plataforma.nucleo_casuisticas ADD CONSTRAINT "nucleo_casuisticas_familia_fkey" FOREIGN KEY (familia) REFERENCES plataforma.nucleo_familias(codigo);

ALTER TABLE plataforma.nucleo_contrato_campos ADD CONSTRAINT "nucleo_contrato_campos_familia_fkey" FOREIGN KEY (familia) REFERENCES plataforma.nucleo_familias(codigo);

ALTER TABLE plataforma.nucleo_decisiones ADD CONSTRAINT "nucleo_decisiones_autoridad_fkey" FOREIGN KEY (autoridad) REFERENCES plataforma.nucleo_autoridades(codigo);

ALTER TABLE plataforma.nucleo_decisiones ADD CONSTRAINT "nucleo_decisiones_evaluacion_id_fkey" FOREIGN KEY (evaluacion_id) REFERENCES plataforma.nucleo_evaluaciones(id);

ALTER TABLE plataforma.nucleo_decisiones ADD CONSTRAINT "nucleo_decisiones_regla_fkey" FOREIGN KEY (regla) REFERENCES plataforma.nucleo_reglas(codigo) ON DELETE CASCADE;

ALTER TABLE plataforma.nucleo_deprecaciones ADD CONSTRAINT "nucleo_deprecaciones_autoridad_fkey" FOREIGN KEY (autoridad) REFERENCES plataforma.nucleo_autoridades(codigo);

ALTER TABLE plataforma.nucleo_deprecaciones ADD CONSTRAINT "nucleo_deprecaciones_regla_version_fkey" FOREIGN KEY (regla, version) REFERENCES plataforma.nucleo_regla_versiones(regla, version);

ALTER TABLE plataforma.nucleo_evaluaciones ADD CONSTRAINT "nucleo_evaluaciones_juicio_id_fkey" FOREIGN KEY (juicio_id) REFERENCES plataforma.nucleo_juicios(id);

ALTER TABLE plataforma.nucleo_evaluaciones ADD CONSTRAINT "nucleo_evaluaciones_regla_fkey" FOREIGN KEY (regla) REFERENCES plataforma.nucleo_reglas(codigo) ON DELETE CASCADE;

ALTER TABLE plataforma.nucleo_familia_vocabulario ADD CONSTRAINT "nucleo_familia_vocabulario_familia_fkey" FOREIGN KEY (familia) REFERENCES plataforma.nucleo_familias(codigo);

ALTER TABLE plataforma.nucleo_familia_vocabulario ADD CONSTRAINT "nucleo_familia_vocabulario_hecho_fkey" FOREIGN KEY (hecho) REFERENCES plataforma.nucleo_hechos(codigo) ON DELETE CASCADE;

ALTER TABLE plataforma.nucleo_implementaciones ADD CONSTRAINT "nucleo_implementaciones_nodo_fkey" FOREIGN KEY (nodo) REFERENCES plataforma.nucleo_nodos(codigo);

ALTER TABLE plataforma.nucleo_implementaciones ADD CONSTRAINT "nucleo_implementaciones_regla_version_fkey" FOREIGN KEY (regla, version) REFERENCES plataforma.nucleo_regla_versiones(regla, version);

ALTER TABLE plataforma.nucleo_juicios ADD CONSTRAINT "nucleo_juicios_regla_version_fkey" FOREIGN KEY (regla, version) REFERENCES plataforma.nucleo_regla_versiones(regla, version) ON DELETE CASCADE;

ALTER TABLE plataforma.nucleo_nodos ADD CONSTRAINT "nucleo_nodos_padre_fkey" FOREIGN KEY (padre) REFERENCES plataforma.nucleo_nodos(codigo);

ALTER TABLE plataforma.nucleo_parametros ADD CONSTRAINT "nucleo_parametros_hecho_fkey" FOREIGN KEY (hecho) REFERENCES plataforma.nucleo_hechos(codigo);

ALTER TABLE plataforma.nucleo_regla_pruebas ADD CONSTRAINT "nucleo_regla_pruebas_regla_version_fkey" FOREIGN KEY (regla, version) REFERENCES plataforma.nucleo_regla_versiones(regla, version) ON DELETE CASCADE;

ALTER TABLE plataforma.nucleo_regla_versiones ADD CONSTRAINT "nucleo_regla_versiones_regla_fkey" FOREIGN KEY (regla) REFERENCES plataforma.nucleo_reglas(codigo);

ALTER TABLE plataforma.nucleo_reglas ADD CONSTRAINT "nucleo_reglas_familia_fkey" FOREIGN KEY (familia) REFERENCES plataforma.nucleo_familias(codigo);

ALTER TABLE plataforma.nucleo_relaciones ADD CONSTRAINT "nucleo_relaciones_destino_fkey" FOREIGN KEY (destino) REFERENCES plataforma.nucleo_reglas(codigo);

ALTER TABLE plataforma.nucleo_relaciones ADD CONSTRAINT "nucleo_relaciones_origen_fkey" FOREIGN KEY (origen) REFERENCES plataforma.nucleo_reglas(codigo);

ALTER TABLE plataforma.nucleo_hechos ADD CONSTRAINT plataforma_no_campo_legado CHECK(campo_id IS NULL);

ALTER TABLE plataforma.nucleo_reglas ADD CONSTRAINT plataforma_no_regla_legada CHECK(regla_legacy_id IS NULL);

CREATE INDEX nucleo_evaluaciones_regla ON plataforma.nucleo_evaluaciones USING btree (regla, id DESC);

CREATE INDEX nucleo_juicios_regla ON plataforma.nucleo_juicios USING btree (regla, version, id DESC);

CREATE UNIQUE INDEX nucleo_nodos_una_raiz ON plataforma.nucleo_nodos USING btree ((true)) WHERE (nivel = 'GLOBAL'::text);

CREATE UNIQUE INDEX nucleo_contrato_campos_unico ON plataforma.nucleo_contrato_campos USING btree (COALESCE(familia, '*'::text), campo);

CREATE UNIQUE INDEX nucleo_casuisticas_unica ON plataforma.nucleo_casuisticas USING btree (COALESCE(familia, '*'::text), naturaleza, codigo);

CREATE UNIQUE INDEX nucleo_versiones_una_candidata ON plataforma.nucleo_regla_versiones USING btree (regla) WHERE (estado = 'CANDIDATA'::text);

CREATE OR REPLACE FUNCTION plataforma.fn_nucleo_hechos_columna_existe_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
  IF NEW.columna_ref IS NOT NULL AND NOT EXISTS (
       SELECT 1 FROM pg_catalog.pg_attribute
        WHERE attrelid = to_regclass(NEW.tabla_ref) AND attname = NEW.columna_ref AND attnum > 0 AND NOT attisdropped) THEN
    RAISE EXCEPTION 'NUCLEO_HECHO_COLUMNA_INEXISTENTE: %.%', NEW.tabla_ref, NEW.columna_ref;
  END IF;
  RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION plataforma.fn_nucleo_historial_inmutable_v1()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN RAISE EXCEPTION 'NUCLEO_HISTORIAL_INMUTABLE: %', TG_TABLE_NAME; END $function$;

CREATE OR REPLACE FUNCTION plataforma.fn_nucleo_implementaciones_guardia_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
BEGIN
  IF TG_OP <> 'INSERT' THEN RAISE EXCEPTION 'NUCLEO_HISTORIAL_INMUTABLE: nucleo_implementaciones'; END IF;
  IF NOT EXISTS (SELECT 1 FROM nucleo_regla_versiones WHERE regla = NEW.regla AND version = NEW.version AND estado = 'PUBLICADA') THEN
    RAISE EXCEPTION 'NUCLEO_IMPLEMENTACION_VERSION_NO_PUBLICADA: % v%', NEW.regla, NEW.version;
  END IF;
  RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION plataforma.fn_nucleo_nodos_nivel_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
DECLARE v_orden text[] := ARRAY['GLOBAL','AMBITO','MODULO','PANTALLA','COMPONENTE']; v_padre text;
BEGIN
  IF NEW.padre IS NOT NULL THEN
    SELECT nivel INTO v_padre FROM plataforma.nucleo_nodos WHERE codigo = NEW.padre;
    IF array_position(v_orden, NEW.nivel) <= array_position(v_orden, v_padre) THEN
      RAISE EXCEPTION 'NUCLEO_NODO_NIVEL_INVALIDO: % (%) no puede colgar de % (%)', NEW.codigo, NEW.nivel, NEW.padre, v_padre;
    END IF;
  END IF;
  IF TG_OP = 'UPDATE' AND EXISTS (
       SELECT 1 FROM plataforma.nucleo_nodos h
        WHERE h.padre = NEW.codigo
          AND array_position(v_orden, h.nivel) <= array_position(v_orden, NEW.nivel)) THEN
    RAISE EXCEPTION 'NUCLEO_NODO_NIVEL_INVALIDO: cambiar % a % deja hijos con nivel igual o superior', NEW.codigo, NEW.nivel;
  END IF;
  RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION plataforma.fn_nucleo_parametros_existe_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM plataforma.config_global WHERE scope = NEW.scope AND config_key = NEW.config_key) THEN
    RAISE EXCEPTION 'NUCLEO_PARAMETRO_INEXISTENTE: %.%', NEW.scope, NEW.config_key;
  END IF;
  RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION plataforma.fn_nucleo_pruebas_guardia_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
BEGIN
  IF TG_OP <> 'INSERT' THEN RAISE EXCEPTION 'NUCLEO_PRUEBA_INMUTABLE: %/% n=%', OLD.regla, OLD.version, OLD.n; END IF;
  IF NOT EXISTS (SELECT 1 FROM nucleo_regla_versiones WHERE regla = NEW.regla AND version = NEW.version AND created_at = now()) THEN
    RAISE EXCEPTION 'NUCLEO_PRUEBA_FUERA_DE_VERSION: las pruebas se registran junto con su versión (%/%)', NEW.regla, NEW.version;
  END IF;
  RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION plataforma.fn_nucleo_relaciones_sin_ciclo_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
BEGIN
  IF NEW.tipo IN ('DEPENDE','REEMPLAZA') AND EXISTS (
    WITH RECURSIVE alcanza(r) AS (
      SELECT NEW.destino
      UNION
      SELECT x.destino FROM plataforma.nucleo_relaciones x JOIN alcanza a ON x.origen = a.r WHERE x.tipo = NEW.tipo)
    SELECT 1 FROM alcanza WHERE r = NEW.origen) THEN
    RAISE EXCEPTION 'NUCLEO_RELACION_CICLO: % % % cerraría un ciclo', NEW.origen, NEW.tipo, NEW.destino;
  END IF;
  RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION plataforma.fn_nucleo_versiones_alta_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('plataforma.nucleo_regla_versiones:' || NEW.regla, 0));
  IF NEW.estado IS DISTINCT FROM 'CANDIDATA' OR NEW.publicada_desde IS NOT NULL OR NEW.exigible_desde IS NOT NULL OR NEW.vigente_hasta IS NOT NULL THEN
    RAISE EXCEPTION 'NUCLEO_VERSION_ALTA_INVALIDA: una versión nace CANDIDATA y sin fechas (%)', NEW.regla;
  END IF;
  SELECT COALESCE(max(version), 0) + 1 INTO NEW.version FROM plataforma.nucleo_regla_versiones WHERE regla = NEW.regla;
  NEW.hash := encode(sha256(convert_to(concat_ws('|', NEW.regla, NEW.version, NEW.titulo, NEW.descripcion,
                 NEW.condicion::text, NEW.efecto, NEW.autoridad, NEW.impacto), 'UTF8')), 'hex');
  RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION plataforma.fn_nucleo_versiones_inmutables_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_marca text := COALESCE(current_setting('lf.nucleo_publicando', true), '');
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'NUCLEO_VERSION_INMUTABLE: no se borra la versión % de %', OLD.version, OLD.regla;
  END IF;
  IF ROW(NEW.regla, NEW.version, NEW.titulo, NEW.descripcion, NEW.condicion, NEW.efecto, NEW.autoridad, NEW.hash,
         NEW.impacto, NEW.origen, NEW.ficha, NEW.plazo_dias, NEW.created_at)
     IS DISTINCT FROM
     ROW(OLD.regla, OLD.version, OLD.titulo, OLD.descripcion, OLD.condicion, OLD.efecto, OLD.autoridad, OLD.hash,
         OLD.impacto, OLD.origen, OLD.ficha, OLD.plazo_dias, OLD.created_at) THEN
    RAISE EXCEPTION 'NUCLEO_VERSION_INMUTABLE: la versión % de % no se modifica; cree una versión nueva', OLD.version, OLD.regla;
  END IF;
  IF v_marca NOT LIKE OLD.regla || ':%' THEN
    RAISE EXCEPTION 'NUCLEO_VERSION_TRANSICION_FUERA_DE_RUTA: % v% solo cambia de estado por promoción o descarte', OLD.regla, OLD.version;
  END IF;
  IF (OLD.estado = 'CANDIDATA' AND NEW.estado = 'PUBLICADA' AND OLD.publicada_desde IS NULL AND NEW.vigente_hasta IS NULL)
     OR (OLD.estado = 'CANDIDATA' AND NEW.estado = 'DESCARTADA' AND NEW.publicada_desde IS NULL)
     OR (OLD.estado = 'PUBLICADA' AND NEW.estado = 'PUBLICADA' AND OLD.vigente_hasta IS NULL AND NEW.vigente_hasta IS NOT NULL
         AND NEW.publicada_desde = OLD.publicada_desde AND NEW.exigible_desde = OLD.exigible_desde) THEN
    RETURN NEW;
  END IF;
  RAISE EXCEPTION 'NUCLEO_VERSION_TRANSICION_INVALIDA: % v% de % a %', OLD.regla, OLD.version, OLD.estado, NEW.estado;
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_autotest_alcance_inverso_v1()
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma', 'public'
AS $function$
DECLARE
 p jsonb; r jsonb; c jsonb; raiz text; before_count integer;
BEGIN
 BEGIN
  PERFORM nucleo_autotest_datos_v1();
  SELECT codigo INTO raiz FROM nucleo_nodos WHERE nivel='GLOBAL';
  p := jsonb_build_object('codigo','ZZT-I1','clave','zzt_inverso','titulo','Regla de prueba de alcance',
    'descripcion','Condición de prueba de alcance del núcleo', 'familia','ZZT_FAM','naturaleza','CONDUCTA',
    'autoridad','ZZT-Q','dueno','PRUEBA','alcance','ZZT-MOD-1','modo','HEREDA','clase','PANTALLA',
    'efecto','BLOQUEAR','impacto','IMPLEMENTAR','origen',jsonb_build_object('tipo','CHAT','ref','autotest-inverso','solicitante','autotest'),
    'condicion',jsonb_build_object('op','>=','izq',jsonb_build_object('hecho','zzt_intentos'),'der',jsonb_build_object('param','ZZT.MAX_INTENTOS')),
    'pruebas',jsonb_build_array(jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
    jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false)));
  -- I1 no evidence: no narrowing.
  r := nucleo_regla_proponer_v1(p||jsonb_build_object('codigo','ZZT-IP','alcance','ZZT-AMB'),false);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'accion'='SUGERIR_BAJAR') THEN RAISE EXCEPTION 'F2_INV_I1_NO_EVIDENCE'; END IF;
  -- I2 a candidate is not authoritative evidence.
  r:=nucleo_regla_proponer_v1(p);
  IF r->>'resultado' <> 'CANDIDATA' THEN RAISE EXCEPTION 'F2_INV_FIXTURE %',r; END IF;
  r:=nucleo_regla_proponer_v1(p||jsonb_build_object('codigo','ZZT-IP','alcance','ZZT-AMB'),false);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'accion'='SUGERIR_BAJAR') THEN RAISE EXCEPTION 'F2_INV_I2_CANDIDATE'; END IF;
  -- Publish fixture using same transactional route as existing suite.
  PERFORM set_config('lf.nucleo_publicando','ZZT-I1:1',true);
  UPDATE nucleo_reglas SET estado='VIGENTE' WHERE codigo='ZZT-I1';
  UPDATE nucleo_regla_versiones SET estado='PUBLICADA',publicada_desde=now(),exigible_desde=now() WHERE regla='ZZT-I1' AND version=1;
  PERFORM set_config('lf.nucleo_publicando','',true);
  -- I3 broad scope produces exact nonblocking control and persisted evidence.
  SELECT count(*) INTO before_count FROM nucleo_reglas;
  r:=nucleo_regla_proponer_v1(p||jsonb_build_object('codigo','ZZT-IP','alcance','ZZT-AMB'),false);
  SELECT x INTO c FROM jsonb_array_elements(r->'controles') x WHERE x->>'accion'='SUGERIR_BAJAR';
  IF c IS NULL OR c->>'n'<>'11' OR c->>'alcance_sugerido'<>'ZZT-MOD-1' OR (c->>'bloqueante')::boolean IS NOT FALSE OR (c->>'ok')::boolean IS NOT FALSE
     OR c->'evidencia' IS DISTINCT FROM '[{"regla":"ZZT-I1","nodo":"ZZT-MOD-1","version":1,"modo":"HEREDA"}]'::jsonb
     OR r->>'resultado'<>'EVALUADA_SIN_ESCRIBIR' THEN RAISE EXCEPTION 'F2_INV_I3_EXPECTED_SUGGESTION %',r; END IF;
  -- I4 dry-run has no writes; no contradictory upward suggestion.
  IF (SELECT count(*) FROM nucleo_reglas)<>before_count OR EXISTS(SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n'='11' AND x->>'control'='Alcance correcto')
     THEN RAISE EXCEPTION 'F2_INV_I4_DRY_RUN'; END IF;
  -- I5 same scope or SOLO_AQUI cannot trigger narrowing.
  r:=nucleo_regla_proponer_v1(p||jsonb_build_object('codigo','ZZT-IP'),false);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'accion'='SUGERIR_BAJAR') THEN RAISE EXCEPTION 'F2_INV_I5_SAME'; END IF;
  r:=nucleo_regla_proponer_v1(p||jsonb_build_object('codigo','ZZT-IP','alcance','ZZT-AMB','modo','SOLO_AQUI'),false);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'accion'='SUGERIR_BAJAR') THEN RAISE EXCEPTION 'F2_INV_I5_SOLO'; END IF;
  -- I6 different effect cannot be evidence.
  r:=nucleo_regla_proponer_v1(p||jsonb_build_object('codigo','ZZT-IP','alcance','ZZT-AMB','efecto','PERMITIR'),false);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'accion'='SUGERIR_BAJAR') THEN RAISE EXCEPTION 'F2_INV_I6_EFFECT'; END IF;
  -- I7 suggestion does not change even an accepted candidate application.
  r:=nucleo_regla_proponer_v1(p||jsonb_build_object('codigo','ZZT-IA','alcance','ZZT-AMB'));
  IF r->>'resultado'<>'CANDIDATA' OR NOT EXISTS(SELECT 1 FROM nucleo_aplicaciones WHERE regla='ZZT-IA' AND nodo='ZZT-AMB') OR
     EXISTS(SELECT 1 FROM nucleo_aplicaciones WHERE regla='ZZT-IA' AND nodo<>'ZZT-AMB') THEN RAISE EXCEPTION 'F2_INV_I7_NO_MOVE %',r; END IF;
  -- I8 evidence in two modules gives their common scope, not an arbitrary leaf.
  r:=nucleo_regla_proponer_v1(p||jsonb_build_object('codigo','ZZT-I2','alcance','ZZT-MOD-2'));
  IF r->>'resultado'<>'CANDIDATA' THEN RAISE EXCEPTION 'F2_INV_FIXTURE2 %',r; END IF;
  PERFORM set_config('lf.nucleo_publicando','ZZT-I2:1',true);
  UPDATE nucleo_reglas SET estado='VIGENTE' WHERE codigo='ZZT-I2';
  UPDATE nucleo_regla_versiones SET estado='PUBLICADA',publicada_desde=now(),exigible_desde=now() WHERE regla='ZZT-I2' AND version=1;
  PERFORM set_config('lf.nucleo_publicando','',true);
  r:=nucleo_regla_proponer_v1(p||jsonb_build_object('codigo','ZZT-IP','alcance',raiz,'clase','TRANSVERSAL'),false);
  SELECT x INTO c FROM jsonb_array_elements(r->'controles') x WHERE x->>'accion'='SUGERIR_BAJAR';
  IF c IS NULL OR c->>'alcance_sugerido'<>'ZZT-AMB' OR jsonb_array_length(c->'evidencia')<>2 THEN RAISE EXCEPTION 'F2_INV_I8_COMMON %',r; END IF;
  -- I9 evidence spanning proposal's distinct branches: do not suggest one.
  r:=nucleo_regla_proponer_v1(p||jsonb_build_object('codigo','ZZT-IP','alcance','ZZT-AMB'),false);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'accion'='SUGERIR_BAJAR') THEN RAISE EXCEPTION 'F2_INV_I9_COVERED'; END IF;
  -- I10 evidence not confined to one eligible subtree, no suggestion.
  r:=nucleo_regla_proponer_v1(p||jsonb_build_object('codigo','ZZT-I3','alcance','ZZT-BACK','clase','BACKEND'));
  IF r->>'resultado'<>'CANDIDATA' THEN RAISE EXCEPTION 'F2_INV_FIXTURE3 %',r; END IF;
  PERFORM set_config('lf.nucleo_publicando','ZZT-I3:1',true);
  UPDATE nucleo_reglas SET estado='VIGENTE' WHERE codigo='ZZT-I3';
  UPDATE nucleo_regla_versiones SET estado='PUBLICADA',publicada_desde=now(),exigible_desde=now() WHERE regla='ZZT-I3' AND version=1;
  PERFORM set_config('lf.nucleo_publicando','',true);
  r:=nucleo_regla_proponer_v1(p||jsonb_build_object('codigo','ZZT-IP','alcance',raiz,'clase','TRANSVERSAL'),false);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'accion'='SUGERIR_BAJAR') THEN RAISE EXCEPTION 'F2_INV_I10_OUTSIDE'; END IF;
  RAISE EXCEPTION 'F2_INV_ROLLBACK_OK';
 EXCEPTION WHEN others THEN
  IF SQLERRM<>'F2_INV_ROLLBACK_OK' THEN RAISE; END IF;
 END;
 IF EXISTS(SELECT 1 FROM nucleo_reglas WHERE codigo IN ('ZZT-I1','ZZT-I2','ZZT-I3','ZZT-IA')) THEN RAISE EXCEPTION 'F2_INV_ROLLBACK_LEAK'; END IF;
 RETURN 'ALCANCE_INVERSO 10/10';
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_autotest_calculo_v1()
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma', 'public'
AS $function$
DECLARE
  k record; v_res jsonb; v_err text; v_n integer := 0; r jsonb; v_txt text;
  m jsonb := '{"param":"ZZT.MONTO_BASE"}'; dec jsonb := '{"param":"ZZT.DECIMALES"}'; tres jsonb := '{"param":"ZZT.MAX_INTENTOS"}';
  items jsonb := '[{"monto":10.5},{"monto":4.25},{"monto":0.25}]';
  base jsonb;
BEGIN
  BEGIN
    PERFORM plataforma.nucleo_autotest_datos_v1();
    -- K1-K4 evaluación: resultado esperado o código de error esperado
    FOR k IN SELECT * FROM (VALUES
      ('K1 suma de dos parámetros',   jsonb_build_object('op','+','izq',tres,'der',tres), '{}'::jsonb, '6'::jsonb, NULL::text),
      ('K1 resta',                    jsonb_build_object('op','-','izq',m,'der',tres), '{}', '97.555', NULL),
      ('K1 producto',                 jsonb_build_object('op','*','izq',tres,'der',dec), '{}', '6', NULL),
      ('K1 división',                 jsonb_build_object('op','/','izq',tres,'der',tres), '{}', '1', NULL),
      ('K1 máximo',                   jsonb_build_object('op','max','izq',tres,'der',dec), '{}', '3', NULL),
      ('K1 mínimo',                   jsonb_build_object('op','min','izq',tres,'der',dec), '{}', '2', NULL),
      ('K1 hecho relativo al param',  jsonb_build_object('op','+','izq','{"hecho":"zzt_monto"}'::jsonb,'der',tres), jsonb_build_object('zzt_monto','{"param":"ZZT.MONTO_BASE","mas":1}'::jsonb), '104.555', NULL),
      ('K2 suma de un campo',         jsonb_build_object('op','suma','lista','{"hecho":"zzt_items"}'::jsonb,'campo','monto'), jsonb_build_object('zzt_items',items), '15', NULL),
      ('K2 suma de lista simple',     jsonb_build_object('op','suma','lista','{"hecho":"zzt_items"}'::jsonb), jsonb_build_object('zzt_items','[1.5,2.5]'::jsonb), '4', NULL),
      ('K2 suma de lista vacía',      jsonb_build_object('op','suma','lista','{"hecho":"zzt_items"}'::jsonb,'campo','monto'), jsonb_build_object('zzt_items','[]'::jsonb), '0', NULL),
      ('K3 redondeo piso',            jsonb_build_object('op','redondeo','modo','piso','izq',m,'decimales',dec), '{}', '100.55', NULL),
      ('K3 redondeo techo',           jsonb_build_object('op','redondeo','modo','techo','izq',m,'decimales',dec), '{}', '100.56', NULL),
      ('K3 redondeo normal',          jsonb_build_object('op','redondeo','modo','normal','izq',m,'decimales',dec), '{}', '100.56', NULL),
      ('K3 cálculo dentro de una comparación', jsonb_build_object('op','>','izq',jsonb_build_object('op','suma','lista','{"hecho":"zzt_items"}'::jsonb,'campo','monto'),'der',m), jsonb_build_object('zzt_items',items), 'false', NULL),
      ('K4 división entre cero',      jsonb_build_object('op','/','izq',tres,'der',jsonb_build_object('op','-','izq',tres,'der',tres)), '{}', NULL, 'NUCLEO_EVAL_DIVISION_CERO'),
      ('K4 lista que no es lista',    jsonb_build_object('op','suma','lista','{"hecho":"zzt_items"}'::jsonb), jsonb_build_object('zzt_items','{"monto":1}'::jsonb), NULL, 'NUCLEO_EVAL_LISTA_INVALIDA'),
      ('K4 elemento sin el campo',    jsonb_build_object('op','suma','lista','{"hecho":"zzt_items"}'::jsonb,'campo','monto'), jsonb_build_object('zzt_items','[{"otro":1}]'::jsonb), NULL, 'NUCLEO_EVAL_NO_NUMERICO'),
      ('K4 operando de texto',        jsonb_build_object('op','+','izq',tres,'der','{"lit":"tres"}'::jsonb), '{}', NULL, 'NUCLEO_EVAL_NO_NUMERICO'),
      ('K4 decimales negativos',      jsonb_build_object('op','redondeo','modo','piso','izq',m,'decimales',jsonb_build_object('op','-','izq',dec,'der',tres)), '{}', NULL, 'NUCLEO_EVAL_DECIMALES_INVALIDOS'),
      ('K4 decimales no enteros',     jsonb_build_object('op','redondeo','modo','piso','izq',m,'decimales',jsonb_build_object('op','/','izq',dec,'der',tres)), '{}', NULL, 'NUCLEO_EVAL_DECIMALES_INVALIDOS'),
      ('K4 redondeo de un texto',     jsonb_build_object('op','redondeo','modo','piso','izq','{"lit":"x"}'::jsonb,'decimales',dec), '{}', NULL, 'NUCLEO_EVAL_NO_NUMERICO'),
      ('K4 operador inventado',       '{"op":"potencia","izq":{"lit":1},"der":{"lit":1}}'::jsonb, '{}', NULL, 'NUCLEO_EVAL_OPERADOR_INVALIDO')
    ) t(caso, cond, entrada, esperado, error) LOOP
      v_res := NULL; v_err := NULL;
      BEGIN v_res := plataforma.nucleo_eval_v1(k.cond, k.entrada); EXCEPTION WHEN others THEN v_err := SQLERRM; END;
      IF k.error IS NULL AND (v_err IS NOT NULL OR v_res IS DISTINCT FROM k.esperado) THEN
        RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: % obtuvo % (error %)', k.caso, v_res, v_err;
      END IF;
      IF k.error IS NOT NULL AND (v_err IS NULL OR split_part(v_err, ':', 1) <> k.error) THEN
        RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: % debía fallar con % y obtuvo % / %', k.caso, k.error, v_res, v_err;
      END IF;
      v_n := v_n + 1;
    END LOOP;
    -- K5 forma: rechaza cálculos mal escritos y acepta los bien escritos
    FOR k IN SELECT * FROM (VALUES
      ('K5 suma sin lista',        '{"op":"suma","campo":"monto"}'::jsonb, false),
      ('K5 suma con campo vacío',  '{"op":"suma","lista":{"hecho":"zzt_items"},"campo":""}'::jsonb, false),
      ('K5 suma con campo número', '{"op":"suma","lista":{"hecho":"zzt_items"},"campo":1}'::jsonb, false),
      ('K5 redondeo sin modo',     '{"op":"redondeo","izq":{"hecho":"zzt_monto"},"decimales":{"param":"ZZT.DECIMALES"}}'::jsonb, false),
      ('K5 redondeo modo raro',    '{"op":"redondeo","modo":"banquero","izq":{"hecho":"zzt_monto"},"decimales":{"param":"ZZT.DECIMALES"}}'::jsonb, false),
      ('K5 redondeo sin decimales','{"op":"redondeo","modo":"piso","izq":{"hecho":"zzt_monto"}}'::jsonb, false),
      ('K5 operador inventado',    '{"op":"potencia","izq":{"hecho":"zzt_monto"},"der":{"param":"ZZT.DECIMALES"}}'::jsonb, false),
      ('K5 resta sin der',         '{"op":"-","izq":{"hecho":"zzt_monto"}}'::jsonb, false),
      ('K5 suma bien escrita',     '{"op":"suma","lista":{"hecho":"zzt_items"},"campo":"monto"}'::jsonb, true),
      ('K5 redondeo bien escrito', '{"op":"redondeo","modo":"techo","izq":{"op":"*","izq":{"hecho":"zzt_monto"},"der":{"param":"ZZT.MAX_INTENTOS"}},"decimales":{"param":"ZZT.DECIMALES"}}'::jsonb, true)
    ) t(caso, cond, valida) LOOP
      IF (plataforma.nucleo_condicion_problema_v1(k.cond) IS NULL) IS DISTINCT FROM k.valida THEN
        RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: % (problema: %)', k.caso, plataforma.nucleo_condicion_problema_v1(k.cond);
      END IF;
      v_n := v_n + 1;
    END LOOP;
    -- K6 puerta: una regla de definición con efecto CALCULAR entra como candidata
    base := jsonb_build_object('codigo','ZZT-K-1','clave','zzt_k_uno','titulo','Total redondeado de prueba',
      'descripcion','Calcula el total de los montos de la lista redondeado hacia abajo a los decimales configurados',
      'familia','ZZT_FAM','naturaleza','DEFINICION','autoridad','ZZT-Q','dueno','PRUEBA','alcance','ZZT-BACK','modo','HEREDA',
      'clase','BACKEND','efecto','CALCULAR','impacto','IMPLEMENTAR','origen',jsonb_build_object('tipo','CHAT','ref','autotest-calculo','solicitante','autotest'),
      'condicion', jsonb_build_object('op','redondeo','modo','piso','izq',jsonb_build_object('op','suma','lista','{"hecho":"zzt_items"}'::jsonb,'campo','monto'),'decimales',dec),
      'pruebas', jsonb_build_array(
        jsonb_build_object('entrada',jsonb_build_object('zzt_items','[{"monto":10.555},{"monto":4.25}]'::jsonb),'esperado',14.80),
        jsonb_build_object('entrada',jsonb_build_object('zzt_items','[]'::jsonb),'esperado',0)));
    r := plataforma.nucleo_regla_proponer_v1(base, false);
    SELECT string_agg(x->>'control' || ': ' || (x->>'detalle'), '; ') INTO v_txt FROM jsonb_array_elements(r->'controles') x
     WHERE (x->>'ok')::boolean IS NOT TRUE AND (x->>'bloqueante')::boolean;
    IF v_txt IS NOT NULL THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K6 regla de cálculo rechazada: %', v_txt; END IF;
    v_n := v_n + 1;
    -- K7 decimales fijos en el redondeo se detectan como dato fijo
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('condicion', jsonb_set(base->'condicion', '{decimales}', '{"lit":2}')), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'control' = 'Sin datos fijos' AND (x->>'ok')::boolean IS NOT TRUE) THEN
      RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K7 decimales fijos no detectados';
    END IF;
    v_n := v_n + 1;
    -- K8 un dato fuera del vocabulario dentro de la lista se detecta
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('condicion', jsonb_set(base->'condicion', '{izq,lista}', '{"hecho":"zzt_inactividad"}')), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'control' = 'Datos dentro del vocabulario' AND (x->>'ok')::boolean IS NOT TRUE) THEN
      RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K8 dato fuera de vocabulario en la lista no detectado';
    END IF;
    v_n := v_n + 1;
    -- K9 una regla de cálculo con efecto de conducta se rechaza
    r := plataforma.nucleo_regla_proponer_v1(base || '{"efecto":"BLOQUEAR"}', false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'control' = 'Efecto coherente con la naturaleza' AND (x->>'ok')::boolean IS NOT TRUE) THEN
      RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K9 efecto incoherente aceptado';
    END IF;
    v_n := v_n + 1;
    RAISE EXCEPTION 'NUCLEO_AUTOTEST_OK';
  EXCEPTION WHEN others THEN
    IF SQLERRM <> 'NUCLEO_AUTOTEST_OK' THEN RAISE; END IF;
  END;
  RETURN 'CALCULO ' || v_n || '/' || v_n;
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_autotest_cambio_v1()
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma', 'public'
AS $function$
DECLARE
  base jsonb; r jsonb; e jsonb; ok boolean; pts jsonb; jui jsonb; n integer; t text;
  hoja text := 'ZZT-MOD-1';
  hoja2 text := 'ZZT-MOD-2';
BEGIN
  BEGIN
    PERFORM plataforma.nucleo_autotest_datos_v1();
    SELECT jsonb_object_agg(codigo, jsonb_build_object('puntaje', 1)) INTO pts FROM plataforma.nucleo_rubrica WHERE estado = 'ACTIVO';
    jui := jsonb_build_object('veredicto','PASS','juez','AUTOTEST','modo','CONTEXTO_ACTUAL','revisor_es_productor',true,
                              'llamadas_modelo',0,'evidencia_ref','autotest bloque E','puntajes',pts);
    base := jsonb_build_object(
      'codigo','ZZT-CB-1','clave','zzt_cb_reenvios','titulo','Bloqueo por reenvíos de OTP',
      'descripcion','Bloquea el reenvío de OTP al alcanzar el máximo de reenvíos configurado',
      'familia','ZZT_FAM','naturaleza','CONDUCTA','autoridad','ZZT-Q','dueno','LF_GOVERNANCE',
      'alcance','ZZT-AMB','modo','HEREDA','clase','PANTALLA','efecto','BLOQUEAR','impacto','IMPLEMENTAR','plazo_dias',10,
      'origen', jsonb_build_object('tipo','IG','ref','EXEC-AUTOTEST-E','solicitante','autotest'),
      'condicion', jsonb_build_object('op','>=','izq',jsonb_build_object('hecho','zzt_intentos'),'der',jsonb_build_object('param','ZZT.MAX_INTENTOS')),
      'pruebas', jsonb_build_array(
         jsonb_build_object('casuistica','EN_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
         jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false),
         jsonb_build_object('casuistica','SOBRE_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',1)),'esperado',true)));

    -- K1 sin origen, origen inválido e impacto NINGUNO en una regla nueva: rechazados por el control específico
    r := plataforma.nucleo_regla_proponer_v1(base - 'origen', false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'control' = 'Campos obligatorios' AND x->>'detalle' LIKE '%origen%')
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K1 sin origen (%)', r; END IF;
    r := plataforma.nucleo_regla_proponer_v1(base || '{"origen":{"tipo":"OTRO","ref":"EXEC-VALIDA","solicitante":"autotest"}}', false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'control' = 'Origen del cambio' AND (x->>'ok')::boolean = false)
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K1b tipo de origen inválido'; END IF;
    r := plataforma.nucleo_regla_proponer_v1(base || '{"origen":{"tipo":"IG","ref":"x","solicitante":"autotest"}}', false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'control' = 'Origen del cambio' AND (x->>'ok')::boolean = false)
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K1b2 referencia de origen vacía'; END IF;
    r := plataforma.nucleo_regla_proponer_v1(base || '{"impacto":"NINGUNO"}', false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'control' = 'Impacto declarado' AND (x->>'ok')::boolean = false)
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K1c impacto NINGUNO en regla nueva'; END IF;

    -- K2 alta: versión 1 CANDIDATA sin fechas, con origen guardado; el resolvedor no la ve
    r := plataforma.nucleo_regla_proponer_v1(base);
    IF r->>'resultado' <> 'CANDIDATA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K2 alta (%)', r; END IF;
    IF (SELECT estado || '|' || COALESCE(publicada_desde::text,'-') || '|' || (origen->>'ref') || '|' || impacto FROM plataforma.nucleo_regla_versiones WHERE regla = 'ZZT-CB-1' AND version = 1)
       IS DISTINCT FROM 'CANDIDATA|-|EXEC-AUTOTEST-E|IMPLEMENTAR' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K2 versión guardada'; END IF;
    -- K2b una versión no puede nacer publicada
    ok := false;
    BEGIN INSERT INTO plataforma.nucleo_regla_versiones (regla, titulo, descripcion, condicion, efecto, autoridad, impacto, origen, ficha, estado, publicada_desde, exigible_desde)
          SELECT regla, titulo, descripcion, condicion, efecto, autoridad, impacto, origen, ficha, 'PUBLICADA', now(), now() FROM plataforma.nucleo_regla_versiones WHERE regla = 'ZZT-CB-1' AND version = 1;
    EXCEPTION WHEN others THEN ok := SQLERRM LIKE 'NUCLEO_VERSION_ALTA_INVALIDA%'; END;
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K2b versión nacida publicada'; END IF;
    -- K3 publicar sin promoción: rechazado; cambio de estado directo: rechazado
    ok := false;
    BEGIN PERFORM plataforma.nucleo_version_publicar_v1('ZZT-CB-1', 1); EXCEPTION WHEN others THEN ok := SQLERRM LIKE 'NUCLEO_PUBLICAR_SIN_PROMOCION%'; END;
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K3 publicar sin promoción'; END IF;
    ok := false;
    BEGIN UPDATE plataforma.nucleo_regla_versiones SET estado = 'PUBLICADA', publicada_desde = now(), exigible_desde = now() WHERE regla = 'ZZT-CB-1';
    EXCEPTION WHEN others THEN ok := SQLERRM LIKE 'NUCLEO_VERSION_TRANSICION_FUERA_DE_RUTA%'; END;
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K3b publicación directa'; END IF;
    -- K4 juicio y promoción: PUBLICADA, regla VIGENTE, exigible a los 10 días pedidos; el resolvedor la ve en una hoja
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-CB-1', false);
    PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-CB-1','hash_evaluado',e->>'hash_paquete'));
    e := plataforma.nucleo_regla_promover_v1('ZZT-CB-1');
    IF e->>'resultado' IS DISTINCT FROM 'PROMOVIDA_AUTO'
       OR (SELECT estado || '|' || (exigible_desde - publicada_desde)::text FROM plataforma.nucleo_regla_versiones WHERE regla = 'ZZT-CB-1' AND version = 1) IS DISTINCT FROM 'PUBLICADA|10 days'
       OR (SELECT estado FROM plataforma.nucleo_reglas WHERE codigo = 'ZZT-CB-1') IS DISTINCT FROM 'VIGENTE'
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K4 promoción (%)', e; END IF;
    IF (SELECT version FROM plataforma.nucleo_reglas_efectivas_v1(hoja) WHERE regla = 'ZZT-CB-1') IS DISTINCT FROM 1 THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K4 resolvedor v1'; END IF;

    -- K5 cambio sin cambios, cambio de identidad y cambio de alcance: rechazados
    r := plataforma.nucleo_regla_proponer_v1(base || '{"tipo":"CAMBIO"}', false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'detalle' LIKE 'SIN_CAMBIOS%') THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K5 sin cambios (%)', r; END IF;
    r := plataforma.nucleo_regla_proponer_v1(base || '{"tipo":"CAMBIO","clave":"zzt_cb_otra","descripcion":"Bloquea el reenvío de OTP con otra clave distinta a la original"}', false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '0' AND (x->>'ok')::boolean = false) THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K5b cambio de identidad'; END IF;
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('tipo','CAMBIO','alcance',hoja,'descripcion','Bloquea el reenvío de OTP solo en esta pantalla concreta del flujo'), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '0' AND (x->>'ok')::boolean = false) THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K5c cambio de alcance'; END IF;
    -- K6 cambio válido: v2 CANDIDATA; la regla sigue VIGENTE con v1 en efecto
    r := plataforma.nucleo_regla_proponer_v1(base || '{"tipo":"CAMBIO","descripcion":"Bloquea el reenvío de OTP al alcanzar el máximo de reenvíos; aplica a SMS y correo","origen":{"tipo":"CHAT","ref":"chat-autotest-e","solicitante":"autotest"}}');
    IF r->>'resultado' <> 'CANDIDATA' OR (r->>'version')::int IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K6 cambio (%)', r; END IF;
    IF (SELECT version FROM plataforma.nucleo_reglas_efectivas_v1(hoja) WHERE regla = 'ZZT-CB-1') IS DISTINCT FROM 1
       OR (SELECT estado FROM plataforma.nucleo_reglas WHERE codigo = 'ZZT-CB-1') IS DISTINCT FROM 'VIGENTE'
       OR (SELECT count(*) FROM plataforma.nucleo_regla_pruebas WHERE regla = 'ZZT-CB-1' AND version = 2) <> 3
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K6 la candidata entró en efecto o sin pruebas'; END IF;
    -- K7 segundo cambio con una candidata abierta: rechazado
    r := plataforma.nucleo_regla_proponer_v1(base || '{"tipo":"CAMBIO","descripcion":"Otro cambio mientras la versión dos sigue abierta en revisión"}', false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '0' AND (x->>'ok')::boolean = false AND x->>'detalle' LIKE '%candidata%')
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K7 dos candidatas'; END IF;

    -- K8 implementación de v1 en una hoja; v2 publicada: la hoja queda EN_PLAZO y pasa a DESFASADO tras el plazo
    INSERT INTO plataforma.nucleo_implementaciones (regla, version, nodo, evidencia_ref) VALUES ('ZZT-CB-1', 1, hoja, 'PR autotest v1');
    ok := false;
    BEGIN INSERT INTO plataforma.nucleo_implementaciones (regla, version, nodo, evidencia_ref) VALUES ('ZZT-CB-1', 2, hoja, 'PR autotest v2 antes de tiempo');
    EXCEPTION WHEN others THEN ok := SQLERRM LIKE 'NUCLEO_IMPLEMENTACION_VERSION_NO_PUBLICADA%'; END;
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K8 implementación de candidata'; END IF;
    IF (SELECT estado FROM plataforma.nucleo_cola_trabajo_v1(hoja) WHERE regla = 'ZZT-CB-1') IS DISTINCT FROM 'AL_DIA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K8 al día con v1'; END IF;
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-CB-1', false);
    PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-CB-1','hash_evaluado',e->>'hash_paquete'));
    e := plataforma.nucleo_regla_promover_v1('ZZT-CB-1');
    IF e->>'resultado' IS DISTINCT FROM 'PROMOVIDA_AUTO' OR (e->>'version')::int <> 2 THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K8 promover v2 (%)', e; END IF;
    IF (SELECT string_agg(version::text, ',') FROM plataforma.nucleo_reglas_efectivas_v1(hoja) WHERE regla = 'ZZT-CB-1') IS DISTINCT FROM '2'
       OR (SELECT vigente_hasta IS NOT NULL FROM plataforma.nucleo_regla_versiones WHERE regla = 'ZZT-CB-1' AND version = 1) IS NOT TRUE
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K8 v2 en efecto y v1 cerrada'; END IF;
    SELECT estado INTO t FROM plataforma.nucleo_cola_trabajo_v1(hoja) WHERE regla = 'ZZT-CB-1';
    IF t IS DISTINCT FROM 'EN_PLAZO' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K8 en plazo (%)', t; END IF;
    SELECT estado INTO t FROM plataforma.nucleo_cola_trabajo_v1(hoja, now() + interval '11 days') WHERE regla = 'ZZT-CB-1';
    IF t IS DISTINCT FROM 'DESFASADO' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K8 desfasado tras el plazo (%)', t; END IF;
    -- K9 otra hoja sin ninguna implementación: debe la versión vigente y hoy está en plazo
    SELECT estado INTO t FROM plataforma.nucleo_cola_trabajo_v1(hoja2) WHERE regla = 'ZZT-CB-1';
    IF t IS DISTINCT FROM 'EN_PLAZO' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K9 hoja sin implementar hoy (%)', t; END IF;
    -- K10 implementar v2: AL_DIA
    INSERT INTO plataforma.nucleo_implementaciones (regla, version, nodo, evidencia_ref) VALUES ('ZZT-CB-1', 2, hoja, 'PR autotest v2');
    SELECT estado INTO t FROM plataforma.nucleo_cola_trabajo_v1(hoja, now() + interval '11 days') WHERE regla = 'ZZT-CB-1';
    IF t IS DISTINCT FROM 'AL_DIA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K10 al día con v2 (%)', t; END IF;
    -- K11 v3 sin impacto (aclaración de texto): exigible de inmediato y la hoja sigue AL_DIA
    r := plataforma.nucleo_regla_proponer_v1(base || '{"tipo":"CAMBIO","impacto":"NINGUNO","titulo":"Bloqueo por reenvíos de código OTP","descripcion":"Bloquea el reenvío de OTP al alcanzar el máximo de reenvíos; aplica a SMS y correo"}');
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-CB-1', false);
    PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-CB-1','hash_evaluado',e->>'hash_paquete'));
    e := plataforma.nucleo_regla_promover_v1('ZZT-CB-1');
    IF (SELECT exigible_desde = publicada_desde FROM plataforma.nucleo_regla_versiones WHERE regla = 'ZZT-CB-1' AND version = 3) IS NOT TRUE
       OR (SELECT estado FROM plataforma.nucleo_cola_trabajo_v1(hoja, now() + interval '11 days') WHERE regla = 'ZZT-CB-1') IS DISTINCT FROM 'AL_DIA'
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K11 aclaración sin impacto (%)', e; END IF;
    -- K12 inmutabilidad: contenido de una versión publicada y descartada → publicada no se pueden cambiar
    ok := false;
    BEGIN PERFORM set_config('lf.nucleo_publicando', 'ZZT-CB-1:1', true);
          UPDATE plataforma.nucleo_regla_versiones SET titulo = 'Cambiado' WHERE regla = 'ZZT-CB-1' AND version = 1;
    EXCEPTION WHEN others THEN ok := SQLERRM LIKE 'NUCLEO_VERSION_INMUTABLE%'; END;
    PERFORM set_config('lf.nucleo_publicando', '', true);
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K12 contenido modificable'; END IF;
    -- K13 descarte: la candidata se descarta con autoridad y motivo; luego se acepta un cambio nuevo
    r := plataforma.nucleo_regla_proponer_v1(base || '{"tipo":"CAMBIO","descripcion":"Bloquea el reenvío de OTP al alcanzar el máximo de reenvíos; cambio que se descartará"}');
    ok := false;
    BEGIN PERFORM plataforma.nucleo_version_descartar_v1('ZZT-CB-1', 'ZZT-Q', 'corto'); EXCEPTION WHEN others THEN ok := SQLERRM LIKE 'NUCLEO_DESCARTE_SIN_MOTIVO%'; END;
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K13 descarte sin motivo'; END IF;
    PERFORM plataforma.nucleo_version_descartar_v1('ZZT-CB-1', 'ZZT-Q', 'Se reemplaza por otro cambio con mejor redacción');
    IF plataforma.nucleo_regla_evaluar_v1('ZZT-CB-1', false)->>'decision' IS DISTINCT FROM 'NO_APLICA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K13a evaluar sin candidata'; END IF;
    ok := false;
    BEGIN PERFORM set_config('lf.nucleo_publicando', 'ZZT-CB-1:4', true);
          UPDATE plataforma.nucleo_regla_versiones SET estado = 'PUBLICADA', publicada_desde = now(), exigible_desde = now() WHERE regla = 'ZZT-CB-1' AND version = 4;
    EXCEPTION WHEN others THEN ok := SQLERRM LIKE 'NUCLEO_VERSION_TRANSICION_INVALIDA%'; END;
    PERFORM set_config('lf.nucleo_publicando', '', true);
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K13b descartada a publicada'; END IF;
    r := plataforma.nucleo_regla_proponer_v1(base || '{"tipo":"CAMBIO","descripcion":"Bloquea el reenvío de OTP al alcanzar el máximo de reenvíos; redacción final aprobada"}', false);
    IF r->>'resultado' <> 'EVALUADA_SIN_ESCRIBIR' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K13c cambio tras descarte (%)', r; END IF;
    IF (SELECT estado FROM plataforma.nucleo_reglas WHERE codigo = 'ZZT-CB-1') IS DISTINCT FROM 'VIGENTE' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K13d descarte cambió la regla vigente'; END IF;

    -- K14 revalidación: un campo nuevo en el contrato y un parámetro de muestra aparecen; al quitarlos, desaparecen
    IF EXISTS (SELECT 1 FROM plataforma.nucleo_revalidacion_v1() WHERE regla = 'ZZT-CB-1') THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K14 revalidación con regla sana'; END IF;
    INSERT INTO plataforma.nucleo_contrato_campos (familia, campo) VALUES ('ZZT_FAM', 'zzt_campo_nuevo');
    IF NOT EXISTS (SELECT 1 FROM plataforma.nucleo_revalidacion_v1() WHERE regla = 'ZZT-CB-1' AND motivo = 'CONTRATO' AND detalle LIKE '%zzt_campo_nuevo%')
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K14 contrato nuevo no detectado'; END IF;
    DELETE FROM plataforma.nucleo_contrato_campos WHERE campo = 'zzt_campo_nuevo';
    UPDATE plataforma.config_global SET value_status = 'FICTICIO' WHERE scope = 'ZZT' AND config_key = 'MAX_INTENTOS'
       AND valid_from = (SELECT max(valid_from) FROM plataforma.config_global WHERE scope = 'ZZT' AND config_key = 'MAX_INTENTOS' AND valid_from <= now());
    IF NOT EXISTS (SELECT 1 FROM plataforma.nucleo_revalidacion_v1() WHERE regla = 'ZZT-CB-1' AND motivo = 'PARAMETRO')
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K14b parámetro de muestra no detectado'; END IF;
    UPDATE plataforma.config_global SET value_status = 'REAL' WHERE scope = 'ZZT' AND config_key = 'MAX_INTENTOS' AND value_status = 'FICTICIO';
    IF EXISTS (SELECT 1 FROM plataforma.nucleo_revalidacion_v1() WHERE regla = 'ZZT-CB-1') THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K14c revalidación no se limpia'; END IF;
    -- K15 una regla con solo una candidata descartada queda RETIRADA
    r := plataforma.nucleo_regla_proponer_v1(base || '{"codigo":"ZZT-CB-2","clave":"zzt_cb_dos"}');
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-CB-2', false);
    PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-CB-2','hash_evaluado',e->>'hash_paquete','veredicto','DEVOLVER'));
    PERFORM plataforma.nucleo_regla_evaluar_v1('ZZT-CB-2', true);
    IF NOT EXISTS (SELECT 1 FROM plataforma.v_nucleo_cola_remediacion WHERE regla = 'ZZT-CB-2') THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K15 devuelta fuera de la cola'; END IF;
    PERFORM plataforma.nucleo_version_descartar_v1('ZZT-CB-2', 'ZZT-Q', 'Se descarta la regla antes de publicarse');
    IF EXISTS (SELECT 1 FROM plataforma.v_nucleo_cola_remediacion WHERE regla = 'ZZT-CB-2') THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K15b descartada sigue en la cola'; END IF;
    IF (SELECT estado FROM plataforma.nucleo_reglas WHERE codigo = 'ZZT-CB-2') IS DISTINCT FROM 'RETIRADA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: K15 retirada'; END IF;

    RAISE EXCEPTION 'NUCLEO_AUTOTEST_OK';
  EXCEPTION WHEN others THEN
    IF SQLERRM <> 'NUCLEO_AUTOTEST_OK' THEN RAISE; END IF;
  END;
  RETURN 'CAMBIO 16/16';
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_autotest_contrato_v1()
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma', 'public'
AS $function$
DECLARE v_txt text; v_n integer;
BEGIN
  SELECT string_agg(DISTINCT m[1], ', ') INTO v_txt
    FROM pg_proc p, regexp_matches(p.prosrc, 'RAISE EXCEPTION ''(NUCLEO_[A-Z_]+)', 'g') m
   WHERE p.pronamespace = 'plataforma'::regnamespace AND (p.proname LIKE 'nucleo%' OR p.proname LIKE 'fn_nucleo%')
     AND p.proname NOT LIKE 'nucleo_autotest%' AND p.proname <> 'nucleo_contrato_verificar_v1'
     AND NOT EXISTS (SELECT 1 FROM plataforma.nucleo_errores e WHERE e.codigo = m[1]);
  IF v_txt IS NOT NULL THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: T1 códigos sin catalogar: %', v_txt; END IF;
  SELECT string_agg(e.codigo, ', ') INTO v_txt FROM plataforma.nucleo_errores e
   WHERE NOT EXISTS (SELECT 1 FROM pg_proc p WHERE p.pronamespace = 'plataforma'::regnamespace
                      AND (p.proname LIKE 'nucleo%' OR p.proname LIKE 'fn_nucleo%') AND p.proname NOT LIKE 'nucleo_autotest%'
                      AND p.prosrc LIKE '%RAISE EXCEPTION ''' || e.codigo || '%');
  IF v_txt IS NOT NULL THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: T2 códigos catalogados que ya no se lanzan: %', v_txt; END IF;
  SELECT string_agg(caso || ' obtuvo ' || obtenido::text, '; '), count(*) INTO v_txt, v_n FROM plataforma.nucleo_contrato_verificar_v1() WHERE ok IS NOT TRUE;
  IF v_txt IS NOT NULL THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: T3 casos de contrato que fallan: %', v_txt; END IF;
  SELECT count(*) INTO v_n FROM plataforma.nucleo_contrato_verificar_v1();
  IF v_n <> (SELECT count(*) FROM plataforma.nucleo_contrato_casos) OR v_n < 12 THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: T4 casos no ejecutados (%)', v_n; END IF;
  RETURN 'CONTRATO 4/4 (' || v_n || ' casos)';
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_autotest_datos_v1()
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma', 'public'
AS $function$
DECLARE v_raiz text := (SELECT codigo FROM plataforma.nucleo_nodos WHERE nivel = 'GLOBAL');
BEGIN
  IF v_raiz IS NULL THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_SIN_RAIZ'; END IF;
  INSERT INTO plataforma.nucleo_familias (codigo, dominio, origen, descripcion, estado, min_pruebas, tipo) VALUES
    ('ZZT_FAM','BACKEND','NUEVA','Familia de prueba del núcleo (autotest)','ACTIVA',2,'TECNICA'),
    ('ZZT_FAM_MANUAL','BACKEND','NUEVA','Familia de prueba que siempre pide decisión humana (autotest)','ACTIVA',2,'TECNICA');
  INSERT INTO plataforma.nucleo_hechos (codigo, tipo_dato, unidad, descripcion) VALUES
    ('zzt_intentos','integer','veces','Intentos de prueba del núcleo (autotest)'),
    ('zzt_inactividad','integer','segundos','Inactividad de prueba del núcleo (autotest)');
  INSERT INTO plataforma.nucleo_familia_vocabulario (familia, hecho, origen) VALUES
    ('ZZT_FAM','zzt_intentos','CURADO'), ('ZZT_FAM_MANUAL','zzt_inactividad','CURADO');
  INSERT INTO plataforma.config_global (scope, config_key, config_value, value_type, value_status, description) VALUES
    ('ZZT','MAX_INTENTOS','3','INTEGER','REAL','Parámetro de prueba del núcleo (autotest)'),
    ('ZZT','INACTIVIDAD_MAX','900','INTEGER','REAL','Parámetro de prueba del núcleo (autotest)');
  INSERT INTO plataforma.nucleo_autoridades (codigo, tipo, descripcion) VALUES ('ZZT-Q','POLITICA','Autoridad de prueba del núcleo (autotest)');
  INSERT INTO plataforma.nucleo_nodos (codigo, padre, nivel) VALUES
    ('ZZT-AMB', v_raiz, 'AMBITO'), ('ZZT-BACK', v_raiz, 'AMBITO'), ('ZZT-MOD-1', 'ZZT-AMB', 'MODULO'), ('ZZT-MOD-2', 'ZZT-AMB', 'MODULO');
  UPDATE plataforma.config_global g SET config_value = (g.config_value::jsonb || to_jsonb(x.extra))::text
    FROM (VALUES ('AMBITOS_PANTALLA','ZZT-AMB'), ('AMBITOS_BACKEND','ZZT-BACK')) x(clave, extra)
   WHERE g.scope = 'NUCLEO' AND g.config_key = x.clave
     AND g.valid_from = (SELECT max(valid_from) FROM plataforma.config_global WHERE scope = 'NUCLEO' AND config_key = x.clave AND valid_from <= now());
  UPDATE plataforma.config_global g SET config_value = (g.config_value::jsonb || '["ZZT_FAM_MANUAL"]')::text
   WHERE g.scope = 'NUCLEO_EVAL' AND g.config_key = 'FAMILIAS_SIEMPRE_MANUAL'
     AND g.valid_from = (SELECT max(valid_from) FROM plataforma.config_global WHERE scope = 'NUCLEO_EVAL' AND config_key = 'FAMILIAS_SIEMPRE_MANUAL' AND valid_from <= now());
  -- Datos de prueba para operaciones de cálculo
  INSERT INTO plataforma.nucleo_hechos (codigo, tipo_dato, unidad, descripcion) VALUES
    ('zzt_monto','decimal','soles','Monto de prueba del núcleo (autotest de cálculo)'),
    ('zzt_items','json','ninguna','Lista de montos de prueba del núcleo (autotest de cálculo)'),
    ('zzt_activo','boolean','ninguna','Indicador de prueba del núcleo (autotest de profundidad)');
  INSERT INTO plataforma.nucleo_familia_vocabulario (familia, hecho, origen) VALUES
    ('ZZT_FAM','zzt_monto','CURADO'), ('ZZT_FAM','zzt_items','CURADO'), ('ZZT_FAM','zzt_activo','CURADO');
  INSERT INTO plataforma.config_global (scope, config_key, config_value, value_type, value_status, description) VALUES
    ('ZZT','MONTO_BASE','100.555','DECIMAL','REAL','Monto de prueba del núcleo (autotest de cálculo)'),
    ('ZZT','DECIMALES','2','INTEGER','REAL','Decimales de prueba del núcleo (autotest de cálculo)');
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_autotest_evaluacion_v1()
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma', 'public'
AS $function$
DECLARE
  base jsonb; r jsonb; e jsonb; h text; ok boolean; pts jsonb; pts_bajo jsonb; jui jsonb;
  hoja text := 'ZZT-MOD-1';
BEGIN
  BEGIN
    PERFORM plataforma.nucleo_autotest_datos_v1();
    SELECT jsonb_object_agg(codigo, jsonb_build_object('puntaje', 1)) INTO pts FROM plataforma.nucleo_rubrica WHERE estado = 'ACTIVO';
    pts_bajo := pts || jsonb_build_object('CAL_CLARIDAD', jsonb_build_object('puntaje',0.5,'observacion','El título no dice qué se bloquea'),
                                          'CAL_ACCIONABLE', jsonb_build_object('puntaje',0.7,'observacion','No dice qué ve el usuario al bloquearse'),
                                          'SEM_NO_DUPLICA', jsonb_build_object('puntaje',0.8,'observacion','Parecida a otra regla de reintentos'));
    jui := jsonb_build_object('veredicto','PASS','juez','AUTOTEST','modo','CONTEXTO_ACTUAL','revisor_es_productor',true,
                              'llamadas_modelo',0,'evidencia_ref','autotest bloque D');
    base := jsonb_build_object(
      'codigo','ZZT-EV-1','clave','zzt_ev_envios','titulo','Bloqueo por envíos de OTP',
      'descripcion','Bloquea el envío de OTP al alcanzar el máximo de reenvíos configurado',
      'familia','ZZT_FAM','naturaleza','CONDUCTA','autoridad','ZZT-Q','dueno','LF_GOVERNANCE',
      'alcance','ZZT-AMB','modo','HEREDA','clase','PANTALLA','efecto','BLOQUEAR','origen', jsonb_build_object('tipo','CHAT','ref','autotest-nucleo','solicitante','autotest'),'impacto','IMPLEMENTAR',
      'condicion', jsonb_build_object('op','>=','izq',jsonb_build_object('hecho','zzt_intentos'),'der',jsonb_build_object('param','ZZT.MAX_INTENTOS')),
      'pruebas', jsonb_build_array(
         jsonb_build_object('casuistica','EN_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
         jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false),
         jsonb_build_object('casuistica','SOBRE_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',1)),'esperado',true)));

    -- E1 sin juicio: BLOQUEADA, pruebas guardadas con su casuística
    r := plataforma.nucleo_regla_proponer_v1(base);
    IF r->>'resultado' <> 'CANDIDATA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E1 propuesta (%)', r; END IF;
    IF (SELECT string_agg(casuistica, ',' ORDER BY n) FROM plataforma.nucleo_regla_pruebas WHERE regla = 'ZZT-EV-1') IS DISTINCT FROM 'EN_EL_LIMITE,BAJO_EL_LIMITE,SOBRE_EL_LIMITE'
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E1 pruebas no guardadas'; END IF;
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-1');
    IF e->>'decision' IS DISTINCT FROM 'BLOQUEADA' OR NOT (e->'motivos' @> '[{"dimension":"JUICIO"}]') THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E1 sin juicio (%)', e; END IF;
    h := e->>'hash_paquete';

    -- E2 juicio con otro hash: rechazado
    ok := false;
    BEGIN PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-EV-1','hash_evaluado',repeat('a',64),'puntajes',pts));
    EXCEPTION WHEN others THEN ok := SQLERRM LIKE 'NUCLEO_JUICIO_HASH_DISTINTO%'; END;
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E2 hash distinto aceptado'; END IF;
    -- E3 rúbrica incompleta y puntaje bajo sin observación
    ok := false;
    BEGIN PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-EV-1','hash_evaluado',h,'puntajes',pts - 'COH_EFECTO'));
    EXCEPTION WHEN others THEN ok := SQLERRM LIKE 'NUCLEO_JUICIO_RUBRICA_INCOMPLETA%COH_EFECTO%'; END;
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E3 rúbrica incompleta aceptada'; END IF;
    ok := false;
    BEGIN PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-EV-1','hash_evaluado',h,'puntajes',pts || '{"CAL_ALCANCE":{"puntaje":0.9}}'));
    EXCEPTION WHEN others THEN ok := SQLERRM LIKE 'NUCLEO_JUICIO_RUBRICA_INCOMPLETA%CAL_ALCANCE%'; END;
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E3b puntaje bajo sin observación aceptado'; END IF;
    -- E4 PASS con dimensión bajo el umbral: incoherente
    ok := false;
    BEGIN PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-EV-1','hash_evaluado',h,'puntajes',pts_bajo));
    EXCEPTION WHEN others THEN ok := SQLERRM LIKE 'NUCLEO_JUICIO_VEREDICTO_INCOHERENTE%'; END;
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E4 PASS incoherente aceptado'; END IF;
    -- E5 procedencia: INDEPENDIENTE no puede ser el productor ni tener cero llamadas
    ok := false;
    BEGIN PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-EV-1','hash_evaluado',h,'puntajes',pts,'modo','INDEPENDIENTE'));
    EXCEPTION WHEN check_violation THEN ok := SQLERRM LIKE '%procedencia_honesta%'; END;
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E5 independencia sin prueba aceptada'; END IF;

    -- E6 juicio completo: AUTO con nota 100 y pasa a VIGENTE
    PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-EV-1','hash_evaluado',h,'puntajes',pts));
    e := plataforma.nucleo_regla_promover_v1('ZZT-EV-1');
    IF e->>'resultado' IS DISTINCT FROM 'PROMOVIDA_AUTO' OR (e->>'nota')::int IS DISTINCT FROM 100
       OR (SELECT estado FROM plataforma.nucleo_reglas WHERE codigo = 'ZZT-EV-1') IS DISTINCT FROM 'VIGENTE'
       OR (SELECT estado FROM plataforma.nucleo_regla_versiones WHERE regla = 'ZZT-EV-1' AND version = 1) IS DISTINCT FROM 'PUBLICADA'
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E6 auto (%)', e; END IF;
    IF (SELECT count(*) FROM plataforma.nucleo_evaluaciones WHERE regla = 'ZZT-EV-1') <> 2 THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E6 historial'; END IF;

    -- E7 poca profundidad y calidad media: MANUAL con motivos; sin decisión queda pendiente
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-2','clave','zzt_ev_dos','pruebas', (base->'pruebas') - 2));
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-2', false);
    PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-EV-2','hash_evaluado',e->>'hash_paquete','puntajes',
      pts || jsonb_build_object('CAL_CLARIDAD', jsonb_build_object('puntaje',0.8,'observacion','El título podría nombrar el canal de envío'),
                                'CAL_ACCIONABLE', jsonb_build_object('puntaje',0.8,'observacion','No dice qué mensaje ve el usuario'),
                                'SEM_NO_DUPLICA', jsonb_build_object('puntaje',0.8,'observacion','Revisar si se solapa con otra regla de reenvíos'),
                                'SEM_NO_CONTRADICE', jsonb_build_object('puntaje',0.8,'observacion','Confirmar que no choca con el límite de intentos'))));
    e := plataforma.nucleo_regla_promover_v1('ZZT-EV-2');
    IF e->>'resultado' IS DISTINCT FROM 'PENDIENTE_DECISION' OR e->>'decision' <> 'MANUAL'
       OR NOT (e->'motivos' @> '[{"dimension":"PROFUNDIDAD"}]') OR position('SOBRE_EL_LIMITE' IN e::text) = 0
       OR NOT (e->'motivos' @> '[{"dimension":"NOTA"}]')
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E7 manual (%)', e; END IF;
    -- E8 el dueño rechaza: queda en la cola de remediación; luego aprueba: VIGENTE y sale de la cola
    e := plataforma.nucleo_regla_promover_v1('ZZT-EV-2', '{"decision":"RECHAZAR","autoridad":"ZZT-Q","motivo":"Falta la prueba sobre el límite"}');
    IF e->>'resultado' IS DISTINCT FROM 'RECHAZADA_POR_DUENO' OR NOT EXISTS (SELECT 1 FROM plataforma.v_nucleo_cola_remediacion WHERE regla = 'ZZT-EV-2' AND origen = 'DECISION_DUENO')
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E8 rechazo (%)', e; END IF;
    e := plataforma.nucleo_regla_promover_v1('ZZT-EV-2', '{"decision":"APROBAR","autoridad":"ZZT-Q","motivo":"Aceptada con la cobertura actual"}');
    IF e->>'resultado' IS DISTINCT FROM 'PROMOVIDA_MANUAL' OR EXISTS (SELECT 1 FROM plataforma.v_nucleo_cola_remediacion WHERE regla = 'ZZT-EV-2')
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E8 aprobación (%)', e; END IF;
    -- E9 autoridad no vigente en la decisión
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-3','clave','zzt_ev_tres','pruebas', (base->'pruebas') - 2));
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-3', false);
    PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-EV-3','hash_evaluado',e->>'hash_paquete','puntajes',
      pts || jsonb_build_object('CAL_CLARIDAD', jsonb_build_object('puntaje',0.8,'observacion','El título podría nombrar el canal de envío'),
                                'CAL_ACCIONABLE', jsonb_build_object('puntaje',0.8,'observacion','No dice qué mensaje ve el usuario'),
                                'SEM_NO_DUPLICA', jsonb_build_object('puntaje',0.8,'observacion','Revisar si se solapa con otra regla de reenvíos'),
                                'SEM_NO_CONTRADICE', jsonb_build_object('puntaje',0.8,'observacion','Confirmar que no choca con el límite de intentos'))));
    INSERT INTO plataforma.nucleo_autoridades (codigo, tipo, descripcion, estado) VALUES ('ZZT-AUT-D','POLITICA','Autoridad de prueba retirada','RETIRADA');
    ok := false;
    BEGIN PERFORM plataforma.nucleo_regla_promover_v1('ZZT-EV-3', '{"decision":"APROBAR","autoridad":"ZZT-AUT-D","motivo":"Aprobación con autoridad retirada"}');
    EXCEPTION WHEN others THEN ok := SQLERRM LIKE 'NUCLEO_DECISION_AUTORIDAD_NO_VIGENTE%'; END;
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E9 autoridad retirada aceptada'; END IF;
    -- E10 umbral cambiado solo en configuración: la misma regla pasa a AUTO
    UPDATE plataforma.config_global SET config_value = '80' WHERE scope = 'NUCLEO_EVAL' AND config_key = 'UMBRAL_AUTO';
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-3', false);
    IF e->>'decision' IS DISTINCT FROM 'AUTO' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E10 umbral por configuración (%)', e; END IF;
    UPDATE plataforma.config_global SET config_value = '85' WHERE scope = 'NUCLEO_EVAL' AND config_key = 'UMBRAL_AUTO';
    -- E10b nota bajo el umbral de revisión (cambiado en configuración): DEVUELTA con motivo
    UPDATE plataforma.config_global SET config_value = '90' WHERE scope = 'NUCLEO_EVAL' AND config_key = 'UMBRAL_AUTO';
    UPDATE plataforma.config_global SET config_value = '84' WHERE scope = 'NUCLEO_EVAL' AND config_key = 'UMBRAL_MANUAL';
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-3', false);
    IF e->>'decision' IS DISTINCT FROM 'DEVUELTA' OR position('bajo el umbral de revisión 84' IN e::text) = 0 THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E10b umbral de revisión (%)', e; END IF;
    UPDATE plataforma.config_global SET config_value = '85' WHERE scope = 'NUCLEO_EVAL' AND config_key = 'UMBRAL_AUTO';
    UPDATE plataforma.config_global SET config_value = '60' WHERE scope = 'NUCLEO_EVAL' AND config_key = 'UMBRAL_MANUAL';
    -- E11 decisión humana sobre algo que no es MANUAL: rechazada
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-4','clave','zzt_ev_cuatro'));
    ok := false;
    BEGIN PERFORM plataforma.nucleo_regla_promover_v1('ZZT-EV-4', '{"decision":"APROBAR","autoridad":"ZZT-Q","motivo":"Intento de saltar el juicio"}');
    EXCEPTION WHEN others THEN ok := SQLERRM LIKE 'NUCLEO_DECISION_NO_APLICA%'; END;
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E11 decisión sobre BLOQUEADA aceptada'; END IF;
    -- E12 juicio atado al hash: una prueba agregada después invalida el juicio
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-4', false);
    PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-EV-4','hash_evaluado',e->>'hash_paquete','puntajes',pts));
    INSERT INTO plataforma.nucleo_regla_pruebas (regla, version, n, casuistica, entrada, esperado)
    VALUES ('ZZT-EV-4', 1, 9, 'EN_EL_LIMITE', jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')), 'true');
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-4', false);
    IF e->>'decision' IS DISTINCT FROM 'BLOQUEADA' OR position('rejuzgarse' IN e::text) = 0 THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E12 hash (%)', e; END IF;
    -- E13 juez devuelve: DEVUELTA y en la cola con sus observaciones
    PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-EV-4','hash_evaluado',e->>'hash_paquete','veredicto','DEVOLVER','puntajes',pts_bajo));
    e := plataforma.nucleo_regla_promover_v1('ZZT-EV-4');
    IF e->>'resultado' IS DISTINCT FROM 'DEVUELTA' OR (e->'componentes'->>'juicio')::boolean IS NOT FALSE
       OR NOT EXISTS (SELECT 1 FROM plataforma.v_nucleo_cola_remediacion WHERE regla = 'ZZT-EV-4' AND motivos::text LIKE '%qué ve el usuario%')
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E13 devuelta (%)', e; END IF;
    -- E14 pruebas relativas: cambiar el parámetro no rompe las pruebas
    UPDATE plataforma.config_global SET config_value = '7' WHERE scope = 'ZZT' AND config_key = 'MAX_INTENTOS';
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-4', false);
    IF e->'motivos' @> '[{"dimension":"PRUEBAS"}]' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E14 pruebas rotas por cambio de parámetro'; END IF;
    UPDATE plataforma.config_global SET config_value = '3' WHERE scope = 'ZZT' AND config_key = 'MAX_INTENTOS';
    -- E15 prueba que falla con los parámetros vigentes: DEVUELTA
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-5','clave','zzt_ev_cinco'));
    INSERT INTO plataforma.nucleo_regla_pruebas (regla, version, n, casuistica, entrada, esperado)
    VALUES ('ZZT-EV-5', 1, 9, NULL, jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')), 'false');
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-5', false);
    PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-EV-5','hash_evaluado',e->>'hash_paquete','puntajes',pts));
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-5', false);
    IF e->>'decision' IS DISTINCT FROM 'DEVUELTA' OR NOT (e->'motivos' @> '[{"dimension":"PRUEBAS"}]') THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E15 prueba fallida (%)', e; END IF;
    -- E16 parámetro con valor de muestra: BLOQUEADA
    INSERT INTO plataforma.config_global (scope, config_key, config_value, value_type, value_status, description)
    VALUES ('ZZT','EV_MUESTRA','4','INTEGER','FICTICIO','Parámetro de prueba con valor de muestra');
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-6','clave','zzt_ev_seis',
      'condicion', jsonb_build_object('op','>=','izq',jsonb_build_object('hecho','zzt_intentos'),'der',jsonb_build_object('param','ZZT.EV_MUESTRA')),
      'pruebas', jsonb_build_array(
         jsonb_build_object('casuistica','EN_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.EV_MUESTRA')),'esperado',true),
         jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.EV_MUESTRA','mas',-1)),'esperado',false))));
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-6', false);
    PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-EV-6','hash_evaluado',e->>'hash_paquete','puntajes',pts));
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-6', false);
    IF e->>'decision' IS DISTINCT FROM 'BLOQUEADA' OR NOT (e->'motivos' @> '[{"dimension":"VALOR_REAL"}]') THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E16 valor de muestra (%)', e; END IF;
    -- E17 dependencia no vigente: BLOQUEADA; al quedar vigente, deja de bloquear
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-7','clave','zzt_ev_siete','depende','["ZZT-EV-5"]'::jsonb));
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-7', false);
    PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-EV-7','hash_evaluado',e->>'hash_paquete','puntajes',pts));
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-7', false);
    IF e->>'decision' IS DISTINCT FROM 'BLOQUEADA' OR NOT (e->'motivos' @> '[{"dimension":"DEPENDENCIAS"}]') THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E17 dependencia (%)', e; END IF;
    UPDATE plataforma.nucleo_reglas SET estado = 'VIGENTE' WHERE codigo = 'ZZT-EV-5';
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-7', false);
    IF e->>'decision' IS DISTINCT FROM 'AUTO' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E17b dependencia vigente (%)', e; END IF;
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-7', true);
    IF EXISTS (SELECT 1 FROM plataforma.v_nucleo_cola_remediacion WHERE regla = 'ZZT-EV-7') THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E17c regla no devuelta en la cola'; END IF;
    -- E18 familia que siempre requiere decisión humana: MANUAL aunque la nota sea 100
    r := plataforma.nucleo_regla_proponer_v1(jsonb_build_object(
      'codigo','ZZT-EV-8','clave','zzt_ev_sesion','titulo','Cierre de sesión por inactividad',
      'descripcion','La sesión se cierra cuando la inactividad alcanza el tiempo máximo configurado',
      'familia','ZZT_FAM_MANUAL','naturaleza','CONDUCTA','autoridad','ZZT-Q','dueno','LF_GOVERNANCE',
      'alcance','ZZT-AMB','modo','HEREDA','clase','TRANSVERSAL','efecto','BLOQUEAR','origen', jsonb_build_object('tipo','CHAT','ref','autotest-nucleo','solicitante','autotest'),'impacto','IMPLEMENTAR',
      'condicion', jsonb_build_object('op','>=','izq',jsonb_build_object('hecho','zzt_inactividad'),'der',jsonb_build_object('param','ZZT.INACTIVIDAD_MAX')),
      'pruebas', jsonb_build_array(
         jsonb_build_object('casuistica','EN_EL_LIMITE','entrada',jsonb_build_object('zzt_inactividad',jsonb_build_object('param','ZZT.INACTIVIDAD_MAX')),'esperado',true),
         jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_inactividad',jsonb_build_object('param','ZZT.INACTIVIDAD_MAX','mas',-1)),'esperado',false),
         jsonb_build_object('casuistica','SOBRE_EL_LIMITE','entrada',jsonb_build_object('zzt_inactividad',jsonb_build_object('param','ZZT.INACTIVIDAD_MAX','mas',1)),'esperado',true))));
    IF r->>'resultado' <> 'CANDIDATA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E18 propuesta (%)', r; END IF;
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-8', false);
    PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-EV-8','hash_evaluado',e->>'hash_paquete','puntajes',pts));
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-8', false);
    IF e->>'decision' IS DISTINCT FROM 'MANUAL' OR (e->>'nota')::int <> 100 OR NOT (e->'motivos' @> '[{"dimension":"POLITICA"}]')
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E18 siempre manual (%)', e; END IF;
    -- E19 regla FIJA con la misma clave debajo: BLOQUEADA
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-9','clave','zzt_ev_fija','alcance',hoja));
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-10','clave','zzt_ev_fija','modo','FIJA'));
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-10', false);
    PERFORM plataforma.nucleo_juicio_registrar_v1(jui || jsonb_build_object('regla','ZZT-EV-10','hash_evaluado',e->>'hash_paquete','puntajes',pts));
    e := plataforma.nucleo_regla_evaluar_v1('ZZT-EV-10', false);
    IF e->>'decision' IS DISTINCT FROM 'BLOQUEADA' OR NOT (e->'motivos' @> '[{"dimension":"FIJA"}]') THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E19 fija con especializaciones (%)', e; END IF;
    -- E20 casuística desconocida en la propuesta
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-EV-11','clave','zzt_ev_once','pruebas',
      jsonb_set(base->'pruebas', '{0,casuistica}', '"NO_EXISTE"')), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'control' = 'Casuísticas conocidas' AND (x->>'ok')::boolean = false)
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E20 casuística desconocida'; END IF;
    -- E21 historial y pruebas no se modifican
    ok := false;
    BEGIN UPDATE plataforma.nucleo_regla_pruebas SET esperado = 'false' WHERE regla = 'ZZT-EV-1' AND n = 1;
    EXCEPTION WHEN others THEN ok := SQLERRM LIKE 'NUCLEO_PRUEBA_INMUTABLE%'; END;
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E21 prueba modificable'; END IF;
    ok := false;
    BEGIN UPDATE plataforma.nucleo_juicios SET veredicto = 'PASS' WHERE regla = 'ZZT-EV-4';
    EXCEPTION WHEN others THEN ok := SQLERRM LIKE 'NUCLEO_HISTORIAL_INMUTABLE%'; END;
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E21b juicio modificable'; END IF;
    -- E22 pesos que no suman 100: falla cerrado
    UPDATE plataforma.config_global SET config_value = '15' WHERE scope = 'NUCLEO_EVAL' AND config_key = 'PESO_FRESCURA';
    ok := false;
    BEGIN PERFORM plataforma.nucleo_regla_evaluar_v1('ZZT-EV-3', false);
    EXCEPTION WHEN others THEN ok := SQLERRM LIKE 'NUCLEO_EVAL_PESOS_INVALIDOS%'; END;
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: E22 pesos inválidos aceptados'; END IF;

    RAISE EXCEPTION 'NUCLEO_AUTOTEST_OK';
  EXCEPTION WHEN others THEN
    IF SQLERRM <> 'NUCLEO_AUTOTEST_OK' THEN RAISE; END IF;
  END;
  RETURN 'EVALUACION 23/23';
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_autotest_profundidad_v1()
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma', 'public'
AS $function$
DECLARE
  k record; v_n integer := 0; r jsonb; e jsonb; v_prof text; base jsonb;
  tres jsonb := '{"param":"ZZT.MAX_INTENTOS"}';
BEGIN
  BEGIN
    PERFORM plataforma.nucleo_autotest_datos_v1();
    -- D1 forma de la condición
    FOR k IN SELECT * FROM (VALUES
      ('D1 sí/no',                    '{"op":"=","izq":{"hecho":"zzt_activo"},"der":{"lit":true}}'::jsonb, 'CATEGORICA'),
      ('D1 igual a un texto',         '{"op":"!=","izq":{"hecho":"zzt_activo"},"der":{"lit":"X"}}'::jsonb, 'CATEGORICA'),
      ('D1 mayor o igual a parámetro', jsonb_build_object('op','>=','izq','{"hecho":"zzt_intentos"}'::jsonb,'der',tres), 'UMBRAL'),
      ('D1 parámetro a la izquierda', jsonb_build_object('op','<','izq',tres,'der','{"hecho":"zzt_intentos"}'::jsonb), 'UMBRAL'),
      ('D1 cálculo contra parámetro', jsonb_build_object('op','>','izq',jsonb_build_object('op','suma','lista','{"hecho":"zzt_items"}'::jsonb),'der',tres), 'UMBRAL'),
      ('D1 parámetro dentro de un cálculo', jsonb_build_object('op','>','izq','{"hecho":"zzt_intentos"}'::jsonb,'der',jsonb_build_object('op','*','izq',tres,'der',tres)), 'UMBRAL'),
      ('D1 umbral dentro de un y',    jsonb_build_object('op','y','izq','{"op":"=","izq":{"hecho":"zzt_activo"},"der":{"lit":true}}'::jsonb,'der',jsonb_build_object('op','>=','izq','{"hecho":"zzt_intentos"}'::jsonb,'der',tres)), 'UMBRAL'),
      ('D1 igual a un parámetro',     jsonb_build_object('op','=','izq','{"hecho":"zzt_intentos"}'::jsonb,'der',tres), 'CATEGORICA'),
      ('D1 mayor entre dos datos',    '{"op":">","izq":{"hecho":"zzt_intentos"},"der":{"hecho":"zzt_inactividad"}}'::jsonb, 'CATEGORICA')
    ) t(caso, cond, forma) LOOP
      IF plataforma.nucleo_forma_condicion_v1(k.cond) IS DISTINCT FROM k.forma THEN
        RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: % dio % y debía dar %', k.caso, plataforma.nucleo_forma_condicion_v1(k.cond), k.forma;
      END IF;
      v_n := v_n + 1;
    END LOOP;
    -- D2-D4 profundidad exigida según la forma
    base := jsonb_build_object('clave','zzt_prof','titulo','Regla de prueba de profundidad',
      'descripcion','Bloquea cuando el indicador de prueba está activo (autotest de profundidad)',
      'familia','ZZT_FAM','naturaleza','CONDUCTA','autoridad','ZZT-Q','dueno','PRUEBA','alcance','ZZT-AMB','modo','HEREDA',
      'clase','PANTALLA','efecto','BLOQUEAR','impacto','IMPLEMENTAR','origen',jsonb_build_object('tipo','CHAT','ref','autotest-profundidad','solicitante','autotest'),
      'condicion','{"op":"=","izq":{"hecho":"zzt_activo"},"der":{"lit":true}}'::jsonb);
    FOR k IN SELECT * FROM (VALUES
      ('D2 sí/no con ambos lados', 'ZZT-PR-1', base || jsonb_build_object('pruebas', '[{"casuistica":"SE_CUMPLE","entrada":{"zzt_activo":true},"esperado":true},{"casuistica":"NO_SE_CUMPLE","entrada":{"zzt_activo":false},"esperado":false}]'::jsonb), NULL::text, NULL::text),
      ('D3 sí/no sin el lado falso', 'ZZT-PR-2', base || jsonb_build_object('pruebas', '[{"casuistica":"SE_CUMPLE","entrada":{"zzt_activo":true},"esperado":true},{"entrada":{"zzt_activo":true},"esperado":true}]'::jsonb), 'NO_SE_CUMPLE', 'LIMITE'),
      ('D4 umbral solo con sí/no', 'ZZT-PR-3', base || jsonb_build_object(
          'condicion', jsonb_build_object('op','>=','izq','{"hecho":"zzt_intentos"}'::jsonb,'der',tres),
          'pruebas', jsonb_build_array(
             jsonb_build_object('casuistica','SE_CUMPLE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
             jsonb_build_object('casuistica','NO_SE_CUMPLE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false))),
        'BAJO_EL_LIMITE, EN_EL_LIMITE, SOBRE_EL_LIMITE', 'SE_CUMPLE')
      ,('D5 umbral con sus tres límites', 'ZZT-PR-4', base || jsonb_build_object(
          'condicion', jsonb_build_object('op','>=','izq','{"hecho":"zzt_intentos"}'::jsonb,'der',tres),
          'pruebas', jsonb_build_array(
             jsonb_build_object('casuistica','EN_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
             jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false),
             jsonb_build_object('casuistica','SOBRE_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',1)),'esperado',true))),
        NULL, NULL)
    ) t(caso, codigo, payload, falta, no_debe) LOOP
      r := plataforma.nucleo_regla_proponer_v1(k.payload || jsonb_build_object('codigo', k.codigo, 'clave', lower(replace(k.codigo,'-','_'))));
      IF r->>'resultado' <> 'CANDIDATA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: % no entró (%)', k.caso, r; END IF;
      e := plataforma.nucleo_regla_evaluar_v1(k.codigo, false);
      SELECT x->>'detalle' INTO v_prof FROM jsonb_array_elements(e->'motivos') x WHERE x->>'dimension' = 'PROFUNDIDAD';
      IF k.falta IS NULL AND v_prof IS NOT NULL THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: % pide profundidad de más: %', k.caso, v_prof; END IF;
      IF k.falta IS NOT NULL AND (v_prof IS NULL OR position(k.falta IN v_prof) = 0 OR position(k.no_debe IN v_prof) > 0) THEN
        RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: % debía pedir solo % y pidió %', k.caso, k.falta, coalesce(v_prof, 'nada');
      END IF;
      v_n := v_n + 1;
    END LOOP;
    RAISE EXCEPTION 'NUCLEO_AUTOTEST_OK';
  EXCEPTION WHEN others THEN
    IF SQLERRM <> 'NUCLEO_AUTOTEST_OK' THEN RAISE; END IF;
  END;
  RETURN 'PROFUNDIDAD ' || v_n || '/' || v_n;
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_autotest_puerta_v1()
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma', 'public'
AS $function$

DECLARE
  base jsonb; r jsonb; n integer;
  hoja text := 'ZZT-MOD-1';
BEGIN
  BEGIN
    PERFORM plataforma.nucleo_autotest_datos_v1();
    base := jsonb_build_object(
      'codigo','ZZT-OTP-1','clave','zzt_otp_envios','titulo','Bloqueo por envíos de OTP',
      'descripcion','Bloquea el envío de OTP al alcanzar el máximo de envíos en la ventana vigente',
      'familia','ZZT_FAM','naturaleza','CONDUCTA','autoridad','ZZT-Q','dueno','LF_GOVERNANCE',
      'alcance','ZZT-AMB','modo','HEREDA','clase','PANTALLA','efecto','BLOQUEAR','origen', jsonb_build_object('tipo','CHAT','ref','autotest-nucleo','solicitante','autotest'),'impacto','IMPLEMENTAR',
      'condicion', jsonb_build_object('op','>=','izq',jsonb_build_object('hecho','zzt_intentos'),'der',jsonb_build_object('param','ZZT.MAX_INTENTOS')),
      'pruebas', jsonb_build_array(
         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false)));

    -- C1 regla correcta: CANDIDATA y escrita
    r := plataforma.nucleo_regla_proponer_v1(base);
    IF r->>'resultado' <> 'CANDIDATA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C1 correcta (%)', r; END IF;
    IF NOT EXISTS (SELECT 1 FROM plataforma.nucleo_regla_versiones WHERE regla = 'ZZT-OTP-1') THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C1 sin versión'; END IF;
    -- C2 código repetido
    r := plataforma.nucleo_regla_proponer_v1(base);
    IF r->>'resultado' <> 'RECHAZADA' OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '0' AND (x->>'ok')::boolean = false)
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C2 código repetido'; END IF;
    -- C3 duplicado en el mismo alcance
    r := plataforma.nucleo_regla_proponer_v1(base || '{"codigo":"ZZT-OTP-2"}');
    IF r->>'clasificacion' NOT LIKE 'DUPLICADO_DE ZZT-OTP-1' OR r->>'resultado' <> 'RECHAZADA' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C3 duplicado (%)', r->>'clasificacion'; END IF;
    -- C4 especialización en una pantalla
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-OTP-3','alcance',hoja), false);
    IF r->>'clasificacion' <> 'ESPECIALIZA ZZT-OTP-1' OR r->>'resultado' <> 'EVALUADA_SIN_ESCRIBIR' THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C4 especialización (%)', r->>'clasificacion'; END IF;
    -- C5 evaluar sin escribir no escribe; la copia idéntica en otro nodo genera aviso 11
    IF EXISTS (SELECT 1 FROM plataforma.nucleo_reglas WHERE codigo = 'ZZT-OTP-3') THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C5 escribió en modo evaluación'; END IF;
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '11' AND NOT (x->>'bloqueante')::boolean)
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C5 sin aviso de alcance (11)'; END IF;
    -- C5b proponer arriba avisa de la regla de la misma clave abajo (12)
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-OTP-5','alcance','GLOBAL','clase','TRANSVERSAL'), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '12' AND x->>'detalle' LIKE '%ZZT-OTP-1%')
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C5b sin aviso hacia abajo (12)'; END IF;
    -- C5c familia retirada
    UPDATE plataforma.nucleo_familias SET estado = 'RETIRADA' WHERE codigo = 'ZZT_FAM';
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X5C','clave','zzt_x5c'), false);
    UPDATE plataforma.nucleo_familias SET estado = 'ACTIVA' WHERE codigo = 'ZZT_FAM';
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '1' AND (x->>'ok')::boolean = false)
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C5c familia retirada aceptada'; END IF;
    -- C6 dato fijo
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X6','clave','zzt_x6',
      'condicion', jsonb_build_object('op','>=','izq',jsonb_build_object('hecho','zzt_intentos'),'der',jsonb_build_object('lit',3))), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '5' AND (x->>'ok')::boolean = false AND (x->>'bloqueante')::boolean)
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C6 dato fijo no detectado'; END IF;
    -- C7 hecho fuera del vocabulario
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X7','clave','zzt_x7',
      'condicion', jsonb_build_object('op','>=','izq',jsonb_build_object('hecho','sueldo'),'der',jsonb_build_object('param','ZZT.MAX_INTENTOS'))), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '4' AND (x->>'ok')::boolean = false) THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C7 vocabulario'; END IF;
    -- C8 parámetro inexistente
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X8','clave','zzt_x8',
      'condicion', jsonb_build_object('op','>=','izq',jsonb_build_object('hecho','zzt_intentos'),'der',jsonb_build_object('param','ZZT.NO_EXISTE'))), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '6' AND (x->>'ok')::boolean = false) THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C8 parámetro'; END IF;
    -- C9 pruebas que no pasan
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X9','clave','zzt_x9','pruebas', jsonb_build_array(
         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',false),
         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false))), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '15' AND (x->>'ok')::boolean = false) THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C9 pruebas que fallan'; END IF;
    -- C10 pruebas con valor fijo y pruebas insuficientes
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X10','clave','zzt_x10','pruebas', jsonb_build_array(
         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',9),'esperado',true))), false);
    IF (SELECT count(*) FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' IN ('7','8') AND (x->>'ok')::boolean = false) <> 2
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C10 pruebas fijas/insuficientes'; END IF;
    -- C11 autoridad inexistente
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X11','clave','zzt_x11','autoridad','Q99'), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '16' AND (x->>'ok')::boolean = false) THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C11 autoridad'; END IF;
    -- C11b autoridad retirada
    INSERT INTO plataforma.nucleo_autoridades (codigo, tipo, descripcion, estado) VALUES ('ZZT-AUT','POLITICA','Autoridad de prueba retirada','RETIRADA');
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X11B','clave','zzt_x11b','autoridad','ZZT-AUT'), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '16' AND (x->>'ok')::boolean = false) THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C11b autoridad retirada aceptada'; END IF;
    -- C11c parámetro con valor de muestra: aviso, no bloqueo
    INSERT INTO plataforma.config_global (scope, config_key, config_value, value_type, value_status, description)
    VALUES ('ZZT','PARAM_MUESTRA','4','INTEGER','FICTICIO','Parámetro de prueba con valor de muestra');
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X11C','clave','zzt_x11c',
      'condicion', jsonb_build_object('op','>=','izq',jsonb_build_object('hecho','zzt_intentos'),'der',jsonb_build_object('param','ZZT.PARAM_MUESTRA')),
      'pruebas', jsonb_build_array(
         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.PARAM_MUESTRA')),'esperado',true),
         jsonb_build_object('entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.PARAM_MUESTRA','mas',-1)),'esperado',false))), false);
    IF r->>'resultado' <> 'EVALUADA_SIN_ESCRIBIR' OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '14' AND (x->>'ok')::boolean = false)
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C11c valor de muestra (%)', r->>'resultado'; END IF;
    -- C12 unidad incompatible (parámetro registrado con otro dato)
    INSERT INTO plataforma.nucleo_parametros (scope, config_key, hecho, dueno) VALUES ('ZZT','INACTIVIDAD_MAX','zzt_inactividad','LF_GOVERNANCE');
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X12','clave','zzt_x12',
      'condicion', jsonb_build_object('op','>=','izq',jsonb_build_object('hecho','zzt_intentos'),'der',jsonb_build_object('param','ZZT.INACTIVIDAD_MAX'))), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '13' AND (x->>'bloqueante')::boolean AND (x->>'ok')::boolean = false)
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C12 unidades'; END IF;
    -- C13 efecto incoherente con la naturaleza
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X13','clave','zzt_x13','naturaleza','DEFINICION'), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '18' AND (x->>'ok')::boolean = false) THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C13 efecto'; END IF;
    -- C14 clase BACKEND en un alcance de pantalla
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X14','clave','zzt_x14','clase','BACKEND'), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '19' AND (x->>'ok')::boolean = false) THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C14 clase'; END IF;
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X14B','clave','zzt_x14b','clase','BACKEND','alcance','ZZT-BACK'), false);
    IF EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '19' AND (x->>'ok')::boolean = false) THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C14b backend válido rechazado'; END IF;
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X14C','clave','zzt_x14c','clase','PANTALLA','alcance','ZZT-BACK'), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '19' AND (x->>'ok')::boolean = false) THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C14c pantalla en backend aceptada'; END IF;
    -- C15 conflicto con FIJA superior
    UPDATE plataforma.nucleo_reglas SET estado = 'VIGENTE' WHERE codigo = 'ZZT-OTP-1';
    PERFORM set_config('lf.nucleo_publicando', 'ZZT-OTP-1:1', true);
    UPDATE plataforma.nucleo_regla_versiones SET estado = 'PUBLICADA', publicada_desde = now(), exigible_desde = now() WHERE regla = 'ZZT-OTP-1' AND version = 1;
    PERFORM set_config('lf.nucleo_publicando', '', true);
    UPDATE plataforma.nucleo_aplicaciones SET modo = 'FIJA' WHERE regla = 'ZZT-OTP-1';
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-OTP-4','alcance',hoja), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '9' AND (x->>'ok')::boolean = false) THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C15 fija superior'; END IF;
    -- C16 dependencia no vigente: aviso, no bloqueo
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X16','clave','zzt_x16','depende',jsonb_build_array('ZZT-OTP-1')), false);
    UPDATE plataforma.nucleo_reglas SET estado = 'CANDIDATA' WHERE codigo = 'ZZT-OTP-1';
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X16','clave','zzt_x16','depende',jsonb_build_array('ZZT-OTP-1')), false);
    IF r->>'resultado' <> 'EVALUADA_SIN_ESCRIBIR' OR (r->>'avisos')::int < 1 THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C16 dependencia candidata (%)', r->>'resultado'; END IF;
    -- C17 extensión de contrato por familia
    INSERT INTO plataforma.nucleo_contrato_campos (familia, campo) VALUES ('ZZT_FAM','riesgo_operativo');
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X17','clave','zzt_x17'), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '2' AND (x->>'ok')::boolean = false AND x->>'detalle' LIKE '%riesgo_operativo%')
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C17 extensión de familia'; END IF;
    -- C18 familia inexistente y alcance inexistente
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X18','clave','zzt_x18','familia','NO_EXISTE','alcance','NO-EXISTE'), false);
    IF (SELECT count(*) FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' IN ('1','3') AND (x->>'ok')::boolean = false) <> 2
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C18 familia/alcance'; END IF;

    -- C19 condición como texto: se rechaza por forma y no se cuelga el evaluador
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X19','clave','zzt_x19','condicion',to_jsonb('intentos >= 3'::text)), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'control' = 'Condición bien formada' AND (x->>'ok')::boolean = false)
       OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'n' = '15' AND x->>'detalle' LIKE '%NUCLEO_EVAL_NODO_INVALIDO%')
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C19 condición texto'; END IF;
    -- C19b condición como lista
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X19B','clave','zzt_x19b','condicion','["hecho"]'::jsonb), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'control' = 'Condición bien formada' AND (x->>'ok')::boolean = false)
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C19b condición lista'; END IF;
    -- C20 operador desconocido
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X20','clave','zzt_x20',
      'condicion', jsonb_build_object('op','~','izq',jsonb_build_object('hecho','zzt_intentos'),'der',jsonb_build_object('param','ZZT.MAX_INTENTOS'))), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'control' = 'Condición bien formada' AND (x->>'ok')::boolean = false)
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C20 operador desconocido'; END IF;
    -- C21 nodo ambiguo (operador y hoja a la vez)
    r := plataforma.nucleo_regla_proponer_v1(base || jsonb_build_object('codigo','ZZT-X21','clave','zzt_x21',
      'condicion', jsonb_build_object('op','>=','lit',3,'izq',jsonb_build_object('hecho','zzt_intentos'),'der',jsonb_build_object('param','ZZT.MAX_INTENTOS'))), false);
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'controles') x WHERE x->>'control' = 'Condición bien formada' AND (x->>'ok')::boolean = false)
      THEN RAISE EXCEPTION 'NUCLEO_AUTOTEST_FALLA: C21 hoja ambigua'; END IF;

    RAISE EXCEPTION 'NUCLEO_AUTOTEST_OK';
  EXCEPTION WHEN others THEN
    IF SQLERRM <> 'NUCLEO_AUTOTEST_OK' THEN RAISE; END IF;
  END;
  RETURN 'PUERTA 26/26';

END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_cola_trabajo_v1(p_nodo text DEFAULT NULL::text, p_fecha timestamp with time zone DEFAULT now())
 RETURNS TABLE(nodo text, regla text, version_implementada integer, version_pendiente integer, exigible_desde timestamp with time zone, estado text)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
DECLARE h text;
BEGIN
  FOR h IN SELECT n.codigo FROM nucleo_nodos n
            WHERE NOT EXISTS (SELECT 1 FROM nucleo_nodos c WHERE c.padre = n.codigo)
              AND (p_nodo IS NULL OR n.codigo = p_nodo) ORDER BY n.codigo LOOP
    RETURN QUERY
    SELECT h, e.regla, impl.v,
           pend.version, pend.exigible_desde,
           CASE WHEN pend.version IS NULL THEN 'AL_DIA'
                WHEN EXISTS (SELECT 1 FROM nucleo_regla_versiones w WHERE w.regla = e.regla AND w.estado = 'PUBLICADA'
                              AND w.impacto <> 'NINGUNO' AND w.version > COALESCE(impl.v, 0) AND w.version <= e.version
                              AND w.exigible_desde <= p_fecha) THEN 'DESFASADO'
                ELSE 'EN_PLAZO' END
      FROM nucleo_reglas_efectivas_v1(h, p_fecha) e
      LEFT JOIN LATERAL (SELECT max(i.version) AS v FROM nucleo_implementaciones i WHERE i.regla = e.regla AND i.nodo = h) impl ON true
      LEFT JOIN LATERAL (
        SELECT w.version, w.exigible_desde FROM nucleo_regla_versiones w
         WHERE w.regla = e.regla AND w.estado = 'PUBLICADA' AND w.impacto <> 'NINGUNO'
           AND w.version > COALESCE(impl.v, 0) AND w.version <= e.version
         ORDER BY w.version DESC LIMIT 1) pend ON true;
  END LOOP;
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_condicion_problema_v1(c jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
DECLARE hojas integer;
BEGIN
  IF c IS NULL OR jsonb_typeof(c) <> 'object' THEN RETURN 'nodo que no es objeto: ' || coalesce(c::text, 'nulo'); END IF;
  hojas := (c ? 'hecho')::int + (c ? 'param')::int + (c ? 'lit')::int;
  IF hojas > 1 OR (hojas = 1 AND c ? 'op') THEN RETURN 'nodo con más de un tipo: ' || c::text; END IF;
  IF hojas = 1 THEN
    IF (c ? 'hecho' AND jsonb_typeof(c->'hecho') <> 'string') OR (c ? 'param' AND (jsonb_typeof(c->'param') <> 'string' OR c->>'param' !~ '^[A-Z][A-Z0-9_]*\.[A-Z0-9_.]+$'))
      THEN RETURN 'hoja mal escrita: ' || c::text; END IF;
    RETURN NULL;
  END IF;
  IF NOT c ? 'op' OR c->>'op' NOT IN ('y','o','no','=','!=','>','>=','<','<=','+','-','*','/','max','min','suma','redondeo') THEN RETURN 'operador desconocido o ausente: ' || c::text; END IF;
  IF c->>'op' = 'no' THEN RETURN plataforma.nucleo_condicion_problema_v1(c->'izq'); END IF;
  IF c->>'op' = 'suma' THEN
    IF c ? 'campo' AND (jsonb_typeof(c->'campo') <> 'string' OR btrim(c->>'campo') = '') THEN RETURN 'suma con campo mal escrito: ' || c::text; END IF;
    RETURN plataforma.nucleo_condicion_problema_v1(c->'lista');
  END IF;
  IF c->>'op' = 'redondeo' THEN
    IF c->>'modo' IS NULL OR c->>'modo' NOT IN ('piso','techo','normal') THEN RETURN 'redondeo sin modo piso, techo o normal: ' || c::text; END IF;
    RETURN COALESCE(plataforma.nucleo_condicion_problema_v1(c->'izq'), plataforma.nucleo_condicion_problema_v1(c->'decimales'));
  END IF;
  RETURN COALESCE(plataforma.nucleo_condicion_problema_v1(c->'izq'), plataforma.nucleo_condicion_problema_v1(c->'der'));
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_config_num_v1(p_ref text)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
DECLARE v text := plataforma.nucleo_param_valor_v1(p_ref);
BEGIN
  IF v IS NULL OR v !~ '^-?[0-9]+(\.[0-9]+)?$' THEN RAISE EXCEPTION 'NUCLEO_EVAL_CONFIG_FALTA: %', p_ref; END IF;
  RETURN v::numeric;
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_contrato_verificar_v1()
 RETURNS TABLE(caso text, ok boolean, obtenido jsonb, esperado jsonb)
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma', 'public'
AS $function$
DECLARE c record; base jsonb; r jsonb; v_res jsonb := '[]';
BEGIN
  BEGIN
    PERFORM plataforma.nucleo_autotest_datos_v1();
    base := jsonb_build_object('codigo','ZZT-CT-1','clave','zzt_contrato','titulo','Bloqueo por intentos de prueba',
      'descripcion','Bloquea al alcanzar el máximo de intentos configurado para la prueba de contrato',
      'familia','ZZT_FAM','naturaleza','CONDUCTA','autoridad','ZZT-Q','dueno','CONTRATO','alcance','ZZT-AMB','modo','HEREDA',
      'clase','PANTALLA','efecto','BLOQUEAR','impacto','IMPLEMENTAR','origen',jsonb_build_object('tipo','CHAT','ref','contrato-casos','solicitante','contrato'),
      'condicion', jsonb_build_object('op','>=','izq',jsonb_build_object('hecho','zzt_intentos'),'der',jsonb_build_object('param','ZZT.MAX_INTENTOS')),
      'pruebas', jsonb_build_array(
        jsonb_build_object('casuistica','EN_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS')),'esperado',true),
        jsonb_build_object('casuistica','BAJO_EL_LIMITE','entrada',jsonb_build_object('zzt_intentos',jsonb_build_object('param','ZZT.MAX_INTENTOS','mas',-1)),'esperado',false)));
    FOR c IN SELECT * FROM plataforma.nucleo_contrato_casos ORDER BY 1 LOOP
      IF c.puerta = 'PROPUESTA' THEN
        r := plataforma.nucleo_regla_proponer_v1(base || c.entrada, false);
        r := jsonb_build_object('resultado', r->>'resultado', 'fallidos', COALESCE((SELECT jsonb_agg(DISTINCT x->>'control')
               FROM jsonb_array_elements(r->'controles') x WHERE (x->>'ok')::boolean IS NOT TRUE AND (x->>'bloqueante')::boolean), '[]'));
        v_res := v_res || jsonb_build_object('caso', c.caso, 'obtenido', r, 'esperado', c.esperado,
          'ok', r->>'resultado' = c.esperado->>'resultado' AND (r->'fallidos') @> (c.esperado->'fallidos')
                AND (jsonb_array_length(c.esperado->'fallidos') > 0 OR jsonb_array_length(r->'fallidos') = 0));
      ELSE
        BEGIN
          r := jsonb_build_object('filas', (SELECT count(*) FROM plataforma.nucleo_reglas_efectivas_v1(c.entrada->>'nodo')));
        EXCEPTION WHEN others THEN
          r := jsonb_build_object('error', substring(SQLERRM FROM '^(NUCLEO_[A-Z_]+)'));
        END;
        v_res := v_res || jsonb_build_object('caso', c.caso, 'obtenido', r, 'esperado', c.esperado, 'ok', r = c.esperado);
      END IF;
    END LOOP;
    RAISE EXCEPTION 'NUCLEO_CONTRATO_FIN';
  EXCEPTION WHEN others THEN
    IF SQLERRM <> 'NUCLEO_CONTRATO_FIN' THEN RAISE; END IF;
  END;
  RETURN QUERY SELECT x->>'caso', (x->>'ok')::boolean, x->'obtenido', x->'esperado' FROM jsonb_array_elements(v_res) x;
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_eval_v1(c jsonb, e jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
DECLARE a jsonb; b jsonb; v jsonb; x numeric; y numeric; d numeric; it jsonb;
BEGIN
  IF c IS NULL OR jsonb_typeof(c) <> 'object' THEN RAISE EXCEPTION 'NUCLEO_EVAL_NODO_INVALIDO: %', c; END IF;
  IF c ? 'lit' THEN RETURN c->'lit'; END IF;
  IF c ? 'param' THEN
    v := to_jsonb(plataforma.nucleo_param_valor_v1(c->>'param'));
    IF v IS NULL OR v = 'null'::jsonb THEN RAISE EXCEPTION 'NUCLEO_EVAL_PARAM_INEXISTENTE: %', c->>'param'; END IF;
    RETURN CASE WHEN (v #>> '{}') ~ '^-?[0-9]+(\.[0-9]+)?$' THEN to_jsonb((v #>> '{}')::numeric) ELSE v END;
  END IF;
  IF c ? 'hecho' THEN
    v := e->(c->>'hecho');
    IF v IS NULL THEN RAISE EXCEPTION 'NUCLEO_EVAL_HECHO_SIN_VALOR: %', c->>'hecho'; END IF;
    IF jsonb_typeof(v) = 'object' AND v ? 'param' THEN
      RETURN to_jsonb(plataforma.nucleo_param_valor_v1(v->>'param')::numeric + COALESCE((v->>'mas')::numeric, 0));
    END IF;
    RETURN v;
  END IF;
  IF c->>'op' IS NULL OR c->>'op' NOT IN ('y','o','no','=','!=','>','>=','<','<=','+','-','*','/','max','min','suma','redondeo') THEN
    RAISE EXCEPTION 'NUCLEO_EVAL_OPERADOR_INVALIDO: %', c->>'op';
  END IF;
  IF c->>'op' = 'no' THEN RETURN to_jsonb(NOT (plataforma.nucleo_eval_v1(c->'izq', e))::text::boolean); END IF;
  -- Cálculo: suma de una lista (opcionalmente de un campo de cada elemento)
  IF c->>'op' = 'suma' THEN
    a := plataforma.nucleo_eval_v1(c->'lista', e);
    IF jsonb_typeof(a) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'NUCLEO_EVAL_LISTA_INVALIDA: %', a; END IF;
    x := 0;
    FOR it IN SELECT value FROM jsonb_array_elements(a) LOOP
      v := CASE WHEN c ? 'campo' THEN it->(c->>'campo') ELSE it END;
      IF jsonb_typeof(v) IS DISTINCT FROM 'number' THEN RAISE EXCEPTION 'NUCLEO_EVAL_NO_NUMERICO: % en la lista', coalesce(v::text, 'ausente'); END IF;
      x := x + (v #>> '{}')::numeric;
    END LOOP;
    RETURN to_jsonb(x);
  END IF;
  a := plataforma.nucleo_eval_v1(c->'izq', e);
  -- Cálculo: redondeo a los decimales indicados por un parámetro
  IF c->>'op' = 'redondeo' THEN
    b := plataforma.nucleo_eval_v1(c->'decimales', e);
    IF jsonb_typeof(a) IS DISTINCT FROM 'number' THEN RAISE EXCEPTION 'NUCLEO_EVAL_NO_NUMERICO: %', a; END IF;
    IF jsonb_typeof(b) IS DISTINCT FROM 'number' OR (b #>> '{}')::numeric NOT BETWEEN 0 AND 10
       OR (b #>> '{}')::numeric <> trunc((b #>> '{}')::numeric) THEN
      RAISE EXCEPTION 'NUCLEO_EVAL_DECIMALES_INVALIDOS: %', b;
    END IF;
    x := (a #>> '{}')::numeric; d := power(10::numeric, (b #>> '{}')::int);
    RETURN to_jsonb(round(CASE c->>'modo' WHEN 'piso' THEN floor(x * d) / d WHEN 'techo' THEN ceil(x * d) / d ELSE round(x, (b #>> '{}')::int) END, (b #>> '{}')::int));
  END IF;
  b := plataforma.nucleo_eval_v1(c->'der', e);
  IF c->>'op' IN ('+','-','*','/','max','min') THEN
    IF jsonb_typeof(a) IS DISTINCT FROM 'number' OR jsonb_typeof(b) IS DISTINCT FROM 'number' THEN
      RAISE EXCEPTION 'NUCLEO_EVAL_NO_NUMERICO: % % %', a, c->>'op', b;
    END IF;
    x := (a #>> '{}')::numeric; y := (b #>> '{}')::numeric;
    IF c->>'op' = '/' AND y = 0 THEN RAISE EXCEPTION 'NUCLEO_EVAL_DIVISION_CERO: % / 0', x; END IF;
    RETURN to_jsonb(CASE c->>'op' WHEN '+' THEN x + y WHEN '-' THEN x - y WHEN '*' THEN x * y WHEN '/' THEN x / y
                                  WHEN 'max' THEN greatest(x, y) ELSE least(x, y) END);
  END IF;
  RETURN to_jsonb(CASE c->>'op'
    WHEN 'y'  THEN a::text::boolean AND b::text::boolean
    WHEN 'o'  THEN a::text::boolean OR b::text::boolean
    WHEN '='  THEN a = b
    WHEN '!=' THEN a <> b
    WHEN '>'  THEN (a #>> '{}')::numeric >  (b #>> '{}')::numeric
    WHEN '>=' THEN (a #>> '{}')::numeric >= (b #>> '{}')::numeric
    WHEN '<'  THEN (a #>> '{}')::numeric <  (b #>> '{}')::numeric
    WHEN '<=' THEN (a #>> '{}')::numeric <= (b #>> '{}')::numeric
    END);
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_forma_condicion_v1(c jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
  -- UMBRAL: compara (>, >=, <, <=) algo contra un parámetro; CATEGORICA: cualquier otra condición
  SELECT CASE WHEN EXISTS (
    SELECT 1 FROM plataforma.nucleo_nodos_condicion_v1(c) x
     WHERE x->>'op' IN ('>','>=','<','<=')
       AND (EXISTS (SELECT 1 FROM plataforma.nucleo_nodos_condicion_v1(x->'izq') y WHERE y ? 'param')
            OR EXISTS (SELECT 1 FROM plataforma.nucleo_nodos_condicion_v1(x->'der') y WHERE y ? 'param')))
  THEN 'UMBRAL' ELSE 'CATEGORICA' END
$function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_hash_paquete_v1(p_regla text, p_version integer)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
  SELECT encode(sha256(convert_to(v.hash || '|' || COALESCE((
           SELECT string_agg(t.n || ':' || COALESCE(t.casuistica,'') || ':' || t.entrada::text || ':' || t.esperado::text, '|' ORDER BY t.n)
             FROM nucleo_regla_pruebas t WHERE t.regla = v.regla AND t.version = v.version), ''), 'UTF8')), 'hex')
    FROM nucleo_regla_versiones v WHERE v.regla = p_regla AND v.version = p_version
$function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_juicio_registrar_v1(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma', 'public'
AS $function$
DECLARE
  v_ver integer; v_hash text; v_falta text; v_cal numeric; v_sem numeric; v_coh numeric; v_min numeric; v_id bigint;
BEGIN
  SELECT version INTO v_ver FROM nucleo_regla_versiones WHERE regla = p->>'regla' AND estado = 'CANDIDATA';
  IF v_ver IS NULL THEN RAISE EXCEPTION 'NUCLEO_JUICIO_SIN_VERSION_CANDIDATA: %', p->>'regla'; END IF;
  v_hash := nucleo_hash_paquete_v1(p->>'regla', v_ver);
  IF p->>'hash_evaluado' IS DISTINCT FROM v_hash THEN
    RAISE EXCEPTION 'NUCLEO_JUICIO_HASH_DISTINTO: el juez evaluó % y el paquete vigente es %', p->>'hash_evaluado', v_hash;
  END IF;
  SELECT string_agg(r.codigo, ', ' ORDER BY r.codigo) INTO v_falta FROM nucleo_rubrica r
   WHERE r.estado = 'ACTIVO' AND (
     jsonb_typeof(p->'puntajes'->r.codigo->'puntaje') = 'number'
     AND (p->'puntajes'->r.codigo->>'puntaje')::numeric BETWEEN 0 AND 1
     AND ((p->'puntajes'->r.codigo->>'puntaje')::numeric = 1 OR length(btrim(COALESCE(p->'puntajes'->r.codigo->>'observacion',''))) >= 10)) IS NOT TRUE;
  IF v_falta IS NOT NULL THEN
    RAISE EXCEPTION 'NUCLEO_JUICIO_RUBRICA_INCOMPLETA: falta puntaje (0 a 1) u observación (si es menor que 1) en: %', v_falta;
  END IF;
  SELECT avg((p->'puntajes'->codigo->>'puntaje')::numeric) FILTER (WHERE dimension = 'CALIDAD'),
         avg((p->'puntajes'->codigo->>'puntaje')::numeric) FILTER (WHERE dimension = 'SEMANTICA'),
         avg((p->'puntajes'->codigo->>'puntaje')::numeric) FILTER (WHERE dimension = 'COHERENCIA')
    INTO v_cal, v_sem, v_coh FROM nucleo_rubrica WHERE estado = 'ACTIVO';
  v_min := nucleo_config_num_v1('NUCLEO_EVAL.UMBRAL_DIMENSION');
  IF p->>'veredicto' = 'PASS' AND least(v_cal, v_sem, v_coh) < v_min THEN
    RAISE EXCEPTION 'NUCLEO_JUICIO_VEREDICTO_INCOHERENTE: PASS con una dimensión bajo % (calidad %, semántica %, coherencia %)', v_min, round(v_cal,2), round(v_sem,2), round(v_coh,2);
  END IF;
  INSERT INTO nucleo_juicios (regla, version, hash_evaluado, veredicto, calidad, semantica, coherencia, puntajes, juez, modo,
                              revisor_es_productor, llamadas_modelo, evidencia_ref)
  VALUES (p->>'regla', v_ver, v_hash, p->>'veredicto', round(v_cal,3), round(v_sem,3), round(v_coh,3), p->'puntajes', p->>'juez',
          p->>'modo', (p->>'revisor_es_productor')::boolean, (p->>'llamadas_modelo')::int, p->>'evidencia_ref')
  RETURNING id INTO v_id;
  RETURN jsonb_build_object('juicio_id', v_id, 'version', v_ver, 'calidad', round(v_cal,3), 'semantica', round(v_sem,3), 'coherencia', round(v_coh,3));
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_nodos_condicion_v1(c jsonb)
 RETURNS SETOF jsonb
 LANGUAGE sql
 IMMUTABLE
AS $function$
  WITH RECURSIVE t(n) AS (
    SELECT c WHERE jsonb_typeof(c) = 'object'
    UNION ALL
    SELECT x FROM t, LATERAL (VALUES (t.n->'izq'), (t.n->'der'), (t.n->'lista'), (t.n->'decimales')) y(x)
     WHERE x IS NOT NULL AND jsonb_typeof(x) = 'object')
  SELECT n FROM t
$function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_param_valor_v1(p_ref text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  SELECT g.config_value FROM plataforma.config_global g
   WHERE g.scope = split_part(p_ref, '.', 1)
     AND g.config_key = substr(p_ref, length(split_part(p_ref, '.', 1)) + 2)
     AND g.valid_from <= now()
   ORDER BY g.valid_from DESC LIMIT 1
$function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_regla_deprecar_v1(p_regla text, p_version integer, p_hash_version text, p_autoridad text, p_motivo text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
DECLARE
 v_estado text;
 v_version record;
 v_fecha timestamptz:=now();
 v_marca text:=coalesce(current_setting('lf.nucleo_publicando',true),'');
 v_n integer;
BEGIN
 PERFORM pg_advisory_xact_lock(hashtextextended('nucleo_promover:' || p_regla,0));
 SELECT estado INTO v_estado FROM nucleo_reglas WHERE codigo=p_regla FOR UPDATE;
 IF v_estado IS DISTINCT FROM 'VIGENTE' THEN
   RAISE EXCEPTION 'NUCLEO_DEPRECAR_NO_VIGENTE: %',p_regla;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM nucleo_autoridades WHERE codigo=p_autoridad AND estado='VIGENTE') THEN
   RAISE EXCEPTION 'NUCLEO_DEPRECAR_AUTORIDAD_NO_VIGENTE: %',p_autoridad;
 END IF;
 IF length(btrim(coalesce(p_motivo,'')))<10 THEN
   RAISE EXCEPTION 'NUCLEO_DEPRECAR_SIN_MOTIVO';
 END IF;
 IF EXISTS(SELECT 1 FROM nucleo_regla_versiones WHERE regla=p_regla AND estado='CANDIDATA') THEN
   RAISE EXCEPTION 'NUCLEO_DEPRECAR_CANDIDATA_PENDIENTE: %',p_regla;
 END IF;
 IF EXISTS(SELECT 1 FROM nucleo_relaciones d JOIN nucleo_reglas r ON r.codigo=d.origen
   WHERE d.destino=p_regla AND d.tipo='DEPENDE' AND r.estado='VIGENTE') THEN
   RAISE EXCEPTION 'NUCLEO_DEPRECAR_DEPENDIENTE_VIGENTE: %',p_regla;
 END IF;
 SELECT * INTO v_version FROM nucleo_regla_versiones
 WHERE regla=p_regla AND estado='PUBLICADA' AND vigente_hasta IS NULL FOR UPDATE;
 IF NOT FOUND OR v_version.version IS DISTINCT FROM p_version
   OR v_version.hash IS DISTINCT FROM p_hash_version
   OR v_version.publicada_desde IS NULL OR v_version.publicada_desde>v_fecha
   OR (SELECT count(*) FROM nucleo_regla_versiones WHERE regla=p_regla AND estado='PUBLICADA' AND vigente_hasta IS NULL)<>1 THEN
   RAISE EXCEPTION 'NUCLEO_DEPRECAR_VERSION_OBSOLETA: % v%',p_regla,p_version;
 END IF;
 PERFORM set_config('lf.nucleo_publicando',p_regla||':'||p_version,true);
 UPDATE nucleo_regla_versiones SET vigente_hasta=v_fecha
 WHERE regla=p_regla AND version=p_version AND estado='PUBLICADA' AND vigente_hasta IS NULL;
 GET DIAGNOSTICS v_n=ROW_COUNT;
 PERFORM set_config('lf.nucleo_publicando',v_marca,true);
 IF v_n<>1 THEN RAISE EXCEPTION 'NUCLEO_DEPRECAR_CIERRE_INEXACTO'; END IF;
 UPDATE nucleo_reglas SET estado='DEPRECADA' WHERE codigo=p_regla AND estado='VIGENTE';
 GET DIAGNOSTICS v_n=ROW_COUNT;
 IF v_n<>1 THEN RAISE EXCEPTION 'NUCLEO_DEPRECAR_ESTADO_INEXACTO'; END IF;
 INSERT INTO nucleo_deprecaciones(regla,version,hash_version,autoridad,motivo,publicada_desde,vigente_hasta)
 VALUES(p_regla,p_version,v_version.hash,p_autoridad,btrim(p_motivo),v_version.publicada_desde,v_fecha);
 RETURN jsonb_build_object('regla',p_regla,'version',p_version,'estado','DEPRECADA',
 'hash_version',v_version.hash,'autoridad',p_autoridad,'motivo',btrim(p_motivo),'vigente_hasta',v_fecha);
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_regla_evaluar_v1(p_regla text, p_registrar boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma', 'public'
AS $function$
DECLARE
  r record; fam record; j record; t record;
  v_ver integer; v_hash text; v_motivos jsonb := '[]'; v_bloqueos jsonb := '[]';
  v_req integer; v_cub integer; v_faltan text; v_fallan text; v_fallan_n integer[] := '{}'; v_prof numeric; v_cal numeric := 0; v_sem numeric := 0;
  v_juicio_ok boolean := false; v_fres numeric := 0; v_nota integer; v_dec text; v_res jsonb; v_txt text; v_id bigint;
  pp numeric; pc numeric; ps numeric; pj numeric; pf numeric; u_auto numeric; u_manual numeric; u_dim numeric; v_cfg jsonb;
  v_siempre boolean;
BEGIN
  SELECT * INTO r FROM nucleo_reglas WHERE codigo = p_regla;
  IF NOT FOUND THEN RAISE EXCEPTION 'NUCLEO_REGLA_INEXISTENTE: %', p_regla; END IF;
  SELECT version INTO v_ver FROM nucleo_regla_versiones WHERE regla = p_regla AND estado = 'CANDIDATA';
  IF v_ver IS NULL THEN RETURN jsonb_build_object('regla', p_regla, 'decision', 'NO_APLICA', 'estado', r.estado); END IF;
  SELECT * INTO fam FROM nucleo_familias WHERE codigo = r.familia;

  pp := nucleo_config_num_v1('NUCLEO_EVAL.PESO_PROFUNDIDAD'); pc := nucleo_config_num_v1('NUCLEO_EVAL.PESO_CALIDAD');
  ps := nucleo_config_num_v1('NUCLEO_EVAL.PESO_SEMANTICA');  pj := nucleo_config_num_v1('NUCLEO_EVAL.PESO_JUICIO');
  pf := nucleo_config_num_v1('NUCLEO_EVAL.PESO_FRESCURA');
  IF pp + pc + ps + pj + pf <> 100 THEN RAISE EXCEPTION 'NUCLEO_EVAL_PESOS_INVALIDOS: suman %', pp + pc + ps + pj + pf; END IF;
  u_auto := nucleo_config_num_v1('NUCLEO_EVAL.UMBRAL_AUTO'); u_manual := nucleo_config_num_v1('NUCLEO_EVAL.UMBRAL_MANUAL');
  u_dim := nucleo_config_num_v1('NUCLEO_EVAL.UMBRAL_DIMENSION');
  IF u_manual > u_auto THEN RAISE EXCEPTION 'NUCLEO_EVAL_UMBRALES_INVALIDOS: manual % > auto %', u_manual, u_auto; END IF;
  v_cfg := jsonb_build_object('pesos', jsonb_build_array(pp, pc, ps, pj, pf), 'umbral_auto', u_auto, 'umbral_manual', u_manual,
           'umbral_dimension', u_dim, 'dias_frescura', nucleo_config_num_v1('NUCLEO_EVAL.DIAS_FRESCURA'));

  v_hash := nucleo_hash_paquete_v1(p_regla, v_ver);

  -- Pruebas guardadas: se vuelven a ejecutar ahora (con los parámetros vigentes)
  FOR t IN SELECT * FROM nucleo_regla_pruebas WHERE regla = p_regla AND version = v_ver ORDER BY n LOOP
    BEGIN
      v_res := nucleo_eval_v1((SELECT condicion FROM nucleo_regla_versiones WHERE regla = p_regla AND version = v_ver), t.entrada);
      IF v_res IS DISTINCT FROM t.esperado THEN v_fallan := concat_ws(', ', v_fallan, 'prueba ' || t.n); v_fallan_n := v_fallan_n || t.n; END IF;
    EXCEPTION WHEN others THEN v_fallan := concat_ws(', ', v_fallan, 'prueba ' || t.n || ' (' || SQLERRM || ')'); v_fallan_n := v_fallan_n || t.n;
    END;
  END LOOP;
  IF v_fallan IS NOT NULL THEN
    v_motivos := v_motivos || jsonb_build_object('dimension','PRUEBAS','detalle','Fallan con los parámetros vigentes: ' || v_fallan);
  END IF;

  -- Profundidad: casuísticas requeridas cubiertas por una prueba que pasa
  SELECT count(*), count(*) FILTER (WHERE cubierta), string_agg(codigo, ', ' ORDER BY codigo) FILTER (WHERE NOT cubierta)
    INTO v_req, v_cub, v_faltan
    FROM (SELECT k.codigo, EXISTS (
            SELECT 1 FROM nucleo_regla_pruebas t2 WHERE t2.regla = p_regla AND t2.version = v_ver AND t2.casuistica = k.codigo
               AND t2.n <> ALL (v_fallan_n)) AS cubierta
            FROM nucleo_casuisticas k
           WHERE k.estado = 'ACTIVA' AND k.naturaleza = r.naturaleza AND (k.familia IS NULL OR k.familia = r.familia)
             AND k.forma IN ('TODAS', nucleo_forma_condicion_v1((SELECT condicion FROM nucleo_regla_versiones WHERE regla = p_regla AND version = v_ver)))) x;
  v_prof := CASE WHEN v_req = 0 THEN 0 ELSE v_cub::numeric / v_req END;
  IF v_req = 0 THEN v_motivos := v_motivos || jsonb_build_object('dimension','PROFUNDIDAD','detalle','No hay casuísticas definidas para esta familia, naturaleza y forma de condición');
  ELSIF v_faltan IS NOT NULL THEN v_motivos := v_motivos || jsonb_build_object('dimension','PROFUNDIDAD','detalle','Faltan pruebas para las casuísticas: ' || v_faltan);
  END IF;

  -- Juicio vigente: el último de esta versión, atado al hash actual
  SELECT * INTO j FROM nucleo_juicios WHERE regla = p_regla AND version = v_ver ORDER BY id DESC LIMIT 1;
  IF j.id IS NULL THEN
    v_bloqueos := v_bloqueos || jsonb_build_object('dimension','JUICIO','detalle','No tiene juicio: debe juzgarse contra la rúbrica');
  ELSIF j.hash_evaluado <> v_hash THEN
    v_bloqueos := v_bloqueos || jsonb_build_object('dimension','JUICIO','detalle','El juicio corresponde a otro contenido: debe rejuzgarse');
  ELSE
    v_cal := j.calidad; v_sem := least(j.semantica, j.coherencia);
    v_juicio_ok := j.veredicto = 'PASS';
    v_fres := CASE WHEN j.created_at >= now() - make_interval(days => nucleo_config_num_v1('NUCLEO_EVAL.DIAS_FRESCURA')::int) THEN 1
                   ELSE nucleo_config_num_v1('NUCLEO_EVAL.FRESCURA_VENCIDA') END;
    IF v_fres < 1 THEN v_motivos := v_motivos || jsonb_build_object('dimension','FRESCURA','detalle','El juicio superó los días de frescura'); END IF;
    SELECT string_agg(format('%s (%s): %s', k.key, k.value->>'puntaje', k.value->>'observacion'), '; ' ORDER BY k.key) INTO v_txt
      FROM jsonb_each(j.puntajes) k WHERE (k.value->>'puntaje')::numeric < 1;
    IF j.calidad < u_dim OR j.semantica < u_dim OR j.coherencia < u_dim OR j.veredicto = 'DEVOLVER' OR v_txt IS NOT NULL THEN
      v_motivos := v_motivos || jsonb_build_object('dimension','JUEZ','detalle', CASE WHEN j.veredicto = 'DEVOLVER' THEN 'El juez devolvió la regla. ' ELSE '' END || COALESCE(v_txt,''));
    END IF;
  END IF;

  -- Requisitos para poder promover
  SELECT string_agg(d.destino, ', ') INTO v_txt FROM nucleo_relaciones d JOIN nucleo_reglas x ON x.codigo = d.destino
   WHERE d.origen = p_regla AND d.tipo = 'DEPENDE' AND x.estado <> 'VIGENTE';
  IF v_txt IS NOT NULL THEN v_bloqueos := v_bloqueos || jsonb_build_object('dimension','DEPENDENCIAS','detalle','Depende de reglas no vigentes: ' || v_txt); END IF;
  SELECT string_agg(DISTINCT x->>'param', ', ') INTO v_txt
    FROM nucleo_nodos_condicion_v1((SELECT condicion FROM nucleo_regla_versiones WHERE regla = p_regla AND version = v_ver)) x
   WHERE x ? 'param' AND EXISTS (SELECT 1 FROM plataforma.config_global g WHERE g.scope || '.' || g.config_key = x->>'param'
         AND g.valid_from <= now() AND g.value_status <> 'REAL'
         AND g.valid_from = (SELECT max(g2.valid_from) FROM plataforma.config_global g2 WHERE g2.scope = g.scope AND g2.config_key = g.config_key AND g2.valid_from <= now()));
  IF v_txt IS NOT NULL THEN v_bloqueos := v_bloqueos || jsonb_build_object('dimension','VALOR_REAL','detalle','Usa parámetros con valor de muestra: ' || v_txt); END IF;
  WITH RECURSIVE dn(c) AS (
      SELECT a.nodo FROM nucleo_aplicaciones a WHERE a.regla = p_regla AND a.modo = 'FIJA'
      UNION ALL SELECT n.codigo FROM nucleo_nodos n JOIN dn ON n.padre = dn.c)
  SELECT string_agg(DISTINCT x.codigo || ' en ' || a.nodo, ', ') INTO v_txt
    FROM nucleo_reglas x JOIN nucleo_aplicaciones a ON a.regla = x.codigo
   WHERE x.clave = r.clave AND x.codigo <> p_regla AND x.estado IN ('CANDIDATA','VIGENTE') AND a.nodo IN (SELECT c FROM dn);
  IF v_txt IS NOT NULL THEN v_bloqueos := v_bloqueos || jsonb_build_object('dimension','FIJA','detalle','Es FIJA y hay reglas de la misma clave debajo que deben resolverse: ' || v_txt); END IF;

  v_nota := round(pp * v_prof + pc * v_cal + ps * v_sem + pj * (CASE WHEN v_juicio_ok THEN 1 ELSE 0 END) + pf * v_fres);
  v_siempre := COALESCE(nucleo_param_valor_v1('NUCLEO_EVAL.TIPOS_SIEMPRE_MANUAL')::jsonb, '[]') @> jsonb_build_array(fam.tipo)
            OR COALESCE(nucleo_param_valor_v1('NUCLEO_EVAL.FAMILIAS_SIEMPRE_MANUAL')::jsonb, '[]') @> jsonb_build_array(r.familia);
  v_dec := CASE
    WHEN jsonb_array_length(v_bloqueos) > 0 THEN 'BLOQUEADA'
    WHEN v_fallan IS NOT NULL OR j.veredicto = 'DEVOLVER' OR v_nota < u_manual THEN 'DEVUELTA'
    WHEN v_nota < u_auto OR v_siempre THEN 'MANUAL'
    ELSE 'AUTO' END;
  IF v_dec = 'MANUAL' AND v_siempre THEN
    v_motivos := v_motivos || jsonb_build_object('dimension','POLITICA','detalle','La familia ' || r.familia || ' siempre requiere decisión humana');
  END IF;
  IF v_dec = 'MANUAL' AND v_nota < u_auto THEN
    v_motivos := v_motivos || jsonb_build_object('dimension','NOTA','detalle', format('Nota %s bajo el umbral automático %s', v_nota, u_auto));
  END IF;
  IF v_dec = 'DEVUELTA' AND v_nota < u_manual THEN
    v_motivos := v_motivos || jsonb_build_object('dimension','NOTA','detalle', format('Nota %s bajo el umbral de revisión %s', v_nota, u_manual));
  END IF;

  IF p_registrar THEN
    INSERT INTO nucleo_evaluaciones (regla, version, hash_paquete, nota, decision, componentes, motivos, config_usada, juicio_id)
    VALUES (p_regla, v_ver, v_hash, v_nota, v_dec,
            jsonb_build_object('profundidad', round(v_prof,3), 'calidad', v_cal, 'semantica', v_sem, 'juicio', v_juicio_ok, 'frescura', v_fres),
            v_bloqueos || v_motivos, v_cfg, j.id)
    RETURNING id INTO v_id;
  END IF;
  RETURN jsonb_build_object('regla', p_regla, 'version', v_ver, 'hash_paquete', v_hash, 'nota', v_nota, 'decision', v_dec,
    'componentes', jsonb_build_object('profundidad', round(v_prof,3), 'calidad', v_cal, 'semantica', v_sem, 'juicio', v_juicio_ok, 'frescura', v_fres),
    'motivos', v_bloqueos || v_motivos, 'evaluacion_id', v_id);
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_regla_promover_v1(p_regla text, p_decision jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma', 'public'
AS $function$
DECLARE e jsonb; v_estado text;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('nucleo_promover:' || p_regla, 0));
  SELECT estado INTO v_estado FROM nucleo_reglas WHERE codigo = p_regla FOR UPDATE;
  -- la publicación cierra la versión anterior y deja la regla VIGENTE
  IF NOT FOUND THEN RAISE EXCEPTION 'NUCLEO_REGLA_INEXISTENTE: %', p_regla; END IF;
  e := nucleo_regla_evaluar_v1(p_regla, true);
  IF e->>'decision' = 'NO_APLICA' THEN RETURN e || jsonb_build_object('resultado','NO_APLICA'); END IF;
  IF p_decision IS NOT NULL AND e->>'decision' <> 'MANUAL' THEN
    RAISE EXCEPTION 'NUCLEO_DECISION_NO_APLICA: la evaluación es % y una decisión humana solo resuelve MANUAL', e->>'decision';
  END IF;
  IF e->>'decision' = 'AUTO' THEN
    PERFORM nucleo_version_publicar_v1(p_regla, (e->>'version')::int);
    RETURN e || jsonb_build_object('resultado','PROMOVIDA_AUTO');
  ELSIF e->>'decision' = 'MANUAL' THEN
    IF p_decision IS NULL THEN RETURN e || jsonb_build_object('resultado','PENDIENTE_DECISION'); END IF;
    IF NOT EXISTS (SELECT 1 FROM nucleo_autoridades WHERE codigo = p_decision->>'autoridad' AND estado = 'VIGENTE') THEN
      RAISE EXCEPTION 'NUCLEO_DECISION_AUTORIDAD_NO_VIGENTE: %', p_decision->>'autoridad';
    END IF;
    INSERT INTO nucleo_decisiones (regla, version, hash_paquete, evaluacion_id, decision, autoridad, motivo)
    VALUES (p_regla, (e->>'version')::int, e->>'hash_paquete', (e->>'evaluacion_id')::bigint, upper(p_decision->>'decision'),
            p_decision->>'autoridad', p_decision->>'motivo');
    IF upper(p_decision->>'decision') = 'APROBAR' THEN
      PERFORM nucleo_version_publicar_v1(p_regla, (e->>'version')::int);
      RETURN e || jsonb_build_object('resultado','PROMOVIDA_MANUAL');
    END IF;
    RETURN e || jsonb_build_object('resultado','RECHAZADA_POR_DUENO');
  END IF;
  RETURN e || jsonb_build_object('resultado', e->>'decision');
END $function$;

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
        AND (v_tipo='CAMBIO' OR (v_nodo0 IS NOT DISTINCT FROM v_alc AND v_modo0 IS NOT DISTINCT FROM upper(p->>'modo'))) THEN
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
    'controles', ctl);
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_reglas_efectivas_v1(p_nodo text, p_fecha timestamp with time zone DEFAULT now())
 RETURNS TABLE(regla text, clave text, version integer, nodo_origen text, modo text, distancia integer, conflicto text)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM plataforma.nucleo_nodos WHERE codigo = p_nodo) THEN
    RAISE EXCEPTION 'NUCLEO_NODO_INEXISTENTE: %', p_nodo;
  END IF;
  RETURN QUERY
  WITH RECURSIVE anc(nodo, d) AS (
    SELECT p_nodo, 0
    UNION ALL
    SELECT n.padre, anc.d + 1 FROM plataforma.nucleo_nodos n JOIN anc ON n.codigo = anc.nodo WHERE n.padre IS NOT NULL),
  cand AS (
    SELECT r.codigo AS regla, r.clave, v.version, a.nodo, a.modo, anc.d
      FROM plataforma.nucleo_aplicaciones a
      JOIN anc ON anc.nodo = a.nodo
      JOIN plataforma.nucleo_reglas r ON r.codigo = a.regla AND r.estado = 'VIGENTE'
      JOIN plataforma.nucleo_regla_versiones v ON v.regla = r.codigo
       AND v.publicada_desde <= p_fecha AND (v.vigente_hasta IS NULL OR v.vigente_hasta > p_fecha)
     WHERE a.modo <> 'SOLO_AQUI' OR anc.d = 0),
  fija AS (SELECT c.clave, max(c.d) AS d FROM cand c WHERE c.modo = 'FIJA' GROUP BY c.clave),
  elegido AS (
    SELECT c.clave, COALESCE(f.d, min(c.d)) AS d
      FROM cand c LEFT JOIN fija f ON f.clave = c.clave
     GROUP BY c.clave, f.d)
  SELECT c.regla, c.clave, c.version, c.nodo, c.modo, c.d,
         CASE
           WHEN (SELECT count(*) FROM cand x WHERE x.clave = c.clave AND x.d = c.d) > 1 THEN 'MISMO_NIVEL'
           WHEN c.modo = 'FIJA' AND EXISTS (SELECT 1 FROM cand x WHERE x.clave = c.clave AND x.d < c.d) THEN 'FIJA_IGNORA_ESPECIALIZACION'
         END
    FROM cand c JOIN elegido e ON e.clave = c.clave AND e.d = c.d
   WHERE NOT EXISTS (SELECT 1 FROM fija f WHERE f.clave = c.clave) OR c.modo = 'FIJA';
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_revalidacion_v1()
 RETURNS TABLE(regla text, version integer, motivo text, detalle text)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma', 'public'
AS $function$
DECLARE v record; t record; r jsonb; v_txt text;
BEGIN
  FOR v IN SELECT x.*, rr.familia FROM nucleo_regla_versiones x JOIN nucleo_reglas rr ON rr.codigo = x.regla
            WHERE x.estado = 'CANDIDATA' OR (x.estado = 'PUBLICADA' AND x.vigente_hasta IS NULL) ORDER BY x.regla, x.version LOOP
    SELECT string_agg(k.campo, ', ' ORDER BY k.campo) INTO v_txt FROM nucleo_contrato_campos k
     WHERE (k.familia IS NULL OR k.familia = v.familia) AND (k.campo <> 'pruebas')
       AND (NOT v.ficha ? k.campo OR jsonb_typeof(v.ficha->k.campo) = 'null' OR btrim(v.ficha->>k.campo) = '');
    IF v_txt IS NOT NULL THEN regla := v.regla; version := v.version; motivo := 'CONTRATO'; detalle := 'Falta: ' || v_txt; RETURN NEXT; END IF;
    v_txt := NULL;
    FOR t IN SELECT * FROM nucleo_regla_pruebas p WHERE p.regla = v.regla AND p.version = v.version ORDER BY p.n LOOP
      BEGIN
        r := nucleo_eval_v1(v.condicion, t.entrada);
        IF r IS DISTINCT FROM t.esperado THEN v_txt := concat_ws(', ', v_txt, 'prueba ' || t.n); END IF;
      EXCEPTION WHEN others THEN v_txt := concat_ws(', ', v_txt, 'prueba ' || t.n || ' (' || SQLERRM || ')');
      END;
    END LOOP;
    IF v_txt IS NOT NULL THEN regla := v.regla; version := v.version; motivo := 'PRUEBAS'; detalle := 'Fallan con los parámetros vigentes: ' || v_txt; RETURN NEXT; END IF;
    SELECT string_agg(DISTINCT x->>'param', ', ') INTO v_txt FROM nucleo_nodos_condicion_v1(v.condicion) x
     WHERE x ? 'param' AND (nucleo_param_valor_v1(x->>'param') IS NULL OR EXISTS (
       SELECT 1 FROM plataforma.config_global g WHERE g.scope || '.' || g.config_key = x->>'param' AND g.valid_from <= now() AND g.value_status <> 'REAL'
          AND g.valid_from = (SELECT max(g2.valid_from) FROM plataforma.config_global g2 WHERE g2.scope = g.scope AND g2.config_key = g.config_key AND g2.valid_from <= now())));
    IF v_txt IS NOT NULL THEN regla := v.regla; version := v.version; motivo := 'PARAMETRO'; detalle := 'Inexistente o con valor de muestra: ' || v_txt; RETURN NEXT; END IF;
  END LOOP;
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_version_descartar_v1(p_regla text, p_autoridad text, p_motivo text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma', 'public'
AS $function$
DECLARE v_ver integer;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM nucleo_autoridades WHERE codigo = p_autoridad AND estado = 'VIGENTE') THEN
    RAISE EXCEPTION 'NUCLEO_DESCARTE_AUTORIDAD_NO_VIGENTE: %', p_autoridad;
  END IF;
  IF length(btrim(COALESCE(p_motivo,''))) < 10 THEN RAISE EXCEPTION 'NUCLEO_DESCARTE_SIN_MOTIVO'; END IF;
  SELECT version INTO v_ver FROM nucleo_regla_versiones WHERE regla = p_regla AND estado = 'CANDIDATA' FOR UPDATE;
  IF v_ver IS NULL THEN RAISE EXCEPTION 'NUCLEO_DESCARTE_SIN_CANDIDATA: %', p_regla; END IF;
  PERFORM set_config('lf.nucleo_publicando', p_regla || ':' || v_ver, true);
  UPDATE nucleo_regla_versiones SET estado = 'DESCARTADA' WHERE regla = p_regla AND version = v_ver;
  PERFORM set_config('lf.nucleo_publicando', '', true);
  IF NOT EXISTS (SELECT 1 FROM nucleo_regla_versiones WHERE regla = p_regla AND estado = 'PUBLICADA') THEN
    UPDATE nucleo_reglas SET estado = 'RETIRADA' WHERE codigo = p_regla;
  END IF;
  RETURN jsonb_build_object('regla', p_regla, 'version', v_ver, 'estado', 'DESCARTADA', 'autoridad', p_autoridad, 'motivo', p_motivo);
END $function$;

CREATE OR REPLACE FUNCTION plataforma.nucleo_version_publicar_v1(p_regla text, p_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'plataforma', 'public'
AS $function$
DECLARE v record; ev record; v_hash text; v_plazo integer;
BEGIN
  SELECT * INTO v FROM nucleo_regla_versiones WHERE regla = p_regla AND version = p_version FOR UPDATE;
  IF NOT FOUND OR v.estado <> 'CANDIDATA' THEN RAISE EXCEPTION 'NUCLEO_PUBLICAR_NO_CANDIDATA: % v%', p_regla, p_version; END IF;
  v_hash := nucleo_hash_paquete_v1(p_regla, p_version);
  SELECT * INTO ev FROM nucleo_evaluaciones WHERE regla = p_regla ORDER BY id DESC LIMIT 1;
  IF ev.id IS NULL OR ev.version <> p_version OR ev.hash_paquete <> v_hash OR NOT (
       ev.decision = 'AUTO' OR (ev.decision = 'MANUAL' AND EXISTS (
         SELECT 1 FROM nucleo_decisiones d WHERE d.evaluacion_id = ev.id AND d.decision = 'APROBAR'))) THEN
    RAISE EXCEPTION 'NUCLEO_PUBLICAR_SIN_PROMOCION: % v% no tiene evaluación AUTO ni aprobación sobre su contenido actual', p_regla, p_version;
  END IF;
  v_plazo := CASE WHEN v.impacto = 'NINGUNO' THEN 0
                  ELSE COALESCE(v.plazo_dias, nucleo_config_num_v1('NUCLEO.PLAZO_IMPLEMENTACION_DIAS')::int) END;
  PERFORM set_config('lf.nucleo_publicando', p_regla || ':' || p_version, true);
  UPDATE nucleo_regla_versiones SET vigente_hasta = now()
   WHERE regla = p_regla AND estado = 'PUBLICADA' AND vigente_hasta IS NULL;
  UPDATE nucleo_regla_versiones SET estado = 'PUBLICADA', publicada_desde = now(), exigible_desde = now() + make_interval(days => v_plazo)
   WHERE regla = p_regla AND version = p_version;
  PERFORM set_config('lf.nucleo_publicando', '', true);
  UPDATE nucleo_reglas SET estado = 'VIGENTE' WHERE codigo = p_regla AND estado <> 'VIGENTE';
  RETURN jsonb_build_object('regla', p_regla, 'version', p_version, 'exigible_en_dias', v_plazo);
END $function$;

CREATE VIEW plataforma.v_nucleo_cola_remediacion AS SELECT ult.regla,
    ult.version,
    ult.origen,
    ult.motivos,
    ult.created_at
   FROM (( SELECT DISTINCT ON (ev.regla) ev.regla,
            ev.version,
            ev.origen,
            ev.decision,
            ev.motivos,
            ev.created_at
           FROM ( SELECT nucleo_evaluaciones.regla,
                    nucleo_evaluaciones.version,
                    'EVALUACION'::text AS origen,
                    nucleo_evaluaciones.decision,
                    nucleo_evaluaciones.motivos,
                    nucleo_evaluaciones.created_at,
                    (nucleo_evaluaciones.id)::numeric AS secuencia
                   FROM plataforma.nucleo_evaluaciones
                UNION ALL
                 SELECT nucleo_decisiones.regla,
                    nucleo_decisiones.version,
                    'DECISION_DUENO'::text AS text,
                        CASE nucleo_decisiones.decision
                            WHEN 'RECHAZAR'::text THEN 'DEVUELTA'::text
                            ELSE 'APROBADA'::text
                        END AS "case",
                    jsonb_build_array(jsonb_build_object('dimension', 'DUENO', 'detalle', ((nucleo_decisiones.autoridad || ': '::text) || nucleo_decisiones.motivo))) AS jsonb_build_array,
                    nucleo_decisiones.created_at,
                    ((nucleo_decisiones.evaluacion_id)::numeric + 0.5)
                   FROM plataforma.nucleo_decisiones) ev
          ORDER BY ev.regla, ev.secuencia DESC) ult
     JOIN plataforma.nucleo_regla_versiones vv ON (((vv.regla = ult.regla) AND (vv.version = ult.version) AND (vv.estado = 'CANDIDATA'::text))))
  WHERE (ult.decision = 'DEVUELTA'::text);

CREATE TRIGGER trg_nucleo_pruebas_guardia BEFORE INSERT OR DELETE OR UPDATE ON plataforma.nucleo_regla_pruebas FOR EACH ROW EXECUTE FUNCTION plataforma.fn_nucleo_pruebas_guardia_v1();

CREATE TRIGGER trg_nucleo_versiones_alta_v1 BEFORE INSERT ON plataforma.nucleo_regla_versiones FOR EACH ROW EXECUTE FUNCTION plataforma.fn_nucleo_versiones_alta_v1();

CREATE TRIGGER trg_nucleo_versiones_inmutables_v1 BEFORE DELETE OR UPDATE ON plataforma.nucleo_regla_versiones FOR EACH ROW EXECUTE FUNCTION plataforma.fn_nucleo_versiones_inmutables_v1();

CREATE TRIGGER trg_nucleo_relaciones_sin_ciclo_v1 BEFORE INSERT OR UPDATE ON plataforma.nucleo_relaciones FOR EACH ROW EXECUTE FUNCTION plataforma.fn_nucleo_relaciones_sin_ciclo_v1();

CREATE TRIGGER trg_nucleo_decisiones_inmutable BEFORE DELETE OR UPDATE ON plataforma.nucleo_decisiones FOR EACH ROW EXECUTE FUNCTION plataforma.fn_nucleo_historial_inmutable_v1();

CREATE TRIGGER trg_nucleo_evaluaciones_inmutable BEFORE DELETE OR UPDATE ON plataforma.nucleo_evaluaciones FOR EACH ROW EXECUTE FUNCTION plataforma.fn_nucleo_historial_inmutable_v1();

CREATE TRIGGER trg_nucleo_hechos_columna_existe_v1 BEFORE INSERT OR UPDATE OF tabla_ref, columna_ref ON plataforma.nucleo_hechos FOR EACH ROW EXECUTE FUNCTION plataforma.fn_nucleo_hechos_columna_existe_v1();

CREATE TRIGGER trg_nucleo_implementaciones_guardia BEFORE INSERT OR DELETE OR UPDATE ON plataforma.nucleo_implementaciones FOR EACH ROW EXECUTE FUNCTION plataforma.fn_nucleo_implementaciones_guardia_v1();

CREATE TRIGGER trg_nucleo_juicios_inmutable BEFORE DELETE OR UPDATE ON plataforma.nucleo_juicios FOR EACH ROW EXECUTE FUNCTION plataforma.fn_nucleo_historial_inmutable_v1();

CREATE TRIGGER trg_nucleo_nodos_nivel_v1 BEFORE INSERT OR UPDATE OF padre, nivel ON plataforma.nucleo_nodos FOR EACH ROW EXECUTE FUNCTION plataforma.fn_nucleo_nodos_nivel_v1();

CREATE TRIGGER trg_nucleo_parametros_existe_v1 BEFORE INSERT OR UPDATE OF scope, config_key ON plataforma.nucleo_parametros FOR EACH ROW EXECUTE FUNCTION plataforma.fn_nucleo_parametros_existe_v1();

INSERT INTO plataforma.nucleo_casuisticas ("familia","naturaleza","codigo","descripcion","estado","forma") SELECT "familia","naturaleza","codigo","descripcion","estado","forma" FROM jsonb_populate_recordset(NULL::plataforma.nucleo_casuisticas,'[{"forma":"TODAS","codigo":"VALOR_TIPICO","estado":"ACTIVA","familia":null,"naturaleza":"DEFINICION","descripcion":"Un valor habitual produce el resultado definido"},{"forma":"TODAS","codigo":"VALOR_BORDE","estado":"ACTIVA","familia":null,"naturaleza":"DEFINICION","descripcion":"El valor en el borde del rango produce el resultado definido"},{"forma":"UMBRAL","codigo":"EN_EL_LIMITE","estado":"ACTIVA","familia":null,"naturaleza":"CONDUCTA","descripcion":"El dato vale exactamente lo que fija el parámetro"},{"forma":"UMBRAL","codigo":"BAJO_EL_LIMITE","estado":"ACTIVA","familia":null,"naturaleza":"CONDUCTA","descripcion":"El dato queda justo por debajo de lo que fija el parámetro"},{"forma":"UMBRAL","codigo":"SOBRE_EL_LIMITE","estado":"ACTIVA","familia":null,"naturaleza":"CONDUCTA","descripcion":"El dato queda justo por encima de lo que fija el parámetro"},{"forma":"CATEGORICA","codigo":"SE_CUMPLE","estado":"ACTIVA","familia":null,"naturaleza":"CONDUCTA","descripcion":"Una entrada que cumple la condición produce el efecto"},{"forma":"CATEGORICA","codigo":"NO_SE_CUMPLE","estado":"ACTIVA","familia":null,"naturaleza":"CONDUCTA","descripcion":"Una entrada que no cumple la condición no produce el efecto"}]'::jsonb);

INSERT INTO plataforma.nucleo_contrato_campos ("familia","campo") SELECT "familia","campo" FROM jsonb_populate_recordset(NULL::plataforma.nucleo_contrato_campos,'[{"campo":"codigo","familia":null},{"campo":"clave","familia":null},{"campo":"titulo","familia":null},{"campo":"descripcion","familia":null},{"campo":"familia","familia":null},{"campo":"naturaleza","familia":null},{"campo":"autoridad","familia":null},{"campo":"dueno","familia":null},{"campo":"alcance","familia":null},{"campo":"modo","familia":null},{"campo":"clase","familia":null},{"campo":"condicion","familia":null},{"campo":"efecto","familia":null},{"campo":"pruebas","familia":null},{"campo":"origen","familia":null},{"campo":"impacto","familia":null}]'::jsonb);

INSERT INTO plataforma.nucleo_contrato_casos ("caso","puerta","descripcion","entrada","esperado") SELECT "caso","puerta","descripcion","entrada","esperado" FROM jsonb_populate_recordset(NULL::plataforma.nucleo_contrato_casos,'[{"caso":"P01","puerta":"PROPUESTA","entrada":{},"esperado":{"fallidos":[],"resultado":"EVALUADA_SIN_ESCRIBIR"},"descripcion":"Una regla válida se acepta"},{"caso":"P02","puerta":"PROPUESTA","entrada":{"condicion":{"op":">=","der":{"lit":3},"izq":{"hecho":"zzt_intentos"}}},"esperado":{"fallidos":["Sin datos fijos"],"resultado":"RECHAZADA"},"descripcion":"Un valor fijo en la condición se rechaza"},{"caso":"P03","puerta":"PROPUESTA","entrada":{"titulo":""},"esperado":{"fallidos":["Campos obligatorios"],"resultado":"RECHAZADA"},"descripcion":"Un campo obligatorio vacío se rechaza"},{"caso":"P04","puerta":"PROPUESTA","entrada":{"familia":"NO_EXISTE"},"esperado":{"fallidos":["Familia existe"],"resultado":"RECHAZADA"},"descripcion":"Una familia inexistente se rechaza"},{"caso":"P05","puerta":"PROPUESTA","entrada":{"condicion":{"op":">=","der":{"param":"ZZT.MAX_INTENTOS"},"izq":{"hecho":"sueldo"}}},"esperado":{"fallidos":["Datos dentro del vocabulario"],"resultado":"RECHAZADA"},"descripcion":"Un dato fuera del vocabulario se rechaza"},{"caso":"P06","puerta":"PROPUESTA","entrada":{"condicion":{"op":">=","der":{"param":"ZZT.NO_EXISTE"},"izq":{"hecho":"zzt_intentos"}}},"esperado":{"fallidos":["Parámetros existen"],"resultado":"RECHAZADA"},"descripcion":"Un parámetro inexistente se rechaza"},{"caso":"P07","puerta":"PROPUESTA","entrada":{"condicion":"intentos >= 3"},"esperado":{"fallidos":["Condición bien formada"],"resultado":"RECHAZADA"},"descripcion":"Una condición mal formada se rechaza"},{"caso":"P08","puerta":"PROPUESTA","entrada":{"impacto":"NINGUNO"},"esperado":{"fallidos":["Impacto declarado"],"resultado":"RECHAZADA"},"descripcion":"Una regla nueva sin impacto se rechaza"},{"caso":"P09","puerta":"PROPUESTA","entrada":{"origen":{"ref":"EXEC-1","tipo":"OTRO","solicitante":"cliente"}},"esperado":{"fallidos":["Origen del cambio"],"resultado":"RECHAZADA"},"descripcion":"Un origen con tipo desconocido se rechaza"},{"caso":"P10","puerta":"PROPUESTA","entrada":{"tipo":"CAMBIO","codigo":"ZZT-NO-EXISTE"},"esperado":{"fallidos":["Regla a cambiar"],"resultado":"RECHAZADA"},"descripcion":"El cambio de una regla inexistente se rechaza"},{"caso":"L01","puerta":"LECTURA","entrada":{"nodo":"NO-EXISTE"},"esperado":{"error":"NUCLEO_NODO_INEXISTENTE"},"descripcion":"Un nodo inexistente devuelve error"},{"caso":"L02","puerta":"LECTURA","entrada":{"nodo":"ZZT-MOD-1"},"esperado":{"filas":0},"descripcion":"Un nodo válido sin reglas devuelve cero filas"}]'::jsonb);

INSERT INTO plataforma.nucleo_contratos ("puerta","version","funcion","descripcion","entrada","salida","estado") SELECT "puerta","version","funcion","descripcion","entrada","salida","estado" FROM jsonb_populate_recordset(NULL::plataforma.nucleo_contratos,'[{"estado":"VIGENTE","puerta":"LECTURA","salida":{"filas":["regla","clave","version","nodo_origen","modo","distancia","conflicto"]},"entrada":{"nodo":"text, código del árbol","fecha":"timestamptz, opcional (ahora)"},"funcion":"nucleo_reglas_efectivas_v1","version":1,"descripcion":"Reglas que aplican a un nodo en una fecha, incluidas las heredadas; única puerta de lectura"},{"estado":"VIGENTE","puerta":"JUICIO","salida":{"calidad":"0..1","version":"entero","juicio_id":"bigint","semantica":"0..1","coherencia":"0..1"},"entrada":{"juez":"text","modo":"INDEPENDIENTE|CONTEXTO_ACTUAL","regla":"text","puntajes":"{criterio:{puntaje 0..1, observacion}}","veredicto":"PASS|DEVOLVER","evidencia_ref":"text","hash_evaluado":"sha256 del paquete","llamadas_modelo":"entero","revisor_es_productor":"boolean"},"funcion":"nucleo_juicio_registrar_v1","version":1,"descripcion":"Registro del juicio semántico contra la rúbrica, atado al hash de la versión candidata y sus pruebas"},{"estado":"VIGENTE","puerta":"PROMOCION","salida":{"nota":"entero","motivos":"[{dimension,detalle}]","decision":"AUTO|MANUAL|DEVUELTA|BLOQUEADA","resultado":"PROMOVIDA_AUTO|PROMOVIDA_MANUAL|PENDIENTE_DECISION|RECHAZADA_POR_DUENO|DEVUELTA|BLOQUEADA|NO_APLICA"},"entrada":{"regla":"text","decision":"opcional {decision APROBAR|RECHAZAR, autoridad, motivo}"},"funcion":"nucleo_regla_promover_v1","version":1,"descripcion":"Evalúa la versión candidata y la publica si corresponde (AUTO) o con decisión de una autoridad (MANUAL)"},{"estado":"VIGENTE","puerta":"DESCARTE","salida":{"regla":"text","estado":"DESCARTADA","version":"entero"},"entrada":{"regla":"text","motivo":"text, mínimo 10 caracteres","autoridad":"text"},"funcion":"nucleo_version_descartar_v1","version":1,"descripcion":"Descarta la versión candidata de una regla con autoridad y motivo; libera la regla para un cambio nuevo"},{"estado":"VIGENTE","puerta":"COLA","salida":{"filas":["nodo","regla","version_implementada","version_pendiente","exigible_desde","estado AL_DIA|EN_PLAZO|DESFASADO"]},"entrada":{"nodo":"text, opcional","fecha":"timestamptz, opcional"},"funcion":"nucleo_cola_trabajo_v1","version":1,"descripcion":"Estado de implementación de cada regla efectiva en cada nodo hoja"},{"estado":"VIGENTE","puerta":"REVALIDACION","salida":{"filas":["regla","version","motivo CONTRATO|PRUEBAS|PARAMETRO","detalle"]},"entrada":{},"funcion":"nucleo_revalidacion_v1","version":1,"descripcion":"Versiones vigentes o candidatas que dejaron de cumplir el contrato, sus pruebas o sus parámetros"},{"estado":"VIGENTE","puerta":"PROPUESTA","salida":{"tipo":"NUEVA|CAMBIO|REVISION","avisos":"entero","version":"entero o null","controles":"[{n,control,ok,bloqueante,detalle}]","resultado":"CANDIDATA|RECHAZADA|EVALUADA_SIN_ESCRIBIR","bloqueantes":"entero","clasificacion":"NUEVA|ESPECIALIZA x|DUPLICADO_DE x|NUEVA_VERSION_DE x"},"entrada":{"tipo":"NUEVA|CAMBIO|REVISION","origen":"{tipo IG|CHAT|PERSONA|MIGRACION, ref, solicitante}","aplicar":"boolean, false = solo evaluar","impacto":"NINGUNO|REVISAR|IMPLEMENTAR","pruebas":"[{casuistica,entrada,esperado}]","condicion":"árbol {op,izq,der} con hojas {hecho},{param},{lit}","plazo_dias":"entero, opcional","obligatorios":"ver nucleo_contrato_campos (globales y de la familia)","hash_anterior":"sha256 requerido para REVISION","motivo_revision":"texto de al menos 10 caracteres para REVISION","version_anterior":"entero requerido para REVISION"},"funcion":"nucleo_regla_proponer_v1","version":2,"descripcion":"Puerta gobernada de propuesta: NUEVA, CAMBIO y REVISION atómica de candidata nunca publicada"},{"estado":"REEMPLAZADO","puerta":"PROPUESTA","salida":{"tipo":"NUEVA|CAMBIO","avisos":"entero","version":"entero o null","controles":"[{n,control,ok,bloqueante,detalle}]","resultado":"CANDIDATA|RECHAZADA|EVALUADA_SIN_ESCRIBIR","bloqueantes":"entero","clasificacion":"NUEVA|ESPECIALIZA x|DUPLICADO_DE x|NUEVA_VERSION_DE x"},"entrada":{"tipo":"NUEVA|CAMBIO","origen":"{tipo IG|CHAT|PERSONA|MIGRACION, ref, solicitante}","aplicar":"boolean, false = solo evaluar","impacto":"NINGUNO|REVISAR|IMPLEMENTAR","pruebas":"[{casuistica,entrada,esperado}]","condicion":"árbol {op,izq,der} con hojas {hecho},{param},{lit}","plazo_dias":"entero, opcional","obligatorios":"ver nucleo_contrato_campos (globales y de la familia)"},"funcion":"nucleo_regla_proponer_v1","version":1,"descripcion":"Alta (NUEVA) o cambio (CAMBIO) de una regla; aplica los controles y deja una versión candidata; única puerta de escritura"},{"estado":"VIGENTE","puerta":"DEPRECACION","salida":{"regla":"text","estado":"DEPRECADA","motivo":"text","version":"integer","autoridad":"text","hash_version":"sha256","vigente_hasta":"timestamptz"},"entrada":{"regla":"text","motivo":"text >=10","version":"integer","autoridad":"vigente","hash_version":"sha256"},"funcion":"nucleo_regla_deprecar_v1","version":1,"descripcion":"Cierra una versión publicada y pasa exclusivamente de VIGENTE a DEPRECADA, con historial; no retira."}]'::jsonb);

INSERT INTO plataforma.nucleo_errores ("codigo","puerta","significado","accion") SELECT "codigo","puerta","significado","accion" FROM jsonb_populate_recordset(NULL::plataforma.nucleo_errores,'[{"accion":"Usar un código de nucleo_nodos","codigo":"NUCLEO_NODO_INEXISTENTE","puerta":"LECTURA","significado":"El nodo pedido no existe en el árbol de alcance"},{"accion":"Revisar el código de la regla","codigo":"NUCLEO_REGLA_INEXISTENTE","puerta":"PROMOCION","significado":"La regla indicada no existe"},{"accion":"Registrar el valor en la configuración global","codigo":"NUCLEO_EVAL_CONFIG_FALTA","puerta":"PROMOCION","significado":"Falta un peso, umbral o plazo en la configuración de la instancia"},{"accion":"Corregir los pesos en la configuración","codigo":"NUCLEO_EVAL_PESOS_INVALIDOS","puerta":"PROMOCION","significado":"Los pesos de la evaluación no suman 100"},{"accion":"Corregir los umbrales en la configuración","codigo":"NUCLEO_EVAL_UMBRALES_INVALIDOS","puerta":"PROMOCION","significado":"El umbral de revisión es mayor que el automático"},{"accion":"Agregar el dato a la entrada de la prueba","codigo":"NUCLEO_EVAL_HECHO_SIN_VALOR","puerta":"PROPUESTA","significado":"Una prueba no trae valor para un dato de la condición"},{"accion":"Corregir la forma de la condición","codigo":"NUCLEO_EVAL_NODO_INVALIDO","puerta":"PROPUESTA","significado":"La condición tiene un nodo que no es un objeto"},{"accion":"Registrar el parámetro o corregir su nombre","codigo":"NUCLEO_EVAL_PARAM_INEXISTENTE","puerta":"PROPUESTA","significado":"La condición o una prueba usa un parámetro que no existe"},{"accion":"Volver a juzgar con el hash actual","codigo":"NUCLEO_JUICIO_HASH_DISTINTO","puerta":"JUICIO","significado":"El juez evaluó un contenido distinto del vigente"},{"accion":"Puntuar todos los criterios activos y observar los menores que 1","codigo":"NUCLEO_JUICIO_RUBRICA_INCOMPLETA","puerta":"JUICIO","significado":"Falta un criterio de la rúbrica o su observación"},{"accion":"Proponer una versión antes de juzgar","codigo":"NUCLEO_JUICIO_SIN_VERSION_CANDIDATA","puerta":"JUICIO","significado":"La regla no tiene una versión candidata que juzgar"},{"accion":"Corregir el veredicto o los puntajes","codigo":"NUCLEO_JUICIO_VEREDICTO_INCOHERENTE","puerta":"JUICIO","significado":"Veredicto PASS con una dimensión bajo el umbral"},{"accion":"Usar una autoridad vigente de nucleo_autoridades","codigo":"NUCLEO_DECISION_AUTORIDAD_NO_VIGENTE","puerta":"PROMOCION","significado":"La autoridad de la decisión no está vigente"},{"accion":"Atender los motivos de la evaluación","codigo":"NUCLEO_DECISION_NO_APLICA","puerta":"PROMOCION","significado":"Se envió una decisión humana para una evaluación que no es MANUAL"},{"accion":"Revisar el estado de la versión","codigo":"NUCLEO_PUBLICAR_NO_CANDIDATA","puerta":"PROMOCION","significado":"La versión a publicar no está candidata"},{"accion":"Promover por nucleo_regla_promover_v1","codigo":"NUCLEO_PUBLICAR_SIN_PROMOCION","puerta":"PROMOCION","significado":"La versión no tiene evaluación AUTO ni aprobación sobre su contenido actual"},{"accion":"Usar una autoridad vigente","codigo":"NUCLEO_DESCARTE_AUTORIDAD_NO_VIGENTE","puerta":"DESCARTE","significado":"La autoridad del descarte no está vigente"},{"accion":"Revisar la regla","codigo":"NUCLEO_DESCARTE_SIN_CANDIDATA","puerta":"DESCARTE","significado":"La regla no tiene versión candidata que descartar"},{"accion":"Indicar un motivo de al menos 10 caracteres","codigo":"NUCLEO_DESCARTE_SIN_MOTIVO","puerta":"DESCARTE","significado":"Falta el motivo del descarte"},{"accion":"El historial solo admite inserciones","codigo":"NUCLEO_HISTORIAL_INMUTABLE","puerta":"INTERNO","significado":"Se intentó cambiar o borrar un registro de historial"},{"accion":"Registrar solo versiones publicadas","codigo":"NUCLEO_IMPLEMENTACION_VERSION_NO_PUBLICADA","puerta":"COLA","significado":"Se registró la implementación de una versión no publicada"},{"accion":"Las pruebas se registran con su versión; proponer un cambio","codigo":"NUCLEO_PRUEBA_FUERA_DE_VERSION","puerta":"PROPUESTA","significado":"Se agregaron pruebas a una versión ya registrada"},{"accion":"Proponer un cambio de la regla","codigo":"NUCLEO_PRUEBA_INMUTABLE","puerta":"INTERNO","significado":"Se intentó cambiar o borrar una prueba"},{"accion":"Registrar por la puerta de propuesta","codigo":"NUCLEO_VERSION_ALTA_INVALIDA","puerta":"INTERNO","significado":"Una versión intentó nacer publicada o con fechas"},{"accion":"Proponer un cambio de la regla","codigo":"NUCLEO_VERSION_INMUTABLE","puerta":"INTERNO","significado":"Se intentó cambiar el contenido de una versión"},{"accion":"Usar las puertas de promoción o descarte","codigo":"NUCLEO_VERSION_TRANSICION_FUERA_DE_RUTA","puerta":"INTERNO","significado":"Se cambió el estado de una versión sin pasar por promoción o descarte"},{"accion":"Revisar el ciclo CANDIDATA, PUBLICADA, DESCARTADA","codigo":"NUCLEO_VERSION_TRANSICION_INVALIDA","puerta":"INTERNO","significado":"Transición de estado de versión no permitida"},{"accion":"Respetar GLOBAL, AMBITO, MODULO, PANTALLA, COMPONENTE","codigo":"NUCLEO_NODO_NIVEL_INVALIDO","puerta":"INTERNO","significado":"Un nodo cuelga de otro de nivel igual o inferior"},{"accion":"Crear primero el parámetro","codigo":"NUCLEO_PARAMETRO_INEXISTENTE","puerta":"INTERNO","significado":"Se registraron metadatos de un parámetro que no existe en la configuración"},{"accion":"Revisar las relaciones entre reglas","codigo":"NUCLEO_RELACION_CICLO","puerta":"INTERNO","significado":"Una dependencia o reemplazo cerraría un ciclo"},{"accion":"Corregir tabla y columna de referencia","codigo":"NUCLEO_HECHO_COLUMNA_INEXISTENTE","puerta":"INTERNO","significado":"Un hecho apunta a una columna que no existe"},{"accion":"Revisar el divisor o agregar una condición que lo excluya","codigo":"NUCLEO_EVAL_DIVISION_CERO","puerta":"PROPUESTA","significado":"Un cálculo divide entre cero con los valores de la prueba"},{"accion":"Entregar el dato como lista en la entrada de la prueba","codigo":"NUCLEO_EVAL_LISTA_INVALIDA","puerta":"PROPUESTA","significado":"La suma recibió algo que no es una lista"},{"accion":"Corregir el dato o el campo que se suma","codigo":"NUCLEO_EVAL_NO_NUMERICO","puerta":"PROPUESTA","significado":"Un cálculo recibió un valor que no es número (o un elemento de la lista sin el campo)"},{"accion":"Corregir el parámetro de decimales","codigo":"NUCLEO_EVAL_DECIMALES_INVALIDOS","puerta":"PROPUESTA","significado":"Los decimales del redondeo no son un entero entre 0 y 10"},{"accion":"Usar y, o, no, =, !=, >, >=, <, <=, +, -, *, /, max, min, suma o redondeo","codigo":"NUCLEO_EVAL_OPERADOR_INVALIDO","puerta":"PROPUESTA","significado":"La condición usa un operador desconocido"},{"accion":"Releer versión y hash antes de reintentar","codigo":"NUCLEO_REVISION_VERSION_CONFLICT","puerta":"PROPUESTA","significado":"Cambió la versión candidata mientras se revisaba"},{"accion":"Releer la aplicación sin crear otra ruta de escritura","codigo":"NUCLEO_REVISION_SCOPE_CONFLICT","puerta":"PROPUESTA","significado":"La aplicación de alcance cambió durante la revisión"},{"accion":"Verificar la autoridad correspondiente; no sustituirla.","codigo":"NUCLEO_DEPRECAR_AUTORIDAD_NO_VIGENTE","puerta":"DEPRECACION","significado":"La autoridad indicada no está vigente"},{"accion":"Resolver la candidata por la ruta autorizada antes de deprecar.","codigo":"NUCLEO_DEPRECAR_CANDIDATA_PENDIENTE","puerta":"DEPRECACION","significado":"La regla tiene una candidata pendiente"},{"accion":"Abortar y verificar estado, versión y vigencia.","codigo":"NUCLEO_DEPRECAR_CIERRE_INEXACTO","puerta":"DEPRECACION","significado":"No se cerró exactamente una versión"},{"accion":"Evaluar dependencia y obtener autorización para resolverla.","codigo":"NUCLEO_DEPRECAR_DEPENDIENTE_VIGENTE","puerta":"DEPRECACION","significado":"Una regla vigente depende de esta regla"},{"accion":"Abortar y comprobar estado y concurrencia.","codigo":"NUCLEO_DEPRECAR_ESTADO_INEXACTO","puerta":"DEPRECACION","significado":"No se cambió exactamente una identidad vigente"},{"accion":"No deprecar candidatas, borradores, deprecadas o retiradas.","codigo":"NUCLEO_DEPRECAR_NO_VIGENTE","puerta":"DEPRECACION","significado":"La identidad no está vigente"},{"accion":"Registrar un motivo concreto de la decisión autorizada.","codigo":"NUCLEO_DEPRECAR_SIN_MOTIVO","puerta":"DEPRECACION","significado":"El motivo no cumple la longitud mínima"},{"accion":"Releer la publicación vigente y validar el hash antes de solicitar deprecación.","codigo":"NUCLEO_DEPRECAR_VERSION_OBSOLETA","puerta":"DEPRECACION","significado":"La versión/hash no coincide con la publicación abierta"}]'::jsonb);

INSERT INTO plataforma.nucleo_rubrica ("codigo","dimension","criterio","estado") SELECT "codigo","dimension","criterio","estado" FROM jsonb_populate_recordset(NULL::plataforma.nucleo_rubrica,'[{"codigo":"CAL_CLARIDAD","estado":"ACTIVO","criterio":"El título y la descripción se entienden sin contexto adicional","dimension":"CALIDAD"},{"codigo":"CAL_ACCIONABLE","estado":"ACTIVO","criterio":"Dice qué ocurre cuando se cumple: efecto observable para el usuario o el sistema","dimension":"CALIDAD"},{"codigo":"CAL_ALCANCE","estado":"ACTIVO","criterio":"El alcance declarado corresponde a dónde debe aplicar según el texto","dimension":"CALIDAD"},{"codigo":"SEM_NO_DUPLICA","estado":"ACTIVO","criterio":"No repite por significado otra regla vigente o candidata, aunque esté escrita distinto","dimension":"SEMANTICA"},{"codigo":"SEM_NO_CONTRADICE","estado":"ACTIVO","criterio":"No contradice otra regla vigente del mismo alcance o de sus ancestros","dimension":"SEMANTICA"},{"codigo":"COH_TEXTO_CONDICION","estado":"ACTIVO","criterio":"La condición expresa exactamente lo que dice el texto, sin más ni menos","dimension":"COHERENCIA"},{"codigo":"COH_EFECTO","estado":"ACTIVO","criterio":"El efecto declarado coincide con lo que el texto dice que ocurre","dimension":"COHERENCIA"}]'::jsonb);

INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,description) VALUES
 ('NUCLEO','AMBITOS_BACKEND','[]','JSON','REAL','Configuración del motor homologado; instancia Plataforma'),
 ('NUCLEO','AMBITOS_PANTALLA','[]','JSON','REAL','Configuración del motor homologado; instancia Plataforma'),
 ('NUCLEO','EFECTOS_CONDUCTA','["BLOQUEAR","RECHAZAR","AVISAR","EXIGIR","PERMITIR","OCULTAR","MOSTRAR"]','JSON','REAL','Configuración del motor homologado; instancia Plataforma'),
 ('NUCLEO','EFECTOS_DEFINICION','["CALCULAR","CLASIFICAR","DEFINIR","FORMATEAR"]','JSON','REAL','Configuración del motor homologado; instancia Plataforma'),
 ('NUCLEO','LITERALES_PERMITIDOS','[0, true, false]','JSON','REAL','Configuración del motor homologado; instancia Plataforma'),
 ('NUCLEO','PLAZO_IMPLEMENTACION_DIAS','15','INTEGER','REAL','Configuración del motor homologado; instancia Plataforma'),
 ('NUCLEO_EVAL','DIAS_FRESCURA','90','INTEGER','REAL','Configuración del motor homologado; instancia Plataforma'),
 ('NUCLEO_EVAL','FAMILIAS_SIEMPRE_MANUAL','[]','JSON','REAL','Configuración del motor homologado; instancia Plataforma'),
 ('NUCLEO_EVAL','FRESCURA_VENCIDA','0.5','DECIMAL','REAL','Configuración del motor homologado; instancia Plataforma'),
 ('NUCLEO_EVAL','PESO_CALIDAD','20','INTEGER','REAL','Configuración del motor homologado; instancia Plataforma'),
 ('NUCLEO_EVAL','PESO_FRESCURA','10','INTEGER','REAL','Configuración del motor homologado; instancia Plataforma'),
 ('NUCLEO_EVAL','PESO_JUICIO','20','INTEGER','REAL','Configuración del motor homologado; instancia Plataforma'),
 ('NUCLEO_EVAL','PESO_PROFUNDIDAD','30','INTEGER','REAL','Configuración del motor homologado; instancia Plataforma'),
 ('NUCLEO_EVAL','PESO_SEMANTICA','20','INTEGER','REAL','Configuración del motor homologado; instancia Plataforma'),
 ('NUCLEO_EVAL','TIPOS_SIEMPRE_MANUAL','[]','JSON','REAL','Configuración del motor homologado; instancia Plataforma'),
 ('NUCLEO_EVAL','UMBRAL_AUTO','85','INTEGER','REAL','Configuración del motor homologado; instancia Plataforma'),
 ('NUCLEO_EVAL','UMBRAL_DIMENSION','0.8','DECIMAL','REAL','Configuración del motor homologado; instancia Plataforma'),
 ('NUCLEO_EVAL','UMBRAL_MANUAL','60','INTEGER','REAL','Configuración del motor homologado; instancia Plataforma');

INSERT INTO plataforma.nucleo_nodos(codigo,nivel,nota) VALUES('GLOBAL','GLOBAL','Raíz independiente de Plataforma');

ALTER TABLE plataforma.config_global ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.config_global FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_aplicaciones ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_aplicaciones FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_autoridades ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_autoridades FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_casuisticas ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_casuisticas FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_contrato_campos ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_contrato_campos FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_contrato_casos ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_contrato_casos FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_contratos ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_contratos FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_decisiones ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_decisiones FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_deprecaciones ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_deprecaciones FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_errores ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_errores FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_evaluaciones ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_evaluaciones FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_familia_vocabulario ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_familia_vocabulario FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_familias ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_familias FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_hechos ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_hechos FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_implementaciones ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_implementaciones FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_juicios ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_juicios FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_nodos ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_nodos FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_parametros ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_parametros FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_regla_pruebas ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_regla_pruebas FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_regla_versiones ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_regla_versiones FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_reglas ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_reglas FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_relaciones ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_relaciones FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

ALTER TABLE plataforma.nucleo_rubrica ENABLE ROW LEVEL SECURITY;

CREATE POLICY deny_direct_client_access ON plataforma.nucleo_rubrica FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

REVOKE ALL ON SCHEMA plataforma FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON ALL TABLES IN SCHEMA plataforma FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON ALL SEQUENCES IN SCHEMA plataforma FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA plataforma FROM PUBLIC, anon, authenticated, service_role;

DO $readback$ BEGIN IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='supabase_read_only_user') THEN GRANT USAGE ON SCHEMA plataforma TO supabase_read_only_user; GRANT SELECT ON ALL TABLES IN SCHEMA plataforma TO supabase_read_only_user; END IF; END $readback$;

COMMIT;
