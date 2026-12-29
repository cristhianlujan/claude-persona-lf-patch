#!/usr/bin/env python3
"""Offline tests for the workflow notice in the read-only Train queue preflight."""
import base64
import hashlib
import subprocess
import unittest

import queue_preflight as qp

REPO, HEAD, MAIN, BASE = "fixture/repo", "a" * 40, "b" * 40, "c" * 40
WF = ".github/workflows/tests.yml"
OTHER = ".github/workflows/other.yml"
LINES = [f"line{n}\n" for n in range(12)]


def text(**changes):
    return "".join(changes.get(f"l{n}", line) for n, line in enumerate(LINES)).encode()


class FakeGitHub:
    def __init__(self, base, head, main, behind=1, runs=(), fail=None):
        self.trees = {BASE: base, HEAD: head, MAIN: main}
        self.behind, self.runs, self.fail = behind, list(runs), fail
        self.blobs = {self.sha(c): c for tree in self.trees.values() for c in tree.values()}

    @staticmethod
    def sha(content):
        return hashlib.sha1(content).hexdigest()

    def __call__(self, path, paginate=False):
        path = path.removeprefix(f"repos/{REPO}/")
        if self.fail and path.startswith(self.fail):
            raise subprocess.CalledProcessError(1, "gh")
        if path == "pulls/2":
            repo = {"full_name": REPO}
            return {"number": 2, "state": "open", "draft": False, "merged": False,
                    "head": {"sha": HEAD, "ref": "fixture", "repo": repo}, "base": {"ref": "main", "repo": repo}}
        if path == "git/ref/heads/main":
            return {"object": {"sha": MAIN}}
        if path == f"compare/{MAIN}...{HEAD}":
            return {"behind_by": self.behind, "merge_base_commit": {"sha": BASE}}
        if path.startswith("contents/"):
            return [{"path": p, "sha": self.sha(c), "type": "file"} for p, c in self.trees[path.split("ref=")[1]].items()]
        if path.startswith("git/blobs/"):
            return {"content": base64.encodebytes(self.blobs[path.rsplit("/", 1)[1]]).decode()}
        if path.startswith("actions/workflows/"):
            rows = self.runs if "status=queued" in path else []
            return [{"total_count": len(rows), "workflow_runs": rows}]
        raise AssertionError("unexpected read: " + path)


class WorkflowNoticeTest(unittest.TestCase):
    def report(self, *args, **kwargs):
        return qp.preflight(REPO, 2, HEAD, get=FakeGitHub(*args, **kwargs))

    def assert_enters(self, report):
        self.assertEqual("PROCEED_TO_OTHER_REQUIRED_GATES", report["decision"])
        self.assertEqual("OK", report["workflow_sync"]["status"])

    def test_same_workflow_changed_in_pr_and_main_is_warned(self):
        report = self.report({WF: text()}, {WF: text(l1="pr\n")}, {WF: text(l10="main\n")})
        self.assertEqual("BLOCK_WORKFLOW_AUTHOR_SYNC_REQUIRED", report["decision"])
        self.assertEqual([WF], report["workflow_sync"]["files"])
        self.assertIn(WF, report["workflow_sync"]["notice"])
        self.assertIn("git merge origin/main", report["workflow_sync"]["notice"])

    def test_conflicting_workflow_is_warned(self):
        report = self.report({WF: text()}, {WF: text(l1="pr\n")}, {WF: text(l1="main\n")})
        self.assertEqual("BLOCK_WORKFLOW_AUTHOR_SYNC_REQUIRED", report["decision"])

    def test_workflow_changed_only_in_pr_enters(self):
        self.assert_enters(self.report({WF: text()}, {WF: text(l1="pr\n")}, {WF: text()}))

    def test_different_workflows_changed_enter(self):
        self.assert_enters(self.report({WF: text(), OTHER: text()}, {WF: text(l1="pr\n"), OTHER: text()},
                                       {WF: text(), OTHER: text(l1="main\n")}))

    def test_new_workflow_in_pr_enters(self):
        self.assert_enters(self.report({WF: text()}, {WF: text(), OTHER: text(l1="new\n")}, {WF: text(l1="main\n")}))

    def test_pr_without_workflow_changes_enters(self):
        self.assert_enters(self.report({WF: text()}, {WF: text()}, {WF: text(l1="main\n")}))

    def test_main_already_contains_pr_change_enters(self):
        self.assert_enters(self.report({WF: text()}, {WF: text(l1="x\n")}, {WF: text(l1="x\n", l10="main\n")}))

    def test_branch_up_to_date_enters_without_reading_workflows(self):
        self.assert_enters(self.report({WF: text()}, {WF: text(l1="pr\n")}, {WF: text(l10="main\n")},
                                       behind=0, fail="contents/"))

    def test_failed_lookup_does_not_stop_the_pr(self):
        report = self.report({WF: text()}, {WF: text(l1="pr\n")}, {WF: text(l10="main\n")}, fail="contents/")
        self.assertEqual("PROCEED_TO_OTHER_REQUIRED_GATES", report["decision"])
        self.assertEqual("UNAVAILABLE", report["workflow_sync"]["status"])

    def test_live_queue_still_waits_and_keeps_the_notice(self):
        report = self.report({WF: text()}, {WF: text(l1="pr\n")}, {WF: text(l10="main\n")},
                             runs=[{"id": 9, "status": "queued"}])
        self.assertEqual("WAIT_TRAIN", report["decision"])
        self.assertEqual("AUTHOR_SYNC_REQUIRED", report["workflow_sync"]["status"])

    def test_existing_queue_self_test(self):
        qp.self_test()


if __name__ == "__main__":
    unittest.main()
