-- D03: prepare material using the already installed, read-only Harness fact
-- producer. No arbitrary producer invocation, caller facts, ledger write or
-- verification/authority claim. The existing ledger and normative consumer
-- remain responsible for their own contracts.
-- Validate the exact required-field declaration and provider-owned types.
-- An unsupported declaration remains unknown, not a failing input.
CREATE FUNCTION private.lf_harness_contract_input_shape_v1(
 p_required jsonb,p_types jsonb,p_material jsonb
) RETURNS boolean LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $shape$
DECLARE k text; typ text;
BEGIN
 IF jsonb_typeof(p_required) IS DISTINCT FROM 'array'
 OR jsonb_typeof(p_types) IS DISTINCT FROM 'object' THEN RETURN NULL; END IF;
 IF jsonb_array_length(p_required)=0 OR EXISTS(
   SELECT 1 FROM jsonb_array_elements(p_required) x(v)
   WHERE jsonb_typeof(x.v) IS DISTINCT FROM 'string' OR nullif(btrim(x.v#>>'{}'),'') IS NULL
 ) THEN RETURN NULL; END IF;
 IF (SELECT array_agg(x.v ORDER BY x.v) FROM jsonb_array_elements_text(p_required) x(v))
    IS DISTINCT FROM (SELECT array_agg(x.k ORDER BY x.k) FROM jsonb_object_keys(p_types) x(k))
 OR EXISTS(SELECT 1 FROM jsonb_each(p_types) x
    WHERE jsonb_typeof(x.value) IS DISTINCT FROM 'string'
     OR x.value#>>'{}' NOT IN ('object','array','string','number','boolean','sha256'))
 THEN RETURN NULL; END IF;
 IF jsonb_typeof(p_material) IS DISTINCT FROM 'object' THEN RETURN false; END IF;
 FOR k,typ IN SELECT key,value FROM jsonb_each_text(p_types) LOOP
  IF typ='sha256' THEN
   IF jsonb_typeof(p_material->k) IS DISTINCT FROM 'string'
    OR coalesce(p_material->>k,'') !~ '^[0-9a-f]{64}$' THEN RETURN false; END IF;
  ELSIF jsonb_typeof(p_material->k) IS DISTINCT FROM typ
   OR (typ='string' AND nullif(btrim(p_material->>k),'') IS NULL)
  THEN RETURN false; END IF;
 END LOOP;
 RETURN true;
END $shape$;
REVOKE ALL ON FUNCTION private.lf_harness_contract_input_shape_v1(jsonb,jsonb,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

-- Resolve the explicitly declared read-only context classification.
-- Other authority ceilings are unsupported, not automatically authorized.
CREATE FUNCTION private.lf_harness_no_effect_mode_contract_v1(
 p_allowed jsonb,p_blocked jsonb,p_stage_effect boolean,p_occurrence_effect text
) RETURNS boolean LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $mode$
BEGIN
 IF jsonb_typeof(p_allowed) IS DISTINCT FROM 'object'
 OR p_allowed->>'authority_ceiling' IS DISTINCT FROM 'CONTEXT_DECLARATION_ONLY'
 OR jsonb_typeof(p_allowed->'sandbox_only') IS DISTINCT FROM 'boolean'
 OR jsonb_typeof(p_allowed->'runtime_effect_enabled') IS DISTINCT FROM 'boolean'
 OR jsonb_typeof(p_allowed->'production_allowed') IS DISTINCT FROM 'boolean'
 OR jsonb_typeof(p_blocked) IS DISTINCT FROM 'array'
 OR p_stage_effect IS NULL OR nullif(btrim(p_occurrence_effect),'') IS NULL
 THEN RETURN NULL; END IF;
 RETURN p_allowed->'sandbox_only'='true'::jsonb
 AND p_allowed->'runtime_effect_enabled'='false'::jsonb
 AND p_allowed->'production_allowed'='false'::jsonb
 AND p_blocked ?& ARRAY['ALL_MUTATION','RUNTIME_ADMISSION','EFFECT_AUTHORIZATION','PRODUCTION']
 AND p_stage_effect IS FALSE AND p_occurrence_effect='NO_EFFECT';
END $mode$;
REVOKE ALL ON FUNCTION private.lf_harness_no_effect_mode_contract_v1(jsonb,jsonb,boolean,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- The OPERATION component type is archival, not executable by the
-- evaluator compatibility dispatcher. Reuse the canonical continuation
-- decision and the two actual versioned contract rows. A later version may
-- not silently replace an earlier contract or its pinned obligations.
CREATE OR REPLACE FUNCTION private.lf_harness_contract_version_transition_v1(
 p_prior jsonb,p_current jsonb,p_continuation jsonb
) RETURNS boolean LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $version$
DECLARE prior_version int; current_version int; prior_digest text; current_digest text; ev jsonb;
 prior_allowed jsonb:=p_prior->'allowed'; current_allowed jsonb:=p_current->'allowed'; pred jsonb;
BEGIN
 IF jsonb_typeof(p_prior) IS DISTINCT FROM 'object' OR jsonb_typeof(p_current) IS DISTINCT FROM 'object'
 OR jsonb_typeof(p_continuation) IS DISTINCT FROM 'object'
 OR jsonb_typeof(prior_allowed#>'{lifecycle,events}') IS DISTINCT FROM 'array'
 OR jsonb_typeof(current_allowed#>'{lifecycle,events}') IS DISTINCT FROM 'array'
 OR coalesce(prior_allowed#>>'{lifecycle,version}','') !~ '^[1-9][0-9]{0,8}$'
 OR coalesce(current_allowed#>>'{lifecycle,version}','') !~ '^[1-9][0-9]{0,8}$'
 THEN RETURN NULL;END IF;
 prior_version:=(prior_allowed#>>'{lifecycle,version}')::int;
 current_version:=(current_allowed#>>'{lifecycle,version}')::int;
 pred:=current_allowed#>'{lifecycle,predecessor}';
 prior_digest:=private.lf_sha256_jsonb_v1(jsonb_build_object(
  'operation_code',p_prior->'operation_code','contract_code',p_prior->'contract_code','contract_path',p_prior->'contract_path',
  'allowed',prior_allowed,'required_before_write',p_prior->'required_before_write','required_after_write',p_prior->'required_after_write','blocked',p_prior->'blocked'));
 current_digest:=private.lf_sha256_jsonb_v1(jsonb_build_object(
  'operation_code',p_current->'operation_code','contract_code',p_current->'contract_code','contract_path',p_current->'contract_path',
  'allowed',current_allowed,'required_before_write',p_current->'required_before_write','required_after_write',p_current->'required_after_write','blocked',p_current->'blocked'));
 IF p_prior->>'status' IS DISTINCT FROM 'SUPERSEDED' OR p_current->>'status' IS DISTINCT FROM 'ACTIVE'
 OR p_prior->>'operation_code' IS DISTINCT FROM p_current->>'operation_code'
 OR p_prior->>'contract_code' IS NOT DISTINCT FROM p_current->>'contract_code'
 OR p_prior->>'contract_sha' IS DISTINCT FROM prior_digest OR p_current->>'contract_sha' IS DISTINCT FROM current_digest
 OR current_version<>prior_version+1
 OR pred IS DISTINCT FROM jsonb_build_object('contract_code',p_prior->'contract_code','contract_sha256',prior_digest,'version',prior_version)
 OR prior_allowed-'lifecycle' IS DISTINCT FROM current_allowed-'lifecycle'
 OR prior_allowed#>>'{lifecycle,domain}' IS DISTINCT FROM current_allowed#>>'{lifecycle,domain}'
 OR p_prior->'blocked' IS DISTINCT FROM p_current->'blocked'
 OR p_prior->'required_before_write' IS DISTINCT FROM p_current->'required_before_write'
 OR p_prior->'required_after_write' IS DISTINCT FROM p_current->'required_after_write'
 THEN RETURN false;END IF;
 FOR ev IN SELECT value FROM jsonb_array_elements(prior_allowed#>'{lifecycle,events}') LOOP
  IF (SELECT count(*) FROM jsonb_array_elements(current_allowed#>'{lifecycle,events}') x
      WHERE x.value->>'step_id'=ev->>'step_id' AND x.value->>'harness_action'=ev->>'harness_action'
        AND x.value->>'event_code'=ev->>'event_code' AND x.value->>'event_contract_sha256'=ev->>'event_contract_sha256'
        AND x.value->>'step_contract_sha256'=ev->>'step_contract_sha256'
        AND x.value->>'producer_ref'=ev->>'producer_ref' AND x.value->>'producer_definition_sha256'=ev->>'producer_definition_sha256')<>1
  THEN RETURN false;END IF;
 END LOOP;
 IF p_continuation->>'operation_code' IS DISTINCT FROM p_current->>'operation_code'
 OR nullif(btrim(p_continuation->>'execution_id'),'') IS NULL THEN RETURN false;END IF;
 IF p_continuation->>'decision'='SUCCESSOR_REQUIRED' THEN RETURN false;END IF;
 IF p_continuation->>'decision' IS DISTINCT FROM 'SAME_EXECUTION' THEN RETURN NULL;END IF;
 RETURN true;
END $version$;
REVOKE ALL ON FUNCTION private.lf_harness_contract_version_transition_v1(jsonb,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.lf_harness_prepare_fact_material_candidate_v1(
 p_execution_id text,p_step_id text,p_event text,p_prepared_sha text,p_output_code text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $prep$
DECLARE ctx jsonb; b jsonb; pr private.lf_execution_transition_receipts_v1%ROWTYPE;
 o jsonb; d jsonb; rb jsonb; m jsonb; vals jsonb:='{}'::jsonb; kv record; n int;
 reason0 text; p_oid regprocedure; required0 jsonb; shape0 boolean; shape_oid regprocedure; contract0 jsonb; mode0 boolean; mode_oid regprocedure; stage_effect0 boolean;
 source0 private.lf_execution_transition_receipts_v1%ROWTYPE; source_count0 int; source_action0 text;source_sha0 text;
 boundary0 jsonb; proof0 jsonb; ledger_parts0 text[]; ledger0 jsonb; out_decl0 jsonb;
 resolver_oid0 regprocedure; value0 boolean; source_refs0 jsonb:='{}'::jsonb;
 prior_contract0 jsonb;continuity0 jsonb;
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
 p_oid:=to_regprocedure('public.lf_execution_facts_v1(text,text)');
 IF b->>'state' IS DISTINCT FROM 'DECLARATION_VERIFIED'
  OR p_oid IS NULL
  OR to_regprocedure(CASE WHEN b->>'producer_ref' IN ('lf_execution_facts_v1(text,text)','public.lf_execution_facts_v1(text,text)')
         THEN 'public.lf_execution_facts_v1(text,text)' END) IS DISTINCT FROM p_oid
  OR b->>'producer_definition_sha256' IS DISTINCT FROM encode(sha256(convert_to(pg_get_functiondef(p_oid),'UTF8')),'hex')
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
    ELSIF d->>'resolver_id' IS DISTINCT FROM 'LF_SUPABASE_READBACK_V1'
     OR (SELECT count(*) FROM private.lf_evidence_resolver_registry_v1 x WHERE x.active
       AND x.trust_level='TRUSTED_PROVIDER_BOUND' AND x.provider='SUPABASE'
       AND x.verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST')<>1
     OR NOT EXISTS(SELECT 1 FROM private.lf_evidence_resolver_registry_v1 x WHERE x.active
       AND x.resolver_id=d->>'resolver_id' AND x.trust_level='TRUSTED_PROVIDER_BOUND'
       AND x.provider='SUPABASE' AND x.verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST')
    THEN reason0:='FACT_MATERIAL_RESOLVER_UNAVAILABLE';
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
REVOKE ALL ON FUNCTION private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- D03 group 2. Inspect the completed provider response, never PREPARED inputs.
-- This is shape only. Authority and quality remain separate decisions.
CREATE FUNCTION private.lf_harness_required_output_v1(
 p_declaration jsonb,p_output jsonb
) RETURNS boolean LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $output$
BEGIN
 IF p_declaration IS DISTINCT FROM '{"normative_fact_material":"object","effect_authority":false}'::jsonb
    OR p_output IS NULL OR p_output='null'::jsonb THEN RETURN NULL; END IF;
 RETURN jsonb_typeof(p_output)='object'
    AND jsonb_typeof(p_output->'normative_fact_material') IS NOT DISTINCT FROM 'object'
    AND p_output->'effect_authority' IS NOT DISTINCT FROM 'false'::jsonb;
END $output$;
REVOKE ALL ON FUNCTION private.lf_harness_required_output_v1(jsonb,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;

-- Post-transition readback. Only the existing receipt and its bound provider
-- supply evidence. Same-version preservation is not a cross-version waiver.
CREATE FUNCTION private.lf_harness_contract_boundary_readback_v1(
 p_execution text,p_step text,p_event text,p_receipt text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $boundary$
DECLARE
 t private.lf_execution_transition_receipts_v1%ROWTYPE;
 ctx jsonb; b jsonb; o jsonb; nd jsonb; proof jsonb; verified jsonb;
 same_version boolean; vocabulary boolean; separate boolean;
BEGIN
 SELECT * INTO t FROM private.lf_execution_transition_receipts_v1
 WHERE execution_id=p_execution AND step_id=p_step AND event=p_event AND receipt_sha256=p_receipt;
 IF NOT FOUND OR t.receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(t.decision_material)
 OR t.decision_material->'occurrence' IS DISTINCT FROM t.occurrence
 OR t.decision_material->'effect_authority' IS DISTINCT FROM 'false'::jsonb THEN RETURN NULL; END IF;
 nd:=t.decision_material->'normative_direct';
 IF jsonb_typeof(nd->'producer_binding_receipts') IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
 IF jsonb_array_length(nd->'producer_binding_receipts')<>1 THEN RETURN NULL; END IF;
 proof:=nd#>'{producer_binding_receipts,0}';
 IF proof->>'state' IS DISTINCT FROM 'PRODUCER_MATERIAL_BOUND' THEN RETURN NULL; END IF;
 verified:=private.lf_harness_fact_receipt_binding_v1(p_execution,p_step,p_event,
   proof->>'prepared_receipt_sha256',proof->>'ledger_ref');
 IF verified IS DISTINCT FROM proof THEN RETURN NULL; END IF;
 ctx:=public.lf_execution_stage_context_v1(p_execution,p_step,p_event);
 IF t.stage_context_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(ctx) THEN RETURN NULL; END IF;
 b:=ctx#>'{harness,producer_binding}'; o:=t.occurrence;
 IF b->>'state' IS DISTINCT FROM 'DECLARATION_VERIFIED' THEN RETURN NULL; END IF;
 SELECT count(*)=1 INTO same_version FROM public.v_lf_event_contract_provenance_effective_v4 v
 WHERE v.provenance_valid AND v.event_type=b->>'event_code'
 AND v.contract_version::text=o->>'event_contract_version'
 AND v.contract_sha256=o->>'event_contract_sha256'
 AND v.contract_sha256=b->>'event_contract_sha256'
 AND o->'event_contract_version'=ctx#>'{event,contract_version}'
 AND o->>'event_contract_ref'=ctx#>>'{event,contract_ref}'
 AND o->>'step_contract_sha256'=b->>'step_contract_sha256'
 AND o->>'operation_revision_sha256'=b->>'operation_revision_sha256';
 IF same_version IS NOT TRUE THEN RETURN NULL; END IF;
 vocabulary:=o->>'harness_action'=p_event AND o->>'step_id'=p_step
  AND o->>'execution_id'=p_execution AND nd->>'status'=t.normative_status
  AND t.normative_status IN ('CALCULATED_COMPLIANT','VIOLATION')
  AND nd->'caller_facts_used'='false'::jsonb
  AND EXISTS(SELECT 1 FROM private.lf_harness_event_map_v1 m
    WHERE m.harness_event=p_event AND m.event_code=b->>'event_code');
 -- Record evidence of a distinct calculation, never a semantic PASS from
 -- transport. A schema requirement must still be resolved at its own stage.
 separate:=vocabulary AND t.normative_calculation_digest=nd->>'calculation_digest'
  AND t.normative_calculation_digest ~ '^[0-9a-f]{64}$'
  AND nd->>'package_digest' ~ '^[0-9a-f]{64}$'
  AND nd->>'calculation_digest'<>proof->>'subject_sha256';
 RETURN jsonb_build_object('event_version_preserved',same_version,
  'event_and_consumer_bound',vocabulary,'separate_calculation_observed',separate,
  'normative_status',t.normative_status,'effect_authority',false);
END $boundary$;
REVOKE ALL ON FUNCTION private.lf_harness_contract_boundary_readback_v1(text,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
