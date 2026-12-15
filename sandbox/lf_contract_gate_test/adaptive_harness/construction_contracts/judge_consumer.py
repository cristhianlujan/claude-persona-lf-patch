"""Operation-neutral judge consumer: criteria from authority, strict evidence, honest review.

A judge, mini-judge or validator is a specialized consumer. It does not own its
criteria and does not accept criteria handed to it by the caller:

* it discovers the criteria provider itself through the existing interface
  discovery (EVALUATION_CRITERIA_MATERIAL_V1 for the execution's consumer
  scope) and requires exactly one current provider;
* it reads the criteria material from that provider through a reader and binds
  it to the discovered capability, manifest and consumer scope;
* it adds the pinned step contract's evidence keys as criteria.

It rejects missing, foreign and stale evidence, binds every review to the exact
evidence digest, and never turns a self-assessment into an independent
evaluation: independence is accepted only from a receipt verified by an
existing authority, never from fields the reviewer declares about itself.
"""
from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path
from typing import Callable

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "transversal_assets" / "capability_selector"))
from interface_catalog_v1 import discover_interface  # noqa: E402

CRITERIA_INTERFACE = "EVALUATION_CRITERIA_MATERIAL_V1"
REVIEW_MODES = {"DETERMINISTIC", "CURRENT_CONTEXT_ALLOWED", "INDEPENDENT_REQUIRED"}
STEP_CONTRACT_ORIGIN = "PINNED_STEP_CONTRACT_PRESENCE"
GENERIC_TEMPLATE = {"pass_condition_met", "step_contract_present", "generic_payload_rejected",
                    "required_evidence_keys_present"}


def digest(obj) -> str:
    return hashlib.sha256(json.dumps(obj, sort_keys=True, ensure_ascii=False, separators=(",", ":")).encode()).hexdigest()


def judge_findings(judge: dict) -> list[str]:
    """Structural findings on an incumbent judge row (shape and content binding)."""
    out = []
    if judge.get("shape") == "GENERIC_TEMPLATE":
        out.append("JUDGE_GENERIC_TEMPLATE")
    if judge.get("sha_kind") != "HEX64":
        out.append("JUDGE_NOT_CONTENT_BOUND")
    return out


def resolve_criteria(context: dict, records: list[dict], read_material: Callable[[dict], bytes],
                     step_contract: dict) -> tuple[list[dict], list[str]]:
    """Discover the criteria authority, read its material and add the pinned step contract."""
    found = discover_interface({"interface_code": CRITERIA_INTERFACE,
                                "contract_sha256": context.get("criteria_contract_sha256")},
                               {"mode": context.get("discovery_mode", "CURRENT"),
                                "execution_id": context.get("execution_id"),
                                "consumer_scope": context.get("consumer_scope")}, records)
    if found["state"] == "MULTI":
        return [], ["CRITERIA_AUTHORITY_AMBIGUOUS"]
    if found["state"] != "CLEAR" or len(found["candidates"]) != 1:
        return [], ["CRITERIA_NOT_FROM_AUTHORITY"]
    ref = found["candidates"][0]
    # The material digest is declared by the discovered manifest itself, and the manifest
    # must hash to the digest that discovery attested: a reader cannot swap the content.
    manifest = next((r.get("manifest") for r in records if r.get("capability_code") == ref["capability_code"]), None)
    declared = ((manifest or {}).get("materials") or {}).get(CRITERIA_INTERFACE) if isinstance(manifest, dict) else None
    if not isinstance(manifest, dict) or digest(manifest) != ref["manifest_sha256"] or not isinstance(declared, str):
        return [], ["CRITERIA_MATERIAL_UNDECLARED"]
    try:
        raw = read_material(ref)
        if hashlib.sha256(raw).hexdigest() != declared:
            # Older or altered material no longer matches the current manifest declaration.
            return [], ["STALE_OR_ALTERED_CRITERIA"]
        material = json.loads(raw)
    except (KeyError, ValueError, TypeError, OSError):
        return [], ["CRITERIA_MATERIAL_UNREADABLE"]
    errors = []
    if (not isinstance(material, dict) or material.get("capability_code") != ref["capability_code"]
            or material.get("consumer_scope") != context.get("consumer_scope")):
        errors.append("CRITERIA_NOT_FROM_AUTHORITY")
    criteria = [c for c in (material.get("criteria") if isinstance(material, dict) else None) or []
                if isinstance(c, dict) and context.get("step_id") in (c.get("applies_to") or [])]
    # The STEP: namespace and the origin tag are reserved for criteria generated here
    # from the pinned step contract; authority material cannot claim them.
    if any(str(c.get("criterion_id", "")).startswith("STEP:") or "origin" in c for c in criteria):
        errors.append("CRITERIA_RESERVED_NAMESPACE")
    if (step_contract.get("step_id") != context.get("step_id")
            or step_contract.get("contract_code") != context.get("step_contract_code")
            or digest(step_contract) != context.get("step_contract_sha256")):
        errors.append("STALE_STEP_CONTRACT")
    else:
        criteria += [{"criterion_id": f"STEP:{key}", "required_evidence": [key], "origin": STEP_CONTRACT_ORIGIN}
                     for key in step_contract.get("evidence_keys") or []]
    if not criteria:
        errors.append("CRITERIA_EMPTY")
    ids = [c.get("criterion_id") for c in criteria]
    if len(set(ids)) != len(ids) or not all(ids):
        errors.append("CRITERIA_IDS_INVALID")
    return criteria, errors


def evaluate(evidence: dict, context: dict, records: list[dict], read_material: Callable[[dict], bytes],
             step_contract: dict, judge: dict,
             deterministic_validator: Callable[[dict, dict], str] | None = None,
             verify_receipt: Callable[[dict], dict | None] | None = None) -> dict:
    """Return {verdict, errors, findings}. verdict: PASS, FAIL, BLOCKED or NOT_QUALIFIED.

    judge is the pinned judge record (its digest is pinned in the context); the review mode
    comes from it, never from the caller. deterministic_validator(criterion, payload) is the
    existing validator that decides DETERMINISTIC criteria; verify_receipt(receipt) is the
    existing authority that attests an independent review.
    """
    criteria, errors = resolve_criteria(context, records, read_material, step_contract)
    if (judge.get("step_id") != context.get("step_id") or digest(judge) != context.get("judge_sha256")):
        errors.append("STALE_JUDGE")
    if evidence.get("execution_id") != context.get("execution_id") or evidence.get("step_id") != context.get("step_id"):
        errors.append("FOREIGN_EVIDENCE")
    if evidence.get("operation_revision_sha256") != context.get("operation_revision_sha256"):
        errors.append("STALE_EVIDENCE")
    payload = evidence.get("payload") if isinstance(evidence.get("payload"), dict) else {}
    for c in criteria:
        for key in c.get("required_evidence", []):
            if payload.get(key) in (None, "", [], {}):
                errors.append(f"MISSING_EVIDENCE:{key}")
    if errors:
        return {"verdict": "BLOCKED", "errors": sorted(set(errors)), "findings": []}
    mode = judge.get("review_mode")
    if mode not in REVIEW_MODES:
        return {"verdict": "BLOCKED", "errors": ["REVIEW_MODE_UNRESOLVED"], "findings": []}
    if mode == "DETERMINISTIC":
        # Decided by the existing deterministic validator, not by declared findings.
        if deterministic_validator is None:
            return {"verdict": "BLOCKED", "errors": ["DETERMINISTIC_VALIDATOR_REQUIRED"], "findings": []}
        findings = []
        for c in criteria:
            # Presence of pinned step-contract keys was already verified above; every
            # authority criterion goes through the deterministic validator.
            presence = c.get("origin") == STEP_CONTRACT_ORIGIN
            verdict = "PASS" if presence else deterministic_validator(c, payload)
            if verdict not in ("PASS", "FAIL"):
                return {"verdict": "BLOCKED", "errors": [f"CRITERION_UNREVIEWED:{c['criterion_id']}"], "findings": findings}
            findings.append({"criterion_id": c["criterion_id"], "verdict": verdict, "by": "DETERMINISTIC_VALIDATOR"})
        return {"verdict": "FAIL" if any(f["verdict"] == "FAIL" for f in findings) else "PASS",
                "errors": [], "findings": findings}
    review = evidence.get("review") or {}
    evidence_sha = digest(payload)
    if review.get("evidence_sha256") != evidence_sha:
        return {"verdict": "BLOCKED", "errors": ["REVIEW_NOT_BOUND_TO_EVIDENCE"], "findings": []}
    if mode == "INDEPENDENT_REQUIRED":
        attested = verify_receipt(review.get("receipt")) if verify_receipt and review.get("receipt") else None
        binding = {"execution_id": context.get("execution_id"), "step_id": context.get("step_id"),
                   "operation_revision_sha256": context.get("operation_revision_sha256"),
                   "criteria_sha256": digest(criteria), "judge_sha256": context.get("judge_sha256"),
                   "step_contract_sha256": context.get("step_contract_sha256"),
                   "evidence_sha256": evidence_sha, "findings_sha256": digest(review.get("findings"))}
        if (not isinstance(attested, dict)
                or not attested.get("reviewer_identity") or not attested.get("producer_identity")
                or attested["reviewer_identity"] == attested["producer_identity"]
                or any(attested.get(k) != v for k, v in binding.items())
                or not isinstance(attested.get("model_call_count"), int) or attested["model_call_count"] < 1):
            return {"verdict": "NOT_QUALIFIED", "errors": ["INDEPENDENT_REVIEW_REQUIRED"], "findings": []}
    else:
        same = review.get("reviewer_identity") == review.get("producer_identity")
        if not same or review.get("reviewer_is_producer") is not True or review.get("producer_independence_proven") is not False:
            # Outside an attested receipt, a review is a self-assessment and must say so.
            return {"verdict": "BLOCKED", "errors": ["MISREPRESENTED_PROVENANCE"], "findings": []}
    findings, failed = [], False
    given = {f.get("criterion_id"): f for f in review.get("findings", []) if isinstance(f, dict)}
    for c in criteria:
        f = given.get(c["criterion_id"])
        if not f or f.get("verdict") not in ("PASS", "FAIL") or f.get("anchor") not in c.get("required_evidence", []):
            return {"verdict": "BLOCKED", "errors": [f"CRITERION_UNREVIEWED:{c['criterion_id']}"], "findings": findings}
        failed |= f["verdict"] == "FAIL"
        findings.append(f)
    return {"verdict": "FAIL" if failed else "PASS", "errors": [], "findings": findings}
