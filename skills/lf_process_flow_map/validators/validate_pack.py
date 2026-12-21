"""Pack-required structural validation; not Harness infrastructure and not A08."""
import json,sys
from pathlib import Path
root=Path(__file__).resolve().parents[1]
manifest=json.loads((root/"manifest.json").read_text())
missing=[f for f in manifest["files"] if not (root/f).is_file()]
failures=[{"code":"MISSING_PACK_FILE","path":f} for f in missing]
for f in ("schemas/input.schema.json","schemas/output.schema.json","contracts/source_trace.json","evals/eval_matrix.json"):
    try: json.loads((root/f).read_text())
    except Exception: failures.append({"code":"INVALID_JSON","path":f})
print(json.dumps({"failures":failures,"pass":not failures}))
sys.exit(bool(failures))

