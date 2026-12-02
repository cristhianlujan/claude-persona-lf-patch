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
    """A candidate may be recorded without proof; only ready-for-homologation requires it.
    trusted_validation is a recovered verification ledger, not a self-reported test plan.
    """
    c=unseal(context); p=unseal(proposal)
    require(p["analysis_context_sha256"]==context["sha256"],"QUALITY_PROPOSAL_BINDING")
    exact(judgment,("schema","proposal_sha256","candidates","residuals","no_learning_conclusion"),"QUALITY_JUDGE_SCHEMA")
    require(judgment["schema"]==VERSION and judgment["proposal_sha256"]==proposal["sha256"],"QUALITY_JUDGE_BINDING")
    require(isinstance(trusted_validation,dict),"QUALITY_VALIDATION_LEDGER")
    for key,row in trusted_validation.items():
        exact(row,("candidate_sha256","source_ref","source_sha256","case_id","role","evidence_class","result"),"QUALITY_VALIDATION_SCHEMA")
        require(hash_ok(key) and key==digest(row) and hash_ok(row["candidate_sha256"])
                and note(row["source_ref"]) and hash_ok(row["source_sha256"]) and note(row["case_id"])
                and row["role"] in VALIDATION_ROLES and row["evidence_class"] in ("REAL","SYNTHETIC")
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
            require(set(VALIDATION_ROLES) <= {r["role"] for r in receipts},"QUALITY_VALIDATION_COVERAGE")
            real={r["role"] for r in receipts if r["evidence_class"]=="REAL"}
            require({"ORIGINAL_REPRODUCTION","CORRECTION","HOLDOUT"} <= real,"QUALITY_REAL_EVIDENCE_REQUIRED")
            original={r["case_id"] for r in receipts if r["role"]=="ORIGINAL_REPRODUCTION"}
            corrected={r["case_id"] for r in receipts if r["role"]=="CORRECTION"}
            holdout={r["case_id"] for r in receipts if r["role"]=="HOLDOUT"}
            original_sources={r["source_sha256"] for r in receipts if r["role"]=="ORIGINAL_REPRODUCTION"}
            require(bool(original & corrected) and not (holdout & (original|corrected))
                    and not (original_sources & {r["source_sha256"] for r in receipts if r["role"]=="HOLDOUT"}),
                    "QUALITY_HOLDOUT_NOT_DISTINCT")
        out[k]=v["decision"]
    ready=(all(v=="READY_FOR_HOMOLOGATION" for v in out.values())
           and all(v["decision"]=="JUSTIFIED" for v in judgment["residuals"].values())
           and (conclusion is None or conclusion["decision"]=="JUSTIFIED"))
    return seal_payload({"schema":VERSION,"proposal_sha256":proposal["sha256"],"validation_ledger_sha256":digest(trusted_validation),
             "judgment":judgment,"decisions":out,"state":"REVIEWED_PENDING_GOVERNED_DECISION" if ready else "RETURN"})
