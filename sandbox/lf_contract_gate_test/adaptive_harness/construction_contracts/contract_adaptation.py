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


def _consumer_view(consumer: dict) -> dict:
    mapping = consumer.get("field_map") or {}
    return {f: (mapping.get(f, f), t) for f, t in consumer["required_fields"].items()}


def _conversion_ok(consumer: dict, need: str, pair: list, offer: dict) -> bool:
    """A conversion counts only if it is executable and bound to this provider's documentation."""
    conv = (consumer.get("conversions") or {}).get(need)
    doc_sha = (offer.get("documentation") or {}).get("sha256")
    return (isinstance(conv, dict) and conv.get("pair") == pair and tuple(pair) in CONVERTERS
            and doc_sha and conv.get("documentation_sha256") == doc_sha)


def assess(consumer: dict, offer: dict) -> dict:
    if consumer["interface_code"] != offer["interface_code"]:
        return {"state": INTERFACE_MISMATCH}
    fields = offer["contract"]["fields"]
    missing, retyped = [], []
    for need, (src, typ) in sorted(_consumer_view(consumer).items()):
        if src not in fields:
            missing.append(need)
        elif fields[src] != typ and not _conversion_ok(consumer, need, [fields[src], typ], offer):
            retyped.append(need)
    if not missing and not retyped:
        return {"state": COMPATIBLE}
    return {"state": ADAPTATION_REQUIRED, "missing": missing, "retyped": retyped}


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


def adapt(consumer: dict, offer: dict, read_documentation: Callable[[str], bytes]) -> dict:
    """Adapt the consumer contract from verified provider documentation, or explain why not."""
    first = assess(consumer, offer)
    if first["state"] != ADAPTATION_REQUIRED:
        return {"state": first["state"], "contract": consumer}
    body, error = _verified_documentation(offer, read_documentation)
    if error:
        return {"state": ADAPTATION_UNSUPPORTED, "reasons": [error]}
    doc_sha = offer["documentation"]["sha256"]
    renamed = body.get("field_mappings") or {}
    converts = body.get("type_conversions") or {}
    examples = body.get("examples") or {}
    fields = offer["contract"]["fields"]
    view = _consumer_view(consumer)
    field_map = dict(consumer.get("field_map") or {})
    conversions = dict(consumer.get("conversions") or {})
    changes, reasons = [], []
    for need in first["missing"]:
        src = view[need][0]
        new = renamed.get(src)
        if isinstance(new, str) and new in fields:
            field_map[need] = new
            changes.append({"field": need, "from": src, "to": new})
        else:
            reasons.append(f"FIELD_REMOVED_WITHOUT_DOCUMENTED_REPLACEMENT:{need}")
    for need in sorted(set(first["retyped"]) | {n for n in first["missing"] if n in field_map}):
        src, typ = field_map.get(need, need), view[need][1]
        if src not in fields or fields[src] == typ:
            continue
        pair = [fields[src], typ]
        fn = CONVERTERS.get(tuple(pair))
        cases = examples.get(src) or []
        if pair not in (converts.get(src) or []) or fn is None or not cases:
            reasons.append(f"TYPE_CHANGE_WITHOUT_DOCUMENTED_CONVERSION:{need}")
            continue
        try:
            proven = all(fn(i) == o for i, o in cases)
        except (TypeError, ValueError):
            proven = False
        if not proven:
            reasons.append(f"CONVERSION_FAILS_DOCUMENTED_EXAMPLES:{need}")
            continue
        conversions[need] = {"pair": pair, "documentation_sha256": doc_sha}
        changes.append({"field": need, "convert": pair, "examples": len(cases)})
    if reasons:
        return {"state": ADAPTATION_UNSUPPORTED, "reasons": reasons}
    adapted = dict(consumer, field_map=field_map, conversions=conversions)
    if assess(adapted, offer)["state"] != COMPATIBLE:
        return {"state": ADAPTATION_UNSUPPORTED, "reasons": ["ADAPTED_CONTRACT_STILL_INCOMPATIBLE"]}
    adapted["lineage"] = {
        "previous_contract_sha256": digest(consumer),
        "provider_contract_sha256": digest(offer["contract"]),
        "documentation_ref": offer["documentation"]["ref"],
        "documentation_sha256": doc_sha,
        "changes": changes,
    }
    return {"state": ADAPTED, "contract": adapted}
