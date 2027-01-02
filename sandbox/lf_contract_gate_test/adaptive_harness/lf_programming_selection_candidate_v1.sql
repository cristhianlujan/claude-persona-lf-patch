-- Ensayo PG17 exclusivamente. Ejecutar en la transacción efímera de la prueba.
-- Sigue las guardas de #8629/#8632 y conserva el contrato de dos elecciones.
DO $candidate$
DECLARE
  selector regprocedure := 'public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)';
  invoker regprocedure := 'public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)';
  definition text;
  old_text text;
  new_text text;
BEGIN
  -- Match whole pairs. Never mix the map invoker with another selector.
  -- Third pair is the isolated composition with #8642 at e6a7c9c0.
  IF NOT EXISTS (
    SELECT FROM pg_proc s, pg_proc i
    WHERE s.oid=selector AND i.oid=invoker
      AND (encode(sha256(convert_to(s.prosrc,'UTF8')),'hex'),
           encode(sha256(convert_to(i.prosrc,'UTF8')),'hex')) IN (
       ('9229c71523f8ef48d0a12eb1bcc99e3841124fc11f7d16336837051d9872a30d',
        '2b42adbcfe9368384198b80f462a7b7be3b974c8fc346af6a75c89ae27fb130b'),
       ('af071dcbb720d0482e8f31439e900dd2e30159534d969a460f9ea78f1d79114e',
        '3f1e4547f22a4bcd920814418ece601929074aaf9f2e17af80e240b56965a8e5'),
       ('303abd93a7bc2db8854c24fe491d17a345cf311f89511ba888a07dd768cd67fc',
        '3f1e4547f22a4bcd920814418ece601929074aaf9f2e17af80e240b56965a8e5')))
  THEN RAISE EXCEPTION 'PROGRAMMING_DELIVERY_BASELINE_CHANGED'; END IF;
  definition:=pg_get_functiondef(selector);
  old_text:=$old$ IF p_decision IS NULL THEN$old$;
  new_text:=$new$
 -- Solo el contrato de entrega nativa. No cambia la detección por suscripción.
 IF p_decision IS NOT NULL AND NOT (p_decision ? 'legacy_block_code')
 AND EXISTS(SELECT FROM jsonb_array_elements(v_candidates) c
   JOIN public.lf_skill_selector_policy_v1 p ON p.skill_code=c->>'skill_code'
   WHERE p.profile_code=p_profile_code AND p.enabled AND p_channel=ANY(p.channels)
    AND p.applicability_contract#>'{native_spec_preparation,required_input}'='["execution_id","entrega","runtime"]'::jsonb)
 THEN
   IF jsonb_typeof(p_decision->'selected_skill_codes') IS DISTINCT FROM 'array' THEN
      RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_LIST_SCHEMA_INVALID');
   END IF;
   IF jsonb_typeof(p_decision->'reason') IS DISTINCT FROM 'string' THEN
      RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_REASON_MISSING');
   END IF;
   IF p_decision->'selected_skill_codes'<>'[]'::jsonb AND
      (jsonb_typeof(p_decision->'evidence_refs') IS DISTINCT FROM 'array'
        OR p_decision->>'review_mode' IS DISTINCT FROM 'CURRENT_CONTEXT_REVIEW') THEN
      RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_EVIDENCE_INVALID');
   END IF;
 END IF;
 IF p_decision IS NULL THEN$new$;
  IF cardinality(string_to_array(definition,old_text))<>2 THEN RAISE EXCEPTION 'SELECTOR_SCHEMA_DRIFT'; END IF;
  definition:=replace(definition,old_text,new_text);
  old_text:=$old$      v_selected:=v_selected||jsonb_build_array(v_item||jsonb_build_object($old$;
  new_text:=$new$      IF EXISTS(SELECT FROM public.lf_skill_selector_policy_v1 p
        WHERE p.profile_code=p_profile_code AND p.skill_code=k AND p.enabled AND p_channel=ANY(p.channels)
          AND p.applicability_contract#>'{native_spec_preparation,required_input}'='["execution_id","entrega","runtime"]'::jsonb)
      AND (
        -- Admite la referencia de Git o una sección real. La revisión exterior
        -- ya se ha comprobado. Las revisiones interiores opcionales deben coincidir.
        NOT EXISTS(SELECT FROM jsonb_array_elements(v_refs) evidence_ref
          WHERE (jsonb_typeof(evidence_ref)='string' AND evidence_ref#>>'{}'=v_item->>'source_ref')
             OR (jsonb_typeof(evidence_ref)='object' AND evidence_ref->>'skill_code'=k))
        OR EXISTS(SELECT FROM jsonb_array_elements(v_refs) evidence_ref WHERE NOT EXISTS (
          SELECT FROM jsonb_array_elements(v_candidates) c
          WHERE v_choices ? (c->>'skill_code')
            AND ((jsonb_typeof(evidence_ref)='string' AND evidence_ref#>>'{}'=nullif(c->>'source_ref',''))
             OR (jsonb_typeof(evidence_ref)='object' AND evidence_ref->>'skill_code'=c->>'skill_code'
              AND (NOT evidence_ref ? 'source_revision' OR evidence_ref->'source_revision'=c->'source_revision')
              AND (NOT evidence_ref ? 'descriptor_revision' OR evidence_ref->'descriptor_revision'=c->'source_revision')
              AND (NOT evidence_ref ? 'source_ref' OR evidence_ref->'source_ref'=c->'source_ref')
              AND ((evidence_ref->>'kind'='PURPOSE' AND evidence_ref->>'source_section'='description'
                    AND nullif(btrim(c#>>'{descriptor,description}'),'') IS NOT NULL)
                OR EXISTS(SELECT FROM jsonb_array_elements(CASE
                   WHEN jsonb_typeof(c#>'{descriptor,selection_evidence}')='array'
                   THEN c#>'{descriptor,selection_evidence}' ELSE '[]'::jsonb END) section
                   WHERE section->>'kind'=evidence_ref->>'kind'
                     AND section->>'source_section'=evidence_ref->>'source_section'
                     AND nullif(btrim(section->>'value'),'') IS NOT NULL)))))
        )
      ) THEN
        RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_EVIDENCE_INVALID',
          'skill_code',k,'next_action','SUBMIT_SKILL_SELECTION');
      END IF;
      v_selected:=v_selected||jsonb_build_array(v_item||jsonb_build_object($new$;
  IF cardinality(string_to_array(definition,old_text))<>2 THEN RAISE EXCEPTION 'SELECTOR_REFS_DRIFT'; END IF;
  EXECUTE replace(definition,old_text,new_text);
  definition:=pg_get_functiondef(invoker);
  old_text:=$old$ IF v_app_contract ? 'target_types' THEN$old$;
  new_text:=$new$ IF v_app_contract#>'{native_spec_preparation,required_input}'='["execution_id","entrega","runtime"]'::jsonb THEN
   -- El ámbito acreditado en 40 prevalece. Una pista sin resolver no es una
   -- declaración de módulo y el input del invocador no puede cambiar el ámbito.
   SELECT evidence_payload->'resolved_scope' INTO v_app_evidence
     FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id
      AND step_id='input_validate' AND status='STEP_PASS_WITH_EVIDENCE';
   v_app_evidence:=coalesce(nullif(v_app_evidence,'null'::jsonb),e.manifest#>'{router_profile_handoff,scope}');
   IF EXISTS(SELECT FROM (VALUES(v_app_evidence->'module_code'),(v_app_evidence->'resolved_module_code')) as target(value)
     WHERE target.value IS NOT NULL AND target.value<>'null'::jsonb AND
      (jsonb_typeof(target.value)<>'string' OR nullif(btrim(target.value#>>'{}'),'') IS NULL
       OR target.value IS DISTINCT FROM p_input#>'{entrega,modulo}')) THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_APPLICABILITY_NOT_ATTESTED',
       'next_action','RESOLVE_TARGET_FROM_INPUT_VALIDATE');
   END IF;
 END IF;
 IF v_app_contract ? 'target_types' THEN$new$;
  IF cardinality(string_to_array(definition,old_text))<>2 THEN RAISE EXCEPTION 'INVOKER_SCOPE_DRIFT'; END IF;
  EXECUTE replace(definition,old_text,new_text);
END $candidate$;
