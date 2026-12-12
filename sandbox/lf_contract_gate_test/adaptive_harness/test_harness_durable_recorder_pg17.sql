\set ON_ERROR_STOP on
SELECT current_database()='lf_step_attempts_shadow_sandbox'
 AND current_setting('server_version_num')::integer BETWEEN 170000 AND 179999 AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
BEGIN;
\i :candidate_state
\i :candidate_writer
-- Two disposable specialized adapters use the existing real common recorder;
-- server assertions below are fixture evidence, not real cognitive judgments.
CREATE FUNCTION public.lf_record_fixture_alpha_step_v1(text,text,text,jsonb,text) RETURNS jsonb LANGUAGE sql
AS $$SELECT public.lf_record_operation_step_core_v1($1,$2,$3,$4,$5,'OP_REUSE_FIXTURE','OTHER','ACTIVE','ACTIVE_ENFORCEMENT','ACTIVE',
 '{"valid":true,"server_assertions":[],"server_hard_fails":[]}'::jsonb,false,'lf_record_fixture_alpha_step_v1')$$;
CREATE FUNCTION public.lf_record_fixture_beta_step_v1(text,text,text,jsonb,text) RETURNS jsonb LANGUAGE sql
AS $$SELECT public.lf_record_operation_step_core_v1($1,$2,$3,$4,$5,'OP_INCREMENTAL_FIXTURE','OTHER','ACTIVE','ACTIVE_ENFORCEMENT','ACTIVE',
 '{"valid":true,"server_assertions":[],"server_hard_fails":[]}'::jsonb,false,'lf_record_fixture_beta_step_v1')$$;
INSERT INTO public.lf_operation_registry VALUES('OP_REUSE_FIXTURE','OTHER'),('OP_INCREMENTAL_FIXTURE','OTHER');
DO $t$
DECLARE e public.lf_operation_execution%ROWTYPE;r jsonb; id text; op text; step text; writer text; cfg jsonb; fence bigint; owner text:='fixture:writer'; n integer:=0; blocked boolean;
BEGIN
 -- Preserve the existing non-opted-in caller behavior.
 r:=public.lf_harness_record_step_leased_v1('EXEC-G-A2','compose','fixture://none','{}','EXEC-G-A2',owner,1);
 IF r->>'code' IS DISTINCT FROM 'HARNESS_DURABLE_BINDING_MISSING' THEN RAISE EXCEPTION 'NO_BINDING:%',r; END IF;n:=n+1;
 FOR id,op,step,writer IN VALUES('EXEC-G-A2','OP_REUSE_FIXTURE','compose','lf_record_fixture_alpha_step_v1'),
                              ('EXEC-INC-3','OP_INCREMENTAL_FIXTURE','authorize','lf_record_fixture_beta_step_v1') LOOP
  cfg:=jsonb_build_object('schema_version','LF_HARNESS_DURABLE_RECORDER_BINDING_V1','recorder',writer,
    'definition_sha256',encode(sha256(convert_to(pg_get_functiondef(to_regprocedure(format('public.%I(text,text,text,jsonb,text)',writer))),'UTF8')),'hex'));
  INSERT INTO public.lf_operation_contracts VALUES(op,'DURABLE_FIXTURE',repeat('e',64),'ACTIVE_ENFORCEMENT',jsonb_build_object('harness_durable_recorder',cfg));
  INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
  SELECT execution_id,'EFFECT_SCOPE',operation_code,private.lf_sha256_jsonb_v1(private.lf_effect_scope_v1(x)),private.lf_effect_scope_v1(x),'E1'
  FROM public.lf_operation_execution x WHERE execution_id=id;
  -- The reused fixture's revision resolver is a test double; pin consistency
  -- and the exact existing recorder's result are separately checked.
  r:=public.fn_lf_operation_acquire_lease_v1(id,owner,60,id);fence:=(r->>'lease_fence')::bigint;
  IF r->>'result'<>'LEASE_ACQUIRED' THEN RAISE EXCEPTION 'LEASE:%',r; END IF;
  r:=public.lf_harness_record_step_leased_v1(id,step,'fixture://stale','{"value":"x"}',id,owner,fence+1);
  IF r->>'code' IS DISTINCT FROM 'LF_HARNESS_STALE_OR_MISSING_LEASE' THEN RAISE EXCEPTION 'STALE:%',r;END IF;n:=n+1;
  INSERT INTO public.lf_operation_contracts VALUES(op,'DUPLICATE_FIXTURE',repeat('f',64),'ACTIVE_ENFORCEMENT',jsonb_build_object('harness_durable_recorder',cfg));
  r:=public.lf_harness_record_step_leased_v1(id,step,'fixture://duplicate','{"value":"x"}',id,owner,fence);
  IF r->>'code' IS DISTINCT FROM 'HARNESS_DURABLE_BINDING_AMBIGUOUS' THEN RAISE EXCEPTION 'DUPLICATE:%',r;END IF;n:=n+1;
  DELETE FROM public.lf_operation_contracts WHERE operation_code=op AND contract_code='DUPLICATE_FIXTURE';
  UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{harness_durable_recorder,definition_sha256}',to_jsonb(repeat('0',64)))
  WHERE operation_code=op AND contract_code='DURABLE_FIXTURE';
  r:=public.lf_harness_record_step_leased_v1(id,step,'fixture://wrong-hash','{"value":"x"}',id,owner,fence);
  IF r->>'code' IS DISTINCT FROM 'HARNESS_DURABLE_RECORDER_UNVERIFIED' THEN RAISE EXCEPTION 'HASH:%',r;END IF;n:=n+1;
  UPDATE public.lf_operation_contracts SET allowed=jsonb_build_object('harness_durable_recorder',cfg) WHERE operation_code=op AND contract_code='DURABLE_FIXTURE';
  -- Direct write without exact execution-bound lease context must fail.
  blocked:=false;
  BEGIN
   INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
   SELECT id,s.step_order,step,'STEP_CLEAN_PASS','fixture://bypass','{}' FROM public.lf_operation_steps s WHERE s.operation_code=op AND s.step_id=step;
  EXCEPTION WHEN lock_not_available THEN blocked:=true; END;
  IF NOT blocked THEN RAISE EXCEPTION 'UNLEASED_BYPASS'; END IF;n:=n+1;
  PERFORM set_config('lf.harness_bound_lease',jsonb_build_array('foreign-execution',owner,fence)::text,true);
  blocked:=false;
  BEGIN
   INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
   SELECT id,s.step_order,step,'STEP_CLEAN_PASS','fixture://foreign','{}' FROM public.lf_operation_steps s WHERE s.operation_code=op AND s.step_id=step;
  EXCEPTION WHEN lock_not_available THEN blocked:=true; END;
  IF NOT blocked THEN RAISE EXCEPTION 'FOREIGN_LEASE_BYPASS'; END IF;n:=n+1;
  PERFORM set_config('lf.harness_bound_lease','',true);
  r:=public.lf_harness_record_step_leased_v1(id,step,'fixture://typed','{"step_result":123}',id,owner,fence);
  IF r->>'code' IS DISTINCT FROM 'HARNESS_TYPED_EVIDENCE_INVALID' THEN RAISE EXCEPTION 'TYPE:%',r;END IF;n:=n+1;
  r:=public.lf_harness_record_step_leased_v1(id,step,'fixture://actual-recorder','{"value":"leased-fixture"}',id,owner,fence);
  IF r->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' OR r->>'status' IS DISTINCT FROM 'STEP_CLEAN_PASS'
   OR r#>>'{harness_durable,recorder}' IS DISTINCT FROM writer
   OR r#>>'{harness_durable,effect_authority}' IS DISTINCT FROM 'false'
   OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps x WHERE x.execution_id=id AND x.step_id=step
     AND x.evidence_ref='fixture://actual-recorder' AND x.status='STEP_CLEAN_PASS')
   OR private.lf_execution_cursor_v1(id)->>'next_step' IS NOT NULL THEN RAISE EXCEPTION 'RECORDER:%:%',id,r;END IF;n:=n+1;
  PERFORM public.fn_lf_operation_release_lease_v1(id,owner,fence,id);
  r:=public.lf_harness_record_step_leased_v1(id,step,'fixture://replay','{"value":"leased-fixture"}',id,owner,fence);
  IF r->>'code' IS DISTINCT FROM 'HARNESS_DURABLE_CURSOR_MISMATCH' THEN RAISE EXCEPTION 'REPLAY:%',r;END IF;n:=n+1;
 END LOOP;
 IF has_function_privilege('anon','public.lf_harness_record_step_leased_v1(text,text,text,jsonb,text,text,bigint)','EXECUTE')
 OR NOT has_function_privilege('service_role','public.lf_harness_record_step_leased_v1(text,text,text,jsonb,text,text,bigint)','EXECUTE')
 THEN RAISE EXCEPTION 'ACL';END IF;n:=n+1;
 RAISE NOTICE 'LF_HARNESS_C4_BOUND_RECORDER_PG17_PASS %/18 fixture_only=true effect_authority=false',n;
END $t$;
ROLLBACK;
