#!/usr/bin/env python3
"""Exercise input cases; do not claim database or GitHub effect verification."""
import json,sys
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"validators"))
from validate_pack import derive,validate
validate()
cases=json.loads((ROOT/"fixtures/cases.json").read_text())
for case in cases:
    try: actual=derive(case["input"])
    except ValueError: actual="BLOCKED"
    assert actual==case["expected"],(case["id"],actual,case["expected"])
    print("PASS",case["id"])
print(json.dumps({"status":"PASS","scope":"INPUT_FIXTURES_ONLY","passed":len(cases),"total":len(cases)}))
