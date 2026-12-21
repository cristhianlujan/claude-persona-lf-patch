import copy,json,sys
from pathlib import Path
root=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/"runtime"))
from map import execute
source=json.loads((Path(sys.argv[1]) if len(sys.argv)>1 else root/"fixtures/happy_path/input.json").read_text())
base=execute(source)
tests=[]
def verify(name,ok):
    tests.append({"case":name,"pass":bool(ok)}); assert ok,name
verify("source-snapshot",base["status"]=="MAP_READY_WITH_FINDINGS" and len(base["screens"])==len(source["screens"]) and len(base["transitions"])==len(source["transitions"]) and base["production_verified"] is False and base["no_write"] is True)
x=copy.deepcopy(source); x["business"]="SALY";verify("saly",execute(x)["status"]=="BLOCKED_SCOPE")
x=copy.deepcopy(source); x["mutate"]=True;verify("mutation-request",execute(x)["status"]=="BLOCKED_SCOPE")
x=copy.deepcopy(source); x["source_refs"][0]["sha256"]="";verify("missing-digest",execute(x)["status"]=="NEEDS_SOURCE_CONTEXT")
x=copy.deepcopy(source); x["transitions"].append(x["transitions"][0]);verify("duplicate-edge",execute(x)["status"]=="RETURN_TO_WORKER")
x=copy.deepcopy(source); x["transitions"][0]["entity_type"]="OTHER";verify("wrong-entity",execute(x)["status"]=="RETURN_TO_WORKER")
verify("unknown-owner",all(x["responsible_owner"]=="NOT_DOCUMENTED" for x in base["screens"]))
verify("control-preservation",all(all(t[k]==s[k] for k in ("transition_code","from_state_code","to_state_code","required_permission_code","requires_comment","requires_idempotency_key","audit_required","status")) for t,s in zip(base["transitions"],source["transitions"])))
print(json.dumps({"cases":tests,"passed":len(tests),"total":len(tests),"proof":"LOCAL_REFERENCE_ONLY"},indent=2))
if len(sys.argv)>1: sys.exit(0)
(root/"examples").mkdir(exist_ok=True)
(root/"examples/good_output.json").write_text(json.dumps(base,indent=2,ensure_ascii=False)+"\n")
(root/"examples/bad_output.json").write_text(json.dumps(execute({"business":"SALY"}),indent=2)+"\n")

