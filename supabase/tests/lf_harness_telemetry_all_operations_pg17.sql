\set ON_ERROR_STOP on
-- Medición para todas las operaciones. Runs after the governed reuse fixture; everything is rolled back.
SELECT current_database()='lf_step_attempts_shadow_sandbox'
 AND current_setting('server_version_num')::integer >= 170000
 AND current_setting('server_version_num')::integer < 180000
 AND to_regclass('private.lf_operation_step_attempts_v1') IS NOT NULL AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
BEGIN;
\i :migration_honest
CREATE TEMP TABLE allops_cases(label text) ON COMMIT DROP;
INSERT INTO allops_cases VALUES ('PLAN_BEFORE'),('PLAN_AFTER'),('OBSERVED'),('REPORTED'),('INVALID'),('INSCOPE');
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,request_sha256)
SELECT 'EXEC-ALLOPS-'||v.label,e.operation_code,e.target_type,e.target_code,e.target_repo,e.target_path,e.status,e.manifest,e.request_sha256
FROM allops_cases v JOIN public.lf_operation_execution e ON e.execution_id='EXEC-G-A1';
INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
SELECT 'EXEC-ALLOPS-'||v.label,p.pin_kind,p.pin_key,p.pin_sha256,p.pin_payload,p.stage
FROM allops_cases v JOIN private.lf_execution_pins_v1 p ON p.execution_id='EXEC-G-A1';
-- Take the fixture operation out of the reuse scope so it behaves like any other operation.
UPDATE private.lf_harness_shadow_scope_v1 SET enabled=false
 WHERE operation_code=(SELECT operation_code FROM public.lf_operation_execution WHERE execution_id='EXEC-G-A1');
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
VALUES('EXEC-ALLOPS-PLAN_BEFORE',1,'compose','STEP_FAIL','fixture://before','{"x":1,"blocking_codes":["X_FAIL"]}');
CREATE TEMP TABLE allops_plan_before ON COMMIT DROP AS SELECT public.lf_harness_recovery_plan_v1('EXEC-ALLOPS-PLAN_BEFORE') AS plan;
\i :migration_allops
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
VALUES
 ('EXEC-ALLOPS-PLAN_AFTER',1,'compose','STEP_FAIL','fixture://before','{"x":1,"blocking_codes":["X_FAIL"]}'),
 ('EXEC-ALLOPS-OBSERVED',1,'compose','STEP_CLEAN_PASS','fixture://observed','{"x":1,"harness_telemetry":{"transport":{"request_body_bytes":4096,"edge_ms":25,"edge_reads":2}}}'),
 ('EXEC-ALLOPS-REPORTED',1,'compose','STEP_CLEAN_PASS','fixture://reported','{"x":2,"harness_telemetry":{"worker":{"tokens_in":800,"tokens_out":90,"model_calls":1,"ms":11},"judge":{"tokens_out":5}}}'),
 ('EXEC-ALLOPS-INVALID',1,'compose','STEP_CLEAN_PASS','fixture://invalid','{"x":3,"harness_telemetry":{"transport":{"request_body_bytes":"big","edge_reads":1}}}');
UPDATE private.lf_harness_shadow_scope_v1 SET enabled=true
 WHERE operation_code=(SELECT operation_code FROM public.lf_operation_execution WHERE execution_id='EXEC-G-A1');
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
VALUES('EXEC-ALLOPS-INSCOPE',1,'compose','STEP_CLEAN_PASS','fixture://inscope','{"x":1}');
DO $t$
DECLARE t private.lf_operation_step_telemetry_v1%ROWTYPE; fails text[] := '{}'; n integer := 0; total constant integer := 7;
 p0 text; p1 text; ov numeric; blocked boolean := false;
BEGIN
 -- 1 Out-of-scope step writes succeed and land only in the measurement table.
 IF (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id IN ('EXEC-ALLOPS-OBSERVED','EXEC-ALLOPS-REPORTED','EXEC-ALLOPS-INVALID','EXEC-ALLOPS-PLAN_AFTER'))=4
  AND (SELECT count(*) FROM private.lf_operation_step_telemetry_v1 WHERE execution_id IN ('EXEC-ALLOPS-OBSERVED','EXEC-ALLOPS-REPORTED','EXEC-ALLOPS-INVALID','EXEC-ALLOPS-PLAN_AFTER'))=4
  AND NOT EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 WHERE execution_id IN ('EXEC-ALLOPS-OBSERVED','EXEC-ALLOPS-REPORTED','EXEC-ALLOPS-INVALID','EXEC-ALLOPS-PLAN_AFTER'))
 THEN n:=n+1; ELSE fails:=fails||'OUT_OF_SCOPE_ROUTING'::text; END IF;
 -- 2 Harness-observed only: no tokens invented.
 SELECT * INTO STRICT t FROM private.lf_operation_step_telemetry_v1 WHERE execution_id='EXEC-ALLOPS-OBSERVED';
 IF t.telemetry_source='HARNESS_OBSERVED' AND t.tokens_source IS NULL AND t.tokens_out IS NULL AND t.tokens_in IS NULL
  AND t.context_bytes_in=4096 AND t.edge_ms=25 AND t.context_reads=2 AND t.evidence_bytes>0 AND t.outcome IN ('CLEAN','OTHER')
 THEN n:=n+1; ELSE fails:=fails||('OBSERVED:'||to_jsonb(t)::text); END IF;
 -- 3 Agent-reported tokens are labeled as such.
 SELECT * INTO STRICT t FROM private.lf_operation_step_telemetry_v1 WHERE execution_id='EXEC-ALLOPS-REPORTED';
 IF t.telemetry_source='HARNESS_OBSERVED_AND_AGENT_REPORTED' AND t.tokens_source='AGENT_REPORTED'
  AND t.tokens_in=800 AND t.tokens_out=90 AND t.model_calls=1 AND t.worker_ms=11 AND t.judge_tokens_out=5
 THEN n:=n+1; ELSE fails:=fails||('REPORTED:'||to_jsonb(t)::text); END IF;
 -- 4 Invalid telemetry never blocks and says how to fix it.
 SELECT * INTO STRICT t FROM private.lf_operation_step_telemetry_v1 WHERE execution_id='EXEC-ALLOPS-INVALID';
 IF t.context_reads=1 AND t.context_bytes_in IS NULL
  AND t.telemetry_findings @> '[{"code":"HARNESS_TELEMETRY_INVALID_FIELDS","fields":["transport.request_body_bytes"]}]'::jsonb
  AND length(t.telemetry_findings->0->>'how')>0
 THEN n:=n+1; ELSE fails:=fails||('INVALID:'||to_jsonb(t)::text); END IF;
 -- 5 Operations in the reuse scope keep using the ledger only.
 IF EXISTS (SELECT 1 FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-ALLOPS-INSCOPE')
  AND NOT EXISTS (SELECT 1 FROM private.lf_operation_step_telemetry_v1 WHERE execution_id='EXEC-ALLOPS-INSCOPE')
 THEN n:=n+1; ELSE fails:=fails||'IN_SCOPE_ROUTING'::text; END IF;
 -- 6 Recovery plan (and its failure guidance) is identical with and without measurement.
 SELECT plan::text INTO p0 FROM allops_plan_before;
 p1 := replace(public.lf_harness_recovery_plan_v1('EXEC-ALLOPS-PLAN_AFTER')::text,'EXEC-ALLOPS-PLAN_AFTER','EXEC-ALLOPS-PLAN_BEFORE');
 IF p0 IS NOT DISTINCT FROM p1 THEN n:=n+1; ELSE fails:=fails||('RECOVERY_PLAN_CHANGED:'||coalesce(p0,'null')||' vs '||coalesce(p1,'null')); END IF;
 -- 7 Measurement is append-only.
 BEGIN
  UPDATE private.lf_operation_step_telemetry_v1 SET step_status='X' WHERE execution_id='EXEC-ALLOPS-OBSERVED';
 EXCEPTION WHEN OTHERS THEN blocked := SQLERRM LIKE 'LF_HARNESS_APPEND_ONLY%';
 END;
 IF blocked THEN n:=n+1; ELSE fails:=fails||'NOT_APPEND_ONLY'::text; END IF;
 SELECT round(avg(harness_overhead_ms),3) INTO ov FROM private.lf_operation_step_telemetry_v1 WHERE execution_id LIKE 'EXEC-ALLOPS-%';
 RAISE NOTICE 'LF_HARNESS_TELEMETRY_ALL_OPS_OVERHEAD avg_ms=%', ov;
 IF cardinality(fails) > 0 THEN
  RAISE EXCEPTION 'LF_HARNESS_TELEMETRY_ALL_OPS_PG17_FAIL %/% failures=%', n, total, to_jsonb(fails);
 END IF;
 RAISE NOTICE 'LF_HARNESS_TELEMETRY_ALL_OPS_PG17_PASS %/% fixture_only=true effect_authority=false', n, total;
END $t$;

-- PG08 extends the same isolated measurement fixture; old 7/7 remains mandatory.
-- Resolve by suffix because Merge Train owns timestamps, not by a fixed version.
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,request_sha256)
SELECT 'EXEC-PG08-'||v.label,'EJECUCION_PERFIL_LF',e.target_type,e.target_code,'fixture/lf',e.target_path,e.status,e.manifest,e.request_sha256
FROM (VALUES ('BASE'),('MEASURED'),('INVALID'),('FOREIGN'),('UNTRUSTED'),('ZERO'),('RPC_MISMATCH'),('LEGACY'),('MALFORMED'),('FOREIGN_REPO'),('PREPARE'),('SEMANTIC')) v(label)
CROSS JOIN public.lf_operation_execution e WHERE e.execution_id='EXEC-G-A1';
CREATE FUNCTION pg_temp.pg08_header(p_exec text,p_step text,p_rpc text,p_reads jsonb,p_ms jsonb,p_sha text,
 p_role text DEFAULT 'service_role',p_repo text DEFAULT 'fixture/lf') RETURNS void LANGUAGE plpgsql AS $test$
BEGIN
 PERFORM set_config('request.jwt.claims',jsonb_build_object('role',p_role)::text,true);
 PERFORM set_config('request.headers',jsonb_build_object(
  'x-lf-oidc-repository',p_repo,'x-lf-oidc-run','12345','x-lf-rpc-sha256',p_sha,
  'x-lf-harness-telemetry',jsonb_build_object('execution_id',p_exec,'step_id',p_step,'rpc',p_rpc,
   'edge_reads',p_reads,'edge_ms',p_ms)::text)::text,true);
END $test$;

SELECT pg_temp.pg08_header('EXEC-PG08-BASE','execute_profile','lf_profile_native_bridge_record_output_v1','2','25',repeat('a',64));
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
 VALUES('EXEC-PG08-BASE',50,'execute_profile','STEP_CLEAN_PASS','fixture://pg08','{"artifact":1}');
-- Same fixed payload and header values at equal volume, before and after.
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,request_sha256)
SELECT 'EXEC-PG08-'||v.phase||'-'||i,'EJECUCION_PERFIL_LF',e.target_type,e.target_code,'fixture/lf',e.target_path,e.status,e.manifest,e.request_sha256
FROM (VALUES ('PERF-BEFORE'),('PERF-AFTER')) v(phase) CROSS JOIN generate_series(1,12) i
CROSS JOIN public.lf_operation_execution e WHERE e.execution_id='EXEC-G-A1';
DO $benchbefore$
DECLARE x int;
BEGIN
 FOR x IN 1..12 LOOP
  PERFORM pg_temp.pg08_header('EXEC-PG08-PERF-BEFORE-'||x,'execute_profile','lf_profile_native_bridge_record_output_v1','2','25',repeat('c',64));
  INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
   VALUES ('EXEC-PG08-PERF-BEFORE-'||x,50,'execute_profile','STEP_CLEAN_PASS','fixture://pg08','{"artifact":1}');
 END LOOP;
END $benchbefore$;
\set pg08_migration `printf '%s' supabase/migrations/*_lf_harness_profile_rpc_telemetry_v1.sql`
\i :pg08_migration
DO $benchafter$
DECLARE x int;
BEGIN
 FOR x IN 1..12 LOOP
  PERFORM pg_temp.pg08_header('EXEC-PG08-PERF-AFTER-'||x,'execute_profile','lf_profile_native_bridge_record_output_v1','2','25',repeat('c',64));
  INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
   VALUES ('EXEC-PG08-PERF-AFTER-'||x,50,'execute_profile','STEP_CLEAN_PASS','fixture://pg08','{"artifact":1}');
 END LOOP;
END $benchafter$;



SELECT pg_temp.pg08_header('EXEC-PG08-MEASURED','execute_profile','lf_profile_native_bridge_record_output_v1','2','25',repeat('a',64));
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
 VALUES ('EXEC-PG08-MEASURED',50,'execute_profile','STEP_CLEAN_PASS','fixture://pg08','{"artifact":1}'),
 ('EXEC-PG08-MEASURED',60,'output_validate','STEP_CLEAN_PASS','fixture://pg08','{"artifact":2}');
-- Identical replay must not create a row; a changed same-RPC attempt may be
-- recorded but cannot count that same pre-dispatch observation again.
UPDATE public.lf_operation_execution_steps SET evidence_payload=evidence_payload
 WHERE execution_id='EXEC-PG08-MEASURED' AND step_id='execute_profile';
UPDATE public.lf_operation_execution_steps SET evidence_payload='{"artifact":3}'
 WHERE execution_id='EXEC-PG08-MEASURED' AND step_id='execute_profile';
-- Real different RPC receipt: a new attempt with fresh observation.
SELECT pg_temp.pg08_header('EXEC-PG08-MEASURED','execute_profile','lf_profile_native_bridge_record_output_v1','1','17',repeat('b',64));
UPDATE public.lf_operation_execution_steps SET evidence_payload='{"artifact":4}'
 WHERE execution_id='EXEC-PG08-MEASURED' AND step_id='execute_profile';

SELECT pg_temp.pg08_header('EXEC-PG08-INVALID','execute_profile','lf_profile_native_bridge_record_output_v1','"bad"','-4',repeat('c',64));
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
 VALUES ('EXEC-PG08-INVALID',50,'execute_profile','STEP_CLEAN_PASS','fixture://pg08','{"artifact":1}');
SELECT pg_temp.pg08_header('EXEC-PG08-BASE','execute_profile','lf_profile_native_bridge_record_output_v1','2','25',repeat('d',64));
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
 VALUES ('EXEC-PG08-FOREIGN',50,'execute_profile','STEP_CLEAN_PASS','fixture://pg08','{"artifact":1}');
SELECT pg_temp.pg08_header('EXEC-PG08-UNTRUSTED','execute_profile','lf_profile_native_bridge_record_output_v1','2','25',repeat('e',64),'authenticated');
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
 VALUES ('EXEC-PG08-UNTRUSTED',50,'execute_profile','STEP_CLEAN_PASS','fixture://pg08','{"artifact":1}');
SELECT pg_temp.pg08_header('EXEC-PG08-ZERO','report_output','lf_profile_native_bridge_record_report_v1','0','0',repeat('f',64));
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
 VALUES ('EXEC-PG08-ZERO',80,'report_output','STEP_CLEAN_PASS','fixture://pg08','{"artifact":1}');
SELECT pg_temp.pg08_header('EXEC-PG08-RPC_MISMATCH','semantic_judge','lf_profile_native_bridge_record_report_v1','2','25',repeat('a',64));
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
 VALUES ('EXEC-PG08-RPC_MISMATCH',70,'semantic_judge','STEP_CLEAN_PASS','fixture://pg08','{"artifact":1}');
SELECT set_config('request.headers',jsonb_build_object('x-lf-oidc-repository','fixture/lf',
 'x-lf-oidc-run','12345','x-lf-rpc-sha256',repeat('a',64),'x-lf-harness-telemetry','{malformed')::text,true);
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
 VALUES ('EXEC-PG08-MALFORMED',50,'execute_profile','STEP_CLEAN_PASS','fixture://pg08','{"artifact":1}');
SELECT pg_temp.pg08_header('EXEC-PG08-FOREIGN_REPO','execute_profile','lf_profile_native_bridge_record_output_v1','2','25',repeat('c',64),'service_role','foreign/lf');
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
 VALUES ('EXEC-PG08-FOREIGN_REPO',50,'execute_profile','STEP_CLEAN_PASS','fixture://pg08','{"artifact":1}');
SELECT pg_temp.pg08_header('EXEC-PG08-PREPARE','context_admission','lf_profile_native_bridge_prepare_v1','3','10',repeat('d',64));
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
 VALUES ('EXEC-PG08-PREPARE',20,'profile_source_read','STEP_CLEAN_PASS','fixture://pg08','{"artifact":1}'),
 ('EXEC-PG08-PREPARE',45,'context_admission','STEP_CLEAN_PASS','fixture://pg08','{"artifact":1}');
SELECT pg_temp.pg08_header('EXEC-PG08-SEMANTIC','semantic_judge','lf_profile_native_bridge_record_semantic_v1','1','15',repeat('e',64));
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
 VALUES ('EXEC-PG08-SEMANTIC',70,'semantic_judge','STEP_CLEAN_PASS','fixture://pg08','{"artifact":1}');
SELECT set_config('request.headers','{}',true);
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
 VALUES ('EXEC-PG08-LEGACY',50,'execute_profile','STEP_CLEAN_PASS','fixture://pg08','{"artifact":1,"harness_telemetry":{"transport":{"edge_reads":4,"edge_ms":39}}}');

DO $pg08$
DECLARE fails text[] := '{}'; n int := 0; total constant int := 10; before_ms numeric; after_ms numeric;
BEGIN
 IF EXISTS (SELECT 1 FROM private.lf_operation_step_telemetry_v1 WHERE execution_id='EXEC-PG08-BASE' AND edge_ms IS NULL AND context_reads IS NULL)
 AND (SELECT evidence_payload FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-PG08-BASE')='{"artifact":1}'::jsonb
 THEN n:=n+1; ELSE fails:=fails||'BASELINE_MISSING'::text; END IF;
 IF EXISTS (SELECT 1 FROM private.lf_operation_step_telemetry_v1 WHERE execution_id='EXEC-PG08-MEASURED' AND step_id='execute_profile' AND attempt_no=1 AND edge_ms=25 AND context_reads=2 AND telemetry_source='HARNESS_OBSERVED' AND tokens_source IS NULL)
 THEN n:=n+1; ELSE fails:=fails||'MEASURED_MISSING'::text; END IF;
 IF EXISTS (SELECT 1 FROM private.lf_operation_step_telemetry_v1 WHERE execution_id='EXEC-PG08-MEASURED' AND step_id='output_validate' AND edge_ms IS NULL AND context_reads IS NULL)
 AND (SELECT evidence_payload FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-PG08-MEASURED' AND step_id='output_validate')='{"artifact":2}'::jsonb
 THEN n:=n+1; ELSE fails:=fails||'MULTI_STEP_DUPLICATED'::text; END IF;
 IF (SELECT count(*) FROM private.lf_operation_step_telemetry_v1 WHERE execution_id='EXEC-PG08-MEASURED' AND step_id='execute_profile')=3
 AND EXISTS (SELECT 1 FROM private.lf_operation_step_telemetry_v1 WHERE execution_id='EXEC-PG08-MEASURED' AND step_id='execute_profile' AND attempt_no=2 AND edge_ms IS NULL AND context_reads IS NULL)
 AND EXISTS (SELECT 1 FROM private.lf_operation_step_telemetry_v1 WHERE execution_id='EXEC-PG08-MEASURED' AND step_id='execute_profile' AND attempt_no=3 AND edge_ms=17 AND context_reads=1)
 AND (SELECT evidence_payload FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-PG08-MEASURED' AND step_id='execute_profile')='{"artifact":4}'::jsonb
 THEN n:=n+1; ELSE fails:=fails||'RETRY_OR_REPLAY'::text; END IF;
 IF (SELECT count(*) FROM private.lf_operation_step_telemetry_v1 WHERE execution_id IN ('EXEC-PG08-INVALID','EXEC-PG08-FOREIGN','EXEC-PG08-UNTRUSTED','EXEC-PG08-RPC_MISMATCH','EXEC-PG08-MALFORMED','EXEC-PG08-FOREIGN_REPO') AND edge_ms IS NULL AND context_reads IS NULL)=6
 THEN n:=n+1; ELSE fails:=fails||'UNTRUSTED_HEADER_OR_MISSING_ROW'::text; END IF;
 IF EXISTS (SELECT 1 FROM private.lf_operation_step_telemetry_v1 WHERE execution_id='EXEC-PG08-ZERO' AND edge_ms=0 AND context_reads=0)
 THEN n:=n+1; ELSE fails:=fails||'ZERO_NOT_PRESERVED'::text; END IF;
 IF EXISTS (SELECT 1 FROM private.lf_operation_step_telemetry_v1 WHERE execution_id='EXEC-PG08-LEGACY' AND edge_ms=39 AND context_reads=4)
 THEN n:=n+1; ELSE fails:=fails||'LEGACY_DRIFT'::text; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id LIKE 'EXEC-PG08-%' AND execution_id<>'EXEC-PG08-LEGACY' AND evidence_payload ? 'harness_telemetry')
 THEN n:=n+1; ELSE fails:=fails||'JUDGED_PAYLOAD_MUTATED'::text; END IF;
 IF EXISTS (SELECT 1 FROM private.lf_operation_step_telemetry_v1 WHERE execution_id='EXEC-PG08-PREPARE' AND step_id='profile_source_read' AND edge_ms IS NULL AND context_reads IS NULL)
 AND EXISTS (SELECT 1 FROM private.lf_operation_step_telemetry_v1 WHERE execution_id='EXEC-PG08-PREPARE' AND step_id='context_admission' AND edge_ms=10 AND context_reads=3)
 AND EXISTS (SELECT 1 FROM private.lf_operation_step_telemetry_v1 WHERE execution_id='EXEC-PG08-SEMANTIC' AND step_id='semantic_judge' AND edge_ms=15 AND context_reads=1)
 THEN n:=n+1; ELSE fails:=fails||'OTHER_BRIDGE_BINDINGS'::text; END IF;
 IF (SELECT count(*) FROM private.lf_operation_step_telemetry_v1 WHERE execution_id LIKE 'EXEC-PG08-PERF-BEFORE-%' AND edge_ms IS NULL AND context_reads IS NULL)=12
 AND (SELECT count(*) FROM private.lf_operation_step_telemetry_v1 WHERE execution_id LIKE 'EXEC-PG08-PERF-AFTER-%' AND edge_ms=25 AND context_reads=2)=12
 THEN n:=n+1; ELSE fails:=fails||'PAIRED_COVERAGE_DRIFT'::text; END IF;
 SELECT avg(harness_overhead_ms) INTO before_ms FROM private.lf_operation_step_telemetry_v1 WHERE execution_id LIKE 'EXEC-PG08-PERF-BEFORE-%';
 SELECT avg(harness_overhead_ms) INTO after_ms FROM private.lf_operation_step_telemetry_v1 WHERE execution_id LIKE 'EXEC-PG08-PERF-AFTER-%';
 RAISE NOTICE 'LF_PG08_RPC_TELEMETRY_FIXTURE_OVERHEAD baseline_mean_ms=% measured_mean_ms=% coverage_before=0/12 coverage_after=12/12 fixture_only=true',round(before_ms,3),round(after_ms,3);
 IF cardinality(fails)>0 THEN RAISE EXCEPTION 'LF_PG08_RPC_TELEMETRY_PG17_FAIL %/% failures=%',n,total,to_jsonb(fails); END IF;
 RAISE NOTICE 'LF_PG08_RPC_TELEMETRY_PG17_PASS %/% fixture_only=true effect_authority=false',n,total;
END $pg08$;
ROLLBACK;
