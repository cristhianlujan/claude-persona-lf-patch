"""SALY P5 executor: one active native-chat session, no Issue transport.

The chat-only session consumes native roles and image callbacks supplied by
its host, without a checkpoint carrier. The optional governed adapter separately
requires an authorized direct carrier. Neither path invokes a model by itself,
creates an Issue, or attests provider dispatch or host delivery. V1 envelopes
remain for historical regression; new chat sessions use recovery V2.
"""
import hashlib
import json
import re
import sys
from copy import deepcopy
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import saly_p5_chain_v1 as chain  # noqa: E402
from saly_p5_cold_read_v1 import GUIDANCE as COLD_READ_GUIDANCE, hide_author_reasons  # noqa: E402
from saly_p5_idea_v1 import DEVICE as IDEA_DEVICE, GUIDANCE as IDEA_GUIDANCE  # noqa: E402

RUN_SCHEMA = "LF_SALY_P5_RUN_REQUEST_V1"
STEP_SCHEMA = "LF_SALY_P5_STEP_REQUEST_V1"
BEGIN_ACTION = "saly_p5_begin_v1"
STATE_ACTION = "saly_p5_state_v1"
STEP_ACTION = "saly_p5_step_record_v1"
STAGES = ("COPY", "LANGUAGE_REVIEW", "STRATEGY", "ART_EXPLORATION_V3", "ART_SELECTION_V3",
          "ART_BLUEPRINT", "SPECIALIZED_REVIEW")
EXECUTION_ID = re.compile(r"EXEC-SALY-P5-[0-9]{1,20}-[0-9a-f]{12}")
MAX_REQUEST_BYTES = 60000


def is_p5(data):
    return isinstance(data, dict) and data.get("schema_version") in (RUN_SCHEMA, STEP_SCHEMA)


def parse_request(data):
    """Strict direct envelope parser. Raises ValueError('SALY_P5_...') on any deviation."""
    if not is_p5(data):
        raise ValueError("SALY_P5_REQUEST_SCHEMA_UNKNOWN")
    if len(json.dumps(data, ensure_ascii=False).encode("utf-8")) > MAX_REQUEST_BYTES:
        raise ValueError("SALY_P5_REQUEST_TOO_LARGE")
    if data["schema_version"] == RUN_SCHEMA:
        if set(data) != {"schema_version", "request_text"}:
            raise ValueError("SALY_P5_RUN_REQUEST_FIELDS_INVALID")
        text = data["request_text"]
        if not isinstance(text, str) or not text or text != text.strip() or len(text) > 180:
            raise ValueError("SALY_P5_RUN_REQUEST_TEXT_INVALID")
        return {"kind": "SALY_P5_RUN", "request_text": text}
    if set(data) != {"schema_version", "execution_id", "stage", "response"}:
        raise ValueError("SALY_P5_STEP_REQUEST_FIELDS_INVALID")
    if not isinstance(data["execution_id"], str) or not EXECUTION_ID.fullmatch(data["execution_id"]):
        raise ValueError("SALY_P5_STEP_REQUEST_EXECUTION_ID_INVALID")
    if data["stage"] not in STAGES:
        raise ValueError("SALY_P5_STEP_REQUEST_STAGE_INVALID")
    if not isinstance(data["response"], dict) or not data["response"]:
        raise ValueError("SALY_P5_STEP_REQUEST_RESPONSE_INVALID")
    return {"kind": "SALY_P5_STEP", "execution_id": data["execution_id"], "stage": data["stage"],
            "response": data["response"]}


def _next(step):
    out = {"stage": step["stage"]}
    if "attempt" in step:
        out["attempt"] = step["attempt"]
    if step["stage"] in ("IMAGE_PROMPT", "BLOCKED"):
        out["result"] = step["result"]
    else:
        out["request"] = step["request"]
    return out


def _ok(code, reply):
    return code == 200 and isinstance(reply, dict) and reply.get("outcome") == "OK"


def _blocked(phase, code, **extra):
    return {"phase": phase, "status": "BLOCKED", "code": code, "write_performed": False, **extra}


def begin(text, call, *, recovery=False):
    # Recovery is opt-in for a qualified direct carrier; V1 is historical.
    state = chain.start(text, recovery=recovery)
    step = chain.replay(state)
    if step["stage"] != "COPY":
        return _blocked("SALY_P5_BEGIN", "SALY_P5_FIRST_STAGE_NOT_COPY"), 1
    code, reply = call({"action": BEGIN_ACTION,
                        "request": {"request_text": text, "state": state, "next": _next(step)}})
    if not _ok(code, reply) or not isinstance(reply.get("execution_id"), str) \
            or not EXECUTION_ID.fullmatch(reply["execution_id"]) or reply.get("next_stage") != "COPY":
        return _blocked("SALY_P5_BEGIN", "SALY_P5_EDGE_BEGIN_NOT_CONFIRMED", http_status=code, reply=reply), 1
    return {"phase": "SALY_P5_BEGIN", "status": "RECORDED", "execution_id": reply["execution_id"],
            "result": reply.get("result"), "next_stage": "COPY", "write_performed": True}, 0


def read_state(execution_id, call):
    code, reply = call({"action": STATE_ACTION, "execution_id": execution_id})
    if not _ok(code, reply) or reply.get("execution_id") != execution_id:
        return None, (code, reply)
    return reply, None


def step(req, call):
    current, fault = read_state(req["execution_id"], call)
    if fault:
        return _blocked("SALY_P5_STEP", "SALY_P5_STATE_NOT_READ", http_status=fault[0], reply=fault[1]), 1
    if current.get("status") != "IN_PROGRESS":
        return _blocked("SALY_P5_STEP", "SALY_P5_RUN_NOT_IN_PROGRESS", status=current.get("status")), 1
    cp = current["checkpoint_payload"]
    if cp.get("next_stage") != req["stage"]:
        return _blocked("SALY_P5_STEP", "SALY_P5_STAGE_MISMATCH", expected_stage=cp.get("next_stage")), 1
    state = deepcopy(cp["state"])
    pending = chain.replay(state)
    if pending["stage"] != req["stage"] or pending.get("attempt") != cp.get("next_attempt"):
        return _blocked("SALY_P5_STEP", "SALY_P5_STORED_STATE_DRIFT", replay_stage=pending["stage"]), 1
    try:
        nxt = chain.answer(state, req["response"])
        outcome, error, record_next = "ACCEPTED", None, _next(nxt)
    except (ValueError, KeyError, TypeError, IndexError, AttributeError) as exc:
        detail = str(exc) if isinstance(exc, ValueError) else f"{type(exc).__name__}:{exc}"
        outcome, error, record_next = "REJECTED", ("SALY_P5_STAGE_CONTROL:" + detail)[:500], None
    code, reply = call({"action": STEP_ACTION, "request": {
        "execution_id": req["execution_id"], "expected_checkpoint_seq": current["checkpoint_seq"],
        "stage": req["stage"], "attempt": cp.get("next_attempt"), "outcome": outcome,
        "response": req["response"], "error_code": error, "next": record_next}})
    if not _ok(code, reply) or reply.get("recorded") != outcome:
        return _blocked("SALY_P5_STEP", "SALY_P5_EDGE_STEP_NOT_CONFIRMED", http_status=code, reply=reply,
                        outcome=outcome, error_code=error), 1
    # Read back: the stored state must be exactly the one the stage control accepted.
    after, fault = read_state(req["execution_id"], call)
    if fault:
        return _blocked("SALY_P5_STEP", "SALY_P5_READBACK_FAILED", http_status=fault[0]), 1
    stored = after["checkpoint_payload"]
    if outcome == "ACCEPTED":
        terminal = nxt["stage"]
        recovery = state["schema"] == chain.RECOVERY_STATE
        expected_next = ("IMAGE_GENERATION" if recovery else None) if terminal == "IMAGE_PROMPT" else (None if terminal == "BLOCKED" else terminal)
        expected_status = "BLOCKED" if terminal == "BLOCKED" else ("COMPLETED" if terminal == "IMAGE_PROMPT" and not recovery else "IN_PROGRESS")
        consistent = (stored.get("state") == state
                      and stored.get("next_stage") == expected_next
                      and after.get("status") == expected_status
                      and (terminal != "IMAGE_PROMPT" or stored.get("image_prompt") == nxt["result"])
                      and (terminal != "BLOCKED" or stored.get("terminal_result") == nxt["result"]))
    else:
        consistent = (stored.get("state") == cp["state"] and stored.get("next_stage") == req["stage"]
                      and (stored.get("last_error") or {}).get("code") == error)
    receipt = {"phase": "SALY_P5_STEP", "status": "RECORDED" if consistent else "READBACK_MISMATCH",
               "execution_id": req["execution_id"], "stage": req["stage"], "outcome": outcome,
               "error_code": error, "run_status": after.get("status"),
               "next_stage": stored.get("next_stage"), "checkpoint_seq": after.get("checkpoint_seq"),
               "response_sha256": hashlib.sha256(json.dumps(req["response"], ensure_ascii=False,
                                                            sort_keys=True).encode("utf-8")).hexdigest(),
               "write_performed": True}
    return receipt, 0 if consistent and outcome == "ACCEPTED" else 1


def native_image_request(readback):
    """Prepare an exact same-chat handoff, not a model call or dispatch attestation."""
    chain.require(readback.get("status") == "IN_PROGRESS", "P5_NATIVE_RUN_NOT_ACTIVE")
    from saly_creative_cognition_v44 import MAX_ATTEMPTS
    cp = readback["checkpoint_payload"]
    stage = cp["next_stage"]
    chain.require(stage in ("IMAGE_GENERATION", "IMAGE_CORRECTION_REQUIRED"), "P5_NATIVE_STAGE_REQUIRED")
    chain.require(cp["state"]["schema"] == chain.RECOVERY_STATE, "P5_NATIVE_RECOVERY_STATE_REQUIRED")
    history = cp.get("image_qa_history", [])
    chain.require(isinstance(history, list) and len(history) < MAX_ATTEMPTS, "P5_NATIVE_IMAGE_BUDGET_EXHAUSTED")
    prior = None
    if stage == "IMAGE_CORRECTION_REQUIRED":
        chain.require(bool(history) and history[-1] == cp.get("image_qa"), "P5_NATIVE_CORRECTION_HISTORY")
        prior = history[-1]["qa_receipt"]
        chain.require(prior == chain.seal(prior["payload"]) and prior == cp["next_request"]
                      and prior["payload"]["state"] == "CORRECT", "P5_NATIVE_CORRECTION_REQUIRED")
    else:
        chain.require(not history and cp["next_request"] == cp["image_prompt"], "P5_NATIVE_PROMPT_DRIFT")
    replayed = chain.replay(cp["state"])
    chain.require(replayed["stage"] == "IMAGE_PROMPT" and replayed["result"] == cp["image_prompt"],
                  "P5_NATIVE_PROMPT_DRIFT")
    chain.require(EXECUTION_ID.fullmatch(readback.get("execution_id", "")) is not None
                  and type(readback.get("checkpoint_seq")) is int and readback["checkpoint_seq"] > 0,
                  "P5_NATIVE_READBACK_IDENTITY")
    return _native_handoff(replayed["result"], readback["execution_id"], readback["checkpoint_seq"],
                           len(history) + 1, prior)


def _native_handoff(sealed, context_id, sequence, attempt, prior, *, chat_only=False,
                    render_correction=False):
    """Shared pure handoff; a chat context is not an admitted database execution."""
    from saly_creative_cognition_v44 import MAX_ATTEMPTS
    chain.require(sealed == chain.seal(sealed["payload"]), "P5_NATIVE_PROMPT_SEAL")
    chain.require(type(attempt) is int and 1 <= attempt <= MAX_ATTEMPTS
                  and (prior is None) == (attempt == 1), "P5_NATIVE_IMAGE_BUDGET_EXHAUSTED")
    p = sealed["payload"]
    logo = p["logo_attachment"]
    chain.require(p["target"] == "GPT_NATIVE_IMAGE_GENERATOR" and
                  p["render_executed"] is False and p["effect_authority"] is False,
                  "P5_NATIVE_TARGET_INVALID")
    chain.require(isinstance(logo, dict) and logo.get("approval_status") == "APPROVED"
                  and re.fullmatch(r"[0-9a-f]{64}", logo.get("sha256", "")) is not None,
                  "P5_NATIVE_LOGO_LOCATOR_INVALID")
    # Preserve the canonical plan; only the native render handoff is derived.
    if render_correction:
        chain.require(chat_only and prior is not None, "P5_CHAT_RENDER_CORRECTION_CONTEXT")
        sealed = chat_render_correction_prompt(sealed, prior)
        p = sealed["payload"]
    payload = {"schema": "SALY_P5_NATIVE_IMAGE_HANDOFF_V1",
               "execution_id": context_id, "checkpoint_seq": sequence,
               "consumer": "CURRENT_ACTIVE_NATIVE_CHAT", "target": p["target"],
               "image_attempt": attempt, "max_image_attempts": MAX_ATTEMPTS,
                       "previous_qa_sha256": prior["sha256"] if prior else None,
                       "previous_qa_receipt": prior,
                       "image_prompt": sealed, "prompt_text_sha256": hashlib.sha256(p["prompt"].encode("utf-8")).hexdigest(),
                       "logo_attachment": deepcopy(logo), "dimensions": [1080, 1350],
                       "next_action": "VERIFY_LOGO_BYTES_AND_CONSUME_EXACT_PROMPT",
                       "dispatch_attested": False, "render_executed": False, "effect_authority": False}
    if chat_only:
        payload["context_scope"] = "CHAT_ONLY_NON_EFFECT"
    return chain.seal(payload)


def native_logo_preflight(handoff, logo_bytes):
    """Verify actual PNG bytes against the pinned reference; do not claim attachment."""
    p = handoff["payload"]
    chain.require(handoff == chain.seal(p) and p["schema"] == "SALY_P5_NATIVE_IMAGE_HANDOFF_V1",
                  "P5_NATIVE_HANDOFF_DRIFT")
    chain.require(isinstance(logo_bytes, bytes) and logo_bytes.startswith(b"\x89PNG\r\n\x1a\n"),
                  "P5_NATIVE_LOGO_PNG_REQUIRED")
    digest = hashlib.sha256(logo_bytes).hexdigest()
    chain.require(digest == p["logo_attachment"]["sha256"], "P5_NATIVE_LOGO_DIGEST_MISMATCH")
    return chain.seal({"schema": "SALY_P5_NATIVE_LOGO_PREFLIGHT_V1", "handoff_sha256": handoff["sha256"],
                       "logo_sha256": digest, "size_bytes": len(logo_bytes),
                       "asset_verified": True, "attachment_attested": False,
                       "dispatch_attested": False, "effect_authority": False})


def _qa_questions(situations):
    from saly_creative_cognition_v44 import QUESTIONS
    if not situations:
        return deepcopy(QUESTIONS)
    from saly_creative_situations_v1 import IMAGE_QA_EXTRA
    return {**deepcopy(QUESTIONS), **IMAGE_QA_EXTRA}


def native_image_qa_request(handoff, logo_bytes, image_bytes, situations=False):
    """Prepare the existing judge's criteria for actual bytes, not a renderer receipt."""
    from saly_creative_cognition_v44 import native_image_normalize, QUESTIONS
    logo_receipt = native_logo_preflight(handoff, logo_bytes)
    p = handoff["payload"]
    chain.require(p["image_prompt"] == chain.seal(p["image_prompt"]["payload"]),
                  "P5_NATIVE_PROMPT_SEAL")
    chain.require(isinstance(image_bytes, bytes) and 0 < len(image_bytes) <= 25 * 1024 * 1024,
                  "P5_NATIVE_IMAGE_BYTES_REQUIRED")
    try:
        final_bytes, normalization = native_image_normalize(image_bytes, p["dimensions"])
    except (OSError, ValueError, SyntaxError) as exc:
        if str(exc) in ("COGNITION_NATIVE_NORMALIZER_UNAVAILABLE", "COGNITION_NATIVE_NORMALIZER_VERSION"):
            raise
        raise ValueError("P5_NATIVE_IMAGE_PNG_INVALID") from exc
    dimensions = normalization["final_dimensions"]
    image_sha = normalization["final_sha256"]
    source_sha = normalization["source_sha256"]
    chain.require(logo_receipt["payload"]["logo_sha256"] not in (image_sha, source_sha), "P5_NATIVE_IMAGE_IS_LOGO")
    prompt = p["image_prompt"]["payload"]
    import saly_p5_image_check_v1 as image_check
    zones = prompt.get("planned_zones")
    tech = chain.seal({"schema": "SALY_P5_NATIVE_IMAGE_TECHNICAL_V1", "image_sha256": image_sha,
                       "size_bytes": len(final_bytes), "dimensions": dimensions,
                       "source_image_sha256": source_sha, "normalization": chain.seal(normalization),
                       "dimensions_match": dimensions == p["dimensions"],
                       "logo_preflight_sha256": logo_receipt["sha256"],
                       "dispatch_attested": False, "pixel_logo_fidelity_attested": False,
                       "ocr_executed": False, "effect_authority": False})
    return chain.seal({"schema": "SALY_P5_NATIVE_IMAGE_QA_REQUEST_V1",
                       "role": "NATIVE_VISUAL_JUDGE", "handoff_sha256": handoff["sha256"],
                       "execution_id": p["execution_id"], "checkpoint_seq": p["checkpoint_seq"],
                       "image_sha256": image_sha, "technical": tech,
                       "image_prompt": deepcopy(p["image_prompt"]),
                       "references": [{"sha256": p["logo_attachment"]["sha256"], "kind": "OFFICIAL_LOGO"}],
                       "questions": _qa_questions(situations), "expected_texts": deepcopy(prompt["texts"]),
                       "instruction": "Inspecciona el PNG final vinculado por image_sha256 y el logo de referencia. Evalúa los criterios existentes; "
                                      "transcribe los textos visibles y registra cualquier literal extra o ausente. "
                                      "No afirmes que el generador recibió el prompt exacto o el logo solo por la imagen. "
                                      "Si no puedes inspeccionar un criterio, usa UNVERIFIED. No autorices publicación." +
                                      (" Comprueba en el PNG la lectura inicial, el significado conjunto de texto e imagen, foco competidor, apariencia de diapositiva, contraste de cruces y condiciones a ancho móvil. Evalúa en los criterios HIERARCHY, COMPOSITION, LEGIBILITY, USABILITY y OPTIMIZATION; no simules mediciones con personas. El historial de familias es solamente declarado." if "composition_check" in prompt else "") +
                                      (image_check.INSTRUCTION if zones else ""),
                       **({"planned_zones": deepcopy(zones), "reading_order": deepcopy(prompt["reading_order"])} if zones else {}),
                       "response_fields": ["schema", "request_sha256", "image_sha256", "criteria",
                                           "observed_texts", "unexpected_texts", *(image_check.FIELDS if zones else ())],
                       "effect_authority": False})


def native_image_qa_accept(handoff, logo_bytes, image_bytes, request, response, situations=False):
    """Recompute byte evidence, reuse the visual judge validator; never certify dispatch."""
    from saly_creative_cognition_v44 import validate_visual_findings, exact
    chain.require(request == native_image_qa_request(handoff, logo_bytes, image_bytes, situations),
                  "P5_NATIVE_QA_REQUEST_DRIFT")
    p = request["payload"]
    exact(response, p["response_fields"], "P5_NATIVE_QA_RESPONSE_FIELDS")
    chain.require(response["schema"] == "SALY_P5_NATIVE_IMAGE_QA_RESPONSE_V1"
                  and response["request_sha256"] == request["sha256"]
                  and response["image_sha256"] == p["image_sha256"], "P5_NATIVE_QA_BINDING")
    defects = validate_visual_findings(response["criteria"], p["image_sha256"],
                                      p["technical"]["sha256"], p["references"], p["questions"])
    for key in ("observed_texts", "unexpected_texts"):
        chain.require(isinstance(response[key], list) and all(isinstance(x, str) and x.strip()
                      for x in response[key]), "P5_NATIVE_QA_TEXT_FIELDS")
    if sorted(response["observed_texts"]) != sorted(p["expected_texts"]) or response["unexpected_texts"]:
        defects.append("COPY_LITERAL_MISMATCH")
    if not p["technical"]["payload"]["dimensions_match"]:
        defects.append("IMAGE_DIMENSIONS_MISMATCH")
    plan_check = None
    if "planned_zones" in p:
        import saly_p5_image_check_v1 as image_check
        from saly_creative_cognition_v44 import native_image_normalize
        image_check.check_fields(response, p["planned_zones"], p["technical"]["payload"]["dimensions"])
        plan_check = image_check.compare(p["planned_zones"], p["reading_order"], response,
                                         native_image_normalize(image_bytes, handoff["payload"]["dimensions"])[0])
        defects += [f["code"] for f in plan_check]
    return chain.seal({"schema": "SALY_P5_NATIVE_IMAGE_QA_RECEIPT_V1",
                       "state": "CORRECT" if defects else "REVIEW_ACCEPTED_CANDIDATE",
                       "execution_id": p["execution_id"], "checkpoint_seq": p["checkpoint_seq"],
                       "handoff_sha256": p["handoff_sha256"], "request_sha256": request["sha256"],
                       "image_sha256": p["image_sha256"], "technical": deepcopy(p["technical"]),
                       "review": deepcopy(response), "unresolved": sorted(set(defects)),
                       **({"plan_check": plan_check} if plan_check is not None else {}),
                       "next_action": "CORRECT_IMAGE" if defects else "VERIFY_NATIVE_DISPATCH_AND_PERSISTENCE",
                       "dispatch_attested": False, "independent_judge_attested": False,
                       "operation_closed": False, "effect_authority": False})


def record_native_image_qa(execution_id, logo_bytes, image_bytes, request, response, call):
    """Candidate checkpoint write after byte-based QA. No new Issue or closure."""
    current, fault = read_state(execution_id, call)
    if fault:
        return _blocked("SALY_P5_NATIVE_QA", "P5_NATIVE_STATE_NOT_READ"), 1
    try:
        handoff = native_image_request(current)
        receipt = native_image_qa_accept(handoff, logo_bytes, image_bytes, request, response)
    except (ValueError, KeyError, TypeError, IndexError, AttributeError) as exc:
        return _blocked("SALY_P5_NATIVE_QA", str(exc)), 1
    old_cp = current["checkpoint_payload"]
    history = old_cp.get("image_qa_history", [])
    hashes = {receipt["payload"]["image_sha256"], receipt["payload"]["technical"]["payload"]["source_image_sha256"]}
    if any(hashes.intersection({row["qa_receipt"]["payload"]["image_sha256"],
               row["qa_receipt"]["payload"]["technical"]["payload"].get("source_image_sha256")}) for row in history):
        return _blocked("SALY_P5_NATIVE_QA", "P5_NATIVE_IMAGE_DUPLICATE"), 1
    exhausted = (receipt["payload"]["state"] == "CORRECT"
                 and handoff["payload"]["image_attempt"] == handoff["payload"]["max_image_attempts"])
    pending = (None if exhausted else "IMAGE_CORRECTION_REQUIRED") if receipt["payload"]["state"] == "CORRECT" else "EVIDENCE_READBACK"
    expected_status = "BLOCKED" if exhausted else "IN_PROGRESS"
    evidence = {"handoff": handoff, "qa_request": request, "qa_receipt": receipt}
    code, reply = call({"action": STEP_ACTION, "request": {
        "execution_id": execution_id, "expected_checkpoint_seq": current["checkpoint_seq"],
        "stage": old_cp["next_stage"], "attempt": None, "outcome": "ACCEPTED",
        "response": evidence, "error_code": None,
        "next": {"stage": pending, "request": receipt}}})
    if not _ok(code, reply):
        return _blocked("SALY_P5_NATIVE_QA", "P5_NATIVE_QA_RECORD_NOT_CONFIRMED", reply=reply), 1
    after, fault = read_state(execution_id, call)
    if fault:
        return {"phase": "SALY_P5_NATIVE_QA", "status": "READBACK_MISMATCH", "write_performed": True}, 1
    cp = after["checkpoint_payload"]
    consistent = (after["status"] == expected_status and after["checkpoint_seq"] == current["checkpoint_seq"] + 1
                  and cp["state"] == current["checkpoint_payload"]["state"]
                  and cp["image_prompt"] == current["checkpoint_payload"]["image_prompt"]
                  and cp["image_qa"] == evidence and cp["image_qa_history"] == history + [evidence]
                  and cp["next_stage"] == pending and cp["next_request"] == (None if exhausted else receipt)
                  and (not exhausted or cp.get("terminal_reason") == "P5_NATIVE_IMAGE_BUDGET_EXHAUSTED"))
    return {"phase": "SALY_P5_NATIVE_QA", "status": "RECORDED" if consistent else "READBACK_MISMATCH",
            "execution_id": execution_id, "checkpoint_seq": after["checkpoint_seq"],
            "next_stage": cp["next_stage"], "image_sha256": receipt["payload"]["image_sha256"],
            "qa_sha256": receipt["sha256"], "run_status": after["status"],
            "operation_closed": False, "write_performed": True}, 0 if consistent else 1


def run_native_chat(text, *, call, consume_stage, generate_image, judge_image, logo_bytes):
    """One owner request, one execution, direct callbacks in the active chat.

    The host must bind an authorized direct carrier and real native consumers;
    this candidate does not supply authentication or attest provider dispatch.
    No GitHub Issue, local CLI or profile-runner fallback is permitted.
    """
    if not all(callable(x) for x in (call, consume_stage, generate_image, judge_image)):
        return _blocked("SALY_P5_NATIVE_CHAT", "SALY_P5_DIRECT_CARRIER_OR_CONSUMER_UNAVAILABLE"), 1
    receipt, rc = begin(text, call, recovery=True)
    if rc != 0:
        return receipt, rc
    xid = receipt["execution_id"]
    # Bound the orchestration independently of the persisted judge budgets.
    for _ in range(40):
        current, fault = read_state(xid, call)
        if fault:
            return _blocked("SALY_P5_NATIVE_CHAT", "SALY_P5_DIRECT_READBACK_FAILED", execution_id=xid), 1
        cp = current["checkpoint_payload"]
        stage = cp["next_stage"]
        if current["status"] == "BLOCKED":
            return {"phase":"SALY_P5_NATIVE_CHAT","status":"BLOCKED","execution_id":xid,
                    "checkpoint_seq":current["checkpoint_seq"],"terminal_result":cp.get("terminal_result"),
                    "terminal_reason":cp.get("terminal_reason"),"operation_closed":False}, 1
        if current["status"] != "IN_PROGRESS" or cp["state"]["schema"] != chain.RECOVERY_STATE:
            return _blocked("SALY_P5_NATIVE_CHAT","SALY_P5_DIRECT_STATE_INVALID",execution_id=xid), 1
        if stage == "EVIDENCE_READBACK":
            return {"phase":"SALY_P5_NATIVE_CHAT","status":"EVIDENCE_READBACK_REQUIRED",
                    "execution_id":xid,"checkpoint_seq":current["checkpoint_seq"],
                    "image_qa":cp["image_qa"],"operation_closed":False}, 0
        try:
            if stage in STAGES:
                pending = chain.replay(cp["state"])
                chain.require(pending["stage"] == stage and pending["request"] == cp["next_request"],
                              "SALY_P5_DIRECT_STAGE_DRIFT")
                response = consume_stage(deepcopy(pending))
                receipt, rc = step({"execution_id":xid,"stage":stage,"response":response},call)
            elif stage in ("IMAGE_GENERATION","IMAGE_CORRECTION_REQUIRED"):
                handoff = native_image_request(current)
                native_logo_preflight(handoff, logo_bytes)
                image_bytes = generate_image(deepcopy(handoff), logo_bytes)
                qa = native_image_qa_request(handoff, logo_bytes, image_bytes)
                from saly_creative_cognition_v44 import native_image_normalize
                final_bytes, normalization = native_image_normalize(image_bytes, handoff["payload"]["dimensions"])
                chain.require(qa["payload"]["technical"]["payload"]["normalization"] == chain.seal(normalization),
                              "P5_NATIVE_NORMALIZATION_DRIFT")
                response = judge_image(deepcopy(qa), final_bytes, logo_bytes)
                receipt, rc = record_native_image_qa(xid,logo_bytes,image_bytes,qa,response,call)
            else:
                return _blocked("SALY_P5_NATIVE_CHAT","SALY_P5_DIRECT_STAGE_UNSUPPORTED",execution_id=xid), 1
        except (ValueError, KeyError, TypeError, IndexError, AttributeError) as exc:
            return _blocked("SALY_P5_NATIVE_CHAT",str(exc),execution_id=xid), 1
        if rc != 0:
            return receipt, rc
    return _blocked("SALY_P5_NATIVE_CHAT","SALY_P5_DIRECT_ORCHESTRATION_LIMIT",execution_id=xid), 1


# Native chat composition is a separate, non-effect session. The host supplies
# native role/image consumers; this code never calls an external model API,
# performs a database admission, or claims a provider or delivery receipt.
STAGE_RETRY_LIMIT = 2  # situations route: same-stage retries with the control's cause

NATIVE_CHAT_ROLES = {
    "SITUATION": "NATIVE_GPT_CREATIVE_STRATEGIST",
    "IDEA": "NATIVE_GPT_CREATIVE_STRATEGIST",
    "COPY": "NATIVE_GPT_COPYWRITER",
    "LANGUAGE_REVIEW": "NATIVE_GPT_UX_WRITER",
    "STRATEGY": "NATIVE_GPT_CREATIVE_STRATEGIST",
    "ART_EXPLORATION_V3": "NATIVE_GPT_ART_DIRECTOR",
    "ART_SELECTION_V3": "NATIVE_GPT_ART_DIRECTOR",
    "LAYOUT_STUDY": "NATIVE_GPT_ART_DIRECTOR",
    "ART_BLUEPRINT": "NATIVE_GPT_ART_DIRECTOR",
    "COLD_READ": "NATIVE_GPT_COLD_READER",
    "SPECIALIZED_REVIEW": "NATIVE_GPT_VISUAL_JUDGE",
}


# Candidate chat-only learning. The canonical request, literal copy and DS hash
# remain unchanged; the native role receives a sealed complementary context.
CHAT_COGNITIVE_GUIDANCE = {
    "SITUATION": "Elige la situación del banco que mejor sirve al pedido; nombra el momento concreto, lo que la persona hace hoy y lo que siente, sin metáforas.",
    "IDEA": IDEA_GUIDANCE,
    "COPY": "Evalúa distribución semántica y contribución por rol frente a retirar o integrar el apoyo. Menos texto es mejor: quita todo lo que no sea oferta, acción o condición. No suprimas elegibilidad, disponibilidad ni información material.",
    "LANGUAGE_REVIEW": "Compara cada bloque con su función, redundancia y secuencia. Distingue longitud verbal de densidad visual aún no observable. Como prueba negativa, titular, complemento y condición pueden aportar información distinta aunque sumen varias líneas. Aun así, señala lo que se puede quitar y no certifiques la maqueta.",
    "STRATEGY": "Compara la primera lectura esperada, significado conjunto de mensaje e imagen y objeción del público; define qué aporta la escena más allá de decorar.",
    "ART_EXPLORATION_V3": "Contrasta las alternativas por distribución de masa, foco, relación texto-imagen y narrativa, no solo por familia nominal. No repitas una estructura por inercia ni conviertas una composición distinta en obligación.",
    "ART_SELECTION_V3": "Justifica la selección frente a la alternativa descartada en esos mismos ejes. Declara límites de historial; una estructura sin tarjetas no demuestra creatividad.",
    "LAYOUT_STUDY": "Compón desde la escena, no desde un esquema conocido. Imagina la foto y pregúntate dónde caería el ojo sin textos; luego decide qué hacen los textos con esa mirada: la esperan, la guían o la contradicen a propósito. Prueba tamaños, recortes y vacíos distintos antes de escribir las cajas.",
    "ART_BLUEPRINT": "Compara escala relativa de titular, apoyo, CTA, firma, condición, foto y acentos; explica si el espacio negativo y la forma de marca sirven al concepto. Separa densidad verbal, visual y cromática. Los colores se seleccionan por función en el DS anclado: lima adicional preferente cuando aporta, no obligatorio ni reemplazo de verde oficial; secundarios según servicio. No impongas cuotas. Prueba negativa: una foto continua con logo, columna de texto, CTA y curva puede seguir pareciendo una diapositiva si los pesos compiten.",
    "COLD_READ": COLD_READ_GUIDANCE,
    "SPECIALIZED_REVIEW": "Contrasta el plano contra la intención seleccionada y una alternativa viable. Evalúa primera lectura, contribución de cada bloque, masa de texto, foto, logo, CTA, condición, vacío y gestos de marca como conjunto. No apruebes slide_pattern por ausencia de cajas; no apruebes focal_competition por tamaño tipográfico aislado; ante una debilidad material usa ADJUST y señala capas y acción. Evalúa lectura móvil como previsión, no medición humana. No penalices cantidad de colores. La carga de texto sí cuenta: cita las medidas. Usa roles cromáticos del DS, sin exigir lima ni secundarios."
}

TRANSPORT_MIN_CHARS = 1000


def compact_transport(packet):
    """Copy of a consumer packet where a large block that repeats is replaced by a pointer to its first copy.

    Only what travels to the model shrinks. The sealed request, its hash and every control keep the full
    content: the answer is still checked against the canonical request.
    """
    out = deepcopy(packet)
    first, replaced = {}, []

    def walk(node, path):
        for key, value in (node.items() if isinstance(node, dict) else enumerate(node)):
            if not isinstance(value, (dict, list, str)):
                continue
            text = json.dumps(value, ensure_ascii=False, sort_keys=True)
            if len(text) < TRANSPORT_MIN_CHARS:
                continue
            here = f"{path}/{key}"
            if text in first:
                node[key] = {"same_as": first[text]}
                replaced.append({"path": here, "same_as": first[text], "chars": len(text)})
                continue
            first[text] = here
            if not isinstance(value, str):
                walk(value, here)
    walk(out["request"]["payload"], "")
    if replaced:
        out["transport"] = {"schema": "SALY_P5_COMPACT_TRANSPORT_V1",
                            "note": "same_as indica que ese bloque es idéntico al de la ruta citada de esta misma solicitud.",
                            "replaced": replaced, "saved_chars": sum(r["chars"] for r in replaced)}
    return out


def expand_transport(packet):
    """Inverse of compact_transport: the packet with every pointer filled again."""
    out = deepcopy(packet)
    for row in (out.pop("transport", None) or {}).get("replaced", []):
        def at(path):
            node, keys = out["request"]["payload"], path.strip("/").split("/")
            for key in keys[:-1]:
                node = node[int(key) if isinstance(node, list) else key]
            return node, int(keys[-1]) if isinstance(node, list) else keys[-1]
        source, key = at(row["same_as"])
        target, last = at(row["path"])
        target[last] = deepcopy(source[key])
    return out


def chat_cognitive_context(pending, previous_qa=None):
    """Sealed additive instruction, not a new role or altered canonical packet."""
    stage = pending["stage"]
    chain.require(stage in CHAT_COGNITIVE_GUIDANCE, "P5_CHAT_COGNITIVE_STAGE")
    return chain.seal({"schema":"SALY_P5_CHAT_COGNITIVE_CONTEXT_V1",
        "stage":stage,"request_sha256":pending["request"]["sha256"],
        "instruction":CHAT_COGNITIVE_GUIDANCE[stage],
        "previous_image_qa":deepcopy(previous_qa) if stage in
        ("ART_EXPLORATION_V3","ART_SELECTION_V3","LAYOUT_STUDY","ART_BLUEPRINT","SPECIALIZED_REVIEW") else None,
        "effect_authority":False})


def chat_image_recovery_route(receipt):
    """Use the actual validated findings, never a score or a layout/color quota."""
    p = receipt["payload"]
    chain.require(receipt == chain.seal(p) and p["state"] == "CORRECT", "P5_CHAT_RECOVERY_RECEIPT")
    findings = [v for v in p["review"]["criteria"].values() if v["status"] != "PASS"]
    if any(v["cause"] == "DESIGN" and v["status"] == "DEFECT" for v in findings):
        return "RETURN_TO_ART_DIRECTION"
    if any(v["status"] == "UNVERIFIED" or v["cause"] in ("UNKNOWN","CONTRACT","REFERENCE")
           for v in findings):
        return "DIAGNOSIS_REQUIRED"
    return "CORRECT_RENDER"


MEASURED_FIRST = ("MISSING", "NO_TEXT_THERE", "CONTRAST", "PLACEMENT", "FIRST_READ")


def attempt_progress(before, after):
    """What the new attempt fixed and what it broke, so a correction is judged by its effect."""
    old, new = set(before["payload"]["unresolved"]), set(after["payload"]["unresolved"])
    return {"fixed": sorted(old - new), "still_open": sorted(old & new), "new": sorted(new - old)}


def chat_render_correction_prompt(base_prompt, receipt):
    """Materialize the existing QA actions for this render, not new creative rules."""
    chain.require(base_prompt == chain.seal(base_prompt["payload"]), "P5_NATIVE_PROMPT_SEAL")
    chain.require(chat_image_recovery_route(receipt) == "CORRECT_RENDER",
                  "P5_CHAT_RENDER_CORRECTION_CONTEXT")
    qa = receipt["payload"]
    review = qa["review"]
    # Use the findings already validated by native_image_qa_accept; no new criteria.
    actions = []
    for key, finding in sorted(review["criteria"].items()):
        if finding["status"] != "PASS":
            actions.append(f'- {key} | Zona: {finding["region"]}. Hallazgo: {finding["observation"]} '
                           f'Acción de mejora: {finding["correction"]}')
    if "COPY_LITERAL_MISMATCH" in qa["unresolved"]:
        actions.append("- Ajustar la transcripción al copy literal ya aprobado en el plano; "
                       "retirar los textos extra observados. Textos esperados: "
                       + json.dumps(base_prompt["payload"]["texts"], ensure_ascii=False)
                       + ". Textos observados: " + json.dumps(review["observed_texts"], ensure_ascii=False)
                       + ". Textos extra: " + json.dumps(review["unexpected_texts"], ensure_ascii=False))
    if "IMAGE_DIMENSIONS_MISMATCH" in qa["unresolved"]:
        actions.append("- Ajustar el formato a las dimensiones ya indicadas en el plano.")
    # Measured on the pixels or on the plan: these go first, the gravest on top.
    measured = sorted(qa.get("plan_check") or [], key=lambda f: MEASURED_FIRST.index(f["code"].split(":")[0]))
    actions[:0] = [f'- {f["finding"]} Acción de mejora: {f["action"]}' for f in measured]
    chain.require(bool(actions), "P5_CHAT_RENDER_CORRECTION_CONTEXT")
    if "plan_check" in qa and len(actions) > 1:
        actions = ["Cambio principal de este intento, el que decide si la pieza sirve:", actions[0],
                   "Solo si no altera lo anterior ni lo que ya estaba bien:", *actions[1:]]
    payload = deepcopy(base_prompt["payload"])
    payload["prompt"] += (
        "\n\nRecuperación del render anterior (hallazgos de esta pieza, no reglas nuevas de marca)."
        "\nConserva el concepto, copy, identidad y plano aceptados. Ejecuta estas acciones sobre "
        "las zonas indicadas, dando prioridad al tratamiento específico aprobado frente a indicaciones "
        "generales de estilo. Mantén las partes que ya funcionan. No imprimas este bloque en la pieza.\n"
        + "\n".join(actions)
    )
    return chain.seal(payload)


def best_image_attempt(history, attempts_bytes):
    """At the image limit, hand back the attempt with the fewest open findings; never as accepted."""
    chain.require(len(history) == len(attempts_bytes) and history, "P5_BEST_ATTEMPT_HISTORY")
    def open_findings(row):
        criteria = row["qa_receipt"]["payload"]["review"]["criteria"]
        return sorted(k for k, v in criteria.items() if v["status"] != "PASS")
    def measured(row):
        return row["qa_receipt"]["payload"].get("plan_check") or []
    scored = [(len(open_findings(row)) + len(measured(row)), i) for i, row in enumerate(history)]
    _, best = min(scored)
    row = history[best]
    criteria = row["qa_receipt"]["payload"]["review"]["criteria"]
    return {"status": "NOT_ACCEPTED_BEST_OF_LIMIT", "attempt": best + 1, "attempts": len(history),
            "qa_sha256": row["qa_receipt"]["sha256"],
            "final_image_sha256": hashlib.sha256(attempts_bytes[best]).hexdigest(),
            "final_image_bytes": attempts_bytes[best],
            "open_findings": {k: {"status": criteria[k]["status"], "region": criteria[k]["region"],
                                  "observation": criteria[k]["observation"], "correction": criteria[k]["correction"]}
                              for k in open_findings(row)},
            **({"measured_findings": deepcopy(measured(row))} if measured(row) else {}),
            "accepted": False, "effect_authority": False}


def chat_return_to_art(state, receipt):
    """Reopen only art: preserve approved copy, strategy, sources and session budget."""
    chain.require(state["schema"] in chain.COMPOSITION_STATES and
        chain.replay(state)["stage"] == "IMAGE_PROMPT" and
        chat_image_recovery_route(receipt) == "RETURN_TO_ART_DIRECTION", "P5_CHAT_ART_RETURN_REQUIRED")
    trial=deepcopy(state)
    for key in ("exploration_response","selection_response"):
        trial["answers"].pop(key)
    trial["answers"].pop("layout_response", None)  # it was composed for the scene that is being replaced
    trial["attempts"]=[]
    chain.require(chain.replay(trial)["stage"] == "ART_EXPLORATION_V3", "P5_CHAT_ART_RETURN_DRIFT")
    return trial


def prepare_chat_delivery(session_id, state, trace, history, source_bytes, final_bytes):
    """Bind the deliverable to the accepted session and actual bytes, without storage.
    
    This is an in-session handoff, not a host delivery acknowledgment.
    """
    from saly_creative_cognition_v44 import native_png_dimensions, MAX_ATTEMPTS
    chain.require(isinstance(session_id,str) and re.fullmatch(r"CHAT-SALY-P5-[0-9a-f]{32}",session_id) is not None,
                  "P5_CHAT_DELIVERY_SESSION_INVALID")
    chain.require(isinstance(history,list) and 1 <= len(history) <= MAX_ATTEMPTS,
                  "P5_CHAT_DELIVERY_HISTORY_INVALID")
    replayed = chain.replay(state)
    chain.require(replayed["stage"] == "IMAGE_PROMPT", "P5_CHAT_DELIVERY_PROMPT_REQUIRED")
    prompt = replayed["result"]
    previous = None
    previous_prompt = None
    enhanced_history = any("creative_state" in row for row in history)
    chain.require(not enhanced_history or all("creative_state" in row for row in history),
                  "P5_CHAT_DELIVERY_INCOMPLETE_CREATIVE_HISTORY")
    for i, row in enumerate(history, 1):
        h, q, r = (row[k] for k in ("handoff","qa_request","qa_receipt"))
        chain.require(all(x == chain.seal(x["payload"]) for x in (h,q,r)),
                      "P5_CHAT_DELIVERY_SEAL_DRIFT")
        hp, qp, rp = h["payload"],q["payload"],r["payload"]
        pinned_prompt = prompt
        render_correction = False
        if "creative_state" in row:
            pinned = row["creative_state"]
            checked = chain.replay(pinned)
            chain.require(checked["stage"] == "IMAGE_PROMPT" and pinned["schema"] == state["schema"] and pinned["schema"] in chain.COMPOSITION_STATES
                          and all(pinned.get(k) == state.get(k) for k in ("request","sources","prior_families","copy_history","copy_correction","client_code","piece_kind","moment","prior_layouts","situation_response","idea_first","idea_response","cold_read"))
                          and pinned.get("situation_bank_sha256") == state.get("situation_bank_sha256")
                          and all(pinned["answers"][k] == state["answers"][k] for k in chain.ANSWER_KEYS[:3]),
                          "P5_CHAT_DELIVERY_CREATIVE_STATE_DRIFT")
            pinned_prompt = checked["result"]
            chain.require(i != len(history) or pinned == state, "P5_CHAT_DELIVERY_FINAL_PLAN_DRIFT")
            if previous is not None:
                route = chat_image_recovery_route(previous)
                if route == "RETURN_TO_ART_DIRECTION":
                    chain.require(pinned_prompt["payload"]["prompt"] != previous_prompt["payload"]["prompt"],
                                  "P5_CHAT_DELIVERY_RECOVERY_ROUTE_DRIFT")
                else:
                    chain.require(route == "CORRECT_RENDER" and pinned_prompt == previous_prompt,
                                  "P5_CHAT_DELIVERY_RECOVERY_ROUTE_DRIFT")
                    render_correction = True
        render_prompt = chat_render_correction_prompt(pinned_prompt, previous) if render_correction else pinned_prompt
        chain.require(hp["context_scope"] == "CHAT_ONLY_NON_EFFECT" and hp["execution_id"] == session_id
                      and hp["image_attempt"] == i and hp["image_prompt"] == render_prompt
                      and hp["prompt_text_sha256"] == hashlib.sha256(render_prompt["payload"]["prompt"].encode("utf-8")).hexdigest()
                      and qp["image_prompt"] == render_prompt
                      and hp["previous_qa_receipt"] == previous
                      and hp["previous_qa_sha256"] == (previous["sha256"] if previous else None)
                      and qp["handoff_sha256"] == h["sha256"]
                      and rp["handoff_sha256"] == h["sha256"]
                      and rp["request_sha256"] == q["sha256"]
                      and qp["execution_id"] == rp["execution_id"] == session_id
                      and qp["technical"] == rp["technical"]
                      and qp["image_sha256"] == rp["image_sha256"]
                      and rp["state"] == ("REVIEW_ACCEPTED_CANDIDATE" if i == len(history) else "CORRECT")
                      and rp["dispatch_attested"] is False and rp["operation_closed"] is False
                      and rp["effect_authority"] is False,
                      "P5_CHAT_DELIVERY_HISTORY_DRIFT")
        previous = r
        previous_prompt = pinned_prompt
    qa = previous
    technical = qa["payload"]["technical"]
    chain.require(technical == chain.seal(technical["payload"]), "P5_CHAT_DELIVERY_TECHNICAL_DRIFT")
    tech = technical["payload"]
    normalization = tech["normalization"]
    chain.require(normalization == chain.seal(normalization["payload"]), "P5_CHAT_DELIVERY_NORMALIZATION_DRIFT")
    norm = normalization["payload"]
    chain.require(isinstance(source_bytes,bytes) and isinstance(final_bytes,bytes)
                  and qa["payload"]["unresolved"] == [] and tech["dimensions_match"] is True
                  and native_png_dimensions(source_bytes) == norm["source_dimensions"]
                  and native_png_dimensions(final_bytes) == norm["final_dimensions"] == [1080,1350]
                  and hashlib.sha256(source_bytes).hexdigest() == tech["source_image_sha256"] == norm["source_sha256"]
                  and hashlib.sha256(final_bytes).hexdigest() == tech["image_sha256"] == norm["final_sha256"]
                  == qa["payload"]["image_sha256"]
                  and len(source_bytes) == norm["source_size_bytes"]
                  and len(final_bytes) == norm["final_size_bytes"] == tech["size_bytes"],
                  "P5_CHAT_DELIVERY_BYTES_DRIFT")
    return chain.seal({"schema":"SALY_P5_CHAT_DELIVERY_V1","scope":"CHAT_ONLY_NON_EFFECT",
                       "session_id":session_id,"status":"READY_FOR_CHAT_DELIVERY",
                       "request_text_sha256":hashlib.sha256(state["request"].encode("utf-8")).hexdigest(),
                       "prompt_sha256":prompt["sha256"],"render_prompt_sha256":render_prompt["sha256"],
                       "qa_sha256":qa["sha256"],
                       "trace_sha256":chain.seal(trace)["sha256"],
                       "attempts":len(history),"source_sha256":norm["source_sha256"],
                       "final_sha256":norm["final_sha256"],"dimensions":norm["final_dimensions"],
                       "png_bytes":len(final_bytes),"normalization":normalization,
                       "dispatch_attested":False,"delivery_attested":False,
                       "independent_judge_attested":False,"storage_written":False,
                       "operation_closed":False,"effect_authority":False})


def run_native_chat_session(text, *, consume_stage, generate_image=None,
                            judge_image=None, logo_bytes=None, stop_before_image=False, flexible_copy=None, prior_families=None,
                            situations=False, official=True, client_code=None, piece_kind=None, moment=None, prior_layouts=None):
    """Compose in the owning chat using the canonical chain, without a DB carrier.

    The returned bytes are for the host to deliver; READY_FOR_CHAT_DELIVERY
    is not proof of a user-visible message or a governed operation closure.
    Callbacks in tests are doubles, never evidence of actual native dispatch.
    New candidate sessions default to V4 (empty declared history); explicit
    flexible_copy=False selects the historic V2 recovery for regression/replay.
    flexible_copy=True selects V3 when no family history was provided.
    A composition session (V4 family history) reads the official Supabase sources by default
    (V5: profile, identity, logo and, with client_code, the client company); official=False
    keeps V4 for regression/replay. piece_kind (PIEZA_DE_PRECIO, CONCEPTO_MAS_BARATOS) and moment
    (saly.campaign_moments code) bring the owner's commercial decisions that apply to the piece.
    """
    import uuid
    from saly_creative_cognition_v44 import MAX_ATTEMPTS, native_image_normalize
    from saly_creative_situations_v1 import assumed, post_copy
    if not callable(consume_stage) or (not stop_before_image and
            not all(callable(x) for x in (generate_image, judge_image))):
        return _blocked("SALY_P5_CHAT_SESSION", "P5_CHAT_CONSUMER_UNAVAILABLE"), 1
    sid = "CHAT-SALY-P5-" + uuid.uuid4().hex
    trace, history = [], []
    state = None

    def result(status, **extra):
        return {"phase": "SALY_P5_CHAT_SESSION", "session_id": sid,
                "status": status, "scope": "CHAT_ONLY_NON_EFFECT",
                "trace": deepcopy(trace), "state": deepcopy(state),
                "image_qa_history": deepcopy(history), "dispatch_attested": False,
                "independent_judge_attested": False, "storage_written": False,
                "operation_closed": False, "effect_authority": False,
                **({"assumed": assumed(state["situation_response"])} if (state or {}).get("situation_response") else {}),
                **({"post_copy": post_copy(state["request"], state["answers"]["language_review_response"]["copy"])}
                   if (state or {}).get("situation_response") and "language_review_response" in state["answers"] else {}),
                **extra}

    def layout_record():
        """What the next piece must not repeat: the layout this one ended with."""
        if "prior_layouts" not in (state or {}):
            return {}
        from saly_p5_layout_v1 import record
        art = state["attempts"][-1]["art_response"]
        study = chain.layout_decision(state)
        row = record(study, art, state["request"])
        if state.get("idea_first"):
            copy = state["answers"]["language_review_response"]["copy"]
            territory = next(t for t in state["answers"]["exploration_response"]["territories"]
                             if t["name"] == state["answers"]["selection_response"]["selected"])
            row.update(headline=" ".join(copy[k] for k in ("headline", "emphasis") if k in copy), device=IDEA_DEVICE.match(territory["approach"])[1])
        return {"layout_record": row}

    try:
        chain.require(flexible_copy is None or type(flexible_copy) is bool, "P5_CHAT_COPY_MODE")
        if flexible_copy is None and prior_families is None:
            prior_families = []
        chain.require(type(situations) is bool, "P5_CHAT_SITUATIONS_MODE")
        chain.require(type(official) is bool and (client_code is None or (official and prior_families is not None)),
                      "P5_CHAT_OFFICIAL_MODE")
        state = chain.start(text, recovery=True, flexible_copy=bool(flexible_copy), prior_families=prior_families,
                            situations=situations, official=official and prior_families is not None,
                            client_code=client_code, piece_kind=piece_kind, moment=moment, prior_layouts=prior_layouts)
        enhanced = state["schema"] in chain.COMPOSITION_STATES
        cognitive_used = 0
        art_used = 0

        retries = {}
        rejection = None

        def plan(previous_qa=None):
            nonlocal cognitive_used, art_used, rejection
            while cognitive_used < 40:
                pending = chain.replay(state)
                stage = pending["stage"]
                if stage in ("BLOCKED", "NEEDS_ANSWER"):
                    return pending
                if stage == "IMAGE_PROMPT":
                    trace.append({"stage":stage,"role":"DETERMINISTIC_PROMPT_BUILDER",
                                  "result_sha256":pending["result"]["sha256"]})
                    return pending
                request = pending["request"]
                role = NATIVE_CHAT_ROLES.get(stage)
                chain.require(role is not None and request["payload"]["role"] == role,
                              "P5_CHAT_STAGE_ROLE_DRIFT")
                if enhanced and stage == "ART_BLUEPRINT":
                    chain.require(art_used < chain.BLUEPRINT_REVIEW_MAX_ATTEMPTS,"P5_CHAT_ART_BUDGET_EXHAUSTED")
                    art_used += 1
                cognitive_used += 1
                event = {"stage":stage,"role":role,"request_sha256":request["sha256"],
                         "state":"CONSUMER_REQUESTED"}
                trace.append(event)
                consumer_packet=compact_transport(hide_author_reasons(pending) if state.get("cold_read") else pending)
                if stage == "COLD_READ":
                    event.update(separate_context_requested=True, separate_context_attested=False)
                if "hidden_author_reasons" in consumer_packet:
                    event["hidden_author_reasons"]=list(consumer_packet["hidden_author_reasons"])
                if "transport" in consumer_packet:
                    event["transport_saved_chars"]=consumer_packet["transport"]["saved_chars"]
                if enhanced:
                    guidance=chat_cognitive_context(pending,previous_qa)
                    consumer_packet["cognitive_context"]=guidance
                    event["cognitive_context_sha256"]=guidance["sha256"]
                if situations and rejection is not None and rejection["request_sha256"] == request["sha256"]:
                    consumer_packet["previous_rejection"]=deepcopy(rejection)
                response=consume_stage(consumer_packet)
                event["response_sha256"]=chain.seal(response)["sha256"]
                try:
                    nxt=chain.answer(state,response)
                except ValueError as exc:
                    # Harness rule on the opt-in situations route: the stage that failed is asked
                    # again with the control's cause, within a fixed budget; then the session blocks.
                    if not situations:
                        raise
                    key=(stage,request["sha256"])
                    retries[key]=retries.get(key,0)+1
                    event.update(state="RESPONSE_REJECTED",cause=str(exc),retry=retries[key])
                    if retries[key] > STAGE_RETRY_LIMIT:
                        raise
                    rejection={"stage":stage,"request_sha256":request["sha256"],"cause":str(exc),
                               "retry":retries[key],"max_retries":STAGE_RETRY_LIMIT}
                    continue
                rejection=None
                event.update(state="RESPONSE_ACCEPTED",next_stage=nxt["stage"])
            raise ValueError("P5_CHAT_COGNITIVE_LIMIT")

        planned=plan()
        if planned["stage"] == "NEEDS_ANSWER":
            return result("NEEDS_ANSWER",question=planned["question"]),1
        if planned["stage"] == "BLOCKED":
            return result("BLOCKED",terminal=planned["result"]),1
        prompt=planned["result"]
        if stop_before_image:
            return result("IMAGE_PROMPT_READY", image_prompt=prompt, **layout_record()), 0

        prior = None
        attempts_bytes = []
        for attempt in range(1, MAX_ATTEMPTS + 1):
            render_correction = (enhanced and prior is not None
                                 and chat_image_recovery_route(prior) == "CORRECT_RENDER")
            handoff = _native_handoff(prompt, sid, len(trace) + 1, attempt, prior, chat_only=True,
                                      render_correction=render_correction)
            native_logo_preflight(handoff, logo_bytes)
            event = {"stage": "IMAGE_GENERATION", "role": "GPT_NATIVE_IMAGE_GENERATOR",
                     "handoff_sha256": handoff["sha256"], "attempt": attempt,
                     "prompt_text_sha256": handoff["payload"]["prompt_text_sha256"],
                     "state": "CONSUMER_REQUESTED", "dispatch_attested": False}
            trace.append(event)
            source_bytes = generate_image(deepcopy(handoff), logo_bytes)
            if isinstance(source_bytes, bytes):
                event.update(state="BYTES_RETURNED", source_sha256=hashlib.sha256(source_bytes).hexdigest())
            request = native_image_qa_request(handoff, logo_bytes, source_bytes, situations)
            final_bytes, normalization = native_image_normalize(source_bytes, handoff["payload"]["dimensions"])
            chain.require(request["payload"]["technical"]["payload"]["normalization"] == chain.seal(normalization),
                          "P5_NATIVE_NORMALIZATION_DRIFT")
            hashes = {normalization["source_sha256"], normalization["final_sha256"]}
            chain.require(not any(hashes.intersection({row["qa_receipt"]["payload"]["image_sha256"],
                          row["qa_receipt"]["payload"]["technical"]["payload"]["source_image_sha256"]})
                          for row in history), "P5_NATIVE_IMAGE_DUPLICATE")
            event.update(state="BYTES_VALIDATED", final_sha256=normalization["final_sha256"])
            qa_event = {"stage": "IMAGE_QA", "role": "NATIVE_VISUAL_JUDGE", "attempt": attempt,
                        "request_sha256": request["sha256"], "state": "CONSUMER_REQUESTED"}
            trace.append(qa_event)
            response = judge_image(deepcopy(request), final_bytes, logo_bytes)
            receipt = native_image_qa_accept(handoff, logo_bytes, source_bytes, request, response, situations)
            row={"handoff":handoff,"qa_request":request,"qa_receipt":receipt}
            if enhanced:
                row["creative_state"]=deepcopy(state)
            history.append(row)
            attempts_bytes.append(final_bytes)
            qa_event.update(qa_sha256=receipt["sha256"], state=receipt["payload"]["state"])
            if prior is not None:
                qa_event["compared_with_previous"] = attempt_progress(prior, receipt)
            if receipt["payload"]["state"] == "REVIEW_ACCEPTED_CANDIDATE":
                delivery = prepare_chat_delivery(sid, state, trace, history, source_bytes, final_bytes)
                return result("READY_FOR_CHAT_DELIVERY", image_prompt=prompt, image_qa=receipt,
                              source_image_bytes=source_bytes, final_image_bytes=final_bytes,
                              final_image_sha256=normalization["final_sha256"],
                              delivery_receipt=delivery, delivery_attested=False), 0
            prior = receipt
            if enhanced and attempt < MAX_ATTEMPTS:
                route=chat_image_recovery_route(receipt)
                qa_event["recovery_route"]=route
                if route == "DIAGNOSIS_REQUIRED":
                    return result("BLOCKED",code="P5_CHAT_RECOVERY_DIAGNOSIS_REQUIRED"),1
                if route == "RETURN_TO_ART_DIRECTION":
                    chain.require(art_used < chain.BLUEPRINT_REVIEW_MAX_ATTEMPTS,"P5_CHAT_ART_BUDGET_EXHAUSTED")
                    state=chat_return_to_art(state,receipt)
                    planned=plan(receipt)
                    if planned["stage"] == "BLOCKED":
                        return result("BLOCKED",terminal=planned["result"]),1
                    new_prompt=planned["result"]
                    chain.require(new_prompt["payload"]["prompt"] != prompt["payload"]["prompt"],
                                  "P5_CHAT_ART_REPLAN_UNCHANGED")
                    prompt=new_prompt
        return result("BLOCKED", code="P5_NATIVE_IMAGE_BUDGET_EXHAUSTED",
                      best_attempt=best_image_attempt(history, attempts_bytes)), 1
    except (ValueError, KeyError, TypeError, IndexError, AttributeError, OSError) as exc:
        return result("BLOCKED", code=str(exc)), 1


def execute(req, call):
    """Historical V1 regression via an injected direct callback, not an Issue."""
    if req["kind"] == "SALY_P5_RUN":
        return begin(req["request_text"], call)
    return step(req, call)
