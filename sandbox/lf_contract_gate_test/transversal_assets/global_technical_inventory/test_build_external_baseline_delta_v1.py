#!/usr/bin/env python3
from __future__ import annotations

import copy
import hashlib
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from build_external_baseline_delta_v1 import (
    DeltaBuildError,
    _history_pass,
    _last_commits_one_pass,
    build_delta,
)

HERE = Path(__file__).resolve().parent
FIXTURE = HERE / "fixtures" / "external_baseline_delta_v1" / "report.template.json"


def run(repo: Path, *args: str) -> str:
    proc = subprocess.run(
        ["git", "-C", str(repo), *args],
        check=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
    )
    return proc.stdout.strip()


def run_unchecked(repo: Path, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["git", "-C", str(repo), *args],
        check=False,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
    )


def blob(repo: Path, rev_path: str) -> str:
    return run(repo, "rev-parse", rev_path)


class ExternalBaselineDeltaBuilderTest(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.repo = Path(self.temp.name) / "repo"
        self.repo.mkdir()
        run(self.repo, "init", "-q")
        run(self.repo, "config", "user.email", "fixture@example.invalid")
        run(self.repo, "config", "user.name", "Fixture")
        # Keep fixture blob bytes identical to checkout bytes on Windows.
        run(self.repo, "config", "core.autocrlf", "false")

        (self.repo / "repo").mkdir()
        (self.repo / "repo" / "stale.py").write_text("old\n", encoding="utf-8")
        (self.repo / "repo" / "missing.sql").write_text("select 1;\n", encoding="utf-8")
        run(self.repo, "add", ".")
        run(self.repo, "commit", "-q", "-m", "fixture initial")
        self.stale_old_blob = blob(self.repo, "HEAD:repo/stale.py")
        self.missing_old_blob = blob(self.repo, "HEAD:repo/missing.sql")

        (self.repo / "repo" / "stale.py").write_text("new bytes\n", encoding="utf-8")
        (self.repo / "repo" / "new.txt").write_bytes(b"new\x00bytes\n")
        run(self.repo, "add", ".")
        run(self.repo, "commit", "-q", "-m", "fixture change")
        self.change_commit = run(self.repo, "rev-parse", "HEAD")
        self.stale_new_blob = blob(self.repo, "HEAD:repo/stale.py")
        self.new_blob = blob(self.repo, "HEAD:repo/new.txt")

        (self.repo / "repo" / "missing.sql").unlink()
        run(self.repo, "add", "-A")
        run(self.repo, "commit", "-q", "-m", "fixture remove")
        self.head = run(self.repo, "rev-parse", "HEAD")

        template = FIXTURE.read_text(encoding="utf-8")
        replacements = {
            "$HEAD": self.head,
            "$NEW_BLOB": self.new_blob,
            "$STALE_OLD_BLOB": self.stale_old_blob,
            "$STALE_NEW_BLOB": self.stale_new_blob,
            "$MISSING_OLD_BLOB": self.missing_old_blob,
        }
        for old, new in replacements.items():
            template = template.replace(old, new)
        self.report = json.loads(template)
        self.report_path = Path(self.temp.name) / "report.json"
        self.write_report(self.report)

    def tearDown(self) -> None:
        self.temp.cleanup()

    def write_report(self, report: dict) -> None:
        self.report_path.write_text(
            json.dumps(report, sort_keys=True, separators=(",", ":")) + "\n",
            encoding="utf-8",
        )

    def test_builds_minimal_repo_and_edge_delta(self) -> None:
        delta = build_delta(self.report_path, self.repo, self.head)
        self.assertEqual(delta["counts"]["repository"], {"NEW": 1, "STALE": 1, "MISSING": 1})
        self.assertEqual(delta["counts"]["edge"], {"NEW": 1, "STALE": 1, "MISSING": 1})
        self.assertEqual(delta["counts"]["runtime_without_source"], 1)
        self.assertEqual(delta["counts"]["total"], 6)
        self.assertRegex(delta["sync_key"], r"^[0-9a-f]{64}$")

        items = {(i["kind"], i.get("path") or i.get("slug")): i for i in delta["items"]}
        new_item = items[("REPO", "repo/new.txt")]
        self.assertEqual(new_item["git_blob"], self.new_blob)
        self.assertEqual(new_item["file_last_commit"], self.change_commit)
        self.assertEqual(new_item["bytes"], len(b"new\x00bytes\n"))
        self.assertEqual(new_item["extension"], "txt")
        self.assertEqual(new_item["sha256"], hashlib.sha256(b"new\x00bytes\n").hexdigest())

        stale_item = items[("REPO", "repo/stale.py")]
        self.assertEqual(stale_item["file_last_commit"], self.change_commit)
        self.assertEqual(stale_item["extension"], "py")
        self.assertRegex(stale_item["sha256"], r"^[0-9a-f]{64}$")

        missing_item = items[("REPO", "repo/missing.sql")]
        self.assertIsNone(missing_item["git_blob"])
        self.assertIsNone(missing_item["sha256"])
        self.assertIsNone(missing_item["file_last_commit"])
        self.assertIsNone(missing_item["bytes"])
        self.assertEqual(missing_item["extension"], "sql")

        edge_new = items[("EDGE", "edge-new")]
        self.assertEqual(edge_new["ezbr_sha256"], "a" * 64)
        self.assertEqual(edge_new["runtime_version"], 7)
        self.assertFalse(edge_new["verify_jwt"])
        self.assertEqual(edge_new["source_state"], "RUNTIME_WITHOUT_SOURCE")

    def test_last_commit_history_is_one_git_log_pass(self) -> None:
        calls = []
        real_run = subprocess.Popen

        def counted(*args, **kwargs):
            command = args[0]
            if isinstance(command, list) and "log" in command:
                calls.append(command)
            return real_run(*args, **kwargs)

        with patch("build_external_baseline_delta_v1.subprocess.Popen", side_effect=counted):
            result = _last_commits_one_pass(self.repo, ["repo/new.txt", "repo/stale.py"])
        self.assertEqual(len(calls), 1)
        self.assertNotIn("rev-list", " ".join(calls[0]))
        self.assertEqual(result["repo/new.txt"], self.change_commit)
        self.assertEqual(result["repo/stale.py"], self.change_commit)

    def test_file_added_in_merge_resolution_uses_first_parent_pass(self) -> None:
        repo = Path(self.temp.name) / "merge-repo"
        repo.mkdir()
        run(repo, "init", "-q")
        run(repo, "config", "user.email", "fixture@example.invalid")
        run(repo, "config", "user.name", "Fixture")
        (repo / "conflict.txt").write_text("base\n", encoding="utf-8")
        run(repo, "add", ".")
        run(repo, "commit", "-q", "-m", "fixture base")
        base_branch = run(repo, "branch", "--show-current")

        run(repo, "checkout", "-q", "-b", "feature")
        (repo / "conflict.txt").write_text("feature side\n", encoding="utf-8")
        run(repo, "commit", "-qam", "fixture feature change")
        run(repo, "checkout", "-q", base_branch)
        (repo / "conflict.txt").write_text("main side\n", encoding="utf-8")
        run(repo, "commit", "-qam", "fixture main change")

        merge = run_unchecked(repo, "merge", "--no-ff", "--no-commit", "feature")
        self.assertNotEqual(merge.returncode, 0, "fixture must create a merge conflict")
        (repo / "conflict.txt").write_text("merge resolution\n", encoding="utf-8")
        (repo / "merge-only.txt").write_text("added by merge resolution\n", encoding="utf-8")
        run(repo, "add", ".")
        run(repo, "commit", "-q", "-m", "fixture merge resolution")
        merge_commit = run(repo, "rev-parse", "HEAD")

        calls = []
        real_run = subprocess.Popen

        def counted(*args, **kwargs):
            command = args[0]
            if isinstance(command, list) and "log" in command:
                calls.append(command)
            return real_run(*args, **kwargs)

        with patch("build_external_baseline_delta_v1.subprocess.Popen", side_effect=counted):
            result = _last_commits_one_pass(repo, ["merge-only.txt"])

        self.assertEqual(result["merge-only.txt"], merge_commit)
        self.assertEqual(len(calls), 2)
        self.assertNotIn("--diff-merges=first-parent", calls[0])
        self.assertIn("--diff-merges=first-parent", calls[1])
        self.assertEqual(calls[1][calls[1].index("--") + 1 :], ["merge-only.txt"])

    def test_merged_branches_preserve_path_group_and_ambiguous_order(self) -> None:
        repo = self.repo
        main = run(repo, "branch", "--show-current")
        run(repo, "checkout", "-qb", "feature")
        (repo / "repo/new.txt").write_text("feature\n", encoding="utf-8")
        run(repo, "commit", "-qam", "feature")
        feature = run(repo, "rev-parse", "HEAD")
        run(repo, "checkout", "-q", main)
        (repo / "repo/stale.py").write_text("main\n", encoding="utf-8")
        run(repo, "commit", "-qam", "main")
        main_commit = run(repo, "rev-parse", "HEAD")
        run(repo, "merge", "--no-ff", "-qm", "merge", "feature")
        wanted = ["repo/new.txt", "repo/stale.py"]
        self.assertEqual(_last_commits_one_pass(repo, wanted),
                         {"repo/new.txt": feature, "repo/stale.py": main_commit})
        self.assertEqual(_last_commits_one_pass(repo, wanted[:1]), {"repo/new.txt": feature})

        # Both branches touch the same path. The path set also contains a file
        # that forces Git to keep both parents. Native order decides the winner.
        run(repo, "checkout", "-qb", "feature2")
        (repo / "repo/new.txt").write_text("other\n", encoding="utf-8")
        run(repo, "commit", "-qam", "other")
        run(repo, "checkout", "-q", main)
        (repo / "repo/new.txt").write_text("main2\n", encoding="utf-8")
        run(repo, "commit", "-qam", "main2")
        run_unchecked(repo, "merge", "--no-ff", "--no-commit", "feature2")
        (repo / "repo/new.txt").write_text("resolved\n", encoding="utf-8")
        run(repo, "add", "repo/new.txt")
        run(repo, "commit", "-qm", "resolved")
        expected = _history_pass(repo, wanted)
        with patch("build_external_baseline_delta_v1._history_pass", wraps=_history_pass) as native:
            self.assertEqual(_last_commits_one_pass(repo, wanted), expected)
            self.assertEqual(native.call_count, 1)
            self.assertEqual(native.call_args.args[1], wanted)

        # A single-parent change outside the merge decisions need not be
        # included in the path-limited tie breaker.
        (repo / "extra.txt").write_text("extra\n", encoding="utf-8")
        run(repo, "add", "extra.txt")
        run(repo, "commit", "-qm", "after merge")
        wanted.append("extra.txt")
        expected = _history_pass(repo, wanted)
        with patch("build_external_baseline_delta_v1._history_pass", wraps=_history_pass) as native:
            self.assertEqual(_last_commits_one_pass(repo, wanted), expected)
            self.assertEqual(native.call_args.args[1], wanted[:2])

    def test_stops_after_complete_prefix_and_preserves_first_hit(self) -> None:
        # An old revision of the same path cannot overwrite the first touched SHA.
        (self.repo / "repo" / "stale.py").write_text("latest\n", encoding="utf-8")
        run(self.repo, "commit", "-qam", "latest")
        latest = run(self.repo, "rev-parse", "HEAD")
        result = _last_commits_one_pass(self.repo, ["repo/stale.py", "repo/new.txt", "repo/stale.py"])
        self.assertEqual(result, {"repo/stale.py": latest, "repo/new.txt": self.change_commit})

    def test_changed_checkout_bytes_still_fail_closed(self) -> None:
        (self.repo / "repo" / "stale.py").write_text("dirty\n", encoding="utf-8")
        with self.assertRaisesRegex(DeltaBuildError, "DELTA_REPO_BLOB_MISMATCH:repo/stale.py"):
            build_delta(self.report_path, self.repo, self.head)

    def test_git_failure_before_all_paths_is_not_a_partial_result(self) -> None:
        with self.assertRaisesRegex(DeltaBuildError, "DELTA_GIT_COMMAND_FAILED:log"):
            _last_commits_one_pass(Path(self.temp.name), ["repo/stale.py"])

    def test_fails_closed_when_path_is_absent_from_history(self) -> None:
        with self.assertRaisesRegex(
            DeltaBuildError,
            "DELTA_FILE_LAST_COMMIT_MISSING:repo/never-created.txt",
        ):
            _last_commits_one_pass(self.repo, ["repo/never-created.txt"])

    def test_fails_closed_on_checkout_sha_mismatch(self) -> None:
        report = copy.deepcopy(self.report)
        report["observed_main_sha"] = "f" * 40
        report["repository"]["observed_main_sha"] = "f" * 40
        self.write_report(report)
        with self.assertRaisesRegex(DeltaBuildError, "DELTA_CHECKOUT_SHA_MISMATCH"):
            build_delta(self.report_path, self.repo, "f" * 40)

    def test_fails_closed_on_tree_truncated(self) -> None:
        report = copy.deepcopy(self.report)
        report["repository"]["tree_truncated"] = True
        self.write_report(report)
        with self.assertRaisesRegex(DeltaBuildError, "DELTA_TREE_TRUNCATED"):
            build_delta(self.report_path, self.repo, self.head)

    def test_fails_closed_on_duplicate_path(self) -> None:
        report = copy.deepcopy(self.report)
        report["repository"]["records"].append(copy.deepcopy(report["repository"]["records"][0]))
        report["repository"]["counts"]["NEW"] = 2
        self.write_report(report)
        with self.assertRaisesRegex(DeltaBuildError, "DELTA_REPO_DUPLICATE_PATH"):
            build_delta(self.report_path, self.repo, self.head)

    def test_fails_closed_on_null_blob_for_present_repo_item(self) -> None:
        report = copy.deepcopy(self.report)
        report["repository"]["records"][0]["observed_git_blob"] = None
        self.write_report(report)
        with self.assertRaisesRegex(DeltaBuildError, "DELTA_REPO_BLOB_INVALID"):
            build_delta(self.report_path, self.repo, self.head)

    def test_fails_closed_on_null_edge_hash(self) -> None:
        report = copy.deepcopy(self.report)
        report["edge"]["records"][0]["runtime_sha256"] = None
        self.write_report(report)
        with self.assertRaisesRegex(DeltaBuildError, "DELTA_EDGE_HASH_INVALID"):
            build_delta(self.report_path, self.repo, self.head)


if __name__ == "__main__":
    unittest.main()
