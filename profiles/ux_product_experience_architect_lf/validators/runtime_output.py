"""Validate a read-only UX review. The native reviewer checks source fidelity."""
import json
import sys
import unicodedata
from pathlib import Path

from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parents[1]
SCHEMA = json.loads((ROOT / "schemas/output.schema.json").read_text(encoding="utf-8"))
CHECK = Draft202012Validator(SCHEMA)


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


def validate(payload):
    return result(list(text_errors(payload)) + [f"{e.json_path}: {e.message}" for e in CHECK.iter_errors(payload)])


def evaluate(payload, gate):
    if gate.get("valid") is not True or gate.get("status") != "PASS":
        return result(["Run structural validation and resolve every error first"])
    errors = []
    if len(payload["diagnosis"].split()) < 3:
        errors.append("diagnosis: explain the problem and its impact")
    for group, left, right in (("journey", "observed", "friction"),
                               ("priorities", "action", "acceptance")):
        for i, row in enumerate(payload[group]):
            if row[left].strip().casefold() == row[right].strip().casefold():
                errors.append(f"{group}[{i}]: distinguish {left} from {right}")
    return result(errors)


if __name__ == "__main__":
    try:
        obj = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
        outcome = validate(obj)
        if outcome["valid"]:
            outcome = evaluate(obj, outcome)
    except (OSError, ValueError, IndexError, RecursionError):
        outcome = result(["Provide a readable UTF-8 JSON file"])
    print(json.dumps(outcome))
    sys.exit(0 if outcome["valid"] else 1)
