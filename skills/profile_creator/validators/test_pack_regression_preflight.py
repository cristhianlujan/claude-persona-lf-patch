#!/usr/bin/env python3
"""Deterministic tests of the actual Creator preflight, not profile invocation."""
import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from validate_candidate_depth import pack_regression_preflight  # noqa: E402
from validate_candidate_depth import step180_review_batches  # noqa: E402
from unittest.mock import patch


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


class Step180Batches(unittest.TestCase):
    def test_batch_sizes_and_consolidation(self):
        for n in (1, 5, 6, 22, 50, 100):
            paths = [f"file_{i:03d}" for i in range(n)]
            batches = [[{"path": p, "blob_sha": "a" * 40} for p in paths[i:i+5]]
                       for i in range(0, n, 5)]
            revision = "b" * 40
            events = []
            final = {"status": "STEP180_EVIDENCE_PREPARED", "blocking_codes": []}
            source_plan = {"candidate_revision": revision, "review_batches": batches}
            expected = dict.fromkeys(paths, "a" * 40)
            def reviewer(pack, base, entries, errors, review, batch_paths=None):
                self.assertIs(base, source_plan)
                self.assertIs(entries, expected)
                self.assertEqual(errors, [])
                if batch_paths is not None:
                    self.assertLessEqual(len(batch_paths), 5)
                    self.assertEqual([r["path"] for r in review["items"]], batch_paths)
                    return {"status": "STEP180_BATCH_VERIFIED"}
                self.assertEqual([r["path"] for r in review["items"]], paths)
                return final
            with patch("validate_candidate_depth._step180_source_plan", return_value=(source_plan, expected, [])) as prepare, \
                    patch("validate_candidate_depth._step180_review_prepared", side_effect=reviewer) as review:
                result = step180_review_batches({}, {"candidate_tree": revision}, "EXEC-TEST",
                    lambda i: {"execution_id": "EXEC-TEST", "items": batches[i-1]}, events.append)
                prepare.assert_called_once()
                self.assertEqual(review.call_count, len(batches) + 1)
            self.assertEqual(result, final)
            self.assertEqual([e["event"] for e in events], ["STARTED"])

    def test_failure_records_exact_batch_and_stops(self):
        events, loaded = [], []
        def load(index):
            loaded.append(index)
            raise ValueError("invalid JSON")
        plan = {"review_batches": [[{"path": "one"}], [{"path": "two"}]]}
        with patch("validate_candidate_depth._step180_source_plan", return_value=(plan, {}, [])) as prepare:
            result = step180_review_batches({}, {}, "EXEC-TEST", load, events.append)
            prepare.assert_called_once()
        self.assertEqual(loaded, [1])
        self.assertEqual(result["status"], "RETURN_TO_WORKER_FOR_SELF_REPAIR")
        self.assertIsNone(result["pack_items_have_depth_matrix"])
        self.assertEqual(events[-1]["event"], "ERROR")
        self.assertEqual(events[-1]["batch"], 1)
        self.assertEqual(events[-1]["paths"], ["one"])
        self.assertEqual(events[-1]["error"], "invalid JSON")

    def test_reject_wrong_execution(self):
        events = []
        plan = {"review_batches": [[{"path": "one"}]]}
        with patch("validate_candidate_depth._step180_source_plan", return_value=(plan, {}, [])):
            result = step180_review_batches({}, {}, "EXEC-TEST",
                lambda i: {"execution_id": "EXEC-OTHER"}, events.append)
        self.assertIn("PACK180_BATCH_EXECUTION_MISMATCH", result["blocking_codes"])
        self.assertEqual(events[-1]["stage"], "batch_identity")


class ExampleQualityRegression(unittest.TestCase):
    def setUp(self):
        self.good = {"status": "READY", "decision": {"route": "MANUAL", "authority": "OWNER"}}
        self.bad = {"status": "READY", "decision": {"route": "AUTO", "authority": "OWNER"}}
        self.files = {
            "fixtures/decision.json": json.dumps({"facts": "The owner must approve the manual route."}),
            "examples/good_output.json": json.dumps(self.good),
            "examples/bad_output.json": json.dumps(self.bad),
        }
        self.matrix = {"cases": [
            {"id": "ok", "fixture": "fixtures/decision.json", "expected_status": "READY"},
            {"id": "bad", "fixture": "examples/bad_output.json", "expected_status": "RETURN"}],
            "example_quality": [
                {"case_id": "ok", "kind": "POSITIVE", "input_ref": "fixtures/decision.json", "output_ref": "examples/good_output.json",
                 "source": {"path": "fixtures/decision.json", "anchor": "The owner must approve the manual route."}, "reviewer_disposition": "READY",
                 "status_pointer": "/status", "output_assertions": [{"pointer": "/decision/route", "equals": "MANUAL"}]},
                {"case_id": "bad", "kind": "NEGATIVE_OUTPUT", "input_ref": "fixtures/decision.json", "output_ref": "examples/bad_output.json",
                 "source": {"path": "fixtures/decision.json", "anchor": "The owner must approve the manual route."}, "reviewer_disposition": "RETURN",
                 "baseline_ref": "examples/good_output.json", "mutation": {"op": "replace", "pointer": "/decision/route", "value": "AUTO"},
                 "output_assertions": [{"pointer": "/decision/route", "equals": "AUTO"}]}]}
    def result(self):
        self.files['evals/eval_matrix.json'] = json.dumps(self.matrix)
        errors = []
        pack_regression_preflight(self.files, errors)
        return errors
    def test_example_control(self):
        self.assertEqual(self.result(), [])
    def test_two_unrelated_changes(self):
        self.bad['decision']['authority'] = 'INVENTED'
        self.files['examples/bad_output.json'] = json.dumps(self.bad)
        self.assertIn('PACK190_NEGATIVE_NOT_ISOLATED:bad', self.result())
    def test_negative_claim_is_not_oracle(self):
        self.matrix['example_quality'][1]['reviewer_disposition'] = 'READY'
        self.assertIn('PACK190_ORACLE_DRIFT:bad', self.result())
    def test_missing_case(self):
        self.matrix['example_quality'].pop()
        self.assertIn('PACK190_EXAMPLE_CASE_COVERAGE_MISMATCH', self.result())
    def test_unresolved_input(self):
        self.matrix['example_quality'][0]['input_ref'] = 'fixtures/missing.json'
        self.assertIn('PACK190_INPUT_OUTPUT_UNRESOLVED:ok', self.result())
    def test_unresolved_source(self):
        self.matrix['example_quality'][0]['source']['anchor'] = 'A policy that was never supplied.'
        self.assertIn('PACK190_SOURCE_ANCHOR_UNRESOLVED:ok', self.result())
    def test_wrong_output(self):
        self.matrix['example_quality'][0]['output_assertions'][0]['equals'] = 'AUTO'
        self.assertIn('PACK190_OUTPUT_ASSERTION_DRIFT:ok', self.result())
    def test_noop_negative(self):
        self.matrix['example_quality'][1]['mutation']['value'] = 'MANUAL'
        self.assertIn('PACK190_NEGATIVE_NOT_ISOLATED:bad', self.result())
    def test_unbound_control(self):
        self.files['examples/other.json'] = json.dumps(self.good)
        self.matrix['example_quality'][1]['baseline_ref'] = 'examples/other.json'
        self.assertIn('PACK190_NEGATIVE_NOT_ISOLATED:bad', self.result())
    def test_wrong_positive_status(self):
        self.good['status'] = 'RETURN'
        self.files['examples/good_output.json'] = json.dumps(self.good)
        self.assertIn('PACK190_RESPONSE_VERDICT_DRIFT:ok', self.result())
    def test_duplicate_case(self):
        self.matrix['example_quality'].append(self.matrix['example_quality'][0].copy())
        self.assertIn('PACK190_CASE_BINDING_INVALID:ok', self.result())
    def test_legacy_without_declaration(self):
        self.matrix.pop('example_quality')
        self.assertEqual(self.result(), [])


if __name__ == "__main__":
    unittest.main()
