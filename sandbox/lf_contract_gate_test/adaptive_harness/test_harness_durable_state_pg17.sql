\set ON_ERROR_STOP on
SELECT current_database()='lf_step_attempts_shadow_sandbox'
 AND current_setting('server_version_num')::integer BETWEEN 170000 AND 179999 AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
BEGIN;
DO $t$
DECLARE r jsonb;
BEGIN
 r:=public.lf_harness_execution_state_v1('EXEC-INC-3');
 IF r->>'state' IS DISTINCT FROM 'UNMAPPED' OR r->>'resumable' IS DISTINCT FROM 'false' THEN
  RAISE EXCEPTION 'C4_BASELINE_NOT_REPRODUCED:%',r; END IF;
 RAISE NOTICE 'LF_HARNESS_C4_LEGACY_STATE_BASELINE_REPRODUCED';
END $t$;
\i :candidate_state
DO $t$
DECLARE r jsonb;p jsonb; id text; n int:=0; prev jsonb; oldpath text; old_status text; total bigint;
BEGIN
 FOR id IN SELECT unnest(ARRAY['EXEC-INC-1','EXEC-INC-2','EXEC-INC-3']) LOOP
  r:=public.lf_harness_execution_state_v1(id);p:=public.lf_harness_recovery_plan_v1(id);
  IF r->>'state_basis'<>'CANONICAL_EXECUTION_PINS' OR r->>'state'<>'READY'
   OR r->>'resumable'<>'true' OR r->>'cursor_step' IS DISTINCT FROM p->>'cursor'
   OR r->>'effect_authority'<>'false' THEN RAISE EXCEPTION 'C4_CANONICAL:%:%',id,r;END IF;
  n:=n+1;
 END LOOP;
 r:=public.lf_harness_execution_state_v1('EXEC-G-A2');
 IF r->>'cursor_step'<>'compose' OR r->>'resumable'<>'true' THEN RAISE EXCEPTION 'C4_SECOND_OPERATION:%',r;END IF;n:=n+1;
 r:=public.lf_harness_execution_state_v1('EXEC-G-UNADMITTED');
 IF r->>'state'<>'ADMIT_REQUIRED' OR r->>'resumable'<>'false' THEN RAISE EXCEPTION 'C4_UNPINNED:%',r;END IF;n:=n+1;
 UPDATE public.lf_operation_execution SET lease_owner='fixture:owner',lease_expires_at=clock_timestamp()+interval '1 hour',lease_fence=3 WHERE execution_id='EXEC-INC-3';
 r:=public.lf_harness_execution_state_v1('EXEC-INC-3');
 IF r#>>'{lease,held}'<>'true' OR r#>>'{lease,fence}'<>'3' OR r->>'resumable'<>'false' THEN RAISE EXCEPTION 'C4_LIVE_LEASE:%',r;END IF;n:=n+1;
 UPDATE public.lf_operation_execution SET lease_expires_at=clock_timestamp()-interval '1 second' WHERE execution_id='EXEC-INC-3';
 r:=public.lf_harness_execution_state_v1('EXEC-INC-3');
 IF r#>>'{lease,held}'<>'false' OR r->>'resumable'<>'true' OR r->>'cursor_step'<>'authorize' THEN RAISE EXCEPTION 'C4_EXPIRED_LEASE:%',r;END IF;n:=n+1;
 -- A scoped pin mismatch must not be advertised as resumable.
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
 SELECT execution_id,'EFFECT_SCOPE',operation_code,private.lf_sha256_jsonb_v1(private.lf_effect_scope_v1(e)),private.lf_effect_scope_v1(e),'E1'
 FROM public.lf_operation_execution e WHERE execution_id='EXEC-INC-3';
 UPDATE public.lf_operation_execution SET target_path='fixture-changed' WHERE execution_id='EXEC-INC-3';
 r:=public.lf_harness_execution_state_v1('EXEC-INC-3');
 IF r->>'state'<>'SUCCESSOR_REQUIRED' OR r->>'resumable'<>'false' OR r#>>'{continuation,code}'<>'EFFECT_SCOPE_CHANGED' THEN RAISE EXCEPTION 'C4_SCOPE_DRIFT:%',r;END IF;n:=n+1;
 UPDATE public.lf_operation_execution SET target_path='incremental',status='COMPLETED' WHERE execution_id='EXEC-INC-3';
 r:=public.lf_harness_execution_state_v1('EXEC-INC-3');
 IF r->>'resumable'<>'false' OR r#>>'{continuation,decision}'<>'NOT_CONTINUABLE' THEN RAISE EXCEPTION 'C4_TERMINAL:%',r;END IF;n:=n+1;
 r:=public.lf_harness_execution_state_v1('EXEC-HIST');
 IF r->>'state_basis'<>'LEGACY_STATE_MAP' THEN RAISE EXCEPTION 'C4_LEGACY_COMPAT:%',r;END IF;n:=n+1;
 r:=public.lf_harness_execution_state_v1('absent-fixture');
 IF r->>'state'<>'NOT_FOUND' OR r->>'resumable'<>'false' THEN RAISE EXCEPTION 'C4_ABSENT:%',r;END IF;n:=n+1;
 IF has_function_privilege('anon','public.lf_harness_execution_state_v1(text)','EXECUTE') OR NOT has_function_privilege('service_role','public.lf_harness_execution_state_v1(text)','EXECUTE') THEN RAISE EXCEPTION 'C4_ACL_CHANGED'; END IF;n:=n+1;
 RAISE NOTICE 'LF_HARNESS_C4_CANONICAL_DURABLE_STATE_PG17_PASS %/12 fixture_only=true effect_authority=false',n;
END $t$;
ROLLBACK;
