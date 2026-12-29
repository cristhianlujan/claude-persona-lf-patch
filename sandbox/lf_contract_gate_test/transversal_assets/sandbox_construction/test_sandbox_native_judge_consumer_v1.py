"""Focused tests of the new cognitive handoff, not a native invocation."""
import sys
import unittest
from pathlib import Path

ASSETS = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ASSETS / "sandbox_construction"))
sys.path.insert(0, str(ASSETS / "capability_selector"))
from native_evaluation_consumer import (prepare_need, accept_need, prepare_composition,
    accept_composition, prepare_judgment, accept_judgment, prepare_learning)
from native_evaluation_plan_check import digest, check_composition
from test_native_evaluation_plan_check import fixture as base_fixture, judgment_fixture as base_judgment_fixture
from interface_catalog_v1 import discover_from_readback


def fixture(n=3, mode="CURRENT"):
    # Test-only sample of the currently published material protocol. Production
    # consumer has no dependency on this interface identifier or provider.
    x = base_fixture(n, mode)
    batch = x["discovery"][0]
    interface = "EVALUATION_CRITERIA_MATERIAL_V1"
    batch["requirement"]["interface_code"] = interface
    row = batch["source"]["records"][0]
    row["manifest"]["compatibility"]["provided_interfaces"][0]["interface_code"] = interface
    m = x["material"][0]
    m["offer"]["interface_code"] = interface
    for c in x["decision"]["criteria"]:
        c["offer"]["interface_code"] = interface
    row["evaluation_material"] = {**batch["requirement"],
        "schema_version": "LF_EVALUATION_CRITERIA_MATERIAL_V1",
        "criteria": m["criteria"], "material_sha256": m["material_sha256"]}
    x["material"] = discover_from_readback(batch["requirement"], batch["source"],
        mode, x["context"]["execution_id"])["material"]
    return x


def judgment_fixture():
    x = base_judgment_fixture()
    pin = fixture(mode="PINNED")
    current = check_composition(**fixture())
    pin["expected_plan_sha256"] = current["plan_sha256"]
    x["pinned_composition_inputs"] = pin
    x["trusted_provenance"]["plan_sha256"] = current["plan_sha256"]
    x["native_result"]["plan_sha256"] = current["plan_sha256"]
    for c, selected in zip(x["native_result"]["results"], current["plan"]["criteria"]):
        c["offer"] = selected["offer"]
    return x


def composition_fixture(n=3):
    x = fixture(n)
    assessment = {"needs": x["needs"], "rationale": "native fixture"}
    sources = {}
    for c in x["material"][0]["criteria"]:
        sources[c["source_ref"]] = {"applies": "fixture", "pass_if": "fixture"}
        sources.update({k: "fixture method" for k in c["methods"]})
        sources.update({k: "fixture evidence" for k in c["required_evidence"]})
    response = {**x["decision"], "excluded": []}
    return x, assessment, sources, response


class CognitiveHandoff(unittest.TestCase):
    def test_design_references_checked_before_judgment_and_on_return(self):
        from native_evaluation_plan_check import check_judgment
        import json
        # A source example supplies only the wire shape. These synthetic
        # readbacks qualify reference binding, never semantic quality.
        example = ASSETS.parents[2] / "profiles/systemic_root_cause_repair_lf/examples/good_output.json"
        output = json.loads(example.read_text())
        x = judgment_fixture()
        pin = x["pinned_composition_inputs"]
        sources = composition_fixture()[2]
        rows = x["trusted_evidence"]
        for field, key in (("alternatives", "basis_refs"), ("rejected_alternatives", "evidence_refs"),
                           ("omission_discovery", "evidence_refs"), ("challenger_review", "evidence_refs"),
                           ("historical_regressions", "evidence_refs"), ("implementation_delta", "evidence_refs"),
                           ("hard_guard", "evidence_refs"), ("systemic_root_cause", "evidence_refs")):
            for row in output[field] if isinstance(output[field], list) else [output[field]]:
                for ref in row[key]:
                    if not any(e["ref"] == ref for e in rows):
                        material = {"fixture": ref}
                        rows.append({**rows[0], "ref": ref, "material": material, "sha256": digest(material)})

        def bind():
            x["trusted_output"].update(output=output, output_sha256=digest(output))
            for k in ("native_result", "trusted_provenance"):
                x[k]["output_sha256"] = digest(output)

        bind()
        self.assertEqual(prepare_judgment(pin, x["trusted_output"], rows, sources)["phase"], "JUDGE_PINNED_PLAN")
        self.assertEqual(check_judgment(**x)["state"], "JUDGMENT_CONSISTENT")
        with self.assertRaisesRegex(ValueError, "REPAIR_REFERENCE_AMBIGUOUS"):
            prepare_judgment(pin, x["trusted_output"], rows + rows[:1], sources)
        rows[-1]["subject_revision"] = "0" * 64
        with self.assertRaisesRegex(ValueError, "SEMANTIC_EVIDENCE_UNATTESTED"):
            prepare_judgment(pin, x["trusted_output"], rows, sources)
        rows[-1]["subject_revision"] = rows[0]["subject_revision"]
        # Same entry point for cost, contracts and architecture. A true hash
        # of the output does not attest an invented measurement or readback.
        for dimension in ("COST_PERFORMANCE", "POLICIES_CONTRACTS", "ARCHITECTURE"):
            finding = next(r for r in output["omission_discovery"] if r["dimension"] == dimension)
            saved = finding["evidence_refs"]
            finding["evidence_refs"] = ["fixture:unknown:" + dimension]
            bind()
            self.assertEqual(check_judgment(**x)["code"], "REPAIR_EVIDENCE_REQUIRED")
            finding["evidence_refs"] = saved
        output["alternatives"][0]["basis_refs"] = ["fixture:absent"]
        output["hard_guard"]["evidence_refs"] = ["fixture:hash-only"]
        output["systemic_root_cause"]["evidence_refs"] = []
        bind()
        with self.assertRaisesRegex(ValueError, "REPAIR_EVIDENCE_REQUIRED"):
            prepare_judgment(pin, x["trusted_output"], rows, sources)
        result = check_judgment(**x)
        self.assertEqual(result["state"], "BLOCKED")
        self.assertEqual(result["code"], "REPAIR_EVIDENCE_REQUIRED")
        self.assertEqual(result["validation_report"]["failure_count"], 3)
        self.assertEqual(set(result["validation_report"]["domains"].values()), {"FAIL"})


    def test_pre_stop_analysis_uses_existing_judge_and_source_bound_discovery(self):
        from native_evaluation_plan_check import check_pre_stop_analysis
        import copy
        # Source authority input is deliberately a fixture. Exercise two
        # operation contexts without hardcoding a provider or cursor.
        for operation,step in (("OP_A","alpha"),("OP_B","beta")):
            x=fixture()
            ctx={**x["context"],"operation":operation,"consumer_scope":"OPERATION/"+operation,
                 "step_id":step,"pre_stop_resolution_ref":"fixture:resolution"}
            batch=copy.deepcopy(x["discovery"][0])
            batch["source"]["context"]["consumer_scope"]=ctx["consumer_scope"]
            # Existing selector checks manifest consumers and scoped binding.
            # Keep the original consumer scope for the actual offer fixture;
            # adapt all fixture scope occurrences, not the selector itself.
            import json
            old=x["context"]["consumer_scope"]
            batch=json.loads(json.dumps(batch).replace(old,ctx["consumer_scope"]))
            selection=discover_from_readback(batch["requirement"],batch["source"],"CURRENT",ctx["execution_id"])
            self.assertTrue(selection["candidates"],selection)
            resolution={"schema_version":"LF_HARNESS_PRE_STOP_RESOLUTION_V1",
                "execution_id":ctx["execution_id"],"operation_code":operation,"cursor":step,
                "required_checks":["CAUSE","DISCOVERY","ALTERNATIVES"],"effect_authority":False,"blocker_accredited":False}
            evidence={"fixture:resolution":{"material":resolution,"sha256":digest(resolution)},
                "fixture:discovery":{"material":batch,"sha256":digest(batch)},
                "fixture:cause":{"material":{"observed":"fixture cause"},"sha256":digest({"observed":"fixture cause"})}}
            subject={"schema_version":"LF_HARNESS_PRE_STOP_ANALYSIS_V1","resolution_ref":"fixture:resolution",
                "resolution_sha256":digest(resolution),"claim":"MATERIAL_BLOCKER",
                "discovery_refs":["fixture:discovery"],
                "checks":[{"check":key,"state":"RESOLVED","reason":"fixture rationale","evidence_refs":["fixture:cause"]}
                          for key in resolution["required_checks"]],
                "alternatives":[{"offer":offer,"state":"INCOMPATIBLE","reason":"fixture mismatch",
                    "evidence_refs":["fixture:discovery","fixture:cause"]} for offer in selection["candidates"]]}
            check_pre_stop_analysis(ctx,subject,evidence)
            for mutation,code in (
                (lambda p:p["alternatives"].clear(),"PRE_STOP_ALTERNATIVE_COVERAGE_INCOMPLETE"),
                (lambda p:p["alternatives"][0].update(state="ACTION_AVAILABLE"),"PRE_STOP_ELIGIBLE_OR_UNRESOLVED_WORK"),
                (lambda p:p["checks"][0].update(evidence_refs=["invented"]),"PRE_STOP_CHECK_EVIDENCE_INVALID"),
                (lambda p:p.update(resolution_sha256="0"*64),"PRE_STOP_RESOLUTION_IDENTITY_MISMATCH")):
                bad=copy.deepcopy(subject);mutation(bad)
                with self.assertRaisesRegex(ValueError,code):check_pre_stop_analysis(ctx,bad,evidence)
            # Prove an unresolved alternative cannot become PASS via the
            # existing native judge path. No second evaluator is introduced.
            j=judgment_fixture()
            jc=j["pinned_composition_inputs"]["context"]
            jc.update(pre_stop_resolution_ref="fixture:resolution",step_id=step)
            resolution.update(execution_id=jc["execution_id"],operation_code=jc["operation"])
            subject.update(resolution_sha256=digest(resolution))
            j["trusted_output"]["output"]=subject
            j["trusted_output"]["output_sha256"]=digest(subject)
            pin=j["pinned_composition_inputs"]
            current=fixture()
            current["context"]=copy.deepcopy(jc)
            plan=check_composition(**current)
            self.assertEqual(plan["state"],"COMPOSITION_CONSISTENT",plan)
            pin["expected_plan_sha256"]=plan["plan_sha256"]
            j["trusted_provenance"].update(plan_sha256=plan["plan_sha256"],output_sha256=digest(subject))
            # Missing authoritative resolution readback must be refused.
            native={k:j["native_result"][k] for k in ("independent_review_claimed","verdict","results")}
            def judge():
                return accept_judgment(pinned_composition_inputs=pin,frozen_subject=j["trusted_output"],
                    trusted_provenance=j["trusted_provenance"],trusted_evidence=j["trusted_evidence"],native_response=native)
            out=judge()
            self.assertEqual(out["code"],"PRE_STOP_RESOLUTION_READBACK_REQUIRED")
            self.assertEqual(out["next_contract"]["action"],"RESOLVE_CAUSE_REUSE_AND_RESUBMIT")
            self.assertFalse(out["next_contract"]["terminal_response_allowed"])
            self.assertIn("TABLA DE ENFORCEMENT:",out["next_contract"]["instruction"])
            self.assertIn("texto literal emitido",out["next_contract"]["instruction"])
            # Positive case reuses the same actual validator, not just a predicate.
            # All evidence is synthetic and cannot authorize an operational stop.
            actual=fixture()["discovery"][0]
            offered=discover_from_readback(actual["requirement"],actual["source"],"CURRENT",jc["execution_id"])["candidates"]
            subject["alternatives"]=[{"offer":offer,"state":"INCOMPATIBLE","reason":"fixture mismatch",
                "evidence_refs":["fixture:discovery","fixture:cause"]} for offer in offered]
            for key,material in (("fixture:resolution",resolution),("fixture:discovery",actual),
                                 ("fixture:cause",{"observed":"fixture cause"})):
                j["trusted_evidence"].append({"ref":key,"requirement":"subject","execution_id":jc["execution_id"],
                    "subject_revision":jc["subject_revision"],"material":material,"sha256":digest(material)})
            def rebind():
                j["trusted_output"]["output_sha256"]=digest(subject)
                j["trusted_provenance"]["output_sha256"]=digest(subject)
            rebind()
            out=judge()
            self.assertEqual(out["state"],"JUDGMENT_CONSISTENT",out)
            self.assertFalse(out["receipt_candidate"]["persisted"])
            self.assertFalse(out["effect_authority"])
            subject["alternatives"][0]["state"]="ACTION_AVAILABLE"
            rebind()
            self.assertEqual(judge()["code"],"PRE_STOP_ELIGIBLE_OR_UNRESOLVED_WORK")
            subject["alternatives"][0]["state"]="INCOMPATIBLE"
            j["trusted_evidence"].append({**j["trusted_evidence"][-2],"ref":"fixture:omitted-discovery"})
            rebind()
            self.assertEqual(judge()["code"],"PRE_STOP_DISCOVERY_COVERAGE_INCOMPLETE")

    def test_need_precedes_catalog(self):
        x = judgment_fixture()
        task = prepare_need(x["pinned_composition_inputs"]["context"], "fixture literal",
                            x["trusted_output"], x["pinned_composition_inputs"]["obligations"])
        self.assertEqual(task["phase"], "IDENTIFY_NEEDS")
        self.assertNotIn("discovered_criteria", task["input"])
        self.assertFalse(task["effect_authority"])
        self.assertEqual(accept_need({"needs": [], "rationale": "only obligations"},
                                     task["input"]["obligations"])["needs"], [])

    def test_composition_contains_actual_definitions(self):
        x, a, sources, response = composition_fixture()
        task = prepare_composition(x["context"], a, x["obligations"], x["discovery"], sources)
        self.assertEqual(task["input"]["discovered_criteria"][0]["definition"]["applies"], "fixture")
        sources.pop(x["material"][0]["criteria"][0]["source_ref"])
        with self.assertRaisesRegex(ValueError, "SEMANTIC_SOURCE_NOT_RESOLVED"):
            prepare_composition(x["context"], a, x["obligations"], x["discovery"], sources)

    def test_exclusions_persist_as_rationale_and_gap_blocks(self):
        x, a, sources, response = composition_fixture()
        c = response["criteria"].pop(0)
        response["excluded"] = [{"offer": c["offer"], "criterion_ref": c["criterion_ref"],
                                 "reason": "fixture exclusion"}]
        response["gaps"] = [{"id": c["covers"][0], "reason": "fixture gap"}]
        kwargs = dict(context=x["context"], need_assessment=a, obligations=x["obligations"],
                      discovery=x["discovery"], resolved_sources=sources,
                      native_response=response)
        out = accept_composition(**kwargs)
        self.assertEqual(out["composition"]["code"], "COVERAGE_INSUFFICIENT")
        self.assertIn("fixture exclusion", out["native_decision"]["rationale"])
        response["excluded"] = []
        with self.assertRaisesRegex(ValueError, "SEMANTIC_APPLICABILITY_UNACCOUNTED"):
            accept_composition(**kwargs)

    def test_handoff_reuses_existing_composition(self):
        x, a, sources, response = composition_fixture()
        out = accept_composition(context=x["context"], need_assessment=a,
                                  obligations=x["obligations"], discovery=x["discovery"],
                                  resolved_sources=sources, native_response=response)
        self.assertEqual(out["composition"]["state"], "COMPOSITION_CONSISTENT")
        self.assertFalse(out["composition"]["pin_created"])

    def test_judge_task_requires_pin_and_reads_selected_material(self):
        x = judgment_fixture()
        pin = x["pinned_composition_inputs"]
        sources = {}
        for c in pin["material"][0]["criteria"]:
            sources[c["source_ref"]] = "fixture criterion"
            sources.update({k: "fixture method" for k in c["methods"]})
            sources.update({k: "fixture evidence" for k in c["required_evidence"]})
        task = prepare_judgment(pin, x["trusted_output"], x["trusted_evidence"], sources)
        self.assertEqual(task["phase"], "JUDGE_PINNED_PLAN")
        self.assertEqual(len(task["input"]["selected_criteria"]), 3)
        with self.assertRaisesRegex(ValueError, "SEMANTIC_PIN_REQUIRED"):
            prepare_judgment(fixture(), x["trusted_output"], x["trusted_evidence"], sources)

    def test_judgment_delegates_to_published_validator(self):
        x = judgment_fixture()
        result = accept_judgment(pinned_composition_inputs=x["pinned_composition_inputs"],
            frozen_subject=x["trusted_output"], trusted_provenance=x["trusted_provenance"],
            trusted_evidence=x["trusted_evidence"],
            native_response={k: x["native_result"][k] for k in
                             ("independent_review_claimed", "verdict", "results")})
        self.assertEqual(result["state"], "JUDGMENT_CONSISTENT")
        self.assertFalse(result["native_execution_attested"])
        with self.assertRaisesRegex(ValueError, "SEMANTIC_JUDGMENT_RESPONSE_INVALID"):
            accept_judgment(pinned_composition_inputs=x["pinned_composition_inputs"],
                frozen_subject=x["trusted_output"], trusted_provenance=x["trusted_provenance"],
                trusted_evidence=x["trusted_evidence"], native_response=x["native_result"])

    def test_contextual_requirement_is_not_an_invented_source_locator(self):
        x = judgment_fixture()
        pin = x["pinned_composition_inputs"]
        pin["decision"]["criteria"][0]["evidence_requirements"].append("contextual requirement")
        current = fixture()
        current["decision"]["criteria"][0]["evidence_requirements"].append("contextual requirement")
        pin["expected_plan_sha256"] = check_composition(**current)["plan_sha256"]
        sources = {}
        for c in pin["material"][0]["criteria"]:
            sources[c["source_ref"]] = "fixture criterion"
            sources.update({k: "fixture method" for k in c["methods"]})
            sources.update({k: "fixture evidence" for k in c["required_evidence"]})
        task = prepare_judgment(pin, x["trusted_output"], x["trusted_evidence"], sources)
        self.assertEqual(task["input"]["selected_criteria"][0]["contextual_evidence_requirements"],
                         ["contextual requirement"])
        self.assertNotIn("judge_record_ref", task["response_shape"])

    def test_new_provider_consumed_without_consumer_change(self):
        import copy
        x, a, sources, response = composition_fixture()
        batch = x["discovery"][0]
        other = copy.deepcopy(batch["source"]["records"][0])
        other["capability_code"] = "NEW_EVALUATION_PROVIDER"
        other["manifest"]["capability_code"] = other["capability_code"]
        other["readback"]["key"]["code"] = other["capability_code"]
        other["version"] = "9.8.7"
        other["manifest"]["version"] = other["version"]
        other["readback"]["revision"]["version"] = other["version"]
        batch["source"]["records"].append(other)
        task = prepare_composition(x["context"], a, x["obligations"], x["discovery"], sources)
        rows = task["input"]["discovered_criteria"]
        self.assertEqual(len(rows), 6)
        added = [c for c in rows if c["offer"]["capability_code"] == other["capability_code"]]
        self.assertEqual(len(added), 3)
        for c in added:
            response["excluded"].append({"offer": c["offer"], "criterion_ref": c["criterion_ref"],
                                         "reason": "duplicate coverage in fixture"})
        # Substitute one criterion from the newly discovered provider.
        old = response["criteria"][0]["offer"]
        replacement = response["excluded"].pop(0)
        response["criteria"][0]["offer"] = replacement["offer"]
        response["excluded"].append({"offer": old, "criterion_ref": replacement["criterion_ref"],
                                     "reason": "equivalent coverage"})
        out = accept_composition(context=x["context"], need_assessment=a,
            obligations=x["obligations"], discovery=x["discovery"], resolved_sources=sources,
            native_response=response)
        self.assertEqual(out["composition"]["state"], "COMPOSITION_CONSISTENT")
        self.assertEqual(out["composition"]["plan"]["criteria"][0]["offer"]["capability_code"],
                         "NEW_EVALUATION_PROVIDER")

    def test_generic_interface_without_material_reports_contract_gap(self):
        x = base_fixture()
        a = {"needs": x["needs"], "rationale": "fixture"}
        with self.assertRaisesRegex(ValueError, "SEMANTIC_MATERIAL_CONTRACT_UNAVAILABLE"):
            prepare_composition(x["context"], a, x["obligations"], x["discovery"], {})

    def test_learning_is_candidate_and_not_prerequisite(self):
        t = prepare_learning({"state": "BLOCKED", "code": "COVERAGE_INSUFFICIENT"}, "fixture:gap")
        self.assertEqual(t["response_shape"]["status"], "CANDIDATE_ONLY")
        self.assertFalse(t["effect_authority"])
        with self.assertRaisesRegex(ValueError, "SEMANTIC_LEARNING_FINDING_REQUIRED"):
            prepare_learning({"state": "JUDGMENT_CONSISTENT", "verdict": "PASS"}, "fixture:pass")


class NativeEvaluationContinuation(unittest.TestCase):
    def test_natural_task_contracts_direct_next_action(self):
        x, a, sources, response = composition_fixture()
        j = judgment_fixture()
        need = prepare_need(j["pinned_composition_inputs"]["context"], "fixture literal",
                            j["trusted_output"], j["pinned_composition_inputs"]["obligations"])
        self.assertEqual(need["next_contract"]["action"], "DISCOVER_AND_COMPOSE")
        task = prepare_composition(x["context"], a, x["obligations"], x["discovery"], sources)
        self.assertEqual(task["next_contract"]["action"], "ACCEPT_COMPOSITION_AND_PIN")
        out = accept_composition(context=x["context"], need_assessment=a,
            obligations=x["obligations"], discovery=x["discovery"], resolved_sources=sources,
            native_response=response)
        self.assertEqual(out["next_contract"]["action"], "PIN_AND_JUDGE")
        self.assertFalse(out["next_contract"]["effect_authority"])

    def test_judgment_receipt_and_next_contract_follow_actual_verdict(self):
        x = judgment_fixture()
        def judge():
            return accept_judgment(pinned_composition_inputs=x["pinned_composition_inputs"],
                frozen_subject=x["trusted_output"], trusted_provenance=x["trusted_provenance"],
                trusted_evidence=x["trusted_evidence"], native_response={k:x["native_result"][k]
                    for k in ("independent_review_claimed","verdict","results")})
        result = judge()
        self.assertEqual(result["next_contract"]["action"], "PERSIST_SPECIALIZED_JUDGMENT")
        self.assertEqual(len(result["receipt_candidate"]["criterion_coverage"]), 3)
        self.assertFalse(result["receipt_candidate"]["persisted"])
        self.assertEqual(result["receipt_candidate_sha256"], digest(result["receipt_candidate"]))
        x["native_result"]["results"][0].update(verdict="FAIL", impact="material", repair="focused repair")
        x["native_result"]["verdict"] = "FAIL"
        result = judge()
        self.assertEqual(result["next_contract"]["action"], "COMPLETE_DEFECT_DETAILS")
        x["native_result"]["results"][0].update(location="fixture:field", severity="material",
                                                probable_cause="unknown; needs evidence")
        result = judge()
        self.assertEqual(result["next_contract"]["action"], "RESOLVE_REPAIR_AUTHORITY")
        self.assertFalse(result["next_contract"]["effect_authority"])
        x["native_result"]["results"][0].update(verdict="BLOCKED", evidence_refs=[])
        x["native_result"]["verdict"] = "BLOCKED"
        self.assertEqual(judge()["next_contract"]["action"], "RESOLVE_MISSING_EVIDENCE")

    def test_learning_preparation_follows_verified_specialist_failure(self):
        from native_evaluation_consumer import accept_specialized_judgment_readback
        x=judgment_fixture()
        x["native_result"]["results"][0].update(verdict="FAIL", impact="material",
            repair="focused repair",location="fixture:field",severity="material",probable_cause="verified gap")
        x["native_result"]["verdict"]="FAIL"
        j=accept_judgment(pinned_composition_inputs=x["pinned_composition_inputs"],
            frozen_subject=x["trusted_output"],trusted_provenance=x["trusted_provenance"],
            trusted_evidence=x["trusted_evidence"],native_response={k:x["native_result"][k]
                for k in ("independent_review_claimed","verdict","results")})
        r=j["receipt_candidate"]
        rb={"state":"VERIFIED_LEDGER_READBACK","verified":True,"persisted":True,"effect_authority":False,
            "receipt_ref":"fixture:verified-receipt","receipt_sha256":"a"*64,"composition_sha256":"b"*64,
            "subject_type":"FIXTURE","subject_ref":"fixture:subject","source_head_sha":"c"*40,
            "candidate_sha256":digest(r),"execution_id":r["execution_id"]}
        def consume(receipt=r, readback=rb):
            return accept_specialized_judgment_readback(receipt_candidate=receipt,trusted_receipt_readback=readback)
        out=consume()
        self.assertEqual(out["next_contract"]["action"],"RESOLVE_REPAIR_AUTHORITY")
        l=out["learning_preparation"]
        self.assertEqual(l["state"],"LEARNING_TASK_PREPARED")
        self.assertEqual(l["task"]["phase"],"PROPOSE_GOVERNED_LEARNING")
        self.assertEqual(l["task"]["input"]["evidence_ref"],rb["receipt_ref"])
        self.assertFalse(l["official_write"]);self.assertFalse(l["activation"]);self.assertFalse(l["blocks_repair"])
        self.assertEqual(l["occurrence_key"],consume()["learning_preparation"]["occurrence_key"])
        self.assertNotIn("learning_preparation",consume(readback=dict(rb,verified=False)))
        self.assertNotIn("learning_preparation",consume(readback=dict(rb,execution_id="foreign")))
        clean=dict(r,verdict="PASS")
        self.assertNotIn("learning_preparation",consume(receipt=clean,readback=dict(rb,candidate_sha256=digest(clean))))


class NativeAuditSelection(unittest.TestCase):
    def test_mandatory_budget_and_unresolved_policy(self):
        from native_evaluation_consumer import resolve_judge_audit
        x=judgment_fixture()
        judged=accept_judgment(pinned_composition_inputs=x["pinned_composition_inputs"],
            frozen_subject=x["trusted_output"], trusted_provenance=x["trusted_provenance"],
            trusted_evidence=x["trusted_evidence"], native_response={k:x["native_result"][k]
                for k in ("independent_review_claimed","verdict","results")})
        receipt=judged["receipt_candidate"]
        readback={"state":"VERIFIED_LEDGER_READBACK","verified":True,"persisted":True,
                  "effect_authority":False,"receipt_ref":"fixture:ledger","candidate_sha256":digest(receipt),
                  "execution_id":receipt["execution_id"],"receipt_sha256":"a"*64,
                  "composition_sha256":"b"*64,"subject_type":"FIXTURE_JUDGMENT","subject_ref":"fixture:subject",
                  "source_head_sha":"c"*40}
        mat={"schema_version":"LF_HARNESS_JUDGE_AUDIT_POLICY_V1","version":"fixture",
             "scope":"fixture:scope","rates_bps":{"routine":500,"new_revision":2000,"mandatory":10000},
             "minimum_sample":3,"routine_budget_units":0}
        policy={"verified":True,"policy_ref":"fixture:policy","policy_sha256":digest(mat),"material":mat}
        occ={"verified":True,"assigned_before_judgment":True,"scope":mat["scope"],
             "execution_id":receipt["execution_id"],"plan_sha256":receipt["plan_sha256"],
             "judge_record_ref":receipt["judge_record_ref"],"judge_revision_sha256":"a"*64,
             "occurrence_id":"assigned-1","occurrence_ref":"fixture:occurrence","new_revision":False,
             "high_risk":True,"disputed":False,"confirmed_error":False,"mandatory_control":False}
        frame={"verified":True,"scope":mat["scope"],"policy_sha256":policy["policy_sha256"],
               "judge_revision_sha256":occ["judge_revision_sha256"],"frame_ref":"fixture:frame",
               "seed_ref":"fixture:seed","seed":"b"*64,"seed_sha256":digest("b"*64),
               "seed_committed_before_judgment":True,"stratum":"mandatory","completed_sample":0,
               "eligible_remaining":0,"routine_spent_units":0,"estimated_audit_units":1}
        def run():
            return resolve_judge_audit(receipt_candidate=receipt,trusted_receipt_readback=readback,
                trusted_policy=policy,trusted_occurrence=occ,trusted_sampling_frame=frame)
        out=run()
        self.assertEqual(out["disposition"],"AUDIT_REQUIRED")
        self.assertTrue(out["mandatory"])
        self.assertFalse(out["representative_random_draw"])
        self.assertFalse(out["audit_executed"])
        occ["high_risk"]=False; frame["stratum"]="routine"
        out=run()
        self.assertEqual(out["disposition"],"PENDING_ROUTINE_BUDGET")
        self.assertTrue(out["selected"])
        self.assertEqual(out["decision_sha256"],run()["decision_sha256"])
        mat["minimum_sample"]=None; policy["policy_sha256"]=digest(mat)
        frame["policy_sha256"]=policy["policy_sha256"]
        self.assertEqual(run()["code"],"AUDIT_POLICY_PARAMETERS_UNRESOLVED")
        # Mandatory decisions remain due when the optional routine sampler
        # is entirely unavailable, including budget and seed.
        occ["disputed"]=True
        mat["routine_budget_units"]=None
        policy["policy_sha256"]=digest(mat)
        frame.clear()
        mandatory=run()
        self.assertEqual(mandatory["disposition"],"AUDIT_REQUIRED")
        self.assertTrue(mandatory["mandatory"])
        self.assertFalse(mandatory["accuracy_eligible"])
        self.assertIsNone(mandatory["seed_ref"])


def specialized_readback_fixture(original="PASS", execution_id="fixture:producer", step_id="dynamic_evaluation_step"):
    """Standalone specialized-judge receipt; no reviewer, audit, or sampling input."""
    r={"schema_version":"LF_NATIVE_EVALUATION_RECEIPT_CANDIDATE_V1",
       "execution_id":execution_id,"verdict":original,"effect_authority":False,
       "context":{"operation":"CREACION_PERFIL_LF","stage":"fixture-stage","event":"fixture-event",
                  "subject_revision":"e"*64,"step_id":step_id},
       "plan_sha256":"a"*64,"output_sha256":"b"*64,"judge_record_ref":"fixture:specialist"}
    rb={"state":"VERIFIED_LEDGER_READBACK","verified":True,"persisted":True,
        "effect_authority":False,"receipt_ref":"fixture:specialized-receipt","candidate_sha256":digest(r),
        "execution_id":execution_id,"receipt_sha256":"a"*64,"composition_sha256":"b"*64,
        "subject_type":"FIXTURE_JUDGMENT","subject_ref":"fixture:subject","source_head_sha":"c"*40}
    return {"receipt_candidate":r,"trusted_receipt_readback":rb}


def audit_readback_fixture(original="PASS", review="PASS"):
    receipt={"schema_version":"LF_NATIVE_EVALUATION_RECEIPT_CANDIDATE_V1",
             "execution_id":"fixture:producer","verdict":original,"effect_authority":False,
             "plan_sha256":"a"*64,"output_sha256":"b"*64,"judge_record_ref":"fixture:judge"}
    rb={"state":"VERIFIED_LEDGER_READBACK","verified":True,"persisted":True,
        "effect_authority":False,"receipt_ref":"fixture:original","candidate_sha256":digest(receipt),
        "execution_id":receipt["execution_id"],"receipt_sha256":"a"*64,
        "composition_sha256":"b"*64,"subject_type":"FIXTURE_JUDGMENT","subject_ref":"fixture:subject",
        "source_head_sha":"c"*40}
    d={"schema_version":"LF_HARNESS_JUDGE_AUDIT_DECISION_CANDIDATE_V1",
       "disposition":"AUDIT_REQUIRED","selected":True,"effect_authority":False,
       "receipt_ref":rb["receipt_ref"],"receipt_candidate_sha256":digest(receipt)}
    d["decision_sha256"]=digest(d)
    ctx={"verified":True,"currentness_verified":True,"capability_code":"INDEPENDENT_ASSURANCE",
         "manifest_sha256":"d"*64,"subject_receipt_id":rb["receipt_ref"],
         "audit_decision_sha256":d["decision_sha256"],"reviewer_execution_id":"fixture:reviewer",
         "audit_decision_readback_verified":True,"audit_decision_receipt_ref":"fixture:selection",
         "required_dimensions":["fixture:criterion"]}
    common={"execution_id":ctx["reviewer_execution_id"],"capability_code":"INDEPENDENT_ASSURANCE",
        "gate_code":"INDEPENDENT_REVIEW","verification_state":"VERIFIED",
        "subject_type":rb["subject_type"],"subject_ref":rb["subject_ref"],
        "subject_sha256":digest(receipt),"source_head_sha":rb["source_head_sha"]}
    record=dict(common,receipt_kind="REVIEW_DECISION",receipt_id="fixture:record",receipt_sha256="e"*64,
                receipt_payload={"verdict":review,"semantic_step_sha256":"f"*64,"evidence_refs":["fixture:evidence"]},
                verification_payload={"semantic_step_sha256":"f"*64,
                    "producer_execution_id":receipt["execution_id"],"reviewer_execution_id":ctx["reviewer_execution_id"]})
    final=dict(common,receipt_kind="INDEPENDENT_REVIEW_RECEIPT",receipt_id="fixture:final",receipt_sha256="1"*64,
                receipt_payload={"verdict":review,"review_record_receipt_id":record["receipt_id"],
                    "evidence_refs":["fixture:evidence"],"next_gate":"AUTHORITY_READBACK"},
                verification_payload={"review_record_receipt_id":record["receipt_id"],
                    "producer_execution_id":receipt["execution_id"],"reviewer_execution_id":ctx["reviewer_execution_id"]})
    review_rb={"verified":True,"receipt_digests_recomputed":True,"completion_verified":True,
               "audit_decision_sha256":d["decision_sha256"],"audit_decision_receipt_ref":ctx["audit_decision_receipt_ref"],
               "capability_manifest_sha256":ctx["manifest_sha256"],"independence_state":"INDEPENDENT",
               "independence_evidence_ref":"fixture:independence","decision_row":record,"final_row":final,
               "reviewer_execution":{"execution_id":ctx["reviewer_execution_id"],"status":"COMPLETED",
                   "operation_code":"REVISION_INDEPENDIENTE_ESTRATEGIA_LF",
                   "target_type":rb["subject_type"],"target_code":rb["subject_ref"],
                   "manifest":{"subject_receipt_id":rb["receipt_ref"],"subject_sha256":digest(receipt),
                       "capability_manifest_sha256":ctx["manifest_sha256"],"review_required":True,
                       "source_head_sha":rb["source_head_sha"],"producer_execution_id":receipt["execution_id"],
                       "required_dimensions":ctx["required_dimensions"]}}}
    return dict(receipt_candidate=receipt,trusted_receipt_readback=rb,audit_decision=d,
                trusted_review_context=ctx,trusted_review_readback=review_rb)


class NativeAuditDurableBinding(unittest.TestCase):
    def test_existing_ledger_exact_crossbind_and_audit_subject(self):
        import copy
        from native_evaluation_consumer import (prepare_judgment_anchor, accept_judgment_anchor,
                                                prepare_independent_audit_subject, resolve_judge_audit)
        x=judgment_fixture()
        judged=accept_judgment(pinned_composition_inputs=x["pinned_composition_inputs"],
            frozen_subject=x["trusted_output"], trusted_provenance=x["trusted_provenance"],
            trusted_evidence=x["trusted_evidence"], native_response={k:x["native_result"][k]
                for k in ("independent_review_claimed","verdict","results")})
        r=judged["receipt_candidate"]
        route={"verified":True,"producer_execution_id":r["execution_id"],"producer_status":"IN_PROGRESS",
               "ledger_execution_id":"fixture:ledger-exec","ledger_status":"IN_PROGRESS",
               "ledger_capability_code":"EVIDENCE_LEDGER","ledger_current_binding_verified":True,
               "dispatch_receipt_ref":"fixture:dispatch","producer_orchestrator_execution_id":"fixture:orch",
               "ledger_orchestrator_execution_id":"fixture:orch","producer_plan_digest":"a"*64,
               "ledger_plan_digest":"a"*64,"evaluation_plan_sha256":r["plan_sha256"],
               "producer_capability_code":"FIXTURE_PRODUCER","gate_code":"FIXTURE_GATE",
               "receipt_kind":"FIXTURE_JUDGMENT","subject_type":"OPAQUE_FIXTURE",
               "subject_ref":"fixture:subject","authority_ref":"fixture:authority","resolver_id":"fixture:resolver",
               "provider":"FIXTURE_PROVIDER","provider_ref":"fixture:provider",
               "verification_method":"FIXTURE_METHOD","subject_and_resolver_binding_verified":True}
        proof={"verified":True,"execution_id":r["execution_id"],"judge_record_ref":r["judge_record_ref"],
               "candidate_sha256":digest(r),"provider_ref":route["provider_ref"],
               "resolver_id":route["resolver_id"],"subject_ref":route["subject_ref"],"source_head_sha":"b"*40,
               "verification_payload":{"provider_readback_verified":True,"digest_recomputed":True}}
        def prepare(rt=route, pf=proof):
            return prepare_judgment_anchor(receipt_candidate=r,trusted_route=rt,trusted_provider_readback=pf)
        self.assertEqual(prepare(dict(route,ledger_plan_digest="c"*64))["code"],"LEDGER_CROSSBIND_REQUIRED")
        self.assertEqual(prepare(dict(route,ledger_current_binding_verified=False))["code"],"LEDGER_CROSSBIND_REQUIRED")
        self.assertEqual(prepare(pf=dict(proof,candidate_sha256="c"*64))["code"],"LEDGER_PROVIDER_READBACK_REQUIRED")
        p=prepare()
        self.assertEqual(p["state"],"ANCHOR_REQUEST_PREPARED")
        self.assertTrue(p["next_contract"]["continuity_required"])
        self.assertFalse(p["next_contract"]["terminal_response_allowed"])
        self.assertFalse(p["next_contract"]["user_action_required"])
        self.assertIn("no termines en un resumen",p["next_contract"]["instruction"])
        for section in ("PREVENCIÓN APLICABLE", "GENERALIDAD", "INTEGRACIÓN MATERIAL",
                        "REGRESIÓN SEMÁNTICA", "EVIDENCIA DE ESTADO", "APRENDIZAJE PREVENTIVO", "PERSISTENCIA MÍNIMA"):
            self.assertIn(section,p["next_contract"]["instruction"])
        for required in ("REVISION_CRITICA_DE_EXIGENCIA","SALIDA_D07_ACCIONABLE","CONTROL_SALIDA_D06",
                         "protección equivalente","nuevo mandato compatible","diagnóstico confirmado o provisional",
                         "No confundas una plantilla","rechaza cierre o suspensión"):
            self.assertIn(required,p["next_contract"]["instruction"])
        for required in ("COMPATIBILIDAD_PREVIA_AL_CAMBIO","VERSIONED_CONTRACT_BOUNDARY",
                         "GOVERNED_ACTIVATION_CUTOVER","no en cada ejecución ordinaria",
                         "consumidor previo intacto","conserva revisión vigente y pines",
                         "No agregues requisitos retroactivos","bloquea la activación de ese cambio",
                         "solo por contrato y riesgo justificados","No eximas controles vigentes de seguridad",
                         "decisión competente explícita","No declares el gate activo"):
            self.assertIn(required,p["next_contract"]["instruction"])
        self.assertIn("una prueba aislada no acredita consumo real",p["next_contract"]["instruction"])
        self.assertIn("no declares propuesta como regla activa",p["next_contract"]["instruction"].replace("\n"," ").replace("declares  propuesta","declares propuesta"))
        for required in ("LOTE COMPLETO", "CI EN CURSO", "ALCANCE:", "SIGUIENTE CONTRATO",
                         "Nunca PENDIENTE", "sin progreso material verificable"):
            self.assertIn(required,p["next_contract"]["instruction"])
        # The same operational contract must carry the published generic anti-stop rules.
        for required in ("NO_LOGS_WHILE_IN_PROGRESS", "NO_YIELD_ON_RUNNING_CI_OR_OPEN_CLAIM",
                         "WORK_WHILE_CI_RUNS", "NO_PENDING_CLOSURE_AND_AUTO_MERGE",
                         "HTTP 404 prematuro no acredita bloqueo", "SUSPENDED_WAITING_DEPENDENCY",
                         "sin trabajo independiente elegible sigue consultando",
                         "BLOCKED_* acreditado", "mandato padre incompleto",
                         "preflight de cola acreditados", "sin merge directo",
                         "skipped no habilita merge"):
            self.assertIn(required, p["next_contract"]["instruction"])
        self.assertFalse(p["next_contract"]["effect_authority"])
        self.assertTrue(p["next_contract"]["continue_independent_work"])
        self.assertFalse(p["persisted"])
        a=p["arguments"]
        self.assertEqual(a["p_subject_sha256"],digest(r))
        self.assertEqual(a["p_actor_execution_id"],route["ledger_execution_id"])
        result={"schema_version":"LF_EVIDENCE_LEDGER_ANCHOR_RESULT_V1","decision":"ANCHORED",
                "receipt_id":"fixture:receipt","receipt_sha256":"c"*64,"composition_sha256":"d"*64,
                "verification_state":"VERIFIED","execution_id":r["execution_id"],
                "capability_code":route["producer_capability_code"],"gate_code":route["gate_code"]}
        row={k[2:]:copy.deepcopy(v) for k,v in a.items() if k not in {"p_actor_execution_id"}}
        row.update(receipt_id=result["receipt_id"],receipt_sha256=result["receipt_sha256"],
                   created_by_execution_id=a["p_actor_execution_id"])
        row["receipt_payload"]["composition_sha256"]=result["composition_sha256"]
        readback={"verified":True,"receipt_digest_recomputed":True,"composition_digest_recomputed":True,"row":row}
        def accept(rb=readback, res=result):
            return accept_judgment_anchor(prepared=p,trusted_anchor_result=res,trusted_row_readback=rb)
        self.assertEqual(accept(dict(readback,receipt_digest_recomputed=False))["code"],"LEDGER_EXACT_READBACK_REQUIRED")
        bad=copy.deepcopy(readback);bad["row"]["subject_ref"]="fixture:foreign"
        self.assertEqual(accept(bad)["code"],"LEDGER_READBACK_BINDING_MISMATCH")
        verified=accept()
        self.assertTrue(verified["persisted"])
        self.assertEqual(verified["next_contract"]["action"],"CONTINUE_CANONICAL_NEXT_CONTRACT")
        self.assertEqual(accept(res=dict(result,decision="IDEMPOTENT_REPLAY"))["receipt_ref"],verified["receipt_ref"])
        mat={"schema_version":"LF_HARNESS_JUDGE_AUDIT_POLICY_V1","version":"fixture","scope":"fixture:scope",
             "rates_bps":{"routine":500,"new_revision":2000,"mandatory":10000},
             "minimum_sample":None,"routine_budget_units":None}
        policy={"verified":True,"policy_ref":"fixture:policy","policy_sha256":digest(mat),"material":mat}
        occ={"verified":True,"assigned_before_judgment":True,"scope":mat["scope"],
             "execution_id":r["execution_id"],"plan_sha256":r["plan_sha256"],
             "judge_record_ref":r["judge_record_ref"],"judge_revision_sha256":"e"*64,
             "occurrence_id":"fixture:occurrence","occurrence_ref":"fixture:occurrence",
             "new_revision":False,"high_risk":True,"disputed":False,"confirmed_error":False,"mandatory_control":False}
        def audit(rb):
            return resolve_judge_audit(receipt_candidate=r,trusted_receipt_readback=rb,
                trusted_policy=policy,trusted_occurrence=occ,trusted_sampling_frame={})
        self.assertEqual(audit({"verified":True,"receipt_ref":"fixture:receipt","execution_id":r["execution_id"],
                                "candidate_sha256":digest(r)})["code"],"AUDIT_RECEIPT_READBACK_REQUIRED")
        d=audit(verified)
        self.assertEqual(d["disposition"],"AUDIT_REQUIRED")
        self.assertFalse(d["audit_executed"])
        ctx={"verified":True,"currentness_verified":True,"capability_code":"INDEPENDENT_ASSURANCE",
             "manifest_sha256":"f"*64,"subject_receipt_id":verified["receipt_ref"],
             "audit_decision_sha256":d["decision_sha256"],"reviewer_execution_id":"fixture:reviewer",
             "audit_decision_readback_verified":True,"audit_decision_receipt_ref":"fixture:decision",
             "required_dimensions":["fixture:criterion"]}
        def subject(cx=ctx, dec=d):
            return prepare_independent_audit_subject(receipt_candidate=r,trusted_receipt_readback=verified,
                                                   audit_decision=dec,trusted_review_context=cx)
        self.assertEqual(subject(dict(ctx,reviewer_execution_id=r["execution_id"]))["code"],"AUDIT_REVIEW_AUTHORITY_UNRESOLVED")
        self.assertEqual(subject(dict(ctx,required_dimensions=[]))["code"],"AUDIT_REVIEW_AUTHORITY_UNRESOLVED")
        self.assertEqual(subject(dict(ctx,audit_decision_readback_verified=False))["code"],"AUDIT_REVIEW_AUTHORITY_UNRESOLVED")
        self.assertEqual(subject(dec=dict(d,receipt_ref="fixture:foreign"))["code"],"AUDIT_SELECTION_BINDING_REQUIRED")
        out=subject()
        self.assertEqual(out["state"],"SUBJECT_PREPARED")
        self.assertEqual(out["subject"]["subject_type"],route["subject_type"])
        self.assertEqual(out["subject"]["subject_sha256"],digest(r))
        self.assertFalse(out["audit_executed"])
        self.assertFalse(out["effect_authority"])


    def test_audit_readback_drives_original_verdict_and_refuses_forged_chain(self):
        import copy
        from native_evaluation_consumer import accept_independent_audit_readback
        for original, review, action in (("PASS","PASS","CONTINUE_CANONICAL_NEXT_CONTRACT"),
                ("FAIL","PASS","RESOLVE_REPAIR_AUTHORITY"),("BLOCKED","PASS","RESOLVE_MISSING_EVIDENCE"),
                ("PASS","FAIL","RECONCILE_DISPUTED_JUDGMENT"),("FAIL","FAIL","RECONCILE_DISPUTED_JUDGMENT")):
            with self.subTest(original=original,review=review):
                out=accept_independent_audit_readback(**audit_readback_fixture(original,review))
                self.assertEqual(out["state"],"VERIFIED_AUDIT_READBACK")
                self.assertEqual(out["next_contract"]["action"],action)
                self.assertFalse(out["next_contract"]["terminal_response_allowed"])
                self.assertFalse(out["effect_authority"])
                self.assertIsNone(out["false_pass"])
                self.assertIsNone(out["false_fail"])
                if original=="FAIL" and review=="PASS":
                    recovery=out["next_contract"]["recovery_context"]
                    self.assertEqual(recovery["action"],"RESOLVE_CAUSE_REUSE_AND_RESUBMIT")
                    self.assertEqual(recovery["audit_receipt_ref"],out["review_receipt_ref"])
                    self.assertEqual(recovery["original_receipt_ref"],out["original_receipt_ref"])
                    self.assertTrue(recovery["requires_current_refusal"])
                    self.assertFalse(recovery["effect_authority"])
                else:
                    self.assertNotIn("recovery_context",out["next_contract"])
        for field, value, code in (("independence_state","UNPROVEN","AUDIT_REVIEW_PROVENANCE_UNATTESTED"),
                ("audit_decision_sha256","9"*64,"AUDIT_REVIEW_PROVENANCE_UNATTESTED"),
                ("receipt_digests_recomputed",False,"AUDIT_REVIEW_COMPLETION_UNATTESTED")):
            args=audit_readback_fixture()
            args["trusted_review_readback"][field]=value
            out=accept_independent_audit_readback(**args)
            self.assertEqual(out["code"],code)
            self.assertFalse(out["audit_executed"])
        self.assertEqual(accept_independent_audit_readback(**audit_readback_fixture("UNKNOWN"))["code"],"AUDIT_RECEIPT_INVALID")
        args=audit_readback_fixture()
        args["trusted_review_readback"]["final_row"]["receipt_payload"]["review_record_receipt_id"]="fixture:foreign"
        self.assertEqual(accept_independent_audit_readback(**args)["code"],"AUDIT_REVIEW_RECEIPT_CHAIN_INVALID")
        args=audit_readback_fixture()
        args["trusted_review_readback"]["reviewer_execution"]["manifest"]["subject_receipt_id"]="fixture:foreign"
        self.assertEqual(accept_independent_audit_readback(**args)["code"],"AUDIT_REVIEW_SUBJECT_MISMATCH")



class NativeAuditMeasurement(unittest.TestCase):
    def test_separate_denominators_and_no_unverified_ground_truth(self):
        from native_evaluation_consumer import measure_judge_audit
        def item(n, original, corrected, targeted=False):
            receipt={"schema_version":"LF_NATIVE_EVALUATION_RECEIPT_CANDIDATE_V1",
                     "execution_id":"fixture:execution","verdict":original,"effect_authority":False,
                     "plan_sha256":"a"*64,"output_sha256":"b"*64}
            d={"selected":True,"disposition":"AUDIT_REQUIRED","receipt_candidate_sha256":digest(receipt),
               "judge_revision_sha256":"c"*64,"policy_sha256":"d"*64,
               "occurrence_ref":"fixture:"+str(n),"receipt_ref":"fixture:original:"+str(n),
               "stratum":"mandatory" if targeted else "routine",
               "selection_class":"MANDATORY_TARGETED" if targeted else "RANDOM_STRATIFIED",
               "representative_random_draw":not targeted,"mandatory":targeted}
            d["decision_sha256"]=digest(d)
            a={"verified":True,"independence_state":"INDEPENDENT","original_receipt_ref":d["receipt_ref"],
               "audit_decision_sha256":d["decision_sha256"],"execution_id":receipt["execution_id"],
               "plan_sha256":receipt["plan_sha256"],"output_sha256":receipt["output_sha256"],
               "adjudication_receipt_ref":"fixture:adjudication:"+str(n),"audit_receipt_ref":"fixture:audit:"+str(n),
               "independence_evidence_ref":"fixture:independent","corrected_verdict":corrected}
            return {"receipt_candidate":receipt,"audit_decision":d,"trusted_adjudication_readback":a}
        a=item(1,"PASS","FAIL")
        b=item(2,"FAIL","PASS")
        c=item(3,"PASS","PASS")
        d=item(4,"PASS","FAIL",True)
        e=item(5,"FAIL","PASS")
        e["trusted_adjudication_readback"]["output_sha256"]="e"*64
        out=measure_judge_audit(observations=[a,b,c,d,e,a])
        self.assertEqual(out["excluded_or_duplicate"],2)
        random=next(x for x in out["groups"] if x["selection_class"]=="RANDOM_STRATIFIED")
        targeted=next(x for x in out["groups"] if x["selection_class"]=="MANDATORY_TARGETED")
        self.assertEqual((random["false_pass"],random["audited_original_pass"]),(1,2))
        self.assertEqual((random["false_fail"],random["audited_original_fail"]),(1,1))
        self.assertEqual(random["observed_false_pass_rate"],.5)
        self.assertEqual(targeted["false_pass"],1)
        self.assertIsNone(targeted["observed_false_fail_rate"])
        self.assertFalse(out["population_accuracy_established"])




class ReceiptAndBenchmark(unittest.TestCase):
    def test_paginated_receipt_and_source_binding(self):
        import runpy,os
        from unittest.mock import patch
        from native_evaluation_consumer import consume_ci_specialized_receipt
        script=Path(__file__).resolve().parents[4]/"scripts/lf_profile_native_resume.py"
        with patch.dict(os.environ,{"LF_PROFILE_EDGE_URL":"http://127.0.0.1:1"}):
            m=runpy.run_path(str(script),run_name="ci_receipt_fixture")
        head="a"*40;repo="fixture/repo";rid=42;attempt=2
        jobs=[{"id":i,"name":"other-"+str(i),"run_id":rid,"head_sha":head,"run_attempt":attempt,
               "status":"completed","conclusion":"success"} for i in range(1,102)]
        jobs[-1]["name"]="fixture exact receipt"
        def api(path,*args):
            if "/jobs?" in path:
                self.assertIn("per_page=100",path);self.assertIn("--paginate",args)
                return [{"total_count":101,"jobs":jobs[:100]},{"total_count":101,"jobs":jobs[100:]}]
            return {"id":rid,"head_sha":head,"run_attempt":attempt,"status":"completed"}
        marker="RECEIPT="
        receipt=m["github_actions_read_receipt"](api,lambda job_id:marker+'{"fixture_only":true,"effect_authority":false}',
            repository=repo,run_id=rid,head_sha=head,job_name=jobs[-1]["name"],marker=marker)
        self.assertEqual(receipt["pages"],2);self.assertEqual(receipt["jobs_read"],101)
        self.assertEqual(receipt["job_id"],101)
        out=consume_ci_specialized_receipt(receipt,repository=repo,head_sha=head,run_id=rid,job_name=jobs[-1]["name"],marker=marker)
        self.assertFalse(out["native_execution_attested"])
        with self.assertRaisesRegex(ValueError,"CI_RECEIPT_PAGINATION_INCOMPLETE"):
            m["github_actions_read_receipt"](lambda p,*a:api(p,*a)[:1] if "/jobs?" in p else api(p,*a),
                lambda _: "",repository=repo,run_id=rid,head_sha=head,job_name=jobs[-1]["name"],marker=marker)
        with self.assertRaisesRegex(ValueError,"CI_SPECIALIZED_RECEIPT_INVALID"):
            consume_ci_specialized_receipt(receipt,repository=repo,head_sha="b"*40,run_id=rid,job_name=jobs[-1]["name"],marker=marker)
        artifact_name="fixture-"+head
        artifact={"id":102,"name":artifact_name,"expired":False,"digest":"sha256:"+"c"*64,
                  "workflow_run":{"id":rid,"head_sha":head}}
        def active_api(path,*args):
            if "/artifacts?" in path:return [{"total_count":1,"artifacts":[artifact]}]
            if "/jobs?" in path:return api(path,*args)
            return {"id":rid,"head_sha":head,"run_attempt":attempt,"status":"in_progress"}
        payload={"fixture_only":True,"effect_authority":False,"head_sha":head,"run_id":rid,"run_attempt":attempt}
        def no_log(_):raise AssertionError("active workflow cannot read terminal logs")
        active=m["github_actions_read_receipt"](active_api,no_log,repository=repo,run_id=rid,head_sha=head,
            job_name=jobs[-1]["name"],marker=marker,artifact_name=artifact_name,read_artifact=lambda _:payload)
        self.assertEqual(active["source"],"EXACT_SHA_ARTIFACT")
        self.assertEqual(consume_ci_specialized_receipt(active,repository=repo,head_sha=head,run_id=rid,
            job_name=jobs[-1]["name"],marker=marker)["state"],"ISOLATED_CI_RECEIPT_VERIFIED")
        with self.assertRaisesRegex(ValueError,"CI_RECEIPT_ARTIFACT_CONTENT_MISMATCH"):
            m["github_actions_read_receipt"](active_api,no_log,repository=repo,run_id=rid,head_sha=head,
                job_name=jobs[-1]["name"],marker=marker,artifact_name=artifact_name,
                read_artifact=lambda _:dict(payload,run_attempt=3))
        with self.assertRaisesRegex(ValueError,"CI_RECEIPT_TERMINAL_LOG_UNAVAILABLE_USE_ARTIFACT"):
            m["github_actions_read_receipt"](active_api,no_log,repository=repo,run_id=rid,head_sha=head,
                job_name=jobs[-1]["name"],marker=marker)
        rows=[{"execution_id":"fixture","attempt_id":1,"telemetry_source":"ESTIMATED","harness_overhead_ms":1.2,"tokens_out":120},
            {"execution_id":"fixture","attempt_id":2,"telemetry_source":"MEASURED","worker_ms":0,"tokens_in":0,
             "judge_ms":2,"judge_tokens_out":8,"artifact_equal_to_reuse_source":True}]
        summary=m["summarize_attempt_telemetry"](execution_id="fixture",trusted_attempts=rows)
        self.assertEqual(summary["attempt_count"],2)
        self.assertIsNone(summary["groups"]["ESTIMATED"]["fields"]["judge_ms"]["sum"])
        self.assertEqual(summary["groups"]["MEASURED"]["fields"]["worker_ms"]["sum"],0)
        self.assertEqual(summary["groups"]["MEASURED"]["reuse_matches"],1)
        with self.assertRaisesRegex(ValueError,"ATTEMPT_TELEMETRY_IDENTITY_INVALID"):
            m["summarize_attempt_telemetry"](execution_id="fixture",trusted_attempts=rows+rows[:1])

    def test_semantic_benchmark_denominators_and_exact_identity(self):
        from native_evaluation_consumer import measure_specialized_benchmark
        rev="a"*64;material={"subject":"fixture"};subject=digest(material);cases=[];obs=[]
        for n,(expected,observed) in enumerate((("FAIL","PASS"),("PASS","FAIL"),("PASS","PASS"),("FAIL","BLOCKED"))):
            case_ref="fixture:"+str(n)
            oracle={"expected_verdict":expected}
            case={"case_ref":case_ref,"judge_revision_sha256":rev,"subject_sha256":subject,"subject":material,
                "oracle_ref":case_ref+":oracle","oracle":oracle,"oracle_sha256":digest(oracle),"fixture_only":True}
            judgment={"verdict":observed,"subject_sha256":subject,"judge_revision_sha256":rev,
                "case_ref":case_ref,"oracle_sha256":case["oracle_sha256"]}
            observation={**{k:case[k] for k in ("case_ref","judge_revision_sha256","subject_sha256","oracle_sha256","fixture_only")},
                "observed_verdict":observed,"judgment_ref":case_ref+":judge","judgment":judgment,
                "judgment_sha256":digest(judgment)}
            cases.append(case);obs.append(observation)
        x=measure_specialized_benchmark(trusted_cases=cases,trusted_observations=obs+[obs[0]])
        g=x["groups"][0]
        self.assertEqual((g["false_pass"],g["false_fail"],g["blocked"]),(1,1,1))
        self.assertEqual((g["false_pass_rate"],g["false_fail_rate"]),(1.0,.5))
        self.assertEqual(x["excluded"],1);self.assertFalse(x["population_accuracy_established"])
        self.assertEqual(measure_specialized_benchmark(trusted_cases=cases,trusted_observations=[])["missing_cases"],4)
        bad=dict(obs[0],subject_sha256="c"*64)
        self.assertEqual(measure_specialized_benchmark(trusted_cases=cases,trusted_observations=[bad])["excluded"],1)

    def test_frozen_specialist_source_benchmark_readback(self):
        import json
        from native_evaluation_consumer import measure_specialized_benchmark
        path=Path(__file__).with_name("harness_specialized_benchmark_candidate_v1.json")
        p=json.loads(path.read_text(encoding="utf-8"))
        self.assertFalse(p["effect_authority"])
        self.assertFalse(p["operational_execution_attested"])
        self.assertTrue(p["fixture_only"])
        self.assertTrue(all(x["oracle_ref"]==p["source"]["contract_ref"] for x in p["cases"]))
        self.assertTrue(all(x["judgment_ref"]==p["observations_ref"] for x in p["observations"]))
        self.assertTrue(all(x["judge_revision_sha256"]==p["source"]["judge_revision_sha256"] for x in p["cases"]+p["observations"]))
        x=measure_specialized_benchmark(trusted_cases=p["cases"],trusted_observations=p["observations"])
        self.assertEqual(x["expected_cases"],len(p["cases"]))
        self.assertEqual(x["observed_cases"],len(p["cases"]))
        self.assertEqual(x["excluded"],0)
        self.assertEqual(x["missing_cases"],0)
        self.assertEqual(len(x["groups"]),1)
        g=x["groups"][0]
        self.assertGreater(g["expected_pass"],0)
        self.assertGreater(g["expected_fail"],0)
        self.assertEqual(g["false_pass"],0)
        self.assertEqual(g["false_fail"],0)
        self.assertEqual(g["blocked"],0)
        self.assertFalse(x["population_accuracy_established"])
        print("LF_HARNESS_D09_1_REASONED_BENCHMARK_PASS "+json.dumps({k:v for k,v in x.items() if k!="next_contract"},sort_keys=True))

    def test_historical_receipt_individual_job_even_if_other_job_failed(self):
        import os,runpy
        from unittest.mock import patch
        script=Path(__file__).resolve().parents[4]/"scripts/lf_profile_native_resume.py"
        with patch.dict(os.environ,{"LF_PROFILE_EDGE_URL":"http://127.0.0.1:1"}):
            m=runpy.run_path(str(script),run_name="historical_receipt_fixture")
        head="a"*40
        def api(path,*args):
            self.assertIn("--paginate",args)
            self.assertIn(head,path)
            return [{"total_count":2,"workflow_runs":[
                {"id":4,"head_sha":head,"workflow_id":7,"status":"completed","conclusion":"failure"},
                {"id":5,"head_sha":head,"workflow_id":7,"status":"in_progress","conclusion":None}]}]
        self.assertEqual(m["github_actions_find_run"](api,repository="fixture/repo",workflow_id=7,head_sha=head),4)

if __name__ == "__main__":
    unittest.main()
