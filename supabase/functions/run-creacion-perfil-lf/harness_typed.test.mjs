import test from "node:test";
import assert from "node:assert/strict";
import { typecheckStepEvidence, typedRejection, primaryEvidenceKey } from "./harness_typed.ts";

const contract = { step_id: "intake", required_evidence_keys: ["intake_minimo", "step_result", "blocking_codes"],
  pass_condition: { must_have_evidence: "intake_minimo", must_not_be_generic: true } };
const good = { intake_minimo: { target_code: "PERFIL-X", findings: ["a"] }, step_result: "PENDING_SERVER_JUDGE", blocking_codes: [],
  consumed_refs: ["router", { step_id: "contract_read" }], harness_telemetry: { worker: { tokens_out: 10, model_calls: 1 } } };

test("well-typed evidence passes with no errors", () => {
  assert.deepEqual(typecheckStepEvidence(contract, good), []);
  assert.equal(primaryEvidenceKey({ step_id: "x", pass_condition: { must_have_evidence: ["a"] } }), null);
});

test("structural defects are listed, closed and ordered", () => {
  const errs = typecheckStepEvidence(contract, { intake_minimo: true, step_result: 1, blocking_codes: ["A", 2],
    consumed_refs: [""], harness_telemetry: { judge: { ms: -1 } } });
  assert.deepEqual(errs.map((e) => [e.code, e.path]), [["PRIMARY_EVIDENCE_NOT_STRUCTURED", "$.intake_minimo"],
    ["ENVELOPE_TYPE", "$.step_result"], ["ENVELOPE_TYPE", "$.blocking_codes[1]"], ["CONSUMED_REFS_TYPE", "$.consumed_refs[0]"],
    ["TELEMETRY_TYPE", "$.harness_telemetry.judge.ms"]]);
  assert.deepEqual(typecheckStepEvidence(contract, { ...good, intake_minimo: {} }).map((e) => e.code), ["PRIMARY_EVIDENCE_EMPTY"]);
  assert.deepEqual(typecheckStepEvidence(contract, { step_result: "x", blocking_codes: [] }).map((e) => e.path), ["$.intake_minimo"]);
  assert.deepEqual(typecheckStepEvidence(contract, []).map((e) => e.code), ["EVIDENCE_NOT_OBJECT"]);
});

test("rejection returns the same step to the worker and records nothing", () => {
  const r = typedRejection("intake", [{ code: "X", path: "$", expected: "a", observed: "b" }]);
  assert.equal(r.continuation_disposition, "RETURN_TO_WORKER_FOR_SELF_REPAIR");
  assert.equal(r.next_step, "intake"); assert.equal(r.write_executed, false);
});
