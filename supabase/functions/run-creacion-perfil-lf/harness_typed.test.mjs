import test from "node:test";
import assert from "node:assert/strict";
import { typedRefusal, typedRejection, TYPED_INVALID_CODE } from "./harness_typed.ts";

const dbRefusal = { outcome: "BLOCKED", code: TYPED_INVALID_CODE, step_id: "intake", write_executed: false,
  harness_durable: { admitted: false, code: TYPED_INVALID_CODE, contract_source: "PINNED_REVISION",
    typed_check: { schema_version: "LF_HARNESS_TYPED_EVIDENCE_CHECK_V1", valid: false,
      errors: [{ code: "ENVELOPE_TYPE", path: "$.blocking_codes", expected: "array<string>", observed: "string" }] } } };

test("the database typed verdict is projected, with the contract source fixed for the execution", () => {
  const t = typedRefusal(dbRefusal);
  assert.equal(t.stepId, "intake"); assert.equal(t.contractSource, "PINNED_REVISION");
  assert.deepEqual(t.errors.map((e) => e.path), ["$.blocking_codes"]);
});

test("other outcomes are not typed refusals", () => {
  assert.equal(typedRefusal({ outcome: "STEP_RECORDED", status: "STEP_CLEAN_PASS" }), null);
  assert.equal(typedRefusal({ outcome: "BLOCKED", code: "LF_HARNESS_NO_PROGRESS_REPEATED_SUBMISSION" }), null);
  assert.equal(typedRefusal(null), null);
});

test("rejection returns the same step to the worker and records nothing", () => {
  const r = typedRejection("intake", [{ code: "X", path: "$", expected: "a", observed: "b" }], "LIVE_CONTRACT");
  assert.equal(r.continuation_disposition, "RETURN_TO_WORKER_FOR_SELF_REPAIR");
  assert.equal(r.next_step, "intake"); assert.equal(r.write_executed, false); assert.equal(r.typed_check.contract_source, "LIVE_CONTRACT");
});
