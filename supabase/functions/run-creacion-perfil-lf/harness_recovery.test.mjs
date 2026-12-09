import test from "node:test";
import assert from "node:assert/strict";
import { recoveryView, readRecoveryView, staleRevisionRecovery, RECOVERY_PLAN_RPC } from "./harness_recovery.ts";

const plan = { schema_version: "LF_HARNESS_RECOVERY_PLAN_V1", execution_id: "EXEC-A", status: "PLANNED",
  recovery_action: "CONTINUE_SAME_EXECUTION", revision_state: "CURRENT", cursor: "classification",
  summary: { DONE: 2, REUSE_READY: 1, BUILD: 1 }, rebuild_steps: ["canonical_design"],
  steps: [{ step_id: "intake", decision: "DONE" }, { step_id: "duplicate_check", decision: "DONE" },
    { step_id: "classification", decision: "REUSE_READY", judge_required: true, source_execution_id: "EXEC-Z" },
    { step_id: "canonical_design", decision: "BUILD", reasons: ["DIRTY_INPUT:candidate_tree"] }] };

test("compact view keeps only pending steps and never carries source executions", () => {
  const v = recoveryView(plan, "EXEC-A");
  assert.equal(v.cursor, "classification");
  assert.deepEqual(v.pending_steps, [{ step_id: "classification", decision: "REUSE_READY" },
    { step_id: "canonical_design", decision: "BUILD", reasons: ["DIRTY_INPUT:candidate_tree"] }]);
  assert.equal(JSON.stringify(v).includes("EXEC-Z"), false);
  assert.equal(v.judge_required_for_every_build, true);
});

test("invalid or foreign plans are dropped", () => {
  assert.equal(recoveryView({ ...plan, execution_id: "EXEC-B" }, "EXEC-A"), null);
  assert.equal(recoveryView({ ...plan, steps: [{ step_id: "x", decision: "SKIP" }] }, "EXEC-A"), null);
  assert.equal(recoveryView({ ...plan, status: "NOT_FOUND" }, "EXEC-A"), null);
});

test("read never throws and stale revision points to the successor route", async () => {
  const calls = [];
  assert.equal(await readRecoveryView(async (n, a) => { calls.push([n, a]); throw new Error("x"); }, "EXEC-A"), null);
  assert.deepEqual(calls, [[RECOVERY_PLAN_RPC, { p_execution_id: "EXEC-A" }]]);
  const ok = await readRecoveryView(async () => ({ ...plan, recovery_action: "OPEN_SUCCESSOR_EXECUTION" }), "EXEC-A");
  assert.equal(ok.recovery_route, "LF_SKILL_OPEN_SUCCESSOR_EXECUTION");
  assert.equal(staleRevisionRecovery("EXEC-A").historical_step_approvals_transfer, false);
});
