"""One-shot public-safe active-chat receiver proof; not a live Creator judgment."""
import json, os, pathlib, runpy
root=pathlib.Path.cwd()
m=runpy.run_path(str(root/"scripts/lf_profile_native_resume.py"),run_name="sandbox_issue_receiver")
eid="EXEC-NATIVE-ISSUE-"+os.environ["GITHUB_RUN_ID"]
calls=[]
require_judgment=os.environ.get("LF_NATIVE_EVALUATION_READBACK_PROBE")=="true"
def edge(url,body,headers):
    assert url=="http://127.0.0.1:1" and body["execution_id"]==eid
    assert body["action"]=="profile_native_creator_step_batch_v1"
    calls.append(body["steps"])
    first=len(calls)==1
    cursor="build" if first else "github_write"
    if first:
        assert body["steps"][0]["step_id"]=="design"
    else:
        assert len(calls)==2 and body["steps"][0]["step_id"]=="build"
        item=body["steps"][0]
        assert item["evidence_ref"].startswith("github://"+os.environ["GITHUB_REPOSITORY"]+"/issues/comments/")
        p=item["evidence_payload"]
        assert m["GitHubIssueDispatchReceiver"].digest(p["sandbox_material"])==p["artifact_sha256"]
        assert pathlib.Path("native-issue-dispatch-receipt.json").is_file()
        print("SAME_EXECUTION_SUCCESSOR_SUBMITTED_TO_FIXTURE_EDGE",flush=True)
    execute={"step_id":cursor,"judge_evidence_required":True,
             "action":"profile_native_creator_step_batch_v1" if first else "github_write_SEPARATE_GOVERNED_GATE",
             "mode":"BUILD_AND_SUBMIT" if first else "SEPARATE_GOVERNED_GATE"}
    if first:
        execute.update(request_label="lf-profile-resume-governed",
            request={"schema_version":"LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1","execution_id":eid,
                     "steps":[{"step_id":cursor,"evidence_ref":None,"evidence_payload":{}}]})
    else:
        execute["effect_authority"]=False
    return 200,{**({"native_evaluation_required":True} if require_judgment and not first else {}),
                "outcome":"CREATOR_STEP_BATCH_RECORDED","operation_code":"CREACION_PERFIL_LF",
                "execution_id":eid,"child_execution_id":eid,"steps_recorded":1,
                "next_step":cursor if first else "github_write_SEPARATE_GOVERNED_GATE",
                "child_completed":False,"continuation_disposition":"CONTINUE",
                "cursor_source":"HARNESS_RECOVERY_PLAN_AND_LEDGER_READBACK",
                "recovery_plan":{"schema_version":"LF_HARNESS_RECOVERY_VIEW_V1",
                 "recovery_action":"CONTINUE_SAME_EXECUTION","cursor":cursor,
                 "judge_required_for_every_build":True,"approvals_transferred":False,
                 "pending_steps":[{"step_id":cursor,"decision":"BUILD","execute":execute}]}}
m["main"].__globals__.update(call_json=edge,oidc=lambda:"fixture-token")
os.chdir(os.environ["TEST_DIR"])
# Regression of a pre-effect transport/readback refusal. Reuse the actual
# existing receiver; the first call is deliberately refused, the second
# uses the real exact-head readback, local claim, timer and GitHub polling.
receiver=m["GitHubIssueDispatchReceiver"]
real_head=receiver.head_current
preflight={"calls":0,"injected_refusal":False,"contract_seen":False}
real_call=receiver.__call__
def checked_head(self):
    preflight["calls"]+=1
    if preflight["calls"]==1:
        preflight["injected_refusal"]=True
        return False
    return real_head(self)
def checked_call(self,cp):
    if preflight["injected_refusal"]:
        resolution=cp["pre_stop_resolution"]
        assert resolution["execution_id"]==eid and resolution["cursor"]=="build"
        assert resolution["action"]=="RESOLVE_CAUSE_REUSE_AND_RESUBMIT"
        assert "DISCOVER_EXISTING_CAPABILITIES_AND_VERIFIED_SOLUTIONS" in resolution["required_checks"]
        assert resolution["effect_authority"] is False and resolution["blocker_accredited"] is False
        assert resolution["request_sha256"]==receiver.digest(cp["recovery_plan"]["next_step"]["execute"])
        preflight["contract_seen"]=True
    return real_call(self,cp)
receiver.head_current=checked_head
receiver.__call__=checked_call
rc=m["main"]({"kind":"CREATOR_STEP_BATCH","execution_id":eid,
              "steps":[{"step_id":"design","evidence_ref":"fixture://design","evidence_payload":{}}]})
cp=json.loads(pathlib.Path("profile-native-continuation.json").read_text())
assert rc==75 and len(calls)==2, (rc,len(calls))
assert cp["next_step"]=="github_write_SEPARATE_GOVERNED_GATE" and cp["terminal_response_allowed"] is False
assert preflight["injected_refusal"] and preflight["contract_seen"] and preflight["calls"]>=3
metrics=cp["creator_transport_metrics"]
assert metrics["pre_stop_resolution_count"]==1 and metrics["pre_stop_delivery_recovered_count"]==1
assert metrics["worker_handoffs"]==2
receipt_path=pathlib.Path("native-issue-dispatch-receipt.json")
receipt=json.loads(receipt_path.read_text())
receipt["pre_stop_observation"]={**preflight,"resolution":metrics["last_pre_stop_resolution"],
    "first_refusal_injected":True,"existing_receiver_reused":True,
    "native_transport_consumed":True,"recorder_fixture":True,"effect_authority":False}
receipt_path.write_text(json.dumps(receipt,sort_keys=True)+"\n",encoding="utf-8")
print("HARNESS_PRE_STOP_REISSUE_CONSUMED_EXISTING_RECEIVER",flush=True)
if require_judgment:
    # A real native transport receipt cannot stand in for a durable cognitive
    # specialized judgment. The simulated recorder deliberately omits
    # the required readback. This is a falsification experiment, not a real
    # judgment or successful end-to-end evaluation.
    audit=cp["native_evaluation_continuation"]
    assert audit["state"]=="UNDETERMINED" and audit["advance"] is False
    assert audit["action"]=="RECOVER_SPECIALIZED_JUDGMENT_READBACK"
    assert cp["owning_chat_continuation"]["action"]==audit["action"]
    receipt_path=pathlib.Path("native-issue-dispatch-receipt.json")
    receipt=json.loads(receipt_path.read_text())
    receipt["cognitive_boundary_observation"]={
        "required_readback_present":False,"actual_runner_invoked":True,
        "native_transport_consumed":True,"recorder_fixture":True,
        "runner_exit":rc,"recorder_calls":len(calls),"refusal":audit,
        "real_judgment_attested":False,"independent_audit_attested":False,
        "end_to_end_pass":False,"effect_authority":False}
    receipt_path.write_text(json.dumps(receipt,sort_keys=True)+"\n",encoding="utf-8")
    print("ACTUAL_NATIVE_TRANSPORT_CONSUMED; COGNITIVE_READBACK_REFUSED; REAL_EVALUATION_NOT_ATTESTED",flush=True)
else:
    print("MAIN_ACTUAL_RECEIVER_PASS; SEPARATE_EFFECT_GATE_PRESERVED",flush=True)
