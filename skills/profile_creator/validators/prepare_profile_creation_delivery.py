#!/usr/bin/env python3
"""Produce the read-only delivery checkpoint for a Profile Creator candidate."""

import argparse
import hashlib
import json
import re
import subprocess
from pathlib import Path, PurePosixPath

from validate_candidate_depth import validate_candidate


def git(repo, *args):
    return subprocess.run(["git", "-C", str(repo), *args], capture_output=True, check=False)


def compare_source(repo, revision, target, files):
    main = git(repo, "rev-parse", "--verify", "refs/remotes/origin/main")
    if main.returncode or main.stdout.decode().strip() != revision:
        return "MAIN_REVISION_NOT_BOUND", []

    tree = git(repo, "ls-tree", "-r", "-z", "--full-tree", revision, "--", target)
    if tree.returncode:
        return "GITHUB_READBACK_UNAVAILABLE", []
    entries = {}
    for entry in tree.stdout.decode("utf-8").split("\0"):
        if entry:
            metadata, path = entry.split("\t", 1)
            mode, kind, object_id = metadata.split()
            entries[path.removeprefix(target + "/")] = (mode, kind, object_id)
    if not entries:
        return "GITHUB_PUBLICATION_PENDING", []

    differences = set(entries) ^ set(files)
    # Exact byte readback, bounded by file count and expected byte size.
    # One Git process per batch rather than one per file. No semantic re-read.
    pending = []
    for name in sorted(entries.keys() & files.keys()):
        mode, kind, object_id = entries[name]
        if kind != "blob" or mode not in {"100644", "100755"}:
            differences.add(name)
            continue
        expected = files[name].encode("utf-8")
        expected_oid = hashlib.sha1(b"blob " + str(len(expected)).encode("ascii") + b"\0" + expected).hexdigest()
        if object_id != expected_oid:
            differences.add(name)
            continue
        pending.append((name, object_id, expected))

    while pending:
        batch = []
        size = 0
        while pending and len(batch) < 5:
            item = pending[0]
            if batch and size + len(item[2]) > 1024 * 1024:
                break
            batch.append(pending.pop(0))
            size += len(item[2])
        result = subprocess.run(
            ["git", "-C", str(repo), "cat-file", "--batch"],
            input=("".join(oid + "\n" for _, oid, _ in batch)).encode("ascii"),
            capture_output=True, check=False,
        )
        if result.returncode:
            return "GITHUB_READBACK_UNAVAILABLE", []
        data = result.stdout
        cursor = 0
        for name, oid, expected in batch:
            end = data.find(b"\n", cursor)
            if end < 0:
                return "GITHUB_READBACK_UNAVAILABLE", []
            header = data[cursor:end].split()
            if len(header) != 3 or header[0] != oid.encode("ascii") or header[1] != b"blob":
                return "GITHUB_READBACK_UNAVAILABLE", []
            if not header[2].isdigit():
                return "GITHUB_READBACK_UNAVAILABLE", []
            length = int(header[2])
            start = end + 1
            stop = start + length
            if stop >= len(data) or data[stop:stop + 1] != b"\n":
                return "GITHUB_READBACK_UNAVAILABLE", []
            if data[start:stop] != expected:
                differences.add(name)
            cursor = stop + 1
        if cursor != len(data):
            return "GITHUB_READBACK_UNAVAILABLE", []
    if differences:
        return "GITHUB_READBACK_MISMATCH", sorted(differences)
    return "CANDIDATE_SOURCE_VERIFIED", []


def checkpoint(artifact, slug, repo=None, revision=None):
    if not re.fullmatch(r"[a-z0-9][a-z0-9_]{0,79}", slug):
        raise ValueError("PROFILE_SLUG_INVALID")
    if (repo is None) != (revision is None) or (revision and not re.fullmatch(r"[0-9a-f]{40}", revision)):
        raise ValueError("MAIN_READBACK_BINDING_INVALID")

    raw = artifact.read_bytes()
    pack = json.loads(raw)
    blocking, _ = validate_candidate(pack)
    if blocking:
        return {"status": "CANDIDATE_REPAIR_REQUIRED", "blocking_codes": blocking}

    files = pack["files"]
    for name, content in files.items():
        path = PurePosixPath(name)
        if (
            not path.parts or path.is_absolute() or ".." in path.parts
            or any(part.lower() == ".git" for part in path.parts)
            or any(char in name for char in "\\:\0") or path.as_posix() != name
        ):
            raise ValueError("CANDIDATE_FILE_PATH_INVALID")
        if not isinstance(content, str) or not content.strip():
            raise ValueError("CANDIDATE_FILE_CONTENT_INVALID")
    if "manifest.json" in files:
        pack_slug = json.loads(files["manifest.json"]).get("profile_slug")
        if pack_slug is not None and pack_slug != slug:
            raise ValueError("CANDIDATE_PROFILE_SLUG_MISMATCH")

    target = f"profiles/{slug}"
    status, differences = ("GITHUB_PUBLICATION_PENDING", [])
    if revision:
        status, differences = compare_source(repo, revision, target, files)

    next_action = {
        "GITHUB_PUBLICATION_PENDING": "CONTINUE_QUALITY_AND_CONTROLLED_PUBLICATION",
        "CANDIDATE_SOURCE_VERIFIED": "VERIFY_OFFICIAL_CREATION_AND_CATALOG",
        "GITHUB_READBACK_MISMATCH": "RECONCILE_CANDIDATE_SOURCE",
        "GITHUB_READBACK_UNAVAILABLE": "RETRY_GITHUB_READBACK",
        "MAIN_REVISION_NOT_BOUND": "REFRESH_TRUSTED_MAIN",
    }[status]
    return {
        "schema_version": "LF_PROFILE_CREATION_DELIVERY_CHECKPOINT_V1",
        "status": status,
        "profile_pack_id": pack["profile_pack_id"],
        "artifact_ref": artifact.as_posix(),
        "artifact_sha256": hashlib.sha256(raw).hexdigest(),
        "target_path": target,
        "main_revision": revision,
        "mismatched_paths": differences,
        "document_status": "CANDIDATO",
        "operational_status": "READ_ONLY",
        "runtime": "NO_HABILITADO",
        "automatic_impact": "BLOQUEADO",
        "official_registration_verified": False,
        "promotion_authorized": False,
        "next_action": next_action,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifact", type=Path)
    parser.add_argument("--slug", required=True)
    parser.add_argument("--repo-root", type=Path)
    parser.add_argument("--main-revision")
    args = parser.parse_args()
    try:
        result = checkpoint(args.artifact, args.slug, args.repo_root, args.main_revision)
    except (OSError, ValueError) as exc:
        result = {"status": "CANDIDATE_REPAIR_REQUIRED", "blocking_codes": [str(exc)]}
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 0 if result["status"] in {"GITHUB_PUBLICATION_PENDING", "CANDIDATE_SOURCE_VERIFIED"} else 1


if __name__ == "__main__":
    raise SystemExit(main())
