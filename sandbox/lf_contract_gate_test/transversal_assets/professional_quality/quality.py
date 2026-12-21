"""Offline comparison of typed output against externally fixed expectations."""
from hashlib import sha256
import json

from ..validation_report.validation_report import ValidationReport


def digest(value):
    # Local fixture format, never a PostgreSQL jsonb receipt.
    return sha256(json.dumps(value, sort_keys=True, allow_nan=False,
                             separators=(",", ":")).encode()).hexdigest()


def present(value):
    return isinstance(value, str) and bool(value.strip())


def assess(case, output, receipts, verify_g05):
    """Trusted caller supplies case, resolved receipt index and G05 adapter."""
    report = ValidationReport(["case", "dependencies", "output"], name="quality")
    case = case if isinstance(case, dict) else {}
    receipts = receipts if isinstance(receipts, dict) else {}
    checks = case.get("checks")
    deps = case.get("dependencies")
    for key in ("profile", "execution", "rubric", "case", "decision_key", "expected_decision"):
        report.check("case", present(case.get(key)), "RESTORE_" + key.upper())
    report.check("case", case.get("decision_effect") in ("BLOCK", "RETURN"), "SET_DECISION_EFFECT")
    report.check("output", isinstance(output, dict), "SUPPLY_OBJECT")
    try:
        fingerprint = digest(output)
    except (TypeError, ValueError):
        fingerprint = None
        report.check("output", False, "SUPPLY_JSON")
    if not report.check("dependencies", isinstance(deps, dict) and deps,
                        "BIND_REQUIRED_DEPENDENCIES"):
        deps = {}
    for key, binding in deps.items():
        binding = binding if isinstance(binding, dict) else {}
        receipt = receipts.get(key)
        receipt = receipt if isinstance(receipt, dict) else {}
        for field in ("producer", "action", "revision", "receipt", "source_digest"):
            report.check("dependencies", present(binding.get(field)) and
                         binding[field] == receipt.get(field), "REBIND_" + field.upper(), key)
        for field, value in (("execution", case.get("execution")),
                             ("profile", case.get("profile")), ("output_digest", fingerprint)):
            report.check("dependencies", present(value) and value == receipt.get(field),
                         "RECHECK_" + field.upper(), key)
        try:
            verified = verify_g05(key, receipt) is True
        except Exception:
            verified = False
        report.check("dependencies", verified, "REVALIDATE_G05", key)
    if not report.check("case", isinstance(checks, dict) and checks, "SUPPLY_CHECKS"):
        checks = {}
    for key, rule in checks.items():
        rule = rule if isinstance(rule, dict) else {}
        for field in ("dimension", "fact", "source", "action", "dependency"):
            report.check("case", present(rule.get(field)), "SUPPLY_" + field.upper(), key)
        report.check("case", present(rule.get("dependency")) and rule["dependency"] in deps,
                     "LINK_SOURCE", key)
        report.check("case", rule.get("effect") in ("RETURN", "BLOCK"), "SET_EFFECT", key)
        report.check("case", type(rule.get("expected")) in (str, int, bool)
                     and rule["expected"] != "", "SET_TYPED_EXPECTATION", key)
    validation = report.result()
    if validation["verdict"] != "PASS":
        return {"quality": "UNVERIFIED", "validation": validation, "findings": [],
                "decision_correct": None}

    findings = []
    for key, rule in checks.items():
        fact = rule["fact"]
        observed = output.get(fact)
        matches = type(observed) is type(rule["expected"]) and observed == rule["expected"]
        findings.append(dict(rule, id=key, observed=observed, missing=fact not in output,
                             result="PASS" if matches else rule["effect"]))
    effects = {row["result"] for row in findings}
    quality = "BLOCK" if "BLOCK" in effects else "RETURN" if "RETURN" in effects else "PASS"
    decision = output.get(case["decision_key"])
    if decision != case["expected_decision"]:
        if quality != "BLOCK":
            quality = case["decision_effect"]
        findings.append({"id": "decision", "expected": case["expected_decision"],
                         "observed": decision, "result": case["decision_effect"],
                         "action": "Revisar autoridad y justificar la decisión del caso."})
    return {"quality": quality, "validation": validation, "findings": findings,
            "decision_correct": decision == case["expected_decision"],
            "decision": decision, "expected_decision": case["expected_decision"],
            "output_digest": fingerprint, "contract_digest": digest(case),
            "execution": case["execution"], "profile": case["profile"], "rubric": case["rubric"],
            "case": case["case"]}
