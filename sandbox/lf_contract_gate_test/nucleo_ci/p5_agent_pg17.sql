-- P5a isolated fixture. No production qualifications or effect authority.
CREATE FUNCTION pg_temp.p5_caller() RETURNS jsonb LANGUAGE sql AS $$
 SELECT '{"method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","repository":"fixture/repo",
 "workflow_ref":"fixture/repo/.github/workflows/native.yml@refs/heads/main","run_id":"9001"}'::jsonb||jsonb_build_object('workflow_sha',repeat('a',40))
$$;
CREATE FUNCTION pg_temp.p5_descriptor(n text,l text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('schema_version','LF_HARNESS_AGENT_DESCRIPTOR_V1','agent_type','fixture-type-'||n,
 'interface_major',1,'formats',jsonb_build_object('request',jsonb_build_array('fixture-request-'||n),'result',jsonb_build_array('fixture-result-'||n)),
 'compatible_lanes',jsonb_build_array(l),'receiver_ref','fixture:receiver-'||n,'resume_supported',n='a')
$$;
CREATE FUNCTION pg_temp.p5_register(n text,l text) RETURNS void LANGUAGE sql AS $$
 INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
 VALUES('AGENT','fixture-agent-'||n,private.lf_agent_contract_v1('fixture-agent-'||n),pg_temp.p5_descriptor(n,l))
$$;
CREATE FUNCTION pg_temp.p5_activate(n text) RETURNS void LANGUAGE plpgsql AS $$
DECLARE r private.lf_component_revisions_v1; q uuid:=gen_random_uuid();
BEGIN
 SELECT * INTO STRICT r FROM private.lf_component_revisions_v1 WHERE component_type='AGENT' AND component_code='fixture-agent-'||n;
 INSERT INTO public.lf_qualification_receipts VALUES(q,'AGENT',r.component_code,'LF_COMPONENT_QUALIFICATION_V1',r.revision_sha256,r.contract_sha256,'FIXTURE',NULL,now());
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status)
 VALUES('fixture-p5-promotion-'||n,'P4_FIXTURE','CAPABILITY',r.component_code,'IN_PROGRESS');
 INSERT INTO private.lf_component_activations_v1(component_type,component_code,consumer_scope,revision_sha256,qualification_id,promotion_execution_id)
 VALUES('AGENT',r.component_code,'MODULO.D06',r.revision_sha256,q,'fixture-p5-promotion-'||n);
END $$;
CREATE FUNCTION pg_temp.p5_resolve(n text,l text,o text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.lf_harness_agent_resolve_v1('ZZT-P5-'||n,l,o,pg_temp.p5_caller())
$$;
DO $setup$
DECLARE n text; l text; o text; detail0 text; rep jsonb;
BEGIN
 FOREACH n IN ARRAY ARRAY['a','b'] LOOP
  l:='fixture:lane-'||n; o:='fixture:owner-'||n;
  INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest)
  VALUES('ZZT-P5-'||n,'P4_FIXTURE','CAPABILITY','P5','IN_PROGRESS',
   jsonb_build_object('caller_repository','fixture/repo','caller_workflow_ref',pg_temp.p5_caller()->>'workflow_ref',
   'governed_caller_method',pg_temp.p5_caller()->>'method'));
  INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
  VALUES('ZZT-P5-'||n,'OPERATION_REVISION','P4_FIXTURE',repeat('a',64),'{}','E1'),
        ('ZZT-P5-'||n,'OWNER_LANE',l,private.lf_sha256_jsonb_v1(jsonb_build_object('lane',l,'owner',o)),jsonb_build_object('owner',o),'E1');
  PERFORM pg_temp.p5_register(n,l);
 END LOOP;
 BEGIN
  INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
  VALUES('AGENT','fixture-agent-invalid',private.lf_agent_contract_v1('fixture-agent-invalid'),'{}');
  RAISE EXCEPTION 'P5A_INVALID_DESCRIPTOR_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE 'LF_AGENT_COMPONENT_ADMISSION_INVALID:%' THEN RAISE; END IF;
  GET STACKED DIAGNOSTICS detail0=PG_EXCEPTION_DETAIL;
  rep:=detail0::jsonb;
  IF (rep->>'failure_count')::int<7 OR EXISTS(SELECT FROM jsonb_array_elements(rep->'failures') f WHERE coalesce(f->>'action','')='') THEN RAISE EXCEPTION 'P5A_ADMISSION_REPORT %',rep; END IF;
 END;
END $setup$;
CREATE TEMP TABLE p5_responses(name text PRIMARY KEY, result jsonb);
INSERT INTO p5_responses VALUES('unqualified',pg_temp.p5_resolve('a','fixture:lane-a','fixture:owner-a'));
DO $$ BEGIN PERFORM pg_temp.p5_activate('a'); PERFORM pg_temp.p5_activate('b'); END $$;
CREATE TEMP TABLE p5_before AS SELECT
 (SELECT count(*) FROM private.lf_execution_pins_v1) pins,
 (SELECT count(*) FROM private.lf_harness_dispatch_v1) dispatches,
 (SELECT count(*) FROM private.lf_execution_transition_receipts_v1) receipts;
INSERT INTO p5_responses VALUES
 ('variant_a',pg_temp.p5_resolve('a','fixture:lane-a','fixture:owner-a')),
 ('variant_b',pg_temp.p5_resolve('b','fixture:lane-b','fixture:owner-b')),
 ('foreign_lane',pg_temp.p5_resolve('a','fixture:lane-b','fixture:owner-a')),
 ('foreign_owner',pg_temp.p5_resolve('a','fixture:lane-a','fixture:owner-b')),
 ('foreign_both',pg_temp.p5_resolve('a','fixture:lane-b','fixture:owner-b')),
 ('foreign_caller',public.lf_harness_agent_resolve_v1('ZZT-P5-a','fixture:lane-a','fixture:owner-a',pg_temp.p5_caller()||'{"repository":"foreign/repo"}')),
 ('bad_descriptor',private.lf_agent_descriptor_report_v1('{"interface_major":2,"formats":0}'));
UPDATE public.lf_qualification_receipts SET invalidated_at=now() WHERE subject_code='fixture-agent-b';
INSERT INTO p5_responses VALUES('revoked',pg_temp.p5_resolve('b','fixture:lane-b','fixture:owner-b'));
DO $$ BEGIN PERFORM pg_temp.p5_register('c','fixture:lane-a'); PERFORM pg_temp.p5_activate('c'); END $$;
INSERT INTO p5_responses VALUES('ambiguous',pg_temp.p5_resolve('a','fixture:lane-a','fixture:owner-a'));
DO $test$
DECLARE v record; rep jsonb;
BEGIN
 FOR v IN SELECT * FROM p5_responses LOOP
  IF v.name='bad_descriptor' THEN
   IF v.result->>'verdict'<>'FAIL' OR (v.result->>'failure_count')::int<7 THEN RAISE EXCEPTION 'P5A_BAD_DESCRIPTOR %',v.result; END IF;
  ELSIF v.name IN ('variant_a','variant_b') THEN
   IF v.result->>'outcome' IS DISTINCT FROM 'RESOLVED' OR v.result#>>'{component,component_code}' IS DISTINCT FROM 'fixture-agent-'||right(v.name,1)
    OR v.result#>>'{validation_report,verdict}' IS DISTINCT FROM 'PASS' THEN RAISE EXCEPTION 'P5A_VARIANT %',v.result; END IF;
  ELSE
   IF v.result->>'outcome' IS DISTINCT FROM 'FAIL' OR v.result->'component' IS DISTINCT FROM 'null'::jsonb
    OR coalesce(v.result->>'action','')='' OR v.result->>'code' IS DISTINCT FROM (CASE v.name
      WHEN 'foreign_lane' THEN 'GOVERNANCE_APPROVAL_AGENT_LANE_MISMATCH'
      WHEN 'foreign_owner' THEN 'GOVERNANCE_APPROVAL_AGENT_OWNER_MISMATCH'
      WHEN 'foreign_both' THEN 'GOVERNANCE_APPROVAL_AGENT_LANE_MISMATCH'
      WHEN 'foreign_caller' THEN 'GOVERNANCE_APPROVAL_AGENT_CALLER_MISMATCH'
      WHEN 'ambiguous' THEN 'DEPENDENCIES_AGENT_COMPONENT_AMBIGUOUS'
      ELSE 'DEPENDENCIES_AGENT_COMPONENT_UNAVAILABLE' END)
    THEN RAISE EXCEPTION 'P5A_REJECTION % %',v.name,v.result; END IF;
  END IF;
  rep:=CASE WHEN v.name='bad_descriptor' THEN v.result ELSE v.result->'validation_report' END;
  IF EXISTS(SELECT FROM jsonb_array_elements(rep->'failures') f WHERE coalesce(f->>'action','')='') THEN RAISE EXCEPTION 'P5A_MISSING_ACTION %',v.result; END IF;
  IF v.name<>'bad_descriptor' AND v.result->'effect_authority' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'P5A_EFFECT %', v.result; END IF;
 END LOOP;
 IF (SELECT (result#>>'{validation_report,failure_count}')::int FROM p5_responses WHERE name='foreign_both')<>2 THEN RAISE EXCEPTION 'P5A_MISSING_FAIL'; END IF;
 IF NOT EXISTS(SELECT FROM p5_before WHERE pins=(SELECT count(*) FROM private.lf_execution_pins_v1)
   AND dispatches=(SELECT count(*) FROM private.lf_harness_dispatch_v1)
   AND receipts=(SELECT count(*) FROM private.lf_execution_transition_receipts_v1)) THEN RAISE EXCEPTION 'P5A_READ_MUTATED_CARRIER'; END IF;
END $test$;
SELECT jsonb_object_agg(name,result) FROM p5_responses;
