"""Candidate adapter for the existing selector; no catalog, admission or writer.
Input must come from an authenticated server-side registry/readback adapter.
Never use user/LLM-supplied catalog, domain, manifest, or activation assertions.
"""
from __future__ import annotations

import hashlib
import json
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


def _valid_need(need: Any) -> bool:
    if not isinstance(need, dict) or set(need) != {"purpose_code", "material_type", "compatibility"}:
        return False
    compatibility = need["compatibility"]
    if not isinstance(compatibility, dict) or set(compatibility) != {
        "schema_code", "schema_sha256", "payload_member"
    }:
        return False
    codes = (need["purpose_code"], need["material_type"], compatibility["schema_code"])
    return (all(isinstance(code, str) and re.fullmatch(r"[A-Z][A-Z0-9_]{1,63}", code) for code in codes)
            and _sha(compatibility["schema_sha256"]) and compatibility["payload_member"] in ("criteria", "payload"))


def _exact_signature(value: Any) -> tuple | None:
    if (isinstance(value, dict) and set(value) == {"interface_code", "contract_sha256"}
            and _text(value["interface_code"]) and len(value["interface_code"]) <= 256
            and _sha(value["contract_sha256"])):
        return value["interface_code"], value["contract_sha256"]
    return None


def _select_need(need, source, mode, execution_id, unknown):
    if not _valid_need(need) or source["context"].get("need") != need:
        return unknown("DISCOVERY_NEED_UNATTESTED")
    requirements = source.get("requirements")
    if not isinstance(requirements, list) or not 1 <= len(requirements) <= 20:
        return unknown("DISCOVERY_SIGNATURES_UNATTESTED")
    signatures = [_exact_signature(requirement) for requirement in requirements]
    if None in signatures or len(set(signatures)) != len(signatures):
        return unknown("DISCOVERY_SIGNATURES_UNATTESTED")
    groups = {key: {"records": [], "historical_references": []} for key in signatures}
    for lane in ("records", "historical_references"):
        for row in source[lane]:
            signature = _exact_signature(row.get("matched_requirement")) if isinstance(row, dict) else None
            if signature not in groups:
                return unknown("DISCOVERY_SIGNATURES_UNATTESTED")
            groups[signature][lane].append(row)

    result = {"state": "HISTORICAL_ONLY", "requirements": requirements, "candidates": [],
              "unresolved": [], "historical_refs": [], "material": [], "effect_authority": False}
    for requirement, signature in zip(requirements, signatures):
        group = groups[signature]
        if not group["records"] and not group["historical_references"]:
            return unknown("DISCOVERY_SIGNATURES_UNATTESTED")
        scoped = {**source, **group, "state": "PRESENT" if group["records"] else "HISTORICAL_ONLY"}
        selected = discover_from_readback(requirement, scoped, mode, execution_id)
        if selected["state"] not in ("CLEAR", "HISTORICAL_ONLY") or selected["unresolved"]:
            return unknown("DISCOVERY_READBACK_UNATTESTED")
        material = selected.get("material", [])
        if len(material) != len(selected["candidates"]) or any(
            item.get("material_type") != need["material_type"] or item.get("compatibility") != need["compatibility"]
            for item in material
        ):
            return unknown("DISCOVERY_MATERIAL_UNATTESTED")
        for key in ("candidates", "historical_refs"):
            result[key].extend(selected[key])
        result["material"].extend(material)
    if result["candidates"]:
        result["state"] = "CLEAR"
    return result


def _project_material(offer, material):
    if not isinstance(material, dict):
        return None
    member = material.get("payload_member")
    payload = material.get("payload")
    compatibility = material.get("compatibility")
    if (not isinstance(compatibility, dict) or compatibility.get("payload_member") != member
            or member not in ("criteria", "payload") or not isinstance(payload, (dict, list))
            or (member == "criteria" and (not isinstance(payload, list) or not 1 <= len(payload) <= 64))
            or material.get("material_digest_basis") != "SORTED_COMPACT_UTF8_JSON_V1"
            or not _sha(material.get("material_sha256")) or not _sha(material.get("material_jsonb_sha256"))):
        return None
    try:
        canonical = json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False, allow_nan=False)
        digest = hashlib.sha256(canonical.encode("utf-8")).hexdigest()
    except (ValueError, TypeError, UnicodeError):
        return None
    if digest != material["material_sha256"]:
        return None
    return {"offer": offer, member: payload,
            **{key: material.get(key) for key in ("material_type", "compatibility", "source",
               "material_sha256", "material_jsonb_sha256", "material_digest_basis")}}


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
        result = unknown(reason if _text(reason) else "DISCOVERY_SOURCE_UNATTESTED")
        # Only authenticated operation references, never selectable providers.
        info = source.get("discovery_context")
        if (state == "UNDETERMINED" and reason == "INTERFACE_EVIDENCE_MISSING"
                and source.get("records") == [] and source.get("historical_references") == []
                and isinstance(info, dict) and info.get("effect_authority") is False
                and info.get("request") == requirement and
                (_exact_signature(requirement) or
                 (isinstance(requirement, dict) and set(requirement) == {"need"}
                  and _valid_need(requirement["need"]) and context.get("need") == requirement["need"]))):
            refs = info.get("references")
            if (isinstance(refs, list) and len(refs) <= 20
                    and all(isinstance(ref, dict) and ref.get("consumer_scope") == scope
                            and ref.get("effect_authority") is False and _sha(ref.get("manifest_sha256"))
                            and all(_text(ref.get(k)) and len(ref[k]) <= limit for k, limit in
                                    (("capability_code", 128), ("version", 64), ("owner_scope", 128)))
                            for ref in refs)
                    and len({ref["capability_code"] for ref in refs}) == len(refs)):
                result["discovery_guidance"] = {
                    "references": [{k: ref[k] for k in ("capability_code", "version", "owner_scope",
                                                         "manifest_sha256", "consumer_scope")} for ref in refs],
                    "next_action": ("VERIFY_DECLARED_INTERFACE_AND_SCOPE" if refs else
                                    "VERIFY_EXECUTION_BINDING" if mode == "PINNED" else
                                    "VERIFY_OPERATION_SOURCE"),
                    "effect_authority": False,
                }
        return result
    records = source.get("records")
    historical = source.get("historical_references")
    if not isinstance(records, list) or not isinstance(historical, list):
        return unknown("DISCOVERY_SOURCE_UNATTESTED")
    if (mode == "CURRENT" and historical) or (state == "HISTORICAL_ONLY" and (records or not historical)):
        return unknown("DISCOVERY_SOURCE_UNATTESTED")
    if isinstance(requirement, dict) and set(requirement) == {"need"}:
        return _select_need(requirement["need"], source, mode, execution_id, unknown)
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
    rows_by_code = {record["capability_code"]: record for record in records}
    legacy = requirement["interface_code"] == "EVALUATION_CRITERIA_MATERIAL_V1"
    material_rows = []
    for offer in selection["candidates"]:
        row = rows_by_code[offer["capability_code"]]
        if "material_projection" in row:
            material = _project_material(offer, row["material_projection"])
            if material is None:
                return unknown("DISCOVERY_MATERIAL_UNATTESTED")
            material_rows.append(material)
        elif legacy:
            # Preserve the original wire contract for exact historical reads.
            material = row.get("evaluation_material")
            if (not isinstance(material, dict) or material.get("schema_version") != "LF_EVALUATION_CRITERIA_MATERIAL_V1"
                    or material.get("interface_code") != offer["interface_code"]
                    or material.get("contract_sha256") != offer["contract_sha256"]
                    or not isinstance(material.get("criteria"), list) or not material["criteria"]
                    or not _sha(material.get("material_sha256"))):
                return unknown("EVALUATION_MATERIAL_UNATTESTED")
            material_rows.append({
                "offer": offer, "criteria": material["criteria"], "material_sha256": material["material_sha256"],
                "material_jsonb_sha256": material.get("material_jsonb_sha256"),
                "material_digest_basis": material.get("material_digest_basis"), "source": material.get("source"),
            })
    if material_rows or legacy:
        selection["material"] = material_rows
    return selection
