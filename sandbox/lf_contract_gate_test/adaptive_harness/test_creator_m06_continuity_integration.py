"""M06: Harness continuity, recovery, context and learning integrated without duplicate engines."""
from __future__ import annotations

import ast
import copy
import hashlib
import json
import runpy
import sys
import unittest
from pathlib import Path
from types import SimpleNamespace

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE / "construction_contracts"))
import continuity_integration as ci  # noqa: E402

REPO = HERE.parents[2]
PROGRAM = HERE.parent / "profile_creator_development"
MANIFEST = json.loads((PROGRAM / "creator_harness_integration.candidate.v1.json").read_text(encoding="utf-8"))
READBACK = json.loads((PROGRAM / "creator_resume_readback.v1.json").read_text(encoding="utf-8"))
EKB = json.loads((PROGRAM / "creator_ekb_candidates.v1.json").read_text(encoding="utf-8"))
RUNNER = runpy.run_path(str(HERE / "native_operational_pg17" / "runner.py"))
sys.path.insert(0, str(HERE.parent / "transversal_assets" / "capability_selector"))
sys.path.insert(0, str(HERE.parent / "transversal_assets" / "sandbox_construction"))
from native_evaluation_consumer import bounded_recovery_settings  # noqa: E402

PROGRAM_NEW_PATHS = {
    "sandbox/lf_contract_gate_test/adaptive_harness/construction_contracts/contract_method.py",
    "sandbox/lf_contract_gate_test/adaptive_harness/construction_contracts/contract_adaptation.py",
    "sandbox/lf_contract_gate_test/adaptive_harness/construction_contracts/preservation_inventory.py",
    "sandbox/lf_contract_gate_test/adaptive_harness/construction_contracts/judge_consumer.py",
    "sandbox/lf_contract_gate_test/adaptive_harness/construction_contracts/continuity_integration.py",
}


CHAIN = json.loads((PROGRAM / "creator_stage_chain_readback.v1.json").read_text(encoding="utf-8"))
sys.path.insert(0, str(HERE / "native_operational_pg17"))
import program_continuity as pc  # noqa: E402
from native_evaluation_consumer import prepare_learning  # noqa: E402
import test_creator_m05_judges_as_consumers as m05  # noqa: E402

THIS = ast.parse(Path(__file__).read_text(encoding="utf-8"))


def exists(ref):
    return bool(ref.get("path")) and ci.symbol_exists(REPO, ref["path"], ref.get("symbol", ""))


def trace_verified(trace):
    """READBACK: the stored engine records hash to the declared digest. CALLED_IN_TEST: the
    named test exists here and its own body invokes or hands over the engine symbol."""
    if trace.get("kind") == "READBACK":
        path = REPO / trace.get("path", "")
        return path.is_file() and hashlib.sha256(path.read_bytes()).hexdigest() == trace.get("sha256")
    if trace.get("kind") == "CALLED_IN_TEST":
        cls, _, name = trace.get("test", "").partition(".")
        for node in THIS.body:
            if isinstance(node, ast.ClassDef) and node.name == cls:
                for fn in node.body:
                    if isinstance(fn, ast.FunctionDef) and fn.name == name:
                        sym = trace.get("calls")
                        return any((isinstance(n, ast.Name) and n.id == sym)
                                   or (isinstance(n, ast.Attribute) and n.attr == sym)
                                   or (isinstance(n, ast.Constant) and n.value == sym)
                                   for n in ast.walk(fn))
    return False


def read_revision(rev):
    pr = READBACK["pinned_revision"]
    return pr if rev == pr["revision_sha256"] else None


def validate(m):
    return ci.validate_manifest(m, exists, PROGRAM_NEW_PATHS, trace_verified)


class IntegrationManifest(unittest.TestCase):
    def test_every_concern_has_one_existing_engine(self):
        self.assertEqual(validate(MANIFEST), [])
        for b in MANIFEST["bindings"]:
            if "budget" in b:
                self.assertTrue(exists(b["budget"]))

    def test_duplicate_missing_and_new_engine_rejected(self):
        m = copy.deepcopy(MANIFEST)
        m["bindings"].append(dict(m["bindings"][2]))
        self.assertIn("DUPLICATE_ENGINE:BOUNDED_RECOVERY_D07", validate(m))
        m = copy.deepcopy(MANIFEST)
        m["bindings"][2]["engine"] = {"kind": "REPO_SYMBOL", "symbol": "repair_state",
                                      "path": "sandbox/lf_contract_gate_test/adaptive_harness/construction_contracts/continuity_integration.py"}
        self.assertIn("NEW_ENGINE_FOR_EXISTING_CONCERN:BOUNDED_RECOVERY_D07", validate(m))
        m = copy.deepcopy(MANIFEST)
        m["bindings"][1]["engine"]["symbol"] = "invented_engine"
        self.assertIn("ENGINE_MISSING:STAGE_CONTINUITY", validate(m))
        m = copy.deepcopy(MANIFEST)
        m["bindings"] = m["bindings"][:-1]
        self.assertIn("CONCERN_UNBOUND:LEARNING_EKB", validate(m))
        m = copy.deepcopy(MANIFEST)
        m["bindings"][0]["consumers"] = []
        self.assertIn("CONSUMER_UNWIRED:RESUME_PINNED_OPERATION", validate(m))

    def test_consumption_must_be_proven(self):
        for change in ({"test": "BoundedRepairThroughD07.test_owner_policy_can_only_lower_the_budget",
                        "calls": "consolidate_recovery_archives"},  # this test does not call the engine directly
                       {"test": "Invented.test"}):
            m = copy.deepcopy(MANIFEST)
            m["bindings"][2]["consumption_traces"][0].update(change)
            self.assertIn("CONSUMPTION_UNPROVEN:BOUNDED_RECOVERY_D07", validate(m))
        m = copy.deepcopy(MANIFEST)
        m["bindings"][1]["consumption_traces"][0]["sha256"] = "f" * 64
        self.assertIn("CONSUMPTION_UNPROVEN:STAGE_CONTINUITY", validate(m))
        m = copy.deepcopy(MANIFEST)
        m["bindings"][3]["consumption_traces"] = []
        self.assertIn("CONSUMPTION_UNPROVEN:EVALUATION_CONSUMPTION", validate(m))


class ResumePinnedOperation(unittest.TestCase):
    def test_live_execution_resumes_at_its_pinned_cursor(self):
        r = ci.resume_point(READBACK, read_revision)
        self.assertEqual(r["state"], "RESUME_CANDIDATE")  # projection readback: not actionable
        self.assertFalse(r["content_verified"])
        self.assertEqual(r["resume_step"], "compatibility")
        self.assertEqual(r["resume_kind"], "FIRST_RUN")
        self.assertEqual(len(r["skip"]), 26)  # 26 clean steps are kept, not rerun
        self.assertEqual(r["revision_sha256"], READBACK["pin"]["revision_sha256"])
        self.assertTrue(r["current_revision_differs"])  # the current revision moved; the pin governs

    def test_retry_point_is_the_non_clean_step(self):
        rb = copy.deepcopy(READBACK)
        rb["recorded"].append({"step_id": "compatibility", "step_order": 18, "status": "STEP_RETURN",
                               "execution_id": READBACK["execution_id"]})
        r = ci.resume_point(rb, read_revision)
        self.assertEqual((r["resume_step"], r["resume_kind"]), ("compatibility", "RETRY"))
        self.assertNotIn("compatibility", r["skip"])

    def test_cursor_must_match_the_pinned_revision(self):
        self.assertEqual(ci.resume_point(dict(READBACK, pin={}), read_revision)["errors"], ["PIN_MISSING"])
        foreign_pin = dict(READBACK, pin=dict(READBACK["pin"], execution_id="EXEC-OTHER"))
        self.assertEqual(ci.resume_point(foreign_pin, read_revision)["errors"], ["PIN_MISSING"])
        other = dict(READBACK, pin=dict(READBACK["pin"], revision_sha256=READBACK["current_revision_sha256"]))
        self.assertEqual(ci.resume_point(other, read_revision)["errors"], ["PINNED_REVISION_UNREADABLE"])
        lying = lambda rev: dict(READBACK["pinned_revision"], revision_sha256="f" * 64)
        self.assertEqual(ci.resume_point(READBACK, lying)["errors"], ["PINNED_REVISION_UNREADABLE"])
        unchecked = lambda rev: dict(READBACK["pinned_revision"], content_matches_revision=None)
        self.assertEqual(ci.resume_point(READBACK, unchecked)["errors"], ["PINNED_REVISION_UNREADABLE"])

    def test_altered_steps_under_the_same_digest_are_refused(self):
        def altered(rev):
            out = copy.deepcopy(READBACK["pinned_revision"])
            out["steps"] = [s for s in out["steps"] if s["step_id"] != "compatibility"]  # skip a step silently
            return out
        self.assertEqual(ci.resume_point(READBACK, altered)["errors"], ["PINNED_REVISION_UNREADABLE"])

    def test_full_payload_is_hashed_against_the_pin(self):
        payload = json.dumps({"steps": READBACK["pinned_revision"]["steps"]})
        rb = dict(READBACK, pin=dict(READBACK["pin"], revision_sha256=hashlib.sha256(payload.encode()).hexdigest()))
        r = ci.resume_point(rb, lambda rev: {"payload_text": payload})
        self.assertEqual((r["state"], r["resume_step"], r["content_verified"]), ("RESUME", "compatibility", True))
        tampered = payload.replace('"compatibility"', '"rubric_x"')
        self.assertEqual(ci.resume_point(rb, lambda rev: {"payload_text": tampered})["errors"], ["PINNED_REVISION_UNREADABLE"])
        rb = copy.deepcopy(READBACK)
        rb["recorded"].append({"step_id": "invented", "step_order": 99, "status": "STEP_CLEAN_PASS",
                               "execution_id": READBACK["execution_id"]})
        self.assertEqual(ci.resume_point(rb, read_revision)["errors"], ["CURSOR_FOREIGN_STEP:invented"])
        rb = copy.deepcopy(READBACK)
        rb["recorded"].append({"step_id": "compatibility", "step_order": 18, "status": "STEP_CLEAN_PASS",
                               "execution_id": "EXEC-OTHER", "evidence_sha256": "a" * 64})
        self.assertEqual(ci.resume_point(rb, read_revision)["errors"], ["CURSOR_FOREIGN_EXECUTION:compatibility"])
        rb = copy.deepcopy(READBACK)
        rb["recorded"][3]["step_order"] = 40
        self.assertEqual(ci.resume_point(rb, read_revision)["errors"], ["CURSOR_ORDER_MISMATCH:repo_matrix_read"])
        rb = copy.deepcopy(READBACK)
        rb["recorded"].append(dict(rb["recorded"][0]))
        self.assertEqual(ci.resume_point(rb, read_revision)["errors"], ["CURSOR_DUPLICATE_STEP:init_execution"])
        rb = copy.deepcopy(READBACK)
        rb["recorded"][5].pop("evidence_sha256")
        self.assertEqual(ci.resume_point(rb, read_revision)["errors"], ["CURSOR_EVIDENCE_UNBOUND:repo_inventory_full"])

    def test_complete_when_every_pinned_step_is_clean(self):
        rb = copy.deepcopy(READBACK)
        rb["recorded"] = [{"step_id": s["step_id"], "step_order": s["step_order"], "status": "STEP_CLEAN_PASS",
                           "execution_id": READBACK["execution_id"], "evidence_sha256": "a" * 64}
                          for s in READBACK["pinned_revision"]["steps"]]
        self.assertEqual(ci.resume_point(rb, read_revision)["state"], "COMPLETE_CANDIDATE")


def archive(n, used, prior=None, mandate="M"):
    proof = {"prior_archive_digest": prior["archive_digest"] if prior else None, "mandate": mandate,
             "attempts_used": used,
             "ledger_readback": {"inherited_attempts_used": prior["proof"]["attempts_used"] if prior else 0,
                                 "attempts_used": used - (prior["proof"]["attempts_used"] if prior else 0)}}
    return {"archive_digest": f"a{n}", "run_id": 100 + n, "proof": proof}


SOURCE = (HERE / "native_operational_pg17" / "runner.py").read_text(encoding="utf-8")
TRACE_TESTS = runpy.run_path(str(HERE / "native_operational_pg17" / "test_terminal_readback.py"))


def pre_admission_log():
    """A terminal log in the exact shape the existing verifier accepts (chained archive rejection)."""
    case = TRACE_TESTS["NativePreAdmissionProof"]("test_chained_archive_rejection_is_pre_admission")
    case.setUp()
    return case.chained_trace()


HEAD_SHA = __import__("subprocess").run(["git", "-C", str(REPO), "rev-parse", "HEAD"], capture_output=True,
                                        text=True).stdout.strip()
JOB_LOGS = {}  # transport keyed by job id: the only way the verifier obtains a log
RUNNER["verified_native_bootstrap_failure"].__globals__["terminal_actions_job_log"] = (
    lambda receiver, job: JOB_LOGS.get(job["id"]))
FIXTURE_RECEIVER = SimpleNamespace(repo="fixture/repo", pr_number=17)
VERIFY_EXCLUDED = lambda run, job: RUNNER["verified_native_bootstrap_failure"](FIXTURE_RECEIVER, run, job)  # noqa: E731
FAILED_STEP = "Actual main and active issue polling with real local dispatch claim"


def failed_run(run_id, job_id, log):
    JOB_LOGS[job_id] = log.encode()
    run = {"id": run_id, "run_attempt": 1, "head_sha": HEAD_SHA, "status": "completed", "conclusion": "failure"}
    job = {"id": job_id, "run_id": run_id, "run_attempt": 1, "head_sha": HEAD_SHA, "status": "completed", "conclusion": "failure",
           "steps": [{"name": FAILED_STEP, "conclusion": "failure"}]}
    return {"run": run, "job": job}


class BoundedRepairThroughD07(unittest.TestCase):
    def state(self, archives, policy=None, prior_runs=None, excluded=()):
        runs = [a["run_id"] for a in archives] if prior_runs is None else prior_runs
        return ci.repair_state(archives, runs, list(excluded), policy, RUNNER["consolidate_recovery_archives"],
                               bounded_recovery_settings, VERIFY_EXCLUDED)

    def test_budget_is_cumulative_and_bounded(self):
        a1 = archive(1, 1)
        a2 = archive(2, 2, a1)
        self.assertEqual(ci.repair_state([a1, a2], [101, 102], [], None, RUNNER["consolidate_recovery_archives"],
                                         bounded_recovery_settings, VERIFY_EXCLUDED),
                         {"state": "REPAIR_ALLOWED", "errors": [], "attempts_used": 2, "remaining": 1})
        a3 = archive(3, 3, a2)
        self.assertEqual(self.state([a1, a2, a3])["state"], "BUDGET_EXHAUSTED")
        self.assertEqual(self.state([], prior_runs=[])["remaining"], 3)

    def test_history_must_be_complete_before_the_budget_is_read(self):
        a1 = archive(1, 1)
        a2 = archive(2, 2, a1)
        unattested = ci.repair_state([], None, [], None, RUNNER["consolidate_recovery_archives"],
                                     bounded_recovery_settings, VERIFY_EXCLUDED)
        self.assertEqual(unattested["errors"], ["HISTORY_UNATTESTED"])
        self.assertEqual(self.state([], prior_runs=[101, 102])["errors"], ["HISTORY_INCOMPLETE:101", "HISTORY_INCOMPLETE:102"])
        self.assertEqual(self.state([a1], prior_runs=[101, 102])["errors"], ["HISTORY_INCOMPLETE:102"])
        self.assertEqual(self.state([a1, a2], prior_runs=[102])["errors"], ["HISTORY_FOREIGN_ARCHIVE:101"])

    def test_exclusion_needs_the_existing_pre_admission_proof(self):
        a1 = archive(1, 1)
        proven = failed_run(102, 9102, pre_admission_log())
        self.assertEqual(self.state([a1], prior_runs=[101, 102], excluded=[proven])["state"], "REPAIR_ALLOWED")
        for field in ("run_id", "head_sha", "run_attempt"):
            mismatched = copy.deepcopy(proven)
            mismatched["job"][field] = {"run_id": 103, "head_sha": "0" * 40, "run_attempt": 2}[field]
            with self.subTest(field=field):
                self.assertIn("EXCLUSION_UNPROVEN:102",
                              self.state([a1], prior_runs=[101, 102], excluded=[mismatched])["errors"])
        self.assertEqual(self.state([a1], prior_runs=[101, 102], excluded=[{"run": {"id": 102}}])["errors"],
                         ["EXCLUSION_UNPROVEN:102", "HISTORY_INCOMPLETE:102"])
        admitted = failed_run(103, 9103, pre_admission_log() + "NATIVE_PG17_ADMISSION_OPEN={}")
        self.assertIn("EXCLUSION_UNPROVEN:103", self.state([a1], prior_runs=[101, 103], excluded=[admitted])["errors"])
        # A valid log of another run cannot be borrowed: the verifier reads the log of this run's own job.
        borrowed = failed_run(104, 9104, "Error: admitted run, no pre-admission proof")
        borrowed["job"] = dict(proven["job"])
        self.assertIn("EXCLUSION_UNPROVEN:104", self.state([a1], prior_runs=[101, 104], excluded=[borrowed])["errors"])
        own_job_valid_log = failed_run(105, 9105, "Error: admitted run, no pre-admission proof")
        self.assertIn("EXCLUSION_UNPROVEN:105",
                      self.state([a1], prior_runs=[101, 105], excluded=[own_job_valid_log])["errors"])
        # Excluding every prior run without proof cannot reopen the initial budget.
        self.assertEqual(self.state([], prior_runs=[101, 102], excluded=[{"run": {"id": 101}}, {"run": {"id": 102}}])["state"],
                         "BLOCKED")

    def test_budget_cannot_be_reset_or_exceeded(self):
        a1 = archive(1, 1)
        reset = archive(2, 0, None)  # a new chain that forgets the prior archive
        self.assertEqual(self.state([a1, reset])["state"], "BLOCKED")
        self.assertEqual(self.state([a1, archive(2, 2, a1, mandate="OTHER")])["state"], "BLOCKED")
        a2 = archive(2, 2, a1)
        a3 = archive(3, 3, a2)
        self.assertEqual(self.state([a1, a2, a3, archive(4, 4, a3)])["state"], "BLOCKED")

    def test_owner_policy_can_only_lower_the_budget(self):
        policy = {"modules": {"recorder": {"recovery": {"enabled": True, "max_attempts": 1}}}}
        self.assertEqual(self.state([archive(1, 1)], policy)["state"], "BUDGET_EXHAUSTED")


class StageContinuity(unittest.TestCase):
    def admissions(self, comments):
        out = []
        for c in comments:
            if c["user"]["login"] == pc.BOT and c["body"].startswith(pc.ADMISSION_PREFIX):
                out.append((c, json.loads(c["body"][len(pc.ADMISSION_PREFIX):])))
        return sorted(out, key=lambda x: x[0]["id"])

    def test_existing_ownership_engine_links_every_stage(self):
        comments = CHAIN["comments"]
        for c in comments:
            self.assertEqual(hashlib.sha256(c["body"].encode()).hexdigest(), c["body_sha256"])
        exits = {c["id"]: json.loads(c["body"][len(pc.EXIT_PREFIX):]) for c in comments
                 if c["body"].startswith(pc.EXIT_PREFIX)}
        adm = self.admissions(comments)
        owners = pc._owners(adm)
        stages = []
        for c, material in adm:
            (pred,) = material["predecessor_exit_comment_ids"]
            self.assertIs(owners[f"exit:{pred}"], c)  # each admission owns the exit it consumed
            stages.append((exits[pred]["program"]["stage_id"], material["stage_id"]))
            self.assertTrue(exits[pred]["program"]["stage_closed"])
        self.assertEqual(stages, [("M00", "M01"), ("M01", "M02"), ("M02", "M03"), ("M03", "M04"),
                                  ("M04", "M05"), ("M05", "M06")])

    def test_a_second_consumer_cannot_fork_the_chain(self):
        adm = self.admissions(CHAIN["comments"])
        first, material = adm[1]
        fork = ({"id": 9_999_999_999, "user": {"login": pc.BOT}}, dict(material))
        owners = pc._owners(adm + [fork])
        self.assertIs(owners[f"exit:{material['predecessor_exit_comment_ids'][0]}"], first)
        self.assertNotIn(fork[0], owners.values())


class EvaluationConsumption(unittest.TestCase):
    def test_judge_consumer_runs_on_a_creator_step(self):
        out = m05.jc.evaluate(m05.evidence(), dict(m05.context(), judge_sha256=m05.jc.digest(m05.JUDGE)),
                              [m05.authority()[0]], lambda ref: m05.authority()[1], m05.STEP, m05.JUDGE)
        self.assertEqual(out["verdict"], "PASS")
        forged = m05.evidence(execution_id="EXEC-OTHER")
        out = m05.jc.evaluate(forged, dict(m05.context(), judge_sha256=m05.jc.digest(m05.JUDGE)),
                              [m05.authority()[0]], lambda ref: m05.authority()[1], m05.STEP, m05.JUDGE)
        self.assertEqual(out["errors"], ["FOREIGN_EVIDENCE"])  # enforcement holds when integrated


class LearningDisposition(unittest.TestCase):
    FAILURES = [{"code": c} for c in ("STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE", "ARTIFACT_CARRIER_SCOPE_UNATTESTED",
                                      "NATIVE_ISSUE_EVENT_BINDING_INVALID", "NATIVE_PASS_MISSED_REAL_BLOCKERS")]

    def test_every_material_failure_has_a_disposition(self):
        out = ci.ekb_disposition(self.FAILURES, [], EKB["candidates"])
        self.assertEqual(out["errors"], [])
        self.assertEqual({d["disposition"] for d in out["dispositions"]}, {"PENDING_TRAIN"})

    def test_existing_learning_engine_prepares_each_candidate(self):
        for cand in EKB["candidates"]:
            task = prepare_learning({"state": "JUDGMENT_CONSISTENT", "verdict": "FAIL", "code": cand["failure_codes"][0]},
                                    cand["evidence"])
            self.assertEqual(task["phase"], "PROPOSE_GOVERNED_LEARNING")
            self.assertEqual(task["response_shape"]["status"], "CANDIDATE_ONLY")
            self.assertEqual(task["input"]["evidence_ref"], cand["evidence"])
            self.assertFalse(task["effect_authority"])
        with self.assertRaises(Exception):
            prepare_learning({"state": "JUDGMENT_CONSISTENT", "verdict": "PASS"}, "ref")  # no learning from a PASS

    def test_existing_row_wins_and_missing_is_reported(self):
        rows = [{"codigo": "X-1", "patron": "... STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE ..."}]
        out = ci.ekb_disposition(self.FAILURES[:1], rows, [])
        self.assertEqual(out["dispositions"][0]["disposition"], "PRESENT")
        out = ci.ekb_disposition([{"code": "UNSEEN_CODE"}], [], EKB["candidates"])
        self.assertEqual(out["errors"], ["EKB_DISPOSITION_MISSING:UNSEEN_CODE"])
        written = copy.deepcopy(EKB["candidates"])
        written[0]["written"] = True  # claims a write that readback does not show
        self.assertIn("EKB_DISPOSITION_MISSING:STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE",
                      ci.ekb_disposition(self.FAILURES[:1], [], written)["errors"])


class StageDocument(unittest.TestCase):
    def test_document_carries_plan_acceptance(self):
        plan = json.loads((PROGRAM / "plan.v1.json").read_text(encoding="utf-8"))
        stage = next(s for s in plan["stages"] if s["id"] == "M06")
        doc = (REPO / "docs/lf_creator_m06_continuity_integration.md").read_text(encoding="utf-8")
        for item in stage["acceptance"]:
            self.assertIn(item, doc)


if __name__ == "__main__":
    unittest.main()
