-- ACTIVATE only: D06 may compute the qualified fact. No rule is published here.
BEGIN;
DO $activation$
DECLARE
  component constant text := 'child_operations_closed';
  revision constant text := '81d2aec4cfb8608e3ef1f438a0cfc7bc8a61bbcf787e248189ffc6bf59f8d8e9';
  contract_digest constant text := '7d1591eac093163fe9b011662d5ac0ac601b1cbb6eaa5b260a3d404d3b1ecc8d';
  qualification constant uuid := '6ce3e08b-9153-498a-a761-56566f256548';
  qualification_train constant text := 'EXEC-DB-TRAIN-PR7404-20261224060739-R51578288092';
  train text; train_count integer; aid bigint; before jsonb; suites uuid[];
BEGIN
  SELECT count(*),min(execution_id) INTO train_count,train FROM public.lf_operation_execution
   WHERE operation_code='ACTUALIZACION_DB_LF' AND status='IN_PROGRESS'
     AND substr(target_code,15)='_lf_component_activate_validator_'||revision
     AND private.lf_component_train_authorized_v1(execution_id,'ACTIVATE','VALIDATOR',revision) IS TRUE;
  IF train_count<>1 THEN RAISE EXCEPTION 'CHILD_OPERATION_ACTIVATION_AUTHORITY_REQUIRED'
    USING HINT='Use the exact ACTIVATE Train.'; END IF;
  SELECT q.suite_run_ids INTO suites FROM public.lf_qualification_receipts q
   JOIN public.lf_operation_execution e ON e.execution_id=q.source_execution_id AND e.status='COMPLETED'
   WHERE q.qualification_id=qualification AND q.subject_type='VALIDATOR' AND q.subject_code=component
     AND q.revision_sha256=revision AND q.classification_fingerprint=contract_digest
     AND q.source_execution_id=qualification_train AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL;
  IF suites IS NULL OR private.lf_component_proof_v1('VALIDATOR',component,revision,contract_digest,suites) IS NOT TRUE
  THEN RAISE EXCEPTION 'CHILD_OPERATION_ACTIVATION_PROOF_MISMATCH'
    USING HINT='Verify the completed QUALIFY Train, receipt and suite.'; END IF;
  IF EXISTS(SELECT 1 FROM private.lf_component_activations_v1 WHERE component_type='VALIDATOR' AND component_code=component)
  THEN RAISE EXCEPTION 'CHILD_OPERATION_ACTIVATION_ALREADY_PRESENT'
    USING HINT='Read back the existing activation before any succession.'; END IF;
  SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]'::jsonb) INTO before FROM private.lf_component_activations_v1 a;
  aid:=private.lf_component_activate_v1('VALIDATOR',component,revision,qualification,train);
  IF private.lf_component_activation_current_v1(aid) IS NOT TRUE OR private.lf_component_pin_valid_v1(aid) IS NOT TRUE
     OR private.lf_d06_validator_resolve_v1(component,'VALIDATOR/'||component||'/'||revision,'PINNED')->'activation_id' IS DISTINCT FROM to_jsonb(aid)
     OR (SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]'::jsonb) FROM private.lf_component_activations_v1 a
         WHERE activation_id<>aid) IS DISTINCT FROM before
  THEN RAISE EXCEPTION 'CHILD_OPERATION_ACTIVATION_READBACK_FAILED'
    USING HINT='Inspect the pin, scope and resolver of this activation.'; END IF;
  RAISE NOTICE 'CHILD_OPERATION_ACTIVATED activation_id=%',aid;
END $activation$;
COMMIT;
