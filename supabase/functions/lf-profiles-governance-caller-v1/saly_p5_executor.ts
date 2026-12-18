// SALY P5 executor transport. Invoked only after caller.ts verified the GitHub OIDC token of
// the governed native-continuation workflow (same identity as the profile executor). The
// GitHub run has already validated the answer with the stage's own control; this module only
// checks the envelope and records it through the service_role RPCs. No model, no render.
type P = Record<string, unknown>;
type Reply = (body: P, status?: number) => Response;
type Rpc = (fn: string, args: P) => Promise<{ status: number; body: unknown }>;

export const SALY_P5_CONTEXT_ACTION = "saly_p5_context_v1";
export const SALY_P5_BEGIN_ACTION = "saly_p5_begin_v1";
export const SALY_P5_STATE_ACTION = "saly_p5_state_v1";
export const SALY_P5_STEP_ACTION = "saly_p5_step_record_v1";
export const SALY_P5_ACTIONS = [SALY_P5_CONTEXT_ACTION, SALY_P5_BEGIN_ACTION, SALY_P5_STATE_ACTION, SALY_P5_STEP_ACTION] as const;
export const SALY_P5_MAX_BYTES = 1048576;
const EXECUTION_ID = /^EXEC-SALY-P5-[0-9]{1,20}-[0-9a-f]{12}$/;
const RPC: Record<string, string> = {
  [SALY_P5_CONTEXT_ACTION]: "lf_saly_p5_context_v1",
  [SALY_P5_BEGIN_ACTION]: "lf_saly_p5_begin_v1",
  [SALY_P5_STATE_ACTION]: "lf_saly_p5_state_v1",
  [SALY_P5_STEP_ACTION]: "lf_saly_p5_step_record_v1",
};

function isObject(v: unknown): v is P {
  return !!v && typeof v === "object" && !Array.isArray(v);
}

export async function handleSalyP5(action: string, body: P, caller: P, rpc: Rpc, respond: Reply): Promise<Response> {
  const fails: string[] = [];
  const keys = Object.keys(body).sort().join(",");
  let args: P = {};
  if (action === SALY_P5_CONTEXT_ACTION) {
    if (keys !== "action") fails.push("SALY_P5_EDGE_ENVELOPE_INVALID");
    args = { p_caller: caller };
  } else if (action === SALY_P5_STATE_ACTION) {
    if (keys !== "action,execution_id") fails.push("SALY_P5_EDGE_ENVELOPE_INVALID");
    if (typeof body.execution_id !== "string" || !EXECUTION_ID.test(body.execution_id)) fails.push("SALY_P5_EDGE_EXECUTION_ID_INVALID");
    args = { p_execution_id: body.execution_id, p_caller: caller };
  } else if (action === SALY_P5_BEGIN_ACTION || action === SALY_P5_STEP_ACTION) {
    if (keys !== "action,request") fails.push("SALY_P5_EDGE_ENVELOPE_INVALID");
    if (!isObject(body.request)) fails.push("SALY_P5_EDGE_REQUEST_INVALID");
    args = { p_request: body.request, p_caller: caller };
  } else {
    fails.push("SALY_P5_EDGE_ACTION_INVALID");
  }
  if (new TextEncoder().encode(JSON.stringify(body)).length > SALY_P5_MAX_BYTES) fails.push("SALY_P5_EDGE_REQUEST_TOO_LARGE");
  if (caller.scope !== "PROFILE_NATIVE_CONTINUATION_ONLY") fails.push("SALY_P5_EDGE_OIDC_SCOPE_INVALID");
  if (fails.length) return respond({ outcome: "BLOCKED", code: fails[0], failures: fails }, 400);
  try {
    const out = await rpc(RPC[action], args);
    if (out.status >= 200 && out.status < 300 && isObject(out.body)) {
      return respond(out.body, out.body.outcome === "OK" ? 200 : 409);
    }
    // PostgREST error: keep only the governed code the RPC raised.
    const message = isObject(out.body) && typeof out.body.message === "string" ? out.body.message : "";
    const code = /^SALY_P5_[A-Z0-9_]+(:[A-Z0-9_]+)?/.exec(message)?.[0] ?? "SALY_P5_EDGE_RPC_REJECTED";
    return respond({ outcome: "BLOCKED", code }, 409);
  } catch {
    return respond({ outcome: "BLOCKED", code: "SALY_P5_EDGE_RPC_FAILED" }, 502);
  }
}
