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
    def result(state, candidates=(), unresolved=()):
        return {
            "state": state,
            "candidates": list(candidates),
            "unresolved": list(unresolved),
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
    if scope == "*":
        return result("UNDETERMINED")
    catalog, refs, unresolved = [], {}, []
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
            and all(_text(s) and s != "*" for s in x["consumer_scopes"])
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
        if record.get("release_state") != "RELEASED":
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
        catalog.append({"capability_code": code, "signal_type": "interface_contract",
                        "accepted_values": [contract], "state": "AVAILABLE"})
    selection = select_capabilities(
        [{"type": "interface_contract", "value": contract}],
        catalog, {"fallback_capabilities": []},
    )
    selected = selection["selected_capabilities"]
    if not selected:
        return result("UNDETERMINED" if unresolved else selection["fallback_state"],
                      unresolved=unresolved)
    return result(selection["fallback_state"], (refs[c] for c in selected), unresolved)
