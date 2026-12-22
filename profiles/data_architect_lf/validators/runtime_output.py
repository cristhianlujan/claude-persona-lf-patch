"""Adaptador de ejecución. La autoridad de forma y obligaciones es validate_pack.py."""
import hashlib
import json
import re
import runpy
import sys
from pathlib import Path

LOCAL = object()  # Prueba con ejemplos del paquete. Una ejecución siempre trae su manifiesto.
_pack = runpy.run_path(str(Path(__file__).with_name("validate_pack.py")))


def canonical_sha(payload):
    raw = json.dumps(payload, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
    return hashlib.sha256(raw).hexdigest()


def validate(payload, *, resolved_source_refs=LOCAL, raw_output_sha256=LOCAL):
    """Sin manifiesto es una prueba local. Con manifiesto, una fuente o huella ausente detiene la revisión."""
    local = resolved_source_refs is LOCAL and raw_output_sha256 is LOCAL
    result = {"status": "FAIL", "valid": False, "errors": [], "mode": "LOCAL_EXAMPLE" if local else "EXECUTION"}
    if not local:
        if not isinstance(resolved_source_refs, dict):
            result["errors"].append("EVIDENCE_MANIFEST_INCOMPLETE:resolved_source_refs")
        if not isinstance(raw_output_sha256, str) or not re.fullmatch(r"[0-9a-f]{64}", raw_output_sha256):
            result["errors"].append("EVIDENCE_MANIFEST_INCOMPLETE:raw_output_sha256")
        if result["errors"]:
            return result
    errors = result["errors"]
    try:
        # Solo se acepta una fuente externa cuya huella coincide con su contenido.
        sources = {ref: row for ref, row in ({} if local else resolved_source_refs).items()
                   if isinstance(row, dict) and isinstance(row.get("content"), str) and row["content"].strip()
                   and hashlib.sha256(row["content"].encode()).hexdigest() == row.get("sha256")}
        if not local and canonical_sha(payload) != raw_output_sha256:
            errors.append("SOURCE_SHA_MISMATCH:raw_output")
        errors.extend(_pack["validate"](payload, None if local else sources))
    except (OSError, ValueError, KeyError, TypeError, AttributeError, RecursionError) as exc:
        errors.append(f"PACK_VALIDATION_FAILED:{type(exc).__name__}")
    result.update(status="FAIL" if errors else "PASS", valid=not errors)
    if not errors and not local:
        result["raw_output_sha256"] = raw_output_sha256
    return result


def evaluate(payload, gate):
    """Utilidad mínima del resultado. No sustituye al juez ni al dueño."""
    errors = []
    if gate.get("status") != "PASS" or not gate.get("valid"):
        errors.append("STRUCTURAL_PASS_REQUIRED")
    elif payload["status"] == "READY_FOR_REVIEW":
        if not (payload["findings"] or payload["conditions"] or payload["contributions"]):
            errors.append("USEFUL_RESULT_REQUIRED")
    return {"status": "FAIL" if errors else "PASS", "errors": errors}


if __name__ == "__main__":
    try:
        data = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8")) if len(sys.argv) > 1 else json.load(sys.stdin)
        if isinstance(data, dict) and "evidence_manifest" in data:
            manifest = data["evidence_manifest"] if isinstance(data["evidence_manifest"], dict) else {}
            result = validate(data["candidate"], resolved_source_refs=manifest.get("resolved_source_refs"),
                              raw_output_sha256=manifest.get("raw_output_sha256"))
        else:
            result = validate(data)
    except (KeyError, OSError, ValueError, TypeError, AttributeError, RecursionError) as exc:
        result = {"status": "FAIL", "valid": False, "errors": [type(exc).__name__]}
    print(json.dumps(result, ensure_ascii=False))
    sys.exit(0 if result["valid"] else 1)
