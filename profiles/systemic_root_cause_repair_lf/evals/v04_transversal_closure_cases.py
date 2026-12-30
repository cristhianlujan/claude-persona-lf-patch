#!/usr/bin/env python3
import copy
import json
import runpy
import importlib.util
import sys
from pathlib import Path

from jsonschema import Draft7Validator

ROOT = Path(__file__).resolve().parents[1]
VALIDATORS = ROOT / "validators"
sys.path.insert(0, str(VALIDATORS))

fixture = runpy.run_path(str(ROOT / "evals" / "v03_deterministic_floor_cases.py"))
runtime_validate = fixture["runtime_validate"]
runtime_semantic_utility = fixture["runtime_semantic_utility"]
closure_proof = fixture["closure_proof"]
valid_pair = fixture["valid_pair"]

schema = json.loads((ROOT / "schemas" / "output.schema.json").read_text(encoding="utf-8"))
schema_validator = Draft7Validator(schema)
V04 = "SYSTEMIC_ROOT_CAUSE_REPAIR_LF_V0_4"


def disposition_verification(expected_result):
    return {
        "executable": True,
        "method": "Run exact-current authority and readback verification against the governed subject.",
        "expected_result": expected_result,
        "evidence_refs": ["fixture://verification/authority"],
    }


def v04_pair():
    candidate, evidence = valid_pair()
    candidate["profile_pack_id"] = V04
    candidate["repair_disposition"] = {
        "decision": "REPAIR_REQUIRED",
        "rationale": "Current evidence shows an active material failure that requires a bounded repair.",
        "evidence_refs": ["fixture://v04/failure"],
        "currentness_refs": ["fixture://v04/currentness"],
        "active_failure_present": True,
        "material_repair_justified": True,
        "verification": disposition_verification("Exact-current readback confirms the active material failure remains present."),
    }
    candidate["quantitative_decisions"] = []
    candidate["material_process_graph"] = {
        "applies": False,
        "rationale": "No lifecycle or multi-stage process is material to this lightweight fixture.",
        "nodes": [],
    }
    return candidate, evidence


def assert_schema_valid(candidate, label):
    errors = list(schema_validator.iter_errors(candidate))
    assert not errors, (label, [e.message for e in errors[:8]])


def assert_schema_invalid(candidate, label):
    errors = list(schema_validator.iter_errors(candidate))
    assert errors, (label, "expected schema failure")


def assert_runtime_pass(candidate, evidence, label):
    result = runtime_validate.validate(candidate, evidence)
    assert result["status"] == "PASS", (label, result)


def assert_runtime_code(candidate, evidence, code, label):
    result = runtime_validate.validate(candidate, evidence)
    assert result["status"] == "FAIL", (label, result)
    assert code in result["blocking_codes"], (label, code, result["blocking_codes"])


candidate, evidence = v04_pair()
assert_schema_valid(candidate, "v04_base_schema")
assert_runtime_pass(candidate, evidence, "v04_base_runtime")

missing = copy.deepcopy(candidate)
missing.pop("repair_disposition")
assert_schema_invalid(missing, "v04_disposition_schema_required")
assert_runtime_code(missing, evidence, "V04_REPAIR_DISPOSITION_REQUIRED", "v04_disposition_runtime_required")

needs, needs_evidence = v04_pair()
needs["status"] = "NEEDS_MORE_EVIDENCE"
needs["repair_disposition"] = {
    "decision": "UNDETERMINED",
    "rationale": "Current evidence is insufficient to decide whether the observed condition justifies systemic repair.",
    "evidence_refs": ["fixture://observation/cache"],
    "currentness_refs": ["fixture://currentness/cache"],
    "active_failure_present": None,
    "material_repair_justified": None,
    "verification": disposition_verification("Controlled measurement resolves whether an active material failure exists and justifies repair."),
}
needs["preferred_alternative"] = None
needs["selected_alternative"] = None
needs["residual_risks"] = []
needs["blocking_codes"] = ["NEED_CONTROLLED_MEASUREMENT"]
needs["current_uncertainties"] = [{
    "uncertainty": "Material performance impact is not established.",
    "impact": "DESIGN_BLOCKING",
    "evidence_needed": ["controlled hit/miss benchmark"],
    "design_consequence": "Cannot choose systemic repair until causal/material impact is measured.",
    "containment_ref": None,
}]
for row in needs["closure_proof"]["proof_obligations"]:
    if row["obligation_id"] == "PO-DECISION":
        row["status"] = "OPEN"
        row["evidence_ids"] = []
        row["missing_requirements"] = ["Controlled measurement required before repair disposition."]
        row["closure_basis"] = None
needs["closure_proof"]["derived_decision_closure"]["closed_obligation_ids"] = ["PO-AUTH", "PO-EVIDENCE"]
needs["closure_proof"]["derived_decision_closure"]["open_obligation_ids"] = ["PO-DECISION"]
needs["closure_proof"]["derived_decision_closure"]["handoff_ready"] = False
needs["implementation_package"]["decision_closure"]["handoff_ready"] = False
needs["implementation_package"]["decision_closure"]["open_design_decisions"] = ["Material repair disposition is unresolved."]
assert_schema_valid(needs, "v04_needs_more_evidence_schema")
assert_runtime_pass(needs, needs_evidence, "v04_needs_more_evidence_runtime")

bad_needs, bad_needs_evidence = v04_pair()
bad_needs["status"] = "NEEDS_MORE_EVIDENCE"
bad_needs["repair_disposition"] = copy.deepcopy(needs["repair_disposition"])
bad_needs["preferred_alternative"] = None
bad_needs["selected_alternative"] = None
bad_needs["residual_risks"] = []
bad_needs["blocking_codes"] = ["NEED_CONTROLLED_MEASUREMENT"]
bad_needs["current_uncertainties"] = copy.deepcopy(needs["current_uncertainties"])
# Intentional escape: the DESIGN_BLOCKING uncertainty was not translated into
# an open closure obligation, so the generic proof engine would otherwise derive ready.
assert_runtime_code(
    bad_needs, bad_needs_evidence,
    "V04_NONREADY_WITH_DERIVED_HANDOFF_READY",
    "nonready_uncertainty_cannot_escape_closure_obligations",
)

grounded = copy.deepcopy(candidate)
grounded["quantitative_decisions"] = [{
    "decision_id": "QD-1",
    "parameter": "readiness_deadline_seconds",
    "proposed_value": 30,
    "materiality": "MATERIAL",
    "affects": ["terminality", "rollback_timing"],
    "grounding_type": "EXISTING_AUTHORITY",
    "grounding_ref": "fixture://policy/readiness",
    "evidence_refs": ["fixture://policy/readiness"],
    "incident_specific_only": False,
    "closure_state": "GROUNDED",
    "precondition_ref": None,
}]
assert_schema_valid(grounded, "v04_grounded_quant_schema")
assert_runtime_pass(grounded, evidence, "v04_grounded_quant_runtime")

incident_only = copy.deepcopy(grounded)
incident_only["quantitative_decisions"][0]["incident_specific_only"] = True
assert_runtime_code(
    incident_only, evidence,
    "V04_MATERIAL_QUANT_INCIDENT_ONLY_CANNOT_CLOSE",
    "incident_only_numeric_policy_rejected",
)

open_value = copy.deepcopy(candidate)
open_value["quantitative_decisions"] = [{
    "decision_id": "QD-2",
    "parameter": "retry_deadline_seconds",
    "proposed_value": 30,
    "materiality": "MATERIAL",
    "affects": ["terminality"],
    "grounding_type": "IMPLEMENTATION_PRECONDITION",
    "grounding_ref": None,
    "evidence_refs": ["fixture://incident/single-sample"],
    "incident_specific_only": True,
    "closure_state": "PRECONDITION",
    "precondition_ref": "$.implementation_package.decision_closure.implementation_preconditions[0]",
}]
assert_runtime_code(
    open_value, evidence,
    "V04_UNGROUNDED_QUANT_VALUE_MUST_REMAIN_OPEN",
    "ungrounded_numeric_value_cannot_be_fixed",
)

process = copy.deepcopy(candidate)
process["material_process_graph"] = {
    "applies": True,
    "rationale": "A governed lifecycle is material to the selected repair.",
    "nodes": [{
        "node_id": "N-CREATE",
        "phase": "CREATE",
        "authority_refs": ["fixture://authority/create"],
        "inputs": ["request"],
        "outputs": ["candidate"],
        "state_transition": "REQUESTED -> CANDIDATE",
        "producer_refs": ["fixture://producer/create"],
        "consumer_refs": ["fixture://consumer/update"],
        "wiring_refs": ["fixture://wiring/create-update"],
        "control_refs": ["fixture://control/create"],
        "failure_recovery": "Failure remains non-promoted and retry reuses the same governed identity.",
        "disposition": "REUSE_AS_IS",
        "evidence_refs": ["fixture://readback/create"],
        "acceptance_refs": ["AC-CREATE"],
    }]
}
assert_schema_valid(process, "v04_process_graph_schema")
assert_runtime_pass(process, evidence, "v04_process_graph_runtime")

blocked_process = copy.deepcopy(process)
blocked_process["material_process_graph"]["nodes"][0]["disposition"] = "DESIGN_BLOCKING"
assert_runtime_code(
    blocked_process, evidence,
    "V04_SYSTEMIC_SPEC_WITH_BLOCKED_PROCESS_NODE",
    "blocked_process_node_prevents_ready_spec",
)

NO_REPAIR_SHARED_FIELDS = (
    "status", "profile_pack_id", "symptom", "immediate_cause", "systemic_root_cause",
    "causal_chain", "first_bad_control", "escape_control", "recurrence_evidence",
    "live_authority_packet", "execution_effect_reconciliation", "authority_contradictions",
    "repair_level", "origin_asset", "origin_operation", "owner", "current_uncertainties",
    "residual_risks", "evidence_map", "blocking_codes", "next_gate", "closure_proof",
    "repair_disposition", "quantitative_decisions", "material_process_graph",
)
REPAIR_ONLY_FIELDS = {
    "should_exist_assessment", "solution_depth", "research_assurance", "challenger_review",
    "omission_discovery", "implementation_package", "alternatives", "preferred_alternative",
    "selected_alternative", "rejected_alternatives", "falsification_results", "invariant",
    "hard_guard", "implementation_delta", "transition_plan", "rollback_plan",
    "acceptance_criteria", "historical_regressions", "planned_regressions",
}
no_repair = {key: copy.deepcopy(candidate[key]) for key in NO_REPAIR_SHARED_FIELDS}
no_repair["status"] = "NO_REPAIR_REQUIRED"
no_repair["repair_disposition"] = {
    "decision": "ALREADY_RESOLVED",
    "rationale": "Exact current source and readback prove the historical defect is no longer present.",
    "evidence_refs": ["fixture://history/defect"],
    "currentness_refs": ["fixture://current/readback"],
    "active_failure_present": False,
    "material_repair_justified": False,
    "verification": disposition_verification("Exact-current readback continues to prove the historical defect is absent and no repair is justified."),
}
no_repair["causal_chain"] = [{
    "statement": "The current readback shows the historical failure no longer occurs.",
    "status": "OBSERVED",
    "evidence_refs": ["fixture://history/defect", "fixture://current/readback"],
    "missing_evidence": [],
}]
no_repair["recurrence_evidence"] = []
no_repair["residual_risks"] = []
no_repair["blocking_codes"] = []
no_repair["repair_level"] = "UNDETERMINED"
for row in no_repair["closure_proof"]["proof_obligations"]:
    if row["obligation_id"] == "PO-DECISION":
        row["decision_refs"] = ["$.repair_disposition"]
assert not (REPAIR_ONLY_FIELDS & set(no_repair)), sorted(REPAIR_ONLY_FIELDS & set(no_repair))
assert_schema_valid(no_repair, "v04_no_repair_schema")
no_repair_gate = runtime_validate.validate(no_repair, evidence)
assert no_repair_gate["status"] == "PASS", ("v04_no_repair_runtime", no_repair_gate)
no_repair_utility = runtime_semantic_utility.evaluate(no_repair, no_repair_gate, evidence)
assert no_repair_utility["status"] == "PASS", ("v04_no_repair_semantic_utility", no_repair_utility)
assert len(no_repair["causal_chain"]) == 1
immaterial = copy.deepcopy(no_repair)
immaterial["repair_disposition"]["decision"] = "NOT_MATERIAL"
immaterial["repair_disposition"]["rationale"] = "Readback rules out a material effect on the decision."
immaterial["causal_chain"][0]["statement"] = "The observation does not affect the current decision."
assert_schema_valid(immaterial, "supported non-material disposition")
assert runtime_validate.validate(immaterial, evidence)["valid"]
for missing in (False, True):
    incomplete = copy.deepcopy(no_repair)
    if missing:
        del incomplete["causal_chain"]
        del incomplete["closure_proof"]
        closure_code = "SRCR_CLOSURE_PROOF_REQUIRED"
    else:
        incomplete["causal_chain"] = []
        incomplete["closure_proof"]["proof_obligations"] = []
        closure_code = "SRCR_PROOF_OBLIGATIONS_REQUIRED"
    assert_schema_invalid(incomplete, "missing or empty disposition evidence")
    codes = runtime_validate.validate(incomplete, evidence)["blocking_codes"]
    assert {"CAUSAL_CHAIN_INSUFFICIENT", closure_code}.issubset(codes), codes

unsupported = copy.deepcopy(no_repair)
unsupported["causal_chain"][0]["evidence_refs"] = []
assert_schema_invalid(unsupported, "unsupported disposition link")
assert_runtime_code(unsupported, evidence, "DISPOSITION_LINK_UNSUPPORTED", "unsupported disposition link")
assert no_repair["recurrence_evidence"] == []

missing_verification = copy.deepcopy(no_repair)
missing_verification["repair_disposition"].pop("verification")
assert_schema_invalid(missing_verification, "v04_no_repair_verification_schema_required")
assert_runtime_code(
    missing_verification, evidence,
    "V04_REPAIR_DISPOSITION_VERIFICATION_REQUIRED",
    "v04_no_repair_verification_runtime_required",
)

nonexecutable_verification = copy.deepcopy(no_repair)
nonexecutable_verification["repair_disposition"]["verification"]["executable"] = False
assert_schema_invalid(nonexecutable_verification, "v04_no_repair_verification_must_be_executable_schema")
assert_runtime_code(
    nonexecutable_verification, evidence,
    "V04_REPAIR_DISPOSITION_VERIFICATION_NOT_EXECUTABLE",
    "v04_no_repair_verification_must_be_executable_runtime",
)

hidden_delta = copy.deepcopy(no_repair)
hidden_delta["implementation_delta"] = [{
    "target": "fixture://should-not-change",
    "action": "Modify current behavior despite no-repair disposition.",
    "rationale": "This is intentionally invalid test data.",
    "evidence_refs": ["fixture://invalid"],
}]
assert_schema_invalid(hidden_delta, "v04_no_repair_hidden_delta_schema")
assert_runtime_code(hidden_delta, evidence, "V04_NO_REPAIR_WITH_REPAIR_DELTA", "v04_no_repair_hidden_delta_runtime")

bad_resolved = copy.deepcopy(no_repair)
bad_resolved["repair_disposition"]["active_failure_present"] = True
assert_runtime_code(
    bad_resolved, evidence,
    "V04_ALREADY_RESOLVED_WITH_ACTIVE_FAILURE",
    "already_resolved_requires_no_active_failure",
)

skill = (ROOT / "SKILL.md").read_text(encoding="utf-8")
judge = (ROOT / "judges" / "systemic_root_cause_semantic_judge.md").read_text(encoding="utf-8")
for token in (
    "NO_REPAIR_REQUIRED",
    "quantitative_decisions",
    "material_process_graph",
):
    assert token in skill, ("skill_missing", token)
for token in (
    "Current repair disposition",
    "Quantitative policy grounding",
    "Material process graph completeness",
):
    assert token in judge, ("judge_missing", token)

# V0.4 remains eligible for the same exact-bound canonical quality receipt.
quality_spec = importlib.util.spec_from_file_location("srcr_v04_quality", VALIDATORS / "validate_quality_receipt.py")
quality = importlib.util.module_from_spec(quality_spec)
assert quality_spec and quality_spec.loader
quality_spec.loader.exec_module(quality)
quality_schema = json.loads((ROOT / "schemas" / "quality_receipt.schema.json").read_text(encoding="utf-8"))
quality_schema_validator = Draft7Validator(quality_schema)

qc, qe = v04_pair()
candidate_sha = closure_proof.canonical_candidate_digest(qc).split(":", 1)[1]
invariants = [
    "SCOPE_AUTHORITY_INTEGRITY",
    "EVIDENCE_INTEGRITY",
    "CAUSAL_CLOSURE",
    "CONTRADICTION_INTEGRITY",
    "MINIMUM_SUFFICIENT_REUSE",
    "INDEPENDENT_DECISION_CLOSURE",
    "FALSIFIABILITY_REGRESSION",
]
semantic = {
    "verdict": "PASS_INDEPENDENT_SEMANTIC",
    "candidate_sha256": candidate_sha,
    "scope_packet_sha256": "d" * 64,
    "source_refs_inspected": ["fixture://v04/quality"],
    "observed_candidate_changes": [],
    "requirement_reconciliation": [],
    "change_declaration_reconciliation": [],
    "scope_conformance_reconciliation": [],
    "invariant_results": [
        {"invariant": name, "result": "PASS", "evidence_refs": ["fixture://v04/quality"], "reason": "Exact fixture condition."}
        for name in invariants
    ],
    "open_design_decisions_found": [],
    "unsupported_claims": [],
    "blocking_codes": [],
    "repair_instructions": [],
    "next_gate": "QUALITY_RECEIPT",
}
summary_errors, summary = closure_proof.validate_v03_closure(qc, qe)
assert not summary_errors, summary_errors
receipt = {
    "receipt_version": "SRCR_QUALITY_RECEIPT_V1",
    "profile_pack_id": V04,
    "profile_code": "PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF",
    "decision": "PASS_TO_QUALITY_PACK",
    "review_boundary": {
        "issuer": "CANONICAL_SRCR_MINI_JUDGE",
        "execution_mode": "INDEPENDENT_SEMANTIC_REVIEW",
        "reviewer_is_producer": False,
        "producer_context_available": False,
        "semantic_execution_receipt_ref": "fixture://v04/semantic/001",
    },
    "candidate_binding": {
        "candidate_revision": "v04-fixture-rev-1",
        "candidate_digest": closure_proof.canonical_candidate_digest(qc),
    },
    "evidence_binding": {
        "bundle_id": qe["bundle_id"],
        "bundle_digest": qe["bundle_digest"],
    },
    "semantic_binding": {
        "semantic_result_digest": quality.canonical_semantic_result_digest(semantic),
        "semantic_verdict": semantic["verdict"],
        "candidate_sha256": semantic["candidate_sha256"],
        "scope_packet_sha256": semantic["scope_packet_sha256"],
    },
    "proof_binding": {
        "required_obligation_ids": summary["required_obligation_ids"],
        "closed_obligation_ids": summary["closed_obligation_ids"],
        "open_obligation_ids": summary["open_obligation_ids"],
    },
    "blocking_codes": [],
    "issued_at": "2026-09-21T17:00:00Z",
}
assert not list(quality_schema_validator.iter_errors(receipt))
quality_result = quality.validate_quality_receipt(receipt, qc, qe, semantic)
assert quality_result["status"] == "PASS", quality_result
assert quality_result["canonical_quality_accepted"] is True


contradictory_resolved = copy.deepcopy(no_repair)
contradictory_resolved["repair_disposition"]["material_repair_justified"] = True
assert_schema_invalid(contradictory_resolved, "v04_already_resolved_repair_justified_schema")
assert_runtime_code(
    contradictory_resolved, evidence,
    "V04_ALREADY_RESOLVED_REPAIR_NOT_JUSTIFIED",
    "already_resolved_cannot_still_justify_repair",
)

contradictory_nonready = copy.deepcopy(needs)
contradictory_nonready["repair_disposition"] = {
    "decision": "REPAIR_REQUIRED",
    "rationale": "Intentional contradiction fixture: flags deny the claimed repair-required disposition.",
    "evidence_refs": ["fixture://observation/cache"],
    "currentness_refs": ["fixture://currentness/cache"],
    "active_failure_present": False,
    "material_repair_justified": False,
    "verification": disposition_verification("Exact-current verification resolves the claimed repair-required disposition."),
}
assert_schema_invalid(contradictory_nonready, "v04_nonready_repair_required_flags_schema")
assert_runtime_code(
    contradictory_nonready, needs_evidence,
    "V04_NONREADY_REPAIR_REQUIRED_NEEDS_ACTIVE_FAILURE",
    "nonready_repair_required_needs_consistent_flags",
)

print("PASS_SRCR_V04_TRANSVERSAL_CLOSURE=18/18")
