-- Publish the exact qualified interface need metadata revision using the canonical CAS.
BEGIN;
DO $promote$
DECLARE
  component constant text := 'SANDBOX_CONSTRUCTION';
  revision constant text := 'a0224bcf6f462bb878d6a654feb10b7948069dfc781d65bc14b826bb5af4b87c';
  predecessor constant text := 'fda62accf79c1a507fd8d8034b1523cb09a453ca38048a7ac6e184f6d5c81c4d';
  contract_digest constant text := 'd1c185d4db2a2bbf639819337b0e9850f688eb5a04de168e48cb725757f3050c';
  offer_contract constant text := '2bc60418f84c93e151cefd510d237abf361f6583a93ab6a1199fdac85ca5e6cb';
  qualification constant uuid := 'e927737b-3d9a-4b9c-b08f-889543d6cf91';
  qualification_train constant text := 'EXEC-DB-TRAIN-PR5741-20261211004000-R48682817058';
  train text; n integer; candidate jsonb; baseline jsonb; result jsonb;
BEGIN
  SELECT count(*),min(e.execution_id) INTO n,train FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
    AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_capability_interface_need_current_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
  IF n<>1 OR public.lf_router_downstream_authority_validate_v1(train)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
  THEN RAISE EXCEPTION 'INTERFACE_NEED_PROMOTION_TRAIN_REQUIRED'; END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(component,0));
  SELECT v.manifest INTO STRICT baseline FROM public.lf_capability_current c
  JOIN public.lf_capability_version_registry v USING (capability_code,version,manifest_sha256)
  WHERE c.capability_code=component AND c.version='2.1.0' AND c.manifest_sha256=predecessor
    AND v.release_state='RELEASED';
  SELECT v.manifest INTO STRICT candidate FROM public.lf_capability_version_registry v
  JOIN public.lf_capability_registry c USING (capability_code)
  WHERE v.capability_code=component AND v.version='2.2.0' AND v.manifest_sha256=revision
    AND v.release_state='RELEASED' AND c.status='ACTIVE';
  IF private.lf_component_digest_v1(candidate) IS DISTINCT FROM revision
    OR private.lf_component_digest_v1(baseline) IS DISTINCT FROM predecessor
    OR private.lf_component_digest_v1(candidate->'contract') IS DISTINCT FROM contract_digest
    OR candidate - ARRAY['version','compatibility'] IS DISTINCT FROM baseline - ARRAY['version','compatibility']
    OR candidate->'compatibility' IS DISTINCT FROM
      (baseline->'compatibility') || jsonb_build_object('supersedes','2.1.0','interface_discovery',$metadata$[{"interface_code":"EVALUATION_CRITERIA_MATERIAL_V1","contract_sha256":"2bc60418f84c93e151cefd510d237abf361f6583a93ab6a1199fdac85ca5e6cb","purpose_codes":["ASSESS_REQUIREMENTS"],"material_type":"CRITERIA","compatibility":{"schema_code":"LF_EVALUATION_CRITERIA_MATERIAL_V1","schema_sha256":"2bc60418f84c93e151cefd510d237abf361f6583a93ab6a1199fdac85ca5e6cb","payload_member":"criteria"},"material_key":"evaluation_material"}]$metadata$::jsonb)
    OR candidate#>>'{contract,evaluation_material,contract_sha256}' IS DISTINCT FROM offer_contract
    OR candidate#>>'{delivery,pre_reservation,state}' IS DISTINCT FROM 'INSTALLATION_HOLD'
  THEN RAISE EXCEPTION 'INTERFACE_NEED_PROMOTION_MANIFEST_DRIFT'; END IF;

  IF NOT EXISTS (
    SELECT FROM public.lf_qualification_receipts q
    JOIN public.lf_test_suite_runs s ON s.suite_run_id=ANY(q.suite_run_ids)
    JOIN public.lf_operation_execution e ON e.execution_id=q.source_execution_id
    WHERE q.qualification_id=qualification AND q.subject_type='CAPABILITY' AND q.subject_code=component
      AND q.revision_sha256=revision AND q.classification_fingerprint=contract_digest
      AND q.invalidated_at IS NULL AND q.qualified_at IS NOT NULL AND q.lifecycle_state_code='QUAL_QUALIFIED'
      AND e.execution_id=qualification_train AND e.status='COMPLETED'
      AND s.tests_total=2 AND s.tests_passed=2
  )
    OR public.lf_qualification_current_v1('CAPABILITY',component,revision) IS NOT TRUE
    OR public.lf_qualification_current_v1('CAPABILITY',component,predecessor) IS NOT TRUE
  THEN RAISE EXCEPTION 'INTERFACE_NEED_PROMOTION_QUALIFICATION_REQUIRED'; END IF;

  result:=public.fn_lf_capability_promote_v1(component,'2.2.0',predecessor,train,'QUALIFIED_INTERFACE_DISCOVERY_METADATA_ONLY');
  IF result->'ready' IS DISTINCT FROM 'true'::jsonb OR result->>'decision' IS DISTINCT FROM 'PROMOTED_CURRENT'
    OR result->>'manifest_sha256' IS DISTINCT FROM revision OR result->>'previous_version' IS DISTINCT FROM '2.1.0'
    OR NOT EXISTS (SELECT FROM public.lf_capability_current c WHERE c.capability_code=component
      AND c.version='2.2.0' AND c.manifest_sha256=revision AND c.previous_version='2.1.0' AND c.promoted_by_execution_id=train)
  THEN RAISE EXCEPTION 'INTERFACE_NEED_PROMOTION_READBACK_INVALID'; END IF;
END $promote$;
COMMIT;
