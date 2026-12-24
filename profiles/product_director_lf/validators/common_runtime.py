#!/usr/bin/env python3
"""Validador común de resultados. Lo instala el motor de perfiles; no se edita por perfil.

Lo propio de cada perfil vive en datos: contracts/runtime_binding.json y contracts/output_rules.json.
Si el perfil ya tenía un validador, se declara en binding.wrapped_validator y sigue mandando sobre su dominio.
Comprueba forma y obligaciones. No juzga la calidad ni aprueba el resultado.
"""
import hashlib
import importlib.util
import json
import re
import sys
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
_TOKEN = re.compile(r"([^.\[\]]+)|\[(\d*)\]")


def read(rel):
    return json.loads((ROOT / rel).read_text(encoding="utf-8"))


def load(spec):
    """Carga el validador propio del perfil con su carpeta disponible para imports locales."""
    path = (ROOT / spec["path"]).resolve()
    if not path.is_relative_to(ROOT) or path == Path(__file__).resolve():
        raise ValueError("WRAPPED_VALIDATOR_PATH_INVALID")
    if str(path.parent) not in sys.path:
        sys.path.insert(0, str(path.parent))
    module_spec = importlib.util.spec_from_file_location("wrapped_" + path.stem, path)
    module = importlib.util.module_from_spec(module_spec)
    module_spec.loader.exec_module(module)
    return getattr(module, spec["callable"])


def values(node, path):
    """Valores en `a.b[].c`; [] recorre toda la lista."""
    nodes = [node]
    for name, index in _TOKEN.findall(path):
        found = []
        for item in nodes:
            if name and isinstance(item, dict) and name in item:
                found.append(item[name])
            elif not name and isinstance(item, list):
                found += item if index == "" else item[int(index):int(index) + 1]
        nodes = found
    return nodes


def plain(text):
    folded = unicodedata.normalize("NFKC", text).casefold()
    return "".join(c for c in folded if c.isalnum() and "FILLER" not in unicodedata.name(c, ""))


def text_errors(payload, suite):
    """Los campos de texto declarados no admiten vacío, relleno invisible ni frases de relleno."""
    exact = {plain(p) for g in suite.get("injections", []) if g.get("match") == "exact" for p in g["phrases"]}
    errors = []
    for field in suite.get("blank_fields", []):
        for value in values(payload, field):
            if isinstance(value, str) and (not plain(value) or plain(value) in exact):
                errors.append(f"TEXT_WITHOUT_CONTENT:{field}")
    return errors


def rule_errors(payload, rules):
    errors = []
    for rule in rules:
        when = rule.get("when")
        if when and not any(v in when["in"] for v in values(payload, when["path"])):
            continue
        found, op = values(payload, rule["path"]), rule["op"]
        if op == "nonempty":
            ok = bool(found) and all(v not in ("", [], {}, None) for v in found)
        elif op == "empty":
            ok = all(v in ("", [], {}, None) for v in found)
        elif op == "in":
            ok = all(v in rule["values"] for v in found)
        elif op == "subset_of":
            ok = set(found) <= set(values(payload, rule["other"]))
        elif op == "unique":
            ok = len(found) == len(set(found))
        else:
            ok = False
        if not ok:
            errors.append(rule["code"])
    return errors


def validate(payload, **evidence):
    errors = []
    try:
        binding = read("contracts/runtime_binding.json")
        wrapped = binding.get("wrapped_validator")
        if wrapped:
            result = load(wrapped)(payload, **evidence)
            if not (isinstance(result, dict) and (result.get("valid") is True or result.get("status") == "PASS")):
                errors += (result.get("errors") if isinstance(result, dict) else None) or ["WRAPPED_VALIDATOR_REJECTED"]
        else:
            from jsonschema import Draft202012Validator
            schema = read(binding["runtime_schema"]["default"])
            errors += ["SCHEMA:" + ".".join(map(str, e.absolute_path)) + ":" + e.validator
                       for e in Draft202012Validator(schema).iter_errors(payload)]
            digest = evidence.get("raw_output_sha256")
            if digest is not None and digest != hashlib.sha256(json.dumps(
                    payload, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()).hexdigest():
                errors.append("SOURCE_SHA_MISMATCH:raw_output")
        errors += text_errors(payload, binding.get("adversarial_suite") or {})
        if not errors and (ROOT / "contracts/output_rules.json").is_file():
            errors += rule_errors(payload, read("contracts/output_rules.json")["rules"])
    except Exception as exc:  # Un fallo del control nunca se convierte en PASS.
        errors.append("VALIDATION_FAILED:" + type(exc).__name__)
    return {"status": "FAIL" if errors else "PASS", "valid": not errors, "errors": errors}


def evaluate(payload, gate):
    ok = isinstance(gate, dict) and gate.get("status") == "PASS" and gate.get("valid") is True
    return {"status": "PASS" if ok else "FAIL", "errors": [] if ok else ["STRUCTURAL_PASS_REQUIRED"]}


if __name__ == "__main__":
    try:
        document = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8")) if len(sys.argv) > 1 else json.load(sys.stdin)
        if isinstance(document, dict) and set(document) == {"candidate", "evidence_manifest"}:  # sobre del ejecutor común
            manifest = document["evidence_manifest"] or {}
            outcome = validate(document["candidate"], **{k: manifest[k] for k in ("resolved_source_refs", "raw_output_sha256") if k in manifest})
        else:
            outcome = validate(document)
    except (OSError, TypeError, ValueError) as error:
        outcome = {"status": "FAIL", "valid": False, "errors": [type(error).__name__]}
    print(json.dumps(outcome, ensure_ascii=False))
    raise SystemExit(0 if outcome["valid"] else 1)
