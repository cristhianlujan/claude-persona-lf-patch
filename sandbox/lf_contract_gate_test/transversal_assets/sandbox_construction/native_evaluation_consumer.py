"""Native cognitive tasks for the adaptive Sandbox judge (consumer only).

Harness supplies trusted context, normative obligations, discovered offers,
resolved exact source material, the frozen output, pin and native provenance.
The native worker interprets the tasks; no LLM API, discovery, source fetching,
persistence, versioning, recovery, ledger writer or effect authority here.
These are internal cognitive task payloads, not new shared LF service contracts.
"""
from __future__ import annotations

import copy
import json
from native_evaluation_plan_check import (
    check_composition, check_judgment, digest, identity, OFFER_FIELDS,
    require, text, unique_ids,
)

NEED_INSTRUCTION = (
    "Act as the native evaluation specialist, not the producer. Identify what must "
    "be evaluated from the literal purpose, actual subject, operation, stage/event, "
    "risks, available evidence and applicable obligations. Derive semantic needs "
    "before seeing a criterion catalog. Distinguish material risks, current-stage "
    "requirements and missing evidence; do not demand future artifacts. Do not "
    "select named criteria yet, assume an operation-specific rubric, or rewrite "
    "obligations. Return distinct needs with source references and an explanation."
)
COMPOSE_INSTRUCTION = (
    "Assess semantic sufficiency of the supplied discovered material for each need "
    "and obligation. Read the actual versioned criterion and method definitions, "
    "including applicability, pass/fail and evidence requirements, not names alone. "
    "Select as many or as few compatible criteria as necessary; consider alternatives "
    "and reuse without copying. Explain each selection and each excluded offered "
    "criterion. Map selections to actual needs/obligations, choose supported methods "
    "and depth, preserve evidence requirements. Report uncovered requirements as gaps "
    "rather than inventing criteria, sources, compatibility or authority. A missing "
    "mandatory requirement blocks the affected judgment. No keyword rules, fixed "
    "criterion count, global average or promotion."
)
JUDGE_INSTRUCTION = (
    "Act as the native judge using only the pinned plan and the frozen subject, "
    "not the producer's verdict. Evaluate each selected criterion against its exact "
    "definition, method, expected outcomes, applicable obligations and observed "
    "evidence. Cite actual evidence references supplied by the caller; a source "
    "locator or fixture is not proof of an actual effect. Return PASS only with "
    "all required evidence, FAIL for an evidenced material defect with impact and "
    "smallest repair, BLOCKED for missing evidence/authority. Do not omit or "
    "reclassify a selected criterion. Consolidate without averaging away defects. "
    "Do not claim independence unless the trusted provenance attests it. "
    "Do not grant execution, qualification, promotion or effect authority."
)
LEARN_INSTRUCTION = (
    "From the verified gap or judgment evidence supplied, distinguish a one-off "
    "subject defect from a reusable knowledge gap, false PASS/FAIL, or changed "
    "evaluation need. Propose only the affected learning, supporting evidence, "
    "root cause if established, and preventive change with a focused regression. "
    "If evidence is insufficient, mark BLOCKED; never promote a candidate, alter "
    "the historical pin or claim that an error was repaired. Use the existing "
    "governed EKB/update route; no automatic impact or new registry."
)


def _task(phase, instruction, inputs, response_shape):
    return {"phase": phase, "instruction": instruction,
            "input": copy.deepcopy(inputs), "response_shape": response_shape,
            "effect_authority": False}


def _criterion_key(item):
    return (identity(item["offer"]), item["criterion_ref"])


def _material_packet(material, resolved_sources):
    """Dereference only data already resolved by the authorized caller.

    No Git/network reads, no guessed content. Material locators alone are not
    enough for semantic judgment. The shared source authority attests the bytes.
    """
    require(isinstance(material, list) and isinstance(resolved_sources, dict),
            "SEMANTIC_MATERIAL_INVALID")
    packet, seen = [], set()
    for m in material:
        require(digest(m["criteria"]) == m["material_sha256"],
                "SEMANTIC_MATERIAL_DIGEST_MISMATCH")
        offer = {k: m["offer"][k] for k in OFFER_FIELDS}
        identity(offer)
        for c in m["criteria"]:
            key = _criterion_key({"offer": offer, **c})
            require(key not in seen, "SEMANTIC_MATERIAL_DUPLICATE")
            seen.add(key)
            refs = [c["source_ref"], *c["methods"], *c["required_evidence"]]
            require(all(text(ref) and ref in resolved_sources and
                        resolved_sources[ref] is not None and resolved_sources[ref] != ""
                        for ref in refs), "SEMANTIC_SOURCE_NOT_RESOLVED")
            packet.append({"offer": offer, **c,
                           "definition": resolved_sources[c["source_ref"]],
                           "method_definitions": {ref: resolved_sources[ref] for ref in c["methods"]},
                           "evidence_definitions": {ref: resolved_sources[ref] for ref in c["required_evidence"]}})
    return packet


def prepare_need(context, literal, frozen_subject, obligations):
    """First native task: identify needs independently of catalog names."""
    require(isinstance(context, dict) and text(literal) and
            isinstance(frozen_subject, dict) and
            frozen_subject["execution_id"] == context["execution_id"] and
            frozen_subject["subject_revision"] == context["subject_revision"] and
            frozen_subject["output_ref"] == context["native_proposal_ref"] and
            digest(frozen_subject["output"]) == frozen_subject["output_sha256"],
            "SEMANTIC_SUBJECT_UNATTESTED")
    unique_ids(obligations)
    return _task("IDENTIFY_NEEDS", NEED_INSTRUCTION,
                 {"context": context, "literal": literal,
                  "frozen_subject": frozen_subject, "obligations": obligations},
                 {"needs": [{"id": "local need identifier", "description": "semantic requirement",
                             "source_ref": "exact source locator"}],
                  "rationale": "material risks, stage, and why these needs suffice"})


def accept_need(native_response, obligations):
    """Normalize the native result; official obligations remain separate."""
    require(isinstance(native_response, dict) and set(native_response) == {"needs", "rationale"}
            and text(native_response["rationale"]), "SEMANTIC_NEED_RESPONSE_INVALID")
    ids = unique_ids(native_response["needs"])
    mandatory = unique_ids(obligations)
    require(bool(ids | mandatory) and not ids & mandatory,
            "SEMANTIC_NEED_IDENTITY_INVALID")
    return copy.deepcopy(native_response)


def prepare_composition(context, need_assessment, obligations, material, resolved_sources):
    """Second native task: determine sufficiency and compose variable criteria."""
    accepted = accept_need(need_assessment, obligations)
    criteria = _material_packet(material, resolved_sources)
    return _task("ASSESS_AND_COMPOSE", COMPOSE_INSTRUCTION,
                 {"context": context, "need_assessment": accepted,
                  "obligations": obligations, "discovered_criteria": criteria},
                 {"rationale": "semantic coverage and gaps",
                  "criteria": [{"offer": "exact discovered identity", "criterion_ref": "exact ref",
                                "method_ref": "supported method", "covers": ["need/obligation id"],
                                "reason": "why necessary", "depth": "contextual evaluation depth",
                                "evidence_requirements": ["exact requirement locator"]}],
                  "excluded": [{"offer": "exact discovered identity", "criterion_ref": "exact ref",
                                "reason": "why inapplicable, redundant or insufficient"}],
                  "gaps": [{"id": "uncovered need/obligation", "reason": "material gap"}]})


def accept_composition(*, context, need_assessment, obligations, discovery, material,
                       resolved_sources, native_response):
    """Use #5732; preserve native coverage/exclusion reasoning in its pinned rationale.

    Only the existing Harness may persist the returned plan and bind revisions.
    """
    accepted = accept_need(need_assessment, obligations)
    available = {_criterion_key(c) for c in _material_packet(material, resolved_sources)}
    require(isinstance(native_response, dict) and
            set(native_response) == {"rationale", "criteria", "excluded", "gaps"} and
            text(native_response["rationale"]) and
            all(isinstance(native_response[k], list) for k in ("criteria", "excluded", "gaps")),
            "SEMANTIC_COMPOSITION_RESPONSE_INVALID")
    selected = [_criterion_key(c) for c in native_response["criteria"]]
    excluded = [_criterion_key(c) for c in native_response["excluded"]]
    require(len(set(selected + excluded)) == len(selected + excluded) and
            set(selected + excluded) == available and
            all(text(c.get("reason")) for c in native_response["excluded"]),
            "SEMANTIC_APPLICABILITY_UNACCOUNTED")
    rationale = json.dumps({"need_rationale": accepted["rationale"],
                            "coverage_rationale": native_response["rationale"],
                            "excluded": native_response["excluded"]},
                           ensure_ascii=False, sort_keys=True, separators=(",", ":"))
    decision = {"rationale": rationale, "criteria": native_response["criteria"],
                "gaps": native_response["gaps"]}
    checked = check_composition(context=context, needs=accepted["needs"],
                                obligations=obligations, discovery=discovery,
                                material=material, decision=decision)
    # A gap remains a gap; never create a new criterion or grant a pin.
    return {"composition": checked, "native_decision": copy.deepcopy(decision),
            "effect_authority": False}


def prepare_judgment(pinned_composition_inputs, frozen_subject, trusted_evidence,
                     resolved_sources, independence_required=False):
    """Third native task, only after the shared Harness has supplied the exact pin."""
    require(pinned_composition_inputs.get("mode") == "PINNED", "SEMANTIC_PIN_REQUIRED")
    checked = check_composition(**pinned_composition_inputs)
    require(checked["state"] == "COMPOSITION_CONSISTENT" and checked["pinned_hash_matches"],
            "SEMANTIC_PIN_INVALID")
    plan = checked["plan"]
    ctx = plan["context"]
    require(frozen_subject["execution_id"] == ctx["execution_id"] and
            frozen_subject["subject_revision"] == ctx["subject_revision"] and
            frozen_subject["output_ref"] == ctx["native_proposal_ref"] and
            digest(frozen_subject["output"]) == frozen_subject["output_sha256"],
            "SEMANTIC_SUBJECT_UNATTESTED")
    # Progressive read: only material required by selected criteria.
    selected = []
    for c in plan["criteria"]:
        refs = [c["source_ref"], c["method_ref"], *c["evidence_requirements"]]
        require(all(text(ref) and ref in resolved_sources and
                    resolved_sources[ref] is not None and resolved_sources[ref] != ""
                    for ref in refs), "SEMANTIC_SOURCE_NOT_RESOLVED")
        selected.append({**c, "definition": resolved_sources[c["source_ref"]],
                         "method_definition": resolved_sources[c["method_ref"]],
                         "evidence_definitions": {ref: resolved_sources[ref]
                                                  for ref in c["evidence_requirements"]}})
    require(isinstance(trusted_evidence, list) and type(independence_required) is bool,
            "SEMANTIC_JUDGMENT_INPUT_INVALID")
    require(all(e["execution_id"] == ctx["execution_id"] and
                e["subject_revision"] == ctx["subject_revision"] and
                digest(e["material"]) == e["sha256"] for e in trusted_evidence),
            "SEMANTIC_EVIDENCE_UNATTESTED")
    return _task("JUDGE_PINNED_PLAN", JUDGE_INSTRUCTION,
                 {"plan": plan, "plan_sha256": checked["plan_sha256"],
                  "frozen_subject": frozen_subject, "selected_criteria": selected,
                  "trusted_evidence": trusted_evidence,
                  "independence_required": independence_required},
                 {"execution_id": "same execution", "plan_sha256": "exact pinned hash",
                  "output_sha256": "frozen output hash",
                  "judge_record_ref": "native role occurrence supplied by Harness",
                  "independent_review_claimed": False,
                  "verdict": "PASS | FAIL | BLOCKED",
                  "results": [{"offer": "exact offer", "criterion_ref": "selected ref",
                               "method_ref": "pinned method", "verdict": "PASS | FAIL | BLOCKED",
                               "reason": "evidence-based judgment", "evidence_refs": ["actual ref"],
                               "impact": "for FAIL", "repair": "focused repair for FAIL"}]})


def accept_judgment(*, pinned_composition_inputs, frozen_subject, trusted_provenance,
                    trusted_evidence, native_response, independence_required=False):
    """Use #5733, not a new verifier, writer or approval gate."""
    return check_judgment(pinned_composition_inputs=pinned_composition_inputs,
                          trusted_output=frozen_subject,
                          trusted_provenance=trusted_provenance,
                          trusted_evidence=trusted_evidence, native_result=native_response,
                          independence_required=independence_required)


def prepare_learning(verified_finding, evidence_ref):
    """Optional native gap/learning proposal; not a dependency for the first judgment.

    Caller supplies the existing verified finding and its durable evidence reference.
    No EKB insert, promotion, update or automatic impact here.
    """
    require(isinstance(verified_finding, dict) and text(evidence_ref) and
            (verified_finding.get("code") == "COVERAGE_INSUFFICIENT" or
             (verified_finding.get("state") == "JUDGMENT_CONSISTENT" and
              verified_finding.get("verdict") in ("FAIL", "BLOCKED"))),
            "SEMANTIC_LEARNING_FINDING_REQUIRED")
    return _task("PROPOSE_GOVERNED_LEARNING", LEARN_INSTRUCTION,
                 {"finding": verified_finding, "evidence_ref": evidence_ref},
                 {"disposition": "SUBJECT_REPAIR | KNOWLEDGE_GAP | BLOCKED",
                  "affected_need_or_criterion": "exact ref", "root_cause": "verified or unknown",
                  "evidence_refs": ["verified ref"], "prevention": "proposed focused change",
                  "regression": "discriminating positive/negative test",
                  "status": "CANDIDATE_ONLY"})
