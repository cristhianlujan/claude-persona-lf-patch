-- Actualiza la huella del runtime en el mismo PR. Revertir junto con el código, invirtiendo las huellas.
BEGIN;
DO $fn$
DECLARE f regprocedure:='public.lf_skill_h_programming_analysis_v1(jsonb)'::regprocedure;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM 'ea6acda8ea328bd7208299411608e423' THEN RAISE EXCEPTION 'SKILL_HANDLER_CHANGED_SINCE_REVIEW'; END IF;
 EXECUTE replace(pg_get_functiondef(f),'845c4633dfc3160552e1d85a2fff36a1685ad28f','d49b1ed38a1581293bc8d3d55871a74e95e4b0ec');
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM 'c2a3000faa59566d71a5363548a5504b' THEN RAISE EXCEPTION 'SKILL_HANDLER_READBACK_FAILED'; END IF;
END $fn$;
-- Mantener la misma fuente también en el descriptor existente y en inventario.
DO $reg$
DECLARE n integer;
BEGIN
 UPDATE public.lf_skill_selection_registry_v1 SET source_revision='gitblob:0b0e6eac8fa05342e6ec2c761051c65bf51f5827',synced_at=now()
 WHERE skill_code='PROGRAMMING_ANALYSIS_LF' AND descriptor_status='CURRENT' AND source_revision='gitblob:87897bde2d88329044299118a2c5ad957381c332';
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 THEN RAISE EXCEPTION 'SKILL_DESCRIPTOR_PIN_NOT_CURRENT'; END IF;
 UPDATE public.lf_activos SET raw_payload=jsonb_set(raw_payload,'{source_blob_sha1}',to_jsonb('0b0e6eac8fa05342e6ec2c761051c65bf51f5827'::text)),
 metadata=jsonb_set(metadata,'{source_blob_sha1}',to_jsonb('0b0e6eac8fa05342e6ec2c761051c65bf51f5827'::text)),updated_at=now()
 WHERE codigo_activo='PROGRAMMING_ANALYSIS_LF' AND tipo_activo='SKILL' AND archived_at IS NULL
 AND raw_payload->>'source_blob_sha1'='87897bde2d88329044299118a2c5ad957381c332' AND metadata->>'source_blob_sha1'='87897bde2d88329044299118a2c5ad957381c332';
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 THEN RAISE EXCEPTION 'SKILL_ASSET_PIN_NOT_CURRENT'; END IF;
END $reg$;
COMMIT;
