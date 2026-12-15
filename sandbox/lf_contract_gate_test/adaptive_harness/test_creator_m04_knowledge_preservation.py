"""M04: preserve verified donor knowledge and exact artifacts in the reconstructed source."""
from __future__ import annotations

import copy
import json
import subprocess
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE / "construction_contracts"))
import preservation_inventory as pi  # noqa: E402

REPO = HERE.parents[2]
PROGRAM = HERE.parent / "profile_creator_development"
INVENTORY = json.loads((PROGRAM / "creator_preservation_inventory.v1.json").read_text(encoding="utf-8"))
CANDIDATE = json.loads((PROGRAM / "creator_construction_contracts.candidate.v1.json").read_text(encoding="utf-8"))
STEPS = {s["step_id"] for s in CANDIDATE["steps"]}


def git(*args):
    return subprocess.run(["git", "-C", str(REPO), *args], capture_output=True, text=True)


def object_id(commit, path):
    out = git("rev-parse", f"{commit}:{path}")
    if out.returncode:
        raise AssertionError(f"source commit not available locally: {commit} (git fetch origin {commit})")
    return out.stdout.strip()


def head_object_id(path):
    out = git("hash-object", path)
    return out.stdout.strip() if out.returncode == 0 else None


def donor_universe():
    """Derived from the donor document and the donor change set, never from the inventory."""
    doc = git("show", f"{INVENTORY['donor_head']}:docs/lf_creator_donor_inventory_20261211.md").stdout
    universe = pi.universe_from_links(doc)
    base = git("merge-base", INVENTORY["donor_head"], "HEAD").stdout.strip()
    changed = git("diff", "--name-only", base, INVENTORY["donor_head"]).stdout.split()
    universe |= {(INVENTORY["donor_head"], path) for path in changed}
    return universe


UNIVERSE = donor_universe()


def check(inv, head=head_object_id, universe=None):
    return pi.validate(inv, object_id, STEPS, head, UNIVERSE if universe is None else universe)


class PreservationInventory(unittest.TestCase):
    def test_inventory_is_valid(self):
        self.assertEqual(check(INVENTORY), [])

    def test_every_disposition_is_present_and_counted(self):
        disp = [e["disposition"] for e in INVENTORY["elements"]]
        self.assertEqual(len(disp), 22)
        self.assertEqual(disp.count("PRESERVED_EXACT_ARTIFACT"), 3)
        self.assertEqual(disp.count("PRESERVED_REPAIRED"), 2)
        self.assertEqual(disp.count("OPEN"), 2)
        self.assertEqual(disp.count("HISTORICAL_ONLY"), 1)

    def mutate(self, eid, fn, head=head_object_id):
        inv = copy.deepcopy(INVENTORY)
        fn(next(e for e in inv["elements"] if e["id"] == eid))
        inv["inventory_sha256"] = pi.inventory_sha256(inv["elements"])
        return check(inv, head)

    def test_rejects_transferred_judgment(self):
        errs = self.mutate("SRCR-V06-PRE-QUALITY-RECEIPT", lambda e: e.update(verdict="PASS"))
        self.assertIn("JUDGMENT_TRANSFERRED:SRCR-V06-PRE-QUALITY-RECEIPT", errs)

    def test_rejects_wrong_source_anchor(self):
        errs = self.mutate("DONOR-PACK-quality_pack", lambda e: e["source"].update(object_id="0" * 40))
        self.assertIn("SOURCE_ANCHOR_MISMATCH:DONOR-PACK-quality_pack", errs)

    def test_rejects_destination_outside_candidate(self):
        errs = self.mutate("SRCR-CLOSURE-PROOF-V2", lambda e: e["destination"].update(steps=["invented_step"]))
        self.assertIn("DESTINATION_NOT_IN_CANDIDATE:SRCR-CLOSURE-PROOF-V2", errs)

    def test_rejects_artifact_changed_at_head(self):
        errs = check(INVENTORY, head=lambda path: "f" * 40)
        self.assertEqual(sum(e.startswith("ARTIFACT_NOT_PRESERVED_EXACTLY") for e in errs), 3)

    def test_repair_must_be_materialized_and_evidenced(self):
        eid = "DONOR-ARTIFACT-phase4_evidence_v1.py"
        donor = next(e for e in INVENTORY["elements"] if e["id"] == eid)["source"]["object_id"]
        self.assertIn(f"REPAIR_NOT_MATERIALIZED:{eid}", check(INVENTORY, head=lambda path: donor))
        errs = self.mutate(eid, lambda e: e["repair"].pop("review_ref"))
        self.assertIn(f"REPAIR_UNEVIDENCED:{eid}", errs)

    def test_universe_is_independent_of_inventory(self):
        self.assertGreaterEqual(len(UNIVERSE), 18)
        self.assertIn("UNIVERSE_EMPTY", check(INVENTORY, universe=set()))
        for eid in ("DONOR-PACK-quality_pack", "SRCR-V06-PRE-QUALITY-RECEIPT", "DONOR-ARTIFACT-SKILL.md"):
            inv = copy.deepcopy(INVENTORY)
            inv["elements"] = [e for e in inv["elements"] if e["id"] != eid]
            inv["inventory_sha256"] = pi.inventory_sha256(inv["elements"])
            errs = check(inv)
            self.assertNotIn("INVENTORY_DIGEST_MISMATCH", errs)
            self.assertTrue(any(e.startswith("UNIVERSE_SOURCE_UNCOVERED") for e in errs), eid)

    def test_empty_inventory_with_recomputed_digest_is_rejected(self):
        inv = copy.deepcopy(INVENTORY)
        inv["elements"] = []
        inv["inventory_sha256"] = pi.inventory_sha256([])
        errs = check(inv)
        self.assertEqual(len(errs), len(UNIVERSE))

    def test_broad_root_element_does_not_cover_pack_sources(self):
        inv = copy.deepcopy(INVENTORY)
        inv["elements"] = [e for e in inv["elements"] if e["id"] != "DONOR-PACK-ui_architect"]
        inv["inventory_sha256"] = pi.inventory_sha256(inv["elements"])
        self.assertTrue(any("profiles/ui_architect" in e for e in check(inv)))

    def test_rejects_historical_only_hiding_knowledge(self):
        errs = self.mutate("SRCR-DYNAMIC-METHOD-CATALOG", lambda e: e.update(disposition="HISTORICAL_ONLY"))
        self.assertIn("HISTORICAL_ONLY_HIDES_KNOWLEDGE:SRCR-DYNAMIC-METHOD-CATALOG", errs)

    def test_rejects_open_without_owner_stage_and_unevidenced(self):
        def f(e):
            e.pop("next_stage")
            e["evidence"] = ""
        errs = self.mutate("OPEN-SEMANTIC-EXTRACTION", f)
        self.assertIn("OPEN_WITHOUT_OWNER_STAGE:OPEN-SEMANTIC-EXTRACTION", errs)
        self.assertIn("DISPOSITION_UNEVIDENCED:OPEN-SEMANTIC-EXTRACTION", errs)

    def test_rejects_unbound_inventory_digest(self):
        inv = copy.deepcopy(INVENTORY)
        inv["elements"].pop()
        self.assertIn("INVENTORY_DIGEST_MISMATCH", check(inv))

    def test_document_carries_plan_acceptance(self):
        plan = json.loads((PROGRAM / "plan.v1.json").read_text(encoding="utf-8"))
        stage = next(s for s in plan["stages"] if s["id"] == "M04")
        doc = (REPO / "docs/lf_creator_m04_knowledge_preservation.md").read_text(encoding="utf-8")
        for item in stage["acceptance"]:
            self.assertIn(item, doc)


if __name__ == "__main__":
    unittest.main()
