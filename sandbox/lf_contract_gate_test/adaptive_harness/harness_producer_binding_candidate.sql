-- Candidate exact-body extension of the existing stage context reader.
-- Materialized only in the isolated PG17 checkout; not an installed function or authority grant.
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


-- D03/D04: consume only an exact, sealed PREPARED occurrence and a provider-bound
-- ledger reference. The event declaration supplies the output/resolver mapping.
-- This establishes material binding, not PEP authentication or effect permission.
CREATE FUNCTION private.lf_harness_fact_receipt_binding_v1(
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

-- Existing transition consumer, exact current preimage plus producer material readback.
-- Candidate only: the original effect hold, occurrence authentication, and grants are unchanged.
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
   ELSIF st.normative_basis IS DISTINCT FROM 'CURRENT' THEN reason0:='NORMATIVE_PINNED_CONSUMER_UNAVAILABLE';
   ELSE
    consumer:=private.lf_normative_consume_receipts_current_v1(
      jsonb_strip_nulls(jsonb_build_object('schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT',
       'operation_code',e.operation_code,'execution_id',p_execution_id,'step_id',p_step_id,
       'operation_contract_code',ctx#>>'{harness,lifecycle_contract_code}','event_code',ctx#>>'{harness,event_code}')),occ,ids);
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


-- Candidate readback at the existing SANDBOX_CONSTRUCTION pre-reservation seam.
-- The operation policy is resolved from the exact execution and pinned contract.
-- This is contract applicability, not a new permission or replacement of the
-- canonical entry guard, writer identity, producer/ledger or normative decision.
CREATE FUNCTION private.lf_harness_sandbox_contract_binding_v1(
 p_execution_id text,p_contract_code text,p_contract_sha text,p_policy_sha text,
 p_target_code text,p_action text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $binding$
DECLARE e public.lf_operation_execution%ROWTYPE; c public.lf_operation_contracts%ROWTYPE;
 policy jsonb; target jsonb; action0 jsonb; matches int; reason0 text;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.status IS DISTINCT FROM 'IN_PROGRESS' THEN
  reason0:='BLOCKED_SANDBOX_EXECUTION_NOT_ACTIVE';
 ELSIF coalesce(p_contract_sha,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_policy_sha,'') !~ '^[0-9a-f]{64}$' THEN
  reason0:='BLOCKED_SANDBOX_CONTRACT_PIN_INVALID';
 ELSE
  SELECT count(*) INTO matches FROM public.lf_operation_contracts x
   WHERE x.operation_code=e.operation_code AND x.status='ACTIVE_ENFORCEMENT'
   AND x.allowed ? 'sandbox_construction';
  IF matches=0 THEN
   -- Missing seed is a governed predecessor obligation, not permission to write.
   RETURN jsonb_build_object('state','SEED_REQUIRED','code','CONTRACT_SEED_BEFORE_CONSUMER',
     'execution_id',p_execution_id,'operation_code',e.operation_code,
     'contract_code',p_contract_code,'contract_sha256',p_contract_sha,
     'policy_sha256',p_policy_sha,'target_code',p_target_code,'action',p_action,
     'required_count',1,'actual_count',0,'scope','SANDBOX_ONLY',
     'required_action','ACTUALIZACION_DB_LF','transport','MIGRATION_VIA_MERGE_TRAIN',
     'prevention_rule','GOVERNED_DB_MATERIALIZATION_REQUIRED',
     'migration_required',true,'migration_idempotent_required',true,
     'source_only_sufficient',false,'consumer_allowed',false,
     'verify_readback_before_consumer',true,'effect_authority',false,
     'production_write_allowed',false);
  ELSIF matches<>1 THEN
   reason0:='BLOCKED_SANDBOX_EFFECT_CONTRACT_NOT_UNIQUE';
  ELSE
   SELECT * INTO c FROM public.lf_operation_contracts x WHERE x.operation_code=e.operation_code
    AND x.status='ACTIVE_ENFORCEMENT' AND x.allowed ? 'sandbox_construction';
   policy:=c.allowed->'sandbox_construction';
   IF c.contract_code IS DISTINCT FROM p_contract_code OR c.contract_sha IS DISTINCT FROM p_contract_sha
    OR private.lf_sha256_jsonb_v1(policy) IS DISTINCT FROM p_policy_sha THEN
    reason0:='BLOCKED_SANDBOX_CONTRACT_PIN_DRIFT';
   ELSIF c.allowed->'sandbox_only' IS DISTINCT FROM 'true'::jsonb
    OR c.allowed->'production_allowed' IS DISTINCT FROM 'false'::jsonb
    OR c.allowed->'runtime_effect_enabled' IS DISTINCT FROM 'true'::jsonb THEN
    reason0:='BLOCKED_SANDBOX_SCOPED_WRITE_NOT_DECLARED';
   ELSIF jsonb_typeof(policy->'targets') IS DISTINCT FROM 'array'
    OR nullif(btrim(policy->>'domain_code'),'') IS NULL THEN
    reason0:='BLOCKED_SANDBOX_TARGET_POLICY_INVALID';
   ELSE
    SELECT count(*),jsonb_agg(x)->0 INTO matches,target
     FROM jsonb_array_elements(policy->'targets') x WHERE x->>'code'=p_target_code;
    action0:=target->'actions'->p_action;
    IF matches<>1 OR jsonb_typeof(action0) IS DISTINCT FROM 'object' THEN
     reason0:='BLOCKED_SANDBOX_TARGET_ACTION_UNBOUND';
    ELSIF action0->>'effect' IS DISTINCT FROM 'MUTATION'
     OR action0->>'mutation_kind' IS DISTINCT FROM 'INSERT_NEW'
     OR action0->'max_rows' IS DISTINCT FROM '1'::jsonb
     OR target->>'schema' IS DISTINCT FROM 'public'
     OR target->>'relation' IS DISTINCT FROM 'lf_sandbox_runs'
     OR target->>'invoker_ref' IS DISTINCT FROM 'private.lf_sandbox_run_record_v2(text,jsonb,jsonb)'
     OR coalesce(action0->>'invoker_definition_sha256','') !~ '^[0-9a-f]{64}$'
     OR action0#>>'{row_constraint,key}' IS DISTINCT FROM 'run_id'
     OR action0#>'{row_constraint,fixed_equals,production_blocked}' IS DISTINCT FROM 'true'::jsonb
     OR action0#>>'{row_constraint,fixed_equals,execution_mode}' IS DISTINCT FROM 'DRY_RUN'
     OR action0#>>'{row_constraint,fixed_equals,operation_code}' IS DISTINCT FROM e.operation_code THEN
     reason0:='BLOCKED_SANDBOX_TYPED_WRITE_SCOPE_INVALID';
    END IF;
   END IF;
  END IF;
 END IF;
 RETURN jsonb_build_object('state',CASE WHEN reason0 IS NULL THEN 'CONTRACT_BOUND' ELSE 'BLOCKED' END,
  'code',reason0,'execution_id',p_execution_id,'operation_code',e.operation_code,
  'contract_code',c.contract_code,'contract_sha256',c.contract_sha,
  'policy_sha256',CASE WHEN reason0 IS NULL THEN p_policy_sha END,
  'target_code',p_target_code,'action',p_action,
  'capability_execution_contract','CAPABILITY_EXECUTION_CONTRACT',
  'effect_class','SANDBOX_SCOPED_WRITE','effect_authority',false);
END $binding$;
REVOKE ALL ON FUNCTION private.lf_harness_sandbox_contract_binding_v1(text,text,text,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;

-- Exact bridge material for the existing pre-reservation seam, not an apply
-- path. The existing private identity verifies lease, dispatch, guard, plan,
-- actor, typed writer, payload, and their digests from the canonical sources.
CREATE FUNCTION private.lf_harness_sandbox_effect_binding_readback_v1(
 p_execution_id text,p_dispatch_receipt_id uuid,p_request jsonb,p_payload jsonb,
 p_lease_owner text,p_lease_fence bigint,p_actor_execution_id text
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $bridge$
DECLARE identity0 jsonb; bound0 jsonb; pin0 jsonb; dispatch0 record;
BEGIN
 -- Resolve the exact dispatcher pin before invoking the identity consumer.
 -- A missing seed cannot authorize, reserve, or execute an effect.
 SELECT d.dispatch_scope,d.consumer_execution_id,d.capability_code
 INTO STRICT dispatch0 FROM private.lf_orchestrator_dispatch_receipts_v1 d
 WHERE d.receipt_id=p_dispatch_receipt_id;
 pin0:=dispatch0.dispatch_scope->'sandbox_construction';
 IF dispatch0.consumer_execution_id IS DISTINCT FROM p_execution_id
  OR dispatch0.capability_code IS DISTINCT FROM 'SANDBOX_CONSTRUCTION'
  OR pin0->>'scope' IS DISTINCT FROM 'SANDBOX_ONLY'
  OR pin0->>'cost_policy' IS DISTINCT FROM 'ZERO_COST_ONLY'
  OR pin0->>'actor_execution_id' IS DISTINCT FROM p_actor_execution_id
  OR nullif(btrim(p_actor_execution_id),'') IS NULL
  OR p_request->>'target_code' IS DISTINCT FROM pin0->>'target_code'
  OR p_request->>'action' IS DISTINCT FROM pin0->>'action'
 THEN
  RAISE EXCEPTION 'BLOCKED_SANDBOX_EFFECT_IDENTITY_UNBOUND';
 END IF;
 bound0:=private.lf_harness_sandbox_contract_binding_v1(p_execution_id,pin0->>'contract_code',
  pin0->>'contract_sha256',pin0->>'policy_sha256',pin0->>'target_code',pin0->>'action');
 IF bound0->>'state' IS DISTINCT FROM 'CONTRACT_BOUND' THEN RETURN bound0; END IF;
 identity0:=private.lf_sandbox_effect_identity_v2(p_execution_id,p_dispatch_receipt_id,
  p_request,p_payload,p_lease_owner,p_lease_fence,p_actor_execution_id);
 IF identity0->>'execution_id' IS DISTINCT FROM p_execution_id
  OR identity0->>'dispatch_receipt_id' IS DISTINCT FROM p_dispatch_receipt_id::text
  OR identity0->>'schema_version' IS DISTINCT FROM 'LF_SANDBOX_PRE_EFFECT_IDENTITY_V1'
  OR identity0->>'contract_sha256' IS DISTINCT FROM pin0->>'contract_sha256'
  OR identity0->>'policy_sha256' IS DISTINCT FROM pin0->>'policy_sha256'
  OR identity0->>'writer_sha256' IS DISTINCT FROM pin0->>'invoker_definition_sha256'
  OR identity0->'effect_authority' IS DISTINCT FROM 'false'::jsonb THEN
  RAISE EXCEPTION 'BLOCKED_SANDBOX_EFFECT_IDENTITY_UNBOUND';
 END IF;
 IF identity0#>>'{plan,target_code}' IS DISTINCT FROM pin0->>'target_code'
  OR identity0#>>'{plan,action}' IS DISTINCT FROM pin0->>'action' THEN
  RAISE EXCEPTION 'BLOCKED_SANDBOX_EFFECT_IDENTITY_UNBOUND';
 END IF;
 RETURN jsonb_build_object('state','BLOCKED','code','SANDBOX_PRE_RESERVATION_AUTHORITY_NOT_CONNECTED',
  'contract_binding',bound0,'identity',identity0,'effect_authority',false,
  'prevention_rule','GOVERNED_DB_MATERIALIZATION_REQUIRED',
  'migration_required',true,'migration_idempotent_required',true,
  'source_only_sufficient',false,'consumer_allowed',false,
  'verify_readback_before_consumer',true,'production_write_allowed',false,
  'next_authority','AUTHENTICATED_OCCURRENCE_PRODUCER_AND_NORMATIVE_PEP');
END $bridge$;
REVOKE ALL ON FUNCTION private.lf_harness_sandbox_effect_binding_readback_v1(text,uuid,jsonb,jsonb,text,bigint,text)
 FROM PUBLIC,anon,authenticated,service_role;


-- D03: prepare material using the already installed, read-only Harness fact
-- producer. No arbitrary producer invocation, caller facts, ledger write or
-- verification/authority claim. The existing ledger and normative consumer
-- remain responsible for their own contracts.
CREATE FUNCTION private.lf_harness_prepare_fact_material_candidate_v1(
 p_execution_id text,p_step_id text,p_event text,p_prepared_sha text,p_output_code text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $prep$
DECLARE ctx jsonb; b jsonb; pr private.lf_execution_transition_receipts_v1%ROWTYPE;
 o jsonb; d jsonb; rb jsonb; m jsonb; vals jsonb:='{}'::jsonb; kv record; n int;
 reason0 text; p_oid regprocedure;
BEGIN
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
   IF pr.receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(pr.decision_material)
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
