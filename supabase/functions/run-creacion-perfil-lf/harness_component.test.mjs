import test from "node:test";
import assert from "node:assert/strict";
import { consumeComponentReadback } from "./harness_component.ts";

// Shaped like the 005 receipts (CURRENT / PINNED) described by LF; values are kept, never recomputed.
const exec = "EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-005";
const j18 = "c9bee4a0fecc91185fb39398d2605a5be635bea19e8ef433f426691b3cd048f1";
const pin = "b94a8999ae1dd14bfc5016eadd60eccb6987ca6003c0569510d47466a278e3db";
const component = (activation) => ({
  key: { type: "EVALUATOR", code: "CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1" },
  identity: { state: "PRESENT", source: "lf_component_registry" }, contract: { state: "KNOWN", kind: "EXACT_SHA256", sha256: "1".repeat(64) },
  revision: { state: "KNOWN", kind: "COMPONENT_SHA256", sha256: j18 }, qualification: { state: "QUALIFIED", revision_sha256: j18, receipt_id: "fixture:qualification" },
  activation, evidence: { effective_judge: { state: "PRESENT", kind: "COMPONENT_SHA256", judge_sha: j18 } },
  dependencies: { coverage: "PARTIAL", truncated: false, items: [{ relation: "JUDGES", to: { step_id: "evals_depth" }, state: "PRESENT", source: "bindings" },
    { relation: "USES", to: { type: "OPERATION", code: "CREACION_PERFIL_LF" }, state: "UNDETERMINED", reason: "NOT_REGISTERED" }] } });
const current = { version: 1, mode: "CURRENT", components: [component({ state: "UNDETERMINED", reason: "ACTIVATION_EVIDENCE_MISSING" })],
  dependency_checks: [], comparisons: [] };
const pinned = { version: 1, mode: "PINNED", execution_id: exec, components: [component({ state: "UNDETERMINED", reason: "PIN_NOT_ATTESTED" })],
  dependency_checks: [], comparisons: [], pinned_revision: { state: "PRESENT", sha256: pin, source: "lf_creator_pinned_context_v1" },
  checkpoint: { state: "KNOWN", ledger_ref: "lf_operation_execution", execution_status: "IN_PROGRESS", seq: "0", effects: [], effects_truncated: false,
    last_observed_step: { step_id: "evals_depth", step_order: 17, status: "STEP_CLEAN_PASS", evidence_ref: "issue://5600" } } };

test("CURRENT keeps identities, revisions, effective judge, dependencies and the UNDETERMINED activation", () => {
  const c = consumeComponentReadback(current, exec);
  assert.equal(c.mode, "CURRENT");
  assert.deepEqual(c.components, current.components);
  assert.equal(c.planning[0].effective_judge_sha, j18); assert.equal(c.planning[0].revision_sha256, j18);
  assert.equal(c.planning[0].dependencies, "COMPLETE_PAGE"); assert.equal(c.planning[0].qualified, true);
  assert.deepEqual(c.undetermined.map((u) => u.reason), ["ACTIVATION_EVIDENCE_MISSING", "NOT_REGISTERED"]);
  assert.equal(c.pinned_revision, undefined); assert.equal(c.lf_values_recomputed, false);
});

test("PINNED backs reuse with the pinned revision; checkpoint 0 without payload resumes from the ledger cursor", () => {
  const p = consumeComponentReadback(pinned, exec);
  assert.deepEqual(p.pinned_revision, { ...pinned.pinned_revision, reuse_basis: "VERIFIED_REVISION" });
  assert.equal(p.checkpoint.seq, "0"); assert.equal(p.checkpoint.payload, "ABSENT"); assert.equal(p.checkpoint.resume_from, "LEDGER_CURSOR");
  assert.equal(p.checkpoint.payload_ref, undefined); assert.equal(p.checkpoint.last_observed_step.evidence_ref, "issue://5600");
  assert.equal(p.components[0].activation.reason, "PIN_NOT_ATTESTED"); assert.equal(p.state_invented, false);
  assert.equal(p.checkpoint.ledger_ref, "lf_operation_execution");
});

test("ABSENT or UNDETERMINED revision never backs reuse; foreign or malformed readbacks are ignored", () => {
  for (const state of ["ABSENT", "UNDETERMINED"]) {
    const r = consumeComponentReadback({ ...pinned, pinned_revision: { state, reason: "X" } }, exec);
    assert.equal(r.pinned_revision.reuse_basis, "UNVERIFIABLE_REVISION");
  }
  const u = consumeComponentReadback({ ...pinned, checkpoint: { state: "UNDETERMINED", reason: "NO_LEDGER" } }, exec);
  assert.deepEqual(u.checkpoint, { state: "UNDETERMINED", reason: "NO_LEDGER", payload: "ABSENT", resume_from: "LEDGER_CURSOR" });
  const more = consumeComponentReadback({ ...pinned, components: [{ ...pinned.components[0], dependencies: { coverage: "COMPLETE", truncated: true, items: [], next_cursor: "W10" } }] }, exec);
  assert.equal(more.planning[0].dependencies, "MORE_PAGES"); assert.equal(more.planning[0].dependencies_next_cursor, "W10");
  const ref = consumeComponentReadback({ ...pinned, checkpoint: { ...pinned.checkpoint, seq: "3", payload_ref: { execution_id: exec, seq: "3" } } }, exec);
  assert.equal(ref.checkpoint.resume_from, "CHECKPOINT_PAYLOAD");
  assert.equal(consumeComponentReadback({ ...pinned, execution_id: "EXEC-OTHER-0000000" }, exec), null);
  assert.equal(consumeComponentReadback({ version: 2 }, exec), null);
});

// Exact evaluator qualification is not a semantic accuracy measurement. The
// same readback must not count an old revision or missing receipt as qualified.
test("D09.1 exact evaluator qualification, no inferred accuracy or new review gate", () => {
  const good = consumeComponentReadback(current, exec).planning[0];
  assert.equal(good.qualified, true);
  assert.equal(good.evaluator_quality.semantic_false_pass_rate, null);
  assert.equal(good.evaluator_quality.semantic_false_fail_rate, null);
  assert.equal(good.evaluator_quality.next_action, "CONSUME_SPECIALIZED_JUDGE");
  assert.equal(good.evaluator_quality.new_block, false);
  for (const qualification of [
    { state: "QUALIFIED", revision_sha256: pin, receipt_id: "fixture:stale" },
    { state: "QUALIFIED", revision_sha256: j18 },
    { state: "REVOKED", revision_sha256: j18, receipt_id: "fixture:revoked" },
  ]) {
    const view = {...current, components: [{...current.components[0], qualification}]};
    const p = consumeComponentReadback(view, exec).planning[0];
    assert.equal(p.qualified, false);
    assert.equal(p.evaluator_quality.qualification_receipt_id, null);
    assert.equal(p.evaluator_quality.next_action, "RESOLVE_APPLICABLE_SPECIALIZED_JUDGE_QUALIFICATION");
    assert.equal(p.evaluator_quality.effect_authority, false);
  }
});
