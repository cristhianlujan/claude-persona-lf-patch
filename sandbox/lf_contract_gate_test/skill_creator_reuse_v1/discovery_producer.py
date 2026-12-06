"""SC-17 candidate: literal discovery over a pinned Git checkout; no writes."""
import hashlib
import json
import re
import subprocess

ROOTS = {
    "skills": ("skills",),
    "profiles": ("profiles",),
    "scripts": ("scripts",),
    "services": ("services", "supabase/functions"),
    "migrations": ("supabase/migrations", "gobernanza"),
    "sandbox": ("sandbox", "docs"),
}
MAX_HITS = 250
SHA40 = re.compile(r"[0-9a-f]{40}\Z")


def canonical_sha(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()).hexdigest()


def git(repo, *args, empty_ok=False):
    result = subprocess.run(["git", "-C", str(repo), *args], capture_output=True, timeout=45)
    if result.returncode and not (empty_ok and result.returncode == 1):
        raise ValueError("DISCOVERY_GIT_FAILED:" + str(result.returncode))
    return result.stdout


def discover_git(repo, revision, capabilities):
    if not isinstance(revision, str) or not SHA40.fullmatch(revision):
        raise ValueError("DISCOVERY_REVISION_INVALID")
    if git(repo, "rev-parse", "HEAD").decode().strip() != revision:
        raise ValueError("DISCOVERY_CHECKOUT_DRIFT")
    if not isinstance(capabilities, list) or not 1 <= len(capabilities) <= 12:
        raise ValueError("DISCOVERY_CAPABILITIES_INVALID")
    ids = set()
    searches, hits = [], {}
    inventory = {}
    for domain, roots in ROOTS.items():
        rows = git(repo, "ls-tree", "-r", "-z", "--full-tree", revision, "--", *roots)
        paths = {}
        for row in rows.split(b"\0"):
            if not row:
                continue
            meta, path = row.split(b"\t", 1)
            mode, kind, blob = meta.decode().split()
            if kind != "blob" or mode not in ("100644", "100755"):
                raise ValueError("DISCOVERY_UNSUPPORTED_TREE_ENTRY")
            path = path.decode("utf-8", errors="strict")
            paths[path] = blob
        inventory[domain] = paths
    for cap in capabilities:
        if not isinstance(cap, dict) or set(cap) != {"id", "need", "terms"}:
            raise ValueError("DISCOVERY_CAPABILITY_INVALID")
        cid, terms = cap["id"], cap["terms"]
        if not isinstance(cid, str) or not re.fullmatch(r"[A-Z0-9_-]{1,64}", cid) or cid in ids or not isinstance(cap["need"], str) or not cap["need"].strip():
            raise ValueError("DISCOVERY_CAPABILITY_INVALID")
        if not isinstance(terms, list) or not 1 <= len(terms) <= 12 or any(not isinstance(t, str) or not 2 <= len(t) <= 100 or t != t.strip() or any(ord(c) < 32 for c in t) for t in terms):
            raise ValueError("DISCOVERY_TERMS_INVALID")
        if len({t.casefold() for t in terms}) != len(terms):
            raise ValueError("DISCOVERY_TERMS_DUPLICATE")
        ids.add(cid)
        for domain, roots in ROOTS.items():
            paths = inventory[domain]
            for term in terms:
                # -F treats model-supplied terms as literals; -e prevents option injection.
                raw = git(repo, "grep", "-l", "-z", "-I", "-i", "-F", "-e", term, revision, "--", *roots, empty_ok=True)
                prefix = revision + ":"
                found = set()
                for entry in raw.decode("utf-8", errors="strict").split("\0"):
                    if not entry:
                        continue
                    if not entry.startswith(prefix) or entry[len(prefix):] not in paths:
                        raise ValueError("DISCOVERY_RESULT_NOT_IN_TREE")
                    found.add(entry[len(prefix):])
                found.update(path for path in paths if term.casefold() in path.casefold())
                if len(found) > MAX_HITS:
                    raise ValueError("DISCOVERY_RESULT_LIMIT:" + cid + ":" + domain)
                hit_ids = []
                for path in sorted(found):
                    blob = paths[path]
                    hit_id = canonical_sha({"path": path, "blob": blob})
                    hits[hit_id] = {"id": hit_id, "path": path, "blob_sha": blob, "source_kind": "GIT_BLOB", "readback_ref": f"git:{revision}:{path}:{blob}"}
                    hit_ids.append(hit_id)
                if len(hits) > MAX_HITS:
                    raise ValueError("DISCOVERY_TOTAL_RESULT_LIMIT")
                receipt = {"capability_id": cid, "domain": domain, "query": term, "revision": revision, "tree_file_count": len(paths), "hit_ids": hit_ids, "query_executed_completely": True}
                receipt["receipt_sha256"] = canonical_sha(receipt)
                searches.append(receipt)
    result = {"revision": revision, "capabilities": capabilities, "searches": searches, "hits": [hits[k] for k in sorted(hits)], "semantic_completeness_certified": False, "write_authorized": False}
    result["discovery_sha256"] = canonical_sha(result)
    return result
