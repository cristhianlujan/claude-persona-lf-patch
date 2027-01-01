"""PG17 only. Exercise the native pack transports with synthetic deferred receipts."""
import json
from pathlib import Path
import runpy
import subprocess
import sys

from lf_profile_chain_packs import ROOT, encode, load, sha

DATA = ROOT / "profiles/data_architect_lf"
PROGRAM = ROOT / "profiles/programming_analyst_lf"
FIXTURE = DATA / "fixtures/reporte_cargas/input.json"


def evidence(value):
    content = encode(value)
    return {"content": content, "sha256": sha(content)}


def data_review(candidate, ref, result):
    fixture = load(FIXTURE)
    if result != fixture["skill_output"]:
        raise ValueError("Receipt does not describe the fixture under review")
    run = candidate["skill_runs"][0]
    receipt = next(x for x in candidate["evidence_map"] if x["source_ref"] == run["receipt_ref"])
    run.update(receipt_ref=ref, result_status=result["status"])
    finding = next(f for f in candidate["findings"] if f["kind"] == "DOUBLE_COUNT")
    finding["source_refs"].append(ref)
    finding["skill_finding_refs"] = [f["id"] for f in result["findings"] if f["kind"] == finding["kind"]]
    receipt["source_ref"] = ref
    receipt["supports"].append(finding["id"])
    sources = {ref: evidence(result)}
    for name, fact in fixture["facts"].items():
        key = "fixtures/reporte_cargas/input.json#/facts/" + name
        sources[key] = evidence({"business": fixture["business"], **fact})
    return sources


def programming_review(candidate, ref, result):
    pending = next(item for item in result["findings"] if item["kind"] == "PENDIENTE")
    candidate["evidence_map"].insert(0, {
        "source_ref": ref, "business": candidate["business"], "state": "RECIBO",
        "quote": "Ficha sha256 " + result["ficha_sha256"] + ".", "supports": ["FICHA", "SIN_RUTA", "R3"],
    })
    candidate["findings"].insert(0, {
        "id": "SIN_RUTA", "claim": "DECISION_PENDIENTE", "statement": "Falta la ruta de la pantalla.",
        "who_notices": pending["owner"], "materiality": "HIGH", "source_refs": [ref],
    })
    requirement = next(item for item in candidate["requirements"] if item["id"] == "R3")
    requirement["finding_refs"].append("SIN_RUTA")
    requirement["source_refs"].append(ref)
    delivery = next(item for item in candidate["delivery"] if requirement["id"] in item["requirement_refs"])
    if delivery["readiness"] != "BLOCKED":
        raise ValueError("Pending screen route must not be ready for programming")
    delivery["waiting_for"] = "La parte S1 y la ruta de la pantalla."
    # The programming pack validates schema, rules and raw digest. Attribution
    # to this exact ficha and its pending count is checked by the SQL consumer.
    return {ref: evidence(result)}


def qualify(receipt):
    packs = {"DATA_IMPACT_REVIEW": (DATA, data_review), "PROGRAMMING_ANALYSIS_LF": (PROGRAM, programming_review)}
    code = receipt["skill_code"]
    pack, build = packs[code]
    result = receipt["result"]["result"]
    if (receipt["status"] != "COMPLETED" or receipt["effect_authorized"] is not False
            or receipt["result"]["skill_code"] != code or result["skill_code"] != code
            or receipt["result"]["schema_version"] != "LF_SKILL_NATIVE_REVIEW_OUTPUT_V1"
            or not receipt["receipt_ref"].startswith("SKILLRUN:" + receipt["skill_run_id"] + ":")):
        raise ValueError("Invalid deferred receipt")
    ref = "supabase://public.lf_skill_invocation_v1/" + receipt["skill_run_id"]
    binding = load(pack / "contracts/runtime_binding.json")
    spec = binding["canonical_validator"]
    utility = binding["semantic_utility"]
    if ((spec["path"], spec["callable"], spec["transport"]) != ("validators/runtime_output.py", "validate", "STDIN_JSON")
            or (utility["path"], utility["callable"]) != (spec["path"], "evaluate")):
        raise ValueError("Native review binding drift")
    candidate = load(pack / "examples/good_output.json")
    sources = build(candidate, ref, result)
    digest = sha(encode(candidate))
    runtime = pack / spec["path"]

    def validate(raw, manifest):
        envelope = {"candidate": candidate, "evidence_manifest": {
            "raw_output_sha256": raw, "resolved_source_refs": manifest}}
        process = subprocess.run([sys.executable, "-B", str(runtime)], input=encode(envelope),
                                 capture_output=True, text=True, timeout=6)
        gate = json.loads(process.stdout)
        if process.returncode != (0 if gate["valid"] else 1):
            raise ValueError("Validator returned an inconsistent exit code")
        return gate

    gate = validate(digest, sources)
    if not gate["valid"] or runpy.run_path(str(runtime))["evaluate"](candidate, gate)["status"] != "PASS":
        raise ValueError(gate)
    if "SOURCE_SHA_MISMATCH:raw_output" not in validate("0" * 64, sources)["errors"]:
        raise ValueError("Native raw digest mismatch accepted")
    if pack == DATA:
        missing = validate(digest, {k: row for k, row in sources.items() if k != ref})
        if "SKILL_RUN_UNRESOLVED:0" not in missing["errors"]:
            raise ValueError("Missing data receipt accepted")
    return {"candidate": candidate, "native": gate, "sha": digest}


if __name__ == "__main__":
    request = json.load(sys.stdin)
    if request == {"prepare": "DATA_IMPACT_REVIEW"}:
        print(encode(load(FIXTURE)["skill_output"]))
    else:
        print(encode(qualify(request["receipt"])))
