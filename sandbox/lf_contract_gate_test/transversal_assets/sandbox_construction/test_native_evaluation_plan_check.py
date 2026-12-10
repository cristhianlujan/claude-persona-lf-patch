"""Pure consumer tests. Fixture catalog is NOT real OIDC or qualification."""
import copy
import sys
import unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "capability_selector"))
from test_interface_catalog_v1 import provider, NEED, CTX
from native_evaluation_plan_check import check_composition, digest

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

if __name__ == "__main__":
    unittest.main()
