"""Local adapter tests: canonical chain, real source, transactional state."""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RUN = ROOT / "scripts/saly_p5_run_v1.py"
REQUEST = "Pieza para trabajadores de empresas con convenio: que sepan que pueden pedir parte de su sueldo ya trabajado antes del día de pago, desde la app SALY."


class LocalAdapterTest(unittest.TestCase):
    def test_start_next_and_reject(self):
        with tempfile.TemporaryDirectory() as d:
            state = Path(d) / "state.json"
            response = Path(d) / "response.json"
            def call(*args):
                return subprocess.run([sys.executable, str(RUN), *args,
                                       "--state", str(state)], capture_output=True, text=True)
            first = call("start", REQUEST)
            self.assertEqual(first.returncode, 0, first.stderr)
            self.assertEqual(json.loads(first.stdout)["stage"], "COPY")
            before = state.read_bytes()
            nxt = call("next")
            self.assertEqual(nxt.returncode, 0, nxt.stderr)
            self.assertEqual(json.loads(first.stdout), json.loads(nxt.stdout))
            response.write_text("{}", encoding="utf-8")
            self.assertNotEqual(call("answer", "--response", str(response)).returncode, 0)
            self.assertNotEqual(call("start", REQUEST).returncode, 0)
            self.assertEqual(state.read_bytes(), before)


if __name__ == "__main__":
    unittest.main()
