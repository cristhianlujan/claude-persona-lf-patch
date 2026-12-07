\set ON_ERROR_STOP on
SELECT current_database()='lf_sc16b_private_sandbox' AND current_setting('server_version_num')::int BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AND to_regclass('lf_ops.pantalla_artefactos') IS NULL AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE SCHEMA lf_ops; CREATE SCHEMA storage; CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE TABLE lf_ops.pantalla_artefactos(id bigint PRIMARY KEY,pantalla_id integer,is_current boolean,status text,artifact_type text,access_level text,storage_provider text,storage_bucket text,storage_object_path text,checksum_sha256 text,storage_metadata jsonb);
CREATE TABLE lf_ops.pantallas(id integer PRIMARY KEY,codigo text,version text,activa boolean,source_decision_number bigint);
CREATE TABLE public.lf_decisiones_gov(decision_number bigint PRIMARY KEY,estado_normalizado text,raw_payload jsonb);
CREATE TABLE lf_ops.pantalla_elementos(element_id bigint PRIMARY KEY,pantalla_id integer,source_refs jsonb,status text);
CREATE TABLE lf_ops.campos_pantallas(id bigint PRIMARY KEY,pantalla_id integer,label_visible text,placeholder text,visibility_mode text);
CREATE TABLE lf_ops.reglas(id bigint PRIMARY KEY,codigo text,descripcion text,estado text);
CREATE VIEW lf_ops.v_reglas_compat_v1 AS SELECT * FROM lf_ops.reglas;
CREATE TABLE storage.buckets(id text PRIMARY KEY,public boolean);
CREATE TABLE storage.objects(bucket_id text,name text);
\i :migration_path
INSERT INTO lf_ops.pantalla_artefactos VALUES(52,57,true,'VIGENTE','SCREENSHOT','PRIVATE','GOOGLE_DRIVE','drive','synthetic',:'image_sha','{"owner_approved":true,"state_variant":"A_NORMAL","drive_file_id":"synthetic","raster_width_px":1586,"raster_height_px":992,"keep":true}');
INSERT INTO lf_ops.pantallas VALUES(57,'ONB_004','v0.4',true,114);
INSERT INTO public.lf_decisiones_gov VALUES(114,'VIGENTE','{"screen":"ONB_004","version":"v0.4","owner_approved":true,"artifacts":["synthetic"]}');
INSERT INTO lf_ops.pantalla_elementos VALUES
 (78,57,'["label:synthetic help"]','CANDIDATO'),(81,57,'["copy:Synthetic heading"]','VIGENTE'),(82,57,'["copy:synthetic subtitle"]','VIGENTE'),(92,57,'["label:Synthetic cta"]','VIGENTE'),(94,57,'["label:synthetic privacy"]','CANDIDATO'),(95,57,'["label:synthetic terms"]','CANDIDATO'),(96,57,'["copy:© 2026 Synthetic brand"]','VIGENTE');
INSERT INTO lf_ops.campos_pantallas VALUES (266,57,'Synthetic name_label','synthetic placeholder','VISIBLE'),(267,57,'synthetic email','synthetic placeholder','VISIBLE'),(268,57,'synthetic checkbox',null,'VISIBLE'),(269,57,'synthetic marketing',null,'VISIBLE');
INSERT INTO lf_ops.reglas VALUES(579,'REG_ONB004_STEPPER_4_001','etiqueta Synthetic step y cuatro segmentos','VIGENTE');
INSERT INTO storage.buckets VALUES('lf-operational-assets',false);
DO $test$
BEGIN
 BEGIN PERFORM public.lf_ui_visible_text_lf_context_v1(52); RAISE EXCEPTION 'MISSING_OBJECT_NOT_REJECTED'; EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'SC16B_LF_PRIVATE_STORAGE_OBJECT_REQUIRED' THEN RAISE; END IF; END;
 BEGIN PERFORM public.lf_ui_visible_text_lf_context_v1(53); RAISE EXCEPTION 'SCOPE_NOT_REJECTED'; EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'SC16B_LF_SCOPE_INVALID' THEN RAISE; END IF; END;
END $test$;
INSERT INTO storage.objects VALUES('lf-operational-assets','screens/client/onboarding/ONB_004/DESKTOP/'||:'image_sha'||'.png');
DO $test$
DECLARE c jsonb; 
BEGIN
 c:=public.lf_ui_visible_text_lf_context_v1(52);
 IF jsonb_array_length(c#>'{spec,items}')<>15 OR c#>>'{spec,revision}'<>encode(extensions.digest(convert_to(((c->'spec')-'revision')::text,'UTF8'),'sha256'),'hex') THEN RAISE EXCEPTION 'SPEC_BINDING_FAILED'; END IF;
 IF has_function_privilege('anon','public.lf_ui_visible_text_lf_context_v1(bigint)','EXECUTE') THEN RAISE EXCEPTION 'PUBLIC_READ_ALLOWED'; END IF;
END $test$;
SELECT 'SC16B_LF_CONTEXT_PG17_PASS';
