import copy
import json
import unittest
from profile_evolution_annotation_v1 import project, MAX_BYTES


class ProofAnnotationTest(unittest.TestCase):
    def proof(self):
        return {"schema": "S26_PROFILE_EVOLUTION_PROOF_V1", "profile_slug": "test",
                "proof_sha256": "a" * 64, "technical_validation": "FAIL",
                "blocking_codes": ["SCOPE_EXPANSION_CANDIDATE_CHECKS_INCOMPLETE"],
                "operational": {"semantic_pending": [("obligación " * 150) + str(i) for i in range(13)],
                                "scope_expansion": [{"case_id": "NEW", "status": "UNMEASURED"}],
                                "regressed_checks": [], "cases_unmeasured": ["NEW", "OLD"]}}

    def test_projection_preserves_all_adjudication(self):
        original = self.proof()
        before = copy.deepcopy(original)
        line, full = project(original, "compare", "test", "b" * 40, "c" * 40)
        self.assertIsNotNone(line)
        self.assertLessEqual(len(line.encode("utf-8")), MAX_BYTES)
        self.assertEqual(original, before)
        self.assertEqual(json.loads(full)["proof"], original)
        projected = json.loads(line)["proof"]
        self.assertEqual(len(projected["operational"]["semantic_pending"]), 13)
        projection = projected["operational"].pop("semantic_pending_projection")
        self.assertEqual(projection["count"], 13)
        self.assertEqual(projection["full_report_location"], "job summary")
        projected["operational"]["semantic_pending"] = original["operational"]["semantic_pending"]
        self.assertEqual(projected, original)

    def test_small_envelope_is_unchanged(self):
        p = self.proof()
        p["operational"]["semantic_pending"] = ["pending"]
        line, full = project(p, "compare", "test", "b" * 40, "c" * 40)
        self.assertEqual(line, full)
        self.assertEqual(json.loads(line)["proof"], p)

    def test_material_overflow_fails_closed(self):
        p = self.proof()
        p["blocking_codes"].append("X" * 5000)
        line, full = project(p, "compare", "test", "b" * 40, "c" * 40)
        self.assertIsNone(line)
        self.assertEqual(json.loads(full)["proof"], p)

    def test_side_by_side_projection_keeps_full_report(self):
        p = self.proof()
        p["operational"]["semantic_pending"] = []
        p["operational"]["functional_problem_comparison"] = {"detail": "x" * 5000}
        line, full = project(p, "compare", "test", "b" * 40, "c" * 40)
        self.assertTrue(json.loads(line)["proof"]["operational"]["functional_problem_comparison"]["omitted_from_annotation"])
        self.assertEqual(json.loads(full)["proof"], p)


if __name__ == "__main__":
    unittest.main()
