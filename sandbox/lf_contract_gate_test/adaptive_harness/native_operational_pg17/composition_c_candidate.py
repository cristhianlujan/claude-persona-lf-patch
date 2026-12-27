"""Candidate C composition adapter. Isolated fixtures only; no admission or effect port.
The existing native sandbox carrier owns dispatch, parent/child binding and judge.
Inputs must originate in its exact admitted source; these tests do not attest live R06.
"""
from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

ASSETS = Path(__file__).resolve().parents[2] / "transversal_assets"
sys.path[:0] = [str(ASSETS / "capability_selector"), str(ASSETS / "validation_report")]
from interface_catalog_v1 import discover_interface
from validation_report import ValidationReport

def digest(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":"),
                                     ensure_ascii=False, allow_nan=False).encode()).hexdigest()

def route_need(parent, need, records):
    """Pure routing proposal; caller cannot invoke or activate from this return."""
    report = ValidationReport(("continuity", "authority", "budget", "contract"), "composition-c")
    report.check("continuity", parent.get("execution_id") == need.get("execution_id")
                 and parent.get("pin") == need.get("pin")
                 and parent.get("cursor") == need.get("cursor")
                 and parent.get("cursor", 0) > parent.get("last_pass", 0),
                 "PARENT_CONTINUITY_MISMATCH", "Recover the exact active parent and cursor.")
    report.check("authority", parent.get("scope") == "PUBLIC_SOURCE_SANDBOX_NON_EFFECT"
                 and parent.get("business") == need.get("business")
                 and parent.get("effect_authority") is False and need.get("effect") == "READ_ONLY",
                 "SCOPE_OR_EFFECT_DENIED", "Use only the admitted business and read-only scope.")
    report.check("budget", type(parent.get("remaining")) is int and parent["remaining"] > 0
                 and need.get("competence") not in parent.get("ancestor_competences", []),
                 "BUDGET_OR_CYCLE", "Recover remaining budget or remove cyclic dependency.")
    report.check("contract", need.get("kind") in ("METHOD", "PROFESSIONAL_DECISION")
                 and isinstance(need.get("competence"), str) and bool(need["competence"])
                 and isinstance(need.get("input"), dict)
                 and need.get("input_sha256") == digest(need.get("input"))
                 and isinstance(need.get("requirement"), dict),
                 "NEED_CONTRACT_INVALID", "Bind the typed need and exact input digest.")
    out = {"validation": report.result(), "route": "BLOCK", "effect_authority": False,
           "responsible": parent.get("responsible")}
    if not report.passed:
        return out
    # Professional competence is explicit source-bound fixture data, never inferred by name.
    competent = need["competence"] in parent.get("competences", [])
    if competent and need["kind"] == "METHOD" and need.get("risk") == "LOW":
        return {**out, "route": "DIRECT", "need_sha256": digest(need)}
    eligible = [row for row in records if row.get("qualification") == "QUALIFIED_FIXTURE"
                and row.get("business") == parent["business"] and row.get("effect") == "READ_ONLY"
                and need["competence"] in row.get("competences", [])
                and row.get("professional") is (need["kind"] == "PROFESSIONAL_DECISION")
                and row.get("denied") is False]
    selection = discover_interface(need["requirement"], {
        "mode": "PINNED", "execution_id": parent["execution_id"],
        "consumer_scope": parent["consumer_scope"]}, eligible)
    out.update(discovery=selection, need_sha256=digest(need))
    # MULTI is never an authority; caller must resolve with existing selection policy.
    if selection["state"] != "CLEAR" or len(selection["candidates"]) != 1:
        return out
    if need["kind"] == "METHOD" and not competent:
        return out  # computation alone does not confer interpretation competence
    return {**out, "route": "SPECIALIST" if need["kind"] == "PROFESSIONAL_DECISION" else "CONSULT",
            "offer": selection["candidates"][0]}

def validate_consumption(need, result, responsible):
    """Validate the output envelope, not the child authority or professional judgment.
    The existing carrier must separately verify child terminality before this step.
    """
    r = ValidationReport(("binding", "result", "responsibility", "authority"), "composition-c-return")
    r.check("binding", result.get("need_sha256") == digest(need)
            and result.get("input_sha256") == need.get("input_sha256"),
            "RETURN_BINDING_MISMATCH", "Read the exact child result of this need.")
    r.check("result", isinstance(result.get("output"), dict)
            and result.get("output_sha256") == digest(result.get("output"))
            and result.get("disposition") in ("RECOMMENDATION", "BLOCK"),
            "RETURN_RESULT_INVALID", "Recover result and digest; preserve restrictions.")
    r.check("responsibility", result.get("consumer") == responsible
            and isinstance(result.get("producer"), str) and bool(result["producer"])
            and result.get("producer") != responsible,
            "RESPONSIBILITY_MISMATCH", "Keep the original responsible profile and distinct producer.")
    r.check("authority", result.get("effect_authority") is False,
            "RETURN_EFFECT_DENIED", "Strip effect requests; no separate authorization is granted.")
    return r.result()
