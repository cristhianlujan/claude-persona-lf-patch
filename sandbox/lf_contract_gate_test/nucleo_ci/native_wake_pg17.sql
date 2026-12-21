CREATE SCHEMA private;
CREATE SCHEMA plataforma;
CREATE SCHEMA net;
CREATE SCHEMA extensions;
CREATE SCHEMA vault;
DO $$ BEGIN
 IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
 IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
 IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role; END IF;
END $$;
CREATE TABLE private.lf_harness_dispatch_config_v1(config_id int,enabled bool,sweep_limit int,claim_ttl interval,tick_retention interval);
INSERT INTO private.lf_harness_dispatch_config_v1 VALUES(1,true,500,'2 hours','14 days');
CREATE TABLE private.lf_harness_dispatch_ticks_v1(tick_id bigserial,ticked_at timestamptz default clock_timestamp(),counts jsonb,enqueued int,released int,pruned int,duration_ms numeric,escalated int);
CREATE TABLE private.lf_harness_dispatch_v1(dispatch_id bigint,execution_id text,operation_code text,cursor_step text,lane text,classification text,status text,claimed_by text,claimed_at timestamptz,created_at timestamptz default now(),closed_at timestamptz);
CREATE TABLE private.lf_harness_execution_escalation_v1(execution_id text,resolved_at timestamptz);
CREATE TABLE private.lf_harness_deadline_policy_v1(active bool,lane text,operation_code text,max_idle interval,max_unclaimed interval,applies_to_started_after timestamptz);
INSERT INTO private.lf_harness_deadline_policy_v1 VALUES(true,null,null,'24 hours','2 hours',null);
CREATE TABLE public.lf_operation_execution(execution_id text,operation_code text,status text,target_repo text,started_at timestamptz default now(),lease_expires_at timestamptz);
CREATE TABLE private.lf_execution_transition_receipts_v1(execution_id text,step_id text,recorded_at timestamptz,decision_material jsonb,receipt_sha256 text);
CREATE TABLE plataforma.config_global(scope text,config_key text,config_value text,value_status text,value_type text);
INSERT INTO plataforma.config_global VALUES('NUCLEO','D07_REPAIR_MAX_ATTEMPTS','3','REAL','INTEGER');
CREATE TABLE net._http_response(id bigint,status_code int);
CREATE TABLE vault.decrypted_secrets(name text,decrypted_secret text);
CREATE FUNCTION extensions.hmac(text,text,text) RETURNS bytea LANGUAGE sql AS $$ SELECT sha256(convert_to($1,'UTF8')) $$;
CREATE FUNCTION net.http_post(url text,headers jsonb,body jsonb,timeout_milliseconds int) RETURNS bigint LANGUAGE sql AS $$ SELECT ($2->>'x-lf-tick')::bigint $$;
CREATE FUNCTION private.lf_execution_lane_v1(text) RETURNS text LANGUAGE sql AS $$ SELECT 'GPT_NATIVE'::text $$;
CREATE FUNCTION private.lf_execution_pin_current_v1(text,text) RETURNS TABLE(pin_key text,pin_payload jsonb) LANGUAGE sql AS $$ SELECT 'GPT_NATIVE'::text,jsonb_build_object('owner',$1) $$;
CREATE FUNCTION private.lf_d07_ci_latest_v1(text,text) RETURNS jsonb LANGUAGE sql AS $$ SELECT null::jsonb $$;
CREATE FUNCTION private.lf_d07_recorded_step_latest_v1(text,text) RETURNS jsonb LANGUAGE sql AS $$ SELECT jsonb_build_object('receipt_sha256',receipt_sha256,'order',decision_material->'d07_step_recovery') FROM private.lf_execution_transition_receipts_v1 WHERE execution_id=$1 AND step_id=$2 $$;
CREATE FUNCTION private.lf_harness_deadline_judge_v1(int) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"escalated":0}'::jsonb $$;
CREATE FUNCTION public.lf_harness_dispatch_enqueue_v1(int) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"enqueued":0}'::jsonb $$;
CREATE OR REPLACE FUNCTION private.lf_harness_dispatch_tick_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE c private.lf_harness_dispatch_config_v1; t0 timestamptz := clock_timestamp(); rel int := 0; pr int := 0; r jsonb; j jsonb;
BEGIN
 SELECT * INTO c FROM private.lf_harness_dispatch_config_v1 WHERE config_id=1;
 IF NOT FOUND OR NOT c.enabled THEN RETURN jsonb_build_object('outcome','DISABLED'); END IF;
 -- Retire terminal dispatches immediately. Release stale claims: the claimant is gone (no live lease) and the TTL passed. History is kept (SUPERSEDED).
 UPDATE private.lf_harness_dispatch_v1 d SET status='SUPERSEDED',closed_at=clock_timestamp()
 WHERE d.status IN ('QUEUED','CLAIMED') AND EXISTS (
   SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=d.execution_id AND e.status<>'IN_PROGRESS')
 OR (d.status='CLAIMED' AND d.claimed_at<clock_timestamp()-c.claim_ttl
 AND NOT EXISTS (SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=d.execution_id
   AND e.lease_expires_at IS NOT NULL AND e.lease_expires_at>clock_timestamp()));
 GET DIAGNOSTICS rel = ROW_COUNT;
 j := private.lf_harness_deadline_judge_v1(c.sweep_limit);
 r := public.lf_harness_dispatch_enqueue_v1(c.sweep_limit);
 DELETE FROM private.lf_harness_dispatch_ticks_v1 WHERE ticked_at<clock_timestamp()-c.tick_retention;
 GET DIAGNOSTICS pr = ROW_COUNT;
 INSERT INTO private.lf_harness_dispatch_ticks_v1(enqueued,released,pruned,counts,duration_ms,escalated)
 VALUES ((r->>'enqueued')::int,rel,pr,coalesce(r->'counts','{}'::jsonb),round(extract(epoch FROM clock_timestamp()-t0)*1000,3),(j->>'escalated')::int);
 RETURN jsonb_build_object('outcome','TICKED','enqueued',(r->>'enqueued')::int,'released',rel,'pruned',pr,'counts',r->'counts',
   'escalated',(j->>'escalated')::int,'escalated_by_cause',j->'by_cause');
END $function$
;
-- CANDIDATE
DO $test$
DECLARE id0 text:='EXEC-PROFILE-GATE2-'||repeat('A',24); step0 text:='context_admission'; errors text[]:='{}'; job jsonb;
BEGIN
 INSERT INTO public.lf_operation_execution VALUES(id0,'EJECUCION_PERFIL_LF','IN_PROGRESS','cristhianlujan/claude-persona-lf-patch');
 INSERT INTO private.lf_harness_dispatch_v1 VALUES(1,id0,'EJECUCION_PERFIL_LF',step0,'GPT_NATIVE','RESUME_SAME_EXECUTION','QUEUED');
 PERFORM private.lf_harness_dispatch_tick_v1();
 IF public.lf_native_wake_take_v1(1) IS NOT NULL THEN errors:=array_append(errors,'missing secret'); END IF;
 INSERT INTO vault.decrypted_secrets VALUES('LF_HARNESS_WAKE_SECRET',repeat('a',64));
 UPDATE public.lf_operation_execution SET lease_expires_at=now()+interval '1 hour';
 PERFORM private.lf_harness_dispatch_tick_v1();
 IF public.lf_native_wake_take_v1(2) IS NOT NULL THEN errors:=array_append(errors,'lease'); END IF;
 UPDATE public.lf_operation_execution SET lease_expires_at=null;
 PERFORM private.lf_harness_dispatch_tick_v1();
 job:=public.lf_native_wake_take_v1(3);
 IF job->>'kind' IS DISTINCT FROM 'RESUME' OR public.lf_native_wake_take_v1(3) IS NOT NULL THEN errors:=array_append(errors,'resume/replay'); END IF;
 INSERT INTO net._http_response VALUES(3,200);
 UPDATE private.lf_harness_dispatch_ticks_v1 SET ticked_at=now()-interval '10 minutes';
 PERFORM private.lf_harness_dispatch_tick_v1();
 IF public.lf_native_wake_take_v1(4) IS NOT NULL THEN errors:=array_append(errors,'duplicate'); END IF;

 INSERT INTO private.lf_execution_transition_receipts_v1 VALUES(id0,step0,now(),jsonb_build_object('d07_step_recovery',jsonb_build_object('state','OFFERED','deadline',now()+interval '1 hour','source_d06_receipt_sha256',repeat('b',64),'budget',jsonb_build_object('remaining',2))),'r');
 PERFORM private.lf_harness_dispatch_tick_v1();
 IF public.lf_native_wake_take_v1(5)->>'kind' IS DISTINCT FROM 'REPAIR' THEN errors:=array_append(errors,'repair'); END IF;
 IF NOT EXISTS(SELECT FROM private.lf_harness_dispatch_v1 WHERE status='QUEUED') THEN errors:=array_append(errors,'claim handoff'); END IF;
 DELETE FROM private.lf_harness_dispatch_v1;
 INSERT INTO private.lf_harness_dispatch_v1 VALUES(2,id0,'EJECUCION_PERFIL_LF',step0,'GPT_NATIVE','RESUME_SAME_EXECUTION','CLAIMED',id0,now());
 UPDATE private.lf_execution_transition_receipts_v1 SET decision_material=jsonb_set(jsonb_set(decision_material,'{d07_step_recovery,state}','"DISPATCHED"'),'{d07_step_recovery,dispatch_id}','2');
 PERFORM private.lf_harness_dispatch_tick_v1();
 IF public.lf_native_wake_take_v1(6)->>'kind' IS DISTINCT FROM 'RESUME' THEN errors:=array_append(errors,'same cursor'); END IF;
 UPDATE private.lf_harness_dispatch_ticks_v1 SET ticked_at=now()-interval '10 minutes';
 PERFORM private.lf_harness_dispatch_tick_v1();
 IF public.lf_native_wake_take_v1(7) IS NOT NULL THEN errors:=array_append(errors,'budget'); END IF;
 IF cardinality(errors)>0 THEN RAISE EXCEPTION 'Review wake eligibility %',errors; END IF;
END $test$;
