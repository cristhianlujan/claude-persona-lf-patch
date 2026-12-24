import json
from pathlib import Path
import unittest

P = Path(__file__).resolve().parents[1]
REPO = P.parents[1]
M = json.loads((P / "contracts/analysis_skill_manifest_v1.json").read_text(encoding="utf-8"))


class AnalysisPackage(unittest.TestCase):
    def test_single_skill(self):
        self.assertEqual(M["skill_code"], "PROGRAMMING_ANALYSIS_LF")
        self.assertEqual([x.relative_to(P).as_posix() for x in P.rglob("SKILL.md")], ["SKILL.md"])
        self.assertFalse(M["standalone_a1_registration_allowed"])

    def test_steps_match_the_skill(self):
        titles = [line.split("**")[1].rstrip(".") for line in (P / "SKILL.md").read_text(encoding="utf-8").split("## Trazas")[0].splitlines()
                  if line[:2] in ("1.", "2.", "3.", "4.", "5.")]
        self.assertEqual([t.upper().replace(" ", "_") for t in titles], [s["code"] for s in M["steps"]])
        self.assertEqual(M["internal_step_count"], len(M["steps"]))

    def test_referenced_files_exist(self):
        for path in [s["entrypoint"] for s in M["steps"] if s.get("entrypoint")] + [M["external_validator"], M["judge"], *M["kept_as_background"]]:
            self.assertTrue((P / path).exists(), path)
        self.assertTrue((REPO / M["programming_side"]["procedure_source"]).is_file())

    def test_not_enabled(self):
        self.assertEqual((M["runtime"], M["effect"]), ("NO_HABILITADO", "READ_ONLY"))


if __name__ == "__main__":
    unittest.main()
