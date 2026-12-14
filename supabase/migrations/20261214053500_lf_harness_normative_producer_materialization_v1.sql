-- Incomplete integrated candidate: exact qualified no-effect producer readback material.
-- No normative promotion, fabricated fact, effect grant, admission or product-data write.
-- Release remains blocked until the genuine successor applicability and receipts are integrated.
BEGIN;
DO $preflight$
DECLARE f record;
BEGIN
 SELECT p.* INTO f FROM pg_proc p
 WHERE p.oid=to_regprocedure('public.lf_execution_stage_context_v1(text,text,text)');
 IF NOT FOUND THEN RAISE EXCEPTION 'SCHEMA_SIGNATURE_PRECHECK_DEPENDENCY_MISSING: public.lf_execution_stage_context_v1(text,text,text)'; END IF;
 IF pg_get_function_identity_arguments(f.oid) IS DISTINCT FROM 'p_execution_id text, p_step_id text, p_event text'
 OR f.provolatile IS DISTINCT FROM 's'::"char" OR NOT f.prosecdef
 OR f.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']
 THEN RAISE EXCEPTION 'SCHEMA_SIGNATURE_PRECHECK_FAILED'; END IF;
 IF to_regprocedure('public.lf_execution_facts_v1(text,text)') IS NULL
 OR to_regprocedure('private.lf_sha256_jsonb_v1(jsonb)') IS NULL
 OR to_regclass('private.lf_evidence_resolver_registry_v1') IS NULL
 OR to_regclass('plataforma.nucleo_regla_versiones') IS NULL
 OR to_regclass('private.lf_execution_transition_receipts_v1') IS NULL
 THEN RAISE EXCEPTION 'SCHEMA_SIGNATURE_PRECHECK_DEPENDENCY_MISSING'; END IF;
 IF EXISTS (SELECT 1 FROM private.lf_execution_transition_receipts_v1 r
   JOIN public.lf_operation_execution e USING(execution_id)
   WHERE e.status='IN_PROGRESS' AND r.decision_material#>>'{occurrence_binding,phase}'='PREPARED')
 THEN RAISE EXCEPTION 'PRODUCER_READBACK_ACTIVE_OCCURRENCE_RECONCILIATION_REQUIRED'; END IF;
END $preflight$;
CREATE OR REPLACE FUNCTION public.lf_execution_stage_context_v1(p_execution_id text,p_step_id text,p_event text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; contracts text[]; ev text; ctx jsonb; codes jsonb:='[]'::jsonb;
 pinned text; lc_state text; operation_pin text; contract_sha0 text; declarations jsonb;
 declaration jsonb; binding jsonb; producer_oid regprocedure; recorder_oid regprocedure;
 producer_ref0 text; recorder_ref0 text; reason0 text; provenance_count int;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR nullif(btrim(p_step_id),'') IS NULL THEN
  RETURN jsonb_build_object('schema_version','LF_OPERATION_STAGE_CONTEXT_V1','state','BLOCKED',
   'code',CASE WHEN NOT FOUND THEN 'EXECUTION_NOT_FOUND' ELSE 'STEP_ID_REQUIRED' END); END IF;
 IF p_event IS NOT NULL THEN
  SELECT event_code INTO ev FROM private.lf_harness_event_map_v1 WHERE harness_event=p_event;
  IF ev IS NULL THEN codes:=codes||'"LIFECYCLE_EVENT_UNMAPPED"'; END IF;
 END IF;
 SELECT coalesce(array_agg(c.contract_code ORDER BY c.contract_code),'{}') INTO contracts
 FROM public.lf_operation_contracts c
 WHERE c.operation_code=e.operation_code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
  AND jsonb_typeof(c.allowed->'lifecycle')='object' AND c.contract_sha ~ '^[0-9a-f]{64}$';
 lc_state := CASE cardinality(contracts) WHEN 0 THEN 'UNDECLARED' WHEN 1 THEN 'DECLARED' ELSE 'AMBIGUOUS' END;
 IF lc_state<>'DECLARED' THEN codes:=codes||to_jsonb('OPERATION_LIFECYCLE_CONTRACT_'||lc_state); END IF;
 ctx := private.lf_operation_stage_contract_readback_v1(jsonb_strip_nulls(jsonb_build_object(
  'schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT','operation_code',e.operation_code,
  'execution_id',p_execution_id,'step_id',p_step_id,
  'operation_contract_code',CASE WHEN lc_state='DECLARED' THEN contracts[1] END,'event_code',ev)));
 -- Same execution: the step contract read now must be the one pinned at admission.
 pinned := (private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).pin_payload->'steps'->>p_step_id;
 IF pinned IS NOT NULL AND ctx#>>'{stage,contract_sha256}' IS DISTINCT FROM pinned THEN
  codes:=codes||'"STEP_CONTRACT_DRIFT_FROM_PIN"'; END IF;
 -- A generic event type is not an exact action declaration. Resolve the
 -- registered producer and optional recorder from the SAME active contract.
 -- This verifies material identity only; it cannot certify an occurrence or grant effects.
 operation_pin:=(private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256;
 IF p_event IS NULL THEN reason0:='HARNESS_ACTION_NOT_REQUESTED';
 ELSIF lc_state<>'DECLARED' THEN reason0:='LIFECYCLE_CONTRACT_NOT_UNIQUE';
 ELSIF ev IS NULL OR ctx->>'state' IS DISTINCT FROM 'PRESENT' THEN reason0:='STAGE_CONTEXT_UNRESOLVED';
 ELSIF coalesce(operation_pin,'') !~ '^[0-9a-f]{64}$'
   OR operation_pin IS DISTINCT FROM ctx->>'operation_revision_sha256' THEN reason0:='OPERATION_REVISION_PIN_MISMATCH';
 ELSIF coalesce(pinned,'') !~ '^[0-9a-f]{64}$'
   OR pinned IS DISTINCT FROM ctx#>>'{stage,contract_sha256}' THEN reason0:='STEP_CONTRACT_PIN_MISMATCH';
 ELSE
   SELECT c.contract_sha,coalesce(jsonb_agg(x.value ORDER BY x.value::text)
     FILTER(WHERE x.value IS NOT NULL),'[]'::jsonb)
   INTO contract_sha0,declarations
   FROM public.lf_operation_contracts c
   LEFT JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(c.allowed#>'{lifecycle,events}')='array'
     THEN c.allowed#>'{lifecycle,events}' ELSE '[]'::jsonb END) x(value)
     ON x.value->>'step_id'=p_step_id AND x.value->>'event_code'=ev AND x.value->>'harness_action'=p_event
   WHERE c.operation_code=e.operation_code AND c.contract_code=contracts[1]
     AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
   GROUP BY c.contract_sha;
   IF coalesce(jsonb_array_length(declarations),0)<>1 THEN reason0:='EXACT_EVENT_ACTION_DECLARATION_NOT_UNIQUE';
   ELSE
     declaration:=declarations->0;
     IF declaration->>'step_contract_sha256' IS DISTINCT FROM pinned THEN reason0:='PRODUCER_STEP_PIN_MISMATCH';
     ELSIF ctx#>>'{event,state}' IS DISTINCT FROM 'PRESENT'
       OR declaration->>'event_contract_sha256' IS DISTINCT FROM ctx#>>'{event,contract_sha256}'
       THEN reason0:='PRODUCER_EVENT_CONTRACT_MISMATCH';
     ELSE
       SELECT count(*) INTO provenance_count FROM public.v_lf_event_contract_provenance_effective_v4 v
       WHERE v.event_type=ev AND v.contract_sha256=declaration->>'event_contract_sha256' AND v.provenance_valid
         AND v.contract_version::text=ctx#>>'{event,contract_version}';
       IF provenance_count<>1 THEN reason0:='EVENT_PROVENANCE_UNVERIFIED';
       ELSE
         producer_ref0:=declaration->>'producer_ref';
         recorder_ref0:=declaration->>'recorder_core_ref';
         -- Existing declarations may use the public schema's unqualified signature.
         -- Never resolve through a caller-controlled search_path or execute a registered name.
         BEGIN
           IF producer_ref0 ~ '^([a-z_][a-z0-9_]*\.)?[a-z_][a-z0-9_]*\([^;]*\)$' THEN
             producer_oid:=to_regprocedure(CASE WHEN split_part(producer_ref0,'(',1) LIKE '%.%'
               THEN producer_ref0 ELSE 'public.'||producer_ref0 END);
           END IF;
           IF recorder_ref0 ~ '^([a-z_][a-z0-9_]*\.)?[a-z_][a-z0-9_]*\([^;]*\)$' THEN
             recorder_oid:=to_regprocedure(CASE WHEN split_part(recorder_ref0,'(',1) LIKE '%.%'
               THEN recorder_ref0 ELSE 'public.'||recorder_ref0 END);
           END IF;
         EXCEPTION WHEN invalid_name OR invalid_text_representation OR undefined_function OR undefined_object OR syntax_error OR ambiguous_function THEN
           producer_oid:=NULL; recorder_oid:=NULL;
         END;
         IF producer_oid IS NULL OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=producer_oid AND p.prokind='f'
           AND encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex')=declaration->>'producer_definition_sha256')
         THEN reason0:='EVENT_PRODUCER_DEFINITION_UNVERIFIED';
         ELSIF (declaration ? 'recorder_core_ref' OR declaration ? 'recorder_core_definition_sha256')
           AND (recorder_oid IS NULL OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=recorder_oid AND p.prokind='f'
             AND encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex')=declaration->>'recorder_core_definition_sha256'))
         THEN reason0:='EVENT_RECORDER_DEFINITION_UNVERIFIED';
         END IF;
       END IF;
     END IF;
   END IF;
 END IF;
 binding:=jsonb_build_object('state',CASE WHEN reason0 IS NULL THEN 'DECLARATION_VERIFIED' ELSE 'UNDETERMINED' END,
   'reason',reason0,'operation_contract_sha256',contract_sha0,'operation_revision_sha256',operation_pin,
   'step_contract_sha256',pinned,'harness_action',p_event,'event_code',ev,
   'event_contract_sha256',ctx#>>'{event,contract_sha256}',
   'producer_ref',CASE WHEN reason0 IS NULL THEN producer_ref0 END,
   'producer_definition_sha256',CASE WHEN reason0 IS NULL THEN declaration->>'producer_definition_sha256' END,
   'recorder_core_ref',CASE WHEN reason0 IS NULL THEN recorder_ref0 END,
   'recorder_core_definition_sha256',CASE WHEN reason0 IS NULL THEN declaration->>'recorder_core_definition_sha256' END,
   'normative_outputs',CASE WHEN reason0 IS NULL THEN declaration->'normative_outputs' END,
   'occurrence_authority_verified',false,'writer_authority_verified',false,'effect_authority',false);
 RETURN ctx||jsonb_build_object('harness',jsonb_build_object('lifecycle_contract_state',lc_state,
  'lifecycle_contract_code',CASE WHEN lc_state='DECLARED' THEN contracts[1] END,
  'harness_event',p_event,'event_code',ev,'pinned_step_contract_sha256',pinned,
  'step_contract_pin_match',CASE WHEN pinned IS NULL THEN NULL ELSE ctx#>>'{stage,contract_sha256}'=pinned END,
  'codes',codes,'producer_binding',binding));
END $fn$;
CREATE OR REPLACE FUNCTION private.lf_harness_fact_receipt_binding_v1(
 p_execution_id text,p_step_id text,p_event text,p_prepared_sha text,p_receipt_ref text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $bind$
DECLARE ctx jsonb; b jsonb; prepared private.lf_execution_transition_receipts_v1%ROWTYPE;
 l private.lf_evidence_ledger_v1%ROWTYPE; material jsonb; decl jsonb; matches int;
 refs text[]; reason0 text; item record; fact_count int;
BEGIN
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 b:=ctx#>'{harness,producer_binding}';
 IF b->>'state' IS DISTINCT FROM 'DECLARATION_VERIFIED' THEN reason0:='FACT_PRODUCER_UNDECLARED';
 ELSE
  SELECT count(*) INTO matches FROM private.lf_execution_transition_receipts_v1 r
    WHERE r.execution_id=p_execution_id AND r.step_id=p_step_id AND r.event=p_event
      AND r.receipt_sha256=p_prepared_sha AND r.decision_material#>>'{occurrence_binding,phase}'='PREPARED';
  IF matches<>1 THEN reason0:='FACT_OCCURRENCE_UNRESOLVED';
  ELSE
   SELECT * INTO STRICT prepared FROM private.lf_execution_transition_receipts_v1 r
    WHERE r.execution_id=p_execution_id AND r.step_id=p_step_id AND r.event=p_event
      AND r.receipt_sha256=p_prepared_sha AND r.decision_material#>>'{occurrence_binding,phase}'='PREPARED';
   IF prepared.receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(prepared.decision_material)
      OR prepared.decision_material->'occurrence' IS DISTINCT FROM prepared.occurrence
      OR prepared.stage_context_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(ctx)
      OR prepared.occurrence->>'operation_revision_sha256' IS DISTINCT FROM b->>'operation_revision_sha256'
      OR prepared.occurrence->>'step_contract_sha256' IS DISTINCT FROM b->>'step_contract_sha256'
      OR prepared.occurrence->>'event_contract_sha256' IS DISTINCT FROM b->>'event_contract_sha256'
   THEN reason0:='FACT_OCCURRENCE_DRIFT';
   ELSE
    refs:=regexp_match(p_receipt_ref,'^supabase://private/lf_evidence_ledger_v1/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})#([0-9a-f]{64})$');
    IF refs IS NULL THEN reason0:='FACT_LEDGER_REF_INVALID';
    ELSE
     SELECT l0.* INTO l FROM private.lf_evidence_ledger_v1 l0
       JOIN private.lf_evidence_resolver_registry_v1 a ON a.resolver_id=l0.resolver_id
        AND a.active AND a.trust_level='TRUSTED_PROVIDER_BOUND'
        AND a.provider=l0.provider AND a.verification_method=l0.verification_method
       WHERE l0.receipt_id=refs[1]::uuid AND l0.receipt_sha256=refs[2]
        AND l0.execution_id=p_execution_id AND l0.verification_state='VERIFIED'
        AND l0.verification_payload->'provider_readback_verified'='true'::jsonb
        AND l0.verification_payload->'digest_recomputed'='true'::jsonb
        AND l0.receipt_payload->>'resolver_id'=l0.resolver_id;
     IF NOT FOUND THEN reason0:='FACT_LEDGER_READBACK_UNVERIFIED';
     ELSE
      material:=l.receipt_payload->'normative_fact_material';
      IF jsonb_typeof(material) IS DISTINCT FROM 'object'
        OR material->'occurrence' IS DISTINCT FROM prepared.occurrence
        OR material->>'resolver_id' IS DISTINCT FROM l.resolver_id
        OR material->>'producer_revision' IS DISTINCT FROM b->>'operation_revision_sha256'
        OR material->>'producer_digest' IS DISTINCT FROM b->>'producer_definition_sha256'
        OR l.subject_sha256 IS DISTINCT FROM encode(sha256(convert_to(material::text,'UTF8')),'hex')
      THEN reason0:='FACT_PRODUCER_MATERIAL_MISMATCH';
      ELSIF jsonb_typeof(b->'normative_outputs') IS DISTINCT FROM 'array' THEN reason0:='FACT_OUTPUT_UNDECLARED';
      ELSE
       SELECT count(*),(jsonb_agg(x.value)->0) INTO matches,decl
        FROM jsonb_array_elements(b->'normative_outputs') x
        WHERE x.value->>'output_code'=material->>'output_code'
          AND x.value->>'resolver_id'=l.resolver_id;
       IF matches<>1 THEN reason0:='FACT_OUTPUT_NOT_UNIQUE';
       ELSIF jsonb_typeof(decl->'fact_resolver_refs') IS DISTINCT FROM 'object'
         OR jsonb_typeof(material->'facts') IS DISTINCT FROM 'object'
       THEN reason0:='FACT_OUTPUT_MAPPING_INVALID';
       ELSE
        SELECT count(*) INTO fact_count FROM jsonb_object_keys(material->'facts');
        IF fact_count=0 OR fact_count>64
          OR (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(material->'facts') k)
             IS DISTINCT FROM (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(decl->'fact_resolver_refs') k)
        THEN reason0:='FACT_OUTPUT_COVERAGE_MISMATCH';
        ELSE
         FOR item IN SELECT key,value FROM jsonb_each(material->'facts') LOOP
          IF jsonb_typeof(item.value) IS DISTINCT FROM 'object'
             OR nullif(btrim(decl->'fact_resolver_refs'->>item.key),'') IS NULL
             OR item.value->>'resolver_ref' IS DISTINCT FROM decl->'fact_resolver_refs'->>item.key
             OR item.value->'value' IS NULL OR item.value->'value'='null'::jsonb
          THEN reason0:='FACT_OUTPUT_RESOLVER_MISMATCH';EXIT;END IF;
         END LOOP;
        END IF;
       END IF;
      END IF;
     END IF;
    END IF;
   END IF;
  END IF;
 END IF;
 RETURN jsonb_build_object('state',CASE WHEN reason0 IS NULL THEN 'PRODUCER_MATERIAL_BOUND' ELSE 'UNDETERMINED' END,
  'reason',reason0,'execution_id',p_execution_id,'step_id',p_step_id,'event',p_event,
  'prepared_receipt_sha256',p_prepared_sha,'ledger_ref',p_receipt_ref,
  'producer_definition_sha256',b->>'producer_definition_sha256',
  'subject_sha256',CASE WHEN reason0 IS NULL THEN l.subject_sha256 END,
  'occurrence_authority_verified',false,'fact_authority_verified',false,'writer_authority_verified',false,'effect_authority',false);
END $bind$;
REVOKE ALL ON FUNCTION private.lf_harness_fact_receipt_binding_v1(text,text,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
-- Validate the exact required-field declaration and provider-owned types.
-- An unsupported declaration remains unknown, not a failing input.
CREATE OR REPLACE FUNCTION private.lf_harness_contract_input_shape_v1(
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
CREATE OR REPLACE FUNCTION private.lf_harness_no_effect_mode_contract_v1(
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

CREATE OR REPLACE FUNCTION private.lf_harness_prepare_fact_material_candidate_v1(
 p_execution_id text,p_step_id text,p_event text,p_prepared_sha text,p_output_code text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $prep$
DECLARE ctx jsonb; b jsonb; pr private.lf_execution_transition_receipts_v1%ROWTYPE;
 o jsonb; d jsonb; rb jsonb; m jsonb; vals jsonb:='{}'::jsonb; kv record; n int;
 reason0 text; p_oid regprocedure; required0 jsonb; shape0 boolean; shape_oid regprocedure; contract0 jsonb; mode0 boolean; mode_oid regprocedure; stage_effect0 boolean;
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
 RETURN jsonb_build_object('state','MATERIAL_PREPARED','material',m,'subject_sha256',private.lf_sha256_jsonb_v1(m),
   'producer_readback_sha256',private.lf_sha256_jsonb_v1(rb),'prepared_receipt_sha256',p_prepared_sha,
   'persisted',false,'provider_readback_verified',false,'fact_authority_verified',false,'effect_authority',false);
END $prep$;
REVOKE ALL ON FUNCTION private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
-- The existing normative consumer remains unchanged pending exact competent
-- binding and occurrence qualification. Do not treat this DDL as BOUND.
-- The candidate must not be admitted to the Train in this incomplete state.
DO $integral_gate$
DECLARE v jsonb; c int; checks jsonb; group_checks jsonb:='[]'::jsonb;
 first_open jsonb; rule_version int; diagnostic jsonb;
BEGIN
 SELECT count(*),(jsonb_agg(ficha->'aplicabilidad')->0),min(version) INTO c,v,rule_version
 FROM plataforma.nucleo_regla_versiones
 WHERE regla='VERSIONED_CONTRACT_BOUNDARY' AND estado='PUBLICADA' AND vigente_hasta IS NULL;
 checks:=jsonb_build_array(
   jsonb_build_object('check','unique_current_rule','expected',1,'observed',c,'pass',c=1),
   jsonb_build_object('check','binding_state','expected','BOUND','observed',v->>'binding_state','pass',v->>'binding_state' IS NOT DISTINCT FROM 'BOUND'),
   jsonb_build_object('check','groups_type','expected','array','observed',jsonb_typeof(v->'groups'),'pass',jsonb_typeof(v->'groups') IS NOT DISTINCT FROM 'array'));
 -- Diagnostic only: inspect all available children before raising the unchanged
 -- fail-closed exception. Structural completeness is not producer execution.
 IF c=1 AND jsonb_typeof(v->'groups')='array' THEN
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'group',g.ordinality,'condition_path',g.value->'condition_path',
    'required_facts',g.value->'required_facts',
    'dependencies',jsonb_build_array(
      jsonb_build_object('field','moments','expected','array','observed',jsonb_typeof(g.value->'moments'),
        'pass',jsonb_typeof(g.value->'moments') IS NOT DISTINCT FROM 'array'),
      jsonb_build_object('field','fact_resolver_refs','expected','object','observed',jsonb_typeof(g.value->'fact_resolver_refs'),
        'pass',jsonb_typeof(g.value->'fact_resolver_refs') IS NOT DISTINCT FROM 'object')),
    'structural_pass',jsonb_typeof(g.value->'moments') IS NOT DISTINCT FROM 'array'
      AND jsonb_typeof(g.value->'fact_resolver_refs') IS NOT DISTINCT FROM 'object',
    'producer_execution','NOT_EVALUATED') ORDER BY g.ordinality),'[]'::jsonb)
  INTO group_checks FROM jsonb_array_elements(v->'groups') WITH ORDINALITY g(value,ordinality);
 END IF;
 SELECT x.value INTO first_open FROM jsonb_array_elements(group_checks) x(value)
 WHERE x.value->>'structural_pass'='false' ORDER BY (x.value->>'group')::int LIMIT 1;
 diagnostic:=jsonb_build_object('rule','VERSIONED_CONTRACT_BOUNDARY','version',CASE WHEN c=1 THEN rule_version END,
  'source','plataforma.nucleo_regla_versiones.ficha.aplicabilidad','control','integral_gate',
  'checks',checks,'groups',group_checks,'first_structural_gap',first_open,
  'root_cause_status','NOT_ESTABLISHED','effect_authority',false);
 IF c<>1 OR v->>'binding_state' IS DISTINCT FROM 'BOUND'
 OR jsonb_typeof(v->'groups') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'
  USING DETAIL=diagnostic::text,HINT='SRCR: trace the first failed dependency to its exact producer, authority, source revision and observed input/output; establish origin with a falsifying probe before recommending repair. Do not bypass the guard.'; END IF;
 IF first_open IS NOT NULL
 THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE'
  USING DETAIL=diagnostic::text,HINT='SRCR: trace the missing binding to its competent source; distinguish structural absence from producer execution and prove the earliest defective boundary.'; END IF;
END $integral_gate$;
COMMIT;
