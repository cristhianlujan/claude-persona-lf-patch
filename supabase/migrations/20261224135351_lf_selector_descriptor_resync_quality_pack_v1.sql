-- lf_selector_descriptor_resync (PERFIL-QUALITY-PACK)
-- Generada por gen_selector_descriptor_resync.py: cada texto de evidencia del descriptor es literal en el
-- SKILL.md de github://cristhianlujan/claude-persona-lf-patch@3df3fd137bb3bbb925c87ee15e0694cce60f68e0/profiles/quality_pack/SKILL.md (blob 2ce06240d5e8d6cf83ed1d5de76b0791307c8aff). Sin cambios de runtime, SKILL ni contrato.
DO $resync$
DECLARE
  n integer;
  v jsonb;
BEGIN
  SELECT count(*) INTO n FROM public.lf_profile_selection_registry_v1 WHERE profile_code='PERFIL-QUALITY-PACK' AND descriptor_status='STALE_SOURCE_CHANGED';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_PRESTATE_DRIFT:PERFIL-QUALITY-PACK:%', n; END IF;
  SELECT count(*) INTO n FROM public.lf_activos WHERE codigo_activo='PERFIL-QUALITY-PACK' AND tipo_activo='PERFIL' AND archived_at IS NULL AND raw_payload->>'skill_sha'='2ce06240d5e8d6cf83ed1d5de76b0791307c8aff' AND metadata->>'entrypoint_sha'='2ce06240d5e8d6cf83ed1d5de76b0791307c8aff';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_SOURCE_SHA_MISMATCH:PERFIL-QUALITY-PACK:%', n; END IF;
  v := public.lf_profile_selector_descriptor_sync_v1(
    'PERFIL-QUALITY-PACK',
    '{"description": "Act as the mandatory quality gate before Composer, final prompt, image generation, document impact or render. Quality Pack does not design the solution; it validates whether the upstream worker output is evidenced, complete, safe and usable.", "schema_version": "LF_PROFILE_SELECTION_DESCRIPTOR_V1", "selection_evidence": [{"kind": "PURPOSE", "value": "Act as the mandatory quality gate before Composer, final prompt, image generation, document impact or render. Quality Pack does not design the solution; it validates whether the upstream worker output is evidenced, complete, safe and usable.", "source_section": "Purpose"}, {"kind": "ACTIVATION", "value": "Activate this worker when an upstream profile returns a deliverable, score, PASS/PASS_WITH_RESTRICTIONS, handoff, prompt draft, UI spec, render spec, image prompt, document patch, or any artifact that may proceed to Composer, Final Judge or generation.", "source_section": "Activation triggers"}, {"kind": "EXCLUSION", "value": "- There is no upstream artifact to review.\n- The task is simple prose with no operational impact.\n- The orchestrator has not provided the worker output, contract, expected schema or acceptance criteria.", "source_section": "Do not activate when"}]}'::jsonb,
    'GITHUB_SKILL',
    'github://cristhianlujan/claude-persona-lf-patch@3df3fd137bb3bbb925c87ee15e0694cce60f68e0/profiles/quality_pack/SKILL.md',
    '2ce06240d5e8d6cf83ed1d5de76b0791307c8aff',
    'SELECTOR-DESCRIPTOR-RESYNC');
  IF v->>'outcome' <> 'SYNCED' THEN RAISE EXCEPTION 'SELECTOR_RESYNC_FAILED:%', v; END IF;

  v := public.lf_profile_selector_catalog_v1();
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v->'profiles') p
    WHERE p->>'profile_code'='PERFIL-QUALITY-PACK'
      AND p->>'descriptor_status'='CURRENT'
      AND p->>'descriptor_source_revision'='2ce06240d5e8d6cf83ed1d5de76b0791307c8aff') THEN
    RAISE EXCEPTION 'SELECTOR_RESYNC_TARGET_NOT_CURRENT:%', 'PERFIL-QUALITY-PACK';
  END IF;
END
$resync$;
