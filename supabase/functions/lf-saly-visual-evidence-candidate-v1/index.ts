// Separate candidate endpoint; cannot release, create or update active V4.3 renders.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createRemoteJWKSet, jwtVerify, type JWTPayload } from "npm:jose@6.0.11";

const ISSUER = "https://token.actions.githubusercontent.com";
const AUDIENCE = "lf-saly-visual-evidence-candidate-v1";
const REPOSITORY = "cristhianlujan/claude-persona-lf-patch";
const WORKFLOW_REF =
  "cristhianlujan/claude-persona-lf-patch/.github/workflows/saly-v44-evidence-candidate.yml@refs/heads/main";
const OWNER = "cristhianlujan";
const SUPABASE_URL = Deno.env.get("SUPABASE_URL")?.trim() ?? "";
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")?.trim() ?? "";
const JWKS = createRemoteJWKSet(new URL(`${ISSUER}/.well-known/jwks`));


function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" },
  });
}

function claim(p: JWTPayload, k: string): string {
  const v = p[k];
  return typeof v === "string" ? v : "";
}

async function requireOidc(req: Request): Promise<JWTPayload> {
  const auth = req.headers.get("authorization") ?? "";
  if (!auth.startsWith("Bearer ")) throw new GatewayError("OIDC_BEARER_MISSING", 401);
  let payload: JWTPayload;
  try {
    ({ payload } = await jwtVerify(auth.slice(7).trim(), JWKS, {
      issuer: ISSUER,
      audience: AUDIENCE,
      algorithms: ["RS256"],
    }));
  } catch {
    throw new GatewayError("OIDC_TOKEN_INVALID", 401);
  }
  if (
    claim(payload, "repository") !== REPOSITORY ||
    claim(payload, "workflow_ref") !== WORKFLOW_REF ||
    claim(payload, "ref") !== "refs/heads/main" ||
    claim(payload, "event_name") !== "issue_comment" ||
    claim(payload, "actor") !== OWNER
  ) throw new GatewayError("OIDC_CLAIMS_NOT_ALLOWED", 403);
  return payload;
}

async function rpc(fn: string, args: Record<string, unknown>): Promise<unknown> {
  const r = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${fn}`, {
    method: "POST",
    headers: {
      authorization: `Bearer ${SERVICE_ROLE_KEY}`,
      apikey: SERVICE_ROLE_KEY,
      "content-type": "application/json",
    },
    body: JSON.stringify(args),
    signal: AbortSignal.timeout(15000),
  });
  const text = await r.text();
  let body: unknown = null;
  try { body = text ? JSON.parse(text) : null; } catch { body = { message: text.slice(0, 300) }; }
  if (!r.ok) {
    const msg = String((body as Record<string, unknown>)?.message ?? "");
    throw new GatewayError(`DB_RPC_FAILED:${msg.match(/^[A-Z][A-Z0-9_]{3,80}(?::[A-Za-z0-9_,.-]{1,160})*/)?.[0] ?? r.status}`);
  }
  return body;
}


import { dispatch, GatewayError } from "./core.ts";

Deno.serve(async (req: Request) => {
  try {
    if (req.method !== "POST") return json({outcome:"BLOCKED",code:"METHOD_NOT_ALLOWED"},405);
    if (!SUPABASE_URL || !SERVICE_ROLE_KEY) throw new GatewayError("RUNTIME_CONFIG_MISSING",500);
    await requireOidc(req);
    const raw=await req.text();
    if(new TextEncoder().encode(raw).length>70000) throw new GatewayError("REQUEST_TOO_LARGE",400);
    let body:unknown;
    try { body=JSON.parse(raw); } catch { throw new GatewayError("REQUEST_JSON_INVALID",400); }
    return json({outcome:"OK",result:await dispatch(body,rpc)});
  } catch(e) {
    const code=e instanceof Error?e.message:String(e);
    return json({outcome:"BLOCKED",code:code.slice(0,300)},e instanceof GatewayError?e.status:409);
  }
});
