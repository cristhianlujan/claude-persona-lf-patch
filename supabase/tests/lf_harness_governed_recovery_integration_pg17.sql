-- Actual #5750 fixture and selector, with exact live canonical continuation/readback functions.
CREATE OR REPLACE FUNCTION private.lf_step_is_clean_v1(p_operation_code text, p_step_id text, p_status text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce((SELECT bool_or(b.clean_result_value=p_status) FROM public.lf_operation_step_judge_bindings b
  WHERE b.operation_code=p_operation_code AND b.step_id=p_step_id AND b.status='ACTIVE_ENFORCEMENT'),
  p_status IN ('STEP_CLEAN_PASS','STEP_PASS_WITH_EVIDENCE')) $function$;
CREATE OR REPLACE FUNCTION private.lf_execution_cursor_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 WITH e AS (SELECT * FROM public.lf_operation_execution WHERE execution_id=p_execution_id),
 req AS (SELECT s.step_id,s.step_order,s.execution_order FROM public.lf_operation_steps s,e
   WHERE s.operation_code=e.operation_code AND s.active AND s.required),
 pend AS (SELECT r.* FROM req r,e WHERE NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps x
   WHERE x.execution_id=e.execution_id AND x.step_id=r.step_id AND private.lf_step_is_clean_v1(e.operation_code,x.step_id,x.status)))
 SELECT jsonb_build_object('required',(SELECT count(*) FROM req),'pending',(SELECT count(*) FROM pend),
  'next_step',(SELECT p.step_id FROM pend p ORDER BY p.execution_order,p.step_order LIMIT 1),
  'pending_steps',(SELECT coalesce(jsonb_agg(p.step_id ORDER BY p.execution_order,p.step_order),'[]'::jsonb) FROM pend p)) $function$;
CREATE OR REPLACE FUNCTION private.lf_effect_scope_v1(p lf_operation_execution)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT jsonb_build_object('operation_code',p.operation_code,'target_type',p.target_type,'target_code',p.target_code,
  'target_repo',p.target_repo,'target_path',p.target_path,'governed_caller_method',p.manifest->>'governed_caller_method') $function$;
CREATE OR REPLACE FUNCTION public.lf_execution_continuation_decide_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; rev private.lf_execution_pins_v1; cs private.lf_execution_pins_v1;
 es private.lf_execution_pins_v1; cur jsonb; cur_rev text; pend jsonb; changed jsonb := '[]'::jsonb; s text;
 lease_live boolean; out jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_EXECUTION_CONTINUATION_V1','execution_id',p_execution_id,'decision','NOT_FOUND'); END IF;
 lease_live := e.lease_owner IS NOT NULL AND e.lease_expires_at > clock_timestamp();
 out := jsonb_build_object('schema_version','LF_EXECUTION_CONTINUATION_V1','execution_id',p_execution_id,'status',e.status,
  'operation_code',e.operation_code,'lease_live',lease_live);
 IF e.status<>'IN_PROGRESS' THEN RETURN out||jsonb_build_object('decision','NOT_CONTINUABLE','code','EXECUTION_STATUS_'||e.status); END IF;
 rev := private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION');
 IF rev.seq IS NULL THEN RETURN out||jsonb_build_object('decision','ADMIT_REQUIRED','code','EXECUTION_NOT_PINNED'); END IF;
 es := private.lf_execution_pin_current_v1(p_execution_id,'EFFECT_SCOPE');
 IF es.seq IS NOT NULL AND es.pin_sha256<>private.lf_sha256_jsonb_v1(private.lf_effect_scope_v1(e)) THEN
  RETURN out||jsonb_build_object('decision','SUCCESSOR_REQUIRED','code','EFFECT_SCOPE_CHANGED'); END IF;
 cur_rev := public.lf_operation_revision_sha256_v1(e.operation_code);
 IF cur_rev IS DISTINCT FROM rev.pin_sha256 THEN
  -- Revision drift is incompatible only if the contract of a step still pending changed (done steps keep their pins).
  cs := private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET');
  cur := private.lf_step_contract_set_v1(e.operation_code);
  pend := private.lf_execution_cursor_v1(p_execution_id)->'pending_steps';
  FOR s IN SELECT jsonb_array_elements_text(pend) LOOP
   IF cs.seq IS NULL OR (cs.pin_payload->'steps'->>s) IS DISTINCT FROM (cur->>s) THEN changed := changed||to_jsonb(s); END IF;
  END LOOP;
  IF jsonb_array_length(changed)>0 THEN
   RETURN out||jsonb_build_object('decision','SUCCESSOR_REQUIRED','code','OPERATION_REVISION_INCOMPATIBLE','changed_pending_steps',changed); END IF;
  RETURN out||jsonb_build_object('decision','SAME_EXECUTION','code','OPERATION_REVISION_COMPATIBLE_DRIFT');
 END IF;
 RETURN out||jsonb_build_object('decision','SAME_EXECUTION','code',CASE WHEN lease_live THEN 'LEASE_LIVE' ELSE 'RESUMABLE' END);
END $function$;
CREATE OR REPLACE FUNCTION private.lf_execution_typed_artifact_readback_v1(p_execution_id text, p_key text, p_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE p private.lf_execution_pins_v1; m jsonb;
BEGIN
 IF p_key IS NULL OR p_key NOT LIKE 'typed:%' OR coalesce(p_sha256,'') !~ '^[0-9a-f]{64}$' THEN
  RETURN jsonb_build_object('state','UNDETERMINED','code','TYPED_ARTIFACT_REFERENCE_INVALID','effect_authority',false); END IF;
 SELECT * INTO p FROM private.lf_execution_pins_v1 WHERE execution_id=p_execution_id AND pin_kind='ARTIFACT' AND pin_key=p_key AND pin_sha256=p_sha256 ORDER BY seq DESC LIMIT 1;
 IF NOT FOUND THEN RETURN jsonb_build_object('state','ABSENT','effect_authority',false); END IF;
 m:=p.pin_payload->'material';
 IF p.pin_payload->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_TYPED_ARTIFACT_V1'
  OR m->>'execution_id' IS DISTINCT FROM p_execution_id OR private.lf_sha256_jsonb_v1(m) IS DISTINCT FROM p_sha256
  OR m->>'content_sha256' IS DISTINCT FROM encode(sha256(convert_to(m->>'content_utf8','UTF8')),'hex')
 THEN RETURN jsonb_build_object('state','UNDETERMINED','code','TYPED_ARTIFACT_DIGEST_MISMATCH','effect_authority',false); END IF;
 RETURN jsonb_build_object('state','PRESENT','execution_id',p_execution_id,'key',p_key,'sha256',p_sha256,'seq',p.seq,'stage',p.stage,'material',m,'effect_authority',false);
END $function$;
-- In the disposable shadow fixture, this predecessor does not exist on every replay.
-- The successor below replaces it, preserving service-only access as in the live migration.
CREATE OR REPLACE FUNCTION public.lf_harness_recovery_plan_v1(p_execution_id text) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT '{}'::jsonb$$;
REVOKE ALL ON FUNCTION public.lf_harness_recovery_plan_v1(text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_harness_recovery_plan_v1(text) TO service_role;
\i :migration_governed_recovery
DO $t$
DECLARE p jsonb;c jsonb;m jsonb;h text;n int:=0;
BEGIN
 p:=public.lf_harness_recovery_plan_v1('EXEC-G-A2');c:=public.lf_harness_reuse_candidate_v1('EXEC-G-A2','compose');
 IF p->>'status' IS DISTINCT FROM 'PLANNED' OR p->>'cursor' IS DISTINCT FROM 'compose'
  OR p#>>'{steps,0,decision}' IS DISTINCT FROM 'REUSE_READY'
  OR p#>'{steps,0,reuse_claim}' IS DISTINCT FROM c->'claim'
  OR p#>>'{steps,0,judge_required}' IS DISTINCT FROM 'true'
  OR p->>'effect_authority' IS DISTINCT FROM 'false' OR p#>>'{guarantees,approvals_transferred}' IS DISTINCT FROM 'false'
  OR p#>'{steps,0,evidence_payload}' IS NOT NULL THEN RAISE EXCEPTION 'GOV_REC_A:%',p; END IF;n:=n+1;
 p:=public.lf_harness_recovery_plan_v1('EXEC-G-B2');
 IF p#>>'{steps,0,source_execution_id}' IS DISTINCT FROM 'EXEC-G-B1' OR p#>>'{steps,0,decision}' IS DISTINCT FROM 'REUSE_READY' THEN RAISE EXCEPTION 'GOV_REC_B:%',p; END IF;n:=n+1;
 p:=public.lf_harness_recovery_plan_v1('EXEC-G-A3');
 IF p#>>'{steps,0,decision}' IS DISTINCT FROM 'RESUME_PENDING' OR p#>'{steps,0,reuse_claim}' IS NOT NULL THEN RAISE EXCEPTION 'GOV_REC_CROSS:%',p; END IF;n:=n+1;
 p:=public.lf_harness_recovery_plan_v1('EXEC-G-C1');
 IF p->>'in_reuse_scope' IS DISTINCT FROM 'false' OR p#>>'{steps,0,decision}' IS DISTINCT FROM 'RESUME_PENDING' THEN RAISE EXCEPTION 'GOV_REC_SCOPE:%',p; END IF;n:=n+1;
 -- Test fixture pin only; actual integrity reader checks exact bytes and digest.
 m:=jsonb_build_object('execution_id','EXEC-G-A2','operation_revision_sha256',repeat('a',64),'step_id','compose',
  'step_contract_sha256',private.lf_step_contract_set_v1('OP_REUSE_FIXTURE')->>'compose',
  'content_utf8','frozen','content_sha256',encode(sha256(convert_to('frozen','UTF8')),'hex'));
 h:=private.lf_sha256_jsonb_v1(m);
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
 VALUES('EXEC-G-A2','ARTIFACT','typed:compose:1',h,jsonb_build_object('schema_version','LF_HARNESS_TYPED_ARTIFACT_V1','material',m),'E4');
 p:=public.lf_harness_recovery_plan_v1('EXEC-G-A2');
 IF p#>>'{steps,0,decision}' IS DISTINCT FROM 'RESUME_PENDING' OR p#>'{steps,0,reuse_claim}' IS NOT NULL
  OR p#>>'{steps,0,pinned_artifact_refs,0,sha256}' IS DISTINCT FROM h THEN RAISE EXCEPTION 'GOV_REC_LOCAL_FIRST:%',p; END IF;n:=n+1;
 UPDATE private.lf_harness_shadow_scope_v1 SET reuse_targets=ARRAY['A','B','C'] WHERE operation_code='OP_REUSE_FIXTURE';
 p:=public.lf_harness_recovery_plan_v1('EXEC-G-B2');
 IF p->>'in_reuse_scope' IS DISTINCT FROM 'false' OR p#>>'{steps,0,decision}' IS DISTINCT FROM 'RESUME_PENDING' THEN RAISE EXCEPTION 'GOV_REC_DRIFT:%',p; END IF;n:=n+1;
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
 VALUES('EXEC-G-UNADMITTED','OP_REUSE_FIXTURE','OTHER','A','r','a','IN_PROGRESS','{}');
 p:=public.lf_harness_recovery_plan_v1('EXEC-G-UNADMITTED');
 IF p->>'recovery_action' IS DISTINCT FROM 'ADMIT_REQUIRED' OR p->>'status' IS DISTINCT FROM 'BLOCKED' THEN RAISE EXCEPTION 'GOV_REC_ADMISSION:%',p; END IF;n:=n+1;
 IF has_function_privilege('anon','public.lf_harness_recovery_plan_v1(text)','EXECUTE') THEN RAISE EXCEPTION 'GOV_REC_ACL'; END IF;n:=n+1;
 RAISE NOTICE 'LF_HARNESS_GOVERNED_RECOVERY_INTEGRATION_PG17_PASS %/8',n;
END $t$;


-- D05/D12: actual generic selector, recovery plan, claim guard and capture
-- across three separately born, disposable executions. No real effect or
-- model call; freshly judged clean step rows are test fixtures, not authority.
DO $incremental$
DECLARE op text:='OP_INCREMENTAL_FIXTURE'; id text; s text; p jsonb;c jsonb; x jsonb;
 scope_hash text; rev text; stage_hashes jsonb; before1 text; before2 text;
 a_old text; a_new text; bad boolean:=false; started timestamptz:=clock_timestamp();
BEGIN
 IF current_database()<>'lf_step_attempts_shadow_sandbox' THEN RAISE EXCEPTION 'UNSAFE_INCREMENTAL_DATABASE'; END IF;
 INSERT INTO public.lf_operation_steps(operation_code,step_id,step_order,execution_order,required,active)
 VALUES(op,'a',1,1,true,true),(op,'b',2,2,true,true),(op,'x',3,3,true,true),(op,'authorize',4,4,true,true);
 INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,purpose,input_required,output_payload,pass_condition,block_condition,mini_judge_code,required_evidence_keys,status)
 SELECT op,step_id,step_order,execution_order,'fixture '||step_id,'[]','{"value":"text"}','{"ok":true}','{}','INC_J','[]','ACTIVE'
 FROM public.lf_operation_steps WHERE operation_code=op;
 INSERT INTO public.lf_operation_judges(operation_code,judge_code,judge_sha,pass_if,fail_if,result_values,status)
 VALUES(op,'INC_J',repeat('b',64),'[]','[]','["STEP_CLEAN_PASS"]','ACTIVE');
 INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,judge_code,clean_result_value,blocked_result_value,return_result_value,required_evidence_keys,status)
 SELECT op,step_order,step_id,'INC_J','STEP_CLEAN_PASS','BLOCKED','RETURN_TO_WORKER_FOR_SELF_REPAIR','[]','ACTIVE_ENFORCEMENT'
 FROM public.lf_operation_steps WHERE operation_code=op;
 INSERT INTO private.lf_harness_shadow_scope_v1(operation_code,enabled,classification_version,dependency_version,normalization_version,input_locators,mode,reuse_targets)
 VALUES(op,true,1,1,3,'{"EXECUTION_MODE":[["execution_mode"]],"MODEL_ID":[["model_id"]],"SOURCE_REVISION":[["source_revision"]]}','REUSE_GOVERNED',ARRAY['INCREMENTAL']);
 rev:=public.lf_operation_revision_sha256_v1(op);
 INSERT INTO private.lf_harness_step_class_v1(operation_code,classification_version,classified_for_revision_sha256,step_id,effect_class,destination_phase,facets,dependency_mode,never_reuse,rationale)
 SELECT op,1,rev,step_id,CASE WHEN step_id='authorize' THEN 'AUTHORIZATION' ELSE 'COGNITIVE_RESULT' END,'PRELIMINARY','[]','DECLARED',step_id='authorize','disposable fixture'
 FROM public.lf_operation_steps WHERE operation_code=op;
 INSERT INTO private.lf_harness_step_edges_v1(operation_code,dependency_version,step_id,input_kind,derivation)
 VALUES(op,1,'a','SOURCE_REVISION','INFERRED_SEMANTIC'),(op,1,'b','REQUEST','INFERRED_SEMANTIC'),(op,1,'authorize','REQUEST','INFERRED_SEMANTIC');
 INSERT INTO private.lf_harness_step_edges_v1(operation_code,dependency_version,step_id,input_kind,depends_on_step_id,derivation)
 VALUES(op,1,'x','STEP','b','INFERRED_SEMANTIC');
 SELECT private.lf_sha256_jsonb_v1(to_jsonb(q)-'updated_at') INTO scope_hash FROM private.lf_harness_shadow_scope_v1 q WHERE operation_code=op;
 INSERT INTO public.lf_operation_contracts VALUES(op,'INC_REUSE',repeat('d',64),'ACTIVE_ENFORCEMENT',jsonb_build_object('harness_reuse_scope_sha256',scope_hash));
 stage_hashes:=private.lf_step_contract_set_v1(op);
 -- Run 1: A only. Run 2: A reused under a fresh fixture judgment + B built.
 -- Run 3: A's source changed, so A is rebuilt (mandatory step); B is reused
 -- and X is built. The independent B must not be invalidated by A's change.
 FOR i IN 1..3 LOOP
  id:='EXEC-INC-'||i;
  INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,request_sha256)
  VALUES(id,op,'OTHER','INCREMENTAL','r','incremental','IN_PROGRESS',
   jsonb_build_object('execution_mode','GPT_NATIVE','model_id','native','source_revision',repeat(CASE WHEN i=3 THEN '2' ELSE '1' END,64)),repeat('c',64));
  IF EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=id)
   OR EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 WHERE execution_id=id)
   OR EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=id AND (checkpoint_payload<>'{}'::jsonb OR lease_owner IS NOT NULL OR checkpoint_seq<>0))
   THEN RAISE EXCEPTION 'INC_BIRTH_NOT_CLEAN:%',id; END IF;
  -- Admission authority itself is separately tested in the lifecycle suite.
  -- Exact contract pins here are isolated fixture data.
  INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
  VALUES(id,'OPERATION_REVISION',op,rev,'{}','E1'),
        (id,'STEP_CONTRACT_SET',op,private.lf_sha256_jsonb_v1(stage_hashes),jsonb_build_object('steps',stage_hashes),'E1');
  FOR s IN SELECT step_id FROM public.lf_operation_steps WHERE operation_code=op AND step_order<=i ORDER BY execution_order LOOP
   p:=public.lf_harness_recovery_plan_v1(id);
   IF p->>'status' IS DISTINCT FROM 'PLANNED' OR p->>'cursor' IS DISTINCT FROM s
    OR p->>'effect_authority' IS DISTINCT FROM 'false' OR p#>>'{guarantees,approvals_transferred}' IS DISTINCT FROM 'false'
    OR p#>>'{guarantees,effects_transferred}' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'INC_PLAN:%:%:%',id,s,p; END IF;
   SELECT z INTO x FROM jsonb_array_elements(p->'steps') z WHERE z->>'step_id'=s;
   c:=public.lf_harness_reuse_candidate_v1(id,s);
   IF (i=2 AND s='a') OR (i=3 AND s='b') THEN
    IF x->>'decision' IS DISTINCT FROM 'REUSE_READY' OR x->>'judge_required' IS DISTINCT FROM 'true'
     OR c->>'source_execution_id' IS DISTINCT FROM 'EXEC-INC-'||(i-1)
     OR x->'reuse_claim' IS DISTINCT FROM c->'claim' THEN RAISE EXCEPTION 'INC_EXPECTED_REUSE:%:%:%',id,s,p; END IF;
    -- Tampered material must fail at the actual BEFORE trigger, not just in the plan.
    IF i=2 AND s='a' THEN
     BEGIN
      INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
      VALUES(id,1,s,'STEP_CLEAN_PASS','fixture://forged',c->'evidence_payload'||jsonb_build_object('value','forged','harness_reuse',c->'claim'));
     EXCEPTION WHEN OTHERS THEN bad:=SQLERRM LIKE 'LF_HARNESS_REUSE_CLAIM_INVALID:%'; END;
     IF NOT bad THEN RAISE EXCEPTION 'INC_FORGED_CLAIM_ACCEPTED'; END IF;
    END IF;
    INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
    SELECT id,step_order,s,'STEP_CLEAN_PASS','fixture://fresh-judgment/'||id||'/'||s,
      c->'evidence_payload'||jsonb_build_object('harness_reuse',c->'claim')
    FROM public.lf_operation_steps WHERE operation_code=op AND step_id=s;
    IF NOT EXISTS(SELECT 1 FROM private.lf_operation_step_attempts_v1 WHERE execution_id=id AND step_id=s
      AND reuse_decision='REUSE_ARTIFACT_REJUDGE' AND outcome='CLEAN' AND artifact_equal_to_reuse_source) THEN RAISE EXCEPTION 'INC_REUSE_RECEIPT:%:%',id,s; END IF;
   ELSE
    IF x->>'decision' IS DISTINCT FROM 'RESUME_PENDING' OR c->>'status' IS DISTINCT FROM 'NO_CANDIDATE'
     THEN RAISE EXCEPTION 'INC_EXPECTED_BUILD:%:%:%',id,s,c; END IF;
    INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
    SELECT id,step_order,s,'STEP_CLEAN_PASS','fixture://fresh-build/'||id||'/'||s,jsonb_build_object('value',CASE WHEN s='a' AND i=3 THEN 'a-v2' ELSE s||'-v1' END)
    FROM public.lf_operation_steps WHERE operation_code=op AND step_id=s;
    IF NOT EXISTS(SELECT 1 FROM private.lf_operation_step_attempts_v1 WHERE execution_id=id AND step_id=s
      AND reuse_decision='FULL_BUILD_AND_JUDGE' AND outcome='CLEAN' AND identity_verifiable AND build_inputs_complete)
      THEN RAISE EXCEPTION 'INC_BUILD_RECEIPT:%:%',id,s; END IF;
   END IF;
  END LOOP;
  IF public.lf_harness_reuse_candidate_v1(id,'authorize')->>'reason' IS DISTINCT FROM 'STEP_NOT_REUSABLE'
   THEN RAISE EXCEPTION 'INC_AUTHORIZATION_REUSE:%',id; END IF;
  p:=public.lf_harness_recovery_plan_v1(id);
  IF p->>'cursor' IS DISTINCT FROM (CASE i WHEN 1 THEN 'b' WHEN 2 THEN 'x' ELSE 'authorize' END)
   THEN RAISE EXCEPTION 'INC_NEXT_CURSOR:%:%',id,p; END IF;
  IF i=1 THEN SELECT md5(jsonb_agg(to_jsonb(z) ORDER BY step_order)::text) INTO before1 FROM public.lf_operation_execution_steps z WHERE execution_id=id;
  ELSIF i=2 THEN SELECT md5(jsonb_agg(to_jsonb(z) ORDER BY step_order)::text) INTO before2 FROM public.lf_operation_execution_steps z WHERE execution_id=id; END IF;
  RAISE NOTICE 'LF_HARNESS_INCREMENTAL_RUN %', jsonb_build_object('execution_id',id,'next_step',p->>'cursor',
   'receipts',(SELECT jsonb_agg(jsonb_build_object('step',step_id,'decision',reuse_decision,'source_attempt_id',would_reuse_from_attempt_id,
    'build_sha256',build_sha256,'artifact_sha256',artifact_sha256,'effect_class',effect_class) ORDER BY step_order)
    FROM private.lf_operation_step_attempts_v1 WHERE execution_id=id),'approvals_transferred',false,'effects_transferred',false,'fixture_only',true);
 END LOOP;
 SELECT build_sha256 INTO a_old FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-INC-1' AND step_id='a';
 SELECT build_sha256 INTO a_new FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-INC-3' AND step_id='a';
 IF a_old IS NULL OR a_new IS NULL OR a_old=a_new THEN RAISE EXCEPTION 'INC_CHANGED_SOURCE_NOT_INVALIDATED'; END IF;
 IF before1 IS DISTINCT FROM (SELECT md5(jsonb_agg(to_jsonb(z) ORDER BY step_order)::text) FROM public.lf_operation_execution_steps z WHERE execution_id='EXEC-INC-1')
 OR before2 IS DISTINCT FROM (SELECT md5(jsonb_agg(to_jsonb(z) ORDER BY step_order)::text) FROM public.lf_operation_execution_steps z WHERE execution_id='EXEC-INC-2')
 THEN RAISE EXCEPTION 'INC_HISTORY_CHANGED'; END IF;
 RAISE NOTICE 'LF_HARNESS_D05_D12_INCREMENTAL_PG17_PASS runs=3 elapsed_ms=% fixture_only=true',round(extract(epoch FROM clock_timestamp()-started)*1000,3);
END $incremental$;



-- Bounded D11 qualification: reuse across judge-only revision vs binding drift.
-- The revision function in this disposable suite is a fixture projection.
-- Temporarily give it a digest of the actual projected contracts/judges so
-- this test exercises revision changes, not a constant-revision stub.
-- Real reuse selector, claim guard and shadow capture are not replaced.
BEGIN;
CREATE OR REPLACE FUNCTION public.lf_operation_revision_sha256_v1(p text)
RETURNS text LANGUAGE sql STABLE AS $rejudge_revision$
 SELECT private.lf_sha256_jsonb_v1(jsonb_build_object(
   'step_contracts',private.lf_step_contract_set_v1(p),
   'judges',(SELECT jsonb_agg(to_jsonb(j) ORDER BY judge_code)
             FROM public.lf_operation_judges j WHERE operation_code=p AND status='ACTIVE')))
$rejudge_revision$;
DO $rejudge$
DECLARE op text:='OP_REJUDGE_FIXTURE'; id text; rev text; pins jsonb; scope_hash text;
 source private.lf_operation_step_attempts_v1%ROWTYPE;
 actual private.lf_operation_step_attempts_v1%ROWTYPE;
 e public.lf_operation_execution%ROWTYPE; sc private.lf_harness_shadow_scope_v1%ROWTYPE;
 ident jsonb; candidate jsonb; first_rev text; first_pin text; second_rev text; n int:=0; version_num int:=1; refused boolean:=false;
 baseline2 private.lf_operation_step_attempts_v1%ROWTYPE;
BEGIN
 IF current_database()<>'lf_step_attempts_shadow_sandbox' THEN RAISE EXCEPTION 'UNSAFE_REJUDGE_DATABASE'; END IF;
 INSERT INTO public.lf_operation_steps(operation_code,step_id,step_order,execution_order,required,active)
 VALUES(op,'compose',1,1,true,true),(op,'authorize',2,2,true,true);
 INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,purpose,input_required,output_payload,pass_condition,block_condition,mini_judge_code,required_evidence_keys,status)
 SELECT op,step_id,step_order,execution_order,'fixture '||step_id,'[]','{"value":"text"}','{"ok":true}','{}','J_A','[]','ACTIVE'
 FROM public.lf_operation_steps WHERE operation_code=op;
 INSERT INTO public.lf_operation_judges(operation_code,judge_code,judge_sha,pass_if,fail_if,result_values,status)
 VALUES(op,'J_A',repeat('a',64),'[]','[]','["STEP_CLEAN_PASS"]','ACTIVE');
 INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,judge_code,clean_result_value,blocked_result_value,return_result_value,required_evidence_keys,status)
 SELECT op,step_order,step_id,'J_A','STEP_CLEAN_PASS','BLOCKED','RETURN_TO_WORKER_FOR_SELF_REPAIR','[]','ACTIVE_ENFORCEMENT'
 FROM public.lf_operation_steps WHERE operation_code=op;
 INSERT INTO private.lf_harness_shadow_scope_v1(operation_code,enabled,classification_version,dependency_version,normalization_version,input_locators,mode,reuse_targets)
 VALUES(op,true,1,1,3,'{"EXECUTION_MODE":[["execution_mode"]],"MODEL_ID":[["model_id"]]}','REUSE_GOVERNED',ARRAY['REJUDGE']);
 SELECT private.lf_sha256_jsonb_v1(to_jsonb(q)-'updated_at') INTO scope_hash FROM private.lf_harness_shadow_scope_v1 q WHERE operation_code=op;
 INSERT INTO public.lf_operation_contracts VALUES(op,'REJUDGE_REUSE',repeat('d',64),'ACTIVE_ENFORCEMENT',jsonb_build_object('harness_reuse_scope_sha256',scope_hash));
 rev:=public.lf_operation_revision_sha256_v1(op);
 INSERT INTO private.lf_harness_step_class_v1(operation_code,classification_version,classified_for_revision_sha256,step_id,effect_class,destination_phase,facets,dependency_mode,never_reuse,rationale)
 SELECT op,1,rev,step_id,CASE WHEN step_id='authorize' THEN 'AUTHORIZATION' ELSE 'COGNITIVE_RESULT' END,'PRELIMINARY','[]','DECLARED',step_id='authorize','disposable qualification'
 FROM public.lf_operation_steps WHERE operation_code=op;
 INSERT INTO private.lf_harness_step_edges_v1(operation_code,dependency_version,step_id,input_kind,derivation)
 VALUES(op,1,'compose','REQUEST','INFERRED_SEMANTIC'),(op,1,'authorize','REQUEST','INFERRED_SEMANTIC');
 FOR i IN 1..6 LOOP
  id:='EXEC-REJUDGE-'||i;
  IF i=2 THEN
   UPDATE public.lf_operation_judges SET judge_sha=repeat('b',64),pass_if='["new evaluation criterion"]'::jsonb
    WHERE operation_code=op AND judge_code='J_A';
   -- The old classification may not be relabelled to the new revision.
   BEGIN
    UPDATE private.lf_harness_step_class_v1 SET classified_for_revision_sha256=public.lf_operation_revision_sha256_v1(op) WHERE operation_code=op AND classification_version=1;
   EXCEPTION WHEN OTHERS THEN refused:=SQLERRM='LF_HARNESS_APPEND_ONLY:lf_harness_step_class_v1:UPDATE'; END;
   IF NOT refused THEN RAISE EXCEPTION 'REJUDGE_APPEND_ONLY_NOT_ENFORCED'; END IF;
  ELSIF i=3 OR i=6 THEN
   IF i=6 THEN
    INSERT INTO public.lf_operation_judges(operation_code,judge_code,judge_sha,pass_if,fail_if,result_values,status)
    VALUES(op,'J_B',repeat('c',64),'[]','[]','["STEP_CLEAN_PASS"]','ACTIVE');
    UPDATE public.lf_operation_step_contracts SET mini_judge_code='J_B' WHERE operation_code=op AND step_id='compose';
    UPDATE public.lf_operation_step_judge_bindings SET judge_code='J_B' WHERE operation_code=op AND step_id='compose';
   END IF;
   version_num:=version_num+1;
   rev:=public.lf_operation_revision_sha256_v1(op);
   INSERT INTO private.lf_harness_step_class_v1(operation_code,classification_version,classified_for_revision_sha256,step_id,effect_class,destination_phase,facets,dependency_mode,never_reuse,rationale)
   SELECT op,version_num,rev,step_id,effect_class,destination_phase,facets,dependency_mode,never_reuse,rationale
   FROM private.lf_harness_step_class_v1 WHERE operation_code=op AND classification_version=version_num-1;
   UPDATE private.lf_harness_shadow_scope_v1 SET classification_version=version_num WHERE operation_code=op;
   SELECT private.lf_sha256_jsonb_v1(to_jsonb(q)-'updated_at') INTO scope_hash FROM private.lf_harness_shadow_scope_v1 q WHERE operation_code=op;
   UPDATE public.lf_operation_contracts SET allowed=jsonb_build_object('harness_reuse_scope_sha256',scope_hash) WHERE operation_code=op AND contract_code='REJUDGE_REUSE';
  END IF;
  rev:=public.lf_operation_revision_sha256_v1(op);
  pins:=private.lf_step_contract_set_v1(op);
  INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,request_sha256)
  VALUES(id,op,'OTHER','REJUDGE','r','rejudge','IN_PROGRESS',
    '{"execution_mode":"GPT_NATIVE","model_id":"native"}',repeat(CASE WHEN i=5 THEN 'e' ELSE 'd' END,64));
  INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
  VALUES(id,'OPERATION_REVISION',op,rev,'{}','E1'),
        (id,'STEP_CONTRACT_SET',op,private.lf_sha256_jsonb_v1(pins),jsonb_build_object('steps',pins),'E1');
  SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=id;
  SELECT * INTO sc FROM private.lf_harness_shadow_scope_v1 WHERE operation_code=op;
  ident:=private.lf_harness_build_identity_v1(e,sc,'compose','{}');
  IF ident->>'identity_verifiable' IS DISTINCT FROM (CASE WHEN i=2 THEN 'false' ELSE 'true' END)
   OR ident->>'complete' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'REJUDGE_IDENTITY_UNEXPECTED:%:%',i,ident; END IF;
  candidate:=public.lf_harness_reuse_candidate_v1(id,'compose');
  IF i=1 THEN
   first_rev:=rev;first_pin:=pins->>'compose';
   IF candidate->>'status' IS DISTINCT FROM 'NO_CANDIDATE' THEN RAISE EXCEPTION 'REJUDGE_UNEXPECTED_BASELINE:%',candidate; END IF;
   INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
   VALUES(id,1,'compose','STEP_CLEAN_PASS','fixture://rejudge/baseline','{"value":"stable artifact"}');
   SELECT * INTO source FROM private.lf_operation_step_attempts_v1 WHERE execution_id=id AND step_id='compose';
   IF source.attempt_id IS NULL OR source.outcome IS DISTINCT FROM 'CLEAN' THEN RAISE EXCEPTION 'REJUDGE_BASELINE_CAPTURE'; END IF;
  ELSIF i=2 THEN
   second_rev:=rev;
   IF rev=first_rev OR pins->>'compose' IS DISTINCT FROM first_pin OR ident->>'build_sha256' IS DISTINCT FROM source.build_sha256
    OR candidate->>'status' IS DISTINCT FROM 'NO_CANDIDATE' OR candidate->>'reason' IS DISTINCT FROM 'REVISION_IDENTITY_UNVERIFIABLE'
    THEN RAISE EXCEPTION 'REJUDGE_STALE_CLASSIFICATION_NOT_REFUSED:%',candidate; END IF;
  ELSIF i=3 THEN
   -- Reclassification is append-only and must remain part of identity.
   -- The original desired cross-revision rejudge is NOT satisfied by this baseline.
   IF rev IS DISTINCT FROM second_rev OR pins->>'compose' IS DISTINCT FROM first_pin
    OR ident#>>'{build_inputs,worker_contract_sha256}' IS DISTINCT FROM source.build_inputs->>'worker_contract_sha256'
    OR ident->>'build_sha256' IS NOT DISTINCT FROM source.build_sha256
    OR candidate->>'status' IS DISTINCT FROM 'NO_CANDIDATE' OR candidate->>'reason' IS DISTINCT FROM 'NO_PRIOR_CLEAN_BUILD_WITH_SAME_IDENTITY'
    THEN RAISE EXCEPTION 'REJUDGE_NEW_CLASSIFICATION_BASELINE_UNEXPECTED:%',candidate; END IF;
   INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
   VALUES(id,1,'compose','STEP_CLEAN_PASS','fixture://rejudge/rebuilt','{"value":"stable artifact"}');
   SELECT * INTO baseline2 FROM private.lf_operation_step_attempts_v1 WHERE execution_id=id AND step_id='compose';
   IF baseline2.attempt_id IS NULL OR baseline2.reuse_decision IS DISTINCT FROM 'FULL_BUILD_AND_JUDGE'
    OR baseline2.artifact_sha256 IS DISTINCT FROM source.artifact_sha256
    OR baseline2.evaluation_sha256 IS NULL OR baseline2.evaluation_sha256=source.evaluation_sha256
    THEN RAISE EXCEPTION 'REJUDGE_REBUILD_RECEIPT_UNEXPECTED:%',to_jsonb(baseline2); END IF;
  ELSIF i=4 THEN
   IF candidate->>'status' IS DISTINCT FROM 'CANDIDATE' OR candidate->>'judge_required' IS DISTINCT FROM 'true'
    OR candidate#>>'{claim,source_attempt_id}' IS DISTINCT FROM baseline2.attempt_id::text
    THEN RAISE EXCEPTION 'REJUDGE_SAME_REVISION_CONTROL_FAILED:%',candidate; END IF;
   INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
   VALUES(id,1,'compose','STEP_CLEAN_PASS','fixture://rejudge/same-revision',candidate->'evidence_payload'||jsonb_build_object('harness_reuse',candidate->'claim'));
   SELECT * INTO actual FROM private.lf_operation_step_attempts_v1 WHERE execution_id=id AND step_id='compose';
   IF actual.attempt_id IS NULL OR actual.reuse_decision IS DISTINCT FROM 'REUSE_ARTIFACT_REJUDGE'
    OR actual.build_sha256 IS DISTINCT FROM baseline2.build_sha256 OR actual.artifact_sha256 IS DISTINCT FROM baseline2.artifact_sha256
    OR actual.artifact_equal_to_reuse_source IS DISTINCT FROM true
    THEN RAISE EXCEPTION 'REJUDGE_SAME_REVISION_HASH_RECEIPT:%',to_jsonb(actual); END IF;
  ELSIF i=5 THEN
   IF pins->>'compose' IS DISTINCT FROM first_pin OR ident->>'build_sha256' IS NOT DISTINCT FROM baseline2.build_sha256
    OR candidate->>'status' IS DISTINCT FROM 'NO_CANDIDATE' THEN RAISE EXCEPTION 'REJUDGE_INPUT_DRIFT_ACCEPTED:%',candidate; END IF;
  ELSE
   IF rev=second_rev OR pins->>'compose' IS NOT DISTINCT FROM first_pin
    OR ident#>>'{build_inputs,worker_contract_sha256}' IS DISTINCT FROM source.build_inputs->>'worker_contract_sha256'
    OR candidate->>'status' IS DISTINCT FROM 'NO_CANDIDATE' THEN RAISE EXCEPTION 'REJUDGE_BINDING_DRIFT_ACCEPTED:%',candidate; END IF;
  END IF;
  IF public.lf_harness_reuse_candidate_v1(id,'authorize')->>'reason' IS DISTINCT FROM 'STEP_NOT_REUSABLE' THEN RAISE EXCEPTION 'REJUDGE_AUTHORITY_TRANSFER'; END IF;
  n:=n+1;
  RAISE NOTICE 'LF_REJUDGE_QUALIFICATION_CASE=%',jsonb_build_object('case',i,'revision',rev,'step_pin',pins->>'compose',
    'classification_version',version_num,'build_sha256',ident->>'build_sha256','worker_contract_sha256',ident#>>'{build_inputs,worker_contract_sha256}',
    'candidate_status',candidate->>'status','candidate_reason',candidate->>'reason',
    'source_artifact_sha256',source.artifact_sha256,'rebuilt_artifact_sha256',baseline2.artifact_sha256,
    'same_revision_reused_artifact_sha256',CASE WHEN i=4 THEN actual.artifact_sha256 ELSE NULL END,
    'source_evaluation_sha256',source.evaluation_sha256,'rebuilt_evaluation_sha256',baseline2.evaluation_sha256,
    'fixture_only',true,'revision_projection',true,'effect_authority',false,'actual_model_judge_attested',false);
 END LOOP;
 IF NOT EXISTS(SELECT 1 FROM private.lf_harness_step_class_v1 WHERE operation_code=op AND classification_version=1 AND classified_for_revision_sha256=first_rev)
  THEN RAISE EXCEPTION 'REJUDGE_HISTORY_CHANGED'; END IF;
 RAISE NOTICE 'LF_REJUDGE_BASELINE_DIAGNOSTIC_PASS %/6 cross_revision_rejudge=false fixture_only=true revision_projection=true',n;
END $rejudge$;
ROLLBACK;


-- Separate positive/negative compatibility qualification; preserve original diagnostic.
-- The revision function in this disposable suite is a fixture projection.
-- Temporarily give it a digest of the actual projected contracts/judges so
-- this test exercises revision changes, not a constant-revision stub.
-- Candidate build identity and selector; retain existing claim guard and capture trigger.
BEGIN;
\ir ../../sandbox/lf_contract_gate_test/adaptive_harness/d11_qualification/reuse_cross_revision_candidate.sql
CREATE OR REPLACE FUNCTION public.lf_operation_revision_sha256_v1(p text)
RETURNS text LANGUAGE sql STABLE AS $rejudge_revision$
 SELECT private.lf_sha256_jsonb_v1(jsonb_build_object(
   'step_contracts',private.lf_step_contract_set_v1(p),
   'judges',(SELECT jsonb_agg(to_jsonb(j) ORDER BY judge_code)
             FROM public.lf_operation_judges j WHERE operation_code=p AND status='ACTIVE')))
$rejudge_revision$;
DO $rejudge$
DECLARE op text:='OP_REJUDGE_'||replace(gen_random_uuid()::text,'-',''); id text; rev text; pins jsonb; scope_hash text;
 source private.lf_operation_step_attempts_v1%ROWTYPE;
 actual private.lf_operation_step_attempts_v1%ROWTYPE;
 e public.lf_operation_execution%ROWTYPE; sc private.lf_harness_shadow_scope_v1%ROWTYPE;
 ident jsonb; candidate jsonb; first_rev text; first_pin text; second_rev text; n int:=0; version_num int:=1; refused boolean:=false;
 baseline2 private.lf_operation_step_attempts_v1%ROWTYPE;
BEGIN
 IF current_database()<>'lf_step_attempts_shadow_sandbox' THEN RAISE EXCEPTION 'UNSAFE_REJUDGE_DATABASE'; END IF;
 INSERT INTO public.lf_operation_steps(operation_code,step_id,step_order,execution_order,required,active)
 VALUES(op,'compose',1,1,true,true),(op,'authorize',2,2,true,true);
 INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,purpose,input_required,output_payload,pass_condition,block_condition,mini_judge_code,required_evidence_keys,status)
 SELECT op,step_id,step_order,execution_order,'fixture '||step_id,'[]','{"value":"text"}','{"ok":true}','{}','J_A','[]','ACTIVE'
 FROM public.lf_operation_steps WHERE operation_code=op;
 INSERT INTO public.lf_operation_judges(operation_code,judge_code,judge_sha,pass_if,fail_if,result_values,status)
 VALUES(op,'J_A',repeat('a',64),'[]','[]','["STEP_CLEAN_PASS"]','ACTIVE');
 INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,judge_code,clean_result_value,blocked_result_value,return_result_value,required_evidence_keys,status)
 SELECT op,step_order,step_id,'J_A','STEP_CLEAN_PASS','BLOCKED','RETURN_TO_WORKER_FOR_SELF_REPAIR','[]','ACTIVE_ENFORCEMENT'
 FROM public.lf_operation_steps WHERE operation_code=op;
 INSERT INTO private.lf_harness_shadow_scope_v1(operation_code,enabled,classification_version,dependency_version,normalization_version,input_locators,mode,reuse_targets)
 VALUES(op,true,1,1,3,'{"EXECUTION_MODE":[["execution_mode"]],"MODEL_ID":[["model_id"]]}','REUSE_GOVERNED',ARRAY['REJUDGE']);
 SELECT private.lf_sha256_jsonb_v1(to_jsonb(q)-'updated_at') INTO scope_hash FROM private.lf_harness_shadow_scope_v1 q WHERE operation_code=op;
 INSERT INTO public.lf_operation_contracts VALUES(op,'REJUDGE_REUSE',repeat('d',64),'ACTIVE_ENFORCEMENT',jsonb_build_object('harness_reuse_scope_sha256',scope_hash,'harness_cross_revision_rejudge','CLASSIFICATION_SEMANTICS_V1'));
 rev:=public.lf_operation_revision_sha256_v1(op);
 INSERT INTO private.lf_harness_step_class_v1(operation_code,classification_version,classified_for_revision_sha256,step_id,effect_class,destination_phase,facets,dependency_mode,never_reuse,rationale)
 SELECT op,1,rev,step_id,CASE WHEN step_id='authorize' THEN 'AUTHORIZATION' ELSE 'COGNITIVE_RESULT' END,'PRELIMINARY','[]','DECLARED',step_id='authorize','disposable qualification'
 FROM public.lf_operation_steps WHERE operation_code=op;
 INSERT INTO private.lf_harness_step_edges_v1(operation_code,dependency_version,step_id,input_kind,derivation)
 VALUES(op,1,'compose','REQUEST','INFERRED_SEMANTIC'),(op,1,'authorize','REQUEST','INFERRED_SEMANTIC');
 FOR i IN 1..7 LOOP
  id:='EXEC-'||op||'-'||i;
  IF i=2 THEN
   UPDATE public.lf_operation_judges SET judge_sha=repeat('b',64),pass_if='["new evaluation criterion"]'::jsonb
    WHERE operation_code=op AND judge_code='J_A';
   -- The old classification may not be relabelled to the new revision.
   BEGIN
    UPDATE private.lf_harness_step_class_v1 SET classified_for_revision_sha256=public.lf_operation_revision_sha256_v1(op) WHERE operation_code=op AND classification_version=1;
   EXCEPTION WHEN OTHERS THEN refused:=SQLERRM='LF_HARNESS_APPEND_ONLY:lf_harness_step_class_v1:UPDATE'; END;
   IF NOT refused THEN RAISE EXCEPTION 'REJUDGE_APPEND_ONLY_NOT_ENFORCED'; END IF;
  ELSIF i IN (3,6,7) THEN
   IF i=7 THEN
    INSERT INTO public.lf_operation_judges(operation_code,judge_code,judge_sha,pass_if,fail_if,result_values,status)
    VALUES(op,'J_B',repeat('c',64),'[]','[]','["STEP_CLEAN_PASS"]','ACTIVE');
    UPDATE public.lf_operation_step_contracts SET mini_judge_code='J_B' WHERE operation_code=op AND step_id='compose';
    UPDATE public.lf_operation_step_judge_bindings SET judge_code='J_B' WHERE operation_code=op AND step_id='compose';
   END IF;
   version_num:=version_num+1;
   rev:=public.lf_operation_revision_sha256_v1(op);
   INSERT INTO private.lf_harness_step_class_v1(operation_code,classification_version,classified_for_revision_sha256,step_id,effect_class,destination_phase,facets,dependency_mode,never_reuse,rationale)
   SELECT op,version_num,rev,step_id,effect_class,destination_phase,facets,dependency_mode,never_reuse,
    CASE WHEN i=6 AND step_id='compose' THEN 'changed classification material' ELSE 'disposable qualification' END
   FROM private.lf_harness_step_class_v1 WHERE operation_code=op AND classification_version=version_num-1;
   UPDATE private.lf_harness_shadow_scope_v1 SET classification_version=version_num WHERE operation_code=op;
   SELECT private.lf_sha256_jsonb_v1(to_jsonb(q)-'updated_at') INTO scope_hash FROM private.lf_harness_shadow_scope_v1 q WHERE operation_code=op;
   UPDATE public.lf_operation_contracts SET allowed=jsonb_build_object('harness_reuse_scope_sha256',scope_hash,'harness_cross_revision_rejudge','CLASSIFICATION_SEMANTICS_V1') WHERE operation_code=op AND contract_code='REJUDGE_REUSE';
  END IF;
  rev:=public.lf_operation_revision_sha256_v1(op);
  pins:=private.lf_step_contract_set_v1(op);
  INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,request_sha256)
  VALUES(id,op,'OTHER','REJUDGE','r','rejudge','IN_PROGRESS',
    '{"execution_mode":"GPT_NATIVE","model_id":"native"}',repeat(CASE WHEN i=5 THEN 'e' ELSE 'd' END,64));
  INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
  VALUES(id,'OPERATION_REVISION',op,rev,'{}','E1'),
        (id,'STEP_CONTRACT_SET',op,private.lf_sha256_jsonb_v1(pins),jsonb_build_object('steps',pins),'E1');
  SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=id;
  SELECT * INTO sc FROM private.lf_harness_shadow_scope_v1 WHERE operation_code=op;
  ident:=private.lf_harness_build_identity_v1(e,sc,'compose','{}');
  IF ident->>'identity_verifiable' IS DISTINCT FROM (CASE WHEN i=2 THEN 'false' ELSE 'true' END)
   OR ident->>'complete' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'REJUDGE_IDENTITY_UNEXPECTED:%:%',i,ident; END IF;
  candidate:=public.lf_harness_reuse_candidate_v1(id,'compose');
  IF i=1 THEN
   first_rev:=rev;first_pin:=pins->>'compose';
   IF candidate->>'status' IS DISTINCT FROM 'NO_CANDIDATE' THEN RAISE EXCEPTION 'REJUDGE_UNEXPECTED_BASELINE:%',candidate; END IF;
   INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
   VALUES(id,1,'compose','STEP_CLEAN_PASS','fixture://rejudge/baseline','{"value":"stable artifact"}');
   SELECT * INTO source FROM private.lf_operation_step_attempts_v1 WHERE execution_id=id AND step_id='compose';
   IF source.attempt_id IS NULL OR source.outcome IS DISTINCT FROM 'CLEAN' THEN RAISE EXCEPTION 'REJUDGE_BASELINE_CAPTURE'; END IF;
  ELSIF i=2 THEN
   second_rev:=rev;
   IF rev=first_rev OR pins->>'compose' IS DISTINCT FROM first_pin OR ident->>'build_sha256' IS DISTINCT FROM source.build_sha256
    OR candidate->>'status' IS DISTINCT FROM 'NO_CANDIDATE' OR candidate->>'reason' IS DISTINCT FROM 'REVISION_IDENTITY_UNVERIFIABLE'
    THEN RAISE EXCEPTION 'REJUDGE_STALE_CLASSIFICATION_NOT_REFUSED:%',candidate; END IF;
  ELSIF i=3 THEN
   IF rev IS DISTINCT FROM second_rev OR pins->>'compose' IS DISTINCT FROM first_pin
    OR ident#>>'{build_inputs,worker_contract_sha256}' IS DISTINCT FROM source.build_inputs->>'worker_contract_sha256'
    OR ident->>'build_sha256' IS DISTINCT FROM source.build_sha256
    OR candidate->>'status' IS DISTINCT FROM 'CANDIDATE' OR candidate->>'judge_required' IS DISTINCT FROM 'true'
    OR candidate#>>'{claim,source_attempt_id}' IS DISTINCT FROM source.attempt_id::text
    THEN RAISE EXCEPTION 'CROSS_REVISION_REUSE_NOT_SELECTED:%',candidate; END IF;
   INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
   VALUES(id,1,'compose','STEP_CLEAN_PASS','fixture://rejudge/cross-revision',
    candidate->'evidence_payload'||jsonb_build_object('harness_reuse',candidate->'claim'));
   SELECT * INTO baseline2 FROM private.lf_operation_step_attempts_v1 WHERE execution_id=id AND step_id='compose';
   IF baseline2.attempt_id IS NULL OR baseline2.reuse_decision IS DISTINCT FROM 'REUSE_ARTIFACT_REJUDGE'
    OR baseline2.build_sha256 IS DISTINCT FROM source.build_sha256
    OR baseline2.artifact_sha256 IS DISTINCT FROM source.artifact_sha256
    OR baseline2.artifact_equal_to_reuse_source IS DISTINCT FROM true
    OR baseline2.would_reuse_from_attempt_id IS DISTINCT FROM source.attempt_id
    OR baseline2.evaluation_sha256 IS NULL OR baseline2.evaluation_sha256=source.evaluation_sha256
    THEN RAISE EXCEPTION 'CROSS_REVISION_REUSE_RECEIPT_UNEXPECTED:%',to_jsonb(baseline2); END IF;
   RAISE NOTICE 'LF_CROSS_REVISION_REUSE_RECEIPT=%',jsonb_build_object(
    'source_attempt_id',source.attempt_id,'new_attempt_id',baseline2.attempt_id,'decision',baseline2.reuse_decision,
    'source_revision',source.operation_revision_sha256,'target_revision',baseline2.operation_revision_sha256,
    'build_sha256',baseline2.build_sha256,'artifact_sha256',baseline2.artifact_sha256,
    'old_evaluation_sha256',source.evaluation_sha256,'new_evaluation_sha256',baseline2.evaluation_sha256,
    'artifact_equal',baseline2.artifact_equal_to_reuse_source,'NO_APPROVAL_TRANSFER',true,
    'fixture_only',true,'actual_model_judge_attested',false);
  ELSIF i=4 THEN
   IF candidate->>'status' IS DISTINCT FROM 'CANDIDATE' OR candidate->>'judge_required' IS DISTINCT FROM 'true'
    OR candidate#>>'{claim,source_attempt_id}' IS DISTINCT FROM baseline2.attempt_id::text
    THEN RAISE EXCEPTION 'REJUDGE_SAME_REVISION_CONTROL_FAILED:%',candidate; END IF;
   INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
   VALUES(id,1,'compose','STEP_CLEAN_PASS','fixture://rejudge/same-revision',candidate->'evidence_payload'||jsonb_build_object('harness_reuse',candidate->'claim'));
   SELECT * INTO actual FROM private.lf_operation_step_attempts_v1 WHERE execution_id=id AND step_id='compose';
   IF actual.attempt_id IS NULL OR actual.reuse_decision IS DISTINCT FROM 'REUSE_ARTIFACT_REJUDGE'
    OR actual.build_sha256 IS DISTINCT FROM baseline2.build_sha256 OR actual.artifact_sha256 IS DISTINCT FROM baseline2.artifact_sha256
    OR actual.artifact_equal_to_reuse_source IS DISTINCT FROM true
    THEN RAISE EXCEPTION 'REJUDGE_SAME_REVISION_HASH_RECEIPT:%',to_jsonb(actual); END IF;
  ELSIF i=5 THEN
   IF pins->>'compose' IS DISTINCT FROM first_pin OR ident->>'build_sha256' IS NOT DISTINCT FROM baseline2.build_sha256
    OR candidate->>'status' IS DISTINCT FROM 'NO_CANDIDATE' THEN RAISE EXCEPTION 'REJUDGE_INPUT_DRIFT_ACCEPTED:%',candidate; END IF;
  ELSIF i=6 THEN
   IF pins->>'compose' IS DISTINCT FROM first_pin
    OR ident->>'build_sha256' IS NOT DISTINCT FROM source.build_sha256
    OR candidate->>'status' IS DISTINCT FROM 'NO_CANDIDATE' THEN RAISE EXCEPTION 'REJUDGE_CLASSIFICATION_DRIFT_ACCEPTED:%',candidate; END IF;
  ELSE
   IF rev=second_rev OR pins->>'compose' IS NOT DISTINCT FROM first_pin
    OR ident#>>'{build_inputs,worker_contract_sha256}' IS DISTINCT FROM source.build_inputs->>'worker_contract_sha256'
    OR candidate->>'status' IS DISTINCT FROM 'NO_CANDIDATE' THEN RAISE EXCEPTION 'REJUDGE_BINDING_DRIFT_ACCEPTED:%',candidate; END IF;
  END IF;
  IF public.lf_harness_reuse_candidate_v1(id,'authorize')->>'reason' IS DISTINCT FROM 'STEP_NOT_REUSABLE' THEN RAISE EXCEPTION 'REJUDGE_AUTHORITY_TRANSFER'; END IF;
  n:=n+1;
  RAISE NOTICE 'LF_CROSS_REVISION_QUALIFICATION_CASE=%',jsonb_build_object('case',i,'revision',rev,'step_pin',pins->>'compose',
    'classification_version',version_num,'build_sha256',ident->>'build_sha256','worker_contract_sha256',ident#>>'{build_inputs,worker_contract_sha256}',
    'candidate_status',candidate->>'status','candidate_reason',candidate->>'reason',
    'source_artifact_sha256',source.artifact_sha256,'rebuilt_artifact_sha256',baseline2.artifact_sha256,
    'same_revision_reused_artifact_sha256',CASE WHEN i=4 THEN actual.artifact_sha256 ELSE NULL END,
    'source_evaluation_sha256',source.evaluation_sha256,'rebuilt_evaluation_sha256',baseline2.evaluation_sha256,
    'fixture_only',true,'revision_projection',true,'effect_authority',false,'actual_model_judge_attested',false);
 END LOOP;
 IF NOT EXISTS(SELECT 1 FROM private.lf_harness_step_class_v1 WHERE operation_code=op AND classification_version=1 AND classified_for_revision_sha256=first_rev)
  THEN RAISE EXCEPTION 'REJUDGE_HISTORY_CHANGED'; END IF;
 RAISE NOTICE 'LF_CROSS_REVISION_REJUDGE_PG17_PASS %/7 cross_revision_rejudge=true fixture_only=true revision_projection=true',n;
END $rejudge$;
ROLLBACK;


\if :{?d07_failure_proof}
SET client_min_messages=notice;
DO $preimage$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_harness_recovery_plan_v1(text)'::regprocedure)<>'b1872b9a845d6cc38d5dd681daf83ae7' THEN RAISE EXCEPTION 'D07_LIVE_SOURCE_MISMATCH'; END IF;
END $preimage$;
UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE operation_code='ACTUALIZACION_DB_LF';
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES('EXEC-DB-TRAIN-PR11-'||left(:'failure_release_code',14)||'-R11','ACTUALIZACION_DB_LF','MIGRATION',:'failure_release_code',
 'cristhianlujan/claude-persona-lf-patch',:'failure_release','IN_PROGRESS',
 '{"producer":"lf-migration-merge-train","pr":"11","train_run_id":"11"}');
\i :failure_release
DO $installed$
BEGIN
 IF position('lf_harness_current_failure_guidance_v1' in (SELECT prosrc FROM pg_proc WHERE oid='public.lf_harness_recovery_plan_v1(text)'::regprocedure))=0
 THEN RAISE EXCEPTION 'D07_RELEASE_NOT_INSTALLED'; END IF;
 RAISE NOTICE 'LF_HARNESS_D07_RELEASE_EXACT_PASS fixture_only=true';
END $installed$;
BEGIN;
SET LOCAL client_min_messages=notice;
DO $failure$
DECLARE id0 text:='EXEC-INC-3'; r jsonb; g jsonb; a0 bigint; n int:=0; old_count bigint; known_code text; old_frequency integer; obs timestamptz;
BEGIN
 r:=public.lf_harness_recovery_plan_v1(id0);
 IF r->>'cursor'<>'authorize' OR r ? 'failure_guidance' THEN RAISE EXCEPTION 'D07_NO_FAILURE:%',r; END IF;n:=n+1;
 SELECT code INTO known_code FROM private.lf_harness_evidence_integrity_patterns_v1 WHERE active ORDER BY code LIMIT 1;
 IF known_code IS NULL THEN RAISE EXCEPTION 'D07_NO_REGISTERED_DETECTOR'; END IF;
 -- The earlier fixture created the canonical EKB record. Exact failure
 -- evidence is recorded through the actual shadow capture trigger.
 UPDATE transversal.error_knowledge SET estado='ACTIVO',source_ref='fixture://registered-pattern' WHERE codigo=known_code;
 SELECT frecuencia INTO old_frequency FROM public.lf_error_knowledge WHERE codigo=known_code;
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
 VALUES(id0,4,'authorize','RETURN_TO_WORKER_FOR_SELF_REPAIR','fixture://failure-one',
 jsonb_build_object('value','https://'||chr(96)||' broken','blocking_codes',jsonb_build_array('FIXTURE_FAILURE')));
 SELECT attempt_id,step_observed_at INTO a0,obs FROM private.lf_operation_step_attempts_v1 WHERE execution_id=id0 AND step_id='authorize' ORDER BY attempt_id DESC LIMIT 1;
 r:=public.lf_harness_recovery_plan_v1(id0);g:=r->'failure_guidance';
 IF g->>'next_action' IS DISTINCT FROM 'READ_REGISTERED_PATTERN_AND_VALIDATE_APPLICABILITY'
 OR g->>'attempt_id' IS DISTINCT FROM a0::text OR g#>>'{registered_patterns,0,code}' IS DISTINCT FROM known_code
 OR g->>'effect_authority'<>'false' OR g->>'repair_authorized'<>'false' OR g->>'learning_route'<>'RESOLVE_EXISTING_LEARNING_AUTHORITY'
 OR r->>'cursor'<>'authorize' THEN RAISE EXCEPTION 'D07_KNOWN:%',r; END IF;n:=n+1;
 SELECT count(*) INTO old_count FROM private.lf_operation_step_attempts_v1;
 IF public.lf_harness_recovery_plan_v1(id0)->'failure_guidance' IS DISTINCT FROM g
 OR (SELECT count(*) FROM private.lf_operation_step_attempts_v1)<>old_count
 OR (SELECT frecuencia FROM public.lf_error_knowledge WHERE codigo=known_code)<>old_frequency THEN RAISE EXCEPTION 'D07_REPLAY_MUTATES'; END IF;n:=n+1;
 UPDATE transversal.error_knowledge SET estado='SUPERSEDED' WHERE codigo=known_code;
 g:=public.lf_harness_recovery_plan_v1(id0)->'failure_guidance';
 IF g->>'next_action' IS DISTINCT FROM 'ANALYZE_ORIGINAL_FAILURE' OR g->'registered_patterns'<>'[]'::jsonb THEN RAISE EXCEPTION 'D07_STALE_KNOWLEDGE:%',g; END IF;n:=n+1;
 -- Remove only the disposable mutable current row; the attempt ledger remains.
 DELETE FROM public.lf_operation_execution_steps WHERE execution_id=id0 AND step_id='authorize';
 g:=public.lf_harness_recovery_plan_v1(id0)->'failure_guidance';
 IF g->>'next_action' IS DISTINCT FROM 'RECOVER_ORIGINAL_FAILURE_EVIDENCE' OR g->>'evidence_ref' IS NOT NULL THEN RAISE EXCEPTION 'D07_HISTORICAL_ROW:%',g; END IF;n:=n+1;
 IF private.lf_harness_current_failure_guidance_v1(id0,'a') IS NOT NULL OR
  private.lf_harness_current_failure_guidance_v1('EXEC-INC-1','authorize') IS NOT NULL THEN RAISE EXCEPTION 'D07_CROSS_CURSOR'; END IF;n:=n+1;
 IF has_function_privilege('service_role','private.lf_harness_current_failure_guidance_v1(text,text)','EXECUTE') THEN RAISE EXCEPTION 'D07_PRIVATE_GRANT'; END IF;n:=n+1;
 RAISE NOTICE 'LF_HARNESS_D07_FAILURE_GUIDANCE_PG17_PASS cases=% fixture_only=true live_writes=0',n;
END $failure$;
ROLLBACK;

-- Replay the exact proposed successor release through disposable Train authority.
-- The existing plan remains the entrypoint; all fixture EKB changes are rolled back.
\if :{?failure_lookup_release}
UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE operation_code='ACTUALIZACION_DB_LF';
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES('EXEC-DB-TRAIN-PR12-'||left(:'failure_lookup_release_code',14)||'-R12','ACTUALIZACION_DB_LF','MIGRATION',:'failure_lookup_release_code',
 'cristhianlujan/claude-persona-lf-patch',:'failure_lookup_release','IN_PROGRESS',
 '{"producer":"lf-migration-merge-train","pr":"12","train_run_id":"12"}');
\i :failure_lookup_release
DO $lookup_release$
BEGIN
 IF position('REPORTED_PATTERN' in (SELECT prosrc FROM pg_proc WHERE oid='private.lf_harness_current_failure_guidance_v1(text,text)'::regprocedure))=0
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_harness_recovery_plan_v1(text)'::regprocedure)<>'d344e5fddcd2934270445fc15b1384fa'
 THEN RAISE EXCEPTION 'D07_EKB_LOOKUP_RELEASE_NOT_INSTALLED'; END IF;
 RAISE NOTICE 'LF_HARNESS_D07_EKB_LOOKUP_RELEASE_EXACT_PASS fixture_only=true';
END $lookup_release$;
BEGIN;
\else
BEGIN;
\ir ../../sandbox/lf_contract_gate_test/adaptive_harness/failure_guidance_candidate.sql
\endif
DO $coverage$
DECLARE id0 text:='EXEC-INC-3'; v record; g jsonb; r jsonb; n int:=0; a0 bigint;
 old_count bigint; started timestamptz:=clock_timestamp();
BEGIN
 IF current_database()<>'lf_step_attempts_shadow_sandbox' THEN RAISE EXCEPTION 'D07_UNSAFE_DATABASE'; END IF;
 INSERT INTO transversal.error_knowledge(codigo,categoria,titulo,patron,estado,source_ref)
 VALUES('D07-FIXTURE-TRANSPORT','FIXTURE','transport','D07_TRANSPORT_PATTERN','ACTIVO','fixture://transport'),
       ('D07-FIXTURE-CI','FIXTURE','ci','D07_CI_PATTERN','ACTIVO','fixture://ci'),
       ('D07-FIXTURE-PREFLIGHT','FIXTURE','preflight','D07_PREFLIGHT_PATTERN','ACTIVO','fixture://preflight'),
       ('D07-FIXTURE-STALE','FIXTURE','stale','D07_STALE_PATTERN','SUPERSEDED','fixture://stale'),
       ('D07-FIXTURE-NO-SOURCE','FIXTURE','unproven','D07_NO_SOURCE_PATTERN','ACTIVO',NULL);
 IF EXISTS(SELECT 1 FROM private.lf_harness_evidence_integrity_patterns_v1 WHERE code LIKE 'D07-FIXTURE-%') THEN RAISE EXCEPTION 'D07_FIXTURE_DETECTOR_PRESENT'; END IF;
 FOR v IN SELECT * FROM (VALUES
  (1,'{"blocking_codes":["D07-FIXTURE-TRANSPORT"]}'::jsonb,'D07-FIXTURE-TRANSPORT','REPORTED_CODE'),
  (2,'{"error_code":"D07-FIXTURE-CI"}'::jsonb,'D07-FIXTURE-CI','REPORTED_CODE'),
  (3,'{"error_pattern":"D07_PREFLIGHT_PATTERN"}'::jsonb,'D07-FIXTURE-PREFLIGHT','REPORTED_PATTERN'),
  (4,'{"blocking_codes":["D07_PREFLIGHT_PATTERN"]}'::jsonb,'D07-FIXTURE-PREFLIGHT','REPORTED_PATTERN'),
  (5,'{"blocking_codes":["D07-FIXTURE-UNKNOWN"]}'::jsonb,NULL,NULL),
  (6,'{"blocking_codes":["D07-FIXTURE-STALE"]}'::jsonb,NULL,NULL),
  (7,'{"blocking_codes":["D07-FIXTURE-NO-SOURCE"]}'::jsonb,NULL,NULL),
  (8,'{"message":"D07-FIXTURE-CI D07_PREFLIGHT_PATTERN"}'::jsonb,NULL,NULL)
 ) cases(seq,payload,expected,basis) ORDER BY seq LOOP
  DELETE FROM public.lf_operation_execution_steps WHERE execution_id=id0 AND step_id='authorize';
  INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,observed_at)
  VALUES(id0,4,'authorize','RETURN_TO_WORKER_FOR_SELF_REPAIR','fixture://d07-coverage/'||v.seq,
    jsonb_build_object('value','failure')||v.payload,clock_timestamp());
  SELECT attempt_id INTO a0 FROM private.lf_operation_step_attempts_v1 WHERE execution_id=id0 AND step_id='authorize' ORDER BY attempt_id DESC LIMIT 1;
  r:=public.lf_harness_recovery_plan_v1(id0);g:=r->'failure_guidance';
  IF g->>'attempt_id' IS DISTINCT FROM a0::text OR r->>'cursor' IS DISTINCT FROM 'authorize'
   OR g->>'repair_authorized' IS DISTINCT FROM 'false' OR g->>'effect_authority' IS DISTINCT FROM 'false'
   OR g->>'judge_required' IS DISTINCT FROM 'true' OR g->>'new_block' IS DISTINCT FROM 'false'
   THEN RAISE EXCEPTION 'D07_COVERAGE_IDENTITY_OR_AUTHORITY:%:%',v.seq,r; END IF;
  IF v.expected IS NULL THEN
   IF g->>'next_action' IS DISTINCT FROM 'ANALYZE_ORIGINAL_FAILURE' OR g->'registered_patterns' IS DISTINCT FROM '[]'::jsonb
   THEN RAISE EXCEPTION 'D07_COVERAGE_FALSE_MATCH:%:%',v.seq,g; END IF;
  ELSE
   IF g->>'next_action' IS DISTINCT FROM 'READ_REGISTERED_PATTERN_AND_VALIDATE_APPLICABILITY'
    OR jsonb_array_length(g->'registered_patterns') IS DISTINCT FROM 1
    OR g#>>'{registered_patterns,0,code}' IS DISTINCT FROM v.expected
    OR g#>>'{registered_patterns,0,match_basis}' IS DISTINCT FROM v.basis
    OR g#>>'{registered_patterns,0,semantic_applicability}' IS DISTINCT FROM 'REQUIRES_CURRENT_JUDGMENT'
    THEN RAISE EXCEPTION 'D07_COVERAGE_MISSING_MATCH:%:%',v.seq,g; END IF;
  END IF;
  SELECT count(*) INTO old_count FROM private.lf_operation_step_attempts_v1;
  IF public.lf_harness_recovery_plan_v1(id0)->'failure_guidance' IS DISTINCT FROM g
   OR (SELECT count(*) FROM private.lf_operation_step_attempts_v1)<>old_count
   OR EXISTS(SELECT 1 FROM public.lf_error_knowledge WHERE codigo LIKE 'D07-FIXTURE-%' AND frecuencia<>1)
   THEN RAISE EXCEPTION 'D07_COVERAGE_REPLAY_MUTATES:%',v.seq; END IF;
  n:=n+1;
 END LOOP;
 RAISE NOTICE 'LF_HARNESS_D07_EKB_COVERAGE_PG17_PASS cases=% elapsed_ms=% fixture_only=true live_writes=0',n,round(extract(epoch FROM clock_timestamp()-started)*1000,3);
END $coverage$;
ROLLBACK;
\endif
