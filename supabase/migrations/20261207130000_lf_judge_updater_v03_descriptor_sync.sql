-- Exact published source synchronization for LF_JUDGE_UPDATER v0.3.
-- PR #5255 merged c7aceb65b9bc7db06f2133adfb9063154ab4d270; governed child EXEC-SKILL-B79566A43B8BBC1A closed.
-- Metadata only: keep candidate-only READ_ONLY invocation, policies, J18 and historical receipts unchanged.
BEGIN;
DO $sync$
DECLARE
 old_row public.lf_skill_selection_registry_v1%ROWTYPE;
 cat_before jsonb;
 policy_before jsonb;
 n integer;
BEGIN
 SELECT * INTO STRICT old_row FROM public.lf_skill_selection_registry_v1 WHERE skill_code='LF_JUDGE_UPDATER' FOR UPDATE;
 IF old_row.source_revision IS DISTINCT FROM 'gitblob:b1731f835e32dddfbe5d4481531e42e0127860bc'
 OR old_row.source_kind IS DISTINCT FROM 'GITHUB_SKILL'
 OR old_row.source_ref IS DISTINCT FROM 'github://cristhianlujan/claude-persona-lf-patch/skills/lf_judge_updater/SKILL.md'
 OR old_row.descriptor_status IS DISTINCT FROM 'CURRENT'
 THEN RAISE EXCEPTION 'J18_DESCRIPTOR_PREIMAGE_DRIFT'; END IF;
 IF NOT EXISTS (
 SELECT 1 FROM public.lf_operation_execution e JOIN public.lf_operation_execution_steps s USING(execution_id)
 WHERE e.execution_id='EXEC-SKILL-B79566A43B8BBC1A' AND e.target_code='LF_JUDGE_UPDATER'
 AND e.operation_code='ACTUALIZACION_SKILL_LF' AND e.status='COMPLETED' AND e.manifest->'operation_closed'='true'::jsonb
 AND s.step_id='report_output' AND s.status='STEP_PASS_WITH_EVIDENCE'
 AND s.evidence_payload->>'pr_number'='5255'
 AND s.evidence_payload->>'candidate_path'='skills/lf_judge_updater/SKILL.md'
 AND s.evidence_payload->>'source_sha256'='1b12b560b0abf5bbf3b9e1c57ed0c6ce1f0591b1e0ed5ebc3e9c9cf1d3f5002f'
 AND s.evidence_payload#>>'{trust_validation,verified_head_sha}'='9b7d6c12df72614b817acab90c2803f61785467c'
 AND s.evidence_payload#>'{trust_validation,valid}'='true'::jsonb
 AND s.evidence_payload#>>'{trust_validation,source}'='OIDC_EDGE_GITHUB_VERIFIED'
 ) THEN RAISE EXCEPTION 'J18_PUBLISHED_SOURCE_RECEIPT_REQUIRED'; END IF;
 SELECT to_jsonb(c) INTO STRICT cat_before FROM public.lf_skill_catalog_v1 c WHERE skill_code='LF_JUDGE_UPDATER';
 IF cat_before->>'status' IS DISTINCT FROM 'READY' OR cat_before->>'effect' IS DISTINCT FROM 'READ_ONLY'
 OR cat_before->>'required_operation' IS DISTINCT FROM 'EJECUCION_PERFIL_LF'
 OR cat_before->>'handler_fn' IS DISTINCT FROM 'lf_skill_h_lf_judge_updater_v1'
 THEN RAISE EXCEPTION 'J18_CATALOG_DRIFT'; END IF;
 SELECT jsonb_agg(to_jsonb(p) ORDER BY p.profile_code) INTO policy_before FROM public.lf_skill_selector_policy_v1 p WHERE skill_code='LF_JUDGE_UPDATER';
 IF policy_before IS NULL THEN RAISE EXCEPTION 'J18_POLICY_MISSING'; END IF;
 UPDATE public.lf_skill_selection_registry_v1
 SET source_revision='gitblob:1f9a581de361afb2d4dfdfe3fd47548090e1c673',
 descriptor='{"schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","description":"Diagnosticar, diseñar y probar la mejora del juez 18; entregar cambio ejecutable al Reparador y continuar hasta efecto gobernado verificado. La invocación READ_ONLY cubre únicamente diagnóstico/candidato; no concede autoridad de escritura.","selection_evidence":[{"kind":"PURPOSE","value":"Actualizar un juez LF específico de extremo a extremo dentro de la autoridad del pedido; una propuesta no satisface un pedido de actualización.","source_section":"Purpose"},{"kind":"ACTIVATION","value":"Reparador solicita mejorar juez exacto dentro del alcance autorizado.","source_section":"Activation"},{"kind":"BOUNDARY","value":"Piloto J18 exclusivamente; no escritura directa, promoción, autoautorización ni masificación. El Reparador conserva la responsabilidad del efecto gobernado.","source_section":"Boundary"}]}'::jsonb,
 synced_at=now()
 WHERE skill_code='LF_JUDGE_UPDATER' AND source_revision=old_row.source_revision;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 OR NOT EXISTS(SELECT 1 FROM public.lf_skill_selection_registry_v1 WHERE skill_code='LF_JUDGE_UPDATER' AND source_revision='gitblob:1f9a581de361afb2d4dfdfe3fd47548090e1c673' AND source_ref=old_row.source_ref AND source_kind=old_row.source_kind AND descriptor_status=old_row.descriptor_status)
 OR cat_before IS DISTINCT FROM (SELECT to_jsonb(c) FROM public.lf_skill_catalog_v1 c WHERE skill_code='LF_JUDGE_UPDATER')
 OR policy_before IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(p) ORDER BY p.profile_code) FROM public.lf_skill_selector_policy_v1 p WHERE skill_code='LF_JUDGE_UPDATER')
 THEN RAISE EXCEPTION 'J18_DESCRIPTOR_POSTFLIGHT_DRIFT'; END IF;
END $sync$;
COMMIT;
