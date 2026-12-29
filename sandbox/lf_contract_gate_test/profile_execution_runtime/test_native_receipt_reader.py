"""The OIDC host resolves citations only from the receipts of the same execution."""
import copy
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from scripts.lf_profile_native_context import jit_ekb_refs, receipt_reader, resolved_evidence, rule_refs  # noqa: E402

RUN = "SKILLRUN-TEST"
RECEIPT = f"supabase://public/lf_skill_invocation_v1/{RUN}"
SLUG = "security_architect_lf"
HOST = """
import json, os, runpy, sys
module = runpy.run_path(sys.argv[1], run_name="host")
from scripts.lf_profile_native_context import receipt_reader
data = json.load(open(sys.argv[2], encoding="utf-8"))
none = lambda *_: None
readers = {"read_step": receipt_reader(data["receipts"], data["reviewed"]), "read_artifact": none, "read_blob": none}
result, _, _ = module["run_bound_validator"](
    data["target"], data["profile"], data["raw"], None, "E", source_readers=readers)
print(json.dumps(result))
"""


def case():
    """The package example, with its sources served as a server receipt."""
    pack = ROOT / "profiles" / SLUG
    fixture = json.loads((pack / "fixtures/portal_ejemplo/input.json").read_text(encoding="utf-8"))
    raw = json.loads((pack / "examples/good_output.json").read_text(encoding="utf-8"))
    names, sources = {}, {}
    for item in raw["evidence_map"]:
        old = item["source_ref"]
        key = old.rpartition("/")[2]
        if key == "skill_output":
            names[old] = RECEIPT
            continue
        fact = fixture["facts"][key]
        names[old] = "supabase://" + fact.get("ref", "ejemplo/" + key)
        sources[names[old]] = {"business": fixture["business"], "state": item["state"],
                               "text": json.dumps(fact, ensure_ascii=False)}
    text = json.dumps(raw, ensure_ascii=False)
    for old, new in names.items():
        text = text.replace(json.dumps(old), json.dumps(new))
    receipt = {"skill_code": "SECURITY_ACCESS_REVIEW", "status": "COMPLETED", "skill_run_id": RUN,
               "result": {"result": fixture["skill_output"], "sources": sources}}
    return json.loads(text), [receipt]


def on_host(raw, receipts, slug=SLUG, profile="PERFIL-SECURITY-ARCHITECT-LF", reviewed=None):
    """Run the real runner as the workflow does: by path, without PYTHONPATH."""
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        # Only the profile is copied: the runner writes its files beside the working copy.
        for entry in ROOT.iterdir():
            if entry.name not in (".git", "profiles", "host") and not entry.name.startswith("profile-native-"):
                (work / entry.name).symlink_to(entry)
        shutil.copytree(ROOT / "profiles" / slug, work / "profiles" / slug, ignore=shutil.ignore_patterns("__pycache__"))
        (work / "case.json").write_text(json.dumps(dict(
            raw=raw, receipts=receipts, target=f"profiles/{slug}/SKILL.md", profile=profile, reviewed=reviewed)), encoding="utf-8")
        (work / "host").mkdir()
        (work / "host/host.py").write_text(HOST, encoding="utf-8")
        env = {k: v for k, v in os.environ.items() if k != "PYTHONPATH"}
        env.update(LF_PROFILE_EDGE_URL="https://example.invalid", GITHUB_REPOSITORY="ejemplo/ejemplo", PYTHONDONTWRITEBYTECODE="1")
        proc = subprocess.run([sys.executable, "host/host.py", "scripts/lf_profile_native_resume.py", "case.json"],
                              cwd=work, env=env, capture_output=True, text=True, check=False)
        report = work / "profile-native-validation.json"
        return proc.returncode, (report.read_text(encoding="utf-8") if report.is_file() else "") + proc.stderr


class ReceiptReader(unittest.TestCase):
    def test_jit_requests_only_exact_reference_names(self):
        a = "supabase://public.lf_error_knowledge/AUD-038"
        b = "supabase://public.lf_error_knowledge/OTHER-42"
        raw = {"evidence_map": [{"source_ref": x, "quote": "untrusted"} for x in
            [a, "supabase://public.lf_error_knowledge/A,B", b, a, "github://elsewhere", "supabase://public.lf_error_knowledge/*"]]}
        self.assertEqual(jit_ekb_refs(raw), [a, b])
        self.assertEqual(jit_ekb_refs({"evidence_map": "wrong"}), [])

    def test_serves_only_completed_receipts(self):
        row = {"status": "COMPLETED", "skill_run_id": RUN,
               "result": {"result": {"findings": []}, "sources": {"supabase://a/b": {"text": "x"}, "https://c": {"text": "y"}}}}
        refs = [RECEIPT, "supabase://a/b", "https://c", "supabase://a/otra"]
        none = lambda *_: None  # noqa: E731
        def served(rows):
            return set(resolved_evidence("E", refs, read_step=receipt_reader(rows), read_artifact=none, read_blob=none))
        self.assertEqual(served([row]), {RECEIPT, "supabase://a/b"})
        for bad in (None, [], [None], [{**row, "status": "BLOCKED"}], [{**row, "skill_run_id": None}], [{**row, "result": "x"}]):
            self.assertEqual(served(bad), set())

    def test_serves_reviewed_executions_from_the_server(self):
        ref = "supabase://public.lf_operation_execution_steps/EXEC-PROFILE-GATE2-" + "A" * 24 + "#50"
        none = lambda *_: None  # noqa: E731
        def served(reviewed):
            return resolved_evidence("E", [ref, "supabase://a/b"], read_step=receipt_reader(None, reviewed), read_artifact=none, read_blob=none)
        found = served({ref: {"step_order": 50}, "supabase://a/b": {"text": "x"}})
        self.assertEqual({k: json.loads(v["content"]) for k, v in found.items()}, {ref: {"step_order": 50}})
        for bad in (None, [], {ref: "x"}):
            self.assertEqual(served(bad), {})

    def test_serves_only_consumer_bound_context_families(self):
        owner = "EXEC-PROFILE-GATE2-" + "A" * 24
        event = "supabase://public.lf_eventos/123#context_receipt"
        manifest = f"supabase://public.lf_operation_execution/{owner}#manifest"
        ekb = "supabase://public.lf_error_knowledge/GOV-010"
        forbidden = "supabase://public.lf_error_knowledge/UNBOUND"
        sources = {
            event: {"schema": "LF_ADMITTED_PROFILE_CONTEXT_V1", "consumer_execution_id": owner,
                    "context_receipt": {"execution_id": owner}},
            manifest: {"schema": "LF_ADMITTED_PROFILE_MANIFEST_V1", "consumer_execution_id": owner},
            ekb: {"schema": "LF_ADMITTED_PROFILE_EKB_V1", "consumer_execution_id": owner, "codigo": "GOV-010"},
            forbidden: {"schema": "LF_ADMITTED_PROFILE_EKB_V1", "consumer_execution_id": owner, "codigo": "GOV-010"},
            "supabase://public.lf_eventos/456#context_receipt": {
                "schema": "LF_ADMITTED_PROFILE_CONTEXT_V1", "consumer_execution_id": owner,
                "context_receipt": {"execution_id": "OTHER"}},
        }
        none = lambda *_: None
        read = receipt_reader(None, sources)
        result = resolved_evidence(owner, list(sources), read_step=read, read_artifact=none, read_blob=none)
        self.assertEqual(set(result), {event, manifest, ekb})
        self.assertEqual(resolved_evidence("OTHER", list(sources), read_step=read,
                                           read_artifact=none, read_blob=none), {})

    def test_host_validates_against_receipts(self):
        raw, receipts = case()
        code, out = on_host(raw, receipts)
        self.assertEqual(code, 0, out)

    def test_host_rejects_what_the_receipt_does_not_say(self):
        raw, receipts = case()
        self.assertIn("EVIDENCE_SOURCE_UNRESOLVED", on_host(raw, [])[1])
        changed = copy.deepcopy(receipts)
        ref = raw["evidence_map"][0]["source_ref"]
        changed[0]["result"]["sources"][ref]["text"] = "otro texto"
        self.assertIn("QUOTE_NOT_IN_SOURCE:0", on_host(raw, changed)[1])

    def test_rule_names_are_exact(self):
        good = ["supabase://saly.nucleo_regla_versiones/SALY-LOGIN-A13@4", "supabase://lf_ops.nucleo_regla_versiones/R1@1"]
        bad = ["supabase://saly.nucleo_regla_versiones/A@1#sha256=x", "supabase://saly.nucleo_regla_versiones/A/1",
               "supabase://otro.nucleo_regla_versiones/A@1", "supabase://saly.nucleo_regla_versiones/*@1", "inline://output#/a", None]
        self.assertEqual(rule_refs({"evidence_map": [{"source_ref": r} for r in good + bad + good]}), good)
        for raw in (None, {}, {"evidence_map": "x"}):
            self.assertEqual(rule_refs(raw), [])

    def test_process_cites_a_rule_like_the_other_profiles(self):
        """Same direct citation as Datos and Seguridad, with no skill selected."""
        raw = json.loads((ROOT / "profiles/process_architect/examples/good_output.json").read_text(encoding="utf-8"))
        raw["business"] = "SALY"
        names = {}
        for n, item in enumerate(raw["evidence_map"]):
            names[item["source_ref"]] = f"supabase://saly.nucleo_regla_versiones/EJEMPLO-{n}@1"
        text = json.dumps(raw, ensure_ascii=False)
        for old, new in names.items():
            text = text.replace(json.dumps(old), json.dumps(new))
        raw = json.loads(text)
        def served(owner="E", **change):
            return {r: {"schema": "LF_RULE_SOURCE_V1", "ref": r, "consumer_execution_id": owner, "business": "SALY",
                        "state": "PUBLICADA", "text": "Regla de ejemplo.", **change} for r in names.values()}
        def run(reviewed):
            return on_host(raw, [], "process_architect", "PERFIL-PROCESS-ARCHITECT-LF", reviewed)
        code, out = run(served())
        self.assertEqual(code, 0, out)
        partial = served()
        partial.pop(next(iter(partial)))
        self.assertIn("EVIDENCE_SOURCE_UNRESOLVED:0", run(partial)[1])
        for bad in (None, served("OTRA"), served(ref="supabase://saly.nucleo_regla_versiones/X@1"), served(schema="X")):
            self.assertIn("EVIDENCE_SOURCE_UNRESOLVED:0", run(bad)[1])


    def test_visual_source_boundary_in_both_existing_resolvers(self):
        """A historical step receipt is not a provider-bound visual artifact."""
        import runpy

        source = "EXEC-PROFILE-GATE2-" + "B" * 24
        step = f"supabase://public.lf_operation_execution_steps/{source}#50"
        direct = "figma://synthetic-file/version-2/node-1"
        catalog = "supabase://public/lf_activos/SYNTHETIC-IMAGE"
        old_digest = "a" * 64
        material = {"schema": "LF_REVIEWED_EXECUTION_STEP_V1", "execution_id": source,
                    "operation_code": "EJECUCION_PERFIL_LF", "execution_status": "COMPLETED",
                    "step_order": 50, "step_status": "STEP_PASS_WITH_EVIDENCE",
                    "candidate_sha256": old_digest}
        none = lambda *_: None  # noqa: E731
        # A caller-supplied reference does not make a new provider available.
        read = receipt_reader(None, {step: material, direct: {"content": "untrusted"},
                                     catalog: {"drive_file_id": "untrusted"}})
        sources = resolved_evidence("CONSUMER", [step, direct, catalog, step], read_step=read,
                                    read_artifact=none, read_blob=none)
        self.assertEqual(set(sources), {step})
        for profile in ("quality_pack", "evidence_lineage_reviewer_lf"):
            with self.subTest(profile=profile):
                api = runpy.run_path(str(ROOT / "profiles" / profile / "validators/trusted_ref_resolver.py"))
                # Unsupported schemes fail before touching the local Git reader.
                fallback = api["TrustedRefResolver"].__new__(api["TrustedRefResolver"])
                make = api["ServerEvidenceResolver"]
                error = api["ResolutionError"]
                observed = make(sources, fallback).resolve(step)
                self.assertEqual(observed["sha256"], old_digest)
                self.assertNotIn("source_image_sha256", observed["record"])
                self.assertNotIn("source_dimensions", observed["record"])
                with self.assertRaisesRegex(error, "UNSUPPORTED_REF_SCHEME"):
                    make(sources, fallback).resolve(direct)
                with self.assertRaisesRegex(error, "UNSUPPORTED_REF_SCHEME"):
                    make(sources, fallback).resolve(catalog)
                with self.assertRaisesRegex(error, "SERVER_EVIDENCE_NOT_SUPPLIED"):
                    make({}, fallback).resolve(step)
                tampered = copy.deepcopy(sources)
                tampered[step]["content"] += " "
                with self.assertRaisesRegex(error, "SERVER_EVIDENCE_DIGEST_MISMATCH"):
                    make(tampered, fallback).resolve(step)

    def test_visual_material_transport_d_preserves_receipts_not_authority(self):
        """Deduplication is lossless for already admitted material only."""
        from scripts.lf_profile_evidence_transport import TAG, expand, pack

        # Synthetic, not an authenticated external capture. Two distinct
        # admitted receipt identities share exactly the same material.
        output = {"source_ref": "synthetic-fixture", "visual_bytes": "abc" * 2048}
        original = {"receipts": [{"receipt_id": "R1", "output": output},
                                 {"receipt_id": "R2", "output": output}]}
        packet = pack(original, "receipts")
        self.assertEqual(packet["transport"], TAG)
        self.assertEqual(len(packet["pool"]), 1)
        restored = expand(packet)
        self.assertEqual(restored, original)
        self.assertIsNot(restored["receipts"][0]["output"], restored["receipts"][1]["output"])
        damaged = copy.deepcopy(packet)
        next(iter(damaged["pool"].values()))["visual_bytes"] = "modified"
        with self.assertRaisesRegex(ValueError, "Invalid D evidence"):
            expand(damaged)


    def test_visual_transport_read_once_per_admission_not_global_cache(self):
        """Count actual reader invocations; a context receipt is not a visual receipt."""
        from collections import Counter
        import base64

        owners = ("EXEC-PROFILE-GATE2-" + "A" * 24,
                  "EXEC-PROFILE-GATE2-" + "B" * 24)
        asset = "supabase://public/lf_activos/SYNTHETIC-IMAGE-ASSET"
        stored = "github://example/example@" + "a" * 40 + "/synthetic.png"
        # An ordinary UTF-8 context projection may cite an asset but cannot
        # by itself prove that asset, its bytes, or its provider revision.
        events = [f"supabase://public.lf_eventos/{n}#context_receipt" for n in (123, 124)]
        reviewed = {event: {"schema": "LF_ADMITTED_PROFILE_CONTEXT_V1",
                            "consumer_execution_id": owner,
                            "context_receipt": {"execution_id": owner, "source_refs": [asset]}}
                    for owner, event in zip(owners, events)}
        reviewed[asset] = {"content": "not a registered reader projection"}
        read = receipt_reader(None, reviewed)
        calls = Counter()
        def counted(execution, ref):
            calls[execution, ref] += 1
            return read(execution, ref)

        png = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jp+0AAAAASUVORK5CYII=")
        def binary(execution, ref):
            calls[execution, ref] += 1
            return png
        none = lambda *_: None  # noqa: E731
        for owner, event in zip(owners, events):
            found = resolved_evidence(owner, [event, event, asset, asset, stored, stored],
                                      read_step=counted, read_artifact=none, read_blob=binary)
            self.assertEqual(set(found), {event})
            self.assertEqual(json.loads(found[event]["content"])["consumer_execution_id"], owner)
            self.assertEqual([calls[owner, ref] for ref in (event, asset, stored)], [1, 1, 1])
        # Reading the same receipt in another execution must be authorized again.
        self.assertEqual(resolved_evidence(owners[1], [events[0], events[0]],
                                           read_step=counted, read_artifact=none, read_blob=binary), {})
        self.assertEqual(calls[owners[1], events[0]], 1)

    def test_ui_origin_candidate_uses_existing_contract_and_boundary(self):
        """Non-effect candidate only: apply patch to an isolated copy of the real pack."""
        patch = ROOT / "sandbox/lf_contract_gate_test/adaptive_harness/ui_architect_origin_evidence_candidate.patch"
        with tempfile.TemporaryDirectory() as folder:
            work = Path(folder)
            pack = work / "profiles/ui_architect"
            shutil.copytree(ROOT / "profiles/ui_architect", pack, ignore=shutil.ignore_patterns("__pycache__"))
            subprocess.run(["git", "apply", "--no-index", "--check", str(patch)], cwd=work, check=True)
            subprocess.run(["git", "apply", "--no-index", str(patch)], cwd=work, check=True)
            # Use the current runtime projection, not a second section parser.
            from services.profile_runtime_api.profile_runtime_api.repository import RepositoryBindings
            binding = json.loads((pack / "contracts/runtime_binding.json").read_text(encoding="utf-8"))
            projection = binding["model_context"]["source_projection"]
            selected = RepositoryBindings._markdown_section_projection(
                (pack / "SKILL.md").read_text(encoding="utf-8"), projection["include_sections"])
            self.assertLessEqual(len(selected), projection["max_chars"])
            self.assertIn("prueba visual: V6 catálogo/Drive ID; sin recibo `FALTA`", selected)
            import runpy
            validator = runpy.run_path(str(pack / "validators/runtime_validate.py"))["validate"]
            boundary = runpy.run_path(str(pack / "validators/validate_composer_payload_boundary.py"))
            fixture = json.loads((pack / "examples/runtime_valid_v6.json").read_text(encoding="utf-8"))
            self.assertEqual(validator(fixture)["status"], "PASS")
            current = copy.deepcopy(fixture)
            current["dimension_answers"] = [{"dimension": "VISUAL", "answer": "DEFINIDA",
                "detail": "Especificación visual sustentada por el contexto admitido.", "source_refs": [
                    "supabase://public.lf_operation_execution_steps/EXEC-PROFILE-GATE2-" + "B" * 24 + "#50"],
                "defined_by": [], "blocks": []}]
            # No change to legacy/specification-only behavior. This does not certify the image.
            self.assertEqual(validator(current)["status"], "PASS")
            self.assertEqual(current["composer_payload"], fixture["composer_payload"])
            for direct in ("figma://synthetic/version-2/node-1",
                           "https://www.figma.com/design/synthetic?version-id=2",
                           "https://FIGMA.COM/proto/synthetic",
                           "github-private://owner/private@revision/source",
                           "drive://synthetic-file-id",
                           "https://drive.google.com/file/d/synthetic-file-id/view",
                           "https://DRIVE.GOOGLE.COM/open?id=synthetic-file-id"):
                with self.subTest(direct=direct):
                    invalid = copy.deepcopy(current)
                    invalid["dimension_answers"][0]["source_refs"].append(direct)
                    invalid["governance_envelope"]["context"]["source_image_sha256"] = "a" * 64
                    errors = validator(invalid)["errors"]
                    self.assertIn("UNSUPPORTED_REF_SCHEME", {e["code"] for e in errors})
                    self.assertFalse(any(direct in str(e) for e in errors))
                    # Provenance may stay in the non-render envelope, not in public/render payload.
                    pending = copy.deepcopy(fixture)
                    pending["governance_envelope"]["context"]["source_refs"] = [direct]
                    pending["dimension_answers"] = [{"dimension": "VISUAL", "answer": "FALTA",
                        "detail": "Falta recibo verificable de la revisión visual.", "source_refs": [],
                        "defined_by": ["UI"], "blocks": ["Acreditación de la revisión visual"]}]
                    self.assertEqual(validator(pending)["status"], "PASS")
                    self.assertEqual(boundary["build_composer_payload"](pending["deliverable_created"]),
                                     fixture["composer_payload"])
                    leak = copy.deepcopy(pending)
                    leak["deliverable_created"]["risk_controls"].append(direct)
                    leak["composer_payload"] = boundary["build_composer_payload"](leak["deliverable_created"])
                    codes = {e["code"] for e in validator(leak)["errors"]}
                    self.assertIn("COMPOSER_INTERNAL_VALUE_LEAK", codes)

            # The catalog reference is a producer locator, not an observed
            # image receipt. FALTA remains valid, and storage IDs never render.
            pending = copy.deepcopy(fixture)
            context = pending["governance_envelope"]["context"]
            context["source_artifact_ref"] = "supabase://public/lf_activos/SYNTHETIC-IMAGE"
            context["drive_file_id"] = "synthetic-file-id"
            context["source_image_sha256"] = "a" * 64
            pending["dimension_answers"] = [{"dimension": "VISUAL", "answer": "FALTA",
                "detail": "Activo catalogado; falta recibo de revisión y lectura autorizada.",
                "source_refs": [], "defined_by": ["UI"], "blocks": ["Acreditación visual"]}]
            self.assertEqual(validator(pending)["status"], "PASS")
            self.assertEqual(boundary["build_composer_payload"](pending["deliverable_created"]),
                             fixture["composer_payload"])
            # A bare identifier is not a URL, so also exercise the existing
            # metadata-key leak scanner on an otherwise matching projection.
            leak = copy.deepcopy(pending)
            leak["deliverable_created"]["component_tree"][0]["content"] = {"drive_file_id": "synthetic-file-id"}
            leak["composer_payload"] = boundary["build_composer_payload"](leak["deliverable_created"])
            errors = boundary["validate"](leak)
            self.assertIn("COMPOSER_INTERNAL_KEY_LEAK", {e["code"] for e in errors})
            self.assertFalse(any("synthetic-file-id" in str(e) for e in errors))


if __name__ == "__main__":
    unittest.main()
