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


def load_source(args):
    raw = Path(args.candidate).read_bytes()
    pack, design = json.loads(raw), read_json(args.design)
    if not isinstance(pack, dict) or not isinstance(design, dict):
        raise ValueError("PHASE4_PACK_OR_DESIGN_INVALID")
    design = design.get("design_complete", design)
    if not isinstance(design, dict):
        raise ValueError("PHASE4_DESIGN_INVALID")
    source = design.get("candidate_source_ref")
    if not isinstance(source, dict):
        raise ValueError("PHASE4_PUBLISHED_SOURCE_REQUIRED")
    commit, tree, root = (source.get(k) for k in
                          ("commit_sha", "candidate_tree", "target_path"))
    if (not sha40(commit) or not sha40(tree) or design.get("candidate_tree") != tree
            or not isinstance(root, str) or not re.fullmatch(r"profiles/[a-z0-9][a-z0-9_]{0,79}", root)
            or design.get("package_root") != root
            or not isinstance(source.get("repository"), str)
            or not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", source["repository"])
            or not isinstance(source.get("branch"), str) or not source["branch"]):
        raise ValueError("PHASE4_SOURCE_BINDING_INVALID")
    repo = Path(args.repo_root)
    if git(repo, "rev-parse", "--verify", commit + ":" + root).decode().strip() != tree:
        raise ValueError("PHASE4_GIT_TREE_MISMATCH")
    entries = {}
    for entry in git(repo, "ls-tree", "-r", "-z", "--full-tree", commit, "--", root).decode("utf-8").split("\0"):
        if not entry:
            continue
        metadata, path = entry.split("\t", 1)
        mode, kind, oid = metadata.split()
        name = path.removeprefix(root + "/")
        if (not path.startswith(root + "/") or not valid_path(name)
                or name in entries or kind != "blob" or mode not in {"100644", "100755"}
                or not sha40(oid)):
            raise ValueError("PHASE4_UNSAFE_GIT_ENTRY:" + path)
        entries[name] = oid
    expected = {}
    for row in design.get("files", []):
        if (not isinstance(row, dict) or not valid_path(row.get("path"))
                or not sha40(row.get("blob_sha")) or row["path"] in expected):
            raise ValueError("PHASE4_DESIGN_INVENTORY_INVALID")
        expected[row["path"]] = row["blob_sha"]
    files = pack.get("files")
    if not isinstance(files, dict) or not entries or entries != expected or set(files) != set(entries):
        raise ValueError("PHASE4_INVENTORY_MISMATCH")
    for path, oid in entries.items():
        if not isinstance(files[path], str) or git_blob_sha(files[path]) != oid:
            raise ValueError("PHASE4_BLOB_MISMATCH:" + path)
    if not re.fullmatch(r"EXEC-[A-Za-z0-9_-]{10,123}", args.execution_id):
        raise ValueError("PHASE4_EXECUTION_INVALID")
    binding = {"operation_code": "CREACION_PERFIL_LF", "execution_id": args.execution_id,
        "repository": source["repository"], "branch": source["branch"],
        "commit_sha": commit, "candidate_tree": tree, "target_path": root,
        "artifact_sha256": hashlib.sha256(raw).hexdigest(), "design_sha256": digest(design)}
    return pack, entries, binding


def deterministic(pack, entries, binding):
    blocking, warnings = validate_candidate(pack)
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
              "commit_sha": binding["commit_sha"], "inventory_sha256": digest(inventory)}
    return {"status": "DETERMINISTIC_EVIDENCE_PREPARED", "binding": binding,
        "blocking_codes": [], "warnings": warnings, "inventory": inventory,
        "evidence": {
            "completeness": {"output_completeness": {**common,
                "required_files": len(declared), "present_files": len(entries),
                "required_files_complete": True, "required_output_fields": schema["required"]}},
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
    evidence = deterministic(pack, entries, binding)
    if evidence["status"] != "DETERMINISTIC_EVIDENCE_PREPARED":
        return evidence
    payload = evidence["evidence"][gate]
    ref = ("github://" + binding["repository"] + "@" + binding["commit_sha"]
           + "/" + binding["target_path"] + "/manifest.json")
    request = {"schema_version": "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1",
               "execution_id": binding["execution_id"],
               "steps": [{"step_id": gate, "evidence_ref": ref, "evidence_payload": payload}]}
    if len(json.dumps(payload, ensure_ascii=False)) > 44000:
        raise ValueError("PHASE4_EXISTING_TRANSPORT_CAPACITY_EXCEEDED")
    return {"status": "GOVERNED_REQUEST_PREPARED_NOT_SUBMITTED",
            "binding": binding, "request": request, "step_id": gate,
            "server_gate_verdict": "NOT_REQUESTED", "authority_verified_by_server": False,
            "transport": "EXISTING_GITHUB_ISSUE_OIDC_EDGE"}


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


def review(args, pack, entries, binding):
    identity, batches = plan(pack, entries, binding, read_json(args.worklist))
    directory = Path(args.state_dir) / identity
    binding_sha = digest(binding)
    cache = Path(args.state_dir) / "tasks" / binding_sha
    immutable_json(directory / "plan.json", {"binding": binding, "plan_sha256": identity,
                    "batch_tasks": [expected_rows(batch) for batch in batches]})
    completed = recover_cached_batches(directory, identity, cache, binding_sha, batches)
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
        index = len(completed) + 1
    common = {"binding": binding, "plan_sha256": identity, "state_directory": str(directory),
              "task_cache_directory": str(cache), "batches_completed": len(completed),
              "batches_total": len(batches), "server_gate_verdict": "NOT_REQUESTED",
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
                "findings": findings, "coverage_limit": "DECLARED_WORKLIST_ONLY"}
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
    parser.add_argument("--candidate", required=True)
    parser.add_argument("--design", required=True)
    parser.add_argument("--execution-id", required=True)
    parser.add_argument("action", choices=["deterministic", "request", "next", "record", "finish"])
    parser.add_argument("--worklist")
    parser.add_argument("--state-dir")
    parser.add_argument("--review")
    parser.add_argument("--cursor")
    parser.add_argument("--ledger")
    args = parser.parse_args(argv)
    try:
        pack, entries, binding = load_source(args)
        if args.action == "deterministic":
            result = deterministic(pack, entries, binding)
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
