-- Activate the qualified revision and exercise the live Creator entry point
-- inside a rollback block. The component promotion and its readback persist.
BEGIN;
DO $activation$
DECLARE
  operation constant text := 'CREACION_PERFIL_LF';
  judge constant text := 'MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1';
  component constant text := operation||'/'||judge;
  revision constant text := 'c9bee4a0fecc91185fb39398d2605a5be635bea19e8ef433f426691b3cd048f1';
  contract_digest constant text := '7ba3ffdd1b138dac2cc2ad281e7f82c94c251df1c093db4e8d5f0f8874368179';
  qualification constant uuid := '411b1d35-8081-4c76-903c-bd7bec527d27';
  qualification_train constant text := 'EXEC-DB-TRAIN-PR5535-20261209004500-R48199708789';
  historical constant text := 'EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-004';
  historical_r1 constant text := '452b657ed941e3031566a681c93e28de28a7e2e9bdfa05227fde3dc493bd79b4';
  train public.lf_operation_execution%ROWTYPE;
  operation_revision text;
  operation_receipts bigint;
  old_judges jsonb;
  old_clean_steps bigint;
  activation_id bigint;
  probe_id text;
  begin_result jsonb;
  probe_pin jsonb;
  effective_method jsonb;
  expected_implementation jsonb;
  readback jsonb;
BEGIN
  SELECT e.* INTO STRICT train FROM public.lf_operation_execution e
   WHERE e.operation_code='ACTUALIZACION_DB_LF'
     AND substr(e.target_code,15)='_lf_component_activate_evaluator_'||revision
     AND private.lf_component_train_authorized_v1(e.execution_id,'ACTIVATE','EVALUATOR',revision) IS TRUE;

  SELECT r.implementation INTO STRICT expected_implementation FROM private.lf_component_revisions_v1 r
   WHERE r.component_type='EVALUATOR' AND r.component_code=component
     AND r.revision_sha256=revision AND r.contract_sha256=contract_digest;

  IF NOT EXISTS (SELECT 1 FROM public.lf_qualification_receipts q
    WHERE q.qualification_id=qualification AND q.subject_type='EVALUATOR' AND q.subject_code=component
      AND q.revision_sha256=revision AND q.classification_fingerprint=contract_digest
      AND q.source_execution_id=qualification_train AND q.lifecycle_state_code='QUAL_QUALIFIED'
      AND q.invalidated_at IS NULL) THEN
    RAISE EXCEPTION 'LF_COMPONENT_ACTIVATION_QUALIFICATION_MISMATCH';
  END IF;

  operation_revision := public.lf_operation_revision_sha256_v1(operation);
  SELECT count(*) INTO operation_receipts FROM public.lf_qualification_receipts q
   WHERE q.subject_type='OPERATION' AND q.subject_code=operation;
  SELECT jsonb_agg(to_jsonb(j) ORDER BY j.judge_code) INTO old_judges
    FROM public.lf_creator_pinned_judges_v1(historical) j;
  SELECT count(*) INTO old_clean_steps FROM public.lf_operation_execution_steps s
    WHERE s.execution_id=historical AND s.status='STEP_CLEAN_PASS';
  IF public.lf_qualification_current_v1('OPERATION',operation,operation_revision) IS NOT TRUE
     OR public.lf_creator_pinned_revision_read_v1(historical) IS DISTINCT FROM historical_r1
     OR old_judges IS NULL OR old_clean_steps<>18 THEN
    RAISE EXCEPTION 'LF_COMPONENT_ACTIVATION_CREATOR_BASELINE_UNAVAILABLE';
  END IF;

  activation_id := private.lf_component_activate_v1('EVALUATOR',component,revision,qualification,train.execution_id);
  probe_id := 'EXEC-LF-COMPONENT-PIN-READBACK-'||(train.manifest->>'train_run_id');

  BEGIN
    -- Invokes real admission, qualification, pin and init-step guards.
    -- The synthetic target exists only within this rollback block.
    begin_result := public.lf_profile_creation_begin_v1(
      probe_id,'PERFIL-PILOTO-REVISION-COMPONENTE-LF',train.target_repo,'profiles/piloto_revision_componente',
      private.lf_component_digest_v1(jsonb_build_array('LF_COMPONENT_LIVE_PIN_READBACK_V1',probe_id,component,revision)),
      probe_id,train.execution_id,
      jsonb_build_object('mode','LF_COMPONENT_LIVE_PIN_READBACK_V1','read_only',true,'no_write',true,
        'no_officialization',true,'promotion_allowed',false));
    IF begin_result->>'execution_id' IS DISTINCT FROM probe_id
      OR begin_result->>'init_step' IS DISTINCT FROM 'RECORDED'
      OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps s
          WHERE s.execution_id=probe_id AND s.step_id='init_execution'
            AND s.evidence_payload->>'recorded_by_rpc'='lf_profile_creation_begin_v1') THEN
      RAISE EXCEPTION 'LF_COMPONENT_LIVE_PIN_BEGIN_FAILED';
    END IF;

    probe_pin := public.lf_creator_pinned_context_v1(probe_id);
    SELECT j.pass_if->'native_evaluation_method' INTO STRICT effective_method
      FROM public.lf_creator_pinned_judges_v1(probe_id) j WHERE j.judge_code=judge;
    IF probe_pin->>'revision_sha256' IS DISTINCT FROM operation_revision
       OR probe_pin->'evaluator_pins'->>component IS DISTINCT FROM activation_id::text
       OR effective_method->'version' IS DISTINCT FROM expected_implementation->'version'
       OR effective_method->'sequence' IS DISTINCT FROM expected_implementation->'sequence' THEN
      RAISE EXCEPTION 'LF_COMPONENT_LIVE_PIN_SELECTION_FAILED';
    END IF;

    readback := jsonb_build_object(
      'schema_version','LF_COMPONENT_LIVE_PIN_READBACK_V1','result','PASS','probe_execution_id',probe_id,
      'probe_rolled_back',true,'creator_init_step',begin_result->>'init_step',
      'operation_revision_sha256',operation_revision,'component_type','EVALUATOR','component_code',component,
      'activation_id',activation_id,'qualification_id',qualification,'component_revision_sha256',revision,
      'contract_sha256',contract_digest,'served_version',effective_method->>'version',
      'served_implementation_sha256',private.lf_component_digest_v1(expected_implementation),
      'preserved_execution_id',historical,'preserved_revision_sha256',historical_r1,'preserved_clean_steps',old_clean_steps);
    RAISE EXCEPTION USING ERRCODE='ZX731',MESSAGE='LF_COMPONENT_LIVE_PIN_READBACK_ROLLBACK';
  EXCEPTION WHEN SQLSTATE 'ZX731' THEN
    IF readback IS NULL THEN RAISE; END IF;
  END;

  IF EXISTS (SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=probe_id)
     OR public.lf_operation_revision_sha256_v1(operation) IS DISTINCT FROM operation_revision
     OR public.lf_qualification_current_v1('OPERATION',operation,operation_revision) IS NOT TRUE
     OR (SELECT count(*) FROM public.lf_qualification_receipts q
         WHERE q.subject_type='OPERATION' AND q.subject_code=operation) IS DISTINCT FROM operation_receipts
     OR public.lf_creator_pinned_revision_read_v1(historical) IS DISTINCT FROM historical_r1
     OR (SELECT jsonb_agg(to_jsonb(j) ORDER BY j.judge_code)
         FROM public.lf_creator_pinned_judges_v1(historical) j) IS DISTINCT FROM old_judges
     OR (SELECT count(*) FROM public.lf_operation_execution_steps s WHERE s.execution_id=historical
           AND s.status='STEP_CLEAN_PASS') IS DISTINCT FROM old_clean_steps THEN
    RAISE EXCEPTION 'LF_COMPONENT_LIVE_PIN_INTEGRITY_FAILED';
  END IF;

  UPDATE public.lf_operation_execution e
     SET manifest=e.manifest||jsonb_build_object('lf_component_activation_readback_v1',readback)
   WHERE e.execution_id=train.execution_id AND e.status='IN_PROGRESS'
     AND NOT (e.manifest ? 'lf_component_activation_readback_v1');
  IF NOT FOUND THEN RAISE EXCEPTION 'LF_COMPONENT_LIVE_PIN_RECEIPT_CONFLICT'; END IF;
  RAISE NOTICE 'LF_COMPONENT_LIVE_PIN_READBACK_V1=%',readback;
END $activation$;
COMMIT;
