BEGIN;
DO $activation$
DECLARE
  component constant text := 'LF-P5C-CODEX-CREATOR-READ-V1';
  revision constant text := '16e8cdb59ec8f06601ff4c8a4af2023ac6a31c8a5051923f62859553fb9eca5c';
  contract_digest constant text := '0c152c828f9348b69454e429a17392adcc18a1770a84864f5ab5fb7ec0600cd5';
  qualification constant uuid := 'f776df77-828d-4316-97b7-ca04cd88656d';
  qualification_train constant text := 'EXEC-DB-TRAIN-PR7842-20261226104300-R51936220342';
  train text; train_count integer; aid bigint; before jsonb; suites uuid[];
BEGIN
  SELECT count(*),min(execution_id) INTO train_count,train FROM public.lf_operation_execution
   WHERE operation_code='ACTUALIZACION_DB_LF' AND status='IN_PROGRESS'
     AND substr(target_code,15)='_lf_component_activate_agent_'||revision
     AND private.lf_component_train_authorized_v1(execution_id,'ACTIVATE','AGENT',revision) IS TRUE;
  IF train_count<>1 THEN RAISE EXCEPTION 'P5C_AGENT_ACTIVATION_AUTHORITY_REQUIRED'
    USING HINT='Use the exact ACTIVATE Train.'; END IF;
  SELECT q.suite_run_ids INTO suites FROM public.lf_qualification_receipts q
   JOIN public.lf_operation_execution e ON e.execution_id=q.source_execution_id AND e.status='COMPLETED'
   WHERE q.qualification_id=qualification AND q.subject_type='AGENT' AND q.subject_code=component
     AND q.revision_sha256=revision AND q.classification_fingerprint=contract_digest
     AND q.source_execution_id=qualification_train AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL;
  IF suites IS NULL OR private.lf_component_proof_v1('AGENT',component,revision,contract_digest,suites) IS NOT TRUE
  THEN RAISE EXCEPTION 'P5C_AGENT_ACTIVATION_PROOF_MISMATCH'
    USING HINT='Verify the completed QUALIFY Train, receipt and suite.'; END IF;
  IF EXISTS(SELECT 1 FROM private.lf_component_activations_v1 WHERE component_type='AGENT' AND component_code=component)
  THEN RAISE EXCEPTION 'P5C_AGENT_ACTIVATION_ALREADY_PRESENT'
    USING HINT='Read back the existing activation before any succession.'; END IF;
  SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]'::jsonb) INTO before FROM private.lf_component_activations_v1 a;
  aid:=private.lf_component_activate_v1('AGENT',component,revision,qualification,train);
  IF private.lf_component_activation_current_v1(aid) IS NOT TRUE OR private.lf_component_pin_valid_v1(aid) IS NOT TRUE
     OR NOT EXISTS (SELECT FROM private.lf_component_activations_v1 a JOIN private.lf_component_revisions_v1 r USING(component_type,component_code,revision_sha256) WHERE a.activation_id=aid AND a.consumer_scope='MODULO.D06' AND r.implementation->'compatible_lanes' = '["P5C:CREATOR:READ"]'::jsonb AND private.lf_agent_implementation_valid_v1(r.implementation))
     OR (SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]'::jsonb) FROM private.lf_component_activations_v1 a
         WHERE activation_id<>aid) IS DISTINCT FROM before
  THEN RAISE EXCEPTION 'P5C_AGENT_ACTIVATION_READBACK_FAILED'
    USING HINT='Inspect the pin, scope and resolver of this activation.'; END IF;
  RAISE NOTICE 'P5C_AGENT_ACTIVATED activation_id=%',aid;
END $activation$;
COMMIT;
