/**
 * Adaptive Harness, capability 5 (automatic recovery) at the Creator Edge boundary. The database computes the plan
 * (lf_harness_recovery_plan_v1, read-only): which steps are done, which prior build will be offered again (always
 * re-judged) and which must be rebuilt and why. This module only reads it and returns a compact view to the owning
 * agent so it resumes at the right step and rebuilds only dirty nodes. A plan that cannot be read never blocks the
 * continuation: the view is simply absent. A stale pinned revision is recovered by the existing successor route.
 */
export type HarnessRpc = (name: string, args: Record<string, unknown>) => Promise<unknown>;

export const RECOVERY_PLAN_RPC = "lf_harness_recovery_plan_v1";
export const SUCCESSOR_ROUTE = "LF_SKILL_OPEN_SUCCESSOR_EXECUTION";

function obj(value: unknown): Record<string, unknown> | null {
  return value && typeof value === "object" && !Array.isArray(value) ? value as Record<string, unknown> : null;
}

const DECISIONS = new Set(["DONE", "REUSE_READY", "REUSE_EXPECTED", "BUILD", "RERUN_ALWAYS"]);

export const CREATOR_BATCH_ACTION = "profile_native_creator_step_batch_v1";

/**
 * How the cursor step is executed with the existing continuation (no new route): a ready reuse is submitted as
 * harness_reuse_claim plus this execution's own judge evidence; anything else is built (or rerun) and submitted as
 * evidence. The continuation re-verifies the claim and the recorder's judge decides in both cases.
 */
function executeHint(stepId: string, decision: string, claim: Record<string, unknown> | null): Record<string, unknown> {
  if (decision === "REUSE_READY" && claim && Number.isSafeInteger(claim.source_attempt_id)
    && typeof claim.build_sha256 === "string" && typeof claim.artifact_sha256 === "string") {
    return { action: CREATOR_BATCH_ACTION, mode: "SUBMIT_REUSE_CLAIM", step_id: stepId,
      harness_reuse_claim: { source_attempt_id: claim.source_attempt_id, build_sha256: claim.build_sha256, artifact_sha256: claim.artifact_sha256 },
      judge_evidence_required: true };
  }
  return { action: CREATOR_BATCH_ACTION, mode: decision === "RERUN_ALWAYS" ? "RERUN_AND_SUBMIT" : "BUILD_AND_SUBMIT", step_id: stepId,
    judge_evidence_required: true };
}

/** Compact, closed view of LF_HARNESS_RECOVERY_PLAN_V1; null when the payload is not a valid plan. */
export function recoveryView(raw: unknown, executionId: string): Record<string, unknown> | null {
  const p = obj(raw);
  if (!p || p.schema_version !== "LF_HARNESS_RECOVERY_PLAN_V1" || p.execution_id !== executionId || p.status !== "PLANNED"
    || !Array.isArray(p.steps)) return null;
  const pending: Array<Record<string, unknown>> = [];
  for (const item of p.steps) {
    const s = obj(item);
    if (!s || typeof s.step_id !== "string" || !DECISIONS.has(String(s.decision))) return null;
    if (s.decision === "DONE") continue;
    const claim = obj(s.reuse_claim);
    pending.push({ step_id: s.step_id, decision: s.decision,
      ...(Array.isArray(s.reasons) ? { reasons: s.reasons.filter((r) => typeof r === "string") } : {}),
      ...(s.step_id === p.cursor ? { execute: executeHint(s.step_id, String(s.decision), claim) } : {}) });
  }
  return {
    schema_version: "LF_HARNESS_RECOVERY_VIEW_V1",
    recovery_action: typeof p.recovery_action === "string" ? p.recovery_action : null,
    ...(p.recovery_action === "OPEN_SUCCESSOR_EXECUTION" ? { recovery_route: SUCCESSOR_ROUTE } : {}),
    revision_state: typeof p.revision_state === "string" ? p.revision_state : null,
    cursor: typeof p.cursor === "string" ? p.cursor : null,
    summary: obj(p.summary) ?? {},
    rebuild_steps: Array.isArray(p.rebuild_steps) ? p.rebuild_steps.filter((s) => typeof s === "string") : [],
    pending_steps: pending,
    judge_required_for_every_build: true,
    approvals_transferred: false,
  };
}

/** Never throws. */
export async function readRecoveryView(rpc: HarnessRpc, executionId: string): Promise<Record<string, unknown> | null> {
  try { return recoveryView(await rpc(RECOVERY_PLAN_RPC, { p_execution_id: executionId }), executionId); }
  catch { return null; }
}

/** Structured guidance for a stale pinned revision: the successor route recovers it; nothing is transferred. */
export function staleRevisionRecovery(executionId: string): Record<string, unknown> {
  return { schema_version: "LF_HARNESS_RECOVERY_VIEW_V1", recovery_action: "OPEN_SUCCESSOR_EXECUTION",
    recovery_route: SUCCESSOR_ROUTE, predecessor_execution_id: executionId, revision_state: "STALE",
    historical_step_approvals_transfer: false, approvals_transferred: false };
}
