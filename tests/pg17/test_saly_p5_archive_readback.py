"""Qualification of the shared raw ZIP reader; deliberately local fixtures."""
import hashlib
import io
import os
from pathlib import Path
import runpy
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[2]
os.environ.setdefault("LF_PROFILE_EDGE_URL", "http://127.0.0.1:1")
read = runpy.run_path(str(ROOT / "scripts/lf_profile_native_resume.py"),
                     run_name="p5_archive_test")["github_actions_verified_json_archive"]

def archive(entries):
    stream = io.BytesIO()
    with zipfile.ZipFile(stream, "w", compression=zipfile.ZIP_DEFLATED) as z:
        for name, content in entries:
            z.writestr(name, content)
    return stream.getvalue()

def metadata(raw):
    return {"digest": "sha256:" + hashlib.sha256(raw).hexdigest()}

class ArchiveTests(unittest.TestCase):
    def test_exact(self):
        raw = archive([("receipt.json", '{"fixture_only":true,"effect_authority":false}')])
        self.assertEqual(read(raw, metadata(raw), member="receipt.json"),
                         {"fixture_only": True, "effect_authority": False})

    def test_bad_digest(self):
        raw = archive([("receipt.json", "{}")])
        with self.assertRaisesRegex(ValueError, "ARCHIVE_DIGEST_MISMATCH"):
            read(raw, metadata(raw + b"x"), member="receipt.json")

    def test_wrong_member(self):
        raw = archive([("other.json", "{}")])
        with self.assertRaisesRegex(ValueError, "ARCHIVE_MEMBER_INVALID"):
            read(raw, metadata(raw), member="receipt.json")

    def test_multiple_members(self):
        raw = archive([("receipt.json", "{}"), ("extra.json", "{}")])
        with self.assertRaisesRegex(ValueError, "ARCHIVE_MEMBER_INVALID"):
            read(raw, metadata(raw), member="receipt.json")

    def test_duplicate_json_key(self):
        raw = archive([("receipt.json", '{"x":1,"x":2}')])
        with self.assertRaisesRegex(ValueError, "JSON_DUPLICATE_KEY"):
            read(raw, metadata(raw), member="receipt.json")

    def test_nonfinite(self):
        raw = archive([("receipt.json", '{"x":NaN}')])
        with self.assertRaisesRegex(ValueError, "JSON_NONFINITE"):
            read(raw, metadata(raw), member="receipt.json")

    def test_nonobject(self):
        raw = archive([("receipt.json", "[]")])
        with self.assertRaisesRegex(ValueError, "ARCHIVE_JSON_INVALID"):
            read(raw, metadata(raw), member="receipt.json")

    def test_corrupt_zip(self):
        raw = b"not a zip"
        with self.assertRaisesRegex(ValueError, "ARCHIVE_DECODE_INVALID"):
            read(raw, metadata(raw), member="receipt.json")

    def test_path_traversal(self):
        raw = archive([("../receipt.json", "{}")])
        with self.assertRaisesRegex(ValueError, "ARCHIVE_MEMBER_INVALID"):
            read(raw, metadata(raw), member="receipt.json")

if __name__ == "__main__":
    unittest.main()
