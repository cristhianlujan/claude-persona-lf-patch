"""Pure consumer tests. Fixture catalog is NOT real OIDC or qualification."""
import copy
import sys
import unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "capability_selector"))
from test_interface_catalog_v1 import provider, NEED, CTX
from native_evaluation_plan_check import check_composition, check_judgment, check_native_provenance_readback, digest

def fixture(n=3, mode="CURRENT", version="1.0.0"):
    row = provider("EVALUATION_TEST_PROVIDER", version=version, mode=mode)
    offer = {**{k: row[k] for k in ("capability_code", "version", "manifest_sha256")}, **NEED}
    context = {"execution_id": CTX["execution_id"], "consumer_scope": CTX["consumer_scope"],
               "operation": "LF_DOCUMENT_BUILD", "purpose": "contextual review",
               "stage": "construction", "event": "fixture", "subject_revision": "e"*64,
               "normative_ref": "fixture:applicable-obligations", "native_proposal_ref": "fixture:native-output",
               "risks": ["fixture"], "evidence_refs": ["fixture:subject"]}
    ids = [{"id": f"N{i}", "description": f"need {i}", "source_ref": "fixture:analysis"} for i in range(n-1)]
    obligations = [{"id": "O", "description": "mandatory", "source_ref": "fixture:normative"}]
    specs = [{"criterion_ref": f"criterion:{i}", "source_ref": f"fixture:source/{i}",
              "methods": ["method:review"], "required_evidence": ["subject"]}
             for i in range(n)]
    selection = [{"offer": offer.copy(), "criterion_ref": spec["criterion_ref"],
                  "method_ref": "method:review", "covers": [need["id"]], "reason": "native fixture rationale",
                  "depth": "appropriate", "evidence_requirements": ["subject"]}
                 for need, spec in zip(ids+obligations, specs)]
    return dict(context=context, needs=ids, obligations=obligations,
        discovery=[{"requirement": NEED.copy(), "source": {
            "schema_version": "LF_CAPABILITY_INTERFACE_SOURCE_V1", "state": "PRESENT",
            "context": {**CTX, "mode": mode}, "records": [row], "historical_references": []}}],
        material=[{"offer": offer.copy(), "criteria": specs, "material_sha256": digest(specs)}],
        decision={"rationale": "native fixture composition", "criteria": selection, "gaps": []}, mode=mode)

class Composition(unittest.TestCase):
    def assert_block(self, x, code):
        out = check_composition(**x)
        self.assertEqual(out["state"], "BLOCKED")
        self.assertEqual(out["code"], code)
        self.assertFalse(out["effect_authority"])
        self.assertFalse(out["pin_created"])
        return out

    def test_variable_count_and_new_material(self):
        for n in (1, 3, 5, 7, 12):
            out = check_composition(**fixture(n))
            self.assertEqual(out["state"], "COMPOSITION_CONSISTENT")
            self.assertEqual(len(out["plan"]["criteria"]), n)
            self.assertFalse(out["judgment_executed"])
            self.assertFalse(out["pin_created"])
            self.assertFalse(out["effect_authority"])

    def test_mandatory_cannot_be_omitted(self):
        x = fixture()
        x["decision"]["criteria"].pop()
        out = self.assert_block(x, "COVERAGE_INSUFFICIENT")
        self.assertEqual(out["missing_obligations"], ["O"])

    def test_explicit_gap_not_pass(self):
        x = fixture()
        x["decision"]["criteria"].pop(0)
        x["decision"]["gaps"] = [{"id": "N0", "reason": "uncovered novelty"}]
        out = self.assert_block(x, "COVERAGE_INSUFFICIENT")
        self.assertEqual(out["missing"], ["N0"])
        self.assertEqual(out["undeclared_gaps"], [])

    def test_not_discovered(self):
        x = fixture()
        x["discovery"][0]["source"]["records"][0]["release_state"] = "CANDIDATE"
        self.assert_block(x, "OFFER_OR_MATERIAL_UNATTESTED")

    def test_cross_scope(self):
        x = fixture()
        x["discovery"][0]["source"]["context"]["consumer_scope"] = "OPERATION/OTHER"
        self.assert_block(x, "DISCOVERY_SCOPE_MISMATCH")

    def test_material_tampering(self):
        x = fixture()
        x["material"][0]["criteria"][0]["source_ref"] = "wrong"
        self.assert_block(x, "MATERIAL_DIGEST_OR_DUPLICATE")

    def test_missing_evidence_method(self):
        x = fixture()
        x["decision"]["criteria"][0]["evidence_requirements"] = []
        self.assert_block(x, "METHOD_OR_EVIDENCE_INVALID")

    def test_unknown_criterion(self):
        x = fixture()
        x["decision"]["criteria"][0]["criterion_ref"] = "invented"
        self.assert_block(x, "CRITERION_UNKNOWN_OR_DUPLICATE")

    def test_pin_readback_and_drift(self):
        current = check_composition(**fixture())
        p = fixture(mode="PINNED")
        self.assert_block(p, "PIN_REQUIRED")
        p["expected_plan_sha256"] = current["plan_sha256"]
        out = check_composition(**p)
        self.assertTrue(out["pinned_hash_matches"])
        p["decision"]["criteria"][0]["depth"] = "changed"
        self.assert_block(p, "PIN_MISMATCH")

    def test_cross_execution(self):
        x = fixture()
        x["discovery"][0]["source"]["context"]["execution_id"] = "OTHER"
        self.assert_block(x, "OFFER_OR_MATERIAL_UNATTESTED")

    def test_invalid_input(self):
        x = fixture()
        x["decision"]["criteria"][0]["covers"] = [None]
        self.assert_block(x, "CRITERION_COVERAGE_INVALID")


def judgment_fixture():
    initial = check_composition(**fixture())
    pin = fixture(mode="PINNED")
    pin["expected_plan_sha256"] = initial["plan_sha256"]
    ctx = pin["context"]
    output = {"execution_id": ctx["execution_id"], "subject_revision": ctx["subject_revision"],
              "output_ref": ctx["native_proposal_ref"], "output": {"proposal": "fixture only"}}
    output["output_sha256"] = digest(output["output"])
    prov = {"execution_id": ctx["execution_id"], "plan_sha256": initial["plan_sha256"],
            "output_sha256": output["output_sha256"], "producer_provider": "GPT_NATIVE",
            "judge_provider": "GPT_NATIVE", "producer_record_ref": "fixture:producer",
            "judge_record_ref": "fixture:judge", "producer_sequence": 1, "judge_sequence": 2,
            "independence_attested": False}
    evidence = [{"ref": "fixture:evidence", "requirement": "subject",
                 "execution_id": ctx["execution_id"], "subject_revision": ctx["subject_revision"],
                 "material": {"observed": "fixture"}}]
    evidence[0]["sha256"] = digest(evidence[0]["material"])
    result = {"execution_id": ctx["execution_id"], "plan_sha256": initial["plan_sha256"],
              "output_sha256": output["output_sha256"], "judge_record_ref": prov["judge_record_ref"],
              "independent_review_claimed": False, "verdict": "PASS",
              "results": [{"offer": c["offer"], "criterion_ref": c["criterion_ref"],
                           "method_ref": c["method_ref"], "reason": "fixture reasoning",
                           "evidence_refs": ["fixture:evidence"], "verdict": "PASS"}
                          for c in initial["plan"]["criteria"]]}
    return dict(pinned_composition_inputs=pin, trusted_output=output, trusted_provenance=prov,
                trusted_evidence=evidence, native_result=result)

class Judgment(unittest.TestCase):
    def assert_block(self, x, code):
        out = check_judgment(**x)
        self.assertEqual(out["state"], "BLOCKED")
        self.assertEqual(out["code"], code)
        self.assertFalse(out["effect_authority"])

    def test_same_native_provider_allowed_without_independence_claim(self):
        out = check_judgment(**judgment_fixture())
        self.assertEqual(out["state"], "JUDGMENT_CONSISTENT")
        self.assertEqual(out["verdict"], "PASS")
        self.assertFalse(out["native_execution_attested"])
        self.assertFalse(out["qualification_authority"])

    def test_missing_pin(self):
        x = judgment_fixture()
        x["pinned_composition_inputs"] = fixture()
        self.assert_block(x, "PIN_REQUIRED")

    def test_modified_output(self):
        x = judgment_fixture()
        x["trusted_output"]["output"]["proposal"] = "changed"
        self.assert_block(x, "FROZEN_OUTPUT_MISMATCH")

    def test_same_record_or_wrong_order(self):
        x = judgment_fixture()
        x["trusted_provenance"]["judge_sequence"] = 1
        self.assert_block(x, "NATIVE_PROVENANCE_INVALID")

    def test_independence_claim(self):
        x = judgment_fixture()
        x["native_result"]["independent_review_claimed"] = True
        self.assert_block(x, "NATIVE_RESULT_BINDING_INVALID")

    def test_independence_required(self):
        x = judgment_fixture()
        x["independence_required"] = True
        self.assert_block(x, "INDEPENDENCE_REQUIRED")

    def test_wrong_plan(self):
        x = judgment_fixture()
        x["native_result"]["plan_sha256"] = "f"*64
        self.assert_block(x, "NATIVE_RESULT_BINDING_INVALID")

    def test_incomplete_result(self):
        x = judgment_fixture()
        x["native_result"]["results"].pop()
        self.assert_block(x, "RESULT_COVERAGE_INCOMPLETE")

    def test_missing_pass_evidence(self):
        x = judgment_fixture()
        x["native_result"]["results"][0]["evidence_refs"] = []
        self.assert_block(x, "PASS_EVIDENCE_MISSING")

    def test_cross_evidence(self):
        x = judgment_fixture()
        x["trusted_evidence"][0]["execution_id"] = "OTHER"
        self.assert_block(x, "EVIDENCE_INVALID")

    def test_fail_not_averaged(self):
        x = judgment_fixture()
        x["native_result"]["results"][-1].update(verdict="FAIL", impact="material", repair="focused patch")
        self.assert_block(x, "VERDICT_INCONSISTENT")
        x["native_result"]["verdict"] = "FAIL"
        out = check_judgment(**x)
        self.assertEqual(out["verdict"], "FAIL")
        self.assertEqual(len(out["defects"]), 1)

    def test_pending_not_pass(self):
        x = judgment_fixture()
        x["native_result"]["results"][0].update(verdict="BLOCKED", evidence_refs=[])
        self.assert_block(x, "VERDICT_INCONSISTENT")
        x["native_result"]["verdict"] = "BLOCKED"
        self.assertEqual(check_judgment(**x)["pending"][0]["missing_evidence"], ["subject"])

    def test_selected_criterion_cannot_be_reclassified_na(self):
        x = judgment_fixture()
        x["native_result"]["results"][0]["verdict"] = "NOT_APPLICABLE"
        self.assert_block(x, "RESULT_EVIDENCE_OR_METHOD_INVALID")

class SharedNativeProvenance(unittest.TestCase):
    def test_operation_neutral_binding_and_replay_denial(self):
        for operation, mode in (("SANDBOX_EXAMPLE", "GPT_NATIVE"),
                                ("OTHER_EXAMPLE", "CLAUDE_NATIVE")):
            with self.subTest(operation=operation):
                scope = {
                    "execution_id": "EXEC-" + operation, "operation_code": operation,
                    "step_id": "preflight", "event_id": "fixture",
                    "operation_revision_sha256": digest({"op": operation}),
                    "request_sha256": digest({"request": operation}),
                    "plan_sha256": digest({"plan": operation}),
                    "output_sha256": digest({"output": operation}),
                }
                evidence = {
                    "scope": copy.deepcopy(scope),
                    "execution_id": scope["execution_id"],
                    "plan_sha256": scope["plan_sha256"],
                    "output_sha256": scope["output_sha256"],
                    "producer_provider": mode, "judge_provider": mode,
                    "producer_record_ref": "fixture:producer",
                    "judge_record_ref": "fixture:judge",
                    "producer_sequence": 1, "judge_sequence": 2,
                    "independence_attested": False,
                }
                out = check_native_provenance_readback(
                    trusted_scope=scope, trusted_provenance=evidence)
                self.assertEqual(out["state"], "READBACK_CONSISTENT")
                self.assertEqual(out["assurance_level"], "DOCUMENTARY_READBACK_CONSISTENT")
                self.assertFalse(out["vendor_model_provenance_verified"])
                self.assertFalse(out["native_session_attested"])
                self.assertFalse(out["native_remote_fallback_attested"])
                self.assertFalse(out["native_execution_attested"])
                self.assertFalse(out["effect_authority"])
                self.assertFalse(out["qualification_authority"])
                for key in scope:
                    foreign = copy.deepcopy(scope)
                    foreign[key] = digest({"foreign": key}) if key.endswith("sha256") else "FOREIGN"
                    out = check_native_provenance_readback(
                        trusted_scope=foreign, trusted_provenance=evidence)
                    self.assertEqual(out["state"], "BLOCKED", key)
                    self.assertFalse(out["effect_authority"])
                for key, value in (("execution_id", "OTHER"),
                                   ("plan_sha256", digest("other")),
                                   ("output_sha256", digest("other")),
                                   ("producer_provider", "REMOTE"),
                                   ("judge_sequence", 1),
                                   ("judge_record_ref", "fixture:producer")):
                    invalid = copy.deepcopy(evidence)
                    invalid[key] = value
                    out = check_native_provenance_readback(
                        trusted_scope=scope, trusted_provenance=invalid)
                    self.assertEqual(out["state"], "BLOCKED", key)
                self.assertEqual(check_native_provenance_readback(
                    trusted_scope=scope, trusted_provenance=evidence,
                    independence_required=True)["code"], "INDEPENDENCE_REQUIRED")
                self.assertEqual(check_native_provenance_readback(
                    trusted_scope=scope, trusted_provenance=None)["state"], "BLOCKED")


if __name__ == "__main__":
    unittest.main()
