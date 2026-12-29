#!/usr/bin/env python3
"""Read-only B31 queue preflight; never labels, cancels, merges or grants effect authority."""
import argparse
import base64
import json
import subprocess
import tempfile
from datetime import datetime
from pathlib import Path
from urllib.parse import urlencode

WORKFLOW = "lf-migration-merge-train.yml"
WORKFLOW_DIR = ".github/workflows"


def classify(run, prs, jobs, ancestry, target):
    """Ignore only a proven obsolete queued occurrence, never an active or unknown one."""
    if run.get("status") not in ("queued", "in_progress"):
        return "NOT_ACTIVE"
    if len(prs) != 1:
        return "WAIT_IDENTITY_UNRESOLVED"
    pr = prs[0]
    head, base = pr.get("head", {}), pr.get("base", {})
    repo = target["repository"]
    if (run.get("repository", {}).get("full_name") != repo
            or run.get("head_repository", {}).get("full_name") != repo
            or head.get("repo", {}).get("full_name") != repo
            or base.get("repo", {}).get("full_name") != repo
            or base.get("ref") != target["base"]
            or head.get("ref") != run.get("head_branch")
            or run.get("event") != "pull_request_target"
            or not run.get("head_sha") or not head.get("sha")):
        return "WAIT_IDENTITY_UNRESOLVED"
    if pr.get("number") == target["number"]:
        return "WAIT_OWN_TRAIN"
    try:
        created = datetime.fromisoformat(run["created_at"].replace("Z", "+00:00"))
        merged = datetime.fromisoformat(pr["merged_at"].replace("Z", "+00:00"))
        historical = created.tzinfo is not None and merged.tzinfo is not None and created <= merged
    except (KeyError, TypeError, AttributeError, ValueError):
        historical = False
    if (run["status"] == "queued" and run.get("updated_at") == run.get("created_at")
            and type(jobs) is int and jobs == 0 and pr.get("merged") is True
            and pr.get("state") == "closed" and pr.get("merge_commit_sha")
            and historical and ancestry in ("ahead", "identical")):
        return "IGNORE_HISTORICAL_MERGED_PR"
    return "WAIT_LIVE_OR_UNRESOLVED_TRAIN"


def api(path, paginate=False):
    cmd = ["gh", "api", "--method", "GET"]
    if paginate:
        cmd += ["--paginate", "--slurp"]
    return json.loads(subprocess.check_output(cmd + [path], text=True))


def merged_text(base, ours, theirs):
    """Three-way merge of one file; None when git reports a conflict."""
    with tempfile.TemporaryDirectory() as folder:
        paths = []
        for name, content in (("ours", ours), ("base", base), ("theirs", theirs)):
            path = Path(folder, name)
            path.write_bytes(content)
            paths.append(str(path))
        result = subprocess.run(["git", "merge-file", "-p", "-q", *paths], capture_output=True)
    if result.returncode < 0 or result.returncode > 127:
        raise ValueError("MERGE_FILE_FAILED")
    return result.stdout if result.returncode == 0 else None


def workflow_sync(repo, base_ref, head_sha, get=api):
    """Would the Train's own sync with main have to push a workflow it did not receive?

    The Train App has no `workflows` permission. GitHub accepts its sync commit when every
    workflow file equals the PR's or main's version, and rejects it when the merge mixes both.
    """
    root = "repos/" + repo
    main_sha = get(f"{root}/git/ref/heads/{base_ref}")["object"]["sha"]
    compare = get(f"{root}/compare/{main_sha}...{head_sha}")
    result = {"status": "OK", "main_sha": main_sha, "files": []}
    if compare["behind_by"] == 0:
        return result

    def tree(ref):
        rows = get(f"{root}/contents/{WORKFLOW_DIR}?ref={ref}")
        return {row["path"]: row["sha"] for row in rows if row["type"] == "file"}

    def blob(sha):
        return base64.b64decode(get(f"{root}/git/blobs/{sha}")["content"])

    base, ours, theirs = tree(compare["merge_base_commit"]["sha"]), tree(head_sha), tree(main_sha)
    for path in sorted(set(base) | set(ours) | set(theirs)):
        old, mine, main = base.get(path), ours.get(path), theirs.get(path)
        if mine == main or mine == old or main == old:
            continue  # the merge keeps a version that already exists in the PR or in main
        if mine and main:
            mine_text, main_text = blob(mine), blob(main)
            merged = merged_text(blob(old) if old else b"", mine_text, main_text)
            if merged is not None and merged in (mine_text, main_text):
                continue
        result["files"].append(path)
    if result["files"]:
        result["status"] = "AUTHOR_SYNC_REQUIRED"
        result["notice"] = (
            "El Train no podra sincronizar este PR: el PR y main cambiaron el mismo workflow ("
            + ", ".join(result["files"]) + ") y la App del Train no tiene permiso para subir la mezcla. "
            "Que hacer: integra main en tu rama con tu propia cuenta (git fetch origin main && "
            "git merge origin/main), sube el resultado, espera los checks en verde y vuelve a correr "
            "esta revision antes de poner ready-to-merge.")
    return result


def workflow_sync_or_unavailable(repo, base_ref, head_sha, get=api):
    """A failed lookup is reported but never stops a PR: the Train keeps its own control."""
    try:
        return workflow_sync(repo, base_ref, head_sha, get)
    except (OSError, ValueError, KeyError, TypeError, IndexError, subprocess.SubprocessError) as exc:
        return {"status": "UNAVAILABLE", "reason": type(exc).__name__, "files": []}


def preflight(repo, number, expected_head, get=api):
    root = "repos/" + repo
    target = get(f"{root}/pulls/{number}")
    if target.get("merged") is True:
        return {"decision": "ALREADY_MERGED", "merge_allowed": False, "runs": []}
    if (target.get("state") != "open" or target.get("draft") is not False
            or target.get("head", {}).get("sha") != expected_head
            or target.get("head", {}).get("repo", {}).get("full_name") != repo
            or target.get("base", {}).get("repo", {}).get("full_name") != repo):
        return {"decision": "BLOCK_TARGET_NOT_CURRENT", "merge_allowed": False, "runs": []}
    context = {"repository": repo, "number": number, "base": target["base"]["ref"]}
    sync = workflow_sync_or_unavailable(repo, context["base"], expected_head, get)
    rows = []
    for status in ("queued", "in_progress"):
        pages = get(f"{root}/actions/workflows/{WORKFLOW}/runs?status={status}&per_page=100", True)
        runs = [row for page in pages for row in page["workflow_runs"]]
        if len(runs) != pages[0]["total_count"] or len({row["id"] for row in runs}) != len(runs):
            return {"decision": "BLOCK_QUEUE_INCOMPLETE", "merge_allowed": False, "runs": rows}
        for run in runs:
            if run.get("status") != status:
                return {"decision": "BLOCK_QUEUE_CHANGED", "merge_allowed": False, "runs": rows}
            branch = run.get("head_branch")
            prs = []
            if branch and run.get("head_repository", {}).get("full_name") == repo:
                query = urlencode({"state": "all", "head": repo.split("/")[0]+":"+branch, "base": context["base"], "per_page": 100})
                candidates = [p for page in get(f"{root}/pulls?{query}", True) for p in page]
                bound = run.get("pull_requests") or []
                if bound:
                    numbers = {p["number"] for p in bound}
                    candidates = [p for p in candidates if p["number"] in numbers]
                if len(candidates) == 1:
                    prs = [get(f"{root}/pulls/{candidates[0]['number']}")]
            jobs, ancestry = None, None
            if len(prs) == 1 and prs[0].get("merged") is True and run.get("status") == "queued":
                jobs = get(f"{root}/actions/runs/{run['id']}/jobs?per_page=100")["total_count"]
                ancestor = run.get("head_sha")
                descendant = prs[0].get("head", {}).get("sha")
                if ancestor and descendant:
                    ancestry = get(f"{root}/compare/{ancestor}...{descendant}")["status"]
            decision = classify(run, prs, jobs, ancestry, context)
            rows.append({"run_id": run["id"], "pr": prs[0]["number"] if len(prs) == 1 else None,
                         "run_sha": run.get("head_sha"), "status": run["status"],
                         "job_count": jobs, "ancestry": ancestry, "decision": decision})
    if get(f"{root}/pulls/{number}").get("head", {}).get("sha") != expected_head:
        return {"decision": "BLOCK_TARGET_CHANGED", "merge_allowed": False, "runs": rows}
    blocked = any(row["decision"].startswith("WAIT_") for row in rows)
    if blocked:
        decision = "WAIT_TRAIN"
    elif sync["status"] == "AUTHOR_SYNC_REQUIRED":
        decision = "BLOCK_WORKFLOW_AUTHOR_SYNC_REQUIRED"
    else:
        decision = "PROCEED_TO_OTHER_REQUIRED_GATES"
    return {"decision": decision, "merge_allowed": False, "runs": rows, "workflow_sync": sync}


def self_test():
    from copy import deepcopy
    import uuid
    repo = "fixture/repo"
    sha, final = uuid.uuid4().hex + "a"*8, uuid.uuid4().hex + "b"*8
    target = {"repository": repo, "base": "main", "number": 2}
    repo_ref = {"full_name": repo}
    run = {"status": "queued", "event": "pull_request_target", "head_branch": "fixture/branch",
           "repository": repo_ref, "head_repository": repo_ref, "head_sha": sha,
           "created_at": "2026-01-01T00:00:00Z", "updated_at": "2026-01-01T00:00:00Z"}
    pr = {"number": 1, "state": "closed", "merged": True, "merged_at": "2026-01-01T01:00:00Z",
          "merge_commit_sha": final, "head": {"ref": "fixture/branch", "sha": final, "repo": repo_ref},
          "base": {"ref": "main", "repo": repo_ref}}
    cases = [
        (run, [pr], 0, "ahead", "IGNORE_HISTORICAL_MERGED_PR"),
        (run, [pr], 0, "identical", "IGNORE_HISTORICAL_MERGED_PR"),
        (run, [pr], 1, "ahead", "WAIT_LIVE_OR_UNRESOLVED_TRAIN"),
        (run, [pr], None, "ahead", "WAIT_LIVE_OR_UNRESOLVED_TRAIN"),
        (run, [pr], 0, "diverged", "WAIT_LIVE_OR_UNRESOLVED_TRAIN"),
        (dict(run, status="in_progress"), [pr], 0, "ahead", "WAIT_LIVE_OR_UNRESOLVED_TRAIN"),
        (dict(run, updated_at="2026-01-01T00:30:00Z"), [pr], 0, "ahead", "WAIT_LIVE_OR_UNRESOLVED_TRAIN"),
        (run, [dict(pr, merged=False, state="open")], 0, "ahead", "WAIT_LIVE_OR_UNRESOLVED_TRAIN"),
        (run, [dict(pr, merged_at="2025-01-01T00:00:00Z")], 0, "ahead", "WAIT_LIVE_OR_UNRESOLVED_TRAIN"),
        (run, [], 0, "ahead", "WAIT_IDENTITY_UNRESOLVED"),
        (run, [pr, deepcopy(pr)], 0, "ahead", "WAIT_IDENTITY_UNRESOLVED"),
        (run, [dict(pr, number=target["number"])], 0, "ahead", "WAIT_OWN_TRAIN"),
        (dict(run, head_branch="other"), [pr], 0, "ahead", "WAIT_IDENTITY_UNRESOLVED"),
    ]
    for r, p, j, a, expected in cases:
        assert classify(r, p, j, a, target) == expected, expected
    print(f"LF_TRAIN_QUEUE_B31_PASS {len(cases)}/{len(cases)}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--repo")
    parser.add_argument("--pr", type=int)
    parser.add_argument("--head")
    args = parser.parse_args()
    if args.self_test:
        self_test()
    elif args.repo and args.pr and args.head:
        try:
            report = preflight(args.repo, args.pr, args.head)
        except (OSError, ValueError, KeyError, TypeError, IndexError, subprocess.SubprocessError) as exc:
            report = {"decision": "BLOCK_READBACK_UNAVAILABLE", "merge_allowed": False, "reason": type(exc).__name__}
        print(json.dumps(report, sort_keys=True))
        raise SystemExit(0 if report["decision"] in ("PROCEED_TO_OTHER_REQUIRED_GATES", "ALREADY_MERGED") else 2)
    else:
        parser.error("--repo, --pr and --head are required")
