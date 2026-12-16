#!/usr/bin/env python3
import importlib.util
from pathlib import Path
import json
import tempfile
import unittest

SOURCE = Path(__file__).with_name("lf_train_required_check_guard.py")
SPEC = importlib.util.spec_from_file_location("train_required_check_guard", SOURCE)
guard = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(guard)

HEAD = "a" * 40


def check(name, conclusion="success", *, status="completed", head=HEAD, run_id=None, started_at=None):
    result = {"name": name, "conclusion": conclusion, "status": status, "head_sha": head}
    if run_id is not None:
        result["id"] = run_id
    if started_at is not None:
        result["started_at"] = started_at
    return result


def valid_set():
    return {"check_runs": [
        check("lf-independent-change-admission"),
        check("ig-runtime-candidate-judge"),
        check("PASE"),
        check("migration-source-parity"),
    ]}


class RequiredPaseChecksTests(unittest.TestCase):
    def setUp(self):
        self.required = guard.load_required_checks()

    def test_required_checks_are_loaded_from_versioned_file(self):
        self.assertEqual(self.required, (
            "lf-independent-change-admission", "ig-runtime-candidate-judge", "PASE",
            "migration-source-parity",
        ))

    def test_success_set_passes_on_exact_head(self):
        self.assertEqual(guard.evaluate(valid_set(), HEAD, self.required, final=True),
                         (0, "PASS_TRAIN_REQUIRED_PASE_CHECKS"))

    def test_paginated_check_runs_are_combined(self):
        pages = [
            {"check_runs": [check("lf-independent-change-admission")]},
            {"check_runs": [check("ig-runtime-candidate-judge")]},
            {"check_runs": [check("PASE")]},
            {"check_runs": [check("migration-source-parity")]},
        ]
        self.assertEqual(guard.evaluate(pages, HEAD, self.required, final=True),
                         (0, "PASS_TRAIN_REQUIRED_PASE_CHECKS"))

    def test_cancelled_older_run_is_ignored_when_newest_exact_head_succeeds(self):
        payload = {"check_runs": [
            check("lf-independent-change-admission", "cancelled", run_id=10),
            check("lf-independent-change-admission", "success", run_id=11),
            check("ig-runtime-candidate-judge", "success", run_id=12),
            check("PASE", "success", run_id=13),
            check("migration-source-parity", "success", run_id=14),
        ]}
        self.assertEqual(guard.evaluate(payload, HEAD, self.required, final=True),
                         (0, "PASS_TRAIN_REQUIRED_PASE_CHECKS"))

    def test_newest_failure_blocks_even_when_older_run_succeeded(self):
        payload = {"check_runs": [
            check("lf-independent-change-admission", "success", run_id=10),
            check("lf-independent-change-admission", "failure", run_id=11),
            check("ig-runtime-candidate-judge", "success", run_id=12),
            check("PASE", "success", run_id=13),
        ]}
        code, message = guard.evaluate(payload, HEAD, self.required, final=True)
        self.assertEqual(code, guard.BLOCK)
        self.assertIn("FAIL_TRAIN_REQUIRED_CHECK_NOT_SUCCESS", message)
        self.assertIn("conclusion=failure", message)

    def test_newest_in_progress_waits_even_when_older_run_succeeded(self):
        payload = {"check_runs": [
            check("lf-independent-change-admission", "success", run_id=10),
            check("lf-independent-change-admission", None, status="in_progress", run_id=11),
            check("ig-runtime-candidate-judge", "success", run_id=12),
            check("PASE", "success", run_id=13),
        ]}
        code, message = guard.evaluate(payload, HEAD, self.required)
        self.assertEqual(code, guard.WAIT)
        self.assertIn("WAIT_TRAIN_REQUIRED_CHECK_PENDING", message)

    def test_skipped_blocks_explicitly(self):
        payload = valid_set()
        payload["check_runs"][0]["conclusion"] = "skipped"
        code, message = guard.evaluate(payload, HEAD, self.required, final=True)
        self.assertEqual(code, guard.BLOCK)
        self.assertIn("FAIL_TRAIN_REQUIRED_CHECK_NOT_SUCCESS", message)
        self.assertIn("conclusion=skipped", message)

    def test_neutral_blocks_explicitly(self):
        payload = valid_set()
        payload["check_runs"][1]["conclusion"] = "neutral"
        code, message = guard.evaluate(payload, HEAD, self.required, final=True)
        self.assertEqual(code, guard.BLOCK)
        self.assertIn("FAIL_TRAIN_REQUIRED_CHECK_NOT_SUCCESS", message)
        self.assertIn("conclusion=neutral", message)

    def test_missing_check_blocks_explicitly(self):
        payload = {"check_runs": [check("lf-independent-change-admission"), check("PASE")]}
        code, message = guard.evaluate(payload, HEAD, self.required, final=True)
        self.assertEqual(code, guard.BLOCK)
        self.assertIn("FAIL_TRAIN_REQUIRED_CHECK_MISSING", message)
        self.assertIn("ig-runtime-candidate-judge", message)

    def test_missing_check_waits_before_final_poll(self):
        payload = {"check_runs": [check("lf-independent-change-admission"), check("PASE")]}
        code, message = guard.evaluate(payload, HEAD, self.required)
        self.assertEqual(code, guard.WAIT)
        self.assertIn("WAIT_TRAIN_REQUIRED_CHECK_MISSING", message)

    def test_exact_head_mismatch_blocks(self):
        payload = valid_set()
        payload["check_runs"][1]["head_sha"] = "b" * 40
        code, message = guard.evaluate(payload, HEAD, self.required, final=True)
        self.assertEqual(code, guard.BLOCK)
        self.assertIn("FAIL_TRAIN_REQUIRED_CHECK_HEAD_MISMATCH", message)

    def test_other_skipped_pase_checks_are_ignored(self):
        payload = valid_set()
        payload["check_runs"].append(check("pase-merge-gate", "skipped"))
        payload["check_runs"].append(check("PASE / MIGRATION_SOURCE_PARITY", "skipped"))
        self.assertEqual(guard.evaluate(payload, HEAD, self.required, final=True),
                         (0, "PASS_TRAIN_REQUIRED_PASE_CHECKS"))

    def test_pending_check_waits_then_blocks_if_still_pending(self):
        payload = valid_set()
        payload["check_runs"][0]["status"] = "in_progress"
        self.assertEqual(guard.evaluate(payload, HEAD, self.required)[0], guard.WAIT)
        code, message = guard.evaluate(payload, HEAD, self.required, final=True)
        self.assertEqual(code, guard.BLOCK)
        self.assertIn("FAIL_TRAIN_REQUIRED_CHECK_NOT_COMPLETED", message)

    def test_check_added_to_file_but_absent_from_pr_blocks(self):
        with tempfile.TemporaryDirectory() as temp:
            config = Path(temp) / "required.json"
            config.write_text(json.dumps({
                "schema_version": "lf-train-required-pre-apply-checks/v1",
                "required_checks": [*self.required, "pase-merge-gate"],
            }), encoding="utf-8")
            required = guard.load_required_checks(config)
        code, message = guard.evaluate(valid_set(), HEAD, required, final=True)
        self.assertEqual(code, guard.BLOCK)
        self.assertIn("FAIL_TRAIN_REQUIRED_CHECK_MISSING check=pase-merge-gate", message)

    def test_missing_pase_blocks_with_required_checks(self):
        payload = valid_set()
        payload["check_runs"] = [row for row in payload["check_runs"] if row["name"] != "PASE"]
        code, message = guard.evaluate(payload, HEAD, self.required, final=True)
        self.assertEqual(code, guard.BLOCK)
        self.assertIn("FAIL_TRAIN_REQUIRED_CHECK_MISSING check=PASE", message)

    def test_missing_migration_source_parity_blocks(self):
        payload = valid_set()
        payload["check_runs"] = [
            row for row in payload["check_runs"]
            if row["name"] != "migration-source-parity"
        ]
        code, message = guard.evaluate(payload, HEAD, self.required, final=True)
        self.assertEqual(code, guard.BLOCK)
        self.assertIn(
            "FAIL_TRAIN_REQUIRED_CHECK_MISSING check=migration-source-parity",
            message,
        )

    def test_failed_migration_source_parity_blocks(self):
        payload = valid_set()
        next(
            row for row in payload["check_runs"]
            if row["name"] == "migration-source-parity"
        )["conclusion"] = "failure"
        code, message = guard.evaluate(payload, HEAD, self.required, final=True)
        self.assertEqual(code, guard.BLOCK)
        self.assertIn(
            "FAIL_TRAIN_REQUIRED_CHECK_NOT_SUCCESS check=migration-source-parity",
            message,
        )

    def test_failed_pase_blocks(self):
        payload = valid_set()
        payload["check_runs"][2]["conclusion"] = "failure"
        code, message = guard.evaluate(payload, HEAD, self.required, final=True)
        self.assertEqual(code, guard.BLOCK)
        self.assertIn("FAIL_TRAIN_REQUIRED_CHECK_NOT_SUCCESS check=PASE", message)
        self.assertIn("conclusion=failure", message)

    def test_pending_pase_blocks_on_final_poll(self):
        payload = valid_set()
        payload["check_runs"][2].update(status="in_progress", conclusion=None)
        code, message = guard.evaluate(payload, HEAD, self.required, final=True)
        self.assertEqual(code, guard.BLOCK)
        self.assertIn("FAIL_TRAIN_REQUIRED_CHECK_NOT_COMPLETED check=PASE", message)


EXPECTED_WORKFLOWS = {
    "lf-independent-change-admission": ".github/workflows/lf-independent-change-admission.yml",
    "ig-runtime-candidate-judge": ".github/workflows/lf-ig-runtime-candidate-judge.yml",
    "PASE": ".github/workflows/pase.yml",
    "migration-source-parity": ".github/workflows/pase-merge-gate.yml",
}


def emitted(name, suite, conclusion="success", *, app="github-actions", run_id=None, **kw):
    row = check(name, conclusion, run_id=run_id, **kw)
    row["app"] = {"slug": app}
    row["check_suite"] = {"id": suite}
    return row


def emitted_set():
    """Real-shaped exact-head set: each check from its own workflow suite."""
    rows = [emitted(name, 100 + i) for i, name in enumerate(EXPECTED_WORKFLOWS)]
    runs = {"workflow_runs": [
        {"id": 900 + i, "check_suite_id": 100 + i, "path": path, "head_sha": HEAD}
        for i, path in enumerate(EXPECTED_WORKFLOWS.values())
    ]}
    return {"check_runs": rows}, runs


class RequiredCheckEmitterTests(unittest.TestCase):
    def setUp(self):
        self.required = guard.load_required_checks()
        self.emitters = guard.load_required_check_emitters()

    def run_guard(self, payload, runs, final=True):
        return guard.evaluate(payload, HEAD, self.required, final=final,
                              emitters=self.emitters, workflow_runs=runs)

    def test_emitters_are_versioned_per_required_check(self):
        self.assertEqual({k: v["workflow_path"] for k, v in self.emitters.items()}, EXPECTED_WORKFLOWS)
        self.assertEqual({v["app_slug"] for v in self.emitters.values()}, {"github-actions"})

    def test_expected_emitters_pass(self):
        payload, runs = emitted_set()
        self.assertEqual(self.run_guard(payload, runs), (0, "PASS_TRAIN_REQUIRED_PASE_CHECKS"))
        # Paginated workflow runs (gh --paginate --slurp) are combined too.
        pages = [{"workflow_runs": runs["workflow_runs"][:2]}, {"workflow_runs": runs["workflow_runs"][2:]}]
        self.assertEqual(self.run_guard(payload, pages), (0, "PASS_TRAIN_REQUIRED_PASE_CHECKS"))

    def test_same_name_from_another_workflow_fails(self):
        payload, runs = emitted_set()
        payload["check_runs"].append(emitted("migration-source-parity", 555, run_id=99999))
        runs["workflow_runs"].append({"id": 901, "check_suite_id": 555, "head_sha": HEAD,
                                      "path": ".github/workflows/impostor.yml"})
        code, message = self.run_guard(payload, runs)
        self.assertEqual(code, guard.BLOCK)
        self.assertIn("FAIL_TRAIN_REQUIRED_CHECK_UNEXPECTED_EMITTER check=migration-source-parity", message)
        self.assertIn("workflow=.github/workflows/impostor.yml", message)

    def test_only_foreign_workflow_fails_even_if_successful(self):
        payload, runs = emitted_set()
        runs["workflow_runs"][2]["path"] = ".github/workflows/other.yml"  # PASE suite
        code, message = self.run_guard(payload, runs, final=False)
        self.assertEqual(code, guard.BLOCK)
        self.assertIn("FAIL_TRAIN_REQUIRED_CHECK_UNEXPECTED_EMITTER check=PASE", message)

    def test_same_name_from_another_app_fails(self):
        payload, runs = emitted_set()
        payload["check_runs"].append(emitted("PASE", 777, app="some-other-app", run_id=99999))
        code, message = self.run_guard(payload, runs)
        self.assertEqual(code, guard.BLOCK)
        self.assertIn("FAIL_TRAIN_REQUIRED_CHECK_UNEXPECTED_EMITTER check=PASE app=some-other-app", message)
        self.assertIn(" fix=", message)

    def test_unresolved_emitter_waits_then_blocks(self):
        payload, runs = emitted_set()
        runs["workflow_runs"] = [r for r in runs["workflow_runs"] if r["check_suite_id"] != 103]
        code, message = self.run_guard(payload, runs, final=False)
        self.assertEqual(code, guard.WAIT)
        self.assertIn("WAIT_TRAIN_REQUIRED_CHECK_EMITTER_UNRESOLVED check=migration-source-parity", message)
        code, message = self.run_guard(payload, runs, final=True)
        self.assertEqual(code, guard.BLOCK)
        self.assertIn("FAIL_TRAIN_REQUIRED_CHECK_EMITTER_UNRESOLVED", message)

    def test_workflow_run_of_another_head_does_not_resolve(self):
        payload, runs = emitted_set()
        runs["workflow_runs"][0]["head_sha"] = "b" * 40
        code, message = self.run_guard(payload, runs, final=True)
        self.assertEqual(code, guard.BLOCK)
        self.assertIn("EMITTER_UNRESOLVED check=lf-independent-change-admission", message)

    def test_invalid_workflow_runs_block(self):
        payload, _runs = emitted_set()
        for bad in (None, {}, {"workflow_runs": "x"}, []):
            self.assertEqual(self.run_guard(payload, bad),
                             (guard.BLOCK, "FAIL_TRAIN_WORKFLOW_RUNS_INVALID" + guard.FIX_RUNS))

    def test_existing_behaviour_unchanged_with_emitters(self):
        payload, runs = emitted_set()
        payload["check_runs"][3]["conclusion"] = "skipped"
        code, message = self.run_guard(payload, runs)
        self.assertEqual(code, guard.BLOCK)
        self.assertIn("FAIL_TRAIN_REQUIRED_CHECK_NOT_SUCCESS check=migration-source-parity", message)
        self.assertIn("conclusion=skipped", message)
        payload, runs = emitted_set()
        payload["check_runs"] = payload["check_runs"][:3]
        self.assertEqual(self.run_guard(payload, runs, final=False)[0], guard.WAIT)
        self.assertIn("FAIL_TRAIN_REQUIRED_CHECK_MISSING check=migration-source-parity",
                      self.run_guard(payload, runs)[1])
        payload, runs = emitted_set()
        payload["check_runs"].append(emitted("PASE", 102, "failure", run_id=5))
        payload["check_runs"][2]["id"] = 4  # older success, newer failure, same expected emitter
        self.assertIn("FAIL_TRAIN_REQUIRED_CHECK_NOT_SUCCESS check=PASE", self.run_guard(payload, runs)[1])

    def test_config_without_complete_emitters_fails_closed(self):
        with tempfile.TemporaryDirectory() as temp:
            config = Path(temp) / "required.json"
            for emitters in (None, {}, {**{k: {"app_slug": "github-actions", "workflow_path": v}
                                           for k, v in EXPECTED_WORKFLOWS.items()},
                                        "extra": {"app_slug": "github-actions", "workflow_path": ".github/workflows/x.yml"}},
                             {k: {"app_slug": "github-actions", "workflow_path": "x.yml"} for k in EXPECTED_WORKFLOWS}):
                doc = {"schema_version": "lf-train-required-pre-apply-checks/v1",
                       "required_checks": list(self.required)}
                if emitters is not None:
                    doc["required_check_emitters"] = emitters
                config.write_text(json.dumps(doc), encoding="utf-8")
                with self.assertRaisesRegex(ValueError, "FAIL_TRAIN_REQUIRED_CHECK_EMITTERS_CONFIG_INVALID"):
                    guard.load_required_check_emitters(config)

    def test_cli_requires_and_uses_workflow_runs(self):
        import subprocess, sys
        payload, runs = emitted_set()
        with tempfile.TemporaryDirectory() as temp:
            runs_file = Path(temp) / "runs.json"
            runs_file.write_text(json.dumps([runs]), encoding="utf-8")
            def cli(*extra, stdin=payload):
                return subprocess.run([sys.executable, "-I", str(SOURCE), "--head-sha", HEAD, *extra],
                                      input=json.dumps([stdin]), capture_output=True, text=True)
            ok = cli("--workflow-runs-file", str(runs_file))
            self.assertEqual((ok.returncode, ok.stdout.strip()), (0, "PASS_TRAIN_REQUIRED_PASE_CHECKS"))
            self.assertNotEqual(cli().returncode, 0)  # flag is mandatory
            runs["workflow_runs"][3]["path"] = ".github/workflows/impostor.yml"
            runs_file.write_text(json.dumps([runs]), encoding="utf-8")
            bad = cli("--workflow-runs-file", str(runs_file), "--final")
            self.assertEqual(bad.returncode, guard.BLOCK)
            self.assertIn("FAIL_TRAIN_REQUIRED_CHECK_UNEXPECTED_EMITTER check=migration-source-parity", bad.stdout)
            missing = cli("--workflow-runs-file", str(Path(temp) / "nope.json"))
            self.assertEqual((missing.returncode, missing.stdout.strip()), (guard.BLOCK, "FAIL_TRAIN_WORKFLOW_RUNS_INVALID" + guard.FIX_RUNS))


if __name__ == "__main__":
    unittest.main()

