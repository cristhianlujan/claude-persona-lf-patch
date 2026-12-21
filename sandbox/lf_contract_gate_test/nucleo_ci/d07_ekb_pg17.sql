-- Isolated D07 owner order. Only the dependency surfaces are fixtures.
BEGIN;
CREATE SCHEMA private;
CREATE SCHEMA plataforma;
CREATE TABLE public.lf_operation_execution(execution_id text,operation_code text,status text,manifest jsonb,lease_owner text,lease_expires_at timestamptz,started_at timestamptz,target_type text,target_code text,target_repo text,target_path text);
CREATE TABLE private.lf_execution_pins_v1(execution_id text,seq int,pin_key text,pin_payload jsonb,pin_sha256 text);
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text,evidence_payload jsonb);
CREATE TABLE private.lf_execution_transition_receipts_v1(execution_id text,step_id text,stage text,event text,decision text,codes jsonb,stage_context_state text,stage_context_sha256 text,structural_receipt_sha256 text,normative_status text,normative_reason text,normative_calculation_digest text,occurrence jsonb,decision_material jsonb,receipt_sha256 text);
CREATE TABLE private.lf_harness_dispatch_v1(dispatch_id serial,execution_id text,operation_code text,cursor_step text,lane text,classification text,status text default 'QUEUED',claimed_by text,closed_at timestamptz);
CREATE TABLE private.lf_harness_deadline_policy_v1(active boolean,applies_to_started_after timestamptz,lane text,operation_code text,max_idle interval);
CREATE TABLE plataforma.config_global(scope text,config_key text,config_value text,value_status text,value_type text);
CREATE TABLE plataforma.nucleo_errores(codigo text,accion text);
CREATE TABLE public.lf_error_knowledge(codigo text,patron text,estado text,source_ref text,root_cause_family text,causa_raiz text,prevencion text,validacion text);
CREATE FUNCTION private.lf_sha256_jsonb_v1(jsonb) RETURNS text LANGUAGE sql AS $$SELECT encode(sha256(convert_to($1::text,'UTF8')),'hex')$$;
CREATE FUNCTION private.lf_d07_ci_latest_v1(text,text) RETURNS jsonb LANGUAGE sql AS $$SELECT jsonb_build_object('order',decision_material->'d07_recovery') FROM private.lf_execution_transition_receipts_v1 WHERE execution_id=$1 AND step_id=$2 AND receipt_sha256=private.lf_sha256_jsonb_v1(decision_material) AND decision_material ? 'd07_recovery' $$;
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
DECLARE r jsonb; h jsonb; c text; ci jsonb; m jsonb; rb jsonb; src private.lf_execution_transition_receipts_v1;
 occ jsonb:='{"event_id":"replay","effect_scope":"NO_EFFECT"}';
BEGIN
 FOREACH c IN ARRAY ARRAY['OTHER_FAILURE','HARNESS_RECORDER_PIN_001','EVENT_RECORDER_DEFINITION_UNVERIFIED'] LOOP
 ci:=jsonb_build_object('transition_decision','REPAIR','g05_verified',true,'source_verified',true,
 'expected_subject',jsonb_build_object('head_sha',repeat('a',40),'run_id','1'),
 'repair',jsonb_build_object('actions',jsonb_build_array(jsonb_build_object('code',c,'action','repair'))));
 r:=private.lf_d07_ci_owner_order_v1('replay','repair',occ,ci,now());
 h:=r#>'{ekb,repair}';
 IF r->>'state' IS DISTINCT FROM 'DISPATCHED' OR r->'actions' IS DISTINCT FROM ci#>'{repair,actions}'
 OR r->'effect_authority' IS DISTINCT FROM 'false'::jsonb OR
 (c='OTHER_FAILURE' AND h IS NOT NULL) OR (c<>'OTHER_FAILURE' AND
 (h->>'code' IS DISTINCT FROM 'HARNESS-RECORDER-PIN-001' OR h->>'prevention' IS DISTINCT FROM
 (SELECT prevencion FROM public.lf_error_knowledge WHERE codigo=h->>'code')
 OR strpos(r->>'action',h->>'prevention')=0 OR length(h->>'delta_ref') IS DISTINCT FROM 71))
 THEN RAISE EXCEPTION 'D07 EKB replay failed %',r; END IF;
 END LOOP;
 m:=jsonb_build_object('d07_recovery',r);
 INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,decision_material,receipt_sha256)
 VALUES('replay','repair',m,private.lf_sha256_jsonb_v1(m));
 UPDATE private.lf_harness_dispatch_v1 SET status='CLAIMED',claimed_by='worker';
 rb:=private.lf_d07_ci_owner_order_v1('replay','repair',occ,ci||jsonb_build_object('transition_decision','ALLOW',
 'package_evaluation','{"observation_projection":{"facts":{"ci_observation_state":"TERMINAL_PASS"}}}'::jsonb,
 'successor',jsonb_build_object('from',ci->'expected_subject','head_sha',repeat('b',40),'run_id','2'),
 'expected_subject',jsonb_build_object('head_sha',repeat('b',40),'run_id','2')),now());
 IF rb->>'state' IS DISTINCT FROM 'CI_REVALIDATED' OR rb#>>'{ekb_used,delta_ref}' IS DISTINCT FROM h->>'delta_ref'
 OR rb#>>'{ekb_used,code}' IS DISTINCT FROM h->>'code'
 OR rb#>>'{ekb_used,observed_delta_ref}' IS DISTINCT FROM concat(repeat('a',40),'...',repeat('b',40))
 THEN RAISE EXCEPTION 'CI delta missing %',rb; END IF;
 RAISE NOTICE 'D07 CI_REVALIDATED % %',h->>'code',h->>'delta_ref';
 -- The existing step judge supplies the clean receipt. Store both immutable D07 projections.
 src.execution_id:='replay'; src.step_id:='step'; src.decision_material:='{"decision":"BLOCK"}';
 INSERT INTO public.lf_operation_execution_steps VALUES('replay','step','{"pin":"stale"}');
 r:=private.lf_d07_recorded_step_append_v1(src,jsonb_build_object('state','DISPATCHED','action','repair',
    'recorded_error',c,'effect_authority',false));
 h:=r#>'{order,ekb,repair}';
 IF h->>'code' IS DISTINCT FROM 'HARNESS-RECORDER-PIN-001' OR strpos(r#>>'{order,action}',h->>'prevention')=0
 THEN RAISE EXCEPTION 'Step recipe missing %',r; END IF;
 UPDATE public.lf_operation_execution_steps SET evidence_payload='{"pin":"current"}'
 WHERE execution_id='replay' AND step_id='step' RETURNING evidence_payload INTO m;
 src.decision_material:='{"decision":"ALLOW"}';
 rb:=private.lf_d07_recorded_step_append_v1(src,(r->'order')||jsonb_build_object('state','STEP_REVALIDATED',
   'normative_pass',true,'revalidated_evidence_sha256',private.lf_sha256_jsonb_v1(m)));
 IF NOT EXISTS (SELECT 1 FROM private.lf_execution_transition_receipts_v1 t
  WHERE t.receipt_sha256=rb->>'receipt_sha256' AND t.receipt_sha256=private.lf_sha256_jsonb_v1(t.decision_material)
    AND t.decision_material#>>'{d07_step_recovery,ekb_used,code}'=h->>'code'
    AND t.decision_material#>>'{d07_step_recovery,ekb_used,delta_ref}'=h->>'delta_ref'
    AND t.decision_material#>>'{d07_step_recovery,ekb_used,observed_delta_ref}'=
      concat(private.lf_sha256_jsonb_v1('{"pin":"stale"}'),'...',private.lf_sha256_jsonb_v1(m)))
 THEN RAISE EXCEPTION 'Step receipt delta missing %',rb; END IF;
 RAISE NOTICE 'D07 STEP_REVALIDATED % % %',h->>'code',h->>'delta_ref',rb->>'receipt_sha256';
END $test$;
ROLLBACK;
