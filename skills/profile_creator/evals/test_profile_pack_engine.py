#!/usr/bin/env python3
"""El motor común crea paquetes completos y recorre los perfiles sin conocer sus nombres."""
import copy
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "scripts"))
import lf_profile_pack as engine  # noqa: E402

DEFINITION = json.loads((ROOT / "skills/profile_creator/kit/tests/definition_example.json").read_text(encoding="utf-8"))
SLUG = DEFINITION["slug"]


class EngineTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)

    def fake_repo(self):
        """Repositorio con el estándar común y dos perfiles inventados: uno con huecos y otro sin definición."""
        root = self.tmp / "repo"
        baseline = root / engine.standard.BASELINE_REL
        baseline.parent.mkdir(parents=True)
        baseline.write_bytes((ROOT / engine.standard.BASELINE_REL).read_bytes())
        self.assertEqual(engine.create(copy.deepcopy(DEFINITION), root / "profiles" / SLUG)["status"], "PAQUETE_COMPLETO")
        path = root / "profiles" / SLUG / engine.BINDING
        binding = json.loads(path.read_text(encoding="utf-8"))
        for key in ("execution_budget", "execution_partition", "adversarial_suite"):
            del binding[key]
        path.write_text(json.dumps(binding), encoding="utf-8")
        (root / "profiles/sin_definicion").mkdir()
        (root / "profiles/sin_definicion/SKILL.md").write_text("# Vacío\n", encoding="utf-8")
        return root

    def test_one_definition_builds_a_complete_pack(self):
        result = engine.create(copy.deepcopy(DEFINITION), self.tmp / "p")
        self.assertEqual((result["status"], result["standard"], result["depth"]), ("PAQUETE_COMPLETO", "15/15", []))

    def test_missing_decisions_are_reported_together_and_nothing_is_written(self):
        definition = {k: v for k, v in DEFINITION.items() if k not in ("role", "cases")}
        result = engine.create(definition, self.tmp / "p")
        self.assertEqual(result["status"], "FALTAN_DATOS")
        self.assertTrue({"FALTA:role", "FALTA:cases"} <= set(result["missing"]))
        self.assertFalse((self.tmp / "p").exists())

    def test_generated_validator_rejects_wrong_outputs(self):
        engine.create(copy.deepcopy(DEFINITION), self.tmp / "p")
        good = json.loads((self.tmp / "p/examples/good_output.json").read_text(encoding="utf-8"))

        def errors(document):
            run = subprocess.run([sys.executable, "-B", str(self.tmp / "p/validators/runtime_output.py")],
                                 input=json.dumps(document), capture_output=True, text=True, timeout=30)
            return json.loads(run.stdout)["errors"]

        self.assertEqual(errors(good), [])
        self.assertEqual(errors({"candidate": good, "evidence_manifest": {"resolved_source_refs": {}}}), [])
        self.assertEqual(errors({"candidate": good, "evidence_manifest": {"raw_output_sha256": "0" * 64}}), ["SOURCE_SHA_MISMATCH:raw_output"])
        unknown, filler = copy.deepcopy(good), copy.deepcopy(good)
        unknown["differences"][0]["source_ref"] = "fixture://otro"
        filler["differences"][0]["explanation"] = "Por definir"
        self.assertEqual(errors(unknown), ["DIFFERENCE_WITHOUT_EVIDENCE"])
        self.assertIn("TEXT_WITHOUT_CONTENT:differences[].explanation", errors(filler))

    def test_fleet_repairs_what_is_common_and_a_blocked_profile_does_not_stop_the_rest(self):
        root = self.fake_repo()
        source = (root / "profiles" / SLUG / engine.BINDING).read_bytes()
        registry = [{"codigo_activo": DEFINITION["profile_code"], "ruta_esperada": f"profiles/{SLUG}/SKILL.md"}]
        with patch.object(engine, "ROOT", root):
            report = engine.fleet(self.tmp / "out", registry)
        rows = {r["slug"]: r for r in report["profiles"]}
        self.assertEqual((rows[SLUG]["state"], rows[SLUG]["after"]), ("LISTO", "15/15"))
        self.assertEqual(rows["sin_definicion"]["state"], "NECESITA_DECISION")
        self.assertEqual((root / "profiles" / SLUG / engine.BINDING).read_bytes(), source)

    def test_spanish_todo_is_not_a_placeholder(self):
        from validate_candidate_depth import PLACEHOLDER_PATTERN
        self.assertIsNone(PLACEHOLDER_PATTERN.search("Todo cambio usa un método"))
        self.assertIsNotNone(PLACEHOLDER_PATTERN.search("TODO: completar"))


if __name__ == "__main__":
    unittest.main()
