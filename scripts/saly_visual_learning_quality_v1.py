"""Candidate V4.4 quality gate. No persistence, activation, or model independence claimed.
A governed caller must supply recovered official reference records and verified test evidence.
"""
import unicodedata
from copy import deepcopy
from saly_creative_contract_v4 import require
from saly_creative_cognition_v44 import (digest, exact, hash_ok, note, seal_payload, unseal,
                                         QUESTIONS, THINKING, material_decision)

VERSION="VISUAL_LEARNING_QUALITY_V1"
CRITERIA=("VERACITY","CAUSALITY","GENERALIZATION","NOVELTY","APPLICABILITY","EFFECTIVENESS","RISK")
VALIDATION_ROLES=("ORIGINAL_REPRODUCTION","CORRECTION","SPECIFIC_NEGATIVE","HOLDOUT","REGRESSION")
POSITIVE_ROLES=("POSITIVE_REPRODUCTION","CONTROLLED_COMPARISON","SPECIFIC_NEGATIVE","HOLDOUT","REGRESSION")
VERSION_V2="VISUAL_LEARNING_QUALITY_V2"

def normalized(value):
    return " ".join(unicodedata.normalize("NFKC",value).casefold().split())

def distinct_answers(answers, keys):
    exact(answers,keys,"QUALITY_DIMENSION_COVERAGE")
    require(all(note(v) for v in answers.values()),"QUALITY_DIMENSION_ANSWER")
    require(len({normalized(v) for v in answers.values()})==len(answers),"QUALITY_REPEATED_ANSWER")

def preflight_quality(prepared, official_references, appraisal):
    """Reject vacuous preflight. Semantic appraisal comes from the differentiated evaluator.
    Official references are independently recovered by caller, never taken from appraisal.
    """
    p=unseal(prepared); ctx=p["context"]; a=p["assessment"]
    distinct_answers(a["dimensions"],QUESTIONS)
    distinct_answers(a["thinking"],THINKING)
    require(isinstance(official_references,list) and bool(official_references),"QUALITY_REFERENCE_UNVERIFIED")
    refs={}
    for r in official_references:
        exact(r,("ref","sha256","approval_source"),"QUALITY_REFERENCE_SCHEMA")
        require(note(r["ref"]) and hash_ok(r["sha256"]) and note(r["approval_source"]),"QUALITY_REFERENCE_SCHEMA")
        require(r["ref"] not in refs,"QUALITY_REFERENCE_DUPLICATE")
        refs[r["ref"]]=r["sha256"]
    require(refs=={r["ref"]:r["sha256"] for r in ctx["references"]},"QUALITY_REFERENCE_UNVERIFIED")
    exact(appraisal,("schema","prepared_sha256","dimensions","alternatives","verdict"),"QUALITY_PREFLIGHT_SCHEMA")
    require(appraisal["schema"]==VERSION and appraisal["prepared_sha256"]==prepared["sha256"],"QUALITY_PREFLIGHT_BINDING")
    exact(appraisal["dimensions"],QUESTIONS,"QUALITY_DIMENSION_COVERAGE")
    for q,v in appraisal["dimensions"].items():
        exact(v,("observation","functional_impact","decision","status"),"QUALITY_DIMENSION_SCHEMA")
        require(all(note(v[k]) for k in ("observation","functional_impact","decision"))
                and v["status"] in ("PASS","REVISE","UNVERIFIED"),"QUALITY_DIMENSION_SCHEMA")
    distinct_answers({k:v["observation"] for k,v in appraisal["dimensions"].items()},QUESTIONS)
    alternatives={x["id"]:x for x in a["alternatives"]}
    exact(appraisal["alternatives"],alternatives,"QUALITY_ALTERNATIVE_COVERAGE")
    for k,v in appraisal["alternatives"].items():
        exact(v,("material_effect","tradeoff","status"),"QUALITY_ALTERNATIVE_SCHEMA")
        require(note(v["material_effect"]) and note(v["tradeoff"]) and v["status"] in ("MATERIAL","IMMATERIAL","INELIGIBLE","UNVERIFIED"),
                "QUALITY_ALTERNATIVE_SCHEMA")
    # A changed number or new hash is not sufficient. Require an explicit material-effect judgment.
    good=[k for k,v in appraisal["alternatives"].items() if v["status"]=="MATERIAL" and alternatives[k]["eligible"]]
    ok=(a["selected"] in good and any(k!=a["selected"] for k in good)
        and all(v["status"]=="PASS" for v in appraisal["dimensions"].values()))
    require(appraisal["verdict"]==("PASS" if ok else "REVISE"),"QUALITY_PREFLIGHT_VERDICT")
    return seal_payload({"schema":VERSION,"prepared_sha256":prepared["sha256"],"reference_manifest_sha256":digest(official_references),
                         "appraisal":appraisal,"state":"PREFLIGHT_ACCEPTED_CANDIDATE" if ok else "REVISE"})

def judge_learning(context, proposal, trusted_validation, judgment):
    return _judge_learning(context,proposal,trusted_validation,judgment)


def _judge_learning(context, proposal, trusted_validation, judgment, v2=False):
    """A candidate may be recorded without proof; only ready-for-homologation requires it.
    trusted_validation is a recovered verification ledger, not a self-reported test plan.
    """
    c=unseal(context); p=unseal(proposal)
    require(p["analysis_context_sha256"]==context["sha256"],"QUALITY_PROPOSAL_BINDING")
    exact(judgment,("schema","proposal_sha256","candidates","residuals","no_learning_conclusion"),"QUALITY_JUDGE_SCHEMA")
    require(judgment["schema"]==(VERSION_V2 if v2 else VERSION) and judgment["proposal_sha256"]==proposal["sha256"],"QUALITY_JUDGE_BINDING")
    require(isinstance(trusted_validation,dict),"QUALITY_VALIDATION_LEDGER")
    for key,row in trusted_validation.items():
        exact(row,("candidate_sha256","source_ref","source_sha256","case_id","role","evidence_class","result"),"QUALITY_VALIDATION_SCHEMA")
        require(hash_ok(key) and key==digest(row) and hash_ok(row["candidate_sha256"])
                and note(row["source_ref"]) and hash_ok(row["source_sha256"]) and note(row["case_id"])
                and row["role"] in (set(VALIDATION_ROLES)|set(POSITIVE_ROLES) if v2 else VALIDATION_ROLES) and row["evidence_class"] in ("REAL","SYNTHETIC")
                and row["result"] in ("PASS","FAIL"),"QUALITY_VALIDATION_SCHEMA")
    candidates={v["fingerprint"]:v for v in p["candidates"]}
    exact(judgment["candidates"],candidates,"QUALITY_CANDIDATE_COVERAGE")
    residual={v["event_id"]:v for v in p["unclassified_events"]}
    exact(judgment["residuals"],residual,"QUALITY_RESIDUAL_COVERAGE")
    for k,v in judgment["residuals"].items():
        exact(v,("decision","reason"),"QUALITY_RESIDUAL_SCHEMA")
        require(v["decision"] in ("JUSTIFIED","RETURN") and note(v["reason"]),"QUALITY_RESIDUAL_SCHEMA")
    conclusion=judgment["no_learning_conclusion"]
    if not candidates:
        exact(conclusion,("decision","reason"),"QUALITY_NO_LEARNING_REQUIRED")
        require(conclusion["decision"] in ("JUSTIFIED","RETURN") and note(conclusion["reason"]),"QUALITY_NO_LEARNING_REQUIRED")
    else:
        require(conclusion is None,"QUALITY_NO_LEARNING_CONFLICT")
    events={e["event_id"] for e in c["events"]}
    out={}
    for k,v in judgment["candidates"].items():
        exact(v,("criteria","decision","validation_refs","duplicate_resolution","applicability","exceptions"),"QUALITY_CANDIDATE_SCHEMA")
        exact(v["criteria"],CRITERIA,"QUALITY_JUDGE_COVERAGE")
        for criterion,r in v["criteria"].items():
            exact(r,("status","reason","evidence_ids"),"QUALITY_CRITERION_SCHEMA")
            require(r["status"] in ("PASS","RETURN","UNVERIFIED") and note(r["reason"]) and isinstance(r["evidence_ids"],list)
                    and all(hash_ok(e) and e in events for e in r["evidence_ids"]),"QUALITY_CRITERION_EVIDENCE")
            if r["status"]=="PASS" and criterion=="VERACITY":
                require(bool(set(r["evidence_ids"]) & set(candidates[k]["source_evidence_ids"])),"QUALITY_VERACITY_UNSUPPORTED")
        distinct_answers({criterion:r["reason"] for criterion,r in v["criteria"].items()},CRITERIA)
        require(note(v["applicability"]) and note(v["exceptions"]),"QUALITY_APPLICABILITY")
        exact(v["duplicate_resolution"],("action","keys","reason"),"QUALITY_DUPLICATE_SCHEMA")
        dup=v["duplicate_resolution"]
        require(dup["action"] in ("NEW","RECURRENCE","EXTENSION","CONFLICT","UNRESOLVED") and note(dup["reason"])
                and isinstance(dup["keys"],list) and all(isinstance(x,str) and x in {q["key"] for q in c["known_knowledge"]} for x in dup["keys"]),
                "QUALITY_DUPLICATE_SCHEMA")
        require(dup["action"] not in ("RECURRENCE","EXTENSION") or bool(dup["keys"]),"QUALITY_DUPLICATE_TARGET")
        require(dup["action"]!="NEW" or (not dup["keys"] and not candidates[k]["duplicate_keys"]),"QUALITY_DUPLICATE_CONFLICT")
        refs=v["validation_refs"]
        require(isinstance(refs,list) and all(hash_ok(x) and x in trusted_validation
                and trusted_validation[x]["candidate_sha256"]==digest(candidates[k]) for x in refs),
                "QUALITY_VALIDATION_UNSUPPORTED")
        require(len(set(refs))==len(refs),"QUALITY_VALIDATION_DUPLICATE")
        require(v["decision"] in ("READY_FOR_HOMOLOGATION","RETURN","REJECT"),"QUALITY_JUDGE_DECISION")
        if v["decision"]=="READY_FOR_HOMOLOGATION":
            require(all(r["status"]=="PASS" for r in v["criteria"].values())
                    and candidates[k]["certainty"]=="SUPPORTED" and bool(refs)
                    and all(trusted_validation[x]["result"]=="PASS" for x in refs)
                    and dup["action"] in ("NEW","RECURRENCE","EXTENSION"),"QUALITY_PROMOTION_UNSUPPORTED")
            # A generic PASS or a synthetic fixture cannot prove a real causal correction.
            receipts=[trusted_validation[x] for x in refs]
            roles=POSITIVE_ROLES if v2 and candidates[k].get("kind")=="BEST_PRACTICE" else VALIDATION_ROLES
            original_role,contrast_role=roles[:2]
            require(set(roles) <= {r["role"] for r in receipts},"QUALITY_VALIDATION_COVERAGE")
            real={r["role"] for r in receipts if r["evidence_class"]=="REAL"}
            require({original_role,contrast_role,"HOLDOUT"} <= real,"QUALITY_REAL_EVIDENCE_REQUIRED")
            original={r["case_id"] for r in receipts if r["role"]==original_role}
            corrected={r["case_id"] for r in receipts if r["role"]==contrast_role}
            holdout={r["case_id"] for r in receipts if r["role"]=="HOLDOUT"}
            original_sources={r["source_sha256"] for r in receipts if r["role"]==original_role}
            require(bool(original & corrected) and not (holdout & (original|corrected))
                    and not (original_sources & {r["source_sha256"] for r in receipts if r["role"]=="HOLDOUT"}),
                    "QUALITY_HOLDOUT_NOT_DISTINCT")
        out[k]=v["decision"]
    ready=(all(v=="READY_FOR_HOMOLOGATION" for v in out.values())
           and all(v["decision"]=="JUSTIFIED" for v in judgment["residuals"].values())
           and (conclusion is None or conclusion["decision"]=="JUSTIFIED"))
    return seal_payload({"schema":VERSION_V2 if v2 else VERSION,"proposal_sha256":proposal["sha256"],"validation_ledger_sha256":digest(trusted_validation),
             "judgment":judgment,"decisions":out,"state":"REVIEWED_PENDING_GOVERNED_DECISION" if ready else "RETURN"})


# Additive opt-in gate. Same authorized GPT, distinct evaluation role; never claim
# model independence, semantic truth from hashes, or activation of this route.
def review_quality(prepared, candidate, png, receipt, reviewed, audit, previous=None):
    """Audit every visual finding against the actual candidate and bounded pixel evidence.
    The caller must recover official sources and run the differentiated semantic role.
    This checks evidence and agreement, not whether the model actually saw the pixels.
    """
    import io
    from PIL import Image
    from saly_creative_cognition_v44 import assess
    r=unseal(reviewed)
    require(assess(prepared,candidate,png,receipt,r["review"],previous)==reviewed,
            "QUALITY_REVIEW_RECHECK")
    exact(audit,("schema","review_sha256","candidate_sha256","criteria"),"QUALITY_REVIEW_AUDIT_SCHEMA")
    require(audit["schema"]=="VISUAL_REVIEW_AUDIT_V1"
            and audit["review_sha256"]==reviewed["sha256"]
            and audit["candidate_sha256"]==r["candidate_sha256"],"QUALITY_REVIEW_AUDIT_BINDING")
    exact(audit["criteria"],QUESTIONS,"QUALITY_REVIEW_AUDIT_COVERAGE")
    # Catch repeated boilerplate in both roles; distinct strings alone are not semantic proof.
    distinct_answers({k:v["observation"] for k,v in r["review"]["criteria"].items()},QUESTIONS)
    distinct_answers({k:v["observation"] for k,v in audit["criteria"].items()},QUESTIONS)
    unresolved=[]
    with Image.open(io.BytesIO(png)) as image:
        image=image.convert("RGBA")
        for k,v in audit["criteria"].items():
            exact(v,("status","observation","impact","region","pixel_sha256","decision"),"QUALITY_REVIEW_FINDING_SCHEMA")
            require(v["status"] in ("PASS","DEFECT","UNVERIFIED") and note(v["impact"])
                    and v["decision"] in ("AGREE","RETURN","UNVERIFIED"),"QUALITY_REVIEW_FINDING_SCHEMA")
            box=v["region"]
            require(isinstance(box,list) and len(box)==4 and all(type(x) is int for x in box)
                    and 0<=box[0]<box[2]<=image.width and 0<=box[1]<box[3]<=image.height,
                    "QUALITY_REVIEW_REGION")
            import hashlib
            pixels=image.crop(tuple(box)).tobytes()
            require(v["pixel_sha256"]==hashlib.sha256(pixels).hexdigest(),"QUALITY_REVIEW_CROP")
            if v["decision"]=="AGREE":
                require(v["status"]==r["review"]["criteria"][k]["status"] and v["status"]!="UNVERIFIED",
                        "QUALITY_REVIEW_FALSE_AGREEMENT")
            else:
                unresolved.append(k)
    state="RETURN" if unresolved else "AUDITED_CANDIDATE"
    return seal_payload({"schema":"VISUAL_REVIEW_AUDIT_V1","review_sha256":reviewed["sha256"],
                         "candidate_sha256":r["candidate_sha256"],"audit":audit,
                         "unresolved_dimensions":sorted(unresolved),"state":state})


def remediation_plan(reviewed, audited, technical_action=None):
    """Derive actionable targets and preserved dimensions; never release or render.
    A disagreement is returned to evaluation, not automatically converted into a design change.
    """
    r=unseal(reviewed); a=unseal(audited)
    require(a["schema"]=="VISUAL_REVIEW_AUDIT_V1" and a["review_sha256"]==reviewed["sha256"]
            and a["candidate_sha256"]==r["candidate_sha256"],"QUALITY_REMEDIATION_BINDING")
    require(a["state"]=="AUDITED_CANDIDATE" and not a["unresolved_dimensions"]
            and r["state"]=="REVISE","QUALITY_REMEDIATION_NOT_READY")
    targets=[]; preserve=[]
    for k,f in r["review"]["criteria"].items():
        observation=a["audit"]["criteria"][k]
        if f["status"]=="DEFECT":
            targets.append({"dimension":k,"region":observation["region"],"pixel_sha256":observation["pixel_sha256"],
                            "finding":f["observation"],"impact":observation["impact"],"action":f["correction"],
                            "cause_status":f["confidence"],"required_result":"IMPROVED"})
        elif f["status"]=="PASS":
            preserve.append(k)
    if r["technical_block"]:
        require(note(technical_action),"QUALITY_REMEDIATION_TECHNICAL_ACTION_REQUIRED")
    else:
        require(technical_action is None,"QUALITY_REMEDIATION_UNSUPPORTED_TECHNICAL_ACTION")
    require(bool(targets) or r["technical_block"],"QUALITY_REMEDIATION_NO_TARGET")
    return seal_payload({"schema":"VISUAL_REMEDIATION_PLAN_V1","review_sha256":reviewed["sha256"],
                         "audit_sha256":audited["sha256"],"candidate_sha256":r["candidate_sha256"],
                         "targets":targets,"preserve_dimensions":preserve,"technical_action":technical_action,
                         "state":"CORRECTION_REQUIRED"})


def verify_remediation(plan, previous, current, current_audit):
    """A changed PNG is not success: require resolved targets and no regression of preserved dimensions."""
    p=unseal(plan); prior=unseal(previous); cur=unseal(current); audited=unseal(current_audit)
    require(audited["schema"]=="VISUAL_REVIEW_AUDIT_V1" and audited["review_sha256"]==current["sha256"]
            and audited["candidate_sha256"]==cur["candidate_sha256"],"QUALITY_REMEDIATION_AUDIT_BINDING")
    require(p["schema"]=="VISUAL_REMEDIATION_PLAN_V1" and p["review_sha256"]==previous["sha256"]
            and p["candidate_sha256"]==prior["candidate_sha256"],"QUALITY_REMEDIATION_BINDING")
    require(cur["order_id"]==prior["order_id"] and cur["context_sha256"]==prior["context_sha256"]
            and cur["attempt"]==prior["attempt"]+1 and cur["candidate_sha256"]!=prior["candidate_sha256"],
            "QUALITY_REMEDIATION_SEQUENCE")
    cmp=cur["review"]["comparison"]
    require(isinstance(cmp,dict) and cmp["previous_review_sha256"]==previous["sha256"]
            and cmp["previous_candidate_sha256"]==prior["candidate_sha256"],"QUALITY_REMEDIATION_SEQUENCE")
    findings=cur["review"]["criteria"]; changes=cmp["results"]
    unresolved=[t["dimension"] for t in p["targets"] if findings[t["dimension"]]["status"]!="PASS"
                or changes[t["dimension"]]["change"]!="IMPROVED"]
    regression=[k for k in p["preserve_dimensions"] if findings[k]["status"]!="PASS"
                or changes[k]["change"] in ("REGRESSED","UNVERIFIED")]
    ready=(not unresolved and not regression and not cur["technical_block"] and cur["state"]=="REVIEW_ACCEPTED_CANDIDATE"
           and audited["state"]=="AUDITED_CANDIDATE" and not audited["unresolved_dimensions"])
    return seal_payload({"schema":"VISUAL_REMEDIATION_RESULT_V1","plan_sha256":plan["sha256"],
                         "current_review_sha256":current["sha256"],"current_audit_sha256":current_audit["sha256"],"unresolved":unresolved,
                         "regressions":regression,"state":"CORRECTION_VERIFIED_CANDIDATE" if ready else "RETURN"})


def judge_learning_v2(context,proposal,trusted_validation,judgment,approval_ledger,causal_basis):
    """Kind-specific validation: learn from successes without inventing a prior failure.
    The caller independently recovers approvals and receipt bytes; hashes/labels here
    cannot establish the authenticity or semantic quality of those external sources.
    """
    result=_judge_learning(context,proposal,trusted_validation,judgment,True)
    c=unseal(context); p=unseal(proposal)
    events={e["event_id"]:e for e in c["events"]}
    candidates={v["fingerprint"]:v for v in p["candidates"]}
    require(isinstance(approval_ledger,dict) and isinstance(causal_basis,dict),"QUALITY_V2_LEDGER_SCHEMA")
    for sha,row in approval_ledger.items():
        exact(row,("artifact_sha256","dimension","source_ref","source_sha256"),"QUALITY_POSITIVE_APPROVAL_SCHEMA")
        require(hash_ok(sha) and sha==digest(row) and hash_ok(row["artifact_sha256"])
                and row["dimension"] in QUESTIONS and note(row["source_ref"]) and hash_ok(row["source_sha256"]),
                "QUALITY_POSITIVE_APPROVAL_SCHEMA")
    ready={k for k,v in judgment["candidates"].items() if v["decision"]=="READY_FOR_HOMOLOGATION"}
    exact(causal_basis,ready,"QUALITY_CAUSAL_BASIS_COVERAGE")
    for k,v in candidates.items():
        require(v.get("kind") in ("BEST_PRACTICE","ERROR_PREVENTION"),"QUALITY_LEARNING_KIND")
        if k not in ready:
            continue
        b=causal_basis[k]
        exact(b,("event_id","mechanism","rival_hypothesis","specific_negative_ref","approval_ref"),"QUALITY_CAUSAL_BASIS_SCHEMA")
        require(b["event_id"] in v["source_evidence_ids"] and b["event_id"] in events
                and note(b["mechanism"]) and note(b["rival_hypothesis"])
                and normalized(b["mechanism"])!=normalized(b["rival_hypothesis"]),"QUALITY_CAUSAL_CONTRAST")
        rid=b["specific_negative_ref"]
        require(rid in judgment["candidates"][k]["validation_refs"] and rid in trusted_validation
                and trusted_validation[rid]["role"]=="SPECIFIC_NEGATIVE"
                and trusted_validation[rid]["candidate_sha256"]==digest(v),"QUALITY_CAUSAL_TEST_UNBOUND")
        e=events[b["event_id"]]; payload=e.get("payload",{})
        finding=payload.get("finding",{})
        if v["kind"]=="BEST_PRACTICE":
            ar=b["approval_ref"]
            require(e["kind"]=="JUDGE_OBSERVATION" and finding.get("status")=="PASS"
                    and payload.get("dimension")==v.get("dimension") and ar in approval_ledger,
                    "QUALITY_POSITIVE_SOURCE_REQUIRED")
            approved=approval_ledger[ar]
            require(approved["artifact_sha256"]==payload.get("candidate_sha256")
                    and approved["dimension"]==v["dimension"],"QUALITY_POSITIVE_ARTIFACT_BINDING")
        else:
            require(b["approval_ref"] is None and
                    ((e["kind"]=="JUDGE_OBSERVATION" and finding.get("status")=="DEFECT")
                     or (e["kind"]=="EXECUTION_RESULT" and payload.get("state") in ("FALLIDO","FAILED") and bool(payload.get("error_code")))
                     or (e["kind"]=="WORKFLOW_FAILURE" and payload.get("cause_status")=="UNRESOLVED")),
                    "QUALITY_ERROR_SOURCE_REQUIRED")
    raw=unseal(result);raw["approval_ledger_sha256"]=digest(approval_ledger);raw["causal_basis"]=deepcopy(causal_basis)
    return seal_payload(raw)


def calibrate_visual_judge(frozen_manifest,reviewed_cases):
    """Compare the judge to externally established criterion labels; not a model independence claim."""
    m=unseal(frozen_manifest)
    exact(m,("schema","cases"),"QUALITY_CALIBRATION_MANIFEST")
    require(m["schema"]=="VISUAL_JUDGE_CALIBRATION_V1" and isinstance(m["cases"],list) and bool(m["cases"]),
            "QUALITY_CALIBRATION_MANIFEST")
    cases={}
    for row in m["cases"]:
        exact(row,("case_id","candidate_sha256","dimension","expected","source_ref","source_sha256","evidence_class"),"QUALITY_CALIBRATION_CASE")
        require(note(row["case_id"]) and hash_ok(row["candidate_sha256"]) and row["dimension"] in QUESTIONS
                and row["expected"] in ("PASS","DEFECT") and note(row["source_ref"]) and hash_ok(row["source_sha256"])
                and row["evidence_class"] in ("REAL","SYNTHETIC") and row["case_id"] not in cases,"QUALITY_CALIBRATION_CASE")
        cases[row["case_id"]]=row
    exact(reviewed_cases,cases,"QUALITY_CALIBRATION_COVERAGE")
    counts={}
    for key,row in cases.items():
        review=unseal(reviewed_cases[key])
        require(review.get("candidate_sha256")==row["candidate_sha256"],"QUALITY_CALIBRATION_BINDING")
        actual=review["review"]["criteria"][row["dimension"]]["status"]
        require(actual in ("PASS","DEFECT","UNVERIFIED"),"QUALITY_CALIBRATION_STATUS")
        cell=counts.setdefault(row["evidence_class"]+":"+row["dimension"],
            {"expected_pass":0,"expected_defect":0,"correct":0,"false_approval":0,"false_rejection":0,"abstained":0})
        cell["expected_"+row["expected"].lower()]+=1
        outcome=("abstained" if actual=="UNVERIFIED" else "correct" if actual==row["expected"]
                 else "false_approval" if actual=="PASS" else "false_rejection")
        cell[outcome]+=1
    return seal_payload({"schema":"VISUAL_JUDGE_CALIBRATION_V1","manifest_sha256":frozen_manifest["sha256"],
        "review_set_sha256":digest(reviewed_cases),"counts":counts,
        "balanced_cells":sorted(k for k,v in counts.items() if v["expected_pass"] and v["expected_defect"]),
        "state":"MEASURED_DECLARED_CORPUS_NOT_ACTIVATION"})


def measure_learning_effectiveness(rows):
    """Count only explicitly applicable observations, and report unknowns separately.
    The before/after comparison is descriptive, never evidence of causation by itself.
    """
    require(isinstance(rows,list),"QUALITY_EFFECTIVENESS_SCHEMA")
    seen={};out={}
    for row in rows:
        exact(row,("knowledge_key","mode","period","case_id","applicability","application","outcome","regression","source_sha256"),
              "QUALITY_EFFECTIVENESS_SCHEMA")
        require(note(row["knowledge_key"]) and row["mode"] in ("PRODUCTION","EXPLORE")
                and row["period"] in ("BEFORE","AFTER") and note(row["case_id"])
                and row["applicability"] in ("APPLICABLE","NOT_APPLICABLE","UNKNOWN")
                and row["application"] in ("APPLIED","NOT_APPLIED","UNKNOWN")
                and row["outcome"] in ("RECURRENCE","NO_RECURRENCE","UNKNOWN")
                and row["regression"] in ("YES","NO","UNKNOWN") and hash_ok(row["source_sha256"]),
                "QUALITY_EFFECTIVENESS_SCHEMA")
        key=(row["knowledge_key"],row["mode"],row["period"],row["case_id"])
        if key in seen:
            require(seen[key]==row,"QUALITY_EFFECTIVENESS_CONFLICT")
            continue
        seen[key]=deepcopy(row)
        cell=out.setdefault((row["knowledge_key"],row["mode"],row["period"]),
          {"observations":0,"applicable":0,"unknown_applicability":0,"applied":0,"known_outcome":0,
           "recurrences":0,"unknown_outcome":0,"known_regression":0,"regressions":0})
        cell["observations"]+=1
        if row["applicability"]=="UNKNOWN":cell["unknown_applicability"]+=1
        if row["applicability"]!="APPLICABLE":continue
        cell["applicable"]+=1
        if row["application"]=="APPLIED":cell["applied"]+=1
        if row["outcome"]=="UNKNOWN":cell["unknown_outcome"]+=1
        else:
            cell["known_outcome"]+=1
            if row["outcome"]=="RECURRENCE":cell["recurrences"]+=1
        if row["regression"]!="UNKNOWN":
            cell["known_regression"]+=1
            if row["regression"]=="YES":cell["regressions"]+=1
    return seal_payload({"schema":"VISUAL_EFFECTIVENESS_V1","source_set_sha256":digest([seen[k] for k in sorted(seen)]),
        "groups":[{"knowledge_key":k[0],"mode":k[1],"period":k[2],**v,
            "recurrence_rate":None if not v["known_outcome"] else v["recurrences"]/v["known_outcome"]}
            for k,v in sorted(out.items())],"state":"DESCRIPTIVE_ONLY"})
