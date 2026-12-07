\set ON_ERROR_STOP on
SELECT current_database()='lf_sc16b_sandbox' AND current_setting('server_version_num')::int BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AND to_regclass('saly.creative_renders_v1') IS NULL AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
CREATE ROLE anon; CREATE ROLE authenticated;
CREATE SCHEMA saly;
CREATE TABLE saly.proyecto(id bigint PRIMARY KEY,codigo text);
CREATE TABLE saly.creative_orders(id bigint PRIMARY KEY,project_id bigint,scope_json jsonb);
CREATE TABLE saly.creative_render_copy_v1(order_id bigint PRIMARY KEY,copy jsonb);
CREATE TABLE saly.creative_renders_v1(id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,order_id bigint,layout text,spec_sha256 text,png_sha256 text,width integer,height integer,render_receipt jsonb);
CREATE FUNCTION saly.append_only() RETURNS trigger LANGUAGE plpgsql AS $test$ BEGIN RAISE EXCEPTION 'SALY_RENDER_REGISTRY_APPEND_ONLY'; END $test$;
CREATE TRIGGER append_only BEFORE UPDATE OR DELETE ON saly.creative_renders_v1 FOR EACH ROW EXECUTE FUNCTION saly.append_only();
\i :migration_path
BEGIN;
INSERT INTO saly.proyecto VALUES(1,'SALY-001');
INSERT INTO saly.creative_orders VALUES(1,1,'{"state_code":"DEFAULT"}');
INSERT INTO saly.creative_render_copy_v1 VALUES(1,'{"title":"Confirmación"}');
INSERT INTO saly.creative_renders_v1(order_id,layout,spec_sha256,png_sha256,width,height,render_receipt)
VALUES(1,'SCREEN',repeat('a',64),repeat('b',64),800,400,'{}');
DO $test$
DECLARE p jsonb; r saly.creative_renders_v1%ROWTYPE; h text:=repeat('b',64); a text:=repeat('c',64); b text:=repeat('d',64);
BEGIN
 p:=jsonb_build_object('spec',jsonb_build_object('revision',repeat('a',64),'state','DEFAULT'),'sealed_copy','{"title":"Confirmación"}'::jsonb,
 'image',jsonb_build_object('business','SALY','screen','SCREEN','state','DEFAULT','sha256',h,'width',800,'height',400),
 'ocr',jsonb_build_object('business','SALY','image_sha256',h,'coverage','FULL','method','TESSERACT_FULL_RASTER_PSM11_AND_PSM3_V1','scanned_bounds','[0,0,800,400]'::jsonb,'raw_tsv_sha256',a,'secondary_tsv_sha256',b,'ref','ocr://saly/tesseract/'||h||'/'||a,'coverage_ref','ocr://saly/full-raster/'||h||'/'||a||'/'||b,'items','[{"id":"1","region":"title","raw":"Confirmacion","ref":"ocr://1","bbox":[1,1,100,20],"certainty":"CONFIRMED"}]'::jsonb));
 INSERT INTO saly.creative_renders_v1(order_id,layout,spec_sha256,png_sha256,width,height,render_receipt)
 VALUES(1,'SCREEN',repeat('a',64),h,800,400,jsonb_build_object('visible_text_check',p)) RETURNING * INTO r;
 IF r.render_receipt#>>'{visible_text_check,image,ref}' IS DISTINCT FROM 'supabase://saly/creative_renders_v1/'||r.id OR r.render_receipt#>>'{visible_text_check,copy_sha256}' IS DISTINCT FROM encode(sha256(convert_to('{"title":"Confirmación"}'::jsonb::text,'UTF8')),'hex') OR r.render_receipt#>'{visible_text_check,sealed_copy}' IS NOT NULL THEN RAISE EXCEPTION 'SC16B_READBACK_INVALID'; END IF;
 BEGIN
  INSERT INTO saly.creative_renders_v1(order_id,layout,spec_sha256,png_sha256,width,height,render_receipt) VALUES(1,'SCREEN',repeat('a',64),h,800,400,jsonb_build_object('visible_text_check',jsonb_set(p,'{ocr,coverage}','"PARTIAL"')));
  RAISE EXCEPTION 'SC16B_EXPECTED_REJECTION_NOT_RAISED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'SC16B_VISIBLE_TEXT_SOURCE_BINDING_INVALID' THEN RAISE; END IF; END;
 BEGIN
  INSERT INTO saly.creative_renders_v1(order_id,layout,spec_sha256,png_sha256,width,height,render_receipt) VALUES(1,'SCREEN',repeat('a',64),h,800,400,jsonb_build_object('visible_text_check',jsonb_set(p,'{sealed_copy,title}','"Otra cosa"')));
  RAISE EXCEPTION 'SC16B_EXPECTED_REJECTION_NOT_RAISED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'SC16B_VISIBLE_TEXT_SOURCE_BINDING_INVALID' THEN RAISE; END IF; END;
 BEGIN
  UPDATE saly.creative_renders_v1 SET render_receipt='{}' WHERE id=r.id;
  RAISE EXCEPTION 'SC16B_APPEND_ONLY_NOT_RAISED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'SALY_RENDER_REGISTRY_APPEND_ONLY' THEN RAISE; END IF; END;
 IF (SELECT render_receipt FROM saly.creative_renders_v1 WHERE id=1)<>'{}'::jsonb THEN RAISE EXCEPTION 'SC16B_LEGACY_CHANGED'; END IF;
END $test$;
ROLLBACK;
SELECT 'SC16B_PG17_PASS';
