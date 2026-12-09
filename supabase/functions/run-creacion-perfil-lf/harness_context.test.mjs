import test from "node:test";
import assert from "node:assert/strict";
import { parseContextRead, readContextIndex, readContext, CONTEXT_READ_RPC } from "./harness_context.ts";

test("read requests are shape-checked only", () => {
  assert.deepEqual(parseContextRead({ for_step_id: "classification", source_step_ids: ["intake"] }),
    { ok: true, req: { for_step_id: "classification", source_step_ids: ["intake"], keys: null } });
  assert.equal(parseContextRead({ for_step_id: "classification", source_step_ids: [] }).code, "CONTEXT_SOURCE_STEPS_INVALID");
  assert.equal(parseContextRead({ for_step_id: "classification", source_step_ids: ["a", "a"] }).code, "CONTEXT_SOURCE_STEPS_INVALID");
  assert.equal(parseContextRead({ for_step_id: "X", source_step_ids: ["a"] }).code, "CONTEXT_FOR_STEP_INVALID");
  assert.equal(parseContextRead({ for_step_id: "a", source_step_ids: ["b"], keys: ["$bad key"] }).code, "CONTEXT_KEYS_INVALID");
});

test("index is dropped when invalid or unreadable; read passes the database answer through", async () => {
  const idx = { schema_version: "LF_HARNESS_CONTEXT_INDEX_V1", status: "OK", execution_id: "EXEC-A", for_step_id: "classification", entries: [] };
  assert.deepEqual(await readContextIndex(async () => idx, "EXEC-A", "classification"), idx);
  assert.equal(await readContextIndex(async () => ({ ...idx, execution_id: "EXEC-B" }), "EXEC-A", "classification"), null);
  assert.equal(await readContextIndex(async () => { throw new Error("x"); }, "EXEC-A", "classification"), null);
  const calls = [];
  const out = await readContext(async (n, a) => { calls.push([n, a]); return { schema_version: "LF_HARNESS_CONTEXT_READ_V1", status: "BLOCKED", code: "SOURCE_NOT_READABLE" }; },
    "EXEC-A", { for_step_id: "classification", source_step_ids: ["canonical_design"], keys: null });
  assert.equal(out.code, "SOURCE_NOT_READABLE");
  assert.deepEqual(calls[0], [CONTEXT_READ_RPC, { p_execution_id: "EXEC-A", p_for_step_id: "classification", p_source_step_ids: ["canonical_design"], p_keys: null }]);
});
