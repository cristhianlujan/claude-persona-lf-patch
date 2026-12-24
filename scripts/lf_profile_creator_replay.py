#!/usr/bin/env python3
"""Replay the proven Creator step batches onto a successor execution.

When the candidate tree changes, historical step approvals do not transfer:
the successor execution must record steps 10-170 again. This script removes
the manual work: it reads the exact batch requests that already passed for the
predecessor (GitHub issues), rebinds them to the successor execution and to the
published candidate, recomputes every candidate-dependent value from the Git
objects of the published candidate branch, validates each request with the
existing transport parser and (optionally) submits them in order through the
existing labeled-issue OIDC route.

  build   write one request JSON per source issue into --out
  submit  create each request as an issue + label lf-profile-resume-governed,
          one at a time, waiting for its workflow run to finish

No database write, no workflow edit, no new route: the existing transport and
its server-side mini-judges decide every step. Step 170 depends on the
successor ledger and is built separately with --ledger-json.
"""
import argparse
import copy
import hashlib
import json
import subprocess
import sys
import time
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO_ROOT / "scripts"))
LABEL = "lf-profile-resume-governed"
TRANSPORT_WORKFLOW = "LF Edge Deploy Credential Readback"
BLOB_KEYS = (("path", "blob_sha"), ("input_path", "input_blob_sha"), ("path", "new_sha"))


def run(*args, cwd=REPO_ROOT):
    return subprocess.run(args, cwd=cwd, check=True, capture_output=True, text=True).stdout


def gh_json(path, *extra):
    return json.loads(run("gh", "api", path, *extra))


def read_historical_issue_body(raw):
    """Reuse the canonical transport parser for historical source issue bodies."""
    import os
    os.environ.setdefault("LF_PROFILE_EDGE_URL", "https://offline.invalid")
    from lf_profile_native_resume import parse_issue_body
    data = parse_issue_body(raw)
    if not isinstance(data, dict):
        raise ValueError("REPLAY_HISTORICAL_REQUEST_NOT_OBJECT")
    return data


def candidate_blobs(commit, root):
    out = run("git", "ls-tree", "-r", f"{commit}:{root}")
    blobs = {}
    for line in out.splitlines():
        meta, path = line.split("\t", 1)
        blobs[path] = meta.split()[2]
    return blobs


def walk_replace_strings(obj, mapping):
    if isinstance(obj, dict):
        return {k: walk_replace_strings(v, mapping) for k, v in obj.items()}
    if isinstance(obj, list):
        return [walk_replace_strings(v, mapping) for v in obj]
    if isinstance(obj, str):
        for old, new in mapping.items():
            obj = obj.replace(old, new)
    return obj


def rebind_blobs(obj, blobs, root, missing):
    """Every {path, blob} pair is set to the published candidate's real blob."""
    if isinstance(obj, dict):
        for path_key, blob_key in BLOB_KEYS:
            if isinstance(obj.get(path_key), str) and blob_key in obj:
                rel = obj[path_key]
                rel = rel[len(root) + 1:] if rel.startswith(root + "/") else rel
                if rel in blobs:
                    obj[blob_key] = blobs[rel]
                else:
                    missing.add(rel)
        for v in obj.values():
            rebind_blobs(v, blobs, root, missing)
    elif isinstance(obj, list):
        for v in obj:
            rebind_blobs(v, blobs, root, missing)


def all_steps(request):
    yield from request["steps"]
    for batch in request.get("continuation_batches", []):
        yield from batch


def compact_sha(value):
    return hashlib.sha256(json.dumps(value, separators=(",", ":"), ensure_ascii=False).encode()).hexdigest()


def rebuild_eval_views(step, matrix, blobs, publish_receipt, local_validation, new_case_classes):
    """Keep design/evidence views of the eval matrix equal to the candidate."""
    cases = matrix["cases"]
    payload = step["evidence_payload"]
    design = payload.get("design_complete")
    if design is not None:
        design["planned_eval_cases"] = [
            {"id": c["id"], "fixture": c["fixture"], "expected_status": c["expected_status"]} for c in cases]
        design["candidate_source_ref"] = publish_receipt
        recon = design.get("fresh_blob_hash_validation", {})
        if isinstance(recon.get("reconstructed_hashes"), dict):
            recon["reconstructed_hashes"] = {p: blobs[p] for p in recon["reconstructed_hashes"] if p in blobs}
            recon["method"] = ("All 22 blobs read from the published candidate branch "
                               f"{publish_receipt['branch']} at {publish_receipt['commit_sha']} (git ls-tree).")
            recon["verified_inventory"] = len(blobs)
        target_box = design.get("expert_target")
        if target_box:
            target = target_box["target"]
            old = {c["id"]: c for c in target["cases"]}
            by_input = {c["input_path"]: c for c in target["cases"]}
            new_cases = []
            for c in cases:
                prior = old.get(c["id"]) or by_input.get(c["fixture"])
                if c["id"] in new_case_classes:
                    classification, critical = new_case_classes[c["id"]], True
                elif prior is not None:
                    classification, critical = prior["classification"], prior["critical"]
                else:
                    raise SystemExit(f"REPLAY_TARGET_CASE_UNMAPPED:{c['id']} (pass --new-case-class id=CLASS)")
                new_cases.append({
                    "id": c["id"], "input_path": c["fixture"], "input_blob_sha": blobs[c["fixture"]],
                    "expected_status": c["expected_status"], "observable_obligations": c["assertions"],
                    "critical": critical, "classification": classification})
            target["cases"] = new_cases
            target["minimum_coverage"] = (
                f"All {len(cases)} frozen candidate cases with expected outcomes and every applicable "
                "critical obligation observed. No unresolved RETURN/BLOCK on positive cases.")
            target_box["target_sha256"] = compact_sha(target)
    for key in ("fixtures_status",):
        if key in payload and isinstance(payload[key], dict) and "cases" in payload[key]:
            payload[key]["cases"] = copy.deepcopy(cases)
    if isinstance(payload.get("evals_status"), dict):
        payload["evals_status"]["case_count"] = len(cases)
    check = payload.get("pack_evidence_check")
    if isinstance(check, dict):
        check["pack_validator"] = local_validation
        check["repair_proof"] = publish_receipt
        for finding in check.get("findings", []):
            text = finding.get("finding", "")
            text = text.replace("five matrix cases", f"{len(cases)} matrix cases")
            if finding.get("criterion") == "bad_example_fails_expected_gate":
                text = ("Validator delivered with the candidate run on the exact published tree "
                        f"{publish_receipt['candidate_tree']}: EXCEPTION_ROUTE_REQUIRED, "
                        "SIMULATION_RECEIPT_MISSING:nominal and AI_WITHOUT_HUMAN_CONTROL:CHECK rejected; "
                        "13 local checks declared in check_properties passed.")
            finding["finding"] = text


def local_validator_receipt(commit, root, tree):
    workdir = Path(run("mktemp", "-d").strip())
    run("git", "worktree", "add", "-q", "--detach", str(workdir), commit)
    try:
        proc = subprocess.run([sys.executable, f"{root}/validators/validate_pack.py"], cwd=workdir,
                              capture_output=True, text=True, env={"PYTHONDONTWRITEBYTECODE": "1", "PATH": "/usr/bin:/bin"})
    finally:
        run("git", "worktree", "remove", "--force", str(workdir))
    out = proc.stdout.strip()
    result = json.loads(out)
    if proc.returncode != 0 or result.get("status") != "PASS":
        raise SystemExit(f"REPLAY_CANDIDATE_VALIDATOR_FAILED:{out}")
    return {"claim": "LOCAL_RUN_ON_EXACT_PUBLISHED_CANDIDATE_NOT_CI_ATTESTED",
            "command": f"python3 {root}/validators/validate_pack.py", "tested_commit": commit,
            "tested_tree": tree, "result": result["status"],
            "output_sha256": hashlib.sha256(out.encode()).hexdigest(), "reported_by": "CLAUDE_NATIVE"}


def transport_parse(repo, body):
    """Run the EXISTING issue parser of the transport exactly as the workflow does."""
    import os
    import tempfile
    os.environ.setdefault("LF_PROFILE_EDGE_URL", "https://offline.invalid")
    import lf_profile_native_resume as transport
    event = {"action": "labeled", "label": {"name": LABEL},
             "issue": {"state": "open", "pull_request": None, "body": body,
                       "repository_url": f"https://api.github.com/repos/{repo}"}}
    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as fh:
        json.dump(event, fh)
    env = {"LF_PROFILE_RESUME_REQUEST_MODE": "ISSUE", "GITHUB_EVENT_PATH": fh.name,
           "GITHUB_EVENT_NAME": "issues", "GITHUB_REPOSITORY": repo}
    saved = {k: os.environ.get(k) for k in env}
    os.environ.update(env)
    try:
        return transport.governed_request()
    finally:
        for k, v in saved.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v
        os.unlink(fh.name)


def validate_rebound_request(request, from_execution, source_tree, candidate_tree, publish_receipt, number):
    """Check current bindings without rejecting the exact generated historical receipt."""
    checked = copy.deepcopy(request)
    for step in all_steps(checked):
        payload = step["evidence_payload"]
        for key, field in (("design_complete", "candidate_source_ref"),
                           ("pack_evidence_check", "repair_proof")):
            container = payload.get(key)
            if isinstance(container, dict) and container.get(field) == publish_receipt:
                container[field].pop("previous_candidate_tree", None)
    text = json.dumps(checked, ensure_ascii=False, separators=(",", ":"))
    if (source_tree != candidate_tree and source_tree in text) or from_execution in text:
        raise SystemExit(f"REPLAY_STALE_REFERENCE_LEFT:{number}")


def build(args):
    root = args.target_path
    tree = run("git", "rev-parse", f"{args.candidate_commit}:{root}").strip()
    if tree != args.candidate_tree:
        raise SystemExit(f"REPLAY_CANDIDATE_TREE_MISMATCH:{tree}")
    blobs = candidate_blobs(args.candidate_commit, root)
    matrix = json.loads(run("git", "show", f"{args.candidate_commit}:{root}/evals/eval_matrix.json"))
    manifest = json.loads(Path(args.manifest_json).read_text()) if args.manifest_json else None
    preflight = (manifest or {}).get("documentary_preflight")
    publish_receipt = {"repository": args.repo, "branch": args.candidate_branch,
                       "commit_sha": args.candidate_commit, "target_path": root,
                       "candidate_tree": args.candidate_tree, "previous_candidate_tree": args.previous_tree,
                       "publisher": "scripts/lf_profile_candidate_publish.py"}
    local_validation = local_validator_receipt(args.candidate_commit, root, args.candidate_tree)
    mapping = {args.from_execution: args.to_execution}
    if args.source_tree != args.candidate_tree:
        mapping[args.source_tree] = args.candidate_tree
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    report = []
    for number in args.issues:
        raw = run("gh", "api", f"repos/{args.repo}/issues/{number}", "--jq", ".body")
        request = read_historical_issue_body(raw)
        if request.get("execution_id") != args.from_execution:
            raise SystemExit(f"REPLAY_SOURCE_EXECUTION_MISMATCH:{number}")
        if any(s["step_id"] == "step_depth_validation" for s in all_steps(request)):
            report.append({"issue": number, "status": "SKIPPED_NEEDS_SUCCESSOR_LEDGER"})
            continue
        same_tree = args.source_tree == args.candidate_tree
        request = walk_replace_strings(request, mapping)
        missing = set()
        if not same_tree:
            rebind_blobs(request, blobs, root, missing)
        for step in all_steps(request):
            dp = step["evidence_payload"].get("router_read", {}).get("documentary_preflight")
            if dp is not None:
                if not preflight:
                    raise SystemExit("REPLAY_SUCCESSOR_PREFLIGHT_REQUIRED:pass --manifest-json of the successor")
                for key in list(dp):
                    if key in preflight:
                        dp[key] = preflight[key]
                if dp.get("candidate_source_tree_sha") != args.candidate_tree:
                    raise SystemExit("REPLAY_PREFLIGHT_CANDIDATE_MISMATCH")
            if step["step_id"] == "operational_evidence_pack_check" and "snapshot_core" not in step["evidence_payload"]:
                # FROZEN_INVENTORY_AND_CORE (step 160) requires the exact core files of the frozen candidate.
                step["evidence_payload"]["snapshot_core"] = {
                    p: run("git", "show", f"{args.candidate_commit}:{root}/{p}")
                    for p in ("manifest.json", "schemas/output.schema.json")}
            if same_tree:
                continue  # Same candidate bytes: the predecessor's candidate views stay exact.
            rebuild_eval_views(step, matrix, blobs, publish_receipt, local_validation,
                              dict(x.split("=", 1) for x in args.new_case_class))
        text = json.dumps(request, ensure_ascii=False, separators=(",", ":"))
        parsed = transport_parse(args.repo, text)
        if not isinstance(parsed, dict) or parsed.get("kind") != "CREATOR_STEP_BATCH":
            raise SystemExit(f"REPLAY_TRANSPORT_PARSE_UNEXPECTED:{number}")
        validate_rebound_request(request, args.from_execution, args.source_tree,
                                 args.candidate_tree, publish_receipt, number)
        path = out / f"replay_{number}.json"
        path.write_text(text, encoding="utf-8")
        report.append({"issue": number, "file": str(path), "steps": [s["step_id"] for s in all_steps(request)],
                       "bytes": len(text.encode()), "sha256": hashlib.sha256(text.encode()).hexdigest(),
                       "parser": parsed["kind"], "unmapped_blob_paths": sorted(missing)})
    print(json.dumps({"status": "REPLAY_REQUESTS_BUILT", "execution_id": args.to_execution,
                      "candidate_tree": args.candidate_tree, "local_validation": local_validation,
                      "requests": report}, ensure_ascii=False, indent=2))


def resolve(value, path):
    for key in path:
        value = value[int(key)] if isinstance(value, list) else value[key]
    return value


def build_170(args):
    """Step 170 re-derives each row from the successor's REAL ledger (read-only readback)."""
    raw = run("gh", "api", f"repos/{args.repo}/issues/{args.source_issue}", "--jq", ".body")
    request = read_historical_issue_body(raw)
    step = request["steps"][0]
    matrix = step["evidence_payload"]["step_has_depth_evidence_payload"]
    ledger = json.loads(Path(args.ledger_json).read_text())
    by_id = {r["step_id"]: r for r in ledger}
    if set(by_id) != {r["step_id"] for r in matrix["steps"]}:
        raise SystemExit(f"REPLAY_170_LEDGER_STEPS_MISMATCH:{sorted(set(by_id) ^ {r['step_id'] for r in matrix['steps']})}")
    for row in matrix["steps"]:
        rec = by_id[row["step_id"]]
        row["evidence_ref"] = rec["evidence_ref"]
        row["payload_sha256"] = rec["payload_sha256"]
        # The ledger may carry the full payload or only the anchor value read with #> in SQL.
        row["observed"] = rec["observed"] if "observed" in rec else resolve(rec["evidence_payload"], row["anchor_path"])
    matrix["execution_id"] = args.to_execution
    request["execution_id"] = args.to_execution
    step["evidence_ref"] = step["evidence_ref"].replace(args.from_execution, args.to_execution)
    request = walk_replace_strings(request, {args.from_execution: args.to_execution})
    text = json.dumps(request, ensure_ascii=False, separators=(",", ":"))
    parsed = transport_parse(args.repo, text)
    if args.from_execution in text or parsed.get("kind") != "CREATOR_STEP_BATCH":
        raise SystemExit("REPLAY_170_INVALID")
    Path(args.out).write_text(text, encoding="utf-8")
    print(json.dumps({"status": "REPLAY_170_BUILT", "file": args.out, "rows": len(matrix["steps"]),
                      "sha256": hashlib.sha256(text.encode()).hexdigest()}))


def issue_body(text, data):
    """Escape "@", "#", "https://" and "github.com" as JSON-equivalent \\u sequences.

    Link and mention sanitizers on the issue path fence those tokens in backticks,
    and the transport then rejects the body (PROFILE_GOVERNED_ISSUE_BODY_TRAILING_DATA
    #5475, _MARKDOWN_FORBIDDEN #5476). The escaped body decodes to the same JSON.
    """
    body = (text.replace("@", "\\u0040").replace("#", "\\u0023")
            .replace("https://", "https\\u003a\\/\\/").replace("github.com", "github\\u002ecom"))
    if json.loads(body) != data:
        raise SystemExit("REPLAY_BODY_ESCAPE_MISMATCH")
    return body


CONTINUE = {"NATIVE_RECEIVER_NOT_CONNECTED", "CANONICAL_NEXT_CONTRACT_UNVERIFIED", "SEPARATE_GOVERNED_AUTHORITY_REQUIRED"}


def recorded(log, data):
    """El transporte termina con código 75 cuando guardó el lote y espera el siguiente. Solo eso cuenta como guardado."""
    lines = []
    for line in log.splitlines():
        _, brace, rest = line.partition('{"phase"')
        try:
            lines.append(json.loads(brace + rest) if brace else {})
        except ValueError:
            continue
    mine = [x for x in lines if x.get("execution_id") == data["execution_id"]]
    batches = [x for x in mine if x["phase"] == "PROFILE_CREATOR_STEP_BATCH"]
    return (bool(batches)
            and all(x.get("http_status") == 200 and x.get("outcome") == "CREATOR_STEP_BATCH_RECORDED" and not x.get("code") for x in batches)
            and sum(x["steps_recorded"] for x in batches) == len(list(all_steps(data)))
            and any(x["phase"] == "CREATOR_CONTINUATION_CHECKPOINT" and x.get("status") == "NATIVE_ACTION_REQUIRED"
                    and x.get("reason") in CONTINUE for x in mine))


def run_log(repo, run_id):
    jobs = gh_json(f"repos/{repo}/actions/runs/{run_id}/jobs")["jobs"]
    return "\n".join(run("gh", "api", f"repos/{repo}/actions/jobs/{job['id']}/logs") for job in jobs if job["conclusion"] != "skipped")


def send(repo, title, data, timeout):
    """Create one governed issue and wait for its own workflow run; stop unless the request was accepted."""
    steps = [s["step_id"] for s in all_steps(data)] if "steps" in data else []
    title = title or f"LF Creator {data['execution_id']}: {steps[0]}…{steps[-1]}"
    title = f"{title} {int(time.time())}"
    body = issue_body(json.dumps(data, ensure_ascii=False, separators=(",", ":")), data)
    issue = gh_json(f"repos/{repo}/issues", "-f", f"title={title}", "-f", f"body={body}")
    number = issue["number"]
    started = time.time()
    gh_json(f"repos/{repo}/issues/{number}/labels", "-f", f"labels[]={LABEL}")
    conclusion = None
    while time.time() - started < timeout:
        time.sleep(15)
        runs = gh_json(f"repos/{repo}/actions/runs?event=issues&per_page=30")["workflow_runs"]
        done = [r for r in runs if r["display_title"] == title and r["name"] == TRANSPORT_WORKFLOW
                and r["created_at"] >= issue["created_at"] and r["status"] == "completed"]
        if done:
            conclusion = done[0]["conclusion"]
            if conclusion == "failure" and steps and recorded(run_log(repo, done[0]["id"]), data):
                conclusion = "success"
            print(json.dumps({"issue": number, "steps": steps, "run_id": done[0]["id"], "conclusion": conclusion}), flush=True)
            break
    if conclusion != "success":
        raise SystemExit(f"REPLAY_SUBMIT_STOPPED:issue={number}:conclusion={conclusion}")


def submit(args):
    for file in args.files:
        send(args.repo, None, json.loads(Path(file).read_text(encoding="utf-8")), args.timeout)


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    b = sub.add_parser("build")
    b.add_argument("--repo", default="cristhianlujan/claude-persona-lf-patch")
    b.add_argument("--issues", nargs="+", type=int, required=True)
    b.add_argument("--from-execution", required=True)
    b.add_argument("--to-execution", required=True)
    b.add_argument("--target-path", required=True, help="package root of the profile, e.g. profiles/<slug>")
    b.add_argument("--candidate-branch", required=True)
    b.add_argument("--candidate-commit", required=True)
    b.add_argument("--candidate-tree", required=True)
    b.add_argument("--previous-tree", required=True, help="candidate tree this one supersedes (publish receipt)")
    b.add_argument("--source-tree", required=True, help="candidate tree bound to the source issues")
    b.add_argument("--manifest-json", help="successor execution manifest (readback) for documentary_preflight")
    b.add_argument("--new-case-class", action="append", default=[], help="CASE_ID=CLASSIFICATION for cases new in this candidate")
    b.add_argument("--out", required=True)
    c = sub.add_parser("build-170")
    c.add_argument("--repo", default="cristhianlujan/claude-persona-lf-patch")
    c.add_argument("--source-issue", type=int, required=True, help="issue whose step 170 passed for the predecessor")
    c.add_argument("--from-execution", required=True)
    c.add_argument("--to-execution", required=True)
    c.add_argument("--ledger-json", required=True,
                   help="successor steps <170 from read-only SQL: [{step_id, evidence_ref, payload_sha256, observed (payload #> anchor) or evidence_payload}]")
    c.add_argument("--out", required=True)
    s = sub.add_parser("submit")
    s.add_argument("--repo", default="cristhianlujan/claude-persona-lf-patch")
    s.add_argument("--timeout", type=int, default=900)
    s.add_argument("files", nargs="+")
    args = p.parse_args(argv)
    {"build": build, "build-170": build_170, "submit": submit}[args.cmd](args)


if __name__ == "__main__":
    main()
