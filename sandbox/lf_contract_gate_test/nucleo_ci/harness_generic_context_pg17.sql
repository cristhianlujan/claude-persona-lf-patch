-- Deterministic disposable PG17 trial, using the exact candidate functions.
-- No fixture scope, evidence, ledger or authority survives this savepoint.
SAVEPOINT generic_context_trial;
DO $test$
DECLARE op_a text:='CTX_TRIAL_A_'||gen_random_uuid()::text;
 op_b text:='CTX_TRIAL_B_'||gen_random_uuid()::text;
 op_c text:='CTX_TRIAL_C_'||gen_random_uuid()::text;
 exec_a text:=gen_random_uuid()::text;exec_b text:=gen_random_uuid()::text;
 exec_c text:=gen_random_uuid()::text;op0 text;exec0 text;step0 text;ord0 integer;
 answer0 jsonb;before0 bigint;after0 bigint;denied0 boolean;
BEGIN
 SELECT count(*) INTO before0 FROM private.lf_harness_context_reads_v1;
 INSERT INTO private.lf_harness_normalization_keys_v1(normalization_version,key_name,reason)
 VALUES(1,'judge_envelope','JUDGE_ENVELOPE') ON CONFLICT DO NOTHING;
 INSERT INTO private.lf_harness_shadow_scope_v1(operation_code,enabled,classification_version,dependency_version,normalization_version)
 VALUES(op_a,true,1,1,1),(op_b,true,1,2,1);
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status)
 VALUES(exec_a,op_a,'SANDBOX','context_trial','IN_PROGRESS'),
       (exec_b,op_b,'SANDBOX','context_trial','IN_PROGRESS'),
       (exec_c,op_c,'SANDBOX','context_trial','IN_PROGRESS');
 FOREACH op0 IN ARRAY ARRAY[op_a,op_b,op_c] LOOP
  exec0:=CASE op0 WHEN op_a THEN exec_a WHEN op_b THEN exec_b ELSE exec_c END;
  FOREACH step0 IN ARRAY ARRAY['produce','consume',CASE WHEN op0=op_b THEN 'foreign_only' ELSE 'local_only' END] LOOP
   ord0:=CASE step0 WHEN 'produce' THEN 1 WHEN 'consume' THEN 3 ELSE 2 END;
   INSERT INTO public.lf_operation_steps(operation_code,step_id,step_order,execution_order,evidence_required,source_path,active)
   VALUES(op0,step0,ord0,ord0,'context trial','fixture-only',true);
   INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,contract_code,purpose,blocking_code,mini_judge_code,status)
   VALUES(op0,step0,ord0,ord0,'CTX_TRIAL_'||step0,'context trial','CTX_TRIAL_BLOCK','CTX_TRIAL_JUDGE','ACTIVE');
   INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,judge_code,clean_result_value,blocked_result_value,return_result_value,status)
   VALUES(op0,ord0,step0,'CTX_TRIAL_JUDGE','STEP_CLEAN_PASS','BLOCKED','RETURN','ACTIVE_ENFORCEMENT');
   IF step0<>'consume' THEN
    INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload)
    VALUES(exec0,ord0,step0,'STEP_CLEAN_PASS',jsonb_build_object('owner',op0,'judge_envelope','omit'));
   END IF;
  END LOOP;
 END LOOP;
 INSERT INTO private.lf_harness_step_edges_v1(operation_code,dependency_version,step_id,input_kind,depends_on_step_id,derivation)
 VALUES(op_a,1,'consume','STEP','produce','OBSERVED_CONSUMPTION'),
       (op_b,2,'consume','STEP','foreign_only','OBSERVED_CONSUMPTION'),
       (op_b,2,'consume','ALL_PRIOR',NULL,'OBSERVED_CONSUMPTION');
 answer0:=public.lf_harness_context_index_v1(exec_a,'consume');
 IF answer0->>'status' IS DISTINCT FROM 'OK' OR answer0->'suggested_reads' IS DISTINCT FROM '["produce"]'::jsonb
  OR answer0->'all_prior_declared' IS DISTINCT FROM 'false'::jsonb
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(answer0->'entries') x WHERE x->>'step_id'='foreign_only')
 THEN RAISE EXCEPTION 'GENERIC_CONTEXT_A_INDEX'; END IF;
 answer0:=public.lf_harness_context_index_v1(exec_b,'consume');
 IF answer0->>'status' IS DISTINCT FROM 'OK' OR answer0->'suggested_reads' IS DISTINCT FROM '["foreign_only"]'::jsonb
  OR answer0->'all_prior_declared' IS DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'GENERIC_CONTEXT_B_INDEX';END IF;
 FOREACH exec0 IN ARRAY ARRAY[exec_a,exec_b] LOOP
  op0:=CASE exec0 WHEN exec_a THEN op_a ELSE op_b END;
  answer0:=public.lf_harness_context_read_v1(exec0,'consume',ARRAY['produce'],ARRAY['owner','judge_envelope']);
  IF answer0->>'status' IS DISTINCT FROM 'OK' OR answer0#>>'{reads,0,content,owner}' IS DISTINCT FROM op0
   OR answer0#>'{reads,0,content}' ? 'judge_envelope'
   OR coalesce(answer0#>>'{reads,0,artifact_sha256}','') !~ '^[0-9a-f]{64}$'
  THEN RAISE EXCEPTION 'GENERIC_CONTEXT_READ_ISOLATION'; END IF;
 END LOOP;
 IF public.lf_harness_context_read_v1(exec_a,'consume',ARRAY['foreign_only'])->>'code' IS DISTINCT FROM 'SOURCE_NOT_READABLE'
 OR public.lf_harness_context_index_v1(exec_c,'consume')->>'code' IS DISTINCT FROM 'HARNESS_SCOPE_MISSING'
 OR public.lf_harness_context_read_v1(exec_a,'consume',ARRAY[NULL::text])->>'code' IS DISTINCT FROM 'SOURCE_STEPS_REQUIRED'
 OR public.lf_harness_context_read_v1(exec_a,'consume',ARRAY['consume'])->>'code' IS DISTINCT FROM 'SOURCE_NOT_READABLE'
 THEN RAISE EXCEPTION 'GENERIC_CONTEXT_NEGATIVE';END IF;
 UPDATE private.lf_harness_shadow_scope_v1 SET enabled=false WHERE operation_code=op_b;
 IF public.lf_harness_context_read_v1(exec_b,'consume',ARRAY['produce'])->>'code' IS DISTINCT FROM 'HARNESS_SCOPE_DISABLED'
 THEN RAISE EXCEPTION 'GENERIC_CONTEXT_DISABLED';END IF;
 UPDATE public.lf_operation_step_contracts SET status='SUPERSEDED' WHERE operation_code=op_a AND step_id='produce';
 IF public.lf_harness_context_read_v1(exec_a,'consume',ARRAY['produce'])->>'code' IS DISTINCT FROM 'SOURCE_NOT_READABLE'
 THEN RAISE EXCEPTION 'GENERIC_CONTEXT_SOURCE_CONTRACT';END IF;
 UPDATE public.lf_operation_step_contracts SET status='SUPERSEDED' WHERE operation_code=op_a AND step_id='consume';
 IF public.lf_harness_context_index_v1(exec_a,'consume')->>'code' IS DISTINCT FROM 'STEP_NOT_ACTIVE'
 THEN RAISE EXCEPTION 'GENERIC_CONTEXT_TARGET_CONTRACT';END IF;
 SELECT count(*) INTO after0 FROM private.lf_harness_context_reads_v1;
 IF after0-before0<>2 THEN RAISE EXCEPTION 'GENERIC_CONTEXT_READ_LOG_COUNT';END IF;
 denied0:=false;
 BEGIN UPDATE private.lf_harness_context_reads_v1 SET bytes=0 WHERE execution_id=exec_a;
 EXCEPTION WHEN OTHERS THEN denied0:=SQLERRM LIKE 'LF_HARNESS_CONTEXT_READS_APPEND_ONLY%';END;
 IF NOT denied0 THEN RAISE EXCEPTION 'GENERIC_CONTEXT_APPEND_ONLY';END IF;
 RAISE NOTICE 'HARNESS_GENERIC_CONTEXT_PASS consumers=2 negative_cases=7 append_only=true fixture_only=true effect_authority=false';
END $test$;
ROLLBACK TO SAVEPOINT generic_context_trial;
RELEASE SAVEPOINT generic_context_trial;
