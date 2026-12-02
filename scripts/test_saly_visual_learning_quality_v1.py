"""Protocol tests; no fixture is a semantic/aesthetic approval."""
from copy import deepcopy
from saly_creative_cognition_v44 import QUESTIONS, THINKING, seal_payload, unseal
from saly_visual_learning_quality_v1 import *
from test_saly_creative_cognition_v44 import pre_fixture, ref_bytes, rejects

def exercise_quality(spec,decision):
    from saly_creative_cognition_v44 import prepare
    refs={"synthetic reference image":ref_bytes()}
    p=prepare(spec,refs,decision,pre_fixture(spec,refs,decision))
    rejects(lambda:preflight_quality(p,[],{}),"QUALITY_REPEATED_ANSWER")
    raw=unseal(p)
    raw["assessment"]["dimensions"]={k:"Distinct protocol answer for dimension "+k for k in QUESTIONS}
    raw["assessment"]["thinking"]={k:"Distinct protocol answer for mechanism "+k for k in THINKING}
    p=seal_payload(raw)
    rejects(lambda:preflight_quality(p,[],{}),"QUALITY_REFERENCE_UNVERIFIED")
    ledger=[{"ref":r["ref"],"sha256":r["sha256"],"approval_source":"synthetic test source only"} for r in raw["context"]["references"]}]
    appraisal={"schema":VERSION,"prepared_sha256":p["sha256"],"dimensions":{k:{"observation":"Synthetic observation for "+k,"functional_impact":"Test impact for "+k,"decision":"Test decision for "+k,"status":"PASS"} for k in QUESTIONS},
        "alternatives":{a["id"]:{"material_effect":"Synthetic assessment of materiality","tradeoff":"Synthetic tradeoff fixture","status":"MATERIAL" if a["id"]=="A" else "IMMATERIAL"} for a in raw["assessment"]["alternatives"]},"verdict":"PASS"}
    rejects(lambda:preflight_quality(p,ledger,appraisal),"QUALITY_PREFLIGHT_VERDICT")
    appraisal["verdict"]="REVISE"
    assert unseal(preflight_quality(p,ledger,appraisal))["state"]=="REVISE"
    # No learning and all residuals cannot silently become a successful review.
    ctx=seal_payload({"events":[],"known_knowledge":[]})
    prop=seal_payload({"analysis_context_sha256":ctx["sha256"],"candidates":[],"unclassified_events":[]})
    j={"schema":VERSION,"proposal_sha256":prop["sha256"],"candidates":{},"residuals":{},"no_learning_conclusion":None}
    rejects(lambda:judge_learning(ctx,prop,{},j),"QUALITY_NO_LEARNING_REQUIRED")
    j["no_learning_conclusion"]={"decision":"JUSTIFIED","reason":"Synthetic empty evidence example, no new observation."}
    assert unseal(judge_learning(ctx,prop,{},j))["state"]=="REVIEWED_PENDING_GOVERNED_DECISION"
    e="a"*64; k="b"*64
    ctx=seal_payload({"events":[{"event_id":e}],"known_knowledge":[]})
    prop=seal_payload({"analysis_context_sha256":ctx["sha256"],"candidates":[{"fingerprint":k,"source_evidence_ids":[e],"certainty":"HYPOTHESIS","duplicate_keys":[]}],"unclassified_events":[]})
    j={"schema":VERSION,"proposal_sha256":prop["sha256"],"residuals":{},"no_learning_conclusion":None,"candidates":{k:{"criteria":{x:{"status":"PASS","reason":"Synthetic evaluation of "+x,"evidence_ids":[e]} for x in CRITERIA},"decision":"READY_FOR_HOMOLOGATION","validation_refs":[],"duplicate_resolution":{"action":"NEW","keys":[],"reason":"Synthetic no known candidate"},"applicability":"Synthetic applicable situation","exceptions":"Synthetic boundary condition"}}}
    rejects(lambda:judge_learning(ctx,prop,{},j),"QUALITY_PROMOTION_UNSUPPORTED")
    j["candidates"][k]["decision"]="RETURN"
    assert unseal(judge_learning(ctx,prop,{},j))["state"]=="RETURN"
    # Mutate one specific quality boundary at a time. Labels below are isolated protocol
    # inputs, never evidence that real visual judgment or a holdout actually occurred.
    raw=unseal(prop); raw["candidates"][0]["certainty"]="SUPPORTED"; prop=seal_payload(raw)
    j["proposal_sha256"]=prop["sha256"]; v=j["candidates"][k]; v["decision"]="READY_FOR_HOMOLOGATION"
    candidate_sha=digest(raw["candidates"][0])
    def ledger(roles, synthetic=False, reused_holdout=False):
        result={}
        for role in roles:
            same=role in ("ORIGINAL_REPRODUCTION","CORRECTION")
            case="case original screen" if same or (role=="HOLDOUT" and reused_holdout) else "case "+role
            row={"candidate_sha256":candidate_sha,"source_ref":"Protocol fixture receipt "+role,
                 "source_sha256":digest(["fixture",role]),"case_id":case,"role":role,
                 "evidence_class":"SYNTHETIC" if synthetic else "REAL","result":"PASS"}
            result[digest(row)]=row
        return result
    l=ledger(["CORRECTION"]);v["validation_refs"]=list(l)
    rejects(lambda:judge_learning(ctx,prop,l,j),"QUALITY_VALIDATION_COVERAGE")
    l=ledger(VALIDATION_ROLES,synthetic=True);v["validation_refs"]=list(l)
    rejects(lambda:judge_learning(ctx,prop,l,j),"QUALITY_REAL_EVIDENCE_REQUIRED")
    l=ledger(VALIDATION_ROLES,reused_holdout=True);v["validation_refs"]=list(l)
    rejects(lambda:judge_learning(ctx,prop,l,j),"QUALITY_HOLDOUT_NOT_DISTINCT")
    l=ledger(VALIDATION_ROLES);v["validation_refs"]=list(l)
    assert unseal(judge_learning(ctx,prop,l,j))["state"]=="REVIEWED_PENDING_GOVERNED_DECISION"
    v["validation_refs"].append(v["validation_refs"][0])
    rejects(lambda:judge_learning(ctx,prop,l,j),"QUALITY_VALIDATION_DUPLICATE")
    print("V44_QUALITY_REPEATED_ANSWERS_REFERENCE_MATERIALITY_AND_PROMOTION_NEGATIVES_PASS")
