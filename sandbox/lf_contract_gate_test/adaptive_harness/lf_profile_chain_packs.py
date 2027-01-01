"""Run the pinned skill and the profile's native validator against local, synthetic inputs."""

import hashlib
import json
from pathlib import Path
import runpy
import sys

ROOT = Path(__file__).resolve().parents[3]
SKILL = ROOT / "skills/lf_process_flow_map"
PROFILE = ROOT / "profiles/process_architect"
REPORT = ROOT / "sandbox/lf_contract_gate_test/transversal_assets/validation_report/validation_report.py"
ValidationReport = runpy.run_path(str(REPORT))["ValidationReport"]


def encode(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def sha(text):
    return hashlib.sha256(text.encode()).hexdigest()


def load(path):
    return json.loads(path.read_text(encoding="utf-8"))


def map_skill(scope, description):
    fixture = load(SKILL / "fixtures/happy_path/input.json")
    fixture.update(module_code=scope["module_code"], entity_type=scope["entity_type"])
    fixture["screens"][0]["descripcion"] = description
    fixture["transitions"][0]["entity_type"] = fixture["entity_type"]
    for ref, collection in zip(fixture["source_refs"], ("screens", "transitions"), strict=True):
        ref["sha256"] = sha(encode(fixture[collection]))
    execute = runpy.run_path(str(SKILL / "runtime/map.py"))["execute"]
    result = execute(fixture)
    report = ValidationReport(["map", "authority", "sources"], name="lf-map")
    report.check("map", result.get("status") == "MAP_READY_WITH_FINDINGS", "UNEXPECTED_MAP")
    report.check("authority", result.get("no_write") is True, "WRITE_BOUNDARY")
    report.check("authority", result.get("production_verified") is False, "PRODUCTION_CLAIM")
    report.check("sources", result.get("source_refs") == fixture["source_refs"], "SOURCE_DRIFT")
    report.raise_if_failed()
    return result


def consume(receipt):
    # Consume the actual returned value, never reuse the request or a later snapshot.
    output = receipt["output"]
    reference = "supabase://public.lf_skill_invocation_v1/" + receipt["skill_run_id"]
    candidate = load(PROFILE / "examples/good_output.json")
    candidate["business"] = "LF"
    candidate["process"]["as_is"] = output["screens"][0]["description"]
    # Reuse the graph shape with a separate LF fixture. The original example's
    # business-specific references must never be carried into this case.
    policy_ref = "fixture://LF/loading-policy"
    policy = {
        "business": "LF", "execution_authority": "NONE", "source_revision": "TEST-1",
        "owner_role": candidate["process"]["owner_role"],
        "facts": {"RULE": "Revisar manualmente el formato válido y la huella nueva. "
                         "Devolver duplicados sin efectos. Ante ambigüedad revisa una persona.",
                  "METRIC": "Faltan mediciones de revisión manual y tiempos."},
    }
    candidate["process"]["decisions"][0]["rule_ref"] = policy_ref
    candidate["evidence_map"] = [{"source_ref": policy_ref,
                                  "supports": ["process.decisions", "process.transitions",
                                               "process.metrics", "scenarios"]}]
    candidate["evidence_map"].append({"source_ref": reference, "supports": ["process.as_is"]})
    candidate["risks"].extend(output["findings"])
    binding = load(PROFILE / "contracts/runtime_binding.json")["canonical_validator"]
    if binding["path"] != "validators/runtime_output.py" or binding["callable"] != "validate":
        raise ValueError("Native binding drift")
    native = runpy.run_path(str(PROFILE / binding["path"]))
    content = encode(output)
    sources = {reference: {"content": content, "sha256": sha(content)}}
    sources[policy_ref] = {"content": encode(policy), "sha256": sha(encode(policy))}
    # The native digest is over compact sorted JSON. The ledger hashes PG jsonb::text.
    gate = native["validate"](candidate, resolved_source_refs=sources, raw_output_sha256=sha(encode(candidate)))
    missing = native["validate"](candidate, resolved_source_refs={policy_ref: sources[policy_ref]})
    report = ValidationReport(["native", "trace", "negative"], name="lf-map-profile")
    report.check("native", gate.get("valid") is True, "INVALID_PROFILE", gate.get("errors"))
    report.check("trace", gate.get("raw_output_sha256") == sha(encode(candidate)), "OUTPUT_DRIFT")
    report.check("negative", missing.get("valid") is False and any(
        error.startswith("EVIDENCE_SOURCE_UNRESOLVED:") for error in missing.get("errors", [])
    ), "UNRESOLVED_RECEIPT_ACCEPTED")
    report.raise_if_failed()
    if native["evaluate"](candidate, gate)["status"] != "PASS":
        raise ValueError("Native profile review failed")
    return {"candidate": candidate, "native": gate, "missing_source": missing["status"]}


if __name__ == "__main__":
    payload = json.load(sys.stdin)
    if "receipt" in payload:
        print(encode(consume(payload["receipt"])))
    else:
        print(encode(map_skill(payload["scope"], payload["description"])))
