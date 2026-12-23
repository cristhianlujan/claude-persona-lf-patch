-- lf_selector_descriptor_resync (PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING)
-- Generada por gen_selector_descriptor_resync.py: cada texto de evidencia del descriptor es literal en el
-- SKILL.md de github://cristhianlujan/claude-persona-lf-patch@e520fc3b63a381b16877e0524c8b926eda4b4daa/profiles/customer_financial_ux_decisioning/SKILL.md (blob a041d5e9ae3791316df78822b5eff5f219380a48). Sin cambios de runtime, SKILL ni contrato.
DO $resync$
DECLARE
  n integer;
  v jsonb;
BEGIN
  SELECT count(*) INTO n FROM public.lf_profile_selection_registry_v1 WHERE profile_code='PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING' AND descriptor_status='STALE_SOURCE_CHANGED';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_PRESTATE_DRIFT:PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING:%', n; END IF;
  SELECT count(*) INTO n FROM public.lf_activos WHERE codigo_activo='PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING' AND tipo_activo='PERFIL' AND archived_at IS NULL AND raw_payload->>'skill_sha'='a041d5e9ae3791316df78822b5eff5f219380a48' AND metadata->>'entrypoint_sha'='a041d5e9ae3791316df78822b5eff5f219380a48';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_SOURCE_SHA_MISMATCH:PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING:%', n; END IF;
  v := public.lf_profile_selector_descriptor_sync_v1(
    'PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING',
    '{"description": "Produce an implementation-ready customer financial decision specification for LF journeys such as settlement offers, installment options, due dates, discounts, payment timing, debt-resolution paths and financial next-step choices.", "schema_version": "LF_PROFILE_SELECTION_DESCRIPTOR_V1", "selection_evidence": [{"kind": "PURPOSE", "value": "Produce an implementation-ready customer financial decision specification for LF journeys such as settlement offers, installment options, due dates, discounts, payment timing, debt-resolution paths and financial next-step choices.", "source_section": "Purpose"}, {"kind": "OWNERSHIP", "value": "Separate decision meaning from presentation. This profile owns financial decision semantics; UI Architect owns visual layout/components.", "source_section": "Workflow / route"}, {"kind": "BOUNDARY", "value": "This profile may decide customer financial decision semantics only from supplied governed authority. It must not design UI layout, execute payments, issue legal conclusions, decide privacy consent, create gamification mechanics, invent authority, bypass Router/Orchestrator, enable runtime, mark VALIDATED/VIGENTE, or authorize production. Deterministic validators and fixtures prove contract consistency only; behavioral PASS requires RAW output plus an execution receipt bound to exact source/input/output and applicable semantic review.", "source_section": "Authority limits / boundaries"}]}'::jsonb,
    'GITHUB_SKILL',
    'github://cristhianlujan/claude-persona-lf-patch@e520fc3b63a381b16877e0524c8b926eda4b4daa/profiles/customer_financial_ux_decisioning/SKILL.md',
    'a041d5e9ae3791316df78822b5eff5f219380a48',
    'SELECTOR-DESCRIPTOR-RESYNC');
  IF v->>'outcome' <> 'SYNCED' THEN RAISE EXCEPTION 'SELECTOR_RESYNC_FAILED:%', v; END IF;

  v := public.lf_profile_selector_catalog_v1();
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v->'profiles') p
    WHERE p->>'profile_code'='PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING'
      AND p->>'descriptor_status'='CURRENT'
      AND p->>'descriptor_source_revision'='a041d5e9ae3791316df78822b5eff5f219380a48') THEN
    RAISE EXCEPTION 'SELECTOR_RESYNC_TARGET_NOT_CURRENT:%', 'PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING';
  END IF;
END
$resync$;
