// Isolated falsification of the real signed-identity admission boundary.
// Real GitHub JWT/JWKS, actual unmodified Edge handler, in-process HTTP Request.
// No deployment, no production secrets, no DB connection, no fabricated execution.
import { createRemoteJWKSet, jwtVerify } from "npm:jose@6.0.11";
import { createHandler, OIDC_ISSUER, OIDC_AUDIENCE, type JwtPayload } from "../../../supabase/functions/lf-profiles-governance-caller-v1/caller.ts";
import { PROFILE_CREATOR_STEP_BATCH_ACTION } from "../../../supabase/functions/lf-profiles-governance-caller-v1/profile_continuation.ts";

function required(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error("MISSING_" + name);
  return value;
}
function invariant(condition: unknown, code: string): asserts condition {
  if (!condition) throw new Error(code);
}
async function digest(value: unknown) {
  const b = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(JSON.stringify(value)));
  return Array.from(new Uint8Array(b), x => x.toString(16).padStart(2, "0")).join("");
}
const repository = required("GITHUB_REPOSITORY");
const repositoryId = required("GITHUB_REPOSITORY_ID");
const expectedHead = required("EXPECTED_CANDIDATE_HEAD");
invariant(/^[0-9a-f]{40}$/.test(expectedHead), "CANDIDATE_HEAD_INVALID");
invariant(required("GITHUB_EVENT_NAME") === "pull_request", "NON_SANDBOX_EVENT");
const url = new URL(required("ACTIONS_ID_TOKEN_REQUEST_URL"));
invariant(url.protocol === "https:" && url.hostname.endsWith(".actions.githubusercontent.com"), "OIDC_ISSUER_REQUEST_HOST_INVALID");
url.searchParams.set("audience", OIDC_AUDIENCE);
const res = await fetch(url, { headers: { Authorization: "Bearer " + required("ACTIONS_ID_TOKEN_REQUEST_TOKEN") } });
invariant(res.ok, "ACTIONS_OIDC_ISSUANCE_FAILED");
const token = (await res.json()).value;
invariant(typeof token === "string" && token.length > 0, "ACTIONS_OIDC_TOKEN_MISSING");
const jwks = createRemoteJWKSet(new URL(OIDC_ISSUER + "/.well-known/jwks"));
const localRef = "refs/heads/fixture-no-recuration";
const config: Record<string,string> = {
  SUPABASE_URL: "http://127.0.0.1:1",
  SUPABASE_SERVICE_ROLE_KEY: "fixture-not-a-real-credential",
  LF_CALLER_REPOSITORY: repository,
  LF_CALLER_REPOSITORY_ID: repositoryId,
  LF_CALLER_RECURATION_REF: localRef,
  LF_CALLER_RECURATION_WORKFLOW_REF: repository + "/.github/workflows/fixture.yml@" + localRef,
  LF_CALLER_RECURATION_DISPATCH_WORKFLOW_REF: repository + "/.github/workflows/fixture-dispatch.yml@" + localRef,
  LF_CALLER_RECURATION_WORKFLOW_NAME: "Fixture not authorized",
  LF_CALLER_INPUT_GOVERNANCE_SLUG: "input-governance-agent-v1",
  LF_CALLER_PROFILE_CREATOR_SLUG: "run-creacion-perfil-lf",
  LF_CALLER_RECURATION_TIMEOUT_MS: "1000",
  LF_CALLER_DEFAULT_TIMEOUT_MS: "1000",
};
let claims: JwtPayload | null = null;
let downstreamCalls = 0;
const handler = createHandler({
  getEnv: (key) => config[key],
  fetchFn: async () => { downstreamCalls++; throw new Error("SANDBOX_DOWNSTREAM_NETWORK_FORBIDDEN"); },
  jwks,
  jwtVerifyFn: async (raw, keys, options) => {
    const result = await jwtVerify(raw, keys as ReturnType<typeof createRemoteJWKSet>, options);
    claims = result.payload as JwtPayload;
    return { payload: claims };
  },
});
const response = await handler(new Request("http://127.0.0.1/edge", {
  method: "POST",
  headers: { authorization: "Bearer " + token, "content-type": "application/json" },
  body: JSON.stringify({action: PROFILE_CREATOR_STEP_BATCH_ACTION}),
}));
const body = await response.json();
const verified = claims as JwtPayload | null;
invariant(verified !== null, "REAL_SIGNED_JWT_NOT_VERIFIED");
invariant(verified.repository === repository && String(verified.repository_id) === repositoryId, "SIGNED_REPOSITORY_MISMATCH");
invariant(verified.event_name === "pull_request" && verified.ref !== "refs/heads/main", "SIGNED_SANDBOX_IDENTITY_MISMATCH");
invariant(String(verified.run_id) === required("GITHUB_RUN_ID"), "SIGNED_RUN_MISMATCH");
invariant(response.status === 401 && body.code === "OIDC_WORKFLOW_IDENTITY_MISMATCH", "EXPECTED_CANONICAL_ADMISSION_REFUSAL_MISSING");
invariant(downstreamCalls === 0, "UNAUTHORIZED_DOWNSTREAM_CALL");
const projection = {
  repository, repository_id: repositoryId, run_id: String(verified.run_id),
  ref: verified.ref, workflow_ref: verified.workflow_ref,
  workflow_sha: verified.workflow_sha, event_name: verified.event_name,
  candidate_head: expectedHead,
};
const receipt = {
  schema_version: "LF_SANDBOX_OIDC_BOUNDARY_OBSERVATION_V1",
  evidence_class: "REAL_SIGNED_OIDC_LOCAL_EDGE_ADMISSION_ONLY",
  signed_claims: projection,
  signed_claims_sha256: await digest(projection),
  http_status: response.status, response: body,
  response_sha256: await digest(body), downstream_calls: downstreamCalls,
  execution_id: null, step_attempts_created: 0, ledger_receipts_created: 0,
  autonomous_transition_attested: false, production_write: false, model_calls: 0,
};
await Deno.writeTextFile("harness-sandbox-oidc-boundary.json", JSON.stringify(receipt, null, 2)+"\n");
console.log(JSON.stringify(receipt));
