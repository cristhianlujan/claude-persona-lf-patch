"""Opt-in, lossless JSON domain transport for SALY native review artifacts.

No judge invocation, counter reset, native accreditation, SQL write, or change
to the existing carrier. The existing bridge must still replay the decoded
artifact. SHA-256 uses the existing SALY Python canonical JSON contract, not
a new JCS implementation. Domain files can be stored separately.
"""
from functools import lru_cache
from hashlib import sha256
import json
from pathlib import Path
import re

from saly_creative_contract_v4 import canonical, require

SCHEMA = "SALY_REVIEW_BUNDLE_V1"
DOMAIN_SCHEMA = "SALY_REVIEW_DOMAIN_V1"
REF = "$saly_ref"
DOMAINS = ("strategy", "identity", "art_direction", "resources", "knowledge", "review", "evidence")
SCHEMA_PATH = Path(__file__).resolve().parents[1] / "sandbox_runs/saly_v04_final/saly_review_bundle_v1.schema.json"
MAX_ARTIFACT_BYTES = 8 * 1024 * 1024  # transport safety only; not the DB pin limit
MAX_MANIFEST_BYTES = 24000  # compact manifest target; DB JSONB must be separately measured
MAX_DEPTH = 64
HASH = re.compile(r"[0-9a-f]{64}")
FIELD_DOMAIN = {
    "strategy": "strategy", "brief": "strategy", "message_priority": "strategy",
    "identity": "identity", "identity_source": "identity", "cta_treatment_contract": "identity",
    "original_art_request": "art_direction", "art_response": "art_direction",
    "previous_art_response": "art_direction", "revised_art_response": "art_direction",
    "direction": "art_direction", "layers": "art_direction", "artistic_vision": "art_direction",
    "resource": "resources", "native_resource_requests": "resources",
    "knowledge": "knowledge", "anti_pattern_ai": "knowledge", "advertising_direction": "knowledge",
    "specialization": "knowledge",
    "review_request": "review", "review_response": "review", "response": "review",
    "criteria": "review", "projected_criteria": "review", "judge_findings": "review",
    "findings": "review", "preserve": "review", "correction_request": "review",
    "cycle": "evidence", "history": "evidence", "receipts": "evidence",
    "chain": "strategy",
}


def digest(value):
    return sha256(canonical(value)).hexdigest()


def _hash(value):
    return isinstance(value, str) and HASH.fullmatch(value) is not None


def _json_tree(value, depth=0):
    require(depth <= MAX_DEPTH, "SALY_BUNDLE_DEPTH")
    if type(value) is dict:
        require(all(type(k) is str for k in value) and REF not in value, "SALY_BUNDLE_RESERVED_KEY")
        for v in value.values():
            _json_tree(v, depth + 1)
    elif type(value) is list:
        for v in value:
            _json_tree(v, depth + 1)
    else:
        require(value is None or type(value) in (str, int, float, bool), "SALY_BUNDLE_JSON_TYPE")


def _validate_original(artifact):
    _json_tree(artifact)
    base = {"schema", "program_sha256", "request_sha256", "cycle", "effect_authority"}
    require(type(artifact) is dict and set(artifact) in (base, base | {"chain"})
        and artifact["schema"] == "SALY_NATIVE_REVIEW_CARRIER_V1"
        and artifact["effect_authority"] is False and _hash(artifact["program_sha256"])
        and _hash(artifact["request_sha256"]), "SALY_BUNDLE_ORIGINAL_SCHEMA")
    cycle = artifact["cycle"]
    require(type(cycle) is dict and set(cycle) == {"payload", "sha256"}
            and type(cycle["payload"]) is dict and _hash(cycle["sha256"])
            and digest(cycle["payload"]) == cycle["sha256"], "SALY_BUNDLE_ORIGINAL_CYCLE")
    p = cycle["payload"]
    require(p.get("effect_authority") is False and type(p.get("attempt")) is int
            and type(p.get("max_attempts")) is int and p["max_attempts"] == 3
            and 1 <= p["attempt"] <= 3 and type(p.get("history")) is list
            and type(p.get("receipts")) is list and len(p["history"]) == len(p["receipts"]) == p["attempt"]
            and type(p.get("remaining_attempts")) is int and p["remaining_attempts"] == 3 - p["attempt"]
            and p.get("state") in ("BLUEPRINT_REVIEW_PASS", "RETURN_TO_ART_DIRECTION",
                                  "BLUEPRINT_REVIEW_EXHAUSTED"), "SALY_BUNDLE_ATTEMPT_INTEGRITY")
    require(len(canonical(artifact)) <= MAX_ARTIFACT_BYTES, "SALY_BUNDLE_ARTIFACT_LIMIT")


@lru_cache(maxsize=1)
def _schema_validator():
    from jsonschema import Draft202012Validator
    schema = json.loads(SCHEMA_PATH.read_text(encoding="utf-8"))
    Draft202012Validator.check_schema(schema)
    return Draft202012Validator(schema)


def validate_structure(bundle):
    """Deterministic transport schema and type checks; no artistic judgment."""
    errors = sorted(_schema_validator().iter_errors(bundle), key=lambda e: tuple(map(str, e.absolute_path)))
    require(not errors, "SALY_BUNDLE_SCHEMA:" + ("/".join(map(str, errors[0].absolute_path)) if errors else ""))
    return True


def pack(artifact):
    """Return one manifest and domain documents without duplicating routed values."""
    _validate_original(artifact)
    objects = {name: {} for name in DOMAINS}

    def encode(node):
        if type(node) is list:
            return [encode(x) for x in node]
        if type(node) is not dict:
            return node
        out = {}
        for key, value in sorted(node.items()):
            domain = FIELD_DOMAIN.get(key)
            if domain is not None and type(value) in (dict, list, str):
                sha = digest(value)
                if sha not in objects[domain]:
                    objects[domain][sha] = encode(value)
                out[key] = {REF: {"domain": domain, "sha256": sha}}
            else:
                out[key] = encode(value)
        return out

    root = encode(artifact)
    domains = {name: {"schema": DOMAIN_SCHEMA, "domain": name, "objects": objects[name]}
               for name in DOMAINS if objects[name]}
    manifest = {"schema": SCHEMA, "original_sha256": digest(artifact), "root": root,
                "domains": {name: digest(doc) for name, doc in domains.items()},
                "effect_authority": False}
    bundle = {"manifest": manifest, "domains": domains}
    validate_structure(bundle)
    require(len(canonical(manifest)) <= MAX_MANIFEST_BYTES, "SALY_BUNDLE_MANIFEST_LIMIT")
    return bundle


def unpack(bundle):
    """Check all references, domain hashes, reconstructed content and exact layout."""
    validate_structure(bundle)
    manifest, domains = bundle["manifest"], bundle["domains"]
    require(len(canonical(manifest)) <= MAX_MANIFEST_BYTES, "SALY_BUNDLE_MANIFEST_LIMIT")
    require(set(manifest["domains"]) == set(domains), "SALY_BUNDLE_DOMAIN_COVERAGE")
    for name, doc in domains.items():
        require(doc["domain"] == name and digest(doc) == manifest["domains"][name],
                "SALY_BUNDLE_DOMAIN_HASH:" + name)
    active, cache = set(), {}
    expanded_bytes = 0

    def decode(node, depth=0):
        nonlocal expanded_bytes
        require(depth <= MAX_DEPTH, "SALY_BUNDLE_DEPTH")
        if type(node) is list:
            return [decode(x, depth + 1) for x in node]
        if type(node) is not dict:
            expanded_bytes += len(canonical(node))
            require(expanded_bytes <= MAX_ARTIFACT_BYTES, "SALY_BUNDLE_ARTIFACT_LIMIT")
            return node
        if REF not in node:
            return {k: decode(v, depth + 1) for k,v in node.items()}
        require(set(node) == {REF} and type(node[REF]) is dict
                and set(node[REF]) == {"domain", "sha256"}, "SALY_BUNDLE_REF_SHAPE")
        name, sha = node[REF]["domain"], node[REF]["sha256"]
        require(type(name) is str and name in domains and _hash(sha)
                and sha in domains[name]["objects"], "SALY_BUNDLE_REF_MISSING")
        key = (name, sha)
        require(key not in active, "SALY_BUNDLE_REF_CYCLE")
        if key not in cache:
            active.add(key)
            value = decode(domains[name]["objects"][sha], depth + 1)
            active.remove(key)
            require(digest(value) == sha, "SALY_BUNDLE_OBJECT_HASH")
            cache[key] = (value, len(canonical(value)))
        else:
            expanded_bytes += cache[key][1]
            require(expanded_bytes <= MAX_ARTIFACT_BYTES, "SALY_BUNDLE_ARTIFACT_LIMIT")
        return cache[key][0]

    original = decode(manifest["root"])
    _validate_original(original)
    require(digest(original) == manifest["original_sha256"], "SALY_BUNDLE_ORIGINAL_HASH")
    require(canonical(pack(original)) == canonical(bundle), "SALY_BUNDLE_NONCANONICAL_OR_UNUSED")
    # Return an ordinary JSON tree, without shared mutable nodes.
    return json.loads(canonical(original))


def _read_json(path):
    require(path.is_file() and not path.is_symlink()
            and path.stat().st_size <= MAX_ARTIFACT_BYTES, "SALY_BUNDLE_FILE")
    def unique(pairs):
        out = {}
        for k,v in pairs:
            require(k not in out, "SALY_BUNDLE_DUPLICATE_KEY")
            out[k] = v
        return out
    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique)


def write_bundle(artifact, directory):
    """Write new, separate JSON files; no overwrite or official-store activation."""
    bundle = pack(artifact)
    directory = Path(directory)
    require(not directory.exists(), "SALY_BUNDLE_OUTPUT_EXISTS")
    directory.mkdir()
    for name, doc in bundle["domains"].items():
        (directory / (name + ".json")).write_bytes(canonical(doc))
    (directory / "manifest.json").write_bytes(canonical(bundle["manifest"]))
    require(canonical(read_bundle(directory)) == canonical(artifact), "SALY_BUNDLE_DISK_READBACK")
    return bundle["manifest"]


def read_bundle(directory):
    directory = Path(directory)
    manifest = _read_json(directory / "manifest.json")
    require(type(manifest) is dict and type(manifest.get("domains")) is dict
            and all(name in DOMAINS for name in manifest["domains"]), "SALY_BUNDLE_MANIFEST_DOMAINS")
    expected = {"manifest.json"} | {name + ".json" for name in manifest["domains"]}
    require({p.name for p in directory.iterdir()} == expected, "SALY_BUNDLE_FILE_COVERAGE")
    return unpack({"manifest": manifest,
                   "domains": {name: _read_json(directory / (name + ".json")) for name in manifest["domains"]}})
