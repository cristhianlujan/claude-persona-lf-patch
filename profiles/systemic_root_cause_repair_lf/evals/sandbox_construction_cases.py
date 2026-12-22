#!/usr/bin/env python3
"""Candidate contract regressions, not actual profile execution or admission."""
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
from jsonschema import Draft7Validator

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("srcr_runtime", ROOT / "validators/runtime_validate.py")
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
schema = json.loads((ROOT / "schemas/output.schema.json").read_text())
Draft7Validator.check_schema(schema)
run = "fixture-run"
h = "a" * 64
rows = []
def evidence(eid, subject, cls, locator=None):
    rows.append({"evidence_id":eid,"subject":subject,"evidence_class":cls,"source_locator":locator or "fixture:"+eid,"revision_or_observed_at":"fixture-revision","digest":h,"state":"CURRENT"})
    return eid
def seal(manifest):
    manifest.pop("bundle_digest", None)
    manifest["bundle_digest"] = "sha256:" + hashlib.sha256(json.dumps(manifest, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()).hexdigest()
    return manifest
scope=evidence("EV-SCOPE","sandbox_scope:"+run,"SOURCE_PROVENANCE")
isol=evidence("EV-ISOLATION","sandbox_isolation:"+run,"OBSERVED_READBACK")
read=evidence("EV-READBACK","sandbox_readback:"+run,"OBSERVED_READBACK")
src=evidence("EV-SOURCE","fixture-source","SOURCE_PROVENANCE")
imp=evidence("EV-IMPL","fixture-implementation","SOURCE_PROVENANCE","fixture:implementation")
con=evidence("EV-CONTRACT","fixture-contract","SOURCE_PROVENANCE","fixture:contract")
art=evidence("EV-ART","sandbox_artifact:"+run+":result.json","OBSERVED_READBACK")
pos=evidence("EV-POS","sandbox_test:"+run+":POS","OBSERVED_TEST")
neg=evidence("EV-NEG","sandbox_test:"+run+":NEG","OBSERVED_TEST")
m=seal({"manifest_version":"SRCR_EVIDENCE_MANIFEST_V1","bundle_id":"fixture-bundle","observed_at":"2026-12-09T00:00:00Z","producer":{"kind":"TEST_FIXTURE","resolver_ref":"fixture:resolver"},"evidence":rows})
base={"status":"SANDBOX_CANDIDATE_READY","profile_pack_id":"SYSTEMIC_ROOT_CAUSE_REPAIR_LF_V0_6","case_mode":"SANDBOX_CONSTRUCTION","blocking_codes":[],"next_gate":{"gate":"output_validate","entry_condition":"Candidate frozen","exit_condition":"Structural validation"},"sandbox_construction":{"objective":"Build an isolated test pipeline","run_id":run,"scope_evidence_id":scope,"isolation_evidence_id":isol,"readback_evidence_id":read,"source_evidence_ids":[src],"components":[{"id":"CMP","role":"DETERMINISTIC_VALIDATION","implementation_ref":"fixture:implementation","contract_ref":"fixture:contract","version":"fixture-revision","authority_evidence_id":imp,"contract_evidence_id":con}],"edges":[],"artifacts":[{"path":"result.json","sha256":h,"evidence_id":art}],"tests":[{"id":"POS","kind":"POSITIVE","expected":"PASS","observed":"PASS","evidence_id":pos},{"id":"NEG","kind":"NEGATIVE","expected":"BLOCK","observed":"BLOCK","evidence_id":neg}],"missing_requirements":[],"effect_boundary":"SANDBOX_ONLY","quality_state":"QUALITY_PENDING","execution_context":"LOCAL_DIAGNOSTIC"}}
count=0
def check(name, mutate=None, manifest=None, valid=False):
    global count
    x=copy.deepcopy(base)
    if mutate: mutate(x)
    result=mod.validate(x, copy.deepcopy(m if manifest is None else manifest))
    assert result["valid"] is valid, (name,result)
    assert result.get("canonical_quality_accepted") is False, (name,result)
    count+=1
check("nominal structural only",valid=True)
check("missing evidence manifest",manifest={})
check("wrong case mode",lambda x:x.update(case_mode="INCIDENT_REPAIR"))
check("shared effect",lambda x:x["sandbox_construction"].update(effect_boundary="PRODUCTION"))
check("self certified quality",lambda x:x["sandbox_construction"].update(quality_state="ACCEPTED"))
check("missing scope",lambda x:x["sandbox_construction"].pop("scope_evidence_id"))
check("untrusted governed scope",lambda x:x["sandbox_construction"].update(execution_context="GOVERNED_SANDBOX"))
check("wrong test subject",lambda x:x["sandbox_construction"]["tests"][0].update(evidence_id=neg))
check("negative failed",lambda x:x["sandbox_construction"]["tests"][1].update(observed="PASS"))
check("artifact digest changed",lambda x:x["sandbox_construction"]["artifacts"][0].update(sha256="b"*64))
check("artifact outside sandbox",lambda x:x["sandbox_construction"]["artifacts"][0].update(path="../outside"))
check("unknown consumer",lambda x:x["sandbox_construction"]["edges"].append({"producer":"CMP","consumer":"UNKNOWN","transport":"json","enforcement":"gate","on_failure":"BLOCK"}))
def blocked(x):
    x["status"]="NEEDS_MORE_EVIDENCE"
    x["blocking_codes"]=["ADMISSION_MISSING"]
    w=x["sandbox_construction"]
    for k in ("scope_evidence_id","isolation_evidence_id","readback_evidence_id"):w.pop(k)
    for k in ("source_evidence_ids","components","edges","artifacts","tests"):w[k]=[]
    w["missing_requirements"]=["Sandbox admission is absent"]
check("truthful blocked without invented receipts",blocked,manifest={},valid=True)
# Original example and schema branch still accepted; original dedicated suites run in validate_pack.
good=json.loads((ROOT / "examples/good_output.json").read_text())
assert Draft7Validator(schema).is_valid(good), "legacy good output schema regression"
count+=1
print(f"PASS_SRCR_SANDBOX_CONSTRUCTION={count}/{count}")
