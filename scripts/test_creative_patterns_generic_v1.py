"""Regression tests for generic creative components (no production access)."""
import unittest
import base64
import hashlib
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
        t = {**self.t, "tint":"#eeeeee", "line":"#cccccc", "ink":"#10243A", "muted":"#42556A", "surface":"#ffffff"}
        items = [{"icon":"home","label":"Uno","detail":"Detalle uno"},
                 {"icon":"user","label":"Dos","detail":"Detalle dos"}]
        outputs = [p.b_access(items,t,2,True,s) for s in p.ACCESS_STYLES]
        self.assertEqual(len(p.ACCESS_STYLES),12)
        self.assertEqual(len(set(outputs)),12)
        for output in outputs:
            for v in ("Uno","Dos","Detalle uno","Detalle dos"):
                self.assertIn('data-literal="'+v+'"',output)
        with self.assertRaisesRegex(ValueError,"RENDER_ACCESS_STYLE_UNKNOWN"):
            p.b_access(items,t,2,True,"inventado")
    def test_replacement_access_treatments(self):
        t=p.theme_of(self.generic_spec())
        items=[{"icon":"home","label":"Cuenta <1>","detail":"Detalle","value":"Dato","action":"Ver más"},
               {"icon":"user","label":"Perfil"}]
        expected={"icon_grid":"border-radius:50%", "outline_tile":"border:1px solid",
                  "divided_list":"border-bottom:1px solid", "compact_pill":"border-radius:22px",
                  "lead_tile":"grid-column:1/-1", "accent_rail":"border-left:3px solid"}
        self.assertEqual(set(p.ACCESS_REPLACEMENT_STYLES),set(expected))
        self.assertEqual(p.ACCESS_STYLES[6:],("pastel","horizontal","stacked","carousel","informative","mixed"))
        for style, treatment in expected.items():
            with self.subTest(style=style):
                html=p.b_access(items,t,2,True,style)
                self.assertIn('data-access-style="'+style+'"',html)
                self.assertIn(treatment,html)
                for literal in ("Cuenta &lt;1&gt;","Detalle","Dato","Ver más","Perfil"):
                    self.assertIn('data-literal="'+literal+'"',html)
                self.assertNotIn("scroll",html)
                simple=p.b_access(items,t,2,False,style)
                self.assertNotIn('data-literal="Detalle"',simple)
                self.assertNotIn('data-literal="Dato"',simple)
                self.assertNotIn('data-literal="Ver más"',simple)
                with self.assertRaisesRegex(ValueError,"RENDER_ACCESS_PAGE_INVALID"):
                    p.b_access(items,t,2,True,style,page_count=2)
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
    def test_selection_disabled_state(self):
        items = [{"key":"a","label":"Disponible"},
                 {"key":"b","label":"No disponible","disabled":True}]
        output = p.b_options(items,"a","green","white",columns=2)
        self.assertIn('aria-checked="false" aria-disabled="true"',output)
        self.assertIn("border-style:dashed",output)
        self.assertIn('data-literal="No disponible"',output)
        self.assertNotIn("scroll",output)
        with self.assertRaisesRegex(ValueError,"RENDER_SELECTION_DISABLED_ACTIVE"):
            p.b_options(items,"b","green","white",columns=2)
        items[1]["disabled"]="false"
        with self.assertRaisesRegex(ValueError,"RENDER_SELECTION_ITEM_INVALID"):
            p.b_options(items,"a","green","white",columns=2)

    def test_generic_business_required(self):
        spec=self.generic_spec()
        del spec["business"]
        with self.assertRaisesRegex(SystemExit,"RENDER_BUSINESS_REQUIRED"):
            p.build(spec,"logo","MINIMAL")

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
        for variant in p.candidate_variants(spec):
            output, literals = p.build(spec,"testlogo",variant)
            for v in spec["copy"].values():
                self.assertIn('data-literal="'+v+'"',output)
                self.assertIn(v,literals)
            outputs.append(output)
        self.assertEqual(len(set(outputs)),5)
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

    def test_home_states(self):
        spec = self.generic_spec()
        self.assertEqual(set(p.HOME_STYLES), {"MINIMAL", "BENTO", "HERO", "CAMPAIGN", "HABITUAL", "MULTICOLOR"})
        self.assertIn("CAMPAIGN",p.candidate_variants(spec))
        self.assertNotIn("HABITUAL",p.candidate_variants(spec))
        campaign,_=p.build(spec,"testlogo","CAMPAIGN")
        self.assertLess(campaign.index('data-literal="Información"'),campaign.index('data-literal="Estado"'))
        with self.assertRaisesRegex(ValueError,"RENDER_HOME_STYLE_INCOMPATIBLE"):
            p.build(spec,"testlogo","HABITUAL")
        del spec["components"]["banner"]
        del spec["copy"]["Banner"]
        self.assertIn("HABITUAL",p.candidate_variants(spec))
        self.assertNotIn("CAMPAIGN",p.candidate_variants(spec))
        html,literals=p.build(spec,"testlogo","HABITUAL")
        self.assertNotIn('data-literal="Información"',html)
        self.assertEqual(literals,list(spec["copy"].values()))
        spec["components"]["access"]["style"]="pastel"
        self.assertNotIn("MULTICOLOR",p.candidate_variants(spec))

    def test_six_navigation_styles(self):
        theme=p.theme_of(self.generic_spec())
        items=[{"icon":"home","label":"Inicio"},{"icon":"wallet","label":"Acción"},{"icon":"user","label":"Perfil"}]
        outputs=[]
        for style in p.NAV_STYLES:
            html=p.b_nav("#008200","#42556A",items,0,style=style,theme=theme,active_fg="#FFFFFF",action_index=1)
            outputs.append(html)
            self.assertEqual(html.count("aria-current=page"),1)
            for item in items:
                self.assertIn('data-literal="'+item["label"]+'"',html)
        self.assertEqual(len(set(outputs)),6)
        with self.assertRaisesRegex(ValueError,"RENDER_NAV_CENTRAL_ACTION_INVALID"):
            p.b_nav("#008200","#42556A",items,0,style="central_action",theme=theme,active_fg="#FFFFFF",action_index=0)

    def test_seven_banner_styles(self):
        theme=p.theme_of(self.generic_spec())
        raw=base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jT6sAAAAASUVORK5CYII=")
        photo={"data_b64":base64.b64encode(raw).decode(),"sha256":hashlib.sha256(raw).hexdigest()}
        outputs=[]
        for style in p.BANNER_STYLES:
            kwargs={"style":style}
            if style.startswith("photo_"):
                kwargs["photo"]=photo
            if style=="carousel":
                kwargs.update(page_count=3,page_index=1)
            html=p.b_banner("Título",theme,"Detalle","Acción","star",**kwargs)
            outputs.append(html)
            for literal in ("Título","Detalle","Acción"):
                self.assertIn('data-literal="'+literal+'"',html)
        self.assertEqual(len(set(outputs)),7)
        with self.assertRaisesRegex(ValueError,"RENDER_BANNER_PHOTO_REQUIRED"):
            p.b_banner("Título",theme,style="photo_integrated")
        with self.assertRaisesRegex(ValueError,"RENDER_BANNER_PHOTO_HASH_MISMATCH"):
            p.b_banner("Título",theme,style="photo_integrated",photo=dict(photo,sha256="0"*64))
        with self.assertRaisesRegex(ValueError,"RENDER_BANNER_PAGE_INVALID"):
            p.b_banner("Título",theme,style="carousel",page_count=2,page_index=2)

    def test_access_enriched_copy_and_multicolor(self):
        spec=self.generic_spec()
        spec["components"]["access"]={"items":[{"icon":"user","label":"Cuenta","action":"Abrir","value":"Dato","detail":"Detalle"}],"enriched":True}
        with self.assertRaisesRegex(ValueError,"RENDER_COMPONENT_COPY_UNSEALED"):
            p.build(spec,"testlogo","MULTICOLOR")
        spec["copy"].update(Action="Abrir",Data="Dato",Detail="Detalle")
        html,literals=p.build(spec,"testlogo","MULTICOLOR")
        for value in ("Abrir","Dato","Detalle"):
            self.assertIn('data-literal="'+value+'"',html)
            self.assertIn(value,literals)
        theme=p.theme_of(spec)
        with self.assertRaisesRegex(ValueError,"RENDER_ACCESS_CAROUSEL_VISIBLE_ITEMS_INVALID"):
            p.b_access([{"icon":"user","label":"A"}]*3,theme,2,True,"carousel")
        with self.assertRaisesRegex(ValueError,"RENDER_ACCESS_SPAN_INVALID"):
            p.b_access([{"icon":"user","label":"A","span":3}],theme,2,True,"mixed")

    def compose_spec(self, kind):
        spec=self.generic_spec()
        spec.pop("components")
        spec.update(layout="APP_COMPOSE_GENERIC_V1",schema_version="SALY_RENDER_SPEC_V3")
        ref=lambda k:{"copy_key":k}
        if kind=="form":
            spec['copy']={"Title":"Configuración","Label":"Nombre","Value":"Cuenta principal","A":"Básico","B":"Avanzado","Note":"Puedes modificarlo","CTA":"Confirmar"}
            blocks=[("text",dict(text=ref("Title"))), ("field",dict(label=ref("Label"),value=ref("Value"))),
                    ("selection",dict(items=[dict(key="a",label=ref("A")),dict(key="b",label=ref("B"))],selected="b")),
                    ("note",dict(text=ref("Note"))), ("cta",dict(text=ref("CTA")))]
        else:
            spec['copy']={"Title":"Seguimiento","Value":"En proceso","A":"Validado","B":"En revisión","Note":"Consulta el detalle","CTA":"Entendido"}
            blocks=[("text",dict(text=ref("Title"))), ("hero",dict(label=ref("Value"),value=ref("Title"))),
                    ("timeline",dict(items=[["done",ref("A"),None],["active",ref("B"),None]])),
                    ("note",dict(text=ref("Note"))), ("cta",dict(text=ref("CTA")))]
        spec['visual']={"composition":{"blocks":[dict(component=n,params=v) for n,v in blocks],"back":True}}
        return spec

    def test_composition_two_types(self):
        for kind in ("form","tracking"):
            spec=self.compose_spec(kind)
            a,literals=p.build(spec,"testlogo","COMPACT")
            b,_=p.build(spec,"testlogo","AIRY")
            self.assertNotEqual(a,b)
            self.assertEqual(set(literals),set(spec['copy'].values()))
            self.assertIn('data-literal="'+spec['copy']['Note']+'"',a)
            entries=spec['visual']['composition']['blocks']
            entries[0],entries[1]=entries[1],entries[0]
            self.assertNotEqual(p.build(spec,"testlogo","COMPACT")[0],a)

    def test_composition_guards(self):
        import copy
        spec=self.compose_spec("form")
        bad=copy.deepcopy(spec)
        bad['composition']=bad['visual'].pop('composition')
        with self.assertRaisesRegex(ValueError,"RENDER_VISUAL_CONFIG_UNSEALED"):
            p.build(bad,"logo","COMPACT")
        bad=copy.deepcopy(spec)
        bad['visual']['composition']['blocks'][0]['component']='html'
        with self.assertRaisesRegex(ValueError,"RENDER_COMPOSITION_COMPONENT_UNKNOWN"):
            p.build(bad,"logo","COMPACT")
        bad=copy.deepcopy(spec)
        bad['visual']['composition']['blocks'][0]['params']['text']='Texto no autorizado'
        with self.assertRaisesRegex(ValueError,"RENDER_COMPOSITION_COPY_MISMATCH"):
            p.build(bad,"logo","COMPACT")
        bad=copy.deepcopy(spec)
        bad['copy']['Extra']='No mostrado'
        with self.assertRaisesRegex(ValueError,"RENDER_COMPOSITION_COPY_MISMATCH"):
            p.build(bad,"logo","COMPACT")
        bad=copy.deepcopy(spec)
        bad['visual']['composition']['blocks'].append(bad['visual']['composition']['blocks'][-1])
        with self.assertRaisesRegex(ValueError,"RENDER_COMPOSITION_FIXED_CONFLICT"):
            p.build(bad,"logo","COMPACT")

    def test_theme_rejects_unsafe_values(self):
        spec=self.generic_spec()
        spec['tokens'][p.THEME_ROLES['LF']['ink']]='red;display:none'
        with self.assertRaisesRegex(SystemExit,"RENDER_TOKEN_INVALID"):
            p.build(spec,"logo","MINIMAL")

    def test_candidate_selection_styles(self):
        t=p.theme_of(self.generic_spec())
        items=[dict(key="a",label="Básico",value="20",detail="Detalle",disabled=True),
               dict(key="b",label="Avanzado",value="40")]
        results=[]
        for style in p.SELECTION_CANDIDATE_STYLES:
            html=p.b_options(items,"b",t["accent"],t["surface"],columns=2,style=style,theme=t)
            results.append(html)
            self.assertIn('data-selection-style="'+style+'"',html)
            self.assertEqual(html.count('aria-checked="true"'),1)
            self.assertEqual(html.count('aria-disabled="true"'),1)
            self.assertIn("dashed",html)
            self.assertNotIn("scroll",html)
            for literal in ("Básico","Avanzado","20","40","Detalle"):
                self.assertIn('data-literal="'+literal+'"',html)
            with self.assertRaisesRegex(ValueError,"RENDER_SELECTION_DISABLED_ACTIVE"):
                p.b_options(items,"a",t["accent"],t["surface"],columns=2,style=style,theme=t)
        self.assertEqual(len(set(results)),3)
        with self.assertRaisesRegex(ValueError,"RENDER_SELECTION_STYLE_UNKNOWN"):
            p.b_options(items,"b",t["accent"],t["surface"],columns=2,style="inventado",theme=t)
        with self.assertRaisesRegex(ValueError,"RENDER_SELECTION_STYLE_REQUIRES_GENERIC"):
            p.b_options([("a","20",("20","Básico"))],"a",t["accent"],t["surface"],columns=2,style="choice_list",theme=t)

    def test_candidate_field_styles(self):
        t=p.theme_of(self.generic_spec())
        results=[]
        for style in p.FIELD_CANDIDATE_STYLES:
            html=p.b_field(None,"Cuenta <1>","Principal",style=style,theme=t)
            results.append(html)
            self.assertIn('data-field-style="'+style+'"',html)
            self.assertIn('data-literal="Cuenta &lt;1&gt;"',html)
            self.assertIn('data-literal="Principal"',html)
            with self.assertRaisesRegex(ValueError,"RENDER_FIELD_STYLE_REQUIRES_GENERIC"):
                p.b_field("legacy","Cuenta","Principal",style=style,theme=t)
        self.assertEqual(len(set(results)),3)
        with self.assertRaisesRegex(ValueError,"RENDER_FIELD_STYLE_UNKNOWN"):
            p.b_field(None,"Cuenta","Principal",style="inventado",theme=t)

    def test_candidate_summary_styles(self):
        t=p.theme_of(self.generic_spec())
        rows=[dict(icon="wallet",color=t["accent"],label="Disponible",value="20",highlight=True),
              dict(icon="clock",color=t["muted"],label="Plazo",value="15")]
        results=[]
        for style in p.SUMMARY_CANDIDATE_STYLES:
            html=p.b_summary(rows,style=style,theme=t)
            results.append(html)
            self.assertIn('data-summary-style="'+style+'"',html)
            for literal in ("Disponible","20","Plazo","15"):
                self.assertIn('data-literal="'+literal+'"',html)
            with self.assertRaisesRegex(ValueError,"RENDER_SUMMARY_ITEM_INVALID"):
                p.b_summary([dict(rows[0],highlight="true")],style=style,theme=t)
        self.assertEqual(len(set(results)),3)
        with self.assertRaisesRegex(ValueError,"RENDER_SUMMARY_STYLE_UNKNOWN"):
            p.b_summary(rows,style="inventado",theme=t)

    def test_candidate_styles_sealed_and_opt_in(self):
        import copy
        original=self.compose_spec("form")
        for family,styles in (("field",p.FIELD_CANDIDATE_STYLES),("selection",p.SELECTION_CANDIDATE_STYLES)):
            for style in styles:
                spec=copy.deepcopy(original)
                entry=next(e for e in spec["visual"]["composition"]["blocks"] if e["component"]==family)
                entry["params"]["style"]=style
                html,literals=p.build(spec,"logo","AIRY")
                self.assertIn('data-'+family+'-style="'+style+'"',html)
                self.assertEqual(set(literals),set(spec["copy"].values()))
                self.assertNotIn('data-'+family+'-style',p.build(original,"logo","AIRY")[0])
                if family=="field":
                    entry["params"]["label"]="Sin sellar"
                else:
                    entry["params"]["items"][0]["label"]="Sin sellar"
                with self.assertRaisesRegex(ValueError,"RENDER_COMPOSITION_COPY_MISMATCH"):
                    p.build(spec,"logo","AIRY")

if __name__ == "__main__":
    unittest.main()
