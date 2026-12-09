/**
 * Adaptive Harness reuse (Lote 3 pilot) at the Creator Edge boundary. Pure functions, no I/O.
 * The database decides whether a reuse candidate exists (public.lf_harness_reuse_candidate_v1) and re-verifies every
 * claim before the write (trg_lf_harness_reuse_claim_guard_v1). This module only shapes what the agent sees and what is
 * submitted, so the agent never re-transports a verified artifact and the recorder's judge still runs on every step.
 * Only the build is reused: the judge's evidence for this execution must be supplied anew with every reuse.
 */
export type ReuseClaim = { source_attempt_id: number; build_sha256: string; artifact_sha256: string };

const SHA64 = /^[0-9a-f]{64}$/;
/** Judge evidence the Creator recorder reads; nothing else may accompany a reuse claim. */
export const JUDGE_EVIDENCE_KEYS = ["assertions_checked", "hard_fails_checked", "blocking_findings", "return_to_worker_reasons"] as const;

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
    judge_evidence_required: true,
    judge_evidence_keys: [...JUDGE_EVIDENCE_KEYS],
    submit_with: { harness_reuse_claim: claim, judge_evidence: { assertions_checked: "<this execution's judge assertions>" } },
  };
}

function stringArray(value: unknown): value is string[] {
  return Array.isArray(value) && value.every((v) => typeof v === "string" && v.trim() !== "");
}

/** Fresh judge evidence for this execution: only judge keys, assertions required. */
export function parseJudgeEvidence(value: unknown): Record<string, string[]> | null {
  const j = obj(value);
  if (!j || Object.keys(j).some((k) => !(JUDGE_EVIDENCE_KEYS as readonly string[]).includes(k))) return null;
  if (!stringArray(j.assertions_checked) || j.assertions_checked.length === 0) return null;
  const out: Record<string, string[]> = {};
  for (const k of JUDGE_EVIDENCE_KEYS) {
    if (j[k] === undefined) continue;
    if (!stringArray(j[k])) return null;
    out[k] = [...(j[k] as string[])];
  }
  return out;
}

/** Evidence for a reuse submission: the candidate build, its claim and this execution's own judge evidence. */
export function buildReuseEvidence(candidate: unknown, claimValue: unknown, judgeValue: unknown):
  { ok: true; evidence: Record<string, unknown> } | { ok: false; code: string } {
  const claim = parseClaim(claimValue);
  if (!claim) return { ok: false, code: "HARNESS_REUSE_CLAIM_INPUT_INVALID" };
  const judge = parseJudgeEvidence(judgeValue);
  if (!judge) return { ok: false, code: "HARNESS_REUSE_JUDGE_EVIDENCE_REQUIRED" };
  const c = obj(candidate);
  if (!c || c.status !== "CANDIDATE") return { ok: false, code: "HARNESS_REUSE_CANDIDATE_NOT_CURRENT" };
  const current = parseClaim(c.claim), artifact = obj(c.evidence_payload);
  if (!current || !artifact || c.judge_required !== true) return { ok: false, code: "HARNESS_REUSE_CANDIDATE_NOT_CURRENT" };
  if (current.source_attempt_id !== claim.source_attempt_id || current.build_sha256 !== claim.build_sha256
    || current.artifact_sha256 !== claim.artifact_sha256) return { ok: false, code: "HARNESS_REUSE_CLAIM_NOT_CURRENT" };
  for (const k of JUDGE_EVIDENCE_KEYS) if (k in artifact) return { ok: false, code: "HARNESS_REUSE_CANDIDATE_CARRIES_JUDGE_EVIDENCE" };
  return { ok: true, evidence: { ...artifact, harness_reuse: current, ...judge } };
}

/**
 * Telemetry for pilot-scope steps. Worker (build) and judge (evaluation) consumption are reported separately by the
 * agent and kept as given; the Edge adds what it observes itself. A reused build made no worker model call; the judge's
 * consumption is never inferred.
 */
function figures(value: unknown): Record<string, number> {
  const given = obj(value) ?? {};
  const kept: Record<string, number> = {};
  for (const k of ["tokens_in", "tokens_out", "model_calls", "ms"]) {
    const v = given[k];
    if (typeof v === "number" && Number.isSafeInteger(v) && v >= 0) kept[k] = v;
  }
  return kept;
}

export function withTransportTelemetry(evidence: Record<string, unknown>, agentTelemetry: unknown,
  observed: { request_body_bytes: number; edge_ms: number; edge_reads: number; reused: boolean }): Record<string, unknown> {
  const given = obj(agentTelemetry) ?? obj(evidence.harness_telemetry) ?? {};
  const worker = figures(given.worker), judge = figures(given.judge);
  const agentReported = Object.keys(worker).length + Object.keys(judge).length > 0;
  if (observed.reused) { worker.model_calls ??= 0; worker.tokens_out ??= 0; }
  return {
    ...evidence,
    harness_telemetry: {
      worker,
      judge,
      transport: { request_body_bytes: observed.request_body_bytes, edge_ms: observed.edge_ms, edge_reads: observed.edge_reads },
      reused: observed.reused,
      telemetry_source: agentReported ? "AGENT_REPORTED_AND_EDGE_OBSERVED" : "EDGE_OBSERVED_ONLY",
    },
  };
}
