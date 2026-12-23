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
CONTENT = ("affected_objects", "measures", "lens_review", "findings", "option_review", "conditions", "contributions",
           "owner_questions", "skill_runs", "fronts", "disagreements", "manual_review")
LENSES = ("GRAIN", "MISSING_ROWS", "TIME", "CONCURRENCY", "EXISTING_DATA", "REVERSAL", "HISTORY", "HIDDEN_CONSUMER",
          "PERFORMANCE", "EFFECTIVE_ACCESS")
MONEY_LENS = "MONEY_FLOW"
# Una entrega nombra la responsabilidad. El Router resuelve qué perfil responde hoy por ella.
SECURITY = "SECURITY_ANALYSIS"
CONSUMER = "PROGRAMMING_ANALYSIS"
# Qué clase de conclusión puede sostener cada hallazgo de la skill. Vacío: cualquiera, si comparte la fuente.
SUPPORTS = {
    "ROWS_LOST": {"ROW_LOSS"}, "ROWS_OUTSIDE_BASE": {"ROW_LOSS"}, "DOUBLE_COUNT": {"DOUBLE_COUNT"}, "COUNTS_EMPTY_ROWS": {"DOUBLE_COUNT", "EMPTY_VALUE"},
    "JOIN_DIFFERS_FROM_KEY": {"ROW_LOSS", "DOUBLE_COUNT"}, "TIME_BOUNDARY": {"TIME_SHIFT"}, "CONSUMER_AFFECTED": set(),
    "EXISTING_ROWS_NOT_VERIFIED": {"UNVERIFIED", "EXISTING_DATA_FAILS"}, "EXISTING_ROWS_FAIL": {"EXISTING_DATA_FAILS"},
    "WRITER_MUST_COMPLY": {"BROKEN_CONSUMER", "EXISTING_DATA_FAILS"}, "NO_REVERSAL": {"NO_REVERSAL"}, "NO_COMPENSATION": {"NO_REVERSAL"},
    "CONSUMERS_NOT_VERIFIED": {"UNVERIFIED"}, "DUPLICATES_POSSIBLE": {"DUPLICATE_RISK", "SHARED_BALANCE", "MISSING_CONSTRAINT"},
    "BALANCE_RACE": {"SHARED_BALANCE"}, "UNCERTAIN_OUTCOME": {"UNCERTAIN_OUTCOME"}, "NOT_RECONCILED": {"UNCERTAIN_OUTCOME", "UNVERIFIED"},
    "INEXACT_AMOUNT": {"INEXACT_AMOUNT"}, "METRIC_WITHOUT_DEFINITION": {"NOT_MEASURABLE"}, "METRIC_NOT_MEASURABLE": {"NOT_MEASURABLE", "DATA_NOT_STORED"},
    "EVENT_NOT_CURRENT": {"NOT_MEASURABLE", "UNVERIFIED"}, "ACCESS_DIFFERS": set()}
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
    known, findings = set(ids), {row["id"] for row in data["findings"]}

    # Toda fuente citada está en evidence_map.
    for name in CONTENT:
        for row in data[name]:
            cited = [ref for key in ("source_refs", "rule_refs", "definition_refs", "closing_refs") for ref in row.get(key, [])]
            errors += [f"REF_WITHOUT_EVIDENCE:{row['id']}" for ref in cited if ref not in states]

    asked = {ref for q in data["owner_questions"] for ref in q["finding_refs"]}
    for row in data["owner_questions"]:
        if set(row["finding_refs"]) - known:
            errors.append(f"QUESTION_REF_UNKNOWN:{row['id']}")

    for row in data["measures"]:
        if row["state"] == "DEFINED" and not any(states.get(ref) in BINDING for ref in row["definition_refs"]):
            errors.append(f"DEFINITION_NOT_BINDING:{row['id']}")
        if row["state"] == "NEEDS_DEFINITION" and row["id"] not in asked:
            errors.append(f"DEFINITION_WITHOUT_OWNER_QUESTION:{row['id']}")

    for row in data["conditions"]:
        if row["origin"] == "EXISTING_RULE" and not any(states.get(ref) in BINDING for ref in row["rule_refs"]):
            errors.append(f"CONDITION_WITHOUT_BINDING_RULE:{row['id']}")
        if row["origin"] == "PROPOSED" and not set(row["finding_refs"]) & findings:
            errors.append(f"PROPOSAL_WITHOUT_FINDING:{row['id']}")
        if row["origin"] == "PROPOSED" and row["kind"] == "RETENTION" and row["id"] not in asked:
            errors.append(f"RETENTION_WITHOUT_OWNER_QUESTION:{row['id']}")
        if row["evidence_status"] == "VERIFIED" and not row["receipt_refs"]:
            errors.append(f"VERIFIED_WITHOUT_RECEIPT:{row['id']}")

    for row in data["findings"]:
        if row["basis"] == "OBSERVED" and not any(states.get(ref) == "OBSERVADO" for ref in row["source_refs"]):
            errors.append(f"OBSERVED_WITHOUT_READING:{row['id']}")
        if row["basis"] == "RULE" and not any(states.get(ref) in BINDING for ref in row["source_refs"]):
            errors.append(f"RULE_NOT_BINDING:{row['id']}")
        if row["state"] == "CLOSED" and not row["closing_refs"]:
            errors.append(f"CLOSED_WITHOUT_EVIDENCE:{row['id']}")
        if row["lens"] == "EFFECTIVE_ACCESS":
            errors.append(f"ACCESS_FINDING_BELONGS_TO_SECURITY:{row['id']}")

    for row in data["option_review"]:
        if set(row["failing_refs"]) - known:
            errors.append(f"OPTION_REF_UNKNOWN:{row['id']}")
        if row["verdict"] == "DISCARD" and not (row["rule_refs"] and row["failing_refs"]):
            errors.append(f"DISCARD_WITHOUT_BASIS:{row['id']}")
        elif row["verdict"] == "DISCARD" and not any(states.get(ref) in BINDING for ref in row["rule_refs"]):
            errors.append(f"DISCARD_RULE_NOT_BINDING:{row['id']}")
        if row["verdict"] == "NEEDS_EVIDENCE" and not set(row["failing_refs"]) & findings:
            errors.append(f"MISSING_EVIDENCE_NOT_NAMED:{row['id']}")
        if row["reversal"] == "IMPOSSIBLE" and row["verdict"] not in ("DISCARD", "NEEDS_OWNER"):
            errors.append(f"IRREVERSIBLE_WITHOUT_OWNER:{row['id']}")
        if row["reversal"] == "UNDETERMINED" and row["verdict"] == "VIABLE":
            errors.append(f"VIABLE_WITHOUT_REVERSAL:{row['id']}")

    lenses = [row["lens"] for row in data["lens_review"]]
    if len(lenses) != len(set(lenses)):
        errors.append("DUPLICATE_LENS")
    at_risk = {row["lens"] for row in data["findings"]}
    to_security = [row for row in data["contributions"] if row["to"] == SECURITY]
    for row in data["lens_review"]:
        if row["result"] == "RISK":
            covered = to_security if row["lens"] == "EFFECTIVE_ACCESS" else row["lens"] in at_risk
            if not covered:
                errors.append(f"RISK_WITHOUT_FINDING:{row['lens']}")
        if row["result"] == "NO_RISK" and not row["source_refs"]:
            errors.append(f"NO_RISK_WITHOUT_SOURCE:{row['lens']}")

    check_findings(data, data["findings"] + data["contributions"], sources, outputs, errors)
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
    errors += [f"READY_WITHOUT:{name}" for name in ("affected_objects", "evidence_map") if not data[name]]
    receivers = {h["to"] for h in data["handoffs"]}
    if CONSUMER not in receivers:
        errors.append("HANDOFF_TO_PROGRAMMING_ANALYSIS_REQUIRED")
    if to_security and SECURITY not in receivers:
        errors.append("HANDOFF_TO_SECURITY_REQUIRED")
    if "ACCESS_FACTS" in signals and not to_security:
        errors.append("ACCESS_FACTS_WITHOUT_CONTRIBUTION")
    required = ("EFFECTIVE_ACCESS",) if signals == {"ACCESS_FACTS"} else LENSES + ((MONEY_LENS,) if "MONEY" in signals else ())
    errors += [f"LENS_MISSING:{lens}" for lens in required if lens not in lenses]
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


def negative_cases(mutate, login):
    """Un cambio por obligación; devuelve los códigos que el validador no detectó."""
    first = lambda name, **values: lambda d: d[name][0].update(values)
    cases = {
        "INVALID_TYPE": lambda d: d.update(risks="texto"),
        "SKILL_RUN_MISMATCH:0:status": lambda d: d["skill_runs"][0].update(result_status="REVIEW_READY"),
        "SKILL_RUN_MISMATCH:0:as_of": lambda d: d.update(as_of="2026-12-21"),
        "AS_OF_INVALID": lambda d: d.update(as_of="2026-02-31"),
        "REPEATED_STATEMENT": lambda d: d["findings"][1].update(statement=d["findings"][0]["statement"]),
        "NUMBER_WITHOUT_SOURCE": lambda d: d["findings"][0].update(statement=d["findings"][0]["statement"] + " Son 9876 casos."),
        "RECEIPT_UNRESOLVED": lambda d: d["conditions"][0].update(evidence_status="VERIFIED", receipt_refs=["EXEC-INVENTADO"]),
        "READY_WITHOUT_BUSINESS": lambda d: d.update(business="UNRESOLVED"),
        "SOURCE_BUSINESS_MISMATCH": lambda d: d["evidence_map"][0].update(business="SHARED"),
        "DISAGREEMENT_WITHOUT_QUESTION": lambda d: d.update(disagreements=[disagreement("OPEN")]),
        "DISAGREEMENT_CLOSED_WITHOUT_EVIDENCE": lambda d: d.update(disagreements=[disagreement("CLOSED")]),
        "DISAGREEMENT_OPEN_AT_CLOSE": lambda d: d.update(analysis_step="A9", disagreements=[disagreement("OPEN")]),
        "REF_WITHOUT_EVIDENCE:D1": lambda d: d.update(disagreements=[{**disagreement("OPEN"), "source_refs": ["desconocida"]}]),
        "REF_WITHOUT_EVIDENCE:OTRA": lambda d: d.update(manual_review=[{"skill_code": "OTRA", "reason": "Prueba", "compared_refs": ["x1"],
                                                                      "not_calculated": "Nada de este caso"}]),
        "INVALID_VALUE": first("findings", severity="URGENTE"),
        "EMPTY_TEXT": first("affected_objects", object=" - "),
        "MISSING_FIELD": lambda d: d["affected_objects"][0].pop("one_row_is"),
        "UNKNOWN_FIELD": first("affected_objects", nota="extra"),
        "DUPLICATE_EVIDENCE": lambda d: d["evidence_map"].append(d["evidence_map"][0]),
        "DUPLICATE_ID": first("affected_objects", id="T2"),
        "DUPLICATE_LENS": lambda d: d["lens_review"].append({**d["lens_review"][0], "id": "L99"}),
        "SOURCE_STATE_MISMATCH": lambda d: d["evidence_map"][0].update(state="VIGENTE"),
        "REF_WITHOUT_EVIDENCE": first("affected_objects", source_refs=["desconocida"]),
        "QUESTION_REF_UNKNOWN": lambda d: d["owner_questions"][0]["finding_refs"].append("F99"),
        "CONDITION_WITHOUT_BINDING_RULE": first("conditions", origin="EXISTING_RULE", rule_refs=[]),
        "PROPOSAL_WITHOUT_FINDING": first("conditions", finding_refs=[]),
        "RETENTION_WITHOUT_OWNER_QUESTION": first("conditions", kind="RETENTION"),
        "RULE_NOT_BINDING": first("findings", basis="RULE"),
        "CLOSED_WITHOUT_EVIDENCE": first("findings", state="CLOSED"),
        "NO_RISK_WITHOUT_SOURCE": lambda d: next(r for r in d["lens_review"] if r["result"] == "NO_RISK").update(source_refs=[]),
        "RISK_WITHOUT_FINDING": lambda d: next(r for r in d["lens_review"] if r["result"] != "RISK").update(result="RISK"),
        "READY_WITHOUT_ACTIVATION": lambda d: d["activation"].update(signals=[]),
        "READY_WITHOUT:affected_objects": lambda d: d.update(affected_objects=[]),
        "HANDOFF_TO_PROGRAMMING_ANALYSIS_REQUIRED": lambda d: d["handoffs"].pop(0),
        "A7_NEEDS_FRONTS": lambda d: d.update(analysis_step="A7"),
    }
    on_login = {
        "TOO_FEW_ITEMS": lambda d: d["owner_questions"][0].update(choices=[]),
        "OPTION_REF_UNKNOWN": lambda d: d["option_review"][0]["failing_refs"].append("F99"),
        "DISCARD_WITHOUT_BASIS": lambda d: d["option_review"][2].update(failing_refs=[]),
        "MISSING_EVIDENCE_NOT_NAMED": lambda d: d["option_review"][0].update(failing_refs=[]),
        "VIABLE_WITHOUT_REVERSAL": lambda d: d["option_review"][1].update(reversal="UNDETERMINED"),
        "A5_NEEDS_OPTIONS": lambda d: d.update(option_review=d["option_review"][:1]),
    }
    missed = [code for code, change in cases.items() if not any(e.startswith(code) for e in mutate(change))]
    return missed + [code for code, change in on_login.items() if not any(e.startswith(code) for e in mutate(change, login))]


def local_checks():
    good, login, access, text, missing, blocked = (read_json(ROOT / f"examples/{n}_output.json") for n in (
        "good", "login", "acceso", "not_applicable", "return", "blocked"))
    saly = read_json(ROOT / "examples/saly_output.json")

    def example(name):
        return validate(read_json(ROOT / f"examples/{name}.json"))

    def mutate(change, source=good):
        data = copy.deepcopy(source)
        change(data)
        return validate(data)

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
        "report_valid": validate(good) == [],
        "skill_finding_kept": mutate(lambda d: d["findings"][1].update(skill_finding_refs=["DIR-99"])) == [
            "SKILL_FINDING_LOST:DIR-02", "SKILL_FINDING_UNKNOWN:DIR-99"],
        "skill_run_required": "COMPARISON_REQUIRED" in mutate(lambda d: d.update(skill_runs=[], risks=["Podría haber demoras."])),
        "skill_run_must_open": mutate(lambda d: d["skill_runs"][0].update(receipt_ref="EXEC-SKILL-INVENTADO00001")).count("SKILL_RUN_UNRESOLVED:0") == 1,
        "unfinished_skill_rejected": unfinished_run(good) == ["SKILL_RUN_NOT_FINISHED:0"],
        "empty_statement_rejected": mutate(lambda d: d["findings"][0].update(statement="Se detectó un riesgo que debe revisarse.")) == [
            "FINDING_NOT_ANCHORED:F1"],
        "fixture_is_not_real_evidence": any(e.startswith("EVIDENCE_SOURCE_UNRESOLVED") for e in validate(good, {})),
        "contrast_for_judge": all(row["sources"] and all(row["sources"].values()) for row in contrast(good)) and all(
            all(row["skill"].values()) for row in contrast(good)),
        "saly_valid": validate(saly) == [] and saly["measures"][0]["state"] == "DEFINED",
        "candidate_cannot_discard": mutate(lambda d: d["option_review"][2].update(
            verdict="DISCARD", rule_refs=[d["findings"][4]["source_refs"][0]]), login) == ["DISCARD_RULE_NOT_BINDING:O3"],
        "money_lens_required": mutate(lambda d: (d["lens_review"].pop(10), d["findings"][1].update(lens="REVERSAL")), saly) == [
            "LENS_MISSING:MONEY_FLOW"],
        "candidate_cannot_define": mutate(lambda d: d["measures"][0].update(definition_refs=[d["findings"][5]["source_refs"][1]]), saly) == [
            "DEFINITION_NOT_BINDING:M1"],
        "mixed_business_rejected": any(e.startswith("BUSINESS_SOURCE_CONFLICT") for e in example("bad_other_business")),
        "shared_source_must_say_so": any(e.startswith("SOURCE_BUSINESS_MISMATCH") for e in mutate(
            lambda d: [e.update(business="SHARED") for e in d["evidence_map"]])),
        "quote_must_exist": mutate(lambda d: d["evidence_map"][0].update(quote="texto que no está")) == ["QUOTE_NOT_IN_SOURCE:0"],
        "definition_needs_question": "DEFINITION_WITHOUT_OWNER_QUESTION:M1" in mutate(
            lambda d: d["owner_questions"][0].update(finding_refs=["F1"])),
        "personal_data_rejected": mutate(lambda d: d["risks"].append("persona@example.com")) == [
            f"SECRET_OR_PERSONAL_DATA:$.risks[{len(good['risks'])}]"],
        "external_source_must_be_resolved": "EVIDENCE_SOURCE_UNRESOLVED:0" in mutate(
            lambda d: d["evidence_map"][0].update(source_ref="supabase://no-resuelta")),
        "every_obligation_rejects_its_defect": negative_cases(mutate, login) == [],
        "login_valid": validate(login) == [],
        "irreversible_needs_owner": mutate(lambda d: d["option_review"][1].update(reversal="IMPOSSIBLE"), login) == [
            "IRREVERSIBLE_WITHOUT_OWNER:O2"],
        "access_valid": validate(access) == [] and not access["findings"],
        "access_needs_contribution": "ACCESS_FACTS_WITHOUT_CONTRIBUTION" in mutate(lambda d: d.update(contributions=[]), access),
        "access_reaches_security": mutate(lambda d: d.update(handoffs=d["handoffs"][:1]), access) == ["HANDOFF_TO_SECURITY_REQUIRED"],
        "access_finding_rejected": "ACCESS_FINDING_BELONGS_TO_SECURITY:F1" in mutate(
            lambda d: d["findings"][0].update(lens="EFFECTIVE_ACCESS")),
        "text_not_applicable": validate(text) == [] and text["status"] == "NOT_APPLICABLE",
        "text_with_content_rejected": mutate(lambda d: d.update(fronts=[{"id": "N1", "front": "Datos", "state": "CLOSED", "reason": "x"}]),
                                             text) == ["NOT_APPLICABLE_WITH_CONTENT"],
        "missing_definition_returns": validate(missing) == [] and not missing["measures"] and not missing["conditions"],
        "return_without_reason_rejected": mutate(lambda d: d.update(risks=[]), missing) == ["FAILURE_REQUIRES_REASON_AND_SUSPENDED_HANDOFFS"],
        "unsafe_blocked": validate(blocked) == [] and blocked["status"] == "BLOCK_PIPELINE",
        "blocked_cannot_handoff": mutate(lambda d: d.update(handoffs=good["handoffs"]), blocked) == ["FAILURE_REQUIRES_REASON_AND_SUSPENDED_HANDOFFS"],
        "invented_definition": example("bad_output") == ["DEFINITION_NOT_BINDING:M1"],
        "possible_as_fact": example("bad_possible_as_fact") == ["OBSERVED_WITHOUT_READING:F2"],
        "concurrency_omitted": example("bad_concurrency_omitted") == [
            "DUPLICATE_LENS", "LENS_MISSING:CONCURRENCY"],
        "claimed_as_working": example("bad_claimed_as_working") == ["VERIFIED_WITHOUT_RECEIPT:C1"],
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
