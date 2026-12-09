import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { constructSandboxEvidence } from './sandbox_construction_candidate.mjs';

const repo = new URL('../../../../', import.meta.url);
const read = (file) => readFileSync(new URL(file, import.meta.url));
const sha = (value) => createHash('sha256').update(value).digest('hex');
const manifest = JSON.parse(read('sandbox_construction_candidate.json'));
const recipe = read('sandbox_construction_candidate.mjs');
const profilePath = 'profiles/evidence_lineage_reviewer_lf/SKILL.md';
const exactProfile = '2acf40bb9130a76a1b8cf3dc5a71dae1f0da0b3c';
const python = process.env.LF_SANDBOX_TEST_PYTHON ?? 'python3';

test('the source package preserves exact implementation and compatible consumer pack', () => {
  assert.equal(sha(recipe), manifest.delivery.implementation_sha256);
  const headBlob = execFileSync('git',['rev-parse',`HEAD:${profilePath}`],{cwd:repo,encoding:'utf8'}).trim();
  assert.equal(headBlob, exactProfile);
  assert.equal(manifest.contract.scope,'SANDBOX_ONLY');
  assert.equal(manifest.migration.mode,'CANDIDATE_ONLY');
});

test('the existing execution contract cross-binds the sandbox result and the reviewer stays independent', () => {
  const sourceBytes = execFileSync('git',['show',`HEAD:${profilePath}`],{cwd:repo});
  const source = {ref:profilePath,bytes:sourceBytes,sha256:sha(sourceBytes)};
  const request = {scope:'SANDBOX_ONLY',operation:'EVIDENCE_READBACK',expected_source_sha256:source.sha256};
  const result = constructSandboxEvidence(request,{
    runId:'EXEC-ISOLATED-HARNESS',source,
    implementation:{ref:manifest.delivery.implementation_ref,sha256:manifest.delivery.implementation_sha256},
    contract:{ref:'fixture:SANDBOX_CONSTRUCTION/1.0.0',sha256:sha(JSON.stringify(manifest.contract))},
  });
  assert.equal(result.outcome,'SANDBOX_CANDIDATE_READY');
  assert.equal(result.quality_state,'QUALITY_PENDING');
  assert.equal(result.artifact.sha256,sha(result.artifact.readback));
  const sourceHead = execFileSync('git',['rev-parse','HEAD'],{cwd:repo,encoding:'utf8'}).trim();
  const output = execFileSync(python,['-B','-c',`
import copy
import json
import runpy
import sys

from pathlib import Path

root = Path("sandbox/lf_contract_gate_test")
contract = runpy.run_path(str(root / "capability_execution_contract/capability_execution_contract_v1.py"))
quality = runpy.run_path(str(root / "transversal_assets/independent_assurance/validate_independent_review_subject_envelope_v3.py"))
payload = json.load(sys.stdin)
orch = "EXEC-ISOLATED-ORCH"
consumer = "EXEC-ISOLATED-CONSUMER"
dispatch = "4f3bd8e6-f57e-45c2-af49-dd5ca4883a6b"
result = payload["result"]
refs = {
    key: {"ref": "fixture:" + key, "revision": payload["source_head"], "digest": result["source"]["sha256"]}
    for key in contract["load_contract"]()["required_authority_refs"]
}
request = contract["build_request"](
    orchestrator_execution_id=orch, consumer_execution_id=consumer, capability_code="SANDBOX_CONSTRUCTION",
    plan_digest=contract["digest"]({"candidate": "SANDBOX_CONSTRUCTION", "scope": "SANDBOX_ONLY"}),
    dispatch_receipt_id=dispatch, dispatch_scope={"effect": "SANDBOX_ONLY"},
    entry_guard_readback={"ready": True, "decision": "ORCHESTRATOR_ENTRY_ACCEPTED",
        "guard_code": "ORCHESTRATOR_EXECUTION_GUARD_V1", "orchestrator_execution_id": orch, "receipt_id": dispatch},
    authority_refs=refs, input_ref="fixture:request", input_digest=contract["digest"](payload["request"]),
    source_revision=payload["source_head"],
)
receipt = contract["build_receipt"](request, output_ref="fixture:readback",
    output_digest=result["artifact"]["sha256"],
    evidence_refs=[{"ref": result["source"]["ref"], "digest": result["source"]["sha256"]}])
contract["validate_receipt"](request, receipt)
crossed = copy.deepcopy(receipt)
crossed["consumer_execution_id"] = "EXEC-WRONG-CONSUMER"
try:
    contract["validate_receipt"](request, crossed)
except contract["ContractError"] as error:
    assert str(error) == "BLOCK_RECEIPT_CROSSBIND:consumer_execution_id"
else:
    raise AssertionError("cross-bound receipt accepted")
subject = {"subject_type": "CAPABILITY", "subject_ref": "SANDBOX_CONSTRUCTION/1.0.0",
    "subject_sha256": result["artifact"]["sha256"], "source_head_sha": payload["source_head"],
    "producer_execution_id": consumer, "reviewer_execution_id": "EXEC-INDEPENDENT-REVIEWER",
    "review_required": True, "required_dimensions": ["SOURCE_EXACTNESS", "EFFECT_BOUNDARY"]}
assert quality["validate_envelope"](subject)[1] == "MISSING_subject_receipt_id"
assert quality["validate_envelope"](dict(subject, subject_receipt_id="fixture-subject-receipt"))[0] == "PASS_ENVELOPE_SHAPE"
print("PASS_EXISTING_EXECUTION_AND_REVIEW_CONTRACTS")
`],{cwd:repo,encoding:'utf8',input:JSON.stringify({request,result,source_head:sourceHead})});
  assert.match(output,/PASS_EXISTING_EXECUTION_AND_REVIEW_CONTRACTS/);
});
