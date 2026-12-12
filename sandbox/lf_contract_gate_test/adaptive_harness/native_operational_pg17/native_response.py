"""Construct a response to an actual native sandbox request, without authority claims.

The receiver hashes the canonical JSON representation of the material STRING,
not the raw material bytes. Reuse its digest implementation.
The caller supplies the current request, its GitHub comment ID, and actual
claim/evaluation material. This helper does not publish, claim or judge.
"""
import argparse
import json
import os
import runpy
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]
PREFIX = "LF_NATIVE_DISPATCH_RESPONSE_V1\n"

def build(request, request_comment_id, material, receiver):
    binding = request["binding"]
    if (request.get("sandbox") is not True
            or request.get("effect_authority") is not False
            or request.get("phase") not in {"CLAIM", "EVALUATE"}
            or binding.get("phase") != request.get("phase")
            or type(request_comment_id) is not int or request_comment_id <= 0
            or not isinstance(material, dict)):
        raise ValueError("NATIVE_RESPONSE_SCOPE_INVALID")
    if request["phase"] == "CLAIM" and material != request["reply_format"]:
        raise ValueError("NATIVE_RESPONSE_CLAIM_MISMATCH")
    payload = json.dumps(material, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
    if not 1 <= len(payload) <= receiver.MATERIAL_MAX_CHARS:
        raise ValueError("NATIVE_RESPONSE_MATERIAL_SIZE")
    return {"binding": binding, "request_comment_id": request_comment_id,
            "material": payload, "material_sha256": receiver.digest(payload)}

def self_test(receiver):
    import hashlib
    import uuid
    import secrets
    ident = secrets.randbelow(2**30) + 1
    owner = secrets.randbelow(2**30) + 1
    material = {"intent": "CLAIM", "offer_sha256": uuid.uuid4().hex * 2}
    binding = {"phase": "CLAIM", "dispatch_id": ident}
    request = {"binding": binding, "sandbox": True, "effect_authority": False,
               "phase": "CLAIM", "reply_format": material}
    response = build(request, ident, material, receiver)
    comment = {"id": ident+1, "user": {"id": owner},
               "author_association": "OWNER",
               "body": PREFIX + json.dumps(response)}
    assert receiver.response_material(comment, binding, ident, owner) == response
    wrong = dict(response, material_sha256=hashlib.sha256(response["material"].encode()).hexdigest())
    assert receiver.response_material(dict(comment, body=PREFIX+json.dumps(wrong)), binding, ident, owner) is None
    assert receiver.response_material(comment, binding, ident, owner+1) is None
    try:
        build(dict(request, effect_authority=True), ident, material, receiver)
    except ValueError:
        pass
    else:
        raise AssertionError("effect scope unexpectedly accepted")
    # Four full source references must fit; oversized messages remain rejected.
    evaluation = {"verdict": "PASS", "findings": [
        {"criterion": f"criterion_{i}", "verdict": "PASS",
         "reason": "Synthetic transport regression only; no operational judgment.",
         "evidence_ref": "github://fixture/" + uuid.uuid4().hex + "/" + "x"*160}
        for i in range(4)]}
    eval_binding = dict(binding, phase="EVALUATE")
    eval_request = dict(request, binding=eval_binding, phase="EVALUATE")
    long_answer = build(eval_request, ident, evaluation, receiver)
    assert 1000 < len(long_answer["material"]) <= receiver.MATERIAL_MAX_CHARS
    assert receiver.response_material(dict(comment, body=PREFIX+json.dumps(long_answer)), eval_binding, ident, owner) == long_answer
    oversized = dict(long_answer, material="x"*(receiver.MATERIAL_MAX_CHARS+1))
    oversized["material_sha256"] = receiver.digest(oversized["material"])
    assert receiver.response_material(dict(comment, body=PREFIX+json.dumps(oversized)), eval_binding, ident, owner) is None
    print("NATIVE_RESPONSE_DIGEST_CONTRACT_PASS")

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    # Import the existing receiver in a no-network sandbox configuration.
    os.environ["LF_PROFILE_EDGE_URL"] = "http://127.0.0.1:1"
    receiver = runpy.run_path(str(ROOT / "scripts/lf_profile_native_resume.py"), run_name="native_response_helper")["GitHubIssueDispatchReceiver"]
    if args.self_test:
        self_test(receiver)
    else:
        envelope = json.load(sys.stdin)
        print(PREFIX + json.dumps(build(envelope["request"], envelope["request_comment_id"], envelope["material"], receiver), ensure_ascii=False, separators=(",", ":")))
