"""Execute GPT-authored decisions with the actual canonical engines, no synthetic judge.
Run only in disposable CI. Failures are reported, not hidden or automatically called PASS.
"""
import base64
from copy import deepcopy
import hashlib
import json
from pathlib import Path
import tempfile
from saly_creative_dispatch_v4 import run
from saly_creative_art_direction_v43 import brief,make_candidate,VERSION
from saly_visual_director_v44 import director_packet,judge_packet
from saly_creative_cognition_v44 import unseal,digest
ROOT=Path(__file__).resolve().parents[1]
def emit(name,raw):
    sha=hashlib.sha256(raw).hexdigest()
    b64=base64.b64encode(raw).decode()
    print("NATIVE_TRIAL_PNG",name,sha,len(raw))
    for i in range(0,len(b64),8000):
        print("NATIVE_TRIAL_CHUNK",name,i,b64[i:i+8000])
def main():
    spec=json.loads((ROOT/"sandbox/creative_factory/v4/screens.json").read_text())[0]
    trial=json.loads((ROOT/"sandbox/creative_factory/v4/native_trial_20261202.json").read_text())
    spec["logo_dir"]=str(ROOT/"assets")
    outcomes={}
    with tempfile.TemporaryDirectory() as tmp:
        root=Path(tmp)
        for alt in trial["alternatives"]:
            case=deepcopy(spec)
            if alt["mode"]=="EXPLORE":
                case.update(mode="EXPLORE",experiment="26-B")
            packet=director_packet(case,trial["principles"],[])
            assert unseal(packet)["mode"]==alt["mode"]
            if alt["mode"]=="EXPLORE":
                assert "slots" not in unseal(packet)["constraints"]
            p=root/(alt["id"]+".png"); rec=root/(alt["id"]+".json")
            try:
                if alt["mode"]=="EXPLORE":
                    run(case,p,rec,{"order_id":case["order_id"],"source_spec_sha256":case["spec_sha256"],"nodes":alt["nodes"]})
                elif alt["id"]=="PRODUCTION_A":
                    run(case,p,rec,None)
                else:
                    b=brief(case)
                    direction={"schema":VERSION,"order_id":case["order_id"],"spec_sha256":case["spec_sha256"],
                      "baseline_plan_sha256":b["baseline_plan_sha256"],"attempt":1,"intent":alt["approach"],
                      "variant":b["variants"][0],"styles":{"request.hero":{"style0.padding_y_px":{"value":alt["hero_padding"],
                      "reason":"Reduce noninteractive context height; retain all copy."}}},"selection":{},
                      "layout_gaps_px":alt["gaps"],"previous":None}
                    make_candidate(case,direction,p,rec)
                receipt=json.loads(rec.read_text())
                raw=p.read_bytes()
                judge=judge_packet(case,raw,receipt,[q["source_sha256"] for q in trial["principles"]])
                assert "alternatives" not in unseal(judge) and "intent" not in unseal(judge)
                outcomes[alt["id"]]={"state":"RENDERED_NOT_JUDGED","sha256":receipt["sha256"],
                    "engine":receipt["engine"],"qa":receipt["design_qa"],"ocr":receipt["final_ocr"],"judge_packet_sha256":judge["sha256"]}
                emit(alt["id"],raw)
            except Exception as exc:
                outcomes[alt["id"]]={"state":"RENDER_FAILED","error":str(exc)[:1400]}
    print("NATIVE_TRIAL_RESULT",json.dumps(outcomes,ensure_ascii=False,sort_keys=True))
    # Not a CI semantic approval; require the trial actually generated the two competing alternatives.
    assert all(v["state"]=="RENDERED_NOT_JUDGED" for v in outcomes.values()),outcomes
    assert outcomes["EXPLORE_A"]["sha256"]!=outcomes["EXPLORE_B"]["sha256"]
if __name__=="__main__":
    main()
