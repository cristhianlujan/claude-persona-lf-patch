import {CP2_PREFLIGHT_ACTION, CP2_EXECUTE_ACTION, Cp2Fault, executeCp2} from "./cp2_edge_bridge.ts";
import { PROFILE_CONTINUATION_ACTIONS, PROFILE_SOURCE_BIND_ACTION, PROFILE_CONTINUE_ACTION, handleProfileContinuation, withVerifiedRpc } from "./profile_continuation.ts";
import { NUCLEO_RULE_ACTION, handleNucleoRule } from "./nucleo_rule.ts";
import { SALY_P5_ACTIONS } from "./saly_p5_executor.ts";
import {validateLfIgTransport, IG_RPC_REQUIRED, IG_RUNTIME_REQUIRED} from "../_shared/lf_ig_transport_guard_v1.ts";
import {igObjectRequest, checkObjectResult} from "../_shared/lf_ig_object_contract_v1.ts";
export const OIDC_ISSUER = "https://token.actions.githubusercontent.com";
export const OIDC_AUDIENCE = "lf-profiles-governance-caller-v1";

const LEGACY_BRANCH = "governance/profiles-unblock-secure-caller-20260901";
const LEGACY_REF = `refs/heads/${LEGACY_BRANCH}`;
const LEGACY_WORKFLOW_NAME = "LF Profiles Governance Caller";
const LEGACY_WORKFLOW_FILE = "lf-profiles-governance-caller.yml";
const NATIVE_CONTINUATION_WORKFLOW_FILE = "lf-edge-deploy-credential-readback.yml";
const RECURATION_ACTION = "input_readiness_recurate_v1";
const RECURATION_POLL_ACTION = "input_readiness_poll_v1";
const CONTEXT_PACK_ACTION = "input_readiness_context_pack_v1";
const CONTEXT_PACK_RUNTIME_ACTION = "input_readiness_context_pack_runtime_v1";
const PROFILE_TICKET_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const RUNTIME_TICKET_RPC = "lf_profile_input_governance_runtime_ticket_consume_v1";
const PILOT_ACTION = "input_readiness_pilot_v1";
const SCREEN_ACTION = "input_readiness_screen_v1";
const B2B_ACTION = "input_readiness_b2b_402_v1";
const PROFILE_INIT_ACTION = "profile_creator_init_v1";
const PROFILE_STEP_ACTION = "profile_creator_record_step_v1";
const ROUTER_PROFILE_ADMIT_ACTION = "router_profile_admit_context_v2";
const PROFILE_EXECUTION_BEGIN_ACTION = "profile_execution_begin_from_router_context_v1";
const PROFILE_NATIVE_BEGIN_ACTION = "profile_native_begin_from_context_v1";
const PROFILE_PHRASE_BEGIN_ACTION = "profile_native_begin_from_phrase_v1";
const STORY_CREATOR_CONSUMER = "STORY_CREATOR";
const CONTEXT_PACK_CONSUMER = "CONTEXT_PACK";
const MANUAL_CONSUMER = "MANUAL";
const ALLOWLIST_RPC = "lf_input_gov_recuration_allowlist_v1";
const ALLOWLIST_SCHEMA_VERSION = "lf-input-gov-recuration-allowlist/v1";
const ALLOWLIST_RULE_ID = 661;
const ALLOWLIST_CONTRACT_VERSION = "1.0.0";
const ALLOWLIST_CALLER_USAGE = "ALLOWLIST_FOR_GOVERNED_RECURATION";

const PILOT_SCREENS = [
  { pantalla_id: 2, codigo: "ONB_002" },
  { pantalla_id: 3, codigo: "ONB_003" },
  { pantalla_id: 57, codigo: "ONB_004" },
  { pantalla_id: 5, codigo: "HOME_002" },
] as const;
const B2B_402_SCREENS = [
  { pantalla_id: 43, codigo: "B2B-CARGA-001" },
] as const;

export type JwtPayload = Record<string, unknown>;
export type EnvGetter = (name: string) => string | undefined;
export type FetchLike = (input: string | URL | Request, init?: RequestInit) => Promise<Response>;
export type JwtVerifyLike = (
  token: string,
  jwks: unknown,
  options: { issuer: string; audience: string; algorithms: string[] },
) => Promise<{ payload: JwtPayload }>;

export type CallerConfig = {
  supabaseUrl: string;
  serviceRoleKey: string;
  repository: string;
  repositoryId: string;
  recurationRef: string;
  recurationWorkflowRef: string;
  recurationDispatchWorkflowRef: string;
  recurationWorkflowName: string;
  inputGovernanceSlug: string;
  profileCreatorSlug: string;
  recurationTimeoutMs: number;
  defaultTimeoutMs: number;
  githubInstallationToken?: string;
};

type OidcIdentity = {
  method: string;
  ref: string;
  workflowRef: string;
  scope: "LEGACY_PROFILE_GOVERNANCE" | "INPUT_GOVERNANCE_RECURATION_ONLY" | "PROFILE_NATIVE_CONTINUATION_ONLY" | "PROFILE_NATIVE_PRIVATE_TRAIN_ONLY";
};

type RuntimeDeps = {
  getEnv: EnvGetter;
  fetchFn: FetchLike;
  jwtVerifyFn: JwtVerifyLike;
  jwks: unknown;
};

type RecurationAuthority = {
  ruleId: number;
  observedAt: string;
  screenIds: number[];
};

class CallerFault extends Error {
  constructor(
    public readonly code: string,
    public readonly status: number,
    public readonly details: Record<string, unknown> = {},
  ) {
    super(code);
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

function requiredEnv(getEnv: EnvGetter, name: string): string {
  const value = getEnv(name)?.trim() ?? "";
  if (!value) throw new CallerFault(`CONFIG_${name}_MISSING`, 500);
  return value;
}

function validRepository(value: string): boolean {
  return /^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(value);
}

function validHeadRef(value: string): boolean {
  if (!value.startsWith("refs/heads/")) return false;
  const branch = value.slice("refs/heads/".length);
  return branch.length > 0 && !branch.includes("..") && !branch.includes("//") && /^[A-Za-z0-9._\/-]+$/.test(branch);
}

function validWorkflowRef(value: string, repository: string, ref: string): boolean {
  const prefix = `${repository}/.github/workflows/`;
  if (!value.startsWith(prefix) || !value.endsWith(`@${ref}`)) return false;
  const file = value.slice(prefix.length, value.length - (`@${ref}`).length);
  return /^[A-Za-z0-9._-]+\.ya?ml$/.test(file);
}

function validSlug(value: string): boolean {
  return /^[a-z0-9][a-z0-9-]{0,62}$/.test(value);
}

function parseTimeout(raw: string, name: string, max: number): number {
  if (!/^\d+$/.test(raw)) throw new CallerFault(`CONFIG_${name}_INVALID`, 500);
  const value = Number(raw);
  if (!Number.isInteger(value) || value < 1 || value > max) {
    throw new CallerFault(`CONFIG_${name}_INVALID`, 500);
  }
  return value;
}

export function loadConfig(getEnv: EnvGetter): CallerConfig {
  const supabaseUrl = requiredEnv(getEnv, "SUPABASE_URL");
  const serviceRoleKey = requiredEnv(getEnv, "SUPABASE_SERVICE_ROLE_KEY");
  const repository = requiredEnv(getEnv, "LF_CALLER_REPOSITORY");
  const repositoryId = requiredEnv(getEnv, "LF_CALLER_REPOSITORY_ID");
  const recurationRef = requiredEnv(getEnv, "LF_CALLER_RECURATION_REF");
  const recurationWorkflowRef = requiredEnv(getEnv, "LF_CALLER_RECURATION_WORKFLOW_REF");
  const recurationDispatchWorkflowRef = requiredEnv(getEnv, "LF_CALLER_RECURATION_DISPATCH_WORKFLOW_REF");
  const recurationWorkflowName = requiredEnv(getEnv, "LF_CALLER_RECURATION_WORKFLOW_NAME");
  const inputGovernanceSlug = requiredEnv(getEnv, "LF_CALLER_INPUT_GOVERNANCE_SLUG");
  const profileCreatorSlug = requiredEnv(getEnv, "LF_CALLER_PROFILE_CREATOR_SLUG");
  const recurationTimeoutRaw = requiredEnv(getEnv, "LF_CALLER_RECURATION_TIMEOUT_MS");
  const defaultTimeoutRaw = requiredEnv(getEnv, "LF_CALLER_DEFAULT_TIMEOUT_MS");

  try {
    const url = new URL(supabaseUrl);
    if (!(url.protocol === "https:" || url.protocol === "http:") || !url.hostname) throw new Error("invalid");
  } catch {
    throw new CallerFault("RUNTIME_CONFIG_MISSING", 500);
  }
  if (!serviceRoleKey) throw new CallerFault("RUNTIME_CONFIG_MISSING", 500);
  if (!validRepository(repository)) throw new CallerFault("CONFIG_LF_CALLER_REPOSITORY_INVALID", 500);
  if (!/^[1-9]\d*$/.test(repositoryId)) throw new CallerFault("CONFIG_LF_CALLER_REPOSITORY_ID_INVALID", 500);
  if (!validHeadRef(recurationRef)) throw new CallerFault("CONFIG_LF_CALLER_RECURATION_REF_INVALID", 500);
  if (!validWorkflowRef(recurationWorkflowRef, repository, recurationRef)) {
    throw new CallerFault("CONFIG_LF_CALLER_RECURATION_WORKFLOW_REF_INVALID", 500);
  }
  if (!validWorkflowRef(recurationDispatchWorkflowRef, repository, recurationRef)) {
    throw new CallerFault("CONFIG_LF_CALLER_RECURATION_DISPATCH_WORKFLOW_REF_INVALID", 500);
  }
  if (recurationWorkflowName.length > 200 || /[\r\n]/.test(recurationWorkflowName)) {
    throw new CallerFault("CONFIG_LF_CALLER_RECURATION_WORKFLOW_NAME_INVALID", 500);
  }
  if (!validSlug(inputGovernanceSlug)) throw new CallerFault("CONFIG_LF_CALLER_INPUT_GOVERNANCE_SLUG_INVALID", 500);
  if (!validSlug(profileCreatorSlug)) throw new CallerFault("CONFIG_LF_CALLER_PROFILE_CREATOR_SLUG_INVALID", 500);

  return {
    supabaseUrl: supabaseUrl.replace(/\/+$/, ""),
    serviceRoleKey,
    repository,
    repositoryId,
    recurationRef,
    recurationWorkflowRef,
    recurationDispatchWorkflowRef,
    recurationWorkflowName,
    inputGovernanceSlug,
    profileCreatorSlug,
    recurationTimeoutMs: parseTimeout(recurationTimeoutRaw, "LF_CALLER_RECURATION_TIMEOUT_MS", 149000),
    defaultTimeoutMs: parseTimeout(defaultTimeoutRaw, "LF_CALLER_DEFAULT_TIMEOUT_MS", 149000),
    // Existing server secret names; never accept a token from the Issue body.
    ...((getEnv("GITHUB_TOKEN") ?? getEnv("GH_TOKEN"))?.trim() ? {githubInstallationToken:(getEnv("GITHUB_TOKEN") ?? getEnv("GH_TOKEN"))!.trim()} : {}),
  };
}

function legacyWorkflowRef(config: CallerConfig): string {
  return `${config.repository}/.github/workflows/${LEGACY_WORKFLOW_FILE}@${LEGACY_REF}`;
}

export function resolveOidcIdentity(payload: JwtPayload, config: CallerConfig): OidcIdentity {
  const legacyRef = legacyWorkflowRef(config);
  const nativeContinuationWorkflowRef =
    `${config.repository}/.github/workflows/${NATIVE_CONTINUATION_WORKFLOW_FILE}@refs/heads/main`;
  // Preserve the existing native method/manifest binding; the protected Train
  // environment is accepted ONLY for private Issue continuation from exact main.
  if (payload.ref === "refs/heads/main" &&
      payload.workflow_ref === nativeContinuationWorkflowRef &&
      payload.event_name === "issues" && payload.environment === "lf-merge-train") {
    return {method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1",
      ref:"refs/heads/main",workflowRef:nativeContinuationWorkflowRef,
      scope:"PROFILE_NATIVE_PRIVATE_TRAIN_ONLY"};
  }
  if (
    payload.ref === "refs/heads/main" &&
    payload.workflow_ref === nativeContinuationWorkflowRef &&
    (payload.event_name === "workflow_dispatch" || payload.event_name === "issues") &&
    payload.environment === "lf-edge-deploy"
  ) {
    return {
      method: "GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1",
      ref: "refs/heads/main",
      workflowRef: nativeContinuationWorkflowRef,
      scope: "PROFILE_NATIVE_CONTINUATION_ONLY",
    };
  }
  if (
    payload.ref === LEGACY_REF &&
    payload.workflow_ref === legacyRef &&
    payload.workflow === LEGACY_WORKFLOW_NAME &&
    payload.event_name === "push"
  ) {
    return {
      method: "GITHUB_ACTIONS_OIDC_EXACT_PROFILE_GOV_V1",
      ref: LEGACY_REF,
      workflowRef: legacyRef,
      scope: "LEGACY_PROFILE_GOVERNANCE",
    };
  }

  const eventName = typeof payload.event_name === "string" ? payload.event_name : "";
  const jobWorkflowRef = typeof payload.job_workflow_ref === "string" ? payload.job_workflow_ref : "";
  if (
    payload.ref === config.recurationRef &&
    jobWorkflowRef === config.recurationWorkflowRef &&
    (eventName === "push" || eventName === "workflow_call")
  ) {
    return {
      method: "GITHUB_ACTIONS_OIDC_INPUT_GOV_RECURATION_REUSABLE_V1",
      ref: config.recurationRef,
      workflowRef: config.recurationWorkflowRef,
      scope: "INPUT_GOVERNANCE_RECURATION_ONLY",
    };
  }

  if (
    payload.ref === config.recurationRef &&
    jobWorkflowRef === config.recurationWorkflowRef &&
    payload.workflow_ref === config.recurationDispatchWorkflowRef &&
    eventName === "workflow_dispatch"
  ) {
    return {
      method: "GITHUB_ACTIONS_OIDC_INPUT_GOV_RECURATION_DISPATCH_V1",
      ref: config.recurationRef,
      workflowRef: config.recurationDispatchWorkflowRef,
      scope: "INPUT_GOVERNANCE_RECURATION_ONLY",
    };
  }

  throw new CallerFault("OIDC_WORKFLOW_IDENTITY_MISMATCH", 401);
}

async function requireOidc(req: Request, config: CallerConfig, deps: RuntimeDeps): Promise<{ payload: JwtPayload; identity: OidcIdentity }> {
  const authorization = req.headers.get("authorization") ?? "";
  if (!authorization.startsWith("Bearer ")) throw new CallerFault("OIDC_BEARER_MISSING", 401);
  const token = authorization.slice(7).trim();
  if (!token) throw new CallerFault("OIDC_BEARER_EMPTY", 401);

  let payload: JwtPayload;
  try {
    ({ payload } = await deps.jwtVerifyFn(token, deps.jwks, {
      issuer: OIDC_ISSUER,
      audience: OIDC_AUDIENCE,
      algorithms: ["RS256"],
    }));
  } catch {
    throw new CallerFault("OIDC_TOKEN_INVALID", 401);
  }

  if (payload.repository !== config.repository || String(payload.repository_id ?? "") !== config.repositoryId) {
    throw new CallerFault("OIDC_REPOSITORY_MISMATCH", 401);
  }
  if (!payload.run_id || !payload.workflow_sha || !/^[0-9a-f]{40}$/.test(String(payload.workflow_sha))) {
    throw new CallerFault("OIDC_RUN_IDENTITY_INCOMPLETE", 401);
  }
  return { payload, identity: resolveOidcIdentity(payload, config) };
}

async function parseJsonObject(response: Response, code: string): Promise<Record<string, unknown>> {
  let value: unknown;
  try {
    value = await response.json();
  } catch {
    throw new CallerFault(code, 502);
  }
  if (!value || typeof value !== "object" || Array.isArray(value)) throw new CallerFault(code, 502);
  return value as Record<string, unknown>;
}

function validateAllowlist(payload: Record<string, unknown>): RecurationAuthority {
  if (payload.schema_version !== ALLOWLIST_SCHEMA_VERSION) {
    throw new CallerFault("RECURATION_ALLOWLIST_SCHEMA_VERSION_INVALID", 409);
  }
  if (payload.rule_id !== ALLOWLIST_RULE_ID) throw new CallerFault("RECURATION_ALLOWLIST_RULE_ID_INVALID", 409);
  if (payload.estado !== "VIGENTE") throw new CallerFault("RECURATION_ALLOWLIST_STATE_INVALID", 409);
  const observedAt = typeof payload.observed_at === "string" ? payload.observed_at : "";
  if (!observedAt) throw new CallerFault("RECURATION_ALLOWLIST_OBSERVED_AT_INVALID", 409);

  const config = payload.valor_config;
  if (!config || typeof config !== "object" || Array.isArray(config)) {
    throw new CallerFault("RECURATION_ALLOWLIST_CONFIG_INVALID", 409);
  }
  const rule = config as Record<string, unknown>;
  if (rule.fail_closed !== true) throw new CallerFault("RECURATION_ALLOWLIST_FAIL_CLOSED_INVALID", 409);
  if (rule.contract_version !== ALLOWLIST_CONTRACT_VERSION) {
    throw new CallerFault("RECURATION_ALLOWLIST_CONTRACT_VERSION_INVALID", 409);
  }
  if (rule.caller_usage !== ALLOWLIST_CALLER_USAGE) {
    throw new CallerFault("RECURATION_ALLOWLIST_CALLER_USAGE_INVALID", 409);
  }
  if (!Array.isArray(rule.screen_ids)) throw new CallerFault("RECURATION_ALLOWLIST_SCREEN_IDS_INVALID", 409);
  const screenIds = rule.screen_ids as unknown[];
  if (!screenIds.every((item) => Number.isInteger(item))) {
    throw new CallerFault("RECURATION_ALLOWLIST_SCREEN_IDS_INVALID", 409);
  }
  const integerIds = screenIds as number[];
  if (new Set(integerIds).size !== integerIds.length) {
    throw new CallerFault("RECURATION_ALLOWLIST_SCREEN_IDS_DUPLICATED", 409);
  }
  if (!Number.isInteger(rule.authorized_screen_count) || (rule.authorized_screen_count as number) < 0) {
    throw new CallerFault("RECURATION_ALLOWLIST_AUTHORIZED_COUNT_INVALID", 409);
  }
  if (integerIds.length !== rule.authorized_screen_count) {
    throw new CallerFault("RECURATION_ALLOWLIST_COUNT_MISMATCH", 409);
  }

  return { ruleId: ALLOWLIST_RULE_ID, observedAt, screenIds: [...integerIds] };
}

async function readRecurationAuthority(config: CallerConfig, deps: RuntimeDeps): Promise<RecurationAuthority> {
  let response: Response;
  try {
    response = await deps.fetchFn(`${config.supabaseUrl}/rest/v1/rpc/${ALLOWLIST_RPC}`, {
      method: "POST",
      headers: {
        apikey: config.serviceRoleKey,
        authorization: `Bearer ${config.serviceRoleKey}`,
        "content-type": "application/json",
      },
      body: "{}",
      signal: AbortSignal.timeout(config.defaultTimeoutMs),
    });
  } catch {
    throw new CallerFault("RECURATION_ALLOWLIST_RPC_FETCH_FAILED", 502);
  }
  if (response.status !== 200) {
    throw new CallerFault("RECURATION_ALLOWLIST_RPC_HTTP_ERROR", 502, { rpc_status: response.status });
  }
  const payload = await parseJsonObject(response, "RECURATION_ALLOWLIST_RPC_RESPONSE_INVALID");
  return validateAllowlist(payload);
}

async function consumeProfileRuntimeTicket(
  config: CallerConfig,
  deps: RuntimeDeps,
  ticket: string,
  executionId: string,
  pantallaId: number,
): Promise<Record<string, unknown>> {
  const pTransport={p_ticket:ticket,p_execution_id:executionId,p_pantalla_id:pantallaId,p_consumer:CONTEXT_PACK_CONSUMER};
  const pFault=validateLfIgTransport("CALLER_PROFILE_TICKET",pTransport,IG_RPC_REQUIRED[RUNTIME_TICKET_RPC] ?? []);
  if(pFault) throw new CallerFault(pFault.code,400,{field:pFault.field,downstream_call_attempted:false});
  const response = await deps.fetchFn(`${config.supabaseUrl}/rest/v1/rpc/${RUNTIME_TICKET_RPC}`, {
    method: "POST",
    headers: {
      apikey: config.serviceRoleKey,
      authorization: `Bearer ${config.serviceRoleKey}`,
      "content-type": "application/json",
    },
    body: JSON.stringify({
      p_ticket: ticket,
      p_execution_id: executionId,
      p_pantalla_id: pantallaId,
      p_consumer: CONTEXT_PACK_CONSUMER,
    }),
    signal: AbortSignal.timeout(15_000),
  });
  if (response.status !== 200) {
    throw new CallerFault("PROFILE_RUNTIME_TICKET_RPC_HTTP_ERROR", 502, { rpc_status: response.status });
  }
  return await parseJsonObject(response, "PROFILE_RUNTIME_TICKET_RPC_RESPONSE_INVALID");
}

async function callRuntime(
  config: CallerConfig,
  deps: RuntimeDeps,
  slug: string,
  body: Record<string, unknown>,
  timeoutMs = config.defaultTimeoutMs,
  preserveBlocked409 = false,
  requiredFields: readonly string[] = IG_RUNTIME_REQUIRED[slug] ?? [],
): Promise<Record<string, unknown>> {
  const preflight = validateLfIgTransport("CALLER_EDGE:" + slug, body, requiredFields);
  if(preflight) throw new CallerFault(preflight.code,400,{field:preflight.field,downstream_call_attempted:false});
  const response = await deps.fetchFn(`${config.supabaseUrl}/functions/v1/${slug}`, {
    method: "POST",
    headers: {
      authorization: `Bearer ${config.serviceRoleKey}`,
      "content-type": "application/json",
    },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(timeoutMs),
  });
  const text = await response.text();
  let payload: Record<string, unknown>;
  try {
    const parsed = text ? JSON.parse(text) : {};
    payload = parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed as Record<string, unknown> : { raw: text.slice(0, 1000) };
  } catch {
    payload = { raw: text.slice(0, 1000) };
  }
  if (!response.ok) {
    // LF-AUD-UI-05: preserve complete findings on governed HTTP409 BLOCKED.
    const nested = payload.result && typeof payload.result === "object" &&
      !Array.isArray(payload.result) ? payload.result as Record<string, unknown> : {};
    if (preserveBlocked409 && response.status === 409 &&
        (payload.status === "BLOCKED" || nested.status === "BLOCKED")) {
      return payload;
    }
    throw new Error(`${slug.toUpperCase()}_${response.status}:${JSON.stringify(payload).slice(0, 1500)}`);
  }
  return payload;
}

// IG executes via a durable database queue. OIDC stays the HTTP trust boundary.
async function inputGovQueueRpc(
  config: CallerConfig, deps: RuntimeDeps,
  rpcName: "fn_input_governance_queue_submit_oidc_v1" | "fn_input_governance_queue_poll_oidc_v1",
  body: Record<string, unknown>,
): Promise<Record<string, unknown>> {
  const preflight=validateLfIgTransport("CALLER_IG_QUEUE:"+rpcName,body,IG_RPC_REQUIRED[rpcName] ?? []);
  if(preflight) throw new CallerFault(preflight.code,400,{field:preflight.field,downstream_call_attempted:false});
  const response = await deps.fetchFn(`${config.supabaseUrl}/rest/v1/rpc/${rpcName}`, {
    method: "POST",
    headers: {
      apikey: config.serviceRoleKey,
      authorization: `Bearer ${config.serviceRoleKey}`,
      "content-type": "application/json",
    },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(15_000),
  });
  const raw = await response.text();
  let payload: Record<string, unknown>;
  try {
    const parsed = raw ? JSON.parse(raw) : {};
    payload = parsed && typeof parsed === "object" && !Array.isArray(parsed)
      ? parsed as Record<string, unknown> : { error: "RPC_RESPONSE_INVALID" };
  } catch {
    throw new CallerFault("IG_DIRECT_QUEUE_RPC_INVALID_JSON", 502);
  }
  if (!response.ok) {
    throw new CallerFault("IG_DIRECT_QUEUE_RPC_REJECTED", 502, {
      rpc: rpcName, rpc_status: response.status,
      error_code: typeof payload.code === "string" ? payload.code : "UNKNOWN",
    });
  }
  return payload;
}

async function materializeScreen(
  config: CallerConfig,
  deps: RuntimeDeps,
  screen: { pantalla_id: number; codigo?: string },
  consumer: string,
  timeoutMs: number,
  oidcRunId: string,
  resumeRequestId?: number,
) {
  if (!/^[1-9][0-9]{4,19}$/.test(oidcRunId)) {
    throw new CallerFault("IG_QUEUE_OIDC_RUN_ID_INVALID", 401);
  }
  const submitted = resumeRequestId === undefined
    ? await inputGovQueueRpc(config, deps, "fn_input_governance_queue_submit_oidc_v1", {
      p_pantalla_id: screen.pantalla_id, p_consumer: consumer, p_oidc_run_id: oidcRunId,
    })
    : { request_id: resumeRequestId };
  const requestId = Number(submitted.request_id);
  if (!Number.isSafeInteger(requestId) || requestId < 1) {
    throw new CallerFault("IG_DIRECT_QUEUE_RECEIPT_INVALID", 502);
  }
  const deadline = Date.now() + Math.min(timeoutMs, 110_000);
  let snapshot: Record<string, unknown> = {};
  while (Date.now() < deadline) {
    snapshot = await inputGovQueueRpc(config, deps, "fn_input_governance_queue_poll_oidc_v1", {
      p_request_id: requestId, p_oidc_run_id: oidcRunId,
    });
    if (snapshot.queue_status === "DONE" || snapshot.queue_status === "ERROR") break;
    await new Promise<void>((resolve) => setTimeout(resolve, 4_000));
  }
  const done = snapshot.queue_status === "DONE";
  const failed = snapshot.queue_status === "ERROR";
  const currentStatus = done
    ? (typeof snapshot.status === "string" ? snapshot.status : "BLOCKED")
    : failed ? "BLOCKED" : "CONTINUATION_REQUIRED";
  return {
    ...screen, consumer, status: currentStatus,
    run_id: snapshot.run_id ?? null,
    payload: {
      transport: "DIRECT_SQL_PERSISTED_QUEUE_V1",
      request_id: requestId,
      queue_status: snapshot.queue_status ?? "QUEUED",
      next_action: done || failed ? "NONE" : "POLL_SAME_REQUEST",
      result: snapshot.result ?? null,
      step_count: snapshot.step_count ?? 0,
      error_code: failed ? snapshot.error_code ?? "IG_QUEUE_FAILED" : null,
    },
  };
}

function withAuthority(caller: Record<string, unknown>, authority: RecurationAuthority): Record<string, unknown> {
  return {
    ...caller,
    recuration_rule_id: authority.ruleId,
    recuration_rule_observed_at: authority.observedAt,
  };
}

export function createHandler(deps: RuntimeDeps): (req: Request) => Promise<Response> {
  return async (req: Request): Promise<Response> => {
    try {
      if (req.method !== "POST") return json({ outcome: "BLOCKED", code: "METHOD_NOT_ALLOWED" }, 405);
      const config = loadConfig(deps.getEnv);
      const runtimeTicket = (req.headers.get("x-lf-profile-runtime-ticket") ?? "").trim();

      if (runtimeTicket) {
        let runtimeBody: Record<string, unknown>;
        try {
          const parsed = await req.json();
          if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) throw new Error("invalid");
          runtimeBody = parsed as Record<string, unknown>;
        } catch {
          return json({ outcome: "BLOCKED", code: "INVALID_JSON" }, 400);
        }

        const action = typeof runtimeBody.action === "string" ? runtimeBody.action : "";
        if (action === "profile_skill_runtime_v1") {
          // Existing OIDC Edge transport. The one-use DB ticket fixes the
          // selected skill, approved Edge slug and input; body cannot choose them.
          const executionId = typeof runtimeBody.execution_id === "string"
            ? runtimeBody.execution_id.trim() : "";
          const skillCode = typeof runtimeBody.skill_code === "string"
            ? runtimeBody.skill_code.trim() : "";
          if (!/^[A-Za-z0-9][A-Za-z0-9_-]{10,127}$/.test(executionId)
            || !/^[A-Z][A-Z0-9_]{2,63}$/.test(skillCode)
            || !PROFILE_TICKET_PATTERN.test(runtimeTicket)) {
            return json({outcome:"BLOCKED",code:"PROFILE_SKILL_TICKET_INPUT_INVALID"},400);
          }
          const skillTicketBody={p_ticket:runtimeTicket,p_execution_id:executionId,p_skill_code:skillCode};
          const skillFault=validateLfIgTransport("CALLER_SKILL_TICKET",skillTicketBody,
            IG_RPC_REQUIRED.lf_profile_skill_runtime_ticket_consume_v1);
          if(skillFault) return json({outcome:"BLOCKED",code:skillFault.code,
            field:skillFault.field,downstream_call_attempted:false},400);
          const consumedResponse = await deps.fetchFn(
            `${config.supabaseUrl}/rest/v1/rpc/lf_profile_skill_runtime_ticket_consume_v1`,{
              method:"POST",
              headers:{apikey:config.serviceRoleKey,
                authorization:`Bearer ${config.serviceRoleKey}`,
                "content-type":"application/json"},
              body:JSON.stringify({p_ticket:runtimeTicket,
                p_execution_id:executionId,p_skill_code:skillCode}),
              signal:AbortSignal.timeout(15_000)
            });
          if (!consumedResponse.ok) {
            return json({outcome:"BLOCKED",code:"PROFILE_SKILL_TICKET_RPC_FAILURE"},502);
          }
          const ticket = await parseJsonObject(consumedResponse,
            "PROFILE_SKILL_TICKET_RESULT_INVALID");
          const slug = typeof ticket.runtime_slug==="string"?ticket.runtime_slug:"";
          const body = ticket.request_body;
          if (ticket.authorized!==true || ticket.execution_id!==executionId
              || ticket.skill_code!==skillCode
              || !validSlug(slug)
              || !body || typeof body!=="object" || Array.isArray(body)) {
            return json({outcome:"BLOCKED",code:"PROFILE_SKILL_TICKET_NOT_AUTHORIZED"},403);
          }
          const input = body as Record<string, unknown>;
          const invocationBody = {...input, ticket: runtimeTicket};
          // The consumed SQL ticket is the only source of object identity.
          const isIG = skillCode === "INPUT_GOVERNANCE_CONTEXT_PACK";
          const isAgent = slug === "input-governance-agent-v1";
          const objectRoute = (isIG || isAgent) && ("objeto" in input || input.consumer === "RULE_REVIEW");
          const ig = objectRoute ? igObjectRequest(invocationBody, PROFILE_TICKET_PATTERN) : null;
          const held = {outcome:"BLOCKED", continuation_allowed:false, ledger_readback_required:true,
            production_authorized:false, promotion_authorized:false};
          if (objectRoute && (!ig || !isIG || !isAgent || slug !== config.inputGovernanceSlug ||
              "ticket" in input || ticket.pantalla_id != null || ig.p_objeto.execution_id === executionId)) {
            return json({...held, code:"IG_OBJECT_SCOPE_INVALID"}, 409);
          }
          const authorizedScreen = input.pantalla_id;
          if (authorizedScreen !== undefined &&
              (typeof authorizedScreen !== "number" ||
               !Number.isSafeInteger(authorizedScreen) || authorizedScreen <= 0)) {
            return json({outcome:"BLOCKED",code:"PROFILE_SKILL_TICKET_SCREEN_INVALID"},403);
          }
          const pantallaId = typeof authorizedScreen === "number" ? authorizedScreen : null;
          // A selected skill is independent of the parent profile lifecycle.
          // Cap the one-use ticket invocation; never wait for a full synchronous
          // Curator/Validator recuration. Failed or timed-out skills are findings.
          let result: Record<string, unknown>;
          try {
            result = await callRuntime(config,deps,slug,invocationBody,
              Math.min(config.recurationTimeoutMs, 12_000), false,
              ig ? ["objeto", "consumer", "ticket"] : undefined);
          } catch (error) {
            if (ig) return json({...held, code:"IG_OBJECT_HANDOFF_FAILED"}, 409);
            return json({
              outcome:"BLOCKED",code:"SKILL_RUNTIME_BOUNDED_FAILURE_AS_FINDING",
              execution_id:executionId,skill_code:skillCode,terminal_status:"BLOCKED",
              remediation_action:"INSPECT_SKILL_RUNTIME_AND_RECURATE_CANONICAL_SOURCES",
              error_type:error instanceof Error?error.name:"UNKNOWN",
              production_authorized:false,promotion_authorized:false,
              continuation_allowed:true
            },409);
          }
          const directStatus = typeof result.status==="string"?result.status:"";
          const governed = result.result && typeof result.result==="object"
            && !Array.isArray(result.result)
            ? result.result as Record<string,unknown> : {};
          const terminalStatus = typeof governed.status==="string"
            ? governed.status:directStatus;
          if (ig) {
            // Only the Agent's objectReply envelope may report an observation.
            // Neither a receipt nor a terminal status advances the parent.
            const cycles = result.cycles;
            if (Object.keys(result).length !== 6 || result.runtime !== slug ||
                typeof cycles !== "number" || !Number.isSafeInteger(cycles) || cycles < 1 || cycles > 3 ||
                result.production_authorized !== false || result.promotion_authorized !== false ||
                result.continuation_allowed !== false) {
              return json({...held, code:"IG_OBJECT_REVIEW_REQUIRED"}, 409);
            }
            try {
              const phase = terminalStatus === "BLOCKED" && !("receipt_sha256" in governed)
                ? "execute" : "validator";
              const checked = checkObjectResult(governed, ig.p_objeto, phase);
              if (Object.keys(governed).some(key => !Object.hasOwn(checked, key))) {
                return json({...held, code:"IG_OBJECT_SCOPE_DIVERGENT"}, 409);
              }
              if (terminalStatus !== "VALIDATED") {
                // The ledger owns failure details. Do not relay free-form worker text.
                const observation: Record<string, unknown> = {...checked};
                delete observation.failures;
                return json({...held, code:"IG_OBJECT_REVIEW_REQUIRED",
                  terminal_status:terminalStatus, result:{result:observation}}, 409);
              }
              return json({...held, outcome:"TERMINAL", terminal_status:"VALIDATED",
                execution_id:executionId, skill_code:skillCode, runtime_slug:slug,
                transport:"DIRECT_EDGE_INVOCATION", result:{result:checked}}, 200);
            } catch {
              return json({...held, code:"IG_OBJECT_SCOPE_DIVERGENT"}, 409);
            }
          }
          // The scope comes only from the SQL-consumed one-use ticket.
          // A downstream worker cannot replace that authorized screen.
          if (governed.pantalla_id !== undefined && governed.pantalla_id !== pantallaId) {
            return json({outcome:"BLOCKED",code:"PROFILE_SKILL_RUNTIME_SCREEN_SCOPE_MISMATCH",
              execution_id:executionId,skill_code:skillCode,pantalla_id:pantallaId},409);
          }
          const common = {execution_id:executionId,skill_code:skillCode,
            pantalla_id:pantallaId,
            runtime_slug:slug,transport:"DIRECT_EDGE_INVOCATION",
            queue_required:false,polling_required:false,
            production_authorized:false,promotion_authorized:false,result};
          if (terminalStatus==="VALIDATOR_RESUME_REQUIRED" ||
              directStatus==="VALIDATOR_RESUME_REQUIRED") {
            return json({outcome:"CONTINUATION_REQUIRED",
              code:"SKILL_RUNTIME_VALIDATOR_RESUME_REQUIRED",...common},202);
          }
          if (terminalStatus==="READY") {
            return json({outcome:"TERMINAL",terminal_status:"READY",...common},200);
          }
          if (terminalStatus==="BLOCKED" ||
              terminalStatus==="HUMAN_DECISION_REQUIRED") {
            return json({outcome:"BLOCKED",
              code:"SKILL_RUNTIME_BLOCKED_AS_FINDING",
              terminal_status:terminalStatus,...common},409);
          }
          return json({outcome:"BLOCKED",code:"SKILL_RUNTIME_NON_TERMINAL_AS_FINDING",
            terminal_status:terminalStatus||null,...common},409);
        }
        if (action !== CONTEXT_PACK_RUNTIME_ACTION) {
          return json({ outcome: "BLOCKED", code: "PROFILE_RUNTIME_TICKET_ACTION_MISMATCH" }, 403);
        }
        if (!PROFILE_TICKET_PATTERN.test(runtimeTicket)) {
          return json({ outcome: "BLOCKED", code: "PROFILE_RUNTIME_TICKET_INVALID" }, 401);
        }

        const executionId = typeof runtimeBody.execution_id === "string" ? runtimeBody.execution_id.trim() : "";
        const pantallaId = typeof runtimeBody.pantalla_id === "number" ? runtimeBody.pantalla_id : Number.NaN;
        if (!executionId || executionId.length > 220 || !Number.isInteger(pantallaId) || pantallaId < 1) {
          return json({ outcome: "BLOCKED", code: "PROFILE_RUNTIME_CONTEXT_PACK_INPUT_INVALID" }, 400);
        }

        const ticket = await consumeProfileRuntimeTicket(config, deps, runtimeTicket, executionId, pantallaId);
        if (ticket.authorized !== true) {
          return json({
            outcome: "BLOCKED",
            code: typeof ticket.code === "string" ? ticket.code : "PROFILE_RUNTIME_TICKET_NOT_AUTHORIZED",
          }, 403);
        }

        const caller: Record<string, unknown> = {
          method: "EJECUCION_PERFIL_LF_RUNTIME_TICKET_V1",
          scope: "PROFILE_INPUT_GOVERNANCE_CONTEXT_PACK_V1",
          execution_id: executionId,
          router_reentry: false,
        };
        const result = await callRuntime(
          config,
          deps,
          config.inputGovernanceSlug,
          { pantalla_id: pantallaId, consumer: CONTEXT_PACK_CONSUMER, ticket: runtimeTicket },
          config.recurationTimeoutMs,
          true, // only this ticket-bound IG route preserves HTTP409 BLOCKED
        );

        const directStatus = typeof result.status === "string" ? result.status : "";
        const governed = result.result && typeof result.result === "object" && !Array.isArray(result.result)
          ? result.result as Record<string, unknown>
          : {};
        // Identity scope precedes any material BLOCKED/READY response,
        // including a contradictory top-level 409 carrying third-party findings.
        if (governed.pantalla_id !== undefined && governed.pantalla_id !== pantallaId) {
          return json({
            outcome:"BLOCKED", code:"IG_CONTEXT_PACK_SCREEN_SCOPE_MISMATCH",
            execution_id:executionId, pantalla_id:pantallaId,
            consumer:CONTEXT_PACK_CONSUMER,
          },409);
        }
        const terminalStatus = typeof governed.status === "string" ? governed.status : directStatus;
        // LF-AUD-UI-04: a contradictory BLOCKED/HUMAN result is never READY.
        // Retain the source RAW for the same profile/IG continuation decision.
        if (["BLOCKED", "HUMAN_DECISION_REQUIRED"].includes(directStatus) ||
            ["BLOCKED", "HUMAN_DECISION_REQUIRED"].includes(terminalStatus)) {
          const blockedStatus = [directStatus, terminalStatus].includes("HUMAN_DECISION_REQUIRED")
            ? "HUMAN_DECISION_REQUIRED" : "BLOCKED";
          return json({
            outcome: "BLOCKED",
            code: blockedStatus === "HUMAN_DECISION_REQUIRED"
              ? "IG_CONTEXT_PACK_HUMAN_DECISION_REQUIRED"
              : "IG_CONTEXT_PACK_BLOCKED",
            execution_id: executionId,
            pantalla_id: pantallaId,
            consumer: CONTEXT_PACK_CONSUMER,
            terminal_status: blockedStatus,
            transport: "DIRECT_EDGE_INVOCATION",
            result,
          }, 409);
        }
        if (governed.pantalla_id !== undefined && governed.pantalla_id !== pantallaId) {
          return json({outcome:"BLOCKED",code:"IG_CONTEXT_PACK_SCREEN_SCOPE_MISMATCH",
            execution_id:executionId,pantalla_id:pantallaId,consumer:CONTEXT_PACK_CONSUMER},409);
        }

        if (directStatus === "VALIDATOR_RESUME_REQUIRED" || terminalStatus === "VALIDATOR_RESUME_REQUIRED") {
          return json({
            outcome: "CONTINUATION_REQUIRED",
            code: "IG_CONTEXT_PACK_VALIDATOR_RESUME_REQUIRED",
            scope: "PROFILE_INPUT_GOVERNANCE_CONTEXT_PACK_V1",
            caller,
            execution_id: executionId,
            pantalla_id: pantallaId,
            consumer: CONTEXT_PACK_CONSUMER,
            transport: "DIRECT_EDGE_INVOCATION",
            queue_required: false,
            polling_required: false,
            result,
          }, 202);
        }

        if (!["READY", "HUMAN_DECISION_REQUIRED", "BLOCKED"].includes(terminalStatus)) {
          return json({
            outcome: "BLOCKED",
            code: "IG_CONTEXT_PACK_NON_TERMINAL_RESULT",
            scope: "PROFILE_INPUT_GOVERNANCE_CONTEXT_PACK_V1",
            caller,
            execution_id: executionId,
            pantalla_id: pantallaId,
            consumer: CONTEXT_PACK_CONSUMER,
            terminal_status: terminalStatus || null,
            transport: "DIRECT_EDGE_INVOCATION",
            result,
          }, 409);
        }

        // LF-AUD-UI-03: a READY IG receipt must identify the exact screen,
        // consumer and current run; no sibling/stale result may be reused.
        if (terminalStatus === "READY") {
          const observedRun = governed.run_id;
          const observedTime = governed.generated_at;
          const generatedMs = typeof observedTime === "string"
            ? Date.parse(observedTime) : Number.NaN;
          const ageMs = Date.now() - generatedMs;
          if (governed.pantalla_id !== pantallaId ||
              governed.consumer !== CONTEXT_PACK_CONSUMER ||
              typeof observedRun !== "number" ||
              !Number.isSafeInteger(observedRun) || observedRun < 1) {
            return json({
              outcome:"BLOCKED",code:"IG_CONTEXT_PACK_READY_IDENTITY_INVALID",
              execution_id:executionId,pantalla_id:pantallaId,
              consumer:CONTEXT_PACK_CONSUMER,terminal_status:terminalStatus,
              result,
            },409);
          }
          if (governed.execution_mode !== "REUSE_COMPLETED_CURRENT_RUN" ||
              !Number.isFinite(generatedMs) ||
              ageMs < -300_000 || ageMs > 300_000) {
            return json({
              outcome:"BLOCKED",code:"IG_CONTEXT_PACK_READY_CURRENTNESS_UNVERIFIED",
              execution_id:executionId,pantalla_id:pantallaId,
              consumer:CONTEXT_PACK_CONSUMER,terminal_status:terminalStatus,
              result,
            },409);
          }
        }

        if (terminalStatus !== "READY") {
          return json({
            outcome: "BLOCKED",
            code: terminalStatus === "HUMAN_DECISION_REQUIRED"
              ? "IG_CONTEXT_PACK_HUMAN_DECISION_REQUIRED"
              : "IG_CONTEXT_PACK_BLOCKED",
            scope: "PROFILE_INPUT_GOVERNANCE_CONTEXT_PACK_V1",
            caller,
            execution_id: executionId,
            pantalla_id: pantallaId,
            consumer: CONTEXT_PACK_CONSUMER,
            terminal_status: terminalStatus,
            transport: "DIRECT_EDGE_INVOCATION",
            result,
          }, 409);
        }

        return json({
          outcome: "TERMINAL",
          scope: "PROFILE_INPUT_GOVERNANCE_CONTEXT_PACK_V1",
          caller,
          execution_id: executionId,
          pantalla_id: pantallaId,
          consumer: CONTEXT_PACK_CONSUMER,
          terminal_status: terminalStatus,
          run_id: governed.run_id ?? null,
          transport: "DIRECT_EDGE_INVOCATION",
          queue_required: false,
          polling_required: false,
          result,
        });
      }

      const { payload: claims, identity } = await requireOidc(req, config, deps);

      let body: Record<string, unknown>;
      try {
        const parsed = await req.json();
        if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) throw new Error("invalid");
        body = parsed as Record<string, unknown>;
      } catch {
        return json({ outcome: "BLOCKED", code: "INVALID_JSON" }, 400);
      }

      const action = typeof body.action === "string" ? body.action : "";
      // Router derives only: neither a direct profile call nor a relay writer.
      if (action === ROUTER_PROFILE_ADMIT_ACTION || action === PROFILE_EXECUTION_BEGIN_ACTION) {
        return json({outcome:"BLOCKED",
          code:"ROUTER_PROFILE_DIRECT_OR_INTERMEDIATE_CALL_RETIRED"}, 410);
      }
      const isRecurationIdentity = identity.scope === "INPUT_GOVERNANCE_RECURATION_ONLY";
      const isPrivateTrainIdentity = identity.scope === "PROFILE_NATIVE_PRIVATE_TRAIN_ONLY";
      const isNativeContinuationIdentity = identity.scope === "PROFILE_NATIVE_CONTINUATION_ONLY" || isPrivateTrainIdentity;
      const isSalyP5Action = (SALY_P5_ACTIONS as readonly string[]).includes(action);
      const isNativeContinuationAction = action === NUCLEO_RULE_ACTION || isSalyP5Action || (PROFILE_CONTINUATION_ACTIONS as readonly string[]).includes(action);
      const isProfileNativeBeginAction = action === PROFILE_NATIVE_BEGIN_ACTION || action === PROFILE_PHRASE_BEGIN_ACTION;
      // Only the signed, exact main Issue workflow may supply its ephemeral scoped
      // installation token, over TLS and never in the JSON body or RPC headers.
      const privateReadToken = req.headers.get("x-lf-private-native-read-token");
      if (isPrivateTrainIdentity) {
        const hasRef=Object.prototype.hasOwnProperty.call(body,"private_material_ref");
        const keys=Object.keys(body).sort().join("|");
        const preparation=action===PROFILE_SOURCE_BIND_ACTION ? keys==="action|execution_id" :
          keys==="action|execution_id|source_digest|source_revision" ||
          // Rule names only; profile_continuation validates each one and SQL reads the text.
          keys==="action|execution_id|rule_refs|source_digest|source_revision" ||
          (keys==="action|execution_id|finalize_report|source_digest|source_revision" && body.finalize_report===true);
        if ((action!==PROFILE_SOURCE_BIND_ACTION && action!==PROFILE_CONTINUE_ACTION) ||
            (hasRef ? privateReadToken===null : !preparation || privateReadToken!==null))
          return json({outcome:"BLOCKED",code:"PRIVATE_NATIVE_TRAIN_ACTION_SCOPE_INVALID"},403);
      }
      if (privateReadToken !== null && (!isPrivateTrainIdentity || claims.event_name !== "issues" ||
          (action !== PROFILE_SOURCE_BIND_ACTION && action !== PROFILE_CONTINUE_ACTION) ||
          !Object.prototype.hasOwnProperty.call(body,"private_material_ref") ||
          // Installation credentials are opaque: legacy and stateless JWT formats
          // are validated by GitHub against the exact installation/repository.
          privateReadToken.length > 8192 || !/^[\x21-\x7e]+$/.test(privateReadToken))) {
        return json({outcome:"BLOCKED",code:"PRIVATE_NATIVE_TEMPORARY_TOKEN_SCOPE_INVALID"},403);
      }
      if (isNativeContinuationIdentity && !isNativeContinuationAction && !isProfileNativeBeginAction) {
        return json({ outcome: "BLOCKED", code: "NATIVE_CONTINUATION_OIDC_ACTION_SCOPE_MISMATCH" }, 403);
      }
      if (isProfileNativeBeginAction && !isNativeContinuationIdentity) {
        return json({outcome:"BLOCKED",code:"PROFILE_NATIVE_BEGIN_EXACT_OIDC_REQUIRED"},403);
      }
      if (isNativeContinuationAction && !isNativeContinuationIdentity) {
        return json({ outcome: "BLOCKED", code: "NATIVE_CONTINUATION_EXACT_OIDC_IDENTITY_REQUIRED" }, 403);
      }
      const isCp2Action = action === CP2_PREFLIGHT_ACTION || action === CP2_EXECUTE_ACTION;
      if (isCp2Action && identity.method !== "GITHUB_ACTIONS_OIDC_INPUT_GOV_RECURATION_DISPATCH_V1") {
        return json({outcome: "BLOCKED", code: "CP2_EXACT_DISPATCH_OIDC_IDENTITY_REQUIRED"}, 403);
      }
      if (
        isRecurationIdentity &&
        action !== RECURATION_ACTION &&
        action !== RECURATION_POLL_ACTION &&
        action !== CONTEXT_PACK_ACTION &&
        !isCp2Action
      ) {
        return json({
          outcome: "BLOCKED",
          code: "OIDC_ACTION_SCOPE_MISMATCH",
          allowed_actions: [RECURATION_ACTION, RECURATION_POLL_ACTION, CONTEXT_PACK_ACTION],
        }, 403);
      }
      if (
        !isRecurationIdentity &&
        (action === RECURATION_ACTION || action === RECURATION_POLL_ACTION || action === CONTEXT_PACK_ACTION)
      ) {
        return json({ outcome: "BLOCKED", code: "RECURATION_CALLER_IDENTITY_REQUIRED" }, 403);
      }

      const runId = String(claims.run_id);
      const workflowSha = String(claims.workflow_sha);
      const caller: Record<string, unknown> = {
        method: identity.method,
        scope: identity.scope,
        repository: config.repository,
        workflow_ref: identity.workflowRef,
        run_id: runId,
        workflow_sha: workflowSha,
      };
      if (isRecurationIdentity) caller.workflow_name = config.recurationWorkflowName;

      if (action === NUCLEO_RULE_ACTION) {
        return await handleNucleoRule(body,(req.headers.get("authorization")??"").slice(7).trim(),async args=>{
          const response=await deps.fetchFn(config.supabaseUrl+"/rest/v1/rpc/lf_nucleo_rule_governed_v1",{
            method:"POST",headers:{apikey:config.serviceRoleKey,authorization:"Bearer "+config.serviceRoleKey,"content-type":"application/json"},
            body:JSON.stringify(args),signal:AbortSignal.timeout(config.defaultTimeoutMs)});
          if(!response.ok)throw new Error("NUCLEO_RPC_REJECTED");
          return await response.json();
        },json);
      }
      if (isSalyP5Action) {
        // P5 must not traverse the legacy profile workflow transport.
        return json({ outcome: "BLOCKED", code: "SALY_P5_ISSUE_TRANSPORT_RETIRED" }, 410);
      }
      if (isNativeContinuationAction) {
        return await handleProfileContinuation(
          action,
          body,
          config,
          deps.fetchFn,
          String(claims.workflow_sha),
          { method: identity.method, repository: config.repository, workflow_ref: identity.workflowRef, run_id: runId, workflow_sha: workflowSha, event_name: String(claims.event_name) },
          privateReadToken ?? undefined,
          isPrivateTrainIdentity,
        );
      }

      if (isCp2Action) {
        // Authorization is rechecked via the canonical read-only release context
        // before each new Edge invocation, never via the SQL recuration queue.
        const out = await executeCp2(config, deps.fetchFn, action, body);
        return json({...out.result, caller}, out.status);
      }

      if (action === CONTEXT_PACK_ACTION) {
        if (identity.method !== "GITHUB_ACTIONS_OIDC_INPUT_GOV_RECURATION_DISPATCH_V1") {
          return json({
            outcome: "BLOCKED",
            code: "CONTEXT_PACK_EXACT_DISPATCH_OIDC_IDENTITY_REQUIRED",
            caller,
          }, 403);
        }

        const pantallaId = typeof body.pantalla_id === "number" ? body.pantalla_id : Number.NaN;
        if (!Number.isInteger(pantallaId) || pantallaId < 1) {
          return json({ outcome: "BLOCKED", code: "CONTEXT_PACK_SCREEN_ID_INVALID", caller }, 400);
        }

        const authority = await readRecurationAuthority(config, deps);
        const auditedCaller = withAuthority(caller, authority);
        if (!authority.screenIds.includes(pantallaId)) {
          return json({
            outcome: "BLOCKED",
            code: "CONTEXT_PACK_SCREEN_NOT_ALLOWED",
            caller: auditedCaller,
            pantalla_id: pantallaId,
            allowed_pantalla_ids: authority.screenIds,
          }, 400);
        }

        const result = await callRuntime(
          config,
          deps,
          config.inputGovernanceSlug,
          { pantalla_id: pantallaId, consumer: CONTEXT_PACK_CONSUMER },
          config.recurationTimeoutMs,
        );

        const directStatus = typeof result.status === "string" ? result.status : "";
        const governed = result.result && typeof result.result === "object" && !Array.isArray(result.result)
          ? result.result as Record<string, unknown>
          : {};
        const terminalStatus = typeof governed.status === "string"
          ? governed.status
          : directStatus;

        if (directStatus === "VALIDATOR_RESUME_REQUIRED" || terminalStatus === "VALIDATOR_RESUME_REQUIRED") {
          return json({
            outcome: "CONTINUATION_REQUIRED",
            code: "IG_CONTEXT_PACK_VALIDATOR_RESUME_REQUIRED",
            scope: "PROFILE_INPUT_GOVERNANCE_CONTEXT_PACK_V1",
            caller: auditedCaller,
            pantalla_id: pantallaId,
            consumer: CONTEXT_PACK_CONSUMER,
            transport: "DIRECT_EDGE_INVOCATION",
            queue_required: false,
            polling_required: false,
            result,
          }, 202);
        }

        if (!["READY", "HUMAN_DECISION_REQUIRED", "BLOCKED"].includes(terminalStatus)) {
          return json({
            outcome: "BLOCKED",
            code: "IG_CONTEXT_PACK_NON_TERMINAL_RESULT",
            scope: "PROFILE_INPUT_GOVERNANCE_CONTEXT_PACK_V1",
            caller: auditedCaller,
            pantalla_id: pantallaId,
            consumer: CONTEXT_PACK_CONSUMER,
            terminal_status: terminalStatus || null,
            transport: "DIRECT_EDGE_INVOCATION",
            result,
          }, 409);
        }

        if (terminalStatus !== "READY") {
          return json({
            outcome: "BLOCKED",
            code: terminalStatus === "HUMAN_DECISION_REQUIRED"
              ? "IG_CONTEXT_PACK_HUMAN_DECISION_REQUIRED"
              : "IG_CONTEXT_PACK_BLOCKED",
            scope: "PROFILE_INPUT_GOVERNANCE_CONTEXT_PACK_V1",
            caller: auditedCaller,
            pantalla_id: pantallaId,
            consumer: CONTEXT_PACK_CONSUMER,
            terminal_status: terminalStatus,
            transport: "DIRECT_EDGE_INVOCATION",
            result,
          }, 409);
        }

        return json({
          outcome: "TERMINAL",
          scope: "PROFILE_INPUT_GOVERNANCE_CONTEXT_PACK_V1",
          caller: auditedCaller,
          pantalla_id: pantallaId,
          consumer: CONTEXT_PACK_CONSUMER,
          terminal_status: terminalStatus,
          run_id: governed.run_id ?? null,
          transport: "DIRECT_EDGE_INVOCATION",
          queue_required: false,
          polling_required: false,
          result,
        });
      }

      if (action === RECURATION_ACTION || action === RECURATION_POLL_ACTION) {
        if (Object.prototype.hasOwnProperty.call(body, "pantalla_ids")) {
          return json({ outcome: "BLOCKED", code: "RECURATION_SINGLE_SCREEN_REQUIRED", caller }, 400);
        }
        const pantallaId = typeof body.pantalla_id === "number" ? body.pantalla_id : Number.NaN;
        if (!Number.isInteger(pantallaId)) {
          return json({ outcome: "BLOCKED", code: "RECURATION_SCREEN_ID_INVALID", caller }, 400);
        }

        const authority = await readRecurationAuthority(config, deps);
        const auditedCaller = withAuthority(caller, authority);
        if (!authority.screenIds.includes(pantallaId)) {
          return json({
            outcome: "BLOCKED",
            code: "RECURATION_SCREEN_NOT_ALLOWED",
            caller: auditedCaller,
            pantalla_id: pantallaId,
            allowed_pantalla_ids: authority.screenIds,
          }, 400);
        }

        const requestId = action === RECURATION_POLL_ACTION ? Number(body.request_id) : undefined;
        if (action === RECURATION_POLL_ACTION && (requestId === undefined || !Number.isSafeInteger(requestId) || requestId < 1)) {
          return json({ outcome: "BLOCKED", code: "IG_QUEUE_POLL_REQUEST_ID_INVALID" }, 400);
        }
        if (action === RECURATION_ACTION && Object.prototype.hasOwnProperty.call(body, "request_id")) {
          return json({ outcome: "BLOCKED", code: "IG_QUEUE_POLL_ACTION_REQUIRED" }, 400);
        }
        const result = await materializeScreen(
          config,
          deps,
          { pantalla_id: pantallaId },
          STORY_CREATOR_CONSUMER,
          config.recurationTimeoutMs,
          runId,
          requestId,
        );
        const terminal = typeof result.status === "string" &&
          result.status.length > 0 &&
          !["CONTINUATION_REQUIRED", "VALIDATOR_CONTINUE_REQUIRED", "VALIDATOR_RUNTIME_REQUIRED"].includes(result.status);
        if (!terminal) {
          return json({
            outcome: "CONTINUATION_REQUIRED",
            code: "IG_DIRECT_QUEUE_STILL_PROCESSING",
            scope: "IG_CURATOR_VALIDATOR_REFACTOR_V2_N2",
            caller: auditedCaller, consumer: STORY_CREATOR_CONSUMER,
            pantalla_id: pantallaId, result,
          }, 202);
        }
        // Completion of a queue is not authorization: BLOCKED/HUMAN still fail closed.
        if (result.status !== "READY") {
          return json({
            outcome: "BLOCKED",
            code: "IG_DIRECT_FINAL_NOT_READY",
            scope: "IG_CURATOR_VALIDATOR_REFACTOR_V2_N2",
            caller: auditedCaller,
            pantalla_id: pantallaId,
            consumer: STORY_CREATOR_CONSUMER,
            terminal_status: result.status,
            result,
          }, 409);
        }
        return json({
          outcome: "TERMINAL",
          scope: "IG_CURATOR_VALIDATOR_REFACTOR_V2_N2",
          caller: auditedCaller,
          consumer: STORY_CREATOR_CONSUMER,
          pantalla_id: pantallaId,
          terminal_status: result.status,
          run_id: result.run_id,
          result,
        });
      }

      if (action === SCREEN_ACTION) {
        const codigo = typeof body.codigo === "string" ? body.codigo : "";
        const screen = PILOT_SCREENS.find((item) => item.codigo === codigo);
        if (!screen) return json({ outcome: "BLOCKED", code: "PILOT_SCREEN_NOT_ALLOWED", caller, codigo }, 400);
        const result = await materializeScreen(config, deps, screen, STORY_CREATOR_CONSUMER, config.defaultTimeoutMs, runId);
        const ready = result.status === "READY";
        return json({
          outcome: ready ? "READY" : "BLOCKED",
          caller,
          required_count: 1,
          ready_count: ready ? 1 : 0,
          result,
        }, ready ? 200 : 409);
      }

      if (action === B2B_ACTION) {
        const codigo = typeof body.codigo === "string" ? body.codigo : "";
        const screen = B2B_402_SCREENS.find((item) => item.codigo === codigo);
        if (!screen) return json({ outcome: "BLOCKED", code: "B2B_402_SCREEN_NOT_ALLOWED", caller, codigo }, 400);
        const result = await materializeScreen(config, deps, screen, MANUAL_CONSUMER, config.defaultTimeoutMs, runId);
        const ready = result.status === "READY";
        return json({
          outcome: ready ? "READY" : "BLOCKED",
          scope: "LF_EMPRESA_ISSUE_402",
          caller,
          required_count: 1,
          ready_count: ready ? 1 : 0,
          result,
        }, ready ? 200 : 409);
      }

      if (action === PILOT_ACTION) {
        const results: Record<string, unknown>[] = [];
        for (const screen of PILOT_SCREENS) results.push(await materializeScreen(config, deps, screen, STORY_CREATOR_CONSUMER, config.defaultTimeoutMs, runId));
        const readyCount = results.filter((item) => item.status === "READY").length;
        return json({
          outcome: readyCount === PILOT_SCREENS.length ? "READY" : "BLOCKED",
          caller,
          ready_count: readyCount,
          required_count: PILOT_SCREENS.length,
          results,
        }, readyCount === PILOT_SCREENS.length ? 200 : 409);
      }

      if (action === PROFILE_NATIVE_BEGIN_ACTION || action === PROFILE_PHRASE_BEGIN_ACTION) {
        // Profile-owned operation only. Router transports context and never calls
        // this action. The OIDC bearer authorizes the trusted existing workflow.
        // The service-role key stays in this Edge and is never put into the context.
        if (!isNativeContinuationIdentity) {
          return json({outcome:"BLOCKED",code:"PROFILE_NATIVE_BEGIN_EXACT_OIDC_REQUIRED"},403);
        }
        let context: unknown = body.context;
        if (action === PROFILE_PHRASE_BEGIN_ACTION) {
          // One Issue contains a literal phrase and *model-authored* bounded
          // semantic decisions. Only the canonical Router V2 functions derive
          // Gate2 here. No Gate2 is accepted or transported in the Issue.
          const requestText = body.request_text;
          const stage1 = body.stage1_decision;
          const semantic = body.profile_semantic_decision;
          if (typeof requestText !== "string" || !requestText.trim() ||
              requestText.length > 8000 ||
              !stage1 || typeof stage1 !== "object" || Array.isArray(stage1) ||
              !semantic || typeof semantic !== "object" || Array.isArray(semantic)) {
            return json({outcome:"BLOCKED",code:"PROFILE_PHRASE_INPUT_INVALID"},400);
          }
          const stage = stage1 as Record<string,unknown>;
          const judge = semantic as Record<string,unknown>;
          if (stage.schema_version !== "LF_ROUTER_STAGE1_V2" ||
              stage.texto_original !== requestText ||
              stage.downstream_execution_allowed !== false ||
              typeof stage.negocio_codigo !== "string" || !stage.negocio_codigo.trim() ||
              stage.es_operacion !== true ||
              judge.decision !== "SELECTED" ||
              typeof judge.selected_profile_code !== "string" ||
              !judge.selected_profile_code) {
            return json({outcome:"BLOCKED",code:"PROFILE_PHRASE_SEMANTIC_INPUT_INVALID"},400);
          }
          const rpcRoute = async (fn:string, input:Record<string,unknown>) => {
            const response = await deps.fetchFn(
              `${config.supabaseUrl}/rest/v1/rpc/${fn}`,{
                method:"POST",
                headers:{apikey:config.serviceRoleKey,
                  authorization:`Bearer ${config.serviceRoleKey}`,
                  "content-type":"application/json"},
                body:JSON.stringify(input),signal:AbortSignal.timeout(15_000)
              });
            if (!response.ok) return null;
            return await parseJsonObject(response,"PROFILE_PHRASE_ROUTER_RPC_RESPONSE_INVALID");
          };
          const r0 = await rpcRoute("lf_router_pipeline_context_begin_v2",
            {p_request_text:requestText});
          if (!r0 || r0.status !== "STAGE1_REQUIRED" ||
              typeof r0.context_token !== "string")
            return json({outcome:"BLOCKED",code:"PROFILE_PHRASE_ROUTER_BEGIN_NOT_READY"},409);
          const r1 = await rpcRoute("lf_router_pipeline_context_stage1_submit_v2",
            {p_context_token:r0.context_token,p_stage1:stage});
          if (!r1 || r1.status !== "NEXT_TRANSITION_READY" ||
              typeof r1.context_token !== "string" ||
              (r1.stage1_validation as Record<string,unknown>|undefined)?.valid !== true)
            return json({outcome:"BLOCKED",code:"PROFILE_PHRASE_STAGE1_NOT_VALID"},409);
          const r2 = await rpcRoute("lf_router_pipeline_context_profile_semantic_submit_v2",
            {p_context_token:r1.context_token,p_raw:JSON.stringify(judge)});
          if (!r2 || r2.status !== "GATE2_DERIVED_PENDING_GOVERNED_ADMISSION" ||
              r2.transport_mode !== "CONTEXT_TRANSPORT" ||
              (r2.semantic_validation as Record<string,unknown>|undefined)?.status !== "VALID" ||
              (r2.semantic_validation as Record<string,unknown>|undefined)?.selected_profile_code !== judge.selected_profile_code) {
            return json({outcome:"BLOCKED",code:"PROFILE_PHRASE_GATE2_NOT_VALID"},409);
          }
          context = r2;
        }
        if (!context || typeof context !== "object" || Array.isArray(context)) {
          return json({ outcome: "BLOCKED", code: "PROFILE_EXECUTION_CONTEXT_REQUIRED" }, 400);
        }
        const envelope = context as Record<string, unknown>;
        if (envelope.schema_version !== "LF_ROUTER_EXECUTION_PIPELINE_V1" ||
            envelope.status !== "GATE2_DERIVED_PENDING_GOVERNED_ADMISSION" ||
            envelope.transport_mode !== "CONTEXT_TRANSPORT") {
          return json({ outcome: "BLOCKED", code: "PROFILE_EXECUTION_CONTEXT_ENVELOPE_INVALID" }, 400);
        }
        const mode = body.executor_mode;
        if (mode !== "GPT_NATIVE" && mode !== "CLAUDE_NATIVE") {
          return json({ outcome: "BLOCKED", code: "PROFILE_EXECUTION_NATIVE_MODE_REQUIRED" }, 400);
        }
        // Re-admit from the SAME canonical context immediately before the write;
        // never trust a handoff sent by the caller.
        const admissionResponse = await deps.fetchFn(
          `${config.supabaseUrl}/rest/v1/rpc/lf_router_pipeline_context_profile_admit_v2`,
          { method: "POST", headers: {
              apikey: config.serviceRoleKey, authorization: `Bearer ${config.serviceRoleKey}`,
              "content-type": "application/json",
            }, body: JSON.stringify({ p_context: context, p_executor_mode: mode }),
            signal: AbortSignal.timeout(15_000) },
        );
        const admission = await parseJsonObject(admissionResponse, "PROFILE_EXECUTION_ADMISSION_RESPONSE_INVALID");
        if (!admissionResponse.ok || admission.status !== "PROFILE_HANDOFF_READY" ||
            admission.write_performed !== false ||
            (admission.execution_id !== null && admission.execution_id !== undefined) ||
            admission.executor_mode !== mode ||
            !admission.router_profile_handoff || typeof admission.router_profile_handoff !== "object") {
          return json({ outcome: "BLOCKED", code: "PROFILE_EXECUTION_ADMISSION_NOT_READY" }, 409);
        }
        // Preserve the EXACT admission handoff for the profile operation. Do not regenerate it
        // through after_gate2_v1 (that creates a different issued_at/fingerprint).
        const handoff = admission.router_profile_handoff as Record<string, unknown>;
        const profile = handoff.profile_code;
        const requestSha = handoff.request_sha256;
        if (handoff.schema_version !== "LF_ROUTER_PROFILE_EXECUTION_HANDOFF_V1" ||
            handoff.operation_code !== "EJECUCION_PERFIL_LF" ||
            handoff.effect_authority !== false ||
            typeof profile !== "string" || !profile ||
            typeof requestSha !== "string" || !/^[0-9a-f]{64}$/.test(requestSha) ||
            typeof handoff.fingerprint_sha256 !== "string" ||
            !/^[0-9a-f]{64}$/.test(handoff.fingerprint_sha256)) {
          return json({ outcome: "BLOCKED", code: "PROFILE_EXECUTION_ADMITTED_HANDOFF_INVALID" }, 409);
        }

        // Canonical target path is data, not a hardcoded profile-to-path mapping.
        const assetResponse = await deps.fetchFn(
          `${config.supabaseUrl}/rest/v1/lf_activos?codigo_activo=eq.${encodeURIComponent(profile)}&tipo_activo=eq.PERFIL&archived_at=is.null&select=codigo_activo,metadata,ruta_esperada&limit=2`,
          { method: "GET", headers: {
              apikey: config.serviceRoleKey, authorization: `Bearer ${config.serviceRoleKey}`,
            }, signal: AbortSignal.timeout(15_000) },
        );
        if (!assetResponse.ok) {
          return json({ outcome: "BLOCKED", code: "PROFILE_EXECUTION_ASSET_READ_FAILED" }, 502);
        }
        const assets = await assetResponse.json();
        if (!Array.isArray(assets) || assets.length !== 1 || assets[0]?.codigo_activo !== profile) {
          return json({ outcome: "BLOCKED", code: "PROFILE_EXECUTION_CANONICAL_ASSET_NOT_UNIQUE" }, 409);
        }
        const metadata = assets[0].metadata && typeof assets[0].metadata === "object" ? assets[0].metadata : {};
        const rawPath = typeof metadata.entrypoint_path === "string" && metadata.entrypoint_path
          ? metadata.entrypoint_path
          : typeof assets[0].ruta_esperada === "string" ? assets[0].ruta_esperada : "";
        const path = rawPath.endsWith(".md") ? rawPath
          : rawPath.endsWith("/") ? rawPath + "SKILL.md" : rawPath + "/SKILL.md";
        if (!new RegExp("^profiles/[a-z0-9_/-]+/SKILL[.]md$").test(path) ||
            path.includes("..") || path.startsWith("/")) {
          return json({ outcome: "BLOCKED", code: "PROFILE_EXECUTION_CANONICAL_PATH_INVALID" }, 409);
        }

        // Request SHA identifies the *text*, not an execution instance.
        // Bind the instance to GitHub's VERIFIED OIDC workflow run_id.
        // A rerun of the same Actions run remains idempotent (same run_id);
        // a fresh issue/workflow with identical text gets a distinct ID.
        // Never accept a user-supplied instance key or move a role secret to Router.
        if (!/^[1-9][0-9]{0,19}$/.test(runId)) {
          return json({ outcome: "BLOCKED", code: "PROFILE_NATIVE_OIDC_RUN_ID_INVALID" }, 401);
        }
        // Stage 1 belongs to the literal request. Only Router can authorize its business.
        const requestStage = (action === PROFILE_PHRASE_BEGIN_ACTION
          ? body.stage1_decision : envelope.stage1_payload) as Record<string, unknown> | undefined;
        const business = requestStage?.negocio_codigo;
        if (typeof business !== "string" || !business.trim() ||
            (envelope.stage1_payload as Record<string, unknown> | undefined)?.negocio_codigo !== business ||
            handoff.business !== business) {
          return json({ outcome: "BLOCKED", code: "PROFILE_REQUEST_BUSINESS_MISMATCH",
            next_action: "REBUILD_STAGE1_FROM_LITERAL_REQUEST_AND_READMIT" }, 409);
        }
        const identityFrame = JSON.stringify([
          "LF_PROFILE_NATIVE_WORKFLOW_RUN_ID_V1", config.repository, runId, profile, requestSha,
        ]);
        const identityBytes = new TextEncoder().encode(identityFrame);
        const identityDigest = new Uint8Array(await crypto.subtle.digest("SHA-256", identityBytes));
        const identityHex = [...identityDigest].map((byte) => byte.toString(16).padStart(2, "0")).join("");
        const executionId = "EXEC-PROFILE-GATE2-" + identityHex.slice(0, 24).toUpperCase();
        const idempotencyKey = "router-profile-gate2-run-v1:" + identityHex;
        // The existing EJECUCION_PERFIL_LF writer owns all INSERT/step recording.
        const beginFetch = withVerifiedRpc(config, deps.fetchFn, {
          method: identity.method, repository: config.repository, workflow_ref: identity.workflowRef,
          run_id: runId, workflow_sha: workflowSha,
        });
        const response = await beginFetch(
          `${config.supabaseUrl}/rest/v1/rpc/lf_profile_execution_begin_from_handoff_v1`,
          { method: "POST", headers: {
              apikey: config.serviceRoleKey, authorization: `Bearer ${config.serviceRoleKey}`,
              "content-type": "application/json",
            }, body: JSON.stringify({
              p_handoff: handoff, p_executor_mode: mode,
              p_execution_id: executionId,
              p_idempotency_key: idempotencyKey,
              p_actor_execution_id: executionId,
              p_target_repo: config.repository, p_target_path: path,
              p_manifest: { gate2_auto_materialized: true,
                profile_operation_begin: true,
                profile_native_execution_identity: "GITHUB_OIDC_RUN_ID_V1",
                profile_native_workflow_run_id: runId,
                // Same authenticated caller scope already consumed by the generic Harness carrier.
                // Metadata of the admission producer only: not a pin, permission or native judgment.
                governed_caller_method: identity.method,
                caller_repository: config.repository,
                caller_workflow_ref: identity.workflowRef,
                caller_run_id: runId,
                caller_workflow_sha: workflowSha,
                channel: handoff.channel, business: handoff.business },
            }), signal: AbortSignal.timeout(15_000) },
        );
        const begin = await parseJsonObject(response, "PROFILE_EXECUTION_BEGIN_RESPONSE_INVALID");
        if (!response.ok || begin.status !== "READY" ||
            begin.execution_id !== executionId || begin.init_materialized !== true) {
          return json({ outcome: "BLOCKED", code: "PROFILE_EXECUTION_BEGIN_NOT_READY", result: begin }, 409);
        }
        const result = { ...begin, status: "NATIVE_EXECUTION_READY", gate2_materialized: true,
          execution_id: executionId, executor_mode: mode, profile_code: profile,
          next_action: "EXECUTE_PROFILE_IN_AUTHORIZED_NATIVE_CONTEXT",
          router_profile_handoff: handoff, router_reentry_required: false };
        return json({ outcome: "NATIVE_EXECUTION_READY", caller, result }, 200);
      }

      if (action === PROFILE_INIT_ACTION) {
        const callerRequestId = typeof body.caller_request_id === "string" ? body.caller_request_id : "";
        const targetCode = typeof body.target_code === "string" ? body.target_code : "";
        const profileSlug = typeof body.profile_slug === "string" ? body.profile_slug : "";
        const result = await callRuntime(config, deps, config.profileCreatorSlug, {
          action: "initialize_profile_creation_v1",
          caller_request_id: callerRequestId,
          target_code: targetCode,
          profile_slug: profileSlug,
          target_repo: config.repository,
          caller,
        });
        return json({ outcome: result.outcome ?? "BLOCKED", caller, result }, result.outcome === "INITIALIZED" ? 201 : 409);
      }

      if (action === PROFILE_STEP_ACTION) {
        const executionId = typeof body.execution_id === "string" ? body.execution_id : "";
        const stepId = typeof body.step_id === "string" ? body.step_id : "";
        const evidenceRef = typeof body.evidence_ref === "string" ? body.evidence_ref : "";
        const evidencePayload = body.evidence_payload && typeof body.evidence_payload === "object" && !Array.isArray(body.evidence_payload)
          ? body.evidence_payload as Record<string, unknown>
          : null;
        if (!executionId || !stepId || !evidenceRef || !evidencePayload) {
          return json({ outcome: "BLOCKED", code: "PROFILE_CREATOR_STEP_INPUT_INVALID", caller }, 400);
        }
        const result = await callRuntime(config, deps, config.profileCreatorSlug, {
          action: "record_profile_creation_step_v1",
          execution_id: executionId,
          step_id: stepId,
          evidence_ref: evidenceRef,
          evidence_payload: evidencePayload,
          caller,
        });
        return json({ outcome: result.outcome ?? "BLOCKED", caller, result }, result.outcome === "STEP_RECORDED" ? 200 : 409);
      }

      return json({ outcome: "BLOCKED", code: "ACTION_NOT_ALLOWED" }, 400);
    } catch (error) {
      if (error instanceof Cp2Fault) {
        return json({outcome: "BLOCKED", code: error.code}, error.status);
      }
      if (error instanceof CallerFault) {
        return json({ outcome: "BLOCKED", code: error.code, ...error.details }, error.status);
      }
      const message = error instanceof Error ? error.message : String(error);
      console.error(message.replace(/Bearer\s+\S+/g, "Bearer [REDACTED]"));
      const unauthorized = message.startsWith("OIDC_");
      return json({ outcome: "BLOCKED", code: message.slice(0, 1000) }, unauthorized ? 401 : 409);
    }
  };
}
