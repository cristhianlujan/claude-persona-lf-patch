-- One-time disposition of the two pre-write tests #6271 and #6272.
-- Preserve manifests, attempts, steps and the profile. Abort together on drift.
BEGIN;
SET LOCAL TIME ZONE 'UTC';
DO $lf_cancel$
DECLARE
  v_actor text;
  v_code_prefix constant text := 'PROFILE_UPDATE.TEST_CANCELLED.';
  v_target constant text := 'PERFIL-PRODUCT-DIRECTOR-LF';
  v_row record;
  v_exec text;
  v_ref text;
  v_man jsonb;
  v_event bigint;
  v_before bigint;
  v_asset_pre jsonb;
BEGIN
  SELECT execution_id INTO STRICT v_actor FROM public.lf_operation_execution
    WHERE operation_code='ACTUALIZACION_DB_LF' AND status='IN_PROGRESS'
    AND manifest->>'producer'='lf-migration-merge-train' AND target_type='MIGRATION'
    AND target_code='20261221024500_lf_profile_update_reconcile_prewrite_tests_v1' AND target_path='supabase/migrations/'||target_code||'.sql';
  SELECT COUNT(*) INTO v_before FROM public.lf_operation_execution
    WHERE operation_code='ACTUALIZACION_PERFIL_LF' AND status='IN_PROGRESS';
  SELECT to_jsonb(a) INTO v_asset_pre FROM public.lf_activos a
    WHERE a.tipo_activo='PERFIL' AND a.codigo_activo=v_target AND a.archived_at IS NULL;
  IF v_asset_pre IS NULL THEN RAISE EXCEPTION 'RECONCILE_TEST_PROFILE_PREIMAGE_MISSING'; END IF;
  IF (SELECT COUNT(*) FROM private.lf_event_type_contracts_v2
      WHERE event_type='ARTIFACT_RECONCILED' AND active AND contract_mode='OPERATIONAL'
        AND 'operational-event/v2'=ANY(allowed_evidence_schemas))<>1
  THEN RAISE EXCEPTION 'RECONCILE_TEST_EVENT_AUTHORITY_MISSING'; END IF;

  FOR v_row IN SELECT * FROM (VALUES
      ('EXEC-SKILL-0D8C838FF097E73B',8,false,'58192e545af3470457af1426c4d24c3a','e4ca4cc246d9f9f33e8ac49af644e623','d1917182372208c0973b417da69370f0'),
      ('EXEC-SKILL-8B9CF8E333418A20',8,false,'ecb8bac10efaac6260c6a80e5c1bf978','50fa4fb093e67dd00d422318efaa613e','c9b4fd8b9e23713387f7dfddef8de55a')
    ) AS x(exec_id,passes,wrote_branch,man,steps,attempts)
  LOOP
    v_exec := v_row.exec_id;
    v_ref := v_code_prefix || v_exec;
    SELECT e.manifest INTO v_man FROM public.lf_operation_execution e
      WHERE e.execution_id=v_exec
        AND e.operation_code='ACTUALIZACION_PERFIL_LF'
        AND e.status='IN_PROGRESS' AND e.completed_at IS NULL
        AND e.target_type='PERFIL' AND e.target_code=v_target
        AND e.target_path='profiles/product_director_lf/SKILL.md'
        AND e.manifest->>'github_write_executed'='false'
        AND e.manifest->>'runtime_write_executed'='false'
        AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
        AND (e.lease_expires_at IS NULL OR e.lease_expires_at < clock_timestamp())
      FOR UPDATE;
    IF v_man IS NULL THEN RAISE EXCEPTION 'RECONCILE_TEST_EXECUTION_NOT_FOUND_OR_NOT_ELIGIBLE:%', v_exec; END IF;
    IF md5(v_man::text) IS DISTINCT FROM v_row.man
       OR (SELECT md5(jsonb_agg(to_jsonb(s) ORDER BY step_order)::text) FROM public.lf_operation_execution_steps s WHERE execution_id=v_exec) IS DISTINCT FROM v_row.steps
       OR (SELECT md5(jsonb_agg(to_jsonb(t) ORDER BY attempt_id)::text) FROM private.lf_operation_step_attempts_v1 t WHERE execution_id=v_exec) IS DISTINCT FROM v_row.attempts
    THEN RAISE EXCEPTION 'TEST_EVIDENCE_DRIFT:%', v_exec USING HINT='Compare the manifest, steps and attempts with the two approved pre-write tests before retrying'; END IF;
    IF (SELECT COUNT(*) FROM public.lf_operation_execution_steps s
          WHERE s.execution_id=v_exec AND s.status='STEP_PASS_WITH_EVIDENCE') <> v_row.passes
       OR EXISTS (SELECT 1 FROM public.lf_operation_execution_steps s
          WHERE s.execution_id=v_exec AND s.status<>'STEP_PASS_WITH_EVIDENCE')
       OR EXISTS (SELECT 1 FROM public.lf_operation_execution_steps s
          WHERE s.execution_id=v_exec AND s.step_id IN
            ('deterministic_validation','semantic_judge','regression_after','post_merge_reconcile','close','report_output'))
       OR (v_row.wrote_branch <> EXISTS (SELECT 1 FROM public.lf_operation_execution_steps s
          WHERE s.execution_id=v_exec AND s.step_id='github_write'))
    THEN RAISE EXCEPTION 'RECONCILE_TEST_STEP_SET_DRIFT:%', v_exec; END IF;
    IF EXISTS (SELECT 1 FROM public.lf_eventos ev
        WHERE ev.evento_tipo='ARTIFACT_RECONCILED' AND ev.entidad_codigo=v_ref)
    THEN RAISE EXCEPTION 'RECONCILE_TEST_ALREADY_DISPOSED:%', v_exec; END IF;

    INSERT INTO public.lf_eventos(
      evento_tipo, entidad_tipo, entidad_codigo, descripcion, severidad, origen, created_by_execution_id, payload
    ) VALUES ('ARTIFACT_RECONCILED', 'EXECUTION', v_ref,
      'Differential reuse test stopped before write. No profile change delivered.',
      'INFO', 'DERIVE_FROM_EXECUTION_ID', v_actor,
      jsonb_build_object(
        'evidence_schema_version', 'operational-event/v2',
        'execution_id', v_actor,
        'producer', 'PROFILE_UPDATE_TEST_DISPOSITION_V1',
        'purpose', 'Close the authorized pre-write test while retaining all evidence',
        'acceptance_declared', false,
        'occurred_at', clock_timestamp(),
        'operation_code', 'ACTUALIZACION_PERFIL_LF',
        'historical_execution_id', v_exec,
        'prior_status', 'IN_PROGRESS',
        'disposition', 'CANCELLED',
        'reason', 'TEST_SCOPE_ENDED_AT_REGRESSION_PLAN_NO_WRITE',
        'historical_passed_steps', v_row.passes,
        'retained_manifest_sha256', encode(extensions.digest(convert_to(v_man::text, 'UTF8'), 'sha256'), 'hex'),
        'work_delivered', false,
        'github_write_evidenced', v_row.wrote_branch,
        'current_profile_changed', false,
        'runtime_changed', false
      )) RETURNING id INTO v_event;

    UPDATE public.lf_operation_execution e
      SET status='CANCELLED', completed_at=clock_timestamp(), updated_by_execution_id=v_actor
      WHERE e.execution_id=v_exec AND e.status='IN_PROGRESS' AND e.manifest=v_man;
    IF NOT FOUND THEN RAISE EXCEPTION 'RECONCILE_TEST_CANCELLATION_REJECTED:%', v_exec; END IF;

    IF (SELECT COUNT(*) FROM public.lf_operation_execution e
          WHERE e.execution_id=v_exec AND e.status='CANCELLED' AND e.manifest=v_man
            AND e.updated_by_execution_id=v_actor AND e.completed_at IS NOT NULL) <> 1
       OR (SELECT COUNT(*) FROM public.lf_eventos ev
          WHERE ev.id=v_event AND ev.entidad_codigo=v_ref
            AND ev.payload->>'disposition'='CANCELLED'
            AND ev.payload->>'work_delivered'='false') <> 1
    THEN RAISE EXCEPTION 'RECONCILE_TEST_ROW_READBACK_FAILED:%', v_exec; END IF;
    IF md5(v_man::text) IS DISTINCT FROM v_row.man
       OR (SELECT md5(jsonb_agg(to_jsonb(s) ORDER BY step_order)::text) FROM public.lf_operation_execution_steps s WHERE execution_id=v_exec) IS DISTINCT FROM v_row.steps
       OR (SELECT md5(jsonb_agg(to_jsonb(t) ORDER BY attempt_id)::text) FROM private.lf_operation_step_attempts_v1 t WHERE execution_id=v_exec) IS DISTINCT FROM v_row.attempts
    THEN RAISE EXCEPTION 'TEST_EVIDENCE_DRIFT:%', v_exec USING HINT='Compare the manifest, steps and attempts with the two approved pre-write tests before retrying'; END IF;
  END LOOP;

  IF (SELECT COUNT(*) FROM public.lf_operation_execution
        WHERE operation_code='ACTUALIZACION_PERFIL_LF' AND status='IN_PROGRESS') <> v_before - 2
     OR (SELECT COUNT(*) FROM public.lf_eventos
        WHERE evento_tipo='ARTIFACT_RECONCILED' AND entidad_codigo LIKE v_code_prefix || '%') <> 2
     OR (SELECT to_jsonb(a) FROM public.lf_activos a
        WHERE a.tipo_activo='PERFIL' AND a.codigo_activo=v_target AND a.archived_at IS NULL) IS DISTINCT FROM v_asset_pre
  THEN RAISE EXCEPTION 'RECONCILE_TEST_FINAL_READBACK_FAILED'; END IF;
END
$lf_cancel$;
COMMIT;
