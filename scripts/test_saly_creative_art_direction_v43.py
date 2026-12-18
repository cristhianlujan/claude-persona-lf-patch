"""Real Chromium + OCR post-production protocol test; judge inputs are fixtures, not aesthetic approval."""
from copy import deepcopy
from pathlib import Path
import io
import json
import tempfile
from contextlib import redirect_stdout
from saly_creative_art_direction_v43 import *
from test_saly_creative_png_v4 import reject

def direction_for(spec):
    b=brief(spec)
    d={"schema":VERSION,"order_id":b["order_id"],"spec_sha256":b["spec_sha256"],
       "baseline_plan_sha256":b["baseline_plan_sha256"],"attempt":1,
       "intent":"Agrupar información relacionada y mantener la identidad transaccional de esta pantalla.",
       "variant":b["variants"][0],"styles":{},"selection":{},"previous":None,
       "layout_gaps_px":[38,48,60,62,30,72] if b["gap_count"]==6 else [22,22,22,22,22]}
    if spec["layout"]=="SOLICITAR_ADELANTO_V1":
        d["styles"]={"request.hero":{"style0.padding_y_px":{"value":14,"reason":"Reducir la masa visual del saldo sin modificar el monto."}}}
    return d

def judge_fixture(c,passed):
    criteria={k:{"assessment":"PASS","observation":"Fixture de protocolo; no equivale a evaluación estética real."} for k in CRITERIA}
    if not passed: criteria["composition"]["assessment"]="OBSERVED"
    return {"schema":JUDGE,"candidate_sha256":c["sha256"],"order_id":c["order_id"],
            "spec_sha256":c["spec_sha256"],"attempt":c["attempt"],"verdict":"PASS" if passed else "REVISE",
            "criteria":criteria,"summary":"Fixture de prueba de transporte, no aprobación visual de un juez GPT."}

def actual(spec,root,d,previous=None):
    p=root/"candidate.png";r=root/"receipt.json"
    candidate=make_candidate(spec,d,p,r,previous)
    png=p.read_bytes(); receipt=json.loads(r.read_text())
    buf=io.StringIO()
    with redirect_stdout(buf): emit_candidate(candidate,png,receipt)
    read=read_candidate_log(buf.getvalue())
    assert read==(candidate,png,receipt)
    assert receipt["component_plan"]["art_direction"]["layout_gaps_px"]==d["layout_gaps_px"]
    assert receipt["final_ocr"]=="PASS"
    print("ART_REAL_RENDER",spec["layout"],d["attempt"],candidate["sha256"],receipt["design_qa"]["score"],receipt["literals_checked"])
    return candidate,png,receipt

def test_live_workflow_transport():
    import yaml
    import subprocess
    from pathlib import Path
    path=Path(".github/workflows/saly-creative-render.yml")
    raw=path.read_text()
    workflow=yaml.load(raw,Loader=yaml.BaseLoader)
    assert set(workflow["jobs"])=={"deploy-gateway","render","web-draft-intake"}
    web=workflow["jobs"]["web-draft-intake"]
    for gate in ("github.event_name == 'issue_comment'", "github.event.issue.number == 4886",
                 "github.event.issue.pull_request == null", "github.event.comment.user.login == 'cristhianlujan'",
                 "github.event.comment.author_association == 'OWNER'",
                 "github.event.comment.body == '/crear-web-drafts SALY_WEB_20261205'"):
        assert gate in web["if"]
    assert "/crear-web-drafts" not in workflow["jobs"]["render"]["if"]
    assert web["permissions"]=={"contents":"read","id-token":"write","issues":"write"}
    assert web["steps"][0]["with"]["ref"]=="refs/heads/main"
    assert web["steps"][0]["with"]["persist-credentials"]=="false"
    intake=web["steps"][1]["run"]
    assert 'CREATE_WEB_DRAFTS' in intake and 'render_authorized==false' in intake
    assert '.result.count==13' in intake and '.=="BORRADOR"' in intake
    assert 'action:"RECORD"' not in intake and 'action:"SPEC"' not in intake
    assert "issue_comment" in workflow["on"]
    for job in workflow["jobs"].values():
        for step in job["steps"]:
            if "run" in step:
                subprocess.run(["bash","-n"],input=step["run"],text=True,check=True)
    steps={s.get("name"):s for s in workflow["jobs"]["render"]["steps"] if "name" in s}
    report=steps["Report back on the issue"]["run"]
    assert report.count('gh api "repos/${GITHUB_REPOSITORY}/issues/4886/comments"')==1
    assert report.count('V4.3_STATE $ORDER_ID')==3
    assert 'candidate_job_id' in report and 'RECORDED' in report and 'READY_TO_RECORD' in report
    assert steps["Record bytes through gateway"]["if"]=="env.EXPERIMENT == '' && (env.ART_STAGE == '' || env.ART_STAGE == 'judge')"
    assert 'state=="READY_TO_RECORD"' in steps["Record bytes through gateway"]["run"]
    print("ART_WORKFLOW_YAML_BASH_AND_GATE_PASS")


def test_candidate_log_transport():
    from unittest.mock import patch
    from subprocess import CompletedProcess, CalledProcessError
    import saly_creative_art_direction_v43 as art
    # Direct success retains old behavior; failure uses the scoped CLI archive.
    with patch.object(art,"gh",return_value="direct"):
        assert art.candidate_log("owner/repo",12,34)=="direct"
    with patch.object(art,"gh",side_effect=CalledProcessError(1,["gh"])), patch.object(
            art.subprocess,"run",return_value=CompletedProcess([],0,b"archive",b"")) as run:
        assert art.candidate_log("owner/repo",12,34)=="archive"
        assert run.call_args.args[0]==["gh","run","view","12","--repo","owner/repo","--job","34","--log"]
    with patch.dict(art.os.environ,{"GH_TOKEN":"mock_token"}), patch.object(
            art,"gh",side_effect=CalledProcessError(1,["gh"])), patch.object(
            art.subprocess,"run",side_effect=[CalledProcessError(1,["gh"]),CompletedProcess([],0,b"rest",b"")]) as run:
        assert art.candidate_log("owner/repo",12,34)=="rest"
        args=run.call_args.args[0]
        assert "--location" in args and "--location-trusted" not in args
        assert "https://api.github.com/repos/owner/repo/actions/jobs/34/logs" in args
        assert run.call_args.kwargs["input"]==b'header = "Authorization: Bearer mock_token"\n'
        assert "mock_token" not in " ".join(args)
    print("ART_CANDIDATE_LOG_TRANSPORT_FALLBACK_PASS")


if __name__=="__main__":
    test_live_workflow_transport()
    test_candidate_log_transport()
    specs=json.loads(Path("sandbox/creative_factory/v4/screens.json").read_text())
    for spec in specs:
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);d=direction_for(spec)
            bad=deepcopy(d);bad["styles"]={"request.hero":{"color":{"value":"red","reason":"No debe permitir color arbitrario."}}} if spec["layout"]=="SOLICITAR_ADELANTO_V1" else {"home.balance":{"color":{"value":"red","reason":"No debe permitir color arbitrario."}}}
            reject(lambda:directed(spec,bad),"ART_PROTECTED_STYLE")
            bad=deepcopy(d);bad["spec_sha256"]="f"*64
            reject(lambda:directed(spec,bad),"ART_STALE_BRIEF")
            bad=deepcopy(d);bad["layout_gaps_px"][0]=999
            reject(lambda:directed(spec,bad),"ART_GAP_ENVELOPE")
            c,png,receipt=actual(spec,root,d)
            observed=judge_fixture(c,False)
            state={"state":"AWAITING_VISUAL_JUDGE","candidate":c,"candidate_run_id":1,"candidate_job_id":2}
            command={"run_id":1,"job_id":2,"verdict":observed}
            enforce_sequence(None,"candidate",d)
            enforce_sequence(state,"judge",command)
            reject(lambda:enforce_sequence(state,"candidate",d),"ART_CHAIN_ALREADY_STARTED")
            reject(lambda:enforce_sequence(state,"judge",{**command,"job_id":999}),"ART_STALE_RUN")
            assert latest_state(spec["order_id"],[{"id":1,"user":{"login":"owner"},"body":f'V4.3_STATE {spec["order_id"]} '+json.dumps(state)}]) is None
            assert latest_state(spec["order_id"],[{"id":2,"user":{"login":"github-actions[bot]"},"body":f'V4.3_STATE {spec["order_id"]} '+json.dumps(state)}])==state
            closed={**state,"state":"RECORDED"}
            reject(lambda:enforce_sequence(closed,"judge",command),"ART_CHAIN_CLOSED_OR_MISSING")
            assert release(spec,c,png,receipt,observed)["state"]=="REVISE"
            if receipt["design_qa"]["score"]<5:
                reject(lambda:release(spec,c,png,receipt,judge_fixture(c,True)),"POST_DESIGN_QA_MINIMUM")
            stale=judge_fixture(c,True);stale["candidate_sha256"]="f"*64
            reject(lambda:release(spec,c,png,receipt,stale),"JUDGE_STALE_CANDIDATE")
            reject(lambda:release(spec,c,png+b"x",receipt,judge_fixture(c,True)),"POST_BYTES_CHANGED")
            altered=deepcopy(receipt);altered["literals_missing"]=1
            reject(lambda:release(spec,c,png,altered,judge_fixture(c,True)),"POST_BYTES_CHANGED")
            d2=deepcopy(d);d2["attempt"]=2
            d2["previous"]={"run_id":1,"job_id":2,"verdict":observed}
            prev={"candidate":c,"receipt":receipt}
            enforce_sequence(state,"candidate",d2)
            reviewed={**state,"state":"REVISE","judge_sha256":digest(observed)}
            enforce_sequence(reviewed,"candidate",d2)
            reject(lambda:enforce_sequence(reviewed,"judge",command),"ART_CANDIDATE_ALREADY_JUDGED")
            reject(lambda:directed(spec,d2,prev),"ART_CORRECTION_UNCHANGED")
            if spec["layout"]=="SOLICITAR_ADELANTO_V1":
                d2["layout_gaps_px"]=[48,60,72,72,40,76]
            else:
                d2["layout_gaps_px"][2]+=4;d2["layout_gaps_px"][3]-=4
            c2,png2,receipt2=actual(spec,root,d2,prev)
            assert c2["sha256"]!=c["sha256"]
            from test_saly_creative_cognition_v44 import exercise_real_production, exercise_explore_contract
            exercise_real_production(spec,d,c,png,receipt,d2,c2,png2,receipt2)
            from test_saly_visual_learning_quality_v1 import exercise_quality, exercise_review_audit
            exercise_quality(spec,d)
            exercise_review_audit(spec,d,png,receipt,d2,png2,receipt2)
            from test_saly_creative_v44_pipeline import exercise_pipeline
            exercise_pipeline(spec,d,root)
            if spec["layout"]=="SOLICITAR_ADELANTO_V1":
                exercise_explore_contract(spec)
            reject(lambda:release(spec,c2,png2,receipt2,judge_fixture(c,True)),"JUDGE_STALE_CANDIDATE")
            final=release(spec,c2,png2,receipt2,judge_fixture(c2,True))
            assert final["state"]=="READY_TO_RECORD"
            assert final["receipt"]["sha256"]==sha(png2)
            assert final["receipt"]["visual_judge_sha256"]==digest(judge_fixture(c2,True))
            bad=deepcopy(d2);bad["attempt"]=4
            reject(lambda:directed(spec,bad,prev),"ART_ATTEMPT_OR_INTENT")
            if spec["layout"]=="SOLICITAR_ADELANTO_V1":
                d3=deepcopy(d2);d3["attempt"]=3;d3["previous"]={"run_id":3,"job_id":4,"verdict":judge_fixture(c2,False)}
                d3["layout_gaps_px"][2]-=2;d3["layout_gaps_px"][3]+=2
                c3,png3,receipt3=actual(spec,root,d3,{"candidate":c2,"receipt":receipt2})
                assert release(spec,c3,png3,receipt3,judge_fixture(c3,False))["state"]=="EXHAUSTED"
                print("ART_EXHAUSTION_NO_DELIVERY_PASS")
            print("ART_POSTPRODUCTION_PROTOCOL_PASS",spec["layout"],"REVISE->RENDER->PASS")
    print("ART_DIRECTOR_AND_POSTPRODUCTION_PASS")
