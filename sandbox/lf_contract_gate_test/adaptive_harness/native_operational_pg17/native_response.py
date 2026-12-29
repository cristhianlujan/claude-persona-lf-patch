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


# The existing Actions artifact is the transport. It is not an execution
# approval: only exact, authenticated, terminal sandbox provenance is accepted.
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
         and type(ledger.get("scope_count")) is int
         and ((ledger["scope_count"] in (1,2) and "scope_execution_ids" not in ledger)
              or (isinstance(ledger.get("scope_execution_ids"),list)
                  and all(isinstance(x,str) and bool(x) for x in ledger["scope_execution_ids"])
                  and 1<=ledger["scope_count"]==len(ledger["scope_execution_ids"])==len(set(ledger["scope_execution_ids"]))<=7
                  and proof["local_parent_execution_id"] in ledger["scope_execution_ids"]
                  and receipt.get("execution_id") in ledger["scope_execution_ids"]))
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
    return {"proof":proof,"artifact_id":artifact["id"],"archive_digest":artifact["digest"],
            "source_run_id":str(run["id"]),"source_head_sha":run["head_sha"],
            "effect_authority":False, **({"receipt":receipt} if include_receipt else {})}


def read_closed_foreign_mandate_archive(archive,artifact,run,job,mandate):
    """Disposition only: distinct self-contained native mandate is closed.
    Caller verifies the original bot exit. Never inherit budget or judgment.
    """
    import hashlib
    import io
    import re
    import zipfile
    code="ARTIFACT_CARRIER_SCOPE_UNATTESTED"
    def need(ok):
        if not ok:
            raise ValueError(code)
    need(isinstance(archive,bytes) and 0<len(archive)<=8_000_000
         and artifact.get("digest")=="sha256:"+hashlib.sha256(archive).hexdigest()
         and run.get("status")=="completed" and job.get("status")=="completed"
         and job.get("name")=="LF Harness isolated active native issue receiver"
         and job.get("conclusion")=="success" and job.get("run_id")==run.get("id")
         and job.get("head_sha")==run.get("head_sha"))
    try:
        with zipfile.ZipFile(io.BytesIO(archive)) as z:
            entries=z.infolist()
            need(len(entries)==1 and entries[0].filename=="native-issue-dispatch-receipt.json"
                 and 0<entries[0].file_size<=8_000_000)
            source=json.loads(z.read(entries[0]))["recovery_continuity"]["mandate"]
        need(isinstance(source,dict) and set(source)==set(mandate)
             and all(source[k]==mandate[k] for k in mandate if k!="mandate_sha256")
             and re.fullmatch(r"[0-9a-f]{64}",source.get("mandate_sha256") or "")
             and re.fullmatch(r"[0-9a-f]{64}",mandate.get("mandate_sha256") or "")
             and source["mandate_sha256"]!=mandate["mandate_sha256"])
        verified=read_recovery_archive(archive,artifact,run,source,include_receipt=True)
        receipt=verified["receipt"]; proof=verified["proof"]
        ledger=proof["ledger_readback"]; gate=receipt["exit_gate"]; final=receipt["final"]["execution"]
        handoff=receipt["continuation_handoff"]; material=handoff["material"]
        eid=receipt["execution_id"]
        def canonical(value):
            return json.dumps(value,ensure_ascii=False,sort_keys=True,separators=(",",":"))
        original={k:v for k,v in receipt.items() if k!="continuation_handoff"}
        body="LF_NATIVE_EXIT_CONTINUATION_V1\n"+canonical(material)
        need(proof["prior_archive_digest"] is None and not proof["last_failures"]
             and ledger["inherited_attempts_used"]==0 and not proof.get("program_binding")
             and not proof.get("verified_terminal_archive_gaps")
             and receipt.get("state")=="LOCAL_PG17_NATIVE_OPERATION_COMPLETED"
             and receipt.get("production_write") is False and receipt.get("paid_model_api_calls")==0
             and gate.get("state")=="TERMINAL_READBACK_VERIFIED"
             and gate.get("scope")=="PINNED_SANDBOX_MANDATE_ONLY"
             and gate.get("next_action")=="RETURN_VERIFIED_SANDBOX_MANDATE_RECEIPT"
             and gate.get("parent_completion_attested") is True
             and gate.get("terminal_response_allowed") is False
             and gate.get("effect_authority") is False and gate.get("next_cursor") is None
             and gate.get("open_dispatches")==0 and gate.get("lease_held") is False
             and gate.get("execution_id")==eid==proof["local_parent_execution_id"]==final.get("execution_id")
             and final.get("status")==final.get("state")==final.get("closed_state")=="COMPLETED"
             and final.get("resumable") is False and final.get("lease",{}).get("held") is False
             and final.get("continuation",{}).get("decision")=="NOT_CONTINUABLE"
             and gate.get("contracts_consumed")==final.get("steps_clean")==final.get("steps_total")
             and type(gate.get("contracts_consumed")) is int and gate["contracts_consumed"]>0
             and handoff.get("state")=="DELIVERED_NOT_CONSUMED"
             and type(handoff.get("comment_id")) is int and handoff["comment_id"]>0
             and handoff.get("body_sha256")==hashlib.sha256(body.encode()).hexdigest()
             and material.get("receipt_sha256")==hashlib.sha256((canonical(original)+"\n").encode()).hexdigest()
             and material.get("local_mandate")==source and material.get("execution_id")==eid
             and material.get("head_sha")==run["head_sha"] and str(material.get("run_id"))==str(run["id"])
             and material.get("scope")==gate["scope"] and material.get("next_action")==gate["next_action"]
             and material.get("contracts_consumed")==gate["contracts_consumed"]
             and material.get("parent_completion_attested") is True
             and material.get("global_completion_attested") is False
             and material.get("effect_authority") is False and not material.get("program"))
        return {"source_mandate":source,"target_mandate":mandate,"source_run_id":str(run["id"]),
                "archive_digest":artifact["digest"],"execution_id":eid,
                "exit_comment_id":handoff["comment_id"],"exit_body":body,
                "receipt_sha256":material["receipt_sha256"],
                "disposition":"CLOSED_DISTINCT_MANDATE_NOT_INHERITED",
                "historical_approvals_transfer":False,"effect_authority":False}
    except (KeyError,TypeError,ValueError,UnicodeError,zipfile.BadZipFile) as exc:
        raise ValueError(code) from exc


def read_program_recovery_archive(archive,artifact,run,exit_material,predecessor,program_binding,mandate,*,include_receipt=False,verified_legacy_history=None):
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
         )
    if predecessor.get("legacy_terminal") is True:
        # A closed legacy carrier is prior evidence only, never a synthetic
        # program stage. A linked archive requires the complete original
        # lineage from the existing authenticated history consolidator.
        expected_history={**verified, **({"verified_terminal_archive_gaps":proof["verified_terminal_archive_gaps"]}
                          if proof.get("verified_terminal_archive_gaps") else {})}
        legacy_history_verified=False
        if verified_legacy_history is not None:
            need(isinstance(verified_legacy_history,list) and bool(verified_legacy_history))
            # Reuse the carrier's one cumulative chain validator; a terminal
            # proof alone cannot stand in for its authenticated predecessors.
            consolidate=runpy.run_path(str(Path(__file__).with_name("runner.py")))["consolidate_recovery_archives"]
            try:
                legacy_history_verified=consolidate(verified_legacy_history)==expected_history
            except (RuntimeError,KeyError,TypeError,ValueError) as exc:
                raise ValueError(code) from exc
        need("program_binding" not in proof and "program" not in exit_material
             and predecessor.get("stage_id") is None
             and len(program_binding["predecessors"])==1
             and producer.get("branch")==mandate.get("branch")
             and producer.get("pr_number")==mandate.get("pr_number")
             and (legacy_history_verified or (verified_legacy_history is None
                  and proof.get("prior_archive_digest") is None
                  and proof["ledger_readback"]["inherited_attempts_used"]==0
                  and not proof.get("verified_terminal_archive_gaps")))
             and proof.get("last_failures")=={}
             and exit_material.get("next_action")=="RECOVER_CANONICAL_PARENT_CONTRACT"
             and type(exit_material.get("contracts_consumed")) is int
             and exit_material["contracts_consumed"]>0
             and exit_material.get("terminal_response_allowed") is False)
    else:
        need(source.get("consumer_mandate_sha256")==producer.get("mandate_sha256")
         and source.get("effect_authority") is False
         and source.get("stage_id")==published.get("stage_id")==predecessor.get("stage_id")
         and all(source.get(k)==published.get(k)==program_binding.get(k)
                 for k in ("program_sha256","plan_path","plan_sha256"))
         and source.get("plan_ref")==published.get("plan_ref")
         and published.get("stage_closed")==source.get("closes_stage")
         and (source["stage_id"]==program_binding["stage_id"] or published.get("stage_closed") is True))
    return {**verified,**({"legacy_history_verified":True,
         **({"verified_terminal_archive_gaps":proof["verified_terminal_archive_gaps"]}
            if proof.get("verified_terminal_archive_gaps") else {})}
         if predecessor.get("legacy_terminal") is True and legacy_history_verified else {}),
         "program_transfer":{"target_mandate":mandate,
        "program_binding":program_binding,"predecessor":predecessor,"effect_authority":False},
        **({"receipt":receipt} if include_receipt else {})}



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
