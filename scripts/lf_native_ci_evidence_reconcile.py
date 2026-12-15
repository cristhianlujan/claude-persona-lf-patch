#!/usr/bin/env python3
"""Candidate wiring for existing main-only native OIDC carrier.

Reuses the exact terminal CI reader and Harness consumer. The only Edge
operation is the existing stage_context readback: neither CI fixtures nor a
caller-supplied execution ID constitute authority to anchor or adjudicate.
No archive download, credential output, new RPC or private asset handling.
"""
import json
import os
from pathlib import Path
import re
import runpy
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
SHA = re.compile(r"[a-f0-9]{40}")
EXEC = re.compile(r"[A-Za-z0-9:._-]{3,200}")
STEP = re.compile(r"[a-z][a-z0-9_]{1,80}")
KEYS = {"pr_number", "merge_sha", "run_id", "job_name", "step_id", "event", "output_code"}
MARKER = "LF_HARNESS_RECORDER_RECEIPT="


def require(ok, code):
    if not ok:
        raise ValueError(code)


def reconcile(request, execution_id, *, repository, trusted_head, api, read_log,
              receipt_reader, receipt_consumer, stage_read):
    require(isinstance(request, dict) and set(request) == KEYS
            and type(request["pr_number"]) is int and request["pr_number"] > 0
            and type(request["run_id"]) is int and request["run_id"] > 0
            and isinstance(request["merge_sha"], str) and SHA.fullmatch(request["merge_sha"])
            and isinstance(request["job_name"], str) and 0 < len(request["job_name"]) <= 200
            and isinstance(request["step_id"], str) and STEP.fullmatch(request["step_id"])
            and request["event"] in ("ADMIT", "ENTER", "PRODUCE", "RESUME", "RETRY", "COMPLETE")
            and isinstance(request["output_code"], str) and 0 < len(request["output_code"]) <= 120
            and isinstance(execution_id, str) and EXEC.fullmatch(execution_id),
            "NATIVE_CI_RECONCILIATION_REQUEST_INVALID")
    root = "repos/" + repository
    pr = api(f"{root}/pulls/{request['pr_number']}")
    source = pr.get("head", {}).get("sha")
    require(pr.get("number") == request["pr_number"] and pr.get("merged") is True
            and pr.get("base", {}).get("ref") == "main"
            and pr.get("head", {}).get("repo", {}).get("full_name") == repository
            and pr.get("merge_commit_sha") == request["merge_sha"]
            and isinstance(source, str) and SHA.fullmatch(source),
            "NATIVE_CI_MERGED_PR_IDENTITY_MISMATCH")
    ancestry = api(f"{root}/compare/{request['merge_sha']}...{trusted_head}")
    require(ancestry.get("status") in ("identical", "ahead")
            and ancestry.get("merge_base_commit", {}).get("sha") == request["merge_sha"],
            "NATIVE_CI_MERGE_NOT_ANCESTOR_OF_CARRIER")
    run = api(f"{root}/actions/runs/{request['run_id']}")
    require(run.get("head_sha") == source and run.get("status") == "completed"
            and run.get("conclusion") == "success",
            "NATIVE_CI_TERMINAL_RUN_NOT_VERIFIED")
    receipt = receipt_reader(api, read_log, repository=repository,
        run_id=request["run_id"], head_sha=source, job_name=request["job_name"],
        marker=MARKER)
    consumed = receipt_consumer(receipt, repository=repository, head_sha=source,
        run_id=request["run_id"], job_name=request["job_name"], marker=MARKER)
    payload = receipt["payload"]
    require(receipt["source"] == "TERMINAL_JOB_LOG" and receipt["artifact"] is None
            and payload.get("head_sha") == source and payload.get("run_id") == request["run_id"]
            and payload.get("run_attempt") == receipt["run_attempt"]
            and consumed.get("state") == "ISOLATED_CI_RECEIPT_VERIFIED"
            and consumed.get("effect_authority") is False
            and consumed.get("native_execution_attested") is False,
            "NATIVE_CI_SOURCE_SCOPE_INVALID")
    # Read the existing server-owned declaration, never send CI results as facts.
    stage = stage_read(execution_id, request["step_id"], request["event"])
    ctx = stage.get("result") or {}
    b = (ctx.get("harness") or {}).get("producer_binding") or {}
    outputs = b.get("normative_outputs")
    matched = [x for x in outputs if isinstance(x, dict)
               and x.get("output_code") == request["output_code"]] if isinstance(outputs, list) else []
    require(stage.get("outcome") == "OK" and stage.get("effect_authority") is False
            and ctx.get("execution_id") == execution_id
            and b.get("state") == "DECLARATION_VERIFIED" and len(matched) == 1
            and matched[0].get("resolver_id") == "LF_GITHUB_SOURCE_READBACK_V1"
            and (matched[0].get("material_source") or {}).get("mode") == "VERIFIED_LEDGER_READBACK",
            "NATIVE_CI_COMPETENT_PRODUCER_DECLARATION_UNAVAILABLE")
    return {"schema_version": "LF_NATIVE_CI_EVIDENCE_RECONCILIATION_V1",
            "state": "CI_READBACK_RECONCILED_WITH_DECLARED_PRODUCER",
            "source_head_sha": source, "merge_sha": request["merge_sha"],
            "execution_id": execution_id, "step_id": request["step_id"],
            "ci_receipt": consumed, "fixture_only": True,
            "ledger_anchor": False, "independent_assurance_attested": False,
            "effect_authority": False,
            "next_action": "RESOLVE_CANONICAL_LEDGER_AND_INDEPENDENT_REVIEW_DISPATCH"}


def main():
    require(os.environ.get("GITHUB_REF") == "refs/heads/main"
            and os.environ.get("GITHUB_EVENT_NAME") == "workflow_dispatch",
            "NATIVE_CI_RECONCILIATION_MAIN_ONLY")
    repo = os.environ["GITHUB_REPOSITORY"]
    trusted_head = os.environ["GITHUB_SHA"]
    require(re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repo)
            and SHA.fullmatch(trusted_head), "NATIVE_CI_CARRIER_IDENTITY_INVALID")
    request = json.loads(os.environ["LF_NATIVE_CI_REQUEST_JSON"])
    m = runpy.run_path(str(ROOT / "scripts/lf_profile_native_resume.py"),
                       run_name="native_ci_reconciliation")
    assets = ROOT / "sandbox/lf_contract_gate_test/transversal_assets"
    sys.path[:0] = [str(assets / "sandbox_construction"), str(assets / "capability_selector")]
    from native_evaluation_consumer import consume_ci_specialized_receipt

    def api(path, *args):
        return json.loads(subprocess.check_output(["gh", "api", path, *args],
                                                  text=True, timeout=60))

    def read_log(job_id):
        return subprocess.check_output(["gh", "api", f"repos/{repo}/actions/jobs/{job_id}/logs"],
                                       text=True, timeout=60)

    def stage_read(execution_id, step_id, event):
        status, result = m["call_json"](m["EDGE_URL"],
            {"action": "harness_lifecycle_v1", "op": "stage_context",
             "execution_id": execution_id, "step_id": step_id, "event": event},
            {"authorization": "Bearer " + m["oidc"]()})
        require(status == 200 and isinstance(result, dict), "NATIVE_CI_EDGE_READBACK_REJECTED")
        return result

    result = reconcile(request, os.environ["LF_NATIVE_CI_EXECUTION_ID"],
        repository=repo, trusted_head=trusted_head, api=api, read_log=read_log,
        receipt_reader=m["github_actions_read_receipt"],
        receipt_consumer=consume_ci_specialized_receipt, stage_read=stage_read)
    print(json.dumps(result, sort_keys=True, ensure_ascii=False))


if __name__ == "__main__":
    main()
