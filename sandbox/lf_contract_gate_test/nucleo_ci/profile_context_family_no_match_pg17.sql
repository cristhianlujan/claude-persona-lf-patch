\set ON_ERROR_STOP on
-- DISPOSABLE PG17 DATABASE ONLY. Existing compiler port is a double for this
-- isolated branch test, not a substitute for integration of #6969 / #6996.
CREATE SCHEMA private;
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE TABLE public.lf_operation_execution(execution_id text primary key,operation_code text,target_type text,target_code text,status text,manifest jsonb);
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text,status text,evidence_payload jsonb,primary key(execution_id,step_id));
CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text,step_id text,status text,clean_result_value text);
CREATE TABLE public.v_lf_fuente_operativa(codigo_activo text,estado_operativo text,version_normalizada text);
CREATE TABLE public.lf_skill_selector_policy_v1(required_operation text,profile_code text,enabled boolean,applicability_contract jsonb);
CREATE TABLE public.lf_eventos(id bigint,created_by_execution_id text,payload jsonb);
CREATE TABLE private.lf_context_budget_events_v2(id bigint,execution_id text,evidence_event_id bigint,context_status text);
CREATE TABLE public.fixture_ports(execution_id text primary key,family jsonb,compiled jsonb);
CREATE FUNCTION public.lf_input_family_catalog_context_for_run_v1(p_id text) RETURNS jsonb LANGUAGE sql AS $$SELECT family FROM public.fixture_ports WHERE execution_id=p_id$$;
CREATE FUNCTION public.fn_lf_router_preflight_v1(p_id text) RETURNS jsonb LANGUAGE sql AS $$SELECT compiled FROM public.fixture_ports WHERE execution_id=p_id$$;
INSERT INTO public.lf_operation_step_judge_bindings VALUES
('EJECUCION_PERFIL_LF','input_validate','ACTIVE_ENFORCEMENT','STEP_PASS_WITH_EVIDENCE'),
('EJECUCION_PERFIL_LF','context_admission','ACTIVE_ENFORCEMENT','STEP_PASS_WITH_EVIDENCE');
INSERT INTO public.v_lf_fuente_operativa VALUES('EVIDENCE_RESOLVER_REGISTRY','ACTIVO','fixture');
INSERT INTO public.lf_skill_selector_policy_v1 VALUES('EJECUCION_PERFIL_LF','PROFILE-FIXTURE',true,'{"context_catalog":"family_reuse_catalog","target_types":["PANTALLA","SCREEN"],"no_content_block_of_profile":true}');
CREATE FUNCTION seed(p_id text,p_business text,p_event bigint) RETURNS void LANGUAGE plpgsql AS $$
DECLARE result jsonb; validation jsonb; payload jsonb; receipt jsonb;
BEGIN
 result:=jsonb_build_object('decision','NO_MATCH','selected_screen_code',null,'material_ambiguities','[]'::jsonb,
 'semantic_receipt_sha256',repeat('a',64),'catalog_sha256',repeat('b',64),'request_sha256',repeat('c',64));
 validation:=jsonb_build_object('status','VALID','decision','NO_MATCH','route_authority',false,'effect_authority',false,'selected_screen_code',null,'blocking_codes','[]'::jsonb,'catalog_sha256',repeat('b',64),'request_sha256',repeat('c',64));
 payload:=jsonb_build_object('read_only',true,'no_write',true,'governed_repair_write',false,'business',p_business,
 'router_profile_handoff',jsonb_build_object('effect_authority',false,'business',p_business),
 'screen_selection_result',result,'screen_selection_validation',validation,'screen_selection_bound_by',p_id,
 'screen_selection_catalog_sha256',repeat('b',64),'screen_selection_request_sha256',repeat('c',64));
 INSERT INTO public.lf_operation_execution VALUES(p_id,'EJECUCION_PERFIL_LF','PERFIL','PROFILE-FIXTURE','IN_PROGRESS',payload);
 INSERT INTO public.lf_operation_execution_steps VALUES(p_id,'input_validate','STEP_PASS_WITH_EVIDENCE',
 jsonb_build_object('server_validated',true,'mutation_authorized',false,'production_authorized',false,'promotion_authorized',false,
 'resolved_scope',jsonb_build_object('target_type','PANTALLA','resolution_status','NO_MATCH','resolution_method','GOVERNED_SEMANTIC_NO_MATCH_FINDING','resolved_screen_code',null,
 'screen_selection_findings',jsonb_build_array(jsonb_build_object('code','SCREEN_SEMANTIC_NO_MATCH','evidence',result,'production_authorized',false,'owner_decision_required',false)))));
 receipt:=jsonb_build_object('context_budget',jsonb_build_object('status','GREEN','estimated_tokens',20,'soft_limit_tokens',1500,'hard_limit_tokens',3000),'delivery','{"jit_only":true,"policy_payloads":false,"full_ekb_entries":false,"full_readmes":false}'::jsonb,'lazy_refs','{}'::jsonb,
 'business_context',jsonb_build_object('business',p_business,'status','READY'),'channel_context','{"product_context":{"target_type":"PANTALLA","status":"NO_EXACT_MATCH","effect_authority":false}}'::jsonb);
 INSERT INTO public.lf_eventos VALUES(p_event,p_id,jsonb_build_object('producer','fn_lf_router_preflight_v1','context_receipt',receipt));
 INSERT INTO private.lf_context_budget_events_v2 VALUES(p_event+100,p_id,p_event,'GREEN');
 INSERT INTO public.fixture_ports VALUES(p_id,'{"status":"SCREEN_NOT_RESOLVED","source_count":0,"sources":[],"family_closure_verified":false}',receipt||jsonb_build_object('status','READY','evento_id',p_event,'context_budget_event_id',p_event+100));
END $$;
SELECT seed('run-a','BUSINESS-A',1),seed('run-b','BUSINESS-B',2);
\ir predecessor.sql
DO $$ BEGIN
 IF public.lf_profile_execution_context_admission_v1('run-a')->>'blocking_code' IS DISTINCT FROM 'SCREEN_NOT_RESOLVED' THEN RAISE EXCEPTION 'baseline did not reproduce'; END IF;
END $$;
\ir candidate.sql
DO $test$
DECLARE r jsonb; failures text[]:='{}'; original jsonb; step_original jsonb; comp jsonb; run_id text;
BEGIN
 -- Each positive vector must retain no closure, context from the original execution,
 -- budget/readback and digest. Failures are accumulated.
 FOREACH run_id IN ARRAY ARRAY['run-a','run-b'] LOOP
   r:=public.lf_profile_execution_context_admission_v1(run_id);
   IF r->>'status' IS DISTINCT FROM 'READY' OR r#>>'{family_reuse_catalog,status}' IS DISTINCT FROM 'SKIPPED'
     OR r#>>'{family_reuse_catalog,reason}' IS DISTINCT FROM 'GOVERNED_SCREEN_NO_MATCH'
     OR r#>>'{family_reuse_catalog,family_closure_verified}' IS DISTINCT FROM 'false'
     OR r#>>'{family_reuse_catalog,source_count}' IS DISTINCT FROM '0'
     OR r#>>'{family_reuse_catalog,execution_id}' IS DISTINCT FROM run_id
     OR r#>>'{context_capsule,business_context,business}' IS DISTINCT FROM (SELECT manifest->>'business' FROM public.lf_operation_execution WHERE execution_id=run_id)
     OR r->>'context_receipt_digest' IS NULL THEN failures:=array_append(failures,'positive:'||run_id); END IF;
 END LOOP;
 SELECT manifest INTO original FROM public.lf_operation_execution WHERE execution_id='run-a';
 SELECT evidence_payload INTO step_original FROM public.lf_operation_execution_steps WHERE execution_id='run-a' AND step_id='input_validate';
 SELECT compiled INTO comp FROM public.fixture_ports WHERE execution_id='run-a';
 UPDATE public.lf_operation_execution SET manifest=jsonb_set(original,'{screen_selection_validation,request_sha256}',to_jsonb(repeat('d',64))) WHERE execution_id='run-a';
 IF public.lf_profile_execution_context_admission_v1('run-a')->>'blocking_code' IS DISTINCT FROM 'SCREEN_NOT_RESOLVED' THEN failures:=array_append(failures,'wrong request hash'); END IF;
 UPDATE public.lf_operation_execution SET manifest=jsonb_set(original,'{no_write}','false') WHERE execution_id='run-a';
 IF public.lf_profile_execution_context_admission_v1('run-a')->>'blocking_code' IS DISTINCT FROM 'SCREEN_NOT_RESOLVED' THEN failures:=array_append(failures,'effect boundary'); END IF;
 UPDATE public.lf_operation_execution SET manifest=original WHERE execution_id='run-a';
 UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_set(step_original,'{resolved_scope,screen_selection_findings,0,evidence,semantic_receipt_sha256}',to_jsonb(repeat('d',64))) WHERE execution_id='run-a' AND step_id='input_validate';
 IF public.lf_profile_execution_context_admission_v1('run-a')->>'blocking_code' IS DISTINCT FROM 'SCREEN_NOT_RESOLVED' THEN failures:=array_append(failures,'wrong finding receipt'); END IF;
 UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_set(step_original,'{resolved_scope,resolution_status}','"AMBIGUOUS"') WHERE execution_id='run-a' AND step_id='input_validate';
 IF public.lf_profile_execution_context_admission_v1('run-a')->>'blocking_code' IS DISTINCT FROM 'SCREEN_NOT_RESOLVED' THEN failures:=array_append(failures,'ambiguous screen'); END IF;
 UPDATE public.lf_operation_execution_steps SET evidence_payload=step_original WHERE execution_id='run-a' AND step_id='input_validate';
 UPDATE public.lf_skill_selector_policy_v1 SET enabled=false;
 IF public.lf_profile_execution_context_admission_v1('run-a')->>'blocking_code' IS DISTINCT FROM 'SCREEN_NOT_RESOLVED' THEN failures:=array_append(failures,'disabled policy'); END IF;
 UPDATE public.lf_skill_selector_policy_v1 SET enabled=true,applicability_contract=jsonb_set(applicability_contract,'{no_content_block_of_profile}','false');
 IF public.lf_profile_execution_context_admission_v1('run-a')->>'blocking_code' IS DISTINCT FROM 'SCREEN_NOT_RESOLVED' THEN failures:=array_append(failures,'mandatory catalog'); END IF;
 UPDATE public.lf_skill_selector_policy_v1 SET applicability_contract=jsonb_set(applicability_contract,'{no_content_block_of_profile}','true');
 UPDATE public.fixture_ports SET family='{"status":"READY","source_count":1,"sources":[{"ref":"fixture"}],"family_closure_verified":true}' WHERE execution_id='run-a';
 r:=public.lf_profile_execution_context_admission_v1('run-a');
 IF r#>>'{family_reuse_catalog,status}' IS DISTINCT FROM 'READY' OR r#>>'{family_reuse_catalog,source_count}' IS DISTINCT FROM '1' THEN failures:=array_append(failures,'resolved screen unchanged'); END IF;
 UPDATE public.fixture_ports SET family='{"status":"SCREEN_NOT_RESOLVED"}',compiled=jsonb_set(comp,'{context_budget,status}','"RED"') WHERE execution_id='run-a';
 IF public.lf_profile_execution_context_admission_v1('run-a')->>'status' IS DISTINCT FROM 'BLOCKED' THEN failures:=array_append(failures,'budget RED'); END IF;
 UPDATE public.fixture_ports SET compiled=comp||'{"status":"BLOCKED","blocking_code":"BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED"}'::jsonb WHERE execution_id='run-a';
 IF public.lf_profile_execution_context_admission_v1('run-a')->>'blocking_code' IS DISTINCT FROM 'BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED' THEN failures:=array_append(failures,'missing exact artifact'); END IF;
 UPDATE public.fixture_ports SET compiled=comp WHERE execution_id='run-a';
 UPDATE public.lf_eventos SET created_by_execution_id='run-b' WHERE id=1;
 BEGIN
   PERFORM public.lf_profile_execution_context_admission_v1('run-a');
   failures:=array_append(failures,'foreign readback accepted');
 EXCEPTION WHEN OTHERS THEN
   IF SQLERRM NOT LIKE 'BLOCK_PROFILE_CONTEXT_EVENT_READBACK_MISSING:%' THEN failures:=array_append(failures,'wrong readback error:'||SQLERRM); END IF;
 END;
 UPDATE public.lf_eventos SET created_by_execution_id='run-a' WHERE id=1;
 r:=public.lf_profile_execution_context_admission_v1('run-a');
 INSERT INTO public.lf_operation_execution_steps VALUES('run-a','context_admission','STEP_PASS_WITH_EVIDENCE',r);
 IF public.lf_profile_execution_context_admission_v1('run-a')->>'replay' IS DISTINCT FROM 'true' THEN failures:=array_append(failures,'replay'); END IF;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION 'STEP45 REGRESSIONS: %',failures; END IF;
END $test$;
-- Restore exact predecessor for the rollback check in the disposable database.
\ir predecessor.sql
DO $$ BEGIN
 IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid='public.lf_profile_execution_context_admission_v1(text)'::regprocedure) IS DISTINCT FROM '332c3c73865be7af3419ce1e1c7fc4077206a1f95f2da80087e83bb381f92b91' THEN RAISE EXCEPTION 'rollback hash mismatch'; END IF;
 IF public.lf_profile_execution_context_admission_v1('run-b')->>'blocking_code' IS DISTINCT FROM 'SCREEN_NOT_RESOLVED' THEN RAISE EXCEPTION 'rollback did not restore behavior'; END IF;
END $$;
SELECT 'STEP45_ISOLATED_TEST_PASS';
