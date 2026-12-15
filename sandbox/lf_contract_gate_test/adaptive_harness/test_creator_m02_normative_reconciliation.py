"""M02 candidate: exercise the incumbent generated-manifest validator, not a new validator."""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
VALIDATOR = ROOT / "skills/profile_creator/validators/validate_generated_profile_manifest.py"

class CreatorM02Compatibility(unittest.TestCase):
    def run_case(self, **changes):
        identity = "synthetic-profile-pack"
        manifest = dict(profile_pack_id=identity, operation="CREACION_PERFIL_LF",
                        document_status="CANDIDATO", operational_status="READ_ONLY",
                        runtime="NO_HABILITADO", automatic_impact="BLOQUEADO")
        manifest.update(changes)
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            target = root / "fixtures/handoff_outcome/candidate_pack.json"
            target.parent.mkdir(parents=True)
            target.write_text(json.dumps(dict(profile_pack_id=identity, files={"manifest.json": json.dumps(manifest)})), encoding="utf-8")
            result = subprocess.run([sys.executable, str(VALIDATOR), str(root)],
                                    capture_output=True, text=True, check=False)
            return result.returncode, json.loads(result.stdout)

    def test_nominal(self):
        code, report = self.run_case()
        self.assertEqual((code, report["status"]), (0, "PASS"))

    def test_identity_is_not_output_type(self):
        for artifact in ("PROFILE", "PROFILE_PACK"):
            with self.subTest(artifact=artifact):
                code, report = self.run_case(profile_pack_id=artifact)
                self.assertEqual(code, 1)
                self.assertIn("GENERATED_PROFILE_MANIFEST_ID_MISMATCH", report["blocking_codes"])

    def test_wrong_operation(self):
        code, report = self.run_case(operation="ACTUALIZACION_PERFIL_LF")
        self.assertEqual(code, 1)
        self.assertIn("GENERATED_PROFILE_MANIFEST_OPERATION_INVALID", report["blocking_codes"])

    def test_unauthorized_states(self):
        for field, value, expected in (
            ("document_status", "VIGENTE", "DOCUMENT_STATUS"),
            ("operational_status", "PRODUCTION", "OPERATIONAL_STATUS"),
            ("runtime", "HABILITADO", "RUNTIME"),
            ("automatic_impact", "PERMITIDO", "AUTOMATIC_IMPACT"),
        ):
            with self.subTest(field=field):
                code, report = self.run_case(**{field: value})
                self.assertEqual(code, 1)
                self.assertIn("GENERATED_PROFILE_MANIFEST_" + expected + "_INVALID", report["blocking_codes"])

if __name__ == "__main__":
    unittest.main()
