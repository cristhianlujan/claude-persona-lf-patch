-- Isolated continuation of the typed artifact PG17 fixture. No live authority.
CREATE TABLE private.lf_harness_shadow_scope_v1(operation_code text,enabled boolean,mode text,reuse_targets text[],input_locators jsonb,normalization_version int);
CREATE TABLE private.lf_operation_step_attempts_v1(attempt_id bigint);
CREATE FUNCTION pg_temp.ok(c boolean,m text) RETURNS void LANGUAGE plpgsql AS $$ BEGIN IF c IS NOT TRUE THEN RAISE EXCEPTION 'ASSERT_FAIL: %',m; END IF; END $$;
CREATE FUNCTION public.lf_harness_recovery_plan_v1(p_execution_id text) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT '{"status":"OPERATION_NOT_SUPPORTED"}'::jsonb$$;
REVOKE ALL ON FUNCTION public.lf_harness_recovery_plan_v1(text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_harness_recovery_plan_v1(text) TO service_role;
\i :migration_generic_recovery
INSERT INTO public.rev VALUES('OP_RECOVERY',repeat('a',64));
INSERT INTO public.lf_operation_steps VALUES('OP_RECOVERY',0,'init_execution',true,true,0),('OP_RECOVERY',1,'design',true,true,1),('OP_RECOVERY',2,'build',true,true,2);
INSERT INTO public.lf_operation_step_contracts VALUES('OP_RECOVERY','init_execution',0,'ACTIVE','{}'),('OP_RECOVERY','design',1,'ACTIVE','{"v":1}'),('OP_RECOVERY','build',2,'ACTIVE','{"v":1}');
INSERT INTO public.lf_operation_step_judge_bindings VALUES('OP_RECOVERY','design','J','STEP_CLEAN_PASS','ACTIVE_ENFORCEMENT');
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,lease_owner,lease_expires_at,lease_fence)
 VALUES('EXEC-REC','OP_RECOVERY','OTHER','A','r','p','IN_PROGRESS','{}','owner',clock_timestamp()+interval '1 hour',1);
INSERT INTO public.lf_operation_contracts VALUES('OP_RECOVERY','TYPED_CONTRACT',repeat('b',64),'ACTIVE',jsonb_build_object('artifact_pins',jsonb_build_array(
 jsonb_build_object('step_id','design','artifact_type','PLAN','schema_ref','fixture:plan','schema_sha256',repeat('c',64)))));
DO $t$
DECLARE p jsonb;n int:=0;h text;m jsonb;r jsonb;step_hash text;
BEGIN
 p:=public.lf_harness_recovery_plan_v1('EXEC-REC');PERFORM pg_temp.ok(p->>'recovery_action'='ADMIT_REQUIRED','unadmitted');n:=n+1;
 PERFORM public.lf_execution_admit_v1('EXEC-REC');
 INSERT INTO public.lf_operation_execution_steps VALUES('EXEC-REC',0,'init_execution','STEP_CLEAN_PASS','fixture:init','{}',now());
 p:=public.lf_harness_recovery_plan_v1('EXEC-REC');PERFORM pg_temp.ok(p->>'status'='PLANNED' AND p->>'cursor'='design' AND p#>>'{summary,DONE}'='1' AND p#>>'{summary,RESUME_PENDING}'='2','new op '||p::text);n:=n+1;
 h:=(private.lf_execution_pin_current_v1('EXEC-REC','OPERATION_REVISION')).pin_sha256;
 step_hash:=private.lf_step_contract_set_v1('OP_RECOVERY')->>'design';
 m:=jsonb_build_object('execution_id','EXEC-REC','operation_revision_sha256',h,'step_id','design','step_contract_sha256',step_hash,'contract_code','TYPED_CONTRACT','contract_sha256',repeat('b',64),'artifact_type','PLAN','schema_ref','fixture:plan','schema_sha256',repeat('c',64),'content_utf8','{"x":1}','content_sha256',encode(sha256(convert_to('{"x":1}','UTF8')),'hex'));
 r:=public.lf_execution_pin_produce_v1('EXEC-REC','ARTIFACT','typed:design:1',private.lf_sha256_jsonb_v1(m),'E4',jsonb_build_object('schema_version','LF_HARNESS_TYPED_ARTIFACT_V1','material',m,'lease_owner','owner','lease_fence',1));
 PERFORM pg_temp.ok(r->>'outcome'='PINNED','real pin '||r::text);
 p:=public.lf_harness_recovery_plan_v1('EXEC-REC');PERFORM pg_temp.ok(p#>>'{steps,1,pinned_artifact_refs,0,key}'='typed:design:1' AND p#>>'{steps,1,decision}'='RESUME_PENDING','pin reference');n:=n+1;
 PERFORM pg_temp.ok(p->>'effect_authority'='false' AND p#>>'{guarantees,approvals_transferred}'='false' AND p->>'in_reuse_scope'='false','no transfer');n:=n+1;
 INSERT INTO private.lf_harness_shadow_scope_v1 VALUES('OP_RECOVERY',true,'REUSE_PILOT',ARRAY['OTHER_TARGET'],'{}',3);
 p:=public.lf_harness_recovery_plan_v1('EXEC-REC');PERFORM pg_temp.ok(p->>'recovery_basis'='CANONICAL_EXECUTION_PINS' AND p#>>'{steps,1,pinned_artifact_refs,0,key}'='typed:design:1','registered op outside pilot');n:=n+1;
 UPDATE public.rev SET sha=repeat('b',64) WHERE op='OP_RECOVERY';
 UPDATE public.lf_operation_step_contracts SET pass_condition='{"v":2}' WHERE operation_code='OP_RECOVERY' AND step_id='init_execution';
 p:=public.lf_harness_recovery_plan_v1('EXEC-REC');PERFORM pg_temp.ok(p->>'revision_state'='COMPATIBLE_DRIFT' AND p#>>'{summary,DONE}'='1' AND p->>'cursor'='design','compatible drift');n:=n+1;
 UPDATE public.lf_operation_step_contracts SET pass_condition='{"v":2}' WHERE operation_code='OP_RECOVERY' AND step_id='design';
 p:=public.lf_harness_recovery_plan_v1('EXEC-REC');PERFORM pg_temp.ok(p->>'status'='BLOCKED' AND p->>'recovery_action'='OPEN_SUCCESSOR_EXECUTION' AND p->>'recovery_route' IS NULL,'incompatible no invented route');n:=n+1;
 UPDATE public.lf_operation_step_contracts SET pass_condition='{"v":1}' WHERE operation_code='OP_RECOVERY' AND step_id='design';
 UPDATE public.lf_operation_execution_steps SET evidence_ref=NULL WHERE execution_id='EXEC-REC' AND step_id='init_execution';
 p:=public.lf_harness_recovery_plan_v1('EXEC-REC');PERFORM pg_temp.ok(p->>'code'='RECOVERY_COMPLETED_EVIDENCE_UNAVAILABLE','missing evidence');n:=n+1;
 PERFORM pg_temp.ok(NOT has_function_privilege('anon','public.lf_harness_recovery_plan_v1(text)','EXECUTE') AND has_function_privilege('service_role','public.lf_harness_recovery_plan_v1(text)','EXECUTE'),'grants');n:=n+1;
 RAISE WARNING 'LF_HARNESS_GENERIC_RECOVERY_PLAN_PG17_PASS %/9',n;
END $t$;
