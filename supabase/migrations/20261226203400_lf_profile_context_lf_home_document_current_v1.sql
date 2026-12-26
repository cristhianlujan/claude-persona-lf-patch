-- Promote exact CI-qualified data-only document. No profile or runtime changes.
BEGIN;
DO $promote$
DECLARE
  component constant text := 'PROFILE_CONTEXT_SOURCE_LF_HOME_DOCUMENT';
  revision constant text := '96685e9ed2647b2964a1e963033f3d912c43818338935cc90b8fd252a1b9af84';
  contract_digest constant text := '83b2cefd0122c481316b0b82ff4e652dab433a61b6d10a7b3418d5b1f17de7f8';
  qualification constant uuid := '47ffd19b-4904-4f58-874e-fe89ae67e8d0';
  qualification_train constant text := 'EXEC-DB-TRAIN-PR7874-20261226203000-R52004489060';
  train text; n integer; candidate jsonb; result jsonb;
BEGIN
  SELECT count(*),min(e.execution_id) INTO n,train FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
    AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_profile_context_lf_home_document_current_v1$'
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
      AND s.tests_total=4 AND s.tests_passed=4 AND s.status='PASSED' AND s.commit_sha='8d0965fcd0a467dc738b238d7b22f88bfd7aa94b')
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
