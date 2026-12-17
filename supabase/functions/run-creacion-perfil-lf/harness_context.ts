/**
 * Adaptive Harness, capability 7 (adaptive context) at the Creator Edge boundary. The database owns the index, the
 * reads and the append-only read log (lf_harness_context_index_v1 / lf_harness_context_read_v1). This module validates
 * the request shape, calls them and passes back closed views. Suggested reads are hints, never a limit; reads are
 * restricted by the database to earlier clean builds of the same execution.
 */
export type HarnessRpc = (name: string, args: Record<string, unknown>) => Promise<unknown>;

export const CONTEXT_INDEX_RPC = "lf_harness_context_index_v1";
export const CONTEXT_READ_RPC = "lf_harness_context_read_v1";
const STEP_RE = /^[a-z][a-z0-9_]{0,95}$/;
const KEY_RE = /^[A-Za-z0-9_.-]{1,128}$/;

function obj(value: unknown): Record<string, unknown> | null {
  return value && typeof value === "object" && !Array.isArray(value) ? value as Record<string, unknown> : null;
}

export type ContextReadRequest = { for_step_id: string; source_step_ids: string[]; keys: string[] | null };

/** Request shape only; what may be read is decided by the database. */
export function parseContextRead(body: Record<string, unknown>): { ok: true; req: ContextReadRequest } | { ok: false; code: string } {
  const step = body.for_step_id, src = body.source_step_ids, keys = body.keys;
  if (typeof step !== "string" || !STEP_RE.test(step)) return { ok: false, code: "CONTEXT_FOR_STEP_INVALID" };
  if (!Array.isArray(src) || src.length === 0 || src.some((s) => typeof s !== "string" || !STEP_RE.test(s)) || new Set(src).size !== src.length)
    return { ok: false, code: "CONTEXT_SOURCE_STEPS_INVALID" };
  if (keys !== undefined && keys !== null && (!Array.isArray(keys) || keys.length === 0 || keys.some((k) => typeof k !== "string" || !KEY_RE.test(k))))
    return { ok: false, code: "CONTEXT_KEYS_INVALID" };
  return { ok: true, req: { for_step_id: step, source_step_ids: src as string[], keys: Array.isArray(keys) ? keys as string[] : null } };
}

/** Index view for one step; null when unreadable (never blocks the caller). */
export async function readContextIndex(rpc: HarnessRpc, executionId: string, forStepId: string): Promise<Record<string, unknown> | null> {
  if (!STEP_RE.test(forStepId)) return null;
  try {
    const r = obj(await rpc(CONTEXT_INDEX_RPC, { p_execution_id: executionId, p_for_step_id: forStepId }));
    return r?.schema_version === "LF_HARNESS_CONTEXT_INDEX_V1" && r.status === "OK" && r.execution_id === executionId
      && r.for_step_id === forStepId && Array.isArray(r.entries) ? r : null;
  } catch { return null; }
}

export async function readContext(rpc: HarnessRpc, executionId: string, req: ContextReadRequest): Promise<Record<string, unknown>> {
  const r = obj(await rpc(CONTEXT_READ_RPC, { p_execution_id: executionId, p_for_step_id: req.for_step_id,
    p_source_step_ids: req.source_step_ids, p_keys: req.keys }));
  if (r?.schema_version !== "LF_HARNESS_CONTEXT_READ_V1") return { status: "BLOCKED", code: "CONTEXT_READ_UNAVAILABLE" };
  return r;
}
