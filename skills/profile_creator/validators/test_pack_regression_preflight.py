#!/usr/bin/env python3
"""Deterministic tests of the actual Creator preflight, not profile invocation."""
import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from validate_candidate_depth import pack_regression_preflight  # noqa: E402


def fixture():
    matrix = {
        "cases": [
            {"id": "positive", "fixture": "examples/good.json", "expected_status": "READY_FOR_REVIEW"},
            {"id": "missing", "fixture": "fixtures/missing.json", "expected_status": "RETURN_TO_ORCHESTRATOR"},
        ],
        "local_regression_contract": {
            "runner": "validators/run.py",
            "scope": "STRUCTURAL_AND_LOCAL_REFERENCE_MODEL_ONLY",
            "checks": {"positive": ["route"], "missing": ["no_authority"]},
            "check_properties": {
                "route": {"assertion": "The fallback is RETURN.", "runner_anchor": "good['fallback'] == 'RETURN'"},
                "no_authority": {"assertion": "The owner is UNRESOLVED.", "runner_anchor": "missing['expected_response']['owner'] == 'UNRESOLVED'"},
            },
            "artifact_assertions": [
                {"path": "examples/good.json", "pointer": "/fallback", "equals": "RETURN"},
                {"path": "fixtures/missing.json", "pointer": "/expected_response/owner", "equals": "UNRESOLVED"},
            ],
        },
    }
    return {
        "evals/eval_matrix.json": json.dumps(matrix),
        "examples/good.json": json.dumps({"fallback": "RETURN"}),
        "fixtures/missing.json": json.dumps({"expected_response": {"status": "RETURN_TO_ORCHESTRATOR", "owner": "UNRESOLVED"}}),
        "validators/run.py": "def local_checks(good, missing):\n    return {'route': good['fallback'] == 'RETURN', 'no_authority': missing['expected_response']['owner'] == 'UNRESOLVED'}\n",
    }


class Regression(unittest.TestCase):
    def setUp(self):
        self.files = fixture()

    def result(self):
        errors = []
        pack_regression_preflight(self.files, errors)
        return errors

    def mutate(self, path, fn):
        data = json.loads(self.files[path])
        fn(data)
        self.files[path] = json.dumps(data)

    def test_control(self):
        self.assertEqual(self.result(), [])

    def test_contradictory_fallback(self):
        self.mutate("examples/good.json", lambda x: x.update(fallback="MANUAL"))
        self.assertIn("PACK180_ARTIFACT_ORACLE_DRIFT:examples/good.json#/fallback", self.result())

    def test_invented_authority(self):
        self.mutate("fixtures/missing.json", lambda x: x["expected_response"].update(owner="Invented owner"))
        self.assertIn("PACK180_ARTIFACT_ORACLE_DRIFT:fixtures/missing.json#/expected_response/owner", self.result())

    def test_omitted_continuity(self):
        self.mutate("evals/eval_matrix.json", lambda x: x["local_regression_contract"]["checks"].pop("missing"))
        self.assertIn("PACK180_LOCAL_CASE_COVERAGE_MISMATCH", self.result())

    def test_wrong_verdict(self):
        self.mutate("fixtures/missing.json", lambda x: x["expected_response"].update(status="BLOCK_PIPELINE"))
        self.assertIn("PACK180_FIXTURE_VERDICT_DRIFT:missing", self.result())

    def test_missing_runner(self):
        self.files.pop("validators/run.py")
        self.assertIn("PACK180_LOCAL_RUNNER_NOT_DELIVERED", self.result())

    def test_fake_scope(self):
        self.mutate("evals/eval_matrix.json", lambda x: x["local_regression_contract"].update(scope="NATIVE_PASS"))
        self.assertIn("PACK180_LOCAL_SCOPE_INVALID", self.result())

    def test_missing_pointer(self):
        self.mutate("examples/good.json", lambda x: x.pop("fallback"))
        self.assertIn("PACK180_ARTIFACT_ORACLE_UNRESOLVED:examples/good.json#/fallback", self.result())

    def test_local_property_renamed_without_declaration(self):
        self.mutate("evals/eval_matrix.json", lambda x: x["local_regression_contract"]["checks"].update(positive=["concurrent_retry"]))
        self.assertIn("PACK180_LOCAL_PROPERTY_COVERAGE_MISMATCH", self.result())

    def test_local_property_empty_assertion(self):
        self.mutate("evals/eval_matrix.json", lambda x: x["local_regression_contract"]["check_properties"]["route"].update(assertion=" "))
        self.assertIn("PACK180_LOCAL_PROPERTY_INVALID:route", self.result())

    def test_local_property_anchor_missing(self):
        self.mutate("evals/eval_matrix.json", lambda x: x["local_regression_contract"]["check_properties"]["route"].update(runner_anchor="concurrent_retry(good)"))
        self.assertIn("PACK180_LOCAL_PROPERTY_ANCHOR_UNRESOLVED:route", self.result())

    def test_legacy(self):
        self.mutate("evals/eval_matrix.json", lambda x: x.pop("local_regression_contract"))
        self.assertEqual(self.result(), [])


if __name__ == "__main__":
    unittest.main()
