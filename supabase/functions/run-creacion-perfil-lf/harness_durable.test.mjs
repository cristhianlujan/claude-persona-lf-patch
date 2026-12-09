import test from "node:test";
import assert from "node:assert/strict";
import { acquireCreatorLease, releaseCreatorLease, leasedRecorderArgs, creatorLeaseOwner, durableView, CREATOR_LEASE_TTL_SECONDS } from "./harness_durable.ts";

test("lease is acquired with the existing function and bound to the request owner", async () => {
  const calls = [];
  const rpc = async (name, args) => { calls.push([name, args]); return { result: "LEASE_ACQUIRED", execution_id: "EXEC-1", lease_owner: args.p_lease_owner, lease_fence: 4 }; };
  const owner = creatorLeaseOwner("native-continuation", "run/123?x");
  assert.equal(owner, "edge:native-continuation:run123x");
  const got = await acquireCreatorLease(rpc, "EXEC-1", owner);
  assert.deepEqual(got, { ok: true, lease: { owner, fence: 4 } });
  assert.equal(calls[0][0], "fn_lf_operation_acquire_lease_v1");
  assert.equal(calls[0][1].p_ttl_seconds, CREATOR_LEASE_TTL_SECONDS);
});

test("a held, malformed or failed lease never yields a lease", async () => {
  const held = await acquireCreatorLease(async () => ({ result: "BLOCKED", code: "LEASE_HELD", lease_owner: "edge:other:1" }), "EXEC-1", "edge:x:1");
  assert.deepEqual(held, { ok: false, code: "CREATOR_EXECUTION_LEASE_HELD", holder: "edge:other:1" });
  const wrongOwner = await acquireCreatorLease(async () => ({ result: "LEASE_ACQUIRED", execution_id: "EXEC-1", lease_owner: "edge:other:1", lease_fence: 2 }), "EXEC-1", "edge:x:1");
  assert.equal(wrongOwner.ok, false);
  const down = await acquireCreatorLease(async () => { throw new Error("503"); }, "EXEC-1", "edge:x:1");
  assert.deepEqual(down, { ok: false, code: "CREATOR_EXECUTION_LEASE_UNAVAILABLE", holder: null });
});

test("release never throws and leased recorder args carry owner and fence", async () => {
  assert.equal(await releaseCreatorLease(async () => { throw new Error("x"); }, "EXEC-1", { owner: "o", fence: 1 }), false);
  assert.equal(await releaseCreatorLease(async () => ({ result: "LEASE_RELEASED" }), "EXEC-1", { owner: "o", fence: 1 }), true);
  assert.deepEqual(leasedRecorderArgs("EXEC-1", "intake", "ref", { a: 1 }, "EXEC-1", { owner: "o", fence: 3 }),
    { p_execution_id: "EXEC-1", p_step_id: "intake", p_evidence_ref: "ref", p_evidence_payload: { a: 1 }, p_actor_execution_id: "EXEC-1", p_lease_owner: "o", p_lease_fence: 3 });
  assert.deepEqual(durableView({ outcome: "BLOCKED", harness_durable: { code: "x" }, execution_state: { state: "READY" }, other: 1 }),
    { harness_durable: { code: "x" }, execution_state: { state: "READY" } });
  assert.deepEqual(durableView(null), {});
});
