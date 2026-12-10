"""Focused tests of the new cognitive handoff, not a native invocation."""
import sys
import unittest
from pathlib import Path

ASSETS = Path(__file__).resolve().parents[1] / "transversal_assets"
sys.path.insert(0, str(ASSETS / "sandbox_construction"))
sys.path.insert(0, str(ASSETS / "capability_selector"))
from native_evaluation_consumer import (prepare_need, accept_need, prepare_composition,
    accept_composition, prepare_judgment, accept_judgment, prepare_learning)
from native_evaluation_plan_check import digest, check_composition
from test_native_evaluation_plan_check import fixture, judgment_fixture


def composition_fixture(n=3):
    x = fixture(n)
    assessment = {"needs": x["needs"], "rationale": "native fixture"}
    sources = {}
    for c in x["material"][0]["criteria"]:
        sources[c["source_ref"]] = {"applies": "fixture", "pass_if": "fixture"}
        sources.update({k: "fixture method" for k in c["methods"]})
        sources.update({k: "fixture evidence" for k in c["required_evidence"]})
    response = {**x["decision"], "excluded": []}
    return x, assessment, sources, response


class CognitiveHandoff(unittest.TestCase):
    def test_need_precedes_catalog(self):
        x = judgment_fixture()
        task = prepare_need(x["pinned_composition_inputs"]["context"], "fixture literal",
                            x["trusted_output"], x["pinned_composition_inputs"]["obligations"])
        self.assertEqual(task["phase"], "IDENTIFY_NEEDS")
        self.assertNotIn("discovered_criteria", task["input"])
        self.assertFalse(task["effect_authority"])
        self.assertEqual(accept_need({"needs": [], "rationale": "only obligations"},
                                     task["input"]["obligations"])["needs"], [])

    def test_composition_contains_actual_definitions(self):
        x, a, sources, response = composition_fixture()
        task = prepare_composition(x["context"], a, x["obligations"], x["material"], sources)
        self.assertEqual(task["input"]["discovered_criteria"][0]["definition"]["applies"], "fixture")
        sources.pop(x["material"][0]["criteria"][0]["source_ref"])
        with self.assertRaisesRegex(ValueError, "SEMANTIC_SOURCE_NOT_RESOLVED"):
            prepare_composition(x["context"], a, x["obligations"], x["material"], sources)

    def test_exclusions_persist_as_rationale_and_gap_blocks(self):
        x, a, sources, response = composition_fixture()
        c = response["criteria"].pop(0)
        response["excluded"] = [{"offer": c["offer"], "criterion_ref": c["criterion_ref"],
                                 "reason": "fixture exclusion"}]
        response["gaps"] = [{"id": c["covers"][0], "reason": "fixture gap"}]
        kwargs = dict(context=x["context"], need_assessment=a, obligations=x["obligations"],
                      discovery=x["discovery"], material=x["material"], resolved_sources=sources,
                      native_response=response)
        out = accept_composition(**kwargs)
        self.assertEqual(out["composition"]["code"], "COVERAGE_INSUFFICIENT")
        self.assertIn("fixture exclusion", out["native_decision"]["rationale"])
        response["excluded"] = []
        with self.assertRaisesRegex(ValueError, "SEMANTIC_APPLICABILITY_UNACCOUNTED"):
            accept_composition(**kwargs)

    def test_handoff_reuses_existing_composition(self):
        x, a, sources, response = composition_fixture()
        out = accept_composition(context=x["context"], need_assessment=a,
                                  obligations=x["obligations"], discovery=x["discovery"],
                                  material=x["material"], resolved_sources=sources, native_response=response)
        self.assertEqual(out["composition"]["state"], "COMPOSITION_CONSISTENT")
        self.assertFalse(out["composition"]["pin_created"])

    def test_judge_task_requires_pin_and_reads_selected_material(self):
        x = judgment_fixture()
        pin = x["pinned_composition_inputs"]
        sources = {}
        for c in pin["material"][0]["criteria"]:
            sources[c["source_ref"]] = "fixture criterion"
            sources.update({k: "fixture method" for k in c["methods"]})
            sources.update({k: "fixture evidence" for k in c["required_evidence"]})
        task = prepare_judgment(pin, x["trusted_output"], x["trusted_evidence"], sources)
        self.assertEqual(task["phase"], "JUDGE_PINNED_PLAN")
        self.assertEqual(len(task["input"]["selected_criteria"]), 3)
        with self.assertRaisesRegex(ValueError, "SEMANTIC_PIN_REQUIRED"):
            prepare_judgment(fixture(), x["trusted_output"], x["trusted_evidence"], sources)

    def test_judgment_delegates_to_published_validator(self):
        x = judgment_fixture()
        result = accept_judgment(pinned_composition_inputs=x["pinned_composition_inputs"],
            frozen_subject=x["trusted_output"], trusted_provenance=x["trusted_provenance"],
            trusted_evidence=x["trusted_evidence"],
            native_response={k: x["native_result"][k] for k in
                             ("independent_review_claimed", "verdict", "results")})
        self.assertEqual(result["state"], "JUDGMENT_CONSISTENT")
        self.assertFalse(result["native_execution_attested"])
        with self.assertRaisesRegex(ValueError, "SEMANTIC_JUDGMENT_RESPONSE_INVALID"):
            accept_judgment(pinned_composition_inputs=x["pinned_composition_inputs"],
                frozen_subject=x["trusted_output"], trusted_provenance=x["trusted_provenance"],
                trusted_evidence=x["trusted_evidence"], native_response=x["native_result"])

    def test_contextual_requirement_is_not_an_invented_source_locator(self):
        x = judgment_fixture()
        pin = x["pinned_composition_inputs"]
        pin["decision"]["criteria"][0]["evidence_requirements"].append("contextual requirement")
        current = fixture()
        current["decision"]["criteria"][0]["evidence_requirements"].append("contextual requirement")
        pin["expected_plan_sha256"] = check_composition(**current)["plan_sha256"]
        sources = {}
        for c in pin["material"][0]["criteria"]:
            sources[c["source_ref"]] = "fixture criterion"
            sources.update({k: "fixture method" for k in c["methods"]})
            sources.update({k: "fixture evidence" for k in c["required_evidence"]})
        task = prepare_judgment(pin, x["trusted_output"], x["trusted_evidence"], sources)
        self.assertEqual(task["input"]["selected_criteria"][0]["contextual_evidence_requirements"],
                         ["contextual requirement"])
        self.assertNotIn("judge_record_ref", task["response_shape"])

    def test_learning_is_candidate_and_not_prerequisite(self):
        t = prepare_learning({"state": "BLOCKED", "code": "COVERAGE_INSUFFICIENT"}, "fixture:gap")
        self.assertEqual(t["response_shape"]["status"], "CANDIDATE_ONLY")
        self.assertFalse(t["effect_authority"])
        with self.assertRaisesRegex(ValueError, "SEMANTIC_LEARNING_FINDING_REQUIRED"):
            prepare_learning({"state": "JUDGMENT_CONSISTENT", "verdict": "PASS"}, "fixture:pass")


if __name__ == "__main__":
    unittest.main()
