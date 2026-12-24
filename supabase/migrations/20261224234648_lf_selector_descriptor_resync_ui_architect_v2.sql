-- lf_selector_descriptor_resync (PERFIL-UI-ARCHITECT)
-- Generada por gen_selector_descriptor_resync.py: cada texto de evidencia del descriptor es literal en el
-- SKILL.md de github://cristhianlujan/claude-persona-lf-patch@0ff811aedcef339ef33c5d6249cf87a27ecb2cd6/profiles/ui_architect/SKILL.md (blob 16b6f512734a79a7dff8aff73d7647223a275bff). Sin cambios de runtime, SKILL ni contrato.
DO $resync$
DECLARE
  n integer;
  v jsonb;
BEGIN
  SELECT count(*) INTO n FROM public.lf_profile_selection_registry_v1 WHERE profile_code='PERFIL-UI-ARCHITECT' AND descriptor_status='STALE_SOURCE_CHANGED';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_PRESTATE_DRIFT:PERFIL-UI-ARCHITECT:%', n; END IF;
  SELECT count(*) INTO n FROM public.lf_activos WHERE codigo_activo='PERFIL-UI-ARCHITECT' AND tipo_activo='PERFIL' AND archived_at IS NULL AND raw_payload->>'skill_sha'='16b6f512734a79a7dff8aff73d7647223a275bff' AND metadata->>'entrypoint_sha'='16b6f512734a79a7dff8aff73d7647223a275bff';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_SOURCE_SHA_MISMATCH:PERFIL-UI-ARCHITECT:%', n; END IF;
  v := public.lf_profile_selector_descriptor_sync_v1(
    'PERFIL-UI-ARCHITECT',
    '{"schema_version": "LF_PROFILE_SELECTION_DESCRIPTOR_V1", "description": "Convert product and UX decisions into executable UI specifications. Existing-screen findings become concrete remediation actions. New-screen requests become executable UI specifications without inventing domain truth.", "selection_evidence": [{"kind": "PURPOSE", "source_section": "Purpose", "value": "Convert product and UX decisions into executable UI specifications. Existing-screen findings become concrete remediation actions. New-screen requests become executable UI specifications without inventing domain truth."}, {"kind": "OWNERSHIP", "source_section": "New-screen invariants", "value": "Keep domain truth from upstream profiles intact; UI owns presentation, hierarchy, components, states, tokens and responsive behavior, not financial/legal/privacy truth."}, {"kind": "BOUNDARY", "source_section": "Traceability and lifecycle", "value": "Candidate remediation evidence lives under `profiles/ui_architect/evals/<remediation_lot>/`.\nFuture profile writes require `ACTUALIZACION_PERFIL_LF` bound to `PERFIL-UI-ARCHITECT` before the first GitHub write.\nRuntime enablement, `VALIDATED`, production promotion, and automatic promotion remain blocked unless separately governed and authorized."}]}'::jsonb,
    'GITHUB_SKILL',
    'github://cristhianlujan/claude-persona-lf-patch@0ff811aedcef339ef33c5d6249cf87a27ecb2cd6/profiles/ui_architect/SKILL.md',
    '16b6f512734a79a7dff8aff73d7647223a275bff',
    'SELECTOR-DESCRIPTOR-RESYNC');
  IF v->>'outcome' <> 'SYNCED' THEN RAISE EXCEPTION 'SELECTOR_RESYNC_FAILED:%', v; END IF;

  v := public.lf_profile_selector_catalog_v1();
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v->'profiles') p
    WHERE p->>'profile_code'='PERFIL-UI-ARCHITECT'
      AND p->>'descriptor_status'='CURRENT'
      AND p->>'descriptor_source_revision'='16b6f512734a79a7dff8aff73d7647223a275bff') THEN
    RAISE EXCEPTION 'SELECTOR_RESYNC_TARGET_NOT_CURRENT:%', 'PERFIL-UI-ARCHITECT';
  END IF;
END
$resync$;
