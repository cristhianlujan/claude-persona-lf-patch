-- SC-16B SALY: only new INSERTs with full-raster OCR evidence.
-- The existing OIDC RECORD gate still validates material bytes and sealed spec.
-- No UPDATE to append-only history, no change to handler, selector or child.
BEGIN;
CREATE FUNCTION saly.creative_render_visible_text_bind_v1()
RETURNS trigger LANGUAGE plpgsql
SET search_path TO 'pg_catalog','saly','pg_temp'
AS $sc16b$
DECLARE
 p jsonb:=NEW.render_receipt->'visible_text_check';
 cp jsonb; st text; project text; ob jsonb; bb jsonb;
BEGIN
 IF p IS NULL THEN RETURN NEW; END IF;
 SELECT c.copy,o.scope_json->>'state_code',pr.codigo INTO cp,st,project
 FROM saly.creative_render_copy_v1 c JOIN saly.creative_orders o ON o.id=c.order_id
 JOIN saly.proyecto pr ON pr.id=o.project_id WHERE c.order_id=NEW.order_id;
 IF NOT FOUND OR project IS DISTINCT FROM 'SALY-001' OR nullif(st,'') IS NULL
 OR jsonb_typeof(cp) IS DISTINCT FROM 'object' OR cp='{}'::jsonb
 OR jsonb_typeof(p) IS DISTINCT FROM 'object'
 OR p#>>'{spec,revision}' IS DISTINCT FROM NEW.spec_sha256
 OR p#>>'{spec,state}' IS DISTINCT FROM st
 OR p->'sealed_copy' IS DISTINCT FROM cp
 OR p#>>'{image,business}' IS DISTINCT FROM 'SALY'
 OR p#>>'{image,screen}' IS DISTINCT FROM NEW.layout
 OR p#>>'{image,state}' IS DISTINCT FROM st
 OR p#>>'{image,sha256}' IS DISTINCT FROM NEW.png_sha256
 OR p#>'{image,width}' IS DISTINCT FROM to_jsonb(NEW.width)
 OR p#>'{image,height}' IS DISTINCT FROM to_jsonb(NEW.height)
 OR p#>>'{ocr,business}' IS DISTINCT FROM 'SALY'
 OR p#>>'{ocr,image_sha256}' IS DISTINCT FROM NEW.png_sha256
 OR p#>>'{ocr,coverage}' IS DISTINCT FROM 'FULL'
 OR p#>>'{ocr,method}' IS DISTINCT FROM 'TESSERACT_FULL_RASTER_PSM11_AND_PSM3_V1'
 OR p#>'{ocr,scanned_bounds}' IS DISTINCT FROM jsonb_build_array(0,0,NEW.width,NEW.height)
 OR coalesce(p#>>'{ocr,raw_tsv_sha256}','') !~ '^[0-9a-f]{64}$'
 OR coalesce(p#>>'{ocr,secondary_tsv_sha256}','') !~ '^[0-9a-f]{64}$'
 OR p#>>'{ocr,ref}' IS DISTINCT FROM 'ocr://saly/tesseract/'||NEW.png_sha256||'/'||(p#>>'{ocr,raw_tsv_sha256}')
 OR p#>>'{ocr,coverage_ref}' IS DISTINCT FROM 'ocr://saly/full-raster/'||NEW.png_sha256||'/'||(p#>>'{ocr,raw_tsv_sha256}')||'/'||(p#>>'{ocr,secondary_tsv_sha256}')
 OR jsonb_typeof(p#>'{ocr,items}') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'SC16B_VISIBLE_TEXT_SOURCE_BINDING_INVALID'; END IF;
 FOR ob IN SELECT value FROM jsonb_array_elements(p#>'{ocr,items}') LOOP
  bb:=ob->'bbox';
  IF jsonb_typeof(bb) IS DISTINCT FROM 'array' OR nullif(btrim(ob->>'id'),'') IS NULL
  OR nullif(btrim(ob->>'region'),'') IS NULL OR nullif(btrim(ob->>'raw'),'') IS NULL
  OR nullif(btrim(ob->>'ref'),'') IS NULL OR coalesce(ob->>'certainty','') NOT IN ('CONFIRMED','UNCERTAIN')
  THEN RAISE EXCEPTION 'SC16B_OCR_ITEM_INVALID'; END IF;
  IF jsonb_array_length(bb)<>4 OR EXISTS(SELECT 1 FROM jsonb_array_elements(bb) z WHERE jsonb_typeof(z)<>'number' OR z::text !~ '^(0|[1-9][0-9]{0,8})$')
  THEN RAISE EXCEPTION 'SC16B_OCR_BBOX_INVALID'; END IF;
  IF (bb->>2)::numeric<=0 OR (bb->>3)::numeric<=0 OR (bb->>0)::numeric+(bb->>2)::numeric>NEW.width OR (bb->>1)::numeric+(bb->>3)::numeric>NEW.height
  THEN RAISE EXCEPTION 'SC16B_OCR_BBOX_INVALID'; END IF;
 END LOOP;
 IF (SELECT count(DISTINCT x->>'id') FROM jsonb_array_elements(p#>'{ocr,items}') x)<>jsonb_array_length(p#>'{ocr,items}')
 OR (SELECT count(DISTINCT x->>'ref') FROM jsonb_array_elements(p#>'{ocr,items}') x)<>jsonb_array_length(p#>'{ocr,items}')
 THEN RAISE EXCEPTION 'SC16B_OCR_DUPLICATE_IDENTITY'; END IF;
 -- Bind final identity and canonical PostgreSQL JSONB digest on the server, before INSERT.
 p:=jsonb_set(p,'{image,ref}',to_jsonb('supabase://saly/creative_renders_v1/'||NEW.id));
 p:=(p-'sealed_copy')||jsonb_build_object('copy_sha256',encode(sha256(convert_to(cp::text,'UTF8')),'hex'));
 NEW.render_receipt:=jsonb_set(NEW.render_receipt,'{visible_text_check}',p);
 RETURN NEW;
END $sc16b$;
REVOKE ALL ON FUNCTION saly.creative_render_visible_text_bind_v1() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER trg_creative_render_visible_text_bind_v1
BEFORE INSERT ON saly.creative_renders_v1 FOR EACH ROW
EXECUTE FUNCTION saly.creative_render_visible_text_bind_v1();
COMMIT;
