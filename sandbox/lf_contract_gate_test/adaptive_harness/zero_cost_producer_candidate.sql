-- Inert successor candidate; loaded only by the existing disposable PG17 test.
-- No activation, grants, policy publication or change to the installed producer.
-- The existing D03 VERIFIED_LEDGER_READBACK branch supplies source observations.
CREATE FUNCTION private.lf_execution_facts_zero_cost_candidate_v1(p_execution_id text,p_stage text)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=pg_catalog,private AS $fn$
DECLARE
 f jsonb; own0 jsonb; vals jsonb; e public.lf_operation_execution%ROWTYPE;
 c jsonb; req text; mode0 text; p private.lf_execution_pins_v1; n integer;
 r private.lf_execution_transition_receipts_v1%ROWTYPE; ctx jsonb; output0 jsonb;
 prepared jsonb; src jsonb; k text; keys0 text[];
 newkeys text[]:=ARRAY['runtime_real_autorizado','costo_cero_acreditado',
   'evidencia_sustituta','bypass_generador','atestacion_requerida_disponible'];
BEGIN
 f:=private.lf_execution_facts_minor_v1(p_execution_id,p_stage);
 IF f->>'outcome' IS DISTINCT FROM 'RESOLVED' THEN RETURN f; END IF;
 -- Keep all older fields and types. New unresolved facts are JSON null.
 SELECT jsonb_object_agg(x,'null'::jsonb) INTO vals FROM unnest(newkeys) x;
 own0:=f->'resolved';
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF FOUND AND e.status='IN_PROGRESS' AND p_stage IS NOT NULL THEN
   p:=private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION');
   mode0:=own0->>'native_executor_mode';
   -- Existing admission receipt is writer-produced, not caller p_facts.
   IF p.seq IS NOT NULL AND p.pin_sha256=public.lf_operation_revision_sha256_v1(e.operation_code)
      AND e.manifest#>'{executor_admission_receipt,admitted}'='true'::jsonb
      AND e.manifest#>>'{executor_admission_receipt,executor_mode}'=mode0
      AND e.manifest#>>'{executor_admission_receipt,profile_code}'=e.target_code
      AND e.manifest#>>'{executor_admission_receipt,code}'='PROFILE_EXECUTION_NATIVE_MODE_ADMITTED'
      AND e.manifest#>'{executor_admission_receipt,remote_runtime_required}'='false'::jsonb
      AND mode0 IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN
     SELECT count(*),jsonb_agg(x.allowed->'zero_cost_runtime_v1')->0 INTO n,c
     FROM public.lf_operation_contracts x WHERE x.operation_code=e.operation_code
      AND x.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
      AND x.allowed ? 'zero_cost_runtime_v1';
     IF n=1 AND c->>'schema_version'='LF_ZERO_COST_RUNTIME_ADMISSION_CANDIDATE_V1'
       AND c#>>'{pre_invocation,lifecycle_stage}'=p_stage
       AND c#>>'{pre_invocation,harness_action}' IN ('ADMIT','ENTER')
       AND jsonb_typeof(c#>ARRAY['modes',mode0,'attestation_requirement'])='string'
       AND c#>>ARRAY['modes',mode0,'attestation_requirement'] IN ('REQUIRED','NOT_REQUIRED')
       AND nullif(c#>>ARRAY['modes',mode0,'requirement_authority_ref'],'') IS NOT NULL THEN
       req:=c#>>ARRAY['modes',mode0,'attestation_requirement'];
       -- Match one sealed occurrence for the exact stage/action and pinned revision.
       SELECT count(*) INTO n FROM private.lf_execution_transition_receipts_v1 x
       WHERE x.execution_id=p_execution_id AND x.stage=p_stage
       AND x.step_id=c#>>'{pre_invocation,step_id}' AND x.event=c#>>'{pre_invocation,harness_action}'
       AND x.decision_material#>>'{occurrence_binding,phase}'='PREPARED'
       AND x.occurrence->>'operation_revision_sha256'=p.pin_sha256;
       IF n=1 THEN
         SELECT * INTO STRICT r FROM private.lf_execution_transition_receipts_v1 x
         WHERE x.execution_id=p_execution_id AND x.stage=p_stage
         AND x.step_id=c#>>'{pre_invocation,step_id}' AND x.event=c#>>'{pre_invocation,harness_action}'
         AND x.decision_material#>>'{occurrence_binding,phase}'='PREPARED'
         AND x.occurrence->>'operation_revision_sha256'=p.pin_sha256;
         ctx:=public.lf_execution_stage_context_v1(p_execution_id,r.step_id,r.event);
         IF ctx#>>'{harness,producer_binding,state}'='DECLARATION_VERIFIED'
          AND jsonb_typeof(ctx#>'{harness,producer_binding,normative_outputs}')='array' THEN
           SELECT count(*),jsonb_agg(x)->0 INTO n,output0
           FROM jsonb_array_elements(ctx#>'{harness,producer_binding,normative_outputs}') x
           WHERE x->>'output_code'=c#>>'{pre_invocation,output_code}'
            AND x#>>'{material_source,mode}'='VERIFIED_LEDGER_READBACK';
           -- No recursive PIP fallback: only declared independent source readback.
           IF n=1 THEN
             prepared:=private.lf_harness_prepare_fact_material_candidate_v1(
                p_execution_id,r.step_id,r.event,r.receipt_sha256,output0->>'output_code');
             src:=prepared#>'{material,facts}';
             keys0:=ARRAY['runtime_real_autorizado','costo_cero_acreditado',
                'openai_api_live','evidencia_sustituta','bypass_generador'];
             IF req='REQUIRED' THEN keys0:=keys0||ARRAY['atestacion_requerida_disponible']; END IF;
             -- No partial safe tuple: bad or absent observations remain unknown.
             IF prepared->>'state'='MATERIAL_PREPARED'
              AND prepared->'persisted'='false'::jsonb
              AND prepared->'effect_authority'='false'::jsonb
              AND jsonb_typeof(src)='object'
              AND (SELECT array_agg(x ORDER BY x) FROM jsonb_object_keys(src) x)
               =(SELECT array_agg(x ORDER BY x) FROM unnest(keys0) x)
              AND NOT EXISTS(SELECT 1 FROM unnest(keys0) x
                 WHERE jsonb_typeof(src#>ARRAY[x,'value']) IS DISTINCT FROM 'boolean')
              AND src#>'{openai_api_live,value}'=own0->'openai_api_live' THEN
               FOREACH k IN ARRAY newkeys LOOP
                 IF k='atestacion_requerida_disponible' AND req='NOT_REQUIRED' THEN
                   -- This is the explicit contract disposition, not provider attestation.
                   vals:=jsonb_set(vals,ARRAY[k],'true'::jsonb);
                 ELSE vals:=jsonb_set(vals,ARRAY[k],src#>ARRAY[k,'value']); END IF;
               END LOOP;
             END IF;
           END IF;
         END IF;
       END IF;
     END IF;
   END IF;
 END IF;
 f:=jsonb_set(f,'{resolved}',own0||vals);
 RETURN jsonb_set(f,'{resolved_count}',to_jsonb((SELECT count(*) FROM jsonb_each(f->'resolved') x WHERE x.value<>'null'::jsonb)));
END $fn$;
REVOKE ALL ON FUNCTION private.lf_execution_facts_zero_cost_candidate_v1(text,text)
 FROM PUBLIC,anon,authenticated,service_role;
