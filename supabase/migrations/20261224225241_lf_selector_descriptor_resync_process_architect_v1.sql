-- lf_selector_descriptor_resync (PERFIL-PROCESS-ARCHITECT-LF)
-- Generada por gen_selector_descriptor_resync.py: cada texto de evidencia del descriptor es literal en el
-- SKILL.md de github://cristhianlujan/claude-persona-lf-patch@b1faf8767f9a0bad342b5322a1e62e3bca9a5f84/profiles/process_architect/SKILL.md (blob 455ac8f6061013155184b1f06b856265632f08b1). Sin cambios de runtime, SKILL ni contrato.
DO $resync$
DECLARE
  n integer;
  v jsonb;
BEGIN
  SELECT count(*) INTO n FROM public.lf_profile_selection_registry_v1 WHERE profile_code='PERFIL-PROCESS-ARCHITECT-LF' AND descriptor_status='STALE_SOURCE_CHANGED';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_PRESTATE_DRIFT:PERFIL-PROCESS-ARCHITECT-LF:%', n; END IF;
  SELECT count(*) INTO n FROM public.lf_activos WHERE codigo_activo='PERFIL-PROCESS-ARCHITECT-LF' AND tipo_activo='PERFIL' AND archived_at IS NULL AND raw_payload->>'skill_sha'='455ac8f6061013155184b1f06b856265632f08b1' AND metadata->>'entrypoint_sha'='455ac8f6061013155184b1f06b856265632f08b1';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_SOURCE_SHA_MISMATCH:PERFIL-PROCESS-ARCHITECT-LF:%', n; END IF;
  v := public.lf_profile_selector_descriptor_sync_v1(
    'PERFIL-PROCESS-ARCHITECT-LF',
    '{"description": "Diseña, evalúa y evoluciona procesos empresariales LF y SALY. Mantiene coherencia entre reglas, actividades, decisiones, eventos, excepciones, responsables y evidencia a lo largo del ciclo de vida.", "schema_version": "LF_PROFILE_SELECTION_DESCRIPTOR_V1", "selection_evidence": [{"kind": "PURPOSE", "value": "Diseña, evalúa y evoluciona procesos empresariales LF y SALY. Mantiene coherencia entre reglas, actividades, decisiones, eventos, excepciones, responsables y evidencia a lo largo del ciclo de vida.", "source_section": "Purpose"}, {"kind": "ACTIVATION", "value": "Seleccionar cuando la decisión principal sea diseñar, simplificar, automatizar o cambiar un proceso funcional, sus flujos, sus reglas de decisión o sus controles de ciclo de vida.", "source_section": "Activation triggers"}, {"kind": "EXCLUSION", "value": "Derivar a Producto para definir política o prioridades, a Backend para diseñar implementación de APIs y orquestación técnica, y a Datos para modelo persistente y migraciones. La ejecución financiera, el despliegue y la promoción requieren sus propias operaciones autorizadas.", "source_section": "Do not activate when"}]}'::jsonb,
    'GITHUB_SKILL',
    'github://cristhianlujan/claude-persona-lf-patch@b1faf8767f9a0bad342b5322a1e62e3bca9a5f84/profiles/process_architect/SKILL.md',
    '455ac8f6061013155184b1f06b856265632f08b1',
    'SELECTOR-DESCRIPTOR-RESYNC');
  IF v->>'outcome' <> 'SYNCED' THEN RAISE EXCEPTION 'SELECTOR_RESYNC_FAILED:%', v; END IF;

  v := public.lf_profile_selector_catalog_v1();
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v->'profiles') p
    WHERE p->>'profile_code'='PERFIL-PROCESS-ARCHITECT-LF'
      AND p->>'descriptor_status'='CURRENT'
      AND p->>'descriptor_source_revision'='455ac8f6061013155184b1f06b856265632f08b1') THEN
    RAISE EXCEPTION 'SELECTOR_RESYNC_TARGET_NOT_CURRENT:%', 'PERFIL-PROCESS-ARCHITECT-LF';
  END IF;
END
$resync$;
