\set ON_ERROR_STOP on
-- Mejora 1 (medición honesta). Runs after the governed reuse fixture; everything is rolled back.
SELECT current_database()='lf_step_attempts_shadow_sandbox'
 AND current_setting('server_version_num')::integer >= 170000
 AND current_setting('server_version_num')::integer < 180000
 AND to_regclass('private.lf_operation_step_attempts_v1') IS NOT NULL AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
BEGIN;
CREATE TEMP TABLE honest_cases(label text, source_id text) ON COMMIT DROP;
INSERT INTO honest_cases VALUES ('HISTORIC','EXEC-G-A1'),('OBSERVED','EXEC-G-A1'),('REPORTED','EXEC-G-B1'),
 ('JUDGEONLY','EXEC-G-B1'),('ABSENT','EXEC-G-A1'),('INVALID','EXEC-G-B1');
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,request_sha256)
SELECT 'EXEC-HONEST-'||v.label,e.operation_code,e.target_type,e.target_code,e.target_repo,e.target_path,e.status,e.manifest,e.request_sha256
FROM honest_cases v JOIN public.lf_operation_execution e ON e.execution_id=v.source_id;
INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
SELECT 'EXEC-HONEST-'||v.label,p.pin_kind,p.pin_key,p.pin_sha256,p.pin_payload,p.stage
FROM honest_cases v JOIN private.lf_execution_pins_v1 p ON p.execution_id=v.source_id;
-- Historical row captured with the current (pre-migration) function.
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
VALUES('EXEC-HONEST-HISTORIC',1,'compose','STEP_CLEAN_PASS','fixture://historic','{"x":1}');
CREATE TEMP TABLE honest_before ON COMMIT DROP AS
 SELECT attempt_id, telemetry_source, tokens_out, avg(harness_overhead_ms) OVER () AS overhead_before
 FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-HONEST-HISTORIC';
\i :migration_honest
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
VALUES
 ('EXEC-HONEST-OBSERVED',1,'compose','STEP_CLEAN_PASS','fixture://observed','{"x":1,"harness_telemetry":{"worker":{},"judge":{},"transport":{"request_body_bytes":5120,"edge_ms":40,"edge_reads":3}}}'),
 ('EXEC-HONEST-REPORTED',1,'compose','STEP_CLEAN_PASS','fixture://reported','{"x":2,"harness_telemetry":{"worker":{"tokens_in":900,"tokens_out":120,"model_calls":1,"ms":15},"transport":{"request_body_bytes":2048,"edge_ms":30,"edge_reads":2}}}'),
 ('EXEC-HONEST-JUDGEONLY',1,'compose','STEP_CLEAN_PASS','fixture://judgeonly','{"x":3,"harness_telemetry":{"judge":{"tokens_out":7}}}'),
 ('EXEC-HONEST-ABSENT',1,'compose','STEP_CLEAN_PASS','fixture://absent','{"x":1}'),
 ('EXEC-HONEST-INVALID',1,'compose','STEP_CLEAN_PASS','fixture://invalid','{"x":4,"harness_telemetry":{"transport":{"request_body_bytes":"big","edge_ms":-1,"edge_reads":2}}}');
DO $t$
DECLARE a private.lf_operation_step_attempts_v1%ROWTYPE; fails text[] := '{}'; n integer := 0; total constant integer := 7;
 h record; ov numeric;
BEGIN
 -- 1 Harness-observed only: bytes, reads and time projected; no tokens invented.
 SELECT * INTO STRICT a FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-HONEST-OBSERVED';
 IF a.telemetry_source='HARNESS_OBSERVED' AND a.tokens_source IS NULL AND a.tokens_in IS NULL AND a.tokens_out IS NULL
  AND a.context_bytes_in=5120 AND a.edge_ms=40 AND a.context_reads=3 AND a.artifact_bytes IS NOT NULL
 THEN n:=n+1; ELSE fails:=fails||('OBSERVED:'||to_jsonb(a)::text); END IF;
 -- 2 Agent-reported tokens are labeled as such, never as MEASURED.
 SELECT * INTO STRICT a FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-HONEST-REPORTED';
 IF a.telemetry_source='HARNESS_OBSERVED_AND_AGENT_REPORTED' AND a.tokens_source='AGENT_REPORTED'
  AND a.tokens_in=900 AND a.tokens_out=120 AND a.model_calls=1 AND a.worker_ms=15 AND a.context_bytes_in=2048
 THEN n:=n+1; ELSE fails:=fails||('REPORTED:'||to_jsonb(a)::text); END IF;
 -- 3 Judge-only tokens also count as agent-reported; worker tokens stay unknown.
 SELECT * INTO STRICT a FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-HONEST-JUDGEONLY';
 IF a.tokens_source='AGENT_REPORTED' AND a.judge_tokens_out=7 AND a.tokens_out IS NULL AND a.context_bytes_in IS NULL
 THEN n:=n+1; ELSE fails:=fails||('JUDGEONLY:'||to_jsonb(a)::text); END IF;
 -- 4 No telemetry: the attempt is recorded, tokens NULL (no bytes/4 estimate).
 SELECT * INTO STRICT a FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-HONEST-ABSENT';
 IF a.telemetry_source='HARNESS_OBSERVED' AND a.tokens_out IS NULL AND a.tokens_source IS NULL AND a.artifact_bytes > 0
 THEN n:=n+1; ELSE fails:=fails||('ABSENT:'||to_jsonb(a)::text); END IF;
 -- 5 Invalid telemetry never blocks: recorded, valid fields kept, finding says how to fix.
 SELECT * INTO STRICT a FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-HONEST-INVALID';
 IF a.context_reads=2 AND a.context_bytes_in IS NULL AND a.edge_ms IS NULL
  AND a.evidence_integrity_findings @> '[{"code":"HARNESS_TELEMETRY_INVALID_FIELDS","fields":["transport.request_body_bytes","transport.edge_ms"]}]'::jsonb
  AND EXISTS (SELECT 1 FROM jsonb_array_elements(a.evidence_integrity_findings) f WHERE f->>'code'='HARNESS_TELEMETRY_INVALID_FIELDS' AND length(f->>'how')>0)
 THEN n:=n+1; ELSE fails:=fails||('INVALID:'||to_jsonb(a)::text); END IF;
 -- 6 Historical rows are not rewritten.
 SELECT b.telemetry_source AS s0, b.tokens_out AS t0, x.telemetry_source AS s1, x.tokens_out AS t1 INTO h
 FROM honest_before b JOIN private.lf_operation_step_attempts_v1 x USING (attempt_id);
 IF h.s0='ESTIMATED' AND h.s1='ESTIMATED' AND h.t0 IS NOT DISTINCT FROM h.t1 AND h.t1 IS NOT NULL
 THEN n:=n+1; ELSE fails:=fails||('HISTORIC:'||to_jsonb(h)::text); END IF;
 -- 7 Same artifact identity as before the change (telemetry never touches the artifact hash).
 IF (SELECT count(DISTINCT artifact_sha256) FROM private.lf_operation_step_attempts_v1
     WHERE execution_id IN ('EXEC-HONEST-HISTORIC','EXEC-HONEST-ABSENT','EXEC-HONEST-OBSERVED'))=1
 THEN n:=n+1; ELSE fails:=fails||'ARTIFACT_IDENTITY_CHANGED'::text; END IF;
 -- Cost of the mechanism itself: reported, never a threshold.
 SELECT round(avg(harness_overhead_ms),3) INTO ov FROM private.lf_operation_step_attempts_v1 WHERE execution_id LIKE 'EXEC-HONEST-%' AND execution_id<>'EXEC-HONEST-HISTORIC';
 RAISE NOTICE 'LF_HARNESS_HONEST_TELEMETRY_OVERHEAD before_ms=% after_avg_ms=%', (SELECT max(overhead_before) FROM honest_before), ov;
 IF cardinality(fails) > 0 THEN
  RAISE EXCEPTION 'LF_HARNESS_HONEST_TELEMETRY_PG17_FAIL %/% failures=%', n, total, to_jsonb(fails);
 END IF;
 RAISE NOTICE 'LF_HARNESS_HONEST_TELEMETRY_PG17_PASS %/% fixture_only=true effect_authority=false', n, total;
END $t$;
ROLLBACK;
