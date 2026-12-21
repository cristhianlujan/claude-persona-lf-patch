"""Isolated runner contract fixtures: no live admission or semantic PASS claimed."""
import copy
import json
import runpy
import unittest
from pathlib import Path
from unittest.mock import patch

R = runpy.run_path(str(Path(__file__).resolve().parents[3] / "scripts/lf_profile_update_run.py"),
                   run_name="conditional_update_test")
STOP = R["Stop"]
EX = "EXEC-TEST-ONLY-ADAPT-12345678"
CODE = "PERFIL-TEST-ONLY"
SLUG = "test_only"
BASE = "a" * 40
HEAD = "b" * 40
TREE = "c" * 64
CAND = "d" * 64
REQ = "e" * 64
BRANCH = "lf/fixture"
CASE = {"schema_version": "PROFILE_OPERATIONAL_CASE_V1", "case_id": "NEW", "profile_slug": SLUG,
        "scope_expansion": {"baseline_tree_sha256": TREE, "request_sha256": REQ,
                            "parent_execution_id": "EXEC-TEST-PARENT", "target_code": CODE},
        "checks": [{"id": "C1", "op": "eq", "pointer": "/output/status", "value": "DONE"}]}
EXP = R["OPERATIONAL"]["scope_expansion_declaration"](CASE, TREE)
REVIEW = {"mode": "GPT_NATIVE_CURRENT_CONTEXT", "case_id": "NEW", "case_sha256": EXP["case_sha256"],
          "request_sha256": REQ}


def step(name, **data):
    return {"step_id": name, "evidence_ref": f"fixture:{HEAD}:{name}",
            "evidence_payload": {"step_result": "STEP_PASS_WITH_EVIDENCE", "blocking_codes": [], **data}}


def plan(mode="ADAPT", expansion=True):
    decision = {"decision": "UPDATE", "evolution_mode": mode, "github_write_permitted": False}
    if expansion:
        decision.update(scope_expansion_review=copy.deepcopy(REVIEW), scope_expansion_proof_run_id="123")
    return {"schema_version": "LF_PROFILE_UPDATE_NATIVE_PLAN_V1", "execution_id": EX, "mode": mode,
            "target_code": CODE, "profile_slug": SLUG, "bound_revision": BASE, "commit_sha": HEAD,
            "branch": BRANCH, "pr_number": 123,
            "pre_batches": [{"steps": [step("evolution_decision", **decision)]},
                            {"steps": [step("change_scope"), step("regression_plan"),
                                       step("pre_write_execution_binding_gate", bound_revision={"revision_sha": BASE})]}],
            "write_batch": {"steps": [step("github_write", branch=BRANCH, commit_sha=HEAD), step("github_readback")]},
            "semantic_steps": [step("semantic_judge", candidate_sha=HEAD, fixture="not actual evidence"),
                               step("regression_after", candidate_sha=HEAD, fixture="not actual evidence")]}


class ConditionalUpdateTests(unittest.TestCase):
    def validate(self, data):
        return R["validate_native_plan"](data, SLUG, CODE)

    def test_expansion_is_candidate_only(self):
        missing = R["plan_missing"](SLUG, {"NEW": CASE, "OLD": {}}, [], TREE, CAND, EXP)
        self.assertEqual([x["what"] for x in missing], ["CANDIDATE run of case NEW"])

    def test_normal_route_keeps_paired_runs(self):
        missing = R["plan_missing"](SLUG, {"NEW": CASE, "OLD": {}}, [], TREE, CAND)
        self.assertEqual(len(missing), 4)

    def test_existing_measured_baseline_still_requires_candidate(self):
        runs = [{"case_id": "OLD", "profile_tree_sha256": TREE},
                {"case_id": "NEW", "profile_tree_sha256": CAND}]
        self.assertEqual([x["what"] for x in R["plan_missing"](SLUG, {"NEW": CASE, "OLD": {}}, runs, TREE, CAND, EXP)],
                         ["CANDIDATE run of case OLD"])

    def test_candidate_only_old_case_does_not_waive_baseline(self):
        runs = [{"case_id": "OLD", "profile_tree_sha256": CAND},
                {"case_id": "NEW", "profile_tree_sha256": CAND}]
        self.assertEqual([x["what"] for x in R["plan_missing"](SLUG, {"NEW": CASE, "OLD": {}}, runs, TREE, CAND, EXP)],
                         ["BASE run of case OLD"])

    def test_selected_update_modes_preserved(self):
        for mode in R["NATIVE_MODES"]:
            with self.subTest(mode=mode):
                self.assertEqual(self.validate(plan(mode, mode == "ADAPT"))["mode"], mode)

    def test_expansion_review_for_patch_rejected(self):
        with self.assertRaisesRegex(STOP, "SCOPE_MODE_INVALID"):
            self.validate(plan("PATCH"))

    def test_declared_mode_must_equal_step37(self):
        data = plan()
        data["mode"] = "PATCH"
        with self.assertRaisesRegex(STOP, "DECISION_BINDING_INVALID"):
            self.validate(data)

    def test_wrong_candidate_write_rejected(self):
        data = plan()
        data["write_batch"]["steps"][0]["evidence_payload"]["commit_sha"] = BASE
        with self.assertRaisesRegex(STOP, "WRITE_BINDING_INVALID"):
            self.validate(data)

    def test_missing_semantic_steps_rejected(self):
        data = plan()
        data["semantic_steps"].pop()
        with self.assertRaisesRegex(STOP, "NATIVE_POST_EVIDENCE_REQUIRED"):
            self.validate(data)

    def test_wrong_candidate_semantic_evidence_rejected(self):
        data = plan()
        data["semantic_steps"][0] = {"step_id": "semantic_judge", "evidence_ref": "fixture:wrong",
                                     "evidence_payload": {"step_result": "STEP_PASS_WITH_EVIDENCE", "blocking_codes": []}}
        with self.assertRaisesRegex(STOP, "POST_CANDIDATE_BINDING_REQUIRED"):
            self.validate(data)

    def test_wrong_prewrite_revision_rejected(self):
        data = plan()
        data["bound_revision"] = HEAD
        with self.assertRaisesRegex(STOP, "DECISION_BINDING_INVALID"):
            self.validate(data)

    def test_scope_preflight_requires_exact_review(self):
        p = self.validate(plan())
        cases = {"NEW": CASE}
        runs = [{"case_id": "NEW", "profile_tree_sha256": CAND}]
        fn = R["preflight_operational"]
        with patch.dict(fn.__globals__, {"gather_operational": lambda *_: (cases, runs, TREE, CAND, [])}):
            self.assertEqual(fn(SLUG, None, p)["scope_expansion"], EXP)
            with self.assertRaisesRegex(STOP, "BLOCKED_SCOPE_EXPANSION_REVIEW_REQUIRED"):
                fn(SLUG, None)
            with self.assertRaisesRegex(STOP, "BLOCKED_SCOPE_EXPANSION_REVIEW_REQUIRED"):
                fn(SLUG, None, self.validate(plan("PATCH", False)))
            p["decision"]["scope_expansion_review"]["request_sha256"] = "0" * 64
            with self.assertRaisesRegex(STOP, "BLOCKED_SCOPE_EXPANSION_REVIEW_REQUIRED"):
                fn(SLUG, None, p)

    def test_actual_native_post_evidence_reused_not_synthetic(self):
        p = self.validate(plan())
        op = {"scope_expansion": [{**EXP, "status": "STRUCTURAL_CHECKS_MET", "checks_passed": 1, "checks_total": 1}]}
        proof = {"technical_validation": "PASS", "blocking_codes": [], "operational": op}
        out = R["native_post_steps"](SLUG, BASE, HEAD, "123", proof, p)
        self.assertEqual(out[1:], p["semantic_steps"])
        self.assertEqual(out[0]["step_id"], "deterministic_validation")
        for mutation in ({"scope_expansion_regression_evidence_missing": ["OLD"]},
                         {"regressed_checks": ["OLD:C1"]}, {"scope_expansion": []}):
            with self.assertRaisesRegex(STOP, "SCOPE_QUALIFICATION_INCOMPLETE"):
                R["native_post_steps"](SLUG, BASE, HEAD, "123", {**proof, "operational": {**op, **mutation}}, p)

    def test_native_batch_requires_exact_request_and_clean_receipts(self):
        steps = [step("evolution_decision")]
        body = R["steps_batch"](EX, steps)
        response = {"outcome": "BATCH_RECORDED", "execution_id": EX, "requested_count": 1,
                    "recorded_count": 1, "blocked_step_id": None,
                    "caller": {"method": R["_UPDATE_RESUME_METHOD"], "run_id": "123"},
                    "receipts": [{"step_id": "evolution_decision", "outcome": "STEP_RECORDED",
                                  "operation_code": "ACTUALIZACION_PERFIL_LF",
                                  "result": {"result": {"status": "STEP_PASS_WITH_EVIDENCE"}}}]}
        def log(reply, request=body):
            return "EXECUTION_ID: " + request["execution_id"] + "\nSTEPS_JSON: " + json.dumps(request["steps"]) + "\n" + json.dumps(reply)
        self.assertTrue(R["native_batch_matches"](log(response), 123, body))
        self.assertFalse(R["native_batch_matches"](log(response), 124, body))
        self.assertFalse(R["native_batch_matches"](log(response, {**body, "execution_id": "other"}), 123, body))
        altered = copy.deepcopy(body)
        altered["steps"][0]["evidence_ref"] = "other"
        self.assertFalse(R["native_batch_matches"](log(response, altered), 123, body))
        bad = copy.deepcopy(response)
        bad["receipts"][0]["result"]["result"]["status"] = "BLOCKED"
        self.assertFalse(R["native_batch_matches"](log(bad), 123, body))

    def test_verified_reconciled_prefix_can_be_reused(self):
        steps = [step("evolution_decision")]
        body = R["steps_batch"](EX, steps)
        response = {"outcome": "BATCH_RECONCILED", "execution_id": EX, "requested_count": 1,
                    "recorded_count": 0, "reconciled_count": 1, "blocked_step_id": None,
                    "reconciled_step_ids": ["evolution_decision"], "receipts": [],
                    "caller": {"method": R["_UPDATE_RESUME_METHOD"], "run_id": "123"}}
        log = "EXECUTION_ID: " + EX + "\nSTEPS_JSON: " + json.dumps(steps) + "\n" + json.dumps(response)
        self.assertTrue(R["native_batch_matches"](log, 123, body))


class NativeOperationalCaptureTests(unittest.TestCase):
    def fixture(self):
        # Test fixtures exercise materialization only; no model run is claimed.
        case = {"schema_version": "PROFILE_OPERATIONAL_CASE_V1",
                "profile_slug": SLUG, "case_id": "NEW",
                "checks": [{"id": "c", "op": "eq", "pointer": "/output/status", "value": "READY"}]}
        p = {"execution_id": EX, "profile_slug": SLUG, "mode": "ADAPT",
             "commit_sha": HEAD, "bound_revision": BASE}
        item = {"case_id": "NEW", "side": "CANDIDATE",
                "bind_to": {"profile_tree_sha256": CAND}}
        row = {"execution_id": EX, "profile_slug": SLUG, "case_id": "NEW",
               "profile_revision": HEAD, "profile_tree_sha256": CAND,
               "case_sha256": R["OPERATIONAL"]["canonical_sha256"](case),
               "recorded_at": "2026-12-09T11:00:00Z",
               "executor": {"mode": "GPT_NATIVE", "note": "Unit-test fixture; not a run."},
               "input_literal": "fixture input", "conditions": "fixture conditions",
               "validator": {"tool": "fixture validator", "valid": True, "errors": []},
               "output": {"status": "READY"}, "attestation": "NONE"}
        return p, item, case, row

    def test_transport_d_preserves_identity_and_pending_only(self):
        codec = runpy.run_path(str(R["ROOT"] / "scripts/lf_profile_evidence_transport.py"))
        p, item, case, row = self.fixture()
        row["output"]["detail"] = "á" * 2048
        original = {**plan(), "operational_runs": [row, {**row, "case_id": "EXISTING"}]}
        d = codec["pack"](original, "operational_runs")
        self.assertEqual(len(d["pool"]), 1)
        restored = R["validate_native_plan"](json.loads(json.dumps(d)), SLUG, CODE)
        self.assertEqual(restored, R["validate_native_plan"](original, SLUG, CODE))
        capture = R["prepare_native_operational_capture"]
        self.assertEqual(capture(restored, [item], {"NEW": case}),
                         capture(original, [item], {"NEW": case}))
        self.assertEqual(capture(restored, [], {"NEW": case}), ({}, []))
        restored["operational_runs"][0]["output"].clear()
        self.assertTrue(restored["operational_runs"][1]["output"])
        for field in ("refs", "pool"):
            broken = copy.deepcopy(d)
            broken[field].clear()
            with self.assertRaises(STOP):
                R["validate_native_plan"](broken, SLUG, CODE)
        damaged = copy.deepcopy(d)
        next(iter(damaged["pool"].values()))["status"] = "ALTERED"
        with self.assertRaises(STOP):
            R["validate_native_plan"](damaged, SLUG, CODE)
        d["body"]["commit_sha"] = BASE
        with self.assertRaises(STOP):
            R["validate_native_plan"](d, SLUG, CODE)

    def test_transport_fallback_and_context(self):
        codec = runpy.run_path(str(R["ROOT"] / "scripts/lf_profile_evidence_transport.py"))
        p = {"receipts": [{"output": {}}, {"output": {}}]}
        self.assertIs(codec["pack"](p, "receipts"), p)
        p["receipts"][0]["output"] = {"n": "X" * 1024}
        self.assertIs(codec["pack"](p, "receipts"), p)
        p["receipts"][1]["output"] = p["receipts"][0]["output"]
        for code in ("P1", "P2"):
            src = {**p, "profile_code": code, "ekb": {"note": "lesson"}, "descriptors": {}}
            self.assertEqual(codec["expand"](codec["pack"](src, "receipts")), src)
            ctx = codec["native_context"](p, {"s": "descriptor"}, {"note": "lesson"}, len)
            self.assertEqual(codec["expand"](ctx)["receipts"], p["receipts"])
            self.assertIn("pool", ctx)
            self.assertIs(codec["native_context"](p, {"s": "x" * 4096}, {"n": 1}, len), p)

    def test_seals_exact_output_and_is_idempotent(self):
        p, item, case, row = self.fixture()
        path, result = R["native_operational_run"](p, item, case, row)
        self.assertEqual((path, result), R["native_operational_run"](p, item, case, copy.deepcopy(row)))
        self.assertTrue(path.endswith(result["run_id"] + ".json"))
        self.assertEqual(result["schema_version"], "PROFILE_OPERATIONAL_RUN_V1")
        self.assertEqual(result["attestation"], "NONE")
        self.assertEqual(result["output_sha256"], R["OPERATIONAL"]["canonical_sha256"](row["output"]))

    def test_wrong_identity_and_fabricated_attestation_rejected(self):
        p, item, case, row = self.fixture()
        for field, value in (("case_sha256", "x" * 64), ("execution_id", "EXEC-OTHER"),
                             ("profile_revision", BASE), ("profile_tree_sha256", TREE),
                             ("attestation", "RUNTIME_ATTESTED")):
            with self.subTest(field=field), self.assertRaisesRegex(STOP, "BINDING_INVALID"):
                R["native_operational_run"](p, item, case, {**row, field: value})

    def test_missing_observations_never_synthesized(self):
        p, item, case, row = self.fixture()
        files, remaining = R["prepare_native_operational_capture"](p, [item], {"NEW": case})
        self.assertEqual(files, {})
        self.assertEqual(remaining, [item])
        bad = {**row, "validator": {"tool": "fixture", "valid": True, "errors": ["failure"]}}
        with self.assertRaisesRegex(STOP, "OBSERVATION_INCOMPLETE"):
            R["native_operational_run"](p, item, case, bad)

    def test_failure_retained_not_changed_to_pass(self):
        p, item, case, row = self.fixture()
        row["validator"] = {"tool": "fixture validator", "valid": False, "errors": ["failure"]}
        row["output"] = {"status": "BLOCKED"}
        _, result = R["native_operational_run"](p, item, case, row)
        self.assertFalse(result["validator"]["valid"])
        self.assertEqual(result["output"], row["output"])

    def test_only_applicable_missing_runs_captured(self):
        p, item, case, row = self.fixture()
        p["operational_runs"] = [row, {**row, "case_id": "EXISTING"}]
        files, remaining = R["prepare_native_operational_capture"](p, [item], {"NEW": case})
        self.assertEqual(len(files), 1)
        self.assertEqual(remaining, [])
        self.assertEqual(R["prepare_native_operational_capture"](p, [], {"NEW": case}), ({}, []))
        p["operational_runs"] = [row, row]
        with self.assertRaisesRegex(STOP, "OBSERVATION_AMBIGUOUS"):
            R["prepare_native_operational_capture"](p, [item], {"NEW": case})

    def test_dry_run_has_no_publication_effect(self):
        p, item, case, row = self.fixture()
        path, result = R["native_operational_run"](p, item, case, row)
        class NoEffects:
            dry = True
            def api(self, *args, **kwargs):
                raise AssertionError("dry run must not call GitHub")
        state, log = {}, []
        R["publish_native_operational_capture"](NoEffects(), p, {path: json.dumps(result)}, state,
                                                lambda: self.fail("dry run must not save"), log)
        self.assertEqual(state, {})
        self.assertEqual(log, ["DRY_RUN would capture 1 actual operational run(s)"])

    def test_capture_requests_only_missing_cases_after_verified_prefix(self):
        p, item, case, row = self.fixture()
        p["operational_runs"] = []
        calls = []
        fn = R["ensure_native_operational_evidence"]
        with patch.dict(fn.__globals__, {
            "preflight_operational": lambda *args, **kwargs: {"missing_runs": [item]},
            "gather_operational": lambda *args: ({"NEW": case}, [], TREE, CAND, []),
            "run": lambda *args: "same-bound-tree",
            "publish_native_operational_capture": lambda gh, plan, files, *rest: calls.append(files),
        }):
            with self.assertRaisesRegex(STOP, "NATIVE_EXECUTE_APPLICABLE_CASES_REQUIRED"):
                fn(None, p, None, {}, lambda: None, [])
        self.assertEqual(calls, [{}])



if __name__ == "__main__":
    unittest.main()
