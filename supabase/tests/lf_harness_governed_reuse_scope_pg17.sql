-- Disposable PG17 fixture after the original shadow/pilot regression.
CREATE TABLE public.lf_operation_contracts(operation_code text,contract_code text,contract_sha text,status text,allowed jsonb);
CREATE TABLE private.lf_execution_pins_v1(seq bigint GENERATED ALWAYS AS IDENTITY,execution_id text,pin_kind text,pin_key text,pin_sha256 text,pin_payload jsonb,stage text,pinned_at timestamptz DEFAULT now());
CREATE OR REPLACE FUNCTION private.lf_execution_pin_current_v1(p_execution_id text, p_kind text, p_key text DEFAULT NULL::text)
 RETURNS private.lf_execution_pins_v1
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT p.* FROM private.lf_execution_pins_v1 p WHERE p.execution_id=p_execution_id AND p.pin_kind=p_kind
 AND (p_key IS NULL OR p.pin_key=p_key) ORDER BY p.seq DESC LIMIT 1 $function$;
CREATE OR REPLACE FUNCTION private.lf_sha256_jsonb_v1(p jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ SELECT encode(sha256(convert_to(p::text,'UTF8')),'hex') $function$;
CREATE OR REPLACE FUNCTION private.lf_step_contract_set_v1(p_operation_code text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce(jsonb_object_agg(c.step_id,private.lf_sha256_jsonb_v1(jsonb_build_object('c',to_jsonb(c)-'created_at'-'updated_at'
   -'created_by_execution_id'-'updated_by_execution_id','j',(SELECT jsonb_agg(to_jsonb(b)-'created_at'-'updated_at'-'created_by_execution_id'
   -'updated_by_execution_id' ORDER BY b.judge_code) FROM public.lf_operation_step_judge_bindings b
   WHERE b.operation_code=c.operation_code AND b.step_id=c.step_id AND b.status='ACTIVE_ENFORCEMENT')))),'{}'::jsonb)
 FROM public.lf_operation_step_contracts c WHERE c.operation_code=p_operation_code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT') $function$;
CREATE FUNCTION public.lf_operation_revision_sha256_v1(p text) RETURNS text LANGUAGE sql STABLE AS $$SELECT repeat('a',64)$$;
\i :migration_governed_reuse
-- Test contract authority is only fixture metadata. No real activation.
INSERT INTO public.lf_operation_steps VALUES('OP_REUSE_FIXTURE','compose',1,1,true,true);
INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,purpose,input_required,output_payload,pass_condition,block_condition,mini_judge_code,required_evidence_keys,status)
VALUES('OP_REUSE_FIXTURE','compose',1,1,'Compose','[]','{"x":1}','{"ok":true}','{}','J','[]','ACTIVE');
INSERT INTO public.lf_operation_judges(operation_code,judge_code,judge_sha,pass_if,fail_if,result_values,status) VALUES('OP_REUSE_FIXTURE','J',repeat('b',64),'[]','[]','["STEP_CLEAN_PASS"]','ACTIVE');
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,judge_code,clean_result_value,blocked_result_value,return_result_value,required_evidence_keys,status)
VALUES('OP_REUSE_FIXTURE',1,'compose','J','STEP_CLEAN_PASS','BLOCKED','RETURN_TO_WORKER_FOR_SELF_REPAIR','[]','ACTIVE_ENFORCEMENT');
INSERT INTO private.lf_harness_shadow_scope_v1(operation_code,enabled,classification_version,dependency_version,normalization_version,input_locators,mode,reuse_targets)
VALUES('OP_REUSE_FIXTURE',true,1,1,3,'{"EXECUTION_MODE":[["execution_mode"]],"MODEL_ID":[["model_id"]]}','REUSE_GOVERNED',ARRAY['A','B']);
INSERT INTO private.lf_harness_step_class_v1(operation_code,classification_version,classified_for_revision_sha256,step_id,effect_class,destination_phase,facets,dependency_mode,never_reuse,rationale)
VALUES('OP_REUSE_FIXTURE',1,repeat('a',64),'compose','COGNITIVE_RESULT','PRELIMINARY','[]','DECLARED',false,'fixture only');
INSERT INTO private.lf_harness_step_edges_v1(operation_code,dependency_version,step_id,input_kind,derivation)
VALUES('OP_REUSE_FIXTURE',1,'compose','REQUEST','INFERRED_SEMANTIC');
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,request_sha256)
SELECT e,'OP_REUSE_FIXTURE','OTHER',t,'r',p,'IN_PROGRESS','{"execution_mode":"GPT_NATIVE","model_id":"native"}',repeat('c',64)
FROM (VALUES ('EXEC-G-A1','A','a'),('EXEC-G-A2','A','a'),('EXEC-G-A3','A','other'),('EXEC-G-B1','B','b'),('EXEC-G-B2','B','b'),('EXEC-G-C1','C','c')) v(e,t,p);
INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
SELECT execution_id,'OPERATION_REVISION',operation_code,repeat('a',64),'{}','E1' FROM public.lf_operation_execution WHERE operation_code='OP_REUSE_FIXTURE'
UNION ALL SELECT execution_id,'STEP_CONTRACT_SET',operation_code,private.lf_sha256_jsonb_v1(private.lf_step_contract_set_v1(operation_code)),jsonb_build_object('steps',private.lf_step_contract_set_v1(operation_code)),'E1'
FROM public.lf_operation_execution WHERE operation_code='OP_REUSE_FIXTURE';
DO $t$
DECLARE r jsonb; n int:=0; sh text; c jsonb; rejected boolean:=false;
BEGIN
 r:=public.lf_harness_reuse_candidate_v1('EXEC-G-A2','compose');
 IF r->>'reason' IS DISTINCT FROM 'GOVERNED_REUSE_SCOPE_UNATTESTED' THEN RAISE EXCEPTION 'UNDECLARED_SCOPE:%',r; END IF;n:=n+1;
 SELECT private.lf_sha256_jsonb_v1(to_jsonb(s)-'updated_at') INTO sh FROM private.lf_harness_shadow_scope_v1 s WHERE operation_code='OP_REUSE_FIXTURE';
 INSERT INTO public.lf_operation_contracts VALUES('OP_REUSE_FIXTURE','REUSE',repeat('d',64),'ACTIVE_ENFORCEMENT',jsonb_build_object('harness_reuse_scope_sha256',sh));
 -- Actual shadow capture, not fabricated attempt records.
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
 VALUES('EXEC-G-A1',1,'compose','STEP_CLEAN_PASS','fixture://a1','{"x":1}'),
       ('EXEC-G-B1',1,'compose','STEP_CLEAN_PASS','fixture://b1','{"x":2}');
 r:=public.lf_harness_reuse_candidate_v1('EXEC-G-A2','compose');
 IF r->>'status' IS DISTINCT FROM 'CANDIDATE' OR r->>'source_execution_id' IS DISTINCT FROM 'EXEC-G-A1' OR r->>'judge_required' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'A_CANDIDATE:%',r; END IF;n:=n+1;
 c:=r;
 r:=public.lf_harness_reuse_candidate_v1('EXEC-G-B2','compose');
 IF r->>'status' IS DISTINCT FROM 'CANDIDATE' OR r->>'source_execution_id' IS DISTINCT FROM 'EXEC-G-B1' THEN RAISE EXCEPTION 'B_CANDIDATE:%',r; END IF;n:=n+1;
 r:=public.lf_harness_reuse_candidate_v1('EXEC-G-A3','compose');
 IF r->>'status' IS DISTINCT FROM 'NO_CANDIDATE' THEN RAISE EXCEPTION 'CROSSED_PATH:%',r; END IF;n:=n+1;
 r:=public.lf_harness_reuse_candidate_v1('EXEC-G-C1','compose');
 IF r->>'reason' IS DISTINCT FROM 'GOVERNED_REUSE_SCOPE_UNATTESTED' THEN RAISE EXCEPTION 'UNDECLARED_TARGET:%',r; END IF;n:=n+1;
 UPDATE public.lf_operation_step_contracts SET purpose='drifted' WHERE operation_code='OP_REUSE_FIXTURE';
 r:=public.lf_harness_reuse_candidate_v1('EXEC-G-A2','compose');
 IF r->>'reason' IS DISTINCT FROM 'REVISION_IDENTITY_UNVERIFIABLE' THEN RAISE EXCEPTION 'DRIFT:%',r; END IF;n:=n+1;
 UPDATE public.lf_operation_step_contracts SET purpose='Compose' WHERE operation_code='OP_REUSE_FIXTURE';
 UPDATE private.lf_harness_shadow_scope_v1 SET reuse_targets=ARRAY['A','B','C'] WHERE operation_code='OP_REUSE_FIXTURE';
 r:=public.lf_harness_reuse_candidate_v1('EXEC-G-A2','compose');
 IF r->>'reason' IS DISTINCT FROM 'GOVERNED_REUSE_SCOPE_UNATTESTED' THEN RAISE EXCEPTION 'SCOPE_DRIFT:%',r; END IF;n:=n+1;
 UPDATE private.lf_harness_shadow_scope_v1 SET reuse_targets=ARRAY['A','B'] WHERE operation_code='OP_REUSE_FIXTURE';
 -- A historical pilot remains exactly one target.
 BEGIN UPDATE private.lf_harness_shadow_scope_v1 SET reuse_targets=ARRAY['A','B'] WHERE mode='REUSE_PILOT'; EXCEPTION WHEN check_violation THEN rejected:=true; END;
 IF NOT rejected THEN RAISE EXCEPTION 'PILOT_WIDENED'; END IF;n:=n+1;
 IF has_function_privilege('service_role','private.lf_harness_reuse_scope_allowed_v1(public.lf_operation_execution,private.lf_harness_shadow_scope_v1)','EXECUTE') THEN RAISE EXCEPTION 'PRIVATE_GRANT'; END IF;n:=n+1;
 RAISE NOTICE 'LF_HARNESS_GOVERNED_REUSE_SCOPE_PG17_PASS %/9',n;
END $t$;
