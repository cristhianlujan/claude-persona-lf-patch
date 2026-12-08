"""Exact-source snapshot regression: no network, DB, or model access."""
import contextlib
import io
import json
import subprocess
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

import phase4_evidence_v1 as producer


class SnapshotSourceTest(unittest.TestCase):
    def test_single_git_inventory_then_immutable_reuse(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            repo = root / "repo"
            repo.mkdir()
            def git(*args):
                return subprocess.check_output(["git", "-C", str(repo), *args], text=True).strip()
            git("init", "-q")
            git("config", "user.email", "snapshot@example.invalid")
            git("config", "user.name", "Snapshot fixture")
            target = "profiles/example"
            directory = repo / target
            directory.mkdir(parents=True)
            files = {"SKILL.md": "Line one of exact source.\nLine two of exact source.\n",
                     "manifest.json": "{}\n"}
            for name, content in files.items():
                (directory / name).write_text(content, encoding="utf-8")
            git("add", ".")
            git("commit", "-qm", "frozen candidate")
            commit = git("rev-parse", "HEAD")
            tree = git("rev-parse", commit + ":" + target)
            design = {"candidate_tree": tree, "package_root": target,
                      "candidate_source_ref": {"repository": "owner/repo", "branch": "candidate",
                           "commit_sha": commit, "candidate_tree": tree, "target_path": target},
                      "files": [{"path": name, "blob_sha": producer.git_blob_sha(content)}
                                for name, content in files.items()]}
            design_path = root / "design.json"
            design_path.write_text(json.dumps(design))
            artifact = root / "candidate.json"
            artifact.write_text(json.dumps({"files": files}))
            args = SimpleNamespace(execution_id="EXEC-SNAPSHOT-REGRESSION-001", repo_root=repo,
                candidate=artifact, design=design_path, snapshot_dir=root / "evidence",
                paths=["SKILL.md"], anchors=None)
            with patch.object(producer, "git", wraps=producer.git) as calls:
                pack, entries, binding = producer.load_source(args)
                self.assertEqual(calls.call_count, 2)
            self.assertEqual(args.snapshot_mode, "SEALED_FROM_EXACT_GIT_TREE")
            snapshot = Path(args.snapshot_receipt["snapshot_ref"])
            artifact.unlink()
            with patch.object(producer, "git", side_effect=AssertionError("unexpected Git reread")):
                second_pack, second_entries, second_binding = producer.load_source(args)
                self.assertEqual((second_pack, second_entries, second_binding), (pack, entries, binding))
                selected = producer.snapshot_selection(args, second_pack, second_entries)
                self.assertEqual(selected["selected"][0]["content"], files["SKILL.md"])
                self.assertEqual(args.snapshot_mode, "REUSED_IMMUTABLE_LOCAL_BYTES")
                args.paths = ["missing.md"]
                with self.assertRaisesRegex(ValueError, "CREATOR_SNAPSHOT_UNKNOWN_PATH"):
                    producer.snapshot_selection(args, second_pack, second_entries)
            payload = json.loads(snapshot.read_text())
            payload["artifact_utf8"] += " "
            snapshot.write_text(json.dumps(payload))
            with patch.object(producer, "git", side_effect=AssertionError("must not silently rebuild")):
                with self.assertRaisesRegex(ValueError, "CREATOR_SNAPSHOT_DIGEST_MISMATCH"):
                    producer.load_source(args)

if __name__ == "__main__":
    unittest.main()
