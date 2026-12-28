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
        self.scope = dict(guias=self.guides, programa=(root/"scripts/saly_p5_chat_delivery_v1.py").read_bytes(),
                          capacidades=(root/"scripts/saly_p5_chat_contract_v1.json").read_bytes())
        exec(self.bootstrap, self.scope)
        exec(text.split("```python\n")[1].split("\n```")[0], self.scope)
        self.plan = dict(logo=[800, 1100, 150], accion="#008200", capas={
            role: dict(texto="Test", lineas=["Test"], peso=400, px=30, color="#081631",
                       borde="left", caja=[64, 110 + 130*i, 560, 80], espacio=4, tratamiento="OUTLINE")
            for i, role in enumerate(("headline", "cta", "helper"))})
        self.plan.update(situation_id="SIT-GAS", campaign="POSICIONAMIENTO", foco=[650,400,360,620], escena_caja=[0,0,1080,1350])
        config = json.loads(next(l.split(": ",1)[1] for l in self.guides[0].splitlines()
                                 if l.startswith("Marco de diseño: ")))
        self.dimensions = config["dimensiones"]
        self.plan["marco"] = {k:dict(valor="Fixture "+k,fuente="pedido",estado="supuesto")
                              for k in config["campos"]}
        self.plan["marco"]["seguridad"] = dict(fuente="pedido",justificacion="Fixture sin máscara",exclusiones=[])
        self.history_source=(root/"sandbox_runs/saly_v04_final/saly_p5_layout_history_v1.json").read_text()
        self.plan["historial_distribucion"]=self.scope["historial_layout"](self.history_source,"0"*40)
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
        boxes["scene"]=[0,0,1080,1350]; boxes["focus"]=p["foco"]
        other = {k: [420+40*i, 700+130*i, 580-40*i, 80] for i,k in enumerate(p["capas"])}
        # Alternative right-bottom, with a different headline shape and a brand beside CTA.
        other["headline"] = [560, 550, 440, 120]
        other["logo"] = [70, other["cta"][1], w, boxes["logo"][3]]
        other["focus"]=[64,70,400,400];other["scene"]=[0,0,1080,1350]
        # All text reserves share the right edge; CTA row also carries the logo.
        for k,b in other.items():
            if k in p["capas"]: b[0]=1020-b[2]
        third = {k: [240, 500+200*i, 600, 80] for i,k in enumerate(p["capas"])}
        third["headline"] = [110, 350, 860, 100]
        third["logo"] = [780, 70, w, boxes["logo"][3]]
        third["scene"]=[0,0,1080,1350];third["focus"]=[64,64,500,240]
        for k,b in third.items():
            if k in p["capas"]: b[0]=(1080-b[2])//2
        choices = dict(zip(["Opción A","Opción B","Opción C"], [boxes,other,third]))
        from test_saly_p5_chain_v1 import P5RunTest
        answers,_=P5RunTest("test_request_is_the_only_input").situation_fixture()
        territory=answers["ART_EXPLORATION_V3"]["territories"][0]
        p["territorio_elegido"]={k:territory[k] for k in ("name","concept","narrative","moment_shown","focal_element","image_adds")}
        p["copy_aprobado"]={k:v["texto"] for k,v in p["capas"].items()}
        p["escena_visible"]={"momento":territory["moment_shown"]}
        originals=answers["LAYOUT_STUDY"]["options"]
        p["distribuciones"] = {"elegida":"Opción A", "opciones":[{"name": n, "boxes": b,"born_from": originals[i]["born_from"],"gives_up":originals[i]["gives_up"]} for i,(n,b) in enumerate(choices.items())],
            "decisiones":{n:{"razon":"Fixture de comparación", "medida":"largest_empty_pct", "valor":self.scope["medidas_distribucion"](b)["largest_empty_pct"], "dimensiones":{k:"Fixture "+k for k in self.dimensions}, "medidas":self.scope["medidas_distribucion"](b), "tradeoff":"Fixture gana/cede"} for n,b in choices.items()}}

    def analysis_fixture(self,boxes,measures):
        row=dict(observado="Fixture visual",funcion="Fixture comunicativo",rival="Fixture rival",
                 estado="SUSTENTADO",evidencia=[dict(ruta=["medidas","largest_empty_box"],valor=measures["largest_empty_box"]),
                            dict(ruta=["medidas","logo_relaciones","headline"],valor=measures["logo_relaciones"]["headline"])])
        return dict(grupos=[dict(row,roles=[k for k in boxes if k!="scene"])],
                    vacios=[dict(row,caja=measures["largest_empty_box"])],
                    dimensiones={k:dict(row) for k in self.dimensions})

    def recorrido_fixture(self):
        trace=[]
        cat=self.scope["catalogo_etapas"](self.guides)
        import saly_p5_chat_guide_v1 as guide
        from test_saly_p5_chain_v1 import P5RunTest
        response,_=P5RunTest("test_request_is_the_only_input").situation_fixture()
        for n, stage in cat.items():
            fields=stage["campos"]
            output={k:response[guide.STAGES[n-1]][k] for k in fields}
            aporte={}
            if n==1:
                output["situation_id"]=self.plan["situation_id"]
                self.plan["brief"]=output["brief"]
                aporte={"situation_id":output["situation_id"],"brief":output["brief"]}
            if n==3:
                output["copy"]=self.plan["copy_aprobado"]
            if n==4:
                output["copy"]=self.plan["copy_aprobado"]
                aporte={"copy_aprobado":self.plan["copy_aprobado"]}
            if n==5:
                for k in ("situation_id","moment","worker_today","feeling"): output[k]=trace[0]["salida"][k]
                aporte={"marco":self.plan["marco"]}
            if n==7:
                output["selected"]=self.plan["territorio_elegido"]["name"]
                aporte={"territorio_elegido":self.plan["territorio_elegido"]}
            if n==8:
                output["options"]=self.plan["distribuciones"]["opciones"]
                self.plan["analisis_opciones"]={o["name"]:self.analysis_fixture(o["boxes"],self.scope["medidas_distribucion"](o["boxes"])) for o in output["options"]}
                self.plan["preflight_distribucion"]=self.scope["diagnostico_distribucion"](self.guides,self.plan,output["options"])
                aporte={k:self.plan[k] for k in ("distribuciones","analisis_opciones","historial_distribucion","preflight_distribucion")}
            if n==9:
                output["layers"]=self.plan["capas"]
                self.plan["analisis_visible"]=self.analysis_fixture(self.plan["prevision"]["boxes"],self.plan["prevision"]["medidas"])
                study=self.plan["distribuciones"]
                reasons={k:"Fixture mide "+str(v["valor"]) for k,v in study["decisiones"].items()}
                output["layout_choice"]={"chosen":study["elegida"],"reason":reasons.pop(study["elegida"]),"discarded":reasons}
                aporte={k:v for k,v in self.plan.items() if k not in ("copy_aprobado","territorio_elegido","distribuciones","marco","analisis_opciones","historial_distribucion","preflight_distribucion","situation_id","brief")}
            if n==10:
                output["seen_order"]=["headline","cta","logo"]
            if n==11:
                output={"criteria":self.criteria,"composition_review":{"veredicto":"PASS","fallas":[],
                         "lectura":trace[-1]["salida"],"medidas":self.plan["prevision"]["medidas"],"analisis":self.plan["analisis_visible"]}}
            inputs=["pieza_prevista"] if "proyeccion" in stage["contrato"] else ["pedido"] if not trace else [f'{n-1}/{cat[n-1]["campos"][0]}']
            rows={}
            import re
            for k,rule in stage["actividades"].items():
                vis=re.match(r"^- `(VIS-D[\d.]+)`",rule)
                deferred=(vis and vis[1] in stage["contrato"].get("vis_diferidos",[])) or rule.startswith("**Contraste obligatorio [foto/")
                incoming=("brief" if not trace else self.scope["_proyeccion"](trace,stage["contrato"]) if inputs==["pieza_prevista"] else trace[-1]["salida"][inputs[0].split("/")[1]])
                rows[k]=dict(insumos=inputs,salidas=fields,aportes=list(aporte),porque="Synthetic fixture",
                             evidencia=[dict(tipo="entrada",ruta=[inputs[0]],valor=incoming),dict(tipo="salida",ruta=[fields[0]],valor=output[fields[0]])],
                             observado="Synthetic fixture",incidencias=[],contraste=dict(
                                 estado="DIFERIDO" if deferred else "VERIFICADO",prueba="Fixture only",
                                 rival="Synthetic alternative",brecha="Actual image pending" if deferred else None))
            trace.append(self.scope["evaluar_etapa"](self.guides,"brief",trace,output,aporte,rows))
        return trace

    def freeze(self):
        # Preserve the original error ordering for font provenance and other guards.
        try:
            self.plan["prevision"]=self.scope["prever_distribucion"](self.plan,self.files,"Inter")
        except ValueError as e:
            if "sin acreditar" not in str(e):
                raise
            self.plan["prevision"]={"boxes":{k:v["caja"] for k,v in self.plan["capas"].items()}}
            self.plan["prevision"]["boxes"].update(logo=[*self.plan["logo"],round(self.plan["logo"][2]*430/686)],focus=self.plan["foco"],scene=self.plan["escena_caja"])
            self.plan["prevision"]["medidas"]=self.scope["medidas_distribucion"](self.plan["prevision"]["boxes"])
        # Admission of source requirements occurs before the trace; independently test those guards.
        try:
            self.scope["congelar"](self.guides, "brief", self.criteria, self.plan, self.files, [])
        except ValueError as e:
            if "Recorrido incompleto" not in str(e):
                raise
        return self.scope["congelar"](self.guides, "brief", self.criteria, self.plan, self.files, self.recorrido_fixture())


    def test_etapas_fail_closed(self):
        from copy import deepcopy
        self.plan["prevision"]={"boxes":{k:v["caja"] for k,v in self.plan["capas"].items()}}
        self.plan["prevision"]["boxes"].update(logo=[*self.plan["logo"],round(self.plan["logo"][2]*430/686)],focus=self.plan["foco"],scene=self.plan["escena_caja"])
        self.plan["prevision"]["medidas"]=self.scope["medidas_distribucion"](self.plan["prevision"]["boxes"])
        trace=self.recorrido_fixture()
        cat=self.scope["catalogo_etapas"](self.guides)
        self.assertEqual(len(trace),len(cat))
        self.scope["validar_recorrido"](self.guides,"brief",trace,self.plan)
        for n,r in enumerate(trace):
            self.assertEqual(set(r["filas"]),set(cat[n+1]["actividades"]))
            before=trace[:n]
            rows=deepcopy(r["filas"]);ref=next(iter(rows))
            rows[ref]["incidencias"]=[dict(tipo="DEFECTO",detalle="Contraevidencia observada")]
            rows[ref]["contraste"].update(estado="DEFECTO",brecha="Contraevidencia")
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
        with self.assertRaisesRegex(ValueError,"alterada|Salida no coincide|Tipo de salida"):
            self.scope["validar_recorrido"](self.guides,"brief",changed,self.plan)

    def test_stage_output_adversarial(self):
        from copy import deepcopy
        from test_saly_p5_chain_v1 import P5RunTest
        import saly_p5_chat_guide_v1 as guide
        answers,_=P5RunTest("test_request_is_the_only_input").situation_fixture()
        cat=self.scope["catalogo_etapas"](self.guides)
        for n,key,value in ((8,"options",[]),(9,"layers",{}),(9,"self_critique",""),(11,"criteria",[])):
            out={k:deepcopy(answers[guide.STAGES[n-1]][k]) for k in cat[n]["campos"]}
            if n==9: out["layers"]={"headline":{"texto":"Fixture"}}
            if n==11: out=dict(criteria=[{"id":"test"}],composition_review=dict(veredicto="PASS",fallas=[]))
            out[key]=value
            with self.subTest(stage=n,key=key), self.assertRaisesRegex(ValueError,"Salida vacía"):
                self.scope["contrato_salida"](cat[n]["contrato"],out)
        for verdict,failures in (("ADJUST",[]),("PASS",["Defecto observado"])):
            with self.assertRaises(ValueError):
                self.scope["contrato_salida"](cat[11]["contrato"],dict(criteria=[{"id":"test"}],
                    composition_review=dict(veredicto=verdict,fallas=failures)))

    def test_spatial_analysis_counterfactuals(self):
        from copy import deepcopy
        option=self.plan["distribuciones"]["opciones"][0]
        boxes=option["boxes"]
        measure=self.scope["medidas_distribucion"](boxes)
        analysis=self.analysis_fixture(boxes,measure)
        validate=self.scope["validar_analisis"]
        self.assertEqual(validate(analysis,boxes,measure,self.plan["marco"],True),analysis)
        hole=deepcopy(analysis);hole["vacios"][0]["estado"]="DEFECTO"
        with self.assertRaisesRegex(ValueError,"no sustentado"):
            validate(hole,boxes,measure,self.plan["marco"],True)
        # A discarded option may have a defect; the chosen one may not.
        validate(hole,boxes,measure,self.plan["marco"],False)
        lone=deepcopy(analysis);group=lone["grupos"][0]
        group["roles"].remove("logo");lone["grupos"].append(dict(group,roles=["logo"]))
        with self.assertRaisesRegex(ValueError,"Firma aislada"):
            validate(lone,boxes,measure,self.plan["marco"],True)
        changed=deepcopy(analysis);changed["vacios"][0]["evidencia"][0]["valor"]=[0,0,0,0]
        with self.assertRaisesRegex(ValueError,"no reproducible"):
            validate(changed,boxes,measure,self.plan["marco"],True)

    def test_judge_scoped_observed_attribute(self):
        fact=dict(vista="pieza",zona="general",observado="Logo desconectado; legal legible",incidencias=[],
                  atributos={"firma":dict(valor=False,evidencia="No hay vínculo",limitacion=None),
                             "legal":dict(valor=True,evidencia="Texto visible",limitacion=None)})
        reading=json.dumps({"hechos":{"x":fact}})
        compare=self.scope["comparar"]
        finding={"x":dict(razon="Evidencia por criterio",coincide=True,brecha=None)}
        with self.assertRaisesRegex(ValueError,"contradice atributo"):
            compare(reading,"Integración",["x"],"No hay vínculo",True,None,finding,"firma")
        self.assertEqual(compare(reading,"Legal",["x"],"Legible",True,None,finding,"legal")["estado"],"PASS")
        finding["x"].update(coincide=False,brecha="Firma aislada")
        self.assertEqual(compare(reading,"Integración",["x"],"No hay vínculo",False,"Firma aislada",finding,"firma")["estado"],"DEFECTO")

    def test_cold_reader_contract_and_checklist_binding(self):
        from copy import deepcopy
        with patch.dict(self.scope, font=lambda *a:(ImageFont.load_default(),"fixture")):
            self.plan["prevision"]=self.scope["prever_distribucion"](self.plan,self.files,"Inter")
            trace=self.recorrido_fixture()
            self.assertEqual(len(trace),11)
            self.assertEqual(set(next(iter(trace[9]["resultados"].values()))["entrada"]),{"pieza_prevista"})
            last=deepcopy(trace[-1])
            last["salida"]["composition_review"]["lectura"]["looks_like"]="DIAPOSITIVA"
            with self.assertRaisesRegex(ValueError,"vinculada"):
                self.scope["evaluar_etapa"](self.guides,"brief",trace[:-1],last["salida"],last["aporte_plano"],last["filas"])
            # A different, otherwise valid checklist cannot be substituted during freeze.
            changed=deepcopy(self.criteria);changed[0]["metodo"]="Otro método no evaluado"
            with self.assertRaisesRegex(ValueError,"Checklist no coincide"):
                self.scope["congelar"](self.guides,"brief",changed,self.plan,self.files,trace)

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
        self.assertEqual(out["opciones"]["Opción B"]["cta"]["solape_vertical_pct"], 100.0)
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
        self.plan["distribuciones"]["decisiones"]["Opción B"]["valor"] = -1
        with self.assertRaisesRegex(ValueError, "Decisión sin medida"):
            study(self.plan)
        self.study()
        self.plan["logo"] = [700,700,145]
        with self.assertRaisesRegex(ValueError, "Distribución no coincide"):
            study(self.plan)

    def test_spatial_recovery_source_and_multiple_defects(self):
        from copy import deepcopy
        plan=self.plan
        diagnose=self.scope["diagnostico_distribucion"]
        options=deepcopy(plan["distribuciones"]["opciones"])
        good=diagnose(self.guides,plan,options)
        self.assertEqual(good["status"],"PASS",good)
        bad=deepcopy(options)
        bad[0]["boxes"]["headline"][1]=0
        bad[1]["boxes"]=deepcopy(bad[2]["boxes"])
        report=diagnose(self.guides,plan,bad)
        self.assertEqual(report["status"],"BLOCK")
        self.assertTrue(any(x.startswith("LAYOUT_TOO_CLOSE_TO_THE_EDGE") for x in report["failures"]))
        self.assertTrue(any(x.startswith("LAYOUT_OPTIONS_ALIKE") for x in report["failures"]))
        self.assertEqual(len(report["options"]),len(options))
        self.assertTrue(report["pairs"])
        self.assertIn(2,report["viable_indices"])
        self.assertEqual(diagnose(self.guides,plan,options),good)
        altered=deepcopy(plan)
        history=json.loads(self.history_source)
        history["pieces"]=[]
        altered["historial_distribucion"]=self.scope["historial_layout"](json.dumps(history),"0"*40)
        with self.assertRaisesRegex(ValueError,"Histórico no coincide"):
            diagnose(self.guides,altered,options)

    def test_partial_scene_geometry_and_render(self):
        plan=self.plan
        scene=[0,100,1080,1250]
        plan["escena_caja"]=scene
        plan["fondo_escena"]=dict(rol="white",color="#FFFFFF")
        plan["distribuciones"]["opciones"][0]["boxes"]["scene"]=scene
        choice=plan["distribuciones"]["decisiones"]["Opción A"]
        choice["medidas"]=self.scope["medidas_distribucion"](plan["distribuciones"]["opciones"][0]["boxes"])
        choice["valor"]=choice["medidas"][choice["medida"]]
        self.assertEqual(self.scope["estudio_logo"](plan)["elegida"],"Opción A")
        self.assertEqual(self.scope["fondo_escena_fuente"](self.guides,plan),"#FFFFFF")
        Image.new("RGB",(1080,1350),"#CCDDFF").save(self.photo)
        with patch.dict(self.scope, font=lambda *a: (ImageFont.load_default(), "fixture")):
            version=self.freeze()
            receipt=self.scope["componer"](version,1,self.photo,self.file,self.files,self.scope["cerrar"])
            self.assertEqual(receipt["render"]["boxes"]["scene"],scene)
            with Image.open(self.file) as out:
                self.assertEqual(out.getpixel((20,20)),(255,255,255))
                self.assertEqual(out.getpixel((20,500)),(204,221,255))
        plan["fondo_escena"]["color"]="#FF0000"
        with self.assertRaisesRegex(ValueError,"Fondo de escena fuera"):
            self.scope["fondo_escena_fuente"](self.guides,plan)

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
            del plan["distribuciones"]["decisiones"]["Opción B"]["dimensiones"][dimension]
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
        facts["pieza:analisis_perceptivo"]["observado"]=json.dumps(self.analysis_fixture(receipt["render"]["boxes"],receipt["render"]["medidas"]))
        targets={c["id"]:c for c in spec["criterios"]}
        targets.update({k:dict(modo="juicio") for k in spec["rubrica"]})
        for fact in facts.values():
            fact["incidencias"]=[]
            fact["atributos"]={k:dict(valor=(c["esperado"] if c["modo"]=="literal" else True),
                                      evidencia="Synthetic fixture",limitacion=None) for k,c in targets.items()}
        observe, compare = self.scope["observar"], self.scope["comparar"]
        reading = observe(receipt, facts)
        with self.assertRaises(ValueError):
            observe(receipt, dict(facts, foto=dict(facts["foto"], estado="PASS")))
        with self.assertRaises(ValueError):
            compare(reading, "Test", ["foto"], "test", True, "contradicción")
        def match(expected, view, cid=None):
            if cid is None: return compare(reading, expected, [view], "synthetic fixture", True, None)
            return compare(reading, expected, [view], "synthetic fixture", True, None,
                           {view:dict(razon="Fixture",coincide=True,brecha=None)},cid)
        def evidence(expected, refs, fail=None, missing=None, cid=None):
            findings = {r: dict(razon="Fixture "+r, coincide=False if r == fail else None if r == missing else True,
                                brecha="Fixture defect" if r in (fail, missing) else None) for r in refs}
            value = False if fail else None if missing else True
            return compare(reading, expected, refs, "Fixture", value, None if value else "Fixture defect", findings,cid)
        def criterion(c):
            zones = spec["evidencia_contraste"].get(c["id"])
            if c["id"] in spec["evidencia_contraste_logo"]:
                zones = ["soporte:contraste_logo_" + spec["evidencia_contraste_logo"][c["id"]][1:]]
            return evidence(c["esperado"], zones,cid=c["id"]) if zones else match(c["esperado"], c["vista"],c["id"])
        results = {c["id"]: criterion(c) for c in spec["criterios"]}
        def vis_match(k):
            zones = spec["evidencia_vis"].get(k)
            return evidence(spec["reglas"][k], zones,cid=k) if zones else match(spec["reglas"][k], "pieza",k)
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
        judge[self.vis[0]] = match(spec["reglas"][self.vis[0]], "pieza",self.vis[0])
        facts["texto"]["observado"] = "diferente"
        facts["texto"]["atributos"]["rol/headline"]["valor"]="diferente"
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
        results["rol/headline"] = match("Test", "texto","rol/headline")
        self.assertEqual(check(), "PASS")
        Image.new("RGB", (1080, 1350), "white").save(self.file)
        self.assertEqual(check(), "BLOCK")
