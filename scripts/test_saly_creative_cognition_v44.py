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
            "alternatives":[{"id":"A","approach":"Maintain balanced readable composition","benefit":"Preserve priority of task","risk":"Check visual density at device scale","eligible":True,"decision_sha256":digest(d)},
                {"id":"B","approach":"Explore alternative spatial allocation","benefit":"Consider less dense grouping","risk":"May weaken visual continuity","eligible":True,"decision_sha256":digest(alt)}],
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
    bad=deepcopy(a); bad["alternatives"][1]["decision_sha256"]=bad["decision_sha256"]
    rejects(lambda:prepare(spec,refs,d,bad),"COGNITION_ALTERNATIVE_DUPLICATE")
    pre=prepare(spec,refs,d,a)
    bound=bind_render(pre,png,receipt)
    bad=deepcopy(receipt); bad["engine"]="GPT_COMPOSITION"
    rejects(lambda:bind_render(pre,png,bad),"COGNITION_RENDER_ROUTE_OR_BYTES")
    judge=review_fixture(pre,bound,False)
    r=assess(pre,bound,png,receipt,judge)
    assert unseal(r)["state"]=="REVISE"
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
    exp=deepcopy(spec);exp.update(mode="EXPLORE",experiment="26-B")
    d={"order_id":exp["order_id"],"source_spec_sha256":exp["spec_sha256"],"nodes":[["Titulo",16,80,370,55,24,"title"]]}
    refs={"synthetic reference image":ref_bytes()}
    a=pre_fixture(exp,refs,d); pre=prepare(exp,refs,d,a)
    assert unseal(pre)["context"]["engine"]=="GPT_COMPOSITION"
    # Synthetic receipt tests contract isolation only; no real EXPLORE render is claimed.
    png=ref_bytes()
    ctx=unseal(pre)["context"]
    receipt={"sha256":byte_sha(png),"mode":"EXPLORE","engine":"GPT_COMPOSITION","engine_version":"4.1",
             "contract_sha256":ctx["contract_sha256"],"composition_sha256":digest(d),
             "final_ocr":"PASS","literals_missing":0,"design_qa":{"score":5}}
    bound=bind_render(pre,png,receipt)
    bad=deepcopy(receipt);bad["composition_sha256"]="f"*64
    rejects(lambda:bind_render(pre,png,bad),"COGNITION_ACTUAL_DECISION")
    assert unseal(bound)["candidate_sha256"]==byte_sha(png)
    print("COGNITIVE_V44_EXPLORE_CONTRACT_FIXTURE_PASS_NOT_RENDER")
