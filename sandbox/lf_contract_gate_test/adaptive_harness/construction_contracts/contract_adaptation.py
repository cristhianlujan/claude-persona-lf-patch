"""LF_CONTRACT_ADAPTATION_V1: a consumer adapts to a changed provider instead of only rejecting.

Binding is by interface identity plus a compatibility assessment, never by an exact
provider hash/SHA alone. When the provider contract changed, the consumer reads the
provider documentation through an injected reader, verifies its sha256 against the
content, takes field mappings and conversions only from that verified content,
proves each conversion on the documented examples, re-assesses and records lineage.
Rejection remains only when the verified documentation does not support the change.
"""
from __future__ import annotations

import hashlib
import json
from typing import Callable

COMPATIBLE = "COMPATIBLE"
ADAPTATION_REQUIRED = "ADAPTATION_REQUIRED"
INTERFACE_MISMATCH = "INTERFACE_MISMATCH"
ADAPTED = "ADAPTED"
ADAPTATION_UNSUPPORTED = "ADAPTATION_UNSUPPORTED"

# Executable conversions (provider type -> consumer type). Generic, no provider names.
CONVERTERS: dict[tuple[str, str], Callable] = {
    ("string", "integer"): int,
    ("string", "number"): float,
    ("integer", "number"): float,
    ("integer", "string"): str,
    ("number", "string"): str,
}


def digest(obj) -> str:
    return hashlib.sha256(json.dumps(obj, sort_keys=True, ensure_ascii=False, separators=(",", ":")).encode()).hexdigest()


def _verified_documentation(offer: dict, read_documentation: Callable[[str], bytes]):
    doc = offer.get("documentation") or {}
    ref, expected = doc.get("ref"), doc.get("sha256")
    if not isinstance(ref, str) or not ref or not isinstance(expected, str) or len(expected) != 64:
        return None, "DOCUMENTATION_NOT_SOURCE_BOUND"
    try:
        content = read_documentation(ref)
    except Exception:  # reader failure is a missing source, not a pass
        return None, "DOCUMENTATION_UNREADABLE"
    if not isinstance(content, (bytes, bytearray)) or hashlib.sha256(content).hexdigest() != expected:
        return None, "DOCUMENTATION_DIGEST_MISMATCH"
    try:
        body = json.loads(content.decode("utf-8"))
    except (ValueError, UnicodeDecodeError):
        return None, "DOCUMENTATION_NOT_MACHINE_READABLE"
    if not isinstance(body, dict) or body.get("interface_code") != offer["interface_code"]:
        return None, "DOCUMENTATION_INTERFACE_MISMATCH"
    return body, None


def _proven(body: dict, src: str, pair: list) -> bool:
    """A conversion is documented in verified content, executable and passes its examples."""
    fn = CONVERTERS.get(tuple(pair))
    cases = (body.get("examples") or {}).get(src) or []
    if pair not in ((body.get("type_conversions") or {}).get(src) or []) or fn is None or not cases:
        return False
    try:
        return all(fn(i) == o for i, o in cases)
    except (TypeError, ValueError):
        return False


def assess(consumer: dict, offer: dict, read_documentation: Callable[[str], bytes] | None = None) -> dict:
    """Compatibility of a consumer contract with a provider offer.

    Field renames and type conversions the consumer carries count only when the
    provider documentation, read and digest-verified here, supports them.
    Without a verifiable documentation they are ignored (never self-certified).
    """
    if consumer["interface_code"] != offer["interface_code"]:
        return {"state": INTERFACE_MISMATCH}
    body = None
    if read_documentation is not None and (consumer.get("field_map") or consumer.get("conversions")):
        body, _ = _verified_documentation(offer, read_documentation)
    renames = (body or {}).get("field_mappings") or {}
    fields = offer["contract"]["fields"]
    missing, retyped = [], []
    for need, typ in sorted(consumer["required_fields"].items()):
        src = (consumer.get("field_map") or {}).get(need, need)
        if src != need and renames.get(need) != src:
            src = need  # undocumented rename: not trusted
        if src not in fields:
            missing.append(need)
        elif fields[src] != typ:
            conv = (consumer.get("conversions") or {}).get(need)
            pair = [fields[src], typ]
            if not (body and isinstance(conv, dict) and conv.get("pair") == pair
                    and conv.get("documentation_sha256") == offer["documentation"]["sha256"]
                    and _proven(body, src, pair)):
                retyped.append(need)
    if not missing and not retyped:
        return {"state": COMPATIBLE}
    return {"state": ADAPTATION_REQUIRED, "missing": missing, "retyped": retyped}


def adapt(consumer: dict, offer: dict, read_documentation: Callable[[str], bytes]) -> dict:
    """Adapt the consumer contract from verified provider documentation, or explain why not."""
    first = assess(consumer, offer, read_documentation)
    if first["state"] != ADAPTATION_REQUIRED:
        return {"state": first["state"], "contract": consumer}
    body, error = _verified_documentation(offer, read_documentation)
    if error:
        return {"state": ADAPTATION_UNSUPPORTED, "reasons": [error]}
    doc_sha = offer["documentation"]["sha256"]
    renamed = body.get("field_mappings") or {}
    fields = offer["contract"]["fields"]
    view = {f: (f, t) for f, t in consumer["required_fields"].items()}
    field_map = {k: v for k, v in (consumer.get("field_map") or {}).items() if renamed.get(k) == v}
    conversions = {}
    changes, reasons = [], []
    for need in first["missing"]:
        src = view[need][0]
        new = renamed.get(src)
        if field_map.get(need) == new and new in fields:
            continue
        if isinstance(new, str) and new in fields:
            field_map[need] = new
            changes.append({"field": need, "from": src, "to": new})
        else:
            reasons.append(f"FIELD_REMOVED_WITHOUT_DOCUMENTED_REPLACEMENT:{need}")
    for need, typ in sorted(consumer["required_fields"].items()):
        src = field_map.get(need, need)
        if src not in fields or fields[src] == typ:
            continue
        pair = [fields[src], typ]
        documented = pair in ((body.get("type_conversions") or {}).get(src) or []) \
            and tuple(pair) in CONVERTERS and (body.get("examples") or {}).get(src)
        if not documented:
            reasons.append(f"TYPE_CHANGE_WITHOUT_DOCUMENTED_CONVERSION:{need}")
            continue
        if not _proven(body, src, pair):
            reasons.append(f"CONVERSION_FAILS_DOCUMENTED_EXAMPLES:{need}")
            continue
        conversions[need] = {"pair": pair, "documentation_sha256": doc_sha}
        changes.append({"field": need, "convert": pair, "examples": len(body["examples"][src])})
    if reasons:
        return {"state": ADAPTATION_UNSUPPORTED, "reasons": reasons}
    adapted = dict(consumer, field_map=field_map, conversions=conversions)
    if assess(adapted, offer, read_documentation)["state"] != COMPATIBLE:
        return {"state": ADAPTATION_UNSUPPORTED, "reasons": ["ADAPTED_CONTRACT_STILL_INCOMPATIBLE"]}
    adapted["lineage"] = {
        "previous_contract_sha256": digest(consumer),
        "provider_contract_sha256": digest(offer["contract"]),
        "documentation_ref": offer["documentation"]["ref"],
        "documentation_sha256": doc_sha,
        "changes": changes,
    }
    return {"state": ADAPTED, "contract": adapted}
