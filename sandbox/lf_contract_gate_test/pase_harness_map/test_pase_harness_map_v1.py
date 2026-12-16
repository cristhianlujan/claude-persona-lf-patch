#!/usr/bin/env python3
"""Pruebas del carrier PASE_HARNESS_MAP (HM01, HM02, alcance, sombra y confianza)."""
from __future__ import annotations

import copy
import importlib.util
import io
import json
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
WORKFLOW = ROOT / ".github/workflows/pase-harness-map.yml"
SPEC = importlib.util.spec_from_file_location("pase_harness_map_v1", HERE / "pase_harness_map_v1.py")
HM = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(HM)
MAP = HM.load_classifier()
RULES = HM.load_rules()

BASE_MAP = {"schema_version": 3, "primary_block": "H", "blocks": ["H"], "tramo": "T04",
            "decision": "integra", "modules": ["D07"], "absorbed_by": None,
            "depends_on": [], "blocked_by": []}


def body_with(data: dict | None = None, prefix: str = "Descripción.\n\n", raw: str | None = None) -> str:
    inner = raw if raw is not None else json.dumps(data if data is not None else BASE_MAP)
    return f"{prefix}{MAP.START}\n{inner}\n{MAP.END}"


def pr(body: str, labels: list[str], number: int = 7) -> dict:
    return {"number": number, "head": {"sha": "a" * 40}, "body": body,
            "labels": [{"name": x} for x in labels]}


def labels_for(data: dict) -> list[str]:
    return sorted(MAP.expected_labels(data))


def rules_with(**modes: str) -> dict:
    rules = copy.deepcopy(RULES)
    for c in rules["controls"]:
        if c["control_id"] in modes:
            c["mode"] = modes[c["control_id"]]
    return rules


def codes(result: dict, cid: str) -> list[str]:
    return [f["code"] for f in result["controls"][cid]["findings"]]


class HM01Declaration(unittest.TestCase):
    def test_positive_complete_block_and_matching_labels(self):
        r = HM.evaluate(pr(body_with(), labels_for(BASE_MAP)), RULES, MAP)
        self.assertEqual(r["controls"]["HM01"]["verdict"], "PASS")
        self.assertEqual(r["status"], "PASS")

    def test_negative_missing_field_names_the_field(self):
        data = dict(BASE_MAP)
        del data["modules"]
        r = HM.evaluate(pr(body_with(data), labels_for(BASE_MAP)), RULES, MAP)
        [f] = r["controls"]["HM01"]["findings"]
        self.assertEqual((f["code"], f["target"]), ("PASE_HM01_FIELD_MISSING", "harness-map.modules"))
        self.assertIn("Agrega el campo modules", f["fix"])

    def test_negative_label_mismatch_says_which_label_to_change(self):
        labels = [x for x in labels_for(BASE_MAP) if not x.startswith("t:")] + ["t:T03"]
        r = HM.evaluate(pr(body_with(), labels), RULES, MAP)
        [f] = r["controls"]["HM01"]["findings"]
        self.assertEqual(f["code"], "PASE_HM01_LABEL_MISMATCH")
        self.assertEqual(f["target"], "etiqueta t:T03")
        self.assertIn("Cambia la etiqueta t:T03 por t:T04", f["fix"])
        self.assertIn("manda el bloque", f["fix"])

    def test_negative_missing_and_extra_block_labels(self):
        data = dict(BASE_MAP, blocks=["H", "I"])
        labels = ["t:T04", "dec:integra", "blk:H", "blk:J", "blk:K"]
        r = HM.evaluate(pr(body_with(data), labels), RULES, MAP)
        self.assertEqual(sorted(codes(r, "HM01")),
                         ["PASE_HM01_LABEL_EXTRA", "PASE_HM01_LABEL_EXTRA", "PASE_HM01_LABEL_MISSING"])
        fixes = " ".join(f["fix"] for f in r["controls"]["HM01"]["findings"])
        self.assertIn("Agrega la etiqueta blk:I", fixes)
        self.assertIn("Quita la etiqueta blk:J", fixes)

    def test_negative_labels_without_block(self):
        r = HM.evaluate(pr("sin bloque", ["blk:H", "t:T04"]), RULES, MAP)
        self.assertEqual(codes(r, "HM01"), ["PASE_HM01_MAP_BLOCK_MISSING"])
        self.assertTrue(r["in_scope"])

    def test_negative_invalid_values_and_json(self):
        r = HM.evaluate(pr(body_with(dict(BASE_MAP, tramo="T09")), []), RULES, MAP)
        self.assertEqual([f["target"] for f in r["controls"]["HM01"]["findings"]], ["harness-map.tramo"])
        r = HM.evaluate(pr(body_with(raw="{no json"), []), RULES, MAP)
        self.assertEqual(codes(r, "HM01"), ["PASE_HM01_MAP_INVALID"])
        r = HM.evaluate(pr(body_with(dict(BASE_MAP, primary_block="I")), []), RULES, MAP)
        self.assertEqual([f["target"] for f in r["controls"]["HM01"]["findings"]], ["harness-map.primary_block"])

    def test_receipt_schema_is_accepted(self):
        data = dict(BASE_MAP, receipt_schema=["test-evidence/v2"])
        r = HM.evaluate(pr(body_with(data), labels_for(data)), RULES, MAP)
        self.assertEqual(r["controls"]["HM01"]["verdict"], "PASS")
        r = HM.evaluate(pr(body_with(dict(BASE_MAP, otro=1)), labels_for(BASE_MAP)), RULES, MAP)
        self.assertEqual(codes(r, "HM01"), ["PASE_HM01_FIELD_UNKNOWN"])


class HM02EsperaWithoutReadyToMerge(unittest.TestCase):
    def test_positive_espera_without_merge_label_and_integra_with_it(self):
        espera = dict(BASE_MAP, decision="espera")
        r = HM.evaluate(pr(body_with(espera), labels_for(espera)), RULES, MAP)
        self.assertEqual(r["controls"]["HM02"]["verdict"], "PASS")
        r = HM.evaluate(pr(body_with(), labels_for(BASE_MAP) + ["ready-to-merge"]), RULES, MAP)
        self.assertEqual(r["controls"]["HM02"]["verdict"], "PASS")
        self.assertEqual(r["status"], "PASS")

    def test_negative_espera_with_ready_to_merge(self):
        espera = dict(BASE_MAP, decision="espera")
        r = HM.evaluate(pr(body_with(espera), labels_for(espera) + ["ready-to-merge"]), RULES, MAP)
        [f] = r["controls"]["HM02"]["findings"]
        self.assertEqual((f["code"], f["target"]),
                         ("PASE_HM02_ESPERA_WITH_READY_TO_MERGE", "etiqueta ready-to-merge"))
        self.assertIn("quita ready-to-merge", f["fix"])
        self.assertIn("cambia decision en el bloque harness-map", f["fix"])

    def test_negative_espera_only_in_label_still_rejected(self):
        labels = [x for x in labels_for(BASE_MAP) if not x.startswith("dec:")] + ["dec:espera", "ready-to-merge"]
        r = HM.evaluate(pr(body_with(), labels), RULES, MAP)
        self.assertEqual(codes(r, "HM02"), ["PASE_HM02_ESPERA_WITH_READY_TO_MERGE"])
        self.assertEqual(codes(r, "HM01"), ["PASE_HM01_LABEL_MISMATCH"])

    def test_negative_espera_in_incomplete_block(self):
        data = dict(BASE_MAP, decision="espera")
        del data["modules"]
        r = HM.evaluate(pr(body_with(data), ["ready-to-merge"]), RULES, MAP)
        self.assertEqual(codes(r, "HM02"), ["PASE_HM02_ESPERA_WITH_READY_TO_MERGE"])


class ScopeShadowAndOutOfMap(unittest.TestCase):
    def test_pr_outside_harness_is_not_evaluated(self):
        r = HM.evaluate(pr("PR común", ["ready-to-merge", "documentation"]), RULES, MAP)
        self.assertEqual(r["status"], "NOT_APPLICABLE")
        self.assertEqual({v["verdict"] for v in r["controls"].values()}, {"NOT_APPLICABLE"})
        self.assertEqual(HM.exit_code(r), 0)

    def test_out_of_map_never_blocks_and_carries_reason(self):
        blocking = rules_with(HM01="blocking", HM02="blocking")
        r = HM.evaluate(pr("fuera-de-mapa: ajuste de README ajeno al Harness",
                           ["fuera-de-mapa", "ready-to-merge"]), blocking, MAP)
        self.assertEqual(r["status"], "NOT_APPLICABLE_OUT_OF_MAP")
        self.assertEqual(r["out_of_map"], {"reason": "ajuste de README ajeno al Harness"})
        self.assertEqual(HM.exit_code(r), 0)
        r = HM.evaluate(pr("sin motivo", ["fuera-de-mapa"]), blocking, MAP)
        self.assertEqual([n["code"] for n in r["notices"]], ["PASE_HM_OUT_OF_MAP_REASON_MISSING"])
        self.assertEqual(HM.exit_code(r), 0)

    def test_out_of_map_with_declaration_keeps_controls(self):
        espera = dict(BASE_MAP, decision="espera")
        body = "fuera-de-mapa: intento\n\n" + body_with(espera, prefix="")
        r = HM.evaluate(pr(body, labels_for(espera) + ["fuera-de-mapa", "ready-to-merge"]),
                        rules_with(HM02="blocking"), MAP)
        self.assertIn("PASE_HM_OUT_OF_MAP_CONFLICT", [n["code"] for n in r["notices"]])
        self.assertEqual(r["blocking_failed"], ["HM02"])

    def test_shadow_reports_without_failing(self):
        r = HM.evaluate(pr("x", ["blk:H", "dec:espera", "ready-to-merge"]), RULES, MAP)
        self.assertEqual(r["status"], "FAIL_SHADOW")
        self.assertEqual(r["shadow_failed"], ["HM01", "HM02"])
        self.assertEqual(HM.exit_code(r), 0)

    def test_blocking_control_fails_only_itself(self):
        rules = rules_with(HM02="blocking")
        r = HM.evaluate(pr("x", ["blk:H"]), rules, MAP)  # HM01 falla en sombra, HM02 pasa
        self.assertEqual((r["status"], r["blocking_failed"], HM.exit_code(r)), ("FAIL_SHADOW", [], 0))
        r = HM.evaluate(pr("x", ["dec:espera", "ready-to-merge"]), rules, MAP)
        self.assertEqual((r["status"], r["blocking_failed"], HM.exit_code(r)), ("FAIL_BLOCKING", ["HM02"], 1))
        self.assertEqual(r["controls"]["HM01"]["mode"], "shadow")

    def test_pending_controls_report_not_implemented(self):
        r = HM.evaluate(pr(body_with(), labels_for(BASE_MAP)), RULES, MAP)
        self.assertEqual({c: r["controls"][c]["verdict"] for c in ("HM03", "HM04", "HM05")},
                         {"HM03": "NOT_IMPLEMENTED", "HM04": "NOT_IMPLEMENTED", "HM05": "NOT_IMPLEMENTED"})


class RulesContract(unittest.TestCase):
    def test_repository_rules_all_shadow_with_order_and_carrier(self):
        self.assertEqual({c["mode"] for c in RULES["controls"]}, {"shadow"})
        self.assertEqual({c["carrier"] for c in RULES["controls"]}, {"PASE_HARNESS_MAP"})
        self.assertEqual(RULES["activation_order"], ["HM02", "HM01", "HM05", "HM04"])
        self.assertEqual(RULES["advisory_only"], ["HM03"])
        self.assertNotIn("status", RULES["scope"])  # sin marca de provisional
        self.assertEqual(RULES["scope"]["applies_when_label_prefixes"], ["blk:", "t:", "dec:"])

    def test_invalid_rules_fail_closed(self):
        for mutate, code in (
            (lambda r: r["controls"][2].update(mode="blocking"), "FAIL_HM_RULES_ADVISORY_ONLY_BLOCKING:HM03"),
            (lambda r: r["controls"][2].update(allowed_modes=["shadow", "blocking"]), "FAIL_HM_RULES_ADVISORY_ONLY_BLOCKING:HM03"),
            (lambda r: r["activation_order"].append("HM03"), "FAIL_HM_RULES_ACTIVATION_ORDER"),
            (lambda r: r["controls"][4].update(mode="blocking"), "FAIL_HM_RULES_BLOCKING_WITHOUT_CARRIER:HM05"),
            (lambda r: r["controls"][0].update(mode="enforce"), "FAIL_HM_RULES_MODE"),
            (lambda r: r["controls"].pop(), "FAIL_HM_RULES_CONTROL_SET"),
            (lambda r: r["controls"][0].update(carrier="OTRO"), "FAIL_HM_RULES_CONTROL_CARRIER"),
            (lambda r: r["controls"][3].update(implemented=True), "FAIL_HM_RULES_IMPLEMENTED_DRIFT"),
            (lambda r: r["scope"].update(status="PROVISIONAL"), "FAIL_HM_RULES_SCOPE"),
        ):
            rules = copy.deepcopy(RULES)
            mutate(rules)
            with self.assertRaisesRegex(HM.RulesError, code):
                HM.validate_rules(rules)

    def test_cli_has_no_option_to_load_rules_or_classifier_from_elsewhere(self):
        source = (HERE / "pase_harness_map_v1.py").read_text(encoding="utf-8")
        options = set(re.findall(r'add_argument\("(--[a-z-]+)"', source))
        self.assertEqual(options, {"--repo", "--pr", "--pr-json", "--output-json", "--summary"})


class TrustedSourceAndRerun(unittest.TestCase):
    def _tree(self, base: Path, hm02_mode: str) -> Path:
        (base / "scripts").mkdir(parents=True)
        shutil.copy(ROOT / "scripts/lf_harness_map_v3.py", base / "scripts/")
        dest = base / "sandbox/lf_contract_gate_test/pase_harness_map"
        dest.mkdir(parents=True)
        shutil.copy(HERE / "pase_harness_map_v1.py", dest)
        rules = rules_with(HM02=hm02_mode)
        (dest / "lf_pase_harness_map_rules_v1.json").write_text(json.dumps(rules), encoding="utf-8")
        return dest / "pase_harness_map_v1.py"

    def test_pr_editing_rules_does_not_change_its_own_result(self):
        espera = dict(BASE_MAP, decision="espera")
        fixture = pr(body_with(espera), labels_for(espera) + ["ready-to-merge"])
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            main_cli = self._tree(tmp / "main", "blocking")
            pr_cli = self._tree(tmp / "pr", "shadow")  # el PR relaja su propia regla
            (tmp / "pr.json").write_text(json.dumps(fixture), encoding="utf-8")
            def run(cli: Path) -> int:
                return subprocess.run([sys.executable, "-I", str(cli), "--repo", "o/r", "--pr", "7",
                                       "--pr-json", str(tmp / "pr.json"), "--summary", ""],
                                      capture_output=True, text=True).returncode
            # El workflow solo ejecuta el árbol de main: el resultado no cambia con la edición.
            self.assertEqual(run(main_cli), 1)
            self.assertEqual(run(pr_cli), 0)  # contraste: las reglas sí importan
        wf = WORKFLOW.read_text(encoding="utf-8")
        self.assertEqual(re.findall(r"(?m)^\s+ref:\s*(\S+)\s*$", wf), ["main"])
        self.assertEqual(wf.count("uses: actions/checkout@"), 1)
        for forbidden in ("head.sha", "head.ref", "head_ref", "merge_commit_sha", "pull/"):
            self.assertNotIn(forbidden, wf)

    def test_label_or_body_change_reruns_and_rereads_fresh_state(self):
        wf = WORKFLOW.read_text(encoding="utf-8")
        m = re.search(r"(?m)^  pull_request_target:\n    types: \[([^\]]+)\]", wf)
        self.assertIsNotNone(m)
        self.assertEqual({x.strip() for x in m.group(1).split(",")},
                         {"opened", "synchronize", "reopened", "edited", "labeled", "unlabeled"})
        self.assertNotRegex(wf, r"(?m)^  pull_request:")
        self.assertIn("group: pase-harness-map-${{ github.event.pull_request.number }}", wf)
        self.assertIn("cancel-in-progress: true", wf)
        # Cada corrida hace un GET fresco (no usa el payload del evento).
        states = [labels_for(dict(BASE_MAP, decision="espera")),
                  labels_for(dict(BASE_MAP, decision="espera")) + ["ready-to-merge"]]
        requests = []
        def opener(req, timeout):
            requests.append(req)
            labels = states[len(requests) - 1]
            return io.BytesIO(json.dumps(pr(body_with(dict(BASE_MAP, decision="espera")), labels)).encode())
        first = HM.evaluate(HM.fetch_pr("o/r", 7, "t", opener), RULES, MAP)
        second = HM.evaluate(HM.fetch_pr("o/r", 7, "t", opener), RULES, MAP)
        self.assertEqual((first["status"], second["status"]), ("PASS", "FAIL_SHADOW"))
        self.assertEqual([r.get_method() for r in requests], ["GET", "GET"])

    def test_workflow_minimal_trust_surface(self):
        wf = WORKFLOW.read_text(encoding="utf-8")
        self.assertRegex(wf, r"(?m)^permissions:\n  pull-requests: read\n\n")
        self.assertRegex(wf, r"(?m)^    permissions:\n      pull-requests: read\n")
        for forbidden in ("environment:", "secrets.", "secrets: inherit", "write", "contents:",
                          "github.event.pull_request.body", "github.event.pull_request.title"):
            self.assertNotIn(forbidden, wf)
        self.assertIn("persist-credentials: false", wf)
        self.assertIn("python3 -I sandbox/lf_contract_gate_test/pase_harness_map/pase_harness_map_v1.py", wf)

    def test_pr_text_cannot_inject_workflow_commands(self):
        evil = "blk:Z\n::error::pwned"
        r = HM.evaluate(pr("x\n::set-env name=A::b", ["blk:H", evil, "dec:espera", "ready-to-merge"]), RULES, MAP)
        out = io.StringIO()
        HM.emit(r, out)
        lines = out.getvalue().splitlines()
        token = lines[0].split("::stop-commands::", 1)[1]
        allowed = re.compile(r"^::(stop-commands::|" + token + r"::$|(warning|error|notice) title=)")
        self.assertTrue(all(allowed.match(x) for x in lines if x.startswith("::")))
        self.assertFalse(any(x.startswith("::error::pwned") or x.startswith("::set-env") for x in lines))


if __name__ == "__main__":
    unittest.main(verbosity=2)
