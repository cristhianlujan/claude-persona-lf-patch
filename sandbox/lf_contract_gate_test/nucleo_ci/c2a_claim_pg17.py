"""C2a: replay the general claim before and after the exact candidate in disposable PG17."""
import json
import subprocess
import uuid

CODE = "FRESHNESS_INVALIDATION_DISPATCH_EXECUTION_NOT_IN_PROGRESS"

def qualify(root, cmd, query, migration, owner_dispatch):
    # Use the same full native clone and actual #6058 predecessor. D07 parity
    # compares independent clones so generated identities and budgets cannot leak.
    pos = cmd.index("-d") + 1
    baseline_cmd = cmd.copy()
    baseline_cmd[pos] = "c2a_before_" + uuid.uuid4().hex
    admin = cmd.copy()
    admin[pos] = "template1"
    subprocess.run(admin, input="CREATE DATABASE " + baseline_cmd[pos] + " TEMPLATE " + cmd[pos] + ";",
                   text=True, check=True, timeout=60)

    def baseline_query(sql, **kwargs):
        args = baseline_cmd.copy()
        for k, v in kwargs.items():
            args.extend(["-v", k + "=" + str(v)])
        return subprocess.run(args, input=sql, text=True, stdout=subprocess.PIPE,
                              check=True, timeout=60).stdout

    def ordinary(q):
        # Rollback-only exercise; compare the actual public claim JSON before/after.
        raw = q("""BEGIN;
          INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status)
          VALUES('c2a-ordinary','ACTUALIZACION_DB_LF','MIGRATION','fixture','IN_PROGRESS');
          INSERT INTO private.lf_harness_dispatch_v1
            (dispatch_id,execution_id,operation_code,cursor_step,lane,classification) OVERRIDING SYSTEM VALUE
          VALUES(990001,'c2a-ordinary','ACTUALIZACION_DB_LF',NULL,'fixture:c2a','RESUME_SAME_EXECUTION');
          SELECT jsonb_build_object(
            'invalid',public.lf_harness_dispatch_claim_v1('fixture:c2a','!'),
            'empty',public.lf_harness_dispatch_claim_v1('fixture:empty','fixture-owner'));
          SELECT public.lf_harness_dispatch_claim_v1('fixture:c2a','fixture-owner');
          SELECT to_jsonb(d)-'created_at'-'claimed_at' FROM private.lf_harness_dispatch_v1 d WHERE dispatch_id=990001;
          ROLLBACK;""").strip().splitlines()
        report=[json.loads(line) for line in raw if line.startswith("{")]
        assert len(report)==3 and report[0]["invalid"]["code"]=="DISPATCH_OWNER_INVALID",report
        assert report[0]["empty"]["outcome"]=="EMPTY" and report[1]["outcome"]=="CLAIMED",report
        assert report[2]["status"]=="CLAIMED" and report[2]["claimed_by"]=="fixture-owner",report
        # Optional plan material can contain timestamps generated at observation time.
        report[1]["recovery_plan_present"]=report[1].pop("recovery_plan",None) is not None
        return report

    before_ordinary=ordinary(baseline_query)
    before=owner_dispatch(root,baseline_query)

    # Reproduce #8865 failure against the published predecessor, then rollback
    # and install the exact candidate; the real historical row is never used in PG17.
    fixture_terminal="""INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,completed_at)
        VALUES('c2a-terminal','ACTUALIZACION_DB_LF','MIGRATION','fixture','COMPLETED',now());
      INSERT INTO private.lf_harness_dispatch_v1(dispatch_id,execution_id,operation_code,lane,classification)
      OVERRIDING SYSTEM VALUE VALUES(990002,'c2a-terminal','ACTUALIZACION_DB_LF','fixture:c2a','RESUME_SAME_EXECUTION');"""
    old=query("BEGIN;"+fixture_terminal+"""
        SELECT public.lf_harness_dispatch_claim_v1('fixture:c2a','fixture-owner'); ROLLBACK;""").strip().splitlines()
    old=json.loads(next(v for v in old if v.startswith("{")))
    assert old["outcome"]=="CLAIMED" and old["continuation"]["decision"]=="NOT_CONTINUABLE",old

    query(migration.read_text())

    after_ordinary=ordinary(query)
    assert before_ordinary==after_ordinary,(before_ordinary,after_ordinary)
    # The stale row must close with a code/action and no claim; next call is EMPTY.
    result=query("BEGIN;"+fixture_terminal+"""
      SELECT public.lf_harness_dispatch_claim_v1('fixture:c2a','fixture-owner');
      SELECT to_jsonb(d) FROM private.lf_harness_dispatch_v1 d WHERE dispatch_id=990002;
      SELECT public.lf_harness_dispatch_claim_v1('fixture:c2a','fixture-owner');
      SELECT jsonb_build_object('execution_status',status) FROM public.lf_operation_execution WHERE execution_id='c2a-terminal'; ROLLBACK;""")
    result=[json.loads(v) for v in result.splitlines() if v.startswith("{")]
    assert result[0]["code"]==CODE and result[0]["outcome"]=="BLOCKED" and result[0]["action"],result
    assert result[1]["status"]=="SUPERSEDED" and result[1]["claimed_by"] is None and result[1]["claimed_at"] is None and result[1]["closed_at"],result
    assert result[2]["outcome"]=="EMPTY" and result[3]["execution_status"]=="COMPLETED",result

    print("C2A_DISPATCH_PG17 before_bug=CLAIMED after=BLOCKED/SUPERSEDED ordinary_exact_parity=1 execution_unchanged=COMPLETED next=EMPTY fixture_only=true",flush=True)
    return before
