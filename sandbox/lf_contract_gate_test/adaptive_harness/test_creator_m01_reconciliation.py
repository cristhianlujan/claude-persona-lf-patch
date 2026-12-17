"""Readback of the M01 source-only inventory; not a live catalog or semantic qualification."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]


def check_inventory(report, skill):
    section = report.split("## Active step / contract / judge coverage\n", 1)[1].split("## Exact source and evidence mapping", 1)[0]
    rows = [line.strip().strip("|").split("|") for line in section.splitlines()
            if re.match(r"^\| (?:\d+|NULL \(S0\)) \|", line)]
    rows = [[cell.strip() for cell in row] for row in rows]
    creator = skill.split("### CREACION_PERFIL_LF\n", 1)[1].split("### ACTUALIZACION_PERFIL_LF", 1)[0]
    declarations = re.findall(r"^- `(OPEN|\d+) ([a-z_]+)`", creator, re.M)
    expected = [step for _, step in declarations]
    assert len(expected) == len(set(expected)) and expected, "invalid source inventory"
    assert [row[1] for row in rows] == expected, "missing, duplicate or misordered step"
    assert all(len(row) == 8 and row[4] and row[5] for row in rows), "missing contract or judge"
    for row, (order, _) in zip(rows, declarations):
        assert row[0] == ("NULL (S0)" if order == "OPEN" else order), "order mismatch"
        assert row[3] in ("Required", "Conditional"), "applicability missing"
        assert row[6].isdigit(), "invalid historical count"
        assert row[7] == "Historical only; compatibility unproven", "unverified historical PASS transferred"
    assert len({row[4] for row in rows}) == len(rows), "duplicate contract"
    assert len({row[5] for row in rows}) == len(rows), "duplicate judge"
    source = report.split("## Exact source and evidence mapping\n", 1)[1].split("## Donor universe", 1)[0]
    mapped = [line.split("|")[1].strip() for line in source.splitlines()
              if line.startswith("| ") and not line.startswith("| Step |")]
    assert mapped == expected, "source mapping incomplete or duplicated"
    return len(rows)


class CreatorM01Readback(unittest.TestCase):
    def setUp(self):
        self.report = (ROOT / "docs/lf_creator_m01_reconciliation.md").read_text(encoding="utf-8")
        self.skill = (ROOT / "skills/profile_creator/SKILL.md").read_text(encoding="utf-8")

    def test_complete_inventory_matches_source(self):
        self.assertGreater(check_inventory(self.report, self.skill), 0)

    def test_missing_step_rejected(self):
        bad = re.sub(r"^\| NULL \(S0\) \|.*\n", "", self.report, count=1, flags=re.M)
        with self.assertRaisesRegex(AssertionError, "missing, duplicate or misordered"):
            check_inventory(bad, self.skill)

    def test_unverified_pass_rejected(self):
        bad = self.report.replace("Historical only; compatibility unproven", "CURRENT PASS", 1)
        with self.assertRaisesRegex(AssertionError, "historical PASS transferred"):
            check_inventory(bad, self.skill)


if __name__ == "__main__":
    unittest.main()
