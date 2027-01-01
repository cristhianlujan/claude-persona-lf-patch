"""Integration deltas. No Management API, effects, DB authority or credentials."""
import unittest
from unittest.mock import patch

from edge_operation_authority_probe_v1 import review_execution, diagnose
from test_edge_operation_authority_probe_v1 import records, TARGET
from test_edge_operation_step_judges_v1 import fixture, STEPS, A


class ReviewTest(unittest.TestCase):
    def setUp(self):
        self.a, self.steps = fixture()
        self.edits = {}

    def read(self, execution, step):
        assert execution == "EX-1"
        e = self.steps[step]
        a = dict(self.a)
        if step == "close":
            a["effect_state"] = "SUCCEEDED"
        a.update(self.edits.get(step, {}))
        return e, a, dict(actual=e, comparison_passed=True)

    def review(self, reader=None, typed=lambda _: True):
        return review_execution("EX-1", TARGET, A, read_step=reader or self.read,
                                validate_typed=typed)

    def test_exact_history_grants_nothing(self):
        r = self.review()
        self.assertEqual(r["verdict"], "PASS", r)
        self.assertEqual(tuple(r["domains"]), STEPS)
        self.assertFalse(r["can_deploy"] or r["effect_executed"])

    def test_mixed_executions_and_missing_provider_evidence(self):
        self.edits["human_authority"] = dict(execution_id="other")
        self.edits["effect_guard"] = dict(request_sha256="f"*64)
        self.edits["independent_readback"] = dict(provider_rollback_drill_executed=False)
        del self.steps["close"]
        r = self.review()
        self.assertEqual(r["verdict"], "FAIL")
        self.assertEqual([f["domain"] for f in r["failures"]],
                         ["human_authority", "effect_guard", "independent_readback", "close"])

    def test_g05_denial_precedes_step_judgment(self):
        with patch("sandbox.lf_contract_gate_test.edge_function_operation."
                   "edge_operation_step_judges_v1.validate_step") as judge:
            r = self.review(typed=lambda _: None)
            judge.assert_not_called()
        self.assertEqual(r["failure_count"], 8)

    def test_unchanged_pair_with_foreign_scope(self):
        self.edits["effect_guard"] = dict(effect_scope="foreign")
        self.steps["effect_guard"]["effect_scope"] = "foreign"
        self.assertEqual(self.review()["failures"][0]["code"], "EFFECT_TARGET")

    def test_r17_scoped_at_source(self):
        def read(table, params):
            if table == "lf_eventos":
                self.assertEqual(params["entidad_codigo"], "eq." + TARGET)
                self.assertEqual(params["entidad_tipo"], "eq.SUPABASE_EDGE_FUNCTION")
            return records()[table]
        self.assertFalse(diagnose(read, TARGET)["can_deploy"])


if __name__ == "__main__":
    unittest.main()
