"""Isolated updater. The adapter owns trusted receipts, atomic CAS and rollback."""
import hashlib
import json
import re
from pathlib import PurePosixPath
from sandbox.lf_contract_gate_test.transversal_assets.validation_report.validation_report import ValidationReport


def digest(obj):
    return hashlib.sha256(json.dumps(obj, sort_keys=True, separators=(',', ':')).encode()).hexdigest()


def inventory(report, domain, tree):
    valid = isinstance(tree, dict) and bool(tree)
    report.check(domain, valid, "READ_FULL_TREE")
    if not valid:
        return
    for key in ("manifest.json", "SKILL.md"):
        report.check(domain, key in tree, "RESTORE_ENTRYPOINT", key)
    for path, sha in tree.items():
        report.check(domain, isinstance(path, str) and bool(path) and
                     not path.startswith("/") and "\\" not in path and
                     str(PurePosixPath(path)) == path and path != "." and
                     ".." not in PurePosixPath(path).parts, "REJECT_UNSAFE_PATH", path)
        report.check(domain, isinstance(sha, str) and re.fullmatch("[0-9a-f]{40}", sha)
                     and sha != "0"*40, "REFETCH_BLOB", path)


def plan(profile, previous, published, head, policy):
    """Paths are relative to the profile. Rules are obtained from the pinned authority."""
    report = ValidationReport(["identity", "before", "after", "main", "policy"])
    report.check("identity", isinstance(profile, str) and bool(profile.strip()), "RESOLVE_PROFILE")
    for domain, tree in (("before", previous), ("after", published), ("main", head)):
        inventory(report, domain, tree)
    report.check("main", published == head, "REFRESH_MERGE_READBACK")
    report.check("policy", isinstance(policy, dict) and bool(policy), "LOAD_PINNED_RULES")
    for path, rule in (policy.items() if isinstance(policy, dict) else []):
        report.check("policy", isinstance(rule, dict) and
                     rule.get("impact") in ("document", "functional", "structural")
                     and isinstance(rule.get("checks"), list) and
                     all(isinstance(c, str) and c.strip() for c in rule["checks"]) and
                     (rule["impact"] != "functional" or rule["checks"]), "FIX_DOMAIN_COVERAGE", path)
    report.raise_if_failed()
    delta = sorted(k for k in previous.keys() | published.keys() if previous.get(k) != published.get(k))
    modes = {policy.get(k, {}).get("impact", "structural") for k in delta}
    mode = ("full" if "structural" in modes else "differential" if "functional" in modes else "reuse")
    checks = sorted({c for k in delta for c in policy.get(k, {}).get("checks", [])})
    return dict(profile=profile, before=digest(previous), after=digest(published),
                entry=published["SKILL.md"], policy=digest(policy), delta=delta,
                mode=mode, checks=checks)


def reconcile(adapter, execution, profile):
    """Replay in the same operation. Never grants authority, changes runtime or merges code."""
    source = adapter.read_verified(execution, profile)
    if not source:
        return "RECOVER_SOURCE_AUTHORITY"
    target = plan(profile, **source)
    token = digest([execution, target])
    if adapter.terminal_verified(token, target) is True:
        return "ALREADY_RECONCILED"
    proof = adapter.qualify(token, target)
    if adapter.verify_qualification(token, target, proof) is not True:
        return "REQUALIFY_" + target["mode"].upper()
    # Adapter transaction holds the revision lock, validates before/after and
    # authority again, and rolls back automatically unless commit succeeds.
    with adapter.transaction(token, target) as tx:
        if tx.compare_and_lock() is not True:
            return "REFETCH_AFTER_CONCURRENT_UPDATE"
        tx.bind_formalization(proof)
        tx.sync_descriptor()
        report = ValidationReport(["formalization", "selector", "source", "executor", "runtime"])
        for key, action in (("formalization", "REBIND_RECEIPT"), ("selector", "RESYNC_SELECTOR"),
                            ("source", "VERIFY_SOURCE_ELIGIBILITY"), ("executor", "VERIFY_ADMISSION"),
                            ("runtime", "RESTORE_RUNTIME_STATE")):
            report.run_domain(key, lambda r: r.check(key, tx.verify(key) is True, action))
        report.raise_if_failed()
        tx.commit()
    if adapter.terminal_verified(token, target) is not True:
        return "RECONCILE_COMMIT_RECEIPT"
    return "RETURN_TO_SAME_EXECUTION"


def git_inventory(revision, slug):
    """Read the whole directory at an immutable revision, including deleted paths by diff."""
    import subprocess
    if not re.fullmatch("[0-9a-f]{40}", revision) or not re.fullmatch("[a-z][a-z0-9_]*", slug):
        raise ValueError("RESOLVE_EXACT_REVISION_AND_SLUG")
    prefix = f"profiles/{slug}/"
    data = subprocess.check_output(["git", "ls-tree", "-rz", revision, "--", prefix])
    files = {}
    for line in data.split(b"\0"):
        if not line:
            continue
        meta, path = line.decode().split("\t", 1)
        mode, kind, sha = meta.split()
        if mode not in ("100644", "100755") or kind != "blob" or not path.startswith(prefix):
            raise ValueError("CHECK_UNSUPPORTED_TREE_ENTRY:" + path)
        files[path[len(prefix):]] = sha
    return files


def readback(profile, slug, qualified, merged, main, policy):
    return plan(profile, *(git_inventory(ref, slug) for ref in (qualified, merged, main)), policy)
