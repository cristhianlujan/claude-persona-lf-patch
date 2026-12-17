#!/usr/bin/env python3
"""Publish a profile candidate as versioned files on a GitHub branch.

Every candidate the Profile Creator freezes, and every candidate the Updater
measures, must exist as real files in Git, never only as a computed tree hash.
Later repairs start from that branch, so nobody has to reconstruct a candidate
from diffs, fixtures or a chat.

  publish: copy --candidate-dir to profiles/<slug> on a branch from the exact
           base (default origin/main), commit, push, print the receipt.
  repair:  same, but start from an already published candidate branch
           (--from-branch); the new commit records the previous tree.
  verify:  check that a published ref really carries the declared tree.

The receipt (JSON) is what the ledger records as candidate_source_ref:
  {repository, branch, commit_sha, target_path, candidate_tree, base_ref,
   previous_candidate_tree}
No database, OIDC, runtime or promotion effect. Pushing a candidate branch
does not publish the profile on main.
"""
import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

SHA40 = re.compile(r"^[0-9a-f]{40}$")
SLUG = re.compile(r"^[a-z0-9][a-z0-9_]{1,63}$")


def git(repo, *args, check=True):
    out = subprocess.run(["git", "-C", str(repo), *args], capture_output=True, text=True)
    if check and out.returncode != 0:
        raise SystemExit(json.dumps({"status": "BLOCKED", "code": "GIT_FAILED",
                                     "command": ["git", *args], "stderr": out.stderr.strip()[-400:]}))
    return out.stdout.strip()


def tree_of(repo, ref, path):
    return git(repo, "rev-parse", f"{ref}:{path}", check=False)


def branch_name(slug, tree):
    return f"lf/candidate/{slug.replace('_', '-')}-{tree[:12]}"


def publish(args):
    repo = Path(args.repo).resolve()
    if not SLUG.fullmatch(args.slug):
        return {"status": "BLOCKED", "code": "CANDIDATE_SLUG_INVALID"}
    src = Path(args.candidate_dir).resolve()
    if not src.is_dir() or not any(src.rglob("*")):
        return {"status": "BLOCKED", "code": "CANDIDATE_DIR_EMPTY"}
    target = f"profiles/{args.slug}"
    remote = args.remote
    base_ref = args.from_branch or args.base
    git(repo, "fetch", "-q", "--depth=50", remote, base_ref.split("/", 1)[1] if base_ref.startswith(remote + "/") else base_ref)
    base_commit = git(repo, "rev-parse", "FETCH_HEAD")
    previous = tree_of(repo, base_commit, target) if args.from_branch else None
    with tempfile.TemporaryDirectory() as tmp:
        wt = Path(tmp) / "wt"
        git(repo, "worktree", "add", "-q", "--detach", str(wt), base_commit)
        try:
            dest = wt / target
            if dest.exists():
                shutil.rmtree(dest)
            shutil.copytree(src, dest, ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
            git(wt, "add", "-A", target)
            tree = git(wt, "rev-parse", git(wt, "write-tree") + ":" + target)
            if previous and tree == previous:
                return {"status": "BLOCKED", "code": "CANDIDATE_UNCHANGED", "candidate_tree": tree}
            branch = branch_name(args.slug, tree)
            msg = [f"LF candidate {args.slug}: tree {tree}"]
            if previous:
                msg.append(f"Repairs previous candidate tree {previous} ({args.from_branch}).")
            if args.reason:
                msg.append(args.reason)
            git(wt, "-c", "user.name=lf-profile-candidate", "-c", "user.email=noreply@anthropic.com",
                "commit", "-q", "--allow-empty", "-m", "\n\n".join(msg))
            commit = git(wt, "rev-parse", "HEAD")
            if not args.no_push:
                git(wt, "-c", "push.negotiate=true", "push", "-q", remote, f"HEAD:refs/heads/{branch}")
        finally:
            git(repo, "worktree", "remove", "--force", str(wt), check=False)
    receipt = {
        "status": "CANDIDATE_PUBLISHED" if not args.no_push else "CANDIDATE_COMMITTED_LOCAL_ONLY",
        "repository": args.repository, "branch": branch, "commit_sha": commit,
        "target_path": target, "candidate_tree": tree, "base_ref": base_ref,
        "base_commit": base_commit, "previous_candidate_tree": previous,
    }
    return receipt


def verify(args):
    repo = Path(args.repo).resolve()
    if not SHA40.fullmatch(args.tree or ""):
        return {"status": "BLOCKED", "code": "CANDIDATE_TREE_INVALID"}
    git(repo, "fetch", "-q", "--depth=5", args.remote, args.branch)
    observed = tree_of(repo, "FETCH_HEAD", args.target_path)
    ok = observed == args.tree
    return {"status": "CANDIDATE_REF_VERIFIED" if ok else "BLOCKED",
            "code": None if ok else "CANDIDATE_REF_TREE_MISMATCH",
            "branch": args.branch, "commit_sha": git(repo, "rev-parse", "FETCH_HEAD"),
            "expected_tree": args.tree, "observed_tree": observed}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--repo", default=".")
    ap.add_argument("--remote", default="origin")
    ap.add_argument("--repository", default="cristhianlujan/claude-persona-lf-patch")
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("publish")
    p.add_argument("--slug", required=True)
    p.add_argument("--candidate-dir", required=True)
    p.add_argument("--base", default="main")
    p.add_argument("--from-branch", help="published candidate branch to repair")
    p.add_argument("--reason", default="")
    p.add_argument("--no-push", action="store_true")
    v = sub.add_parser("verify")
    v.add_argument("--branch", required=True)
    v.add_argument("--target-path", required=True)
    v.add_argument("--tree", required=True)
    args = ap.parse_args(argv)
    result = publish(args) if args.cmd == "publish" else verify(args)
    print(json.dumps(result, ensure_ascii=False, sort_keys=True))
    return 0 if result["status"] in ("CANDIDATE_PUBLISHED", "CANDIDATE_COMMITTED_LOCAL_ONLY", "CANDIDATE_REF_VERIFIED") else 2


if __name__ == "__main__":
    sys.exit(main())
