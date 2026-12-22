"""Comprueba archivos, JSON, esquemas y ejemplos del paquete. No es una aprobación."""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "runtime"))
from review import execute  # noqa: E402

TYPES = {"object": dict, "array": list, "string": str, "integer": int, "boolean": bool, "null": type(None)}


def shape(rule, value, path="$"):
    declared = rule.get("type")
    if declared:
        names = declared if isinstance(declared, list) else [declared]
        if not any(isinstance(value, TYPES[n]) and not (n == "integer" and isinstance(value, bool)) for n in names):
            return [f"TYPE:{path}"]
    errors = []
    if "enum" in rule and value not in rule["enum"]:
        errors.append(f"ENUM:{path}")
    if isinstance(value, dict):
        props = rule.get("properties", {})
        errors += [f"MISSING:{path}.{k}" for k in rule.get("required", []) if k not in value]
        if rule.get("additionalProperties") is False:
            errors += [f"EXTRA:{path}.{k}" for k in value if k not in props]
        for key in value.keys() & props.keys():
            errors += shape(props[key], value[key], f"{path}.{key}")
    elif isinstance(value, list):
        if len(value) < rule.get("minItems", 0):
            errors.append(f"MIN_ITEMS:{path}")
        for i, item in enumerate(value):
            errors += shape(rule.get("items", {}), item, f"{path}[{i}]")
    return errors


def main():
    errors = []
    manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
    present = {str(p.relative_to(ROOT)) for p in ROOT.rglob("*") if p.is_file() and "__pycache__" not in p.parts}
    errors += [f"MISSING_FILE:{f}" for f in sorted(set(manifest["files"]) - present)]
    errors += [f"UNDECLARED_FILE:{f}" for f in sorted(present - set(manifest["files"]))]
    docs = {}
    for name in sorted(f for f in present if f.endswith(".json")):
        try:
            docs[name] = json.loads((ROOT / name).read_text(encoding="utf-8"))
        except ValueError:
            errors.append(f"INVALID_JSON:{name}")
    if not errors:
        for name in ("reporte_cargas", "portal_equipos", "cambio_tabla", "abono_saly"):
            source, saved = docs[f"fixtures/{name}.json"], docs[f"examples/{name}_output.json"]
            errors += [f"{name}:{e}" for e in shape(docs["schemas/input.schema.json"], source)]
            errors += [f"{name}_output:{e}" for e in shape(docs["schemas/output.schema.json"], saved)]
            if execute(source) != saved:
                errors.append(f"EXAMPLE_DRIFT:{name}")
        errors += [f"blocked_output:{e}" for e in shape(docs["schemas/output.schema.json"], docs["examples/blocked_output.json"])]
    print(json.dumps({"status": "FAIL" if errors else "PASS", "errors": errors}, ensure_ascii=False))
    return bool(errors)


if __name__ == "__main__":
    sys.exit(main())
