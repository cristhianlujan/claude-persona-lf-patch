-- Exact descriptor source revision synchronization after PR #5472, merge 7b2d03b644b388164f657f99f5de0790bde86210.
-- Child EXEC-SKILL-0FBA46C04E45D36E closed 14/14; owner authorized descriptor-only sync 2026-12-08 11:10 Lima.
-- Metadata only: preserve descriptor content, catalog, selector policy, judges, Creator revision and historical receipts.
BEGIN;
DO $sync$
DECLARE
 old_row public.lf_skill_selection_registry_v1%ROWTYPE;
 cat_before jsonb;
 policy_before jsonb;
 n integer;
 tr text;
 train_count integer;
BEGIN
 SELECT count(*),min(e.execution_id) INTO train_count,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_judge_updater_benchmark_descriptor_sync_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF train_count<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'LF_JUDGE_UPDATER_BENCHMARK_SYNC_TRAIN_REQUIRED'; END IF;
 SELECT * INTO STRICT old_row FROM public.lf_skill_selection_registry_v1 WHERE skill_code='LF_JUDGE_UPDATER' FOR UPDATE;
 IF old_row.source_revision IS DISTINCT FROM 'gitblob:2eceee9402e301919699cc32e52e55e5eb80b03b'
 OR old_row.source_kind IS DISTINCT FROM 'GITHUB_SKILL'
 OR old_row.source_ref IS DISTINCT FROM 'github://cristhianlujan/claude-persona-lf-patch/skills/lf_judge_updater/SKILL.md'
 OR old_row.descriptor_status IS DISTINCT FROM 'CURRENT'
 THEN RAISE EXCEPTION 'J18_DESCRIPTOR_PREIMAGE_DRIFT'; END IF;
 IF NOT EXISTS (
 SELECT 1 FROM public.lf_operation_execution e JOIN public.lf_operation_execution_steps s USING(execution_id)
 WHERE e.execution_id='EXEC-SKILL-0FBA46C04E45D36E' AND e.target_code='LF_JUDGE_UPDATER'
 AND e.operation_code='ACTUALIZACION_SKILL_LF' AND e.status='COMPLETED' AND e.manifest->'operation_closed'='true'::jsonb
 AND s.step_id='report_output' AND s.status='STEP_PASS_WITH_EVIDENCE'
 AND s.evidence_payload->>'pr_number'='5472'
 AND s.evidence_payload->>'candidate_path'='skills/lf_judge_updater/SKILL.md'
 AND s.evidence_payload->>'source_sha256'='a071f3c507a69eba66d87b014f1326200562d80c438c6f50ea1d2e00d29f3ee4'
 AND s.evidence_payload#>>'{trust_validation,verified_head_sha}'='f10e1020816f890c180c573426d294f141624341'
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
 SET source_revision='gitblob:9cd7b6a8e34f751871c5526f76c2eddab3f57cba',
 synced_at=now()
 WHERE skill_code='LF_JUDGE_UPDATER' AND source_revision=old_row.source_revision;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 OR NOT EXISTS(SELECT 1 FROM public.lf_skill_selection_registry_v1 WHERE skill_code='LF_JUDGE_UPDATER' AND source_revision='gitblob:9cd7b6a8e34f751871c5526f76c2eddab3f57cba' AND source_ref=old_row.source_ref AND source_kind=old_row.source_kind AND descriptor_status=old_row.descriptor_status)
 OR old_row.descriptor IS DISTINCT FROM (SELECT descriptor FROM public.lf_skill_selection_registry_v1 WHERE skill_code='LF_JUDGE_UPDATER')
 OR cat_before IS DISTINCT FROM (SELECT to_jsonb(c) FROM public.lf_skill_catalog_v1 c WHERE skill_code='LF_JUDGE_UPDATER')
 OR policy_before IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(p) ORDER BY p.profile_code) FROM public.lf_skill_selector_policy_v1 p WHERE skill_code='LF_JUDGE_UPDATER')
 THEN RAISE EXCEPTION 'J18_DESCRIPTOR_POSTFLIGHT_DRIFT'; END IF;
END $sync$;
COMMIT;
