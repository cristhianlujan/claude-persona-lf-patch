import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { measuredInputs, evaluateBuild, mode as measuredMode } from "./profile_differential.ts";
import { resolveProfileRequiredSteps } from "./required_profile_steps.ts";
import { verifyGithubReadback, verifyGithubWrite } from "./verified_write_evidence.ts";
import { verifyEvolutionProofRun, verifyScopeExpansionDecision, readScopeExpansionSources, verifyScopeExpansionQualification } from "./verified_proof_evidence.ts";
import { RECONCILE_RESOLVER, verifyPostMergeReconcile, profileContinuity, continuityNextGate } from "./verified_reconcile_evidence.ts";
import { DOCUMENTARY_CREATOR_METHOD, verifyProcessArchitectPreflight } from "./process_architect_preflight.ts";
import { buildReuseEvidence, publicReuseView, withTransportTelemetry, updateCandidate, updateReusePinned } from "./harness_reuse.ts";
import { typedRefusal, typedRejection } from "./harness_typed.ts";
import { parseContextRead, readContext, readContextIndex } from "./harness_context.ts";
import { acquireCreatorLease, creatorLeaseOwner, durableView, leasedRecorderArgs, LEASED_RECORDER_RPC, releaseCreatorLease } from "./harness_durable.ts";

const ENDPOINT_VERSION = "v22-profile-update-server-trust-context";
const SUPABASE_URL = Deno.env.get("SUPABASE_URL")?.trim() ?? "";
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")?.trim() ?? "";
const REPOSITORY = "cristhianlujan/claude-persona-lf-patch";
const LEGACY_CALLER_METHOD = "GITHUB_ACTIONS_OIDC_EXACT_PROFILE_GOV_V1";
const LEGACY_WORKFLOW = `${REPOSITORY}/.github/workflows/lf-profiles-governance-caller.yml@refs/heads/governance/profiles-unblock-secure-caller-20260901`;
const CUSTOMER_CALLER_METHOD = "GITHUB_ACTIONS_OIDC_EXACT_PROFILE_CREATOR_CUSTOMER_V1";
const CUSTOMER_WORKFLOW = `${REPOSITORY}/.github/workflows/lf-customer-profile-creator-governance-caller.yml@refs/heads/lf/profiles/profile-creator-customer-caller-20260902`;
const UPDATE_CALLER_METHOD = "GITHUB_ACTIONS_OIDC_EXACT_PROFILE_UPDATE_V1";
const UPDATE_WORKFLOW = `${REPOSITORY}/.github/workflows/lf-customer-profile-creator-governance-caller.yml@refs/heads/main`;
const PROFILE_OPERATIONS = new Set(["CREACION_PERFIL_LF", "ACTUALIZACION_PERFIL_LF"]);
const SHA40 = /^[0-9a-f]{40}$/;
const TRUST_FIELDS = new Set([
  "verified_update_inputs",
  "profile_continuity",
  "trusted_current_revision",
  "current_revision_resolved_by_caller",
  "declared_current_revision_ignored",
  "server_trust_context_valid",
  "server_trust_context_source",
  "server_trust_context",
  "scope_expansion_context",
  "scope_expansion_qualification",
]);

function headers(): HeadersInit {
  return { "content-type": "application/json; charset=utf-8", "cache-control": "no-store", "x-content-type-options": "nosniff" };
}
function json(body: unknown, status: number): Response { return new Response(JSON.stringify(body), { status, headers: headers() }); }
function constantTimeEqual(left: string, right: string): boolean {
  const a = new TextEncoder().encode(left), b = new TextEncoder().encode(right);
  let diff = a.length ^ b.length;
  for (let i = 0, size = Math.max(a.length, b.length); i < size; i++) diff |= (a[i % Math.max(a.length, 1)] ?? 0) ^ (b[i % Math.max(b.length, 1)] ?? 0);
  return diff === 0;
}
function requireServiceRole(req: Request): Response | null {
  if (!SERVICE_ROLE_KEY) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "SERVICE_ROLE_SECRET_UNAVAILABLE" }, 500);
  const received = (req.headers.get("authorization") ?? "").match(/^Bearer\s+(.+)$/i)?.[1]?.trim() ?? "";
  return received && constantTimeEqual(received, SERVICE_ROLE_KEY) ? null : json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "SERVICE_ROLE_REQUIRED" }, 403);
}

type Caller = { method?: unknown; repository?: unknown; workflow_ref?: unknown; run_id?: unknown; workflow_sha?: unknown };
type ValidCaller = { method: string; repository: string; workflow_ref: string; run_id: string; workflow_sha: string };
function validateCaller(value: unknown, documentaryPreflight = false): { ok: true; caller: ValidCaller } | { ok: false; code: string } {
  if (!value || typeof value !== "object") return { ok: false, code: "GOVERNED_CALLER_MISSING" };
  const c = value as Caller;
  if (c.repository !== REPOSITORY) return { ok: false, code: "GOVERNED_CALLER_REPOSITORY_INVALID" };
  const method = typeof c.method === "string" ? c.method : "";
  const workflow = typeof c.workflow_ref === "string" ? c.workflow_ref : "";
  if (!(
    (method === LEGACY_CALLER_METHOD && workflow === LEGACY_WORKFLOW) ||
    (method === CUSTOMER_CALLER_METHOD && workflow === CUSTOMER_WORKFLOW) ||
    (method === UPDATE_CALLER_METHOD && workflow === UPDATE_WORKFLOW) ||
    (documentaryPreflight && method === DOCUMENTARY_CREATOR_METHOD && workflow === UPDATE_WORKFLOW)
  )) return { ok: false, code: "GOVERNED_CALLER_WORKFLOW_INVALID" };
  if (typeof c.run_id !== "string" || !/^\d+$/.test(c.run_id)) return { ok: false, code: "GOVERNED_CALLER_RUN_ID_INVALID" };
  if (typeof c.workflow_sha !== "string" || !SHA40.test(c.workflow_sha)) return { ok: false, code: "GOVERNED_CALLER_SHA_INVALID" };
  return { ok: true, caller: { method, repository: REPOSITORY, workflow_ref: workflow, run_id: c.run_id, workflow_sha: c.workflow_sha } };
}

async function request(path: string, init: RequestInit): Promise<{ status: number; payload: any }> {
  const response = await fetch(`${SUPABASE_URL}${path}`, {
    ...init,
    headers: { authorization: `Bearer ${SERVICE_ROLE_KEY}`, apikey: SERVICE_ROLE_KEY, "content-type": "application/json", ...(init.headers ?? {}) },
    signal: AbortSignal.timeout(30000),
  });
  const text = await response.text();
  let payload: any;
  try { payload = text ? JSON.parse(text) : null; } catch { payload = { raw: text.slice(0, 1000) }; }
  return { status: response.status, payload };
}
async function rpc(name: string, args: Record<string, unknown>): Promise<any> {
  const r = await request(`/rest/v1/rpc/${name}`, { method: "POST", body: JSON.stringify(args) });
  if (r.status < 200 || r.status >= 300) throw new Error(`RPC_${name}_${r.status}:${JSON.stringify(r.payload).slice(0, 1000)}`);
  return r.payload;
}
async function one(path: string, label: string): Promise<any | null> {
  const r = await request(path, { method: "GET" });
  if (r.status !== 200) throw new Error(`${label}_${r.status}:${JSON.stringify(r.payload).slice(0, 800)}`);
  return Array.isArray(r.payload) && r.payload.length ? r.payload[0] : null;
}
async function rows(path: string, label: string): Promise<any[]> {
  const r = await request(path, { method: "GET" });
  if (r.status !== 200) throw new Error(`${label}_${r.status}:${JSON.stringify(r.payload).slice(0, 800)}`);
  return Array.isArray(r.payload) ? r.payload : [];
}
async function execution(id: string): Promise<any | null> {
  return one(`/rest/v1/lf_operation_execution?execution_id=eq.${encodeURIComponent(id)}&select=execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,created_at,updated_at`, "EXECUTION_READ");
}
async function initStep(id: string): Promise<any | null> {
  return one(`/rest/v1/lf_operation_execution_steps?execution_id=eq.${encodeURIComponent(id)}&step_order=eq.0&step_id=eq.init_execution&select=execution_id,step_order,step_id,status,evidence_ref,evidence_payload`, "INIT_STEP_READ");
}
function baselineObservation(recorded: any[]): Record<string, unknown> | null {
  const row = recorded.find((r: any) => r.step_id === "baseline_read");
  if (!row) return null;
  const payload = row.evidence_payload && typeof row.evidence_payload === "object" && !Array.isArray(row.evidence_payload) ? row.evidence_payload : {};
  const baselineRevision = typeof payload.baseline_revision === "string" ? payload.baseline_revision.trim() : "";
  return { step_id: "baseline_read", status: row.status ?? null, evidence_ref: row.evidence_ref ?? null, observed_at: row.observed_at ?? null, baseline_revision: baselineRevision };
}
async function operationSnapshot(ex: any, discoverUpdateReuse = true): Promise<any> {
  const op = String(ex.operation_code ?? "");
  if (!PROFILE_OPERATIONS.has(op) || ex.target_type !== "PERFIL") throw new Error("PROFILE_OPERATION_NOT_SUPPORTED");
  const [steps, recorded, contracts, bindings, policies] = await Promise.all([
    rows(`/rest/v1/lf_operation_steps?operation_code=eq.${encodeURIComponent(op)}&active=eq.true&select=step_order,execution_order,step_id,required,evidence_required&order=execution_order.asc`, "OP_STEPS_READ"),
    rows(`/rest/v1/lf_operation_execution_steps?execution_id=eq.${encodeURIComponent(ex.execution_id)}&select=step_order,step_id,status,evidence_ref,evidence_payload,observed_at&order=step_order.asc`, "RECORDED_STEPS_READ"),
    rows(`/rest/v1/lf_operation_step_contracts?operation_code=eq.${encodeURIComponent(op)}&select=step_id,step_order,execution_order,status,resolver_ref,required_evidence_keys,next_if_pass,next_if_blocked,blocking_code`, "STEP_CONTRACTS_READ"),
    rows(`/rest/v1/lf_operation_step_judge_bindings?operation_code=eq.${encodeURIComponent(op)}&status=eq.ACTIVE_ENFORCEMENT&select=step_id,step_order,judge_code,clean_result_value,blocked_result_value,return_result_value,required_evidence_keys`, "JUDGE_BINDINGS_READ"),
    rows(`/rest/v1/v_lf_operation_policy_snapshot?operation_code=eq.${encodeURIComponent(op)}&select=*`, "POLICY_SNAPSHOT_READ"),
  ]);
  const effectiveRequiredSteps = resolveProfileRequiredSteps(op, steps, ex.manifest, recorded);
  const rec = new Map(recorded.map((r: any) => [r.step_id, r]));
  const contractsBy = new Map(contracts.map((r: any) => [r.step_id, r]));
  const bindingsBy = new Map(bindings.map((r: any) => [r.step_id, r]));
  const recordedStepIsClean = (stepId: string): boolean => {
    const row = rec.get(stepId), binding = bindingsBy.get(stepId);
    return Boolean(row && binding && row.status === binding.clean_result_value);
  };
  let next: any = null;
  for (const s of effectiveRequiredSteps) {
    if (recordedStepIsClean(s.step_id)) continue;
    const c = contractsBy.get(s.step_id), b = bindingsBy.get(s.step_id);
    if (!c || !b) throw new Error(`PROFILE_OPERATION_STEP_CONTRACT_OR_JUDGE_MISSING:${s.step_id}`);
    next = { step_id: s.step_id, step_order: s.step_order, execution_order: s.execution_order, resolver_ref: c.resolver_ref, required_evidence_keys: b.required_evidence_keys ?? c.required_evidence_keys ?? [], judge_code: b.judge_code, clean_result_value: b.clean_result_value, blocked_result_value: b.blocked_result_value, return_result_value: b.return_result_value, next_if_pass: c.next_if_pass, next_if_blocked: c.next_if_blocked };
    break;
  }
  // Adaptive Harness pilot: the database decides; a failed lookup only hides the candidate (never blocks the step).
  if (op === "CREACION_PERFIL_LF" && next) {
    let candidate: unknown = null;
    try { candidate = await rpc("lf_harness_reuse_candidate_v1", { p_execution_id: ex.execution_id, p_step_id: next.step_id }); } catch { candidate = null; }
    next.reuse_candidate = publicReuseView(candidate);
  }
  if (discoverUpdateReuse && next && updateReusePinned(ex)) {
    const match = await updateCandidate(ex.execution_id, next.step_id, rpc);
    if (match) next.reuse_candidate = match.view;
  }
  const updateResumeReadback = op === "ACTUALIZACION_PERFIL_LF" ? {
    ...(next?.step_id === "report_output" && recordedStepIsClean("post_merge_reconcile") ? {
      continuity_next_gate: continuityNextGate(rec.get("post_merge_reconcile")?.evidence_payload),
    } : {}),
    verified_clean_step_refs: Object.fromEntries(effectiveRequiredSteps
      .filter((s: any) => recordedStepIsClean(s.step_id) && contractsBy.get(s.step_id)?.status === "ACTIVE_ENFORCEMENT")
      .map((s: any) => [s.step_id, { evidence_ref: rec.get(s.step_id)?.evidence_ref, execution_order: s.execution_order }]))
  } : {};
  return { ...updateResumeReadback, operation_code: op, target_code: ex.target_code, target_path: ex.target_path, execution_status: ex.status, execution_updated_at: ex.updated_at, declared_step_count: steps.length, recorded_step_count: recorded.length, remaining_required_count: effectiveRequiredSteps.filter((s: any) => !recordedStepIsClean(s.step_id)).length, baseline_observation: op === "ACTUALIZACION_PERFIL_LF" ? baselineObservation(recorded) : null, next_step: next, policies };
}

function stripCallerTrust(evidence: Record<string, unknown>): Record<string, unknown> {
  return Object.fromEntries(Object.entries(evidence).filter(([k]) => !TRUST_FIELDS.has(k)));
}
async function githubJson(url: string, label: string): Promise<any> {
  const r = await fetch(url, { headers: { accept: "application/vnd.github+json", "user-agent": "lf-profile-operation-runtime-v22" }, signal: AbortSignal.timeout(15000) });
  if (!r.ok) throw new Error(`${label}_${r.status}`);
  return await r.json();
}
function safeUpdateTargetPath(value: unknown): string {
  const path = typeof value === "string" ? value.trim().replace(/^\/+/, "") : "";
  if (!path || path.length > 500 || path.includes("..") || path.includes("\\") || path.includes("\0") || path.includes(":") || !path.startsWith("profiles/")) {
    throw new Error("PROFILE_UPDATE_TARGET_PATH_INVALID");
  }
  return path;
}
async function sha256Hex(value: string): Promise<string> {
  const bytes = new TextEncoder().encode(value);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest)).map((b) => b.toString(16).padStart(2, "0")).join("");
}
type ResearchBaselinePolicy = { mode: "NOT_REQUIRED" | "PRE_RESEARCH_ALWAYS"; contract: Record<string, unknown> | null };

function canonicalJson(value: unknown): string {
  if (value === null || typeof value !== "object") return JSON.stringify(value);
  if (Array.isArray(value)) return "[" + value.map((item) => canonicalJson(item)).join(",") + "]";
  const obj = value as Record<string, unknown>;
  return "{" + Object.keys(obj).sort().map((key) => JSON.stringify(key) + ":" + canonicalJson(obj[key])).join(",") + "}";
}

function nonEmptyStringArray(value: unknown): value is string[] {
  return Array.isArray(value) && value.length > 0 && value.every((item) => typeof item === "string" && item.trim().length > 0);
}

function validateResearchBaselinePolicy(modeValue: unknown, contractValue: unknown): ResearchBaselinePolicy {
  const mode = typeof modeValue === "string" && modeValue.trim() ? modeValue.trim() : "NOT_REQUIRED";
  if (mode !== "NOT_REQUIRED" && mode !== "PRE_RESEARCH_ALWAYS") throw new Error("PROFILE_UPDATE_RESEARCH_BASELINE_MODE_INVALID");
  if (mode === "NOT_REQUIRED") {
    if (contractValue !== undefined && contractValue !== null) throw new Error("PROFILE_UPDATE_RESEARCH_BASELINE_CONTRACT_FORBIDDEN");
    return { mode, contract: null };
  }
  if (!contractValue || typeof contractValue !== "object" || Array.isArray(contractValue)) throw new Error("PROFILE_UPDATE_RESEARCH_BASELINE_CONTRACT_REQUIRED");
  const contract = contractValue as Record<string, unknown>;
  if (contract.contract_version !== "PROFILE_RESEARCH_BASELINE_BINDING_V1" || typeof contract.capture_stage !== "string" || !contract.capture_stage.trim() || contract.profile_validator_binding !== "PROFILE_OUTPUT_VALIDATOR_BOUND_V1") throw new Error("PROFILE_UPDATE_RESEARCH_BASELINE_CONTRACT_INVALID");
  const snapshotSchema = contract.snapshot_schema;
  if (!snapshotSchema || typeof snapshotSchema !== "object" || Array.isArray(snapshotSchema) || new TextEncoder().encode(JSON.stringify(snapshotSchema)).length > 12000) throw new Error("PROFILE_UPDATE_RESEARCH_BASELINE_SNAPSHOT_SCHEMA_INVALID");
  const bindings = contract.snapshot_binding_paths;
  if (!bindings || typeof bindings !== "object" || Array.isArray(bindings)) throw new Error("PROFILE_UPDATE_RESEARCH_BASELINE_BINDINGS_INVALID");
  const allowed = new Set(["input_digest", "profile_source_digest", "evidence_refs", "capture_stage"]);
  const seenPaths = new Set<string>();
  for (const [source, rawPath] of Object.entries(bindings as Record<string, unknown>)) {
    if (!allowed.has(source) || !nonEmptyStringArray(rawPath) || rawPath.length > 12) throw new Error("PROFILE_UPDATE_RESEARCH_BASELINE_BINDINGS_INVALID");
    const key = canonicalJson(rawPath);
    if (seenPaths.has(key)) throw new Error("PROFILE_UPDATE_RESEARCH_BASELINE_BINDING_PATH_DUPLICATE");
    seenPaths.add(key);
  }
  if (!nonEmptyStringArray(contract.output_snapshot_path) || !nonEmptyStringArray(contract.output_digest_path)) throw new Error("PROFILE_UPDATE_RESEARCH_BASELINE_OUTPUT_PATH_INVALID");
  return { mode: "PRE_RESEARCH_ALWAYS", contract };
}
async function deriveServerTrust(ex: any, before: any, evidence: Record<string, unknown>): Promise<{ ok: true; evidence: Record<string, unknown> } | { ok: false; code: string }> {
  const baseline = typeof before?.baseline_observation?.baseline_revision === "string" ? before.baseline_observation.baseline_revision.trim().toLowerCase() : "";
  if (!SHA40.test(baseline)) return { ok: false, code: "PROFILE_UPDATE_BASELINE_OBSERVATION_REQUIRED" };
  const targetPath = typeof ex.target_path === "string" ? ex.target_path.trim() : "";
  if (!targetPath) return { ok: false, code: "PROFILE_UPDATE_EXECUTION_TARGET_PATH_REQUIRED" };
  const ref = await githubJson(`https://api.github.com/repos/${REPOSITORY}/git/ref/heads/main`, "GITHUB_MAIN_REF");
  const current = typeof ref?.object?.sha === "string" ? ref.object.sha.toLowerCase() : "";
  if (!SHA40.test(current)) return { ok: false, code: "PROFILE_UPDATE_CURRENT_REVISION_UNRESOLVED" };
  const encodedPath = targetPath.split("/").map(encodeURIComponent).join("/");
  const target = await githubJson(`https://api.github.com/repos/${REPOSITORY}/contents/${encodedPath}?ref=${current}`, "GITHUB_TARGET_BLOB");
  if (Array.isArray(target)) return { ok: false, code: "PROFILE_UPDATE_EXACT_TARGET_FILE_REQUIRED" };
  const blob = typeof target?.sha === "string" ? target.sha.toLowerCase() : "";
  if (!SHA40.test(blob)) return { ok: false, code: "PROFILE_UPDATE_CURRENT_TARGET_BLOB_UNRESOLVED" };
  const bound = typeof evidence.bound_revision === "string" ? evidence.bound_revision.trim().toLowerCase() : "";
  if (!SHA40.test(bound)) return { ok: false, code: "PROFILE_UPDATE_BOUND_REVISION_STRUCTURED_REQUIRED" };
  if (evidence.execution_bound_to_target_before_change !== true) return { ok: false, code: "PROFILE_UPDATE_EXECUTION_BINDING_REQUIRED" };
  const stale = baseline !== current;
  if (bound !== current) return { ok: false, code: "PROFILE_UPDATE_BOUND_REVISION_CURRENT_MISMATCH" };
  if (stale) {
    if (evidence.reread_performed !== true) return { ok: false, code: "PROFILE_UPDATE_STALE_REREAD_REQUIRED" };
    if (evidence.rebind_performed !== true) return { ok: false, code: "PROFILE_UPDATE_STALE_REBIND_REQUIRED" };
    if (String(evidence.rebound_from_revision ?? "").toLowerCase() !== baseline) return { ok: false, code: "PROFILE_UPDATE_REBOUND_FROM_REVISION_MISMATCH" };
  }
  const continuity = stale ? "STALE_REBOUND_CURRENT" : "CURRENT_BOUND";
  const clean = stripCallerTrust(evidence);
  const assertions = [
    "execution_id_matches_current_execution",
    "target_code_matches_execution_target",
    "target_path_matches_execution_target",
    "execution_bound_to_target_before_change_is_true",
    "bound_revision_is_structured",
    "bound_revision_matches_current_resolved_revision",
    "stale_revision_has_reread_and_explicit_rebind_when_applicable",
    "required_exact_target_identity_fields_match_target_type",
  ];
  return { ok: true, evidence: { ...clean, execution_id: ex.execution_id, target_code: ex.target_code, target_path: targetPath, bound_revision: bound, execution_bound_to_target_before_change: true, assertions_checked: assertions, hard_fails_checked: [], server_trust_context_valid: true, server_trust_context_source: "run-creacion-perfil-lf", server_trust_context: { resolver: "GITHUB_PUBLIC_API_EXACT_REF_V1", repository: REPOSITORY, ref: "main", revision_sha: current, target_path: targetPath, target_blob_sha: blob, baseline_revision: baseline, bound_revision: bound, continuity_state: continuity, observed_at: new Date().toISOString() } } };
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "METHOD_NOT_ALLOWED" }, 405);
  if (!SUPABASE_URL || !SERVICE_ROLE_KEY) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "RUNTIME_CONFIG_MISSING" }, 500);
  const auth = requireServiceRole(req); if (auth) return auth;
  try {
    let body: Record<string, unknown>;
    try { body = await req.json(); } catch { return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "INVALID_JSON" }, 400); }
    const documentaryPreflight = body.action === "process_architect_documentary_preflight_v1";
    const cv = validateCaller(body.caller, documentaryPreflight); if (!cv.ok) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: cv.code }, 403);
    const caller = cv.caller;

    if (documentaryPreflight) {
      if (Object.keys(body).length !== 2) {
        return json({ outcome: "BLOCKED", code: "PROFILE_CREATE_DOCUMENTARY_INPUT_INVALID", write_executed: false }, 400);
      }
      const result = await verifyProcessArchitectPreflight(
        caller,
        (path, label) => githubJson(`https://api.github.com/repos/${REPOSITORY}${path}`, label),
        (verified, targetCode, targetPath) => rpc("lf_router_governed_caller_route_v1", {
          p_caller: verified,
          p_target_code: targetCode,
          p_target_path: targetPath,
        }),
      );
      return json(result, result.outcome === "DOCUMENTARY_PROFILE_ROUTE_VERIFIED" ? 200 : 409);
    }

    if (body.action === "initialize_profile_update_v1") {
      if (caller.method !== UPDATE_CALLER_METHOD || caller.workflow_ref !== UPDATE_WORKFLOW) {
        return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "PROFILE_UPDATE_CALLER_NOT_ALLOWED" }, 403);
      }
      const requestId = typeof body.caller_request_id === "string" ? body.caller_request_id.trim().toLowerCase() : "";
      const targetCode = typeof body.target_code === "string" ? body.target_code.trim().toUpperCase() : "";
      const targetRepo = typeof body.target_repo === "string" ? body.target_repo.trim() : "";
      let targetPath = "";
      try { targetPath = safeUpdateTargetPath(body.target_path); }
      catch { return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "PROFILE_UPDATE_TARGET_PATH_INVALID" }, 400); }
      if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(requestId) || !/^PERFIL-[A-Z0-9][A-Z0-9-]{2,120}$/.test(targetCode) || targetRepo !== REPOSITORY) {
        return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "PROFILE_UPDATE_INPUT_INVALID" }, 400);
      }

      let researchBaselinePolicy: ResearchBaselinePolicy;
      try {
        researchBaselinePolicy = validateResearchBaselinePolicy(body.research_baseline_mode, body.research_baseline_contract);
      } catch (error) {
        const code = error instanceof Error ? error.message : "PROFILE_UPDATE_RESEARCH_BASELINE_POLICY_INVALID";
        return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code }, 400);
      }
      // ACT-0001 does not accept a mutation target from caller hints or plain text. A registered governed caller
      // (public.lf_router_governed_callers) enters through the Router, which validates the OIDC identity against
      // the registry and re-derives the route through the semantic-resume gates.
      const governed = await rpc("lf_router_governed_caller_route_v1", {
        p_caller: caller,
        p_target_code: targetCode,
        p_target_path: targetPath,
      });
      const router = governed?.router_result;
      if (
        governed?.status !== "ROUTER_REDERIVED" ||
        governed?.downstream_execution_allowed !== false ||
        router?.status !== "READY_TO_EXECUTE" ||
        router?.operation_code !== "ACTUALIZACION_PERFIL_LF" ||
        router?.action_code !== "PROFILE_UPDATE" ||
        router?.next_step?.step_id !== "init_execution" ||
        !/^[0-9a-f]{64}$/.test(String(governed?.semantic_receipt_sha256 ?? ""))
      ) {
        return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "ROUTER_UPDATE_NOT_AUTHORIZED", router: governed }, 409);
      }

      const asset = await one(
        `/rest/v1/lf_activos?codigo_activo=eq.${encodeURIComponent(targetCode)}&select=codigo_activo,tipo_activo,ruta_esperada,archived_at&limit=1`,
        "PROFILE_UPDATE_ASSET_READ",
      );
      const rootPath = typeof asset?.ruta_esperada === "string" ? asset.ruta_esperada.replace(/\/+$/, "").replace(/\/SKILL\.md$/, "") : "";
      if (!asset || asset.tipo_activo !== "PERFIL" || asset.archived_at || !rootPath || !(targetPath === rootPath || targetPath.startsWith(`${rootPath}/`))) {
        return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "PROFILE_UPDATE_TARGET_NOT_OWNED_BY_PROFILE" }, 409);
      }
      if (targetPath === rootPath) {
        return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "PROFILE_UPDATE_EXACT_TARGET_FILE_REQUIRED" }, 409);
      }

      const mainRef = await githubJson(`https://api.github.com/repos/${REPOSITORY}/git/ref/heads/main`, "GITHUB_MAIN_REF");
      const mainSha = typeof mainRef?.object?.sha === "string" ? mainRef.object.sha.toLowerCase() : "";
      if (!SHA40.test(mainSha)) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "PROFILE_UPDATE_CURRENT_REVISION_UNRESOLVED" }, 409);
      const encodedTarget = targetPath.split("/").map(encodeURIComponent).join("/");
      const target = await githubJson(`https://api.github.com/repos/${REPOSITORY}/contents/${encodedTarget}?ref=${mainSha}`, "GITHUB_TARGET_BLOB");
      const targetBlobSha = !Array.isArray(target) && typeof target?.sha === "string" ? target.sha.toLowerCase() : "";
      if (!SHA40.test(targetBlobSha)) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "PROFILE_UPDATE_CURRENT_TARGET_BLOB_UNRESOLVED" }, 409);

      const id = `EXEC-ACTUALIZACION-PERFIL-LF-OIDC-${requestId}`;
      const manifest = {
        schema_version: 1,
        router: "ACT-0001",
        governed_caller_method: caller.method,
        caller_repository: caller.repository,
        caller_workflow_ref: caller.workflow_ref,
        caller_run_id: caller.run_id,
        caller_workflow_sha: caller.workflow_sha,
        router_governed_caller_code: governed.caller_code,
        router_semantic_receipt_sha256: governed.semantic_receipt_sha256,
        router_semantic_request: governed.semantic_request,
        runtime_write_executed: false,
        github_write_executed: false,
        production_authorized: false,
        automatic_runtime_promotion: false,
        target_root_path: rootPath,
        initial_main_revision: mainSha,
        initial_target_blob_sha: targetBlobSha,
        research_baseline_mode: researchBaselinePolicy.mode,
        ...(researchBaselinePolicy.contract ? { research_baseline_contract: researchBaselinePolicy.contract } : {}),
      };
      const requestSha = await sha256Hex(canonicalJson({
        operation_code: "ACTUALIZACION_PERFIL_LF",
        execution_id: id,
        target_code: targetCode,
        target_repo: REPOSITORY,
        target_path: targetPath,
        caller_method: caller.method,
        caller_workflow_ref: caller.workflow_ref,
        research_baseline_mode: researchBaselinePolicy.mode,
        research_baseline_contract: researchBaselinePolicy.contract,
      }));
      const begun = await rpc("lf_profile_update_begin_v1", {
        p_execution_id: id,
        p_target_code: targetCode,
        p_target_repo: REPOSITORY,
        p_target_path: targetPath,
        p_request_sha256: requestSha,
        p_idempotency_key: `profile-update:${requestId}`,
        p_actor_execution_id: id,
        p_manifest: manifest,
      });
      const ex = await execution(id);
      if (!ex || ex.operation_code !== "ACTUALIZACION_PERFIL_LF" || ex.target_code !== targetCode || ex.target_path !== targetPath || ex.status !== "IN_PROGRESS") {
        return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "PROFILE_UPDATE_BEGIN_READBACK_FAILED", begun }, 409);
      }
      const snapshot = await operationSnapshot(ex);
      return json({
        outcome: "INITIALIZED",
        endpoint_version: ENDPOINT_VERSION,
        replay: begun?.result === "REPLAY_EXISTING_EXECUTION",
        execution: ex,
        snapshot,
        begin_result: begun,
        write_executed: false,
        github_write_executed: false,
        next_gate: snapshot?.next_step?.step_id ?? "router",
        research_baseline_mode: researchBaselinePolicy.mode,
        research_baseline_contract: researchBaselinePolicy.contract,
      }, begun?.result === "REPLAY_EXISTING_EXECUTION" ? 200 : 201);
    }

    if (body.action === "next_profile_operation_step_v1") {
      const id = typeof body.execution_id === "string" ? body.execution_id.trim() : "";
      if (!id || id.length > 180) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "EXECUTION_ID_INVALID" }, 400);
      const ex = await execution(id);
      if (!ex || ex.target_type !== "PERFIL" || ex.target_repo !== REPOSITORY || !PROFILE_OPERATIONS.has(ex.operation_code)) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "PROFILE_OPERATION_EXECUTION_IDENTITY_MISMATCH" }, 409);
      const snapshot = await operationSnapshot(ex);
      // Adaptive Harness context: index first for the Creator's next step; evidence is read on demand (logged).
      const contextIndex = ex.operation_code === "CREACION_PERFIL_LF" && snapshot.next_step ? await readContextIndex(rpc, id, snapshot.next_step.step_id) : null;
      return json({ outcome: snapshot.next_step ? "NEXT_STEP_RESOLVED" : "NO_REQUIRED_STEP_REMAINING", endpoint_version: ENDPOINT_VERSION, execution_id: id, snapshot, ...(contextIndex ? { context_index: contextIndex } : {}), write_executed: false }, 200);
    }
    if (body.action === "harness_context_read_v1") {
      const id = typeof body.execution_id === "string" ? body.execution_id.trim() : "";
      const parsed = parseContextRead(body);
      if (!id || id.length > 180 || !parsed.ok) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: parsed.ok ? "EXECUTION_ID_INVALID" : parsed.code }, 400);
      const ex = await execution(id);
      if (!ex || ex.target_type !== "PERFIL" || ex.target_repo !== REPOSITORY || ex.operation_code !== "CREACION_PERFIL_LF") return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "PROFILE_OPERATION_EXECUTION_IDENTITY_MISMATCH" }, 409);
      // Reads are attributed to the step being built now, so the log reflects what that step consumed.
      const snapshot = await operationSnapshot(ex);
      if (snapshot.next_step?.step_id !== parsed.req.for_step_id) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "PROFILE_OPERATION_STEP_NOT_CURRENT", expected_step: snapshot.next_step?.step_id ?? null, requested_step: parsed.req.for_step_id }, 409);
      const read = await readContext(rpc, id, parsed.req);
      return json({ outcome: read.status === "OK" ? "CONTEXT_READ" : "BLOCKED", endpoint_version: ENDPOINT_VERSION, execution_id: id, context: read, write_executed: false }, read.status === "OK" ? 200 : 409);
    }

    if (body.action === "record_profile_operation_step_v1" || body.action === "record_profile_creation_step_v1") {
      const id = typeof body.execution_id === "string" ? body.execution_id.trim() : "";
      const stepId = typeof body.step_id === "string" ? body.step_id.trim() : "";
      const evidenceRef = typeof body.evidence_ref === "string" ? body.evidence_ref.trim() : "";
      const t0 = Date.now();
      let evidence = body.evidence_payload && typeof body.evidence_payload === "object" && !Array.isArray(body.evidence_payload) ? body.evidence_payload as Record<string, unknown> : null;
      const reuseClaim = body.harness_reuse_claim ?? null;
      if (reuseClaim !== null && evidence) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "HARNESS_REUSE_CLAIM_WITH_EVIDENCE" }, 400);
      if (!id || id.length > 180 || !/^[a-z0-9_]{2,80}$/.test(stepId) || !evidenceRef || (!evidence && reuseClaim === null)) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "STEP_EVIDENCE_INPUT_INVALID" }, 400);
      const ex = await execution(id);
      if (!ex || ex.target_type !== "PERFIL" || ex.target_repo !== REPOSITORY || !PROFILE_OPERATIONS.has(ex.operation_code)) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "PROFILE_OPERATION_EXECUTION_IDENTITY_MISMATCH" }, 409);
      // Recording already reads the selected claim below. Discovery belongs to the next-step response.
      const before = await operationSnapshot(ex, false);
      if (!before.next_step || before.next_step.step_id !== stepId) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "PROFILE_OPERATION_STEP_NOT_CURRENT", expected_step: before.next_step?.step_id ?? null, requested_step: stepId }, 409);
      const identity = ex.status === "IN_PROGRESS" && ex.manifest?.governed_caller_method === caller.method && ex.manifest?.caller_repository === caller.repository && ex.manifest?.caller_workflow_ref === caller.workflow_ref;
      if (!identity) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "STEP_EXECUTION_IDENTITY_MISMATCH" }, 409);
      if (ex.operation_code === "ACTUALIZACION_PERFIL_LF") {
        if (reuseClaim !== null) {
          const deny = (code: string) => json({outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION,
            code, execution_id: id, step_id: stepId, write_executed: false}, 409);
          if (!updateReusePinned(ex))
            return deny("HARNESS_REUSE_CANDIDATE_NOT_CURRENT");
          const match = await updateCandidate(id, stepId, rpc);
          const built = buildReuseEvidence(match?.candidate, reuseClaim, body.judge_evidence);
          if (!built.ok) return deny(built.code);
          evidence = built.evidence;
        } else if (evidence && ("harness_reuse" in evidence || "harness_reuse_claim" in evidence)) {
          return json({outcome: "BLOCKED", code: "HARNESS_REUSE_CLAIM_WITH_EVIDENCE", write_executed: false}, 400);
        }
        evidence = stripCallerTrust(evidence as Record<string, unknown>);
        if (evidence.measured_worker !== undefined) {
          if (evidence.measured_worker !== measuredMode || !["change_scope","regression_plan"].includes(stepId) ||
              Object.keys(evidence).some(k=>!["measured_worker","step_result","blocking_codes"].includes(k)) ||
              evidence.step_result!=="STEP_PASS_WITH_EVIDENCE" || !Array.isArray(evidence.blocking_codes) || evidence.blocking_codes.length)
            return json({outcome:"BLOCKED",code:"MEASURED_PATCH_ENVELOPE_INVALID"},409);
          const ctx = await rows("/rest/v1/lf_operation_execution_steps?execution_id=eq."+encodeURIComponent(id)+
            "&step_id=in.(method_selection,evolution_decision)&select=step_id,evidence_payload","READ_PATCH_INPUTS");
          const sel=ctx.find((r:any)=>r.step_id==="method_selection")?.evidence_payload;
          const dec=ctx.find((r:any)=>r.step_id==="evolution_decision")?.evidence_payload;
          if (!updateReusePinned(ex) || !sel?.server_trust_context_valid || sel.source_head_sha!==ex.manifest.initial_main_revision ||
              sel.measured_patch?.mode!==measuredMode || !dec || dec.scope_expansion_context)
            return json({outcome:"BLOCKED",code:"RECHECK_MEASURED_PATCH_INPUTS"},409);
          const prior=sel.verified_update_inputs && updateReusePinned(ex) ? await updateCandidate(id,stepId,rpc) : null;
          try {
            evidence=evaluateBuild(stepId,sel,dec,prior?.candidate);
          } catch (e) {
            return json({outcome:"BLOCKED",code:"RECHECK_MEASURED_ARTIFACT",reason:String(e)},409);
          }
        }
        if (stepId === "pre_write_execution_binding_gate") {
          const trusted = await deriveServerTrust(ex, before, body.evidence_payload as Record<string, unknown>);
          if (!trusted.ok) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: trusted.code, operation_code: ex.operation_code, step_id: stepId, write_executed: false }, 409);
          evidence = trusted.evidence;
          const decision = await one(`/rest/v1/lf_operation_execution_steps?execution_id=eq.${encodeURIComponent(id)}&step_id=eq.evolution_decision&select=status,evidence_payload`, "SCOPE_DECISION_READ");
          const scope = decision?.evidence_payload?.scope_expansion_context;
          if (scope) {
            const source = await readScopeExpansionSources({
              gh: (path: string) => githubJson(`https://api.github.com/repos/${REPOSITORY}${path}`, "GITHUB_SCOPE_SOURCE"),
              baseSha: scope.base_sha, trustedMainSha: String(evidence.bound_revision ?? ""),
              profileSlug: scope.profile_slug, caseId: scope.case_id, caseSha256: scope.case_sha256,
              digestCase: (value: unknown) => sha256Hex(canonicalJson(value)),
            });
            if (!source.ok || source.evidence.case_git_blob_sha !== scope.case_git_blob_sha
                || source.evidence.baseline_profile_git_tree_sha !== scope.baseline_profile_git_tree_sha) {
              return json({ outcome: "BLOCKED", code: "SCOPE_EXPANSION_SOURCE_DRIFT", write_executed: false }, 409);
            }
          }
        }
        // Governed-route executions (opened with a Router semantic receipt) never accept caller-asserted write/readback
        // evidence: branch/commit are verified against GitHub and every derived field is computed here.
        if ((stepId === "github_write" || stepId === "github_readback") && typeof ex.manifest?.router_semantic_receipt_sha256 === "string") {
          const recordedRows = await rows(`/rest/v1/lf_operation_execution_steps?execution_id=eq.${encodeURIComponent(id)}&step_id=in.(pre_write_execution_binding_gate,github_write)&select=step_id,evidence_payload`, "VERIFIED_WRITE_CONTEXT_READ");
          const prewrite = recordedRows.find((r: any) => r.step_id === "pre_write_execution_binding_gate")?.evidence_payload;
          const boundRevision = typeof prewrite?.bound_revision === "string" ? prewrite.bound_revision.trim().toLowerCase() : "";
          const verified = await (stepId === "github_write" ? verifyGithubWrite : verifyGithubReadback)({
            repository: REPOSITORY,
            targetRootPath: String(ex.manifest?.target_root_path ?? ""),
            boundRevision,
            evidence: evidence ?? {},
            gh: (path: string) => githubJson(`https://api.github.com/repos/${REPOSITORY}${path}`, "GITHUB_VERIFY"),
            recordedWrite: recordedRows.find((r: any) => r.step_id === "github_write")?.evidence_payload ?? null,
          });
          if (!verified.ok) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: verified.code, operation_code: ex.operation_code, step_id: stepId, write_executed: false }, 409);
          evidence = verified.evidence;
        }
        // Governed-route executions: the structural measurement and the before/after proof are never asserted by the caller.
        // The caller names a proof workflow run; it is read back from GitHub and bound to this execution's revisions.
        if (["method_selection", "evolution_decision", "deterministic_validation"].includes(stepId) && typeof ex.manifest?.router_semantic_receipt_sha256 === "string") {
          const blocked = (code: string) => json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code, operation_code: ex.operation_code, step_id: stepId, write_executed: false }, 409);
          const slug = String(ex.target_path ?? "").split("/")[1] ?? "";
          const anchored = String(ex.manifest?.initial_main_revision ?? "").trim().toLowerCase();
          const ctxRows = await rows(`/rest/v1/lf_operation_execution_steps?execution_id=eq.${encodeURIComponent(id)}&step_id=in.(method_selection,evolution_decision,pre_write_execution_binding_gate,github_write)&select=step_id,created_at,status,evidence_payload`, "VERIFIED_PROOF_CONTEXT_READ");
          const rowOf = (name: string) => ctxRows.find((r: any) => r.step_id === name);
          const gh = (path: string) => githubJson(`https://api.github.com/repos/${REPOSITORY}${path}`, "GITHUB_VERIFY");
          const given = evidence ?? {};
          if (stepId === "method_selection") {
            const proof = await verifyEvolutionProofRun({ repository: REPOSITORY, mode: "measure", profileSlug: slug, baseSha: anchored, runId: given.baseline_proof_run_id, notBefore: String(ex.created_at ?? ""), gh });
            if (!proof.ok) return blocked(proof.code);
            const measured: any = (proof.evidence as any).proof;
            evidence = { ...given, ...proof.evidence, profile_slug: slug, source_head_sha: anchored, profile_assessment_receipt_id: (proof.evidence as any).proof_run_id, profile_assessment_sha256: measured.proof_sha256, assessment_source: "ACTIONS_EVOLUTION_PROOF" };
            if ((given.measured_patch as any)?.mode === measuredMode && updateReusePinned(ex)) {
              try {
                const cfg = await one("/rest/v1/lf_operation_contracts?operation_code=eq.ACTUALIZACION_PERFIL_LF&status=eq.ACTIVE_ENFORCEMENT&contract_sha=eq."+
                  ex.manifest.contract_sha+"&select=contract_sha,allowed", "READ_UPDATE_DEPENDENCIES");
                if (cfg?.allowed?.differential_inputs?.target!==ex.target_code && cfg?.allowed?.differential_inputs?.target_source!=="ACTIVE_PROFILE_CATALOG") return blocked("RECHECK_MEASURED_PATCH_TARGET");
                const verified = await measuredInputs(ex, cfg, evidence as Record<string,unknown>, gh);
                if (verified) evidence = {...evidence, verified_update_inputs: verified};
              } catch {
                // Incomplete dependency read: ordinary build, never infer a match.
                console.warn("PROFILE_DIFFERENTIAL_INPUTS_UNAVAILABLE");
              }
            }
          } else if (stepId === "evolution_decision") {
            const selectionRow = rowOf("method_selection");
            const selection = selectionRow?.evidence_payload;
            if (!selection) return blocked("EVOLUTION_SELECTION_STEP_REQUIRED");
            evidence = { ...given, profile_slug: slug, source_head_sha: selection.source_head_sha, profile_assessment_receipt_id: selection.profile_assessment_receipt_id, profile_assessment_sha256: selection.profile_assessment_sha256 };
            if (given.scope_expansion_proof_run_id !== undefined || given.scope_expansion_review !== undefined) {
              if (given.decision !== "UPDATE" || given.evolution_mode !== "ADAPT" || given.github_write_permitted !== false) {
                return blocked("SCOPE_EXPANSION_DECISION_INVALID");
              }
              const handoff = ex.manifest?.profile_handoff;
              if (typeof handoff?.source_execution_id !== "string" || typeof handoff?.skill_run_id !== "string") {
                return blocked("SCOPE_EXPANSION_PARENT_AUTHORITY_INVALID");
              }
              const parent = await execution(handoff.source_execution_id);
              const invocation = await one(`/rest/v1/lf_skill_invocation_v1?skill_run_id=eq.${encodeURIComponent(handoff.skill_run_id)}&select=skill_run_id,skill_code,parent_execution_id,profile_code,status,child_execution_id`, "SCOPE_SKILL_READ");
              const authority = await one(`/rest/v1/lf_profile_write_authority_v1?profile_code=eq.${encodeURIComponent(ex.target_code)}&operation_code=eq.ACTUALIZACION_PERFIL_LF&select=profile_code,operation_code,status,self_update_allowed`, "SCOPE_AUTHORITY_READ");
              const sameRun = String(given.scope_expansion_proof_run_id ?? "") === String(selection.profile_assessment_receipt_id);
              const supplement = await verifyEvolutionProofRun({ repository: REPOSITORY, mode: "measure", profileSlug: slug, baseSha: anchored,
                runId: given.scope_expansion_proof_run_id, notBefore: String(sameRun ? ex.created_at : selectionRow.created_at), gh, requireCurrentMain: true });
              if (!supplement.ok) return blocked(supplement.code);
              if (sameRun && (supplement.evidence.proof as any)?.proof_sha256 !== selection.profile_assessment_sha256) {
                return blocked("SCOPE_EXPANSION_BASELINE_RECEIPT_CHANGED");
              }
              const verified = verifyScopeExpansionDecision({ child: ex, parent, invocation, authority, selection: selectionRow,
                supplement: supplement.evidence, review: given.scope_expansion_review });
              if (!verified.ok) return blocked(verified.code);
              const scope = verified.evidence.scope_expansion_context as any;
              const source = await readScopeExpansionSources({ gh, baseSha: anchored, trustedMainSha: scope.trusted_main_sha, profileSlug: slug, caseId: scope.case_id, caseSha256: scope.case_sha256,
                digestCase: (value: unknown) => sha256Hex(canonicalJson(value)) });
              if (!source.ok) return blocked(source.code);
              evidence = { ...evidence, ...verified.evidence,
                scope_expansion_context: { ...scope, ...source.evidence } };
            } else {
              const measured = selection.proof;
              if (given.decision === "UPDATE" && measured?.decision !== "UPDATE_REQUIRED") {
                return blocked("EVOLUTION_UPDATE_BASIS_UNVERIFIED");
              }
              if (given.decision === "NO_CHANGE" && (measured?.decision !== "NO_UPDATE_REQUIRED"
                  || measured?.operational?.status === "UNMEASURED"
                  || (measured?.operational?.unmeasured_cases ?? []).length
                  || (measured?.operational?.problems ?? []).length)) {
                return blocked("EVOLUTION_NO_CHANGE_EVIDENCE_INCOMPLETE");
              }
            }
          } else {
            const write = rowOf("github_write");
            if (write) {
              const bound = String(rowOf("pre_write_execution_binding_gate")?.evidence_payload?.bound_revision ?? "").trim().toLowerCase();
              const candidate = String(write.evidence_payload?.server_trust_context?.commit_sha ?? "");
              const scope = rowOf("evolution_decision")?.evidence_payload?.scope_expansion_context;
              const proof = await verifyEvolutionProofRun({ repository: REPOSITORY, mode: "compare", profileSlug: slug, baseSha: bound, candidateSha: candidate, runId: given.evolution_proof_run_id, notBefore: String(write.created_at ?? ""), gh, requireCurrentMain: !!scope });
              if (!proof.ok) return blocked(proof.code);
              if (scope) {
                if (!verifyScopeExpansionQualification(proof.evidence.proof, scope)) return blocked("SCOPE_EXPANSION_QUALIFICATION_INCOMPLETE");
                const source = await readScopeExpansionSources({ gh, baseSha: scope.base_sha, trustedMainSha: (proof.evidence.server_trust_context as any).trusted_main_sha, profileSlug: slug, caseId: scope.case_id, caseSha256: scope.case_sha256,
                  digestCase: (value: unknown) => sha256Hex(canonicalJson(value)) });
                if (!source.ok || source.evidence.case_git_blob_sha !== scope.case_git_blob_sha) return blocked("SCOPE_EXPANSION_SOURCE_DRIFT");
              }
              evidence = { ...given, ...proof.evidence, validator_result: "PASS", evolution_proof_verified: true,
                ...(scope ? { scope_expansion_qualification: { case_id: scope.case_id, case_sha256: scope.case_sha256, semantic_qualification_pending: true } } : {}) };
            }
          }
        }
        // Governed-route executions: the catalog reconciliation is never asserted by the caller. The merged PR and its merge
        // commit are verified against GitHub, the catalog is reconciled here with the Edge-held credential, and the
        // reconciliation result (including the correct next gate) overwrites any caller-supplied values.
        if (stepId === "post_merge_reconcile" && typeof ex.manifest?.router_semantic_receipt_sha256 === "string") {
          const blockedReconcile = (code: string) => json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code, operation_code: ex.operation_code, step_id: stepId, write_executed: false }, 409);
          const verifiedMerge = await verifyPostMergeReconcile({ repository: REPOSITORY, targetRootPath: String(ex.manifest?.target_root_path ?? ""), evidence: evidence ?? {}, gh: (path: string) => githubJson(`https://api.github.com/repos/${REPOSITORY}${path}`, "GITHUB_VERIFY") });
          if (!verifiedMerge.ok) return blockedReconcile(verifiedMerge.code);
          const m = verifiedMerge.args;
          const reconciled = await rpc("lf_profile_update_post_merge_reconcile_v1", { p_execution_id: id, p_merge_sha: m.merge_sha, p_entrypoint_sha: m.entrypoint_sha, p_manifest_sha: m.manifest_sha, p_profile_pack_id: m.profile_pack_id, p_pr_number: m.pr_number, p_actor_execution_id: id });
          if (reconciled?.outcome !== "RECONCILED") return blockedReconcile("RECONCILE_NOT_APPLIED");
          // This readback is advisory for pinned callers. Never replace the official next_gate.
          let continuity = {};
          try {
            const asset = await one(`/rest/v1/lf_activos?codigo_activo=eq.${encodeURIComponent(ex.target_code)}&tipo_activo=eq.PERFIL&archived_at=is.null&select=metadata,raw_payload&limit=1`, "CONTINUITY_ASSET");
            if (!asset) throw new Error("MISSING_ASSET");
            if (asset.metadata?.integral_creation) {
              continuity = {profile_continuity: await profileContinuity({
                profile: ex.target_code, root: String(ex.manifest.target_root_path ?? ""), repo: REPOSITORY,
                binding: asset.raw_payload?.source_binding, merged: m.merge_sha, rpc,
                gh: (path: string) => githubJson(`https://api.github.com/repos/${REPOSITORY}${path}`, "CONTINUITY_TREE"),
              })};
            }
          } catch {
            continuity = {profile_continuity: {effect_authority: false, qualification_granted: false,
              next_action: "REFRESH_EVIDENCE", failures: ["REREAD_PROFILE_CONTINUITY"]}};
          }
          evidence = { ...(evidence ?? {}), ...continuity, ...m, manifest_sha: m.manifest_sha ?? "ABSENT_IN_PROFILE_PACK", reconciliation_disposition: reconciled.reconciliation_disposition, runtime_state_before: reconciled.runtime_state_before, runtime_state_after: reconciled.runtime_state_after, operational_state_preserved: reconciled.operational_state_preserved, automatic_impact_preserved: reconciled.automatic_impact_preserved, next_gate: reconciled.next_gate, catalog_reconciled: true, reconciliation_source: RECONCILE_RESOLVER };
        }
        if (stepId === "report_output" && before.continuity_next_gate) {
          evidence = { ...evidence, next_gate: before.continuity_next_gate };
        }
        const result = await rpc("lf_record_profile_operation_step_v1", { p_execution_id: id, p_step_id: stepId, p_evidence_ref: evidenceRef, p_evidence_payload: evidence, p_actor_execution_id: id });
        const afterEx = await execution(id), after = afterEx ? await operationSnapshot(afterEx) : null;
        return json({ outcome: result?.outcome ?? "BLOCKED", endpoint_version: ENDPOINT_VERSION, execution_id: id, operation_code: ex.operation_code, step_id: stepId, result, snapshot_after: after, server_trust_context_derived: stepId === "pre_write_execution_binding_gate", github_write_executed: false }, result?.outcome === "STEP_RECORDED" ? 200 : 409);
      }
      // Adaptive Harness pilot: a reuse submission carries the claim and this execution's own judge evidence (the judge
      // read the artifact in the snapshot); the build is re-read from the current candidate, not taken from the request,
      // and the database guard re-verifies it before the write.
      // The recorder and its judge run exactly as for a fresh build.
      let reused = false, extraReads = 0;
      if (reuseClaim !== null) {
        extraReads++;
        const built = buildReuseEvidence(await rpc("lf_harness_reuse_candidate_v1", { p_execution_id: id, p_step_id: stepId }), reuseClaim, body.judge_evidence);
        if (!built.ok) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: built.code, operation_code: ex.operation_code, step_id: stepId, write_executed: false }, 409);
        evidence = built.evidence; reused = true;
      }
      if (before.next_step?.reuse_candidate?.in_pilot_scope === true) {
        evidence = withTransportTelemetry(evidence as Record<string, unknown>, body.harness_telemetry,
          { request_body_bytes: new TextEncoder().encode(JSON.stringify(body)).length, edge_ms: Date.now() - t0, edge_reads: 7 + extraReads, reused }); // execution + 5 snapshot reads + candidate lookup (+ re-read on reuse)
      }
      // Adaptive Harness durable execution: Creator steps are written under the existing execution lease, through the
      // leased recorder (single writer, no-progress stop); the lease is always released or expires.
      let result: any;
      if (ex.operation_code === "CREACION_PERFIL_LF") {
        const got = await acquireCreatorLease(rpc, id, creatorLeaseOwner("run-creacion-perfil-lf", crypto.randomUUID()));
        if (!got.ok) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: got.code, lease_holder: got.holder, operation_code: ex.operation_code, step_id: stepId, write_executed: false }, 409);
        try { result = await rpc(LEASED_RECORDER_RPC, leasedRecorderArgs(id, stepId, evidenceRef, evidence, id, got.lease)); }
        finally { await releaseCreatorLease(rpc, id, got.lease); }
        // Adaptive Harness typed validation: decided in the leased admission against the contract fixed for the execution.
        const typed = typedRefusal(result);
        if (typed) return json({ ...typedRejection(stepId, typed.errors, typed.contractSource), endpoint_version: ENDPOINT_VERSION, execution_id: id, operation_code: ex.operation_code, step_id: stepId }, 422);
      } else {
        result = await rpc("lf_record_creacion_perfil_step_v1", { p_execution_id: id, p_step_id: stepId, p_evidence_ref: evidenceRef, p_evidence_payload: evidence, p_actor_execution_id: id });
      }
      const afterEx = await execution(id), after = afterEx ? await operationSnapshot(afterEx) : null;
      return json({ outcome: result?.outcome ?? "BLOCKED", endpoint_version: ENDPOINT_VERSION, execution_id: id, operation_code: ex.operation_code, step_id: stepId, result, snapshot_after: after, harness_reused: reused, ...durableView(result), github_write_executed: false }, result?.outcome === "STEP_RECORDED" ? 200 : 409);
    }

    if (body.action !== "initialize_profile_creation_v1") return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "ACTION_NOT_ALLOWED" }, 400);
    const requestId = typeof body.caller_request_id === "string" ? body.caller_request_id.toLowerCase() : "";
    const targetCode = typeof body.target_code === "string" ? body.target_code.trim().toUpperCase() : "";
    const slug = typeof body.profile_slug === "string" ? body.profile_slug.trim().toLowerCase() : "";
    const targetRepo = typeof body.target_repo === "string" ? body.target_repo.trim() : "";
    // Exact SALY carve-out: unchanged customer allowlist and no production inheritance.
    const salyTarget = targetCode === "PERFIL-PRODUCT-DIRECTOR-SALY";
    const salyReceipt = "107332ebbae4295dc76179bd5619856cb61807b91a856c080b12e1942018fb0f";
    if (salyTarget && (slug !== "saly_product_director"
      || caller.method !== UPDATE_CALLER_METHOD || caller.workflow_ref !== UPDATE_WORKFLOW
      || body.project_code !== "SALY" || body.owner_decision_sha256 !== salyReceipt
      || body.identity_verified !== false || body.production_authorized !== false)) {
      return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION,
        code: "SALY_CREATION_DOCUMENTARY_AUTHORITY_INVALID" }, 403);
    }
    if (!salyTarget && caller.method !== CUSTOMER_CALLER_METHOD) {
      return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION,
        code: "PROFILE_CREATION_CALLER_SCOPE_DENIED" }, 403);
    }
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(requestId) || !/^PERFIL-[A-Z0-9][A-Z0-9-]{2,120}$/.test(targetCode) || !/^[a-z0-9][a-z0-9_]{2,80}$/.test(slug) || targetRepo !== REPOSITORY) return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "PROFILE_CREATE_INPUT_INVALID" }, 400);
    const id = `EXEC-CREACION-PERFIL-LF-OIDC-${requestId}`;
    const existing = await execution(id);
    if (existing) {
      const step = await initStep(id);
      const identity = existing.operation_code === "CREACION_PERFIL_LF" && existing.target_type === "PERFIL" && existing.target_code === targetCode && existing.target_repo === REPOSITORY && existing.manifest?.governed_caller_method === caller.method && existing.manifest?.caller_workflow_ref === caller.workflow_ref;
      if (!identity || !step || step.status !== "STEP_CLEAN_PASS") return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "IDEMPOTENCY_IDENTITY_MISMATCH" }, 409);
      return json({ outcome: "INITIALIZED", endpoint_version: ENDPOINT_VERSION, replay: true, execution: existing, init_step: step, write_executed: false, github_write_executed: false, next_gate: "router" }, 200);
    }
    const router = await rpc("lf_router_resolve_v1", { p_request_text: `Crear perfil ${targetCode}`, p_target_hint: targetCode, p_action_hint: "PROFILE_CREATE", p_asset_type_hint: "PERFIL", p_distribution_mode: "ROUTER" });
    if (router?.status !== "READY_TO_EXECUTE" || router?.operation_code !== "CREACION_PERFIL_LF" || router?.action_code !== "PROFILE_CREATE" || router?.next_step?.step_id !== "init_execution") return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "ROUTER_CREATION_NOT_AUTHORIZED", router }, 409);
    const manifest = { schema_version: 1, router: "ACT-0001", creator_asset: "ACT-0045", governed_caller_method: caller.method, caller_repository: caller.repository, caller_workflow_ref: caller.workflow_ref, caller_run_id: caller.run_id, caller_workflow_sha: caller.workflow_sha, customer_profile_scope: !salyTarget, runtime_write_executed: false, github_write_executed: false, production_authorized: !salyTarget, ...(salyTarget ? { project_code: "SALY", identity_mode: "UNVERIFIED_CHAT_DECLARATION", identity_verified: false, owner_decision_sha256: salyReceipt, owner_decision_local: "2026-11-13T12:53:00-05:00" } : {}) };
    const insert = await request("/rest/v1/lf_operation_execution", { method: "POST", headers: { prefer: "return=representation" }, body: JSON.stringify({ execution_id: id, operation_code: "CREACION_PERFIL_LF", target_type: "PERFIL", target_code: targetCode, target_repo: REPOSITORY, target_path: `profiles/${slug}`, status: "IN_PROGRESS", manifest, created_by_execution_id: id }) });
    if (insert.status !== 201) throw new Error(`EXECUTION_INSERT_${insert.status}:${JSON.stringify(insert.payload).slice(0, 1000)}`);
    const initPayload = { execution_id_created: true, target_code: targetCode, target_path: `profiles/${slug}`, profile_slug: slug, target_repo: REPOSITORY, governed_caller_method: caller.method, governed_caller_repository: caller.repository, governed_caller_workflow_ref: caller.workflow_ref, governed_caller_run_id: caller.run_id, governed_caller_workflow_sha: caller.workflow_sha, project_id: "AGENTE_PROFILE_CREATOR", owner_lane: "CUSTOMER_PROFILES", execution_origin: "AUTOMATION_PROFILE_CREATOR_DUAL_EXECUTOR", workstream_id: "PROFILE_CREATOR_INFRA", runtime_write_executed: false, github_write_executed: false, blocking_codes: [] };
    const recorded = await rpc("lf_record_creacion_perfil_step_v1", { p_execution_id: id, p_step_id: "init_execution", p_evidence_ref: `github-actions-oidc://${caller.run_id}/init_execution`, p_evidence_payload: initPayload, p_actor_execution_id: id });
    if (recorded?.outcome !== "STEP_RECORDED") return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: "INIT_STEP_RECORD_FAILED", execution_id: id, recorded }, 409);
    const ex = await execution(id), snapshot = ex ? await operationSnapshot(ex) : null;
    return json({ outcome: "INITIALIZED", endpoint_version: ENDPOINT_VERSION, replay: false, execution: ex, snapshot, write_executed: true, github_write_executed: false, next_gate: snapshot?.next_step?.step_id ?? "router" }, 201);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    console.error(message.replace(/Bearer\s+\S+/g, "Bearer [REDACTED]"));
    return json({ outcome: "BLOCKED", endpoint_version: ENDPOINT_VERSION, code: message.slice(0, 1000) }, 409);
  }
});
