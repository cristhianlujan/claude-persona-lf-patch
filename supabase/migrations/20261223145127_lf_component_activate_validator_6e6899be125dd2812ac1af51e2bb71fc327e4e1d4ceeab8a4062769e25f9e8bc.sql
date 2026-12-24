-- ACTIVATE only: D06 may compute the qualified fact. No rule is published here.
BEGIN;
DO $activation$
DECLARE
  component constant text := 'required_skills_completed';
  revision constant text := '6e6899be125dd2812ac1af51e2bb71fc327e4e1d4ceeab8a4062769e25f9e8bc';
  contract_digest constant text := '489da66952454ddf3778e05f18d9cfbf6e3a171dcb83b7cb7ce179e03936ecc8';
  qualification constant uuid := '0c4c9e0d-0c2b-42aa-854e-83f4ae8b7115';
  qualification_train constant text := 'EXEC-DB-TRAIN-PR7123-20261223144415-R51360558815';
  train text; train_count integer; aid bigint; before jsonb; suites uuid[];
BEGIN
  SELECT count(*),min(execution_id) INTO train_count,train FROM public.lf_operation_execution
   WHERE operation_code='ACTUALIZACION_DB_LF' AND status='IN_PROGRESS'
     AND substr(target_code,15)='_lf_component_activate_validator_'||revision
     AND private.lf_component_train_authorized_v1(execution_id,'ACTIVATE','VALIDATOR',revision) IS TRUE;
  IF train_count<>1 THEN RAISE EXCEPTION 'REQUIRED_SKILL_ACTIVATION_AUTHORITY_REQUIRED'
    USING HINT='Use the exact ACTIVATE Train.'; END IF;
  SELECT q.suite_run_ids INTO suites FROM public.lf_qualification_receipts q
   JOIN public.lf_operation_execution e ON e.execution_id=q.source_execution_id AND e.status='COMPLETED'
   WHERE q.qualification_id=qualification AND q.subject_type='VALIDATOR' AND q.subject_code=component
     AND q.revision_sha256=revision AND q.classification_fingerprint=contract_digest
     AND q.source_execution_id=qualification_train AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL;
  IF suites IS NULL OR private.lf_component_proof_v1('VALIDATOR',component,revision,contract_digest,suites) IS NOT TRUE
  THEN RAISE EXCEPTION 'REQUIRED_SKILL_ACTIVATION_PROOF_MISMATCH'
    USING HINT='Verify the completed QUALIFY Train, receipt and suite.'; END IF;
  IF EXISTS(SELECT 1 FROM private.lf_component_activations_v1 WHERE component_type='VALIDATOR' AND component_code=component)
  THEN RAISE EXCEPTION 'REQUIRED_SKILL_ACTIVATION_ALREADY_PRESENT'
    USING HINT='Read back the existing activation before any succession.'; END IF;
  SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]'::jsonb) INTO before FROM private.lf_component_activations_v1 a;
  aid:=private.lf_component_activate_v1('VALIDATOR',component,revision,qualification,train);
  IF private.lf_component_activation_current_v1(aid) IS NOT TRUE OR private.lf_component_pin_valid_v1(aid) IS NOT TRUE
     OR private.lf_d06_validator_resolve_v1(component,'VALIDATOR/'||component||'/'||revision,'PINNED')->'activation_id' IS DISTINCT FROM to_jsonb(aid)
     OR (SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]'::jsonb) FROM private.lf_component_activations_v1 a
         WHERE activation_id<>aid) IS DISTINCT FROM before
  THEN RAISE EXCEPTION 'REQUIRED_SKILL_ACTIVATION_READBACK_FAILED'
    USING HINT='Inspect the pin, scope and resolver of this activation.'; END IF;
  RAISE NOTICE 'REQUIRED_SKILL_ACTIVATED activation_id=%',aid;
END $activation$;
COMMIT;
