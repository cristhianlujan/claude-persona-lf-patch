"""Exact-source snapshot regression: no network, DB, or model access."""
import contextlib
import hashlib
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
            second_args = SimpleNamespace(**{k: v for k, v in vars(args).items()
                if k not in {"snapshot_receipt", "snapshot_design", "recovered_blob_stats", "snapshot_mode"}})
            with patch.object(producer, "git", side_effect=AssertionError("unexpected Git reread")):
                second_pack, second_entries, second_binding = producer.load_source(second_args)
                self.assertEqual((second_entries, second_binding), (entries, binding))
                self.assertEqual(second_pack["files"].stats()["unique_blobs_read"], 0)
                selected = producer.snapshot_selection(second_args, second_pack, second_entries)
                self.assertEqual(selected["selected"][0]["content"], files["SKILL.md"])
                self.assertEqual(second_args.snapshot_mode, "REUSED_GIT_INDEX")
                self.assertEqual(second_pack["files"].stats()["unique_blobs_read"], 1)
                producer.snapshot_selection(second_args, second_pack, second_entries)
                self.assertEqual(second_pack["files"].stats()["unique_blobs_read"], 1)
                second_args.paths = ["missing.md"]
                with self.assertRaisesRegex(ValueError, "CREATOR_SNAPSHOT_UNKNOWN_PATH"):
                    producer.snapshot_selection(second_args, second_pack, second_entries)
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

    def test_remote_checkpoint_recovers_verified_snapshot_between_sessions(self):
        with tempfile.TemporaryDirectory() as temp:
            directory = Path(temp) / "new-session"
            directory.mkdir()
            binding = {"execution_id": "EXEC-SNAPSHOT-RECOVERY-001",
                "repository": "owner/repo", "target_path": "profiles/example",
                "candidate_tree": "a" * 40, "commit_sha": "b" * 40}
            task = {"task_id": "compatibility.fixture", "gate": "compatibility",
                "criterion": "Verify the exact shared source remains accessible.",
                "criterion_source": {"path": "SKILL.md", "blob_sha": "c" * 40,
                    "line_start": 1, "line_end": 1, "observed": "Exact criterion source."},
                "anchors": [{"path": "README.md", "blob_sha": "d" * 40,
                    "line_start": 1, "line_end": 1, "observed": "Exact supporting source."}]}
            batches = [[task]]
            identity = producer.digest({"binding": binding, "batches": batches, "version": 1})
            row = {"task_id": task["task_id"], "observation_sha256": producer.digest(task),
                "decision": "SUPPORTED", "finding": "Verified remote checkpoint recovery across sessions."}
            reply = {"batches": [{"plan_sha256": identity, "batch_index": 1,
                "rows": [row], "tasks": producer.remote_tasks(batches[0])}]}
            receipt = {"issue": 5396, "run_id": 47900000000,
                "checkpoint_seq": 1, "plan_sha256": identity, "request_sha256": "e" * 64}
            with patch.object(producer, "remote_checkpoint", return_value=(reply, receipt)) as remote:
                completed, marker = producer.sync_remote(directory, binding, identity, batches, [])
            self.assertEqual(completed, [[row]])
            self.assertEqual(marker["verified_batches"], 1)
            self.assertEqual(remote.call_args.args[2], "READ")
            self.assertTrue((directory / "batch_0001.json").is_file())
            # A later session consumes the durable local readback without a
            # second remote request or re-extraction.
            with patch.object(producer, "remote_checkpoint",
                              side_effect=AssertionError("unexpected remote reread")):
                recovered, marker2 = producer.sync_remote(directory, binding, identity, batches, completed)
            self.assertEqual(recovered, completed)
            self.assertEqual(marker2["local_rows_sha256"], marker["local_rows_sha256"])

    def test_policy_matches_migration_and_keeps_independent_readback(self):
        policy = producer.source_policy()
        migrations = Path(producer.__file__).resolve().parents[3] / "supabase/migrations"
        matches = list(migrations.glob("*_lf_profile_creation_phase4_judges_v1.sql"))
        self.assertEqual(len(matches), 1)
        migration = matches[0]
        import re
        match = re.search(r"\$snapshot_specs\$(.*?)\$snapshot_specs\$", migration.read_text(), re.S)
        self.assertIsNotNone(match)
        self.assertEqual(list(policy.values()), json.loads(match.group(1)))
        self.assertEqual(policy["github_readback"]["mode"], "INDEPENDENT_POSTWRITE_READBACK")
        self.assertEqual(policy["step_depth_validation"]["mode"], "LEDGER_ONLY")
        self.assertEqual(policy["manifest"]["mode"], "LEDGER_STEP250")
        self.assertTrue(all("required_path_groups" not in p for p in policy.values()))
        self.assertNotIn("CREATOR_SNAPSHOT_STEP_SOURCE_GROUP_MISSING", migration.read_text())
        self.assertIn("e69de29bb2d1d6434b8b29ae775ad8c2e48c5391", migration.read_text())

class KnowledgePreservationTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.repo = Path(tmp.name)
        self.git = lambda *args: producer.git(self.repo, *args).decode().strip()
        self.git("init", "-q")
        self.git("config", "user.email", "source@example.invalid")
        self.git("config", "user.name", "Source fixture")
        self.git("config", "core.autocrlf", "false")
        source_path = self.repo / "profiles/producer/SKILL.md"
        source_path.parent.mkdir(parents=True)
        raw = b"Reject claims without direct evidence.\nRoute through the orchestrator.\n"
        source_path.write_bytes(raw)
        self.git("add", ".")
        self.git("commit", "-qm", "preserved exact source")
        base = self.git("rev-parse", "HEAD")
        destination = self.repo / "profiles/successor/contracts/main_contract.md"
        destination.parent.mkdir(parents=True)
        destination.write_bytes(b"Verify exact source before invoking the governed operation.\n")
        self.git("add", ".")
        self.git("commit", "-qm", "candidate destination")
        commit = self.git("rev-parse", "HEAD")
        self.binding = {"repository": "owner/repo", "commit_sha": commit,
                        "candidate_tree": self.git("rev-parse", commit + ":profiles/successor")}
        self.entries = producer.tree_inventory(self.repo, self.binding["candidate_tree"])
        inventory = [{"id": "evidence", "path": "producer/SKILL.md",
                      "blob_sha": self.git("rev-parse", base + ":profiles/producer/SKILL.md"),
                      "line_start": 1, "line_end": 1,
                      "excerpt_sha256": hashlib.sha256(raw.splitlines()[0]).hexdigest(),
                      "category": "authority", "quality": "VERIFIED"}]
        self.record = {"schema_version": "LF_PROFILE_KNOWLEDGE_PRESERVATION_V1", "source_revision": base,
                       "inventory": inventory, "inventory_sha256": producer.digest(inventory),
                       "dispositions": [{"id": "evidence", "destination": {
                           "kind": "PROFILE", "ref": "contracts/main_contract.md",
                           "blob_sha": self.entries["contracts/main_contract.md"]},
                           "reason": "Preserve the requirement for exact evidence.",
                           "evidence_ref": "evidence://candidate/review"}]}
        tree = self.binding["candidate_tree"]
        self.args = SimpleNamespace(repo_root=self.repo, execution_id="EXEC-PRESERVATION-FIXTURE",
                                    snapshot_design={"construction_mode": "RECONSTRUCTION",
                                                     "candidate_tree": tree,
                                                     "package_root": "profiles/successor",
                                                     "candidate_source_ref": {
                                                         "base_commit": base, "repository": "owner/repo",
                                                         "branch": "fixture", "commit_sha": commit,
                                                         "candidate_tree": tree, "target_path": "profiles/successor"},
                                                     "files": [{"path": p, "blob_sha": s}
                                                               for p, s in self.entries.items()],
                                                     "knowledge_preservation": self.record})
        self.binding, _ = producer.design_identity(self.args, self.args.snapshot_design)

    def verify(self):
        # Fixtures that exercise a new design explicitly rebind that design.
        self.binding["design_sha256"] = producer.digest(self.args.snapshot_design)
        return producer.preservation_evidence(self.args, self.entries, self.binding)

    def test_exact_source_and_destination_cover_the_inventory(self):
        result = self.verify()
        self.assertEqual(result["status"], "STRUCTURAL_COVERAGE_VERIFIED")
        self.assertEqual((result["identified"], result["covered"]), (1, 1))
        self.assertIs(result["semantic_preservation_verified"], False)
        self.assertEqual(result["authority"], "NONE")
        self.assertEqual(result["binding"], self.binding)
        self.assertEqual(result["binding"]["design_sha256"], producer.digest(self.args.snapshot_design))

    def test_frozen_design_and_execution_cannot_be_replayed(self):
        self.record["dispositions"][0]["reason"] = "A changed design with the same candidate tree."
        with self.assertRaisesRegex(ValueError, "KNOWLEDGE_DESIGN_BINDING_MISMATCH"):
            producer.preservation_evidence(self.args, self.entries, self.binding)
        self.verify()
        self.args.execution_id = "EXEC-OTHER-PRESERVATION-FIXTURE"
        with self.assertRaisesRegex(ValueError, "KNOWLEDGE_DESIGN_BINDING_MISMATCH"):
            producer.preservation_evidence(self.args, self.entries, self.binding)

    def test_preservation_receipt_consumed_by_existing_pinned_judge_fixture(self):
        # Real local preservation receipt, synthetic catalog, provenance and pin.
        # This exercises the published codec and judge interfaces, not a native
        # verdict, authorized carrier or qualification.
        import sys
        root = Path(__file__).resolve().parents[3] / "sandbox/lf_contract_gate_test"
        for path in (root / "transversal_assets/sandbox_construction",
                     root / "transversal_assets/capability_selector",
                     root / "adaptive_harness"):
            sys.path.insert(0, str(path))
            self.addCleanup(sys.path.remove, str(path))
        from test_sandbox_native_judge_consumer_v1 import fixture
        from lf_native_evaluation_plan_artifact_v1 import freeze_plan, restore_plan
        from native_evaluation_consumer import prepare_judgment
        from native_evaluation_plan_check import check_judgment, digest

        receipt = self.verify()
        execution = receipt["binding"]["execution_id"]
        revision = receipt["binding"]["design_sha256"]
        requirement = "fixture:preservation"
        evidence_ref = "fixture:preservation-readback"

        universe_requirement = "fixture:donor-universe"
        universe_ref = "fixture:donor-universe-readback"

        def inputs(mode, require_universe=False):
            x = fixture(1, mode)
            ctx = x["context"]
            ctx.update(execution_id=execution, subject_revision=revision,
                       evidence_refs=[evidence_ref])
            batch = x["discovery"][0]
            batch["source"]["context"]["execution_id"] = execution
            batch["source"]["records"][0]["execution_id"] = execution
            x["decision"]["criteria"][0]["evidence_requirements"].append(requirement)
            if require_universe:
                ctx["evidence_refs"].append(universe_ref)
                x["decision"]["criteria"][0]["evidence_requirements"].append(universe_requirement)
            return x

        current = inputs("CURRENT")
        pin = freeze_plan(**{k: current[k] for k in
                          ("context", "needs", "obligations", "discovery", "material", "decision")})
        plan = restore_plan(content_utf8=pin["content_utf8"], content_sha256=pin["content_sha256"],
                            execution_id=execution, pinned_discovery=inputs("PINNED")["discovery"])
        ctx = plan["context"]
        output = {"execution_id": execution, "subject_revision": revision,
                  "output_ref": ctx["native_proposal_ref"],
                  "output": {"design_sha256": revision, "candidate_tree": receipt["candidate_tree"]}}
        output["output_sha256"] = digest(output["output"])
        evidence = [{"ref": evidence_ref, "requirement": requirement,
                     "execution_id": execution, "subject_revision": revision, "material": receipt},
                    {"ref": "fixture:subject", "requirement": "subject",
                     "execution_id": execution, "subject_revision": revision, "material": output["output"]}]
        for item in evidence:
            item["sha256"] = digest(item["material"])
        criterion = plan["decision"]["criteria"][0]
        sources = {criterion["source_ref"]: "fixture criterion",
                   criterion["method_ref"]: "fixture method", "subject": "fixture evidence"}
        task = prepare_judgment(plan, output, evidence, sources)
        self.assertEqual(task["input"]["plan_sha256"], pin["plan_sha256"])
        self.assertEqual(task["input"]["trusted_evidence"][0]["material"], receipt)
        self.assertIn(requirement, task["input"]["selected_criteria"][0]["contextual_evidence_requirements"])

        prov = {"execution_id": execution, "plan_sha256": pin["plan_sha256"],
                "output_sha256": output["output_sha256"], "producer_provider": "GPT_NATIVE",
                "judge_provider": "GPT_NATIVE", "producer_record_ref": "fixture:producer",
                "judge_record_ref": "fixture:judge", "producer_sequence": 1,
                "judge_sequence": 2, "independence_attested": False}
        result = {"execution_id": execution, "plan_sha256": pin["plan_sha256"],
                  "output_sha256": output["output_sha256"], "judge_record_ref": prov["judge_record_ref"],
                  "independent_review_claimed": False, "verdict": "PASS",
                  "results": [{"offer": criterion["offer"], "criterion_ref": criterion["criterion_ref"],
                               "method_ref": criterion["method_ref"], "verdict": "PASS",
                               "reason": "fixture verdict only",
                               "evidence_refs": [evidence_ref, "fixture:subject"]}]}
        kwargs = dict(pinned_composition_inputs=plan, trusted_output=output, trusted_provenance=prov,
                      trusted_evidence=evidence, native_result=result)
        checked = check_judgment(**kwargs)
        self.assertEqual(checked["state"], "JUDGMENT_CONSISTENT")
        self.assertFalse(checked["qualification_authority"])
        self.assertFalse(checked["native_execution_attested"])
        self.assertEqual(check_judgment(**kwargs, independence_required=True)["code"], "INDEPENDENCE_REQUIRED")
        # A selected additional evidence requirement cannot be satisfied by a
        # structural preservation receipt alone. The requirement is conditional
        # on the selected plan, not a new universal policy.
        selected = inputs("CURRENT", True)
        universe_pin = freeze_plan(**{k: selected[k] for k in
                                     ("context", "needs", "obligations", "discovery", "material", "decision")})
        universe_plan = restore_plan(content_utf8=universe_pin["content_utf8"],
                                     content_sha256=universe_pin["content_sha256"],
                                     execution_id=execution,
                                     pinned_discovery=inputs("PINNED", True)["discovery"])
        universe_task = prepare_judgment(universe_plan, output, evidence, sources)
        self.assertIn(universe_requirement,
                      universe_task["input"]["selected_criteria"][0]["contextual_evidence_requirements"])
        universe_prov = dict(prov, plan_sha256=universe_pin["plan_sha256"])
        universe_result = dict(result, plan_sha256=universe_pin["plan_sha256"],
                               results=[dict(result["results"][0])])
        universe_kwargs = dict(kwargs, pinned_composition_inputs=universe_plan,
                               trusted_provenance=universe_prov, native_result=universe_result)
        self.assertEqual(check_judgment(**universe_kwargs)["code"], "PASS_EVIDENCE_MISSING")
        universe_evidence = {"ref": universe_ref, "requirement": universe_requirement,
                             "execution_id": execution, "subject_revision": revision,
                             "material": {"fixture_only": True, "source_universe_reconciled": True}}
        universe_evidence["sha256"] = digest(universe_evidence["material"])
        universe_result["results"][0]["evidence_refs"] = [evidence_ref, "fixture:subject", universe_ref]
        universe_kwargs["trusted_evidence"] = evidence + [universe_evidence]
        universe_checked = check_judgment(**universe_kwargs)
        self.assertEqual(universe_checked["state"], "JUDGMENT_CONSISTENT")
        self.assertFalse(universe_checked["qualification_authority"])
        self.assertFalse(universe_checked["native_execution_attested"])
        universe_evidence["execution_id"] = "EXEC-CROSSED-UNIVERSE-FIXTURE"
        self.assertEqual(check_judgment(**universe_kwargs)["code"], "EVIDENCE_INVALID")

        result["results"][0]["evidence_refs"] = ["fixture:subject"]
        self.assertEqual(check_judgment(**kwargs)["code"], "PASS_EVIDENCE_MISSING")
        evidence[0]["execution_id"] = "EXEC-CROSSED-FIXTURE"
        self.assertEqual(check_judgment(**kwargs)["code"], "EVIDENCE_INVALID")

    def test_reconstruction_requires_disposition_and_existing_flows_do_not(self):
        self.record["dispositions"] = []
        with self.assertRaisesRegex(ValueError, "KNOWLEDGE_COVERAGE_INCOMPLETE"):
            self.verify()
        del self.args.snapshot_design["knowledge_preservation"]
        with self.assertRaisesRegex(ValueError, "KNOWLEDGE_PRESERVATION_REQUIRED"):
            self.verify()
        self.args.snapshot_design.clear()
        self.assertIsNone(self.verify())

    def test_rejects_swapped_source_and_destination(self):
        item = self.record["inventory"][0]
        item["excerpt_sha256"] = "f" * 64
        self.record["inventory_sha256"] = producer.digest(self.record["inventory"])
        with self.assertRaisesRegex(ValueError, "KNOWLEDGE_SOURCE_ANCHOR_MISMATCH"):
            self.verify()
        source = self.git("show", self.record["source_revision"] + ":profiles/producer/SKILL.md")
        item["excerpt_sha256"] = hashlib.sha256(source.splitlines()[0].encode()).hexdigest()
        self.record["inventory_sha256"] = producer.digest(self.record["inventory"])
        self.record["dispositions"][0]["destination"]["blob_sha"] = "f" * 40
        with self.assertRaisesRegex(ValueError, "KNOWLEDGE_CANDIDATE_DESTINATION_UNBOUND"):
            self.verify()

    def test_external_destination_remains_subject_to_review(self):
        self.record["dispositions"][0]["destination"] = {"kind": "NUCLEO", "ref": "policy://purpose/1"}
        self.assertEqual(self.verify()["external_destinations_to_review"], ["evidence"])
        self.record["inventory"][0]["quality"] = "DEFECTIVE"
        self.record["inventory_sha256"] = producer.digest(self.record["inventory"])
        with self.assertRaisesRegex(ValueError, "KNOWLEDGE_QUALITY_UNATTESTED"):
            self.verify()

    def test_verified_knowledge_cannot_be_hidden_as_history(self):
        destination = {"kind": "HISTORICAL_ONLY", "ref": "history://receipt"}
        self.record["dispositions"][0]["destination"] = destination
        with self.assertRaisesRegex(ValueError, "KNOWLEDGE_HISTORICAL_ONLY_UNJUSTIFIED"):
            self.verify()
        destination["superseded_by"] = "evidence"
        with self.assertRaisesRegex(ValueError, "KNOWLEDGE_HISTORICAL_ONLY_UNJUSTIFIED"):
            self.verify()
        del destination["superseded_by"]
        destination["inapplicability"] = "too short"
        with self.assertRaisesRegex(ValueError, "KNOWLEDGE_HISTORICAL_ONLY_UNJUSTIFIED"):
            self.verify()
        destination["inapplicability"] = "The rule only governed a retired transport that no step consumes."
        self.assertEqual(self.verify()["covered"], 1)
        del destination["inapplicability"]
        self.record["inventory"][0]["quality"] = "DEFECTIVE"
        self.record["inventory_sha256"] = producer.digest(self.record["inventory"])
        self.assertEqual(self.verify()["covered"], 1)


if __name__ == "__main__":
    unittest.main()
