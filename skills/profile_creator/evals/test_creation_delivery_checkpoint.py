#!/usr/bin/env python3
"""Regression for a materialized candidate that never reached GitHub."""

import hashlib
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "validators"))
from prepare_profile_creation_delivery import checkpoint


class DeliveryCheckpointTest(unittest.TestCase):
    def setUp(self):
        space = tempfile.TemporaryDirectory(prefix="lf_creator_delivery_")
        self.addCleanup(space.cleanup)
        self.repo = Path(space.name)
        self.artifact = ROOT / "fixtures/semantic_depth/positive_candidate_pack.json"
        self.pack = json.loads(self.artifact.read_bytes())
        self.slug = "creation_delivery_fixture"
        self.target = self.repo / "profiles" / self.slug

    def git(self, *args):
        return subprocess.check_output(["git", "-C", str(self.repo), *args], stderr=subprocess.STDOUT, text=True).strip()

    def commit(self):
        self.git("add", ".")
        self.git("-c", "user.name=LF Fixture", "-c", "user.email=lf@example.invalid",
                 "-c", "commit.gpgsign=false", "commit", "-m", "Delivery fixture")
        return self.git("rev-parse", "HEAD")

    def assert_candidate_only(self, result):
        self.assertEqual(result["document_status"], "CANDIDATO")
        self.assertEqual(result["operational_status"], "READ_ONLY")
        self.assertEqual(result["runtime"], "NO_HABILITADO")
        self.assertEqual(result["automatic_impact"], "BLOQUEADO")
        self.assertFalse(result["official_registration_verified"])
        self.assertFalse(result["promotion_authorized"])

    def test_local_candidate_reports_publication_pending(self):
        result = checkpoint(self.artifact, self.slug)
        self.assertEqual(result["status"], "GITHUB_PUBLICATION_PENDING")
        self.assertEqual(result["artifact_sha256"], hashlib.sha256(self.artifact.read_bytes()).hexdigest())
        self.assertIsNone(result["main_revision"])
        self.assert_candidate_only(result)

    def test_exact_source_and_no_false_readback(self):
        self.git("init", "-q", "--object-format=sha1")
        self.git("config", "core.autocrlf", "false")
        (self.repo / "README").write_text("Base\n", encoding="utf-8")
        absent = self.commit()
        self.git("update-ref", "refs/remotes/origin/main", absent)
        self.assertEqual(checkpoint(self.artifact, self.slug, self.repo, absent)["status"],
                         "GITHUB_PUBLICATION_PENDING")

        for name, content in self.pack["files"].items():
            target = self.target / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(content.encode("utf-8"))
        published = self.commit()
        self.assertEqual(checkpoint(self.artifact, self.slug, self.repo, published)["status"],
                         "MAIN_REVISION_NOT_BOUND")

        self.git("update-ref", "refs/remotes/origin/main", published)
        result = checkpoint(self.artifact, self.slug, self.repo, published)
        self.assertEqual(result["status"], "CANDIDATE_SOURCE_VERIFIED")
        self.assert_candidate_only(result)

        (self.target / "SKILL.md").write_text("Changed\n", encoding="utf-8")
        (self.target / "README.md").unlink()
        (self.target / "unexpected.md").write_text("Unexpected\n", encoding="utf-8")
        changed = self.commit()
        self.git("update-ref", "refs/remotes/origin/main", changed)
        result = checkpoint(self.artifact, self.slug, self.repo, changed)
        self.assertEqual(result["status"], "GITHUB_READBACK_MISMATCH")
        self.assertEqual(result["mismatched_paths"], ["README.md", "SKILL.md", "unexpected.md"])

    def test_requested_slug_matches_manifest_if_declared(self):
        manifest = json.loads(self.pack["files"]["manifest.json"])
        manifest["profile_slug"] = "different_profile"
        self.pack["files"]["manifest.json"] = json.dumps(manifest)
        artifact = self.repo / "other_profile.json"
        artifact.write_text(json.dumps(self.pack), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "CANDIDATE_PROFILE_SLUG_MISMATCH"):
            checkpoint(artifact, self.slug)


if __name__ == "__main__":
    unittest.main()
