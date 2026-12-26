"""Exercise the checklist embedded in the generated chat guide."""
import tempfile
import unittest
from pathlib import Path

from PIL import Image


class ChecklistTest(unittest.TestCase):
    def test_dynamic_delivery(self):
        guide = Path(__file__).resolve().parents[1] / "docs/saly_p5/chatgpt/guia_3_imagen.md"
        text = guide.read_text(encoding="utf-8")
        self.assertLess(text.index("def congelar"), text.index("## Prompt"))
        self.assertNotIn("Muestra `pieza.png` y revisa", text)
        self.assertNotIn("escribe: sigue", text)
        scope = {}
        exec(text.split("```py\n")[1].split("\n```")[0], scope)
        exec(text.split("```python\n")[1].split("\n```")[0], scope)
        freeze, check = scope["congelar"], scope["entrega"]
        base = dict(id="logo", origen=["marca"], etapa=9, requisito="logo oficial",
                    aplicabilidad="marca", esperado="activo", metodo="comparar",
                    evidencia="recorte", correccion="montar", obligatorio=True, tolerancia=None)
        other = dict(base, id="texto", origen=["pedido"], esperado="mi frase")
        req = {"marca": True, "pedido": True}
        with self.assertRaises(ValueError):
            freeze(req, [base], "plano")
        with self.assertRaises(ValueError):
            freeze(req, [base, other, other], "plano")
        with self.assertRaises(ValueError):
            freeze(req, [base, dict(other, obligatorio=False)], "plano")
        first = freeze({"marca": True}, [base], "plano")
        second = freeze(req, [base, other], "plano")
        self.assertNotEqual(first, second)
        with tempfile.TemporaryDirectory() as folder:
            file = Path(folder) / "pieza.png"
            Image.new("RGB", (1080, 1350)).save(file)
            original = scope["huella"](file)
            receipt = scope["cerrar"](file, file, [800, 1100, 150])
            self.assertNotEqual(original, receipt)
            row = dict(version=first, intento=1, archivo=scope["huella"](file),
                       estado="PASS", evidencia="synthetic")
            self.assertEqual(check(first, 1, file, {"logo": row}, receipt), "PASS")
            self.assertEqual(check(second, 1, file, {"logo": row}, receipt), "BLOCK")
            valid = dict(row, version=second)
            for change in (dict(estado="NO VERIFICADO"), dict(estado="DEFECTO"),
                           dict(evidencia=""), dict(intento=2), dict(version=first)):
                result = {"logo": dict(valid, **change), "texto": valid}
                self.assertEqual(check(second, 1, file, result, receipt), "BLOCK")
            result = {"logo": valid, "texto": valid}
            self.assertEqual(check(second, 1, file, result, receipt), "PASS")
            self.assertEqual(check(second, 1, file, result, original), "BLOCK")
            Image.new("RGB", (1080, 1350), "white").save(file)
            self.assertEqual(check(second, 1, file, result, receipt), "BLOCK")
