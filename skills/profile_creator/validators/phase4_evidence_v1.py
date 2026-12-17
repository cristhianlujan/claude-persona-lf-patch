#!/usr/bin/env python3
"""Local Creator phase-4 evidence preparation, not an authority or a judge.

Source bytes are bound to the exact published candidate Git tree. Native
observations are immutable local checkpoints, not independent attestations.
No DB mutation, candidate execution, semantic verdict or automatic submission.
"""
import argparse
import hashlib
import json
import os
import re
import subprocess
import tempfile
import time
import uuid
from pathlib import Path, PurePosixPath

from validate_candidate_depth import git_blob_sha, meaningful, validate_candidate

GATES = {"compatibility", "rubric", "rule_trace"}
MAX_FILES = 5
MAX_CHARS = 12000


def digest(value):
    return hashlib.sha256(json.dumps(value, ensure_ascii=False, sort_keys=True,
        separators=(",", ":")).encode("utf-8")).hexdigest()


def read_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def sha40(value):
    return isinstance(value, str) and re.fullmatch(r"[0-9a-f]{40}", value)


def git(repo, *args):
    result = subprocess.run(["git", "-C", str(repo), *args],
                            capture_output=True, check=False)
    if result.returncode:
        raise ValueError("PHASE4_GIT_UNAVAILABLE:" + args[0])
    return result.stdout


def valid_path(value):
    return (isinstance(value, str) and bool(value) and
        not PurePosixPath(value).is_absolute() and
        PurePosixPath(value).as_posix() == value and
        all(p not in {".", "..", ".git"} for p in PurePosixPath(value).parts) and
        not any(c in value for c in "\\:\0\r\n"))


def snapshot_storage(args):
    explicit = getattr(args, "snapshot_dir", None)
    return Path(explicit) if explicit else Path(git(Path(args.repo_root), "rev-parse", "--absolute-git-dir").decode().strip()) / "lf-creator-index"


def design_identity(args, design):
    src = design.get("candidate_source_ref")
    if not isinstance(src, dict):
        raise ValueError("PHASE4_PUBLISHED_SOURCE_REQUIRED")
    commit, tree, root = (src.get(k) for k in ("commit_sha", "candidate_tree", "target_path"))
    if (not sha40(commit) or not sha40(tree) or design.get("candidate_tree") != tree
            or not isinstance(root, str) or not re.fullmatch(r"profiles/[a-z0-9][a-z0-9_]{0,79}", root)
            or design.get("package_root") != root
            or not isinstance(src.get("repository"), str)
            or not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", src["repository"])
            or not isinstance(src.get("branch"), str) or not src["branch"]
            or not re.fullmatch(r"EXEC-[A-Za-z0-9_-]{10,123}", args.execution_id)):
        raise ValueError("PHASE4_SOURCE_BINDING_INVALID")
    expected = {}
    for row in design.get("files", []):
        if (not isinstance(row, dict) or not valid_path(row.get("path"))
                or not sha40(row.get("blob_sha")) or row["path"] in expected):
            raise ValueError("PHASE4_DESIGN_INVENTORY_INVALID")
        expected[row["path"]] = row["blob_sha"]
    if not expected:
        raise ValueError("PHASE4_INVENTORY_MISMATCH")
    return {"operation_code": "CREACION_PERFIL_LF", "execution_id": args.execution_id,
        "repository": src["repository"], "branch": src["branch"], "commit_sha": commit,
        "candidate_tree": tree, "target_path": root, "design_sha256": digest(design)}, expected


def ensure_exact_commit(repo, repository, commit):
    # Recover missing objects via the existing configured Git remote only.
    # A present exact commit needs no fetch; never use moving main.
    if subprocess.run(["git", "-C", str(repo), "cat-file", "-e", commit + "^{commit}"],
                      capture_output=True).returncode == 0:
        return
    remote = git(repo, "remote", "get-url", "origin").decode().strip()
    allowed = {f"https://github.com/{repository}", f"https://github.com/{repository}.git",
               f"git@github.com:{repository}", f"git@github.com:{repository}.git",
               f"ssh://git@github.com/{repository}", f"ssh://git@github.com/{repository}.git"}
    if remote not in allowed:
        raise ValueError("CREATOR_SNAPSHOT_REMOTE_REPOSITORY_MISMATCH")
    git(repo, "fetch", "--no-tags", "--depth=1", "origin", commit)
    if git(repo, "rev-parse", "--verify", "FETCH_HEAD").decode().strip() != commit:
        raise ValueError("CREATOR_SNAPSHOT_EXACT_FETCH_MISMATCH")


def tree_inventory(repo, tree, paths=None):
    if not sha40(tree):
        raise ValueError("CREATOR_SNAPSHOT_TREE_INVALID")
    entries = {}
    pathspecs = ["--", *paths] if paths is not None else []
    for item in git(repo, "--literal-pathspecs", "ls-tree", "-r", "-z", tree, *pathspecs).decode("utf-8").split("\0"):
        if not item:
            continue
        meta, name = item.split("\t", 1)
        mode, kind, oid = meta.split()
        if (kind != "blob" or mode not in {"100644", "100755"}
                or not valid_path(name) or not sha40(oid) or name in entries):
            raise ValueError("CREATOR_SNAPSHOT_UNSAFE_GIT_ENTRY:" + name)
        entries[name] = oid
    return entries


class GitSourceFiles:
    """Index-backed read-only source. Git's object database is the only disk cache.
    Decoded blobs are cached by hash inside this invocation; no copied pack.
    """
    def __init__(self, repo, entries, binding):
        self.repo, self.entries, self.binding = Path(repo), dict(entries), binding
        self.values_by_oid = {}
        self.git_blob_reads = 0
        self.cache_hits = 0

    def __contains__(self, path):
        return path in self.entries

    def __iter__(self):
        return iter(self.entries)

    def __len__(self):
        return len(self.entries)

    def get(self, path, default=None):
        return self[path] if path in self.entries else default

    def __getitem__(self, path):
        self.prefetch([path])
        return self.values_by_oid[self.entries[path]]

    def prefetch(self, paths):
        unique = []
        for path in paths:
            if path not in self.entries:
                raise ValueError("CREATOR_SNAPSHOT_UNKNOWN_PATH:" + str(path))
            oid = self.entries[path]
            if oid in self.values_by_oid:
                self.cache_hits += 1
            elif oid not in unique:
                unique.append(oid)
        if not unique:
            return
        ensure_exact_commit(self.repo, self.binding["repository"], self.binding["commit_sha"])
        for i in range(0, len(unique), MAX_FILES):
            batch = unique[i:i + MAX_FILES]
            got = subprocess.run(["git", "-C", str(self.repo), "cat-file", "--batch"],
                input=("".join(oid + "\n" for oid in batch)).encode("ascii"),
                capture_output=True, check=False)
            if got.returncode:
                raise ValueError("CREATOR_SNAPSHOT_GIT_BLOB_RECOVERY_FAILED")
            raw, at = got.stdout, 0
            for oid in batch:
                end = raw.find(b"\n", at)
                header = raw[at:end].split() if end >= at else []
                if len(header) != 3 or header[0] != oid.encode("ascii") or header[1] != b"blob" or not header[2].isdigit():
                    raise ValueError("CREATOR_SNAPSHOT_GIT_BLOB_HEADER_MISMATCH:" + oid)
                count = int(header[2])
                stop = end + 1 + count
                if stop >= len(raw) or raw[stop:stop+1] != b"\n":
                    raise ValueError("CREATOR_SNAPSHOT_GIT_BLOB_TRUNCATED:" + oid)
                content = raw[end+1:stop].decode("utf-8")
                if git_blob_sha(content) != oid:
                    raise ValueError("CREATOR_SNAPSHOT_GIT_BLOB_MISMATCH:" + oid)
                self.values_by_oid[oid] = content
                self.git_blob_reads += 1
                at = stop + 1
            if at != len(raw):
                raise ValueError("CREATOR_SNAPSHOT_GIT_BLOB_EXTRA_BYTES")

    def materialize(self):
        self.prefetch(self.entries)
        return {p: self.values_by_oid[oid] for p, oid in self.entries.items()}

    def stats(self):
        return {"unique_blobs_read": self.git_blob_reads, "decoded_cache_hits": self.cache_hits,
                "inventory_count": len(self.entries), "storage": "GIT_OBJECT_DATABASE_ONLY"}


def materialized_pack(args, pack, entries, *, original_required=False):
    files = pack["files"]
    actual = files.materialize() if isinstance(files, GitSourceFiles) else files
    if not original_required:
        return {"files": actual}
    # The original envelope is required only for explicit whole-pack validation.
    # It is not copied into the index and is never fabricated from Git files.
    candidate = getattr(args, "candidate", None)
    if not candidate or not Path(candidate).is_file():
        raise ValueError("CREATOR_SNAPSHOT_ORIGINAL_OUTER_ARTIFACT_REQUIRED_FOR_FULL_LOCAL_VALIDATOR")
    original = read_json(candidate)
    if not isinstance(original, dict) or original.get("files") != actual:
        raise ValueError("CREATOR_SNAPSHOT_ORIGINAL_ARTIFACT_MISMATCH")
    return original


def baseline_source(args):
    """One immutable metadata index for documentary steps 40/50/60."""
    if not sha40(args.baseline_commit) or not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", args.repository or ""):
        raise ValueError("CREATOR_BASELINE_EXACT_COMMIT_REQUIRED")
    if not re.fullmatch(r"EXEC-[A-Za-z0-9_-]{10,123}", args.execution_id):
        raise ValueError("PHASE4_EXECUTION_INVALID")
    repo = Path(args.repo_root)
    commit = args.baseline_commit
    location = snapshot_storage(args) / args.execution_id / (commit + ".baseline-index-v2.json")
    if location.is_file():
        saved = read_json(location)
        if not isinstance(saved, dict) or set(saved) != {"repository", "commit_sha", "root_tree", "entries", "index_sha256"}:
            raise ValueError("CREATOR_BASELINE_INDEX_INVALID")
        raw = {k: v for k, v in saved.items() if k != "index_sha256"}
        if digest(raw) != saved["index_sha256"] or raw["repository"] != args.repository or raw["commit_sha"] != commit or not sha40(raw["root_tree"]) or not isinstance(raw["entries"], dict):
            raise ValueError("CREATOR_BASELINE_INDEX_MISMATCH")
        return raw
    ensure_exact_commit(repo, args.repository, commit)
    tree = git(repo, "rev-parse", "--verify", commit + "^{tree}").decode().strip()
    # Full repository inventory is metadata, never content. Symlinks and
    # submodules are recorded but cannot be selected as text source.
    entries = {}
    for item in git(repo, "ls-tree", "-r", "-z", tree).decode("utf-8").split("\0"):
        if not item:
            continue
        meta, path = item.split("\t", 1)
        mode, kind, oid = meta.split()
        if not valid_path(path) or not sha40(oid) or path in entries:
            raise ValueError("CREATOR_BASELINE_INVENTORY_INVALID")
        entries[path] = {"mode": mode, "type": kind, "sha": oid}
    raw = {"repository": args.repository, "commit_sha": commit, "root_tree": tree, "entries": entries}
    immutable_json(location, {**raw, "index_sha256": digest(raw)})
    return raw


def baseline_request(args):
    policy = source_policy().get(args.step)
    if not policy or policy["execution_order"] not in {40, 50, 60}:
        raise ValueError("CREATOR_BASELINE_STEP_INVALID")
    base = baseline_source(args)
    step = args.step
    allowed = {"repo_matrix_read": "gobernanza/repositorios/matriz_repos_lf.yaml",
               "contract_read": "gobernanza/contratos/contrato_perfil_lf.yaml"}
    result = {"status": "BASELINE_SOURCE_READY", "step_id": step,
              "repository": base["repository"], "commit_sha": base["commit_sha"],
              "root_tree": base["root_tree"], "index_sha256": digest(base),
              "inventory_count": len(base["entries"]), "authority": "NONE"}
    if step in allowed:
        path = allowed[step]
        row = base["entries"].get(path)
        if not row or row["type"] != "blob" or row["mode"] not in {"100644", "100755"}:
            raise ValueError("CREATOR_BASELINE_DOCUMENT_MISSING:" + path)
        source = GitSourceFiles(args.repo_root, {path: row["sha"]},
                               {"repository": base["repository"], "commit_sha": base["commit_sha"]})
        result["selected"] = {"path": path, "blob_sha": row["sha"], "content": source[path],
            "source_ref": "github://" + base["repository"] + "@" + base["commit_sha"] + "/" + path}
    else:
        # The local full metadata index is kept outside the model context.
        # Return only the authorized root/target subset, never all source bytes.
        root = args.target_path
        if not valid_path(root):
            raise ValueError("CREATOR_BASELINE_TARGET_PATH_REQUIRED")
        subset = [{"path": p[len(root)+1:], **row} for p, row in sorted(base["entries"].items())
                  if p.startswith(root + "/")]
        result.update({"target_path": root, "target_inventory": subset, "tree_truncated": False,
                       "current_main_sha": base["commit_sha"]})
    return result


def source_policy():
    data = read_json(Path(__file__).resolve().parents[1] / "contracts/source_snapshot_policy_v1.json")
    if data.get("schema_version") != "LF_CREATOR_SOURCE_SNAPSHOT_POLICY_V1" or data.get("operation_code") != "CREACION_PERFIL_LF":
        raise ValueError("CREATOR_SNAPSHOT_POLICY_INVALID")
    steps = data.get("steps")
    if not isinstance(steps, list) or len(steps) != 24 or len({s["step_id"] for s in steps}) != len(steps):
        raise ValueError("CREATOR_SNAPSHOT_POLICY_INVALID")
    return {s["step_id"]: s for s in steps}


def snapshot_context(binding, step):
    policy = source_policy().get(step)
    if not policy:
        raise ValueError("CREATOR_SNAPSHOT_STEP_UNSUPPORTED")
    return {"schema_version": "LF_CREATOR_STEP_SOURCE_V1", "step_id": step,
        "execution_id": binding["execution_id"], "repository": binding["repository"],
        "target_path": binding["target_path"], "candidate_tree": binding["candidate_tree"],
        "commit_sha": binding["commit_sha"], "mode": policy["mode"]}


def source_for_step(args, pack, entries, binding):
    """Prepare exact source selection for the next live step, not a semantic PASS."""
    step = args.step
    policy = source_policy().get(step)
    if not policy:
        raise ValueError("CREATOR_SNAPSHOT_STEP_UNSUPPORTED")
    # Metadata only: all files are discoverable for every candidate step.
    # The evaluator, not a path allowlist, determines necessary context.
    return {"status": "STEP_SOURCE_READY", "source_context": snapshot_context(binding, step),
            "policy": policy, "inventory_count": len(entries), "source_inventory": [
                {"path": p, "blob_sha": sha} for p, sha in sorted(entries.items())],
            "semantic_verdict": "NOT_ESTABLISHED"}


def bind_step_source(args, pack, entries, binding):
    """Create evidence from actual local selections, not caller trust flags."""
    if not args.evidence or not args.step:
        raise ValueError("CREATOR_SNAPSHOT_STEP_AND_EVIDENCE_REQUIRED")
    policy = source_policy().get(args.step)
    if not policy:
        raise ValueError("CREATOR_SNAPSHOT_STEP_UNSUPPORTED")
    evidence = read_json(args.evidence)
    if not isinstance(evidence, dict) or "snapshot_source" in evidence or "snapshot_core" in evidence:
        raise ValueError("CREATOR_SNAPSHOT_STEP_EVIDENCE_INVALID")
    mode = policy["mode"]
    context = snapshot_context(binding, args.step)
    if mode == "FROZEN_INVENTORY_AND_CORE":
        paths = ["manifest.json", "schemas/output.schema.json"]
        if isinstance(pack["files"], GitSourceFiles):
            pack["files"].prefetch(paths)
        evidence["snapshot_core"] = {p: pack["files"][p] for p in paths}
    elif mode == "SNAPSHOT_NATIVE_SELECT":
        # Optional provenance for selections; do not introduce a new required
        # semantic evidence shape or require arbitrary folders to be read.
        refs = {}
        for file in getattr(args, "selections", None) or []:
            selection = read_json(file)
            if not isinstance(selection, dict) or selection.get("status") != "SNAPSHOT_SOURCE_SELECTED" or selection.get("source_context") != context or selection.get("snapshot", {}).get("snapshot_sha256") != args.snapshot_receipt["snapshot_sha256"]:
                raise ValueError("CREATOR_SNAPSHOT_STEP_SELECTION_STALE")
            rows = selection.get("selected")
            if not isinstance(rows, list) or not rows or len(rows) > MAX_FILES:
                raise ValueError("CREATOR_SNAPSHOT_STEP_SELECTION_INVALID")
            for row in rows:
                if not isinstance(row, dict):
                    raise ValueError("CREATOR_SNAPSHOT_STEP_SELECTION_INVALID")
                p = row.get("path")
                if p not in entries or row.get("blob_sha") != entries[p]:
                    raise ValueError("CREATOR_SNAPSHOT_STEP_BLOB_MISMATCH:" + str(p))
                if "content" in row:
                    if row["content"] != pack["files"][p]:
                        raise ValueError("CREATOR_SNAPSHOT_STEP_CONTENT_MISMATCH:" + p)
                else:
                    anchor = {k: row[k] for k in ("path", "line_start", "line_end")}
                    if excerpt(pack["files"], entries, anchor) != row:
                        raise ValueError("CREATOR_SNAPSHOT_STEP_EXCERPT_MISMATCH:" + p)
                refs[p] = entries[p]
        if refs:
            context["source_refs"] = [{"path": p, "blob_sha": sha} for p, sha in sorted(refs.items())]
        evidence["snapshot_source"] = context
    else:
        raise ValueError("CREATOR_SNAPSHOT_STEP_MODE_USES_CANONICAL_EXISTING_PRODUCER")
    if len(json.dumps(evidence, ensure_ascii=False)) > 42000:
        raise ValueError("CREATOR_SNAPSHOT_EXISTING_TRANSPORT_CAPACITY_EXCEEDED")
    return {"status": "SNAPSHOT_STEP_EVIDENCE_PREPARED", "step_id": args.step,
            "evidence_payload": evidence, "source_context": context,
            "semantic_verdict": "NOT_ESTABLISHED"}


def snapshot_delta(args, pack, entries, binding):
    """Compute the exact changed paths and preserve both immutable versions."""
    if not args.previous_design:
        raise ValueError("CREATOR_SNAPSHOT_PREVIOUS_DESIGN_REQUIRED")
    previous = read_json(args.previous_design)
    previous = previous.get("design_complete", previous)
    src = previous.get("candidate_source_ref", {})
    if (src.get("repository") != binding["repository"] or src.get("target_path") != binding["target_path"]
            or previous.get("candidate_tree") != src.get("candidate_tree")
            or not sha40(src.get("commit_sha")) or not sha40(src.get("candidate_tree"))):
        raise ValueError("CREATOR_SNAPSHOT_PREVIOUS_SOURCE_MISMATCH")
    prior = {}
    for row in previous.get("files", []):
        if not isinstance(row, dict) or not valid_path(row.get("path")) or not sha40(row.get("blob_sha")) or row["path"] in prior:
            raise ValueError("CREATOR_SNAPSHOT_PREVIOUS_INVENTORY_INVALID")
        prior[row["path"]] = row["blob_sha"]
    if not prior:
        raise ValueError("CREATOR_SNAPSHOT_PREVIOUS_INVENTORY_EMPTY")
    # Validate the old immutable source against Git metadata (no old blobs).
    repo = Path(args.repo_root)
    ensure_exact_commit(repo, binding["repository"], src["commit_sha"])
    if git(repo, "rev-parse", "--verify", src["commit_sha"] + ":" + src["target_path"]).decode().strip() != src["candidate_tree"]:
        raise ValueError("CREATOR_SNAPSHOT_PREVIOUS_TREE_MISMATCH")
    actual = {}
    for raw in git(repo, "ls-tree", "-r", "-z", "--full-tree", src["commit_sha"], "--", src["target_path"]).decode("utf-8").split("\0"):
        if not raw:
            continue
        meta, path = raw.split("\t", 1)
        mode, kind, sha = meta.split()
        p = path.removeprefix(src["target_path"] + "/")
        if kind != "blob" or mode not in {"100644", "100755"} or not valid_path(p) or p in actual:
            raise ValueError("CREATOR_SNAPSHOT_PREVIOUS_INVENTORY_INVALID")
        actual[p] = sha
    if actual != prior:
        raise ValueError("CREATOR_SNAPSHOT_PREVIOUS_INVENTORY_MISMATCH")
    return source_change_receipt(args, prior, src, entries, binding)


def source_change_receipt(args, prior, src, entries, binding):
    changes = [{"path": p, "change": "ADDED" if p not in prior else "DELETED" if p not in entries else "MODIFIED",
                "before_blob_sha": prior.get(p), "after_blob_sha": entries.get(p)}
               for p in sorted(set(prior) | set(entries)) if prior.get(p) != entries.get(p)]
    changed = bool(changes) or src["candidate_tree"] != binding["candidate_tree"] or src["commit_sha"] != binding["commit_sha"]
    if changed and src["candidate_tree"] == binding["candidate_tree"] and changes:
        raise ValueError("CREATOR_SNAPSHOT_INCONSISTENT_TREE")
    # Report factual changes only. The existing governed flow and original
    # evaluators decide what evidence is required for the new revision.
    return {"status": "SNAPSHOT_NEW_REVISION_REQUIRES_GOVERNED_REBIND" if changed else "SNAPSHOT_ALREADY_CURRENT",
            "previous": {"commit_sha": src["commit_sha"], "candidate_tree": src["candidate_tree"]},
            "snapshot": args.snapshot_receipt, "changes": changes,
            "unchanged_files": sum(prior.get(p) == sha for p, sha in entries.items()),
            "governed_revalidation_from": "canonical_design" if changed else None,
            "historical_approvals_transfer": False,
            "next_action": "REQUEST_EXISTING_GOVERNED_REBIND_OR_SUCCESSOR" if changed else "CONTINUE_CANONICAL_CURSOR",
            "authority": "NONE"}


def snapshot_path(args, design):
    if not re.fullmatch(r"EXEC-[A-Za-z0-9_-]{10,123}", args.execution_id):
        raise ValueError("PHASE4_EXECUTION_INVALID")
    return snapshot_storage(args) / args.execution_id / (digest(design) + ".index-v2.json")


def load_source(args):
    """Use a compact immutable index; resolve only requested Git blobs."""
    design = read_json(args.design)
    if not isinstance(design, dict):
        raise ValueError("PHASE4_DESIGN_INVALID")
    design = design.get("design_complete", design)
    if not isinstance(design, dict):
        raise ValueError("PHASE4_DESIGN_INVALID")
    binding, expected = design_identity(args, design)
    path = snapshot_path(args, design)
    payload = {"schema_version": "LF_CREATOR_SOURCE_INDEX_V2", "binding": binding,
               "entries": expected}
    sealed = {**payload, "snapshot_sha256": digest(payload)}
    if not path.is_file():
        repo = Path(args.repo_root)
        ensure_exact_commit(repo, binding["repository"], binding["commit_sha"])
        if git(repo, "rev-parse", "--verify",
               binding["commit_sha"] + ":" + binding["target_path"]).decode().strip() != binding["candidate_tree"]:
            raise ValueError("PHASE4_GIT_TREE_MISMATCH")
        if tree_inventory(repo, binding["candidate_tree"]) != expected:
            raise ValueError("PHASE4_INVENTORY_MISMATCH")
        immutable_json(path, sealed)
        args.snapshot_mode = "SEALED_GIT_INDEX"
    else:
        args.snapshot_mode = "REUSED_GIT_INDEX"
    if read_json(path) != sealed:
        raise ValueError("CREATOR_SNAPSHOT_INDEX_MISMATCH")
    files = GitSourceFiles(args.repo_root, expected, binding)
    pack = {"files": files}
    args.snapshot_receipt = {"schema_version": sealed["schema_version"], "snapshot_ref": str(path),
        "snapshot_sha256": sealed["snapshot_sha256"], "source_mode": args.snapshot_mode,
        "file_count": len(expected), "binding": binding, "authority": "NONE"}
    args.snapshot_design = design
    previous_tree = design["candidate_source_ref"].get("previous_candidate_tree")
    if sha40(previous_tree) and previous_tree != binding["candidate_tree"]:
        delta_path = path.with_name(path.stem + ".refresh.json")
        if not delta_path.is_file():
            # The repaired commit may have been fetched shallowly. Recover the
            # exact predecessor commit from the publisher base_commit when known.
            previous_commit = design["candidate_source_ref"].get("base_commit")
            if sha40(previous_commit):
                ensure_exact_commit(Path(args.repo_root), binding["repository"], previous_commit)
            prior = tree_inventory(Path(args.repo_root), previous_tree)
            if not prior:
                raise ValueError("CREATOR_SNAPSHOT_PREDECESSOR_TREE_EMPTY")
            result = source_change_receipt(args, prior, {"candidate_tree": previous_tree, "commit_sha": None}, expected, binding)
            result["previous_source_proof"] = "EXACT_GIT_TREE_FROM_PUBLISHER"
            immutable_json(delta_path, {"delta": result, "sha256": digest(result)})
        record = read_json(delta_path)
        if (not isinstance(record, dict) or digest(record.get("delta")) != record.get("sha256")
                or record["delta"].get("previous", {}).get("candidate_tree") != previous_tree
                or record["delta"].get("snapshot", {}).get("snapshot_sha256") != sealed["snapshot_sha256"]):
            raise ValueError("CREATOR_SNAPSHOT_REFRESH_RECEIPT_MISMATCH")
        args.snapshot_receipt["source_refresh"] = {k: v for k, v in record["delta"].items() if k != "snapshot"}
    elif previous_tree and previous_tree != binding["candidate_tree"]:
        args.snapshot_receipt["source_refresh"] = {"status": "EXACT_PREDECESSOR_DESIGN_REQUIRED",
            "next_action": "REFRESH_WITH_EXACT_PRIOR_DESIGN", "historical_approvals_transfer": False}
    return pack, expected, binding


def snapshot_selection(args, pack, entries):
    """Return one bounded transport page; any file and unlimited pages are allowed."""
    if bool(args.paths) == bool(args.anchors):
        raise ValueError("CREATOR_SNAPSHOT_SELECT_PATHS_OR_ANCHORS_REQUIRED")
    files = pack["files"]
    if args.paths:
        if len(args.paths) > MAX_FILES or len(set(args.paths)) != len(args.paths):
            raise ValueError("CREATOR_SNAPSHOT_SELECTION_BOUNDS")
        selected = []
        if isinstance(files, GitSourceFiles):
            files.prefetch(args.paths)
        for name in args.paths:
            if name not in entries:
                raise ValueError("CREATOR_SNAPSHOT_UNKNOWN_PATH:" + name)
            selected.append({"path": name, "blob_sha": entries[name], "content": files[name]})
    else:
        anchors = read_json(args.anchors)
        if not isinstance(anchors, list) or not anchors or len(anchors) > MAX_FILES:
            raise ValueError("CREATOR_SNAPSHOT_SELECTION_BOUNDS")
        if isinstance(files, GitSourceFiles):
            files.prefetch([item["path"] for item in anchors if isinstance(item, dict) and "path" in item])
        selected = [excerpt(files, entries, item) for item in anchors]
    if len(json.dumps(selected, ensure_ascii=False)) > MAX_CHARS:
        raise ValueError("CREATOR_SNAPSHOT_CONTEXT_CAPACITY_USE_EXACT_LINE_ANCHORS")
    result = {"status": "SNAPSHOT_SOURCE_SELECTED", "snapshot": args.snapshot_receipt, "selected": selected,
              "source_read_stats": files.stats() if isinstance(files, GitSourceFiles) else {}}
    step = getattr(args, "step", None)
    if step:
        result["source_context"] = snapshot_context(args.snapshot_receipt["binding"], step)
    return result


def preservation_evidence(args, entries, binding, design=None):
    """Check coverage of a frozen knowledge inventory in the normal Creator preflight."""
    design = args.snapshot_design if design is None else design
    receipt = design.get("knowledge_preservation")
    if receipt is None and design.get("construction_mode") != "RECONSTRUCTION":
        return None
    if not isinstance(receipt, dict) or receipt.get("schema_version") != "LF_PROFILE_KNOWLEDGE_PRESERVATION_V1":
        raise ValueError("KNOWLEDGE_PRESERVATION_REQUIRED")

    # The existing design identity binds the receipt to the exact execution,
    # source and frozen design, not just a reusable candidate tree.
    exact_binding, exact_entries = design_identity(args, design)
    if exact_binding != binding or exact_entries != entries:
        raise ValueError("KNOWLEDGE_DESIGN_BINDING_MISMATCH")
    source = design["candidate_source_ref"].get("base_commit")
    inventory = receipt.get("inventory")
    dispositions = receipt.get("dispositions")
    if (not sha40(source) or receipt.get("source_revision") != source
            or not isinstance(inventory, list) or not inventory
            or not isinstance(dispositions, list)
            or receipt.get("inventory_sha256") != digest(inventory)):
        raise ValueError("KNOWLEDGE_INVENTORY_BINDING_INVALID")

    repo = Path(args.repo_root)
    ensure_exact_commit(repo, binding["repository"], source)
    if subprocess.run(["git", "-C", str(repo), "merge-base", "--is-ancestor",
                       source, binding["commit_sha"]], capture_output=True).returncode != 0:
        raise ValueError("KNOWLEDGE_SOURCE_NOT_IN_CANDIDATE_LINEAGE")
    profiles = git(repo, "rev-parse", "--verify", source + ":profiles").decode().strip()
    paths = [item.get("path") for item in inventory if isinstance(item, dict)]
    if len(paths) != len(inventory) or any(not valid_path(path) for path in paths):
        raise ValueError("KNOWLEDGE_SOURCE_PATH_INVALID")
    origin_entries = tree_inventory(repo, profiles, sorted(set(paths)))
    texts = GitSourceFiles(repo, origin_entries, {
        "repository": binding["repository"], "commit_sha": source
    })

    known = {}
    anchors = set()
    for item in inventory:
        if not isinstance(item, dict):
            raise ValueError("KNOWLEDGE_ITEM_INVALID")
        key = item.get("id")
        path = item.get("path")
        start, end = item.get("line_start"), item.get("line_end")
        if (not meaningful(key, 1) or key in known or not valid_path(path)
                or path not in origin_entries or origin_entries[path] != item.get("blob_sha")
                or type(start) is not int or type(end) is not int or not 1 <= start <= end
                or (path, start, end) in anchors
                or not meaningful(item.get("category"), 1)
                or item.get("quality") not in ("VERIFIED", "UNDETERMINED", "DEFECTIVE")):
            raise ValueError("KNOWLEDGE_ITEM_BINDING_INVALID")
        observed = excerpt(texts, origin_entries, {"path": path, "line_start": start, "line_end": end})
        if hashlib.sha256(observed["observed"].encode("utf-8")).hexdigest() != item.get("excerpt_sha256"):
            raise ValueError("KNOWLEDGE_SOURCE_ANCHOR_MISMATCH:" + key)
        known[key] = item
        anchors.add((path, start, end))

    seen = set()
    external = []
    historical = set()
    substitutions = {}
    for decision in dispositions:
        if not isinstance(decision, dict):
            raise ValueError("KNOWLEDGE_DISPOSITION_INVALID")
        key = decision.get("id")
        if not isinstance(key, str) or key not in known or key in seen:
            raise ValueError("KNOWLEDGE_DISPOSITION_ID_INVALID")
        seen.add(key)
        destination = decision.get("destination")
        if (not isinstance(destination, dict) or not meaningful(decision.get("reason"), 12)
                or not meaningful(decision.get("evidence_ref"), 6)):
            raise ValueError("KNOWLEDGE_DISPOSITION_EVIDENCE_REQUIRED:" + key)
        kind, ref = destination.get("kind"), destination.get("ref")
        if kind == "HISTORICAL_ONLY":
            # Verified knowledge cannot be parked as history without either a
            # verifiable substitute (another covered item) or a justified
            # inapplicability; otherwise it would silently disappear.
            if known[key]["quality"] == "VERIFIED":
                substitute = destination.get("superseded_by")
                if isinstance(substitute, str) and substitute != key and substitute in known:
                    substitutions[key] = substitute
                elif not meaningful(destination.get("inapplicability"), 24):
                    raise ValueError("KNOWLEDGE_HISTORICAL_ONLY_UNJUSTIFIED:" + key)
            historical.add(key)
            continue
        if known[key]["quality"] != "VERIFIED":
            raise ValueError("KNOWLEDGE_QUALITY_UNATTESTED:" + key)
        if kind == "PROFILE":
            if not valid_path(ref) or ref not in entries or entries[ref] != destination.get("blob_sha"):
                raise ValueError("KNOWLEDGE_CANDIDATE_DESTINATION_UNBOUND:" + key)
        elif kind in ("SKILL", "CAPABILITY", "NUCLEO", "SANDBOX", "EVALUATOR", "EKB") and meaningful(ref, 6):
            external.append(key)
        else:
            raise ValueError("KNOWLEDGE_DESTINATION_INVALID:" + key)

    missing = sorted(known.keys() - seen)
    if missing:
        raise ValueError("KNOWLEDGE_COVERAGE_INCOMPLETE:" + ",".join(missing[:10]))
    for key, substitute in sorted(substitutions.items()):
        if substitute in historical:
            raise ValueError("KNOWLEDGE_SUBSTITUTE_NOT_PRESERVED:" + key)
    return {"schema_version": "LF_PROFILE_KNOWLEDGE_PRESERVATION_READBACK_V1",
            "status": "STRUCTURAL_COVERAGE_VERIFIED", "source_revision": source,
            "binding": binding.copy(),
            "candidate_tree": binding["candidate_tree"], "inventory_sha256": receipt["inventory_sha256"],
            "dispositions_sha256": digest(dispositions), "identified": len(known), "covered": len(seen),
            "external_destinations_to_review": sorted(external), "authority": "NONE",
            "semantic_preservation_verified": False}


def deterministic(pack, entries, binding):
    blocking, warnings = validate_candidate(pack)
    # Phase 4 enforces the manifest locally even before the independently
    # governed shared-validator PR is published.
    files = pack.get("files", {})
    try:
        manifest_data = json.loads(files.get("manifest.json", ""))
        declared = manifest_data.get("required_files")
        if not isinstance(declared, list) or any(not isinstance(name, str) or not name.strip() for name in declared):
            blocking.append("PHASE4_MANIFEST_REQUIRED_FILES_INVALID")
        else:
            if len(set(declared)) != len(declared):
                blocking.append("PHASE4_MANIFEST_REQUIRED_FILES_DUPLICATE")
            for name in sorted(set(declared)):
                if not isinstance(files.get(name), str) or not files[name].strip():
                    blocking.append("PHASE4_MANIFEST_REQUIRED_FILE_NOT_MATERIALIZED:" + name)
    except (ValueError, TypeError, AttributeError):
        blocking.append("PHASE4_MANIFEST_REQUIRED_FILES_INVALID")
    if blocking:
        return {"status": "RETURN_TO_WORKER_FOR_SELF_REPAIR", "binding": binding,
                "blocking_codes": blocking, "warnings": warnings}
    manifest = json.loads(pack["files"]["manifest.json"])
    schema = json.loads(pack["files"]["schemas/output.schema.json"])
    declared = manifest["required_files"]
    inventory = [{"path": path, "blob_sha": oid,
        "sha256": hashlib.sha256(pack["files"][path].encode("utf-8")).hexdigest()}
        for path, oid in sorted(entries.items())]
    common = {"candidate_tree": binding["candidate_tree"],
              "commit_sha": binding["commit_sha"], "inventory_sha256": digest(inventory),
              "manifest_content": pack["files"]["manifest.json"], "profile_pack_id": manifest["profile_pack_id"]}
    return {"status": "DETERMINISTIC_EVIDENCE_PREPARED", "binding": binding,
        "blocking_codes": [], "warnings": warnings, "inventory": inventory,
        "evidence": {
            "completeness": {"output_completeness": {**common,
                "required_files": len(declared), "present_files": len(entries),
                "required_files_complete": True, "required_output_fields": schema["required"],
                "schema_content": pack["files"]["schemas/output.schema.json"]}},
            "manifest": {"manifest_present": {**common,
                "sha256": hashlib.sha256(pack["files"]["manifest.json"].encode("utf-8")).hexdigest(),
                "profile_pack_id": manifest["profile_pack_id"], "file_count": len(entries),
                "runtime": manifest["runtime"], "automatic_impact": manifest["automatic_impact"]}}},
        "semantic_review": "NOT_ESTABLISHED", "server_gate_verdict": "NOT_REQUESTED"}


def prepare_request(args, pack, entries, binding):
    """Prepare only one deterministic next gate for the existing direct grant.

    The server, not the local checkpoint, validates currentness and authority.
    Never dispatch, create a child, or write from this producer.
    """
    if not args.cursor or not args.ledger:
        raise ValueError("PHASE4_CURSOR_AND_LEDGER_REQUIRED")
    cursor = read_json(args.cursor)
    ledger = read_json(args.ledger)
    gate = cursor.get("next_step") if isinstance(cursor, dict) else None
    if (not isinstance(cursor, dict)
            or cursor.get("schema_version") != "LF_PROFILE_CREATION_CONTINUATION_CHECKPOINT_V1"
            or cursor.get("operation_code") != binding["operation_code"]
            or cursor.get("execution_id") != binding["execution_id"]
            or cursor.get("child_execution_id") != binding["execution_id"]
            or cursor.get("status") != "CONTINUATION_REQUIRED_NOT_COMPLETE"
            or cursor.get("continuation_disposition") != "CONTINUE"
            or cursor.get("http_status") != 200
            or cursor.get("ledger_readback_required") is not False
            or cursor.get("child_completed") is not False
            or cursor.get("request_schema_version") != "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1"
            or gate not in {"completeness", "manifest"}):
        raise ValueError("PHASE4_CURSOR_NOT_DETERMINISTIC_DIRECT_GATE")
    if not isinstance(ledger, list) or not ledger:
        raise ValueError("PHASE4_LEDGER_REQUIRED")
    rows = {}
    for row in ledger:
        if (not isinstance(row, dict) or row.get("execution_id") != binding["execution_id"]
                or not isinstance(row.get("step_id"), str) or row["step_id"] in rows):
            raise ValueError("PHASE4_LEDGER_IDENTITY_OR_DUPLICATE")
        rows[row["step_id"]] = row
    required = ["canonical_design", "operational_evidence_pack_check", "step_depth_validation",
                "pack_internal_depth_validation", "examples_depth_validation", "evals_depth_validation",
                "judge_depth_validation", "schema_depth_validation", "output_modes_validation",
                "blocking_overrides_validation"]
    if gate == "manifest":
        required.extend(["completeness", "compatibility", "rubric", "sandbox"])
    for step in required:
        if rows.get(step, {}).get("status") != "STEP_CLEAN_PASS":
            raise ValueError("PHASE4_PREDECESSOR_NOT_CLEAN:" + step)
    if rows.get(gate, {}).get("status") == "STEP_CLEAN_PASS":
        raise ValueError("PHASE4_CURSOR_STALE_ALREADY_RECORDED")
    receipt = rows["canonical_design"].get("evidence_payload", {})
    if not isinstance(receipt, dict) or digest(receipt.get("design_complete")) != binding["design_sha256"]:
        raise ValueError("PHASE4_LEDGER_DESIGN_MISMATCH")
    preservation = None
    if gate == "completeness":
        preservation = preservation_evidence(args, entries, binding, receipt["design_complete"])
    # Server resolves the exact previously sealed core or existing ledger.
    # Do not repeat whole-pack validation just to dispatch a deterministic gate.
    payload = {"blocking_codes": []}
    ref = ("github://" + binding["repository"] + "@" + binding["commit_sha"]
           + "/" + binding["target_path"] + "/manifest.json")
    request = {"schema_version": "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1",
               "execution_id": binding["execution_id"],
               "steps": [{"step_id": gate, "evidence_ref": ref, "evidence_payload": payload}]}
    if len(json.dumps(payload, ensure_ascii=False)) > 44000:
        raise ValueError("PHASE4_EXISTING_TRANSPORT_CAPACITY_EXCEEDED")
    result = {"status": "GOVERNED_REQUEST_PREPARED_NOT_SUBMITTED",
              "binding": binding, "request": request, "step_id": gate,
              "server_gate_verdict": "NOT_REQUESTED", "authority_verified_by_server": False,
              "transport": "EXISTING_GITHUB_ISSUE_OIDC_EDGE"}
    if preservation is not None:
        result["knowledge_preservation"] = preservation
    return result


def excerpt(files, entries, anchor):
    if not isinstance(anchor, dict) or set(anchor) != {"path", "line_start", "line_end"}:
        raise ValueError("PHASE4_ANCHOR_INVALID")
    path, start, end = (anchor[k] for k in ("path", "line_start", "line_end"))
    if not isinstance(path, str) or path not in files:
        raise ValueError("PHASE4_ANCHOR_PATH_MISSING")
    lines = files[path].splitlines()
    if type(start) is not int or type(end) is not int or not 1 <= start <= end <= len(lines):
        raise ValueError("PHASE4_ANCHOR_RANGE_INVALID:" + path)
    observed = "\n".join(lines[start - 1:end])
    if not observed.strip():
        raise ValueError("PHASE4_ANCHOR_EMPTY:" + path)
    return {**anchor, "blob_sha": entries[path], "observed": observed}


def plan(pack, entries, binding, worklist):
    if not isinstance(worklist, list) or not worklist:
        raise ValueError("PHASE4_WORKLIST_REQUIRED")
    items, seen, covered = [], set(), set()
    for row in worklist:
        if not isinstance(row, dict) or set(row) != {"task_id", "gate", "criterion", "criterion_source", "anchors"}:
            raise ValueError("PHASE4_TASK_INVALID")
        task_id, gate = row["task_id"], row["gate"]
        if (not isinstance(task_id, str) or not re.fullmatch(r"[A-Za-z0-9_.-]{1,100}", task_id)
                or task_id in seen or not isinstance(gate, str) or gate not in GATES
                or not task_id.startswith(gate + ".")
                or not meaningful(row["criterion"], 20)
                or not isinstance(row["anchors"], list) or not row["anchors"]):
            raise ValueError("PHASE4_TASK_INVALID_OR_DUPLICATE")
        seen.add(task_id)
        covered.add(gate)
        refs = [excerpt(pack["files"], entries, anchor)
                for anchor in [row["criterion_source"], *row["anchors"]]]
        if len({(ref["path"], ref["line_start"], ref["line_end"]) for ref in refs}) != len(refs):
            raise ValueError("PHASE4_DUPLICATE_ANCHOR:" + task_id)
        item = {**row, "criterion_source": refs[0], "anchors": refs[1:]}
        paths = {ref["path"] for ref in refs}
        chars = len(json.dumps(item, ensure_ascii=False))
        if len(paths) > MAX_FILES or chars > MAX_CHARS:
            raise ValueError("PHASE4_SPLIT_TASK_REQUIRED:" + task_id)
        items.append((item, paths, chars))
    if covered != GATES:
        raise ValueError("PHASE4_WORKLIST_GATE_COVERAGE_MISSING")
    batches, batch, paths, chars = [], [], set(), 0
    for item, item_paths, item_chars in items:
        if batch and (len(paths | item_paths) > MAX_FILES or chars + item_chars > MAX_CHARS):
            batches.append(batch)
            batch, paths, chars = [], set(), 0
        batch.append(item)
        paths |= item_paths
        chars += item_chars
    if batch:
        batches.append(batch)
    # Bind exact task order, criterion sources, observed bytes, and dependency anchors.
    identity = digest({"binding": binding, "batches": batches, "version": 1})
    return identity, batches


def immutable_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    raw = json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2).encode("utf-8")
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as handle:
        temp = Path(handle.name)
        try:
            handle.write(raw)
            handle.flush()
            os.fsync(handle.fileno())
        except BaseException:
            temp.unlink(missing_ok=True)
            raise
    try:
        try:
            os.link(temp, path)
        except FileExistsError:
            if path.read_bytes() != raw:
                raise ValueError("PHASE4_IMMUTABLE_CHECKPOINT_CONFLICT:" + path.name)
    finally:
        temp.unlink(missing_ok=True)


def expected_rows(batch):
    return {item["task_id"]: digest(item) for item in batch}


def check_rows(rows, batch):
    if not isinstance(rows, list):
        raise ValueError("PHASE4_REVIEW_ROWS_REQUIRED")
    expected, actual = expected_rows(batch), {}
    for row in rows:
        if (not isinstance(row, dict) or set(row) != {"task_id", "observation_sha256", "decision", "finding"}
                or not isinstance(row.get("task_id"), str) or row["task_id"] in actual
                or row["task_id"] not in expected
                or row["observation_sha256"] != expected[row["task_id"]]
                or row["decision"] not in {"SUPPORTED", "DEFECT", "NEEDS_EXTERNAL_EVIDENCE"}
                or not meaningful(row["finding"], 20)):
            raise ValueError("PHASE4_REVIEW_ROW_INVALID")
        actual[row["task_id"]] = row
    if set(actual) != set(expected):
        raise ValueError("PHASE4_REVIEW_BATCH_COVERAGE_MISMATCH")
    return [actual[item["task_id"]] for item in batch]


def read_progress(directory, identity, batches):
    completed = []
    valid_names = {f"batch_{i:04d}.json" for i in range(1, len(batches) + 1)}
    if any(p.name not in valid_names for p in directory.glob("batch_*.json")):
        raise ValueError("PHASE4_UNKNOWN_BATCH_RECEIPT")
    gap = False
    for i, batch in enumerate(batches, 1):
        path = directory / f"batch_{i:04d}.json"
        if not path.exists():
            gap = True
            continue
        if gap:
            raise ValueError("PHASE4_NONCONTIGUOUS_CHECKPOINT")
        receipt = read_json(path)
        if (not isinstance(receipt, dict) or set(receipt) != {"plan_sha256", "batch_index", "rows"}
                or receipt["plan_sha256"] != identity or receipt["batch_index"] != i):
            raise ValueError("PHASE4_CHECKPOINT_BINDING_MISMATCH")
        completed.append(check_rows(receipt["rows"], batch))
    return completed


def cached_rows(cache, binding_sha, batch):
    found = {}
    for item in batch:
        oid = digest(item)
        path = cache / (oid + ".json")
        if not path.exists():
            continue
        receipt = read_json(path)
        if (not isinstance(receipt, dict)
                or set(receipt) != {"binding_sha256", "origin_plan_sha256", "row"}
                or receipt["binding_sha256"] != binding_sha
                or not isinstance(receipt["origin_plan_sha256"], str)
                or not re.fullmatch(r"[0-9a-f]{64}", receipt["origin_plan_sha256"])):
            raise ValueError("PHASE4_TASK_CACHE_BINDING_MISMATCH")
        row = check_rows([receipt["row"]], [item])[0]
        found[item["task_id"]] = row
    return found


def cache_completed(cache, binding_sha, identity, batches, completed):
    for batch, rows in zip(batches, completed):
        found = cached_rows(cache, binding_sha, batch)
        for item, row in zip(batch, rows):
            existing = found.get(item["task_id"])
            if existing is not None:
                if existing != row:
                    raise ValueError("PHASE4_TASK_CACHE_CONFLICT:" + item["task_id"])
                continue
            immutable_json(cache / (digest(item) + ".json"),
                {"binding_sha256": binding_sha, "origin_plan_sha256": identity, "row": row})


def persist_batch(directory, identity, index, rows):
    immutable_json(directory / f"batch_{index:04d}.json",
                   {"plan_sha256": identity, "batch_index": index, "rows": rows})


def recover_cached_batches(directory, identity, cache, binding_sha, batches):
    completed = read_progress(directory, identity, batches)
    # If interrupted after persisting the batch but before indexing tasks,
    # restore the index from the verified local batch file.
    cache_completed(cache, binding_sha, identity, batches, completed)
    while len(completed) < len(batches):
        index = len(completed) + 1
        batch = batches[index - 1]
        found = cached_rows(cache, binding_sha, batch)
        if len(found) != len(batch):
            break
        persist_batch(directory, identity, index,
                      [found[item["task_id"]] for item in batch])
        completed = read_progress(directory, identity, batches)
    return completed


def gh_json(*args):
    result = subprocess.run(["gh", *args], capture_output=True, text=True, check=False)
    if result.returncode:
        raise ValueError("PHASE4_GOVERNED_TRANSPORT_FAILED:" + args[0] + ":" + result.stderr.strip()[-300:])
    return json.loads(result.stdout)


def remote_checkpoint(binding, identity, mode, batch=None):
    """Use the existing labeled-issue OIDC route, not a direct DB writer.

    The server commits and reads back the canonical execution checkpoint.
    The workflow artifact transports the server response back to this caller.
    Match the exact issue/run and never treat green CI as a persisted receipt.
    """
    checkpoint = {"mode": mode, "plan_sha256": identity,
                  "candidate_tree": binding["candidate_tree"], "commit_sha": binding["commit_sha"]}
    if mode == "APPEND":
        checkpoint.update({"batch_index": batch["batch_index"], "rows": batch["rows"], "tasks": batch["tasks"]})
    repo = binding["repository"]
    request = {"schema_version": "LF_CREATOR_PHASE4_CHECKPOINT_REQUEST_V1",
               "execution_id": binding["execution_id"], "checkpoint": checkpoint}
    request_sha = digest(request)
    title = "LF Creator checkpoint " + binding["execution_id"] + " " + request_sha[:16] + " " + uuid.uuid4().hex[:12]
    issue = gh_json("api", "--method", "POST", f"repos/{repo}/issues",
                    "-f", "title=" + title, "-f", "body=" + json.dumps(request, ensure_ascii=False))
    number = issue.get("number")
    if type(number) is not int or number < 1:
        raise ValueError("PHASE4_GOVERNED_ISSUE_NOT_CREATED")
    gh_json("api", "--method", "POST", f"repos/{repo}/issues/{number}/labels",
            "-f", "labels[]=lf-profile-resume-governed")
    deadline = time.monotonic() + 420
    while time.monotonic() < deadline:
        result = gh_json("run", "list", "--repo", repo,
                         "--workflow", "lf-edge-deploy-credential-readback.yml",
                         "--event", "issues", "--limit", "30",
                         "--json", "databaseId,displayTitle,status,conclusion,createdAt")
        mine = [run for run in result if run.get("displayTitle") == title
                and str(run.get("createdAt", "")) >= str(issue.get("created_at", ""))]
        for run in mine:
            if run.get("status") != "completed":
                continue
            run_id = run.get("databaseId")
            if type(run_id) is not int:
                continue
            with tempfile.TemporaryDirectory() as folder:
                download = subprocess.run(["gh", "run", "download", str(run_id),
                    "--repo", repo, "--name", "profile-native-output-" + str(run_id),
                    "--dir", folder], capture_output=True, text=True, check=False)
                if download.returncode:
                    if run.get("conclusion") != "success":
                        raise ValueError(f"PHASE4_GOVERNED_CHECKPOINT_RUN_FAILED:{number}:{run_id}")
                    continue
                path = Path(folder) / "profile-native-phase4-checkpoint.json"
                if not path.is_file():
                    continue
                envelope = read_json(path)
                if envelope.get("issue_number") != number:
                    continue
                reply = envelope.get("reply")
                if (envelope.get("verified") is not True or envelope.get("http_status") != 200
                        or not isinstance(reply, dict) or reply.get("outcome") != "CREATOR_PHASE4_CHECKPOINT_VERIFIED"
                        or reply.get("execution_id") != binding["execution_id"]
                        or reply.get("candidate_tree") != binding["candidate_tree"]
                        or reply.get("commit_sha") != binding["commit_sha"]
                        or reply.get("plan_sha256") != identity
                        or reply.get("no_step_recorded") is not True or reply.get("semantic_pass") is not False
                        or type(reply.get("checkpoint_seq")) is not int or not isinstance(reply.get("batches"), list)):
                    raise ValueError(f"PHASE4_GOVERNED_CHECKPOINT_NOT_VERIFIED:{number}:{run_id}:"
                                     + str((reply or {}).get("code", "UNKNOWN")))
                return reply, {"issue": number, "run_id": run_id, "checkpoint_seq": reply["checkpoint_seq"],
                               "plan_sha256": identity, "request_sha256": request_sha}
        time.sleep(5)
    raise ValueError(f"PHASE4_GOVERNED_CHECKPOINT_PENDING:{number}")


def remote_tasks(batch):
    return [{"task_id": item["task_id"], "gate": item["gate"], "criterion": item["criterion"],
             "observation_sha256": digest(item),
             "source_refs": [{k: v for k, v in ref.items() if k != "observed"}
                 for ref in [item["criterion_source"], *item["anchors"]]]}
            for item in batch]


def sync_remote(directory, binding, identity, batches, completed):
    """Recover once from server on missing local readback; every new batch
    must be stored and read back remotely before the next item is exposed.
    A lost response is recoverable by exact remote read or idempotent append.
    """
    marker = directory / "remote_readback.json"
    marker_value = read_json(marker) if marker.exists() else None
    verified = 0
    if marker_value is not None:
        if (not isinstance(marker_value, dict) or marker_value.get("plan_sha256") != identity
                or marker_value.get("binding_sha256") != digest(binding)
                or type(marker_value.get("verified_batches")) is not int
                or not 0 <= marker_value["verified_batches"] <= len(completed)
                or marker_value.get("local_rows_sha256") != digest(completed[:marker_value["verified_batches"]])):
            raise ValueError("PHASE4_LOCAL_REMOTE_READBACK_MISMATCH")
        verified = marker_value["verified_batches"]
    else:
        reply, receipt = remote_checkpoint(binding, identity, "READ")
        remote_rows = reply["batches"]
        if len(remote_rows) > len(batches):
            raise ValueError("PHASE4_REMOTE_BATCH_COUNT_MISMATCH")
        for i, entry in enumerate(remote_rows, 1):
            if (not isinstance(entry, dict) or entry.get("plan_sha256") != identity or entry.get("batch_index") != i
                    or entry.get("tasks") != remote_tasks(batches[i - 1])):
                raise ValueError("PHASE4_REMOTE_BATCH_BINDING_MISMATCH")
            rows = check_rows(entry.get("rows"), batches[i - 1])
            if i <= len(completed) and completed[i - 1] != rows:
                raise ValueError("PHASE4_REMOTE_LOCAL_BATCH_CONFLICT")
            persist_batch(directory, identity, i, rows)
        completed = read_progress(directory, identity, batches)
        verified = len(remote_rows)
        immutable_json(directory / f"remote_recovery_{receipt['run_id']}.json",
            {"binding_sha256": digest(binding), "verified_batches": verified,
             "local_rows_sha256": digest(completed[:verified]), **receipt})
        marker_value = {"binding_sha256": digest(binding), "verified_batches": verified,
                        "local_rows_sha256": digest(completed[:verified]), **receipt}
    for i in range(verified + 1, len(completed) + 1):
        batch = {"plan_sha256": identity, "batch_index": i, "rows": completed[i - 1],
                 "tasks": remote_tasks(batches[i - 1])}
        reply, receipt = remote_checkpoint(binding, identity, "APPEND", batch)
        remote_rows = reply["batches"]
        if len(remote_rows) < i or any(
                entry.get("plan_sha256") != identity or entry.get("batch_index") != j
                or entry.get("tasks") != remote_tasks(batches[j - 1])
                or check_rows(entry.get("rows"), batches[j - 1]) != completed[j - 1]
                for j, entry in enumerate(remote_rows[:i], 1)):
            raise ValueError("PHASE4_REMOTE_READBACK_CONTENT_MISMATCH")
        marker_value = {"binding_sha256": digest(binding), "verified_batches": i,
                        "local_rows_sha256": digest(completed[:i]), **receipt}
        # A receipt per confirmed prefix is immutable. The cursor is merely a
        # local index and is recoverable from the canonical remote checkpoint.
        immutable_json(directory / f"remote_receipt_{i:04d}_{receipt['run_id']}.json", marker_value)
    if marker_value is None:
        raise ValueError("PHASE4_REMOTE_READBACK_MISSING")
    with tempfile.NamedTemporaryFile(dir=directory, delete=False) as handle:
        temp = Path(handle.name)
        handle.write(json.dumps(marker_value, sort_keys=True, ensure_ascii=False).encode("utf-8"))
        handle.flush()
        os.fsync(handle.fileno())
    try:
        os.replace(temp, marker)
    finally:
        temp.unlink(missing_ok=True)
    return completed, marker_value


def review(args, pack, entries, binding):
    identity, batches = plan(pack, entries, binding, read_json(args.worklist))
    directory = Path(args.state_dir) / identity
    binding_sha = digest(binding)
    cache = Path(args.state_dir) / "tasks" / binding_sha
    immutable_json(directory / "plan.json", {"binding": binding, "plan_sha256": identity,
                    "batch_tasks": [expected_rows(batch) for batch in batches]})
    completed = read_progress(directory, identity, batches)
    completed, remote_receipt = sync_remote(directory, binding, identity, batches, completed)
    completed = recover_cached_batches(directory, identity, cache, binding_sha, batches)
    completed, remote_receipt = sync_remote(directory, binding, identity, batches, completed)
    index = len(completed) + 1
    if args.action == "record":
        supplied = read_json(args.review)
        if (not isinstance(supplied, dict) or set(supplied) != {"plan_sha256", "batch_index", "rows"}
                or supplied["plan_sha256"] != identity or type(supplied["batch_index"]) is not int
                or not 1 <= supplied["batch_index"] <= len(batches)
                or not isinstance(supplied["rows"], list) or not supplied["rows"]):
            raise ValueError("PHASE4_REVIEW_BINDING_MISMATCH")
        submitted = supplied["batch_index"]
        if submitted > index:
            raise ValueError("PHASE4_REVIEW_OUT_OF_ORDER")
        batch = batches[submitted - 1]
        if submitted < index:
            # Exact replay of already committed rows is idempotent; an
            # altered finding or a new task cannot overwrite prior evidence.
            saved = {row["task_id"]: row for row in completed[submitted - 1]}
            seen = set()
            for row in supplied["rows"]:
                task = row.get("task_id") if isinstance(row, dict) else None
                if (not isinstance(task, str) or task in seen or saved.get(task) != row):
                    raise ValueError("PHASE4_COMPLETED_BATCH_REPLAY_CONFLICT")
                seen.add(task)
        else:
            found = cached_rows(cache, binding_sha, batch)
            missing = [item for item in batch if item["task_id"] not in found]
            new_rows = check_rows(supplied["rows"], missing)
            found.update({row["task_id"]: row for row in new_rows})
            persist_batch(directory, identity, submitted,
                          [found[item["task_id"]] for item in batch])
        completed = recover_cached_batches(directory, identity, cache, binding_sha, batches)
        completed, remote_receipt = sync_remote(directory, binding, identity, batches, completed)
        index = len(completed) + 1
    common = {"binding": binding, "plan_sha256": identity, "state_directory": str(directory),
              "task_cache_directory": str(cache), "batches_completed": len(completed),
              "batches_total": len(batches), "remote_checkpoint": remote_receipt, "server_gate_verdict": "NOT_REQUESTED",
              "independent_review": "NOT_ESTABLISHED"}
    if args.action == "finish":
        if len(completed) != len(batches):
            return {**common, "status": "NATIVE_REVIEW_INCOMPLETE", "next_batch": index}
        findings = [dict(row, gate=item["gate"], criterion=item["criterion"],
                        source_refs=[{k: v for k, v in ref.items() if k != "observed"}
                            for ref in [item["criterion_source"], *item["anchors"]]])
                    for batch, rows in zip(batches, completed) for item, row in zip(batch, rows)]
        return {**common, "status": "NATIVE_FINDINGS_CONSOLIDATED",
                "unresolved": [row for row in findings if row["decision"] != "SUPPORTED"],
                "findings": findings, "coverage_limit": "DECLARED_WORKLIST_ONLY",
                "native_gate_bindings": {gate: {"candidate_tree": binding["candidate_tree"],
                    "commit_sha": binding["commit_sha"], "native_plan_sha256": identity,
                    "native_task_ids": [row["task_id"] for row in findings if row["gate"] == gate]}
                    for gate in sorted(GATES)}}
    if index > len(batches):
        return {**common, "status": "NATIVE_BATCHES_COMPLETE", "next_action": "finish"}
    batch = batches[index - 1]
    found = cached_rows(cache, binding_sha, batch)
    return {**common, "status": "NATIVE_REVIEW_REQUIRED", "batch_index": index,
            "reused_task_ids": sorted(found),
            "items": [dict(item, observation_sha256=digest(item)) for item in batch
                      if item["task_id"] not in found]}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", required=True)
    parser.add_argument("--candidate", help="Original outer artifact; required only by explicit deterministic full-pack diagnostic")
    parser.add_argument("--design")
    parser.add_argument("--baseline-commit")
    parser.add_argument("--repository")
    parser.add_argument("--target-path")
    parser.add_argument("--execution-id", required=True)
    parser.add_argument("action", choices=["baseline-source", "snapshot", "refresh", "step-source", "bind-step", "select", "step180-plan", "step180-batches", "deterministic", "request", "next", "record", "finish"])
    parser.add_argument("--snapshot-dir")
    parser.add_argument("--step")
    parser.add_argument("--evidence")
    parser.add_argument("--selections", nargs="+")
    parser.add_argument("--previous-design")
    parser.add_argument("--paths", nargs="+")
    parser.add_argument("--anchors")
    parser.add_argument("--review-dir")
    parser.add_argument("--worklist")
    parser.add_argument("--state-dir")
    parser.add_argument("--review")
    parser.add_argument("--cursor")
    parser.add_argument("--ledger")
    args = parser.parse_args(argv)
    try:
        if args.action == "baseline-source":
            print(json.dumps(baseline_request(args), ensure_ascii=False, indent=2))
            return 0
        if not args.design:
            raise ValueError("CREATOR_SNAPSHOT_EXACT_DESIGN_REQUIRED")
        pack, entries, binding = load_source(args)
        if args.action == "snapshot":
            result = snapshot_delta(args, pack, entries, binding) if args.previous_design else {"status": "SNAPSHOT_READY", **args.snapshot_receipt}
        elif args.action == "refresh":
            result = snapshot_delta(args, pack, entries, binding)
        elif args.action == "step-source":
            result = source_for_step(args, pack, entries, binding)
        elif args.action == "bind-step":
            result = bind_step_source(args, pack, entries, binding)
        elif args.action == "select":
            result = snapshot_selection(args, pack, entries)
        elif args.action == "step180-plan":
            from validate_candidate_depth import step180_review
            result = step180_review(materialized_pack(args, pack, entries), args.snapshot_design)
            result["snapshot"] = args.snapshot_receipt
            result["source_read_stats"] = pack["files"].stats()
        elif args.action == "step180-batches":
            from validate_candidate_depth import step180_review_batches
            if not args.review_dir:
                raise ValueError("CREATOR_SNAPSHOT_REVIEW_DIR_REQUIRED")
            directory = Path(args.review_dir)
            def trace(event):
                with (directory / "step180-debug.jsonl").open("a", encoding="utf-8") as stream:
                    stream.write(json.dumps(event, ensure_ascii=False) + "\n")
            result = step180_review_batches(materialized_pack(args, pack, entries), args.snapshot_design, args.execution_id,
                lambda index: read_json(directory / f"batch_{index:03d}.json"), trace)
        elif args.action == "deterministic":
            preservation = preservation_evidence(args, entries, binding)
            result = deterministic(materialized_pack(args, pack, entries, original_required=True), entries, binding)
            if preservation is not None:
                result["knowledge_preservation"] = preservation
        elif args.action == "request":
            result = prepare_request(args, pack, entries, binding)
        else:
            if not args.worklist or not args.state_dir or (args.action == "record" and not args.review):
                raise ValueError("PHASE4_REVIEW_INPUTS_MISSING")
            result = review(args, pack, entries, binding)
    except (ValueError, OSError, TypeError, KeyError) as exc:
        result = {"status": "BLOCKED", "blocking_codes": [str(exc)]}
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 1 if result["status"] in {"BLOCKED", "RETURN_TO_WORKER_FOR_SELF_REPAIR", "NATIVE_REVIEW_INCOMPLETE"} else 0


if __name__ == "__main__":
    raise SystemExit(main())
