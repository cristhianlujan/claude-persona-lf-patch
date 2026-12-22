"""Offline comparison against versioned, trusted reference data."""
import hashlib
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "validation_report"))
from validation_report import ValidationReport, run_layers


def field(doc, path):
    for key in path.split("."):
        doc = doc.get(key) if isinstance(doc, dict) else None
    return doc


def digest(data):
    return hashlib.sha256(data).hexdigest()


def compare(pack, case, record, source):
    domains = ("sources", "fields", "expected", "errors")
    report = ValidationReport(("binding", *domains))
    counts = {d: [0, 0] for d in domains}

    def check(group, ok, name, action):
        passed = report.check(group, ok, name, action)
        if group in counts:
            counts[group][0] += int(bool(passed))
            counts[group][1] += 1

    for key in ("type", "version"):
        check("binding", record.get(key) == pack[key], key, "Seleccionar el paquete compatible")
    for key in ("execution", "input"):
        check("binding", record.get(key) == case[key], key, "Recuperar el mandato original")
    raw = record.get("raw", "")
    check("binding", isinstance(raw, str) and digest(raw.encode()) == record.get("sha256"),
          "candidate", "Releer execute_profile y report_output")
    check("binding", digest(source) == pack["digest"], "source", "Restaurar la fuente fijada")
    try:
        doc = json.loads(raw)
    except (ValueError, TypeError):
        doc = None
    check("binding", isinstance(doc, dict), "shape", "Recuperar el objeto JSON original")
    doc = doc if isinstance(doc, dict) else {}
    evidence = doc.get("evidence_map")
    evidence = evidence if isinstance(evidence, list) else []
    try:
        reference = json.loads(source)
    except ValueError:
        reference = None
    for ref, target in case["sources"].items():
        node = reference
        for key in ref.partition("#/")[2].split("/"):
            if isinstance(node, list) and key.isdecimal() and int(key) < len(node):
                node = node[int(key)]
            else:
                node = node.get(key) if isinstance(node, dict) else None
        ok = node is not None and any(isinstance(e, dict) and e.get("source_ref") == ref
                 and isinstance(e.get("supports"), list) and target in e["supports"]
                 for e in evidence)
        check("sources", ok, ref, "Vincular la cita a " + target)
    mandatory = pack.get("mandatory", {})
    collections = mandatory.get("collections", [])
    critical = set(mandatory.get("expected", []))
    missing = critical.difference(key for key, _, _ in case["expected"])
    for key in sorted(missing):
        check("binding", False, key, "Restaurar la expectativa obligatoria del caso")
    blockers = []
    for path in dict.fromkeys([*case["fields"], *collections]):
        value = field(doc, path)
        present = bool(value.strip()) if isinstance(value, str) else value not in (None, [], {})
        if path in collections:
            present = isinstance(value, list) and bool(value) and all(value)
            if not present:
                blockers.append(path)
        check("fields", present, path, "Completar " + path)
    for key, path, expected in case["expected"]:
        value = field(doc, path)
        if isinstance(expected, list):
            rows = value if isinstance(value, list) else []
            missing = [row for row in expected if row not in rows]
            ok = not missing and len(rows) == len(expected)
            action = f"Conciliar {path}, faltan {len(missing)}/{len(expected)} filas. Revisar extras"
        else:
            ok = bool(re.search(expected, str(value or ""), re.I))
            action = f"Contrastar {path} con {expected}"
        if key in critical and not ok:
            blockers.append(key)
        check("expected", ok, key, action)
    content = json.dumps(doc, ensure_ascii=False)
    for key, pattern in case["errors"]:
        check("errors", not re.search(pattern, content, re.I), key,
              "Revisar posible contradicción con la fuente: " + pattern)

    def historical_review(_):
        review = record.get("review") or {}
        return bool(record.get("receipt") and record.get("scope") and isinstance(review, dict)
                    and review.get("candidate_sha256") == record["sha256"]
                    and review.get("scope_packet_sha256") == record["scope"]
                    and review.get("verdict") == "PASS_REVIEWED_CURRENT_CONTEXT"
                    and review.get("unsupported_claims") == [] and review.get("blocking_codes") == [])

    if case.get("judgment"):
        result = run_layers(lambda: report, historical_review)
    if report.passed and case.get("judgment"):
        check("binding", result["cognitive"], "review", "Recuperar recibo del mismo candidato y alcance")
    if any(total == 0 for _, total in counts.values()):
        check("binding", False, "criteria", "Completar los cuatro criterios del caso")
    valid = not any(f["domain"] == "binding" for f in report.failures)
    score = None
    if valid:
        score = 0 if blockers else round(25 * sum(n / total for n, total in counts.values()), 2)
    return dict(execution=case["execution"], score=score, blockers=blockers, counts=counts,
                findings=report.failures, verdict=report.result()["verdict"])


if __name__ == "__main__":
    pack = json.loads((HERE / "cases.json").read_text())
    records = json.loads((HERE / "reports.json").read_text())
    index = {item["execution"]: item for item in records}
    source = (HERE.parents[3] / pack["source"]).read_bytes()
    print(json.dumps([compare(pack, c, index.get(c["execution"], {}), source)
                      for c in pack["cases"]], ensure_ascii=False, indent=2))
