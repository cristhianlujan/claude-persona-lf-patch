"""Regression tests for the measured update request (offline, no effects)."""
import tempfile
import unittest
from pathlib import Path

from scripts.lf_profile_update_run import measured_patch_request, build_pre_steps


class MeasuredProfileUpdate(unittest.TestCase):
    def test_profile_and_intent_isolation(self):
        with tempfile.TemporaryDirectory() as tmp:
            candidate = Path(tmp)
            path = candidate / "SKILL.md"
            self.assertIsNone(measured_patch_request("PERFIL-ONE", "one", candidate, []))
            path.write_text("first", encoding="utf-8")
            def patch(slug):
                return measured_patch_request("PERFIL-" + slug.upper(), slug, candidate, [])
            first = patch("one")
            self.assertEqual(first, patch("one"))
            self.assertNotEqual(first, patch("two"))
            self.assertIsNone(patch("../one"))
            path.write_text("second", encoding="utf-8")
            self.assertNotEqual(first, patch("one"))

    def test_defer_only_the_two_measured_workers(self):
        args = ("another_profile", "PERFIL-ANOTHER", "a"*40, "123", {"decision": "UPDATE_REQUIRED"}, [], ["B07"])
        request = {"mode": "MEASURED_PATCH_V1", "patch_sha256": "b"*64}
        def payloads(intent):
            return {s["step_id"]: s["evidence_payload"] for s in build_pre_steps(*args, intent)}
        original, current = payloads(None), payloads(request)
        self.assertEqual(current["method_selection"]["measured_patch"], request)
        self.assertEqual([s for s in current if "measured_worker" in current[s]], ["change_scope", "regression_plan"])
        for key in original.keys() - {"method_selection", "change_scope", "regression_plan"}:
            self.assertEqual(original[key], current[key])
