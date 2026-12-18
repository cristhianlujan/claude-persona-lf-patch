"""Exact P5b SQL on a disposable clone after #6058/#6066/#6080."""
import concurrent.futures
import json
import runpy

def qualify(root, query):
    here=root/"sandbox/lf_contract_gate_test"
    query((here/"nucleo_ci/p5_receiver_pg17.sql").read_text(),request=(here/"nucleo_ci/r_p2b/ci_rejected.json").read_text())
    report=runpy.run_path(str(here/"transversal_assets/validation_report/validation_report.py"))["ValidationReport"](name="p5b-receiver-pg17")
    def read(sql,**kw):
        return json.loads(query(sql,**kw))
    def chk(case,ok,detail=None):
        report.check(case,bool(ok),"P5B_RECEIVER_"+case.upper(),{"action":"Correct this exact receiver case and replay.","detail":detail})
    def setup(eid):
        return read("SELECT private.p5b_setup(:'eid');",eid=eid)
    def claim(eid,run="9001",rollback=False):
        q="SELECT public.lf_harness_agent_claim_v1(:'eid','fixture:p5b','fixture:owner',private.p5b_caller(:'run'));"
        return read(("BEGIN;"+q+"ROLLBACK;") if rollback else q,eid=eid,run=run)
    def ret(eid,body,rollback=False):
        q="SELECT public.lf_harness_agent_result_v1(:'eid','fixture:p5b','fixture:owner',private.p5b_caller('9003'),:'body'::jsonb);"
        return read(("BEGIN;"+q+"ROLLBACK;") if rollback else q,eid=eid,body=json.dumps(body))
    def result(packet,material):
        digest=query("SELECT private.lf_canonical_sha256_v1(:'material'::jsonb);",material=json.dumps(material)).strip()
        return {"schema_version":"LF_HARNESS_AGENT_RESULT_V1","binding":packet["packet"]["binding"],
                "packet_sha256":packet["packet_sha256"],"material":material,"material_sha256":digest}
    def row_count(eid):
        return int(query("SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id=:'eid';",eid=eid))
    eid="ZZT-P5B-RACE"
    setup(eid)
    reserved=read("SELECT public.lf_execution_pin_produce_v1(:'eid','ARTIFACT','p5b:claim:999',repeat('d',64),'E1','{}');",eid=eid)
    chk("enrolled_reserved_pin",reserved.get("code")=="API_DATA_CONTRACT_P5_PACKET_MISMATCH" and reserved.get("action"),reserved)
    collision="ZZT-P5B-R2-COLLISION"
    read("SELECT private.p5b_setup(:'eid',false);",eid=collision)
    legacy=read("SELECT public.lf_execution_pin_produce_v1(:'eid','ARTIFACT','p5b:consumed:999',repeat('d',64),'E1','{}');",eid=collision)
    refusal=read("SELECT public.lf_harness_agent_bind_v1(:'eid','fixture:p5b','fixture:owner',private.p5b_caller('9001'));",eid=collision)
    chk("legacy_namespace_collision",legacy.get("outcome")=="PINNED" and refusal.get("outcome")=="FAIL"
        and refusal.get("code")=="IDEMPOTENCY_CONCURRENCY_P5_RECEIVER_ACTIVE" and refusal.get("action")
        and query("SELECT count(*) FROM private.lf_execution_pins_v1 WHERE execution_id=:'eid' AND pin_kind='OWNER_LANE';",eid=collision).strip()=="0",refusal)
    old=read("SELECT public.lf_harness_dispatch_claim_v1('fixture:p5b','fixture:foreign');")
    chk("legacy_isolation",old["outcome"]=="EMPTY",old)
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        a,b=[f.result() for f in [pool.submit(claim,eid,"9001"),pool.submit(claim,eid,"9002")]]
    print("P5B_RACE "+json.dumps([a,b]),flush=True)
    claims=[(run,x) for run,x in zip(("9001","9002"),(a,b)) if x.get("outcome")=="CLAIMED"]
    waits=[x for x in (a,b) if x.get("outcome")=="WAIT"]
    chk("race",len(claims)==1 and len(waits)==1 and bool(waits[0].get("deadline")) and bool(waits[0].get("action")))
    if len(claims)!=1:
        report.raise_if_failed()
        return
    run,packet=claims[0]
    replay=claim(eid,run)
    chk("claim_ack_lost",replay.get("replay") is True and replay.get("packet_sha256")==packet["packet_sha256"],replay)
    material=json.loads((here/"nucleo_ci/r_p2b/ci_rejected.json").read_text())
    good=result(packet,material)
    bad={**good,"packet_sha256":"0"*64,"material_sha256":"1"*64,"material":{}}
    rejected=ret(eid,bad)
    print("P5B_MULTI_FAIL "+json.dumps(rejected),flush=True)
    chk("multi_fail",rejected.get("outcome")=="FAIL" and rejected.get("recorder_called") is False
        and rejected.get("validation_report",{}).get("failure_count",0)>=3 and row_count(eid)==0
        and rejected.get("live_validation",{}).get("validation_report",{}).get("verdict")=="FAIL"
        and all(x.get("action") for x in rejected["validation_report"]["failures"]),rejected)
    # Roll back a full return before acknowledgement, then repeat against the
    # same claim. A clean readback must not exist until the transaction commits.
    uncommitted=ret(eid,good,rollback=True)
    chk("return_pre_ack_rollback",uncommitted.get("outcome")=="CONSUMED" and row_count(eid)==0,uncommitted)
    consumed=ret(eid,good)
    print("P5B_CONSUMED "+json.dumps(consumed),flush=True)
    chk("consumption_readback",consumed.get("outcome")=="CONSUMED" and row_count(eid)==1
        and consumed.get("next_cursor")=="agent_next" and query("SELECT count(*) FROM private.lf_execution_transition_receipts_v1 WHERE execution_id=:\'eid\' AND receipt_sha256=:\'sha\' AND decision_material#>>\'{live_validation,validation_report,verdict}\'=\'PASS\';",eid=eid,sha=consumed.get("transition_receipt_sha256","")).strip()=="1",consumed)
    repeat=ret(eid,good)
    chk("return_ack_lost",repeat.get("replay") is True and repeat.get("receipt_sha256")==consumed.get("receipt_sha256")
        and row_count(eid)==1,repeat)
    chk("changed_replay",ret(eid,{**good,"material_sha256":"f"*64}).get("outcome")=="FAIL" and row_count(eid)==1)
    before="ZZT-P5B-BEFORE"
    setup(before)
    provisional=claim(before,rollback=True)
    committed=claim(before)
    chk("claim_pre_ack_rollback",provisional.get("outcome")=="CLAIMED" and committed.get("outcome")=="CLAIMED"
        and committed["packet"]["binding"]["lease_fence"]==1)
    stale=result(committed,material)
    query("UPDATE public.lf_operation_execution SET lease_expires_at=clock_timestamp()-interval '1 second' WHERE execution_id=:'eid';",eid=before)
    reject=ret(before,stale)
    chk("late_fence",reject.get("outcome")=="FAIL" and any(x.get("code")=="FRESHNESS_INVALIDATION_P5_FENCE_STALE" for x in reject.get("validation_report",{}).get("failures",[]))
        and row_count(before)==0,reject)
    print("P5B_FENCE "+json.dumps(reject),flush=True)
    report.raise_if_failed()
    print("P5B_RECEIVER_PG17_PASS",flush=True)
