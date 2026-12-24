#!/usr/bin/env python3
"""Comprobación local común del paquete. Lo instala el motor de perfiles; no se edita por perfil."""
import json
import runpy
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read(rel):
    return json.loads((ROOT / rel).read_text(encoding="utf-8"))


def check_case(row, validate):
    """Un ejemplo correcto debe pasar y uno defectuoso debe rechazarse."""
    accepted = validate(read(row["output_ref"]))["valid"]
    return accepted is (row["kind"] != "NEGATIVE_OUTPUT")


def main():
    errors = []
    try:
        binding = read("contracts/runtime_binding.json")
        for key in ("canonical_validator", "semantic_utility"):
            if not (ROOT / binding[key]["path"]).is_file():
                errors.append("BINDING_UNRESOLVED:" + key)
        validate = runpy.run_path(str(ROOT / binding["canonical_validator"]["path"]))["validate"]
        if (ROOT / "manifest.json").is_file():
            manifest = read("manifest.json")
            errors += ["MISSING_FILE:" + rel for rel in manifest.get("required_files", []) if not (ROOT / rel).is_file()]
        if not validate(read(binding["adversarial_suite"]["base_example"]))["valid"]:
            errors.append("BASE_EXAMPLE_REJECTED")
        if (ROOT / "evals/eval_matrix.json").is_file():
            rows = read("evals/eval_matrix.json").get("example_quality", [])
            errors += ["CASE_FAILED:" + row["case_id"] for row in rows if not check_case(row, validate)]
    except Exception as exc:
        errors.append("PACK_UNREADABLE:" + type(exc).__name__)
    print(json.dumps({"status": "FAIL" if errors else "PASS", "errors": errors}, ensure_ascii=False))
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
