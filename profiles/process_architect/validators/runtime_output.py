"""Native adapter. The pack remains the authority for shape, graph and sources."""
import json
from pathlib import Path
import runpy
import sys
import unicodedata

_pack = runpy.run_path(str(Path(__file__).with_name("validate_pack.py")))


def text_issues(value, path="$"):
    if isinstance(value, dict):
        for key, item in value.items():
            yield from text_issues(item, f"{path}.{key}")
    elif isinstance(value, list):
        for i, item in enumerate(value):
            yield from text_issues(item, f"{path}[{i}]")
    elif isinstance(value, str):
        visible = any(c.isalnum() and "FILLER" not in unicodedata.name(c, "")
                      for c in value)
        if not visible:
            yield f"NO_VISIBLE_CONTENT:{path}"


def validate(payload):
    errors = list(text_issues(payload))
    try:
        errors.extend(_pack["validate"](payload))
    except (OSError, ValueError, KeyError, TypeError, RecursionError) as exc:
        errors.append(f"PACK_VALIDATION_FAILED:{type(exc).__name__}")
    return {"status": "FAIL" if errors else "PASS", "valid": not errors, "errors": errors}


def evaluate(payload, gate):
    """Check usefulness without claiming independent review or business approval."""
    errors = []
    if gate.get("status") != "PASS" or not gate.get("valid"):
        errors.append("STRUCTURAL_PASS_REQUIRED")
    elif payload["status"] == "READY_FOR_REVIEW":
        if not any("process.as_is" in e["supports"] for e in payload["evidence_map"]):
            errors.append("AS_IS_EVIDENCE_REQUIRED")
        if not payload["verification_plan"]:
            errors.append("VERIFICATION_PLAN_REQUIRED")
    elif not payload["risks"] or payload["handoffs"]:
        errors.append("RETURN_REASON_AND_SUSPENDED_HANDOFF_REQUIRED")
    return {"status": "FAIL" if errors else "PASS", "errors": errors}


if __name__ == "__main__":
    try:
        result = validate(json.loads(Path(sys.argv[1]).read_text(encoding="utf-8")))
    except (IndexError, OSError, ValueError, RecursionError) as exc:
        result = {"status": "FAIL", "valid": False, "errors": [type(exc).__name__]}
    print(json.dumps(result))
    sys.exit(0 if result["valid"] else 1)
