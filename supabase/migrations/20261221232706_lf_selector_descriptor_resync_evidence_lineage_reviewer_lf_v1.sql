-- lf_selector_descriptor_resync (PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF)
-- Generada por gen_selector_descriptor_resync.py: cada texto de evidencia del descriptor es literal en el
-- SKILL.md de github://cristhianlujan/claude-persona-lf-patch@32394e93b7c766521e28f2416fcfe6e5c7219396/profiles/evidence_lineage_reviewer_lf/SKILL.md (blob 2acf40bb9130a76a1b8cf3dc5a71dae1f0da0b3c). Sin cambios de runtime, SKILL ni contrato.
DO $resync$
DECLARE
  n integer;
  v jsonb;
BEGIN
  SELECT count(*) INTO n FROM public.lf_profile_selection_registry_v1 WHERE profile_code='PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF' AND descriptor_status='STALE_SOURCE_CHANGED';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_PRESTATE_DRIFT:PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF:%', n; END IF;
  SELECT count(*) INTO n FROM public.lf_activos WHERE codigo_activo='PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF' AND tipo_activo='PERFIL' AND archived_at IS NULL AND raw_payload->>'skill_sha'='2acf40bb9130a76a1b8cf3dc5a71dae1f0da0b3c' AND metadata->>'entrypoint_sha'='2acf40bb9130a76a1b8cf3dc5a71dae1f0da0b3c';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_SOURCE_SHA_MISMATCH:PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF:%', n; END IF;
  v := public.lf_profile_selector_descriptor_sync_v1(
    'PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF',
    '{"description": "Review operational claims that depend on GitHub, Supabase, CI, EKB, or governing LF assets. Determine whether the claim is supported by direct, current, revision-bound evidence.", "schema_version": "LF_PROFILE_SELECTION_DESCRIPTOR_V1", "selection_evidence": [{"kind": "ROLE", "value": "Review operational claims that depend on GitHub, Supabase, CI, EKB, or governing LF assets. Determine whether the claim is supported by direct, current, revision-bound evidence.", "source_section": "Role"}, {"kind": "BOUNDARY", "value": "- Direct current readback outranks handoff prose.\n- `read=true`, `current=true`, `artifact_verified=true`, matching declared hashes, or a declared receipt-valid flag are not evidence by themselves.\n- A translated or rephrased structural identifier is not canonical until reconciled against governing authority.\n- Evidence from another commit/run cannot prove an exact-revision claim.\n- Missing or conflicting authority blocks a definitive PASS.\n- A semantic assertion can use only an `authority_ref` that belongs to the resolver-backed material authority universe.\n- This profile cannot merge, mutate Supabase, enable runtime, promote candidates, or authorize production.", "source_section": "Non-negotiable rules"}]}'::jsonb,
    'GITHUB_SKILL',
    'github://cristhianlujan/claude-persona-lf-patch@32394e93b7c766521e28f2416fcfe6e5c7219396/profiles/evidence_lineage_reviewer_lf/SKILL.md',
    '2acf40bb9130a76a1b8cf3dc5a71dae1f0da0b3c',
    'SELECTOR-DESCRIPTOR-RESYNC');
  IF v->>'outcome' <> 'SYNCED' THEN RAISE EXCEPTION 'SELECTOR_RESYNC_FAILED:%', v; END IF;

  v := public.lf_profile_selector_catalog_v1();
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v->'profiles') p
    WHERE p->>'profile_code'='PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF'
      AND p->>'descriptor_status'='CURRENT'
      AND p->>'descriptor_source_revision'='2acf40bb9130a76a1b8cf3dc5a71dae1f0da0b3c') THEN
    RAISE EXCEPTION 'SELECTOR_RESYNC_TARGET_NOT_CURRENT:%', 'PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF';
  END IF;
END
$resync$;
