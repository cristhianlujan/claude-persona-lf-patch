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
