#!/usr/bin/env python3
"""Linaje acepta lo que leyó el servidor (reglas y pasos) y rechaza lo que no puede comprobar."""
import hashlib
import json
import subprocess
import sys
import unittest
from pathlib import Path

PACK = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(PACK / "validators"))
from runtime_output import validate

HEAD = subprocess.check_output(["git", "-C", str(PACK), "rev-parse", "HEAD"], text=True).strip()
EXEC_ID = "EXEC-PROFILE-GATE2-" + "A" * 24
STEP = f"supabase://public.lf_operation_execution_steps/{EXEC_ID}#"
RULE = "supabase://saly.nucleo_regla_versiones/CASO-INVENTADO-001@2"
OUTPUT, CONTEXT, RULE_HASH = "8c" * 32, "4d" * 32, "7a" * 32


def step(order, digest):
    return {"schema": "LF_REVIEWED_EXECUTION_STEP_V1", "execution_id": EXEC_ID, "step_order": order,
            "operation_code": "EJECUCION_PERFIL_LF", "execution_status": "COMPLETED",
            "step_status": "STEP_PASS_WITH_EVIDENCE", "candidate_sha256": digest}


def source(ref, digest, **fields):
    return {"ref": ref, "required": True, "read": True, "declared_sha": digest, "observed_sha": digest,
            "current": True, "authority": False, "derived_from_candidate": False, "relevance": "MATERIAL", **fields}


def favorable():
    records = {RULE: {"schema": "LF_RULE_SOURCE_V1", "ref": RULE, "consumer_execution_id": "EXEC", "business": "SALY",
                      "state": "PUBLICADA", "text": "Regla inventada", "sha256": RULE_HASH, "current": True},
               STEP + "45": step(45, CONTEXT), STEP + "60": step(60, OUTPUT)}
    claim = "El resultado revisado conserva la regla citada"
    case = {
        "activation_path": "DIRECT", "claim": claim, "candidate_sha": OUTPUT, "candidate_oracle_id": "producer",
        "artifact_verified": True, "artifact_ref": STEP + "60", "artifact_sha256": OUTPUT,
        "sources": [
            source(RULE, RULE_HASH, role="authority", authority=True),
            source(STEP + "45", CONTEXT, role="context"),
            source(STEP + "60", OUTPUT, role="upstream", validator_status="PASS", validator_current=True,
                   receipt_id=EXEC_ID, receipt_ref=STEP + "60", receipt_subject_sha=OUTPUT, receipt_replayed=False)],
        "structural_identifiers": [{"canonical": "A", "observed": "A", "reconciled": True}], "conflicts": [],
        "semantic_assertions": [{"authority_ref": RULE, "oracle_id": "source-reader",
                                 "derived_from_candidate": False, "match": True}]}
    payload = {
        "status": "PASS_EVIDENCE_LINEAGE", "claim": claim, "authority_reads": [RULE],
        "source_readbacks": [s["ref"] for s in case["sources"]],
        "revision_binding": {"expected": HEAD, "observed": HEAD, "match": True},
        "structural_identifier_reconciliation": {"required": False, "result": "NOT_APPLICABLE"},
        "evidence_map": [{"source_ref": s["ref"], "sha256": s["declared_sha"]} for s in case["sources"]],
        "blocking_codes": [], "next_gate": "QUALITY_PACK", "lineage_case": case,
        "routing": {"activation_path": "DIRECT", "via": "ORCHESTRATOR", "pipeline_action": "CONTINUE",
                    "resolution_target": "QUALITY_PACK"}}
    return payload, records


def bound(records):
    rows = {ref: json.dumps(record) for ref, record in records.items()}
    return {ref: {"content": text, "sha256": hashlib.sha256(text.encode()).hexdigest()} for ref, text in rows.items()}


class ServerEvidenceTests(unittest.TestCase):
    def test_rule_and_steps_are_enough(self):
        payload, records = favorable()
        self.assertEqual(validate(payload, bound(records)), {"status": "PASS", "valid": True, "errors": []})

    def test_what_still_blocks(self):
        def digest(p, r):
            p["evidence_map"][0]["sha256"] = "0" * 64
        cases = {
            "wrong_digest": digest,
            "rule_not_delivered": lambda p, r: r.pop(RULE),
            "step_not_delivered": lambda p, r: r.pop(STEP + "60"),
            "superseded_rule": lambda p, r: r[RULE].update(current=False),
            "rule_without_currentness": lambda p, r: r[RULE].pop("current"),
            "rule_without_digest": lambda p, r: r[RULE].pop("sha256"),
            "row_of_another_rule": lambda p, r: r[RULE].update(ref=RULE.replace("@2", "@3")),
            "execution_open": lambda p, r: r[STEP + "60"].update(execution_status="IN_PROGRESS"),
            "step_of_another_execution": lambda p, r: r[STEP + "60"].update(execution_id="EXEC-PROFILE-GATE2-" + "B" * 24),
            "receipt_of_other_output": lambda p, r: r[STEP + "60"].update(candidate_sha256="0" * 64),
            "rule_as_receipt": lambda p, r: p["lineage_case"]["sources"][2].update(receipt_ref=RULE),
        }
        for name, change in cases.items():
            payload, records = favorable()
            change(payload, records)
            with self.subTest(name):
                self.assertFalse(validate(payload, bound(records))["valid"])

    def test_other_provider_and_payload_flags_are_not_evidence(self):
        payload, records = favorable()
        self.assertFalse(validate(payload)["valid"])
        other = json.loads(json.dumps(payload).replace(RULE, "supabase://public.otra/1"))
        rows = {**records, "supabase://public.otra/1": records[RULE]}
        self.assertFalse(validate(other, bound(rows))["valid"])
        tampered = bound(records)
        tampered[RULE]["content"] += " "
        self.assertFalse(validate(payload, tampered)["valid"])

    def test_raw_binding(self):
        payload, records = favorable()
        self.assertIn("SOURCE_SHA_MISMATCH:raw_output", validate(payload, bound(records), "0" * 64)["errors"])

    def test_same_resolver_as_quality_pack(self):
        name = "validators/trusted_ref_resolver.py"
        self.assertEqual((PACK / name).read_bytes(), (PACK.parent / "quality_pack" / name).read_bytes())


if __name__ == "__main__":
    unittest.main()
