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

    def test_skin_aprobada_saly(self):
        man = p.skin_ill_manifest()["concepts"]
        for concept in ("en_proceso", "verificacion", "adelanto", "error", "exito"):
            self.assertGreaterEqual(len(man[concept]), 2)
            picks = {p.skin_ill(concept, f"pedido-{k}") for k in range(40)}
            self.assertEqual(len(picks), len(man[concept]))  # varía entre pedidos
            self.assertEqual(p.skin_ill(concept, "x"), p.skin_ill(concept, "x"))  # determinista
        self.assertIsNone(p.skin_ill("concepto-inexistente", "x"))
        blocks, deco = p.apply_skin("FLOW_TIMELINE_V1", {"order_id": 1}, ['<div class="title" data-literal="T">T</div>',
                                                                          '<div class="sub" data-literal="S">S</div>', "<x></x>"])
        self.assertIn('class="sk-top"', blocks[0])
        self.assertEqual(len(blocks), 2)
        self.assertNotIn("sk-blob", deco)  # especificación del Home: sin círculos ni ondas
        self.assertIn("#F5FAFA", deco)
        t = {"accent": "#008200", "ink": "#0F172A", "surface": "#FFFFFF"}
        legacy = p.b_nav("#008200", "#0F172A")
        out = p.apply_skin_fixed({"copy": {}}, t, [legacy])[0]
        self.assertIn("aria-current=page", out)
        self.assertIn("width:48px;height:4px", out)
        self.assertNotIn("data-literal", out)  # sin Nav1..4 en el pedido no se inventan nombres
        named = p.apply_skin_fixed({"copy": {"Nav1": "Inicio", "Nav2": "Historial", "Nav3": "Explorar", "Nav4": "Perfil"}}, t, [legacy])[0]
        self.assertIn('data-literal="Historial"', named)
        res, _ = p.apply_skin("FLOW_RESULT_V1", {"visual": {"icon": "error"}}, ['<div class="ring" x><svg></svg></div>'])
        self.assertIn('class="sk-ill err"', res[0])
        self.assertEqual(p.SKIN_BUSINESSES, ("SALY",))

    def test_frame_iphone(self):
        import sys, pathlib
        sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
        import saly_creative_render_v1 as r
        from PIL import Image
        for size in ((390, 844), (1086, 1448)):
            out = r.frame_iphone(Image.new("RGB", (size[0] * 2, size[1] * 2), (255, 0, 0)), size, "#F5F7F7", "#081631")
            self.assertEqual(out.size, size)
            self.assertEqual(out.getpixel((2, 2)), (245, 247, 247))
            self.assertEqual(out.getpixel((size[0] // 2, size[1] // 2)), (255, 0, 0))
        self.assertEqual(r.FRAME_BUSINESSES, ("SALY",))

    def test_tx_summary(self):
        rows = [{"label": "Monto solicitado", "value": "S/ 299.00"}, {"label": "Comisión", "value": "S/ 6.00"}]
        tot = {"label": "Total a descontar", "value": "S/ 305.00"}
        for st in p.TX_STYLES:
            html = p.b_tx_summary(rows, tot, T, style=st, sum_symbol=(st == "C"))
            for v in ("Monto solicitado", "S/ 299.00", "Comisión", "S/ 6.00", "Total a descontar", "S/ 305.00"):
                self.assertIn(v, html)
        self.assertIn(">+<", p.b_tx_summary(rows, tot, T, style="C", sum_symbol=True))
        self.assertNotIn(">+<", p.b_tx_summary(rows, tot, T, style="C"))
        for kw, code in (({"style": "E"}, "RENDER_TX_STYLE_INVALID"),
                         ({"style": "A", "sum_symbol": True}, "RENDER_TX_SUM_SYMBOL_ONLY_C")):
            with self.assertRaisesRegex(ValueError, code):
                p.b_tx_summary(rows, tot, T, **kw)
        with self.assertRaisesRegex(ValueError, "RENDER_TX_MODULAR_NEEDS_TWO_ROWS"):
            p.b_tx_summary(rows[:1], tot, T, style="C")
        with self.assertRaisesRegex(ValueError, "RENDER_TX_ROWS_INVALID"):
            p.b_tx_summary([{"label": "x"}], tot, T)
        self.assertIs(p.COMPONENTS["tx_summary"], p.b_tx_summary)

    def test_slot_labels_and_white_hero(self):
        items = [("wallet", "#1", "#2"), ("clock", "#1", "#2"), ("star", "#1", "#2"), ("grid", "#1", "#2")]
        names = ["Mi disponible", "Cuándo me descuentan", "Saly Rewards", "Más opciones"]
        html = p.b_slot(items, names)
        for n in names:
            self.assertIn(f'data-literal="{n}"', html)
        self.assertNotIn("data-literal", p.b_slot(items))  # sin nombres: igual que antes
        with self.assertRaisesRegex(ValueError, "RENDER_SLOT_LABELS_COUNT"):
            p.b_slot(items, names[:3])
        self.assertEqual(p._access_labels({"Saludo": "x"}), None)
        self.assertEqual(p._access_labels({f"Acceso{i}": n for i, n in enumerate(names, 1)}), names)
        with self.assertRaises(SystemExit):
            p._access_labels({"Acceso1": "a"})
        t = {k: "#%06X" % i for i, k in enumerate(p.THEME_ROLES["SALY"], 1)}
        css = p.skin_css(t, "#008200") if "skin_css" in dir(p) else ""
        self.assertIn(".skin .card.halo{background:" + t["surface"] + "}", css)

    def test_system_notice(self):
        for style in p.NOTICE_STYLES:
            for tone in p.NOTICE_TONES:
                html = p.b_system_notice("Tu adelanto está en proceso", "S/ 299.00 · Abono estimado en 10 min", T,
                                         action="Ver seguimiento", style=style, tone=tone)
                for v in ("Tu adelanto está en proceso", "S/ 299.00 · Abono estimado en 10 min", "Ver seguimiento"):
                    self.assertIn(f'data-literal="{v}"', html)
                self.assertNotIn("box-shadow", html)  # aviso, no tarjeta: sin sombra
                self.assertNotIn("border-radius:16px", html)
                self.assertIn("<svg", html)
        self.assertNotIn("Ver", p.b_system_notice("a", "b", T))
        for kw, code in (({"style": "AV-04"}, "RENDER_NOTICE_STYLE_INVALID"), ({"tone": "ok"}, "RENDER_NOTICE_TONE_INVALID")):
            with self.assertRaisesRegex(ValueError, code):
                p.b_system_notice("a", "b", T, **kw)
        self.assertIs(p.COMPONENTS["system_notice"], p.b_system_notice)

    def test_home_saly_v2_owner_reference(self):
        base = {"Saludo": "Hola, Cristhian", "Disponible": "Disponible para adelantar", "Monto": "S/ 575.00",
                "CTA": "Solicitar adelanto", "Descuento": "Próximo descuento", "DescuentoFecha": "28 de nov.",
                "Acceso1": "Mi disponible", "Acceso2": "Mis adelantos", "Acceso3": "Saly Plus", "Acceso4": "Saly Rewards",
                "Nav1": "Inicio", "Nav2": "Historial", "Nav3": "Explorar", "Nav4": "Perfil"}
        roles = p.THEME_ROLES["SALY"]
        spec = dict(layout="HOME_SALY_V2", business="SALY-001", copy=dict(base), visual={}, width=390, height=844,
                    cta_bg="#008200", cta_fg="#FFFFFF", tokens={v: "#123456" for v in roles.values()})
        doc, lits = p.build(spec, "x", "A")
        for v in base.values():
            self.assertIn(f'data-literal="{v}"', doc)
        self.assertNotIn('class="notice"', doc)  # sin claves de aviso no hay aviso
        spec["copy"].update({"Aviso": "Tu adelanto está en proceso", "AvisoDetalle": "Estamos procesando tu abono de S/ 299.00.",
                             "AvisoAccion": "Ver estado"})
        doc, _ = p.build(spec, "x", "A")
        self.assertIn('class="notice"', doc)
        for k in ("Aviso", "AvisoDetalle", "AvisoAccion"):
            self.assertIn(f'data-literal="{spec["copy"][k]}"', doc)
        for drop in ("AvisoAccion", "Acceso3", "Nav2", "Monto"):
            bad = dict(spec, copy={k: v for k, v in spec["copy"].items() if k != drop})
            with self.assertRaises(SystemExit):
                p.build(bad, "x", "A")

    def test_skin_v2_all_saly_screens(self):
        blocks, _ = p.apply_skin("FLOW_RESULT_V1", {"visual": {"icon": "processing"}}, [p.b_status("#081631"), "<div>x</div>"])
        self.assertIn("<svg", blocks[0])
        self.assertNotIn("<i></i><b></b>", blocks[0])
        css = p.skin_css({k: "#%06X" % i for i, k in enumerate(p.THEME_ROLES["SALY"], 1)}, "#008200", "#00C853")
        self.assertIn(".skin .cta{font-weight:600}", css)  # botón sólido (especificación del Home 01/12/2026)
        self.assertNotIn("linear-gradient(180deg,color-mix", css)

    def test_status_card(self):
        amt = {"label": "Monto solicitado", "value": "S/ 299.00"}
        for kind in p.STATUS_KINDS:
            for state in p.STATUS_STATES:
                kw = {}
                if kind == "ALT-02":
                    kw = {"action": "Volver a intentar", "secondary": "Contactar con soporte"}
                elif kind in ("EST-01", "EST-02"):
                    kw = {"amount": amt}
                html = p.b_status_card("Adelanto en proceso", "Estamos procesando tu solicitud.", T,
                                       kind=kind, state=state, **kw)
                for v in ["Adelanto en proceso", "Estamos procesando tu solicitud."] + [
                        x for x in kw.get("amount", {}).values()] + [x for k, x in kw.items() if k != "amount"]:
                    self.assertIn(f'data-literal="{v}"', html)
                self.assertNotIn("#0", html.replace("#123456", ""))  # sin colores escritos a mano
                self.assertIn("<svg", html)  # el estado nunca va solo por color: siempre lleva ícono
        for kw, code in (({"kind": "EST-09"}, "RENDER_STATUS_KIND_INVALID"),
                         ({"state": "ok"}, "RENDER_STATUS_STATE_INVALID"),
                         ({"kind": "ALT-02"}, "RENDER_STATUS_ACTION_REQUIRED"),
                         ({"kind": "ALT-01", "action": "Ir"}, "RENDER_STATUS_ALERT_NO_ACTIONS"),
                         ({"amount": {"label": "x"}}, "RENDER_STATUS_AMOUNT_INVALID")):
            with self.assertRaisesRegex(ValueError, code):
                p.b_status_card("a", "b", T, **kw)
        ill = "data:image/png;base64,AAAA"
        self.assertIn(ill, p.b_status_card("a", "b", T, kind="EST-01", state="success", ill_src=ill))
        self.assertIs(p.COMPONENTS["status_card"], p.b_status_card)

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
