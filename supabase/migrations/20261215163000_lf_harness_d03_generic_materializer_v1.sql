-- ACTUALIZACION_DB_LF / MIGRATION_VIA_MERGE_TRAIN.
-- LF_NORMATIVE_REPLAY_DDL_PREDECESSOR: lf_harness_normative_producer_materialization_v1
-- Replace existing D03 materializer in place; no new grant or effect.
-- Single atomic statement, qualified identically in isolated PG17.
DO $d03_release$
DECLARE f pg_proc%ROWTYPE; current0 pg_proc%ROWTYPE; definition0 text;
BEGIN
 SELECT * INTO f FROM pg_proc WHERE oid=to_regprocedure('private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)');
 IF NOT FOUND OR f.prokind<>'f' OR f.prorettype<>'jsonb'::regtype
 OR f.provolatile<>'s' OR f.prosecdef OR f.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']
 OR pg_get_function_identity_arguments(f.oid) IS DISTINCT FROM
 'p_execution_id text, p_step_id text, p_event text, p_prepared_sha text, p_output_code text'
 THEN RAISE EXCEPTION 'D03_GENERIC_SIGNATURE_PRECHECK_FAILED'; END IF;
 IF has_function_privilege('service_role',f.oid,'EXECUTE')
 OR has_function_privilege('anon',f.oid,'EXECUTE')
 OR has_function_privilege('authenticated',f.oid,'EXECUTE')
 OR EXISTS(SELECT 1 FROM aclexplode(coalesce(f.proacl,acldefault('f',f.proowner))) a
           WHERE a.grantee=0 AND a.privilege_type='EXECUTE')
 THEN RAISE EXCEPTION 'D03_GENERIC_EXISTING_ACL_UNSAFE'; END IF;
 IF to_regprocedure('public.lf_execution_stage_context_v1(text,text,text)') IS NULL
 OR to_regprocedure('private.lf_sha256_jsonb_v1(jsonb)') IS NULL
 OR to_regprocedure('private.lf_harness_fact_receipt_binding_v1(text,text,text,text,text)') IS NULL
 OR to_regclass('private.lf_evidence_ledger_v1') IS NULL
 OR to_regclass('private.lf_evidence_resolver_registry_v1') IS NULL
 THEN RAISE EXCEPTION 'D03_GENERIC_DEPENDENCY_MISSING'; END IF;
 IF EXISTS(SELECT 1 FROM private.lf_execution_transition_receipts_v1 r
  JOIN public.lf_operation_execution e USING(execution_id)
  WHERE e.status='IN_PROGRESS' AND r.decision_material#>>'{occurrence_binding,phase}'='PREPARED')
 THEN RAISE EXCEPTION 'D03_GENERIC_ACTIVE_OCCURRENCE_RECONCILIATION_REQUIRED'; END IF;
 definition0:=pg_get_functiondef(f.oid);
 IF position('FACT_MATERIAL_SOURCE_RECEIPT_NOT_UNIQUE' IN definition0)>0
 THEN RAISE EXCEPTION 'D03_GENERIC_ALREADY_INSTALLED_OR_DRIFT'; END IF;
 IF position('FACT_MATERIAL_PRODUCER_NOT_BOUND' IN definition0)=0
 OR position('public.lf_execution_facts_v1' IN definition0)=0
 OR position('FACT_MATERIAL_OCCURRENCE_DRIFT' IN definition0)=0
 THEN RAISE EXCEPTION 'D03_GENERIC_PREDECESSOR_UNRECOGNIZED'; END IF;
 EXECUTE $d03_definition$
CREATE OR REPLACE FUNCTION private.lf_harness_prepare_fact_material_candidate_v1(
 p_execution_id text,p_step_id text,p_event text,p_prepared_sha text,p_output_code text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $prep$
DECLARE ctx jsonb; b jsonb; pr private.lf_execution_transition_receipts_v1%ROWTYPE;
 o jsonb; d jsonb; rb jsonb; m jsonb; vals jsonb:='{}'::jsonb; kv record; n int;
 reason0 text; p_oid regprocedure; required0 jsonb; shape0 boolean; shape_oid regprocedure; contract0 jsonb; mode0 boolean; mode_oid regprocedure; stage_effect0 boolean;
 source0 private.lf_execution_transition_receipts_v1%ROWTYPE; source_count0 int; source_action0 text;source_sha0 text;
 boundary0 jsonb; proof0 jsonb; ledger_parts0 text[]; ledger0 jsonb; out_decl0 jsonb;
 resolver_oid0 regprocedure; value0 boolean; source_refs0 jsonb:='{}'::jsonb;
 prior_contract0 jsonb;continuity0 jsonb;
 material_source0 jsonb; source_row0 private.lf_evidence_ledger_v1%ROWTYPE; source_id0 uuid; registry0 record;
BEGIN
 -- Provider input contract: SQL text arguments identify a sealed PREPARED
 -- receipt and declared output, not caller-supplied fact values. The three
 -- logical step inputs are recovered below from the receipt and admission pins.
 IF EXISTS (SELECT 1 FROM unnest(ARRAY[p_execution_id,p_step_id,p_event,p_output_code]) x(v)
             WHERE nullif(btrim(x.v),'') IS NULL)
 OR coalesce(p_prepared_sha,'') !~ '^[0-9a-f]{64}$'
 THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','FACT_MATERIAL_INPUT_SHAPE_INVALID',
   'material',NULL,'persisted',false,'provider_readback_verified',false,
   'fact_authority_verified',false,'effect_authority',false); END IF;
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 b:=ctx#>'{harness,producer_binding}';
 -- Stage context resolves the declared producer's exact catalog identity and
 -- definition hash. Never execute an arbitrary producer name from a contract.
 IF b->>'state' IS DISTINCT FROM 'DECLARATION_VERIFIED'
   OR coalesce(b->>'producer_definition_sha256','') !~ '^[0-9a-f]{64}$'
 THEN reason0:='FACT_MATERIAL_PRODUCER_NOT_BOUND';
 ELSE
  SELECT count(*) INTO n FROM private.lf_execution_transition_receipts_v1 x
   WHERE x.execution_id=p_execution_id AND x.step_id=p_step_id AND x.event=p_event
    AND x.receipt_sha256=p_prepared_sha AND x.decision_material#>>'{occurrence_binding,phase}'='PREPARED';
  IF n<>1 THEN reason0:='FACT_MATERIAL_OCCURRENCE_UNRESOLVED';
  ELSE
   SELECT * INTO STRICT pr FROM private.lf_execution_transition_receipts_v1 x
    WHERE x.execution_id=p_execution_id AND x.step_id=p_step_id AND x.event=p_event
     AND x.receipt_sha256=p_prepared_sha AND x.decision_material#>>'{occurrence_binding,phase}'='PREPARED';
   o:=pr.occurrence;
   -- The producer of LF_HARNESS_OCCURRENCE_BINDING_V1 is the existing
   -- transition decision function. Preserve its native JSON types; ->>
   -- alone would silently coerce number/boolean/object into text.
   IF jsonb_typeof(o) IS DISTINCT FROM 'object'
    OR o->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_OCCURRENCE_BINDING_V1'
    OR EXISTS(SELECT 1 FROM unnest(ARRAY['schema_version','execution_id','event_id',
       'authority_receipt_ref','request_sha256','effect_scope','operation_revision_sha256',
       'event_contract_ref','event_contract_sha256','step_id','step_contract_sha256',
       'harness_action','domain']) x(k)
      WHERE jsonb_typeof(o->x.k) IS DISTINCT FROM 'string' OR nullif(btrim(o->>x.k),'') IS NULL)
    OR jsonb_typeof(o->'event_contract_version') IS DISTINCT FROM 'number'
    OR coalesce(o->>'event_contract_version','') !~ '^[1-9][0-9]*$'
    OR coalesce(o->>'request_sha256','') !~ '^[0-9a-f]{64}$'
    OR coalesce(o->>'authority_receipt_ref','') !~ '^github-oidc://[^/]+/[^/]+/actions/runs/[0-9]+$'
    OR EXISTS(SELECT 1 FROM unnest(ARRAY['operation_revision_sha256','step_contract_sha256','event_contract_sha256']) x(k)
       WHERE coalesce(o->>x.k,'') !~ '^[0-9a-f]{64}$')
   THEN reason0:='FACT_MATERIAL_OCCURRENCE_SHAPE_INVALID';
   ELSIF pr.receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(pr.decision_material)
    OR pr.decision_material->'occurrence' IS DISTINCT FROM o
    OR pr.stage_context_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(ctx)
    OR o->>'operation_revision_sha256' IS DISTINCT FROM b->>'operation_revision_sha256'
    OR o->>'step_contract_sha256' IS DISTINCT FROM b->>'step_contract_sha256'
    OR o->>'event_contract_sha256' IS DISTINCT FROM b->>'event_contract_sha256'
    OR o->>'execution_id' IS DISTINCT FROM p_execution_id
    OR o->>'step_id' IS DISTINCT FROM p_step_id OR o->>'harness_action' IS DISTINCT FROM p_event
   THEN reason0:='FACT_MATERIAL_OCCURRENCE_DRIFT';
   ELSIF jsonb_typeof(b->'normative_outputs') IS DISTINCT FROM 'array' THEN reason0:='FACT_MATERIAL_OUTPUT_UNDECLARED';
   ELSE
    SELECT count(*),jsonb_agg(x.value)->0 INTO n,d FROM jsonb_array_elements(b->'normative_outputs') x
     WHERE x.value->>'output_code'=p_output_code;
    IF n<>1 THEN reason0:='FACT_MATERIAL_OUTPUT_NOT_UNIQUE';
    ELSIF jsonb_typeof(d->'fact_resolver_refs') IS DISTINCT FROM 'object' THEN reason0:='FACT_MATERIAL_MAPPING_INVALID';
    ELSIF (SELECT count(*) FROM jsonb_object_keys(d->'fact_resolver_refs')) NOT BETWEEN 1 AND 64 THEN reason0:='FACT_MATERIAL_MAPPING_INVALID';
    -- A resolver is selected by the declared output, never a caller hint.
    ELSIF (SELECT count(*) FROM private.lf_evidence_resolver_registry_v1 x WHERE x.active
       AND x.trust_level='TRUSTED_PROVIDER_BOUND' AND x.resolver_id=d->>'resolver_id')<>1
    THEN reason0:='FACT_MATERIAL_RESOLVER_UNAVAILABLE';
    ELSIF NOT EXISTS(
      SELECT 1 FROM private.lf_evidence_resolver_registry_v1 x
      WHERE x.resolver_id=d->>'resolver_id' AND x.active AND x.trust_level='TRUSTED_PROVIDER_BOUND'
       AND nullif(btrim(x.provider),'') IS NOT NULL AND nullif(btrim(x.verification_method),'') IS NOT NULL
       AND (SELECT count(*) FROM private.lf_evidence_resolver_registry_v1 y
          WHERE y.active AND y.trust_level='TRUSTED_PROVIDER_BOUND'
            AND y.provider=x.provider AND y.verification_method=x.verification_method)=1)
    THEN reason0:='FACT_MATERIAL_RESOLVER_AMBIGUOUS';
    ELSIF d ? 'material_source' THEN
     -- Generic path: consume a distinct, already VERIFIED producer readback.
     -- This function does not contact providers, dispatch, or persist receipts.
     -- A registered resolver is necessary, but not sufficient.
     material_source0:=d->'material_source';
     IF jsonb_typeof(material_source0) IS DISTINCT FROM 'object'
       OR material_source0->>'mode' IS DISTINCT FROM 'VERIFIED_LEDGER_READBACK'
       OR EXISTS(SELECT 1 FROM unnest(ARRAY['gate_code','receipt_kind','subject_type']) x(k)
         WHERE jsonb_typeof(material_source0->x.k) IS DISTINCT FROM 'string'
           OR nullif(btrim(material_source0->>x.k),'') IS NULL)
       OR material_source0->>'receipt_kind'='NORMATIVE_FACT_MATERIAL'
     THEN reason0:='FACT_MATERIAL_SOURCE_DECLARATION_INVALID';
     ELSE
       SELECT count(*), min(l.receipt_id::text)::uuid INTO n,source_id0
       FROM private.lf_evidence_ledger_v1 l
       JOIN private.lf_evidence_resolver_registry_v1 x ON x.resolver_id=l.resolver_id
         AND x.provider=l.provider AND x.verification_method=l.verification_method
         AND x.active AND x.trust_level='TRUSTED_PROVIDER_BOUND'
       WHERE l.execution_id=p_execution_id AND l.resolver_id=d->>'resolver_id'
         AND l.gate_code=material_source0->>'gate_code'
         AND l.receipt_kind=material_source0->>'receipt_kind'
         AND l.subject_type=material_source0->>'subject_type'
         AND l.subject_ref=o->>'event_id'
         AND l.receipt_payload#>>'{producer_readback,output_code}'=p_output_code
         AND l.verification_state='VERIFIED' AND l.verified_at IS NOT NULL
         AND l.created_by_execution_id<>l.execution_id
         AND l.authority_ref=o->>'authority_receipt_ref'
         AND l.verification_payload->'provider_readback_verified'='true'::jsonb
         AND l.verification_payload->'digest_recomputed'='true'::jsonb
         AND l.receipt_payload->>'resolver_id'=l.resolver_id
         AND l.receipt_payload->>'composition_sha256' ~ '^[0-9a-f]{64}$'
         AND l.receipt_sha256 ~ '^[0-9a-f]{64}$';
       IF n<>1 THEN reason0:='FACT_MATERIAL_SOURCE_RECEIPT_NOT_UNIQUE';
       ELSE
        SELECT * INTO STRICT source_row0 FROM private.lf_evidence_ledger_v1 WHERE receipt_id=source_id0;
        rb:=source_row0.receipt_payload->'producer_readback';
        -- Recompute the canonical Ledger envelope and composition, not
        -- merely the hash shape. The append-only writer remains authoritative.
        IF source_row0.receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(
          jsonb_build_object('schema_version','LF_EVIDENCE_LEDGER_RECEIPT_V1',
            'execution_id',source_row0.execution_id,'capability_code',source_row0.capability_code,
            'gate_code',source_row0.gate_code,'receipt_kind',source_row0.receipt_kind,
            'subject_type',source_row0.subject_type,'subject_ref',source_row0.subject_ref,
            'subject_sha256',source_row0.subject_sha256,'source_head_sha',source_row0.source_head_sha,
            'authority_ref',source_row0.authority_ref,'resolver_id',source_row0.resolver_id,
            'provider',source_row0.provider,'provider_ref',source_row0.provider_ref,
            'verification_method',source_row0.verification_method,'verification_state',source_row0.verification_state,
            'verification_payload',source_row0.verification_payload,'receipt_payload',source_row0.receipt_payload,
            'created_by_execution_id',source_row0.created_by_execution_id))
          OR source_row0.receipt_payload->>'composition_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(
          jsonb_build_object('schema_version','LF_EVIDENCE_COMPOSITION_V1',
            'orchestrator_execution_id',source_row0.receipt_payload->>'orchestrator_execution_id',
            'plan_digest',source_row0.receipt_payload->>'plan_digest',
            'ledger_execution_id',source_row0.created_by_execution_id,
            'producer_execution_id',source_row0.execution_id,'producer_capability_code',source_row0.capability_code,
            'gate_code',source_row0.gate_code,'receipt_kind',source_row0.receipt_kind,
            'subject_type',source_row0.subject_type,'subject_ref',source_row0.subject_ref,
            'subject_sha256',source_row0.subject_sha256,'source_head_sha',source_row0.source_head_sha,
            'authority_ref',source_row0.authority_ref,'resolver_id',source_row0.resolver_id,
            'provider',source_row0.provider,'provider_ref',source_row0.provider_ref,
            'verification_method',source_row0.verification_method))
        THEN reason0:='FACT_MATERIAL_LEDGER_DIGEST_MISMATCH';
        ELSIF jsonb_typeof(rb) IS DISTINCT FROM 'object'
          OR rb->>'schema_version' IS DISTINCT FROM 'LF_DECLARED_PRODUCER_READBACK_V1'
          OR rb->'occurrence' IS DISTINCT FROM o
          OR rb->>'producer_revision' IS DISTINCT FROM b->>'operation_revision_sha256'
          OR rb->>'producer_digest' IS DISTINCT FROM b->>'producer_definition_sha256'
          OR rb->>'resolver_id' IS DISTINCT FROM d->>'resolver_id'
          OR rb->>'source_head_sha' IS DISTINCT FROM source_row0.source_head_sha
          OR rb->'fixture_only' IS DISTINCT FROM 'false'::jsonb
          OR rb->'effect_authority' IS DISTINCT FROM 'false'::jsonb
          OR source_row0.subject_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(rb)
          OR jsonb_typeof(rb->'facts') IS DISTINCT FROM 'object'
        THEN reason0:='FACT_MATERIAL_SOURCE_READBACK_MISMATCH';
        ELSIF (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(rb->'facts') k)
           IS DISTINCT FROM (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(d->'fact_resolver_refs') k)
        THEN reason0:='FACT_MATERIAL_SOURCE_COVERAGE_MISMATCH';
        ELSE
         FOR kv IN SELECT key,value FROM jsonb_each(d->'fact_resolver_refs') LOOP
          IF jsonb_typeof(kv.value) IS DISTINCT FROM 'string' OR nullif(btrim(kv.value#>>'{}'),'') IS NULL
            OR rb#>>ARRAY['facts',kv.key,'resolver_ref'] IS DISTINCT FROM kv.value#>>'{}'
            OR jsonb_typeof(rb#>ARRAY['facts',kv.key,'value']) IS DISTINCT FROM 'boolean'
            OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
          THEN reason0:='FACT_MATERIAL_SOURCE_FACT_UNVERIFIED';EXIT;END IF;
          vals:=vals||jsonb_build_object(kv.key,rb->'facts'->kv.key);
          source_refs0:=source_refs0||jsonb_build_object(kv.key,jsonb_build_object(
           'ledger_ref','supabase://private/lf_evidence_ledger_v1/'||source_row0.receipt_id||'#'||source_row0.receipt_sha256,
           'subject_sha256',source_row0.subject_sha256,'source_head_sha',source_row0.source_head_sha));
         END LOOP;
        END IF;
       END IF;
     END IF;
    -- Compatibility path: only the already installed and qualified PIP.
    -- Other producers must explicitly declare a competent source above.
    ELSIF b->>'producer_ref' NOT IN ('lf_execution_facts_v1(text,text)','public.lf_execution_facts_v1(text,text)')
      OR NOT EXISTS(SELECT 1 FROM private.lf_evidence_resolver_registry_v1 x WHERE x.active
       AND x.resolver_id=d->>'resolver_id' AND x.trust_level='TRUSTED_PROVIDER_BOUND'
       AND x.provider='SUPABASE' AND x.verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST')
    THEN reason0:='FACT_MATERIAL_SOURCE_DECLARATION_REQUIRED';
    ELSE
     -- The input is the sealed occurrence; resolve values only via the
     -- installed PIP. Null remains unknown, not false or positive.
     rb:=public.lf_execution_facts_v1(p_execution_id,ctx#>>'{stage,lifecycle_stage}');
     IF rb->>'schema_version' IS DISTINCT FROM 'LF_EXECUTION_FACTS_V1'
      OR rb->>'outcome' IS DISTINCT FROM 'RESOLVED'
      OR rb->>'execution_id' IS DISTINCT FROM p_execution_id
      OR rb->>'stage' IS DISTINCT FROM ctx#>>'{stage,lifecycle_stage}'
      OR jsonb_typeof(rb->'resolved') IS DISTINCT FROM 'object'
     THEN reason0:='FACT_MATERIAL_READBACK_UNAVAILABLE';
     ELSE
      FOR kv IN SELECT key,value FROM jsonb_each(d->'fact_resolver_refs') LOOP
       IF jsonb_typeof(kv.value) IS DISTINCT FROM 'string' OR nullif(btrim(kv.value#>>'{}'),'') IS NULL THEN
        reason0:='FACT_MATERIAL_MAPPING_INVALID';EXIT;
       ELSIF kv.key='contract_input_shape_valid' THEN
        -- Only the provider's three logical inputs are supported here.
        -- The live step declaration must match; no inference from field names.
        shape_oid:=to_regprocedure('private.lf_harness_contract_input_shape_v1(jsonb,jsonb,jsonb)');
        IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_contract_input_shape_v1#resolved/contract_input_shape_valid'
        OR shape_oid IS NULL
        OR d#>>'{fact_resolver_definition_sha256,contract_input_shape_valid}' IS DISTINCT FROM
           encode(sha256(convert_to(pg_get_functiondef(shape_oid),'UTF8')),'hex')
        THEN reason0:='FACT_MATERIAL_INPUT_RESOLVER_UNVERIFIED';EXIT; END IF;
        SELECT count(*),(jsonb_agg(to_jsonb(s)->'input_required')->0) INTO n,required0
         FROM public.lf_operation_step_contracts s WHERE s.operation_code=ctx->>'operation_code'
          AND s.step_id=p_step_id AND s.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO');
        IF n<>1 THEN reason0:='FACT_MATERIAL_INPUT_CONTRACT_UNRESOLVED';EXIT; END IF;
        shape0:=private.lf_harness_contract_input_shape_v1(required0,
         '{"sealed_occurrence":"object","operation_revision_pin":"sha256","step_contract_pin":"sha256"}'::jsonb,
         jsonb_build_object('sealed_occurrence',o,'operation_revision_pin',b->'operation_revision_sha256',
                            'step_contract_pin',b->'step_contract_sha256'));
        IF shape0 IS NULL THEN reason0:='FACT_MATERIAL_INPUT_CONTRACT_UNSUPPORTED';EXIT; END IF;
        IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
        THEN reason0:='FACT_MATERIAL_TYPE_UNSUPPORTED';EXIT; END IF;
        vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',shape0));
       ELSIF kv.key='operation_effect_mode_contract_valid' THEN
        mode_oid:=to_regprocedure('private.lf_harness_no_effect_mode_contract_v1(jsonb,jsonb,boolean,text)');
        IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_no_effect_mode_contract_v1#resolved/operation_effect_mode_contract_valid'
        OR mode_oid IS NULL
        OR d#>>'{fact_resolver_definition_sha256,operation_effect_mode_contract_valid}' IS DISTINCT FROM
           encode(sha256(convert_to(pg_get_functiondef(mode_oid),'UTF8')),'hex')
        THEN reason0:='FACT_MATERIAL_EFFECT_RESOLVER_UNVERIFIED';EXIT; END IF;
        SELECT count(*),(jsonb_agg(to_jsonb(c))->0) INTO n,contract0
         FROM public.lf_operation_contracts c
         WHERE c.operation_code=ctx->>'operation_code'
           AND c.contract_code=ctx#>>'{harness,lifecycle_contract_code}'
           AND c.contract_sha=b->>'operation_contract_sha256'
           AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO');
        IF n<>1 THEN reason0:='FACT_MATERIAL_EFFECT_CONTRACT_UNRESOLVED';EXIT; END IF;
        SELECT count(*),bool_or(s.effect_stage) INTO n,stage_effect0
         FROM private.lf_lifecycle_stages_v1 s WHERE s.stage=ctx#>>'{stage,lifecycle_stage}';
        IF n<>1 THEN reason0:='FACT_MATERIAL_EFFECT_STAGE_UNRESOLVED';EXIT; END IF;
        mode0:=private.lf_harness_no_effect_mode_contract_v1(
         contract0->'allowed',contract0->'blocked',stage_effect0,o->>'effect_scope');
        IF mode0 IS NULL THEN reason0:='FACT_MATERIAL_EFFECT_CONTRACT_UNSUPPORTED';EXIT; END IF;
        IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
        THEN reason0:='FACT_MATERIAL_TYPE_UNSUPPORTED';EXIT; END IF;
        vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',mode0));
       ELSIF kv.key='contract_version_compatibility_valid' THEN
        resolver_oid0:=to_regprocedure('private.lf_harness_contract_version_transition_v1(jsonb,jsonb,jsonb)');
        IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_contract_version_transition_v1#resolved/'||kv.key
         OR resolver_oid0 IS NULL OR d#>>ARRAY['fact_resolver_definition_sha256',kv.key] IS DISTINCT FROM
           encode(sha256(convert_to(pg_get_functiondef(resolver_oid0),'UTF8')),'hex')
        THEN reason0:='FACT_MATERIAL_VERSION_RESOLVER_UNVERIFIED';EXIT;END IF;
        SELECT count(*),jsonb_agg(to_jsonb(x))->0 INTO n,contract0 FROM public.lf_operation_contracts x
         WHERE x.operation_code=ctx->>'operation_code' AND x.contract_code=ctx#>>'{harness,lifecycle_contract_code}'
          AND x.contract_sha=b->>'operation_contract_sha256' AND x.status='ACTIVE';
        IF n<>1 THEN reason0:='FACT_MATERIAL_VERSION_CURRENT_UNRESOLVED';EXIT;END IF;
        SELECT count(*),jsonb_agg(to_jsonb(x))->0 INTO n,prior_contract0 FROM public.lf_operation_contracts x
         WHERE x.operation_code=ctx->>'operation_code' AND x.contract_code=contract0#>>'{allowed,lifecycle,predecessor,contract_code}'
          AND x.status='SUPERSEDED';
        IF n<>1 THEN reason0:='FACT_MATERIAL_VERSION_PREDECESSOR_UNRESOLVED';EXIT;END IF;
        continuity0:=public.lf_execution_continuation_decide_v1(p_execution_id);
        IF continuity0->>'execution_id' IS DISTINCT FROM p_execution_id THEN reason0:='FACT_MATERIAL_VERSION_CONTINUATION_UNVERIFIED';EXIT;END IF;
        value0:=private.lf_harness_contract_version_transition_v1(prior_contract0,contract0,continuity0);
        IF value0 IS NULL THEN reason0:='FACT_MATERIAL_VERSION_VALUE_UNDETERMINED';EXIT;END IF;
        IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
        THEN reason0:='FACT_MATERIAL_TYPE_UNSUPPORTED';EXIT;END IF;
        vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',value0));
        source_refs0:=source_refs0||jsonb_build_object(kv.key,jsonb_build_object(
          'predecessor_contract_sha256',prior_contract0->>'contract_sha','current_contract_sha256',contract0->>'contract_sha',
          'continuation_sha256',private.lf_sha256_jsonb_v1(continuity0)));
       ELSIF kv.key IN ('contract_required_output_valid','contract_canonical_vocabulary_and_binding_valid',
                            'contract_structured_output_quality_separated') THEN
        -- Resolve post-production facts from a distinct, earlier calculation.
        -- The declaration names the predecessor action, never an occurrence ID.
        source_action0:=d->>'source_action';
        IF source_action0 IS NULL OR source_action0=p_event OR NOT EXISTS(
          SELECT 1 FROM private.lf_harness_event_map_v1 x WHERE x.harness_event=source_action0)
        THEN reason0:='FACT_MATERIAL_PREDECESSOR_ACTION_UNDECLARED';EXIT;END IF;
        SELECT count(*),min(x.receipt_sha256) INTO source_count0,source_sha0
         FROM private.lf_execution_transition_receipts_v1 x
         WHERE x.execution_id=p_execution_id AND x.step_id=p_step_id AND x.event=source_action0
          AND x.seq<pr.seq AND x.decision_material#>>'{occurrence_binding,phase}'='REUSED'
          AND x.normative_status IN ('CALCULATED_COMPLIANT','VIOLATION')
          AND x.occurrence->>'operation_revision_sha256'=b->>'operation_revision_sha256'
          AND x.occurrence->>'step_contract_sha256'=b->>'step_contract_sha256';
        IF source_count0<>1 THEN reason0:='FACT_MATERIAL_PREDECESSOR_UNRESOLVED';EXIT;END IF;
        SELECT x.* INTO STRICT source0 FROM private.lf_execution_transition_receipts_v1 x
         WHERE x.execution_id=p_execution_id AND x.step_id=p_step_id AND x.event=source_action0 AND x.receipt_sha256=source_sha0;
        boundary0:=private.lf_harness_contract_boundary_readback_v1(p_execution_id,p_step_id,source_action0,source_sha0);
        IF boundary0 IS NULL THEN reason0:='FACT_MATERIAL_PREDECESSOR_READBACK_UNVERIFIED';EXIT;END IF;
        proof0:=source0.decision_material#>'{normative_direct,producer_binding_receipts,0}';
        IF kv.key='contract_required_output_valid' THEN
         resolver_oid0:=to_regprocedure('private.lf_harness_required_output_v1(jsonb,jsonb)');
         IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_required_output_v1#resolved/'||kv.key
           OR resolver_oid0 IS NULL OR d#>>ARRAY['fact_resolver_definition_sha256',kv.key] IS DISTINCT FROM
             encode(sha256(convert_to(pg_get_functiondef(resolver_oid0),'UTF8')),'hex')
         THEN reason0:='FACT_MATERIAL_POST_OUTPUT_RESOLVER_UNVERIFIED';EXIT;END IF;
         ledger_parts0:=regexp_match(proof0->>'ledger_ref','^supabase://private/lf_evidence_ledger_v1/([0-9a-f-]{36})#([0-9a-f]{64})$');
         IF ledger_parts0 IS NULL THEN reason0:='FACT_MATERIAL_PREDECESSOR_LEDGER_UNRESOLVED';EXIT;END IF;
         SELECT x.receipt_payload->'normative_fact_material' INTO ledger0 FROM private.lf_evidence_ledger_v1 x
          WHERE x.receipt_id=ledger_parts0[1]::uuid AND x.receipt_sha256=ledger_parts0[2]
           AND x.execution_id=p_execution_id AND x.subject_sha256=proof0->>'subject_sha256';
         IF NOT FOUND THEN reason0:='FACT_MATERIAL_PREDECESSOR_LEDGER_UNRESOLVED';EXIT;END IF;
         SELECT count(*),jsonb_agg(sc.output_payload)->0 INTO n,out_decl0 FROM public.lf_operation_step_contracts sc
          WHERE sc.operation_code=ctx->>'operation_code' AND sc.step_id=p_step_id
           AND sc.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO');
         IF n<>1 THEN reason0:='FACT_MATERIAL_POST_OUTPUT_CONTRACT_UNRESOLVED';EXIT;END IF;
         value0:=private.lf_harness_required_output_v1(out_decl0,
          jsonb_build_object('normative_fact_material',ledger0,'effect_authority',source0.decision_material->'effect_authority'));
        ELSE
         resolver_oid0:=to_regprocedure('private.lf_harness_contract_boundary_readback_v1(text,text,text,text)');
         IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_contract_boundary_readback_v1#resolved/'||kv.key
           OR resolver_oid0 IS NULL OR d#>>ARRAY['fact_resolver_definition_sha256',kv.key] IS DISTINCT FROM
             encode(sha256(convert_to(pg_get_functiondef(resolver_oid0),'UTF8')),'hex')
         THEN reason0:='FACT_MATERIAL_POST_BOUNDARY_RESOLVER_UNVERIFIED';EXIT;END IF;
         value0:=CASE kv.key WHEN 'contract_canonical_vocabulary_and_binding_valid'
           THEN (boundary0->>'event_and_consumer_bound')::boolean
           ELSE (boundary0->>'separate_calculation_observed')::boolean END;
        END IF;
        IF value0 IS NULL THEN reason0:='FACT_MATERIAL_POST_VALUE_UNDETERMINED';EXIT;END IF;
        IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
        THEN reason0:='FACT_MATERIAL_TYPE_UNSUPPORTED';EXIT;END IF;
        vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',value0));
        source_refs0:=source_refs0||jsonb_build_object(kv.key,jsonb_build_object(
           'transition_receipt_sha256',source_sha0,'ledger_ref',proof0->>'ledger_ref','source_action',source_action0));
       ELSIF rb->'resolved'->kv.key IS NULL OR rb->'resolved'->kv.key='null'::jsonb THEN
        reason0:='FACT_MATERIAL_VALUE_UNDETERMINED';EXIT;
       ELSIF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key
        AND h.tipo_dato='boolean' AND jsonb_typeof(rb->'resolved'->kv.key)='boolean') THEN
        -- This adapter supports boolean facts only. Other types need their
        -- competent producer contract; never guess coercion or semantics.
        reason0:='FACT_MATERIAL_TYPE_UNSUPPORTED';EXIT;
       ELSE vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',rb->'resolved'->kv.key));
       END IF;
      END LOOP;
     END IF;
    END IF;
   END IF;
  END IF;
 END IF;
 IF reason0 IS NOT NULL THEN
  RETURN jsonb_build_object('state','UNDETERMINED','reason',reason0,'material',NULL,
   'persisted',false,'provider_readback_verified',false,'fact_authority_verified',false,'effect_authority',false);
 END IF;
 m:=jsonb_build_object('occurrence',o,'resolver_id',d->>'resolver_id','output_code',p_output_code,
   'producer_revision',b->>'operation_revision_sha256','producer_digest',b->>'producer_definition_sha256','facts',vals);
 IF source_refs0<>'{}'::jsonb THEN m:=m||jsonb_build_object('source_receipts',source_refs0);END IF;
 RETURN jsonb_build_object('state','MATERIAL_PREPARED','material',m,'subject_sha256',private.lf_sha256_jsonb_v1(m),
   'producer_readback_sha256',private.lf_sha256_jsonb_v1(rb),'prepared_receipt_sha256',p_prepared_sha,
   'persisted',false,'provider_readback_verified',false,'fact_authority_verified',false,'effect_authority',false);
END $prep$;
$d03_definition$;
 SELECT * INTO STRICT current0 FROM pg_proc WHERE oid=f.oid;
 IF current0.proowner IS DISTINCT FROM f.proowner
 OR current0.proacl IS DISTINCT FROM f.proacl
 OR current0.provolatile IS DISTINCT FROM f.provolatile
 OR current0.prosecdef IS DISTINCT FROM f.prosecdef
 OR current0.proconfig IS DISTINCT FROM f.proconfig
 THEN RAISE EXCEPTION 'D03_GENERIC_AUTHORITY_DRIFT'; END IF;
 RAISE NOTICE 'LF_D03_GENERIC_RELEASE_EXACT_PASS effect_authority=false';
END $d03_release$;
