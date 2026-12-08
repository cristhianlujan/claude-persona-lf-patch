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


class SimulationReceiptRegression(unittest.TestCase):
    """Source-bound negative coverage; never execute candidate code."""
    MODES = ["READY_FOR_REVIEW", "RETURN_TO_ORCHESTRATOR",
             "RETURN_TO_WORKER_FOR_SELF_REPAIR", "BLOCK_PIPELINE"]

    def setUp(self):
        self.files = fixture()
        self.schema = {"properties": {
            "status": {"enum": list(self.MODES)},
            "scenarios": {"type": "array", "items": {"properties": {
                "status": {"enum": ["PLANNED", "EXECUTED"]},
                "receipt_refs": {"type": "array", "items": {"type": "string"}},
            }}},
        }}
        self.matrix = json.loads(self.files["evals/eval_matrix.json"])
        self.matrix["cases"].append({"id": "unsubstantiated_simulation_execution",
            "fixture": "examples/good.json", "expected_status": "BLOCK_PIPELINE"})
        self.contract = self.matrix["local_regression_contract"]
        self.contract["checks"]["unsubstantiated_simulation_execution"] = ["executed_without_receipt"]
        self.contract["check_properties"]["executed_without_receipt"] = {
            "assertion": "READY_FOR_REVIEW: EXECUTED sin receipt_refs produce SIMULATION_RECEIPT_MISSING.",
            "runner_anchor": "validate(without_receipt)",
        }
        self.files["validators/run.py"] += "\n# nominal negative\nvalidate(without_receipt)\n"

    def add_property(self, modes, name="executed_without_receipt_non_ready",
                     assertion=None, anchor=None):
        self.contract["checks"]["unsubstantiated_simulation_execution"].append(name)
        self.contract["check_properties"][name] = {
            "assertion": assertion or ("Con estado " + ", ".join(modes) +
                ", nominal EXECUTED sin receipt_refs también produce SIMULATION_RECEIPT_MISSING:nominal."),
            "runner_anchor": anchor or '"SIMULATION_RECEIPT_MISSING:nominal" in validate(item) for item in non_ready_without_receipt',
        }
        self.files["validators/run.py"] += (
            '\nall("SIMULATION_RECEIPT_MISSING:nominal" in validate(item) for item in non_ready_without_receipt)\n')

    def result(self):
        self.files["schemas/output.schema.json"] = json.dumps(self.schema)
        self.files["evals/eval_matrix.json"] = json.dumps(self.matrix)
        errors = []
        pack_regression_preflight(self.files, errors)
        return errors

    def test_original_ready_only_regression_rejected(self):
        self.assertEqual(self.result(), [
            "PACK180_SIMULATION_RECEIPT_NEGATIVE_MODE_UNCOVERED:" + mode
            for mode in sorted(self.MODES[1:])])

    def test_repaired_cross_mode_property_admitted(self):
        self.add_property(self.MODES[1:])
        self.assertEqual(self.result(), [])

    def test_coverage_can_use_multiple_named_properties(self):
        self.add_property(self.MODES[1:2], "return_evidence")
        self.add_property(self.MODES[2:], "other_failure_evidence")
        self.assertEqual(self.result(), [])

    def test_one_missing_mode_rejected(self):
        self.add_property(self.MODES[1:3])
        self.assertEqual(self.result(), ["PACK180_SIMULATION_RECEIPT_NEGATIVE_MODE_UNCOVERED:BLOCK_PIPELINE"])

    def test_new_schema_mode_is_not_silently_ignored(self):
        self.add_property(self.MODES[1:])
        self.schema["properties"]["status"]["enum"].append("PAUSE_FOR_REVIEW")
        self.assertEqual(self.result(), ["PACK180_SIMULATION_RECEIPT_NEGATIVE_MODE_UNCOVERED:PAUSE_FOR_REVIEW"])

    def test_positive_property_is_not_negative_coverage(self):
        self.add_property(self.MODES[1:], assertion=", ".join(self.MODES[1:]) +
                          ": EXECUTED con receipt_refs válidos.")
        self.assertEqual(len(self.result()), 3)

    def test_unbound_property_cannot_establish_coverage(self):
        self.add_property(self.MODES[1:])
        self.contract["checks"]["unsubstantiated_simulation_execution"].pop()
        self.assertIn("PACK180_SIMULATION_RECEIPT_NEGATIVE_MODE_UNCOVERED:BLOCK_PIPELINE", self.result())

    def test_unresolved_runner_anchor_cannot_establish_coverage(self):
        self.add_property(self.MODES[1:], anchor="unresolved_negative_test()")
        self.assertIn("PACK180_SIMULATION_RECEIPT_NEGATIVE_MODE_UNCOVERED:BLOCK_PIPELINE", self.result())

    def test_missing_regression_contract_rejected(self):
        self.matrix.pop("local_regression_contract")
        self.assertEqual(self.result(), ["PACK180_SIMULATION_RECEIPT_REGRESSION_REQUIRED"])

    def test_missing_matrix_rejected_when_obligation_applies(self):
        self.matrix = {}
        self.assertEqual(self.result(), ["PACK180_SIMULATION_RECEIPT_REGRESSION_REQUIRED"])

    def test_unrelated_profile_not_forced_to_add_simulation(self):
        self.schema["properties"].pop("scenarios")
        self.assertEqual(self.result(), [])

    def test_simulations_without_executed_mode_not_applicable(self):
        self.schema["properties"]["scenarios"]["items"]["properties"]["status"]["enum"] = ["PLANNED"]
        self.assertEqual(self.result(), [])

    def test_nested_representation_and_alternative_property_name(self):
        fields = self.schema["properties"]
        fields["payload"] = {"properties": {"simulations": fields.pop("scenarios")}}
        self.add_property(self.MODES[1:], "custom_receipt_boundary")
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
