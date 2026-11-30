"""Regression tests for generic creative components (no production access)."""
import unittest
import creative_patterns_v1 as p

class GenericPatterns(unittest.TestCase):
    def setUp(self):
        self.t = {"accent": "#008200", "surface": "#ffffff"}
    def test_legacy_navigation(self):
        self.assertEqual(p.b_nav("green", "gray"), p.b_nav("green", "gray", ["home", "clock", "grid", "user"], 0))
    def test_navigation_parameters(self):
        output = p.b_nav("green", "gray", ["home", "user"], 1)
        self.assertEqual(output.count("<svg"), 2)
        self.assertLess(output.index('stroke="gray"'), output.index('stroke="green"'))
        with self.assertRaises(ValueError):
            p.b_nav("green", "gray", ["home"], 1)
    def test_access_literals(self):
        output = p.b_access([{"icon":"home","label":"Cuenta <1>","detail":"Detalle"}], self.t, 2, True)
        self.assertIn("Cuenta &lt;1&gt;", output)
        self.assertIn('data-literal="Detalle"', output)
        self.assertIn("repeat(2,minmax(0,1fr))", output)
    def test_banner_literals(self):
        output = p.b_banner("Título", self.t, "Detalle", "Acción", "star")
        for literal in ("Título", "Detalle", "Acción"):
            self.assertIn('data-literal="'+literal+'"', output)
    def test_selection_nonmonetary(self):
        output = p.b_options([("a","Alta Prioridad",("Alta","Prioridad")),("b","Baja Prioridad",("Baja","Prioridad"))],"a","green","white")
        self.assertEqual(output.count('class="opt sel"'), 1)
        self.assertIn("Alta Prioridad", output)
    def test_custom_theme(self):
        roles = {k:"test."+k for k in p.THEME_ROLES["SALY"]}
        tokens = {v:"#123456" for v in roles.values()}
        spec = {"business":"NEW","theme_roles":roles,"theme_shape":p.THEME_SHAPE["SALY"],"tokens":tokens}
        self.assertEqual(p.theme_of(spec)["ink"], "#123456")
        with self.assertRaises(SystemExit):
            p.theme_of({"business":"UNKNOWN"})
        del tokens[roles["ink"]]
        with self.assertRaises(SystemExit):
            p.theme_of(spec)
    def test_registries(self):
        self.assertIn("HOME_COMPACTO_V1", p.RECIPES)
        self.assertIs(p.COMPONENTS["selection"], p.b_options)
        self.assertIs(p.COMPONENTS["navigation"], p.b_nav)

if __name__ == "__main__":
    unittest.main()
