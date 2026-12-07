#!/usr/bin/env python3
"""Step 180 producer controls; structural proof, not native semantic execution."""
import copy
import json
import sys
import unittest
from pathlib import Path
ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT/"skills/profile_creator/validators"))
from validate_candidate_depth import (validate_candidate, step180_review, git_blob_sha,
                                      explicit_acceptance, pack_item_role, ROLE_CRITERIA)

class PackInternalDepthTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.pack=json.loads((ROOT/"skills/profile_creator/fixtures/semantic_depth/positive_candidate_pack.json").read_text())
        cls.design={"candidate_tree":"a"*40,"files":[{"path":p,"blob_sha":git_blob_sha(t)} for p,t in cls.pack["files"].items()]}
        cls.review={"candidate_revision":cls.design["candidate_tree"],"execution_id":"EXEC-TEST-STEP180-STRUCTURAL","items":[]}
        for entry in cls.design["files"]:
            p=entry["path"]; lines=cls.pack["files"][p].splitlines()
            line=next(i for i,t in enumerate(lines,1) if len(t.strip())>=12 and any(c.isalnum() for c in t))
            cls.review["items"].append({**entry,"limitations":["Synthetic structural control only"],"checks":[
                {"criterion_id":cid,"line_start":line,"line_end":line,"observed":lines[line-1],
                 "finding":"Synthetic structural fixture for "+p+" "+cid,
                 "obligation_ref":"fixture://"+p+"/"+cid,"expected_pattern":"Concrete fixture pattern for "+cid,
                 "antipattern":"Concrete fixture violation for "+cid,"result":"DEPTH_READY"}
                for cid in ROLE_CRITERIA[pack_item_role(p)]
            ]})
    def assert_block(self, review, code, pack=None, design=None):
        result=step180_review(self.pack if pack is None else pack,self.design if design is None else design,review)
        self.assertTrue(any(c.startswith(code) for c in result["blocking_codes"]),result["blocking_codes"])
        self.assertIsNone(result.get("pack_items_have_depth_matrix"))
    def test_existing_positive_fixture(self):
        self.assertEqual(validate_candidate(self.pack)[0],[])
    def test_plan_covers_all_selected_files(self):
        result=step180_review(self.pack,self.design)
        self.assertEqual(result["status"],"NATIVE_REVIEW_REQUIRED")
        self.assertEqual(len(result["plan"]),len(self.pack["files"]))
        self.assertFalse(result["native_semantic_review_independently_verified"])
    def test_structural_control_assembles_matrix(self):
        result=step180_review(self.pack,self.design,self.review)
        self.assertEqual(result["status"],"STEP180_EVIDENCE_PREPARED",result["blocking_codes"])
        self.assertEqual(len(result["pack_items_have_depth_matrix"]["items"]),len(self.pack["files"]))
        self.assertEqual(result["semantic_quality_review"],"NOT_EXECUTED")
    def test_frozen_pilot_rubric_is_rejected_before_freeze(self):
        raw=(ROOT/"profiles/process_architect/judges/score_rubric.md").read_text(encoding="utf-8")
        self.assertEqual(git_blob_sha(raw),"11c9336258ccea6703c51313b57e086a7fc31c08")
        errors=[]; self.assertIsNone(explicit_acceptance({"judges/score_rubric.md":raw},errors))
        self.assertIn("PACK180_ACCEPTANCE_THRESHOLD_MISSING_OR_AMBIGUOUS:judges/score_rubric.md",errors)
        p=copy.deepcopy(self.pack); p["files"]["judges/score_rubric.md"]=raw
        self.assertTrue(any(c.startswith("PACK180_ACCEPTANCE_THRESHOLD_MISSING") for c in validate_candidate(p)[0]))
    def test_threshold_rejects_negative_ambiguous_and_zero(self):
        for raw in ('PASS_VERDICTS: ["PASS_WITH_RESTRICTIONS"]','PASS_MIN_SCORE: 0/100','PASS_MIN_SCORE: 101/100','PASS_VERDICTS: ["PASS"]\\nPASS_MIN_SCORE: 80/100'):
            errors=[]; self.assertIsNone(explicit_acceptance({"judges/score_rubric.md":raw},errors));self.assertTrue(errors)
        for raw in ('PASS_VERDICTS: ["PASS"]','PASS_MIN_SCORE: 80/100'):
            errors=[]; self.assertIsNotNone(explicit_acceptance({"judges/score_rubric.md":raw},errors)); self.assertEqual(errors,[])
    def test_unbound_source_mutation(self):
        p=copy.deepcopy(self.pack);p["files"]["README.md"]+="\\nchanged"
        self.assert_block(self.review,"PACK180_BLOB_MISMATCH",pack=p)
    def test_invented_excerpt(self):
        review=copy.deepcopy(self.review);review["items"][0]["checks"][0]["observed"]="Invented source that is not in the file"
        self.assert_block(review,"PACK180_OBSERVATION_NOT_IN_SOURCE")
    def test_missing_file_review(self):
        review=copy.deepcopy(self.review);review["items"].pop()
        self.assert_block(review,"PACK180_REVIEW_COVERAGE")
    def test_missing_applicable_criterion(self):
        review=copy.deepcopy(self.review);review["items"][0]["checks"].pop()
        self.assert_block(review,"PACK180_MISSING_CRITERION")
    def test_duplicate_criterion(self):
        review=copy.deepcopy(self.review);review["items"][0]["checks"].append(review["items"][0]["checks"][0])
        self.assert_block(review,"PACK180_CHECK_ID_INVALID")
    def test_duplicate_file_review(self):
        review=copy.deepcopy(self.review);review["items"].append(review["items"][0])
        self.assert_block(review,"PACK180_DUPLICATE_REVIEW")
    def test_weak_criterion_returns_repair(self):
        review=copy.deepcopy(self.review);check=review["items"][0]["checks"][0]
        check["result"]="WEAK";check["repair_action"]="Add the missing obligation and recheck the candidate source."
        result=step180_review(self.pack,self.design,review)
        self.assertEqual(result["status"],"RETURN_TO_WORKER_FOR_SELF_REPAIR")
        self.assertEqual(len(result["repair_actions"]),1)
        self.assertIsNone(result["pack_items_have_depth_matrix"])
    def test_invalid_optional_json(self):
        p=copy.deepcopy(self.pack);p["files"]["domain/extra.json"]="{}"
        self.assertTrue(any(c.startswith("PACK180_EMPTY_JSON_COMPONENT") for c in validate_candidate(p)[0]))
    def test_manifest_reference_not_delivered(self):
        p=copy.deepcopy(self.pack);m=json.loads(p["files"]["manifest.json"]);m["required_files"].append("missing/asset.md")
        p["files"]["manifest.json"]=json.dumps(m)
        self.assertTrue(any(c.startswith("PACK180_MANIFEST_FILE_NOT_DELIVERED") for c in validate_candidate(p)[0]))

if __name__=="__main__":
    unittest.main(verbosity=2)
