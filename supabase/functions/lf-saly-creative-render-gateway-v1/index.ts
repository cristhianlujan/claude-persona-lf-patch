// SALY Creative render gateway (fase 1 del plan aprobado por el dueño, 29/11/2026).
//
// Solo acepta llamadas del workflow saly-creative-render.yml en main, disparado por un
// comentario del dueño en el issue fijo. Dos acciones:
//   SPEC   -> devuelve el spec sellado del pedido autorizado.
//   RECORD -> recibe los BYTES del PNG, calcula SHA-256 y dimensiones aquí, los guarda
//             en Storage y registra. Nunca acepta un SHA o referencia declarados.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createRemoteJWKSet, jwtVerify, type JWTPayload } from "npm:jose@6.0.11";

const ISSUER = "https://token.actions.githubusercontent.com";
const AUDIENCE = "lf-saly-creative-render-gateway-v1";
const REPOSITORY = "cristhianlujan/claude-persona-lf-patch";
const WORKFLOW_REF =
  "cristhianlujan/claude-persona-lf-patch/.github/workflows/saly-creative-render.yml@refs/heads/main";
const OWNER = "cristhianlujan";
const BUCKET = "saly-creative-renders";
const MAX_PNG_BYTES = 5 * 1024 * 1024;
const SUPABASE_URL = Deno.env.get("SUPABASE_URL")?.trim() ?? "";
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")?.trim() ?? "";
const JWKS = createRemoteJWKSet(new URL(`${ISSUER}/.well-known/jwks`));

class GatewayError extends Error {
  constructor(code: string, public status = 409) {
    super(code);
  }
}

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

function pngInfo(bytes: Uint8Array): { width: number; height: number } {
  const sig = [137, 80, 78, 71, 13, 10, 26, 10];
  if (bytes.length < 33 || sig.some((b, i) => bytes[i] !== b)) throw new GatewayError("PNG_SIGNATURE_INVALID", 400);
  const dv = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  if (String.fromCharCode(...bytes.slice(12, 16)) !== "IHDR") throw new GatewayError("PNG_IHDR_MISSING", 400);
  return { width: dv.getUint32(16), height: dv.getUint32(20) };
}

async function sha256Hex(bytes: Uint8Array): Promise<string> {
  const d = await crypto.subtle.digest("SHA-256", new Uint8Array(bytes));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function record(body: Record<string, unknown>, runId: string): Promise<unknown> {
  const orderId = Number(body.order_id);
  if (!Number.isInteger(orderId) || orderId < 1) throw new GatewayError("ORDER_ID_INVALID", 400);
  if (typeof body.png_base64 !== "string") throw new GatewayError("PNG_MISSING", 400);
  const bytes = Uint8Array.from(atob(body.png_base64), (c) => c.charCodeAt(0));
  if (bytes.length === 0 || bytes.length > MAX_PNG_BYTES) throw new GatewayError("PNG_SIZE_INVALID", 400);
  const { width, height } = pngInfo(bytes);
  const sha = await sha256Hex(bytes);
  const objectPath = `order-${orderId}/${sha}.png`;

  const up = await fetch(`${SUPABASE_URL}/storage/v1/object/${BUCKET}/${objectPath}`, {
    method: "POST",
    headers: {
      authorization: `Bearer ${SERVICE_ROLE_KEY}`,
      apikey: SERVICE_ROLE_KEY,
      "content-type": "image/png",
      "x-upsert": "false",
    },
    body: bytes,
  });
  if (!up.ok && up.status !== 409) {
    const t = await up.text();
    if (!/already exists|Duplicate/i.test(t)) throw new GatewayError(`STORAGE_UPLOAD_FAILED:${up.status}`);
  }

  const result = await rpc("lf_saly_creative_render_record_v1", {
    p: {
      order_id: orderId,
      evidence_source: "EDGE_COMPUTED_FROM_BYTES",
      png_sha256: sha,
      png_bytes: bytes.length,
      width,
      height,
      storage_path: `${BUCKET}/${objectPath}`,
      spec_sha256: body.spec_sha256,
      render_receipt: body.render_receipt,
      workflow_run_id: runId,
    },
  });

  const sign = await fetch(`${SUPABASE_URL}/storage/v1/object/sign/${BUCKET}/${objectPath}`, {
    method: "POST",
    headers: {
      authorization: `Bearer ${SERVICE_ROLE_KEY}`,
      apikey: SERVICE_ROLE_KEY,
      "content-type": "application/json",
    },
    body: JSON.stringify({ expiresIn: 7 * 24 * 3600 }),
  });
  const signed = sign.ok ? ((await sign.json()) as { signedURL?: string }).signedURL : undefined;

  return {
    result,
    computed: { png_sha256: sha, png_bytes: bytes.length, width, height },
    signed_url: signed ? `${SUPABASE_URL}/storage/v1${signed}` : null,
  };
}


async function lfPrivateRaster(artifactId: unknown): Promise<{context: Record<string, unknown>; bytes: Uint8Array}> {
  if (artifactId !== 52) throw new GatewayError("SC16B_LF_SCOPE_INVALID", 400);
  const context = await rpc("lf_ui_visible_text_lf_context_v1", {p_artifact_id: 52}) as Record<string, unknown>;
  const path = context.path;
  if (context.bucket !== "lf-operational-assets" || typeof path !== "string" ||
      !/^screens\/client\/onboarding\/ONB_004\/DESKTOP\/[A-Za-z0-9._-]+\.png$/.test(path)) {
    throw new GatewayError("SC16B_LF_STORAGE_SOURCE_INVALID");
  }
  const response = await fetch(SUPABASE_URL + "/storage/v1/object/authenticated/lf-operational-assets/" +
      path.split("/").map(encodeURIComponent).join("/"), {
    headers: {authorization: "Bearer " + SERVICE_ROLE_KEY, apikey: SERVICE_ROLE_KEY},
    signal: AbortSignal.timeout(15000),
  });
  if (!response.ok) throw new GatewayError("SC16B_LF_PRIVATE_STORAGE_READ_FAILED");
  const bytes = new Uint8Array(await response.arrayBuffer());
  if (!bytes.length || bytes.length > MAX_PNG_BYTES) throw new GatewayError("PNG_SIZE_INVALID");
  const image = context.image as Record<string, unknown>;
  const dims = pngInfo(bytes);
  if (await sha256Hex(bytes) !== image.sha256 || dims.width !== image.width || dims.height !== image.height) {
    throw new GatewayError("SC16B_LF_RASTER_BINDING_INVALID");
  }
  return {context,bytes};
}
function privateBase64(bytes: Uint8Array): string {
  let binary = "";
  for (let i=0; i<bytes.length; i+=16384) binary += String.fromCharCode(...bytes.subarray(i,i+16384));
  return btoa(binary);
}

Deno.serve(async (req: Request) => {
  try {
    if (req.method !== "POST") return json({ outcome: "BLOCKED", code: "METHOD_NOT_ALLOWED" }, 405);
    if (!SUPABASE_URL || !SERVICE_ROLE_KEY) throw new GatewayError("RUNTIME_CONFIG_MISSING", 500);
    const oidc = await requireOidc(req);
    const body = (await req.json()) as Record<string, unknown>;
    if (body.action === "CREATE_V4" && Object.keys(body).length === 2 && typeof body.experiment === "string") {
      const result = await rpc("lf_saly_creative_experiment_create_v4", {p_experiment: body.experiment});
      const order = result as {order_id: number};
      const spec = await rpc("lf_saly_creative_dispatch_spec_v4", {p_order_id: order.order_id}) as Record<string, unknown>;
      return json({outcome: "OK", result: {...order, source_spec_sha256: spec.spec_sha256, copy: spec.copy, state: spec.state_code}});
    }
    // Narrow private LF read/receipt actions. No upload or signed URL action.
    if (body.action === "LF_READ_VISIBLE_TEXT" || body.action === "LF_RECORD_VISIBLE_TEXT") {
      const keys = Object.keys(body).sort().join(",");
      const reading = body.action === "LF_READ_VISIBLE_TEXT";
      if (keys !== (reading ? "action,artifact_id" : "action,artifact_id,packet")) {
        throw new GatewayError("REQUEST_FIELD_NOT_ALLOWED",400);
      }
      const {context,bytes} = await lfPrivateRaster(body.artifact_id);
      if (reading) return json({outcome:"OK",context,png_base64:privateBase64(bytes)});
      const result = await rpc("lf_ui_visible_text_lf_record_v1", {
        p_artifact_id:52,p_packet:body.packet,p_computed_sha256:await sha256Hex(bytes),p_workflow_run_id:claim(oidc,"run_id"),
      });
      return json({outcome:"OK",result});
    }
    const allowed = new Set(["action", "order_id", "spec_sha256", "png_base64", "render_receipt"]);
    if (Object.keys(body).some((k) => !allowed.has(k))) throw new GatewayError("REQUEST_FIELD_NOT_ALLOWED", 400);

    if (body.action === "SPEC") {
      const spec = await rpc("lf_saly_creative_dispatch_spec_v4", { p_order_id: Number(body.order_id) });
      return json({ outcome: "OK", spec });
    }
    if (body.action === "RECORD") {
      return json({ outcome: "OK", ...(await record(body, claim(oidc, "run_id"))) as object });
    }
    throw new GatewayError("ACTION_NOT_ALLOWED", 400);
  } catch (e) {
    const code = e instanceof Error ? e.message : String(e);
    return json({ outcome: "BLOCKED", code: code.slice(0, 300) }, e instanceof GatewayError ? e.status : 409);
  }
});
