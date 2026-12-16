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
ROLLBACK;
