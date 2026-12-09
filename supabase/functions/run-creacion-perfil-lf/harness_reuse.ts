/**
 * Adaptive Harness reuse (Lote 3 pilot) at the Creator Edge boundary. Pure functions, no I/O.
 * The database decides whether a reuse candidate exists (public.lf_harness_reuse_candidate_v1) and re-verifies every
 * claim before the write (trg_lf_harness_reuse_claim_guard_v1). This module only shapes what the agent sees and what is
 * submitted, so the agent never re-transports a verified artifact and the recorder's judge still runs on every step.
 */
export type ReuseClaim = { source_attempt_id: number; build_sha256: string; artifact_sha256: string };

const SHA64 = /^[0-9a-f]{64}$/;

/** Technical controls the harness already verified for a CANDIDATE; the judge keeps its cognitive rubric. */
export const VERIFIED_BY_HARNESS = [
  "BUILD_IDENTITY_EQUAL:worker_contract,upstream_artifacts,request,candidate_tree,source_revision,execution_mode,model_id",
  "PINNED_REVISION_VERIFIABLE",
  "DEPENDENCIES_LATEST_ATTEMPT_CLEAN",
  "SOURCE_ARTIFACT_INTEGRITY",
  "CLAIM_REVERIFIED_BEFORE_WRITE",
] as const;

function obj(value: unknown): Record<string, unknown> | null {
  return value && typeof value === "object" && !Array.isArray(value) ? value as Record<string, unknown> : null;
}

export function parseClaim(value: unknown): ReuseClaim | null {
  const c = obj(value);
  if (!c) return null;
  const id = c.source_attempt_id;
  if (typeof id !== "number" || !Number.isSafeInteger(id) || id <= 0) return null;
  if (typeof c.build_sha256 !== "string" || !SHA64.test(c.build_sha256)) return null;
  if (typeof c.artifact_sha256 !== "string" || !SHA64.test(c.artifact_sha256)) return null;
  return { source_attempt_id: id, build_sha256: c.build_sha256, artifact_sha256: c.artifact_sha256 };
}

/** What the snapshot shows for next_step. Never includes the artifact itself. */
export function publicReuseView(candidate: unknown): Record<string, unknown> {
  const c = obj(candidate);
  if (!c || typeof c.status !== "string") return { status: "UNAVAILABLE", in_pilot_scope: false };
  if (c.status !== "CANDIDATE") {
    const reason = typeof c.reason === "string" ? c.reason : "UNKNOWN";
    return { status: "NO_CANDIDATE", reason, in_pilot_scope: reason !== "NOT_IN_PILOT_SCOPE" };
  }
  const claim = parseClaim(c.claim);
  if (!claim || c.judge_required !== true) return { status: "UNAVAILABLE", in_pilot_scope: true };
  return {
    status: "CANDIDATE",
    in_pilot_scope: true,
    judge_required: true,
    claim,
    source_execution_id: typeof c.source_execution_id === "string" ? c.source_execution_id : null,
    artifact_bytes: new TextEncoder().encode(JSON.stringify(c.evidence_payload ?? null)).length,
    verified_by_harness: [...VERIFIED_BY_HARNESS],
    submit_with: { harness_reuse_claim: claim },
  };
}

/** Evidence for a reuse submission: exactly the candidate artifact plus its claim; the caller adds nothing else. */
export function buildReuseEvidence(candidate: unknown, claimValue: unknown):
  { ok: true; evidence: Record<string, unknown> } | { ok: false; code: string } {
  const claim = parseClaim(claimValue);
  if (!claim) return { ok: false, code: "HARNESS_REUSE_CLAIM_INPUT_INVALID" };
  const c = obj(candidate);
  if (!c || c.status !== "CANDIDATE") return { ok: false, code: "HARNESS_REUSE_CANDIDATE_NOT_CURRENT" };
  const current = parseClaim(c.claim), artifact = obj(c.evidence_payload);
  if (!current || !artifact || c.judge_required !== true) return { ok: false, code: "HARNESS_REUSE_CANDIDATE_NOT_CURRENT" };
  if (current.source_attempt_id !== claim.source_attempt_id || current.build_sha256 !== claim.build_sha256
    || current.artifact_sha256 !== claim.artifact_sha256) return { ok: false, code: "HARNESS_REUSE_CLAIM_NOT_CURRENT" };
  return { ok: true, evidence: { ...artifact, harness_reuse: current } };
}

/**
 * Transport telemetry for pilot-scope steps. Agent-reported fields (tokens, model calls, worker/judge ms) are kept as
 * given; the Edge adds what it observes itself. A reused step made no model call to produce its artifact.
 */
export function withTransportTelemetry(evidence: Record<string, unknown>, agentTelemetry: unknown,
  observed: { request_body_bytes: number; edge_ms: number; edge_reads: number; reused: boolean }): Record<string, unknown> {
  const given = obj(agentTelemetry) ?? obj(evidence.harness_telemetry) ?? {};
  const kept: Record<string, unknown> = {};
  for (const k of ["tokens_in", "tokens_out", "model_calls", "worker_ms", "judge_ms"]) {
    const v = given[k];
    if (typeof v === "number" && Number.isSafeInteger(v) && v >= 0) kept[k] = v;
  }
  const agentReported = Object.keys(kept).length > 0;
  if (observed.reused) { kept.model_calls ??= 0; kept.tokens_out ??= 0; }
  return {
    ...evidence,
    harness_telemetry: {
      ...kept,
      request_body_bytes: observed.request_body_bytes,
      edge_ms: observed.edge_ms,
      edge_reads: observed.edge_reads,
      reused: observed.reused,
      telemetry_source: agentReported ? "AGENT_REPORTED_AND_EDGE_OBSERVED" : "EDGE_OBSERVED_ONLY",
    },
  };
}
