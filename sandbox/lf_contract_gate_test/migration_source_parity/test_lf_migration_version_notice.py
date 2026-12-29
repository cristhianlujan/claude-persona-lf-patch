from __future__ import annotations

import pathlib
import subprocess
import sys
import tempfile
import unittest

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import lf_migration_version_notice as notice  # noqa: E402

MIG = "supabase/migrations/"
MAIN = "20261229120000"
NOW = "20261229130000"


class SuggestTest(unittest.TestCase):
    def suggest(self, version: str) -> str | None:
        return notice.suggest(f"{MIG}{version}_lf_demo_v1.sql", main_max=MAIN, now=NOW)

    def test_kept_versions_are_silent(self) -> None:
        for version in ("20261229120001", NOW, "20261229131500"):
            self.assertIsNone(self.suggest(version), version)

    def test_not_newer_than_main_or_over_15_minutes_ahead(self) -> None:
        for version in ("20261229115959", MAIN, "20261229131501", "20261230000000"):
            self.assertEqual(self.suggest(version), f"{MIG}{NOW}_lf_demo_v1.sql", version)


class CommandTest(unittest.TestCase):
    def setUp(self) -> None:
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = pathlib.Path(temp.name)
        self.git("init", "-q", "-b", "main")
        self.commit(f"{MIG}{MAIN}_lf_base_v1.sql", "select 1;\n")
        self.git("checkout", "-q", "-b", "work")

    def git(self, *args: str) -> None:
        subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.invalid", *args],
                       cwd=self.root, check=True, capture_output=True)

    def commit(self, path: str, text: str) -> None:
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding="utf-8")
        self.git("add", "-A")
        self.git("commit", "-q", "-m", "x")

    def run_notice(self, base: str = "main") -> str:
        result = subprocess.run(
            [sys.executable, str(HERE / "lf_migration_version_notice.py"),
             "--repo-root", str(self.root), "--base", base, "--utc-now", NOW],
            text=True, capture_output=True, check=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout

    def test_stale_version_warns_and_does_not_fail(self) -> None:
        self.commit(f"{MIG}20261229110000_lf_demo_v1.sql", "select 2;\n")
        output = self.run_notice()
        self.assertIn(f"::warning file={MIG}20261229110000_lf_demo_v1.sql", output)
        self.assertIn(f"{MIG}{NOW}_lf_demo_v1.sql", output)

    def test_current_version_and_no_migration_are_silent(self) -> None:
        self.assertIn("NOTICE_MIGRATION_VERSION_NONE", self.run_notice())
        self.commit(f"{MIG}20261229125900_lf_demo_v1.sql", "select 2;\n")
        self.assertIn("NOTICE_MIGRATION_VERSION_NONE", self.run_notice())

    def test_edited_existing_migration_is_silent(self) -> None:
        self.commit(f"{MIG}{MAIN}_lf_base_v1.sql", "select 3;\n")
        self.assertIn("NOTICE_MIGRATION_VERSION_NONE", self.run_notice())

    def test_reconciliation_source_keeps_its_version(self) -> None:
        self.commit(f"{MIG}20261229110000_lf_demo_v1.sql", "select 2;\n")
        original = notice.reconciliation_source_metadata
        self.addCleanup(setattr, notice, "reconciliation_source_metadata", original)
        notice.reconciliation_source_metadata = lambda sql, *, version, name: True
        self.assertEqual(notice.notices(self.root, "main", NOW), [])

    def test_internal_error_never_fails_the_pr(self) -> None:
        self.assertIn("NOTICE_MIGRATION_VERSION_UNAVAILABLE", self.run_notice("missing-ref"))


if __name__ == "__main__":
    unittest.main()
