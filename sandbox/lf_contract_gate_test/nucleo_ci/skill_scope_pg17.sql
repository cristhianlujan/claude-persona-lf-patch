ALTER TABLE lf_operation_execution ADD COLUMN updated_at timestamptz DEFAULT now(), ADD COLUMN started_at timestamptz DEFAULT now(), ADD COLUMN target_path text DEFAULT 'profile';
CREATE TABLE lf_skill_selector_policy_v1(skill_code text,profile_code text,channels text[],required_operation text,enabled boolean,applicability_contract jsonb,updated_at timestamptz);
CREATE TABLE lf_error_knowledge(codigo text,estado text,evidencia text);
CREATE TABLE lf_eventos(id bigint,created_by_execution_id text,payload jsonb,entidad_tipo text,entidad_codigo text);
CREATE FUNCTION lf_router_downstream_authority_validate_v1(text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"code":"ROUTER_DOWNSTREAM_AUTHORITY_VALID"}'::jsonb$$;
CREATE FUNCTION lf_write_pipeline_ekb_v1(text,jsonb,text) RETURNS jsonb LANGUAGE sql AS $$
 INSERT INTO lf_error_knowledge VALUES ($2->>'codigo','ACTIVO',$2->>'evidencia');
 INSERT INTO lf_eventos VALUES(2,$3,jsonb_build_object('classification','NEW_ERROR','source_ref',$2->>'source_ref','producer','LF_PIPELINE_EKB_WRITER_V1','acceptance_declared',false),'LF_PIPELINE_EKB',$2->>'codigo');
 SELECT jsonb_build_object('classification','NEW_ERROR','readback',$2,'event_id',2)$$;
INSERT INTO lf_operation_execution(execution_id,operation_code,target_type,status,target_repo,target_path,target_code,manifest)
 VALUES('EXEC-DB-TRAIN-PR1-20261221235941-R1','ACTUALIZACION_DB_LF','MIGRATION','IN_PROGRESS','cristhianlujan/claude-persona-lf-patch','supabase/migrations/20261221235941_lf_profile_skill_scope_v1.sql','20261221235941_lf_profile_skill_scope_v1','{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1"}');
INSERT INTO lf_skill_selector_policy_v1 VALUES ('INPUT_GOVERNANCE_CONTEXT_PACK','P','{PRODUCTO}','EJECUCION_PERFIL_LF',true,'{}',now()),
 ('SECOND','P','{PRODUCTO}','EJECUCION_PERFIL_LF',true,'{"target_types":["DOC"]}',now());
CREATE TABLE lf_profile_skill_late_receipt_v1(parent_execution_id text,skill_code text,receipt_kind text,cause text,selection_sha256 text,selection_receipt jsonb,invocation_status text,invocation_result jsonb,PRIMARY KEY(parent_execution_id,skill_code,receipt_kind));
CREATE TABLE private.lf_harness_deadline_policy_v1(active boolean,lane text,operation_code text,max_idle interval,applies_to_started_after timestamptz);
INSERT INTO private.lf_harness_deadline_policy_v1 VALUES(true,NULL,NULL,'24 hours',NULL);
CREATE FUNCTION private.lf_execution_lane_v1(text) RETURNS text LANGUAGE sql AS $$ SELECT 'GPT_NATIVE'::text $$;
CREATE FUNCTION verify_scope_rollback() RETURNS boolean LANGUAGE plpgsql AS $$
BEGIN
 IF EXISTS (SELECT FROM lf_error_knowledge) OR EXISTS (SELECT FROM lf_skill_selector_policy_v1 WHERE skill_code='INPUT_GOVERNANCE_CONTEXT_PACK' AND applicability_contract ? 'target_types')
 OR to_regprocedure('private.lf_profile_skill_route_v1(text,text,text,text,jsonb)') IS NOT NULL THEN RAISE EXCEPTION 'Rollback failed'; END IF;
 RETURN true;
END $$;
-- CANDIDATE
BEGIN;
UPDATE lf_operation_execution SET target_code='P',manifest=manifest||'{"executor_mode":"GPT_NATIVE","executor_provider":"OPENAI_CHATGPT_NATIVE","router_profile_handoff":{"channel":"PRODUCTO"}}'::jsonb;
CREATE FUNCTION lf_profile_execution_plan_for_run_v1(text,jsonb) RETURNS jsonb LANGUAGE sql AS $$
 SELECT '{"status":"READY","skills":[{"skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","required_operation":"EJECUCION_PERFIL_LF","effect":"READ_ONLY"},{"skill_code":"SECOND","required_operation":"EJECUCION_PERFIL_LF","effect":"READ_ONLY"}]}'::jsonb $$;
CREATE FUNCTION lf_skill_invoke_v1(text,text,jsonb) RETURNS jsonb LANGUAGE sql AS $$ SELECT current_setting('test.skill')::jsonb $$;
CREATE TABLE v_lf_fuente_operativa(codigo_activo text,estado_operativo text,version_normalizada text);
INSERT INTO v_lf_fuente_operativa VALUES('EVIDENCE_RESOLVER_REGISTRY','ACTIVO','1');
INSERT INTO lf_operation_step_judge_bindings SELECT operation_code,'input_validate',4,status,judge_code,required_evidence_keys,'STEP_PASS_WITH_EVIDENCE','FAIL','RETURN' FROM lf_operation_step_judge_bindings;
INSERT INTO lf_operation_execution_steps(execution_id,step_id,status,evidence_payload) VALUES ('run','input_validate','STEP_PASS_WITH_EVIDENCE','{"resolved_scope":{"target_hint":"Carga masiva B2B SALY, fuentes ONB/RGL","target_type":"MODULE","resolution_status":"UNRESOLVED"}}');
CREATE FUNCTION lf_input_family_catalog_context_for_run_v1(text) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"status":"SCREEN_NOT_RESOLVED"}'::jsonb $$;
CREATE FUNCTION fn_lf_router_preflight_v1(text) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"status":"READY","evento_id":1,"context_budget_event_id":2,"delivery":{"jit_only":true,"policy_payloads":false,"full_ekb_entries":false,"full_readmes":false},"lazy_refs":{}}'::jsonb $$;
INSERT INTO lf_eventos(id,created_by_execution_id,payload) VALUES(1,'run','{"producer":"fn_lf_router_preflight_v1","context_receipt":{}}');
CREATE TABLE private.lf_context_budget_events_v2(id bigint,execution_id text,evidence_event_id bigint,context_status text);
INSERT INTO private.lf_context_budget_events_v2 VALUES(2,'run',1,'GREEN');
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE FUNCTION extensions.digest(bytea,text) RETURNS bytea LANGUAGE sql AS $$ SELECT sha256($1) $$;
ALTER TABLE private.lf_harness_dispatch_v1 ADD COLUMN created_at timestamptz, ADD COLUMN status text, ADD COLUMN execution_id text, ADD COLUMN closed_at timestamptz;
ALTER TABLE private.lf_harness_deadline_policy_v1 ADD COLUMN policy_code text DEFAULT 'default', ADD COLUMN max_unclaimed interval DEFAULT '2 hours';
CREATE TABLE private.lf_harness_escalation_cause_v1(active boolean,sweep_class text,cause_code text);
INSERT INTO private.lf_harness_escalation_cause_v1 VALUES(true,'RESUME_SAME_EXECUTION','IDLE');
CREATE TABLE private.lf_harness_execution_escalation_v1(execution_id text PRIMARY KEY,cause_code text,policy_code text,operation_code text,sweep_class text,lane text,cursor_step text,blocking_code text,observed interval,limit_value interval,condition jsonb);
CREATE FUNCTION lf_harness_continuity_sweep_v1(integer) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"items":[{"execution_id":"run","classification":"RESUME_SAME_EXECUTION","lane":"GPT_NATIVE","next_step":"context_admission"}]}'::jsonb$$;
-- DEADLINE
CREATE FUNCTION lf_router_profile_execution_handoff_validate_v1(jsonb,text,text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"valid":true}'::jsonb$$;
CREATE FUNCTION private.lf_existing_profile_read_v1(text,jsonb,jsonb) RETURNS boolean LANGUAGE sql AS $$SELECT false$$;
CREATE TABLE lf_activos(codigo_activo text,tipo_activo text,archived_at timestamptz,metadata jsonb);
INSERT INTO lf_activos VALUES('P','PERFIL',NULL,'{"profile_slug":"fixture"}');
CREATE FUNCTION lf_profile_native_spec_contract_v1(text,text,text) RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
CREATE FUNCTION lf_profile_execution_input_validate_v1(text,text,text,jsonb) RETURNS jsonb LANGUAGE sql AS $$SELECT jsonb_build_object('status','READY','resolved_scope',current_setting('test.scope')::jsonb)$$;
CREATE FUNCTION lf_profile_execution_channel_context_v1(text,jsonb,jsonb) RETURNS jsonb LANGUAGE sql AS $$SELECT $2$$;
CREATE OR REPLACE FUNCTION lf_profile_execution_research_baseline_v1(text,jsonb,text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"outcome":"END_FIXTURE"}'::jsonb$$;
DROP FUNCTION lf_record_profile_execution_step_v1(text,text,text,jsonb,text);
CREATE FUNCTION lf_record_profile_execution_step_v1(text,text,text,jsonb,text) RETURNS jsonb LANGUAGE sql AS $$
 UPDATE lf_operation_execution_steps SET status='STEP_PASS_WITH_EVIDENCE',evidence_payload=evidence_payload||$4 WHERE execution_id=$1 AND step_id=$2;
 INSERT INTO lf_operation_execution_steps(execution_id,step_id,status,evidence_payload,step_order) SELECT $1,$2,'STEP_PASS_WITH_EVIDENCE',$4,CASE WHEN $2='input_validate' THEN 4 ELSE 5 END WHERE NOT EXISTS(SELECT FROM lf_operation_execution_steps WHERE execution_id=$1 AND step_id=$2);
 SELECT '{"outcome":"STEP_RECORDED"}'::jsonb$$;
INSERT INTO lf_operation_steps VALUES('EJECUCION_PERFIL_LF','input_validate',4,4,true,true);
INSERT INTO lf_operation_step_contracts VALUES('EJECUCION_PERFIL_LF','input_validate',4,'ACTIVE_ENFORCEMENT','FAIL','next');
CREATE FUNCTION pg_temp.drive() RETURNS jsonb LANGUAGE sql AS $$ SELECT lf_profile_native_bridge_prepare_v1('run',repeat('a',40),'sha256:'||repeat('b',64)) $$;
DO $bridge$
DECLARE r jsonb; x jsonb; f text[]:='{}';
BEGIN
 SELECT evidence_payload->'resolved_scope' INTO x FROM lf_operation_execution_steps WHERE step_id='input_validate';
 PERFORM set_config('test.scope',x::text,true);
 DELETE FROM lf_operation_execution_steps WHERE step_id='input_validate';
 r:=pg_temp.drive();
 IF NOT EXISTS(SELECT FROM lf_operation_execution_steps WHERE step_id='input_validate' AND evidence_payload#>>'{skill_execution_receipts,0,result,status}'='SKIPPED'
 AND evidence_payload->'skill_findings'='[]'::jsonb) OR NOT EXISTS(SELECT FROM lf_operation_execution_steps WHERE step_id='context_admission' AND evidence_payload#>>'{family_reuse_catalog,status}'='SKIPPED') THEN f:=array_append(f,'SALY bridge '||r::text); END IF;
 DELETE FROM lf_operation_execution_steps WHERE step_id IN ('input_validate','context_admission');
 PERFORM set_config('test.scope','{"target_type":"DOC"}',true);
 PERFORM set_config('test.skill','{"status":"BUSINESS_DECISION_REQUIRED","question":"¿Qué tope aplica?"}',true);
 r:=pg_temp.drive();
 IF r->>'status' IS DISTINCT FROM 'HUMAN_DECISION_REQUIRED' OR EXISTS(SELECT FROM lf_operation_execution_steps WHERE step_id='input_validate') THEN f:=array_append(f,'owner bridge'); END IF;
 PERFORM set_config('test.skill','{"status":"FAILED","blocking_code":"SOURCE_DRIFT"}',true);
 r:=pg_temp.drive();
 IF (r->>'outcome'='BLOCKED' AND r#>>'{d07_step_recovery,order,step_id}'='input_validate' AND r#>>'{d07_step_recovery,order,state}'='OFFERED' AND r#>>'{d07_step_recovery,order,execution_id}'='run') IS NOT TRUE THEN f:=array_append(f,'repair '||r::text); END IF;
 PERFORM set_config('test.skill','{"status":"OBSERVATION","blocking":false}',true);
 r:=pg_temp.drive();
 IF NOT EXISTS(SELECT FROM lf_operation_execution_steps WHERE execution_id='run' AND step_id='input_validate' AND status='STEP_PASS_WITH_EVIDENCE' AND evidence_payload#>>'{skill_findings,0,status}'='OBSERVATION')
 OR NOT EXISTS(SELECT FROM lf_operation_execution_steps WHERE execution_id='run' AND step_id='context_admission' AND status='STEP_PASS_WITH_EVIDENCE') THEN f:=array_append(f,'resume '||r::text); END IF;
 IF cardinality(f)>0 THEN RAISE EXCEPTION 'Repair bridge %',f; END IF;
 DELETE FROM lf_operation_execution_steps WHERE step_id='context_admission' OR status='FAIL';
 UPDATE lf_operation_execution_steps SET evidence_payload=jsonb_build_object('resolved_scope',x) WHERE step_id='input_validate';
END $bridge$;
DO $cases$
DECLARE r jsonb; f text[]:='{}'; skill text; until0 text;
BEGIN
 FOREACH skill IN ARRAY ARRAY['INPUT_GOVERNANCE_CONTEXT_PACK','SECOND'] LOOP
   r:=lf_profile_skill_invoke_selected_v1('run','PRODUCTO',skill,'{}');
   IF (r->>'status'='SKIPPED' AND r->>'target_type'='MODULE' AND NOT (r ? 'blocking_code')) IS NOT TRUE THEN f:=array_append(f,skill); END IF;
 END LOOP;
 r:=lf_profile_execution_context_admission_v1('run');
 IF (r->>'status'='READY' AND r#>>'{family_reuse_catalog,status}'='SKIPPED') IS NOT TRUE THEN f:=array_append(f,'SALY'); END IF;
 UPDATE lf_operation_execution_steps SET evidence_payload='{"resolved_scope":{"target_type":"PANTALLA"}}';
 r:=lf_profile_execution_context_admission_v1('run');
 IF r->>'blocking_code' IS DISTINCT FROM 'SCREEN_NOT_RESOLVED' THEN f:=array_append(f,'screen'); END IF;
 PERFORM set_config('test.skill','{"status":"OBSERVATION","blocking":false}',true);
 r:=lf_profile_skill_invoke_selected_v1('run','PRODUCTO','INPUT_GOVERNANCE_CONTEXT_PACK','{}');
 IF r->>'status' IS DISTINCT FROM 'OBSERVATION' OR private.lf_profile_skill_route_v1('run','context_admission','run','S',r) IS NOT NULL THEN f:=array_append(f,'observation'); END IF;
 r:=private.lf_profile_skill_route_v1('run','context_admission','run','S','{"status":"HUMAN_DECISION_REQUIRED","question":"¿Qué regla aplica?"}');
 until0:=r->>'until';
 IF (r->>'decision'='ESPERAR' AND r->>'owner_question'='¿Qué regla aplica?' AND until0 IS NOT NULL) IS NOT TRUE THEN f:=array_append(f,'owner'); END IF;
 r:=private.lf_profile_skill_route_v1('run','context_admission','run','S','{"status":"HUMAN_DECISION_REQUIRED"}');
 IF r->>'until' IS DISTINCT FROM until0 THEN f:=array_append(f,'deadline reset'); END IF;
 UPDATE private.lf_harness_deadline_policy_v1 SET max_idle='0 seconds';
 r:=private.lf_profile_skill_route_v1('run','context_admission','run','S','{"status":"HUMAN_DECISION_REQUIRED"}');
 IF r->>'blocking_code' IS DISTINCT FROM 'OWNER_DECISION_EXPIRED' THEN f:=array_append(f,'expiry'); END IF;
 r:=private.lf_harness_deadline_judge_v1(1);
 IF r->>'escalated' IS DISTINCT FROM '1' OR NOT EXISTS(SELECT FROM private.lf_harness_execution_escalation_v1 WHERE execution_id='run' AND cursor_step='context_admission') THEN f:=array_append(f,'deadline receipt'); END IF;
 IF cardinality(f)>0 THEN RAISE EXCEPTION 'Repair %',f; END IF;
 RAISE NOTICE 'SKILL_SCOPE_OK';
END $cases$;
SELECT 1 AS skill_scope_pass;
ROLLBACK;
