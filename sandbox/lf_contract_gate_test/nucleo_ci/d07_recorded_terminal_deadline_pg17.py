"""Real published recovery and enqueue definitions; projected isolation only."""
import hashlib
import re

DATABASE = "d07_recorded_terminal_deadline_pg17"
REC_SHA = "3afb6d25238857220d5966368e94de7102fed0f95e632bf1caa67a04a1a110fd"
SWEEP_SHA = "0c9406e5210b051a9073126014da65167de59c642fe9a50310cae49b1cfb5e51"

SETUP = r"""
CREATE SCHEMA private;
CREATE SCHEMA plataforma;
CREATE TABLE public.lf_operation_execution(execution_id text PRIMARY KEY,operation_code text,status text,manifest jsonb,started_at timestamptz,completed_at timestamptz,lease_owner text,lease_expires_at timestamptz);
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text,step_order int,status text,evidence_payload jsonb,evidence_ref text,created_by_execution_id text);
CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text,step_id text,step_order int,judge_code text,status text,blocked_result_value text,return_result_value text,clean_result_value text);
CREATE TABLE private.lf_execution_transition_receipts_v1(seq bigint GENERATED ALWAYS AS IDENTITY,execution_id text,step_id text,stage text,event text,decision text,codes jsonb,stage_context_state text,stage_context_sha256 text,structural_receipt_sha256 text,normative_status text,normative_reason text,normative_calculation_digest text,occurrence jsonb,receipt_sha256 text,decision_material jsonb,recorded_at timestamptz DEFAULT clock_timestamp());
CREATE TABLE private.lf_harness_dispatch_v1(dispatch_id bigint PRIMARY KEY,execution_id text,operation_code text,cursor_step text,lane text,classification text,status text,closed_at timestamptz,claimed_by text);
CREATE TABLE private.lf_execution_pins_v1(execution_id text,pin_key text);
CREATE TABLE private.lf_harness_deadline_policy_v1(active boolean,applies_to_started_after timestamptz,max_idle interval,lane text,operation_code text);
CREATE TABLE plataforma.config_global(scope text,config_key text,value_status text,value_type text,config_value text);
CREATE FUNCTION private.lf_sha256_jsonb_v1(jsonb) RETURNS text LANGUAGE sql AS $$SELECT encode(sha256(convert_to($1::text,'UTF8')),'hex')$$;
-- Explicit projected boundaries: no CI orders and no unrelated continuity items.
CREATE FUNCTION private.lf_d07_recorded_step_scope_v1(text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT CASE WHEN status='IN_PROGRESS' THEN '{"lane":"GPT_NATIVE","owner":"fixture-owner","repository":"fixture/repo","workflow_ref":"fixture/workflow","basis":"PINNED_OWNER"}'::jsonb END
 FROM public.lf_operation_execution WHERE execution_id=$1 $$;
CREATE FUNCTION private.lf_d07_ci_latest_v1(text,text) RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
CREATE FUNCTION private.lf_execution_cursor_v1(text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"next_step":"step"}'::jsonb$$;
CREATE FUNCTION public.lf_harness_continuity_sweep_v1(integer) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"items":[],"counts":{}}'::jsonb$$;
CREATE FUNCTION public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'UNRELATED_CI_ORDER_CALLED'; END$$;
INSERT INTO public.lf_operation_step_judge_bindings VALUES('op','step',1,'j','ACTIVE_ENFORCEMENT','BLOCKED','RETURN','PASS');
"""
# Receipt rows and their original SHA are invented fixtures. Sequence places
# terminal rows first, proving a bounded sweep does not bury live expiration.
SEED = r"""
INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,manifest,started_at,completed_at,lease_owner,lease_expires_at)
SELECT id,'op',status,'{}',now()-interval '1 day',CASE WHEN status<>'IN_PROGRESS' THEN now()-interval '2 hours' END,
       CASE WHEN dispatch_id IS NOT NULL THEN 'fixture-owner' END,CASE WHEN dispatch_id IS NOT NULL THEN now()+interval '1 hour' END
FROM (VALUES ('terminal-offered','COMPLETED',NULL::bigint),('terminal-dispatched','ABANDONED',102::bigint),('terminal-cancelled','CANCELLED',NULL::bigint),
 ('active-offered','IN_PROGRESS',NULL::bigint),('active-dispatched','IN_PROGRESS',105::bigint),('active-future','IN_PROGRESS',NULL::bigint)) v(id,status,dispatch_id);
INSERT INTO public.lf_operation_execution_steps
SELECT execution_id,'step',1,'BLOCKED',jsonb_build_object('core_recorder','lf_record_operation_step_core_v1','derived_by_judge','j',
 'attempt_history',jsonb_build_array(jsonb_build_object('at',now(),'outcome','BLOCKED','code','FIX','evidence_ref','ref'))),'ref','fixture-owner'
FROM public.lf_operation_execution;
INSERT INTO private.lf_harness_dispatch_v1 VALUES
 (102,'terminal-dispatched','op','step','GPT_NATIVE','RESUME_SAME_EXECUTION','CLAIMED',NULL,'fixture-owner'),
 (105,'active-dispatched','op','step','GPT_NATIVE','RESUME_SAME_EXECUTION','CLAIMED',NULL,'fixture-owner');
DO $seed$
DECLARE m jsonb; h text; ord jsonb; row0 record;
BEGIN
 FOR row0 IN SELECT * FROM (VALUES ('terminal-offered',NULL::bigint),('terminal-dispatched',102::bigint),('terminal-cancelled',NULL::bigint),
 ('active-offered',NULL::bigint),('active-dispatched',105::bigint),('active-future',NULL::bigint)) v(id,dispatch_id)
 LOOP
  m:=jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1','operation_code','op','execution_id',row0.id,
    'step_id','step','decision','BLOCK','event','ENTER','effect_authority',false,'recorder_observation',jsonb_build_object('mode','ENFORCED','applied',true));
  h:=private.lf_sha256_jsonb_v1(m);
  INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,event,decision,decision_material,receipt_sha256)
   VALUES(row0.id,'step','ENTER','BLOCK',m,h);
  ord:=jsonb_build_object('state',CASE WHEN row0.dispatch_id IS NULL THEN 'OFFERED' ELSE 'DISPATCHED' END,
    'execution_id',row0.id,'step_id','step','source_d06_receipt_sha256',h,'dispatch_id',row0.dispatch_id,
    'deadline',CASE WHEN row0.id='active-future' THEN now()+interval '1 hour' ELSE now()-interval '1 hour' END,
    'budget',jsonb_build_object('max_attempts',3,'attempts_used',CASE WHEN row0.dispatch_id IS NULL THEN 0 ELSE 1 END),
    'effect_authority',false);
  m:=m||jsonb_build_object('d07_step_recovery',ord);
  INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,event,decision,decision_material,receipt_sha256)
   VALUES(row0.id,'step','ENTER','BLOCK',m,private.lf_sha256_jsonb_v1(m));
 END LOOP;
END $seed$;
CREATE TEMP TABLE saved_receipts AS SELECT * FROM private.lf_execution_transition_receipts_v1;
CREATE TEMP TABLE saved_execution AS SELECT * FROM public.lf_operation_execution;
CREATE TEMP TABLE saved_dispatch AS SELECT * FROM private.lf_harness_dispatch_v1;
"""
BEFORE = r"""
DO $before$
DECLARE t jsonb; sha text;
BEGIN
 SELECT receipt_sha256 INTO sha FROM saved_receipts WHERE execution_id='terminal-dispatched' AND NOT decision_material?'d07_step_recovery';
 t:=public.lf_d07_recorded_step_recovery_v1('terminal-dispatched','step',sha);
 IF t#>>'{order,code}' IS DISTINCT FROM 'TIMEOUT_RETRY_D07_TRANSPORT_EXHAUSTED' THEN RAISE EXCEPTION 'BASELINE_TERMINAL_FALSE_EXPIRY_NOT_REPRODUCED'; END IF;
 IF (SELECT status FROM private.lf_harness_dispatch_v1 WHERE dispatch_id=102) IS DISTINCT FROM 'SUPERSEDED' THEN RAISE EXCEPTION 'BASELINE_DISPATCH_FALSE_SUPERSESSION_NOT_REPRODUCED'; END IF;
 t:=public.lf_harness_dispatch_enqueue_v1(1);
 IF t->>'d07_canonical_expired' IS DISTINCT FROM '1' OR private.lf_d07_recorded_step_latest_v1('terminal-offered','step')#>>'{order,state}' IS DISTINCT FROM 'BLOCKED'
 OR private.lf_d07_recorded_step_latest_v1('active-offered','step')#>>'{order,state}' IS DISTINCT FROM 'OFFERED' THEN RAISE EXCEPTION 'BASELINE_SWEEP_FALSE_EXPIRY_NOT_REPRODUCED'; END IF;
END $before$;
SELECT 'D07_TERMINAL_DEADLINE_BASELINE_REPRODUCED';
"""
AFTER = r"""
DO $after$
DECLARE t jsonb; prior jsonb; sha text; row0 record; fail text[]:='{}';
BEGIN
 FOR row0 IN SELECT execution_id FROM saved_execution WHERE status<>'IN_PROGRESS' LOOP
  SELECT receipt_sha256 INTO sha FROM saved_receipts WHERE execution_id=row0.execution_id AND NOT decision_material?'d07_step_recovery';
  IF public.lf_d07_recorded_step_recovery_v1(row0.execution_id,'step',sha) IS NOT NULL
  THEN fail:=array_append(fail,'TERMINAL_DIRECT:'||row0.execution_id); END IF;
 END LOOP;
 t:=public.lf_harness_dispatch_enqueue_v1(1);
 IF t->>'d07_canonical_expired' IS DISTINCT FROM '1' OR private.lf_d07_recorded_step_latest_v1('active-offered','step')#>>'{order,code}' IS DISTINCT FROM 'TIMEOUT_RETRY_D07_TRANSPORT_EXHAUSTED'
 THEN fail:=array_append(fail,'LIVE_AFTER_TERMINAL_LIMIT'); END IF;
 t:=public.lf_harness_dispatch_enqueue_v1(1);
 IF t->>'d07_canonical_expired' IS DISTINCT FROM '1' OR private.lf_d07_recorded_step_latest_v1('active-dispatched','step')#>>'{order,code}' IS DISTINCT FROM 'TIMEOUT_RETRY_D07_TRANSPORT_EXHAUSTED'
 OR (SELECT status FROM private.lf_harness_dispatch_v1 WHERE dispatch_id=105) IS DISTINCT FROM 'SUPERSEDED'
 THEN fail:=array_append(fail,'ACTIVE_DISPATCHED_EXPIRY'); END IF;
 FOR row0 IN SELECT execution_id FROM saved_execution WHERE execution_id IN ('active-offered','active-dispatched') LOOP
  SELECT receipt_sha256 INTO sha FROM saved_receipts WHERE execution_id=row0.execution_id AND NOT decision_material?'d07_step_recovery';
  prior:=private.lf_d07_recorded_step_latest_v1(row0.execution_id,'step');
  IF public.lf_d07_recorded_step_recovery_v1(row0.execution_id,'step',sha) IS DISTINCT FROM prior
  THEN fail:=array_append(fail,'ACTIVE_REPLAY:'||row0.execution_id); END IF;
  IF (SELECT decision_material#>'{d07_step_recovery,budget}' FROM saved_receipts WHERE execution_id=row0.execution_id AND decision_material?'d07_step_recovery') IS DISTINCT FROM prior#>'{order,budget}'
  OR (SELECT decision_material#>>'{d07_step_recovery,deadline}' FROM saved_receipts WHERE execution_id=row0.execution_id AND decision_material?'d07_step_recovery') IS DISTINCT FROM prior#>>'{order,deadline}'
  THEN fail:=array_append(fail,'BUDGET_DEADLINE_DRIFT:'||row0.execution_id); END IF;
 END LOOP;
 t:=public.lf_harness_dispatch_enqueue_v1(1);
 IF t->>'d07_canonical_expired' IS DISTINCT FROM '0' THEN fail:=array_append(fail,'REPEATED_SWEEP'); END IF;
 IF (SELECT count(*) FROM private.lf_execution_transition_receipts_v1)<>(SELECT count(*)+2 FROM saved_receipts)
 OR EXISTS(SELECT * FROM saved_receipts EXCEPT SELECT * FROM private.lf_execution_transition_receipts_v1)
 OR EXISTS(SELECT 1 FROM private.lf_execution_transition_receipts_v1 r WHERE r.receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(r.decision_material))
 THEN fail:=array_append(fail,'HISTORY_RECEIPT_DRIFT'); END IF;
 IF EXISTS(SELECT * FROM saved_execution EXCEPT SELECT * FROM public.lf_operation_execution)
 OR EXISTS(SELECT * FROM public.lf_operation_execution EXCEPT SELECT * FROM saved_execution)
 OR EXISTS(SELECT * FROM saved_dispatch WHERE dispatch_id=102 EXCEPT SELECT * FROM private.lf_harness_dispatch_v1 WHERE dispatch_id=102)
 THEN fail:=array_append(fail,'EXECUTION_LEASE_TERMINAL_DISPATCH_DRIFT'); END IF;
 IF private.lf_d07_recorded_step_latest_v1('active-future','step')#>>'{order,state}' IS DISTINCT FROM 'OFFERED'
 THEN fail:=array_append(fail,'FUTURE_DEADLINE_EXPIRED'); END IF;
 IF cardinality(fail)>0 THEN RAISE EXCEPTION 'D07_TERMINAL_DEADLINE_CASES:%',fail; END IF;
END $after$;
SELECT 'D07_TERMINAL_DEADLINE_PG17_PASS terminal_direct_and_bounded_sweep=true active_expiry=true budget_deadline_lease_history_unchanged=true';
"""

def extract(source, name):
    return re.search(r"CREATE (?:OR REPLACE )?FUNCTION "+re.escape(name)+r"\(.*?\$function\$.*?\$function\$;", source, re.S).group()

def qualify(root, query, migration):
    migrations = root / "supabase/migrations"
    base, = migrations.glob("*_lf_d07_recorded_step_recovery_v1.sql")
    enforced, = migrations.glob("*_lf_d07_enforced_receipts_v1.sql")
    source = base.read_text()
    patch = enforced.read_text().split("DO $patch$",1)[1].split("END $patch$;",1)[0]
    query(SETUP)
    for name in ("private.lf_d07_recorded_step_latest_v1","private.lf_d07_recorded_step_append_v1",
                 "public.lf_d07_recorded_step_recovery_v1","public.lf_harness_dispatch_enqueue_v1"):
        query(extract(source, name))
    query("DO $patch$"+patch+"END $patch$;")
    pins = "SELECT string_agg(encode(sha256(convert_to(prosrc,'UTF8')),'hex'),',' ORDER BY proname) FROM pg_proc WHERE oid IN ('public.lf_d07_recorded_step_recovery_v1(text,text,text,text,text)'::regprocedure,'public.lf_harness_dispatch_enqueue_v1(integer)'::regprocedure);"
    if query(pins) != REC_SHA+","+SWEEP_SHA:
        raise RuntimeError("D07_TERMINAL_PREIMAGE_NOT_EXACT")
    before = query("BEGIN;"+SEED+BEFORE+"ROLLBACK;")
    if "D07_TERMINAL_DEADLINE_BASELINE_REPRODUCED" not in before:
        raise RuntimeError("D07_TERMINAL_BASELINE_EVIDENCE_MISSING")
    print(before, flush=True)
    # Apply exact candidate in transaction; rollback reinstates both preimages.
    candidate = migration.read_text()
    if candidate.count("BEGIN;") != 1 or candidate.count("COMMIT;") != 1:
        raise RuntimeError("D07_TERMINAL_TRANSACTION_SHAPE")
    rollback = query(candidate.replace("COMMIT;","ROLLBACK;"))
    if query(pins) != REC_SHA+","+SWEEP_SHA:
        raise RuntimeError("D07_TERMINAL_ROLLBACK_DRIFT")
    query(candidate)
    if query(pins) == REC_SHA+","+SWEEP_SHA:
        raise RuntimeError("D07_TERMINAL_CANDIDATE_NOT_APPLIED")
    after = query("BEGIN;"+SEED+AFTER+"ROLLBACK;")
    if "D07_TERMINAL_DEADLINE_PG17_PASS" not in after:
        raise RuntimeError("D07_TERMINAL_CANDIDATE_EVIDENCE_MISSING")
    if query("SELECT count(*) FROM private.lf_execution_transition_receipts_v1;") != "0":
        raise RuntimeError("D07_TERMINAL_FIXTURE_ROLLBACK_DRIFT")
    print(after+" rollback=true exact_preimages=true projected_boundary=true", flush=True)
