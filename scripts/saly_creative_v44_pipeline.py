"""Executable candidate-only V4.4 carrier; no delivery, no promotion, no DB credentials.
The trusted caller obtains the sealed spec, knowledge RPC results and original
Drive bytes. Native GPT supplies distinct director, judge and audit submissions.
No fixture or self-declared hash is a semantic approval.
"""
from copy import deepcopy
from pathlib import Path
import json
from saly_creative_contract_v4 import canonical, require
from saly_creative_cognition_v44 import (
    digest, byte_sha, png_dimensions, exact, note, seal_payload, unseal,
    prepare, render_candidate, bind_render, assess, context,
)
from saly_visual_learning_quality_v1 import (
    preflight_quality, review_quality, remediation_plan, verify_remediation,
)
from saly_visual_failure_evidence_v1 import extract_failure

ROOT=Path(__file__).resolve().parents[1]
CATALOG=ROOT/"skills/creative_factory/REFERENCE_CATALOG_V1.json"
SCHEMA="SALY_V44_INTEGRATED_CANDIDATE_V1"

def load_reference_catalog():
    return json.loads(CATALOG.read_text(encoding="utf-8"))

def resolve_references(spec, sources, catalog):
    """Readback must contain original PNG bytes, not thumbnails or filenames alone."""
    require(isinstance(catalog,dict) and catalog.get("schema")=="SALY_REFERENCE_CATALOG_V1"
            and isinstance(catalog.get("entries"),list),"V44_REFERENCE_CATALOG")
    selected={}
    for entry in catalog["entries"]:
        if spec["layout"] in entry["layouts"]:
            require(entry["ref"] not in selected,"V44_REFERENCE_CATALOG_DUPLICATE")
            selected[entry["ref"]]=entry
    require(bool(selected) and isinstance(sources,dict) and set(sources)==set(selected),
            "V44_REFERENCE_COVERAGE")
    ledger=[]
    for ref,e in sorted(selected.items()):
        raw=sources[ref]
        require(isinstance(raw,bytes) and len(raw)==e["bytes"] and byte_sha(raw)==e["sha256"],
                "V44_REFERENCE_HASH_MISMATCH")
        require(png_dimensions(raw)==e["dimensions"],"V44_REFERENCE_DIMENSIONS")
        require(note(e["approval_source"]),"V44_REFERENCE_AUTHORITY")
        ledger.append({"ref":ref,"sha256":e["sha256"],"approval_source":e["approval_source"]})
    return ledger

def knowledge_gate(spec, source, phase, material_sha, evaluation):
    """Account for every prevention in the governed V2 pool; never prune by theme.
    Applicability is a native-GPT judgment, not a deterministic claim of semantic truth.
    """
    require(phase in ("DESIGN","QA") and isinstance(source,dict)
            and source.get("order_id")==spec["order_id"] and source.get("item_id")==spec["item_id"]
            and source.get("spec_sha256")==spec["spec_sha256"],"V44_KNOWLEDGE_BINDING")
    k=source.get("knowledge")
    require(isinstance(k,dict) and k.get("schema")=="VISUAL_KNOWLEDGE_LOOKUP_V2"
            and k.get("phase")==phase and k.get("business")=="SALY"
            and isinstance(k.get("prevention_candidates"),list),"V44_KNOWLEDGE_SCHEMA")
    rows=k["prevention_candidates"]
    require(type(k.get("prevention_candidate_count")) is int and k["prevention_candidate_count"]==len(rows),
            "V44_KNOWLEDGE_COUNT")
    require(all(isinstance(x,dict) and note(x.get("rule")) and isinstance(x.get("code"),str)
                and isinstance(x.get("rule_id"),str) and x.get("disposition")=="DETERMINISTIC_APPLICABILITY_REQUIRED"
                for x in rows),"V44_KNOWLEDGE_RULE")
    by_id={x["rule_id"]:x for x in rows}
    require(len(by_id)==len(rows),"V44_KNOWLEDGE_DUPLICATE")
    exact(evaluation,("schema","source_sha256","material_sha256","phase","decisions"),"V44_KNOWLEDGE_EVALUATION")
    require(evaluation["schema"]==SCHEMA and evaluation["source_sha256"]==digest(source)
            and evaluation["material_sha256"]==material_sha and evaluation["phase"]==phase,
            "V44_KNOWLEDGE_STALE_EVALUATION")
    exact(evaluation["decisions"],by_id,"V44_KNOWLEDGE_COVERAGE")
    unresolved=[]
    for key,v in evaluation["decisions"].items():
        exact(v,("rule_sha256","status","condition","application","evidence_refs"),"V44_KNOWLEDGE_DECISION")
        require(v["rule_sha256"]==digest(by_id[key]) and v["status"] in
                ("APPLIED","NOT_APPLICABLE","UNVERIFIED","VIOLATED")
                and note(v["condition"]) and note(v["application"])
                and isinstance(v["evidence_refs"],list) and len(set(v["evidence_refs"]))==len(v["evidence_refs"])
                and set(v["evidence_refs"])<={material_sha,digest(by_id[key])}
                and material_sha in v["evidence_refs"],"V44_KNOWLEDGE_DECISION_BINDING")
        if v["status"] in ("UNVERIFIED","VIOLATED"):
            unresolved.append(key)
    return seal_payload({"schema":SCHEMA,"phase":phase,"knowledge_source_sha256":digest(source),
                         "material_sha256":material_sha,"evaluation":deepcopy(evaluation),
                         "unresolved":sorted(unresolved),"state":"RETURN" if unresolved else "ACCOUNTED"})

def prepare_admission(spec,references,catalog,knowledge,decision,assessment,appraisal,applicability,previous=None):
    ledger=resolve_references(spec,references,catalog)
    prepared=prepare(spec,references,decision,assessment,previous)
    quality=preflight_quality(prepared,ledger,appraisal)
    rules=knowledge_gate(spec,knowledge,"DESIGN",prepared["sha256"],applicability)
    require(unseal(quality)["state"]=="PREFLIGHT_ACCEPTED_CANDIDATE","V44_PREFLIGHT_RETURN")
    require(unseal(rules)["state"]=="ACCOUNTED","V44_KNOWLEDGE_UNRESOLVED")
    return seal_payload({"schema":SCHEMA,"prepared":prepared,"preflight":quality,
                         "knowledge":rules,"catalog_sha256":digest(catalog),
                         "state":"READY_TO_RENDER_CANDIDATE"})

def candidate_record_request(spec,admission,candidate,png,receipt,run_id):
    a=unseal(admission); prepared=a["prepared"]; p=unseal(prepared)
    require(a["state"]=="READY_TO_RENDER_CANDIDATE" and bind_render(prepared,png,receipt)==candidate,
            "V44_CANDIDATE_BINDING")
    c=unseal(candidate)
    require(type(run_id) is int and run_id>0,"V44_RUN_ID")
    def raw(x): return canonical(x).decode("utf-8")
    return {"order_id":spec["order_id"],"attempt":c["attempt"],"workflow_run_id":str(run_id),
            "prepared_text":raw(p),"candidate_text":raw(c),"context_text":raw(p["context"]),
            "receipt_text":raw(receipt),"png_bytes":len(png)}

def execute_render(spec,references,catalog,knowledge,decision,assessment,appraisal,applicability,
                   admission,out_png,out_receipt,run_id,previous=None,legacy_previous=None):
    require(prepare_admission(spec,references,catalog,knowledge,decision,assessment,appraisal,applicability,previous)==admission,
            "V44_ADMISSION_CHANGED")
    prepared=unseal(admission)["prepared"]
    candidate=render_candidate(spec,references,prepared,out_png,out_receipt,previous,legacy_previous)
    png=Path(out_png).read_bytes()
    receipt=json.loads(Path(out_receipt).read_text(encoding="utf-8"))
    request=candidate_record_request(spec,admission,candidate,png,receipt,run_id)
    return seal_payload({"schema":SCHEMA,"admission":admission,"candidate":candidate,"receipt":receipt,
                         "record_request":request,"state":"CANDIDATE_BYTES_READY_FOR_GOVERNED_STORAGE"})

def execute_review(spec,rendered,png,review,audit,knowledge,applicability,run_id,
                   previous=None,previous_plan=None,technical_action=None):
    x=unseal(rendered); a=unseal(x["admission"]); prepared=a["prepared"]; candidate=x["candidate"]
    require(x["state"]=="CANDIDATE_BYTES_READY_FOR_GOVERNED_STORAGE"
            and candidate_record_request(spec,x["admission"],candidate,png,x["receipt"],int(x["record_request"]["workflow_run_id"]))==x["record_request"],
            "V44_CANDIDATE_READBACK_CHANGED")
    reviewed=assess(prepared,candidate,png,x["receipt"],review,previous)
    audited=review_quality(prepared,candidate,png,x["receipt"],reviewed,audit,previous)
    rules=knowledge_gate(spec,knowledge,"QA",reviewed["sha256"],applicability)
    r=unseal(reviewed); au=unseal(audited)
    require(type(run_id) is int and run_id>0,"V44_RUN_ID")
    result={"schema":SCHEMA,"reviewed":reviewed,"audited":audited,"knowledge":rules,
            "record_request":None,"remediation":None,"comparison":None,"state":"RETURN"}
    if au["state"]!="AUDITED_CANDIDATE" or unseal(rules)["state"]!="ACCOUNTED":
        return seal_payload(result)
    if previous is not None:
        require(previous_plan is not None,"V44_PREVIOUS_PLAN_REQUIRED")
        comparison=verify_remediation(previous_plan,previous,reviewed,audited)
        result["comparison"]=comparison
        # An accepted candidate cannot bypass a failed previous correction comparison.
        if r["state"]=="REVIEW_ACCEPTED_CANDIDATE" and unseal(comparison)["state"]!="CORRECTION_VERIFIED_CANDIDATE":
            return seal_payload(result)
    else:
        require(previous_plan is None,"V44_UNEXPECTED_PREVIOUS_PLAN")
    if r["state"]=="REVISE":
        result["remediation"]=remediation_plan(reviewed,audited,technical_action)
    else:
        require(technical_action is None,"V44_UNEXPECTED_TECHNICAL_ACTION")
    result["record_request"]={"order_id":r["order_id"],"attempt":r["attempt"],"workflow_run_id":str(run_id),
                              "review_text":canonical(r).decode("utf-8")}
    result["state"]="REVIEW_READY_FOR_GOVERNED_STORAGE"
    return seal_payload(result)

def failure_record_request(order_id,report,run,jobs):
    failure=extract_failure(order_id,report,run,jobs)
    return {"order_id":order_id,"failure_text":canonical(unseal(failure)).decode("utf-8")}

def _read(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))

def main():
    """File-based transport for candidate testing and later guarded workflow wiring."""
    import argparse
    p=argparse.ArgumentParser()
    p.add_argument("stage",choices=("context","admit","render","review","failure"))
    p.add_argument("input")
    p.add_argument("output")
    args=p.parse_args()
    i=_read(args.input)
    if args.stage=="failure":
        result=failure_record_request(i["order_id"],i["report"],i["run"],i["jobs"])
    elif args.stage=="review":
        result=execute_review(i["spec"],i["rendered"],Path(i["png"]).read_bytes(),
                              i["review"],i["audit"],i["knowledge"],i["applicability"],i["run_id"],
                              i.get("previous"),i.get("previous_plan"),i.get("technical_action"))
    else:
        spec=i["spec"]; catalog=load_reference_catalog()
        references={k:Path(v).read_bytes() for k,v in i["reference_files"].items()}
        if args.stage=="context":
            ledger=resolve_references(spec,references,catalog)
            ctx=context(spec,references)
            result={"context":ctx,"context_sha256":digest(ctx),"reference_ledger":ledger}
        else:
            common=(spec,references,catalog,i["knowledge"],i["decision"],i["assessment"],i["appraisal"],i["applicability"])
            if args.stage=="admit":
                result=prepare_admission(*common,i.get("previous"))
            else:
                result=execute_render(*common,i["admission"],i["out_png"],i["out_receipt"],i["run_id"],i.get("previous"),i.get("legacy_previous"))
    Path(args.output).write_bytes(canonical(result))

if __name__=="__main__":
    main()
