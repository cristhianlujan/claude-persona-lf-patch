-- ACTUALIZACION_DB_LF / MIGRATION_VIA_MERGE_TRAIN. No runtime grants.
-- Replay and publication are enforced. No effect admission or historical rewrite.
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
-- A catalog event identity may serve several Harness actions. Deduplicate
-- only the identical versioned event row; the outer producer binding still
-- rejects duplicate declarations for the SAME action. Preserve reader ACL.
DO $shared_event$
DECLARE definition0 text; old0 text:='  SELECT e.event_type,e.contract_version,e.contract_sha256';
 new0 text:='  SELECT DISTINCT e.event_type,e.contract_version,e.contract_sha256';
BEGIN
 definition0:=pg_get_functiondef(to_regprocedure('private.lf_operation_stage_contract_readback_v1(jsonb)'));
 IF definition0 IS NULL THEN RAISE EXCEPTION 'SHARED_EVENT_READER_SOURCE_MISSING'; END IF;
 IF length(definition0)-length(replace(definition0,old0,''))<>length(old0)
 THEN RAISE EXCEPTION 'SHARED_EVENT_READER_SOURCE_DRIFT'; END IF;
 EXECUTE replace(definition0,old0,new0);
 IF position(new0 IN pg_get_functiondef(to_regprocedure('private.lf_operation_stage_contract_readback_v1(jsonb)')))=0
 THEN RAISE EXCEPTION 'SHARED_EVENT_READER_READBACK_FAILED';END IF;
END $shared_event$;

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
    ELSIF (SELECT count(*) FROM private.lf_evidence_resolver_registry_v1 x WHERE x.active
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
CREATE OR REPLACE FUNCTION private.lf_harness_required_output_v1(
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
CREATE OR REPLACE FUNCTION private.lf_harness_contract_boundary_readback_v1(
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

-- Sandbox candidate based on the exact existing admission body; no new pin table, no activation.
-- D03 isolated candidate: preserve references in the existing admission pin.
-- Empty context captures references only, not applicability or a verdict.
CREATE OR REPLACE FUNCTION private.lf_harness_normative_reference_snapshot_v1(p_operation_code text,p_revision text,p_pkg jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $snapshot$
DECLARE st record; scopes jsonb:='{}'; p jsonb; m jsonb; r jsonb; rr jsonb;
BEGIN
 IF jsonb_typeof(p_pkg->'rules') IS DISTINCT FROM 'object'
 OR p_pkg->>'hash' IS DISTINCT FROM private.lf_sha256_jsonb_v1(p_pkg->'rules')
 OR p_pkg->>'at' IS NULL OR coalesce(p_revision,'') !~ '^[0-9a-f]{64}$'
 THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','RULE_PACKAGE_INPUT_INVALID','effect_authority',false); END IF;
 FOR st IN SELECT DISTINCT s.stage,s.nucleo_nodo
  FROM public.lf_operation_contracts c
  CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(c.allowed#>'{lifecycle,events}')='array'
    THEN c.allowed#>'{lifecycle,events}' ELSE '[]'::jsonb END) AS ev(value)
  JOIN private.lf_lifecycle_stages_v1 s ON s.stage=private.lf_step_stage_v1(c.operation_code,ev.value->>'step_id')
  WHERE c.operation_code=p_operation_code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
    AND jsonb_typeof(ev.value->'normative_outputs')='array'
    AND c.allowed#>>'{lifecycle,domain}'='plataforma' AND NOT s.effect_stage AND s.normative_basis='PINNED'
    AND EXISTS(SELECT 1 FROM public.lf_operation_step_contracts sc WHERE sc.operation_code=c.operation_code
         AND sc.step_id=ev.value->>'step_id' AND sc.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO'))
  ORDER BY s.stage,s.nucleo_nodo
 LOOP
  p:=plataforma.nucleo_consumo_paquete_v1(st.nucleo_nodo,(p_pkg->>'at')::timestamptz,'{}'::jsonb);
  m:=p->'manifest';
  IF p->>'status' IS DISTINCT FROM 'COMPOSED' OR jsonb_typeof(m->'rules') IS DISTINCT FROM 'array'
   OR m->>'node_ref' IS DISTINCT FROM st.nucleo_nodo OR m->'context' IS DISTINCT FROM '{}'::jsonb
   OR p->>'digest' IS DISTINCT FROM private.lf_sha256_jsonb_v1(m)
  THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','NORMATIVE_REFERENCE_MANIFEST_UNAVAILABLE','stage',st.stage,'effect_authority',false); END IF;
  rr:=plataforma.nucleo_consumo_paquete_releer_v1(m,p->>'digest');
  IF rr->>'status' IS DISTINCT FROM 'REPLAYABLE_REFERENCES' THEN
   RETURN jsonb_build_object('state','UNDETERMINED','reason','NORMATIVE_REFERENCE_MANIFEST_UNREPLAYABLE','stage',st.stage,'effect_authority',false); END IF;
  FOR r IN SELECT value FROM jsonb_array_elements(m->'rules') LOOP
   IF (p_pkg#>ARRAY['rules',r->>'rule_code','version']) IS DISTINCT FROM r->'revision'
    OR (p_pkg#>>ARRAY['rules',r->>'rule_code','hash']) IS DISTINCT FROM r->>'digest'
   THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','NORMATIVE_REFERENCE_PACKAGE_MISMATCH','stage',st.stage,'rule_code',r->>'rule_code','effect_authority',false); END IF;
  END LOOP;
  scopes:=scopes||jsonb_build_object(st.stage,jsonb_build_object('manifest',m,'digest',p->>'digest'));
 END LOOP;
 IF scopes='{}'::jsonb THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('state','CAPTURED_REFERENCES','operation_code',p_operation_code,
  'operation_revision_sha256',p_revision,'at',p_pkg->'at','package_hash',p_pkg->>'hash',
  'rules',p_pkg->'rules','scopes',scopes,'effect_authority',false);
END $snapshot$;
REVOKE ALL ON FUNCTION private.lf_harness_normative_reference_snapshot_v1(text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.lf_harness_normative_reference_readback_v1(p_execution_id text,p_stage text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $readback$
DECLARE pkg private.lf_execution_pins_v1; op private.lf_execution_pins_v1; s jsonb; scope0 jsonb; rr jsonb; r jsonb; st record;
BEGIN
 pkg:=private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL');
 op:=private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION');
 s:=pkg.pin_payload->'normative_reference_snapshot';
 IF jsonb_typeof(s) IS DISTINCT FROM 'object' THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','PINNED_NORMATIVE_REFERENCE_SNAPSHOT_MISSING','effect_authority',false); END IF;
 SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=p_stage;
 IF pkg.pin_payload->>'normative_reference_snapshot_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(s)
 OR s->>'state' IS DISTINCT FROM 'CAPTURED_REFERENCES'
 OR s->>'package_hash' IS DISTINCT FROM pkg.pin_sha256
 OR s->>'package_hash' IS DISTINCT FROM private.lf_sha256_jsonb_v1(s->'rules')
 OR s->'at' IS DISTINCT FROM pkg.pin_payload->'at'
 OR s->>'operation_revision_sha256' IS DISTINCT FROM op.pin_sha256
 OR s->>'operation_code' IS DISTINCT FROM op.pin_key
 OR st.effect_stage IS DISTINCT FROM false OR st.normative_basis IS DISTINCT FROM 'PINNED'
 THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','PINNED_NORMATIVE_REFERENCE_IDENTITY_MISMATCH','effect_authority',false); END IF;
 scope0:=s->'scopes'->p_stage;
 IF jsonb_typeof(scope0->'manifest') IS DISTINCT FROM 'object'
 OR scope0#>>'{manifest,node_ref}' IS DISTINCT FROM st.nucleo_nodo
 OR scope0#>'{manifest,context}' IS DISTINCT FROM '{}'::jsonb
 OR scope0->>'digest' IS DISTINCT FROM private.lf_sha256_jsonb_v1(scope0->'manifest')
 THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','PINNED_NORMATIVE_REFERENCE_SCOPE_MISSING','effect_authority',false); END IF;
 rr:=plataforma.nucleo_consumo_paquete_releer_v1(scope0->'manifest',scope0->>'digest');
 IF rr->>'status' IS DISTINCT FROM 'REPLAYABLE_REFERENCES' THEN
  RETURN jsonb_build_object('state','UNDETERMINED','reason','PINNED_NORMATIVE_REFERENCE_UNREPLAYABLE','effect_authority',false); END IF;
 FOR r IN SELECT value FROM jsonb_array_elements(scope0#>'{manifest,rules}') LOOP
  IF (s#>ARRAY['rules',r->>'rule_code','version']) IS DISTINCT FROM r->'revision'
   OR (s#>>ARRAY['rules',r->>'rule_code','hash']) IS DISTINCT FROM r->>'digest'
  THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','PINNED_NORMATIVE_REFERENCE_RULE_MISMATCH','effect_authority',false); END IF;
 END LOOP;
 RETURN jsonb_build_object('state','PINNED_REFERENCES_RESOLVED','stage',p_stage,
  'snapshot_sha256',pkg.pin_payload->>'normative_reference_snapshot_sha256',
  'manifest',scope0->'manifest','digest',scope0->>'digest','historical_readback',rr,
  'effect_authority',false,'normative_calculated',false);
END $readback$;
REVOKE ALL ON FUNCTION private.lf_harness_normative_reference_readback_v1(text,text) FROM PUBLIC,anon,authenticated,service_role;

-- D03: evaluate only the reference set captured at admission, using the
-- published Núcleo calculator. The candidate is read-only, not a PEP or
-- authoritative observation provider. A changed catalog cannot substitute
-- another rule or parameter for a pin, even at the same historical date.
CREATE OR REPLACE FUNCTION private.lf_harness_normative_calculate_pinned_v1(
 p_execution_id text,p_stage text,p_context jsonb,p_occurrence jsonb,p_receipt_ids jsonb
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $pinned_calc$
DECLARE ref0 jsonb; m jsonb; pkg jsonb; calc jsonb; rr jsonb; expected jsonb; observed jsonb; evidence jsonb; material0 jsonb;
 op private.lf_execution_pins_v1; steps private.lf_execution_pins_v1;
 e public.lf_operation_execution%ROWTYPE; event0 record; n int;
BEGIN
 ref0:=private.lf_harness_normative_reference_readback_v1(p_execution_id,p_stage);
 IF ref0->>'state' IS DISTINCT FROM 'PINNED_REFERENCES_RESOLVED' THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason',ref0->>'reason','basis','PINNED','effect_authority',false);
 END IF;
 m:=ref0->'manifest';
 op:=private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION');
 steps:=private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET');
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.operation_code IS DISTINCT FROM op.pin_key
 OR jsonb_typeof(p_context) IS DISTINCT FROM 'object'
 OR jsonb_typeof(p_occurrence) IS DISTINCT FROM 'object'
 OR jsonb_typeof(p_receipt_ids) IS DISTINCT FROM 'array'
 OR p_context->>'operation_code' IS DISTINCT FROM op.pin_key
 OR p_context->>'operation_revision_sha256' IS DISTINCT FROM op.pin_sha256
 OR p_context->>'lifecycle_stage' IS DISTINCT FROM p_stage
 OR p_context->>'effect_scope' IS DISTINCT FROM 'NO_EFFECT'
 OR p_context->>'domain' IS DISTINCT FROM m->>'domain'
 OR p_occurrence->>'execution_id' IS DISTINCT FROM p_execution_id
 OR p_occurrence->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_OCCURRENCE_BINDING_V1'
 OR p_occurrence->>'operation_revision_sha256' IS DISTINCT FROM op.pin_sha256
 OR p_occurrence->>'effect_scope' IS DISTINCT FROM 'NO_EFFECT'
 OR p_occurrence->>'domain' IS DISTINCT FROM p_context->>'domain'
 OR p_occurrence->>'event_contract_ref' IS DISTINCT FROM p_context->>'event_contract_ref'
 OR p_occurrence->>'event_contract_sha256' IS DISTINCT FROM p_context->>'event_contract_sha256'
 OR p_occurrence->'event_contract_version' IS DISTINCT FROM p_context->'event_contract_version'
 OR p_occurrence->>'harness_action' IS DISTINCT FROM p_context->>'harness_action'
 OR p_context->>'occurrence_schema_version' IS DISTINCT FROM p_occurrence->>'schema_version'
 OR coalesce(p_occurrence->>'step_contract_sha256','') !~ '^[0-9a-f]{64}$'
 OR steps.pin_payload#>>ARRAY['steps',p_occurrence->>'step_id'] IS DISTINCT FROM p_occurrence->>'step_contract_sha256'
 OR private.lf_step_stage_v1(e.operation_code,p_occurrence->>'step_id') IS DISTINCT FROM p_stage
 OR public.lf_operation_revision_sha256_v1(e.operation_code) IS DISTINCT FROM op.pin_sha256
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_CONTEXT_MISMATCH',
   'basis','PINNED','effect_authority',false); END IF;
 -- Current source is used only to verify the exact operation revision, never
 -- as a normative substitute. Archive-only context remains explicitly unknown.
 SELECT count(*),min(ev.value->>'event_code') AS event_code INTO event0
 FROM public.lf_operation_contracts c
 CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(c.allowed#>'{lifecycle,events}')='array'
   THEN c.allowed#>'{lifecycle,events}' ELSE '[]'::jsonb END) ev(value)
 WHERE c.operation_code=e.operation_code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
 AND c.allowed#>>'{lifecycle,domain}'=p_context->>'domain'
 AND ev.value->>'step_id'=p_occurrence->>'step_id'
 AND ev.value->>'harness_action'=p_occurrence->>'harness_action'
 AND ev.value->>'step_contract_sha256'=p_occurrence->>'step_contract_sha256'
 AND ev.value->>'event_contract_sha256'=p_occurrence->>'event_contract_sha256'
 AND ('supabase://private/lf_event_type_contracts_v2/'||(ev.value->>'event_code'))=p_occurrence->>'event_contract_ref';
 IF event0.count<>1 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_EVENT_UNATTESTED',
  'basis','PINNED','effect_authority',false); END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('rule_code',r->'rule_code','revision',r->'revision','digest',r->'digest',
  'parameter_refs',r->'parameter_refs') ORDER BY r->>'rule_code'),'[]'::jsonb)
 INTO expected FROM jsonb_array_elements(m->'rules') r;
 pkg:=plataforma.nucleo_consumo_paquete_v1(m->>'node_ref',(m->>'at_utc')::timestamptz,p_context);
 IF pkg->>'status' IS DISTINCT FROM 'COMPOSED'
 OR pkg#>>'{manifest,node_ref}' IS DISTINCT FROM m->>'node_ref'
 OR pkg#>>'{manifest,at_utc}' IS DISTINCT FROM m->>'at_utc'
 OR pkg#>'{manifest,context}' IS DISTINCT FROM p_context
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_PACKAGE_UNAVAILABLE',
  'basis','PINNED','effect_authority',false); END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('rule_code',r->'rule_code','revision',r->'revision','digest',r->'digest',
  'parameter_refs',r->'parameter_refs') ORDER BY r->>'rule_code'),'[]'::jsonb)
 INTO observed FROM jsonb_array_elements(pkg#>'{manifest,rules}') r;
 IF expected IS DISTINCT FROM observed THEN RETURN jsonb_build_object('status','UNDETERMINED',
  'reason','PINNED_NORMATIVE_REFERENCE_DRIFT','basis','PINNED','effect_authority',false); END IF;
 -- Never accept caller facts on the pinned path. Use the same trusted
 -- observation reader as CURRENT, against the historically resolved manifest.
 IF p_receipt_ids='[]'::jsonb THEN
  evidence:=jsonb_build_object('status','UNDETERMINED','observations','[]'::jsonb,'effect_authority',false);
 ELSIF to_regprocedure('private.lf_normative_observations_readback_v1(jsonb,jsonb,jsonb)') IS NULL THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_OBSERVATION_READER_UNAVAILABLE','basis','PINNED','effect_authority',false);
 ELSE
  evidence:=private.lf_normative_observations_readback_v1(pkg->'manifest',p_occurrence,p_receipt_ids);
  IF evidence->>'status' IS DISTINCT FROM 'OBSERVATIONS_READBACK'
    OR jsonb_typeof(evidence->'observations') IS DISTINCT FROM 'array' OR evidence->'observations'='[]'::jsonb
  THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_EVIDENCE_UNRESOLVED','basis','PINNED','effect_authority',false); END IF;
 END IF;
 calc:=plataforma.nucleo_consumo_decision_calcular_v1(m->>'node_ref',(m->>'at_utc')::timestamptz,p_context,p_occurrence,evidence->'observations');
 IF calc->>'package_digest' IS DISTINCT FROM pkg->>'digest'
 OR calc->'manifest' IS DISTINCT FROM pkg->'manifest'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_CALCULATION_DRIFT',
  'basis','PINNED','effect_authority',false); END IF;
 rr:=plataforma.nucleo_consumo_paquete_releer_v1(calc->'manifest',calc->>'package_digest');
 IF rr->>'status' IS DISTINCT FROM 'REPLAYABLE_REFERENCES'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_PACKAGE_UNREPLAYABLE',
  'basis','PINNED','effect_authority',false); END IF;
 IF calc->>'status'='CALCULATED_COMPLIANT' AND evidence->>'status' IS DISTINCT FROM 'OBSERVATIONS_READBACK'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_EVIDENCE_UNRESOLVED','basis','PINNED','effect_authority',false); END IF;
 material0:=jsonb_build_object('occurrence',p_occurrence,'stage_context',p_context,'calculation',calc,
  'historical_readback',rr,'observation_readback',evidence,'status',calc->>'status','effect_authority',false);
 RETURN jsonb_build_object('observation_readback',evidence,'evidence_registered',false,
  'evidence_material',material0,'evidence_material_sha256',private.lf_sha256_jsonb_v1(material0),
  'status',calc->>'status','basis','PINNED','reference_snapshot_sha256',ref0->>'snapshot_sha256',
  'calculation',calc,'historical_readback',rr,'occurrence_authority_verified',false,'fact_authority_verified',false,'effect_authority',false);
END $pinned_calc$;
REVOKE ALL ON FUNCTION private.lf_harness_normative_calculate_pinned_v1(text,text,jsonb,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;


CREATE OR REPLACE FUNCTION public.lf_execution_admit_v1(p_execution_id text, p_facts jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; chk jsonb; rev text; src text := 'OPERATION_REVISION_AT_ADMISSION';
 cs jsonb; es jsonb; pkg jsonb; adopted boolean; normative_snapshot jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_FOUND'); END IF;
 chk := public.lf_execution_transition_check_v1(p_execution_id,'E1','ADMIT',p_facts);
 IF chk->>'decision'='BLOCK' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','LIFECYCLE_ADMISSION_BLOCKED','check',chk); END IF;
 IF (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NOT NULL THEN
  RETURN jsonb_build_object('outcome','ADMITTED','idempotent',true,'execution_id',p_execution_id,'check',chk,
   'pins',(SELECT jsonb_agg(jsonb_build_object('kind',pin_kind,'key',pin_key,'sha256',pin_sha256) ORDER BY seq) FROM private.lf_execution_pins_v1 WHERE execution_id=p_execution_id));
 END IF;
 adopted := EXISTS (SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id AND step_id<>'init_execution');
 -- An operation-specific revision pin taken at insert (if any) is the earlier authority and is adopted, not replaced.
 IF to_regprocedure('public.lf_creator_pinned_revision_read_v1(text)') IS NOT NULL THEN
  BEGIN rev := public.lf_creator_pinned_revision_read_v1(p_execution_id);
  EXCEPTION WHEN OTHERS THEN rev := NULL; END;
  IF rev ~ '^[0-9a-f]{64}$' THEN src := 'EXISTING_EXECUTION_REVISION_PIN'; ELSE rev := NULL; END IF;
 END IF;

 -- A reservation with no work beyond initialization can be admitted now.
 -- A progressed execution without its earlier revision cannot be called an adoption.
 IF adopted AND rev IS NULL THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','HISTORICAL_ADMISSION_EVIDENCE_REQUIRED',
    'execution_id',p_execution_id,'check',chk);
 END IF;
 IF rev IS NULL THEN
  BEGIN
   rev := public.lf_operation_revision_sha256_v1(e.operation_code);
  EXCEPTION WHEN raise_exception THEN
   IF SQLERRM LIKE 'LF_OPERATION_REVISION_TARGET_MISSING:%' THEN
    RETURN jsonb_build_object('outcome','BLOCKED','code','OPERATION_REVISION_UNRESOLVED','check',chk);
   END IF;
   RAISE;
  END;
 END IF;
 IF rev IS NULL OR rev !~ '^[0-9a-f]{64}$' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','OPERATION_REVISION_UNRESOLVED','check',chk); END IF;
 cs := private.lf_step_contract_set_v1(e.operation_code);
 es := private.lf_effect_scope_v1(e);
 pkg := private.lf_rule_package_v1(clock_timestamp());
 normative_snapshot:=private.lf_harness_normative_reference_snapshot_v1(e.operation_code,rev,pkg);
 IF normative_snapshot IS NOT NULL AND normative_snapshot->>'state' IS DISTINCT FROM 'CAPTURED_REFERENCES' THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','NORMATIVE_PIN_REFERENCE_SNAPSHOT_UNRESOLVED','snapshot',normative_snapshot,'check',chk);
 END IF;
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage) VALUES
  (p_execution_id,'OPERATION_REVISION',e.operation_code,rev,jsonb_build_object('source',src,'adopted',adopted),'E1'),
  (p_execution_id,'STEP_CONTRACT_SET',e.operation_code,private.lf_sha256_jsonb_v1(cs),jsonb_build_object('steps',cs,'adopted',adopted),'E1'),
  (p_execution_id,'EFFECT_SCOPE','',private.lf_sha256_jsonb_v1(es),es,'E1'),
  (p_execution_id,'RULE_PACKAGE','GLOBAL',pkg->>'hash',jsonb_build_object('at',pkg->>'at','rule_count',(SELECT count(*) FROM jsonb_object_keys(pkg->'rules')))||
   CASE WHEN normative_snapshot IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('normative_reference_snapshot',normative_snapshot,
    'normative_reference_snapshot_sha256',private.lf_sha256_jsonb_v1(normative_snapshot)) END,'E1');
 RETURN jsonb_build_object('outcome','ADMITTED','idempotent',false,'adopted',adopted,'execution_id',p_execution_id,'check',chk,
  'pins',jsonb_build_array(jsonb_build_object('kind','OPERATION_REVISION','sha256',rev,'source',src),
   jsonb_build_object('kind','STEP_CONTRACT_SET','sha256',private.lf_sha256_jsonb_v1(cs)),
   jsonb_build_object('kind','EFFECT_SCOPE','sha256',private.lf_sha256_jsonb_v1(es)),
   jsonb_build_object('kind','RULE_PACKAGE','key','GLOBAL','sha256',pkg->>'hash')));
END $function$;
CREATE OR REPLACE FUNCTION public.lf_execution_transition_decide_v1(p_execution_id text, p_step_id text, p_event text, p_occurrence jsonb DEFAULT '{}'::jsonb, p_facts jsonb DEFAULT '{}'::jsonb, p_evidence_refs jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; st private.lf_lifecycle_stages_v1%ROWTYPE;
 src private.lf_execution_transition_receipts_v1%ROWTYPE; structural jsonb; ctx jsonb; ctx_sha text;
 occ jsonb; transport jsonb; phase text:='REJECTED'; reason0 text; event0 text; scope0 text;
 ref0 jsonb; ref_text text; parts text[]; ids jsonb:='[]'::jsonb; consumer jsonb; material jsonb;
 nstatus text:='NOT_EVALUATED'; nreason text; codes jsonb; decision text; core jsonb; rsha text;
 producer_proof jsonb; producer_receipts jsonb:='[]'::jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1',
  'decision','BLOCK','codes',jsonb_build_array('EXECUTION_NOT_FOUND'),'effect_authority',false); END IF;
 IF jsonb_typeof(coalesce(p_occurrence,'{}'::jsonb))<>'object'
 OR jsonb_typeof(coalesce(p_facts,'{}'::jsonb))<>'object'
 OR jsonb_typeof(coalesce(p_evidence_refs,'{}'::jsonb))<>'object'
 OR octet_length(coalesce(p_occurrence,'{}'::jsonb)::text)>4096
 OR octet_length(coalesce(p_facts,'{}'::jsonb)::text)>16000
 OR octet_length(coalesce(p_evidence_refs,'{}'::jsonb)::text)>16000 THEN
  RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1',
   'decision','BLOCK','codes',jsonb_build_array('LIFECYCLE_DECISION_INPUT_INVALID'),'effect_authority',false); END IF;

 -- The legacy structural gate retains its own database facts. A caller fact, even if
 -- accompanied by a URI, is not admitted to the normative path.
 structural:=public.lf_execution_step_transition_check_v1(p_execution_id,p_step_id,p_event,'{}'::jsonb);
 SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=private.lf_step_stage_v1(e.operation_code,p_step_id);
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 ctx_sha:=private.lf_sha256_jsonb_v1(ctx);
 codes:=coalesce(structural->'codes','[]'::jsonb);
 scope0:=CASE WHEN st.effect_stage THEN 'EFFECT' ELSE 'NO_EFFECT' END;
 transport:=jsonb_build_object('authority_receipt_ref',p_occurrence->>'authority_receipt_ref',
  'request_sha256',p_occurrence->>'request_sha256');
 event0:=nullif(btrim(p_occurrence->>'event_id'),'');
 IF coalesce(transport->>'authority_receipt_ref','') !~ '^github-oidc://[^/]+/[^/]+/actions/runs/[0-9]+$'
 OR coalesce(transport->>'request_sha256','') !~ '^[0-9a-f]{64}$' THEN
  reason0:='NORMATIVE_OCCURRENCE_AUTHORITY_MISSING';
 ELSIF st.stage IS NULL OR ctx->>'state' IS DISTINCT FROM 'PRESENT'
 OR nullif(btrim(ctx->>'domain'),'') IS NULL
 OR ctx#>>'{event,state}' IS DISTINCT FROM 'PRESENT'
 OR ctx#>>'{harness,step_contract_pin_match}'='false'
 OR ctx#>>'{harness,lifecycle_contract_state}' IS DISTINCT FROM 'DECLARED'
 OR coalesce(ctx#>>'{stage,contract_sha256}','') !~ '^[0-9a-f]{64}$'
 OR coalesce(ctx#>>'{event,contract_sha256}','') !~ '^[0-9a-f]{64}$' THEN
  phase:='UNRESOLVED';
  reason0:=coalesce(ctx->'harness'->'codes'->>0,'STAGE_CONTEXT_UNATTESTED');
 ELSIF event0 IS NULL THEN
  IF coalesce(p_evidence_refs,'{}'::jsonb)<>'{}'::jsonb THEN
   reason0:='NORMATIVE_OCCURRENCE_PREPARE_REQUIRED';
  ELSE
   occ:=jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1','execution_id',p_execution_id,
    'event_id','lf-harness://transition/'||gen_random_uuid()::text,
    'authority_receipt_ref',transport->>'authority_receipt_ref','request_sha256',transport->>'request_sha256',
    'effect_scope',scope0,'operation_revision_sha256',ctx->>'operation_revision_sha256',
    'event_contract_ref',ctx#>>'{event,contract_ref}','event_contract_sha256',ctx#>>'{event,contract_sha256}',
    'event_contract_version',ctx#>'{event,contract_version}','step_id',p_step_id,
    'step_contract_sha256',ctx#>>'{stage,contract_sha256}','harness_action',p_event,'domain',ctx->>'domain');
   phase:='PREPARED'; reason0:='NORMATIVE_EVIDENCE_AWAITED';
  END IF;
 ELSE
  -- Never use a caller-supplied URI as the occurrence authority. Recover only a
  -- proposal sealed by this same append-only decision path, not historical v1 rows.
  SELECT * INTO src FROM private.lf_execution_transition_receipts_v1
   WHERE execution_id=p_execution_id AND step_id=p_step_id AND event=p_event
    AND occurrence->>'event_id'=event0 AND decision_material#>>'{occurrence_binding,phase}'='PREPARED'
   ORDER BY seq LIMIT 1;
  IF NOT FOUND THEN reason0:='NORMATIVE_OCCURRENCE_NOT_PREPARED';
  ELSIF src.receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(src.decision_material)
   OR src.decision_material->'occurrence' IS DISTINCT FROM src.occurrence
   OR src.stage_context_sha256 IS DISTINCT FROM ctx_sha
   OR src.stage IS DISTINCT FROM st.stage
   OR src.occurrence->>'effect_scope' IS DISTINCT FROM scope0
   OR src.occurrence->>'operation_revision_sha256' IS DISTINCT FROM ctx->>'operation_revision_sha256'
   OR src.occurrence->>'event_contract_ref' IS DISTINCT FROM ctx#>>'{event,contract_ref}'
   OR src.occurrence->>'harness_action' IS DISTINCT FROM p_event
   THEN reason0:='NORMATIVE_OCCURRENCE_CONTEXT_CHANGED';
  ELSE
   occ:=src.occurrence; phase:='REUSED';
   -- Effect paths may not silently fall back to unbound caller ledger material.
   -- A declaration with no normative outputs may still be evaluated by the
   -- existing calculator with no evidence; it does not gain effect authority.
   IF st.effect_stage AND ctx#>>'{harness,producer_binding,state}' IS DISTINCT FROM 'DECLARATION_VERIFIED' THEN
    reason0:='FACT_PRODUCER_UNDECLARED';
   ELSIF st.effect_stage AND coalesce(p_evidence_refs,'{}'::jsonb)<>'{}'::jsonb
     AND jsonb_typeof(ctx#>'{harness,producer_binding,normative_outputs}') IS DISTINCT FROM 'array' THEN
    reason0:='FACT_OUTPUT_UNDECLARED';
   ELSIF (CASE WHEN jsonb_typeof(ctx#>'{harness,producer_binding,normative_outputs}')='array'
        THEN jsonb_array_length(ctx#>'{harness,producer_binding,normative_outputs}')>0 ELSE false END)
     AND coalesce(p_evidence_refs,'{}'::jsonb)='{}'::jsonb THEN
    reason0:='FACT_OUTPUT_EVIDENCE_MISSING';
   END IF;
   FOR ref0 IN SELECT value FROM jsonb_each(coalesce(p_evidence_refs,'{}'::jsonb)) LOOP
    EXIT WHEN reason0 IS NOT NULL;
    IF jsonb_typeof(ref0) IS DISTINCT FROM 'string' THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    ref_text:=ref0#>>'{}';
    parts:=regexp_match(ref_text,'^supabase://private/lf_evidence_ledger_v1/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})#([0-9a-f]{64})$');
    IF parts IS NULL THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    IF NOT EXISTS(SELECT 1 FROM private.lf_evidence_ledger_v1 l WHERE l.receipt_id=parts[1]::uuid
     AND l.execution_id=p_execution_id AND l.receipt_sha256=parts[2]) THEN
     reason0:='NORMATIVE_LEDGER_REF_UNRESOLVED'; EXIT; END IF;
    IF NOT ids ? parts[1] THEN
     -- New declared producer outputs require exact material readback, before
     -- their ledger subjects can participate in the existing normative calculator.
     -- No declaration/receipt can remove the effect hold below.
     IF ctx#>'{harness,producer_binding,normative_outputs}' IS NOT NULL
       AND ctx#>'{harness,producer_binding,normative_outputs}' IS DISTINCT FROM 'null'::jsonb THEN
      producer_proof:=private.lf_harness_fact_receipt_binding_v1(
        p_execution_id,p_step_id,p_event,src.receipt_sha256,ref_text);
      producer_receipts:=producer_receipts||jsonb_build_array(producer_proof);
      IF producer_proof->>'state' IS DISTINCT FROM 'PRODUCER_MATERIAL_BOUND' THEN
       reason0:=coalesce(producer_proof->>'reason','FACT_PRODUCER_MATERIAL_UNVERIFIED');EXIT;
      END IF;
     END IF;
     ids:=ids||jsonb_build_array(parts[1]);
    END IF;
   END LOOP;
   IF reason0 IS NOT NULL THEN phase:='REJECTED';
   ELSIF st.normative_basis IS DISTINCT FROM 'CURRENT' AND
    (st.normative_basis IS DISTINCT FROM 'PINNED' OR st.effect_stage IS DISTINCT FROM false
     OR occ->>'effect_scope' IS DISTINCT FROM 'NO_EFFECT'
     OR to_regprocedure('private.lf_harness_normative_calculate_pinned_v1(text,text,jsonb,jsonb,jsonb)') IS NULL)
   THEN reason0:='NORMATIVE_PINNED_CONSUMER_UNAVAILABLE';
   ELSE
    IF st.normative_basis='PINNED' THEN
     consumer:=private.lf_harness_normative_calculate_pinned_v1(p_execution_id,st.stage,
      jsonb_build_object('operation_code',e.operation_code,'operation_revision_sha256',occ->'operation_revision_sha256',
       'lifecycle_stage',st.stage,'event_contract_ref',occ->'event_contract_ref',
       'event_contract_sha256',occ->'event_contract_sha256','event_contract_version',occ->'event_contract_version',
       'effect_scope',occ->'effect_scope','domain',occ->'domain','harness_action',p_event,
       'occurrence_schema_version',occ->'schema_version'),occ,ids);
    ELSE
    consumer:=private.lf_normative_consume_receipts_current_v1(
      jsonb_strip_nulls(jsonb_build_object('schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT',
       'operation_code',e.operation_code,'execution_id',p_execution_id,'step_id',p_step_id,
       'operation_contract_code',ctx#>>'{harness,lifecycle_contract_code}','event_code',ctx#>>'{harness,event_code}')),occ,ids);
    END IF;
    nstatus:=coalesce(consumer->>'status','UNDETERMINED'); reason0:=consumer->>'reason';
    IF consumer ? 'evidence_material' THEN
     IF consumer->>'evidence_material_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(consumer->'evidence_material') THEN
      nstatus:='UNDETERMINED'; reason0:='NORMATIVE_EVIDENCE_MATERIAL_DIGEST_MISMATCH';
     ELSE material:=consumer->'evidence_material'; END IF;
    END IF;
   END IF;
  END IF;
 END IF;
 nreason:=reason0;
 IF phase='REJECTED' THEN codes:=codes||to_jsonb(coalesce(reason0,'NORMATIVE_OCCURRENCE_REJECTED')); END IF;
 IF nstatus='VIOLATION' THEN codes:=codes||'"LIFECYCLE_NORMATIVE_VIOLATION_DIRECT"'; END IF;
 IF st.effect_stage THEN
  IF nstatus IS DISTINCT FROM 'CALCULATED_COMPLIANT' THEN
   codes:=codes||to_jsonb('LIFECYCLE_NORMATIVE_NOT_COMPLIANT_AT_EFFECT:'||coalesce(nreason,nstatus)); END IF;
  -- A sealed proposal and a calculation are not the event/producer/PEP authority.
  -- Do not enable the effect before the existing authorized producer and writer are linked.
  codes:=codes||'"LIFECYCLE_EFFECT_AUTHORITY_UNATTESTED"';
 END IF;
 decision:=CASE WHEN jsonb_array_length(codes)>0 OR structural->>'decision'='BLOCK' THEN 'BLOCK'
  ELSE coalesce(structural->>'decision','BLOCK') END;
 core:=jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1','execution_id',p_execution_id,
  'operation_code',e.operation_code,'step_id',p_step_id,'stage',st.stage,'event',p_event,'decision',decision,'codes',codes,
  'structural',jsonb_build_object('decision',structural->>'decision','receipt_sha256',structural->>'receipt_sha256'),
  'authorization_guidance',structural->'authorization_guidance',
  'stage_context',jsonb_build_object('state',ctx->>'state','code',ctx->>'code','domain',ctx->>'domain',
    'operation_revision_sha256',ctx->>'operation_revision_sha256','event',ctx->'event','harness',ctx->'harness','sha256',ctx_sha),
  'occurrence',occ,'transport',transport,
  'occurrence_binding',jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
    'phase',phase,'source_receipt_sha256',CASE WHEN phase='REUSED' THEN src.receipt_sha256 END,
    'occurrence_authority_verified',false,'fact_authority_verified',false),
  'normative_direct',jsonb_build_object('status',nstatus,'reason',nreason,
    'producer_binding_receipts',producer_receipts,
    'observations',jsonb_array_length(coalesce(consumer#>'{observation_readback,observations}','[]'::jsonb)),
    'calculation_digest',consumer#>>'{calculation,calculation_digest}','package_digest',consumer#>>'{calculation,package_digest}',
    'receipt_ids',ids,'evidence_material_sha256',CASE WHEN material IS NOT NULL THEN consumer->>'evidence_material_sha256' END,
    'evidence_registered',false,'caller_facts_used',false),
  'normative_evidence_material',material,'effect_authority',false);
 rsha:=private.lf_sha256_jsonb_v1(core);
 INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,stage,event,decision,codes,stage_context_state,
  stage_context_sha256,structural_receipt_sha256,normative_status,normative_reason,normative_calculation_digest,
  occurrence,receipt_sha256,decision_material)
 VALUES(p_execution_id,p_step_id,st.stage,coalesce(p_event,''),decision,codes,ctx->>'state',ctx_sha,
  structural->>'receipt_sha256',nstatus,nreason,consumer#>>'{calculation,calculation_digest}',occ,rsha,core);
 RETURN core||jsonb_build_object('receipt_sha256',rsha);
END $function$;
-- Materialize a successor declaration using the existing Train authority.
-- Preserve the previous contract and the effect/activation ceiling.
DO $declaration$
DECLARE old public.lf_operation_contracts%ROWTYPE; tr public.lf_operation_execution%ROWTYPE;
 step0 public.lf_operation_step_contracts%ROWTYPE; ev jsonb; complete0 jsonb;
 pre0 jsonb; post0 jsonb; pre_refs jsonb; post_refs jsonb; pre_digests jsonb; post_digests jsonb;
 not_due_pre jsonb; not_due_post jsonb; next_allowed jsonb; next_code text; decl jsonb;
 provider0 text; event0 record; producer0 regprocedure; n int; v int;
BEGIN
 SELECT e.* INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_code ~ '^[0-9]{14}_lf_harness_normative_producer_materialization_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 FOR SHARE;
 IF public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'NORMATIVE_DECLARATION_TRAIN_AUTHORITY_REQUIRED';END IF;
 SELECT resolver_id INTO STRICT provider0 FROM private.lf_evidence_resolver_registry_v1
 WHERE active AND provider='SUPABASE' AND trust_level='TRUSTED_PROVIDER_BOUND'
 AND verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST';
 SELECT c.* INTO STRICT old FROM public.lf_operation_contracts c
 WHERE c.status='ACTIVE' AND c.allowed->>'authority_ceiling'='CONTEXT_DECLARATION_ONLY'
 AND c.allowed->'sandbox_only'='true'::jsonb AND c.allowed->'production_allowed'='false'::jsonb
 AND c.allowed->'runtime_effect_enabled'='false'::jsonb AND c.allowed#>>'{lifecycle,domain}'='plataforma'
 AND jsonb_array_length(c.allowed#>'{lifecycle,events}')=1
 AND EXISTS(SELECT 1 FROM jsonb_array_elements(c.allowed#>'{lifecycle,events}') e
   WHERE e->>'producer_ref'='public.lf_execution_facts_v1(text,text)' AND e->>'harness_action'='PRODUCE'
    AND jsonb_typeof(e->'normative_outputs')='array') FOR UPDATE;
 IF EXISTS(SELECT 1 FROM public.lf_operation_execution x WHERE x.operation_code=old.operation_code)
 THEN RAISE EXCEPTION 'NORMATIVE_DECLARATION_EXECUTION_REQUIRES_REVISION_ROUTE';END IF;
 ev:=old.allowed#>'{lifecycle,events,0}';
 SELECT * INTO STRICT step0 FROM public.lf_operation_step_contracts s WHERE s.operation_code=old.operation_code
   AND s.step_id=ev->>'step_id' AND s.status='ACTIVE';
 IF step0.input_required IS DISTINCT FROM '["sealed_occurrence","operation_revision_pin","step_contract_pin"]'::jsonb
 OR step0.output_payload IS DISTINCT FROM '{"normative_fact_material":"object","effect_authority":false}'::jsonb
 OR private.lf_harness_no_effect_mode_contract_v1(old.allowed,old.blocked,false,'NO_EFFECT') IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'NORMATIVE_DECLARATION_SOURCE_CONTRACT_UNSUPPORTED';END IF;
 producer0:=to_regprocedure(ev->>'producer_ref');
 IF producer0 IS NULL OR ev->>'producer_definition_sha256' IS DISTINCT FROM
 encode(sha256(convert_to(pg_get_functiondef(producer0),'UTF8')),'hex')
 THEN RAISE EXCEPTION 'NORMATIVE_DECLARATION_PRODUCER_DRIFT';END IF;
 SELECT count(*),jsonb_agg(x.value)->0 INTO n,pre0 FROM jsonb_array_elements(ev->'normative_outputs') x
 WHERE x.value->>'resolver_id'=provider0 AND jsonb_typeof(x.value->'fact_resolver_refs')='object';
 IF n<>1 OR jsonb_array_length(ev->'normative_outputs')<>1 THEN RAISE EXCEPTION 'NORMATIVE_DECLARATION_PREIMAGE_AMBIGUOUS';END IF;
 -- Semantic fact declarations are data, not group-index dispatch.
 SELECT jsonb_object_agg(fact,'supabase://'||replace(split_part(sig,'(',1),'.','/')||'#resolved/'||fact),
        jsonb_object_agg(fact,encode(sha256(convert_to(pg_get_functiondef(to_regprocedure(sig)),'UTF8')),'hex'))
 INTO pre_refs,pre_digests FROM (VALUES
 ('contract_input_shape_valid','private.lf_harness_contract_input_shape_v1(jsonb,jsonb,jsonb)'),
 ('operation_effect_mode_contract_valid','private.lf_harness_no_effect_mode_contract_v1(jsonb,jsonb,boolean,text)'),
 ('contract_version_compatibility_valid','private.lf_harness_contract_version_transition_v1(jsonb,jsonb,jsonb)')) q(fact,sig);
 pre0:=pre0||jsonb_build_object('fact_resolver_refs',(pre0->'fact_resolver_refs')||pre_refs,
   'fact_resolver_definition_sha256',coalesce(pre0->'fact_resolver_definition_sha256','{}'::jsonb)||pre_digests);
 SELECT jsonb_object_agg(fact,'supabase://'||replace(split_part(sig,'(',1),'.','/')||'#resolved/'||fact),
        jsonb_object_agg(fact,encode(sha256(convert_to(pg_get_functiondef(to_regprocedure(sig)),'UTF8')),'hex'))
 INTO post_refs,post_digests FROM (VALUES
 ('contract_required_output_valid','private.lf_harness_required_output_v1(jsonb,jsonb)'),
 ('contract_canonical_vocabulary_and_binding_valid','private.lf_harness_contract_boundary_readback_v1(text,text,text,text)'),
 ('contract_structured_output_quality_separated','private.lf_harness_contract_boundary_readback_v1(text,text,text,text)')) q(fact,sig);
 SELECT jsonb_object_agg(k,jsonb_build_object('disposition','NOT_DUE','reason','Requires completed predecessor output and calculation'))
 INTO not_due_pre FROM jsonb_object_keys(post_refs) k;
 SELECT jsonb_object_agg(k,jsonb_build_object('disposition','NOT_DUE','reason','Typed inputs are assessed before producing output'))
 INTO not_due_post FROM jsonb_object_keys(pre_refs) k WHERE k IN ('contract_input_shape_valid','contract_version_compatibility_valid');
 ev:=ev||jsonb_build_object('normative_outputs',jsonb_build_array(pre0),'normative_applicability',not_due_pre);
 SELECT v0.event_type,v0.contract_sha256 INTO STRICT event0 FROM public.v_lf_event_contract_provenance_effective_v4 v0
 JOIN private.lf_harness_event_map_v1 em ON em.event_code=v0.event_type WHERE em.harness_event='COMPLETE' AND v0.provenance_valid;
 post0:=jsonb_build_object('output_code','CONTRACT_COMPLETION_READBACK','resolver_id',provider0,'source_action',ev->>'harness_action',
    'fact_resolver_refs',post_refs||((pre0->'fact_resolver_refs')-ARRAY['contract_input_shape_valid','contract_version_compatibility_valid']),
    'fact_resolver_definition_sha256',post_digests||(pre_digests-ARRAY['contract_input_shape_valid','contract_version_compatibility_valid']));
 complete0:=(ev-'normative_outputs'-'normative_applicability')||jsonb_build_object(
   'harness_action','COMPLETE','event_code',event0.event_type,'event_contract_sha256',event0.contract_sha256,
   'normative_outputs',jsonb_build_array(post0),'normative_applicability',not_due_post);
 v:=(old.allowed#>>'{lifecycle,version}')::int+1;
 next_code:=old.contract_code||'-r'||v::text;
 next_allowed:=jsonb_set(jsonb_set(old.allowed,'{lifecycle,events}',jsonb_build_array(ev,complete0)),'{lifecycle,version}',to_jsonb(v));
 next_allowed:=jsonb_set(next_allowed,'{lifecycle,predecessor}',jsonb_build_object('contract_code',old.contract_code,
  'contract_sha256',old.contract_sha,'version',v-1));
 decl:=jsonb_build_object('operation_code',old.operation_code,'contract_code',next_code,'contract_path',tr.target_path,
  'allowed',next_allowed,'required_before_write',old.required_before_write,'required_after_write',old.required_after_write,'blocked',old.blocked);
 UPDATE public.lf_operation_contracts c SET status='SUPERSEDED',updated_by_execution_id=tr.execution_id
 WHERE c.operation_code=old.operation_code AND c.contract_code=old.contract_code AND c.contract_sha=old.contract_sha AND c.status=old.status;
 GET DIAGNOSTICS n=ROW_COUNT;IF n<>1 THEN RAISE EXCEPTION 'NORMATIVE_DECLARATION_PREIMAGE_CHANGED';END IF;
 INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,contract_sha,allowed,
  required_before_write,required_after_write,blocked,status,created_by_execution_id)
 VALUES(old.operation_code,next_code,tr.target_path,private.lf_sha256_jsonb_v1(decl),next_allowed,
  old.required_before_write,old.required_after_write,old.blocked,'ACTIVE',tr.execution_id);
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_contracts c WHERE c.operation_code=old.operation_code
   AND c.contract_code=old.contract_code AND c.status='SUPERSEDED' AND c.allowed=old.allowed AND c.contract_sha=old.contract_sha)
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_contracts c WHERE c.operation_code=old.operation_code
   AND c.contract_code=next_code AND c.status='ACTIVE' AND c.allowed=next_allowed AND c.contract_sha=private.lf_sha256_jsonb_v1(decl))
 THEN RAISE EXCEPTION 'NORMATIVE_DECLARATION_READBACK_FAILED';END IF;
 -- Structural proof only. The real continuation decision remains an
 -- execution-scoped producer input, never an invented migration verdict.
 IF old.contract_sha IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_object(
    'operation_code',old.operation_code,'contract_code',old.contract_code,'contract_path',old.contract_path,'allowed',old.allowed,
    'required_before_write',old.required_before_write,'required_after_write',old.required_after_write,'blocked',old.blocked))
 THEN RAISE EXCEPTION 'NORMATIVE_DECLARATION_PREDECESSOR_DIGEST_DRIFT';END IF;
 RAISE NOTICE 'NORMATIVE_DECLARATION_SUCCESSOR_CANDIDATE events=% effect_authority=false',jsonb_array_length(next_allowed#>'{lifecycle,events}');
END $declaration$;

-- The rule package owns applicability. Provider registry rows are shared,
-- not per-operation credentials. A shared action selector matches any operation
-- with the same attested event contract, stage, domain and effect scope.
DO $successor$
DECLARE
 prior plataforma.nucleo_regla_versiones%ROWTYPE;
 ref0 text; resolver0 text; moments0 jsonb; g jsonb; fact0 text; groups0 jsonb:='[]'::jsonb;
 moment0 jsonb; refs0 jsonb; group_moments0 jsonb; gaps0 jsonb:='[]'::jsonb;
 ref_digest0 text; ref_parts0 text[]; candidates0 int; resolved0 int; group_gap0 boolean;
 due0 int; not_due0 int; explicit0 jsonb; disposition0 text;
 m jsonb; trial jsonb; proposal jsonb; v int; verdict jsonb; digest0 text; tests jsonb;
BEGIN
 SELECT * INTO STRICT prior FROM plataforma.nucleo_regla_versiones
 WHERE regla='VERSIONED_CONTRACT_BOUNDARY' AND estado='PUBLICADA' AND vigente_hasta IS NULL FOR SHARE;
 IF prior.ficha#>>'{aplicabilidad,binding_state}'='BOUND' THEN RETURN; END IF;
 SELECT resolver_id INTO STRICT resolver0 FROM private.lf_evidence_resolver_registry_v1
 WHERE active AND provider='SUPABASE' AND trust_level='TRUSTED_PROVIDER_BOUND'
 AND verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST';
 -- Positive declarations are the sole source of bindings and moments.
 -- Missing applicability is unresolved, never silently NOT_DUE. Derive the
 -- required fact denominator from the rule itself, not a list of groups.
 SELECT jsonb_agg(DISTINCT jsonb_build_object('context',jsonb_build_object(
   'selector_kind','SHARED_EVENT_ACTION_CONTRACT','domain',c.allowed#>>'{lifecycle,domain}',
   'harness_action',em.harness_event,'lifecycle_stage',st.stage,
   'occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
   'event_contract_ref','supabase://private/lf_event_type_contracts_v2/'||v0.event_type,
   'event_contract_sha256',v0.contract_sha256,'effect_scope','NO_EFFECT'),
   'outputs',ev->'normative_outputs','applicability',ev->'normative_applicability','producer_ref',ev->>'producer_ref',
   'producer_digest',ev->>'producer_definition_sha256')) INTO moments0
 FROM public.lf_operation_contracts c
 CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(c.allowed#>'{lifecycle,events}')='array'
   THEN c.allowed#>'{lifecycle,events}' ELSE '[]'::jsonb END) q(ev)
 JOIN public.lf_operation_step_contracts sc ON sc.operation_code=c.operation_code
   AND sc.step_id=ev->>'step_id' AND sc.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
 JOIN private.lf_lifecycle_stages_v1 st ON st.stage=private.lf_step_stage_v1(c.operation_code,sc.step_id)
 JOIN private.lf_harness_event_map_v1 em ON em.event_code=ev->>'event_code'
   AND em.harness_event=ev->>'harness_action'
 JOIN public.v_lf_event_contract_provenance_effective_v4 v0 ON v0.event_type=em.event_code
   AND v0.contract_sha256=ev->>'event_contract_sha256' AND v0.provenance_valid
 JOIN pg_proc producer ON producer.oid=to_regprocedure(ev->>'producer_ref') AND producer.prokind='f'
 WHERE c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO') AND NOT st.effect_stage
 AND st.normative_basis IN ('PINNED','CURRENT') AND c.allowed#>>'{lifecycle,domain}'='plataforma'
 AND c.allowed->'sandbox_only'='true'::jsonb AND c.allowed->'production_allowed'='false'::jsonb
 AND c.allowed->'runtime_effect_enabled'='false'::jsonb
 AND ev->>'producer_definition_sha256'=encode(sha256(convert_to(pg_get_functiondef(producer.oid),'UTF8')),'hex')
 AND jsonb_typeof(ev->'normative_outputs')='array'
 AND EXISTS(SELECT 1 FROM jsonb_array_elements(ev->'normative_outputs') d WHERE d->>'resolver_id'=resolver0);
 IF moments0 IS NULL THEN RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL='No qualified declaration'; END IF;
 FOR g IN SELECT value FROM jsonb_array_elements(prior.ficha#>'{aplicabilidad,groups}') LOOP
  refs0:='{}'::jsonb; group_moments0:='[]'::jsonb; group_gap0:=false;
  FOR moment0 IN SELECT value FROM jsonb_array_elements(moments0) LOOP
   due0:=0;not_due0:=0;
   FOR fact0 IN SELECT value FROM jsonb_array_elements_text(g->'required_facts') LOOP
    SELECT count(*),min(d->'fact_resolver_refs'->>fact0),min(d->'fact_resolver_definition_sha256'->>fact0)
      INTO candidates0,ref0,ref_digest0
    FROM jsonb_array_elements(moment0->'outputs') d
    WHERE d->>'resolver_id'=resolver0 AND jsonb_typeof(d->'fact_resolver_refs'->fact0)='string';
    explicit0:=moment0->'applicability'->fact0;
    IF candidates0=0 AND explicit0->>'disposition'='NOT_DUE'
      AND jsonb_typeof(explicit0->'reason')='string' AND nullif(btrim(explicit0->>'reason'),'') IS NOT NULL THEN
      not_due0:=not_due0+1;CONTINUE;
    END IF;
    IF explicit0 IS NOT NULL AND explicit0->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE' THEN
      group_gap0:=true;gaps0:=gaps0||jsonb_build_array(jsonb_build_object('condition_path',g->'condition_path',
        'fact',fact0,'context',moment0->'context','reason','CONFLICTING_APPLICABILITY_DECLARATION'));CONTINUE;
    END IF;
    ref_parts0:=regexp_match(coalesce(ref0,''),'^supabase://([a-z_][a-z0-9_]*)/([a-z_][a-z0-9_]*)#resolved/([a-zA-Z0-9_]+)$');
    resolved0:=0;
    IF candidates0=1 AND ref_parts0 IS NOT NULL AND ref_parts0[3]=fact0 THEN
     SELECT count(*) INTO resolved0 FROM pg_proc f JOIN pg_namespace ns ON ns.oid=f.pronamespace
     WHERE f.prokind='f' AND ns.nspname=ref_parts0[1] AND f.proname=ref_parts0[2]
       AND encode(sha256(convert_to(pg_get_functiondef(f.oid),'UTF8')),'hex')=
          coalesce(ref_digest0,CASE WHEN f.oid=to_regprocedure(moment0->>'producer_ref')
                                   THEN moment0->>'producer_digest' END);
    END IF;
    IF candidates0<>1 OR resolved0<>1 OR (refs0 ? fact0 AND refs0->>fact0 IS DISTINCT FROM ref0) THEN
     group_gap0:=true;
     gaps0:=gaps0||jsonb_build_array(jsonb_build_object('condition_path',g->'condition_path','fact',fact0,
       'context',moment0->'context','declared_candidates',candidates0,'verified_resolvers',resolved0,
       'reason',CASE WHEN candidates0=0 THEN 'DECLARATION_OR_APPLICABILITY_MISSING'
        WHEN candidates0<>1 THEN 'DECLARATION_AMBIGUOUS' WHEN resolved0<>1 THEN 'RESOLVER_DEFINITION_UNVERIFIED'
        ELSE 'CROSS_CONTEXT_MAPPING_CONFLICT' END));
    ELSE refs0:=refs0||jsonb_build_object(fact0,ref0);due0:=due0+1;
    END IF;
   END LOOP;
   disposition0:=CASE WHEN due0=jsonb_array_length(g->'required_facts') THEN 'APPLICABLE_DUE'
    WHEN not_due0=jsonb_array_length(g->'required_facts') THEN 'NOT_DUE' END;
   IF disposition0 IS NULL THEN group_gap0:=true;
    gaps0:=gaps0||jsonb_build_array(jsonb_build_object('condition_path',g->'condition_path',
     'context',moment0->'context','reason','GROUP_APPLICABILITY_UNRESOLVED','due_facts',due0,'not_due_facts',not_due0));
   ELSE group_moments0:=group_moments0||jsonb_build_array(jsonb_build_object('context',moment0->'context','disposition',disposition0));END IF;
  END LOOP;
  IF NOT group_gap0 AND (SELECT count(*) FROM jsonb_object_keys(refs0))<>jsonb_array_length(g->'required_facts') THEN
   group_gap0:=true;gaps0:=gaps0||jsonb_build_array(jsonb_build_object('condition_path',g->'condition_path',
    'reason','NO_POSITIVE_PRODUCER_FOR_REQUIRED_FACT'));
  END IF;
  IF NOT group_gap0 THEN
   groups0:=groups0||jsonb_build_array(g||jsonb_build_object('moments',
     (SELECT jsonb_agg(DISTINCT x.value) FROM jsonb_array_elements(group_moments0) x),'fact_resolver_refs',refs0));
  END IF;
 END LOOP;
 IF jsonb_array_length(gaps0)>0 THEN
  RAISE EXCEPTION 'NORMATIVE_FACT_BINDING_INCOMPLETE' USING DETAIL=jsonb_build_object(
    'required_groups',jsonb_array_length(prior.ficha#>'{aplicabilidad,groups}'),
    'positively_declared_groups',jsonb_array_length(groups0),'gaps',gaps0,'effect_authority',false)::text;
 END IF;
 RAISE NOTICE 'NORMATIVE_FACT_BINDING_CANDIDATE groups=% required=% effect_authority=false',jsonb_array_length(groups0),jsonb_array_length(prior.ficha#>'{aplicabilidad,groups}');
 m:=(prior.ficha->'aplicabilidad')||jsonb_build_object('binding_state','BOUND','groups',groups0);
 SELECT jsonb_agg(jsonb_build_object('casuistica',t.casuistica,'entrada',t.entrada,'esperado',t.esperado) ORDER BY t.n)
 INTO tests FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=prior.regla AND t.version=prior.version;
 proposal:=prior.ficha||jsonb_build_object('origen',jsonb_build_object('tipo','MIGRACION',
   'ref','lf_harness_normative_producer_materialization_v1','solicitante',prior.ficha->>'dueno'),'tipo','CAMBIO','aplicabilidad',m,'pruebas',tests);
 SELECT version INTO v FROM plataforma.nucleo_regla_versiones
  WHERE regla=prior.regla AND estado='CANDIDATA' AND ficha=proposal-'pruebas';
 IF v IS NULL THEN
  trial:=plataforma.nucleo_regla_proponer_v1(proposal,true);
  IF trial->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN
   RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED' USING DETAIL=coalesce((SELECT jsonb_agg(x)::text FROM jsonb_array_elements(trial->'controles') x WHERE x->>'ok'='false'),trial->>'resultado','UNDETERMINED');
  END IF;
  v:=(trial->>'version')::int;
 END IF;
 digest0:=plataforma.nucleo_hash_paquete_v1(prior.regla,v);
 -- Expose the exact normative package only when its competent review is absent.
 -- This is review material, not a judgment or a promotion authorization.
 IF NOT EXISTS (SELECT 1 FROM plataforma.nucleo_juicios j
    WHERE j.regla=prior.regla AND j.version=v AND j.hash_evaluado=digest0) THEN
  RAISE NOTICE 'NORMATIVE_SUCCESSOR_REVIEW_PACKAGE %',jsonb_build_object(
    'rule',prior.regla,'version',v,'package_digest',digest0,
    'ficha',(SELECT x.ficha FROM plataforma.nucleo_regla_versiones x WHERE x.regla=prior.regla AND x.version=v),
    'tests',tests,'rubric',(SELECT jsonb_agg(jsonb_build_object('codigo',r.codigo,'dimension',r.dimension,'criterio',r.criterio) ORDER BY r.codigo)
      FROM plataforma.nucleo_rubrica r WHERE r.estado='ACTIVO'),
    'review_state','PENDING','effect_authority',false);
 END IF;
 -- Only the canonical evaluation may promote. No copied judgment, automatic
 -- human decision, self-issued receipt or edit of a published version.
 -- Contextual judgment of the exact candidate observed in terminal PASE.
 -- The reviewed preimage is evidence, not a new rule or a reusable PASS.
 -- Reconstruct only the event digest from its exact reviewed canonical snapshot.
 -- Any package/rubric drift is rejected by the existing canonical hash check.
 IF NOT EXISTS (SELECT 1 FROM plataforma.nucleo_juicios j
    WHERE j.regla=prior.regla AND j.version=v AND j.hash_evaluado=digest0) THEN
  PERFORM plataforma.nucleo_juicio_registrar_v1(jsonb_build_object(
    'regla',prior.regla,'hash_evaluado',CASE WHEN
      jsonb_build_object(
        'ficha',(SELECT x.ficha FROM plataforma.nucleo_regla_versiones x WHERE x.regla=prior.regla AND x.version=v),
        'tests',(SELECT jsonb_agg(jsonb_build_object('casuistica',t.casuistica,'entrada',t.entrada,'esperado',t.esperado) ORDER BY t.n)
          FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=prior.regla AND t.version=v),
        'rubric',(SELECT jsonb_agg(jsonb_build_object('codigo',r.codigo,'dimension',r.dimension,'criterio',r.criterio) ORDER BY r.codigo)
          FROM plataforma.nucleo_rubrica r WHERE r.estado='ACTIVO'))
      =replace($reviewed${"ficha":{"modo":"FIJA","tipo":"CAMBIO","clase":"TRANSVERSAL","clave":"versioned_contract_boundary","dueno":"LF_GOVERNANCE","codigo":"VERSIONED_CONTRACT_BOUNDARY","efecto":"BLOQUEAR","origen":{"ref":"lf_harness_normative_producer_materialization_v1","tipo":"MIGRACION","solicitante":"LF_GOVERNANCE"},"titulo":"Contratos versionados y validación antes de efectos","alcance":"GLOBAL","familia":"API_DATA_CONTRACT","impacto":"IMPLEMENTAR","autoridad":"POL-LF-CONSTRUCTION-SAFEGUARDS","condicion":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"operation_effect_mode_contract_valid"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"execution_pinned_required_contract_preserved"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"contract_structured_output_quality_separated"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"contract_canonical_vocabulary_and_binding_valid"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"contract_version_compatibility_valid"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"contract_required_output_valid"}},"izq":{"op":"!=","der":{"lit":true},"izq":{"hecho":"contract_input_shape_valid"}}}}}}}},"naturaleza":"CONDUCTA","plazo_dias":0,"descripcion":"Validar forma completa, campos requeridos y tipos antes de inspeccionar contenido o producir efectos. Rechazar campos obligatorios ausentes o vacíos con código claro, sin defaults inventados. Validar salida y abortar recorridos recursivos ante estructura inválida. Un cambio incompatible requiere versión nueva; conservar contrato anterior. Fuente: A1, B26; EKB LF-NUCLEO-CONDITION-AS-STRING-BYPASS-20261120-001. Validar tipos y valores desde catálogo canónico, sin inventar enums, contratos de eventos ni valores de estado; mantener los vocabularios de productor y consumidor compatibles. Un binding ausente o inválido no habilita efectos. Para salidas gobernadas, aplicar schema y validación posterior según contrato; transporte exitoso o contenido no vacío no acredita calidad. Referencias: ARC-001, SQL-008, GOV-023, PRV-PROFILE-QP-VERDICT-CONSISTENCY-002. Homologación de obligación existente, exigible desde publicación; no acredita consumo. Los pasos y políticas requeridos se resuelven desde el snapshot fijado a la ejecución y su contrato, no se agregan retroactivamente; una revisión incompatible requiere sucesora gobernada. Diferenciar contrato de lectura sin mutación, prueba y efecto material; no inventar checkpoint ni destino. Referencias: GOV-POLICY-SNAPSHOT-INSERT-TIME-001, LF-PE10-C4-SNAPSHOT-STEPSET-NO-RETROACTIVE-POSTMERGE-20261013-001, POL-LF-POLICY-CONSUMPTION; A1/B26.","aplicabilidad":{"groups":[{"moments":[{"context":{"domain":"plataforma","effect_scope":"NO_EFFECT","selector_kind":"SHARED_EVENT_ACTION_CONTRACT","harness_action":"COMPLETE","lifecycle_stage":"E4","event_contract_ref":"supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE","event_contract_sha256":"@REVIEWED_EVENT_DIGEST@","occurrence_schema_version":"LF_HARNESS_OCCURRENCE_BINDING_V1"},"disposition":"NOT_DUE"},{"context":{"domain":"plataforma","effect_scope":"NO_EFFECT","selector_kind":"SHARED_EVENT_ACTION_CONTRACT","harness_action":"PRODUCE","lifecycle_stage":"E4","event_contract_ref":"supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE","event_contract_sha256":"@REVIEWED_EVENT_DIGEST@","occurrence_schema_version":"LF_HARNESS_OCCURRENCE_BINDING_V1"},"disposition":"APPLICABLE_DUE"}],"requirements":[{"fact_code":"contract_input_shape_valid","value_type":"boolean","when_due_semantic":"antes de procesar o producir efecto"}],"condition_path":["izq","izq","izq","izq","izq","izq"],"required_facts":["contract_input_shape_valid"],"fact_resolver_refs":{"contract_input_shape_valid":"supabase://private/lf_harness_contract_input_shape_v1#resolved/contract_input_shape_valid"}},{"moments":[{"context":{"domain":"plataforma","effect_scope":"NO_EFFECT","selector_kind":"SHARED_EVENT_ACTION_CONTRACT","harness_action":"COMPLETE","lifecycle_stage":"E4","event_contract_ref":"supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE","event_contract_sha256":"@REVIEWED_EVENT_DIGEST@","occurrence_schema_version":"LF_HARNESS_OCCURRENCE_BINDING_V1"},"disposition":"APPLICABLE_DUE"},{"context":{"domain":"plataforma","effect_scope":"NO_EFFECT","selector_kind":"SHARED_EVENT_ACTION_CONTRACT","harness_action":"PRODUCE","lifecycle_stage":"E4","event_contract_ref":"supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE","event_contract_sha256":"@REVIEWED_EVENT_DIGEST@","occurrence_schema_version":"LF_HARNESS_OCCURRENCE_BINDING_V1"},"disposition":"NOT_DUE"}],"requirements":[{"fact_code":"contract_required_output_valid","value_type":"boolean","when_due_semantic":"al validar salida"}],"condition_path":["izq","izq","izq","izq","izq","der"],"required_facts":["contract_required_output_valid"],"fact_resolver_refs":{"contract_required_output_valid":"supabase://private/lf_harness_required_output_v1#resolved/contract_required_output_valid"}},{"moments":[{"context":{"domain":"plataforma","effect_scope":"NO_EFFECT","selector_kind":"SHARED_EVENT_ACTION_CONTRACT","harness_action":"COMPLETE","lifecycle_stage":"E4","event_contract_ref":"supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE","event_contract_sha256":"@REVIEWED_EVENT_DIGEST@","occurrence_schema_version":"LF_HARNESS_OCCURRENCE_BINDING_V1"},"disposition":"NOT_DUE"},{"context":{"domain":"plataforma","effect_scope":"NO_EFFECT","selector_kind":"SHARED_EVENT_ACTION_CONTRACT","harness_action":"PRODUCE","lifecycle_stage":"E4","event_contract_ref":"supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE","event_contract_sha256":"@REVIEWED_EVENT_DIGEST@","occurrence_schema_version":"LF_HARNESS_OCCURRENCE_BINDING_V1"},"disposition":"APPLICABLE_DUE"}],"requirements":[{"fact_code":"contract_version_compatibility_valid","value_type":"boolean","when_due_semantic":"al cambiar versión"}],"condition_path":["izq","izq","izq","izq","der"],"required_facts":["contract_version_compatibility_valid"],"fact_resolver_refs":{"contract_version_compatibility_valid":"supabase://private/lf_harness_contract_version_transition_v1#resolved/contract_version_compatibility_valid"}},{"moments":[{"context":{"domain":"plataforma","effect_scope":"NO_EFFECT","selector_kind":"SHARED_EVENT_ACTION_CONTRACT","harness_action":"COMPLETE","lifecycle_stage":"E4","event_contract_ref":"supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE","event_contract_sha256":"@REVIEWED_EVENT_DIGEST@","occurrence_schema_version":"LF_HARNESS_OCCURRENCE_BINDING_V1"},"disposition":"APPLICABLE_DUE"},{"context":{"domain":"plataforma","effect_scope":"NO_EFFECT","selector_kind":"SHARED_EVENT_ACTION_CONTRACT","harness_action":"PRODUCE","lifecycle_stage":"E4","event_contract_ref":"supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE","event_contract_sha256":"@REVIEWED_EVENT_DIGEST@","occurrence_schema_version":"LF_HARNESS_OCCURRENCE_BINDING_V1"},"disposition":"NOT_DUE"}],"requirements":[{"fact_code":"contract_canonical_vocabulary_and_binding_valid","value_type":"boolean","when_due_semantic":"al resolver tipos, estado o binding"}],"condition_path":["izq","izq","izq","der"],"required_facts":["contract_canonical_vocabulary_and_binding_valid"],"fact_resolver_refs":{"contract_canonical_vocabulary_and_binding_valid":"supabase://private/lf_harness_contract_boundary_readback_v1#resolved/contract_canonical_vocabulary_and_binding_valid"}},{"moments":[{"context":{"domain":"plataforma","effect_scope":"NO_EFFECT","selector_kind":"SHARED_EVENT_ACTION_CONTRACT","harness_action":"COMPLETE","lifecycle_stage":"E4","event_contract_ref":"supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE","event_contract_sha256":"@REVIEWED_EVENT_DIGEST@","occurrence_schema_version":"LF_HARNESS_OCCURRENCE_BINDING_V1"},"disposition":"APPLICABLE_DUE"},{"context":{"domain":"plataforma","effect_scope":"NO_EFFECT","selector_kind":"SHARED_EVENT_ACTION_CONTRACT","harness_action":"PRODUCE","lifecycle_stage":"E4","event_contract_ref":"supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE","event_contract_sha256":"@REVIEWED_EVENT_DIGEST@","occurrence_schema_version":"LF_HARNESS_OCCURRENCE_BINDING_V1"},"disposition":"NOT_DUE"}],"requirements":[{"fact_code":"contract_structured_output_quality_separated","value_type":"boolean","when_due_semantic":"al interpretar salida gobernada"}],"condition_path":["izq","izq","der"],"required_facts":["contract_structured_output_quality_separated"],"fact_resolver_refs":{"contract_structured_output_quality_separated":"supabase://private/lf_harness_contract_boundary_readback_v1#resolved/contract_structured_output_quality_separated"}},{"moments":[{"context":{"domain":"plataforma","effect_scope":"NO_EFFECT","selector_kind":"SHARED_EVENT_ACTION_CONTRACT","harness_action":"COMPLETE","lifecycle_stage":"E4","event_contract_ref":"supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE","event_contract_sha256":"@REVIEWED_EVENT_DIGEST@","occurrence_schema_version":"LF_HARNESS_OCCURRENCE_BINDING_V1"},"disposition":"APPLICABLE_DUE"},{"context":{"domain":"plataforma","effect_scope":"NO_EFFECT","selector_kind":"SHARED_EVENT_ACTION_CONTRACT","harness_action":"PRODUCE","lifecycle_stage":"E4","event_contract_ref":"supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE","event_contract_sha256":"@REVIEWED_EVENT_DIGEST@","occurrence_schema_version":"LF_HARNESS_OCCURRENCE_BINDING_V1"},"disposition":"APPLICABLE_DUE"}],"requirements":[{"fact_code":"execution_pinned_required_contract_preserved","value_type":"boolean","when_due_semantic":"al continuar ejecución o revisar contrato"}],"condition_path":["izq","der"],"required_facts":["execution_pinned_required_contract_preserved"],"fact_resolver_refs":{"execution_pinned_required_contract_preserved":"supabase://public/lf_execution_facts_v1#resolved/execution_pinned_required_contract_preserved"}},{"moments":[{"context":{"domain":"plataforma","effect_scope":"NO_EFFECT","selector_kind":"SHARED_EVENT_ACTION_CONTRACT","harness_action":"COMPLETE","lifecycle_stage":"E4","event_contract_ref":"supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE","event_contract_sha256":"@REVIEWED_EVENT_DIGEST@","occurrence_schema_version":"LF_HARNESS_OCCURRENCE_BINDING_V1"},"disposition":"APPLICABLE_DUE"},{"context":{"domain":"plataforma","effect_scope":"NO_EFFECT","selector_kind":"SHARED_EVENT_ACTION_CONTRACT","harness_action":"PRODUCE","lifecycle_stage":"E4","event_contract_ref":"supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE","event_contract_sha256":"@REVIEWED_EVENT_DIGEST@","occurrence_schema_version":"LF_HARNESS_OCCURRENCE_BINDING_V1"},"disposition":"APPLICABLE_DUE"}],"requirements":[{"fact_code":"operation_effect_mode_contract_valid","value_type":"boolean","when_due_semantic":"al clasificar lectura, prueba o efecto"}],"condition_path":["der"],"required_facts":["operation_effect_mode_contract_valid"],"fact_resolver_refs":{"operation_effect_mode_contract_valid":"supabase://private/lf_harness_no_effect_mode_contract_v1#resolved/operation_effect_mode_contract_valid"}}],"binding_state":"BOUND","schema_version":"NUCLEO_APPLICABILITY_V1","scope_semantic":"Admisión, salida, cambio de contrato o transición de ejecución."}},"tests":[{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":true,"contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":true},"esperado":false,"casuistica":"NO_SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":false,"contract_required_output_valid":true,"contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":true},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":null,"contract_required_output_valid":true,"contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":true},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":"true","contract_required_output_valid":true,"contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":true},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":false,"contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":true},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":null,"contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":true},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":"true","contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":true},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":true,"contract_version_compatibility_valid":false,"operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":true},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":true,"contract_version_compatibility_valid":null,"operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":true},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":true,"contract_version_compatibility_valid":"true","operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":true},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":true,"contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":false},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":true,"contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":null},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":true,"contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":"true"},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":true,"contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":false,"execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":true},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":true,"contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":null,"execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":true},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":true,"contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":"true","execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":true},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":true,"contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":false,"contract_canonical_vocabulary_and_binding_valid":true},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":true,"contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":null,"contract_canonical_vocabulary_and_binding_valid":true},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":true,"contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":true,"contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":"true","contract_canonical_vocabulary_and_binding_valid":true},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":true,"contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":false,"contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":true},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":true,"contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":null,"contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":true},"esperado":true,"casuistica":"SE_CUMPLE"},{"entrada":{"contract_input_shape_valid":true,"contract_required_output_valid":true,"contract_version_compatibility_valid":true,"operation_effect_mode_contract_valid":"true","contract_structured_output_quality_separated":true,"execution_pinned_required_contract_preserved":true,"contract_canonical_vocabulary_and_binding_valid":true},"esperado":true,"casuistica":"SE_CUMPLE"}],"rubric":[{"codigo":"CAL_ACCIONABLE","criterio":"Dice qué ocurre cuando se cumple: efecto observable para el usuario o el sistema","dimension":"CALIDAD"},{"codigo":"CAL_ALCANCE","criterio":"El alcance declarado corresponde a dónde debe aplicar según el texto","dimension":"CALIDAD"},{"codigo":"CAL_CLARIDAD","criterio":"El título y la descripción se entienden sin contexto adicional","dimension":"CALIDAD"},{"codigo":"COH_EFECTO","criterio":"El efecto declarado coincide con lo que el texto dice que ocurre","dimension":"COHERENCIA"},{"codigo":"COH_TEXTO_CONDICION","criterio":"La condición expresa exactamente lo que dice el texto, sin más ni menos","dimension":"COHERENCIA"},{"codigo":"SEM_NO_CONTRADICE","criterio":"No contradice otra regla vigente del mismo alcance o de sus ancestros","dimension":"SEMANTICA"},{"codigo":"SEM_NO_DUPLICA","criterio":"No repite por significado otra regla vigente o candidata, aunque esté escrita distinto","dimension":"SEMANTICA"}]}$reviewed$,'@REVIEWED_EVENT_DIGEST@',
        (SELECT e.contract_sha256 FROM public.v_lf_event_contract_provenance_effective_v4 e
         WHERE e.provenance_valid AND e.event_type=e.contract_snapshot->>'event_type'
           AND e.contract_snapshot=$snapshot${"active":true,"rationale":"Observed before architecture v2 event-contract cutover","event_type":"STEP_EVIDENCE","contract_mode":"OPERATIONAL","contract_version":1,"governance_state":"BASELINE_V2_FROZEN","allowed_evidence_schemas":["operational-event/v2"]}$snapshot$::jsonb))::jsonb
      THEN digest0 ELSE NULL END,
    'veredicto','PASS','juez','GPT-6.2','modo','CONTEXTO_ACTUAL',
    'revisor_es_productor',true,'llamadas_modelo',0,
    'evidencia_ref','supabase/migrations/20261214053500_lf_harness_normative_producer_materialization_v1.sql#contextual-judgment',
    'puntajes',$scores${"CAL_ACCIONABLE":{"puntaje":1,"observacion":"BLOQUEAR se conserva; siete hechos booleanos y 22 casos establecen resultados observables. La prueba de ejecución es separada."},"CAL_ALCANCE":{"puntaje":1,"observacion":"GLOBAL conserva la obligación; la vinculación positiva se restringe a E4 PRODUCE/COMPLETE, plataforma, NO_EFFECT. Contextos no declarados quedan indeterminados, no excluidos ni autorizados."},"CAL_CLARIDAD":{"puntaje":1,"observacion":"Título, descripción, grupos y momentos distinguen entrada, salida, compatibilidad, vocabulario, calidad separada, pin y modo de efecto."},"COH_EFECTO":{"puntaje":1,"observacion":"Condición OR de hechos distintos de true y efecto BLOQUEAR conservados; no habilita mutación ni convierte evidencia de transporte en calidad."},"COH_TEXTO_CONDICION":{"puntaje":1,"observacion":"AST y 22 casos conservados; entrada y versión en PRODUCE, salida y binding/calidad separada en COMPLETE, pin y modo en ambos. Declaraciones no debidas explícitas."},"SEM_NO_CONTRADICE":{"puntaje":1,"observacion":"STAGE_APPROPRIATE_GENERIC_CONTRACT exige autoridad por etapa; NO_EFFECT no amplía autoridad. GROUNDED_JUDGMENT_EVIDENCE separa revisión de procedencia y ejecución."},"SEM_NO_DUPLICA":{"puntaje":1,"observacion":"Sucesora de la misma identidad; ORDERED_IDEMPOTENT_CALLBACK trata transporte asíncrono y SQL_EFFECT_SINGLE_INVOCATION cardinalidad de efectos, no este límite contractual."}}$scores$::jsonb));
 END IF;
 verdict:=plataforma.nucleo_regla_promover_v1(prior.regla,NULL);
 IF verdict->>'resultado' IS DISTINCT FROM 'PROMOVIDA_AUTO' THEN
  RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED'
   USING DETAIL=jsonb_build_object('package',digest0,'groups',jsonb_array_length(groups0),
    'decision',verdict->'decision','result',verdict->'resultado','reasons',verdict->'motivos')::text;
 END IF;
END $successor$;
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
