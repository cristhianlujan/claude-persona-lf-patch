#!/usr/bin/env python3
"""El motor común crea paquetes completos y recorre los perfiles sin conocer sus nombres."""
import copy
import json
import shutil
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
        self.assertEqual((result["status"], result["standard"], result["depth"]), ("PAQUETE_COMPLETO", "16/16", []))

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
        self.assertEqual((rows[SLUG]["state"], rows[SLUG]["after"]), ("LISTO", "16/16"))
        self.assertEqual(rows["sin_definicion"]["state"], "NECESITA_DECISION")
        self.assertEqual((root / "profiles" / SLUG / engine.BINDING).read_bytes(), source)

    def test_fleet_does_not_read_retired_profiles_and_keeps_their_files(self):
        root = self.fake_repo()
        listed = root / engine.RETIRED
        listed.parent.mkdir(parents=True, exist_ok=True)
        listed.write_text(json.dumps({"profiles": {"sin_definicion": "retirado"}}), encoding="utf-8")
        registry = [{"codigo_activo": "PERFIL-RETIRADO", "ruta_esperada": "profiles/sin_definicion"}]
        with patch.object(engine, "ROOT", root):
            report = engine.fleet(self.tmp / "out", registry)
        self.assertNotIn("sin_definicion", [r["slug"] for r in report["profiles"]])
        self.assertEqual((report["retired"], report["registered_without_files"]), (["sin_definicion"], []))
        self.assertTrue((root / "profiles" / "sin_definicion").is_dir())

    def test_size_is_controlled_when_creating_and_when_updating(self):
        big = copy.deepcopy(DEFINITION)
        big["purpose"] = "Comparar cifras de dos fuentes con su sustento. " * 300
        created = engine.create(big, self.tmp / "grande")
        self.assertEqual((created["status"], created["failed_dimensions"]), ("PAQUETE_CON_FALLAS", ["B11_MODEL_CONTEXT_TRANSPORT"]))
        engine.create(DEFINITION, self.tmp / "normal")
        for limit, text, repaired in ((300, "", True), (90000, "", True), (90000, "Detalle. " * 2000, False)):
            with self.subTest(limit=limit, repaired=repaired):
                root = Path(tempfile.mkdtemp(dir=self.tmp))
                folder = root / "profiles" / SLUG
                shutil.copytree(self.tmp / "normal", folder)
                binding = json.loads((folder / engine.BINDING).read_text(encoding="utf-8"))
                projection = binding["model_context"]["source_projection"]
                projection["max_chars"] = limit
                (folder / engine.BINDING).write_text(json.dumps(binding), encoding="utf-8")
                skill = folder / "SKILL.md"
                title = "## " + projection["include_sections"][0]
                skill.write_text(skill.read_text(encoding="utf-8").replace(title, title + "\n" + text, 1), encoding="utf-8")
                before = engine.measure(folder, SLUG)
                self.assertEqual(engine.failed(before), ["B11_MODEL_CONTEXT_TRANSPORT"])
                done, pending = engine.repair(folder, engine.failed(before), SLUG, before["dimensions"]["B11_MODEL_CONTEXT_TRANSPORT"]["code"])
                self.assertEqual((done == ["B11_TAMANO"], bool(pending)), (repaired, not repaired))
                self.assertEqual(engine.failed(engine.measure(folder, SLUG)) == [], repaired)

    def test_every_stored_definition_builds_a_complete_pack(self):
        for path in sorted((ROOT / "skills/profile_creator/definitions").glob("*.json")):
            with self.subTest(path.name):
                result = engine.create(json.loads(path.read_text(encoding="utf-8")), self.tmp / path.stem)
                self.assertEqual((result["status"], result["standard"], result["depth"], result["local"]), ("PAQUETE_COMPLETO", "16/16", [], []))

    def test_a_profile_with_dimensions_declares_them_and_explains_them_to_the_model(self):
        folder = self.tmp / "programming_analyst_lf"
        slug = folder.name
        engine.create(json.loads((ROOT / f"skills/profile_creator/definitions/{slug}.json").read_text(encoding="utf-8")), folder)
        binding = json.loads((folder / engine.BINDING).read_text(encoding="utf-8"))
        schema, skill = folder / binding["runtime_schema"]["default"], folder / "SKILL.md"
        self.assertEqual(engine.failed(engine.measure(folder, slug)), [])
        text = skill.read_text(encoding="utf-8")
        # Explicado solo en una sección que no viaja al modelo: no cuenta.
        skill.write_text(text.replace("dimension_answers", "otro_campo") + "\n## Historia\n\n`dimension_answers`\n", encoding="utf-8")
        self.assertEqual(engine.measure(folder, slug)["dimensions"]["B16_DIMENSION_ANSWERS"]["code"], "DIMENSION_ANSWERS_NOT_EXPLAINED")
        skill.write_text(text, encoding="utf-8")
        document = json.loads(schema.read_text(encoding="utf-8"))
        del document["properties"]["dimension_answers"]
        schema.write_text(json.dumps(document), encoding="utf-8")
        self.assertEqual(engine.measure(folder, slug)["dimensions"]["B16_DIMENSION_ANSWERS"]["code"], "DIMENSION_ANSWERS_NOT_DECLARED")
        # A un perfil sin dimensiones no se le pide nada.
        self.assertEqual(engine.measure(folder, "otro_perfil")["dimensions"]["B16_DIMENSION_ANSWERS"]["code"], "NOT_ASSIGNED")

    def test_rules_can_check_each_element_and_filter_the_compared_list(self):
        from runtime_output import rule_errors
        document = {"items": [{"id": "a", "ok": True, "refs": ["x"]}, {"id": "b", "ok": False, "refs": []}], "known": ["x"], "blocked": ["b"]}
        rules = [{"code": "REF", "each": "items[]", "path": "refs[]", "op": "nonempty"},
                 {"code": "BLOCKED", "path": "items[].id", "op": "disjoint_from", "other": "blocked[]"}]
        self.assertEqual(sorted(rule_errors(document, rules)), ["BLOCKED", "REF"])

    def test_birth_checklist_counts_only_what_was_verified(self):
        recipe = engine.recipe("perfil")
        self.assertTrue(engine.birth_sql(recipe).startswith("select a.codigo_activo as code"))
        root = self.fake_repo()
        base = {i["id"]: True for i in recipe["items"] if i["source"] == "BASE"}
        declared = {f: DEFINITION["operation"][f] for f in ("channels", "skills", "responsibilities")}
        row = {"code": DEFINITION["profile_code"], "path": f"profiles/{SLUG}", **base, **declared}
        with patch.object(engine, "ROOT", root):
            damaged, other_channel, unknown = engine.birth_assets("perfil", [row, {**row, "channels": ["OTRO"]}, {"code": "SIN_DATOS"}])
        self.assertEqual([i["id"] for i in damaged["pending"]], ["PAQUETE"])
        self.assertEqual([i["id"] for i in other_channel["pending"]], ["PAQUETE", "CANAL"])
        self.assertEqual(len(unknown["pending"]), len(recipe["items"]))

    def test_every_birth_recipe_is_readable_by_the_same_engine(self):
        for kind in engine.birth_types():
            with self.subTest(kind=kind):
                recipe = engine.recipe(kind)
                sql, ids = engine.birth_sql(recipe), [i["id"] for i in recipe["items"]]
                self.assertEqual(len(ids), len(set(ids)))
                for item in recipe["items"]:
                    self.assertTrue(item["title"] and item["requires"] and item["resolved_by"])
                    self.assertEqual("sql" in item, item["source"] == "BASE")
                    self.assertEqual("files" in item, item["source"] == "ARCHIVOS")
                    self.assertEqual(f'"{item["id"]}"' in sql, item["source"] == "BASE")
                nothing = engine.birth_row(recipe, {"code": "SIN_DATOS"})
                self.assertEqual(len(nothing["pending"]), len(ids))

    def birth_repo(self):
        root = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, root)
        for path, text in {"skills/lista/SKILL.md": "x", "skills/lista/evals/caso.json": "{}", "skills/lista/manifest.json": '{"files": ["SKILL.md"]}',
                           "skills/incompleta/SKILL.md": "x", "skills/incompleta/manifest.json": '{"files": ["falta.py"]}',
                           "skills/suelta/SKILL.md": "x", "skills/_template/SKILL.md": "x",
                           "docs/harness/consumo/guia.md": "Usa `LISTA_LF` y `SIN_CATALOGO_LF`. Otra: INCOMPLETA_LF_VIEJA."}.items():
            (root / path).parent.mkdir(parents=True, exist_ok=True)
            (root / path).write_text(text, encoding="utf-8")
        return root

    def test_skill_registered_without_catalog_is_reported(self):
        """Caso real del 24/12/2026: skill publicada y registrada, sin fila en el catálogo."""
        recipe = engine.recipe("skill")
        base = {i["id"]: True for i in recipe["items"] if i["source"] == "BASE"}
        rows = [{"code": "LISTA_LF", "path": "skills/lista/SKILL.md", **base},
                {"code": "SIN_CATALOGO_LF", "path": "skills/lista", **base, "CONECTADA": False},
                {"code": "INCOMPLETA_LF", "path": "skills/incompleta", **base},
                {"code": "SOLO_BASE", "path": None, **base, **{f"{i}:aplica": False for i in ("PAQUETE", "PRUEBAS", "REGISTRO", "DOCUMENTADA")}}]
        with patch.object(engine, "ROOT", self.birth_repo()):
            report = {x["code"]: x for x in engine.birth_assets("skill", rows)}
        pending = {code: [i["id"] for i in x["pending"]] for code, x in report.items()}
        self.assertEqual(pending["LISTA_LF"], [])
        self.assertEqual(pending["SIN_CATALOGO_LF"], ["CONECTADA"])
        self.assertEqual(pending["INCOMPLETA_LF"], ["PAQUETE", "PRUEBAS", "DOCUMENTADA"])
        self.assertEqual(report["SOLO_BASE"]["done"], "6/6")
        self.assertIn("CONECTADA", pending["suelta"])
        self.assertNotIn("_template", report)

    def test_reference_must_exist_in_the_repository(self):
        root = self.birth_repo()
        check = {"ref": "docs"}
        with patch.object(engine, "ROOT", root):
            for value, expected in (("github://a/b@123/skills/lista/SKILL.md#x", True), ("github://a/b/blob/123/skills/lista/SKILL.md", True),
                                    ("skills/lista/SKILL.md", True), (True, True), ("github://a/b/pull/1", False),
                                    ("texto libre", False), ("../fuera", False), (None, False), (False, False)):
                with self.subTest(value=value):
                    self.assertIs(engine.files_ok(check, None, {"code": "X", "docs": value}), expected)


if __name__ == "__main__":
    unittest.main()
