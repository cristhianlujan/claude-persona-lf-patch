
-- The second phase uses actual synthetic Tesseract output produced in the same job.
CREATE TEMP TABLE sc16b_packet(p jsonb);
INSERT INTO sc16b_packet VALUES(:'packet'::jsonb);
DO $test$
DECLARE packet jsonb; h text; result jsonb;
BEGIN
 SELECT p INTO packet FROM sc16b_packet; h:=packet#>>'{image,sha256}';
 BEGIN PERFORM public.lf_ui_visible_text_lf_record_v1(52,packet,repeat('a',64),'1'); RAISE EXCEPTION 'HASH_NOT_REJECTED'; EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'SC16B_LF_SOURCE_BINDING_INVALID' THEN RAISE; END IF; END;
 BEGIN PERFORM public.lf_ui_visible_text_lf_record_v1(52,jsonb_set(packet,'{ocr,coverage}','"PARTIAL"'),h,'1'); RAISE EXCEPTION 'PARTIAL_NOT_REJECTED'; EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'SC16B_LF_OCR_EVIDENCE_INVALID' THEN RAISE; END IF; END;
 BEGIN PERFORM public.lf_ui_visible_text_lf_record_v1(52,jsonb_set(packet,'{spec,state}','"B_ERROR"'),h,'1'); RAISE EXCEPTION 'SPEC_NOT_REJECTED'; EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'SC16B_LF_SOURCE_BINDING_INVALID' THEN RAISE; END IF; END;
 result:=public.lf_ui_visible_text_lf_record_v1(52,packet,h,'1');
 IF result->>'status'<>'RECORDED' OR (SELECT storage_metadata->'visible_text_check' FROM lf_ops.pantalla_artefactos WHERE id=52) IS DISTINCT FROM packet OR (SELECT storage_metadata->'keep' FROM lf_ops.pantalla_artefactos WHERE id=52) IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'READBACK_FAILED'; END IF;
 PERFORM public.lf_ui_visible_text_lf_record_v1(52,packet,h,'1');
 BEGIN PERFORM public.lf_ui_visible_text_lf_record_v1(52,jsonb_set(packet,'{ocr,items,0,raw}','"changed"'),h,'1'); RAISE EXCEPTION 'OVERWRITE_NOT_REJECTED'; EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'SC16B_LF_RECEIPT_ALREADY_EXISTS' THEN RAISE; END IF; END;
END $test$;
SELECT 'SC16B_LF_PRIVATE_PG17_PASS';
