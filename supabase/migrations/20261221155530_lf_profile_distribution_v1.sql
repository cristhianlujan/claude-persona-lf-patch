BEGIN;

-- P1. Read-only discovery. R08 owns compatible succession and hash matching.
CREATE OR REPLACE FUNCTION private.lf_profile_coverage_v1()
RETURNS TABLE(profile_code text, capability_code text, level_code text, reference text,
 resolved_version text, method_id text, family text, coverage text, bindings bigint,
 last_use timestamptz, resolution_report jsonb)
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = pg_catalog AS $$
WITH profiles AS (
 SELECT d.profile_code,p.applicability_contract->'distribution' policy
 FROM public.lf_profile_selection_registry_v1 d
 LEFT JOIN public.lf_skill_selector_policy_v1 p ON p.profile_code=d.profile_code
 AND p.skill_code='*' AND p.enabled AND p.required_operation='EJECUCION_PERFIL_LF'
 WHERE d.descriptor_status='CURRENT'
), wanted AS (
 SELECT p.profile_code,'UNIVERSAL' lvl,u.ref FROM profiles p
 CROSS JOIN LATERAL jsonb_array_elements_text(p.policy->'UNIVERSAL') u(ref)
 UNION
 SELECT p.profile_code,'PROFESIONAL',u.ref FROM profiles p
 JOIN private.lf_profile_capability_registry_v1 k USING(profile_code)
 CROSS JOIN LATERAL jsonb_array_elements_text((p.policy->'PROFESIONAL')->k.capability_code) u(ref)
 WHERE k.status='CURRENT'
 UNION
 SELECT profile_code,'CONTEXTUAL',policy#>>'{CONTEXTUAL,registry}' FROM profiles
 WHERE policy#>>'{CONTEXTUAL,registry}' IS NOT NULL
), resolved AS MATERIALIZED (
 SELECT w.*,split_part(w.ref,'@',1) code,
 private.capability_resolve_v1(jsonb_build_object('profile_code',w.profile_code,'capabilities',jsonb_build_array(w.ref))) result
 FROM wanted w
), methods AS (
 SELECT r.profile_code,m.item FROM resolved r
 JOIN public.lf_capability_version_registry v ON v.capability_code=r.code
 AND v.version=r.result#>>'{capabilities,0,version}' AND v.manifest_sha256=r.result#>>'{capabilities,0,manifest_sha256}'
 CROSS JOIN LATERAL jsonb_array_elements(v.manifest#>'{contract,qualified_method_portfolio}') m(item)
 WHERE r.lvl='CONTEXTUAL' AND m.item->>'method_id' IS NOT NULL
), inventory AS (
 SELECT capability_code code FROM public.lf_capability_registry WHERE status='ACTIVE'
 UNION SELECT code FROM resolved
), bound AS (
 SELECT e.target_code profile_code,b.capability_code code,count(*) n
 FROM public.lf_capability_binding b JOIN public.lf_operation_execution e USING(execution_id)
 WHERE e.target_type='PERFIL' GROUP BY 1,2
), used AS (
 SELECT e.target_code profile_code,b.capability_code code,s.evidence_payload->>'method_id' mid,max(s.observed_at) observed
 FROM public.lf_capability_binding b JOIN public.lf_operation_execution e USING(execution_id)
 JOIN public.lf_operation_execution_steps s USING(execution_id)
 WHERE e.target_type='PERFIL' AND s.status='STEP_PASS_WITH_EVIDENCE'
 AND s.evidence_payload->>'capability_code'=b.capability_code
 AND s.evidence_payload->>'manifest_sha256'=b.bound_manifest_sha256
 GROUP BY 1,2,3
)
SELECT p.profile_code,i.code,r.lvl,r.ref,r.result#>>'{capabilities,0,version}',
 m.item->>'method_id',m.item->>'family',
 CASE WHEN p.policy IS NULL THEN 'SIN_SUSCRIPCION'
 WHEN r.ref IS NULL AND c.version IS NULL THEN 'SIN_VERSION'
 WHEN r.ref IS NULL THEN 'DISPONIBLE'
 WHEN r.result#>>'{validation_report,verdict}'='PASS' THEN 'RESUELTA' ELSE 'FALTA' END,
 coalesce(b.n,0),u.observed,r.result->'validation_report'
FROM profiles p CROSS JOIN inventory i
LEFT JOIN resolved r ON r.profile_code=p.profile_code AND r.code=i.code
LEFT JOIN public.lf_capability_current c ON c.capability_code=i.code
LEFT JOIN methods m ON m.profile_code=p.profile_code AND (m.item->'compatible_capabilities') ? i.code
LEFT JOIN bound b ON b.profile_code=p.profile_code AND b.code=i.code
LEFT JOIN used u ON u.profile_code=p.profile_code AND u.code=i.code AND u.mid IS NOT DISTINCT FROM (m.item->>'method_id')
$$;
REVOKE ALL ON FUNCTION private.lf_profile_coverage_v1() FROM PUBLIC,anon,authenticated,service_role;

-- P2/P3. No change to exact policies or to write authority.
INSERT INTO public.lf_skill_selector_policy_v1
(profile_code,skill_code,channels,required_operation,allowed_effects,selection_mode,enabled,
 applicability_contract,policy_evidence_ref,owner_decision_required)
SELECT d.profile_code,'*',p.channels,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'SEMANTIC_OPTIONAL',true,
 jsonb_build_object('subscription',jsonb_build_object('channels',p.channels,'allowed_effects',ARRAY['READ_ONLY'],
 'domains',ARRAY['CAPABILITY'],'tags',ARRAY['UNIVERSAL']),
 'distribution','{"UNIVERSAL":["DB_WRITE_TRANSPORT@2","CAUSAL_EFFECT_LINEAGE@1","EVIDENCE_LEDGER@1","TARGETED_EVIDENCE_ACQUISITION@1"],"PROFESIONAL":{"VISUAL_DEFINITION":["VISUAL_EVIDENCE_GATE@1"],"FRONTEND_IMPLEMENTATION":["VISUAL_EVIDENCE_GATE@1"]},"CONTEXTUAL":{"registry":"METHOD_PACK_REGISTRY@1"}}'::jsonb),
 'owner://lf/2026-12-21/0951/distribution',false
FROM public.lf_profile_selection_registry_v1 d JOIN public.lf_profile_selector_policy_v1 p USING(profile_code)
WHERE d.descriptor_status='CURRENT';
COMMIT;
