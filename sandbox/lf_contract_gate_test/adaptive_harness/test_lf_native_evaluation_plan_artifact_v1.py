"""Focal contract test; all catalog/evaluation fixtures are explicitly non-native."""
import copy
import hashlib
import json
import sys
import unittest
from pathlib import Path

ASSETS = Path(__file__).resolve().parent.parent / "transversal_assets"
sys.path.insert(0, str(ASSETS / "sandbox_construction"))
sys.path.insert(0, str(ASSETS / "capability_selector"))
from test_sandbox_native_judge_consumer_v1 import fixture, judgment_fixture, composition_fixture
from native_evaluation_plan_check import check_composition, digest
from native_evaluation_consumer import prepare_judgment
from lf_native_evaluation_plan_artifact_v1 import freeze_plan, restore_plan, PIN_CONTENT_MAX_BYTES


def freeze(x):
    return freeze_plan(**{k: x[k] for k in ("context", "needs", "obligations", "discovery", "material", "decision")})


def restore(a, discovery, execution):
    return restore_plan(content_utf8=a["content_utf8"], content_sha256=a["content_sha256"],
                        execution_id=execution, pinned_discovery=discovery)


class PlanArtifact(unittest.TestCase):
    def test_exact_roundtrip_variable_criteria(self):
        for n in (1, 3, 6, 12):
            x = fixture(n)
            a = freeze(x)
            p = restore(a, fixture(n, "PINNED")["discovery"], x["context"]["execution_id"])
            self.assertEqual(check_composition(**p)["plan"], check_composition(**x)["plan"])
            self.assertEqual(a["plan_sha256"], check_composition(**p)["plan_sha256"])
            self.assertFalse(a["effect_authority"])
            self.assertLessEqual(len(a["content_utf8"].encode()), PIN_CONTENT_MAX_BYTES)
            self.assertNotIn('"records"', a["content_utf8"])
            print("PLAN_ARTIFACT_BYTES", n, len(a["content_utf8"].encode()))

    def test_actual_published_judge_handoff(self):
        x = fixture()
        a = freeze(x)
        j = judgment_fixture()
        p = restore(a, j["pinned_composition_inputs"]["discovery"], x["context"]["execution_id"])
        sources = {}
        for row in p["material"]:
            for c in row["criteria"]:
                sources[c["source_ref"]] = "definition fixture"
                sources.update({k: "method fixture" for k in c["methods"]})
                sources.update({k: "evidence fixture" for k in c["required_evidence"]})
        t = prepare_judgment(p, j["trusted_output"], j["trusted_evidence"], sources)
        self.assertEqual(t["phase"], "JUDGE_PINNED_PLAN")
        self.assertEqual(t["input"]["plan_sha256"], a["plan_sha256"])

    def test_no_current_as_historical(self):
        x = fixture()
        with self.assertRaises(ValueError):
            restore(freeze(x), x["discovery"], x["context"]["execution_id"])

    def test_wrong_execution_and_digest(self):
        x = fixture(); a = freeze(x); d = fixture(mode="PINNED")["discovery"]
        with self.assertRaisesRegex(ValueError, "PLAN_ARTIFACT_PLAN_DRIFT"):
            restore(a, d, "WRONG")
        a["content_utf8"] += " "
        with self.assertRaisesRegex(ValueError, "PLAN_ARTIFACT_CONTENT_DRIFT"):
            restore(a, d, x["context"]["execution_id"])

    def test_material_drift_and_coverage(self):
        x = fixture()
        a = freeze(x)
        p = fixture(mode="PINNED")
        row = p["discovery"][0]["source"]["records"][0]["evaluation_material"]
        row["criteria"][0]["source_ref"] = "different"
        row["material_sha256"] = digest(row["criteria"])
        with self.assertRaises(ValueError):
            restore(a, p["discovery"], x["context"]["execution_id"])
        x["decision"]["criteria"].pop()
        with self.assertRaisesRegex(ValueError, "PLAN_ARTIFACT_COMPOSITION_BLOCKED"):
            freeze(x)

    def test_existing_size_bound_no_truncation(self):
        x = fixture()
        x["decision"]["rationale"] = "a" * (PIN_CONTENT_MAX_BYTES + 1)
        with self.assertRaisesRegex(ValueError, "PLAN_ARTIFACT_REQUIRES_LARGER_AUTHORIZED_CARRIER"):
            freeze(x)



class D11Qualification(unittest.TestCase):
    """Non-effect regression: actual source, synthetic inputs, no operational certification."""
    def test_s26_candidate_never_grants_authority(self):
        import runpy
        import subprocess
        import tempfile
        m = runpy.run_path(str(Path(__file__).parent / "d11_qualification/s26_candidate.py"))
        codes = sorted(m["MINIMUM_CODES"])
        evaluate = m["evaluate_learning_preflight"]
        def git(repo, *args):
            return subprocess.check_output(["git", "-C", str(repo), *args], text=True).strip()
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            git(repo, "init", "-q")
            git(repo, "config", "user.name", "Offline fixture")
            git(repo, "config", "user.email", "fixture@example.invalid")
            p = repo / "profiles/demo/SKILL.md"
            p.parent.mkdir(parents=True)
            p.write_text("fixture\n")
            outside = repo / "outside"
            outside.mkdir()
            (outside / "file.txt").write_text("out of scope\n")
            (p.parent / "link").symlink_to(outside, target_is_directory=True)
            git(repo, "add", ".")
            git(repo, "commit", "-qm", "isolated fixture")
            head = git(repo, "rev-parse", "HEAD")
            path = "profiles/demo/SKILL.md"
            trust = dict(resolver="GITHUB_PUBLIC_API_EXACT_REF_V1", ref="main", repository="fixture/repo",
                target_path=path, revision_sha=head, bound_revision=head, baseline_revision=head,
                target_blob_sha=git(repo, "rev-parse", "HEAD:" + path), continuity_state="CURRENT_BOUND")
            bind = dict(execution_id="fixture", operation_code="ACTUALIZACION_PERFIL_LF", target_type="PERFIL",
                target_path=path, status="IN_PROGRESS", step_id="pre_write_execution_binding_gate",
                step_status="STEP_PASS_WITH_EVIDENCE", pre_write_gate_passed=True,
                execution_bound_to_target_before_change=True, bound_revision=head,
                server_trust_context_valid=True, server_trust_context_source="run-creacion-perfil-lf",
                server_trust_context=trust)
            packet = dict(schema=m["PREFLIGHT_SCHEMA"], profile_slug="demo", repository="fixture/repo",
                current_main_sha=head, execution_binding=bind,
                authorized_scope=dict(allowed_paths=["profiles/demo/**"], automatic_runtime_activation=False, production_change=False),
                ekb_preflight=dict(status="EKB_PREFLIGHT_COMPLETED", source="public.lf_error_knowledge", matched_error_codes=codes,
                    matched_prevention_rules=[dict(code=k, rule="synthetic", source_ref="fixture:"+k) for k in codes],
                    prevention_checks=[dict(code=k,status="PASS",test_id="fixture:"+k,executed=True,exit_code=0,
                        result="PASS",evidence_sha256="b"*64,source_ref="fixture:"+k) for k in codes]))
            def check(x):
                return evaluate(x, "demo", repo_root=repo)
            def set_path(x, value):
                x["execution_binding"]["target_path"] = value
                x["execution_binding"]["server_trust_context"]["target_path"] = value
            def first_check(x):
                return x["ekb_preflight"]["prevention_checks"][0]
            control = check(packet)
            self.assertEqual(control["status"], "PASS", control)
            self.assertFalse(control["write_preflight_authorized"])
            self.assertEqual(control["authority_state"], "UNATTESTED_REQUIRES_CANONICAL_ADMISSION")
            for label, mutate in [
                ("stale", lambda x: x.update(current_main_sha="f"*40)),
                ("traversal", lambda x: set_path(x,"profiles/demo/../../outside/file.txt")),
                ("symlink", lambda x: set_path(x,"profiles/demo/link/file.txt")),
                ("missing", lambda x: set_path(x,"profiles/demo/missing.md")),
                ("bool exit", lambda x: first_check(x).update(exit_code=False)),
                ("float exit", lambda x: first_check(x).update(exit_code=0.0)),
                ("blank test", lambda x: first_check(x).update(test_id=" ")),
                ("blank ref", lambda x: first_check(x).update(source_ref=" ")),
                ("not executed", lambda x: first_check(x).update(executed=False)),
                ("scope widened", lambda x: x["authorized_scope"]["allowed_paths"].append("outside/**")),
                ("unmapped", lambda x: x["ekb_preflight"]["prevention_checks"].pop()),
                ("duplicate", lambda x: x["ekb_preflight"]["prevention_checks"].append(copy.deepcopy(first_check(x)))),
                ("wrong object", lambda x: x["execution_binding"]["server_trust_context"].update(target_blob_sha="f"*40)),
                ("path alias", lambda x: set_path(x,"profiles/demo/./SKILL.md")),
                ("blank rule source", lambda x: x["ekb_preflight"]["matched_prevention_rules"][0].update(source_ref=" ")),
            ]:
                with self.subTest(label=label):
                    candidate = copy.deepcopy(packet)
                    mutate(candidate)
                    result = check(candidate)
                    self.assertEqual(result["status"], "BLOCKED", result)
                    self.assertFalse(result["write_preflight_authorized"])

    def test_depth_source_and_coverage_not_names(self):
        from native_evaluation_consumer import prepare_need, prepare_composition, accept_composition
        j = judgment_fixture()
        context = j["pinned_composition_inputs"]["context"]
        need = prepare_need(context, "Review actual material, not names", j["trusted_output"],
                            j["pinned_composition_inputs"]["obligations"])
        self.assertNotIn("discovered_criteria", need["input"])
        self.assertFalse(need["effect_authority"])
        x, assessment, sources, response = composition_fixture()
        task = prepare_composition(x["context"], assessment, x["obligations"], x["discovery"], sources)
        self.assertTrue(task["input"]["discovered_criteria"])
        removed = response["criteria"].pop(0)
        response["excluded"] = [{"offer": removed["offer"], "criterion_ref": removed["criterion_ref"],
                                "reason": "No adequate evidence yet"}]
        response["gaps"] = [{"id": removed["covers"][0], "reason": "Required evidence missing"}]
        result = accept_composition(context=x["context"],need_assessment=assessment,obligations=x["obligations"],
            discovery=x["discovery"],resolved_sources=sources,native_response=response)
        self.assertEqual(result["composition"]["code"], "COVERAGE_INSUFFICIENT")
        sources.pop(x["material"][0]["criteria"][0]["source_ref"])
        with self.assertRaisesRegex(ValueError,"SEMANTIC_SOURCE_NOT_RESOLVED"):
            prepare_composition(x["context"],assessment,x["obligations"],x["discovery"],sources)


if __name__ == "__main__":
    unittest.main(verbosity=2)
