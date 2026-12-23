"""Comprueba archivos, esquemas y pruebas del paquete. No es una aprobación."""
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "evals"))
from walk import walk  # noqa: E402


def main():
    manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
    present = {p.relative_to(ROOT).as_posix() for p in ROOT.rglob("*") if p.is_file() and "__pycache__" not in p.parts}
    errors = [f"FILE_SET_MISMATCH:{p}" for p in sorted(present ^ set(manifest["files"]))]
    schema = json.loads((ROOT / "schemas/output.schema.json").read_text(encoding="utf-8"))
    for path in sorted((ROOT / "fixtures").glob("*.json")):
        result = walk(json.loads(path.read_text(encoding="utf-8")))
        if sorted(result) != sorted(schema["required"]) or result["status"] not in schema["properties"]["status"]["enum"]:
            errors.append(f"OUTPUT_SHAPE:{path.stem}")
        if result["status"] != "ANALYSIS_READY":
            errors.append(f"FIXTURE_NOT_CLOSED:{path.stem}")
    if subprocess.run([sys.executable, "-B", str(ROOT / "evals/run.py")], capture_output=True).returncode:
        errors.append("LOCAL_EVALS_FAILED")
    print(json.dumps({"status": "FAIL" if errors else "PASS", "errors": errors}, ensure_ascii=False))
    return bool(errors)


if __name__ == "__main__":
    sys.exit(main())
