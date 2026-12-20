import unittest
from unittest.mock import MagicMock
from sandbox.lf_contract_gate_test.transversal_assets.validation_report.validation_report import ValidationFailed
from .continuity import plan, reconcile


class Continuity(unittest.TestCase):
    def setUp(self):
        self.before = {"SKILL.md": "a"*40, "manifest.json": "b"*40, "notes": "c"*40, "validator": "d"*40}
        self.new = {**self.before, "notes": "e"*40}
        self.rules = {"notes": dict(impact="document", checks=[]),
                      "validator": dict(impact="functional", checks=["regression"])}
        self.a = MagicMock()
        self.a.read_verified.return_value = dict(previous=self.before, published=self.new,
                                                 head=self.new, policy=self.rules)
        self.a.terminal_verified.side_effect = [False, True]
        self.tx = self.a.transaction.return_value.__enter__.return_value
        self.tx.verify.return_value = True
        self.a.verify_qualification.return_value = self.tx.compare_and_lock.return_value = True

    def check_plan(self):
        return plan("example", self.before, self.new, self.new, self.rules)

    def test_document(self):
        self.assertEqual(self.check_plan()["mode"], "reuse")

    def test_functional(self):
        self.new["validator"] = "f"*40
        self.assertEqual(self.check_plan()["mode"], "differential")
        self.assertEqual(self.check_plan()["checks"], ["regression"])

    def test_unknown_and_deletion(self):
        self.new["contract"] = "1"*40
        self.assertEqual(self.check_plan()["mode"], "full")
        self.before.update(contract=self.new.pop("contract"))
        self.assertEqual(self.check_plan()["mode"], "full")

    def test_all_failures(self):
        with self.assertRaises(ValidationFailed) as ctx:
            plan("", {}, {}, {"../foo": "malformed"}, {})
        self.assertGreaterEqual(len(ctx.exception.failures), 7)

    def test_exact_replay(self):
        self.a.terminal_verified.side_effect = [True]
        self.assertEqual(reconcile(self.a, "e", "profile"), "ALREADY_RECONCILED")
        self.a.transaction.assert_not_called()

    def test_precommit(self):
        self.assertEqual(reconcile(self.a, "e", "profile"), "RETURN_TO_SAME_EXECUTION")
        self.tx.commit.assert_called_once()
        self.assertEqual(self.tx.verify.call_count, 5)

    def test_rollback(self):
        self.tx.verify.return_value = False
        with self.assertRaises(ValidationFailed) as err:
            reconcile(self.a, "e", "profile")
        self.assertEqual(len(err.exception.failures), 5)
        self.tx.commit.assert_not_called()
        self.assertEqual(self.a.transaction.return_value.__exit__.call_args.args[0], ValidationFailed)

    def test_missing_proof(self):
        self.a.verify_qualification.return_value = False
        self.assertEqual(reconcile(self.a, "e", "profile"), "REQUALIFY_REUSE")
        self.a.transaction.assert_not_called()

    def test_concurrent(self):
        self.tx.compare_and_lock.return_value = False
        self.assertEqual(reconcile(self.a, "e", "profile"), "REFETCH_AFTER_CONCURRENT_UPDATE")
        self.tx.bind_formalization.assert_not_called()

    def test_readback(self):
        self.a.terminal_verified.side_effect = [False, False]
        self.assertEqual(reconcile(self.a, "e", "profile"), "RECONCILE_COMMIT_RECEIPT")


class GitReadback(unittest.TestCase):
    def test_actual_updates(self):
        import subprocess
        import tempfile
        from pathlib import Path
        from unittest.mock import patch
        from scripts import lf_profile_update_run as updater
        with tempfile.TemporaryDirectory() as tmp, patch.object(updater, "ROOT", Path(tmp)):
            def git(*args):
                return subprocess.check_output(["git", *args], cwd=tmp, text=True).strip()
            git("init", "-q")
            directory = Path(tmp, "profiles", "demo")
            directory.mkdir(parents=True)
            def commit():
                git("add", ".")
                git("-c", "user.name=Test", "-c", "user.email=test@example.invalid", "commit", "-qm", "fixture")
                git("update-ref", "refs/remotes/origin/main", "HEAD")
                return git("rev-parse", "HEAD")
            (directory / "SKILL.md").write_text("constant")
            (directory / "old").write_text("obsolete")
            baseline = commit()
            (directory / "old").unlink()
            (directory / "validator").write_text("new")
            update = commit()
            Path(tmp, "unrelated").write_text("another profile")
            commit()
            result = updater.continuity_readback("demo", baseline, update, update)
            self.assertEqual(result["failures"], [])
            self.assertEqual(result["changed_paths"], ["profiles/demo/old", "profiles/demo/validator"])
            (directory / "validator").write_text("concurrent change")
            commit()
            self.assertEqual(len(updater.continuity_readback("demo", baseline, baseline, update)["failures"]), 2)
