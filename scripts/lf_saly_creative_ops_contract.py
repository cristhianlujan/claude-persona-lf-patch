#!/usr/bin/env python3
import json
import sys
from pathlib import Path

PREFIX = "LF_CREATIVE_OPS_V1\n"
ISSUE_NUMBER = 4879
OWNER = "cristhianlujan"
ALLOWED = {
    "BEGIN": {"action", "order_id", "worker_ref", "idempotency_key"},
    "RESERVE": {"action", "run_id", "archive_reported_sha256", "request_key"},
    "RECORD_DELIVERY": {"action", "run_id", "delivery_receipt"},
    "READBACK": {"action", "run_id"},
}
FORBIDDEN = {"sql", "query", "rpc", "function", "update", "delete", "insert", "ddl"}

def reject_forbidden(value):
    if isinstance(value, dict):
        for key, child in value.items():
            if str(key).lower() in FORBIDDEN:
                raise ValueError("CREATIVE_OPS_REQUEST_NOT_ALLOWED")
            reject_forbidden(child)
    elif isinstance(value, list):
        for child in value:
            reject_forbidden(child)

def validate_request(req):
    if not isinstance(req, dict):
        raise ValueError("CREATIVE_OPS_REQUEST_INVALID")
    reject_forbidden(req)
    action = req.get("action")
    if action not in ALLOWED:
        raise ValueError("CREATIVE_OPS_ACTION_NOT_ALLOWED")
    if set(req) - ALLOWED[action]:
        raise ValueError("CREATIVE_OPS_FIELDS_NOT_ALLOWED")
    if action == "BEGIN":
        if not isinstance(req.get("order_id"), int) or req["order_id"] < 1:
            raise ValueError("CREATIVE_OPS_BEGIN_ORDER_INVALID")
        for key in ("worker_ref", "idempotency_key"):
            if not isinstance(req.get(key), str) or not req[key].strip() or len(req[key]) > 128:
                raise ValueError("CREATIVE_OPS_BEGIN_TEXT_INVALID")
    elif action == "RESERVE":
        if not isinstance(req.get("run_id"), int) or req["run_id"] < 1:
            raise ValueError("CREATIVE_OPS_RUN_INVALID")
        sha = req.get("archive_reported_sha256")
        key = req.get("request_key")
        if not isinstance(sha, str) or len(sha) != 64 or any(c not in "0123456789abcdef" for c in sha):
            raise ValueError("CREATIVE_OPS_ARCHIVE_SHA_INVALID")
        if not isinstance(key, str) or not key or len(key) > 128:
            raise ValueError("CREATIVE_OPS_RESERVE_KEY_INVALID")
    elif action == "RECORD_DELIVERY":
        if not isinstance(req.get("run_id"), int) or req["run_id"] < 1:
            raise ValueError("CREATIVE_OPS_RUN_INVALID")
        if not isinstance(req.get("delivery_receipt"), dict):
            raise ValueError("CREATIVE_OPS_DELIVERY_INVALID")
    else:
        if not isinstance(req.get("run_id"), int) or req["run_id"] < 1:
            raise ValueError("CREATIVE_OPS_RUN_INVALID")
    return req

def parse_event(event_path, output_path):
    event = json.loads(Path(event_path).read_text(encoding="utf-8"))
    issue = event.get("issue") or {}
    comment = event.get("comment") or {}
    user = comment.get("user") or {}
    if issue.get("number") != ISSUE_NUMBER or issue.get("pull_request") is not None:
        raise ValueError("CREATIVE_OPS_ISSUE_NOT_ALLOWED")
    if user.get("login") != OWNER or comment.get("author_association") != "OWNER":
        raise ValueError("CREATIVE_OPS_OWNER_NOT_ALLOWED")
    body = comment.get("body")
    if not isinstance(body, str) or not body.startswith(PREFIX):
        raise ValueError("CREATIVE_OPS_COMMAND_PREFIX_INVALID")
    if body.count("\n") != 1:
        raise ValueError("CREATIVE_OPS_COMMAND_MULTILINE_INVALID")
    req = validate_request(json.loads(body[len(PREFIX):]))
    envelope = {"issue_number": ISSUE_NUMBER, "request": req}
    Path(output_path).write_text(json.dumps(envelope, separators=(",", ":")), encoding="utf-8")

def sanitize_response(path):
    payload = json.loads(Path(path).read_text(encoding="utf-8"))
    result = payload.get("result")
    if not isinstance(result, dict):
        result = {}
    safe = {
        "outcome": payload.get("outcome"),
        "status": result.get("status"),
        "order_id": result.get("order_id"),
        "item_id": result.get("item_id"),
        "run_id": result.get("run_id"),
        "claim_id": result.get("claim_id"),
        "attempt": result.get("attempt"),
        "prompt_sha256": result.get("prompt_sha256"),
        "wire_sha256": result.get("wire_sha256"),
        "artifact_sha256": result.get("artifact_sha256"),
        "order_closed": result.get("order_closed"),
        "code": payload.get("code"),
    }
    print(json.dumps(safe, separators=(",", ":")))

if __name__ == "__main__":
    if len(sys.argv) < 3:
        raise SystemExit("usage: contract.py parse EVENT OUT | sanitize RESPONSE -")
    if sys.argv[1] == "parse":
        parse_event(sys.argv[2], sys.argv[3])
    elif sys.argv[1] == "sanitize":
        sanitize_response(sys.argv[2])
    else:
        raise SystemExit("unknown command")
