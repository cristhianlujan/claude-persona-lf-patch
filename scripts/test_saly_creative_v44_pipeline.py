"""Protocol fixture + actual canonical renderer. No native GPT semantic judgment claimed."""
from copy import deepcopy
from pathlib import Path
import hashlib
import io
from PIL import Image
from saly_creative_cognition_v44 import QUESTIONS, THINKING, prepare, assess, digest, unseal
from saly_visual_learning_quality_v1 import VERSION
from saly_creative_v44_pipeline import *
from test_saly_creative_cognition_v44 import pre_fixture, ref_bytes, review_fixture, rejects

def knowledge_fixture(spec,phase):
    rule={"rule_id":"test-rule-01","code":"TEST-PREVENTION","rule":"Synthetic fixture for full prevention coverage.",
          "disposition":"DETERMINISTIC_APPLICABILITY_REQUIRED"}
    return {"order_id":spec["order_id"],"item_id":spec["item_id"],"spec_sha256":spec["spec_sha256"],
            "knowledge":{"schema":"VISUAL_KNOWLEDGE_LOOKUP_V2","business":"SALY","phase":phase,
                         "prevention_candidates":[rule],"prevention_candidate_count":1}}

def knowledge_decision(source,material,phase):
    row=source["knowledge"]["prevention_candidates"][0]
    return {"schema":SCHEMA,"source_sha256":digest(source),"material_sha256":material,"phase":phase,
            "decisions":{row["rule_id"]:{"rule_sha256":digest(row),"status":"APPLIED",
              "condition":"Synthetic applicable condition", "application":"Synthetic proof of application",
              "evidence_refs":[material,digest(row)]}}}

def inputs(spec,decision):
    raw=ref_bytes(); refs={"synthetic reference image":raw}
    cat={"schema":"SALY_REFERENCE_CATALOG_V1","entries":[{"ref":"synthetic reference image",
        "layouts":[spec["layout"]],"sha256":byte_sha(raw),"dimensions":png_dimensions(raw),"bytes":len(raw),
        "approval_source":"Synthetic test source only"}]}
    assessment=pre_fixture(spec,refs,decision)
    assessment["dimensions"]={k:"Synthetic design consideration "+k for k in QUESTIONS}
    assessment["thinking"]={k:"Synthetic thinking consideration "+k for k in THINKING}
    prepared=prepare(spec,refs,decision,assessment)
    appraisal={"schema":VERSION,"prepared_sha256":prepared["sha256"],"dimensions":{
      k:{"observation":"Synthetic appraisal observation "+k,"functional_impact":"Synthetic impact "+k,
         "decision":"Synthetic decision "+k,"status":"PASS"} for k in QUESTIONS},
      "alternatives":{a["id"]:{"material_effect":"Synthetic material effect "+a["id"],
          "tradeoff":"Synthetic tradeoff "+a["id"],"status":"MATERIAL"} for a in assessment["alternatives"]},"verdict":"PASS"}
    k=knowledge_fixture(spec,"DESIGN")
    return refs,cat,k,assessment,appraisal,knowledge_decision(k,prepared["sha256"],"DESIGN")

def exercise_pipeline(spec,decision,root):
    refs,cat,k,assessment,appraisal,applicability=inputs(spec,decision)
    common=(spec,refs,cat,k,decision,assessment,appraisal,applicability)
    admission=prepare_admission(*common)
    bad=deepcopy(refs);bad[next(iter(bad))]+=b"x"
    rejects(lambda:prepare_admission(spec,bad,cat,k,decision,assessment,appraisal,applicability),"V44_REFERENCE_HASH_MISMATCH")
    bad=deepcopy(k);bad["order_id"]+=1
    rejects(lambda:prepare_admission(spec,refs,cat,bad,decision,assessment,appraisal,applicability),"V44_KNOWLEDGE_BINDING")
    bad=deepcopy(applicability);bad["decisions"]={}
    rejects(lambda:prepare_admission(spec,refs,cat,k,decision,assessment,appraisal,bad),"V44_KNOWLEDGE_COVERAGE")
    bad=deepcopy(applicability);next(iter(bad["decisions"].values()))["status"]="UNVERIFIED"
    rejects(lambda:prepare_admission(spec,refs,cat,k,decision,assessment,appraisal,bad),"V44_KNOWLEDGE_UNRESOLVED")
    png_path=root/"v44-integrated.png";receipt_path=root/"v44-integrated.json"
    rendered=execute_render(*common,admission,png_path,receipt_path,123)
    x=unseal(rendered); png=png_path.read_bytes(); pre=unseal(admission)["prepared"]
    assert x["record_request"]["png_bytes"]==len(png)
    assert json.loads(x["record_request"]["candidate_text"])==unseal(x["candidate"])
    review=review_fixture(pre,x["candidate"],False)
    for key,v in review["criteria"].items():
        v["observation"]="Synthetic native judge observation "+key
    reviewed=assess(pre,x["candidate"],png,x["receipt"],review)
    with Image.open(io.BytesIO(png)) as im:
        box=[0,0,80,80]
        pixel_sha=hashlib.sha256(im.convert("RGBA").crop(tuple(box)).tobytes()).hexdigest()
    audit={"schema":"VISUAL_REVIEW_AUDIT_V1","review_sha256":reviewed["sha256"],
           "candidate_sha256":unseal(reviewed)["candidate_sha256"],"criteria":{
           key:{"status":v["status"],"observation":"Synthetic audit observation "+key,"impact":"Synthetic audit impact "+key,
                "region":box,"pixel_sha256":pixel_sha,"decision":"AGREE"} for key,v in review["criteria"].items()}}
    q=knowledge_fixture(spec,"QA"); disposition=knowledge_decision(q,reviewed["sha256"],"QA")
    tech="Synthetic action on geometry defect" if unseal(reviewed)["technical_block"] else None
    output=unseal(execute_review(spec,rendered,png,review,audit,q,disposition,124,technical_action=tech))
    assert output["state"]=="REVIEW_READY_FOR_GOVERNED_STORAGE" and output["remediation"] is not None
    assert json.loads(output["record_request"]["review_text"])==unseal(reviewed)
    bad=deepcopy(audit);bad["criteria"]["QUALITY"]["decision"]="RETURN"
    assert unseal(execute_review(spec,rendered,png,review,bad,q,disposition,124,technical_action=tech))["record_request"] is None
    bad=deepcopy(disposition);next(iter(bad["decisions"].values()))["status"]="VIOLATED"
    assert unseal(execute_review(spec,rendered,png,review,audit,q,bad,124,technical_action=tech))["record_request"] is None
    print("V44_INTEGRATED_REFERENCE_KNOWLEDGE_RENDER_REVIEW_REQUEST_PROTOCOL_PASS",spec["mode"],spec["layout"],byte_sha(png))
