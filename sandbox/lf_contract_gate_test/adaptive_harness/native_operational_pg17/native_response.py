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

def format_response(envelope):
    """The only encoder for a native response; preserve the material string."""
    return PREFIX + json.dumps(envelope, ensure_ascii=False, separators=(",", ":"))


def inspect_correlated_response(comment, binding, request_id, owner_id, canonical, receiver):
    """Classify a correlated response using the existing receiver authority."""
    phase = "CLAIM" if canonical is not None else "EVALUATION"
    raw = comment.get("body", "")
    # Same exact host-footer normalization as the receiver; nothing else.
    if hasattr(receiver, "response_body"):
        raw = receiver.response_body(raw)
    cid = comment.get("id")
    if (type(cid) is not int or cid <= request_id or not isinstance(raw, str)
            or not raw.startswith(PREFIX)):
        return None
    # Do not parse an unbounded message or mistake unrelated traffic for a retry.
    if len(raw) > receiver.RESPONSE_MAX_CHARS:
        return None
    try:
        answer = json.loads(raw[len(PREFIX):])
    except (ValueError, TypeError):
        return None
    if not isinstance(answer, dict) or answer.get("request_comment_id") != request_id:
        return None
    if comment.get("user", {}).get("id") != owner_id or comment.get("author_association") != "OWNER":
        return phase + "_RESPONSE_REJECTED_AUTHOR_MISMATCH"
    if answer.get("binding") != binding:
        return phase + "_RESPONSE_REJECTED_BINDING_MISMATCH"
    payload = answer.get("material")
    if not isinstance(payload, str) or not 1 <= len(payload) <= receiver.MATERIAL_MAX_CHARS:
        return phase + "_RESPONSE_REJECTED_MATERIAL_INVALID"
    if receiver.digest(payload) != answer.get("material_sha256"):
        return phase + "_RESPONSE_REJECTED_HASH_MISMATCH"
    if ((canonical is not None and answer != canonical)
            or receiver.response_material(comment, binding, request_id, owner_id) != answer):
        return phase + "_RESPONSE_REJECTED_NONCANONICAL"
    return "ACCEPTED"


def inspect_claim_response(comment, binding, request_id, owner_id, canonical, receiver):
    return inspect_correlated_response(comment, binding, request_id, owner_id, canonical, receiver)


def inspect_evaluation_response(comment, binding, request_id, owner_id, receiver):
    return inspect_correlated_response(comment, binding, request_id, owner_id, None, receiver)


def read_pending_wait_archive(receipt, run, mandate):
    """Bind the nonterminal obligation to its original archive, not a lease."""
    import hashlib
    handoff=receipt.get("pending_wait_handoff")
    if handoff is None:
        return None
    def need(ok):
        if not ok:
            raise ValueError("NATIVE_PENDING_WAIT_ARCHIVE_UNVERIFIED")
    def canonical(value):
        return json.dumps(value,ensure_ascii=False,sort_keys=True,separators=(",",":"))
    need(isinstance(handoff,dict))
    wait=receipt.get("wait_readback") or {}
    binding=wait.get("binding") or {}
    gate=receipt.get("exit_gate") or {}
    state=(gate.get("canonical_readback") or {}).get("execution") or {}
    proof=receipt.get("recovery_continuity") or {}
    need(receipt.get("state")=="NATIVE_OPERATION_NOT_COMPLETED"
         and receipt.get("effect_authority") is False
         and run.get("status")=="completed"
         and run.get("conclusion") in ("failure","cancelled","timed_out")
         and gate.get("state")=="NONTERMINAL_OR_UNVERIFIED"
         and gate.get("terminal_response_allowed") is False
         and gate.get("durable_resume_attested") is False
         and wait.get("terminal_response_allowed") is False
         and wait.get("effect_authority") is False
         and wait.get("repair_attempts_charged")==0
         and type(wait.get("request_comment_id")) is int and wait["request_comment_id"]>0
         and binding.get("phase") in ("CLAIM","EVALUATE")
         and receipt.get("execution_id")==binding.get("execution_id")==state.get("execution_id")
         and state.get("status")=="IN_PROGRESS" and state.get("effect_authority") is False
         and isinstance(binding.get("cursor_step"),str) and bool(binding["cursor_step"])
         and state.get("cursor_step")==binding["cursor_step"]
         and receipt.get("head_sha")==binding.get("head_sha")==run.get("head_sha")
         and str(receipt.get("run_id"))==binding.get("run_id")==str(run.get("id"))
         and proof.get("mandate")==mandate
         and binding.get("parent_execution_id")==proof.get("local_parent_execution_id")
         and isinstance(binding.get("parent_execution_id"),str)
         and bool(binding["parent_execution_id"])
         and binding.get("mandate_sha256")==mandate.get("mandate_sha256")
         and binding.get("pr_number")==mandate.get("pr_number")
         and binding.get("tracking_issue")==mandate.get("tracking_issue")
         and type(proof.get("attempts_used")) is int and 0<=proof["attempts_used"]<=3
         and type(handoff.get("comment_id")) is int
         and handoff["comment_id"]>wait["request_comment_id"])
    original={k:v for k,v in receipt.items() if k!="pending_wait_handoff"}
    expected={"action":"RECONCILE_LIVE_BINDING_OR_REENTER_AUTHORIZED_NATIVE_CARRIER",
        "local_mandate":mandate,"binding":binding,"request_comment_id":wait["request_comment_id"],
        "reason":receipt["reason"],"attempts_used":proof["attempts_used"],
        "receipt_sha256":hashlib.sha256((canonical(original)+"\n").encode("utf-8")).hexdigest(),
        "native_executor_activation_attested":False,"durable_resume_attested":False,
        "dispatch_consumed":False,"historical_approvals_transfer":False,
        "global_completion_attested":False,"terminal_response_allowed":False,"effect_authority":False}
    body="LF_NATIVE_PENDING_CONTINUATION_V1\n"+canonical(expected)
    need(handoff.get("state")=="DELIVERED_NOT_CONSUMED"
         and handoff.get("material")==expected
         and handoff.get("body_sha256")==hashlib.sha256(body.encode("utf-8")).hexdigest())
    return handoff


# The existing Actions artifact is the transport. It is not an execution
# approval: only exact, authenticated, terminal sandbox provenance is accepted.
def read_pase_open_exit(receipt, run, mandate):
    """Project an authenticated open PASE exit, not a consumed dispatch.

    The enclosing archive and cumulative ledger have already been verified.
    Accumulate independent binding defects; skip descendants of malformed objects.
    """
    import hashlib
    import re
    if run.get("path") != ".github/workflows/pase.yml" or receipt.get("state") != "PASE_RECOVERY_CANDIDATE_ONLY":
        return None
    gate = receipt.get("exit_gate")
    if not isinstance(gate, dict) or gate.get("reason") != "PASE_OPEN_NATIVE_CONTRACT_NOT_CONSUMED":
        return None
    findings = []
    def check(ok, path):
        if not ok:
            findings.append(path)
    def obj(parent, key, path):
        value = parent.get(key)
        check(isinstance(value, dict), path)
        return value if isinstance(value, dict) else None
    def sha(value):
        return isinstance(value, str) and re.fullmatch(r"[0-9a-f]{64}", value) is not None
    def digest(value):
        return hashlib.sha256(json.dumps(value, ensure_ascii=False, sort_keys=True,
                            separators=(",", ":")).encode("utf-8")).hexdigest()
    proof = receipt["recovery_continuity"]
    parent = proof["parent_readback"]
    eid = receipt.get("execution_id")
    check(isinstance(eid, str) and bool(eid), "execution_id")
    check(eid == proof.get("local_parent_execution_id") == parent.get("execution_id"),
          "recovery_continuity.parent_readback.execution_id")
    check(proof.get("mandate") == mandate, "recovery_continuity.mandate")
    check(gate.get("state") == "NONTERMINAL_OR_UNVERIFIED", "exit_gate.state")
    check(gate.get("next_action") == "RECONCILE_CANONICAL_STATE_AND_CONSUME_AUTHORIZED_NEXT_CONTRACT",
          "exit_gate.next_action")
    for key in ("dispatch_consumed", "durable_resume_attested", "historical_approvals_transfer",
                "effect_authority", "terminal_response_allowed", "parent_completion_attested"):
        check(gate.get(key) is False, "exit_gate." + key)
    rb = obj(gate, "canonical_readback", "exit_gate.canonical_readback")
    if rb is not None:
        execution = obj(rb, "execution", "canonical_readback.execution")
        offer = obj(rb, "offer", "canonical_readback.offer")
        if execution is not None:
            check(execution.get("execution_id") == eid, "execution.execution_id")
            check(execution.get("status") == "IN_PROGRESS", "execution.status")
            check(execution.get("effect_authority") is False, "execution.effect_authority")
            check(execution.get("schema_version") == "LF_HARNESS_EXECUTION_STATE_V1", "execution.schema_version")
            check(isinstance(execution.get("cursor_step"), str) and bool(execution["cursor_step"]), "execution.cursor_step")
            lease = obj(execution, "lease", "execution.lease")
            if lease is not None:
                check(lease.get("held") is False, "execution.lease.held")
                check(type(lease.get("fence")) is int and lease["fence"] >= 0, "execution.lease.fence")
        if offer is not None:
            check(offer.get("state") == "OPEN", "offer.state")
            check(offer.get("effect_authority") is False, "offer.effect_authority")
            material = obj(offer, "offer", "offer.offer")
            if material is not None:
                check(material.get("execution_id") == eid, "offer.offer.execution_id")
                check(material.get("status") == "QUEUED", "offer.offer.status")
                check(type(material.get("dispatch_id")) is int and material["dispatch_id"] > 0, "offer.offer.dispatch_id")
                check(material.get("lane") in ("GPT_NATIVE", "CLAUDE_NATIVE"), "offer.offer.lane")
                check(material.get("head_sha") == run.get("head_sha"), "offer.offer.head_sha")
                check(str(material.get("run_id")) == str(run.get("id")), "offer.offer.run_id")
                check(material.get("operation_revision_sha256") == parent.get("operation_revision_sha256")
                      and sha(material.get("operation_revision_sha256")), "offer.offer.operation_revision_sha256")
                check(sha(offer.get("offer_sha256")) and digest(material) == offer["offer_sha256"],
                      "offer.offer_sha256")
                if execution is not None:
                    check(material.get("cursor_step") == execution.get("cursor_step"), "offer.offer.cursor_step")
    if findings:
        raise ValueError("ARTIFACT_CARRIER_SCOPE_UNATTESTED:PASE_EXIT:" + ",".join(findings))
    return {"material": {"execution_id": eid, "cursor": execution["cursor_step"],
                         "mandate_sha256": mandate["mandate_sha256"],
                         "head_sha": run["head_sha"], "run_id": str(run["id"]),
                         "attempts_used": proof["attempts_used"],
                         "operation_revision_sha256": material["operation_revision_sha256"],
                         "offer_sha256": offer["offer_sha256"],
                         "dispatch_consumed": False, "effect_authority": False,
                         "terminal_response_allowed": False, "durable_resume_attested": False,
                         "historical_approvals_transfer": False},
            "boundary": "PASE_READ_ONLY_GITHUB_TRANSPORT"}


def read_recovery_archive(archive, artifact, run, mandate, *, include_receipt=False):
    import hashlib
    import io
    import zipfile
    code="ARTIFACT_CARRIER_SCOPE_UNATTESTED"
    def need(ok):
        if not ok:
            raise ValueError(code)
    need(isinstance(archive,bytes) and 0<len(archive)<=8_000_000
         and artifact.get("digest")=="sha256:"+hashlib.sha256(archive).hexdigest()
         and artifact.get("expired") is False
         and artifact.get("name")=="lf-native-issue-receiver-receipt"
         and artifact.get("workflow_run",{}).get("id")==run.get("id")
         and artifact.get("workflow_run",{}).get("head_sha")==run.get("head_sha")
         and run.get("status")=="completed" and run.get("run_attempt")==1
         and run.get("event")=="pull_request"
         and run.get("head_repository",{}).get("full_name")==mandate["repository"]
         and run.get("head_branch")==mandate["branch"]
         and any(x.get("number")==mandate["pr_number"] for x in run.get("pull_requests",[])))
    try:
        with zipfile.ZipFile(io.BytesIO(archive)) as z:
            entries=z.infolist()
            need(len(entries)==1 and entries[0].filename=="native-issue-dispatch-receipt.json"
                 and 0<entries[0].file_size<=8_000_000)
            receipt=json.loads(z.read(entries[0]))
    except (zipfile.BadZipFile,UnicodeError,ValueError) as exc:
        raise ValueError(code) from exc
    proof=receipt.get("recovery_continuity",{})
    need(receipt.get("head_sha")==run.get("head_sha")
         and str(receipt.get("run_id"))==str(run.get("id"))
         and receipt.get("effect_authority") is False
         and proof.get("mandate")==mandate
         and proof.get("source_head_sha")==run.get("head_sha")
         and str(proof.get("source_run_id"))==str(run.get("id"))
         and proof.get("effect_authority") is False
         and proof.get("historical_approvals_transfer") is False
         and proof.get("scope")=="PUBLIC_SOURCE_SANDBOX_NON_EFFECT"
         and type(proof.get("attempts_used")) is int and 0<=proof["attempts_used"]<=3
         and isinstance(proof.get("last_failures"),dict)
         and isinstance(proof.get("local_parent_execution_id"),str)
         and bool(proof["local_parent_execution_id"])
         and isinstance(proof.get("ledger_readback"),dict))
    ledger=proof["ledger_readback"]
    parent=proof.get("parent_readback",{})
    need(parent.get("execution_id")==proof["local_parent_execution_id"]
         and parent.get("scope")==mandate
         and all(isinstance(parent.get(k),str) and len(parent[k])==64
                 and all(c in "0123456789abcdef" for c in parent[k])
                 for k in ("request_sha256","operation_revision_sha256"))
         and type(ledger.get("scope_count")) is int and ledger["scope_count"] in (1,2)
         and all(type(ledger.get(k)) is int and ledger[k]>=0
                 for k in ("total","verified","attempts_used","rejudges","inherited_attempts_used"))
         and ledger["total"]==ledger["verified"]==ledger["attempts_used"]+ledger["rejudges"]
         and proof["attempts_used"]==ledger["attempts_used"]+ledger["inherited_attempts_used"]
         and (ledger["inherited_attempts_used"]==0 or
             isinstance(proof.get("prior_archive_digest"),str)
             and proof["prior_archive_digest"].startswith("sha256:")))
    for row in proof["last_failures"].values():
        need(isinstance(row,dict) and row.get("identity_verifiable") is True
             and row.get("outcome") in ("FAIL","BLOCKED","RETURN")
             and all(isinstance(row.get(k),str) and len(row[k])==64
                 and all(c in "0123456789abcdef" for c in row[k])
                 for k in ("artifact_sha256","error_sha256")))
    continuation=receipt.get("pending_continuation")
    recovered={}
    if continuation is not None:
        # New carriers can resume a verified pending investigation without
        # treating it as consumed or inheriting authority. Historical
        # archives without this optional readback remain compatible.
        material=continuation.get("material",{})
        stop=receipt.get("stop_readback")
        graph=receipt.get("pending_causal_graph")
        def sha(value):
            return hashlib.sha256(json.dumps(value,ensure_ascii=False,sort_keys=True,separators=(",",":")).encode()).hexdigest()
        need(isinstance(stop,dict) and isinstance(graph,dict)
             and material.get("execution_id")==receipt.get("execution_id")
             and material.get("mandate_sha256")==mandate.get("mandate_sha256")
             and material.get("head_sha")==run.get("head_sha")
             and str(material.get("run_id"))==str(run.get("id"))
             and material.get("attempts_used")==proof["attempts_used"]
             and material.get("stop_sha256")==sha(stop)
             and material.get("graph_sha256")==sha(graph)
             and material.get("action")==stop.get("stop_reason",{}).get("next_action")
             and material.get("state")=="PENDING_EXISTING_CANONICAL_ROUTE"
             and material.get("terminal_response_allowed") is False
             and material.get("dispatch_consumed") is False
             and material.get("historical_approvals_transfer") is False
             and material.get("effect_authority") is False
             and all(isinstance(material.get(k),str) and len(material[k])==64
                     and all(c in "0123456789abcdef" for c in material[k])
                     for k in ("operation_revision_sha256","artifact_sha256","error_sha256"))
             and isinstance(material.get("cursor"),str) and bool(material["cursor"])
             and isinstance(continuation.get("pin_sha256"),str) and len(continuation["pin_sha256"])==64
             and all(c in "0123456789abcdef" for c in continuation["pin_sha256"])
             and continuation.get("receipt_ref")=="pg17://"+material["execution_id"]+"/receipt/"+continuation["pin_sha256"]
             and continuation.get("next_route")=="EXISTING_NATIVE_ADMISSION_OR_CURRENT_CURSOR"
             and continuation.get("boundary")=="PASE_READ_ONLY_GITHUB_TRANSPORT")
        # The complete graph remains in the authenticated archive. The prior
        # ledger pin carries the bounded checkpoint and its archive locator.
        recovered={"pending_continuation":continuation}
    wait_handoff=read_pending_wait_archive(receipt,run,mandate)
    if wait_handoff is not None:
        need("pending_continuation" not in recovered)
        recovered["pending_wait_handoff"]=wait_handoff
    pase_exit = read_pase_open_exit(receipt, run, mandate)
    # Preserve a more specific incident checkpoint when present.
    if pase_exit is not None and not recovered:
        recovered["pending_pase_exit"] = pase_exit
    return {"proof":proof,"artifact_id":artifact["id"],"archive_digest":artifact["digest"],
            "source_run_id":str(run["id"]),"source_head_sha":run["head_sha"],
            "effect_authority":False, **recovered, **({"receipt":receipt} if include_receipt else {})}


def read_program_recovery_archive(archive,artifact,run,exit_material,predecessor,program_binding,mandate):
    """Verify original archive, exact authenticated delivery and persisted program.
    Never rewrite the producing mandate or transfer its judgments.
    """
    import hashlib
    code="ARTIFACT_CARRIER_SCOPE_UNATTESTED"
    def need(ok):
        if not ok: raise ValueError(code)
    producer=predecessor.get("local_mandate")
    need(isinstance(producer,dict) and producer==exit_material.get("local_mandate")
         and producer.get("repository")==mandate.get("repository")
         and producer.get("tracking_issue")==mandate.get("tracking_issue")
         and producer.get("scope")==mandate.get("scope")
         and producer.get("mandate_sha256")!=mandate.get("mandate_sha256")
         and program_binding.get("consumer_mandate_sha256")==mandate.get("mandate_sha256")
         and isinstance(program_binding.get("predecessors"),list)
         and program_binding["predecessors"].count(predecessor)==1
         and exit_material.get("receipt_sha256")==predecessor.get("receipt_sha256")
         and exit_material.get("head_sha")==run.get("head_sha")
         and str(exit_material.get("run_id"))==str(run.get("id"))
         and run.get("conclusion")=="success")
    verified=read_recovery_archive(archive,artifact,run,producer,include_receipt=True)
    receipt=verified.pop("receipt")
    proof=verified["proof"]
    source=proof.get("program_binding") or {}
    published=exit_material.get("program") or {}
    gate=receipt.get("exit_gate") or {}
    handoff=receipt.get("continuation_handoff") or {}
    def canonical(value):
        return json.dumps(value,ensure_ascii=False,sort_keys=True,separators=(",",":"))
    original={k:v for k,v in receipt.items() if k!="continuation_handoff"}
    body="LF_NATIVE_EXIT_CONTINUATION_V1\n"+canonical(exit_material)
    need(receipt.get("state")=="LOCAL_PG17_NATIVE_OPERATION_COMPLETED"
         and gate.get("state")=="TERMINAL_READBACK_VERIFIED"
         and gate.get("open_dispatches")==0 and gate.get("lease_held") is False
         and gate.get("effect_authority") is False
         and gate.get("execution_id")==receipt.get("execution_id")==exit_material.get("execution_id")
         and proof.get("local_parent_execution_id")==receipt.get("execution_id")
         and handoff.get("state")=="DELIVERED_NOT_CONSUMED"
         and handoff.get("comment_id")==predecessor["exit_comment_id"]
         and handoff.get("material")==exit_material
         and handoff.get("body_sha256")==hashlib.sha256(body.encode()).hexdigest()
         and hashlib.sha256((canonical(original)+"\n").encode()).hexdigest()==predecessor["receipt_sha256"]
         and source.get("consumer_mandate_sha256")==producer.get("mandate_sha256")
         and source.get("effect_authority") is False
         and source.get("stage_id")==published.get("stage_id")==predecessor.get("stage_id")
         and all(source.get(k)==published.get(k)==program_binding.get(k)
                 for k in ("program_sha256","plan_path","plan_sha256"))
         and source.get("plan_ref")==published.get("plan_ref")
         and published.get("stage_closed")==source.get("closes_stage")
         and (source["stage_id"]==program_binding["stage_id"] or published.get("stage_closed") is True))
    return {**verified,"program_transfer":{"target_mandate":mandate,
        "program_binding":program_binding,"predecessor":predecessor,"effect_authority":False}}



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
    assert inspect_claim_response(comment, binding, ident, owner, response, receiver) == "ACCEPTED"
    assert format_response(response).startswith(PREFIX)
    wrong = dict(response, material_sha256=hashlib.sha256(response["material"].encode()).hexdigest())
    assert receiver.response_material(dict(comment, body=PREFIX+json.dumps(wrong)), binding, ident, owner) is None
    rejected = dict(comment, body=format_response(wrong))
    assert inspect_claim_response(rejected, binding, ident, owner, response, receiver) == "CLAIM_RESPONSE_REJECTED_HASH_MISMATCH"
    assert inspect_claim_response(dict(comment, user={"id": owner+1}), binding, ident, owner, response, receiver) == "CLAIM_RESPONSE_REJECTED_AUTHOR_MISMATCH"
    assert inspect_claim_response(dict(comment, body=format_response(dict(response, binding={}))), binding, ident, owner, response, receiver) == "CLAIM_RESPONSE_REJECTED_BINDING_MISMATCH"
    assert inspect_claim_response(dict(comment, body=format_response(dict(response, request_comment_id=ident+2))), binding, ident, owner, response, receiver) is None
    assert receiver.response_material(comment, binding, ident, owner+1) is None
    # Exact host attribution footer is tolerated; any other trailing data is not.
    footer = "\n\n---\n_Generated by [Claude Code](https://claude.ai/code)_"
    hosted = dict(comment, body=comment["body"] + footer)
    assert receiver.response_material(hosted, binding, ident, owner) == response
    assert inspect_claim_response(hosted, binding, ident, owner, response, receiver) == "ACCEPTED"
    for tail in (footer + footer, "\n\n---\n_Generated by [Other](https://x)_", footer.replace("Claude Code", "Claude")):
        assert receiver.response_material(dict(comment, body=comment["body"] + tail), binding, ident, owner) is None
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
        print(format_response(build(envelope["request"], envelope["request_comment_id"], envelope["material"], receiver)))
