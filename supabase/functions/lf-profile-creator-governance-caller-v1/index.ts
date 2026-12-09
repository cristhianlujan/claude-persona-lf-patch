import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createRemoteJWKSet, jwtVerify, type JWTPayload } from "npm:jose@6.0.11";
import { batchOutcome, validateProfileOperationBatch } from "./batch.ts";

const REPOSITORY = "cristhianlujan/claude-persona-lf-patch";
const REPOSITORY_ID = "1244397752";
const CUSTOMER_BRANCH = "lf/profiles/profile-creator-customer-caller-20260902";
const CUSTOMER_REF = `refs/heads/${CUSTOMER_BRANCH}`;
const WORKFLOW_NAME = "LF Customer Profile Creator Governance Caller";
const WORKFLOW_PATH = ".github/workflows/lf-customer-profile-creator-governance-caller.yml";
const CUSTOMER_WORKFLOW_REF = `${REPOSITORY}/${WORKFLOW_PATH}@${CUSTOMER_REF}`;
const UPDATE_REF = "refs/heads/main";
const UPDATE_WORKFLOW_REF = `${REPOSITORY}/${WORKFLOW_PATH}@${UPDATE_REF}`;
const AUDIENCE = "lf-profile-creator-governance-caller-v1";
const ISSUER = "https://token.actions.githubusercontent.com";
const CUSTOMER_CALLER_METHOD = "GITHUB_ACTIONS_OIDC_EXACT_PROFILE_CREATOR_CUSTOMER_V1";
const UPDATE_CALLER_METHOD = "GITHUB_ACTIONS_OIDC_EXACT_PROFILE_UPDATE_V1";
const DOCUMENTARY_CREATOR_METHOD = "GITHUB_ACTIONS_OIDC_EXACT_PROFILE_CREATOR_DOCUMENTARY_V1";
const PROJECT_ID = "AGENTE_PROFILE_CREATOR";
const OWNER_LANE = "CUSTOMER_PROFILES";
const EXECUTION_ORIGIN = "AUTOMATION_PROFILE_CREATOR_DUAL_EXECUTOR";
const WORKSTREAM_ID = "PROFILE_CREATOR_INFRA";
const SUPABASE_URL = Deno.env.get("SUPABASE_URL")?.trim() ?? "";
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")?.trim() ?? "";
const JWKS = createRemoteJWKSet(new URL(`${ISSUER}/.well-known/jwks`));
const UPDATE_OPERATION = "ACTUALIZACION_PERFIL_LF";
const PREWRITE_STEP = "pre_write_execution_binding_gate";
const UPDATE_BASE_REF = "main";
const GITHUB_API = "https://api.github.com";

const TARGETS: Record<string, string> = {
  "PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING": "customer_financial_ux_decisioning",
  "PERFIL-CUSTOMER-TRUST-CLARITY-VULNERABILITY": "customer_trust_clarity_vulnerability",
  "PERFIL-CUSTOMER-PAYMENTS-RECOVERY": "customer_payments_recovery",
  "PERFIL-CUSTOMER-IDENTITY-CONSENT-PRIVACY": "customer_identity_consent_privacy",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store", "x-content-type-options": "nosniff" } });
}

async function requireOidc(req: Request): Promise<{ payload: JWTPayload; method: string; workflowRef: string }> {
  const authorization = req.headers.get("authorization") ?? "";
  if (!authorization.startsWith("Bearer ")) throw new Error("OIDC_BEARER_MISSING");
  const token = authorization.slice(7).trim();
  if (!token) throw new Error("OIDC_BEARER_EMPTY");
  let payload: JWTPayload;
  try { ({ payload } = await jwtVerify(token, JWKS, { issuer: ISSUER, audience: AUDIENCE, algorithms: ["RS256"] })); }
  catch { throw new Error("OIDC_TOKEN_INVALID"); }
  if (payload.repository !== REPOSITORY || String(payload.repository_id ?? "") !== REPOSITORY_ID) throw new Error("OIDC_REPOSITORY_MISMATCH");
  if (payload.workflow !== WORKFLOW_NAME) throw new Error("OIDC_WORKFLOW_MISMATCH");
  const ref = String(payload.ref ?? "");
  const workflowRef = String(payload.workflow_ref ?? "");
  const eventName = String(payload.event_name ?? "");
  let method = "";
  if (ref === CUSTOMER_REF && workflowRef === CUSTOMER_WORKFLOW_REF && new Set(["push", "workflow_dispatch"]).has(eventName)) {
    method = CUSTOMER_CALLER_METHOD;
  } else if (ref === UPDATE_REF && workflowRef === UPDATE_WORKFLOW_REF && eventName === "workflow_dispatch") {
    method = UPDATE_CALLER_METHOD;
  } else {
    if (ref !== CUSTOMER_REF && ref !== UPDATE_REF) throw new Error("OIDC_REF_MISMATCH");
    throw new Error("OIDC_WORKFLOW_MISMATCH");
  }
  if (!payload.run_id || !payload.workflow_sha || !/^[0-9a-f]{40}$/.test(String(payload.workflow_sha))) throw new Error("OIDC_RUN_IDENTITY_INCOMPLETE");
  return { payload, method, workflowRef };
}

async function callRuntime(body: Record<string, unknown>, returnBlocked = false): Promise<Record<string, any>> {
  const response = await fetch(`${SUPABASE_URL}/functions/v1/run-creacion-perfil-lf`, {
    method: "POST",
    headers: { authorization: `Bearer ${SERVICE_ROLE_KEY}`, "content-type": "application/json" },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(120000),
  });
  const text = await response.text();
  let payload: Record<string, any>;
  try { payload = text ? JSON.parse(text) : {}; } catch { payload = { raw: text.slice(0, 1000) }; }
  if (returnBlocked && response.status === 409 && payload?.outcome === "BLOCKED") return payload;
  if (!response.ok) throw new Error(`PROFILE_OPERATION_RUNTIME_${response.status}:${JSON.stringify(payload).slice(0, 1500)}`);
  return payload;
}

function safeRepoPath(value: unknown): string {
  const path = typeof value === "string" ? value.trim().replace(/^\/+/, "") : "";
  if (!path || path.length > 500 || path.includes("..") || path.includes("\\") || path.includes("\0") || path.includes(":")) throw new Error("PROFILE_UPDATE_TARGET_PATH_INVALID");
  return path;
}

async function githubJson(path: string): Promise<Record<string, any>> {
  const response = await fetch(`${GITHUB_API}${path}`, {
    method: "GET",
    headers: { accept: "application/vnd.github+json", "x-github-api-version": "2022-11-28", "user-agent": "lf-profile-creator-currentness-resolver-v1" },
    signal: AbortSignal.timeout(15000),
  });
  const text = await response.text();
  let payload: Record<string, any>;
  try { payload = text ? JSON.parse(text) : {}; } catch { payload = {}; }
  if (!response.ok) throw new Error(`PROFILE_UPDATE_GITHUB_RESOLVER_${response.status}`);
  return payload;
}

async function resolveTrustedCurrentRevision(targetPathValue: unknown): Promise<Record<string, unknown>> {
  const targetPath = safeRepoPath(targetPathValue);
  const commit = await githubJson(`/repos/${REPOSITORY}/commits/${UPDATE_BASE_REF}`);
  const revisionSha = typeof commit.sha === "string" ? commit.sha : "";
  if (!/^[0-9a-f]{40}$/.test(revisionSha)) throw new Error("PROFILE_UPDATE_CURRENT_REVISION_UNRESOLVED");
  const encodedPath = targetPath.split("/").map(encodeURIComponent).join("/");
  const content = await githubJson(`/repos/${REPOSITORY}/contents/${encodedPath}?ref=${revisionSha}`);
  const blobSha = typeof content.sha === "string" ? content.sha : "";
  if (!/^[0-9a-f]{40}$/.test(blobSha) || content.type !== "file") throw new Error("PROFILE_UPDATE_CURRENT_TARGET_BLOB_UNRESOLVED");
  return { resolver: "GITHUB_PUBLIC_API_EXACT_REF_V1", repository: REPOSITORY, ref: UPDATE_BASE_REF, revision_sha: revisionSha, target_path: targetPath, target_blob_sha: blobSha, observed_at: new Date().toISOString(), declared_currentness_accepted: false };
}

function revisionSha(value: unknown): string {
  if (!value || typeof value !== "object" || Array.isArray(value)) return "";
  const sha = typeof (value as Record<string, unknown>).revision_sha === "string" ? String((value as Record<string, unknown>).revision_sha).trim() : "";
  return /^[0-9a-f]{40}$/.test(sha) ? sha : "";
}

function baselineRevisionSha(snapshot: Record<string, any>): string {
  const baseline = snapshot?.baseline_observation;
  if (!baseline || typeof baseline !== "object" || Array.isArray(baseline)) throw new Error("PROFILE_UPDATE_BASELINE_OBSERVATION_REQUIRED");
  const sha = typeof baseline.baseline_revision === "string" ? baseline.baseline_revision.trim() : "";
  if (!/^[0-9a-f]{40}$/.test(sha)) throw new Error("PROFILE_UPDATE_BASELINE_REVISION_INVALID");
  return sha;
}

function requiredTrue(value: unknown, code: string): void {
  if (value !== true) throw new Error(code);
}

async function enrichUpdatePrewriteEvidence(current: Record<string, any>, stepId: string, evidencePayload: Record<string, unknown>): Promise<Record<string, unknown>> {
  const snapshot = current?.snapshot ?? {};
  if (snapshot.operation_code !== UPDATE_OPERATION || stepId !== PREWRITE_STEP) return evidencePayload;
  const baselineSha = baselineRevisionSha(snapshot);
  const targetPath = safeRepoPath(snapshot.target_path);
  const trusted = await resolveTrustedCurrentRevision(targetPath);
  const observedSha = String(trusted.revision_sha ?? "");
  const boundSha = revisionSha(evidencePayload.bound_revision);
  if (!boundSha) throw new Error("PROFILE_UPDATE_BOUND_REVISION_STRUCTURED_REQUIRED");
  requiredTrue(evidencePayload.execution_bound_to_target_before_change, "PROFILE_UPDATE_EXECUTION_BINDING_REQUIRED");

  const stale = baselineSha !== observedSha;
  if (stale) {
    requiredTrue(evidencePayload.reread_performed, "PROFILE_UPDATE_STALE_REREAD_REQUIRED");
    requiredTrue(evidencePayload.rebind_performed, "PROFILE_UPDATE_STALE_REBIND_REQUIRED");
    const reboundFrom = typeof evidencePayload.rebound_from_revision === "string" ? evidencePayload.rebound_from_revision.trim() : "";
    if (reboundFrom !== baselineSha) throw new Error("PROFILE_UPDATE_REBOUND_FROM_REVISION_MISMATCH");
  }
  if (boundSha !== observedSha) throw new Error("PROFILE_UPDATE_BOUND_REVISION_CURRENT_MISMATCH");

  return {
    ...evidencePayload,
    // The governed caller accepts the structured contract shape, but the existing
    // runtime transport consumes the normalized SHA40 representation.
    bound_revision: boundSha,
    baseline_revision_observed: baselineSha,
    current_resolved_revision: observedSha,
    trusted_current_revision: trusted,
    revision_continuity_state: stale ? "STALE_REBOUND_CURRENT" : "CURRENT_BOUND",
    current_revision_resolved_by_caller: true,
    declared_current_revision_ignored: true,
  };
}

Deno.serve(async (req: Request) => {
  try {
    if (req.method !== "POST") return json({ outcome: "BLOCKED", code: "METHOD_NOT_ALLOWED" }, 405);
    if (!SUPABASE_URL || !SERVICE_ROLE_KEY) return json({ outcome: "BLOCKED", code: "RUNTIME_CONFIG_MISSING" }, 500);
    const identity = await requireOidc(req);
    const claims = identity.payload;
    let body: Record<string, unknown>;
    try { body = await req.json(); } catch { return json({ outcome: "BLOCKED", code: "INVALID_JSON" }, 400); }
    const caller = { method: identity.method, repository: REPOSITORY, workflow_ref: identity.workflowRef, run_id: String(claims.run_id), workflow_sha: String(claims.workflow_sha), project_id: PROJECT_ID, owner_lane: OWNER_LANE, execution_origin: EXECUTION_ORIGIN, workstream_id: WORKSTREAM_ID };

    if (body.action === "process_architect_documentary_preflight_v1") {
      if (caller.method !== UPDATE_CALLER_METHOD || identity.workflowRef !== UPDATE_WORKFLOW_REF) {
        return json({ outcome: "BLOCKED", code: "PROFILE_CREATION_PREFLIGHT_OIDC_SCOPE_DENIED", write_executed: false }, 403);
      }
      if (Object.keys(body).length !== 1) {
        return json({ outcome: "BLOCKED", code: "PROFILE_CREATE_DOCUMENTARY_INPUT_INVALID", write_executed: false }, 400);
      }
      const result = await callRuntime({
        action: "process_architect_documentary_preflight_v1",
        caller: { ...caller, method: DOCUMENTARY_CREATOR_METHOD },
      }, true);
      return json(result, result.outcome === "DOCUMENTARY_PROFILE_ROUTE_VERIFIED" ? 200 : 409);
    }

    if (body.action === "profile_creator_init_v1") {
      if (caller.method !== CUSTOMER_CALLER_METHOD) return json({ outcome: "BLOCKED", code: "PROFILE_CREATE_CALLER_NOT_ALLOWED", caller }, 403);
      const callerRequestId = typeof body.caller_request_id === "string" ? body.caller_request_id.trim() : "";
      const targetCode = typeof body.target_code === "string" ? body.target_code.trim() : "";
      const profileSlug = typeof body.profile_slug === "string" ? body.profile_slug.trim() : "";
      if (!callerRequestId || !TARGETS[targetCode] || TARGETS[targetCode] !== profileSlug) return json({ outcome: "BLOCKED", code: "CUSTOMER_PROFILE_TARGET_NOT_ALLOWED", caller }, 400);
      const result = await callRuntime({ action: "initialize_profile_creation_v1", caller_request_id: callerRequestId, target_code: targetCode, profile_slug: profileSlug, target_repo: REPOSITORY, caller });
      return json({ outcome: result.outcome ?? "BLOCKED", caller, result }, result.outcome === "INITIALIZED" ? 201 : 409);
    }

    // SALY is an exact, documentary-only create action on the existing OIDC main workflow.
    // This is NOT the Customer creation lane; do not broaden TARGETS or permissions.
    if (body.action === "saly_profile_creator_init_v1") {
      if (caller.method !== UPDATE_CALLER_METHOD || identity.workflowRef !== UPDATE_WORKFLOW_REF) {
        return json({ outcome: "BLOCKED", code: "SALY_CREATION_OIDC_SCOPE_DENIED" }, 403);
      }
      const targetCode = body.target_code;
      const profileSlug = body.profile_slug;
      const receipt = "107332ebbae4295dc76179bd5619856cb61807b91a856c080b12e1942018fb0f";
      if (targetCode !== "PERFIL-PRODUCT-DIRECTOR-SALY"
        || profileSlug !== "saly_product_director"
        || body.project_code !== "SALY"
        || body.owner_decision_sha256 !== receipt
        || body.identity_verified !== false
        || body.production_authorized !== false) {
        return json({ outcome: "BLOCKED", code: "SALY_CREATION_SCOPE_OR_DECISION_INVALID" }, 400);
      }
      const requestId = typeof body.caller_request_id === "string" ? body.caller_request_id.trim() : "";
      if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(requestId)) {
        return json({ outcome: "BLOCKED", code: "SALY_CREATION_REQUEST_ID_INVALID" }, 400);
      }
      const result = await callRuntime({
        action: "initialize_profile_creation_v1", caller_request_id: requestId,
        target_code: targetCode, profile_slug: profileSlug, target_repo: REPOSITORY,
        project_code: "SALY", owner_decision_sha256: receipt,
        identity_verified: false, production_authorized: false, caller,
      });
      return json({ outcome: result.outcome ?? "BLOCKED", caller, result },
        result.outcome === "INITIALIZED" ? 201 : 409);
    }

    if (body.action === "profile_update_init_v1") {
      if (caller.method !== UPDATE_CALLER_METHOD) return json({ outcome: "BLOCKED", code: "PROFILE_UPDATE_CALLER_NOT_ALLOWED", caller }, 403);
      const callerRequestId = typeof body.caller_request_id === "string" ? body.caller_request_id.trim().toLowerCase() : "";
      const targetCode = typeof body.target_code === "string" ? body.target_code.trim().toUpperCase() : "";
      const targetPath = typeof body.target_path === "string" ? body.target_path.trim() : "";
      const researchBaselineMode = typeof body.research_baseline_mode === "string" && body.research_baseline_mode.trim() ? body.research_baseline_mode.trim() : "NOT_REQUIRED";
      const researchBaselineContract = body.research_baseline_contract ?? null;
      if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(callerRequestId) || !/^PERFIL-[A-Z0-9][A-Z0-9-]{2,120}$/.test(targetCode) || !targetPath) {
        return json({ outcome: "BLOCKED", code: "PROFILE_UPDATE_INIT_INPUT_INVALID", caller }, 400);
      }
      if (!new Set(["NOT_REQUIRED", "PRE_RESEARCH_ALWAYS"]).has(researchBaselineMode)) return json({ outcome: "BLOCKED", code: "PROFILE_UPDATE_RESEARCH_BASELINE_MODE_INVALID", caller }, 400);
      if (researchBaselineMode === "PRE_RESEARCH_ALWAYS" && (!researchBaselineContract || typeof researchBaselineContract !== "object" || Array.isArray(researchBaselineContract))) return json({ outcome: "BLOCKED", code: "PROFILE_UPDATE_RESEARCH_BASELINE_CONTRACT_REQUIRED", caller }, 400);
      if (researchBaselineMode === "NOT_REQUIRED" && researchBaselineContract !== null) return json({ outcome: "BLOCKED", code: "PROFILE_UPDATE_RESEARCH_BASELINE_CONTRACT_FORBIDDEN", caller }, 400);
      const result = await callRuntime({
        action: "initialize_profile_update_v1",
        caller_request_id: callerRequestId,
        target_code: targetCode,
        target_path: targetPath,
        target_repo: REPOSITORY,
        research_baseline_mode: researchBaselineMode,
        research_baseline_contract: researchBaselineContract,
        caller,
      });
      return json({ outcome: result.outcome ?? "BLOCKED", caller, result }, result.outcome === "INITIALIZED" ? 201 : 409);
    }
    if (body.action === "profile_operation_next_step_v1") {
      const executionId = typeof body.execution_id === "string" ? body.execution_id.trim() : "";
      if (!executionId) return json({ outcome: "BLOCKED", code: "PROFILE_OPERATION_EXECUTION_ID_INVALID", caller }, 400);
      if (Object.hasOwn(body, "component_readback")) {
        const start = performance.now();
        const result = await callRuntime({
          action: "next_profile_operation_step_v1", execution_id: executionId, caller,
          component_readback: body.component_readback,
        }, true);
        const ok = result.outcome === "COMPONENT_READBACK_READY";
        return json({
          outcome: result.outcome ?? "BLOCKED", caller, result,
          transport: { runtime_requests: 1, gateway_ms: Math.round((performance.now() - start) * 100) / 100 },
        }, ok ? 200 : 409);
      }
      const result = await callRuntime({ action: "next_profile_operation_step_v1", execution_id: executionId, caller });
      return json({ outcome: result.outcome ?? "BLOCKED", caller, result }, 200);
    }

    if (body.action === "profile_creator_record_step_v1" || body.action === "profile_operation_record_step_v1") {
      const executionId = typeof body.execution_id === "string" ? body.execution_id.trim() : "";
      const stepId = typeof body.step_id === "string" ? body.step_id.trim() : "";
      const evidenceRef = typeof body.evidence_ref === "string" ? body.evidence_ref.trim() : "";
      const evidencePayload = body.evidence_payload && typeof body.evidence_payload === "object" && !Array.isArray(body.evidence_payload) ? body.evidence_payload as Record<string, unknown> : null;
      if (!executionId || !stepId || !evidenceRef || !evidencePayload) return json({ outcome: "BLOCKED", code: "PROFILE_OPERATION_STEP_INPUT_INVALID", caller }, 400);
      const current = await callRuntime({ action: "next_profile_operation_step_v1", execution_id: executionId, caller });
      const expectedStepId = current?.snapshot?.next_step?.step_id ?? null;
      if (expectedStepId !== stepId) return json({ outcome: "BLOCKED", code: "PROFILE_OPERATION_STEP_NOT_CURRENT", expected_step_id: expectedStepId, requested_step_id: stepId, caller }, 409);
      const governedEvidence = await enrichUpdatePrewriteEvidence(current, stepId, evidencePayload);
      const result = await callRuntime({ action: "record_profile_operation_step_v1", execution_id: executionId, step_id: stepId, evidence_ref: evidenceRef, evidence_payload: governedEvidence, caller });
      return json({ outcome: result.outcome ?? "BLOCKED", caller, result }, result.outcome === "STEP_RECORDED" ? 200 : 409);
    }

    if (body.action === "profile_creator_record_batch_v1" || body.action === "profile_operation_record_batch_v1") {
      const executionId = typeof body.execution_id === "string" ? body.execution_id.trim() : "";
      const validation = validateProfileOperationBatch(body.steps);
      if (!executionId) return json({ outcome: "BLOCKED", code: "PROFILE_OPERATION_BATCH_EXECUTION_ID_INVALID", caller }, 400);
      if (!validation.ok) return json({ outcome: "BLOCKED", code: validation.code, caller }, 400);
      const receipts: Record<string, unknown>[] = [];
      for (const step of validation.steps) {
        const current = await callRuntime({ action: "next_profile_operation_step_v1", execution_id: executionId, caller });
        const expectedStepId = current?.snapshot?.next_step?.step_id ?? null;
        if (expectedStepId !== step.step_id) return json({ ...batchOutcome(receipts.length, validation.steps.length, step.step_id), code: "PROFILE_OPERATION_BATCH_STEP_NOT_CURRENT", expected_step_id: expectedStepId, caller, execution_id: executionId, receipts }, 409);
        const governedEvidence = await enrichUpdatePrewriteEvidence(current, step.step_id, step.evidence_payload);
        const result = await callRuntime({ action: "record_profile_operation_step_v1", execution_id: executionId, step_id: step.step_id, evidence_ref: step.evidence_ref, evidence_payload: governedEvidence, caller });
        receipts.push({ step_id: step.step_id, outcome: result.outcome ?? "BLOCKED", operation_code: result.operation_code ?? current?.snapshot?.operation_code ?? null, result });
        if (result.outcome !== "STEP_RECORDED") return json({ ...batchOutcome(receipts.length - 1, validation.steps.length, step.step_id), caller, execution_id: executionId, receipts }, 409);
      }
      return json({ ...batchOutcome(receipts.length, validation.steps.length), caller, execution_id: executionId, receipts }, 200);
    }

    return json({ outcome: "BLOCKED", code: "ACTION_NOT_ALLOWED", caller }, 400);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    console.error(message.replace(/Bearer\s+\S+/g, "Bearer [REDACTED]"));
    return json({ outcome: "BLOCKED", code: message.slice(0, 1000) }, message.startsWith("OIDC_") ? 401 : 409);
  }
});
