\set ON_ERROR_STOP on
SELECT current_database()='lf_creator_revision_pin_sandbox' AND current_setting('server_version_num')::integer BETWEEN 170000 AND 179999 AND to_regclass('public.lf_operation_execution') IS NULL AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
BEGIN;
CREATE ROLE service_role NOLOGIN;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE SCHEMA lf_ops;
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE TABLE lf_ops.estados_transiciones(entity_type text,action_code text,to_state_code text,status text);
CREATE TABLE lf_ops.estados_catalogo(entity_type text,state_code text,status text);
INSERT INTO lf_ops.estados_transiciones VALUES ('QUALIFICATION_LIFECYCLE','PASS_QUALIFICATION','QUALIFIED','VIGENTE');
INSERT INTO lf_ops.estados_catalogo VALUES ('QUALIFICATION_LIFECYCLE','QUALIFIED','VIGENTE');
CREATE TABLE public.lf_operation_contracts(operation_code text,contract_code text,contract_path text,contract_sha text,required_before_write jsonb,allowed jsonb,blocked jsonb,required_after_write jsonb,status text,created_at timestamp with time zone,updated_at timestamp with time zone,created_by_execution_id text,updated_by_execution_id text);
CREATE TABLE public.lf_operation_execution(execution_id text,operation_code text,target_type text,target_code text,target_repo text,target_path text,status text,started_at timestamp with time zone,completed_at timestamp with time zone,manifest jsonb,created_at timestamp with time zone,updated_at timestamp with time zone,created_by_execution_id text,updated_by_execution_id text,idempotency_key text,request_sha256 text,lease_owner text,lease_expires_at timestamp with time zone,lease_fence bigint,checkpoint_seq bigint,checkpoint_payload jsonb,PRIMARY KEY(execution_id));
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_order integer,step_id text,status text,evidence_ref text,evidence_payload jsonb,observed_at timestamp with time zone,notes text,created_by_execution_id text,created_at timestamp with time zone,updated_by_execution_id text,updated_at timestamp with time zone,PRIMARY KEY(execution_id,step_order));
CREATE TABLE public.lf_operation_judges(operation_code text,judge_code text,judge_path text,judge_sha text,pass_if jsonb,fail_if jsonb,result_values jsonb,status text,created_at timestamp with time zone,updated_at timestamp with time zone,created_by_execution_id text,updated_by_execution_id text);
CREATE TABLE public.lf_operation_registry(operation_code text,version text,status text,source_model text,source_repo text,source_paths jsonb,notes text,created_at timestamp with time zone,updated_at timestamp with time zone,operation_family text,operation_domain text,operation_type text,applies_to_asset_type text,created_by_execution_id text,updated_by_execution_id text,lifecycle_state_code text);
CREATE TABLE public.lf_operation_step_contracts(operation_code text,step_id text,step_order integer,execution_order integer,contract_code text,purpose text,input_required jsonb,resolver_ref text,output_payload jsonb,pass_condition jsonb,block_condition jsonb,blocking_code text,mini_judge_code text,required_evidence_keys jsonb,next_if_pass text,next_if_blocked text,status text,notes text,created_at timestamp with time zone,updated_at timestamp with time zone,execution_sql text,fail_condition jsonb,created_by_execution_id text,updated_by_execution_id text);
CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text,step_order integer,step_id text,judge_code text,clean_result_value text,blocked_result_value text,return_result_value text,required_evidence_keys jsonb,status text,created_at timestamp with time zone,updated_at timestamp with time zone,created_by_execution_id text,updated_by_execution_id text);
CREATE TABLE public.lf_operation_steps(operation_code text,step_order integer,step_id text,required boolean,evidence_required text,source_path text,source_sha text,active boolean,created_at timestamp with time zone,updated_at timestamp with time zone,execution_order integer,created_by_execution_id text,updated_by_execution_id text);
CREATE TABLE public.lf_router_action_registry(asset_type text,action_code text,operation_code text,operation_resolution text,requires_existing_target boolean,requires_missing_target boolean,write_allowed boolean,status text,notes text,created_by_execution_id text,updated_by_execution_id text,created_at timestamp with time zone,updated_at timestamp with time zone);
CREATE TABLE public.lf_test_requirement_bindings(binding_code text primary key,suite_code text,status text,required boolean,effective_from timestamptz,subject_type text,subject_code text,activation_condition jsonb,characteristic_code text,currentness_mode text,min_pass_rate numeric,false_pass_tolerance numeric,independent_review_required boolean);
CREATE TABLE public.lf_qualification_receipts(subject_type text,subject_code text,revision_sha256 text,lifecycle_state_code text,invalidated_at timestamptz,qualified_at timestamptz,created_at timestamptz,suite_set_fingerprint text,classification_fingerprint text,suite_run_ids text[]);
CREATE TABLE public.lf_test_suite_runs(suite_run_id text,suite_code text,status text,metadata jsonb);
CREATE TABLE public.lf_test_suites(suite_code text);
CREATE TABLE public.lf_test_suite_cases(suite_code text,test_code text,test_order int);
CREATE TABLE public.lf_strategy_snapshots(id bigint,snapshot_code text);
-- Engine hash fixture only: qualification, lifecycle, requirement, suite revision and operation revision functions below are exact live definitions.
CREATE FUNCTION public.lf_strategy_matrix_engine_sha256_v1() RETURNS text LANGUAGE sql AS $$ SELECT repeat('a',64) $$;
CREATE OR REPLACE FUNCTION public.lf_lifecycle_action_target_state_v1(p_entity_type text, p_action_code text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v_count int; v_state text; BEGIN SELECT count(DISTINCT t.to_state_code),min(t.to_state_code) INTO v_count,v_state FROM lf_ops.estados_transiciones t JOIN lf_ops.estados_catalogo s ON s.state_code=t.to_state_code AND s.entity_type=t.entity_type AND s.status='VIGENTE' WHERE t.entity_type=p_entity_type AND t.action_code=p_action_code AND t.status='VIGENTE'; IF v_count<>1 THEN RAISE EXCEPTION 'LF_LIFECYCLE_ACTION_TARGET_NOT_UNIQUE:%:%:%',p_entity_type,p_action_code,v_count; END IF; RETURN v_state; END $function$;
CREATE OR REPLACE FUNCTION public.lf_operation_revision_sha256_v1(p_operation_code text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE r public.lf_operation_registry%rowtype; payload jsonb; BEGIN SELECT * INTO r FROM public.lf_operation_registry WHERE operation_code=p_operation_code; IF NOT FOUND THEN RAISE EXCEPTION 'LF_OPERATION_REVISION_TARGET_MISSING:%',p_operation_code; END IF; payload:=jsonb_build_object('registry',to_jsonb(r)-ARRAY['status','lifecycle_state_code','version','notes','created_at','updated_at','created_by_execution_id','updated_by_execution_id'],'contracts',coalesce((SELECT jsonb_agg(to_jsonb(c)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY c.contract_code) FROM public.lf_operation_contracts c WHERE c.operation_code=p_operation_code AND c.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),'steps',coalesce((SELECT jsonb_agg(to_jsonb(s)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY coalesce(s.execution_order,s.step_order),s.step_id) FROM public.lf_operation_step_contracts s WHERE s.operation_code=p_operation_code AND s.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),'judges',coalesce((SELECT jsonb_agg(to_jsonb(j)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY j.judge_code) FROM public.lf_operation_judges j WHERE j.operation_code=p_operation_code AND j.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),'router',coalesce((SELECT jsonb_agg(to_jsonb(a)-ARRAY['created_at','updated_at'] ORDER BY a.asset_type,a.action_code) FROM public.lf_router_action_registry a WHERE a.operation_code=p_operation_code AND a.status='ACTIVE'),'[]'::jsonb)); RETURN encode(extensions.digest(convert_to(payload::text,'UTF8'),'sha256'),'hex'); END $function$;
CREATE OR REPLACE FUNCTION public.lf_qualification_current_v1(p_subject_type text, p_subject_code text, p_revision_sha256 text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE q public.lf_qualification_receipts%rowtype; qs text; fp text; sid bigint; req_count int;
BEGIN
 qs:=public.lf_lifecycle_action_target_state_v1('QUALIFICATION_LIFECYCLE','PASS_QUALIFICATION');
 SELECT count(*) INTO req_count FROM public.lf_test_requirement_bindings b
 WHERE b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
   AND b.subject_type=p_subject_type AND (b.subject_code='*' OR b.subject_code=p_subject_code)
   AND public.lf_test_requirement_applies_v1(b.binding_code,p_subject_type,p_subject_code);
 IF req_count=0 THEN RETURN false; END IF;
 SELECT * INTO q FROM public.lf_qualification_receipts
 WHERE subject_type=p_subject_type AND subject_code=p_subject_code AND revision_sha256=p_revision_sha256
   AND lifecycle_state_code=qs AND invalidated_at IS NULL
 ORDER BY qualified_at DESC NULLS LAST,created_at DESC LIMIT 1;
 IF NOT FOUND THEN RETURN false; END IF;
 fp:=public.lf_required_test_suite_fingerprint_v1(p_subject_type,p_subject_code);
 IF q.suite_set_fingerprint IS DISTINCT FROM fp THEN RETURN false; END IF;
 IF p_subject_type='STRATEGY' THEN
   SELECT id INTO sid FROM public.lf_strategy_snapshots WHERE snapshot_code=p_subject_code ORDER BY id DESC LIMIT 1;
   IF sid IS NULL OR q.classification_fingerprint IS DISTINCT FROM public.lf_strategy_classification_fingerprint_v1(sid) THEN RETURN false; END IF;
 END IF;
 IF EXISTS(
   SELECT 1 FROM public.lf_test_requirement_bindings b
   WHERE b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
     AND b.subject_type=p_subject_type AND (b.subject_code='*' OR b.subject_code=p_subject_code)
     AND public.lf_test_requirement_applies_v1(b.binding_code,p_subject_type,p_subject_code)
     AND NOT EXISTS(
       SELECT 1 FROM public.lf_test_suite_runs sr
       WHERE sr.suite_run_id=ANY(q.suite_run_ids) AND sr.suite_code=b.suite_code AND sr.status='PASSED'
         AND sr.metadata->>'subject_type'=p_subject_type
         AND sr.metadata->>'subject_code'=p_subject_code
         AND sr.metadata->>'revision_sha256'=p_revision_sha256
         AND sr.metadata->>'suite_revision_sha256'=public.lf_test_suite_revision_sha256_v1(b.suite_code)
     )
 ) THEN RETURN false; END IF;
 RETURN true;
END $function$;
CREATE OR REPLACE FUNCTION public.lf_required_test_suite_fingerprint_v1(p_subject_type text, p_subject_code text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE v text;
BEGIN
 SELECT string_agg(b.binding_code||':'||b.suite_code||'@'||public.lf_test_suite_revision_sha256_v1(b.suite_code)||':'||b.currentness_mode||':'||b.min_pass_rate::text||':'||b.false_pass_tolerance::text||':'||b.independent_review_required::text,'|' ORDER BY b.binding_code)
 INTO v
 FROM public.lf_test_requirement_bindings b
 WHERE b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
   AND b.subject_type=p_subject_type AND (b.subject_code='*' OR b.subject_code=p_subject_code)
   AND public.lf_test_requirement_applies_v1(b.binding_code,p_subject_type,p_subject_code);
 RETURN encode(extensions.digest(convert_to(coalesce(v,''),'UTF8'),'sha256'),'hex');
END $function$;
CREATE OR REPLACE FUNCTION public.lf_test_requirement_applies_v1(p_binding_code text, p_subject_type text, p_subject_code text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE b public.lf_test_requirement_bindings%rowtype; typ text; sid bigint; BEGIN SELECT * INTO b FROM public.lf_test_requirement_bindings WHERE binding_code=p_binding_code; IF NOT FOUND OR b.subject_type<>p_subject_type OR (b.subject_code<>'*' AND b.subject_code<>p_subject_code) THEN RETURN false; END IF; typ:=upper(coalesce(b.activation_condition->>'type','ALWAYS')); IF typ='ALWAYS' THEN RETURN true; END IF; IF typ='CHARACTERISTIC_TRUE' AND p_subject_type='STRATEGY' THEN SELECT id INTO sid FROM public.lf_strategy_snapshots WHERE snapshot_code=p_subject_code ORDER BY id DESC LIMIT 1; IF sid IS NULL THEN RETURN false; END IF; RETURN EXISTS(SELECT 1 FROM public.lf_strategy_test_characteristics c WHERE c.snapshot_id=sid AND c.characteristic_code=coalesce(b.characteristic_code,b.activation_condition->>'characteristic_code') AND c.enabled IS TRUE); END IF; RETURN false; END $function$;
CREATE OR REPLACE FUNCTION public.lf_test_suite_revision_sha256_v1(p_suite_code text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE payload jsonb;
BEGIN
 SELECT jsonb_build_object(
   'suite',to_jsonb(s)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'],
   'cases',coalesce((SELECT jsonb_agg(to_jsonb(c)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY c.test_order,c.test_code) FROM public.lf_test_suite_cases c WHERE c.suite_code=s.suite_code),'[]'::jsonb),
   'matrix_engine_sha256',public.lf_strategy_matrix_engine_sha256_v1()
 ) INTO payload FROM public.lf_test_suites s WHERE s.suite_code=p_suite_code;
 IF payload IS NULL THEN RAISE EXCEPTION 'LF_TEST_SUITE_REVISION_MISSING:%',p_suite_code; END IF;
 RETURN encode(extensions.digest(convert_to(payload::text,'UTF8'),'sha256'),'hex');
END $function$;

-- Actual exact live functions. Only migration authority, unused engine digest and reservation I/O are fixture doubles.
SET check_function_bodies=off;
-- lf_operation_revision_sha256_v1 exact preimage sha256 78309032fb7b1f69fe86e01cdc090481524677e08e2c9a72f3fffbfb134aaa0f
CREATE OR REPLACE FUNCTION public.lf_operation_revision_sha256_v1(p_operation_code text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE r public.lf_operation_registry%rowtype; payload jsonb; BEGIN SELECT * INTO r FROM public.lf_operation_registry WHERE operation_code=p_operation_code; IF NOT FOUND THEN RAISE EXCEPTION 'LF_OPERATION_REVISION_TARGET_MISSING:%',p_operation_code; END IF; payload:=jsonb_build_object('registry',to_jsonb(r)-ARRAY['status','lifecycle_state_code','version','notes','created_at','updated_at','created_by_execution_id','updated_by_execution_id'],'contracts',coalesce((SELECT jsonb_agg(to_jsonb(c)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY c.contract_code) FROM public.lf_operation_contracts c WHERE c.operation_code=p_operation_code AND c.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),'steps',coalesce((SELECT jsonb_agg(to_jsonb(s)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY coalesce(s.execution_order,s.step_order),s.step_id) FROM public.lf_operation_step_contracts s WHERE s.operation_code=p_operation_code AND s.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),'judges',coalesce((SELECT jsonb_agg(to_jsonb(j)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY j.judge_code) FROM public.lf_operation_judges j WHERE j.operation_code=p_operation_code AND j.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),'router',coalesce((SELECT jsonb_agg(to_jsonb(a)-ARRAY['created_at','updated_at'] ORDER BY a.asset_type,a.action_code) FROM public.lf_router_action_registry a WHERE a.operation_code=p_operation_code AND a.status='ACTIVE'),'[]'::jsonb)); RETURN encode(extensions.digest(convert_to(payload::text,'UTF8'),'sha256'),'hex'); END $function$;
-- lf_qualification_current_v1 exact preimage sha256 123c2a5724fbd39b77776570519f2e4f27c8dad1eb0d041133ba17107018e7ee
CREATE OR REPLACE FUNCTION public.lf_qualification_current_v1(p_subject_type text, p_subject_code text, p_revision_sha256 text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE q public.lf_qualification_receipts%rowtype; qs text; fp text; sid bigint; req_count int;
BEGIN
 qs:=public.lf_lifecycle_action_target_state_v1('QUALIFICATION_LIFECYCLE','PASS_QUALIFICATION');
 SELECT count(*) INTO req_count FROM public.lf_test_requirement_bindings b
 WHERE b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
   AND b.subject_type=p_subject_type AND (b.subject_code='*' OR b.subject_code=p_subject_code)
   AND public.lf_test_requirement_applies_v1(b.binding_code,p_subject_type,p_subject_code);
 IF req_count=0 THEN RETURN false; END IF;
 SELECT * INTO q FROM public.lf_qualification_receipts
 WHERE subject_type=p_subject_type AND subject_code=p_subject_code AND revision_sha256=p_revision_sha256
   AND lifecycle_state_code=qs AND invalidated_at IS NULL
 ORDER BY qualified_at DESC NULLS LAST,created_at DESC LIMIT 1;
 IF NOT FOUND THEN RETURN false; END IF;
 fp:=public.lf_required_test_suite_fingerprint_v1(p_subject_type,p_subject_code);
 IF q.suite_set_fingerprint IS DISTINCT FROM fp THEN RETURN false; END IF;
 IF p_subject_type='STRATEGY' THEN
   SELECT id INTO sid FROM public.lf_strategy_snapshots WHERE snapshot_code=p_subject_code ORDER BY id DESC LIMIT 1;
   IF sid IS NULL OR q.classification_fingerprint IS DISTINCT FROM public.lf_strategy_classification_fingerprint_v1(sid) THEN RETURN false; END IF;
 END IF;
 IF EXISTS(
   SELECT 1 FROM public.lf_test_requirement_bindings b
   WHERE b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
     AND b.subject_type=p_subject_type AND (b.subject_code='*' OR b.subject_code=p_subject_code)
     AND public.lf_test_requirement_applies_v1(b.binding_code,p_subject_type,p_subject_code)
     AND NOT EXISTS(
       SELECT 1 FROM public.lf_test_suite_runs sr
       WHERE sr.suite_run_id=ANY(q.suite_run_ids) AND sr.suite_code=b.suite_code AND sr.status='PASSED'
         AND sr.metadata->>'subject_type'=p_subject_type
         AND sr.metadata->>'subject_code'=p_subject_code
         AND sr.metadata->>'revision_sha256'=p_revision_sha256
         AND sr.metadata->>'suite_revision_sha256'=public.lf_test_suite_revision_sha256_v1(b.suite_code)
     )
 ) THEN RETURN false; END IF;
 RETURN true;
END $function$;
-- lf_profile_creation_begin_v1 exact preimage sha256 81e74d235977b92657f28f637e90901a3f87114083d36b9ab7df37980978e53b
CREATE OR REPLACE FUNCTION public.lf_profile_creation_begin_v1(p_execution_id text, p_target_code text, p_target_repo text, p_package_root text, p_request_sha256 text, p_idempotency_key text, p_actor_execution_id text, p_manifest jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  r jsonb;
  x public.lf_operation_execution%rowtype;
  actor public.lf_operation_execution%rowtype;
  st public.lf_operation_steps%rowtype;
  b public.lf_operation_step_judge_bindings%rowtype;
  oc public.lf_operation_contracts%rowtype;
  existing public.lf_operation_execution_steps%rowtype;
  route_count int;
  primary_count int;
  supplement_count int;
  ep jsonb;
begin
  if btrim(coalesce(p_execution_id,''))='' or btrim(coalesce(p_target_code,''))=''
     or btrim(coalesce(p_target_repo,''))='' or btrim(coalesce(p_package_root,''))=''
     or coalesce(p_request_sha256,'') !~ '^[0-9a-f]{64}$'
     or btrim(coalesce(p_idempotency_key,''))='' or btrim(coalesce(p_actor_execution_id,''))=''
     or p_manifest is null or jsonb_typeof(p_manifest)<>'object' then raise exception 'LF_PROFILE_CREATION_BEGIN_INPUT_INVALID'; end if;
  if p_target_code !~ '^PERFIL-[A-Z0-9-]+-LF$' then raise exception 'LF_PROFILE_CREATION_TARGET_CODE_INVALID:%',p_target_code; end if;
  if p_target_repo <> 'cristhianlujan/claude-persona-lf-patch' then raise exception 'LF_PROFILE_CREATION_REPO_INVALID'; end if;
  if p_package_root !~ '^profiles/[a-z0-9][a-z0-9_/-]*$' or position('..' in p_package_root)>0 then raise exception 'LF_PROFILE_CREATION_PACKAGE_ROOT_INVALID'; end if;

  select * into actor from public.lf_operation_execution where execution_id=p_actor_execution_id;
  if not found or actor.status<>'IN_PROGRESS' then raise exception 'LF_PROFILE_CREATION_PARENT_EXECUTION_INVALID'; end if;

  select count(*) into route_count from public.lf_router_action_registry where asset_type='PERFIL' and action_code='PROFILE_CREATE' and operation_code='CREACION_PERFIL_LF' and status='ACTIVE' and write_allowed is true;
  if route_count<>1 then raise exception 'LF_PROFILE_CREATION_ROUTE_NOT_ACTIVE:%',route_count; end if;
  if not exists(select 1 from public.lf_operation_registry where operation_code='CREACION_PERFIL_LF' and applies_to_asset_type='PERFIL' and lifecycle_state_code='OP_OPERATIONAL') then raise exception 'LF_PROFILE_CREATION_OPERATION_NOT_OPERATIONAL'; end if;

  select count(*) into primary_count from public.lf_operation_contracts where operation_code='CREACION_PERFIL_LF' and status='ACTIVE_ENFORCEMENT' and contract_code='CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.1';
  select count(*) into supplement_count from public.lf_operation_contracts where operation_code='CREACION_PERFIL_LF' and status='ACTIVE_ENFORCEMENT' and contract_code='CONTRACT-CREACION-PERFIL-LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1';
  if primary_count<>1 or supplement_count<>1 then raise exception 'LF_PROFILE_CREATION_CONTRACT_ROLES_INVALID:primary=% supplement=%',primary_count,supplement_count; end if;
  select * into oc from public.lf_operation_contracts where operation_code='CREACION_PERFIL_LF' and status='ACTIVE_ENFORCEMENT' and contract_code='CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.1';

  r:=public.fn_lf_operation_reserve_execution_v1(
    p_execution_id,'CREACION_PERFIL_LF','PERFIL',p_target_code,p_idempotency_key,p_request_sha256,p_actor_execution_id,p_target_repo,p_package_root,
    p_manifest || jsonb_build_object('contract_code',oc.contract_code,'contract_sha',oc.contract_sha,'supplemental_contract_code','CONTRACT-CREACION-PERFIL-LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1','parent_execution_id',p_actor_execution_id)
  );

  select * into x from public.lf_operation_execution where execution_id=r->>'execution_id' for update;
  if not found or x.operation_code<>'CREACION_PERFIL_LF' or x.target_type<>'PERFIL' or x.target_code is distinct from p_target_code or x.target_repo is distinct from p_target_repo or x.target_path is distinct from p_package_root or x.status<>'IN_PROGRESS' then raise exception 'LF_PROFILE_CREATION_EXECUTION_BINDING_MISMATCH'; end if;
  perform public.lf_operation_execution_qualification_guard_v1('CREACION_PERFIL_LF',x.started_at);

  select * into st from public.lf_operation_steps where operation_code='CREACION_PERFIL_LF' and step_id='init_execution' and active=true;
  if not found then raise exception 'LF_PROFILE_CREATION_INIT_STEP_NOT_ACTIVE'; end if;
  select * into b from public.lf_operation_step_judge_bindings where operation_code='CREACION_PERFIL_LF' and step_id='init_execution' and step_order=st.step_order and status='ACTIVE_ENFORCEMENT';
  if not found then raise exception 'LF_PROFILE_CREATION_INIT_BINDING_NOT_ACTIVE'; end if;

  select * into existing from public.lf_operation_execution_steps where execution_id=x.execution_id and step_order=st.step_order;
  if found then
    if existing.step_id='init_execution' and existing.status=b.clean_result_value then return r || jsonb_build_object('init_step','ALREADY_RECORDED_IDEMPOTENT','next_step','router'); end if;
    raise exception 'LF_PROFILE_CREATION_INIT_STEP_CONFLICT';
  end if;

  ep:=jsonb_build_object(
    'execution_row_created',true,'execution_id',x.execution_id,'operation_code','CREACION_PERFIL_LF','target_type','PERFIL','status',x.status,
    'target_code',p_target_code,'target_repo',p_target_repo,'target_path',p_package_root,'parent_execution_id',p_actor_execution_id,
    'assertions_checked',jsonb_build_array('execution_row_created','operation_code_exact','target_type_perfil','status_in_progress'),
    'hard_fails_checked','[]'::jsonb,'blocking_findings','[]'::jsonb,'return_to_worker_reasons','[]'::jsonb,
    'step_result',b.clean_result_value,'blocking_codes','[]'::jsonb,'mini_judge_code',b.judge_code,'mini_judge_result',b.clean_result_value,'recorded_by_rpc','lf_profile_creation_begin_v1'
  );

  insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
  values(x.execution_id,st.step_order,'init_execution',b.clean_result_value,format('supabase://public/lf_operation_execution/%s',x.execution_id),ep,'Initialized transactionally by governed Profile Creation begin RPC.',p_actor_execution_id);

  select * into existing from public.lf_operation_execution_steps where execution_id=x.execution_id and step_order=st.step_order and step_id='init_execution';
  if not found or existing.status<>b.clean_result_value then raise exception 'LF_PROFILE_CREATION_BEGIN_READBACK_FAILED'; end if;

  return r || jsonb_build_object('init_step','RECORDED','contract_code',oc.contract_code,'contract_sha',oc.contract_sha,'supplemental_contract_code','CONTRACT-CREACION-PERFIL-LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1','next_step','router');
end;
$function$;
-- lf_profile_continuity_qualification_read_v1 exact preimage sha256 92c4e6c289de1a837ee57252848e1df4859f76a158930234a86ae6469466ab3b
CREATE OR REPLACE FUNCTION public.lf_profile_continuity_qualification_read_v1(p_execution_id text, p_revision_sha256 text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE e public.lf_operation_execution%rowtype; a public.lf_operation_execution%rowtype; b jsonb;
BEGIN
 IF coalesce(p_revision_sha256,'') !~ '^[0-9a-f]{64}$' THEN RETURN false; END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.status IS DISTINCT FROM 'IN_PROGRESS'
 OR e.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF' OR e.target_type IS DISTINCT FROM 'PERFIL'
 OR e.target_repo IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch'
 OR coalesce(e.target_path,'') !~ '^profiles/[a-z0-9][a-z0-9_-]*$'
 OR e.manifest->'production_authorized' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'runtime_enabled' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'github_write_executed' IS DISTINCT FROM 'false'::jsonb THEN RETURN false; END IF;
 b:=e.manifest->'creator_continuity_binding';
 IF b->>'schema_version' IS DISTINCT FROM 'LF_CREATOR_CONTINUITY_BINDING_V1'
 OR b->>'execution_id' IS DISTINCT FROM e.execution_id OR b->>'operation_code' IS DISTINCT FROM e.operation_code
 OR b->>'target_code' IS DISTINCT FROM e.target_code OR b->>'target_path' IS DISTINCT FROM e.target_path
 OR b->>'repository' IS DISTINCT FROM e.target_repo
 OR b->>'historical_parent_execution_id' IS DISTINCT FROM e.created_by_execution_id
 OR b->>'scope' IS DISTINCT FROM 'PREWRITE_EVIDENCE_ONLY'
 OR b->>'caller_method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
 OR b->>'workflow_ref' IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main'
 OR b->'github_write_allowed' IS DISTINCT FROM 'false'::jsonb
 OR b->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
 OR b->'production_authorized' IS DISTINCT FROM 'false'::jsonb
 OR coalesce(b->>'candidate_tree','') !~ '^[0-9a-f]{40}$'
 OR b->>'candidate_tree' IS DISTINCT FROM e.manifest#>>'{documentary_preflight,candidate_source_tree_sha}'
 OR b->>'operation_revision_sha256' IS DISTINCT FROM p_revision_sha256 THEN RETURN false; END IF;
 SELECT * INTO a FROM public.lf_operation_execution WHERE execution_id=b->>'bound_by_execution_id';
 IF NOT FOUND OR a.status IS DISTINCT FROM 'COMPLETED'
 OR a.operation_code IS DISTINCT FROM 'ACTUALIZACION_DB_LF' OR a.target_type IS DISTINCT FROM 'MIGRATION'
 OR a.target_repo IS DISTINCT FROM e.target_repo
 OR NOT (
   coalesce(a.target_code,'') ~ '^[0-9]{14}_lf_profile_creation_continuity_binding_v1$'
   OR (
    (a.target_code IS NOT DISTINCT FROM '20261207185300_lf_profile_creation_continuity_binding_003_v1'
     OR (coalesce(a.target_code,'') ~ '^[0-9]{14}_lf_profile_creation_phase4_judges_v1$'
       AND a.manifest->>'pr' IS NOT DISTINCT FROM '5396'
       AND e.execution_id='EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-004'
       AND b->>'predecessor_execution_id' IS NOT DISTINCT FROM 'EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261207-003'
       AND e.manifest->'historical_step_approvals_transfer' IS NOT DISTINCT FROM 'false'::jsonb))
    AND a.execution_id IS NOT DISTINCT FROM e.created_by_execution_id
    AND jsonb_typeof(b->'predecessor_execution_id') IS NOT DISTINCT FROM 'string'
    AND b->>'predecessor_execution_id' IS NOT DISTINCT FROM e.manifest->>'supersedes_execution'
    AND b->'historical_step_approvals_transfer' IS NOT DISTINCT FROM 'false'::jsonb
    AND coalesce(b->>'predecessor_ledger_sha256','') ~ '^[0-9a-f]{64}$'
    AND b->>'predecessor_ledger_sha256' IS NOT DISTINCT FROM e.manifest->>'predecessor_ledger_sha256'
   )
 )
 OR a.target_path IS DISTINCT FROM 'supabase/migrations/'||a.target_code||'.sql'
 OR a.manifest->>'producer' IS DISTINCT FROM 'lf-migration-merge-train'
 OR a.execution_id IS DISTINCT FROM concat('EXEC-DB-TRAIN-PR',a.manifest->>'pr','-',left(a.target_code,14),'-R',a.manifest->>'train_run_id')
 OR a.manifest#>>'{router_authority_receipt,execution_id}' IS DISTINCT FROM a.execution_id
 OR a.manifest#>>'{router_authority_receipt,target_code}' IS DISTINCT FROM a.target_code
 OR coalesce(a.manifest#>>'{router_authority_receipt,fingerprint_sha256}','') !~ '^[0-9a-f]{64}$'
 THEN RETURN false; END IF;
 IF public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') IS DISTINCT FROM p_revision_sha256
 THEN RETURN false; END IF;
 RETURN public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',p_revision_sha256) IS TRUE;
END
$function$;
-- lf_record_operation_step_core_v1 exact preimage sha256 8af211e02799d6844c04877282cb6e75acbff089597c0745da4e96fd58ab4e34
CREATE OR REPLACE FUNCTION public.lf_record_operation_step_core_v1(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text, p_expected_operation_code text, p_expected_target_type text, p_contract_status text, p_binding_status text, p_judge_status text, p_trust_validation jsonb, p_close_on_report_output boolean, p_recorder_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_execution public.lf_operation_execution%rowtype;
  v_registry public.lf_operation_registry%rowtype;
  v_step public.lf_operation_steps%rowtype;
  v_contract public.lf_operation_step_contracts%rowtype;
  v_binding public.lf_operation_step_judge_bindings%rowtype;
  v_judge public.lf_operation_judges%rowtype;
  v_existing public.lf_operation_execution_steps%rowtype;
  v_contract_count integer := 0;
  v_binding_count integer := 0;
  v_judge_count integer := 0;
  v_prior_missing integer := 0;
  v_prior_bad integer := 0;
  v_required_not_clean integer := 0;
  v_key text;
  v_missing_keys text[] := array[]::text[];
  v_blocking_codes jsonb := '[]'::jsonb;
  v_assertions jsonb := '[]'::jsonb;
  v_hard_fails jsonb := '[]'::jsonb;
  v_pass_if_norm jsonb := '[]'::jsonb;
  v_fail_if_norm jsonb := '[]'::jsonb;
  v_result_values_norm jsonb := '[]'::jsonb;
  v_missing_pass_items text[] := array[]::text[];
  v_triggered_fail_items text[] := array[]::text[];
  v_pass_item text;
  v_fail_item text;
  v_derived_result text;
  v_block_code text;
  v_block_details jsonb := '{}'::jsonb;
  v_payload jsonb;
  v_attempt_history jsonb := '[]'::jsonb;
  v_existing_retryable boolean := false;
  v_snapshot_steps jsonb;
  v_snapshot_applies boolean := false;
  v_snapshot_invalid boolean := false;
  v_route_guard jsonb;
begin
  if p_execution_id is null or btrim(p_execution_id)='' or p_step_id is null or btrim(p_step_id)='' or p_actor_execution_id is null or btrim(p_actor_execution_id)='' then
    return jsonb_build_object('outcome','BLOCKED','code','STEP_IDENTITY_OR_ACTOR_MISSING','durable',false);
  end if;
  if p_step_id='init_execution' then return jsonb_build_object('outcome','BLOCKED','code','INIT_STEP_IMMUTABLE','durable',false); end if;
  if p_evidence_payload is null or jsonb_typeof(p_evidence_payload)<>'object' then return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_PAYLOAD_INVALID','durable',false); end if;
  if p_trust_validation is null
     or jsonb_typeof(p_trust_validation) is distinct from 'object'
     or not (p_trust_validation ? 'valid')
     or jsonb_typeof(p_trust_validation->'valid') is distinct from 'boolean' then
    return jsonb_build_object('outcome','BLOCKED','code','TRUST_VALIDATION_INVALID','durable',false);
  end if;

  select * into v_execution from public.lf_operation_execution where execution_id=p_execution_id for update;
  if not found or v_execution.operation_code<>p_expected_operation_code or v_execution.target_type<>p_expected_target_type then
    return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_IDENTITY_INVALID','durable',false);
  end if;
  if v_execution.status<>'IN_PROGRESS' and not (
    v_execution.operation_code='CREACION_PERFIL_LF' and p_expected_operation_code='CREACION_PERFIL_LF'
    and p_recorder_name='lf_record_creacion_perfil_step_v1' and p_step_id='report_output'
    and p_close_on_report_output is false and v_execution.status='CONTROLLED_READ_ONLY_PASS'
    and exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
      and e.step_id='close' and e.status='STEP_CLEAN_PASS')
  ) then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;

  if v_execution.operation_code='EJECUCION_ROUTER_LF' then
    p_trust_validation:=public.lf_router_execution_trust_validation_v1(
      p_execution_id,p_step_id,p_evidence_payload
    );
  end if;

  -- Frozen execution contract is authoritative when present. No silent fallback
  -- when a snapshot is malformed; legacy executions without a snapshot retain
  -- the original current-catalog behavior.
  v_snapshot_steps:=v_execution.manifest#>'{operation_policy_snapshots,PASS_POLICY,policy_payload,required_steps}';
  if v_snapshot_steps is not null then
    if jsonb_typeof(v_snapshot_steps)<>'array' or jsonb_array_length(v_snapshot_steps)=0 then
      return jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID','durable',false);
    end if;
    if exists (
      select 1 from jsonb_array_elements(v_snapshot_steps) a(value)
      where jsonb_typeof(a.value)<>'string' or nullif(btrim(a.value #>> '{}'),'') is null
    ) or (
      select count(*) from jsonb_array_elements_text(v_snapshot_steps)
    ) <> (
      select count(distinct value) from jsonb_array_elements_text(v_snapshot_steps) s(value)
    ) or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) s(value)
      where not exists (
        select 1 from public.lf_operation_steps os
        where os.operation_code=v_execution.operation_code and os.step_id=s.value
          and os.active and os.required
      )
    ) then
      return jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID','durable',false);
    end if;
    v_snapshot_applies:=true;
  end if;


  select * into v_registry from public.lf_operation_registry where operation_code=v_execution.operation_code;
  if not found or v_registry.applies_to_asset_type<>v_execution.target_type then return jsonb_build_object('outcome','BLOCKED','code','OPERATION_REGISTRY_TARGET_MISMATCH','durable',false); end if;

  select * into v_step from public.lf_operation_steps where operation_code=v_execution.operation_code and step_id=p_step_id and active is true;
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_NOT_ACTIVE','durable',false); end if;

  select count(*) into v_contract_count from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_contract_status;
  if v_contract_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_CONTRACT_NOT_EXACT','count',v_contract_count,'durable',false); end if;
  select * into v_contract from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_contract_status limit 1;

  select count(*) into v_binding_count from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_binding_status;
  if v_binding_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_BINDING_NOT_EXACT','count',v_binding_count,'durable',false); end if;
  select * into v_binding from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_binding_status limit 1;

  select count(*) into v_judge_count from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  if v_judge_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_NOT_EXACT','count',v_judge_count,'durable',false); end if;
  select * into v_judge from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;

  select * into v_existing from public.lf_operation_execution_steps where execution_id=p_execution_id and step_order=v_step.step_order;
  if found and v_existing.step_id<>p_step_id then return jsonb_build_object('outcome','BLOCKED','code','STEP_ORDER_ALREADY_BOUND_TO_OTHER_STEP','durable',true); end if;
  if found then
    if v_existing.status=v_binding.clean_result_value
       and v_existing.evidence_ref is not distinct from p_evidence_ref
       and (
         (v_existing.evidence_payload - array[
           'step_result','derived_result','derived_by_judge','mini_judge_code','mini_judge_result',
           'missing_pass_items','triggered_fail_items','attempt_history','recorded_by_rpc','core_recorder',
           'trust_validation','assertions_checked','hard_fails_checked','caller_assertions_ignored',
           'blocking_findings','blocking_codes','return_to_worker_reasons','canonical_route_guard_receipt'
         ]::text[])
         is not distinct from
         (p_evidence_payload - array['assertions_checked','hard_fails_checked','caller_assertions_ignored','blocking_codes','canonical_route_guard_receipt']::text[])
       )
       and coalesce(v_existing.evidence_payload->'blocking_codes','[]'::jsonb)
           is not distinct from coalesce(p_evidence_payload->'blocking_codes','[]'::jsonb)
       and (v_existing.evidence_payload->'trust_validation') is not distinct from p_trust_validation
       and (p_trust_validation->'valid') is not distinct from 'true'::jsonb then
      return jsonb_build_object('outcome','STEP_RECORDED','replay',true,'step_id',p_step_id,'status',v_existing.status,'execution_status',v_execution.status);
    end if;
    if v_existing.status in (v_binding.blocked_result_value,v_binding.return_result_value) then
      v_existing_retryable:=true;
      if jsonb_typeof(v_existing.evidence_payload->'attempt_history')='array' then v_attempt_history:=v_existing.evidence_payload->'attempt_history'; end if;
    else
      return jsonb_build_object('outcome','BLOCKED','code','STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE','status',v_existing.status,'durable',true);
    end if;
  end if;

  select count(*) into v_prior_missing
  from public.lf_operation_steps s
  where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    ))
    and coalesce(s.execution_order,s.step_order)<coalesce(v_step.execution_order,v_step.step_order)
    and not exists(select 1 from public.lf_operation_execution_steps es where es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id);

  select count(*) into v_prior_bad
  from public.lf_operation_steps s
  join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id
  left join public.lf_operation_step_judge_bindings pb on pb.operation_code=s.operation_code and pb.step_order=s.step_order and pb.step_id=s.step_id and pb.status=p_binding_status
  where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    ))
    and coalesce(s.execution_order,s.step_order)<coalesce(v_step.execution_order,v_step.step_order)
    and (pb.clean_result_value is null or es.status<>pb.clean_result_value);

  if v_prior_missing>0 or v_prior_bad>0 then
    v_block_code:='PRIOR_REQUIRED_STEP_NOT_CLEAN';
    v_block_details:=jsonb_build_object('prior_missing',v_prior_missing,'prior_bad',v_prior_bad);
  end if;

  if v_block_code is null and (p_trust_validation->'valid') is distinct from 'true'::jsonb then
    v_block_code:=coalesce(nullif(p_trust_validation->>'code',''),'TRUST_VALIDATION_FAILED');
    v_block_details:=coalesce(p_trust_validation->'details','{}'::jsonb);
  end if;

  if v_block_code is null then
    for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop
      if not (p_evidence_payload ? v_key) or p_evidence_payload->v_key is null or p_evidence_payload->v_key='null'::jsonb or (jsonb_typeof(p_evidence_payload->v_key)='string' and btrim(p_evidence_payload->>v_key)='') then
        v_missing_keys:=array_append(v_missing_keys,v_key);
      end if;
    end loop;
    if cardinality(v_missing_keys)>0 then
      v_block_code:='REQUIRED_EVIDENCE_MISSING';
      v_block_details:=jsonb_build_object('missing_keys',to_jsonb(v_missing_keys));
    end if;
  end if;

  if v_block_code is null
     and v_execution.operation_code='EJECUCION_ESTRATEGIA_LF'
     and p_step_id='pre_write_execution_binding_gate' then
    v_route_guard:=public.lf_strategy_canonical_route_guard_v1(
      p_execution_id,v_execution.operation_code,false
    );
    if coalesce((v_route_guard->>'valid')::boolean,false) is not true then
      v_block_code:=coalesce(nullif(v_route_guard->>'blocking_code',''),'CANONICAL_ROUTE_GUARD_FAILED');
      v_block_details:=jsonb_build_object(
        'route_guard',v_route_guard,
        'execution_id',p_execution_id,
        'step_id',p_step_id
      );
    end if;
  end if;

  if v_block_code is null and p_evidence_payload ? 'blocking_codes' then
    if jsonb_typeof(p_evidence_payload->'blocking_codes')<>'array' then v_block_code:='BLOCKING_CODES_INVALID';
    else v_blocking_codes:=p_evidence_payload->'blocking_codes'; if jsonb_array_length(v_blocking_codes)>0 then v_block_code:=coalesce(v_contract.blocking_code,'STEP_BLOCKED'); v_block_details:=jsonb_build_object('caller_blocking_codes',v_blocking_codes); end if; end if;
  end if;

  if jsonb_typeof(v_judge.result_values)='array' then v_result_values_norm:=v_judge.result_values;
  elsif jsonb_typeof(v_judge.result_values)='object' then select coalesce(jsonb_agg(value order by key),'[]'::jsonb) into v_result_values_norm from jsonb_each_text(v_judge.result_values) where value is not null and btrim(value)<>'';
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_RESULT_VALUES_SHAPE_INVALID','durable',false); end if;

  if jsonb_typeof(v_judge.pass_if)='array' then v_pass_if_norm:=v_judge.pass_if;
  elsif jsonb_typeof(v_judge.pass_if)='object' and jsonb_typeof(v_judge.pass_if->'pass_if')='array' then v_pass_if_norm:=v_judge.pass_if->'pass_if';
  elsif jsonb_typeof(v_judge.pass_if)='object' then select coalesce(jsonb_agg(key order by key),'[]'::jsonb) into v_pass_if_norm from jsonb_each(v_judge.pass_if) where value='true'::jsonb;
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_PASS_IF_SHAPE_INVALID','durable',false); end if;

  if jsonb_typeof(v_judge.fail_if)='array' then v_fail_if_norm:=v_judge.fail_if;
  elsif jsonb_typeof(v_judge.fail_if)='object' and jsonb_typeof(v_judge.fail_if->'fail_if')='array' then v_fail_if_norm:=v_judge.fail_if->'fail_if';
  elsif jsonb_typeof(v_judge.fail_if)='object' then select coalesce(jsonb_agg(key order by key),'[]'::jsonb) into v_fail_if_norm from jsonb_each(v_judge.fail_if) where value='true'::jsonb;
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_FAIL_IF_SHAPE_INVALID','durable',false); end if;

  if (p_trust_validation->'valid') is not distinct from 'true'::jsonb
     and not (p_trust_validation ? 'server_assertions') then
    return jsonb_build_object('outcome','BLOCKED','code','SERVER_ASSERTIONS_REQUIRED_FOR_VALID_TRUST','durable',false);
  end if;
  v_assertions:=coalesce(p_trust_validation->'server_assertions','[]'::jsonb);
  v_hard_fails:=coalesce(p_trust_validation->'server_hard_fails','[]'::jsonb);
  if jsonb_typeof(v_assertions)<>'array' or jsonb_typeof(v_hard_fails)<>'array' then
    if v_block_code is null then v_block_code:='JUDGE_EVIDENCE_ARRAYS_INVALID'; v_block_details:='{}'::jsonb; end if;
  end if;

  if v_block_code is null then
    for v_fail_item in select jsonb_array_elements_text(v_fail_if_norm) loop
      if exists(select 1 from jsonb_array_elements_text(v_hard_fails) hf where hf=v_fail_item) then v_triggered_fail_items:=array_append(v_triggered_fail_items,v_fail_item); end if;
    end loop;
    if cardinality(v_triggered_fail_items)>0 then
      v_block_code:='JUDGE_FAIL_CONDITION_TRIGGERED';
      v_block_details:=jsonb_build_object('triggered_fail_items',to_jsonb(v_triggered_fail_items));
    else
      for v_pass_item in select jsonb_array_elements_text(v_pass_if_norm) loop
        if not exists(select 1 from jsonb_array_elements_text(v_assertions) pa where pa=v_pass_item) then v_missing_pass_items:=array_append(v_missing_pass_items,v_pass_item); end if;
      end loop;
      if cardinality(v_missing_pass_items)>0 then v_derived_result:=v_binding.return_result_value; else v_derived_result:=v_binding.clean_result_value; end if;
    end if;
  end if;

  if v_block_code is not null then v_derived_result:=v_binding.blocked_result_value; end if;
  if not exists(select 1 from jsonb_array_elements_text(v_result_values_norm) rv where rv=v_derived_result) then return jsonb_build_object('outcome','BLOCKED','code','DERIVED_RESULT_NOT_ALLOWED_BY_JUDGE','derived_result',v_derived_result,'durable',false); end if;

  v_payload:=(p_evidence_payload - array['assertions_checked','hard_fails_checked','caller_assertions_ignored']::text[])
    || jsonb_build_object(
      'assertions_checked',v_assertions,
      'hard_fails_checked',v_hard_fails,
      'caller_assertions_ignored',true
    );
  if v_route_guard is not null then
    v_payload:=v_payload||jsonb_build_object('canonical_route_guard_receipt',v_route_guard);
  end if;
  for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop if not (v_payload ? v_key) then v_payload:=v_payload||jsonb_build_object(v_key,null); end if; end loop;

  if v_derived_result=v_binding.blocked_result_value then
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','BLOCKED','code',v_block_code,'evidence_ref',p_evidence_ref,'details',v_block_details));
    v_payload:=v_payload||jsonb_build_object('blocking_findings',jsonb_build_array(v_block_code),'blocking_codes',jsonb_build_array(v_block_code),'return_to_worker_reasons','[]'::jsonb);
  elsif v_derived_result=v_binding.return_result_value then
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','RETURN','code','JUDGE_PASS_CONDITIONS_INCOMPLETE','evidence_ref',p_evidence_ref,'details',jsonb_build_object('missing_pass_items',to_jsonb(v_missing_pass_items))));
    v_payload:=v_payload||jsonb_build_object('blocking_findings','[]'::jsonb,'blocking_codes','[]'::jsonb,'return_to_worker_reasons',to_jsonb(v_missing_pass_items));
  else
    v_payload:=v_payload||jsonb_build_object('blocking_findings','[]'::jsonb,'blocking_codes','[]'::jsonb,'return_to_worker_reasons','[]'::jsonb);
  end if;

  v_payload:=v_payload||jsonb_build_object('step_result',v_derived_result,'derived_result',v_derived_result,'derived_by_judge',v_binding.judge_code,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_derived_result,'missing_pass_items',to_jsonb(v_missing_pass_items),'triggered_fail_items',to_jsonb(v_triggered_fail_items),'attempt_history',v_attempt_history,'recorded_by_rpc',p_recorder_name,'core_recorder','lf_record_operation_step_core_v1','trust_validation',p_trust_validation);

  if v_existing_retryable then
    update public.lf_operation_execution_steps set status=v_derived_result,evidence_ref=p_evidence_ref,evidence_payload=v_payload,notes='Retry persisted transactionally by operation-neutral recorder core.' where execution_id=p_execution_id and step_order=v_step.step_order and step_id=p_step_id;
  else
    insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
    values(p_execution_id,v_step.step_order,p_step_id,v_derived_result,p_evidence_ref,v_payload,'Recorded transactionally by operation-neutral recorder core.',p_actor_execution_id);
  end if;

  if v_derived_result=v_binding.clean_result_value and p_close_on_report_output and p_step_id='report_output' then
    select count(*) into v_required_not_clean
    from public.lf_operation_steps s
    left join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id
    left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_order=s.step_order and b.step_id=s.step_id and b.status=p_binding_status
    where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    )) and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);
    if v_required_not_clean>0 then raise exception 'OPERATION_COMPLETION_NOT_CLEAN execution=% required_not_clean=%',p_execution_id,v_required_not_clean; end if;
    update public.lf_operation_execution set status='COMPLETED',completed_at=coalesce(completed_at,now()),manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('operation_closed',true,'next_gate',coalesce(p_evidence_payload->'next_gate',manifest->'next_gate')),updated_by_execution_id=p_actor_execution_id,updated_at=now() where execution_id=p_execution_id and status='IN_PROGRESS';
  end if;

  return jsonb_build_object('outcome',case when v_derived_result=v_binding.clean_result_value then 'STEP_RECORDED' when v_derived_result=v_binding.return_result_value then 'RETURN_TO_ROUTER' else 'BLOCKED' end,'replay',false,'execution_id',p_execution_id,'operation_code',v_execution.operation_code,'step_id',p_step_id,'step_order',v_step.step_order,'execution_order',v_step.execution_order,'status',v_derived_result,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_derived_result,'next_gate',v_contract.next_if_pass,'resumed_from_blocked',v_existing_retryable,'prior_attempt_count',jsonb_array_length(v_attempt_history),'code',v_block_code);
end;
$function$;
-- lf_record_creacion_perfil_step_v1 exact preimage sha256 0fa232e55835e2ac9b0b570d68c924a8c5e5a76d9e66d7273c3b80973cca2f34
CREATE OR REPLACE FUNCTION public.lf_record_creacion_perfil_step_v1(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_execution public.lf_operation_execution%rowtype;
  v_step public.lf_operation_steps%rowtype;
  v_contract public.lf_operation_step_contracts%rowtype;
  v_binding public.lf_operation_step_judge_bindings%rowtype;
  v_existing public.lf_operation_execution_steps%rowtype;
  v_key text;
  v_missing_keys text[] := array[]::text[];
  v_prior_missing integer := 0;
  v_prior_bad integer := 0;
  v_blocking_codes jsonb := '[]'::jsonb;
  v_result jsonb;
  v_trust jsonb;
  v_native_assertions jsonb;
  v_judge public.lf_operation_judges%rowtype;
  v_evidence_key text;
  v_gate jsonb;
  v_depth_design jsonb;
  v_depth_evidence jsonb;
  v_depth_matrix jsonb;
  v_depth_valid boolean;
begin
  if p_execution_id is null or p_execution_id = '' or p_step_id is null or p_step_id = '' then return jsonb_build_object('outcome','BLOCKED','code','STEP_IDENTITY_MISSING'); end if;
  if p_step_id = 'init_execution' then return jsonb_build_object('outcome','BLOCKED','code','INIT_STEP_IMMUTABLE'); end if;
  if p_evidence_payload is null or jsonb_typeof(p_evidence_payload) <> 'object' then return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_PAYLOAD_INVALID'); end if;
  select * into v_execution from public.lf_operation_execution where execution_id=p_execution_id for update;
  if not found or v_execution.operation_code <> 'CREACION_PERFIL_LF' or v_execution.target_type <> 'PERFIL' then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_IDENTITY_INVALID'); end if;
  if v_execution.status <> 'IN_PROGRESS' and not (
    p_step_id='report_output' and v_execution.status='CONTROLLED_READ_ONLY_PASS'
    and exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
      and e.step_id='close' and e.status='STEP_CLEAN_PASS')
  ) then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status); end if;
  select * into v_step from public.lf_operation_steps where operation_code='CREACION_PERFIL_LF' and step_id=p_step_id and active is true;
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_NOT_ACTIVE'); end if;
  select * into v_contract from public.lf_operation_step_contracts where operation_code='CREACION_PERFIL_LF' and step_id=p_step_id and status='ACTIVE';
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_CONTRACT_MISSING'); end if;
  select * into v_binding from public.lf_operation_step_judge_bindings where operation_code='CREACION_PERFIL_LF' and step_id=p_step_id and status='ACTIVE_ENFORCEMENT';
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_BINDING_MISSING'); end if;
  select * into v_existing from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id=p_step_id;
  if found then
    if v_existing.status=v_binding.clean_result_value and v_existing.evidence_ref=p_evidence_ref and v_existing.evidence_payload @> p_evidence_payload then return jsonb_build_object('outcome','STEP_RECORDED','replay',true,'step_id',p_step_id,'status',v_existing.status); end if;
    -- A returned or blocked step is a self-repair cursor, not a terminal record: let the
    -- common core recorder accept the corrected evidence and keep attempt_history.
    if v_existing.status not in (v_binding.return_result_value, v_binding.blocked_result_value) then
      return jsonb_build_object('outcome','BLOCKED','code','STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE','status',v_existing.status);
    end if;
  end if;
  select count(*) into v_prior_missing
  from public.lf_operation_steps s
  where s.operation_code='CREACION_PERFIL_LF' and s.required is true and s.active is true
    and coalesce(s.execution_order,0)<coalesce(v_step.execution_order,0)
    and not exists(select 1 from public.lf_operation_execution_steps es where es.execution_id=p_execution_id and es.step_id=s.step_id);
  select count(*) into v_prior_bad
  from public.lf_operation_steps s
  join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_id=s.step_id
  left join public.lf_operation_step_judge_bindings pb on pb.operation_code=s.operation_code and pb.step_id=s.step_id and pb.status='ACTIVE_ENFORCEMENT'
  where s.operation_code='CREACION_PERFIL_LF' and s.required is true and s.active is true
    and coalesce(s.execution_order,0)<coalesce(v_step.execution_order,0)
    and ((s.step_id='init_execution' and es.status<>'STEP_CLEAN_PASS')
      or (s.step_id<>'init_execution' and (pb.clean_result_value is null or es.status<>pb.clean_result_value)));
  if v_prior_missing>0 or v_prior_bad>0 then return jsonb_build_object('outcome','BLOCKED','code','PRIOR_REQUIRED_STEP_NOT_CLEAN','prior_missing',v_prior_missing,'prior_bad',v_prior_bad); end if;
  for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop
    if not (p_evidence_payload ? v_key) or p_evidence_payload->v_key is null or p_evidence_payload->v_key='null'::jsonb or (jsonb_typeof(p_evidence_payload->v_key)='string' and btrim(p_evidence_payload->>v_key)='') then v_missing_keys:=array_append(v_missing_keys,v_key); end if;
  end loop;
  if cardinality(v_missing_keys)>0 then return jsonb_build_object('outcome','BLOCKED','code','REQUIRED_EVIDENCE_MISSING','missing_keys',to_jsonb(v_missing_keys)); end if;
  if p_evidence_payload ? 'blocking_codes' then
    if jsonb_typeof(p_evidence_payload->'blocking_codes')<>'array' then return jsonb_build_object('outcome','BLOCKED','code','BLOCKING_CODES_INVALID'); end if;
    v_blocking_codes:=p_evidence_payload->'blocking_codes';
    if jsonb_array_length(v_blocking_codes)>0 then return jsonb_build_object('outcome','BLOCKED','code',coalesce(v_contract.blocking_code,'STEP_BLOCKED'),'blocking_codes',v_blocking_codes); end if;
  end if;
  if p_step_id='destination_validate' then
    if p_evidence_payload->>'repo'<>'cristhianlujan/claude-persona-lf-patch' or p_evidence_payload->>'base_folder' not in ('profiles','/profiles/') or coalesce(p_evidence_payload->>'package_root','') not like 'profiles/%' or p_evidence_payload->>'artifact_type'<>'PERFIL' or coalesce(p_evidence_payload->>'destination_source','') not ilike '%artifact_destination_registry%' then return jsonb_build_object('outcome','BLOCKED','code','BLOCKED_DESTINATION_VALIDATE_NOT_CLEAN'); end if;
  elsif p_step_id='pre_destination_resolution_gate' then
    if jsonb_typeof(p_evidence_payload->'missing_required_roles')<>'array' or jsonb_array_length(p_evidence_payload->'missing_required_roles')<>0 or jsonb_typeof(p_evidence_payload->'write_plan')<>'array' or jsonb_array_length(p_evidence_payload->'write_plan')=0 then return jsonb_build_object('outcome','BLOCKED','code','BLOCKED_DESTINATION_ROLE_NOT_CONFIGURED'); end if;
  elsif p_step_id='pre_write_execution_binding_gate' then
    if p_evidence_payload->>'estado_recibido'<>'CANDIDATO_NO_OFICIAL' or coalesce((p_evidence_payload->>'files_ready')::boolean,false) is not true or coalesce((p_evidence_payload->>'pre_write_gate_passed')::boolean,false) is not true or coalesce((p_evidence_payload->>'no_blockers')::boolean,false) is not true then return jsonb_build_object('outcome','BLOCKED','code','BLOCKED_PRE_WRITE_GATE_NOT_PASSED'); end if;
  elsif p_step_id='github_write' then
    if coalesce((p_evidence_payload->>'partial_write_detected')::boolean,true) is not false or coalesce(p_evidence_payload->>'commit_sha','')='' or jsonb_typeof(p_evidence_payload->'written_files')<>'array' or jsonb_array_length(p_evidence_payload->'written_files')=0 then return jsonb_build_object('outcome','BLOCKED','code','BLOCKED_GITHUB_WRITE_NOT_CLEAN'); end if;
  elsif p_step_id='github_readback' then
    if p_evidence_payload->>'sha_match_status'<>'PASS' or jsonb_typeof(p_evidence_payload->'readback_files')<>'array' or jsonb_array_length(p_evidence_payload->'readback_files')=0 then return jsonb_build_object('outcome','BLOCKED','code','BLOCKED_GITHUB_READBACK_NOT_CLEAN'); end if;
  elsif p_step_id='contract_judge' then
    if coalesce((p_evidence_payload->>'required_steps_clean_pass')::boolean,false) is not true or p_evidence_payload->>'judge_result'<>'PASS' or jsonb_array_length(coalesce(p_evidence_payload->'missing_contracts','[]'::jsonb))>0 or jsonb_array_length(coalesce(p_evidence_payload->'missing_judges','[]'::jsonb))>0 or jsonb_array_length(coalesce(p_evidence_payload->'generic_critical_contracts','[]'::jsonb))>0 then return jsonb_build_object('outcome','BLOCKED','code','BLOCKED_CONTRACT_JUDGE_NOT_CLEAN'); end if;
  end if;
  -- Preserve the native judge's explicit findings; never synthesize assertions
  -- from the judge's pass_if catalogue. These are same-context native assertions,
  -- not independent semantic verification by PostgreSQL.
  if p_evidence_payload ?| array['server_assertions','server_hard_fails','trust_validation','derived_result','derived_by_judge'] then
    return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_CALLER_TRUST_FIELDS_FORBIDDEN','durable',false);
  end if;
  v_native_assertions:=coalesce(p_evidence_payload->'assertions_checked','[]'::jsonb);
  if jsonb_typeof(v_native_assertions) is distinct from 'array' then
    return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_NATIVE_ASSERTIONS_INVALID','durable',false);
  end if;
  if exists(select 1 from jsonb_array_elements(v_native_assertions) x
    where jsonb_typeof(x) is distinct from 'string' or nullif(btrim(x#>>'{}'),'') is null) then
    return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_NATIVE_ASSERTIONS_INVALID','durable',false);
  end if;
  foreach v_evidence_key in array array['hard_fails_checked','blocking_findings','return_to_worker_reasons'] loop
    if p_evidence_payload ? v_evidence_key then
      if jsonb_typeof(p_evidence_payload->v_evidence_key) is distinct from 'array' then
        return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_NATIVE_FINDINGS_INVALID','durable',false);
      end if;
      if jsonb_array_length(p_evidence_payload->v_evidence_key)>0 then
        return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_NATIVE_FINDINGS_NOT_CLEAN','durable',false);
      end if;
    end if;
  end loop;
  select * into v_judge from public.lf_operation_judges
    where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status='ACTIVE_ENFORCEMENT';
  if not found then
    return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_NOT_EXACT','durable',false);
  end if;
  -- Profile's enriched semantic contracts use pass_minimum; the generic core
  -- handles the boolean/array pass_if shape. Missing native evidence must return,
  -- not become an implicit PASS when the normalized pass_if array is empty.
  if jsonb_typeof(v_judge.pass_if->'pass_minimum')='array' then
    if not (v_native_assertions @> (v_judge.pass_if->'pass_minimum')) then
      return jsonb_build_object('outcome','RETURN_TO_ROUTER','code','PROFILE_CREATION_NATIVE_PASS_MINIMUM_INCOMPLETE','durable',false);
    end if;
  end if;
  -- Step 170: exact coverage and evidence binding against the existing ledger.
  -- Native findings remain semantic review, not independent SQL judgement.
  if p_step_id='step_depth_validation' then
    v_depth_evidence:=p_evidence_payload->'step_has_depth_evidence_payload';
    if jsonb_typeof(v_depth_evidence) is distinct from 'object'
       or v_depth_evidence->>'execution_id' is distinct from p_execution_id
       or v_depth_evidence->>'review_mode' is distinct from 'NATIVE_SAME_CONTEXT'
       or jsonb_typeof(v_depth_evidence->'steps') is distinct from 'array' then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','STEP_DEPTH_MATRIX_INVALID','retry_allowed',true);
    end if;
    with expected as (
      select s.step_id,c.purpose,e.evidence_ref,e.evidence_payload,b.required_evidence_keys
      from public.lf_operation_steps s
      left join public.lf_operation_step_contracts c on c.operation_code=s.operation_code and c.step_id=s.step_id and c.status='ACTIVE'
      left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_id=s.step_id and b.status='ACTIVE_ENFORCEMENT'
      left join public.lf_operation_execution_steps e on e.execution_id=p_execution_id and e.step_id=s.step_id and e.status='STEP_CLEAN_PASS'
      where s.operation_code='CREACION_PERFIL_LF' and s.active and s.required
        and coalesce(s.execution_order,0)<v_step.execution_order
    ), supplied as (
      select x from jsonb_array_elements(v_depth_evidence->'steps') x
    )
    select (
      (select count(*) from expected)>0
      and (select count(*) from expected)=(select count(*) from supplied)
      and (select count(distinct x->>'step_id') from supplied)=(select count(*) from supplied)
      and (select count(distinct lower(btrim(x->>'finding'))) from supplied)=(select count(*) from supplied)
      and not exists (
        select 1 from expected e left join supplied a on a.x->>'step_id'=e.step_id
        where a.x is null or jsonb_typeof(a.x) is distinct from 'object'
          or nullif(btrim(e.purpose),'') is null or a.x->>'purpose' is distinct from e.purpose
          or nullif(btrim(e.evidence_ref),'') is null or a.x->>'evidence_ref' is distinct from e.evidence_ref
          or jsonb_typeof(e.evidence_payload) is distinct from 'object'
          or a.x->>'payload_sha256' is distinct from encode(extensions.digest(convert_to(e.evidence_payload::text,'UTF8'),'sha256'),'hex')
          or jsonb_typeof(e.required_evidence_keys) is distinct from 'array'
          or exists (select 1 from jsonb_array_elements_text(e.required_evidence_keys) k where not(e.evidence_payload ? k)
             or e.evidence_payload->k='null'::jsonb or (jsonb_typeof(e.evidence_payload->k)='string' and btrim(e.evidence_payload->>k)=''))
          or jsonb_typeof(a.x->'anchor_path') is distinct from 'array'
          or jsonb_array_length(case when jsonb_typeof(a.x->'anchor_path')='array' then a.x->'anchor_path' else '[]'::jsonb end)=0
          or not (e.required_evidence_keys ? (a.x#>>'{anchor_path,0}'))
          or a.x#>>'{anchor_path,0}' in ('step_result','blocking_codes','status','mini_judge_result','assertions_checked')
          or exists(select 1 from jsonb_array_elements(case when jsonb_typeof(a.x->'anchor_path')='array' then a.x->'anchor_path' else '[]'::jsonb end) p where jsonb_typeof(p) is distinct from 'string' or btrim(p#>>'{}')='')
          or jsonb_typeof(a.x->'observed') not in ('string','number','object','array')
          or a.x->'observed' is null or a.x->'observed' in ('{}'::jsonb,'[]'::jsonb,'""'::jsonb)
          or (jsonb_typeof(a.x->'observed')='string' and btrim(a.x->>'observed')='')
          or a.x->'observed' is distinct from (e.evidence_payload #> array(select jsonb_array_elements_text(case when jsonb_typeof(a.x->'anchor_path')='array' then a.x->'anchor_path' else '[]'::jsonb end)))
          or jsonb_typeof(a.x->'finding') is distinct from 'string'
          or length(btrim(a.x->>'finding'))<20
          or lower(btrim(a.x->>'finding')) ~ '^(pass|ok|valid|verified|evidence present|evidencia presente|aprobado|verificado)[ .!]*$'
      )
    ) is true into v_depth_valid;
    if v_depth_valid is distinct from true then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','STEP_DEPTH_MATRIX_NOT_BOUND_OR_INCOMPLETE','retry_allowed',true);
    end if;
  end if;
  -- Step 180: full coverage of the frozen pack, plus an explicit acceptance threshold.
  -- A ledger/blob binding is not independent semantic judgment of the findings.
  if p_step_id='pack_internal_depth_validation' then
    v_depth_evidence:=p_evidence_payload->'pack_items_have_depth_matrix';
    select evidence_payload->'design_complete' into v_depth_design
      from public.lf_operation_execution_steps where execution_id=p_execution_id
      and step_id='canonical_design' and status='STEP_CLEAN_PASS';
    if jsonb_typeof(v_depth_evidence) is distinct from 'object'
       or v_depth_evidence->>'execution_id' is distinct from p_execution_id
       or v_depth_evidence->>'review_mode' is distinct from 'NATIVE_SAME_CONTEXT'
       or coalesce(v_depth_design->>'candidate_tree','') !~ '^[0-9a-f]{40}$'
       or v_depth_evidence->>'candidate_revision' is distinct from v_depth_design->>'candidate_tree'
       or jsonb_typeof(v_depth_design->'files') is distinct from 'array'
       or jsonb_typeof(v_depth_evidence->'items') is distinct from 'array' then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PACK_DEPTH_MATRIX_INVALID','retry_allowed',true);
    end if;
    with expected as (select f from jsonb_array_elements(v_depth_design->'files') f),
    supplied as (select x from jsonb_array_elements(v_depth_evidence->'items') x)
    select (
      (select count(*) from expected)>0
      and (select count(distinct f->>'path') from expected)=(select count(*) from expected)
      and (select count(*) from expected)=(select count(*) from supplied)
      and (select count(distinct x->>'path') from supplied)=(select count(*) from supplied)
      and (select count(distinct lower(btrim(x->>'finding'))) from supplied)=(select count(*) from supplied)
      and not exists(
        select 1 from expected e left join supplied a on a.x->>'path'=e.f->>'path'
        where a.x is null or jsonb_typeof(a.x) is distinct from 'object'
          or coalesce(e.f->>'blob_sha','') !~ '^[0-9a-f]{40}$'
          or a.x->>'blob_sha' is distinct from e.f->>'blob_sha'
          or a.x->>'review_status' is distinct from 'DEPTH_READY'
          or jsonb_typeof(a.x->'criterion') is distinct from 'string' or length(btrim(a.x->>'criterion'))<12
          or jsonb_typeof(a.x->'locator') is distinct from 'string' or length(btrim(a.x->>'locator'))<2
          or jsonb_typeof(a.x->'observed') is distinct from 'string' or length(btrim(a.x->>'observed'))<12
          or jsonb_typeof(a.x->'finding') is distinct from 'string' or length(btrim(a.x->>'finding'))<20
          or lower(btrim(a.x->>'finding')) ~ '^(pass|ok|valid|verified|evidence present|evidencia presente|aprobado|verificado)[ .!]*$'
          or jsonb_typeof(a.x->'limitations') is distinct from 'array'
      )
    ) is true into v_depth_valid;
    if v_depth_valid is distinct from true then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PACK_DEPTH_MATRIX_NOT_BOUND_OR_WEAK','retry_allowed',true);
    end if;
    -- The general depth contract explicitly blocks a judge without thresholds.
    -- Verify the entire acceptance source blob rather than trusting a score claim.
    v_depth_matrix:=v_depth_evidence->'acceptance_source';
    if jsonb_typeof(v_depth_matrix) is distinct from 'object'
       or jsonb_typeof(v_depth_matrix->'content') is distinct from 'string'
       or not exists(select 1 from jsonb_array_elements(v_depth_design->'files') f
          where f->>'path'=v_depth_matrix->>'path'
          and (f->>'path'='judges/score_rubric.md' or
               (f->>'path'='judges/mini_judge.md' and not exists(
                 select 1 from jsonb_array_elements(v_depth_design->'files') q where q->>'path'='judges/score_rubric.md')))
          and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||octet_length(convert_to(v_depth_matrix->>'content','UTF8'))::text,'UTF8')||decode('00','hex')||convert_to(v_depth_matrix->>'content','UTF8'),'sha1'),'hex'))
       or nullif(btrim(v_depth_matrix->>'threshold_line'),'') is null
       or not (v_depth_matrix->>'threshold_line'=any(string_to_array(v_depth_matrix->>'content',chr(10)))) then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PACK_ACCEPTANCE_THRESHOLD_NOT_BOUND','retry_allowed',true);
    end if;
    v_depth_valid:=false;
    if v_depth_matrix->>'threshold_line' ~ '^PASS_MIN_SCORE: [0-9]+([.][0-9]+)?/[0-9]+([.][0-9]+)?$' then
      v_depth_valid:=split_part(substr(v_depth_matrix->>'threshold_line',17),'/',1)::numeric>0
        and split_part(substr(v_depth_matrix->>'threshold_line',17),'/',1)::numeric<=split_part(substr(v_depth_matrix->>'threshold_line',17),'/',2)::numeric;
    elsif v_depth_matrix->>'threshold_line' like 'PASS_VERDICTS: %' then
      begin
        v_gate:=substr(v_depth_matrix->>'threshold_line',16)::jsonb;
        if jsonb_typeof(v_gate)='array' then
          v_depth_valid:=jsonb_array_length(v_gate)>0 and not exists(select 1 from jsonb_array_elements(v_gate) x where jsonb_typeof(x) is distinct from 'string' or nullif(btrim(x#>>'{}'),'') is null or upper(btrim(x#>>'{}')) ~ '(FAIL|BLOCK|RETURN|REJECT)');
        end if;
      exception when invalid_text_representation then v_depth_valid:=false;
      end;
    end if;
    if v_depth_valid is distinct from true then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PACK_ACCEPTANCE_THRESHOLD_INVALID','retry_allowed',true);
    end if;
  end if;
  -- Reject generic depth assertions and bind evidence to the frozen candidate.
  if p_step_id in ('evals_depth_validation','judge_depth_validation') then
    select evidence_payload->'design_complete' into v_depth_design
      from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='canonical_design' and status='STEP_CLEAN_PASS';
    if p_step_id='evals_depth_validation' then
      v_depth_evidence:=p_evidence_payload->'evals_are_executable_with_expected_result';
      begin
        v_depth_matrix:=(v_depth_evidence->>'matrix_content')::jsonb;
      exception when invalid_text_representation then
        return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','EVAL_MATRIX_JSON_INVALID','retry_allowed',true);
      end;
      select (((jsonb_typeof(e)='object' and coalesce(d->>'candidate_tree',d->>'candidate_hash',d->>'candidate_head','') ~ '^[0-9a-f]{40}([0-9a-f]{24})?$' and e->>'candidate_revision'=coalesce(d->>'candidate_tree',d->>'candidate_hash',d->>'candidate_head'))
 and (jsonb_typeof(e->'matrix_content')='string' and btrim(e->>'matrix_content')<>'' and exists(select 1 from jsonb_array_elements((case when jsonb_typeof(d->'files')='array' then d->'files' else '[]'::jsonb end)) f where f->>'path'=e->>'matrix_path' and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||octet_length(convert_to(e->>'matrix_content','UTF8'))::text,'UTF8')||decode('00','hex')||convert_to(e->>'matrix_content','UTF8'),'sha1'),'hex')))
 and jsonb_typeof(m->'cases')='array' and jsonb_array_length((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end))>0
 and jsonb_typeof(e->'case_results')='array'
 and jsonb_array_length((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end))=jsonb_array_length((case when jsonb_typeof(e->'case_results')='array' then e->'case_results' else '[]'::jsonb end))
 and (select count(distinct c->>'id') from jsonb_array_elements((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end)) c)=jsonb_array_length((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end))
 and (select count(distinct r->>'id') from jsonb_array_elements((case when jsonb_typeof(e->'case_results')='array' then e->'case_results' else '[]'::jsonb end)) r)=jsonb_array_length((case when jsonb_typeof(e->'case_results')='array' then e->'case_results' else '[]'::jsonb end))
 and not exists(select 1 from jsonb_array_elements((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end)) c
   where jsonb_typeof(c)<>'object' or coalesce(btrim(c->>'id'),'')='' or coalesce(btrim(c->>'fixture'),'')='' or coalesce(btrim(c->>'expected_status'),'')=''
   or jsonb_typeof(c->'assertions') is distinct from 'array' or jsonb_array_length((case when jsonb_typeof(c->'assertions')='array' then c->'assertions' else '[]'::jsonb end))=0
   or not exists(select 1 from jsonb_array_elements((case when jsonb_typeof(e->'case_results')='array' then e->'case_results' else '[]'::jsonb end)) r
     where r->>'id'=c->>'id' and r->>'fixture'=c->>'fixture' and r->>'expected_status'=c->>'expected_status'
       and r->>'observed_status'=c->>'expected_status' and coalesce(btrim(r->>'run_ref'),'')<>''
       and jsonb_typeof(r->'raw_output')='object' and r->'raw_output'<>'{}'::jsonb
       and r#>>'{raw_output,status}'=r->>'observed_status'
       and jsonb_typeof(r#>'{raw_output,assertions_checked}')='array'
       and (r#>'{raw_output,assertions_checked}') @> (c->'assertions')
       and r->>'raw_sha256'=encode(extensions.digest(convert_to((r->'raw_output')::text,'UTF8'),'sha256'),'hex')
   )
 )
 and (jsonb_typeof(d->'planned_eval_cases') is distinct from 'array' or
   (jsonb_array_length((case when jsonb_typeof(d->'planned_eval_cases')='array' then d->'planned_eval_cases' else '[]'::jsonb end))=jsonb_array_length((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end)) and not exists(
      select 1 from jsonb_array_elements((case when jsonb_typeof(d->'planned_eval_cases')='array' then d->'planned_eval_cases' else '[]'::jsonb end)) p where not exists(
      select 1 from jsonb_array_elements((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end)) c where c->>'id'=p->>'id' and c->>'fixture'=p->>'fixture' and c->>'expected_status'=p->>'expected_status'
   ))))
)) is true into v_depth_valid
      from (select v_depth_design d,v_depth_evidence e,v_depth_matrix m) evidence;
    else
      v_depth_evidence:=p_evidence_payload->'judges_have_fail_if_thresholds_and_overrides';
      select (((jsonb_typeof(e)='object' and coalesce(d->>'candidate_tree',d->>'candidate_hash',d->>'candidate_head','') ~ '^[0-9a-f]{40}([0-9a-f]{24})?$' and e->>'candidate_revision'=coalesce(d->>'candidate_tree',d->>'candidate_hash',d->>'candidate_head')) and (jsonb_typeof(e->'rubric_content')='string' and btrim(e->>'rubric_content')<>'' and exists(select 1 from jsonb_array_elements((case when jsonb_typeof(d->'files')='array' then d->'files' else '[]'::jsonb end)) f where f->>'path'=e->>'rubric_path' and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||octet_length(convert_to(e->>'rubric_content','UTF8'))::text,'UTF8')||decode('00','hex')||convert_to(e->>'rubric_content','UTF8'),'sha1'),'hex'))) and (jsonb_typeof(e->'mini_judge_content')='string' and btrim(e->>'mini_judge_content')<>'' and exists(select 1 from jsonb_array_elements((case when jsonb_typeof(d->'files')='array' then d->'files' else '[]'::jsonb end)) f where f->>'path'=e->>'mini_judge_path' and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||octet_length(convert_to(e->>'mini_judge_content','UTF8'))::text,'UTF8')||decode('00','hex')||convert_to(e->>'mini_judge_content','UTF8'),'sha1'),'hex'))) and jsonb_typeof(e->'quality_threshold')='object' and ((case when e->'quality_threshold'->>'kind'='NUMERIC' and jsonb_typeof(e->'quality_threshold'->'pass_min')='number' and jsonb_typeof(e->'quality_threshold'->'scale_max')='number' then
 (e->'quality_threshold'->>'pass_min')::numeric>0 and (e->'quality_threshold'->>'scale_max')::numeric>=(e->'quality_threshold'->>'pass_min')::numeric
 and ('PASS_MIN_SCORE: '||(e->'quality_threshold'->>'pass_min')||'/'||(e->'quality_threshold'->>'scale_max'))=any(string_to_array(e->>'rubric_content',chr(10)))
 else false end) or (e->'quality_threshold'->>'kind'='VERDICT_SET' and jsonb_typeof(e->'quality_threshold'->'accepted_verdicts')='array'
 and jsonb_array_length((case when jsonb_typeof(e->'quality_threshold'->'accepted_verdicts')='array' then e->'quality_threshold'->'accepted_verdicts' else '[]'::jsonb end))>0
 and not exists(select 1 from jsonb_array_elements((case when jsonb_typeof(e->'quality_threshold'->'accepted_verdicts')='array' then e->'quality_threshold'->'accepted_verdicts' else '[]'::jsonb end)) x where jsonb_typeof(x)<>'string' or btrim(x#>>'{}')='' or upper(x#>>'{}') in ('FAIL','BLOCK','BLOCKED','RETURN','RETURN_TO_WORKER_FOR_SELF_REPAIR'))
 and ('PASS_VERDICTS: '||(e->'quality_threshold'->'accepted_verdicts')::text)=any(string_to_array(e->>'rubric_content',chr(10))))) and (jsonb_typeof(e->'fail_if')='array' and jsonb_array_length((case when jsonb_typeof(e->'fail_if')='array' then e->'fail_if' else '[]'::jsonb end))>0 and not exists(select 1 from jsonb_array_elements((case when jsonb_typeof(e->'fail_if')='array' then e->'fail_if' else '[]'::jsonb end)) x where jsonb_typeof(x)<>'string' or coalesce(btrim(x#>>'{}'),'')='' or (strpos(e->>'rubric_content',x#>>'{}')=0 and strpos(e->>'mini_judge_content',x#>>'{}')=0))) and (jsonb_typeof(e->'blocking_overrides')='array' and jsonb_array_length((case when jsonb_typeof(e->'blocking_overrides')='array' then e->'blocking_overrides' else '[]'::jsonb end))>0 and not exists(select 1 from jsonb_array_elements((case when jsonb_typeof(e->'blocking_overrides')='array' then e->'blocking_overrides' else '[]'::jsonb end)) x where jsonb_typeof(x)<>'string' or coalesce(btrim(x#>>'{}'),'')='' or (strpos(e->>'rubric_content',x#>>'{}')=0 and strpos(e->>'mini_judge_content',x#>>'{}')=0))))) is true into v_depth_valid
      from (select v_depth_design d,v_depth_evidence e) evidence;
    end if;
    if v_depth_valid is distinct from true then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PROFILE_DEPTH_EVIDENCE_NOT_BOUND_OR_INCOMPLETE','retry_allowed',true);
    end if;
  end if;

  -- Steps 40/50/60 share the documentary revision selected at step 40.
  -- Live registry and enforcement remain separate from documentary Git source.
  if v_contract.pass_condition ? 'source_snapshot_v1'
     and p_step_id in ('repo_matrix_read','contract_read','repo_inventory_full') then
    declare
      matrix jsonb; observed jsonb; prior jsonb; ref text; pinned text; commit_ref text;
      base_prefix text:='github://'||v_execution.target_repo||'@';
      source_path text; ctx jsonb;
    begin
      if p_step_id='repo_matrix_read' then
        matrix:=p_evidence_payload->'matriz_repos_lf_yaml_read';
      else
        select evidence_payload into prior from public.lf_operation_execution_steps
         where execution_id=p_execution_id and step_id='repo_matrix_read' and status='STEP_CLEAN_PASS';
        matrix:=prior->'matriz_repos_lf_yaml_read';
      end if;
      ref:=matrix->>'github_matrix_ref';
      source_path:='gobernanza/repositorios/matriz_repos_lf.yaml';
      pinned:=substring(ref from length(base_prefix)+1 for 40);
      if jsonb_typeof(matrix) is distinct from 'object'
         or matrix->>'repo' is distinct from v_execution.target_repo
         or coalesce(pinned,'') !~ '^[0-9a-f]{40}$'
         or ref is distinct from base_prefix||pinned||'/'||source_path
         or coalesce(matrix->>'github_blob_sha','') !~ '^[0-9a-f]{40}$'
      then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_BASELINE_SOURCE_UNRESOLVED','retry_allowed',true,'durable',false); end if;
      if p_step_id='contract_read' then
        observed:=p_evidence_payload->'contrato_perfil_lf_yaml_read';
        source_path:='gobernanza/contratos/contrato_perfil_lf.yaml';
        if jsonb_typeof(observed) is distinct from 'object'
           or observed->>'github_contract_ref' is distinct from base_prefix||pinned||'/'||source_path
           or coalesce(observed->>'github_blob_sha','') !~ '^[0-9a-f]{40}$'
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_BASELINE_CONTRACT_REVISION_MISMATCH','retry_allowed',true,'durable',false); end if;
      elsif p_step_id='repo_inventory_full' then
        observed:=p_evidence_payload->'repo_inventory_operational_report';
        if jsonb_typeof(observed) is distinct from 'object'
           or observed->>'current_main_sha' is distinct from pinned
           or observed->'tree_truncated' is distinct from 'false'::jsonb
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_BASELINE_INVENTORY_REVISION_MISMATCH','retry_allowed',true,'durable',false); end if;
      end if;
      ctx:=jsonb_build_object('schema_version','LF_CREATOR_BASELINE_SOURCE_V1','execution_id',p_execution_id,
        'step_id',p_step_id,'repository',v_execution.target_repo,'commit_sha',pinned,
        'mode',v_contract.pass_condition#>>'{source_snapshot_v1,mode}');
      p_evidence_payload:=p_evidence_payload||jsonb_build_object('baseline_source',ctx);
    end;
  end if;

  -- The canonical step contract selects the source consumer. Bind all new
  -- receipts to the actual frozen Step150 identity, not a moving branch.
  if v_contract.pass_condition ? 'source_snapshot_v1' and v_step.execution_order>=150 then
    declare
      sp jsonb:=v_contract.pass_condition->'source_snapshot_v1';
      d jsonb; src jsonb; inv jsonb; ctx jsonb; supplied jsonb;
      refs jsonb; core jsonb; p text;
    begin
      if p_step_id='canonical_design' then d:=p_evidence_payload->'design_complete';
      else select evidence_payload->'design_complete' into d
        from public.lf_operation_execution_steps where execution_id=p_execution_id
          and step_id='canonical_design' and status='STEP_CLEAN_PASS'; end if;
      src:=d->'candidate_source_ref'; inv:=d->'files';
      if jsonb_typeof(src) is distinct from 'object'
        or src->>'repository' is distinct from v_execution.target_repo
        or src->>'target_path' is distinct from v_execution.target_path
        or d->>'package_root' is distinct from src->>'target_path'
        or d->>'candidate_tree' is distinct from src->>'candidate_tree'
        or coalesce(src->>'candidate_tree','') !~ '^[0-9a-f]{40}$'
        or coalesce(src->>'commit_sha','') !~ '^[0-9a-f]{40}$'
        or jsonb_typeof(inv) is distinct from 'array'
        or jsonb_array_length(case when jsonb_typeof(inv)='array' then inv else '[]'::jsonb end)=0
        or exists(select 1 from jsonb_array_elements(case when jsonb_typeof(inv)='array' then inv else '[]'::jsonb end) f
           where jsonb_typeof(f) is distinct from 'object'
           or coalesce(f->>'path','')='' or f->>'path' ~ '(^/|(^|/)\\.\\.?(/|$)|(^|/)\\.git(/|$))'
           or coalesce(f->>'blob_sha','') !~ '^[0-9a-f]{40}$')
        or (select count(distinct f->>'path') from jsonb_array_elements(case when jsonb_typeof(inv)='array' then inv else '[]'::jsonb end) f)<>jsonb_array_length(case when jsonb_typeof(inv)='array' then inv else '[]'::jsonb end)
        or (v_execution.manifest#>>'{creator_continuity_binding,candidate_tree}' is not null
            and v_execution.manifest#>>'{creator_continuity_binding,candidate_tree}' is distinct from src->>'candidate_tree')
      then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_SOURCE_STALE_OR_INVALID',
        'repair_reason','REQUEST_EXISTING_GOVERNED_REBIND_OR_SUCCESSOR','retry_allowed',false,'durable',false); end if;
      ctx:=jsonb_build_object('schema_version','LF_CREATOR_STEP_SOURCE_V1','step_id',p_step_id,
        'execution_id',p_execution_id,'repository',src->>'repository','target_path',src->>'target_path',
        'candidate_tree',src->>'candidate_tree','commit_sha',src->>'commit_sha','mode',sp->>'mode');
      supplied:=p_evidence_payload->'snapshot_source';
      -- The canonical source identity is server-derived. Optional explicit
      -- source references may cover ANY files. Preserve original evidence
      -- requirements and judge criteria; do not require a new folder matrix.
      if supplied is not null then
        if jsonb_typeof(supplied) is distinct from 'object'
           or supplied-'source_refs' is distinct from ctx
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_SOURCE_STALE_OR_INVALID','retry_allowed',true,'durable',false); end if;
        if supplied ? 'source_refs' then
          refs:=supplied->'source_refs';
          if jsonb_typeof(refs) is distinct from 'array'
            or (select count(distinct x->>'path') from jsonb_array_elements(case when jsonb_typeof(refs)='array' then refs else '[]'::jsonb end) x)<>jsonb_array_length(case when jsonb_typeof(refs)='array' then refs else '[]'::jsonb end)
            or exists(select 1 from jsonb_array_elements(case when jsonb_typeof(refs)='array' then refs else '[]'::jsonb end) x
               where jsonb_typeof(x) is distinct from 'object' or not exists(select 1 from jsonb_array_elements(inv) f
                 where f->>'path'=x->>'path' and f->>'blob_sha'=x->>'blob_sha'))
          then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_STEP_SOURCE_STALE','retry_allowed',true,'durable',false); end if;
          ctx:=ctx||jsonb_build_object('source_refs',refs);
        end if;
      end if;
      if sp->>'mode'='FROZEN_INVENTORY_AND_CORE' then
        core:=p_evidence_payload->'snapshot_core';
        if jsonb_typeof(core) is distinct from 'object' then
          return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_CORE_REQUIRED','retry_allowed',true,'durable',false); end if;
        foreach p in array array['manifest.json','schemas/output.schema.json'] loop
          if jsonb_typeof(core->p) is distinct from 'string' or not exists(
            select 1 from jsonb_array_elements(inv) f where f->>'path'=p and f->>'blob_sha'=
            encode(extensions.digest(convert_to('blob '||octet_length(convert_to(core->>p,'UTF8'))::text,'UTF8')||
            decode('00','hex')||convert_to(core->>p,'UTF8'),'sha1'),'hex'))
          then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_CORE_BLOB_MISMATCH','path',p,'retry_allowed',true,'durable',false); end if;
        end loop;
        if jsonb_typeof(p_evidence_payload->'required_files') is distinct from 'array'
           or jsonb_typeof(p_evidence_payload->'selected_optional_files') is distinct from 'array' then
          return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_PACK_INVENTORY_REQUIRED','retry_allowed',true,'durable',false); end if;
        refs:=(p_evidence_payload->'required_files')||(p_evidence_payload->'selected_optional_files');
        if exists(select 1 from jsonb_array_elements(refs) x where not exists(
             select 1 from jsonb_array_elements(inv) f
             where f->>'path'=coalesce(x->>'path',x#>>'{}')
               and (jsonb_typeof(x)='string' or f->>'blob_sha'=x->>'blob_sha')))
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_PACK_INVENTORY_MISMATCH','retry_allowed',true,'durable',false); end if;
      end if;
      if sp->>'mode' in ('AUTHORIZED_WRITE_FROM_SNAPSHOT','INDEPENDENT_POSTWRITE_READBACK') then
        refs:=case when p_step_id='github_write' then p_evidence_payload->'written_files' else p_evidence_payload->'readback_files' end;
        if jsonb_typeof(refs) is distinct from 'array'
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_PUBLICATION_INVENTORY_MISMATCH','durable',false); end if;
        if jsonb_array_length(refs)<>jsonb_array_length(inv)
          or (select count(distinct x->>'path') from jsonb_array_elements(refs) x)<>jsonb_array_length(inv)
          or exists(select 1 from jsonb_array_elements(inv) f where not exists(
            select 1 from jsonb_array_elements(refs) x where x->>'path'=(src->>'target_path')||'/'||(f->>'path')
              and x->>'file_sha'=f->>'blob_sha'))
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_PUBLICATION_INVENTORY_MISMATCH','durable',false); end if;
      end if;
      p_evidence_payload:=p_evidence_payload||jsonb_build_object('snapshot_source',ctx);
    end;
  end if;

  -- Nine Creator mini-judges: server-derived facts, exact existing evidence,
  -- native findings explicitly not independent. Do not promote caller flags.
  if p_step_id in ('completeness','compatibility','rubric','sandbox','manifest','rule_trace',
                   'partial_scope_guard','evidence_log','report_output') then
    declare
      d jsonb; src jsonb; q jsonb; inv jsonb; pack160 jsonb; m jsonb; s jsonb;
      prior jsonb; threshold jsonb; tasks jsonb; plan_rows jsonb; refs jsonb;
      needed text[]; reason text; assertion text; score numeric; max_score numeric;
      gate_key text;
    begin
      gate_key:=case p_step_id
        when 'completeness' then 'output_completeness'
        when 'compatibility' then 'compatibility_checked'
        when 'rubric' then 'rubric_result'
        when 'sandbox' then 'sandbox_result'
        when 'manifest' then 'manifest_present'
        when 'rule_trace' then 'trace_present'
        when 'partial_scope_guard' then 'no_partial_scope_bypass_or_blocked_scope_bypass_attempt'
        when 'evidence_log' then 'lf_eventos_if_available_and_no_scope_bypass'
        when 'report_output' then 'act0046_report_or_execution_summary_with_scope_bypass_status' end;
      q:=p_evidence_payload->gate_key;
      select evidence_payload->'design_complete' into d from public.lf_operation_execution_steps
        where execution_id=p_execution_id and step_id='canonical_design' and status='STEP_CLEAN_PASS';
      src:=d->'candidate_source_ref'; inv:=d->'files';
      if jsonb_typeof(q) is distinct from 'object' or jsonb_typeof(src) is distinct from 'object'
         or jsonb_typeof(inv) is distinct from 'array' or jsonb_array_length(inv)=0
         or src->>'repository' is distinct from v_execution.target_repo
         or src->>'target_path' is distinct from v_execution.target_path
         or coalesce(src->>'candidate_tree','') !~ '^[0-9a-f]{40}$'
         or coalesce(src->>'commit_sha','') !~ '^[0-9a-f]{40}$'
         or q->>'candidate_tree' is distinct from src->>'candidate_tree'
         or q->>'commit_sha' is distinct from src->>'commit_sha'
         or d->>'candidate_tree' is distinct from src->>'candidate_tree'
         or (select count(distinct f->>'path') from jsonb_array_elements(inv) f)<>jsonb_array_length(inv)
         or exists(select 1 from jsonb_array_elements(inv) f where coalesce(f->>'path','')=''
                   or coalesce(f->>'blob_sha','') !~ '^[0-9a-f]{40}$')
      then reason:='PHASE4_CANDIDATE_BINDING_INVALID';
      elsif p_step_id in ('completeness','manifest') then
        -- Exact manifest bytes, canonical required/selected file inventory and
        -- actual output schema. A declared count or true flag cannot pass.
        if jsonb_typeof(q->'manifest_content') is distinct from 'string'
           or not exists(select 1 from jsonb_array_elements(inv) f where f->>'path'='manifest.json'
            and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
             octet_length(convert_to(q->>'manifest_content','UTF8'))::text,'UTF8')||decode('00','hex')||
             convert_to(q->>'manifest_content','UTF8'),'sha1'),'hex'))
        then reason:='PHASE4_MANIFEST_BLOB_MISMATCH';
        else
          m:=(q->>'manifest_content')::jsonb;
          select evidence_payload into pack160 from public.lf_operation_execution_steps
            where execution_id=p_execution_id and step_id='operational_evidence_pack_check' and status='STEP_CLEAN_PASS';
          if jsonb_typeof(m) is distinct from 'object' or jsonb_typeof(m->'required_files') is distinct from 'array'
             or jsonb_array_length(m->'required_files')=0 or
             (select count(distinct f#>>'{}') from jsonb_array_elements(m->'required_files') f)<>jsonb_array_length(m->'required_files')
             or exists(select 1 from jsonb_array_elements(m->'required_files') f where jsonb_typeof(f)<>'string'
                  or not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f#>>'{}')
                  or exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f#>>'{}'
                    and i->>'blob_sha'='e69de29bb2d1d6434b8b29ae775ad8c2e48c5391'))
             or m->>'operation' is distinct from 'CREACION_PERFIL_LF' or m->>'document_status' is distinct from 'CANDIDATO'
             or m->>'operational_status' is distinct from 'READ_ONLY' or m->>'runtime' is distinct from 'NO_HABILITADO'
             or m->>'automatic_impact' is distinct from 'BLOQUEADO' or nullif(btrim(m->>'profile_pack_id'),'') is null
             or q->>'profile_pack_id' is distinct from m->>'profile_pack_id'
             or not (m->'required_files' @> '["SKILL.md","README.md","contracts/main_contract.md","schemas/output.schema.json","judges/score_rubric.md","judges/mini_judge.md","evals/eval_matrix.json","handoffs/to_quality_pack.handoff.json","examples/good_output.json","examples/bad_output.json","manifest.json"]'::jsonb)
             or jsonb_typeof(pack160->'required_files') is distinct from 'array'
             or jsonb_typeof(pack160->'selected_optional_files') is distinct from 'array'
             or exists(select 1 from jsonb_array_elements(pack160->'required_files') f
                 where not (m->'required_files' ? coalesce(f->>'path',f#>>'{}'))
                    or not exists(select 1 from jsonb_array_elements(inv) i
                       where i->>'path'=coalesce(f->>'path',f#>>'{}')
                         and (jsonb_typeof(f)='string' or i->>'blob_sha'=f->>'blob_sha')))
             or exists(select 1 from jsonb_array_elements(pack160->'selected_optional_files') f
                 where not exists(select 1 from jsonb_array_elements(inv) i
                       where i->>'path'=coalesce(f->>'path',f#>>'{}')
                         and (jsonb_typeof(f)='string' or i->>'blob_sha'=f->>'blob_sha')))
          then reason:='PHASE4_MANIFEST_INVENTORY_OR_SCOPE_MISMATCH';
          elsif p_step_id='completeness' then
            if q->'required_files' is distinct from to_jsonb(jsonb_array_length(m->'required_files'))
               or q->'present_files' is distinct from to_jsonb(jsonb_array_length(inv))
               or jsonb_typeof(q->'schema_content') is distinct from 'string'
               or not exists(select 1 from jsonb_array_elements(inv) f where f->>'path'='schemas/output.schema.json'
                 and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
                  octet_length(convert_to(q->>'schema_content','UTF8'))::text,'UTF8')||decode('00','hex')||
                  convert_to(q->>'schema_content','UTF8'),'sha1'),'hex'))
            then reason:='PHASE4_COMPLETENESS_SCHEMA_OR_COUNT_MISMATCH';
            else
              s:=(q->>'schema_content')::jsonb;
              if s->>'type' is distinct from 'object' or s->'additionalProperties' is distinct from 'false'::jsonb
                 or jsonb_typeof(s->'required') is distinct from 'array' or jsonb_array_length(s->'required')=0
                 or jsonb_typeof(s->'properties') is distinct from 'object'
                 or q->'required_output_fields' is distinct from s->'required'
                 or exists(select 1 from jsonb_array_elements(s->'required') f
                      where jsonb_typeof(f)<>'string' or not (s->'properties' ? (f#>>'{}')))
              then reason:='PHASE4_COMPLETENESS_OUTPUT_FIELDS_MISMATCH';
              else assertion:='PHASE4_REQUIRED_FILES_AND_SCHEMA_BOUND'; end if;
            end if;
          elsif q->'file_count' is distinct from to_jsonb(jsonb_array_length(inv))
             or q->>'sha256' is distinct from encode(extensions.digest(convert_to(q->>'manifest_content','UTF8'),'sha256'),'hex')
             or q->>'runtime' is distinct from m->>'runtime' or q->>'automatic_impact' is distinct from m->>'automatic_impact'
          then reason:='PHASE4_MANIFEST_DIGEST_OR_COUNT_MISMATCH';
          else assertion:='PHASE4_MANIFEST_IDENTITY_AND_INVENTORY_BOUND'; end if;
        end if;
      elsif p_step_id in ('compatibility','rubric','rule_trace') then
        -- The remote checkpoint is an actual readback of same-context native
        -- findings, not a semantic attestation. Require all tasks for this
        -- gate, not a hand-selected subset or a generic PASS.
        if coalesce(q->>'native_plan_sha256','') !~ '^[0-9a-f]{64}$'
           or v_execution.checkpoint_payload->>'schema_version' is distinct from 'LF_CREATOR_PHASE4_DIAGNOSTIC_CHECKPOINT_V1'
           or v_execution.checkpoint_payload->>'execution_id' is distinct from p_execution_id
           or v_execution.checkpoint_payload->>'candidate_tree' is distinct from src->>'candidate_tree'
           or v_execution.checkpoint_payload->>'commit_sha' is distinct from src->>'commit_sha'
           or jsonb_typeof(q->'native_task_ids') is distinct from 'array' or jsonb_array_length(q->'native_task_ids')=0
           or jsonb_typeof(v_execution.checkpoint_payload #> array['plans',q->>'native_plan_sha256']) is distinct from 'array'
        then reason:='PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE';
        else
          plan_rows:=v_execution.checkpoint_payload #> array['plans',q->>'native_plan_sha256'];
          select coalesce(jsonb_agg(r order by r->>'task_id'),'[]'::jsonb) into tasks
            from jsonb_array_elements(plan_rows) b cross join lateral jsonb_array_elements(b->'rows') r
            where starts_with(r->>'task_id',p_step_id||'.');
          if jsonb_array_length(tasks)=0 or jsonb_array_length(tasks)<>jsonb_array_length(q->'native_task_ids')
             or (select count(distinct r->>'task_id') from jsonb_array_elements(tasks) r)<>jsonb_array_length(tasks)
             or exists(select 1 from jsonb_array_elements(tasks) r where not exists(
               select 1 from jsonb_array_elements(plan_rows) b cross join lateral jsonb_array_elements(
                 case when jsonb_typeof(b->'tasks')='array' then b->'tasks' else '[]'::jsonb end) t
               where t->>'task_id'=r->>'task_id' and t->>'gate'=p_step_id
                 and t->>'observation_sha256'=r->>'observation_sha256'
                 and length(btrim(coalesce(t->>'criterion','')))>=20
                 and jsonb_typeof(t->'source_refs')='array'
                 and jsonb_array_length(case when jsonb_typeof(t->'source_refs')='array' then t->'source_refs' else '[]'::jsonb end)>=2
                 and not exists(select 1 from jsonb_array_elements(
                   case when jsonb_typeof(t->'source_refs')='array' then t->'source_refs' else '[]'::jsonb end) f
                   where not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f->>'path' and i->>'blob_sha'=f->>'blob_sha'))))
             or (select count(distinct r#>>'{}') from jsonb_array_elements(q->'native_task_ids') r)<>jsonb_array_length(q->'native_task_ids')
             or exists(select 1 from jsonb_array_elements(tasks) r where
                not (q->'native_task_ids' ? (r->>'task_id')) or r->>'decision' is distinct from 'SUPPORTED'
                or coalesce(r->>'observation_sha256','') !~ '^[0-9a-f]{64}$' or length(btrim(coalesce(r->>'finding','')))<20)
          then reason:='PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED';
          elsif p_step_id='compatibility' then
            select evidence_payload into prior from public.lf_operation_execution_steps
               where execution_id=p_execution_id and step_id='destination_validate' and status='STEP_CLEAN_PASS';
            if q->>'repository' is distinct from prior->>'repo' or q->>'target_path' is distinct from prior->>'package_root'
               or q->>'template_code' is distinct from prior->>'template_code'
               or q->>'runtime' is distinct from 'NO_HABILITADO' or q->>'automatic_impact' is distinct from 'BLOQUEADO'
               or not (q->'native_task_ids' @> '["compatibility.authority","compatibility.contract","compatibility.consumer"]'::jsonb)
            then reason:='PHASE4_COMPATIBILITY_AUTHORITY_OR_COVERAGE_MISMATCH';
            else assertion:='PHASE4_DESTINATION_AND_NATIVE_COMPATIBILITY_BOUND'; end if;
          elsif p_step_id='rubric' then
            select evidence_payload #> '{judges_have_fail_if_thresholds_and_overrides,quality_threshold}' into threshold
              from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='judge_depth_validation' and status='STEP_CLEAN_PASS';
            if jsonb_typeof(threshold) is distinct from 'object' or q->'quality_threshold' is distinct from threshold
               or q->'critical_findings' is distinct from '[]'::jsonb
               or jsonb_typeof(q->'criterion_results') is distinct from 'array' or jsonb_array_length(q->'criterion_results')=0
               or jsonb_array_length(q->'criterion_results')<>jsonb_array_length(tasks)
               or (select count(distinct r->>'task_id') from jsonb_array_elements(q->'criterion_results') r)<>jsonb_array_length(tasks)
               or exists(select 1 from jsonb_array_elements(q->'criterion_results') r where
                    not (q->'native_task_ids' ? (r->>'task_id')) or r->>'verdict' is distinct from 'SUPPORTED')
            then reason:='PHASE4_RUBRIC_THRESHOLD_OR_CRITERIA_MISMATCH';
            elsif threshold->>'kind'='NUMERIC' then
              if exists(select 1 from jsonb_array_elements(q->'criterion_results') r
                 where jsonb_typeof(r->'score') is distinct from 'number' or jsonb_typeof(r->'scale_max') is distinct from 'number')
              then reason:='PHASE4_RUBRIC_NUMERIC_SCORE_REQUIRED';
              elsif exists(select 1 from jsonb_array_elements(q->'criterion_results') r
                 where (r->>'score')::numeric<0 or (r->>'scale_max')::numeric<=0 or (r->>'score')::numeric>(r->>'scale_max')::numeric)
              then reason:='PHASE4_RUBRIC_SCORE_RANGE_INVALID';
              else
                select sum((r->>'score')::numeric),sum((r->>'scale_max')::numeric) into score,max_score
                  from jsonb_array_elements(q->'criterion_results') r;
                if max_score is distinct from (threshold->>'scale_max')::numeric
                   or score<(threshold->>'pass_min')::numeric or q->'total' is distinct from to_jsonb(score)
                then reason:='PHASE4_RUBRIC_THRESHOLD_NOT_MET';
                else assertion:='PHASE4_RUBRIC_THRESHOLD_AND_SCORES_RECOMPUTED'; end if;
              end if;
            elsif threshold->>'kind'='VERDICT_SET' and jsonb_typeof(threshold->'accepted_verdicts')='array'
               and (threshold->'accepted_verdicts' ? (q->>'verdict')) then
              assertion:='PHASE4_RUBRIC_ACCEPTED_VERDICT_AND_FINDINGS_BOUND';
            else reason:='PHASE4_RUBRIC_VERDICT_NOT_ACCEPTED'; end if;
          else
            select evidence_payload->'research_to_rules_matrix_present' into prior
              from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='research_to_rules_matrix' and status='STEP_CLEAN_PASS';
            if q->>'research_source_blob' is distinct from prior->>'source_blob'
               or nullif(btrim(prior->>'source_text'),'') is null
               or not exists(select 1 from jsonb_array_elements(inv) f where f->>'blob_sha'=prior->>'source_blob'
                  and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
                  octet_length(convert_to(prior->>'source_text','UTF8'))::text,'UTF8')||decode('00','hex')||
                  convert_to(prior->>'source_text','UTF8'),'sha1'),'hex'))
               or jsonb_typeof(q->'rules') is distinct from 'array' or jsonb_array_length(q->'rules')<>jsonb_array_length(tasks)
               or (select count(distinct r->>'task_id') from jsonb_array_elements(q->'rules') r)<>jsonb_array_length(tasks)
               or exists(select 1 from jsonb_array_elements(q->'rules') r where
                  not (q->'native_task_ids' ? (r->>'task_id')) or length(btrim(coalesce(r->>'source_excerpt','')))<12
                  or strpos(prior->>'source_text',r->>'source_excerpt')=0
                  or jsonb_typeof(r->'file_refs') is distinct from 'array'
                  or jsonb_array_length(case when jsonb_typeof(r->'file_refs')='array' then r->'file_refs' else '[]'::jsonb end)=0
                  or exists(select 1 from jsonb_array_elements(case when jsonb_typeof(r->'file_refs')='array' then r->'file_refs' else '[]'::jsonb end) f
                    where not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f->>'path' and i->>'blob_sha'=f->>'blob_sha')))
            then reason:='PHASE4_RULE_TRACE_SOURCE_OR_COVERAGE_MISMATCH';
            else assertion:='PHASE4_RULE_SOURCE_AND_FILE_REFS_BOUND'; end if;
          end if;
        end if;
      elsif p_step_id='sandbox' then
        -- Reuse actual exact-revision case results from step 200, not a
        -- planned test, a structural validator PASS, or another run.
        select evidence_payload->'evals_are_executable_with_expected_result' into prior from public.lf_operation_execution_steps
          where execution_id=p_execution_id and step_id='evals_depth_validation' and status='STEP_CLEAN_PASS';
        if prior->>'candidate_revision' is distinct from src->>'candidate_tree'
           or q->>'execution_mode' is distinct from 'REUSE_STEP200_OBSERVED_CASES'
           or q->>'evidence_ceiling' is distinct from 'NATIVE_SAME_CONTEXT_NOT_INDEPENDENT'
           or jsonb_typeof(prior->'case_results') is distinct from 'array' or jsonb_array_length(prior->'case_results')=0
           or jsonb_typeof(q->'case_refs') is distinct from 'array'
           or jsonb_array_length(q->'case_refs')<>jsonb_array_length(prior->'case_results')
           or (select count(distinct r->>'id') from jsonb_array_elements(q->'case_refs') r)<>jsonb_array_length(q->'case_refs')
           or exists(select 1 from jsonb_array_elements(prior->'case_results') p
               where not exists(select 1 from jsonb_array_elements(q->'case_refs') r
                 where r->>'id'=p->>'id' and r->>'run_ref'=p->>'run_ref' and r->>'raw_sha256'=p->>'raw_sha256'
                   and coalesce(r->>'run_ref','')<>'' and coalesce(r->>'raw_sha256','') ~ '^[0-9a-f]{64}$'
                   and p->>'observed_status'=p->>'expected_status'
                   and p->>'raw_sha256'=encode(extensions.digest(convert_to((p->'raw_output')::text,'UTF8'),'sha256'),'hex')))
        then reason:='PHASE4_SANDBOX_OBSERVED_CASES_NOT_BOUND';
        else assertion:='PHASE4_SANDBOX_OBSERVED_CASE_RECEIPTS_REUSED'; end if;
      elsif p_step_id='partial_scope_guard' then
        -- No caller flag can override the actual governed target and ledger.
        select evidence_payload into prior from public.lf_operation_execution_steps
          where execution_id=p_execution_id and step_id='destination_validate' and status='STEP_CLEAN_PASS';
        if q->>'scope' is distinct from 'PROFILE_PACK_ONLY'
           or q->>'target_path' is distinct from v_execution.target_path
           or prior->>'package_root' is distinct from v_execution.target_path
           or v_execution.target_path !~ '^profiles/[a-z0-9][a-z0-9_-]*$'
           or v_execution.manifest->'runtime_enabled' is distinct from 'false'::jsonb
           or v_execution.manifest->'production_authorized' is distinct from 'false'::jsonb
           or v_execution.manifest->'promotion_authorized' is distinct from 'false'::jsonb
           or exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
                        and e.step_id in ('github_write','github_readback') and e.status='STEP_CLEAN_PASS')
           or exists(select 1 from jsonb_array_elements(inv) f where f->>'path' ~ '(^|/)([.][.]?|[.]git)(/|$)' or f->>'path' ~ '^/')
        then reason:='PHASE4_SCOPE_OR_PREWRITE_EFFECT_MISMATCH';
        else assertion:='PHASE4_TARGET_SCOPE_AND_PREWRITE_LEDGER_BOUND'; end if;
      else
        -- Optional log/report steps, when executed, must point to actual
        -- ledger rows and exact payload digests, never an invented summary.
        needed:=case when p_step_id='evidence_log' then array['github_write','github_readback']
             else array['github_readback','contract_judge','close'] end;
        refs:=q->'receipt_refs';
        if q->>'claim_ceiling' is distinct from 'CANDIDATE_SOURCE_ONLY_NO_OFFICIALIZATION'
           or jsonb_typeof(refs) is distinct from 'array' or jsonb_array_length(refs)<>cardinality(needed)
           or (select count(distinct r->>'step_id') from jsonb_array_elements(refs) r)<>cardinality(needed)
           or exists(select 1 from unnest(needed) k where not exists(
             select 1 from public.lf_operation_execution_steps e join lateral jsonb_array_elements(refs) r
               on r->>'step_id'=e.step_id
             where e.execution_id=p_execution_id and e.step_id=k and e.status='STEP_CLEAN_PASS'
               and r->>'evidence_ref'=e.evidence_ref
               and r->>'payload_sha256'=encode(extensions.digest(convert_to(e.evidence_payload::text,'UTF8'),'sha256'),'hex')))
        then reason:='PHASE4_TERMINAL_LEDGER_RECEIPTS_NOT_BOUND';
        else assertion:=case when p_step_id='evidence_log' then 'PHASE4_EVIDENCE_LOG_LEDGER_BOUND'
                       else 'PHASE4_REPORT_CANDIDATE_CLOSURE_LEDGER_BOUND' end; end if;
      end if;
      if reason is not null or assertion is null then
        return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,
           'repair_reason',coalesce(reason,'PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED'),'retry_allowed',true,
           'durable',false);
      end if;
      -- The rubric has two legal branches; the same catalogue assertion is
      -- derived only after one of the concrete branch checks has passed.
      if p_step_id='rubric' then assertion:='PHASE4_RUBRIC_ACCEPTANCE_BOUND'; end if;
      -- Legacy registry generic flags are now derived only after the specific
      -- server checks. Preserve the exact specialist assertion in the ledger.
      v_native_assertions:=jsonb_build_array('pass_condition_met','step_contract_present',
             'generic_payload_rejected','required_evidence_keys_present',assertion);
    exception when data_exception then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,
          'repair_reason','PHASE4_EVIDENCE_SHAPE_INVALID','retry_allowed',true,'durable',false);
    end;
  end if;
  -- Delegate order, canonical judge result and persistence to the existing core.
  -- Preserve the existing profile-specific validator and its native evidence.
  v_trust:=jsonb_build_object('valid',true,'code','PROFILE_CREATION_SPECIFIC_CHECKS_VALIDATED',
    'details',jsonb_build_object('step_id',p_step_id,'execution_id',p_execution_id,
      'semantic_assertion_provenance','NATIVE_SAME_CONTEXT_ASSERTIONS_NOT_INDEPENDENT',
      'semantic_assertions_independently_verified',false),
    'server_assertions',v_native_assertions,'server_hard_fails','[]'::jsonb);
  if p_step_id='close' then
    if coalesce(v_execution.manifest->>'closure_allowed','')='false'
       or coalesce(v_execution.manifest->>'blocked_from_closure','')='true'
       or coalesce(v_execution.manifest->>'security_hold_continues','')='true'
       or coalesce(v_execution.manifest->>'mini_judge_verdict','')='PASS_WITH_RESTRICTIONS'
       or p_evidence_payload->>'no_officialization_claim' is distinct from 'true'
       or p_evidence_payload->>'siguiente_gate' is distinct from 'FORMALIZACION_Y_JUEZ_EXTERNO'
       or jsonb_typeof(p_evidence_payload->'open_blockers') is distinct from 'array' then
      return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_CLOSE_SCOPE_INVALID','durable',false);
    end if;
    if jsonb_array_length(p_evidence_payload->'open_blockers')<>0 then
      return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_CLOSE_SCOPE_INVALID','durable',false);
    end if;
  end if;
  v_result:=public.lf_record_operation_step_core_v1(
    p_execution_id,p_step_id,p_evidence_ref,p_evidence_payload,p_actor_execution_id,
    'CREACION_PERFIL_LF','PERFIL','ACTIVE','ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT',
    v_trust,false,'lf_record_creacion_perfil_step_v1'
  );
  if v_result->>'outcome' is distinct from 'STEP_RECORDED'
     or v_result->>'status' is distinct from v_binding.clean_result_value then
    return v_result;
  end if;
  if p_step_id='close' then
    update public.lf_operation_execution
      set manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('closure_allowed',true,'blocked_from_closure',false,'scope','GOVERNED_STEPS_1_39','next_gate','close'),
          updated_by_execution_id=p_actor_execution_id,updated_at=now()
      where execution_id=p_execution_id;
  end if;
  if p_step_id='close' then
    v_gate:=public.lf_creacion_perfil_lf_no_close_gate(p_execution_id);
    if v_gate->>'verdict'<>'PASS_CLEAN' then raise exception 'PROFILE_CLOSE_GATE_FAILED:%',v_gate::text; end if;
    update public.lf_operation_execution set status='CONTROLLED_READ_ONLY_PASS',manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('no_close_gate',v_gate,'next_gate','report_output'),updated_by_execution_id=p_actor_execution_id,updated_at=now() where execution_id=p_execution_id;
  end if;
  return v_result;
end;
$function$;
SET check_function_bodies=on;
REVOKE ALL ON FUNCTION public.lf_profile_continuity_qualification_read_v1(text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_profile_continuity_qualification_read_v1(text,text) TO service_role;
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(text) RETURNS jsonb LANGUAGE sql AS $$ SELECT jsonb_build_object('code',CASE WHEN $1='EXEC-DB-TRAIN-PR5519-20261208175200-R12345' THEN 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' ELSE 'INVALID' END) $$;
INSERT INTO public.lf_operation_registry(operation_code,applies_to_asset_type,status,lifecycle_state_code) VALUES ('CREACION_PERFIL_LF','PERFIL','ACTIVE','OP_OPERATIONAL');
INSERT INTO public.lf_operation_steps(operation_code,step_order,step_id,required,active,execution_order) VALUES
('CREACION_PERFIL_LF',1,'pin_probe',false,true,10),('CREACION_PERFIL_LF',2,'pin_probe_core',false,true,20);
INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,status,blocking_code,pass_condition)
VALUES('CREACION_PERFIL_LF','pin_probe',1,10,'ACTIVE','BLOCK_PROBE','{}'),('CREACION_PERFIL_LF','pin_probe_core',2,20,'ACTIVE','BLOCK_PROBE','{}');
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,judge_code,clean_result_value,blocked_result_value,return_result_value,required_evidence_keys,status)
SELECT operation_code,step_order,step_id,'J18-FIXTURE','STEP_CLEAN_PASS','STEP_BLOCKED','RETURN_TO_WORKER_FOR_SELF_REPAIR','[]','ACTIVE_ENFORCEMENT' FROM public.lf_operation_steps;
INSERT INTO public.lf_operation_judges(operation_code,judge_code,pass_if,fail_if,result_values,status)
VALUES('CREACION_PERFIL_LF','J18-FIXTURE','{"old_ok":true,"pass_minimum":["old_ok"]}','{}','["STEP_CLEAN_PASS","STEP_BLOCKED","RETURN_TO_WORKER_FOR_SELF_REPAIR"]','ACTIVE_ENFORCEMENT');
INSERT INTO public.lf_test_suites VALUES ('TEST-SUITE');
INSERT INTO public.lf_test_suite_cases VALUES ('TEST-SUITE','CASE',1);
INSERT INTO public.lf_test_requirement_bindings VALUES ('BIND','TEST-SUITE','ACTIVE',now() IS NOT NULL,now()-interval '1 day','OPERATION','CREACION_PERFIL_LF','{"type":"ALWAYS"}',NULL,'EXACT_REVISION',1,0,false);
CREATE FUNCTION public.fixture_qualify(runid text) RETURNS void LANGUAGE plpgsql AS $q$
DECLARE rev text:=public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF');
BEGIN
 INSERT INTO public.lf_test_suite_runs VALUES(runid,'TEST-SUITE','PASSED',jsonb_build_object('subject_type','OPERATION','subject_code','CREACION_PERFIL_LF','revision_sha256',rev,'suite_revision_sha256',public.lf_test_suite_revision_sha256_v1('TEST-SUITE')));
 INSERT INTO public.lf_qualification_receipts VALUES('OPERATION','CREACION_PERFIL_LF',rev,'QUALIFIED',NULL,now(),now(),public.lf_required_test_suite_fingerprint_v1('OPERATION','CREACION_PERFIL_LF'),NULL,ARRAY[runid]);
END $q$;
SELECT public.fixture_qualify('RUN-R1');
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES ('EXEC-DB-TRAIN-PR5519-20261208175200-R12345','ACTUALIZACION_DB_LF','MIGRATION','20261208175200_lf_profile_creator_execution_revision_pin_v1','cristhianlujan/claude-persona-lf-patch','supabase/migrations/20261208175200_lf_profile_creator_execution_revision_pin_v1.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":"5519","train_run_id":"12345"}'),
('EXEC-DB-TRAIN-PR1-20261207001509-R2','ACTUALIZACION_DB_LF','MIGRATION','20261207001509_lf_profile_creation_continuity_binding_v1','cristhianlujan/claude-persona-lf-patch','supabase/migrations/20261207001509_lf_profile_creation_continuity_binding_v1.sql','COMPLETED','{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"2","router_authority_receipt":{"execution_id":"EXEC-DB-TRAIN-PR1-20261207001509-R2","target_code":"20261207001509_lf_profile_creation_continuity_binding_v1","fingerprint_sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}');
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,created_by_execution_id,request_sha256,started_at,manifest)
SELECT 'PILOT-A','CREACION_PERFIL_LF','PERFIL','PERFIL-PROCESS-ARCHITECT-LF','cristhianlujan/claude-persona-lf-patch','profiles/process_architect','IN_PROGRESS','HISTORICAL-PARENT',repeat('a',64),now(),jsonb_build_object('production_authorized',false,'runtime_enabled',false,'promotion_authorized',false,'github_write_executed',false,'documentary_preflight',jsonb_build_object('candidate_source_tree_sha',repeat('a',40)),'creator_continuity_binding',jsonb_build_object('schema_version','LF_CREATOR_CONTINUITY_BINDING_V1','execution_id','PILOT-A','operation_code','CREACION_PERFIL_LF','target_code','PERFIL-PROCESS-ARCHITECT-LF','target_path','profiles/process_architect','repository','cristhianlujan/claude-persona-lf-patch','historical_parent_execution_id','HISTORICAL-PARENT','scope','PREWRITE_EVIDENCE_ONLY','caller_method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1','workflow_ref','cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main','github_write_allowed',false,'promotion_authorized',false,'production_authorized',false,'candidate_tree',repeat('a',40),'operation_revision_sha256',public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF'),'bound_by_execution_id','EXEC-DB-TRAIN-PR1-20261207001509-R2'));
CREATE TEMP TABLE fixture_before AS SELECT to_jsonb(e) AS execution_row,public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') AS r1 FROM public.lf_operation_execution e WHERE execution_id='PILOT-A';
CREATE TEMP TABLE fixture_ledger_before AS SELECT * FROM public.lf_operation_execution_steps;
COMMIT;
\i :migration
BEGIN;
DO $test$
DECLARE r1 text:=(SELECT f.r1 FROM fixture_before f); r2 text; result jsonb;
BEGIN
 IF (SELECT to_jsonb(e) FROM public.lf_operation_execution e WHERE execution_id='PILOT-A') IS DISTINCT FROM (SELECT execution_row FROM fixture_before)
 OR EXISTS((SELECT * FROM public.lf_operation_execution_steps EXCEPT SELECT * FROM fixture_ledger_before) UNION ALL (SELECT * FROM fixture_ledger_before EXCEPT SELECT * FROM public.lf_operation_execution_steps))
 THEN RAISE EXCEPTION 'LEGACY_EXECUTION_OR_LEDGER_CHANGED'; END IF;
 IF public.lf_creator_pinned_revision_read_v1('PILOT-A') IS DISTINCT FROM r1 OR public.lf_profile_continuity_qualification_read_v1('PILOT-A',r1) IS NOT TRUE THEN RAISE EXCEPTION 'R1_SEED_FAILED'; END IF;
 RAISE NOTICE 'PASS PIN_R1_AUTHENTICATED_SEED_NO_LEDGER_MUTATION';
 UPDATE public.lf_operation_judges SET pass_if='{"new_ok":true,"pass_minimum":["new_ok"]}' WHERE judge_code='J18-FIXTURE';
 r2:=public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF');
 IF r2=r1 OR public.lf_creator_pinned_revision_read_v1('PILOT-A') IS DISTINCT FROM r1 OR public.lf_profile_continuity_qualification_read_v1('PILOT-A',r1) IS NOT TRUE OR public.lf_profile_continuity_qualification_read_v1('PILOT-A',r2) IS TRUE THEN RAISE EXCEPTION 'HISTORICAL_CONTINUITY_FAILED'; END IF;
 BEGIN
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,request_sha256,manifest) VALUES('UNQUALIFIED','CREACION_PERFIL_LF','PERFIL','PERFIL-FIXTURE-LF','cristhianlujan/claude-persona-lf-patch','profiles/fixture','IN_PROGRESS',repeat('b',64),'{}');
 RAISE EXCEPTION 'UNQUALIFIED_INSERT_NOT_REJECTED';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'CREATOR_EXECUTION_REVISION_INVALID' THEN RAISE; END IF; END;
 PERFORM public.fixture_qualify('RUN-R2');
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,request_sha256,manifest) VALUES('PILOT-B','CREACION_PERFIL_LF','PERFIL','PERFIL-FIXTURE-LF','cristhianlujan/claude-persona-lf-patch','profiles/fixture','IN_PROGRESS',repeat('b',64),'{}');
 IF public.lf_creator_pinned_revision_read_v1('PILOT-B') IS DISTINCT FROM r2 OR public.lf_creator_pinned_revision_read_v1('PILOT-A') IS DISTINCT FROM r1 THEN RAISE EXCEPTION 'NEW_PIN_FAILED'; END IF;
 RAISE NOTICE 'PASS PIN_R1_CONTINUITY_R2_NEW_EXECUTION';
 result:=public.lf_record_creacion_perfil_step_v1('PILOT-A','pin_probe','fixture://old','{"assertions_checked":["old_ok"]}','PILOT-A');
 IF result->>'status' IS DISTINCT FROM 'STEP_CLEAN_PASS' THEN RAISE EXCEPTION 'CREATOR_R1_FAIL:%',result; END IF;
 result:=public.lf_record_creacion_perfil_step_v1('PILOT-B','pin_probe','fixture://old','{"assertions_checked":["old_ok"]}','PILOT-B');
 IF result->>'code' IS DISTINCT FROM 'PROFILE_CREATION_NATIVE_PASS_MINIMUM_INCOMPLETE' THEN RAISE EXCEPTION 'CREATOR_R2_OLD_NOT_REJECTED:%',result; END IF;
 result:=public.lf_record_creacion_perfil_step_v1('PILOT-B','pin_probe','fixture://new','{"assertions_checked":["new_ok"]}','PILOT-B');
 IF result->>'status' IS DISTINCT FROM 'STEP_CLEAN_PASS' THEN RAISE EXCEPTION 'CREATOR_R2_FAIL:%',result; END IF;
 RAISE NOTICE 'PASS REAL_CREATOR_RECORDER_R1_R2';
 result:=public.lf_record_operation_step_core_v1('PILOT-A','pin_probe_core','fixture://old','{}','PILOT-A','CREACION_PERFIL_LF','PERFIL','ACTIVE','ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT','{"valid":true,"server_assertions":["old_ok"],"server_hard_fails":[]}',false,'fixture');
 IF result->>'status' IS DISTINCT FROM 'STEP_CLEAN_PASS' THEN RAISE EXCEPTION 'CORE_R1_FAIL:%',result; END IF;
 result:=public.lf_record_operation_step_core_v1('PILOT-B','pin_probe_core','fixture://old','{}','PILOT-B','CREACION_PERFIL_LF','PERFIL','ACTIVE','ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT','{"valid":true,"server_assertions":["old_ok"],"server_hard_fails":[]}',false,'fixture');
 IF result->>'status' IS DISTINCT FROM 'RETURN_TO_WORKER_FOR_SELF_REPAIR' THEN RAISE EXCEPTION 'CORE_R2_OLD_NOT_REJECTED:%',result; END IF;
 result:=public.lf_record_operation_step_core_v1('PILOT-B','pin_probe_core','fixture://new','{}','PILOT-B','CREACION_PERFIL_LF','PERFIL','ACTIVE','ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT','{"valid":true,"server_assertions":["new_ok"],"server_hard_fails":[]}',false,'fixture');
 IF result->>'status' IS DISTINCT FROM 'STEP_CLEAN_PASS' THEN RAISE EXCEPTION 'CORE_R2_FAIL:%',result; END IF;
 RAISE NOTICE 'PASS REAL_CORE_RECORDER_R1_R2';
 BEGIN PERFORM public.lf_creator_pin_bind_v1('PILOT-A',r2,'NEW_EXECUTION'); RAISE EXCEPTION 'REPIN_NOT_REJECTED'; EXCEPTION WHEN OTHERS THEN IF SQLERRM NOT IN ('CREATOR_EXECUTION_REVISION_INVALID','CREATOR_EXECUTION_REPIN_FORBIDDEN') THEN RAISE; END IF; END;
 BEGIN UPDATE public.lf_creator_execution_revision_pin_v1 SET revision_sha256=r2 WHERE execution_id='PILOT-A'; RAISE EXCEPTION 'PIN_MUTABLE'; EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'CREATOR_REVISION_HISTORY_IMMUTABLE' THEN RAISE; END IF; END;
 BEGIN DELETE FROM public.lf_creator_revision_history_v1 WHERE revision_sha256=r1; RAISE EXCEPTION 'HISTORY_MUTABLE'; EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'CREATOR_REVISION_HISTORY_IMMUTABLE' THEN RAISE; END IF; END;
 IF has_table_privilege('service_role','public.lf_creator_revision_history_v1','INSERT') OR has_table_privilege('service_role','public.lf_creator_execution_revision_pin_v1','UPDATE') OR has_function_privilege('anon','public.lf_creator_pinned_revision_read_v1(text)','EXECUTE') OR has_function_privilege('authenticated','public.lf_creator_pinned_judges_v1(text)','EXECUTE') THEN RAISE EXCEPTION 'PIN_PRIVILEGE_LEAK'; END IF;
 UPDATE public.lf_operation_steps SET required=true WHERE step_id='pin_probe';
 IF public.lf_creator_pinned_revision_read_v1('PILOT-A') IS NOT NULL OR public.lf_creator_pinned_revision_read_v1('PILOT-B') IS NOT NULL THEN RAISE EXCEPTION 'STRUCTURE_DRIFT_NOT_BLOCKED'; END IF;
 UPDATE public.lf_operation_steps SET required=false WHERE step_id='pin_probe';
 UPDATE public.lf_qualification_receipts SET invalidated_at=now() WHERE revision_sha256=r1;
 IF public.lf_creator_pinned_revision_read_v1('PILOT-A') IS NOT NULL OR public.lf_creator_pinned_revision_read_v1('PILOT-B') IS DISTINCT FROM r2 THEN RAISE EXCEPTION 'REVOCATION_NOT_SCOPED'; END IF;
 UPDATE public.lf_qualification_receipts SET invalidated_at=NULL WHERE revision_sha256=r1;
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_id,step_order,status,evidence_payload) VALUES('PILOT-A','close',99,'STEP_CLEAN_PASS','{}');
 UPDATE public.lf_operation_execution SET status='CONTROLLED_READ_ONLY_PASS' WHERE execution_id='PILOT-A';
 IF public.lf_creator_pinned_revision_read_v1('PILOT-A') IS DISTINCT FROM r1 THEN RAISE EXCEPTION 'POST_CLOSE_PIN_LOST'; END IF;
 RAISE NOTICE 'PASS PIN_IMMUTABILITY_STRUCTURE_REVOCATION_POST_CLOSE_READ';
END $test$;
ROLLBACK;
\echo LF_CREATOR_REVISION_PIN_PG17_PASS
