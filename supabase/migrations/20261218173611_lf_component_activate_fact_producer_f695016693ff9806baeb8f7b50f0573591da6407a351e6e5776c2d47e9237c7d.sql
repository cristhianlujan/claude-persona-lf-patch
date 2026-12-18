-- P2c. Only the qualified D06 binding. Rule publication is separate.
BEGIN;
DO $activation$
DECLARE
  component constant text := 'ci_wait_age_seconds';
  revision constant text := 'f695016693ff9806baeb8f7b50f0573591da6407a351e6e5776c2d47e9237c7d';
  contract_digest constant text := 'e8ea450779d6cd35e1ebd49887ced81780cb99f995c5ff4f52d1b30c764065cd';
  definition_digest constant text := '3bba24fdb54d1006cf71ed18dfd29868e9b82a1fee8382f1a76df43c7d0c3fc0';
  qualification constant uuid := 'b26bf9fc-eff1-43ee-929d-7a7bc7a43038';
  qualification_train constant text := 'EXEC-DB-TRAIN-PR6084-20261218021300-R50210486861';
  qualification_suite constant uuid := '296e1bf0-a85a-49df-a707-f622ac9896b5';
  train public.lf_operation_execution%ROWTYPE;
  aid bigint;
  probe jsonb;
  prior jsonb;
  receipt jsonb;
BEGIN
  BEGIN
  SELECT e.* INTO STRICT train FROM public.lf_operation_execution e
   WHERE e.operation_code='ACTUALIZACION_DB_LF'
     AND substr(e.target_code,15)='_lf_component_activate_fact_producer_'||revision
     AND private.lf_component_train_authorized_v1(e.execution_id,'ACTIVATE','FACT_PRODUCER',revision) IS TRUE;
  EXCEPTION WHEN no_data_found OR too_many_rows THEN
    RAISE EXCEPTION 'P2C_ACTIVATION_AUTHORITY_REQUIRED' USING HINT='Use the exact ACTIVATE Train.';
  END;
  PERFORM pg_advisory_xact_lock(hashtextextended('lf_component:FACT_PRODUCER:'||component,0));
  IF NOT EXISTS (SELECT FROM private.lf_component_revisions_v1 r
      WHERE r.component_type='FACT_PRODUCER' AND r.component_code=component
      AND r.revision_sha256=revision AND r.contract_sha256=contract_digest
      AND r.contract=private.lf_fact_producer_contract_v1(component)
      AND r.contract->'consumers'='[{"consumer_ref":"MODULO.D06"}]'::jsonb
      AND r.implementation->>'entrypoint'='private.lf_ci_wait_age_seconds_v1(text,text,text)'
      AND r.implementation->>'definition_sha256'=definition_digest
      AND private.lf_fact_producer_implementation_valid_v1(r.implementation))
    OR private.lf_fact_producer_scope_v1(component) IS DISTINCT FROM 'MODULO.D06'
  THEN RAISE EXCEPTION 'P2C_ACTIVATION_SOURCE_DRIFT' USING HINT='Reconcile the registered revision and D06 contract.'; END IF;
  IF NOT EXISTS (
    SELECT FROM public.lf_qualification_receipts q
    JOIN public.lf_operation_execution e ON e.execution_id=q.source_execution_id
    WHERE q.qualification_id=qualification AND q.subject_type='FACT_PRODUCER'
      AND q.subject_code=component AND q.revision_sha256=revision
      AND q.classification_fingerprint=contract_digest AND q.qualification_authority='LF_COMPONENT_QUALIFICATION_V1'
      AND q.source_execution_id=qualification_train AND q.suite_run_ids=ARRAY[qualification_suite]
      AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND q.qualified_at IS NOT NULL
      AND e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='COMPLETED'
      AND e.manifest->>'producer'='lf-migration-merge-train' AND e.manifest->>'pr'='6084'
      AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
      AND substr(e.target_code,15)='_lf_component_qualify_fact_producer_'||revision
      AND e.target_path='supabase/migrations/'||e.target_code||'.sql')
    OR private.lf_component_proof_v1('FACT_PRODUCER',component,revision,contract_digest,ARRAY[qualification_suite]) IS NOT TRUE
  THEN RAISE EXCEPTION 'P2C_ACTIVATION_PROOF_MISMATCH' USING HINT='Verify the completed QUALIFY Train, receipt and suite.'; END IF;
  IF EXISTS (SELECT FROM private.lf_component_activations_v1 WHERE component_type='FACT_PRODUCER' AND component_code=component)
  THEN RAISE EXCEPTION 'P2C_ACTIVATION_ALREADY_PRESENT' USING HINT='Read back the existing activation before any succession.'; END IF;
  SELECT jsonb_agg(to_jsonb(a) ORDER BY activation_id) INTO prior FROM private.lf_component_activations_v1 a;
  aid:=private.lf_fact_producer_activate_v1(component,revision,qualification,train.execution_id);
  probe:=private.lf_d06_ci_wait_fact_v1('P2C-ABSENT-'||train.execution_id,'P2C-ABSENT-ANCHOR','1');
  IF private.lf_component_activation_current_v1(aid) IS NOT TRUE
    OR private.lf_component_pin_valid_v1(aid) IS NOT TRUE
    OR NOT EXISTS (SELECT FROM private.lf_component_activations_v1 a WHERE a.activation_id=aid
      AND a.component_type='FACT_PRODUCER' AND a.component_code=component AND a.consumer_scope='MODULO.D06'
      AND a.revision_sha256=revision AND a.qualification_id=qualification AND a.promotion_execution_id=train.execution_id)
    OR (SELECT jsonb_agg(to_jsonb(a) ORDER BY activation_id) FROM private.lf_component_activations_v1 a
        WHERE activation_id<>aid) IS DISTINCT FROM prior
    OR probe->>'resolver_ref' IS DISTINCT FROM 'FACT_PRODUCER/ci_wait_age_seconds/'||revision
    OR probe->'activation_id' IS DISTINCT FROM to_jsonb(aid)
    OR probe#>'{resolved,ci_wait_age_seconds}' IS DISTINCT FROM 'null'::jsonb
    OR probe->'effect_authority' IS DISTINCT FROM 'false'::jsonb
  THEN RAISE EXCEPTION 'P2C_ACTIVATION_READBACK_FAILED' USING HINT='Inspect the pin, scope and absent-anchor resolver.'; END IF;
  receipt:=jsonb_build_object('schema_version','LF_P2C_ACTIVATION_READBACK_V1','result','PASS',
    'component_type','FACT_PRODUCER','component_code',component,'revision_sha256',revision,
    'contract_sha256',contract_digest,'definition_sha256',definition_digest,'qualification_id',qualification,
    'qualification_train',qualification_train,'suite_run_id',qualification_suite,'activation_id',aid,
    'consumer_scope','MODULO.D06','activation_current',true,'probe',probe);
  UPDATE public.lf_operation_execution e SET manifest=e.manifest||jsonb_build_object('lf_component_activation_readback_v1',receipt)
    WHERE e.execution_id=train.execution_id AND e.status='IN_PROGRESS' AND NOT (e.manifest ? 'lf_component_activation_readback_v1');
  IF NOT FOUND THEN RAISE EXCEPTION 'P2C_ACTIVATION_RECEIPT_CONFLICT' USING HINT='Reconcile the current Train manifest.'; END IF;
END $activation$;
COMMIT;
