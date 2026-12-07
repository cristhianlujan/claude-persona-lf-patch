#!/usr/bin/env python3
"""Replay the native author's real targeted repair in a disposable Git worktree."""
import copy
import hashlib
import json
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(ROOT/"skills/profile_creator/validators"))
from validate_candidate_depth import step180_review,step180_repair_compare,git_blob_sha

BASE="3fa09b85008e80f5d5581033fe99ed45542fa2f1"
OLD_TREE="79982fbf829bd5bb92b08f0fa14cd095369f1eae"
PATCH=ROOT/"sandbox/lf_contract_gate_test/profile_execution_runtime/fixtures/process_architect_candidate_5082.diff"
PROPOSAL=ROOT/"skills/profile_creator/fixtures/semantic_depth/process_architect_step180_repair.json"
PACK_PATH="profiles/process_architect"

def git(cwd,*args):
    return subprocess.check_output(["git","-C",str(cwd),*args],stderr=subprocess.STDOUT).decode().strip()

def snapshot(worktree):
    git(worktree,"add",PACK_PATH,"sandbox/lf_contract_gate_test/changesets/LF-PROCESS-ARCHITECT-CONTINUITY-V2.json")
    tree=git(worktree,"write-tree")
    revision=git(worktree,"rev-parse",tree+":"+PACK_PATH)
    entries=[]
    for line in git(worktree,"ls-tree","-r",revision).splitlines():
        meta,path=line.split("\t",1)
        mode,kind,sha=meta.split()
        assert kind=="blob" and mode=="100644"
        entries.append({"path":path,"blob_sha":sha})
    files={x["path"]:(worktree/PACK_PATH/x["path"]).read_bytes().decode("utf-8") for x in entries}
    assert len(entries)==22
    assert all(git_blob_sha(files[x["path"]])==x["blob_sha"] for x in entries)
    return {"files":files},{"candidate_tree":revision,"files":entries}

def main():
    plan=json.loads(PROPOSAL.read_text(encoding="utf-8"))
    assert hashlib.sha256(PATCH.read_bytes()).hexdigest()=="b8e96fce977a5226c5672c932df7d6dc2b16ea83b877212db9b5fcc602a7c449"
    assert git(ROOT,"rev-parse",BASE+":"+PACK_PATH)=="4dc4f9014895a5a29c61a9d1f44ceb65bc156767"
    with tempfile.TemporaryDirectory() as tmp:
        wt=Path(tmp)/"worktree"
        git(ROOT,"worktree","add","--detach",str(wt),BASE)
        try:
            git(wt,"apply","--check",str(PATCH));git(wt,"apply",str(PATCH))
            before,bd=snapshot(wt)
            assert bd["candidate_tree"]==OLD_TREE==plan["base_candidate_tree"]
            blocked=step180_review(before,bd)
            assert blocked["blocking_codes"]==plan["repair_codes"],blocked
            for change in plan["changes"]:
                path=wt/PACK_PATH/change["path"]
                raw=path.read_bytes().decode("utf-8")
                assert git_blob_sha(raw)==change["previous_blob_sha"]
                revised=raw+change["append"]
                assert git_blob_sha(revised)==change["expected_new_blob_sha"],change
                path.write_bytes(revised.encode("utf-8"))
            after,ad=snapshot(wt)
            assert ad["candidate_tree"]!=OLD_TREE
            report=step180_repair_compare(before,bd,after,ad,plan)
            assert report["status"]=="TARGETED_STRUCTURAL_REPAIR_VERIFIED",report
            assert len(report["changed_files"])==2
            assert report["rebind_authorized"] is False and report["official_step180_pass"] is False
            assert step180_review(after,ad)["status"]=="NATIVE_REVIEW_REQUIRED"
            assert step180_review(before,bd)["status"]=="RETURN_TO_WORKER_FOR_SELF_REPAIR"
            assert git(wt,"cat-file","-t",OLD_TREE)=="tree"
            # Regression controls: stale original, omitted change, uncorrected source,
            # extra material mutation, stale revision. No official receipt is produced.
            bad=copy.deepcopy(plan);bad["base_candidate_tree"]="f"*40
            assert "PACK180_REPAIR_BASE_DRIFT" in step180_repair_compare(before,bd,after,ad,bad)["blocking_codes"]
            bad=copy.deepcopy(plan);bad["changes"].pop()
            assert "PACK180_REPAIR_CHANGE_SCOPE_DRIFT" in step180_repair_compare(before,bd,after,ad,bad)["blocking_codes"]
            bad=copy.deepcopy(plan);bad["changes"][0]["expected_new_blob_sha"]="f"*40
            assert any(c.startswith("PACK180_REPAIR_HASH_OR_REASON_INVALID") for c in step180_repair_compare(before,bd,after,ad,bad)["blocking_codes"])
            assert "PACK180_REPAIR_AFTER_STILL_BLOCKED" in step180_repair_compare(before,bd,before,bd,plan)["blocking_codes"]
            assert "PACK180_REPAIR_NEW_REVISION_REQUIRED" in step180_repair_compare(before,bd,after,{**ad,"candidate_tree":OLD_TREE},plan)["blocking_codes"]
            extra=copy.deepcopy(after);extra["files"]["README.md"]+="\nUnrelated change.\n"
            ed=copy.deepcopy(ad)
            for item in ed["files"]:
                if item["path"]=="README.md": item["blob_sha"]=git_blob_sha(extra["files"]["README.md"])
            assert "PACK180_REPAIR_CHANGE_SCOPE_DRIFT" in step180_repair_compare(before,bd,extra,ed,plan)["blocking_codes"]
            print("LF5082_STEP180_REAL_REPAIR_2_FILES_20_UNCHANGED")
            print("LF5082_STEP180_REPAIR_NEGATIVES_6_OF_6")
            print(json.dumps(report,ensure_ascii=False))
            print("LF5082_STEP180_TARGETED_REPAIR_VERIFIED_NATIVE_REVIEW_REQUIRED")
        finally:
            git(ROOT,"worktree","remove","--force",str(wt))

if __name__=="__main__":
    main()
