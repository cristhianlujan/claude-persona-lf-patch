"""Emit a rollback-only test of the exact D06 decision and D07 postcondition slices."""
from pathlib import Path

base = Path(__file__).resolve().parents[3] / "supabase/migrations"
migration, = base.glob("*_lf_d06_process_enforcement_v1.sql")
sql = migration.read_text()
apply = sql.split("$apply$")[1]
order = sql.split("$order$")[1]
print(r"""
BEGIN;
CREATE SCHEMA private;
CREATE FUNCTION private.lf_sha256_jsonb_v1(jsonb) RETURNS text LANGUAGE sql AS
 $$ SELECT encode(sha256(convert_to($1::text,'UTF8')),'hex') $$;
CREATE FUNCTION private.lf_d07_recorded_step_scope_v1(text) RETURNS jsonb LANGUAGE sql AS
 $$ SELECT '{"owner":"pinned"}'::jsonb $$;
DO $tests$
DECLARE
 v_execution record; v_contract record; v_enforce boolean; v_existing_retryable boolean:=false;
 v_shadow_receipt jsonb; v_block_code text; v_block_details jsonb; v_order jsonb; v_d07_recorded jsonb;
 p_execution_id text:='run'; p_step_id text:='step'; p_evidence_payload jsonb:='{}';
 t record; rejected boolean; failures text[]:='{}';
BEGIN
 SELECT 'org/repo' AS target_repo INTO v_execution;
 SELECT 'fallback' AS blocking_code INTO v_contract;
 FOR t IN SELECT * FROM (VALUES
 ('legacy','BLOCK',false,false),('clean','ALLOW',false,false),
 ('unknown','ALLOW_WITH_UNDETERMINED',false,false),('deny','BLOCK',true,false),
 ('repair','REPAIR',true,false),('tamper','ALLOW',false,true),
 ('missing','BLOCK',true,true),('foreign','REPAIR',true,true),('expired','BLOCK',true,true),
 ('wrong_owner','BLOCK',true,true),('no_action','BLOCK',true,true),('no_budget','BLOCK',true,true),
 ('no_occurrence','ALLOW',false,true),('exhausted','BLOCK',true,false)
 ) cases(label,decision,denied,invalid) LOOP
   v_enforce:=t.label<>'legacy'; v_block_code:=NULL; rejected:=false;
   v_shadow_receipt:='{"execution_id":"run","step_id":"step","event":"ENTER","effect_authority":false,
     "recorder_observation":{"mode":"ENFORCED","applied":true},
     "stage_context":{"harness":{"producer_binding":{"state":"DECLARATION_VERIFIED"},"step_contract_pin_match":true}},
     "occurrence":{"execution_id":"run","step_id":"step","authority_receipt_ref":"github-oidc://org/repo/actions/runs/123456"}}';
   v_shadow_receipt:=jsonb_set(v_shadow_receipt,'{recorder_observation,payload_sha256}',
     to_jsonb(private.lf_sha256_jsonb_v1(p_evidence_payload)));
   v_shadow_receipt:=jsonb_set(v_shadow_receipt,'{occurrence,request_sha256}',to_jsonb(repeat('a',64)))
      ||jsonb_build_object('decision',t.decision);
   IF t.label='no_occurrence' THEN v_shadow_receipt:=v_shadow_receipt-'occurrence'; END IF;
   v_shadow_receipt:=v_shadow_receipt||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(v_shadow_receipt));
   IF t.label='tamper' THEN v_shadow_receipt:=v_shadow_receipt||'{"changed":true}'::jsonb; END IF;
   v_order:=jsonb_build_object('state',case when t.label='exhausted' then 'BLOCKED' else 'OFFERED' end,
      'execution_id','run','step_id',case when t.label='foreign' then 'other' else 'step' end,
      'source_d06_receipt_sha256',v_shadow_receipt->>'receipt_sha256',
      'deadline',clock_timestamp()+case when t.label='expired' then interval '-1 hour' else interval '1 hour' end,
      'action',case when t.label='no_action' then '' else 'Reconcile source' end,
      'carrier',jsonb_build_object('owner',case when t.label='wrong_owner' then 'other' else 'pinned' end),
      'budget','{"attempts_used":1,"max_attempts":3,"remaining":2}'::jsonb);
   IF t.label='no_budget' THEN v_order:=v_order-'budget'; END IF;
   v_d07_recorded:=CASE WHEN t.label='missing' THEN NULL ELSE jsonb_build_object('order',v_order) END;
   BEGIN
""" + apply + """
     IF (v_block_code IS NOT NULL)<>t.denied THEN failures:=array_append(failures,t.label||':decision'); END IF;
""" + order + """
   EXCEPTION WHEN raise_exception THEN
     IF SQLERRM NOT LIKE 'Reconcile D06%' AND SQLERRM NOT LIKE 'Recover the same D07%' THEN RAISE; END IF;
     rejected:=true;
   END;
   IF rejected<>t.invalid THEN failures:=array_append(failures,t.label||':integrity'); END IF;
 END LOOP;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION 'Correct the failed cases: %',failures; END IF;
END $tests$;
ROLLBACK;
""")

# Test the deployed lane resolver, owner declaration and D07 scope, using
# a disposable reservation, structural admission and continuation fixture.
def source(suffix):
    path, = base.glob("*_" + suffix + ".sql")
    return path.read_text()


def function(code, name, tag):
    start = code.index("CREATE FUNCTION " + name + "(")
    return code[start:code.index(tag + ";", start) + len(tag) + 1]


owner = source("lf_harness_lifecycle_owner_lane_v1")
recovery = source("lf_d07_recorded_step_recovery_v1")
fresh = source("lf_harness_native_fresh_admission_v1")
entry = fresh[fresh.index("  -- Older callers"):fresh.index("  SELECT status INTO v_existing", fresh.index("  -- Older callers"))]
patch = sql[sql.index("<<bind_owner>>"):sql.index("<<install>>")]
print(r"""
BEGIN;
CREATE SCHEMA private;
CREATE TABLE public.lf_operation_execution(execution_id text PRIMARY KEY,operation_code text,status text,
 manifest jsonb,created_by_execution_id text,target_repo text,request_sha256 text);
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text,evidence_payload jsonb,evidence_ref text);
CREATE TABLE private.lf_harness_dispatch_v1(execution_id text,lane text,status text);
CREATE TABLE private.lf_execution_pins_v1(seq bigserial,execution_id text,pin_kind text,pin_key text,
 pin_sha256 text,pin_payload jsonb,stage text,UNIQUE(execution_id,pin_kind));
CREATE FUNCTION private.lf_sha256_jsonb_v1(jsonb) RETURNS text LANGUAGE sql AS
 $$ SELECT encode(sha256(convert_to($1::text,'UTF8')),'hex') $$;
CREATE FUNCTION private.lf_execution_pin_current_v1(text,text,text DEFAULT NULL)
 RETURNS private.lf_execution_pins_v1 LANGUAGE sql STABLE AS
 $$ SELECT * FROM private.lf_execution_pins_v1 WHERE execution_id=$1 AND pin_kind=$2 AND ($3 IS NULL OR pin_key=$3) $$;
CREATE FUNCTION public.lf_execution_continuation_decide_v1(text) RETURNS jsonb LANGUAGE sql AS
 $$ SELECT '{"decision":"SAME_EXECUTION"}'::jsonb $$;
CREATE FUNCTION public.lf_execution_admit_v1(text,jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$
BEGIN
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key)
 SELECT $1,k,'GLOBAL' FROM unnest(ARRAY['OPERATION_REVISION','STEP_CONTRACT_SET','EFFECT_SCOPE','RULE_PACKAGE']) t(k);
 RETURN '{"outcome":"ADMITTED","idempotent":false,"adopted":false}'::jsonb;
END $$;
""")
print(function(owner, "private.lf_execution_lane_v1", "$fn$"))
print(function(owner, "public.lf_execution_owner_declare_v1", "$fn$"))
print(function(recovery, "private.lf_d07_recorded_step_scope_v1", "$function$"))
print(r"""
CREATE FUNCTION public.lf_profile_execution_begin_from_handoff_v1(p_handoff jsonb,p_executor_mode text,
 p_execution_id text,p_idempotency_key text,p_actor_execution_id text,p_target_repo text,p_target_path text,p_manifest jsonb)
RETURNS jsonb LANGUAGE plpgsql AS $entry$
DECLARE v_mode text:=p_executor_mode; v_profile text:=p_handoff->>'profile_code'; v_identity_sha text;
 v_repair_write boolean:=p_target_path='repair'; v_harness_pin jsonb; v_begin jsonb;
BEGIN
 v_begin:=jsonb_build_object('result','RESERVED_NEW_EXECUTION','execution_id',p_execution_id,'init_materialized',true);
 IF EXISTS(SELECT FROM public.lf_operation_execution WHERE execution_id=p_execution_id) THEN
   v_begin:='{"result":"REPLAY"}'::jsonb;
 ELSE
   INSERT INTO public.lf_operation_execution VALUES(p_execution_id,'EJECUCION_PERFIL_LF','IN_PROGRESS',
     p_manifest,p_actor_execution_id,p_target_repo,p_handoff->>'request_sha256');
   INSERT INTO public.lf_operation_execution_steps VALUES(p_execution_id,'init_execution',
     '{"recorded_by_rpc":"lf_profile_execution_begin_v1","execution_id_created":true}',
     'supabase://public/lf_operation_execution/'||p_execution_id);
 END IF;
""" + entry + """
 RETURN v_begin;
END $entry$;
DO $patch$
BEGIN
""" + patch + """
END $patch$;
""")
print(r"""
DO $cases$
DECLARE t record; m jsonb; h jsonb; ident text; eid text; k text; out0 jsonb;
 failures text[]:='{}'; bad boolean; wf text:='org/repo/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main';
BEGIN
 FOR t IN SELECT * FROM (VALUES
   ('10101','GPT_NATIVE','profile'),('10102','CLAUDE_NATIVE','other'),
   ('10103','GPT_NATIVE','repair'),('10104','GPT_NATIVE','mismatch'),
   ('10105','GPT_NATIVE','spoof'),('10106','GPT_NATIVE','legacy')
 ) a(run,lane,label) LOOP
   h:=jsonb_build_object('profile_code',t.label,'request_sha256',repeat('b',64));
   m:=jsonb_build_object('executor_mode',case when t.label='mismatch' then 'CLAUDE_NATIVE' else t.lane end,
     'profile_native_execution_identity','GITHUB_OIDC_RUN_ID_V1',
     'governed_caller_method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1',
     'caller_repository','org/repo','caller_run_id',t.run,'profile_native_workflow_run_id',t.run,
     'caller_workflow_ref',wf,'caller_workflow_sha',repeat('a',40));
   IF t.label='legacy' THEN m:=m-'profile_native_execution_identity'; END IF;
   ident:=encode(sha256(convert_to('["LF_PROFILE_NATIVE_WORKFLOW_RUN_ID_V1","org/repo","'||t.run||'","'||t.label||'","'||repeat('b',64)||'"]','UTF8')),'hex');
   eid:='EXEC-PROFILE-GATE2-'||upper(left(ident,24)); k:='router-profile-gate2-run-v1:'||ident;
   bad:=false;
   BEGIN
     out0:=public.lf_profile_execution_begin_from_handoff_v1(h,t.lane,eid,k,
       case when t.label='spoof' then 'foreign' else eid end,'org/repo',t.label,m);
   EXCEPTION WHEN raise_exception THEN
     IF SQLERRM NOT IN ('NATIVE_FRESH_ADMISSION_IDENTITY_UNATTESTED','Reconcile the authenticated executor and the persisted manifest lane') THEN RAISE; END IF;
     bad:=true;
   END;
   IF bad<>(t.label IN ('mismatch','spoof')) THEN failures:=array_append(failures,t.label||':invalid'); END IF;
   IF bad OR t.label='legacy' THEN
     IF EXISTS(SELECT FROM private.lf_execution_pins_v1 WHERE execution_id=eid) THEN failures:=array_append(failures,t.label||':leak'); END IF;
     CONTINUE;
   END IF;
   IF out0->>'owner_lane' IS DISTINCT FROM t.lane OR
      private.lf_d07_recorded_step_scope_v1(eid)->>'owner' IS DISTINCT FROM eid OR
      public.lf_execution_owner_declare_v1(eid,t.lane,eid)->>'idempotent' IS DISTINCT FROM 'true' OR
      public.lf_execution_owner_declare_v1(eid,t.lane,'foreign')->>'outcome' IS DISTINCT FROM 'BLOCKED' THEN
     failures:=array_append(failures,t.label||':binding'); END IF;
   PERFORM public.lf_profile_execution_begin_from_handoff_v1(h,t.lane,eid,k,eid,'org/repo',t.label,m);
   IF (SELECT count(*) FROM private.lf_execution_pins_v1 WHERE execution_id=eid AND pin_kind='OWNER_LANE')<>1 THEN
     failures:=array_append(failures,t.label||':replay'); END IF;
 END LOOP;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION 'Check owner admission: %',failures; END IF;
END $cases$;
ROLLBACK;
""")
