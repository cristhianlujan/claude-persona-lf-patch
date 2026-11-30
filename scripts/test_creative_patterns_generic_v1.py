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

    def test_live_saly_project_code(self):
        tokens = {v:"#123456" for v in p.THEME_ROLES["SALY"].values()}
        self.assertEqual(p.theme_of({"business":"SALY-001","tokens":tokens}),
                         p.theme_of({"business":"SALY","tokens":tokens}))
    def test_access_styles(self):
        t = {**self.t, "tint":"#eeeeee", "line":"#cccccc"}
        items = [{"icon":"home","label":"Uno","detail":"Detalle uno"},
                 {"icon":"user","label":"Dos","detail":"Detalle dos"}]
        outputs = [p.b_access(items,t,2,True,s) for s in p.ACCESS_STYLES]
        self.assertEqual(len(set(outputs)),6)
        for output in outputs:
            for v in ("Uno","Dos","Detalle uno","Detalle dos"):
                self.assertIn('data-literal="'+v+'"',output)
        with self.assertRaisesRegex(ValueError,"RENDER_ACCESS_STYLE_UNKNOWN"):
            p.b_access(items,t,2,True,"inventado")
    def test_nav_labels(self):
        output = p.b_nav("green","gray",[{"icon":"home","label":"Inicio"},{"icon":"user","label":"Perfil"}],1)
        self.assertIn('data-literal="Inicio"', output)
        self.assertEqual(output.count("aria-current=page"),1)
    def test_selection_rich_grid(self):
        items = [{"key":"a","label":"Básico","value":"1","detail":"Detalle"},
                 {"key":"b","label":"Avanzado","value":"2"}]
        output = p.b_options(items,"b","green","white",columns=2)
        self.assertEqual(output.count('aria-checked="true"'),1)
        self.assertEqual(output.count('aria-checked="false"'),1)
        self.assertIn("repeat(2,minmax(0,1fr))",output)
        self.assertNotIn("scroll",output)
        self.assertIn('data-literal="Detalle"',output)
        with self.assertRaisesRegex(ValueError,"RENDER_SELECTION_UNKNOWN"):
            p.b_options(items,"missing","green","white",columns=2)
    def generic_spec(self):
        return {
            "business":"LF", "layout":"APP_HOME_GENERIC_V1", "width":390,"height":844,
            "cta_bg":"#008200","cta_fg":"#FFFFFF",
            "tokens":{v:"#123456" for v in p.THEME_ROLES["LF"].values()},
            "copy":{"Title":"Panel","Label":"Estado","Value":"Listo","CTA":"Continuar",
                    "Row":"Pendiente","Access":"Cuenta","Banner":"Información","Nav":"Inicio",
                    "Option":"Seleccionable"},
            "components":{"title_key":"Title","hero":{"label_key":"Label","value_key":"Value"},
                          "rows":[{"icon":"clock","copy_key":"Row"}],
                          "access":{"items":[{"icon":"user","label":"Cuenta"}]},
                          "banner":{"title":"Información"},
                          "navigation":{"items":[{"icon":"home","label":"Inicio"}]},
                          "selection":{"items":[{"key":"a","label":"Seleccionable"}],"selected":"a"}}
        }
    def test_generic_home_locked_copy(self):
        spec = self.generic_spec()
        outputs = []
        for variant in p.HOME_STYLES:
            output, literals = p.build(spec,"testlogo",variant)
            for v in spec["copy"].values():
                self.assertIn('data-literal="'+v+'"',output)
                self.assertIn(v,literals)
            outputs.append(output)
        self.assertEqual(len(set(outputs)),3)
        spec["components"]["banner"]["title"] = "Texto no autorizado"
        with self.assertRaisesRegex(ValueError,"RENDER_COMPONENT_COPY_UNSEALED"):
            p.build(spec,"testlogo","MINIMAL")
    def test_generic_home_optional_cta(self):
        spec = self.generic_spec()
        del spec["copy"]["CTA"]
        output,_=p.build(spec,"testlogo","MINIMAL")
        self.assertNotIn('id="cta"',output)
        spec["components"]["hero"]["label_key"]="missing"
        with self.assertRaisesRegex(ValueError,"RENDER_HOME_HERO_COPY_MISSING"):
            p.build(spec,"testlogo","MINIMAL")

    def test_v3_sealed_visual_and_literal_count(self):
        spec = self.generic_spec()
        spec["schema_version"] = "SALY_RENDER_SPEC_V3"
        spec["visual"] = {"components": spec.pop("components")}
        html, literals = p.build(spec,"testlogo","BENTO")
        self.assertEqual(literals, list(spec["copy"].values()))
        self.assertIn('data-literal="Seleccionable"', html)
        spec["components"] = {}
        with self.assertRaisesRegex(ValueError,"RENDER_VISUAL_CONFIG_CONFLICT"):
            p.build(spec,"testlogo","BENTO")
        spec["visual"] = {}
        with self.assertRaisesRegex(ValueError,"RENDER_VISUAL_CONFIG_UNSEALED"):
            p.build(spec,"testlogo","BENTO")

if __name__ == "__main__":
    unittest.main()
