"""Bind discovery to the existing native workflow checkout. No authority grant."""
import json
import re

RESERVED = {"discovery_snapshot", "discovery_runner_binding", "discovery_git_receipt"}

def prepare_discovery_batch(request, env, repo, discover):
    steps = request["steps"]
    if any(RESERVED.intersection(s["evidence_payload"]) for s in steps):
        raise ValueError("SKILL_DISCOVERY_ASSERTION_INJECTION")
    wanted = [s for s in steps if "discovery_request" in s["evidence_payload"]]
    if not wanted:
        return None
    if len(wanted) != 1 or wanted[0]["step_id"] != "repo_inventory_full" or len(steps) != 1:
        raise ValueError("SKILL_DISCOVERY_STEP_SCOPE_INVALID")
    spec = wanted[0]["evidence_payload"]["discovery_request"]
    if not isinstance(spec, dict) or set(spec) != {"capabilities"}:
        raise ValueError("SKILL_DISCOVERY_REQUEST_INVALID")
    rev, run = env.get("GITHUB_SHA", ""), env.get("GITHUB_RUN_ID", "")
    if not re.fullmatch(r"[a-f0-9]{40}", rev) or env.get("GITHUB_WORKFLOW_SHA") != rev or not re.fullmatch(r"[1-9][0-9]{4,19}", run):
        raise ValueError("SKILL_DISCOVERY_RUN_BINDING_INVALID")
    packet = discover(repo, rev, spec["capabilities"])
    if packet.get("revision") != rev or packet.get("capabilities") != spec["capabilities"]:
        raise ValueError("SKILL_DISCOVERY_PRODUCER_DRIFT")
    receipt = {"execution_id": request["execution_id"], "child_execution_id": request["child_execution_id"],
               "workflow_sha": rev, "run_id": run, "git_packet": packet}
    if len(json.dumps(receipt, ensure_ascii=False, separators=(",", ":")).encode("utf-8")) > 44000:
        raise ValueError("SKILL_DISCOVERY_WIRE_LIMIT")
    return receipt
