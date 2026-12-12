\set ON_ERROR_STOP on
-- Run after governed reuse fixture; no production authority, no retained fixture writes.
SELECT current_database()='lf_step_attempts_shadow_sandbox'
 AND current_setting('server_version_num')::integer >= 170000
 AND current_setting('server_version_num')::integer < 180000
 AND to_regclass('private.lf_operation_step_attempts_v1') IS NOT NULL AS safe_target \gset
\if :safe_target
\else
 SELECT 1/0;
\endif
BEGIN;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,request_sha256)
SELECT 'EXEC-TELEMETRY-'||v.label,e.operation_code,e.target_type,e.target_code,e.target_repo,e.target_path,e.status,e.manifest,e.request_sha256
FROM (VALUES ('BASELINE','EXEC-G-A1'),('MIXED','EXEC-G-A1'),('VALID','EXEC-G-B1'),('NULL','EXEC-G-B1'),('ABSENT','EXEC-G-A1')) v(label,source_id)
JOIN public.lf_operation_execution e ON e.execution_id=v.source_id;
INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
SELECT 'EXEC-TELEMETRY-'||v.label,p.pin_kind,p.pin_key,p.pin_sha256,p.pin_payload,p.stage
FROM (VALUES ('BASELINE','EXEC-G-A1'),('MIXED','EXEC-G-A1'),('VALID','EXEC-G-B1'),('NULL','EXEC-G-B1'),('ABSENT','EXEC-G-A1')) v(label,source_id)
JOIN private.lf_execution_pins_v1 p ON p.execution_id=v.source_id;
-- Falsify original capture on malformed input before applying the candidate.
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
VALUES('EXEC-TELEMETRY-BASELINE',1,'compose','STEP_CLEAN_PASS','fixture://baseline','{"x":1,"harness_telemetry":{"worker":{"tokens_out":"bad"}}}');
DO $t$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-TELEMETRY-BASELINE')
 OR EXISTS(SELECT 1 FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-TELEMETRY-BASELINE') THEN
   RAISE EXCEPTION 'BASELINE_NOT_REPRODUCED';
 END IF;
 RAISE NOTICE 'LF_HARNESS_C2_INVALID_METRIC_BASELINE_REPRODUCED';
END $t$;
\i :candidate_capture
INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
VALUES
 ('EXEC-TELEMETRY-MIXED',1,'compose','STEP_CLEAN_PASS','fixture://mixed','{"x":1,"harness_telemetry":{"worker":{"tokens_out":"bad","tokens_in":-1,"model_calls":2,"ms":0.5},"judge":{"tokens_in":2147483648,"tokens_out":0,"model_calls":true,"ms":7},"judge_ms":"bad"}}'),
 ('EXEC-TELEMETRY-VALID',1,'compose','STEP_CLEAN_PASS','fixture://valid','{"x":2,"harness_telemetry":{"worker":{"tokens_out":0,"tokens_in":2147483647,"model_calls":0,"ms":12},"judge":{"tokens_in":3,"tokens_out":4,"model_calls":1,"ms":5}}}'),
 ('EXEC-TELEMETRY-NULL',1,'compose','STEP_CLEAN_PASS','fixture://null','{"x":2,"harness_telemetry":{"worker":{"tokens_out":null,"tokens_in":null},"judge":{"ms":null}}}'),
 ('EXEC-TELEMETRY-ABSENT',1,'compose','STEP_CLEAN_PASS','fixture://absent','{"x":1}');
DO $t$
DECLARE a private.lf_operation_step_attempts_v1%ROWTYPE; n integer:=0;
BEGIN
 SELECT * INTO STRICT a FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-TELEMETRY-MIXED';
 IF a.outcome<>'CLEAN' OR a.telemetry_source<>'ESTIMATED' OR a.tokens_out IS NULL OR a.tokens_in IS NOT NULL
 OR a.model_calls IS DISTINCT FROM 2 OR a.worker_ms IS NOT NULL OR a.judge_tokens_in IS NOT NULL
 OR a.judge_tokens_out IS DISTINCT FROM 0 OR a.judge_model_calls IS NOT NULL OR a.judge_ms IS DISTINCT FROM 7
 OR NOT a.evidence_integrity_findings @> '[{"code":"HARNESS_TELEMETRY_INVALID_FIELDS","fields":["worker.tokens_out","worker.tokens_in","worker.ms","judge.tokens_in","judge.model_calls","legacy.judge_ms"]}]'::jsonb THEN
   RAISE EXCEPTION 'MIXED_CAPTURE_INVALID:%',to_jsonb(a);
 END IF;n:=n+1;
 SELECT * INTO STRICT a FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-TELEMETRY-VALID';
 IF a.telemetry_source<>'MEASURED' OR a.tokens_out IS DISTINCT FROM 0 OR a.tokens_in IS DISTINCT FROM 2147483647
 OR a.model_calls IS DISTINCT FROM 0 OR a.worker_ms IS DISTINCT FROM 12 OR a.judge_tokens_in IS DISTINCT FROM 3
 OR a.judge_tokens_out IS DISTINCT FROM 4 OR a.judge_model_calls IS DISTINCT FROM 1 OR a.judge_ms IS DISTINCT FROM 5 THEN
   RAISE EXCEPTION 'VALID_METRIC_CHANGED:%',to_jsonb(a);
 END IF;n:=n+1;
 SELECT * INTO STRICT a FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-TELEMETRY-NULL';
 IF a.telemetry_source<>'ESTIMATED' OR a.tokens_in IS NOT NULL OR a.worker_ms IS NOT NULL OR a.judge_ms IS NOT NULL
 OR a.evidence_integrity_findings @> '[{"code":"HARNESS_TELEMETRY_INVALID_FIELDS"}]'::jsonb THEN RAISE EXCEPTION 'NULL_NOT_UNKNOWN'; END IF;n:=n+1;
 SELECT * INTO STRICT a FROM private.lf_operation_step_attempts_v1 WHERE execution_id='EXEC-TELEMETRY-ABSENT';
 IF a.telemetry_source<>'ESTIMATED' OR a.tokens_in IS NOT NULL OR a.model_calls IS NOT NULL OR a.worker_ms IS NOT NULL
 OR a.judge_ms IS NOT NULL OR a.tokens_out IS NULL THEN RAISE EXCEPTION 'ABSENT_NOT_UNKNOWN'; END IF;n:=n+1;
 IF (SELECT count(*) FROM private.lf_operation_step_attempts_v1 WHERE execution_id LIKE 'EXEC-TELEMETRY-%')<>4 THEN RAISE EXCEPTION 'ATTEMPT_COUNT'; END IF;n:=n+1;
 IF (SELECT count(DISTINCT target_code) FROM private.lf_operation_step_attempts_v1 WHERE execution_id LIKE 'EXEC-TELEMETRY-%')<>2 THEN RAISE EXCEPTION 'SCOPE_GENERALITY'; END IF;n:=n+1;
 IF (SELECT count(DISTINCT artifact_sha256) FROM private.lf_operation_step_attempts_v1 WHERE execution_id IN ('EXEC-TELEMETRY-MIXED','EXEC-TELEMETRY-ABSENT'))<>1 THEN RAISE EXCEPTION 'TELEMETRY_CHANGED_ARTIFACT'; END IF;n:=n+1;
 RAISE NOTICE 'LF_HARNESS_C2_TELEMETRY_CAPTURE_PG17_PASS %/7 fixture_only=true effect_authority=false',n;
END $t$;
ROLLBACK;
