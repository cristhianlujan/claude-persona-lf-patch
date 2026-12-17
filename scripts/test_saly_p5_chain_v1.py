"""Tests for the SALY P5 chain library: one text request -> existing chain -> one checked image prompt.

The stored run answers were written by Claude in each stage role for this test, not by GPT
(see "authorship" in the state file). The controls that check them are the real ones.
"""
import copy
import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import saly_p5_chain_v1 as run  # noqa: E402
from saly_creative_blueprint_handoff_v1 import seal  # noqa: E402

STATE = ROOT / "sandbox_runs/saly_v04_final/saly_p5_run_v1_convenio_state.json"
REQUEST = ("Crea una pieza para trabajadores de empresas con convenio: que sepan que pueden pedir "
           "parte de su sueldo ya trabajado antes del día de pago, desde la app SALY.")


def state():
    return json.loads(STATE.read_text(encoding="utf-8"))


def cut(s, answers=None, attempts=None):
    s = copy.deepcopy(s)
    if answers is not None:
        s["answers"] = {k: v for k, v in s["answers"].items() if k in answers}
    if attempts is not None:
        s["attempts"] = attempts
    return s


class P5RunTest(unittest.TestCase):
    def test_request_is_the_only_input(self):
        order = run.order_from_request(REQUEST)
        self.assertEqual(order["commercial_order"]["objective"], REQUEST)
        self.assertEqual(order["schema_version"], "SALY_OBJECTIVE_CHAIN_ORDER_V2")
        self.assertIn("company_profile", order)
        with self.assertRaisesRegex(ValueError, "P5_REQUEST_TEXT"):
            run.order_from_request("x" * 181)
        step = run.replay(run.start(REQUEST))
        self.assertEqual(step["stage"], "COPY")
        self.assertEqual(step["request"]["payload"]["order"]["objective"], REQUEST)
        self.assertIn("company", step["request"]["payload"])

    def test_stages_in_order(self):
        s = state()
        self.assertEqual(s["request"], REQUEST)
        seen = [run.replay(cut(s, answers=run.ANSWER_KEYS[:i], attempts=[]))["stage"] for i in range(6)]
        self.assertEqual(seen, ["COPY", "LANGUAGE_REVIEW", "STRATEGY", "ART_EXPLORATION_V3",
                                "ART_SELECTION_V3", "ART_BLUEPRINT"])
        first = [{"art_response": s["attempts"][0]["art_response"]}]
        self.assertEqual(run.replay(cut(s, attempts=first))["stage"], "SPECIALIZED_REVIEW")
        back = run.replay(cut(s, attempts=s["attempts"][:1]))
        self.assertEqual((back["stage"], back["attempt"]), ("ART_BLUEPRINT", 2))
        self.assertIn("text_density", back["request"]["payload"]["judge_findings"])

    def test_full_run_gives_checked_prompt(self):
        step = run.replay(state())
        self.assertEqual(step["stage"], "IMAGE_PROMPT")
        r = step["result"]
        self.assertEqual(r, seal(r["payload"]))
        p = r["payload"]
        self.assertEqual(p["target"], "GPT_NATIVE_IMAGE_GENERATOR")
        reviewed = state()["answers"]["language_review_response"]["copy"]
        self.assertEqual(sorted(p["texts"]), sorted(reviewed.values()))
        for t in reviewed.values():
            self.assertIn(f"«{t}»", p["prompt"])
        self.assertEqual(p["checks"]["forbidden_terms"], [])
        self.assertEqual(p["checks"]["internal_names"], [])
        self.assertIn("1080 × 1350 px", p["prompt"])
        self.assertIn("84 px", p["prompt"])  # judge's correction reached the prompt
        self.assertEqual(p["logo_attachment"]["asset_id"], 9)
        self.assertFalse(p["render_executed"])
        print("SALY_P5_RUN_PROMPT_CHARS=" + str(p["checks"]["chars"]))

    def test_failing_answer_is_not_stored(self):
        s = cut(state(), answers=[], attempts=[])
        before = copy.deepcopy(s)
        good = state()["answers"]["copy_response"]
        bad = copy.deepcopy(good)
        bad["copy"]["badge"] = "-48% en costos"
        with self.assertRaisesRegex(ValueError, "COPY_UNSUPPORTED_FIGURE"):
            run.answer(s, bad)
        self.assertEqual(s, before)
        bad = copy.deepcopy(good)
        bad["request_sha256"] = "0" * 64
        with self.assertRaisesRegex(ValueError, "COPY_RESPONSE_BINDING"):
            run.answer(s, bad)
        self.assertEqual(run.answer(s, good)["stage"], "LANGUAGE_REVIEW")
        self.assertEqual(s["answers"], {"copy_response": good})

    def test_no_answer_after_finish(self):
        s = state()
        with self.assertRaisesRegex(ValueError, "P5_RUN_FINISHED"):
            run.answer(s, {})

    def test_language_review_return_stops(self):
        s = cut(state(), answers=run.ANSWER_KEYS[:1], attempts=[])
        lr = run.replay(s)["request"]
        c = lr["payload"]["copy"]
        ret = {"schema": "SALY_CREATIVE_LANGUAGE_REVIEW_RESPONSE_V1", "request_sha256": lr["sha256"],
               "reading": "No se entiende.", "verdict": "RETURN_TO_COPY", "copy": dict(c), "pending": [],
               "issues": [{"slot": "headline", "original": c["headline"], "problem": "Ángulo equivocado.",
                           "kind": "CLARITY", "revised": c["headline"]}]}
        with self.assertRaisesRegex(ValueError, "LANGUAGE_REVIEW_RETURNED_TO_COPY"):
            run.answer(s, ret)

    def test_candidate_copy_return_and_correction(self):
        legacy = state()
        s = run.start(REQUEST, recovery=True)
        good = legacy["answers"]["copy_response"]
        run.answer(s, good)
        lr = run.replay(s)["request"]
        c = lr["payload"]["copy"]
        ret = {"schema": "SALY_CREATIVE_LANGUAGE_REVIEW_RESPONSE_V1", "request_sha256": lr["sha256"],
               "reading": "El ángulo necesita claridad.", "verdict": "RETURN_TO_COPY", "copy": dict(c),
               "pending": [], "issues": [{"slot": "headline", "original": c["headline"],
               "problem": "Ángulo equivocado.", "kind": "CLARITY", "revised": c["headline"]}]}
        back = run.answer(s, ret)
        self.assertEqual(back["stage"], "COPY")
        self.assertEqual(len(s["copy_history"]), 1)
        self.assertEqual(s["copy_history"][0]["language_review_response"], ret)
        self.assertEqual(back["request"]["payload"]["review_response"], ret)
        wrap = {"schema": "SALY_P5_COPY_CORRECTION_RESPONSE_V1",
                "request_sha256": back["request"]["sha256"], "copy_response": copy.deepcopy(good)}
        before = copy.deepcopy(s)
        with self.assertRaisesRegex(ValueError, "P5_COPY_CORRECTION_NO_PROGRESS"):
            run.answer(s, wrap)
        self.assertEqual(s, before)
        wrap["copy_response"]["copy"]["headline"] = "Adelanta parte de tu sueldo"
        wrong = copy.deepcopy(wrap)
        wrong["request_sha256"] = "0" * 64
        with self.assertRaisesRegex(ValueError, "P5_COPY_CORRECTION_BINDING"):
            run.answer(s, wrong)
        self.assertEqual(s, before)
        next_review = run.answer(s, wrap)
        self.assertEqual(next_review["stage"], "LANGUAGE_REVIEW")
        self.assertEqual(next_review["request"]["payload"]["copy"]["headline"], "Adelanta parte de tu sueldo")
        self.assertEqual(len(s["copy_history"]), 1)

    def test_candidate_third_art_failure_retains_terminal(self):
        fixture = state()
        s = cut(fixture, attempts=[])
        s.update(schema=run.RECOVERY_STATE, copy_history=[], copy_correction=None)
        # Deterministic regression using fixture judgments, not a native creative run.
        for attempt in range(1, 4):
            pending = run.replay(s)
            self.assertEqual((pending["stage"], pending["attempt"]), ("ART_BLUEPRINT", attempt))
            art = copy.deepcopy(fixture["attempts"][0 if attempt == 1 else 1]["art_response"])
            judge = run.answer(s, art)
            self.assertEqual((judge["stage"], judge["attempt"]), ("SPECIALIZED_REVIEW", attempt))
            review = copy.deepcopy(fixture["attempts"][0 if attempt == 1 else 1]["review_response"])
            review["request_sha256"] = judge["request"]["sha256"]
            facet = review["criteria"]["VIS-D01.01"][0]
            facet.update(status="ADJUST", evidence="Defecto material de prueba en titular y acción.",
                         action="Corregir jerarquía del titular; conservar el copy.")
            nxt = run.answer(s, review)
            if attempt < 3:
                self.assertEqual(nxt["stage"], "ART_BLUEPRINT")
        self.assertEqual(nxt["stage"], "BLOCKED")
        self.assertEqual(nxt["result"]["payload"]["reason"], "BLUEPRINT_REVIEW_EXHAUSTED")
        self.assertEqual(len(nxt["result"]["payload"]["evidence"]["payload"]["receipts"]), 3)
        self.assertEqual(run.replay(s), nxt)
        with self.assertRaisesRegex(ValueError, "P5_RUN_FINISHED"):
            run.answer(s, {})

    def test_candidate_native_handoff_requires_exact_replay(self):
        import saly_p5_executor_v1 as executor
        s = state()
        s.update(schema=run.RECOVERY_STATE, copy_history=[], copy_correction=None)
        prompt = run.replay(s)["result"]
        readback = {"execution_id": "EXEC-SALY-P5-1-123456789abc", "checkpoint_seq": 10,
                    "status": "IN_PROGRESS", "checkpoint_payload": {
                        "state": s, "next_stage": "IMAGE_GENERATION",
                        "image_prompt": prompt, "next_request": prompt}}
        handoff = executor.native_image_request(readback)
        self.assertEqual(handoff, seal(handoff["payload"]))
        p = handoff["payload"]
        self.assertEqual(p["image_prompt"], prompt)
        self.assertEqual(p["logo_attachment"], prompt["payload"]["logo_attachment"])
        self.assertEqual(p["consumer"], "CURRENT_ACTIVE_NATIVE_CHAT")
        self.assertFalse(p["dispatch_attested"])
        self.assertFalse(p["render_executed"])
        changed = copy.deepcopy(readback)
        changed["checkpoint_payload"]["image_prompt"] = seal(dict(prompt["payload"], prompt="Texto sustituido"))
        with self.assertRaisesRegex(ValueError, "P5_NATIVE_PROMPT_DRIFT"):
            executor.native_image_request(changed)
        changed = copy.deepcopy(readback)
        changed["checkpoint_payload"]["next_stage"] = "LANGUAGE_REVIEW"
        with self.assertRaisesRegex(ValueError, "P5_NATIVE_STAGE_REQUIRED"):
            executor.native_image_request(changed)
        with self.assertRaisesRegex(ValueError, "P5_NATIVE_LOGO_PNG_REQUIRED"):
            executor.native_logo_preflight(handoff, b"not a png")
        with self.assertRaisesRegex(ValueError, "P5_NATIVE_LOGO_DIGEST_MISMATCH"):
            executor.native_logo_preflight(handoff, b"\x89PNG\r\n\x1a\nwrong")
        tampered = copy.deepcopy(handoff)
        tampered["payload"]["logo_attachment"]["sha256"] = "0" * 64
        with self.assertRaisesRegex(ValueError, "P5_NATIVE_HANDOFF_DRIFT"):
            executor.native_logo_preflight(tampered, b"")

    def test_candidate_native_image_qa_bytes_and_judge_binding(self):
        # Synthetic PNGs and observations test mechanics only, never native attestation.
        import hashlib
        import struct
        import zlib
        import saly_p5_executor_v1 as executor
        from saly_creative_cognition_v44 import QUESTIONS
        def png(w, h):
            def chunk(kind, data):
                return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
            raw = (b"\x00" + b"\xff\xff\xff" * w) * h
            return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                    + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))
        # The test locator is deliberately synthetic. The approved production logo is not in Git.
        logo = png(2, 2)
        image = png(1080, 1350)
        prompt = copy.deepcopy(run.replay(state())["result"]["payload"])
        prompt["logo_attachment"]["sha256"] = hashlib.sha256(logo).hexdigest()
        handoff = seal({"schema": "SALY_P5_NATIVE_IMAGE_HANDOFF_V1", "execution_id": "EXEC-SALY-P5-1-123456789abc",
                        "checkpoint_seq": 10, "image_prompt": seal(prompt),
                        "logo_attachment": prompt["logo_attachment"], "dimensions": [1080, 1350]})
        req = executor.native_image_qa_request(handoff, logo, image)
        p = req["payload"]
        self.assertTrue(p["technical"]["payload"]["dimensions_match"])
        self.assertEqual(p["image_sha256"], hashlib.sha256(image).hexdigest())
        self.assertFalse(p["technical"]["payload"]["ocr_executed"])
        response = {"schema": "SALY_P5_NATIVE_IMAGE_QA_RESPONSE_V1", "request_sha256": req["sha256"],
                    "image_sha256": p["image_sha256"], "observed_texts": p["expected_texts"],
                    "unexpected_texts": [], "criteria": {
                        k: {"status": "PASS", "observation": "Observación sintética de prueba.",
                            "region": "Área de prueba completa.", "cause": None, "confidence": None,
                            "correction": None, "evidence_refs": [p["image_sha256"]]} for k in QUESTIONS}}
        response["criteria"]["REFERENCE_FIDELITY"]["evidence_refs"].append(hashlib.sha256(logo).hexdigest())
        result = executor.native_image_qa_accept(handoff, logo, image, req, response)["payload"]
        self.assertEqual(result["state"], "REVIEW_ACCEPTED_CANDIDATE")
        self.assertFalse(result["operation_closed"])
        self.assertFalse(result["dispatch_attested"])
        wrong = copy.deepcopy(response)
        wrong["observed_texts"] = []
        self.assertIn("COPY_LITERAL_MISMATCH", executor.native_image_qa_accept(handoff, logo, image, req, wrong)["payload"]["unresolved"])
        wrong = copy.deepcopy(response)
        wrong["criteria"]["COMPOSITION"].update(status="DEFECT", cause="DESIGN", confidence="HYPOTHESIS",
                                                correction="Corregir la composición de prueba.")
        self.assertEqual(executor.native_image_qa_accept(handoff, logo, image, req, wrong)["payload"]["state"], "CORRECT")
        with self.assertRaisesRegex(ValueError, "P5_NATIVE_QA_REQUEST_DRIFT"):
            executor.native_image_qa_accept(handoff, logo, png(1080, 1080), req, response)
        with self.assertRaisesRegex(ValueError, "P5_NATIVE_IMAGE_PNG_INVALID"):
            executor.native_image_qa_request(handoff, logo, b"not an image")
        from saly_creative_cognition_v44 import native_image_normalize, native_png_dimensions
        original = png(1122, 1402)
        original_sha = hashlib.sha256(original).hexdigest()
        normalized, lineage = native_image_normalize(original, [1080, 1350])
        self.assertEqual(native_png_dimensions(normalized), [1080, 1350])
        self.assertEqual(lineage["source_sha256"], original_sha)
        self.assertEqual(lineage["crop_source_px"], ["2/5", "0"])
        self.assertEqual(lineage["final_sha256"], hashlib.sha256(normalized).hexdigest())
        self.assertEqual(lineage["method"], "PROPORTIONAL_LANCZOS_CENTER_CROP")
        self.assertEqual(hashlib.sha256(original).hexdigest(), original_sha)
        normalized_request = executor.native_image_qa_request(handoff, logo, original)
        self.assertEqual(normalized_request["payload"]["image_sha256"], lineage["final_sha256"])
        self.assertEqual(normalized_request["payload"]["technical"]["payload"]["normalization"], seal(lineage))
        self.assertTrue(normalized_request["payload"]["technical"]["payload"]["dimensions_match"])
        adjusted = copy.deepcopy(response)
        adjusted.update(request_sha256=normalized_request["sha256"], image_sha256=lineage["final_sha256"])
        for finding in adjusted["criteria"].values():
            finding["evidence_refs"] = [lineage["final_sha256"] if ref == p["image_sha256"] else ref
                                       for ref in finding["evidence_refs"]]
        self.assertEqual(executor.native_image_qa_accept(handoff,logo,original,normalized_request,adjusted)["payload"]["state"],
                         "REVIEW_ACCEPTED_CANDIDATE")
        with self.assertRaisesRegex(ValueError, "P5_NATIVE_QA_REQUEST_DRIFT"):
            executor.native_image_qa_accept(handoff,logo,normalized,normalized_request,adjusted)
        self.assertEqual(native_image_normalize(image,[1080,1350])[0], image)
        self.assertEqual(native_image_normalize(png(864,1080),[1080,1350])[1]["method"], "NOT_ELIGIBLE")
        wrong_size = executor.native_image_qa_request(handoff, logo, png(1080, 1080))
        self.assertFalse(wrong_size["payload"]["technical"]["payload"]["dimensions_match"])
        bad_crc = bytearray(image)
        bad_crc[-1] ^= 1
        with self.assertRaisesRegex(ValueError, "P5_NATIVE_IMAGE_PNG_INVALID"):
            executor.native_image_qa_request(handoff, logo, bytes(bad_crc))
        with self.assertRaisesRegex(ValueError, "P5_NATIVE_IMAGE_PNG_INVALID"):
            executor.native_image_qa_request(handoff, logo, image[:-12])

    def test_native_chat_session_all_roles_without_external_transport(self):
        import saly_p5_executor_v1 as executor
        fixture = state()
        order = []
        attempts = iter(fixture["attempts"])
        current = None

        def consume(pending):
            nonlocal current
            stage = pending["stage"]
            order.append(stage)
            self.assertEqual(pending["request"]["payload"]["role"], executor.NATIVE_CHAT_ROLES[stage])
            if stage == "ART_BLUEPRINT":
                current = next(attempts)
                return copy.deepcopy(current["art_response"])
            if stage == "SPECIALIZED_REVIEW":
                return copy.deepcopy(current["review_response"])
            return copy.deepcopy(fixture["answers"][{v: k for k, v in run.STAGE_NAMES.items()}[stage]])

        def never(*args):
            self.fail("The no-image preflight must not invoke a generator or judge")
        out, rc = executor.run_native_chat_session(REQUEST, consume_stage=consume, generate_image=never,
                                                    judge_image=never, stop_before_image=True)
        self.assertEqual(rc, 0, out.get("code"))
        self.assertEqual(out["status"], "IMAGE_PROMPT_READY")
        self.assertEqual(order, ["COPY","LANGUAGE_REVIEW","STRATEGY","ART_EXPLORATION_V3",
                                 "ART_SELECTION_V3","ART_BLUEPRINT","SPECIALIZED_REVIEW",
                                 "ART_BLUEPRINT","SPECIALIZED_REVIEW"])
        self.assertEqual(out["image_prompt"], run.replay(fixture)["result"])
        self.assertTrue(out["session_id"].startswith("CHAT-SALY-P5-"))
        self.assertFalse(out["operation_closed"])
        self.assertFalse(out["storage_written"])
        self.assertFalse(out["dispatch_attested"])
        self.assertEqual(out["trace"][-1]["stage"], "IMAGE_PROMPT")
        self.assertEqual(len(out["trace"]), 10)
        blocked, rc = executor.run_native_chat_session(REQUEST, consume_stage=None, stop_before_image=True)
        self.assertEqual(rc, 1)
        self.assertEqual(blocked["code"], "P5_CHAT_CONSUMER_UNAVAILABLE")

    def test_native_chat_session_copy_budget_blocks_downstream(self):
        import saly_p5_executor_v1 as executor
        fixture = state()
        visits = []
        def consume(pending):
            stage = pending["stage"]
            visits.append(stage)
            req = pending["request"]
            p = req["payload"]
            if stage == "COPY":
                copy_response = copy.deepcopy(fixture["answers"]["copy_response"])
                if len(visits) == 1:
                    copy_response["request_sha256"] = req["sha256"]
                    return copy_response
                copy_response["copy"]["headline"] = "Adelanta parte de tu sueldo" if len(visits) == 3 else "Accede a parte de tu sueldo"
                copy_response["request_sha256"] = p["original_copy_request"]["sha256"]
                return {"schema":"SALY_P5_COPY_CORRECTION_RESPONSE_V1",
                        "request_sha256":req["sha256"],"copy_response":copy_response}
            self.assertEqual(stage, "LANGUAGE_REVIEW")
            c = p["copy"]
            return {"schema":"SALY_CREATIVE_LANGUAGE_REVIEW_RESPONSE_V1","request_sha256":req["sha256"],
                    "reading":"La promesa necesita claridad.","verdict":"RETURN_TO_COPY","copy":dict(c),
                    "pending":[],"issues":[{"slot":"headline","original":c["headline"],
                        "problem":"Ángulo equivocado.","kind":"CLARITY","revised":c["headline"]}]}
        out, rc = executor.run_native_chat_session(REQUEST,consume_stage=consume,stop_before_image=True)
        self.assertEqual(rc,1,out.get("code"))
        self.assertEqual(visits,["COPY","LANGUAGE_REVIEW"]*3)
        self.assertEqual(out["terminal"]["payload"]["reason"],"COPY_REVIEW_EXHAUSTED")
        self.assertEqual(len(out["state"]["copy_history"]),3)
        self.assertFalse(out["operation_closed"])

    def test_native_chat_session_art_budget_blocks_prompt(self):
        import saly_p5_executor_v1 as executor
        fixture = state()
        n = 0
        def consume(pending):
            nonlocal n
            stage = pending["stage"]
            if stage == "ART_BLUEPRINT":
                n += 1
                return copy.deepcopy(fixture["attempts"][0 if n == 1 else 1]["art_response"])
            if stage == "SPECIALIZED_REVIEW":
                response=copy.deepcopy(fixture["attempts"][0 if n == 1 else 1]["review_response"])
                response["request_sha256"]=pending["request"]["sha256"]
                response["criteria"]["VIS-D01.01"][0].update(status="ADJUST",
                    evidence="Defecto material de prueba en titular y acción.",
                    action="Corregir jerarquía del titular; conservar el copy.")
                return response
            return copy.deepcopy(fixture["answers"][{v:k for k,v in run.STAGE_NAMES.items()}[stage]])
        out,rc=executor.run_native_chat_session(REQUEST,consume_stage=consume,stop_before_image=True)
        self.assertEqual(rc,1,out.get("code"))
        self.assertEqual(n,3)
        self.assertEqual(out["terminal"]["payload"]["reason"],"BLUEPRINT_REVIEW_EXHAUSTED")
        self.assertNotIn("image_prompt",out)
        self.assertEqual(len(out["state"]["attempts"]),3)
        self.assertFalse(out["operation_closed"])

    def test_native_chat_session_image_recovery_and_exhaustion(self):
        # Synthetic PNG bytes and test-only observations; NO image tool call.
        import hashlib
        import struct
        import zlib
        from unittest.mock import patch
        import saly_p5_executor_v1 as executor
        from saly_creative_cognition_v44 import QUESTIONS
        fixture=state()
        def png(v):
            def chunk(k,d):
                return struct.pack(">I",len(d))+k+d+struct.pack(">I",zlib.crc32(k+d))
            w,h=1080,1350
            raw=(b"\x00"+bytes([v,v,v])*w)*h
            return b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(raw))+chunk(b"IEND",b"")
        images=[png(v) for v in (220,230,240)]
        # Official logo isn't in Git; the logo validator is separately tested above.
        # Mock ONLY the private asset preflight, not chain, QA, hashes or budgets.
        def logo_preflight(handoff, _logo):
            return seal({"logo_sha256":handoff["payload"]["logo_attachment"]["sha256"]})
        for mode in ("recover","exhaust","duplicate","unverified"):
            with self.subTest(mode=mode):
                n=0
                seen=[]
                judged=[]
                def consume(pending):
                    nonlocal n
                    stage=pending["stage"]
                    if stage=="ART_BLUEPRINT":
                        n+=1
                        return copy.deepcopy(fixture["attempts"][n-1]["art_response"])
                    if stage=="SPECIALIZED_REVIEW":
                        return copy.deepcopy(fixture["attempts"][n-1]["review_response"])
                    return copy.deepcopy(fixture["answers"][{v:k for k,v in run.STAGE_NAMES.items()}[stage]])
                def generate(handoff,_logo):
                    p=handoff["payload"]
                    seen.append(copy.deepcopy(p))
                    self.assertEqual(p["context_scope"],"CHAT_ONLY_NON_EFFECT")
                    self.assertEqual(p["image_attempt"],len(seen))
                    if len(seen)>1:
                        self.assertEqual(p["previous_qa_receipt"]["payload"]["state"],"CORRECT")
                        self.assertEqual(p["previous_qa_receipt"]["sha256"],p["previous_qa_sha256"])
                        self.assertEqual(p["image_prompt"],seen[0]["image_prompt"])
                        self.assertEqual(p["execution_id"],seen[0]["execution_id"])
                    return images[0 if mode=="duplicate" else len(seen)-1]
                def judge(req,image,_logo):
                    p=req["payload"]
                    judged.append(p["image_sha256"])
                    self.assertEqual(hashlib.sha256(image).hexdigest(),p["image_sha256"])
                    response={"schema":"SALY_P5_NATIVE_IMAGE_QA_RESPONSE_V1","request_sha256":req["sha256"],
                        "image_sha256":p["image_sha256"],"observed_texts":p["expected_texts"],
                        "unexpected_texts":[],"criteria":{k:{"status":"PASS","observation":"Observación sintética.",
                        "region":"Prueba completa.","cause":None,"confidence":None,"correction":None,
                        "evidence_refs":[p["image_sha256"]]} for k in QUESTIONS}}
                    response["criteria"]["REFERENCE_FIDELITY"]["evidence_refs"].append(p["references"][0]["sha256"])
                    if mode!="recover" or len(seen)==1:
                        response["criteria"]["COMPOSITION"].update(status="UNVERIFIED" if mode=="unverified" else "DEFECT",
                            cause="DESIGN",confidence="HYPOTHESIS",correction="Corregir composición de prueba.")
                    return response
                with patch.object(executor,"native_logo_preflight",side_effect=logo_preflight):
                    out,rc=executor.run_native_chat_session(REQUEST,consume_stage=consume,
                        generate_image=generate,judge_image=judge,logo_bytes=b"synthetic")
                self.assertFalse(out["operation_closed"])
                self.assertFalse(out["dispatch_attested"])
                self.assertFalse(out["storage_written"])
                if mode=="recover":
                    self.assertEqual(rc,0,out.get("code"))
                    self.assertEqual(out["status"],"READY_FOR_CHAT_DELIVERY")
                    self.assertEqual(out["final_image_bytes"],images[1])
                    self.assertEqual(len(seen),2)
                    self.assertFalse(out["delivery_attested"])
                    delivery=out["delivery_receipt"]
                    self.assertEqual(delivery,seal(delivery["payload"]))
                    d=delivery["payload"]
                    self.assertEqual(d["session_id"],out["session_id"])
                    self.assertEqual(d["attempts"],2)
                    self.assertEqual(d["final_sha256"],hashlib.sha256(images[1]).hexdigest())
                    self.assertEqual(d["qa_sha256"],out["image_qa"]["sha256"])
                    self.assertEqual(d["trace_sha256"],seal(out["trace"])["sha256"])
                    self.assertFalse(d["delivery_attested"])
                    self.assertFalse(d["storage_written"])
                    self.assertEqual(out["source_image_bytes"],images[1])
                    with self.assertRaisesRegex(ValueError,"P5_CHAT_DELIVERY_BYTES_DRIFT"):
                        executor.prepare_chat_delivery(out["session_id"],out["state"],out["trace"],
                            out["image_qa_history"],images[1],images[0])
                    bad_history=copy.deepcopy(out["image_qa_history"])
                    bad_history[0]["qa_receipt"]["payload"]["state"]="REVIEW_ACCEPTED_CANDIDATE"
                    with self.assertRaisesRegex(ValueError,"P5_CHAT_DELIVERY_SEAL_DRIFT"):
                        executor.prepare_chat_delivery(out["session_id"],out["state"],out["trace"],
                            bad_history,images[1],images[1])
                else:
                    self.assertEqual(rc,1,out.get("code"))
                    self.assertEqual(out["status"],"BLOCKED")
                    self.assertNotIn("final_image_bytes",out)
                    self.assertEqual(out["code"],"P5_NATIVE_IMAGE_DUPLICATE" if mode=="duplicate" else "P5_NATIVE_IMAGE_BUDGET_EXHAUSTED")
                    self.assertEqual(len(seen),2 if mode=="duplicate" else 3)
                    self.assertEqual(len(judged),1 if mode=="duplicate" else 3)
                self.assertEqual(len(out["image_qa_history"]),len(judged))
                self.assertEqual(len([r for r in out["trace"] if r["stage"]=="IMAGE_GENERATION"]),len(seen))

    def test_candidate_positive_fixture_preserves_prompt(self):
        old = state()
        candidate = copy.deepcopy(old)
        candidate.update(schema=run.RECOVERY_STATE, copy_history=[], copy_correction=None)
        self.assertEqual(run.replay(old), run.replay(candidate))

    def test_pinned_sources_and_harness_path(self):
        s = state()
        s["sources"]["identity_sha256"] = "0" * 64
        with self.assertRaisesRegex(ValueError, "P5_IDENTITY_SOURCE_CHANGED"):
            run.replay(s)
        s = state()
        s["sources"]["order_sha256"] = "0" * 64
        with self.assertRaisesRegex(ValueError, "P5_ORDER_SOURCE_CHANGED"):
            run.replay(s)
        # The blueprint request equals the one the harness bridge builds from the same answers.
        s = state()
        packet = run.chain_packet(s)
        bp = run._bridge()["chain_blueprint"](packet, {k: s["answers"][k] for k in run.ANSWER_KEYS})
        self.assertEqual(run.replay(cut(s, attempts=[]))["request"], bp)

    def test_prompt_requires_pass_and_rejects_leaks(self):
        s = state()
        # Rebuild the bound plan the replay used.
        captured = {}
        original = run.image_prompt
        try:
            run.image_prompt = lambda bound: captured.setdefault("bound", bound)
            run.replay(s)
        finally:
            run.image_prompt = original
        bound = captured["bound"]
        self.assertEqual(run.image_prompt(bound)["payload"]["checks"]["texts_literal"], True)
        leak = copy.deepcopy(bound["payload"])
        for c in leak["plan"]["components"]:
            if c["name"] == "action":
                c["copy"] = ["Sin intereses"]
        with self.assertRaisesRegex(ValueError, "P5_PROMPT_CHECK"):
            run.image_prompt(seal(leak))
        failed = copy.deepcopy(bound["payload"])
        failed["preventive_review_cycle"]["payload"]["state"] = "RETURN_TO_ART_DIRECTION"
        with self.assertRaisesRegex(ValueError, "P5_PROMPT_NEEDS_APPROVED_PLAN"):
            run.image_prompt(seal(failed))


if __name__ == "__main__":
    unittest.main()
