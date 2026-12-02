"""Deterministic extraction of historical pre-delivery failure reports.
Inputs are recovered GitHub API records, not analyst-provided evidence.
No failure cause, spec hash, render, chain attempt or EKB promotion is inferred.
"""
import json
import re
from saly_creative_contract_v4 import require
from saly_creative_cognition_v44 import seal_payload, digest

REPO="cristhianlujan/claude-persona-lf-patch"
ISSUE="https://api.github.com/repos/"+REPO+"/issues/4886"
WORKFLOW=".github/workflows/saly-creative-render.yml"
STAGES={
 "Parse command":"COMMAND",
 "Install renderer dependencies":"DEPENDENCIES",
 "OIDC token":"AUTH",
 "Fetch sealed spec":"SPEC",
 "Dispatch sealed creative contract":"RENDER",
 "Art direction and postproduction":"ART",
 "Record bytes through gateway":"RECORD",
}
REPORT=re.compile(r"Pedido ([1-9][0-9]{0,5}): BLOQUEADO en ([0-9]{1,8})s\. (.{1,900}) · ver run ([1-9][0-9]{0,23})",re.DOTALL)

def positive_id(x):
    return type(x) is int and x>0

def extract_failure(order_id, report, run, jobs):
    require(positive_id(order_id) and isinstance(report,dict) and isinstance(run,dict) and isinstance(jobs,list),"FAILURE_SOURCE_SCHEMA")
    require(report.get("user",{}).get("login")=="github-actions[bot]" and report.get("issue_url")==ISSUE
            and positive_id(report.get("id")),"FAILURE_REPORT_PROVENANCE")
    require(run.get("repository",{}).get("full_name")==REPO and run.get("path")==WORKFLOW
            and run.get("event")=="issue_comment" and run.get("status")=="completed"
            and run.get("conclusion")=="failure" and positive_id(run.get("id"))
            and positive_id(run.get("run_attempt")) and isinstance(run.get("head_sha"),str)
            and re.fullmatch(r"[0-9a-f]{40}",run["head_sha"]) is not None,"FAILURE_RUN_PROVENANCE")
    body=report.get("body")
    match=REPORT.fullmatch(body.strip()) if isinstance(body,str) else None
    require(match is not None,"FAILURE_REPORT_FORMAT")
    order,elapsed,details,run_id=match.groups()
    require(int(order)==order_id and int(run_id)==run["id"],"FAILURE_REPORT_BINDING")
    render_jobs=[j for j in jobs if j.get("name")=="Render one authorized order"]
    require(len(render_jobs)==1,"FAILURE_JOB_AMBIGUOUS")
    job=render_jobs[0]
    require(positive_id(job.get("id")) and job.get("run_id")==run["id"]
            and (job.get("run_attempt")==run["run_attempt"] or
                 ("run_attempt" not in job and run["run_attempt"]==1))
            and job.get("conclusion")=="failure" and isinstance(job.get("steps"),list),
            "FAILURE_JOB_BINDING")
    failed=[s for s in job["steps"] if s.get("conclusion")=="failure" and s.get("name") in STAGES]
    require(len(failed)==1 and positive_id(failed[0].get("number")),"FAILURE_STAGE_UNVERIFIED")
    step=failed[0]; stage=STAGES[step["name"]]
    record=[s for s in job["steps"] if s.get("name")=="Record bytes through gateway"]
    require(len(record)==1,"FAILURE_RECORD_STAGE_MISSING")
    # Structured fields only. Do not persist raw log bodies or user data.
    tokens=[]
    for piece in details.split(" · "):
        piece=piece.strip()
        if not piece: continue
        if re.fullmatch(r"RENDER_[A-Z0-9_]{1,100}",piece):
            tokens.append(piece);continue
        if piece=="sin respuesta del gateway": continue
        # The report appends small JSON outcome/code pairs, sometimes separated by spaces.
        decoder=json.JSONDecoder()
        while piece:
            try: obj,end=decoder.raw_decode(piece)
            except ValueError: raise ValueError("FAILURE_REPORT_DETAIL_UNRECOGNIZED") from None
            require(isinstance(obj,dict) and set(obj)=={"outcome","code"}
                    and obj["outcome"] in ("OK","BLOCKED"),"FAILURE_REPORT_DETAIL_UNRECOGNIZED")
            code=obj["code"]
            if code is not None:
                require(isinstance(code,str) and re.fullmatch(r"[A-Z][A-Z0-9_]{2,100}(?::[A-Za-z0-9_,.\-]{1,160})*",code) is not None,
                        "FAILURE_REPORT_CODE_UNRECOGNIZED")
                tokens.append(code)
            piece=piece[end:].strip()
    return seal_payload({"schema":"VISUAL_OPERATIONAL_FAILURE_V1","kind":"WORKFLOW_FAILURE",
        "order_id":order_id,"workflow_run_id":run["id"],"workflow_run_attempt":run["run_attempt"],
        "workflow_head_sha":run["head_sha"],"job_id":job["id"],"report_comment_id":report["id"],
        "report_sha256":digest(body),"step_number":step["number"],"stage":stage,
        "elapsed_reported_seconds":int(elapsed),"reported_error_codes":sorted(set(tokens)),
        "record_step_conclusion":record[0].get("conclusion"),
        "spec_sha256":None,"creative_attempt":None,"cause_status":"UNRESOLVED",
        "state":"CANDIDATE_ANALYSIS_REQUIRED"})
