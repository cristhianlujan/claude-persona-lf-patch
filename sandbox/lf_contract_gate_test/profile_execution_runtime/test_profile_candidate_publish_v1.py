#!/usr/bin/env python3
"""Candidates are published as real Git files and repaired from that branch."""
import io
import json
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "scripts"))
import lf_profile_candidate_publish as pub  # noqa: E402


def sh(cwd, *args):
    return subprocess.run(["git", "-C", str(cwd), *args], check=True, capture_output=True, text=True).stdout.strip()


class CandidatePublish(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        base = Path(self.tmp.name)
        self.remote = base / "remote.git"
        sh(base, "init", "-q", "--bare", "-b", "main", str(self.remote))
        self.repo = base / "repo"
        sh(base, "clone", "-q", str(self.remote), str(self.repo))
        (self.repo / "profiles/demo").mkdir(parents=True)
        (self.repo / "profiles/demo/SKILL.md").write_text("baseline\n")
        sh(self.repo, "add", "-A")
        sh(self.repo, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "base")
        sh(self.repo, "push", "-q", "origin", "HEAD:main")
        self.cand = base / "cand"
        self.cand.mkdir()
        (self.cand / "SKILL.md").write_text("candidate v1\n")
        (self.cand / "evals").mkdir()
        (self.cand / "evals/eval_matrix.json").write_text('{"cases": []}\n')

    def tearDown(self):
        self.tmp.cleanup()

    def run_cli(self, *argv):
        buf = io.StringIO()
        with redirect_stdout(buf):
            rc = pub.main(["--repo", str(self.repo), *argv])
        return rc, json.loads(buf.getvalue())

    def test_publish_then_repair_then_verify(self):
        rc, first = self.run_cli("publish", "--slug", "demo", "--candidate-dir", str(self.cand))
        self.assertEqual((rc, first["status"]), (0, "CANDIDATE_PUBLISHED"))
        self.assertEqual(sh(self.remote, "rev-parse", first["branch"] + ":profiles/demo"), first["candidate_tree"])
        self.assertIsNone(first["previous_candidate_tree"])
        (self.cand / "SKILL.md").write_text("candidate v2 repaired\n")
        rc, second = self.run_cli("publish", "--slug", "demo", "--candidate-dir", str(self.cand),
                                  "--from-branch", first["branch"], "--reason", "step 180 repair")
        self.assertEqual(rc, 0)
        self.assertEqual(second["previous_candidate_tree"], first["candidate_tree"])
        self.assertNotEqual(second["candidate_tree"], first["candidate_tree"])
        self.assertEqual(sh(self.remote, "rev-parse", second["branch"] + "^:profiles/demo"), first["candidate_tree"])
        rc, ok = self.run_cli("verify", "--branch", second["branch"], "--target-path", "profiles/demo",
                              "--tree", second["candidate_tree"])
        self.assertEqual((rc, ok["status"]), (0, "CANDIDATE_REF_VERIFIED"))

    def test_verify_rejects_hash_only_or_wrong_tree(self):
        _, first = self.run_cli("publish", "--slug", "demo", "--candidate-dir", str(self.cand))
        rc, bad = self.run_cli("verify", "--branch", first["branch"], "--target-path", "profiles/demo", "--tree", "f" * 40)
        self.assertEqual((rc, bad["code"]), (2, "CANDIDATE_REF_TREE_MISMATCH"))
        rc, bad = self.run_cli("verify", "--branch", first["branch"], "--target-path", "profiles/demo", "--tree", "nothex")
        self.assertEqual((rc, bad["code"]), (2, "CANDIDATE_TREE_INVALID"))

    def test_unchanged_repair_and_bad_inputs_block(self):
        _, first = self.run_cli("publish", "--slug", "demo", "--candidate-dir", str(self.cand))
        rc, same = self.run_cli("publish", "--slug", "demo", "--candidate-dir", str(self.cand), "--from-branch", first["branch"])
        self.assertEqual((rc, same["code"]), (2, "CANDIDATE_UNCHANGED"))
        rc, bad = self.run_cli("publish", "--slug", "Bad/Slug", "--candidate-dir", str(self.cand))
        self.assertEqual((rc, bad["code"]), (2, "CANDIDATE_SLUG_INVALID"))
        empty = Path(self.tmp.name) / "empty"
        empty.mkdir()
        rc, bad = self.run_cli("publish", "--slug", "demo", "--candidate-dir", str(empty))
        self.assertEqual((rc, bad["code"]), (2, "CANDIDATE_DIR_EMPTY"))
        self.assertEqual(sh(self.remote, "rev-parse", "main:profiles/demo/SKILL.md"),
                         sh(self.repo, "rev-parse", "HEAD:profiles/demo/SKILL.md"))  # main untouched


if __name__ == "__main__":
    unittest.main()
