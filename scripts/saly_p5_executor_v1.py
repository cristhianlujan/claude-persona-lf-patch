"""Governed SALY P5 executor: the profile executor's lane, for P5.

GPT answers each stage natively in its own chat and files one GitHub Issue per answer.
The existing governed workflow (lf-edge-deploy-credential-readback.yml, Issue label
lf-profile-resume-governed) runs scripts/lf_profile_native_resume.py, which hands P5
requests here. This module validates the answer with that stage's own control
(scripts/saly_p5_chain_v1.py) and records it through the OIDC Edge
lf-profiles-governance-caller-v1, which calls the service_role RPCs in Supabase.
It never runs a model, never renders and never writes anything but the P5 run.

Issue bodies (raw JSON, nothing else):
  {"schema_version": "LF_SALY_P5_RUN_REQUEST_V1", "request_text": "<pedido>"}
  {"schema_version": "LF_SALY_P5_STEP_REQUEST_V1", "execution_id": "EXEC-SALY-P5-...",
   "stage": "<next_stage>", "response": {...}}
GPT reads the next stage, its request packet, the last error and the final prompt from
lf_operation_execution.checkpoint_payload with read-only SQL.
"""
import hashlib
import json
import re
import sys
from copy import deepcopy
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import saly_p5_chain_v1 as chain  # noqa: E402

RUN_SCHEMA = "LF_SALY_P5_RUN_REQUEST_V1"
STEP_SCHEMA = "LF_SALY_P5_STEP_REQUEST_V1"
BEGIN_ACTION = "saly_p5_begin_v1"
STATE_ACTION = "saly_p5_state_v1"
STEP_ACTION = "saly_p5_step_record_v1"
STAGES = ("COPY", "LANGUAGE_REVIEW", "STRATEGY", "ART_EXPLORATION_V3", "ART_SELECTION_V3",
          "ART_BLUEPRINT", "SPECIALIZED_REVIEW")
EXECUTION_ID = re.compile(r"EXEC-SALY-P5-[0-9]{1,20}-[0-9a-f]{12}")
MAX_ISSUE_BYTES = 60000


def is_p5(data):
    return isinstance(data, dict) and data.get("schema_version") in (RUN_SCHEMA, STEP_SCHEMA)


def parse_request(data):
    """Strict Issue parser. Raises ValueError('SALY_P5_...') on any deviation."""
    if not is_p5(data):
        raise ValueError("SALY_P5_ISSUE_SCHEMA_UNKNOWN")
    if len(json.dumps(data, ensure_ascii=False).encode("utf-8")) > MAX_ISSUE_BYTES:
        raise ValueError("SALY_P5_ISSUE_TOO_LARGE")
    if data["schema_version"] == RUN_SCHEMA:
        if set(data) != {"schema_version", "request_text"}:
            raise ValueError("SALY_P5_RUN_ISSUE_FIELDS_INVALID")
        text = data["request_text"]
        if not isinstance(text, str) or not text or text != text.strip() or len(text) > 180:
            raise ValueError("SALY_P5_RUN_ISSUE_TEXT_INVALID")
        return {"kind": "SALY_P5_RUN", "request_text": text}
    if set(data) != {"schema_version", "execution_id", "stage", "response"}:
        raise ValueError("SALY_P5_STEP_ISSUE_FIELDS_INVALID")
    if not isinstance(data["execution_id"], str) or not EXECUTION_ID.fullmatch(data["execution_id"]):
        raise ValueError("SALY_P5_STEP_ISSUE_EXECUTION_ID_INVALID")
    if data["stage"] not in STAGES:
        raise ValueError("SALY_P5_STEP_ISSUE_STAGE_INVALID")
    if not isinstance(data["response"], dict) or not data["response"]:
        raise ValueError("SALY_P5_STEP_ISSUE_RESPONSE_INVALID")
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
    # Recovery is opt-in for a qualified carrier; the current Issue route stays V1.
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


def execute(req, call):
    """req from parse_request; call(payload) -> (http_status, json_reply) through the OIDC Edge."""
    if req["kind"] == "SALY_P5_RUN":
        return begin(req["request_text"], call)
    return step(req, call)
