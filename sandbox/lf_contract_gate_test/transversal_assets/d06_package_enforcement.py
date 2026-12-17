"""D06 P3 candidate: bounded PEP polling over an already authorized carrier.

The caller owns the current execution, observation source, clock/deadline,
canonical SQL port and existing recorder. This module is not a scheduler,
does not acquire a lease, does not open another execution or authorize effects.
"""
from __future__ import annotations

import re
import time
from pathlib import Path
import runpy

_REPORT = runpy.run_path(str(Path(__file__).with_name("validation_report") /
                             "validation_report.py"))["ValidationReport"]

def validate_receipt(receipt, expected_subject):
    r = _REPORT(("identity", "package", "decision", "authority"), name="d06-package-receipt")
    x = receipt if isinstance(receipt, dict) else {}
    r.check("identity", x.get("schema_version") == "LF_D06_PACKAGE_ENFORCEMENT_CANDIDATE_V1",
            "D06_RECEIPT_SCHEMA", {"action": "Recover the exact candidate receipt."})
    r.check("identity", x.get("node_ref") == "MODULO.D06",
            "D06_RECEIPT_NODE", {"action": "Resolve the D06 node through the canonical package."})
    # The existing SQL caller supplies and binds expected_subject separately.
    r.check("identity", isinstance(expected_subject, dict) and x.get("expected_subject") == expected_subject,
            "D06_SUBJECT_CONTEXT", {"action": "Recover the governed subject."})
    r.check("package", bool(re.fullmatch(r"[0-9a-f]{64}", x.get("package_digest") or "")),
            "D06_PACKAGE_DIGEST", {"action": "Re-read and verify the current package."})
    r.check("package", bool(re.fullmatch(r"[0-9a-f]{64}", x.get("receipt_sha256") or "")),
            "D06_RECEIPT_DIGEST", {"action": "Read back the canonical receipt."})
    r.check("decision", x.get("decision") in {"LEGACY","ESPERAR","CORREGIR","BLOQUEAR","PERMITIR"},
            "D06_RESULT_UNCLASSIFIED", {"action": "Re-consult the current occurrence."})
    r.check("authority", x.get("terminal_response_allowed") is False and
            x.get("effect_authority") is False and x.get("legacy_gate_preserved") is True,
            "D06_AUTHORITY_BOUNDARY", {"action": "Preserve the existing gate and authority."})
    return r

def poll_current(*, observe, consume, record, expected_subject, legacy, deadline,
                 interval, clock=time.monotonic, sleep=time.sleep):
    """Read the same subject repeatedly; never require a human 'continue'.

    consume(observation, expected_subject) calls the canonical current SQL
    reader, with the carrier's own current time and fixed wait deadline.
    record(receipt) persists the exact result in the existing receipt channel.
    legacy(receipt) invokes the pre-existing gate; PERMITIR never bypasses it.
    deadline/interval are supplied by the existing authorized carrier, not a
    rule threshold embedded in this module.
    """
    if not callable(observe) or not callable(consume) or not callable(record) or not callable(legacy):
        raise ValueError("D06_CARRIER_PORT_REQUIRED")
    if not isinstance(interval, (int,float)) or isinstance(interval,bool) or interval <= 0:
        raise ValueError("D06_CARRIER_INTERVAL_INVALID")
    while True:
        subject = expected_subject() if callable(expected_subject) else expected_subject
        observation = observe(subject)
        receipt = consume(observation, subject)
        report = validate_receipt(receipt, subject)
        # Always retain the full original receipt and all validation failures.
        # An invalid result is E5, not a success or a closure.
        if not report.passed:
            record({"decision":"ESPERAR","terminal_response_allowed":False,
                    "receipt":receipt,"validation_report":report.result()})
            decision = "ESPERAR"
            retry = True
        else:
            record(receipt)
            decision = receipt["decision"]
            retry = decision == "ESPERAR" and (receipt.get("wait") or {}).get("retry_allowed") is True
            if decision in {"LEGACY","PERMITIR"}:
                return legacy(receipt)
            if decision in {"CORREGIR","BLOQUEAR"}:
                return receipt
        remaining = deadline - clock()
        if not retry or remaining <= 0:
            return {"decision":"ESPERAR","next_action":"RECOVER_AUTHORIZED_CONTINUATION",
                    "terminal_response_allowed":False,"effect_authority":False,
                    "receipt":receipt,"validation_report":report.result()}
        sleep(min(interval,remaining))
