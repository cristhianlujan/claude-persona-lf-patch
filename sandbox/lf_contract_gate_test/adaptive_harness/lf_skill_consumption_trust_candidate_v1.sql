-- Project the selected map inside the existing invoker's exception boundary.
-- Raising there rolls back an unusable result before publishing a selection
-- receipt. Replays still pass through the original receipt equality check.
DO $map_invocation$
DECLARE
 fn regprocedure:='public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)'::regprocedure;
 original text; revised text; acl aclitem[]; pin text; edit text[];
BEGIN
 SELECT pg_get_functiondef(oid),proacl,encode(sha256(convert_to(prosrc,'UTF8')),'hex')
 INTO STRICT original,acl,pin FROM pg_proc WHERE oid=fn;
 IF pin IS DISTINCT FROM '2b42adbcfe9368384198b80f462a7b7be3b974c8fc346af6a75c89ae27fb130b'
 THEN RAISE EXCEPTION 'MAP_INVOKER_PREDECESSOR_DRIFT'; END IF;
 revised:=original;
 FOREACH edit SLICE 1 IN ARRAY ARRAY[
   [$o$ v_app_value text;$o$,$n$ v_app_value text; v_map jsonb; v_use jsonb; v_screen text;$n$],
   [$o$   v_out:=public.lf_skill_invoke_v1(p_skill_code,p_execution_id,p_input);
 EXCEPTION$o$,
    $n$   IF v_app_contract ? 'map_scope' AND (SELECT config_value::jsonb->>'type'
        FROM plataforma.config_global WHERE scope='NUCLEO'
          AND config_key='DELIVERABLE_REQUIRED:'||e.target_code AND value_type='JSON'
          AND value_status='REAL' AND valid_from<=now() ORDER BY valid_from DESC LIMIT 1)='process_map' THEN
     v_map:=v_skill#>'{selection_evidence,map_scope}';
     v_screen:=v_skill#>>'{selection_evidence,map_screen_code}';
     -- Do not invoke for a caller-provided replacement of the admitted
     -- scope. The native scope can legitimately omit target_hint or keys.
     IF jsonb_typeof(p_input->'scope') IS DISTINCT FROM 'object'
        OR v_skill->>'map_input_scope_sha256' IS DISTINCT FROM
            encode(sha256(convert_to((p_input->'scope')::text,'UTF8')),'hex')
        OR v_map IS DISTINCT FROM v_app_contract->'map_scope' OR
        EXISTS (SELECT FROM (VALUES
           (p_input->>'pantalla_codigo',v_screen),
           (p_input->>'resolved_screen_code',v_screen),
           (p_input#>>'{scope,resolved_screen_code}',v_screen),
           (p_input#>>'{scope,module_code}',v_map->>'module_code'),
           (p_input#>>'{scope,entity_type}',v_map->>'entity_type'),
           (e.manifest#>>'{router_profile_handoff,scope,resolved_screen_code}',v_screen),
           (e.manifest#>>'{router_profile_handoff,scope,module_code}',v_map->>'module_code'),
           (e.manifest#>>'{router_profile_handoff,scope,entity_type}',v_map->>'entity_type')
         ) AS v(supplied,bound) WHERE supplied IS NOT NULL AND supplied IS DISTINCT FROM bound)
     THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_APPLICABILITY_NOT_ATTESTED',
       'effect_authorized',false,'next_action','RESOLVE_TARGET_FROM_INPUT_VALIDATE'); END IF;
   END IF;
   v_out:=public.lf_skill_invoke_v1(p_skill_code,p_execution_id,p_input);
   IF v_map IS NOT NULL AND v_out->>'status'='COMPLETED' THEN
     v_use:=private.lf_process_map_use_v1(v_map,v_screen,v_out->'output');
     IF v_use IS NULL OR v_out->>'evidence_ref' IS DISTINCT FROM
        'SKILLRUN:'||(v_out->>'skill_run_id')||':'||(v_use->>'output_sha256')
     THEN RAISE EXCEPTION USING ERRCODE='LF401', MESSAGE='MAP_OUTPUT_NOT_BOUND'; END IF;
     v_receipt:=jsonb_set(v_receipt,'{selection_evidence,map_use}',v_use-'as_is');
     v_out:=v_out||jsonb_build_object('map_use',v_use);
   END IF;
 EXCEPTION
 WHEN SQLSTATE 'LF401' THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','MAP_OUTPUT_NOT_BOUND',
     'effect_authorized',false,'next_action','REPAIR_AND_RESUME_SAME_STEP');$n$]
 ] LOOP
   IF cardinality(string_to_array(revised,edit[1]))<>2 THEN RAISE EXCEPTION 'MAP_INVOKER_ANCHOR_DRIFT'; END IF;
   revised:=replace(revised,edit[1],edit[2]);
 END LOOP;
 EXECUTE revised;
 IF pg_get_functiondef(fn) IS DISTINCT FROM revised
    OR (SELECT proacl FROM pg_proc WHERE oid=fn) IS DISTINCT FROM acl
 THEN RAISE EXCEPTION 'MAP_INVOKER_READBACK_DRIFT'; END IF;
END $map_invocation$;

-- For deferred delivery, one cited result can discharge the obligation.
-- An unused retry is never credited. Also check the ledger side when both
-- the selection and the input receipt have been removed from the proposal.
CREATE FUNCTION private.lf_profile_skill_obligations_v1(parent_id text, step_id0 text, payload jsonb)
RETURNS boolean LANGUAGE sql STABLE SET search_path=pg_catalog AS $obligations$
 WITH obligations AS (
   SELECT r->>'skill_code' AS skill, r#>>'{result,skill_run_id}' AS inline_run,
          r->>'status'='DEFERRED_NATIVE_SPEC_REQUIRED' AS deferred
   FROM public.lf_operation_execution_steps s
   CROSS JOIN LATERAL jsonb_array_elements(CASE
     WHEN jsonb_typeof(s.evidence_payload->'skill_execution_receipts')='array'
     THEN s.evidence_payload->'skill_execution_receipts' END) r
   WHERE s.execution_id=parent_id AND s.step_id='input_validate' AND s.step_order=40
     AND (r->>'status'='DEFERRED_NATIVE_SPEC_REQUIRED' OR r#>>'{result,status}'='COMPLETED')
   UNION ALL
   -- Deferred authorizes a single proof only for a single declared use.
   -- Check each additional Data receipt through the same 50, 70 and 80 gates.
   SELECT i.skill_code,i.skill_run_id,false
   FROM (SELECT CASE WHEN step_id0='execute_profile' THEN payload->'profile_output'
                ELSE (SELECT s.evidence_payload->'profile_output' FROM public.lf_operation_execution_steps s
                      WHERE s.execution_id=parent_id AND s.step_id='execute_profile' AND s.step_order=50)
                END candidate) p
   CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(candidate->'skill_runs')='array'
     THEN candidate->'skill_runs' END) r
   JOIN public.lf_skill_invocation_v1 i ON i.parent_execution_id=parent_id AND i.skill_code='DATA_IMPACT_REVIEW'
     AND r->>'skill_code'=i.skill_code AND r->>'receipt_ref' IN (i.evidence_ref,
       'supabase://public.lf_skill_invocation_v1/'||i.skill_run_id,'supabase://public/lf_skill_invocation_v1/'||i.skill_run_id)
   WHERE CASE WHEN jsonb_typeof(candidate->'skill_runs')='array' THEN jsonb_array_length(candidate->'skill_runs')>1 END
 ), runs AS (
   SELECT i.skill_code,i.skill_run_id FROM public.lf_skill_invocation_v1 i
   WHERE i.parent_execution_id=parent_id AND i.status='COMPLETED'
 ), recorded AS (
   SELECT c.skill_code,c.skill_run_id FROM public.lf_profile_skill_selection_receipt_v1 c
   WHERE c.parent_execution_id=parent_id
   UNION
   SELECT skill_code,skill_run_id FROM runs
 )
 SELECT NOT EXISTS (
   SELECT FROM obligations o WHERE NOT EXISTS (
     SELECT FROM runs i WHERE i.skill_code=o.skill AND (o.deferred OR i.skill_run_id=o.inline_run)
       AND CASE step_id0
         WHEN 'execute_profile' THEN
           private.lf_profile_skill_use_v1(parent_id,i.skill_run_id,payload->'profile_output')->'valid'='true'::jsonb
         WHEN 'semantic_judge' THEN payload IS NOT NULL AND
           private.lf_profile_skill_consumption_v1(parent_id,i.skill_run_id,payload)->>'status'='PRECHECK_LINKED'
         WHEN 'report_output' THEN
           private.lf_profile_skill_consumption_v1(parent_id,i.skill_run_id,NULL)->>'status'='LINKED'
           AND (i.skill_code<>'LF_PROCESS_FLOW_MAP' OR
                (payload->'no_write_performed'='true'::jsonb AND
                 payload->'semantic_review_receipt_ref' IS NOT DISTINCT FROM
                  (SELECT s.evidence_payload->'semantic_review_receipt_ref'
                   FROM public.lf_operation_execution_steps s
                   WHERE s.execution_id=parent_id AND s.step_order=70 AND s.step_id='semantic_judge')))
         ELSE false END)
   UNION ALL
   SELECT FROM recorded c WHERE NOT EXISTS (
     SELECT FROM obligations o WHERE o.skill=c.skill_code AND (o.deferred OR o.inline_run=c.skill_run_id))
 )
$obligations$;
REVOKE ALL ON FUNCTION private.lf_profile_skill_obligations_v1(text,text,jsonb) FROM PUBLIC;

-- Opt-in ONLY in the isolated successor fixture, after the scope variant.
-- No backfill, admission switch or migration. Inject the evidence check before
-- V2 accepts the proposed 70, without trusting a previous 70 or user run list.
DO $candidate$
DECLARE
 fn regprocedure:='public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'::regprocedure;
 revised text; before_text text; original_acl aclitem[]; original_pin text;
 anchor constant text:=$old$    semantic_result:=p_evidence_payload->'semantic_judge_result';$old$;
 early_anchor constant text:=$a$  elsif p_step_id='execute_profile' then$a$;
 report_anchor constant text:=$a$  elsif p_step_id='report_output' then$a$;
 report_guard constant text:=$report$
    if private.lf_profile_skill_obligations_v1(p_execution_id,p_step_id,p_evidence_payload) is not true then
      hard:=hard||jsonb_build_array('SKILL_OUTPUT_READBACK_80_NOT_BOUND');
    end if;$report$;
 early_guard constant text:=$early$
    if private.lf_profile_skill_obligations_v1(p_execution_id,p_step_id,p_evidence_payload) is not true then
      hard:=hard||jsonb_build_array('SKILL_OUTPUT_USE_50_NOT_BOUND');
    end if;$early$;
 guard constant text:=$new$
    if private.lf_profile_skill_obligations_v1(p_execution_id,p_step_id,p_evidence_payload) is not true then
      hard:=hard||jsonb_build_array('semantic_judge_v2_not_pass');
    end if;$new$;
BEGIN
 SELECT pg_get_functiondef(oid),proacl,encode(sha256(convert_to(prosrc,'UTF8')),'hex')
 INTO STRICT before_text,original_acl,original_pin FROM pg_proc WHERE oid=fn;
 IF original_pin IS DISTINCT FROM 'f8ae83d8a98a9ead855c379e7a5255ffaf6386c9f7793ab63422e8e9b2253b52'
    OR cardinality(string_to_array(before_text,early_anchor))<>2
    OR cardinality(string_to_array(before_text,report_anchor))<>2
    OR cardinality(string_to_array(before_text,anchor))<>2
    OR to_regprocedure('private.lf_profile_skill_consumption_v1(text,text,jsonb)') IS NULL
 THEN RAISE EXCEPTION 'SKILL_CONSUMPTION_TRUST_PREDECESSOR_DRIFT'; END IF;
 revised:=replace(before_text,anchor,anchor||guard);
 revised:=replace(revised,early_anchor,early_anchor||early_guard);
 revised:=replace(revised,report_anchor,report_anchor||report_guard);
 EXECUTE revised;
 IF pg_get_functiondef(fn) IS DISTINCT FROM revised
    OR (SELECT proacl FROM pg_proc WHERE oid=fn) IS DISTINCT FROM original_acl
 THEN RAISE EXCEPTION 'SKILL_CONSUMPTION_TRUST_READBACK_DRIFT'; END IF;
END
$candidate$;
