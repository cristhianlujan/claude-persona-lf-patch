-- Promote exact independently qualified data-only document. No profile or runtime changes.
BEGIN;
DO $promote$
DECLARE
  component constant text := 'PROFILE_CONTEXT_SOURCE_SALY_ADMIN_DOCUMENT';
  revision constant text := 'c9c20dfa411d3fb3fbfe224a097ea3d88d9884607530867e066c2d9d6bf5e80b';
  contract_digest constant text := '8affb44bf4c8fd83282fdce24fdb2733f404e887f7d8299578c26fc42e14f78c';
  qualification constant uuid := '48c50696-1947-47aa-87e3-42750cfa90d0';
  qualification_train constant text := 'EXEC-DB-TRAIN-PR6985-20261223043100-R51262990671';
  train text; n integer; candidate jsonb; result jsonb;
BEGIN
  SELECT count(*),min(e.execution_id) INTO n,train FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
    AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_profile_context_real_source_current_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
  IF n<>1 OR public.lf_router_downstream_authority_validate_v1(train)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
  THEN RAISE EXCEPTION 'PROFILE_CONTEXT_SOURCE_PROMOTION_TRAIN_REQUIRED'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(component,0));
  SELECT v.manifest INTO STRICT candidate FROM public.lf_capability_version_registry v
    JOIN public.lf_capability_registry c USING(capability_code)
    WHERE v.capability_code=component AND v.version='1.0.0' AND v.manifest_sha256=revision
    AND v.release_state='RELEASED' AND c.status='ACTIVE';
  IF private.lf_component_digest_v1(candidate) IS DISTINCT FROM revision
    OR private.lf_component_digest_v1(candidate->'contract') IS DISTINCT FROM contract_digest
    OR candidate#>>'{installation,state}' IS DISTINCT FROM 'INSTALLATION_HOLD'
    OR candidate#>>'{delivery,effect_authority}' IS DISTINCT FROM 'false'
    OR EXISTS(SELECT 1 FROM public.lf_capability_current WHERE capability_code=component)
  THEN RAISE EXCEPTION 'PROFILE_CONTEXT_SOURCE_PROMOTION_MANIFEST_DRIFT'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.lf_qualification_receipts q
      JOIN public.lf_test_suite_runs s ON s.suite_run_id=ANY(q.suite_run_ids)
      JOIN public.lf_operation_execution e ON e.execution_id=q.source_execution_id
      WHERE q.qualification_id=qualification AND q.subject_type='CAPABILITY' AND q.subject_code=component
      AND q.revision_sha256=revision AND q.classification_fingerprint=contract_digest
      AND q.invalidated_at IS NULL AND q.qualified_at IS NOT NULL AND q.lifecycle_state_code='QUAL_QUALIFIED'
      AND e.execution_id=qualification_train AND e.status='COMPLETED'
      AND s.tests_total=4 AND s.tests_passed=4 AND s.status='PASSED' AND s.commit_sha='78e96ca12f0bf5e7b7062fc98d0c15a433635ad0')
    OR public.lf_qualification_current_v1('CAPABILITY',component,revision) IS NOT TRUE
  THEN RAISE EXCEPTION 'PROFILE_CONTEXT_SOURCE_PROMOTION_QUALIFICATION_REQUIRED'; END IF;
  result:=public.fn_lf_capability_promote_v1(component,'1.0.0',NULL,train,'QUALIFIED_DOCUMENTARY_CONTEXT_SOURCE_READ_ONLY');
  IF result->'ready' IS DISTINCT FROM 'true'::jsonb OR result->>'decision' IS DISTINCT FROM 'PROMOTED_CURRENT'
    OR result->>'manifest_sha256' IS DISTINCT FROM revision
    OR NOT EXISTS(SELECT FROM public.lf_capability_current c WHERE c.capability_code=component
      AND c.version='1.0.0' AND c.manifest_sha256=revision AND c.previous_version IS NULL AND c.promoted_by_execution_id=train)
  THEN RAISE EXCEPTION 'PROFILE_CONTEXT_SOURCE_PROMOTION_READBACK_INVALID'; END IF;
END $promote$;
COMMIT;
