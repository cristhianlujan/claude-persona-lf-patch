"""Offline validator tree fixtures. No provider, credential or deployment."""
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import edge_bundle_rollback_rehearsal_v1 as r17


class ValidatorRehearsalTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.repo = Path(tmp.name)
        self.git("init", "-q")
        self.functions = self.repo / "supabase/functions"
        for name in r17.PREIMAGE:
            self.write(name, "old")
        self.old = self.tree()
        self.write(r17.ENTRY, 'import {check} from "../_shared/lf_ig_object_contract_v1.ts"')
        self.write(r17.HELPER, 'import {guard} from "./lf_ig_transport_guard_v1.ts"')
        self.new = self.tree()

    def git(self, *args):
        return subprocess.check_output(["git", "-C", str(self.repo), *args], timeout=15)

    def write(self, name, data):
        path = self.functions / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(data, encoding="utf-8")

    def tree(self):
        self.git("add", "supabase")
        return self.git("write-tree").decode().strip()

    def run_local(self, source, rollback):
        with patch.object(r17, "_git", side_effect=self.git):
            return r17.rehearse_validator(source, rollback)

    def test_restore_preserves_guard_and_removes_helper(self):
        result = self.run_local(self.new, self.old)
        self.assertEqual(result["local_forward_changes"], 2)
        self.assertEqual(result["local_rollback_changes"], 2)
        self.assertEqual(result["local_forward_repeat_changes"], 0)
        self.assertEqual(result["local_rollback_repeat_changes"], 0)
        self.assertNotIn(r17.HELPER, result["rollback_file_sha256"])
        self.assertEqual(result["r17_verdict"], "PARTIAL_NOT_AUTHORIZED")
        self.assertFalse(result["provider_deployment_executed"])

    def test_foreign_consumer_and_delta_accumulate(self):
        self.write("other/index.ts", 'import "../_shared/lf_ig_object_contract_v1.ts"')
        with self.assertRaises(RuntimeError) as err:
            self.run_local(self.tree(), self.old)
        self.assertEqual({f["code"] for f in err.exception.failures},
                         {"R17_OTHER_FUNCTION_DELTA", "R17_HELPER_NOT_EXCLUSIVE"})

    def test_no_unpinned_ref(self):
        with self.assertRaises(RuntimeError) as err:
            self.run_local("HEAD", "HEAD~1")
        self.assertEqual({f["domain"] for f in err.exception.failures},
                         {"source", "rollback", "scope", "consumer"})

    def test_unlisted_file_rejected(self):
        self.write(r17.VALIDATOR + "/extra.ts", "extra")
        with self.assertRaisesRegex(RuntimeError, "R17_FILE_SET_DRIFT"):
            self.run_local(self.tree(), self.old)

    def test_validator_cannot_escape_via_shared_symlink(self):
        target = self.repo / "target"
        target.mkdir()
        (target / "_shared").symlink_to(self.repo, target_is_directory=True)
        with self.assertRaisesRegex(r17.CanaryBlocked, "R17_UNSAFE_TEMP_PATH"):
            r17.apply_bundle(target, {r17.HELPER: b"x"}, validator=True)
        self.assertFalse((self.repo / Path(r17.HELPER).name).exists())


if __name__ == "__main__":
    unittest.main()
