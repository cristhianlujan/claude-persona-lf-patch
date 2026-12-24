#!/usr/bin/env python3
"""El recorrido de creación arma los pasos desde el paquete y dice todo lo que falta de una vez."""
import json
import runpy
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "scripts"))
import lf_profile_create_run as creation  # noqa: E402

SHA = "a" * 40
OPERATION_STEPS = 38


def facts():
    asset = {"codigo_activo": "ACT", "estado_operativo": "ACTIVO"}
    destination = {"destination_code": "DEST", "repo": creation.REPO, "branch": "main", "base_folder": "profiles", "package_mode": "MULTI_FILE_PACK", "template_code": "TPL", "status": "ACTIVE",
                   "artifact_type": "PROFILE_PACK", "required_files": ["SKILL.md", "README.md", "manifest.json"], "optional_files": ["judges/score_rubric.md", "adapters/document_patch_adapter.md"]}
    return {"router": {"action_code": "PROFILE_CREATE"}, "operation": {"lifecycle_state_code": "OP_OPERATIONAL"}, "assets": {"ACT-0001": asset, "ACT-0045": asset}, "destination": destination,
            "contracts": [{"contract_code": "C"}], "purposes": {name: f"Propósito de {name}" for name in creation.engine.kit()["creation"]["steps"]}, "target_count": 0}


class CreationRun(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.definition = json.loads((ROOT / "skills/profile_creator/kit/tests/definition_example.json").read_text(encoding="utf-8"))
        pack = Path(cls.tmp.name) / "pack"
        assert creation.engine.create(cls.definition, pack)["status"] == "PAQUETE_COMPLETO"
        cls.files = creation.pack_files(pack)
        cls.validate = staticmethod(runpy.run_path(str(pack / "validators/runtime_output.py"))["validate"])
        cls.sheet = creation.worksheet(cls.definition, cls.files)

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def review(self):
        """Revisión completa; las respuestas son las del ejemplo porque aquí solo se prueba el recorrido."""
        sheet = json.loads(json.dumps(self.sheet))
        sheet.update(approval="Aprobación inventada para la prueba.", judge_observation="Observación inventada para la prueba.")
        for group, key in (("files", "finding"), ("checks", "finding"), ("cases", "observation")):
            for name, row in sheet[group].items():
                row[key] = f"Hallazgo inventado sobre {group} {name}."
        for row in sheet["checks"].values():
            row["decision"] = "SUPPORTED"
        for case, row in creation.case_rows(self.files):
            if case["id"] in sheet["cases"]:
                sheet["cases"][case["id"]]["output"] = json.loads(self.files[row["output_ref"]])
        sheet["fields"] = {f: f"Observación inventada sobre {f}." for f in sheet["fields"]}
        return sheet

    def evidence(self):
        source = {"repository": creation.REPO, "branch": "b", "commit_sha": SHA, "target_path": f"profiles/{self.definition['slug']}", "candidate_tree": "b" * 40}
        base = {"main": SHA, "matrix_blob": SHA, "contract_blob": SHA, "creator_blob": SHA, "profiles_tree": SHA, "directories": [], "target_absent": True}
        rejections = {case["id"]: self.validate(json.loads(self.files[row["output_ref"]]))["errors"] for case, row in creation.case_rows(self.files) if row["kind"] == "NEGATIVE_OUTPUT"}
        return creation.Evidence(self.definition, self.files, self.review(), facts(), base, source, "EXEC-SKILL-0000000000000000", "EXEC-PROFILE-GATE2-0", checks={
            "rejections": rejections, "pack": {"result": "PASS", "errors": [], "output_sha256": "0" * 64}})

    def test_the_pack_gives_every_step_before_publishing(self):
        ev = self.evidence()
        steps = ev.documentary() + ev.design()
        ledger = [{"step_id": n, "status": "STEP_CLEAN_PASS", "evidence_ref": "r", "payload_sha256": "0" * 64} for n in ["init_execution", *(s["step_id"] for s in steps)]]
        steps += ev.depth(ledger) + ev.evals("https://example.invalid/1") + ev.judges() + ev.closing("https://example.invalid/1")
        names = [s["step_id"] for s in steps]
        self.assertEqual(len(names), len(set(names)))
        self.assertEqual(len(names), OPERATION_STEPS - 5)  # faltan el inicio y los cuatro posteriores a publicar
        for request in creation.batches(ev.execution, steps):
            self.assertLessEqual(len(request["steps"]), creation.MAX_STEPS)
            self.assertEqual(creation.transport.transport_parse(creation.REPO, creation.transport.issue_body(json.dumps(request), request))["kind"], "CREATOR_STEP_BATCH")

    def test_the_judge_step_only_quotes_the_pack(self):
        # El registro rechaza una condición o un bloqueo que no esté escrito igual en la rúbrica o en el mini juez.
        judge = self.evidence().judges()[0]["evidence_payload"]["judges_have_fail_if_thresholds_and_overrides"]
        for text in judge["fail_if"] + judge["blocking_overrides"]:
            self.assertTrue(text in judge["rubric_content"] or text in judge["mini_judge_content"], text)

    def test_a_step_without_its_receipt_stops_the_depth_review(self):
        with self.assertRaises(creation.Needs):
            self.evidence().depth([])

    def test_an_empty_review_names_everything_missing(self):
        errors = creation.review_errors(self.sheet, self.sheet, self.validate)
        expected = 2 + sum(len(self.sheet[g]) for g in ("files", "checks", "fields")) + len(self.sheet["checks"]) + 2 * len(self.sheet["cases"])
        self.assertEqual(len(errors), expected)

    def test_a_complete_review_passes_and_a_wrong_answer_does_not(self):
        review = self.review()
        self.assertEqual(creation.review_errors(review, self.sheet, self.validate), [])
        name = next(iter(review["cases"]))
        review["cases"][name]["output"]["status"] = "BLOCK_PIPELINE"
        self.assertIn(f"CASO_CON_OTRO_ESTADO:{name}:BLOCK_PIPELINE", creation.review_errors(review, self.sheet, self.validate))

    def test_the_text_matches_what_postgres_writes_for_jsonb(self):
        self.assertEqual(creation.pg_text({"status": "a", "ñ": [1, True, None], "b": {"é\n": "x\"y"}}), '{"b": {"é\\n": "x\\"y"}, "ñ": [1, true, null], "status": "a"}')

    def test_a_recorded_batch_waiting_for_the_next_one_counts_as_sent(self):
        data = {"execution_id": "EXEC-SKILL-A", "steps": [{"step_id": "intake"}, {"step_id": "classification"}]}
        batch = {"phase": "PROFILE_CREATOR_STEP_BATCH", "http_status": 200, "execution_id": "EXEC-SKILL-A", "outcome": "CREATOR_STEP_BATCH_RECORDED", "code": None, "steps_recorded": 2}
        wait = {"phase": "CREATOR_CONTINUATION_CHECKPOINT", "status": "NATIVE_ACTION_REQUIRED", "execution_id": "EXEC-SKILL-A", "reason": "NATIVE_RECEIVER_NOT_CONNECTED"}

        def accepted(*rows):
            return creation.transport.recorded("\n".join("2026-01-01T00:00:00Z " + json.dumps(r) for r in rows), data)
        self.assertTrue(accepted(batch, wait))
        for rows in ((batch,), (wait,), ({**batch, "steps_recorded": 1}, wait), ({**batch, "http_status": 409, "code": "X"}, wait), ({**batch, "execution_id": "EXEC-SKILL-B"}, wait),
                     (batch, {**wait, "reason": "SPECIALIZED_JUDGMENT_READBACK_REQUIRED"})):
            self.assertFalse(accepted(*rows))


if __name__ == "__main__":
    unittest.main()
