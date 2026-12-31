import { verifyEvolutionProofRun } from "../run-creacion-perfil-lf/verified_proof_evidence.ts";
import {prepareCreatorReadback,readProfileComponents} from "./component_readback.mjs";
import {validateLfIgTransport,IG_RPC_REQUIRED} from "../_shared/lf_ig_transport_guard_v1.ts";
import {buildReuseEvidence,publicReuseView,withTransportTelemetry} from "../run-creacion-perfil-lf/harness_reuse.ts";
import {readRecoveryView,creatorRecoveryView,staleRevisionRecovery} from "../run-creacion-perfil-lf/harness_recovery.ts";
import {typedRefusal,typedRejection} from "../run-creacion-perfil-lf/harness_typed.ts";
import {parseContextRead,readContext,readContextIndex} from "../run-creacion-perfil-lf/harness_context.ts";
import {consumeComponentReadback} from "../run-creacion-perfil-lf/harness_component.ts";
import {HARNESS_LIFECYCLE_ACTION,handleHarnessLifecycle,writeD07Learning} from "./harness_lifecycle.ts";
import {githubActionsJson,installationActionsReader,privateNativeRef,readPrivateNativeMaterial,readPrivateBoundDocument} from "../_shared/lf_github_actions_reader.ts";
import {acquireCreatorLease,creatorLeaseOwner,durableView,leasedRecorderArgs,LEASED_RECORDER_RPC,releaseCreatorLease,type CreatorLease} from "../run-creacion-perfil-lf/harness_durable.ts";
// Governed, profile-agnostic continuation for an *existing* Router-admitted execution.
// It deliberately does not select a profile/screen, impersonate a model, or grant
// write authority. All substantive transitions use existing canonical RPCs.
// Explicit, additive error classification only. This function cannot
// attest a provider call, write a receipt, or relax the existing SQL gate.
export function effectsBearingNativeSemanticReviewBlockCode(
  manifest: Record<string, unknown> | null | undefined,
  reviewMode: unknown,
): string | null {
  // The operational mandate remains with the Router. This function checks only the judge mode.
  return reviewMode === "CURRENT_CONTEXT_REVIEW" ? null : "PROFILE_CURRENT_CONTEXT_REQUIRED";
}

export const PROFILE_SOURCE_BIND_ACTION = "profile_native_source_bind_v1";
export const PROFILE_CONTINUE_ACTION = "profile_native_continue_v1";
// A read-only profile calls a governed skill through its own route. The skill invoker
// (lf_skill_invoke_v1) owns the authority/input checks; this action only transports the call.
export const PROFILE_SKILL_INVOKE_ACTION = "profile_native_skill_invoke_v1";
export const PROFILE_SKILL_STEP_BATCH_ACTION = "profile_native_skill_step_batch_v1";
export const PROFILE_CREATOR_STEP_BATCH_ACTION = "profile_native_creator_step_batch_v1";
export const PROFILE_CONTINUATION_ACTIONS = [PROFILE_SOURCE_BIND_ACTION, PROFILE_CONTINUE_ACTION, PROFILE_SKILL_INVOKE_ACTION, PROFILE_SKILL_STEP_BATCH_ACTION, PROFILE_CREATOR_STEP_BATCH_ACTION, HARNESS_LIFECYCLE_ACTION] as const;
const SKILL_CODE_RE = /^[A-Z][A-Z0-9_]{2,63}$/;
const SKILL_TARGET_PATH_RE = /^profiles\/[A-Za-z0-9][A-Za-z0-9_./-]*$/;
// Extra GitHub path type is *only* allowed for SKILL_UPDATE_APPLY; the invoker
// still refuses DRAFT skills and the governed child opener owns target authority.
const SKILL_UPDATE_TARGET_PATH_RE = /^skills\/[a-z0-9_-]+(?:\/[A-Za-z0-9_.-]+)+$/;
const SHA40_RE = /^[0-9a-f]{40}$/;
const GITHUB_API = "https://api.github.com";
const MAX_SKILL_INPUT_BYTES = 65536;

// Native executors are bound to their provider; any other mode/provider pair is rejected.
const NATIVE_EXECUTOR_PROVIDER_BY_MODE = new Set([
  "GPT_NATIVE|OPENAI_CHATGPT_NATIVE",
  "CLAUDE_NATIVE|ANTHROPIC_CLAUDE_NATIVE",
]);

type Fetcher = (input: string | URL | Request, init?: RequestInit) => Promise<Response>;
type Config = { supabaseUrl: string; serviceRoleKey: string; repository: string; githubInstallationToken?: string };
// Identity of the authenticated OIDC caller of this route (verified by the Edge function, never by the request body).
export type CallerIdentity = { method: string; repository: string; workflow_ref: string; run_id: string; workflow_sha: string; event_name?: string };
type Execution = {
  execution_id: string;
  status: string;
  operation_code: string;
  target_type: string;
  target_code: string;
  target_repo: string;
  target_path: string;
  created_at: string;
  manifest: Record<string, unknown>;
};
type Payload = Record<string, unknown>;

function respond(body: Payload, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json", "cache-control": "no-store", "x-content-type-options": "nosniff" },
  });
}

// Capability 5: the read-only recovery plan (dirty nodes only); absent when it cannot be read.
async function recoveryField(call: (name: string, args: Payload) => Promise<unknown>, executionId: string): Promise<Payload> {
  const view=await readRecoveryView(call,executionId,creatorRecoveryView);
  return view?{recovery_plan:view}:{};
}

function blocked(code: string, status = 409): Response {
  return respond({ outcome: "BLOCKED", code }, status);
}

function selectedSkillDecision(e: Execution, body: Payload): { value: Payload | null; error?: Response } {
  const modern = Object.prototype.hasOwnProperty.call(body, "skill_selection_decision");
  const legacy = Object.prototype.hasOwnProperty.call(body, "skill_semantic_decision");
  if (modern && legacy) return {value:null,error:blocked("SKILL_SELECTION_DUAL_FIELD_FORBIDDEN",400)};
  // The old name is accepted solely on RUNs created before the governed
  // 20261114195500 skill selector migration. A missing timestamp is NOT evidence.
  if (legacy && (typeof e.created_at !== "string" ||
      !Number.isFinite(Date.parse(e.created_at)) ||
      Date.parse(e.created_at) >= Date.parse("2026-11-14T19:55:00Z"))) {
    return {value:null,error:blocked("SKILL_SELECTION_LEGACY_ONLY_EXISTING_RUN",409)};
  }
  const value = modern ? body.skill_selection_decision : legacy ? body.skill_semantic_decision : null;
  if (value !== null && (typeof value !== "object" || Array.isArray(value))) {
    return {value:null,error:blocked("SKILL_SELECTION_DECISION_INVALID",400)};
  }
  return {value:value as Payload | null};
}

async function parseResponse(response: Response): Promise<unknown> {
  try { return await response.json(); } catch { return null; }
}

// Only this existing EKB source family is JIT-readable. The caller supplies
// names, never evidence material or authority. The exact pinned budget and
// resolver are projected by the existing private Step45 reader.
const JIT_EKB_REF = /^supabase:\/\/public\.lf_error_knowledge\/[A-Za-z0-9][A-Za-z0-9_.-]{0,255}$/;
const JIT_EKB_PREFIX = "supabase://public.lf_error_knowledge/";

async function readRequestedProfileEkb(e: Execution, result: Payload, refs: string[],
    config: Config, fetchFn: Fetcher): Promise<Payload> {
  const reviewed = result.reviewed_execution_evidence as Payload | undefined;
  const contextRef = result.context_receipt_ref;
  if (!reviewed || typeof reviewed !== "object" || Array.isArray(reviewed) ||
      result.execution_id !== e.execution_id || result.operation_code !== "EJECUCION_PERFIL_LF" ||
      result.execution_write_mode !== "READ_ONLY" ||
      typeof contextRef !== "string" || !/^supabase:\/\/public\.lf_eventos\/[0-9]+#context_receipt$/.test(contextRef))
    return result;
  const context = reviewed[contextRef] as Payload | undefined;
  const capsule = context?.context_receipt as Payload | undefined;
  const auth = context?.jit_ekb as Payload | undefined;
  const budget = auth?.max_items;
  if (context?.schema !== "LF_ADMITTED_PROFILE_CONTEXT_V1" ||
      context.consumer_execution_id !== e.execution_id || capsule?.execution_id !== e.execution_id ||
      capsule.status !== "READY" ||
      (capsule.lazy_refs as Payload | undefined)?.ekb !== JIT_EKB_PREFIX+"{codigo}" ||
      auth?.resolver_id !== "LF_SUPABASE_READBACK_V1" || auth.detail_mode !== "JIT_BY_CODE" ||
      auth.full_entries_to_model !== false || typeof auth.policy_sha !== "string" ||
      !/^[0-9a-f]{64}$/.test(auth.policy_sha) || typeof budget !== "number" ||
      !Number.isSafeInteger(budget) || budget < 1 || refs.length > budget)
    return result; // G05 reports every unresolved reference, no made-up source.
  const requested = refs.filter(ref=>!Object.prototype.hasOwnProperty.call(reviewed,ref));
  if (!requested.length) return result;
  const codes = requested.map(ref=>ref.slice(JIT_EKB_PREFIX.length));
  // Same authenticated Supabase read transport used by this Edge. One compact
  // projection, by exact code, with no wildcard, arbitrary URI or full entry.
  const url = new URL(config.supabaseUrl+"/rest/v1/lf_error_knowledge");
  url.searchParams.set("select","codigo,estado,titulo,prevencion,validacion");
  url.searchParams.set("codigo","in.("+codes.join(",")+")");
  url.searchParams.set("limit",String(codes.length));
  let reply: Response;
  try {
    reply=await fetchFn(url,{method:"GET",headers:{apikey:config.serviceRoleKey,
      authorization:"Bearer "+config.serviceRoleKey},signal:AbortSignal.timeout(15_000)});
  } catch { return result; }
  if (!reply.ok) return result;
  const rows=await parseResponse(reply);
  if (!Array.isArray(rows)) return result;
  const bound: Payload = {};
  for (const code of codes) {
    const matches=rows.filter(row=>row && typeof row==="object" && row.codigo===code);
    if (matches.length!==1) continue;
    const row=matches[0];
    if (typeof row.estado!=="string" || !["ACTIVO","ACTIVE","ABIERTO","OPEN"].includes(row.estado.toUpperCase())) continue;
    bound[JIT_EKB_PREFIX+code]={
      schema:"LF_ADMITTED_PROFILE_EKB_V1",consumer_execution_id:e.execution_id,
      projection:"RELATED_EKB_REFERENCE",codigo:code,estado:row.estado,titulo:row.titulo,
      prevencion:row.prevencion,validacion:row.validacion,
      resolver_id:auth.resolver_id,policy_sha:auth.policy_sha,
    };
  }
  return {...result,reviewed_execution_evidence:{...reviewed,...bound}};
}

// Same rule citation for every profile. Names only: SQL checks the execution and
// its business and reads the text with the reader the skills already use.
const RULE_REF = /^supabase:\/\/(?:lf_ops|saly)\.nucleo_regla_versiones\/[A-Za-z0-9][A-Za-z0-9_.-]{0,127}@[0-9]{1,6}$/;

async function readRequestedRules(e: Execution, result: Payload, refs: string[],
    config: Config, fetchFn: Fetcher): Promise<Payload> {
  if (result.execution_id !== e.execution_id || result.operation_code !== "EJECUCION_PERFIL_LF" ||
      result.execution_write_mode !== "READ_ONLY") return result;
  const read=await rpc(config,fetchFn,"lf_profile_rule_sources_read_v1",{
    p_execution_id:e.execution_id,p_refs:refs});
  if (read.error || !read.result) return result; // The validator reports each unresolved reference.
  const bound: Payload = {};
  for (const ref of refs) {
    const row=read.result[ref] as Payload | undefined;
    if (row?.schema==="LF_RULE_SOURCE_V1" && row.ref===ref && row.consumer_execution_id===e.execution_id)
      bound[ref]=row;
  }
  return {...result,reviewed_execution_evidence:{
    ...(result.reviewed_execution_evidence as Payload | undefined ?? {}),...bound}};
}

async function authorizedExecution(
  config: Config,
  fetchFn: Fetcher,
  executionId: string,
  allowGovernedRepair = false,
): Promise<{ execution?: Execution; error?: Response }> {
  if (!/^[A-Za-z0-9][A-Za-z0-9_-]{10,127}$/.test(executionId)) {
    return { error: blocked("PROFILE_CONTINUATION_EXECUTION_ID_INVALID", 400) };
  }
  const endpoint = `${config.supabaseUrl}/rest/v1/lf_operation_execution?execution_id=eq.${encodeURIComponent(executionId)}&select=execution_id,status,operation_code,target_type,target_code,target_repo,target_path,created_at,manifest`;
  let response: Response;
  try {
    response = await fetchFn(endpoint, {
      method: "GET",
      headers: { apikey: config.serviceRoleKey, authorization: `Bearer ${config.serviceRoleKey}` },
      signal: AbortSignal.timeout(15_000),
    });
  } catch { return { error: blocked("PROFILE_CONTINUATION_READ_FAILED", 502) }; }
  if (!response.ok) return { error: blocked("PROFILE_CONTINUATION_READ_REJECTED", 502) };
  const rows = await parseResponse(response);
  if (!Array.isArray(rows) || rows.length !== 1 || !rows[0] || typeof rows[0] !== "object") {
    return { error: blocked("PROFILE_CONTINUATION_EXECUTION_NOT_FOUND", 404) };
  }
  const e = rows[0] as Execution;
  const m = e.manifest;
  const handoff = m?.router_profile_handoff as Record<string, unknown> | undefined;
  const receipt = handoff?.router_authorization_receipt as Record<string, unknown> | undefined;
  const repair = m?.repair_execution_authority as Record<string, unknown> | undefined;
  const handoffRepair = handoff?.repair_execution_authority as Record<string, unknown> | undefined;
  const commonAuthority = (
    e.operation_code === "EJECUCION_PERFIL_LF" && e.target_type === "PERFIL" &&
    e.status === "IN_PROGRESS" && e.target_repo === config.repository &&
    /^profiles\/[a-z0-9_-]+\/SKILL\.md$/.test(e.target_path) &&
    NATIVE_EXECUTOR_PROVIDER_BY_MODE.has(`${m?.executor_mode}|${m?.executor_provider}`) &&
    handoff?.profile_code === e.target_code &&
    receipt?.profile_code === e.target_code &&
    receipt?.profile_execution_allowed === true && receipt?.effect_authority === false
  );
  const readOnly = m?.read_only === true && m?.no_write === true &&
    m?.governed_repair_write === false;
  // The resolved profile and its slug come from the immutable Router handoff.
  // SQL, not the Edge function or a literal profile name, determines whether
  // that handoff grants governed repair and the promotion_allowed bit.
  const governedRepair = allowGovernedRepair &&
    typeof handoff?.profile_slug === "string" &&
    /^[a-z0-9_-]+$/.test(handoff.profile_slug) &&
    e.target_path === `profiles/${handoff.profile_slug}/SKILL.md` &&
    m?.read_only === false && m?.no_write === false &&
    m?.governed_repair_write === true &&
    receipt?.authority_ref === "ROUTER_PROFILE_EXECUTION_AUTHORIZATION" &&
    receipt?.operation_code === "EJECUCION_PERFIL_LF" &&
    receipt?.action_code === "PROFILE_EXECUTION" &&
    typeof receipt?.fingerprint_sha256 === "string" &&
    /^[0-9a-f]{64}$/.test(receipt.fingerprint_sha256) &&
    repair?.schema_version === "LF_SRCR_REPAIR_EXECUTION_AUTHORITY_V1" &&
    repair?.mode === "GOVERNED_REPAIR_WRITE" &&
    repair?.profile_code === e.target_code &&
    repair?.operation_code === "EJECUCION_PERFIL_LF" &&
    repair?.profile_task_intent === "REPAIR_MISSING_PRODUCT_STRUCTURE" &&
    repair?.request_sha256 === receipt?.request_sha256 &&
    repair?.router_authorization_fingerprint_sha256 === receipt?.fingerprint_sha256 &&
    repair?.router_action_binding_sha256 === receipt?.router_action_binding_sha256 &&
    repair?.readback_required === true && repair?.rollback_required === true &&
    (repair?.promotion_allowed === true || repair?.promotion_allowed === false) &&
    repair?.promotion_allowed === m?.promotion_allowed &&
    repair?.automatic_impact === false && m?.automatic_impact === false &&
    repair?.direct_profile_invocation_allowed === false &&
    repair?.return_to_router_after_result === true &&
    handoff?.return_to_router_after_profile_result === true &&
    JSON.stringify(repair?.scope) === JSON.stringify(receipt?.scope) &&
    JSON.stringify(handoffRepair) === JSON.stringify(repair) &&
    typeof repair?.fingerprint_sha256 === "string" &&
    /^[0-9a-f]{64}$/.test(repair.fingerprint_sha256);
  if (!commonAuthority || !(readOnly || governedRepair)) {
    return { error: blocked("PROFILE_CONTINUATION_GOVERNED_READ_ONLY_AUTHORITY_REQUIRED", 403) };
  }
  if (governedRepair) {
    // Always validate the PERSISTED handoff (not user-provided fields). The
    // SECURITY DEFINER function checks ACT-0001 binding, source currentness,
    // router/repair fingerprints, explicit owner intent and configured profile.
    const verified = await rpc(config, fetchFn, "lf_router_profile_execution_handoff_validate_v1", {
      p_handoff: handoff,
      p_literal_request: handoff?.literal_request,
      p_profile_code: e.target_code,
    });
    if (verified.error || verified.result?.valid !== true ||
        verified.result?.governed_repair_write_allowed !== true ||
        verified.result?.promotion_allowed !== repair?.promotion_allowed ||
        verified.result?.profile_code !== e.target_code ||
        verified.result?.profile_slug !== handoff?.profile_slug ||
        verified.result?.repair_execution_authority_fingerprint_sha256 !== repair?.fingerprint_sha256 ||
        verified.result?.fingerprint_sha256 !== handoff?.fingerprint_sha256) {
      return { error: blocked("PROFILE_CONTINUATION_GOVERNED_READ_ONLY_AUTHORITY_REQUIRED", 403) };
    }
  }
  return { execution: e };
}

async function rpc(config: Config, fetchFn: Fetcher, name: string, parameters: Payload): Promise<{ result?: Payload; error?: Response }> {
  const preflight=validateLfIgTransport("PROFILE_GATE_RPC:"+name,parameters,IG_RPC_REQUIRED[name] ?? []);
  if(preflight) return {error:respond({outcome:"BLOCKED",code:preflight.code,
    field:preflight.field,downstream_call_attempted:false},400)};
  let response: Response;
  try {
    response = await fetchFn(`${config.supabaseUrl}/rest/v1/rpc/${name}`, {
      method: "POST",
      headers: {
        apikey: config.serviceRoleKey,
        authorization: `Bearer ${config.serviceRoleKey}`,
        "content-type": "application/json",
      },
      body: JSON.stringify(parameters),
      signal: AbortSignal.timeout(30_000),
    });
  } catch { return { error: blocked("PROFILE_CONTINUATION_RPC_TRANSPORT_FAILED", 502) }; }
  const data = await parseResponse(response);
  if (!response.ok) {
    // PostgreSQL can reject with HTTP 500 too. Project its SQLSTATE and, when the
    // function raised one, the fixed name that opens the message; never its data.
    const reply = data as Payload | null;
    const sqlstate = reply?.code;
    // 40, 08, 53, 57, 58, XX and 55P03: nobody judged the submission (timeout, lock, resources).
    if (typeof sqlstate === "string" && /^[A-Z0-9]{5}$/.test(sqlstate)) {
      if (/^(?:(?:08|40|53|57|58|XX)...|55P03)$/.test(sqlstate)) {
        return { error: blocked("PROFILE_CONTINUATION_RPC_TRANSPORT_FAILED", 502) };
      }
      const raised = typeof reply?.message === "string"
        ? /^([A-Z][A-Z0-9]*_[A-Z0-9_]{1,78})(?=$|[:\s])/.exec(reply.message)?.[1] : undefined;
      const phase = name === "lf_profile_native_bridge_record_report_v1" ? "REPORT_RECORD" : undefined;
      return { error: respond({outcome:"BLOCKED", code:raised ?? sqlstate, sqlstate, phase},409) };
    }
    if (response.status < 500) return { error: blocked("PROFILE_CONTINUATION_RPC_REJECTED") };
  }
  if (!response.ok || !data || typeof data !== "object" || Array.isArray(data)) {
    return { error: blocked("PROFILE_CONTINUATION_RPC_TRANSPORT_FAILED", 502) };
  }
  return { result: data as Payload };
}

// Resolve only the existing post-model steps; never relax the pre-model 7-step guard.
async function resolveExistingPostModelStep(
  e: Execution,
  prepareResult: Payload,
  config: Config,
  fetchFn: Fetcher,
): Promise<Response | null> {
  if (
    prepareResult.status !== "BLOCKED" ||
    prepareResult.blocking_code !== "BLOCK_PROFILE_NATIVE_BRIDGE_PRE_MODEL_STEP_COUNT" ||
    prepareResult.expected_clean_step_count !== 7 ||
    (prepareResult.clean_step_count !== 9 && prepareResult.clean_step_count !== 10)
  ) return null;

  const url = `${config.supabaseUrl}/rest/v1/lf_operation_execution_steps?execution_id=eq.${encodeURIComponent(e.execution_id)}&select=step_id,status&order=step_order.asc`;
  let response: Response;
  try {
    response = await fetchFn(url, {
      method: "GET",
      headers: { apikey: config.serviceRoleKey, authorization: `Bearer ${config.serviceRoleKey}` },
      signal: AbortSignal.timeout(15_000),
    });
  } catch { return blocked("PROFILE_POST_MODEL_STEP_READ_FAILED", 502); }
  if (!response.ok) return blocked("PROFILE_POST_MODEL_STEP_READ_REJECTED", 502);
  const rows = await parseResponse(response);
  if (!Array.isArray(rows)) return blocked("PROFILE_POST_MODEL_STEPS_INVALID", 409);

  const steps = new Map<string, string>();
  for (const row of rows) {
    if (!row || typeof row !== "object" || Array.isArray(row)) {
      return blocked("PROFILE_POST_MODEL_STEPS_INVALID", 409);
    }
    const item = row as Record<string, unknown>;
    if (typeof item.step_id !== "string" || typeof item.status !== "string" || steps.has(item.step_id)) {
      return blocked("PROFILE_POST_MODEL_STEPS_INVALID", 409);
    }
    steps.set(item.step_id, item.status);
  }
  const completed = [
    "init_execution", "router", "profile_resolve", "profile_source_read",
    "input_validate", "context_admission", "research_baseline_freeze",
    "execute_profile", "output_validate",
  ];
  const semanticStatus = steps.get("semantic_judge");
  // A rejected step 80 keeps its row: only its recorder may replace it, on the same run.
  const retryable = (status: string | undefined) => status === "BLOCKED_STEP_NOT_CLEAN" || status === "RETURN_TO_ROUTER";
  if (semanticStatus === "STEP_PASS_WITH_EVIDENCE" && retryable(steps.get("report_output"))) steps.delete("report_output");
  // The prepare RPC counts CLEAN steps, not rows: a failed semantic attempt
  // is the tenth row while only the first nine steps are clean.
  const expectedClean = completed.length + (semanticStatus === "STEP_PASS_WITH_EVIDENCE" ? 1 : 0);
  if (
    (steps.size !== 9 && steps.size !== 10) ||
    steps.size !== completed.length + (semanticStatus === undefined ? 0 : 1) ||
    prepareResult.clean_step_count !== expectedClean ||
    !completed.every(step => steps.get(step) === "STEP_PASS_WITH_EVIDENCE") ||
    [...steps.keys()].some(step => step !== "semantic_judge" && !completed.includes(step)) ||
    steps.has("report_output")
  ) return blocked("PROFILE_POST_MODEL_STEPS_NOT_CLEAN", 409);

  let nextStep: string;
  let phase: string;
  if (steps.size === 9 && semanticStatus === undefined) {
    nextStep = "semantic_judge";
    phase = "SEMANTIC_JUDGE_REQUIRED";
  } else if (steps.size === 10 &&
             retryable(semanticStatus)) {
    // Only the canonical step-70 recorder may replace a blocked/return attempt.
    nextStep = "semantic_judge";
    phase = "SEMANTIC_JUDGE_REQUIRED";
  } else if (steps.size === 10 && semanticStatus === "STEP_PASS_WITH_EVIDENCE") {
    nextStep = "report_output";
    phase = "REPORT_OUTPUT_REQUIRED";
  } else {
    return blocked("PROFILE_POST_MODEL_STEPS_NOT_CLEAN", 409);
  }
  return respond({
    outcome: "CONTINUATION_REQUIRED",
    phase,
    code: null,
    execution_id: e.execution_id,
    profile_code: e.target_code,
    next_action: nextStep === "semantic_judge"
      ? "PRODUCE_EVIDENCED_V3_AND_SUBMIT_GOVERNED_CONTINUATION"
      : "RECORD_EXISTING_REPORT_OUTPUT",
    governed_continuation: nextStep === "semantic_judge" ? {
      transport: "EXISTING_GITHUB_ISSUE_OIDC_EDGE",
      schema_version: "LF_PROFILE_NATIVE_RESUME_REQUEST_V1",
      payload_field: "semantic_judge_review",
      issue_label: "lf-profile-resume-governed",
      reuse_execution_id: true,
      owner_reauthorization_required: false,
      credential_route: "GITHUB_OIDC_TO_EDGE_ONLY",
      completion_status: "NOT_COMPLETE",
    } : null,
    result: {
      status: phase,
      last_completed_step: nextStep === "semantic_judge" ? "output_validate" : "semantic_judge",
      next_step: nextStep,
      clean_step_count: prepareResult.clean_step_count,
      execution_id: e.execution_id,
    },
  });
}

async function githubGet(fetchFn: Fetcher, path: string): Promise<{ ok: boolean; data: unknown }> {
  try {
    const r = await fetchFn(`${GITHUB_API}${path}`, {
      method: "GET",
      headers: { accept: "application/vnd.github+json", "x-github-api-version": "2022-11-28", "user-agent": "lf-profile-skill-context-resolver-v1" },
      signal: AbortSignal.timeout(15_000),
    });
    return { ok: r.ok, data: await parseResponse(r) };
  } catch { return { ok: false, data: null }; }
}

// The skill child execution needs the same trusted starting context a Profile Update init execution gets:
// the current main revision and the exact target blob. They are resolved here, from GitHub, and any value the
// request supplied under the reserved key is discarded.
// Exact file set. Only complete immutable trees can prove absence.
type SkillFile = {path:string; blob_sha:string|null};
function skillPaths(raw:unknown, target:string): string[]|null {
  if (!Array.isArray(raw) || !raw.length || raw.length>20 || raw[0]!==target) return null;
  const prefix=target.split("/").slice(0,3).join("/")+"/";
  const seen:string[]=[];
  for (const path of raw) {
    if (typeof path!=="string" || !path.startsWith(prefix) || !path.startsWith("skills/profile_creator/") ||
        !SKILL_UPDATE_TARGET_PATH_RE.test(path) || path.includes("..") || path.split("/").some(p=>p.startsWith(".")) ||
        path.toLowerCase()==="skills/profile_creator/validators/validate_candidate_depth.py") return null;
    const key=path.toLowerCase();
    if (seen.some(p=>key===p || p.startsWith(key+"/") || key.startsWith(p+"/"))) return null;
    seen.push(key);
  }
  return raw as string[];
}
async function readSkillFiles(fetchFn:Fetcher,api:string,rev:string,paths:string[]):Promise<SkillFile[]|null> {
  const commit=await githubGet(fetchFn,api+"/git/commits/"+rev);
  const data=commit.data as Payload|null;
  const root=String((data?.tree as Payload)?.sha??"");
  if(!commit.ok||data?.sha!==rev||!SHA40_RE.test(root))return null;
  const cache=new Map<string,Payload[]>();
  const result:SkillFile[]=[];
  for(const path of paths) {
    const parts=path.split("/");
    let sha=root, blob:string|null=null;
    for(let i=0;i<parts.length;i++){
      let entries=cache.get(sha);
      if(!entries){
        const r=await githubGet(fetchFn,api+"/git/trees/"+sha);
        const d=r.data as Payload|null;
        if(!r.ok||d?.sha!==sha||d.truncated!==false||!Array.isArray(d.tree)||
           d.tree.some(x=>!x||typeof x.path!=="string"||!SHA40_RE.test(String(x.sha??""))))return null;
        entries=d.tree as Payload[];
        cache.set(sha,entries);
      }
      const matches=entries.filter(e=>String(e.path).toLowerCase()===parts[i].toLowerCase());
      if(!matches.length){if(i<2)return null;break;}
      const e=matches[0];
      if(matches.length!==1||e.path!==parts[i])return null;
      if(i===parts.length-1){
        if(e.type!=="blob"||e.mode!=="100644")return null;
        blob=String(e.sha);
      }else{
        if(e.type!=="tree")return null;
        sha=String(e.sha);
      }
    }
    result.push({path,blob_sha:blob});
  }
  return result;
}
function sameSkillFiles(a:SkillFile[]|null,b:SkillFile[]):boolean{
  return !!a && a.length===b.length && a.every((v,i)=>v.path===b[i].path && v.blob_sha===b[i].blob_sha);
}
async function verifySkillFiles(fetchFn:Fetcher,api:string,rev:string,plan:Payload[],before:SkillFile[]){
  const after=await readSkillFiles(fetchFn,api,rev,before.map(f=>f.path));
  if(!after || after.length!==plan.length)return null;
  for(const [i,f] of after.entries()){
    if(!f.blob_sha||f.blob_sha===before[i].blob_sha||plan[i].path!==f.path)return null;
    const res=await githubGet(fetchFn,api+"/git/blobs/"+f.blob_sha);
    const b=res.data as Payload|null;
    if(!res.ok||b?.sha!==f.blob_sha||b.encoding!=="base64"||typeof b.content!=="string"||b.content.length>500000)return null;
    try{
      const bytes=Uint8Array.from(atob(b.content.replace(/\s/g,"")),c=>c.charCodeAt(0));
      const hash=Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",bytes)),n=>n.toString(16).padStart(2,"0")).join("");
      if(hash!==plan[i].content_sha256)return null;
    }catch{return null;}
  }
  return after;
}

async function trustedSkillContext(
  config: Config, fetchFn: Fetcher, skillCode: string, targetCode: unknown, targetPath: string, callerIdentity: CallerIdentity | undefined, related?: unknown,
): Promise<{ context?: Payload; error?: Response }> {
  if (!callerIdentity) return { error: blocked("PROFILE_SKILL_CALLER_IDENTITY_MISSING", 500) };
  const validTargetPath = skillCode === "SKILL_UPDATE_APPLY"
    ? SKILL_UPDATE_TARGET_PATH_RE.test(targetPath)
    : SKILL_TARGET_PATH_RE.test(targetPath);
  if (!validTargetPath || targetPath.includes("..") || targetPath.includes("//")) {
    return { error: blocked("PROFILE_SKILL_TARGET_PATH_INVALID", 400) };
  }
  const ref = await githubGet(fetchFn, `/repos/${config.repository}/git/ref/heads/main`);
  const mainSha = String(((ref.data as Payload | null)?.object as Payload | undefined)?.sha ?? "").toLowerCase();
  if (!ref.ok || !SHA40_RE.test(mainSha)) return { error: blocked("PROFILE_SKILL_MAIN_REVISION_UNRESOLVED", 502) };
  let fileSet:SkillFile[]|null=null;
  let blob:string|null;
  if(related!==undefined){
    const paths=skillPaths(related,targetPath);
    if(skillCode!=="SKILL_UPDATE_APPLY"||targetCode!=="ACT-0045"||!paths)
      return {error:blocked("SKILL_RELATED_PATHS_INVALID",400)};
    fileSet=await readSkillFiles(fetchFn,"/repos/"+config.repository,mainSha,paths);
    if(!fileSet)return {error:blocked("SKILL_RELATED_TREE_UNVERIFIED",409)};
    blob=fileSet[0].blob_sha;
  }else{
    const encoded = targetPath.split("/").map(encodeURIComponent).join("/");
    const target = await githubGet(fetchFn, `/repos/${config.repository}/contents/${encoded}?ref=${mainSha}`);
    if (!target.ok || !target.data || Array.isArray(target.data)) return { error: blocked("PROFILE_SKILL_EXACT_TARGET_FILE_REQUIRED", 409) };
    blob = String((target.data as Payload).sha ?? "").toLowerCase();
    if (!SHA40_RE.test(blob)) return { error: blocked("PROFILE_SKILL_TARGET_BLOB_UNRESOLVED", 502) };
  }
  let githubOwner: Payload | null = null;
  if (skillCode === "SKILL_UPDATE_APPLY") {
    // Currentness is read from the exact same GitHub main tree as target_blob_sha.
    // SQL independently verifies historical 14/14 skill ownership and asset status.
    if (typeof targetCode !== "string" || !/^[A-Z][A-Z0-9_-]{3,159}$/.test(targetCode)) {
      return { error: blocked("SKILL_UPDATE_TARGET_CODE_INVALID", 400) };
    }
    const root = targetPath.split("/").slice(0, 2).join("/");
    const readmePath = root + "/README.md";
    const readme = await githubGet(fetchFn,
      `/repos/${config.repository}/contents/${readmePath.split("/").map(encodeURIComponent).join("/")}?ref=${mainSha}`);
    if (!readme.ok || !readme.data || Array.isArray(readme.data)) {
      return { error: blocked("SKILL_UPDATE_OWNER_README_UNAVAILABLE", 409) };
    }
    const doc = readme.data as Payload;
    const readmeSha = typeof doc.sha === "string" ? doc.sha.toLowerCase() : "";
    if (doc.type !== "file" || !SHA40_RE.test(readmeSha) ||
        doc.encoding !== "base64" || typeof doc.content !== "string" ||
        doc.content.length > 180000) {
      return { error: blocked("SKILL_UPDATE_OWNER_README_INVALID", 409) };
    }
    let content = "";
    try {
      const bytes = Uint8Array.from(atob(doc.content.replace(/\s/g, "")), c => c.charCodeAt(0));
      content = new TextDecoder("utf-8", { fatal: true }).decode(bytes);
    } catch {
      return { error: blocked("SKILL_UPDATE_OWNER_README_INVALID", 409) };
    }
    // A historical citation is not an owner declaration. Require one explicit
    // line declaring the governing asset, rather than a mere code occurrence.
    const ownerMatch = content.match(/(?:^|\n)\s*(?:[-*]\s*)?(ACT-[0-9]{4,})\s+is\s+the\s+governing\s+asset\b/i)
      ?? content.match(/(?:^|\n)\s*(?:[-*]\s*)?(?:source|governing)\s+authority\s*:\s*(ACT-[0-9]{4,})\b/i);
    // Exact bootstrap READMEs for the two owner-authorized repair targets.
    // Not an authority grant: SQL must independently match the Train-backed
    // owner receipt, current target blob, and canonical creation/legacy proof.
    const bootstrapOwner =
      (targetCode === "ACT-0043" && root === "skills/skill_creator" &&
       readmeSha === "f1e27d68ad593ce48a4ff9fc0b5146cdbf830fa2" &&
       content.includes("Operational identity: ACT-0043 — SKILL_CREATOR_LF_20260517_v0.2_CANDIDATO") &&
       content.includes("Historical provenance only: ACT-0045")) ||
      (targetCode === "LF_JUDGE_UPDATER" && root === "skills/lf_judge_updater" &&
       readmeSha === "31bbc41b863dc9ffdf07aeae788cdd367f2b3319" &&
       content.includes("ACT-0043 child EXEC-SKILL-4F7370443A29DBD6."));
    if (ownerMatch?.[1]?.toUpperCase() !== targetCode && !bootstrapOwner) {
      return { error: blocked("SKILL_UPDATE_OWNER_DECLARATION_MISMATCH", 409) };
    }
    githubOwner = { asset_code: targetCode, root_path: root,
      readme_path: readmePath, readme_blob_sha: readmeSha, main_sha: mainSha };
  }
  return { context: { main_sha: mainSha, target_blob_sha: blob, ...(fileSet?{file_set:fileSet}:{}), caller: { ...callerIdentity },
    ...(githubOwner ? { github_owner: githubOwner } : {}) } };
}

// Creation uses the authenticated native OIDC lane and proves absence from
// complete trees at one immutable main commit.
async function trustedCreationContext(config: Config, fetchFn: Fetcher, targetCode: unknown, targetPath: string, identity: CallerIdentity | undefined, kind: "SKILL" | "PROFILE"): Promise<{context?:Payload;error?:Response}> {
  const prefix = kind + "_CREATE";
  const directory = kind === "PROFILE" ? "profiles" : "skills";
  const codePattern = kind === "PROFILE" ? /^PERFIL-[A-Z0-9-]{1,140}-LF$/ : /^[A-Z][A-Z0-9_-]{3,159}$/;
  if (!identity || identity.method !== "GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1" ||
      identity.repository !== config.repository ||
      identity.workflow_ref !== config.repository+"/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main" ||
      !/^[1-9][0-9]{4,19}$/.test(identity.run_id) || !SHA40_RE.test(identity.workflow_sha))
    return {error:blocked(prefix + "_OIDC_IDENTITY_INVALID",403)};
  const [targetDirectory, slug, ...rest] = targetPath.split("/");
  if (typeof targetCode !== "string" || !codePattern.test(targetCode) ||
      targetDirectory !== directory || !/^[a-z0-9][a-z0-9_-]*$/.test(slug ?? "") ||
      rest.length !== 0 || targetPath !== directory + "/" + slug)
    return {error:blocked(prefix + "_TARGET_INVALID",400)};
  const ref=await githubGet(fetchFn,`/repos/${config.repository}/git/ref/heads/main`);
  const mainSha=String(((ref.data as Payload|null)?.object as Payload|undefined)?.sha??"");
  if (!ref.ok || !SHA40_RE.test(mainSha)) return {error:blocked(prefix + "_MAIN_UNRESOLVED",502)};
  const commit=await githubGet(fetchFn,`/repos/${config.repository}/git/commits/${mainSha}`);
  const doc=commit.data as Payload|null;
  const rootSha=String((doc?.tree as Payload|undefined)?.sha??"");
  if (!commit.ok || doc?.sha!==mainSha || !SHA40_RE.test(rootSha)) return {error:blocked(prefix + "_COMMIT_UNRESOLVED",502)};
  const tree=async (sha:string):Promise<Payload[]|null>=>{
    const response=await githubGet(fetchFn,`/repos/${config.repository}/git/trees/${sha}`);
    const body=response.data as Payload|null;
    if(!response.ok || body?.sha!==sha || body?.truncated!==false || !Array.isArray(body?.tree) ||
       body.tree.some(x=>!x || typeof x!=="object" || typeof x.path!=="string" || typeof x.type!=="string" || typeof x.sha!=="string" || !SHA40_RE.test(x.sha)))return null;
    const entries=body.tree as Payload[];
    if(new Set(entries.map(x=>x.path)).size!==entries.length)return null;
    return entries;
  };
  const root=await tree(rootSha);
  const targetTree=root?.filter(x=>x.path===directory);
  if(!targetTree || targetTree.length!==1 || targetTree[0].type!=="tree")
    return {error:blocked(prefix+"_"+directory.toUpperCase()+"_ROOT_UNRESOLVED",502)};
  const targetTreeSha=String(targetTree[0].sha);
  const entries=await tree(targetTreeSha);
  if(!entries)return {error:blocked(prefix + "_COMPLETE_TREE_REQUIRED",502)};
  if(entries.some(x=>String(x.path).toLowerCase()===slug.toLowerCase()))
    return {error:blocked(prefix + "_TARGET_ALREADY_EXISTS",409)};
  const refAgain=await githubGet(fetchFn,`/repos/${config.repository}/git/ref/heads/main`);
  if(!refAgain.ok || ((refAgain.data as Payload|null)?.object as Payload|undefined)?.sha!==mainSha)
    return {error:blocked(prefix + "_MAIN_DRIFT",409)};
  return {context:{main_sha:mainSha,caller:{...identity,native_method:identity.method,method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_"+prefix+"_V1"},
    github_target_absence:{target_code:targetCode,root_path:targetPath,main_sha:mainSha,root_tree_sha:rootSha,[directory+"_tree_sha"]:targetTreeSha,target_absent:true,tree_truncated:false}}};
}

// #5530: use the existing native caller and invoker; verify the dynamic predecessor and published candidate.
export function deriveSuccessorId(id: unknown): string | null {
  if (typeof id!=="string" || id.length>180) return null;
  if (/^EXEC-SKILL-[A-Z0-9]{16}$/.test(id)) return id+"-001";
  if (!/^EXEC-[A-Z0-9-]+-[0-9]{3}$/.test(id) || Number(id.slice(-3))>=999) return null;
  return id.slice(0,-3)+String(Number(id.slice(-3))+1).padStart(3,"0");
}
export async function trustedSuccessorContext(config:Config,fetchFn:Fetcher,input:Payload,identity:CallerIdentity|undefined):Promise<{context?:Payload;error?:Response}> {
  const id=input.predecessor_execution_id, c=input.candidate as Payload|undefined;
  if (Object.keys(input).sort().join(",")!=="candidate,predecessor_execution_id,reason" ||
      !deriveSuccessorId(id) || typeof input.reason!=="string" || !input.reason.trim() || input.reason.length>1000 ||
      !c || typeof c!=="object" || Array.isArray(c) || Object.keys(c).sort().join(",")!=="branch,commit_sha,tree" ||
      typeof c.branch!=="string" || !/^lf\/candidate\/[A-Za-z0-9_-]+(?:\/[A-Za-z0-9_-]+)*$/.test(c.branch) ||
      typeof c.commit_sha!=="string" || !SHA40_RE.test(c.commit_sha) || typeof c.tree!=="string" || !SHA40_RE.test(c.tree))
    return {error:blocked("SUCCESSOR_INPUT_INVALID",400)};
  if (!identity || identity.method!=="GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1" ||
      identity.repository!==config.repository ||
      identity.workflow_ref!==config.repository+"/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main" ||
      !/^[1-9][0-9]{4,19}$/.test(identity.run_id) || !SHA40_RE.test(identity.workflow_sha))
    return {error:blocked("SUCCESSOR_OIDC_IDENTITY_INVALID",403)};
  let rows:unknown;
  try {
    const response=await fetchFn(config.supabaseUrl+"/rest/v1/lf_operation_execution?execution_id=eq."+encodeURIComponent(String(id))+
      "&select=execution_id,operation_code,status,target_type,target_code,target_repo,target_path,manifest",
      {headers:{apikey:config.serviceRoleKey,authorization:"Bearer "+config.serviceRoleKey},signal:AbortSignal.timeout(15000)});
    if(!response.ok)return {error:blocked("SUCCESSOR_PREDECESSOR_READ_FAILED",502)};
    rows=await response.json();
  } catch {return {error:blocked("SUCCESSOR_PREDECESSOR_READ_FAILED",502)};}
  if(!Array.isArray(rows)||rows.length!==1)return {error:blocked("SUCCESSOR_PREDECESSOR_NOT_FOUND")};
  const p=rows[0] as Execution,m=p.manifest;
  if(p.execution_id!==id || p.operation_code!=="CREACION_PERFIL_LF" || !["IN_PROGRESS","SUPERSEDED"].includes(p.status) ||
    p.target_type!=="PERFIL" || p.target_repo!==config.repository || !/^PERFIL-[A-Z0-9-]+-LF$/.test(p.target_code) ||
    !/^profiles\/[a-z0-9][a-z0-9_-]*$/.test(p.target_path) || !m ||
    ["production_authorized","runtime_enabled","promotion_authorized","github_write_executed","runtime_write_executed","automatic_impact_authorized"].some(k=>m[k]!==false))
    return {error:blocked("SUCCESSOR_PREDECESSOR_SCOPE_INVALID")};
  const slug=p.target_path.split("/")[1],api="/repos/"+config.repository;
  const refPath=(branch:string)=>api+"/git/ref/heads/"+branch.split("/").map(encodeURIComponent).join("/");
  const readRef=async(branch:string):Promise<string>=>{
    const r=await githubGet(fetchFn,refPath(branch)), d=r.data as Payload|null, o=d?.object as Payload|undefined;
    if(!r.ok || d?.ref!=="refs/heads/"+branch || o?.type!=="commit" || !SHA40_RE.test(String(o.sha??"")))throw Error("REF_INVALID");
    return String(o.sha);
  };
  const entries=async(sha:string):Promise<Payload[]>=>{
    const r=await githubGet(fetchFn,api+"/git/trees/"+sha),d=r.data as Payload|null;
    if(!r.ok || d?.sha!==sha || d?.truncated!==false || !Array.isArray(d?.tree) ||
      d.tree.some(x=>!x || typeof x!=="object" || typeof x.path!=="string" || !SHA40_RE.test(String(x.sha??""))) ||
      new Set(d.tree.map(x=>x.path)).size!==d.tree.length)throw Error("TREE_INVALID");
    return d.tree as Payload[];
  };
  const childTree=async(sha:string,name:string,allowAbsent:boolean):Promise<string|null>=>{
    const list=await entries(sha),matches=list.filter(x=>String(x.path).toLowerCase()===name.toLowerCase());
    if(matches.length===0 && allowAbsent)return null;
    if(matches.length!==1 || matches[0].path!==name || matches[0].type!=="tree" || matches[0].mode!=="040000")throw Error("PATH_INVALID");
    return String(matches[0].sha);
  };
  const treeProof=async(commit:string,allowAbsent:boolean):Promise<Payload>=>{
    const r=await githubGet(fetchFn,api+"/git/commits/"+commit),d=r.data as Payload|null;
    const root=String((d?.tree as Payload|undefined)?.sha??"");
    if(!r.ok || d?.sha!==commit || !SHA40_RE.test(root))throw Error("COMMIT_INVALID");
    const profiles=await childTree(root,"profiles",false);
    if(!profiles)throw Error("PROFILES_ROOT_INVALID");
    const tree=await childTree(profiles,slug,allowAbsent);
    return {root_tree_sha:root,profiles_tree_sha:profiles,profile_tree_sha:tree,target_path:p.target_path,tree_truncated:false};
  };
  try {
    const main=await readRef("main"), candidate=await readRef(c.branch);
    if(candidate!==c.commit_sha)return {error:blocked("SUCCESSOR_CANDIDATE_BRANCH_DRIFT")};
    const [mp,cp]=await Promise.all([treeProof(main,true),treeProof(candidate,false)]);
    if(cp.profile_tree_sha!==c.tree)return {error:blocked("SUCCESSOR_CANDIDATE_TREE_MISMATCH")};
    const dp=m.documentary_preflight as Payload|undefined, priorAbsence=m.github_target_absence as Payload|undefined;
    if(typeof dp?.profile_source_tree_sha==="string" ?
       mp.profile_tree_sha!==dp.profile_source_tree_sha :
       !(priorAbsence?.target_absent===true || dp?.profile_source_phase==="TARGET_ABSENT") || mp.profile_tree_sha!==null)
      return {error:blocked("SUCCESSOR_MAIN_BASELINE_DRIFT")};
    if(await readRef("main")!==main || await readRef(c.branch)!==candidate)
      return {error:blocked("SUCCESSOR_GITHUB_REF_DRIFT")};
    return {context:{predecessor_execution_id:id,target_code:p.target_code,target_path:p.target_path,main_sha:main,
      caller:{...identity,native_method:identity.method,method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1"},
      main_proof:{...mp,main_sha:main,ref_stable:true},
      candidate_proof:{...cp,branch:c.branch,commit_sha:candidate,tree:c.tree,ref_stable:true}}};
  } catch {return {error:blocked("SUCCESSOR_GITHUB_PROOF_UNRESOLVED",502)};}
}

async function invokeSkill(e: Execution, body: Payload, config: Config, fetchFn: Fetcher, callerIdentity?: CallerIdentity): Promise<Response> {
  const skill = body.skill_code;
  const input = body.input;
  if (typeof skill !== "string" || !SKILL_CODE_RE.test(skill)) return blocked("PROFILE_SKILL_CODE_INVALID", 400);
  if (!input || typeof input !== "object" || Array.isArray(input) || JSON.stringify(input).length > MAX_SKILL_INPUT_BYTES) {
    return blocked("PROFILE_SKILL_INPUT_INVALID", 400);
  }
  // "_trusted" is reserved for this transport: whatever the request put there is dropped.
  const { _trusted: _discarded, ...cleanInput } = input as Payload;
  let skillInput: Payload = cleanInput;
  const profileCreate = skill === "PROFILE_CREATE_APPLY";
  const governedSuccessor = skill === "LF_SKILL_OPEN_SUCCESSOR_EXECUTION";
  const governedCreate = skill === "SKILL_CREATE_APPLY" || profileCreate;
  const governedUpdate = skill === "SKILL_UPDATE_APPLY";
  const governedProfileUpdate = skill === "PROFILE_UPDATE_APPLY";
  const governedSkill = governedCreate || governedUpdate || governedProfileUpdate || governedSuccessor;
  // Governed mutation openers are not Step40 READ_ONLY selections. The existing
  // SQL invoker verifies policy, operation authority, target and self-update approval.
  if ((governedUpdate || governedProfileUpdate) && (body.skill_selection_decision != null || body.skill_semantic_decision != null)) {
    return blocked(governedProfileUpdate ? "PROFILE_UPDATE_NO_SEMANTIC_WRITE_SELECTION" : "SKILL_UPDATE_NO_SEMANTIC_WRITE_SELECTION", 400);
  }
  if ((governedUpdate || governedProfileUpdate) && typeof cleanInput.target_path !== "string") {
    return blocked("PROFILE_SKILL_TARGET_PATH_INVALID", 400);
  }
  if (governedSuccessor) {
    const handoff=e.manifest?.router_profile_handoff as Payload|undefined;
    if(e.target_code!=="PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF" || handoff?.channel!=="PROGRAMACION" ||
       handoff.business!=="LF" || e.manifest.promotion_allowed!==false)
      return blocked("SUCCESSOR_PROFILE_POLICY_NOT_AUTHORIZED",403);
    if(body.skill_selection_decision!=null || body.skill_semantic_decision!=null)
      return blocked("SUCCESSOR_NO_SEMANTIC_WRITE_SELECTION",400);
    const resolved=await trustedSuccessorContext(config,fetchFn,cleanInput,callerIdentity);
    if(resolved.error)return resolved.error;
    skillInput={...cleanInput,_trusted:resolved.context};
  } else if (governedCreate) {
    const createPrefix = profileCreate ? "PROFILE_CREATE" : "SKILL_CREATE";
    if (typeof cleanInput.target_path !== "string") return blocked(createPrefix + "_TARGET_INVALID",400);
    const handoff=e.manifest?.router_profile_handoff as Payload|undefined;
    const business = String(handoff?.business ?? "");
    if (e.target_code!=="PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF" || handoff?.channel!=="PROGRAMACION" ||
        !(profileCreate ? business === "LF" : ["LF","SALY"].includes(business)))
      return blocked(createPrefix + "_PROFILE_POLICY_NOT_AUTHORIZED",403);
    if (profileCreate && (e.manifest.promotion_allowed !== false ||
        ["promotion_allowed","promotion_authorized","runtime_enabled","production_authorized"].some(
          k => Object.hasOwn(cleanInput,k) && cleanInput[k] !== false)))
      return blocked("PROFILE_CREATE_EFFECT_SCOPE_INVALID",403);
    if (body.skill_selection_decision != null || body.skill_semantic_decision != null)
      return blocked(createPrefix + "_NO_SEMANTIC_WRITE_SELECTION",400);
    const resolved=await trustedCreationContext(config,fetchFn,cleanInput.target_code,cleanInput.target_path,callerIdentity,profileCreate ? "PROFILE" : "SKILL");
    if(resolved.error)return resolved.error;
    skillInput={...cleanInput,_trusted:resolved.context};
  } else if (typeof cleanInput.target_path === "string") {
    const resolved = await trustedSkillContext(config, fetchFn, skill, cleanInput.target_code, cleanInput.target_path, callerIdentity, cleanInput.related_paths);
    if (resolved.error) return resolved.error;
    skillInput = { ...cleanInput, _trusted: resolved.context };
  }
  // The authenticated RUN owns channel and profile. The governed skill invoker
  // checks operation authority and lets the registered opener authorize the child.
  // The selection wrapper is the path for skills selected in the profile plan.
  const handoff = e.manifest?.router_profile_handoff as Payload | undefined;
  const channel = typeof handoff?.channel === "string" ? handoff.channel : "";
  if (!["PRODUCTO", "PROGRAMACION", "OPERACIONES"].includes(channel))
    return blocked("PROFILE_SKILL_ROUTER_CHANNEL_UNRESOLVED", 409);
  let semantic: Payload | null = null;
  if (!governedSkill) {
    const chosen = selectedSkillDecision(e, body);
    if (chosen.error) return chosen.error;
    semantic = chosen.value;
  }
  let response: Response;
  try {
    response = await fetchFn(`${config.supabaseUrl}/rest/v1/rpc/${governedSkill ? "lf_skill_invoke_v1" : "lf_profile_skill_invoke_selected_v1"}`, {
      method: "POST",
      headers: { apikey: config.serviceRoleKey, authorization: `Bearer ${config.serviceRoleKey}`, "content-type": "application/json" },
      body: JSON.stringify(governedSkill ? {p_skill:skill,p_execution_id:e.execution_id,p_input:skillInput} : { p_execution_id: e.execution_id, p_channel: channel,
        p_skill_code: skill, p_input: skillInput, p_semantic_decision: semantic }),
      signal: AbortSignal.timeout(30_000),
    });
  } catch { return blocked("PROFILE_SKILL_INVOKE_TRANSPORT_FAILED", 502); }
  const data = await parseResponse(response) as Payload | null;
  if (!response.ok) {
    // The invoker raises explicit, human-readable block reasons (what is missing and where): pass them on.
    const detail = typeof data?.message === "string" ? data.message.slice(0, 400) : null;
    return respond({ outcome: "BLOCKED", code: "PROFILE_SKILL_INVOKE_REJECTED", skill_code: skill, execution_id: e.execution_id, detail }, 409);
  }
  // Official SQL invoker can fail closed with HTTP 200 + status BLOCKED/FAILED.
  // Never convert that response into a successful profile skill invocation.
  if (!data || data.status === "BLOCKED" || data.status === "FAILED" || data.status === "SKILL_FAILED_AS_FINDING") {
    return respond({outcome:"BLOCKED",
      code:typeof data?.blocking_code==="string" ? data.blocking_code : "PROFILE_SKILL_INVOKER_NOT_COMPLETED",
      skill_code:skill,execution_id:e.execution_id},409);
  }
  if(governedSkill && (data.status!=="COMPLETED" || typeof data.skill_run_id!=="string" ||
      !/^RUN-[A-Z0-9]{16,24}$/.test(data.skill_run_id) || data.child_execution_id!==(governedSuccessor ? deriveSuccessorId(cleanInput.predecessor_execution_id) : "EXEC-SKILL-"+data.skill_run_id.slice(4,20)) ||
      data.effect_verified!==false || data.next_action!=="VERIFY_CHILD_OPERATION_BEFORE_PROFILE_CLOSE"))
    return blocked(governedSuccessor ? "SUCCESSOR_CHILD_READBACK_INVALID" : profileCreate ? "PROFILE_CREATE_CHILD_READBACK_INVALID" :
      governedCreate ? "SKILL_CREATE_CHILD_READBACK_INVALID" : governedProfileUpdate ? "PROFILE_UPDATE_CHILD_READBACK_INVALID" : "SKILL_UPDATE_CHILD_READBACK_INVALID", 409);
  return respond({ outcome: "SKILL_INVOKED", skill_code: skill, execution_id: e.execution_id, profile_code: e.target_code, result: data });
}

// Governed skill update steps through the EXISTING OIDC Edge and recorder.
// No Router dispatch, extra executor, model provider or product write.
const SKILL_UPDATE_PREWRITE_STEPS = [
 "router","skill_resolve","baseline_read","change_scope",
 "regression_plan","pre_write_execution_binding_gate",
] as const;


const SKILL_UPDATE_POSTWRITE_STEPS = [
 "github_write","github_readback","deterministic_validation","semantic_judge",
 "regression_after","close","report_output",
] as const;

// Same OIDC Edge, same operation-neutral SQL core; no additional writer or Router path.
// Exact source-bound QA for the two effect-contract repairs. This is documentary
// and deterministic regression evidence, NOT a native J18 effect or runtime promotion.
export async function verifyEffectSkillSourceQa(
  fetchFn: Fetcher, repository: string, runId: unknown, run: Payload,
  targetCode: string, candidateSha256: string,
): Promise<boolean> {
  const workflow=".github/workflows/saly-creative-order-create-pg17.yml";
  if(!["ACT-0043","LF_JUDGE_UPDATER"].includes(targetCode) ||
     !/^[0-9a-f]{64}$/.test(candidateSha256) ||
     !Number.isInteger(runId)||Number(runId)<1||
     run.name!=="SALY Creative Order PG17 (isolated)"||run.path!==workflow||
     run.event!=="pull_request"||run.status!=="completed"||run.conclusion!=="success"||
     !SHA40_RE.test(String(run.head_sha??""))||
     (run.head_repository as Payload|undefined)?.full_name!==repository||
     !Number.isInteger(run.run_attempt)||Number(run.run_attempt)<1)
    return false;
  const api="/repos/"+repository;
  const ref=await githubGet(fetchFn,api+"/git/ref/heads/main");
  const main=String(((ref.data as Payload|null)?.object as Payload|undefined)?.sha??"");
  if(!ref.ok||!SHA40_RE.test(main))return false;
  // The support QA can run on a separate head because both candidate revisions
  // are frozen. Accept only the exact QA workflow already present on main.
  const [trusted,executed,jobsRes]=await Promise.all([
    githubGet(fetchFn,api+"/contents/"+workflow+"?ref="+main),
    githubGet(fetchFn,api+"/contents/"+workflow+"?ref="+run.head_sha),
    githubGet(fetchFn,api+"/actions/runs/"+runId+"/attempts/"+run.run_attempt+"/jobs?per_page=100"),
  ]);
  const trustedSha=(trusted.data as Payload|null)?.sha;
  if(!trusted.ok||!executed.ok||!SHA40_RE.test(String(trustedSha??""))||
     trustedSha!==(executed.data as Payload|null)?.sha)return false;
  const jobs=(jobsRes.data as Payload|null)?.jobs;
  if(!jobsRes.ok||!Array.isArray(jobs))return false;
  const matching=jobs.filter(j=>(j as Payload)?.name==="LF effect SKILL QA "+targetCode+" "+candidateSha256);
  const job=matching[0] as Payload|undefined;
  const steps=job?.steps;
  return matching.length===1&&job?.head_sha===run.head_sha&&job?.run_id===runId&&
    job?.status==="completed"&&job?.conclusion==="success"&&Array.isArray(steps)&&
    ["Verify frozen skill source and baseline","Exercise source-bound effect regressions"].every(name=>
      steps.filter(s=>(s as Payload)?.name===name&&(s as Payload)?.status==="completed"&&
        (s as Payload)?.conclusion==="success").length===1);
}

async function recordSkillPostWriteSteps(
 parent:Execution,child:Execution,steps:Payload[],config:Config,fetchFn:Fetcher,
):Promise<Response>{
 const childId=child.execution_id;
 const ledgerUrl=config.supabaseUrl+"/rest/v1/lf_operation_execution_steps?execution_id=eq."+
   encodeURIComponent(childId)+"&select=step_order,step_id,status,evidence_payload&order=step_order.asc";
 const getLedger=async():Promise<Payload[]|null>=>{
   try{
     const r=await fetchFn(ledgerUrl,{method:"GET",headers:{
       apikey:config.serviceRoleKey,authorization:"Bearer "+config.serviceRoleKey,
     },signal:AbortSignal.timeout(15000)});
     const rows=await parseResponse(r);
     return r.ok&&Array.isArray(rows)?rows as Payload[]:null;
   }catch{return null;}
 };
 const existing=await getLedger();
 const pre=["init_execution","router","skill_resolve","baseline_read",
   "change_scope","regression_plan","pre_write_execution_binding_gate"];
 if(!existing||pre.some((name,i)=>existing.filter(row=>
     row.step_id===name&&row.step_order===i*10&&row.status==="STEP_PASS_WITH_EVIDENCE").length!==1))
   return blocked("SKILL_POST60_PREWRITE_LEDGER_INCOMPLETE");
 const gate=existing.find(r=>r.step_id==="pre_write_execution_binding_gate")?.evidence_payload as Payload|undefined;
 const plan=gate?.write_plan;
 const before=Array.isArray(child.manifest?.update_file_set)?child.manifest.update_file_set as SkillFile[]:null;
 const expected=Array.isArray(plan)&&plan.length===(before?.length??1)?(plan[0] as Payload):null;
 if(!expected||expected.path!==child.target_path||
   typeof expected.content_sha256!=="string"||
   !/^[0-9a-f]{64}$/.test(expected.content_sha256)||
   child.manifest?.pre_write_bound_write_plan_sha256!==gate?.write_plan_hash||
   child.manifest?.pre_write_bound_main_revision!==gate?.bound_revision||
   child.manifest?.pre_write_bound_target_blob_sha!==gate?.source_blob_sha)
   return blocked("SKILL_POST60_FROZEN_PREWRITE_INVALID");
 const first=steps[0].evidence_payload as Payload;
 const prNumber=first.pr_number;
 if(!Number.isInteger(prNumber)||Number(prNumber)<1)
   return blocked("SKILL_POST60_PR_NUMBER_REQUIRED",400);
 if(steps.some(item=>(item.evidence_payload as Payload).pr_number!==prNumber))
   return blocked("SKILL_POST60_PR_IDENTITY_DRIFT",400);
 const api="/repos/"+config.repository;
 const prRes=await githubGet(fetchFn,api+"/pulls/"+prNumber);
 if(!prRes.ok||!prRes.data||typeof prRes.data!=="object")
   return blocked("SKILL_POST60_PR_UNRESOLVED",502);
 const pr=prRes.data as Payload;
 const head=pr.head as Payload|undefined,base=pr.base as Payload|undefined;
 const headRepo=head?.repo as Payload|undefined;
 const headSha=head?.sha;
 if(pr.number!==prNumber||headRepo?.full_name!==config.repository||
   base?.ref!=="main"||typeof head?.ref!=="string"||
   !/^[A-Za-z0-9_./-]{3,180}$/.test(head.ref)||
   typeof headSha!=="string"||!SHA40_RE.test(headSha)||
   typeof gate?.bound_revision!=="string")
   return blocked("SKILL_POST60_PR_BINDING_DRIFT");

 // Main may advance for this very Edge fix. Rebind only when the skill's
 // canonical baseline blob and declared owner README have not changed.
 if(pr.merged!==true){
   const current=await githubGet(fetchFn,api+"/git/ref/heads/main");
   const mainSha=String(((current.data as Payload|null)?.object as Payload|undefined)?.sha??"");
   if(!current.ok||!SHA40_RE.test(mainSha))
     return blocked("SKILL_POST60_MAIN_READBACK_FAILED");
   const source=await githubGet(fetchFn,api+"/contents/"+
     child.target_path.split("/").map(encodeURIComponent).join("/")+"?ref="+mainSha);
   const rootPath=child.target_path.split("/").slice(0,2).join("/");
   const owner=await githubGet(fetchFn,api+"/contents/"+
     rootPath+"/README.md?ref="+mainSha);
   const prov=child.manifest?.owner_provenance as Payload|undefined;
   if(!owner.ok||
      (before ? !sameSkillFiles(await readSkillFiles(fetchFn,api,mainSha,before.map(f=>f.path)),before)
              : !source.ok||(source.data as Payload)?.sha!==gate?.source_blob_sha)||
      (owner.data as Payload)?.sha!==prov?.readme_blob_sha)
     return blocked("SKILL_POST60_BASELINE_OR_OWNER_DRIFT");
 }
 const filename=child.target_path.split("/").map(encodeURIComponent).join("/");
 const fileRes=await githubGet(fetchFn,api+"/contents/"+filename+"?ref="+headSha);
 const file=fileRes.data as Payload|null;
 if(!fileRes.ok||!file||Array.isArray(file)||file.type!=="file"||
   file.encoding!=="base64"||typeof file.content!=="string"||
   !SHA40_RE.test(String(file.sha??""))||file.content.length>500000)
   return blocked("SKILL_POST60_TARGET_NOT_READABLE",502);
 let sha256="";
 try{
   const bytes=Uint8Array.from(atob(file.content.replace(/\s/g,"")),c=>c.charCodeAt(0));
   const digest=await crypto.subtle.digest("SHA-256",bytes);
   sha256=Array.from(new Uint8Array(digest)).map(x=>x.toString(16).padStart(2,"0")).join("");
 }catch{return blocked("SKILL_POST60_CONTENT_HASH_FAILED",502);}
 if(sha256!==expected.content_sha256)
   return blocked("SKILL_POST60_CANDIDATE_SHA256_MISMATCH");
 const files=await githubGet(fetchFn,api+"/pulls/"+prNumber+"/files?per_page=100");
 if(!files.ok||!Array.isArray(files.data)||files.data.length<1||files.data.length>20)
   return blocked("SKILL_POST60_PR_FILE_SCOPE_UNPROVEN",502);
 const paths=files.data.map(v=>String((v as Payload).filename??""));
 const root=child.target_path.split("/").slice(0,-1).join("/");
 let verifiedSet:SkillFile[]|null=null;
 if(before){
   if(!Array.isArray(plan)||!skillPaths(before.map(f=>f.path),child.target_path)||
      pr.changed_files!==before.length||paths.length!==before.length||
      before.some(f=>!(files.data as Payload[]).some(row=>row.filename===f.path&&
        row.status===(f.blob_sha===null?"added":"modified"))))
     return blocked("SKILL_BATCH_DIFF_MISMATCH");
   verifiedSet=await verifySkillFiles(fetchFn,api,headSha,plan as Payload[],before);
   if(!verifiedSet)return blocked("SKILL_BATCH_HASH_MISMATCH");
   if(pr.merged===true){
     const merged=String(pr.merge_commit_sha??"");
     if(!SHA40_RE.test(merged)||!sameSkillFiles(await readSkillFiles(fetchFn,api,merged,before.map(f=>f.path)),verifiedSet))
       return blocked("SKILL_BATCH_MERGE_READBACK_FAILED");
   }
 }else if(!paths.includes(child.target_path)||paths.some(p=>
    p!==child.target_path&&!(p.startsWith(root+"/")&&
      /^test_[A-Za-z0-9_.-]+\.py$/.test(p.slice(root.length+1)))))
   return blocked("SKILL_POST60_PR_SCOPE_EXCEEDED");
 const verifyRun=async(runId:unknown,name:string,sha:string):Promise<boolean>=>{
   if(!Number.isInteger(runId)||Number(runId)<=0)return false;
   const r=await githubGet(fetchFn,api+"/actions/runs/"+runId);
   const run=r.data as Payload|null;
   return !!(r.ok&&run&&run.name===name&&run.status==="completed"&&
     run.conclusion==="success"&&run.head_sha===sha);
 };
 let completed=0;
 const receipts:Payload[]=[];
 for(const item of steps){
   const step=String(item.step_id);
   const input=item.evidence_payload as Payload;
   if(input.blocking_codes&&(!Array.isArray(input.blocking_codes)||input.blocking_codes.length))
     return blocked("SKILL_POST60_INPUT_BLOCKERS_NOT_CLEAN");
   const prior=await getLedger();
   if(!prior)return blocked("SKILL_POST60_READBACK_FAILED",502);
   const index=SKILL_UPDATE_POSTWRITE_STEPS.indexOf(step as typeof SKILL_UPDATE_POSTWRITE_STEPS[number]);
   const earlier=SKILL_UPDATE_POSTWRITE_STEPS.slice(0,index);
   if(earlier.some(s=>prior.filter(r=>r.step_id===s&&r.status==="STEP_PASS_WITH_EVIDENCE").length!==1))
     return blocked("SKILL_POST60_PRIOR_STEP_MISSING");
   if((step==="github_write"||step==="github_readback")&&
      ((input.commit_sha&&input.commit_sha!==headSha)||
       (input.exact_head&&input.exact_head!==headSha)||
       (input.branch&&input.branch!==head.ref)))
     return blocked("SKILL_POST60_GITHUB_RECEIPT_MISMATCH");
   if(step==="deterministic_validation"||step==="regression_after"){
     if(!await verifyRun(input.pase_run_id,"PASE",headSha))
       return blocked("SKILL_POST60_PASE_EXACT_HEAD_REQUIRED");
     const qa=await githubGet(fetchFn,api+"/actions/runs/"+input.test_run_id);
     const run=qa.data as Payload|null;
     if(!qa.ok||!run||run.status!=="completed"||run.conclusion!=="success"||
       !SHA40_RE.test(String(run.head_sha??"")))
       return blocked("SKILL_POST60_TEST_RUN_NOT_VERIFIED");
     // The original S26 suite verifies a Python validator, not the Creator
     // instruction pack. Select the applicable existing workflow job server-side.
     // A successful workflow containing only skipped jobs is not QA evidence.
     if(child.target_code==="ACT-0045"&&child.target_path==="skills/profile_creator/SKILL.md"){
       const qaPrs=run.pull_requests;
       const qaRepo=run.head_repository as Payload|undefined;
       if(run.name!=="SALY Creative Order PG17 (isolated)"||
          run.path!==".github/workflows/saly-creative-order-create-pg17.yml"||
          run.event!=="pull_request"||run.head_sha!==headSha||
          qaRepo?.full_name!==config.repository||
          !Array.isArray(qaPrs)||!qaPrs.some(p=>(p as Payload)?.number===prNumber)||
          !Number.isInteger(run.run_attempt)||Number(run.run_attempt)<1)
         return blocked("SKILL_POST60_PROFILE_CREATOR_QA_BINDING_REQUIRED");
       const jobsRes=await githubGet(fetchFn,api+"/actions/runs/"+input.test_run_id+
         "/attempts/"+run.run_attempt+"/jobs?per_page=100");
       const jobs=(jobsRes.data as Payload|null)?.jobs;
       if(!jobsRes.ok||!Array.isArray(jobs))
         return blocked("SKILL_POST60_PROFILE_CREATOR_QA_JOB_REQUIRED");
       const matching=jobs.filter(j=>(j as Payload)?.name==="LF Profile Creator SKILL source-bound QA");
       const job=matching[0] as Payload|undefined;
       const jobSteps=job?.steps;
       if(matching.length!==1||job?.head_sha!==headSha||job?.run_id!==input.test_run_id||
          job?.status!=="completed"||job?.conclusion!=="success"||!Array.isArray(jobSteps)||
          ["Verify exact candidate source and preserve prior capabilities",
           "Compose exact candidate on governed base",
           "Validate PE10 current capture and historical tamper rejection",
           "Run existing Creator pack validator",
           "Run source-bound pack repair regressions"].some(name=>
             jobSteps.filter(s=>(s as Payload)?.name===name&&
               (s as Payload)?.status==="completed"&&(s as Payload)?.conclusion==="success").length!==1))
         return blocked("SKILL_POST60_PROFILE_CREATOR_QA_JOB_REQUIRED");
     }else if((child.target_code==="ACT-0043"&&child.target_path==="skills/skill_creator/SKILL.md")||
              (child.target_code==="LF_JUDGE_UPDATER"&&child.target_path==="skills/lf_judge_updater/SKILL.md")){
       if(paths.length!==1||!await verifyEffectSkillSourceQa(fetchFn,config.repository,input.test_run_id,run,child.target_code,sha256))
         return blocked("SKILL_POST60_EFFECT_SKILL_SOURCE_QA_REQUIRED");
       // The immutable candidate hash is embedded in the trusted workflow job name.
       // The job checks exact candidate bytes, baseline and effect-contract regressions.
     }else if(child.target_code==="ACT-0045"&&child.target_path==="skills/profile_creator/validators/validate_candidate_depth.py"){
       // Example-quality preflight is not the historical S26 evolution comparator.
       const qaPath=".github/workflows/saly-creative-order-create-pg17.yml";
       const qaPrs=run.pull_requests;
       const qaRepo=run.head_repository as Payload|undefined;
       if(run.name!=="SALY Creative Order PG17 (isolated)"||run.path!==qaPath||
          run.event!=="pull_request"||run.id!==input.test_run_id||run.head_sha!==headSha||
          qaRepo?.full_name!==config.repository||
          !Array.isArray(qaPrs)||!qaPrs.some(p=>(p as Payload)?.number===prNumber)||
          !Number.isInteger(run.run_attempt)||Number(run.run_attempt)<1||
          paths.some(p=>p!==child.target_path&&p!=="skills/profile_creator/validators/test_pack_regression_preflight.py"))
         return blocked("SKILL_POST60_EXAMPLE_QA_BINDING_REQUIRED");
       const current=await githubGet(fetchFn,api+"/git/ref/heads/main");
       const mainSha=String(((current.data as Payload|null)?.object as Payload|undefined)?.sha??"");
       if(!current.ok||!SHA40_RE.test(mainSha))
         return blocked("SKILL_POST60_EXAMPLE_QA_SOURCE_REQUIRED");
       const [trustedWorkflow,candidateWorkflow]=await Promise.all([
         githubGet(fetchFn,api+"/contents/"+qaPath+"?ref="+mainSha),
         githubGet(fetchFn,api+"/contents/"+qaPath+"?ref="+headSha),
       ]);
       const trustedBlob=(trustedWorkflow.data as Payload|null)?.sha;
       if(!trustedWorkflow.ok||!candidateWorkflow.ok||
          !SHA40_RE.test(String(trustedBlob??""))||
          trustedBlob!==(candidateWorkflow.data as Payload|null)?.sha)
         return blocked("SKILL_POST60_EXAMPLE_QA_SOURCE_REQUIRED");
       const jobsRes=await githubGet(fetchFn,api+"/actions/runs/"+input.test_run_id+
         "/attempts/"+run.run_attempt+"/jobs?per_page=100");
       const jobs=(jobsRes.data as Payload|null)?.jobs;
       if(!jobsRes.ok||!Array.isArray(jobs))
         return blocked("SKILL_POST60_EXAMPLE_QA_JOB_REQUIRED");
       const matching=jobs.filter(j=>(j as Payload)?.name==="LF Profile Creator example quality source-bound QA");
       const job=matching[0] as Payload|undefined;
       const jobSteps=job?.steps;
       if(matching.length!==1||job?.head_sha!==headSha||job?.run_id!==input.test_run_id||
          job?.status!=="completed"||job?.conclusion!=="success"||!Array.isArray(jobSteps)||
          ["Verify exact validator PR scope","Run exact example regression suite",
           "Run existing candidate depth self-test"].some(name=>
             jobSteps.filter(s=>(s as Payload)?.name===name&&
               (s as Payload)?.status==="completed"&&(s as Payload)?.conclusion==="success").length!==1))
         return blocked("SKILL_POST60_EXAMPLE_QA_JOB_REQUIRED");
     }else if(before && paths.every(p=>/^skills\/profile_creator\/operational_cases\/[a-z][a-z0-9_]*\/(?:[A-Za-z0-9_.-]+\.case\.json|runs\/[A-Za-z0-9_.-]+\.json)$/.test(p))){
       // Test evidence is data. Use the existing signed-in-workflow measurement
       // and require the exact measured files, profile and revision.
       const slug=paths[0].split("/")[3];
       const baseSha=String(input.measured_revision??"");
       if(paths.some(p=>p.split("/")[3]!==slug)||!SHA40_RE.test(baseSha)||
          run.head_sha!==pr.merge_commit_sha||pr.merged!==true||
          typeof pr.merged_at!=="string"||!verifiedSet)
         return blocked("SKILL_CASE_QA_SOURCE_MISMATCH");
       const proof=await verifyEvolutionProofRun({
         repository:config.repository,mode:"measure",profileSlug:slug,baseSha,
         runId:input.test_run_id,notBefore:pr.merged_at,
         gh:async path=>{
           const r=await githubGet(fetchFn,api+path);
           return r.ok?r.data:null;
         }
       });
       if(!proof.ok)return blocked("SKILL_CASE_QA_PROOF_INVALID");
       const measured=proof.evidence.proof as Payload;
       const op=measured.operational as Payload|undefined;
       if(op?.status!=="MEASURED"||!Array.isArray(op.problems)||op.problems.length||
          !Array.isArray(op.unmeasured_cases)||op.unmeasured_cases.length||
          !Array.isArray(op.unmet_checks)||!/^[0-9a-f]{64}$/.test(String(op.profile_tree_sha256??""))||
          measured.proof_sha256!==input.measurement_sha256||
          op.profile_tree_sha256!==input.profile_tree_sha256)
         return blocked("SKILL_CASE_QA_MEASUREMENT_INCOMPLETE");
     }else if(run.name!=="LF S26 Native Validator Binding Regression"){
       return blocked("SKILL_POST60_TEST_RUN_NOT_VERIFIED");
     }
     // A verified merge tree already covers every path at that exact QA SHA.
     if(!(verifiedSet && pr.merged===true && run.head_sha===pr.merge_commit_sha)) for(const path of ((child.target_code==="ACT-0043"&&child.target_path==="skills/skill_creator/SKILL.md")||
                         (child.target_code==="LF_JUDGE_UPDATER"&&child.target_path==="skills/lf_judge_updater/SKILL.md"))?[]:paths){
       const p=path.split("/").map(encodeURIComponent).join("/");
       const old=await githubGet(fetchFn,api+"/contents/"+p+"?ref="+run.head_sha);
       const now=await githubGet(fetchFn,api+"/contents/"+p+"?ref="+headSha);
       if(!old.ok||!now.ok||(old.data as Payload)?.sha!==(now.data as Payload)?.sha)
         return blocked("SKILL_POST60_QA_SOURCE_DRIFT");
     }
   }
   if(step==="semantic_judge"){
     const review=input.semantic_judge_result as Payload|undefined;
     if(!review||review.review_mode!=="CURRENT_CONTEXT_REVIEW"||
       review.independent_review_attested!==false||
       review.verdict!=="PASS_REVIEWED_CURRENT_CONTEXT"||
       !Array.isArray(input.coverage_manifest)||input.coverage_manifest.length<1||
       !Array.isArray(input.authority_checks)||input.authority_checks.length<1||
       !Array.isArray(input.directionality_checks)||input.directionality_checks.length<1||
       !Array.isArray(input.upstream_validity_checks)||input.upstream_validity_checks.length<1||
       typeof input.evidence_ceiling_check!=="string"||
       input.router_direct_consistency!=="NOT_TESTED / not_applicable / ROUTER_ONLY")
       return blocked("SKILL_POST60_SEMANTIC_EVIDENCE_INCOMPLETE");
   }
   if(step==="close"||step==="report_output"){
     if(pr.merged!==true||!SHA40_RE.test(String(pr.merge_commit_sha??""))||
       child.manifest?.runtime_write_executed!==false||
       child.manifest?.automatic_runtime_promotion!==false||
       !Array.isArray(input.open_blockers)||input.open_blockers.length!==0)
       return blocked("SKILL_POST60_CLOSE_NOT_AUTHORIZED");
   }
   const attested:Payload={...input,
     ...(verifiedSet?{verified_file_set:verifiedSet,rollback_files:before}:{}),
     pr_number:prNumber,git_commit_sha:headSha,source_sha256:sha256,
     candidate_path:child.target_path,verification_source:"EXISTING_OIDC_EDGE_GITHUB_API",
     blocking_codes:[]};
   if(step==="github_write")
     Object.assign(attested,{branch:head.ref,written_files:paths,
       commit_sha:headSha,identity_preserved:true});
   if(step==="github_readback")
     Object.assign(attested,{exact_head:headSha,readback_files:paths,
       sha_match:true,identity_preserved:true});
   if(step==="close")
     Object.assign(attested,{all_required_steps_clean:true,open_blockers:[],
       runtime_unchanged:true,no_auto_promotion:true});
   if(step==="report_output")
     Object.assign(attested,{exact_head:headSha,open_blockers:[],
       next_gate:input.next_gate??"RETURN_TO_PARENT_PROFILE"});
   const receipt=await rpc(config,fetchFn,"lf_record_operation_step_core_v1",{
      p_execution_id:childId,p_step_id:step,p_evidence_ref:item.evidence_ref,
      p_evidence_payload:attested,p_actor_execution_id:parent.execution_id,
      p_expected_operation_code:"ACTUALIZACION_SKILL_LF",
      p_expected_target_type:"SKILL",p_contract_status:"ACTIVE_ENFORCEMENT",
      p_binding_status:"ACTIVE_ENFORCEMENT",p_judge_status:"ACTIVE_ENFORCEMENT",
      p_trust_validation:{valid:true,source:"OIDC_EDGE_GITHUB_VERIFIED",
        server_assertions:[],server_hard_fails:[],verified_head_sha:headSha,
        verified_sha256:sha256},
      p_close_on_report_output:step==="report_output",
      p_recorder_name:"lf_skill_update_post60_existing_core_oidc_v1",
   });
   if(receipt.error||receipt.result?.outcome!=="STEP_RECORDED"||
     receipt.result?.status!=="STEP_PASS_WITH_EVIDENCE")
     return blocked(String(receipt.result?.code??"SKILL_POST60_CORE_REJECTED"));
   const back=await getLedger();
   if(!back||back.filter(r=>r.step_id===step&&
     r.status==="STEP_PASS_WITH_EVIDENCE").length!==1)
     return blocked("SKILL_POST60_STEP_READBACK_FAILED");
   completed++;
   receipts.push({step_id:step,status:"STEP_PASS_WITH_EVIDENCE"});
 }
 const last=String(steps[steps.length-1].step_id);
 return respond({outcome:"SKILL_CHILD_STEP_BATCH_RECORDED",
   execution_id:parent.execution_id,child_execution_id:childId,steps_recorded:completed,
   steps:receipts,next_step:last==="report_output"?"RETURN_TO_PARENT_PROFILE":
     SKILL_UPDATE_POSTWRITE_STEPS[
       SKILL_UPDATE_POSTWRITE_STEPS.indexOf(last as typeof SKILL_UPDATE_POSTWRITE_STEPS[number])+1],
   child_completed:last==="report_output",no_file_write:true});
}

// Shared creation-contract ordering. Authorization stays in the existing caller.
export function resolveCreationStepContract(rows: unknown): {contracts:Payload[];ordered:string[];boundary:number}|null {
 if(!Array.isArray(rows)||!rows.length)return null;
 const contracts=rows.slice();
 if(contracts.some(r=>!r||typeof r!=="object"||Array.isArray(r)||typeof r.step_id!=="string"||!Number.isInteger(r.step_order)||
   !Number.isInteger(r.execution_order??r.step_order)||!Array.isArray(r.required_evidence_keys))||
   new Set(contracts.map(r=>r.step_id)).size!==contracts.length||
   new Set(contracts.map(r=>r.step_order)).size!==contracts.length)return null;
 contracts.sort((a,b)=>Number(a.execution_order??a.step_order)-Number(b.execution_order??b.step_order));
 if(contracts.some((r,i)=>i>0&&Number(r.execution_order??r.step_order)<=Number(contracts[i-1].execution_order??contracts[i-1].step_order)))return null;
 const ordered=contracts.map(r=>String(r.step_id)).filter(n=>n!=="init_execution");
 const boundary=ordered.indexOf("github_write");
 if(contracts[0].step_id!=="init_execution"||boundary<1||ordered[boundary-1]!=="pre_write_execution_binding_gate"||
   ordered.indexOf("github_readback")!==boundary+1||ordered.indexOf("close")<=boundary)return null;
 return {contracts,ordered,boundary};
}

// Cursor is informational only: authority and every step verdict stay in the server recorder.
export function resolveSkillCreationCursor(ordered: readonly string[], entries: unknown): string|null {
 if(!Array.isArray(entries))return null;
 const statuses=new Map<string,string>();
 for(const row of entries){
   if(!row||typeof row!=="object"||typeof row.step_id!=="string"||typeof row.status!=="string"||statuses.has(row.step_id))return null;
   statuses.set(row.step_id,row.status);
 }
 const next=ordered.find(step=>statuses.get(step)!=="STEP_CLEAN_PASS");
 return next==="github_write"?"github_write_SEPARATE_GOVERNED_GATE":next??null;
}

// A legacy Creator execution has historical provenance, not a fictitious live parent.
// A continuation grant must be attached by a completed governed migration;
// it cannot be supplied by the issue body or inferred from documentary preflight.
// Generic lifecycle route (Adaptive Harness, Macrolote 1). An execution opened by the governed native profile
// creator continues by its own pins: the database admits it (pins what exists), decides same execution vs successor
// and checks every step transition against the Núcleo. No predecessor, candidate, Git tree or binding is required.
export const GENERIC_CREATOR_OPENER_METHOD="GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1";
export function genericCreatorEligible(child:any,identity:CallerIdentity|undefined,repository:string):string|null{
 const m=child?.manifest??{};
 if(child?.operation_code!=="CREACION_PERFIL_LF"||child?.target_type!=="PERFIL"||child?.status!=="IN_PROGRESS"||child?.target_repo!==repository)
  return "LIFECYCLE_GENERIC_EXECUTION_INVALID";
 if(!identity||identity.method!=="GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1"||identity.repository!==repository)
  return "LIFECYCLE_GENERIC_IDENTITY_INVALID";
 if(m.governed_caller_method!==GENERIC_CREATOR_OPENER_METHOD||m.caller_repository!==repository||m.caller_workflow_ref!==identity.workflow_ref)
  return "LIFECYCLE_GENERIC_OPENER_MISMATCH";
 if(m.promotion_authorized===true||m.production_authorized===true||m.runtime_enabled===true)
  return "LIFECYCLE_GENERIC_EFFECT_AUTHORITY_PRESENT";
 return null;
}
export async function genericCreatorAdmit(call:(name:string,args:Payload)=>Promise<any>,executionId:string):
 Promise<{ok:true;continuity:Payload;admission:Payload|null}|{ok:false;code:string;detail:unknown}>{
 let decision=await call("lf_execution_continuation_decide_v1",{p_execution_id:executionId});
 let admission:Payload|null=null;
 if(decision?.decision==="ADMIT_REQUIRED"){
  admission=await call("lf_execution_admit_v1",{p_execution_id:executionId,p_facts:{}});
  if(admission?.outcome!=="ADMITTED")return {ok:false,code:String(admission?.code??"LIFECYCLE_ADMISSION_FAILED"),detail:admission};
  decision=await call("lf_execution_continuation_decide_v1",{p_execution_id:executionId});
 }
 if(decision?.decision!=="SAME_EXECUTION")
  return {ok:false,code:"LIFECYCLE_"+String(decision?.code??decision?.decision??"CONTINUITY_UNRESOLVED"),detail:decision};
 return {ok:true,continuity:decision,admission};
}

export function creatorContinuityBlockCode(child: any, grant: any, actor: any, identity: CallerIdentity|undefined, repository: string, revision: unknown, qualified: unknown): string|null {
 if(!identity||identity.method!=="GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1"||
    identity.repository!==repository||identity.workflow_ref!==repository+"/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main"||
    !/^[1-9][0-9]{4,19}$/.test(identity.run_id)||!/^[0-9a-f]{40}$/.test(identity.workflow_sha))
   return "CREATOR_CONTINUITY_OIDC_INVALID";
 if(child?.operation_code!=="CREACION_PERFIL_LF"||child?.target_type!=="PERFIL"||child?.status!=="IN_PROGRESS"||
    child?.target_repo!==repository||!/^profiles\/[a-z0-9][a-z0-9_-]*$/.test(String(child?.target_path??""))||
    child?.manifest?.production_authorized!==false||child?.manifest?.runtime_enabled!==false||
    child?.manifest?.promotion_authorized!==false||child?.manifest?.github_write_executed!==false)
   return "CREATOR_CONTINUITY_EXECUTION_INVALID";
 if(!grant||grant.schema_version!=="LF_CREATOR_CONTINUITY_BINDING_V1"||
    grant.execution_id!==child.execution_id||grant.operation_code!==child.operation_code||
    grant.target_code!==child.target_code||grant.target_path!==child.target_path||grant.repository!==repository||
    grant.historical_parent_execution_id!==child.created_by_execution_id||
    grant.caller_method!==identity.method||grant.workflow_ref!==identity.workflow_ref||
    grant.scope!=="PREWRITE_EVIDENCE_ONLY"||grant.production_authorized!==false||
    grant.promotion_authorized!==false||grant.github_write_allowed!==false||
    !/^[0-9a-f]{40}$/.test(String(grant.candidate_tree??""))||
    grant.candidate_tree!==child.manifest?.documentary_preflight?.candidate_source_tree_sha||
    !/^[0-9a-f]{64}$/.test(String(grant.operation_revision_sha256??"")))
   return "CREATOR_CONTINUITY_BINDING_REQUIRED";
 // A governed successor has a server-owned invoker binding, not a Train actor.
 // The existing SQL qualification RPC verifies the invocation, preserved ledger,
 // predecessor disposition and reconciliation event before returning true.
 if(grant.source_kind==="GOVERNED_SUCCESSOR_SKILL"){
   const ph=actor?.manifest?.router_profile_handoff;
   if(!actor||actor.execution_id!==grant.bound_by_execution_id||
      actor.execution_id!==child.created_by_execution_id||actor.status!=="IN_PROGRESS"||
      actor.operation_code!=="EJECUCION_PERFIL_LF"||actor.target_type!=="PERFIL"||
      actor.target_code!=="PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF"||
      actor.manifest?.read_only!==true||actor.manifest?.no_write!==true||
      actor.manifest?.governed_repair_write!==false||actor.manifest?.promotion_allowed!==false||
      ph?.profile_code!==actor.target_code||ph?.channel!=="PROGRAMACION"||ph?.business!=="LF"||
      ph?.router_authorization_receipt?.profile_execution_allowed!==true||
      ph?.router_authorization_receipt?.effect_authority!==false||
      grant.predecessor_execution_id!==child.manifest?.supersedes_execution||
      deriveSuccessorId(grant.predecessor_execution_id)!==child.execution_id||
      grant.historical_step_approvals_transfer!==false||child.manifest?.historical_step_approvals_transfer!==false||
      !/^[0-9a-f]{64}$/.test(String(grant.predecessor_ledger_sha256??""))||
      grant.predecessor_ledger_sha256!==child.manifest?.predecessor_ledger_sha256||
      !/^RUN-[A-Z0-9]{16,24}$/.test(String(grant.skill_run_id??""))||
      child.manifest?.profile_handoff?.skill_run_id!==grant.skill_run_id||
      child.manifest?.profile_handoff?.source_execution_id!==actor.execution_id)
     return "CREATOR_CONTINUITY_SUCCESSOR_RECEIPT_INVALID";
   return revision===grant.operation_revision_sha256&&qualified===true?null:"CREATOR_CONTINUITY_QUALIFICATION_STALE";
 }
 const phase4Successor=/^[0-9]{14}_lf_profile_creation_phase4_judges_v1$/.test(String(actor?.target_code??""))&&
   (actor?.manifest?.pr===5396||actor?.manifest?.pr==="5396")&&child.execution_id==="EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-004"&&
   grant.predecessor_execution_id==="EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261207-003"&&
   child.manifest?.historical_step_approvals_transfer===false;
 if(!actor||actor.execution_id!==grant.bound_by_execution_id||actor.status!=="COMPLETED"||
    actor.operation_code!=="ACTUALIZACION_DB_LF"||actor.target_type!=="MIGRATION"||
    actor.target_repo!==repository||!(/^[0-9]{14}_lf_profile_creation_continuity_binding_v1$/.test(String(actor.target_code??""))||
       ((actor.target_code==="20261207185300_lf_profile_creation_continuity_binding_003_v1"||phase4Successor)&&
        actor.execution_id===child.created_by_execution_id&&
        grant.predecessor_execution_id===child.manifest?.supersedes_execution&&
        typeof grant.predecessor_execution_id==="string"&&
        grant.historical_step_approvals_transfer===false&&
        /^[0-9a-f]{64}$/.test(String(grant.predecessor_ledger_sha256??""))&&
        grant.predecessor_ledger_sha256===child.manifest?.predecessor_ledger_sha256))||
    actor.target_path!=="supabase/migrations/"+actor.target_code+".sql"||
    actor.manifest?.producer!=="lf-migration-merge-train"||
    actor.execution_id!=="EXEC-DB-TRAIN-PR"+actor.manifest?.pr+"-"+actor.target_code.slice(0,14)+"-R"+actor.manifest?.train_run_id||
    actor.manifest?.router_authority_receipt?.execution_id!==actor.execution_id||
    actor.manifest?.router_authority_receipt?.target_code!==actor.target_code||
    !/^[0-9a-f]{64}$/.test(String(actor.manifest?.router_authority_receipt?.fingerprint_sha256??"")))
   return "CREATOR_CONTINUITY_TRAIN_RECEIPT_INVALID";
 if(revision!==grant.operation_revision_sha256||qualified!==true)
   return "CREATOR_CONTINUITY_QUALIFICATION_STALE";
 return null;
}
async function creatorScalar(config: Config, fetchFn: Fetcher, name: string, args: Payload): Promise<unknown> {
 try {
   const response=await fetchFn(config.supabaseUrl+"/rest/v1/rpc/"+name,{method:"POST",
     headers:{apikey:config.serviceRoleKey,authorization:"Bearer "+config.serviceRoleKey,"content-type":"application/json"},
     body:JSON.stringify(args),signal:AbortSignal.timeout(15000)});
   return response.ok?await parseResponse(response):null;
 } catch {return null;}
}
async function readCreatorBindingActor(config: Config, fetchFn: Fetcher, id: unknown, sourceKind?:unknown): Promise<unknown> {
 if(typeof id!=="string"||!(sourceKind==="GOVERNED_SUCCESSOR_SKILL"?/^EXEC-[A-Z0-9-]{1,175}$/:/^EXEC-DB-TRAIN-PR[0-9]+-[0-9]{14}-R[0-9]+$/).test(id))return null;
 try {
   const response=await fetchFn(config.supabaseUrl+"/rest/v1/lf_operation_execution?execution_id=eq."+encodeURIComponent(id)+
     "&select=execution_id,status,operation_code,target_type,target_code,target_repo,target_path,manifest",
     {method:"GET",headers:{apikey:config.serviceRoleKey,authorization:"Bearer "+config.serviceRoleKey},signal:AbortSignal.timeout(15000)});
   const data=await parseResponse(response);
   return response.ok&&Array.isArray(data)&&data.length===1?data[0]:null;
 }catch{return null;}
}

// Independently approved Train source binding, never inherited effect authority.
export function creatorExactSourceSubject(binding:unknown,child:any):Payload|null {
 const b=phase4Object(binding)?binding:null,x=b?.subject as Payload|undefined;
 if(b?.schema_version!=="LF_CREATOR_SOURCE_PUBLICATION_AUTHORITY_V1"||!PHASE4_SHA.test(String(b.subject_sha256??""))||
   !x||x.execution_id!==child.execution_id||x.operation_code!==child.operation_code||x.target_code!==child.target_code||
   x.target_path!==child.target_path||x.repository!==child.target_repo||
   x.operation_revision_sha256!==child.manifest?.creator_continuity_binding?.operation_revision_sha256||
   x.scope!=="EXACT_PROFILE_SOURCE_ONLY"||x.publication_route!=="LF_MIGRATION_MERGE_TRAIN"||
   ["runtime_authorized","production_authorized","promotion_authorized","business_effect_authorized"].some(k=>x[k]!==false)||
   !phase4Object(x.candidate)||x.candidate.tree!==child.manifest?.creator_continuity_binding?.candidate_tree||
   x.candidate.tree!==child.manifest?.successor_candidate?.tree||x.candidate.branch!==child.manifest?.successor_candidate?.branch||
   x.candidate.commit_sha!==child.manifest?.successor_candidate?.commit_sha||
   !PHASE4_SHA.test(String(x.write_plan_sha256??""))||!Array.isArray(x.write_plan)||!x.write_plan.length)return null;
 return x;
}
export function creatorExactSourceFiles(rows:unknown,plan:unknown,shaKey:string):boolean {
 if(!Array.isArray(rows)||!Array.isArray(plan)||!plan.length||rows.length!==plan.length)return false;
 const map=new Map(plan.map(x=>[x.path,x.blob_sha]));
 return map.size===plan.length&&new Set(rows.map(x=>x?.path)).size===rows.length&&
  rows.every(x=>phase4Object(x)&&typeof x.path==="string"&&SHA40_RE.test(String(x[shaKey]??""))&&map.get(x.path)===x[shaKey]);
}
// Reuse the existing immutable Train actor, and the plan already recorded by the operation.
async function readCreatorExactSourceSubject(child:Execution,config:Config,fetchFn:Fetcher,atGate:boolean):Promise<Payload|null>{
 const binding=child.manifest?.creator_source_publication_authority as Payload|undefined;
 const subject=creatorExactSourceSubject(binding,child);
 if(!subject||!binding)return null;
 // After the one-time gate, reuse its durable governed receipt instead of asking
 // the owner or revalidating the Train authorization for every subsequent step.
 if(!atGate){
   const rows=await creatorReadRows(config,fetchFn,child.execution_id,"step_id,status,evidence_payload",["pre_write_execution_binding_gate"]);
   const gate=rows?.find(x=>x.step_id==="pre_write_execution_binding_gate"&&x.status==="STEP_CLEAN_PASS")?.evidence_payload;
   return gate?.creator_source_authority_sha256===binding.subject_sha256&&
     gate?.write_plan_hash===subject.write_plan_sha256?subject:null;
 }
 const actor=await readCreatorBindingActor(config,fetchFn,binding.bound_by_execution_id) as any;
 if(!actor||actor.execution_id!==binding.bound_by_execution_id||actor.status!=="COMPLETED"||
   actor.operation_code!=="ACTUALIZACION_DB_LF"||actor.target_type!=="MIGRATION"||
   actor.target_repo!==config.repository||!/^\d{14}_lf_creator_source_publication_authority_v1$/.test(String(actor.target_code??""))||
   actor.target_path!=="supabase/migrations/"+actor.target_code+".sql"||
   actor.manifest?.producer!=="lf-migration-merge-train"||
   actor.execution_id!=="EXEC-DB-TRAIN-PR"+actor.manifest.pr+"-"+actor.target_code.slice(0,14)+"-R"+actor.manifest.train_run_id)return null;
 const authorization=await creatorScalar(config,fetchFn,"lf_router_downstream_authority_validate_v1",{p_execution_id:actor.execution_id});
 if(!phase4Object(authorization)||authorization.code!=="ROUTER_DOWNSTREAM_AUTHORITY_VALID")return null;
 const rows=await creatorReadRows(config,fetchFn,child.execution_id,"step_id,status,evidence_payload",["pre_destination_resolution_gate"]);
 const plan=rows?.find(x=>x.step_id==="pre_destination_resolution_gate"&&x.status==="STEP_CLEAN_PASS")?.evidence_payload?.write_plan;
 return creatorExactSourceFiles(plan,subject.write_plan,"blob_sha")?subject:null;
}
async function creatorSourceTrainReadback(child:Execution,subject:Payload,evidence:Payload,config:Config,fetchFn:Fetcher,step:string):Promise<boolean>{
 const pr=Number(evidence.pr_number),commit=String(evidence.commit_sha??""),root=child.target_path;
 if(!Number.isSafeInteger(pr)||pr<1||!SHA40_RE.test(commit)||evidence.repo!==config.repository||evidence.branch!=="main")return false;
 const base="/repos/"+config.repository;
 const read=async(path:string)=>{const r=await githubGet(fetchFn,base+path);return r.ok?r.data as any:null;};
 // On independent readback reuse the already recorded writer receipt, then
 // the existing per-file GitHub verification below checks every actual blob.
 if(step==="github_readback"){
   const prior=await creatorReadRows(config,fetchFn,child.execution_id,"step_id,status,evidence_payload",["github_write"]);
   const written=prior?.find(x=>x.step_id==="github_write"&&x.status==="STEP_CLEAN_PASS")?.evidence_payload;
   return written?.pr_number===evidence.pr_number&&written?.commit_sha===commit&&
     creatorExactSourceFiles(evidence.readback_files,subject.write_plan,"file_sha");
 }
 const [p,prior]=await Promise.all([read("/pulls/"+pr),creatorReadRows(config,fetchFn,child.execution_id,
  "step_id,status,created_at,evidence_payload",["pre_write_execution_binding_gate"])]);
 const gate=prior?.find(x=>x.step_id==="pre_write_execution_binding_gate"&&x.status==="STEP_CLEAN_PASS");
 if(!p||p.number!==pr||p.merged!==true||p.merge_commit_sha!==commit||p.base?.ref!=="main"||
    p.base?.repo?.full_name!==config.repository||!SHA40_RE.test(String(p.head?.sha??""))||
    !gate||!Number.isFinite(Date.parse(p.merged_at))||!Number.isFinite(Date.parse(gate.created_at))||
    Date.parse(p.merged_at)<Date.parse(gate.created_at)||!Number.isInteger(p.changed_files)||p.changed_files<1||p.changed_files>100)return false;
 const [files,st,ref,doc]=await Promise.all([read("/pulls/"+pr+"/files?per_page=100"),
  read("/commits/"+p.head.sha+"/status"),read("/git/ref/heads/main"),read("/git/commits/"+commit)]);
 if(!Array.isArray(files)||files.length!==p.changed_files||files.some(x=>typeof x.filename!=="string"||
  !x.filename.startsWith(root+"/")||(x.previous_filename&&!x.previous_filename.startsWith(root+"/")))||
  !Array.isArray(st?.statuses)||!st.statuses.some((x:any)=>x.context==="lf-merge-train/verified"&&x.state==="success"&&
    Number.isFinite(Date.parse(x.created_at))&&Date.parse(x.created_at)<=Date.parse(p.merged_at))||
  !SHA40_RE.test(String(ref?.object?.sha??""))||doc?.sha!==commit||!SHA40_RE.test(String(doc?.tree?.sha??"")))return false;
 const current=ref.object.sha;
 if(current!==commit){const cmp=await read("/compare/"+commit+"..."+current);
  if(cmp?.status!=="ahead"||cmp?.base_commit?.sha!==commit||cmp?.merge_base_commit?.sha!==commit)return false;}
 const treeAt=async(commitDoc:any)=>{
   let sha=commitDoc?.tree?.sha;
   for(const part of root.split("/")){
     if(!SHA40_RE.test(String(sha??"")))return null;
     const tr=await read("/git/trees/"+sha);
     if(tr?.sha!==sha||tr?.truncated!==false||!Array.isArray(tr.tree))return null;
     const node=tr.tree.filter((x:any)=>x.path===part&&x.type==="tree");
     if(node.length!==1)return null;sha=node[0].sha;
   }
   return sha;
 };
 const frozen=(subject.candidate as Payload).tree;
 if(await treeAt(doc)!==frozen)return false;
 if(current!==commit&&await treeAt(await read("/git/commits/"+current))!==frozen)return false;
 const items=step==="github_write"?evidence.written_files:evidence.readback_files;
 return creatorExactSourceFiles(items,subject.write_plan,"file_sha");
}

// Creator-only diagnostic checkpoint. No step, semantic verdict or effect is
// recorded by this branch. The existing OIDC grant and live cursor gate it.
const PHASE4_CURSOR_STEPS = new Set(["completeness","compatibility","rubric","sandbox","manifest","rule_trace","partial_scope_guard"]);
const PHASE4_SHA = /^[0-9a-f]{64}$/;
const EMPTY_GIT_BLOB_SHA = "e69de29bb2d1d6434b8b29ae775ad8c2e48c5391";
const phase4Object = (x:unknown):x is Payload => !!x && typeof x==="object" && !Array.isArray(x);
const phase4Keys = (x:Payload, keys:string[]) => Object.keys(x).sort().join(",")===keys.slice().sort().join(",");
export function creatorRequiredFilesComplete(required:unknown, inventory:ReadonlyMap<string,string>):required is string[] {
 if(!Array.isArray(required)||!required.length||new Set(required).size!==required.length)return false;
 return required.every(p=>typeof p==="string"&&inventory.has(p)&&inventory.get(p)!==EMPTY_GIT_BLOB_SHA);
}
async function creatorReadRows(config:Config, fetchFn:Fetcher, id:string, select:string, stepIds?:readonly string[]):Promise<any[]|null>{
 try{
   const r=await fetchFn(config.supabaseUrl+"/rest/v1/lf_operation_execution_steps?execution_id=eq."+encodeURIComponent(id)+"&select="+select+(stepIds?.length?"&step_id=in.("+stepIds.map(encodeURIComponent).join(",")+")":""),
     {method:"GET",headers:{apikey:config.serviceRoleKey,authorization:"Bearer "+config.serviceRoleKey},signal:AbortSignal.timeout(15000)});
   const d=await parseResponse(r);
   return r.ok&&Array.isArray(d)?d:null;
 }catch{return null;}
}
/** Minimal projection of the existing specialized judge result, not a new ledger.
 * The caller invokes this only after the leased recorder, using a server-side row
 * read while the same lease is held. No native semantic independence is inferred.
 */
export function creatorSpecializedJudgmentReadback(executionId:string,operation:string,stepId:string,
  evidenceRef:unknown,result:Payload,rows:unknown):Payload|null{
 const row=Array.isArray(rows)&&rows.length===1?rows[0]:null;
 if(!row||row.execution_id!==executionId||row.step_id!==stepId||row.status!=="STEP_CLEAN_PASS"||
   typeof evidenceRef!=="string"||!evidenceRef.trim()||row.evidence_ref!==evidenceRef||
   typeof row.judge_code!=="string"||!row.judge_code.trim()||row.derived_by_judge!==row.judge_code||
   row.judge_result!==row.status||row.derived_result!==row.status||
   row.recorder!=="lf_record_creacion_perfil_step_v1"||
   result.outcome!=="STEP_RECORDED"||result.status!==row.status||result.step_id!==stepId||
   (result.replay!==true&&(result.execution_id!==executionId||result.operation_code!==operation||
     result.mini_judge_code!==row.judge_code||result.mini_judge_result!==row.status)))return null;
 return {schema_version:"LF_CREATOR_SPECIALIZED_STEP_READBACK_V1",execution_id:executionId,
   operation_code:operation,step_id:stepId,judge_code:row.judge_code,result:row.judge_result,
   source:"CANONICAL_STEP_LEDGER_READBACK",replay:result.replay===true,effect_authority:false};
}
async function creatorCheckpointRead(config:Config,fetchFn:Fetcher,id:string):Promise<any|null>{
 try{
   const r=await fetchFn(config.supabaseUrl+"/rest/v1/lf_operation_execution?execution_id=eq."+encodeURIComponent(id)+"&select=execution_id,status,checkpoint_seq,checkpoint_payload,manifest",
     {method:"GET",headers:{apikey:config.serviceRoleKey,authorization:"Bearer "+config.serviceRoleKey},signal:AbortSignal.timeout(15000)});
   const d=await parseResponse(r);
   return r.ok&&Array.isArray(d)&&d.length===1?d[0]:null;
 }catch{return null;}
}
function phase4ReceiptRows(value:unknown):boolean{
 if(!Array.isArray(value)||value.length<1||value.length>100)return false;
 const seen=new Set<string>();
 for(const row of value){
   if(!phase4Object(row)||!phase4Keys(row,["task_id","observation_sha256","decision","finding"])||
      typeof row.task_id!=="string"||!/^[A-Za-z0-9_.-]{1,100}$/.test(row.task_id)||seen.has(row.task_id)||
      !PHASE4_SHA.test(String(row.observation_sha256??""))||
      !["SUPPORTED","DEFECT","NEEDS_EXTERNAL_EVIDENCE"].includes(String(row.decision))||
      typeof row.finding!=="string"||row.finding.trim().length<20||row.finding.length>8000)return false;
   seen.add(row.task_id);
 }
 return true;
}
async function creatorPhase4Checkpoint(child:Execution,request:unknown,ordered:readonly string[],config:Config,fetchFn:Fetcher,identity:CallerIdentity,genericAdmission:boolean):Promise<Response>{
 if(!phase4Object(request)||!["READ","APPEND"].includes(String(request.mode))||
    !PHASE4_SHA.test(String(request.plan_sha256??""))||
    !SHA40_RE.test(String(request.candidate_tree??""))||
    !SHA40_RE.test(String(request.commit_sha??""))||
    (request.mode==="READ"?!phase4Keys(request,["mode","plan_sha256","candidate_tree","commit_sha"]):
     !phase4Keys(request,["mode","plan_sha256","candidate_tree","commit_sha","batch_index","rows","tasks"])||
      !Number.isSafeInteger(request.batch_index)||Number(request.batch_index)<1||
      Number(request.batch_index)>200||!phase4ReceiptRows(request.rows)||JSON.stringify(request.rows).length>24000))
   return blocked("CREATOR_PHASE4_CHECKPOINT_INPUT_INVALID",400);
 const entries=await creatorReadRows(config,fetchFn,child.execution_id,"step_id,status");
 if(!entries)return blocked("CREATOR_PHASE4_CHECKPOINT_LEDGER_UNAVAILABLE",502);
 const cursor=resolveSkillCreationCursor(ordered,entries);
 const sourceRows=await creatorReadRows(config,fetchFn,child.execution_id,"step_id,status,evidence_payload",["canonical_design"]);
 const design=sourceRows?.find(x=>x.step_id==="canonical_design"&&x.status==="STEP_CLEAN_PASS")?.evidence_payload?.design_complete;
 const source=design?.candidate_source_ref;
 if(!cursor||!PHASE4_CURSOR_STEPS.has(cursor)||source?.candidate_tree!==request.candidate_tree||
    source?.commit_sha!==request.commit_sha||source?.repository!==config.repository||source?.target_path!==child.target_path)
   return blocked("CREATOR_PHASE4_CHECKPOINT_CURSOR_OR_SOURCE_MISMATCH");
 const grant=child.manifest?.creator_continuity_binding as Payload;
 // Historical grants keep their exact candidate binding. Fresh/generic creation has already
 // passed the server-owned generic admission and continuity checks in recordSkillChildSteps.
 // Never accept an admission or grant from the request body.
 if(genericAdmission ? !!grant || design?.candidate_tree!==request.candidate_tree : grant?.candidate_tree!==request.candidate_tree)
   return blocked("CREATOR_PHASE4_CHECKPOINT_GRANT_MISMATCH",403);
 if(request.mode==="APPEND"){
   if(!Array.isArray(request.tasks)||!Array.isArray(request.rows)||request.tasks.length!==request.rows.length||
      !Array.isArray(design?.files)||JSON.stringify(request.tasks).length>12000)
     return blocked("CREATOR_PHASE4_CHECKPOINT_TASK_SOURCE_INVALID");
   const byId=new Map(request.rows.map((r:any)=>[r.task_id,r.observation_sha256]));
   const inventory=new Map(design.files.map((f:any)=>[f.path,f.blob_sha]));
   const seen=new Set<string>();
   for(const task of request.tasks){
     if(!phase4Object(task)||!phase4Keys(task,["task_id","gate","criterion","observation_sha256","source_refs"])||
        typeof task.task_id!=="string"||seen.has(task.task_id)||
        !["compatibility","rubric","rule_trace"].includes(String(task.gate))||
        !task.task_id.startsWith(String(task.gate)+".")||byId.get(task.task_id)!==task.observation_sha256||
        typeof task.criterion!=="string"||task.criterion.trim().length<20||
        !Array.isArray(task.source_refs)||task.source_refs.length<2||
        task.source_refs.some((r:any)=>!phase4Object(r)||!phase4Keys(r,["path","blob_sha","line_start","line_end"])||
          typeof r.path!=="string"||inventory.get(r.path)!==r.blob_sha||
          !Number.isSafeInteger(r.line_start)||!Number.isSafeInteger(r.line_end)||Number(r.line_start)<1||Number(r.line_end)<Number(r.line_start)))
       return blocked("CREATOR_PHASE4_CHECKPOINT_TASK_SOURCE_INVALID");
     seen.add(task.task_id);
   }
 }
 const plan=String(request.plan_sha256);
 const id=child.execution_id;
 const validateState=(row:any):any|null=>{
   if(!row||row.execution_id!==id||row.status!=="IN_PROGRESS"||!Number.isSafeInteger(row.checkpoint_seq)||row.checkpoint_seq<0)return null;
   if(row.checkpoint_seq===0&&(row.checkpoint_payload===null||JSON.stringify(row.checkpoint_payload)==="{}"))
     return {schema_version:"LF_CREATOR_PHASE4_DIAGNOSTIC_CHECKPOINT_V1",execution_id:id,candidate_tree:request.candidate_tree,commit_sha:request.commit_sha,plans:{}};
   const data=row.checkpoint_payload;
   if(!phase4Object(data)||data.schema_version!=="LF_CREATOR_PHASE4_DIAGNOSTIC_CHECKPOINT_V1"||
      data.execution_id!==id||data.candidate_tree!==request.candidate_tree||data.commit_sha!==request.commit_sha||
      !phase4Object(data.plans))return null;
   return data;
 };
 const reply=(row:any,state:any)=>respond({outcome:"CREATOR_PHASE4_CHECKPOINT_VERIFIED",execution_id:id,
   candidate_tree:request.candidate_tree,commit_sha:request.commit_sha,plan_sha256:plan,
   checkpoint_seq:row.checkpoint_seq,batches:state.plans[plan]??[],next_step:cursor,
   no_step_recorded:true,semantic_pass:false,no_file_write:true});
 if(request.mode==="READ"){
   const row=await creatorCheckpointRead(config,fetchFn,id); const state=validateState(row);
   return state?reply(row,state):blocked("CREATOR_PHASE4_CHECKPOINT_STATE_CONFLICT");
 }
 // Acquire the existing fenced execution lease; never overwrite another
 // checkpoint format or a previous batch. Sequence and readback are server-owned.
 const owner="creator-phase4-oidc:"+identity.run_id;
 const lease=await creatorScalar(config,fetchFn,"fn_lf_operation_acquire_lease_v1",{p_execution_id:id,p_lease_owner:owner,p_ttl_seconds:60,p_actor_execution_id:id}) as any;
 if(lease?.result!=="LEASE_ACQUIRED"||lease.execution_id!==id||lease.lease_owner!==owner||!Number.isSafeInteger(lease.lease_fence))
   return blocked("CREATOR_PHASE4_CHECKPOINT_LEASE_UNAVAILABLE");
 try{
   const row=await creatorCheckpointRead(config,fetchFn,id);const state=validateState(row);
   if(!state)return blocked("CREATOR_PHASE4_CHECKPOINT_STATE_CONFLICT");
   const live=await creatorReadRows(config,fetchFn,id,"step_id,status");
   if(!live||resolveSkillCreationCursor(ordered,live)!==cursor)return blocked("CREATOR_PHASE4_CHECKPOINT_CURSOR_MOVED");
   if(genericAdmission){
     // Recheck the existing continuation authority under the same fenced lease.
     const decision=await creatorScalar(config,fetchFn,"lf_execution_continuation_decide_v1",{p_execution_id:id}) as Payload|null;
     if(decision?.decision!=="SAME_EXECUTION"||decision.execution_id!==id||decision.operation_code!==child.operation_code)
       return blocked("CREATOR_PHASE4_CHECKPOINT_CONTINUITY_CHANGED");
     const current=await creatorReadRows(config,fetchFn,id,"step_id,status,evidence_payload",["canonical_design"]);
     const currentDesign=current?.find(x=>x.step_id==="canonical_design"&&x.status==="STEP_CLEAN_PASS")?.evidence_payload?.design_complete;
     if(JSON.stringify(currentDesign)!==JSON.stringify(design))return blocked("CREATOR_PHASE4_CHECKPOINT_CURSOR_OR_SOURCE_MISMATCH");
   }
   const batches=state.plans[plan]??[];
   if(!Array.isArray(batches))return blocked("CREATOR_PHASE4_CHECKPOINT_STATE_CONFLICT");
   const index=Number(request.batch_index);
   const same=(a:unknown,b:unknown):boolean=>{
     if(Array.isArray(a)&&Array.isArray(b))return a.length===b.length&&a.every((v,i)=>same(v,b[i]));
     if(phase4Object(a)&&phase4Object(b))return phase4Keys(a,Object.keys(b))&&Object.keys(a).every(k=>same(a[k],b[k]));
     return a===b;
   };
   const batch={plan_sha256:plan,batch_index:index,rows:request.rows,tasks:request.tasks};
   if(index<=batches.length)return same(batches[index-1],batch)?reply(row,state):blocked("CREATOR_PHASE4_CHECKPOINT_IMMUTABLE_CONFLICT");
   if(index!==batches.length+1)return blocked("CREATOR_PHASE4_CHECKPOINT_GAP");
   state.plans[plan]=[...batches,batch];
   if(Object.keys(state.plans).length>20||JSON.stringify(state).length>500000)return blocked("CREATOR_PHASE4_CHECKPOINT_CAPACITY_EXCEEDED");
   const seq=row.checkpoint_seq+1;
   const saved=await creatorScalar(config,fetchFn,"fn_lf_operation_checkpoint_v1",{p_execution_id:id,p_lease_owner:owner,
      p_lease_fence:lease.lease_fence,p_checkpoint_seq:seq,p_checkpoint_payload:state,p_actor_execution_id:id}) as any;
   if(!["CHECKPOINT_PERSISTED","REPLAY_CHECKPOINT"].includes(saved?.result)||saved?.checkpoint_seq!==seq)
     return blocked("CREATOR_PHASE4_CHECKPOINT_WRITE_FAILED",502);
   const back=await creatorCheckpointRead(config,fetchFn,id);const verified=validateState(back);
   if(!verified||back.checkpoint_seq!==seq||!same(verified,state))return blocked("CREATOR_PHASE4_CHECKPOINT_READBACK_MISMATCH",502);
   return reply(back,verified);
 }finally{
   await creatorScalar(config,fetchFn,"fn_lf_operation_release_lease_v1",{p_execution_id:id,p_lease_owner:owner,
     p_lease_fence:lease.lease_fence,p_actor_execution_id:id});
 }
}

// Deterministic gates derive evidence from the actual frozen Git source,
// not from booleans or file counts supplied by the model. Read only.
async function creatorPhase4Deterministic(child:Execution,stepId:string,config:Config,fetchFn:Fetcher):Promise<{evidence:Payload;ref:string}|null>{
 const rows=await creatorReadRows(config,fetchFn,child.execution_id,"step_id,status,evidence_payload",["canonical_design",stepId==="manifest"?"completeness":"operational_evidence_pack_check"]);
 const design=rows?.find(x=>x.step_id==="canonical_design"&&x.status==="STEP_CLEAN_PASS")?.evidence_payload?.design_complete;
 const src=design?.candidate_source_ref;
 if(!src||src.repository!==config.repository||src.target_path!==child.target_path||
    !SHA40_RE.test(String(src.commit_sha??""))||!SHA40_RE.test(String(src.candidate_tree??""))||
    src.candidate_tree!==design.candidate_tree||!Array.isArray(design.files)||!design.files.length||
    design.files.length>1000)return null;
 // Step 250 already proved the exact manifest bytes and inventory. Step 290
 // consumes that clean ledger receipt, not a new GitHub tree/blob traversal.
 // SQL still independently judges manifest identity, count and status.
 if(stepId==="manifest"){
   const prior=rows?.find(x=>x.step_id==="completeness"&&x.status==="STEP_CLEAN_PASS")?.evidence_payload?.output_completeness;
   if(!phase4Object(prior)||prior.candidate_tree!==src.candidate_tree||prior.commit_sha!==src.commit_sha||
      prior.present_files!==design.files.length||typeof prior.manifest_content!=="string")return null;
   const inventory=new Map<string,string>();
   for(const entry of design.files){
     if(!phase4Object(entry)||typeof entry.path!=="string"||!entry.path||
       entry.path.split("/").some((p:string)=>!p||p==="."||p===".."||p.toLowerCase()===".git")||
       inventory.has(entry.path)||!SHA40_RE.test(String(entry.blob_sha??"")))return null;
     inventory.set(entry.path,String(entry.blob_sha));
   }
   try{
     const raw=new TextEncoder().encode(prior.manifest_content);
     const prefix=new TextEncoder().encode("blob "+raw.length+"\0");
     const full=new Uint8Array(prefix.length+raw.length);full.set(prefix);full.set(raw,prefix.length);
     const hex=(b:ArrayBuffer)=>Array.from(new Uint8Array(b)).map(x=>x.toString(16).padStart(2,"0")).join("");
     const oid=hex(await crypto.subtle.digest("SHA-1",full));
     if(inventory.get("manifest.json")!==oid)return null;
     const m=JSON.parse(prior.manifest_content);
     if(!phase4Object(m)||m.profile_pack_id!==prior.profile_pack_id||
       m.runtime!=="NO_HABILITADO"||m.automatic_impact!=="BLOQUEADO"||
       !creatorRequiredFilesComplete(m.required_files,inventory)||
       prior.required_files!==m.required_files.length)return null;
     const inventorySha=hex(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(
       JSON.stringify([...inventory.entries()].sort((a,b)=>a[0].localeCompare(b[0]))))));
     const evidence={manifest_present:{candidate_tree:src.candidate_tree,commit_sha:src.commit_sha,
       inventory_sha256:inventorySha,manifest_blob_sha:oid,profile_pack_id:m.profile_pack_id,
       manifest_content:prior.manifest_content,sha256:hex(await crypto.subtle.digest("SHA-256",raw)),
       file_count:inventory.size,runtime:m.runtime,automatic_impact:m.automatic_impact},blocking_codes:[]};
     if(JSON.stringify(evidence).length>42000)return null;
     return {evidence,ref:"github://"+config.repository+"@"+src.commit_sha+"/"+child.target_path+"/manifest.json"};
   }catch{return null;}
 }
 if(stepId!=="completeness")return null;
 const pack160=rows?.find(x=>x.step_id==="operational_evidence_pack_check"&&x.status==="STEP_CLEAN_PASS")?.evidence_payload;
 if(!pack160)return null;
 const inventory=new Map<string,string>();
 for(const entry of design.files){
   if(!phase4Object(entry)||typeof entry.path!=="string"||!entry.path||
     entry.path.split("/").some((p:string)=>!p||p==="."||p===".."||p.toLowerCase()===".git")||
     inventory.has(entry.path)||!SHA40_RE.test(String(entry.blob_sha??"")))return null;
   inventory.set(entry.path,String(entry.blob_sha));
 }
 const tree=String(src.candidate_tree);
 const stored=pack160.snapshot_core;
 const context=pack160.snapshot_source;
 const hasNewSnapshot=phase4Object(stored)&&phase4Object(context)&&
   context.schema_version==="LF_CREATOR_STEP_SOURCE_V1"&&context.step_id==="operational_evidence_pack_check"&&
   context.execution_id===child.execution_id&&context.repository===src.repository&&
   context.target_path===src.target_path&&context.candidate_tree===tree&&context.commit_sha===src.commit_sha&&
   context.mode==="FROZEN_INVENTORY_AND_CORE";
 // New executions consume only the Step160 sealed core. An old clean receipt
 // that predates this policy may recover its exact Git source once, never
 // silently fall back if a new receipt is inconsistent or incomplete.
 if(!hasNewSnapshot){
   if(stored!==undefined||context!==undefined)return null;
   const commit=await githubGet(fetchFn,"/repos/"+config.repository+"/git/commits/"+src.commit_sha);
   const root=(commit.data as any)?.tree?.sha;
   if(!commit.ok||!SHA40_RE.test(String(root??"")))return null;
   let found=root;
   for(const segment of child.target_path.split("/")){
     const result=await githubGet(fetchFn,"/repos/"+config.repository+"/git/trees/"+found);
     const d=result.data as any;
     const entry=Array.isArray(d?.tree)?d.tree.find((x:any)=>x.path===segment&&x.type==="tree"):null;
     if(!result.ok||d?.truncated!==false||!entry||!SHA40_RE.test(String(entry.sha)))return null;
     found=entry.sha;
   }
   if(found!==tree)return null;
   const listing=await githubGet(fetchFn,"/repos/"+config.repository+"/git/trees/"+tree+"?recursive=1");
   const data=listing.data as any;
   if(!listing.ok||data?.truncated!==false||!Array.isArray(data.tree))return null;
   const actual=new Set<string>();
   for(const entry of data.tree){
     if(entry.type==="tree")continue;
     if(entry.type!=="blob"||!["100644","100755"].includes(entry.mode)||typeof entry.path!=="string"||
       actual.has(entry.path)||inventory.get(entry.path)!==entry.sha||!Number.isInteger(entry.size)||entry.size<1)return null;
     actual.add(entry.path);
   }
   if(actual.size!==inventory.size)return null;
 }
 const read=async(path:string)=>{
   const sha=inventory.get(path);if(!sha)return null;
   try{
     let raw:Uint8Array<ArrayBuffer>;
     if(hasNewSnapshot){
       if(typeof stored[path]!=="string")return null;
       raw=new TextEncoder().encode(stored[path] as string);
     }else{
       const got=await githubGet(fetchFn,"/repos/"+config.repository+"/git/blobs/"+sha);
       const d=got.data as any;
       if(!got.ok||d?.sha!==sha||d?.encoding!=="base64"||typeof d.content!=="string")return null;
       raw=Uint8Array.from(atob(d.content.replace(/\s/g,"")),c=>c.charCodeAt(0));
     }
     const prefix=new TextEncoder().encode("blob "+raw.length+"\0");
     const full=new Uint8Array(prefix.length+raw.length);full.set(prefix);full.set(raw,prefix.length);
     const hex=(b:ArrayBuffer)=>Array.from(new Uint8Array(b)).map(x=>x.toString(16).padStart(2,"0")).join("");
     if(hex(await crypto.subtle.digest("SHA-1",full))!==sha)return null;
     const content=new TextDecoder("utf-8",{fatal:true}).decode(raw);
     return {value:JSON.parse(content),content,sha256:hex(await crypto.subtle.digest("SHA-256",raw))};
   }catch{return null;}
 };
 const manifest=await read("manifest.json"),schema=await read("schemas/output.schema.json");
 const m:any=manifest?.value,s:any=schema?.value;
 const core=["SKILL.md","README.md","contracts/main_contract.md","schemas/output.schema.json","judges/score_rubric.md",
   "judges/mini_judge.md","evals/eval_matrix.json","handoffs/to_quality_pack.handoff.json","examples/good_output.json","examples/bad_output.json","manifest.json"];
 if(!phase4Object(m)||!phase4Object(s)||!creatorRequiredFilesComplete(m.required_files,inventory)||
    core.some(p=>!(m.required_files as string[]).includes(p))||m.operation!=="CREACION_PERFIL_LF"||
    m.document_status!=="CANDIDATO"||m.operational_status!=="READ_ONLY"||m.runtime!=="NO_HABILITADO"||m.automatic_impact!=="BLOQUEADO"||
    typeof m.profile_pack_id!=="string"||!m.profile_pack_id.trim()||
    s.type!=="object"||s.additionalProperties!==false||!Array.isArray(s.required)||!s.required.length||
    !phase4Object(s.properties)||s.required.some((p:unknown)=>typeof p!=="string"||!Object.prototype.hasOwnProperty.call(s.properties,p)))return null;
 const common={candidate_tree:tree,commit_sha:src.commit_sha,inventory_sha256: Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",
   new TextEncoder().encode(JSON.stringify([...inventory.entries()].sort((a,b)=>a[0].localeCompare(b[0]))))))).map(x=>x.toString(16).padStart(2,"0")).join(""),
   manifest_blob_sha:inventory.get("manifest.json"),profile_pack_id:m.profile_pack_id,manifest_content:manifest!.content};
 if(stepId!=="completeness")return null;
 const evidence={output_completeness:{...common,required_files:m.required_files.length,present_files:inventory.size,
   required_files_complete:true,required_output_fields:s.required,schema_content:schema!.content},blocking_codes:[]};
 if(JSON.stringify(evidence).length>42000)return null;
 return {evidence,ref:"github://"+config.repository+"@"+src.commit_sha+"/"+child.target_path+"/manifest.json"};
}

// Reuse only the exact observed case receipts already accepted by step 200.
// This does not attest an independent sandbox, or execute a fresh case.
async function creatorPhase4Sandbox(child:Execution,config:Config,fetchFn:Fetcher):Promise<{evidence:Payload;ref:string}|null>{
 const rows=await creatorReadRows(config,fetchFn,child.execution_id,"step_id,status,evidence_payload",["canonical_design","evals_depth_validation"]);
 const design=rows?.find(x=>x.step_id==="canonical_design"&&x.status==="STEP_CLEAN_PASS")?.evidence_payload?.design_complete;
 const prior=rows?.find(x=>x.step_id==="evals_depth_validation"&&x.status==="STEP_CLEAN_PASS")?.evidence_payload?.evals_are_executable_with_expected_result;
 const src=design?.candidate_source_ref;
 if(!src||src.repository!==config.repository||src.target_path!==child.target_path||
    src.candidate_tree!==design.candidate_tree||prior?.candidate_revision!==src.candidate_tree||
    !SHA40_RE.test(String(src.candidate_tree??""))||!SHA40_RE.test(String(src.commit_sha??""))||
    !Array.isArray(prior?.case_results)||!prior.case_results.length||
    new Set(prior.case_results.map((r:any)=>r.id)).size!==prior.case_results.length||
    prior.case_results.some((r:any)=>!phase4Object(r)||typeof r.id!=="string"||!r.id||
      typeof r.run_ref!=="string"||!r.run_ref||!PHASE4_SHA.test(String(r.raw_sha256??""))||
      typeof r.expected_status!=="string"||r.observed_status!==r.expected_status||!phase4Object(r.raw_output)))return null;
 const evidence={sandbox_result:{candidate_tree:src.candidate_tree,commit_sha:src.commit_sha,
    execution_mode:"REUSE_STEP200_OBSERVED_CASES",evidence_ceiling:"NATIVE_SAME_CONTEXT_NOT_INDEPENDENT",
    case_refs:prior.case_results.map((r:any)=>({id:r.id,run_ref:r.run_ref,raw_sha256:r.raw_sha256}))},blocking_codes:[]};
 if(JSON.stringify(evidence).length>42000)return null;
 return {evidence,ref:"github://"+config.repository+"@"+src.commit_sha+"/"+child.target_path+"/evals/eval_matrix.json"};
}

async function creatorPhase4Scope(child:Execution,config:Config,fetchFn:Fetcher):Promise<{evidence:Payload;ref:string}|null>{
 const rows=await creatorReadRows(config,fetchFn,child.execution_id,"step_id,status,evidence_payload",["canonical_design","destination_validate","github_write","github_readback"]);
 const design=rows?.find(x=>x.step_id==="canonical_design"&&x.status==="STEP_CLEAN_PASS")?.evidence_payload?.design_complete;
 const destination=rows?.find(x=>x.step_id==="destination_validate"&&x.status==="STEP_CLEAN_PASS")?.evidence_payload;
 const src=design?.candidate_source_ref;
 if(!src||src.repository!==config.repository||src.target_path!==child.target_path||
    destination?.package_root!==child.target_path||src.candidate_tree!==design.candidate_tree||
    !SHA40_RE.test(String(src.candidate_tree??""))||!SHA40_RE.test(String(src.commit_sha??""))||
    child.manifest?.runtime_enabled!==false||child.manifest?.production_authorized!==false||
    child.manifest?.promotion_authorized!==false||
    rows?.some(x=>["github_write","github_readback"].includes(x.step_id)&&x.status==="STEP_CLEAN_PASS"))return null;
 return {evidence:{no_partial_scope_bypass_or_blocked_scope_bypass_attempt:{
    candidate_tree:src.candidate_tree,commit_sha:src.commit_sha,scope:"PROFILE_PACK_ONLY",target_path:child.target_path},
    blocking_codes:[]},ref:"github://"+config.repository+"@"+src.commit_sha+"/"+child.target_path+"/manifest.json"};
}

async function recordSkillChildSteps(
 parent:Execution|null,body:Payload,config:Config,fetchFn:Fetcher,identity?:CallerIdentity,
):Promise<Response>{
 if(!identity)return blocked("SKILL_CHILD_STEP_OIDC_IDENTITY_REQUIRED",403);
 const directCreator=parent===null;
 const checkpointOnly=directCreator&&Object.prototype.hasOwnProperty.call(body,"phase4_checkpoint");
 const readbackOnly=Object.prototype.hasOwnProperty.call(body,"component_readback");
 // Adaptive Harness context on demand: same native lane, read-only, no steps.
 const contextOnly=Object.prototype.hasOwnProperty.call(body,"context_read");
 if((readbackOnly||contextOnly)&&!directCreator)return blocked("CREATOR_CONTINUITY_INPUT_INVALID",400);
 const childId=directCreator?body.execution_id:body.child_execution_id;
 const steps=checkpointOnly||readbackOnly||contextOnly?[]:body.steps;
 const field=readbackOnly?"component_readback":contextOnly?"context_read":checkpointOnly?"phase4_checkpoint":"steps";
 if(directCreator&&!phase4Keys(body,["action","execution_id",field])&&!phase4Keys(body,["execution_id",field]))
   return blocked("CREATOR_CONTINUITY_INPUT_INVALID",400);
 if(typeof childId!=="string" || !(directCreator?/^EXEC-[A-Za-z0-9_-]{10,123}$/:/^EXEC-SKILL-[A-Za-z0-9]{12,40}$/).test(childId) ||
    !Array.isArray(steps)||(!checkpointOnly&&!readbackOnly&&!contextOnly&&steps.length===0)||steps.length>7||JSON.stringify(steps).length>52000){
   return blocked("SKILL_CHILD_STEP_BATCH_INPUT_INVALID",400);
 }
 const readback=readbackOnly?prepareCreatorReadback(body.component_readback,childId,identity):null;
 if(readback?.error)return respond(readback.error.body,readback.error.status);
 const contextRequest=contextOnly?parseContextRead((body.context_read??{}) as Payload):null;
 if(contextRequest&&!contextRequest.ok)return blocked(contextRequest.code,400);
 const positions:number[]=[];
 for(const item of steps){
   if(!item||typeof item!=="object"||Array.isArray(item))
     return blocked("SKILL_CHILD_STEP_ITEM_INVALID",400);
   const step=item as Payload;
   if(Object.keys(step).sort().join(",")!=="evidence_payload,evidence_ref,step_id" ||
     typeof step.step_id!=="string" ||
     !(/^[a-z][a-z0-9_]{0,95}$/.test(step.step_id)) || step.step_id==="init_execution" ||
     typeof step.evidence_ref!=="string"||step.evidence_ref.length<1||step.evidence_ref.length>1500||
     !step.evidence_payload||typeof step.evidence_payload!=="object"||
     Array.isArray(step.evidence_payload)||JSON.stringify(step.evidence_payload).length>44000)
     return blocked("SKILL_CHILD_STEP_ITEM_INVALID",400);
   const p=step.evidence_payload as Payload;
   if(["server_assertions","server_hard_fails","trust_validation","derived_result",
        "derived_by_judge","step_result","mini_judge_result"].some(
         k=>Object.prototype.hasOwnProperty.call(p,k)))
     return blocked("SKILL_CHILD_STEP_ASSERTION_INJECTION",400);
 }
 if(new Set(steps.map(item=>(item as Payload).step_id)).size!==steps.length)
   return blocked("SKILL_CHILD_STEP_BATCH_ORDER_INVALID",400);

 const endpoint=config.supabaseUrl+"/rest/v1/lf_operation_execution?execution_id=eq."+
   encodeURIComponent(childId)+
   "&select=execution_id,status,operation_code,target_type,target_code,target_repo,target_path,created_by_execution_id,manifest";
 let res:Response;
 try{
   res=await fetchFn(endpoint,{method:"GET",
     headers:{apikey:config.serviceRoleKey,authorization:"Bearer "+config.serviceRoleKey},
     signal:AbortSignal.timeout(15000)});
 }catch{return blocked("SKILL_CHILD_STEP_EXECUTION_READ_FAILED",502);}
 if(!res.ok)return blocked("SKILL_CHILD_STEP_EXECUTION_READ_FAILED",502);
 const rows=await parseResponse(res);
 if(!Array.isArray(rows)||rows.length!==1||!rows[0]||typeof rows[0]!=="object")
   return blocked("SKILL_CHILD_STEP_EXECUTION_UNRESOLVED",404);
 const child=rows[0] as Execution & {created_by_execution_id?:string};
 const handoff=child.manifest?.profile_handoff as Payload|undefined;
 const creating=child.operation_code==="CREACION_SKILL_LF"||directCreator;
 let generic:Payload|null=null;
 let successorLifecycle:Payload|null=null;
 let qualifiedNativeSuccessor=false;
 let exactSource:Payload|null=null;
 const ph=parent?.manifest?.router_profile_handoff as Payload|undefined;
 const absence=child.manifest?.github_target_absence as Payload|undefined;
 const updateAuthority=child.operation_code==="ACTUALIZACION_SKILL_LF"&&
   ((child.target_code==="ACT-0045"&&SKILL_UPDATE_TARGET_PATH_RE.test(child.target_path)) ||
    (child.target_code==="ACT-0043"&&child.target_path==="skills/skill_creator/SKILL.md") ||
    (child.target_code==="LF_JUDGE_UPDATER"&&child.target_path==="skills/lf_judge_updater/SKILL.md"))&&
   child.manifest?.router_governed_caller_code==="CALLER-GHA-NATIVE-SKILL-UPDATE-V1";
 const createAuthority=creating&&/^[A-Z][A-Z0-9_-]{3,159}$/.test(child.target_code)&&
   /^skills\/[a-z0-9][a-z0-9_-]*$/.test(child.target_path)&&
   child.manifest?.router_governed_caller_code==="CALLER-GHA-NATIVE-SKILL-CREATE-V1"&&
   parent?.target_code==="PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF"&&
   ph?.channel==="PROGRAMACION"&&["LF","SALY"].includes(String(ph?.business))&&
   parent?.manifest?.promotion_allowed===false&&
   absence?.target_code===child.target_code&&absence?.root_path===child.target_path&&
   absence?.target_absent===true&&absence?.tree_truncated===false&&
   SHA40_RE.test(String(absence?.main_sha??""))&&absence?.main_sha===child.manifest?.initial_main_revision&&
   SHA40_RE.test(String(absence?.root_tree_sha??""))&&SHA40_RE.test(String(absence?.skills_tree_sha??""))&&
   identity.method==="GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1"&&
   identity.repository===config.repository&&
   identity.workflow_ref===config.repository+"/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main"&&
   /^[1-9][0-9]{4,19}$/.test(identity.run_id)&&SHA40_RE.test(identity.workflow_sha);
 if(directCreator){
   if(child.execution_id!==childId)return blocked("CREATOR_CONTINUITY_EXECUTION_INVALID",403);
   const grant=child.manifest?.creator_continuity_binding as Payload|undefined;
   if(grant&&readback?.modularContext)return blocked("READBACK_SCOPE_REQUIRED",403);
   if(!grant){
     const ineligible=genericCreatorEligible(child,identity,config.repository);
     if(ineligible)return respond({outcome:"BLOCKED",code:"CREATOR_CONTINUITY_BINDING_REQUIRED",generic_route_code:ineligible},403);
     const call=async(name:string,args:Payload)=>{const r=await rpc(config,fetchFn,name,args);if(r.error)throw new Error("RPC_"+name);return r.result;};
     if(readback?.modularContext){
       const result=await readProfileComponents(readback,childId,identity,call,()=>null,1);
       const consumed=result.status===200?consumeComponentReadback((result.body as Payload).component_readback,childId):null;
       return respond({...(consumed?{...result.body,harness_consumption:consumed}:result.body),
         lifecycle:{route:"GENERIC_LIFECYCLE_V1",admitted_now:false}},result.status);
     }
     let admitted;
     try{admitted=await genericCreatorAdmit(call,childId);}catch{return blocked("LIFECYCLE_GENERIC_ADMISSION_UNAVAILABLE",502);}
     if(!admitted.ok)return respond({outcome:"BLOCKED",code:admitted.code,lifecycle:admitted.detail,execution_id:childId,write_executed:false},409);
     generic={route:"GENERIC_LIFECYCLE_V1",continuity:admitted.continuity,admitted_now:admitted.admission!==null};
     if(readback){
       const result=await readProfileComponents(readback,childId,identity,call,()=>null);
       const consumed=result.status===200?consumeComponentReadback((result.body as Payload).component_readback,childId):null;
       return respond({...(consumed?{...result.body,harness_consumption:consumed}:result.body),lifecycle:generic},result.status);
     }
     if(contextRequest?.ok){
       const read=await readContext(call,childId,contextRequest.req).catch(()=>({status:"BLOCKED",code:"CONTEXT_READ_UNAVAILABLE"}));
       return respond({outcome:read.status==="OK"?"CREATOR_CONTEXT_READ_READY":"BLOCKED",...(read.status==="OK"?{}:{code:read.code}),
         execution_id:childId,context_read:read,write_executed:false,additional_model_calls:0,lifecycle:generic},read.status==="OK"?200:409);
     }
   }else{
   const actor=await readCreatorBindingActor(config,fetchFn,grant.bound_by_execution_id,grant.source_kind);
   if(readback){
     const result=await readProfileComponents(readback,childId,identity,
       async (name:string,args:Payload)=>(await rpc(config,fetchFn,name,args)).result,
       (revision:unknown,qualified:unknown)=>creatorContinuityBlockCode(
         child,grant,actor,identity,config.repository,revision,qualified));
     // Adaptive Harness client: consumes the LF readback as it arrives (identities, revisions, effective judge,
     // dependencies, UNDETERMINED, checkpoint without payload) for planning; nothing is recomputed or written.
     const consumed=result.status===200?consumeComponentReadback((result.body as Payload).component_readback,childId):null;
     return respond(consumed?{...result.body,harness_consumption:consumed}:result.body,result.status);
   }
   // Resolve the server-owned immutable revision of this execution, never the live catalog.
   const revision=await creatorScalar(config,fetchFn,"lf_creator_pinned_revision_read_v1",{p_execution_id:child.execution_id});
   const qualified=typeof revision==="string"?await creatorScalar(config,fetchFn,"lf_profile_continuity_qualification_read_v1",
      {p_execution_id:child.execution_id,p_revision_sha256:revision}):null;
   if(typeof revision!=="string"||typeof qualified!=="boolean")
     return blocked("CREATOR_CONTINUITY_QUALIFICATION_READ_FAILED",502);
   const failure=creatorContinuityBlockCode(child,grant,actor,identity,config.repository,revision,qualified);
   // A stale pinned revision is recovered by the existing successor route; nothing is transferred to it.
   if(failure==="CREATOR_CONTINUITY_QUALIFICATION_STALE")
     return respond({outcome:"BLOCKED",code:failure,recovery:staleRevisionRecovery(child)},403);
   if(failure)return blocked(failure,403);
   qualifiedNativeSuccessor=grant.source_kind==="GOVERNED_SUCCESSOR_SKILL"&&
     genericCreatorEligible(child,identity,config.repository)===null;
   if(contextRequest?.ok){
     // Same continuity proof as a step write, then a read of earlier clean builds of this execution (logged by LF).
     const read=await readContext(async(name:string,args:Payload)=>{const r=await rpc(config,fetchFn,name,args);
       if(r.error)throw new Error("RPC_"+name);return r.result;},childId,contextRequest.req).catch(()=>({status:"BLOCKED",code:"CONTEXT_READ_UNAVAILABLE"}));
     return respond({outcome:read.status==="OK"?"CREATOR_CONTEXT_READ_READY":"BLOCKED",...(read.status==="OK"?{}:{code:read.code}),
       execution_id:childId,context_read:read,write_executed:false,additional_model_calls:0},read.status==="OK"?200:409);
   }
   }
 }else if(child.execution_id!==childId||child.target_type!=="SKILL"||
   child.status!=="IN_PROGRESS"||child.target_repo!==config.repository||
   child.target_path.includes("..")||child.target_path.includes("//")||
   child.created_by_execution_id!==parent!.execution_id||
   handoff?.source_execution_id!==parent!.execution_id||!(updateAuthority||createAuthority))
   return blocked("SKILL_CHILD_STEP_PARENT_CHILD_AUTHORITY_MISMATCH",403);
 const actorExecutionId=directCreator?child.execution_id:parent!.execution_id;
 let ordered:readonly string[]=[...SKILL_UPDATE_PREWRITE_STEPS,...SKILL_UPDATE_POSTWRITE_STEPS];
 let contracts:Payload[]=[];
 let boundary:number=SKILL_UPDATE_PREWRITE_STEPS.length;
 if(creating){
   // The server resolves the current operation-owned step contract. No client
   // operation hint, step list or verdict is authoritative.
   const url=config.supabaseUrl+"/rest/v1/lf_operation_step_contracts?operation_code=eq."+encodeURIComponent(child.operation_code)+"&status=eq.ACTIVE&select=step_id,step_order,execution_order,required_evidence_keys"+(directCreator?",pass_condition":"")+"&order=execution_order.asc,step_order.asc";
   let rows:unknown;
   try{
     const r=await fetchFn(url,{method:"GET",headers:{apikey:config.serviceRoleKey,authorization:"Bearer "+config.serviceRoleKey},signal:AbortSignal.timeout(15000)});
     rows=await parseResponse(r);
     if(!r.ok||!Array.isArray(rows)||!rows.length)return blocked("SKILL_CREATE_STEP_CONTRACT_UNRESOLVED",502);
   }catch{return blocked("SKILL_CREATE_STEP_CONTRACT_UNRESOLVED",502);}
   const plan=resolveCreationStepContract(rows);
   if(!plan)return blocked("SKILL_CREATE_STEP_CONTRACT_INVALID");
   ({contracts,ordered,boundary}=plan);
 }
 if(checkpointOnly)return creatorPhase4Checkpoint(child,body.phase4_checkpoint,ordered,config,fetchFn,identity,generic!==null);
 for(const item of steps){
   const pos=ordered.indexOf(String((item as Payload).step_id));
   if(pos<0)return blocked("SKILL_CHILD_STEP_ITEM_INVALID",400);
   positions.push(pos);
 }
 if(positions.some((v,i)=>i>0&&v<=positions[i-1])||
    (positions[0]<boundary&&positions[positions.length-1]>=boundary)||
    (creating&&steps.some((item,i)=>(item as Payload).step_id==="close"&&i!==steps.length-1)))
   return blocked("SKILL_CHILD_STEP_BATCH_ORDER_INVALID",400);
   // Adopt the qualified native successor's earlier pin, not its effect authority.
   // Keep the historical grant and the shadow behavior unchanged.
   if(qualifiedNativeSuccessor){
     const call=async(name:string,args:Payload)=>{const r=await rpc(config,fetchFn,name,args);if(r.error)throw new Error("RPC_"+name);return r.result;};
     try{
       const admitted=await genericCreatorAdmit(call,childId);
       successorLifecycle=admitted.ok?{route:"GOVERNED_SUCCESSOR_SHADOW_LIFECYCLE_V1",continuity:admitted.continuity,
         admitted_now:admitted.admission!==null,effect_authority:false}:
         {route:"GOVERNED_SUCCESSOR_SHADOW_LIFECYCLE_V1",warning:admitted.code,
          action:"RECONCILE_CURRENT_LIFECYCLE_ADMISSION",effect_authority:false};
     }catch{successorLifecycle={route:"GOVERNED_SUCCESSOR_SHADOW_LIFECYCLE_V1",warning:"LIFECYCLE_GENERIC_ADMISSION_UNAVAILABLE",
         action:"RECONSULT_EXISTING_LIFECYCLE_ADMISSION",effect_authority:false};}
   }
 // This continuity binding authorizes evidence before the write gate only.
 // The generic route checks every transition (including the write gate) against its own pins and the Núcleo.
 if(directCreator&&!generic&&positions.some(pos=>pos>=boundary-1)){
   if(!successorLifecycle)return blocked("CREATOR_CONTINUITY_WRITE_GATE_SEPARATE_AUTHORITY_REQUIRED",403);
   if(!successorLifecycle.warning&&child.manifest?.creator_source_publication_authority){
     exactSource=await readCreatorExactSourceSubject(child,config,fetchFn,positions[0]===boundary-1);
   }
   if(!exactSource){
   const requested=String((steps[positions.findIndex(pos=>pos>=boundary-1)] as Payload).step_id);
   let transition:Payload|null=null;
   if(!successorLifecycle.warning){
     const checked=await rpc(config,fetchFn,"lf_execution_step_transition_check_v1",{
       p_execution_id:childId,p_step_id:requested,p_event:"PRODUCE",p_facts:{}}).catch(()=>null);
     if(checked&&!checked.error&&checked.result?.execution_id===childId&&checked.result?.step_id===requested)
       transition=checked.result;
   }
   // ALLOW is not a separate permission to write.
   return respond({outcome:"BLOCKED",code:"CREATOR_CONTINUITY_WRITE_GATE_SEPARATE_AUTHORITY_REQUIRED",
     action:"RESOLVE_AND_VERIFY_COMPETENT_EFFECT_WRITER",execution_id:childId,failed_step:requested,
     steps_recorded:0,write_executed:false,effect_authority:false,authority_granted:false,
     lifecycle:successorLifecycle,transition,legacy_scope:"PREWRITE_EVIDENCE_ONLY"},403);
   }
 }
 if(!creating&&positions[0]>=boundary)
   return recordSkillPostWriteSteps(parent!,child,steps as Payload[],config,fetchFn);
 const proof=creating?null:await trustedSkillContext(config,fetchFn,"SKILL_UPDATE_APPLY",
   child.target_code,child.target_path,identity,
   Array.isArray(child.manifest?.update_file_set)?child.manifest.update_file_set.map((x:Payload)=>x.path):undefined);
 if(!creating&&(proof?.error||!proof?.context))
   return proof?.error??blocked("SKILL_CHILD_STEP_CONTEXT_UNRESOLVED",409);
 const cleanStatus=creating?"STEP_CLEAN_PASS":"STEP_PASS_WITH_EVIDENCE";
 const insideRoot=(path:unknown):path is string=>typeof path==="string"&&
   path.startsWith(child.target_path+"/")&&!path.includes("..")&&!path.includes("//")&&
   path.split("/").slice(2).every(part=>/^[A-Za-z0-9_.-]+$/.test(part));
 let creationClosed=false;
 let completed=0;
 const receipts:Payload[]=[];
 const specializedJudgments:Payload[]=[];
 const transitions:Payload[]=[];
 // Adaptive Harness durable execution: one existing execution lease per Creator batch; every step goes through the
 // leased recorder (single writer, no-progress stop) and the lease is always released or expires.
 const harnessRpc=async(name:string,args:Payload)=>{const r=await rpc(config,fetchFn,name,args);if(r.error)throw new Error("RPC_"+name);return r.result;};
 let lease:CreatorLease|null=null;
 if(directCreator){
   const got=await acquireCreatorLease(harnessRpc,childId,creatorLeaseOwner("native-continuation",identity.run_id));
   if(!got.ok)return respond({outcome:"BLOCKED",code:got.code,lease_holder:got.holder,execution_id:actorExecutionId,
     child_execution_id:childId,steps_recorded:0,write_executed:false},409);
   lease=got.lease;
 }
 try{
 for(const item of steps){
   const step=item as Payload;
   let recorded:{result?:Payload;error?:Response};
   let submittedEvidenceRef:unknown=step.evidence_ref;
   if(generic){
     const check=await harnessRpc("lf_execution_step_transition_check_v1",{p_execution_id:childId,p_step_id:step.step_id,p_event:"PRODUCE",p_facts:{}}).catch(()=>null);
     // Unknown/malformed decisions are not permission to proceed. Surface the
     // Harness cursor, not a worker-inferred next step, on a refused transition.
     if(!check||!["ALLOW","ALLOW_NORMATIVE_NODE_UNDECLARED","ALLOW_WITH_UNDETERMINED"].includes(String(check.decision))){
       const refused=check?.decision==="BLOCK";
       const next=typeof check?.required_next_step==="string"&&check.required_next_step.trim()&&
         typeof check.required_next_step_contract_sha256==="string"&&/^[0-9a-f]{64}$/.test(check.required_next_step_contract_sha256)
         ?check.required_next_step:null;
       return respond({outcome:"BLOCKED",code:refused?"LIFECYCLE_TRANSITION_BLOCKED":"LIFECYCLE_TRANSITION_UNAVAILABLE",transition:check,
         execution_id:actorExecutionId,child_execution_id:childId,failed_step:step.step_id,steps_recorded:completed,write_executed:false,
         next_step:refused?next:null,next_step_contract_sha256:refused&&next?check?.required_next_step_contract_sha256:null,
         cursor_source:refused&&next?"HARNESS_TRANSITION_CHECK":null,effect_authority:false},409);
     }
     const guidance=check.authorization_guidance as Payload|undefined;
     // Transport the canonical advisory only when bound to this checked step.
     // Missing advice is not a new gate; no advisory grants effect authority.
     const qualifiedGuidance=guidance?.schema_version==="LF_HARNESS_PROGRESSIVE_AUTHORITY_GUIDANCE_V1"
       &&guidance.step_id===step.step_id&&guidance.effect_authority===false
       &&guidance.authority_granted===false&&guidance.new_block===false
       &&typeof guidance.next_action==="string"&&guidance.next_action.length>0
       ?guidance:undefined;
     transitions.push({step_id:step.step_id,stage:check.stage,decision:check.decision,receipt_sha256:check.receipt_sha256,
       undetermined:(check.normative as Payload|undefined)?.undetermined_count??0,
       ...(qualifiedGuidance?{authorization_guidance:qualifiedGuidance}:{})});
   }
   if(creating){
     let evidence={...(step.evidence_payload as Payload)};
     let verifiedRef=step.evidence_ref;
     if(directCreator&&["completeness","manifest","sandbox","partial_scope_guard"].includes(String(step.step_id))){
       const actual=step.step_id==="partial_scope_guard"?await creatorPhase4Scope(child,config,fetchFn):
         step.step_id==="sandbox"?await creatorPhase4Sandbox(child,config,fetchFn):
         await creatorPhase4Deterministic(child,String(step.step_id),config,fetchFn);
       if(!actual)return blocked("CREATOR_PHASE4_DETERMINISTIC_SOURCE_NOT_VERIFIED");
       evidence=actual.evidence;
       verifiedRef=actual.ref;
     }
     const contract=contracts.find(r=>r.step_id===step.step_id)!;
     // Required legacy input field, not a verdict: the canonical factory
     // judge derives and replaces this marker. Client verdicts stay forbidden.
     if((contract.required_evidence_keys as unknown[]).includes("step_result"))
       evidence.step_result="PENDING_SERVER_JUDGE";
     // Adaptive Harness pilot, same module and database authority as run-creacion-perfil-lf: the database decides
     // whether a candidate exists and re-verifies the claim before the write; a failed lookup never blocks the step.
     // A reuse submission carries only the claim, this execution's judge evidence and optional telemetry; the build
     // is re-read from the current candidate, and the recorder's judge runs exactly as for a fresh build.
     if(directCreator){
       const t0=Date.now();
       const look=await rpc(config,fetchFn,"lf_harness_reuse_candidate_v1",{p_execution_id:childId,p_step_id:step.step_id});
       const candidate=look.error?null:look.result;
       let reused=false;
       if(Object.prototype.hasOwnProperty.call(evidence,"harness_reuse_claim")){
         const {harness_reuse_claim:claim,harness_telemetry:telemetry,...judge}=evidence;
         const built=buildReuseEvidence(candidate,claim,judge);
         if(!built.ok)return respond({outcome:"BLOCKED",code:built.code,execution_id:actorExecutionId,
           child_execution_id:childId,failed_step:step.step_id,steps_recorded:completed,write_executed:false},409);
         evidence=telemetry===undefined?built.evidence:{...built.evidence,harness_telemetry:telemetry};
         reused=true;
       }
       if(publicReuseView(candidate).in_pilot_scope===true)
         evidence=withTransportTelemetry(evidence,undefined,{request_body_bytes:new TextEncoder().encode(JSON.stringify(step)).length,
           edge_ms:Date.now()-t0,edge_reads:1,reused}); // candidate lookup (the batch's execution and contract reads are shared)
     }
     if(step.step_id==="pre_write_execution_binding_gate"){
       if(!Array.isArray(evidence.write_plan)||!evidence.write_plan.length||
         evidence.write_plan.some(x=>!x||typeof x!=="object"||!insideRoot((x as Payload).path)))
         return blocked("SKILL_CREATE_STEP_WRITE_PLAN_SCOPE_INVALID",400);
       if(exactSource){
         if(!creatorExactSourceFiles(evidence.write_plan,exactSource.write_plan,"blob_sha")||
            evidence.write_plan_hash!==exactSource.write_plan_sha256||evidence.candidate_hash!==(exactSource.candidate as Payload).tree)
           return blocked("CREATOR_SOURCE_AUTHORITY_FROZEN_PLAN_MISMATCH");
         const current=await trustedSuccessorContext(config,fetchFn,{
           predecessor_execution_id:(child.manifest?.creator_continuity_binding as Payload|undefined)?.predecessor_execution_id,
           candidate:exactSource.candidate,reason:"Revalidate exact authorized source publication before write"},identity);
         if(current.error||!current.context)return current.error??blocked("CREATOR_SOURCE_AUTHORITY_BASELINE_UNVERIFIED");
         if((current.context.main_proof as Payload)?.profile_tree_sha!==exactSource.baseline_tree)
           return blocked("CREATOR_SOURCE_AUTHORITY_BASELINE_DRIFT");
         evidence={...evidence,creator_source_authority_sha256:(child.manifest?.creator_source_publication_authority as Payload)?.subject_sha256};
       }else{
         const current=await trustedCreationContext(config,fetchFn,child.target_code,child.target_path,identity,generic?"PROFILE":"SKILL");
         if(current.error||!current.context)return current.error??blocked("SKILL_CHILD_STEP_CONTEXT_UNRESOLVED");
       }
     }
     if(step.step_id==="github_write"||step.step_id==="github_readback"){
       if(exactSource&&!await creatorSourceTrainReadback(child,exactSource,evidence,config,fetchFn,String(step.step_id)))
         return blocked("CREATOR_SOURCE_TRAIN_READBACK_UNVERIFIED");
       const items=step.step_id==="github_write"?evidence.written_files:evidence.readback_files;
       if(evidence.repo!==config.repository||!SHA40_RE.test(String(evidence.commit_sha??""))||
         !Array.isArray(items)||!items.length||items.length>100)
         return blocked("SKILL_CREATE_STEP_GITHUB_RECEIPT_INVALID");
       // Exact source write is already attested by the complete merged tree; the
       // separate readback step checks each file. Avoid two identical inventories.
       for(const row of exactSource&&step.step_id==="github_write"?[]:items){
         if(!row||typeof row!=="object")return blocked("SKILL_CREATE_STEP_GITHUB_RECEIPT_INVALID");
         const file=row as Payload;
         if(!insideRoot(file.path)||!SHA40_RE.test(String(file.file_sha??"")))
           return blocked("SKILL_CREATE_STEP_GITHUB_RECEIPT_INVALID");
         const path=(file.path as string).split("/").map(encodeURIComponent).join("/");
         const verified=await githubGet(fetchFn,"/repos/"+config.repository+"/contents/"+path+"?ref="+evidence.commit_sha);
         const doc=verified.data as Payload|null;
         if(!verified.ok||doc?.type!=="file"||doc.sha!==file.file_sha)
           return blocked("SKILL_CREATE_STEP_GITHUB_READBACK_MISMATCH");
       }
     }
     submittedEvidenceRef=verifiedRef;
     recorded=directCreator?await rpc(config,fetchFn,LEASED_RECORDER_RPC,
       leasedRecorderArgs(childId,step.step_id as string,verifiedRef as string,evidence,actorExecutionId,lease!)):
       await rpc(config,fetchFn,"lf_record_creacion_skill_step_v1",{
       p_execution_id:childId,p_step_id:step.step_id,p_evidence_ref:verifiedRef,
       p_evidence_payload:evidence,p_actor_execution_id:actorExecutionId,
     });
   }else{
     recorded=await rpc(config,fetchFn,"lf_skill_update_child_step_v1",{
       p_parent:actorExecutionId,p_child:childId,p_step:step.step_id,
       p_evidence_ref:step.evidence_ref,p_evidence:step.evidence_payload,
       p_server_context:proof!.context,
     });
   }
   if(recorded.error){
     const refusal=await recorded.error.json();
     return respond({outcome:"BLOCKED",code:refusal.code,execution_id:actorExecutionId,
       child_execution_id:childId,failed_step:step.step_id,steps_recorded:completed},recorded.error.status);
   }
   const result=recorded.result;
   // Adaptive Harness typed validation: decided by the leased admission against the contract fixed for the execution;
   // a malformed submission returns to the worker with typed errors and nothing is recorded.
   const typed=directCreator?typedRefusal(result):null;
   if(typed)return respond({...typedRejection(String(step.step_id),typed.errors,typed.contractSource),execution_id:actorExecutionId,
     child_execution_id:childId,operation_code:child.operation_code,steps_recorded:completed,child_completed:false,no_file_write:true},422);
   if(result?.outcome!=="STEP_RECORDED"||result.status!==cleanStatus||
     result.step_id!==step.step_id||
     (creating&&step.step_id==="close"&&result.execution_status!=="CONTROLLED_READ_ONLY_PASS")){
     if(child.operation_code==="CREACION_SKILL_LF"||directCreator){
       const repairable=(result?.outcome==="RETURN_TO_ROUTER"&&
         result?.status==="RETURN_TO_WORKER_FOR_SELF_REPAIR"&&
         result?.execution_id===childId&&result?.step_id===step.step_id)||
         (directCreator&&result?.outcome==="BLOCKED"&&result?.retry_allowed===true&&result?.durable!==true);
       const observedOrder=result?.d07_step_recovery as Payload|undefined;
       const order=observedOrder?.order as Payload|undefined;
       // Reuse the original authenticated carrier to consume the exact order.
       // A direct creator still holds its existing lease until finally; it
       // receives the same sealed order for reconsultation after lease release.
       let stepRecovery:unknown=observedOrder;
       if (!directCreator && order?.state==="OFFERED" && typeof order.source_d06_receipt_sha256==="string") {
         stepRecovery=await harnessRpc("lf_d07_recorded_step_recovery_v1",{p_execution_id:childId,p_step_id:step.step_id,
           p_source_receipt_sha256:order.source_d06_receipt_sha256,p_repository:identity.repository,
           p_workflow_ref:identity.workflow_ref}).catch(()=>observedOrder)??observedOrder;
       }
       return respond({outcome:"BLOCKED",code:result?.code??"SKILL_CHILD_STEP_NOT_CLEAN",
         ...(observedOrder?{d07_step_recovery:stepRecovery}:{}),
         execution_id:actorExecutionId,child_execution_id:childId,operation_code:child.operation_code,
         failed_step:step.step_id,steps_recorded:completed,
         continuation_disposition:repairable?"RETURN_TO_WORKER_FOR_SELF_REPAIR":"BLOCKED",
         next_step:repairable?step.step_id:null,ledger_readback_required:true,
         ...(directCreator?{repair_reason:result?.repair_reason??null,retry_allowed:result?.retry_allowed===true,
           // Recorder-owned code identifiers only; never copy evidence payloads.
           blocking_codes:Array.isArray(result?.blocking_codes)?result.blocking_codes.filter((v:unknown)=>typeof v==="string"&&/^[A-Z0-9_]{1,160}$/.test(v)).slice(0,32):[],
           ...durableView(result),
           ...await recoveryField(harnessRpc,childId)}:{}),
         child_completed:false,no_file_write:true},409);
     }
     return respond({outcome:"BLOCKED",code:result?.code??"SKILL_CHILD_STEP_NOT_CLEAN",
       execution_id:actorExecutionId,child_execution_id:childId,
       failed_step:step.step_id,steps_recorded:completed},409);
   }
   // Reconcile the actual specialized judge while the same lease is held. A
   // persisted step with a failed transport readback is not a repairable build.
   if(directCreator){
     const judgeRows=await creatorReadRows(config,fetchFn,childId,
       "execution_id,step_id,status,evidence_ref,judge_code:evidence_payload->>mini_judge_code,judge_result:evidence_payload->>mini_judge_result,derived_by_judge:evidence_payload->>derived_by_judge,derived_result:evidence_payload->>derived_result,recorder:evidence_payload->>recorded_by_rpc",
       [String(step.step_id)]);
     const judgment=creatorSpecializedJudgmentReadback(childId,child.operation_code,String(step.step_id),submittedEvidenceRef,result,judgeRows);
     if(!judgment)return respond({outcome:"BLOCKED",code:"CREATOR_SPECIALIZED_JUDGMENT_READBACK_REQUIRED",
       execution_id:actorExecutionId,child_execution_id:childId,operation_code:child.operation_code,
       failed_step:step.step_id,steps_recorded:completed+1,continuation_disposition:"BLOCKED",
       next_step:null,ledger_readback_required:true,retry_allowed:false,child_completed:false,no_file_write:true},409);
     specializedJudgments.push(judgment);
   }
   completed++;
   creationClosed=creating&&step.step_id==="close"&&result.execution_status==="CONTROLLED_READ_ONLY_PASS";
   receipts.push({step_id:step.step_id,status:result.status,replay:result.replay===true});
 }
 }finally{
   if(lease)await releaseCreatorLease(harnessRpc,childId,lease);
 }
 // Read back from the same canonical operation ledger rather than trusting
 // the RPC success body alone.
 const url=config.supabaseUrl+"/rest/v1/lf_operation_execution_steps?execution_id=eq."+
    encodeURIComponent(childId)+"&select=step_id,status";
 let back:Response;
 try{
   back=await fetchFn(url,{method:"GET",
     headers:{apikey:config.serviceRoleKey,authorization:"Bearer "+config.serviceRoleKey},
     signal:AbortSignal.timeout(15000)});
 }catch{return blocked("SKILL_CHILD_STEP_READBACK_TRANSPORT_FAILED",502);}
 if(!back.ok)return blocked("SKILL_CHILD_STEP_READBACK_REJECTED",502);
 const entries=await parseResponse(back);
 if(!Array.isArray(entries)||steps.some(item=>entries.filter((v:unknown)=>{
    if(!v||typeof v!=="object")return false;
    const row=v as Payload;
    return row.step_id===(item as Payload).step_id&&row.status===cleanStatus;
 }).length!==1))return blocked("SKILL_CHILD_STEP_READBACK_NOT_CLEAN",409);
 const last=positions[positions.length-1];
 const skillCreation=child.operation_code==="CREACION_SKILL_LF";
 const creationCursor=skillCreation||directCreator;
 // For the direct historical grant the prewrite binding gate is itself outside scope.
 const cursor=creationCursor?resolveSkillCreationCursor(ordered,entries):null;
 // Generic executions must consume the database Harness's actual recovery decision.
 // The local ledger remains an independent reconciliation, never a substitute for that decision.
 const recovery=directCreator&&!creationClosed?await recoveryField(harnessRpc,childId):{};
 let directedCursor:string|null=null;
 if(generic&&!creationClosed){
   const plan=recovery.recovery_plan as Payload|undefined;
   const step=plan?.cursor;
   const pending=Array.isArray(plan?.pending_steps)?plan.pending_steps:[];
   if(plan?.recovery_action!=="CONTINUE_SAME_EXECUTION"||typeof step!=="string"||
     pending[0]?.step_id!==step||!pending[0]?.execute||!ordered.includes(step)||
     entries.some(row=>row.step_id===step&&row.status===cleanStatus)){
     return respond({outcome:"BLOCKED",code:"CREATOR_HARNESS_NEXT_ACTION_UNVERIFIED",
       execution_id:actorExecutionId,child_execution_id:childId,steps_recorded:completed,steps:receipts,
       ledger_readback_required:true,continuation_disposition:"BLOCKED",next_step:null,
       ...recovery,no_file_write:true,child_completed:false},409);
   }
   directedCursor=step==="github_write"?"github_write_SEPARATE_GOVERNED_GATE":step;
 }
 const nextStep=creationClosed?"RETURN_TO_PARENT_PROFILE":creationCursor?(generic?directedCursor:cursor):
   last===boundary-1?"github_write_SEPARATE_GOVERNED_GATE":ordered[last+1];
 if(creationCursor&&!nextStep)return blocked(directCreator?"CREATOR_CONTINUITY_CURSOR_UNRESOLVED":"SKILL_CREATION_CURSOR_UNRESOLVED",409);
 let sourceInput:Payload|undefined;
 if(directCreator&&nextStep){
   const nextContract=contracts.find(x=>x.step_id===nextStep);
   const policy=(nextContract?.pass_condition as Payload|undefined)?.source_snapshot_v1;
   if(phase4Object(policy)){
     if(policy.step_id!==nextStep||typeof policy.mode!=="string")
       return blocked("CREATOR_SNAPSHOT_STEP_POLICY_INVALID");
     // Source mode is supplied by the current registered step contract.
     // Exact matrix/design receipt locators belong to this Creator adapter.
     const pinBaseline=policy.mode==="PIN_BASELINE_SOURCE";
     const reuseBaseline=policy.mode==="REUSE_BASELINE_SOURCE"||policy.mode==="REUSE_BASELINE_INVENTORY";
     if(pinBaseline||reuseBaseline){
       const matrixRows=pinBaseline?[]:await creatorReadRows(config,fetchFn,child.execution_id,"step_id,status,evidence_payload",["repo_matrix_read"]);
       const prior=matrixRows?.find(x=>x.step_id==="repo_matrix_read"&&x.status==="STEP_CLEAN_PASS")?.evidence_payload;
       const matrix=prior?.matriz_repos_lf_yaml_read;
       const prefix="github://"+child.target_repo+"@";
       const ref=String(matrix?.github_matrix_ref??"");
       const pinned=ref.startsWith(prefix)?ref.slice(prefix.length,prefix.length+40):"";
       if(reuseBaseline&&(!SHA40_RE.test(pinned)||ref!==prefix+pinned+"/gobernanza/repositorios/matriz_repos_lf.yaml"))
         return blocked("CREATOR_BASELINE_CURSOR_SOURCE_UNRESOLVED");
       sourceInput={policy,execution_id:child.execution_id,repository:child.target_repo,target_path:child.target_path,
         baseline_commit:pinBaseline?null:pinned,
         next_action:pinBaseline?"PIN_BASELINE_MAIN_AND_READ_MATRIX":"REUSE_PINNED_BASELINE_SOURCE"};
     }else if(policy.mode==="SEAL_FROZEN_SOURCE"){
       sourceInput={policy,next_action:"SEAL_FROZEN_CANDIDATE_SOURCE",execution_id:child.execution_id};
     }else{
       // Read only the exact source design receipt, not the complete ledger.
       const designRows=await creatorReadRows(config,fetchFn,child.execution_id,"step_id,status,evidence_payload",["canonical_design"]);
       const design=designRows?.find(x=>x.step_id==="canonical_design"&&x.status==="STEP_CLEAN_PASS")?.evidence_payload?.design_complete;
       const src=design?.candidate_source_ref;
       if(!src||src.repository!==child.target_repo||src.target_path!==child.target_path||
          src.candidate_tree!==design.candidate_tree||
          !SHA40_RE.test(String(src.commit_sha??""))||!SHA40_RE.test(String(src.candidate_tree??"")))
         return blocked("CREATOR_SNAPSHOT_CURSOR_SOURCE_UNRESOLVED");
       sourceInput={policy,execution_id:child.execution_id,
          source_context:{schema_version:"LF_CREATOR_STEP_SOURCE_V1",step_id:nextStep,execution_id:child.execution_id,
            repository:src.repository,target_path:src.target_path,candidate_tree:src.candidate_tree,
            commit_sha:src.commit_sha,mode:policy.mode},
          candidate_source_ref:src,
          next_action:policy.mode==="SNAPSHOT_NATIVE_SELECT"?"USE_SHARED_CANDIDATE_SOURCE_FOR_EXISTING_EVALUATION":
            policy.mode==="SNAPSHOT_NATIVE_ALL"?"REUSE_SNAPSHOT_STEP180_PLAN":
            policy.mode==="FROZEN_INVENTORY_AND_CORE"?"BIND_STEP160_CORE_FROM_SNAPSHOT":
            policy.mode==="SNAPSHOT_NATIVE_CHECKPOINT"?"REUSE_SNAPSHOT_NATIVE_WORKLIST":
            "CONSUME_EXISTING_LEDGER_OR_AUTHORIZED_GATE"};
     }
   }
 }
 // The judge reads the candidate artifact for the next step here, to evaluate it in context before submitting a claim.
 let nextReuse:Payload|undefined;
 if(directCreator&&nextStep&&/^[a-z][a-z0-9_]{0,95}$/.test(nextStep)){
   const look=await rpc(config,fetchFn,"lf_harness_reuse_candidate_v1",{p_execution_id:childId,p_step_id:nextStep});
   const view=publicReuseView(look.error?null:look.result);
   if(view.in_pilot_scope===true)nextReuse=view;
 }
 // Adaptive Harness context: index first for the next step; a failed read only omits it.
 const nextContext=directCreator&&nextStep&&!creationClosed?await readContextIndex(async(name:string,args:Payload)=>{
   const r=await rpc(config,fetchFn,name,args);if(r.error)throw new Error("RPC_"+name);return r.result;},childId,nextStep):null;
 return respond({outcome:directCreator?"CREATOR_STEP_BATCH_RECORDED":"SKILL_CHILD_STEP_BATCH_RECORDED",
   execution_id:actorExecutionId,child_execution_id:childId,
   operation_code:child.operation_code,steps_recorded:completed,
   steps:receipts,next_step:nextStep,
   ...(directCreator?{specialized_judgment_readback_required:true,specialized_judgment_readbacks:specializedJudgments}:{}),
   ...(generic?{lifecycle:{...generic,transitions}}:successorLifecycle?{lifecycle:successorLifecycle}:{}),
   ...(creationCursor?{continuation_disposition:creationClosed?"RETURN_TO_PARENT_PROFILE":"CONTINUE",
      cursor_source:generic&&!creationClosed?"HARNESS_RECOVERY_PLAN_AND_LEDGER_READBACK":"CANONICAL_STEP_LEDGER_READBACK"}:{}),
   ...(sourceInput?{source_snapshot_input:sourceInput}:{}),
   ...(nextReuse?{next_step_reuse_candidate:nextReuse}:{}),
   ...recovery,
   ...(nextContext?{next_step_context_index:nextContext}:{}),
   no_file_write:true,profile_completed:false,child_completed:creationClosed});
}

// Server-side continuation only. No Issue operation may supply the resolver.
// The owner of the verified D07 pin supplies the approved learning material.
export async function persistD07Learning(
  config: Config, fetchFn: Fetcher, resolve: Parameters<typeof writeD07Learning>[1]["resolve"],
): Promise<Payload> {
  return await writeD07Learning((name, args) => rpc(config, fetchFn, name, args), {
    resolve,
    read: async (code, pattern) => {
      const url = new URL(config.supabaseUrl + "/rest/v1/lf_error_knowledge");
      url.searchParams.set("select", "codigo,patron,causa_raiz,prevencion,validacion,estado,source_ref,frecuencia,evidencia");
      const quoted = pattern.replaceAll("\\", "\\\\").replaceAll('"', '\\"');
      url.searchParams.set("or", `(codigo.eq.${code},patron.eq."${quoted}")`);
      url.searchParams.set("limit", "2");
      const response = await fetchFn(url, {
        headers: {apikey: config.serviceRoleKey, authorization: `Bearer ${config.serviceRoleKey}`},
        signal: AbortSignal.timeout(15000),
      });
      const rows = await parseResponse(response);
      if (!response.ok || !Array.isArray(rows)) throw new Error("DEPENDENCIES_D07_EKB_LOOKUP_FAILED");
      return rows;
    },
  });
}

export function withVerifiedRpc(config: Config, fetchFn: Fetcher, callerIdentity?: CallerIdentity): Fetcher {
  // Bind only the verified caller's own service RPCs. Do not copy
  // inbound headers, retain a JWT, or attach identity to broker/GitHub reads.
  if (callerIdentity?.method === "GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1" &&
      callerIdentity.repository === config.repository &&
      callerIdentity.workflow_ref === config.repository + "/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main" &&
      /^[1-9][0-9]{4,19}$/.test(callerIdentity.run_id) && SHA40_RE.test(callerIdentity.workflow_sha)) {
    const send = fetchFn, run = callerIdentity.run_id;
    fetchFn = async (url, init) => {
      if (typeof url !== "string" || !url.startsWith(config.supabaseUrl + "/rest/v1/rpc/") ||
          init?.method !== "POST" || typeof init.body !== "string") return send(url, init);
      const headers = new Headers(init.headers);
      if (headers.get("authorization") !== "Bearer " + config.serviceRoleKey) return send(url, init);
      const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(init.body));
      headers.set("x-lf-oidc-repository", config.repository);
      headers.set("x-lf-oidc-run", run);
      headers.set("x-lf-rpc-sha256", Array.from(new Uint8Array(digest), b => b.toString(16).padStart(2, "0")).join(""));
      return send(url, {...init, headers});
    };
  }
  return fetchFn;
}

// The public workflow supplies only a pinned private reference. Its verified
// identity and the persisted execution define scope; no credential or URL comes from the request.
function privateNativeAuthority(e:Execution, config:Config, identity?:CallerIdentity):boolean {
  return e.manifest.read_only===true && e.manifest.no_write===true && e.manifest.governed_repair_write===false &&
    identity?.method==="GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1" &&
    identity.event_name==="issues" && identity.repository===config.repository &&
    identity.workflow_ref===config.repository+"/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main" &&
    identity.workflow_ref===e.manifest.caller_workflow_ref && identity.repository===e.manifest.caller_repository &&
    /^[1-9][0-9]{4,19}$/.test(identity.run_id) && SHA40_RE.test(identity.workflow_sha);
}
function samePrivateValue(a:unknown,b:unknown):boolean {
  if(a===b) return true;
  if(!a || !b || typeof a!=="object" || typeof b!=="object" || Array.isArray(a)!==Array.isArray(b)) return false;
  const x=a as Payload,y=b as Payload,k=Object.keys(x).sort();
  return k.join("|")===Object.keys(y).sort().join("|") && k.every(key=>Object.prototype.hasOwnProperty.call(y,key)&&samePrivateValue(x[key],y[key]));
}
// Private document input reuses the existing OIDC source binding. The request
// chooses only the temporary repository token; the catalogue owns the path.
async function privateDocumentReadback(e:Execution,body:Payload,config:Config,fetchFn:Fetcher,
  identity?:CallerIdentity,temporaryReadToken?:string):Promise<Response> {
  if (!privateNativeAuthority(e,config,identity) || !temporaryReadToken)
    return blocked("PRIVATE_NATIVE_OIDC_SCOPE_UNVERIFIED",403);
  const requested=body.private_material_ref as Payload|undefined;
  const pin=requested?.kind==="document_input" ? privateNativeRef({...requested,kind:"profile_output"}) : null;
  if (!pin) return blocked("PRIVATE_NATIVE_REFERENCE_INVALID",400);
  const handoff=e.manifest.router_profile_handoff as Payload;
  // The existing late hydrator verifies the cursor, exact qualified source,
  // budget and prior receipt; no source from an Issue can grant access.
  const stage=await rpc(config,fetchFn,"lf_profile_execution_channel_context_v1",{
    p_execution_id:e.execution_id,p_base_context:{},p_handoff:handoff,p_step_id:"execute_profile"});
  const result=stage.result;
  const capsule=result?.context_capsule as Payload|undefined;
  const staged=capsule?.stage_context as Payload|undefined;
  const channel=staged?.channel_context as Payload|undefined;
  const source=channel?.source_context as Payload|undefined;
  const context=source?.context as Payload|undefined;
  const asset=context?.asset_code, skill=context?.skill_code;
  if (stage.error || result?.status!=="READY" || result.server_validated!==true ||
      result.context_stage_id!=="execute_profile" || staged?.step_id!=="execute_profile" ||
      source?.schema_version!=="LF_PROFILE_CONTEXT_SOURCE_V1" || source.status!=="RESOLVED" ||
      source.resolution_method!=="PINNED_QUALIFIED_CONTEXT_MATERIAL" ||
      source.target_type!=="MODULE" || source.business!==handoff.business ||
      source.canonical_read_only!==true || source.effect_authority!==false ||
      source.downstream_execution_allowed!==false ||
      typeof source.subject_ref!=="string" || !source.subject_ref ||
      typeof asset!=="string" || !/^[A-Za-z0-9_-]{1,128}$/.test(asset) ||
      typeof skill!=="string" || !SKILL_CODE_RE.test(skill) ||
      typeof result.context_receipt_ref!=="string" ||
      !/^supabase:\/\/public\.lf_eventos\/[0-9]+#context_receipt$/.test(result.context_receipt_ref) ||
      typeof result.context_receipt_digest!=="string" || !/^sha256:[0-9a-f]{64}$/.test(result.context_receipt_digest))
    return blocked("PRIVATE_DOCUMENT_CONTEXT_NOT_RESOLVED",409);
  const headers={apikey:config.serviceRoleKey,authorization:"Bearer "+config.serviceRoleKey};
  try {
    const step=await fetchFn(config.supabaseUrl+"/rest/v1/lf_operation_execution_steps?execution_id=eq."+encodeURIComponent(e.execution_id)+"&step_id=eq.input_validate&select=status,evidence_payload",
        {method:"GET",headers,signal:AbortSignal.timeout(15000)});
    const rows=step.ok?await parseResponse(step):null;
    const input=Array.isArray(rows)&&rows.length===1&&rows[0]?.status==="STEP_PASS_WITH_EVIDENCE"?rows[0].evidence_payload:null;
    const selected=input?.skill_execution_receipts;
    if (input?.skill_selection_closed!==true || !Array.isArray(selected) ||
        !selected.some(x=>x?.skill_code===skill && x.effect_authorized===false &&
          ["DEFERRED_NATIVE_SPEC_REQUIRED","COMPLETED"].includes(x.status)))
      return blocked("PRIVATE_DOCUMENT_SKILL_NOT_SELECTED",409);
    const resp=await fetchFn(config.supabaseUrl+"/rest/v1/lf_activos?codigo_activo=eq."+encodeURIComponent(asset)+"&archived_at=is.null&select=codigo_activo,tipo_activo,subtipo_activo,estado_documental,estado_operativo,runtime_estado,version,url,raw_payload",
      {method:"GET",headers,signal:AbortSignal.timeout(15000)});
    const assets=resp.ok?await parseResponse(resp):null;
    const row=Array.isArray(assets)&&assets.length===1?assets[0]:null;
    const declared=row?.raw_payload?.source_binding;
    if (!declared || declared.repository!==pin.repository || declared.repository_id!==pin.repository_id ||
        declared.commit!==pin.commit || declared.sha256!==pin.sha256)
      return blocked("PRIVATE_DOCUMENT_CATALOGUE_PIN_MISMATCH",409);
    const scope={execution_id:e.execution_id,resolution_status:"RESOLVED" as const,
      business:source.business as string,module:source.subject_ref,profile_code:e.target_code,skill_code:skill};
    const binding={...declared,...scope};
    const catalogue={...row,source_binding:declared,version_normalizada:row.version};
    const found=await readPrivateBoundDocument(fetchFn,config.repository,temporaryReadToken,scope,binding,catalogue);
    // Drop bytes here. Public artifacts receive a bounded provider readback,
    // never document content, RAW, or a fabricated D03/Ledger receipt.
    return respond({outcome:"PRIVATE_DOCUMENT_READBACK_READY",execution_id:e.execution_id,
      source_sha256:found.receipt.sha256,resolver_id:found.receipt.resolver_id,
      context_receipt_ref:result.context_receipt_ref,context_receipt_digest:result.context_receipt_digest,
      workflow_run_id:identity?.run_id,material_public:false,effect_authority:false,
      profile_completed:false});
  } catch {
    return blocked("PRIVATE_DOCUMENT_READBACK_UNAVAILABLE",409);
  }
}

async function privateNativeMaterial(e:Execution,body:Payload,config:Config,fetchFn:Fetcher,identity?:CallerIdentity,temporaryReadToken?:string) {
  if(!privateNativeAuthority(e,config,identity)) return {error:blocked("PRIVATE_NATIVE_OIDC_SCOPE_UNVERIFIED",403)};
  const r=privateNativeRef(body.private_material_ref);
  if(!r) return {error:blocked("PRIVATE_NATIVE_REFERENCE_INVALID",400)};
  try {
    const result=await readPrivateNativeMaterial(fetchFn,config.repository,temporaryReadToken??config.githubInstallationToken??"",e.execution_id,r,temporaryReadToken!==undefined);
    return {result,ref:r};
  } catch (error) {
    // A fixed code is enough to repair credentials/membership/content without leaking an API body.
    const known=new Set(["GITHUB_INSTALLATION_TOKEN_UNAVAILABLE","GITHUB_INSTALLATION_REPOSITORY_UNVERIFIED",
      "GITHUB_INSTALLATION_REPOSITORY_MISMATCH","GITHUB_INSTALLATION_TOKEN_SCOPE_MISMATCH","PRIVATE_NATIVE_REPOSITORY_UNVERIFIED","PRIVATE_NATIVE_OWNER_MISMATCH",
      "PRIVATE_NATIVE_CONTENT_INVALID","PRIVATE_NATIVE_DIGEST_MISMATCH","PRIVATE_NATIVE_MATERIAL_INVALID",
      "PRIVATE_NATIVE_CONTENT_403","PRIVATE_NATIVE_CONTENT_404","GITHUB_AUTH_READBACK_401","GITHUB_AUTH_READBACK_403"]);
    const code=error instanceof Error && known.has(error.message)?error.message:"PRIVATE_NATIVE_REFERENCE_READBACK_UNAVAILABLE";
    return {error:blocked(code,409)};
  }
}

export async function handleProfileContinuation(
  action: string,
  body: Payload,
  config: Config,
  fetchFn: Fetcher,
  callerRevision: string,
  callerIdentity?: CallerIdentity,
  temporaryReadToken?: string,
  privateTrainOnly = false,
): Promise<Response> {
  fetchFn = withVerifiedRpc(config, fetchFn, callerIdentity);
  const executionId = typeof body.execution_id === "string" ? body.execution_id : "";
  if(action===PROFILE_CREATOR_STEP_BATCH_ACTION)return await recordSkillChildSteps(null,body,config,fetchFn,callerIdentity);
  // Harness lifecycle transport: same OIDC route; Supabase decides, the OIDC run is the authority reference.
  if(action===HARNESS_LIFECYCLE_ACTION)return await handleHarnessLifecycle(body,(n,a)=>rpc(config,fetchFn,n,a),callerIdentity,respond,{
    gh:(path)=>githubActionsJson(fetchFn,GITHUB_API+"/repos/"+config.repository+path,undefined,"GITHUB_PUBLIC_READBACK",5000),
    backup:installationActionsReader(fetchFn,config.repository,config.githubInstallationToken??""),
  });
  const allowGovernedRepair = !privateTrainOnly && (action === PROFILE_SOURCE_BIND_ACTION || action === PROFILE_CONTINUE_ACTION);
  const { execution: e, error } = await authorizedExecution(config, fetchFn, executionId, allowGovernedRepair);
  if (error || !e) return error ?? blocked("PROFILE_CONTINUATION_EXECUTION_NOT_FOUND");
  if (privateTrainOnly && !privateNativeAuthority(e,config,callerIdentity))
    return blocked("PRIVATE_NATIVE_OIDC_SCOPE_UNVERIFIED",403);
  if (action === PROFILE_SOURCE_BIND_ACTION && Object.prototype.hasOwnProperty.call(body,"private_material_ref")) {
    if(Object.keys(body).sort().join("|")!=="action|execution_id|private_material_ref")
      return blocked("PRIVATE_NATIVE_REFERENCE_REQUEST_INVALID",400);
    if ((body.private_material_ref as Payload|undefined)?.kind==="document_input")
      return await privateDocumentReadback(e,body,config,fetchFn,callerIdentity,temporaryReadToken);
    const read=await privateNativeMaterial(e,body,config,fetchFn,callerIdentity,temporaryReadToken);
    if(read.error || !read.result || !read.ref) return read.error??blocked("PRIVATE_NATIVE_REFERENCE_READBACK_UNAVAILABLE");
    // Returned only to this exact OIDC workflow; never to an Issue, artifact or untrusted caller.
    return respond({outcome:"PRIVATE_NATIVE_MATERIAL_READY",execution_id:e.execution_id,
      ref:read.ref, ...read.result, effect_authority:false});
  }
  if (action === PROFILE_SOURCE_BIND_ACTION) {
    // Operation-owned DB plan. Router supplies selected profile ONLY: never trust
    // skill lists or step order from a request, chat prompt or Router payload.
    const handoff = e.manifest?.router_profile_handoff as Payload | undefined;
    const channel = typeof handoff?.channel === "string" ? handoff.channel : "";
    const chosen = selectedSkillDecision(e,body);
    if (chosen.error) return chosen.error;
    const semantic = chosen.value;
    const planned = await rpc(config, fetchFn, "lf_profile_execution_plan_for_run_v1", {
      p_execution_id: e.execution_id, p_decision: semantic,
    });
    if (planned.error) return planned.error;
    const plan = planned.result;
    // Optional skills never block SOURCE_BIND. Candidates contain the current
    // immutable RUN context; no extra Router pass, privilege or ticket is needed.
    // Explicit choices (0..2) are validated and immutably bound by SQL.
    if (semantic !== null) {
      const bound = await rpc(config, fetchFn, "lf_profile_skill_selection_run_bind_v1", {
        p_execution_id:e.execution_id, p_decision:semantic,
        p_actor_execution_id:e.execution_id,
      });
      if (bound.error) return bound.error;
      if (!["BOUND","ALREADY_BOUND"].includes(String(bound.result?.status??""))) {
        return respond({outcome:"BLOCKED",phase:"SKILL_SELECTION_CONTRACT",
          code:String(bound.result?.blocking_code??"SKILL_SELECTION_BIND_INVALID"),
          execution_id:e.execution_id},409);
      }
    }
    if (plan?.status !== "READY" || plan?.operation_code !== "EJECUCION_PERFIL_LF" ||
        plan?.profile_code !== e.target_code || !Array.isArray(plan?.steps) ||
        plan.steps.length !== 11 || !Array.isArray(plan?.skills)) {
      return respond({
        outcome: "BLOCKED", phase: "OPERATION_PLAN",
        code: String(plan?.blocking_code ?? "PROFILE_OPERATION_DB_PLAN_NOT_READY"),
        execution_id: e.execution_id, profile_code: e.target_code,
      }, 409);
    }
    return respond({
      outcome: "SOURCE_BINDING_REQUIRED",
      execution_id: e.execution_id,
      profile_code: e.target_code,
      target_repo: e.target_repo,
      target_path: e.target_path,
      source_revision_required: callerRevision,
      operation_plan: plan,
      skill_selection_request:{
        status:plan?.skill_selection_status??"SKILL_SELECTION_REQUESTED",
        finding_code:(plan?.selection_receipt as Payload|undefined)?.content_findings,
        selected_skill_codes:plan?.selected_skill_codes??[],
        skill_candidates:plan?.skill_candidates??[],
        continuation_allowed:true,
        next_action:"SUBMIT_SKILL_SELECTION",
        input_required_filter:"RUN_BOUND_CURRENT_STEP",
      },
      next_action: "READ_PROFILE_AT_AUTHORIZED_SOURCE_REVISION",
    });
  }
  if (action === PROFILE_SKILL_INVOKE_ACTION) return await invokeSkill(e, body, config, fetchFn, callerIdentity);
  if (action === PROFILE_SKILL_STEP_BATCH_ACTION) return await recordSkillChildSteps(e, body, config, fetchFn, callerIdentity);
  if (action !== PROFILE_CONTINUE_ACTION) return blocked("PROFILE_CONTINUATION_ACTION_UNSUPPORTED", 400);
  const hasJitEkb = Object.prototype.hasOwnProperty.call(body,"jit_ekb_refs");
  const jitEkbRefs = body.jit_ekb_refs;
  if (hasJitEkb && (privateTrainOnly || Object.prototype.hasOwnProperty.call(body,"private_material_ref") ||
      e.manifest?.read_only !== true || e.manifest?.no_write !== true ||
      !Array.isArray(jitEkbRefs) || !jitEkbRefs.length ||
      jitEkbRefs.some(ref=>typeof ref!=="string" || ref.trim()!==ref || !JIT_EKB_REF.test(ref)) ||
      new Set(jitEkbRefs).size!==jitEkbRefs.length))
    return blocked("PROFILE_JIT_EKB_REFERENCE_REQUEST_INVALID",400);
  const hasRules = Object.prototype.hasOwnProperty.call(body,"rule_refs");
  const ruleRefs = body.rule_refs;
  if (hasRules && (e.manifest?.read_only !== true || e.manifest?.no_write !== true ||
      !Array.isArray(ruleRefs) || !ruleRefs.length || ruleRefs.length>200 ||
      ruleRefs.some(ref=>typeof ref!=="string" || !RULE_REF.test(ref)) ||
      new Set(ruleRefs).size!==ruleRefs.length))
    return blocked("PROFILE_RULE_REFERENCE_REQUEST_INVALID",400);

  if (Object.prototype.hasOwnProperty.call(body,"private_material_ref")) {
    const ref=privateNativeRef(body.private_material_ref);
    const fields=ref?.kind==="profile_output"?
      ["action","execution_id","source_revision","source_digest","profile_output","validation_result","raw_evidence_ref","validator_evidence_ref","private_material_ref"]:
      ["action","execution_id","source_revision","source_digest","semantic_judge_result","semantic_evidence_ref","private_material_ref"];
    if(!ref || Object.keys(body).sort().join("|")!==fields.sort().join("|") || !privateNativeAuthority(e,config,callerIdentity))
      return blocked("PRIVATE_NATIVE_REFERENCE_SUBMISSION_INVALID",403);
  }

  // B09 Step70 receipt issuance, via the SAME authorized Issue/OIDC/Edge
  // continuation. The DB writer owns nonce, SHA, sequencing and scope.
  // A self-asserted context is never a semantic PASS or owner promotion.
  if (Object.prototype.hasOwnProperty.call(body, "native_chat_receipt")) {
    if (Object.keys(body).some(k => ![
      "action", "execution_id", "native_chat_receipt", "source_revision", "source_digest",
    ].includes(k))) {
      return blocked("LF_NATIVE_CHAT_RECEIPT_REQUEST_SHAPE_DRIFT", 400);
    }
    // The generic profile transport already requires source binding.
    // Validate it against the authenticated workflow revision; the writer
    // still independently derives the candidate/scope/bundle from SQL.
    if (body.source_revision !== callerRevision ||
      typeof body.source_digest !== "string" ||
      !/^sha256:[0-9a-f]{64}$/.test(body.source_digest)) {
      return blocked("LF_NATIVE_CHAT_RECEIPT_SOURCE_BINDING_DRIFT", 409);
    }
    const nativeRepair = e.manifest?.repair_execution_authority as Payload | undefined;
    if (e.manifest?.governed_repair_write !== true ||
      nativeRepair?.mode !== "GOVERNED_REPAIR_WRITE" ||
      nativeRepair?.profile_code !== e.target_code ||
      !callerIdentity ||
      callerIdentity.method !== "GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1" ||
      callerIdentity.repository !== config.repository ||
      !/^[1-9][0-9]{3,19}$/.test(callerIdentity.run_id)) {
      return blocked("LF_NATIVE_CHAT_RECEIPT_OIDC_AUTHORITY_DRIFT", 403);
    }
    const request = body.native_chat_receipt;
    if (!request || typeof request !== "object" || Array.isArray(request)) {
      return blocked("LF_NATIVE_CHAT_RECEIPT_EVENT_SHAPE_DRIFT", 400);
    }
    const typed = request as Payload;
    const kind = typed.kind;
    const event = typed.event;
    if (Object.keys(typed).sort().join("|") !== "event|kind" ||
      !["REQUEST", "EXECUTOR", "JUDGE"].includes(String(kind)) ||
      !event || typeof event !== "object" || Array.isArray(event) ||
      JSON.stringify(event).length > 45000) {
      return blocked("LF_NATIVE_CHAT_RECEIPT_EVENT_SHAPE_DRIFT", 400);
    }
    const writerReceiptRef = `actions://${config.repository}/runs/${callerIdentity.run_id}`;
    const issued = await rpc(config, fetchFn, "lf_ig_native_chat_receipt_append_v1", {
      p_execution_id: e.execution_id, p_kind: kind,
      p_event: event, p_writer_receipt_ref: writerReceiptRef,
    });
    if (issued.error) return issued.error;
    if (!["RECEIPT_APPENDED", "ALREADY_RECORDED"].includes(String(issued.result?.status ?? ""))) {
      return respond({outcome:"BLOCKED",phase:"STEP70_CONTEXT_PROVENANCE",
        code: issued.result?.blocking_code ?? "LF_NATIVE_CHAT_RECEIPT_APPEND_NOT_PASS",
        execution_id:e.execution_id,kind,step_recorded:false,
        result:issued.result},409);
    }
    return respond({outcome:"NATIVE_CHAT_RECEIPT_RECORDED",
      phase:"STEP70_CONTEXT_PROVENANCE",execution_id:e.execution_id,
      kind,step_recorded:false,step70_completed:false,
      result:issued.result});
  }

  const revision = body.source_revision;
  const digest = body.source_digest;
  if (
    typeof revision !== "string" || !/^[0-9a-f]{40}$/.test(revision) ||
    revision !== callerRevision ||
    typeof digest !== "string" || !/^sha256:[0-9a-f]{64}$/.test(digest)
  ) return blocked("PROFILE_CONTINUATION_SOURCE_BINDING_INVALID", 400);

  // When a single governed continuation carries both semantic decisions, bind
  // screen FIRST and skill SECOND, before the bridge can persist Step40.
  // Both SQL binders validate against the same Router-admitted RUN. Other
  // continuations retain the existing optional-skill fail-open behavior.
  const hasScreenDraft = Object.prototype.hasOwnProperty.call(body, "screen_selection_draft");
  const hasSkillDecision = Object.prototype.hasOwnProperty.call(body, "skill_selection_decision") ||
    Object.prototype.hasOwnProperty.call(body, "skill_semantic_decision");
  const coordinatedPre40 = hasScreenDraft && hasSkillDecision;
  const chosen = selectedSkillDecision(e, body);
  if (chosen.error) return chosen.error;
  if (hasSkillDecision && !chosen.value) return blocked("SKILL_SELECTION_DECISION_INVALID", 400);
  if (coordinatedPre40) {
    const draft = body.screen_selection_draft;
    if (!draft || typeof draft !== "object" || Array.isArray(draft)) {
      return blocked("PROFILE_CONTINUATION_SCREEN_SELECTION_DRAFT_INVALID", 400);
    }
    const submitted = await rpc(config, fetchFn, "lf_profile_screen_selector_semantic_submit_v1", {
      p_execution_id: e.execution_id, p_draft: draft, p_actor_execution_id: e.execution_id,
    });
    if (submitted.error) return submitted.error;
    if (!["BOUND", "ALREADY_BOUND"].includes(String(submitted.result?.status ?? ""))) {
      return respond({ outcome: "BLOCKED", code: "PROFILE_CONTINUATION_SCREEN_SELECTION_REJECTED",
        result: submitted.result }, 409);
    }
  }
  if (hasSkillDecision) {
    const bound = await rpc(config, fetchFn, "lf_profile_skill_selection_run_bind_v1", {
      p_execution_id: e.execution_id, p_decision: chosen.value,
      p_actor_execution_id: e.execution_id,
    });
    if (bound.error) return bound.error;
    if (!["BOUND", "ALREADY_BOUND"].includes(String(bound.result?.status ?? ""))) {
      return respond({ outcome: "BLOCKED", phase: "SKILL_SELECTION_CONTRACT",
        code: String(bound.result?.blocking_code ?? "SKILL_SELECTION_BIND_INVALID"),
        execution_id: e.execution_id }, 409);
    }
  }

  // The native prepare function enforces ordered checkpoints and validates
  // Router handoff, profile source, screen selection, IG and compact context.
  let prepared = await rpc(config, fetchFn, "lf_profile_native_bridge_prepare_v1", {
    p_execution_id: e.execution_id,
    p_source_revision: revision,
    p_source_digest: digest,
    p_actor_execution_id: e.execution_id,
  });
  if (prepared.error) return prepared.error;
  let result = prepared.result!;
  // Only an explicit semantic decision may bind a screen; one candidate is NOT
  // auto-selected. SQL rehydrates the current shortlist and judges the draft.
  if (hasScreenDraft && !coordinatedPre40) {
    if (result.status !== "SCREEN_SELECTION_REQUIRED") {
      return blocked("PROFILE_CONTINUATION_SCREEN_SELECTION_NOT_REQUESTED", 409);
    }
    const draft = body.screen_selection_draft;
    if (!draft || typeof draft !== "object" || Array.isArray(draft)) {
      return blocked("PROFILE_CONTINUATION_SCREEN_SELECTION_DRAFT_INVALID", 400);
    }
    const submitted = await rpc(config, fetchFn, "lf_profile_screen_selector_semantic_submit_v1", {
      p_execution_id: e.execution_id,
      p_draft: draft,
      p_actor_execution_id: e.execution_id,
    });
    if (submitted.error) return submitted.error;
    if (!["BOUND", "ALREADY_BOUND"].includes(String(submitted.result?.status ?? ""))) {
      return respond({ outcome: "BLOCKED", code: "PROFILE_CONTINUATION_SCREEN_SELECTION_REJECTED", result: submitted.result }, 409);
    }
    prepared = await rpc(config, fetchFn, "lf_profile_native_bridge_prepare_v1", {
      p_execution_id: e.execution_id,
      p_source_revision: revision,
      p_source_digest: digest,
      p_actor_execution_id: e.execution_id,
    });
    if (prepared.error) return prepared.error;
    result = prepared.result!;
  }
  if (result.status === "SKILL_SELECTION_REQUIRED") {
    const plan = result.operation_plan as Payload | undefined;
    if (result.execution_id !== e.execution_id || plan?.profile_code !== e.target_code ||
      plan?.operation_code !== "EJECUCION_PERFIL_LF" || plan?.status !== "READY" ||
      plan?.skill_selection_status !== "SKILL_SELECTION_PENDING_FINDING") {
      return blocked("SKILL_SELECTION_CHECKPOINT_INVALID", 409);
    }
    return respond({outcome: "CONTINUATION_REQUIRED", phase: result.status,
      execution_id: e.execution_id, profile_code: e.target_code,
      next_action: result.next_action, result}, 200);
  }
  // P4: typed Step47 continuation. Only the already-admitted OIDC parent RUN
  // can supply a baseline envelope; canonical SQL validates all digests/sources.
  const baseline = result.baseline_result as Payload | undefined;
  const baselineRequired = result.status === "BLOCKED" &&
    result.blocking_code === "BLOCK_PROFILE_NATIVE_BRIDGE_BASELINE_NOT_READY" &&
    baseline?.outcome === "BASELINE_REQUIRED" && baseline?.recorded === false &&
    baseline?.execution_id === e.execution_id &&
    baseline?.next_action === "INVOKE_SAME_PROFILE_MODEL_FOR_BASELINE_THEN_RETRY";
  if (Object.prototype.hasOwnProperty.call(body,"baseline_envelope")) {
    if (!baselineRequired) return blocked("PROFILE_BASELINE_NOT_REQUESTED",409);
    const envelope = body.baseline_envelope;
    if (!envelope || typeof envelope !== "object" || Array.isArray(envelope))
      return blocked("PROFILE_BASELINE_ENVELOPE_INVALID",400);
    const payload = envelope as Payload;
    if (!payload.snapshot || typeof payload.snapshot !== "object" || Array.isArray(payload.snapshot) ||
        typeof payload.baseline_digest !== "string" || !/^sha256:[0-9a-f]{64}$/.test(payload.baseline_digest) ||
        typeof payload.input_digest !== "string" || typeof payload.profile_source_digest !== "string" ||
        typeof payload.capture_stage !== "string" || !Array.isArray(payload.evidence_refs) ||
        payload.evidence_refs.length === 0)
      return blocked("PROFILE_BASELINE_ENVELOPE_INVALID",400);
    const recordedBaseline = await rpc(config,fetchFn,"lf_profile_execution_research_baseline_v1",{
      p_execution_id:e.execution_id,p_baseline_envelope:payload,p_actor_execution_id:e.execution_id,
    });
    if (recordedBaseline.error) return recordedBaseline.error;
    // The canonical recorder returns outcome=STEP_RECORDED and
    // status=STEP_PASS_WITH_EVIDENCE. Reject a merely asserted outcome
    // whose deterministic step status is BLOCKED or RETURN_TO_ROUTER.
    if (recordedBaseline.result?.outcome !== "STEP_RECORDED" ||
        recordedBaseline.result?.status !== "STEP_PASS_WITH_EVIDENCE")
      return respond({outcome:"BLOCKED",code:"PROFILE_BASELINE_RECORD_NOT_CLEAN",
        execution_id:e.execution_id,result:recordedBaseline.result},409);
    prepared=await rpc(config,fetchFn,"lf_profile_native_bridge_prepare_v1",{
      p_execution_id:e.execution_id,p_source_revision:revision,
      p_source_digest:digest,p_actor_execution_id:e.execution_id,
    });
    if(prepared.error)return prepared.error;
    result=prepared.result!;
    if (result.status==="BLOCKED" && result.blocking_code==="BLOCK_PROFILE_NATIVE_BRIDGE_BASELINE_NOT_READY")
      return blocked("PROFILE_BASELINE_REPLAY_NOT_CLEAN",409);
  } else if (baselineRequired) {
    return respond({outcome:"CONTINUATION_REQUIRED",phase:"RESEARCH_BASELINE_REQUIRED",
      execution_id:e.execution_id,profile_code:e.target_code,
      next_action:"SUBMIT_BASELINE_ENVELOPE_SAME_RUN",
      governed_continuation:{schema_version:"LF_PROFILE_NATIVE_RESUME_REQUEST_V1",
        payload_field:"baseline_envelope",transport:"EXISTING_GITHUB_ISSUE_OIDC_EDGE",
        reuse_execution_id:true,issue_label:"lf-profile-resume-governed",
        source_contract:baseline.research_baseline_contract,
        baseline_receipt_ref:baseline.baseline_receipt_ref},result},200);
  }
  const semanticKeys = [
    "context_resolution_valid", "evidence_supported", "decision_resolves_objective",
    "authority_resolution_valid", "constraints_preserved", "claims_authorized",
    "materiality_handled_correctly", "tradeoff_defensible",
    "acceptance_detects_wrong_implementation", "handoff_implementation_ready",
    "router_direct_consistency", "counterfactual_trajectory",
  ];

  if (Object.prototype.hasOwnProperty.call(body, "semantic_judge_result")) {
    const semantic = body.semantic_judge_result;
    // A private V3 rejection is an actual failed step, not a PASS or a new
    // business execution. Read the immutable evidence with the existing OIDC
    // carrier; never persist its private reasons or source quotations here.
    if (semantic && typeof semantic === "object" && !Array.isArray(semantic) &&
        (semantic as Payload).status === "FAIL" && body.private_material_ref) {
      const compact = semantic as Payload;
      const read = await privateNativeMaterial(e,body,config,fetchFn,callerIdentity,temporaryReadToken);
      if (read.error || !read.result || read.ref?.kind !== "semantic_judge_review")
        return read.error ?? blocked("PRIVATE_NATIVE_SEMANTIC_REFERENCE_INVALID");
      const original = read.result.material;
      const verdict = original.verdict;
      const validHash = (v:unknown) => typeof v === "string" && /^[0-9a-f]{64}$/.test(v);
      const checks = original.decision_checks as Payload | undefined;
      if (Object.keys(compact).sort().join("|") !== "candidate_sha256|scope_packet_sha256|status|verdict" ||
          typeof verdict !== "string" || !/^(FAIL|BLOCKED)_[A-Z0-9_]{1,100}$/.test(verdict) ||
          verdict !== compact.verdict || body.semantic_evidence_ref !== read.result.evidence_ref ||
          original.review_mode !== "CURRENT_CONTEXT_REVIEW" || original.reviewer_is_producer !== true ||
          original.producer_independence_proven !== false || original.model_call_count !== 0 ||
          !validHash(original.candidate_sha256) || !validHash(original.scope_packet_sha256) ||
          original.candidate_sha256 !== compact.candidate_sha256 ||
          original.scope_packet_sha256 !== compact.scope_packet_sha256 ||
          !Array.isArray(original.source_refs) || !original.source_refs.length ||
          !Array.isArray(original.resolved_context_refs) || !original.resolved_context_refs.length ||
          !checks || typeof checks !== "object" || Array.isArray(checks) ||
          Object.keys(checks).sort().join("|") !== [...semanticKeys].sort().join("|"))
        return blocked("PRIVATE_NATIVE_SEMANTIC_FAILURE_INVALID");
      const failedChecks: string[] = [];
      for (const key of semanticKeys) {
        const check = checks[key] as Payload | undefined;
        if (!check || typeof check !== "object" || typeof check.reason !== "string" ||
            !check.reason.trim() || !Array.isArray(check.source_refs) || !check.source_refs.length)
          return blocked("PRIVATE_NATIVE_SEMANTIC_FAILURE_INVALID");
        if ([false,"false","blocked"].includes(check.result as string|boolean)) failedChecks.push(key);
        else if (check.result === "not_applicable") {
          if (key !== "router_direct_consistency" || original.router_direct_consistency !== "NOT_TESTED" ||
              check.applicability !== "ROUTER_ONLY")
            return blocked("PRIVATE_NATIVE_SEMANTIC_FAILURE_INVALID");
        } else if (check.result !== true && check.result !== "true")
          return blocked("PRIVATE_NATIVE_SEMANTIC_FAILURE_INVALID");
      }
      if (!failedChecks.length)
        return blocked("PRIVATE_NATIVE_SEMANTIC_FAILURE_INVALID");
      // The canonical SQL bridge performs the binding and first-attempt check
      // under the execution's existing row lock, then calls the existing recorder.
      const rejected = await rpc(config,fetchFn,"lf_profile_native_bridge_record_semantic_v1",{
        p_execution_id:e.execution_id,
        p_semantic_judge_result:{...compact,review_mode:"CURRENT_CONTEXT_REVIEW",failed_checks:failedChecks},
        p_evidence_ref:read.result.evidence_ref,p_actor_execution_id:e.execution_id,
      });
      if (rejected.error) return rejected.error;
      const failed = rejected.result?.failed_checks;
      return respond({outcome:"BLOCKED",phase:"SEMANTIC_REPAIR_REQUIRED",
        failed_checks:Array.isArray(failed) ? failed.filter(key=>semanticKeys.includes(key)) : undefined,
        next_step:rejected.result?.next_step,next_action:rejected.result?.next_action,
        code:rejected.result?.blocking_code ?? "PROFILE_NATIVE_SEMANTIC_FAILURE_UNRECORDED",
        execution_id:e.execution_id,step_recorded:rejected.result?.step_recorded === true},409);
    }
    const semanticRef = body.semantic_evidence_ref;
    const privateSemantic = Object.prototype.hasOwnProperty.call(body,"private_material_ref");
    if (
      !semantic || typeof semantic !== "object" || Array.isArray(semantic) ||
      typeof semanticRef !== "string" || (!privateSemantic && !semanticRef.startsWith("actions://"))
    ) return blocked("PROFILE_NATIVE_SEMANTIC_SUBMISSION_INVALID", 400);

    const receipt = semantic as Payload;
    const review = receipt.judge_v3_evidence;
    const resultObj = receipt.result;
    const attestationBlock = effectsBearingNativeSemanticReviewBlockCode(
      e.manifest as Payload, receipt.review_mode,
    );
    if (attestationBlock) {
      return respond({outcome:"BLOCKED",phase:"SEMANTIC_JUDGE",
        code:attestationBlock,execution_id:e.execution_id,step_id:"semantic_judge",
        provider_independence_verified:false,step_recorded:false},409);
    }
    const expectedVerdict = "PASS_REVIEWED_CURRENT_CONTEXT";
    const reviewerFactsValid = receipt.producer_independence_proven === false &&
      receipt.reviewer_is_producer === true && receipt.model_call_count === 0;
    if (
      receipt.status !== "PASS" ||
      receipt.verdict !== expectedVerdict ||
      receipt.validator_status !== "PASS" ||
      !reviewerFactsValid ||
      typeof receipt.candidate_sha256 !== "string" ||
      !/^[0-9a-f]{64}$/.test(receipt.candidate_sha256) ||
      typeof receipt.scope_packet_sha256 !== "string" ||
      !/^[0-9a-f]{64}$/.test(receipt.scope_packet_sha256) ||
      !resultObj || typeof resultObj !== "object" || Array.isArray(resultObj) ||
      (resultObj as Payload).verdict !== expectedVerdict ||
      (resultObj as Payload).candidate_sha256 !== receipt.candidate_sha256 ||
      (resultObj as Payload).scope_packet_sha256 !== receipt.scope_packet_sha256 ||
      !Array.isArray((resultObj as Payload).unsupported_claims) ||
      ((resultObj as Payload).unsupported_claims as unknown[]).length !== 0 ||
      !Array.isArray((resultObj as Payload).blocking_codes) ||
      ((resultObj as Payload).blocking_codes as unknown[]).length !== 0 ||
      !review || typeof review !== "object" || Array.isArray(review)
    ) return blocked("PROFILE_NATIVE_SEMANTIC_RECEIPT_NOT_PASS", 409);

    const v3 = review as Payload;
    if(privateSemantic) {
      const read=await privateNativeMaterial(e,body,config,fetchFn,callerIdentity,temporaryReadToken);
      if(read.error || !read.result || read.ref?.kind!=="semantic_judge_review") return read.error??blocked("PRIVATE_NATIVE_SEMANTIC_REFERENCE_INVALID");
      const original=read.result.material;
      const cf=original.counterfactual_result;
      const normalized=cf && typeof cf==="object" && !Array.isArray(cf)?
        {...original,counterfactual_result:"PASS",counterfactual_details:cf}:original;
      if(semanticRef!==read.result.evidence_ref || !samePrivateValue(normalized,v3))
        return blocked("PRIVATE_NATIVE_SEMANTIC_MATERIAL_MISMATCH");
    }
    const checks = v3.decision_checks;
    if (
      v3.verdict !== expectedVerdict ||
      v3.review_mode !== "CURRENT_CONTEXT_REVIEW" || v3.reviewer_is_producer !== true ||
      v3.producer_independence_proven !== false || v3.model_call_count !== 0 ||
      v3.candidate_sha256 !== receipt.candidate_sha256 ||
      v3.scope_packet_sha256 !== receipt.scope_packet_sha256 ||
      !Array.isArray(v3.unsupported_claims) || v3.unsupported_claims.length !== 0 ||
      !Array.isArray(v3.blocking_codes) || v3.blocking_codes.length !== 0 ||
      !Array.isArray(v3.source_refs) || v3.source_refs.length === 0 ||
      !Array.isArray(v3.resolved_context_refs) || v3.resolved_context_refs.length === 0 ||
      !["PASS", "NOT_TESTED"].includes(String(v3.router_direct_consistency ?? "")) ||
      !v3.counterfactual_result ||
      !checks || typeof checks !== "object" || Array.isArray(checks) ||
      Object.keys(checks).sort().join("|") !== [...semanticKeys].sort().join("|")
    ) return blocked("PROFILE_NATIVE_SEMANTIC_V3_EVIDENCE_INVALID", 409);

    for (const key of semanticKeys) {
      const check = (checks as Payload)[key];
      if (!check || typeof check !== "object" || Array.isArray(check)) {
        return blocked("PROFILE_NATIVE_SEMANTIC_V3_CHECK_FAILED", 409);
      }
      const item = check as Payload;
      const refs = item.source_refs;
      if (typeof item.reason !== "string" || !item.reason.trim() ||
          !Array.isArray(refs) || refs.length === 0) {
        return blocked("PROFILE_NATIVE_SEMANTIC_V3_CHECK_FAILED", 409);
      }
      if (key === "router_direct_consistency" && v3.router_direct_consistency === "NOT_TESTED") {
        // No direct production route exists. NOT_TESTED is neither PASS nor divergence.
        if (item.result !== "not_applicable" || item.applicability !== "ROUTER_ONLY") {
          return blocked("PROFILE_NATIVE_ROUTER_ONLY_APPLICABILITY_INVALID", 409);
        }
      } else if (key === "router_direct_consistency") {
        const routerRef = item.router_execution_ref;
        const directRef = item.direct_execution_ref;
        if (![true, "true"].includes(item.result as true | string) ||
            item.applicability !== "AUTHORIZED_COMPARISON" ||
            typeof routerRef !== "string" || !routerRef.trim() ||
            typeof directRef !== "string" || !directRef.trim() ||
            directRef === routerRef ||
            !refs.includes(routerRef) || !refs.includes(directRef)) {
          return blocked("PROFILE_NATIVE_ROUTER_DIRECT_COMPARISON_UNPROVEN", 409);
        }
      } else if (![true, "true"].includes(item.result as true | string)) {
        return blocked("PROFILE_NATIVE_SEMANTIC_V3_CHECK_FAILED", 409);
      }
    }

    const recordedSemantic = await rpc(config, fetchFn, "lf_profile_native_bridge_record_semantic_v1", {
      p_execution_id: e.execution_id,
      p_semantic_judge_result: receipt,
      p_evidence_ref: semanticRef,
      p_actor_execution_id: e.execution_id,
    });
    if (recordedSemantic.error) return recordedSemantic.error;
    if (
      recordedSemantic.result?.status !== "SEMANTIC_JUDGE_RECORDED" ||
      Number(recordedSemantic.result?.clean_step_count ?? 0) !== 10
    ) {
      return respond({
        outcome: "BLOCKED",
        phase: "SEMANTIC_RECORD",
        code: recordedSemantic.result?.blocking_code ?? "PROFILE_NATIVE_SEMANTIC_RECORD_REJECTED",
        execution_id: e.execution_id,
        profile_code: e.target_code,
        result: recordedSemantic.result,
      }, 409);
    }

    const reportRef = `supabase://public.lf_operation_execution_steps/${e.execution_id}/report_output`;
    const recordedReport = await rpc(config, fetchFn, "lf_profile_native_bridge_record_report_v1", {
      p_execution_id: e.execution_id,
      p_evidence_ref: reportRef,
      p_actor_execution_id: e.execution_id,
    });
    if (recordedReport.error) return recordedReport.error;
    if (recordedReport.result?.status !== "PROFILE_EXECUTION_COMPLETED") {
      return respond({
        outcome: "BLOCKED",
        phase: "REPORT_RECORD",
        code: recordedReport.result?.blocking_code ?? "PROFILE_NATIVE_REPORT_RECORD_REJECTED",
        execution_id: e.execution_id,
        profile_code: e.target_code,
        result: recordedReport.result,
      }, 409);
    }
    return respond({
      outcome: "TERMINAL",
      phase: "PROFILE_EXECUTION_COMPLETED",
      code: null,
      execution_id: e.execution_id,
      profile_code: e.target_code,
      next_gate: recordedReport.result?.next_gate ?? "RETURN_TO_ROUTER",
      result: recordedReport.result,
    });
  }

  if (body.finalize_report === true) {
    const reportRef = `supabase://public.lf_operation_execution_steps/${e.execution_id}/report_output`;
    const recordedReport = await rpc(config, fetchFn, "lf_profile_native_bridge_record_report_v1", {
      p_execution_id: e.execution_id,
      p_evidence_ref: reportRef,
      p_actor_execution_id: e.execution_id,
    });
    if (recordedReport.error) return recordedReport.error;
    if (recordedReport.result?.status !== "PROFILE_EXECUTION_COMPLETED") {
      return respond({
        outcome: "BLOCKED",
        phase: "REPORT_RECORD",
        code: recordedReport.result?.blocking_code ?? "PROFILE_NATIVE_REPORT_RECORD_REJECTED",
        execution_id: e.execution_id,
        profile_code: e.target_code,
        result: recordedReport.result,
      }, 409);
    }
    return respond({
      outcome: "TERMINAL",
      phase: "PROFILE_EXECUTION_COMPLETED",
      code: null,
      execution_id: e.execution_id,
      profile_code: e.target_code,
      next_gate: recordedReport.result?.next_gate ?? "RETURN_TO_ROUTER",
      result: recordedReport.result,
    });
  }

  // The pre-model bridge must never be reentered to complete an existing 9/11
  // or 10/11 execution. Read canonical step states and hand off the next gate.
  const postModel = await resolveExistingPostModelStep(e, result, config, fetchFn);
  if (postModel) return postModel;

  // GPT_NATIVE/CLAUDE_NATIVE Step 50 belongs to the model in the SAME owning
  // conversation. Edge MUST NOT call a paid/external model or mint fake RAW.
  // The owning chat submits real RAW + optional grounded V3 through the
  // existing governed Issue/OIDC/Edge continuation for this execution_id.
  // The source-bound canonical validator and bridge record Steps 50 and 60.
  // The SAME governed runner can immediately record 70 and 80 when V3 is present.

  // Post-model submission is accepted only from this already-authorized OIDC
  // continuation transport. The model supplies only its RAW profile output;
  // deterministic validity must come from the source-bound canonical runner.
  if (Object.prototype.hasOwnProperty.call(body, "profile_output")) {
    if (result.status !== "NATIVE_MODEL_INPUT_READY") {
      return blocked("PROFILE_NATIVE_OUTPUT_NOT_REQUESTED", 409);
    }
    const profileOutput = body.profile_output;
    const validation = body.validation_result;
    const rawEvidenceRef = body.raw_evidence_ref;
    const validatorEvidenceRef = body.validator_evidence_ref;
    const privateOutput=Object.prototype.hasOwnProperty.call(body,"private_material_ref");
    if (
      !profileOutput || typeof profileOutput !== "object" || Array.isArray(profileOutput) ||
      !validation || typeof validation !== "object" || Array.isArray(validation) ||
      typeof rawEvidenceRef !== "string" || (!privateOutput && !rawEvidenceRef.startsWith("actions://")) ||
      typeof validatorEvidenceRef !== "string" || (!privateOutput && !validatorEvidenceRef.startsWith("actions://"))
    ) return blocked("PROFILE_NATIVE_OUTPUT_SUBMISSION_INVALID", 400);

    if(privateOutput) {
      const read=await privateNativeMaterial(e,body,config,fetchFn,callerIdentity,temporaryReadToken);
      if(read.error || !read.result || read.ref?.kind!=="profile_output") return read.error??blocked("PRIVATE_NATIVE_OUTPUT_REFERENCE_INVALID");
      const raw=read.result.material;
      const candidate=e.target_path==="profiles/systemic_root_cause_repair_lf/SKILL.md"?raw.candidate:raw;
      if(rawEvidenceRef!==read.result.evidence_ref ||
         validatorEvidenceRef!==`supabase://public.lf_operation_execution_steps/${e.execution_id}/output_validate` ||
         !samePrivateValue(candidate,profileOutput)) return blocked("PRIVATE_NATIVE_OUTPUT_MATERIAL_MISMATCH");
    }
    const receipt = validation as Payload;
    const blockingCodes = receipt.blocking_codes;
    const validatorErrors = receipt.validator_errors;
    if (
      receipt.schema !== "PROFILE_OUTPUT_VALIDATION_RESULT_V1" ||
      receipt.status !== "CANDIDATE_OUTPUT_PARITY_OBSERVED" ||
      receipt.structural_check_executed !== true ||
      receipt.profile_validator_executed !== true ||
      receipt.source_readback_matched !== true ||
      receipt.independent_review_executed !== false ||
      receipt.provider_attested !== false ||
      receipt.admission_authorized !== false ||
      receipt.profile_write_authorized !== false ||
      receipt.runtime_activation_authorized !== false ||
      !Array.isArray(blockingCodes) || blockingCodes.length !== 0 ||
      !Array.isArray(validatorErrors) || validatorErrors.length !== 0 ||
      typeof receipt.raw_output_sha256 !== "string" ||
      !/^[0-9a-f]{64}$/.test(receipt.raw_output_sha256)
    ) return blocked("PROFILE_NATIVE_OUTPUT_VALIDATOR_RECEIPT_NOT_PASS", 409);

    const recorded = await rpc(config, fetchFn, "lf_profile_native_bridge_record_output_v1", {
      p_execution_id: e.execution_id,
      p_profile_output: profileOutput,
      p_validation: {
        valid: true,
        errors: validatorErrors,
        blocking_codes: blockingCodes,
        source_bound_validation: receipt,
      },
      p_raw_evidence_ref: rawEvidenceRef,
      p_validator_evidence_ref: validatorEvidenceRef,
      p_actor_execution_id: e.execution_id,
    });
    if (recorded.error) return recorded.error;
    if (recorded.result?.status !== "NATIVE_PRODUCER_VALIDATED") {
      return respond({
        outcome: "BLOCKED",
        phase: "OUTPUT_RECORD",
        code: recorded.result?.blocking_code ?? "PROFILE_NATIVE_OUTPUT_RECORD_REJECTED",
        execution_id: e.execution_id,
        profile_code: e.target_code,
        result: recorded.result,
      }, 409);
    }
    return respond({
      outcome: "CONTINUATION_REQUIRED",
      phase: "SEMANTIC_JUDGE_REQUIRED",
      code: null,
      execution_id: e.execution_id,
      profile_code: e.target_code,
      next_action: "PRODUCE_EVIDENCED_V3_AND_SUBMIT_GOVERNED_CONTINUATION",
      governed_continuation: {
        transport: "EXISTING_GITHUB_ISSUE_OIDC_EDGE",
        schema_version: "LF_PROFILE_NATIVE_RESUME_REQUEST_V1",
        payload_field: "semantic_judge_review",
        issue_label: "lf-profile-resume-governed",
        reuse_execution_id: true,
        owner_reauthorization_required: false,
        credential_route: "GITHUB_OIDC_TO_EDGE_ONLY",
        completion_status: "NOT_COMPLETE",
      },
      result: recorded.result,
    });
  }

  const status = String(result.status ?? "BLOCKED");
  if (status==="NATIVE_MODEL_INPUT_READY" && hasJitEkb)
    result=await readRequestedProfileEkb(e,result,jitEkbRefs as string[],config,fetchFn);
  if (status==="NATIVE_MODEL_INPUT_READY" && hasRules)
    result=await readRequestedRules(e,result,ruleRefs as string[],config,fetchFn);
  const expected = [
    "SCREEN_SELECTION_REQUIRED",
    "SKILL_RUNTIME_REQUIRED",
    "INPUT_GOVERNANCE_RUNTIME_REQUIRED",
    "NATIVE_MODEL_INPUT_READY",
    "HUMAN_DECISION_REQUIRED",
    "SCREEN_SELECTION_AMBIGUOUS",
    "SCREEN_SELECTION_NO_MATCH",
  ];
  const recognized = expected.includes(status);
  return respond({
    outcome: recognized ? "CONTINUATION_REQUIRED" : "BLOCKED",
    phase: status,
    code: recognized ? null : (result.blocking_code ?? "PROFILE_CONTINUATION_PREPARE_BLOCKED"),
    execution_id: e.execution_id,
    profile_code: e.target_code,
    next_action: result.next_action ?? null,
    result,
  }, recognized ? 200 : 409);
}

