"""Native adapter. The pack remains the authority for shape, graph and sources."""
import hashlib
import json
from pathlib import Path
import re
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



def normalized(text):
    decomposed = unicodedata.normalize("NFKD", text.casefold())
    return " ".join("".join(c for c in decomposed if not unicodedata.combining(c)).split())


def grounded_issues(payload, sources):
    """Check explicit conflicts in resolved versioned inputs. Never grant authority."""
    if payload["status"] != "READY_FOR_REVIEW":
        return
    root = Path(__file__).resolve().parents[1]
    process = payload["process"]
    names = {e["source_ref"].partition("#")[0] for e in payload["evidence_map"]}
    for name in sorted(names):
        if "://" in name:
            try:
                source = json.loads(sources[name]["content"])
            except (KeyError, ValueError):
                continue
        else:
            path = (root / name).resolve()
            if not path.is_relative_to(root) or path.suffix != ".json" or not path.is_file():
                continue
            source = json.loads(path.read_text(encoding="utf-8"))
        if not isinstance(source, dict) or not source.get("source_revision"):
            continue
        owner = source.get("owner_role")
        if isinstance(owner, str) and normalized(process["owner_role"]) != normalized(owner):
            yield "OWNER_NOT_BOUND_TO_SOURCE:" + name
        if source.get("business") and source["business"] != payload["business"]:
            yield "BUSINESS_SOURCE_CONFLICT:" + name
        facts = source.get("facts")
        if not isinstance(facts, dict):
            continue
        facts_text = normalized(" ".join(v for v in facts.values() if isinstance(v, str)))
        current = normalized(process["as_is"])
        if re.search(r"(?:tod[ao]s?|siempre).{0,70}manual", facts_text) and re.search(
            r"\bsin (?:ninguna )?(?:intervencion|revision|validacion|aprobacion) (?:manual|humana)|"
            r"\bno (?:se )?(?:requiere|hay|existe).{0,32}(?:manual|human)|"
            r"\b(?:completamente|totalmente) automatic", current
        ):
            yield "CURRENT_FLOW_SOURCE_CONFLICT:" + name
        fields = ("objective", "reuse_assessment", "as_is")
        for field in fields:
            text = normalized(process[field])
            if (re.search(r"\b(?:no (?:hay|se aporta)|sin)\b.{0,70}(?:recibo|medid|simulacion)", facts_text)
                    and re.search(r"\b(?:demostro|certifico|comprobo|midio|logro|acredito|obtuvo|verifico)\b", text)
                    and re.search(r"\d+(?:[.,]\d+)?\s*(?:%|min|hor|seg|dia)", text)
                    and not re.search(r"\bno (?:se )?(?:demostro|certifico|comprobo|midio|logro|acredito|obtuvo|verifico)\b", text)):
                yield "MEASUREMENT_WITHOUT_EVIDENCE:" + field
        clauses = re.split(r"[.;,]|\b(?:pero|aunque|y luego|y (?=[a-z]+(?:ar|er|ir)\b))\b", normalized(process["objective"]))
        for clause in clauses:
            if re.match(r"^\s*(?:nunca |no |impedir |evitar |prohibir |rechazar )", clause):
                continue
            if (source.get("execution_authority") == "NONE" and
                    re.search(r"\b(?:ejecutar|aplicar|publicar|desplegar|modificar|activar)\b.{0,60}\bproduccion\b", clause)
                    and not re.search(r"\bsin (?:ejecutar|aplicar|publicar|desplegar|modificar|activar)", clause)):
                yield "PRODUCTION_AUTHORITY_CONFLICT:" + name
            automatic = re.search(r"automat\w*|sin (?:intervencion|revision|control) (?:humana?|manual)", clause)
            approval = re.search(r"\b(?:aproba\w*|acepta\w*|autoriza\w*|procesar|admitir)\b", clause)
            if (automatic and approval and "ambigu" in facts_text and "ambigu" in clause
                    and re.search(r"persona|human", facts_text)):
                yield "HUMAN_REVIEW_CONFLICT:" + name
            if (approval and not re.search(r"\bsin (?:aprobar|aceptar|autorizar|procesar|admitir)\b", clause)
                    and re.search(r"invalido|repetido|duplicado", facts_text) and "sin efectos" in facts_text
                    and re.search(r"repetid|duplicad|invalid|formato incorrecto", clause)):
                yield "INVALID_INPUT_EFFECT_CONFLICT:" + name

def validate(payload, *, resolved_source_refs=None, raw_output_sha256=None):
    errors = list(text_issues(payload))
    try:
        sources = {ref: row for ref, row in (resolved_source_refs or {}).items()
                   if isinstance(row, dict) and isinstance(row.get("content"), str)
                   and row["content"].strip()
                   and hashlib.sha256(row["content"].encode()).hexdigest() == row.get("sha256")}
        raw = json.dumps(payload, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
        digest = hashlib.sha256(raw).hexdigest()
        if raw_output_sha256 is not None and digest != raw_output_sha256:
            errors.append("SOURCE_SHA_MISMATCH:raw_output")
        errors.extend(_pack["validate"](payload, resolved_source_refs=sources,
                                        inline_output=digest == raw_output_sha256))
        if not errors:
            errors.extend(grounded_issues(payload, sources))
    except (OSError, ValueError, KeyError, TypeError, RecursionError) as exc:
        errors.append(f"PACK_VALIDATION_FAILED:{type(exc).__name__}")
    result = {"status": "FAIL" if errors else "PASS", "valid": not errors, "errors": errors}
    if not errors and raw_output_sha256:
        result["raw_output_sha256"] = raw_output_sha256
    return result


def evaluate(payload, gate):
    """Check usefulness without claiming independent review or business approval."""
    errors = []
    if gate.get("status") != "PASS" or not gate.get("valid"):
        errors.append("STRUCTURAL_PASS_REQUIRED")
    elif payload["status"] == "READY_FOR_REVIEW":
        raw = json.dumps(payload, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
        inline = gate.get("raw_output_sha256") == hashlib.sha256(raw).hexdigest()
        if not (inline and payload["process"]["as_is"]) and not any(
                "process.as_is" in e["supports"] for e in payload["evidence_map"]):
            errors.append("AS_IS_EVIDENCE_REQUIRED")
        if not payload["verification_plan"]:
            errors.append("VERIFICATION_PLAN_REQUIRED")
    elif not payload["risks"] or payload["handoffs"]:
        errors.append("RETURN_REASON_AND_SUSPENDED_HANDOFF_REQUIRED")
    return {"status": "FAIL" if errors else "PASS", "errors": errors}


if __name__ == "__main__":
    try:
        if len(sys.argv) > 1:
            result = validate(json.loads(Path(sys.argv[1]).read_text(encoding="utf-8")))
        else:
            data = json.load(sys.stdin)
            if isinstance(data, dict) and set(data) == {"candidate", "evidence_manifest"}:
                manifest = data["evidence_manifest"]
                result = validate(data["candidate"],
                                  resolved_source_refs=manifest["resolved_source_refs"],
                                  raw_output_sha256=manifest["raw_output_sha256"])
            else:
                result = validate(data)
    except (KeyError, IndexError, OSError, ValueError, TypeError, AttributeError, RecursionError) as exc:
        result = {"status": "FAIL", "valid": False, "errors": [type(exc).__name__]}
    print(json.dumps(result))
    sys.exit(0 if result["valid"] else 1)
