"""Runs the shared RFC 8785 vectors against the Python twin (the PG17 test runs the same file)."""
from __future__ import annotations

import json
import pathlib
import sys
import unittest

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

from lf_jcs_v1 import JcsError, canonicalize, loads, sha256_hex  # noqa: E402

VECTORS = json.loads((HERE / "lf_jcs_vectors_v1.json").read_text(encoding="utf-8"))["vectors"]


class JcsVectors(unittest.TestCase):
    def test_vectors(self) -> None:
        self.assertGreaterEqual(len(VECTORS), 20)
        for v in VECTORS:
            with self.subTest(v["name"]):
                if v.get("error"):
                    with self.assertRaises(JcsError):
                        canonicalize(loads(v["input"]))
                else:
                    self.assertEqual(canonicalize(loads(v["input"])), v["expected"])

    def test_idempotent(self) -> None:
        for v in VECTORS:
            if not v.get("error"):
                once = canonicalize(loads(v["input"]))
                self.assertEqual(canonicalize(loads(once)), once, v["name"])

    def test_sha_known(self) -> None:
        self.assertEqual(sha256_hex({"a": 1.0}), sha256_hex(loads('{"a":1}')))

    def test_invalid_object_keys_rejected(self) -> None:
        for value in ({1: "x"}, {"\ud800": "x"}, {"nested": {"\udfff": "x"}}):
            with self.subTest(value=repr(value)), self.assertRaises(JcsError):
                canonicalize(value)

    def test_duplicate_key_rejected(self) -> None:
        with self.assertRaises(JcsError):
            loads('{"a":1,"a":2}')


if __name__ == "__main__":
    unittest.main()
