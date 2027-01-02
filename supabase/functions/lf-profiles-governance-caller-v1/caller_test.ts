import "./profile_continuation_test.ts";
import { createHandler, OIDC_AUDIENCE, OIDC_ISSUER, type JwtPayload } from "./caller.ts";

function assert(condition: unknown, message = "assertion failed"): asserts condition {
  if (!condition) throw new Error(message);
}
function assertEquals(actual: unknown, expected: unknown, message = "values differ"): void {
  const a = JSON.stringify(actual);
  const e = JSON.stringify(expected);
  if (a !== e) throw new Error(`${message}: actual=${a} expected=${e}`);
}

const REPO = "cristhianlujan/claude-persona-lf-patch";
const REPO_ID = "1244397752";
const REF = "refs/heads/main";
const REUSABLE = `${REPO}/.github/workflows/lf-input-governance-recurate.yml@${REF}`;
const DISPATCH = `${REPO}/.github/workflows/lf-input-governance-recurate-dispatch.yml@${REF}`;
const LEGACY_REF = "refs/heads/governance/profiles-unblock-secure-caller-20260901";
const LEGACY_WORKFLOW_REF = `${REPO}/.github/workflows/lf-profiles-governance-caller.yml@${LEGACY_REF}`;
const SHA = "a".repeat(40);
const MOCK_JWKS = { kind: "mock-jwks" };
const SCREEN_IDS = [1, 2, 3, 5, 43, 51, 52, 53, 54, 55, 56, 57, 58];

const BASE_ENV: Record<string, string> = {
  SUPABASE_URL: "https://project.supabase.co",
  SUPABASE_SERVICE_ROLE_KEY: "service-role-test-key",
  LF_CALLER_REPOSITORY: REPO,
  LF_CALLER_REPOSITORY_ID: REPO_ID,
  LF_CALLER_RECURATION_REF: REF,
  LF_CALLER_RECURATION_WORKFLOW_REF: REUSABLE,
  LF_CALLER_RECURATION_DISPATCH_WORKFLOW_REF: DISPATCH,
  LF_CALLER_RECURATION_WORKFLOW_NAME: "LF Input Governance Recuration",
  LF_CALLER_INPUT_GOVERNANCE_SLUG: "input-governance-agent-v1",
  LF_CALLER_PROFILE_CREATOR_SLUG: "run-creacion-perfil-lf",
  LF_CALLER_RECURATION_TIMEOUT_MS: "149000",
  LF_CALLER_DEFAULT_TIMEOUT_MS: "120000",
};

const DISPATCH_CLAIMS: JwtPayload = {
  repository: REPO,
  repository_id: REPO_ID,
  ref: REF,
  job_workflow_ref: REUSABLE,
  workflow_ref: DISPATCH,
  event_name: "workflow_dispatch",
  run_id: "90001",
  workflow_sha: SHA,
};

const REUSABLE_PUSH_CLAIMS: JwtPayload = {
  repository: REPO,
  repository_id: REPO_ID,
  ref: REF,
  job_workflow_ref: REUSABLE,
  workflow_ref: REUSABLE,
  event_name: "push",
  run_id: "90002",
  workflow_sha: SHA,
};

const REUSABLE_CALL_CLAIMS: JwtPayload = {
  ...REUSABLE_PUSH_CLAIMS,
  event_name: "workflow_call",
  run_id: "90003",
};

const NATIVE_CONTINUATION_CLAIMS: JwtPayload = {
  repository: REPO,
  repository_id: REPO_ID,
  ref: REF,
  workflow_ref: `${REPO}/.github/workflows/lf-edge-deploy-credential-readback.yml@${REF}`,
  event_name: "workflow_dispatch",
  environment: "lf-edge-deploy",
  run_id: "9021",
  workflow_sha: SHA,
};

const LEGACY_CLAIMS: JwtPayload = {
  repository: REPO,
  repository_id: REPO_ID,
  ref: LEGACY_REF,
  workflow_ref: LEGACY_WORKFLOW_REF,
  workflow: "LF Profiles Governance Caller",
  event_name: "push",
  run_id: "90004",
  workflow_sha: SHA,
};

function goodAllowlist(): Record<string, unknown> {
  return {
    schema_version: "lf-input-gov-recuration-allowlist/v1",
    rule_id: 661,
    codigo: "INPUT-GOV-RECURATION-AUTHORIZED-SCREENS-001",
    estado: "VIGENTE",
    valor_config: {
      contract_version: "1.0.0",
      screen_ids: [...SCREEN_IDS],
      authorized_screen_count: 13,
      caller_usage: "ALLOWLIST_FOR_GOVERNED_RECURATION",
      fail_closed: true,
    },
    updated_at: "2026-10-01T23:04:10.277265+00:00",
    observed_at: "2026-10-02T17:30:00.000000+00:00",
  };
}

type HarnessOptions = {
  phraseBusiness?: string;
  admittedBusiness?: string;
  env?: Record<string, string>;
  claims?: JwtPayload;
  allowlistStatus?: number;
  allowlistPayload?: unknown;
  inputStatus?: string;
  runtimeDirectStatus?: string;
  runtimeResultOverrides?: Record<string, unknown>;
  runtimeHttpStatus?: number;
  runtimeFindings?: Array<Record<string, unknown>>;
  runtimeResultPantallaId?: number;
  runtimeTicketAuthorized?: boolean;
  agentRequiresTicket?: boolean;
  executionOverrides?: Record<string, unknown>;
  nativePrepareStatus?: string;
  selectionAccepted?: boolean;
};

function harness(options: HarnessOptions = {}) {
  const env = { ...BASE_ENV, ...(options.env ?? {}) };
  let claims = options.claims ?? DISPATCH_CLAIMS;
  let allowlistStatus = options.allowlistStatus ?? 200;
  let allowlistPayload: unknown = options.allowlistPayload ?? goodAllowlist();
  let inputStatus = options.inputStatus ?? "READY";
  let runtimeTicketAuthorized = options.runtimeTicketAuthorized ?? true;
  let nativePrepareStatus = options.nativePrepareStatus ?? "SCREEN_SELECTION_REQUIRED";
  let selectionAccepted = options.selectionAccepted ?? true;
  const executionOverrides = options.executionOverrides ?? {};
  const calls: Array<{ url: string; init?: RequestInit; body?: Record<string, unknown> }> = [];
  const queued = new Map<number,{pantalla_id:number;consumer:string;run_id:string}>();

  const handler = createHandler({
    getEnv: (name) => env[name],
    jwks: MOCK_JWKS,
    jwtVerifyFn: async (token, jwks, verifyOptions) => {
      assertEquals(token, "mock-token", "JWT token mismatch");
      assert(jwks === MOCK_JWKS, "JWKS mock was not propagated");
      assertEquals(verifyOptions, { issuer: OIDC_ISSUER, audience: OIDC_AUDIENCE, algorithms: ["RS256"] }, "JWT verify options mismatch");
      return { payload: claims };
    },
    fetchFn: async (input, init) => {
      const url = String(input);
      let body: Record<string, unknown> | undefined;
      if (typeof init?.body === "string" && init.body && init.body !== "{}") body = JSON.parse(init.body);
      calls.push({ url, init, body });
      if (url.endsWith("/rest/v1/rpc/lf_input_gov_recuration_allowlist_v1")) {
        return new Response(JSON.stringify(allowlistPayload), { status: allowlistStatus, headers: { "content-type": "application/json" } });
      }
      if (url.endsWith("/rest/v1/rpc/fn_input_governance_queue_submit_oidc_v1")) {
        assertEquals(body?.p_oidc_run_id, String(claims.run_id));
        const id = 10000 + Number(body?.p_pantalla_id);
        queued.set(id,{pantalla_id:Number(body?.p_pantalla_id),consumer:String(body?.p_consumer),run_id:String(body?.p_oidc_run_id)});
        return new Response(JSON.stringify({request_id:id}),{status:200});
      }
      if (url.endsWith("/rest/v1/rpc/fn_input_governance_queue_poll_oidc_v1")) {
        const q = queued.get(Number(body?.p_request_id));
        assert(q && q.run_id === body?.p_oidc_run_id,"queue must be bound to same run");
        return new Response(JSON.stringify({queue_status:"DONE",status:inputStatus,run_id:10000+q.pantalla_id,result:{pantalla_id:q.pantalla_id,consumer:q.consumer,status:inputStatus},step_count:1}),{status:200});
      }
      if (url.endsWith("/rest/v1/rpc/lf_profile_execution_plan_for_run_v1")) {
        return new Response(JSON.stringify({status:"READY",operation_code:"EJECUCION_PERFIL_LF",profile_code:"PERFIL-UX-DESIGN-LF",
          steps:Array.from({length:11},(_,step_order)=>({step_order,step_id:"fixture_"+step_order})),skills:[]}),{status:200});
      }
      if (url.endsWith("/rest/v1/rpc/lf_profile_input_governance_runtime_ticket_consume_v1")) {
        return new Response(JSON.stringify(runtimeTicketAuthorized
          ? { authorized: true, execution_id: body?.p_execution_id, pantalla_id: body?.p_pantalla_id, consumer: "CONTEXT_PACK" }
          : { authorized: false, code: "PROFILE_IG_RUNTIME_TICKET_INVALID_OR_EXPIRED" }
        ), { status: 200, headers: { "content-type": "application/json" } });
      }
      if (url.endsWith("/functions/v1/input-governance-agent-v1")) {
        if (options.agentRequiresTicket === true &&
            !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(String(body?.ticket ?? ""))) {
          return new Response(JSON.stringify({ error: "IG_PROFILE_TICKET_REQUIRED" }), { status: 403 });
        }
        const id = Number(body?.pantalla_id ?? 0);
        return new Response(JSON.stringify({ ...(options.runtimeDirectStatus ? {status:options.runtimeDirectStatus} : {}), result: { status: inputStatus, run_id: 10000 + id,
          pantalla_id:options.runtimeResultPantallaId ?? id,
          consumer:"CONTEXT_PACK",execution_mode:"REUSE_COMPLETED_CURRENT_RUN",
          generated_at:new Date().toISOString(),
          ...(options.runtimeResultOverrides ?? {}),
          findings:options.runtimeFindings ?? [] } }), { status: options.runtimeHttpStatus ?? 200 });
      }
      if (url.includes("/rest/v1/lf_operation_execution?")) {
        const executionId = decodeURIComponent(url.split("execution_id=eq.")[1]?.split("&")[0] ?? "");
        return new Response(JSON.stringify([{
          execution_id: executionId,
          status: "IN_PROGRESS",
          operation_code: "EJECUCION_PERFIL_LF",
          target_type: "PERFIL",
          target_code: "PERFIL-UX-DESIGN-LF",
          target_repo: REPO,
          target_path: "profiles/ux_design_lf/SKILL.md",
          manifest: {
            executor_mode: "GPT_NATIVE",
            executor_provider: "OPENAI_CHATGPT_NATIVE",
            read_only: true,
            no_write: true,
            governed_repair_write: false,
            router_profile_handoff: {
              profile_code: "PERFIL-UX-DESIGN-LF",
              router_authorization_receipt: {
                profile_code: "PERFIL-UX-DESIGN-LF",
                profile_execution_allowed: true,
                effect_authority: false,
              },
            },
          },
          ...executionOverrides,
        }]), { status: 200 });
      }
      if (url.endsWith("/rest/v1/rpc/lf_profile_native_bridge_prepare_v1")) {
        return new Response(JSON.stringify({
          status: nativePrepareStatus,
          execution_id: body?.p_execution_id,
          next_action: nativePrepareStatus === "SCREEN_SELECTION_REQUIRED"
            ? "SUBMIT_SCREEN_SELECTION_AND_RETRY_SAME_NATIVE_BRIDGE_PREPARE"
            : "EXECUTE_PROFILE_IN_CURRENT_GPT_NATIVE_CONTEXT",
        }), { status: 200 });
      }
      if (url.endsWith("/rest/v1/rpc/lf_profile_screen_selector_semantic_submit_v1")) {
        if (selectionAccepted) nativePrepareStatus = "NATIVE_MODEL_INPUT_READY";
        return new Response(JSON.stringify({ status: selectionAccepted ? "BOUND" : "BLOCKED" }), { status: 200 });
      }
      if (options.phraseBusiness && url.endsWith("/lf_router_pipeline_context_begin_v2")) {
        return Response.json({status:"STAGE1_REQUIRED", context_token:"stage"});
      }
      if (options.phraseBusiness && url.endsWith("/lf_router_pipeline_context_stage1_submit_v2")) {
        return Response.json({status:"NEXT_TRANSITION_READY", context_token:"next",
          stage1_validation:{valid:options.phraseBusiness !== "DISABLED"}});
      }
      if (options.phraseBusiness && url.endsWith("/lf_router_pipeline_context_profile_semantic_submit_v2")) {
        return Response.json({schema_version:"LF_ROUTER_EXECUTION_PIPELINE_V1",
          status:"GATE2_DERIVED_PENDING_GOVERNED_ADMISSION", transport_mode:"CONTEXT_TRANSPORT",
          stage1_payload:{negocio_codigo:options.phraseBusiness},
          semantic_validation:{status:"VALID", selected_profile_code:"PERFIL-UX-DESIGN-LF"}});
      }
      if (url.endsWith("/rest/v1/rpc/lf_router_pipeline_context_profile_admit_v2")) {
        return new Response(JSON.stringify({
          status: "PROFILE_HANDOFF_READY", write_performed: false, execution_id: null,
          profile_code: "PERFIL-UX-DESIGN-LF", executor_mode: body?.p_executor_mode,
          router_profile_handoff: {
            schema_version: "LF_ROUTER_PROFILE_EXECUTION_HANDOFF_V1",
            operation_code: "EJECUCION_PERFIL_LF",
            effect_authority: false, profile_code: "PERFIL-UX-DESIGN-LF",
            request_sha256: "a".repeat(64), fingerprint_sha256: "b".repeat(64),
            channel: "PRODUCTO", business: options.admittedBusiness ?? "LF",
          },
          next_action: "EJECUCION_PERFIL_LF_BEGIN_REQUIRED",
        }), { status: 200 });
      }
      if (url.includes("/rest/v1/lf_activos?codigo_activo=eq.")) {
        return new Response(JSON.stringify([{
          codigo_activo: "PERFIL-UX-DESIGN-LF",
          metadata: { entrypoint_path: "profiles/ux_design_lf/SKILL.md" },
          ruta_esperada: "profiles/ux_design_lf",
        }]), { status: 200 });
      }
      if (url.endsWith("/rest/v1/rpc/lf_profile_execution_begin_from_handoff_v1")) {
        return new Response(JSON.stringify({
          status: "READY", init_materialized: true,
          execution_id: body?.p_execution_id,
          next_step: "profile_resolve",
        }), { status: 200 });
      }
      if (url.endsWith("/rest/v1/rpc/lf_saly_p5_state_v1")) {
        return new Response(JSON.stringify({ outcome: "OK", execution_id: body?.p_execution_id, status: "IN_PROGRESS",
          checkpoint_seq: 1, checkpoint_payload: { next_stage: "COPY" } }), { status: 200 });
      }
      if (url.endsWith("/functions/v1/run-creacion-perfil-lf")) {
        return new Response(JSON.stringify({ outcome: "INITIALIZED" }), { status: 200 });
      }
      return new Response(JSON.stringify({ error: "unexpected url" }), { status: 404 });
    },
  });

  return {
    env,
    calls,
    handler,
    setClaims(value: JwtPayload) { claims = value; },
    setAllowlist(status: number, payload: unknown) { allowlistStatus = status; allowlistPayload = payload; },
    setInputStatus(value: string) { inputStatus = value; },
    setRuntimeTicketAuthorized(value: boolean) { runtimeTicketAuthorized = value; },
  };
}

async function invoke(h: ReturnType<typeof harness>, body: Record<string, unknown>) {
  const response = await h.handler(new Request("https://caller.test", {
    method: "POST",
    headers: { authorization: "Bearer mock-token", "content-type": "application/json" },
    body: JSON.stringify(body),
  }));
  const payload = await response.json();
  return { response, payload };
}

async function invokeRuntime(
  h: ReturnType<typeof harness>,
  body: Record<string, unknown>,
  ticket = "11111111-2222-4333-8444-555555555555",
) {
  const response = await h.handler(new Request("https://caller.test", {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "x-lf-profile-runtime-ticket": ticket,
    },
    body: JSON.stringify(body),
  }));
  const payload = await response.json();
  return { response, payload };
}

function recurationBody(id: number): Record<string, unknown> {
  return { action: "input_readiness_recurate_v1", pantalla_id: id };
}

function contextPackBody(id: number): Record<string, unknown> {
  return { action: "input_readiness_context_pack_v1", pantalla_id: id };
}

Deno.test("positive: exact workflow_dispatch identity from main", async () => {
  const h = harness();
  const { response, payload } = await invoke(h, recurationBody(1));
  assertEquals(response.status, 200);
  assertEquals(payload.outcome, "TERMINAL");
  assertEquals(payload.caller.method, "GITHUB_ACTIONS_OIDC_INPUT_GOV_RECURATION_DISPATCH_V1");
  assertEquals(payload.caller.workflow_ref, DISPATCH);
  assertEquals(payload.caller.workflow_name, "LF Input Governance Recuration");
  assertEquals(payload.caller.recuration_rule_id, 661);
  assertEquals(payload.caller.recuration_rule_observed_at, "2026-10-02T17:30:00.000000+00:00");
  assertEquals(h.calls[0].url, "https://project.supabase.co/rest/v1/rpc/lf_input_gov_recuration_allowlist_v1");
  const headers = new Headers(h.calls[0].init?.headers);
  assertEquals(headers.get("apikey"), BASE_ENV.SUPABASE_SERVICE_ROLE_KEY);
  assertEquals(headers.get("authorization"), `Bearer ${BASE_ENV.SUPABASE_SERVICE_ROLE_KEY}`);
  assertEquals(h.calls[0].init?.body, "{}");
});

Deno.test("CONTEXT_PACK: dispatch OIDC without bound profile ticket fails before Edge", async () => {
  const h = harness();
  const { response, payload } = await invoke(h, contextPackBody(51));
  assertEquals(response.status, 400);
  assertEquals(payload.code,"IG_TRANSPORT_REQUIRED_FIELD_INVALID");
  assertEquals(payload.field,"ticket");
  assertEquals(h.calls.filter(c=>c.url.includes("fn_input_governance_queue_")).length,0);
  assertEquals(h.calls.filter(c=>c.url.endsWith("/functions/v1/input-governance-agent-v1")).length,0);
});

Deno.test("CONTEXT_PACK continuation: bound profile ticket preserves Validator resume and no queue", async () => {
  const h = harness({inputStatus:"VALIDATOR_RESUME_REQUIRED",agentRequiresTicket:true});
  const {response,payload}=await invokeRuntime(h,{action:"input_readiness_context_pack_runtime_v1",
    execution_id:"EXEC-PROFILE-RUNTIME-11111111-2222-3333-4444-555555555555",pantalla_id:51});
  assertEquals(response.status,202);
  assertEquals(payload.outcome,"CONTINUATION_REQUIRED");
  assertEquals(payload.code,"IG_CONTEXT_PACK_VALIDATOR_RESUME_REQUIRED");
  assertEquals(payload.consumer,"CONTEXT_PACK");
  assertEquals(payload.transport,"DIRECT_EDGE_INVOCATION");
  assertEquals(payload.queue_required,false);
  assertEquals(payload.polling_required,false);
  assertEquals(h.calls.filter(c=>c.url.includes("fn_input_governance_queue_")).length,0);
  assertEquals(h.calls.filter(c=>c.url.endsWith("/functions/v1/input-governance-agent-v1")).length,1);
});

Deno.test("positive profile runtime ticket: same EJECUCION_PERFIL_LF invokes CONTEXT_PACK without OIDC", async () => {
  const h = harness({ agentRequiresTicket: true });
  const { response, payload } = await invokeRuntime(h, {
    action: "input_readiness_context_pack_runtime_v1",
    execution_id: "EXEC-PROFILE-RUNTIME-11111111-2222-3333-4444-555555555555",
    pantalla_id: 51,
  });
  assertEquals(response.status, 200);
  assertEquals(payload.outcome, "TERMINAL");
  assertEquals(payload.consumer, "CONTEXT_PACK");
  assertEquals(payload.pantalla_id, 51);
  assertEquals(payload.caller.method, "EJECUCION_PERFIL_LF_RUNTIME_TICKET_V1");
  assertEquals(payload.caller.router_reentry, false);
  assertEquals(payload.queue_required, false);
  assertEquals(payload.polling_required, false);
  const ticketCalls = h.calls.filter((c) => c.url.endsWith("/rest/v1/rpc/lf_profile_input_governance_runtime_ticket_consume_v1"));
  assertEquals(ticketCalls.length, 1);
  assertEquals(ticketCalls[0].body?.p_execution_id, "EXEC-PROFILE-RUNTIME-11111111-2222-3333-4444-555555555555");
  assertEquals(ticketCalls[0].body?.p_pantalla_id, 51);
  assertEquals(ticketCalls[0].body?.p_consumer, "CONTEXT_PACK");
  const edgeCalls = h.calls.filter((c) => c.url.endsWith("/functions/v1/input-governance-agent-v1"));
  assertEquals(edgeCalls.length, 1);
  assertEquals(edgeCalls[0].body, {
    pantalla_id: 51, consumer: "CONTEXT_PACK",
    ticket: "11111111-2222-4333-8444-555555555555",
  });
});

Deno.test("negative: legacy OIDC CONTEXT_PACK cannot bypass deployed Agent profile-ticket requirement", async () => {
  const h = harness({ agentRequiresTicket: true });
  const { response, payload } = await invoke(h, contextPackBody(51));
  assertEquals(response.status, 400);
  assertEquals(payload.outcome, "BLOCKED");
  assertEquals(payload.code,"IG_TRANSPORT_REQUIRED_FIELD_INVALID");
  assertEquals(payload.field,"ticket");
  assertEquals(h.calls.filter(c=>c.url.endsWith("/functions/v1/input-governance-agent-v1")).length,0);
});

Deno.test("negative profile runtime ticket: invalid or expired ticket fails before IG Edge", async () => {
  const h = harness({ runtimeTicketAuthorized: false });
  const { response, payload } = await invokeRuntime(h, {
    action: "input_readiness_context_pack_runtime_v1",
    execution_id: "EXEC-PROFILE-RUNTIME-11111111-2222-3333-4444-555555555555",
    pantalla_id: 51,
  });
  assertEquals(response.status, 403);
  assertEquals(payload.code, "PROFILE_IG_RUNTIME_TICKET_INVALID_OR_EXPIRED");
  assertEquals(h.calls.filter((c) => c.url.endsWith("/functions/v1/input-governance-agent-v1")).length, 0);
});

Deno.test("profile runtime ticket continuation stays direct and queue-free", async () => {
  const h = harness({ inputStatus: "VALIDATOR_RESUME_REQUIRED" });
  const { response, payload } = await invokeRuntime(h, {
    action: "input_readiness_context_pack_runtime_v1",
    execution_id: "EXEC-PROFILE-RUNTIME-11111111-2222-3333-4444-555555555555",
    pantalla_id: 51,
  });
  assertEquals(response.status, 202);
  assertEquals(payload.outcome, "CONTINUATION_REQUIRED");
  assertEquals(payload.code, "IG_CONTEXT_PACK_VALIDATOR_RESUME_REQUIRED");
  assertEquals(payload.queue_required, false);
  assertEquals(payload.polling_required, false);
  assertEquals(h.calls.filter((c) => c.url.includes("fn_input_governance_queue_")).length, 0);
});

Deno.test("negative CONTEXT_PACK: reusable push identity cannot invoke profile context", async () => {
  const h = harness({ claims: REUSABLE_PUSH_CLAIMS });
  const { response, payload } = await invoke(h, contextPackBody(51));
  assertEquals(response.status, 403);
  assertEquals(payload.code, "CONTEXT_PACK_EXACT_DISPATCH_OIDC_IDENTITY_REQUIRED");
  assertEquals(h.calls.length, 0);
});


for (const [eventName, claims] of [["push", REUSABLE_PUSH_CLAIMS], ["workflow_call", REUSABLE_CALL_CLAIMS]] as const) {
  Deno.test(`positive parity: reusable ${eventName} identity remains accepted`, async () => {
    const h = harness({ claims });
    const { response, payload } = await invoke(h, recurationBody(2));
    assertEquals(response.status, 200);
    assertEquals(payload.caller.method, "GITHUB_ACTIONS_OIDC_INPUT_GOV_RECURATION_REUSABLE_V1");
    assertEquals(payload.caller.workflow_ref, REUSABLE);
  });
}

Deno.test("positive parity: legacy identity remains accepted", async () => {
  const h = harness({ claims: LEGACY_CLAIMS });
  const { response, payload } = await invoke(h, { action: "input_readiness_screen_v1", codigo: "ONB_002" });
  assertEquals(response.status, 200);
  assertEquals(payload.outcome, "READY");
  assertEquals(payload.caller.method, "GITHUB_ACTIONS_OIDC_EXACT_PROFILE_GOV_V1");
  assertEquals(payload.caller.workflow_ref, LEGACY_WORKFLOW_REF);
});

for (const id of SCREEN_IDS) {
  Deno.test(`positive allowlist: authorized screen ${id}${id === 55 ? " (TRACEABILITY_ONLY but recurable)" : ""}`, async () => {
    const h = harness();
    const { response, payload } = await invoke(h, recurationBody(id));
    assertEquals(response.status, 200);
    assertEquals(payload.pantalla_id, id);
    assertEquals(payload.consumer, "STORY_CREATOR");
    assertEquals(payload.caller.recuration_rule_id, 661);
    assertEquals(h.calls.filter((c) => c.url.includes("/rest/v1/rpc/")).length, 3);
    assertEquals(h.calls.filter((c) => c.url.includes("/functions/v1/input-governance-agent-v1")).length, 0);
    assertEquals(h.calls[1].body,{p_pantalla_id:id,p_consumer:"STORY_CREATOR",p_oidc_run_id:DISPATCH_CLAIMS.run_id});
    assertEquals(h.calls[2].body,{p_request_id:10000+id,p_oidc_run_id:DISPATCH_CLAIMS.run_id});
  });
}

const identityNegatives: Array<[string, JwtPayload, string]> = [
  ["dispatch from another branch", { ...DISPATCH_CLAIMS, ref: "refs/heads/feature" }, "OIDC_WORKFLOW_IDENTITY_MISMATCH"],
  ["dispatch with other workflow_ref", { ...DISPATCH_CLAIMS, workflow_ref: `${REPO}/.github/workflows/other.yml@${REF}` }, "OIDC_WORKFLOW_IDENTITY_MISMATCH"],
  ["dispatch with other job_workflow_ref", { ...DISPATCH_CLAIMS, job_workflow_ref: `${REPO}/.github/workflows/other.yml@${REF}` }, "OIDC_WORKFLOW_IDENTITY_MISMATCH"],
  ["dispatch with other repository_id", { ...DISPATCH_CLAIMS, repository_id: "999" }, "OIDC_REPOSITORY_MISMATCH"],
  ["bootstrap identity", { ...DISPATCH_CLAIMS, event_name: "push", workflow_ref: `${REPO}/.github/workflows/lf-bootstrap-reproducibility.yml@${REF}`, job_workflow_ref: "" }, "OIDC_WORKFLOW_IDENTITY_MISMATCH"],
];
for (const [name, claims, code] of identityNegatives) {
  Deno.test(`negative identity: ${name}`, async () => {
    const h = harness({ claims });
    const { response, payload } = await invoke(h, recurationBody(1));
    assertEquals(response.status, 401);
    assertEquals(payload.code, code);
    assertEquals(h.calls.length, 0, "identity rejection must happen before fetch");
  });
}

Deno.test("negative: screen outside rule is blocked without target Edge call", async () => {
  const h = harness();
  const { response, payload } = await invoke(h, recurationBody(999));
  assertEquals(response.status, 400);
  assertEquals(payload.code, "RECURATION_SCREEN_NOT_ALLOWED");
  assertEquals(payload.caller.recuration_rule_id, 661);
  assertEquals(h.calls.filter((c) => c.url.includes("/rest/v1/rpc/")).length, 1);
  assertEquals(h.calls.filter((c) => c.url.includes("/functions/v1/")).length, 0);
});

for (const status of [401, 500]) {
  Deno.test(`negative allowlist RPC: HTTP ${status} fails closed before target Edge`, async () => {
    const h = harness({ allowlistStatus: status });
    const { response, payload } = await invoke(h, recurationBody(1));
    assertEquals(response.status, 502);
    assertEquals(payload.code, "RECURATION_ALLOWLIST_RPC_HTTP_ERROR");
    assertEquals(payload.rpc_status, status);
    assertEquals(h.calls.filter((c) => c.url.includes("/functions/v1/")).length, 0);
  });
}

type RuleMutation = [string, (rule: Record<string, unknown>) => void, string];
const ruleMutations: RuleMutation[] = [
  ["schema_version", (r) => { r.schema_version = "wrong"; }, "RECURATION_ALLOWLIST_SCHEMA_VERSION_INVALID"],
  ["rule_id", (r) => { r.rule_id = 662; }, "RECURATION_ALLOWLIST_RULE_ID_INVALID"],
  ["estado", (r) => { r.estado = "BORRADOR"; }, "RECURATION_ALLOWLIST_STATE_INVALID"],
  ["observed_at", (r) => { r.observed_at = ""; }, "RECURATION_ALLOWLIST_OBSERVED_AT_INVALID"],
  ["valor_config", (r) => { r.valor_config = null; }, "RECURATION_ALLOWLIST_CONFIG_INVALID"],
  ["fail_closed", (r) => { (r.valor_config as Record<string, unknown>).fail_closed = false; }, "RECURATION_ALLOWLIST_FAIL_CLOSED_INVALID"],
  ["contract_version", (r) => { (r.valor_config as Record<string, unknown>).contract_version = "2.0.0"; }, "RECURATION_ALLOWLIST_CONTRACT_VERSION_INVALID"],
  ["caller_usage", (r) => { (r.valor_config as Record<string, unknown>).caller_usage = "OTHER"; }, "RECURATION_ALLOWLIST_CALLER_USAGE_INVALID"],
  ["screen_ids not array", (r) => { (r.valor_config as Record<string, unknown>).screen_ids = "1,2"; }, "RECURATION_ALLOWLIST_SCREEN_IDS_INVALID"],
  ["screen_ids non-integer", (r) => { (r.valor_config as Record<string, unknown>).screen_ids = [1, "2"]; }, "RECURATION_ALLOWLIST_SCREEN_IDS_INVALID"],
  ["screen_ids duplicated", (r) => { (r.valor_config as Record<string, unknown>).screen_ids = [1, 1]; (r.valor_config as Record<string, unknown>).authorized_screen_count = 2; }, "RECURATION_ALLOWLIST_SCREEN_IDS_DUPLICATED"],
  ["authorized_screen_count invalid", (r) => { (r.valor_config as Record<string, unknown>).authorized_screen_count = "13"; }, "RECURATION_ALLOWLIST_AUTHORIZED_COUNT_INVALID"],
  ["count inconsistent", (r) => { (r.valor_config as Record<string, unknown>).authorized_screen_count = 12; }, "RECURATION_ALLOWLIST_COUNT_MISMATCH"],
];
for (const [name, mutate, code] of ruleMutations) {
  Deno.test(`negative allowlist field: ${name}`, async () => {
    const rule = goodAllowlist();
    mutate(rule);
    const h = harness({ allowlistPayload: rule });
    const { response, payload } = await invoke(h, recurationBody(1));
    assertEquals(response.status, 409);
    assertEquals(payload.code, code);
    assertEquals(h.calls.filter((c) => c.url.includes("/functions/v1/")).length, 0, "invalid authority must not call target Edge");
  });
}

const lfEnvVars = [
  "LF_CALLER_REPOSITORY",
  "LF_CALLER_REPOSITORY_ID",
  "LF_CALLER_RECURATION_REF",
  "LF_CALLER_RECURATION_WORKFLOW_REF",
  "LF_CALLER_RECURATION_DISPATCH_WORKFLOW_REF",
  "LF_CALLER_RECURATION_WORKFLOW_NAME",
  "LF_CALLER_INPUT_GOVERNANCE_SLUG",
  "LF_CALLER_PROFILE_CREATOR_SLUG",
  "LF_CALLER_RECURATION_TIMEOUT_MS",
  "LF_CALLER_DEFAULT_TIMEOUT_MS",
] as const;

const invalidEnv: Record<(typeof lfEnvVars)[number], string> = {
  LF_CALLER_REPOSITORY: "not-a-repository",
  LF_CALLER_REPOSITORY_ID: "abc",
  LF_CALLER_RECURATION_REF: "main",
  LF_CALLER_RECURATION_WORKFLOW_REF: "bad",
  LF_CALLER_RECURATION_DISPATCH_WORKFLOW_REF: "bad",
  LF_CALLER_RECURATION_WORKFLOW_NAME: "x".repeat(201),
  LF_CALLER_INPUT_GOVERNANCE_SLUG: "BAD_SLUG",
  LF_CALLER_PROFILE_CREATOR_SLUG: "BAD_SLUG",
  LF_CALLER_RECURATION_TIMEOUT_MS: "149001",
  LF_CALLER_DEFAULT_TIMEOUT_MS: "not-a-number",
};

for (const name of lfEnvVars) {
  Deno.test(`negative config: missing ${name} fails closed`, async () => {
    const h = harness();
    delete h.env[name];
    const { response, payload } = await invoke(h, recurationBody(1));
    assertEquals(response.status, 500);
    assertEquals(payload.code, `CONFIG_${name}_MISSING`);
    assertEquals(h.calls.length, 0);
  });
  Deno.test(`negative config: invalid ${name} fails closed`, async () => {
    const h = harness();
    h.env[name] = invalidEnv[name];
    const { response, payload } = await invoke(h, recurationBody(1));
    assertEquals(response.status, 500);
    assertEquals(payload.code, `CONFIG_${name}_INVALID`);
    assertEquals(h.calls.length, 0);
  });
}

Deno.test("negative scope: recuration action with legacy identity is rejected", async () => {
  const h = harness({ claims: LEGACY_CLAIMS });
  const { response, payload } = await invoke(h, recurationBody(1));
  assertEquals(response.status, 403);
  assertEquals(payload.code, "RECURATION_CALLER_IDENTITY_REQUIRED");
  assertEquals(h.calls.length, 0);
});

Deno.test("parity v7: legacy single-screen response shape and STORY_CREATOR consumer", async () => {
  const h = harness({ claims: LEGACY_CLAIMS });
  const { response, payload } = await invoke(h, { action: "input_readiness_screen_v1", codigo: "ONB_002" });
  assertEquals(response.status, 200);
  assertEquals(payload.outcome, "READY");
  assertEquals(payload.required_count, 1);
  assertEquals(payload.ready_count, 1);
  assertEquals(payload.result.consumer, "STORY_CREATOR");
  assertEquals(h.calls[0].body, {p_pantalla_id:2,p_consumer:"STORY_CREATOR",p_oidc_run_id:LEGACY_CLAIMS.run_id});
  assertEquals(h.calls[1].body,{p_request_id:10002,p_oidc_run_id:LEGACY_CLAIMS.run_id});
});

Deno.test("parity v7: pilot response remains four governed screens", async () => {
  const h = harness({ claims: LEGACY_CLAIMS });
  const { response, payload } = await invoke(h, { action: "input_readiness_pilot_v1" });
  assertEquals(response.status, 200);
  assertEquals(payload.outcome, "READY");
  assertEquals(payload.required_count, 4);
  assertEquals(payload.ready_count, 4);
  assertEquals(payload.results.map((r: Record<string, unknown>) => r.pantalla_id), [2, 3, 57, 5]);
  assertEquals(h.calls.filter(c=>c.url.endsWith("fn_input_governance_queue_submit_oidc_v1")).map(c=>c.body?.p_consumer),Array(4).fill("STORY_CREATOR"));
  assertEquals(h.calls.filter(c=>c.url.endsWith("fn_input_governance_queue_poll_oidc_v1")).length,4);
});

Deno.test("parity v7: B2B 402 response keeps MANUAL consumer", async () => {
  const h = harness({ claims: LEGACY_CLAIMS });
  const { response, payload } = await invoke(h, { action: "input_readiness_b2b_402_v1", codigo: "B2B-CARGA-001" });
  assertEquals(response.status, 200);
  assertEquals(payload.outcome, "READY");
  assertEquals(payload.scope, "LF_EMPRESA_ISSUE_402");
  assertEquals(payload.result.consumer, "MANUAL");
  assertEquals(h.calls[0].body,{p_pantalla_id:43,p_consumer:"MANUAL",p_oidc_run_id:LEGACY_CLAIMS.run_id});
  assertEquals(h.calls[1].body,{p_request_id:10043,p_oidc_run_id:LEGACY_CLAIMS.run_id});
});

Deno.test("CP2: legacy OIDC identity cannot invoke Edge preflight", async () => {
  const h = harness({ claims: LEGACY_CLAIMS });
  const { response, payload } = await invoke(h, {action:"ig_m105_cp2_edge_preflight_v1"});
  assertEquals(response.status,403);
  assertEquals(payload.code,"CP2_EXACT_DISPATCH_OIDC_IDENTITY_REQUIRED");
  assertEquals(h.calls.length,0);
});

Deno.test("CP2: reusable push OIDC identity cannot invoke Edge execution", async () => {
  const h = harness({ claims: REUSABLE_PUSH_CLAIMS });
  const { response, payload } = await invoke(h, {
     action:"ig_m105_cp2_edge_screen_v1",pantalla_id:58
  });
  assertEquals(response.status,403);
  assertEquals(payload.code,"CP2_EXACT_DISPATCH_OIDC_IDENTITY_REQUIRED");
  assertEquals(h.calls.length,0);
});

Deno.test("Router is derivation only: no direct call or intermediary starts a profile", async () => {
  for (const claims of [LEGACY_CLAIMS, NATIVE_CONTINUATION_CLAIMS]) {
    for (const action of ["router_profile_admit_context_v2", "profile_execution_begin_from_router_context_v1"]) {
      const h = harness({claims});
      const {response, payload} = await invoke(h, {action,
        context: {schema_version:"LF_ROUTER_EXECUTION_PIPELINE_V1",
          status:"GATE2_DERIVED_PENDING_GOVERNED_ADMISSION",
          transport_mode:"CONTEXT_TRANSPORT"},
        executor_mode:"GPT_NATIVE"});
      assertEquals(response.status, 410);
      assertEquals(payload.code, "ROUTER_PROFILE_DIRECT_OR_INTERMEDIATE_CALL_RETIRED");
      assertEquals(h.calls.length, 0);
    }
  }
});

Deno.test("CP2: phrase business follows request through Gate2 and admission before any write", async () => {
  for (const [business, gate, admitted, status] of [
    ["LF","LF","LF",200], ["SALY","SALY","SALY",200], ["OTHER","OTHER","OTHER",200],
    ["SALY","LF","LF",409], ["LF","LF","SALY",409], ["SALY","LF","SALY",409],
    ["DISABLED","DISABLED","DISABLED",409], [" ","LF","LF",400],
  ] as const) {
    const h = harness({claims:NATIVE_CONTINUATION_CLAIMS, phraseBusiness:gate, admittedBusiness:admitted});
    const text = "Revisar el portal de " + business;
    const stage = {schema_version:"LF_ROUTER_STAGE1_V2", texto_original:text,
      downstream_execution_allowed:false, es_operacion:true, negocio_codigo:business};
    const {response} = await invoke(h, {action:"profile_native_begin_from_phrase_v1",
      request_text:text, stage1_decision:stage, executor_mode:"CLAUDE_NATIVE",
      profile_semantic_decision:{decision:"SELECTED",selected_profile_code:"PERFIL-UX-DESIGN-LF"}});
    assertEquals(response.status,status);
    const writes = h.calls.filter(c=>c.url.endsWith("/lf_profile_execution_begin_from_handoff_v1"));
    assertEquals(writes.length,status===200 ? 1 : 0);
    if (status===200) {
      assertEquals(h.calls.find(c=>c.url.endsWith("/lf_router_pipeline_context_stage1_submit_v2"))?.body?.p_stage1,stage);
      assertEquals((writes[0].body?.p_handoff as Record<string,unknown>).business,business);
    }
  }
});

Deno.test("CP2: selected profile owns BEGIN and Edge uses existing canonical service-role writer", async () => {
  const h = harness({ claims: NATIVE_CONTINUATION_CLAIMS });
  const context = {
    schema_version:"LF_ROUTER_EXECUTION_PIPELINE_V1",
    status:"GATE2_DERIVED_PENDING_GOVERNED_ADMISSION",
    transport_mode:"CONTEXT_TRANSPORT",
    stage1_payload: { canal_candidato:"PRODUCTO", negocio_codigo:"LF",
      alcance:{target_type:"PANTALLA"} },
    after_selection_result: { gate2_request:{schema_version:"LF_ROUTER_PROFILE_GATE2_REQUEST_V1"} },
    gate2_derivation:{gate2_result:{decision:"RESOLVED"}},
  };
  const {response,payload} = await invoke(h, {
    action:"profile_native_begin_from_context_v1",context,executor_mode:"GPT_NATIVE",
  });
  assertEquals(response.status,200);
  assertEquals(payload.outcome,"NATIVE_EXECUTION_READY");
  const frame = JSON.stringify([
    "LF_PROFILE_NATIVE_WORKFLOW_RUN_ID_V1", REPO, "9021",
    "PERFIL-UX-DESIGN-LF", "a".repeat(64),
  ]);
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(frame)));
  const identityHex = [...digest].map(b=>b.toString(16).padStart(2,"0")).join("");
  const expectedId = "EXEC-PROFILE-GATE2-" + identityHex.slice(0,24).toUpperCase();
  assertEquals(payload.result.execution_id,expectedId);
  const writers=h.calls.filter(c=>c.url.endsWith("/rest/v1/rpc/lf_profile_execution_begin_from_handoff_v1"));
  assertEquals(writers.length,1);
  assertEquals(writers[0].body?.p_executor_mode,"GPT_NATIVE");
  assertEquals(writers[0].body?.p_target_repo,REPO);
  assertEquals(writers[0].body?.p_execution_id,expectedId);
  assertEquals(writers[0].body?.p_idempotency_key,"router-profile-gate2-run-v1:"+identityHex);
  assertEquals((writers[0].body?.p_manifest as Record<string,unknown>).profile_operation_begin,true);
  assertEquals((writers[0].body?.p_manifest as Record<string,unknown>).profile_native_execution_identity,"GITHUB_OIDC_RUN_ID_V1");
  assertEquals((writers[0].body?.p_manifest as Record<string,unknown>).profile_native_workflow_run_id,"9021");
  const manifest=writers[0].body?.p_manifest as Record<string,unknown>;
  assertEquals(manifest.governed_caller_method,"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1");
  assertEquals(manifest.caller_repository,REPO);
  assertEquals(manifest.caller_workflow_ref,NATIVE_CONTINUATION_CLAIMS.workflow_ref);
  assertEquals(manifest.caller_run_id,"9021");
  assertEquals(manifest.caller_workflow_sha,SHA);
  assertEquals(manifest.effect_authority,undefined);
  assertEquals(manifest.production_authorized,undefined);
  assertEquals(h.calls.filter(c=>c.url.endsWith("/rest/v1/rpc/lf_router_pipeline_context_profile_admit_v2")).length,1);
});

Deno.test("CP2: native profile BEGIN scope comes from verified OIDC in either native lane, not caller input",async()=>{
  const context={
    schema_version:"LF_ROUTER_EXECUTION_PIPELINE_V1",
    status:"GATE2_DERIVED_PENDING_GOVERNED_ADMISSION",
    transport_mode:"CONTEXT_TRANSPORT",
    stage1_payload:{canal_candidato:"PRODUCTO",negocio_codigo:"LF",
      alcance:{target_type:"PANTALLA"}},
    after_selection_result:{gate2_request:{schema_version:"LF_ROUTER_PROFILE_GATE2_REQUEST_V1"}},
    gate2_derivation:{gate2_result:{decision:"RESOLVED"}},
  };
  for(const mode of ["GPT_NATIVE","CLAUDE_NATIVE"]){
    const h=harness({claims:NATIVE_CONTINUATION_CLAIMS});
    const response=await invoke(h,{action:"profile_native_begin_from_context_v1",context,
      executor_mode:mode,caller_repository:"untrusted/repo",caller_workflow_ref:"untrusted/workflow",
      governed_caller_method:"forged",caller_run_id:"9999",caller_workflow_sha:"f".repeat(40),
      manifest:{caller_repository:"untrusted/repo",production_authorized:true}});
    // Rejecting extra fields is equally safe; if admitted, the writer must get only verified scope.
    if(response.response.status>=400){
      assertEquals(h.calls.filter(c=>c.url.endsWith("/rest/v1/rpc/lf_profile_execution_begin_from_handoff_v1")).length,0);
      const clean=await invoke(h,{action:"profile_native_begin_from_context_v1",context,executor_mode:mode});
      assertEquals(clean.response.status,200);
    }else assertEquals(response.response.status,200);
    const writers=h.calls.filter(c=>c.url.endsWith("/rest/v1/rpc/lf_profile_execution_begin_from_handoff_v1"));
    assertEquals(writers.length,1);
    assertEquals(writers[0].body?.p_executor_mode,mode);
    const manifest=writers[0].body?.p_manifest as Record<string,unknown>;
    assertEquals(manifest.caller_repository,REPO);
    assertEquals(manifest.caller_workflow_ref,NATIVE_CONTINUATION_CLAIMS.workflow_ref);
    assertEquals(manifest.governed_caller_method,"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1");
    assertEquals(manifest.caller_run_id,"9021");
    assertEquals(manifest.caller_workflow_sha,SHA);
    assertEquals(manifest.production_authorized,undefined);
  }
});

Deno.test("CP2: native profile identical request SHA creates a new ID for a distinct authenticated workflow run",async()=>{
  const context={
    schema_version:"LF_ROUTER_EXECUTION_PIPELINE_V1",
    status:"GATE2_DERIVED_PENDING_GOVERNED_ADMISSION",
    transport_mode:"CONTEXT_TRANSPORT",
    stage1_payload:{canal_candidato:"PRODUCTO",negocio_codigo:"LF",
      alcance:{target_type:"PANTALLA"}},
    after_selection_result:{gate2_request:{schema_version:"LF_ROUTER_PROFILE_GATE2_REQUEST_V1"}},
    gate2_derivation:{gate2_result:{decision:"RESOLVED"}},
  };
  const a=harness({claims:NATIVE_CONTINUATION_CLAIMS});
  const b=harness({claims:{...NATIVE_CONTINUATION_CLAIMS,run_id:"9022"}});
  const payload={action:"profile_native_begin_from_context_v1",context,executor_mode:"GPT_NATIVE"};
  const first=await invoke(a,payload);
  const fresh=await invoke(b,payload);
  assertEquals(first.response.status,200);
  assertEquals(fresh.response.status,200);
  assert(first.payload.result.execution_id!==fresh.payload.result.execution_id,
    "A distinct OIDC run with identical literal SHA must create a distinct profile execution");
  const firstWriter=a.calls.find(x=>x.url.endsWith("/rest/v1/rpc/lf_profile_execution_begin_from_handoff_v1"));
  const freshWriter=b.calls.find(x=>x.url.endsWith("/rest/v1/rpc/lf_profile_execution_begin_from_handoff_v1"));
  assert(firstWriter && freshWriter);
  assert(firstWriter.body?.p_idempotency_key!==freshWriter.body?.p_idempotency_key);
  assertEquals(firstWriter.body?.p_handoff && (firstWriter.body.p_handoff as Record<string,unknown>).request_sha256,"a".repeat(64));
  assertEquals(freshWriter.body?.p_handoff && (freshWriter.body.p_handoff as Record<string,unknown>).request_sha256,"a".repeat(64));
  // Re-running the same GitHub Actions run (same signed run_id, different attempt) is idempotent.
  const retry=harness({claims:{...NATIVE_CONTINUATION_CLAIMS,run_attempt:"2"} as JwtPayload});
  const again=await invoke(retry,payload);
  assertEquals(again.response.status,200);
  assertEquals(first.payload.result.execution_id,again.payload.result.execution_id);
  const retryWriter=retry.calls.find(x=>x.url.endsWith("/rest/v1/rpc/lf_profile_execution_begin_from_handoff_v1"));
  assertEquals(firstWriter.body?.p_idempotency_key,retryWriter?.body?.p_idempotency_key);
});

Deno.test("CP2: native profile malformed signed run_id blocks before a begin writer",async()=>{
  const h=harness({claims:{...NATIVE_CONTINUATION_CLAIMS,run_id:"not-a-number"}});
  const {response,payload}=await invoke(h,{
    action:"profile_native_begin_from_context_v1",
    context:{
      schema_version:"LF_ROUTER_EXECUTION_PIPELINE_V1",
      status:"GATE2_DERIVED_PENDING_GOVERNED_ADMISSION",
      transport_mode:"CONTEXT_TRANSPORT",
    },
    executor_mode:"GPT_NATIVE",
  });
  assertEquals(response.status,401);
  assertEquals(payload.code,"PROFILE_NATIVE_OIDC_RUN_ID_INVALID");
  assertEquals(h.calls.filter(x=>x.url.endsWith("/rest/v1/rpc/lf_profile_execution_begin_from_handoff_v1")).length,0);
});

Deno.test("CP2: profile BEGIN refuses legacy OIDC without calling service-role writer",async()=>{
  const h=harness({claims:LEGACY_CLAIMS});
  const {response,payload}=await invoke(h, {
    action:"profile_native_begin_from_context_v1",
    context:{schema_version:"LF_ROUTER_EXECUTION_PIPELINE_V1",
      status:"GATE2_DERIVED_PENDING_GOVERNED_ADMISSION",transport_mode:"CONTEXT_TRANSPORT"},
    executor_mode:"GPT_NATIVE",
  });
  assertEquals(response.status,403);
  assertEquals(payload.code,"PROFILE_NATIVE_BEGIN_EXACT_OIDC_REQUIRED");
  assertEquals(h.calls.length,0);
});

Deno.test("CP2: native profile resume: only exact protected main-branch workflow may read source", async () => {
  const approved = harness({ claims: NATIVE_CONTINUATION_CLAIMS });
  const { response, payload } = await invoke(approved, {
    action: "profile_native_source_bind_v1",
    execution_id: "EXEC-PROFILE-GATE2-DYNAMICPROFILE000001",
  });
  assertEquals(response.status, 200);
  assertEquals(payload.outcome, "SOURCE_BINDING_REQUIRED");
  assertEquals(payload.target_path, "profiles/ux_design_lf/SKILL.md");
  assertEquals(approved.calls.length, 2);
  assertEquals(approved.calls[0].init?.method, "GET");
  assert(approved.calls[1].url.endsWith("/lf_profile_execution_plan_for_run_v1"));
  assertEquals(payload.operation_plan.steps.length,11);

  for (const claims of [
    LEGACY_CLAIMS,
    DISPATCH_CLAIMS,
    { ...NATIVE_CONTINUATION_CLAIMS, environment: "untrusted" },
    { ...NATIVE_CONTINUATION_CLAIMS, ref: "refs/heads/feature" },
  ]) {
    const denied = harness({ claims });
    const output = await invoke(denied, {
      action: "profile_native_source_bind_v1",
      execution_id: "EXEC-PROFILE-GATE2-DYNAMICPROFILE000001",
    });
    assertEquals(output.response.status, claims === LEGACY_CLAIMS || claims === DISPATCH_CLAIMS ? 403 : 401);
    assertEquals(denied.calls.length, 0);
  }
});

Deno.test("CP2: native profile resume: rejects other actions under continuation-only OIDC", async () => {
  const h = harness({ claims: NATIVE_CONTINUATION_CLAIMS });
  const { response, payload } = await invoke(h, { action: "input_readiness_pilot_v1" });
  assertEquals(response.status, 403);
  assertEquals(payload.code, "NATIVE_CONTINUATION_OIDC_ACTION_SCOPE_MISMATCH");
  assertEquals(h.calls.length, 0);
});

Deno.test("CP2: native profile resume: generic source identity and semantic screen pause", async () => {
  for (const path of ["profiles/ux_design_lf/SKILL.md", "profiles/product_director_lf/SKILL.md"]) {
    const h = harness({ claims: NATIVE_CONTINUATION_CLAIMS, executionOverrides: { target_path: path } });
    const { response, payload } = await invoke(h, {
      action: "profile_native_continue_v1",
      execution_id: "EXEC-PROFILE-GATE2-DYNAMICPROFILE000001",
      source_revision: SHA,
      source_digest: `sha256:${"b".repeat(64)}`,
    });
    assertEquals(response.status, 200);
    assertEquals(payload.phase, "SCREEN_SELECTION_REQUIRED");
    assertEquals(h.calls.length, 2);
    assertEquals(h.calls[1].body, {
      p_execution_id: "EXEC-PROFILE-GATE2-DYNAMICPROFILE000001",
      p_source_revision: SHA,
      p_source_digest: `sha256:${"b".repeat(64)}`,
      p_actor_execution_id: "EXEC-PROFILE-GATE2-DYNAMICPROFILE000001",
    });
  }
});

Deno.test("CP2: native profile resume: semantic decision is submitted only if screen selection was requested", async () => {
  const h = harness({ claims: NATIVE_CONTINUATION_CLAIMS });
  const decision = { decision: "SELECTED", selected_screen_code: "B2B-AUTH-001" };
  const { response, payload } = await invoke(h, {
    action: "profile_native_continue_v1",
    execution_id: "EXEC-PROFILE-GATE2-DYNAMICPROFILE000001",
    source_revision: SHA,
    source_digest: `sha256:${"b".repeat(64)}`,
    screen_selection_draft: decision,
  });
  assertEquals(response.status, 200);
  assertEquals(payload.phase, "NATIVE_MODEL_INPUT_READY");
  assertEquals(h.calls.map(c => c.url.split("/").pop()), [
    "lf_operation_execution?execution_id=eq.EXEC-PROFILE-GATE2-DYNAMICPROFILE000001&select=execution_id,status,operation_code,target_type,target_code,target_repo,target_path,created_at,manifest",
    "lf_profile_native_bridge_prepare_v1",
    "lf_profile_screen_selector_semantic_submit_v1",
    "lf_profile_native_bridge_prepare_v1",
  ]);
  assertEquals(h.calls[2].body?.p_draft, decision);
});

Deno.test("CP2: native profile resume: fail closed before prepare for invalid authority and source", async () => {
  for (const overrides of [
    { status: "SUCCEEDED" },
    { manifest: { executor_mode: "GPT_NATIVE" } },
    { operation_code: "ACTUALIZACION_PERFIL_LF" },
    { target_path: "../private/SKILL.md" },
    { target_repo: "untrusted/other-repo" },
  ]) {
    const h = harness({ claims: NATIVE_CONTINUATION_CLAIMS, executionOverrides: overrides });
    const output = await invoke(h, { action: "profile_native_continue_v1", execution_id: "EXEC-PROFILE-GATE2-DYNAMICPROFILE000001", source_revision: SHA, source_digest: `sha256:${"b".repeat(64)}` });
    assertEquals(output.response.status, 403);
    assertEquals(h.calls.length, 1);
  }
  const h = harness({ claims: NATIVE_CONTINUATION_CLAIMS });
  const output = await invoke(h, { action: "profile_native_continue_v1", execution_id: "EXEC-PROFILE-GATE2-DYNAMICPROFILE000001", source_revision: "c".repeat(40), source_digest: `sha256:${"b".repeat(64)}` });
  assertEquals(output.response.status, 400);
  assertEquals(h.calls.length, 1);
});


Deno.test("CP2: E21 runtime pantalla_id from SQL ticket rejects foreign worker screen",async()=>{
  const h=harness({inputStatus:"READY",runtimeResultPantallaId:52});
  const {response,payload}=await invokeRuntime(h,{
    action:"input_readiness_context_pack_runtime_v1",
    execution_id:"EXEC-PROFILE-RUNTIME-11111111-2222-3333-4444-555555555555",
    pantalla_id:51,
  });
  assertEquals(response.status,409);
  assertEquals(payload.code,"IG_CONTEXT_PACK_SCREEN_SCOPE_MISMATCH");
  assertEquals(payload.pantalla_id,51);
  const h2=harness({inputStatus:"READY",runtimeResultPantallaId:51});
  const r2=await invokeRuntime(h2,{
    action:"input_readiness_context_pack_runtime_v1",
    execution_id:"EXEC-PROFILE-RUNTIME-11111111-2222-3333-4444-555555555555",
    pantalla_id:51,
  });
  assertEquals(r2.response.status,200);
  assertEquals(r2.payload.pantalla_id,51);
});

Deno.test("CP2: LF-AUD-UI-04: direct BLOCKED cannot be promoted by nested READY", async () => {
  const h = harness({inputStatus:"READY",runtimeDirectStatus:"BLOCKED"});
  const {response,payload}=await invokeRuntime(h,{
    action:"input_readiness_context_pack_runtime_v1",
    execution_id:"EXEC-PROFILE-RUNTIME-11111111-2222-3333-4444-555555555555",
    pantalla_id:51,
  });
  assertEquals(response.status,409);
  assertEquals(payload.outcome,"BLOCKED");
  assertEquals(payload.terminal_status,"BLOCKED");
  assertEquals((payload.result as Record<string,unknown>).status,"BLOCKED");
});

Deno.test("CP2: LF-AUD-UI-04: direct HUMAN_DECISION cannot be promoted by nested READY", async () => {
  const h = harness({inputStatus:"READY",runtimeDirectStatus:"HUMAN_DECISION_REQUIRED"});
  const {response,payload}=await invokeRuntime(h,{
    action:"input_readiness_context_pack_runtime_v1",
    execution_id:"EXEC-PROFILE-RUNTIME-11111111-2222-3333-4444-555555555555",
    pantalla_id:51,
  });
  assertEquals(response.status,409);
  assertEquals(payload.code,"IG_CONTEXT_PACK_HUMAN_DECISION_REQUIRED");
});

Deno.test("CP2: LF-AUD-UI-03: READY with no run identity must fail", async () => {
  const h = harness({runtimeResultOverrides:{run_id:null}});
  const {response,payload}=await invokeRuntime(h,{
    action:"input_readiness_context_pack_runtime_v1",
    execution_id:"EXEC-PROFILE-RUNTIME-11111111-2222-3333-4444-555555555555",pantalla_id:51,
  });
  assertEquals(response.status,409);
  assertEquals(payload.code,"IG_CONTEXT_PACK_READY_IDENTITY_INVALID");
});

Deno.test("CP2: LF-AUD-UI-03: READY from wrong consumer must fail", async () => {
  const h = harness({runtimeResultOverrides:{consumer:"STORY_CREATOR"}});
  const {response,payload}=await invokeRuntime(h,{
    action:"input_readiness_context_pack_runtime_v1",
    execution_id:"EXEC-PROFILE-RUNTIME-11111111-2222-3333-4444-555555555555",pantalla_id:51,
  });
  assertEquals(response.status,409);
  assertEquals(payload.code,"IG_CONTEXT_PACK_READY_IDENTITY_INVALID");
});

Deno.test("CP2: LF-AUD-UI-03: stale READY cannot authorize continuation", async () => {
  const h = harness({runtimeResultOverrides:{generated_at:"2020-01-01T00:00:00.000Z"}});
  const {response,payload}=await invokeRuntime(h,{
    action:"input_readiness_context_pack_runtime_v1",
    execution_id:"EXEC-PROFILE-RUNTIME-11111111-2222-3333-4444-555555555555",pantalla_id:51,
  });
  assertEquals(response.status,409);
  assertEquals(payload.code,"IG_CONTEXT_PACK_READY_CURRENTNESS_UNVERIFIED");
});

Deno.test("CP2: LF-AUD-UI-03: current READY source-bound run is accepted", async () => {
  const h=harness();
  const {response,payload}=await invokeRuntime(h,{
    action:"input_readiness_context_pack_runtime_v1",
    execution_id:"EXEC-PROFILE-RUNTIME-11111111-2222-3333-4444-555555555555",pantalla_id:51,
  });
  assertEquals(response.status,200);
  assertEquals(payload.run_id,10051);
});

Deno.test("CP2: LF-AUD-UI-05: HTTP 409 BLOCKED preserves all IG findings",async()=>{
  const sourceFindings=[
    {code:"RULE_FAMILY_MISSING",family_code:"SECURITY",severity:"HIGH"},
    {code:"SOURCE_NOT_CURRENT",family_code:"AUDIT",severity:"MEDIUM"},
  ];
  const h=harness({inputStatus:"BLOCKED",runtimeHttpStatus:409,runtimeFindings:sourceFindings});
  const {response,payload}=await invokeRuntime(h,{
    action:"input_readiness_context_pack_runtime_v1",
    execution_id:"EXEC-PROFILE-RUNTIME-11111111-2222-3333-4444-555555555555",
    pantalla_id:51,
  });
  assertEquals(response.status,409);
  assertEquals(payload.outcome,"BLOCKED");
  assertEquals((payload.result as {result:{findings:unknown}}).result.findings,sourceFindings);
});

Deno.test("CP2: LF-AUD-UI-05: a malformed HTTP 409 is still a transport fault",async()=>{
  const h=harness({inputStatus:"READY",runtimeHttpStatus:409});
  const {response,payload}=await invokeRuntime(h,{
    action:"input_readiness_context_pack_runtime_v1",
    execution_id:"EXEC-PROFILE-RUNTIME-11111111-2222-3333-4444-555555555555",
    pantalla_id:51,
  });
  assert(response.status!==200,"Non-blocked 409 must not be READY");
  assert(payload.outcome!=="TERMINAL");
});


Deno.test("SALY P5: legacy workflow OIDC cannot dispatch any P5 RPC", async () => {
  for (const event_name of ["issues", "workflow_dispatch"]) {
    const h = harness({ claims: { ...NATIVE_CONTINUATION_CLAIMS, event_name } });
    for (const action of ["saly_p5_begin_v1","saly_p5_state_v1","saly_p5_step_record_v1"]) {
      const { response, payload } = await invoke(h, { action, request: {} });
      assertEquals(response.status, 410);
      assertEquals(payload.code, "SALY_P5_ISSUE_TRANSPORT_RETIRED");
      assertEquals(h.calls.length, 0);
    }
  }
});

Deno.test("SALY P5: other OIDC identities and bad envelopes never reach the RPC", async () => {
  for (const claims of [DISPATCH_CLAIMS, LEGACY_CLAIMS]) {
    const h = harness({ claims });
    const { response } = await invoke(h, { action: "saly_p5_state_v1", execution_id: "EXEC-SALY-P5-9021-020b8e712ef5" });
    assertEquals(response.status, 403);
    assertEquals(h.calls.length, 0);
  }
  const h = harness({ claims: NATIVE_CONTINUATION_CLAIMS });
  const { response, payload } = await invoke(h, { action: "saly_p5_step_record_v1", request: {}, extra: 1 });
  assertEquals(response.status, 410);
  assertEquals(payload.code, "SALY_P5_ISSUE_TRANSPORT_RETIRED");
  assertEquals(h.calls.length, 0);
});

Deno.test("temporary private read token is limited to exact issue source/continue", async()=>{
  const issueClaims={...NATIVE_CONTINUATION_CLAIMS,event_name:"issues"};
  const ref={repository:"test/private",repository_id:42,commit:"a".repeat(40),sha256:"b".repeat(64),kind:"profile_output"};
  const base={action:"profile_native_source_bind_v1",execution_id:"EXEC-PROFILE-GATE2-EXACT-TEMP"};
  for(const [claims,body,token] of [
    [NATIVE_CONTINUATION_CLAIMS,{...base,private_material_ref:ref},"ghs_"+"x".repeat(40)],
    [issueClaims,base,"ghs_"+"x".repeat(40)],
    [issueClaims,{...base,action:"profile_native_skill_invoke_v1",private_material_ref:ref},"ghs_"+"x".repeat(40)],
    [issueClaims,{...base,private_material_ref:ref},"invalid-token"]
  ] as const){
    const h=harness({claims});
    const response=await h.handler(new Request("https://caller.test",{method:"POST",headers:{authorization:"Bearer mock-token","content-type":"application/json","x-lf-private-native-read-token":token},body:JSON.stringify(body)}));
    assertEquals(response.status,403);
    assertEquals((await response.json()).code,"PRIVATE_NATIVE_TEMPORARY_TOKEN_SCOPE_INVALID");
    assertEquals(h.calls.length,0);
  }
});

Deno.test("Train environment is issue-only, private continuation only, and requires the exact reference token",async()=>{
  const claims={...NATIVE_CONTINUATION_CLAIMS,event_name:"issues",environment:"lf-merge-train"};
  const ref={repository:"test/private",repository_id:42,commit:"a".repeat(40),sha256:"b".repeat(64),kind:"profile_output"};
  const base={action:"profile_native_source_bind_v1",execution_id:"EXEC-PROFILE-GATE2-EXACT-TEMP"};
  for(const body of [
    {action:"profile_native_begin_from_phrase_v1"},
    {action:"nucleo_rule_governed_v1"},
    {...base,action:"profile_native_skill_invoke_v1"},
    {...base,private_material_ref:ref},
    {...base,action:"profile_native_continue_v1",profile_output:{fixture:true}},
    {...base,skill_selection_decision:{fixture:true}}
  ]){
    const h=harness({claims});const r=await invoke(h,body);
    assertEquals(r.response.status,403);
    assertEquals(r.payload.code,"PRIVATE_NATIVE_TRAIN_ACTION_SCOPE_INVALID");
    assertEquals(h.calls.length,0);
  }
  const denied=harness({claims:{...claims,event_name:"workflow_dispatch"}});
  assertEquals((await invoke(denied,base)).response.status,401);
  const scoped=harness({claims});
  const r=await invoke(scoped,base);
  // The fixture lacks the persisted caller workflow/owner binding; the protected
  // environment cannot authorize that execution on its own.
  assertEquals(r.response.status,403);
  assertEquals(r.payload.code,"PRIVATE_NATIVE_OIDC_SCOPE_UNVERIFIED");
  // Private preparation may name rules on the continue action only, and still
  // needs the persisted caller binding. No other field travels with the names.
  const rules={...base,action:"profile_native_continue_v1",source_revision:"a".repeat(40),
    source_digest:"sha256:"+"b".repeat(64),rule_refs:["supabase://saly.nucleo_regla_versiones/REGLA-1@1"]};
  assertEquals((await invoke(harness({claims}),rules)).payload.code,"PRIVATE_NATIVE_OIDC_SCOPE_UNVERIFIED");
  for(const body of [{...rules,action:"profile_native_source_bind_v1"},{...rules,finalize_report:true},
    {...rules,jit_ekb_refs:["x"]},{...rules,profile_output:{fixture:true}}]){
    const h=harness({claims});const refused=await invoke(h,body);
    assertEquals(refused.payload.code,"PRIVATE_NATIVE_TRAIN_ACTION_SCOPE_INVALID");
    assertEquals(h.calls.length,0);
  }
});

Deno.test("exact private Train accepts opaque installation credential formats without widening scope",async()=>{
  const claims={...NATIVE_CONTINUATION_CLAIMS,event_name:"issues",environment:"lf-merge-train"};
  const ref={repository:"test/private",repository_id:42,commit:"a".repeat(40),sha256:"b".repeat(64),kind:"profile_output"};
  const body={action:"profile_native_source_bind_v1",execution_id:"EXEC-PROFILE-GATE2-EXACT-TEMP",private_material_ref:ref};
  for(const [token,expected] of [
    ["ghs_"+"x".repeat(40),"PRIVATE_NATIVE_OIDC_SCOPE_UNVERIFIED"],
    ["ghs_123_"+ "a".repeat(600)+".payload.signature","PRIVATE_NATIVE_OIDC_SCOPE_UNVERIFIED"],
    ["invalid token","PRIVATE_NATIVE_TEMPORARY_TOKEN_SCOPE_INVALID"],
    ["a".repeat(8193),"PRIVATE_NATIVE_TEMPORARY_TOKEN_SCOPE_INVALID"],
  ]){
    const h=harness({claims});
    const response=await h.handler(new Request("https://caller.test",{method:"POST",headers:{authorization:"Bearer mock-token","content-type":"application/json","x-lf-private-native-read-token":token},body:JSON.stringify(body)}));
    assertEquals(response.status,403);
    assertEquals((await response.json()).code,expected);
  }
});

Deno.test("CP2: selected IG objects require the consumed ticket and exact Agent reply", async () => {
  const parent = "EXEC-PROFILE-GATE2-000000000000000000000035";
  const skill = "INPUT_GOVERNANCE_CONTEXT_PACK";
  const ticket = "11111111-2222-4333-8444-555555555555";
  const slug = BASE_ENV.LF_CALLER_INPUT_GOVERNANCE_SLUG;
  const cases = ["MODULE", "PROCESS", "FLOW", "API", "mixed", "self", "replaced", "ambiguous",
    "wrong_cycle", "extra_receipt", "granted", "failed", "not_ready", "unavailable"];
  for (const scenario of cases) {
    const ok = ["MODULE", "PROCESS", "FLOW", "API"].includes(scenario);
    const obj = {execution_id:scenario === "self" ? parent : "TEST-CHILD-35", instancia:"saly",
      tipo:ok ? scenario : "API", codigo:"FIX-OBJECT", alcance_ref:"test://scope", sha256:"a".repeat(64)};
    const request = {objeto:obj, consumer:"RULE_REVIEW"};
    let consumed = 0;
    let dispatched = 0;
    const handler = createHandler({
      getEnv: name => BASE_ENV[name],
      jwks: MOCK_JWKS,
      jwtVerifyFn: async () => { throw new Error("unexpected OIDC on a consumed profile ticket"); },
      fetchFn: async (url, opts) => {
        const body = JSON.parse(String(opts?.body));
        if (String(url).endsWith("/rpc/lf_profile_skill_runtime_ticket_consume_v1")) {
          consumed++;
          assertEquals(body, {p_ticket:ticket, p_execution_id:parent, p_skill_code:skill});
          return Response.json({authorized:true, execution_id:parent, skill_code:skill,
            runtime_slug:slug, request_body:scenario === "mixed" ? {...request, pantalla_id:9} : request});
        }
        assertEquals(String(url), BASE_ENV.SUPABASE_URL + "/functions/v1/" + slug);
        dispatched++;
        assertEquals(body, {...request, ticket});
        if (scenario === "unavailable") return Response.json({}, {status:503});
        const result: Record<string, unknown> = {
          objeto:scenario === "replaced" ? {...obj, codigo:"OTHER"} : obj, consumer:"RULE_REVIEW",
          status:"VALIDATED", receipt_sha256:"b".repeat(64), failures:[], continuation_allowed:false,
        };
        if (scenario === "granted") result.continuation_allowed = true;
        if (scenario === "ambiguous") result.execution_id = parent;
        if (scenario === "failed" || scenario === "not_ready") {
          result.status = "BLOCKED";
          result.failures = ["not for transport"];
          if (scenario === "not_ready") delete result.receipt_sha256;
        }
        return Response.json({runtime:slug, result, cycles:scenario === "wrong_cycle" ? 4 : 3,
          continuation_allowed:false, production_authorized:false, promotion_authorized:false,
          ...(scenario === "extra_receipt" ? {receipt_sha256:"c".repeat(64)} : {})});
      },
    });
    const response = await handler(new Request("https://test.invalid", {method:"POST",
      headers:{"x-lf-profile-runtime-ticket":ticket}, body:JSON.stringify({
        action:"profile_skill_runtime_v1", execution_id:parent, skill_code:skill,
      })}));
    const data = await response.json();
    assertEquals(consumed, 1, scenario);
    assertEquals(dispatched, ["mixed","self"].includes(scenario) ? 0 : 1, scenario);
    assertEquals(response.status, ok ? 200 : 409, scenario);
    assertEquals(data.outcome, ok ? "TERMINAL" : "BLOCKED", scenario);
    assertEquals(data.ledger_readback_required, true, scenario);
    for (const key of ["production_authorized","promotion_authorized","continuation_allowed"]) {
      assertEquals(data[key], false, scenario);
    }
    if (ok) {
      assertEquals(data.result.result.objeto, obj);
      assertEquals(data.result.result.receipt_sha256, "b".repeat(64));
    }
    assert(!JSON.stringify(data).includes(ticket) && !JSON.stringify(data).includes("not for transport"));
  }
});
