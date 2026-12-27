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
        config = json.loads(next(l.split(": ",1)[1] for l in self.guides[0].splitlines()
                                 if l.startswith("Marco de diseño: ")))
        self.dimensions = config["dimensiones"]
        self.plan["marco"] = {k:dict(valor="Fixture "+k,fuente="pedido",estado="supuesto")
                              for k in config["campos"]}
        self.plan["marco"]["seguridad"] = dict(fuente="pedido",justificacion="Fixture sin máscara",exclusiones=[])
        self.study()
        self.src, _, _, self.vis = self.scope["fuentes"](self.guides, "brief", self.plan)
        self.criteria = [dict(id=k, origen=[k], etapa=9, vista="foto", modo="juicio", requisito=v, aplicabilidad="test",
                              esperado=v, tolerancia=None, metodo="test", evidencia="test", correccion="test")
                         for k, (v, active) in self.src.items() if not k[0].isdigit()]
        for c in self.criteria:
            if c["id"].startswith(("campaña/", "logo/contraste/")):
                c["esperado"] = c["requisito"]["expected"]
                c["vista"] = c["requisito"]["vista"]
                c["modo"] = c["requisito"]["modo"]
        self.plan["narrativa"] = dict(protagonista="Acción solicitada", conflicto="Necesidad", contexto="Imprevisto",
                                       lectura_esperada="Necesidad y acción", lectura_rival="Solo contexto",
                                       funciones={k: k for k in self.plan["capas"]})
        self.bind_contrasts()
        self.files = {400: Path(__file__)}
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.photo = Path(self.tmp.name) / "foto.png"
        self.file = self.photo.with_name("pieza.png")
        Image.new("RGB", (1080, 1350), "white").save(self.photo)

    def bind_contrasts(self):
        self.criteria = [c for c in self.criteria if not c["id"].startswith("contraste/")]
        self.contrasts = self.scope["contrastes"](self.guides, "brief", self.plan)
        for ref, rule in self.contrasts.items():
            self.criteria.append(dict(id="contraste/"+ref, origen=[ref], etapa=9, vista=rule["vista"],
                                      modo=rule["modo"], requisito=rule["esperado"]["regla"],
                                      esperado=rule["esperado"], aplicabilidad="test", tolerancia=None,
                                      metodo="test", evidencia="test", correccion="test"))

    def study(self):
        from copy import deepcopy
        p = self.plan
        x,y,w = p["logo"]
        boxes = {k: v["caja"] for k,v in p["capas"].items()}
        boxes["logo"] = [x,y,w,round(w*430/686)]
        other = {k: [420+40*i, 700+130*i, 580-40*i, 80] for i,k in enumerate(p["capas"])}
        # Alternative right-bottom, with a different headline shape and a brand beside CTA.
        other["headline"] = [560, 550, 440, 120]
        other["logo"] = [70, other["cta"][1], w, boxes["logo"][3]]
        third = {k: [240, 500+200*i, 600, 80] for i,k in enumerate(p["capas"])}
        third["headline"] = [110, 350, 860, 100]
        third["logo"] = [780, 70, w, boxes["logo"][3]]
        choices = dict(zip("ABC", [boxes,other,third]))
        p["distribuciones"] = {"elegida":"A", "opciones":[{"name": n, "boxes": b} for n,b in choices.items()],
            "decisiones":{n:{"razon":"Fixture de comparación", "medida":"largest_empty_pct", "valor":self.scope["medidas_distribucion"](b)["largest_empty_pct"], "dimensiones":{k:"Fixture "+k for k in self.dimensions}, "medidas":self.scope["medidas_distribucion"](b), "tradeoff":"Fixture gana/cede"} for n,b in choices.items()}}

    def recorrido_fixture(self):
        trace=[]
        cat=self.scope["catalogo_etapas"](self.guides)
        for n, stage in cat.items():
            fields=stage["campos"]
            output={k:"Fixture "+k for k in fields}
            aporte=self.plan if n==len(cat) else {}
            inputs=["pedido"] if not trace else [f'{n-1}/{cat[n-1]["campos"][0]}']
            rows={k:dict(insumos=inputs,salidas=fields,aportes=list(aporte),porque="Synthetic fixture",
                         observado="Synthetic fixture",incidencias=[]) for k in stage["actividades"]}
            trace.append(self.scope["evaluar_etapa"](self.guides,"brief",trace,output,aporte,rows))
        return trace

    def freeze(self):
        # Preserve the original error ordering for font provenance and other guards.
        try:
            self.plan["prevision"]=self.scope["prever_distribucion"](self.plan,self.files,"Inter")
        except ValueError as e:
            if "sin acreditar" not in str(e):
                raise
        return self.scope["congelar"](self.guides, "brief", self.criteria, self.plan, self.files, self.recorrido_fixture())


    def test_etapas_fail_closed(self):
        from copy import deepcopy
        trace=self.recorrido_fixture()
        cat=self.scope["catalogo_etapas"](self.guides)
        self.assertEqual(len(trace),len(cat))
        self.scope["validar_recorrido"](self.guides,"brief",trace,self.plan)
        for n,r in enumerate(trace):
            self.assertEqual(set(r["filas"]),set(cat[n+1]["actividades"]))
            before=trace[:n]
            rows=deepcopy(r["filas"]);ref=next(iter(rows))
            rows[ref]["incidencias"]=[dict(tipo="DEFECTO",detalle="Contraevidencia observada")]
            blocked=self.scope["evaluar_etapa"](self.guides,"brief",before,r["salida"],r["aporte_plano"],rows)
            self.assertEqual(blocked["estado"],"BLOCK")
            with self.assertRaisesRegex(ValueError,"no aceptada"):
                self.scope["validar_recorrido"](self.guides,"brief",before+[blocked])
            del rows[ref]
            with self.assertRaisesRegex(ValueError,"Actividades"):
                self.scope["evaluar_etapa"](self.guides,"brief",before,r["salida"],r["aporte_plano"],rows)
        with self.assertRaisesRegex(ValueError,"incompleto"):
            self.scope["validar_recorrido"](self.guides,"brief",trace[:-1],self.plan)
        changed=deepcopy(trace);changed[0]["salida"][next(iter(changed[0]["salida"]))]="otro"
        with self.assertRaisesRegex(ValueError,"alterada"):
            self.scope["validar_recorrido"](self.guides,"brief",changed,self.plan)

    def test_adverse_observation_cannot_be_pass(self):
        fact=dict(vista="pieza",zona="fixture",observado="Firma aislada",
                  incidencias=[dict(tipo="DEFECTO",detalle="Vínculo no perceptible")])
        reading=json.dumps({"hechos":{"x":fact}})
        with self.assertRaisesRegex(ValueError,"contradice incidencia"):
            self.scope["comparar"](reading,"Vínculo",["x"],"PASS",True,None)
        self.assertEqual(self.scope["comparar"](reading,"Vínculo",["x"],"Defecto",False,"Corregir")["estado"],"DEFECTO")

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
        self.bind_contrasts()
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
        originals = self.criteria
        for ref in self.contrasts:
            self.criteria = [c for c in originals if c["id"] != "contraste/"+ref]
            with self.assertRaisesRegex(ValueError, "Falta contraste"):
                self.freeze()
        self.criteria = originals
        row = next(c for c in originals if c["id"].startswith("contraste/"))
        row["esperado"] = "Solo presencia"
        with self.assertRaisesRegex(ValueError, "Falta contraste exacto"):
            self.freeze()

    def test_contrast_transfer(self):
        original = self.contrasts
        self.plan["situation_id"] = "SIT-LLAMADA"
        self.bind_contrasts()
        self.assertEqual(set(original), set(self.contrasts))
        for ref, rule in self.contrasts.items():
            self.assertIn("SIT-LLAMADA", rule["esperado"]["situacion"])
            self.assertEqual(rule["zonas"], original[ref]["zonas"])
        del self.plan["narrativa"]["contexto"]
        with self.assertRaisesRegex(ValueError, "Narrativa sin consolidar"):
            self.scope["contrastes"](self.guides, "brief", self.plan)


    def test_logo_alternatives(self):
        from copy import deepcopy
        geometry = self.scope["relaciones_logo"]
        study = self.scope["estudio_logo"]
        out = study(self.plan)
        self.assertEqual(out["opciones"]["B"]["cta"]["solape_vertical_pct"], 100.0)
        self.assertEqual(out["actual"]["cta"]["solape_vertical_pct"], 0.0)
        options = self.plan["distribuciones"]["opciones"]
        for option in options:
            option["boxes"] = deepcopy(options[1]["boxes"])
        # Distinct names cannot mask reused spatial relationships.
        with self.assertRaisesRegex(ValueError, "Distribuciones no distintas"):
            study(self.plan)
        self.study()
        options = self.plan["distribuciones"]["opciones"]
        for option in options[1:]:
            logo = option["boxes"]["logo"]
            option["boxes"] = deepcopy(options[0]["boxes"])
            option["boxes"]["logo"] = logo
        with self.assertRaisesRegex(ValueError, "Distribuciones no distintas"):
            study(self.plan)
        self.study()
        self.plan["distribuciones"]["decisiones"]["B"]["valor"] = -1
        with self.assertRaisesRegex(ValueError, "Decisión sin medida"):
            study(self.plan)
        self.study()
        self.plan["logo"] = [700,700,145]
        with self.assertRaisesRegex(ValueError, "Distribución no coincide"):
            study(self.plan)

    def test_marco_and_safe_zones(self):
        from copy import deepcopy
        plan = self.plan
        base = deepcopy(plan["marco"])
        for field in base:
            plan["marco"] = deepcopy(base)
            del plan["marco"][field]
            with self.assertRaisesRegex(ValueError, "Marco incompleto"):
                self.freeze()
        plan["marco"] = deepcopy(base)
        plan["marco"]["publico"]["fuente"] = "inventado"
        with self.assertRaisesRegex(ValueError, "Campo sin fuente"):
            self.freeze()
        plan["marco"] = deepcopy(base)
        for dimension in self.dimensions:
            self.study()
            del plan["distribuciones"]["decisiones"]["B"]["dimensiones"][dimension]
            with self.assertRaisesRegex(ValueError, "Comparación dimensional incompleta"):
                self.freeze()
        self.study()
        # No fixed position: only intersections with source-declared rectangles.
        measure = self.scope["seguridad_distribucion"]
        self.assertEqual(measure({"logo":[50,50,40,40]}, [[800,800,50,50]]), {"logo":0})
        self.assertEqual(measure({"logo":[800,800,40,40]}, [[800,800,50,50]]), {"logo":1600})
        plan["marco"]["seguridad"]["exclusiones"] = [[800,1100,150,95]]
        self.bind_contrasts()
        with self.assertRaisesRegex(ValueError, "Zona excluida invadida"):
            self.freeze()
        plan["marco"]["seguridad"]["exclusiones"] = [[1000,1000,5,5]]
        self.bind_contrasts()
        with patch.dict(self.scope, font=lambda *a: (ImageFont.load_default(), "fixture")):
            version = self.freeze()
            receipt = self.scope["componer"](version,1,self.photo,self.file,self.files,self.scope["cerrar"])
        self.assertTrue(all(v == 0 for v in receipt["render"]["seguridad"].values()))
        original = self.contrasts
        plan["marco"]["objetivo"]["valor"] = "Recuerdo o conversión distinta"
        self.bind_contrasts()
        self.assertTrue(all(original[key]["esperado"] != rule["esperado"] for key,rule in self.contrasts.items()))
        self.assertEqual(set(original),set(self.contrasts))

    def test_contraste_logo_fuente(self):
        from copy import deepcopy
        refs = self.scope["referencias_logo"](self.guides)
        self.assertGreaterEqual(len(refs), 2)
        self.assertTrue(all(v["minimo"] == min(v["contrastes"].values()) for v in refs.values()))
        # Source changes affect the expectation; there is no hard-coded ratio.
        edited = list(self.guides)
        edited[1] = edited[1].replace("`tech` #F5F7F7", "`tech` #E0E0E0")
        self.assertNotEqual(refs, self.scope["referencias_logo"](edited))
        edited = list(self.guides)
        edited[1] = edited[1].replace('"fondos": ["white", "tech"]', '"fondos": ["desconocido"]')
        with self.assertRaisesRegex(ValueError,"Referencia de fondo"):
            self.scope["referencias_logo"](edited)
        original = deepcopy(self.criteria)
        for cid in [c["id"] for c in original if c["id"].startswith("logo/contraste/")]:
            self.criteria = [c for c in original if c["id"] != cid]
            with self.assertRaisesRegex(ValueError,"Falta criterio contraste de logo"):
                self.freeze()
        self.criteria = original
        one = next(c for c in self.criteria if c["id"].startswith("logo/contraste/"))
        one["esperado"] = dict(one["esperado"], minimo=0)
        with self.assertRaisesRegex(ValueError,"Falta criterio contraste de logo"):
            self.freeze()
        # Mask integrity and separate component thresholds using real reference-derived colors.
        mask = self.scope["raster_logo"](150)
        bg = Image.new("RGB",mask.size,"white")
        final = bg.copy(); final.paste(mask,(0,0),mask)
        measure = self.scope["medir_contraste_logo"]
        box = [0,0,*mask.size]
        result = measure(bg,final,mask,box,refs)
        self.assertTrue(all(e["cumple"] for e in result.values()))
        blank = measure(bg,bg,mask,box,refs)
        self.assertTrue(all(not e["cumple"] for e in blank.values()))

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
        self.plan["narrativa"]["funciones"]["label"] = "label"
        self.study()
        self.bind_contrasts()
        other = self.freeze()
        self.assertNotEqual(version, other)
        self.assertTrue(next(c for c in json.loads(other)["criterios"] if c["id"] == "rol/label")["obligatorio"])
        close = self.scope["cerrar"]
        receipt = self.scope["componer"](version, 1, self.photo, self.file, self.files, close)
        self.assertNotEqual(receipt["foto"], receipt["archivo"])
        receipt = json.loads(json.dumps(receipt))  # resume from the persisted receipt
        facts = {k: dict(vista=k, zona="centro", observado="Test") for k in ("foto","texto","pieza")}
        for zones in list(spec["evidencia_contraste"].values()) + list(spec["evidencia_vis"].values()):
            for zone in zones:
                if ":" in zone:
                    view, name = zone.split(":",1)
                    facts[zone] = dict(vista=view, zona=name, observado="Fixture "+zone)
        for name,value in (("distribucion/plano",receipt["distribucion"]),("distribucion/render",receipt["render"])):
            facts[name] = dict(vista="soporte", zona=name, observado=json.dumps(value, sort_keys=True, ensure_ascii=False))
        for color, observed in receipt["render"]["contraste_logo"].items():
            zone = "contraste_logo_" + color[1:]
            facts["soporte:"+zone] = dict(vista="soporte", zona=zone,
                observado=json.dumps(observed, sort_keys=True, ensure_ascii=False))
        for fact in facts.values(): fact["incidencias"]=[]
        observe, compare = self.scope["observar"], self.scope["comparar"]
        reading = observe(receipt, facts)
        with self.assertRaises(ValueError):
            observe(receipt, dict(facts, foto=dict(facts["foto"], estado="PASS")))
        with self.assertRaises(ValueError):
            compare(reading, "Test", ["foto"], "test", True, "contradicción")
        def match(expected, view):
            return compare(reading, expected, [view], "synthetic fixture", True, None)
        def evidence(expected, refs, fail=None, missing=None):
            findings = {r: dict(razon="Fixture "+r, coincide=False if r == fail else None if r == missing else True,
                                brecha="Fixture defect" if r in (fail, missing) else None) for r in refs}
            value = False if fail else None if missing else True
            return compare(reading, expected, refs, "Fixture", value, None if value else "Fixture defect", findings)
        def criterion(c):
            zones = spec["evidencia_contraste"].get(c["id"])
            if c["id"] in spec["evidencia_contraste_logo"]:
                zones = ["soporte:contraste_logo_" + spec["evidencia_contraste_logo"][c["id"]][1:]]
            return evidence(c["esperado"], zones) if zones else match(c["esperado"], c["vista"])
        results = {c["id"]: criterion(c) for c in spec["criterios"]}
        def vis_match(k):
            zones = spec["evidencia_vis"].get(k)
            return evidence(spec["reglas"][k], zones) if zones else match(spec["reglas"][k], "pieza")
        judge = {key: vis_match(key) for key in self.vis}

        def check(snapshot=reading):
            return self.scope["entrega"](version, 1, self.file, results, receipt, judge,
                                         self.photo, self.files, close, snapshot)

        self.assertEqual(check(), "PASS")
        self.assertEqual(check(None), "BLOCK")
        for cid,color in spec["evidencia_contraste_logo"].items():
            original = results[cid]
            results[cid] = match(original["esperado"], "soporte:contraste_logo_"+color[1:])
            self.assertEqual(check(), "BLOCK")
            results[cid] = original
        # Same geometry and complete positive judge statements, but a real low-contrast background.
        original_photo = self.photo.read_bytes()
        Image.new("RGB", (1080, 1350), "#CDB58D").save(self.photo)
        low = self.scope["componer"](version, 1, self.photo, self.file, self.files, close)
        self.assertTrue(any(not entry["cumple"] for entry in low["render"]["contraste_logo"].values()))
        from copy import deepcopy
        low_facts = deepcopy(facts)
        for key,value in (("distribucion/plano",low["distribucion"]),("distribucion/render",low["render"])):
            low_facts[key]["observado"] = json.dumps(value, sort_keys=True, ensure_ascii=False)
        for color,entry in low["render"]["contraste_logo"].items():
            low_facts["soporte:contraste_logo_"+color[1:]]["observado"] = json.dumps(entry,sort_keys=True,ensure_ascii=False)
        original_reading = reading
        reading = observe(low,low_facts)
        asserted = {c["id"]:criterion(c) for c in spec["criterios"]}
        asserted_vis = {k:vis_match(k) for k in self.vis}
        self.assertEqual(self.scope["entrega"](version,1,self.file,asserted,low,asserted_vis,
                                               self.photo,self.files,close,reading),"BLOCK")
        self.photo.write_bytes(original_photo)
        self.assertEqual(self.scope["componer"](version,1,self.photo,self.file,self.files,close),receipt)
        reading = original_reading

        # All newly inherited contrasts need concrete zones and explicit findings.
        for cid, zones in spec["evidencia_contraste"].items():
            saved_row = results[cid]
            exp = saved_row["esperado"]
            results[cid] = compare(reading, exp, zones, "Blanket PASS", True, None)
            self.assertEqual(check(), "BLOCK")
            results[cid] = evidence(exp, zones, fail=zones[0])
            self.assertEqual(check(), "BLOCK")
            results[cid] = evidence(exp, zones, missing=zones[0])
            self.assertEqual(check(), "BLOCK")
            results[cid] = evidence(exp, zones[:-1])
            self.assertEqual(check(), "BLOCK")
            results[cid] = saved_row
            bad = {z: dict(razon="Fixture", coincide=False if z == zones[0] else True,
                           brecha="Contradiction" if z == zones[0] else None) for z in zones}
            with self.assertRaisesRegex(ValueError, "contradice"):
                compare(reading, exp, zones, "Blanket PASS", True, None, bad)
        self.assertEqual(check(), "PASS")
        previous = judge["VIS-D03.02"]
        judge["VIS-D03.02"] = match(spec["reglas"]["VIS-D03.02"], "pieza")
        self.assertEqual(check(), "BLOCK")
        judge["VIS-D03.02"] = compare(reading, spec["reglas"]["VIS-D03.02"], ["pieza","distribucion/plano"], "fixture incompleta", True, None)
        self.assertEqual(check(), "BLOCK")
        judge["VIS-D03.02"] = compare(reading, spec["reglas"]["VIS-D03.02"], ["pieza","distribucion/plano","distribucion/render"], "Vacío sin función observado", False, "Recomponer")
        self.assertEqual(check(), "BLOCK")
        judge["VIS-D03.02"] = previous
        self.assertEqual(check(), "PASS")
        # Actual rendered glyph boxes must be narrower than reserved boxes when text is short.
        self.assertLess(receipt["render"]["boxes"]["headline"][2], self.plan["capas"]["headline"]["caja"][2])
        self.assertGreater(receipt["render"]["medidas"]["largest_empty_pct"],0)
        self.assertEqual(len(receipt["render"]["medidas"]["fixed_by_cell_pct"]),3)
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
        alt = {c["id"]: criterion(c) for c in spec["criterios"]}
        vis = {k: vis_match(k) for k in self.vis}
        self.assertEqual(self.scope["entrega"](version, 1, self.file, alt, receipt, vis,
                                               self.photo, self.files, close, altered), "BLOCK")
        reading = saved
        results["rol/headline"] = match("diferente", "texto")
        self.assertEqual(check(), "BLOCK")
        results["rol/headline"] = match("Test", "texto")
        self.assertEqual(check(), "PASS")
        Image.new("RGB", (1080, 1350), "white").save(self.file)
        self.assertEqual(check(), "BLOCK")
