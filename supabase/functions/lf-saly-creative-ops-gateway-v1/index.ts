import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createRemoteJWKSet, jwtVerify, type JWTPayload } from "npm:jose@6.0.11";

const ISSUER = "https://token.actions.githubusercontent.com";
const AUDIENCE = "lf-saly-creative-ops-gateway-v1";
const REPOSITORY = "cristhianlujan/claude-persona-lf-patch";
const WORKFLOW_REF = "cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-saly-creative-ops-direct.yml@refs/heads/main";
const OWNER = "cristhianlujan";
const ISSUE_NUMBER = 4879;
const SUPABASE_URL = Deno.env.get("SUPABASE_URL")?.trim() ?? "";
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")?.trim() ?? "";
const JWKS = createRemoteJWKSet(new URL(`${ISSUER}/.well-known/jwks`));
const TIMEOUT_MS = 15000;

class GatewayError extends Error {
  status: number;
  constructor(code: string, status = 409) {
    super(code);
    this.status = status;
  }
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
      "x-content-type-options": "nosniff",
    },
  });
}

function str(payload: JWTPayload, key: string): string {
  const value = payload[key];
  return typeof value === "string" ? value : "";
}

async function requireOidc(req: Request): Promise<JWTPayload> {
  const authorization = req.headers.get("authorization") ?? "";
  if (!authorization.startsWith("Bearer ")) throw new GatewayError("OIDC_BEARER_MISSING", 401);
  const token = authorization.slice(7).trim();
  if (!token) throw new GatewayError("OIDC_BEARER_EMPTY", 401);

  let payload: JWTPayload;
  try {
    ({ payload } = await jwtVerify(token, JWKS, {
      issuer: ISSUER,
      audience: AUDIENCE,
      algorithms: ["RS256"],
    }));
  } catch {
    throw new GatewayError("OIDC_TOKEN_INVALID", 401);
  }

  if (
    str(payload, "repository") !== REPOSITORY ||
    str(payload, "workflow_ref") !== WORKFLOW_REF ||
    str(payload, "ref") !== "refs/heads/main" ||
    str(payload, "event_name") !== "issue_comment" ||
    str(payload, "actor") !== OWNER ||
    str(payload, "repository_owner") !== OWNER
  ) {
    throw new GatewayError("OIDC_CLAIMS_NOT_ALLOWED", 403);
  }
  return payload;
}

function validateRequest(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    throw new GatewayError("CREATIVE_OPS_REQUEST_INVALID", 400);
  }
  const request = value as Record<string, unknown>;
  const forbidden = ["sql", "query", "rpc", "function", "update", "delete", "insert", "ddl"];
  if (forbidden.some((key) => Object.prototype.hasOwnProperty.call(request, key))) {
    throw new GatewayError("CREATIVE_OPS_REQUEST_NOT_ALLOWED", 400);
  }
  if (!["BEGIN", "RESERVE", "RECORD_DELIVERY", "READBACK"].includes(String(request.action ?? ""))) {
    throw new GatewayError("CREATIVE_OPS_ACTION_NOT_ALLOWED", 400);
  }
  return request;
}

async function fixedRpc(request: Record<string, unknown>): Promise<unknown> {
  if (!SUPABASE_URL || !SERVICE_ROLE_KEY) throw new GatewayError("RUNTIME_CONFIG_MISSING", 500);
  const response = await fetch(`${SUPABASE_URL}/rest/v1/rpc/lf_saly_creative_ops_dispatch_v1`, {
    method: "POST",
    headers: {
      authorization: `Bearer ${SERVICE_ROLE_KEY}`,
      apikey: SERVICE_ROLE_KEY,
      "content-type": "application/json",
    },
    body: JSON.stringify({ p_request: request }),
    signal: AbortSignal.timeout(TIMEOUT_MS),
  });
  const text = await response.text();
  let payload: unknown;
  try { payload = text ? JSON.parse(text) : null; }
  catch { payload = { message: text.slice(0, 1000) }; }

  if (!response.ok) {
    const message = payload && typeof payload === "object" && !Array.isArray(payload)
      ? String((payload as Record<string, unknown>).message ?? "")
      : "";
    const safe = message.match(/^[A-Z0-9_:-]{4,300}/)?.[0] ?? `RPC_HTTP_${response.status}`;
    throw new GatewayError(`DB_RPC_FAILED:${safe}`, 409);
  }
  return payload;
}

Deno.serve(async (req: Request) => {
  try {
    if (req.method !== "POST") return json({ outcome: "BLOCKED", code: "METHOD_NOT_ALLOWED" }, 405);
    const oidc = await requireOidc(req);

    let body: Record<string, unknown>;
    try { body = await req.json(); }
    catch { throw new GatewayError("INVALID_JSON", 400); }

    if (body.issue_number !== ISSUE_NUMBER) throw new GatewayError("ISSUE_NOT_ALLOWED", 403);
    const request = validateRequest(body.request);
    const result = await fixedRpc(request);

    return json({
      outcome: "OK",
      schema_version: "SALY_CREATIVE_OPS_EDGE_V1",
      actor: str(oidc, "actor"),
      run_id: str(oidc, "run_id"),
      result,
    });
  } catch (error) {
    const code = error instanceof Error ? error.message : String(error);
    console.error(code.replace(/Bearer\s+\S+/g, "Bearer [REDACTED]"));
    const status = error instanceof GatewayError ? error.status : 409;
    return json({ outcome: "BLOCKED", code: code.slice(0, 600) }, status);
  }
});
