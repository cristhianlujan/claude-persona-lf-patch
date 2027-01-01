"""M10.5 R17: isolated, reversible *file-bundle* rehearsal for one Edge target.

Never calls the Supabase deploy endpoint or writes to the LF database.
A rehearsal of a local file bundle DOES NOT certify provider-level rollback or
provider-level idempotency. The live runtime is accessed with GET only.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

from edge_management_credential_canary_v1 import (
    CanaryBlocked, TARGET_SLUG, read_existing_function,
)

OPERATION = "DEPLOY_SUPABASE_EDGE_FUNCTION_LF"
ROLLBACK_REF = "cbaecd8d154b593f7d16126e9f3097797f31a7aa"
TARGET_DIR = "supabase/functions/" + TARGET_SLUG
RUNTIME_FILES = ("index.ts", "caller.ts", "cp2_edge_bridge.ts")
ROLLBACK_FILES = ("index.ts", "caller.ts")
ARTIFACT = Path("m105_edge_bundle_rollback_rehearsal.json")
# Exact, reviewed 2026-10-28 deploy-compatibility change: remove a type-only
# Deno import and replace it with a comment. No other entrypoint drift is accepted.
LEGACY_DENO_TYPES_IMPORT = b'import "jsr:@supabase/functions-js/edge-runtime.d.ts";\n'
CURRENT_DENO_TYPES_COMMENT = (
    b"// Deno.serve and Deno.env are native runtime globals; "
    b"no remote JSR types fetch required.\n"
)
SHA40 = re.compile(r"^[0-9a-f]{40}$")


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def git_bytes(ref: str, file: str) -> bytes:
    if not SHA40.fullmatch(ref) and ref != "HEAD":
        raise CanaryBlocked("R17_GIT_REF_INVALID")
    if file not in RUNTIME_FILES:
        raise CanaryBlocked("R17_UNDECLARED_FILE")
    try:
        result = subprocess.run(
            ["git", "show", f"{ref}:{TARGET_DIR}/{file}"],
            check=True, capture_output=True, timeout=15,
        )
    except (subprocess.CalledProcessError, TimeoutError, OSError):
        raise CanaryBlocked("R17_GIT_BLOB_UNAVAILABLE") from None
    if not result.stdout:
        raise CanaryBlocked("R17_GIT_EMPTY_FILE")
    return result.stdout


def exact_head() -> str:
    try:
        sha = subprocess.run(
            ["git", "rev-parse", "HEAD"], capture_output=True,
            check=True, text=True, timeout=10,
        ).stdout.strip()
    except (subprocess.CalledProcessError, TimeoutError, OSError):
        raise CanaryBlocked("R17_GIT_HEAD_UNAVAILABLE") from None
    if not SHA40.fullmatch(sha):
        raise CanaryBlocked("R17_GIT_HEAD_INVALID")
    ci_sha = os.getenv("GITHUB_SHA")
    if ci_sha and ci_sha != sha:
        raise CanaryBlocked("R17_NOT_EXACT_GITHUB_SHA")
    return sha


def validate_manifests(current: dict[str, bytes],
                       rollback: dict[str, bytes]) -> None:
    if set(current) != set(RUNTIME_FILES) or set(rollback) != set(ROLLBACK_FILES):
        raise CanaryBlocked("R17_BUNDLE_SCOPE_OR_ROLLBACK_MISMATCH")
    if any(not isinstance(data, bytes) or not data for data in
           [*current.values(), *rollback.values()]):
        raise CanaryBlocked("R17_BUNDLE_INVALID_BYTES")
    if current["caller.ts"] == rollback["caller.ts"]:
        raise CanaryBlocked("R17_NO_NEW_CALLER_DELTA")
    if b'"./cp2_edge_bridge.ts"' not in current["caller.ts"]:
        raise CanaryBlocked("R17_BRIDGE_IMPORT_MISSING")
    if b'"./caller.ts"' not in current["index.ts"]:
        raise CanaryBlocked("R17_CALLER_IMPORT_MISSING")
    if current["index.ts"] != rollback["index.ts"]:
        # Only the exact, reviewed type-declaration-only prefix transition is
        # permitted. The executable entrypoint bytes following it stay equal.
        legacy = rollback["index.ts"]
        updated = current["index.ts"]
        known_safe_transition = (
            legacy.startswith(LEGACY_DENO_TYPES_IMPORT)
            and updated.startswith(CURRENT_DENO_TYPES_COMMENT)
            and legacy[len(LEGACY_DENO_TYPES_IMPORT):]
                == updated[len(CURRENT_DENO_TYPES_COMMENT):]
        )
        if not known_safe_transition:
            raise CanaryBlocked("R17_INDEX_ENTRYPOINT_DRIFT")


VALIDATOR = "input-governance-validator-v1"
ENTRY = VALIDATOR + "/index.ts"
GUARD = "_shared/lf_ig_transport_guard_v1.ts"
HELPER = "_shared/lf_ig_object_contract_v1.ts"
PREIMAGE = (ENTRY, VALIDATOR + "/deno.json", GUARD)
VALIDATOR_FILES = (*PREIMAGE, HELPER)


def _git(*args: str) -> bytes:
    try:
        return subprocess.run(["git", *args], check=True, timeout=15,
                              capture_output=True).stdout
    except (subprocess.SubprocessError, OSError):
        raise CanaryBlocked("R17_VALIDATOR_TREE_UNAVAILABLE") from None


def rehearse_validator(source_tree: str, rollback_tree: str) -> dict:
    """Local files only. The caller must independently pin both Git trees."""
    validation = Path(__file__).resolve().parents[1] / "transversal_assets" / "validation_report"
    sys.path.insert(0, str(validation))
    try:
        from validation_report import ValidationReport
    finally:
        sys.path.pop(0)

    report = ValidationReport(("source", "rollback", "scope", "consumer"), name="ig-r17")
    prefix = "supabase/functions/"
    current, rollback = {}, {}

    def read(domain, tree, files, bundle):
        if not report.check(domain, isinstance(tree, str) and SHA40.fullmatch(tree),
                            "R17_TREE_PIN_INVALID"):
            return
        if not report.check(domain, _git("cat-file", "-t", tree) == b"tree\n",
                            "R17_TREE_REQUIRED"):
            return
        manifest = _git("ls-tree", "-r", tree, "--", prefix + VALIDATOR + "/",
                        prefix + GUARD, prefix + HELPER).decode().splitlines()
        report.check(domain, sorted(line.split("\t")[1] for line in manifest)
                     == sorted(prefix + name for name in files), "R17_FILE_SET_DRIFT")
        report.check(domain, all(line.startswith("100644 blob ") for line in manifest),
                     "R17_NONREGULAR_BLOB")
        for name in files:
            blob = _git("cat-file", "blob", tree + ":" + prefix + name)
            report.check(domain, bool(blob), "R17_EMPTY_BLOB", name)
            bundle[name] = blob

    report.run_domain("source", lambda _: read("source", source_tree, VALIDATOR_FILES, current))
    report.run_domain("rollback", lambda _: read("rollback", rollback_tree, PREIMAGE, rollback))

    def scope(r):
        if not r.check("scope", set(current) == set(VALIDATOR_FILES) and
                       set(rollback) == set(PREIMAGE), "R17_MISSING_PREIMAGE"):
            return
        delta = _git("diff", "--no-renames", "--name-only", rollback_tree, source_tree,
                     "--", prefix).decode().splitlines()
        r.check("scope", sorted(delta) == sorted((prefix + ENTRY, prefix + HELPER)),
                "R17_OTHER_FUNCTION_DELTA")
        clients = _git("grep", "-l", "-F", Path(HELPER).stem, source_tree,
                       "--", prefix).decode().splitlines()
        r.check("scope", clients == [source_tree + ":" + prefix + ENTRY],
                "R17_HELPER_NOT_EXCLUSIVE")

    report.run_domain("scope", scope)
    report.check("consumer", b'from "../_shared/lf_ig_object_contract_v1.ts"' in
                 current.get(ENTRY, b""), "R17_HELPER_IMPORT_MISSING")
    report.check("consumer", b'from "./lf_ig_transport_guard_v1.ts"' in
                 current.get(HELPER, b""), "R17_GUARD_IMPORT_MISSING")
    report.raise_if_failed()
    return {
        "target": VALIDATOR, "source_tree": source_tree, "rollback_tree": rollback_tree,
        "operation_code": OPERATION, "method": "LOCAL_EPHEMERAL_FILE_ONLY",
        "provider_deployment_executed": False, "provider_rollback_executed": False,
        "provider_idempotency_executed": False, "operation_effect_guard_reserved": False,
        "r17_verdict": "PARTIAL_NOT_AUTHORIZED",
        **_rehearse(current, rollback, validator=True),
    }


def state(directory: Path, *, validator=False) -> dict[str, str]:
    files = VALIDATOR_FILES if validator else RUNTIME_FILES
    parents = {Path(name).parent for name in files}
    result = {}
    for path in directory.rglob("*"):
        name = path.relative_to(directory)
        if path.is_symlink():
            raise CanaryBlocked("R17_TEMP_NONREGULAR_FILE")
        if name in parents and path.is_dir():
            continue
        if str(name) not in files:
            raise CanaryBlocked("R17_UNDECLARED_TEMP_FILE")
        if not path.is_file():
            raise CanaryBlocked("R17_TEMP_NONREGULAR_FILE")
        result[str(name)] = sha256(path.read_bytes())
    return dict(sorted(result.items()))


def apply_bundle(directory: Path, bundle: dict[str, bytes], *, validator=False) -> int:
    """Idempotent local target reconciliation. Return count of actual file changes."""
    files = VALIDATOR_FILES if validator else RUNTIME_FILES
    if not set(bundle).issubset(files):
        raise CanaryBlocked("R17_BUNDLE_TARGET_ESCAPE")
    changes = 0
    for name in files:
        path = directory / name
        if path.parent.is_symlink() or directory.is_symlink():
            raise CanaryBlocked("R17_UNSAFE_TEMP_PATH")
        if validator:
            path.parent.mkdir(exist_ok=True)
        if path.is_symlink() or (path.exists() and not path.is_file()):
            raise CanaryBlocked("R17_UNSAFE_TEMP_PATH")
        if name not in bundle:
            if path.exists():
                path.unlink()
                changes += 1
        elif not path.exists() or path.read_bytes() != bundle[name]:
            path.write_bytes(bundle[name])
            changes += 1
    return changes


def rehearse(current: dict[str, bytes], rollback: dict[str, bytes]) -> dict:
    validate_manifests(current, rollback)
    return _rehearse(current, rollback, validator=False)


def _rehearse(current, rollback, *, validator: bool) -> dict:
    with tempfile.TemporaryDirectory(prefix="lf-m105-r17-offline-") as tmp:
        directory = Path(tmp)
        baseline_first = apply_bundle(directory, rollback, validator=validator)
        initial = state(directory, validator=validator)
        expected_rollback = {n: sha256(data) for n, data in sorted(rollback.items())}
        expected_current = {n: sha256(data) for n, data in sorted(current.items())}
        if initial != expected_rollback:
            raise CanaryBlocked("R17_ROLLBACK_PREIMAGE_MISMATCH")

        first_forward = apply_bundle(directory, current, validator=validator)
        if state(directory, validator=validator) != expected_current:
            raise CanaryBlocked("R17_LOCAL_FORWARD_PARITY_FAIL")
        second_forward = apply_bundle(directory, current, validator=validator)
        if second_forward != 0 or state(directory, validator=validator) != expected_current:
            raise CanaryBlocked("R17_LOCAL_FORWARD_REPLAY_NOT_IDEMPOTENT")

        first_restore = apply_bundle(directory, rollback, validator=validator)
        if state(directory, validator=validator) != initial:
            raise CanaryBlocked("R17_LOCAL_ROLLBACK_PARITY_FAIL")
        second_restore = apply_bundle(directory, rollback, validator=validator)
        if second_restore != 0 or state(directory, validator=validator) != initial:
            raise CanaryBlocked("R17_LOCAL_ROLLBACK_REPLAY_NOT_IDEMPOTENT")
        if (directory / "cp2_edge_bridge.ts").exists():
            raise CanaryBlocked("R17_BRIDGE_RESIDUE")
    return {
        "local_bundle_first_stage_changes": baseline_first,
        "local_forward_changes": first_forward,
        "local_forward_repeat_changes": second_forward,
        "local_rollback_changes": first_restore,
        "local_rollback_repeat_changes": second_restore,
        "source_file_sha256": expected_current,
        "rollback_file_sha256": expected_rollback,
        "local_file_rehearsal": "VERIFIED",
        "local_file_idempotency": "VERIFIED",
        "local_temporary_artifacts_retained": False,
    }


def run(read=read_existing_function, source_reader=git_bytes,
        git_head=exact_head) -> dict:
    head = git_head()
    if head == ROLLBACK_REF:
        raise CanaryBlocked("R17_HEAD_EQUALS_ROLLBACK")
    token = os.getenv("SUPABASE_ACCESS_TOKEN", "")
    before = read(token)
    if before.get("result") != "EDGE_MANAGEMENT_READ_PASS":
        raise CanaryBlocked("R17_LIVE_BEFORE_NOT_VERIFIED")
    current = {n: source_reader(head, n) for n in RUNTIME_FILES}
    rollback = {n: source_reader(ROLLBACK_REF, n) for n in ROLLBACK_FILES}
    result = rehearse(current, rollback)
    after = read(token)
    if (after.get("result") != "EDGE_MANAGEMENT_READ_PASS"
        or after.get("version") != before.get("version")
        or after.get("target") != before.get("target")):
        raise CanaryBlocked("R17_LIVE_VERSION_CHANGED_DURING_REHEARSAL")

    return {
        "schema": "LF_M105_R17_EDGE_BUNDLE_REHEARSAL_V1",
        "observed_at": datetime.now(timezone.utc).isoformat(),
        "operation_code": OPERATION,
        "target": TARGET_SLUG,
        "exact_main_sha": head,
        "rollback_git_sha": ROLLBACK_REF,
        "github_run_id": os.getenv("GITHUB_RUN_ID", "LOCAL_TEST"),
        "live_edge_version_before": before["version"],
        "live_edge_version_after": after["version"],
        "live_verify_jwt_preserved": True,
        "source_retrieval": "GIT_EXACT_COMMITS",
        "rollback_baseline_provenance": "PRIOR_LIVE_BYTE_PARITY_READBACK",
        "runtime_bundle": list(RUNTIME_FILES),
        "rollback_bundle": list(ROLLBACK_FILES),
        "method": "LOCAL_EPHEMERAL_FILE_ONLY",
        "http_management_method": "GET",
        "provider_deployment_executed": False,
        "provider_rollback_executed": False,
        "provider_idempotency_executed": False,
        "operation_effect_guard_reserved": False,
        "r17_verdict": "PARTIAL_NOT_AUTHORIZED",
        "cp2_runs_started": 0,
        **result,
    }


def main() -> int:
    try:
        receipt = run()
        code = 0
    except CanaryBlocked as exc:
        receipt = {
            "schema": "LF_M105_R17_EDGE_BUNDLE_REHEARSAL_V1",
            "result": "BLOCKED",
            "reason": str(exc),
            "provider_deployment_executed": False,
            "r17_verdict": "PARTIAL_NOT_AUTHORIZED",
            "cp2_runs_started": 0,
        }
        code = 2
    ARTIFACT.write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(json.dumps(receipt, sort_keys=True))
    return code


if __name__ == "__main__":
    sys.exit(main())
