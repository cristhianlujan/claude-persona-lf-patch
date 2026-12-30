"""Tests for the SALY P5 chain library: one text request -> existing chain -> one checked image prompt.

The stored run answers were written by Claude in each stage role for this test, not by GPT
(see "authorship" in the state file). The controls that check them are the real ones.
"""
import copy
import io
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
        out, rc = executor.run_native_chat_session(REQUEST, consume_stage=consume, flexible_copy=False, generate_image=never,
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
        out, rc = executor.run_native_chat_session(REQUEST,consume_stage=consume,stop_before_image=True,flexible_copy=False)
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
        out,rc=executor.run_native_chat_session(REQUEST,consume_stage=consume,stop_before_image=True,flexible_copy=False)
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
                        generate_image=generate,judge_image=judge,logo_bytes=b"synthetic",flexible_copy=False)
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

    def l07_authored_fixture(self):
        """Stored chat-authored inputs; fixture, not live cognition."""
        return json.loads(r'''{
  "COPY": {
    "schema": "SALY_CREATIVE_COPY_RESPONSE_V1",
    "angles": [
      "Autonomía sobre el salario ganado",
      "Información del beneficio de empresa"
    ],
    "selected": "Autonomía sobre el salario ganado",
    "rationale": "El primer enfoque explica el origen del dinero y el momento de acceso; el segundo por sí solo no distingue el adelanto de otros beneficios laborales.",
    "promise": "Solicitar una parte del sueldo ya trabajado antes de la fecha de pago desde la aplicación, según disponibilidad.",
    "objections": [
      "¿Es todo mi sueldo?",
      "¿Puedo solicitarlo antes del día de pago?",
      "¿Mi empresa debe tener convenio?"
    ],
    "copy": {
      "label": "Adelanto de sueldo",
      "kicker": "Tu beneficio laboral",
      "headline": "Adelanta parte del sueldo",
      "emphasis": "que ya trabajaste.",
      "body": "Desde la app SALY, solicita tu adelanto antes del día de pago.",
      "badge": "Desde tu celular",
      "cta": "Conoce SALY",
      "helper": "Para trabajadores de empresas con convenio. Sujeto a disponibilidad."
    },
    "claims": [
      {
        "claim": "Parte del sueldo que ya trabajó, antes de la fecha de pago, mediante la app SALY.",
        "source": "objective"
      },
      {
        "claim": "Para empleados de empresas con convenio, según disponibilidad.",
        "source": "company"
      }
    ],
    "pending": [
      "Tabla completa de comisiones y tope no confirmados; no comunicarlos."
    ]
  },
  "LANGUAGE_REVIEW": {
    "schema": "SALY_CREATIVE_LANGUAGE_REVIEW_RESPONSE_V1",
    "reading": "Si mi empleador tiene convenio, puedo pedir desde el celular una parte de lo que ya trabajé antes de que llegue el día de pago, según mi disponible.",
    "issues": [],
    "verdict": "APPROVED",
    "copy": {
      "label": "Adelanto de sueldo",
      "kicker": "Tu beneficio laboral",
      "headline": "Adelanta parte del sueldo",
      "emphasis": "que ya trabajaste.",
      "body": "Desde la app SALY, solicita tu adelanto antes del día de pago.",
      "badge": "Desde tu celular",
      "cta": "Conoce SALY",
      "helper": "Para trabajadores de empresas con convenio. Sujeto a disponibilidad."
    },
    "pending": [
      "La condición de disponibilidad debe permanecer visible. La pieza es candidata, no anuncio publicado."
    ]
  },
  "STRATEGY": {
    "schema": "SALY_CREATIVE_STRATEGY_RESPONSE_V1",
    "audience_hypothesis": "Trabajador con convenio que conoce el día de pago pero todavía no sabe que puede solicitar parte del salario ganado; lectura rápida en celular.",
    "alternatives": [
      "Decisión cotidiana con autonomía",
      "Explicación corporativa del beneficio"
    ],
    "selected": "Decisión cotidiana con autonomía",
    "central_idea": "Lo que ya trabajaste puede ayudarte a atender una necesidad cotidiana antes del pago.",
    "rationale": "El mensaje de acceso al salario ganado reduce la confusión con recibir el sueldo completo; el beneficio de empresa queda como contexto.",
    "message_priority": [
      "headline",
      "emphasis",
      "body",
      "cta",
      "helper",
      "label",
      "kicker",
      "badge"
    ],
    "success_signal": "El trabajador identifica qué parte del sueldo puede solicitar, por qué canal y bajo qué condición general.",
    "guardrails": [
      "No añadir cifras ni garantías de acceso inmediato.",
      "No convertir el adelanto en un premio por usar más.",
      "Conservar los ocho literales y la condición de convenio y disponibilidad."
    ]
  },
  "ART_EXPLORATION_V3": {
    "schema": "SALY_ART_EXPLORATION_RESPONSE_V3",
    "territories": [
      {
        "name": "La compra del día",
        "concept": "Una compra de fruta al regresar del trabajo hace visible una decisión cotidiana, sin presentar el adelanto como rescate.",
        "approach": "Fotografía documental en franja central entre dos áreas de lectura blancas.",
        "benefit": "El gasto ordinario se entiende mediante una acción reconocible y el titular informa la alternativa.",
        "risk": "La fruta puede dominar cromáticamente y acercar el anuncio al género retail.",
        "counterfactual": "Si se mostrara efectivo o una billetera vacía, el mensaje parecería una urgencia de crédito.",
        "narrative": "Un trabajador adulto escoge una manzana en un puesto de barrio con una actitud tranquila.",
        "visual_structure": "Logo y titular arriba; escena central a sangre; explicación y acción abajo en columnas.",
        "focal_element": "Mano del trabajador eligiendo una manzana.",
        "knowledge_basis": {
          "SALY_ATLAS": "APLICA: V13 y V14 describen sujeto y encuadre; V04 ordena tres franjas.",
          "SALY_INTEGRAL_METHOD": "APLICA: la idea parte del acceso al salario ganado, no de una decoración financiera.",
          "SALY_APPLICABILITY": "APLICA: se decide pertinencia de movimiento, iconos y materialidad antes de maquetar.",
          "FACTORY_ART_METHOD": "APLICA: comparo columnas de lectura con fotografía central y conservo el marco editorial.",
          "FACTORY_DIRECTOR": "APLICA: distribuyo identidad, relato y acción con funciones distintas.",
          "FACTORY_COGNITION": "APLICA: la lectura rápida debe identificar parte del sueldo y condición de convenio."
        },
        "atlas_dimensions": [
          "V01",
          "V02",
          "V03",
          "V04",
          "V05",
          "V07",
          "V08",
          "V10",
          "V13",
          "V14",
          "V15",
          "V18",
          "V19"
        ],
        "advertising_basis": {
          "VISUAL_INTEGRATION": "La fotografía ocupa la misma anchura de la composición y comparte alineación con las franjas de lectura.",
          "SPATIAL_DEPTH": "Manzana y mano delante; rostro y mercado en segundo y tercer plano.",
          "SELECTIVE_FOCUS": "Mantener la mano y el rostro legibles, reduciendo detalle detrás.",
          "GRAPHIC_NARRATIVE": "La compra es la metáfora visual; no necesita adornos que distraigan.",
          "ADVERTISING_CTA": "Una única invitación verde al pie junto al cuerpo, sin fingir una pantalla."
        }
      },
      {
        "name": "El calendario en casa",
        "concept": "Una composición editorial con una página de calendario sin números legibles y una bolsa de compra sugiere el intervalo antes del cobro.",
        "approach": "Bodegón cenital de objetos sobre mesa clara con una columna tipográfica lateral.",
        "benefit": "Enfatiza el momento de pago de manera simbólica sin depender de un retrato.",
        "risk": "El calendario puede inducir fechas concretas o perder la dimensión humana.",
        "counterfactual": "Un calendario con fecha resaltada convertiría la información en una promesa temporal no autorizada.",
        "narrative": "Los objetos de una jornada doméstica reúnen una compra y un calendario como recordatorio del ciclo de pago.",
        "visual_structure": "Escena cenital parcial junto a una columna lateral de mensajes y franja inferior de acción.",
        "focal_element": "Relación entre la bolsa de compra y la página de calendario.",
        "knowledge_basis": {
          "SALY_ATLAS": "APLICA: V11 orienta materialidad de papel y V12 textura de mesa.",
          "SALY_INTEGRAL_METHOD": "APLICA: el relato parte de una relación temporal entre gasto y fecha de pago.",
          "SALY_APPLICABILITY": "APLICA: se descartan dimensiones de retrato, interacción y profundidad atmosférica.",
          "FACTORY_ART_METHOD": "APLICA: la composición lateral compara un bodegón con el texto en una retícula asimétrica.",
          "FACTORY_DIRECTOR": "APLICA: el contraste entre papel y tipografía organiza una metáfora temporal.",
          "FACTORY_COGNITION": "NO APLICA: no se dispone de evidencia de comprensión de esta metáfora antes de producirla."
        },
        "atlas_dimensions": [
          "V01",
          "V02",
          "V03",
          "V04",
          "V05",
          "V11",
          "V12",
          "V15",
          "V18"
        ],
        "advertising_basis": {
          "VISUAL_INTEGRATION": "Superficie clara común a los objetos y a la columna tipográfica.",
          "SPATIAL_DEPTH": "Vista cenital plana, sombras suaves marcan los bordes del papel.",
          "SELECTIVE_FOCUS": "Lectura de objetos por tamaño y contraste, sin desenfoque óptico.",
          "GRAPHIC_NARRATIVE": "El calendario y bolsa constituyen una relación simbólica, no un icono de tiempo.",
          "ADVERTISING_CTA": "Cierre tipográfico separado en franja horizontal al pie."
        }
      }
    ]
  },
  "ART_SELECTION_V3": {
    "schema": "SALY_ART_SELECTION_RESPONSE_V3",
    "comparison": {
      "message_fit": {
        "preferred": "La compra del día",
        "evidence": "La compra representa una necesidad ordinaria y no exige deducir una fecha concreta de un calendario."
      },
      "audience_connection": {
        "preferred": "La compra del día",
        "evidence": "La persona que elige una fruta conecta el beneficio con una acción humana; el bodegón es más abstracto."
      },
      "visual_differentiation": {
        "preferred": "TIE",
        "evidence": "Ambos se apartan de un mockup de app; uno mediante retrato documental, otro mediante un objeto simbólico."
      },
      "composition_potential": {
        "preferred": "La compra del día",
        "evidence": "Las tres franjas conservan anchura completa para titular y condición; la columna lateral del bodegón restringe la longitud del texto."
      }
    },
    "selected": "La compra del día",
    "selection_reason": "La persona y la decisión cotidiana sostienen el sentido de autonomía; la separación de texto y foto ayuda a leer el mensaje en móvil.",
    "rejection_reasons": {
      "El calendario en casa": "La metáfora temporal puede introducir una fecha no autorizada y el bodegón pierde la presencia del trabajador."
    },
    "anti_pattern_check": [
      {
        "signal_id": "VIDEO-03",
        "risk": "Multiplicar antetítulos dentro de cápsulas podría fragmentar la lectura.",
        "treatment": "Presentar categoría y antetítulo en tipografía abierta."
      },
      {
        "signal_id": "VIDEO-07",
        "risk": "La zona inferior podría parecer dos tarjetas de interfaz.",
        "treatment": "Separar las columnas mediante alineación y espacio blanco."
      },
      {
        "signal_id": "VIDEO-17",
        "risk": "El puesto puede mostrar precios legibles sin respaldo.",
        "treatment": "Encuadrar manos y fruta; mantener carteles y precios fuera de campo."
      }
    ]
  },
  "ART_BLUEPRINT": {
    "schema": "SALY_ART_BLUEPRINT_RESPONSE_V2",
    "concept": "Una compra de fruta al regresar del trabajo hace visible una decisión cotidiana, sin presentar el adelanto como rescate.",
    "exploration": [
      "La compra del día",
      "El calendario en casa"
    ],
    "rationale": "Se conserva el relato humano y la estructura de la pieza ya mostrada como referencia, sin proponer cambios estéticos en una nueva imagen.",
    "direction": {
      "scene": "Trabajador adulto elige una manzana roja en un puesto de frutas de barrio, con gesto cotidiano y sereno.",
      "style": "Fotografía documental de luz natural lateral, colores moderados y piel con textura natural.",
      "background": "Plano blanco para el texto y fotografía central a sangre; separación limpia de las zonas.",
      "typography": "Inter de peso fuerte en titular de dos líneas, pesos medios y regulares en apoyos, lectura izquierda.",
      "hierarchy": "Titular primero, foto después, explicación y acción al pie; condición visible en una franja inferior.",
      "visual_impact": "La mano y la manzana roja concentran el interés humano; la acción verde permanece como foco comercial."
    },
    "backdrop_role": "white",
    "layers": [
      {
        "id": "scene",
        "kind": "generated",
        "box": [
          0,
          444,
          1080,
          616
        ],
        "instruction": "Franja fotográfica central a sangre, separada de las zonas de texto.",
        "copy_keys": [],
        "color_roles": [],
        "font_weight": null,
        "text_layout": null,
        "resource": "Retrato documental horizontal de un trabajador peruano adulto con polo azul marino liso que elige una manzana roja en un puesto de frutas de barrio. El hombre aparece a la izquierda, mira el fruto con expresión serena; la mano y la manzana roja quedan en el primer plano. Cajas de fruta y racimos de plátanos a la derecha contextualizan una compra diaria. Fotografía de luz natural lateral con sombras suaves, color moderado y piel con textura natural. El fondo de la calle pierde detalle mediante profundidad de campo moderada; las manos, el fruto y el rostro conservan definición suficiente. Encuadre medio a la altura del torso, perspectiva plausible y anatomía natural. Fotografía central a sangre, borde superior e inferior recto, sin precios legibles, marca ajena, efectivo ni interfaces. La escena queda completamente libre de texto añadido."
      },
      {
        "id": "logo",
        "kind": "logo",
        "box": [
          72,
          30,
          240,
          90
        ],
        "instruction": "Firma con el logo oficial recuperado, sin reinterpretarlo.",
        "copy_keys": [],
        "color_roles": [],
        "font_weight": null,
        "text_layout": null,
        "resource": "OFFICIAL_LOGO"
      },
      {
        "id": "label",
        "kind": "text",
        "box": [
          590,
          51,
          418,
          45
        ],
        "instruction": "Categoría informativa al margen derecho, sin cápsula.",
        "copy_keys": [
          "label"
        ],
        "color_roles": [
          "ink"
        ],
        "font_weight": 500,
        "text_layout": {
          "size_px": 30,
          "line_height_px": 36,
          "tracking_px": 0,
          "align": "right",
          "vertical_align": "center",
          "wrap": false
        },
        "resource": null
      },
      {
        "id": "kicker",
        "kind": "text",
        "box": [
          56,
          163,
          968,
          50
        ],
        "instruction": "Antetítulo abierto y alineado a la izquierda.",
        "copy_keys": [
          "kicker"
        ],
        "color_roles": [
          "ink"
        ],
        "font_weight": 500,
        "text_layout": {
          "size_px": 36,
          "line_height_px": 44,
          "tracking_px": 0,
          "align": "left",
          "vertical_align": "center",
          "wrap": false
        },
        "resource": null
      },
      {
        "id": "headline",
        "kind": "text",
        "box": [
          56,
          236,
          968,
          90
        ],
        "instruction": "Primera línea del titular de dos líneas, con peso fuerte y lectura izquierda.",
        "copy_keys": [
          "headline"
        ],
        "color_roles": [
          "ink"
        ],
        "font_weight": 700,
        "text_layout": {
          "size_px": 72,
          "line_height_px": 84,
          "tracking_px": 0,
          "align": "left",
          "vertical_align": "center",
          "wrap": false
        },
        "resource": null
      },
      {
        "id": "emphasis",
        "kind": "text",
        "box": [
          56,
          326,
          968,
          98
        ],
        "instruction": "Segunda línea de la misma idea, manteniendo escala y peso fuerte.",
        "copy_keys": [
          "emphasis"
        ],
        "color_roles": [
          "ink"
        ],
        "font_weight": 700,
        "text_layout": {
          "size_px": 76,
          "line_height_px": 88,
          "tracking_px": 0,
          "align": "left",
          "vertical_align": "center",
          "wrap": false
        },
        "resource": null
      },
      {
        "id": "body",
        "kind": "text",
        "box": [
          70,
          1090,
          450,
          150
        ],
        "instruction": "Explicación en columna izquierda del pie sobre blanco, con interlineado amplio.",
        "copy_keys": [
          "body"
        ],
        "color_roles": [
          "ink"
        ],
        "font_weight": 400,
        "text_layout": {
          "size_px": 32,
          "line_height_px": 40,
          "tracking_px": 0,
          "align": "left",
          "vertical_align": "top",
          "wrap": true
        },
        "resource": null
      },
      {
        "id": "badge",
        "kind": "text",
        "box": [
          600,
          1090,
          416,
          46
        ],
        "instruction": "Apoyo de canal en una línea, centrado sobre la acción.",
        "copy_keys": [
          "badge"
        ],
        "color_roles": [
          "ink"
        ],
        "font_weight": 500,
        "text_layout": {
          "size_px": 30,
          "line_height_px": 38,
          "tracking_px": 0,
          "align": "center",
          "vertical_align": "center",
          "wrap": false
        },
        "resource": null
      },
      {
        "id": "action",
        "kind": "cta",
        "box": [
          600,
          1150,
          416,
          88
        ],
        "instruction": "Una superficie verde sólida, foco comercial a la derecha.",
        "copy_keys": [
          "cta"
        ],
        "color_roles": [
          "cta",
          "on_cta"
        ],
        "font_weight": 600,
        "text_layout": {
          "size_px": 38,
          "line_height_px": 46,
          "tracking_px": 0,
          "align": "center",
          "vertical_align": "center",
          "wrap": false
        },
        "resource": null,
        "cta_treatment": {
          "mode": "FILLED",
          "radius_px": 12,
          "padding_x_px": 24,
          "stroke_px": 0
        }
      },
      {
        "id": "helper",
        "kind": "text",
        "box": [
          70,
          1260,
          940,
          62
        ],
        "instruction": "Condición visible en una franja inferior, con ancho completo para lectura.",
        "copy_keys": [
          "helper"
        ],
        "color_roles": [
          "secondary"
        ],
        "font_weight": 400,
        "text_layout": {
          "size_px": 24,
          "line_height_px": 30,
          "tracking_px": 0,
          "align": "left",
          "vertical_align": "top",
          "wrap": true
        },
        "resource": null
      }
    ],
    "self_critique": "El titular de una línea necesita comprobar su ancho real al renderizar; la fruta puede saturar el área central. El plan reserva espacio y modera color, pero no acredita píxeles. No se solicita otra imagen.",
    "artistic_vision": {
      "territories": [
        {
          "name": "La compra del día",
          "approach": "Fotografía documental en franja central entre dos áreas de lectura blancas.",
          "benefit": "El gasto ordinario se entiende mediante una acción reconocible y el titular informa la alternativa.",
          "risk": "La fruta puede dominar cromáticamente y acercar el anuncio al género retail.",
          "counterfactual": "Si se mostrara efectivo o una billetera vacía, el mensaje parecería una urgencia de crédito."
        },
        {
          "name": "El calendario en casa",
          "approach": "Bodegón cenital de objetos sobre mesa clara con una columna tipográfica lateral.",
          "benefit": "Enfatiza el momento de pago de manera simbólica sin depender de un retrato.",
          "risk": "El calendario puede inducir fechas concretas o perder la dimensión humana.",
          "counterfactual": "Un calendario con fecha resaltada convertiría la información en una promesa temporal no autorizada."
        }
      ],
      "selected": "La compra del día",
      "dimension_rationale": {
        "scene": "La compra muestra una acción corriente sin dramatizar la necesidad.",
        "style": "El registro documental evita una escena aspiracional desconectada del beneficio.",
        "background": "Las dos zonas blancas reservan el contraste del copy fuera de la foto.",
        "typography": "Dos líneas dominantes expresan una única promesa y los apoyos se subordinan.",
        "hierarchy": "La acción se encuentra después de comprender el producto y su condición.",
        "visual_impact": "El gesto humano genera interés y el verde localiza la invitación."
      },
      "source_use": {
        "SALY_ATLAS": "APLICA: decisiones V01–V20 registradas con las capas que materializan cada pertinente.",
        "SALY_INTEGRAL_METHOD": "APLICA: la tesis de autonomía se materializa en un acto de compra y texto informativo.",
        "SALY_APPLICABILITY": "APLICA: quedan fuera animación, pictogramas, superficies reflectantes y ornamento sin función.",
        "FACTORY_ART_METHOD": "APLICA: tres franjas definen una retícula con dos columnas inferiores.",
        "FACTORY_DIRECTOR": "APLICA: la foto es relato, el encabezado expresa promesa y la zona baja cierra con acción.",
        "FACTORY_COGNITION": "APLICA: el recorrido prioriza la comprensión y condición antes de concluir."
      },
      "limitations": [
        "No se produjo imagen para esta corrida; comprobar legibilidad raster, color real y fidelidad del logo después."
      ]
    },
    "reading_order": [
      "headline",
      "emphasis",
      "scene",
      "body",
      "action",
      "helper",
      "label",
      "kicker",
      "badge",
      "logo"
    ],
    "direction_bindings": {
      "scene": [
        {
          "layer": "scene",
          "field": "resource",
          "source_excerpt": "elige una manzana roja en un puesto de frutas de barrio",
          "layer_excerpt": "elige una manzana roja en un puesto de frutas de barrio"
        }
      ],
      "style": [
        {
          "layer": "scene",
          "field": "resource",
          "source_excerpt": "luz natural lateral, colores moderados y piel con textura natural",
          "layer_excerpt": "luz natural lateral con sombras suaves, color moderado y piel con textura natural"
        }
      ],
      "background": [
        {
          "layer": "scene",
          "field": "instruction",
          "source_excerpt": "fotografía central a sangre",
          "layer_excerpt": "Franja fotográfica central a sangre"
        }
      ],
      "typography": [
        {
          "layer": "headline",
          "field": "instruction",
          "source_excerpt": "peso fuerte en titular de dos líneas",
          "layer_excerpt": "titular de dos líneas, con peso fuerte y lectura izquierda"
        }
      ],
      "hierarchy": [
        {
          "layer": "helper",
          "field": "instruction",
          "source_excerpt": "condición visible en una franja inferior",
          "layer_excerpt": "Condición visible en una franja inferior"
        }
      ],
      "visual_impact": [
        {
          "layer": "scene",
          "field": "resource",
          "source_excerpt": "La mano y la manzana roja concentran el interés humano",
          "layer_excerpt": "la mano y la manzana roja quedan en el primer plano"
        }
      ]
    },
    "atlas_application": {
      "V01": {
        "status": "APLICA",
        "decision": "La acción de elegir fruta relaciona la autonomía salarial con una compra ordinaria.",
        "layers": [
          "scene",
          "headline"
        ]
      },
      "V02": {
        "status": "APLICA",
        "decision": "La tinta oscura domina las letras y el verde de marca identifica la invitación.",
        "layers": [
          "headline",
          "action"
        ]
      },
      "V03": {
        "status": "APLICA",
        "decision": "Las áreas blancas mantienen contraste previsto sin texto sobre detalle fotográfico.",
        "layers": [
          "body",
          "helper",
          "headline"
        ]
      },
      "V04": {
        "status": "APLICA",
        "decision": "Tres zonas horizontales y dos columnas en el pie organizan la retícula.",
        "layers": [
          "scene",
          "body",
          "action"
        ]
      },
      "V05": {
        "status": "APLICA",
        "decision": "El enunciado usa mayor escala que la categoría, explicación y condición.",
        "layers": [
          "headline",
          "emphasis",
          "label",
          "helper"
        ]
      },
      "V06": {
        "status": "NO_APLICA",
        "decision": "No se añade un motivo propietario decorativo fuera de la firma oficial.",
        "layers": []
      },
      "V07": {
        "status": "APLICA",
        "decision": "El borde recto de la foto define transición hacia los campos de lectura.",
        "layers": [
          "scene",
          "body"
        ]
      },
      "V08": {
        "status": "APLICA",
        "decision": "La iluminación lateral suave modela el rostro y evita dramatización.",
        "layers": [
          "scene"
        ]
      },
      "V09": {
        "status": "NO_APLICA",
        "decision": "No se proyectan sombras gráficas de cajas; la iluminación corresponde al entorno real.",
        "layers": []
      },
      "V10": {
        "status": "APLICA",
        "decision": "Fruto y mano próximos, calle distante con menos detalle; perspectiva de torso.",
        "layers": [
          "scene"
        ]
      },
      "V11": {
        "status": "NO_APLICA",
        "decision": "No existe un dispositivo de marca o material de producto que demande reflejos controlados.",
        "layers": []
      },
      "V12": {
        "status": "NO_APLICA",
        "decision": "No se agregan superficies de textura sintética ni gradientes de fondo editorial.",
        "layers": []
      },
      "V13": {
        "status": "APLICA",
        "decision": "Trabajador adulto con ropa lisa, concentrado en una elección y sin posar a cámara.",
        "layers": [
          "scene"
        ]
      },
      "V14": {
        "status": "APLICA",
        "decision": "Plano medio horizontal dentro de franja central, con suficiente espacio para manos.",
        "layers": [
          "scene"
        ]
      },
      "V15": {
        "status": "APLICA",
        "decision": "Inter diferencia en peso la idea central y sus explicaciones.",
        "layers": [
          "headline",
          "emphasis",
          "body",
          "kicker"
        ]
      },
      "V16": {
        "status": "NO_APLICA",
        "decision": "No se necesitan pictogramas para explicar una acción ya enunciada.",
        "layers": []
      },
      "V17": {
        "status": "NO_APLICA",
        "decision": "El soporte social estático no tiene animación ni estados interactivos.",
        "layers": []
      },
      "V18": {
        "status": "APLICA",
        "decision": "Formato 4:5 y zona inferior legible dentro de límites de lienzo.",
        "layers": [
          "action",
          "helper"
        ]
      },
      "V19": {
        "status": "APLICA",
        "decision": "La foto preserva detalle de piel y color natural con postproducción contenida.",
        "layers": [
          "scene"
        ]
      },
      "V20": {
        "status": "NO_APLICA",
        "decision": "La imagen de esta corrida no se ha producido; el aprendizaje raster corresponde a revisión posterior.",
        "layers": []
      }
    },
    "advertising_facets": {
      "VISUAL_INTEGRATION": {
        "status": "APLICA",
        "decision": "Franja central del mismo ancho que los dos planos blancos.",
        "layers": [
          "scene",
          "headline",
          "body"
        ]
      },
      "SPATIAL_DEPTH": {
        "status": "APLICA",
        "decision": "Mano y fruto delante, rostro y calle en planos sucesivos.",
        "layers": [
          "scene"
        ]
      },
      "SELECTIVE_FOCUS": {
        "status": "APLICA",
        "decision": "Detalle útil del gesto y fondo de calle de menor nitidez.",
        "layers": [
          "scene"
        ]
      },
      "GRAPHIC_NARRATIVE": {
        "status": "NO_APLICA",
        "decision": "El gesto de compra ya comunica la tesis sin otro motivo gráfico.",
        "layers": []
      },
      "ADVERTISING_CTA": {
        "status": "APLICA",
        "decision": "Una invitación verde vinculada a la explicación en el pie.",
        "layers": [
          "action",
          "body"
        ]
      }
    },
    "anti_pattern_review": [
      {
        "signal_id": "VIDEO-03",
        "decision": "Categoría y antetítulo tipográficos sin contenedores.",
        "layers": [
          "label",
          "kicker"
        ]
      },
      {
        "signal_id": "VIDEO-07",
        "decision": "El cuerpo y acción usan espacio y alineación, no módulos de formulario.",
        "layers": [
          "body",
          "action"
        ]
      },
      {
        "signal_id": "VIDEO-17",
        "decision": "Escena sin carteles de precios legibles ni dinero.",
        "layers": [
          "scene"
        ]
      }
    ]
  },
  "SPECIALIZED_REVIEW": {
    "schema": "SALY_BLUEPRINT_SPECIALIZED_REVIEW_RESPONSE_V2",
    "criteria": {
      "VIS-D01.01": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "headline",
            "emphasis",
            "action"
          ],
          "source_refs": [
            "brief"
          ],
          "evidence": "El titular delimita parte del sueldo ganado y existe una sola invitación «Conoce SALY».",
          "action": "Conservar la invitación única."
        },
        {
          "id": "ADVERTISING_CTA",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "Guía especializada pertinente a la decisión de arte.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "action",
            "body"
          ],
          "source_refs": [
            "brief",
            "canvas"
          ],
          "evidence": "El CTA informativo de 416 por 88 se separa de la explicación y conserva el literal, relleno oficial y contraste previsto.",
          "action": "Comprobar la acción única en la imagen."
        }
      ],
      "VIS-D01.02": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "body",
            "helper"
          ],
          "source_refs": [
            "brief"
          ],
          "evidence": "La explicación mantiene el momento antes de pago, la app y la condición de convenio y disponibilidad.",
          "action": "No retirar la condición."
        }
      ],
      "VIS-D01.03": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "label",
            "kicker",
            "badge",
            "body"
          ],
          "source_refs": [
            "brief"
          ],
          "evidence": "Categoría y beneficio laboral introducen el producto; el badge repite canal del cuerpo, pero es una línea secundaria asociada a la acción y no una segunda promesa.",
          "action": "Evitar agregar otros apoyos equivalentes."
        }
      ],
      "VIS-D02.01": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "headline",
            "helper"
          ],
          "source_refs": [
            "concept",
            "brief"
          ],
          "evidence": "La compra ordinaria no implica aprobación inmediata, deuda gratuita ni un salario completo.",
          "action": "Preservar el gesto tranquilo y la condición."
        }
      ],
      "VIS-D02.02": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "body"
          ],
          "source_refs": [
            "direction"
          ],
          "evidence": "La acción de elegir fruta conecta la disponibilidad salarial con una necesidad cotidiana sin representar un desembolso.",
          "action": "No añadir dinero ni pantallas."
        }
      ],
      "VIS-D02.03": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "headline",
            "body",
            "helper"
          ],
          "source_refs": [
            "brief"
          ],
          "evidence": "El lenguaje es directo para trabajadores y no presupone una situación desesperada.",
          "action": "Mantener el registro cercano."
        }
      ],
      "VIS-D03.01": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "headline",
            "emphasis",
            "scene",
            "action"
          ],
          "source_refs": [
            "message_priority"
          ],
          "evidence": "Escalas de 72 y 76 px dominan el texto; una foto y la acción completan la lectura.",
          "action": "Comprobar recorrido visual tras producción."
        }
      ],
      "VIS-D03.02": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "body",
            "action",
            "helper"
          ],
          "source_refs": [
            "canvas"
          ],
          "evidence": "La geometría reserva franjas separadas de 444 px y 616 px y una zona baja; las cajas del cuerpo y acción no se solapan.",
          "action": "Mantener la separación entre lectura y fotografía."
        },
        {
          "id": "VISUAL_INTEGRATION",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "Guía especializada pertinente a la decisión de arte.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "headline",
            "body"
          ],
          "source_refs": [
            "canvas"
          ],
          "evidence": "La foto ocupa la anchura total y las franjas de lectura enmarcan el mismo relato; no hay texto sobre zona de detalle.",
          "action": "Inspeccionar la continuidad perceptual real."
        }
      ],
      "VIS-D03.03": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "headline",
            "scene",
            "body",
            "action"
          ],
          "source_refs": [
            "canvas"
          ],
          "evidence": "La escena central compensa el bloque de encabezado; el pie asimétrico contrapone explicación y acción.",
          "action": "Verificar proporción real al producir."
        }
      ],
      "VIS-D04.01": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "action",
            "headline"
          ],
          "source_refs": [
            "identity"
          ],
          "evidence": "Se prevé tinta sobre blanco y verde reservado a la acción; el recurso pide color moderado de fruta.",
          "action": "Comprobar saturación efectiva en la imagen."
        }
      ],
      "VIS-D04.02": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "label",
            "kicker",
            "action"
          ],
          "source_refs": [
            "direction"
          ],
          "evidence": "Un único recurso fotográfico, un CTA y texto abierto reducen la competencia de señales.",
          "action": "No sumar tarjetas ni elementos decorativos."
        }
      ],
      "VIS-D04.03": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "headline",
            "body",
            "action",
            "helper"
          ],
          "source_refs": [
            "medium"
          ],
          "evidence": "Una promesa y un canal de solicitud se distinguen del texto de elegibilidad.",
          "action": "Mantener el orden previsto en pantalla pequeña."
        }
      ],
      "VIS-D05.01": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "headline",
            "emphasis",
            "body",
            "helper"
          ],
          "source_refs": [
            "brief",
            "canvas"
          ],
          "evidence": "El titular se reparte en dos cajas anchas; el cuerpo y la condición tienen wrap habilitado y alturas de 150 y 62 px.",
          "action": "Confirmar ajuste real de todos los literales."
        }
      ],
      "VIS-D05.02": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "headline",
            "emphasis",
            "body",
            "helper"
          ],
          "source_refs": [
            "direction"
          ],
          "evidence": "Los tamaños de titular, cuerpo y condición se distinguen; los pesos 700 y 400 crean jerarquía.",
          "action": "Preservar la diferenciación tipográfica."
        }
      ],
      "VIS-D05.03": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "headline",
            "body",
            "helper"
          ],
          "source_refs": [
            "identity",
            "canvas"
          ],
          "evidence": "Las áreas de texto son blancas y no dependen de contraste con fruta; 24 px de condición satisface el piso del candidato. El ajuste exacto depende de fuente renderizada.",
          "action": "Inspeccionar recorte y legibilidad a escala de uso."
        },
        {
          "id": "SELECTIVE_FOCUS",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "Guía especializada pertinente a la decisión de arte.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "headline"
          ],
          "source_refs": [
            "direction"
          ],
          "evidence": "Se solicita detalle del gesto y rostro, con fondo menos definido; el titular tiene su propio plano blanco.",
          "action": "Evaluar foco y lectura en el PNG."
        }
      ],
      "VIS-D06.01": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "headline",
            "action"
          ],
          "source_refs": [
            "medium"
          ],
          "evidence": "Fotografía central y enunciado editorial construyen anuncio, no interfaz de solicitud.",
          "action": "Conservar una sola invitación sin controles de app."
        }
      ],
      "VIS-D06.02": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "label",
            "kicker",
            "body",
            "action"
          ],
          "source_refs": [
            "direction"
          ],
          "evidence": "Cada capa comunica contexto, relato, explicación o invitación; no hay formas ornamentales separadas.",
          "action": "Mantener texto abierto y agrupación espacial."
        },
        {
          "id": "ANTI_PATTERN_AI",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "Guía especializada pertinente a la decisión de arte.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "label",
            "kicker",
            "body",
            "action"
          ],
          "source_refs": [
            "direction"
          ],
          "evidence": "Los textos abiertos y las dos columnas evitan encapsulación rutinaria; la acción única sí tiene función.",
          "action": "No convertir el pie en tarjetas."
        },
        {
          "id": "GRAPHIC_NARRATIVE",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "Guía especializada pertinente a la decisión de arte.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene"
          ],
          "source_refs": [
            "concept"
          ],
          "evidence": "La relación mano-fruta es el recurso narrativo; otro acento gráfico no aporta al mensaje.",
          "action": "No agregar motivos ornamentales."
        }
      ],
      "VIS-D06.03": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "action"
          ],
          "source_refs": [
            "direction"
          ],
          "evidence": "El interés del fruto y el verde comercial ocupan áreas diferentes; no se solicita un tercer acento gráfico.",
          "action": "Verificar que el verde siga reconocible."
        }
      ],
      "VIS-D07.01": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "headline"
          ],
          "source_refs": [
            "concept",
            "direction"
          ],
          "evidence": "El retrato documental y la tipografía plana comparten la tesis de elección cotidiana, con profundidad propuesta en la foto.",
          "action": "Conservar naturalidad de perspectiva y luz."
        },
        {
          "id": "SPATIAL_DEPTH",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "Guía especializada pertinente a la decisión de arte.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene"
          ],
          "source_refs": [
            "direction"
          ],
          "evidence": "El fruto, rostro y calle se organizan en distancias sucesivas sin requerir elementos 3D.",
          "action": "Comprobar anatomía y luz tras producción."
        }
      ],
      "VIS-D07.02": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene"
          ],
          "source_refs": [
            "concept",
            "brief"
          ],
          "evidence": "La instrucción describe una compra barrial plausible, sin atribuir la imagen a una empresa real ni declarar que ya existe.",
          "action": "Confirmar autenticidad visual cuando haya imagen."
        }
      ],
      "VIS-D07.03": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "headline",
            "action"
          ],
          "source_refs": [
            "medium"
          ],
          "evidence": "La expresión fotográfica sostiene el contexto, y los dos planos de lectura no añaden una complejidad innecesaria.",
          "action": "No exigir efectos adicionales por moda."
        }
      ],
      "VIS-D08.01": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "logo",
            "action",
            "headline"
          ],
          "source_refs": [
            "identity"
          ],
          "evidence": "La capa de logo exige el activo oficial; los roles de color y pesos proceden de la identidad. No se certifican píxeles aún.",
          "action": "Verificar los bytes y la fidelidad visual del logo."
        }
      ],
      "VIS-D08.02": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "logo",
            "action",
            "body"
          ],
          "source_refs": [
            "identity"
          ],
          "evidence": "Firma y CTA emplean identidad por función, sin cubrir todos los apoyos de verde.",
          "action": "Mantener uso localizado de color."
        }
      ],
      "VIS-D08.03": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "logo"
          ],
          "source_refs": [
            "identity",
            "direction"
          ],
          "evidence": "La identidad y copy son vinculantes; fotografía documental es una decisión contextual y no una norma de todos los anuncios.",
          "action": "No convertir esta distribución en regla universal."
        }
      ],
      "VIS-D09.01": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "headline",
            "label",
            "action"
          ],
          "source_refs": [
            "direction"
          ],
          "evidence": "La escena especifica gesto, luz y encuadre; los textos tienen posición y tratamiento positivos.",
          "action": "Conservar instrucciones concretas."
        },
        {
          "id": "ANTI_PATTERN_AI",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "Guía especializada pertinente a la decisión de arte.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "action"
          ],
          "source_refs": [
            "direction"
          ],
          "evidence": "El recurso pide gesto y luz concretos y excluye precios legibles; no se añaden números ni promesas.",
          "action": "Preservar esa instrucción de contenido."
        }
      ],
      "VIS-D09.02": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "logo",
            "headline",
            "body"
          ],
          "source_refs": [
            "canvas"
          ],
          "evidence": "El recurso no solicita texto y las capas propias contienen los literales; la fotografía no invade las cajas bloqueadas.",
          "action": "Verificar que el generador no duplique los textos."
        }
      ],
      "VIS-D09.03": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "logo",
            "helper"
          ],
          "source_refs": [
            "identity",
            "direction"
          ],
          "evidence": "Hay plan de foto, recurso de logo y cajas de texto; la imagen no se ha generado ni se garantiza su fidelidad.",
          "action": "Separar resultado de plan de QA real."
        }
      ],
      "VIS-D10.01": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "headline"
          ],
          "source_refs": [
            "concept",
            "medium"
          ],
          "evidence": "La decisión cotidiana hace específico el mensaje; no usa plantilla de dashboard ni requiere un efecto raro.",
          "action": "Conservar pertinencia antes que ornamentación."
        },
        {
          "id": "ANTI_PATTERN_AI",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "Guía especializada pertinente a la decisión de arte.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "headline"
          ],
          "source_refs": [
            "concept"
          ],
          "evidence": "El objeto de la compra responde al objetivo, no a una colección de adornos genéricos.",
          "action": "Conservar el motivo cotidiano."
        }
      ],
      "VIS-D10.02": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene"
          ],
          "source_refs": [
            "exploration",
            "concept"
          ],
          "evidence": "El plan elegido desarrolla el retrato; la otra alternativa suministrada describe bodegón lateral con calendario y bolsa. No son solo cambios de color.",
          "action": "Preservar la selección ya fijada."
        }
      ],
      "VIS-D10.03": [
        {
          "id": "CURRENT",
          "applicability": "APLICA",
          "phase": "BLUEPRINT",
          "reason": "La función del criterio aplica al plan estático de publicidad.",
          "trigger": "Relación entre el brief y el blueprint",
          "evidence_required": [
            "Instrucciones y geometría del plan"
          ],
          "status": "PASS",
          "layer_ids": [
            "scene",
            "action"
          ],
          "source_refs": [
            "concept",
            "medium"
          ],
          "evidence": "La franja de foto y la superficie de acción son decisiones legítimas en un anuncio informativo.",
          "action": "No imponer otro estilo sin defecto material."
        }
      ]
    }
  }
}''')

    def test_l07_chat_authored_responses_to_prompt(self):
        import saly_p5_executor_v1 as executor
        authored = self.l07_authored_fixture()
        visited = []
        def consume(pending):
            stage = pending["stage"]
            self.assertNotIn(stage, visited, "A new correction requires a new cognitive answer")
            visited.append(stage)
            reply = copy.deepcopy(authored[stage])
            reply["request_sha256"] = pending["request"]["sha256"]
            return reply
        def forbidden(*args):
            self.fail("Owner froze image generation")
        out, rc = executor.run_native_chat_session(REQUEST, consume_stage=consume,
            generate_image=forbidden, judge_image=forbidden, stop_before_image=True, flexible_copy=False)
        self.assertEqual(rc, 0, (out.get("code"), out.get("terminal"), visited))
        self.assertEqual(visited, [s for s in executor.NATIVE_CHAT_ROLES if s not in ("SITUATION", "IDEA", "LAYOUT_STUDY", "COLD_READ")])  # only on the opt-in situations route
        self.assertEqual(out["status"], "IMAGE_PROMPT_READY")
        self.assertEqual(out["state"]["answers"]["copy_response"]["copy"], authored["COPY"]["copy"])
        self.assertFalse(out["dispatch_attested"])
        self.assertFalse(out["operation_closed"])
        self.assertEqual(sorted(out["image_prompt"]["payload"]["texts"]), sorted(authored["COPY"]["copy"].values()))
        print("SALY_L07_CHAT_AUTHORED_VALIDATOR_READBACK=" + json.dumps({
            "visited": visited, "trace": out["trace"], "prompt_sha256": out["image_prompt"]["sha256"],
            "dispatch_attested": False, "images_generated": 0}, ensure_ascii=False, sort_keys=True))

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



    def composition_fixture(self):
        """Synthetic V4 composition answers shared by the V4 and V5-situation candidate tests."""
        from saly_copywriter_v1 import SLOT_LIMITS, FLEX_COPY_RESPONSE
        from saly_language_review_v1 import FLEX_REVIEW_RESPONSE
        from saly_creative_blueprint_handoff_v1 import COMPOSITION_REVIEW, observed_composition_family
        a=self.l07_authored_fixture()
        removed={"label","kicker","badge"}
        a["COPY"]["copy"]={k:v for k,v in a["COPY"]["copy"].items() if k not in removed}
        a["COPY"].update(schema=FLEX_COPY_RESPONSE,slot_decisions={k:{"decision":"OMIT" if k in removed else "INCLUDE","reason":"Caso contractual de aporte específico por rol."} for k in SLOT_LIMITS})
        texts=a["COPY"]["copy"]
        a["LANGUAGE_REVIEW"]={"schema":FLEX_REVIEW_RESPONSE,"reading":"Adelanto del sueldo ganado antes del pago.",
            "copy":copy.deepcopy(texts),"pending":[],"verdict":"APPROVED","issues":[],
            "reading_assessment":{"first_read":"Salario ganado antes del pago.","key_message":"Adelanto vía app.","mobile_effort":"LOW","conditions_preserved":True,
                "conditions_evidence":{"eligibility":{"slot":"helper","quote":"Para trabajadores de empresas con convenio."},"availability":{"slot":"helper","quote":"Sujeto a disponibilidad."}},"slots":{k:{"decision":"KEEP","contribution":"Función contractual de "+k,"reason":"Evidencia sintética del caso."} for k in texts}}}
        a["STRATEGY"]["message_priority"]=[k for k in a["STRATEGY"]["message_priority"] if k not in removed]
        a["STRATEGY"]["guardrails"][-1]="Conservar los literales elegidos y condiciones."
        for t,f in zip(a["ART_EXPLORATION_V3"]["territories"],["EDITORIAL","TYPE_LED"]):
            t["composition_intent"]={"family":f,"text_image_relation":"La acción cotidiana aporta contexto al acceso del salario.",
                "first_read":"Beneficio de salario ganado.","focal_strategy":"El gesto humano y el texto se complementan." if f=="EDITORIAL" else "Tipografía de alto contraste como único foco."}
        art=a["ART_BLUEPRINT"]
        art["backdrop_role"]="brand"
        art["layers"]=[r for r in art["layers"] if r["id"] not in removed]
        art["reading_order"]=[k for k in art["reading_order"] if k not in removed]
        for v in art["atlas_application"].values(): v["layers"]=[k for k in v["layers"] if k not in removed]
        for row in art["anti_pattern_review"]:
            row["layers"]=[k for k in row["layers"] if k not in removed] or ["headline"]
        for row in art["layers"]:
            if row["kind"]=="generated":
                row["box"]=[0,0,1080,1060]
                row["color_roles"]=["brand","lime"]
            if row["kind"]=="cta":
                row["cta_treatment"]={"mode":"EDITORIAL","radius_px":0,"padding_x_px":0,"stroke_px":0}
                row["color_roles"]=["cta"]
                row["instruction"]="Acción editorial sin caja, verde oficial sobre blanco."
        art["composition_plan"]={"family":"EDITORIAL","first_read":"El salario ganado puede adelantarse.",
            "text_image_relation":"La escena de compra cotidiana representa la utilidad del salario ganado.",
            "overlays":{k:{"scene_layers":["scene"],"contrast_plan":"Área superior naturalmente clara y de baja textura; utilizar tinta oscura.",
                          "focal_clearance":"Reservar la zona alta, rostro y mano fuera de la tipografía."} for k in ("headline","emphasis","logo")}}
        self.assertEqual(observed_composition_family(art["layers"]),"EDITORIAL")
        for code,facets in a["SPECIALIZED_REVIEW"]["criteria"].items():
            for row in facets: row["layer_ids"]=[k for k in row["layer_ids"] if k not in removed]
        a["SPECIALIZED_REVIEW"]["composition_review"]={k:{"status":"PASS","layer_ids":["headline","scene"],
            "evidence":"Fixture contractual de "+k+"; no inspección humana.","action":"Conservar propuesta para prueba."} for k in COMPOSITION_REVIEW}
        return a, texts

    composition_answers = composition_fixture

    def situation_fixture(self):
        """V5 candidate answers: the V4 fixture plus the situation fields (synthetic, not a model run)."""
        a, texts = self.composition_fixture()
        a["STRATEGY"].update(situation_id="SIT-GAS",
            moment="Se acabó el balón de gas con la olla ya puesta en la hornilla.",
            worker_today="Llama a un familiar para que le preste algo hasta el pago.",
            feeling="Apuro y algo de vergüenza de tener que pedir.")
        t1, t2 = a["ART_EXPLORATION_V3"]["territories"]
        old = {t1["name"]: "El balón que no espera", t2["name"]: "La olla vuelve a hervir"}
        t1.update(name="El balón que no espera", from_title="El balón que no espera", situation_id="SIT-GAS",
            level="SITUACION_CONCRETA", person_visible=True,
            concept="El gas se acaba con la olla en la hornilla y se resuelve en ese mismo momento.",
            narrative="La trabajadora vuelve del turno, cambia el balón y la cena sigue sin interrupción.",
            moment_shown="El balón vacío junto a la olla tapada.",
            focal_element="Las manos sobre la válvula del balón de gas.",
            image_adds="El balón nuevo ya conectado y la hornilla encendida: la cena sigue.")
        # The strategy fixed the situation: the second territory is another scene of the same moment.
        t2.update(name="La olla vuelve a hervir", from_title="La olla puesta y sin gas", situation_id="SIT-GAS",
            level="SITUACION_CONCRETA", person_visible=True,
            concept="La familia ya está a la mesa y la comida llega aunque el gas se acabó.",
            narrative="La hija prueba el guiso mientras su mamá guarda el celular y se sienta.",
            moment_shown="La mesa servida a medias y todos mirando hacia la cocina.",
            focal_element="La primera cucharada de la hija en la mesa.",
            image_adds="Toda la familia comiendo junta, con el plato servido y caliente.")
        a["ART_EXPLORATION_V3"]["title_pool"] = [
            {"title": "El balón que no espera", "situation_id": "SIT-GAS"},
            {"title": "La olla puesta y sin gas", "situation_id": "SIT-GAS"},
            {"title": "El taxímetro corre y no alcanza", "situation_id": "SIT-TAXI"},
            {"title": "Deposítame ahorita, estoy en el taxi", "situation_id": "SIT-TAXI"},
            {"title": "El último pasaje de la semana", "situation_id": "SIT-COMBI"},
            {"title": "La fiebre no espera al quince", "situation_id": "SIT-MEDICINA"},
            {"title": "La llamada que nadie quiere hacer", "situation_id": "SIT-LLAMADA"},
            {"title": "Del veinte en adelante se aprieta", "situation_id": "TRV-DIA20"}]
        sel = a["ART_SELECTION_V3"]
        sel["selected"] = old[sel["selected"]]
        sel["rejection_reasons"] = {old[k]: v for k, v in sel["rejection_reasons"].items()}
        for item in sel["comparison"].values():
            item["preferred"] = old.get(item["preferred"], item["preferred"])
        art = a["ART_BLUEPRINT"]
        chosen = next(t for t in (t1, t2) if t["name"] == sel["selected"])
        art["concept"] = chosen["concept"]
        art["exploration"] = [t1["name"], t2["name"]]
        art["artistic_vision"]["selected"] = chosen["name"]
        art["artistic_vision"]["territories"] = [{k: t[k] for k in ("name", "approach", "benefit", "risk", "counterfactual")}
                                                 for t in (t1, t2)]
        # Situation first: the situation is chosen before the copy, and the headline is born from it.
        from saly_creative_situations_v1 import SITUATION_RESPONSE
        a["SITUATION"] = {"schema": SITUATION_RESPONSE, "situation_id": "SIT-GAS",
            "moment": "Se acabó el balón de gas con la olla ya puesta en la hornilla.",
            "worker_today": "Llama a un familiar para que le preste algo hasta el pago.",
            "feeling": "Apuro y algo de vergüenza de tener que pedir.",
            "rationale": "Imprevisto del día, monto chico y hay que resolverlo ya.",
            "brief": {"objetivo": {"value": "Que sepan que pueden pedir su adelanto", "quote": "que sepan que pueden pedir"},
                      "publico": {"value": "Trabajadores con convenio", "quote": "trabajadores de empresas con convenio"},
                      "tono": {"value": "Cercano y claro", "quote": None},
                      "mensaje": {"value": "Pide parte de tu sueldo ya trabajado", "quote": "parte de su sueldo ya trabajado"}},
            "question": None}
        for row in art["layers"]:
            if row["kind"] == "generated":
                row["resource"] += " Detrás se ve el balón de gas recién conectado y la hornilla encendida."
        # The CTA is a button (brand direction) and the legal is smaller and not heavier than the body.
        for row in art["layers"]:
            if row["kind"] == "cta":
                row["cta_treatment"] = {"mode": "FILLED", "radius_px": 44, "padding_x_px": 32, "stroke_px": 0}
                row["color_roles"] = ["cta", "on_cta"]
                row["instruction"] = "Botón verde acción con texto blanco, forma propia y clara."
        # Boxes and sizes hold on the whole canvas: margins, phone size and text that fits.
        boxes = {"logo": [72, 48, 240, 90], "body": [56, 1080, 450, 90], "action": [600, 1080, 416, 88],
                 "helper": [56, 1210, 940, 76]}
        for row in art["layers"]:
            row["box"] = boxes.get(row["id"], row["box"])
            if row["id"] == "headline":
                row["text_layout"]["size_px"] = 68
            if row["id"] == "helper":
                row["text_layout"].update(size_px=28, line_height_px=36)
        for name, decision in (("VISUAL_INTEGRATION", "La escena sostiene el titular a la izquierda."),
                               ("SPATIAL_DEPTH", "La mano y el fruto adelante, la calle al fondo."),
                               ("SELECTIVE_FOCUS", "Las manos y el rostro con definición; la calle pierde detalle."),
                               ("ADVERTISING_CTA", "Botón verde con texto blanco bajo la escena.")):
            art["advertising_facets"][name]["decision"] = decision
        texts = dict(texts, headline="Se acabó el gas a media olla", body="Pide tu adelanto antes del día de pago.",
                     helper="Si tu empresa tiene convenio. Sujeto a disponibilidad.")
        a["LANGUAGE_REVIEW"]["reading_assessment"]["conditions_evidence"] = {
            "eligibility": {"slot": "helper", "quote": "Si tu empresa tiene convenio."},
            "availability": {"slot": "helper", "quote": "Sujeto a disponibilidad."}}
        a["COPY"]["copy"] = copy.deepcopy(texts)
        a["LANGUAGE_REVIEW"]["copy"] = copy.deepcopy(texts)
        self.write_measures(a["SPECIALIZED_REVIEW"], art)
        self.study_layouts(a)
        self.idea_first(a)
        a["COLD_READ"] = {"schema": "SALY_P5_COLD_READ_RESPONSE_V1", "offers": "Que me adelanten algo de lo que ya trabajé.",
                          "for_me": "Sí, si mi empresa tiene ese convenio.", "next_step": "Tocaría el botón para pedirlo.",
                          "seen_order": ["foto", "headline", "cta"], "looks_like": "ANUNCIO", "misreads": [], "remove": None}
        return a, texts

    @staticmethod
    def idea_first(a):
        """Three ideas and five headlines of the synthetic piece; the copy, the strategy and the scenes follow the chosen one."""
        from saly_p5_idea_v1 import RESPONSE
        name, other = a["STRATEGY"]["selected"], next(x for x in a["STRATEGY"]["alternatives"] if x != a["STRATEGY"]["selected"])
        copy = a["COPY"]["copy"]
        headline = " ".join(copy[k] for k in ("headline", "emphasis") if k in copy)
        truth = "Cuando se acaba el gas ya no hay tiempo de pedirle plata a nadie."
        a["IDEA"] = {"schema": RESPONSE, "ideas": [
            {"name": name, "human_truth": truth, "one_line": "La olla no se entera de que faltó el gas.", "device": "Inversión de lo esperado"},
            {"name": other, "human_truth": truth, "one_line": "El balón vacío pide su propio reemplazo.", "device": "Personificar un objeto"},
            {"name": "Contrarreloj", "human_truth": truth, "one_line": "La hornilla apagada frente a una mesa que ya espera.", "device": "Contraste"}],
            "chosen": name, "why": "Muestra la salida y no el apuro.",
            "discarded": {other: "Hace reír, pero no llega al sueldo.", "Contrarreloj": "Se queda en el problema."},
            "headlines": [{"text": headline, "path": "lo que se ve"}, {"text": "¿Y ahora con qué cocino?", "path": "una pregunta"},
                          {"text": "La hornilla se rindió primero", "path": "un giro"}, {"text": "Mamá, ¿ya está la comida?", "path": "lo que alguien dice"},
                          {"text": "El balón vacío no pidió permiso", "path": "un giro"}],
            "headline": headline, "headline_why": "Nombra el momento con palabras de casa."}
        for t, device in zip(a["ART_EXPLORATION_V3"]["territories"], ("Inversión de lo esperado", "Detalle mínimo")):
            t["approach"] = f"Recurso: {device}. {t['approach']}"
        vision = a["ART_BLUEPRINT"]["artistic_vision"]["territories"]
        for row, t in zip(vision, a["ART_EXPLORATION_V3"]["territories"]):
            row["approach"] = t["approach"]

    @staticmethod
    def study_layouts(a):
        """Three layouts of the synthetic piece; the plan of the fixture comes from the first one."""
        from saly_p5_layout_v1 import RESPONSE, measures
        plan = {k: list(l["box"]) for l in a["ART_BLUEPRINT"]["layers"] for k in (["logo"] if l["kind"] == "logo" else l["copy_keys"])}
        options = [
            ("Titular sobre la calle", "El balón de gas nuevo queda en las manos, al centro, y el titular se apoya en la pared alta.",
             "La hornilla encendida queda en segundo plano.", dict(plan, scene=[0, 0, 1080, 1060], focus=[120, 440, 840, 560])),
            ("Columna junto a la olla", "La olla y la hornilla caen a la derecha; la cena sigue y los textos bajan en columna a su lado.",
             "El titular se parte en más líneas.", {"scene": [0, 0, 1080, 1350], "focus": [600, 380, 420, 640], "logo": [64, 64, 154, 96],
             "headline": [64, 400, 440, 260], "emphasis": [64, 670, 440, 180], "body": [64, 880, 440, 130], "cta": [64, 1040, 416, 88],
             "helper": [64, 1156, 440, 100]}),
            ("La válvula manda arriba", "Las manos sobre la válvula abren la pieza y el titular responde abajo, a la derecha del balón.",
             "El beneficio se lee en segundo lugar.", {"scene": [0, 0, 1080, 1350], "focus": [120, 120, 500, 560], "logo": [860, 64, 154, 90],
             "headline": [380, 790, 636, 120], "emphasis": [380, 920, 636, 90], "body": [380, 1036, 636, 60], "cta": [600, 1126, 416, 88],
             "helper": [496, 1240, 520, 66]})]
        a["LAYOUT_STUDY"] = {"schema": RESPONSE, "options": [dict(zip(("name", "born_from", "gives_up", "boxes"), o)) for o in options]}
        free = {o[0]: measures(o[3])["largest_free_pct"] for o in options}
        a["ART_BLUEPRINT"]["layout_choice"] = {
            "chosen": options[0][0], "reason": f"Las manos y el titular se leen juntos; deja {free[options[0][0]]} % libre.",
            "discarded": {n: f"Libera {free[n]} % para la foto, pero el titular pierde fuerza." for n in list(free)[1:]}}

    @staticmethod
    def write_measures(review, art):
        """The judge writes the two measures of the plan it reviews."""
        from saly_creative_situations_v1 import measured_proportion
        seen = measured_proportion(art)
        for question, key in (("focal_competition", "text_area_pct"), ("mobile_legibility", "smallest_text_phone_px")):
            review["composition_review"][question]["evidence"] = f"Fixture contractual: {key} {seen[key]}; no inspección humana."

    def test_situation_route_v5_candidate(self):
        """V5 situation route through the real chain controls; answers are synthetic, not GPT."""
        from saly_p5_executor_v1 import run_native_chat_session
        a, _ = self.situation_fixture()
        def consume_with(answers):
            def consume(pending):
                r = copy.deepcopy(answers[pending["stage"]]); r["request_sha256"] = pending["request"]["sha256"]; return r
            return consume
        out, rc = run_native_chat_session(REQUEST, consume_stage=consume_with(a), stop_before_image=True, situations=True)
        self.assertEqual((rc, out["status"]), (0, "IMAGE_PROMPT_READY"), out.get("code"))
        self.assertEqual(out["state"]["schema"], run.OFFICIAL_STATE)  # main: new sessions read the official sources by default
        self.assertIn("situation_bank_sha256", out["state"])
        self.assertEqual([e["stage"] for e in out["trace"]][:5], ["SITUATION", "IDEA", "COPY", "LANGUAGE_REVIEW", "STRATEGY"])
        strategy_req = run.replay({**copy.deepcopy(out["state"]), "answers": {k: v for k, v in out["state"]["answers"].items()
                                   if k in ("copy_response", "language_review_response")}, "attempts": []})
        self.assertEqual(strategy_req["stage"], "STRATEGY")
        self.assertIn("situation_bank", strategy_req["request"]["payload"])
        self.assertEqual(strategy_req["situation_context"]["payload"]["situation"]["situation_id"], "SIT-GAS")
        # Nothing is written before the situation: the first request is SITUATION, and COPY receives it.
        first = run.replay(run.start(REQUEST, prior_families=[], situations=True))
        self.assertEqual(first["stage"], "SITUATION")
        s1 = run.start(REQUEST, prior_families=[], situations=True)
        sit = copy.deepcopy(a["SITUATION"]); sit["request_sha256"] = first["request"]["sha256"]
        nxt = run.answer(s1, sit)
        self.assertEqual(nxt["stage"], "IDEA")
        nxt = run.answer(s1, dict(copy.deepcopy(a["IDEA"]), request_sha256=nxt["request"]["sha256"]))
        self.assertEqual(nxt["stage"], "COPY")
        self.assertEqual(nxt["situation_context"]["payload"]["situation"]["moment"], a["SITUATION"]["moment"])
        # A generic headline is refused by code; the session asks COPY again with the cause, then blocks.
        generic = copy.deepcopy(a); generic["COPY"]["copy"]["headline"] = "Un imprevisto no espera"
        generic["LANGUAGE_REVIEW"]["copy"]["headline"] = "Un imprevisto no espera"
        out, rc = run_native_chat_session(REQUEST, consume_stage=consume_with(generic), stop_before_image=True, situations=True)
        self.assertEqual(rc, 1)
        self.assertIn("SIT_COPY_HEADLINE_NOT_FROM_SITUATION", out.get("code", ""))
        rejected = [e for e in out["trace"] if e.get("state") == "RESPONSE_REJECTED"]
        self.assertEqual([(e["stage"], e["retry"]) for e in rejected], [("COPY", 1), ("COPY", 2), ("COPY", 3)])
        # Self-correction: the second answer, written after reading the cause, is accepted.
        seen = []
        def correcting(pending):
            src = generic if pending["stage"] == "COPY" and "previous_rejection" not in pending else a
            seen.append((pending["stage"], pending.get("previous_rejection", {}).get("cause")))
            r = copy.deepcopy(src[pending["stage"]]); r["request_sha256"] = pending["request"]["sha256"]; return r
        out, rc = run_native_chat_session(REQUEST, consume_stage=correcting, stop_before_image=True, situations=True)
        self.assertEqual((rc, out["status"]), (0, "IMAGE_PROMPT_READY"), out.get("code"))
        self.assertIn(("COPY", "SIT_COPY_HEADLINE_NOT_FROM_SITUATION"), seen)
        # The strategy cannot change the situation chosen first.
        moved = copy.deepcopy(a); moved["STRATEGY"]["situation_id"] = "SIT-TAXI"
        out, rc = run_native_chat_session(REQUEST, consume_stage=consume_with(moved), stop_before_image=True, situations=True)
        self.assertEqual(rc, 1)
        self.assertIn("P5_STRATEGY_SITUATION_CHANGED", out.get("code", ""))
        # V4 strategy answers without situation fields are refused on this route.
        v4, _ = self.composition_fixture()
        v4s = copy.deepcopy(a); v4s["STRATEGY"] = v4["STRATEGY"]
        out, rc = run_native_chat_session(REQUEST, consume_stage=consume_with(v4s), stop_before_image=True, situations=True)
        self.assertEqual(rc, 1)
        self.assertIn("STRATEGY_RESPONSE_FIELDS", out.get("code", ""))
        # A V5-like calendar territory is refused even with the situation fields.
        cal = copy.deepcopy(a)
        cal["ART_EXPLORATION_V3"]["title_pool"].append({"title": "Una página antes", "situation_id": "TRV-YATRABAJE"})
        cal["ART_EXPLORATION_V3"]["territories"][1].update(from_title="Una página antes", situation_id="TRV-YATRABAJE",
            level="SITUACION_TRANSVERSAL", focal_element="La hoja del calendario que se levanta antes de tiempo.")
        out, rc = run_native_chat_session(REQUEST, consume_stage=consume_with(cal), stop_before_image=True, situations=True)
        self.assertEqual(rc, 1)
        self.assertIn("SIT_FOCAL_CLICHE:CL-CALENDARIO", out.get("code", ""))
        # The situation was fixed before the copy: a territory of another one is refused, whatever its level.
        scale = copy.deepcopy(a)
        scale["ART_EXPLORATION_V3"]["title_pool"].append({"title": "Es plata que ya trabajé", "situation_id": "TRV-YATRABAJE"})
        scale["ART_EXPLORATION_V3"]["territories"][1].update(from_title="Es plata que ya trabajé", situation_id="TRV-YATRABAJE",
            level="SITUACION_TRANSVERSAL", person_visible=False)
        scale["ART_SELECTION_V3"]["selected"] = "La olla vuelve a hervir"
        scale["ART_SELECTION_V3"]["rejection_reasons"] = {"El balón que no espera": "Caso negativo: elige el nivel inferior."}
        out, rc = run_native_chat_session(REQUEST, consume_stage=consume_with(scale), stop_before_image=True, situations=True)
        self.assertEqual(rc, 1)
        self.assertIn("SIT_TERRITORY_CHANGES_THE_SITUATION", out.get("code", ""))
        # The default V4 route is unchanged.
        out, rc = run_native_chat_session(REQUEST, consume_stage=consume_with(v4), stop_before_image=True)
        self.assertEqual((rc, out["status"]), (0, "IMAGE_PROMPT_READY"), out.get("code"))
        self.assertNotIn("situation_bank_sha256", out["state"])
        print("SALY_V5_SITUATION_ROUTE: PASS; SITUATION_FIRST; GENERIC_HEADLINE_REFUSED; SELF_CORRECTION; V4_ANSWERS_REFUSED; CALENDAR_REFUSED; SCALE_ENFORCED; V4_DEFAULT_UNCHANGED")

    def test_situation_compact_output_and_judge_return_to_copy(self):
        """Shorter plan and judge, and the plan judge sending the text back to the copy (synthetic answers)."""
        from saly_p5_executor_v1 import run_native_chat_session
        a, _ = self.situation_fixture()
        full = json.dumps(a["ART_BLUEPRINT"], ensure_ascii=False) + json.dumps(a["SPECIALIZED_REVIEW"], ensure_ascii=False)

        def compact(answers):
            c = copy.deepcopy(answers)
            c["ART_BLUEPRINT"]["artistic_vision"].pop("territories")
            for links in c["ART_BLUEPRINT"]["direction_bindings"].values():
                for link in links:
                    if link["layer_excerpt"] == link["source_excerpt"]:
                        link.pop("layer_excerpt")
            for code, facets in c["SPECIALIZED_REVIEW"]["criteria"].items():
                c["SPECIALIZED_REVIEW"]["criteria"][code] = [
                    {k: f[k] for k in ("id", "status", "layer_ids", "evidence")}
                    if f["applicability"] == "APLICA" and f["status"] == "PASS" and (f["layer_ids"] or f["source_refs"]) else f
                    for f in facets]
            return c
        short = compact(a)
        shorter = json.dumps(short["ART_BLUEPRINT"], ensure_ascii=False) + json.dumps(short["SPECIALIZED_REVIEW"], ensure_ascii=False)
        self.assertLess(len(shorter), len(full))

        def consume_with(answers, log=None):
            def consume(pending):
                if log is not None:
                    log.append(pending)
                r = copy.deepcopy(answers[pending["stage"]]); r["request_sha256"] = pending["request"]["sha256"]; return r
            return consume
        log = []
        out, rc = run_native_chat_session(REQUEST, consume_stage=consume_with(short, log), stop_before_image=True, situations=True)
        self.assertEqual((rc, out["status"]), (0, "IMAGE_PROMPT_READY"), out.get("code"))
        self.assertIn("output_compaction", next(p for p in log if p["stage"] == "ART_BLUEPRINT"))
        self.assertIn("output_compaction", next(p for p in log if p["stage"] == "SPECIALIZED_REVIEW"))
        # The same final prompt as with the full answers: the code filled exactly what was skipped.
        ref, rc2 = run_native_chat_session(REQUEST, consume_stage=consume_with(a), stop_before_image=True, situations=True)
        self.assertEqual(rc2, 0)
        self.assertEqual(out["image_prompt"]["payload"]["prompt"], ref["image_prompt"]["payload"]["prompt"])

        # The judge returns the text to the copy: a real ADJUST facet on the headline layer.
        heads = [l["id"] for l in a["ART_BLUEPRINT"]["layers"] if l.get("copy_keys") == ["headline"]]
        self.assertTrue(heads)
        code = next(iter(a["SPECIALIZED_REVIEW"]["criteria"]))
        returning = copy.deepcopy(a["SPECIALIZED_REVIEW"])
        f0 = returning["criteria"][code][0]
        f0.update(applicability="APLICA", phase="BLUEPRINT", status="ADJUST", layer_ids=heads,
                  evidence="El titular no nombra el momento elegido.", action="Volver al copy y anclar el titular.")
        returning["return_to"] = {"stage": "COPY", "criterion": code, "facet": f0["id"]}
        fixed_head = "Sin gas y con la olla puesta"
        rounds = {"review": 0, "copy": 0}

        def judge_flow(pending):
            st = pending["stage"]
            if st == "SPECIALIZED_REVIEW":
                rounds["review"] += 1
                r = copy.deepcopy(returning if rounds["review"] == 1 else a["SPECIALIZED_REVIEW"])
            elif st == "COPY" and pending["request"]["payload"].get("schema") == "SALY_P5_JUDGE_COPY_CORRECTION_REQUEST_V1":
                rounds["copy"] += 1
                self.assertEqual(pending["request"]["payload"]["judge_finding"]["evidence"], f0["evidence"])
                c = copy.deepcopy(a["COPY"]); c["copy"]["headline"] = fixed_head
                c["request_sha256"] = pending["request"]["payload"]["original_copy_request"]["sha256"]
                return {"schema": "SALY_P5_COPY_CORRECTION_RESPONSE_V1", "request_sha256": pending["request"]["sha256"], "copy_response": c}
            elif st == "LANGUAGE_REVIEW" and rounds["copy"]:
                r = copy.deepcopy(a["LANGUAGE_REVIEW"]); r["copy"]["headline"] = fixed_head
            else:
                r = copy.deepcopy(a[st])
            r["request_sha256"] = pending["request"]["sha256"]; return r
        out, rc = run_native_chat_session(REQUEST, consume_stage=judge_flow, stop_before_image=True, situations=True)
        self.assertEqual((rc, out["status"]), (0, "IMAGE_PROMPT_READY"), out.get("code"))
        stages = [e["stage"] for e in out["trace"]]
        self.assertEqual(stages[stages.index("SPECIALIZED_REVIEW") + 1], "COPY")
        self.assertEqual(len(out["state"]["judge_copy_returns"]), 1)
        self.assertEqual(out["state"]["answers"]["copy_response"]["copy"]["headline"], fixed_head)
        self.assertEqual(run.replay(copy.deepcopy(out["state"]))["stage"], "IMAGE_PROMPT")
        # A return to the copy must cite a facet on a text layer; a scene-only facet is refused.
        scene = [l["id"] for l in a["ART_BLUEPRINT"]["layers"] if not l.get("copy_keys")]
        bad = copy.deepcopy(returning); bad["criteria"][code][0]["layer_ids"] = scene[:1]
        def bad_flow(pending):
            r = copy.deepcopy(bad if pending["stage"] == "SPECIALIZED_REVIEW" else a[pending["stage"]])
            r["request_sha256"] = pending["request"]["sha256"]; return r
        out, rc = run_native_chat_session(REQUEST, consume_stage=bad_flow, stop_before_image=True, situations=True)
        self.assertEqual(rc, 1)
        self.assertIn("SIT_JUDGE_RETURN_NOT_A_TEXT_LAYER", out.get("code", ""))
        print("SALY_V5_COMPACT_AND_JUDGE_RETURN: PASS; SAME_PROMPT; JUDGE_TO_COPY; SCENE_ONLY_RETURN_REFUSED")

    def test_situation_cta_button_and_legal_secondary(self):
        """Run 03 (owner): the CTA got lost as plain text and the legal looked like the body."""
        from saly_p5_executor_v1 import run_native_chat_session, _qa_questions
        from saly_creative_cognition_v44 import QUESTIONS, validate_visual_findings
        a, _ = self.situation_fixture()
        def consume_with(answers):
            def consume(pending):
                r = copy.deepcopy(answers[pending["stage"]]); r["request_sha256"] = pending["request"]["sha256"]; return r
            return consume
        out, rc = run_native_chat_session(REQUEST, consume_stage=consume_with(a), stop_before_image=True, situations=True)
        self.assertEqual((rc, out["status"]), (0, "IMAGE_PROMPT_READY"), out.get("code"))
        self.assertIn("Botón de color sólido", out["image_prompt"]["payload"]["prompt"])
        # A text-only CTA (what run 03 drew) is refused by code; the plan is asked again with the cause.
        plain = copy.deepcopy(a)
        for row in plain["ART_BLUEPRINT"]["layers"]:
            if row["kind"] == "cta":
                row["cta_treatment"] = {"mode": "EDITORIAL", "radius_px": 0, "padding_x_px": 0, "stroke_px": 0}
                row["color_roles"] = ["cta"]
        out, rc = run_native_chat_session(REQUEST, consume_stage=consume_with(plain), stop_before_image=True, situations=True)
        self.assertEqual(rc, 1)
        self.assertIn("SIT_CTA_MUST_BE_BUTTON", out.get("code", ""))
        self.assertTrue(any(e.get("cause") == "SIT_CTA_MUST_BE_BUTTON" for e in out["trace"]))
        # The legal of run 03: heavier than the body and almost the same size.
        heavy = copy.deepcopy(a)
        for row in heavy["ART_BLUEPRINT"]["layers"]:
            if row.get("copy_keys") == ["helper"]:
                row["font_weight"] = 500
                row["text_layout"].update(size_px=29, line_height_px=36)
            if row.get("copy_keys") == ["body"]:
                row["font_weight"] = 400
                row["text_layout"].update(size_px=34, line_height_px=42)
        out, rc = run_native_chat_session(REQUEST, consume_stage=consume_with(heavy), stop_before_image=True, situations=True)
        self.assertEqual(rc, 1)
        self.assertIn("SIT_LEGAL_NOT_SECONDARY", out.get("code", ""))
        # The image judge asks about the CTA and the legal on this route only.
        q = _qa_questions(True)
        self.assertEqual(set(q) - set(QUESTIONS), {"ACTION_VISIBLE", "LEGAL_SECONDARY", "AD_NOT_SLIDE", "TEXT_LOAD", "ONE_DOMINANT",
                                                 "LOGO_FAITHFUL", "TYPE_AND_EDGE", "STORY_VISIBLE", "REAL_SCALE"})
        self.assertEqual(_qa_questions(False), QUESTIONS)
        sha = "a" * 64
        ok = {"status": "PASS", "observation": "Visible.", "region": "Zona baja.", "cause": None, "confidence": None,
              "correction": None, "evidence_refs": [sha]}
        crit = {k: dict(ok) for k in QUESTIONS}
        with self.assertRaisesRegex(ValueError, "COGNITION_REVIEW_COVERAGE"):
            validate_visual_findings(crit, sha, "b" * 64, [], q)
        # The default route is unchanged: V4 still allows a text-only CTA.
        v4, _ = self.composition_fixture()
        out, rc = run_native_chat_session(REQUEST, consume_stage=consume_with(v4), stop_before_image=True)
        self.assertEqual((rc, out["status"]), (0, "IMAGE_PROMPT_READY"), out.get("code"))
        print("SALY_V5_CTA_AND_LEGAL: PASS; BUTTON_REQUIRED; LEGAL_SECONDARY; IMAGE_QA_ASKS_BOTH; V4_UNCHANGED")

    def test_repeated_blocks_travel_once(self):
        """The model gets each large block once; the sealed request is rebuilt byte by byte."""
        from saly_p5_executor_v1 import run_native_chat_session, expand_transport
        a, _ = self.situation_fixture()
        saved, hidden, states = {}, {}, []
        real = run.replay
        def watched(state):
            states.append(copy.deepcopy(state)); return real(state)
        self.addCleanup(setattr, run, "replay", real)
        run.replay = watched
        def consume(pending):
            full = expand_transport(pending)["request"]
            if "hidden_author_reasons" in pending:
                # Reviewers: the only difference with the sealed request is the reasons it names as hidden.
                hidden[pending["stage"]] = pending["hidden_author_reasons"]
                self.assertNotEqual(run.seal(full["payload"]), full)
                canonical = run.replay(json.loads(json.dumps(states[-1])))["request"]
                for path in pending["hidden_author_reasons"]:
                    node, source, keys = full["payload"], canonical["payload"], path.split("/")
                    for key in keys[:-1]:
                        key = int(key) if key.isdigit() else key
                        node, source = node[key], source[key]
                    node[keys[-1]] = source[keys[-1]]
            self.assertEqual(run.seal(full["payload"]), full)
            if "transport" in pending:
                saved[pending["stage"]] = pending["transport"]["saved_chars"]
                self.assertLess(len(json.dumps(pending["request"])), len(json.dumps(full)))
            r = copy.deepcopy(a[pending["stage"]]); r["request_sha256"] = full["sha256"]; return r
        out, rc = run_native_chat_session(REQUEST, consume_stage=consume, stop_before_image=True, situations=True)
        self.assertEqual((rc, out["status"]), (0, "IMAGE_PROMPT_READY"), out.get("code"))
        self.assertEqual(set(saved), {"ART_EXPLORATION_V3", "ART_SELECTION_V3", "ART_BLUEPRINT"})
        self.assertGreater(min(saved.values()), 15000)
        self.assertEqual(set(hidden), {"LANGUAGE_REVIEW", "ART_SELECTION_V3", "SPECIALIZED_REVIEW"})
        print("SALY_P5_COMPACT_TRANSPORT: PASS; SEALED_REQUEST_REBUILT; SAVED", sum(saved.values()))

    def test_review_of_another_piece_is_refused(self):
        """A judge that approves without naming this plan does not open the way to the image."""
        from saly_creative_situations_v1 import check_review_is_about_this_plan as check
        a, texts = self.situation_fixture()
        art, review = a["ART_BLUEPRINT"], a["SPECIALIZED_REVIEW"]
        check(review, art, texts)
        with self.assertRaisesRegex(ValueError, "SIT_REVIEW_QUOTES_ANOTHER_PIECE:Conoce SALY"):
            check(review, art, dict(texts, cta="Pide tu adelanto"))
        stamp = copy.deepcopy(review)
        for rows in stamp["criteria"].values():
            for row in rows:
                row["evidence"] = "Cumple correctamente con los lineamientos solicitados."
        with self.assertRaisesRegex(ValueError, "SIT_REVIEW_NOT_ABOUT_THIS_PLAN"):
            check(stamp, art, texts)
        from saly_p5_executor_v1 import run_native_chat_session
        def consume(pending):
            r = copy.deepcopy(stamp if pending["stage"] == "SPECIALIZED_REVIEW" else a[pending["stage"]])
            r["request_sha256"] = pending["request"]["sha256"]; return r
        out, rc = run_native_chat_session(REQUEST, consume_stage=consume, stop_before_image=True, situations=True)
        self.assertEqual((rc, out["code"]), (1, "SIT_REVIEW_NOT_ABOUT_THIS_PLAN"))
        print("SALY_P5_REVIEW_NAMES_THE_PLAN: PASS; OTHER_PIECE_REFUSED; RUBBER_STAMP_REFUSED")

    def test_slide_like_piece_stops_before_the_image(self):
        """Owner, 22/12/2026: this real piece came back as a slide. The plan must be refused, with no image spent."""
        from saly_creative_situations_v1 import check_ad_layout
        from saly_p5_executor_v1 import run_native_chat_session
        a, _ = self.situation_fixture()
        def consume_with(answers):
            def consume(pending):
                r = copy.deepcopy(answers[pending["stage"]]); r["request_sha256"] = pending["request"]["sha256"]; return r
            return consume
        def blocked(answers, code):
            images = []
            out, rc = run_native_chat_session(REQUEST, consume_stage=consume_with(answers), situations=True,
                                              generate_image=lambda *x, **k: images.append(1), judge_image=lambda *x, **k: None)
            self.assertEqual((rc, images), (1, []))
            self.assertIn(code, out.get("code", ""))
        # Boxes measured on the rejected image (1122 x 1402), scaled to 1080 x 1350.
        measured = {"logo": [440, 16, 202, 130], "headline": [130, 155, 820, 78], "emphasis": [130, 236, 820, 78],
                    "scene": [0, 325, 1080, 620], "body": [100, 975, 880, 135], "action": [256, 1137, 568, 98],
                    "helper": [105, 1250, 870, 72]}
        piece = copy.deepcopy(a)
        for row in piece["ART_BLUEPRINT"]["layers"]:
            row["box"] = measured[row["id"]]
            if row["text_layout"]:
                row["text_layout"]["align"] = "center"
                if row["id"] in ("headline", "emphasis"):
                    row["text_layout"].update(size_px=70, line_height_px=76)
        territory = a["ART_EXPLORATION_V3"]["territories"][0]
        with self.assertRaisesRegex(ValueError, "SIT_SLIDE_STACKED_SCENE"):
            check_ad_layout(piece["ART_BLUEPRINT"], territory)
        # The family that describes it is refused at the exploration, before any plan is written.
        bands = copy.deepcopy(a)
        bands["ART_EXPLORATION_V3"]["territories"][0]["composition_intent"]["family"] = "BANDS"
        blocked(bands, "SIT_SLIDE_FAMILY")
        # The same stack with a narrower photo passes as EDITORIAL, and the plan is still refused.
        narrow = copy.deepcopy(piece)
        next(l for l in narrow["ART_BLUEPRINT"]["layers"] if l["id"] == "scene")["box"] = [100, 325, 880, 620]
        narrow["ART_BLUEPRINT"]["composition_plan"]["overlays"] = {}
        blocked(narrow, "LAYOUT_PLAN_IS_ANOTHER_LAYOUT")  # it left the studied layout
        with self.assertRaisesRegex(ValueError, "SIT_SLIDE_STACKED_SCENE"):
            check_ad_layout(narrow["ART_BLUEPRINT"], territory)
        stacked = copy.deepcopy(a)
        stacked["LAYOUT_STUDY"]["options"][0]["boxes"].update(scene=[100, 440, 880, 600], focus=[300, 460, 480, 560])
        blocked(stacked, "LAYOUT_SLIDE_STACKED_SCENE")
        # A full photo behind the same centred stack is the same slide.
        full = copy.deepcopy(piece["ART_BLUEPRINT"])
        next(l for l in full["layers"] if l["id"] == "scene")["box"] = [0, 0, 1080, 1350]
        with self.assertRaisesRegex(ValueError, "SIT_SLIDE_ALL_CENTERED"):
            check_ad_layout(full, territory)
        next(l for l in full["layers"] if l["id"] == "body")["text_layout"]["align"] = "left"
        with self.assertRaisesRegex(ValueError, "SIT_LOGO_CROWDED"):
            check_ad_layout(full, territory)
        # The scene must show what the idea promised, and the idea cannot be the headline's problem again.
        lost = copy.deepcopy(a)
        for row in lost["ART_BLUEPRINT"]["layers"]:
            if row["kind"] == "generated":
                row["resource"] = row["resource"].split(" Detrás se ve")[0]
        blocked(lost, "SIT_SCENE_LOST_THE_IDEA")
        same = copy.deepcopy(a)
        t = same["ART_EXPLORATION_V3"]["territories"][0]
        t["image_adds"] = t["moment_shown"]
        blocked(same, "SIT_IMAGE_REPEATS_THE_PROBLEM")
        # Text beside the scene and a text-only piece stay allowed.
        side = copy.deepcopy(a["ART_BLUEPRINT"])
        next(l for l in side["layers"] if l["id"] == "scene")["box"] = [540, 0, 540, 1350]
        next(l for l in side["layers"] if l["id"] == "headline")["box"] = [56, 236, 470, 90]
        check_ad_layout(side, territory)
        side["layers"] = [l for l in side["layers"] if l["kind"] != "generated"]
        check_ad_layout(side, territory)
        print("SALY_P5_SLIDE_GATE: PASS; REJECTED_PIECE_STOPPED; NO_IMAGE_SPENT; SIDE_AND_TYPE_ALLOWED")

    def test_each_piece_composes_its_own_layout(self):
        """Owner, 22/12/2026: a fixed set of layouts makes every piece look the same."""
        from saly_p5_executor_v1 import run_native_chat_session
        import saly_p5_layout_v1 as lay
        a, _ = self.situation_fixture()
        def session(change=lambda x: None, **extra):
            answers = copy.deepcopy(a); change(answers); seen = []
            def consume(pending):
                seen.append(pending)
                r = copy.deepcopy(answers[pending["stage"]]); r["request_sha256"] = pending["request"]["sha256"]; return r
            out, rc = run_native_chat_session(REQUEST, consume_stage=consume, stop_before_image=True, situations=True, **extra)
            return out, rc, seen
        def blocked(change, code, **extra):
            out, rc, seen = session(change, **extra)
            self.assertEqual(rc, 1)
            self.assertIn(code, out.get("code", ""))
            return seen
        out, rc, seen = session()
        self.assertEqual((rc, out["status"]), (0, "IMAGE_PROMPT_READY"), out.get("code"))
        self.assertIn("LAYOUT_STUDY", [p["stage"] for p in seen])
        # The director sees every option measured, and so does the plan judge.
        measured = next(p for p in seen if p["stage"] == "ART_BLUEPRINT")["request"]["payload"]["layout_decision"]["payload"]["options"]
        self.assertTrue(all(o["measures"]["largest_free_pct"] and len(o["traits"]) == 7 for o in measured))
        self.assertTrue(all(o["measures"]["largest_empty_pct"] <= o["measures"]["largest_free_pct"] for o in measured))
        # The column of the real gas run, 22/12/2026: a quarter of the canvas, at the bottom, held nothing.
        column = {"scene": [0, 0, 1080, 1350], "focus": [40, 100, 460, 790], "logo": [860, 1180, 150, 64], "headline": [520, 260, 510, 264],
                  "body": [520, 558, 510, 132], "cta": [520, 728, 420, 92], "helper": [520, 840, 510, 80]}
        self.assertEqual(lay.measures(column)["largest_empty_pct"], 25.4)
        judged = next(p for p in seen if p["stage"] == "SPECIALIZED_REVIEW")["layout_options"]
        self.assertEqual((len(judged["options"]), judged["chosen"]), (3, "Titular sobre la calle"))
        self.assertNotIn("born_from", judged["options"][0])  # the author's reasons stay out of the review
        self.assertIn("Lo primero que se mira en la foto", out["image_prompt"]["payload"]["prompt"])
        # The next piece cannot repeat this one, and the record says exactly what to avoid.
        self.assertEqual(out["layout_record"]["layout"], "Titular sobre la calle")
        blocked(lambda x: None, "LAYOUT_REPEATS_A_RECENT_PIECE", prior_layouts=[{k: v for k, v in out["layout_record"].items() if k not in ("headline", "device")}])
        self.assertEqual(session(prior_layouts=[])[1], 0)
        # A small shift or the mirror image is not another layout.
        options = [o["boxes"] for o in a["LAYOUT_STUDY"]["options"]]
        nudged = {k: b if k == "scene" else [b[0], b[1] + 20, *b[2:]] for k, b in options[1].items()}
        mirror = {k: [1080 - b[0] - b[2], *b[1:]] for k, b in options[1].items()}
        self.assertTrue(lay.same_layout(options[1], nudged) and lay.same_layout(options[1], mirror))
        def options_of(x):
            return x["LAYOUT_STUDY"]["options"]
        blocked(lambda x: options_of(x)[2].update(boxes=nudged), "LAYOUT_OPTIONS_ALIKE")
        blocked(lambda x: options_of(x).pop(), "LAYOUT_STUDY_OPTIONS")
        blocked(lambda x: options_of(x)[1].update(born_from="Porque una columna siempre funciona bien en redes."), "LAYOUT_NOT_BORN_FROM_THIS_PIECE")
        blocked(lambda x: options_of(x)[1]["boxes"].update(focus=[64, 380, 600, 640]), "LAYOUT_TEXT_COVERS_THE_FOCUS")
        blocked(lambda x: options_of(x)[1]["boxes"].update(emphasis=[64, 670, 440, 60]), "LAYOUT_TEXT_DOES_NOT_FIT")
        # The choice reads the measures, and the plan is the layout that was chosen.
        blocked(lambda x: x["ART_BLUEPRINT"]["layout_choice"].update(reason="Se ve mejor que las otras."), "LAYOUT_CHOICE_WITHOUT_MEASURE")
        def other(x):
            c = x["ART_BLUEPRINT"]["layout_choice"]
            c["discarded"][c["chosen"]] = c["reason"]
            c.update(chosen="Columna junto a la olla", reason=c["discarded"].pop("Columna junto a la olla"))
        blocked(other, "LAYOUT_PLAN_IS_ANOTHER_LAYOUT")
        # When the image sends the piece back to art, the layout is composed again for the new scene.
        from saly_p5_executor_v1 import chat_return_to_art
        back = chat_return_to_art(out["state"], run.seal({"state": "CORRECT", "review": {"criteria": {
            "COMPOSITION": {"status": "DEFECT", "cause": "DESIGN"}}}}))
        for key in ("exploration_response", "selection_response"):
            back["answers"][key] = out["state"]["answers"][key]
        self.assertEqual(run.replay(back)["stage"], "LAYOUT_STUDY")
        # A run kept from before this stage replays without it.
        old = copy.deepcopy(out["state"]); del old["prior_layouts"], old["answers"]["layout_response"], old["idea_first"], old["idea_response"], old["cold_read"]
        old["attempts"] = []
        self.assertEqual(run.replay(old)["stage"], "ART_BLUEPRINT")
        self.assertNotIn("layout_decision", run.replay(old)["request"]["payload"])
        print("SALY_P5_OWN_LAYOUT: PASS; NO_CATALOGUE; REAL_ALTERNATIVES; NOT_THE_LAST_PIECE; CHOSEN_WITH_MEASURES")

    def test_the_idea_comes_before_the_words(self):
        """Owner, 22/12/2026: each step lacks craft; the idea, its headline and its devices are now real choices."""
        from saly_p5_executor_v1 import run_native_chat_session
        a, _ = self.situation_fixture()
        def session(change=lambda x: None, **extra):
            answers = copy.deepcopy(a); change(answers); seen = []
            def consume(pending):
                seen.append(pending)
                r = copy.deepcopy(answers[pending["stage"]]); r["request_sha256"] = pending["request"]["sha256"]; return r
            out, rc = run_native_chat_session(REQUEST, consume_stage=consume, stop_before_image=True, situations=True, **extra)
            return out, rc, seen
        def blocked(change, code, **extra):
            out, rc, _ = session(change, **extra)
            self.assertEqual(rc, 1)
            self.assertIn(code, out.get("code", ""))
        out, rc, seen = session()
        self.assertEqual((rc, out["status"]), (0, "IMAGE_PROMPT_READY"), out.get("code"))
        self.assertEqual([p["stage"] for p in seen][:3], ["SITUATION", "IDEA", "COPY"])
        for p in seen[2:7]:  # the selection between scenes included
            self.assertEqual(p.get("idea_context", {}).get("payload", {}).get("headline"), a["IDEA"]["headline"], p["stage"])
        self.assertEqual((out["layout_record"]["headline"], out["layout_record"]["device"]), (a["IDEA"]["headline"], "Inversión de lo esperado"))
        def idea(i, **k):
            return lambda x: x["IDEA"]["ideas"][i].update(**k)
        blocked(lambda x: x["IDEA"]["ideas"].pop(), "IDEA_COUNT")
        blocked(idea(1, device="Inversión de lo esperado"), "IDEA_SAME_DEVICE")
        blocked(idea(1, one_line="La olla no se entera de que faltó gas."), "IDEAS_ALIKE")
        blocked(idea(1, human_truth="Todos merecemos vivir tranquilos.", one_line="Tu tranquilidad siempre contigo."), "IDEA_NOT_FROM_THIS_MOMENT")
        blocked(idea(1, one_line="El balón " + "muy " * 20 + "vacío"), "IDEA_NEEDS_A_LONG_EXPLANATION")
        blocked(lambda x: x["IDEA"]["discarded"].popitem(), "IDEA_DISCARDED_WITHOUT_REASON")
        blocked(lambda x: [h.update(path="un giro") for h in x["IDEA"]["headlines"]], "IDEA_HEADLINES_SAME_PATH")
        blocked(lambda x: x["IDEA"]["headlines"][1].update(text="La hornilla se rindió primero hoy"), "IDEA_HEADLINES_ALIKE")
        blocked(lambda x: x["IDEA"]["headlines"].pop(), "IDEA_HEADLINES")
        # The chosen headline is the one that is written, and the strategy and the scenes stay with the idea.
        blocked(lambda x: x["IDEA"].update(headline="La hornilla se rindió primero"), "IDEA_HEADLINE_CHANGED")
        blocked(lambda x: x["IDEA"].update(chosen="Contrarreloj", discarded={i["name"]: "No llega a la salida." for i in x["IDEA"]["ideas"][:2]}), "IDEA_STRATEGY_CHANGED")
        def scene(text):
            return lambda x: x["ART_EXPLORATION_V3"]["territories"][1].update(approach=text)
        blocked(scene("Foto de la mesa con toda la familia."), "IDEA_TERRITORY_WITHOUT_DEVICE")
        blocked(scene("Recurso: Inversión de lo esperado. Foto de la mesa."), "IDEA_TERRITORIES_SAME_DEVICE")
        # Real run of the gas piece, 22/12/2026: what the photo added was not something to look at.
        def adds(text):
            return lambda x: x["ART_EXPLORATION_V3"]["territories"][0].update(image_adds=text)
        for text in ("La posibilidad de continuar cocinando.", "Transmite la tranquilidad de haberlo resuelto."):
            blocked(adds(text), "SIT_IMAGE_ADDS_NOT_VISIBLE")
        blocked(lambda x: None, "IDEA_REPEATS_A_RECENT_HEADLINE", prior_layouts=[out["layout_record"]])
        # A run kept from before this stage replays without it.
        old = copy.deepcopy(out["state"]); del old["idea_first"], old["idea_response"]
        self.assertEqual(run.replay(old)["stage"], "IMAGE_PROMPT")
        print("SALY_P5_IDEA_FIRST: PASS; REAL_ALTERNATIVES; CHOSEN_HEADLINE_IS_WRITTEN; TWO_DEVICES; NOT_THE_LAST_ONE")

    def test_someone_who_knows_nothing_reads_it_first(self):
        """Owner, 22/12/2026: the reviewer knew the author's reasons and approved the intention."""
        from saly_p5_executor_v1 import run_native_chat_session
        a, texts = self.situation_fixture()
        def session(**change):
            answers = copy.deepcopy(a); answers["COLD_READ"].update(change); seen = []
            def consume(pending):
                seen.append(pending)
                r = copy.deepcopy(answers[pending["stage"]]); r["request_sha256"] = pending["request"]["sha256"]; return r
            out, rc = run_native_chat_session(REQUEST, consume_stage=consume, stop_before_image=True, situations=True)
            return out, rc, {p["stage"]: p for p in seen}
        out, rc, seen = session()
        self.assertEqual((rc, out["status"]), (0, "IMAGE_PROMPT_READY"), out.get("code"))
        # The reader sees the piece and nothing about it.
        packet = json.dumps(seen["COLD_READ"], ensure_ascii=False)
        for known in (REQUEST, a["STRATEGY"]["central_idea"], a["IDEA"]["why"], a["ART_BLUEPRINT"]["layout_choice"]["reason"]):
            self.assertNotIn(known, packet)
        self.assertIn(texts["body"], packet)
        event = next(e for e in out["trace"] if e["stage"] == "COLD_READ")
        self.assertEqual((event["separate_context_requested"], event["separate_context_attested"]), (True, False))
        # The reviewers no longer get the author's praise; the sealed request keeps it.
        self.assertNotIn(a["STRATEGY"]["rationale"], json.dumps(seen["ART_SELECTION_V3"], ensure_ascii=False))
        for t in a["ART_EXPLORATION_V3"]["territories"]:
            self.assertNotIn(t["benefit"], json.dumps(seen["ART_SELECTION_V3"], ensure_ascii=False))
        self.assertEqual(seen["LANGUAGE_REVIEW"]["hidden_author_reasons"], ["promise"])
        self.assertEqual(seen["SPECIALIZED_REVIEW"]["cold_read"]["offers"], a["COLD_READ"]["offers"])
        # The judge cannot approve what the reader contradicts.
        serious = [{"quote": texts["body"], "reading": "Me dan todo mi sueldo hoy.", "serious": True}]
        for change, code in (({"looks_like": "DIAPOSITIVA"}, "COLD_READ_IGNORED:slide_pattern"),
                             ({"seen_order": ["logo", "headline", "foto"]}, "COLD_READ_IGNORED:focal_competition:logo"),
                             ({"misreads": serious}, "COLD_READ_IGNORED:first_read"),
                             ({"misreads": [dict(serious[0], quote="No está en la pieza")]}, "COLD_READ_MISREADS"),
                             ({"offers": texts["body"]}, "COLD_READ_COPIES_THE_PIECE"), ({"seen_order": ["foto"]}, "COLD_READ_SEEN_ORDER")):
            out, rc, _ = session(**change)
            self.assertEqual(rc, 1)
            self.assertIn(code, out.get("code", ""))
        self.assertEqual(session(misreads=[dict(serious[0], serious=False)])[1], 0)
        print("SALY_P5_COLD_READ: PASS; ONLY_THE_PIECE; REASONS_HIDDEN; JUDGE_CANNOT_IGNORE_IT; SEPARATE_CONTEXT_NOT_ATTESTED")

    def test_brief_is_completed_and_declared(self):
        """Owner, 22/12/2026: complete what the request lacks, say what was assumed, ask only when the message is unclear."""
        from saly_p5_executor_v1 import run_native_chat_session
        a, _ = self.situation_fixture()
        def session(change=lambda s: None):
            answers = copy.deepcopy(a); change(answers["SITUATION"]); seen = []
            def consume(pending):
                seen.append(pending)
                r = copy.deepcopy(answers[pending["stage"]]); r["request_sha256"] = pending["request"]["sha256"]; return r
            out, rc = run_native_chat_session(REQUEST, consume_stage=consume, stop_before_image=True, situations=True)
            return out, rc, seen
        out, rc, seen = session()
        self.assertEqual((rc, out["status"], out["assumed"]), (0, "IMAGE_PROMPT_READY", {"tono": "Cercano y claro"}))
        import saly_creative_situations_v1 as sit
        rules = sit.campaign_requirements(sit.load_bank(), a["SITUATION"]["situation_id"])
        self.assertTrue(rules)
        expected = " ".join([out["assumed"]["tono"]] + [r["expected"] for r in rules.values()])
        self.assertEqual(next(p for p in seen if p["stage"] == "COPY")["situation_context"]["payload"]["brief"]["tono"], expected)
        # An assumption cannot be passed off as the person's words.
        out, rc, _ = session(lambda s: s["brief"]["tono"].update(quote="tono cercano"))
        self.assertEqual((rc, out["code"]), (1, "SIT_BRIEF_QUOTE_NOT_IN_REQUEST:tono"))
        out, rc, _ = session(lambda s: s["brief"].pop("publico"))
        self.assertEqual((rc, out["code"]), (1, "SIT_BRIEF_FIELDS"))
        # A question is refused when the message is in the request, and stops the piece when it is not.
        ask = "¿Qué quieres comunicar en esta pieza?"
        out, rc, _ = session(lambda s: s.update(question=ask))
        self.assertEqual((rc, out["code"]), (1, "SIT_BRIEF_QUESTION_NOT_NEEDED"))
        def unclear(s):
            s["brief"]["mensaje"]["quote"] = None; s["question"] = ask
        out, rc, seen = session(unclear)
        self.assertEqual((rc, out["status"], out["question"], len(seen)), (1, "NEEDS_ANSWER", ask, 1))

    def test_loaded_piece_stops_before_the_image(self):
        """The loaded piece the owner refused on 22/12/2026 (37 words, big figure, big logo, green apron)."""
        from saly_creative_situations_v1 import check_ad_layout, check_text_load, measured_load
        from saly_p5_executor_v1 import run_native_chat_session
        a, texts = self.situation_fixture()
        def blocked(answers, code):
            images = []
            def consume(pending):
                r = copy.deepcopy(answers[pending["stage"]]); r["request_sha256"] = pending["request"]["sha256"]; return r
            out, rc = run_native_chat_session(REQUEST, consume_stage=consume, situations=True,
                                              generate_image=lambda *x, **k: images.append(1), judge_image=lambda *x, **k: None)
            self.assertEqual((rc, images), (1, []))
            self.assertIn(code, out.get("code", ""))
        self.assertLessEqual(check_text_load(texts), 30)
        extra = " Resuelve hoy el gasto que no esperabas y sigue con tu cena sin tener que llamar a nadie."
        loaded = copy.deepcopy(a)
        for key in ("COPY", "LANGUAGE_REVIEW"):
            loaded[key]["copy"]["body"] += extra
        blocked(loaded, "SIT_TOO_MANY_WORDS")
        with self.assertRaisesRegex(ValueError, "SIT_LEGAL_TOO_LONG:14/12"):
            check_text_load({"headline": "Uno", "helper": " ".join(["palabra"] * 14)})
        with self.assertRaisesRegex(ValueError, "SIT_TOO_MANY_TEXTS:6/5"):
            check_text_load({k: "uno" for k in "abcdef"})
        territory = a["ART_EXPLORATION_V3"]["territories"][0]
        def layer(plan, name):
            return next(l for l in plan["layers"] if l["id"] == name)
        good = a["ART_BLUEPRINT"]
        check_ad_layout(good, territory)
        self.assertEqual(set(measured_load(good, texts)),
                         {"texts", "headline_px", "second_text_share", "logo_width_share", "words", "words_max", "proportion"})
        figure = copy.deepcopy(good)
        layer(figure, "body")["text_layout"]["size_px"] = layer(figure, "headline")["text_layout"]["size_px"]
        with self.assertRaisesRegex(ValueError, "SIT_TEXT_COMPETES_WITH_HEADLINE"):
            check_ad_layout(figure, territory)
        logo = copy.deepcopy(good)
        x, y, _, _ = layer(logo, "logo")["box"]
        layer(logo, "logo")["box"] = [x, y, 205, 131]
        with self.assertRaisesRegex(ValueError, "SIT_LOGO_COMPETES|SIT_LOGO_CROWDED"):
            check_ad_layout(logo, territory)
        apron = copy.deepcopy(a)
        layer(apron["ART_BLUEPRINT"], "scene")["resource"] += " Lleva un mandil de cocina verde."
        blocked(apron, "SIT_SCENE_COMPETES_IN_GREEN")
        print("SALY_P5_LOAD_GATE: PASS; LOADED_PIECE_STOPPED; NO_IMAGE_SPENT")

    def test_proportion_is_judged_on_the_whole_canvas(self):
        """Owner, 22/12/2026: the plan and its review must weigh the blocks against the whole canvas."""
        import saly_creative_situations_v1 as sit
        from saly_p5_executor_v1 import run_native_chat_session
        a, texts = self.situation_fixture()
        good = a["ART_BLUEPRINT"]
        def layer(plan, name):
            return next(l for l in plan["layers"] if l["id"] == name)
        seen = sit.measured_proportion(good)
        self.assertEqual((seen["scene_pct"], seen["smallest_text_phone_px"]), (78.5, 10.1))
        self.assertEqual(set(seen["blocks_by_third_pct"]), {"top", "middle", "bottom"})
        self.assertEqual(sit._covered([[0, 0, 10, 10], [5, 0, 10, 10]], 0, 0, 100, 100), 150)
        def refused(change, code):
            plan = copy.deepcopy(good); change(plan)
            with self.assertRaisesRegex(ValueError, code):
                sit.check_proportion(plan, texts)
        sit.check_proportion(good, texts)
        refused(lambda p: layer(p, "helper").update(box=[20, 1210, 940, 76]), "SIT_TOO_CLOSE_TO_THE_EDGE:helper")
        refused(lambda p: layer(p, "helper")["text_layout"].update(size_px=24), "SIT_TEXT_SMALL_ON_PHONE:helper")
        refused(lambda p: layer(p, "body")["box"].__setitem__(2, 200), "SIT_TEXT_DOES_NOT_FIT:body")
        refused(lambda p: layer(p, "headline")["text_layout"].update(size_px=90), "SIT_TEXT_DOES_NOT_FIT:headline")
        refused(lambda p: layer(p, "body").update(box=[70, 500, 950, 500]), "SIT_TEXT_FILLS_THE_CANVAS")
        def small(p):
            for name in ("headline", "emphasis"):
                layer(p, name)["text_layout"]["size_px"] = 60
        refused(small, "SIT_HEADLINE_SMALL_FOR_CANVAS")
        # The same shares hold on another canvas: nothing is a memorised pixel position.
        double = copy.deepcopy(good)
        for l in double["layers"]:
            l["box"] = [2 * v for v in l["box"]]
            for k in ("size_px", "line_height_px"):
                if l["text_layout"]:
                    l["text_layout"][k] *= 2
            if l.get("cta_treatment"):
                l["cta_treatment"]["padding_x_px"] *= 2
        sit.check_proportion(double, texts, (2160, 2700))
        self.assertEqual({k: v for k, v in sit.measured_proportion(double, (2160, 2700)).items() if k != "canvas"},
                         {k: v for k, v in seen.items() if k != "canvas"})
        # Through the real chain, with no image spent.
        def blocked(change, code):
            answers = copy.deepcopy(a); change(answers); images = []
            def consume(pending):
                if pending["stage"] == "SPECIALIZED_REVIEW":
                    self.assertEqual(pending["measured_load"]["proportion"]["canvas"], [1080, 1350])
                r = copy.deepcopy(answers[pending["stage"]]); r["request_sha256"] = pending["request"]["sha256"]; return r
            out, rc = run_native_chat_session(REQUEST, consume_stage=consume, situations=True,
                                              generate_image=lambda *x, **k: images.append(1), judge_image=lambda *x, **k: None)
            self.assertEqual((rc, images), (1, []))
            self.assertIn(code, out.get("code", ""))
        blocked(lambda x: layer(x["ART_BLUEPRINT"], "helper")["text_layout"].update(size_px=24), "SIT_TEXT_SMALL_ON_PHONE:helper")
        blocked(lambda x: x["SPECIALIZED_REVIEW"]["composition_review"]["mobile_legibility"].update(evidence="Se lee bien en el celular."),
                "SIT_REVIEW_WITHOUT_MEASURE:mobile_legibility")
        blocked(lambda x: x["ART_BLUEPRINT"]["advertising_facets"]["GRAPHIC_NARRATIVE"].update(
            status="APLICA", layers=["scene"], decision="El conductor espera junto al taxímetro encendido."), "SIT_DECISION_OF_ANOTHER_PIECE")
        for color, code in (("color esmeralda", "GREEN"), ("coral apagado", "CORAL")):
            blocked(lambda x: layer(x["ART_BLUEPRINT"], "scene").update(
                resource=layer(x["ART_BLUEPRINT"], "scene")["resource"] + f" Lleva un polo {color}."), "SIT_SCENE_COMPETES_IN_" + code)
        blocked(lambda x: x["ART_EXPLORATION_V3"]["territories"][1].update(
            image_adds=x["ART_EXPLORATION_V3"]["territories"][0]["image_adds"]), "SIT_TERRITORIES_SAME_SCENE")
        print("SALY_P5_PROPORTION_GATE: PASS; WHOLE_CANVAS_MEASURED; NO_IMAGE_SPENT")

    def test_the_action_can_be_done_today(self):
        """UX review, 22/12/2026: before the launch the button cannot ask for something that needs an account."""
        import saly_creative_situations_v1 as sit
        from saly_p5_executor_v1 import run_native_chat_session
        a, texts = self.situation_fixture()
        def session(request, cta):
            answers, seen = copy.deepcopy(a), []
            for key in ("COPY", "LANGUAGE_REVIEW"):
                answers[key]["copy"]["cta"] = cta
            next(l for l in answers["ART_BLUEPRINT"]["layers"] if l["kind"] == "cta")["text_layout"]["size_px"] = 30
            answers["SPECIALIZED_REVIEW"] = json.loads(json.dumps(answers["SPECIALIZED_REVIEW"], ensure_ascii=False).replace("Conoce SALY", cta))
            def consume(pending):
                seen.append(pending)
                r = copy.deepcopy(answers[pending["stage"]]); r["request_sha256"] = pending["request"]["sha256"]; return r
            out, _ = run_native_chat_session(request, consume_stage=consume, stop_before_image=True, situations=True)
            return out, next(p for p in seen if p["stage"] == "COPY")
        for cta in ("Revisa tu disponible", "Descarga la app", "Pide tu adelanto"):
            self.assertEqual(session(REQUEST, cta)[0]["code"], "SIT_ACTION_NOT_POSSIBLE_YET", cta)
        out, asked = session(REQUEST, "Pregunta en tu empresa")
        self.assertEqual(out["status"], "IMAGE_PROMPT_READY", out.get("code"))
        self.assertIn(sit.ACTION_BEFORE_LAUNCH, asked["situation_context"]["payload"]["instruction"])
        # The launch piece may ask to use SALY, and so may every piece once the profile stops saying it is not out.
        company = asked["request"]["payload"]["company"]
        sit.check_action_is_possible({"cta": "Revisa tu disponible"}, company, "Crea la pieza de lanzamiento de SALY")
        self.assertTrue(sit.before_launch(company, REQUEST))
        out_now = copy.deepcopy(company)
        for rows in out_now["profile"]["fields"].values():
            for row in rows:
                row["statement"] = row["statement"].replace("SALY todavía no ha lanzado", "SALY ya se lanzó")
        self.assertFalse(sit.before_launch(out_now, REQUEST))
        sit.check_action_is_possible({"cta": "Pide SALY en tu empresa"}, company, REQUEST)
        print("SALY_P5_ACTION_GATE: PASS; ACTION_POSSIBLE_TODAY")

    def test_texts_share_one_edge_and_group_by_space(self):
        """UI review, 22/12/2026: the second real image had one text on another edge and even gaps."""
        import saly_creative_situations_v1 as sit
        a, _ = self.situation_fixture()
        good = a["ART_BLUEPRINT"]
        self.assertEqual(sit.check_text_edge(good), ["left"])
        def layer(plan, name):
            return next(l for l in plan["layers"] if l["id"] == name)
        off = copy.deepcopy(good); layer(off, "helper")["box"][0] += 14
        with self.assertRaisesRegex(ValueError, "SIT_TEXTS_WITHOUT_ONE_EDGE"):
            sit.check_text_edge(off)
        turned = copy.deepcopy(good); layer(turned, "helper")["text_layout"]["align"] = "right"
        with self.assertRaisesRegex(ValueError, "SIT_TEXTS_WITHOUT_ONE_EDGE"):
            sit.check_text_edge(turned)
        def column(x, body, cta, align="right"):
            return [{"key": "headline", "box": [x, 200, 460, 200], "align": align}, {"key": "body", "box": [x, body, 460, 100], "align": align},
                    {"key": "cta", "box": [x + 60, cta, 400, 88], "align": None}, {"key": "helper", "box": [x, 1200, 460, 76], "align": align}]
        for x in (43, 300, 560):  # the place stays free
            self.assertEqual(sit.check_edge_and_gaps(column(x, 432, 580)), ["right"])
        with self.assertRaisesRegex(ValueError, "SIT_TEXTS_TOO_CLOSE:headline:body"):
            sit.check_edge_and_gaps(column(560, 421, 580))
        with self.assertRaisesRegex(ValueError, "SIT_GAPS_BREAK_THE_GROUPS"):
            sit.check_edge_and_gaps(column(560, 460, 590))
        sit.check_edge_and_gaps(column(560, 700, 840))  # a body placed far from the headline on purpose is another group
        print("SALY_P5_EDGE_GATE: PASS; ONE_EDGE; SPACE_GROWS_BETWEEN_GROUPS")

    def test_legal_goes_where_the_medium_allows(self):
        """Owner, 22/12/2026: short condition in the piece and the full one in the Instagram or Facebook post copy."""
        import saly_creative_situations_v1 as sit
        from saly_p5_executor_v1 import run_native_chat_session
        a, texts = self.situation_fixture()
        def session(request, answers):
            seen = []
            def consume(pending):
                seen.append(pending)
                r = copy.deepcopy(answers[pending["stage"]]); r["request_sha256"] = pending["request"]["sha256"]; return r
            return (*run_native_chat_session(request, consume_stage=consume, stop_before_image=True, situations=True), seen)
        out, rc, seen = session(REQUEST, a)
        self.assertEqual((rc, out["status"]), (0, "IMAGE_PROMPT_READY"), out.get("code"))
        self.assertTrue(out["post_copy"].startswith(sit.LEGAL_FULL))
        self.assertLessEqual(len(sit.LEGAL_FULL), 125)
        self.assertIn(texts["body"], out["post_copy"])
        self.assertIn(sit.LEGAL_NOTE["SHORT_AND_POST"], next(p for p in seen if p["stage"] == "COPY")["situation_context"]["payload"]["instruction"])
        full = copy.deepcopy(a)
        for key in ("COPY", "LANGUAGE_REVIEW"):
            full[key]["copy"]["helper"] = "Para trabajadores de empresas con convenio. Sujeto a disponibilidad."
        out, rc, _ = session(REQUEST, full)
        self.assertEqual((rc, out["code"]), (1, "SIT_LEGAL_TOO_LONG:9/8"))
        # A medium with no post copy keeps the full condition inside, and no post text is offered.
        full["LANGUAGE_REVIEW"]["reading_assessment"]["conditions_evidence"] = {
            "eligibility": {"slot": "helper", "quote": "Para trabajadores de empresas con convenio."},
            "availability": {"slot": "helper", "quote": "Sujeto a disponibilidad."}}
        full["ART_BLUEPRINT"]["layers"] = [dict(l, box=[56, 1210, 940, 76]) if l["id"] == "helper" else l
                                           for l in full["ART_BLUEPRINT"]["layers"]]
        out, rc, seen = session(REQUEST + " Es un afiche.", full)
        self.assertIsNone(out["post_copy"])
        self.assertIn(sit.LEGAL_NOTE["INSIDE"], next(p for p in seen if p["stage"] == "COPY")["situation_context"]["payload"]["instruction"])
        self.assertNotIn("SIT_LEGAL", out.get("code") or "")
        for medium in ("volante", "historia de Instagram", "WhatsApp", "banner"):
            self.assertEqual(sit.legal_placement("Una pieza para " + medium), "INSIDE")
        print("SALY_P5_LEGAL_BY_MEDIUM: PASS; FEED_SHORT_PLUS_POST; OTHERS_INSIDE")

    def test_integrated_composition_candidate(self):
        """Real stage controls on synthetic answers; no independent cognitive result."""
        from saly_copywriter_v1 import SLOT_LIMITS, FLEX_COPY_RESPONSE
        from saly_language_review_v1 import FLEX_REVIEW_RESPONSE
        from saly_creative_blueprint_handoff_v1 import COMPOSITION_REVIEW, observed_composition_family
        from saly_p5_executor_v1 import run_native_chat_session
        a,texts=self.composition_fixture()
        # The pinned V4 route keeps the module accents; the official route omits them for social media.
        for row in a["ART_BLUEPRINT"]["layers"]:
            if row["id"]=="scene": row["color_roles"]=["brand","lime","benefits_fg","info_bg"]
        s=run.start(REQUEST,prior_families=["BANDS","EDITORIAL"])
        identity=run.chain_packet(s)["payload"]["identity"]
        self.assertEqual({k:identity["colors"][k] for k in ("lime","info_bg","info_fg","rewards_border")},
                         {"lime":"#B8F227","info_bg":"#EFF8FF","info_fg":"#0284C7","rewards_border":"#F5E4B3"})
        self.assertNotIn("coral",identity["colors"])
        self.assertEqual(identity["manifest_revision"],"0.4.9")
        self.assertEqual(identity["art_direction"]["backdrop_roles"],["white","tech","brand","plus_bg"])
        self.assertNotIn("advertising_palette",identity)
        self.assertEqual(identity["manifest_file_sha256"],run._read(run.AD_IDENTITY_PATH)[1])
        old=run.chain_packet(run.start(REQUEST,flexible_copy=True))["payload"]["identity"]
        self.assertEqual(old["colors"]["coral"],"#F26B52")
        self.assertEqual(old["constraints"]["dark_surface_max"],0)
        self.assertNotIn("advertising_palette",old)
        for stage in ("COPY","LANGUAGE_REVIEW","STRATEGY","ART_EXPLORATION_V3","ART_SELECTION_V3","ART_BLUEPRINT"):
            pending=run.replay(s); self.assertEqual(pending["stage"],stage)
            r=copy.deepcopy(a[stage]); r["request_sha256"]=pending["request"]["sha256"]
            if stage=="ART_EXPLORATION_V3":
                bad=copy.deepcopy(r); bad["territories"][1]["composition_intent"]["family"]="EDITORIAL"
                with self.assertRaisesRegex(ValueError,"ART_COMPOSITION_ALTERNATIVES_SAME_FAMILY"): run.answer(s,bad)
            if stage=="ART_BLUEPRINT":
                self.assertIn("texto sobre fotografía es opcional",pending["request"]["payload"]["instruction"])
                bad=copy.deepcopy(r); bad["backdrop_role"]="coral"
                with self.assertRaisesRegex(ValueError,"BLUEPRINT_BACKDROP"): run.answer(copy.deepcopy(s),bad)
                bad=copy.deepcopy(r); bad["layers"][0]["color_roles"]=["unregistered"]
                with self.assertRaisesRegex(ValueError,"BLUEPRINT_COLOR_ROLE"): run.answer(copy.deepcopy(s),bad)
                for role in ("white","tech","brand","plus_bg"):
                    candidate=copy.deepcopy(r); candidate["backdrop_role"]=role
                    self.assertEqual(run.answer(copy.deepcopy(s),candidate)["stage"],"SPECIALIZED_REVIEW")
                for role in ("ink","lime","rewards_bg","benefits_bg","info_bg"):
                    candidate=copy.deepcopy(r); candidate["backdrop_role"]=role
                    with self.assertRaisesRegex(ValueError,"BLUEPRINT_BACKDROP"): run.answer(copy.deepcopy(s),candidate)
                bad=copy.deepcopy(r); del bad["composition_plan"]["overlays"]["headline"]
                with self.assertRaisesRegex(ValueError,"ART_COMPOSITION_OVERLAY_COVERAGE"): run.answer(s,bad)
                bad=copy.deepcopy(r); bad["composition_plan"]["family"]="BANDS"
                with self.assertRaisesRegex(ValueError,"ART_COMPOSITION_FAMILY_DRIFT"): run.answer(s,bad)
                bad=copy.deepcopy(r); bad["layers"].append(bad["layers"].pop(0))
                with self.assertRaisesRegex(ValueError,"ART_GENERATED_OCCLUDES_LOCKED_CONTENT"): run.answer(s,bad)
            run.answer(s,r)
        q=run.replay(s); self.assertEqual(q["stage"],"SPECIALIZED_REVIEW")
        self.assertTrue(q["request"]["payload"]["composition_check"]["repeated_family"])
        r=copy.deepcopy(a["SPECIALIZED_REVIEW"]);r["request_sha256"]=q["request"]["sha256"]
        bad=copy.deepcopy(r); del bad["composition_review"]["first_read"]
        with self.assertRaisesRegex(ValueError,"ART_COMPOSITION_REVIEW_COVERAGE"): run.answer(s,bad)
        bad=copy.deepcopy(r);bad["composition_review"]["slide_pattern"]["status"]="ADJUST"
        returned=copy.deepcopy(s); step=run.answer(returned,bad)
        self.assertEqual(step["stage"],"ART_BLUEPRINT")
        self.assertIn("visual_language",step["request"]["payload"]["judge_findings"])
        out=run.answer(s,r); self.assertEqual(out["stage"],"IMAGE_PROMPT")
        payload=out["result"]["payload"]
        self.assertNotIn("No pongas texto encima",payload["prompt"])
        self.assertIn("Base cromática #00C853",payload["prompt"])
        self.assertNotIn("Formas orgánicas amplias",payload["prompt"])
        self.assertIn("No agregues formas, curvas, ondas ni franjas",payload["prompt"])
        self.assertIn("#7C3AED",payload["prompt"])
        self.assertIn("#EFF8FF",payload["prompt"])
        self.assertIn("texto sobre la fotografía es opcional",payload["prompt"])
        self.assertIn("Tratamiento de integración",payload["prompt"])
        self.assertIn("texto de acción sin caja",payload["prompt"].lower())
        self.assertEqual(sorted(payload["texts"]),sorted(texts.values()))
        self.assertTrue(payload["composition_check"]["repeated_family"])
        # New native session uses the composition route with the official sources (V5) by default.
        def consume(pending):
            r=copy.deepcopy(a[pending["stage"]]);r["request_sha256"]=pending["request"]["sha256"];return r
        # Module accents are not authorized for social media: the official route refuses them.
        out,rc=run_native_chat_session(REQUEST,consume_stage=consume,stop_before_image=True)
        self.assertEqual((rc,out["status"],out.get("code")),(1,"BLOCKED","BLUEPRINT_COLOR_ROLE"))
        for row in a["ART_BLUEPRINT"]["layers"]:
            if row["id"]=="scene": row["color_roles"]=["brand","lime"]
        out,rc=run_native_chat_session(REQUEST,consume_stage=consume,stop_before_image=True)
        self.assertEqual((rc,out["status"]),(0,"IMAGE_PROMPT_READY"))
        self.assertEqual(out["state"]["schema"],run.OFFICIAL_STATE)
        self.assertEqual(out["state"]["prior_families"],[])
        self.assertFalse(out["image_prompt"]["payload"]["composition_check"]["repeated_family"])
        self.assertEqual(out["image_qa_history"],[])
        accent=copy.deepcopy(a)
        cta=next(l for l in accent["ART_BLUEPRINT"]["layers"] if l["kind"]=="cta")
        cta["color_roles"]=["lime","ink"]
        cta["cta_treatment"]={"mode":"ACCENT_FILLED","radius_px":12,"padding_x_px":12,"stroke_px":0}
        def consume_accent(pending):
            r=copy.deepcopy(accent[pending["stage"]]);r["request_sha256"]=pending["request"]["sha256"];return r
        out,rc=run_native_chat_session(REQUEST,consume_stage=consume_accent,stop_before_image=True)
        # V5 default: the approved campaign rules block lime in the CTA; V4 (regression) keeps the pinned accent.
        self.assertEqual((rc,out["status"],out.get("code")),(1,"BLOCKED","CTA_TREATMENT_MODE"))
        out,rc=run_native_chat_session(REQUEST,consume_stage=consume_accent,stop_before_image=True,official=False)
        self.assertIn("#B8F227 con texto #0F1E2E",out["image_prompt"]["payload"]["prompt"])
        # A second design the approved rules allow: the solid green button.
        replanned=copy.deepcopy(a)
        cta=next(l for l in replanned["ART_BLUEPRINT"]["layers"] if l["kind"]=="cta")
        cta["color_roles"]=["cta","on_cta"]
        cta["cta_treatment"]={"mode":"FILLED","radius_px":12,"padding_x_px":12,"stroke_px":0}
        # V4 native chat integration: tests use synthetic bytes/findings, not an ad or
        # independent model. The canonical requests remain unchanged.
        import hashlib, struct, zlib
        from unittest.mock import patch
        import saly_p5_executor_v1 as executor
        from saly_creative_cognition_v44 import QUESTIONS
        def png(v):
            def chunk(k,d):
                return struct.pack(">I",len(d))+k+d+struct.pack(">I",zlib.crc32(k+d))
            w,h=1080,1350
            return b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+chunk(b"IDAT",zlib.compress((b"\x00"+bytes([v,v,v])*w)*h))+chunk(b"IEND",b"")
        imgs=[png(220),png(230)]
        for mode in ("design","render","unknown","unchanged"):
            with self.subTest(mode=mode):
                seen=[]; guidance=[]; generated=[]
                def consume_v4(pending):
                    g=pending["cognitive_context"]
                    self.assertEqual(g,seal(g["payload"]))
                    self.assertEqual(g["payload"]["request_sha256"],pending["request"]["sha256"])
                    stage=pending["stage"]; seen.append(stage); guidance.append(g)
                    selected=replanned if generated and mode=="design" else a
                    r=copy.deepcopy(selected[stage]);r["request_sha256"]=pending["request"]["sha256"]
                    return r
                def gen(h,_):
                    generated.append(h)
                    return imgs[len(generated)-1]
                def judge(q,_,__):
                    x=q["payload"]
                    criteria={k:dict(status="PASS",observation="Observación sintética contractual.",
                       region="Área de prueba contractual.",cause=None,confidence=None,correction=None,
                       evidence_refs=[x["image_sha256"]]) for k in QUESTIONS}
                    criteria["REFERENCE_FIDELITY"]["evidence_refs"].append(x["references"][0]["sha256"])
                    if len(generated)==1:
                        criteria["COMPOSITION"].update(status="UNVERIFIED" if mode=="unknown" else "DEFECT",
                           cause="UNKNOWN" if mode=="unknown" else "RENDER" if mode=="render" else "DESIGN",
                           confidence="UNKNOWN" if mode=="unknown" else "CONFIRMED",
                           correction="Corregir la causa del hallazgo sintético.")
                    return dict(schema="SALY_P5_NATIVE_IMAGE_QA_RESPONSE_V1",request_sha256=q["sha256"],image_sha256=x["image_sha256"],
                       criteria=criteria,observed_texts=x["expected_texts"],unexpected_texts=[])
                def logo(h,_):
                    return seal({"logo_sha256":h["payload"]["logo_attachment"]["sha256"]})
                with patch.object(executor,"native_logo_preflight",side_effect=logo):
                    out,rc=executor.run_native_chat_session(REQUEST,consume_stage=consume_v4,generate_image=gen,
                       judge_image=judge,logo_bytes=b"synthetic")
                self.assertEqual(seen.count("COPY"),1)
                self.assertEqual(seen.count("LANGUAGE_REVIEW"),1)
                self.assertEqual(seen.count("STRATEGY"),1)
                if mode=="unknown":
                    self.assertEqual((rc,out["code"],len(generated)),(1,"P5_CHAT_RECOVERY_DIAGNOSIS_REQUIRED",1))
                elif mode=="unchanged":
                    self.assertEqual((rc,out["code"],len(generated)),(1,"P5_CHAT_ART_REPLAN_UNCHANGED",1))
                else:
                    self.assertEqual((rc,out["status"]),(0,"READY_FOR_CHAT_DELIVERY"),out.get("code"))
                    self.assertEqual(len(generated),2)
                    h0,h1=[h["payload"] for h in generated]
                    self.assertEqual(h0["execution_id"],h1["execution_id"])
                    self.assertEqual(h1["image_attempt"],2)
                    self.assertEqual(h1["previous_qa_receipt"],out["image_qa_history"][0]["qa_receipt"])
                    self.assertNotEqual(h0["image_prompt"],h1["image_prompt"])
                    if mode=="render":
                        self.assertIn("Corregir la causa del hallazgo sintético.",h1["image_prompt"]["payload"]["prompt"])
                        self.assertEqual(out["image_qa_history"][0]["creative_state"],out["image_qa_history"][1]["creative_state"])
                        self.assertEqual(h0["image_prompt"]["payload"]["texts"],h1["image_prompt"]["payload"]["texts"])
                        self.assertEqual(out["delivery_receipt"]["payload"]["render_prompt_sha256"],h1["image_prompt"]["sha256"])
                    self.assertEqual(seen.count("ART_EXPLORATION_V3"),2 if mode=="design" else 1)
                    self.assertEqual(out["delivery_receipt"]["payload"]["attempts"],2)
                    self.assertFalse(out["delivery_attested"])
                    if mode=="design":
                        self.assertTrue(any(g["payload"]["previous_image_qa"] for g in guidance))
                        bad=copy.deepcopy(out["image_qa_history"]);bad[0]["creative_state"]=bad[1]["creative_state"]
                        with self.assertRaisesRegex(ValueError,"P5_CHAT_DELIVERY_HISTORY_DRIFT"):
                            executor.prepare_chat_delivery(out["session_id"],out["state"],out["trace"],bad,imgs[1],imgs[1])
        print("SALY_CHAT_V4_COGNITIVE_RECOVERY: DESIGN/RENDER/UNKNOWN/UNCHANGED")
        print("SALY_COMPOSITION_V4_DS049_READBACK",payload["composition_check"],"CTA_ACCENT_FILLED; 4_BACKDROPS; 5_REJECTED")

    def test_situation_render_recovery_consumes_qa_actions(self):
        """Run 03 regression: transport the actual failed observations, not just the receipt."""
        import hashlib
        from unittest.mock import patch
        from PIL import Image
        from io import BytesIO
        import saly_p5_executor_v1 as executor
        a, _ = self.situation_fixture()
        stages, handoffs = [], []
        def consume(pending):
            stage = pending["stage"]; stages.append(stage)
            r = copy.deepcopy(a[stage]); r["request_sha256"] = pending["request"]["sha256"]; return r
        def generate(h, _):
            handoffs.append(h)
            return self.draw_piece(h["payload"]["image_prompt"]["payload"]["planned_zones"], (220+len(handoffs),230,240))
        def judge(q, _, __):
            x = q["payload"]
            criteria = {k: dict(status="PASS", observation="Bloque conforme, no ajustar.",
                region="Área sintética.", cause=None, confidence=None, correction=None,
                evidence_refs=[x["image_sha256"]]) for k in x["questions"]}
            criteria["REFERENCE_FIDELITY"]["evidence_refs"].append(x["references"][0]["sha256"])
            if len(handoffs) == 1:
                criteria["COMPOSITION"].update(status="DEFECT", cause="RENDER", confidence="CONFIRMED",
                    region="Esquinas", observation="Curvas ornamentales ajenas al plano.",
                    correction="Extender la escena continua hasta las esquinas.")
                criteria["PROPORTIONALITY"].update(status="DEFECT", cause="RENDER", confidence="CONFIRMED",
                    region="Firma y CTA", observation="Escala superior al plano.",
                    correction="Recuperar el tamaño relativo previsto de firma y CTA.")
            return dict(schema="SALY_P5_NATIVE_IMAGE_QA_RESPONSE_V1", request_sha256=q["sha256"], image_sha256=x["image_sha256"],
                criteria=criteria, observed_texts=x["expected_texts"], unexpected_texts=["Texto extra"] if len(handoffs)==1 else [],
                observed_boxes={k: list(z["box"]) for k, z in x["planned_zones"].items()}, seen_order=x["reading_order"][:3])
        def logo(h, _):
            return seal({"logo_sha256":h["payload"]["logo_attachment"]["sha256"]})
        with patch.object(executor, "native_logo_preflight", side_effect=logo):
            out, rc = executor.run_native_chat_session(REQUEST, consume_stage=consume, generate_image=generate,
                judge_image=judge, logo_bytes=b"synthetic", situations=True)
        self.assertEqual((rc, out["status"]), (0, "READY_FOR_CHAT_DELIVERY"), out.get("code"))
        self.assertEqual(len(handoffs), 2)
        self.assertEqual(stages.count("SITUATION"), 1)
        self.assertEqual(stages.count("ART_EXPLORATION_V3"), 1)
        p0, p1 = [h["payload"] for h in handoffs]
        first, retry = p0["image_prompt"], p1["image_prompt"]
        self.assertEqual(first, out["image_prompt"])  # canonical plan remains unchanged
        self.assertEqual({k:v for k,v in first["payload"].items() if k!="prompt"},
                         {k:v for k,v in retry["payload"].items() if k!="prompt"})
        self.assertTrue(retry["payload"]["prompt"].startswith(first["payload"]["prompt"]))
        self.assertNotEqual(p0["prompt_text_sha256"], p1["prompt_text_sha256"])
        self.assertEqual(p1["prompt_text_sha256"],hashlib.sha256(retry["payload"]["prompt"].encode()).hexdigest())
        for fragment in ("Esquinas", "Curvas ornamentales ajenas al plano.", "Extender la escena continua hasta las esquinas.",
                         "Recuperar el tamaño relativo previsto de firma y CTA.", "Texto extra"):
            self.assertIn(fragment, retry["payload"]["prompt"])
        self.assertNotIn("Bloque conforme, no ajustar.", retry["payload"]["prompt"])
        self.assertEqual(out["image_qa_history"][1]["qa_request"]["payload"]["image_prompt"], retry)
        self.assertEqual(out["delivery_receipt"]["payload"]["render_prompt_sha256"], retry["sha256"])
        altered = copy.deepcopy(out["image_qa_history"])
        h = altered[1]["handoff"]["payload"]; h["image_prompt"] = first; h["prompt_text_sha256"] = p0["prompt_text_sha256"]
        altered[1]["handoff"] = seal(h)
        with self.assertRaisesRegex(ValueError, "P5_CHAT_DELIVERY_HISTORY_DRIFT"):
            executor.prepare_chat_delivery(out["session_id"], out["state"], out["trace"], altered,
                                           out["source_image_bytes"], out["final_image_bytes"])
        print("SALY_V5_RENDER_QA_RECOVERY: PASS; EXACT_FINDINGS_IN_EFFECTIVE_PROMPT; SAME_PLAN; LITERAL_COPY; DELIVERY_REPLAY")

    @staticmethod
    def draw_piece(zones, paper, ink=(8, 22, 49), moved=None, noise=False):
        """A synthetic finished image: letters and shapes where the plan put them, no photo."""
        from io import BytesIO
        from PIL import Image, ImageDraw, ImageFont
        image = Image.effect_noise((1080, 1350), 90).convert("RGB") if noise else Image.new("RGB", (1080, 1350), paper)
        pen = ImageDraw.Draw(image)
        for name, z in zones.items():
            x, y, w, h = (moved or {}).get(name, z["box"])
            if z["kind"] in ("cta", "logo"):
                pen.rounded_rectangle((x, y, x + w, y + h), 20, fill=(0, 130, 0))
            if z["kind"] in ("cta", "text"):
                pen.text((x + (24 if z["kind"] == "cta" else 0), y), "Hola gas", font=ImageFont.load_default(z["size_px"]),
                         fill=(255, 255, 255) if z["kind"] == "cta" else ink)
        sink = BytesIO(); image.save(sink, format="PNG")
        return sink.getvalue()

    def test_finished_image_is_measured_against_its_plan(self):
        """Owner, 22/12/2026: the review of the photo was opinion; place and contrast are measured now."""
        import saly_p5_image_check_v1 as check
        import saly_p5_executor_v1 as executor
        text = {"kind": "text", "align": "left"}
        zones = {"scene": {"name": "Foco de la foto", "kind": "focus", "box": [250, 70, 720, 680]},
                 "logo": {"name": "Logo", "kind": "logo", "box": [64, 64, 154, 96]},
                 "headline": {"name": "Titular", "box": [64, 830, 952, 228], "size_px": 104, **text},
                 "action": {"name": "Botón", "kind": "cta", "align": "center", "box": [644, 1110, 372, 88], "size_px": 36},
                 "helper": {"name": "Condición", "box": [64, 1262, 952, 40], "size_px": 28, **text}}
        order = ["scene", "headline", "action", "helper", "logo"]
        seen = {k: list(z["box"]) for k, z in zones.items()}
        # Tight boxes, as a judge would write them: the letters fill only part of the planned box.
        seen.update(headline=[64, 850, 430, 90], helper=[64, 1266, 120, 30])
        def codes(png, **change):
            answer = {"observed_boxes": dict(seen, **change.pop("boxes", {})), "seen_order": change.pop("order", order[:3])}
            check.check_fields(answer, zones, [1080, 1350])
            return [f["code"] for f in check.compare(zones, order, answer, png)]
        paper = (245, 245, 240)
        self.assertEqual(codes(self.draw_piece(zones, paper)), [])
        self.assertEqual(codes(self.draw_piece(zones, paper, ink=(170, 170, 170))), ["CONTRAST:headline", "CONTRAST:helper"])
        # Grey that is enough for the big headline is not enough for the small condition.
        self.assertEqual(codes(self.draw_piece(zones, paper, ink=(130, 130, 130))), ["CONTRAST:helper"])
        self.assertIn("CONTRAST:helper", codes(self.draw_piece(zones, paper, ink=(90, 90, 90), noise=True)))
        up = [64, 200, 952, 228]
        self.assertEqual(codes(self.draw_piece(zones, paper, moved={"headline": up}), boxes={"headline": [64, 220, 430, 90]}), ["PLACEMENT:headline"])
        # A place the judge invents is found on the pixels, and a part that is missing has to be said.
        self.assertIn("NO_TEXT_THERE:headline", codes(self.draw_piece(zones, paper, moved={"headline": up})))
        self.assertEqual(codes(self.draw_piece(zones, paper), boxes={"logo": None}), ["MISSING:logo"])
        self.assertEqual(codes(self.draw_piece(zones, paper), order=["logo", "scene", "headline"]), ["FIRST_READ:logo"])
        for bad in ({"boxes": {"logo": [900, 64, 400, 96]}}, {"order": ["logo"]}, {"order": ["x", "logo", "scene"]}):
            with self.assertRaisesRegex(ValueError, "P5_IMAGE_"):
                codes(self.draw_piece(zones, paper), **bad)
        # Places of the real gas image, 22/12/2026: the whole piece sat lower, in order and with air. That is one
        # composition; a single part that leaves the others is still found.
        plan = {"arroz": [245, 245, 590, 350], "headline": [150, 690, 870, 180], "body": [240, 890, 780, 96],
                "action": [610, 1010, 410, 94], "helper": [410, 1130, 610, 80], "logo": [60, 1180, 150, 64]}
        real = {"arroz": [202, 363, 549, 342], "headline": [227, 786, 805, 219], "body": [230, 1020, 793, 82],
                "action": [555, 1137, 476, 91], "helper": [461, 1258, 567, 30], "logo": [56, 1226, 133, 82]}
        parts = {k: {"box": b} for k, b in plan.items()}
        self.assertAlmostEqual(check.slid_together(parts, real, 1, (1080, 1350)), 117, delta=6)
        self.assertEqual(check.slid_together(parts, dict(real, headline=[227, 300, 805, 219], body=[230, 520, 793, 82]), 1, (1080, 1350)), 0)
        self.assertEqual(check.slid_together(parts, dict(real, helper=[461, 1315, 567, 30]), 1, (1080, 1350)), 0)  # against the edge
        # The correction starts with the gravest measured finding, and the next attempt says what it changed.
        answer = {"observed_boxes": dict(seen, logo=None), "seen_order": ["logo", "scene", "headline"]}
        found = check.compare(zones, order, answer, self.draw_piece(zones, paper, ink=(170, 170, 170)))
        receipt = run.seal({"state": "CORRECT", "unresolved": sorted(f["code"] for f in found), "plan_check": found,
                            "review": {"criteria": {}, "observed_texts": [], "unexpected_texts": []}})
        prompt = executor.chat_render_correction_prompt(run.seal({"prompt": "Base", "texts": []}), receipt)["payload"]["prompt"]
        self.assertLess(prompt.index("Cambio principal"), prompt.index("Logo no aparece"))
        self.assertLess(prompt.index("Logo no aparece"), prompt.index("contraste de"))
        self.assertLess(prompt.index("contraste de"), prompt.index("Lo primero que se mira"))
        after = run.seal({"unresolved": ["CONTRAST:helper", "PLACEMENT:action"]})
        self.assertEqual(executor.attempt_progress(receipt, after), {"fixed": ["CONTRAST:headline", "FIRST_READ:logo", "MISSING:logo"],
                                                                    "still_open": ["CONTRAST:helper"], "new": ["PLACEMENT:action"]})
        print("SALY_P5_IMAGE_AGAINST_PLAN: PASS; PLACE; CONTRAST_ON_PIXELS; FIRST_READ; GRAVEST_FIRST")

    def test_the_guide_places_the_official_logo(self):
        """Owner, 22/12/2026: the piece must come out whole in ChatGPT; the code of the guide puts the exact logo."""
        import hashlib, tempfile
        from PIL import Image, ImageChops
        import saly_p5_chat_guide_v1 as guide
        text = guide.build()["guia_3_imagen.md"]
        code = text.split("```python\n")[1].split("\n```")[0]
        space = {}
        exec(compile(code, "guia", "exec"), space)
        raw = (guide.ROOT / guide.LOGO).read_bytes()
        self.assertEqual(json.loads((guide.ROOT / guide.LOGO_OUTLINE).read_text(encoding="utf-8"))["source_sha256"], hashlib.sha256(raw).hexdigest())
        official = Image.open(io.BytesIO(raw)).convert("RGBA")
        official = official.crop(official.getchannel("A").getbbox())
        with tempfile.TemporaryDirectory() as folder:
            start, end = folder + "/generada.png", folder + "/pieza.png"
            Image.new("RGB", (1122, 1402), "white").save(start)
            space["cerrar"](start, end, [60, 1180, 686])
            placed = Image.open(end); placed.load()
            self.assertEqual(placed.size, (1080, 1350))
            space["cerrar"](start, end, [60, 600, 686])
            seen = Image.open(end).convert("RGB").crop((60, 600, 746, 1030))
            Image.new("RGB", (1092, 1440), "white").save(start)  # the size of the second real image: a crop would cut texts
            with self.assertRaisesRegex(ValueError, "No es 4:5"):
                space["cerrar"](start, end, [60, 600, 150])
        paper = Image.new("RGB", official.size, "white"); paper.paste(official, (0, 0), official)
        far = ImageChops.difference(seen, paper).convert("L").point(lambda v: 255 if v > 96 else 0)
        self.assertLess(far.histogram()[255] / (686 * 430), 0.01)  # it is the same drawing, not a similar one
        self.assertIn("hasta 3 imágenes", text)
        print("SALY_P5_GUIDE_LOGO: PASS; OFFICIAL_OUTLINE; SAME_DRAWING; CLOSED_BY_THE_CHAT")

    def test_official_sources_generic_and_client(self):
        """V5 reads profile, identity, logo and client from the Supabase export; no model runs."""
        import json as _json
        import saly_p5_official_sources_v1 as official
        from saly_p5_executor_v1 import run_native_chat_session
        a,texts=self.composition_answers()
        snapshot,sha=official.load()
        roles=official.palette(snapshot)
        prompts={}
        # A client piece has to name the client in its texts (official route check).
        client_answers=copy.deepcopy(a)
        for k in ("COPY","LANGUAGE_REVIEW"):
            client_answers[k]["copy"]["body"]="Personal del Colegio Alto Huarango: "+a[k]["copy"]["body"]
        for code in (None,"SIM-ALTO-HUARANGO"):
            s=run.start(REQUEST,prior_families=["BANDS","EDITORIAL"],official=True,client_code=code)
            self.assertEqual(s["schema"],run.OFFICIAL_STATE)
            self.assertEqual(s["sources"]["official_sources_sha256"],sha)
            packet=run.chain_packet(s)["payload"]
            identity=packet["identity"]
            self.assertEqual(identity["source"],"SUPABASE_EXPORT_SNAPSHOT")
            self.assertEqual(identity["colors"]["ink"],"#081631")
            self.assertEqual(identity["colors"]["secondary"],"#5C6577")
            # Only what the owner authorized for social media, plus the campaign colors with their own rule.
            self.assertEqual(sorted(identity["colors"]),["brand","coral","cta","ink","lime","on_cta","secondary","white"])
            self.assertEqual(identity["official_sources"]["medium"],"REDES_SOCIALES")
            self.assertIn("benefits_fg",identity["official_sources"]["omitted_roles"])
            self.assertEqual(identity["art_direction"]["backdrop_roles"],["white","brand"])
            self.assertLessEqual(set(identity["art_direction"]["palette_roles"]),set(identity["colors"]))
            self.assertEqual({k:identity["colors"][k] for k in identity["colors"]},{k:roles[k]["hex"] for k in identity["colors"]})
            self.assertEqual(identity["official_sources"]["pending_roles"],[])
            self.assertEqual(identity["official_sources"]["pending_font_weights"],[500])
            company=identity["company"]
            self.assertEqual(company["source"],"SUPABASE_EXPORT_SNAPSHOT")
            self.assertEqual(company["profile"],snapshot["sources"]["company_profile"]["value"])
            copy_request=packet["copy_request"]["payload"]
            if code is None:
                self.assertNotIn("client",company)
                self.assertNotIn("company.client",copy_request["instruction"])
            else:
                self.assertTrue(company["client"]["is_simulated"])
                self.assertEqual(company["client"]["fields"]["NOMBRE_COMERCIAL"][0]["statement"],"Colegio Alto Huarango")
                self.assertIn("company.client",copy_request["instruction"])
            for stage in ("COPY","LANGUAGE_REVIEW","STRATEGY","ART_EXPLORATION_V3","ART_SELECTION_V3","ART_BLUEPRINT","SPECIALIZED_REVIEW"):
                pending=run.replay(s); self.assertEqual(pending["stage"],stage)
                if stage=="STRATEGY" and code is not None:
                    self.assertIn("company.client",pending["request"]["payload"]["instruction"])
                r=copy.deepcopy(client_answers[stage] if code else a[stage]); r["request_sha256"]=pending["request"]["sha256"]
                run.answer(s,r)
            out=run.replay(s); self.assertEqual(out["stage"],"IMAGE_PROMPT")
            prompts[code]=out["result"]["payload"]["prompt"]
            self.assertIn("#081631",prompts[code])
            self.assertNotIn("#0F1E2E",prompts[code])
            self.assertEqual(out["result"]["payload"]["logo_attachment"]["file_id"],snapshot["sources"]["brand_logo"]["value"]["file_id"])
        # The two cases share the identity; only the client's texts differ.
        self.assertIn("Colegio Alto Huarango",prompts["SIM-ALTO-HUARANGO"])
        self.assertNotIn("Colegio Alto Huarango",prompts[None])
        # A hand-edited snapshot is refused, and a run started on one snapshot cannot replay on another.
        raw=_json.loads((run.ROOT/official.SNAPSHOT_PATH).read_text(encoding="utf-8"))
        bad=copy.deepcopy(raw); bad["sources"]["identity_approved"]["value"][0]["value"]=False
        with self.assertRaisesRegex(ValueError,"OFFICIAL_SOURCE_DIGEST:identity_approved"): official.validate_snapshot(bad)
        bad=copy.deepcopy(raw); bad["sources"]["clients"]["SIM-ALTO-HUARANGO"]["value"]["fields"]["CIUDAD"][0]["statement"]="Lima"
        with self.assertRaisesRegex(ValueError,"OFFICIAL_SOURCE_DIGEST:client"): official.validate_snapshot(bad)
        bad=copy.deepcopy(raw); bad["sources"]["clients"]["SIM-ALTO-HUARANGO"]["value"]["fields"]["CIUDAD"][0]["status"]="CONFIRMED"
        bad["sources"]["clients"]["SIM-ALTO-HUARANGO"]["jsonb_md5"]=official._digest(bad["sources"]["clients"]["SIM-ALTO-HUARANGO"]["value"])
        with self.assertRaisesRegex(ValueError,"OFFICIAL_CLIENT_DATA_KIND"): official.validate_snapshot(bad)
        moved=run.start(REQUEST,prior_families=[],official=True)
        moved["sources"]["official_sources_sha256"]="0"*64
        with self.assertRaisesRegex(ValueError,"P5_OFFICIAL_SOURCES_CHANGED"): run.replay(moved)
        with self.assertRaisesRegex(ValueError,"OFFICIAL_CLIENT_NOT_FOUND"): run.start(REQUEST,prior_families=[],official=True,client_code="SIM-NO-EXISTE")
        with self.assertRaisesRegex(ValueError,"P5_CLIENT_NEEDS_OFFICIAL_SOURCES"): run.start(REQUEST,prior_families=[],client_code="SIM-ALTO-HUARANGO")
        # The native session takes the client the same way.
        def consume(pending, answers=a):
            r=copy.deepcopy(answers[pending["stage"]]);r["request_sha256"]=pending["request"]["sha256"];return r
        out,rc=run_native_chat_session(REQUEST,consume_stage=lambda p: consume(p, client_answers),stop_before_image=True,client_code="SIM-ALTO-HUARANGO")
        self.assertEqual((rc,out["status"],out["state"]["client_code"]),(0,"IMAGE_PROMPT_READY","SIM-ALTO-HUARANGO"))
        out,rc=run_native_chat_session(REQUEST,consume_stage=consume,stop_before_image=True,official=False)
        self.assertEqual(out["state"]["schema"],run.COMPOSITION_STATE)

    def test_official_campaign_rules_and_creative_checks(self):
        """Coral and lime approved with their rules (the committed export) and the creative's new checks."""
        import json as _json
        import saly_p5_official_sources_v1 as official
        import saly_p5_executor_v1 as executor
        from unittest.mock import patch
        a,_=self.composition_answers()
        snapshot,sha=official.load()
        # 1. Before the approval (candidate rows, no rule): coral stays out and there are no campaign rules.
        post=snapshot
        before=copy.deepcopy(snapshot)
        for row in before["sources"]["identity_pending"]["value"]:
            if row["code"] in official.CAMPAIGN_CODES:
                row.update(status="DRAFT",approval="CANDIDATE",version=1,usage_rule=None)
        before["sources"]["identity_approved"]["value"]=[r for r in before["sources"]["identity_approved"]["value"] if r["code"] not in official.CAMPAIGN_CODES]
        for n in ("identity_pending","identity_approved"):
            before["sources"][n]["jsonb_md5"]=official._digest(before["sources"][n]["value"])
        official.validate_snapshot(before)
        with patch.object(official,"load",return_value=(before,"e"*64)):
            s=run.start(REQUEST,prior_families=[],official=True)
            ident=run.chain_packet(s)["payload"]["identity"]
            self.assertNotIn("coral",ident["colors"]); self.assertNotIn("campaign_rules",ident)
            self.assertIn("lime",ident["official_sources"]["omitted_roles"])
        # 2. The committed export: latest version APPROVED and ACTIVE, with the owner's rule.
        official.validate_snapshot(post)
        bad=copy.deepcopy(post); bad["sources"]["identity_pending"]["value"][0]["usage_rule"]["max_area_pct"]=0
        bad["sources"]["identity_pending"]["jsonb_md5"]=official._digest(bad["sources"]["identity_pending"]["value"])
        with self.assertRaisesRegex(ValueError,"OFFICIAL_USAGE_RULE"): official.validate_snapshot(bad)
        with patch.object(official,"load",return_value=(post,sha)):
            s=run.start(REQUEST,prior_families=[],official=True,client_code="SIM-ALTO-HUARANGO")
            ident=run.chain_packet(s)["payload"]["identity"]
            self.assertEqual((ident["colors"]["coral"],ident["colors"]["lime"]),("#F26B52","#B8F227"))
            self.assertEqual(sorted(ident["campaign_rules"]),["coral","lime"])
            self.assertNotIn("lime",ident["official_sources"]["pending_roles"])
            self.assertNotIn("lime",ident["art_direction"]["cta_accent_roles"])
            self.assertEqual(ident["constraints"]["cta_blocked_roles"],["coral","lime"])
            answers=copy.deepcopy(a)
            for k in ("COPY","LANGUAGE_REVIEW"):
                answers[k]["copy"]["body"]="Personal del Colegio Alto Huarango: "+a[k]["copy"]["body"]
            for stage in ("COPY","LANGUAGE_REVIEW","STRATEGY","ART_EXPLORATION_V3","ART_SELECTION_V3","ART_BLUEPRINT"):
                pending=run.replay(s); self.assertEqual(pending["stage"],stage)
                r=copy.deepcopy(answers[stage]); r["request_sha256"]=pending["request"]["sha256"]; run.answer(s,r)
            judge=run.replay(s)
            self.assertEqual(judge["stage"],"SPECIALIZED_REVIEW")
            jp=judge["request"]["payload"]
            # 3. The judge receives the craft sources, the plan's declared use and the campaign rules.
            self.assertEqual([x["id"] for x in jp["knowledge"]["sources"]],[x["id"] for x in run.replay({**copy.deepcopy(s),"attempts":[]})["request"]["payload"]["knowledge"]["sources"]])
            self.assertIn("declared_source_use",jp)
            self.assertIn("campaign_rules",jp["identity"]); self.assertIn("identity.campaign_rules",jp["instruction"])
            # 4. Coral or lime in the CTA is refused by code.
            lime_cta=copy.deepcopy(s); lime_cta["attempts"]=[]
            art=copy.deepcopy(answers["ART_BLUEPRINT"])
            for row in art["layers"]:
                if row["kind"]=="cta":
                    row["cta_treatment"]={"mode":"ACCENT_FILLED","radius_px":20,"padding_x_px":24,"stroke_px":0}
                    row["color_roles"]=["lime","ink"]
            plan=run.replay(lime_cta)["request"]
            art["request_sha256"]=plan["sha256"]
            with self.assertRaisesRegex(ValueError,"CTA_TREATMENT_MODE"): run.answer(lime_cta,art)
            with self.assertRaisesRegex(ValueError,"P5_CTA_BLOCKED_COLOR_ROLE"): run.check_cta_blocked_roles(ident,art)
            # Neither the contract nor the situations instruction offers what the rule blocks.
            self.assertNotIn("ACCENT_FILLED",_json.dumps(plan["payload"]["cta_treatment_contract"]))
            from saly_creative_situations_v1 import compact_context
            for stage in ("ART_BLUEPRINT","SPECIALIZED_REVIEW"):
                blocked=compact_context(stage,run.seal,["coral","lime"])["payload"]["instruction"]
                self.assertNotIn("ACCENT_FILLED",blocked); self.assertIn("nunca en coral ni en lima",blocked)
                for mode in ("FILLED","OUTLINE"): self.assertIn(mode,blocked)
                free=compact_context(stage,run.seal)["payload"]["instruction"]
                for mode in ("FILLED","OUTLINE","ACCENT_FILLED"): self.assertIn(mode,free)
        # 5. A company claim with a figure the company data does not have is refused; so is a client piece that never names the client.
        s=run.start(REQUEST,prior_families=[],official=True,client_code="SIM-ALTO-HUARANGO")
        invented=copy.deepcopy(a["COPY"]); invented["copy"]["body"]="Personal del Colegio Alto Huarango: "+invented["copy"]["body"]
        invented["claims"].append({"claim":"El colegio paga el 100% de la comisión.","source":"company"})
        invented["request_sha256"]=run.replay(s)["request"]["sha256"]
        with self.assertRaisesRegex(ValueError,"P5_COMPANY_CLAIM_FIGURE_NOT_IN_SOURCE"): run.answer(copy.deepcopy(s),invented)
        unnamed=copy.deepcopy(a["COPY"]); unnamed["request_sha256"]=run.replay(s)["request"]["sha256"]
        with self.assertRaisesRegex(ValueError,"P5_CLIENT_NOT_USED_IN_COPY"): run.answer(copy.deepcopy(s),unnamed)
        # 6. At the image limit the best attempt comes back, never as accepted.
        def row(n_open):
            crit={k:{"status":"PASS","region":"r","observation":"o","correction":None} for k in ("A","B","C")}
            for k in list(crit)[:n_open]: crit[k].update(status="DEFECT",correction="corregir")
            return {"qa_receipt":{"sha256":str(n_open)*64,"payload":{"review":{"criteria":crit}}}}
        best=executor.best_image_attempt([row(2),row(1),row(3)],[b"x",b"y",b"z"])
        self.assertEqual((best["attempt"],best["accepted"],best["status"]),(2,False,"NOT_ACCEPTED_BEST_OF_LIMIT"))
        self.assertEqual(list(best["open_findings"]),["A"])
        print("SALY_V5_CAMPAIGN_RULES_AND_CHECKS: PASS; CORAL_LIME_WITH_RULES; JUDGE_SEES_SOURCES; CTA_BLOCKED; FIGURE_CHECK; CLIENT_NAMED; BEST_ATTEMPT")

    def test_official_commercial_decisions(self):
        """Commission, claim and campaign moment come from their tables, only for the pieces they apply to."""
        import saly_p5_official_sources_v1 as official
        a,_=self.composition_answers()
        def at_review(copy_text,**kw):
            s=run.start(REQUEST,prior_families=[],official=True,**kw)
            r=copy.deepcopy(a["COPY"]); r["copy"]["body"]=copy_text
            r["request_sha256"]=run.replay(s)["request"]["sha256"]; run.answer(s,r); return s
        shown="Comisión desde S/ 3.60 incluido IGV."
        # The profile agrees with the table: no older amount, no blanket ban, and the table is partial.
        profile=official.load()[0]["sources"]["company_profile"]["value"]
        text=json.dumps(profile,ensure_ascii=False)
        self.assertEqual(profile["version_label"],"v4")
        # Quoted phrases are the ones a piece may not say; the required "desde" is not one of them.
        from saly_company_profile_v1 import company_context
        from saly_language_review_v1 import prohibited_terms
        self.assertEqual({q for k,q in prohibited_terms(company_context(profile,source=official.SOURCE_LABEL)) if k=="PROHIBITED"},
                         {"Sin impactar tu flujo de caja","sin intereses","sin trámites"})
        for old in ("3,90","6,90","mientras la tabla completa"): self.assertNotIn(old,text)
        self.assertIn("parcial",profile["fields"]["PRODUCTO"][13]["statement"])
        self.assertIn("desde S/ 700",profile["pending"][0]["question"])
        # Without a declared piece kind nothing commercial travels and the amount is refused.
        plain=run.start(REQUEST,prior_families=[],official=True)
        packet=run.chain_packet(plain)["payload"]
        self.assertNotIn("commercial",packet["identity"]["company"]); self.assertNotIn("piece_kind",plain)
        self.assertNotIn("company.commercial",packet["copy_request"]["payload"]["instruction"])
        with self.assertRaisesRegex(ValueError,"COPY_UNSUPPORTED_FIGURE"): at_review(shown)
        # Owner, 22/12/2026: a "cheapest" piece keeps the claim but shows no amount; only a request for the amount does.
        with self.assertRaisesRegex(ValueError,"COPY_UNSUPPORTED_FIGURE"): at_review(shown,piece_kind="CONCEPTO_MAS_BARATOS")
        cheap=run.replay(at_review("Somos la comisión más baja.",piece_kind="CONCEPTO_MAS_BARATOS"))["request"]["payload"]["company"]["commercial"]
        self.assertEqual((cheap["commission_display"],cheap["claims"]),(None,["Somos la comisión más baja."]))
        for kind in ("PIEZA_DE_PRECIO",):
            s=at_review(shown,piece_kind=kind)
            pending=run.replay(s); self.assertEqual(pending["stage"],"LANGUAGE_REVIEW")
            com=pending["request"]["payload"]["company"]["commercial"]
            self.assertEqual((com["commission_display"],com["claims"],com["moment"]),("desde S/ 3.60 incluido IGV",["Somos la comisión más baja."],None))
            self.assertIn("company.commercial",pending["request"]["payload"]["instruction"])
            self.assertNotIn("965",str(com))  # the printed-piece WhatsApp is not for this format
        # Any other amount, a fragment, or a piece that hides the commission, the "desde" or the IGV.
        for bad,code in (("Comisión desde S/ 3.90 incluido IGV.","COPY_UNSUPPORTED_FIGURE"),
                         ("Comisión desde S/ 3.60 incluido IGV y S/ 60 más.","COPY_UNSUPPORTED_FIGURE"),
                         ("Comisión desde S/ 3.60 y 41.77 incluido IGV.","COPY_UNSUPPORTED_FIGURE"),
                         ("Comisión desde S/ 3.60.","P5_COMMISSION_NOT_SHOWN"),
                         ("Comisión de S/ 3.60 incluido IGV.","P5_COMMISSION_NOT_SHOWN"),
                         (a["COPY"]["copy"]["body"],"P5_COMMISSION_NOT_SHOWN")):
            with self.assertRaisesRegex(ValueError,code): at_review(bad,piece_kind="PIEZA_DE_PRECIO")
        # The reviewer cannot drop it either, and the strategy receives the same decisions.
        def reviewed(body):
            s=at_review(shown,piece_kind="PIEZA_DE_PRECIO"); r=copy.deepcopy(a["LANGUAGE_REVIEW"])
            r["copy"]["body"]=body; r["request_sha256"]=run.replay(s)["request"]["sha256"]
            if body!=shown:
                r.update(verdict="REVISED",issues=[{"slot":"body","original":shown,"problem":"Prueba.","kind":"CLARITY","revised":body}])
            return run.answer(s,r)
        nxt=reviewed(shown)
        self.assertEqual(nxt["stage"],"STRATEGY")
        self.assertIn("company.commercial",nxt["request"]["payload"]["instruction"])
        with self.assertRaisesRegex(ValueError,"P5_COMMISSION_NOT_SHOWN"): reviewed("Con la comisión clara desde el inicio.")
        # Moments: purpose only, what is undefined stays null; inside a client they need the client.
        s=run.start(REQUEST,prior_families=[],official=True,client_code="SIM-ALTO-HUARANGO",moment="LANZAMIENTO")
        com=run.chain_packet(s)["payload"]["identity"]["company"]["commercial"]
        self.assertEqual((com["moment"]["purpose"],com["moment"]["tone"],com["commission_display"],com["claims"]),
                         ("Que los trabajadores se enteren y se registren.",None,None,[]))
        run.start(REQUEST,prior_families=[],official=True,moment="POSICIONAMIENTO")
        for kw,code in (({"moment":"LANZAMIENTO"},"P5_MOMENT_NEEDS_CLIENT"),({"moment":"ADQUISICION_B2B"},"P5_MOMENT_AUDIENCE_NOT_SUPPORTED"),
                        ({"moment":"NO_EXISTE"},"OFFICIAL_MOMENT_NOT_FOUND"),({"piece_kind":"CTA_IMPRESO"},"OFFICIAL_PIECE_KIND")):
            with self.assertRaisesRegex(ValueError,code): run.start(REQUEST,prior_families=[],official=True,**kw)
        with self.assertRaisesRegex(ValueError,"P5_COMMERCIAL_NEEDS_OFFICIAL_SOURCES"): run.start(REQUEST,prior_families=[],piece_kind="PIEZA_DE_PRECIO")
        # A hand-edited tier is refused.
        bad,_=official.load(); bad["sources"]["commercial"]["value"]["tiers"][0]["commission"]="1.00"
        with self.assertRaisesRegex(ValueError,"OFFICIAL_SOURCE_DIGEST:commercial"): official.validate_snapshot(bad)
        print("SALY_V5_COMMERCIAL: PASS; COMMISSION_FROM_TABLE; ONLY_PRICING; MOMENT_PURPOSE; EXACT_AMOUNT")

    def test_chat_guide_is_current(self):
        """The ChatGPT guide on main is exactly what the stage requests carry now."""
        import saly_p5_chat_guide_v1 as guide
        self.assertEqual(guide.stale(),[],"Run: python3 scripts/saly_p5_chat_guide_v1.py write")
        text={n:(run.ROOT/guide.FOLDER/n).read_text(encoding="utf-8") for n in guide.FILES}
        one,two,three=(text[n] for n in guide.FILES)
        for n in guide.FILES: self.assertIn(guide.FOLDER+n,one)
        self.assertIn("«desde S/ 3.60 incluido IGV»",one)
        for old in ("3,90","6,90"): self.assertNotIn(old,one)
        self.assertTrue((run.ROOT/guide.LOGO).is_file())
        self.assertIn("**El botón nunca usa:** `coral`, `lime`.",two)
        self.assertEqual(three.count("`VIS-D"),30)
        # UX and UI review, 22/12/2026: one rule per subject, half the reading, and nothing that only code can use.
        self.assertLess(guide.validate_reading_budget(text),guide.READING_WORD_LIMIT)
        # The producer itself refuses an over-budget candidate before writing any file.
        just_below={n:"" for n in guide.FILES}
        just_below[guide.FILES[0]]="word "*(guide.READING_WORD_LIMIT-1)
        self.assertEqual(guide.validate_reading_budget(just_below),guide.READING_WORD_LIMIT-1)
        with self.assertRaisesRegex(ValueError,"P5_CHAT_GUIDE_READING_BUDGET"):
            guide.validate_reading_budget({**just_below,guide.FILES[1]:"word"})
        for gone in ("No impongas un número de bloques","acción editorial","CTA editorial","compositor","title_pool","source_use","layer_excerpt","This explicit"):
            for n in guide.FILES: self.assertNotIn(gone,text[n],n)
        for kept in ("30 palabras","máximo 8 palabras","Pregunta en tu empresa","Si tu empresa tiene convenio. Sujeto a disponibilidad."): self.assertIn(kept,one)
        for kept in ("55 %","15 %","35 %","70 px","28 px","43 px","Un solo borde","24 px"): self.assertIn(kept,two)
        # Owner, 22/12/2026: the piece was shown and closed without its logo until the person asked for it.
        for kept in ("es un borrador sin logo","sin ese archivo no hay entrega","sin preguntar ni esperar a que te lo pidan","Solo con `pieza.png` a la vista"): self.assertIn(kept,three)
        import saly_p5_chat_text_v1 as chat
        with self.assertRaisesRegex(ValueError,"P5_CHAT_TEXT_REVIEW:COPY"): chat.chat_text("COPY","otra instrucción")
        # A request field nobody classified stops the build instead of being dropped in silence.
        from unittest.mock import patch
        with patch.object(guide,"STATIC",guide.STATIC-{"slots"}), self.assertRaisesRegex(ValueError,"P5_CHAT_GUIDE_UNKNOWN_FIELD:COPY:slots"):
            guide.packets()

    def test_negative_advertising_copy_examples(self):
        """Negative commercial examples, anchored to the actual text; no artistic quota."""
        from saly_language_review_v1 import review_packet, accept_language_review, FLEX_REVIEW_RESPONSE
        from saly_copywriter_v1 import FLEX_COPY_RESPONSE, SLOT_LIMITS
        original=self.l07_authored_fixture()["COPY"]
        state=run.start(REQUEST,flexible_copy=True)
        cr=run.replay(state)["request"]
        def written(texts):
            r=copy.deepcopy(original)
            r.update(schema=FLEX_COPY_RESPONSE,request_sha256=cr["sha256"],copy=texts,
                slot_decisions={k:{"decision":"INCLUDE" if k in texts else "OMIT","reason":"Caso negativo o control positivo."} for k in SLOT_LIMITS})
            return r
        def assessment(packet, evidence, effort="LOW"):
            texts=packet["payload"]["copy"]
            return {"schema":FLEX_REVIEW_RESPONSE,"request_sha256":packet["sha256"],"reading":"Lectura contractual.",
                    "copy":copy.deepcopy(texts),"pending":[],"verdict":"APPROVED","issues":[],
                    "reading_assessment":{"first_read":"Adelanto","key_message":"Acceso al salario trabajado.",
                        "mobile_effort":effort,"conditions_preserved":True,"conditions_evidence":evidence,
                        "slots":{k:{"decision":"KEEP","contribution":"Información","reason":"Caso de prueba."} for k in texts}}}
        def ev(e,a,slot="helper"):
            return {"eligibility":{"slot":slot,"quote":e},"availability":{"slot":slot,"quote":a}}
        core={"headline":"Adelanta parte del sueldo","cta":"Conoce SALY"}
        good="Para trabajadores de empresas con convenio. Sujeto a disponibilidad."
        valid=ev("Para trabajadores de empresas con convenio.","Sujeto a disponibilidad.")
        cases=[
            ("sin ambas condiciones",{"helper":"Para trabajadores."},ev("Para trabajadores.","Para trabajadores."),"CONDITION_EVIDENCE_INSUFFICIENT"),
            ("sin disponibilidad",{"helper":"Para trabajadores de empresas con convenio."},ev("Para trabajadores de empresas con convenio.","Para trabajadores de empresas con convenio."),"CONDITION_EVIDENCE_INSUFFICIENT"),
            ("sin convenio",{"helper":"Sujeto a disponibilidad."},ev("Sujeto a disponibilidad.","Sujeto a disponibilidad."),"CONDITION_EVIDENCE_INSUFFICIENT"),
            ("convenio negado",{"helper":"Sin convenio. Sujeto a disponibilidad."},ev("convenio","Sujeto a disponibilidad."),"CONDITION_EVIDENCE_CONTRADICTION"),
            ("disponibilidad negada",{"helper":"Empresas con convenio. Sin importar tu saldo."},ev("Empresas con convenio.","tu saldo."),"CONDITION_EVIDENCE_CONTRADICTION"),
            ("disponibilidad cosmética",{"helper":"Empresas con convenio. SALY disponible."},ev("Empresas con convenio.","SALY disponible."),"CONDITION_EVIDENCE_INSUFFICIENT"),
            ("cita inventada",{"helper":"Para trabajadores."},valid,"CONDITION_EVIDENCE_UNBOUND"),
            ("cita ausente",{"helper":good},{"eligibility":None,"availability":valid["availability"]},"CONDITION_MISSING"),
            ("sueldo íntegro",{"headline":"Tu sueldo antes del pago","helper":good},valid,"FINDING_IGNORED:WHOLE_SALARY_PROMISE"),
            ("literal ambiguo",{"headline":"Accede a parte de tu sueldo","helper":good},valid,"FINDING_IGNORED:AMBIGUOUS_A_PARTE"),
            ("duplicación literal",{"helper":good,"body":"Conoce SALY"},valid,"COGNITIVE_RETURN_REQUIRED"),
        ]
        for name,changes,evidence,code in cases:
            with self.subTest(name=name):
                texts={**core,**changes}
                packet=review_packet(cr["payload"]["order"],texts,original["promise"],cr["payload"].get("company"),flexible=True)
                with self.assertRaisesRegex(ValueError,"LANGUAGE_REVIEW_"+code):
                    accept_language_review(packet,assessment(packet,evidence))
        # An explicit high reading effort or excessive text cannot be approved,
        # even when claims and conditions are sound.
        packet=review_packet(cr["payload"]["order"],{**core,"helper":good},original["promise"],cr["payload"].get("company"),flexible=True)
        high=assessment(packet,valid,effort="HIGH")
        with self.assertRaisesRegex(ValueError,"LANGUAGE_REVIEW_COGNITIVE_RETURN_REQUIRED"):
            accept_language_review(packet,high)
        excess=assessment(packet,valid)
        excess["reading_assessment"]["slots"]["headline"]["decision"]="EXCESSIVE"
        with self.assertRaisesRegex(ValueError,"LANGUAGE_REVIEW_COGNITIVE_RETURN_REQUIRED"):
            accept_language_review(packet,excess)
        # Unsupported promise is rejected by the copy stage before UX review.
        bad={**core,"headline":"Dinero garantizado al instante","helper":good}
        with self.assertRaisesRegex(ValueError,"COPY_RISKY_CLAIM"):
            run.answer(copy.deepcopy(state),written(bad))
        # Real rejection reproducer must not reach STRATEGY.
        pending=run.answer(state,written({**core,"helper":"Para trabajadores."}))
        with self.assertRaisesRegex(ValueError,"LANGUAGE_REVIEW_CONDITION_EVIDENCE_INSUFFICIENT"):
            run.answer(state,assessment(pending["request"],ev("Para trabajadores.","Para trabajadores.")))
        self.assertEqual(run.replay(state)["stage"],"LANGUAGE_REVIEW")
        returned=assessment(pending["request"],{"eligibility":None,"availability":None})
        returned["verdict"]="RETURN_TO_COPY"
        returned["reading_assessment"]["conditions_preserved"]=False
        returned["issues"]=[{"slot":"helper","original":"Para trabajadores.","problem":"Faltan condiciones de convenio y disponibilidad.","kind":"CLARITY","revised":""}]
        self.assertEqual(run.answer(state,returned)["stage"],"COPY")
        self.assertEqual(len(state["copy_history"]),1)
        # A short piece and an alternative wording remain accepted. Evidence can
        # be drawn from distinct roles; no fixed phrase is required.
        positives=[
            ({**core,"helper":good},valid),
            ({**core,"helper":"Si tu empresa está afiliada.","body":"Solicita según tu saldo disponible."},
             {"eligibility":{"slot":"helper","quote":"Si tu empresa está afiliada."},"availability":{"slot":"body","quote":"Solicita según tu saldo disponible."}})
        ]
        for texts,evidence in positives:
            packet=review_packet(cr["payload"]["order"],texts,original["promise"],cr["payload"].get("company"),flexible=True)
            self.assertEqual(accept_language_review(packet,assessment(packet,evidence))["next_stage"],"STRATEGY")
        from saly_p5_executor_v1 import run_native_chat_session
        visits=[]
        def consume_negative(pending):
            visits.append(pending["stage"])
            q=pending["request"]
            if pending["stage"]=="COPY":
                self.assertEqual(q["payload"]["schema"],"SALY_CREATIVE_COPY_REQUEST_V2")
                r=written({**core,"helper":"Para trabajadores."})
                r["request_sha256"]=q["sha256"]
                return r
            self.assertEqual(pending["stage"],"LANGUAGE_REVIEW")
            self.assertIn("Ejemplos negativos de evaluación",q["payload"]["instruction"])
            return assessment(q,ev("Para trabajadores.","Para trabajadores."))
        out,rc=run_native_chat_session(REQUEST,consume_stage=consume_negative,stop_before_image=True)
        self.assertEqual((rc,out["status"]),(1,"BLOCKED"))
        self.assertEqual(out["state"]["schema"],run.OFFICIAL_STATE)
        self.assertEqual(visits,["COPY","LANGUAGE_REVIEW"])
        self.assertNotIn("image_prompt",out)
        self.assertIn("LANGUAGE_REVIEW_CONDITION_EVIDENCE_INSUFFICIENT",out["code"])
        print("SALY_COPY_NEGATIVE_READBACK=13_NEGATIVE_REVIEW; 1_UNSUPPORTED_CLAIM; 1_CHAIN_BLOCK; 2_POSITIVE")

    def test_flex_copy_cognitive_return_and_reduced_prompt(self):
        """Reduced content and actual chain controls; fixtures, not semantic accreditation."""
        import saly_p5_executor_v1 as executor
        from saly_copywriter_v1 import SLOT_LIMITS, FLEX_COPY_RESPONSE
        from saly_language_review_v1 import FLEX_REVIEW_RESPONSE
        authored = self.l07_authored_fixture()
        original = copy.deepcopy(authored["COPY"])
        removed = {"label", "kicker", "badge"}
        reduced = {k: v for k, v in original["copy"].items() if k not in removed}
        def write_copy(cr, texts):
            a = copy.deepcopy(original)
            a.update(schema=FLEX_COPY_RESPONSE, request_sha256=cr["sha256"], copy=texts,
                     slot_decisions={k: {"decision": "INCLUDE" if k in texts else "OMIT",
                        "reason": "Fixture: comunica función necesaria." if k in texts else "Fixture: apoyo redundante."}
                        for k in SLOT_LIMITS})
            return a
        def read_copy(lr, rejected=False):
            texts = lr["payload"]["copy"]
            bad = removed & set(texts) if rejected else set()
            return {"schema": FLEX_REVIEW_RESPONSE, "request_sha256": lr["sha256"],
                    "reading": "Se entiende adelanto de sueldo ya trabajado, antes del pago.",
                    "copy": copy.deepcopy(texts), "pending": [],
                    "verdict": "RETURN_TO_COPY" if rejected else "APPROVED",
                    "issues": [{"slot": k, "original": texts[k], "problem": "Repite el titular, canal o propósito.",
                                "kind": "REDUNDANCY", "revised": ""} for k in sorted(bad)],
                    "reading_assessment": {"first_read": "Beneficio y acción.", "key_message": "Sueldo ganado antes del pago.",
                                           "mobile_effort": "HIGH" if rejected else "LOW",
                                           "conditions_preserved": True, "conditions_evidence": {"eligibility":{"slot":"helper","quote":"Para trabajadores de empresas con convenio."},"availability":{"slot":"helper","quote":"Sujeto a disponibilidad."}},
                                           "slots": {k: {"decision": "REDUNDANT" if k in bad else "KEEP",
                                                        "contribution": "Fixture: función del rol " + k,
                                                        "reason": "Fixture: repetición innecesaria." if k in bad else "Fixture: información distinta."}
                                                     for k in texts}}}
        s = run.start(REQUEST, flexible_copy=True)
        first = run.replay(s)
        self.assertEqual(s["schema"], run.FLEX_COPY_STATE)
        self.assertIn("slot_decisions", first["request"]["payload"]["response_fields"])
        denied = write_copy(first["request"], {k:v for k,v in reduced.items() if k != "helper"})
        with self.assertRaisesRegex(ValueError, "COPY_SLOTS"):
            run.answer(s, denied)
        step = run.answer(s, write_copy(first["request"], original["copy"]))
        self.assertEqual(step["stage"], "LANGUAGE_REVIEW")
        rejection = read_copy(step["request"], True)
        forged = copy.deepcopy(rejection); forged.update(verdict="APPROVED", issues=[])
        with self.assertRaisesRegex(ValueError, "LANGUAGE_REVIEW_COGNITIVE_RETURN_REQUIRED"):
            run.answer(s, forged)
        returned = run.answer(s, rejection)
        self.assertEqual(returned["stage"], "COPY")
        self.assertEqual(len(s["copy_history"]), 1)
        self.assertEqual(returned["request"]["payload"]["review_response"], rejection)
        cr = returned["request"]["payload"]["original_copy_request"]
        corrected = write_copy(cr, reduced)
        correction = {"schema": "SALY_P5_COPY_CORRECTION_RESPONSE_V1",
                      "request_sha256": returned["request"]["sha256"], "copy_response": corrected}
        self.assertEqual(run.answer(s, correction)["stage"], "LANGUAGE_REVIEW")
        step = run.replay(s)
        approved = read_copy(step["request"])
        missing = copy.deepcopy(approved); del missing["reading_assessment"]["slots"]["helper"]
        with self.assertRaisesRegex(ValueError, "LANGUAGE_REVIEW_READING_ASSESSMENT"):
            run.answer(s, missing)
        qualifier = copy.deepcopy(approved)
        qualifier["reading_assessment"]["conditions_preserved"] = False
        with self.assertRaisesRegex(ValueError, "LANGUAGE_REVIEW_CONDITIONS_RETURN_REQUIRED"):
            run.answer(s, qualifier)
        self.assertEqual(run.answer(s, approved)["stage"], "STRATEGY")
        self.assertEqual(set(run.replay(s)["request"]["payload"]["brief"]) - {"objective", "audience"}, set(reduced))
        # Project the previous visual fixture to the reduced roles. Semantics remain fixture-only.
        art = authored["ART_BLUEPRINT"]
        art["layers"] = [r for r in art["layers"] if r["id"] not in removed]
        art["reading_order"] = [k for k in art["reading_order"] if k not in removed]
        for v in art["atlas_application"].values():
            v["layers"] = [k for k in v["layers"] if k not in removed]
        for row in art["anti_pattern_review"]:
            row["layers"] = [k for k in row["layers"] if k not in removed] or ["headline"]
            if row["signal_id"] == "VIDEO-03":
                row["decision"] = "Se omiten categoría y antetítulo; titular abierto sin contenedores."
        review = authored["SPECIALIZED_REVIEW"]
        for code, facets in review["criteria"].items():
            for row in facets:
                row["layer_ids"] = [k for k in row["layer_ids"] if k not in removed]
                if code == "VIS-D01.03":
                    row["evidence"] = "Se retiran categoría, antetítulo y badge; cuerpo y titular cumplen funciones distintas."
                    row["action"] = "No reintroducir apoyos redundantes."
        strategy = authored["STRATEGY"]
        strategy["message_priority"] = [k for k in strategy["message_priority"] if k not in removed]
        strategy["guardrails"][-1] = "Conservar los literales elegidos y las condiciones materiales."
        for stage in ("STRATEGY", "ART_EXPLORATION_V3", "ART_SELECTION_V3", "ART_BLUEPRINT", "SPECIALIZED_REVIEW"):
            step = run.replay(s)
            self.assertEqual(step["stage"], stage)
            a = authored[stage]; a["request_sha256"] = step["request"]["sha256"]
            run.answer(s, a)
        result = run.replay(s)
        self.assertEqual(result["stage"], "IMAGE_PROMPT")
        self.assertEqual(sorted(result["result"]["payload"]["texts"]), sorted(reduced.values()))
        self.assertTrue(result["result"]["payload"]["checks"]["texts_count"])
        for key in removed:
            self.assertNotIn(original["copy"][key], result["result"]["payload"]["texts"])
        # Verify chat candidate actually selects the new contract and calls the unchanged consumers.
        def consume(pending):
            stage = pending["stage"]
            request = pending["request"]
            if stage == "COPY":
                return write_copy(request, reduced)
            if stage == "LANGUAGE_REVIEW":
                return read_copy(request)
            response = copy.deepcopy(authored[stage])
            response["request_sha256"] = request["sha256"]
            return response
        out, rc = executor.run_native_chat_session(REQUEST, consume_stage=consume,
                         stop_before_image=True, flexible_copy=True)
        self.assertEqual((rc, out["status"]), (0, "IMAGE_PROMPT_READY"))
        self.assertEqual(out["state"]["schema"], run.FLEX_COPY_STATE)
        self.assertEqual(sorted(out["image_prompt"]["payload"]["texts"]), sorted(reduced.values()))
        self.assertEqual(out["image_qa_history"], [])
        # Three essential roles are permitted as an alternative; no forced eight slots.
        small = {k: reduced[k] for k in ("headline", "cta", "helper")}
        compact = run.start(REQUEST, flexible_copy=True)
        self.assertEqual(run.answer(compact, write_copy(run.replay(compact)["request"], small))["stage"], "LANGUAGE_REVIEW")
        # Exact duplicate evidence cannot be approved or hidden by a mobile-effort assertion.
        repeated = dict(reduced, badge=reduced["body"][:30])
        repeated["badge"] = repeated["cta"]
        duplicate = run.start(REQUEST, flexible_copy=True)
        step = run.answer(duplicate, write_copy(run.replay(duplicate)["request"], repeated))
        self.assertTrue(any(f["code"] == "DUPLICATE_LITERAL" for f in step["request"]["payload"]["findings"]))
        with self.assertRaisesRegex(ValueError, "LANGUAGE_REVIEW_COGNITIVE_RETURN_REQUIRED"):
            run.answer(duplicate, read_copy(step["request"]))
        print("SALY_FLEX_COPY_READBACK=8_TO_5; RETURN_TO_COPY; 5/5_SEALED; CHAT_V3; 3_ROLES; DUPLICATE_BLOCK")

if __name__ == "__main__":
    unittest.main()
