#!/usr/bin/env python3
"""Documentary and deterministic input checks, not database authority."""
import json,re
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
REQUIRED=("manifest.json","evals/eval_matrix.json","SKILL.md","README.md","contracts/main_contract.md","schemas/input.schema.json","schemas/output.schema.json","judges/mini_judge.md","checklists/preflight_checklist.md","examples/successor.json","fixtures/cases.json","validators/validate_pack.py","evals/evaluate.py","handoffs/replay.md","adapters/governed_invocation.md")
SHA=re.compile(r"^[0-9a-f]{40}$")
BRANCH=re.compile(r"^lf/candidate/[A-Za-z0-9_-]+(?:/[A-Za-z0-9_-]+)*$")
INITIAL=re.compile(r"^EXEC-SKILL-[A-Z0-9]{16}$")
NUMBERED=re.compile(r"^EXEC-[A-Z0-9-]+-[0-9]{3}$")
def derive(data):
    if type(data) is not dict or set(data)!={"predecessor_execution_id","candidate","reason"}:
        raise ValueError("INPUT_SCOPE")
    p,c,r=data["predecessor_execution_id"],data["candidate"],data["reason"]
    if not isinstance(p,str) or len(p)>180 or not isinstance(r,str) or not r.strip() or len(r)>1000:
        raise ValueError("INPUT_SHAPE")
    if type(c) is not dict or set(c)!={"branch","commit_sha","tree"} or any(not isinstance(x,str) for x in c.values()):
        raise ValueError("CANDIDATE_SHAPE")
    if not BRANCH.fullmatch(c["branch"]) or not SHA.fullmatch(c["commit_sha"]) or not SHA.fullmatch(c["tree"]):
        raise ValueError("CANDIDATE_IDENTITY")
    if INITIAL.fullmatch(p): return p+"-001"
    if not NUMBERED.fullmatch(p) or int(p[-3:])>=999: raise ValueError("SUCCESSOR_IDENTITY")
    return p[:-3]+f"{int(p[-3:])+1:03}"
def validate():
    for p in REQUIRED:
        f=ROOT/p
        assert f.is_file() and f.stat().st_size>0,p
    for p in ("schemas/input.schema.json","schemas/output.schema.json","examples/successor.json","fixtures/cases.json"):
        json.loads((ROOT/p).read_text())
    manifest=json.loads((ROOT/"manifest.json").read_text())
    assert sorted(manifest["files"])==sorted(REQUIRED)
    matrix=json.loads((ROOT/"evals/eval_matrix.json").read_text())
    assert len(matrix["cases"])==len(json.loads((ROOT/"fixtures/cases.json").read_text()))
    assert json.loads((ROOT/"schemas/input.schema.json").read_text())["additionalProperties"] is False
    assert "LF_SKILL_OPEN_SUCCESSOR_EXECUTION" in (ROOT/"SKILL.md").read_text()
    example=json.loads((ROOT/"examples/successor.json").read_text())
    assert derive(example["input"])==example["expected_opening"]["successor_execution_id"]
    return {"status":"PASS","scope":"DOCUMENTARY_PACKAGE_AND_INPUT_ONLY","files":len(REQUIRED)}
if __name__=="__main__": print(json.dumps(validate()))
