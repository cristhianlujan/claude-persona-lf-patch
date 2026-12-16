"""Structural integration tests. Fixture responses are not creative or semantic approval."""
import copy
import json
import runpy
from unittest.mock import patch
import unittest
from pathlib import Path
from hashlib import sha256
from saly_visual_director_v44 import strategy_packet, accept_strategy
from saly_creative_blueprint_handoff_v1 import (identity_context, request_blueprint, accept_blueprint, bind_identity,
    resolve_identity, bind_identity_snapshot, request_blueprint_review, accept_blueprint_review, seal,
    review_blueprint_cycle, bind_reviewed_identity, verify_reviewed_render_binding)

ROOT = Path(__file__).resolve().parents[1]
class BlueprintTest(unittest.TestCase):
    def setUp(self):
        self.raw = (ROOT / "sandbox_runs/saly_v04_final/saly_design_tokens_v048.w3c.json").read_bytes()
        self.sha = sha256(self.raw).hexdigest()
        self.identity = identity_context(self.raw, self.sha)
        brief = {"objective":"Explicar adelanto de sueldo sin prometer condiciones.", "audience":"Trabajadores con planilla conectada.",
                 "label":"Adelanto de sueldo", "kicker":"Tu sueldo, tu ritmo", "headline":"Cuando surge un imprevisto,",
                 "emphasis":"tienes opciones.", "body":"Conoce cómo acceder a parte del sueldo que ya trabajaste.",
                 "badge":"Sueldo ya trabajado", "cta":"Conoce SALY", "helper":"Sujeto a disponibilidad según tu planilla."}
        req = strategy_packet(brief,[1080,1350])
        res = {"schema":"SALY_CREATIVE_STRATEGY_RESPONSE_V1","request_sha256":req["sha256"],
               "audience_hypothesis":"Necesita claridad","alternatives":["Empatía","Explicación"],"selected":"Empatía",
               "central_idea":"Opciones ante un imprevisto","rationale":"Priorizar claridad","message_priority":[k for k in brief if k not in ("objective","audience")],
               "success_signal":"Comprensión del producto","guardrails":["No prometer condiciones"]}
        self.strategy=accept_strategy(req,res)
        self.packet=request_blueprint(self.strategy,self.identity)
        layers=[]
        def add(lid,kind,box,keys,colors,weight,resource):
            layers.append({"id":lid,"kind":kind,"box":box,"instruction":"Ubicar "+lid+" en su caja y mantener jerarquía del mensaje.",
                           "copy_keys":keys,"color_roles":colors,"font_weight":weight,
                           "text_layout": {"size_px":28,"line_height_px":34,"tracking_px":0,"align":"left","vertical_align":"center","wrap":True} if weight else None,
                           "resource":resource})
        add("scene","generated",[420,420,660,600],[],[],None,"Retrato documental durante una pausa; sin marcas ni texto.")
        add("logo","logo",[64,56,160,52],[],[],None,"OFFICIAL_LOGO")
        for i,k in enumerate(k for k in brief if k not in ("objective","audience","cta")):
            add(k,"text",[64,120+100*i,340,80],[k],["ink"],600,None)
        add("action","cta",[64,1110,310,76],["cta"],["cta","on_cta"],700,None)
        self.response={"schema":"SALY_ART_BLUEPRINT_RESPONSE_V1","request_sha256":self.packet["sha256"],"concept":"Pausa y claridad",
                       "exploration":["Narrativa abstracta","Escena cotidiana"],"rationale":"Identificación con el trabajador",
                       "direction":{k:"Crear "+k+" con luz lateral, escala editorial y espacio para el mensaje." for k in self.packet["payload"]["direction_fields"]},
                       "backdrop_role":"white","layers":layers,"self_critique":"Verificar legibilidad y proporción en producción."}
    def accept(self,response=None):
        return accept_blueprint(self.packet,response or self.response,self.strategy,self.identity)
    def test_handoff(self):
        art=self.accept()
        self.assertEqual(art["payload"]["preflight"]["status"],"STRUCTURAL_PASS_SEMANTIC_PENDING")
        b=bind_identity(art,self.strategy,self.raw,self.sha)["payload"]
        self.assertEqual(b["plan"],art["payload"]["plan"])
        self.assertFalse(b["production_ready"])
        self.assertFalse(b["render_executed"])
        self.assertEqual(b["bindings"][-1]["colors"]["cta"],"#008200")
    def test_unconstrained_geometry(self):
        r=copy.deepcopy(self.response);r["layers"][0]["box"]=[0,350,1080,650]
        self.assertEqual(self.accept(r)["payload"]["plan"]["blueprint"]["layer_specs"][0]["box"],[0,350,1080,650])
    def test_copy_missing(self):
        r=copy.deepcopy(self.response);r["layers"].pop(2)
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_COPY_COVERAGE"): self.accept(r)
    def test_wrong_cta(self):
        r=copy.deepcopy(self.response);r["layers"][-1]["color_roles"]=["ink","white"]
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_CTA_IDENTITY"): self.accept(r)
    def test_outside_canvas(self):
        r=copy.deepcopy(self.response);r["layers"][0]["box"]=[0,0,1081,1350]
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_GEOMETRY"): self.accept(r)
    def test_stale_response(self):
        r=copy.deepcopy(self.response);r["request_sha256"]="0"*64
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_RESPONSE_BINDING"): self.accept(r)
    def test_altered_artifact(self):
        a=self.accept();a["payload"]["plan"]["blueprint"]["art"]="alterado"
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_ARTIFACT_DRIFT"): bind_identity(a,self.strategy,self.raw,self.sha)
    def test_invalid_typography(self):
        r=copy.deepcopy(self.response);r["layers"][-1]["text_layout"]["size_px"]=1000
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_TYPOGRAPHY_GEOMETRY"): self.accept(r)
    def test_resolved_identity_uses_database_version(self):
        manifest=json.loads(self.raw)
        del manifest["$extensions"]["saly.operational_ui"]
        db_sha="a"*64
        resolution={"standard_version_id":10,"context_id":9,"mode":"EXPLORE","effect_authority":False,
                    "manifest_sha256":db_sha,"manifest":manifest}
        with patch("saly_creative_blueprint_handoff_v1.resolve",return_value=resolution) as resolver:
            context=resolve_identity(None,version_id=10,context_id=9,expected_sha=db_sha)
            resolver.assert_called_once()
            self.assertEqual(context["source"],"SUPABASE_RESOLVER")
            self.assertEqual(context["manifest_revision"],"0.4.7")
            req=request_blueprint(self.strategy,context)
            response=copy.deepcopy(self.response);response["request_sha256"]=req["sha256"]
            art=accept_blueprint(req,response,self.strategy,context)
            self.assertEqual(bind_identity_snapshot(art,self.strategy,context)["payload"]["identity_source"],context)
            with self.assertRaisesRegex(ValueError,"BLUEPRINT_DB_RESOLUTION_DRIFT"):
                resolve_identity(None,version_id=10,context_id=9,expected_sha="b"*64)
    def test_manifest_hash(self):
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_MANIFEST_HASH"): identity_context(self.raw,"0"*64)

    def enriched_fixture(self):
        req = request_blueprint(self.strategy, self.identity, enriched=True)
        r = copy.deepcopy(self.response)
        r.update(schema="SALY_ART_BLUEPRINT_RESPONSE_V2", request_sha256=req["sha256"],
                 artistic_vision={
                     "territories": [{"name": n, "approach": "Composición " + n, "benefit": "Claridad del mensaje",
                                      "risk": "Exceso de abstracción", "counterfactual": "Cambiar el foco para contrastar la lectura"}
                                     for n in r["exploration"]],
                     "selected": r["exploration"][1],
                     "dimension_rationale": {k: "Razón específica para " + k for k in req["payload"]["direction_fields"]},
                     "source_use": {"SALY_ATLAS": "Considerar profundidad y jerarquía", "FACTORY_COGNITION": "Comparar alternativas"},
                     "limitations": ["Fixture estructural, no ejecución artística"]})
        return req,r
    def test_enriched_knowledge_handoff(self):
        req,r = self.enriched_fixture()
        knowledge = req["payload"]["knowledge"]
        self.assertEqual({x["id"] for x in knowledge["sources"]},
                         {"SALY_ATLAS","SALY_INTEGRAL_METHOD","SALY_APPLICABILITY","FACTORY_ART_METHOD","FACTORY_DIRECTOR","FACTORY_COGNITION"})
        for x in knowledge["sources"]:
            self.assertEqual(sha256(x["text"].encode()).hexdigest(),x["sha256"])
        atlas = next(x["text"] for x in knowledge["sources"] if x["id"] == "SALY_ATLAS")
        for i in range(1,21):
            self.assertIn("V%02d " % i,atlas)
        art=accept_blueprint(req,r,self.strategy,self.identity)
        b=bind_identity_snapshot(art,self.strategy,self.identity)["payload"]
        self.assertEqual(b["artistic_vision"],r["artistic_vision"])
        self.assertEqual(b["effective_request"],req)
        self.assertEqual(b["plan"]["direction"]["scene"]["rationale"],r["artistic_vision"]["dimension_rationale"]["scene"])
        self.assertEqual(len(b["native_resource_requests"]),1)
        self.assertIn(r["layers"][0]["resource"],b["native_resource_requests"][0]["payload"]["prompt"])
        self.assertFalse(b["effect_authority"])
    def test_enriched_rejects_unknown_source(self):
        req,r = self.enriched_fixture()
        r["artistic_vision"]["source_use"]["INVENTED"] = "Fuente no recibida"
        with self.assertRaisesRegex(ValueError,"ART_SOURCE_USE"):
            accept_blueprint(req,r,self.strategy,self.identity)
    def test_enriched_rejects_missing_dimension_rationale(self):
        req,r = self.enriched_fixture()
        del r["artistic_vision"]["dimension_rationale"]["scene"]
        with self.assertRaisesRegex(ValueError,"ART_DIMENSION_RATIONALE"):
            accept_blueprint(req,r,self.strategy,self.identity)
    def test_enriched_rejects_source_drift(self):
        req,r = self.enriched_fixture()
        req["payload"]["knowledge"]["sources"][0]["text"] += "alterado"
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_PACKET_CHANGED"):
            accept_blueprint(req,r,self.strategy,self.identity)


    def review_fixture(self):
        req,r=self.enriched_fixture()
        art=accept_blueprint(req,r,self.strategy,self.identity)
        packet=request_blueprint_review(art)
        response={"schema":"SALY_BLUEPRINT_PREVENTIVE_REVIEW_RESPONSE_V1","request_sha256":packet["sha256"],
                  "criteria":{k:{"status":"PASS","layer_ids":["scene"],"evidence":"Fixture: plan examined.",
                                 "action":"Conservar la decisión."} for k in packet["payload"]["lenses"]}}
        return art,packet,response

    def test_preventive_review_pass(self):
        art,packet,r=self.review_fixture()
        self.assertNotIn("self_critique",packet["payload"])
        self.assertNotIn("rationale",packet["payload"])
        receipt=accept_blueprint_review(art,packet,r)
        self.assertEqual(receipt["payload"]["state"],"BLUEPRINT_REVIEW_PASS")
        self.assertFalse(receipt["payload"]["final_visual_qa"])
        self.assertEqual(bind_identity_snapshot(art,self.strategy,self.identity,
                         preventive_review=receipt)["payload"]["preventive_review"],receipt)

    def test_preventive_review_material_defect_returns_to_author(self):
        art,packet,r=self.review_fixture()
        r["criteria"]["visual_language"].update(status="ADJUST",layer_ids=["label","badge"],
            evidence="Fixture: repeated encapsulated labels imply UI.",action="Integrar editorialmente las etiquetas.")
        receipt=accept_blueprint_review(art,packet,r)
        self.assertEqual(receipt["payload"]["next_stage"],"ART_DIRECTION")
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_REVIEW_NOT_PASS"):
            bind_identity_snapshot(art,self.strategy,self.identity,preventive_review=receipt)

    def test_preventive_review_unassessable_is_not_pass(self):
        art,packet,r=self.review_fixture()
        r["criteria"]["text_density"]["status"]="NOT_ASSESSABLE"
        self.assertEqual(accept_blueprint_review(art,packet,r)["payload"]["state"],"REVIEW_INCOMPLETE")

    def test_preventive_review_wrong_hash(self):
        art,packet,r=self.review_fixture()
        r["request_sha256"]="0"*64
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_REVIEW_BINDING"):
            accept_blueprint_review(art,packet,r)

    def test_preventive_review_missing_lens(self):
        art,packet,r=self.review_fixture()
        del r["criteria"]["communication_semantics"]
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_REVIEW_COVERAGE"):
            accept_blueprint_review(art,packet,r)

    def test_preventive_review_invented_layer(self):
        art,packet,r=self.review_fixture()
        r["criteria"]["visual_language"]["layer_ids"]=["INVENTED"]
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_REVIEW_LAYER_REF"):
            accept_blueprint_review(art,packet,r)

    def test_preventive_review_adjust_without_layer(self):
        art,packet,r=self.review_fixture()
        r["criteria"]["visual_language"].update(status="ADJUST",layer_ids=[])
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_REVIEW_ADJUST_EVIDENCE"):
            accept_blueprint_review(art,packet,r)

    def test_preventive_review_forged_receipt(self):
        art,packet,r=self.review_fixture()
        receipt=accept_blueprint_review(art,packet,r)
        receipt["payload"]["review_provenance"]="INDEPENDENT"
        forged=seal(receipt["payload"])
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_REVIEW_RECEIPT_DRIFT"):
            bind_identity_snapshot(art,self.strategy,self.identity,preventive_review=forged)


    def cycle_attempt(self, art, history, fail=False):
        pending=review_blueprint_cycle(art,self.strategy,self.identity,history)
        packet=pending["payload"]["review_request"]
        r={"schema":"SALY_BLUEPRINT_PREVENTIVE_REVIEW_RESPONSE_V1","request_sha256":packet["sha256"],
           "criteria":{k:{"status":"PASS","layer_ids":["scene"],"evidence":"Fixture plan evidence.",
                          "action":"Conservar."} for k in packet["payload"]["lenses"]}}
        if fail:
            r["criteria"]["visual_language"].update(status="ADJUST",layer_ids=["label","badge"],
                evidence="Fixture: señales acumuladas de UI.",action="Integrar sin alterar copy.")
        return review_blueprint_cycle(art,self.strategy,self.identity,history,r)

    def test_review_cycle_first_pass(self):
        art,_,_=self.review_fixture()
        cycle=self.cycle_attempt(art,[])
        self.assertEqual(cycle["payload"]["state"],"BLUEPRINT_REVIEW_PASS")
        self.assertEqual(cycle["payload"]["remaining_attempts"],2)
        self.assertEqual(bind_reviewed_identity(art,self.strategy,self.identity,cycle)["payload"]["preventive_review_cycle"],cycle)

    def test_review_cycle_correction_then_pass(self):
        art,_,_=self.review_fixture()
        first=self.cycle_attempt(art,[],True)
        self.assertEqual(first["payload"]["state"],"RETURN_TO_ART_DIRECTION")
        self.assertEqual(first["payload"]["correction_request"]["payload"]["next_attempt"],2)
        req,r=self.enriched_fixture()
        r["layers"][2]["instruction"]="Integrar el antetítulo editorial al recorrido de lectura."
        revised=accept_blueprint(req,r,self.strategy,self.identity)
        second=self.cycle_attempt(revised,first["payload"]["history"])
        self.assertEqual(second["payload"]["attempt"],2)
        self.assertEqual(second["payload"]["state"],"BLUEPRINT_REVIEW_PASS")
        self.assertEqual(len(second["payload"]["receipts"]),2)
        self.assertEqual(bind_reviewed_identity(revised,self.strategy,self.identity,second)["payload"]["blueprint_sha256"],revised["sha256"])

    def test_review_cycle_third_fail_stops(self):
        art,_,_=self.review_fixture()
        history=[]
        for attempt in range(1,4):
            result=self.cycle_attempt(art,history,True)
            history=result["payload"]["history"]
            self.assertEqual(result["payload"]["attempt"],attempt)
        self.assertEqual(result["payload"]["state"],"BLUEPRINT_REVIEW_EXHAUSTED")
        self.assertEqual(result["payload"]["remaining_attempts"],0)
        self.assertIsNone(result["payload"]["next_stage"])
        self.assertIn("visual_language",result["payload"]["findings"])
        self.assertNotIn("correction_request",result["payload"])
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_REVIEW_ATTEMPT_LIMIT"):
            review_blueprint_cycle(art,self.strategy,self.identity,history)
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_REVIEW_NOT_PASS"):
            bind_reviewed_identity(art,self.strategy,self.identity,result)

    def test_review_cycle_third_pass(self):
        art,_,_=self.review_fixture()
        one=self.cycle_attempt(art,[],True)
        two=self.cycle_attempt(art,one["payload"]["history"],True)
        three=self.cycle_attempt(art,two["payload"]["history"])
        self.assertEqual(three["payload"]["state"],"BLUEPRINT_REVIEW_PASS")
        self.assertEqual(three["payload"]["remaining_attempts"],0)

    def test_review_cycle_rejects_replay_and_pass_history(self):
        art,_,_=self.review_fixture()
        one=self.cycle_attempt(art,[],True)
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_REVIEW_BINDING"):
            review_blueprint_cycle(art,self.strategy,self.identity,one["payload"]["history"],
                                   one["payload"]["history"][0]["review_response"])
        passed=self.cycle_attempt(art,[])
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_REVIEW_ALREADY_PASSED"):
            review_blueprint_cycle(art,self.strategy,self.identity,passed["payload"]["history"])


    def specialized_attempt(self, art, history, change=None):
        pending=review_blueprint_cycle(art,self.strategy,self.identity,history,specialized=True)
        packet=pending["payload"]["review_request"]
        r={"schema":"SALY_BLUEPRINT_SPECIALIZED_REVIEW_RESPONSE_V2","request_sha256":packet["sha256"],
           "criteria":{x["id"]:[{"id":"CURRENT","applicability":"APLICA","phase":"BLUEPRINT",
             "reason":"Fixture relevant to plan","trigger":"Brief","evidence_required":["Plan"],
             "status":"PASS","layer_ids":["scene"],"source_refs":["brief"],
             "evidence":"Fixture plan evidence.","action":"Conservar."}]
             for x in packet["payload"]["specialization"]["rubric"]["criteria"]}}
        if change: change(r["criteria"])
        return review_blueprint_cycle(art,self.strategy,self.identity,history,r,specialized=True)

    def test_specialized_review_projects_and_binds(self):
        art,_,_=self.review_fixture()
        cycle=self.specialized_attempt(art,[])
        self.assertEqual(cycle["payload"]["state"],"BLUEPRINT_REVIEW_PASS")
        receipt=cycle["payload"]["receipts"][-1]["payload"]
        self.assertEqual(len(receipt["response"]["criteria"]),30)
        self.assertEqual(len(receipt["projected_criteria"]),5)
        self.assertEqual(bind_reviewed_identity(art,self.strategy,self.identity,cycle)["payload"]["preventive_review_cycle"],cycle)

    def test_specialized_defect_never_averaged_and_three_stop(self):
        art,_,_=self.review_fixture()
        history=[]
        def change(rows):
            rows["VIS-D06.01"][0].update(status="ADJUST",evidence="Fixture: UI semantics.",action="Integrar editorialmente.")
        for _ in range(3):
            result=self.specialized_attempt(art,history,change)
            history=result["payload"]["history"]
            self.assertIn("VIS-D06.01",result["payload"]["findings"]["visual_language"]["action"])
        self.assertEqual(result["payload"]["state"],"BLUEPRINT_REVIEW_EXHAUSTED")

    def test_specialized_omission_rejected(self):
        art,_,_=self.review_fixture()
        with self.assertRaisesRegex(ValueError,"VISUAL_CRITERION_COVERAGE"):
            self.specialized_attempt(art,[],lambda rows: rows.pop("VIS-D10.03"))

    def test_specialized_cannot_hide_current_duty(self):
        art,_,_=self.review_fixture()
        def change(rows):
            rows["VIS-D06.01"][0].update(applicability="NO_APLICA",status=None,evidence_required=[],layer_ids=[],source_refs=[],evidence="",action="")
        with self.assertRaisesRegex(ValueError,"VISUAL_CURRENT_DUTY_HIDDEN"):
            self.specialized_attempt(art,[],change)

    def test_specialized_uncertainty_returns(self):
        art,_,_=self.review_fixture()
        def change(rows):
            rows["VIS-D05.03"][0].update(applicability="INCIERTA",status="NOT_ASSESSABLE",evidence="Falta fondo.",action="Precisar fondo.")
        result=self.specialized_attempt(art,[],change)
        self.assertEqual(result["payload"]["state"],"RETURN_TO_ART_DIRECTION")
        self.assertEqual(result["payload"]["receipts"][-1]["payload"]["projected_criteria"]["text_density"]["status"],"NOT_ASSESSABLE")

    def test_specialized_future_facet_is_not_pass(self):
        art,_,_=self.review_fixture()
        def change(rows):
            f=copy.deepcopy(rows["VIS-D08.01"][0])
            f.update(id="PIXELS",applicability="DIFERIDA",phase="RENDERED",status=None,evidence_required=["PNG"],layer_ids=[],source_refs=[],evidence="",action="")
            rows["VIS-D08.01"].append(f)
        result=self.specialized_attempt(art,[],change)
        self.assertIsNone(result["payload"]["receipts"][-1]["payload"]["response"]["criteria"]["VIS-D08.01"][1]["status"])
        self.assertEqual(result["payload"]["state"],"BLUEPRINT_REVIEW_PASS")


    def anti_ai_artifact(self):
        _, response = self.enriched_fixture()
        req = request_blueprint(self.strategy,self.identity,enriched=True,anti_ai=True)
        response["request_sha256"] = req["sha256"]
        return accept_blueprint(req,response,self.strategy,self.identity)

    def anti_ai_response(self, art, history, status="PASS", omit=False):
        pending=review_blueprint_cycle(art,self.strategy,self.identity,history,specialized=True)
        packet=pending["payload"]["review_request"]
        r={"schema":"SALY_BLUEPRINT_SPECIALIZED_REVIEW_RESPONSE_V2","request_sha256":packet["sha256"],
           "criteria":{x["id"]:[{"id":"CURRENT","applicability":"APLICA","phase":"BLUEPRINT",
             "reason":"Fixture relevant","trigger":"Brief","evidence_required":["Plan"],
             "status":"PASS","layer_ids":["scene"],"source_refs":["brief"],
             "evidence":"Fixture plan evidence.","action":"Conservar."}]
             for x in packet["payload"]["specialization"]["rubric"]["criteria"]}}
        for cid in packet["payload"]["anti_pattern_ai"]["guidance"]["mapped_criteria"]:
            if omit and cid=="VIS-D10.01":
                continue
            extra=copy.deepcopy(r["criteria"][cid][0])
            extra.update(id="ANTI_PATTERN_AI")
            if cid=="VIS-D10.01":
                extra.update(status=status,evidence="Fixture contextual pattern review.",action="Reinterpretar si afecta el objetivo.")
            r["criteria"][cid].append(extra)
        return r

    def test_anti_ai_cannot_skip_specialized_judge(self):
        art=self.anti_ai_artifact()
        with self.assertRaisesRegex(ValueError,"ANTI_AI_SPECIALIZED_REVIEW_REQUIRED"):
            review_blueprint_cycle(art,self.strategy,self.identity,[])
        with self.assertRaisesRegex(ValueError,"ANTI_AI_REVIEW_CYCLE_REQUIRED"):
            bind_identity_snapshot(art,self.strategy,self.identity)

    def test_anti_ai_required_facet(self):
        art=self.anti_ai_artifact()
        with self.assertRaisesRegex(ValueError,"VISUAL_ANTI_AI_FACET_REQUIRED"):
            review_blueprint_cycle(art,self.strategy,self.identity,[],self.anti_ai_response(art,[],omit=True),specialized=True)

    def test_anti_ai_contextual_result_and_bound_cycle(self):
        art=self.anti_ai_artifact()
        one=review_blueprint_cycle(art,self.strategy,self.identity,[],self.anti_ai_response(art,[],status="ADJUST"),specialized=True)
        self.assertEqual(one["payload"]["state"],"RETURN_TO_ART_DIRECTION")
        self.assertIn("ANTI_PATTERN_AI",one["payload"]["findings"]["visual_language"]["action"])
        history=one["payload"]["history"]
        two=review_blueprint_cycle(art,self.strategy,self.identity,history,self.anti_ai_response(art,history),specialized=True)
        self.assertEqual(two["payload"]["state"],"BLUEPRINT_REVIEW_PASS")
        self.assertEqual(bind_reviewed_identity(art,self.strategy,self.identity,two)["payload"]["preventive_review_cycle"],two)


    def advertising_artifact(self):
        _, response = self.enriched_fixture()
        req = request_blueprint(self.strategy,self.identity,enriched=True,anti_ai=True,advertising=True)
        response["request_sha256"] = req["sha256"]
        return accept_blueprint(req,response,self.strategy,self.identity)

    def advertising_response(self, art, history, defect=None, omit=None):
        r=self.anti_ai_response(art,history)
        packet=review_blueprint_cycle(art,self.strategy,self.identity,history,specialized=True)["payload"]["review_request"]
        for f in packet["payload"]["advertising_direction"]["guidance"]["facets"]:
            if f["id"]==omit: continue
            extra=copy.deepcopy(r["criteria"][f["criterion"]][0])
            extra.update(id=f["id"])
            if f["id"]==defect:
                extra.update(status="ADJUST",evidence="Fixture: incompatible treatment.",action="Corregir tratamiento.")
            r["criteria"][f["criterion"]].append(extra)
        return r

    def test_advertising_facets_required(self):
        art=self.advertising_artifact()
        with self.assertRaisesRegex(ValueError,"VISUAL_ADVERTISING_FACET_REQUIRED:SELECTIVE_FOCUS"):
            review_blueprint_cycle(art,self.strategy,self.identity,[],self.advertising_response(art,[],omit="SELECTIVE_FOCUS"),specialized=True)

    def test_advertising_contextual_cta_defect_returns(self):
        art=self.advertising_artifact()
        one=review_blueprint_cycle(art,self.strategy,self.identity,[],self.advertising_response(art,[],defect="ADVERTISING_CTA"),specialized=True)
        self.assertEqual(one["payload"]["state"],"RETURN_TO_ART_DIRECTION")
        self.assertIn("ADVERTISING_CTA",one["payload"]["findings"]["communication_semantics"]["action"])
        history=one["payload"]["history"]
        two=review_blueprint_cycle(art,self.strategy,self.identity,history,self.advertising_response(art,history),specialized=True)
        self.assertEqual(two["payload"]["state"],"BLUEPRINT_REVIEW_PASS")
        self.assertEqual(bind_reviewed_identity(art,self.strategy,self.identity,two)["payload"]["preventive_review_cycle"],two)

    def test_advertising_requires_anti_ai(self):
        with self.assertRaisesRegex(ValueError,"ADVERTISING_DIRECTION_REQUIRES_ANTI_AI"):
            request_blueprint(self.strategy,self.identity,enriched=True,advertising=True)


    def flexible_cta_artifact(self, mode="EDITORIAL", spec=None, roles=None):
        _, response=self.enriched_fixture()
        req=request_blueprint(self.strategy,self.identity,enriched=True,anti_ai=True,advertising=True,flexible_cta=True)
        response["request_sha256"]=req["sha256"]
        layer=next(l for l in response["layers"] if l["kind"]=="cta")
        layer["cta_treatment"]=spec if spec is not None else {"mode":mode,"radius_px":0,"padding_x_px":0,"stroke_px":2 if mode=="OUTLINE" else 0}
        layer["color_roles"]=roles if roles is not None else (["cta","on_cta"] if mode in ("FILLED","STRIP") else ["cta"])
        return accept_blueprint(req,response,self.strategy,self.identity)

    def test_flexible_cta_modes_bound_to_judged_blueprint(self):
        for mode in ("FILLED","STRIP","OUTLINE","EDITORIAL"):
            with self.subTest(mode=mode):
                art=self.flexible_cta_artifact(mode)
                with self.assertRaisesRegex(ValueError,"ANTI_AI_REVIEW_CYCLE_REQUIRED"):
                    bind_identity_snapshot(art,self.strategy,self.identity)
                response=self.advertising_response(art,[])
                cycle=review_blueprint_cycle(art,self.strategy,self.identity,[],response,specialized=True)
                self.assertEqual(cycle["payload"]["state"],"BLUEPRINT_REVIEW_PASS")
                bound=bind_reviewed_identity(art,self.strategy,self.identity,cycle)["payload"]
                self.assertEqual(bound["bindings"][-1]["cta_treatment"]["mode"],mode)
                self.assertIn("cta_treatment_contract",cycle["payload"]["review_request"]["payload"])

    def test_flexible_cta_rejects_bad_roles_and_geometry(self):
        with self.assertRaisesRegex(ValueError,"CTA_TREATMENT_IDENTITY"):
            self.flexible_cta_artifact("EDITORIAL",roles=["ink"])
        with self.assertRaisesRegex(ValueError,"CTA_TREATMENT_GEOMETRY"):
            self.flexible_cta_artifact("FILLED",spec={"mode":"FILLED","radius_px":999,"padding_x_px":0,"stroke_px":0})

    def test_flexible_cta_requires_advertising(self):
        with self.assertRaisesRegex(ValueError,"CTA_FLEX_ADVERTISING_REQUIRED"):
            request_blueprint(self.strategy,self.identity,enriched=True,flexible_cta=True)


    def reviewed_flexible_fixture(self, mode="EDITORIAL"):
        art=self.flexible_cta_artifact(mode)
        cycle=review_blueprint_cycle(art,self.strategy,self.identity,[],self.advertising_response(art,[]),specialized=True)
        return bind_reviewed_identity(art,self.strategy,self.identity,cycle)

    def test_render_binding_replays_exact_reviewed_artifact(self):
        bound=self.reviewed_flexible_fixture()
        self.assertEqual(verify_reviewed_render_binding(bound),bound)

    def test_render_binding_rejects_resealed_copy(self):
        p=copy.deepcopy(self.reviewed_flexible_fixture()["payload"])
        p["plan"]["components"][-1]["copy"]=["Copy distinto"]
        with self.assertRaisesRegex(ValueError,"ARTBOARD_REVIEWED_BINDING_DRIFT"):
            verify_reviewed_render_binding(seal(p))

    def test_render_binding_rejects_resealed_geometry_and_style(self):
        p=copy.deepcopy(self.reviewed_flexible_fixture("OUTLINE")["payload"])
        for l in (p["plan"]["blueprint"]["layer_specs"][-1],p["plan"]["blueprint"]["design_lock"]["LOCK"]["layer_specs"][-1],p["bindings"][-1]):
            l["cta_treatment"]["radius_px"]=5
        with self.assertRaisesRegex(ValueError,"ARTBOARD_REVIEWED_BINDING_DRIFT"):
            verify_reviewed_render_binding(seal(p))

    def test_render_binding_rejects_self_sealed_minimal_pass(self):
        p=copy.deepcopy(self.reviewed_flexible_fixture()["payload"])
        p["preventive_review_cycle"]=seal({"state":"BLUEPRINT_REVIEW_PASS","blueprint_sha256":p["blueprint_sha256"],"review_request":p["preventive_review_cycle"]["payload"]["review_request"]})
        with self.assertRaisesRegex(ValueError,"ARTBOARD_CTA_REVIEW_HISTORY_REQUIRED"):
            verify_reviewed_render_binding(seal(p))

    def test_render_binding_rejects_changed_verdict(self):
        p=copy.deepcopy(self.reviewed_flexible_fixture()["payload"])
        c=p["preventive_review_cycle"]["payload"]
        c["history"][-1]["review_response"]["criteria"]["VIS-D01.01"][-1]["status"]="ADJUST"
        p["preventive_review_cycle"]=seal(c)
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_REVIEW_CYCLE_DRIFT"):
            verify_reviewed_render_binding(seal(p))


    def director_preview_fixture(self):
        from PIL import Image
        from io import BytesIO
        bound = self.reviewed_flexible_fixture()
        raw = BytesIO()
        Image.new("RGB", (1080,1350), "white").save(raw, format="PNG")
        png = raw.getvalue()
        p = bound["payload"]
        receipt = {"state":"CANDIDATE_RENDERED_TECHNICAL_ONLY", "effect_authority":False,
            "semantic_qa":"NOT_RUN", "artistic_scene_complete":True, "dimensions":[1080,1350],
            "blueprint_sha256":p["blueprint_sha256"],"binding_sha256":bound["sha256"],
            "png_sha256":sha256(png).hexdigest(),
            "layers":[{"id":l["id"],"box":l["box"],"clipped":False,
                       "font_ready":True,"image_ready":True}
                      for l in p["plan"]["blueprint"]["layer_specs"]]}
        return bound,png,receipt

    def test_director_preview_refinement_does_not_transfer_review(self):
        from saly_creative_blueprint_handoff_v1 import request_art_refinement, accept_art_refinement
        b,png,r=self.director_preview_fixture()
        q=request_art_refinement(b,png,r)
        revised=copy.deepcopy(q["payload"]["art_response"])
        revised["concept"] += " Refinamiento de fixture."
        response={"schema":"SALY_ART_REFINEMENT_RESPONSE_V1","request_sha256":q["sha256"],
                  "decision":"REFINE","findings":[{"layer_ids":[revised["layers"][0]["id"]],
                    "observation":"Observación de fixture, no juicio real.","impact":"Impacto de fixture.",
                    "action":"Refinar propuesta de prueba."}],"revised_art_response":revised}
        result=accept_art_refinement(b,png,r,q,response)["payload"]
        self.assertEqual(result["state"],"ART_DIRECTION_REVISED_REVIEW_REQUIRED")
        self.assertFalse(result["review_transferred"])
        self.assertTrue(result["prior_review_budget_reconciliation_required"])
        self.assertNotEqual(result["revised_blueprint"]["sha256"],b["payload"]["blueprint_sha256"])
        with self.assertRaisesRegex(ValueError,"ART_REFINEMENT_NO_CHANGE"):
            accept_art_refinement(b,png,r,q,{**response,"revised_art_response":q["payload"]["art_response"]})

    def test_director_preview_requires_exact_png_and_layers(self):
        from saly_creative_blueprint_handoff_v1 import request_art_refinement
        b,png,r=self.director_preview_fixture()
        with self.assertRaisesRegex(ValueError,"ART_REFINEMENT_PREVIEW_BINDING"):
            request_art_refinement(b,png,{**r,"png_sha256":"0"*64})
        with self.assertRaisesRegex(ValueError,"ART_REFINEMENT_PREVIEW_BINDING"):
            request_art_refinement(b,png,{**r,"artistic_scene_complete":False})
        altered=copy.deepcopy(r);altered["layers"][0]["box"][0]+=1
        with self.assertRaisesRegex(ValueError,"ART_REFINEMENT_PREVIEW_LAYER_DRIFT"):
            request_art_refinement(b,png,altered)

    def native_review_fixture(self):
        bridge=runpy.run_path(str(ROOT/"sandbox/lf_contract_gate_test/specialist_judges_v1/visual_communication/saly_native_review_bridge_v1.py"))
        packet=request_blueprint(self.strategy,self.identity,enriched=True,anti_ai=True,advertising=True,flexible_cta=True)
        art=self.flexible_cta_artifact()
        cycles=[]
        history=[]
        for i in range(3):
            res=self.advertising_response(art,history,defect="ADVERTISING_CTA")
            cycle=review_blueprint_cycle(art,self.strategy,self.identity,history,res,specialized=True)
            cycles.append(bridge["envelope"](packet,cycle,"a"*64))
            history=cycle["payload"]["history"]
        return bridge,packet,cycles

    def test_fresh_creation_probe_has_distinct_pinned_intake(self):
        from types import SimpleNamespace
        bridge=runpy.run_path(str(ROOT/"sandbox/lf_contract_gate_test/specialist_judges_v1/visual_communication/saly_native_review_bridge_v1.py"))
        receiver=SimpleNamespace(repo="owner/repo",head="a"*40)
        new="sandbox_runs/saly_v04_final/social_blueprint_fresh_creation_probe_v1.json"
        old="sandbox_runs/saly_v04_final/social_blueprint_specialized_pilot_v1.json"
        identity="sandbox_runs/saly_v04_final/saly_design_tokens_v048.w3c.json"
        paths=(new,old,identity)
        task={"source_sha256":{f"github://{receiver.repo}@{receiver.head}/{p}":sha256((ROOT/p).read_bytes()).hexdigest() for p in paths}}
        source=bridge["source_request"]
        with patch.dict(source.__globals__,{"git_bytes":lambda r,p,s:(ROOT/p).read_bytes()}):
            packet=source(receiver,task,{"request_path":new,"identity_path":identity})
            historical=source(receiver,task,{"request_path":old,"identity_path":identity})
            self.assertNotEqual(packet["sha256"],historical["sha256"])
            self.assertEqual(packet["payload"]["strategy"]["brief"],json.loads((ROOT/new).read_bytes())["brief"])
            self.assertFalse(packet["payload"]["effect_authority"])
            self.assertIn("advertising_direction",packet["payload"])
            self.assertIn("anti_pattern_ai",packet["payload"])
            self.assertIn("cta_treatment_contract",packet["payload"])
            with self.assertRaisesRegex(ValueError,"SALY_NATIVE_SOURCE_PIN"):
                source(receiver,{"source_sha256":{}},{"request_path":new,"identity_path":identity})

    def test_fresh_native_authored_receipt_materialization(self):
        # Temporary isolated computation only: authored judgments, not fixture approval.
        import base64
        from saly_review_bundle_v1 import pack, canonical
        from types import SimpleNamespace
        bridge=runpy.run_path(str(ROOT/"sandbox/lf_contract_gate_test/specialist_judges_v1/visual_communication/saly_native_review_bridge_v1.py"))
        fresh=json.loads((ROOT/"sandbox_runs/saly_v04_final/social_blueprint_fresh_creation_probe_v1.json").read_bytes())
        req=strategy_packet(fresh["brief"],[1080,1350])
        strategy=accept_strategy(req,{**fresh["strategy_response_unbound"],"request_sha256":req["sha256"]})
        identity=self.identity
        packet=request_blueprint(strategy,identity,enriched=True,anti_ai=True,advertising=True,flexible_cta=True)
        authored=json.loads("{\"schema\":\"SALY_ART_BLUEPRINT_RESPONSE_V2\",\"concept\":\"La jornada sigue: el gasto cotidiano entra en el encuadre de una actividad real, no en una pantalla financiera.\",\"exploration\":[\"La mesa de trabajo continúa\",\"El calendario de la semana\"],\"rationale\":\"El primer territorio usa la continuidad espacial de un mostrador y una mirada natural para dar contexto al mensaje. El segundo sería una composición de planos tipográficos inspirada en un calendario, con menos identificación humana. El primero es más adecuado para una audiencia que necesita entender una alternativa sin presión.\",\"direction\":{\"scene\":\"Trabajadora peruana adulta en una pausa de su jornada en un taller luminoso, organiza sus objetos sobre el mostrador; teléfono apoyado, sin notificación ni dinero. Su figura y manos se concentran en el tercio inferior izquierdo; la profundidad del mostrador conduce hacia la acción a la derecha.\",\"style\":\"Fotografía documental editorial de formato 4:5, composición diagonal de espacio real y contraste de escalas. La línea constructiva del borde del mostrador aporta el único acento gráfico ambiental; no añadir ornamentos autónomos. Un solo CTA sólido.\",\"background\":\"La luz lateral de una ventana recorre la pared superior y el plano de mostrador claro que asciende ópticamente hacia la derecha. La zona del mensaje superior y la superficie inferior derecha deben ser luminosas, mates, con detalle selectivamente desenfocado y transición tonal continua; conservar manos, rostro y borde del mostrador nítidos.\",\"typography\":\"Inter, titular 66/76 y resolución 76/86 en tinta, 36/44 para el apoyo y 30/38 para condición. A tamaño móvil los dos primeros focos deben conservar relación y el cuerpo ocupar hasta cuatro líneas, con aire suficiente. El CTA usa 36/44 y blanco.\",\"hierarchy\":\"Logo y categoría arriba; antetítulo precede al enunciado. El peso del enunciado ocupa la parte superior, la escena continúa debajo y el apoyo se lee en el plano derecho, seguido de sueldo trabajado, CTA y condición. Mantener una sola acción.\",\"visual_impact\":\"Contrapesar la masa del titular alto y la figura inferior izquierda con texto y acción en la parte inferior derecha. La línea real del mostrador conecta ambos planos; verde ambiental apagado y verde CTA localizado. Sin marcas gráficas flotantes ni tipografía cursiva.\"},\"backdrop_role\":\"white\",\"layers\":[{\"id\":\"scene\",\"kind\":\"generated\",\"box\":[0,0,1080,1350],\"instruction\":\"Crear una sola escena continua, con relación diagonal entre figura, mostrador y áreas claras de lectura.\",\"copy_keys\":[],\"color_roles\":[],\"font_weight\":null,\"text_layout\":null,\"resource\":\"Fotografía editorial vertical 4:5 de una trabajadora peruana adulta en una pausa de jornada en un taller de costura luminoso y auténtico. Plano medio, luz natural lateral, detalle de manos organizando una libreta y teléfono apoyado sobre un mostrador de madera clara mate. Figura situada en la zona inferior izquierda x=40–525, y=465–1250; cara y manos visibles. La pared superior hasta y=420 y el plano de mostrador a la derecha desde x=550, y=490 a y=1200 reciben luz difusa continua de la ventana, de valor alto y textura suave, para incorporar texto después. Perspectiva del mostrador conecta la figura al plano derecho sin borde de recuadro; un pequeño canto verde apagado del mobiliario conduce la mirada hacia la derecha. Fondo con profundidad de campo selectiva, foco en rostro, manos y borde del mostrador; zonas de lectura claras y poco detalladas. Color natural, no dramatizar angustia; imagen sin texto ni marcas.\"},{\"id\":\"logo\",\"kind\":\"logo\",\"box\":[0,26,300,110],\"instruction\":\"Reservar el activo oficial transparente completo, sin redibujar; comprobar huella visible y margen óptico con los bytes reales.\",\"copy_keys\":[],\"color_roles\":[],\"font_weight\":null,\"text_layout\":null,\"resource\":\"OFFICIAL_LOGO\"},{\"id\":\"label\",\"kind\":\"text\",\"box\":[640,72,368,42],\"instruction\":\"Identificar el servicio arriba a la derecha como texto abierto, subordinado al titular.\",\"copy_keys\":[\"label\"],\"color_roles\":[\"secondary\"],\"font_weight\":500,\"text_layout\":{\"size_px\":28,\"line_height_px\":36,\"tracking_px\":0,\"align\":\"right\",\"vertical_align\":\"center\",\"wrap\":true},\"resource\":null},{\"id\":\"kicker\",\"kind\":\"text\",\"box\":[72,150,936,44],\"instruction\":\"Antetítulo abierto, mantener ritmo con el titular.\",\"copy_keys\":[\"kicker\"],\"color_roles\":[\"secondary\"],\"font_weight\":500,\"text_layout\":{\"size_px\":32,\"line_height_px\":40,\"tracking_px\":0,\"align\":\"left\",\"vertical_align\":\"center\",\"wrap\":true},\"resource\":null},{\"id\":\"headline\",\"kind\":\"text\",\"box\":[72,210,936,86],\"instruction\":\"Enunciado principal, primera línea sin tratamientos ornamentales.\",\"copy_keys\":[\"headline\"],\"color_roles\":[\"ink\"],\"font_weight\":700,\"text_layout\":{\"size_px\":66,\"line_height_px\":76,\"tracking_px\":0,\"align\":\"left\",\"vertical_align\":\"center\",\"wrap\":true},\"resource\":null},{\"id\":\"emphasis\",\"kind\":\"text\",\"box\":[72,296,936,96],\"instruction\":\"Continuación del enunciado, acento tipográfico por escala y proximidad.\",\"copy_keys\":[\"emphasis\"],\"color_roles\":[\"ink\"],\"font_weight\":700,\"text_layout\":{\"size_px\":76,\"line_height_px\":86,\"tracking_px\":0,\"align\":\"left\",\"vertical_align\":\"center\",\"wrap\":true},\"resource\":null},{\"id\":\"body\",\"kind\":\"text\",\"box\":[560,500,448,216],\"instruction\":\"Apoyo en el plano claro derecho; conservar texto corrido y cuatro líneas previstas, ajustar encuadre si el fondo interfiere.\",\"copy_keys\":[\"body\"],\"color_roles\":[\"ink\"],\"font_weight\":400,\"text_layout\":{\"size_px\":36,\"line_height_px\":44,\"tracking_px\":0,\"align\":\"left\",\"vertical_align\":\"center\",\"wrap\":true},\"resource\":null},{\"id\":\"badge\",\"kind\":\"text\",\"box\":[560,745,448,48],\"instruction\":\"Afirmación abierta de sueldo trabajado, con peso moderado y vínculo con el apoyo.\",\"copy_keys\":[\"badge\"],\"color_roles\":[\"ink\"],\"font_weight\":600,\"text_layout\":{\"size_px\":32,\"line_height_px\":40,\"tracking_px\":0,\"align\":\"left\",\"vertical_align\":\"center\",\"wrap\":true},\"resource\":null},{\"id\":\"action\",\"kind\":\"cta\",\"box\":[560,870,368,92],\"instruction\":\"Única acción comercial de superficie sólida verde; dejar respiración al borde del plano y proteger la lectura.\",\"copy_keys\":[\"cta\"],\"color_roles\":[\"cta\",\"on_cta\"],\"font_weight\":600,\"text_layout\":{\"size_px\":36,\"line_height_px\":44,\"tracking_px\":0,\"align\":\"center\",\"vertical_align\":\"center\",\"wrap\":false},\"resource\":null,\"cta_treatment\":{\"mode\":\"FILLED\",\"radius_px\":12,\"padding_x_px\":24,\"stroke_px\":0}},{\"id\":\"helper\",\"kind\":\"text\",\"box\":[560,990,448,118],\"instruction\":\"Condición literal próxima al CTA, en dos o tres líneas legibles sobre el mismo plano claro.\",\"copy_keys\":[\"helper\"],\"color_roles\":[\"secondary\"],\"font_weight\":400,\"text_layout\":{\"size_px\":30,\"line_height_px\":38,\"tracking_px\":0,\"align\":\"left\",\"vertical_align\":\"center\",\"wrap\":true},\"resource\":null}],\"self_critique\":\"La dirección reduce la separación frontal texto-foto al trabajar un solo plano continuo. La superficie de lectura inferior derecha depende de la luz y el foco reales: debe verificarse en el render; el apoyo y la condición requieren medición de línea, contraste y escala a 360 px. No se afirma calidad raster.\",\"artistic_vision\":{\"territories\":[{\"name\":\"La mesa de trabajo continúa\",\"approach\":\"Fotografía de una jornada cotidiana con una diagonal constructiva de mostrador; composición editorial superior y recorrido hacia acción inferior derecha.\",\"benefit\":\"Identificación humana, profundidad y relación de gesto con mensaje.\",\"risk\":\"La superficie de lectura podría perder contraste al renderizar.\",\"counterfactual\":\"Reencuadrar la escena y controlar luz del plano, sin añadir tarjetas.\"},{\"name\":\"El calendario de la semana\",\"approach\":\"Composición tipográfica de planos de papel y sombras inspirada en intervalos semanales; no usar retrato ni calendario literal con fechas.\",\"benefit\":\"Síntesis del tiempo y lectura directa.\",\"risk\":\"Puede perder identificación cotidiana o parecer genérica.\",\"counterfactual\":\"Si el retrato no sostiene el mensaje, explorar esa tesis sin cambiar copy.\"}],\"selected\":\"La mesa de trabajo continúa\",\"dimension_rationale\":{\"scene\":\"El gesto de organizar sus objetos hace tangible la jornada sin atribuir resultado financiero.\",\"style\":\"La fotografía continua y el contraste editorial distinguen publicidad de una aplicación.\",\"background\":\"La luz y la perspectiva del mostrador conectan las zonas de lectura sin división rígida.\",\"typography\":\"Peso y escala relativos priorizan el mensaje y reservan espacio suficiente a la condición.\",\"hierarchy\":\"Secuencia de comprensión y una acción única sin contenedores para los secundarios.\",\"visual_impact\":\"Acento ambiental subordinado, CTA concentrado y recorrido diagonal entre persona y mensaje.\"},\"source_use\":{\"FACTORY_ART_METHOD\":\"Aplicar relación de espacio, percepción y propósito de los elementos como método; no copiar una retícula.\"},\"limitations\":[\"No se han visto píxeles de la nueva escena.\",\"El logo y las fuentes oficiales requieren readback de sus bytes antes de materializar.\",\"No se certifica independencia ni calidad final.\"]}}")
        authored["request_sha256"]=packet["sha256"]
        artifact=accept_blueprint(packet,authored,strategy,identity)
        pending=review_blueprint_cycle(artifact,strategy,identity,[],specialized=True)
        review={"schema":"SALY_BLUEPRINT_SPECIALIZED_REVIEW_RESPONSE_V2","request_sha256":pending["payload"]["review_request"]["sha256"],"criteria":json.loads("{\"VIS-D01.01\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"headline\",\"emphasis\",\"action\"],\"source_refs\":[\"brief\",\"message_priority\"],\"evidence\":\"El titular introduce un gasto cotidiano y el CTA invita a conocer SALY, sin prometer dinero.\",\"action\":\"Preservar una sola acción informativa.\"},{\"id\":\"ADVERTISING_CTA\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"Faceta explícita requerida por la especialidad para esta publicidad.\",\"trigger\":\"Dirección publicitaria y prevención de patrones genéricos.\",\"evidence_required\":[\"Relaciones de capas y escena descritas.\"],\"status\":\"PASS\",\"layer_ids\":[\"action\",\"helper\"],\"source_refs\":[\"identity\",\"direction\"],\"evidence\":\"CTA FILLED #008200 con texto blanco, 368×92, radio 12, padding 24, una sola acción y condición próxima; cumple tratamiento previsto.\",\"action\":\"Mantener contraste y revisar su proporción final.\"}],\"VIS-D01.02\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"label\",\"kicker\",\"headline\",\"emphasis\",\"body\",\"badge\",\"action\",\"helper\"],\"source_refs\":[\"brief\"],\"evidence\":\"Las ocho piezas de copy están asignadas una vez; la escena no contiene texto adicional.\",\"action\":\"Conservar la literalidad.\"}],\"VIS-D01.03\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"body\",\"badge\",\"label\"],\"source_refs\":[\"message_priority\"],\"evidence\":\"La categoría identifica; el cuerpo explica el acceso y la frase de sueldo trabajado fija el origen. La repetición es semánticamente funcional.\",\"action\":\"Mantener el peso secundario del badge.\"}],\"VIS-D02.01\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"helper\"],\"source_refs\":[\"brief\"],\"evidence\":\"La trabajadora organiza objetos, no recibe dinero ni muestra aprobación. La condición está asociada a la acción.\",\"action\":\"Evitar símbolos de aprobación y mantener la condición.\"}],\"VIS-D02.02\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"headline\",\"body\"],\"source_refs\":[\"concept\",\"direction\"],\"evidence\":\"La continuidad de la jornada y la lectura del gasto se apoyan mutuamente por el encuadre de actividad real.\",\"action\":\"Preservar el plano de mostrador como enlace.\"}],\"VIS-D02.03\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"headline\",\"body\"],\"source_refs\":[\"brief\"],\"evidence\":\"Tono cotidiano sin angustia ni estereotipo de urgencia; el lenguaje es informativo para trabajadores en planilla.\",\"action\":\"Conservar un gesto no teatral.\"}],\"VIS-D03.01\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"headline\",\"emphasis\",\"body\",\"action\"],\"source_refs\":[\"canvas\"],\"evidence\":\"Titular 66/76 y énfasis 76/86 dominan el recorrido; apoyo 36 y CTA localizado abajo a la derecha.\",\"action\":\"Mantener lectura superior a inferior.\"}],\"VIS-D03.02\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"body\",\"action\",\"helper\"],\"source_refs\":[\"direction\",\"canvas\"],\"evidence\":\"El plano de lectura derecha comienza en x560, mientras el sujeto está a la izquierda; el borde del mostrador y luz continua conectan ambos.\",\"action\":\"Verificar la transición tonal real sin tarjetas.\"},{\"id\":\"VISUAL_INTEGRATION\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"Faceta explícita requerida por la especialidad para esta publicidad.\",\"trigger\":\"Dirección publicitaria y prevención de patrones genéricos.\",\"evidence_required\":[\"Relaciones de capas y escena descritas.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"body\",\"action\"],\"source_refs\":[\"direction\"],\"evidence\":\"La misma luz y el mostrador conducen desde la figura hasta el copy de la derecha; no se pide una frontera de fondo rígida.\",\"action\":\"Comprobar que el render conserva continuidad.\"},{\"id\":\"RASTER\",\"applicability\":\"DIFERIDA\",\"phase\":\"RENDERED\",\"reason\":\"No existe todavía la pieza materializada.\",\"trigger\":\"Disponibilidad de PNG y recursos oficiales.\",\"evidence_required\":[\"Unidad perceptual y fondo final\"],\"status\":null,\"layer_ids\":[],\"source_refs\":[],\"evidence\":\"\",\"action\":\"\"}],\"VIS-D03.03\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"headline\",\"body\",\"action\"],\"source_refs\":[\"canvas\"],\"evidence\":\"La figura inferior izquierda contrapesa la masa tipográfica superior y el bloque inferior derecho; el ritmo alterna texto, espacio y acción.\",\"action\":\"Mantener respiración entre apoyo y CTA.\"}],\"VIS-D04.01\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"action\"],\"source_refs\":[\"direction\",\"identity\"],\"evidence\":\"El verde de alta intensidad se concentra en el CTA; el canto ambiental es apagado, no una segunda mancha de marca.\",\"action\":\"Medir proporción y croma de la imagen tras render.\"},{\"id\":\"RASTER\",\"applicability\":\"DIFERIDA\",\"phase\":\"RENDERED\",\"reason\":\"No existe todavía la pieza materializada.\",\"trigger\":\"Disponibilidad de PNG y recursos oficiales.\",\"evidence_required\":[\"Saturación cromática raster\"],\"status\":null,\"layer_ids\":[],\"source_refs\":[],\"evidence\":\"\",\"action\":\"\"}],\"VIS-D04.02\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"badge\",\"action\"],\"source_refs\":[\"canvas\"],\"evidence\":\"Un recurso fotográfico y una superficie comercial, sin contenedores repetidos. No hay adornos flotantes.\",\"action\":\"Proteger áreas de lectura de detalles fotográficos.\"},{\"id\":\"RASTER\",\"applicability\":\"DIFERIDA\",\"phase\":\"RENDERED\",\"reason\":\"No existe todavía la pieza materializada.\",\"trigger\":\"Disponibilidad de PNG y recursos oficiales.\",\"evidence_required\":[\"Densidad y detalle raster\"],\"status\":null,\"layer_ids\":[],\"source_refs\":[],\"evidence\":\"\",\"action\":\"\"}],\"VIS-D04.03\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"ADJUST\",\"layer_ids\":[\"body\",\"helper\",\"headline\"],\"source_refs\":[\"medium\"],\"evidence\":\"A 360 px el apoyo proyecta 12 px y la condición 10 px. La condición dispone de 118 px de alto en el lienzo, con hasta tres líneas previstas; la lectura efectiva a escala pequeña es un riesgo real.\",\"action\":\"Aumentar condición a 33–36 px o acreditar lectura a 360 px sin alterar copy; reservar ancho y altura.\"},{\"id\":\"RASTER\",\"applicability\":\"DIFERIDA\",\"phase\":\"RENDERED\",\"reason\":\"No existe todavía la pieza materializada.\",\"trigger\":\"Disponibilidad de PNG y recursos oficiales.\",\"evidence_required\":[\"Lectura a 360 px\"],\"status\":null,\"layer_ids\":[],\"source_refs\":[],\"evidence\":\"\",\"action\":\"\"}],\"VIS-D05.01\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"ADJUST\",\"layer_ids\":[\"body\",\"badge\",\"helper\"],\"source_refs\":[\"brief\",\"canvas\"],\"evidence\":\"El cuerpo de 448×216 admite cuatro líneas a 44 px (176 de 216); la condición admite tres líneas a 38 px (114 de 118), con margen vertical reducido en el peor caso.\",\"action\":\"Dar mayor margen a la condición y medir wrapping con Inter antes de producir.\"}],\"VIS-D05.02\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"headline\",\"emphasis\",\"body\",\"badge\",\"helper\"],\"source_refs\":[\"direction\"],\"evidence\":\"Las escalas 66/76/36/32/30 y pesos separan enunciado, apoyo y condición; no compiten como titulares.\",\"action\":\"Conservar contraste de pesos.\"}],\"VIS-D05.03\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"ADJUST\",\"layer_ids\":[\"scene\",\"body\",\"helper\"],\"source_refs\":[\"direction\"],\"evidence\":\"La zona de lectura se describe clara y suave; el contraste efectivo no existe aún. La condición de 10 px proyectada es débil.\",\"action\":\"Mejorar escala de condición y después verificar contraste real.\"},{\"id\":\"SELECTIVE_FOCUS\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"Faceta explícita requerida por la especialidad para esta publicidad.\",\"trigger\":\"Dirección publicitaria y prevención de patrones genéricos.\",\"evidence_required\":[\"Relaciones de capas y escena descritas.\"],\"status\":\"ADJUST\",\"layer_ids\":[\"scene\",\"body\",\"helper\"],\"source_refs\":[\"direction\"],\"evidence\":\"Las zonas de lectura están planificadas con menor detalle, sin desenfocar manos. La condición sigue pequeña a 360 px.\",\"action\":\"Ampliar condición y validar contraste final.\"},{\"id\":\"RASTER\",\"applicability\":\"DIFERIDA\",\"phase\":\"RENDERED\",\"reason\":\"No existe todavía la pieza materializada.\",\"trigger\":\"Disponibilidad de PNG y recursos oficiales.\",\"evidence_required\":[\"Contraste real y legibilidad\"],\"status\":null,\"layer_ids\":[],\"source_refs\":[],\"evidence\":\"\",\"action\":\"\"}],\"VIS-D06.01\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"badge\",\"action\"],\"source_refs\":[\"medium\"],\"evidence\":\"El único contenedor es la acción; la frase de sueldo es tipografía abierta. La escena es editorial, no interfaz.\",\"action\":\"Conservar tratamiento abierto de secundarios.\"}],\"VIS-D06.02\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"action\"],\"source_refs\":[\"direction\"],\"evidence\":\"La línea constructiva del mostrador conecta planos sin convertirse en gesto flotante; la superficie CTA cumple función comercial.\",\"action\":\"Mantener el acento ambiental subordinado.\"},{\"id\":\"GRAPHIC_NARRATIVE\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"Faceta explícita requerida por la especialidad para esta publicidad.\",\"trigger\":\"Dirección publicitaria y prevención de patrones genéricos.\",\"evidence_required\":[\"Relaciones de capas y escena descritas.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"action\"],\"source_refs\":[\"concept\"],\"evidence\":\"El canto verde apagado pertenece al mobiliario y conduce visualmente; no envuelve al sujeto.\",\"action\":\"Mantener función ambiental y no competir con el CTA.\"},{\"id\":\"ANTI_PATTERN_AI\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"Faceta explícita requerida por la especialidad para esta publicidad.\",\"trigger\":\"Dirección publicitaria y prevención de patrones genéricos.\",\"evidence_required\":[\"Relaciones de capas y escena descritas.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"badge\",\"action\"],\"source_refs\":[\"direction\"],\"evidence\":\"No se añaden rayos, palitos, puntos ni cápsulas repetitivas: el acento es espacial y el badge abierto.\",\"action\":\"Evitar decoraciones generadas fuera de la tesis.\"}],\"VIS-D06.03\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"headline\",\"emphasis\",\"action\"],\"source_refs\":[\"direction\"],\"evidence\":\"Acento principal de escala, comercial de color sólido y gráfico de perspectiva. No tienen el mismo peso.\",\"action\":\"Mantener CTA como único verde intenso.\"}],\"VIS-D07.01\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"headline\",\"body\"],\"source_refs\":[\"concept\",\"direction\"],\"evidence\":\"Tesis de continuidad: el espacio real une gesto, texto y perspectiva. La luz lateral y el fondo suave son compatibles con esa tesis.\",\"action\":\"Verificar correspondencia de planos al render.\"},{\"id\":\"SPATIAL_DEPTH\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"Faceta explícita requerida por la especialidad para esta publicidad.\",\"trigger\":\"Dirección publicitaria y prevención de patrones genéricos.\",\"evidence_required\":[\"Relaciones de capas y escena descritas.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\"],\"source_refs\":[\"direction\"],\"evidence\":\"Foco en manos, rostro y canto, fondo suave; perspectiva del mostrador une planos.\",\"action\":\"Verificar profundidad real sin inventar métricas.\"}],\"VIS-D07.02\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\"],\"source_refs\":[\"brief\",\"direction\"],\"evidence\":\"Taller y pausa cotidiana son una puesta en escena plausible; no se afirma empleador real ni un caso de éxito.\",\"action\":\"Conservar ausencia de marcas y prueba visual de autenticidad.\"},{\"id\":\"RASTER\",\"applicability\":\"DIFERIDA\",\"phase\":\"RENDERED\",\"reason\":\"No existe todavía la pieza materializada.\",\"trigger\":\"Disponibilidad de PNG y recursos oficiales.\",\"evidence_required\":[\"Autenticidad de imagen generada\"],\"status\":null,\"layer_ids\":[],\"source_refs\":[],\"evidence\":\"\",\"action\":\"\"}],\"VIS-D07.03\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"action\"],\"source_refs\":[\"concept\"],\"evidence\":\"Una foto completa y un CTA sólido aportan expresión suficiente sin añadir efectos para llenar espacio.\",\"action\":\"Mantener el criterio contextual.\"}],\"VIS-D08.01\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"logo\",\"action\"],\"source_refs\":[\"identity\"],\"evidence\":\"Logo solicitado como OFFICIAL_LOGO y CTA con roles oficiales; no se redibuja.\",\"action\":\"Verificar bytes, huella y fuentes en la fase de identidad.\"},{\"id\":\"RASTER\",\"applicability\":\"DIFERIDA\",\"phase\":\"RENDERED\",\"reason\":\"No existe todavía la pieza materializada.\",\"trigger\":\"Disponibilidad de PNG y recursos oficiales.\",\"evidence_required\":[\"Bytes oficiales de logo y fuentes\"],\"status\":null,\"layer_ids\":[],\"source_refs\":[],\"evidence\":\"\",\"action\":\"\"}],\"VIS-D08.02\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"action\"],\"source_refs\":[\"identity\",\"direction\"],\"evidence\":\"Marca reconocible por logo y CTA; el color ambiental no intenta sustituir el token oficial.\",\"action\":\"Conservar separación entre color ambiental y comercial.\"}],\"VIS-D08.03\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"logo\",\"action\"],\"source_refs\":[\"identity\",\"brief\"],\"evidence\":\"El encuadre y diagonal son decisiones libres; copy, logo y roles de CTA quedan fijados.\",\"action\":\"No convertir esta composición en plantilla obligatoria.\"}],\"VIS-D09.01\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\"],\"source_refs\":[\"direction\"],\"evidence\":\"El prompt fija coordenadas, foco, luz, material y relación con el texto, en vez de enumerar efectos genéricos.\",\"action\":\"Mantener instrucciones de relación espacial.\"},{\"id\":\"ANTI_PATTERN_AI\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"Faceta explícita requerida por la especialidad para esta publicidad.\",\"trigger\":\"Dirección publicitaria y prevención de patrones genéricos.\",\"evidence_required\":[\"Relaciones de capas y escena descritas.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\"],\"source_refs\":[\"direction\"],\"evidence\":\"La instrucción positiva especifica material, luz, foco y encuadre; no pide una lista de recursos decorativos.\",\"action\":\"Conservar prompt autónomo de escena.\"}],\"VIS-D09.02\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"logo\",\"headline\",\"action\"],\"source_refs\":[\"direction\"],\"evidence\":\"El recurso generado no incluye texto ni marcas; todas las capas tipográficas y logo corresponden al compositor.\",\"action\":\"Preservar división de responsabilidades.\"}],\"VIS-D09.03\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"logo\",\"action\",\"helper\"],\"source_refs\":[\"identity\",\"direction\"],\"evidence\":\"La composición utiliza una imagen y cajas disponibles; CTA FILLED está soportado. La foto, fuentes, logo y medidas finales no están acreditados.\",\"action\":\"No declarar render ni calidad hasta contar con recursos.\"},{\"id\":\"RASTER\",\"applicability\":\"DIFERIDA\",\"phase\":\"RENDERED\",\"reason\":\"No existe todavía la pieza materializada.\",\"trigger\":\"Disponibilidad de PNG y recursos oficiales.\",\"evidence_required\":[\"Materialización y clipping\"],\"status\":null,\"layer_ids\":[],\"source_refs\":[],\"evidence\":\"\",\"action\":\"\"}],\"VIS-D10.01\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"body\",\"action\"],\"source_refs\":[\"concept\",\"exploration\"],\"evidence\":\"La figura y el plano de mostrador crean una relación diagonal y un soporte de lectura derecho, diferente de la columna izquierda y persona derecha anterior. Sigue dependiendo de que el render materialice la unión.\",\"action\":\"Preservar esa relación, no añadir adorno para demostrar novedad.\"},{\"id\":\"ANTI_PATTERN_AI\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"Faceta explícita requerida por la especialidad para esta publicidad.\",\"trigger\":\"Dirección publicitaria y prevención de patrones genéricos.\",\"evidence_required\":[\"Relaciones de capas y escena descritas.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\",\"headline\",\"body\"],\"source_refs\":[\"concept\"],\"evidence\":\"La composición se apoya en relación espacial y acción cotidiana, no en un adorno de marca repetido. No se puede inferir autoría por el estilo.\",\"action\":\"Revisar el resultado visual real antes de juzgar patrones.\"}],\"VIS-D10.02\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"scene\"],\"source_refs\":[\"exploration\"],\"evidence\":\"Se contrasta una escena humana continua con una composición abstracta temporal; las alternativas cambian lenguaje y narrativa, no solo color.\",\"action\":\"Conservar justificación de elección.\"}],\"VIS-D10.03\":[{\"id\":\"PLAN\",\"applicability\":\"APLICA\",\"phase\":\"BLUEPRINT\",\"reason\":\"La decisión afecta la comprensión o materialización del anuncio actual.\",\"trigger\":\"Blueprint de publicidad social SALY 4:5.\",\"evidence_required\":[\"Capas e instrucciones del blueprint indicado.\"],\"status\":\"PASS\",\"layer_ids\":[\"action\",\"scene\"],\"source_refs\":[\"concept\"],\"evidence\":\"El CTA sólido es legítimo por función comercial; la fotografía y la diagonal son pertinentes, no se vetan recursos por categoría.\",\"action\":\"Preservar libertad en otras campañas.\"}]}")}
        cycle=review_blueprint_cycle(artifact,strategy,identity,[],review,specialized=True)
        envelope=bridge["envelope"](packet,cycle,"eebc9ef32bce5bf161965db92a1e893a1fc18ec178787e1c8cf651fc0487ce63")
        self.assertEqual(cycle["payload"]["state"],"RETURN_TO_ART_DIRECTION")
        self.assertEqual(bridge["evaluate_artifact"](packet,envelope,program_sha256=envelope["program_sha256"],attempt=1)["cycle_sha256"],cycle["sha256"])
        blob=canonical(pack(envelope))
        enc=base64.b64encode(blob).decode()
        print("SALY_AUTHORED_BUNDLE_META",len(blob),sha256(blob).hexdigest(),packet["sha256"],cycle["sha256"],flush=True)
        for i in range(0,len(enc),4000):
            print("SALY_AUTHORED_BUNDLE_CHUNK",i//4000,enc[i:i+4000],flush=True)

    def test_native_review_roundtrip_preserves_artifact_and_receipt(self):
        bridge, packet, rows = self.native_review_fixture()
        # Simulate actual Git artifact transport with recursively sorted keys.
        # Verify full sealed cycle, not merely the projected verdict.
        prior = None
        for i, original in enumerate(rows, 1):
            stored = json.loads(json.dumps(original, ensure_ascii=False, sort_keys=True))
            self.assertEqual(stored, original)
            result = bridge["evaluate_artifact"](packet, stored, program_sha256="a"*64,
                                                 attempt=i, prior=prior)
            self.assertEqual(result["cycle_sha256"], original["cycle"]["sha256"])
            self.assertEqual(result["attempt"], i)
            prior = stored

    def test_review_bundle_roundtrip_three_attempts_and_disk(self):
        from tempfile import TemporaryDirectory
        from saly_review_bundle_v1 import pack, unpack, write_bundle, read_bundle, canonical
        bridge, packet, rows = self.native_review_fixture()
        prior = None
        for i, original in enumerate(rows, 1):
            bundle = pack(original)
            restored = unpack(json.loads(canonical(bundle)))
            self.assertEqual(canonical(restored), canonical(original))
            self.assertEqual(bridge["evaluate_artifact"](packet, restored, program_sha256="a"*64,
                                 attempt=i, prior=prior)["cycle_sha256"], original["cycle"]["sha256"])
            self.assertLess(len(canonical(bundle["manifest"])), 24000)
            prior = restored
            print("SALY_REVIEW_BUNDLE_BYTES", i, len(canonical(original)),
                  len(canonical(bundle)), len(canonical(bundle["manifest"])), flush=True)
        with TemporaryDirectory() as directory:
            target = Path(directory) / "bundle"
            manifest = write_bundle(rows[0], target)
            self.assertEqual(read_bundle(target), rows[0])
            self.assertEqual({p.name for p in target.iterdir()},
                             {"manifest.json"} | {x+".json" for x in manifest["domains"]})
            with self.assertRaisesRegex(ValueError, "SALY_BUNDLE_OUTPUT_EXISTS"):
                write_bundle(rows[0], target)
            (target/"extra.json").write_text("{}")
            with self.assertRaisesRegex(ValueError, "SALY_BUNDLE_FILE_COVERAGE"):
                read_bundle(target)

    def test_review_bundle_rejects_schema_hash_missing_and_unused(self):
        from saly_review_bundle_v1 import pack, unpack, digest, validate_structure
        _, _, rows = self.native_review_fixture()
        original = pack(rows[0])
        bad = copy.deepcopy(original); bad["manifest"]["effect_authority"] = True
        with self.assertRaisesRegex(ValueError, "SALY_BUNDLE_SCHEMA"):
            validate_structure(bad)
        bad = copy.deepcopy(original); bad["manifest"]["root"]["program_sha256"] = 42
        with self.assertRaisesRegex(ValueError, "SALY_BUNDLE_SCHEMA"):
            unpack(bad)
        bad = copy.deepcopy(original); del bad["domains"]["evidence"]
        with self.assertRaisesRegex(ValueError, "SALY_BUNDLE_DOMAIN_COVERAGE"):
            unpack(bad)
        bad = copy.deepcopy(original); bad["domains"]["evidence"]["objects"]["0"*64] = {"unused": True}
        with self.assertRaisesRegex(ValueError, "SALY_BUNDLE_DOMAIN_HASH"):
            unpack(bad)
        bad["manifest"]["domains"]["evidence"] = digest(bad["domains"]["evidence"])
        with self.assertRaisesRegex(ValueError, "SALY_BUNDLE_NONCANONICAL_OR_UNUSED"):
            unpack(bad)
        bad = copy.deepcopy(original)
        ref = bad["manifest"]["root"]["cycle"]["$saly_ref"]
        ref["sha256"] = "0"*64
        with self.assertRaisesRegex(ValueError, "SALY_BUNDLE_REF_MISSING"):
            unpack(bad)
        bad = copy.deepcopy(original); bad["manifest"]["original_sha256"] = "0"*64
        with self.assertRaisesRegex(ValueError, "SALY_BUNDLE_ORIGINAL_HASH"):
            unpack(bad)

    def test_native_bridge_decodes_modular_output_and_keeps_original_chain(self):
        from saly_review_bundle_v1 import pack, canonical
        from types import SimpleNamespace
        bridge, packet, rows = self.native_review_fixture()
        receiver = SimpleNamespace(repo="owner/repo", head="a"*40)
        paths = ("scripts/saly_review_bundle_v1.py",
                 "sandbox_runs/saly_v04_final/saly_review_bundle_v1.schema.json")
        task = {"source_sha256": {
            f"github://{receiver.repo}@{receiver.head}/{p}": sha256((ROOT/p).read_bytes()).hexdigest()
            for p in paths}}
        decode = bridge["decode_candidate_output"]
        with patch.dict(decode.__globals__, {"git_bytes":lambda r,p,s: (ROOT/p).read_bytes()}):
            prior = None
            for i, original in enumerate(rows, 1):
                raw = canonical(pack(original))
                restored = decode(receiver, task, raw)
                self.assertEqual(canonical(restored), canonical(original))
                self.assertEqual(bridge["evaluate_artifact"](packet, restored, program_sha256="a"*64,
                    attempt=i, prior=prior)["cycle_sha256"], original["cycle"]["sha256"])
                self.assertEqual(decode(receiver, {}, canonical(original)), original)
                prior = restored
            with self.assertRaisesRegex(ValueError, "SALY_NATIVE_BUNDLE_SOURCE_PIN"):
                decode(receiver, {"source_sha256":{}}, raw)
            with self.assertRaisesRegex(ValueError, "SALY_NATIVE_DUPLICATE_JSON_KEY"):
                decode(receiver, task, b'{"manifest":{},"manifest":{},"domains":{}}')
            bad = pack(rows[0]); bad["manifest"]["original_sha256"]="0"*64
            with self.assertRaisesRegex(ValueError, "SALY_BUNDLE_ORIGINAL_HASH"):
                decode(receiver, task, canonical(bad))

    def test_native_review_linear_three_total(self):
        b,p,rows=self.native_review_fixture()
        prior=None
        for i,row in enumerate(rows,1):
            result=b["evaluate_artifact"](p,row,program_sha256="a"*64,attempt=i,prior=prior)
            self.assertEqual(result["attempt"],i)
            self.assertEqual(result["remaining_attempts"],3-i)
            prior=row
        self.assertEqual(result["state"],"BLUEPRINT_REVIEW_EXHAUSTED")
        with self.assertRaisesRegex(ValueError,"SALY_NATIVE_ATTEMPT_LIMIT"):
            b["evaluate_artifact"](p,rows[-1],program_sha256="a"*64,attempt=4,prior=prior)

    def test_native_review_requires_predecessor_and_no_reset(self):
        b,p,rows=self.native_review_fixture()
        with self.assertRaisesRegex(ValueError,"SALY_NATIVE_PREDECESSOR_REQUIRED"):
            b["evaluate_artifact"](p,rows[1],program_sha256="a"*64,attempt=2)
        with self.assertRaisesRegex(ValueError,"SALY_NATIVE_ATTEMPT_DRIFT"):
            b["evaluate_artifact"](p,rows[0],program_sha256="a"*64,attempt=2,prior=rows[0])

    def test_native_review_rejects_skipped_or_changed_lineage(self):
        b,p,rows=self.native_review_fixture()
        with self.assertRaisesRegex(ValueError,"SALY_NATIVE_HISTORY_DRIFT"):
            b["evaluate_artifact"](p,rows[2],program_sha256="a"*64,attempt=3,prior=rows[0])
        art=self.flexible_cta_artifact("OUTLINE")
        changed=review_blueprint_cycle(art,self.strategy,self.identity,[],self.advertising_response(art,[],defect="ADVERTISING_CTA"),specialized=True)
        wrong=b["envelope"](p,changed,"a"*64)
        with self.assertRaisesRegex(ValueError,"SALY_NATIVE_HISTORY_DRIFT"):
            b["evaluate_artifact"](p,rows[1],program_sha256="a"*64,attempt=2,prior=wrong)

    def test_native_review_pass_cannot_be_followed(self):
        b,p,rows=self.native_review_fixture()
        art=self.flexible_cta_artifact()
        passed=review_blueprint_cycle(art,self.strategy,self.identity,[],self.advertising_response(art,[]),specialized=True)
        prior=b["envelope"](p,passed,"a"*64)
        self.assertEqual(b["evaluate_artifact"](p,prior,program_sha256="a"*64,attempt=1)["state"],"BLUEPRINT_REVIEW_PASS")
        with self.assertRaisesRegex(ValueError,"SALY_NATIVE_PREDECESSOR_TERMINAL"):
            b["evaluate_artifact"](p,rows[1],program_sha256="a"*64,attempt=2,prior=prior)

    def test_native_review_rejects_forgery_and_foreign_program(self):
        b,p,rows=self.native_review_fixture()
        wrong=copy.deepcopy(rows[0]);wrong["cycle"]["payload"]["state"]="BLUEPRINT_REVIEW_PASS"
        wrong["cycle"]=seal(wrong["cycle"]["payload"])
        with self.assertRaisesRegex(ValueError,"SALY_NATIVE_CYCLE_DRIFT"):
            b["evaluate_artifact"](p,wrong,program_sha256="a"*64,attempt=1)
        with self.assertRaisesRegex(ValueError,"SALY_NATIVE_PROGRAM_OR_REQUEST_DRIFT"):
            b["evaluate_artifact"](p,rows[0],program_sha256="b"*64,attempt=1)


    def test_native_review_archive_readback_binds_full_artifact(self):
        b,p,rows=self.native_review_fixture()
        summary=b["evaluate_artifact"](p,rows[0],program_sha256="a"*64,attempt=1)
        candidate={"verified":True,"effect_authority":False,"branch_updated":False,
                   "candidate_sha":"b"*40,"changed_paths":[b["OUTPUT"]],"specialized_review":summary}
        row={"verified_candidate_artifact":candidate,"receipt":{"state":"CONSUMED","candidate_artifact":candidate},
             "specialized_review_artifact":rows[0]}
        def read(*args,**kwargs):
            self.assertTrue(kwargs["include_receipt"])
            return {"receipt":{"history":[row]}}
        result=b["read_previous"](None,{},{"program_sha256":"a"*64},{},read)
        self.assertEqual(result,(candidate,summary,rows[0]))
        row["specialized_review_artifact"]=rows[1]
        with self.assertRaisesRegex(ValueError,"SALY_NATIVE_PREDECESSOR_ARTIFACT_DRIFT"):
            b["read_previous"](None,{},{"program_sha256":"a"*64},{},read)
        row["receipt"]["state"]="BLOCKED"
        with self.assertRaisesRegex(ValueError,"SALY_NATIVE_PREDECESSOR_UNCONSUMED"):
            b["read_previous"](None,{},{"program_sha256":"a"*64},{},read)


    def exclusive_stage_fixture(self):
        api=runpy.run_path(str(ROOT/"sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/program_continuity.py"))
        class Receiver:
            repo="owner/repo"; issue=1; branch="candidate"; pr_number=2
            def __init__(self, run, shared):
                self.run=str(run); self.shared=shared
                self.before_post=None
            def comments(self):
                return copy.deepcopy(self.shared)
            def gh(self, path, *args):
                self.assert_post(args)
                if self.before_post is not None:
                    hook,self.before_post=self.before_post,None
                    hook()
                row={"id":len(self.shared)+1,"user":{"login":"github-actions[bot]"},
                     "body":args[-1].removeprefix("body=")}
                self.shared.append(row)
                return copy.deepcopy(row)
            @staticmethod
            def assert_post(args):
                if args[:3] != ("--method","POST","-f"):
                    raise AssertionError(args)
        identity={"program_sha256":"a"*64}
        spec={"stage_id":"saly_review_1","consumer_mandate_sha256":"b"*64}
        return api,Receiver,identity,spec

    def test_native_exclusive_stage_origin_race(self):
        api,Receiver,identity,spec=self.exclusive_stage_fixture()
        shared=[]; a=Receiver(11,shared); b=Receiver(12,shared)
        def claim(r):
            return api["claim_predecessors"](r,identity,{**spec,"exclusive_stage_run":r.run},[])
        a.before_post=lambda: claim(b)
        with self.assertRaisesRegex(RuntimeError,"PROGRAM_PREDECESSOR_ALREADY_CONSUMED"):
            claim(a)
        self.assertEqual(claim(b)["comment_id"],1)
        with self.assertRaisesRegex(RuntimeError,"PROGRAM_PREDECESSOR_ALREADY_CONSUMED"):
            claim(Receiver(13,shared))
        self.assertEqual(len(shared),2)

    def test_native_exclusive_stage_next_attempt_and_legacy(self):
        api,Receiver,identity,spec=self.exclusive_stage_fixture()
        shared=[]; a=Receiver(11,shared)
        one=api["claim_predecessors"](a,identity,{**spec,"exclusive_stage_run":a.run},[])
        self.assertEqual(api["claim_predecessors"](a,identity,{**spec,"exclusive_stage_run":a.run},[]),one)
        b=Receiver(12,shared)
        predecessor={"exit_comment_id":91,"receipt_sha256":"c"*64,
                     "stage_id":"saly_review_1","local_mandate":{"pr_number":2}}
        two_spec={**spec,"stage_id":"saly_review_2","exclusive_stage_run":b.run}
        two=api["claim_predecessors"](b,identity,two_spec,[predecessor])
        self.assertNotEqual(one["comment_id"],two["comment_id"])
        c=Receiver(13,shared)
        with self.assertRaisesRegex(RuntimeError,"PROGRAM_PREDECESSOR_ALREADY_CONSUMED"):
            api["claim_predecessors"](c,identity,{**two_spec,"exclusive_stage_run":c.run},
                [{**predecessor,"exit_comment_id":92,"local_mandate":{"pr_number":3}}])
        legacy=api["admission_material"](a,identity,spec,[])
        self.assertNotIn("exclusive_stage_key",legacy)
        self.assertEqual(api["_keys"](legacy),[])
        with self.assertRaisesRegex(RuntimeError,"PROGRAM_EXCLUSIVE_STAGE_RUN_INVALID"):
            api["admission_material"](a,identity,{**spec,"exclusive_stage_run":"999"},[])

    def test_native_exclusive_stage_origin_invokes_existing_claim(self):
        api,Receiver,identity,spec=self.exclusive_stage_fixture()
        receiver=Receiver(11,[])
        program={"predecessors":[],"admission_comment_id":None,"_spec":spec,"_identity":identity}
        self.assertIs(api["claim_program_stage"](receiver,program),program)
        self.assertEqual(receiver.shared,[])
        pinned=api["enable_exclusive_stage"](receiver,program)
        # Real publisher; only plan lookup and predecessor verification are
        # substituted here because this fixture has no Git transport.
        fn=api["claim_program_stage"]
        with patch.dict(fn.__globals__,{"load_plan":lambda *a: {},
                                         "verify_predecessors":lambda *a: []}):
            admitted=fn(receiver,pinned)
        self.assertEqual(admitted["admission_comment_id"],1)
        self.assertEqual(len(receiver.shared),1)

    def test_native_blueprint_without_render_dependencies(self):
        import subprocess, sys
        code = """
import sys
sys.path.insert(0, 'scripts')
from saly_creative_blueprint_handoff_v1 import creative_knowledge
knowledge = creative_knowledge()
assert knowledge['sources']
assert 'PIL' not in sys.modules
assert 'playwright' not in sys.modules
assert 'saly_creative_dispatch_v4' not in sys.modules
"""
        subprocess.run([sys.executable, "-S", "-c", code], cwd=ROOT, check=True)


    def test_native_specialized_dependency_pre_admission_proof(self):
        import subprocess
        old="94ef048d94ba57dfc9b3cc0bdf9779c83a64abf7"
        prefix="sandbox/lf_contract_gate_test/"
        path=prefix+"adaptive_harness/native_operational_pg17/runner.py"
        api=runpy.run_path(str(ROOT/path))
        def historical(p):
            return subprocess.check_output(["git","show",old+":"+p],cwd=ROOT,text=True)
        source=historical(path)
        bridge=prefix+"specialist_judges_v1/visual_communication/saly_native_review_bridge_v1.py"
        frames=[
            (path,3534,"run","return _run(receiver,native_dispatch)"),
            (path,3392,"_run",'specialized_prior=saly_review_bridge()["prepare_step"](receiver,steps,parent_steps,program,mandate,read_program_predecessor)'),
            (bridge,190,"prepare_step","packet = source_request(receiver, step, spec)"),
            (bridge,69,"source_request","return request_blueprint(strategy, identity, enriched=True, anti_ai=True,"),
            ("scripts/saly_creative_blueprint_handoff_v1.py",143,"request_blueprint",'payload.update(schema="SALY_ART_BLUEPRINT_REQUEST_V2", instruction=ART_ENRICHED, knowledge=creative_knowledge())'),
            ("scripts/saly_creative_blueprint_handoff_v1.py",102,"creative_knowledge","from saly_creative_cognition_v44 import QUESTIONS, THINKING"),
            ("scripts/saly_creative_cognition_v44.py",9,"<module>","from PIL import Image")]
        log="Traceback (most recent call last):\n"+''.join(
            f'  File "/work/{p}", line {n}, in {fn}\n    {line}\n'
            for p,n,fn,line in frames)+"ModuleNotFoundError: No module named 'PIL'\n"
        check=api["native_specialized_dependency_failure_before_admission"]
        self.assertTrue(check(source,log,historical))
        for bad in (log.replace("line 3392","line 3393"),
                    log.replace("No module named 'PIL'","No module named 'playwright'"),
                    "NATIVE_PG17_ADMISSION_OPEN={}\n"+log,
                    "LF_NATIVE_PROGRAM_STAGE_ADMITTED={}\n"+log):
            self.assertFalse(check(source,bad,historical))
        self.assertFalse(check(source,log,lambda p:historical(p).replace("from PIL import Image","import PIL")))

if __name__=="__main__":
    unittest.main()
