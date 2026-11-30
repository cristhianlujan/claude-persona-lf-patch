"""Tarjetas orientativas (guide_card B/C/D/E) e informativas (info_split A/D)."""
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import creative_patterns_v1 as p  # noqa: E402

T = {r: "#123456" for r in p.THEME_ROLES["SALY"]}
T.update(p.THEME_SHAPE["SALY"])


class GuideInfoTest(unittest.TestCase):
    def test_guide_styles_declare_literals(self):
        for style in p.GUIDE_STYLES:
            action = "Ver explicación" if style in ("C", "E") else None
            html = p.b_guide("¿Cómo se calcula mi disponible?", "Conoce los factores.", T, style=style, action=action)
            self.assertIn('data-literal="¿Cómo se calcula mi disponible?"', html)
            self.assertIn('data-literal="Conoce los factores."', html)
            if action:
                self.assertIn('data-literal="Ver explicación"', html)
            self.assertNotIn("#0", html.replace("#123456", ""))  # sin colores escritos a mano

    def test_guide_rejects_unknown_style_and_missing_action(self):
        with self.assertRaisesRegex(ValueError, "RENDER_GUIDE_STYLE_INVALID"):
            p.b_guide("a", "b", T, style="Z")
        for style in ("C", "E"):
            with self.assertRaisesRegex(ValueError, "RENDER_GUIDE_ACTION_REQUIRED"):
                p.b_guide("a", "b", T, style=style)

    def test_info_split(self):
        items = [{"label": "Disponible para adelantar", "value": "S/ 590.00"},
                 {"label": "Próximo descuento", "value": "28 de noviembre"}]
        for style in p.INFO_STYLES:
            html = p.b_info_split(items, T, style=style)
            for v in ("Disponible para adelantar", "S/ 590.00", "Próximo descuento", "28 de noviembre"):
                self.assertIn(f'data-literal="{v}"', html)
        self.assertEqual(p.INFO_STYLES, ("A", "D", "B2", "B3"))
        with self.assertRaisesRegex(ValueError, "RENDER_INFO_STYLE_INVALID"):
            p.b_info_split(items, T, style="B1")
        with self.assertRaisesRegex(ValueError, "RENDER_INFO_ITEMS_INVALID"):
            p.b_info_split(items[:1], T)

    def test_action_card(self):
        for style in p.ACTION_STYLES:
            for module in p.ACTION_MODULES:
                html = p.b_action_card("Saly Rewards", "Participa en sorteos.", T, style=style, module=module,
                                       action="Ingresar" if style == "B" else None)
                self.assertIn('data-literal="Saly Rewards"', html)
                self.assertNotIn("#0", html.replace("#123456", ""))
        with self.assertRaisesRegex(ValueError, "RENDER_ACTION_STYLE_INVALID"):
            p.b_action_card("a", "b", T, style="C")
        with self.assertRaisesRegex(ValueError, "RENDER_ACTION_ACTION_REQUIRED"):
            p.b_action_card("a", "b", T, style="B")
        with self.assertRaisesRegex(ValueError, "RENDER_ACTION_MODULE_INVALID"):
            p.b_action_card("a", "b", T, module="pink")
        self.assertIs(p.COMPONENTS["action_card"], p.b_action_card)

    def test_promo_card(self):
        for style in p.PROMO_STYLES:
            for dismissible in (False, True):
                html = p.b_promo_card("Beneficios exclusivos", "Descubre las promociones.", "Ver beneficios", T,
                                      style=style, dismissible=dismissible)
                for v in ("Beneficios exclusivos", "Descubre las promociones.", "Ver beneficios"):
                    self.assertIn(f'data-literal="{v}"', html)
                self.assertNotIn("#0", html.replace("#123456", ""))
        with self.assertRaisesRegex(ValueError, "RENDER_PROMO_STYLE_INVALID"):
            p.b_promo_card("a", "b", "c", T, style="E")
        with self.assertRaisesRegex(ValueError, "RENDER_PROMO_MODULE_INVALID"):
            p.b_promo_card("a", "b", "c", T, module="pink")
        self.assertIs(p.COMPONENTS["promo_card"], p.b_promo_card)

    def test_registered_as_components(self):
        self.assertIs(p.COMPONENTS["guide_card"], p.b_guide)
        self.assertIs(p.COMPONENTS["info_split"], p.b_info_split)


if __name__ == "__main__":
    unittest.main()
