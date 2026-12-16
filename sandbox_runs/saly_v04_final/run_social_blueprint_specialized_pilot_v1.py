"""Replay the actual SALY pilot through the existing contracts; no model/API call or render.

The input contains genuine same-context authored strategy/blueprint and cognitive review,
not authenticated dispatch output. Bind request hashes at replay time; never claim native
carrier consumption. CLI output is an exploratory proof only.
"""
from pathlib import Path
from hashlib import sha256
import json
import sys

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/"scripts"))
from saly_visual_director_v44 import strategy_packet, accept_strategy
from saly_creative_blueprint_handoff_v1 import (
    identity_context, request_blueprint, accept_blueprint, review_blueprint_cycle, bind_reviewed_identity
)
def main():
    base=ROOT/"sandbox_runs/saly_v04_final"
    inp=json.loads((base/"social_blueprint_specialized_pilot_v1.json").read_text(encoding="utf-8"))
    raw=(base/"saly_design_tokens_v048.w3c.json").read_bytes()
    def git_blob(b): return __import__("hashlib").sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()
    assert git_blob(raw)==inp["source_manifest_blob"], "PILOT_MANIFEST_DRIFT"
    rubric=(ROOT/"sandbox/lf_contract_gate_test/specialist_judges_v1/visual_communication/rubric.json").read_bytes()
    assert git_blob(rubric)==inp["rubric_blob"], "PILOT_RUBRIC_DRIFT"
    identity=identity_context(raw,sha256(raw).hexdigest())
    s=strategy_packet(inp["brief"],[1080,1350])
    strategy=accept_strategy(s,{**inp["strategy_response_unbound"],"request_sha256":s["sha256"]})
    a=request_blueprint(strategy,identity,enriched=True)
    first=inp["first_attempt"]
    prior=accept_blueprint(a,{**first["art_response_unbound"],"request_sha256":a["sha256"]},strategy,identity)
    pending=review_blueprint_cycle(prior,strategy,identity,[],specialized=True)
    packet=pending["payload"]["review_request"]
    rejected=review_blueprint_cycle(prior,strategy,identity,[],{**first["review_response_unbound"],"request_sha256":packet["sha256"]},specialized=True)
    assert rejected["payload"]["state"]=="RETURN_TO_ART_DIRECTION"
    history=rejected["payload"]["history"]
    artifact=accept_blueprint(a,{**inp["art_response_unbound"],"request_sha256":a["sha256"]},strategy,identity)
    pending=review_blueprint_cycle(artifact,strategy,identity,history,specialized=True)
    packet=pending["payload"]["review_request"]
    cycle=review_blueprint_cycle(artifact,strategy,identity,history,{**inp["review_response_unbound"],"request_sha256":packet["sha256"]},specialized=True)
    assert cycle["payload"]["attempt"]==2 and cycle["payload"]["remaining_attempts"]==1
    assert cycle["payload"]["state"]=="BLUEPRINT_REVIEW_PASS"
    bound=bind_reviewed_identity(artifact,strategy,identity,cycle)
    return {"scope":"OFFLINE_EXPLORATORY","review_mode":inp["review_mode"],"native_dispatch":False,
            "render_executed":False,"effect_authority":False,"blueprint":artifact,"review_cycle":cycle,"identity_bound":bound}
if __name__=="__main__":
    print(json.dumps(main(),ensure_ascii=False,indent=2))
