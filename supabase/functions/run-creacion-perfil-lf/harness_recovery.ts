/**
 * Adaptive Harness, capability 5 (automatic recovery) at the Creator Edge boundary. The database computes the plan
 * (lf_harness_recovery_plan_v1, read-only): which steps are done, which prior build will be offered again (always
 * re-judged) and which must be rebuilt and why. This module only reads it and returns a compact view to the owning
 * agent so it resumes at the right step and rebuilds only dirty nodes. A plan that cannot be read never blocks the
 * continuation: the view is simply absent. Every pending step comes with the exact request of the existing lane, so
 * recovery is executed by the owning agent through the existing continuity, not coordinated by hand.
 */
export type HarnessRpc = (name: string, args: Record<string, unknown>) => Promise<unknown>;

export const RECOVERY_PLAN_RPC = "lf_harness_recovery_plan_v1";
export const SUCCESSOR_ROUTE = "LF_SKILL_OPEN_SUCCESSOR_EXECUTION";

function obj(value: unknown): Record<string, unknown> | null {
  return value && typeof value === "object" && !Array.isArray(value) ? value as Record<string, unknown> : null;
}

const DECISIONS = new Set(["DONE", "REUSE_READY", "REUSE_EXPECTED", "BUILD", "RERUN_ALWAYS", "RESUME_PENDING"]);

export const CREATOR_BATCH_ACTION = "profile_native_creator_step_batch_v1";

export const CREATOR_BATCH_REQUEST_SCHEMA = "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1";
export const SKILL_INVOKE_REQUEST_SCHEMA = "LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1";
export const GOVERNED_ISSUE_LABEL = "lf-profile-resume-governed";

/**
 * How the cursor step is executed with the existing continuation (no new route): the exact batch request for the
 * existing Issue/OIDC/Edge lane, prefilled. A ready reuse carries harness_reuse_claim and only this execution's own
 * judge evidence is added; anything else is built (or rerun) and submitted as evidence. The continuation re-verifies
 * the claim and the recorder's judge decides in both cases.
 */
function executeHint(executionId: string, stepId: string, decision: string, claim: Record<string, unknown> | null): Record<string, unknown> {
  // An authenticated recovery hint is not write authority. Preserve the existing separate effect gate.
  if (stepId === "github_write") return { action: "github_write_SEPARATE_GOVERNED_GATE",
    mode: "SEPARATE_GOVERNED_GATE", step_id: stepId, judge_evidence_required: true, effect_authority: false };
  const reuse = decision === "REUSE_READY" && claim && Number.isSafeInteger(claim.source_attempt_id)
    && typeof claim.build_sha256 === "string" && typeof claim.artifact_sha256 === "string";
  const payload: Record<string, unknown> = reuse
    ? { harness_reuse_claim: { source_attempt_id: claim!.source_attempt_id, build_sha256: claim!.build_sha256, artifact_sha256: claim!.artifact_sha256 } }
    : {};
  return { action: CREATOR_BATCH_ACTION, mode: reuse ? "SUBMIT_REUSE_CLAIM" : decision === "RERUN_ALWAYS" ? "RERUN_AND_SUBMIT" : "BUILD_AND_SUBMIT",
    step_id: stepId, judge_evidence_required: true,
    ...(reuse ? { harness_reuse_claim: payload.harness_reuse_claim } : {}),
    request: { schema_version: CREATOR_BATCH_REQUEST_SCHEMA, execution_id: executionId,
      steps: [{ step_id: stepId, evidence_ref: null, evidence_payload: payload }] },
    request_label: GOVERNED_ISSUE_LABEL,
    fill: reuse ? ["steps[0].evidence_ref", "steps[0].evidence_payload: judge evidence of this execution"]
      : ["steps[0].evidence_ref", "steps[0].evidence_payload: built evidence and judge evidence of this execution"] };
}

// The common projection is intentionally transport-neutral. The already
// authorized operation's adapter may attach its existing request, but the
// plan itself never selects an operation, dispatcher, or effect route.
type RecoveryAdapter = {
  execute: (executionId: string, stepId: string, decision: string, claim: Record<string, unknown> | null) => Record<string, unknown>;
  successorRoute?: string;
};

/** Compact, closed view of LF_HARNESS_RECOVERY_PLAN_V1; null when invalid. */
export function recoveryView(raw: unknown, executionId: string, adapter?: RecoveryAdapter): Record<string, unknown> | null {
  const p = obj(raw);
  if (!p || p.schema_version !== "LF_HARNESS_RECOVERY_PLAN_V1" || p.execution_id !== executionId || p.status !== "PLANNED"
    || !Array.isArray(p.steps)) return null;
  const pending: Array<Record<string, unknown>> = [];
  const seen = new Set<string>();
  for (const item of p.steps) {
    const s = obj(item);
    if (!s || typeof s.step_id !== "string" || !DECISIONS.has(String(s.decision)) || seen.has(s.step_id)) return null;
    seen.add(s.step_id);
    if (s.decision === "DONE") continue;
    const claim = obj(s.reuse_claim);
    const refs = Array.isArray(s.pinned_artifact_refs) ? s.pinned_artifact_refs.map(obj).filter((v): v is Record<string, unknown> =>
      !!v && typeof v.key === "string" && /^typed:[A-Za-z0-9_.:-]{1,194}$/.test(v.key) &&
      typeof v.sha256 === "string" && /^[0-9a-f]{64}$/.test(v.sha256) && Number.isSafeInteger(v.seq) && Number(v.seq) > 0)
      .map(v => ({ key: v.key, sha256: v.sha256, seq: v.seq })) : [];
    pending.push({ step_id: s.step_id, decision: s.decision,
      ...(Array.isArray(s.reasons) ? { reasons: s.reasons.filter((r) => typeof r === "string") } : {}),
      ...(s.step_id === p.cursor && refs.length ? { pinned_artifact_refs: refs } : {}),
      ...(s.step_id === p.cursor && adapter ? { execute: adapter.execute(executionId, s.step_id, String(s.decision), claim) } : {}) });
  }
  if (p.recovery_action === "CONTINUE_SAME_EXECUTION" &&
      ((pending.length > 0 && pending[0].step_id !== p.cursor) || (!pending.length && p.cursor != null))) return null;
  const failure=obj(p.failure_guidance);
  const allowedActions=new Set(["READ_REGISTERED_PATTERN_AND_VALIDATE_APPLICABILITY","ANALYZE_ORIGINAL_FAILURE","RECOVER_ORIGINAL_FAILURE_EVIDENCE","RECONCILE_ATTEMPT_IDENTITY"]);
  const guidance=failure?.schema_version==="LF_HARNESS_FAILURE_GUIDANCE_V1"&&failure.execution_id===executionId
    &&failure.step_id===p.cursor&&Number.isSafeInteger(failure.attempt_id)&&Number(failure.attempt_id)>0
    &&failure.effect_authority===false&&failure.repair_authorized===false&&failure.new_block===false
    &&failure.learning_write_executed===false&&failure.judge_required===true&&allowedActions.has(String(failure.next_action))
    ? {schema_version:failure.schema_version,step_id:failure.step_id,step_contract_sha256:failure.step_contract_sha256,
      attempt_id:failure.attempt_id,attempt_ref:failure.attempt_ref,state:failure.state,next_action:failure.next_action,
      evidence_ref:failure.evidence_ref,reported_codes:failure.reported_codes,registered_patterns:failure.registered_patterns,
      learning_route:failure.learning_route,judge_required:true,effect_authority:false,repair_authorized:false,new_block:false,learning_write_executed:false}
    : null;
  return {
    ...(guidance?{failure_guidance:guidance}:{}),
    schema_version: "LF_HARNESS_RECOVERY_VIEW_V1",
    recovery_action: typeof p.recovery_action === "string" ? p.recovery_action : null,
    ...(p.recovery_action === "OPEN_SUCCESSOR_EXECUTION" && adapter?.successorRoute ? { recovery_route: adapter.successorRoute } : {}),
    revision_state: typeof p.revision_state === "string" ? p.revision_state : null,
    cursor: typeof p.cursor === "string" ? p.cursor : null,
    summary: obj(p.summary) ?? {},
    rebuild_steps: Array.isArray(p.rebuild_steps) ? p.rebuild_steps.filter((s) => typeof s === "string") : [],
    pending_steps: pending,
    judge_required_for_every_build: true,
    approvals_transferred: false,
  };
}

/** Existing Creator route adapter: operation-specific transport and write boundary.
 * The caller has already verified the Creator execution before selecting it.
 * Legacy plans omitted operation_code; a declared incompatible code is refused.
 */
export function creatorRecoveryView(raw: unknown, executionId: string): Record<string, unknown> | null {
  const p = obj(raw);
  if (!p || (p.operation_code !== undefined && p.operation_code !== "CREACION_PERFIL_LF")) return null;
  return recoveryView(raw, executionId, { execute: executeHint, successorRoute: SUCCESSOR_ROUTE });
}

/** Read the existing canonical plan once. Never throws. Default is neutral. */
export async function readRecoveryView(rpc: HarnessRpc, executionId: string,
  projection: (raw: unknown, id: string) => Record<string, unknown> | null = recoveryView): Promise<Record<string, unknown> | null> {
  try { return projection(await rpc(RECOVERY_PLAN_RPC, { p_execution_id: executionId }), executionId); }
  catch { return null; }
}

/**
 * A stale pinned revision is recovered by the existing successor route, prefilled as the exact Issue request of the
 * existing skill invocation lane (parent profile execution, predecessor, candidate). Nothing is transferred: the
 * successor starts its own steps and judges. When the predecessor does not carry the data, the request is absent and
 * the missing fields are named instead of guessed.
 */
export function staleRevisionRecovery(child: { execution_id: string; manifest?: unknown }): Record<string, unknown> {
  const m = obj(child.manifest) ?? {};
  const c = obj(m.successor_candidate);
  // The skill lane is invoked from the parent profile execution; any other parent (e.g. a Train) is not a valid caller.
  const parent = typeof m.parent_execution_id === "string" && /^EXEC-PROFILE-GATE2-[A-Za-z0-9]{8,64}$/.test(m.parent_execution_id) ? m.parent_execution_id : null;
  const candidate = c && typeof c.branch === "string" && typeof c.commit_sha === "string" && typeof c.tree === "string"
    ? { branch: c.branch, commit_sha: c.commit_sha, tree: c.tree } : null;
  const missing = [...(parent ? [] : ["manifest.parent_execution_id (EXEC-PROFILE-GATE2-…)"]), ...(candidate ? [] : ["manifest.successor_candidate{branch,commit_sha,tree}"])];
  return { schema_version: "LF_HARNESS_RECOVERY_VIEW_V1", recovery_action: "OPEN_SUCCESSOR_EXECUTION",
    recovery_route: SUCCESSOR_ROUTE, predecessor_execution_id: child.execution_id, revision_state: "STALE",
    successor_request: missing.length ? null : { schema_version: SKILL_INVOKE_REQUEST_SCHEMA, execution_id: parent,
      skill_code: SUCCESSOR_ROUTE, input: { predecessor_execution_id: child.execution_id, candidate,
        reason: "HARNESS_RECOVERY_PINNED_REVISION_STALE" } },
    ...(missing.length ? { successor_request_missing: missing } : { request_label: GOVERNED_ISSUE_LABEL }),
    historical_step_approvals_transfer: false, approvals_transferred: false };
}
