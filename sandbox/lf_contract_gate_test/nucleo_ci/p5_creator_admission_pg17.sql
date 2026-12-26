-- Only in the disposable P5 receiver clone. The two fixture functions model
-- the external continuity and qualification decisions. The Creator gate,
-- P5 caller check, resolver, bind and claim are the actual migration bodies.
BEGIN;
CREATE OR REPLACE FUNCTION public.lf_execution_continuation_decide_v1(p_execution_id text)
RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT jsonb_build_object('decision', CASE WHEN p_execution_id='ZZT-P5C-CREATOR'
  THEN 'SAME_EXECUTION' ELSE 'BLOCK' END)
$$;
CREATE OR REPLACE FUNCTION public.lf_qualification_current_v1(p_subject_type text,p_subject_code text,p_revision_sha256 text)
RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT (p_subject_type='AGENT' AND p_subject_code='p5b-fixture') OR p_subject_type='OPERATION' AND p_subject_code='CREACION_PERFIL_LF' AND p_revision_sha256=repeat('a',64)
$$;
INSERT INTO public.lf_operation_registry(operation_code,version,status,source_repo,lifecycle_state_code)
 VALUES('CREACION_PERFIL_LF','1','ACTIVE','fixture/repo','OP_ACTIVE') ON CONFLICT DO NOTHING;
CREATE TEMP TABLE p5c_checks(name text PRIMARY KEY, passed boolean);
DO $test$
DECLARE
 eid text := 'ZZT-P5C-CREATOR';
 caller jsonb := private.p5b_caller('9310');
 e public.lf_operation_execution;
 bad public.lf_operation_execution;
 result jsonb;
BEGIN
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
 VALUES(eid,'CREACION_PERFIL_LF','PERFIL','PERFIL-FIXTURE',caller->>'repository','profiles/fixture','IN_PROGRESS',
 jsonb_build_object('governed_caller_method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1',
 'router_governed_caller_code','CALLER-GHA-NATIVE-PROFILE-CREATE-V1',
 'caller_repository',caller->>'repository','caller_workflow_ref',caller->>'workflow_ref',
 'production_authorized',false,'runtime_enabled',false,'promotion_authorized',false,'github_write_executed',false,
 'promotion_allowed',false,'runtime_write_executed',false,'automatic_impact_authorized',false))
 RETURNING * INTO e;
 INSERT INTO p5c_checks VALUES ('missing_pin',NOT private.lf_p5_caller_v1(e,caller));
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
 VALUES(eid,'OPERATION_REVISION','CREACION_PERFIL_LF',repeat('a',64),'{}','E1');
 INSERT INTO p5c_checks VALUES
 ('qualified',private.lf_p5_caller_v1(e,caller)),
 ('foreign_repo',NOT private.lf_p5_caller_v1(e,caller||'{"repository":"foreign/repo"}')),
 ('foreign_workflow',NOT private.lf_p5_caller_v1(e,caller||'{"workflow_ref":"other"}')),
 ('missing_sha',NOT private.lf_p5_caller_v1(e,caller-'workflow_sha')),
 ('bad_run',NOT private.lf_p5_caller_v1(e,caller||'{"run_id":"invalid"}')),
 ('create_as_identity',NOT private.lf_p5_caller_v1(e,caller||jsonb_build_object('method',e.manifest->>'governed_caller_method')));
 bad:=e;
 bad.operation_code:='P4_FIXTURE';
 INSERT INTO p5c_checks VALUES ('foreign_operation',NOT private.lf_p5_caller_v1(bad,caller));
 bad:=e;
 bad.manifest:=e.manifest||'{"promotion_allowed":true}';
 INSERT INTO p5c_checks VALUES ('promotion',NOT private.lf_p5_caller_v1(bad,caller));
 bad.manifest:=e.manifest-'router_governed_caller_code';
 INSERT INTO p5c_checks VALUES ('missing_caller_code',NOT private.lf_p5_caller_v1(bad,caller));
 result:=public.lf_harness_agent_bind_v1(eid,'fixture:p5b','fixture:owner',caller);
 INSERT INTO p5c_checks VALUES ('bound',result->>'outcome'='BOUND' AND result->'effect_authority'='false'::jsonb);
 result:=public.lf_harness_agent_resolve_v1(eid,'fixture:p5b','fixture:owner',private.p5b_caller('9311'));
 INSERT INTO p5c_checks VALUES ('resolved',result->>'outcome'='RESOLVED' AND result->'effect_authority'='false'::jsonb);
 result:=public.lf_harness_agent_resolve_v1(eid,'fixture:p5b','fixture:other',caller);
 INSERT INTO p5c_checks VALUES ('foreign_owner',result->>'outcome'='FAIL' AND result->'component'='null'::jsonb);
 result:=public.lf_harness_agent_claim_v1(eid,'fixture:p5b','fixture:owner',caller||'{"repository":"foreign/repo"}');
 INSERT INTO p5c_checks VALUES ('claim_foreign',result->>'outcome'='FAIL');
 result:=public.lf_harness_agent_result_v1(eid,'fixture:p5b','fixture:owner',caller||'{"workflow_ref":"other"}','{}');
 INSERT INTO p5c_checks VALUES ('result_foreign',result->>'outcome'='FAIL');
END $test$;
SELECT jsonb_object_agg(name,passed) FROM p5c_checks;
ROLLBACK;
