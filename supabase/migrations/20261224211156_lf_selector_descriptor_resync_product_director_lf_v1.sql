-- lf_selector_descriptor_resync (PERFIL-PRODUCT-DIRECTOR-LF)
-- Generada por gen_selector_descriptor_resync.py: cada texto de evidencia del descriptor es literal en el
-- SKILL.md de github://cristhianlujan/claude-persona-lf-patch@012e8883df84b9939d25dfde8193a4936d387035/profiles/product_director_lf/SKILL.md (blob c76d0c048fa28e7a32c51aeaa5c82c250e288cbd). Sin cambios de runtime, SKILL ni contrato.
DO $resync$
DECLARE
  n integer;
  v jsonb;
BEGIN
  SELECT count(*) INTO n FROM public.lf_profile_selection_registry_v1 WHERE profile_code='PERFIL-PRODUCT-DIRECTOR-LF' AND descriptor_status='STALE_SOURCE_CHANGED';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_PRESTATE_DRIFT:PERFIL-PRODUCT-DIRECTOR-LF:%', n; END IF;
  SELECT count(*) INTO n FROM public.lf_activos WHERE codigo_activo='PERFIL-PRODUCT-DIRECTOR-LF' AND tipo_activo='PERFIL' AND archived_at IS NULL AND raw_payload->>'skill_sha'='c76d0c048fa28e7a32c51aeaa5c82c250e288cbd' AND metadata->>'entrypoint_sha'='c76d0c048fa28e7a32c51aeaa5c82c250e288cbd';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_SOURCE_SHA_MISMATCH:PERFIL-PRODUCT-DIRECTOR-LF:%', n; END IF;
  v := public.lf_profile_selector_descriptor_sync_v1(
    'PERFIL-PRODUCT-DIRECTOR-LF',
    '{"description": "Define product direction, scope, priority, functional trade-offs, acceptance criteria and handoff for LF deliverables. This worker defines what should be built, what should not be built, why, which source authorizes each material decision, and what the next worker may safely assume. It does not replace UX/UI, Copy, Legal, Tech, Data, QA or human approval.", "schema_version": "LF_PROFILE_SELECTION_DESCRIPTOR_V1", "selection_evidence": [{"kind": "PURPOSE", "value": "Define product direction, scope, priority, functional trade-offs, acceptance criteria and handoff for LF deliverables. This worker defines what should be built, what should not be built, why, which source authorizes each material decision, and what the next worker may safely assume. It does not replace UX/UI, Copy, Legal, Tech, Data, QA or human approval.", "source_section": "Purpose"}, {"kind": "ACTIVATION", "value": "Use for product scope/priority decisions, MVP vs future scope, product conflicts, acceptance criteria, or translation of business intent into an operational brief.", "source_section": "Activation triggers"}, {"kind": "EXCLUSION", "value": "- The task is only visual design, copywriting, legal approval, technical architecture, data modeling, financial advice or document audit.\n- A product decision is already closed and verified.\n- The request needs a specialist first and the product question is not defined.", "source_section": "Do not activate when"}]}'::jsonb,
    'GITHUB_SKILL',
    'github://cristhianlujan/claude-persona-lf-patch@012e8883df84b9939d25dfde8193a4936d387035/profiles/product_director_lf/SKILL.md',
    'c76d0c048fa28e7a32c51aeaa5c82c250e288cbd',
    'SELECTOR-DESCRIPTOR-RESYNC');
  IF v->>'outcome' <> 'SYNCED' THEN RAISE EXCEPTION 'SELECTOR_RESYNC_FAILED:%', v; END IF;

  v := public.lf_profile_selector_catalog_v1();
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v->'profiles') p
    WHERE p->>'profile_code'='PERFIL-PRODUCT-DIRECTOR-LF'
      AND p->>'descriptor_status'='CURRENT'
      AND p->>'descriptor_source_revision'='c76d0c048fa28e7a32c51aeaa5c82c250e288cbd') THEN
    RAISE EXCEPTION 'SELECTOR_RESYNC_TARGET_NOT_CURRENT:%', 'PERFIL-PRODUCT-DIRECTOR-LF';
  END IF;
END
$resync$;
