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
        self.src, _, _, self.vis = self.scope["fuentes"](self.guides, "brief", self.plan)
        self.criteria = [dict(id=k, origen=[k], etapa=9, requisito=v, aplicabilidad="test",
                              esperado=v, tolerancia=None, metodo="test", evidencia="test", correccion="test")
                         for k, (v, active) in self.src.items() if not k[0].isdigit()]
        self.files = {400: Path(__file__)}
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.photo = Path(self.tmp.name) / "foto.png"
        self.file = self.photo.with_name("pieza.png")
        Image.new("RGB", (1080, 1350), "white").save(self.photo)

    def freeze(self):
        return self.scope["congelar"](self.guides, "brief", self.criteria, self.plan, self.files)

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
        row = dict(version=receipt["version"], intento=1, archivo=receipt["archivo"],
                   estado="PASS", evidencia="synthetic")
        results = {k: dict(row) for k in active}
        judge = {key: dict(row) for key in self.vis}

        def check():
            return self.scope["entrega"](version, 1, self.file, results, receipt, judge,
                                         self.photo, self.files, close)

        self.assertEqual(check(), "PASS")
        for change in (dict(estado="NO VERIFICADO"), dict(estado="DEFECTO"),
                       dict(evidencia=""), dict(intento=2), dict(version=other)):
            results["Tipografía"] = dict(row, **change)
            self.assertEqual(check(), "BLOCK")
        results["Tipografía"] = row
        judge[self.vis[0]]["estado"] = "DEFECTO"
        self.assertEqual(check(), "BLOCK")
        judge[self.vis[0]]["estado"] = "PASS"
        Image.new("RGB", (1080, 1350), "white").save(self.file)
        self.assertEqual(check(), "BLOCK")
