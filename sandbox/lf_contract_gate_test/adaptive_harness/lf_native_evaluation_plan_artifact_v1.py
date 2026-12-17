"""LF_NATIVE_EVALUATION_PLAN_ARTIFACT_V1: compact, immutable plan material.

Integration adapter for the existing ARTIFACT typed pin. Not a judge, catalog,
private transport, pin writer, or source authority. The caller supplies actual
CURRENT/PINNED readback from the existing modular authority. No inference of
historical eligibility from a current response. No provider or criterion fixed.

Persist content_utf8 exactly, content_sha256 over UTF-8 bytes. plan_sha256 uses
the published composition validator's digest, not the database envelope digest.
The exact schema source revision is declared by the operation contract.
"""
import hashlib
import json

from native_evaluation_plan_check import check_composition, digest, identity, require, sha
from native_evaluation_consumer import _discovered_material

SCHEMA_VERSION = "LF_NATIVE_EVALUATION_PLAN_ARTIFACT_V1"
ARTIFACT_TYPE = "NATIVE_EVALUATION_PLAN"
# Existing typed pin writer's maximum UTF-8 content size (not a criterion limit).
PIN_CONTENT_MAX_BYTES = 16000


def _canonical(x):
    return json.dumps(x, sort_keys=True, separators=(",", ":"), ensure_ascii=False, allow_nan=False)


def _material_refs(material):
    refs = {}
    for m in material:
        k = identity(m["offer"])
        require(k not in refs and digest(m["criteria"]) == m["material_sha256"],
                "PLAN_ARTIFACT_MATERIAL_INVALID")
        refs[k] = {"offer": dict(zip(("capability_code", "version", "manifest_sha256",
                    "interface_code", "contract_sha256"), k)),
                   "material_sha256": m["material_sha256"]}
    return [refs[k] for k in sorted(refs)]


def freeze_plan(*, context, needs, obligations, discovery, material, decision):
    """After native composition, retain exact plan and source identities only.

    Material definitions and discovery envelopes are re-read by the existing
    source authority, not redundantly copied into the pin. The original plan
    preserves selected methods, coverage, evidence and rationale. No pin is
    created by this function.
    """
    actual = _discovered_material(context, discovery, "CURRENT")
    require(_material_refs(actual) == _material_refs(material), "PLAN_ARTIFACT_SOURCE_MISMATCH")
    checked = check_composition(context=context, needs=needs, obligations=obligations,
                                discovery=discovery, material=actual, decision=decision)
    require(checked["state"] == "COMPOSITION_CONSISTENT", "PLAN_ARTIFACT_COMPOSITION_BLOCKED")
    packet = {"schema_version": SCHEMA_VERSION, "plan": checked["plan"],
              "plan_sha256": checked["plan_sha256"],
              "requirements": [b["requirement"] for b in discovery],
              "material_refs": _material_refs(actual)}
    raw = _canonical(packet)
    require(len(raw.encode("utf-8")) <= PIN_CONTENT_MAX_BYTES, "PLAN_ARTIFACT_REQUIRES_LARGER_AUTHORIZED_CARRIER")
    return {"artifact_type": ARTIFACT_TYPE, "content_utf8": raw,
            "content_sha256": hashlib.sha256(raw.encode("utf-8")).hexdigest(),
            "plan_sha256": checked["plan_sha256"], "effect_authority": False}


def restore_plan(*, content_utf8, content_sha256, execution_id, pinned_discovery):
    """Reconstruct existing judge input from exact pin and real historical readback.

    The carrier has to authenticate the execution and verify the DB envelope
    before supplying content. This validates bytes and consistency, not native
    provenance, binding authority or source authenticity. No new plan is made.
    """
    require(isinstance(content_utf8, str) and sha(content_sha256)
            and len(content_utf8.encode("utf-8")) <= PIN_CONTENT_MAX_BYTES
            and hashlib.sha256(content_utf8.encode("utf-8")).hexdigest() == content_sha256,
            "PLAN_ARTIFACT_CONTENT_DRIFT")
    try:
        packet = json.loads(content_utf8)
        require(isinstance(packet, dict) and set(packet) ==
                {"schema_version", "plan", "plan_sha256", "requirements", "material_refs"}
                and packet["schema_version"] == SCHEMA_VERSION
                and _canonical(packet) == content_utf8, "PLAN_ARTIFACT_SCHEMA_INVALID")
        plan = packet["plan"]
        require(isinstance(plan, dict) and set(plan) ==
                {"context", "needs", "obligations", "rationale", "criteria"}
                and sha(packet["plan_sha256"]) and digest(plan) == packet["plan_sha256"]
                and plan["context"]["execution_id"] == execution_id,
                "PLAN_ARTIFACT_PLAN_DRIFT")
        require(isinstance(pinned_discovery, list)
                and [b["requirement"] for b in pinned_discovery] == packet["requirements"],
                "PLAN_ARTIFACT_REQUIREMENT_DRIFT")
        material = _discovered_material(plan["context"], pinned_discovery, "PINNED")
        require(_material_refs(material) == packet["material_refs"], "PLAN_ARTIFACT_SOURCE_MISMATCH")
        inputs = {"context": plan["context"], "needs": plan["needs"], "obligations": plan["obligations"],
                  "discovery": pinned_discovery, "material": material,
                  "decision": {"rationale": plan["rationale"], "criteria": plan["criteria"], "gaps": []},
                  "mode": "PINNED", "expected_plan_sha256": packet["plan_sha256"]}
        verified = check_composition(**inputs)
        require(verified["state"] == "COMPOSITION_CONSISTENT" and verified["pinned_hash_matches"]
                and verified["plan"] == plan, "PLAN_ARTIFACT_RECOVERY_BLOCKED")
        return inputs
    except (KeyError, TypeError, AttributeError) as exc:
        raise ValueError("PLAN_ARTIFACT_SCHEMA_INVALID") from exc
