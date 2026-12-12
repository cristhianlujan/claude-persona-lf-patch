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
 ELSIF coalesce(operation_pin,'') !~ '^[0-9a-f]{64}
  'lifecycle_contract_code',CASE WHEN lc_state='DECLARED' THEN contracts[1] END,
  'harness_event',p_event,'event_code',ev,'pinned_step_contract_sha256',pinned,
  'step_contract_pin_match',CASE WHEN pinned IS NULL THEN NULL ELSE ctx#>>'{stage,contract_sha256}'=pinned END,
  'codes',codes,'producer_binding',binding));
END $fn$;
   OR operation_pin IS DISTINCT FROM ctx->>'operation_revision_sha256' THEN reason0:='OPERATION_REVISION_PIN_MISMATCH';
 ELSIF coalesce(pinned,'') !~ '^[0-9a-f]{64}
  'lifecycle_contract_code',CASE WHEN lc_state='DECLARED' THEN contracts[1] END,
  'harness_event',p_event,'event_code',ev,'pinned_step_contract_sha256',pinned,
  'step_contract_pin_match',CASE WHEN pinned IS NULL THEN NULL ELSE ctx#>>'{stage,contract_sha256}'=pinned END,
  'codes',codes));
END $fn$;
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
           IF producer_ref0 ~ '^([a-z_][a-z0-9_]*\.)?[a-z_][a-z0-9_]*\([^;]*\)
  'lifecycle_contract_code',CASE WHEN lc_state='DECLARED' THEN contracts[1] END,
  'harness_event',p_event,'event_code',ev,'pinned_step_contract_sha256',pinned,
  'step_contract_pin_match',CASE WHEN pinned IS NULL THEN NULL ELSE ctx#>>'{stage,contract_sha256}'=pinned END,
  'codes',codes));
END $fn$; THEN
             producer_oid:=to_regprocedure(CASE WHEN split_part(producer_ref0,'(',1) LIKE '%.%'
               THEN producer_ref0 ELSE 'public.'||producer_ref0 END);
           END IF;
           IF recorder_ref0 ~ '^([a-z_][a-z0-9_]*\.)?[a-z_][a-z0-9_]*\([^;]*\)
  'lifecycle_contract_code',CASE WHEN lc_state='DECLARED' THEN contracts[1] END,
  'harness_event',p_event,'event_code',ev,'pinned_step_contract_sha256',pinned,
  'step_contract_pin_match',CASE WHEN pinned IS NULL THEN NULL ELSE ctx#>>'{stage,contract_sha256}'=pinned END,
  'codes',codes));
END $fn$; THEN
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
   'occurrence_authority_verified',false,'writer_authority_verified',false,'effect_authority',false);
 RETURN ctx||jsonb_build_object('harness',jsonb_build_object('lifecycle_contract_state',lc_state,
  'lifecycle_contract_code',CASE WHEN lc_state='DECLARED' THEN contracts[1] END,
  'harness_event',p_event,'event_code',ev,'pinned_step_contract_sha256',pinned,
  'step_contract_pin_match',CASE WHEN pinned IS NULL THEN NULL ELSE ctx#>>'{stage,contract_sha256}'=pinned END,
  'codes',codes));
END $fn$;
