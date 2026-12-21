"""Emit SQL for an empty isolated PostgreSQL 17 database. Pipe to psql -v ON_ERROR_STOP=1."""
from pathlib import Path

root = Path(__file__).resolve().parents[3]
migrations = root / "supabase/migrations"
base, = migrations.glob("*_lf_d07_recorded_step_recovery_v1.sql")
candidate, = migrations.glob("*_lf_d07_enforced_receipts_v1.sql")
signature = "FUNCTION public.lf_d07_recorded_step_recovery_v1("
source = base.read_text().split(signature, 1)[1].split("$function$;", 1)[0]
patch = candidate.read_text().split("DO $patch$", 1)[1].split("END $patch$;", 1)[0]
print(r"""BEGIN;
CREATE SCHEMA private;
CREATE SCHEMA plataforma;
CREATE TABLE public.lf_operation_execution(execution_id text,operation_code text,status text,manifest jsonb,started_at timestamptz);
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text,step_order int,status text,evidence_payload jsonb,evidence_ref text,created_by_execution_id text);
CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text,step_id text,step_order int,judge_code text,status text,blocked_result_value text,return_result_value text,clean_result_value text);
CREATE TABLE private.lf_execution_transition_receipts_v1(execution_id text,step_id text,seq bigint,decision_material jsonb,receipt_sha256 text,recorded_at timestamptz,event text,decision text);
CREATE TABLE private.lf_harness_dispatch_v1(dispatch_id bigint,lane text,status text,cursor_step text);
CREATE TABLE private.lf_execution_pins_v1(execution_id text,pin_key text);
CREATE TABLE private.lf_harness_deadline_policy_v1(active boolean,applies_to_started_after timestamptz,max_idle interval,lane text,operation_code text);
CREATE TABLE plataforma.config_global(scope text,config_key text,value_status text,value_type text,config_value text);
CREATE FUNCTION private.lf_sha256_jsonb_v1(jsonb) RETURNS text LANGUAGE sql AS $$SELECT encode(sha256(convert_to($1::text,'UTF8')),'hex')$$;
CREATE FUNCTION private.lf_d07_recorded_step_latest_v1(text,text) RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
CREATE FUNCTION private.lf_d07_recorded_step_scope_v1(text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"lane":"test","owner":"owner"}'::jsonb$$;
CREATE FUNCTION private.lf_execution_cursor_v1(text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"next_step":"step"}'::jsonb$$;
CREATE FUNCTION private.lf_d07_recorded_step_append_v1(private.lf_execution_transition_receipts_v1,jsonb) RETURNS jsonb LANGUAGE sql AS $$SELECT $2$$;
INSERT INTO public.lf_operation_execution VALUES('exec','op','IN_PROGRESS','{}',now());
INSERT INTO public.lf_operation_execution_steps VALUES('exec','step',1,'BLOCKED',jsonb_build_object('core_recorder','lf_record_operation_step_core_v1','derived_by_judge','j','attempt_history',jsonb_build_array(jsonb_build_object('at',now(),'outcome','BLOCKED','code','FIX','evidence_ref','ref'))),'ref','owner');
INSERT INTO public.lf_operation_step_judge_bindings VALUES('op','step',1,'j','ACTIVE_ENFORCEMENT','BLOCKED','RETURN','PASS');
INSERT INTO private.lf_harness_deadline_policy_v1 VALUES(true,NULL,'20 minutes',NULL,NULL);
INSERT INTO plataforma.config_global VALUES('NUCLEO','D07_REPAIR_MAX_ATTEMPTS','REAL','INTEGER','3');
""")
print("CREATE " + signature + source + "$function$;")
print("DO $patch$" + patch + "END $patch$;")
print(r"""DO $tests$
DECLARE m jsonb; h text; result jsonb; t record; failures text[]:='{}';
BEGIN
 FOR t IN SELECT * FROM (VALUES ('SHADOW',false,true),('ENFORCED',true,true),('SHADOW',true,false),('ENFORCED',false,false),('UNKNOWN',true,false),('MISMATCH',true,false),('TAMPER',true,false),('STALE',true,false)) a(mode,applied,ok) LOOP
 DELETE FROM private.lf_execution_transition_receipts_v1;
 m:=jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1','operation_code','op','execution_id','exec','step_id',CASE WHEN t.mode='MISMATCH' THEN 'other' ELSE 'step' END,'decision','BLOCK','event','ENTER','effect_authority',false,'recorder_observation',jsonb_build_object('mode',CASE WHEN t.mode IN ('MISMATCH','TAMPER','STALE') THEN 'ENFORCED' ELSE t.mode END,'applied',t.applied));
 h:=private.lf_sha256_jsonb_v1(m);
 INSERT INTO private.lf_execution_transition_receipts_v1 VALUES ('exec','step',1,CASE WHEN t.mode='TAMPER' THEN m||'{"modified":true}' ELSE m END,h,now(),'ENTER','BLOCK');
 IF t.mode='STALE' THEN
 m:=m||'{"new":true}';
 INSERT INTO private.lf_execution_transition_receipts_v1 VALUES ('exec','step',2,m,private.lf_sha256_jsonb_v1(m),now(),'ENTER','BLOCK');
 END IF;
 result:=public.lf_d07_recorded_step_recovery_v1('exec','step',h);
 IF (t.ok AND (result->>'state' IS DISTINCT FROM 'OFFERED' OR result->>'execution_id' IS DISTINCT FROM 'exec' OR result->>'step_id' IS DISTINCT FROM 'step' OR result->>'source_d06_receipt_sha256' IS DISTINCT FROM h OR nullif(result->>'action','') IS NULL OR (result->>'deadline')::timestamptz IS DISTINCT FROM now()+interval '20 minutes')) OR (NOT t.ok AND result IS NOT NULL) THEN failures:=array_append(failures,t.mode||':'||coalesce(result::text,'NULL')); END IF;
 END LOOP;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION 'D07 failures %',failures; END IF;
 RAISE NOTICE 'D07_PG17_PASS 8/8';
END $tests$;
SELECT 'D07_PG17_PASS_8'::text;
ROLLBACK;
SELECT to_regclass('private.lf_execution_transition_receipts_v1') IS NULL AS rolled_back;
""")
