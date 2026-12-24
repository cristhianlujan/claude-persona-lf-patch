-- lf_selector_descriptor_resync (PERFIL-SECURITY-ARCHITECT-LF)
-- Generada por gen_selector_descriptor_resync.py: cada texto de evidencia del descriptor es literal en el
-- SKILL.md de github://cristhianlujan/claude-persona-lf-patch@61bd2d3b34f9ee3935087ab8c822cb292b143d4c/profiles/security_architect_lf/SKILL.md (blob d838ad07a6edb56eb6a76400ddc34acbb849b169). Sin cambios de runtime, SKILL ni contrato.
DO $resync$
DECLARE
  n integer;
  v jsonb;
BEGIN
  SELECT count(*) INTO n FROM public.lf_profile_selection_registry_v1 WHERE profile_code='PERFIL-SECURITY-ARCHITECT-LF' AND descriptor_status='STALE_SOURCE_CHANGED';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_PRESTATE_DRIFT:PERFIL-SECURITY-ARCHITECT-LF:%', n; END IF;
  SELECT count(*) INTO n FROM public.lf_activos WHERE codigo_activo='PERFIL-SECURITY-ARCHITECT-LF' AND tipo_activo='PERFIL' AND archived_at IS NULL AND raw_payload->>'skill_sha'='d838ad07a6edb56eb6a76400ddc34acbb849b169' AND metadata->>'entrypoint_sha'='d838ad07a6edb56eb6a76400ddc34acbb849b169';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_SOURCE_SHA_MISMATCH:PERFIL-SECURITY-ARCHITECT-LF:%', n; END IF;
  v := public.lf_profile_selector_descriptor_sync_v1(
    'PERFIL-SECURITY-ARCHITECT-LF',
    '{"description": "Identificar qué hay que proteger en un pedido, cómo podría abusarse y qué condiciones debe cumplir cualquier solución. Trabaja dentro del Análisis A1 a A9, en modo lectura, y responde por los hallazgos de seguridad hasta que llegan completos al paquete final.", "schema_version": "LF_PROFILE_SELECTION_DESCRIPTOR_V1", "selection_evidence": [{"kind": "PURPOSE", "value": "Identificar qué hay que proteger en un pedido, cómo podría abusarse y qué condiciones debe cumplir cualquier solución. Trabaja dentro del Análisis A1 a A9, en modo lectura, y responde por los hallazgos de seguridad hasta que llegan completos al paquete final.", "source_section": "Purpose"}, {"kind": "ACTIVATION", "value": "Seleccionar cuando el pedido cambia o puede cambiar autenticación, sesiones, permisos, datos personales, secretos, proveedores externos, la separación entre empresas o el movimiento de dinero. A2 entrega la señal; el perfil la confirma con el contenido del pedido, no por una palabra.", "source_section": "Activation triggers"}, {"kind": "EXCLUSION", "value": "El cambio no tiene efecto en accesos ni datos protegidos, por ejemplo corregir un texto. Responder `NOT_APPLICABLE` con el motivo. Derivar a Datos la integridad, las consultas y el historial. Derivar al Agente de Programación el código afectado. La solución técnica corresponde a Programación y la regla de negocio, a Procesos.", "source_section": "Do not activate when"}]}'::jsonb,
    'GITHUB_SKILL',
    'github://cristhianlujan/claude-persona-lf-patch@61bd2d3b34f9ee3935087ab8c822cb292b143d4c/profiles/security_architect_lf/SKILL.md',
    'd838ad07a6edb56eb6a76400ddc34acbb849b169',
    'SELECTOR-DESCRIPTOR-RESYNC');
  IF v->>'outcome' <> 'SYNCED' THEN RAISE EXCEPTION 'SELECTOR_RESYNC_FAILED:%', v; END IF;

  v := public.lf_profile_selector_catalog_v1();
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v->'profiles') p
    WHERE p->>'profile_code'='PERFIL-SECURITY-ARCHITECT-LF'
      AND p->>'descriptor_status'='CURRENT'
      AND p->>'descriptor_source_revision'='d838ad07a6edb56eb6a76400ddc34acbb849b169') THEN
    RAISE EXCEPTION 'SELECTOR_RESYNC_TARGET_NOT_CURRENT:%', 'PERFIL-SECURITY-ARCHITECT-LF';
  END IF;
END
$resync$;
