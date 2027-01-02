-- Lote 2, #8629 + #8632. PG17 isolated candidate on the published functions.
-- Load inside the caller's savepoint. This is not a migration or a cutover.
CREATE FUNCTION private.lf_map_scope_match_v1(
  policy jsonb, scope jsonb, request_text text, reviewed boolean
) RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path = pg_catalog AS $match$
  WITH keys AS (
    SELECT policy->>'module_code' AS module, policy->>'entity_type' AS entity,
      regexp_split_to_array(upper(request_text), '[^[:alnum:]_]+') AS words,
      regexp_split_to_array(upper(btrim(scope->>'target_hint')), '[[:space:]/]+') AS hint
  ), pairs AS (
    -- Inspect every slash, including adjacent pairs in A / B / C. A hint
    -- cannot override a contradictory module/entity in the admitted request.
    SELECT substring(lag(part) OVER (ORDER BY ord) FROM '([[:alnum:]_]+)$') AS left_code,
           substring(part FROM '^([[:alnum:]_]+)') AS right_code
    FROM regexp_split_to_table(upper(request_text), '[[:space:]]*/[[:space:]]*')
      WITH ORDINALITY AS t(part,ord)
  )
  SELECT (
    jsonb_typeof(policy->'module_code')='string' AND btrim(module)<>''
    AND jsonb_typeof(policy->'entity_type')='string' AND btrim(entity)<>''
    AND jsonb_typeof(scope)='object'
    AND NOT EXISTS (
      SELECT FROM pairs
      WHERE (left_code=upper(module) AND right_code<>upper(entity))
         OR (right_code=upper(entity) AND left_code<>upper(module))
    )
    AND (NOT scope ? 'module_code' OR scope->'module_code' IN ('null'::jsonb, policy->'module_code'))
    AND (NOT scope ? 'entity_type' OR scope->'entity_type' IN ('null'::jsonb, policy->'entity_type'))
    -- An exact pair must not mask the structured target admitted for a
    -- different module or entity. A free-text caption is not a target pair.
    AND CASE
      WHEN upper(btrim(scope->>'target_type'))='MODULE'
       AND (scope->>'target_hint' ~* '^[[:space:]]*(LF[[:space:]]+)?[[:alnum:]_]+[[:space:]]*/[[:space:]]*[[:alnum:]_]+[[:space:]]*$'
         OR (cardinality(hint)=3 AND hint[1]='LF' AND (
               hint[2]=upper(module) OR hint[3]=upper(entity)
               OR scope->>'target_hint' ~ '^[[:space:]]*LF[[:space:]]+[A-Z0-9_]+[[:space:]]+[A-Z0-9_]+[[:space:]]*$')))
      THEN hint IN (ARRAY[upper(module),upper(entity)], ARRAY['LF',upper(module),upper(entity)])
      ELSE true END
    -- Check the screen binding before either branch, even when a module
    -- carries screen evidence and both map keys are already resolved.
    AND CASE WHEN upper(btrim(scope->>'target_type')) IN ('PANTALLA','SCREEN')
      OR scope->>'resolved_screen_code' IS NOT NULL
      OR scope->>'screen_selection_request' IS NOT NULL
      OR scope->>'screen_selection_result' IS NOT NULL THEN
        scope->>'resolution_status'='RESOLVED'
        AND jsonb_typeof(scope->'resolved_screen_code')='string'
        AND nullif(btrim(scope->>'resolved_screen_code'),'') IS NOT NULL
        AND scope#>>'{screen_selection_result,decision}'='SELECTED'
        AND scope#>'{screen_selection_result,selected_screen_code}'=scope->'resolved_screen_code'
        AND scope#>'{screen_selection_request,literal_request}'=to_jsonb(request_text)
        -- A target hint naming another member of the selection request
        -- conflicts with the returned decision, even inside the same module.
        AND NOT EXISTS (SELECT FROM jsonb_array_elements(CASE
               WHEN jsonb_typeof(scope#>'{screen_selection_request,candidate_screens}')='array'
               THEN scope#>'{screen_selection_request,candidate_screens}' ELSE '[]'::jsonb END) other
             WHERE upper(other->>'screen_code')=upper(btrim(scope->>'target_hint'))
               AND other->'screen_code' IS DISTINCT FROM scope->'resolved_screen_code')
        AND (SELECT count(*)=1 AND bool_and(screen->'module_code'=policy->'module_code')
             FROM jsonb_array_elements(CASE
               WHEN jsonb_typeof(scope#>'{screen_selection_request,candidate_screens}')='array'
               THEN scope#>'{screen_selection_request,candidate_screens}' ELSE '[]'::jsonb END) screen
             WHERE screen->'screen_code'=scope->'resolved_screen_code')
      ELSE true END
    AND (
      (scope->>'resolution_status'='RESOLVED'
       AND scope->>'module_code'=module AND scope->>'entity_type'=entity)
      OR (
        -- Unresolved keys never authorize automatic selection. Require the
        -- parent-bound request AND the matching validated target. The caller
        -- also verifies the reviewed choice against the exact descriptor.
        reviewed AND upper(entity)=ANY(words)
        AND (
          (scope->>'target_type'='MODULE'
           AND scope->>'resolution_status' IN ('UNRESOLVED','RESOLVED')
           AND hint IN (ARRAY[upper(module),upper(entity)], ARRAY['LF',upper(module),upper(entity)]))
          OR
          (upper(btrim(scope->>'target_type')) IN ('PANTALLA','SCREEN') AND upper(module)=ANY(words))
        )
      )
    )
  ) IS TRUE FROM keys
$match$;

-- Extend the real selector and V2 trust boundary in place, preserving their
-- declarations, grants, existing validators and exact predecessor identities.
DO $candidate$
DECLARE
  selector regprocedure := 'public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)';
  trust regprocedure := 'public.lf_profile_execution_trust_validation_v2(text,text,jsonb)';
  -- #8642 / e6a7c9c0 is a separate candidate. It already projects the field.
  ig_source CONSTANT text := '2df98602b3ac77008edd36d5796727a797601e4a0959d53a42e2877928cf0a70';
  selector_pin text;
  definition text;
  edit text[];
  failures text[];
BEGIN
  SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') INTO STRICT selector_pin
  FROM pg_proc WHERE oid=selector;
  SELECT array_agg(subject::text ORDER BY subject::text) INTO failures
  FROM (VALUES
    (selector, CASE WHEN selector_pin=ig_source THEN ig_source
      ELSE '9229c71523f8ef48d0a12eb1bcc99e3841124fc11f7d16336837051d9872a30d' END),
    (trust, '07e08dbd4546e8cb769299b12c0966dc968d385133b623c605b4c8ae2848b5b3'),
    ('private.skill_resolve_v1(text,text,jsonb)'::regprocedure,
     '48c0a68518605403ad3b04b8e6e6cf3ab4e83474c095428fa689a72663375e3a'),
    ('public.lf_profile_execution_plan_for_run_v1(text,jsonb)'::regprocedure,
     '286ed467f62e47e18414795d40179387773749d19205e032223e4e311d2caa79'),
    ('public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)'::regprocedure,
     '2b42adbcfe9368384198b80f462a7b7be3b974c8fc346af6a75c89ae27fb130b')
  ) p(subject, expected) JOIN pg_proc f ON f.oid=subject
  WHERE encode(sha256(convert_to(f.prosrc,'UTF8')),'hex') IS DISTINCT FROM expected;
  IF failures IS NOT NULL THEN RAISE EXCEPTION 'Map prerequisite drift: %', failures; END IF;

  definition := pg_get_functiondef(selector);
  IF selector_pin<>ig_source THEN
    edit:=ARRAY[$o$descriptor_status text,descriptor jsonb,source_revision text,source_ref text)$o$,
      $n$descriptor_status text,descriptor jsonb,source_revision text,source_ref text,applicability_contract jsonb)$n$];
    IF cardinality(string_to_array(definition,edit[1]))<>2 THEN
      RAISE EXCEPTION 'Selector recordset mismatch';
    END IF;
    definition:=replace(definition,edit[1],edit[2]);
  END IF;
  FOREACH edit SLICE 1 IN ARRAY ARRAY[
    [$o$   IF r.selection_mode='DETERMINISTIC_REQUIRED' THEN$o$,
     $n$   IF r.applicability_contract ? 'map_scope' THEN
     -- Bind the exact native input scope while planning, before step 40
     -- exists. Keep the digest on the plan, outside the receipt schema.
     v_item:=v_item||jsonb_build_object('map_scope',r.applicability_contract->'map_scope',
       'map_input_scope_sha256',encode(sha256(convert_to((v_input->'scope')::text,'UTF8')),'hex'));
     IF r.selection_mode='DETERMINISTIC_REQUIRED' AND NOT private.lf_map_scope_match_v1(
        v_item->'map_scope',v_input->'scope',v_ctx->>'request_text',false) THEN
       RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_APPLICABILITY_NOT_ATTESTED',
         'skill_code',r.skill_code);
     END IF;
   END IF;
   IF r.selection_mode='DETERMINISTIC_REQUIRED' THEN$n$],
    [$o$AND v_candidates->0->>'effect'='READ_ONLY' AND NOT EXISTS$o$,
     $n$AND v_candidates->0->>'effect'='READ_ONLY'
      AND (NOT (v_candidates->0 ? 'map_scope') OR private.lf_map_scope_match_v1(
        v_candidates->0->'map_scope',v_input->'scope',v_ctx->>'request_text',false))
      AND NOT EXISTS$n$],
    [$o$jsonb_array_length(v_candidates)>1 OR$o$,
     $n$(jsonb_array_length(v_candidates)>0 AND jsonb_array_length(v_selected)=0) OR$n$],
    -- JSON null, SQL NULL and an explicit empty array are different decisions.
    [$o$jsonb_typeof(p_decision->'selected_skill_codes')<>'array'$o$,
     $n$jsonb_typeof(p_decision->'selected_skill_codes') IS DISTINCT FROM 'array'$n$],
    [$o$IF v_reason IS NULL THEN$o$,
     $n$IF v_reason IS NULL OR jsonb_typeof(p_decision->'reason') IS DISTINCT FROM 'string' THEN$n$],
    [$o$jsonb_typeof(v_refs)<>'array' OR jsonb_array_length(v_refs)=0
       OR p_decision->>'review_mode'<>'CURRENT_CONTEXT_REVIEW'$o$,
     $n$jsonb_typeof(v_refs) IS DISTINCT FROM 'array' OR v_refs='[]'::jsonb
       OR p_decision->>'review_mode' IS DISTINCT FROM 'CURRENT_CONTEXT_REVIEW'$n$],
    [$o$      v_selected:=v_selected||jsonb_build_array(v_item||jsonb_build_object($o$,
     $n$      IF (v_item ? 'map_scope' OR EXISTS (
        SELECT FROM jsonb_array_elements(v_candidates) peer
        WHERE peer ? 'map_scope' AND v_choices ? (peer->>'skill_code')
      )) AND (
        -- A map ticket may select two skills. Match each selected descriptor
        -- independently, without attributing downstream use to either here.
        (SELECT bool_and((jsonb_typeof(ref)='string'
             OR (ref->>'skill_code'=k AND ref->'source_revision'=v_item->'source_revision'
               AND (NOT ref ? 'source_ref' OR ref->'source_ref'=v_item->'source_ref')
               AND (NOT ref ? 'descriptor_revision' OR ref->'descriptor_revision'=v_item->'source_revision')
               AND jsonb_typeof(ref->'source_section')='string'
               AND (
                 (ref->>'kind'='PURPOSE' AND ref->>'source_section'='description'
                  AND nullif(btrim(v_item#>>'{descriptor,description}'),'') IS NOT NULL)
                 OR EXISTS(SELECT FROM jsonb_array_elements(CASE
                   WHEN jsonb_typeof(v_item#>'{descriptor,selection_evidence}')='array'
                   THEN v_item#>'{descriptor,selection_evidence}' ELSE '[]'::jsonb END) section
                   WHERE section->>'kind'=ref->>'kind'
                     AND section->>'source_section'=ref->>'source_section'
                     AND nullif(btrim(section->>'value'),'') IS NOT NULL)
               ))) IS TRUE)
         FROM jsonb_array_elements(v_refs) ref
         WHERE ref->>'skill_code'=k OR ref->>'source_ref'=nullif(v_item->>'source_ref','')
           OR (jsonb_typeof(ref)='string' AND ref#>>'{}'=nullif(v_item->>'source_ref','')))
        AND (NOT v_item ? 'map_scope' OR private.lf_map_scope_match_v1(
          v_item->'map_scope',v_input->'scope',v_ctx->>'request_text',true))
      ) IS NOT TRUE THEN
        RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_APPLICABILITY_NOT_ATTESTED',
          'skill_code',k,'next_action','SUBMIT_SKILL_SELECTION');
      END IF;
      v_selected:=v_selected||jsonb_build_array(v_item||jsonb_build_object($n$],
    [$o$ -- Projection only:$o$,
     $n$ -- Bind the policy used by the plan to the existing hashed receipt.
 SELECT coalesce(jsonb_agg(CASE WHEN skill ? 'map_scope'
   THEN jsonb_set(skill,'{selection_evidence}',skill->'selection_evidence'||jsonb_build_object(
     'map_scope',skill->'map_scope','map_screen_code',v_input#>'{scope,resolved_screen_code}'))
   ELSE skill END ORDER BY ord),
   '[]'::jsonb) INTO v_selected
 FROM jsonb_array_elements(v_selected) WITH ORDINALITY AS s(skill,ord);
 SELECT coalesce(jsonb_agg(CASE WHEN skill ? 'map_scope'
   THEN jsonb_set(skill,'{selection_evidence}',skill->'selection_evidence'||jsonb_build_object(
     'map_scope',skill->'map_scope','map_screen_code',v_input#>'{scope,resolved_screen_code}'))
   ELSE skill END ORDER BY ord),
   '[]'::jsonb) INTO v_required
 FROM jsonb_array_elements(v_required) WITH ORDINALITY AS s(skill,ord);
 -- Projection only:$n$]
  ] LOOP
    IF cardinality(string_to_array(definition,edit[1]))<>2 THEN
      RAISE EXCEPTION 'Selector anchor mismatch: %',edit[1];
    END IF;
    definition:=replace(definition,edit[1],edit[2]);
  END LOOP;
  EXECUTE definition;

  definition:=pg_get_functiondef(trust);
  edit:=ARRAY[$o$    semantic_result:=p_evidence_payload->'semantic_judge_result';$o$,
  $n$
    -- Check both sides. Removing the input receipt, changing the selection,
    -- substituting another run's output or merely citing a contextual URI
    -- must not silence the mapped invocation.
    if exists (
      with receipts as (
        select r->>'skill_code' as skill_code, r#>>'{result,skill_run_id}' as run_id, r->'result' as payload
        from jsonb_array_elements(case when jsonb_typeof(input_step.evidence_payload->'skill_execution_receipts')='array'
          then input_step.evidence_payload->'skill_execution_receipts' else '[]'::jsonb end) r
        where r#>>'{result,status}'='COMPLETED'
      ), invocations as (
        select * from public.lf_skill_invocation_v1
        where parent_execution_id=p_execution_id and status='COMPLETED'
      ), selections as (
        select * from public.lf_profile_skill_selection_receipt_v1
        where parent_execution_id=p_execution_id
      )
      select from invocations i
      full join receipts r on r.run_id=i.skill_run_id and r.skill_code=i.skill_code
      full join selections c on c.skill_run_id=coalesce(i.skill_run_id,r.run_id)
        and c.skill_code=coalesce(i.skill_code,r.skill_code)
      left join public.lf_skill_selector_policy_v1 p on p.profile_code=e.target_code
        and p.skill_code=coalesce(i.skill_code,r.skill_code,c.skill_code)
      where (p.applicability_contract ? 'map_scope'
             or c.selection_evidence#>'{selection_evidence,map_scope}' is not null)
      and (
        p.enabled and not p.owner_decision_required
        and p.required_operation=e.operation_code and 'READ_ONLY'=any(p.allowed_effects)
        and c.channel=any(p.channels) and c.channel=e.manifest#>>'{router_profile_handoff,channel}'
        and c.profile_code=e.target_code and i.profile_code=e.target_code
        and c.selection_mode in ('DETERMINISTIC_INPUT_UNIQUE','DETERMINISTIC_POLICY','SEMANTIC_DESCRIPTOR')
        and c.selection_mode=r.payload->>'selection_mode'
        and c.selection_evidence=r.payload->'selection_receipt'
        and c.selection_sha256=encode(sha256(convert_to(c.selection_evidence::text,'UTF8')),'hex')
        and c.selection_evidence#>'{selection_evidence,map_scope}'=p.applicability_contract->'map_scope'
        and private.lf_map_scope_match_v1(p.applicability_contract->'map_scope',
          input_step.evidence_payload->'resolved_scope',e.manifest#>>'{router_profile_handoff,literal_request}',
          c.selection_mode='SEMANTIC_DESCRIPTOR')
        and r.payload->>'parent_execution_id'=p_execution_id
        and i.output=r.payload->'output' and i.output<>'null'::jsonb
        and nullif(btrim(i.evidence_ref),'')=r.payload->>'evidence_ref'
        and jsonb_typeof(semantic_result#>'{judge_v3_evidence,decision_checks,context_resolution_valid,source_refs}')='array'
        and semantic_result#>'{judge_v3_evidence,decision_checks,context_resolution_valid,source_refs}' ? i.evidence_ref
      ) is not true
    ) then
      hard:=hard||jsonb_build_array('semantic_judge_v2_not_pass');
    end if;$n$];
  IF cardinality(string_to_array(definition,edit[1]))<>2 THEN
    RAISE EXCEPTION 'Trust anchor mismatch';
  END IF;
  EXECUTE replace(definition,edit[1],edit[1]||edit[2]);
END
$candidate$;
