"""Candidate adapter for the existing selector; no catalog, admission or writer.
Input must come from an authenticated server-side registry/readback adapter.
Never use user/LLM-supplied catalog, domain, manifest, or activation assertions.
"""
from __future__ import annotations

import re
from typing import Any

from capability_selector_v1 import select_capabilities


def _sha(value: Any) -> bool:
    return isinstance(value, str) and re.fullmatch(r"[0-9a-f]{64}", value) is not None


def _text(value: Any) -> bool:
    return isinstance(value, str) and bool(value.strip()) and value == value.strip()


def discover_interface(
    requirement: dict, context: dict, records: list[dict]
) -> dict:
    """Translate verified source records into the existing typed-signal catalog.

    Exact contract digests are explicitly provided by the versioned manifest.
    Multiple compatible signatures can be declared; no inferred semver rules.
    CURRENT and PINNED attestations originate in LF_COMPONENT_READBACK_V1.
    Result is discovery only, never admission, activation, pin creation or effect.
    """
    def result(state, candidates=(), unresolved=(), historical_refs=()):
        return {
            "state": state,
            "candidates": list(candidates),
            "unresolved": list(unresolved),
            "historical_refs": list(historical_refs),
            "effect_authority": False,
        }

    if not isinstance(requirement, dict) or set(requirement) != {"interface_code", "contract_sha256"}:
        return result("INVALID_REQUIREMENT")
    interface = requirement["interface_code"]
    contract = requirement["contract_sha256"]
    if not _text(interface) or not _sha(contract):
        return result("INVALID_REQUIREMENT")
    if not isinstance(context, dict) or not isinstance(records, list):
        return result("UNDETERMINED")
    mode = context.get("mode")
    scope = context.get("consumer_scope")
    execution = context.get("execution_id")
    if mode not in ("CURRENT", "PINNED") or not _text(scope) or not _text(execution):
        return result("UNDETERMINED")
    if not re.fullmatch(r"OPERATION/[^/\s*]+", scope):
        return result("UNDETERMINED")
    catalog, refs, unresolved, historical_refs = [], {}, [], []
    seen = set()
    for record in records:
        if not isinstance(record, dict):
            return result("UNDETERMINED")
        code = record.get("capability_code")
        if not _text(code) or code in seen:
            return result("UNDETERMINED")
        seen.add(code)
        manifest = record.get("manifest")
        if not isinstance(manifest, dict) or manifest.get("capability_code") != code:
            unresolved.append({"code": code, "reason": "MANIFEST_IDENTITY_MISSING"})
            continue
        compat = manifest.get("compatibility")
        declared = compat.get("provided_interfaces") if isinstance(compat, dict) else None
        if not isinstance(declared, list):
            unresolved.append({"code": code, "reason": "INTERFACE_CONTRACT_UNDECLARED"})
            continue
        if not all(isinstance(x, dict) and set(x) == {
            "interface_code", "contract_sha256", "consumer_scopes"
        } and _text(x["interface_code"]) and _sha(x["contract_sha256"])
            and isinstance(x["consumer_scopes"], list) and x["consumer_scopes"]
            and all(_text(s) and re.fullmatch(r"OPERATION/[^/\s*]+", s) for s in x["consumer_scopes"])
            for x in declared):
            unresolved.append({"code": code, "reason": "INTERFACE_CONTRACT_INVALID"})
            continue
        if not any(x["interface_code"] == interface and x["contract_sha256"] == contract
                   and scope in x["consumer_scopes"] for x in declared):
            continue
        # Release is not activation. Exact readback identity is necessary.
        rb = record.get("readback")
        version = record.get("version")
        digest = record.get("manifest_sha256")
        if not isinstance(rb, dict) or not _text(version) or not _sha(digest) or manifest.get("version") != version:
            unresolved.append({"code": code, "reason": "REVISION_UNATTESTED"})
            continue
        release_state = record.get("release_state")
        if release_state != "RELEASED" and not (mode == "PINNED" and release_state == "RETIRED"):
            unresolved.append({"code": code, "reason": "NOT_RELEASED"})
            continue
        revision = rb.get("revision")
        activation = rb.get("activation")
        identity = rb.get("identity")
        if rb.get("key") != {"type": "CAPABILITY", "code": code} or not isinstance(revision, dict) or not isinstance(activation, dict) or not isinstance(identity, dict):
            unresolved.append({"code": code, "reason": "READBACK_INVALID"})
            continue
        expected = "ACTIVE" if mode == "CURRENT" else "PINNED"
        source = "lf_capability_current" if mode == "CURRENT" else "lf_capability_binding"
        if (identity.get("state") != "PRESENT"
            or revision.get("state") != "KNOWN" or revision.get("kind") != "CAPABILITY_VERSION"
            or revision.get("version") != version or revision.get("manifest_sha256") != digest
            or activation.get("state") != expected or activation.get("source") != source):
            unresolved.append({"code": code, "reason": "EXACT_CURRENT_OR_PIN_MISSING"})
            continue
        # Existing source adapter must bind PINNED readback to this execution,
        # not reuse a receipt from another execution.
        if record.get("mode") != mode or record.get("execution_id") != execution:
            unresolved.append({"code": code, "reason": "READBACK_CONTEXT_MISMATCH"})
            continue
        refs[code] = {
            "capability_code": code, "version": version, "manifest_sha256": digest,
            "interface_code": interface, "contract_sha256": contract,
            "mode": mode, "execution_id": execution,
        }
        if release_state == "RETIRED":
            historical_refs.append({**refs.pop(code), "historical_only": True})
            continue
        catalog.append({"capability_code": code, "signal_type": "interface_contract",
                        "accepted_values": [contract], "state": "AVAILABLE"})
    selection = select_capabilities(
        [{"type": "interface_contract", "value": contract}],
        catalog, {"fallback_capabilities": []},
    )
    selected = selection["selected_capabilities"]
    if not selected:
        state = "UNDETERMINED" if unresolved else ("HISTORICAL_ONLY" if historical_refs else selection["fallback_state"])
        return result(state, unresolved=unresolved, historical_refs=historical_refs)
    return result(selection["fallback_state"], (refs[c] for c in selected), unresolved, historical_refs)


def discover_from_readback(requirement: dict, source: Any, mode: str, execution_id: str) -> dict:
    """Consume the single LF discovery envelope without resolving it again."""
    def unknown(reason: str) -> dict:
        return {"state": "UNDETERMINED", "candidates": [], "historical_refs": [],
                "unresolved": [{"reason": reason}], "effect_authority": False}

    if not isinstance(source, dict) or source.get("schema_version") != "LF_CAPABILITY_INTERFACE_SOURCE_V1":
        return unknown("DISCOVERY_SOURCE_UNATTESTED")
    context = source.get("context")
    if (not isinstance(context, dict) or context.get("mode") != mode
            or context.get("execution_id") != execution_id):
        return unknown("READBACK_CONTEXT_MISMATCH")
    scope = context.get("consumer_scope")
    if mode not in ("CURRENT", "PINNED") or not _text(scope) or not re.fullmatch(r"OPERATION/[^/\s*]+", scope):
        return unknown("DISCOVERY_SCOPE_UNATTESTED")
    state = source.get("state")
    if state not in ("PRESENT", "HISTORICAL_ONLY"):
        reason = source.get("code")
        return unknown(reason if _text(reason) else "DISCOVERY_SOURCE_UNATTESTED")
    records = source.get("records")
    historical = source.get("historical_references")
    if not isinstance(records, list) or not isinstance(historical, list):
        return unknown("DISCOVERY_SOURCE_UNATTESTED")
    if (mode == "CURRENT" and historical) or (state == "HISTORICAL_ONLY" and (records or not historical)):
        return unknown("DISCOVERY_SOURCE_UNATTESTED")
    selection = discover_interface(requirement, context, records)
    if selection["state"] == "INVALID_REQUIREMENT":
        return selection
    if any(not isinstance(item, dict) or not _text(item.get("capability_code"))
           or not _text(item.get("version")) or not _sha(item.get("manifest_sha256"))
           or item.get("release_state") != "RETIRED" for item in historical):
        return unknown("DISCOVERY_HISTORY_UNATTESTED")
    if state == "PRESENT" and not selection["candidates"]:
        return unknown("DISCOVERY_READBACK_UNATTESTED")
    selection["historical_refs"] = [{
        "capability_code": item["capability_code"], "version": item["version"],
        "manifest_sha256": item["manifest_sha256"], **requirement,
        "mode": mode, "execution_id": execution_id, "historical_only": True,
    } for item in historical]
    if state == "HISTORICAL_ONLY":
        selection["state"] = "HISTORICAL_ONLY"
    if requirement["interface_code"] == "EVALUATION_CRITERIA_MATERIAL_V1":
        materials = {record["capability_code"]: record.get("evaluation_material") for record in records}
        selection["material"] = []
        for offer in selection["candidates"]:
            material = materials.get(offer["capability_code"])
            if (not isinstance(material, dict) or material.get("schema_version") != "LF_EVALUATION_CRITERIA_MATERIAL_V1"
                    or material.get("interface_code") != offer["interface_code"]
                    or material.get("contract_sha256") != offer["contract_sha256"]
                    or not isinstance(material.get("criteria"), list) or not material["criteria"]
                    or not _sha(material.get("material_sha256"))):
                return unknown("EVALUATION_MATERIAL_UNATTESTED")
            selection["material"].append({
                "offer": offer, "criteria": material["criteria"], "material_sha256": material["material_sha256"],
                "material_jsonb_sha256": material.get("material_jsonb_sha256"),
                "material_digest_basis": material.get("material_digest_basis"), "source": material.get("source"),
            })
    return selection
