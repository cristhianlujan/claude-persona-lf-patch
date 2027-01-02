-- Destructive projection in a disposable PG17 fixture ONLY. Never installed by Train.
-- Require a clean, unbound test recorder. Roll back the whole fixture.
DO $projection$
DECLARE
  op constant text := 'EJECUCION_INPUT_GOVERNANCE_LF';
  prior constant text := 'd8fa7ac25fd0e9fb80ef3da876367f34cf44f5ec9473fcaebed647d3ec5680a8';
  old_steps constant jsonb := '{"resolve_screen":"d467e25cf9e19099414eca145ca082b264d5efa816e6b9b665ad5433b38ed78e","execute_input_governance":"4aac7e3e6d7f173d8d0db315b313dc3869f3501c6cde6110656d989946d0b69f"}';
  core constant regprocedure := 'public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure;
  effective constant regprocedure := 'private.lf_harness_effective_step_contract_v1(public.lf_operation_execution,text)'::regprocedure;
  recorder text := pg_get_functiondef(core);
  projection text := pg_get_functiondef(effective);
  material jsonb;
  projected jsonb;
  candidate public.lf_operation_contracts%ROWTYPE;
  acl jsonb;
BEGIN
  IF current_setting('server_version_num')::int/10000<>17 OR current_setting('listen_addresses')<>''
     OR to_regclass('supabase_migrations.schema_migrations') IS NOT NULL
     OR to_regclass('pg_temp.ig_cases') IS NULL
     OR EXISTS (SELECT FROM public.lf_operation_execution WHERE operation_code=op AND status='IN_PROGRESS') THEN
    RAISE EXCEPTION 'Use an empty isolated IG projection transaction';
  END IF;
  IF EXISTS (SELECT FROM public.lf_operation_contracts c WHERE c.operation_code<>op
      AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
      AND (position(encode(sha256(convert_to(recorder,'UTF8')),'hex') in c.allowed::text)>0
        OR position(encode(sha256(convert_to(projection,'UTF8')),'hex') in c.allowed::text)>0))
    THEN RAISE EXCEPTION 'IG_SHARED_RECORDER_PINNED'; END IF;
  IF encode(sha256(convert_to(recorder,'UTF8')),'hex')<>'50d04165004ff1fb4c8301a8f59822ad64967f211dd4eb90dcf86b49af5dd656'
     OR encode(sha256(convert_to(projection,'UTF8')),'hex')<>'a7e4f00f457f9bb0acf92907dfff194672c19c2c8a511dc153b7a0773fe7e6e4'
     OR private.lf_step_contract_set_v1(op) IS DISTINCT FROM old_steps THEN
    RAISE EXCEPTION 'Rebase the IG fixture against the current recorder and step pins';
  END IF;
  SELECT jsonb_object_agg(oid,to_jsonb(proacl)) INTO acl FROM pg_proc WHERE oid IN (core,effective);
  SELECT * INTO STRICT candidate FROM public.lf_operation_contracts
   WHERE operation_code=op AND contract_code='CONTRACT-EJECUCION-INPUT-GOVERNANCE-LF-v0.2' AND status='CANDIDATO_READ_ONLY';
  material:=private.lf_operation_candidate_revision_material_v1(op,prior,
    'CONTRACT-EJECUCION-INPUT-GOVERNANCE-LF-v0.1',candidate.contract_code,candidate.contract_sha);
  projected:=material#>'{contracts,0}';
  UPDATE public.lf_operation_contracts SET status='SUPERSEDED'
    WHERE operation_code=op AND status='ACTIVE_ENFORCEMENT';
  UPDATE public.lf_operation_contracts SET status=projected->>'status',contract_sha=projected->>'contract_sha'
    WHERE operation_code=op AND contract_code=candidate.contract_code;
  IF private.lf_operation_revision_material_v1(op) IS DISTINCT FROM material THEN
    RAISE EXCEPTION 'IG projection drift'; END IF;

  -- Override only the object view. No reliance on request text or a caller
  -- assertion of scope. The frozen screen view stays on the original path.
  projection:=replace(projection,' IF v_contract IS NULL THEN',$project$
 IF p_exec.operation_code='EJECUCION_INPUT_GOVERNANCE_LF' AND p_exec.manifest ? 'ig_subject' THEN
   SELECT to_jsonb(s)||variant.step||jsonb_build_object('contract_code',c.contract_code,'output_payload',variant.step->'required_evidence_keys'),
          to_jsonb(j), (to_jsonb(b)-'created_at'-'updated_at')||
          jsonb_build_object('required_evidence_keys',variant.step->'required_evidence_keys')
     INTO v_contract,v_judge,v_binding
     FROM public.lf_operation_contracts c
     JOIN public.lf_operation_step_contracts s USING(operation_code)
     JOIN public.lf_operation_step_judge_bindings b USING(operation_code,step_id,step_order)
     JOIN public.lf_operation_judges j ON j.operation_code=c.operation_code AND j.judge_code=b.judge_code
     CROSS JOIN LATERAL (SELECT c.allowed#>ARRAY['object_review','steps',p_step_id] AS step) variant
    WHERE c.operation_code=p_exec.operation_code AND c.status='ACTIVE_ENFORCEMENT'
      AND s.status=c.status AND b.status=c.status AND j.status=c.status
      AND c.contract_code='CONTRACT-EJECUCION-INPUT-GOVERNANCE-LF-v0.2'
      AND s.step_id=p_step_id AND s.mini_judge_code=b.judge_code AND variant.step IS NOT NULL
      AND p_exec.manifest#>>'{ig_subject,execution_id}'=p_exec.execution_id
      AND c.allowed#>'{object_review,target_types}' ? (p_exec.manifest#>>'{ig_subject,tipo}')
      AND (private.lf_execution_pin_current_v1(p_exec.execution_id,'OPERATION_REVISION')).pin_sha256
          =public.lf_operation_revision_sha256_v1(c.operation_code)
      AND (private.lf_execution_pin_current_v1(p_exec.execution_id,'STEP_CONTRACT_SET')).pin_sha256
          =private.lf_sha256_jsonb_v1(private.lf_step_contract_set_v1(c.operation_code));
   IF v_contract IS NULL THEN
     RETURN jsonb_build_object('source','UNDETERMINED','contract',null,'binding',null,'judge',null);
   END IF;
   v_source:='PINNED_REVISION';
 ELSIF v_contract IS NULL THEN$project$);
  projection:=replace(projection,' SELECT to_jsonb(b) - ''created_at'' - ''updated_at'' INTO v_binding',
   ' IF v_binding IS NULL THEN SELECT to_jsonb(b) - ''created_at'' - ''updated_at'' INTO v_binding');
  projection:=replace(projection,' RETURN jsonb_build_object(''source'', v_source,',
   ' END IF; RETURN jsonb_build_object(''source'', v_source,');

  -- Resolve server evidence before the existing replay, predecessor and
  -- judgment checks. Never persist the transient ticket or source snapshot.
  recorder:=replace(recorder,'  if v_execution.operation_code=''CREACION_PERFIL_LF'' then
  select count(*) into v_judge_count',$ig$
  IF v_execution.operation_code='EJECUCION_INPUT_GOVERNANCE_LF' THEN
   IF v_execution.manifest ? 'ig_subject' THEN
    DECLARE
      spec jsonb; step jsonb; ticket uuid; resolved jsonb; expected jsonb; confirmed jsonb;
      subject jsonb:=v_execution.manifest->'ig_subject';
      revision text:=public.lf_operation_revision_sha256_v1(v_execution.operation_code);
      errors text[]:='{}';
    BEGIN
      SELECT allowed->'object_review' INTO spec FROM public.lf_operation_contracts c
       WHERE operation_code=v_execution.operation_code AND contract_code='CONTRACT-EJECUCION-INPUT-GOVERNANCE-LF-v0.2'
         AND status='ACTIVE_ENFORCEMENT' AND contract_sha=private.lf_sha256_jsonb_v1(to_jsonb(c)-ARRAY[
            'contract_sha','created_at','updated_at','created_by_execution_id','updated_by_execution_id']);
      step:=spec#>ARRAY['steps',p_step_id];
      IF (step IS NOT NULL AND spec->>'consumer'='RULE_REVIEW'
          AND spec @> '{"production_authorized":false,"promotion_authorized":false,"effect_authority":false,"continuation_allowed":false}'::jsonb
          AND spec->>'interface_code'='INPUT_GOVERNANCE_OBJECT_V1'
          AND NOT (v_execution.manifest ?| ARRAY['pantalla_id','screen_code','run_id'])
          AND NOT (v_execution.checkpoint_payload->'ig_source' ?| ARRAY['pantalla_id','screen_code','run_id'])
          AND EXISTS (SELECT FROM public.lf_operation_execution parent
            WHERE parent.execution_id=v_execution.created_by_execution_id
              AND parent.operation_code=spec->>'parent_operation' AND parent.status='IN_PROGRESS'
              AND parent.manifest#>'{router_profile_handoff,profile_execution_allowed}'='true'::jsonb
              AND parent.manifest#>>'{router_profile_handoff,profile_code}'=parent.target_code
              AND parent.manifest#>>'{router_profile_handoff,scope,resolution_status}'='RESOLVED'
              AND parent.manifest#>>'{router_profile_handoff,scope,target_type}'=subject->>'tipo'
              AND parent.manifest#>>'{router_profile_handoff,scope,target_code}'=subject->>'codigo'
              AND parent.manifest#>>'{router_profile_handoff,scope,instancia}'=subject->>'instancia')
          AND spec->'target_types' ? (subject->>'tipo') AND subject->>'execution_id'=p_execution_id
          AND v_execution.target_code='EDGE_FN_INPUT_GOVERNANCE_AGENT_V1'
          AND v_execution.created_by_execution_id=p_actor_execution_id
          AND p_evidence_ref='supabase://public.lf_operation_execution/'||p_execution_id||'#'||p_step_id
          AND p_recorder_name=step->>'resolver_ref'
          AND v_contract.mini_judge_code=v_binding.judge_code
          AND v_contract.status='ACTIVE_ENFORCEMENT' AND v_binding.status=v_contract.status
          AND p_judge_status=v_contract.status AND NOT p_close_on_report_output) IS NOT TRUE
        THEN errors:=array_append(errors,'IG_CHILD_SCOPE'); END IF;
      IF (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256 IS DISTINCT FROM revision
         OR (private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).pin_sha256 IS DISTINCT FROM
            private.lf_sha256_jsonb_v1(private.lf_step_contract_set_v1(v_execution.operation_code))
        THEN errors:=array_append(errors,'IG_STALE_ADMISSION'); END IF;
      IF public.lf_qualification_current_v1('OPERATION',v_execution.operation_code,revision) IS NOT TRUE
        THEN errors:=array_append(errors,'IG_OPERATION_UNQUALIFIED'); END IF;
      IF (p_trust_validation->'valid'='true'::jsonb AND p_trust_validation->>'ticket' ~
          '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
          AND p_trust_validation-ARRAY['ticket','valid','propuesta']='{}'::jsonb
          AND NOT (p_evidence_payload ?| ARRAY['ticket','screen_code','pantalla_id','propuesta'])) IS NOT TRUE
        THEN errors:=array_append(errors,'IG_PROOF_INVALID'); END IF;
      IF cardinality(errors)>0 THEN
        RETURN jsonb_build_object('outcome','BLOCKED','code','IG_OBJECT_BINDING_INVALID','failures',errors,'durable',false);
      END IF;
      ticket:=(p_trust_validation->>'ticket')::uuid;
      BEGIN
        resolved:=public.fn_input_governance_execute(subject,'RULE_REVIEW',ticket);
      EXCEPTION WHEN raise_exception THEN
        IF SQLERRM NOT IN ('IG_OBJECT_TICKET_INVALID','INVALID_OBJECT_SCOPE','INVALID_OBJECT_IDENTITY') THEN RAISE; END IF;
        RETURN jsonb_build_object('outcome','BLOCKED','code',SQLERRM,'durable',false);
      END;
      IF resolved->>'status' IS DISTINCT FROM 'OBJECT_REVIEW_REQUIRED' THEN
        RETURN jsonb_build_object('outcome','BLOCKED','code','IG_SOURCE_UNAVAILABLE',
          'failures',resolved->'failures','durable',false);
      END IF;
      expected:=jsonb_build_object('objeto',subject,'consumer','RULE_REVIEW','revision',resolved->'revision',
        'snapshot_sha256',private.lf_sha256_jsonb_v1(resolved->'snapshot'),
        'ticket_sha256',encode(sha256(convert_to(ticket::text,'UTF8')),'hex'));
      IF p_step_id='execute_input_governance' THEN
        IF NOT EXISTS (SELECT FROM public.lf_operation_execution_steps es
            WHERE es.execution_id=p_execution_id AND es.step_id='resolve_screen' AND es.step_order=10
              AND es.status=v_binding.clean_result_value AND es.evidence_payload @> expected AND es.evidence_payload->'objeto'=subject
              AND es.evidence_payload->>'derived_by_judge'=v_binding.judge_code) THEN
          RETURN jsonb_build_object('outcome','BLOCKED','code','IG_RESOLUTION_MISSING_OR_CHANGED','durable',false);
        END IF;
        confirmed:=public.fn_input_governance_validator_commit_v1(subject,'RULE_REVIEW',ticket,p_trust_validation->'propuesta');
        IF (confirmed @> (step->'pass_condition') AND confirmed->'objeto'=subject
          AND confirmed->>'consumer'='RULE_REVIEW' AND confirmed->>'receipt_sha256' ~ '^[a-f0-9]{64}$') IS NOT TRUE THEN
          RETURN jsonb_build_object('outcome','BLOCKED','code','IG_RECEIPT_NOT_VALIDATED',
            'failures',confirmed->'failures','durable',false);
        END IF;
        expected:=expected||(confirmed-'failures');
      END IF;
      IF p_evidence_payload IS DISTINCT FROM expected THEN
        RETURN jsonb_build_object('outcome','BLOCKED','code','IG_EVIDENCE_MISMATCH','durable',false);
      END IF;
      v_binding.required_evidence_keys:=step->'required_evidence_keys';
      p_trust_validation:=jsonb_build_object('valid',true,
        'server_assertions',jsonb_build_array('canonical_subject_bound','required_evidence_keys_present'),
        'server_hard_fails','[]'::jsonb);
    END;
   ELSIF p_evidence_payload ? 'objeto' OR p_evidence_payload->>'consumer'='RULE_REVIEW'
         OR p_trust_validation ? 'ticket' THEN
     RETURN jsonb_build_object('outcome','BLOCKED','code','IG_CHILD_REQUIRED','durable',false);
   END IF;
  END IF;
  if v_execution.operation_code='CREACION_PERFIL_LF' then
  select count(*) into v_judge_count$ig$);
  IF position('IG_OBJECT_BINDING_INVALID' in recorder)=0 OR position('variant.step' in projection)=0 THEN
    RAISE EXCEPTION 'Check the current recorder and projection anchors'; END IF;
  EXECUTE projection;
  EXECUTE recorder;
  IF pg_get_functiondef(core) IS DISTINCT FROM recorder OR pg_get_functiondef(effective) IS DISTINCT FROM projection
    OR acl IS DISTINCT FROM (SELECT jsonb_object_agg(oid,to_jsonb(proacl)) FROM pg_proc WHERE oid IN (core,effective))
    OR private.lf_step_contract_set_v1(op) IS DISTINCT FROM old_steps
    OR public.lf_operation_revision_sha256_v1(op)=prior
    THEN RAISE EXCEPTION 'Reconcile projection, recorder, grants and screen bindings'; END IF;
END
$projection$;
