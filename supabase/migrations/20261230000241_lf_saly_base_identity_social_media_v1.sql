-- lf_saly_base_identity_social_media_v1
-- Agrega REDES_SOCIALES al uso autorizado de 11 elementos base de SALY.
-- Decision del dueno: tarjeta del 2026-12-29 18:46 America/Lima. OK de publicacion: 18:49, con el boton (CTA) incluido.
-- Conserva PROTOTIPO_APP. No cambia valores, estados, funciones ni permisos.
-- No escribe en saly.creative_token_medium_confirmations_v1: esa tabla guarda la firma
-- de una cuenta que inicio sesion, y esta decision se dio por chat.
BEGIN;
DO $mig$
DECLARE
  n integer;
  -- version, codigo y huella exacta del metadata antes del cambio
  esperado constant jsonb := '[
  [71,"candidate.saly_ds_v1.color.ink.gray.600","61ac9b1f994b164c15f38a53b551d64bbc73847d1a219db13089c159d7a23e8d"],
  [67,"candidate.saly_ds_v1.color.ink.navy.900","66b464df9e37faa9aac59c9e7a204d01ca857205faf225b78688f28a62dbc4e0"],
  [68,"candidate.saly_ds_v1.color.surface.white","ba3df962acf234093fbec3d2199e333f7bea9540ff8d16f113b873d39d81686d"],
  [74,"candidate.saly_ds_v1.semantic.color.action.primary.text","8fd2990398102333dad219b867ff44c92e71712b3d0c08005990b7a34d00183c"],
  [78,"candidate.saly_ds_v1.semantic.color.surface.card","a1c9bc8afca5b8256afad63999dd1605ceb2092ea8d54901148a851a031d66bf"],
  [77,"candidate.saly_ds_v1.semantic.color.surface.page","7c82f90661544e7f279fb195351592a7d43e5996abba85a37fd38bbbe56e6567"],
  [75,"candidate.saly_ds_v1.semantic.color.text.primary","bac479e5dfa0fee3814a8bc562dbacbd3311ad191fb8a6e25c5c58c4acac4d4f"],
  [76,"candidate.saly_ds_v1.semantic.color.text.secondary","3498f99bc3bcefb0bc2d5a9236b6b69b36f0c319cb1e5dd419a9f511b2ed75df"],
  [86,"candidate.saly_ds_v1.typography.font.family.base","d1ca87f810ad154908575a87f44ff22d1a61f55f5833eaa31a400a3454e77bf9"],
  [7,"color.action.primary.bg","4954758fc8921ff2b36693e879948fb7994eda79a0f7e1fb2a5d7c22939c1c82"],
  [8,"color.brand.primary","3200f50fea03a28dc9cc8a1691db95a344e4f34a196c96743365a5a4df17f3d7"]]';
BEGIN
  UPDATE saly.identity_versions v
  SET metadata = v.metadata || jsonb_build_object(
    'applies_to', (v.metadata->'applies_to') || '["REDES_SOCIALES"]'::jsonb,
    'medium_authorizations', jsonb_build_array(jsonb_build_object(
      'medium','REDES_SOCIALES',
      'authority','OWNER_EXPLICIT_CHAT_CONFIRMATION',
      'decided_at','2026-12-29T18:46:00-05:00',
      'metadata_previous_sha256', x->>2)))
  FROM jsonb_array_elements(esperado) x, saly.identity_elements e, saly.proyecto p
  WHERE v.id = (x->>0)::bigint AND e.id = v.element_id AND e.code = x->>1
    AND p.id = e.project_id AND p.codigo = 'SALY-001'
    AND v.approval_status = 'APPROVED'
    AND encode(sha256(convert_to(v.metadata::text,'UTF8')),'hex') = x->>2;
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 11 THEN RAISE EXCEPTION 'SALY_SOCIAL_MEDIUM_PRECONDITION_DRIFT: % de 11', n; END IF;
END $mig$;
COMMIT;
