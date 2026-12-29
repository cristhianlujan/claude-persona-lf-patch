#!/usr/bin/env python3
"""Negative checks for the additive Quality Pack native binding."""
import copy
import hashlib
import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "validators"))
from runtime_validate import validate
from runtime_semantic_utility import evaluate


def conservative():
    return {
        "review_id": "QUALITY-B2B-CARGA-002-CONSERVATIVE",
        "reviewed_artifact": "github://cristhianlujan/claude-persona-lf-patch@b9409cf9c703ff66942f268e00c9d61e483d34c2/sandbox/lf_contract_gate_test/edge_function_operation/fixtures/b2b_carga002_solution_candidate_v1.json",
        "verdict": "RETURN_TO_ORCHESTRATOR",
        "score_breakdown": {
            "contract_schema_compliance": 4, "evidence_integrity": 3,
            "lf_safety_governance": 4, "handoff_readiness": 3,
            "leakage_scope_control": 5, "total": 19,
        },
        "evidence_map": [{
            "area": "candidate_artifact",
            "source_ref": "github://cristhianlujan/claude-persona-lf-patch@b9409cf9c703ff66942f268e00c9d61e483d34c2/sandbox/lf_contract_gate_test/edge_function_operation/fixtures/b2b_carga002_solution_candidate_v1.json",
            "observed": "Candidate read from Git; the outcome of a rejected row is missing",
            "status": "SOURCE_READ_WITH_GAP",
        }],
        "blocking_codes": ["QUALITY_REJECTED_ROW_OUTCOME_MISSING"],
        "repair_actions": [{
            "target_worker": "ACT-0001_ORCHESTRATOR",
            "missing_or_failed_item": "Outcome of a row rejected after approval",
            "why_it_fails": "The next worker would have to invent the resulting state",
            "required_fix": "Resolve the governing rule and state the resulting state",
            "blocking_code": "QUALITY_REJECTED_ROW_OUTCOME_MISSING",
        }],
        "remaining_risks": ["Not a live backend integration test"],
        "next_gate": "ORCHESTRATOR_REPAIR_CONTEXT",
        "routing": {
            "activation_path": "ROUTER", "via": "ORCHESTRATOR",
            "pipeline_action": "RETURN_TO_ORCHESTRATOR",
            "resolution_target": "AUTHORITY_OR_CONTEXT_RESOLUTION",
        },
    }


EXEC = "supabase://public.lf_operation_execution_steps/EXEC-PROFILE-GATE2-" + "A" * 24
SHA = "8c" * 32


def favorable():
    """Dictamen favorable sobre una ejecución gobernada, con lo que el servidor leyó de ella."""
    records = {step: {"schema": "LF_REVIEWED_EXECUTION_STEP_V1", "execution_id": EXEC.rsplit("/", 1)[1],
                      "operation_code": "EJECUCION_PERFIL_LF", "execution_status": "COMPLETED", "step_order": step,
                      "step_status": "STEP_PASS_WITH_EVIDENCE", "candidate_sha256": SHA} for step in (50, 60, 70)}
    records[60]["output_contract_result"] = "PASS"
    records[70].update(review_mode="CURRENT_CONTEXT_REVIEW", verdict="PASS_REVIEWED_CURRENT_CONTEXT", blocking_codes=[])

    def gate(step, **fields):
        return {"applicable": True, "status": "PASS",
                "evidence": [{"ref": f"{EXEC}#{step}", "sha256": SHA, "observed": True}], **fields}
    payload = conservative()
    payload.update(
        reviewed_artifact=EXEC + "#50", verdict="PASS_WITH_RESTRICTIONS", blocking_codes=[], repair_actions=[],
        evidence_map=[{"area": f"paso {s}", "source_ref": f"{EXEC}#{s}", "observed": "leído", "status": "VERIFICADO"}
                      for s in (50, 60, 70)],
        quality_gate_bundle={
            "final_verdict": "PASS_WITH_RESTRICTIONS", "remaining_risks": ["Escenarios planificados, no ejecutados"],
            "gates": {
                "structural": gate(60),
                "provenance": gate(60, receipt_ref=EXEC + "#60", receipt_sha256=SHA, receipt_valid=True,
                                   raw_output_captured=True, execution_origin="GOVERNED_NATIVE_EXECUTION"),
                "semantic": gate(70, judge_mode="CURRENT_CONTEXT_REVIEW", producer_independence_proven=False,
                                 decision_supported=True, uncertainty="NONE"),
                "artifact": gate(50, exists=True, readback_ok=True, parseable=True),
                "upstream": gate(50, current=True, sha_match=True, validator_status="PASS")}})
    payload["score_breakdown"].update(contract_schema_compliance=5, total=20)
    payload["routing"].update(pipeline_action="CONTINUE_WITH_RESTRICTIONS", resolution_target="COMPOSER")
    return payload, records


def outcome(payload, records):
    sources = {}
    for step, record in records.items():
        content = json.dumps(record)
        sources[f"{EXEC}#{step}"] = {"content": content, "sha256": hashlib.sha256(content.encode()).hexdigest()}
    return validate(payload, resolved_source_refs=sources)


class ExistingJudgeTests(unittest.TestCase):
    def test_existing_judge_is_enough(self):
        self.assertEqual(outcome(*favorable()), {"valid": True, "errors": []})

    def test_what_still_blocks(self):
        def semantic(p, r): return p["quality_gate_bundle"]["gates"]["semantic"]
        cases = {
            "claims_independence": lambda p, r: semantic(p, r).update(producer_independence_proven=True),
            "no_judge_mode": lambda p, r: semantic(p, r).pop("judge_mode"),
            "uncertain": lambda p, r: semantic(p, r).update(uncertainty="UNCERTAIN"),
            "judge_did_not_run": lambda p, r: r.pop(70),
            "judge_did_not_pass": lambda p, r: r[70].update(verdict="BLOCKED"),
            "judge_with_blockers": lambda p, r: r[70].update(blocking_codes=["X"]),
            "execution_open": lambda p, r: r[50].update(execution_status="IN_PROGRESS"),
            "output_not_valid": lambda p, r: r[60].update(output_contract_result="FAIL"),
            "other_version": lambda p, r: r[50].update(candidate_sha256="0" * 64),
            "record_of_another_execution": lambda p, r: r[50].update(execution_id="EXEC-PROFILE-GATE2-" + "B" * 24),
            "other_artifact": lambda p, r: p.update(reviewed_artifact="supabase://public.otra/1"),
            "low_score": lambda p, r: p["score_breakdown"].update(contract_schema_compliance=4, total=19),
        }
        for name, change in cases.items():
            payload, records = favorable()
            change(payload, records)
            with self.subTest(name):
                self.assertFalse(outcome(payload, records)["valid"])

    def test_evidence_only_from_the_server(self):
        payload, _ = favorable()
        self.assertFalse(validate(payload)["valid"])
        self.assertFalse(validate(payload, resolved_source_refs={EXEC + "#50": {"content": "{}", "sha256": "0" * 64}})["valid"])

    def test_published_rule_from_the_server(self):
        ref = "supabase://saly.nucleo_regla_versiones/CASO-INVENTADO-001@2"
        row = {"schema": "LF_RULE_SOURCE_V1", "ref": ref, "state": "PUBLICADA", "text": "x",
               "sha256": "7a" * 32, "current": True}

        def run(row, declared="7a" * 32, gate="semantic"):
            payload, records = favorable()
            content = json.dumps(row)
            sources = {ref: {"content": content, "sha256": hashlib.sha256(content.encode()).hexdigest()}}
            for step, record in records.items():
                text = json.dumps(record)
                sources[f"{EXEC}#{step}"] = {"content": text, "sha256": hashlib.sha256(text.encode()).hexdigest()}
            payload["evidence_map"].append({"area": "regla", "source_ref": ref, "observed": "leída", "status": "VERIFICADO"})
            payload["quality_gate_bundle"]["gates"][gate]["evidence"].append(
                {"ref": ref, "sha256": declared, "observed": True})
            return validate(payload, resolved_source_refs=sources)
        self.assertEqual(run(row), {"valid": True, "errors": []})
        self.assertFalse(run(row, declared="0" * 64)["valid"])
        self.assertFalse(run({**row, "ref": ref + "1"})["valid"])
        self.assertFalse(run({**row, "current": False}, gate="upstream")["valid"])

    def test_raw_binding(self):
        self.assertIn("SOURCE_SHA_MISMATCH:raw_output", validate(conservative(), raw_output_sha256="0" * 64)["errors"])


class QualityNativeGateTests(unittest.TestCase):
    def test_utility_is_not_an_independent_judge(self):
        outcome = evaluate(conservative(), {"status": "PASS"})
        self.assertEqual(outcome["status"], "PASS")
        self.assertIs(outcome["independent_review_executed"], False)

    def test_conservative_return_is_structurally_valid_not_pass(self):
        self.assertEqual(validate(conservative()), {"valid": True, "errors": []})

    def test_broken_score(self):
        payload = conservative()
        payload["score_breakdown"]["total"] = 25
        self.assertIn("QUALITY_SCORE_TOTAL_MISMATCH", validate(payload)["errors"])

    def test_direct_route_is_rejected(self):
        payload = conservative()
        payload["routing"]["target_profile"] = "PERFIL-QUALITY-PACK"
        self.assertFalse(validate(payload)["valid"])

    def test_missing_repair_action_is_rejected(self):
        payload = conservative()
        payload["repair_actions"] = []
        self.assertIn("QUALITY_RETURN_REPAIR_ACTION_REQUIRED", validate(payload)["errors"])

    def test_unsupported_evidence_is_not_silent_pass(self):
        payload = conservative()
        payload["evidence_map"] = [{"area": "missing", "source_ref": "pass", "observed": "", "status": "PASS"}]
        self.assertFalse(validate(payload)["valid"])

    def test_positive_verdict_requires_gov037_bundle(self):
        payload = conservative()
        payload["verdict"] = "PASS_TO_COMPOSER"
        payload["score_breakdown"] = {
            "contract_schema_compliance": 5, "evidence_integrity": 5,
            "lf_safety_governance": 5, "handoff_readiness": 5,
            "leakage_scope_control": 5, "total": 25,
        }
        payload["blocking_codes"] = []
        payload["repair_actions"] = []
        payload["routing"]["pipeline_action"] = "CONTINUE"
        payload["routing"]["resolution_target"] = "COMPOSER"
        self.assertIn("QUALITY_GOV037_FULL_GATE_BUNDLE_REQUIRED", validate(payload)["errors"])
        payload["quality_gate_bundle"] = {
            "final_verdict": "PASS_TO_COMPOSER",
            "gates": {name: {"applicable": True, "status": "PASS", "evidence": [{"ref": "fake", "sha256": "a" * 64}]}
                      for name in ("structural", "provenance", "semantic", "artifact", "upstream")},
        }
        self.assertFalse(validate(payload)["valid"])


if __name__ == "__main__":
    unittest.main()
