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
     IF v_map IS DISTINCT FROM v_app_contract->'map_scope' OR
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

-- Opt-in ONLY in the isolated successor fixture, after the scope variant.
-- No backfill, admission switch or migration. Inject the evidence check before
-- V2 accepts the proposed 70, without trusting a previous 70 or user run list.
DO $candidate$
DECLARE
 fn regprocedure:='public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'::regprocedure;
 revised text; before_text text; original_acl aclitem[]; original_pin text;
 anchor constant text:=$old$    semantic_result:=p_evidence_payload->'semantic_judge_result';$old$;
 early_anchor constant text:=$a$  elsif p_step_id='execute_profile' then$a$;
 early_guard constant text:=$early$
    -- Refuse a changed screen, deleted receipt or substituted description
    -- before the first successful 50. Recheck from stored rows at 70.
    if (select config_value::jsonb->>'type' from plataforma.config_global
        where scope='NUCLEO' and config_key='DELIVERABLE_REQUIRED:'||e.target_code
          and value_type='JSON' and value_status='REAL' and valid_from<=now()
        order by valid_from desc limit 1)='process_map' and exists (
      with mapped as (
        -- If both receipts disappear, the completed invocation still obliges.
        select i.skill_run_id from public.lf_skill_invocation_v1 i
        join public.lf_skill_selector_policy_v1 p using(profile_code,skill_code)
        where i.parent_execution_id=p_execution_id and i.status='COMPLETED'
          and p.applicability_contract ? 'map_scope'
        union
        select c.skill_run_id from public.lf_profile_skill_selection_receipt_v1 c
         where c.parent_execution_id=p_execution_id
           and c.selection_evidence#>'{selection_evidence,map_scope}' is not null
        union
        select r#>>'{result,skill_run_id}' from public.lf_operation_execution_steps s
        cross join lateral jsonb_array_elements(case
          when jsonb_typeof(s.evidence_payload->'skill_execution_receipts')='array'
          then s.evidence_payload->'skill_execution_receipts' end) r
        where s.execution_id=p_execution_id and s.step_id='input_validate'
          and r#>'{result,selection_receipt,selection_evidence,map_scope}' is not null
      )
      select from mapped where private.lf_process_map_bound_v1(
        p_execution_id,skill_run_id,p_evidence_payload->'profile_output') is not true
    ) then
      hard:=hard||jsonb_build_array('MAP_OUTPUT_USE_50_NOT_BOUND');
    end if;$early$;
 guard constant text:=$new$
    -- Inline receipts name the exact invocation. A deferred skill can have
    -- retries: one cited, material, validated result discharges that obligation.
    -- An unused sibling must not inherit the citation.
    if exists (
      with obligations as (
        select r->>'skill_code' as skill, r#>>'{result,skill_run_id}' as inline_run,
               r->>'status'='DEFERRED_NATIVE_SPEC_REQUIRED' as deferred
        from jsonb_array_elements(case when jsonb_typeof(input_step.evidence_payload->'skill_execution_receipts')='array'
             then input_step.evidence_payload->'skill_execution_receipts' end) r
        where r->>'status'='DEFERRED_NATIVE_SPEC_REQUIRED' or r#>>'{result,status}'='COMPLETED'
      )
      select from obligations o
      where not exists (
        select from public.lf_skill_invocation_v1 i
        where i.parent_execution_id=p_execution_id and i.skill_code=o.skill and i.status='COMPLETED'
          and (o.deferred or i.skill_run_id=o.inline_run)
          and private.lf_profile_skill_consumption_v1(p_execution_id,i.skill_run_id,p_evidence_payload)
              ->>'status'='PRECHECK_LINKED')
      union all
      select from public.lf_profile_skill_selection_receipt_v1 c
      where c.parent_execution_id=p_execution_id and not exists (
        select from obligations o where o.skill=c.skill_code and (o.deferred or o.inline_run=c.skill_run_id))
    ) then
      hard:=hard||jsonb_build_array('semantic_judge_v2_not_pass');
    end if;$new$;
BEGIN
 SELECT pg_get_functiondef(oid),proacl,encode(sha256(convert_to(prosrc,'UTF8')),'hex')
 INTO STRICT before_text,original_acl,original_pin FROM pg_proc WHERE oid=fn;
 IF original_pin IS DISTINCT FROM 'f8ae83d8a98a9ead855c379e7a5255ffaf6386c9f7793ab63422e8e9b2253b52'
    OR cardinality(string_to_array(before_text,early_anchor))<>2
    OR cardinality(string_to_array(before_text,anchor))<>2
    OR to_regprocedure('private.lf_profile_skill_consumption_v1(text,text,jsonb)') IS NULL
 THEN RAISE EXCEPTION 'SKILL_CONSUMPTION_TRUST_PREDECESSOR_DRIFT'; END IF;
 revised:=replace(before_text,anchor,anchor||guard);
 revised:=replace(revised,early_anchor,early_anchor||early_guard);
 EXECUTE revised;
 IF pg_get_functiondef(fn) IS DISTINCT FROM revised
    OR (SELECT proacl FROM pg_proc WHERE oid=fn) IS DISTINCT FROM original_acl
 THEN RAISE EXCEPTION 'SKILL_CONSUMPTION_TRUST_READBACK_DRIFT'; END IF;
END
$candidate$;
