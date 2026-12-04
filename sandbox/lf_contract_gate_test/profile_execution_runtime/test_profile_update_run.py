import hashlib
import json
import runpy
import unittest
from pathlib import Path
from subprocess import CompletedProcess, run as run_process
from tempfile import TemporaryDirectory
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[3]
M = runpy.run_path(str(ROOT / "scripts" / "lf_profile_update_run.py"), run_name="runner_test")
REPO = "o/r"
EX = "EXEC-ACTUALIZACION-PERFIL-LF-OIDC-12345678-aaaa"
A, B = "a" * 40, "b" * 40
PROOF = {"decision": "UPDATE_REQUIRED", "update_basis": ["OPERATIONAL_COVERAGE"], "score": 15, "required": 15,
         "proof_sha256": "c" * 64, "schema": "S26_PROFILE_MEASUREMENT_V1", "profile_slug": "p_x", "blocking_codes": [], "failed_dimensions": []}
OP = {"base_passed": 4, "candidate_passed": 9, "checks_total": 9, "semantic_pending": ["a", "b"]}


class RunnerBuildersTest(unittest.TestCase):
    def valid(self, steps):
        return M["validate_body"](M["steps_batch"](EX, steps), REPO)

    def test_pre_steps_pass_the_real_issue_validator_and_cover_the_chain(self):
        steps = M["build_pre_steps"]("p_x", "PERFIL-X", A, "123", PROOF, [{"path": "profiles/p_x/SKILL.md", "blob_sha": "d" * 40}], ["WEB:OP01"])
        self.assertEqual([s["step_id"] for s in steps], ["router", "profile_resolve", "baseline_read", "method_selection", "evolution_decision", "change_scope", "regression_plan", "pre_write_execution_binding_gate"])
        self.assertEqual(self.valid(steps)["action"], "profile_update_record_batch")

    def test_pre_write_binds_the_anchor_revision_without_rebind(self):
        steps = M["build_pre_steps"]("p_x", "PERFIL-X", A, "123", PROOF, [], ["x"])
        pre = steps[-1]["evidence_payload"]
        self.assertEqual(pre["bound_revision"], {"revision_sha": A})
        self.assertIs(pre["rebind_performed"], False)

    def test_post_and_close_steps_are_valid_and_judge_is_declared_not_independent(self):
        post = M["build_post_steps"](EX, "p_x", A, B, "456", {})
        self.assertEqual([s["step_id"] for s in post], ["deterministic_validation", "semantic_judge", "regression_after"])
        self.assertIs(post[1]["evidence_payload"]["independent"], False)
        self.valid(post)
        close = M["build_close_steps"]("p_x", "e" * 40, B, "456", "f" * 40, "1" * 40, "PACK", "NO_HABILITADO")
        self.assertEqual([s["step_id"] for s in close], ["post_merge_reconcile", "close", "report_output"])
        self.valid(close)

    def test_behavioral_change_requires_independent_review(self):
        build = M["build_post_steps"]
        with self.assertRaisesRegex(M["Stop"], "BLOCKED_OPERATIONAL_REVIEW_REQUIRED"):
            build(EX, "p_x", A, B, "456", OP)
        review = {"source_ref": "git:main:receipt.json", "case_id": "CASE-1",
                  "verdict": "PASS_TO_COMPOSER", "comparison_sha256": "a" * 64, "receipt_sha256": "b" * 64,
                  "comparison_evidence_sha256": "c" * 64,
                  "holdout_result": "NOT_TESTED_BY_OPERATIONAL_COMPARISON"}
        actual = build(EX, "p_x", A, B, "456", OP, review=review)
        self.assertEqual(actual[1]["evidence_ref"], review["source_ref"])
        self.assertIs(actual[1]["evidence_payload"]["independent"], True)
        self.assertEqual(actual[1]["evidence_payload"]["router_direct_consistency"], "NOT_TESTED")
        self.valid(actual)

    def test_structural_gain_cannot_substitute_for_measured_operational_gain(self):
        validate = M["validate_operational_proof"]
        review = {"base_tree": "a" * 64, "candidate_tree": "b" * 64, "comparison_evidence_sha256": "c" * 64}
        proof = {"base_tree_sha256": review["base_tree"], "candidate_tree_sha256": review["candidate_tree"],
                 "comparison_evidence_sha256": review["comparison_evidence_sha256"],
                 "status": "MEASURED", "improved_checks": ["case:check"], "regressed_checks": []}
        validate(proof, review)
        with self.assertRaisesRegex(M["Stop"], "BLOCKED_OPERATIONAL_GAIN_NOT_DEMONSTRATED"):
            validate({**proof, "improved_checks": []}, review)
        with self.assertRaisesRegex(M["Stop"], "BLOCKED_OPERATIONAL_PROOF_REVIEW_MISMATCH"):
            validate({**proof, "cases_unmeasured": ["case"]}, review)
        with self.assertRaisesRegex(M["Stop"], "BLOCKED_OPERATIONAL_PROOF_REVIEW_MISMATCH"):
            validate({**proof, "candidate_tree_sha256": "c" * 64}, review)
        with self.assertRaisesRegex(M["Stop"], "BLOCKED_OPERATIONAL_PROOF_REVIEW_MISMATCH"):
            validate({**proof, "comparison_evidence_sha256": "d" * 64}, review)

    def test_unknown_action_is_rejected_by_the_validator(self):
        with self.assertRaises(ValueError):
            M["validate_body"]({"schema_version": "LF_PROFILE_UPDATE_REQUEST_V1", "action": "other"}, REPO)



class GovernedIssueTransportTest(unittest.TestCase):
    def test_transport_emits_labeled_event_after_issue_exists(self):
        class FakeGh:
            repo = REPO
            dry = False

            def __init__(self):
                self.calls = []

            def api(self, path, method="GET", body=None):
                self.calls.append((path, method, body))
                if path == "issues" and method == "POST":
                    return {"number": 99}
                if path == "issues/99/labels" and method == "POST":
                    return [{"name": "lf-profile-update-governed"}]
                if path.startswith("actions/workflows/"):
                    return {"workflow_runs": [{"id": 100, "status": "completed"}]}
                raise AssertionError(("unexpected API call", path, method))

            def wait(self, fn, what, timeout=900, every=15):
                # Simulate a new workflow run only after the issue is labeled.
                self.assert_labeled = any(path == "issues/99/labels" for path, _, _ in self.calls)
                assert self.assert_labeled, "label event missing before polling"
                return {"id": 101, "status": "completed", "conclusion": "success"}

        gh = FakeGh()
        request = {"schema_version": "LF_PROFILE_UPDATE_REQUEST_V1", "action": "profile_evolution_proof",
                   "mode": "measure", "profile_slug": "p_x",
                   "base_sha": A, "candidate_sha": "0" * 40}
        run_id = M["submit"](gh, "Proof", request, [])
        self.assertEqual(run_id, 101)
        creates = [c for c in gh.calls if c[0] == "issues" and c[1] == "POST"]
        labels = [c for c in gh.calls if c[0] == "issues/99/labels" and c[1] == "POST"]
        self.assertEqual(len(creates), 1)
        self.assertNotIn("labels", creates[0][2])
        self.assertEqual(labels, [("issues/99/labels", "POST", {"labels": ["lf-profile-update-governed"]})])
        self.assertLess(gh.calls.index(creates[0]), gh.calls.index(labels[0]))

    def test_dry_run_does_not_open_or_label_issue(self):
        class FakeGh:
            repo = REPO
            dry = True
            def api(self, *args, **kwargs):
                raise AssertionError("dry-run attempted an API call")

        request = {"schema_version": "LF_PROFILE_UPDATE_REQUEST_V1", "action": "profile_evolution_proof",
                   "mode": "measure", "profile_slug": "p_x",
                   "base_sha": A, "candidate_sha": "0" * 40}
        log = []
        self.assertIsNone(M["submit"](FakeGh(), "Proof", request, log))
        self.assertEqual(len(log), 1)


class PreflightTest(unittest.TestCase):
    CASES = {"C1": {}, "C2": {}}

    def run_for(self, case_id, tree):
        return {"case_id": case_id, "profile_tree_sha256": tree}

    def test_nothing_missing_when_both_trees_have_a_run_per_case(self):
        runs = [self.run_for(c, t) for c in self.CASES for t in ("B" * 64, "C" * 64)]
        self.assertEqual(M["plan_missing"]("p_x", self.CASES, runs, "B" * 64, "C" * 64), [])

    def test_missing_candidate_run_says_what_where_and_which_hash(self):
        runs = [self.run_for(c, "B" * 64) for c in self.CASES]
        miss = M["plan_missing"]("p_x", self.CASES, runs, "B" * 64, "C" * 64)
        self.assertEqual(len(miss), 2)
        self.assertEqual({m["bind_to"]["profile_tree_sha256"] for m in miss}, {"C" * 64})
        self.assertTrue(all(m["where"].startswith("skills/profile_creator/operational_cases/p_x/runs/RUN-") for m in miss))
        self.assertTrue(all("profile_tree_sha256 (hash below)" in m["required_fields"] for m in miss))

    def test_a_run_bound_to_another_tree_does_not_count(self):
        runs = [self.run_for("C1", "D" * 64), self.run_for("C2", "D" * 64)]
        self.assertEqual(len(M["plan_missing"]("p_x", self.CASES, runs, "B" * 64, "C" * 64)), 4)

    def test_blocked_carries_code_why_missing_and_how(self):
        b = M["Blocked"]("X", "why", [{"what": "w"}], "how")
        self.assertEqual(set(b.detail), {"status", "code", "why", "missing", "how"})
        self.assertEqual(b.detail["status"], "BLOCKED")


class OperationalCheckpointTest(unittest.TestCase):
    BASE = "a" * 64
    CANDIDATE = "b" * 64
    CASE = {"case_id": "C1", "input_literal": "La misma entrada.\n"}

    def recorded(self, tree, text):
        return {"case_id": "C1", "profile_tree_sha256": tree, "input_literal": text,
                "_trusted_run_file": f"p_x/runs/{tree}.json", "output": {"value": text}}

    def test_prepare_requests_native_execution_with_exact_input_before_candidate_exists(self):
        pairs, pending = M["prepare_comparison"]("p_x", {"C1": self.CASE}, [], self.BASE, None)
        self.assertEqual(pairs["paired_cases"], [])
        self.assertEqual([item["action"] for item in pending],
                         ["CONTINUE_NATIVE_PROFILE_EXECUTION", "AUTHOR_CANDIDATE_AFTER_BASELINE"])
        self.assertEqual(pending[0]["input_literal"], self.CASE["input_literal"])
        self.assertEqual(pending[0]["input_sha256"], hashlib.sha256(self.CASE["input_literal"].encode()).hexdigest())

    def test_mismatched_literal_never_becomes_a_pair(self):
        original = self.recorded(self.BASE, self.CASE["input_literal"])
        candidate = self.recorded(self.CANDIDATE, self.CASE["input_literal"].strip())
        pairs, pending = M["prepare_comparison"]("p_x", {"C1": self.CASE}, [original, candidate],
                                                 self.BASE, self.CANDIDATE)
        self.assertEqual(pairs["paired_cases"], [])
        self.assertEqual(pending[0]["action"], "RECONCILE_MISMATCHED_RUN_INPUT")

    def test_historical_input_guides_new_runs_without_counting_as_current_evidence(self):
        historical = self.recorded("c" * 64, self.CASE["input_literal"])
        case = {"case_id": "C1", "description": "Existing case."}
        pairs, pending = M["prepare_comparison"]("p_x", {"C1": case}, [historical],
                                                 self.BASE, self.CANDIDATE)
        self.assertEqual(pairs["paired_cases"], [])
        self.assertEqual([row["arm"] for row in pending], ["original", "candidate"])
        self.assertTrue(all(row["input_literal"] == self.CASE["input_literal"] for row in pending))

    def test_matching_pair_reaches_review_checkpoint(self):
        preflight = M["preflight_operational"]
        trusted = {"C1": self.CASE}, [
            self.recorded(self.BASE, self.CASE["input_literal"]),
            self.recorded(self.CANDIDATE, self.CASE["input_literal"]),
        ], self.BASE, self.CANDIDATE, []
        with patch.dict(preflight.__globals__, {"gather_operational": lambda *args: trusted,
                                                   "read_review": lambda slug, packet, revision: (None, packet)}):
            result = preflight("p_x", Path("candidate"))
        self.assertEqual(result["next_action"], "INDEPENDENT_QUALITY_PACK_REVIEW")
        self.assertEqual(len(result["review_bundle"]["paired_cases"]), 1)
        self.assertEqual(set(result["review_bundle"]["paired_cases"][0]["runs"]), {"original", "candidate"})

    def test_no_case_requires_explicit_structural_scope(self):
        preflight = M["preflight_operational"]
        with patch.dict(preflight.__globals__, {"gather_operational": lambda *args: ({}, [], self.BASE, self.CANDIDATE, [])}):
            self.assertEqual(preflight("p_x", Path("candidate"))["next_action"], "RESOLVE_OPERATIONAL_CASE")
            self.assertEqual(preflight("p_x", Path("candidate"), "structural")["scope"], "STRUCTURAL_ONLY")
            proposed = preflight("p_x", None, proposed_case=self.CASE)
            self.assertEqual(proposed["next_action"], "REGISTER_OPERATIONAL_CASE")
            self.assertEqual(proposed["case"], self.CASE)

    def test_quality_pack_receipt_must_be_independent_complete_and_bound_to_exact_pair(self):
        load = M["read_review"]
        root = ROOT / "profiles/quality_pack/fixtures/independent_chat_semantic_review"
        packet = json.loads((root / "valid_receipt.json").read_text(encoding="utf-8"))
        comparison = {"paired_cases": [{"input_literal": "fixed", "output": {"value": 1}}]}
        digest = M["OPERATIONAL"]["canonical_sha256"](comparison)
        packet["review_case_id"] = f"PROFILE-UPDATE-{digest[:24]}"
        packet["source_bundle"].update(artifact_ref="bundle://comparison.json", artifact_sha_or_digest=digest)
        packet["quality_review"]["reviewed_artifact"] = f"bundle://comparison.json#sha256={digest}"
        packet["quality_review"]["verdict"] = "PASS_TO_COMPOSER"
        packet["quality_review"]["blocking_codes"] = []
        scores = packet["quality_review"]["score_breakdown"]
        for field in scores.keys() - {"total"}:
            scores[field] = 5
        scores["total"] = 25

        def tracked_read(*args, **kwargs):
            return CompletedProcess(args, 0, json.dumps(packet).encode(), b"")

        with patch.dict(load.__globals__, {"run": lambda commands: commands[-1]}), patch(
            "subprocess.run", side_effect=tracked_read
        ):
            result, pending = load("p_x", comparison, A)
            self.assertEqual(result["comparison_sha256"], digest)
            self.assertIsNone(pending)
            packet["source_bundle"]["artifact_sha_or_digest"] = "0" * 64
            with self.assertRaisesRegex(M["Stop"], "BLOCKED_OPERATIONAL_REVIEW_BINDING_MISMATCH"):
                load("p_x", comparison, A)
            packet["source_bundle"]["artifact_sha_or_digest"] = digest
            packet["reviewer_is_producer"] = True
            with self.assertRaisesRegex(M["Stop"], "BLOCKED_OPERATIONAL_REVIEW_INVALID"):
                load("p_x", comparison, A)

    def test_complete_checkpoint_chain_reads_git_and_rejects_changed_records(self):
        preflight = M["preflight_operational"]
        operational = M["OPERATIONAL"]
        fixture = ROOT / "profiles/quality_pack/fixtures/independent_chat_semantic_review/valid_receipt.json"
        with TemporaryDirectory(prefix="lf-update-test-") as directory:
            root = Path(directory)
            repo, candidate = root / "repo", root / "candidate"
            repo.mkdir()
            candidate.mkdir()

            def git(*args):
                return run_process(["git", *args], cwd=repo, check=True, capture_output=True, text=True).stdout.strip()

            def commit(message):
                git("add", ".")
                git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.test", "commit", "-qm", message)
                return git("rev-parse", "HEAD")

            def put(path, value):
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(json.dumps(value), encoding="utf-8")

            git("init", "-q")
            git("config", "core.autocrlf", "false")
            baseline = repo / "profiles/p_x"
            baseline.mkdir(parents=True)
            (baseline / "SKILL.md").write_bytes(b"original\n")
            (candidate / "SKILL.md").write_bytes(b"candidate\n")
            case_root = repo / M["OP_REL"] / "p_x"
            case = {**self.CASE, "schema_version": operational["CASE_SCHEMA"], "profile_slug": "p_x",
                    "checks": [{"id": "correct_result", "pointer": "/output/result", "op": "eq", "value": "correct"}]}
            put(case_root / "C1.case.json", case)
            base_revision = commit("Freeze profile and case")

            with patch.dict(preflight.__globals__, {"ROOT": repo}):
                checkpoint = preflight("p_x", candidate, base_ref=base_revision, trusted_ref=base_revision)
                self.assertEqual(checkpoint["next_action"], "CONTINUE_OPERATIONAL_COMPARISON")
                self.assertEqual(len(checkpoint["pending"]), 2)

                for item in checkpoint["pending"]:
                    arm = item["arm"]
                    output = {"result": "wrong" if arm == "original" else "correct"}
                    put(case_root / f"runs/{arm}.json", {
                        "schema_version": operational["RUN_SCHEMA"], "profile_slug": "p_x", "run_id": arm,
                        "case_id": "C1", "profile_tree_sha256": item["profile_tree_sha256"],
                        "input_literal": item["input_literal"], "attestation": "NONE",
                        "validator": {"valid": True}, "output": output,
                        "output_sha256": operational["canonical_sha256"](output),
                    })
                runs_revision = commit("Record synthetic inputs and outputs")
                checkpoint = preflight("p_x", candidate, base_ref=base_revision, trusted_ref=runs_revision)
                self.assertEqual(checkpoint["next_action"], "INDEPENDENT_QUALITY_PACK_REVIEW")

                bundle = checkpoint["review_bundle"]
                packet = json.loads(fixture.read_text(encoding="utf-8"))
                packet["review_case_id"] = bundle["review_case_id"]
                digest = bundle["artifact_sha256"]
                packet["source_bundle"].update(artifact_ref=bundle["artifact_ref"], artifact_sha_or_digest=digest)
                review = packet["quality_review"]
                review.update(reviewed_artifact=f"bundle://comparison.json#sha256={digest}",
                              verdict="PASS_TO_COMPOSER", blocking_codes=[])
                for field in review["score_breakdown"]:
                    review["score_breakdown"][field] = 25 if field == "total" else 5
                put(repo / bundle["trusted_receipt_path"], packet)
                approved_revision = commit("Record synthetic independent-review fixture")
                ready = preflight("p_x", candidate, base_ref=base_revision, trusted_ref=approved_revision)
                self.assertEqual(ready["status"], "READY")
                proof = operational["evaluate"](case_root.parent, "p_x", baseline, candidate)
                M["validate_operational_proof"](proof, ready["review"])

                put(case_root / "C1.case.json", {**case, "description": "Scope modified after review."})
                changed_revision = commit("Change a case without altering its predicate")
                stale = preflight("p_x", candidate, base_ref=base_revision, trusted_ref=changed_revision)
                self.assertEqual(stale["next_action"], "INDEPENDENT_QUALITY_PACK_REVIEW")
                changed = operational["evaluate"](case_root.parent, "p_x", baseline, candidate)
                self.assertEqual(changed["improved_checks"], proof["improved_checks"])
                with self.assertRaisesRegex(M["Stop"], "BLOCKED_OPERATIONAL_PROOF_REVIEW_MISMATCH"):
                    M["validate_operational_proof"](changed, ready["review"])


if __name__ == "__main__":
    unittest.main()
