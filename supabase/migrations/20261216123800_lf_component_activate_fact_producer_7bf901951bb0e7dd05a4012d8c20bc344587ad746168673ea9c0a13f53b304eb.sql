-- Governed base FACT_PRODUCER ACTIVATE, following EVALUATOR #5536.
-- QUALIFY receipt read from Supabase after #6006; no synthetic receipts.
-- No successor activation and no D03 cutover (#6003).
BEGIN;
DO $activation$
DECLARE
  component constant text := 'public.lf_execution_facts_v1(text,text)';
  revision constant text := '7bf901951bb0e7dd05a4012d8c20bc344587ad746168673ea9c0a13f53b304eb';
  contract_digest constant text := '1af5357de81db764570f7eb9df39133c5cf1fc42f848266efccb2bfa52ad59f4';
  definition_digest constant text := '84bb02cb2ece8da259bd7018474b74010bde1006b3b42e24c11dd2bf7503d52b';
  qualification constant uuid := 'f05137ba-ed7f-4206-96a0-12a98955e471';
  qualification_train constant text := 'EXEC-DB-TRAIN-PR6006-20261216122100-R49796233425';
  qualification_suite constant uuid := 'e1024235-4de4-4f04-8af7-44701cc950fe';
  historical constant text := 'EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-004';
  unknown_execution constant text := 'EXEC-LF-FACT-PRODUCER-BASE-ABSENT-PROBE-V1';
  train public.lf_operation_execution%ROWTYPE;
  implementation0 jsonb;
  activation0 bigint;
  binding0 jsonb;
  before0 jsonb;
  unknown0 jsonb;
  d03_before text;
  activations_before jsonb;
  succession_before jsonb;
  history_before jsonb;
  readback jsonb;
BEGIN
  SELECT e.* INTO STRICT train FROM public.lf_operation_execution e
   WHERE e.operation_code='ACTUALIZACION_DB_LF'
     AND substr(e.target_code,15)='_lf_component_activate_fact_producer_'||revision
     AND private.lf_component_train_authorized_v1(e.execution_id,'ACTIVATE','FACT_PRODUCER',revision) IS TRUE;
  PERFORM pg_advisory_xact_lock(hashtextextended('lf_component:FACT_PRODUCER:'||component,0));
  SELECT r.implementation INTO STRICT implementation0
    FROM private.lf_component_revisions_v1 r
   WHERE r.component_type='FACT_PRODUCER' AND r.component_code=component
     AND r.revision_sha256=revision AND r.contract_sha256=contract_digest;
  IF implementation0->>'entrypoint' IS DISTINCT FROM component
     OR implementation0->>'definition_sha256' IS DISTINCT FROM definition_digest
     OR private.lf_fact_producer_implementation_valid_v1(implementation0) IS NOT TRUE
  THEN RAISE EXCEPTION 'FACT_PRODUCER_ACTIVATION_SOURCE_DRIFT'; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.lf_qualification_receipts q
    JOIN public.lf_operation_execution e ON e.execution_id=q.source_execution_id
    WHERE q.qualification_id=qualification AND q.subject_type='FACT_PRODUCER'
      AND q.subject_code=component AND q.revision_sha256=revision
      AND q.classification_fingerprint=contract_digest AND q.qualification_authority='LF_COMPONENT_QUALIFICATION_V1'
      AND q.source_execution_id=qualification_train AND q.suite_run_ids=ARRAY[qualification_suite]
      AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND q.qualified_at IS NOT NULL
      AND e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='COMPLETED'
      AND e.manifest->>'producer'='lf-migration-merge-train' AND e.manifest->>'pr'='6006'
      AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
      AND substr(e.target_code,15)='_lf_component_qualify_fact_producer_'||revision
      AND e.target_path='supabase/migrations/'||e.target_code||'.sql')
     OR private.lf_component_proof_v1('FACT_PRODUCER',component,revision,contract_digest,ARRAY[qualification_suite]) IS NOT TRUE
  THEN RAISE EXCEPTION 'FACT_PRODUCER_ACTIVATION_QUALIFICATION_MISMATCH'; END IF;
  IF EXISTS (SELECT 1 FROM private.lf_component_activations_v1
    WHERE component_type='FACT_PRODUCER' AND component_code=component)
  THEN RAISE EXCEPTION 'FACT_PRODUCER_ACTIVATION_ALREADY_PRESENT'; END IF;

  d03_before:=pg_get_functiondef('private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)'::regprocedure);
  SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]'::jsonb) INTO activations_before
    FROM private.lf_component_activations_v1 a;
  SELECT coalesce(jsonb_agg(to_jsonb(s) ORDER BY predecessor_activation_id,successor_activation_id),'[]'::jsonb)
    INTO succession_before FROM private.lf_component_succession_v1 s;
  IF NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=historical AND status='SUPERSEDED')
     OR EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=unknown_execution)
  THEN RAISE EXCEPTION 'FACT_PRODUCER_ACTIVATION_PROBE_PREIMAGE'; END IF;
  SELECT jsonb_build_object('execution',(SELECT to_jsonb(e) FROM public.lf_operation_execution e WHERE execution_id=historical),
    'pins',(SELECT jsonb_agg(to_jsonb(p) ORDER BY seq) FROM private.lf_execution_pins_v1 p WHERE execution_id=historical),
    'receipts',(SELECT jsonb_agg(to_jsonb(t) ORDER BY receipt_sha256) FROM private.lf_execution_transition_receipts_v1 t WHERE execution_id=historical))
    INTO history_before;
  binding0:=jsonb_build_object('state','DECLARATION_VERIFIED','producer_ref',component,'producer_definition_sha256',definition_digest);
  before0:=public.lf_execution_facts_v1(historical,'E1');
  unknown0:=public.lf_execution_facts_v1(unknown_execution,'E1');
  IF before0->>'outcome' IS DISTINCT FROM 'RESOLVED' OR unknown0->>'outcome' IS DISTINCT FROM 'EXECUTION_NOT_FOUND'
     OR private.lf_fact_producer_resolve_declared_v1(binding0,jsonb_build_object('execution_id',historical,'stage','E1')) IS NOT NULL
  THEN RAISE EXCEPTION 'FACT_PRODUCER_ACTIVATION_PROBE_BASELINE'; END IF;

  activation0:=private.lf_fact_producer_activate_v1(component,revision,qualification,train.execution_id);
  IF private.lf_component_activation_current_v1(activation0) IS NOT TRUE
     OR NOT EXISTS(SELECT 1 FROM private.lf_component_activations_v1 a
         WHERE a.activation_id=activation0 AND a.component_type='FACT_PRODUCER'
          AND a.component_code=component AND a.revision_sha256=revision AND a.qualification_id=qualification
          AND a.consumer_scope='HARNESS_FACT_PRODUCTION' AND a.promotion_execution_id=train.execution_id)
     OR (SELECT count(*) FROM private.lf_component_activations_v1 a
         WHERE a.component_type='FACT_PRODUCER' AND a.component_code=component)<>1
     OR private.lf_fact_producer_resolve_declared_v1(binding0,jsonb_build_object('execution_id',historical,'stage','E1')) IS DISTINCT FROM before0
     OR private.lf_fact_producer_resolve_declared_v1(binding0,jsonb_build_object('execution_id',unknown_execution,'stage','E1')) IS DISTINCT FROM unknown0
     OR private.lf_fact_producer_resolve_declared_v1(binding0||jsonb_build_object('producer_definition_sha256',repeat('0',64)),
         jsonb_build_object('execution_id',historical,'stage','E1')) IS NOT NULL
     OR pg_get_functiondef('private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)'::regprocedure) IS DISTINCT FROM d03_before
     OR (SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY activation_id),'[]'::jsonb)
          FROM private.lf_component_activations_v1 a WHERE a.activation_id<>activation0) IS DISTINCT FROM activations_before
     OR (SELECT coalesce(jsonb_agg(to_jsonb(s) ORDER BY predecessor_activation_id,successor_activation_id),'[]'::jsonb)
          FROM private.lf_component_succession_v1 s) IS DISTINCT FROM succession_before
     OR (SELECT jsonb_build_object('execution',(SELECT to_jsonb(e) FROM public.lf_operation_execution e WHERE execution_id=historical),
         'pins',(SELECT jsonb_agg(to_jsonb(p) ORDER BY seq) FROM private.lf_execution_pins_v1 p WHERE execution_id=historical),
         'receipts',(SELECT jsonb_agg(to_jsonb(t) ORDER BY receipt_sha256) FROM private.lf_execution_transition_receipts_v1 t WHERE execution_id=historical))) IS DISTINCT FROM history_before
  THEN RAISE EXCEPTION 'FACT_PRODUCER_ACTIVATION_READBACK_MISMATCH'; END IF;
  readback:=jsonb_build_object('schema_version','LF_FACT_PRODUCER_BASE_ACTIVATION_READBACK_V1','result','PASS',
      'component_type','FACT_PRODUCER','component_code',component,'revision_sha256',revision,'contract_sha256',contract_digest,
      'definition_sha256',definition_digest,'qualification_id',qualification,'qualification_train',qualification_train,
      'suite_run_id',qualification_suite,'activation_id',activation0,'activation_current',true,
      'known_execution_id',historical,'known_facts_sha256',private.lf_component_digest_v1(before0),
      'known_parity',true,'unknown_execution_parity',true,'wrong_digest_denied',true,
      'd03_unchanged',true,'history_preserved',true,'successions_unchanged',true,'other_activations_preserved',true);
  UPDATE public.lf_operation_execution e SET manifest=e.manifest||jsonb_build_object('lf_component_activation_readback_v1',readback)
    WHERE e.execution_id=train.execution_id AND e.status='IN_PROGRESS'
      AND NOT (e.manifest ? 'lf_component_activation_readback_v1');
  IF NOT FOUND THEN RAISE EXCEPTION 'FACT_PRODUCER_ACTIVATION_RECEIPT_CONFLICT'; END IF;
  RAISE NOTICE 'LF_FACT_PRODUCER_BASE_ACTIVATION_READBACK_V1=%',readback;
END $activation$;
COMMIT;
