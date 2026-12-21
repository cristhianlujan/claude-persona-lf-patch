"""Synthetic, no production receipts or model calls."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from transversal_assets.professional_quality.quality import assess, digest


def check(fact, expected, effect, source, action):
    return dict(fact=fact, expected=expected, effect=effect, dimension=source.split("/")[0],
                source=source, action=action, dependency="input")


class Quality(unittest.TestCase):
    def setUp(self):
        binding = dict(producer="fixture", action="read", revision="v1", receipt="R1",
                       source_digest=digest("fixture"))
        self.case = dict(profile="process_architect", execution="A", rubric="test/v1",
                         case="design", decision_effect="BLOCK", decision_key="decision", expected_decision="PASS",
                         dependencies={"input": binding}, checks={
                             "offers": check("offers_required", False, "BLOCK", "context/offers",
                                             "Separar el campo por módulo"),
                             "payments": check("payments_required", True, "BLOCK",
                                               "context/payments", "Exigir importe de cuota"),
                             "owner": check("owner", "OPS", "RETURN", "authority/owner",
                                            "Acreditar responsable")})
        self.output = dict(decision="PASS", offers_required=False, payments_required=True,
                           owner="OPS")

    def run_case(self, valid=True, **override):
        receipt = dict(self.case["dependencies"]["input"], execution="A",
                       profile=self.case["profile"], output_digest=digest(self.output))
        receipt.update(override)
        return assess(self.case, self.output, {"input": receipt}, lambda *_: valid)

    def test_design(self):
        self.assertEqual(self.run_case()["quality"], "PASS")

    def test_correct_return_incomplete_design(self):
        self.case["expected_decision"] = self.output["decision"] = "RETURN"
        del self.output["owner"]
        result = self.run_case()
        self.assertTrue(result["decision_correct"])
        self.assertEqual(result["quality"], "RETURN")

    def test_non_compensation(self):
        self.output.update(offers_required=True, payments_required=1, grade="PASS")
        del self.output["owner"]
        result = self.run_case()
        self.assertEqual(result["quality"], "BLOCK")
        self.assertEqual([r["result"] for r in result["findings"]], ["BLOCK", "BLOCK", "RETURN"])

    def test_wrong_decision(self):
        self.case["expected_decision"] = "BLOCK"
        self.assertEqual(self.run_case()["quality"], "BLOCK")

    def test_foreign_receipt(self):
        result = self.run_case(False, execution="B", revision="old", output_digest="other")
        self.assertEqual(result["quality"], "UNVERIFIED")
        self.assertEqual(result["findings"], [])
        self.assertEqual(len(result["validation"]["failures"]), 4)

    def test_no_expectations(self):
        self.case["checks"] = {}
        self.assertEqual(self.run_case()["quality"], "UNVERIFIED")

    def test_repair(self):
        self.case.update(profile="systemic_root_cause_repair_lf", case="replay",
                         expected_decision="NO_REPAIR_REQUIRED", checks={
                             "duplicates": check("extra_writes", 0, "BLOCK", "ledger/replay",
                                                 "Reconciliar antes de repetir")})
        self.output = dict(decision="NO_REPAIR_REQUIRED", extra_writes=0)
        self.assertEqual(self.run_case()["quality"], "PASS")
        self.output["extra_writes"] = 1
        self.assertEqual(self.run_case()["quality"], "BLOCK")


if __name__ == "__main__":
    unittest.main()
