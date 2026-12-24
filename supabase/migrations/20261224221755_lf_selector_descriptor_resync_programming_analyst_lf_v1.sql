-- lf_selector_descriptor_resync (PERFIL-PROGRAMMING-ANALYSIS-LF)
-- Generada por gen_selector_descriptor_resync.py: cada texto de evidencia del descriptor es literal en el
-- SKILL.md de github://cristhianlujan/claude-persona-lf-patch@b05b4ee91437e2cbbe3d8f5c86543f142ef0c31a/profiles/programming_analyst_lf/SKILL.md (blob aa49f325f963aeb1f536770cd40549253892798f). Sin cambios de runtime, SKILL ni contrato.
DO $resync$
DECLARE
  n integer;
  v jsonb;
BEGIN
  SELECT count(*) INTO n FROM public.lf_profile_selection_registry_v1 WHERE profile_code='PERFIL-PROGRAMMING-ANALYSIS-LF' AND descriptor_status='STALE_SOURCE_CHANGED';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_PRESTATE_DRIFT:PERFIL-PROGRAMMING-ANALYSIS-LF:%', n; END IF;
  SELECT count(*) INTO n FROM public.lf_activos WHERE codigo_activo='PERFIL-PROGRAMMING-ANALYSIS-LF' AND tipo_activo='PERFIL' AND archived_at IS NULL AND raw_payload->>'skill_sha'='aa49f325f963aeb1f536770cd40549253892798f' AND metadata->>'entrypoint_sha'='aa49f325f963aeb1f536770cd40549253892798f';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_SOURCE_SHA_MISMATCH:PERFIL-PROGRAMMING-ANALYSIS-LF:%', n; END IF;
  v := public.lf_profile_selector_descriptor_sync_v1(
    'PERFIL-PROGRAMMING-ANALYSIS-LF',
    '{"description": "Entender un pedido de cambio, decidir qué debe cumplirse y entregar una ficha que otra persona pueda programar sin adivinar. Conduce los cinco pasos de la ficha y responde por el resultado. El análisis A1 a A9 y el código quedan con quien programa.", "schema_version": "LF_PROFILE_SELECTION_DESCRIPTOR_V1", "selection_evidence": [{"kind": "PURPOSE", "value": "Entender un pedido de cambio, decidir qué debe cumplirse y entregar una ficha que otra persona pueda programar sin adivinar. Conduce los cinco pasos de la ficha y responde por el resultado. El análisis A1 a A9 y el código quedan con quien programa.", "source_section": "Purpose"}, {"kind": "ACTIVATION", "value": "Seleccionar cuando alguien pide programar, cambiar o corregir algo de un negocio habilitado y todavía no existe una ficha vigente. También cuando el Programador devuelve una ficha porque le falta algo.", "source_section": "Activation triggers"}, {"kind": "EXCLUSION", "value": "Piden escribir código, corregir un PR, ejecutar pruebas o publicar: corresponde al Programador, desde PG-01. Piden solo una regla de negocio, un diseño de pantalla o una consulta de datos: derivar a la responsabilidad que corresponda. Responder `NOT_APPLICABLE` con el motivo.", "source_section": "Do not activate when"}]}'::jsonb,
    'GITHUB_SKILL',
    'github://cristhianlujan/claude-persona-lf-patch@b05b4ee91437e2cbbe3d8f5c86543f142ef0c31a/profiles/programming_analyst_lf/SKILL.md',
    'aa49f325f963aeb1f536770cd40549253892798f',
    'SELECTOR-DESCRIPTOR-RESYNC');
  IF v->>'outcome' <> 'SYNCED' THEN RAISE EXCEPTION 'SELECTOR_RESYNC_FAILED:%', v; END IF;

  v := public.lf_profile_selector_catalog_v1();
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v->'profiles') p
    WHERE p->>'profile_code'='PERFIL-PROGRAMMING-ANALYSIS-LF'
      AND p->>'descriptor_status'='CURRENT'
      AND p->>'descriptor_source_revision'='aa49f325f963aeb1f536770cd40549253892798f') THEN
    RAISE EXCEPTION 'SELECTOR_RESYNC_TARGET_NOT_CURRENT:%', 'PERFIL-PROGRAMMING-ANALYSIS-LF';
  END IF;
END
$resync$;
