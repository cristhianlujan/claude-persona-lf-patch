"""Direct-file verifier fixture qualification, not provider accreditation."""
import hashlib
import unittest
from governed_external_drive_readback_candidate import verify_direct_file


class DirectFileTests(unittest.TestCase):
    def setUp(self):
        self.raw = b"fixture bytes"
        self.pin = dict(id="fixture-file", version="7", headRevisionId="fixture-revision",
                        mimeType="image/png", size=str(len(self.raw)),
                        sha256Checksum=hashlib.sha256(self.raw).hexdigest(), trashed=False)
        self.calls = []

    def read(self, pin=None, metadata=None, media=None):
        def meta(file_id):
            self.calls.append(("metadata", file_id))
            return dict(self.pin)
        def data(file_id, limit):
            self.calls.append(("media", file_id, limit))
            return self.raw
        return verify_direct_file(self.pin if pin is None else pin,
                                  read_metadata=metadata or meta, read_media=media or data)

    def test_exact(self):
        r = self.read()
        self.assertEqual(r["subject_sha256"], self.pin["sha256Checksum"])
        self.assertEqual(r["provider"], "GOVERNED_EXTERNAL")
        self.assertEqual(r["provider_ref"], "drive://files/fixture-file/revisions/fixture-revision")
        for k in ("provider_readback_verified", "resolver_accredited", "ledger_anchor", "effect_authority"):
            self.assertIs(r[k], False)
        self.assertEqual(self.calls, [("metadata", "fixture-file"), ("media", "fixture-file", len(self.raw)), ("metadata", "fixture-file")])

    def test_foreign_id(self):
        with self.assertRaisesRegex(ValueError, "METADATA_PIN_MISMATCH"):
            self.read(metadata=lambda _: dict(self.pin, id="foreign"))
    def test_missing_revision(self):
        with self.assertRaisesRegex(ValueError, "METADATA_INCOMPLETE"):
            self.read(metadata=lambda _: {k: v for k,v in self.pin.items() if k != "headRevisionId"})
    def test_missing_checksum(self):
        with self.assertRaisesRegex(ValueError, "METADATA_INCOMPLETE"):
            self.read(metadata=lambda _: {k: v for k,v in self.pin.items() if k != "sha256Checksum"})
    def test_changed_revision(self):
        vals = iter([dict(self.pin), dict(self.pin, version="8")])
        with self.assertRaisesRegex(ValueError, "REVISION_CHANGED"):
            self.read(metadata=lambda _: next(vals))
    def test_wrong_bytes(self):
        with self.assertRaisesRegex(ValueError, "DIGEST_MISMATCH"):
            self.read(media=lambda *_: b"x" * len(self.raw))
    def test_wrong_size(self):
        with self.assertRaisesRegex(ValueError, "SIZE_MISMATCH"):
            self.read(media=lambda *_: self.raw+b"x")
    def test_trash(self):
        with self.assertRaisesRegex(ValueError, "METADATA_PIN_MISMATCH"):
            self.read(metadata=lambda _: dict(self.pin, trashed=True))
    def test_archive(self):
        with self.assertRaisesRegex(ValueError, "PIN_INVALID"):
            self.read(pin=dict(self.pin, mimeType="application/zip"))
    def test_native_document(self):
        with self.assertRaisesRegex(ValueError, "PIN_INVALID"):
            self.read(pin=dict(self.pin, mimeType="application/vnd.google-apps.document"))
    def test_unbounded(self):
        with self.assertRaisesRegex(ValueError, "PIN_INVALID"):
            self.read(pin=dict(self.pin, size=str(2**32)))
    def test_url_as_id(self):
        with self.assertRaisesRegex(ValueError, "PIN_INVALID"):
            self.read(pin=dict(self.pin, id="https://example.invalid/file"))


if __name__ == "__main__":
    unittest.main()
