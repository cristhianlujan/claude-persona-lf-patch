import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import validation_report as vr  # noqa: E402

DOMAINS = ["IDENTITY_HASHES", "CURSOR_OFFER", "BUDGET", "TERMINAL_OUTPUT",
           "NATIVE_TRANSPORT", "CARRIER_PERMISSIONS", "CONSUMPTION_CONTINUITY"]


class ValidationReportTest(unittest.TestCase):
    def test_all_pass(self):
        r = vr.ValidationReport(DOMAINS)
        for d in DOMAINS:
            r.check(d, True, d + "_X")
        self.assertEqual(r.raise_if_failed()["verdict"], vr.PASS)

    def test_accumulates_every_domain(self):
        r = vr.ValidationReport(DOMAINS)
        r.check("IDENTITY_HASHES", False, "HASH_MISMATCH")
        r.check("BUDGET", False, "BUDGET_EXCEEDED")
        r.check("BUDGET", False, "BUDGET_NEGATIVE")
        for d in DOMAINS:
            r.check(d, True, "OK")
        res = r.result()
        self.assertEqual(res["verdict"], vr.FAIL)
        self.assertEqual(res["failure_count"], 3)
        self.assertEqual(res["domains"]["IDENTITY_HASHES"], vr.FAIL)
        self.assertEqual(res["domains"]["CURSOR_OFFER"], vr.PASS)

    def test_raise_keeps_all_failures_and_first_code(self):
        r = vr.ValidationReport(["A", "B"])
        r.check("A", False, "A_BAD")
        r.check("B", False, "B_BAD")
        with self.assertRaises(vr.ValidationFailed) as ctx:
            r.raise_if_failed()
        self.assertEqual(str(ctx.exception), "A_BAD")
        self.assertEqual([f["code"] for f in ctx.exception.failures], ["A_BAD", "B_BAD"])

    def test_unevaluated_domain_is_fail_closed(self):
        r = vr.ValidationReport(["A", "B"])
        r.check("A", True, "OK")
        self.assertFalse(r.passed)
        with self.assertRaises(vr.ValidationFailed) as ctx:
            r.raise_if_failed()
        self.assertEqual(str(ctx.exception), "DOMAIN_NOT_EVALUATED")

    def test_domain_crash_does_not_stop_others(self):
        r = vr.ValidationReport(["A", "B"])
        r.run_domain("A", lambda rep: 1 / 0)
        r.run_domain("B", lambda rep: rep.check("B", False, "B_BAD"))
        codes = [f["code"] for f in r.failures]
        self.assertEqual(codes, [vr.DOMAIN_CHECK_ERROR, "B_BAD"])

    def test_typed_validator_list_and_bool(self):
        r = vr.ValidationReport(["T"])
        self.assertFalse(r.check_typed("T", {}, lambda p: ["missing a", "missing b"], "SCHEMA"))
        self.assertEqual(r.result()["failure_count"], 2)
        r2 = vr.ValidationReport(["T"])
        self.assertTrue(r2.check_typed("T", {}, lambda p: True, "SCHEMA"))
        self.assertTrue(r2.passed)

    def test_cognitive_not_invoked_when_deterministic_fails(self):
        calls = []

        def det():
            r = vr.ValidationReport(["S"])
            r.check("S", False, "TYPE_ERROR")
            return r
        out = vr.run_layers(det, lambda rep: calls.append(1))
        self.assertEqual(calls, [])
        self.assertFalse(out["cognitive_invoked"])
        self.assertEqual(out["code"], vr.DETERMINISTIC_LAYER_FAILED)

    def test_cognitive_invoked_after_deterministic_pass(self):
        def det():
            r = vr.ValidationReport(["S"])
            r.check("S", True, "OK")
            return r
        out = vr.run_layers(det, lambda rep: "JUDGED")
        self.assertTrue(out["cognitive_invoked"])
        self.assertEqual(out["cognitive"], "JUDGED")


if __name__ == "__main__":
    unittest.main()
