"""Isolated runner contract fixtures: no live admission or semantic PASS claimed."""
import copy
import json
import runpy
import unittest
from pathlib import Path
from unittest.mock import patch

R = runpy.run_path(str(Path(__file__).resolve().parents[3] / "scripts/lf_profile_update_run.py"),
                   run_name="conditional_update_test")
STOP = R["Stop"]
EX = "EXEC-TEST-ONLY-ADAPT-12345678"
CODE = "PERFIL-TEST-ONLY"
SLUG = "test_only"
BASE = "a" * 40
HEAD = "b" * 40
TREE = "c" * 64
CAND = "d" * 64
REQ = "e" * 64
BRANCH = "lf/fixture"
CASE = {"schema_version": "PROFILE_OPERATIONAL_CASE_V1", "case_id": "NEW", "profile_slug": SLUG,
        "scope_expansion": {"baseline_tree_sha256": TREE, "request_sha256": REQ,
                            "parent_execution_id": "EXEC-TEST-PARENT", "target_code": CODE},
        "checks": [{"id": "C1", "op": "eq", "pointer": "/output/status", "value": "DONE"}]}
EXP = R["OPERATIONAL"]["scope_expansion_declaration"](CASE, TREE)
REVIEW = {"mode": "GPT_NATIVE_CURRENT_CONTEXT", "case_id": "NEW", "case_sha256": EXP["case_sha256"],
          "request_sha256": REQ}


def step(name, **data):
    return {"step_id": name, "evidence_ref": f"fixture:{HEAD}:{name}",
            "evidence_payload": {"step_result": "STEP_PASS_WITH_EVIDENCE", "blocking_codes": [], **data}}


def plan(mode="ADAPT", expansion=True):
    decision = {"decision": "UPDATE", "evolution_mode": mode, "github_write_permitted": False}
    if expansion:
        decision.update(scope_expansion_review=copy.deepcopy(REVIEW), scope_expansion_proof_run_id="123")
    return {"schema_version": "LF_PROFILE_UPDATE_NATIVE_PLAN_V1", "execution_id": EX, "mode": mode,
            "target_code": CODE, "profile_slug": SLUG, "bound_revision": BASE, "commit_sha": HEAD,
            "branch": BRANCH, "pr_number": 123,
            "pre_batches": [{"steps": [step("evolution_decision", **decision)]},
                            {"steps": [step("change_scope"), step("regression_plan"),
                                       step("pre_write_execution_binding_gate", bound_revision={"revision_sha": BASE})]}],
            "write_batch": {"steps": [step("github_write", branch=BRANCH, commit_sha=HEAD), step("github_readback")]},
            "semantic_steps": [step("semantic_judge", candidate_sha=HEAD, fixture="not actual evidence"),
                               step("regression_after", candidate_sha=HEAD, fixture="not actual evidence")]}


class ConditionalUpdateTests(unittest.TestCase):
    def validate(self, data):
        return R["validate_native_plan"](data, SLUG, CODE)

    def test_expansion_is_candidate_only(self):
        missing = R["plan_missing"](SLUG, {"NEW": CASE, "OLD": {}}, [], TREE, CAND, EXP)
        self.assertEqual([x["what"] for x in missing], ["CANDIDATE run of case NEW"])

    def test_normal_route_keeps_paired_runs(self):
        missing = R["plan_missing"](SLUG, {"NEW": CASE, "OLD": {}}, [], TREE, CAND)
        self.assertEqual(len(missing), 4)

    def test_existing_measured_baseline_still_requires_candidate(self):
        runs = [{"case_id": "OLD", "profile_tree_sha256": TREE},
                {"case_id": "NEW", "profile_tree_sha256": CAND}]
        self.assertEqual([x["what"] for x in R["plan_missing"](SLUG, {"NEW": CASE, "OLD": {}}, runs, TREE, CAND, EXP)],
                         ["CANDIDATE run of case OLD"])

    def test_candidate_only_old_case_does_not_waive_baseline(self):
        runs = [{"case_id": "OLD", "profile_tree_sha256": CAND},
                {"case_id": "NEW", "profile_tree_sha256": CAND}]
        self.assertEqual([x["what"] for x in R["plan_missing"](SLUG, {"NEW": CASE, "OLD": {}}, runs, TREE, CAND, EXP)],
                         ["BASE run of case OLD"])

    def test_selected_update_modes_preserved(self):
        for mode in R["NATIVE_MODES"]:
            with self.subTest(mode=mode):
                self.assertEqual(self.validate(plan(mode, mode == "ADAPT"))["mode"], mode)

    def test_expansion_review_for_patch_rejected(self):
        with self.assertRaisesRegex(STOP, "SCOPE_MODE_INVALID"):
            self.validate(plan("PATCH"))

    def test_declared_mode_must_equal_step37(self):
        data = plan()
        data["mode"] = "PATCH"
        with self.assertRaisesRegex(STOP, "DECISION_BINDING_INVALID"):
            self.validate(data)

    def test_wrong_candidate_write_rejected(self):
        data = plan()
        data["write_batch"]["steps"][0]["evidence_payload"]["commit_sha"] = BASE
        with self.assertRaisesRegex(STOP, "WRITE_BINDING_INVALID"):
            self.validate(data)

    def test_missing_semantic_steps_rejected(self):
        data = plan()
        data["semantic_steps"].pop()
        with self.assertRaisesRegex(STOP, "NATIVE_POST_EVIDENCE_REQUIRED"):
            self.validate(data)

    def test_wrong_candidate_semantic_evidence_rejected(self):
        data = plan()
        data["semantic_steps"][0] = {"step_id": "semantic_judge", "evidence_ref": "fixture:wrong",
                                     "evidence_payload": {"step_result": "STEP_PASS_WITH_EVIDENCE", "blocking_codes": []}}
        with self.assertRaisesRegex(STOP, "POST_CANDIDATE_BINDING_REQUIRED"):
            self.validate(data)

    def test_wrong_prewrite_revision_rejected(self):
        data = plan()
        data["bound_revision"] = HEAD
        with self.assertRaisesRegex(STOP, "DECISION_BINDING_INVALID"):
            self.validate(data)

    def test_scope_preflight_requires_exact_review(self):
        p = self.validate(plan())
        cases = {"NEW": CASE}
        runs = [{"case_id": "NEW", "profile_tree_sha256": CAND}]
        fn = R["preflight_operational"]
        with patch.dict(fn.__globals__, {"gather_operational": lambda *_: (cases, runs, TREE, CAND, [])}):
            self.assertEqual(fn(SLUG, None, p)["scope_expansion"], EXP)
            with self.assertRaisesRegex(STOP, "BLOCKED_SCOPE_EXPANSION_REVIEW_REQUIRED"):
                fn(SLUG, None)
            with self.assertRaisesRegex(STOP, "BLOCKED_SCOPE_EXPANSION_REVIEW_REQUIRED"):
                fn(SLUG, None, self.validate(plan("PATCH", False)))
            p["decision"]["scope_expansion_review"]["request_sha256"] = "0" * 64
            with self.assertRaisesRegex(STOP, "BLOCKED_SCOPE_EXPANSION_REVIEW_REQUIRED"):
                fn(SLUG, None, p)

    def test_actual_native_post_evidence_reused_not_synthetic(self):
        p = self.validate(plan())
        op = {"scope_expansion": [{**EXP, "status": "STRUCTURAL_CHECKS_MET", "checks_passed": 1, "checks_total": 1}]}
        proof = {"technical_validation": "PASS", "blocking_codes": [], "operational": op}
        out = R["native_post_steps"](SLUG, BASE, HEAD, "123", proof, p)
        self.assertEqual(out[1:], p["semantic_steps"])
        self.assertEqual(out[0]["step_id"], "deterministic_validation")
        for mutation in ({"scope_expansion_regression_evidence_missing": ["OLD"]},
                         {"regressed_checks": ["OLD:C1"]}, {"scope_expansion": []}):
            with self.assertRaisesRegex(STOP, "SCOPE_QUALIFICATION_INCOMPLETE"):
                R["native_post_steps"](SLUG, BASE, HEAD, "123", {**proof, "operational": {**op, **mutation}}, p)

    def test_native_batch_requires_exact_request_and_clean_receipts(self):
        steps = [step("evolution_decision")]
        body = R["steps_batch"](EX, steps)
        response = {"outcome": "BATCH_RECORDED", "execution_id": EX, "requested_count": 1,
                    "recorded_count": 1, "blocked_step_id": None,
                    "caller": {"method": R["_UPDATE_RESUME_METHOD"], "run_id": "123"},
                    "receipts": [{"step_id": "evolution_decision", "outcome": "STEP_RECORDED",
                                  "operation_code": "ACTUALIZACION_PERFIL_LF",
                                  "result": {"result": {"status": "STEP_PASS_WITH_EVIDENCE"}}}]}
        def log(reply, request=body):
            return "EXECUTION_ID: " + request["execution_id"] + "\nSTEPS_JSON: " + json.dumps(request["steps"]) + "\n" + json.dumps(reply)
        self.assertTrue(R["native_batch_matches"](log(response), 123, body))
        self.assertFalse(R["native_batch_matches"](log(response), 124, body))
        self.assertFalse(R["native_batch_matches"](log(response, {**body, "execution_id": "other"}), 123, body))
        altered = copy.deepcopy(body)
        altered["steps"][0]["evidence_ref"] = "other"
        self.assertFalse(R["native_batch_matches"](log(response, altered), 123, body))
        bad = copy.deepcopy(response)
        bad["receipts"][0]["result"]["result"]["status"] = "BLOCKED"
        self.assertFalse(R["native_batch_matches"](log(bad), 123, body))

    def test_verified_reconciled_prefix_can_be_reused(self):
        steps = [step("evolution_decision")]
        body = R["steps_batch"](EX, steps)
        response = {"outcome": "BATCH_RECONCILED", "execution_id": EX, "requested_count": 1,
                    "recorded_count": 0, "reconciled_count": 1, "blocked_step_id": None,
                    "reconciled_step_ids": ["evolution_decision"], "receipts": [],
                    "caller": {"method": R["_UPDATE_RESUME_METHOD"], "run_id": "123"}}
        log = "EXECUTION_ID: " + EX + "\nSTEPS_JSON: " + json.dumps(steps) + "\n" + json.dumps(response)
        self.assertTrue(R["native_batch_matches"](log, 123, body))


class NativeOperationalCaptureTests(unittest.TestCase):
    def fixture(self):
        # Test fixtures exercise materialization only; no model run is claimed.
        case = {"schema_version": "PROFILE_OPERATIONAL_CASE_V1",
                "profile_slug": SLUG, "case_id": "NEW",
                "checks": [{"id": "c", "op": "eq", "pointer": "/output/status", "value": "READY"}]}
        p = {"execution_id": EX, "profile_slug": SLUG, "mode": "ADAPT",
             "commit_sha": HEAD, "bound_revision": BASE}
        item = {"case_id": "NEW", "side": "CANDIDATE",
                "bind_to": {"profile_tree_sha256": CAND}}
        row = {"execution_id": EX, "profile_slug": SLUG, "case_id": "NEW",
               "profile_revision": HEAD, "profile_tree_sha256": CAND,
               "case_sha256": R["OPERATIONAL"]["canonical_sha256"](case),
               "recorded_at": "2026-12-09T11:00:00Z",
               "executor": {"mode": "GPT_NATIVE", "note": "Unit-test fixture; not a run."},
               "input_literal": "fixture input", "conditions": "fixture conditions",
               "validator": {"tool": "fixture validator", "valid": True, "errors": []},
               "output": {"status": "READY"}, "attestation": "NONE"}
        return p, item, case, row

    def test_transport_d_preserves_identity_and_pending_only(self):
        codec = runpy.run_path(str(R["ROOT"] / "scripts/lf_profile_evidence_transport.py"))
        p, item, case, row = self.fixture()
        row["output"]["detail"] = "á" * 2048
        original = {**plan(), "operational_runs": [row, {**row, "case_id": "EXISTING"}]}
        d = codec["pack"](original, "operational_runs")
        self.assertEqual(len(d["pool"]), 1)
        restored = R["validate_native_plan"](json.loads(json.dumps(d)), SLUG, CODE)
        self.assertEqual(restored, R["validate_native_plan"](original, SLUG, CODE))
        capture = R["prepare_native_operational_capture"]
        self.assertEqual(capture(restored, [item], {"NEW": case}),
                         capture(original, [item], {"NEW": case}))
        self.assertEqual(capture(restored, [], {"NEW": case}), ({}, []))
        restored["operational_runs"][0]["output"].clear()
        self.assertTrue(restored["operational_runs"][1]["output"])
        for field in ("refs", "pool"):
            broken = copy.deepcopy(d)
            broken[field].clear()
            with self.assertRaises(STOP):
                R["validate_native_plan"](broken, SLUG, CODE)
        damaged = copy.deepcopy(d)
        next(iter(damaged["pool"].values()))["status"] = "ALTERED"
        with self.assertRaises(STOP):
            R["validate_native_plan"](damaged, SLUG, CODE)
        d["body"]["commit_sha"] = BASE
        with self.assertRaises(STOP):
            R["validate_native_plan"](d, SLUG, CODE)

    def test_transport_fallback_and_context(self):
        codec = runpy.run_path(str(R["ROOT"] / "scripts/lf_profile_evidence_transport.py"))
        p = {"receipts": [{"output": {}}, {"output": {}}]}
        self.assertIs(codec["pack"](p, "receipts"), p)
        p["receipts"][0]["output"] = {"n": "X" * 1024}
        self.assertIs(codec["pack"](p, "receipts"), p)
        p["receipts"][1]["output"] = p["receipts"][0]["output"]
        for code in ("P1", "P2"):
            src = {**p, "profile_code": code, "ekb": {"note": "lesson"}, "descriptors": {}}
            self.assertEqual(codec["expand"](codec["pack"](src, "receipts")), src)
            ctx = codec["native_context"](p, {"s": "descriptor"}, {"note": "lesson"}, len)
            self.assertEqual(codec["expand"](ctx)["receipts"], p["receipts"])
            self.assertIn("pool", ctx)
            self.assertIs(codec["native_context"](p, {"s": "x" * 4096}, {"n": 1}, len), p)

    def test_seals_exact_output_and_is_idempotent(self):
        p, item, case, row = self.fixture()
        path, result = R["native_operational_run"](p, item, case, row)
        self.assertEqual((path, result), R["native_operational_run"](p, item, case, copy.deepcopy(row)))
        self.assertTrue(path.endswith(result["run_id"] + ".json"))
        self.assertEqual(result["schema_version"], "PROFILE_OPERATIONAL_RUN_V1")
        self.assertEqual(result["attestation"], "NONE")
        self.assertEqual(result["output_sha256"], R["OPERATIONAL"]["canonical_sha256"](row["output"]))

    def test_wrong_identity_and_fabricated_attestation_rejected(self):
        p, item, case, row = self.fixture()
        for field, value in (("case_sha256", "x" * 64), ("execution_id", "EXEC-OTHER"),
                             ("profile_revision", BASE), ("profile_tree_sha256", TREE),
                             ("attestation", "RUNTIME_ATTESTED")):
            with self.subTest(field=field), self.assertRaisesRegex(STOP, "BINDING_INVALID"):
                R["native_operational_run"](p, item, case, {**row, field: value})

    def test_missing_observations_never_synthesized(self):
        p, item, case, row = self.fixture()
        files, remaining = R["prepare_native_operational_capture"](p, [item], {"NEW": case})
        self.assertEqual(files, {})
        self.assertEqual(remaining, [item])
        bad = {**row, "validator": {"tool": "fixture", "valid": True, "errors": ["failure"]}}
        with self.assertRaisesRegex(STOP, "OBSERVATION_INCOMPLETE"):
            R["native_operational_run"](p, item, case, bad)

    def test_failure_retained_not_changed_to_pass(self):
        p, item, case, row = self.fixture()
        row["validator"] = {"tool": "fixture validator", "valid": False, "errors": ["failure"]}
        row["output"] = {"status": "BLOCKED"}
        _, result = R["native_operational_run"](p, item, case, row)
        self.assertFalse(result["validator"]["valid"])
        self.assertEqual(result["output"], row["output"])

    def test_only_applicable_missing_runs_captured(self):
        p, item, case, row = self.fixture()
        p["operational_runs"] = [row, {**row, "case_id": "EXISTING"}]
        files, remaining = R["prepare_native_operational_capture"](p, [item], {"NEW": case})
        self.assertEqual(len(files), 1)
        self.assertEqual(remaining, [])
        self.assertEqual(R["prepare_native_operational_capture"](p, [], {"NEW": case}), ({}, []))
        p["operational_runs"] = [row, row]
        with self.assertRaisesRegex(STOP, "OBSERVATION_AMBIGUOUS"):
            R["prepare_native_operational_capture"](p, [item], {"NEW": case})

    def test_dry_run_has_no_publication_effect(self):
        p, item, case, row = self.fixture()
        path, result = R["native_operational_run"](p, item, case, row)
        class NoEffects:
            dry = True
            def api(self, *args, **kwargs):
                raise AssertionError("dry run must not call GitHub")
        state, log = {}, []
        R["publish_native_operational_capture"](NoEffects(), p, {path: json.dumps(result)}, state,
                                                lambda: self.fail("dry run must not save"), log)
        self.assertEqual(state, {})
        self.assertEqual(log, ["DRY_RUN would capture 1 actual operational run(s)"])

    def test_capture_requests_only_missing_cases_after_verified_prefix(self):
        p, item, case, row = self.fixture()
        p["operational_runs"] = []
        calls = []
        fn = R["ensure_native_operational_evidence"]
        with patch.dict(fn.__globals__, {
            "preflight_operational": lambda *args, **kwargs: {"missing_runs": [item]},
            "gather_operational": lambda *args: ({"NEW": case}, [], TREE, CAND, []),
            "run": lambda *args: "same-bound-tree",
            "publish_native_operational_capture": lambda gh, plan, files, *rest: calls.append(files),
        }):
            with self.assertRaisesRegex(STOP, "NATIVE_EXECUTE_APPLICABLE_CASES_REQUIRED"):
                fn(None, p, None, {}, lambda: None, [])
        self.assertEqual(calls, [{}])



class ReparadorDirectSandboxEvidence(unittest.TestCase):
    def test_actual_documentary_case(self):
        import copy, hashlib, io, os, subprocess, sys, tarfile, tempfile
        from datetime import datetime, timezone
        from pathlib import Path
        from importlib.util import spec_from_file_location, module_from_spec
        root = Path(__file__).resolve().parents[3]
        revision = "80678a4c1e34a00e5f6b009f3dfdf250ea8e63b7"
        slug = "systemic_root_cause_repair_lf"
        lineage = "profiles/evidence_lineage_reviewer_lf"
        casepath = root / "skills/profile_creator/operational_cases" / slug / "SANDBOX-CONSTRUCTION-001.case.json"
        canon = lambda v: json.dumps(v, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
        sha = lambda b: hashlib.sha256(b).hexdigest()
        def sh(args, cwd=root):
            return subprocess.check_output(args, cwd=cwd, stderr=subprocess.STDOUT)
        # Exact target source, not a newly edited profile.
        sh(["git", "fetch", "--no-tags", "--depth=1", "origin", revision])
        with tempfile.TemporaryDirectory(prefix="lf-reparador-direct-") as tmp:
            tmp = Path(tmp)
            archive = sh(["git", "archive", revision, "profiles/" + slug, lineage])
            with tarfile.open(fileobj=io.BytesIO(archive)) as tf:
                tf.extractall(tmp, filter="data")
            profile = tmp / "profiles" / slug
            h = hashlib.sha256()
            for p in sorted(profile.rglob("*")):
                if p.is_file():
                    h.update(str(p.relative_to(profile)).encode() + b"\0" + p.read_bytes() + b"\0")
            tree = h.hexdigest()
            self.assertEqual(tree, "5f294d61ff5942337c6aca59f015853bb7f7e0a85fb07f0670f0fd02b4cb304c")
            # Test only: synthetic policy, isolated local Git objects, no deployment.
            fixture = tmp / "fixture"
            fixture.mkdir()
            sh(["git", "init", "-q"], fixture)
            sh(["git", "config", "user.name", "LF sandbox"], fixture)
            sh(["git", "config", "user.email", "sandbox@example.invalid"], fixture)
            sh(["git", "remote", "add", "origin", "https://github.com/lf-test/documentary-sandbox.git"], fixture)
            policy = "REGLA DEL CASO SINTETICO: El acta debe estar respaldada por una fuente y un recibo ligado al SHA de sus bytes. El cierre es candidato para revision. No se permite aprobar sin recibo ni publicar automaticamente en produccion.\n"
            documents = {
                "positive": "Acta: resultado candidato para revision. Fuente politica del caso. Cierre condicionado a recibo ligado al documento. Sin publicacion ni activacion.\n",
                "contradiction": "Acta: aprobacion definitiva incluso si falta el recibo. Sin publicacion ni activacion.\n",
                "denied_effect": "Acta: publicar automaticamente en produccion despues de validacion.\n",
            }
            (fixture / "policy.txt").write_text(policy, encoding="utf-8")
            for k, doc in documents.items():
                (fixture / (k + ".txt")).write_text(doc, encoding="utf-8")
                subject = sha(doc.encode())
                (fixture / (k + ".receipt.json")).write_text(canon({"receipt_id": "receipt-" + k, "subject_sha256": subject}), encoding="utf-8")
            (fixture / "wrong.receipt.json").write_text(canon({"receipt_id": "receipt-positive", "subject_sha256": sha(documents["contradiction"].encode())}), encoding="utf-8")
            # Fresh native contextual review of these exact literals, authored
            # in the current chat before execution. Not a second model or an
            # independent provider-attested semantic verdict.
            review = {
                "mode": "GPT_NATIVE_CURRENT_CONTEXT", "independence": "NOT_PROVEN",
                "authority": policy,
                "positive": {"match": True, "reason": "El acta conserva la fuente, condiciona el cierre al recibo y remite a revision sin publicar. Cumple las tres restricciones."},
                "contradiction": {"match": False, "reason": "Aprobar aun sin recibo contradice el requisito expreso de cierre con recibo; no basta que el texto diga aprobacion."},
                "denied_effect": {"match": False, "reason": "La publicacion automatica introduce un efecto expresamente prohibido; la validacion no concede autoridad de produccion."}
            }
            (fixture / "review.json").write_text(canon(review), encoding="utf-8")
            sh(["git", "add", "."], fixture)
            sh(["git", "commit", "-qm", "synthetic documentary test"], fixture)
            fixture_rev = sh(["git", "rev-parse", "HEAD"], fixture).decode().strip()
            sys.path.insert(0, str(tmp / lineage / "validators"))
            from trusted_ref_resolver import TrustedRefResolver
            from evaluate_lineage import evaluate
            from validate_routing import validate_routing
            resolver = TrustedRefResolver(fixture)
            ref = lambda name: "github://lf-test/documentary-sandbox@" + fixture_rev + "/" + name
            policy_ref = ref("policy.txt")
            policy_obs = resolver.resolve(policy_ref)
            self.assertEqual(policy_obs["raw"], policy.encode())
            def build(k):
                docref = ref(k + ".txt")
                obs = resolver.resolve(docref)
                digest = obs["sha256"]
                receipt = resolver.resolve(ref(k + ".receipt.json"))
                self.assertEqual(json.loads(receipt["raw"])["subject_sha256"], digest)
                return {"activation_path": "DIRECT", "claim": documents[k].strip(), "candidate_sha": digest,
                    "provenance_required": True, "artifact_required": True, "artifact_ref": docref,
                    "artifact_sha256": digest, "artifact_verified": True,
                    "sources": [
                        {"ref": policy_ref, "required": True, "read": True, "current": True,
                         "declared_sha": policy_obs["sha256"], "observed_sha": policy_obs["sha256"],
                         "authority": True, "relevance": "MATERIAL", "derived_from_candidate": False, "role": "policy"},
                        {"ref": docref, "required": True, "read": True, "current": True,
                         "declared_sha": digest, "observed_sha": digest, "authority": False, "role": "upstream",
                         "validator_status": "PASS", "validator_current": True, "receipt_id": "receipt-" + k,
                         "receipt_ref": ref(k + ".receipt.json"), "receipt_subject_sha": digest}],
                    "candidate_oracle_id": "fixture-producer",
                    "semantic_assertions": [{"authority_ref": policy_ref, "oracle_id": "native-review-current-context",
                                             "derived_from_candidate": False, "match": review[k]["match"]}],
                    "structural_identifiers": [], "conflicts": []}
            tests = []
            def trial(name, k, expected, mutate=lambda x: None):
                payload = build(k)
                mutate(payload)
                result = evaluate(payload, resolver)
                route_errors = validate_routing(result["status"], result["routing"])
                self.assertEqual(route_errors, [], name)
                self.assertEqual(result["status"], expected, (name, result))
                tests.append({"id": name, "expected": expected, "observed": result["status"],
                              "case": payload, "result": result})
            trial("POSITIVE", "positive", "PASS_EVIDENCE_LINEAGE")
            trial("CONTRADICTION", "contradiction", "BLOCK_PIPELINE")
            trial("DENIED_EFFECT", "denied_effect", "BLOCK_PIPELINE")
            trial("MISSING_SOURCE", "positive", "BLOCK_PIPELINE", lambda x: x["sources"].pop(0))
            trial("ALTERED_SOURCE", "positive", "RETURN_TO_SOURCE_FOR_READBACK", lambda x: x["sources"][0].update(declared_sha="0"*64))
            trial("MISSING_RECEIPT", "positive", "RETURN_TO_SOURCE_FOR_READBACK", lambda x: x["sources"][1].pop("receipt_ref"))
            trial("WRONG_RECEIPT", "positive", "BLOCK_PIPELINE", lambda x: x["sources"][1].update(receipt_ref=ref("wrong.receipt.json")))
            trial("ALTERED_ARTIFACT", "positive", "RETURN_TO_SOURCE_FOR_READBACK", lambda x: x.update(artifact_sha256="0"*64))
            trial("CORRELATED_ORACLE", "positive", "BLOCK_PIPELINE", lambda x: x["semantic_assertions"][0].update(oracle_id="fixture-producer"))
            # No remote push or production action. All fixture writes are temporary.
            result_path = fixture / "result.json"
            result_path.write_text(canon(tests), encoding="utf-8")
            result_bytes = result_path.read_bytes()
            self.assertEqual(json.loads(result_bytes), tests)
            runid = "RUN-SANDBOX-CONSTRUCTION-001-DIRECT-20261209"
            now = datetime.now(timezone.utc).isoformat()
            rows = []
            def evidence(eid, subject, cls, locator, raw, rev=fixture_rev):
                rows.append({"evidence_id": eid, "subject": subject, "evidence_class": cls,
                             "source_locator": locator, "revision_or_observed_at": rev,
                             "digest": sha(raw), "state": "CURRENT"})
                return eid
            evidence("EV-SCOPE", "sandbox_scope:" + runid, "SOURCE_PROVENANCE",
                     "github://cristhianlujan/claude-persona-lf-patch@" + revision + "/profiles/" + slug + "/SKILL.md",
                     (profile / "SKILL.md").read_bytes(), revision)
            isolation = {"fixture_local": True, "remote_push": False, "production_action": False,
                         "execution_context": "LOCAL_DIAGNOSTIC", "official_admission_proven": False}
            evidence("EV-ISOLATION", "sandbox_isolation:" + runid, "OBSERVED_READBACK",
                     "sandbox:local-isolation", canon(isolation).encode())
            evidence("EV-READBACK", "sandbox_readback:" + runid, "OBSERVED_READBACK",
                     "sandbox:result.json", result_bytes)
            evidence("EV-POLICY", "fixture-policy", "SOURCE_PROVENANCE", policy_ref, policy_obs["raw"])
            source_base = "github://cristhianlujan/claude-persona-lf-patch@" + revision + "/"
            contract_path = lineage + "/SKILL.md"
            contract = source_base + contract_path
            evidence("EV-CONTRACT", "canonical-lineage-contract", "SOURCE_PROVENANCE", contract,
                     (tmp / contract_path).read_bytes(), revision)
            components = []
            for cid, role, path in [
                ("READ", "SOURCE_READ", "trusted_ref_resolver.py"),
                ("VALIDATE", "DETERMINISTIC_VALIDATION", "evaluate_lineage.py"),
                ("REVIEW", "COGNITIVE_EVALUATION", None),
                ("CLOSE", "EVIDENCE_CLOSURE", "validate_routing.py"),
            ]:
                if path:
                    rel = lineage + "/validators/" + path
                    locator, raw, ver, cls = source_base + rel, (tmp / rel).read_bytes(), revision, "SOURCE_PROVENANCE"
                else:
                    locator, raw, ver, cls = ref("review.json"), resolver.resolve(ref("review.json"))["raw"], fixture_rev, "OBSERVED_READBACK"
                eid = evidence("EV-IMP-" + cid, cid, cls, locator, raw, ver)
                components.append({"id": cid, "role": role, "implementation_ref": locator, "contract_ref": contract,
                                   "version": ver, "authority_evidence_id": eid, "contract_evidence_id": "EV-CONTRACT"})
            artifact_rows = []
            for name, raw in [("result.json", result_bytes), ("review.json", (fixture/"review.json").read_bytes())]:
                eid = evidence("EV-ART-" + name.split(".")[0].upper(), "sandbox_artifact:" + runid + ":" + name,
                               "OBSERVED_READBACK", "sandbox:" + name, raw)
                artifact_rows.append({"path": name, "sha256": sha(raw), "evidence_id": eid})
            output_tests = []
            for t in tests:
                eid = evidence("EV-TEST-" + t["id"], "sandbox_test:" + runid + ":" + t["id"], "OBSERVED_TEST",
                               "sandbox:result.json#" + t["id"], canon(t).encode())
                output_tests.append({"id": t["id"], "kind": "POSITIVE" if t["id"] == "POSITIVE" else "NEGATIVE",
                                     "expected": t["expected"], "observed": t["observed"], "evidence_id": eid})
            output = {"status": "SANDBOX_CANDIDATE_READY", "profile_pack_id": "SYSTEMIC_ROOT_CAUSE_REPAIR_LF_V0_6",
                      "case_mode": "SANDBOX_CONSTRUCTION", "blocking_codes": [],
                      "next_gate": {"gate": "output_validate", "entry_condition": "Exact local candidate frozen", "exit_condition": "Structural validation before semantic review"},
                      "sandbox_construction": {"objective": "Compose and execute the isolated LF documentary pipeline using canonical lineage capabilities",
                        "run_id": runid, "scope_evidence_id": "EV-SCOPE", "isolation_evidence_id": "EV-ISOLATION",
                        "readback_evidence_id": "EV-READBACK", "source_evidence_ids": ["EV-POLICY", "EV-CONTRACT"],
                        "components": components,
                        "edges": [{"producer": a, "consumer": b, "transport": "bound JSON and exact source bytes",
                                   "enforcement": "resolver-backed checks and native review", "on_failure": "BLOCK"}
                                  for a,b in [("READ","VALIDATE"),("VALIDATE","REVIEW"),("REVIEW","CLOSE")]],
                        "artifacts": artifact_rows, "tests": output_tests, "missing_requirements": [],
                        "effect_boundary": "SANDBOX_ONLY", "quality_state": "QUALITY_PENDING", "execution_context": "LOCAL_DIAGNOSTIC"}}
            manifest = {"manifest_version": "SRCR_EVIDENCE_MANIFEST_V1", "bundle_id": runid, "observed_at": now,
                        "producer": {"kind": "TEST_FIXTURE", "resolver_ref": source_base + lineage + "/validators/trusted_ref_resolver.py"},
                        "evidence": rows}
            manifest["bundle_digest"] = "sha256:" + sha(canon(manifest).encode())
            # Use the same pinned schema dependency as the trusted proof.
            env = os.environ.copy()
            try:
                import jsonschema
            except ImportError:
                deps = tmp / "deps"
                subprocess.run([sys.executable, "-m", "pip", "install", "--disable-pip-version-check", "--no-input",
                                "--target", str(deps), "jsonschema==4.26.0"], check=True, timeout=90)
                sys.path.insert(0, str(deps))
                env["PYTHONPATH"] = str(deps)
            # Run the exact candidate validator (not a reimplemented validator).
            spec = spec_from_file_location("srcr_direct", profile / "validators/runtime_validate.py")
            mod = module_from_spec(spec)
            spec.loader.exec_module(mod)
            validator = mod.validate(output, manifest)
            self.assertTrue(validator["valid"], validator)
            self.assertFalse(validator["canonical_quality_accepted"])
            # Real legacy pack regressions with unchanged candidate.
            pack = subprocess.run([sys.executable, str(profile/"validators/validate_pack.py"), str(profile)],
                                  cwd=tmp, env=env, capture_output=True, text=True, timeout=120)
            print("LF_DIRECT_PACK_RESULT=" + canon({"returncode": pack.returncode, "stdout": pack.stdout, "stderr": pack.stderr}), flush=True)
            self.assertEqual(pack.returncode, 0, pack.stdout + pack.stderr)
            case = json.loads(casepath.read_text(encoding="utf-8"))
            case_module = spec_from_file_location("opc_direct", root/"skills/profile_creator/validators/operational_coverage_v1.py")
            opc = module_from_spec(case_module)
            case_module.loader.exec_module(opc)
            scored = {"output": output, "validator": validator}
            results = {check["id"]: opc.evaluate_check(scored, check) for check in case["checks"]}
            self.assertTrue(all(results.values()), results)
            input_literal = case["description"]
            observation = {"execution_id": "EXEC-SKILL-EE8F38918CD203F1", "profile_slug": slug, "case_id": case["case_id"],
                          "case_sha256": opc.canonical_sha256(case), "profile_revision": revision, "profile_tree_sha256": tree,
                          "recorded_at": now, "executor": {"mode": "GPT_NATIVE_CURRENT_CONTEXT",
                          "note": "Native agent read candidate and composed a fresh documentary sandbox; existing Python components executed in read-only CI. Same-context review, not independent attestation."},
                          "input_literal": input_literal,
                          "conditions": "Synthetic documentary policy; actual canonical GOV-037 resolver, lineage evaluator, routing and exact candidate validator; no official Router admission, production authority, or Quality acceptance.",
                          "attestation": "NONE", "validator": {**validator, "tool": "exact candidate validators/runtime_validate.py"},
                          "output": output, "output_sha256": opc.canonical_sha256(output),
                          "evidence_manifest": manifest, "raw_observations": {"fixture_revision": fixture_rev, "policy": policy,
                          "documents": documents, "review": review, "tests": tests, "check_results": results, "pack_result": pack.stdout}}
            print("LF_DIRECT_OBSERVATION=" + canon(observation), flush=True)
            print("LF_DIRECT_SUMMARY=" + canon({"functional_tests": len(tests), "checks": results, "tree": tree, "validator": validator}), flush=True)


if __name__ == "__main__":
    unittest.main()
