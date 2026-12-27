"""Run the guide's actual bootstrap, inheritance and composition checks."""
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image, ImageFont


class ChecklistTest(unittest.TestCase):
    def setUp(self):
        root = Path(__file__).resolve().parents[1]
        docs = sorted((root / "docs/saly_p5/chatgpt").glob("guia_*.md"))
        self.guides = [p.read_text(encoding="utf-8") for p in docs]
        text = self.guides[2]
        self.assertLess(text.index("congelar("), text.index("## Prompt"))
        self.assertNotIn("Muestra `pieza.png` y revisa", text)
        self.assertNotIn("escribe: sigue", text)
        self.bootstrap = text.split("```py\n")[1].split("\n```")[0]
        self.scope = dict(guias=self.guides, programa=(root/"scripts/saly_p5_chat_delivery_v1.py").read_bytes())
        exec(self.bootstrap, self.scope)
        exec(text.split("```python\n")[1].split("\n```")[0], self.scope)
        self.plan = dict(logo=[800, 1100, 150], accion="#008200", capas={
            role: dict(texto="Test", lineas=["Test"], peso=400, px=30, color="#081631",
                       borde="left", caja=[64, 110 + 130*i, 560, 80], espacio=4, tratamiento="OUTLINE")
            for i, role in enumerate(("headline", "cta", "helper"))})
        self.plan.update(situation_id="SIT-GAS", campaign="POSICIONAMIENTO")
        self.src, _, _, self.vis = self.scope["fuentes"](self.guides, "brief", self.plan)
        self.criteria = [dict(id=k, origen=[k], etapa=9, vista="foto", modo="juicio", requisito=v, aplicabilidad="test",
                              esperado=v, tolerancia=None, metodo="test", evidencia="test", correccion="test")
                         for k, (v, active) in self.src.items() if not k[0].isdigit()]
        for c in self.criteria:
            if c["id"].startswith("campaña/"):
                c["esperado"] = c["requisito"]["expected"]
        self.contrast = next(k for k,(v,_) in self.src.items()
                             if str(v).startswith("**Contraste obligatorio"))
        self.criteria[0]["origen"].append(self.contrast)
        self.files = {400: Path(__file__)}
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.photo = Path(self.tmp.name) / "foto.png"
        self.file = self.photo.with_name("pieza.png")
        Image.new("RGB", (1080, 1350), "white").save(self.photo)

    def freeze(self):
        return self.scope["congelar"](self.guides, "brief", self.criteria, self.plan, self.files)

    def test_campaign(self):
        import sys
        sys.path.insert(0, str(Path(__file__).resolve().parent))
        self.addCleanup(sys.path.pop, 0)
        import saly_creative_situations_v1 as sit
        bank = sit.load_bank()
        for sid in ("SIT-GAS", "SIT-TAXI"):
            self.plan["situation_id"] = sid
            source = self.scope["fuentes"](self.guides, "Post", self.plan)[0]
            response = dict(situation_id=sid, brief={"tono": {"value": "Claro", "quote": None}})
            chosen = sit.campaign_brief(response, bank)
            rules = sit.campaign_requirements(bank, sid)
            self.assertTrue(rules)
            for key, rule in rules.items():
                self.assertIn(rule["expected"], chosen["brief"]["tono"]["value"])
                record, required = source["campaña/" + key]
                self.assertTrue(required and sid in record["situations"])
                self.assertEqual({k: record[k] for k in rule}, rule)
            self.assertEqual(sit.campaign_brief(response, bank, "APRENDIZAJE"), response)
            self.assertEqual(sit.campaign_brief(response, bank, internal=True), response)
            self.assertEqual(response["brief"]["tono"]["value"], "Claro")
        self.assertFalse(sit.campaign_requirements(bank, "SIT-MEDICINA"))
        self.plan["campaign"] = "APRENDIZAJE"
        self.assertFalse(any(k.startswith("campaña/") for k in
                             self.scope["fuentes"](self.guides, "Post", self.plan)[0]))
        self.plan["campaign"] = "POSICIONAMIENTO"
        # Each inherited requirement must be separately evidenced, including degree of expression.
        required = [c for c in self.criteria if c["id"].startswith("campaña/")]
        self.assertGreaterEqual(len(required), 2)
        original = self.criteria
        for criterion in required:
            self.criteria = [c for c in original if c["id"] != criterion["id"]]
            with self.assertRaisesRegex(ValueError, "Falta criterio de campaña"):
                self.freeze()
        self.criteria = original
        self.criteria = [c for c in self.criteria if not c["id"].startswith("campaña/")]
        with self.assertRaisesRegex(ValueError, "Falta criterio de campaña"):
            self.freeze()
        bank["campaign_brief"]["rules"][0]["expected"] = "Otra dirección"
        self.assertIn("Otra dirección", sit.campaign_brief(response, bank)["brief"]["tono"]["value"])

    def test_authority(self):
        with self.assertRaisesRegex(ValueError, "sin acreditar"):
            self.freeze()
        self.criteria[0]["obligatorio"] = False
        with self.assertRaisesRegex(ValueError, "manual"):
            self.freeze()
        del self.criteria[0]["obligatorio"]
        self.criteria.append(self.criteria[0])
        with self.assertRaisesRegex(ValueError, "repetido"):
            self.freeze()
        self.criteria.pop()
        self.criteria = [c for c in self.criteria if c["id"] != "Tipografía"]
        with self.assertRaisesRegex(ValueError, "cobertura"):
            self.freeze()
        self.guides[1] += "alterada"
        with self.assertRaisesRegex(ValueError, "Fuentes distintas"):
            exec(self.bootstrap, self.scope)

    def test_missing_visual_contrast(self):
        self.criteria[0]["origen"].remove(self.contrast)
        with self.assertRaisesRegex(ValueError, "Falta contraste"):
            self.freeze()

    def test_delivery(self):
        # Synthetic face only for the portable CI fixture. Production rejects these bytes above.
        with patch.dict(self.scope, font=lambda *a: (ImageFont.load_default(), "fixture")):
            self.exercise()

    def test_installed_inter(self):
        folder = Path("/usr/share/fonts/truetype/artifacts/inter")
        if not (folder/"Inter_400Regular.ttf").exists():
            self.skipTest("Inter unavailable on this runner")
        self.files = {400: folder/"Inter_400Regular.ttf"}
        self.exercise()

    def exercise(self):
        self.criteria[0]["origen"].append("rol/label")
        next(c for c in self.criteria if c["id"] == "rol/headline").update(
            modo="literal", vista="texto", esperado="Test")
        version = self.freeze()
        spec = json.loads(version)
        active = {c["id"]: c["obligatorio"] for c in spec["criterios"]}
        self.assertTrue(active["pedido"])
        self.assertFalse(active["rol/label"])
        self.plan["capas"]["label"] = dict(self.plan["capas"]["headline"], caja=[64, 700, 560, 80])
        other = self.freeze()
        self.assertNotEqual(version, other)
        self.assertTrue(next(c for c in json.loads(other)["criterios"] if c["id"] == "rol/label")["obligatorio"])
        close = self.scope["cerrar"]
        receipt = self.scope["componer"](version, 1, self.photo, self.file, self.files, close)
        self.assertNotEqual(receipt["foto"], receipt["archivo"])
        receipt = json.loads(json.dumps(receipt))  # resume from the persisted receipt
        facts = {k: dict(vista=k, zona="centro", observado="Test") for k in ("foto","texto","pieza")}
        observe, compare = self.scope["observar"], self.scope["comparar"]
        reading = observe(receipt, facts)
        with self.assertRaises(ValueError):
            observe(receipt, dict(facts, foto=dict(facts["foto"], estado="PASS")))
        with self.assertRaises(ValueError):
            compare(reading, "Test", ["foto"], "test", True, "contradicción")
        def match(expected, view):
            return compare(reading, expected, [view], "synthetic fixture", True, None)
        results = {c["id"]: match(c["esperado"], c["vista"]) for c in spec["criterios"]}
        judge = {key: match(spec["reglas"][key], "pieza") for key in self.vis}

        def check(snapshot=reading):
            return self.scope["entrega"](version, 1, self.file, results, receipt, judge,
                                         self.photo, self.files, close, snapshot)

        self.assertEqual(check(), "PASS")
        self.assertEqual(check(None), "BLOCK")
        facts["foto"]["observado"] = "otro"
        self.assertEqual(check(observe(receipt, facts)), "BLOCK")
        row = results["pedido"]
        for change in (dict(estado="PASS", evidencia="contradicción"), dict(razon=""),
                       dict(esperado="otro"), dict(lectura="otra"), dict(observado=[]),
                       dict(coincide=False, brecha="falta"), dict(referencias=["desconocido"])):
            results["pedido"] = dict(row, **change)
            self.assertEqual(check(), "BLOCK")
        results["pedido"] = match(row["esperado"], "texto")
        self.assertEqual(check(), "BLOCK")
        results["pedido"] = row
        for value in (None, False):
            judge[self.vis[0]] = compare(reading, spec["reglas"][self.vis[0]], ["pieza"],
                                         "synthetic fixture", value, "missing")
            self.assertEqual(check(), "BLOCK")
        judge[self.vis[0]] = match(spec["reglas"][self.vis[0]], "pieza")
        facts["texto"]["observado"] = "diferente"
        altered = observe(receipt, facts)
        saved = reading
        reading = altered
        alt = {c["id"]: match(c["esperado"], c["vista"]) for c in spec["criterios"]}
        vis = {k: match(spec["reglas"][k], "pieza") for k in self.vis}
        self.assertEqual(self.scope["entrega"](version, 1, self.file, alt, receipt, vis,
                                               self.photo, self.files, close, altered), "BLOCK")
        reading = saved
        results["rol/headline"] = match("diferente", "texto")
        self.assertEqual(check(), "BLOCK")
        results["rol/headline"] = match("Test", "texto")
        self.assertEqual(check(), "PASS")
        Image.new("RGB", (1080, 1350), "white").save(self.file)
        self.assertEqual(check(), "BLOCK")
