"""Isolated tests of the existing updater decision and coverage consumers.

S26 and runtime-binding checks are fixed fixtures; no model execution,
provider attestation, DB write, or governed publication is claimed.
"""
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import operational_coverage_v1 as opc
import compare_s26_profile_evolution_v1 as cmp


class ScopeExpansion(unittest.TestCase):
    slug = "fixture_profile"

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.base = self.root / "base"
        self.cand = self.root / "candidate"
        for folder, text in [(self.base, "before"), (self.cand, "after")]:
            folder.mkdir()
            (folder / "SKILL.md").write_text(text)
        self.ops = self.root / "ops"
        self.cases = self.ops / self.slug
        (self.cases / "runs").mkdir(parents=True)
        fixture = {"score": 15, "required": 15, "decision": "NO_UPDATE_REQUIRED",
                   "dimensions": {str(i): {"pass": True} for i in range(15)},
                   "blocking_codes": []}
        for name, value in [("_load_evaluator", None), ("_evaluate", fixture),
                            ("runtime_validator_binding_check", {"status": "PASS"})]:
            p = patch.object(cmp, name, return_value=value)
            p.start()
            self.addCleanup(p.stop)

    def case(self, cid, expansion=False, stale=False, malformed=False):
        case = {"schema_version": opc.CASE_SCHEMA, "profile_slug": self.slug,
                "case_id": cid, "checks": [{"id": "CHECK", "pointer": "/output/status",
                                           "op": "eq", "value": "DONE"}],
                "semantic_pending": ["independent functional review"]}
        if expansion:
            case["scope_expansion"] = {
                "baseline_tree_sha256": "0" * 64 if stale else opc.tree_sha256(self.base),
                "parent_execution_id": "EXEC-TEST-ONLY", "request_sha256": "a" * 64,
                "target_code": "TEST-FIXTURE"}
            if malformed:
                case["scope_expansion"].pop("request_sha256")
        (self.cases / (cid + ".case.json")).write_text(json.dumps(case))

    def run_case(self, cid, tree, status="DONE", valid=True, tamper=False):
        output = {"status": status}
        run = {"schema_version": opc.RUN_SCHEMA, "profile_slug": self.slug,
               "case_id": cid, "run_id": cid + tree.name,
               "profile_tree_sha256": opc.tree_sha256(tree), "attestation": "NONE",
               "validator": {"valid": valid}, "output": output,
               "output_sha256": "0" * 64 if tamper else opc.canonical_sha256(output)}
        (self.cases / "runs" / (run["run_id"] + ".json")).write_text(json.dumps(run))

    def baseline(self):
        return cmp.measure(self.root, self.slug, self.base, self.ops)

    def qualify(self):
        return cmp.compare(self.root, self.slug, self.base, self.cand, self.ops)

    def test_existing_measured_failure_still_requires_update(self):
        self.case("OLD")
        self.run_case("OLD", self.base, "FAIL")
        self.assertEqual(self.baseline()["decision"], "UPDATE_REQUIRED")

    def test_existing_measured_pass_still_no_update(self):
        self.case("OLD")
        self.run_case("OLD", self.base)
        self.assertEqual(self.baseline()["decision"], "NO_UPDATE_REQUIRED")

    def test_unmeasured_is_not_no_change(self):
        self.case("OLD")
        self.assertEqual(self.baseline()["decision"], "NEEDS_MORE_EVIDENCE")

    def test_partial_coverage_is_not_no_change(self):
        self.case("OLD")
        self.run_case("OLD", self.base)
        self.case("MISSING")
        r = self.baseline()
        self.assertEqual(r["decision"], "NEEDS_MORE_EVIDENCE")
        self.assertEqual(r["operational"]["unmeasured_cases"], ["MISSING"])

    def test_no_case_keeps_structural_only_legacy(self):
        self.assertEqual(self.baseline()["decision"], "NO_UPDATE_REQUIRED")

    def test_invalid_only_case_is_not_no_change(self):
        (self.cases / "bad.case.json").write_text("{")
        self.assertEqual(self.baseline()["decision"], "NEEDS_MORE_EVIDENCE")

    def test_scope_expansion_requires_review_not_write(self):
        self.case("NEW", expansion=True)
        r = self.baseline()
        self.assertEqual(r["decision"], "SCOPE_EXPANSION_REVIEW_REQUIRED")
        self.assertEqual(r["operational"]["unmet_checks"], [])
        self.assertEqual(r["operational"]["scope_expansion_candidates"][0]["case_id"], "NEW")
        self.assertNotIn("update_basis", r)

    def test_stale_or_malformed_scope_does_not_qualify(self):
        for kwargs in [{"stale": True}, {"malformed": True}]:
            with self.subTest(kwargs=kwargs):
                self.case("NEW", expansion=True, **kwargs)
                self.assertEqual(self.baseline()["decision"], "NEEDS_MORE_EVIDENCE")
                self.assertIn("SCOPE_EXPANSION_DECLARATION_INVALID", self.qualify()["blocking_codes"])

    def test_candidate_only_checks_without_fictitious_baseline(self):
        self.case("OLD")
        self.run_case("OLD", self.base)
        self.run_case("OLD", self.cand)
        self.case("NEW", expansion=True)
        self.run_case("NEW", self.cand)
        r = self.qualify()
        self.assertEqual(r["technical_validation"], "PASS")
        self.assertEqual(r["operational"]["checks_total"], 1)
        self.assertEqual(r["operational"]["improved_checks"], [])
        q = r["operational"]["scope_expansion"][0]
        self.assertEqual(q["status"], "STRUCTURAL_CHECKS_MET")
        self.assertTrue(q["admission_required"])
        self.assertEqual(q["semantic_pending"], 1)

    def test_missing_candidate_run_blocks(self):
        self.case("NEW", expansion=True)
        self.assertIn("SCOPE_EXPANSION_CANDIDATE_CHECKS_INCOMPLETE", self.qualify()["blocking_codes"])

    def test_candidate_failed_check_blocks(self):
        self.case("NEW", expansion=True)
        self.run_case("NEW", self.cand, "FAIL")
        self.assertIn("SCOPE_EXPANSION_CANDIDATE_CHECKS_INCOMPLETE", self.qualify()["blocking_codes"])

    def test_candidate_invalid_validator_blocks_even_with_passing_check(self):
        self.case("NEW", expansion=True)
        self.run_case("NEW", self.cand, valid=False)
        self.assertIn("SCOPE_EXPANSION_CANDIDATE_CHECKS_INCOMPLETE", self.qualify()["blocking_codes"])

    def test_tampered_candidate_run_blocks(self):
        self.case("NEW", expansion=True)
        self.run_case("NEW", self.cand, tamper=True)
        self.assertIn("SCOPE_EXPANSION_EVIDENCE_INVALID", self.qualify()["blocking_codes"])

    def test_existing_unmeasured_regression_blocks_expansion(self):
        self.case("OLD")
        self.run_case("OLD", self.base)
        self.case("NEW", expansion=True)
        self.run_case("NEW", self.cand)
        self.assertIn("SCOPE_EXPANSION_EXISTING_REGRESSION_UNMEASURED", self.qualify()["blocking_codes"])

    def test_never_measured_history_is_explicit_unknown_not_new_task_blocker(self):
        self.case("OLD")
        self.case("NEW", expansion=True)
        self.run_case("NEW", self.cand)
        r = self.qualify()
        self.assertEqual(r["technical_validation"], "PASS")
        self.assertEqual(r["operational"]["scope_expansion_historical_unmeasured_cases"], ["OLD"])
        self.assertEqual(r["operational"]["scope_expansion_regression_evidence_missing"], [])
        self.assertEqual(r["operational"]["checks_total"], 0)
        self.assertEqual(r["operational"]["status"], "UNMEASURED")
        self.assertEqual(r["verdict"], "NO_DEMONSTRATED_IMPROVEMENT")

    def test_existing_candidate_only_run_does_not_waive_regression(self):
        self.case("OLD")
        self.run_case("OLD", self.cand)
        self.case("NEW", expansion=True)
        self.run_case("NEW", self.cand)
        self.assertIn("SCOPE_EXPANSION_EXISTING_REGRESSION_UNMEASURED", self.qualify()["blocking_codes"])

    def test_existing_regression_not_hidden_by_new_checks(self):
        self.case("OLD")
        self.run_case("OLD", self.base)
        self.run_case("OLD", self.cand, "FAIL")
        self.case("NEW", expansion=True)
        self.run_case("NEW", self.cand)
        r = self.qualify()
        self.assertEqual(r["technical_validation"], "FAIL")
        self.assertEqual(r["operational"]["regressed_checks"], ["OLD:CHECK"])


if __name__ == "__main__":
    unittest.main()
