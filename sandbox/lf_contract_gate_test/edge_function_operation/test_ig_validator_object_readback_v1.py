"""New transition tests. No provider credentials or external writes."""
from contextlib import nullcontext
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from sandbox.lf_contract_gate_test.edge_function_operation import edge_ig_transport_governed_readback_v1 as body
from sandbox.lf_contract_gate_test.transversal_assets.validation_report.validation_report import ValidationFailed


class ValidatorObjectReadback(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.pins = dict(source_sha="b" * 40, rollback_sha="a" * 40)
        self.meta = dict(status="ACTIVE", slug=body.VALIDATOR, verify_jwt=True, version=21)
        self.start = patch.object(body, "_download", return_value=nullcontext(self.root))
        self.download = self.start.start()
        self.addCleanup(self.start.stop)
        get = patch.object(body, "fetch_metadata", return_value=self.meta)
        self.meta_get = get.start()
        self.addCleanup(get.stop)
        repo = patch.object(body, "_repo_bytes", side_effect=self.content)
        repo.start()
        self.addCleanup(repo.stop)

    @staticmethod
    def content(path, ref):
        return (path + ref).encode()

    def stage(self, after=False):
        ref = self.pins["source_sha" if after else "rollback_sha"]
        paths = ["supabase/functions/" + body.VALIDATOR + "/" + n for n in ("index.ts", "deno.json")]
        paths.append(body.SHARED)
        if after:
            paths.append(body.OBJECT_CONTRACT)
        for path in paths:
            file = self.root / path
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_bytes(self.content(path, ref))

    def test_each_transition_and_exact_target(self):
        for mode, previous, current in (("before", 21, 21), ("after", 21, 22), ("rollback", 22, 23)):
            with self.subTest(mode=mode):
                self.meta["version"] = current
                (self.root / body.OBJECT_CONTRACT).unlink(missing_ok=True)
                self.stage(mode == "after")
                receipt = body.read_validator(mode, previous_version=previous, **self.pins)
                self.download.assert_called_with(body.VALIDATOR)
                self.assertEqual(receipt["status"], "READBACK_PASS")
                self.assertEqual(len(receipt["files_sha256"]), 4 if mode == "after" else 3)
                self.assertEqual(receipt["revision"], self.pins["source_sha" if mode == "after" else "rollback_sha"])

    def test_all_failures_in_one_report(self):
        self.stage(True)
        (self.root / body.OBJECT_CONTRACT).unlink()
        (self.root / body.SHARED).write_bytes(b"drift")
        self.meta_get.side_effect = [self.meta, dict(self.meta, slug="other", verify_jwt=False)]
        with self.assertRaises(ValidationFailed) as caught:
            body.read_validator("after", previous_version=21, **self.pins)
        failures = caught.exception.failures
        self.assertEqual({f["domain"] for f in failures}, {"metadata", "version", "files"})
        self.assertEqual(sum(f["code"] == "IG_SOURCE_DRIFT" for f in failures), 2)
        self.assertIn("IG_METADATA_CHANGED_DURING_READ", [f["code"] for f in failures])

    def test_rollback_forbids_object_residue_and_links(self):
        self.stage()
        self.meta["version"] = 23
        extra = self.root / body.OBJECT_CONTRACT
        extra.write_bytes(b"leftover")
        with self.assertRaisesRegex(ValidationFailed, "IG_BODY_FILE_INVALID"):
            body.read_validator("rollback", previous_version=22, **self.pins)
        extra.unlink()
        extra.symlink_to(self.root / body.SHARED)
        with self.assertRaisesRegex(ValidationFailed, "IG_BODY_LINK"):
            body.read_validator("rollback", previous_version=22, **self.pins)

    def test_reject_bad_pins_before_management_call(self):
        with self.assertRaises(ValidationFailed):
            body.read_validator("before", source_sha="HEAD", rollback_sha="HEAD", previous_version=True)
        self.meta_get.assert_not_called()
        self.download.assert_not_called()

    def test_legacy_three_target_version_unchanged(self):
        with self.assertRaisesRegex(body.ReadbackBlocked, "IG_READBACK_PREVERSION_DRIFT"):
            body.validate(self.meta, body.VALIDATOR, "before", b"x", None, b"x", None)
