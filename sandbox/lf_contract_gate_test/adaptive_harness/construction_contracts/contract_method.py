"""Operation-neutral construction-contract method checks.

Every step output must declare an owner discovered by interface, its inputs (bound to
earlier steps), its contract and its evidence. Nothing here is specific to one
operation: the operation is data (a step snapshot plus a candidate document).
"""
from __future__ import annotations

import re

from contract_adaptation import digest

OWNER_SELECTION = "DISCOVER_BY_INTERFACE"
INTERFACE_RE = re.compile(r"^LF_[A-Z0-9_]+_V[0-9]+$")
AUTHORITY_RE = re.compile(r"^(public|private|plataforma)\.[a-z0-9_]+")
SINGLE_FLAG_TAIL = ["step_result", "blocking_codes"]
REQUIRED_OWNER_EVIDENCE = ("owner_binding", "input_receipts")


def classify_owner(ref: str, judge_registry_refs: tuple[str, ...] = ()) -> str:
    """Classify an incumbent resolver reference: who really owns the output?"""
    if not isinstance(ref, str) or not ref.strip():
        return "OWNER_MISSING"
    if any(j in ref for j in judge_registry_refs):
        return "OWNER_IS_JUDGE_REGISTRY"
    parts = [p.strip() for p in ref.split("+")]
    if all(AUTHORITY_RE.match(p) or p.startswith("v_lf_") or p.startswith("lf_") for p in parts):
        return "OWNER_AUTHORITY_SURFACE"
    return "OWNER_NAMED_PROVIDER"


def assess_incumbent(snapshot: dict, judge_registry_refs: tuple[str, ...]) -> list[dict]:
    """Findings per incumbent step; empty list for a step means no finding."""
    out = []
    for s in snapshot["steps"]:
        findings = []
        owner = classify_owner(s.get("resolver_ref"), judge_registry_refs)
        if owner != "OWNER_AUTHORITY_SURFACE":
            findings.append(owner)
        ev = list(s.get("evidence_keys") or [])
        if s.get("input_artifact") and s["input_artifact"] in ev:
            findings.append("INPUT_IS_OWN_EVIDENCE")
        if len(ev) == 3 and ev[1:] == SINGLE_FLAG_TAIL:
            findings.append("EVIDENCE_SINGLE_FLAG")
        out.append({"step_id": s["step_id"], "owner_class": owner, "findings": findings})
    return out


def validate_candidate(snapshot: dict, candidate: dict) -> list[str]:
    """Return blocking codes; empty means every output has owner, input, contract, evidence."""
    errors: list[str] = []
    needs = {n["interface_code"]: n for n in candidate.get("interface_needs", [])}
    for code, n in needs.items():
        if not INTERFACE_RE.match(code):
            errors.append(f"INTERFACE_CODE_INVALID:{code}")
        if n.get("selection") != OWNER_SELECTION or "provider" in n:
            errors.append(f"PROVIDER_PRESELECTED:{code}")
        contract = n.get("contract")
        if not isinstance(contract, dict) or not contract.get("required_fields") \
                or n.get("contract_sha256") != digest(contract):
            errors.append(f"INTERFACE_CONTRACT_UNBOUND:{code}")
    order = [s["step_id"] for s in snapshot["steps"]]
    inc = {s["step_id"]: s for s in snapshot["steps"]}
    steps = {c["step_id"]: c for c in candidate.get("steps", [])}
    if set(steps) != set(order):
        errors.append("STEP_COVERAGE_MISMATCH:" + ",".join(sorted(set(order) ^ set(steps))))
    external = list(candidate.get("external_inputs", []))
    producer: dict[str, str] = {}
    for c in candidate.get("steps", []):
        out = c.get("output")
        if out in producer or out in external:
            errors.append(f"OUTPUT_DUPLICATE:{out}")
        producer[out] = c.get("step_id")
    produced = set(external)
    used = set()
    for sid in order:
        c = steps.get(sid)
        if c is None:
            continue
        owner = c.get("owner_interface")
        if owner not in needs:
            errors.append(f"OWNER_NOT_DISCOVERABLE:{sid}")
        used.add(owner)
        for dep in c.get("from_steps", []):
            if dep not in order or order.index(dep) >= order.index(sid):
                errors.append(f"INPUT_NOT_FROM_EARLIER_STEP:{sid}:{dep}")
        inputs = c.get("inputs") or []
        expected = external + [steps[d].get("output") for d in c.get("from_steps", []) if d in steps]
        if not inputs or any(i not in produced for i in inputs) or inputs != expected:
            errors.append(f"INPUT_UNBOUND:{sid}")
        out = c.get("output")
        if not out or out in inputs:
            errors.append(f"OUTPUT_INVALID:{sid}")
        if c.get("contract_code") != inc[sid].get("contract_code"):
            errors.append(f"CONTRACT_NOT_INCUMBENT:{sid}")
        ev = set(c.get("evidence_keys") or [])
        if not set(REQUIRED_OWNER_EVIDENCE) <= ev or not set(inc[sid]["evidence_keys"]) <= ev:
            errors.append(f"EVIDENCE_INCOMPLETE:{sid}")
        if c.get("adaptation_policy") != "LF_CONTRACT_ADAPTATION_V1":
            errors.append(f"ADAPTATION_POLICY_MISSING:{sid}")
        produced.add(out)
    for unused in sorted(set(needs) - used):
        errors.append(f"INTERFACE_NEED_UNUSED:{unused}")
    return errors
