-- Close the 3 skill-selection tables to the public API roles (advisor ERROR rls_disabled_in_public).
-- Usage read on 2026-12-11: only postgres-owned functions and service_role use them; no anon/authenticated
-- statements in pg_stat_statements since 2026-11-22; no Edge function reads them directly.
ALTER TABLE public.lf_skill_selector_policy_v1          ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.lf_skill_selection_registry_v1       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.lf_profile_skill_selection_receipt_v1 ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.lf_skill_selector_policy_v1,
              public.lf_skill_selection_registry_v1,
              public.lf_profile_skill_selection_receipt_v1
  FROM anon, authenticated;

-- service_role already bypasses RLS; the explicit policy documents who may use the tables.
CREATE POLICY lf_skill_selector_policy_v1_service_role ON public.lf_skill_selector_policy_v1
  FOR ALL TO service_role USING (true) WITH CHECK (true);
CREATE POLICY lf_skill_selection_registry_v1_service_role ON public.lf_skill_selection_registry_v1
  FOR ALL TO service_role USING (true) WITH CHECK (true);
CREATE POLICY lf_profile_skill_selection_receipt_v1_service_role ON public.lf_profile_skill_selection_receipt_v1
  FOR ALL TO service_role USING (true) WITH CHECK (true);

-- The only INVOKER function that anon/authenticated could still call on these tables; it would fail for them
-- after the revoke, so its EXECUTE (live ACL also grants PUBLIC) is aligned with the tables.
REVOKE EXECUTE ON FUNCTION public.lf_profile_skill_selection_prepare_context_v1(text, text, jsonb, jsonb) FROM PUBLIC, anon, authenticated;
