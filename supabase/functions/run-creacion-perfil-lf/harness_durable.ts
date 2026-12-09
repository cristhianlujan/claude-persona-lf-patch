/**
 * Adaptive Harness, capability 4 (durable execution) at the Creator Edge boundary. Shared by run-creacion-perfil-lf
 * and the native continuation (lf-profiles-governance-caller-v1). The database owns the lease/fence
 * (fn_lf_operation_acquire_lease_v1), admission, the no-progress stop and the single-writer guard; this module only
 * acquires the existing lease for one request, routes Creator step writes through the leased recorder and always
 * releases. A lease that cannot be released simply expires (TTL), and a later request takes over with a new fence.
 */
export type HarnessRpc = (name: string, args: Record<string, unknown>) => Promise<unknown>;
export type CreatorLease = { owner: string; fence: number };

export const CREATOR_LEASE_TTL_SECONDS = 300;
export const LEASED_RECORDER_RPC = "lf_creator_record_step_leased_v1";

function obj(value: unknown): Record<string, unknown> | null {
  return value && typeof value === "object" && !Array.isArray(value) ? value as Record<string, unknown> : null;
}

/** Owner label: who holds the lease, for diagnosis only; the fence is what the database checks. */
export function creatorLeaseOwner(kind: "run-creacion-perfil-lf" | "native-continuation", requestId: string): string {
  const id = String(requestId).replace(/[^A-Za-z0-9_.:-]/g, "").slice(0, 120) || "unknown";
  return `edge:${kind}:${id}`;
}

export async function acquireCreatorLease(rpc: HarnessRpc, executionId: string, owner: string):
  Promise<{ ok: true; lease: CreatorLease } | { ok: false; code: string; holder: string | null }> {
  let r: Record<string, unknown> | null;
  try {
    r = obj(await rpc("fn_lf_operation_acquire_lease_v1", { p_execution_id: executionId, p_lease_owner: owner,
      p_ttl_seconds: CREATOR_LEASE_TTL_SECONDS, p_actor_execution_id: executionId }));
  } catch { return { ok: false, code: "CREATOR_EXECUTION_LEASE_UNAVAILABLE", holder: null }; }
  if (r?.result === "LEASE_ACQUIRED" && r.execution_id === executionId && r.lease_owner === owner
    && typeof r.lease_fence === "number" && Number.isSafeInteger(r.lease_fence)) {
    return { ok: true, lease: { owner, fence: r.lease_fence } };
  }
  return { ok: false, code: r?.code === "LEASE_HELD" ? "CREATOR_EXECUTION_LEASE_HELD" : "CREATOR_EXECUTION_LEASE_UNAVAILABLE",
    holder: typeof r?.lease_owner === "string" ? r.lease_owner : null };
}

/** Never throws: a failed release leaves the lease to expire. */
export async function releaseCreatorLease(rpc: HarnessRpc, executionId: string, lease: CreatorLease): Promise<boolean> {
  try {
    const r = obj(await rpc("fn_lf_operation_release_lease_v1", { p_execution_id: executionId, p_lease_owner: lease.owner,
      p_lease_fence: lease.fence, p_actor_execution_id: executionId }));
    return r?.result === "LEASE_RELEASED";
  } catch { return false; }
}

export function leasedRecorderArgs(executionId: string, stepId: string, evidenceRef: string, evidence: unknown,
  actorExecutionId: string, lease: CreatorLease): Record<string, unknown> {
  return { p_execution_id: executionId, p_step_id: stepId, p_evidence_ref: evidenceRef, p_evidence_payload: evidence,
    p_actor_execution_id: actorExecutionId, p_lease_owner: lease.owner, p_lease_fence: lease.fence };
}

/** What the caller returns about the harness: the stop code and its resolution, and the projected execution state. */
export function durableView(result: unknown): Record<string, unknown> {
  const r = obj(result);
  const out: Record<string, unknown> = {};
  if (obj(r?.harness_durable)) out.harness_durable = r!.harness_durable;
  if (obj(r?.execution_state)) out.execution_state = r!.execution_state;
  return out;
}
