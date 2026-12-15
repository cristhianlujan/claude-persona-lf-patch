"""Bind real isolated CI outputs into a candidate handoff, not a D03 verdict.

The existing Actions reader supplies the provider-bound readbacks and the
existing Harness consumer checks each receipt. No normative fact, execution,
provider authority, independent review or durable Ledger row is created here.
"""
import copy
import json
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "sandbox/lf_contract_gate_test/transversal_assets"
sys.path[:0] = [str(ASSETS / "sandbox_construction"), str(ASSETS / "capability_selector")]
from native_evaluation_consumer import consume_ci_specialized_receipt, prepare_judgment_anchor
from native_evaluation_plan_check import digest, require

DECLARATION = Path(__file__).with_suffix(".json")


def bind_readbacks(declaration, readback, *, repository, head, run, attempt):
    """Use the declared outputs and their actual canonical receipts."""
    require(declaration["schema_version"] == "saly-p5-ci-binding-candidate/v1"
            and declaration["scope"] == "PUBLIC_SOURCE_SANDBOX_NON_EFFECT"
            and declaration["effect_authority"] is False,
            "P5_BINDING_SCOPE_INVALID")
    handoff = declaration["normative_handoff"]
    require(handoff["state"] == "CANDIDATE_ONLY"
            and handoff["normative_fact_material"] is None
            and all(handoff[k] is False for k in
                    ("native_execution_attested", "ledger_anchor", "independent_review")),
            "P5_BINDING_AUTHORITY_INVALID")
    require(readback["ledger_anchor"] is False and readback["independent_review"] is False,
            "P5_BINDING_SCOPE_INVALID")
    outputs = declaration["required_outputs"]
    require(isinstance(outputs, list) and len(outputs) > 0
            and len({o["output_code"] for o in outputs}) == len(outputs)
            and len({o["job_name"] for o in outputs}) == len(outputs),
            "P5_BINDING_DECLARATION_INVALID")
    observed = []
    jobs, artifacts = set(), set()
    for spec in outputs:
        row = readback
        for key in spec["readback_path"]:
            row = row[key]
        require(isinstance(row, dict), "P5_BINDING_OUTPUT_ABSENT")
        receipt = row["receipt"]
        verified = consume_ci_specialized_receipt(
            receipt, repository=repository, head_sha=head, run_id=run,
            job_name=spec["job_name"], marker=spec["marker"])
        require(verified == row["consumed"]
                and verified["state"] == "ISOLATED_CI_RECEIPT_VERIFIED"
                and verified["native_execution_attested"] is False
                and verified["effect_authority"] is False
                and receipt["source"] == "EXACT_SHA_ARTIFACT"
                and receipt.get("archive_bytes_verified") is True
                and receipt.get("archive_member") == spec["artifact_prefix"] + ".json"
                and receipt["run_attempt"] == attempt
                and receipt["artifact"]["name"] == spec["artifact_prefix"] + "-a" + str(attempt) + "-" + head,
                "P5_BINDING_RECEIPT_MISMATCH")
        payload = receipt["payload"]
        require(all(type(payload.get(k)) is type(v) and payload.get(k) == v
                    for k, v in spec["required_payload"].items()),
                "P5_BINDING_OUTPUT_MISMATCH")
        job, artifact = receipt["job_id"], receipt["artifact"]["artifact_id"]
        require(job not in jobs and artifact not in artifacts, "P5_BINDING_DUPLICATE_PRODUCER")
        jobs.add(job)
        artifacts.add(artifact)
        # An isolated CI receipt must fail the existing specialized judgment
        # anchor preparer; it is not a native evaluation receipt candidate.
        refusal = prepare_judgment_anchor(receipt_candidate=receipt,
            trusted_route={}, trusted_provider_readback={})
        require(refusal["state"] == "UNDETERMINED"
                and refusal["code"] == "LEDGER_CANDIDATE_INVALID"
                and refusal["persisted"] is False,
                "P5_BINDING_UNAUTHORIZED_ANCHOR")
        observed.append({"output_code": spec["output_code"],
                         "source_ref": verified["source_ref"],
                         "payload_sha256": verified["payload_sha256"],
                         "job_id": job, "artifact_id": artifact,
                         "archive_digest": receipt["artifact"]["archive_digest"],
                         "archive_bytes_verified": True,
                         "evidence_class": "ISOLATED_CI_TEST"})
    material = {"schema_version": declaration["schema_version"],
                "scope": declaration["scope"], "declaration_sha256": digest(declaration),
                "repository": repository, "head_sha": head, "run_id": run,
                "run_attempt": attempt, "outputs": observed,
                "state": "CI_OUTPUTS_BOUND_CANDIDATE",
                "normative_handoff": copy.deepcopy(handoff),
                "effect_authority": False}
    return {**material, "binding_sha256": digest(material)}


def check_negatives(declaration, readback, context):
    def denied(change):
        d, r, c = copy.deepcopy((declaration, readback, context))
        change(d, r, c)
        try:
            bind_readbacks(d, r, **c)
        except (ValueError, TypeError, KeyError, AttributeError):
            return
        raise AssertionError("P5_BINDING_NEGATIVE_ACCEPTED")
    cases = (
        lambda d, r, c: r.update(visual_qualification=None),
        lambda d, r, c: r["visual_qualification"].update(receipt=r["receipt"]),
        lambda d, r, c: c.update(head="0" * 40),
        lambda d, r, c: c.update(run=c["run"] + 1),
        lambda d, r, c: c.update(attempt=c["attempt"] + 1),
        lambda d, r, c: r["receipt"]["payload"].update(effect_authority=True),
        lambda d, r, c: d["required_outputs"].append(d["required_outputs"][0]),
        lambda d, r, c: d["normative_handoff"].update(normative_fact_material={"invented": True}),
        lambda d, r, c: r.update(ledger_anchor=True),
        lambda d, r, c: r["visual_qualification"]["consumed"].update(native_execution_attested=True),
        lambda d, r, c: r["visual_qualification"]["receipt"]["artifact"].update(artifact_id=r["receipt"]["artifact"]["artifact_id"]),
        lambda d, r, c: r["receipt"].pop("archive_bytes_verified"),
        lambda d, r, c: r["visual_qualification"]["receipt"].update(archive_member="saly-p5-recorder.json"),
    )
    for case in cases:
        denied(case)
    return len(cases)


def main():
    path = Path(sys.argv[1])
    declaration = json.loads(DECLARATION.read_text())
    readback = json.loads(path.read_text())
    context = dict(repository=os.environ["GITHUB_REPOSITORY"], head=os.environ["HEAD_SHA"],
                   run=int(os.environ["GITHUB_RUN_ID"]), attempt=int(os.environ["GITHUB_RUN_ATTEMPT"]))
    candidate = bind_readbacks(declaration, readback, **context)
    count = check_negatives(declaration, readback, context)
    require(candidate == bind_readbacks(declaration, readback, **context),
            "P5_BINDING_REPLAY_MISMATCH")
    readback["binding_candidate"] = candidate
    path.write_text(json.dumps(readback, sort_keys=True))
    print("PASS_P5_DECLARATIVE_CI_BINDING=" + str(len(candidate["outputs"])))
    print("PASS_P5_BINDING_NEGATIVES=" + str(count))
    print("P5_BINDING_CANDIDATE_SHA256=" + candidate["binding_sha256"])
    print("D03_NORMATIVE_MATERIAL_NOT_ISSUED effect_authority=false ledger_anchor=false")


if __name__ == "__main__":
    main()
