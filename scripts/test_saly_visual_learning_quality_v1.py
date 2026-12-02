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
    ledger=[{"ref":r["ref"],"sha256":r["sha256"],"approval_source":"synthetic test source only"} for r in raw["context"]["references"]]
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
    exercise_failure_extractor()
    exercise_positive_learning_and_metrics()

def exercise_failure_extractor():
    from saly_visual_failure_evidence_v1 import extract_failure,REPO,ISSUE,WORKFLOW
    # Projection of actual readback from issue #4886, comment 7338057112,
    # run 46831713206, job 143290154861. No fabricated spec or causal claim.
    report={"id":7338057112,"user":{"login":"github-actions[bot]"},"issue_url":ISSUE,
        "body":'Pedido 28: BLOQUEADO en 26s. RENDER_FINAL_OCR · {"outcome":"OK","code":null}  · ver run 46831713206'}
    run={"id":46831713206,"repository":{"full_name":REPO},"path":WORKFLOW,"event":"issue_comment",
        "status":"completed","conclusion":"failure","run_attempt":1,"head_sha":"92bc35d79eb8ff9ae7aee78cdd0502bbdc198303"}
    jobs=[{"name":"Render one authorized order","id":143290154861,"run_id":run["id"],"run_attempt":1,
           "conclusion":"failure","steps":[{"name":"Fetch sealed spec","conclusion":"success","number":9},
                {"name":"Dispatch sealed creative contract","conclusion":"failure","number":10},
                {"name":"Record bytes through gateway","conclusion":"skipped","number":11}]}]
    bad=deepcopy(run);bad["head_sha"]="a"*64
    rejects(lambda:extract_failure(28,report,bad,jobs),"FAILURE_RUN_PROVENANCE")
    bad=deepcopy(run);bad["head_sha"]="z"*40
    rejects(lambda:extract_failure(28,report,bad,jobs),"FAILURE_RUN_PROVENANCE")
    result=extract_failure(28,report,run,jobs)
    assert result==extract_failure(28,report,run,jobs)
    fact=unseal(result)
    assert fact["stage"]=="RENDER" and fact["reported_error_codes"]==["RENDER_FINAL_OCR"]
    assert fact["record_step_conclusion"]=="skipped" and fact["cause_status"]=="UNRESOLVED"
    assert fact["spec_sha256"] is None and fact["creative_attempt"] is None
    rejects(lambda:extract_failure(30,report,run,jobs),"FAILURE_REPORT_BINDING")
    bad=deepcopy(report);bad["user"]["login"]="untrusted"
    rejects(lambda:extract_failure(28,bad,run,jobs),"FAILURE_REPORT_PROVENANCE")
    bad=deepcopy(jobs);bad[0]["run_attempt"]=2
    rejects(lambda:extract_failure(28,report,run,bad),"FAILURE_JOB_BINDING")
    # Connector returns latest-attempt jobs without run_attempt. Only unambiguous
    # single-attempt historical runs are allowed through that reduced projection.
    reduced=deepcopy(jobs);del reduced[0]["run_attempt"]
    assert extract_failure(28,report,run,reduced)==result
    rerun=deepcopy(run);rerun["run_attempt"]=2
    rejects(lambda:extract_failure(28,report,rerun,reduced),"FAILURE_JOB_BINDING")
    bad=deepcopy(jobs);bad[0]["steps"][1]["conclusion"]="success"
    rejects(lambda:extract_failure(28,report,run,bad),"FAILURE_STAGE_UNVERIFIED")
    print("V44_OPERATIONAL_FAILURE_EXTRACTION_REAL_SOURCE_PROJECTION_PASS")


def exercise_review_audit(spec,d,png,receipt,d2,png2,receipt2):
    """Real renderer bytes; semantic verdicts are deliberately synthetic protocol fixtures."""
    import hashlib
    import io
    from PIL import Image
    from saly_creative_cognition_v44 import prepare, bind_render, assess
    from test_saly_creative_cognition_v44 import review_fixture
    refs={"synthetic reference image":ref_bytes()}
    pre=prepare(spec,refs,d,pre_fixture(spec,refs,d))
    c=bind_render(pre,png,receipt)
    judge=review_fixture(pre,c,False)
    r=assess(pre,c,png,receipt,judge)
    def make_audit(rev,raw_png):
        data=unseal(rev)
        with Image.open(io.BytesIO(raw_png)) as im:
            box=[0,0,min(80,im.width),min(80,im.height)]
            sha=hashlib.sha256(im.convert("RGBA").crop(tuple(box)).tobytes()).hexdigest()
        return {"schema":"VISUAL_REVIEW_AUDIT_V1","review_sha256":rev["sha256"],
                "candidate_sha256":data["candidate_sha256"],"criteria":{
                k:{"status":v["status"],"observation":"Synthetic audit observation of "+k,
                   "impact":"Synthetic functional impact for "+k,"region":box[:],"pixel_sha256":sha,
                   "decision":"AGREE"} for k,v in data["review"]["criteria"].items()}}
    a=make_audit(r,png)
    rejects(lambda:review_quality(pre,c,png,receipt,r,a),"QUALITY_REPEATED_ANSWER")
    for k,v in judge["criteria"].items():
        v["observation"]="Synthetic original judge observation of "+k
    r=assess(pre,c,png,receipt,judge); a=make_audit(r,png)
    bad=deepcopy(a);bad["review_sha256"]="f"*64
    rejects(lambda:review_quality(pre,c,png,receipt,r,bad),"QUALITY_REVIEW_AUDIT_BINDING")
    bad=deepcopy(a);bad["criteria"]["QUALITY"]["pixel_sha256"]="f"*64
    rejects(lambda:review_quality(pre,c,png,receipt,r,bad),"QUALITY_REVIEW_CROP")
    bad=deepcopy(a);bad["criteria"]["QUALITY"]["region"]=[0,0,999999,10]
    rejects(lambda:review_quality(pre,c,png,receipt,r,bad),"QUALITY_REVIEW_REGION")
    bad=deepcopy(a);bad["criteria"]["QUALITY"]["status"]="DEFECT"
    rejects(lambda:review_quality(pre,c,png,receipt,r,bad),"QUALITY_REVIEW_FALSE_AGREEMENT")
    bad["criteria"]["QUALITY"]["decision"]="RETURN"
    returned=review_quality(pre,c,png,receipt,r,bad)
    assert unseal(returned)["state"]=="RETURN"
    rejects(lambda:remediation_plan(r,returned),"QUALITY_REMEDIATION_NOT_READY")
    audited=review_quality(pre,c,png,receipt,r,a)
    assert unseal(audited)["state"]=="AUDITED_CANDIDATE"
    if unseal(r)["technical_block"]:
        rejects(lambda:remediation_plan(r,audited),"QUALITY_REMEDIATION_TECHNICAL_ACTION_REQUIRED")
        tech="Synthetic action to investigate failing geometry control."
    else:
        tech=None
    plan=remediation_plan(r,audited,tech)
    assert [t["dimension"] for t in unseal(plan)["targets"]]==["PROPORTIONALITY"]
    assert set(unseal(plan)["preserve_dimensions"])==set(QUESTIONS)-{"PROPORTIONALITY"}
    pre2=prepare(spec,refs,d2,pre_fixture(spec,refs,d2,2,r),r)
    c2=bind_render(pre2,png2,receipt2)
    judge2=review_fixture(pre2,c2,True,r)
    for k,v in judge2["criteria"].items():
        v["observation"]="Synthetic followup observation of "+k
    r2=assess(pre2,c2,png2,receipt2,judge2,r)
    audited2=review_quality(pre2,c2,png2,receipt2,r2,make_audit(r2,png2),r)
    rejects(lambda:verify_remediation(plan,r,r2,audited),"QUALITY_REMEDIATION_AUDIT_BINDING")
    assert unseal(verify_remediation(plan,r,r2,audited2))["state"]=="CORRECTION_VERIFIED_CANDIDATE"
    bad=deepcopy(judge2)
    bad["comparison"]["results"]["QUALITY"]["change"]="REGRESSED"
    rbad=assess(pre2,c2,png2,receipt2,bad,r)
    audited_bad=review_quality(pre2,c2,png2,receipt2,rbad,make_audit(rbad,png2),r)
    outcome=unseal(verify_remediation(plan,r,rbad,audited_bad))
    assert outcome["state"]=="RETURN" and outcome["regressions"]==["QUALITY"]
    bad=deepcopy(judge2)
    bad["comparison"]["results"]["PROPORTIONALITY"]["change"]="UNCHANGED"
    rbad=assess(pre2,c2,png2,receipt2,bad,r)
    audited_bad=review_quality(pre2,c2,png2,receipt2,rbad,make_audit(rbad,png2),r)
    assert unseal(verify_remediation(plan,r,rbad,audited_bad))["unresolved"]==["PROPORTIONALITY"]
    print("V44_REVIEW_AUDIT_CROP_BINDING_AND_REMEDIATION_PROTOCOL_PASS",spec["layout"])


def exercise_positive_learning_and_metrics():
    """Protocol fixtures only; no source below is claimed to be real approval or a blind evaluation."""
    e="a"*64;k="b"*64;png="c"*64
    event={"event_id":e,"kind":"JUDGE_OBSERVATION","payload":{"dimension":"HIERARCHY","candidate_sha256":png,"finding":{"status":"PASS"}}}
    ctx=seal_payload({"events":[event],"known_knowledge":[]})
    candidate={"fingerprint":k,"source_evidence_ids":[e],"certainty":"SUPPORTED","duplicate_keys":[],
               "kind":"BEST_PRACTICE","dimension":"HIERARCHY"}
    prop=seal_payload({"analysis_context_sha256":ctx["sha256"],"candidates":[candidate],"unclassified_events":[]})
    receipts={}
    for role in POSITIVE_ROLES:
        same=role in POSITIVE_ROLES[:2]
        row={"candidate_sha256":digest(candidate),"source_ref":"Synthetic receipt "+role,"source_sha256":digest(role),
             "case_id":"same source case" if same else "distinct case "+role,"role":role,"evidence_class":"REAL","result":"PASS"}
        receipts[digest(row)]=row
    neg=next(x for x,r in receipts.items() if r["role"]=="SPECIFIC_NEGATIVE")
    approval={"artifact_sha256":png,"dimension":"HIERARCHY","source_ref":"Synthetic approval fixture","source_sha256":"d"*64}
    ar=digest(approval); approvals={ar:approval}
    j={"schema":VERSION_V2,"proposal_sha256":prop["sha256"],"residuals":{},"no_learning_conclusion":None,
       "candidates":{k:{"criteria":{x:{"status":"PASS","reason":"Synthetic criterion "+x,"evidence_ids":[e]} for x in CRITERIA},
          "decision":"READY_FOR_HOMOLOGATION","validation_refs":list(receipts),
          "duplicate_resolution":{"action":"NEW","keys":[],"reason":"Synthetic uniqueness fixture"},
          "applicability":"Synthetic conditions for use","exceptions":"Synthetic conditions for abstention"}}}
    basis={k:{"event_id":e,"mechanism":"Hierarchy may follow grouping by task priority",
              "rival_hypothesis":"Grouping alone may not affect comprehension","specific_negative_ref":neg,"approval_ref":ar}}
    rejects(lambda:judge_learning_v2(ctx,prop,receipts,j,{},basis),"QUALITY_POSITIVE_SOURCE_REQUIRED")
    bad=deepcopy(basis);bad[k]["rival_hypothesis"]=bad[k]["mechanism"]
    rejects(lambda:judge_learning_v2(ctx,prop,receipts,j,approvals,bad),"QUALITY_CAUSAL_CONTRAST")
    bad=deepcopy(basis);bad[k]["specific_negative_ref"]=next(x for x,r in receipts.items() if r["role"]=="HOLDOUT")
    rejects(lambda:judge_learning_v2(ctx,prop,receipts,j,approvals,bad),"QUALITY_CAUSAL_TEST_UNBOUND")
    badapproval={**approval,"artifact_sha256":"e"*64};ba=digest(badapproval)
    bad=deepcopy(basis);bad[k]["approval_ref"]=ba
    rejects(lambda:judge_learning_v2(ctx,prop,receipts,j,{ba:badapproval},bad),"QUALITY_POSITIVE_ARTIFACT_BINDING")
    assert unseal(judge_learning_v2(ctx,prop,receipts,j,approvals,basis))["state"]=="REVIEWED_PENDING_GOVERNED_DECISION"
    cases=[{"case_id":"synthetic "+str(i),"candidate_sha256":digest(["case",i]),"dimension":"HIERARCHY",
            "expected":expected,"source_ref":"Synthetic label "+str(i),"source_sha256":digest(i),"evidence_class":"SYNTHETIC"}
           for i,expected in enumerate(["PASS","DEFECT","PASS","DEFECT"])]
    manifest=seal_payload({"schema":"VISUAL_JUDGE_CALIBRATION_V1","cases":cases})
    actual=["PASS","PASS","DEFECT","UNVERIFIED"]
    reviews={c["case_id"]:seal_payload({"candidate_sha256":c["candidate_sha256"],
                "review":{"criteria":{"HIERARCHY":{"status":a}}}}) for c,a in zip(cases,actual)}
    summary=unseal(calibrate_visual_judge(manifest,reviews))
    assert summary["counts"]["SYNTHETIC:HIERARCHY"]=={"expected_pass":2,"expected_defect":2,"correct":1,
        "false_approval":1,"false_rejection":1,"abstained":1}
    bad=deepcopy(reviews);bad[cases[0]["case_id"]]=reviews[cases[1]["case_id"]]
    rejects(lambda:calibrate_visual_judge(manifest,bad),"QUALITY_CALIBRATION_BINDING")
    row={"knowledge_key":"synthetic prevention","mode":"PRODUCTION","period":"AFTER","case_id":"synthetic case 1",
         "applicability":"APPLICABLE","application":"APPLIED","outcome":"RECURRENCE","regression":"NO","source_sha256":"f"*64}
    unknown={**row,"case_id":"synthetic case 2","outcome":"UNKNOWN"}
    not_applied={**row,"case_id":"synthetic case 3","applicability":"NOT_APPLICABLE"}
    report=unseal(measure_learning_effectiveness([row,row,unknown,not_applied]))
    g=report["groups"][0]
    assert g["observations"]==3 and g["applicable"]==2 and g["known_outcome"]==1 and g["recurrences"]==1 and g["unknown_outcome"]==1
    rejects(lambda:measure_learning_effectiveness([row,{**row,"outcome":"NO_RECURRENCE"}]),"QUALITY_EFFECTIVENESS_CONFLICT")
    assert unseal(measure_learning_effectiveness([unknown]))["groups"][0]["recurrence_rate"] is None
    print("V44_POSITIVE_LEARNING_CAUSAL_CONTRAST_CALIBRATION_AND_EFFECTIVENESS_PROTOCOL_PASS")
