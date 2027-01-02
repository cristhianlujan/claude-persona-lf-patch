-- Disposable fixture only. Each test child has a current operation pin,
-- a synthetic source, and an unused one-shot ticket issued for its parent.
DO $check$
DECLARE
  t record; s text; obj jsonb; evidence jsonb; authorized jsonb;
  subject jsonb; ref text; proof jsonb; result jsonb; first jsonb;
  projected jsonb; bad jsonb; test_case text; altered jsonb; model jsonb; report jsonb;
  active constant text:='ACTIVE_ENFORCEMENT';
  op constant text:='EJECUCION_INPUT_GOVERNANCE_LF';
BEGIN
  IF current_setting('server_version_num')::int/10000<>17 OR current_setting('listen_addresses')<>''
     OR to_regclass('supabase_migrations.schema_migrations') IS NOT NULL
     OR to_regclass('pg_temp.ig_cases') IS NULL OR to_regclass('pg_temp.ig_outcome') IS NULL THEN
    RAISE EXCEPTION 'Isolated PG17 required';
  END IF;
  IF (SELECT array_agg(kind ORDER BY kind) FROM pg_temp.ig_cases) IS DISTINCT FROM
     ARRAY['API','FLOW','MODULE','PROCESS'] THEN RAISE EXCEPTION 'Prepare one child per object type'; END IF;
  FOR t IN SELECT * FROM pg_temp.ig_cases ORDER BY kind LOOP
   BEGIN
    subject:=t.subject;
    proof:=jsonb_build_object('valid',true,'ticket',t.ticket);
    ref:='supabase://public.lf_operation_execution/'||t.child||'#resolve_screen';
    result:=public.lf_record_operation_step_core_v1(t.child,'resolve_screen',ref,'{}',t.parent,op,'CAPABILITY',
        active,active,active,proof,false,'public.fn_input_governance_execute(jsonb,text,uuid)');
    INSERT INTO ig_outcome VALUES(t.kind,'unconsumed',result->>'code'='IG_OBJECT_TICKET_INVALID');
    authorized:=public.lf_profile_skill_runtime_ticket_consume_v1(t.ticket,t.parent,'INPUT_GOVERNANCE_CONTEXT_PACK');
    INSERT INTO ig_outcome VALUES(t.kind,'single-use',
       authorized->'authorized'='true'::jsonb AND authorized->'request_body'=jsonb_build_object('consumer','RULE_REVIEW','objeto',subject)
       AND public.lf_profile_skill_runtime_ticket_consume_v1(t.ticket,t.parent,'INPUT_GOVERNANCE_CONTEXT_PACK')->'authorized'='false'::jsonb);
    obj:=public.fn_input_governance_execute(subject,'RULE_REVIEW',t.ticket);
    first:=jsonb_build_object('objeto',subject,'consumer','RULE_REVIEW','revision',obj->'revision',
       'snapshot_sha256',private.lf_sha256_jsonb_v1(obj->'snapshot'),
       'ticket_sha256',encode(sha256(convert_to(t.ticket::text,'UTF8')),'hex'));
    model:=public.fn_input_governance_curator_materialize_v1(subject,'RULE_REVIEW',t.ticket);
    report:=public.fn_input_governance_validator_commit_v1(subject,'RULE_REVIEW',t.ticket,model->'propuesta');
    INSERT INTO ig_outcome VALUES(t.kind,'independent-producer',obj->>'status'='OBJECT_REVIEW_REQUIRED'
      AND model->>'status'='PROPOSED' AND report->>'status'='VALIDATED' AND report->'continuation_allowed'='false'::jsonb);

    ref:='supabase://public.lf_operation_execution/'||t.child||'#execute_input_governance';
    proof:=jsonb_build_object('valid',true,'ticket',t.ticket,'propuesta',model->'propuesta');
    result:=public.lf_record_operation_step_core_v1(t.child,'execute_input_governance',ref,first||(report-'failures'),t.parent,op,
      'CAPABILITY',active,active,active,proof,false,'public.fn_input_governance_validator_commit_v1(jsonb,text,uuid,jsonb)');
    INSERT INTO ig_outcome VALUES(t.kind,'order',result->>'code'='IG_RESOLUTION_MISSING_OR_CHANGED'
      AND NOT EXISTS(SELECT FROM public.lf_operation_execution_steps WHERE execution_id=t.child));
    UPDATE public.lf_operation_execution SET manifest=jsonb_set(manifest,'{router_profile_handoff,scope,target_code}','"FOREIGN"')
      WHERE execution_id=t.parent;
    result:=public.lf_record_operation_step_core_v1(t.child,'resolve_screen',
      'supabase://public.lf_operation_execution/'||t.child||'#resolve_screen',first,t.parent,op,'CAPABILITY',
      active,active,active,proof-'propuesta',false,'public.fn_input_governance_execute(jsonb,text,uuid)');
    INSERT INTO ig_outcome VALUES(t.kind,'parent-scope-drift',result->>'code'='IG_OBJECT_BINDING_INVALID');
    UPDATE public.lf_operation_execution SET manifest=jsonb_set(manifest,'{router_profile_handoff,scope,target_code}',subject->'codigo')
      WHERE execution_id=t.parent;
    FOREACH s IN ARRAY ARRAY['resolve_screen','execute_input_governance'] LOOP
      SELECT private.lf_harness_effective_step_contract_v1(e,s) INTO projected
       FROM public.lf_operation_execution e WHERE e.execution_id=t.child;
      evidence:=first;
      proof:=jsonb_build_object('valid',true,'ticket',t.ticket);
      IF s='execute_input_governance' THEN
        evidence:=evidence||(report-'failures');
        proof:=proof||jsonb_build_object('propuesta',model->'propuesta');
      END IF;
      ref:='supabase://public.lf_operation_execution/'||t.child||'#'||s;
      IF s='execute_input_governance' THEN
        FOREACH test_case IN ARRAY ARRAY['wrong-digest','foreign-ticket','stale-proposal','mixed','caller-grant','source-drift'] LOOP
          bad:=evidence; altered:=proof;
          CASE test_case
            WHEN 'wrong-digest' THEN bad:=bad||jsonb_build_object('receipt_sha256',repeat('a',64));
            WHEN 'foreign-ticket' THEN
              altered:=altered||jsonb_build_object('ticket',(SELECT ticket FROM pg_temp.ig_cases WHERE child<>t.child ORDER BY kind LIMIT 1));
            WHEN 'stale-proposal' THEN altered:=jsonb_set(altered,'{propuesta,failures}','["STALE"]');
            WHEN 'mixed' THEN bad:=bad||'{"pantalla_id":9}'::jsonb;
            WHEN 'caller-grant' THEN bad:=bad||'{"effect_authority":true}'::jsonb;
            WHEN 'source-drift' THEN
              UPDATE public.lf_operation_execution SET checkpoint_payload=jsonb_set(checkpoint_payload,'{ig_source,version}','2')
                WHERE execution_id=t.child;
          END CASE;
          result:=public.lf_record_operation_step_core_v1(t.child,s,ref,bad,t.parent,op,'CAPABILITY',
            active,active,active,altered,false,projected#>>'{contract,resolver_ref}');
          INSERT INTO ig_outcome VALUES(t.kind,test_case,result->>'outcome'='BLOCKED'
            AND result->>'code'=CASE test_case WHEN 'mixed' THEN 'IG_OBJECT_BINDING_INVALID'
              WHEN 'stale-proposal' THEN 'IG_RECEIPT_NOT_VALIDATED' WHEN 'foreign-ticket' THEN 'IG_OBJECT_TICKET_INVALID'
              WHEN 'source-drift' THEN 'IG_SOURCE_UNAVAILABLE' ELSE 'IG_EVIDENCE_MISMATCH' END
            AND NOT EXISTS(SELECT FROM public.lf_operation_execution_steps WHERE execution_id=t.child AND step_id=s));
          IF test_case='source-drift' THEN
            UPDATE public.lf_operation_execution SET checkpoint_payload=jsonb_set(checkpoint_payload,'{ig_source}',obj->'snapshot')
             WHERE execution_id=t.child;
          END IF;
        END LOOP;
      END IF;
      INSERT INTO ig_outcome VALUES(t.kind,'projection-'||s,
        projected->>'source'='PINNED_REVISION'
        AND projected#>'{binding,required_evidence_keys}'=projected#>'{contract,required_evidence_keys}'
        AND NOT (projected#>'{binding,required_evidence_keys}' ? 'pantalla_id')
        AND projected#>'{binding,required_evidence_keys}' ? 'objeto');
      result:=public.lf_record_operation_step_core_v1(t.child,s,ref,evidence,t.parent,op,'CAPABILITY',
        active,active,active,proof,false,projected#>>'{contract,resolver_ref}');
      INSERT INTO ig_outcome VALUES(t.kind,'record-'||s,
        result->>'status'='STEP_PASS_WITH_EVIDENCE' AND EXISTS(
          SELECT FROM public.lf_operation_execution_steps es WHERE es.execution_id=t.child AND es.step_id=s
          AND es.evidence_payload @> evidence AND position(t.ticket::text in es.evidence_payload::text)=0
          AND NOT es.evidence_payload ?| ARRAY['snapshot','propuesta','pantalla_id']));
      result:=public.lf_record_operation_step_core_v1(t.child,s,ref,evidence,t.parent,op,'CAPABILITY',
        active,active,active,proof,false,projected#>>'{contract,resolver_ref}');
      INSERT INTO ig_outcome VALUES(t.kind,'resume-'||s,result->'replay'='true'::jsonb);
    END LOOP;
    INSERT INTO ig_outcome VALUES(t.kind,'no-implicit-closure',
     (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id=t.child)=2
     AND (SELECT count(*) FROM public.lf_operation_execution
          WHERE execution_id IN (t.child,t.parent) AND status='IN_PROGRESS')=2);
   EXCEPTION WHEN OTHERS THEN
     INSERT INTO ig_outcome VALUES(t.kind,'inspect-producer-'||SQLSTATE,false);
   END;
  END LOOP;
  -- A screen needs the original screen keys, even when the object branch is projected.
  evidence:='{"pantalla_id":123,"screen_code":"FIXTURE","consumer":"MANUAL"}'::jsonb;
  proof:='{"valid":true,"server_assertions":["canonical_subject_bound","required_evidence_keys_present"]}'::jsonb;
  INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest)
    VALUES('FIX-IG-SCREEN',op,'CAPABILITY','EDGE_FN_INPUT_GOVERNANCE_AGENT_V1','IN_PROGRESS','{}');
  FOREACH s IN ARRAY ARRAY['resolve_screen','execute_input_governance'] LOOP
    bad:=CASE s WHEN 'resolve_screen' THEN jsonb_build_object('worker_spec_sha256',repeat('c',64))
         ELSE jsonb_build_object('status','READY','output_sha256',repeat('b',64)) END;
    result:=public.lf_record_operation_step_core_v1('FIX-IG-SCREEN',s,'fixture://screen/'||s,
       (evidence-'screen_code')||bad,'FIX-IG-SCREEN',op,'CAPABILITY',active,active,active,proof,false,'fixture');
    INSERT INTO ig_outcome VALUES('SCREEN','required-'||s,result->>'code'='REQUIRED_EVIDENCE_MISSING');
    result:=public.lf_record_operation_step_core_v1('FIX-IG-SCREEN',s,'fixture://screen/'||s,
       evidence||bad,'FIX-IG-SCREEN',op,'CAPABILITY',active,active,active,proof,false,'fixture');
    INSERT INTO ig_outcome VALUES('SCREEN','restored-'||s,result->>'status'='STEP_PASS_WITH_EVIDENCE');
  END LOOP;
  SELECT jsonb_agg(jsonb_build_array(kind,scenario) ORDER BY kind,scenario) INTO bad
    FROM ig_outcome WHERE passed IS NOT TRUE;
  IF bad IS NOT NULL THEN RAISE EXCEPTION 'Review IG failures %',bad; END IF;
END
$check$;
