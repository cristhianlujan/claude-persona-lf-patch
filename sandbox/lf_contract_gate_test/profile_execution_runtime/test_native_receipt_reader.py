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


if __name__ == "__main__":
    unittest.main()
