"""Test evidence belongs to the comparison, never to an untyped skill output."""
import hashlib
import json

from ..validation_report.validation_report import ValidationReport


def evidence(raw, cases, module_sha256, revision, row_id, executed_at):
    observed = json.loads(raw)
    report = ValidationReport(["origin", "cases"], name="comparison")
    report.check("origin", observed.get("module_sha256") == module_sha256,
                 "RESTORE_PINNED_MODULE")
    report.check("origin", type(row_id) is int and row_id > 0, "SUPPLY_ROW_ID")
    actual = observed.get("accepted")
    report.check("cases", isinstance(actual, list) and len(actual) == len(cases)
                 and all(type(v) is bool for v in actual), "REPLAY_ALL_CASES")
    report.check("cases", bool(cases) and all(isinstance(c, list) and len(c) == 3
                 and type(c[2]) is bool for c in cases), "RESTORE_CASE_BANK")
    report.raise_if_failed()
    sha = hashlib.sha256(raw).hexdigest()
    blob = hashlib.sha1(b"blob %d\0" % len(raw) + raw).hexdigest()
    return [dict(evidence_schema_version="test-evidence/v2", row_id=row_id, test_no=n,
                 actual={"accepted": value, "revision": revision, "module": module_sha256},
                 expected={"accepted": case[2], "field": case[0], "value": case[1]},
                 comparison_passed=value is case[2], artifact_sha256=sha,
                 artifact_git_blob=blob, executed_at=executed_at)
            for n, (case, value) in enumerate(zip(cases, actual), 1)]


def calculate(batch, read, resolve):
    """Trusted orchestration supplies a bound reader and canonical fact resolver."""
    report = ValidationReport(["schema", "binding", "package"], name="comparison_g05")
    report.check("schema", bool(batch), "GENERATE_EVIDENCE")
    for item in batch:
        try:
            row, = read(
                "select private.fn_lf_typed_evidence_payload_valid_v3(schema_version,"
                "$1::jsonb) as ok from private.lf_typed_evidence_schema_registry_v3 "
                "where active and schema_version='test-evidence/v2'",
                (json.dumps(item),))
            ok = row["ok"] is True and item.get("evidence_schema_version") == "test-evidence/v2"
        except Exception:
            ok = False
        report.check("schema", ok, "VERIFY_TYPED_TEST", [item.get("row_id"), item.get("test_no")])
    decision = None
    if not report.result()["failures"]:
        try:
            # Resolver must verify the admission, source artifacts, coverage and occurrence.
            node, at, context, occurrence, observations, pinned = resolve(batch)
            report.check("binding", bool(pinned) and bool(observations), "BIND_PACKAGE_AND_FACTS")
            if pinned and observations:
                row, = read(
                    "select d, plataforma.nucleo_consumo_paquete_releer_v1("
                    "d->'manifest',d->>'package_digest')->>'status' as replay "
                    "from plataforma.nucleo_consumo_decision_calcular_v1("
                    "$1,$2,$3::jsonb,$4::jsonb,$5::jsonb) as x(d)",
                    (node, at, json.dumps(context), json.dumps(occurrence), json.dumps(observations)))
                decision = row["d"]
                report.check("package", row["replay"] == "REPLAYABLE_REFERENCES" and
                             decision.get("package_digest") == pinned and
                             decision.get("occurrence") == occurrence,
                             "REPLAY_ADMITTED_PACKAGE")
                report.check("package", decision.get("status") in
                             ("VIOLATION", "CALCULATED_COMPLIANT"), "RESOLVE_UNDETERMINED_RULES")
        except Exception as exc:
            report.check("package", False, "RESTORE_GOVERNED_READER", type(exc).__name__)
    return {"validation": report.result(), "calculation": decision, "effect_authority": False}
