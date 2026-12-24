-- lf_selector_descriptor_resync (PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531)
-- Generada por gen_selector_descriptor_resync.py: cada texto de evidencia del descriptor es literal en el
-- SKILL.md de github://cristhianlujan/claude-persona-lf-patch@194f330e26012f6d2e3a0b65c1da71d1304be75c/profiles/ux_product_experience_architect_lf/SKILL.md (blob a3a0ca23986a8460eb60429194b0e97696742faa). Sin cambios de runtime, SKILL ni contrato.
DO $resync$
DECLARE
  n integer;
  v jsonb;
BEGIN
  SELECT count(*) INTO n FROM public.lf_profile_selection_registry_v1 WHERE profile_code='PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531' AND descriptor_status='STALE_SOURCE_CHANGED';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_PRESTATE_DRIFT:PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531:%', n; END IF;
  SELECT count(*) INTO n FROM public.lf_activos WHERE codigo_activo='PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531' AND tipo_activo='PERFIL' AND archived_at IS NULL AND raw_payload->>'skill_sha'='a3a0ca23986a8460eb60429194b0e97696742faa' AND metadata->>'entrypoint_sha'='a3a0ca23986a8460eb60429194b0e97696742faa';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_SOURCE_SHA_MISMATCH:PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531:%', n; END IF;
  v := public.lf_profile_selector_descriptor_sync_v1(
    'PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531',
    '{"description": "Diseñar, revisar y gobernar experiencias UX/Product en activos LF con foco en claridad, flujo, usabilidad, conversión y consistencia operacional.", "schema_version": "LF_PROFILE_SELECTION_DESCRIPTOR_V1", "selection_evidence": [{"kind": "PURPOSE", "value": "Diseñar, revisar y gobernar experiencias UX/Product en activos LF con foco en claridad, flujo, usabilidad, conversión y consistencia operacional.", "source_section": "Purpose"}, {"kind": "RESPONSIBILITIES", "value": ["mapear journeys y fricciones UX/Product", "definir criterios de arquitectura de experiencia y navegación", "revisar consistencia entre propuesta de valor, flujo, copy funcional y acción esperada", "producir recomendaciones accionables sin habilitar efectos de producción", "derivar necesidades específicas hacia cards/adapters sin crear duplicidad"], "source_section": "Responsibilities"}, {"kind": "APPLIES_TO", "value": ["marketplace LF", "funnels", "product surfaces", "cards específicas", "prototipos read-only", "documentación operativa"], "source_section": "Applies to"}, {"kind": "BOUNDARY", "value": ["does not replace business validation", "does not declare production readiness", "does not modify GitHub or databases by itself", "does not enable deployed runtime by itself", "does not mark itself `VALIDATED` or `VIGENTE`", "does not replace Frontend Prototype Architect for implementation/prototype construction", "does not invent owners, financial terms, security behavior, APIs or implementation evidence"], "source_section": "Boundaries"}]}'::jsonb,
    'GITHUB_SKILL',
    'github://cristhianlujan/claude-persona-lf-patch@194f330e26012f6d2e3a0b65c1da71d1304be75c/profiles/ux_product_experience_architect_lf/SKILL.md',
    'a3a0ca23986a8460eb60429194b0e97696742faa',
    'SELECTOR-DESCRIPTOR-RESYNC');
  IF v->>'outcome' <> 'SYNCED' THEN RAISE EXCEPTION 'SELECTOR_RESYNC_FAILED:%', v; END IF;

  v := public.lf_profile_selector_catalog_v1();
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v->'profiles') p
    WHERE p->>'profile_code'='PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531'
      AND p->>'descriptor_status'='CURRENT'
      AND p->>'descriptor_source_revision'='a3a0ca23986a8460eb60429194b0e97696742faa') THEN
    RAISE EXCEPTION 'SELECTOR_RESYNC_TARGET_NOT_CURRENT:%', 'PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531';
  END IF;
END
$resync$;
