"""Validate the native verdict separately from the operational claim."""
import hashlib
import json
from pathlib import Path
import sys
import unicodedata

from jsonschema import Draft202012Validator

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from evaluate_lineage import evaluate as check_sources
from validate_routing import validate_routing
from trusted_ref_resolver import ServerEvidenceResolver

SCHEMA = json.loads((HERE.parent / "schemas/output.schema.json").read_text(encoding="utf-8"))
SHAPE = Draft202012Validator(SCHEMA)


def visible(value):
    return isinstance(value, str) and any(
        c.isalnum() and "FILLER" not in unicodedata.name(c, "") for c in value
    )


def text_errors(obj, path="$"):
    if isinstance(obj, dict):
        for key, item in obj.items():
            yield from text_errors(item, f"{path}.{key}")
    elif isinstance(obj, list):
        for i, item in enumerate(obj):
            yield from text_errors(item, f"{path}[{i}]")
    elif isinstance(obj, str) and not visible(obj):
        yield "EMPTY_TEXT:" + path


def result(errors):
    return {"valid": not errors, "status": "FAIL" if errors else "PASS",
            "errors": sorted(set(errors))}


def positive_errors(payload, resolved_source_refs=None):
    # Neither an Issue nor a model chooses the resolver or relaxes receipt requirements.
    case = payload.get("lineage_case")
    if not isinstance(case, dict) or case.get("claim") != payload["claim"]:
        return ["BOUND_LINEAGE_CASE_REQUIRED"]
    resolver = ServerEvidenceResolver(resolved_source_refs)
    sources = case.get("sources")
    if not isinstance(sources, list) or not sources or not all(
        isinstance(s, dict) and s.get("required") is True for s in sources
    ):
        return ["REQUIRED_SOURCES_MISSING"]
    refs = {s["ref"] for s in sources}
    authority = {s["ref"] for s in sources if s.get("authority") is True}
    errors = []
    if refs != set(payload["source_readbacks"]) or authority != set(payload["authority_reads"]):
        errors.append("SOURCE_UNIVERSE_MISMATCH")
    binding = payload["revision_binding"]
    if binding.get("match") is not True or binding.get("expected") != resolver.head or binding.get("observed") != resolver.head:
        errors.append("REVISION_MISMATCH")
    rows = payload["evidence_map"]
    if not all(isinstance(row, dict) for row in rows) or {row.get("source_ref") for row in rows} != refs:
        errors.append("EVIDENCE_MAP_MISMATCH")
    else:
        for row in rows:
            if resolver.resolve(row["source_ref"])["sha256"] != row.get("sha256"):
                errors.append("EVIDENCE_DIGEST_MISMATCH")
    if payload["status"] == "PASS_WITH_RESTRICTIONS" and not payload.get("restrictions"):
        errors.append("RESTRICTIONS_REQUIRED")
    if payload["blocking_codes"] or payload["next_gate"] != "QUALITY_PACK":
        errors.append("POSITIVE_ROUTE_CONFLICT")
    if case.get("activation_path") != payload["routing"]["activation_path"]:
        errors.append("ACTIVATION_MISMATCH")
    if not errors:
        checked = check_sources(dict(case, provenance_required=True, artifact_required=True), resolver)
        if checked["status"] != "PASS_EVIDENCE_LINEAGE":
            errors.extend(checked["blocking_codes"] + checked["readback_codes"] + ["LINEAGE_NOT_VERIFIED"])
    return errors


def validate(payload, resolved_source_refs=None, raw_output_sha256=None):
    errors = list(text_errors(payload))
    if raw_output_sha256 is not None and raw_output_sha256 != hashlib.sha256(json.dumps(
            payload, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()).hexdigest():
        errors.append("SOURCE_SHA_MISMATCH:raw_output")
    errors.extend("SCHEMA:" + e.json_path for e in SHAPE.iter_errors(payload))
    if not isinstance(payload, dict):
        return result(errors)
    extra = set(payload) - set(SCHEMA["properties"]) - {"lineage_case", "restrictions"}
    if extra:
        errors.append("UNKNOWN_OUTPUT_FIELD")
    if errors:
        return result(errors)
    status = payload["status"]
    errors.extend(validate_routing(status, payload["routing"]))
    if not payload["authority_reads"] or not all(map(visible, payload["authority_reads"])):
        errors.append("AUTHORITY_READS_REQUIRED")
    if not visible(payload["revision_binding"].get("expected")):
        errors.append("EXPECTED_REVISION_REQUIRED")
    reconciliation = payload["structural_identifier_reconciliation"]
    if not isinstance(reconciliation.get("required"), bool) or not visible(reconciliation.get("result")):
        errors.append("IDENTIFIER_RECONCILIATION_REQUIRED")
    if status in ("RETURN_TO_SOURCE_FOR_READBACK", "BLOCK_PIPELINE"):
        if not payload["blocking_codes"] or not all(map(visible, payload["blocking_codes"])):
            errors.append("BLOCKING_REASON_REQUIRED")
        if payload["next_gate"] != payload["routing"]["resolution_target"]:
            errors.append("RECOVERY_ROUTE_MISMATCH")
    elif not errors:
        try:
            errors.extend(positive_errors(payload, resolved_source_refs))
        except (ValueError, TypeError, KeyError, RuntimeError, AttributeError, OSError, RecursionError):
            errors.append("SOURCE_VERIFICATION_FAILED")
    return result(errors)


def evaluate(payload, gate):
    if gate.get("valid") is not True or gate.get("status") != "PASS":
        return result(["STRUCTURAL_PASS_REQUIRED"])
    if payload["status"].startswith("PASS") and not payload["evidence_map"]:
        return result(["EVIDENCE_MAP_REQUIRED"])
    if len(payload["claim"].split()) < 3:
        return result(["SPECIFIC_CLAIM_REQUIRED"])
    return result([])


if __name__ == "__main__":
    try:
        obj = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8")) if len(sys.argv) > 1 else json.load(sys.stdin)
        manifest = {}
        if isinstance(obj, dict) and set(obj) == {"candidate", "evidence_manifest"}:  # sobre del ejecutor común
            obj, manifest = obj["candidate"], obj["evidence_manifest"] or {}
        outcome = validate(obj, **{k: manifest[k] for k in ("resolved_source_refs", "raw_output_sha256") if k in manifest})
        if outcome["valid"]:
            outcome = evaluate(obj, outcome)
    except (OSError, ValueError, TypeError, IndexError, RecursionError):
        outcome = result(["INVALID_INPUT"])
    print(json.dumps(outcome))
    sys.exit(0 if outcome["valid"] else 1)
