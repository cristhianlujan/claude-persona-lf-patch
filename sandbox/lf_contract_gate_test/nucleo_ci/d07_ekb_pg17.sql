-- Isolated D07 owner order. Only the dependency surfaces are fixtures.
BEGIN;
CREATE SCHEMA private;
CREATE SCHEMA plataforma;
CREATE TABLE public.lf_operation_execution(execution_id text,operation_code text,status text,manifest jsonb,lease_owner text,lease_expires_at timestamptz,started_at timestamptz,target_type text,target_code text,target_repo text,target_path text);
CREATE TABLE private.lf_execution_pins_v1(execution_id text,seq int,pin_key text,pin_payload jsonb,pin_sha256 text);
CREATE TABLE private.lf_execution_transition_receipts_v1(execution_id text,decision_material jsonb,receipt_sha256 text);
CREATE TABLE private.lf_harness_dispatch_v1(dispatch_id serial,execution_id text,operation_code text,cursor_step text,lane text,classification text,status text default 'QUEUED',claimed_by text,closed_at timestamptz);
CREATE TABLE private.lf_harness_deadline_policy_v1(active boolean,applies_to_started_after timestamptz,lane text,operation_code text,max_idle interval);
CREATE TABLE plataforma.config_global(scope text,config_key text,config_value text,value_status text,value_type text);
CREATE TABLE plataforma.nucleo_errores(codigo text,accion text);
CREATE TABLE public.lf_error_knowledge(codigo text,patron text,estado text,source_ref text,root_cause_family text,causa_raiz text,prevencion text,validacion text);
CREATE FUNCTION private.lf_sha256_jsonb_v1(jsonb) RETURNS text LANGUAGE sql AS $$SELECT encode(sha256(convert_to($1::text,'UTF8')),'hex')$$;
CREATE FUNCTION private.lf_d07_ci_latest_v1(text,text) RETURNS jsonb LANGUAGE sql AS $$SELECT null::jsonb$$;
CREATE FUNCTION private.lf_execution_pin_current_v1(text,text) RETURNS private.lf_execution_pins_v1 LANGUAGE sql AS $$SELECT $1,1,'local','{"owner":"worker"}'::jsonb,private.lf_sha256_jsonb_v1('{"owner":"worker","lane":"local"}')$$;
CREATE FUNCTION private.lf_execution_lane_v1(text) RETURNS text LANGUAGE sql AS $$SELECT 'local'::text$$;
CREATE FUNCTION private.lf_execution_cursor_v1(text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"next_step":"repair"}'::jsonb$$;
CREATE FUNCTION public.lf_execution_continuation_decide_v1(text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"decision":"SAME_EXECUTION"}'::jsonb$$;
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"code":"ROUTER_DOWNSTREAM_AUTHORITY_VALID"}'::jsonb$$;
INSERT INTO private.lf_harness_deadline_policy_v1 VALUES(true,null,null,null,'10 minutes');
INSERT INTO plataforma.config_global VALUES('NUCLEO','D07_REPAIR_MAX_ATTEMPTS','2','REAL','INTEGER'),('NUCLEO','D07_CI_ROOT_CAUSE_FAMILY','family','REAL','TEXT');
INSERT INTO public.lf_operation_execution VALUES('replay','fixture','IN_PROGRESS','{}');
INSERT INTO public.lf_operation_execution VALUES('EXEC-DB-TRAIN-PR1-20261221222507-R1','ACTUALIZACION_DB_LF','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1"}',null,null,now(),'MIGRATION','20261221222507_lf_d07_ekb_order_v1','cristhianlujan/claude-persona-lf-patch','supabase/migrations/20261221222507_lf_d07_ekb_order_v1.sql');
-- PREDECESSOR
-- CANDIDATE
INSERT INTO public.lf_error_knowledge VALUES
('HARNESS-RECORDER-PIN-001','EVENT_RECORDER_DEFINITION_UNVERIFIED','activo','https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6364','family','pin',
'todo PR que redefine una función pineada en un contrato actualiza el pin y recalifica en la misma migración',
'Comparar pg_get_functiondef con cada declaración, conservar los pines de admisión y comprobar el recibo de recalificación de la revisión sucesora.'),
('OTHER','OTHER','activo','fixture','family','x','wrong','wrong'),
('OLD','EVENT_RECORDER_DEFINITION_UNVERIFIED','retirado','fixture','family','x','wrong','wrong');
DO $test$
DECLARE r jsonb; h jsonb; c text;
BEGIN
 FOREACH c IN ARRAY ARRAY['EVENT_RECORDER_DEFINITION_UNVERIFIED','HARNESS_RECORDER_PIN_001','OTHER_FAILURE'] LOOP
 r:=private.lf_d07_ci_owner_order_v1('replay','repair','{"event_id":"replay","effect_scope":"NO_EFFECT"}',
 jsonb_build_object('transition_decision','REPAIR','g05_verified',true,'source_verified',true,'expected_subject','{}'::jsonb,
 'repair',jsonb_build_object('actions',jsonb_build_array(jsonb_build_object('code',c,'action','repair')))),now());
 h:=r#>'{actions,0,ekb_guidance,0}';
 IF r->>'state' IS DISTINCT FROM 'DISPATCHED' OR r#>>'{actions,0,action}' IS DISTINCT FROM 'repair'
 OR r->'effect_authority' IS DISTINCT FROM 'false'::jsonb OR
 (c='OTHER_FAILURE' AND h IS NOT NULL) OR (c<>'OTHER_FAILURE' AND
 (h->>'code' IS DISTINCT FROM 'HARNESS-RECORDER-PIN-001' OR h->>'prevention' IS DISTINCT FROM
 (SELECT prevencion FROM public.lf_error_knowledge WHERE codigo=h->>'code')
 OR length(h->>'knowledge_sha256') IS DISTINCT FROM 64 OR jsonb_array_length(r#>'{actions,0,ekb_guidance}')<>1))
 THEN RAISE EXCEPTION 'D07 EKB replay failed %',r; END IF;
 RAISE NOTICE 'D07 replay % %',c,h;
 END LOOP;
END $test$;
ROLLBACK;
