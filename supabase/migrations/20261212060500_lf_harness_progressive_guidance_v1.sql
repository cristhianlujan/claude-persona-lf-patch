-- D03/D04 advisory-only incremental release. Existing authority and effect gates remain unchanged.
-- Train may assign a later timestamp; target identity is its exact governed migration path.
BEGIN;
DO $guard$
DECLARE train text; n integer;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,train FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_harness_progressive_guidance_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(train)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_PROGRESSIVE_GUIDANCE_TRAIN_AUTHORITY_REQUIRED'; END IF;
 IF  (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_execution_step_transition_check_v1(text,text,text,jsonb)'::regprocedure) IS DISTINCT FROM 'f868026e70e1c6d5a91a6ab5ad7b2441'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)'::regprocedure) IS DISTINCT FROM 'd6d12d68b134c0451b7bdf20003ba61b'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_component_readback_v1(text,jsonb,jsonb)'::regprocedure) IS DISTINCT FROM 'b163ee1c22456393ed3143552574aa52'
 THEN RAISE EXCEPTION 'HARNESS_PROGRESSIVE_GUIDANCE_SOURCE_DRIFT'; END IF;
END $guard$;

CREATE OR REPLACE FUNCTION public.lf_execution_step_transition_check_v1(p_execution_id text, p_step_id text, p_event text, p_facts jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; st public.lf_operation_steps%ROWTYPE;
 cur jsonb; next0 text; pins jsonb; requested_sha text; next_sha text;
 reason0 text; core jsonb; base0 jsonb; earlier_pending boolean;
 stage0 private.lf_lifecycle_stages_v1%ROWTYPE; ctx0 jsonb; route0 jsonb; guide0 jsonb;
 scope0 private.lf_execution_pins_v1; action0 text;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN
  core:=jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_CHECK_V1','execution_id',p_execution_id,
   'step_id',p_step_id,'event',p_event,'decision','BLOCK','codes',jsonb_build_array('EXECUTION_NOT_FOUND'),'effect_authority',false);
  RETURN core||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(core));
 END IF;
 cur:=private.lf_execution_cursor_v1(p_execution_id); next0:=cur->>'next_step';
 pins:=(private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).pin_payload->'steps';
 next_sha:=pins->>next0; requested_sha:=pins->>p_step_id;
 SELECT * INTO st FROM public.lf_operation_steps WHERE operation_code=e.operation_code AND step_id=p_step_id AND active;
 IF NOT FOUND THEN reason0:='HARNESS_STEP_NOT_REGISTERED';
 ELSIF p_event IS NULL OR p_event NOT IN ('ADMIT','ENTER','PRODUCE','RESUME','RETRY','COMPLETE') THEN reason0:='LIFECYCLE_EVENT_INVALID';
 ELSIF p_event='ADMIT' AND p_step_id='init_execution' AND private.lf_step_stage_v1(e.operation_code,p_step_id)='E1' THEN
  -- Preserve the existing initialization admission/receipt replay path only.
  NULL;
 ELSIF p_event='ADMIT' THEN reason0:='HARNESS_ADMISSION_STEP_MISMATCH';
 ELSIF coalesce(requested_sha,'') !~ '^[0-9a-f]{64}$' THEN reason0:='HARNESS_STEP_PIN_UNAVAILABLE';
 ELSIF st.required THEN
  IF next0 IS DISTINCT FROM p_step_id THEN reason0:='HARNESS_REQUIRED_STEP_MISMATCH'; END IF;
 ELSE
  -- Optional work never advances the mandatory cursor. Do not allow optional
  -- work after a still-pending required predecessor (same canonical ordering).
  WITH ordered AS (
   SELECT s.step_id,s.required,row_number() OVER (ORDER BY s.execution_order NULLS LAST,s.step_order) AS pos
   FROM public.lf_operation_steps s WHERE s.operation_code=e.operation_code AND s.active
  )
  SELECT EXISTS(SELECT 1 FROM ordered q,ordered req WHERE req.step_id=p_step_id
    AND q.required AND q.pos<req.pos AND cur->'pending_steps' ? q.step_id) INTO earlier_pending;
  IF earlier_pending THEN reason0:='HARNESS_OPTIONAL_PREDECESSOR_PENDING'; END IF;
 END IF;
 IF reason0 IS NOT NULL THEN
  core:=jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_CHECK_V1','execution_id',p_execution_id,
   'operation_code',e.operation_code,'step_id',p_step_id,'event',p_event,'decision','BLOCK','codes',jsonb_build_array(reason0));
 ELSE
  base0:=public.lf_execution_transition_check_v1(p_execution_id,private.lf_step_stage_v1(e.operation_code,p_step_id),p_event,p_facts);
  core:=(base0-'receipt_sha256')||jsonb_build_object('step_id',p_step_id,'base_receipt_sha256',base0->>'receipt_sha256');
 END IF;
 core:=core||jsonb_build_object('required_next_step',next0,'required_next_step_contract_sha256',next_sha,
  'requested_step_contract_sha256',requested_sha,'effect_authority',false);
 -- Timing is derived from the enforced cursor and the registered lifecycle
 -- stage. Never turn an informational transition into an authorization grant.
 IF reason0 IS NOT NULL THEN
  action0:='CONTINUE_OR_CORRECT_REQUIRED_STEP';
 ELSIF p_event='ADMIT' THEN
  action0:=CASE WHEN base0->>'decision'='BLOCK' THEN 'RESOLVE_CURRENT_TRANSITION_BLOCK' ELSE 'CONTINUE_ADMISSION' END;
 ELSE
  SELECT * INTO stage0 FROM private.lf_lifecycle_stages_v1
   WHERE stage=private.lf_step_stage_v1(e.operation_code,p_step_id);
  IF stage0.stage IS NULL THEN action0:='RESOLVE_STAGE_CONTRACT';
  ELSIF NOT stage0.effect_stage THEN
   action0:=CASE WHEN base0->>'decision'='BLOCK' THEN 'RESOLVE_CURRENT_TRANSITION_BLOCK'
    ELSE 'CONTINUE_WITHOUT_FUTURE_EFFECT_AUTHORIZATION' END;
  ELSIF base0->>'decision'='BLOCK' THEN action0:='COMPLETE_EFFECT_PRECONDITIONS';
  ELSE
   scope0:=private.lf_execution_pin_current_v1(p_execution_id,'EFFECT_SCOPE');
   IF scope0.seq IS NULL OR scope0.pin_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(private.lf_effect_scope_v1(e))
    THEN action0:='REVALIDATE_EFFECT_SCOPE';
   ELSE
    ctx0:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
    IF ctx0->>'state' IS DISTINCT FROM 'PRESENT' OR ctx0#>>'{event,state}' IS DISTINCT FROM 'PRESENT'
      OR ctx0#>>'{harness,lifecycle_contract_state}' IS DISTINCT FROM 'DECLARED'
      OR ctx0#>>'{harness,step_contract_pin_match}' IS DISTINCT FROM 'true'
      THEN action0:='RESOLVE_EFFECT_EVENT_CONTRACT';
    ELSE
     -- Existing Router validation is route eligibility, not a writer grant.
     route0:=public.lf_router_downstream_authority_validate_v1(p_execution_id);
     IF route0->'applicable'='true'::jsonb AND route0->'valid' IS DISTINCT FROM 'true'::jsonb
      THEN action0:='REQUEST_OR_REVALIDATE_ROUTE_AUTHORITY';
     ELSE action0:='RESOLVE_AND_VERIFY_COMPETENT_EFFECT_WRITER'; END IF;
    END IF;
   END IF;
  END IF;
 END IF;
 guide0:=jsonb_build_object('schema_version','LF_HARNESS_PROGRESSIVE_AUTHORITY_GUIDANCE_V1',
  'next_action',action0,'required_next_step',next0,'step_id',p_step_id,
  'effect_stage',stage0.effect_stage,'event_contract_ref',ctx0#>>'{event,contract_ref}',
  'event_contract_sha256',ctx0#>>'{event,contract_sha256}','effect_scope_sha256',scope0.pin_sha256,
  'route_validation_code',route0->>'code','route_valid',route0->'valid','route_applicable',route0->'applicable',
  'effect_authority',false,'authority_granted',false,'new_block',false);
 core:=core||jsonb_build_object('authorization_guidance',guide0);
 RETURN core||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(core));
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
   FOR ref0 IN SELECT value FROM jsonb_each(coalesce(p_evidence_refs,'{}'::jsonb)) LOOP
    IF jsonb_typeof(ref0) IS DISTINCT FROM 'string' THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    ref_text:=ref0#>>'{}';
    parts:=regexp_match(ref_text,'^supabase://private/lf_evidence_ledger_v1/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})#([0-9a-f]{64})$');
    IF parts IS NULL THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    IF NOT EXISTS(SELECT 1 FROM private.lf_evidence_ledger_v1 l WHERE l.receipt_id=parts[1]::uuid
     AND l.execution_id=p_execution_id AND l.receipt_sha256=parts[2]) THEN
     reason0:='NORMATIVE_LEDGER_REF_UNRESOLVED'; EXIT; END IF;
    IF NOT ids ? parts[1] THEN ids:=ids||jsonb_build_array(parts[1]); END IF;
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

CREATE OR REPLACE FUNCTION public.lf_component_readback_v1(p_authority_execution_id text, p_caller jsonb, p_query jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
  WITH valid_input AS MATERIALIZED (
    SELECT CASE WHEN jsonb_typeof(p_query)='object' AND jsonb_typeof(p_caller)='object'
      AND p_query->>'mode' IN ('CURRENT','PINNED')
      AND jsonb_typeof(p_query->'keys')='array'
      AND jsonb_typeof(p_query->'checks')='array'
      AND jsonb_typeof(p_query->'comparisons')='array'
      AND jsonb_typeof(p_query->'include')='array'
      AND jsonb_typeof(p_query#>'{page,after}')='array'
      AND p_query#>>'{page,size}' ~ '^([1-9]|1[0-9]|20)$'
      THEN jsonb_array_length(p_query->'keys')<=48
        AND jsonb_array_length(p_query->'checks')<=32
        AND jsonb_array_length(p_query->'comparisons')<=8
        AND jsonb_array_length(p_query->'include')<=5
        AND jsonb_array_length(p_query#>'{page,after}')<=41
        AND octet_length(p_query::text)<=131072
        AND CASE
          WHEN NOT (p_query ? 'modular_context') THEN true
          WHEN jsonb_typeof(p_query->'modular_context')='object' THEN
            ((p_query->'modular_context') - ARRAY['stage','interface'])='{}'::jsonb
            AND ((p_query->'modular_context') ?| ARRAY['stage','interface'])
            AND CASE
              WHEN NOT (p_query->'modular_context' ? 'stage') THEN true
              WHEN jsonb_typeof(p_query#>'{modular_context,stage}')='object' THEN
                ((p_query#>'{modular_context,stage}') - ARRAY['step_id','operation_contract_code','event_code','include_revision_material','candidate_revision_sha256'])='{}'::jsonb
                AND (NOT ((p_query#>'{modular_context,stage}') ? 'include_revision_material')
                  OR jsonb_typeof(p_query#>'{modular_context,stage,include_revision_material}')='boolean')
                AND (NOT ((p_query#>'{modular_context,stage}') ? 'candidate_revision_sha256')
                  OR (p_query->>'mode'='CURRENT'
                    AND jsonb_typeof(p_query#>'{modular_context,stage,candidate_revision_sha256}')='string'
                    AND p_query#>>'{modular_context,stage,candidate_revision_sha256}' ~ '^[0-9a-f]{64}$') IS TRUE)
                AND jsonb_typeof(p_query#>'{modular_context,stage,step_id}')='string'
                AND p_query#>>'{modular_context,stage,step_id}' ~ '^[a-z][a-z0-9_]{0,95}$'
                AND (
                  NOT ((p_query#>'{modular_context,stage}') ?| ARRAY['operation_contract_code','event_code'])
                  OR (
                    jsonb_typeof(p_query#>'{modular_context,stage,operation_contract_code}')='string'
                    AND length(btrim(p_query#>>'{modular_context,stage,operation_contract_code}')) BETWEEN 1 AND 256
                    AND jsonb_typeof(p_query#>'{modular_context,stage,event_code}')='string'
                    AND length(btrim(p_query#>>'{modular_context,stage,event_code}')) BETWEEN 1 AND 256
                  ) IS TRUE
                )
              ELSE false END
            AND CASE
              WHEN NOT (p_query->'modular_context' ? 'interface') THEN true
              WHEN jsonb_typeof(p_query#>'{modular_context,interface}')='object'
                AND (p_query#>'{modular_context,interface}') ? 'need' THEN
                ((p_query#>'{modular_context,interface}') - 'need')='{}'::jsonb
                AND private.lf_capability_interface_need_valid_v1(p_query#>'{modular_context,interface,need}')
              WHEN jsonb_typeof(p_query#>'{modular_context,interface}')='object' THEN
                ((p_query#>'{modular_context,interface}') - ARRAY['interface_code','contract_sha256'])='{}'::jsonb
                AND jsonb_typeof(p_query#>'{modular_context,interface,interface_code}')='string'
                AND length(p_query#>>'{modular_context,interface,interface_code}') BETWEEN 1 AND 256
                AND p_query#>>'{modular_context,interface,interface_code}'=btrim(p_query#>>'{modular_context,interface,interface_code}')
                AND jsonb_typeof(p_query#>'{modular_context,interface,contract_sha256}')='string'
                AND p_query#>>'{modular_context,interface,contract_sha256}' ~ '^[0-9a-f]{64}$'
              ELSE false END
          ELSE false END
        AND (p_query->>'execution_id' IS NULL OR p_query->>'execution_id'=p_authority_execution_id)
        AND (p_query->>'mode'<>'PINNED' AND NOT (p_query->'include' ? 'CHECKPOINT')
          OR p_query->>'execution_id'=p_authority_execution_id)
      ELSE false END IS TRUE AS valid
  ), creator_keys AS MATERIALIZED (
    SELECT key
    FROM valid_input v
    CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN v.valid THEN p_query->'keys' END) AS k(key)
    UNION ALL
    SELECT comparison->'component'
    FROM valid_input v
    CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN v.valid THEN p_query->'comparisons' END) AS c(comparison)
  ), scoped AS MATERIALIZED (
    SELECT e.execution_id, e.operation_code, e.target_repo, e.manifest->'creator_continuity_binding' AS binding, e.manifest
    FROM valid_input v
    JOIN public.lf_operation_execution e ON e.execution_id=p_authority_execution_id
    WHERE v.valid
      AND e.target_repo=p_caller->>'repository'
      AND p_caller->>'run_id' ~ '^[1-9][0-9]{4,19}$'
      AND p_caller->>'workflow_sha' ~ '^[0-9a-f]{40}$'
      AND NOT EXISTS (
        SELECT FROM creator_keys k WHERE (
          (k.key->>'type'='OPERATION' AND k.key->>'code'='CREACION_PERFIL_LF')
          OR (k.key->>'type'='EVALUATOR' AND k.key->>'code' ~ '^CREACION_PERFIL_LF/[^/]+$')
        ) IS NOT TRUE
      )
      AND NOT EXISTS (
        SELECT FROM jsonb_array_elements(CASE WHEN v.valid THEN p_query->'checks' END) c WHERE (
          c#>>'{to,type}'='OPERATION_STEP' AND c#>>'{to,code}' ~ '^CREACION_PERFIL_LF/[^/]+$'
        ) IS NOT TRUE
      )
  ), bound AS MATERIALIZED (
    SELECT s.binding->>'operation_revision_sha256' AS revision, false AS generic, s.operation_code
    FROM scoped s
    WHERE s.binding->>'caller_method'=p_caller->>'method'
      AND s.binding->>'workflow_ref'=p_caller->>'workflow_ref'
      AND s.binding->>'scope'='PREWRITE_EVIDENCE_ONLY'
      AND NOT (p_query ? 'modular_context')
    UNION ALL
    SELECT (private.lf_execution_pin_current_v1(s.execution_id,'OPERATION_REVISION')).pin_sha256, true, s.operation_code
    FROM scoped s
    WHERE s.binding IS NULL
      AND s.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1'
      AND s.manifest->>'caller_workflow_ref'=p_caller->>'workflow_ref'
      AND p_caller->>'method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
  ), verified AS MATERIALIZED (
    SELECT revision, operation_code, CASE WHEN generic
      THEN private.lf_lifecycle_creator_generic_qualified_v1(p_authority_execution_id,revision,p_caller)
      ELSE public.lf_profile_continuity_qualification_read_v1(p_authority_execution_id,revision) END IS TRUE AS qualified
    FROM bound WHERE revision IS NOT NULL
  )
  SELECT CASE
    WHEN NOT v.valid THEN jsonb_build_object('outcome','BLOCKED','code','READBACK_QUERY_INVALID')
    WHEN q.revision IS NULL THEN jsonb_build_object('outcome','BLOCKED','code','READBACK_SCOPE_REQUIRED')
    WHEN NOT q.qualified THEN jsonb_build_object('outcome','COMPONENT_READBACK_PROOF',
      'revision_sha256',q.revision,'qualification_valid',false)
    ELSE jsonb_build_object('outcome','COMPONENT_READBACK_READY',
      'revision_sha256',q.revision,'qualification_valid',true,
      'projection',private.lf_component_readback_projection_v1(p_query))
      || CASE WHEN p_query ? 'modular_context' THEN jsonb_build_object(
        'modular_context',jsonb_build_object(
          'stage',CASE WHEN p_query->'modular_context' ? 'stage' THEN
            private.lf_operation_stage_contract_readback_v1(
              (p_query#>'{modular_context,stage}') || jsonb_build_object(
                'schema_version','LF_OPERATION_STAGE_QUERY_V1','mode',p_query->>'mode',
                'execution_id',p_authority_execution_id,'operation_code',q.operation_code))
            || CASE WHEN (p_query#>'{modular_context,stage}') ? 'candidate_revision_sha256' THEN jsonb_build_object(
              'candidate_revision_material',private.lf_operation_revision_material_ref_v1(q.operation_code,
                 p_query#>>'{modular_context,stage,candidate_revision_sha256}','CANDIDATE',NULL)) ELSE '{}'::jsonb END
          END,
          'discovery',CASE WHEN p_query->'modular_context' ? 'interface' THEN
            private.lf_capability_interface_discovery_v1(
              (p_query#>'{modular_context,interface}') || jsonb_build_object(
                'schema_version','LF_CAPABILITY_INTERFACE_QUERY_V1','mode',p_query->>'mode',
                'execution_id',p_authority_execution_id))
          END
        ) || CASE WHEN p_query->>'mode'='CURRENT'
              AND p_query#>'{modular_context,interface}' ? 'need'
              AND p_query->'modular_context' ? 'stage' THEN jsonb_build_object('stage_need_guidance',(
              SELECT jsonb_build_object('schema_version','LF_HARNESS_STAGE_NEED_GUIDANCE_V1',
                'execution_id',p_authority_execution_id,'requested_step',p_query#>>'{modular_context,stage,step_id}',
                'required_next_step',cur->>'next_step',
                'disposition',CASE
                  WHEN NOT EXISTS(SELECT 1 FROM public.lf_operation_steps s WHERE s.operation_code=q.operation_code
                    AND s.step_id=p_query#>>'{modular_context,stage,step_id}' AND s.active) THEN 'STEP_UNREGISTERED'
                  WHEN cur->>'next_step' IS NULL THEN 'NO_REQUIRED_STEP_PENDING'
                  WHEN cur->>'next_step'=p_query#>>'{modular_context,stage,step_id}' THEN 'DUE'
                  ELSE 'NOT_CURRENT_REQUIRED_STEP' END,
                'effect_authority',false,'read_only',true)
              FROM (SELECT private.lf_execution_cursor_v1(p_authority_execution_id) AS cur) x
            )) ELSE '{}'::jsonb END) ELSE '{}'::jsonb END
  END
  FROM valid_input v LEFT JOIN verified q ON true;
$function$;

DO $verify$
DECLARE f regprocedure;
BEGIN
 FOREACH f IN ARRAY ARRAY['public.lf_execution_step_transition_check_v1(text,text,text,jsonb)'::regprocedure,'public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)'::regprocedure,'public.lf_component_readback_v1(text,jsonb,jsonb)'::regprocedure] LOOP
  IF has_function_privilege('anon',f,'EXECUTE') OR has_function_privilege('authenticated',f,'EXECUTE')
   OR NOT has_function_privilege('service_role',f,'EXECUTE')
  THEN RAISE EXCEPTION 'HARNESS_PROGRESSIVE_GUIDANCE_ACL_DRIFT:%',f; END IF;
 END LOOP;
END $verify$;
COMMIT;
