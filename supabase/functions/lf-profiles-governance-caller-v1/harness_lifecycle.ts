// Authenticated transport for the Adaptive Harness lifecycle (Macrolote 3b).
// Reached only through the existing native-continuation Issue/OIDC/Edge route; every decision stays in Supabase.
// The OIDC run identity becomes the occurrence's authority reference and the request hash is computed here:
// the request body can never supply either. Only native owner lanes can claim; no effect authority is granted.
type Payload = Record<string, unknown>;
type Rpc = (name: string, args: Payload) => Promise<{ result?: Payload; error?: Response }>;
type Identity = { repository?: string; run_id?: string; workflow_sha?: string } | undefined;
type Respond = (body: Payload, status?: number) => Response;

export const HARNESS_LIFECYCLE_ACTION = "harness_lifecycle_v1";
const OPS = ["dispatch_status", "dispatch_claim", "owner_declare", "stage_context", "transition_decide"] as const;
const NATIVE_LANES = new Set(["GPT_NATIVE", "CLAUDE_NATIVE"]);
const EVENTS = new Set(["ADMIT", "ENTER", "PRODUCE", "RESUME", "RETRY", "COMPLETE"]);
const OWNER_RE = /^[A-Za-z0-9:._#-]{3,160}$/;
const EXEC_RE = /^[A-Za-z0-9:._-]{3,200}$/;
const STEP_RE = /^[a-z][a-z0-9_]{1,80}$/;
const REF_RE = /^[A-Za-z][A-Za-z0-9+.-]*:\/\/\S{1,400}$/;

function canonical(v: unknown): string {
  if (Array.isArray(v)) return "[" + v.map(canonical).join(",") + "]";
  if (v && typeof v === "object") {
    return "{" + Object.keys(v as Payload).sort().map((k) => JSON.stringify(k) + ":" + canonical((v as Payload)[k])).join(",") + "}";
  }
  return JSON.stringify(v);
}
export async function requestSha256(body: Payload): Promise<string> {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(canonical(body)));
  return Array.from(new Uint8Array(d)).map((b) => b.toString(16).padStart(2, "0")).join("");
}
const obj = (v: unknown): Payload | null => (v && typeof v === "object" && !Array.isArray(v) ? v as Payload : null);

export async function handleHarnessLifecycle(body: Payload, rpc: Rpc, identity: Identity, respond: Respond): Promise<Response> {
  const op = typeof body.op === "string" ? body.op : "";
  const bad = (code: string, status = 400) => respond({ outcome: "BLOCKED", code, op }, status);
  if (!(OPS as readonly string[]).includes(op)) return bad("HARNESS_LIFECYCLE_OP_UNSUPPORTED");
  if (!identity?.repository || !identity?.run_id) return bad("HARNESS_LIFECYCLE_OIDC_IDENTITY_REQUIRED", 403);
  const exec = typeof body.execution_id === "string" ? body.execution_id : "";
  const step = typeof body.step_id === "string" ? body.step_id : "";
  const call = async (name: string, args: Payload) => {
    const r = await rpc(name, args);
    if (r.error) return r.error;
    return respond({ outcome: "OK", op, result: r.result ?? null, effect_authority: false });
  };
  if (op === "dispatch_status") return await call("lf_harness_dispatch_status_v1", {});
  if (op === "dispatch_claim" || op === "owner_declare") {
    const lane = typeof body.lane === "string" ? body.lane : "";
    const owner = typeof body.owner === "string" ? body.owner : "";
    if (!NATIVE_LANES.has(lane)) return bad("HARNESS_LIFECYCLE_NATIVE_LANE_REQUIRED");
    if (!OWNER_RE.test(owner)) return bad("HARNESS_LIFECYCLE_OWNER_INVALID");
    if (op === "dispatch_claim") return await call("lf_harness_dispatch_claim_v1", { p_lane: lane, p_owner: owner });
    if (!EXEC_RE.test(exec)) return bad("HARNESS_LIFECYCLE_EXECUTION_ID_INVALID");
    return await call("lf_execution_owner_declare_v1", { p_execution_id: exec, p_lane: lane, p_owner: owner });
  }
  if (!EXEC_RE.test(exec)) return bad("HARNESS_LIFECYCLE_EXECUTION_ID_INVALID");
  if (!STEP_RE.test(step)) return bad("HARNESS_LIFECYCLE_STEP_ID_INVALID");
  const event = body.event === undefined || body.event === null ? null : String(body.event);
  if (event !== null && !EVENTS.has(event)) return bad("HARNESS_LIFECYCLE_EVENT_INVALID");
  if (op === "stage_context") return await call("lf_execution_stage_context_v1", { p_execution_id: exec, p_step_id: step, p_event: event });
  if (event === null) return bad("HARNESS_LIFECYCLE_EVENT_INVALID");
  const facts = body.facts === undefined ? {} : obj(body.facts);
  const refs = body.evidence_refs === undefined ? {} : obj(body.evidence_refs);
  if (!facts || !refs) return bad("HARNESS_LIFECYCLE_FACTS_INVALID");
  if (Object.values(refs).some((r) => typeof r !== "string" || !REF_RE.test(r))) return bad("HARNESS_LIFECYCLE_EVIDENCE_REF_INVALID");
  const occurrence: Payload = {
    authority_receipt_ref: `github-oidc://${identity.repository}/actions/runs/${identity.run_id}`,
    request_sha256: await requestSha256(body),
  };
  if (typeof body.event_id === "string" && REF_RE.test(body.event_id)) occurrence.event_id = body.event_id;
  return await call("lf_execution_transition_decide_v1", {
    p_execution_id: exec, p_step_id: step, p_event: event, p_occurrence: occurrence, p_facts: facts, p_evidence_refs: refs,
  });
}
