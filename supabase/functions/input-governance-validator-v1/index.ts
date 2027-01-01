import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import {validateLfIgTransport, IG_RPC_REQUIRED, IG_RUNTIME_REQUIRED} from "../_shared/lf_ig_transport_guard_v1.ts";
import {igObjectRequest, checkObjectResult, objectReply, objectFailure} from "../_shared/lf_ig_object_contract_v1.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const enc = new TextEncoder();
const TICKET_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
// M8.8: stay below the observed 150s Edge envelope; do not change DB statement timeouts.
const VALIDATOR_INVOCATION_BUDGET_MS = 110_000;
const MIN_NEXT_RPC_ALLOWANCE_MS = 35_000;
const HANDOFF_ASSERT_ENTRYPOINT = "fn_input_governance_validator_handoff_assert_v1";
const VALIDATOR_ENTRYPOINT = "fn_input_governance_validator_validate_handoff_v1";
type ScopeStrategy = "RESUME_EXISTING_SCOPE" | "REBIND_WITHIN_ENTRYPOINT";

async function sameSecret(a: string, b: string): Promise<boolean> {
  const [ha, hb] = await Promise.all([
    crypto.subtle.digest("SHA-256", enc.encode(a)),
    crypto.subtle.digest("SHA-256", enc.encode(b)),
  ]);
  const aa = new Uint8Array(ha);
  const bb = new Uint8Array(hb);
  let diff = aa.length ^ bb.length;
  const n = Math.max(aa.length, bb.length);
  for (let i = 0; i < n; i++) diff |= (aa[i] ?? 0) ^ (bb[i] ?? 0);
  return diff === 0;
}

async function requireServiceRole(req: Request): Promise<boolean> {
  if (!SERVICE_ROLE_KEY) return false;
  const auth = req.headers.get("authorization") ?? "";
  const token = auth.startsWith("Bearer ") ? auth.slice(7) : "";
  return token.length > 0 && await sameSecret(token, SERVICE_ROLE_KEY);
}

async function rpc(name: string, args: Record<string, unknown>) {
  const fieldFault=validateLfIgTransport("IG_RPC:"+name,args,
    "p_objeto" in args ? ["p_objeto","p_consumer","p_ticket","p_propuesta"] : IG_RPC_REQUIRED[name] ?? []);
  if(fieldFault) throw new Error(fieldFault.code+":"+fieldFault.field);
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers: {
      "authorization": `Bearer ${SERVICE_ROLE_KEY}`,
      "apikey": SERVICE_ROLE_KEY,
      "content-type": "application/json",
    },
    body: JSON.stringify(args),
  });
  const text = await res.text();
  let payload: any;
  try { payload = text ? JSON.parse(text) : null; } catch { payload = { message: text }; }
  if (!res.ok) throw new Error(`VALIDATOR_RPC_FAILED:${res.status}:${JSON.stringify(payload)}`);
  return payload;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return Response.json({ error: "METHOD_NOT_ALLOWED" }, { status: 405 });
  if (!SUPABASE_URL || !SERVICE_ROLE_KEY) return Response.json({ error: "RUNTIME_CONFIG_MISSING" }, { status: 500 });
  if (!(await requireServiceRole(req))) return Response.json({ error: "SERVICE_ROLE_REQUIRED" }, { status: 403 });

  const requestStartedAt = performance.now();
  try {
    const body = await req.json();
    if (body && typeof body === "object" && ("objeto" in body || body.consumer === "RULE_REVIEW")) {
      const args = igObjectRequest(body, TICKET_RE, true);
      if (!args) return objectFailure(400);
      const runtime = "input-governance-validator-v1";
      try {
        const result = await rpc("fn_input_governance_validator_commit_v1",
                                 {...args, p_propuesta:body.propuesta});
        return objectReply(runtime, checkObjectResult(result, args.p_objeto, "validator"));
      } catch {
        // Never return private RPC errors, ticket material or the proposal to the caller.
        return objectFailure();
      }
    }
    const preflight=validateLfIgTransport("IG_EDGE_REQUEST",body,["run_id","ticket"]);
    if(preflight) return Response.json({error:preflight.code,field:preflight.field,
      downstream_call_attempted:false}, {status:400});
    const runId = Number(body?.run_id);
    if (!Number.isInteger(runId) || runId < 1) return Response.json({ error: "RUN_ID_INVALID" }, { status: 400 });
    const ticket = typeof body?.ticket === "string" ? body.ticket.trim() : "";
    if (!TICKET_RE.test(ticket)) return Response.json({ error: "IG_PROFILE_TICKET_REQUIRED" }, { status: 403 });

    const rawHandoffReceiptId = body?.handoff_receipt_id;
    let requestedHandoffReceiptId: number | null = null;
    if (rawHandoffReceiptId !== undefined && rawHandoffReceiptId !== null) {
      requestedHandoffReceiptId = Number(rawHandoffReceiptId);
      if (!Number.isInteger(requestedHandoffReceiptId) || requestedHandoffReceiptId < 1) {
        return Response.json({ error: "HANDOFF_RECEIPT_ID_INVALID" }, { status: 400 });
      }
    }

    // Fail closed before any Validator execution. Null means resolve the latest exact persisted handoff for this run.
    const handoffReceipt = await rpc(HANDOFF_ASSERT_ENTRYPOINT, {
      p_run_id: runId,
      p_receipt_id: requestedHandoffReceiptId,
      p_ticket: ticket,
    });
    const handoffReceiptId = Number(handoffReceipt?.receipt_id);
    if (!Number.isInteger(handoffReceiptId) || handoffReceiptId < 1 || handoffReceipt?.status !== "VERIFIED") {
      return Response.json({ error: "HANDOFF_RECEIPT_NOT_VERIFIED", run_id: runId }, { status: 409 });
    }

    const resume = await rpc("fn_input_governance_validator_resume_context_v1", { p_run_id: runId, p_ticket: ticket });
    let identity: string;
    let resumed = false;
    let scopeStrategy: ScopeStrategy;
    if (resume?.resume_allowed === true) {
      identity = String(resume?.validator_identity ?? "");
      if (!/^INPUT_VALIDATOR:EDGE:input-governance-validator-v1:[A-Za-z0-9_-]{6,128}$/.test(identity)) {
        return Response.json({ error: "VALIDATOR_RESUME_IDENTITY_INVALID", run_id: runId }, { status: 409 });
      }
      resumed = true;
      scopeStrategy = "RESUME_EXISTING_SCOPE";
    } else {
      identity = `INPUT_VALIDATOR:EDGE:input-governance-validator-v1:${crypto.randomUUID()}`;
      scopeStrategy = "REBIND_WITHIN_ENTRYPOINT";
    }

    const trace: unknown[] = [];
    let result: any = null;
    let chunk = 0;
    let lastRpcDurationMs = 0;

    // Adapt the number of RPC chunks per invocation to remaining wallclock budget.
    // Each DB RPC keeps its own governed family size; never infer a new DB write target.
    while (true) {
      const elapsedMs = performance.now() - requestStartedAt;
      const nextRpcAllowanceMs = Math.max(MIN_NEXT_RPC_ALLOWANCE_MS, Math.ceil(lastRpcDurationMs * 1.5));
      if (elapsedMs + nextRpcAllowanceMs >= VALIDATOR_INVOCATION_BUDGET_MS) {
        // A continuation is NOT a validation PASS. The next invocation must
        // re-assert the exact handoff and resolve identity via resume_context.
        return Response.json({
          runtime: "input-governance-validator-v1",
          status: "VALIDATOR_RESUME_REQUIRED",
          result: {
            status: "VALIDATOR_RESUME_REQUIRED",
            run_id: runId,
            pending_count: result?.pending_count ?? null,
            validator_pass_count: result?.validator_pass_count ?? null,
            promotion_authorized: false,
            production_authorized: false,
          },
          continuation: {
            run_id: runId,
            handoff_receipt_id: handoffReceiptId,
            strategy: "REASSERT_HANDOFF_AND_RESUME_CONTEXT",
            next_action: "REINVOKE_SAME_RUN",
          },
          scope_strategy: scopeStrategy,
          identity,
          resumed,
          trace,
          elapsed_ms: Math.round(elapsedMs),
          time_budget_ms: VALIDATOR_INVOCATION_BUDGET_MS,
        }, { status: 202 });
      }

      chunk++;
      const chunkStartedAt = performance.now();
      result = await rpc(VALIDATOR_ENTRYPOINT, {
        p_run_id: runId,
        p_validator_identity: identity,
        p_receipt_id: handoffReceiptId,
        p_ticket: ticket,
      });
      lastRpcDurationMs = performance.now() - chunkStartedAt;
      trace.push({
        chunk,
        duration_ms: Math.round(lastRpcDurationMs),
        status: result?.status ?? null,
        validator_pass_count: result?.validator_pass_count ?? null,
        family_count: result?.family_count ?? null,
        pending_count: result?.pending_count ?? null,
      });
      if (["COMPLETED", "NOOP_COMPLETED"].includes(result?.status)) {
        return Response.json({ runtime: "input-governance-validator-v1", validator_entrypoint: VALIDATOR_ENTRYPOINT, handoff_receipt: handoffReceipt, scope_strategy: scopeStrategy, identity, resumed, chunked_validation: true, trace, result });
      }
      if (result?.status === "CURATOR_REEVALUATION_REQUIRED") {
        // Negative result is NOT Validator completion. Return a structured
        // governed handoff so the existing Agent may dispatch Curator.
        // No new runtime, no direct writer, no promotion/production grant.
        if (Number(result?.run_id) !== runId ||
            !Number.isInteger(Number(result?.parent_run_id)) ||
            Number(result?.parent_run_id) < 1 ||
            result?.promotion_authorized !== false ||
            result?.production_authorized !== false) {
          return Response.json({error:"VALIDATOR_RECURATION_RECEIPT_INVALID",
            run_id:runId}, {status:409});
        }
        return Response.json({
          runtime:"input-governance-validator-v1",
          validator_entrypoint:VALIDATOR_ENTRYPOINT,
          identity,resumed,scope_strategy:scopeStrategy,
          handoff_receipt:handoffReceipt,trace,
          result,
          curatorial_handoff:"CURATOR_REEVALUATION_REQUIRED",
          production_authorized:false,promotion_authorized:false,
        });
      }
      if (result?.status !== "VALIDATOR_CONTINUE_REQUIRED") {
        return Response.json({ error: "VALIDATOR_UNRESOLVED_STATUS", validator_entrypoint: VALIDATOR_ENTRYPOINT, handoff_receipt: handoffReceipt, scope_strategy: scopeStrategy, identity, resumed, trace, result }, { status: 409 });
      }
    }
  } catch (e) {
    return Response.json({ error: "VALIDATOR_EXECUTION_FAILED", detail: e instanceof Error ? e.message : String(e) }, { status: 409 });
  }
});
