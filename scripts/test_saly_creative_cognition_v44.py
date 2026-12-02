"""V4.4 transport/gate fixtures only. No fixture is an actual GPT aesthetic verdict."""
from copy import deepcopy
from pathlib import Path
import io
from PIL import Image
from saly_creative_cognition_v44 import *
from saly_creative_contract_v4 import canonical

def rejects(fn, code):
    try: fn()
    except ValueError as exc: assert code in str(exc), str(exc)
    else: raise AssertionError(code)

def ref_bytes():
    out=io.BytesIO()
    Image.new("RGB",(1206,2622),"white").save(out,format="PNG")
    return out.getvalue()

def pre_fixture(spec,refs,d,attempt=1,previous=None):
    ctx=context(spec,refs)
    alt=deepcopy(d)
    # Distinct material decision, not a renamed duplicate.
    if spec["mode"]=="PRODUCTION": alt["layout_gaps_px"][0]+=1
    else: alt["nodes"][0][2]+=1
    return {"schema":VERSION,"context_sha256":digest(ctx),"decision_sha256":digest(d),
            "attempt":attempt,"selected":"A",
            "alternatives":[{"id":"A","approach":"Maintain balanced readable composition","benefit":"Preserve priority of task","risk":"Check visual density at device scale","eligible":True,"decision_sha256":digest(d),"decision":deepcopy(d)},
                {"id":"B","approach":"Explore alternative spatial allocation","benefit":"Consider less dense grouping","risk":"May weaken visual continuity","eligible":True,"decision_sha256":digest(alt),"decision":alt}],
            "dimensions":{k:"Protocol fixture only; no aesthetic inference claimed." for k in QUESTIONS},
            "thinking":{k:"Protocol fixture only; no aesthetic inference claimed." for k in THINKING},
            "previous_review_sha256":None if previous is None else previous["sha256"]}

def review_fixture(pre,candidate,passed,prior=None):
    c=unseal(candidate); p=unseal(pre)
    reference=p["context"]["references"][0]["sha256"]
    criteria={k:{"status":"PASS","observation":"Synthetic judge fixture, not aesthetic evidence.",
                 "region":"Full screen, protocol fixture","cause":None,"confidence":None,"correction":None,
                 "evidence_refs":[c["candidate_sha256"]]+([reference] if k=="REFERENCE_FIDELITY" else [])}
              for k in QUESTIONS}
    if not passed:
        criteria["PROPORTIONALITY"].update(status="DEFECT",cause="DESIGN",confidence="HYPOTHESIS",
            correction="Compare relative visual priority and revise the allocation.")
    comparison=None
    if prior is not None:
        comparison={"previous_review_sha256":prior["sha256"],"previous_candidate_sha256":unseal(prior)["candidate_sha256"],
                    "results":{k:{"change":"IMPROVED" if k=="PROPORTIONALITY" else "UNCHANGED",
                                  "observation":"Synthetic comparison of candidate versions."} for k in QUESTIONS}}
    return {"schema":VERSION,"candidate_sha256":c["candidate_sha256"],"candidate_envelope_sha256":candidate["sha256"],
            "criteria":criteria,"comparison":comparison}

def exercise_real_production(spec,d,c,png,receipt,d2,c2,png2,receipt2):
    refs={"synthetic reference image":ref_bytes()}
    a=pre_fixture(spec,refs,d)
    bad=deepcopy(a); bad["dimensions"].pop("QUALITY")
    rejects(lambda:prepare(spec,refs,d,bad),"COGNITION_QUESTION_COVERAGE")
    bad=deepcopy(a); bad["alternatives"][1]["decision_sha256"]=bad["decision_sha256"]; bad["alternatives"][1]["decision"]=deepcopy(d)
    rejects(lambda:prepare(spec,refs,d,bad),"COGNITION_ALTERNATIVE_DUPLICATE")
    pre=prepare(spec,refs,d,a)
    bound=bind_render(pre,png,receipt)
    bad=deepcopy(receipt); bad["engine"]="GPT_COMPOSITION"
    rejects(lambda:bind_render(pre,png,bad),"COGNITION_RENDER_ROUTE_OR_BYTES")
    judge=review_fixture(pre,bound,False)
    r=assess(pre,bound,png,receipt,judge)
    assert unseal(r)["state"]=="REVISE"
    exercise_learning_contract(spec["order_id"],spec["item_id"],r)
    events=extract(r)
    assert len(events)==12 and events==extract(r) and len({e["event_id"] for e in events})==12
    assert all(e["state"]=="CANDIDATE_ANALYSIS_REQUIRED" for e in events)
    bad=deepcopy(judge); bad["criteria"]["PROPORTIONALITY"]["cause"]="UNKNOWN"; bad["criteria"]["PROPORTIONALITY"]["confidence"]="CONFIRMED"
    rejects(lambda:assess(pre,bound,png,receipt,bad),"COGNITION_FALSE_CAUSAL_CERTAINTY")
    a2=pre_fixture(spec,refs,d2,2,r)
    pre2=prepare(spec,refs,d2,a2,r); bound2=bind_render(pre2,png2,receipt2)
    rejects(lambda:assess(pre2,bound2,png2,receipt2,judge,r),"COGNITION_REVIEW_BINDING")
    judge2=review_fixture(pre2,bound2,True,r)
    bad=deepcopy(judge2); bad["criteria"]["REFERENCE_FIDELITY"]["evidence_refs"]=[unseal(bound2)["candidate_sha256"]]
    rejects(lambda:assess(pre2,bound2,png2,receipt2,bad,r),"COGNITION_REFERENCE_UNVERIFIED")
    bad=deepcopy(judge2); bad["comparison"]["results"]["PROPORTIONALITY"]["change"]="UNCHANGED"
    assert unseal(assess(pre2,bound2,png2,receipt2,bad,r))["state"]=="REVISE"
    r2=assess(pre2,bound2,png2,receipt2,judge2,r)
    assert unseal(r2)["state"]=="REVIEW_ACCEPTED_CANDIDATE"
    assert all(e["state"]=="CANDIDATE_ANALYSIS_REQUIRED" for e in extract(r2))
    print("COGNITIVE_V44_REAL_PRODUCTION_BYTES_PROTOCOL_PASS",spec["layout"],unseal(r)["candidate_sha256"],unseal(r2)["candidate_sha256"])

def exercise_explore_contract(spec):
    import json
    import tempfile
    from unittest.mock import patch
    exp=deepcopy(spec);exp.update(mode="EXPLORE",experiment="26-B")
    # Coordinates used successfully by order 29, issue #4886 comment 7338214238.
    # Use fixture IDs; this is a fresh offline render, not replay of the production order.
    d={"order_id":exp["order_id"],"source_spec_sha256":exp["spec_sha256"],"nodes":[
        ["Titulo",22,66,358,42,25,"title"],["Disponible",22,127,358,40,16,"soft"],
        ["Monto",22,167,358,83,45,"soft"],["Pregunta",22,288,358,48,21,"title"],
        ["Opcion2",22,365,358,74,20,"card"],["Opcion1",22,466,174,75,15,"card"],
        ["Opcion3",205,466,175,75,15,"card"],["Otro",22,637,358,71,18,"card"],
        ["CTA",22,803,358,54,18,"action"]]}
    refs={"synthetic reference image":ref_bytes()}
    a=pre_fixture(exp,refs,d); pre=prepare(exp,refs,d,a)
    assert unseal(pre)["context"]["engine"]=="GPT_COMPOSITION"
    with tempfile.TemporaryDirectory() as tmp:
        root=Path(tmp); png_path=root/"screen.png"; receipt_path=root/"receipt.json"
        bad=deepcopy(pre); bad["payload"]["assessment"]["selected"]="B"
        with patch("saly_creative_dispatch_v4.run",side_effect=AssertionError("RENDER_BEFORE_GATE")):
            rejects(lambda:render_candidate(exp,refs,bad,png_path,receipt_path),"COGNITION_ENVELOPE_CHANGED")
        assert not png_path.exists()
        with patch("saly_creative_dispatch_v4.recommend",side_effect=AssertionError("MODE_CROSSOVER")):
            bound=render_candidate(exp,refs,pre,png_path,receipt_path)
        png=png_path.read_bytes(); receipt=json.loads(receipt_path.read_text())
        assert receipt["literals_checked"]==len(exp["copy"])
        assert receipt["final_ocr"]=="PASS"
        bad=deepcopy(receipt);bad["composition_sha256"]="f"*64
        rejects(lambda:bind_render(pre,png,bad),"COGNITION_ACTUAL_DECISION")
        judge=review_fixture(pre,bound,False)
        result=assess(pre,bound,png,receipt,judge)
        assert unseal(result)["state"]=="REVISE"
        assert len(extract(result))==12
        print("COGNITIVE_V44_REAL_EXPLORE_BYTES_PROTOCOL_PASS",unseal(bound)["candidate_sha256"])
        from test_saly_creative_v44_pipeline import exercise_pipeline
        exercise_pipeline(exp,d,root)

def exercise_learning_contract(order_id,item_id,review):
    from saly_creative_learning_v44 import evidence_pack,analysis_context,admit_semantic_analysis,ANALYSIS
    owner={"order_id":order_id,"item_id":item_id,"decision":"REVISE","comment":"Synthetic feedback only","decided_at":"2026-12-02T00:00:00Z"}
    pack=evidence_pack(order_id,item_id,[review],[],[owner],[])
    assert pack==evidence_pack(order_id,item_id,[review,review],[],[owner,owner],[])
    p=unseal(pack); events=p["events"]
    assert len(events)==14
    assert next(e for e in events if e["kind"]=="OWNER_DECISION")["payload"]["artifact_binding"]=="ITEM_ONLY_UNLESS_SEPARATELY_VERIFIED"
    selected=next(e for e in events if e["kind"]=="JUDGE_OBSERVATION" and e["payload"]["dimension"]=="PROPORTIONALITY")
    ctx=analysis_context(pack,[])
    proposal={"schema":ANALYSIS,"context_sha256":ctx["sha256"],"findings":[{
        "dimension":"PROPORTIONALITY","scope":"TRANSVERSAL","phase":"DESIGN","kind":"ERROR_PREVENTION",
        "evidence_ids":[selected["event_id"]],"observation":"Synthetic defect observation, not a confirmed design result.",
        "root_cause":"Relative visual weight may be inconsistent with functional priority.",
        "certainty":"HYPOTHESIS","principle":"Compare perceived visual weight against functional priority.",
        "validation_plan":"Compare the next candidate with the previous image under the same contract.",
        "duplicate_keys":[]}],"unclassified_events":[{"event_id":e["event_id"],"reason":"Not used by this synthetic learning fixture."}
            for e in events if e["event_id"]!=selected["event_id"]]}
    out=admit_semantic_analysis(ctx,proposal)
    assert out==admit_semantic_analysis(ctx,proposal)
    candidate=unseal(out)["candidates"][0]
    assert candidate["state"]=="HOMOLOGATION_REQUIRED" and candidate["domain"]=="VISUAL_DESIGN"
    bad=deepcopy(proposal);bad["findings"][0]["evidence_ids"]=["f"*64]
    rejects(lambda:admit_semantic_analysis(ctx,bad),"LEARNING_FINDING_EVIDENCE")
    bad=deepcopy(proposal);bad["unclassified_events"].pop()
    rejects(lambda:admit_semantic_analysis(ctx,bad),"LEARNING_EVENT_COVERAGE")
    bad=deepcopy(proposal);bad["findings"][0]["duplicate_keys"]=["INVENTED"]
    rejects(lambda:admit_semantic_analysis(ctx,bad),"LEARNING_DUPLICATE_UNKNOWN")
    print("VISUAL_LEARNING_DETERMINISTIC_EXTRACTION_AND_SEMANTIC_CANDIDATE_PROTOCOL_PASS")
