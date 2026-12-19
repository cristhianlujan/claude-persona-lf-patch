"""Read-only, no role elevation. Trusted caller provides the admission and DB reader."""
from pathlib import Path

from ..validation_report.validation_report import ValidationReport
from .quality import assess, digest


def assess_execution(case, read_rows):
    """read_rows(sql, params) returns mappings from a single PostgreSQL snapshot."""
    report = ValidationReport(["scope", "receipts", "typed"], name="quality_source")
    nodes = case.get("nodes")
    rules = case.get("required_rules")
    expected = case.get("dependencies")
    valid = all(isinstance(items, list) and items and
                all(isinstance(s, str) and s.strip() for s in items)
                for items in (nodes, rules))
    report.check("scope", valid, "RESTORE_ADMITTED_NODES_AND_RULES")
    report.check("receipts", isinstance(expected, dict) and expected,
                 "RESTORE_EXPECTED_DEPENDENCIES")
    rows = []
    if valid and isinstance(expected, dict) and expected and case.get("execution"):
        sql = Path(__file__).with_name("source.sql").read_text(encoding="utf8")
        try:
            rows = list(read_rows(sql, ([case["execution"]], nodes)))
        except Exception as error:
            report.check("typed", False, "RESTORE_AUTHORIZED_READER", type(error).__name__)
    report.check("typed", bool(rows), "OBTAIN_TYPED_EVIDENCE")
    report.check("receipts", bool(rows), "RECOVER_SELECTION")
    receipts = {}
    output = rows[0]["candidate"] if rows else {}
    for row in rows:
        key = row["producer"]
        report.check("scope", row["profile"] == case.get("profile") and
                     row["id"] == case["execution"], "RESTORE_IDENTITY", key)
        for rule in rules:
            report.check("scope", rule in (row["rules"] or []), "RESOLVE_RULE", rule)
        report.check("receipts", row["linked"] is True and row["candidate"] == output,
                     "RECONCILE_INVOCATION", key)
        report.check("receipts", key in expected and key not in receipts,
                     "RECONCILE_SELECTION", key)
        verified = False
        if row["schema_version"] and row["registry_sha256"]:
            try:
                import json
                checked, = read_rows(
                    "select private.fn_lf_typed_evidence_payload_valid_v3($1,$2::jsonb) as ok "
                    "from private.lf_typed_evidence_schema_registry_v3 "
                    "where schema_version=$1 and active and registry_sha256=$3",
                    (row["schema_version"], json.dumps(row["skill_output"]), row["registry_sha256"]))
                verified = checked["ok"] is True
            except Exception as error:
                report.check("typed", False, "RESTORE_G05_ACCESS", type(error).__name__)
        report.check("typed", verified,
                     "VALIDATE_ORIGINAL_SCHEMA", key)
        receipts[key] = dict(producer=key, action=row["action"], revision=row["revision"],
                             receipt=row["evidence_ref"], source_digest=row["candidate_digest"],
                             execution=row["id"], profile=row["profile"], output_digest=digest(output),
                             verified=verified)
    for key in (expected if isinstance(expected, dict) else {}):
        report.check("receipts", key in receipts, "RECOVER_MISSING_SKILL", key)
    if report.result()["verdict"] != "PASS":
        return dict(quality="UNVERIFIED", decision_correct=None, findings=[],
                    validation=report.result())
    return assess(case, output, receipts, lambda _, receipt: receipt.get("verified") is True)
