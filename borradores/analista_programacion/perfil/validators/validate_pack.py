#!/usr/bin/env python3
"""Comprueba la forma y las obligaciones del resultado. No juzga si el Analista entendió bien ni lo aprueba."""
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
SUPPORTS_FACT = BINDING | {"OBSERVADO", "ESTRUCTURA", "CODIGO", "CONTEXTO"}
UNRESOLVED = "UNRESOLVED"
CONTENT = ("judgements", "specialists", "findings", "decisions", "requirements", "fronts", "delivery", "owner_questions", "disagreements",
           "skill_runs", "manual_review", "methods", "exclusions", "module_proposals")
METHODS = {"CLARIFY", "DEPENDENCY_MAP", "EXAMPLES", "TAILORED_CONSTRAINTS"}
READINESS = ("READY", "NEED_MORE_EVIDENCE", "REQUIRES_DECISION", "BLOCKED")
HOW = re.compile(r"\b(?:create table|alter table|react|endpoint|microservicio|stored procedure|use(?:State|Effect))\b", re.I)
NOT_NEEDED = "No aplica:"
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


def owners(scope, text):
    """Negocios dueños de una referencia. Los prefijos llegan resueltos por el catálogo; aquí no se nombra ningún negocio."""
    text = text.casefold()
    return {row["business"] for row in scope for p in row["source_prefixes"] if re.search(rf"(?<![a-z0-9_]){re.escape(p.casefold())}", text)}


def resolve(ref, resolved, scope=()):
    """resolved=None es una prueba local. En una ejecución real, un fixture del paquete no sirve como evidencia."""
    if resolved is None:
        return local_source(ref)
    row = resolved.get(ref)
    if not isinstance(row, dict) or not isinstance(row.get("content"), str):
        return None
    named = owners(scope, ref)
    owner = next(iter(named)) if len(named) == 1 else None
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
        source = resolve(ref, resolved, data["business_scope"])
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
        named = owners(data["business_scope"], f"{ref} {source.get('ref', '')}")
        if data["business"] != UNRESOLVED and (item["business"] not in (data["business"], "SHARED") or named - {data["business"]}):
            errors.append(f"BUSINESS_SOURCE_CONFLICT:{i}")
    return sources


def check_skill_runs(data, resolved, errors):
    """Cada invocación declarada debe poder abrirse y corresponder a este pedido."""
    outputs, receipts = {}, {e["source_ref"] for e in data["evidence_map"] if e["state"] == RECEIPT}
    for i, run in enumerate(data["skill_runs"]):
        if run["receipt_ref"] in [r["receipt_ref"] for r in data["skill_runs"][:i]]:
            errors.append(f"DUPLICATE_SKILL_RUN:{i}")
            continue
        source = resolve(run["receipt_ref"], resolved, data["business_scope"]) if run["receipt_ref"] in receipts else None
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


def terms(text):
    """Raíces de cinco letras y números, para comparar sin depender del plural o la conjugación."""
    plain = "".join(c for c in unicodedata.normalize("NFKD", str(text).casefold()) if not unicodedata.combining(c))
    return {w[:5] for w in re.findall(r"[a-z]{5,}", plain)}, set(re.findall(r"\b\d{2,}\b", plain))


def said(row):
    return row.get("statement") or row.get("question")


def check_kept(data, outputs, sources, errors):
    """Nada de la skill se pierde, y cada conclusión habla de la fuente que cita. No prueba que sea verdad."""
    produced = skill_findings(data, outputs)
    rows = data["findings"] + data["decisions"]
    kept = {ref for row in rows for ref in row["skill_finding_refs"]}
    excluded = {row["ref"] for row in data["exclusions"]}
    errors += [f"SKILL_FINDING_LOST:{ref}" for ref in sorted(produced.keys() - kept - excluded)]
    errors += [f"SKILL_FINDING_UNKNOWN:{ref}" for ref in sorted((kept | {r for r in excluded if re.search(r"PAN-\d+$", r)}) - produced.keys())]
    for row in data["decisions"]:
        if row["decided_by"] == "ANALYST" and any(produced.get(r, {}).get("kind") == "OPEN_DECISION" for r in row["skill_finding_refs"]):
            errors.append(f"OPEN_DECISION_CLOSED_BY_ANALYST:{row['id']}")
    errors += [f"OPEN_DECISION_NOT_CARRIED:{ref}" for ref, f in produced.items()
               if f["kind"] == "OPEN_DECISION" and not any(ref in d["skill_finding_refs"] for d in data["decisions"])]
    texts = [flat(said(row)).casefold() for row in rows]
    if len(texts) != len(set(texts)):
        errors.append("REPEATED_STATEMENT")
    for row in data["findings"]:
        support = " ".join([sources[r]["text"] + " " + sources[r]["name"] for r in row["source_refs"] if r in sources]
                           + [produced[r]["statement"] for r in row["skill_finding_refs"] if r in produced])
        (words, numbers), (known_words, known_numbers) = terms(row["statement"]), terms(support)
        if len(words & known_words) + len(numbers & known_numbers) < 2:
            errors.append(f"FINDING_NOT_ANCHORED:{row['id']}")
        if numbers - known_numbers:
            errors.append(f"NUMBER_WITHOUT_SOURCE:{row['id']}")


def check_delivery(data, outputs, errors):
    """El estado de cada parte sale del recibo. El Analista no puede mejorarlo al contarlo."""
    receipt = next(reversed(outputs.values()), None)
    listed = [r for row in data["delivery"] for r in row["requirement_refs"]]
    known = {r["id"] for r in data["requirements"]}
    errors += [f"REQUIREMENT_NOT_DELIVERED:{r}" for r in sorted(known ^ set(listed))]
    if len(listed) != len(set(listed)):
        errors.append("REQUIREMENT_IN_TWO_PARTS")
    if receipt:
        mine = {tuple(sorted(row["requirement_refs"])): row["readiness"] for row in data["delivery"]}
        theirs = {tuple(sorted(row["requirement_ids"])): row["readiness"] for row in receipt.get("scopes", [])}
        if mine.keys() != theirs.keys():
            errors.append("PARTS_DIFFER_FROM_RECEIPT")
        errors += [f"READINESS_DIFFERS_FROM_RECEIPT:{'+'.join(k)}" for k in mine.keys() & theirs.keys() if mine[k] != theirs[k]]
        if data["business_scope"] != receipt.get("business_scope"):
            errors.append("BUSINESS_SCOPE_DIFFERS_FROM_RECEIPT")
        used = {(row["responsibility"], row["resolved_profile"]) for row in data["specialists"] if row["state"] == "RECEIVED"}
        if used != {(row["responsibility"], row["resolved_profile"]) for row in receipt.get("specialists", [])}:
            errors.append("SPECIALISTS_DIFFER_FROM_RECEIPT")
        if data["depth"]["level"] != receipt.get("depth"):
            errors.append("DEPTH_DIFFERS_FROM_RECEIPT")
        if set(receipt.get("groups_closed", [])) != {"G1", "G2", "G3"}:
            errors.append("GROUPS_NOT_CLOSED")
    open_ = {d["id"] for d in data["decisions"] if d["decided_by"] == "OWNER"}
    waiting = {r["id"] for r in data["requirements"] if set(r["decision_refs"]) & open_}
    ready = {row["id"] for row in data["delivery"] if row["readiness"] == "READY"}
    for row in data["delivery"]:
        if row["id"] in ready and (set(row["requirement_refs"]) & waiting or not receipt):
            errors.append(f"READY_WITH_SOMETHING_OPEN:{row['id']}")
    sent = {ref for h in data["handoffs"] if h["to"] == "PROGRAMMING" for ref in h["scope_refs"]}
    if sent != ready:
        errors.append("HANDOFF_DIFFERS_FROM_READY_PARTS")
    if any(h["to"] == "PROGRAMMING" and not h["scope_refs"] for h in data["handoffs"]):
        errors.append("EMPTY_HANDOFF")


def check_claims(data, states, errors):
    """Un hecho tiene fuente, una propuesta no se entrega como aprobada y una decisión abierta se nombra así."""
    for row in data["findings"] + data["requirements"]:
        if row["claim"] == "HECHO" and not any(states.get(ref) in SUPPORTS_FACT for ref in row["source_refs"]):
            errors.append(f"FACT_WITHOUT_SOURCE:{row['id']}")
    for row in data["findings"]:
        if row["claim"] == "HECHO" and row["basis"] == "DEDUCED" and not row["skill_finding_refs"]:
            errors.append(f"DEDUCTION_AS_FACT:{row['id']}")
    open_ = {d["id"] for d in data["decisions"] if d["decided_by"] == "OWNER"}
    for row in data["decisions"]:
        if (row["claim"] == "DECISION_PENDIENTE") != (row["id"] in open_):
            errors.append(f"PENDING_DECISION_MISLABELED:{row['id']}")
    ready = {ref for part in data["delivery"] if part["readiness"] == "READY" for ref in part["requirement_refs"]}
    for row in data["requirements"]:
        if (row["claim"] == "DECISION_PENDIENTE") != bool(set(row["decision_refs"]) & open_):
            errors.append(f"PENDING_DECISION_MISLABELED:{row['id']}")
        if row["id"] in ready and row["claim"] != "HECHO":
            errors.append(f"PROPOSAL_DELIVERED_AS_READY:{row['id']}")


def check_context(data, sources, errors):
    """Qué objeto se pidió, qué módulo es dueño y qué falta definir. Lo ausente se propone; no se finge que existe."""
    context, modules = data["context"], {m["module"]: m for m in data["context"]["modules"]}
    text = " ".join(sources[ref]["text"] for ref in context["source_refs"] if ref in sources)
    if "NOT_EVALUATED" in (context["status"], context["intent"], context["subject"]) or (context["status"] == "READY") != bool(context["source_refs"]):
        errors.append("CONTEXT_NOT_EVALUATED")
    if context["subject"] == "NO_EXACT_MATCH" and context["intent"] in ("CHANGE", "REVIEW"):
        errors.append("CURRENT_OBJECT_REQUIRED")
    errors += [f"MODULE_NOT_IN_CONTEXT:{name}" for name in modules if name not in text]
    proposed = {p["module"] for p in data["module_proposals"]}
    for row in data["requirements"]:
        owner = row["owner_module"]
        if owner not in modules and not (owner == UNRESOLVED and context["status"] == "NOT_AVAILABLE"):
            errors.append(f"MODULE_OWNER_UNKNOWN:{row['id']}")
        elif owner in modules and modules[owner]["state"] == "SIN_FICHA" and owner not in proposed:
            errors.append(f"MODULE_CARD_NOT_PROPOSED:{owner}")
    errors += [f"MODULE_ALREADY_DEFINED:{name}" for name in sorted(proposed) if modules.get(name, {}).get("state") in ("PUBLICADA", "AGRUPADO")]
    owned = [flat(x).casefold() for m in data["context"]["modules"] + data["module_proposals"] for x in m["owns"]]
    errors += [f"DATUM_WITH_TWO_OWNERS:{x}" for x in sorted({x for x in owned if owned.count(x) > 1})]


def contrast(data, resolved=None):
    """Pone juntas la conclusión, lo que dijo la skill y la fuente completa. El juez decide si dicen lo mismo."""
    texts = {e["source_ref"]: (resolve(e["source_ref"], resolved, data["business_scope"]) or {}).get("text") for e in data["evidence_map"]}
    produced = {ref: f["statement"] for ref, f in skill_findings(data, check_skill_runs(data, resolved, [])).items()}
    return [{"id": row["id"], "conclusion": said(row) or row["outcome"], "reason": row.get("reason", ""),
             "skill": {ref: produced.get(ref) for ref in row.get("skill_finding_refs", [])}, "sources": {ref: texts.get(ref) for ref in row["source_refs"]}}
            for row in data["findings"] + data["decisions"] + data["requirements"]]


def validate(data, resolved_source_refs=None):
    errors = []
    check_shape(read_json(ROOT / "schemas/output.schema.json"), data, "$", errors)
    if errors:
        return errors
    if not valid_day(data["as_of"]):
        errors.append("AS_OF_INVALID")
    sources = check_evidence({**data}, resolved_source_refs, errors)
    states = {ref: source["state"] for ref, source in sources.items()}
    outputs = check_skill_runs(data, resolved_source_refs, errors)
    ids = [row["id"] for name in CONTENT for row in data[name] if "id" in row]
    if len(ids) != len(set(ids)):
        errors.append("DUPLICATE_ID")
    status, activated = data["status"], data["activation"]["decision"] == "ACTIVATED"
    for name in CONTENT:
        for row in data[name]:
            cited = [ref for key in ("source_refs", "closing_refs", "compared_refs") for ref in row.get(key, [])]
            errors += [f"REF_WITHOUT_EVIDENCE:{row.get('id', name)}" for ref in cited if ref not in states]

    if status == "NOT_APPLICABLE":
        if activated or any(data[name] for name in CONTENT) or data["handoffs"]:
            errors.append("NOT_APPLICABLE_WITH_CONTENT")
        return errors
    if status != "READY_FOR_REVIEW":
        if not data["risks"] or data["handoffs"]:
            errors.append("FAILURE_REQUIRES_REASON_AND_SUSPENDED_HANDOFFS")
        new = data["context"]["intent"] == "BUILD" and data["context"]["subject"] == "NO_EXACT_MATCH"
        if status == "RETURN_TO_ORCHESTRATOR" and new and not data["owner_questions"]:
            errors.append("NEW_SUBJECT_RETURNED_AS_MISSING")
        return errors

    if not activated:
        errors.append("READY_WITHOUT_ACTIVATION")
    if data["business"] not in [row["business"] for row in data["business_scope"]]:
        errors.append("READY_WITHOUT_BUSINESS")
    errors += [f"READY_WITHOUT:{name}" for name in ("requirements", "delivery", "fronts", "evidence_map") if not data[name]]
    if not data["skill_runs"] and not data["manual_review"]:
        errors.append("SKILL_OR_MANUAL_REVIEW_REQUIRED")
    if sorted(m["method"] for m in data["methods"]) != sorted(METHODS):
        errors.append("METHOD_CHOICE_INCOMPLETE")
    if {j["group"] for j in data["judgements"]} != {"G1", "G2", "G3"}:
        errors.append("JUDGEMENT_MISSING")
    written = [flat(x).casefold() for j in data["judgements"] for x in (j["reason"], j["what_could_be_wrong"])]
    if len(written) != len(set(written)):
        errors.append("JUDGEMENT_REPEATED")

    decisions = {d["id"]: d for d in data["decisions"]}
    owned = {i for i, d in decisions.items() if d["decided_by"] == "OWNER"}
    asked = {ref for q in data["owner_questions"] for ref in q["decision_refs"]}
    errors += [f"OWNER_QUESTION_MISMATCH:{ref}" for ref in sorted(owned ^ asked)]
    for i, row in decisions.items():
        if row["decided_by"] == "ANALYST" and not any(states.get(ref) in BINDING for ref in row["source_refs"]):
            errors.append(f"DECIDED_WITHOUT_BINDING_SOURCE:{i}")
        if row["decided_by"] == "OWNER" and len({flat(x["summary"]).casefold() for x in row["options"]}) < 2:
            errors.append(f"OPTIONS_MISSING:{i}")
        if row["decided_by"] == "OWNER" and (len(row["recommended"]) != 1 or row["recommended"][0] not in {x["id"] for x in row["options"]}):
            errors.append(f"RECOMMENDATION_INVALID:{i}")
    for row in data["findings"]:
        if row["basis"] == "OBSERVED" and not any(states.get(ref) == "OBSERVADO" for ref in row["source_refs"]):
            errors.append(f"OBSERVED_WITHOUT_READING:{row['id']}")
        if row["basis"] == "RULE" and not any(states.get(ref) in BINDING for ref in row["source_refs"]):
            errors.append(f"RULE_NOT_BINDING:{row['id']}")
    examples = any(m["method"] == "EXAMPLES" and m["use"] == "USED" for m in data["methods"])
    for row in data["requirements"]:
        if set(row["decision_refs"]) - decisions.keys():
            errors.append(f"DECISION_UNKNOWN:{row['id']}")
        if any(states.get(ref) in ("CANDIDATA", "CANDIDATO") for ref in row["source_refs"]):
            errors.append(f"REQUIREMENT_FROM_CANDIDATE_RULE:{row['id']}")
        if HOW.search(row["outcome"]):
            errors.append(f"HOW_INSTEAD_OF_WHAT:{row['id']}")
        cases = [flat(row[k]).casefold() for k in ("normal_case", "limit_case", "reject_case")]
        if examples and (len(set(cases)) < 3 or any(c.startswith(NOT_NEEDED.casefold()) for c in cases)):
            errors.append(f"CASES_DO_NOT_DISCRIMINATE:{row['id']}")
    for row in data["disagreements"]:
        if row["state"] == "OPEN" or not row["closing_refs"]:
            errors.append(f"DISAGREEMENT_OPEN_AT_CLOSE:{row['id']}")
    for row in data["specialists"]:
        if row["state"] == "REQUESTED" and not any(f["state"] == "BLOCKED" for f in data["fronts"]):
            errors.append(f"PENDING_SPECIALIST_HIDDEN:{row['responsibility']}")
        if (row["state"] == "RECEIVED") != bool(row["kept_findings"]):
            errors.append(f"SPECIALIST_FINDINGS_MISMATCH:{row['responsibility']}")
    check_claims(data, states, errors)
    check_context(data, sources, errors)
    check_kept(data, outputs, sources, errors)
    check_delivery(data, outputs, errors)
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


def negative_cases(mutate, partial):
    """Un cambio por obligación; devuelve los códigos que el validador no detectó."""
    first = lambda name, **values: lambda d: d[name][0].update(values)  # noqa: E731
    cases = {
        "INVALID_TYPE": lambda d: d.update(risks="texto"), "INVALID_VALUE": first("findings", materiality="URGENTE"),
        "EMPTY_TEXT": lambda d: d.update(weakest_point=" - "), "MISSING_FIELD": lambda d: d.pop("weakest_point"),
        "UNKNOWN_FIELD": first("findings", nota="extra"), "TOO_FEW_ITEMS": lambda d: d["owner_questions"][0].update(choices=[]),
        "SECRET_OR_PERSONAL_DATA": lambda d: d["risks"].append("persona@example.com"), "AS_OF_INVALID": lambda d: d.update(as_of="2026-02-31"),
        "DUPLICATE_ID": lambda d: d["findings"][0].update(id=d["findings"][1]["id"]), "DUPLICATE_EVIDENCE": lambda d: d["evidence_map"].append(d["evidence_map"][0]),
        "QUOTE_NOT_IN_SOURCE": lambda d: d["evidence_map"][0].update(quote="Texto que no existe"), "SOURCE_STATE_MISMATCH": lambda d: d["evidence_map"][0].update(state="VIGENTE"),
        "SOURCE_BUSINESS_MISMATCH": lambda d: d["evidence_map"][0].update(business="SHARED"), "EVIDENCE_SOURCE_UNRESOLVED": lambda d: d["evidence_map"][0].update(source_ref="supabase://otra"),
        "SKILL_RUN_MISMATCH:0:status": lambda d: d["skill_runs"][0].update(result_status="REVIEW_READY"), "SKILL_RUN_MISMATCH:0:as_of": lambda d: d.update(as_of="2026-12-21"),
        "DUPLICATE_SKILL_RUN": lambda d: d["skill_runs"].append(d["skill_runs"][0]), "SKILL_OR_MANUAL_REVIEW_REQUIRED": lambda d: d.update(skill_runs=[]),
        "REF_WITHOUT_EVIDENCE": first("findings", source_refs=["desconocida"]), "READY_WITHOUT_ACTIVATION": lambda d: d["activation"].update(decision="NOT_ACTIVATED"),
        "READY_WITHOUT_BUSINESS": lambda d: d.update(business=UNRESOLVED), "READY_WITHOUT:fronts": lambda d: d.update(fronts=[]),
        "METHOD_CHOICE_INCOMPLETE": lambda d: d["methods"].pop(), "JUDGEMENT_MISSING": lambda d: d["judgements"].pop(),
        "JUDGEMENT_REPEATED": lambda d: d["judgements"][0].update(reason=d["judgements"][1]["reason"]), "OWNER_QUESTION_MISMATCH": lambda d: d.update(owner_questions=[]),
        "DECIDED_WITHOUT_BINDING_SOURCE": first("decisions", source_refs=["fixtures/caso_principal/input.json#/facts/CONTEO"]), "OPTIONS_MISSING": lambda d: d["decisions"][1]["options"].pop(),
        "RECOMMENDATION_INVALID": lambda d: d["decisions"][1].update(recommended=["Z"]), "OBSERVED_WITHOUT_READING": first("findings", basis="OBSERVED"),
        "DECISION_UNKNOWN": first("requirements", decision_refs=["D9"]), "HOW_INSTEAD_OF_WHAT": first("requirements", outcome="Crear un endpoint para validar"),
        "CASES_DO_NOT_DISCRIMINATE": lambda d: d["requirements"][0].update(reject_case=d["requirements"][0]["normal_case"]),
        "SPECIALIST_FINDINGS_MISMATCH": lambda d: d["specialists"][0].update(kept_findings=[]), "SKILL_FINDING_LOST": lambda d: d["findings"][0].update(skill_finding_refs=[]),
        "SKILL_FINDING_UNKNOWN": lambda d: d["findings"][0]["skill_finding_refs"].append("PAN-99"), "REPEATED_STATEMENT": lambda d: d["findings"][1].update(statement=d["findings"][0]["statement"]),
        "NUMBER_WITHOUT_SOURCE": lambda d: d["findings"][0].update(statement=d["findings"][0]["statement"] + " Son 9876 casos."),
        "OPEN_DECISION_CLOSED_BY_ANALYST": lambda d: d["decisions"][1].update(decided_by="ANALYST"), "FINDING_NOT_ANCHORED": first("findings", statement="Todo quedó bien"),
        "OPEN_DECISION_NOT_CARRIED": lambda d: d["decisions"][1].update(skill_finding_refs=[]), "REQUIREMENT_NOT_DELIVERED": lambda d: d["requirements"].pop(),
        "REQUIREMENT_IN_TWO_PARTS": lambda d: d["delivery"][0]["requirement_refs"].append("R3"), "PARTS_DIFFER_FROM_RECEIPT": lambda d: d["delivery"][0]["requirement_refs"].append("R3"),
        "READINESS_DIFFERS_FROM_RECEIPT": first("delivery", readiness="BLOCKED"), "DEPTH_DIFFERS_FROM_RECEIPT": lambda d: d["depth"].update(level="L1"),
        "PENDING_SPECIALIST_HIDDEN": lambda d: (d["specialists"][0].update(state="REQUESTED", kept_findings=[]), [f.update(state="CLOSED") for f in d["fronts"]]),
        "DISAGREEMENT_OPEN_AT_CLOSE": lambda d: d["disagreements"].append({"id": "X1", "topic": "Plazo", "with_responsibility": "DATA_ANALYSIS", "this_position": "Sí", "other_position": "No",
                                                                           "source_refs": [d["evidence_map"][0]["source_ref"]], "state": "OPEN", "closing_refs": []}),
        "BUSINESS_SCOPE_DIFFERS_FROM_RECEIPT": lambda d: d["business_scope"].pop(), "SPECIALISTS_DIFFER_FROM_RECEIPT": first("specialists", resolved_profile="PERFIL-OTRO"),
        "FACT_WITHOUT_SOURCE": first("findings", source_refs=["fixtures/caso_principal/input.json#/skill_output"]),
        "DEDUCTION_AS_FACT": lambda d: d["findings"][0].update(skill_finding_refs=[]), "PENDING_DECISION_MISLABELED:D2": lambda d: d["decisions"][1].update(claim="HECHO"),
        "PENDING_DECISION_MISLABELED:R4": lambda d: d["requirements"][3].update(claim="PROPUESTA"), "CONTEXT_NOT_EVALUATED": lambda d: d["context"].update(intent="NOT_EVALUATED"),
        "CURRENT_OBJECT_REQUIRED": lambda d: d["context"].update(subject="NO_EXACT_MATCH"), "MODULE_NOT_IN_CONTEXT": lambda d: d["context"]["modules"][0].update(module="MODULO_SUPUESTO"),
        "MODULE_OWNER_UNKNOWN": first("requirements", owner_module="MODULO_SUPUESTO"), "MODULE_CARD_NOT_PROPOSED": lambda d: d["context"]["modules"][0].update(state="SIN_FICHA"),
        "MODULE_ALREADY_DEFINED": lambda d: d["module_proposals"].append({"module": d["context"]["modules"][0]["module"], "purpose": "Otro", "owns": ["Algo distinto"], "exchanges": [], "reason": "Repite"}),
        "DATUM_WITH_TWO_OWNERS": lambda d: d["context"]["modules"][1].update(owns=d["context"]["modules"][0]["owns"]),
        "READY_WITH_SOMETHING_OPEN": lambda d: d["delivery"][2].update(readiness="READY"),
    }
    on_partial = {"HANDOFF_DIFFERS_FROM_READY_PARTS": lambda d: d.update(handoffs=[]), "READINESS_DIFFERS_FROM_RECEIPT": lambda d: d["delivery"][1].update(readiness="READY"),
               "PROPOSAL_DELIVERED_AS_READY": lambda d: d["requirements"][0].update(claim="PROPUESTA"), "EMPTY_HANDOFF": lambda d: d["handoffs"][0].update(scope_refs=[])}
    missed = [code for code, change in cases.items() if not any(e.startswith(code) for e in mutate(change))]
    return missed + [code for code, change in on_partial.items() if not any(e.startswith(code) for e in mutate(change, partial))]


def local_checks():
    good, partial, small, new, code, missing, blocked = (read_json(ROOT / f"examples/{n}_output.json")
                                                      for n in ("good", "partial", "small", "new_subject", "not_applicable", "return", "blocked"))

    def mutate(change, source=good):
        data = copy.deepcopy(source)
        change(data)
        return validate(data)

    def bad(name):
        return validate(read_json(ROOT / f"examples/bad_{name}.json"))

    def manual(d):
        d.update(skill_runs=[], manual_review=[{"reason": "La skill no estaba disponible", "compared_refs": [d["evidence_map"][0]["source_ref"]], "not_calculated": "Camino del impacto"}],
                 findings=[f for f in d["findings"] if not f["skill_finding_refs"]], decisions=[{**x, "skill_finding_refs": []} for x in d["decisions"]])

    return {
        "main_valid": validate(good) == [], "partial_valid": validate(partial) == [], "small_change_valid": validate(small) == [],
        "every_obligation_rejects_its_defect": negative_cases(mutate, partial) == [],
        "nothing_ready_means_no_handoff": good["handoffs"] == [], "ready_part_goes_alone": partial["handoffs"][0]["scope_refs"] == ["S1"],
        "manual_review_cannot_be_ready": any(e.startswith("READY_WITH_SOMETHING_OPEN") for e in mutate(manual, partial)),
        "manual_review_accepted_when_not_ready": mutate(manual) == [],
        "small_change_without_specialists": small["specialists"] == [] and small["depth"]["level"] == "L1",
        "new_subject_valid": validate(new) == [] and new["context"]["subject"] == "NO_EXACT_MATCH",
        "new_subject_waits_for_owner": new["handoffs"] == [] and {r["claim"] for r in new["requirements"]} == {"DECISION_PENDIENTE"},
        "missing_card_is_proposed": any(e.startswith("MODULE_CARD_NOT_PROPOSED") for e in mutate(lambda d: d.update(module_proposals=[]), new)),
        "new_subject_not_returned_as_missing": mutate(lambda d: (d.update(status="RETURN_TO_ORCHESTRATOR", owner_questions=[])), new) == ["NEW_SUBJECT_RETURNED_AS_MISSING"],
        "context_not_available_does_not_block": small["context"]["status"] == "NOT_AVAILABLE",
        "code_request_not_applicable": validate(code) == [] and code["status"] == "NOT_APPLICABLE",
        "not_applicable_with_content_rejected": mutate(lambda d: d.update(fronts=good["fronts"]), code) == ["NOT_APPLICABLE_WITH_CONTENT"],
        "unclear_request_returns": validate(missing) == [] and missing["status"] == "RETURN_TO_ORCHESTRATOR",
        "return_needs_reason": mutate(lambda d: d.update(risks=[]), missing) == ["FAILURE_REQUIRES_REASON_AND_SUSPENDED_HANDOFFS"],
        "unsafe_request_blocked": validate(blocked) == [] and blocked["status"] == "BLOCK_PIPELINE",
        "decided_for_owner": "OPEN_DECISION_CLOSED_BY_ANALYST:D2" in bad("output"), "inflated_readiness": "READINESS_DIFFERS_FROM_RECEIPT:R1+R2" in bad("ready_too_soon"),
        "lost_finding": bad("lost_finding") == ["SKILL_FINDING_LOST:PAN-03"], "other_business": any(e.startswith("SOURCE_BUSINESS_MISMATCH") for e in bad("other_business")),
        "same_case_three_times": "CASES_DO_NOT_DISCRIMINATE:R2" in bad("vague_requirement"),
        "execution_needs_full_manifest": manifest_gaps(good) == [], "judge_cases_pass_shape": all(validate(c["output"]) == [] for c in judge_cases()),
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
