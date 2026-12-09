-- LF Adaptive Harness, capability 4: durable execution for the Creator (CREACION_PERFIL_LF), on existing LF pieces.
-- * Single writer: the existing execution lease/fence (fn_lf_operation_acquire_lease_v1 / release) now also guards the
--   Creator step rows. While a live lease is held, only a write made through the leased recorder with that exact
--   owner and fence is accepted. Without a live lease nothing changes (back-compatible).
-- * Event log: the append-only attempts ledger (Lote 2) plus a new append-only log of refused submissions (steps the
--   recorder did not pass), so every submission is an event, not only the rows that survived.
-- * Closed state: the execution state is a projection of those events (LF_HARNESS_EXECUTION_STATE_V1) over a closed
--   set; the free-text execution status is mapped, never trusted blindly (unknown values are UNMAPPED, not resumable).
-- * No progress: a resubmission identical to the last refused output, or the same block twice under the same step
--   contract and judge, is stopped before the judge with a structured code (no counters).
-- The recorder, the judges and their contracts are untouched. checkpoint_payload is left to its existing owners.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_durable_execution_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_DURABLE_TRAIN_AUTHORITY_REQUIRED'; END IF;
END $authority$;

DO $preflight$
BEGIN
 IF to_regprocedure('private.lf_harness_artifact_v1(jsonb,text,integer)') IS NULL
  OR to_regprocedure('private.lf_canonical_json_jcs_v1(jsonb)') IS NULL
  OR to_regprocedure('public.fn_lf_operation_acquire_lease_v1(text,text,integer,text)') IS NULL
  OR to_regprocedure('public.fn_lf_operation_release_lease_v1(text,text,bigint,text)') IS NULL
  OR to_regprocedure('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)') IS NULL
  OR to_regclass('private.lf_operation_step_attempts_v1') IS NULL THEN
  RAISE EXCEPTION 'HARNESS_DURABLE_PREFLIGHT_DEPENDENCY_MISSING'; END IF;
 IF to_regclass('private.lf_harness_step_refusals_v1') IS NOT NULL
  OR to_regprocedure('public.lf_creator_record_step_leased_v1(text,text,text,jsonb,text,text,bigint)') IS NOT NULL THEN
  RAISE EXCEPTION 'HARNESS_DURABLE_ALREADY_PRESENT'; END IF;
END $preflight$;

-- 1. Closed execution states. The live free-text statuses are mapped explicitly.
CREATE TABLE private.lf_harness_execution_status_map_v1 (
 operation_code text NOT NULL,
 status text NOT NULL,
 closed_state text NOT NULL CHECK (closed_state IN ('ACTIVE','COMPLETED','BLOCKED','SUPERSEDED','VOID','CLOSED_OTHER')),
 PRIMARY KEY (operation_code, status));
INSERT INTO private.lf_harness_execution_status_map_v1 VALUES
 ('CREACION_PERFIL_LF','IN_PROGRESS','ACTIVE'),
 ('CREACION_PERFIL_LF','COMPLETED','COMPLETED'),
 ('CREACION_PERFIL_LF','CONTROLLED_READ_ONLY_PASS','COMPLETED'),
 ('CREACION_PERFIL_LF','BLOCKED_BY_ENFORCEMENT','BLOCKED'),
 ('CREACION_PERFIL_LF','SUPERSEDED','SUPERSEDED'),
 ('CREACION_PERFIL_LF','ABANDONED','VOID'),
 ('CREACION_PERFIL_LF','CANCELLED','VOID'),
 ('CREACION_PERFIL_LF','VOIDED_MANUAL_ASSISTANT_INTERFERENCE_NO_USAR','VOID'),
 ('CREACION_PERFIL_LF','PRUEBA_INVALIDA_APROBACION_OPERATIVA','VOID'),
 ('CREACION_PERFIL_LF','PRUEBA_SOLO_TRAZA','VOID'),
 ('CREACION_PERFIL_LF','CANDIDATE_READ_ONLY_REPAIRED','CLOSED_OTHER');

-- 2. Append-only log of refused submissions (the recorder did not pass the step, or the harness stopped it).
CREATE TABLE private.lf_harness_step_refusals_v1 (
 refusal_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 execution_id text NOT NULL,
 step_id text NOT NULL,
 refused_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 lease_owner text NOT NULL,
 lease_fence bigint NOT NULL,
 refused_by text NOT NULL CHECK (refused_by IN ('RECORDER','HARNESS_NO_PROGRESS')),
 code text,
 output_sha256 text NOT NULL CHECK (output_sha256 ~ '^[0-9a-f]{64}$'),
 block_sha256 text CHECK (block_sha256 ~ '^[0-9a-f]{64}$'),
 step_contract_sha256 text NOT NULL CHECK (step_contract_sha256 ~ '^[0-9a-f]{64}$'),
 result jsonb NOT NULL);
CREATE INDEX lf_harness_step_refusals_v1_exec_step ON private.lf_harness_step_refusals_v1 (execution_id, step_id, refusal_id);
CREATE FUNCTION private.fn_lf_harness_step_refusals_append_only_v1() RETURNS trigger LANGUAGE plpgsql AS $fn$
BEGIN RAISE EXCEPTION 'LF_HARNESS_REFUSALS_APPEND_ONLY'; END $fn$;
CREATE TRIGGER trg_lf_harness_step_refusals_v1_append_only BEFORE UPDATE OR DELETE ON private.lf_harness_step_refusals_v1
 FOR EACH ROW EXECUTE FUNCTION private.fn_lf_harness_step_refusals_append_only_v1();
CREATE TRIGGER trg_lf_harness_step_refusals_v1_no_truncate BEFORE TRUNCATE ON private.lf_harness_step_refusals_v1
 FOR EACH STATEMENT EXECUTE FUNCTION private.fn_lf_harness_step_refusals_append_only_v1();
REVOKE ALL ON private.lf_harness_step_refusals_v1, private.lf_harness_execution_status_map_v1 FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION private.lf_harness_sha256_v1(p jsonb) RETURNS text LANGUAGE sql IMMUTABLE AS $fn$
 SELECT encode(sha256(convert_to(private.lf_canonical_json_jcs_v1(p), 'UTF8')), 'hex') $fn$;

-- Identity of what decides a step: its active contract, its judge binding and the current judge. A change in any of
-- them is new input, so an earlier "no progress" stop no longer applies.
CREATE FUNCTION private.lf_harness_step_contract_sha256_v1(p_operation_code text, p_step_id text) RETURNS text
LANGUAGE sql STABLE SET search_path = pg_catalog, public, private AS $fn$
 SELECT private.lf_harness_sha256_v1(jsonb_build_object(
  'contract', (SELECT to_jsonb(c) - 'created_at' - 'updated_at' - 'created_by_execution_id' - 'updated_by_execution_id'
     FROM public.lf_operation_step_contracts c WHERE c.operation_code = p_operation_code AND c.step_id = p_step_id AND c.status = 'ACTIVE'),
  'binding', (SELECT to_jsonb(b) - 'created_at' - 'updated_at' FROM public.lf_operation_step_judge_bindings b
     WHERE b.operation_code = p_operation_code AND b.step_id = p_step_id AND b.status = 'ACTIVE_ENFORCEMENT'),
  'judge', (SELECT jsonb_build_object('judge_code', j.judge_code, 'pass_if', j.pass_if, 'fail_if', j.fail_if)
     FROM public.lf_operation_step_judge_bindings b JOIN public.lf_operation_judges j ON j.judge_code = b.judge_code
     WHERE b.operation_code = p_operation_code AND b.step_id = p_step_id AND b.status = 'ACTIVE_ENFORCEMENT'))) $fn$;

-- 3. Projection: the execution state derived from the events (steps, attempts, refusals, lease).
CREATE FUNCTION public.lf_harness_execution_state_v1(p_execution_id text) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public, private AS $fn$
DECLARE ex record; v_closed text; v_cursor text; v_state text; v_last private.lf_harness_step_refusals_v1%ROWTYPE; v_prev private.lf_harness_step_refusals_v1%ROWTYPE; v_contract text;
 v_attempts integer; v_last_attempt bigint; v_head text; v_leased boolean; v_clean integer; v_total integer;
BEGIN
 SELECT * INTO ex FROM public.lf_operation_execution WHERE execution_id = p_execution_id;
 IF ex.execution_id IS NULL THEN RETURN jsonb_build_object('schema_version','LF_HARNESS_EXECUTION_STATE_V1','execution_id',p_execution_id,'state','NOT_FOUND','resumable',false); END IF;
 SELECT m.closed_state INTO v_closed FROM private.lf_harness_execution_status_map_v1 m WHERE m.operation_code = ex.operation_code AND m.status = ex.status;
 v_closed := coalesce(v_closed, 'UNMAPPED');
 v_leased := ex.lease_owner IS NOT NULL AND ex.lease_expires_at > clock_timestamp();
 SELECT count(*), max(attempt_id),
   encode(sha256(convert_to(coalesce(string_agg(concat_ws(':', attempt_id, step_id, step_status, build_sha256, artifact_sha256, evaluation_sha256), '|' ORDER BY attempt_id), ''), 'UTF8')), 'hex')
   INTO v_attempts, v_last_attempt, v_head FROM private.lf_operation_step_attempts_v1 WHERE execution_id = p_execution_id;
 SELECT count(*) FILTER (WHERE s.status = 'STEP_CLEAN_PASS'), count(*) INTO v_clean, v_total
   FROM public.lf_operation_step_contracts c LEFT JOIN public.lf_operation_execution_steps s ON s.execution_id = p_execution_id AND s.step_id = c.step_id
   WHERE c.operation_code = ex.operation_code AND c.status = 'ACTIVE' AND c.execution_order IS NOT NULL;
 SELECT c.step_id INTO v_cursor FROM public.lf_operation_step_contracts c
   WHERE c.operation_code = ex.operation_code AND c.status = 'ACTIVE' AND c.execution_order IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps s WHERE s.execution_id = p_execution_id AND s.step_id = c.step_id AND s.status = 'STEP_CLEAN_PASS')
   ORDER BY c.execution_order, c.step_order LIMIT 1;
 IF v_closed <> 'ACTIVE' THEN v_state := v_closed;
 ELSIF v_total = 0 THEN v_state := 'CURSOR_UNRESOLVED';
 ELSIF v_cursor IS NULL THEN v_state := 'ALL_STEPS_CLEAN';
 ELSE
  v_contract := private.lf_harness_step_contract_sha256_v1(ex.operation_code, v_cursor);
  -- Stall: the recorder refused the cursor step twice in a row with the same block, under the current contract and
  -- judge, and it has not passed since.
  SELECT * INTO v_last FROM private.lf_harness_step_refusals_v1 r WHERE r.execution_id = p_execution_id AND r.step_id = v_cursor AND r.refused_by = 'RECORDER' ORDER BY refusal_id DESC LIMIT 1;
  SELECT * INTO v_prev FROM private.lf_harness_step_refusals_v1 r WHERE r.execution_id = p_execution_id AND r.step_id = v_cursor AND r.refused_by = 'RECORDER' AND r.refusal_id < v_last.refusal_id ORDER BY refusal_id DESC LIMIT 1;
  IF v_last.refusal_id IS NOT NULL AND v_prev.refusal_id IS NOT NULL
     AND v_last.block_sha256 = v_prev.block_sha256 AND v_last.step_contract_sha256 = v_contract AND v_prev.step_contract_sha256 = v_contract THEN
   v_state := 'STALLED_NO_PROGRESS';
  ELSIF EXISTS (SELECT 1 FROM private.lf_harness_step_refusals_v1 r WHERE r.execution_id = p_execution_id AND r.step_id = v_cursor) OR EXISTS (SELECT 1 FROM public.lf_operation_execution_steps s WHERE s.execution_id = p_execution_id AND s.step_id = v_cursor) THEN
   v_state := 'AWAITING_SELF_REPAIR';
  ELSE v_state := 'READY'; END IF;
 END IF;
 RETURN jsonb_build_object('schema_version','LF_HARNESS_EXECUTION_STATE_V1','execution_id',p_execution_id,'operation_code',ex.operation_code,
  'status',ex.status,'closed_state',v_closed,'state',v_state,'cursor_step',v_cursor,'steps_clean',v_clean,'steps_total',v_total,
  'resumable', v_state IN ('READY','AWAITING_SELF_REPAIR') AND NOT v_leased,
  'lease', jsonb_build_object('held',v_leased,'owner',CASE WHEN v_leased THEN ex.lease_owner END,'fence',ex.lease_fence,'expires_at',CASE WHEN v_leased THEN ex.lease_expires_at END),
  'ledger', jsonb_build_object('attempts',v_attempts,'last_attempt_id',v_last_attempt,'head_sha256',v_head),
  'last_refusal', (SELECT jsonb_build_object('refusal_id',r.refusal_id,'step_id',r.step_id,'refused_by',r.refused_by,'code',r.code,'refused_at',r.refused_at)
     FROM private.lf_harness_step_refusals_v1 r WHERE r.execution_id = p_execution_id ORDER BY r.refusal_id DESC LIMIT 1));
END $fn$;

-- 4. Admission under the lease, with the no-progress stop. Runs in the leased recorder's transaction.
CREATE FUNCTION private.lf_harness_durable_admit_v1(p_execution_id text, p_step_id text, p_evidence jsonb, p_lease_owner text, p_lease_fence bigint)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, private AS $fn$
DECLARE ex record; v_norm integer; v_out text; v_contract text; v_last private.lf_harness_step_refusals_v1%ROWTYPE; v_prev private.lf_harness_step_refusals_v1%ROWTYPE; v_code text;
BEGIN
 SELECT * INTO ex FROM public.lf_operation_execution WHERE execution_id = p_execution_id FOR UPDATE;
 IF ex.execution_id IS NULL THEN RETURN jsonb_build_object('admitted',false,'code','LF_HARNESS_EXECUTION_NOT_FOUND'); END IF;
 IF ex.operation_code <> 'CREACION_PERFIL_LF' THEN RETURN jsonb_build_object('admitted',false,'code','LF_HARNESS_OPERATION_NOT_IN_SCOPE'); END IF;
 IF ex.lease_owner IS DISTINCT FROM p_lease_owner OR ex.lease_fence IS DISTINCT FROM p_lease_fence
  OR ex.lease_expires_at IS NULL OR ex.lease_expires_at <= clock_timestamp() THEN
  RETURN jsonb_build_object('admitted',false,'code','LF_HARNESS_STALE_OR_MISSING_LEASE','lease_owner',ex.lease_owner,'lease_fence',ex.lease_fence); END IF;
 SELECT normalization_version INTO v_norm FROM private.lf_harness_shadow_scope_v1 WHERE operation_code = ex.operation_code;
 v_out := private.lf_harness_sha256_v1(private.lf_harness_artifact_v1(coalesce(p_evidence,'{}'::jsonb), p_execution_id, coalesce(v_norm, 3)));
 v_contract := private.lf_harness_step_contract_sha256_v1(ex.operation_code, p_step_id);
 SELECT * INTO v_last FROM private.lf_harness_step_refusals_v1 r WHERE r.execution_id = p_execution_id AND r.step_id = p_step_id AND r.refused_by = 'RECORDER' ORDER BY refusal_id DESC LIMIT 1;
 SELECT * INTO v_prev FROM private.lf_harness_step_refusals_v1 r WHERE r.execution_id = p_execution_id AND r.step_id = p_step_id AND r.refused_by = 'RECORDER' AND r.refusal_id < v_last.refusal_id ORDER BY refusal_id DESC LIMIT 1;
 IF v_last.refusal_id IS NOT NULL AND v_last.step_contract_sha256 = v_contract
  AND NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps s WHERE s.execution_id = p_execution_id AND s.step_id = p_step_id
                  AND s.status = 'STEP_CLEAN_PASS' AND s.observed_at > v_last.refused_at) THEN
  IF v_last.output_sha256 = v_out THEN v_code := 'LF_HARNESS_NO_PROGRESS_SAME_OUTPUT';
  ELSIF v_prev.refusal_id IS NOT NULL AND v_prev.block_sha256 = v_last.block_sha256 AND v_prev.step_contract_sha256 = v_contract THEN
   v_code := 'LF_HARNESS_NO_PROGRESS_SAME_BLOCK'; END IF;
 END IF;
 IF v_code IS NOT NULL THEN
  INSERT INTO private.lf_harness_step_refusals_v1 (execution_id, step_id, lease_owner, lease_fence, refused_by, code, output_sha256, block_sha256, step_contract_sha256, result)
  VALUES (p_execution_id, p_step_id, p_lease_owner, p_lease_fence, 'HARNESS_NO_PROGRESS', v_code, v_out, v_last.block_sha256, v_contract,
   jsonb_build_object('previous_refusal_id', v_last.refusal_id, 'previous_code', v_last.code));
  RETURN jsonb_build_object('admitted',false,'code',v_code,'step_id',p_step_id,'output_sha256',v_out,'step_contract_sha256',v_contract,
   'previous_refusal', jsonb_build_object('refusal_id',v_last.refusal_id,'code',v_last.code,'result',v_last.result),
   'resolution','A different output that addresses the previous findings, or a change in the step contract or judge.');
 END IF;
 RETURN jsonb_build_object('admitted',true,'output_sha256',v_out,'step_contract_sha256',v_contract);
END $fn$;

CREATE FUNCTION private.lf_harness_durable_refusal_v1(p_execution_id text, p_step_id text, p_lease_owner text, p_lease_fence bigint,
 p_admit jsonb, p_result jsonb) RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog, public, private AS $fn$
 INSERT INTO private.lf_harness_step_refusals_v1 (execution_id, step_id, lease_owner, lease_fence, refused_by, code, output_sha256, block_sha256, step_contract_sha256, result)
 VALUES (p_execution_id, p_step_id, p_lease_owner, p_lease_fence, 'RECORDER', coalesce(p_result->>'code', p_result->>'status', p_result->>'outcome'),
  p_admit->>'output_sha256',
  private.lf_harness_sha256_v1(jsonb_strip_nulls(jsonb_build_object('outcome',p_result->'outcome','status',p_result->'status','code',p_result->'code',
   'blocking_codes',p_result->'blocking_codes','return_to_worker_reasons',p_result->'return_to_worker_reasons',
   'missing_pass_items',p_result->'missing_pass_items','triggered_fail_items',p_result->'triggered_fail_items','missing',p_result->'missing'))),
  p_admit->>'step_contract_sha256', p_result) $fn$;

-- 5. Leased recorder: the one write path under a lease. Runs as the caller, so the recorder and its guards see the
-- same role as before; only admission and the refusal log run with elevated rights.
CREATE FUNCTION public.lf_creator_record_step_leased_v1(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb,
 p_actor_execution_id text, p_lease_owner text, p_lease_fence bigint) RETURNS jsonb
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $fn$
DECLARE a jsonb; r jsonb;
BEGIN
 a := private.lf_harness_durable_admit_v1(p_execution_id, p_step_id, p_evidence_payload, p_lease_owner, p_lease_fence);
 IF (a->>'admitted')::boolean IS NOT TRUE THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code',a->>'code','step_id',p_step_id,'execution_id',p_execution_id,'write_executed',false,
   'harness_durable',a,'execution_state',public.lf_harness_execution_state_v1(p_execution_id));
 END IF;
 PERFORM set_config('lf.harness_lease', p_lease_owner || '#' || p_lease_fence, true);
 r := public.lf_record_creacion_perfil_step_v1(p_execution_id, p_step_id, p_evidence_ref, p_evidence_payload, p_actor_execution_id);
 PERFORM set_config('lf.harness_lease', '', true);
 IF r->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' OR r->>'status' IS DISTINCT FROM 'STEP_CLEAN_PASS' THEN
  PERFORM private.lf_harness_durable_refusal_v1(p_execution_id, p_step_id, p_lease_owner, p_lease_fence, a, r);
 END IF;
 RETURN r || jsonb_build_object('harness_durable', jsonb_build_object('output_sha256',a->>'output_sha256','lease_owner',p_lease_owner,'lease_fence',p_lease_fence),
  'execution_state', public.lf_harness_execution_state_v1(p_execution_id));
END $fn$;

-- 6. Single writer: while a live lease is held on a Creator execution, its step rows change only through the leased
-- recorder with that owner and fence.
CREATE FUNCTION private.fn_lf_harness_lease_guard_v1() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, private AS $fn$
DECLARE ex record;
BEGIN
 SELECT operation_code, lease_owner, lease_fence, lease_expires_at INTO ex FROM public.lf_operation_execution WHERE execution_id = NEW.execution_id;
 IF ex.operation_code = 'CREACION_PERFIL_LF' AND ex.lease_owner IS NOT NULL AND ex.lease_expires_at > clock_timestamp()
  AND coalesce(current_setting('lf.harness_lease', true), '') IS DISTINCT FROM ex.lease_owner || '#' || ex.lease_fence THEN
  RAISE EXCEPTION 'LF_HARNESS_LEASE_HELD:%:%', NEW.execution_id, NEW.step_id USING ERRCODE = '55P03';
 END IF;
 RETURN NEW;
END $fn$;
CREATE TRIGGER trg_lf_harness_lease_guard_v1 BEFORE INSERT OR UPDATE ON public.lf_operation_execution_steps
 FOR EACH ROW EXECUTE FUNCTION private.fn_lf_harness_lease_guard_v1();

REVOKE ALL ON FUNCTION private.lf_harness_sha256_v1(jsonb), private.lf_harness_step_contract_sha256_v1(text,text),
 private.lf_harness_durable_admit_v1(text,text,jsonb,text,bigint), private.lf_harness_durable_refusal_v1(text,text,text,bigint,jsonb,jsonb),
 private.fn_lf_harness_lease_guard_v1(), private.fn_lf_harness_step_refusals_append_only_v1() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.lf_harness_durable_admit_v1(text,text,jsonb,text,bigint),
 private.lf_harness_durable_refusal_v1(text,text,text,bigint,jsonb,jsonb) TO service_role;
REVOKE ALL ON FUNCTION public.lf_harness_execution_state_v1(text), public.lf_creator_record_step_leased_v1(text,text,text,jsonb,text,text,bigint)
 FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_harness_execution_state_v1(text), public.lf_creator_record_step_leased_v1(text,text,text,jsonb,text,text,bigint) TO service_role;

DO $postflight$
BEGIN
 IF (SELECT count(*) FROM private.lf_harness_execution_status_map_v1 WHERE operation_code = 'CREACION_PERFIL_LF') <> 11
  OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_lf_harness_lease_guard_v1' AND tgrelid = 'public.lf_operation_execution_steps'::regclass)
  OR has_function_privilege('anon','public.lf_creator_record_step_leased_v1(text,text,text,jsonb,text,text,bigint)','EXECUTE')
  OR has_function_privilege('authenticated','public.lf_harness_execution_state_v1(text)','EXECUTE')
  OR NOT has_function_privilege('service_role','public.lf_creator_record_step_leased_v1(text,text,text,jsonb,text,text,bigint)','EXECUTE')
  OR has_table_privilege('service_role','private.lf_harness_step_refusals_v1','INSERT')
  OR public.lf_harness_execution_state_v1('EXEC-HARNESS-DURABLE-POSTFLIGHT-ABSENT')->>'state' IS DISTINCT FROM 'NOT_FOUND' THEN
  RAISE EXCEPTION 'HARNESS_DURABLE_POSTFLIGHT'; END IF;
END $postflight$;
COMMIT;
