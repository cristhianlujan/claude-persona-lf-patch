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
            self.assertEqual(args.snapshot_mode, "SEALED_GIT_INDEX")
            self.assertEqual(pack["files"].stats()["unique_blobs_read"], 0)
            self.assertNotIn("Line one of exact source", Path(args.snapshot_receipt["snapshot_ref"]).read_text())
            snapshot = Path(args.snapshot_receipt["snapshot_ref"])
            artifact.unlink()
            with patch.object(producer, "git", side_effect=AssertionError("unexpected Git reread")):
                second_pack, second_entries, second_binding = producer.load_source(args)
                self.assertEqual((second_entries, second_binding), (entries, binding))
                self.assertEqual(second_pack["files"].stats()["unique_blobs_read"], 0)
                selected = producer.snapshot_selection(args, second_pack, second_entries)
                self.assertEqual(selected["selected"][0]["content"], files["SKILL.md"])
                self.assertEqual(args.snapshot_mode, "REUSED_GIT_INDEX")
                self.assertEqual(second_pack["files"].stats()["unique_blobs_read"], 1)
                producer.snapshot_selection(args, second_pack, second_entries)
                self.assertEqual(second_pack["files"].stats()["unique_blobs_read"], 1)
                args.paths = ["missing.md"]
                with self.assertRaisesRegex(ValueError, "CREATOR_SNAPSHOT_UNKNOWN_PATH"):
                    producer.snapshot_selection(args, second_pack, second_entries)
            payload = json.loads(snapshot.read_text())
            payload["entries"]["SKILL.md"] = "b" * 40
            snapshot.write_text(json.dumps(payload))
            with patch.object(producer, "git", side_effect=AssertionError("must not silently rebuild")):
                with self.assertRaisesRegex(ValueError, "CREATOR_SNAPSHOT_INDEX_MISMATCH"):
                    producer.load_source(args)

    def test_new_revision_recovers_only_changed_blob_and_rejects_stale_step_selection(self):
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
            files = {"SKILL.md": "Original instructions.\n",
                     "examples/good_output.json": '{"status":"OK"}\n',
                     "evals/eval_matrix.json": '{"cases":[]}\n',
                     "schemas/output.schema.json": '{"type":"object"}\n'}
            def publish(current, previous_tree=None):
                for name, content in current.items():
                    path = directory / name
                    path.parent.mkdir(parents=True, exist_ok=True)
                    path.write_text(content, encoding="utf-8")
                git("add", ".")
                git("commit", "-qm", "candidate")
                commit = git("rev-parse", "HEAD")
                tree = git("rev-parse", commit + ":" + target)
                src = {"repository": "owner/repo", "branch": "candidate",
                       "commit_sha": commit, "candidate_tree": tree, "target_path": target}
                if previous_tree:
                    src["previous_candidate_tree"] = previous_tree
                return {"candidate_tree": tree, "package_root": target, "candidate_source_ref": src,
                        "files": [{"path": name, "blob_sha": producer.git_blob_sha(content)}
                                  for name, content in current.items()]}
            old = publish(files)
            design_path = root / "design.json"
            design_path.write_text(json.dumps(old))
            args = SimpleNamespace(execution_id="EXEC-SNAPSHOT-REGRESSION-002", repo_root=repo,
                candidate=root / "missing-candidate.json", design=design_path, snapshot_dir=root / "evidence",
                paths=["examples/good_output.json", "evals/eval_matrix.json", "schemas/output.schema.json"],
                anchors=None, step="examples_depth_validation")
            pack, entries, binding = producer.load_source(args)
            self.assertEqual(args.snapshot_mode, "SEALED_GIT_INDEX")
            self.assertEqual(pack["files"].stats()["unique_blobs_read"], 0)
            selection = root / "selection.json"
            selection.write_text(json.dumps(producer.snapshot_selection(args, pack, entries)))
            evidence = root / "evidence.json"
            evidence.write_text(json.dumps({"examples_are_robust_and_testable": {"finding": "fixture"}}))
            args.evidence, args.selections = evidence, [selection]
            self.assertEqual(producer.bind_step_source(args, pack, entries, binding)["status"],
                             "SNAPSHOT_STEP_EVIDENCE_PREPARED")
            # No forced path groups or new evidence requirement: the original
            # evaluation can use any file and can omit optional source refs.
            args.paths = ["SKILL.md"]
            selection.write_text(json.dumps(producer.snapshot_selection(args, pack, entries)))
            bound = producer.bind_step_source(args, pack, entries, binding)
            self.assertEqual(bound["evidence_payload"]["snapshot_source"]["source_refs"],
                             [{"path": "SKILL.md", "blob_sha": entries["SKILL.md"]}])
            args.selections = []
            self.assertEqual(producer.bind_step_source(args, pack, entries, binding)["status"],
                             "SNAPSHOT_STEP_EVIDENCE_PREPARED")
            args.selections = [selection]
            inventory = producer.source_for_step(args, pack, entries, binding)
            self.assertEqual({r["path"] for r in inventory["source_inventory"]}, set(files))
            old_snapshot = Path(args.snapshot_receipt["snapshot_ref"])
            files["examples/good_output.json"] = '{"status":"READY"}\n'
            new = publish(files, old["candidate_tree"])
            design_path.write_text(json.dumps(new))
            args.execution_id = "EXEC-SNAPSHOT-REGRESSION-003"
            args2 = SimpleNamespace(**{k:v for k,v in vars(args).items()
                                      if k not in {"snapshot_receipt", "snapshot_design", "recovered_blob_stats", "snapshot_mode"}})
            pack2, entries2, binding2 = producer.load_source(args2)
            self.assertEqual(pack2["files"].stats()["unique_blobs_read"], 0)
            self.assertEqual(pack2["files"]["examples/good_output.json"], files["examples/good_output.json"])
            self.assertEqual(pack2["files"].stats()["unique_blobs_read"], 1)
            delta = args2.snapshot_receipt["source_refresh"]
            self.assertEqual(delta["status"], "SNAPSHOT_NEW_REVISION_REQUIRES_GOVERNED_REBIND")
            self.assertEqual([x["path"] for x in delta["changes"]], ["examples/good_output.json"])
            self.assertFalse(delta["historical_approvals_transfer"])
            self.assertNotIn("dependency_review", delta)
            self.assertEqual(delta["governed_revalidation_from"], "canonical_design")
            self.assertTrue(old_snapshot.is_file())
            with self.assertRaisesRegex(ValueError, "CREATOR_SNAPSHOT_STEP_SELECTION_STALE"):
                producer.bind_step_source(args2, pack2, entries2, binding2)
            with patch.object(producer, "git", side_effect=AssertionError("must not re-read Git")):
                producer.load_source(args2)
            self.assertEqual(args2.snapshot_mode, "REUSED_GIT_INDEX")

    def test_baseline_reads_one_index_and_exact_documents(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            repo = root / "repo"
            repo.mkdir()
            def git(*args):
                return subprocess.check_output(["git", "-C", str(repo), *args], text=True).strip()
            git("init", "-q")
            git("config", "user.email", "snapshot@example.invalid")
            git("config", "user.name", "Snapshot fixture")
            files = {"gobernanza/repositorios/matriz_repos_lf.yaml": "matrix: exact\n",
                     "gobernanza/contratos/contrato_perfil_lf.yaml": "contract: exact\n",
                     "profiles/example/SKILL.md": "target instructions\n",
                     "profiles/other/SKILL.md": "not requested\n"}
            for name, content in files.items():
                p = repo / name
                p.parent.mkdir(parents=True, exist_ok=True)
                p.write_text(content, encoding="utf-8")
            git("add", ".")
            git("commit", "-qm", "baseline")
            args = SimpleNamespace(repo_root=repo, snapshot_dir=root / "evidence",
                execution_id="EXEC-BASELINE-REGRESSION-001", baseline_commit=git("rev-parse", "HEAD"),
                repository="owner/repo", target_path="profiles/example", step="repo_matrix_read")
            first = producer.baseline_request(args)
            self.assertEqual(first["selected"]["content"], files["gobernanza/repositorios/matriz_repos_lf.yaml"])
            self.assertEqual(first["inventory_count"], 4)
            with patch.object(producer, "git", side_effect=AssertionError("do not repeat inventory")):
                args.step = "contract_read"
                second = producer.baseline_request(args)
                args.step = "repo_inventory_full"
                third = producer.baseline_request(args)
            self.assertEqual(first["index_sha256"], second["index_sha256"])
            self.assertEqual(second["index_sha256"], third["index_sha256"])
            self.assertEqual(second["selected"]["content"], files["gobernanza/contratos/contrato_perfil_lf.yaml"])
            self.assertEqual([r["path"] for r in third["target_inventory"]], ["SKILL.md"])
            self.assertNotIn("target instructions", json.dumps(third))
            self.assertEqual(third["current_main_sha"], first["commit_sha"])

    def test_policy_matches_migration_and_keeps_independent_readback(self):
        policy = producer.source_policy()
        migration = Path(producer.__file__).resolve().parents[3] / "supabase/migrations/20261208024500_lf_profile_creation_phase4_judges_v1.sql"
        import re
        match = re.search(r"\$snapshot_specs\$(.*?)\$snapshot_specs\$", migration.read_text(), re.S)
        self.assertIsNotNone(match)
        self.assertEqual(list(policy.values()), json.loads(match.group(1)))
        self.assertEqual(policy["github_readback"]["mode"], "INDEPENDENT_POSTWRITE_READBACK")
        self.assertEqual(policy["step_depth_validation"]["mode"], "LEDGER_ONLY")
        self.assertEqual(policy["manifest"]["mode"], "LEDGER_STEP250")
        self.assertTrue(all("required_path_groups" not in p for p in policy.values()))
        self.assertNotIn("CREATOR_SNAPSHOT_STEP_SOURCE_GROUP_MISSING", migration.read_text())

if __name__ == "__main__":
    unittest.main()
