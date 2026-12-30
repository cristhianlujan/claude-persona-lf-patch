#!/usr/bin/env python3
import unittest
import subprocess
import tempfile
from pathlib import Path
from unittest import mock

from detect_external_currentness_v1 import build_report, snapshot_checkout_tree


def policy():
    return {
        "schema_version": "LF_EXTERNAL_CURRENTNESS_SCOPE_V1",
        "repository": {
            "mode": "ALL_GIT_BLOBS",
            "include_prefixes": [],
            "exclude_prefixes": [],
        },
        "edge_runtime": {
            "source_root": "supabase/functions/",
        },
    }


class ExternalCurrentnessDetectorTest(unittest.TestCase):
    def test_all_states_and_input_hashes(self):
        git_tree = {
            "sha": "main-sha",
            "truncated": False,
            "tree": [
                {"path": "sandbox/current.py", "type": "blob", "sha": "a"},
                {"path": "supabase/migrations/stale.sql", "type": "blob", "sha": "b2"},
                {"path": ".github/workflows/new.yml", "type": "blob", "sha": "n"},
                {
                    "path": "supabase/functions/current-fn/index.ts",
                    "type": "blob",
                    "sha": "fc",
                },
                {
                    "path": "supabase/functions/stale-fn/index.ts",
                    "type": "blob",
                    "sha": "fs",
                },
                {
                    "path": "supabase/functions/new-fn/index.ts",
                    "type": "blob",
                    "sha": "fn",
                },
            ],
        }
        repo_inventory = [
            {
                "object_ref": "repo://sandbox/current.py",
                "metadata": {"git_blob": "a"},
                "active": True,
            },
            {
                "object_ref": "repo://supabase/migrations/stale.sql",
                "metadata": {"git_blob": "b1"},
                "active": True,
            },
            {
                "object_ref": "repo://supabase/functions/missing/index.ts",
                "metadata": {"git_blob": "c"},
                "active": True,
            },
        ]
        edge_runtime = {
            "functions": [
                {
                    "slug": "current-fn",
                    "version": 2,
                    "ezbr_sha256": "h2",
                    "verify_jwt": True,
                },
                {
                    "slug": "stale-fn",
                    "version": 3,
                    "ezbr_sha256": "h3",
                    "verify_jwt": True,
                },
                {
                    "slug": "new-fn",
                    "version": 1,
                    "ezbr_sha256": "hn",
                    "verify_jwt": False,
                },
            ]
        }
        edge_inventory = [
            {
                "object_ref": "edge://current-fn",
                "source_version": "2",
                "definition_sha256": "h2",
                "active": True,
            },
            {
                "object_ref": "edge://stale-fn",
                "source_version": "2",
                "definition_sha256": "old",
                "active": True,
            },
            {
                "object_ref": "edge://missing-fn",
                "source_version": "1",
                "definition_sha256": "hm",
                "active": True,
            },
        ]

        report = build_report(
            git_tree, repo_inventory, edge_runtime, edge_inventory, policy()
        )

        self.assertEqual(
            report["repository"]["counts"],
            {"CURRENT": 1, "STALE": 1, "MISSING": 1, "NEW": 4, "UNKNOWN": 0},
        )
        self.assertEqual(
            report["edge"]["counts"],
            {"CURRENT": 1, "STALE": 1, "MISSING": 1, "NEW": 1, "UNKNOWN": 0},
        )
        self.assertEqual(report["edge"]["runtime_without_source_count"], 0)
        self.assertEqual(report["input_digest_contract"], "SHA256_CANONICAL_JSON_V1")
        self.assertEqual(
            set(report["input_sha256"]),
            {
                "git_tree",
                "repo_inventory",
                "edge_runtime",
                "edge_inventory",
                "scope_policy",
            },
        )
        self.assertTrue(all(len(value) == 64 for value in report["input_sha256"].values()))
        self.assertTrue(report["pass_unknown_currentness"])

    def test_edge_hash_is_authority_and_version_drift_is_informational(self):
        git_tree = {
            "sha": "main-sha",
            "truncated": False,
            "tree": [
                {
                    "path": "supabase/functions/same-hash/index.ts",
                    "type": "blob",
                    "sha": "a",
                },
                {
                    "path": "supabase/functions/different-hash/index.ts",
                    "type": "blob",
                    "sha": "b",
                },
            ],
        }
        edge_runtime = {
            "functions": [
                {
                    "slug": "same-hash",
                    "version": 19,
                    "ezbr_sha256": "same-code-hash",
                    "verify_jwt": False,
                },
                {
                    "slug": "different-hash",
                    "version": 7,
                    "ezbr_sha256": "runtime-code-hash",
                    "verify_jwt": True,
                },
            ]
        }
        edge_inventory = [
            {
                "object_ref": "edge://same-hash",
                "source_version": "18",
                "definition_sha256": "same-code-hash",
                "active": True,
            },
            {
                "object_ref": "edge://different-hash",
                "source_version": "7",
                "definition_sha256": "inventory-code-hash",
                "active": True,
            },
        ]

        report = build_report(
            git_tree, [], edge_runtime, edge_inventory, policy()
        )
        by_slug = {
            record["slug"]: record for record in report["edge"]["records"]
        }

        self.assertEqual(by_slug["same-hash"]["state"], "CURRENT")
        self.assertEqual(by_slug["same-hash"]["inventory_version"], "18")
        self.assertEqual(by_slug["same-hash"]["runtime_version"], 19)
        self.assertTrue(by_slug["same-hash"]["version_drift"])

        self.assertEqual(by_slug["different-hash"]["state"], "STALE")
        self.assertFalse(by_slug["different-hash"]["version_drift"])
        self.assertEqual(
            report["edge"]["counts"],
            {"CURRENT": 1, "STALE": 1, "MISSING": 0, "NEW": 0, "UNKNOWN": 0},
        )
        self.assertTrue(report["pass_unknown_currentness"])

    def test_unknown_currentness_fails_closed(self):
        git_tree = {
            "sha": "main-sha",
            "truncated": False,
            "tree": [
                {"path": "repo-file.py", "type": "blob", "sha": "a"},
                {
                    "path": "supabase/functions/unknown-fn/index.ts",
                    "type": "blob",
                    "sha": "b",
                },
            ],
        }
        repo_inventory = [
            {"object_ref": "repo://repo-file.py", "metadata": {}, "active": True}
        ]
        edge_runtime = {
            "functions": [
                {
                    "slug": "unknown-fn",
                    "version": 1,
                    "ezbr_sha256": "h1",
                    "verify_jwt": True,
                }
            ]
        }
        edge_inventory = [
            {
                "object_ref": "edge://unknown-fn",
                "source_version": None,
                "definition_sha256": None,
                "active": True,
            }
        ]

        report = build_report(
            git_tree, repo_inventory, edge_runtime, edge_inventory, policy()
        )

        self.assertEqual(report["repository"]["counts"]["UNKNOWN"], 1)
        self.assertEqual(report["edge"]["counts"]["UNKNOWN"], 1)
        self.assertFalse(report["pass_unknown_currentness"])

    def test_truncated_git_tree_fails_closed(self):
        git_tree = {
            "sha": "main-sha",
            "truncated": True,
            "tree": [{"path": "a.py", "type": "blob", "sha": "a"}],
        }
        report = build_report(
            git_tree,
            [{"object_ref": "repo://a.py", "metadata": {"git_blob": "a"}}],
            {"functions": []},
            [],
            policy(),
        )

        self.assertTrue(report["repository"]["tree_truncated"])
        self.assertEqual(report["repository"]["counts"]["UNKNOWN"], 0)
        self.assertFalse(report["repository"]["pass_unknown_currentness"])
        self.assertFalse(report["pass_unknown_currentness"])

    def test_runtime_without_source_is_reported_as_debt(self):
        git_tree = {
            "sha": "main-sha",
            "truncated": False,
            "tree": [{"path": "README.md", "type": "blob", "sha": "r"}],
        }
        edge_runtime = {
            "functions": [
                {
                    "slug": "orphan-runtime",
                    "version": 7,
                    "ezbr_sha256": "runtime-hash",
                    "verify_jwt": False,
                }
            ]
        }
        edge_inventory = [
            {
                "object_ref": "edge://orphan-runtime",
                "source_version": "7",
                "definition_sha256": "runtime-hash",
                "active": True,
            }
        ]

        report = build_report(
            git_tree, [], edge_runtime, edge_inventory, policy()
        )

        self.assertEqual(report["edge"]["counts"]["CURRENT"], 1)
        self.assertEqual(report["edge"]["runtime_without_source_count"], 1)
        self.assertEqual(
            report["edge"]["runtime_without_source_verify_jwt_false_count"], 1
        )
        self.assertEqual(
            report["edge"]["runtime_without_source"], ["orphan-runtime"]
        )
        self.assertEqual(
            report["edge"]["records"][0]["source_state"],
            "RUNTIME_WITHOUT_SOURCE",
        )
        self.assertTrue(report["pass_unknown_currentness"])



class CheckoutTreeSnapshotTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.git("init", "-q")
        self.git("config", "user.name", "Synthetic Fixture")
        self.git("config", "user.email", "fixture@example.invalid")
        self.git("config", "core.autocrlf", "false")
        (self.root / "nested").mkdir()
        (self.root / "nested/niño\tline\n.txt").write_bytes(b"unicode-path\n")
        (self.root / "regular").write_bytes(b"original\n")
        (self.root / "run.sh").write_bytes(b"#!/bin/sh\n")
        (self.root / "run.sh").chmod(0o755)
        (self.root / "link").symlink_to("regular")
        self.git("add", "--all")
        self.git("commit", "-qm", "initial")
        initial = self.git("rev-parse", "HEAD").decode().strip()
        self.git("update-index", "--add", "--cacheinfo", f"160000,{initial},module")
        self.git("commit", "-qm", "gitlink")
        self.head = self.git("rev-parse", "HEAD").decode().strip()
        self.old = initial

    def git(self, *args):
        return subprocess.check_output(["git", "-C", str(self.root), *args])

    def test_exact_full_tree_and_legacy_consumer_equivalence(self):
        # Untracked and modified worktree files must never enter the snapshot.
        (self.root / "regular").write_bytes(b"working-tree edit\n")
        (self.root / "untracked").write_text("not committed")
        snapshot = snapshot_checkout_tree(self.root, self.head)
        self.assertEqual(snapshot["sha"], self.head)
        self.assertEqual(snapshot["root_tree_sha"], self.git("rev-parse", "HEAD^{tree}").decode().strip())
        self.assertNotEqual(snapshot["root_tree_sha"], self.head)
        self.assertIs(snapshot["truncated"], False)
        entries = {item["path"]: item for item in snapshot["tree"]}
        expected = {"nested": ("040000", "tree"),
                    "nested/niño\tline\n.txt": ("100644", "blob"),
                    "regular": ("100644", "blob"), "run.sh": ("100755", "blob"),
                    "link": ("120000", "blob"), "module": ("160000", "commit")}
        self.assertEqual(set(entries), set(expected))
        for name, (mode, kind) in expected.items():
            self.assertEqual((entries[name]["mode"], entries[name]["type"]), (mode, kind))
            oid = self.git("rev-parse", f"{self.head}:{name}").decode().strip()
            self.assertEqual(entries[name]["sha"], oid)
        # Legacy REST-shaped input and projected local input classify identically;
        # their full input digests differ honestly.
        legacy = {"sha": self.head, "truncated": False, "tree": [
            dict(item, url=f"https://example.invalid/{item['sha']}") for item in snapshot["tree"]]}
        inventory = [{"object_ref": "repo://regular", "metadata": {"git_blob": entries["regular"]["sha"]}},
                     {"object_ref": "repo://missing", "metadata": {"git_blob": "old"}}]
        edge = {"functions": []}
        before = build_report(legacy, inventory, edge, [], policy())
        after = build_report(snapshot, inventory, edge, [], policy())
        self.assertEqual(before["repository"], after["repository"])
        self.assertEqual(before["edge"], after["edge"])
        self.assertEqual(before["pass_unknown_currentness"], after["pass_unknown_currentness"])
        self.assertNotEqual(before["input_sha256"]["git_tree"], after["input_sha256"]["git_tree"])
        self.assertEqual(snapshot, snapshot_checkout_tree(self.root, self.head))

    def test_mismatched_and_malformed_commit_fail_closed(self):
        for bad, code in ((self.old, "GITHUB_TREE_SHA_MISMATCH"),
                          ("main", "GITHUB_TREE_COMMIT_SHA_INVALID"),
                          ("f"*40, "GITHUB_TREE_SHA_MISMATCH")):
            with self.subTest(bad=bad), self.assertRaisesRegex(ValueError, code):
                snapshot_checkout_tree(self.root, bad)

    def test_replaced_commit_cannot_change_bound_tree(self):
        expected = snapshot_checkout_tree(self.root, self.head)
        self.git("replace", self.head, self.old)
        self.assertEqual(snapshot_checkout_tree(self.root, self.head), expected)

    def test_missing_root_tree_object_fails_closed(self):
        oid = self.git("rev-parse", "HEAD^{tree}").decode().strip()
        (self.root / ".git/objects" / oid[:2] / oid[2:]).unlink()
        with self.assertRaisesRegex(ValueError, "GITHUB_TREE_CHECKOUT_READ_FAILED"):
            snapshot_checkout_tree(self.root, self.head)

    def test_missing_tree_object_fails_closed(self):
        oid = self.git("rev-parse", "HEAD:nested").decode().strip()
        (self.root / ".git/objects" / oid[:2] / oid[2:]).unlink()
        with self.assertRaisesRegex(ValueError, "GITHUB_TREE_CHECKOUT_READ_FAILED:ls-tree"):
            snapshot_checkout_tree(self.root, self.head)

    def test_incomplete_duplicate_non_utf8_records_fail_closed(self):
        original = subprocess.run
        oid = b"a" * 40
        record = b"100644 blob " + oid + b"\tfixture"
        for raw, code in ((record, "GITHUB_TREE_INCOMPLETE"),
                          (record+b"\0"+record+b"\0", "GITHUB_TREE_ENTRY_INVALID"),
                          (record+b"\xff\0", "GITHUB_TREE_ENTRY_INVALID"),
                          (b"160000 blob "+oid+b"\tfixture\0", "GITHUB_TREE_ENTRY_INVALID")):
            def fake_run(cmd, **kwargs):
                if "ls-tree" in cmd:
                    return subprocess.CompletedProcess(cmd, 0, raw, b"")
                return original(cmd, **kwargs)
            with self.subTest(raw=raw), mock.patch("detect_external_currentness_v1.subprocess.run", side_effect=fake_run):
                with self.assertRaisesRegex(ValueError, code):
                    snapshot_checkout_tree(self.root, self.head)

if __name__ == "__main__":
    unittest.main()
