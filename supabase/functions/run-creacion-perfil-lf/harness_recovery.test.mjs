import test from "node:test";
import assert from "node:assert/strict";
import { recoveryView, creatorRecoveryView, readRecoveryView, staleRevisionRecovery, RECOVERY_PLAN_RPC } from "./harness_recovery.ts";

const plan = { schema_version: "LF_HARNESS_RECOVERY_PLAN_V1", execution_id: "EXEC-A", status: "PLANNED",
  recovery_action: "CONTINUE_SAME_EXECUTION", revision_state: "CURRENT", cursor: "classification",
  summary: { DONE: 2, REUSE_READY: 1, BUILD: 1 }, rebuild_steps: ["canonical_design"],
  steps: [{ step_id: "intake", decision: "DONE" }, { step_id: "duplicate_check", decision: "DONE" },
    { step_id: "classification", decision: "REUSE_READY", judge_required: true, source_execution_id: "EXEC-Z",
      reuse_claim: { source_attempt_id: 7, build_sha256: "b".repeat(64), artifact_sha256: "c".repeat(64) } },
    { step_id: "canonical_design", decision: "BUILD", reasons: ["DIRTY_INPUT:candidate_tree"] }] };

test("compact view keeps only pending steps and never carries source executions", () => {
  const v = creatorRecoveryView(plan, "EXEC-A");
  assert.equal(v.cursor, "classification");
  assert.deepEqual(v.pending_steps, [{ step_id: "classification", decision: "REUSE_READY",
    execute: { action: "profile_native_creator_step_batch_v1", mode: "SUBMIT_REUSE_CLAIM", step_id: "classification", judge_evidence_required: true,
      harness_reuse_claim: { source_attempt_id: 7, build_sha256: "b".repeat(64), artifact_sha256: "c".repeat(64) },
      request: { schema_version: "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1", execution_id: "EXEC-A",
        steps: [{ step_id: "classification", evidence_ref: null,
          evidence_payload: { harness_reuse_claim: { source_attempt_id: 7, build_sha256: "b".repeat(64), artifact_sha256: "c".repeat(64) } } }] },
      request_label: "lf-profile-resume-governed",
      fill: ["steps[0].evidence_ref", "steps[0].evidence_payload: judge evidence of this execution"] } },
    { step_id: "canonical_design", decision: "BUILD", reasons: ["DIRTY_INPUT:candidate_tree"] }]);
  assert.equal(JSON.stringify(v).includes("EXEC-Z"), false);
  assert.equal(v.judge_required_for_every_build, true);
});

test("invalid or foreign plans are dropped", () => {
  assert.equal(creatorRecoveryView({ ...plan, execution_id: "EXEC-B" }, "EXEC-A"), null);
  assert.equal(creatorRecoveryView({ ...plan, steps: [{ step_id: "x", decision: "SKIP" }] }, "EXEC-A"), null);
  assert.equal(creatorRecoveryView({ ...plan, status: "NOT_FOUND" }, "EXEC-A"), null);
});

test("read never throws and stale revision points to the successor route", async () => {
  const calls = [];
  assert.equal(await readRecoveryView(async (n, a) => { calls.push([n, a]); throw new Error("x"); }, "EXEC-A"), null);
  assert.deepEqual(calls, [[RECOVERY_PLAN_RPC, { p_execution_id: "EXEC-A" }]]);
  const ok = await readRecoveryView(async () => ({ ...plan, recovery_action: "OPEN_SUCCESSOR_EXECUTION" }), "EXEC-A", creatorRecoveryView);
  assert.equal(ok.recovery_route, "LF_SKILL_OPEN_SUCCESSOR_EXECUTION");
  const none = staleRevisionRecovery({ execution_id: "EXEC-A" });
  assert.equal(none.historical_step_approvals_transfer, false); assert.equal(none.successor_request, null);
  assert.deepEqual(none.successor_request_missing, ["manifest.parent_execution_id (EXEC-PROFILE-GATE2-…)", "manifest.successor_candidate{branch,commit_sha,tree}"]);
});

test("a stale revision comes with the exact successor request of the existing skill lane", () => {
  const cand = { branch: "lf/candidate/x", commit_sha: "a".repeat(40), tree: "b".repeat(40) };
  const r = staleRevisionRecovery({ execution_id: "EXEC-A", manifest: { parent_execution_id: "EXEC-PROFILE-GATE2-ABCDEF12", successor_candidate: { ...cand, extra: 1 } } });
  assert.deepEqual(r.successor_request, { schema_version: "LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1", execution_id: "EXEC-PROFILE-GATE2-ABCDEF12",
    skill_code: "LF_SKILL_OPEN_SUCCESSOR_EXECUTION", input: { predecessor_execution_id: "EXEC-A", candidate: cand, reason: "HARNESS_RECOVERY_PINNED_REVISION_STALE" } });
  assert.equal(r.request_label, "lf-profile-resume-governed"); assert.equal(r.approvals_transferred, false);
  const train = staleRevisionRecovery({ execution_id: "EXEC-A", manifest: { parent_execution_id: "EXEC-DB-TRAIN-PR1-2-R3", successor_candidate: cand } });
  assert.equal(train.successor_request, null);
});

test("generic canonical recovery retains RESUME_PENDING and cursor artifact references only", () => {
  const ref = {key:"typed:design",sha256:"a".repeat(64),seq:1,private_content:"DO_NOT_EXPORT"};
  const p = {...plan, cursor:"classification", steps:[
    {step_id:"intake",decision:"DONE"},
    {step_id:"classification",decision:"RESUME_PENDING",pinned_artifact_refs:[ref,{key:"wrong",sha256:"bad",seq:1}]},
    {step_id:"github_write",decision:"RESUME_PENDING",pinned_artifact_refs:[ref]}]};
  const v = creatorRecoveryView(p,"EXEC-A");
  assert.equal(v.cursor,"classification");
  assert.equal(v.pending_steps[0].execute.mode,"BUILD_AND_SUBMIT");
  assert.deepEqual(v.pending_steps[0].pinned_artifact_refs,[{key:ref.key,sha256:ref.sha256,seq:1}]);
  assert.equal(v.pending_steps[1].pinned_artifact_refs,undefined);
  assert.equal(JSON.stringify(v).includes("DO_NOT_EXPORT"),false);
  assert.equal(creatorRecoveryView({...p,cursor:"github_write"},"EXEC-A"),null);
  assert.equal(creatorRecoveryView({...p,steps:[...p.steps,p.steps[1]]},"EXEC-A"),null);
  const gate = creatorRecoveryView({...p,cursor:"github_write",steps:[{step_id:"github_write",decision:"RESUME_PENDING"}]},"EXEC-A");
  assert.equal(gate.pending_steps[0].execute.mode,"SEPARATE_GOVERNED_GATE");
  assert.equal(gate.pending_steps[0].execute.request,undefined);
  assert.equal(gate.pending_steps[0].execute.effect_authority,false);
});

test("new operation and new step use the same neutral projection, without a Creator route", async () => {
  const generic = {...plan, operation_code:"OPERATION_NOT_SEEN_BEFORE", cursor:"new_business_step",
    steps:[{step_id:"old_step",decision:"DONE"},{step_id:"new_business_step",decision:"RESUME_PENDING",
      reasons:["EXECUTION_CONTRACT_REQUIRED_FOR_NEXT_ACTION"]}]};
  const v = await readRecoveryView(async () => generic, "EXEC-A");
  assert.equal(v.cursor, "new_business_step");
  assert.deepEqual(v.pending_steps,[{step_id:"new_business_step",decision:"RESUME_PENDING",
    reasons:["EXECUTION_CONTRACT_REQUIRED_FOR_NEXT_ACTION"]}]);
  assert.equal(v.approvals_transferred,false);
  assert.equal(creatorRecoveryView(generic,"EXEC-A"),null);
  const successor = recoveryView({...generic,recovery_action:"OPEN_SUCCESSOR_EXECUTION"},"EXEC-A");
  assert.equal(successor.recovery_route,undefined);
  const sameAdapter = creatorRecoveryView({...generic,operation_code:"CREACION_PERFIL_LF"},"EXEC-A");
  assert.equal(sameAdapter.pending_steps[0].execute.request.steps[0].step_id,"new_business_step");
  assert.equal(sameAdapter.pending_steps[0].execute.request.execution_id,"EXEC-A");
});

test("D07: canonical failure guidance is bound to current cursor and never grants repair",()=>{
 const failure={schema_version:"LF_HARNESS_FAILURE_GUIDANCE_V1",execution_id:"EXEC-A",step_id:"classification",step_contract_sha256:"a".repeat(64),
  attempt_id:17,attempt_ref:"supabase://private/lf_operation_step_attempts_v1/17",state:"CURRENT_FAILURE_OBSERVED",
  next_action:"READ_REGISTERED_PATTERN_AND_VALIDATE_APPLICABILITY",registered_patterns:[],judge_required:true,
  effect_authority:false,repair_authorized:false,new_block:false,learning_write_executed:false};
 const current=creatorRecoveryView({...plan,failure_guidance:failure},"EXEC-A");
 assert.equal(current.failure_guidance.next_action,failure.next_action);assert.equal(current.failure_guidance.repair_authorized,false);
 for(const altered of [{...failure,execution_id:"EXEC-B"},{...failure,step_id:"canonical_design"},{...failure,repair_authorized:true},
  {...failure,next_action:"EXECUTE_ARBITRARY_WRITE"}]){
  const v=creatorRecoveryView({...plan,failure_guidance:altered},"EXEC-A");
  assert.equal(v.failure_guidance,undefined);assert.equal(v.cursor,"classification");
 }
});
