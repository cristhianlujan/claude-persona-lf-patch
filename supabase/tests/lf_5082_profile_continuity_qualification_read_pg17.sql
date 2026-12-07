\set ON_ERROR_STOP on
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
CREATE TABLE public.lf_operation_execution(execution_id text primary key,operation_code text,target_type text,target_code text,target_repo text,target_path text,status text,created_by_execution_id text,manifest jsonb);
CREATE TABLE public.lf_operation_registry(operation_code text primary key);
CREATE TABLE public.lf_operation_contracts(operation_code text,contract_code text,status text);
CREATE TABLE public.lf_operation_step_contracts(operation_code text,step_id text,execution_order int,step_order int,status text);
CREATE TABLE public.lf_operation_judges(operation_code text,judge_code text,status text);
CREATE TABLE public.lf_router_action_registry(operation_code text,asset_type text,action_code text,status text);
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
-- Actual source guard is mocked only for isolated migration admission.
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(text) RETURNS jsonb LANGUAGE sql AS $$ SELECT jsonb_build_object('code','ROUTER_DOWNSTREAM_AUTHORITY_VALID') $$;
INSERT INTO public.lf_operation_execution VALUES ('EXEC-DB-TRAIN-PR0-20261207004500-R1','ACTUALIZACION_DB_LF','MIGRATION','20261207004500_lf_profile_continuity_qualification_read_v1','cristhianlujan/claude-persona-lf-patch','supabase/migrations/20261207004500_lf_profile_continuity_qualification_read_v1.sql','IN_PROGRESS',NULL,'{"producer":"lf-migration-merge-train","pr":"0","train_run_id":"1"}');
INSERT INTO public.lf_operation_registry VALUES ('CREACION_PERFIL_LF');
INSERT INTO public.lf_test_suites VALUES ('TEST-SUITE');
INSERT INTO public.lf_test_suite_cases VALUES ('TEST-SUITE','CASE',1);
INSERT INTO public.lf_test_requirement_bindings VALUES ('BIND','TEST-SUITE','ACTIVE',true,now()-interval '1 day','OPERATION','CREACION_PERFIL_LF','{"type":"ALWAYS"}',NULL,'EXACT_REVISION',1,0,false);
INSERT INTO public.lf_test_suite_runs SELECT 'RUN','TEST-SUITE','PASSED',jsonb_build_object('subject_type','OPERATION','subject_code','CREACION_PERFIL_LF','revision_sha256',public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF'),'suite_revision_sha256',public.lf_test_suite_revision_sha256_v1('TEST-SUITE'));
INSERT INTO public.lf_qualification_receipts SELECT 'OPERATION','CREACION_PERFIL_LF',public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF'),'QUALIFIED',NULL,now(),now(),public.lf_required_test_suite_fingerprint_v1('OPERATION','CREACION_PERFIL_LF'),NULL,ARRAY['RUN'];
INSERT INTO public.lf_operation_execution VALUES ('EXEC-DB-TRAIN-PR1-20261207001509-R2','ACTUALIZACION_DB_LF','MIGRATION','20261207001509_lf_profile_creation_continuity_binding_v1','cristhianlujan/claude-persona-lf-patch','supabase/migrations/20261207001509_lf_profile_creation_continuity_binding_v1.sql','COMPLETED',NULL,'{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"2","router_authority_receipt":{"execution_id":"EXEC-DB-TRAIN-PR1-20261207001509-R2","target_code":"20261207001509_lf_profile_creation_continuity_binding_v1","fingerprint_sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}');
INSERT INTO public.lf_operation_execution SELECT 'PILOT','CREACION_PERFIL_LF','PERFIL','PERFIL-PROCESS-ARCHITECT-LF','cristhianlujan/claude-persona-lf-patch','profiles/process_architect','IN_PROGRESS','HISTORICAL-PARENT',jsonb_build_object('production_authorized',false,'runtime_enabled',false,'promotion_authorized',false,'github_write_executed',false,'documentary_preflight',jsonb_build_object('candidate_source_tree_sha',repeat('a',40)),'creator_continuity_binding',jsonb_build_object('schema_version','LF_CREATOR_CONTINUITY_BINDING_V1','execution_id','PILOT','operation_code','CREACION_PERFIL_LF','target_code','PERFIL-PROCESS-ARCHITECT-LF','target_path','profiles/process_architect','repository','cristhianlujan/claude-persona-lf-patch','historical_parent_execution_id','HISTORICAL-PARENT','scope','PREWRITE_EVIDENCE_ONLY','caller_method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1','workflow_ref','cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main','github_write_allowed',false,'promotion_authorized',false,'production_authorized',false,'candidate_tree',repeat('a',40),'operation_revision_sha256',public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF'),'bound_by_execution_id','EXEC-DB-TRAIN-PR1-20261207001509-R2'));
GRANT USAGE ON SCHEMA lf_ops,extensions TO service_role;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO service_role;
\i :migration
SELECT public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF') AS rev \gset
SET ROLE service_role;
DO $$ BEGIN
 BEGIN PERFORM public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',repeat('a',64)); RAISE EXCEPTION 'OLD_PATH_UNEXPECTEDLY_ALLOWED'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 IF has_table_privilege(current_user,'lf_ops.estados_transiciones','SELECT') OR has_table_privilege(current_user,'lf_ops.estados_catalogo','SELECT') THEN RAISE EXCEPTION 'TABLE_GRANT_LEAK'; END IF;
END $$;
SELECT public.lf_profile_continuity_qualification_read_v1('PILOT',:'rev') AND NOT public.lf_profile_continuity_qualification_read_v1('OTHER',:'rev') AND NOT public.lf_profile_continuity_qualification_read_v1('PILOT',repeat('f',64)) AS ok \gset
\if :ok
\else
 SELECT 1/0;
\endif
RESET ROLE;
DO $$ BEGIN
 IF has_function_privilege('anon','public.lf_profile_continuity_qualification_read_v1(text,text)','EXECUTE') OR has_function_privilege('authenticated','public.lf_profile_continuity_qualification_read_v1(text,text)','EXECUTE') THEN RAISE EXCEPTION 'EXECUTE_LEAK'; END IF;
END $$;
UPDATE public.lf_qualification_receipts SET invalidated_at=now();
SET ROLE service_role;
SELECT NOT public.lf_profile_continuity_qualification_read_v1('PILOT',:'rev') AS stale \gset
\if :stale
\else
 SELECT 1/0;
\endif
RESET ROLE;
UPDATE public.lf_qualification_receipts SET invalidated_at=NULL;
UPDATE public.lf_operation_execution SET manifest=manifest-'creator_continuity_binding' WHERE execution_id='PILOT';
SET ROLE service_role;
SELECT NOT public.lf_profile_continuity_qualification_read_v1('PILOT',:'rev') AS unbound \gset
\if :unbound
\else
 SELECT 1/0;
\endif
RESET ROLE;
ROLLBACK;
\echo LF5082_QUALIFICATION_SCOPED_ROLE_REPLAY_PASS
