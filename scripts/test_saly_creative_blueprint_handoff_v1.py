"""Structural integration tests. Fixture responses are not creative or semantic approval."""
import copy
import json
import os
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

    def test_v049_advertising_direction_end_to_end(self):
        from cta_treatment import appearance
        _, response = self.enriched_fixture()
        raw = (ROOT / "sandbox_runs/saly_v04_final/saly_design_tokens_v049.w3c.json").read_bytes()
        identity = identity_context(raw, sha256(raw).hexdigest())
        direction = identity["art_direction"]
        self.assertEqual(len(set(identity["colors"].values())), 17)
        self.assertNotIn("coral", identity["colors"])
        self.assertEqual(identity["colors"]["lime"], "#B8F227")
        self.assertEqual(identity["colors"]["ink"], "#0F1E2E")
        # Campaign data must be present before the strategist can approve its response.
        request = strategy_packet(self.strategy["brief"], [1080,1350], art_direction=direction)
        result = copy.deepcopy(self.strategy["strategy"])
        result["request_sha256"] = request["sha256"]
        strategy = accept_strategy(request, result)
        self.assertEqual(strategy["art_direction"], direction)
        with self.assertRaisesRegex(ValueError, "ART_DIRECTION_BINDING_DRIFT"):
            request_blueprint(self.strategy, identity, enriched=True, anti_ai=True, advertising=True)
        self.identity, self.strategy = identity, strategy
        packet = request_blueprint(strategy, identity, enriched=True, anti_ai=True,
                                   advertising=True, flexible_cta=True)
        self.assertEqual(packet["payload"]["identity"]["art_direction"], direction)
        response["request_sha256"] = packet["sha256"]
        response["backdrop_role"] = "brand"
        action = next(layer for layer in response["layers"] if layer["kind"] == "cta")
        action["cta_treatment"] = {"mode":"ACCENT_FILLED","radius_px":35,"padding_x_px":10,"stroke_px":0}
        action["color_roles"] = ["lime","ink"]
        artifact = accept_blueprint(packet, response, strategy, identity)
        resource = artifact["payload"]["native_resource_requests"][0]["payload"]
        self.assertEqual(resource["art_direction"], direction)
        self.assertIn(direction["direction"]["composition"], resource["prompt"])
        cycle = review_blueprint_cycle(artifact, strategy, identity, [],
            self.advertising_response(artifact, []), specialized=True)
        self.assertEqual(cycle["payload"]["state"], "BLUEPRINT_REVIEW_PASS")
        self.assertEqual(cycle["payload"]["review_request"]["payload"]["identity"]["art_direction"], direction)
        bound = bind_reviewed_identity(artifact, strategy, identity, cycle)
        self.assertEqual(bound["payload"]["identity_source"]["art_direction"], direction)
        self.assertEqual(verify_reviewed_render_binding(bound), bound)
        colors = bound["payload"]["bindings"][-1]["colors"]
        self.assertEqual(colors, {"lime":"#B8F227","ink":"#0F1E2E"})
        _, foreground, style = appearance(action["cta_treatment"], action["box"], action["text_layout"],
                                          colors, identity["colors"], allow_accent=True)
        self.assertEqual(foreground, "#0F1E2E")
        self.assertEqual(style["background"], "rgb(184, 242, 39)")
        with self.assertRaisesRegex(ValueError, "CTA_TREATMENT_MODE"):
            appearance(action["cta_treatment"], action["box"], action["text_layout"], colors, identity["colors"])
        self.assertFalse(bound["payload"]["effect_authority"])

    def test_v049_predecessor_remains_compatible(self):
        from supabase_manifest_resolver import palette
        manifest = json.loads(self.raw)
        original = palette({"manifest": manifest})
        self.assertIn("coral", original)
        self.assertNotIn("art_direction", self.identity)
        candidate = json.loads((ROOT / "sandbox_runs/saly_v04_final/saly_design_tokens_v049.w3c.json").read_bytes())
        self.assertEqual(palette({"manifest": candidate}), original)
        self.assertEqual(candidate["color"], manifest["color"])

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

    def test_explicit_art_selection_checkpoint_v2(self):
        from saly_creative_blueprint_handoff_v1 import (request_art_exploration,accept_art_exploration,
            request_art_selection,accept_art_selection,verify_art_concept)
        from types import SimpleNamespace
        source="sandbox_runs/saly_v04_final/social_blueprint_staged_creation_probe_v2.json"
        identity="sandbox_runs/saly_v04_final/saly_design_tokens_v048.w3c.json"
        fresh=json.loads((ROOT/source).read_bytes())
        resolved_identity=identity_context(self.raw,self.sha,logo_asset=fresh["logo_asset"])
        bad_asset=copy.deepcopy(fresh["logo_asset"]);bad_asset["sha256"]="0"*64
        with self.assertRaisesRegex(ValueError,"BLUEPRINT_LOGO_LOCATOR_HASH"): identity_context(self.raw,self.sha,logo_asset=bad_asset)
        sr=strategy_packet(fresh["brief"],[1080,1350])
        strategy=accept_strategy(sr,{**fresh["strategy_response_unbound"],"request_sha256":sr["sha256"]})
        er=request_art_exploration(strategy,resolved_identity)
        raw={**fresh["exploration_response_unbound"],"request_sha256":er["sha256"]}
        exploration=accept_art_exploration(er,raw)
        self.assertIsNone(exploration["payload"]["selected"])
        self.assertFalse(exploration["payload"]["layers_generated"])
        bad=copy.deepcopy(raw);bad["selected"]="Anticipado"
        with self.assertRaisesRegex(ValueError,"ART_EXPLORATION_RESPONSE_FIELDS"): accept_art_exploration(er,bad)
        with self.assertRaisesRegex(ValueError,"ART_EXPLORATION_REQUIRED"): request_art_selection(strategy,resolved_identity,None)
        # An exploration receipt cannot be passed off as a concept decision.
        with self.assertRaises(ValueError): request_blueprint(strategy,resolved_identity,enriched=True,concept_decision=exploration)
        request=request_art_selection(strategy,resolved_identity,exploration)
        res={**fresh["selection_response_unbound"],"request_sha256":request["sha256"]}
        bad=copy.deepcopy(res);del bad["comparison"]["message_fit"]
        with self.assertRaisesRegex(ValueError,"ART_SELECTION_COMPARISON_COVERAGE"): accept_art_selection(request,bad)
        bad=copy.deepcopy(res);bad["comparison"]["message_fit"]["preferred"]="Otra"
        with self.assertRaisesRegex(ValueError,"ART_SELECTION_COMPARISON_INVALID"): accept_art_selection(request,bad)
        bad=copy.deepcopy(res);bad["territories"]=raw["territories"]
        with self.assertRaisesRegex(ValueError,"ART_SELECTION_RESPONSE_FIELDS"): accept_art_selection(request,bad)
        bad=copy.deepcopy(res);bad["selected"]="Otra"
        with self.assertRaisesRegex(ValueError,"ART_CONCEPT_SELECTION"): accept_art_selection(request,bad)
        bad=copy.deepcopy(res);bad["request_sha256"]="0"*64
        with self.assertRaisesRegex(ValueError,"ART_SELECTION_BINDING"): accept_art_selection(request,bad)
        decision=accept_art_selection(request,res)
        self.assertEqual(verify_art_concept(decision,strategy,resolved_identity),decision)
        self.assertEqual(decision["payload"]["selected_concept"]["name"],res["selected"])
        self.assertFalse(decision["payload"]["layers_generated"])
        blueprint=request_blueprint(strategy,resolved_identity,enriched=True,anti_ai=True,advertising=True,flexible_cta=True,concept_decision=decision)
        bridge=runpy.run_path(str(ROOT/"sandbox/lf_contract_gate_test/specialist_judges_v1/visual_communication/saly_native_review_bridge_v1.py"))
        receiver=SimpleNamespace(repo="owner/repo",head="a"*40)
        task={"source_sha256":{f"github://{receiver.repo}@{receiver.head}/{p}":sha256((ROOT/p).read_bytes()).hexdigest() for p in (source,identity)}}
        fn=bridge["source_request"]
        with patch.dict(fn.__globals__,{"git_bytes":lambda r,p,s:(ROOT/p).read_bytes()}):
            self.assertEqual(blueprint,fn(receiver,task,{"request_path":source,"identity_path":identity}))
        # Reprocess the actual authored candidate, not the generic geometry fixture.
        authored={**fresh["art_response_unbound"],"request_sha256":blueprint["sha256"]}
        accepted=accept_blueprint(blueprint,authored,strategy,resolved_identity)
        # Full producer readback. This is not a semantic judge and does not render.
        from saly_creative_contract_v4 import canonical
        p=accepted["payload"]
        plan=p["plan"]; bp=plan["blueprint"]
        layers=authored["layers"]
        names=[l["id"] for l in layers]
        projection={
            "author_response_exact": p["art_response"]==authored,
            "request_exact": p["effective_request"]==blueprint,
            "decision_exact": p["effective_request"]["payload"]["concept_decision"]==decision,
            "strategy_exact": p["strategy"]==strategy,
            "identity_exact": p["identity"]==resolved_identity,
            "six_dimensions_exact": len(plan["direction"])==6 and all(
                plan["direction"][k]["instruction"]==authored["direction"][k] and
                plan["direction"][k]["rationale"]==authored["artistic_vision"]["dimension_rationale"][k]
                for k in authored["direction"]),
            "layers_exact": bp["layer_specs"]==layers and bp["design_lock"]["LOCK"]["layer_specs"]==layers,
            "component_order_exact": [c["name"] for c in plan["components"]]==names,
            "region_projection_exact": [(c["name"],c["box"],c["owner"]) for c in bp["composition_layout"]["regions"]]==
                [(l["id"],l["box"],"NATIVE" if l["kind"]=="generated" else "COMPOSITOR") for l in layers],
            "literal_copy_exact": all(c["copy"]==[strategy["brief"][k] for k in l["copy_keys"]] for c,l in zip(plan["components"],layers)),
            "resource_per_layer": [x["layer"] for x in p["resource_requirements"]]==names,
            "logo_locator_exact": next(x["locator"] for x in p["resource_requirements"] if x["need"]=="LOGO_BYTES")==resolved_identity["logo_locator"],
            "native_prompt_exact": all(q["payload"]["prompt"]==l["resource"] and q["payload"]["placement_instruction"]==l["instruction"] and q["payload"]["box"]==l["box"]
                for q,l in zip(p["native_resource_requests"],[l for l in layers if l["kind"]=="generated"])),
            "vision_exact": p["artistic_vision"]==authored["artistic_vision"],
            "sealed_json_roundtrip": json.loads(canonical(accepted))==accepted,
            "pinned_source_replay": accept_blueprint(blueprint,json.loads(canonical(authored)),strategy,resolved_identity)==accepted,
            "no_render_or_effect": not p["render_executed"] and not p["effect_authority"] and not p["preflight"]["image_generation_allowed"],
            "separate_orders": bp["stack_order"]==names and bp["reading_order"]==authored["reading_order"] and bp["stack_order"]!=bp["reading_order"],
            "direction_links_exact": bp["direction_bindings"]==authored["direction_bindings"] and p["producer_projection"]["direction_bindings"]==authored["direction_bindings"],
        }
        self.assertTrue(all(projection.values()),projection)
        observations={}
        def probe(name,change):
            bad=copy.deepcopy(authored);change(bad)
            try:
                result=accept_blueprint(blueprint,bad,strategy,resolved_identity)
                observations[name]={"outcome":"ACCEPTED_BY_CURRENT_CONSTRUCTOR","state":result["payload"]["state"]}
            except ValueError as exc:
                observations[name]={"outcome":"REJECTED","code":str(exc)}
        def overlap(o):
            head=next(l for l in o["layers"] if l["id"]=="headline"); emph=next(l for l in o["layers"] if l["id"]=="emphasis")
            emph["box"]=head["box"][:]; emph["text_layout"]=copy.deepcopy(head["text_layout"])
        def cover(o):
            scene=next(l for l in o["layers"] if l["kind"]=="generated");o["layers"].remove(scene);o["layers"].append(scene)
        def prompt_loss(o):
            next(l for l in o["layers"] if l["kind"]=="generated")["resource"]="Fotografía de una persona."
        def direction_repeat(o):
            o["direction"]={k:"Una composición editorial con luz natural." for k in o["direction"]}
        def copy_loss(o):
            o["layers"]=[l for l in o["layers"] if l["id"]!="helper"]
        def logo_wrong(o):
            next(l for l in o["layers"] if l["kind"]=="logo")["resource"]="LOGO_RECREADO"
        def selected_wrong(o):
            o["concept"]="Un concepto diferente al elegido."
        for key,change in (("overlapping_headlines",overlap),("full_scene_after_foreground",cover),
            ("native_prompt_loses_specificity",prompt_loss),("repeated_direction",direction_repeat),
            ("missing_copy",copy_loss),("wrong_logo",logo_wrong),("wrong_selected_concept",selected_wrong)):
            probe(key,change)
        expected_codes={"overlapping_headlines":"ART_TEXT_BOX_COLLISION",
            "full_scene_after_foreground":"ART_FULL_SCENE_OCCLUDES_LOCKED_CONTENT",
            "native_prompt_loses_specificity":"ART_DIRECTION_BINDING_EVIDENCE:scene",
            "repeated_direction":"ART_DIRECTION_INSTRUCTIONS_REPEATED",
            "missing_copy":"BLUEPRINT_COPY_COVERAGE","wrong_logo":"BLUEPRINT_LOGO_ROLE",
            "wrong_selected_concept":"ART_CONCEPT_BLUEPRINT_DRIFT"}
        for key,code in expected_codes.items():
            self.assertEqual(observations[key],{"outcome":"REJECTED","code":code},key)
        bad=copy.deepcopy(authored);bad["reading_order"]=bad["reading_order"][:-1]
        with self.assertRaisesRegex(ValueError,"ART_READING_ORDER_COVERAGE"): accept_blueprint(blueprint,bad,strategy,resolved_identity)
        bad=copy.deepcopy(authored);del bad["direction_bindings"]["background"]
        with self.assertRaisesRegex(ValueError,"ART_DIRECTION_BINDINGS_COVERAGE"): accept_blueprint(blueprint,bad,strategy,resolved_identity)
        try:
            replay=accept_blueprint(json.loads(canonical(blueprint)),json.loads(canonical(authored)),
                json.loads(canonical(strategy)),json.loads(canonical(resolved_identity)))
            observations["full_serialized_input_replay"]={"outcome":"EXACT" if replay==accepted else "DRIFT",
                "original_sha256":accepted["sha256"],"replay_sha256":replay["sha256"]}
        except ValueError as exc:
            observations["full_serialized_input_replay"]={"outcome":"REJECTED","code":str(exc)}
        self.assertEqual(observations["full_serialized_input_replay"]["outcome"],"EXACT",observations["full_serialized_input_replay"])
        print("SALY_PRODUCER_FULL_JSON_AUDIT "+json.dumps({"blueprint_sha256":accepted["sha256"],
            "projection_checks":projection,"layer_count":len(layers),"dimensions":list(authored["direction"]),
            "observations":observations,"semantic_judge_executed":False,"render_executed":False},ensure_ascii=False),flush=True)
        bp=accepted["payload"]["plan"]["blueprint"]
        self.assertEqual(bp["art"],decision["payload"]["selected_concept"]["concept"])
        self.assertEqual(bp["layer_specs"],authored["layers"])
        logo=next(x for x in accepted["payload"]["resource_requirements"] if x["need"]=="LOGO_BYTES")
        self.assertEqual(logo["locator"]["file_id"],fresh["logo_asset"]["file_id"])
        self.assertEqual(logo["locator"]["sha256"],resolved_identity["logo_sha256"])
        self.assertFalse(logo["locator"]["bytes_verified"])
        self.assertEqual(logo["locator"],blueprint["payload"]["identity"]["logo_locator"])
        print("SALY_LOGO_LOCATOR_TRACE "+json.dumps({"layer":logo["layer"],"locator":logo["locator"],"render_executed":False},ensure_ascii=False),flush=True)
        self.assertEqual(len(accepted["payload"]["native_resource_requests"]),1)
        self.assertFalse(accepted["payload"]["render_executed"])
        self.assertFalse(accepted["payload"]["preflight"]["image_generation_allowed"])
        self.assertEqual(accepted["payload"]["preflight"]["status"],"STRUCTURAL_PASS_SEMANTIC_PENDING")
        print("SALY_ART_BLUEPRINT_V2_TRACE "+json.dumps({"decision_sha256":decision["sha256"],"blueprint_request_sha256":blueprint["sha256"],"blueprint_sha256":accepted["sha256"],"concept":bp["art"],"direction":authored["direction"],"layers":[{"id":x["id"],"kind":x["kind"],"box":x["box"],"copy_keys":x["copy_keys"]} for x in bp["layer_specs"]],"native_resources":len(accepted["payload"]["native_resource_requests"]),"preflight":accepted["payload"]["preflight"]["status"],"render_executed":False,"effect_authority":False},ensure_ascii=False),flush=True)
        print("SALY_ART_SELECTION_V2_TRACE "+json.dumps({"exploration_sha256":exploration["sha256"],"selection_request_sha256":request["sha256"],"decision_sha256":decision["sha256"],"selected":res["selected"],"comparison":{k:v["preferred"] for k,v in res["comparison"].items()},"rejected":list(res["rejection_reasons"]),"layers_generated":False,"blueprint_request_sha256":blueprint["sha256"],"effect_authority":False},ensure_ascii=False),flush=True)

    def test_staged_concept_native_source_and_single_blueprint_binding(self):
        from saly_creative_blueprint_handoff_v1 import request_art_concept, accept_art_concept
        from types import SimpleNamespace
        source="sandbox_runs/saly_v04_final/social_blueprint_staged_creation_probe_v1.json"
        identity="sandbox_runs/saly_v04_final/saly_design_tokens_v048.w3c.json"
        fresh=json.loads((ROOT/source).read_bytes())
        sr=strategy_packet(fresh["brief"],[1080,1350])
        strategy=accept_strategy(sr,{**fresh["strategy_response_unbound"],"request_sha256":sr["sha256"]})
        cr=request_art_concept(strategy,self.identity)
        response={**fresh["concept_response_unbound"],"request_sha256":cr["sha256"]}
        decision=accept_art_concept(cr,response)
        self.assertFalse(decision["payload"]["layers_generated"])
        self.assertNotIn("layers",decision["payload"]["response"])
        bad=copy.deepcopy(response)
        for k,v in bad["territories"][0].items():
            if k!="name": bad["territories"][1][k]=v
        with self.assertRaisesRegex(ValueError,"ART_CONCEPT_INSUFFICIENT_DISTINCTION"): accept_art_concept(cr,bad)
        bad=copy.deepcopy(response);bad["rejection_reasons"]={}
        with self.assertRaisesRegex(ValueError,"ART_CONCEPT_COMPARISON_REQUIRED"): accept_art_concept(cr,bad)
        bad=copy.deepcopy(response);bad["selected"]="Otra"
        with self.assertRaisesRegex(ValueError,"ART_CONCEPT_SELECTION"): accept_art_concept(cr,bad)
        bad=copy.deepcopy(response);bad["layers"]=[]
        with self.assertRaisesRegex(ValueError,"ART_CONCEPT_RESPONSE_FIELDS"): accept_art_concept(cr,bad)
        req=request_blueprint(strategy,self.identity,enriched=True,anti_ai=True,advertising=True,flexible_cta=True,concept_decision=decision)
        bridge=runpy.run_path(str(ROOT/"sandbox/lf_contract_gate_test/specialist_judges_v1/visual_communication/saly_native_review_bridge_v1.py"))
        receiver=SimpleNamespace(repo="owner/repo",head="a"*40)
        task={"source_sha256":{f"github://{receiver.repo}@{receiver.head}/{p}":sha256((ROOT/p).read_bytes()).hexdigest() for p in (source,identity)}}
        fn=bridge["source_request"]
        with patch.dict(fn.__globals__,{"git_bytes":lambda r,p,s:(ROOT/p).read_bytes()}):
            self.assertEqual(req,fn(receiver,task,{"request_path":source,"identity_path":identity}))
        _,art=self.enriched_fixture()
        art["request_sha256"]=req["sha256"]
        art["concept"]=decision["payload"]["selected_concept"]["concept"]
        art["exploration"]=[x["name"] for x in response["territories"]]
        art["artistic_vision"]["territories"]=[{k:x[k] for k in ("name","approach","benefit","risk","counterfactual")} for x in response["territories"]]
        art["artistic_vision"]["selected"]=response["selected"]
        for layer in art["layers"]:
            if layer["kind"]=="cta": layer["cta_treatment"]={"mode":"FILLED","radius_px":8,"padding_x_px":12,"stroke_px":0}
        accepted=accept_blueprint(req,art,strategy,self.identity)
        self.assertEqual(accepted["payload"]["art_response"]["concept"],art["concept"])
        self.assertEqual(len(accepted["payload"]["native_resource_requests"]),1)
        bad=copy.deepcopy(art);bad["concept"]=response["territories"][1]["concept"]
        with self.assertRaisesRegex(ValueError,"ART_CONCEPT_BLUEPRINT_DRIFT"): accept_blueprint(req,bad,strategy,self.identity)
        bad=copy.deepcopy(art);bad["artistic_vision"]["dimension_rationale"]={k:"Misma justificación" for k in req["payload"]["direction_fields"]}
        with self.assertRaisesRegex(ValueError,"ART_CONCEPT_DIMENSION_RATIONALE_REPEATED"): accept_blueprint(req,bad,strategy,self.identity)
        pending=review_blueprint_cycle(accepted,strategy,self.identity,[],specialized=True)
        self.assertEqual(pending["payload"]["attempt"],1)
        print("SALY_STAGED_CONCEPT_TRACE "+json.dumps({"brief":strategy["brief"]["headline"],"concept_request_sha256":cr["sha256"],"concept_decision_sha256":decision["sha256"],"selected":response["selected"],"rejected":list(response["rejection_reasons"]),"layers_before_selection":0,"blueprint_request_sha256":req["sha256"],"blueprint_sha256":accepted["sha256"],"native_resources":len(accepted["payload"]["native_resource_requests"]),"effect_authority":False},ensure_ascii=False),flush=True)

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

    def test_skills_accountable_creation_v3_from_scratch(self):
        from saly_creative_contract_v4 import canonical
        from saly_creative_blueprint_handoff_v1 import (request_art_exploration,accept_art_exploration,
            request_art_selection,accept_art_selection,verify_art_concept)
        from types import SimpleNamespace
        source="sandbox_runs/saly_v04_final/social_blueprint_skills_creation_probe_v3.json"
        identity="sandbox_runs/saly_v04_final/saly_design_tokens_v048.w3c.json"
        fresh=json.loads((ROOT/source).read_bytes())
        self.assertEqual(fresh["schema_version"],"SALY_SKILLS_CREATION_PROBE_V3")
        idn=identity_context(self.raw,self.sha,logo_asset=fresh["logo_asset"])
        sr=strategy_packet(fresh["brief"],[1080,1350])
        strategy=accept_strategy(sr,{**fresh["strategy_response_unbound"],"request_sha256":sr["sha256"]})
        # Opt-in: the legacy exploration packet is untouched and differs from V3.
        legacy=request_art_exploration(strategy,idn)
        er=request_art_exploration(strategy,idn,skills=True)
        self.assertEqual(legacy["payload"]["schema"],"SALY_ART_EXPLORATION_REQUEST_V1")
        self.assertNotIn("atlas_dimensions",legacy["payload"])
        self.assertEqual(er["payload"]["schema"],"SALY_ART_EXPLORATION_REQUEST_V3")
        self.assertEqual(len(er["payload"]["atlas_dimensions"]),20)
        for k in ("knowledge","anti_pattern_ai","advertising_direction"): self.assertIn(k,er["payload"])
        raw={**fresh["exploration_response_unbound"],"request_sha256":er["sha256"]}
        def reject(code,fn,obj,change):
            bad=copy.deepcopy(obj);change(bad)
            with self.assertRaisesRegex(ValueError,code): fn(bad)
        ex=lambda r:accept_art_exploration(er,r)
        reject("SKILL_KNOWLEDGE_BASIS_COVERAGE",ex,raw,lambda b:b["territories"][0]["knowledge_basis"].pop("SALY_APPLICABILITY"))
        reject("SKILL_KNOWLEDGE_BASIS_STATUS",ex,raw,lambda b:b["territories"][0]["knowledge_basis"].update(SALY_ATLAS="Uso general."))
        reject("SKILL_ATLAS_DIMENSIONS_INVALID",ex,raw,lambda b:b["territories"][0]["atlas_dimensions"].remove("V04"))
        reject("SKILL_ATLAS_BASIS_INCONSISTENT",ex,raw,lambda b:b["territories"][1]["knowledge_basis"].update(SALY_ATLAS="NO APLICA: no se usó."))
        reject("SKILL_ADVERTISING_BASIS_COVERAGE",ex,raw,lambda b:b["territories"][0]["advertising_basis"].pop("ADVERTISING_CTA"))
        def copied(b):
            for k in ("knowledge_basis","advertising_basis"): b["territories"][1][k]=copy.deepcopy(b["territories"][0][k])
        reject("SKILL_TERRITORY_BASIS_COPIED",ex,raw,copied)
        exploration=ex(raw)
        selection=request_art_selection(strategy,idn,exploration)
        self.assertEqual(selection["payload"]["schema"],"SALY_ART_SELECTION_REQUEST_V3")
        res={**fresh["selection_response_unbound"],"request_sha256":selection["sha256"]}
        sel=lambda r:accept_art_selection(selection,r)
        reject("ART_SELECTION_RESPONSE_FIELDS",sel,res,lambda b:b.pop("anti_pattern_check"))
        reject("SKILL_ANTI_PATTERN_CHECK_INVALID",sel,res,lambda b:b["anti_pattern_check"][0].update(signal_id="VIDEO-99"))
        reject("SKILL_ANTI_PATTERN_CHECK_DUPLICATE",sel,res,lambda b:b["anti_pattern_check"].append(copy.deepcopy(b["anti_pattern_check"][0])))
        decision=sel(res)
        self.assertEqual(decision["payload"]["decision_version"],"V3")
        self.assertEqual(verify_art_concept(decision,strategy,idn),decision)
        with self.assertRaisesRegex(ValueError,"SKILL_ACCOUNTING_REQUIRES_GUIDES"):
            request_blueprint(strategy,idn,enriched=True,concept_decision=decision)
        packet=request_blueprint(strategy,idn,enriched=True,anti_ai=True,advertising=True,flexible_cta=True,concept_decision=decision)
        self.assertIn("skill_accounting_contract",packet["payload"])
        bridge=runpy.run_path(str(ROOT/"sandbox/lf_contract_gate_test/specialist_judges_v1/visual_communication/saly_native_review_bridge_v1.py"))
        receiver=SimpleNamespace(repo="owner/repo",head="a"*40)
        task={"source_sha256":{f"github://{receiver.repo}@{receiver.head}/{p}":sha256((ROOT/p).read_bytes()).hexdigest() for p in (source,identity)}}
        fn=bridge["source_request"]
        with patch.dict(fn.__globals__,{"git_bytes":lambda r,p,s:(ROOT/p).read_bytes()}):
            self.assertEqual(packet,fn(receiver,task,{"request_path":source,"identity_path":identity}))
        authored={**fresh["art_response_unbound"],"request_sha256":packet["sha256"]}
        bp=lambda r:accept_blueprint(packet,r,strategy,idn)
        reject("SKILL_SOURCE_USE_COVERAGE",bp,authored,lambda b:b["artistic_vision"].update(source_use={"FACTORY_COGNITION":"APLICA: uso general."}))
        reject("SKILL_SOURCE_USE_DIVERGES_FROM_CONCEPT",bp,authored,lambda b:b["artistic_vision"]["source_use"].update(FACTORY_ART_METHOD="NO APLICA: al final no se comparó nada."))
        reject("SKILL_ATLAS_APPLICATION_COVERAGE",bp,authored,lambda b:b["atlas_application"].pop("V20"))
        reject("SKILL_ATLAS_PERTINENT_SKIPPED",bp,authored,lambda b:b["atlas_application"].update(V13={"status":"NO_APLICA","decision":"Sin personas en la escena.","layers":[]}))
        reject("SKILL_ATLAS_APPLICATION_INVALID:V08",bp,authored,lambda b:b["atlas_application"]["V08"].update(layers=["inexistente"]))
        reject("SKILL_ATLAS_APPLICATION_REPEATED",bp,authored,lambda b:b["atlas_application"]["V09"].update(decision=b["atlas_application"]["V06"]["decision"]))
        reject("SKILL_ADVERTISING_CTA_UNBOUND",bp,authored,lambda b:b["advertising_facets"]["ADVERTISING_CTA"].update(layers=["badge"]))
        reject("SKILL_ANTI_PATTERN_REVIEW_COVERAGE",bp,authored,lambda b:b.update(anti_pattern_review=[r for r in b["anti_pattern_review"] if r["signal_id"]!="VIDEO-17"]))
        def partial_cover(b):
            s=next(l for l in b["layers"] if l["kind"]=="generated");s["box"]=[0,0,1080,1349]
            b["layers"].remove(s);b["layers"].append(s)
        reject("ART_GENERATED_OCCLUDES_LOCKED_CONTENT:scene",bp,authored,partial_cover)
        def text_over_text(b):
            h=next(l for l in b["layers"] if l["id"]=="headline");e=next(l for l in b["layers"] if l["id"]=="emphasis")
            e["box"]=[h["box"][0]+4,h["box"][1]+40,h["box"][2]-8,e["box"][3]]
        reject("ART_LOCKED_BOX_OVERLAP:headline/emphasis",bp,authored,text_over_text)
        reject("ART_TEXT_BELOW_LEGIBILITY_FLOOR:helper",bp,authored,lambda b:next(l for l in b["layers"] if l["id"]=="helper")["text_layout"].update(size_px=12,line_height_px=12))
        def collage(b):
            s=next(l for l in b["layers"] if l["kind"]=="generated")
            s["resource"]=" ".join(x["layer_excerpt"] for v in b["direction_bindings"].values() for x in v if x["layer"]==s["id"])+". Fotografía de stock."
        reject("ART_RESOURCE_PROMPT_NOT_AUTONOMOUS:scene",bp,authored,collage)
        accepted=bp(authored)
        p=accepted["payload"]
        self.assertEqual(p["state"],"BLUEPRINT_STRUCTURAL_PASS_SEMANTIC_PENDING")
        self.assertEqual(p["skill_accounting"]["source_status"],{k:"APLICA" for k in p["skill_accounting"]["source_status"]})
        self.assertEqual(len(p["skill_accounting"]["atlas_applied"])+len(p["skill_accounting"]["atlas_not_applied"]),20)
        self.assertEqual(len(p["admitted_sources"]),6)
        self.assertEqual(accept_blueprint(packet,json.loads(canonical(authored)),strategy,idn),accepted)
        self.assertFalse(p["render_executed"] or p["effect_authority"] or p["preflight"]["image_generation_allowed"])
        # Handoff to the preventive judge: the review request is ready, no verdict is invented.
        pending=review_blueprint_cycle(accepted,strategy,idn,[],specialized=True)
        self.assertEqual(pending["payload"]["attempt"],1)
        print("SALY_SKILLS_V3_TRACE "+json.dumps({"exploration_sha256":exploration["sha256"],"decision_sha256":decision["sha256"],
            "blueprint_request_sha256":packet["sha256"],"blueprint_sha256":accepted["sha256"],"selected":res["selected"],
            "skill_accounting":p["skill_accounting"],"layers":[(l["id"],l["kind"],l["box"]) for l in authored["layers"]],
            "judge_attempt":pending["payload"]["attempt"],"render_executed":False,"effect_authority":False},ensure_ascii=False),flush=True)

    def test_skills_concept_route_reaches_reviewed_render_binding(self):
        # Producer entry for V3: each stage stops with its exact sealed request, then the
        # concept feeds the blueprint, the judge cycle and the identity binding used by the renderer.
        from saly_creative_blueprint_handoff_v1 import skills_concept_route
        fresh=json.loads((ROOT/"sandbox_runs/saly_v04_final/social_blueprint_skills_creation_probe_v3.json").read_bytes())
        idn=identity_context(self.raw,self.sha,logo_asset=fresh["logo_asset"])
        sr=strategy_packet(fresh["brief"],[1080,1350])
        strategy=accept_strategy(sr,{**fresh["strategy_response_unbound"],"request_sha256":sr["sha256"]})
        with self.assertRaisesRegex(ValueError,"SKILLS_ROUTE_EXPLORATION_FIRST"):
            skills_concept_route(strategy,idn,None,{"schema":"x"})
        one=skills_concept_route(strategy,idn)
        self.assertEqual((one["state"],one["request"]["payload"]["schema"]),("AWAITING_EXPLORATION_RESPONSE","SALY_ART_EXPLORATION_REQUEST_V3"))
        ex={**fresh["exploration_response_unbound"],"request_sha256":one["request"]["sha256"]}
        two=skills_concept_route(strategy,idn,ex)
        self.assertEqual((two["state"],two["request"]["payload"]["schema"]),("AWAITING_SELECTION_RESPONSE","SALY_ART_SELECTION_REQUEST_V3"))
        with self.assertRaisesRegex(ValueError,"ART_SELECTION_BINDING"):
            skills_concept_route(strategy,idn,ex,{**fresh["selection_response_unbound"],"request_sha256":"0"*64})
        three=skills_concept_route(strategy,idn,ex,{**fresh["selection_response_unbound"],"request_sha256":two["request"]["sha256"]})
        self.assertEqual(three["state"],"CONCEPT_SELECTED")
        self.assertEqual(three["decision"]["payload"]["decision_version"],"V3")
        packet=request_blueprint(strategy,idn,enriched=True,anti_ai=True,advertising=True,flexible_cta=True,concept_decision=three["decision"])
        art=accept_blueprint(packet,{**fresh["art_response_unbound"],"request_sha256":packet["sha256"]},strategy,idn)
        self.assertIn("skill_accounting",art["payload"])
        with self.assertRaisesRegex(ValueError,"ANTI_AI_REVIEW_CYCLE_REQUIRED"):
            bind_identity_snapshot(art,strategy,idn)
        # Technical judge fixture only (not a native judgment): proves the binding path, not quality.
        self.strategy,self.identity=strategy,idn
        cycle=review_blueprint_cycle(art,strategy,idn,[],self.advertising_response(art,[]),specialized=True)
        self.assertEqual(cycle["payload"]["state"],"BLUEPRINT_REVIEW_PASS")
        bound=bind_reviewed_identity(art,strategy,idn,cycle)
        self.assertEqual(bound["payload"]["state"],"IDENTITY_BOUND_RESOURCES_PENDING")
        self.assertEqual(verify_reviewed_render_binding(bound),bound)
        self.assertEqual([b["layer"] for b in bound["payload"]["bindings"]],[l["id"] for l in fresh["art_response_unbound"]["layers"]])

    def test_objective_chain_order_runs_every_stage_through_harness(self):
        # Harness entry for P5: the order carries only the brief and the logo; native GPT must
        # answer strategy, exploration V3 and selection V3 before the art director and the judge.
        from types import SimpleNamespace
        from saly_creative_blueprint_handoff_v1 import (request_art_exploration,accept_art_exploration,
            request_art_selection,accept_art_selection)
        from saly_review_bundle_v1 import pack, unpack, canonical
        order="sandbox_runs/saly_v04_final/saly_p5_chain_order_v1.json"
        identity_path="sandbox_runs/saly_v04_final/saly_design_tokens_v048.w3c.json"
        v3=json.loads((ROOT/"sandbox_runs/saly_v04_final/social_blueprint_skills_creation_probe_v3.json").read_bytes())
        source=json.loads((ROOT/order).read_bytes())
        self.assertFalse(any(k.endswith("_unbound") for k in source))
        bridge=runpy.run_path(str(ROOT/"sandbox/lf_contract_gate_test/specialist_judges_v1/visual_communication/saly_native_review_bridge_v1.py"))
        receiver=SimpleNamespace(repo="owner/repo",head="a"*40)
        task={"source_sha256":{f"github://{receiver.repo}@{receiver.head}/{p}":sha256((ROOT/p).read_bytes()).hexdigest() for p in (order,identity_path)}}
        fn=bridge["source_request"]
        trace=[]
        with patch.dict(fn.__globals__,{"git_bytes":lambda r,p,s:(ROOT/p).read_bytes()}):
            packet=fn(receiver,task,{"request_path":order,"identity_path":identity_path})
            # The legacy probe route is unchanged.
            legacy=fn(receiver,{"source_sha256":{**task["source_sha256"],
                f"github://{receiver.repo}@{receiver.head}/sandbox_runs/saly_v04_final/social_blueprint_skills_creation_probe_v3.json":
                sha256((ROOT/"sandbox_runs/saly_v04_final/social_blueprint_skills_creation_probe_v3.json").read_bytes()).hexdigest()}},
                {"request_path":"sandbox_runs/saly_v04_final/social_blueprint_skills_creation_probe_v3.json","identity_path":identity_path})
        self.assertEqual(legacy["payload"]["schema"],"SALY_ART_BLUEPRINT_REQUEST_V2")
        p=packet["payload"]
        self.assertEqual(p["schema"],"SALY_OBJECTIVE_CHAIN_REQUEST_V1")
        self.assertEqual(p["stages"],["STRATEGY","ART_EXPLORATION_V3","ART_SELECTION_V3","ART_BLUEPRINT","SPECIALIZED_REVIEW"])
        self.assertEqual(p["strategy_request"],strategy_packet(source["brief"],[1080,1350]))
        idn=p["identity"]
        # Native GPT walks the chain: each answer binds the request produced by the previous stage.
        sr=p["strategy_request"]; trace.append(sr["payload"]["schema"])
        strategy_response={**v3["strategy_response_unbound"],"request_sha256":sr["sha256"]}
        strategy=accept_strategy(sr,strategy_response)
        er=request_art_exploration(strategy,idn,skills=True); trace.append(er["payload"]["schema"])
        exploration_response={**v3["exploration_response_unbound"],"request_sha256":er["sha256"]}
        sel=request_art_selection(strategy,idn,accept_art_exploration(er,exploration_response)); trace.append(sel["payload"]["schema"])
        selection_response={**v3["selection_response_unbound"],"request_sha256":sel["sha256"]}
        chain={"strategy_response":strategy_response,"exploration_response":exploration_response,"selection_response":selection_response}
        blueprint=bridge["chain_blueprint"](packet,chain); trace.append(blueprint["payload"]["schema"])
        self.assertEqual(blueprint["payload"]["concept_decision"]["payload"]["decision_version"],"V3")
        art=accept_blueprint(blueprint,{**v3["art_response_unbound"],"request_sha256":blueprint["sha256"]},strategy,idn)
        self.strategy,self.identity=strategy,idn
        first=review_blueprint_cycle(art,strategy,idn,[],self.advertising_response(art,[],defect="ADVERTISING_CTA"),specialized=True)
        trace.append(first["payload"]["review_request"]["payload"]["schema"])
        history=first["payload"]["history"]
        second=review_blueprint_cycle(art,strategy,idn,history,self.advertising_response(art,history),specialized=True)
        self.assertEqual([first["payload"]["state"],second["payload"]["state"]],["RETURN_TO_ART_DIRECTION","BLUEPRINT_REVIEW_PASS"])
        one=bridge["envelope"](packet,first,"a"*64,chain)
        two=bridge["envelope"](packet,second,"a"*64,chain)
        r1=bridge["evaluate_artifact"](packet,json.loads(json.dumps(one)),program_sha256="a"*64,attempt=1)
        r2=bridge["evaluate_artifact"](packet,json.loads(json.dumps(two)),program_sha256="a"*64,attempt=2,prior=one)
        self.assertEqual((r1["state"],r2["state"]),("RETURN_TO_ART_DIRECTION","BLUEPRINT_REVIEW_PASS"))
        self.assertEqual(r2["request_sha256"],packet["sha256"])
        self.assertEqual(r2["blueprint_request_sha256"],blueprint["sha256"])
        self.assertEqual(r2["chain_stages"],p["stages"])
        # Bundle transport keeps the chain.
        restored=unpack(json.loads(canonical(pack(two))))
        self.assertEqual(restored,two)
        self.assertEqual(bridge["evaluate_artifact"](packet,restored,program_sha256="a"*64,attempt=2,prior=one)["state"],"BLUEPRINT_REVIEW_PASS")
        # No stage may be skipped, reused from a file or answered against another request.
        bad=dict(one); del bad["chain"]
        with self.assertRaises(ValueError): bridge["evaluate_artifact"](packet,bad,program_sha256="a"*64,attempt=1)
        skip={k:v for k,v in chain.items() if k!="exploration_response"}
        with self.assertRaisesRegex(ValueError,"SALY_CHAIN_STAGES_REQUIRED"): bridge["chain_blueprint"](packet,skip)
        wrong=copy.deepcopy(chain); wrong["strategy_response"]["request_sha256"]="0"*64
        with self.assertRaisesRegex(ValueError,"STRATEGY_RESPONSE_BINDING"): bridge["chain_blueprint"](packet,wrong)
        v2=request_art_exploration(strategy,idn)
        wrong=copy.deepcopy(chain); wrong["exploration_response"]["request_sha256"]=v2["sha256"]
        with self.assertRaises(ValueError): bridge["chain_blueprint"](packet,wrong)
        other=copy.deepcopy(chain); other["strategy_response"]["rationale"]+=" Variante."
        drift=bridge["envelope"](packet,second,"a"*64,other)
        with self.assertRaises(ValueError): bridge["evaluate_artifact"](packet,drift,program_sha256="a"*64,attempt=2,prior=one)
        with self.assertRaisesRegex(ValueError,"SALY_CHAIN_ORDER_FIELDS"):
            bridge["chain_request"]({**source,"strategy_response_unbound":{}},sr,idn)
        self.assertEqual(trace,["SALY_CREATIVE_STRATEGY_REQUEST_V1","SALY_ART_EXPLORATION_REQUEST_V3",
            "SALY_ART_SELECTION_REQUEST_V3","SALY_ART_BLUEPRINT_REQUEST_V2",trace[4]])
        # The harness's second attempt reads the first one back through the chain.
        B=bridge
        plan=(ROOT/B["PLAN"]).read_bytes()
        cand={"candidate_sha":"c"*40,"verified":True,"effect_authority":False,"branch_updated":False,
              "changed_paths":[B["OUTPUT"]],"specialized_review":r1}
        def read_predecessor(receiver,program,mandate,pred,include_receipt):
            return {"receipt":{"history":[{"verified_candidate_artifact":cand,
                "receipt":{"candidate_artifact":cand,"state":"CONSUMED"},"specialized_review_artifact":one}]}}
        step={"specialized_review":{"schema":B["SCHEMA"],"request_path":order,"identity_path":identity_path},
              "kind":"BUILD_CANDIDATE","allowed_paths":[B["OUTPUT"]],"criteria":[B["ACCEPTANCE"]],
              "source_paths":[B["PLAN"],B["BRIDGE"],order,identity_path,"scripts/saly_creative_blueprint_handoff_v1.py"],
              "source_sha256":task["source_sha256"]}
        program={"plan_path":B["PLAN"],"stage_id":"saly_review_2","closes_stage":True,"plan_sha256":sha256(plan).hexdigest(),
                 "predecessors":[{"stage_id":"saly_review_1","exit_comment_id":7}],"entry_stage":False,"program_sha256":"a"*64}
        prep=B["prepare_step"]
        with patch.dict(prep.__globals__,{"git_bytes":lambda r,p,s:(ROOT/p).read_bytes()}):
            prior=prep(receiver,[step],None,program,{},read_predecessor)
        self.assertEqual(prior,one)
        self.assertEqual(step["specialized_review"]["request_sha256"],packet["sha256"])
        self.assertEqual(step["specialized_review"]["prior"]["cycle_sha256"],first["sha256"])
        print("SALY_P5_CHAIN_TRACE="+json.dumps({"stages":trace,"states":[r1["state"],r2["state"]],
            "request_sha256":packet["sha256"],"blueprint_request_sha256":blueprint["sha256"]}))

    def test_objective_only_order_writes_copy_then_runs_every_stage(self):
        # P5 from the commercial objective alone: native GPT writes the texts first (COPY), then the
        # same chain runs strategy, exploration V3, selection V3, blueprint and specialized review.
        # The native answers below are fixtures written for the test, not GPT output.
        from types import SimpleNamespace
        from saly_copywriter_v1 import accept_copy, SLOT_LIMITS
        from saly_creative_blueprint_handoff_v1 import (request_art_exploration,accept_art_exploration,
            request_art_selection,accept_art_selection)
        from saly_review_bundle_v1 import pack, unpack, canonical
        order="sandbox_runs/saly_v04_final/saly_p5_objective_order_v2.json"
        identity_path="sandbox_runs/saly_v04_final/saly_design_tokens_v048.w3c.json"
        v3=json.loads((ROOT/"sandbox_runs/saly_v04_final/social_blueprint_skills_creation_probe_v3.json").read_bytes())
        source=json.loads((ROOT/order).read_bytes())
        self.assertEqual(set(source["commercial_order"]),{"objective","audience"})
        self.assertNotIn("brief",source)
        bridge=runpy.run_path(str(ROOT/"sandbox/lf_contract_gate_test/specialist_judges_v1/visual_communication/saly_native_review_bridge_v1.py"))
        receiver=SimpleNamespace(repo="owner/repo",head="a"*40)
        task={"source_sha256":{f"github://{receiver.repo}@{receiver.head}/{p}":sha256((ROOT/p).read_bytes()).hexdigest() for p in (order,identity_path)}}
        fn=bridge["source_request"]
        with patch.dict(fn.__globals__,{"git_bytes":lambda r,p,s:(ROOT/p).read_bytes()}):
            packet=fn(receiver,task,{"request_path":order,"identity_path":identity_path})
        p=packet["payload"]
        self.assertEqual(p["schema"],"SALY_OBJECTIVE_CHAIN_REQUEST_V2")
        self.assertEqual(p["stages"],["COPY","LANGUAGE_REVIEW","STRATEGY","ART_EXPLORATION_V3","ART_SELECTION_V3","ART_BLUEPRINT","SPECIALIZED_REVIEW"])
        cr=p["copy_request"]; idn=p["identity"]; trace=[cr["payload"]["schema"]]
        self.assertEqual(cr["payload"]["order"],source["commercial_order"])
        self.assertEqual({k:v["max_chars"] for k,v in cr["payload"]["slots"].items()},SLOT_LIMITS)
        copy_response={"schema":"SALY_CREATIVE_COPY_RESPONSE_V1","request_sha256":cr["sha256"],
            "angles":["Organizar un gasto del día a día antes del pago","Usar lo que ya trabajaste cuando lo necesitas"],
            "selected":"Organizar un gasto del día a día antes del pago",
            "rationale":"El objetivo habla de un gasto cotidiano; partir del gasto conecta con la audiencia sin prometer disponibilidad.",
            "promise":"Puedes pedir una parte del sueldo que ya trabajaste para organizar un gasto antes de tu fecha de pago.",
            "objections":["¿Es un préstamo con intereses?","¿Siempre estará disponible?"],
            "copy":{"label":"Adelanto de sueldo","kicker":"Antes de tu pago","headline":"Ese gasto del día",
                "emphasis":"tiene otra salida.","body":"Pide una parte del sueldo que ya trabajaste para organizar un gasto cotidiano antes de tu fecha de pago.",
                "badge":"Sueldo ya trabajado","cta":"Conoce SALY","helper":"Sujeto a disponibilidad según tu planilla."},
            "claims":[{"claim":"Es una parte del sueldo ya trabajado","source":"objective"},
                      {"claim":"Está sujeto a disponibilidad","source":"objective"}],
            "pending":["Costo del adelanto: el pedido no lo da y no se menciona."]}
        written=accept_copy(cr,copy_response)
        self.assertEqual(written["brief"],{**source["commercial_order"],**copy_response["copy"]})
        # Native GPT reads the texts as the worker would; nothing to correct here.
        from saly_language_review_v1 import language_review_packet, accept_language_review
        lr=language_review_packet(cr,written); trace.append(lr["payload"]["schema"])
        self.assertEqual(lr["payload"]["findings"],[])
        review_response={"schema":"SALY_CREATIVE_LANGUAGE_REVIEW_RESPONSE_V1","request_sha256":lr["sha256"],
            "reading":"Un trabajador entiende que puede pedir una parte de lo ya trabajado para un gasto antes de cobrar.",
            "issues":[],"verdict":"APPROVED","copy":dict(copy_response["copy"]),"pending":[]}
        reviewed=accept_language_review(lr,review_response)
        self.assertEqual(reviewed["brief"],written["brief"])
        # Strategy receives the reviewed texts native GPT just wrote, not texts from a file.
        sr=strategy_packet(reviewed["brief"],[1080,1350]); trace.append(sr["payload"]["schema"])
        strategy_response={**v3["strategy_response_unbound"],"request_sha256":sr["sha256"]}
        strategy=accept_strategy(sr,strategy_response)
        er=request_art_exploration(strategy,idn,skills=True); trace.append(er["payload"]["schema"])
        exploration_response={**v3["exploration_response_unbound"],"request_sha256":er["sha256"]}
        sel=request_art_selection(strategy,idn,accept_art_exploration(er,exploration_response)); trace.append(sel["payload"]["schema"])
        selection_response={**v3["selection_response_unbound"],"request_sha256":sel["sha256"]}
        chain={"copy_response":copy_response,"language_review_response":review_response,"strategy_response":strategy_response,
               "exploration_response":exploration_response,"selection_response":selection_response}
        blueprint=bridge["chain_blueprint"](packet,chain); trace.append(blueprint["payload"]["schema"])
        self.assertEqual(blueprint["payload"]["strategy"]["brief"],written["brief"])
        art=accept_blueprint(blueprint,{**v3["art_response_unbound"],"request_sha256":blueprint["sha256"]},strategy,idn)
        self.strategy,self.identity=strategy,idn
        first=review_blueprint_cycle(art,strategy,idn,[],self.advertising_response(art,[],defect="ADVERTISING_CTA"),specialized=True)
        trace.append(first["payload"]["review_request"]["payload"]["schema"])
        history=first["payload"]["history"]
        second=review_blueprint_cycle(art,strategy,idn,history,self.advertising_response(art,history),specialized=True)
        one=bridge["envelope"](packet,first,"a"*64,chain); two=bridge["envelope"](packet,second,"a"*64,chain)
        r1=bridge["evaluate_artifact"](packet,json.loads(json.dumps(one)),program_sha256="a"*64,attempt=1)
        r2=bridge["evaluate_artifact"](packet,json.loads(json.dumps(two)),program_sha256="a"*64,attempt=2,prior=one)
        self.assertEqual((r1["state"],r2["state"]),("RETURN_TO_ART_DIRECTION","BLUEPRINT_REVIEW_PASS"))
        self.assertEqual(r2["chain_stages"],p["stages"])
        self.assertEqual(r2["blueprint_request_sha256"],blueprint["sha256"])
        restored=unpack(json.loads(canonical(pack(two))))
        self.assertEqual(restored,two)
        # The copy and language-review stages cannot be skipped or answered against another request.
        for skipped in ("copy_response","language_review_response"):
            with self.assertRaisesRegex(ValueError,"SALY_CHAIN_STAGES_REQUIRED"):
                bridge["chain_blueprint"](packet,{k:v for k,v in chain.items() if k!=skipped})
        wrong=copy.deepcopy(chain); wrong["copy_response"]["request_sha256"]="0"*64
        with self.assertRaisesRegex(ValueError,"COPY_RESPONSE_BINDING"): bridge["chain_blueprint"](packet,wrong)
        # Changing a written text changes the review request, so the old review answer no longer binds.
        wrong=copy.deepcopy(chain); wrong["copy_response"]["copy"]["kicker"]="Otra frase"
        with self.assertRaisesRegex(ValueError,"LANGUAGE_REVIEW_RESPONSE_BINDING"): bridge["chain_blueprint"](packet,wrong)
        # Changing the reviewed copy changes the strategy request, so the old strategy answer no longer binds.
        wrong=copy.deepcopy(chain); wrong["language_review_response"]["copy"]["kicker"]="Otra frase"
        wrong["language_review_response"].update(verdict="REVISED",issues=[{"slot":"kicker","original":"Antes de tu pago",
            "problem":"Prueba de cambio.","kind":"CLARITY","revised":"Otra frase"}])
        with self.assertRaisesRegex(ValueError,"STRATEGY_RESPONSE_BINDING"): bridge["chain_blueprint"](packet,wrong)
        # Mechanical claim guards: promises and figures the order does not support are refused.
        for slot,text,code in (("helper","Aprobación garantizada para todos.","COPY_RISKY_CLAIM"),
                               ("badge","Hasta S/ 500","COPY_UNSUPPORTED_FIGURE"),
                               ("body","Dinero al instante en tu cuenta.","COPY_RISKY_CLAIM"),
                               ("cta","x"*25,"COPY_SLOT_TEXT:cta")):
            bad=copy.deepcopy(copy_response); bad["copy"][slot]=text
            with self.assertRaisesRegex(ValueError,code): accept_copy(cr,bad)
        bad=copy.deepcopy(copy_response); bad["claims"]=[{"claim":"Sin costo","source":"facts"}]
        with self.assertRaisesRegex(ValueError,"COPY_CLAIM_SOURCE_MISSING"): accept_copy(cr,bad)
        with self.assertRaisesRegex(ValueError,"SALY_COPY_CHAIN_ORDER_FIELDS"):
            bridge["copy_chain_request"]({**source,"brief":{}},idn)
        self.assertEqual(trace,["SALY_CREATIVE_COPY_REQUEST_V1","SALY_CREATIVE_LANGUAGE_REVIEW_REQUEST_V1",
            "SALY_CREATIVE_STRATEGY_REQUEST_V1","SALY_ART_EXPLORATION_REQUEST_V3","SALY_ART_SELECTION_REQUEST_V3",
            "SALY_ART_BLUEPRINT_REQUEST_V2",trace[6]])
        print("SALY_P5_COPY_CHAIN_TRACE="+json.dumps({"stages":trace,"states":[r1["state"],r2["state"]],
            "copy":copy_response["copy"],"request_sha256":packet["sha256"],
            "blueprint_request_sha256":blueprint["sha256"]},ensure_ascii=False))

    def test_company_profile_reaches_copy_strategy_and_director(self):
        # The order carries the SALY profile exported from saly.company_profile_v1 (test replica).
        # Copy, strategy and every art-direction stage receive it; the native answers are fixtures.
        from types import SimpleNamespace
        from saly_copywriter_v1 import accept_copy
        from saly_company_profile_v1 import company_context, validate_profile
        from saly_creative_blueprint_handoff_v1 import (request_art_exploration,accept_art_exploration,
            request_art_selection,accept_art_selection)
        from saly_review_bundle_v1 import pack, unpack, canonical
        order="sandbox_runs/saly_v04_final/saly_p5_objective_order_v2_company.json"
        identity_path="sandbox_runs/saly_v04_final/saly_design_tokens_v048.w3c.json"
        v3=json.loads((ROOT/"sandbox_runs/saly_v04_final/social_blueprint_skills_creation_probe_v3.json").read_bytes())
        source=json.loads((ROOT/order).read_bytes())
        profile=validate_profile(source["company_profile"])
        self.assertEqual((profile["project_code"],profile["version_label"]),("SALY-001","v1"))
        self.assertEqual([x["field"] for x in profile["pending"]],["PRODUCTO"])
        bridge=runpy.run_path(str(ROOT/"sandbox/lf_contract_gate_test/specialist_judges_v1/visual_communication/saly_native_review_bridge_v1.py"))
        receiver=SimpleNamespace(repo="owner/repo",head="a"*40)
        task={"source_sha256":{f"github://{receiver.repo}@{receiver.head}/{p}":sha256((ROOT/p).read_bytes()).hexdigest() for p in (order,identity_path)}}
        fn=bridge["source_request"]
        with patch.dict(fn.__globals__,{"git_bytes":lambda r,p,s:(ROOT/p).read_bytes()}):
            packet=fn(receiver,task,{"request_path":order,"identity_path":identity_path})
        p=packet["payload"]; idn=p["identity"]; cr=p["copy_request"]
        company=company_context(profile,source="PINNED_EXPORT_OFFLINE")
        self.assertEqual(idn["company"],company)
        self.assertEqual(cr["payload"]["company"],company)
        self.assertIn("ficha de empresa",cr["payload"]["instruction"])
        copy_response={"schema":"SALY_CREATIVE_COPY_RESPONSE_V1","request_sha256":cr["sha256"],
            "angles":["Organizar un gasto del día a día antes del pago","Autonomía sin fricción con lo que ya trabajaste"],
            "selected":"Organizar un gasto del día a día antes del pago",
            "rationale":"El objetivo habla de un gasto cotidiano y la ficha pide un tono claro y humano.",
            "promise":"Puedes pedir una parte del sueldo que ya trabajaste para organizar un gasto antes de tu fecha de pago.",
            "objections":["¿Es un préstamo con intereses?","¿Siempre estará disponible?"],
            "copy":{"label":"Adelanto de sueldo","kicker":"Antes de tu pago","headline":"Ese gasto del día",
                "emphasis":"tiene otra salida.","body":"Pide una parte del sueldo que ya trabajaste para organizar un gasto cotidiano antes de tu fecha de pago.",
                "badge":"Sueldo ya trabajado","cta":"Conoce SALY","helper":"Sujeto a disponibilidad según tu planilla."},
            "claims":[{"claim":"Es una parte del sueldo ya trabajado","source":"objective"},
                      {"claim":"SALY es una fintech de adelantos de sueldo","source":"company"}],
            "pending":["Condiciones del adelanto: la ficha las tiene pendientes y no se mencionan."]}
        written=accept_copy(cr,copy_response)
        from saly_language_review_v1 import language_review_packet, accept_language_review
        lr=language_review_packet(cr,written)
        self.assertEqual(lr["payload"]["company"],company)
        review_response={"schema":"SALY_CREATIVE_LANGUAGE_REVIEW_RESPONSE_V1","request_sha256":lr["sha256"],
            "reading":"Se entiende como una parte del sueldo ya trabajado para un gasto antes de cobrar.",
            "issues":[],"verdict":"APPROVED","copy":dict(copy_response["copy"]),"pending":[]}
        accept_language_review(lr,review_response)
        sr=strategy_packet(written["brief"],[1080,1350],idn["company"])
        self.assertEqual(sr["payload"]["company"],company)
        self.assertNotEqual(sr["sha256"],strategy_packet(written["brief"],[1080,1350])["sha256"])
        strategy_response={**v3["strategy_response_unbound"],"request_sha256":sr["sha256"]}
        strategy=accept_strategy(sr,strategy_response)
        er=request_art_exploration(strategy,idn,skills=True)
        self.assertEqual(er["payload"]["identity"]["company"],company)
        exploration_response={**v3["exploration_response_unbound"],"request_sha256":er["sha256"]}
        sel=request_art_selection(strategy,idn,accept_art_exploration(er,exploration_response))
        selection_response={**v3["selection_response_unbound"],"request_sha256":sel["sha256"]}
        chain={"copy_response":copy_response,"language_review_response":review_response,"strategy_response":strategy_response,
               "exploration_response":exploration_response,"selection_response":selection_response}
        blueprint=bridge["chain_blueprint"](packet,chain)
        self.assertEqual(blueprint["payload"]["identity"]["company"],company)
        art=accept_blueprint(blueprint,{**v3["art_response_unbound"],"request_sha256":blueprint["sha256"]},strategy,idn)
        self.strategy,self.identity=strategy,idn
        first=review_blueprint_cycle(art,strategy,idn,[],self.advertising_response(art,[],defect="ADVERTISING_CTA"),specialized=True)
        self.assertEqual(first["payload"]["review_request"]["payload"]["identity"]["company"],company)
        history=first["payload"]["history"]
        second=review_blueprint_cycle(art,strategy,idn,history,self.advertising_response(art,history),specialized=True)
        one=bridge["envelope"](packet,first,"a"*64,chain); two=bridge["envelope"](packet,second,"a"*64,chain)
        r1=bridge["evaluate_artifact"](packet,json.loads(json.dumps(one)),program_sha256="a"*64,attempt=1)
        r2=bridge["evaluate_artifact"](packet,json.loads(json.dumps(two)),program_sha256="a"*64,attempt=2,prior=one)
        self.assertEqual((r1["state"],r2["state"]),("RETURN_TO_ART_DIRECTION","BLUEPRINT_REVIEW_PASS"))
        self.assertEqual(unpack(json.loads(canonical(pack(two)))),two)
        # Without a profile, "company" is not a claim source.
        bad=copy.deepcopy(copy_response)
        plain=bridge["copy_chain_request"]({k:v for k,v in source.items() if k!="company_profile"},
                                           {k:v for k,v in idn.items() if k!="company"})["payload"]["copy_request"]
        bad["request_sha256"]=plain["sha256"]
        with self.assertRaisesRegex(ValueError,"COPY_CLAIMS"): accept_copy(plain,bad)
        # A profile with a field neither stated nor asked, or a pending row with text, is refused.
        broken=copy.deepcopy(source); del broken["company_profile"]["fields"]["AFIRMACIONES_PERMITIDAS"]
        with self.assertRaisesRegex(ValueError,"COMPANY_PROFILE_FIELD_MISSING"): bridge["copy_chain_request"](broken,{k:v for k,v in idn.items() if k!="company"})
        broken=copy.deepcopy(source); broken["company_profile"]["pending"][0]["statement"]="Hasta S/ 500"
        with self.assertRaisesRegex(ValueError,"COMPANY_PROFILE_PENDING"): bridge["copy_chain_request"](broken,{k:v for k,v in idn.items() if k!="company"})
        # Editing the profile carried by the packet breaks the copy and strategy bindings.
        forged=copy.deepcopy(cr); forged["payload"]["company"]["profile"]["fields"]["TONO"][0]["statement"]="Urgente."
        with self.assertRaisesRegex(ValueError,"COMPANY_PROFILE_CONTEXT_DRIFT"): accept_copy(forged,copy_response)
        forged=copy.deepcopy(sr); forged["payload"]["company"]["profile_sha256"]="0"*64
        with self.assertRaisesRegex(ValueError,"COMPANY_PROFILE_CONTEXT_DRIFT"): accept_strategy(forged,strategy_response)
        # Figures listed as demo data in the profile are still not allowed in the copy.
        bad=copy.deepcopy(copy_response); bad["copy"]["badge"]="-48% en costos"
        with self.assertRaisesRegex(ValueError,"COPY_UNSUPPORTED_FIGURE"): accept_copy(cr,bad)
        print("SALY_P5_COMPANY_CHAIN_TRACE="+json.dumps({"profile_sha256":company["profile_sha256"],
            "states":[r1["state"],r2["state"]],"request_sha256":packet["sha256"],
            "blueprint_request_sha256":blueprint["sha256"]},ensure_ascii=False))

    def test_language_review_reads_copy_as_the_worker(self):
        # Texts Cristhian pasted on 17/12 (titular, complemento, CTA, condición); kicker and badge come
        # from the concept he pasted, the label is the product. The review answers are fixtures written
        # in the reviewer role for the test, not GPT output; the mechanical readings are code.
        from saly_copywriter_v1 import copy_packet, accept_copy
        from saly_company_profile_v1 import company_context
        from saly_language_review_v1 import language_review_packet, accept_language_review, findings
        source=json.loads((ROOT/"sandbox_runs/saly_v04_final/saly_p5_objective_order_v2_company.json").read_bytes())
        company=company_context(source["company_profile"],source="PINNED_EXPORT_OFFLINE")
        order={"objective":"Comunicar que los trabajadores de empresas con convenio pueden acceder a parte de su sueldo ya trabajado antes del día de pago.",
               "audience":"Trabajadores de empresas con convenio con SALY."}
        before={"label":"Adelanto de sueldo","kicker":"Tu esfuerzo de hoy","headline":"Tu sueldo,",
            "emphasis":"antes del día de pago.","body":"Accede a parte de lo que ya trabajaste.",
            "badge":"Disponible hoy","cta":"Solicítalo en la app SALY",
            "helper":"Disponible para trabajadores de empresas con convenio."}
        cr=copy_packet(order,[1080,1350],company)
        response={"schema":"SALY_CREATIVE_COPY_RESPONSE_V1","request_sha256":cr["sha256"],
            "angles":["Tu esfuerzo de hoy, disponible hoy","Antes del día de pago"],"selected":"Tu esfuerzo de hoy, disponible hoy",
            "rationale":"Concepto pegado por el propietario.","promise":"Accede a parte de lo que ya trabajaste antes del día de pago.",
            "objections":["¿Es un préstamo?"],"copy":before,
            "claims":[{"claim":"Trabajadores de empresas con convenio","source":"objective"}],"pending":[]}
        # His CTA has 25 characters; the slot takes 24, so the copy step already refuses it.
        with self.assertRaisesRegex(ValueError,"COPY_SLOT_TEXT:cta"): accept_copy(cr,response)
        before["cta"]="Pídelo en la app SALY"
        written=accept_copy(cr,response)
        lr=language_review_packet(cr,written)
        self.assertEqual([(f["slot"],f["code"]) for f in lr["payload"]["findings"]],
                         [("body","AMBIGUOUS_A_PARTE"),("headline","WHOLE_SALARY_PROMISE")])
        def answer(verdict,issues,texts):
            return {"schema":"SALY_CREATIVE_LANGUAGE_REVIEW_RESPONSE_V1","request_sha256":lr["sha256"],
                    "reading":"Un trabajador lo lee rápido en su celular.","issues":issues,"verdict":verdict,
                    "copy":texts,"pending":[]}
        def issue(slot,kind,problem,revised):
            return {"slot":slot,"original":before[slot],"problem":problem,"kind":kind,"revised":revised}
        after={**before,"headline":"Una parte de tu sueldo,","body":"Accede a una parte de lo que ya trabajaste.",
               "badge":"Sueldo ya trabajado"}
        good=[issue("headline","OVERPROMISE","«Tu sueldo, antes del día de pago» se lee como el sueldo completo; SALY adelanta una parte de lo ya trabajado.",after["headline"]),
              issue("body","AMBIGUITY","«a parte de» se oye como «aparte», como si fuera algo adicional al sueldo.",after["body"]),
              issue("badge","OVERPROMISE","«Disponible hoy» se lee como dinero seguro hoy; la ficha dice que se retira según la disponibilidad.",after["badge"])]
        # Approving, or fixing only one reading, leaves a mechanical reading unanswered.
        with self.assertRaisesRegex(ValueError,"LANGUAGE_REVIEW_FINDING_IGNORED:AMBIGUOUS_A_PARTE"):
            accept_language_review(lr,answer("APPROVED",[],before))
        with self.assertRaisesRegex(ValueError,"LANGUAGE_REVIEW_FINDING_IGNORED:AMBIGUOUS_A_PARTE"):
            accept_language_review(lr,answer("REVISED",[good[0]],{**before,"headline":after["headline"]}))
        # A correction that keeps the problem, or a change without its reason, is refused.
        still=issue("body","AMBIGUITY","Se cambia el orden.","Accede aparte a lo que ya trabajaste.")
        with self.assertRaisesRegex(ValueError,"LANGUAGE_REVIEW_FINDING_LEFT:AMBIGUOUS_A_PARTE"):
            accept_language_review(lr,answer("REVISED",[good[0],still],{**after,"badge":before["badge"],"body":still["revised"]}))
        with self.assertRaisesRegex(ValueError,"LANGUAGE_REVIEW_UNEXPLAINED_CHANGE"):
            accept_language_review(lr,answer("REVISED",good[:2],after))
        # Words the profile rules out of public pieces cannot come in through the review.
        for slot,text,code in (("helper","Sin intereses, para trabajadores con convenio.","PROHIBITED:sin intereses"),
                               ("label","Modalidad STEPS","INTERNAL_NAME:STEPS"),
                               ("badge","Sin trámites","PROHIBITED:sin trámites")):
            bad={**after,slot:text}; extra=[i for i in good if i["slot"]!=slot]+[issue(slot,"CLARITY","Prueba.",text)]
            with self.assertRaisesRegex(ValueError,"LANGUAGE_REVIEW_FINDING_LEFT:"+code):
                accept_language_review(lr,answer("REVISED",extra,bad))
        bad={**after,"badge":"Hasta S/ 500"}
        with self.assertRaisesRegex(ValueError,"LANGUAGE_REVIEW_UNSUPPORTED_FIGURE"):
            accept_language_review(lr,answer("REVISED",good[:2]+[issue("badge","CLARITY","Prueba.","Hasta S/ 500")],bad))
        # Sending it back to the copy step stops the chain; a tampered request is refused.
        with self.assertRaisesRegex(ValueError,"LANGUAGE_REVIEW_RETURNED_TO_COPY"):
            accept_language_review(lr,answer("RETURN_TO_COPY",[issue(s_,"OVERPROMISE","Ángulo a revisar.",before[s_]) for s_ in ("headline","body")],before))
        forged=copy.deepcopy(lr); forged["payload"]["findings"]=[]
        with self.assertRaisesRegex(ValueError,"LANGUAGE_REVIEW_PACKET_CHANGED"):
            accept_language_review(forged,answer("APPROVED",[],before))
        reviewed=accept_language_review(lr,answer("REVISED",good,after))
        self.assertEqual(reviewed["verdict"],"REVISED")
        self.assertEqual(reviewed["brief"],{**order,**after})
        self.assertEqual(findings(after,[]),[])
        self.assertNotEqual(strategy_packet(reviewed["brief"],[1080,1350],company)["sha256"],
                            strategy_packet(written["brief"],[1080,1350],company)["sha256"])
        print("SALY_LANGUAGE_REVIEW_TRACE="+json.dumps({"findings":[f["code"] for f in lr["payload"]["findings"]],
            "changes":[{"slot":i["slot"],"before":i["original"],"after":i["revised"]} for i in good]},ensure_ascii=False))

    def test_company_profile_verified_once_per_fingerprint(self):
        # The run reads the profile once; later stages compare against the verified copy and
        # only re-validate when the context changes. A change is still refused.
        import saly_company_profile_v1 as cp
        source=json.loads((ROOT/"sandbox_runs/saly_v04_final/saly_p5_objective_order_v2_company.json").read_bytes())
        cp._VERIFIED.clear()
        ctx=cp.company_context(source["company_profile"],source="PINNED_EXPORT_OFFLINE")
        full=[]
        real=cp.company_context
        def counted(*a,**k):
            full.append(1); return real(*a,**k)
        with patch.object(cp,"company_context",counted):
            for _ in range(5): self.assertIs(cp.check_context(ctx),ctx)
            self.assertEqual(len(full),1)
            self.assertIs(cp.check_context(copy.deepcopy(ctx)).__class__,dict)
            self.assertEqual(len(full),1)
            # Changing the profile in place, or keeping the fingerprint with other text, is refused.
            ctx["profile"]["fields"]["TONO"][0]["statement"]="Urgente."
            with self.assertRaisesRegex(ValueError,"COMPANY_PROFILE_CONTEXT_DRIFT"): cp.check_context(ctx)
            self.assertEqual(len(full),2)
            forged=copy.deepcopy(ctx); forged["profile_sha256"]="0"*64
            with self.assertRaisesRegex(ValueError,"COMPANY_PROFILE_CONTEXT_DRIFT"): cp.check_context(forged)
        # A new sealed version has a new fingerprint and is verified on its own.
        v2=copy.deepcopy(source["company_profile"]); v2["version_label"]="v2"
        c2=cp.company_context(v2,source="PINNED_EXPORT_OFFLINE")
        self.assertNotEqual(c2["profile_sha256"],ctx["profile_sha256"])
        self.assertIs(cp.check_context(c2),c2)
        self.assertIn(c2["profile_sha256"],cp._VERIFIED)
        for i in range(cp._VERIFIED_MAX+3):
            p=copy.deepcopy(source["company_profile"]); p["version_label"]=f"v{i+10}"
            cp.check_context(cp.company_context(p,source="PINNED_EXPORT_OFFLINE"))
        self.assertLessEqual(len(cp._VERIFIED),cp._VERIFIED_MAX)

    @unittest.skipUnless(os.environ.get("SALY_COMPANY_PROFILE_PG") == "1", "needs a replica with the profile migration")
    def test_company_profile_read_from_database_matches_order_snapshot(self):
        import psycopg2
        from saly_company_profile_v1 import resolve_company_profile, company_context
        conn=psycopg2.connect("")
        try:
            resolved=resolve_company_profile(conn,"SALY-001")
        finally:
            conn.close()
        source=json.loads((ROOT/"sandbox_runs/saly_v04_final/saly_p5_objective_order_v2_company.json").read_bytes())
        pinned=company_context(source["company_profile"],source="PINNED_EXPORT_OFFLINE")
        self.assertEqual(resolved["source"],"SUPABASE_COMPANY_PROFILE")
        self.assertEqual(resolved["profile_sha256"],pinned["profile_sha256"])
        print("SALY_COMPANY_PROFILE_DB_SHA256="+resolved["profile_sha256"])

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
