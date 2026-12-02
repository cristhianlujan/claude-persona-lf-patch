"""V4.3 opt-in art direction and post-production for the canonical V4.2 renderer.

GPT in the authorized chat supplies the direction and the subsequent visual verdict.
No local function pretends to be a language model or independently verifies aesthetics.
Only a hash-bound PASS can release the exact candidate PNG to the existing gateway.
"""
from copy import deepcopy
import base64
import hashlib
import json
import re
import sys
import os
import subprocess
from pathlib import Path
from saly_creative_contract_v4 import canonical, require, seal
from saly_creative_dispatch_v4 import compile_contract
from saly_creative_production_v42 import (recommend, operational_plan, resolve_guided_pilot,
    run_production, CATALOG_PATH, sha)

VERSION="SALY_ART_DIRECTION_V1"
JUDGE="SALY_VISUAL_JUDGE_V1"
# Technical transport and rendering envelope, NOT prescribed aesthetic dimensions.
BOUNDS={"radius_px":(0,40),"radius_top_px":(0,40),"padding_x_px":(4,40),
        "padding_y_px":(4,40),"font_size_px":(12,56),"font_weight":(400,900),
        "gap_px":(0,40),"min_height_px":(28,160),"height_px":(44,120),
        "margin_top_px":(0,40),"margin_bottom_px":(-4,20)}
CRITERIA=("hierarchy","composition","density","harmony","reference_fidelity")
LAYOUTS={"SOLICITAR_ADELANTO_V1":6,"HOME_SALY_V2":5}
MAX_ATTEMPTS=int(os.environ.get("SALY_ART_MAX_ATTEMPTS","3"))
require(1<=MAX_ATTEMPTS<=5,"ART_MAX_ATTEMPTS_CONFIG")
AUTHORIZED_ORDERS={28,30}
def digest(x): return sha(canonical(x))
def is_hash(x): return isinstance(x,str) and re.fullmatch("[0-9a-f]{64}",x) is not None
def note(x): return isinstance(x,str) and 8<=len(x.strip())<=1500
def exact(x,keys,code): require(isinstance(x,dict) and set(x)==set(keys),code)

def brief(spec):
    contract=compile_contract(spec)
    require(contract["mode"]=="PRODUCTION" and spec["layout"] in LAYOUTS,"ART_UNSUPPORTED_LAYOUT")
    base=recommend(spec,contract)
    plan=operational_plan(spec,contract,base)
    slots={}
    for record in plan["component_catalog"]["slots"]:
        p=record["pattern"]
        fields={}
        for i,rule in enumerate(p["visual"].get("styles",[])):
            for key,value in rule["properties"].items():
                if key in BOUNDS and type(value) in (int,float):
                    # Keep button/nav touch target, logo and icon dimensions intact.
                    if key in ("height_px","min_height_px") and (p["family"] in ("cta","navigation","field","access") or "logo" in rule["selector"] or "svg" in rule["selector"]):
                        continue
                    fields[f"style{i}.{key}"]={"value":value,"bounds":list(BOUNDS[key]),"selector":rule["selector"]}
        slots[record["slot"]]={"pattern_id":p["pattern_id"],"pattern_sha256":record["pattern_sha256"],"fields":fields,"signals":next(x["design_signals"] for x in plan["components"] if x["pattern_id"]==p["pattern_id"])}
    selection=json.loads(CATALOG_PATH.read_text())["design_guidance_pilot"] if "selection_pattern" in plan else None
    if selection: slots["request.selection"]["fields"]={k:{"bounds":v} for k,v in selection["technical_bounds"].items()}
    return {"schema":VERSION,"order_id":spec["order_id"],"spec_sha256":spec["spec_sha256"],
            "baseline_plan_sha256":contract["component_plan_sha256"],"objective":contract["objective"],
            "copy":deepcopy(spec["copy"]),"device":contract["device"],"state":contract["functional_state"],
            "variants":plan["variants"],"slots":slots,"gap_count":LAYOUTS[spec["layout"]],
            "gap_bounds":[0,80],"max_attempts":MAX_ATTEMPTS}

def validate_verdict(candidate,verdict):
    exact(verdict,("schema","candidate_sha256","order_id","spec_sha256","attempt","verdict","criteria","summary"),"JUDGE_SCHEMA")
    require(verdict["schema"]==JUDGE and verdict["candidate_sha256"]==candidate["sha256"]
            and verdict["order_id"]==candidate["order_id"] and verdict["spec_sha256"]==candidate["spec_sha256"]
            and verdict["attempt"]==candidate["attempt"],"JUDGE_STALE_CANDIDATE")
    require(verdict["verdict"] in ("PASS","REVISE") and note(verdict["summary"]),"JUDGE_VERDICT")
    exact(verdict["criteria"],CRITERIA,"JUDGE_CRITERIA")
    for v in verdict["criteria"].values():
        exact(v,("assessment","observation"),"JUDGE_CRITERION")
        require(v["assessment"] in ("PASS","OBSERVED") and note(v["observation"]),"JUDGE_OBSERVATION_REQUIRED")
    require((verdict["verdict"]=="PASS")==all(v["assessment"]=="PASS" for v in verdict["criteria"].values()),"JUDGE_INCONSISTENT")
    return deepcopy(verdict)

def directed(spec,direction,previous=None):
    context=brief(spec)
    exact(direction,("schema","order_id","spec_sha256","baseline_plan_sha256","attempt","intent","variant","styles","selection","layout_gaps_px","previous"),"ART_DIRECTION_SCHEMA")
    require(direction["schema"]==VERSION and direction["order_id"]==spec["order_id"]
            and direction["spec_sha256"]==spec["spec_sha256"] and direction["baseline_plan_sha256"]==context["baseline_plan_sha256"],"ART_STALE_BRIEF")
    n=direction["attempt"]
    require(type(n) is int and 1<=n<=MAX_ATTEMPTS and note(direction["intent"]),"ART_ATTEMPT_OR_INTENT")
    if n==1: require(direction["previous"] is None and previous is None,"ART_UNEXPECTED_PREVIOUS")
    else:
        require(isinstance(previous,dict),"ART_PREVIOUS_REQUIRED")
        old=previous["candidate"]
        require(old["order_id"]==spec["order_id"] and old["spec_sha256"]==spec["spec_sha256"] and old["attempt"]==n-1 and old["max_attempts"]==MAX_ATTEMPTS,"ART_SEQUENCE")
        exact(direction["previous"],("run_id","job_id","verdict"),"ART_PREVIOUS_SCHEMA")
        j=validate_verdict(old,direction["previous"]["verdict"])
        require(j["verdict"]=="REVISE","ART_PREVIOUS_NOT_REJECTED")
        prior=previous["receipt"]["art_direction"]
        require(any(direction[k]!=prior[k] for k in ("variant","styles","selection","layout_gaps_px")),"ART_CORRECTION_UNCHANGED")
    gaps=direction["layout_gaps_px"]
    require(isinstance(gaps,list) and len(gaps)==context["gap_count"] and all(type(x) in (int,float) and 0<=x<=80 for x in gaps),"ART_GAP_ENVELOPE")
    c=compile_contract(spec)
    baseline=recommend(spec,c)
    plan=operational_plan(spec,c,baseline)
    require(direction["variant"] in plan["variants"],"ART_VARIANT")
    plan["variants"]=[direction["variant"]]
    styles=direction["styles"]
    require(isinstance(styles,dict) and set(styles)<=set(context["slots"])-{"request.selection"},"ART_STYLE_SLOT")
    changes=[]
    for rec,component in zip(plan["component_catalog"]["slots"],plan["components"]):
        slot=rec["slot"]
        p=rec["pattern"]
        fields=context["slots"][slot]["fields"]
        values=styles.get(slot,{})
        require(isinstance(values,dict) and set(values)<=set(fields),"ART_PROTECTED_STYLE")
        for k,v in values.items():
            exact(v,("value","reason"),"ART_STYLE_DECISION")
            lo,hi=fields[k]["bounds"]
            require(type(v["value"]) in (int,float) and lo<=v["value"]<=hi and note(v["reason"]),"ART_STYLE_ENVELOPE")
            idx,key=k.split(".",1)
            prop=p["visual"]["styles"][int(idx[5:])]["properties"]
            changes.append({"slot":slot,"field":k,"before":prop[key],**v})
            prop[key]=v["value"]
        rec["pattern_sha256"]=component["pattern_sha256"]=digest(p)
    selection=direction["selection"]
    require(isinstance(selection,dict),"ART_SELECTION_SCHEMA")
    if selection:
        require("selection_pattern" in baseline,"ART_SELECTION_UNAVAILABLE")
        guide=json.loads(CATALOG_PATH.read_text())["design_guidance_pilot"]
        for v in selection.values():
            exact(v,("value","reason"),"ART_SELECTION_DECISION")
            require(note(v["reason"]),"ART_SELECTION_REASON")
        # Preserve unmodified contextual treatment; resolve against canonical baseline.
        current=plan["selection_pattern"]["pattern"]["visual"]
        defaults={}
        for k in guide["technical_bounds"]:
            obj=current
            for part in k.split("."): obj=obj[part]
            defaults[k]=obj
        reasons={k:"Conservar tratamiento contextual ya probado" for k in defaults}
        for k,v in selection.items():
            require(k in defaults,"ART_PROTECTED_SELECTION")
            defaults[k]=v["value"]; reasons[k]=v["reason"]
        temp=deepcopy(baseline)
        temp=resolve_guided_pilot(temp,guide,defaults,reasons)
        plan["selection_pattern"]=temp["selection_pattern"]
        for rec,component in zip(plan["component_catalog"]["slots"],plan["components"]):
            if rec["slot"]=="request.selection":
                rec["pattern"]=deepcopy(temp["selection_pattern"]["pattern"])
                rec["pattern_sha256"]=component["pattern_sha256"]=temp["selection_pattern"]["pattern_sha256"]
        changes.extend(temp["design_guidance_evidence"]["decisions"])
    # Keep the contextual baseline evidence separate from the actual final pattern hashes.
    for ev in plan["transversal_guidance_evidence"]["slots"]:
        record=next(x for x in plan["component_catalog"]["slots"] if x["slot"]==ev["slot"])
        ev["contextual_resolved_sha256"]=ev["resolved_sha256"]
        ev["resolved_sha256"]=record["pattern_sha256"]
    if "design_guidance_evidence" in plan:
        ev=plan["design_guidance_evidence"]
        ev["contextual_resolved_sha256"]=ev["resolved_pattern_sha256"]
        ev["resolved_pattern_sha256"]=plan["selection_pattern"]["pattern_sha256"]
    plan["art_direction"]={**deepcopy(direction),"changes":changes}
    raw={k:v for k,v in c.items() if k!="spec_sha256"}
    raw["art_direction"]=digest(plan["art_direction"])
    raw["component_plan_sha256"]=digest(plan)
    return seal(raw),plan

def make_candidate(spec,direction,out_png,out_receipt,previous=None):
    c,plan=directed(spec,direction,previous)
    run_production(spec,c,out_png,out_receipt,directed_plan=plan)
    receipt=json.loads(Path(out_receipt).read_text())
    png=Path(out_png).read_bytes()
    require(receipt["sha256"]==sha(png),"ART_CANDIDATE_HASH")
    return {"schema":VERSION,"order_id":spec["order_id"],"spec_sha256":spec["spec_sha256"],
            "attempt":direction["attempt"],"max_attempts":MAX_ATTEMPTS,"direction_sha256":digest(direction),"sha256":sha(png),
            "receipt_sha256":digest(receipt),"contract_sha256":c["spec_sha256"]}

def release(spec,candidate,png,receipt,verdict):
    require(candidate["order_id"]==spec["order_id"] and candidate["spec_sha256"]==spec["spec_sha256"],"POST_SPEC_CHANGED")
    require(candidate["sha256"]==sha(png)==receipt["sha256"] and candidate["receipt_sha256"]==digest(receipt),"POST_BYTES_CHANGED")
    require(receipt["final_ocr"]=="PASS" and receipt["literals_missing"]==0
            and receipt["engine"]=="DETERMINISTIC_RECIPE" and receipt["mode"]=="PRODUCTION"
            and receipt["contract_sha256"]==candidate["contract_sha256"],"POST_TECHNICAL_QA")
    require(receipt["art_direction_sha256"]==digest(receipt["art_direction"]) and
            receipt["art_direction"]["attempt"]==candidate["attempt"] and
            receipt["art_direction"]["spec_sha256"]==candidate["spec_sha256"],"POST_DIRECTION_BINDING")
    require(candidate["direction_sha256"]==digest({k:v for k,v in receipt["art_direction"].items() if k!="changes"}),"POST_DIRECTION_BINDING")
    judge=validate_verdict(candidate,verdict)
    if judge["verdict"]!="PASS":
        return {"state":"EXHAUSTED" if candidate["attempt"]==candidate["max_attempts"] else "REVISE","judge":judge}
    require(receipt["design_qa"]["score"]>=5,"POST_DESIGN_QA_MINIMUM")
    return {"state":"READY_TO_RECORD","receipt":{**deepcopy(receipt),"visual_judge":judge,
            "visual_judge_sha256":digest(judge),"candidate_evidence":deepcopy(candidate)}}

def emit_candidate(candidate,png,receipt):
    print("ART_CANDIDATE "+json.dumps(candidate,separators=(",",":")))
    for label,data in (("PNG",png),("RECEIPT",canonical(receipt))):
        enc=base64.b64encode(data).decode()
        for i in range(0,len(enc),8000):
            print(f"ART_{label}_CHUNK {i} {enc[i:i+8000]}")

def read_candidate_log(log):
    manifests=re.findall(r"ART_CANDIDATE (\{[^\n]+\})",log)
    require(len(manifests)==1,"POST_CANDIDATE_MANIFEST")
    result=json.loads(manifests[0])
    def data(label):
        chunks=re.findall(r"ART_"+label+r"_CHUNK (\d+) ([A-Za-z0-9+/=]+)",log)
        joined=""
        for offset,chunk in chunks:
            require(int(offset)==len(joined),"POST_CHUNK_GAP")
            joined+=chunk
        require(bool(joined),"POST_CHUNKS_MISSING")
        return base64.b64decode(joined,validate=True)
    png=data("PNG"); receipt=json.loads(data("RECEIPT"))
    require(result["sha256"]==sha(png) and result["receipt_sha256"]==digest(receipt),"POST_BYTES_CHANGED")
    return result,png,receipt


def gh(endpoint,*args):
    result=subprocess.run(["gh","api",endpoint,*args],capture_output=True,check=True,timeout=30)
    return result.stdout.decode("utf-8")

def candidate_log(repo,run_id,job_id):
    """Try the authenticated job log, then CLI run-log archive fallback.

    Both transports remain scoped to the previously verified job and run.
    No user-supplied receipt or regenerated PNG is accepted.
    """
    endpoint=f"repos/{repo}/actions/jobs/{job_id}/logs"
    try:
        return gh(endpoint)
    except (subprocess.CalledProcessError,subprocess.TimeoutExpired):
        pass
    # gh run view can retrieve a job from the run log archive when the
    # individual log download fails. Never expose auth headers or signed URLs.
    try:
        result=subprocess.run(["gh","run","view",str(run_id),"--repo",repo,
            "--job",str(job_id),"--log"],capture_output=True,check=True,timeout=45)
        return result.stdout.decode("utf-8")
    except (subprocess.CalledProcessError,subprocess.TimeoutExpired):
        pass
    # REST logs uses an expiring redirect. curl --location does not forward
    # Authorization to a different origin (never use --location-trusted).
    token=os.environ.get("GH_TOKEN","")
    require(bool(token) and re.fullmatch(r"[A-Za-z0-9_]+",token),"POST_LOG_TOKEN_MISSING")
    cfg=f'header = "Authorization: Bearer {token}"' + chr(10)
    result=subprocess.run(["curl","--config","-","--fail","--silent","--show-error",
        "--location","--max-time","40","--proto","=https","--proto-redir","=https",
        f"https://api.github.com/{endpoint}"],input=cfg.encode(),capture_output=True,timeout=45)
    require(result.returncode==0,"POST_LOG_TRANSPORT_FAILED")
    return result.stdout.decode("utf-8")

def prior_candidate(ref):
    """Read only a successful trusted main issue-comment run, never arbitrary URLs."""
    require(type(ref.get("run_id")) is int and ref["run_id"]>0 and
            type(ref.get("job_id")) is int and ref["job_id"]>0,"POST_RUN_REFERENCE")
    repo=os.environ["GITHUB_REPOSITORY"]
    run=json.loads(gh(f"repos/{repo}/actions/runs/{ref['run_id']}"))
    job=json.loads(gh(f"repos/{repo}/actions/jobs/{ref['job_id']}"))
    require(run["event"]=="issue_comment" and run["path"].split("@")[0]==".github/workflows/saly-creative-render.yml"
            and run["head_branch"]=="main" and run["conclusion"]=="success"
            and run["actor"]["login"]=="cristhianlujan","POST_UNTRUSTED_RUN")
    require(job["run_id"]==run["id"] and job["conclusion"]=="success"
            and job["name"]=="Render one authorized order","POST_UNTRUSTED_JOB")
    return read_candidate_log(candidate_log(repo,ref["run_id"],ref["job_id"]))

def latest_state(order_id,comments):
    """Serial owner command lane, latest trusted bot readback; not a DB transaction."""
    states=[]
    for comment in comments:
        if comment.get("user",{}).get("login")!="github-actions[bot]":
            continue
        prefix=f"V4.3_STATE {order_id} "
        body=comment.get("body","")
        if not body.startswith(prefix):
            continue
        try:
            state=json.loads(body[len(prefix):].splitlines()[0])
        except (ValueError,IndexError):
            raise ValueError("ART_STATE_CORRUPT")
        require(state.get("state") in ("AWAITING_VISUAL_JUDGE","REVISE","EXHAUSTED","RECORDED"),"ART_STATE_CORRUPT")
        require(state.get("candidate",{}).get("order_id")==order_id,"ART_STATE_CORRUPT")
        states.append((comment["id"],state))
    return max(states,key=lambda x:x[0])[1] if states else None

def enforce_sequence(state,stage,payload):
    if stage=="candidate" and payload.get("attempt")==1:
        require(state is None,"ART_CHAIN_ALREADY_STARTED")
        return
    require(isinstance(state,dict) and state["state"] in ("AWAITING_VISUAL_JUDGE","REVISE"),"ART_CHAIN_CLOSED_OR_MISSING")
    if stage=="judge":
        require(state["state"]=="AWAITING_VISUAL_JUDGE","ART_CANDIDATE_ALREADY_JUDGED")
        ref=payload
    else:
        ref=payload.get("previous")
        require(isinstance(ref,dict) and payload.get("attempt")==state["candidate"]["attempt"]+1,"ART_SEQUENCE")
    require(ref.get("run_id")==state["candidate_run_id"] and ref.get("job_id")==state["candidate_job_id"],"ART_STALE_RUN")
    validate_verdict(state["candidate"],ref["verdict"])
    if stage=="candidate" and state["state"]=="REVISE":
        require(digest(ref["verdict"])==state["judge_sha256"],"ART_JUDGE_CHANGED")

def current_state(order_id):
    repo=os.environ["GITHUB_REPOSITORY"]
    pages=json.loads(gh(f"repos/{repo}/issues/4886/comments?per_page=100","--paginate","--slurp"))
    return latest_state(order_id,[c for page in pages for c in page])

def main():
    spec=json.loads(Path(sys.argv[1]).read_text())
    stage=sys.argv[2]
    require(spec["order_id"] in AUTHORIZED_ORDERS and spec["mode"]=="PRODUCTION" and spec["dispatch_version"]==4,
            "ART_PILOT_ORDER_NOT_AUTHORIZED")
    if stage=="brief":
        out=brief(spec)
        Path("/tmp/art_status.json").write_text(json.dumps({"state":"BRIEF_READY","brief":out},ensure_ascii=False))
        return
    body=os.environ["COMMENT_BODY"].splitlines()[1:]
    payload=json.loads("\n".join(body))
    enforce_sequence(current_state(spec["order_id"]),stage,payload)
    if stage=="candidate":
        previous=None
        if payload.get("attempt",0)>1:
            ref=payload.get("previous")
            require(isinstance(ref,dict),"ART_PREVIOUS_REQUIRED")
            candidate,png,receipt=prior_candidate(ref)
            post=release(spec,candidate,png,receipt,ref["verdict"])
            require(post["state"]=="REVISE","ART_PREVIOUS_NOT_REJECTED")
            previous={"candidate":candidate,"receipt":receipt}
        candidate=make_candidate(spec,payload,"/tmp/candidate.png","/tmp/candidate_receipt.json",previous)
        emit_candidate(candidate,Path("/tmp/candidate.png").read_bytes(),json.loads(Path("/tmp/candidate_receipt.json").read_text()))
        Path("/tmp/art_status.json").write_text(json.dumps({"state":"AWAITING_VISUAL_JUDGE","candidate":candidate,"candidate_run_id":int(os.environ["GITHUB_RUN_ID"])}))
    elif stage=="judge":
        exact(payload,("run_id","job_id","verdict"),"POST_REVIEW_SCHEMA")
        candidate,png,receipt=prior_candidate(payload)
        result=release(spec,candidate,png,receipt,payload["verdict"])
        if result["state"]=="READY_TO_RECORD":
            Path("/tmp/render.png").write_bytes(png)
            result["receipt"]["candidate_workflow"]={"run_id":payload["run_id"],"job_id":payload["job_id"]}
            Path("/tmp/receipt.json").write_text(json.dumps(result["receipt"],ensure_ascii=False))
        Path("/tmp/art_status.json").write_text(json.dumps({"state":result["state"],"candidate":candidate,"candidate_run_id":payload["run_id"],"candidate_job_id":payload["job_id"],"judge_sha256":digest(payload["verdict"])}))
    else:
        raise ValueError("ART_STAGE_UNKNOWN")

if __name__=="__main__":
    main()
