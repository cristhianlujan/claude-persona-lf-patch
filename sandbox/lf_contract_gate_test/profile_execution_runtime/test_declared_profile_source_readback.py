"""First repository source family; deterministic negatives, PG17 carrier.

The database fixture supplies the sealed occurrence and declaration; this
script reads the source bytes at the exact checkout commit. It never writes
a receipt or grants authority. The existing PG17 Ledger fixture does that.
"""
import copy
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from scripts.lf_profile_native_context import declared_profile_source_readback


def run_cases(prepared, binding, source, digest, reader):
    base = dict(prepared=prepared, binding=binding, output_code="PROFILE_REPOSITORY_SOURCE",
                source=source, expected_digest=digest, read_blob=reader)
    positive = declared_profile_source_readback(**base)
    assert positive["validation"]["verdict"] == "PASS", positive["validation"]
    assert positive["producer_readback"]["occurrence"] == prepared["occurrence"]
    foreign = {**source, "execution_id": "OTHER"}
    pin_drift = {**source, "source_revision_required": "0" * 40}
    wrong_binding = {**binding, "event_contract_sha256": "0" * 64}
    wrong_occ = copy.deepcopy(prepared)
    wrong_occ["occurrence_binding"]["phase"] = "REUSED"
    undeclared = {**binding, "normative_outputs": []}
    cases = (
        {"read_blob": lambda *_: None},
        {"expected_digest": "sha256:" + "0" * 64},
        {"source": foreign},
        {"source": pin_drift},
        {"binding": wrong_binding},
        {"prepared": wrong_occ},
        {"binding": undeclared},
    )
    negatives = [declared_profile_source_readback(**{**base, **delta}) for delta in cases]
    for result in negatives:
        assert result["validation"]["verdict"] == "FAIL" and result["producer_readback"] is None, result
        assert result["validation"]["failure_count"] >= 1
        assert not result["validation"]["domains_not_run"]
    return {"positive": positive, "negatives": negatives}


def pg17():
    context = json.loads(os.environ["LF_SRCR_SOURCE_INPUT"])
    source = context["source"]
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    assert source["source_revision_required"] == head, "fixture source pin drift"
    path = source["target_path"]
    pinned = subprocess.check_output(["git", "show", f"{head}:{path}"], cwd=ROOT)
    digest = "sha256:" + hashlib.sha256(pinned).hexdigest()
    ref = f"github://{source['target_repo']}@{head}/{path}"

    def reader(execution, locator):
        if execution != source["execution_id"] or locator != ref:
            return None
        return (ROOT / path).read_bytes()

    output = run_cases(context["prepared"], context["binding"], source, digest, reader)
    print(json.dumps({**output, "provider_ref": ref}, separators=(",", ":")))


def local():
    pin = "a" * 64
    source = dict(execution_id="E", target_repo="fixture/repo",
                  source_revision_required="b" * 40, target_path="profiles/example/SKILL.md")
    pins = dict(operation_revision_sha256=pin, step_contract_sha256=pin, event_contract_sha256=pin)
    prepared = dict(occurrence_binding={"phase": "PREPARED"}, receipt_sha256=pin,
                    occurrence=dict(schema_version="LF_HARNESS_OCCURRENCE_BINDING_V1",
                                    execution_id="E", event_id="EV", effect_scope="NO_EFFECT", **pins))
    binding = dict(state="DECLARATION_VERIFIED", effect_authority=False,
                   producer_definition_sha256=pin, **pins,
                   normative_outputs=[dict(output_code="PROFILE_REPOSITORY_SOURCE",
                       fact_resolver_refs={"source_repository_binding_valid": "fixture/readback"},
                       resolver_id="LF_GITHUB_SOURCE_READBACK_V1",
                       material_source=dict(mode="VERIFIED_LEDGER_READBACK", gate_code="G",
                                            receipt_kind="SOURCE_PRODUCER_READBACK", subject_type="O"))])
    raw = b"canonical profile entrypoint"
    ref = "github://fixture/repo@" + "b" * 40 + "/profiles/example/SKILL.md"
    result = run_cases(prepared, binding, source, "sha256:" + hashlib.sha256(raw).hexdigest(),
                       lambda e, r: raw if (e, r) == ("E", ref) else None)
    print("LF_SRCR_SOURCE_PRODUCER_LOCAL_PASS cases=" + str(1 + len(result["negatives"])))


if __name__ == "__main__":
    pg17() if "--pg17" in sys.argv else local()
