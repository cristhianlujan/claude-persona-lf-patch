"""LF_CONTRACT_ADAPTATION_V1: a consumer adapts to a changed provider instead of only rejecting.

Binding is by interface identity plus a compatibility assessment, never by an exact
provider hash/SHA. When the provider contract changed, the consumer reads the
provider's documentation (a source-bound reference with its sha256), derives the
delta, produces an adapted consumer contract and re-validates it. Rejection remains
only when the documentation does not support the adaptation.
"""
from __future__ import annotations

import hashlib
import json

COMPATIBLE = "COMPATIBLE"
ADAPTATION_REQUIRED = "ADAPTATION_REQUIRED"
INTERFACE_MISMATCH = "INTERFACE_MISMATCH"
ADAPTED = "ADAPTED"
ADAPTATION_UNSUPPORTED = "ADAPTATION_UNSUPPORTED"


def digest(obj) -> str:
    return hashlib.sha256(json.dumps(obj, sort_keys=True, ensure_ascii=False, separators=(",", ":")).encode()).hexdigest()


def _consumer_view(consumer: dict) -> dict:
    """Field the consumer needs -> (provider field it reads, expected type)."""
    mapping = consumer.get("field_map") or {}
    return {f: (mapping.get(f, f), t) for f, t in consumer["required_fields"].items()}


def assess(consumer: dict, offer: dict) -> dict:
    if consumer["interface_code"] != offer["interface_code"]:
        return {"state": INTERFACE_MISMATCH}
    fields = offer["contract"]["fields"]
    missing, retyped = [], []
    for need, (src, typ) in sorted(_consumer_view(consumer).items()):
        if src not in fields:
            missing.append(need)
        elif fields[src] != typ and (consumer.get("conversions") or {}).get(need) != [fields[src], typ]:
            retyped.append(need)
    if not missing and not retyped:
        return {"state": COMPATIBLE}
    return {"state": ADAPTATION_REQUIRED, "missing": missing, "retyped": retyped}


def adapt(consumer: dict, offer: dict) -> dict:
    """Adapt the consumer contract from the provider documentation, or explain why not."""
    first = assess(consumer, offer)
    if first["state"] != ADAPTATION_REQUIRED:
        return {"state": first["state"], "contract": consumer}
    doc = offer.get("documentation") or {}
    if not doc.get("ref") or len(str(doc.get("sha256", ""))) != 64:
        return {"state": ADAPTATION_UNSUPPORTED, "reasons": ["DOCUMENTATION_NOT_SOURCE_BOUND"]}
    renamed, converts = doc.get("field_mappings") or {}, doc.get("type_conversions") or {}
    fields = offer["contract"]["fields"]
    view = _consumer_view(consumer)
    field_map = dict(consumer.get("field_map") or {})
    conversions = dict(consumer.get("conversions") or {})
    changes, reasons = [], []
    for need in first["missing"]:
        src = view[need][0]
        new = renamed.get(src)
        if new and new in fields:
            field_map[need] = new
            changes.append({"field": need, "from": src, "to": new})
        else:
            reasons.append(f"FIELD_REMOVED_WITHOUT_DOCUMENTED_REPLACEMENT:{need}")
    for need in first["retyped"]:
        src, typ = field_map.get(need, need), view[need][1]
        pair = [fields[src], typ]
        if pair in (converts.get(src) or []):
            conversions[need] = pair
            changes.append({"field": need, "convert": pair})
        else:
            reasons.append(f"TYPE_CHANGE_WITHOUT_DOCUMENTED_CONVERSION:{need}")
    if reasons:
        return {"state": ADAPTATION_UNSUPPORTED, "reasons": reasons}
    adapted = dict(consumer, field_map=field_map, conversions=conversions)
    if assess(adapted, offer)["state"] != COMPATIBLE:
        return {"state": ADAPTATION_UNSUPPORTED, "reasons": ["ADAPTED_CONTRACT_STILL_INCOMPATIBLE"]}
    adapted["lineage"] = {
        "previous_contract_sha256": digest(consumer),
        "provider_contract_sha256": digest(offer["contract"]),
        "documentation_ref": doc["ref"],
        "documentation_sha256": doc["sha256"],
        "changes": changes,
    }
    return {"state": ADAPTED, "contract": adapted}
