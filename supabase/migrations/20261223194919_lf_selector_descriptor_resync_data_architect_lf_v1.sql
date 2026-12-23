-- lf_selector_descriptor_resync (PERFIL-DATA-ARCHITECT-LF)
-- Generada por gen_selector_descriptor_resync.py: cada texto de evidencia del descriptor es literal en el
-- SKILL.md de github://cristhianlujan/claude-persona-lf-patch@be964cdc79c0eb7bd4019a7575ea066bd85f289b/profiles/data_architect_lf/SKILL.md (blob 45c7431a0ca5b992b7e30f9e1a3508e1a6147301). Sin cambios de runtime, SKILL ni contrato.
DO $resync$
DECLARE
  n integer;
  v jsonb;
BEGIN
  SELECT count(*) INTO n FROM public.lf_profile_selection_registry_v1 WHERE profile_code='PERFIL-DATA-ARCHITECT-LF' AND descriptor_status='STALE_SOURCE_CHANGED';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_PRESTATE_DRIFT:PERFIL-DATA-ARCHITECT-LF:%', n; END IF;
  SELECT count(*) INTO n FROM public.lf_activos WHERE codigo_activo='PERFIL-DATA-ARCHITECT-LF' AND tipo_activo='PERFIL' AND archived_at IS NULL AND raw_payload->>'skill_sha'='45c7431a0ca5b992b7e30f9e1a3508e1a6147301' AND metadata->>'entrypoint_sha'='45c7431a0ca5b992b7e30f9e1a3508e1a6147301';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_SOURCE_SHA_MISMATCH:PERFIL-DATA-ARCHITECT-LF:%', n; END IF;
  v := public.lf_profile_selector_descriptor_sync_v1(
    'PERFIL-DATA-ARCHITECT-LF',
    '{"description": "Identificar qué datos cambian con un pedido, quién los usa y qué debe conservarse. Trabaja dentro del Análisis A1 a A9, en modo lectura, y responde por los hallazgos de datos hasta que llegan completos al paquete final.", "schema_version": "LF_PROFILE_SELECTION_DESCRIPTOR_V1", "selection_evidence": [{"kind": "PURPOSE", "value": "Identificar qué datos cambian con un pedido, quién los usa y qué debe conservarse. Trabaja dentro del Análisis A1 a A9, en modo lectura, y responde por los hallazgos de datos hasta que llegan completos al paquete final.", "source_section": "Purpose"}, {"kind": "ACTIVATION", "value": "Seleccionar cuando el pedido cambia o puede cambiar tablas, consultas, integridad, historial, migraciones, analytics, métricas, reportes, saldos o movimientos de dinero. También cuando otro perfil necesita saber qué permisos existen hoy. A2 entrega la señal; el perfil la confirma con el contenido del pedido, no por una palabra.", "source_section": "Activation triggers"}, {"kind": "EXCLUSION", "value": "El cambio no guarda, lee ni mide nada distinto, por ejemplo corregir un texto. Responder `NOT_APPLICABLE` con el motivo. Derivar a Seguridad quién debe acceder. Derivar al Agente de Programación qué código usa cada dato. La migración y el SQL final corresponden a Programación, y la regla de negocio, a Procesos.", "source_section": "Do not activate when"}]}'::jsonb,
    'GITHUB_SKILL',
    'github://cristhianlujan/claude-persona-lf-patch@be964cdc79c0eb7bd4019a7575ea066bd85f289b/profiles/data_architect_lf/SKILL.md',
    '45c7431a0ca5b992b7e30f9e1a3508e1a6147301',
    'SELECTOR-DESCRIPTOR-RESYNC');
  IF v->>'outcome' <> 'SYNCED' THEN RAISE EXCEPTION 'SELECTOR_RESYNC_FAILED:%', v; END IF;

  v := public.lf_profile_selector_catalog_v1();
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v->'profiles') p
    WHERE p->>'profile_code'='PERFIL-DATA-ARCHITECT-LF'
      AND p->>'descriptor_status'='CURRENT'
      AND p->>'descriptor_source_revision'='45c7431a0ca5b992b7e30f9e1a3508e1a6147301') THEN
    RAISE EXCEPTION 'SELECTOR_RESYNC_TARGET_NOT_CURRENT:%', 'PERFIL-DATA-ARCHITECT-LF';
  END IF;
END
$resync$;
