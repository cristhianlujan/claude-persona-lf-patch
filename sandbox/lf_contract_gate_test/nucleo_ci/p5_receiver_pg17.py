"""Exact P5b SQL on a disposable clone after #6058/#6066/#6080."""
import concurrent.futures
import json
import runpy

def qualify(root, query, *, creator_admission=False):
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
    if creator_admission:
        cases = read((here/"nucleo_ci/p5_creator_admission_pg17.sql").read_text())
        for name, passed in cases.items():
            chk("creator_"+name, passed is True, cases)
        print("P5C_CREATOR_ADMISSION_PG17 "+json.dumps(cases),flush=True)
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
    # Reuse C2a's exact scheduled release statement twice. Exercise both
    # expiry conditions and read back the same dispatch without a fresh claim.
    migration,=(root/"supabase/migrations").glob("*_lf_harness_dispatch_terminal_reconciliation_v1.sql")
    tick=migration.read_text().split("CREATE OR REPLACE FUNCTION private.lf_harness_dispatch_tick_v1()")[1]
    release=tick[tick.index(" UPDATE private.lf_harness_dispatch_v1"):tick.index(" GET DIAGNOSTICS rel")]
    sweep="""DO $$DECLARE c private.lf_harness_dispatch_config_v1; BEGIN
        SELECT * INTO c FROM private.lf_harness_dispatch_config_v1 WHERE config_id=1;
        """+release+" END $$;"
    query("""UPDATE private.lf_harness_dispatch_v1 SET claimed_at=clock_timestamp()-
          (SELECT claim_ttl FROM private.lf_harness_dispatch_config_v1 WHERE config_id=1)-interval '1 second'
          WHERE execution_id=:'eid' AND status='CLAIMED';"""+sweep+sweep,eid=before)
    chk("expiry_release",query("""SELECT count(*) FROM private.lf_harness_dispatch_v1
        WHERE execution_id=:'eid' AND status='SUPERSEDED' AND closed_at IS NOT NULL AND dispatch_id=:'dispatch';""",
        eid=before,dispatch=committed["packet"]["binding"]["dispatch_id"]).strip()=="1")
    # Independent psql processes. Keep each transaction open long enough to
    # observe the overlap, then verify server timestamps and durable ownership.
    def race(*jobs):
        def execute(job):
            sql, args = job
            raw = query("""BEGIN;
                SET LOCAL statement_timeout='10s';
                SELECT pg_backend_pid(),extract(epoch from clock_timestamp());
                SELECT pg_sleep(0.25);
                """ + sql + """
                SELECT extract(epoch from clock_timestamp());
                COMMIT;""", **args).strip().splitlines()
            pid, start = raw[0].split("|")
            return pid, float(start), float(raw[-1]), json.loads(raw[-2])
        with concurrent.futures.ThreadPoolExecutor(max_workers=len(jobs)) as pool:
            rows = list(pool.map(execute, jobs))
        chk("sessions_"+jobs[0][1]["eid"], len({r[0] for r in rows})==len(rows)
            and max(r[1] for r in rows)<min(r[2] for r in rows), [r[:3] for r in rows])
        return [r[3] for r in rows]

    def external(eid,lane,run):
        return ("SELECT public.lf_harness_agent_claim_v1(:'eid',:'lane','fixture:owner',private.p5b_caller(:'run'));",
                dict(eid=eid,lane=lane,run=run))

    for tag,lane in (("same","fixture:p5b"),("different","fixture:other")):
        left,right,dead=["ZZT-P5B-"+tag+"-"+name for name in ("A","B","DONE")]
        setup(dead)
        query("UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=now() WHERE execution_id=:'eid';",eid=dead)
        setup(left)
        read("SELECT private.p5b_setup(:'eid',true,:'lane');",eid=right,lane=lane)
        a,b,closed,foreign=race(external(left,"fixture:p5b","9101"),external(right,lane,"9102"),
            external(dead,"fixture:p5b","9103"),
            ("SELECT public.lf_harness_dispatch_claim_v1('fixture:p5b','foreign');",{}))
        chk(tag+"_terminal",closed.get("outcome")=="FAIL" and foreign.get("outcome")=="EMPTY"
            and query("SELECT count(*) FROM private.lf_harness_dispatch_v1 WHERE execution_id=:'eid' AND claimed_by IS NOT NULL;",eid=dead).strip()=="0",closed)
        for key,pkt,expected in ((left,a,"fixture:p5b"),(right,b,lane)):
            binding=pkt.get("packet",{}).get("binding",{})
            chk(key,pkt.get("outcome")=="CLAIMED" and binding.get("execution_id")==key
                and binding.get("lane")==expected and query("""SELECT count(*) FROM private.lf_harness_dispatch_v1
                WHERE execution_id=:'eid' AND lane=:'lane' AND dispatch_id=:'id' AND status='CLAIMED'
                AND claimed_by='fixture:owner';""",eid=key,lane=expected,id=binding["dispatch_id"]).strip()=="1",pkt)
        if not all(x.get("outcome")=="CLAIMED" for x in (a,b)):
            continue
        good_b=result(b,material)
        # Submit B's packet against A while B consumes the authentic result.
        def submit(key):
            return ("SELECT public.lf_harness_agent_result_v1(:'eid',:'lane','fixture:owner',private.p5b_caller('9104'),:'body'::jsonb);",
                    dict(eid=key,lane=lane if key==right else "fixture:p5b",body=json.dumps(good_b)))
        failure,success=race(submit(left),submit(right))
        chk(tag+"_isolated",failure.get("outcome")=="FAIL" and success.get("outcome")=="CONSUMED"
            and row_count(left)==0 and row_count(right)==1, [failure,success])
        chk(tag+"_resume",ret(left,result(a,material)).get("outcome")=="CONSUMED"
            and row_count(left)==row_count(right)==1)
    query("""INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,completed_at)
        VALUES('ZZT-P5B-LEGACY-END','P4_FIXTURE','OTHER','fixture','COMPLETED',now());
        INSERT INTO private.lf_harness_dispatch_v1(execution_id,operation_code,lane,classification)
        VALUES('ZZT-P5B-LEGACY-END','P4_FIXTURE','fixture:legacy','RESUME_SAME_EXECUTION');""")
    legacy=read("SELECT public.lf_harness_dispatch_claim_v1('fixture:legacy','fixture-owner');")
    chk("legacy_terminal",legacy.get("code")=="FRESHNESS_INVALIDATION_DISPATCH_EXECUTION_NOT_IN_PROGRESS"
        and legacy.get("action") and query("""SELECT count(*) FROM private.lf_harness_dispatch_v1
        WHERE execution_id='ZZT-P5B-LEGACY-END' AND status='SUPERSEDED' AND claimed_by IS NULL;""").strip()=="1",legacy)
    # P5c: one fresh eligible dispatch, two simultaneous consumers, one receipt.
    pilot="ZZT-P5B-P5C-SINGLE"
    setup(pilot)
    replies=race(external(pilot,"fixture:p5b","9201"),external(pilot,"fixture:p5b","9202"))
    print("P5C_PG17_ATTEMPTS "+json.dumps([{k:v.get(k) for k in ("outcome","code","deadline","action")} for v in replies]),flush=True)
    winners=[v for v in replies if v.get("outcome")=="CLAIMED"]
    losers=[v for v in replies if v.get("outcome")=="WAIT"]
    chk("pilot_race",len(winners)==len(losers)==1 and losers[0].get("deadline") and losers[0].get("action"),replies)
    report.raise_if_failed()
    receipt=ret(pilot,result(winners[0],material))
    evidence=read("""SELECT jsonb_build_object(
        'execution',e.execution_id,'dispatch',d.dispatch_id,'owner',d.claimed_by,
        'status',d.status,'closed',d.closed_at IS NOT NULL,'lease_released',e.lease_owner IS NULL,
        'claims',(SELECT count(*) FROM private.lf_execution_pins_v1 p
                  WHERE p.execution_id=e.execution_id AND p.pin_kind='ARTIFACT' AND p.pin_key LIKE 'p5b:claim:%'),
        'overlap',(SELECT count(*) FROM private.lf_harness_dispatch_v1 x
                   WHERE x.execution_id=e.execution_id AND x.dispatch_id<>d.dispatch_id
                   AND x.claimed_at IS NOT NULL AND x.claimed_at<d.closed_at
                   AND (x.closed_at IS NULL OR x.closed_at>d.claimed_at)))
        FROM private.lf_harness_dispatch_v1 d JOIN public.lf_operation_execution e USING(execution_id)
        WHERE d.execution_id=:'eid' AND d.dispatch_id=:'did';""",
        eid=pilot,did=winners[0]["packet"]["binding"]["dispatch_id"])
    evidence.update(outcome=receipt.get("outcome"),steps=row_count(pilot),
                    receipt_sha256=receipt.get("receipt_sha256"),entrants=len(replies))
    print("P5C_PG17_READBACK "+json.dumps(evidence,sort_keys=True),flush=True)
    chk("pilot_readback",evidence["claims"]==evidence["steps"]==1 and evidence["overlap"]==0
        and evidence["closed"] and evidence["lease_released"] and evidence["owner"]=="fixture:owner"
        and evidence["status"]=="DONE" and evidence["outcome"]=="CONSUMED" and evidence["receipt_sha256"],evidence)
    report.raise_if_failed()
    print("P5B_RECEIVER_PG17_PASS",flush=True)
