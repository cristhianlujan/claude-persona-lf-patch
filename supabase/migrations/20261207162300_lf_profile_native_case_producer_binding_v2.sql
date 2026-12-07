-- Candidate: exact V2 binding derivation and ordered anchor of real persisted native RAW.
-- Does not dispatch a model, attest a chat, open/close executions, or change gates.
BEGIN;
DO $install$
BEGIN
 IF (SELECT count(*) FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_profile_native_case_producer_binding_v2$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID')<>1
 THEN RAISE EXCEPTION 'PROFILE_CASE_PRODUCER_INSTALL_TRAIN_REQUIRED'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.lf_profile_native_cases_import_v1(text,text,uuid,uuid[],text)')) IS DISTINCT FROM 'f5537ad18d608954bdf73437037a7db9'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.lf_profile_evidence_anchor_native_v1(text,text,text)')) IS DISTINCT FROM 'd9a6963419b28bafae672b00db62ca68'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.lf_profile_evidence_bound_v1(uuid,text,text,text,text,text,text)')) IS DISTINCT FROM 'efb47c7318fee48ae6c8501381b623ce'
 THEN RAISE EXCEPTION 'PROFILE_CASE_PRODUCER_CONSUMER_DRIFT'; END IF;
END $install$;

CREATE FUNCTION private.lf_profile_case_execution_binding_v2(
 p_profile text,p_creation text,p_revision text,p_rubric text,p_suite text,p_suite_revision text,
 p_suite_run uuid,p_case text,p_test_run uuid,p_identity jsonb,p_input jsonb,p_raw jsonb)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER
SET search_path TO 'pg_catalog','extensions' AS $fn$
BEGIN
 IF nullif(btrim(p_profile),'') IS NULL OR nullif(btrim(p_creation),'') IS NULL
 OR nullif(btrim(p_suite),'') IS NULL OR nullif(btrim(p_case),'') IS NULL
 OR coalesce(p_revision,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_rubric,'') !~ '^[0-9a-f]{64}$'
 OR coalesce(p_suite_revision,'') !~ '^[0-9a-f]{64}$'
 OR p_suite_run IS NULL OR p_test_run IS NULL OR p_input IS NULL
 OR jsonb_typeof(p_raw) IS DISTINCT FROM 'object' OR p_raw='{}'::jsonb
 OR jsonb_typeof(p_identity) IS DISTINCT FROM 'object'
 OR coalesce(p_identity->>'executor_mode','') NOT IN ('GPT_NATIVE','CLAUDE_NATIVE')
 OR nullif(btrim(p_identity->>'provider'),'') IS NULL
 OR nullif(btrim(p_identity->>'model'),'') IS NULL
 OR nullif(btrim(p_identity->>'context_ref'),'') IS NULL
 THEN RAISE EXCEPTION 'PROFILE_CASE_BINDING_INPUT_INVALID'; END IF;
 RETURN jsonb_build_object('schema_version','LF_PROFILE_CASE_EXECUTION_BINDING_V2',
 'profile_code',p_profile,'creation_execution_id',p_creation,
 'revision_sha256',p_revision,'rubric_sha256',p_rubric,'suite_code',p_suite,
 'suite_revision_sha256',p_suite_revision,'suite_run_id',p_suite_run,'test_code',p_case,
 'test_run_id',p_test_run,'llm_identity',p_identity,
 'input_sha256',encode(extensions.digest(convert_to(p_input::text,'UTF8'),'sha256'),'hex'),
 'raw_sha256',encode(extensions.digest(convert_to(p_raw::text,'UTF8'),'sha256'),'hex'));
END $fn$;

-- Authoritative case input plan. Does not create a run or claim execution.
CREATE FUNCTION private.lf_profile_native_case_plan_v1(p_creation text,p_suite text,p_run uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER
SET search_path TO 'pg_catalog','public','private','extensions' AS $fn$
DECLARE s jsonb; rev text; cases jsonb;
BEGIN
 s:=public.lf_profile_qualification_subject_v1(p_creation);
 IF s->>'status' IS DISTINCT FROM 'SUBJECT_RESOLVED' OR p_run IS NULL
 OR NOT EXISTS(SELECT 1 FROM public.lf_test_requirement_bindings b WHERE b.subject_type='PERFIL'
 AND b.subject_code=s->>'subject_code' AND b.suite_code=p_suite AND b.status='ACTIVE'
 AND b.required AND NOT b.independent_review_required)
 THEN RAISE EXCEPTION 'PROFILE_CASE_PLAN_SOURCE_REQUIRED'; END IF;
 rev:=public.lf_test_suite_revision_sha256_v1(p_suite);
 SELECT jsonb_agg(jsonb_build_object('test_code',c.test_code,'test_order',c.test_order,
 'input_payload',c.input_payload,'input_sha256',encode(extensions.digest(convert_to(c.input_payload::text,'UTF8'),'sha256'),'hex'))
 ORDER BY c.test_order,c.test_code) INTO cases
 FROM public.lf_test_suite_cases c WHERE c.suite_code=p_suite AND c.status='ACTIVE';
 IF cases IS NULL THEN RAISE EXCEPTION 'PROFILE_CASE_PLAN_EMPTY'; END IF;
 RETURN jsonb_build_object('schema_version','LF_PROFILE_NATIVE_CASE_PLAN_V1','status','NATIVE_EXECUTION_REQUIRED',
 'creation_execution_id',p_creation,'profile_code',s->>'subject_code','revision_sha256',s->>'revision_sha256',
 'rubric_sha256',s#>>'{binding,rubric_sha256}','source_head_sha',s#>>'{binding,commit_sha}',
 'suite_code',p_suite,'suite_revision_sha256',rev,'suite_run_id',p_run,'cases',cases,
 'effect_authority',false);
END $fn$;

-- Pre-close readback of a real native case execution, shared by Creator and Updater.
-- The parent need not be closed. This is NOT provider attestation or ledger authority.
CREATE FUNCTION private.lf_profile_native_case_raw_readback_v1(
 p_case_execution text,p_profile text,p_source_revision text,p_input_sha256 text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER
SET search_path TO 'pg_catalog','public','private','extensions' AS $fn$
DECLARE e public.lf_operation_execution%rowtype; src jsonb; out0 jsonb; val jsonb; raw jsonb; digest text;
BEGIN
 IF coalesce(p_source_revision,'') !~ '^[0-9a-f]{40}
-- Caller must first execute real native cases, persist verified source envelopes
-- and obtain exact scoped dispatches through the existing orchestrator.
CREATE FUNCTION private.lf_profile_native_case_batch_anchor_v1(
 p_creation text,p_suite text,p_run uuid,p_pairs jsonb,p_train text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER
SET search_path TO 'pg_catalog','public','private','extensions' AS $fn$
DECLARE plan jsonb; c jsonb; pair jsonb; p public.lf_operation_execution%rowtype;
 env jsonb; raw jsonb; b jsonb; expected jsonb; ident jsonb; ident0 jsonb;
 ids uuid[]:=ARRAY[]::uuid[]; tids uuid[]:=ARRAY[]::uuid[]; tid uuid; r jsonb;
BEGIN
 IF private.lf_profile_support_train_v1(p_train,'EVIDENCE') IS NOT TRUE
 THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_TRAIN_REQUIRED'; END IF;
 LOCK TABLE public.lf_test_requirement_bindings,public.lf_test_suites,public.lf_test_suite_cases IN SHARE MODE;
 plan:=private.lf_profile_native_case_plan_v1(p_creation,p_suite,p_run);
 IF jsonb_typeof(p_pairs) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_SET_INVALID'; END IF;
 IF jsonb_array_length(p_pairs)<>jsonb_array_length(plan->'cases')
 OR (SELECT count(DISTINCT x->>'test_code') FROM jsonb_array_elements(p_pairs) x)<>jsonb_array_length(p_pairs)
 OR (SELECT count(DISTINCT x->>'producer_execution_id') FROM jsonb_array_elements(p_pairs) x)<>jsonb_array_length(p_pairs)
 OR (SELECT count(DISTINCT x->>'ledger_execution_id') FROM jsonb_array_elements(p_pairs) x)<>jsonb_array_length(p_pairs)
 THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_SET_INVALID'; END IF;
 FOR c IN SELECT value FROM jsonb_array_elements(plan->'cases') LOOP
  SELECT value INTO STRICT pair FROM jsonb_array_elements(p_pairs) WHERE value->>'test_code'=c->>'test_code';
  SELECT * INTO STRICT p FROM public.lf_operation_execution WHERE execution_id=pair->>'producer_execution_id' FOR SHARE;
  IF p.status IS DISTINCT FROM 'COMPLETED' OR p.started_at IS NULL OR p.completed_at IS NULL
  OR p.completed_at<p.started_at OR p.operation_code IS DISTINCT FROM 'ORQUESTACION_PIPELINE_LF'
  OR p.target_type IS DISTINCT FROM 'PERFIL' OR p.target_code IS DISTINCT FROM plan->>'profile_code'
  THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_PRODUCER_NOT_COMPLETED'; END IF;
  env:=p.manifest->'profile_evidence'; b:=env#>'{receipt_payload,profile_case_binding}'; raw:=env#>'{receipt_payload,raw_output}';
  ident:=b->'llm_identity';
  IF ident0 IS NULL THEN ident0:=ident; ELSIF ident IS DISTINCT FROM ident0 THEN
   RAISE EXCEPTION 'PROFILE_CASE_BATCH_CONTEXT_MISMATCH'; END IF;
  IF coalesce(b->>'test_run_id','') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
  THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_TEST_RUN_INVALID'; END IF;
  tid:=(b->>'test_run_id')::uuid;
  IF tid=ANY(tids) THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_DUPLICATE_TEST_RUN'; END IF;
  tids:=array_append(tids,tid);
  expected:=private.lf_profile_case_execution_binding_v2(plan->>'profile_code',p_creation,
   plan->>'revision_sha256',plan->>'rubric_sha256',p_suite,plan->>'suite_revision_sha256',
   p_run,c->>'test_code',tid,ident,c->'input_payload',raw);
  IF b IS DISTINCT FROM expected OR env->>'receipt_kind' IS DISTINCT FROM 'PROFILE_CASE_EXECUTION'
  OR env->>'creation_execution_id' IS DISTINCT FROM p_creation
  OR env->>'source_head_sha' IS DISTINCT FROM plan->>'source_head_sha'
  OR env->>'subject_ref' IS DISTINCT FROM (plan->>'profile_code')||'/'||tid::text
  OR env->>'subject_sha256' IS DISTINCT FROM encode(extensions.digest(convert_to(expected::text,'UTF8'),'sha256'),'hex')
  THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_BINDING_MISMATCH'; END IF;
  -- Never mint verification flags. Existing transport validates scoped authority,
  -- provider resolver and exact digest before writing the existing ledger.
  r:=private.lf_profile_evidence_anchor_native_v1(p.execution_id,pair->>'ledger_execution_id',p_train);
  IF coalesce(r->>'decision','') NOT IN ('ANCHORED','IDEMPOTENT_REPLAY')
  OR r->>'verification_state' IS DISTINCT FROM 'VERIFIED'
  OR nullif(r->>'receipt_id','') IS NULL THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_ANCHOR_FAILED'; END IF;
  ids:=array_append(ids,(r->>'receipt_id')::uuid);
 END LOOP;
 RETURN jsonb_build_object('status','PROFILE_CASE_RECEIPTS_ANCHORED','suite_run_id',p_run,
 'receipt_ids',to_jsonb(ids),'case_count',cardinality(ids),'effect_authority',false,
 'next_gate','COMPLETE_LEDGER_EXECUTIONS_THEN_EXISTING_QUALIFICATION_TRAIN_IMPORT');
END $fn$;

REVOKE ALL ON FUNCTION private.lf_profile_case_execution_binding_v2(text,text,text,text,text,text,uuid,text,uuid,jsonb,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_profile_native_case_plan_v1(text,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_profile_native_case_batch_anchor_v1(text,text,uuid,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;

-- Pure binding self-check, no synthetic ledger records and no model claims.
DO $check$
DECLARE i jsonb:='{"executor_mode":"GPT_NATIVE","provider":"TEST_FIXTURE","model":"TEST_FIXTURE","context_ref":"TEST_FIXTURE"}';
 a jsonb:='{"x":1}'; raw jsonb:='{"answer":true}'; b jsonb;
 u uuid:='00000000-0000-0000-0000-000000000001'; t uuid:='00000000-0000-0000-0000-000000000002';
BEGIN
 b:=private.lf_profile_case_execution_binding_v2('FIXTURE','FIXTURE',repeat('a',64),repeat('b',64),'FIXTURE',repeat('c',64),u,'FIXTURE',t,i,a,raw);
 IF b IS DISTINCT FROM jsonb_build_object('schema_version','LF_PROFILE_CASE_EXECUTION_BINDING_V2','profile_code','FIXTURE','creation_execution_id','FIXTURE',
 'revision_sha256',repeat('a',64),'rubric_sha256',repeat('b',64),'suite_code','FIXTURE','suite_revision_sha256',repeat('c',64),
 'suite_run_id',u,'test_code','FIXTURE','test_run_id',t,'llm_identity',i,
 'input_sha256',encode(extensions.digest(convert_to(a::text,'UTF8'),'sha256'),'hex'),
 'raw_sha256',encode(extensions.digest(convert_to(raw::text,'UTF8'),'sha256'),'hex'))
 THEN RAISE EXCEPTION 'PROFILE_CASE_BINDING_SELFTEST_MISMATCH'; END IF;
 BEGIN
  PERFORM private.lf_profile_case_execution_binding_v2('FIXTURE','FIXTURE',repeat('a',64),repeat('b',64),'FIXTURE',repeat('c',64),u,'FIXTURE',t,i,a,'{}'::jsonb);
  RAISE EXCEPTION 'PROFILE_CASE_BINDING_EMPTY_RAW_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'PROFILE_CASE_BINDING_INPUT_INVALID' THEN RAISE; END IF;
 END;
END $check$;
COMMIT;

 OR coalesce(p_input_sha256,'') !~ '^sha256:[0-9a-f]{64}
-- Caller must first execute real native cases, persist verified source envelopes
-- and obtain exact scoped dispatches through the existing orchestrator.
CREATE FUNCTION private.lf_profile_native_case_batch_anchor_v1(
 p_creation text,p_suite text,p_run uuid,p_pairs jsonb,p_train text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER
SET search_path TO 'pg_catalog','public','private','extensions' AS $fn$
DECLARE plan jsonb; c jsonb; pair jsonb; p public.lf_operation_execution%rowtype;
 env jsonb; raw jsonb; b jsonb; expected jsonb; ident jsonb; ident0 jsonb;
 ids uuid[]:=ARRAY[]::uuid[]; tids uuid[]:=ARRAY[]::uuid[]; tid uuid; r jsonb;
BEGIN
 IF private.lf_profile_support_train_v1(p_train,'EVIDENCE') IS NOT TRUE
 THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_TRAIN_REQUIRED'; END IF;
 LOCK TABLE public.lf_test_requirement_bindings,public.lf_test_suites,public.lf_test_suite_cases IN SHARE MODE;
 plan:=private.lf_profile_native_case_plan_v1(p_creation,p_suite,p_run);
 IF jsonb_typeof(p_pairs) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_SET_INVALID'; END IF;
 IF jsonb_array_length(p_pairs)<>jsonb_array_length(plan->'cases')
 OR (SELECT count(DISTINCT x->>'test_code') FROM jsonb_array_elements(p_pairs) x)<>jsonb_array_length(p_pairs)
 OR (SELECT count(DISTINCT x->>'producer_execution_id') FROM jsonb_array_elements(p_pairs) x)<>jsonb_array_length(p_pairs)
 OR (SELECT count(DISTINCT x->>'ledger_execution_id') FROM jsonb_array_elements(p_pairs) x)<>jsonb_array_length(p_pairs)
 THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_SET_INVALID'; END IF;
 FOR c IN SELECT value FROM jsonb_array_elements(plan->'cases') LOOP
  SELECT value INTO STRICT pair FROM jsonb_array_elements(p_pairs) WHERE value->>'test_code'=c->>'test_code';
  SELECT * INTO STRICT p FROM public.lf_operation_execution WHERE execution_id=pair->>'producer_execution_id' FOR SHARE;
  IF p.status IS DISTINCT FROM 'COMPLETED' OR p.started_at IS NULL OR p.completed_at IS NULL
  OR p.completed_at<p.started_at OR p.operation_code IS DISTINCT FROM 'ORQUESTACION_PIPELINE_LF'
  OR p.target_type IS DISTINCT FROM 'PERFIL' OR p.target_code IS DISTINCT FROM plan->>'profile_code'
  THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_PRODUCER_NOT_COMPLETED'; END IF;
  env:=p.manifest->'profile_evidence'; b:=env#>'{receipt_payload,profile_case_binding}'; raw:=env#>'{receipt_payload,raw_output}';
  ident:=b->'llm_identity';
  IF ident0 IS NULL THEN ident0:=ident; ELSIF ident IS DISTINCT FROM ident0 THEN
   RAISE EXCEPTION 'PROFILE_CASE_BATCH_CONTEXT_MISMATCH'; END IF;
  IF coalesce(b->>'test_run_id','') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
  THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_TEST_RUN_INVALID'; END IF;
  tid:=(b->>'test_run_id')::uuid;
  IF tid=ANY(tids) THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_DUPLICATE_TEST_RUN'; END IF;
  tids:=array_append(tids,tid);
  expected:=private.lf_profile_case_execution_binding_v2(plan->>'profile_code',p_creation,
   plan->>'revision_sha256',plan->>'rubric_sha256',p_suite,plan->>'suite_revision_sha256',
   p_run,c->>'test_code',tid,ident,c->'input_payload',raw);
  IF b IS DISTINCT FROM expected OR env->>'receipt_kind' IS DISTINCT FROM 'PROFILE_CASE_EXECUTION'
  OR env->>'creation_execution_id' IS DISTINCT FROM p_creation
  OR env->>'source_head_sha' IS DISTINCT FROM plan->>'source_head_sha'
  OR env->>'subject_ref' IS DISTINCT FROM (plan->>'profile_code')||'/'||tid::text
  OR env->>'subject_sha256' IS DISTINCT FROM encode(extensions.digest(convert_to(expected::text,'UTF8'),'sha256'),'hex')
  THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_BINDING_MISMATCH'; END IF;
  -- Never mint verification flags. Existing transport validates scoped authority,
  -- provider resolver and exact digest before writing the existing ledger.
  r:=private.lf_profile_evidence_anchor_native_v1(p.execution_id,pair->>'ledger_execution_id',p_train);
  IF r->>'decision' NOT IN ('ANCHORED','IDEMPOTENT_REPLAY')
  OR r->>'verification_state' IS DISTINCT FROM 'VERIFIED'
  OR nullif(r->>'receipt_id','') IS NULL THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_ANCHOR_FAILED'; END IF;
  ids:=array_append(ids,(r->>'receipt_id')::uuid);
 END LOOP;
 RETURN jsonb_build_object('status','PROFILE_CASE_RECEIPTS_ANCHORED','suite_run_id',p_run,
 'receipt_ids',to_jsonb(ids),'case_count',cardinality(ids),'effect_authority',false,
 'next_gate','COMPLETE_LEDGER_EXECUTIONS_THEN_EXISTING_QUALIFICATION_TRAIN_IMPORT');
END $fn$;

REVOKE ALL ON FUNCTION private.lf_profile_case_execution_binding_v2(text,text,text,text,text,text,uuid,text,uuid,jsonb,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_profile_native_case_plan_v1(text,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_profile_native_case_batch_anchor_v1(text,text,uuid,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;

-- Pure binding self-check, no synthetic ledger records and no model claims.
DO $check$
DECLARE i jsonb:='{"executor_mode":"GPT_NATIVE","provider":"TEST_FIXTURE","model":"TEST_FIXTURE","context_ref":"TEST_FIXTURE"}';
 a jsonb:='{"x":1}'; raw jsonb:='{"answer":true}'; b jsonb;
 u uuid:='00000000-0000-0000-0000-000000000001'; t uuid:='00000000-0000-0000-0000-000000000002';
BEGIN
 b:=private.lf_profile_case_execution_binding_v2('FIXTURE','FIXTURE',repeat('a',64),repeat('b',64),'FIXTURE',repeat('c',64),u,'FIXTURE',t,i,a,raw);
 IF b IS DISTINCT FROM jsonb_build_object('schema_version','LF_PROFILE_CASE_EXECUTION_BINDING_V2','profile_code','FIXTURE','creation_execution_id','FIXTURE',
 'revision_sha256',repeat('a',64),'rubric_sha256',repeat('b',64),'suite_code','FIXTURE','suite_revision_sha256',repeat('c',64),
 'suite_run_id',u,'test_code','FIXTURE','test_run_id',t,'llm_identity',i,
 'input_sha256',encode(extensions.digest(convert_to(a::text,'UTF8'),'sha256'),'hex'),
 'raw_sha256',encode(extensions.digest(convert_to(raw::text,'UTF8'),'sha256'),'hex'))
 THEN RAISE EXCEPTION 'PROFILE_CASE_BINDING_SELFTEST_MISMATCH'; END IF;
 BEGIN
  PERFORM private.lf_profile_case_execution_binding_v2('FIXTURE','FIXTURE',repeat('a',64),repeat('b',64),'FIXTURE',repeat('c',64),u,'FIXTURE',t,i,a,'{}'::jsonb);
  RAISE EXCEPTION 'PROFILE_CASE_BINDING_EMPTY_RAW_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'PROFILE_CASE_BINDING_INPUT_INVALID' THEN RAISE; END IF;
 END;
END $check$;
COMMIT;

 OR nullif(btrim(p_profile),'') IS NULL
 THEN RAISE EXCEPTION 'PROFILE_CASE_RAW_EXPECTED_BINDING_INVALID'; END IF;
 SELECT * INTO STRICT e FROM public.lf_operation_execution WHERE execution_id=p_case_execution;
 IF e.operation_code IS DISTINCT FROM 'EJECUCION_PERFIL_LF' OR e.target_type IS DISTINCT FROM 'PERFIL'
 OR e.target_code IS DISTINCT FROM p_profile OR e.status IS DISTINCT FROM 'COMPLETED'
 OR e.started_at IS NULL OR e.completed_at IS NULL OR e.completed_at<e.started_at
 OR coalesce(e.manifest->>'executor_mode','') NOT IN ('GPT_NATIVE','CLAUDE_NATIVE')
 OR nullif(btrim(e.manifest->>'executor_provider'),'') IS NULL
 OR e.manifest->>'input_sha256' IS DISTINCT FROM p_input_sha256
 THEN RAISE EXCEPTION 'PROFILE_CASE_RAW_EXECUTION_MISMATCH'; END IF;
 SELECT evidence_payload INTO STRICT src FROM public.lf_operation_execution_steps
 WHERE execution_id=p_case_execution AND step_id='profile_source_read' AND status='STEP_PASS_WITH_EVIDENCE';
 SELECT evidence_payload INTO STRICT out0 FROM public.lf_operation_execution_steps
 WHERE execution_id=p_case_execution AND step_id='execute_profile' AND status='STEP_PASS_WITH_EVIDENCE';
 SELECT evidence_payload INTO STRICT val FROM public.lf_operation_execution_steps
 WHERE execution_id=p_case_execution AND step_id='output_validate' AND status='STEP_PASS_WITH_EVIDENCE';
 IF src->>'source_revision' IS DISTINCT FROM p_source_revision
 OR coalesce(src->>'profile_source_digest','') !~ '^sha256:[0-9a-f]{64}
-- Caller must first execute real native cases, persist verified source envelopes
-- and obtain exact scoped dispatches through the existing orchestrator.
CREATE FUNCTION private.lf_profile_native_case_batch_anchor_v1(
 p_creation text,p_suite text,p_run uuid,p_pairs jsonb,p_train text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER
SET search_path TO 'pg_catalog','public','private','extensions' AS $fn$
DECLARE plan jsonb; c jsonb; pair jsonb; p public.lf_operation_execution%rowtype;
 env jsonb; raw jsonb; b jsonb; expected jsonb; ident jsonb; ident0 jsonb;
 ids uuid[]:=ARRAY[]::uuid[]; tids uuid[]:=ARRAY[]::uuid[]; tid uuid; r jsonb;
BEGIN
 IF private.lf_profile_support_train_v1(p_train,'EVIDENCE') IS NOT TRUE
 THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_TRAIN_REQUIRED'; END IF;
 LOCK TABLE public.lf_test_requirement_bindings,public.lf_test_suites,public.lf_test_suite_cases IN SHARE MODE;
 plan:=private.lf_profile_native_case_plan_v1(p_creation,p_suite,p_run);
 IF jsonb_typeof(p_pairs) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_SET_INVALID'; END IF;
 IF jsonb_array_length(p_pairs)<>jsonb_array_length(plan->'cases')
 OR (SELECT count(DISTINCT x->>'test_code') FROM jsonb_array_elements(p_pairs) x)<>jsonb_array_length(p_pairs)
 OR (SELECT count(DISTINCT x->>'producer_execution_id') FROM jsonb_array_elements(p_pairs) x)<>jsonb_array_length(p_pairs)
 OR (SELECT count(DISTINCT x->>'ledger_execution_id') FROM jsonb_array_elements(p_pairs) x)<>jsonb_array_length(p_pairs)
 THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_SET_INVALID'; END IF;
 FOR c IN SELECT value FROM jsonb_array_elements(plan->'cases') LOOP
  SELECT value INTO STRICT pair FROM jsonb_array_elements(p_pairs) WHERE value->>'test_code'=c->>'test_code';
  SELECT * INTO STRICT p FROM public.lf_operation_execution WHERE execution_id=pair->>'producer_execution_id' FOR SHARE;
  IF p.status IS DISTINCT FROM 'COMPLETED' OR p.started_at IS NULL OR p.completed_at IS NULL
  OR p.completed_at<p.started_at OR p.operation_code IS DISTINCT FROM 'ORQUESTACION_PIPELINE_LF'
  OR p.target_type IS DISTINCT FROM 'PERFIL' OR p.target_code IS DISTINCT FROM plan->>'profile_code'
  THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_PRODUCER_NOT_COMPLETED'; END IF;
  env:=p.manifest->'profile_evidence'; b:=env#>'{receipt_payload,profile_case_binding}'; raw:=env#>'{receipt_payload,raw_output}';
  ident:=b->'llm_identity';
  IF ident0 IS NULL THEN ident0:=ident; ELSIF ident IS DISTINCT FROM ident0 THEN
   RAISE EXCEPTION 'PROFILE_CASE_BATCH_CONTEXT_MISMATCH'; END IF;
  IF coalesce(b->>'test_run_id','') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
  THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_TEST_RUN_INVALID'; END IF;
  tid:=(b->>'test_run_id')::uuid;
  IF tid=ANY(tids) THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_DUPLICATE_TEST_RUN'; END IF;
  tids:=array_append(tids,tid);
  expected:=private.lf_profile_case_execution_binding_v2(plan->>'profile_code',p_creation,
   plan->>'revision_sha256',plan->>'rubric_sha256',p_suite,plan->>'suite_revision_sha256',
   p_run,c->>'test_code',tid,ident,c->'input_payload',raw);
  IF b IS DISTINCT FROM expected OR env->>'receipt_kind' IS DISTINCT FROM 'PROFILE_CASE_EXECUTION'
  OR env->>'creation_execution_id' IS DISTINCT FROM p_creation
  OR env->>'source_head_sha' IS DISTINCT FROM plan->>'source_head_sha'
  OR env->>'subject_ref' IS DISTINCT FROM (plan->>'profile_code')||'/'||tid::text
  OR env->>'subject_sha256' IS DISTINCT FROM encode(extensions.digest(convert_to(expected::text,'UTF8'),'sha256'),'hex')
  THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_BINDING_MISMATCH'; END IF;
  -- Never mint verification flags. Existing transport validates scoped authority,
  -- provider resolver and exact digest before writing the existing ledger.
  r:=private.lf_profile_evidence_anchor_native_v1(p.execution_id,pair->>'ledger_execution_id',p_train);
  IF r->>'decision' NOT IN ('ANCHORED','IDEMPOTENT_REPLAY')
  OR r->>'verification_state' IS DISTINCT FROM 'VERIFIED'
  OR nullif(r->>'receipt_id','') IS NULL THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_ANCHOR_FAILED'; END IF;
  ids:=array_append(ids,(r->>'receipt_id')::uuid);
 END LOOP;
 RETURN jsonb_build_object('status','PROFILE_CASE_RECEIPTS_ANCHORED','suite_run_id',p_run,
 'receipt_ids',to_jsonb(ids),'case_count',cardinality(ids),'effect_authority',false,
 'next_gate','COMPLETE_LEDGER_EXECUTIONS_THEN_EXISTING_QUALIFICATION_TRAIN_IMPORT');
END $fn$;

REVOKE ALL ON FUNCTION private.lf_profile_case_execution_binding_v2(text,text,text,text,text,text,uuid,text,uuid,jsonb,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_profile_native_case_plan_v1(text,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_profile_native_case_batch_anchor_v1(text,text,uuid,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;

-- Pure binding self-check, no synthetic ledger records and no model claims.
DO $check$
DECLARE i jsonb:='{"executor_mode":"GPT_NATIVE","provider":"TEST_FIXTURE","model":"TEST_FIXTURE","context_ref":"TEST_FIXTURE"}';
 a jsonb:='{"x":1}'; raw jsonb:='{"answer":true}'; b jsonb;
 u uuid:='00000000-0000-0000-0000-000000000001'; t uuid:='00000000-0000-0000-0000-000000000002';
BEGIN
 b:=private.lf_profile_case_execution_binding_v2('FIXTURE','FIXTURE',repeat('a',64),repeat('b',64),'FIXTURE',repeat('c',64),u,'FIXTURE',t,i,a,raw);
 IF b IS DISTINCT FROM jsonb_build_object('schema_version','LF_PROFILE_CASE_EXECUTION_BINDING_V2','profile_code','FIXTURE','creation_execution_id','FIXTURE',
 'revision_sha256',repeat('a',64),'rubric_sha256',repeat('b',64),'suite_code','FIXTURE','suite_revision_sha256',repeat('c',64),
 'suite_run_id',u,'test_code','FIXTURE','test_run_id',t,'llm_identity',i,
 'input_sha256',encode(extensions.digest(convert_to(a::text,'UTF8'),'sha256'),'hex'),
 'raw_sha256',encode(extensions.digest(convert_to(raw::text,'UTF8'),'sha256'),'hex'))
 THEN RAISE EXCEPTION 'PROFILE_CASE_BINDING_SELFTEST_MISMATCH'; END IF;
 BEGIN
  PERFORM private.lf_profile_case_execution_binding_v2('FIXTURE','FIXTURE',repeat('a',64),repeat('b',64),'FIXTURE',repeat('c',64),u,'FIXTURE',t,i,a,'{}'::jsonb);
  RAISE EXCEPTION 'PROFILE_CASE_BINDING_EMPTY_RAW_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'PROFILE_CASE_BINDING_INPUT_INVALID' THEN RAISE; END IF;
 END;
END $check$;
COMMIT;

 OR src#>'{trust_validation,valid}' IS DISTINCT FROM 'true'::jsonb
 OR out0#>'{trust_validation,valid}' IS DISTINCT FROM 'true'::jsonb
 OR val#>'{trust_validation,valid}' IS DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'PROFILE_CASE_RAW_SOURCE_OR_TRUST_MISMATCH'; END IF;
 raw:=out0->'profile_output';
 IF jsonb_typeof(raw) IS DISTINCT FROM 'object' OR raw='{}'::jsonb
 THEN RAISE EXCEPTION 'PROFILE_CASE_RAW_EMPTY'; END IF;
 digest:=encode(extensions.digest(convert_to(raw::text,'UTF8'),'sha256'),'hex');
 IF out0->>'raw_output_sha256' IS DISTINCT FROM digest OR val->>'raw_output_sha256' IS DISTINCT FROM digest
 OR val#>'{deterministic_validation,valid}' IS DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'PROFILE_CASE_RAW_VALIDATION_MISMATCH'; END IF;
 RETURN jsonb_build_object('schema_version','LF_PROFILE_NATIVE_CASE_RAW_READBACK_V1',
 'status','SOURCE_BOUND_RAW_READBACK','execution_id',e.execution_id,'profile_code',p_profile,
 'source_revision',p_source_revision,'source_digest',src->>'profile_source_digest',
 'input_sha256',p_input_sha256,'raw_output',raw,'raw_sha256',digest,
 'executor_mode',e.manifest->>'executor_mode','provider',e.manifest->>'executor_provider',
 'started_at',e.started_at,'completed_at',e.completed_at,
 'validator',val->'deterministic_validation',
 'provider_attested',false,'independent_isolation_verified',false,
 'ledger_receipt_authorized',false,'effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION private.lf_profile_native_case_raw_readback_v1(text,text,text,text) FROM PUBLIC,anon,authenticated,service_role;

-- Existing producer and ledger execution IDs only; no caller-supplied RAW or PASS.
-- Caller must first execute real native cases, persist verified source envelopes
-- and obtain exact scoped dispatches through the existing orchestrator.
CREATE FUNCTION private.lf_profile_native_case_batch_anchor_v1(
 p_creation text,p_suite text,p_run uuid,p_pairs jsonb,p_train text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER
SET search_path TO 'pg_catalog','public','private','extensions' AS $fn$
DECLARE plan jsonb; c jsonb; pair jsonb; p public.lf_operation_execution%rowtype;
 env jsonb; raw jsonb; b jsonb; expected jsonb; ident jsonb; ident0 jsonb;
 ids uuid[]:=ARRAY[]::uuid[]; tids uuid[]:=ARRAY[]::uuid[]; tid uuid; r jsonb;
BEGIN
 IF private.lf_profile_support_train_v1(p_train,'EVIDENCE') IS NOT TRUE
 THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_TRAIN_REQUIRED'; END IF;
 LOCK TABLE public.lf_test_requirement_bindings,public.lf_test_suites,public.lf_test_suite_cases IN SHARE MODE;
 plan:=private.lf_profile_native_case_plan_v1(p_creation,p_suite,p_run);
 IF jsonb_typeof(p_pairs) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_SET_INVALID'; END IF;
 IF jsonb_array_length(p_pairs)<>jsonb_array_length(plan->'cases')
 OR (SELECT count(DISTINCT x->>'test_code') FROM jsonb_array_elements(p_pairs) x)<>jsonb_array_length(p_pairs)
 OR (SELECT count(DISTINCT x->>'producer_execution_id') FROM jsonb_array_elements(p_pairs) x)<>jsonb_array_length(p_pairs)
 OR (SELECT count(DISTINCT x->>'ledger_execution_id') FROM jsonb_array_elements(p_pairs) x)<>jsonb_array_length(p_pairs)
 THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_SET_INVALID'; END IF;
 FOR c IN SELECT value FROM jsonb_array_elements(plan->'cases') LOOP
  SELECT value INTO STRICT pair FROM jsonb_array_elements(p_pairs) WHERE value->>'test_code'=c->>'test_code';
  SELECT * INTO STRICT p FROM public.lf_operation_execution WHERE execution_id=pair->>'producer_execution_id' FOR SHARE;
  IF p.status IS DISTINCT FROM 'COMPLETED' OR p.started_at IS NULL OR p.completed_at IS NULL
  OR p.completed_at<p.started_at OR p.operation_code IS DISTINCT FROM 'ORQUESTACION_PIPELINE_LF'
  OR p.target_type IS DISTINCT FROM 'PERFIL' OR p.target_code IS DISTINCT FROM plan->>'profile_code'
  THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_PRODUCER_NOT_COMPLETED'; END IF;
  env:=p.manifest->'profile_evidence'; b:=env#>'{receipt_payload,profile_case_binding}'; raw:=env#>'{receipt_payload,raw_output}';
  ident:=b->'llm_identity';
  IF ident0 IS NULL THEN ident0:=ident; ELSIF ident IS DISTINCT FROM ident0 THEN
   RAISE EXCEPTION 'PROFILE_CASE_BATCH_CONTEXT_MISMATCH'; END IF;
  IF coalesce(b->>'test_run_id','') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
  THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_TEST_RUN_INVALID'; END IF;
  tid:=(b->>'test_run_id')::uuid;
  IF tid=ANY(tids) THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_DUPLICATE_TEST_RUN'; END IF;
  tids:=array_append(tids,tid);
  expected:=private.lf_profile_case_execution_binding_v2(plan->>'profile_code',p_creation,
   plan->>'revision_sha256',plan->>'rubric_sha256',p_suite,plan->>'suite_revision_sha256',
   p_run,c->>'test_code',tid,ident,c->'input_payload',raw);
  IF b IS DISTINCT FROM expected OR env->>'receipt_kind' IS DISTINCT FROM 'PROFILE_CASE_EXECUTION'
  OR env->>'creation_execution_id' IS DISTINCT FROM p_creation
  OR env->>'source_head_sha' IS DISTINCT FROM plan->>'source_head_sha'
  OR env->>'subject_ref' IS DISTINCT FROM (plan->>'profile_code')||'/'||tid::text
  OR env->>'subject_sha256' IS DISTINCT FROM encode(extensions.digest(convert_to(expected::text,'UTF8'),'sha256'),'hex')
  THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_BINDING_MISMATCH'; END IF;
  -- Never mint verification flags. Existing transport validates scoped authority,
  -- provider resolver and exact digest before writing the existing ledger.
  r:=private.lf_profile_evidence_anchor_native_v1(p.execution_id,pair->>'ledger_execution_id',p_train);
  IF r->>'decision' NOT IN ('ANCHORED','IDEMPOTENT_REPLAY')
  OR r->>'verification_state' IS DISTINCT FROM 'VERIFIED'
  OR nullif(r->>'receipt_id','') IS NULL THEN RAISE EXCEPTION 'PROFILE_CASE_BATCH_ANCHOR_FAILED'; END IF;
  ids:=array_append(ids,(r->>'receipt_id')::uuid);
 END LOOP;
 RETURN jsonb_build_object('status','PROFILE_CASE_RECEIPTS_ANCHORED','suite_run_id',p_run,
 'receipt_ids',to_jsonb(ids),'case_count',cardinality(ids),'effect_authority',false,
 'next_gate','COMPLETE_LEDGER_EXECUTIONS_THEN_EXISTING_QUALIFICATION_TRAIN_IMPORT');
END $fn$;

REVOKE ALL ON FUNCTION private.lf_profile_case_execution_binding_v2(text,text,text,text,text,text,uuid,text,uuid,jsonb,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_profile_native_case_plan_v1(text,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_profile_native_case_batch_anchor_v1(text,text,uuid,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;

-- Pure binding self-check, no synthetic ledger records and no model claims.
DO $check$
DECLARE i jsonb:='{"executor_mode":"GPT_NATIVE","provider":"TEST_FIXTURE","model":"TEST_FIXTURE","context_ref":"TEST_FIXTURE"}';
 a jsonb:='{"x":1}'; raw jsonb:='{"answer":true}'; b jsonb;
 u uuid:='00000000-0000-0000-0000-000000000001'; t uuid:='00000000-0000-0000-0000-000000000002';
BEGIN
 b:=private.lf_profile_case_execution_binding_v2('FIXTURE','FIXTURE',repeat('a',64),repeat('b',64),'FIXTURE',repeat('c',64),u,'FIXTURE',t,i,a,raw);
 IF b IS DISTINCT FROM jsonb_build_object('schema_version','LF_PROFILE_CASE_EXECUTION_BINDING_V2','profile_code','FIXTURE','creation_execution_id','FIXTURE',
 'revision_sha256',repeat('a',64),'rubric_sha256',repeat('b',64),'suite_code','FIXTURE','suite_revision_sha256',repeat('c',64),
 'suite_run_id',u,'test_code','FIXTURE','test_run_id',t,'llm_identity',i,
 'input_sha256',encode(extensions.digest(convert_to(a::text,'UTF8'),'sha256'),'hex'),
 'raw_sha256',encode(extensions.digest(convert_to(raw::text,'UTF8'),'sha256'),'hex'))
 THEN RAISE EXCEPTION 'PROFILE_CASE_BINDING_SELFTEST_MISMATCH'; END IF;
 BEGIN
  PERFORM private.lf_profile_case_execution_binding_v2('FIXTURE','FIXTURE',repeat('a',64),repeat('b',64),'FIXTURE',repeat('c',64),u,'FIXTURE',t,i,a,'{}'::jsonb);
  RAISE EXCEPTION 'PROFILE_CASE_BINDING_EMPTY_RAW_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'PROFILE_CASE_BINDING_INPUT_INVALID' THEN RAISE; END IF;
 END;
END $check$;
COMMIT;
