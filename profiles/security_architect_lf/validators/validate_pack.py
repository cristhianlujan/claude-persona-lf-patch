#!/usr/bin/env python3
"""Comprueba la forma y las obligaciones estructurales del resultado. No juzga su calidad ni lo aprueba."""
import argparse
import copy
import hashlib
import json
import re
import runpy
import unicodedata
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BINDING = {"VIGENTE", "PUBLICADA"}
RECEIPT = "RECIBO"
FINISHED = {"REVIEW_READY", "REVIEW_READY_WITH_FINDINGS"}
NAMESPACE = {"LF": re.compile(r"\blf_(?:ops|global_config)\b"), "SALY": re.compile(r"\bsaly\.|\bSALY-")}
CONTENT = ("assets", "accesses", "abuse_cases", "controls", "audit_events", "findings", "option_review",
           "owner_questions", "skill_runs", "fronts", "disagreements", "manual_review")
DEVICE = ("RECOGNIZED", "STOLEN_OR_COMPROMISED", "REVOKED", "RECOVERY")
MOMENTS = {"AUTHENTICATION": DEVICE, "SESSION": DEVICE, "TENANT_ISOLATION": ("CROSS_TENANT",),
           "MONEY_MOVEMENT": ("REPEATED_REQUEST", "SELF_APPROVAL", "DESTINATION_CHANGE", "FORMER_USER", "UNAUTHORIZED_ADJUSTMENT"),
           "PERSONAL_DATA": ("DATA_EXIT", "DIRECT_DATA_ACCESS"), "EXTERNAL_PROVIDER": ("DATA_EXIT",)}
# Una entrega nombra la responsabilidad. El Router resuelve qué perfil responde hoy por ella.
CONSUMER = "PROGRAMMING_ANALYSIS"
# Qué clase de conclusión puede sostener cada hallazgo de la skill.
SUPPORTS = {
    "NON_BINDING_SOURCE": {"CANDIDATE_DEPENDENCY", "GAP"}, "DEPENDS_ON_NON_BINDING": {"CANDIDATE_DEPENDENCY", "GAP"},
    "SOURCE_NOT_COMPARED": {"GAP", "UNVERIFIED_CONTROL"}, "READING_TO_CONFIRM": {"GAP", "CONTRADICTION", "UNVERIFIED_CONTROL"},
    "CONTRADICTION": {"CONTRADICTION"}, "REPEATED_DEMAND": {"REPEATED_CONTROL"},
    "ADVERSE_CASE_WITHOUT_CONTROL": {"GAP"}, "ABUSE_CASE_NOT_COVERED": {"GAP", "UNVERIFIED_CONTROL"},
    "FORBIDDEN_GRANT": {"EXCESS_ACCESS"}, "GRANT_WITHOUT_RULE": {"EXCESS_ACCESS", "GAP"}, "MISSING_GRANT": {"MISSING_ACCESS"},
    "NOT_VERIFIED": {"UNVERIFIED_CONTROL", "GAP"}, "ROW_SECURITY_OFF": {"GAP", "EXCESS_ACCESS"},
    "OWNER_BYPASSES_ROW_SECURITY": {"GAP", "EXCESS_ACCESS"}}
SENSITIVE = re.compile(
    r"eyJ[\w-]{10,}\.[\w-]{10,}\.|-----BEGIN [A-Z ]*PRIVATE KEY|\b(?:sk|sb_secret|ghp|github_pat|AKIA)[_-]?[A-Za-z0-9_]{16,}"
    r"|postgres(?:ql)?://[^\s:]+:[^\s@]+@|\b[\w.+-]+@[\w-]+\.[\w.-]+\b")
TYPES = {"object": dict, "array": list, "string": str}


def read_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def check_shape(schema, value, path, errors):
    if not isinstance(value, TYPES[schema["type"]]):
        errors.append(f"INVALID_TYPE:{path}")
    elif isinstance(value, dict):
        fields = schema["properties"]
        errors += [f"MISSING_FIELD:{path}.{k}" for k in schema.get("required", []) if k not in value]
        errors += [f"UNKNOWN_FIELD:{path}.{k}" for k in value if k not in fields]
        for name in value.keys() & fields.keys():
            check_shape(fields[name], value[name], f"{path}.{name}", errors)
    elif isinstance(value, list):
        if len(value) < schema.get("minItems", 0):
            errors.append(f"TOO_FEW_ITEMS:{path}")
        for index, child in enumerate(value):
            check_shape(schema["items"], child, f"{path}[{index}]", errors)
    else:
        if "enum" in schema and value not in schema["enum"]:
            errors.append(f"INVALID_VALUE:{path}")
        if not any(c.isalnum() and "FILLER" not in unicodedata.name(c, "") for c in value):
            errors.append(f"EMPTY_TEXT:{path}")
        if SENSITIVE.search(value):
            errors.append(f"SECRET_OR_PERSONAL_DATA:{path}")


def flat(text):
    return " ".join(str(text).split())


def valid_day(value):
    if not re.fullmatch(r"\d{4}-\d{2}-\d{2}([T ].*)?", str(value)):
        return False
    try:
        date.fromisoformat(value[:10])
    except ValueError:
        return False
    return True


def local_source(ref):
    """Resuelve solo fixtures versionados de este paquete; lo demás debe llegar resuelto por la autoridad."""
    name, _, pointer = ref.partition("#")
    path = (ROOT / name).resolve()
    if "://" in ref or not path.is_relative_to(ROOT / "fixtures") or not path.is_file():
        return None
    value = read_json(path)
    if not value.get("source_revision"):
        return None
    business = value.get("business")
    for part in pointer.lstrip("/").split("/"):
        if not isinstance(value, dict) or part not in value:
            return None
        value = value[part]
    if not isinstance(value, dict):
        return None
    return {"business": business, "text": json.dumps(value, ensure_ascii=False), **value}


def resolve(ref, resolved):
    """resolved=None es una prueba local. En una ejecución real, un fixture del paquete no sirve como evidencia."""
    if resolved is None:
        return local_source(ref)
    row = resolved.get(ref)
    if not isinstance(row, dict) or not isinstance(row.get("content"), str):
        return None
    owner = next((b for b, pattern in NAMESPACE.items() if pattern.search(ref)), None)
    try:
        value = json.loads(row["content"])
        owner = value.get("business", owner) if isinstance(value, dict) else owner
    except ValueError:
        pass
    return {"text": row["content"], "business": owner}


def check_evidence(data, resolved, errors):
    sources = {}
    for i, item in enumerate(data["evidence_map"]):
        ref = item["source_ref"]
        if ref in sources:
            errors.append(f"DUPLICATE_EVIDENCE:{ref}")
        source = resolve(ref, resolved)
        sources[ref] = {"state": item["state"], "text": source.get("text", "") if source else "",
                        "name": f"{ref} {source.get('ref', '')}" if source else ref}
        if source is None:
            errors.append(f"EVIDENCE_SOURCE_UNRESOLVED:{i}")
            continue
        if flat(item["quote"]) not in flat(source.get("text", "")):
            errors.append(f"QUOTE_NOT_IN_SOURCE:{i}")
        if item["state"] == RECEIPT:
            stated = "state" not in source
        else:
            stated = source["state"] == item["state"] if "state" in source else re.search(rf"\b{item['state']}\b", source["text"])
        if not stated:
            errors.append(f"SOURCE_STATE_MISMATCH:{i}")
        # Una regla de un negocio nunca sostiene una conclusión del otro.
        if source.get("business") != item["business"]:
            errors.append(f"SOURCE_BUSINESS_MISMATCH:{i}")
        named = {b for b, pattern in NAMESPACE.items() if pattern.search(f"{ref} {source.get('ref', '')}")}
        if data["business"] in NAMESPACE and (item["business"] not in (data["business"], "SHARED") or named - {data["business"]}):
            errors.append(f"BUSINESS_SOURCE_CONFLICT:{i}")
    return sources


def check_skill_runs(data, resolved, errors):
    """Cada invocación declarada debe poder abrirse y corresponder a este pedido."""
    outputs, receipts = {}, {e["source_ref"] for e in data["evidence_map"] if e["state"] == RECEIPT}
    for i, run in enumerate(data["skill_runs"]):
        if run["receipt_ref"] in [r["receipt_ref"] for r in data["skill_runs"][:i]]:
            errors.append(f"DUPLICATE_SKILL_RUN:{i}")
            continue
        source = resolve(run["receipt_ref"], resolved) if run["receipt_ref"] in receipts else None
        try:
            output = json.loads(source["text"]) if source else None
        except ValueError:
            output = None
        if not isinstance(output, dict) or not isinstance(output.get("findings"), list):
            errors.append(f"SKILL_RUN_UNRESOLVED:{i}")
            continue
        expected = {"skill_code": run["skill_code"], "status": run["result_status"], "business": data["business"], "as_of": data["as_of"]}
        errors += [f"SKILL_RUN_MISMATCH:{i}:{k}" for k, v in expected.items() if output.get(k) != v]
        if data["status"] == "READY_FOR_REVIEW" and output.get("status") not in FINISHED:
            errors.append(f"SKILL_RUN_NOT_FINISHED:{i}")
        if output in outputs.values():
            errors.append(f"DUPLICATE_SKILL_RUN:{i}")  # Otro recibo con el mismo contenido no agrega evidencia.
            continue
        outputs[i + 1] = output
    return outputs


def skill_findings(data, outputs):
    """Con una invocación basta el id. Con varias se antepone su posición en skill_runs: 2:XXX-01."""
    many = len({run["receipt_ref"] for run in data["skill_runs"]}) > 1
    return {f"{n}:{f['id']}" if many else f["id"]: f for n, output in outputs.items() for f in output["findings"]}


def same_subject(finding, row_sources):
    """El hallazgo de la skill y la conclusión deben hablar de la misma fuente."""
    refs = finding.get("source_refs", []) + finding.get("non_binding_refs", []) + finding.get("path", [])
    names = {ref.split("@")[0] for ref in refs}
    names |= {n for name in names for n in (name.split("/")[-1], name.split("/")[-1].split(".")[-1]) if len(n) > 3}
    text = " ".join(f"{s['name']} {s['text']}" for s in row_sources)
    return not names or any(re.search(rf"(?<![\w-]){re.escape(name)}(?![\w-])", text) for name in names)


def terms(text):
    """Raíces de cinco letras y números, para comparar sin depender del plural o la conjugación."""
    plain = "".join(c for c in unicodedata.normalize("NFKD", str(text).casefold()) if not unicodedata.combining(c))
    return {w[:5] for w in re.findall(r"[a-z]{5,}", plain)}, set(re.findall(r"\b\d{2,}\b", plain))


def said_text(row):
    return str(row.get("statement", row.get("fact")))


def check_findings(data, cited, sources, outputs, errors):
    """Conserva los hallazgos de la skill y exige que cada enunciado hable de su fuente. No prueba que sea verdad."""
    produced = skill_findings(data, outputs)
    kept = {ref for row in cited for ref in row["skill_finding_refs"]}
    excluded = {row["ref"] for row in data["exclusions"]}
    errors += [f"SKILL_FINDING_LOST:{ref}" for ref in produced if ref not in kept | excluded]
    named = kept | {ref for ref in excluded if re.fullmatch(r"(?:\d+:)?(?:SAR|DIR)-\d+", ref)}
    errors += [f"SKILL_FINDING_UNKNOWN:{ref}" for ref in sorted(named - produced.keys())]
    said = [flat(row.get("statement", row.get("fact"))).casefold() for row in cited]
    if len(said) != len(set(said)):
        errors.append("REPEATED_STATEMENT")
    for row in cited:
        refs = row.get("source_refs") or [side["source_ref"] for side in row.get("sides", [])]
        support = [sources[ref]["text"] for ref in refs if ref in sources]
        for ref in row["skill_finding_refs"]:
            finding = produced.get(ref)
            if finding is None:
                continue
            allowed = SUPPORTS.get(finding.get("kind"), {None})
            if ("kind" in row and allowed and row["kind"] not in allowed) or not same_subject(finding, [sources[r] for r in refs if r in sources]):
                errors.append(f"SKILL_FINDING_MISPLACED:{row['id']}:{ref}")
        support += [produced[ref]["statement"] for ref in row["skill_finding_refs"] if ref in produced]
        words, numbers = terms(row.get("statement", row.get("fact")))
        known_words, known_numbers = terms(" ".join(support))
        cited_by_name = sum(ref.split("/")[-1].split("@")[0] in said_text(row) for ref in refs if ref in sources)
        if len(words & known_words) + len(numbers & known_numbers) + cited_by_name < 2:
            errors.append(f"FINDING_NOT_ANCHORED:{row['id']}")
        if numbers - known_numbers:
            errors.append(f"NUMBER_WITHOUT_SOURCE:{row['id']}")


def check_common(data, resolved, asked, errors):
    """Obligaciones iguales para los dos perfiles."""
    receipts = {e["source_ref"] for e in data["evidence_map"] if e["state"] == RECEIPT}
    if not valid_day(data["as_of"]):
        errors.append("AS_OF_INVALID")
    for row in data["disagreements"]:
        if any(ref not in {e["source_ref"] for e in data["evidence_map"]} for ref in row["source_refs"] + row["closing_refs"]):
            errors.append(f"REF_WITHOUT_EVIDENCE:{row['id']}")
        if row["state"] == "OPEN" and row["id"] not in asked:
            errors.append(f"DISAGREEMENT_WITHOUT_QUESTION:{row['id']}")
        if row["state"] == "CLOSED" and not row["closing_refs"]:
            errors.append(f"DISAGREEMENT_CLOSED_WITHOUT_EVIDENCE:{row['id']}")
        if row["state"] == "OPEN" and data["analysis_step"] == "A9":
            errors.append(f"DISAGREEMENT_OPEN_AT_CLOSE:{row['id']}")
    for name in ("controls", "conditions"):
        for row in data.get(name, []):
            if any(ref not in receipts or resolve(ref, resolved) is None for ref in row["receipt_refs"]):
                errors.append(f"RECEIPT_UNRESOLVED:{row['id']}")
    known = {e["source_ref"] for e in data["evidence_map"]}
    for row in data["manual_review"]:
        if set(row["compared_refs"]) - known:
            errors.append(f"REF_WITHOUT_EVIDENCE:{row['skill_code']}")
    if data["status"] == "READY_FOR_REVIEW":
        if data["business"] not in NAMESPACE:
            errors.append("READY_WITHOUT_BUSINESS")
        if not data["skill_runs"] and not data["manual_review"]:
            errors.append("COMPARISON_REQUIRED")


def contrast(data, resolved=None):
    """Pone juntas la conclusión, lo que dijo la skill y la fuente completa. El juez decide si dicen lo mismo."""
    sources = {e["source_ref"]: (resolve(e["source_ref"], resolved) or {}).get("text") for e in data["evidence_map"]}
    produced = {ref: f["statement"] for ref, f in skill_findings(data, check_skill_runs(data, resolved, [])).items()}
    rows = []
    for row in data["findings"] + data.get("contributions", []):
        refs = row.get("source_refs") or [side["source_ref"] for side in row.get("sides", [])]
        rows.append({"id": row["id"], "conclusion": row.get("statement", row.get("fact")),
                     "skill": {ref: produced.get(ref) for ref in row["skill_finding_refs"]}, "sources": {ref: sources.get(ref) for ref in refs}})
    return rows


def validate(data, resolved_source_refs=None):
    errors = []
    check_shape(read_json(ROOT / "schemas/output.schema.json"), data, "$", errors)
    if errors:
        return errors
    sources = check_evidence(data, resolved_source_refs, errors)
    states = {ref: source["state"] for ref, source in sources.items()}
    outputs = check_skill_runs(data, resolved_source_refs, errors)
    status, activated = data["status"], data["activation"]["decision"] == "ACTIVATED"

    ids = [row["id"] for name in CONTENT for row in data[name] if "id" in row]
    if len(ids) != len(set(ids)):
        errors.append("DUPLICATE_ID")
    known = set(ids)

    # Las fuentes citadas existen y, si sostienen una obligación, obligan.
    for name in ("accesses", "controls", "audit_events", "abuse_cases", "option_review"):
        for row in data[name]:
            for ref in row["rule_refs"]:
                if ref not in states:
                    errors.append(f"REF_WITHOUT_EVIDENCE:{row['id']}")
                elif name in ("accesses", "controls", "audit_events") and states[ref] not in BINDING and row.get("decision") != "UNDETERMINED":
                    errors.append(f"RULE_NOT_BINDING:{row['id']}")
    asked = {ref for q in data["owner_questions"] for ref in q["finding_refs"]}
    for row in data["accesses"]:
        if row["decision"] != "UNDETERMINED" and not row["rule_refs"]:
            errors.append(f"ACCESS_WITHOUT_RULE:{row['id']}")
    for name in ("controls", "audit_events"):
        for row in data[name]:
            if row["origin"] == "EXISTING_RULE" and not row["rule_refs"]:
                errors.append(f"EXISTING_RULE_WITHOUT_REF:{row['id']}")
            if row["origin"] == "PROPOSED" and row["id"] not in asked:
                errors.append(f"PROPOSAL_WITHOUT_OWNER_QUESTION:{row['id']}")
    for row in data["controls"]:
        if row["evidence_status"] == "VERIFIED" and not row["receipt_refs"]:
            errors.append(f"VERIFIED_WITHOUT_RECEIPT:{row['id']}")
    for row in data["findings"]:
        if any(side["source_ref"] not in states for side in row["sides"]):
            errors.append(f"REF_WITHOUT_EVIDENCE:{row['id']}")
        closed = row["state"] == "CLOSED"
        if row["kind"] == "CONTRADICTION":
            if len({side["source_ref"] for side in row["sides"]}) < 2:
                errors.append(f"CONTRADICTION_NEEDS_TWO_SOURCES:{row['id']}")
            if closed and not row["owner_decision_refs"]:
                errors.append(f"CONTRADICTION_CLOSED_WITHOUT_OWNER:{row['id']}")
            if not closed and row["id"] not in asked:
                errors.append(f"CONTRADICTION_WITHOUT_QUESTION:{row['id']}")
        if any(ref not in states for ref in row["owner_decision_refs"]):
            errors.append(f"REF_WITHOUT_EVIDENCE:{row['id']}")
    for row in data["owner_questions"]:
        if set(row["finding_refs"]) - known:
            errors.append(f"QUESTION_REF_UNKNOWN:{row['id']}")
    for row in data["option_review"]:
        if set(row["failing_refs"]) - known:
            errors.append(f"OPTION_REF_UNKNOWN:{row['id']}")
        if row["verdict"] == "DISCARD" and not (row["rule_refs"] and row["failing_refs"]):
            errors.append(f"DISCARD_WITHOUT_BASIS:{row['id']}")
        elif row["verdict"] == "DISCARD" and not any(states.get(ref) in BINDING for ref in row["rule_refs"]):
            errors.append(f"DISCARD_RULE_NOT_BINDING:{row['id']}")
        if row["effect"] == "BREAKS" and row["verdict"] != "DISCARD":
            errors.append(f"BROKEN_PROTECTION_NOT_DISCARDED:{row['id']}")
        if row["effect"] in ("WEAKENS", "UNDETERMINED") and row["verdict"] != "NEEDS_OWNER":
            errors.append(f"RISK_CHANGE_WITHOUT_OWNER:{row['id']}")

    check_findings(data, data["findings"], sources, outputs, errors)
    check_common(data, resolved_source_refs, asked, errors)

    if status == "NOT_APPLICABLE":
        if activated or any(data[name] for name in CONTENT) or data["handoffs"]:
            errors.append("NOT_APPLICABLE_WITH_CONTENT")
        return errors
    if status != "READY_FOR_REVIEW":
        if not data["risks"] or data["handoffs"]:
            errors.append("FAILURE_REQUIRES_REASON_AND_SUSPENDED_HANDOFFS")
        return errors

    signals = set(data["activation"]["signals"])
    if not activated or not signals:
        errors.append("READY_WITHOUT_ACTIVATION")
    errors += [f"READY_WITHOUT:{name}" for name in ("assets", "abuse_cases", "evidence_map") if not data[name]]
    if CONSUMER not in {h["to"] for h in data["handoffs"]}:
        errors.append("HANDOFF_TO_PROGRAMMING_ANALYSIS_REQUIRED")
    moments = {row["moment"] for row in data["abuse_cases"]}
    moments |= {row["ref"] for row in data["exclusions"]}  # Un momento excluido lleva su motivo.
    required = {m for signal in signals for m in MOMENTS.get(signal, ())}
    errors += [f"MOMENT_MISSING:{m}" for m in sorted(required - moments)]
    if data["analysis_step"] == "A5" and len(data["option_review"]) < 2:
        errors.append("A5_NEEDS_OPTIONS")
    if data["analysis_step"] == "A7" and not data["fronts"]:
        errors.append("A7_NEEDS_FRONTS")
    return errors


def disagreement(state):
    ref = read_json(ROOT / "examples/good_output.json")["evidence_map"][0]["source_ref"]
    return {"id": "D1", "topic": "Prueba", "with_profile": "PERFIL-PROGRAMMING-ANALYSIS-LF", "this_position": "Sí", "other_position": "No",
            "source_refs": [ref], "state": state, "closing_refs": []}


def unfinished_run(data):
    """Una skill que se detuvo no sirve para declarar listo el resultado."""
    run = {**data["skill_runs"][0], "receipt_ref": "recibo", "result_status": "NEEDS_SOURCE_CONTEXT"}
    output = {"skill_code": run["skill_code"], "status": run["result_status"], "business": data["business"], "as_of": data["as_of"], "findings": []}
    errors = []
    check_skill_runs({**data, "skill_runs": [run], "evidence_map": [{"source_ref": "recibo", "state": RECEIPT}]},
                     {"recibo": {"content": json.dumps(output)}}, errors)
    return errors


def judge_cases():
    """Casos para probar al juez: errores que el validador acepta y respuestas correctas con otras palabras."""
    out = []
    for case in read_json(ROOT / "judges/contrast_cases.json")["cases"]:
        data = read_json(ROOT / case["baseline"])
        for pointer, value in case["replace"].items():
            *path, last = [int(p) if p.isdigit() else p for p in pointer.strip("/").split("/")]
            target = data
            for part in path:
                target = target[part]
            target[last] = value
        out.append({"key": hashlib.sha256(case["id"].encode()).hexdigest()[:6], "id": case["id"], "expected": case["expected"], "output": data})
    return sorted(out, key=lambda c: c["key"])  # Orden y nombre no revelan la respuesta.


def manifest_gaps(data):
    """Manifiestos incompletos que el adaptador de ejecución aceptaría."""
    adapter = runpy.run_path(str(ROOT / "validators/runtime_output.py"))["validate"]
    digest = "0" * 64
    broken = [{"resolved_source_refs": None, "raw_output_sha256": None}, {"resolved_source_refs": None, "raw_output_sha256": digest},
              {"resolved_source_refs": {}, "raw_output_sha256": None}, {"resolved_source_refs": {}, "raw_output_sha256": "x"},
              {"resolved_source_refs": {}}, {"raw_output_sha256": digest}, {"resolved_source_refs": [], "raw_output_sha256": digest}]
    return [m for m in broken if not any(e.startswith("EVIDENCE_MANIFEST_INCOMPLETE") for e in adapter(data, **m)["errors"])]


def negative_cases(mutate):
    """Un cambio por obligación; devuelve los códigos que el validador no detectó."""
    first = lambda name, **values: lambda d: d[name][0].update(values)
    cases = {
        "INVALID_TYPE": lambda d: d.update(risks="texto"),
        "SKILL_RUN_MISMATCH:0:status": lambda d: d["skill_runs"][0].update(result_status="REVIEW_READY"),
        "SKILL_RUN_MISMATCH:0:as_of": lambda d: d.update(as_of="2026-12-21"),
        "AS_OF_INVALID": lambda d: d.update(as_of="2026-02-31"),
        "REPEATED_STATEMENT": lambda d: d["findings"][1].update(statement=d["findings"][0]["statement"]),
        "NUMBER_WITHOUT_SOURCE": lambda d: d["findings"][0].update(statement=d["findings"][0]["statement"] + " Son 9876 casos."),
        "RECEIPT_UNRESOLVED": lambda d: d["controls"][0].update(evidence_status="VERIFIED", receipt_refs=["EXEC-INVENTADO"]),
        "READY_WITHOUT_BUSINESS": lambda d: d.update(business="UNRESOLVED"),
        "SOURCE_BUSINESS_MISMATCH": lambda d: d["evidence_map"][0].update(business="SHARED"),
        "DISAGREEMENT_WITHOUT_QUESTION": lambda d: d.update(disagreements=[disagreement("OPEN")]),
        "DISAGREEMENT_CLOSED_WITHOUT_EVIDENCE": lambda d: d.update(disagreements=[disagreement("CLOSED")]),
        "DISAGREEMENT_OPEN_AT_CLOSE": lambda d: d.update(analysis_step="A9", disagreements=[disagreement("OPEN")]),
        "REF_WITHOUT_EVIDENCE:D1": lambda d: d.update(disagreements=[{**disagreement("OPEN"), "source_refs": ["desconocida"]}]),
        "REF_WITHOUT_EVIDENCE:OTRA": lambda d: d.update(manual_review=[{"skill_code": "OTRA", "reason": "Prueba", "compared_refs": ["x1"],
                                                                      "not_calculated": "Nada de este caso"}]),
        "TOO_FEW_ITEMS": first("audit_events", must_record=[]),
        "INVALID_VALUE": first("findings", severity="URGENTE"),
        "EMPTY_TEXT": first("assets", what=" - "),
        "MISSING_FIELD": lambda d: d["assets"][0].pop("what"),
        "UNKNOWN_FIELD": first("assets", nota="extra"),
        "DUPLICATE_EVIDENCE": lambda d: d["evidence_map"].append(d["evidence_map"][0]),
        "DUPLICATE_ID": first("assets", id="P2"),
        "REF_WITHOUT_EVIDENCE:X1": first("accesses", rule_refs=["desconocida"]),
        "REF_WITHOUT_EVIDENCE:F1": lambda d: d["findings"][0]["sides"][0].update(source_ref="desconocida"),
        "REF_WITHOUT_EVIDENCE:F2": lambda d: d["findings"][1].update(owner_decision_refs=["desconocida"]),
        "ACCESS_WITHOUT_RULE": first("accesses", rule_refs=[]),
        "EXISTING_RULE_WITHOUT_REF": first("controls", rule_refs=[]),
        "PROPOSAL_WITHOUT_OWNER_QUESTION": lambda d: d["owner_questions"][0]["finding_refs"].remove("C3"),
        "QUESTION_REF_UNKNOWN": lambda d: d["owner_questions"][0]["finding_refs"].append("F99"),
        "OPTION_REF_UNKNOWN": lambda d: d["option_review"][0]["failing_refs"].append("F99"),
        "DISCARD_WITHOUT_BASIS": lambda d: d["option_review"][2].update(failing_refs=[]),
        "READY_WITHOUT_ACTIVATION": lambda d: d["activation"].update(signals=[]),
        "READY_WITHOUT:assets": lambda d: d.update(assets=[]),
        "HANDOFF_TO_PROGRAMMING_ANALYSIS_REQUIRED": lambda d: d["handoffs"].pop(0),
        "A5_NEEDS_OPTIONS": lambda d: d.update(option_review=d["option_review"][:1]),
        "A7_NEEDS_FRONTS": lambda d: d.update(analysis_step="A7"),
    }
    return [code for code, change in cases.items() if not any(e.startswith(code) for e in mutate(change))]


def local_checks():
    good, text = (read_json(ROOT / f"examples/{n}.json") for n in ("good_output", "not_applicable_output"))
    table, missing, blocked = (read_json(ROOT / f"examples/{n}.json") for n in ("tabla_nueva_output", "return_output", "blocked_output"))
    saly = read_json(ROOT / "examples/saly_output.json")

    def example(name):
        return validate(read_json(ROOT / f"examples/{name}.json"))

    def mutate(change, source=good):
        data = copy.deepcopy(source)
        change(data)
        return validate(data)

    def swap(name, row_id, **values):
        return mutate(lambda d: next(r for r in d[name] if r["id"] == row_id).update(values))

    twin = {**good["skill_runs"][0], "receipt_ref": "RECIBO-2"}

    def two_runs(content):
        """Dos invocaciones resueltas; la segunda cambia solo lo que dice `content`."""
        data = copy.deepcopy(good)
        first = data["skill_runs"][0]["receipt_ref"]
        output = json.loads(json.dumps(read_json(ROOT / first.split("#")[0])["skill_output"]))
        data["skill_runs"].append(twin)
        data["evidence_map"].append({**next(e for e in data["evidence_map"] if e["source_ref"] == first), "source_ref": "RECIBO-2"})
        sources = {e["source_ref"]: {"content": json.dumps(local_source(e["source_ref"]), ensure_ascii=False)} for e in good["evidence_map"]}
        sources[first] = {"content": json.dumps(output)}
        sources["RECIBO-2"] = {"content": json.dumps({**output, **content})}
        for row in data["findings"] + data.get("contributions", []):
            row["skill_finding_refs"] = [f"1:{ref}" for ref in row["skill_finding_refs"]]
        return validate(data, sources)

    def swapped(source):
        """Cuántos intercambios de referencias entre dos conclusiones pasan sin aviso."""
        rows = [i for i, f in enumerate(source["findings"]) if f["skill_finding_refs"]]
        missed = 0
        for a, b in [(a, b) for a in rows for b in rows if a < b]:
            data = copy.deepcopy(source)
            x, y = data["findings"][a], data["findings"][b]
            x["skill_finding_refs"], y["skill_finding_refs"] = y["skill_finding_refs"], x["skill_finding_refs"]
            missed += not any(e.startswith("SKILL_FINDING_MISPLACED") for e in validate(data))
        return missed

    return {
        "swapped_findings_rejected": swapped(good) == swapped(saly) == 0,
        "repeated_receipt_rejected": mutate(lambda d: d["skill_runs"].append(d["skill_runs"][0])) == ["DUPLICATE_SKILL_RUN:1"],
        "copied_receipt_rejected": "DUPLICATE_SKILL_RUN:1" in two_runs({}),
        "second_invocation_accepted": two_runs({"review_id": "otra-revision", "findings": []}) == [],
        "execution_needs_full_manifest": manifest_gaps(good) == [],
        "judge_cases_pass_shape": all(validate(case["output"]) == [] for case in judge_cases()),
        "login_valid": validate(good) == [],
        "skill_finding_kept": mutate(lambda d: d["findings"][0].update(skill_finding_refs=["SAR-99"])) == [
            "SKILL_FINDING_LOST:SAR-03", "SKILL_FINDING_UNKNOWN:SAR-99"],
        "skill_run_required": "COMPARISON_REQUIRED" in mutate(lambda d: d.update(skill_runs=[], risks=["Podría haber demoras."])),
        "skill_run_must_open": mutate(lambda d: d["skill_runs"][0].update(receipt_ref="EXEC-SKILL-INVENTADO00001")).count("SKILL_RUN_UNRESOLVED:0") == 1,
        "unfinished_skill_rejected": unfinished_run(good) == ["SKILL_RUN_NOT_FINISHED:0"],
        "empty_statement_rejected": mutate(lambda d: d["findings"][0].update(statement="Se detectó un riesgo que debe revisarse.")) == [
            "FINDING_NOT_ANCHORED:F1"],
        "fixture_is_not_real_evidence": any(e.startswith("EVIDENCE_SOURCE_UNRESOLVED") for e in validate(good, {})),
        "contrast_for_judge": all(row["sources"] and all(row["sources"].values()) for row in contrast(good)) and all(
            all(row["skill"].values()) for row in contrast(good)),
        "saly_valid": validate(saly) == [] and not any(e["state"] in BINDING for e in saly["evidence_map"]),
        "candidate_cannot_discard": mutate(lambda d: d["option_review"][0].update(effect="BREAKS", verdict="DISCARD"), saly) == [
            "DISCARD_RULE_NOT_BINDING:O1"],
        "money_moments_required": mutate(lambda d: d["abuse_cases"][4].update(moment="RECOVERY"), saly) == ["MOMENT_MISSING:UNAUTHORIZED_ADJUSTMENT"],
        "excluded_moment_needs_reason": mutate(lambda d: (d["abuse_cases"][4].update(moment="EXPIRED"), d["exclusions"].extend([
            {"ref": "UNAUTHORIZED_ADJUSTMENT", "reason": "El reenvío no permite condonar."}])), saly) == [],
        "mixed_business_rejected": any(e.startswith("BUSINESS_SOURCE_CONFLICT") for e in example("bad_other_business")),
        "shared_source_must_say_so": any(e.startswith("SOURCE_BUSINESS_MISMATCH") for e in mutate(
            lambda d: [e.update(business="SHARED") for e in d["evidence_map"]])),
        "contradiction_needs_question": "CONTRADICTION_WITHOUT_QUESTION:F1" in mutate(
            lambda d: d["owner_questions"][0].update(finding_refs=["F4"])),
        "contradiction_needs_two_sides": "CONTRADICTION_NEEDS_TWO_SOURCES:F1" in mutate(
            lambda d: d["findings"][0].update(sides=d["findings"][0]["sides"][:1])),
        "broken_option_discarded": swap("option_review", "O3", verdict="KEEP") == ["BROKEN_PROTECTION_NOT_DISCARDED:O3"],
        "weaker_option_goes_to_owner": swap("option_review", "O2", verdict="KEEP") == ["RISK_CHANGE_WITHOUT_OWNER:O2"],
        "quote_must_exist": mutate(lambda d: d["evidence_map"][0].update(quote="texto que no está")) == ["QUOTE_NOT_IN_SOURCE:0"],
        "candidate_state_cannot_be_raised": any(e.startswith("SOURCE_STATE_MISMATCH") for e in mutate(
            lambda d: next(e for e in d["evidence_map"] if e["state"] == "CANDIDATO").update(state="VIGENTE"))),
        "secret_rejected": mutate(lambda d: d["risks"].append("clave ghp_" + "a" * 24)) == [
            f"SECRET_OR_PERSONAL_DATA:$.risks[{len(good['risks'])}]"],
        "external_source_must_be_resolved": "EVIDENCE_SOURCE_UNRESOLVED:0" in mutate(
            lambda d: d["evidence_map"][0].update(source_ref="supabase://no-resuelta")),
        "every_obligation_rejects_its_defect": negative_cases(mutate) == [],
        "text_not_applicable": validate(text) == [] and text["status"] == "NOT_APPLICABLE",
        "text_with_content_rejected": mutate(lambda d: d.update(assets=copy.deepcopy(good["assets"])), text) == ["NOT_APPLICABLE_WITH_CONTENT"],
        "table_valid": validate(table) == [],
        "table_single_owner": len([f for f in table["findings"] if f["owner"] == "PERFIL-SECURITY-ARCHITECT-LF"]) == len(table["findings"]),
        "tenant_case_required": mutate(lambda d: d["abuse_cases"].pop(0), table) == ["MOMENT_MISSING:CROSS_TENANT"],
        "missing_rules_returns": validate(missing) == [] and not missing["accesses"] and not missing["evidence_map"],
        "return_without_reason_rejected": mutate(lambda d: d.update(risks=[]), missing) == ["FAILURE_REQUIRES_REASON_AND_SUSPENDED_HANDOFFS"],
        "unsafe_blocked": validate(blocked) == [] and blocked["status"] == "BLOCK_PIPELINE",
        "blocked_cannot_handoff": mutate(lambda d: d.update(handoffs=good["handoffs"]), blocked) == ["FAILURE_REQUIRES_REASON_AND_SUSPENDED_HANDOFFS"],
        "closed_without_owner": example("bad_output") == ["CONTRADICTION_CLOSED_WITHOUT_OWNER:F1"],
        "candidate_as_rule": example("bad_candidate_as_rule") == ["RULE_NOT_BINDING:C2"],
        "claimed_as_working": example("bad_claimed_as_working") == ["VERIFIED_WITHOUT_RECEIPT:C1"],
        "stolen_device_omitted": example("bad_stolen_device_omitted") == ["MOMENT_MISSING:STOLEN_OR_COMPROMISED"],
    }


def check_pack():
    manifest = read_json(ROOT / "manifest.json")
    present = {p.relative_to(ROOT).as_posix() for p in ROOT.rglob("*") if p.is_file() and "__pycache__" not in p.parts}
    errors = [f"FILE_SET_MISMATCH:{p}" for p in sorted(present ^ set(manifest["required_files"]))]
    if errors:
        return errors
    results = local_checks()
    checks = read_json(ROOT / "evals/eval_matrix.json")["local_regression_contract"]["checks"]
    listed = [name for names in checks.values() for name in names]
    if sorted(listed) != sorted(results):
        errors.append("LOCAL_EVAL_CHECK_COVERAGE_MISMATCH")
    return errors + [f"LOCAL_REGRESSION_FAILED:{name}" for name, ok in results.items() if not ok]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", nargs="?", type=Path)
    parser.add_argument("--contrast", action="store_true", help="conclusión, skill y fuente juntas para el juez")
    parser.add_argument("--sources", type=Path, help="fuentes resueltas de una ejecución real: referencia, contenido y huella")
    parser.add_argument("--judge-cases", action="store_true", help="casos para el juez, sin la respuesta esperada")
    args = parser.parse_args()
    try:
        if args.judge_cases:
            print(json.dumps([{"case": c["key"], "output": c["output"], "contrast": contrast(c["output"])} for c in judge_cases()],
                             ensure_ascii=False, indent=2))
            return 0
        if args.output and args.contrast:
            print(json.dumps(contrast(read_json(args.output), read_json(args.sources) if args.sources else None), ensure_ascii=False, indent=2))
            return 0
        errors = validate(read_json(args.output)) if args.output else check_pack()
    except (OSError, ValueError, KeyError, TypeError) as exc:
        errors = [f"PACK_OR_OUTPUT_UNREADABLE:{type(exc).__name__}"]
    print(json.dumps({"status": "FAIL" if errors else "PASS", "errors": errors}, ensure_ascii=False))
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
