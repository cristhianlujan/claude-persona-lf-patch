"""Behavioral tests of generic staged-program successor admission (no network)."""
import base64
import copy
import hashlib
import json
import runpy
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace

HERE = Path(__file__).parent
pc = runpy.run_path(str(HERE / "program_continuity.py"))
runner = runpy.run_path(str(HERE / "runner.py"))

PLAN = {"stages": [{"id": "S0", "depends_on": [], "acceptance": ["A0 ok", "A0 evidence"]},
                   {"id": "S1", "depends_on": ["S0"]},
                   {"id": "S2", "depends_on": ["S1"]}, {"id": "S3", "depends_on": ["S1", "S2"]}]}
PLAN_BYTES = json.dumps(PLAN).encode()
PLAN_SHA = hashlib.sha256(PLAN_BYTES).hexdigest()
REF = "c" * 40


class FakeGitHub:
    def __init__(self, pr_number=10, branch="stage-branch"):
        self.rows = []
        self.posts = 0
        self.ambiguous = False
        self.next_id = 100
        self.receiver = SimpleNamespace(repo="fixture/repo", issue=2, pr_number=pr_number,
                                        branch=branch, gh=self.gh, comments=lambda: list(self.rows))

    def add(self, body, login="github-actions[bot]", issue=2):
        self.next_id += 1
        self.rows.append({"id": self.next_id, "body": body, "user": {"login": login},
                          "issue_url": f"https://api.github.com/repos/fixture/repo/issues/{issue}"})
        return self.next_id

    def gh(self, path, *args):
        if path == f"repos/fixture/repo/contents/plan.json?ref={REF}":
            return {"type": "file", "encoding": "base64", "content": base64.b64encode(PLAN_BYTES).decode()}
        if path.startswith("repos/fixture/repo/issues/comments/"):
            cid = int(path.rsplit("/", 1)[1])
            return copy.deepcopy(next(r for r in self.rows if r["id"] == cid))
        if path == "repos/fixture/repo/issues/2/comments":
            self.posts += 1
            cid = self.add(args[-1][5:])
            if self.ambiguous:
                raise RuntimeError("fixture ambiguous POST")
            return copy.deepcopy(self.rows[-1]) | {"id": cid}
        raise AssertionError(path)


def identity():
    rec = SimpleNamespace(repo="fixture/repo", issue=2)
    spec = {"plan_path": "plan.json", "plan_sha256": PLAN_SHA}
    return pc["program_identity"](rec, spec)["program_sha256"]


def exit_body(stage, receipt="d" * 64, program_sha=None, closed=True, **over):
    material = {"action": "CONTINUE_CANONICAL_NEXT_CONTRACT", "receipt_sha256": receipt,
                "effect_authority": False, "global_completion_attested": False,
                "local_mandate": {"pr_number": 9},
                "program": {"program_sha256": program_sha or identity(), "stage_id": stage,
                            "stage_closed": closed}}
    material.update(over)
    return pc["EXIT_PREFIX"] + pc["compact"](material)


def config(stage, preds=None, sha=PLAN_SHA):
    c = {"scope": "PUBLIC_SOURCE_SANDBOX_NON_EFFECT", "steps": [],
         "program": {"plan_path": "plan.json", "plan_ref": REF, "plan_sha256": sha, "stage_id": stage}}
    if preds is not None:
        c["predecessors"] = preds
    return c


class ProgramAdmission(unittest.TestCase):
    def setUp(self):
        self.gh = FakeGitHub()

    def admit(self, cfg, gh=None):
        return pc["admit_program_stage"]((gh or self.gh).receiver, cfg)

    def test_exclusive_origin_recovery_is_single_and_original_reservation_survives(self):
        receiver=self.gh.receiver
        receiver.run="100"
        cfg=config("S0")
        mandate={"mandate_sha256":"a"*64}
        origin=pc["enable_exclusive_stage"](receiver,pc["verify_program_stage"](receiver,cfg,mandate))
        admitted=pc["claim_program_stage"](receiver,origin)
        origin_id=admitted["admission_comment_id"]
        receiver.run="101"
        fresh=pc["enable_exclusive_stage"](receiver,pc["verify_program_stage"](receiver,cfg,mandate))
        with self.assertRaisesRegex(RuntimeError,"PROGRAM_PREDECESSOR_ALREADY_CONSUMED"):
            pc["claim_program_stage"](receiver,fresh)
        proof={"origin_comment_id":origin_id,"source_run_id":"100","source_head_sha":"b"*40,
               "archive_digest":"sha256:"+"c"*64,"artifact_id":123,"terminal_log_sha256":"d"*64,
               "rollback_before_evaluate":True,"attempts_used":0,"effect_authority":False}
        with self.assertRaisesRegex(RuntimeError,"PROGRAM_EXCLUSIVE_ORIGIN_RECOVERY_UNVERIFIED"):
            pc["claim_origin_recovery"](receiver,fresh,{**proof,"attempts_used":1})
        # Fixture only: the real runner must verify the archive before this call.
        recovered=pc["claim_origin_recovery"](receiver,fresh,proof)
        self.assertEqual(recovered["admission_comment_id"],origin_id)
        self.assertEqual(pc["claim_origin_recovery"](receiver,fresh,proof),recovered)
        self.assertEqual(self.gh.posts,2)
        receiver.run="102"
        competing=pc["enable_exclusive_stage"](receiver,pc["verify_program_stage"](receiver,cfg,mandate))
        with self.assertRaisesRegex(RuntimeError,"PROGRAM_EXCLUSIVE_ORIGIN_RECOVERY_ALREADY_USED"):
            pc["claim_origin_recovery"](receiver,competing,proof)
        self.assertEqual(self.gh.posts,2)

    def test_legacy_config_is_noop(self):
        self.assertIsNone(self.admit({"scope": "x", "steps": []}))
        self.assertEqual(self.gh.posts, 0)

    def test_predecessors_without_program_rejected(self):
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_PREDECESSOR_WITHOUT_PROGRAM"):
            self.admit({"predecessors": []})

    def test_entry_stage_needs_no_predecessor_and_posts_nothing(self):
        out = self.admit(config("S0"))
        self.assertTrue(out["entry_stage"])
        self.assertIsNone(out["admission_comment_id"])
        self.assertEqual(self.gh.posts, 0)

    def test_dependent_stage_without_predecessor_blocks(self):
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_PREDECESSOR_REQUIRED"):
            self.admit(config("S1"))

    def test_verified_predecessor_is_consumed_once_and_read_back(self):
        e = self.gh.add(exit_body("S0"))
        out = self.admit(config("S1", [{"exit_comment_id": e, "receipt_sha256": "d" * 64}]))
        self.assertEqual(self.gh.posts, 1)
        self.assertEqual(out["predecessors"][0]["stage_id"], "S0")
        body = next(r["body"] for r in self.gh.rows if r["id"] == out["admission_comment_id"])
        material = json.loads(body[len(pc["ADMISSION_PREFIX"]):])
        self.assertEqual(material["predecessor_exit_comment_ids"], [e])
        self.assertFalse(material["effect_authority"])
        self.assertFalse(material["global_completion_attested"])

    def test_same_consumer_rerun_is_idempotent(self):
        e = self.gh.add(exit_body("S0"))
        cfg = config("S1", [{"exit_comment_id": e, "receipt_sha256": "d" * 64}])
        first = self.admit(cfg)
        self.assertEqual(self.admit(cfg)["admission_comment_id"], first["admission_comment_id"])
        self.assertEqual(self.gh.posts, 1)

    def test_second_consumer_rejected(self):
        e = self.gh.add(exit_body("S0"))
        cfg = config("S1", [{"exit_comment_id": e, "receipt_sha256": "d" * 64}])
        self.admit(cfg)
        other = FakeGitHub(pr_number=11, branch="other")
        other.rows = self.gh.rows
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_PREDECESSOR_ALREADY_CONSUMED"):
            self.admit(cfg, other)

    def test_concurrent_race_loser_fails_closed(self):
        e = self.gh.add(exit_body("S0"))
        cfg = config("S1", [{"exit_comment_id": e, "receipt_sha256": "d" * 64}])
        # A competing consumer's admission lands between our check and our post.
        rival = pc["ADMISSION_PREFIX"] + pc["compact"]({"predecessor_exit_comment_ids": [e]})
        original = self.gh.gh

        def racing(path, *args):
            if path == "repos/fixture/repo/issues/2/comments" and self.gh.posts == 0:
                self.gh.add(rival)
            return original(path, *args)
        self.gh.receiver.gh = racing
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_PREDECESSOR_ALREADY_CONSUMED"):
            self.admit(cfg)

    def test_ambiguous_post_reconciled_without_second_post(self):
        e = self.gh.add(exit_body("S0"))
        self.gh.ambiguous = True
        out = self.admit(config("S1", [{"exit_comment_id": e, "receipt_sha256": "d" * 64}]))
        self.assertIsNotNone(out["admission_comment_id"])
        self.assertEqual(self.gh.posts, 1)

    def test_receipt_digest_mismatch_blocks(self):
        e = self.gh.add(exit_body("S0"))
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_PREDECESSOR_RECEIPT_MISMATCH"):
            self.admit(config("S1", [{"exit_comment_id": e, "receipt_sha256": "e" * 64}]))
        self.assertEqual(self.gh.posts, 0)

    def test_foreign_author_blocks(self):
        e = self.gh.add(exit_body("S0"), login="someone")
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_PREDECESSOR_NOT_AUTHENTICATED"):
            self.admit(config("S1", [{"exit_comment_id": e, "receipt_sha256": "d" * 64}]))

    def test_other_tracking_issue_blocks(self):
        e = self.gh.add(exit_body("S0"), issue=3)
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_PREDECESSOR_NOT_AUTHENTICATED"):
            self.admit(config("S1", [{"exit_comment_id": e, "receipt_sha256": "d" * 64}]))

    def test_exit_claiming_authority_blocks(self):
        e = self.gh.add(exit_body("S0", effect_authority=True))
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_PREDECESSOR_NOT_AUTHENTICATED"):
            self.admit(config("S1", [{"exit_comment_id": e, "receipt_sha256": "d" * 64}]))

    def test_foreign_program_blocks(self):
        e = self.gh.add(exit_body("S0", program_sha="f" * 64))
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_PREDECESSOR_FOREIGN_PROGRAM"):
            self.admit(config("S1", [{"exit_comment_id": e, "receipt_sha256": "d" * 64}]))

    def test_stage_skip_blocks(self):
        e = self.gh.add(exit_body("S0"))
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_STAGE_NOT_ELIGIBLE"):
            self.admit(config("S2", [{"exit_comment_id": e, "receipt_sha256": "d" * 64}]))

    def test_same_stage_continuation_allowed(self):
        e = self.gh.add(exit_body("S1"))
        out = self.admit(config("S1", [{"exit_comment_id": e, "receipt_sha256": "d" * 64}]))
        self.assertEqual(out["predecessors"][0]["stage_id"], "S1")

    def test_multi_dependency_requires_all(self):
        e1 = self.gh.add(exit_body("S1", receipt="1" * 64))
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_PREDECESSOR_REQUIRED"):
            self.admit(config("S3", [{"exit_comment_id": e1, "receipt_sha256": "1" * 64}]))
        e2 = self.gh.add(exit_body("S2", receipt="2" * 64))
        out = self.admit(config("S3", [{"exit_comment_id": e1, "receipt_sha256": "1" * 64},
                                       {"exit_comment_id": e2, "receipt_sha256": "2" * 64}]))
        self.assertEqual(len(out["predecessors"]), 2)

    def test_partial_exit_cannot_advance_stage(self):
        e = self.gh.add(exit_body("S0", closed=False))
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_PREDECESSOR_STAGE_NOT_CLOSED"):
            self.admit(config("S1", [{"exit_comment_id": e, "receipt_sha256": "d" * 64}]))
        self.assertEqual(self.gh.posts, 0)

    def test_partial_exit_admits_same_stage_continuation(self):
        e = self.gh.add(exit_body("S1", closed=False))
        out = self.admit(config("S1", [{"exit_comment_id": e, "receipt_sha256": "d" * 64}]))
        self.assertIsNotNone(out["admission_comment_id"])

    def test_verification_records_nothing_before_local_admission(self):
        e = self.gh.add(exit_body("S0"))
        v = pc["verify_program_stage"](self.gh.receiver, config(
            "S1", [{"exit_comment_id": e, "receipt_sha256": "d" * 64}]))
        self.assertIsNone(v["admission_comment_id"])
        self.assertEqual(self.gh.posts, 0)
        self.assertNotIn("_spec", pc["public_view"](v))
        out = pc["claim_program_stage"](self.gh.receiver, v)
        self.assertEqual(self.gh.posts, 1)
        self.assertIsNotNone(out["admission_comment_id"])

    def test_losing_joint_claim_consumes_nothing(self):
        x = self.gh.add(exit_body("S1", receipt="1" * 64))
        y = self.gh.add(exit_body("S2", receipt="2" * 64))
        # A earlier admission owns X; B's later joint claim on X+Y loses entirely.
        self.gh.add(pc["ADMISSION_PREFIX"] + pc["compact"]({"predecessor_exit_comment_ids": [x]}))
        self.gh.add(pc["ADMISSION_PREFIX"] + pc["compact"]({"predecessor_exit_comment_ids": [x, y]}))
        owners = pc["_owners"](pc["_admissions"](self.gh.receiver))
        self.assertIn(f"exit:{x}", owners)
        self.assertNotIn(f"exit:{y}", owners)

    def test_stage_closure_requires_acceptance_coverage(self):
        cfg = config("S0")
        cfg["program"]["closes_stage"] = True
        cfg["steps"] = [{"step_id": "a", "criteria": ["A0 ok"]}]
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_STAGE_ACCEPTANCE_NOT_COVERED"):
            self.admit(cfg)
        cfg["parent_steps"] = [{"step_id": "b", "criteria": ["A0 evidence"]}]
        self.assertEqual(self.admit(cfg)["acceptance_items_covered"], 2)
        no_acceptance = config("S1")
        no_acceptance["program"]["closes_stage"] = True
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_STAGE_ACCEPTANCE_UNDECLARED"):
            self.admit(no_acceptance)

    def test_same_pr_with_changed_mandate_is_another_consumer(self):
        e = self.gh.add(exit_body("S0"))
        cfg = config("S1", [{"exit_comment_id": e, "receipt_sha256": "d" * 64}])
        pc["admit_program_stage"](self.gh.receiver, cfg, {"mandate_sha256": "1" * 64})
        self.assertEqual(pc["admit_program_stage"](self.gh.receiver, cfg, {"mandate_sha256": "1" * 64})
                         ["admission_comment_id"] is not None, True)
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_PREDECESSOR_ALREADY_CONSUMED"):
            pc["admit_program_stage"](self.gh.receiver, cfg, {"mandate_sha256": "2" * 64})
        self.assertEqual(self.gh.posts, 1)

    def test_two_exits_of_one_producer_cannot_fork_the_chain(self):
        # The same producer PR re-ran and published two exits of stage S0.
        x = self.gh.add(exit_body("S0", receipt="1" * 64))
        y = self.gh.add(exit_body("S0", receipt="2" * 64))
        self.admit(config("S1", [{"exit_comment_id": x, "receipt_sha256": "1" * 64}]))
        other = FakeGitHub(pr_number=11, branch="other")
        other.rows = self.gh.rows
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_PREDECESSOR_ALREADY_CONSUMED"):
            self.admit(config("S1", [{"exit_comment_id": y, "receipt_sha256": "2" * 64}]), other)

    def test_exits_of_different_producers_are_independent(self):
        x = self.gh.add(exit_body("S0", receipt="1" * 64))
        y = self.gh.add(exit_body("S0", receipt="2" * 64, local_mandate={"pr_number": 99}))
        self.admit(config("S1", [{"exit_comment_id": x, "receipt_sha256": "1" * 64}]))
        other = FakeGitHub(pr_number=11, branch="other")
        other.rows = self.gh.rows
        self.assertIsNotNone(self.admit(config("S1", [{"exit_comment_id": y, "receipt_sha256": "2" * 64}]),
                                        other)["admission_comment_id"])

    def test_legacy_admission_without_stage_keys_still_owns_its_exit(self):
        x = self.gh.add(exit_body("S0"))
        self.gh.add(pc["ADMISSION_PREFIX"] + pc["compact"]({"predecessor_exit_comment_ids": [x]}))
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_PREDECESSOR_ALREADY_CONSUMED"):
            self.admit(config("S1", [{"exit_comment_id": x, "receipt_sha256": "d" * 64}]))

    def test_plan_digest_mismatch_blocks(self):
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_PLAN_DIGEST_MISMATCH"):
            self.admit(config("S0", sha="0" * 64))

    def test_unknown_stage_blocks(self):
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_STAGE_UNKNOWN"):
            self.admit(config("S9"))

    def test_invalid_spec_rejected(self):
        bad = config("S0")
        bad["program"]["plan_path"] = "../etc/passwd"
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_SPEC_INVALID"):
            self.admit(bad)
        dup = config("S1", [{"exit_comment_id": 5, "receipt_sha256": "d" * 64}] * 2)
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_PREDECESSOR_INVALID"):
            self.admit(dup)


class ReusedBranchRecovery(unittest.TestCase):
    def test_runs_before_current_pr_are_not_its_attempts(self):
        f = runner["prior_runs_of_current_pr"]
        runs = [{"id": 1, "created_at": "2026-12-15T16:00:00Z"},   # earlier PR on same branch
                {"id": 2, "created_at": "2026-12-15T16:40:00Z"},   # this PR, earlier attempt
                {"id": 3, "created_at": "2026-12-15T16:50:00Z"},   # current run
                {"id": 4, "created_at": "2026-12-15T16:55:00Z"},   # later run
                {"id": 0}]                                          # malformed
        self.assertEqual([r["id"] for r in f(runs, "2026-12-15T16:39:00Z", "3")], [2])


class RunnerBinding(unittest.TestCase):
    def receiver(self):
        return SimpleNamespace(repo="fixture/repo", branch="b", pr_number=1, issue=2)

    def test_mandate_digest_unchanged_without_program(self):
        cfg = {"scope": "PUBLIC_SOURCE_SANDBOX_NON_EFFECT", "steps": []}
        a = runner["direct_mandate_identity"](self.receiver(), cfg)["mandate_sha256"]
        material = {"repository": "fixture/repo", "branch": "b", "pr_number": 1, "tracking_issue": 2,
                    "scope": cfg["scope"], "steps": [], "parent_steps": None}
        self.assertEqual(a, hashlib.sha256(runner["compact"](material).encode()).hexdigest())

    def test_program_changes_mandate_digest(self):
        base = {"scope": "PUBLIC_SOURCE_SANDBOX_NON_EFFECT", "steps": []}
        a = runner["direct_mandate_identity"](self.receiver(), base)["mandate_sha256"]
        b = runner["direct_mandate_identity"](self.receiver(), config("S0"))["mandate_sha256"]
        self.assertNotEqual(a, b)

    def test_failed_post_admission_claim_leaves_recovery_checkpoint(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        path = Path(tmp.name) / "receipt.json"

        def sql(*a, **k):
            raise RuntimeError("fixture: no db")
        rec = SimpleNamespace(head="b" * 40, run="r", sql=sql)

        def hook():
            raise RuntimeError("PROGRAM_PREDECESSOR_ALREADY_CONSUMED")
        with self.assertRaisesRegex(RuntimeError, "PROGRAM_PREDECESSOR_ALREADY_CONSUMED"):
            runner["consume_operation"](rec, None, {}, "owner", "eid", [], {"offer": {"state": "OPEN"}},
                                        path, before_dispatch=hook)
        checkpoint = json.loads(path.read_text())
        self.assertEqual(checkpoint["state"], "NATIVE_OPERATION_NOT_COMPLETED")
        self.assertEqual(checkpoint["reason"], "PROGRAM_PREDECESSOR_ALREADY_CONSUMED")
        self.assertFalse(checkpoint["effect_authority"])

    def test_exit_carries_program_for_successor(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        path = Path(tmp.name) / "receipt.json"
        receipt = {"state": "LOCAL_PG17_NATIVE_OPERATION_COMPLETED", "execution_id": "local",
                   "head_sha": "b" * 40, "run_id": "r", "effect_authority": False,
                   "exit_gate": {"state": "TERMINAL_READBACK_VERIFIED", "execution_id": "local",
                                 "scope": "LOCAL_PINNED_OPERATION_ONLY", "terminal_response_allowed": False,
                                 "effect_authority": False, "parent_completion_attested": False,
                                 "next_action": "RECOVER_CANONICAL_PARENT_CONTRACT",
                                 "open_dispatches": 0, "lease_held": False, "contracts_consumed": 1}}
        path.write_text(runner["compact"](receipt) + "\n", encoding="utf-8")
        rows = []

        def gh(p, *args):
            if p == "repos/fixture/repo":
                return {"owner": {"id": 7}}
            if p == "repos/fixture/repo/issues/2":
                return {"number": 2, "state": "open", "user": {"id": 7}}
            row = {"id": 50, "body": args[-1][5:], "user": {"login": "github-actions[bot]"}}
            rows.append(row)
            return row
        rec = SimpleNamespace(repo="fixture/repo", branch="b", pr_number=1, issue=2, head="b" * 40,
                              run="r", head_current=lambda: True, comments=lambda: list(rows), gh=gh)
        mandate = {"repository": "fixture/repo", "branch": "b", "pr_number": 1, "tracking_issue": 2,
                   "scope": "PUBLIC_SOURCE_SANDBOX_NON_EFFECT", "mandate_sha256": "a" * 64}
        program = {"program_sha256": identity(), "plan_path": "plan.json", "plan_ref": REF,
                   "plan_sha256": PLAN_SHA, "stage_id": "S0", "admission_comment_id": None,
                   "closes_stage": True}
        h = runner["publish_exit_continuation"](rec, receipt, path, mandate, program)
        self.assertEqual(h["material"]["program"]["stage_id"], "S0")
        self.assertTrue(h["material"]["program"]["stage_closed"])
        # The successor can consume exactly this delivery.
        gh2 = FakeGitHub()
        gh2.rows = [dict(rows[0], issue_url="https://api.github.com/repos/fixture/repo/issues/2")]
        out = pc["admit_program_stage"](gh2.receiver, config(
            "S1", [{"exit_comment_id": 50, "receipt_sha256": h["material"]["receipt_sha256"]}]))
        self.assertEqual(out["predecessors"][0]["exit_comment_id"], 50)


class TrainQueueReadback(unittest.TestCase):
    def test_exact_owner_target_and_no_effect_authority(self):
        repo="fixture/repo"
        sha="a"*40
        pr={"number":11,"author_association":"OWNER","body":"<!-- LF_TRAIN_QUEUE_PREFLIGHT -->",
            "head":{"repo":{"full_name":repo},"sha":sha},"base":{"repo":{"full_name":repo}}}
        ev={"repository":{"full_name":repo},"pull_request":pr}
        calls=[]
        def preflight(*args):
            calls.append(args)
            return {"decision":"WAIT_TRAIN","merge_allowed":False,"runs":[{"run_id":123}]}
        f=pc["governed_train_queue_readback"]
        self.assertIsNone(f({"pull_request":{}},sha,preflight))
        self.assertEqual(f(ev,"b"*40,preflight)["decision"],"BLOCK_TARGET_NOT_CURRENT")
        self.assertEqual(calls,[])
        r=f(ev,sha,preflight)
        self.assertEqual(calls,[(repo,11,sha)])
        self.assertEqual(r["decision"],"WAIT_TRAIN")
        self.assertFalse(r["merge_allowed"])
        self.assertFalse(r["effect_authority"])


if __name__ == "__main__":
    unittest.main()
